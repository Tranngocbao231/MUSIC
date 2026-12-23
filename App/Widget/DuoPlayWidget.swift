import SwiftUI
import UIKit
import WidgetKit

@main
struct DuoPlayWidgets: WidgetBundle {
    var body: some Widget { MusicWidget() }
}

struct MusicWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: MusicProvider()) { entry in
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
        completion(entries()[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MusicEntry>) -> Void) {
        completion(Timeline(entries: entries(), policy: .never)) // app tự báo khi có gì đổi
    }

    private func entries() -> [MusicEntry] {
        guard let now = SharedStore.load() else { return [MusicEntry(date: .now)] }
        var entry = MusicEntry(date: .now, track: now.track, updatedAt: now.updatedAt,
                               cover: SharedStore.cover.flatMap(UIImage.init(data:)),
                               backdrop: SharedStore.backdrop.flatMap(UIImage.init(data:)),
                               opensApp: !now.isReady)
        guard now.isReady else { return [entry] }

        // iOS có thể tắt app mà không báo. Quá hạn này mà app im lặng thì coi như nó đã đóng.
        let remaining = now.track.isPlaying ? now.track.duration - now.track.position + 120 : 15 * 60
        let deadline = now.updatedAt.addingTimeInterval(remaining)
        var closed = entry
        closed.track?.isPlaying = false
        closed.track?.position = now.track.isPlaying ? 0 : now.track.position
        closed.opensApp = true
        if now.track.isPlaying && now.track.duration <= 0 { return [entry] } // phát trực tiếp: không biết khi nào hết
        if deadline <= .now { return [closed] }
        entry.date = .now
        closed.date = deadline
        return [entry, closed]
    }
}
