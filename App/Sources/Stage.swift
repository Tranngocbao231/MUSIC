import Combine
import SwiftUI
import UIKit
import WebKit

/// Sân khấu của app, xếp từ dưới lên: hai trang YouTube và YouTube Music, thanh kính, trình phát video.
///
/// Dùng UIKit vì trình phát phải kéo, thu nhỏ được mà trang web bên trong không bị vẽ lại.
struct StageView: UIViewControllerRepresentable {
    let model: PlayerModel

    func makeUIViewController(context: Context) -> StageController { StageController(model: model) }
    func updateUIViewController(_ controller: StageController, context: Context) {}
}

final class StageController: UIViewController {
    private static let barHeight: CGFloat = 52

    private let model: PlayerModel
    private let browsePage: PageView
    private let musicPage: PageView
    private let bar: UIHostingController<AnyView>
    private let dock: DockView
    private var subscriptions = Set<AnyCancellable>()

    init(model: PlayerModel) {
        self.model = model
        browsePage = PageView(tab: model.browse)
        musicPage = PageView(tab: model.music)
        bar = UIHostingController(rootView: AnyView(ControlBar(updater: model.updater).environmentObject(model)))
        dock = DockView(model: model)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Không dùng storyboard") }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black

        // Giữ cả hai trang trong cây view: gỡ ra là WebKit dừng nhạc.
        view.addSubview(musicPage)
        view.addSubview(browsePage)

        addChild(bar)
        bar.safeAreaRegions = []
        bar.view.backgroundColor = .clear
        view.addSubview(bar.view)
        bar.didMove(toParent: self)

        view.addSubview(dock)
        observeModel()
    }

    private func observeModel() {
        model.$selected.removeDuplicates().sink { [weak self] service in
            guard let self else { return }
            let isVideo = service == .video
            self.view.sendSubviewToBack(isVideo ? self.musicPage : self.browsePage)
            self.browsePage.accessibilityElementsHidden = !isVideo
            self.musicPage.accessibilityElementsHidden = isVideo
            self.layoutStage(selected: service)
        }.store(in: &subscriptions)

        // Trang bài đang phát của Music có nút ở sát đáy: cất thanh kính đi.
        model.$selected.combineLatest(model.$isMusicPageOpen)
            .map { $0 == .music && $1 }
            .removeDuplicates()
            .sink { [weak self] hidden in self?.setBarHidden(hidden) }
            .store(in: &subscriptions)

        model.$dock.removeDuplicates().sink { [weak self] state in
            guard let self else { return }
            self.dock.show(state)
            self.browsePage.isUserInteractionEnabled = state != .expanded
            self.musicPage.isUserInteractionEnabled = state != .expanded
            if state == .expanded { OrientationController.shared.begin() } else { OrientationController.shared.end() }
        }.store(in: &subscriptions)

        // Trang đăng nhập Google không biết chừa tai thỏ nên phải đặt thấp xuống.
        model.music.$isOnYouTube.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.view.setNeedsLayout() }
        }.store(in: &subscriptions)

        model.shareRequests.sink { [weak self] url in self?.share(url) }.store(in: &subscriptions)
    }

    private func setBarHidden(_ hidden: Bool) {
        bar.view.isUserInteractionEnabled = !hidden
        bar.view.accessibilityElementsHidden = hidden
        UIView.animate(withDuration: 0.25) {
            self.bar.view.alpha = hidden ? 0 : 1
            self.bar.view.transform = hidden ? CGAffineTransform(translationX: 0, y: 40) : .identity
        }
    }

    private func share(_ url: URL) {
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80,
                                                                 width: 1, height: 1)
        (presentedViewController ?? self).present(sheet, animated: true)
    }

    // MARK: Bố cục

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutStage(selected: model.selected)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()
    }

    private func layoutStage(selected: Service) {
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let safe = view.window?.safeAreaInsets ?? view.safeAreaInsets
        let isPhoneLandscape = traitCollection.userInterfaceIdiom == .phone && size.width > size.height

        model.player.insets = PageInsets(top: isPhoneLandscape ? 0 : safe.top, bottom: safe.bottom,
                                         home: safe.bottom, left: safe.left, right: safe.right)
        dock.isLandscape = isPhoneLandscape
        dock.safeTop = isPhoneLandscape ? 0 : safe.top

        // Khi iPhone nằm ngang, video che hết màn hình. Để yên các trang phía dưới
        // thì lúc quay lại chúng vẫn ở đúng chỗ đang cuộn.
        if !isPhoneLandscape {
            let barMargin: CGFloat = safe.bottom > 0 ? 22 : 10
            let barTop = size.height - barMargin - Self.barHeight
            let covered = barMargin + Self.barHeight + 6

            browsePage.frame = view.bounds
            browsePage.topGap = safe.top
            model.browse.insets = PageInsets(top: 0, bottom: covered, home: safe.bottom)

            musicPage.frame = view.bounds
            musicPage.topGap = model.music.isOnYouTube ? 0 : safe.top
            model.music.insets = PageInsets(top: safe.top, bottom: covered, home: safe.bottom)
            // Vòng xoay "kéo để tải lại" của trang tràn viền phải nằm dưới tai thỏ.
            model.music.webView.scrollView.refreshControl?.bounds.origin.y = -safe.top

            let barWidth = min(size.width - 24, 480)
            // Đặt bounds và center chứ không đặt frame, vì thanh có thể đang được dịch đi để ẩn.
            bar.view.bounds = CGRect(x: 0, y: 0, width: barWidth, height: Self.barHeight)
            bar.view.center = CGPoint(x: size.width / 2, y: barTop + Self.barHeight / 2)

            // Video thu nhỏ nằm trên thanh kính; ở tab Nhạc thì nằm trên cả thanh bài hát.
            let miniSize = CGSize(width: 200, height: 112.5)
            let miniBottom = barTop - (selected == .music ? 84 : 10)
            dock.miniFrame = CGRect(x: size.width - 12 - miniSize.width, y: miniBottom - miniSize.height,
                                    width: miniSize.width, height: miniSize.height)
        }
        dock.frame = view.bounds
        dock.setNeedsLayout()
    }
}

/// Khung chứa một trang web, kèm vùng thanh trạng thái cùng màu trang và màn hình báo lỗi.
final class PageView: UIView {
    private let tab: WebTab
    private let errorView = UIContentUnavailableView(configuration: .empty())
    private var subscriptions = Set<AnyCancellable>()

    var topGap: CGFloat = 0 {
        didSet { if topGap != oldValue { setNeedsLayout() } }
    }

    init(tab: WebTab) {
        self.tab = tab
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(tab.webView)
        errorView.backgroundColor = .black
        errorView.isHidden = true
        addSubview(errorView)

        if tab.role == .player {
            backgroundColor = .black
        } else {
            tab.$pageColor.sink { [weak self] color in self?.backgroundColor = color }.store(in: &subscriptions)
        }
        tab.$errorMessage.removeDuplicates().sink { [weak self] message in self?.show(error: message) }
            .store(in: &subscriptions)
    }

    required init?(coder: NSCoder) { fatalError("Không dùng storyboard") }

    private func show(error message: String?) {
        errorView.isHidden = message == nil
        guard let message else { return }
        var content = UIContentUnavailableConfiguration.empty()
        content.image = UIImage(systemName: "wifi.exclamationmark")
        content.text = "Không tải được trang"
        content.secondaryText = message
        content.button = .borderedProminent()
        content.button.title = "Thử lại"
        content.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.tab.reload() }
        errorView.configuration = content
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = CGRect(x: 0, y: topGap, width: bounds.width, height: bounds.height - topGap)
        tab.webView.frame = area
        errorView.frame = area
    }
}
