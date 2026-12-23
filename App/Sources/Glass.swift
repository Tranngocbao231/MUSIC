import SwiftUI
import UIKit

extension View {
    /// Nền kính. iOS 26 trở lên dùng Liquid Glass của hệ thống; bản cũ hơn dùng kính tự dựng.
    /// `frost`: 0 là trong nhất, 1 là mờ nhất (chỉ áp dụng cho kính tự dựng).
    @ViewBuilder
    func liquidGlass<S: InsettableShape>(in shape: S, frost: Double) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(GlassPane(shape: shape, frost: frost))
        }
        #else
        background(GlassPane(shape: shape, frost: frost))
        #endif
    }

    /// Nền bảng Cài đặt kiểu mica: kính mờ, ngả theo màu trang đang mở.
    @ViewBuilder
    func micaSheet(tint: Color, frost: Double) -> some View {
        if usesSystemGlass {
            self
        } else {
            presentationBackground { MicaPane(tint: tint, frost: frost) }
        }
    }
}

/// Máy có Liquid Glass của hệ thống hay không.
let usesSystemGlass: Bool = {
    #if compiler(>=6.2)
    if #available(iOS 26.0, *) { return true }
    #endif
    return false
}()

/// Gom các mảnh kính cạnh nhau để iOS 26+ hoà chúng vào nhau khi chuyển động.
struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 8) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Nút lún nhẹ khi chạm.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Kính tự dựng cho iOS 17 và 18

private struct GlassPane<S: InsettableShape>: View {
    let shape: S
    let frost: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            shape.fill(Color(white: 0.14))
                .overlay(shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        } else {
            ZStack {
                AdjustableBlur(intensity: 0.2 + 0.8 * frost)
                Color.black.opacity(0.16 + 0.34 * frost) // giữ chữ trắng đọc được trên nền sáng
                LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .top, endPoint: .center)
            }
            .clipShape(shape)
            // Vệt sáng chạy theo mép, rồi một đường viền tối bao ngoài.
            .overlay(shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.06), .white.opacity(0.45)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                lineWidth: 1
            ))
            .overlay(shape.stroke(Color.black.opacity(0.35), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        }
    }
}

private struct MicaPane: View {
    let tint: Color
    let frost: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(white: 0.11)
        } else {
            ZStack {
                AdjustableBlur(intensity: 0.7 + 0.3 * frost)
                tint.opacity(0.2)
                Color.black.opacity(0.52 + 0.2 * frost) // chữ nhỏ phải đọc được trên nền sặc sỡ
                LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .top, endPoint: .center)
            }
        }
    }
}

/// Lớp làm mờ chỉnh được độ mạnh, điều mà `Material` của SwiftUI không cho phép.
private struct AdjustableBlur: UIViewRepresentable {
    let intensity: Double

    func makeUIView(context: Context) -> BlurView { BlurView() }
    func updateUIView(_ view: BlurView, context: Context) { view.intensity = intensity }
}

private final class BlurView: UIVisualEffectView {
    var intensity: CGFloat = 0.5 {
        didSet { animator?.fractionComplete = intensity }
    }

    // Dừng giữa chừng một hoạt cảnh từ "không mờ" đến "mờ hết" để lấy độ mờ ở giữa.
    private var animator: UIViewPropertyAnimator?

    init() {
        super.init(effect: nil)
        isUserInteractionEnabled = false
        NotificationCenter.default.addObserver(
            self, selector: #selector(rebuild),
            name: UIApplication.willEnterForegroundNotification, object: nil
        )
    }

    required init?(coder: NSCoder) { fatalError("Không dùng storyboard") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        rebuild()
    }

    // iOS xoá hoạt cảnh khi app vào nền, nên phải dựng lại lúc quay về.
    @objc private func rebuild() {
        animator?.stopAnimation(true)
        animator = nil
        guard window != nil else { return }

        effect = nil
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
            self?.effect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        }
        animator.pausesOnCompletion = true
        animator.fractionComplete = intensity
        self.animator = animator
    }
}
