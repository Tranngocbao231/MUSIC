import Combine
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
}

/// Trình phát video: đang cất, mở hết màn hình, hay thu nhỏ ở góc dưới bên phải.
enum DockState {
    case hidden, expanded, mini
}

@MainActor
final class PlayerModel: ObservableObject {
    @Published var selected: Service = .video {
        didSet { tab(selected).loadIfNeeded() }
    }
    @Published var dock: DockState = .hidden
    @Published var showsSettings = false

    /// Mục đang mở ở trang YouTube: `home`, `shorts`, `subscriptions`, `you` hoặc rỗng.
    @Published private(set) var section = "home"
    @Published private(set) var isVideoPlaying = false
    /// Trang bài đang phát của YouTube Music đang mở.
    @Published private(set) var isMusicPageOpen = false
    /// Mã video đang tải, để hiện ảnh bìa trong lúc chờ.
    @Published private(set) var loadingVideo: String?
    /// Ngón tay đang ở trên thanh tua: không được hiểu nhầm thành kéo thu nhỏ.
    private(set) var isScrubbing = false
    let shareRequests = PassthroughSubject<URL, Never>()

    @Published var blockAds: Bool {
        didSet {
            UserDefaults.standard.set(blockAds, forKey: "blockAds")
            installFilters()
            reloadPages()
        }
    }
    /// Tab Nhạc không tải hình, chỉ hiện ảnh bìa đứng yên.
    @Published var musicAudioOnly: Bool {
        didSet {
            UserDefaults.standard.set(musicAudioOnly, forKey: "musicAudioOnly")
            installFilters()
            music.reload()
        }
    }
    @Published var autoPiP: Bool {
        didSet { UserDefaults.standard.set(autoPiP, forKey: "autoPiP") }
    }
    /// Xoay theo tay cầm khi xem video, kể cả khi iPhone đang khoá xoay.
    @Published var followsDevice: Bool {
        didSet {
            UserDefaults.standard.set(followsDevice, forKey: "followsDevice")
            OrientationController.shared.followsDevice = followsDevice
        }
    }
    /// Kéo ngang trên hình để tua.
    @Published var dragSeek: Bool {
        didSet {
            UserDefaults.standard.set(dragSeek, forKey: "dragSeek")
            updateOptions()
        }
    }
    /// Xem toàn màn hình: kéo dọc ở bên trái chỉnh độ sáng, bên phải chỉnh âm lượng.
    @Published var dragLevels: Bool {
        didSet {
            UserDefaults.standard.set(dragLevels, forKey: "dragLevels")
            updateOptions()
        }
    }
    /// Độ mờ của kính tự dựng: 0 là trong nhất, 1 là mờ nhất.
    @Published var frost: Double {
        didSet { UserDefaults.standard.set(frost, forKey: "frost") }
    }

    let browse = WebTab(role: .browse)
    let player = WebTab(role: .player)
    let music = WebTab(role: .music)
    let updater = Updater()
    private let widget = WidgetBridge()
    private let keeper = BackgroundKeeper()
    private let levels = LevelController()
    private var subscriptions = Set<AnyCancellable>()
    private var isInBackground = false
    /// Đã nghe nhạc từ lúc mở app: chỉ khi đó mới đáng giữ app thức ở nền.
    private var hasPlayedMusic = false

    private var files = WebFiles.current()
    /// Xong khi bộ lọc đã gắn vào các trang; trước đó không được nạp trang nào.
    private var filtersReady: Task<Void, Never>?
    private var rules: WKContentRuleList?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var tabs: [WebTab] { [browse, player, music] }

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: ["blockAds": true, "musicAudioOnly": true, "autoPiP": true, "followsDevice": true,
                                     "dragSeek": true, "dragLevels": true, "frost": 0.35])
        blockAds = defaults.bool(forKey: "blockAds")
        musicAudioOnly = defaults.bool(forKey: "musicAudioOnly")
        autoPiP = defaults.bool(forKey: "autoPiP")
        followsDevice = defaults.bool(forKey: "followsDevice")
        dragSeek = defaults.bool(forKey: "dragSeek")
        dragLevels = defaults.bool(forKey: "dragLevels")
        frost = defaults.double(forKey: "frost")
        OrientationController.shared.followsDevice = followsDevice

        player.isSuspended = true
        for tab in tabs {
            tab.onMessage = { [weak self, weak tab] name, value in
                guard let self, let tab else { return }
                self.handle(name, value, from: tab)
            }
        }

        MusicRemote.handler = { [weak self] command in await self?.perform(command) }
        keeper.onExpire = { [weak self] in self?.widget.close() }
        levels.onChange = { [weak self] kind, value in
            #if DEBUG
            NSLog("[dp] mức %@ %.2f", kind.rawValue, value)
            #endif
            self?.player.runApp("showLevel('\(kind.rawValue)', \(value))")
        }
        // Thanh trượt đổi liên tục trong lúc kéo: chờ dừng tay rồi mới báo cho các trang.
        $frost.dropFirst()
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateOptions() }
            .store(in: &subscriptions)

        let filtersReady = Task {
            rules = await Self.compileRules(files.blocklist)
            installFilters()
        }
        self.filtersReady = filtersReady
        Task {
            await filtersReady.value
            tab(selected).loadIfNeeded()
            // Bản tải về lúc này để dành cho lần mở sau, không làm gián đoạn người dùng.
            await updater.check()
        }
    }

    func tab(_ service: Service) -> WebTab {
        service == .video ? browse : music
    }

    // MARK: Tin nhắn từ trang web

    private func handle(_ name: String, _ value: String, from tab: WebTab) {
        #if DEBUG
        NSLog("[dp] %@ %@ %@", tab.role.rawValue, name, value) // kiem-thu.yml đọc để đo khoảng lặng
        #endif
        switch name {
        case "playing":
            // Trang tải xong sau khi người dùng đã đóng video.
            if tab === player, dock == .hidden { player.runApp("stop()"); return }
            // Chỉ một bên được phát tại một thời điểm.
            for other in tabs where other !== tab { other.run("pause()") }
            if tab === music, dock == .mini { closeDock() }
        case "state":
            isVideoPlaying = value == "playing"
            if isVideoPlaying { loadingVideo = nil }
            keepAwake()
        case "open":
            if let url = URL(string: value) { openVideo(url) }
        case "browse":
            if let url = URL(string: value) {
                browse.open(url)
                selected = .video
                dock = .mini
            }
        case "minimize": dock = .mini
        case "rotate": OrientationController.shared.turn(toLandscape: value == "landscape")
        case "scrub": isScrubbing = value == "on"
        case "level": changeLevel(value, in: tab)
        case "swap": openInOtherService(from: tab)
        case "section": section = value
        case "page":
            isMusicPageOpen = value == "open"
            // Ở trang bài đang phát, vuốt xuống là để thu nhỏ chứ không phải "kéo để tải lại".
            music.webView.scrollView.bounces = !isMusicPageOpen
        case "track":
            widget.receive(value)
            if widget.track?.isPlaying == true { hasPlayedMusic = true }
            keepAwake()
        case "share":
            if let url = URL(string: value) { shareRequests.send(url) }
        default: break
        }
    }

    /// `brightness,0.02`, `volume,-0.02` khi ngón tay đang kéo, `end` khi nhấc lên.
    private func changeLevel(_ value: String, in tab: WebTab) {
        let parts = value.split(separator: ",").map(String.init)
        if parts.count == 2, let kind = LevelController.Kind(rawValue: parts[0]), let delta = Double(parts[1]),
           delta.isFinite, let window = tab.webView.window {
            levels.change(kind, by: delta, in: window)
        } else {
            levels.end()
        }
    }

    // MARK: Trình phát video

    /// Địa chỉ xem video trên bản web di động, hoặc nil nếu liên kết không phải video.
    static func watchPage(for link: URL) -> URL? {
        guard var parts = URLComponents(url: link, resolvingAgainstBaseURL: true),
              let host = parts.host, ["m.youtube.com", "www.youtube.com", "youtube.com"].contains(host),
              parts.path == "/watch",
              parts.queryItems?.contains(where: { $0.name == "v" }) == true else { return nil }
        parts.scheme = "https"
        parts.host = "m.youtube.com"
        return parts.url
    }

    func openVideo(_ link: URL) {
        guard let url = Self.watchPage(for: link),
              let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                  .queryItems?.first(where: { $0.name == "v" })?.value else { return }
        player.run("pause()")
        player.isSuspended = false
        loadingVideo = id
        player.open(url)
        dock = .expanded

        // Nếu trang không tự phát được thì vẫn phải bỏ ảnh bìa để người dùng bấm.
        Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if loadingVideo == id { loadingVideo = nil }
        }
    }

    func closeDock() {
        player.runApp("stop()")
        player.isSuspended = true
        loadingVideo = nil
        isVideoPlaying = false
        dock = .hidden
    }

    /// Mở bài/video đang xem ở dịch vụ còn lại.
    func openInOtherService(from source: WebTab) {
        source.webView.evaluateJavaScript("window.__duoplay && window.__duoplay.trackURL()") { [weak self] result, _ in
            guard let self else { return }
            let url = (result as? String).flatMap(URL.init(string:))
            source.run("pause()")
            if source === self.music {
                self.selected = .video
                if let url { self.openVideo(url) }
            } else {
                if source === self.player { self.closeDock() }
                if let url { self.music.load(url) }
                self.selected = .music
            }
        }
    }

    // MARK: Widget

    var widgetStatus: String { widget.status }

    /// Nút trên widget. Kết thúc sau khi trang đã đổi trạng thái, vì ngay sau đó iOS vẽ lại widget.
    private func perform(_ command: MusicCommand) async {
        guard widget.isReady, let track = widget.track else { widget.close(); return }
        let wasPlaying = track.isPlaying
        let revision = widget.revision
        switch command {
        case .toggle: music.runApp(wasPlaying ? "pause()" : "play()")
        case .next: music.runApp("next()")
        case .previous: music.runApp("previous()")
        }
        for _ in 0..<30 where widget.revision == revision {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        // iOS không cho phát khi app nằm nền quá lâu: đổi nút trên widget thành mở app.
        if command == .toggle, !wasPlaying, widget.revision == revision { widget.close() }
        await widget.finishUpdating()
    }

    /// Chạm vào widget: mở tab Nhạc, và phát tiếp nếu bấm nút phát.
    func openLink(_ link: URL) {
        guard link.scheme == MusicLink.open.scheme, link.host == MusicLink.open.host else { return }
        let wantsPlay = link.path == MusicLink.play.path
        Task {
            await filtersReady?.value
            showsSettings = false
            if wantsPlay {
                if widget.isReady { music.runApp("play()") }
                else if let page = widget.track?.page { music.load(page) }
            }
            if dock == .expanded { dock = .mini }
            selected = .music
        }
    }

    #if DEBUG
    func openDemo(_ html: String) {
        Task {
            await filtersReady?.value
            music.loadDemo(html)
            selected = .music
        }
    }
    #endif

    /// App sắp bị đóng: báo cho widget biết bấm phát là phải mở lại app.
    func willTerminate() {
        widget.close()
    }

    // MARK: Vòng đời app

    /// Gọi khi vuốt về màn hình chính: PiP phải bật trước khi app vào nền hẳn.
    func willLeave() {
        guard autoPiP else { return }
        for tab in tabs { tab.run("autoPiP()") }
    }

    /// Bài chỉ có tiếng không vào PiP được, nên nhắc trang phát tiếp ở chế độ nền.
    func didEnterBackground() {
        OrientationController.shared.pause()
        isInBackground = true
        endBackgroundTask()
        backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.endBackgroundTask()
        }
        Task {
            // Nhắc dày ở giây đầu, đúng lúc iOS dừng video: nhắc càng sớm thì khoảng lặng càng ngắn.
            await keepPlaying(every: 50_000_000, times: 24)
            keepAwake() // sau giây đầu, để không chen vào lúc iOS đang chuyển tiếng sang chế độ nền
            await keepPlaying(every: 250_000_000, times: 12)
            endBackgroundTask()
        }
    }

    /// Bài hát hay video đang tạm dừng thì app vẫn phải thức để nút phát ở màn hình khoá và widget có tác dụng.
    private func keepAwake() {
        #if DEBUG
        if CommandLine.arguments.contains("--khong-giu-app") { return } // kiem-thu.yml dùng để so sánh
        #endif
        if isInBackground, dock != .hidden || (widget.isReady && hasPlayedMusic) {
            keeper.hold(isPlaying: isVideoPlaying || widget.track?.isPlaying == true)
        } else {
            keeper.release()
        }
    }

    func didReturn() {
        isInBackground = false
        keepAwake()
        for tab in tabs { tab.run("leaveAutoPiP()") }
        if dock == .expanded { OrientationController.shared.resume() }
        Task { await keepPlaying(every: 50_000_000, times: 24) }
    }

    /// Trang tự biết lúc nào không nên phát lại, ví dụ khi người dùng vừa bấm dừng.
    private func keepPlaying(every interval: UInt64, times: Int) async {
        for _ in 0..<times {
            for tab in tabs { tab.run("keepPlaying()") }
            try? await Task.sleep(nanoseconds: interval)
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: Script và bộ lọc

    /// Nút "Kiểm tra cập nhật": có giao diện mới thì dùng ngay.
    func checkForUpdates() {
        Task {
            if await updater.check() { await useCurrentFiles() }
        }
    }

    func restoreBundledFiles() {
        updater.removeDownloadedFiles()
        Task { await useCurrentFiles() }
    }

    func useDownloadedFiles() {
        Task { await useCurrentFiles() }
    }

    private func useCurrentFiles() async {
        files = WebFiles.current()
        rules = await Self.compileRules(files.blocklist)
        installFilters()
        reloadPages()
        updater.didApplyFiles()
    }

    private var options: PageOptions {
        PageOptions(blockAds: blockAds, audioOnly: musicAudioOnly, dragSeek: dragSeek, dragLevels: dragLevels,
                    frost: frost)
    }

    private func installFilters() {
        for tab in tabs { tab.installFilters(options, rules: rules, files: files) }
    }

    private func updateOptions() {
        for tab in tabs { tab.update(options) }
    }

    private func reloadPages() {
        for tab in tabs { tab.reload() }
    }

    private static func compileRules(_ json: String) async -> WKContentRuleList? {
        await withCheckedContinuation { continuation in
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
