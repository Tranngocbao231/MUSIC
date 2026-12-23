import AppIntents
import WidgetKit

enum MusicCommand: String {
    case toggle, next, previous
}

/// Nút trên widget. Vì là `AudioPlaybackIntent` và có mặt trong cả app lẫn widget, iOS thường chạy nó
/// trong app, nơi đang giữ trang YouTube Music. Lỡ chạy bên widget thì `MusicRemote` chuyển lệnh sang app.
struct MusicIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Điều khiển nhạc DuoPlay"
    static let isDiscoverable = false

    @Parameter(title: "Lệnh") var command: String

    init() {}
    init(_ command: MusicCommand) { self.command = command.rawValue }

    func perform() async throws -> some IntentResult {
        #if DEBUG
        NSLog("[dp] intent %@ %@", command, Bundle.main.bundleIdentifier ?? "")
        #endif
        if let command = MusicCommand(rawValue: command) { await MusicRemote.send(command) }
        return .result()
    }
}

@MainActor
enum MusicRemote {
    /// App đặt vào khi giao diện đã mở. Bên widget thì luôn là nil.
    static var handler: ((MusicCommand) async -> Void)?

    static func send(_ command: MusicCommand) async {
        if let handler { await handler(command); return }
        if await AppRequest.run(command) != nil { return }
        // App đã bị đóng nên chưa có trang nào để phát. Widget vẽ lại, thấy không nối được với app
        // thì đổi nút thành "mở app và phát".
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetChannel.widgetKind)
    }
}

/// Liên kết từ widget vào app.
enum MusicLink {
    static let open = URL(string: "duoplay://music")!
    static let play = URL(string: "duoplay://music/play")!
}
