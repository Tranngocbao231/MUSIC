import SwiftUI
import UIKit
import WidgetKit

@main
struct DuoPlayWidgets: WidgetBundle {
    var body: some Widget { MusicWidget() }
}

struct MusicWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetChannel.widgetKind, provider: MusicProvider()) { entry in
            MusicEntryView(entry: entry)
        }
        .configurationDisplayName("Nghe nhạc")
        .description("Bài đang phát, dừng và chuyển bài ngay trên màn hình chính.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct MusicEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MusicEntry

    var body: some View {
        MusicWidgetView(track: entry.track, updatedAt: entry.updatedAt, cover: entry.cover,
                        opensApp: entry.opensApp, isWide: family == .systemMedium)
            .containerBackground(for: .widget) { MusicWidgetBackdrop(image: entry.backdrop) }
    }
}

struct MusicEntry: TimelineEntry {
    var date: Date
    var track: Track?
    var updatedAt = Date.now
    var cover: UIImage?
    var backdrop: UIImage?
    var opensApp = false
}

struct MusicProvider: TimelineProvider {
    func placeholder(in context: Context) -> MusicEntry { MusicEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (MusicEntry) -> Void) {
        Task { completion(await entries()[0]) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MusicEntry>) -> Void) {
        Task { completion(Timeline(entries: await entries(), policy: .never)) } // app tự báo khi có gì đổi
    }

    private func entries() async -> [MusicEntry] {
        let live = await AppRequest.now()
        if let live { Self.lastSeen = live }
        guard let now = live ?? Self.lastSeen else { return [MusicEntry(date: .now)] }

        let track = now.track
        let open = MusicEntry(date: .now, track: track, updatedAt: now.updatedAt,
                              cover: now.cover.flatMap(UIImage.init(data:)),
                              backdrop: now.backdrop.flatMap(UIImage.init(data:)))
        // App đã đóng: vẫn hiện bài gần nhất, bấm phát thì mở app.
        var closed = open
        closed.track?.isPlaying = false
        closed.track?.position = track.isPlaying ? 0 : track.position
        closed.opensApp = true
        guard live != nil else { return [closed] }
        if track.isPlaying && track.duration <= 0 { return [open] } // phát trực tiếp: không biết khi nào hết

        // iOS có thể tắt app mà không báo. Quá hạn này mà app im lặng thì coi như nó đã đóng.
        let remaining = track.isPlaying ? track.duration - track.position + 120 : WidgetChannel.longestPause
        closed.date = max(now.updatedAt.addingTimeInterval(remaining), Date.now.addingTimeInterval(1))
        return [open, closed]
    }

    /// Bài nhận được gần nhất, cất trong vùng riêng của widget.
    private static var lastSeen: NowPlaying? {
        get {
            UserDefaults.standard.data(forKey: "lastSeen")
                .flatMap { try? JSONDecoder().decode(NowPlaying.self, from: $0) }
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "lastSeen") }
    }
}
