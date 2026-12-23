import Combine
import UIKit
import WebKit

/// Chế độ lặp, với tên mà YouTube Music dùng.
enum RepeatMode: String {
    case off = "NONE", all = "ALL", one = "ONE"
}

/// App có 3 trang web: duyệt YouTube, xem video, và YouTube Music.
enum WebRole: String {
    case browse, player, music

    var homeURL: URL {
        URL(string: self == .music ? "https://music.youtube.com/" : "https://m.youtube.com/")!
    }
}

/// Phần màn hình bị che mà trang web phải chừa ra, tính bằng điểm.
struct PageInsets: Equatable {
    var top: CGFloat = 0
    /// Thanh kính nổi, tính từ đáy màn hình.
    var bottom: CGFloat = 0
    /// Thanh vuốt về màn hình chính.
    var home: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0

    var json: String {
        "{ top: \(top), bottom: \(bottom), home: \(home), left: \(left), right: \(right) }"
    }
}

/// Những mục trong Cài đặt mà script trong trang cần biết.
struct PageOptions: Equatable {
    var blockAds: Bool
    var audioOnly: Bool
    var dragSeek: Bool
    var dragLevels: Bool
    var frost: Double

    var json: String {
        "{ blockAds: \(blockAds), audioOnly: \(audioOnly), dragSeek: \(dragSeek), dragLevels: \(dragLevels), frost: \(frost) }"
    }
}

/// Trang luôn được vẽ tràn viền; chỗ cần chừa do `PageInsets` báo cho script lo.
private final class EdgeToEdgeWebView: WKWebView {
    override var safeAreaInsets: UIEdgeInsets { .zero }
}

/// Một trình duyệt nhúng.
@MainActor
final class WebTab: NSObject, ObservableObject {
    let role: WebRole
    let webView: WKWebView
    /// Tin nhắn dạng `tên:giá trị` từ script trong trang.
    var onMessage: ((_ name: String, _ value: String) -> Void)?
    /// Trang đang bị cất đi: không tự nạp lại, kẻo video phát tiếng trong khi không ai thấy.
    var isSuspended = false

    @Published private(set) var errorMessage: String?
    /// Màu chủ đạo mà trang khai báo, dùng cho vùng thanh trạng thái và bảng Cài đặt.
    @Published private(set) var pageColor = UIColor(white: 15 / 255, alpha: 1)
    /// False khi đang ở trang khác, ví dụ trang đăng nhập Google.
    @Published private(set) var isOnYouTube = true
    /// Trạng thái do trang YouTube Music báo về.
    @Published private(set) var isShuffling = false
    @Published private(set) var repeatMode: RepeatMode = .off

    var insets = PageInsets() {
        didSet {
            guard insets != oldValue else { return }
            installScripts()
            runApp("setInsets(\(insets.json))")
        }
    }

    private var hasLoaded = false
    private var options: PageOptions?
    private var files: WebFiles?

    init(role: WebRole) {
        self.role = role

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default() // dùng chung đăng nhập cho mọi trang
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Tuỳ chọn ẩn của WebKit: không cho trang đang phát ngủ khi app nằm nền, để bấm phát là chạy ngay.
        if role != .browse, configuration.responds(to: Selector(("_setAlwaysRunsAtForegroundPriority:"))) {
            configuration.setValue(true, forKey: "alwaysRunsAtForegroundPriority")
        }
        // Khai báo giống Safari trên máy để nhận đúng bản web di động đầy đủ.
        let version = ProcessInfo.processInfo.operatingSystemVersion
        configuration.applicationNameForUserAgent =
            "Version/\(version.majorVersion).\(version.minorVersion) Mobile/15E148 Safari/604.1"

        webView = EdgeToEdgeWebView(frame: .zero, configuration: configuration)
        super.init()

        configuration.userContentController.add(self, name: "duoplay")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.publisher(for: \.themeColor)
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .assign(to: &$pageColor)
        webView.publisher(for: \.url)
            .map { $0?.host?.hasSuffix("youtube.com") ?? true }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .assign(to: &$isOnYouTube)

        if role == .player {
            webView.scrollView.bounces = false
        } else {
            webView.allowsBackForwardNavigationGestures = true
            let refresh = UIRefreshControl()
            refresh.addTarget(self, action: #selector(pulledToRefresh(_:)), for: .valueChanged)
            webView.scrollView.refreshControl = refresh
        }
    }

    // MARK: Script

    func installFilters(_ options: PageOptions, rules: WKContentRuleList?, files: WebFiles) {
        self.options = options
        self.files = files
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if options.blockAds, let rules { controller.add(rules) }
        installScripts()
    }

    /// Đổi những mục không cần nạp lại trang.
    func update(_ options: PageOptions) {
        guard self.options != nil, options != self.options else { return }
        self.options = options
        installScripts()
        runApp("setOptions(\(options.json))")
    }

    private func installScripts() {
        guard let options, let files else { return }
        let config = "{ role: '\(role.rawValue)', insets: \(insets.json), ...\(options.json) }"
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.addUserScript(WKUserScript(
            source: "window.__duoplayConfig = \(config);\n\(files.core)\n\(files.app)",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
    }

    /// Gọi một hàm trong duoplay.user.js, ví dụ `run("togglePiP()")`.
    func run(_ call: String) {
        guard hasLoaded else { return }
        webView.evaluateJavaScript("window.__duoplay && window.__duoplay.\(call); null", completionHandler: nil)
    }

    /// Gọi một hàm trong app.js, ví dụ `runApp("goTo('shorts')")`.
    func runApp(_ call: String) {
        guard hasLoaded else { return }
        webView.evaluateJavaScript("window.__duoplayApp && window.__duoplayApp.\(call); null", completionHandler: nil)
    }

    // MARK: Mở trang

    func loadIfNeeded() {
        if !hasLoaded { load(role.homeURL) }
    }

    func load(_ url: URL) {
        hasLoaded = true
        errorMessage = nil
        webView.load(URLRequest(url: url))
    }

    #if DEBUG
    func loadDemo(_ html: String) {
        hasLoaded = true
        webView.loadHTMLString(html, baseURL: role.homeURL)
    }
    #endif

    /// Chuyển trang ngay trong trang đang chạy cho nhanh; nếu không được thì mới nạp lại từ đầu.
    func open(_ url: URL) {
        guard hasLoaded, errorMessage == nil,
              let data = try? JSONEncoder().encode(url.absoluteString),
              let address = String(data: data, encoding: .utf8)
        else { load(url); return }
        let call = "!!window.__duoplayApp?.open && (window.__duoplayApp.open(\(address)), true)"
        webView.evaluateJavaScript(call) { [weak self] result, _ in
            if result as? Bool != true { self?.load(url) }
        }
    }

    /// Nạp lại để dùng script và bộ lọc mới. Trang đang cất thì chờ tới lần mở sau.
    func reload() {
        if isSuspended { hasLoaded = false }
        guard hasLoaded else { return }
        errorMessage = nil
        if webView.url == nil { load(role.homeURL) } else { webView.reload() }
    }

    @objc private func pulledToRefresh(_ sender: UIRefreshControl) {
        reload()
        sender.endRefreshing()
    }

    /// Trả về true nếu liên kết phải mở ngoài app.
    private func openExternally(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            // youtube://, itms-appss://... là lời mời mở app khác: bỏ qua.
            return url.scheme != "about" && url.scheme != "blob"
        }
        let host = url.host?.lowercased() ?? ""
        if host.hasSuffix("youtube.com"), url.path == "/redirect",
           let link = URLComponents(url: url, resolvingAgainstBaseURL: false)?
               .queryItems?.first(where: { $0.name == "q" })?.value,
           let target = URL(string: link), target.scheme == "https" || target.scheme == "http" {
            UIApplication.shared.open(target)
            return true
        }
        return false
    }

    /// Ở trang duyệt, video luôn mở trong trình phát riêng.
    private func opensInPlayer(_ action: WKNavigationAction, url: URL) -> Bool {
        guard role == .browse, action.targetFrame?.isMainFrame ?? true,
              PlayerModel.watchPage(for: url) != nil else { return false }
        onMessage?("open", url.absoluteString)
        return true
    }
}

extension WebTab: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let text = message.body as? String else { return }
        // Chỉ tách ở dấu hai chấm đầu tiên vì giá trị có thể là một địa chỉ web.
        let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let value = parts.count > 1 ? parts[1] : ""
        switch parts[0] {
        case "shuffle": isShuffling = value == "on"
        case "repeat": repeatMode = RepeatMode(rawValue: value) ?? .off
        default: onMessage?(parts[0], value)
        }
    }
}

extension WebTab: WKNavigationDelegate {
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        if openExternally(url) || opensInPlayer(navigationAction, url: url) { return .cancel }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        errorMessage = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        let error = error as NSError
        let wasCancelled = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
        let wasBlockedByPolicy = error.domain == "WebKitErrorDomain" && error.code == 102
        if !wasCancelled && !wasBlockedByPolicy { errorMessage = error.localizedDescription }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        reload()
    }
}

extension WebTab: WKUIDelegate {
    // Liên kết mở cửa sổ mới: mở ngay trong trình duyệt hiện tại.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, !openExternally(url),
           !opensInPlayer(navigationAction, url: url) {
            webView.load(navigationAction.request)
        }
        return nil
    }
}
