import Foundation

enum ServerError: Error, LocalizedError, Equatable, Sendable {
    case unauthorized, unreachable, certificateUntrusted, cleartextRefused, invalidURL
    case tooLarge, tooManyRedirects, incomplete, invalidID, noStreamableBooks, unsupportedOriginalQuality
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Sign in to this server again."
        case .unreachable: return "This server is currently unreachable."
        case .certificateUntrusted: return "This server's certificate could not be trusted."
        case .cleartextRefused: return "Unencrypted connections are allowed only on your local network."
        case .invalidURL: return "The server returned an unsupported address."
        case .tooLarge: return "The server response is too large."
        case .tooManyRedirects: return "The server redirected too many times."
        case .incomplete: return "The server's chapter list could not be loaded completely."
        case .invalidID: return "This server item could not be opened."
        case .noStreamableBooks: return "This series has no streamable books."
        case .unsupportedOriginalQuality: return "This server template does not support original quality."
        case .httpStatus: return "The server could not complete the request."
        }
    }
}

protocol ServerTransport: Sendable {
    func get(_ url: URL) async throws -> Data
    func getRating(_ url: URL) async throws -> Data
}

extension ServerTransport {
    func getRating(_ url: URL) async throws -> Data { try await get(url) }
}

enum ServerRequestPolicy {
    static func sameOrigin(_ destination: URL, _ origin: URL) -> Bool {
        destination.scheme?.lowercased() == origin.scheme?.lowercased()
            && destination.host?.lowercased() == origin.host?.lowercased()
            && port(destination) == port(origin)
    }

    private static func port(_ url: URL) -> Int? {
        url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
    }

    static func validate(_ destination: URL, record: ServerRecord) throws {
        guard let scheme = destination.scheme?.lowercased(), ["http", "https"].contains(scheme),
              destination.user == nil, destination.password == nil,
              sameOrigin(destination, record.catalogURL),
              let decoded = destination.absoluteString.removingPercentEncoding,
              decoded.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && $0 != "\\" })
        else { throw ServerError.invalidURL }
        if scheme == "http" {
            guard record.allowsCleartext, isLAN(destination.host ?? "") else { throw ServerError.cleartextRefused }
        }
    }

    static func resolve(_ href: String, relativeTo base: URL, record: ServerRecord) throws -> URL {
        guard !href.hasPrefix("//"), !href.contains("\\"),
              href.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 }),
              let url = URL(string: href, relativeTo: base)?.absoluteURL else { throw ServerError.invalidURL }
        try validate(url, record: record)
        return url
    }

    static func authorizedRequest(for url: URL, record: ServerRecord,
                                  credential: ServerCredential?) throws -> URLRequest {
        try validate(url, record: record)
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: true) else { throw ServerError.invalidURL }
        components.percentEncodedPath = try substitute(components.percentEncodedPath, key: credential?.pathKey)
        components.percentEncodedQuery = try components.percentEncodedQuery.map { try substitute($0, key: credential?.pathKey) }
        guard let destination = components.url else { throw ServerError.invalidURL }
        var request = URLRequest(url: destination, timeoutInterval: 30)
        request.httpShouldHandleCookies = false
        if record.authMode == .basic {
            guard let password = credential?.password else { throw ServerError.unauthorized }
            let text = "\(record.username ?? ""):\(password)"
            request.setValue("Basic " + Data(text.utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private static func substitute(_ text: String, key: String?) throws -> String {
        let tokenized = text.replacingOccurrences(of: "%7Bkey%7D", with: "{key}", options: .caseInsensitive)
        guard tokenized.contains("{key}") else { return text }
        guard let key, !key.isEmpty else { throw ServerError.unauthorized }
        let encoded = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return tokenized.replacingOccurrences(of: "{key}", with: encoded)
    }

    static func redactedHref(_ href: String, record: ServerRecord, pathKey: String?) throws -> String {
        var redacted = href
        if let pathKey, !pathKey.isEmpty {
            let encoded = pathKey.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? pathKey
            redacted = redacted.replacingOccurrences(of: encoded, with: "{key}", options: .caseInsensitive)
                .replacingOccurrences(of: pathKey, with: "{key}")
        }
        redacted = redacted.replacingOccurrences(of: "%7Bkey%7D", with: "{key}", options: .caseInsensitive)
        guard let id = ServerMangaID(serverID: record.id, href: redacted,
                                     serverOrigin: record.catalogURL, pathKey: nil) else { throw ServerError.invalidURL }
        return id.path
    }

    static func isLAN(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "::1" || host.hasPrefix("fc") && host.contains(":")
            || host.hasPrefix("fd") && host.contains(":") || host.hasPrefix("fe80:") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 4, let octets = Optional(parts.compactMap { UInt8($0) }), octets.count == 4 {
            return octets[0] == 10 || octets[0] == 127
                || octets[0] == 192 && octets[1] == 168
                || octets[0] == 172 && (16...31).contains(octets[1])
                || octets[0] == 169 && octets[1] == 254
        }
        let unqualified = host.range(of: "^[a-z][a-z0-9-]*$", options: .regularExpression) != nil
        return host.hasSuffix(".local") || unqualified
    }
}

struct URLSessionServerTransport: ServerTransport {
    let record: ServerRecord
    let credentials: ServerCredentialStore
    var configuration: @Sendable () -> URLSessionConfiguration = { .ephemeral }
    var signInRequired: @Sendable (UUID) async -> Void = { _ in }

    func get(_ url: URL) async throws -> Data { try await load(url, reportsSignIn: true) }

    func getRating(_ url: URL) async throws -> Data { try await load(url, reportsSignIn: false) }

    private func load(_ url: URL, reportsSignIn: Bool) async throws -> Data {
        do {
            let credential = try await credentials.load(serverID: record.id)
            let request = try ServerRequestPolicy.authorizedRequest(for: url, record: record, credential: credential)
            let config = configuration()
            config.httpCookieStorage = nil
            config.httpShouldSetCookies = false
            config.urlCredentialStorage = nil
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 30
            return try await ServerDataLoad(record: record, credential: credential).load(request, configuration: config)
        } catch ServerError.unauthorized {
            if reportsSignIn { await signInRequired(record.id) }
            throw ServerError.unauthorized
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
                 .serverCertificateNotYetValid, .secureConnectionFailed: throw ServerError.certificateUntrusted
            default: throw ServerError.unreachable
            }
        }
    }
}

/// One delegate per operation; URLSession serializes all its callbacks. The lock protects
/// cancellation racing setup/completion, not callback ordering.
final class ServerDataLoad: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let record: ServerRecord
    private let credential: ServerCredential?
    private let lock = NSLock()
    private var session: URLSession?
    private var cancelled = false
    private var continuation: CheckedContinuation<Data, Error>?
    private var bytes = Data()
    private var failure: Error?
    private var redirects = 0

    init(record: ServerRecord, credential: ServerCredential?) {
        self.record = record
        self.credential = credential
    }

    func load(_ request: URLRequest, configuration: URLSessionConfiguration) async throws -> Data {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock {
                    if cancelled { continuation.resume(throwing: CancellationError()); return }
                    self.continuation = continuation
                    let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
                    self.session = session
                    session.dataTask(with: request).resume()
                }
            }
        } onCancel: {
            self.lock.withLock { self.cancelled = true; self.session?.invalidateAndCancel() }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let response = response as? HTTPURLResponse {
            let status = response.statusCode
            if status == 401 || status == 403 || status == 404
                && response.value(forHTTPHeaderField: "WWW-Authenticate")?.lowercased().hasPrefix("basic") == true {
                failure = ServerError.unauthorized
            } else if !(200...299).contains(status) { failure = ServerError.httpStatus(status) }
        }
        if response.expectedContentLength > OPDSFeedParser.maximumBytes { failure = ServerError.tooLarge }
        completionHandler(failure == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard bytes.count + data.count <= OPDSFeedParser.maximumBytes else {
            failure = ServerError.tooLarge
            dataTask.cancel()
            return
        }
        bytes.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        redirects += 1
        do {
            guard redirects <= 5 else { throw ServerError.tooManyRedirects }
            guard let url = request.url else { throw ServerError.invalidURL }
            let authorized = try ServerRequestPolicy.authorizedRequest(for: url, record: record, credential: credential)
            completionHandler(authorized)
        } catch { failure = error; completionHandler(nil) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.withLock {
            if let failure = failure ?? error { continuation?.resume(throwing: failure) }
            else { continuation?.resume(returning: bytes) }
            continuation = nil
            self.session = nil
        }
        session.finishTasksAndInvalidate()
    }
}
