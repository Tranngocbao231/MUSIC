import AppIntents
import WidgetKit

enum MusicCommand: String {
    case toggle, next, previous
}

/// Nút trên widget. Vì là `AudioPlaybackIntent` và có mặt trong cả app lẫn widget,
/// iOS chạy nó trong app, nơi đang giữ trang YouTube Music.
struct MusicIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Điều khiển nhạc DuoPlay"
    static let isDiscoverable = false

    @Parameter(title: "Lệnh") var command: String

    init() {}
    init(_ command: MusicCommand) { self.command = command.rawValue }

    func perform() async throws -> some IntentResult {
        if let command = MusicCommand(rawValue: command) { await MusicRemote.send(command) }
        return .result()
    }
}

@MainActor
enum MusicRemote {
    /// App đặt vào khi giao diện đã mở.
    static var handler: ((MusicCommand) async -> Void)?

    static func send(_ command: MusicCommand) async {
        if let handler { await handler(command); return }
        // App đã bị đóng, iOS vừa gọi nó dậy ở chế độ nền nên chưa có trang nào để phát:
        // đổi nút trên widget thành "mở app và phát".
        guard var now = SharedStore.load() else { return }
        now.isReady = false
        now.track.isPlaying = false
        SharedStore.save(now)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedStore.widgetKind)
    }
}

/// Liên kết từ widget vào app.
enum MusicLink {
    static let open = URL(string: "duoplay://music")!
    static let play = URL(string: "duoplay://music/play")!
}
