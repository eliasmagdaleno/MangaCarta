//
//  ImageCache.swift
//  Etoki
//
//  A small dependency-free image cache for reader pages: an in-memory `NSCache`
//  of decoded images backed by a persistent on-disk byte cache, plus a prefetch
//  API used to warm the current chapter so scrolling is instant.
//
//  Lookup order is memory → disk → network, populating the faster tiers on the
//  way back. The disk tier is an `actor` so file I/O stays off the main thread.
//
//  Unopted loads keep URL-only identity. Opted-in page images include the qualified
//  Source and complete normalized Referer policy in every cache tier and preload lookup.
//

import Foundation
import UIKit
import CryptoKit
import os
import ImageIO

/// Signals the image fetcher hit a rate-limit response worth backing off on.
enum ImageFetchError: Error {
    case rateLimited
    case destinationRefused
    case invalidResponse
    case signInRequired
}

/// One network retrieval's bytes, plus what an image-load report needs from its response.
struct ImageFetchOutcome: Sendable {
    let data: Data
    /// The response's `X-Cache` starts with `HIT` (MangaDex's definition of `cached`).
    let cacheHit: Bool
}

// MARK: - Disk tier

/// Persistent on-disk byte cache with a size cap. Keys are opaque strings
/// (SHA-256 of the request identity); values are raw image bytes. Actor-isolated so all file
/// I/O is serialized off the main thread.
actor ImageDiskCache {
    private let directory: URL
    private let maxBytes: Int
    private let fm = FileManager.default

    init(directory: URL, maxBytes: Int) {
        self.directory = directory
        self.maxBytes = maxBytes
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func fileURL(_ key: String) -> URL {
        directory.appendingPathComponent(key)
    }

    func has(_ key: String) -> Bool {
        fm.fileExists(atPath: fileURL(key).path)
    }

    /// Returns the bytes for `key`, touching its modification date so recently
    /// read files are treated as fresh by `trim()`.
    func data(for key: String) -> Data? {
        let url = fileURL(key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return data
    }

    func store(_ data: Data, for key: String) {
        try? data.write(to: fileURL(key), options: .atomic)
    }

    func clear() {
        try? fm.removeItem(at: directory)
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Total bytes currently on disk (test/introspection helper).
    func totalBytes() -> Int {
        contents().reduce(0) { $0 + $1.size }
    }

    /// If over the cap, delete oldest-by-modification-date files until under 80%.
    func trim() {
        var files = contents()
        var total = files.reduce(0) { $0 + $1.size }
        guard total > maxBytes else { return }
        let target = maxBytes * 8 / 10
        files.sort { $0.modified < $1.modified }   // oldest first
        for file in files {
            if total <= target { break }
            try? fm.removeItem(at: file.url)
            total -= file.size
        }
    }

    private struct Entry { let url: URL; let size: Int; let modified: Date }

    private func contents() -> [Entry] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        guard let urls = try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys) else { return [] }
        return urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: Set(keys)),
                  let size = v.fileSize,
                  let modified = v.contentModificationDate else { return nil }
            return Entry(url: url, size: size, modified: modified)
        }
    }
}

// MARK: - Image cache

/// Memory + disk image cache with a prefetch API. Thread-safe by construction
/// (`NSCache` is thread-safe, disk I/O is actor-isolated, `fetch` is immutable),
/// so it is safe to treat as `@unchecked Sendable`.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()
    private static let log = Logger(subsystem: "Elias-Magdaleno.Manga-Reader", category: "ImageCache")
    static let maximumImageBytes = 32 * 1024 * 1024
    static let maximumImagePixels: UInt64 = 100_000_000

    private let memory = NSCache<NSString, UIImage>()
    private let disk: ImageDiskCache
    let serverAuthorizer: any ServerRequestAuthorizing
    private let serverFetch: @Sendable (URLRequest) async throws -> ImageFetchOutcome
    private let destinationPolicy: HostDestinationPolicy
    private let fetch: @Sendable (URLRequest) async throws -> ImageFetchOutcome
    let reporter: any ImageLoadReporting
    /// Monotonic seconds, injected so a report's duration is testable.
    private let uptime: @Sendable () -> TimeInterval
    private let decode: @Sendable (Data) -> UIImage?
    private let maxConcurrentPrefetch = 5
    private let retryBaseDelay: TimeInterval
    private let maxImageRetries: Int

    /// - Parameters:
    ///   - directory: Disk cache location (defaults to `Caches/PageImageCache`).
    ///   - memoryLimitBytes: `NSCache` total cost limit.
    ///   - diskLimitBytes: Disk cap enforced by `trim()`.
    ///   - retryBaseDelay: Base delay for exponential backoff on rate-limit retries.
    ///   - maxImageRetries: Maximum number of retries on rate-limit errors.
    ///   - fetcher: Raw network fetch override for existing tests.
    ///   - sessionFetcher: URLSession transport override for peer-policy tests.
    ///   - reporter: Receives image-load reports (ADR-0003 Amendment 9).
    ///   - uptime: Monotonic clock for report durations.
    init(directory: URL? = nil,
         memoryLimitBytes: Int = 100 * 1024 * 1024,
         diskLimitBytes: Int = 500 * 1024 * 1024,
         retryBaseDelay: TimeInterval = 0.5,
         maxImageRetries: Int = 2,
         resolver: any HostNameResolving = SystemHostResolver(),
         fetcher: (@Sendable (URL) async throws -> Data)? = nil,
         sessionFetcher: (any URLSessionDataFetching)? = nil,
         serverAuthorizer: any ServerRequestAuthorizing = NoServerImageAuthorization(),
         serverSessionFetcher: (any URLSessionDataFetching)? = nil,
         reporter: any ImageLoadReporting = NoImageLoadReports(),
         uptime: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         decoder: @escaping @Sendable (Data) -> UIImage? = { UIImage(data: $0) }) {
        let dir = directory ?? FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PageImageCache")
        self.disk = ImageDiskCache(directory: dir, maxBytes: diskLimitBytes)
        self.destinationPolicy = HostDestinationPolicy(resolver: resolver)
        self.memory.totalCostLimit = memoryLimitBytes
        self.retryBaseDelay = retryBaseDelay
        self.maxImageRetries = maxImageRetries
        self.decode = decoder
        self.serverAuthorizer = serverAuthorizer
        self.serverFetch = { request in
            let transport = serverSessionFetcher ?? Self.makeServerSessionFetcher(for: request)
            let result = try await transport.fetch(request)
            guard result.resourceFetchType != .localCache,
                  let http = result.response as? HTTPURLResponse,
                  let finalURL = http.url, let initialURL = request.url,
                  ServerRequestPolicy.sameOrigin(finalURL, initialURL) else {
                throw ImageFetchError.destinationRefused
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                throw ImageFetchError.signInRequired
            }
            if http.statusCode == 429 || http.statusCode == 503 { throw ImageFetchError.rateLimited }
            guard (200..<300).contains(http.statusCode), result.data.count <= Self.maximumImageBytes else {
                throw ImageFetchError.invalidResponse
            }
            return ImageFetchOutcome(data: result.data, cacheHit: false)
        }
        self.reporter = reporter
        self.uptime = uptime
        let guardedFetcher = sessionFetcher ?? Self.makeSessionFetcher()
        if let fetcher {
            // The raw-bytes test seam carries no response headers, so nothing it returns is a hit.
            self.fetch = { request in
                guard let url = request.url else { throw ImageFetchError.invalidResponse }
                return ImageFetchOutcome(data: try await fetcher(url), cacheHit: false)
            }
        } else {
            self.fetch = { request in
                let result = try await guardedFetcher.fetch(request)
                guard result.resourceFetchType != .localCache,
                      let peer = result.connectedPeerAddress,
                      HostIPAddress.isPublic(peer) else {
                    throw ImageFetchError.destinationRefused
                }
                guard let http = result.response as? HTTPURLResponse, http.url == request.url else {
                    throw ImageFetchError.invalidResponse
                }
                if http.statusCode == 429 || http.statusCode == 503 {
                    throw ImageFetchError.rateLimited
                }
                guard (200..<300).contains(http.statusCode) else {
                    throw ImageFetchError.invalidResponse
                }
                let xCache = http.value(forHTTPHeaderField: "X-Cache") ?? ""
                return ImageFetchOutcome(data: result.data,
                                         cacheHit: xCache.uppercased().hasPrefix("HIT"))
            }
        }
        Task { await disk.trim() }   // enforce the cap on startup
    }

    static func sessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.connectionProxyDictionary = [:]
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        return configuration
    }

    /// Exponential backoff schedule for image retries: `base * 2^attempt`.
    static func imageBackoffDelay(attempt: Int, base: TimeInterval) -> TimeInterval {
        base * pow(2.0, Double(attempt))
    }

    /// One identity for every cache tier and rendered task; files ignore page policy.
    static func identity(for url: URL, pagePolicy: PageImagePolicy? = nil) -> String {
        guard !url.isFileURL, let pagePolicy else { return url.absoluteString }
        return pagePolicy.cacheIdentity(for: url)
    }

    static func key(for url: URL, pagePolicy: PageImagePolicy? = nil) -> String {
        let digest = SHA256.hash(data: Data(identity(for: url, pagePolicy: pagePolicy).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Memory-only peek — non-blocking; returns a decoded image if already resident.
    func image(for url: URL, pagePolicy: PageImagePolicy? = nil) -> UIImage? {
        memory.object(forKey: Self.identity(for: url, pagePolicy: pagePolicy) as NSString)
    }

    /// Memory → disk/file only. Never authorizes, reports or fetches a request.
    func cachedImage(for url: URL, pagePolicy: PageImagePolicy? = nil) async -> UIImage? {
        if let image = image(for: url, pagePolicy: pagePolicy) { return image }
        let data: Data?
        if url.isFileURL {
            data = try? Data(contentsOf: url)
        } else {
            data = await disk.data(for: Self.key(for: url, pagePolicy: pagePolicy))
        }
        guard let data, data.count <= Self.maximumImageBytes,
              Self.withinPixelLimit(data), let image = decode(data) else { return nil }
        memory.setObject(image, forKey: Self.identity(for: url, pagePolicy: pagePolicy) as NSString, cost: data.count)
        return image
    }

    /// Full resolve: memory → disk → network, populating the faster tiers.
    /// - Parameter reportTarget: the Source this load is for, when it wants image-load
    ///   reports. Only network retrievals of a URL the target covers are reported.
    func loadImage(for url: URL, reportTarget: ImageLoadReportTarget? = nil,
                   pagePolicy: PageImagePolicy? = nil) async -> UIImage? {
        let identity = Self.identity(for: url, pagePolicy: pagePolicy) as NSString
        if let img = memory.object(forKey: identity) { return img }
        if url.isFileURL {
            guard let data = try? Data(contentsOf: url), Self.withinPixelLimit(data),
                  let img = decode(data) else { return nil }
            memory.setObject(img, forKey: identity, cost: data.count)
            return img
        }
        let key = Self.key(for: url, pagePolicy: pagePolicy)
        if let data = await disk.data(for: key), Self.withinPixelLimit(data), let img = decode(data) {
            memory.setObject(img, forKey: identity, cost: data.count)
            return img
        }
        guard let data = try? await retrieve(url, reportTarget: reportTarget, pagePolicy: pagePolicy),
              Self.withinPixelLimit(data), let img = decode(data) else { return nil }
        memory.setObject(img, forKey: identity, cost: data.count)
        await disk.store(data, for: key)
        return img
    }

    /// A page's checked bytes, for saving a chapter (ADR-0034): from the disk cache, or by the same
    /// network path `loadImage` uses. Unlike `loadImage` it says why it failed, and it does not
    /// fill the cache, so a long download never pushes out what is being read.
    func pageData(for url: URL, reportTarget: ImageLoadReportTarget? = nil,
                  pagePolicy: PageImagePolicy? = nil) async throws -> Data {
        guard !url.isFileURL else { throw ImageFetchError.destinationRefused }
        if let data = await disk.data(for: Self.key(for: url, pagePolicy: pagePolicy)), isPage(data) { return data }
        let data = try await retrieve(url, reportTarget: reportTarget, pagePolicy: pagePolicy)
        guard isPage(data) else { throw ImageFetchError.invalidResponse }
        return data
    }

    private func isPage(_ data: Data) -> Bool {
        data.count <= Self.maximumImageBytes && Self.withinPixelLimit(data) && decode(data) != nil
    }

    /// The one network path for images: authorization, destination policy, Referer, rate-limit
    /// retries and reports. Returns the bytes as sent; callers check that they are an image.
    private func retrieve(_ url: URL, reportTarget: ImageLoadReportTarget?,
                          pagePolicy: PageImagePolicy?) async throws -> Data {
        let authorization = await serverAuthorizer.authorization(for: url, sourceID: pagePolicy?.sourceID)
        let request: URLRequest
        let fetchImage: @Sendable (URLRequest) async throws -> ImageFetchOutcome
        let serverLoad: Bool
        switch authorization {
        case .refused: throw ImageFetchError.destinationRefused
        case .authorized(var authorized):
            serverLoad = true
            guard let destination = authorized.url, ServerRequestPolicy.sameOrigin(destination, url) else {
                throw ImageFetchError.destinationRefused
            }
            authorized.httpShouldHandleCookies = false
            authorized.setValue(nil, forHTTPHeaderField: "Cookie")
            if let referer = pagePolicy?.referer(for: url) {
                authorized.setValue(referer, forHTTPHeaderField: "Referer")
            }
            request = authorized
            fetchImage = serverFetch
        case .publicImage:
            serverLoad = false
            guard !Self.containsKeyToken(url) else { throw ImageFetchError.destinationRefused }
            try await destinationPolicy.validate(url)
            request = Self.pageRequest(for: url, policy: pagePolicy)
            fetchImage = fetch
        }
        // Server images never report, including failures and rate-limit retries.
        let reportTarget = !serverLoad ? reportTarget.flatMap { $0.covers(url) ? $0 : nil } : nil
        var attempt = 0
        while true {
            let started = uptime()
            do {
                let outcome = try await fetchImage(request)
                // Reported before decoding: `success` is the retrieval, not the image.
                report(url, to: reportTarget, outcome: outcome, started: started)
                return outcome.data
            } catch ImageFetchError.signInRequired {
                await serverAuthorizer.signInRequired(for: pagePolicy?.sourceID)
                throw ImageFetchError.signInRequired
            } catch ImageFetchError.rateLimited where attempt < maxImageRetries {
                report(url, to: reportTarget, outcome: nil, started: started)
                try? await Task.sleep(for: .seconds(Self.imageBackoffDelay(attempt: attempt, base: retryBaseDelay)))
                attempt += 1
            } catch {
                if Self.isNodeFailure(error) {
                    report(url, to: reportTarget, outcome: nil, started: started)
                }
                throw error
            }
        }
    }

    private static func pageRequest(for url: URL, policy: PageImagePolicy?) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        if let referer = policy?.referer(for: url) {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
        return request
    }

    /// The production transport: cookieless, redirects refused, byte-capped while streaming.
    static func makeSessionFetcher() -> URLSessionDataFetcher {
        URLSessionDataFetcher(configuration: sessionConfiguration(),
                              redirectHandler: URLSessionDataFetcher.httpsOnlyRedirectHandler,
                              maxResponseBytes: maximumImageBytes)
    }

    static func containsKeyToken(_ url: URL) -> Bool {
        (url.absoluteString.removingPercentEncoding ?? url.absoluteString).contains("{key}")
    }

    static func serverRedirectRequest(_ proposed: URLRequest, original: URLRequest) -> URLRequest? {
        guard let destination = proposed.url, let origin = original.url,
              ServerRequestPolicy.sameOrigin(destination, origin),
              destination.user == nil, destination.password == nil,
              !containsKeyToken(destination) else { return nil }
        var request = proposed
        request.httpShouldHandleCookies = false
        request.setValue(nil, forHTTPHeaderField: "Cookie")
        request.setValue(original.value(forHTTPHeaderField: "Authorization"), forHTTPHeaderField: "Authorization")
        request.setValue(original.value(forHTTPHeaderField: "Referer"), forHTTPHeaderField: "Referer")
        return request
    }

    static func makeServerSessionFetcher(for request: URLRequest) -> URLSessionDataFetcher {
        URLSessionDataFetcher(configuration: sessionConfiguration(),
            redirectHandler: { serverRedirectRequest($0, original: request) },
            maxResponseBytes: maximumImageBytes)
    }

    /// Inspects image metadata without decoding pixels; malformed or oversized images fail closed.
    static func withinPixelLimit(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber else { return false }
        let w = width.uint64Value
        let h = height.uint64Value
        return w > 0 && h > 0 && w <= maximumImagePixels / h
    }

    /// `outcome` is the retrieval's result, or `nil` when the attempt failed.
    private func report(_ url: URL, to target: ImageLoadReportTarget?,
                        outcome: ImageFetchOutcome?, started: TimeInterval) {
        guard let target else { return }
        let milliseconds = Int(((uptime() - started) * 1000).rounded())
        reporter.report(ImageLoadReport(url: url, success: outcome != nil,
                                        cached: outcome?.cacheHit ?? false,
                                        bytes: outcome?.data.count ?? 0,
                                        durationMilliseconds: max(0, milliseconds)),
                        to: target)
    }

    /// A failure that says something about the image server. Cancellation is the reader
    /// moving on, and a refused peer is the host's own policy firing; neither is the node's.
    private static func isNodeFailure(_ error: Error) -> Bool {
        if error is CancellationError { return false }
        if let urlError = error as? URLError, urlError.code == .cancelled { return false }
        if case ImageFetchError.destinationRefused = error { return false }
        return true
    }

    func prefetch(_ urls: [URL], maxConcurrent: Int? = nil,
                  reportTarget: ImageLoadReportTarget? = nil, pagePolicy: PageImagePolicy? = nil) {
        Task.detached(priority: .utility) { [self] in
            await prefetchAwaitable(urls, maxConcurrent: maxConcurrent, reportTarget: reportTarget, pagePolicy: pagePolicy)
        }
    }

    /// Awaitable form of `prefetch` (used by tests). `maxConcurrent` nil → default width.
    func prefetchAwaitable(_ urls: [URL], maxConcurrent: Int? = nil,
                           reportTarget: ImageLoadReportTarget? = nil, pagePolicy: PageImagePolicy? = nil) async {
        let width = max(1, maxConcurrent ?? maxConcurrentPrefetch)
        await withTaskGroup(of: Void.self) { group in
            var iterator = urls.makeIterator()
            func addNext() {
                guard let url = iterator.next() else { return }
                group.addTask { [self] in
                    if image(for: url, pagePolicy: pagePolicy) != nil { return }
                    _ = await loadImage(for: url, reportTarget: reportTarget, pagePolicy: pagePolicy)
                }
            }
            for _ in 0..<width { addNext() }
            while await group.next() != nil { addNext() }
        }
    }

    /// Drop everything (memory immediately, disk asynchronously).
    func clear() {
        memory.removeAllObjects()
        Task { await disk.clear() }
    }

    /// Test hook: run a disk trim and wait for it.
    func trimDiskNow() async { await disk.trim() }
}
