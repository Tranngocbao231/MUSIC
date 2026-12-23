import CoreImage
import UIKit
import WidgetKit

/// Ghi bài đang phát ra vùng nhớ chung để widget vẽ.
@MainActor
final class WidgetBridge {
    private(set) var now = SharedStore.load()
    /// Tăng mỗi khi bài hoặc trạng thái phát thay đổi.
    private(set) var revision = 0

    private var pendingSave: Task<Void, Never>?
    private var artwork: (address: String, task: Task<Artwork?, Never>)?

    private struct Artwork {
        let cover: Data
        let backdrop: Data
    }

    /// Dòng "Widget" trong Cài đặt.
    static var status: String {
        let plugins = Bundle.main.builtInPlugInsURL
        let isInstalled = plugins.map { FileManager.default.fileExists(atPath: $0.appending(path: "DuoPlayWidget.appex").path) }
        if isInstalled != true { return "Bị bỏ khi cài" }
        return SharedStore.directory == nil ? "Không nối được" : "Sẵn sàng"
    }

    init() {
        close() // app vừa mở: chưa có trang nào sẵn sàng phát
    }

    /// Tin `track:` từ trang YouTube Music.
    func receive(_ json: String) {
        guard json != "null" else { close(); return }
        guard let track = try? JSONDecoder().decode(Track.self, from: Data(json.utf8)) else { return }
        if track.id != now?.track.id || track.isPlaying != now?.track.isPlaying { revision += 1 }
        now = NowPlaying(track: track, updatedAt: .now, isReady: true)

        // Lúc đổi bài trang báo nhiều lần liền nhau: gom lại, và chờ có ảnh bìa rồi mới vẽ.
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            let art = await loadArtwork(track.image)
            guard !Task.isCancelled, let now else { return }
            SharedStore.save(cover: art?.cover, backdrop: art?.backdrop)
            SharedStore.save(now)
            WidgetCenter.shared.reloadTimelines(ofKind: SharedStore.widgetKind)
        }
    }

    /// Trang Nhạc không còn sẵn sàng. Vẫn giữ tên bài để lần sau mở lại đúng bài đó.
    func close() {
        pendingSave?.cancel()
        guard var now else { return }
        now.isReady = false
        now.track.isPlaying = false
        self.now = now
        SharedStore.save(now)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedStore.widgetKind)
    }

    /// Chờ ghi xong thay đổi gần nhất.
    func finishSaving() async {
        await pendingSave?.value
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
