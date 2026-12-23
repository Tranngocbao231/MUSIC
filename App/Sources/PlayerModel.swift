import SwiftUI
import UIKit
import WebKit

enum Service: String, CaseIterable, Identifiable {
    case video, music

    var id: String { rawValue }

    var title: String {
        switch self {
        case .video: return "Video"
        case .music: return "Nhạc"
        }
    }

    var icon: String {
        switch self {
        case .video: return "play.rectangle.fill"
        case .music: return "music.note"
        }
    }

    var homeURL: URL {
        switch self {
        case .video: return URL(string: "https://m.youtube.com/")!
        case .music: return URL(string: "https://music.youtube.com/")!
        }
    }

    var other: Service { self == .video ? .music : .video }
}

@MainActor
final class PlayerModel: ObservableObject {
    @Published var selected: Service = .video {
        didSet { tab(selected).loadIfNeeded() }
    }
    @Published var blockAds: Bool {
        didSet {
            UserDefaults.standard.set(blockAds, forKey: "blockAds")
            installFilters()
            video.reload()
            music.reload()
        }
    }
    @Published var autoPiP: Bool {
        didSet { UserDefaults.standard.set(autoPiP, forKey: "autoPiP") }
    }
    /// Độ mờ của kính tự dựng: 0 là trong nhất, 1 là mờ nhất.
    @Published var frost: Double {
        didSet { UserDefaults.standard.set(frost, forKey: "frost") }
    }

    private let video = WebTab(service: .video)
    private let music = WebTab(service: .music)
    private var rules: WKContentRuleList?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    init() {
        UserDefaults.standard.register(defaults: ["blockAds": true, "autoPiP": true, "frost": 0.35])
        blockAds = UserDefaults.standard.bool(forKey: "blockAds")
        autoPiP = UserDefaults.standard.bool(forKey: "autoPiP")
        frost = UserDefaults.standard.double(forKey: "frost")

        // Chỉ một bên được phát tại một thời điểm.
        video.onPlaying = { [weak self] in self?.music.run("pause()") }
        music.onPlaying = { [weak self] in self?.video.run("pause()") }

        Task {
            rules = await Self.compileRules()
            installFilters()
            tab(selected).loadIfNeeded()
        }
    }

    func tab(_ service: Service) -> WebTab {
        service == .video ? video : music
    }

    /// Mở bài/video đang xem ở dịch vụ còn lại.
    func openInOtherService() {
        let source = tab(selected)
        let target = selected.other
        source.webView.evaluateJavaScript("window.__duoplay && window.__duoplay.trackURL()") { [weak self] result, _ in
            guard let self else { return }
            if let link = result as? String, let url = URL(string: link) {
                source.run("pause()")
                self.tab(target).load(url)
            }
            self.selected = target
        }
    }

    // MARK: Vòng đời app

    /// Gọi khi vuốt về màn hình chính: PiP phải bật trước khi app vào nền hẳn.
    func willLeave() {
        guard autoPiP else { return }
        video.run("autoPiP()")
        music.run("autoPiP()")
    }

    /// Bài chỉ có tiếng không vào PiP được, nên nhắc trang phát tiếp ở chế độ nền.
    func didEnterBackground() {
        endBackgroundTask()
        backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.endBackgroundTask()
        }
        Task {
            for _ in 0..<5 {
                video.run("keepPlaying()")
                music.run("keepPlaying()")
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            endBackgroundTask()
        }
    }

    func didReturn() {
        video.run("leaveAutoPiP()")
        music.run("leaveAutoPiP()")
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: Bộ lọc

    private func installFilters() {
        video.installFilters(blockAds: blockAds, rules: rules)
        music.installFilters(blockAds: blockAds, rules: rules)
    }

    private static func compileRules() async -> WKContentRuleList? {
        guard let url = Bundle.main.url(forResource: "blocklist", withExtension: "json"),
              let json = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return await withCheckedContinuation { continuation in
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "duoplay",
                encodedContentRuleList: json
            ) { list, error in
                if let error { print("Không biên dịch được blocklist: \(error)") }
                continuation.resume(returning: list)
            }
        }
    }
}
