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
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                #if DEBUG
                .task {
                    if CommandLine.arguments.contains("--demo") { model.openDemo(DemoPage.html) }
                    if CommandLine.arguments.contains("--demo-mms") { model.openDemo(DemoPage.audioStreamTest) }
                }
                #endif
        }
    }
}
