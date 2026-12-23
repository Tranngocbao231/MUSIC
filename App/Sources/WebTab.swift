import Combine
import SwiftUI
import UIKit
import WebKit

/// Chế độ lặp, với tên mà YouTube Music dùng.
enum RepeatMode: String {
    case off = "NONE", all = "ALL", one = "ONE"
}

/// Một trình duyệt nhúng, dành riêng cho YouTube hoặc YouTube Music.
@MainActor
final class WebTab: NSObject, ObservableObject {
    let service: Service
    let webView: WKWebView
    var onPlaying: (() -> Void)?

    @Published var errorMessage: String?
    /// Màu chủ đạo mà trang khai báo, dùng để nhuộm nền kính.
    @Published private(set) var pageColor: Color = .black
    /// Trạng thái do trang YouTube Music báo về.
    @Published private(set) var isShuffling = false
    @Published private(set) var repeatMode: RepeatMode = .off

    private var hasLoaded = false

    private static let script: String = {
        guard let url = Bundle.main.url(forResource: "duoplay.user", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            fatalError("Thiếu duoplay.user.js trong app")
        }
        return source
    }()

    init(service: Service) {
        self.service = service

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default() // dùng chung đăng nhập cho cả hai
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Khai báo giống Safari trên máy để nhận đúng bản web di động đầy đủ.
        let version = ProcessInfo.processInfo.operatingSystemVersion
        configuration.applicationNameForUserAgent =
            "Version/\(version.majorVersion).\(version.minorVersion) Mobile/15E148 Safari/604.1"

        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()

        configuration.userContentController.add(self, name: "duoplay")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.publisher(for: \.themeColor)
            .map { Color(uiColor: $0 ?? .black) }
            .receive(on: DispatchQueue.main)
            .assign(to: &$pageColor)

        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulledToRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
    }

    func installFilters(blockAds: Bool, rules: WKContentRuleList?) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.removeAllContentRuleLists()
        if blockAds, let rules { controller.add(rules) }
        controller.addUserScript(WKUserScript(
            source: "window.__duoplayConfig = { blockAds: \(blockAds) };\n" + Self.script,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
    }

    func loadIfNeeded() {
        if !hasLoaded { load(service.homeURL) }
    }

    func load(_ url: URL) {
        hasLoaded = true
        errorMessage = nil
        webView.load(URLRequest(url: url))
    }

    func reload() {
        guard hasLoaded else { return }
        errorMessage = nil
        if webView.url == nil { load(service.homeURL) } else { webView.reload() }
    }

    /// Gọi một hàm trong duoplay.user.js, ví dụ `run("togglePiP()")`.
    func run(_ call: String) {
        guard hasLoaded else { return }
        webView.evaluateJavaScript("window.__duoplay && window.__duoplay.\(call); null", completionHandler: nil)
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
}

extension WebTab: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let text = message.body as? String else { return }
        let parts = text.components(separatedBy: ":")
        let value = parts.count > 1 ? parts[1] : ""
        switch parts[0] {
        case "playing": onPlaying?()
        case "shuffle": isShuffling = value == "on"
        case "repeat": repeatMode = RepeatMode(rawValue: value) ?? .off
        default: break
        }
    }
}

extension WebTab: WKNavigationDelegate {
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        if openExternally(url) { return .cancel }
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
        if let url = navigationAction.request.url, !openExternally(url) {
            webView.load(navigationAction.request)
        }
        return nil
    }
}

/// Trang web tràn xuống dưới thanh kính, nhưng coi `bottomInset` là vùng bị che
/// nên các nút cố định ở đáy trang vẫn nằm phía trên thanh.
struct WebPane: UIViewControllerRepresentable {
    let tab: WebTab
    let bottomInset: CGFloat

    func makeUIViewController(context: Context) -> WebController {
        WebController(webView: tab.webView)
    }

    func updateUIViewController(_ controller: WebController, context: Context) {
        controller.additionalSafeAreaInsets.bottom = bottomInset
    }
}

final class WebController: UIViewController {
    private let webView: WKWebView

    init(webView: WKWebView) {
        self.webView = webView
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Không dùng storyboard") }

    override func loadView() { view = webView }
}
