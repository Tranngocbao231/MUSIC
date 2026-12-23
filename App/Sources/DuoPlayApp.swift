import AVFoundation
import SwiftUI

@main
struct DuoPlayApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = PlayerModel()

    init() {
        // Cho phép phát khi khoá màn hình và khi gạt nút im lặng.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if CommandLine.arguments.contains("--widget") {
                WidgetGallery()
            } else {
                root
            }
            #else
            root
            #endif
        }
    }

    private var root: some View {
        RootView()
            .environmentObject(model)
            .preferredColorScheme(.dark)
            #if DEBUG
            .task {
                // Kiểm thử tự động mở thẳng một liên kết, như khi chạm vào widget.
                if let link = UserDefaults.standard.string(forKey: "open").flatMap(URL.init(string:)) { model.openLink(link) }
            }
            #endif
    }
}

#if DEBUG
/// Vẽ widget ngay trong app để chụp ảnh kiểm tra (xem .github/workflows/kiem-thu.yml).
private struct WidgetGallery: View {
    private let now = SharedStore.load()

    var body: some View {
        VStack(spacing: 24) {
            card(isWide: false, isSample: false).frame(width: 158, height: 158)
            card(isWide: true, isSample: false).frame(width: 338, height: 158)
            card(isWide: true, isSample: true).frame(width: 338, height: 158)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { LinearGradient(colors: [.teal, .indigo, .orange], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }

    /// `isSample`: lúc chưa từng nghe bài nào.
    private func card(isWide: Bool, isSample: Bool) -> some View {
        MusicWidgetView(track: isSample ? nil : now?.track, updatedAt: now?.updatedAt ?? .now,
                        cover: isSample ? nil : SharedStore.cover.flatMap(UIImage.init(data:)),
                        opensApp: isSample, isWide: isWide)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { MusicWidgetBackdrop(image: isSample ? nil : SharedStore.backdrop.flatMap(UIImage.init(data:))) }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .containerShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
