import Foundation
import Network

public enum TransportError: LocalizedError {
    case invalidEndpoint(String, Int)
    case connectionFailed(String)
    case closed
    case timeout
    case tlsUpgradeUnsupported
    case tlsFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint(let host, let port):
            return "无效的服务器地址或端口：\(host):\(port)"
        case .connectionFailed(let msg):
            return "无法连接到邮件服务器：\(msg)"
        case .closed:
            return "服务器已关闭连接"
        case .timeout:
            return "连接服务器超时，请检查网络、服务器地址或端口设置"
        case .tlsUpgradeUnsupported:
            return "当前连接不支持 STARTTLS 升级"
        case .tlsFailed(let msg):
            return "TLS 安全连接升级失败：\(msg)"
        }
    }
}

public protocol MailTransport: Sendable {
    func connect() async throws
    func readLine() async throws -> String
    func readExact(_ count: Int) async throws -> Data
    func write(_ data: Data) async throws
    func upgradeToTLS() async throws
    func close() async
}

public extension MailTransport {
    func writeLine(_ line: String) async throws {
        guard let data = (line + "\r\n").data(using: .utf8) else { return }
        try await write(data)
    }
}

/// Unified async socket transport supporting Implicit TLS (via Network.framework)
/// and STARTTLS upgrade (via URLSessionStreamTask).
public actor AsyncSocketTransport: MailTransport {
    private let host: String
    private let port: Int
    private let security: SecurityMode
    private let timeoutSeconds: TimeInterval

    private var nwConnection: NWConnection?
    private var nwQueue: DispatchQueue?
    private var streamTask: URLSessionStreamTask?
    private var urlSession: URLSession?
    private var buffer = Data()
    private var isConnected = false

    public init(host: String, port: Int, security: SecurityMode, timeoutSeconds: TimeInterval = 20) {
        self.host = host
        self.port = port
        self.security = security
        self.timeoutSeconds = timeoutSeconds
    }

    public func connect() async throws {
        guard !host.isEmpty, port > 0, port <= 65535 else {
            throw TransportError.invalidEndpoint(host, port)
        }

        if security == .startTLS {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = timeoutSeconds
            config.timeoutIntervalForResource = max(60, timeoutSeconds * 3)
            let session = URLSession(configuration: config)
            let task = session.streamTask(withHostName: host, port: port)
            task.resume()
            self.urlSession = session
            self.streamTask = task
            self.isConnected = true
            return
        }

        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw TransportError.invalidEndpoint(host, port)
        }

        let parameters: NWParameters = (security == .implicitTLS) ? .tls : .tcp
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: parameters)
        self.nwConnection = connection

        let queue = DispatchQueue(label: "com.unimail.socket.\(UUID().uuidString)")
        self.nwQueue = queue
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let stateBox = OnceFlag()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + timeoutSeconds)
            timer.setEventHandler {
                if stateBox.tryComplete() {
                    connection.cancel()
                    continuation.resume(throwing: TransportError.timeout)
                }
            }
            timer.resume()

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if stateBox.tryComplete() {
                        timer.cancel()
                        continuation.resume()
                    }
                case .failed(let error):
                    if stateBox.tryComplete() {
                        timer.cancel()
                        continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                    }
                case .waiting:
                    // Transient network transitions (DNS, VPN switch, wake-from-sleep) enter `.waiting`
                    // briefly before becoming `.ready`. Allow recovery until the connect timeout fires.
                    break
                case .cancelled:
                    if stateBox.tryComplete() {
                        timer.cancel()
                        continuation.resume(throwing: TransportError.closed)
                    }
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
        self.isConnected = true
    }

    public func upgradeToTLS() async throws {
        guard let task = streamTask else {
            throw TransportError.tlsUpgradeUnsupported
        }
        guard buffer.isEmpty else {
            await close()
            throw TransportError.tlsFailed("STARTTLS 升级前检测到未消费的明文缓冲数据")
        }
        task.startSecureConnection()
    }

    private static func isTimeoutError(_ error: Error) -> Bool {
        if let urlError = error as? URLError, urlError.code == .timedOut {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ETIMEDOUT) {
            return true
        }
        return false
    }

    public func write(_ data: Data) async throws {
        guard isConnected else { throw TransportError.closed }

        if let task = streamTask {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                task.write(data, timeout: timeoutSeconds) { error in
                    if let error {
                        if Self.isTimeoutError(error) {
                            continuation.resume(throwing: TransportError.timeout)
                        } else {
                            continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                        }
                    } else {
                        continuation.resume()
                    }
                }
            }
            return
        }

        guard let connection = nwConnection else { throw TransportError.closed }
        let queue = self.nwQueue ?? DispatchQueue.global(qos: .userInitiated)
        let timeout = self.timeoutSeconds
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let stateBox = OnceFlag()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler {
                if stateBox.tryComplete() {
                    connection.cancel()
                    continuation.resume(throwing: TransportError.timeout)
                }
            }
            timer.resume()

            connection.send(content: data, completion: .contentProcessed { error in
                if stateBox.tryComplete() {
                    timer.cancel()
                    if let error {
                        continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                    } else {
                        continuation.resume()
                    }
                }
            })
        }
    }

    public func readLine() async throws -> String {
        while true {
            if let lfIndex = buffer.firstIndex(of: 0x0A) {
                var lineEnd = lfIndex
                if lineEnd > buffer.startIndex && buffer[buffer.index(before: lineEnd)] == 0x0D {
                    lineEnd = buffer.index(before: lineEnd)
                }
                let lineData = Data(buffer[buffer.startIndex..<lineEnd])
                buffer.removeSubrange(buffer.startIndex...lfIndex)
                return String(data: lineData, encoding: .utf8)
                    ?? String(data: lineData, encoding: .isoLatin1)
                    ?? ""
            }
            try await fillBuffer()
        }
    }

    public func readExact(_ count: Int) async throws -> Data {
        guard count > 0 else { return Data() }
        while buffer.count < count {
            try await fillBuffer()
        }
        let result = Data(buffer.prefix(count))
        buffer.removeFirst(count)
        return result
    }

    public func close() async {
        isConnected = false
        nwConnection?.cancel()
        nwConnection = nil
        streamTask?.closeRead()
        streamTask?.closeWrite()
        streamTask?.cancel()
        streamTask = nil
        urlSession?.invalidateAndCancel()
        urlSession = nil
        buffer.removeAll(keepingCapacity: false)
    }

    private func fillBuffer() async throws {
        guard isConnected else { throw TransportError.closed }

        if let task = streamTask {
            let chunk: Data = try await withCheckedThrowingContinuation { continuation in
                task.readData(ofMinLength: 1, maxLength: 65536, timeout: timeoutSeconds) { data, eof, error in
                    if let error {
                        if Self.isTimeoutError(error) {
                            continuation.resume(throwing: TransportError.timeout)
                        } else {
                            continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                        }
                    } else if let data, !data.isEmpty {
                        continuation.resume(returning: data)
                    } else if eof {
                        continuation.resume(throwing: TransportError.closed)
                    } else {
                        continuation.resume(throwing: TransportError.closed)
                    }
                }
            }
            buffer.append(chunk)
            return
        }

        guard let connection = nwConnection else { throw TransportError.closed }
        let queue = self.nwQueue ?? DispatchQueue.global(qos: .userInitiated)
        let timeout = self.timeoutSeconds
        let chunk: Data = try await withCheckedThrowingContinuation { continuation in
            let stateBox = OnceFlag()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler {
                if stateBox.tryComplete() {
                    connection.cancel()
                    continuation.resume(throwing: TransportError.timeout)
                }
            }
            timer.resume()

            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
                if stateBox.tryComplete() {
                    timer.cancel()
                    if let error {
                        continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                    } else if let data, !data.isEmpty {
                        continuation.resume(returning: data)
                    } else if isComplete {
                        continuation.resume(throwing: TransportError.closed)
                    } else {
                        continuation.resume(throwing: TransportError.closed)
                    }
                }
            }
        }
        buffer.append(chunk)
    }
}

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func tryComplete() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if completed { return false }
        completed = true
        return true
    }
}
