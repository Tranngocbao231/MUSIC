import CoreMotion
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationController.shared.mask
    }
}

/// iPhone: app luôn dọc, chỉ trang xem video mới được xoay ngang.
///
/// Tự đọc cảm biến thay vì chờ iOS xoay, vì khi bật khoá xoay thì iOS không báo gì cả.
/// iPad để hệ thống tự lo.
@MainActor
final class OrientationController {
    static let shared = OrientationController()

    /// Xoay theo tay cầm kể cả khi khoá xoay đang bật.
    var followsDevice = true
    private(set) var mask: UIInterfaceOrientationMask

    private let isPhone = UIDevice.current.userInterfaceIdiom == .phone
    private let motion = CMMotionManager()
    /// Hướng máy đang được cầm, và hướng mới đang chờ xác nhận.
    private var held: UIInterfaceOrientation = .portrait
    private var pending: UIInterfaceOrientation = .portrait
    private var steadySamples = 0

    private init() {
        mask = UIDevice.current.userInterfaceIdiom == .phone ? .portrait : .all
    }

    /// Bắt đầu cho xoay: gọi khi video mở hết màn hình.
    func begin() {
        guard isPhone else { return }
        held = .portrait
        if !followsDevice { apply(.allButUpsideDown) }
        resume()
    }

    /// Trở về dọc: gọi khi video thu nhỏ hoặc đóng.
    func end() {
        guard isPhone else { return }
        pause()
        apply(.portrait)
    }

    func pause() {
        motion.stopAccelerometerUpdates()
    }

    func resume() {
        guard isPhone, motion.isAccelerometerAvailable, !motion.isAccelerometerActive else { return }
        motion.accelerometerUpdateInterval = 0.1
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let force = data?.acceleration else { return }
            let (x, y) = (force.x, force.y)
            MainActor.assumeIsolated { self?.sample(x: x, y: y) }
        }
    }

    /// Nút toàn màn hình trong trình phát.
    func turn(toLandscape: Bool) {
        guard isPhone else { return }
        if toLandscape {
            apply(held == .landscapeLeft ? .landscapeLeft : .landscapeRight)
        } else {
            apply(.portrait)
        }
    }

    private func sample(x: Double, y: Double) {
        let now: UIInterfaceOrientation
        if abs(x) > 0.65, abs(x) > abs(y) * 1.5 {
            now = x < 0 ? .landscapeRight : .landscapeLeft
        } else if y < -0.6, abs(y) > abs(x) * 1.5 {
            now = .portrait
        } else {
            steadySamples = 0 // đang nằm phẳng hoặc nghiêng dở: chưa đổi
            return
        }
        steadySamples = now == pending ? steadySamples + 1 : 1
        pending = now
        guard now != held, steadySamples >= 3 else { return }
        held = now

        if followsDevice {
            switch now {
            case .landscapeLeft: apply(.landscapeLeft)
            case .landscapeRight: apply(.landscapeRight)
            default: apply(.portrait)
            }
        } else if now.isLandscape == mask.isDisjoint(with: .landscape) {
            // Hết lý do ép hướng: trả quyền xoay lại cho hệ thống.
            apply(.allButUpsideDown)
        }
    }

    private func apply(_ newMask: UIInterfaceOrientationMask) {
        guard newMask != mask else { return }
        mask = newMask
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: newMask)) { error in
                print("Không xoay được màn hình: \(error)")
            }
        }
    }
}
