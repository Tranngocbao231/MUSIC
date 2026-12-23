import CoreImage
import UIKit
import WidgetKit

/// Báo cho widget bài đang phát.
@MainActor
final class WidgetBridge {
    /// Bài gần nhất, kể cả của lần mở app trước.
    private(set) var track: Track?
    /// Trang Nhạc đang mở sẵn bài đó, bấm là phát được ngay.
    private(set) var isReady = false
    /// Tăng mỗi khi bài hoặc trạng thái phát thay đổi.
    private(set) var revision = 0

    private let server = WidgetServer()
    private var isServerBroken = false
    private var pendingUpdate: Task<Void, Never>?
    private var artwork: (address: String, task: Task<Artwork?, Never>)?

    private struct Artwork {
        let cover: Data
        let backdrop: Data
    }

    init() {
        track = UserDefaults.standard.data(forKey: Self.trackKey)
            .flatMap { try? JSONDecoder().decode(Track.self, from: $0) }
        close() // app vừa mở: chưa có trang nào sẵn sàng phát
    }
    private static let trackKey = "lastTrack"

    /// Dòng "Widget nghe nhạc" trong Cài đặt.
    var status: String {
        let isInstalled = Bundle.main.builtInPlugInsURL.map {
            FileManager.default.fileExists(atPath: $0.appending(path: "DuoPlayWidget.appex").path)
        }
        if isInstalled != true { return "Bị bỏ khi cài" }
        if isServerBroken { return "Không nối được" }
        guard let lastFetch = server.lastFetch else { return "Chưa nhận bài nào" }
        return "Nhận bài lúc \(lastFetch.formatted(date: .omitted, time: .shortened))"
    }

    /// Tin `track:` từ trang YouTube Music.
    func receive(_ json: String) {
        guard json != "null" else { close(); return }
        guard let new = try? JSONDecoder().decode(Track.self, from: Data(json.utf8)) else { return }
        if new.id != track?.id || new.isPlaying != track?.isPlaying || !isReady { revision += 1 }
        track = new
        isReady = true
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: Self.trackKey)
        stayAwake()

        // Lúc đổi bài trang báo nhiều lần liền nhau: gom lại, và chờ có ảnh bìa rồi mới báo.
        let updatedAt = Date.now
        pendingUpdate?.cancel()
        pendingUpdate = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            let art = await loadArtwork(new.image)
            let now = NowPlaying(track: new, updatedAt: updatedAt, cover: art?.cover, backdrop: art?.backdrop)
            guard !Task.isCancelled, let payload = try? JSONEncoder().encode(now) else { return }
            let isOpen = await server.publish(payload)
            guard !Task.isCancelled else { return }
            isServerBroken = !isOpen
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetChannel.widgetKind)
        }
    }

    /// Trang Nhạc không còn sẵn sàng. Widget không nối được nữa nên nút phát của nó đổi thành mở app.
    func close() {
        pendingUpdate?.cancel()
        isReady = false
        track?.isPlaying = false
        server.stop()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetChannel.widgetKind)
    }

    /// Chờ báo xong thay đổi gần nhất.
    func finishUpdating() async {
        await pendingUpdate?.value
    }

    /// Nhạc vừa dừng ở chế độ nền là iOS cho app ngủ, có khi trước lúc widget kịp tới lấy.
    private func stayAwake() {
        let id = UIApplication.shared.beginBackgroundTask()
        Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            UIApplication.shared.endBackgroundTask(id)
        }
    }

    // MARK: Ảnh bìa

    private func loadArtwork(_ address: String) async -> Artwork? {
        if let artwork, artwork.address == address { return await artwork.task.value }
        let task = Task.detached { () -> Artwork? in
            guard let url = URL(string: address) else { return nil }
            let request = URLRequest(url: url, timeoutInterval: 5)
            guard let (data, _) = try? await URLSession.shared.data(for: request),
                  let image = UIImage(data: data) else { return nil }
            return Self.render(image)
        }
        artwork = (address, task)
        let result = await task.value
        if result == nil, artwork?.address == address { artwork = nil } // lần sau thử tải lại
        return result
    }

    private nonisolated static func render(_ image: UIImage) -> Artwork? {
        // Cắt vuông ở giữa: ảnh của video là hình ngang.
        func square(_ side: CGFloat) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let scale = side / min(image.size.width, image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
                image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                                      width: size.width, height: size.height))
            }
        }
        guard image.size.width > 0, image.size.height > 0,
              let small = square(160).cgImage, let cover = square(360).jpegData(compressionQuality: 0.85) else { return nil }

        let source = CIImage(cgImage: small)
        let blurred = source.clampedToExtent().applyingGaussianBlur(sigma: 16)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.5])
        // Khi app ở nền iOS cấm dùng GPU, nên làm mờ bằng CPU.
        let context = CIContext(options: [.useSoftwareRenderer: true])
        guard let output = context.createCGImage(blurred, from: source.extent),
              let backdrop = UIImage(cgImage: output).jpegData(compressionQuality: 0.8) else { return nil }
        return Artwork(cover: cover, backdrop: backdrop)
    }
}
