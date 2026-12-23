import Foundation
import Network

/// Cổng trong máy để widget tới lấy bài đang phát và gửi lệnh (xem `WidgetChannel`).
final class WidgetServer: @unchecked Sendable {
    // Mọi biến chỉ được đụng tới trên `queue`.
    private let queue = DispatchQueue(label: "com.duoplay.widget-server")
    private var listener: NWListener?
    private var payload = Data()
    private var opening: CheckedContinuation<Bool, Never>?
    private var fetchedAt: Date?

    /// Lần gần nhất widget tới lấy.
    var lastFetch: Date? { queue.sync { fetchedAt } }

    /// Xong khi cổng đã mở, lúc đó mới nên báo widget. Trả về false nếu không mở được.
    func publish(_ payload: Data) async -> Bool {
        queue.sync { self.payload = payload }
        for _ in 0..<10 {
            if Task.isCancelled { return false }
            if await open() { return true }
            try? await Task.sleep(nanoseconds: 100_000_000) // cổng cũ có thể chưa đóng hẳn
        }
        return false
    }

    func stop() {
        queue.sync {
            payload = Data()
            close()
        }
    }

    /// Luôn mở cổng mới: iOS thu lại cổng cũ khi app ngủ mà không phải lúc nào cũng báo.
    private func open() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                close()
                let parameters = NWParameters.tcp
                parameters.allowLocalEndpointReuse = true
                parameters.requiredLocalEndpoint = .hostPort(host: WidgetChannel.host, port: WidgetChannel.port)
                guard let listener = try? NWListener(using: parameters) else {
                    continuation.resume(returning: false)
                    return
                }
                self.listener = listener
                opening = continuation
                listener.stateUpdateHandler = { [weak self, weak listener] state in
                    guard let self, let listener, listener === self.listener else { return }
                    switch state {
                    case .ready: self.finishOpening(true)
                    case .waiting, .failed: self.close()
                    default: break
                    }
                }
                listener.newConnectionHandler = { [weak self] in self?.serve($0) }
                listener.start(queue: queue)
            }
        }
    }

    private func close() {
        listener?.cancel()
        listener = nil
        finishOpening(false)
    }

    private func finishOpening(_ isOpen: Bool) {
        opening?.resume(returning: isOpen)
        opening = nil
    }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64) { [self] data, _, _, _ in
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            if request == WidgetChannel.nowRequest {
                reply(to: connection)
            } else if let command = MusicCommand(rawValue: request) {
                Task {
                    await MusicRemote.send(command)
                    queue.async { [self] in reply(to: connection) }
                }
            } else {
                connection.cancel() // không phải widget của mình
            }
        }
        queue.asyncAfter(deadline: .now() + 15) { connection.cancel() }
    }

    private func reply(to connection: NWConnection) {
        connection.send(content: payload, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { [weak self] error in
                            if error == nil { self?.fetchedAt = .now }
                        })
    }
}
