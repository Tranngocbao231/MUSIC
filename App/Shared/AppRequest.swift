import Foundation
import Network

/// Hỏi app đang phát bài gì, hoặc nhờ app chạy một lệnh (xem `WidgetChannel`).
final class AppRequest: @unchecked Sendable {
    // Mọi biến chỉ được đụng tới trên `queue`.
    private let queue = DispatchQueue(label: "com.duoplay.widget")
    private let connection = NWConnection(host: WidgetChannel.host, port: WidgetChannel.port, using: .tcp)
    private let request: String
    private var received = Data()
    private var completion: ((NowPlaying?) -> Void)?

    private init(_ request: String) { self.request = request }

    /// Nil khi app không chạy hoặc chưa có bài nào.
    static func now() async -> NowPlaying? {
        await send(WidgetChannel.nowRequest, timeout: 3)
    }

    /// Kết thúc khi app chạy xong lệnh. Trả về bài đang phát sau đó.
    static func run(_ command: MusicCommand) async -> NowPlaying? {
        await send(command.rawValue, timeout: 12)
    }

    private static func send(_ request: String, timeout: TimeInterval) async -> NowPlaying? {
        await withCheckedContinuation { continuation in
            AppRequest(request).start(timeout: timeout) { continuation.resume(returning: $0) }
        }
    }

    private func start(timeout: TimeInterval, completion: @escaping (NowPlaying?) -> Void) {
        queue.async { [self] in
            self.completion = completion
            connection.stateUpdateHandler = { [self] state in
                switch state {
                case .ready:
                    connection.send(content: Data(request.utf8), completion: .idempotent)
                    receive()
                case .waiting, .failed: finish(nil) // không ai nghe ở cổng này
                default: break
                }
            }
            connection.start(queue: queue)
        }
        // App đang ngủ thì nối được nhưng không ai trả lời.
        queue.asyncAfter(deadline: .now() + timeout) { [self] in finish(nil) }
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [self] data, _, isComplete, error in
            if let data { received.append(data) }
            if isComplete {
                finish(try? JSONDecoder().decode(NowPlaying.self, from: received))
            } else if error != nil {
                finish(nil)
            } else {
                receive()
            }
        }
    }

    private func finish(_ result: NowPlaying?) {
        guard let completion else { return }
        self.completion = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        completion(result)
    }
}
