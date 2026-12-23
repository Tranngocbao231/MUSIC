import Combine
import UIKit

/// Trình phát video. Kéo xuống thì thu nhỏ về góc dưới bên phải, chạm vào thì mở lại.
///
/// Trang web bên trong luôn giữ nguyên kích thước; chỉ khung ngoài co lại, nên kéo mượt và video không khựng.
final class DockView: UIView, UIGestureRecognizerDelegate {
    var safeTop: CGFloat = 0
    var miniFrame = CGRect.zero
    var isLandscape = false

    private let model: PlayerModel
    private let backdrop = UIView()
    private let card = UIView()
    private let page: PageView
    private let cover = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let miniControls = UIView()
    private let playButton = UIButton(type: .system)
    private let pan = UIPanGestureRecognizer()
    private var subscriptions = Set<AnyCancellable>()

    private var state: DockState = .hidden
    /// 0: mở hết màn hình. 1: thu nhỏ hẳn.
    private var progress: CGFloat = 0
    /// Khung đang bị ngón tay đẩy lệch khỏi chỗ của nó.
    private var offset = CGPoint.zero

    init(model: PlayerModel) {
        self.model = model
        page = PageView(tab: model.player)
        super.init(frame: .zero)
        isHidden = true

        backdrop.backgroundColor = .black
        backdrop.isUserInteractionEnabled = false
        addSubview(backdrop)

        card.clipsToBounds = true
        card.backgroundColor = .black
        card.layer.cornerCurve = .continuous
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        addSubview(card)

        page.layer.anchorPoint = .zero
        card.addSubview(page)

        cover.backgroundColor = .black
        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.isHidden = true
        spinner.color = .white
        cover.addSubview(spinner)
        page.addSubview(cover)

        setUpMiniControls()

        pan.addTarget(self, action: #selector(panned))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        card.addGestureRecognizer(pan)
        model.player.webView.scrollView.panGestureRecognizer.require(toFail: pan)

        model.$loadingVideo.removeDuplicates()
            .sink { [weak self] id in self?.showCover(for: id) }
            .store(in: &subscriptions)
        model.$isVideoPlaying.removeDuplicates()
            .sink { [weak self] playing in self?.updatePlayButton(playing: playing) }
            .store(in: &subscriptions)
    }

    required init?(coder: NSCoder) { fatalError("Không dùng storyboard") }

    /// Chỉ nhận chạm ở đúng chỗ khung video, để trang bên dưới vẫn dùng được khi video thu nhỏ.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        state != .hidden && card.frame.contains(point)
    }

    // MARK: Bố cục

    override func layoutSubviews() {
        super.layoutSubviews()
        place()
    }

    private var videoSize: CGSize {
        CGSize(width: bounds.width, height: isLandscape ? bounds.height : bounds.width * 9 / 16)
    }

    private func place() {
        guard bounds.width > 0 else { return }
        func mix(_ full: CGFloat, _ mini: CGFloat) -> CGFloat { full + (mini - full) * progress }

        let frame = CGRect(x: mix(0, miniFrame.minX) + offset.x, y: mix(0, miniFrame.minY) + offset.y,
                           width: mix(bounds.width, miniFrame.width), height: mix(bounds.height, miniFrame.height))
        let scale = frame.width / bounds.width
        backdrop.frame = bounds
        backdrop.alpha = offset.y > 0 ? 0 : 0.6 * (1 - progress)
        card.frame = frame
        card.layer.cornerRadius = 14 * progress
        card.layer.borderWidth = progress == 0 ? 0 : 0.5

        page.bounds = CGRect(origin: .zero, size: bounds.size)
        page.transform = CGAffineTransform(scaleX: scale, y: scale)
        // Khi thu nhỏ, vùng thanh trạng thái phía trên video trượt dần ra khỏi khung.
        page.center = CGPoint(x: 0, y: -safeTop * scale * progress)

        cover.frame = CGRect(origin: CGPoint(x: 0, y: safeTop), size: videoSize)
        spinner.center = CGPoint(x: cover.bounds.midX, y: cover.bounds.midY)

        miniControls.frame = card.bounds
        miniControls.alpha = max(0, (progress - 0.6) / 0.4)
    }

    // MARK: Đổi trạng thái

    func show(_ newState: DockState) {
        let previous = state
        state = newState
        page.isUserInteractionEnabled = newState == .expanded
        miniControls.isUserInteractionEnabled = newState == .mini
        page.accessibilityElementsHidden = newState != .expanded
        accessibilityViewIsModal = newState == .expanded

        if newState == .hidden {
            guard previous != .hidden else { return }
            close()
            return
        }
        if previous == .hidden { // trượt lên từ đáy màn hình
            isHidden = false
            card.alpha = 1
            progress = 0
            offset = CGPoint(x: 0, y: bounds.height)
            place()
        }
        if newState == .expanded { model.player.runApp("setMini(false)") }
        animate {
            self.progress = newState == .mini ? 1 : 0
            self.offset = .zero
            self.card.alpha = 1
        } completion: {
            if self.state == .mini { self.model.player.runApp("setMini(true)") }
        }
    }

    private func close() {
        // Đẩy tiếp theo hướng ngón tay vừa vuốt; nếu bấm nút đóng thì chìm xuống.
        let sideways = abs(offset.x) > abs(offset.y)
        animate {
            if sideways { self.offset.x += self.offset.x < 0 ? -200 : 200 } else { self.offset.y += 120 }
            self.card.alpha = 0
        } completion: {
            guard self.state == .hidden else { return }
            self.isHidden = true
            self.offset = .zero
        }
    }

    private func animate(_ changes: @escaping () -> Void, completion: @escaping () -> Void) {
        UIView.animate(withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            changes()
            self.place()
        } completion: { _ in completion() }
    }

    /// Về đúng chỗ của `newState`, kể cả khi trạng thái không đổi (kéo chưa đủ xa).
    private func settle(_ newState: DockState) {
        if model.dock == newState { show(newState) } else { model.dock = newState }
    }

    // MARK: Kéo

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        switch state {
        case .expanded:
            let video = CGRect(origin: CGPoint(x: 0, y: safeTop), size: videoSize)
            return !isLandscape && video.contains(touch.location(in: self))
        case .mini: return !(touch.view is UIControl)
        case .hidden: return false
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, state == .expanded else { return true }
        let speed = pan.velocity(in: self)
        return !model.isScrubbing && speed.y > abs(speed.x)
    }

    @objc private func panned() {
        let move = pan.translation(in: self)
        let speed = pan.velocity(in: self)
        let travel = max(miniFrame.minY, 1)
        let hasEnded = pan.state == .ended
        guard hasEnded || pan.state == .changed else {
            if pan.state == .cancelled || pan.state == .failed { settle(state) }
            return
        }

        if state == .expanded {
            progress = min(max(move.y / travel, 0), 1)
            if hasEnded {
                settle(speed.y > 600 || (progress > 0.3 && speed.y > -300) ? .mini : .expanded)
                return
            }
        } else if state == .mini {
            let goesUp = move.y < 0 && abs(move.y) > abs(move.x)
            progress = goesUp ? 1 - min(-move.y / travel, 1) : 1
            offset = goesUp ? .zero : CGPoint(x: move.x, y: max(move.y, 0))
            card.alpha = 1 - min(hypot(offset.x, offset.y) / 300, 0.6)
            if hasEnded {
                let flung = abs(offset.x) > 90 || abs(speed.x) > 800 || offset.y > 60 || speed.y > 800
                if goesUp { settle(speed.y < -500 || progress < 0.75 ? .expanded : .mini) }
                else if flung { model.closeDock() }
                else { settle(.mini) }
                return
            }
        }
        place()
    }

    // MARK: Nút trên khung thu nhỏ

    private func setUpMiniControls() {
        miniControls.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(expand)))
        card.addSubview(miniControls)

        let closeButton = UIButton(type: .system)
        style(closeButton, icon: "xmark", label: "Đóng video")
        closeButton.addAction(UIAction { [weak self] _ in self?.model.closeDock() }, for: .touchUpInside)
        playButton.addAction(UIAction { [weak self] _ in self?.model.player.runApp("togglePlay()") }, for: .touchUpInside)

        for button in [closeButton, playButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            miniControls.addSubview(button)
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: 44),
                button.heightAnchor.constraint(equalToConstant: 44),
            ])
        }
        // Ưu tiên thấp: lúc khung đang co giãn, kích thước tạm thời có thể nhỏ hơn các nút.
        let constraints = [
            closeButton.topAnchor.constraint(equalTo: miniControls.topAnchor, constant: 2),
            closeButton.trailingAnchor.constraint(equalTo: miniControls.trailingAnchor, constant: -2),
            playButton.leadingAnchor.constraint(equalTo: miniControls.leadingAnchor, constant: 2),
            playButton.bottomAnchor.constraint(equalTo: miniControls.bottomAnchor, constant: -2),
        ]
        constraints.forEach { $0.priority = .defaultHigh }
        NSLayoutConstraint.activate(constraints)

        miniControls.accessibilityElements = [playButton, closeButton]
        miniControls.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Mở lại video") { [weak self] _ in self?.expand(); return true },
        ]
    }

    private func style(_ button: UIButton, icon: String, label: String) {
        var look = UIButton.Configuration.plain()
        look.image = UIImage(systemName: icon)
        look.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        look.baseForegroundColor = .white
        look.contentInsets = .zero
        look.background.visualEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        look.background.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        look.background.strokeColor = UIColor.white.withAlphaComponent(0.4)
        look.background.strokeWidth = 0.5
        look.background.cornerRadius = 16
        look.background.backgroundInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        look.cornerStyle = .fixed
        button.configuration = look
        button.accessibilityLabel = label
    }

    private func updatePlayButton(playing: Bool) {
        style(playButton, icon: playing ? "pause.fill" : "play.fill", label: playing ? "Tạm dừng" : "Phát")
    }

    @objc private func expand() {
        model.dock = .expanded
    }

    // MARK: Ảnh bìa trong lúc chờ

    private func showCover(for id: String?) {
        cover.isHidden = id == nil
        cover.image = nil
        guard let id, let url = URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") else {
            spinner.stopAnimating()
            return
        }
        spinner.startAnimating()
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let self, self.model.loadingVideo == id else { return }
            self.cover.image = UIImage(data: data)
        }
    }
}
