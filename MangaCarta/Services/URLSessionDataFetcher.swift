import Foundation

enum URLSessionResourceFetchType: Sendable, Equatable {
    case networkLoad
    case localCache
    case serverPush
    case unknown
}

struct URLSessionFetchResult: Sendable {
    let data: Data
    let response: URLResponse
    let connectedPeerAddress: String?
    let resourceFetchType: URLSessionResourceFetchType?

    init(data: Data, response: URLResponse, connectedPeerAddress: String?,
         resourceFetchType: URLSessionResourceFetchType? = nil) {
        self.data = data
        self.response = response
        self.connectedPeerAddress = connectedPeerAddress
        self.resourceFetchType = resourceFetchType
    }
}

protocol URLSessionDataFetching: Sendable {
    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult
}

/// URLSession's async convenience API does not expose task metrics. This delegate-backed
/// adapter keeps the metrics attached to the exact task whose response it returns.
final class URLSessionDataFetcher: NSObject, URLSessionDataFetching, URLSessionDataDelegate,
                                   @unchecked Sendable {
    /// Redirects are refused; the policy layer already requires HTTPS for every hop.
    static let httpsOnlyRedirectHandler: @Sendable (URLRequest) -> URLRequest? = { _ in nil }
    static func exceedsByteLimit(currentBytes: Int, incomingBytes: Int, limit: Int) -> Bool {
        incomingBytes > limit - currentBytes
    }

    static func expectedLengthExceedsByteLimit(_ expectedLength: Int64, limit: Int) -> Bool {
        expectedLength > Int64(limit)
    }
    private final class CancellationState: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDataTask?
        private var isCancelled = false

        func setTask(_ task: URLSessionDataTask) {
            lock.lock()
            self.task = task
            let shouldCancel = isCancelled
            lock.unlock()
            if shouldCancel { task.cancel() }
        }

        func cancel() {
            lock.lock()
            isCancelled = true
            let task = self.task
            lock.unlock()
            task?.cancel()
        }
    }

    private struct Pending {
        var data = Data()
        var response: URLResponse?
        var error: Error?
        var peerAddress: String?
        var resourceFetchType: URLSessionResourceFetchType?
        var continuation: CheckedContinuation<URLSessionFetchResult, Error>
    }

    private let lock = NSLock()
    private let configuration: URLSessionConfiguration
    // Task identifiers restart from zero for each URLSession. This is safe because the
    // session is invalidated as soon as it becomes idle; alternatively key by
    // (ObjectIdentifier(session), taskIdentifier).
    private var session: URLSession?
    private var pending: [Int: Pending] = [:]
    private let redirectHandler: @Sendable (URLRequest) -> URLRequest?
    private let maxResponseBytes: Int?

    init(configuration: URLSessionConfiguration,
         redirectHandler: @escaping @Sendable (URLRequest) -> URLRequest?,
         maxResponseBytes: Int? = nil) {
        self.configuration = configuration
        self.redirectHandler = redirectHandler
        self.maxResponseBytes = maxResponseBytes
    }

    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
        let cancellation = CancellationState()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                if session == nil {
                    session = URLSession(configuration: configuration,
                                         delegate: self,
                                         delegateQueue: nil)
                }
                let task = session!.dataTask(with: request)
                pending[task.taskIdentifier] = Pending(continuation: continuation)
                lock.unlock()
                cancellation.setTask(task)
                task.resume()
            }
        }, onCancel: {
            cancellation.cancel()
        })
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive data: Data) {
        lock.lock()
        if var state = pending[dataTask.taskIdentifier] {
            if let maxResponseBytes,
               Self.exceedsByteLimit(currentBytes: state.data.count,
                                     incomingBytes: data.count, limit: maxResponseBytes) {
                state.error = URLError(.dataLengthExceedsMaximum)
                pending[dataTask.taskIdentifier] = state
                lock.unlock()
                dataTask.cancel()
                return
            }
            state.data.append(data)
            pending[dataTask.taskIdentifier] = state
        }
        lock.unlock()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        lock.lock()
        if let maxResponseBytes,
           Self.expectedLengthExceedsByteLimit(response.expectedContentLength, limit: maxResponseBytes) {
            pending[dataTask.taskIdentifier]?.error = URLError(.dataLengthExceedsMaximum)
            lock.unlock()
            completionHandler(.cancel)
            return
        }
        pending[dataTask.taskIdentifier]?.response = response
        lock.unlock()
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(redirectHandler(request))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didFinishCollecting metrics: URLSessionTaskMetrics) {
        let peer = metrics.transactionMetrics.last?.remoteAddress
        let resourceFetchType: URLSessionResourceFetchType? = switch metrics.transactionMetrics.last?.resourceFetchType {
        case .networkLoad: .networkLoad
        case .localCache: .localCache
        case .serverPush: .serverPush
        case nil: nil
        @unknown default: .unknown
        }
        lock.lock()
        pending[task.taskIdentifier]?.peerAddress = peer
        pending[task.taskIdentifier]?.resourceFetchType = resourceFetchType
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        lock.lock()
        guard let state = pending.removeValue(forKey: task.taskIdentifier) else {
            lock.unlock(); return
        }
        lock.unlock()
        invalidateSessionIfIdle()
        if let responseError = state.error {
            state.continuation.resume(throwing: responseError)
        } else if let error {
            state.continuation.resume(throwing: error)
        } else if let response = state.response {
            state.continuation.resume(returning: URLSessionFetchResult(
                data: state.data,
                response: response,
                connectedPeerAddress: state.peerAddress,
                resourceFetchType: state.resourceFetchType))
        } else {
            state.continuation.resume(throwing: URLError(.badServerResponse))
        }
    }

    private func invalidateSessionIfIdle() {
        lock.lock()
        guard pending.isEmpty, let session else {
            lock.unlock()
            return
        }
        self.session = nil
        lock.unlock()
        session.finishTasksAndInvalidate()
    }
}
