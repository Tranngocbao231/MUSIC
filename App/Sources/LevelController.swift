import MediaPlayer
import UIKit

/// Chỉnh độ sáng và âm lượng khi kéo dọc trên video toàn màn hình.
///
/// iOS chỉ cho app đổi âm lượng qua thanh trượt của `MPVolumeView`, nên lúc kéo thì đặt một thanh ở ngoài màn hình.
/// Kéo xong phải gỡ ra ngay: còn thanh đó thì iOS không hiện mức âm lượng khi bấm nút cứng.
@MainActor
final class LevelController {
    enum Kind: String {
        case brightness, volume
    }

    /// Mức mới, từ 0 tới 1.
    var onChange: ((Kind, CGFloat) -> Void)?

    private let volumeView: MPVolumeView = {
        let view = MPVolumeView(frame: CGRect(x: -400, y: -400, width: 200, height: 40))
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }()
    private var removal: Task<Void, Never>?
    /// Mức đang kéo. Giữ riêng vì iOS làm tròn số đọc lại, kéo chậm sẽ không nhích được.
    private var brightness: CGFloat?
    private var volume: CGFloat?
    /// Quãng đã kéo trong lúc chờ đọc âm lượng hiện tại.
    private var pendingVolume: CGFloat = 0

    func change(_ kind: Kind, by delta: CGFloat, in window: UIWindow) {
        switch kind {
        case .brightness:
            let screen = window.windowScene?.screen ?? .main
            let value = Self.clamp((brightness ?? screen.brightness) + delta)
            brightness = value
            screen.brightness = value
            onChange?(.brightness, value)
        case .volume:
            removal?.cancel()
            removal = nil
            pendingVolume += delta
            if volumeView.superview == nil {
                window.addSubview(volumeView)
                readVolume()
            }
            applyVolume()
        }
    }

    func end() {
        brightness = nil
        guard volumeView.superview != nil else { return }
        removal = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.volumeView.removeFromSuperview()
            self.volume = nil
            self.pendingVolume = 0
        }
    }

    private var slider: UISlider? {
        volumeView.subviews.lazy.compactMap { $0 as? UISlider }.first
    }

    /// Thanh trượt vừa đặt vào màn hình thì một lúc sau mới có mức thật.
    private func readVolume() {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard let self, let slider = self.slider else { return }
            self.volume = CGFloat(slider.value)
            self.applyVolume()
        }
    }

    private func applyVolume() {
        guard let volume, let slider else { return }
        let value = Self.clamp(volume + pendingVolume)
        pendingVolume = 0
        self.volume = value
        slider.setValue(Float(value), animated: false)
        onChange?(.volume, value)
    }

    private static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }
}
