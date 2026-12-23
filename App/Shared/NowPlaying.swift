import Foundation

/// Bài mà trang YouTube Music báo về (xem `setUpTrackReports` trong app.js).
struct Track: Codable, Equatable {
    var id: String
    var list: String
    var title: String
    var artist: String
    var image: String
    var isPlaying: Bool
    var position: Double
    var duration: Double

    /// Trang mở lại đúng bài này.
    var page: URL? {
        var parts = URLComponents(string: "https://music.youtube.com/watch")
        parts?.queryItems = [URLQueryItem(name: "v", value: id)]
        if !list.isEmpty { parts?.queryItems?.append(URLQueryItem(name: "list", value: list)) }
        return parts?.url
    }
}

/// Những gì widget cần để vẽ: app ghi, widget đọc.
struct NowPlaying: Codable, Equatable {
    var track: Track
    /// Lúc ghi `track.position`.
    var updatedAt: Date
    /// Trang Nhạc còn mở trong app, nên nút trên widget bấm là chạy ngay, không phải mở app.
    var isReady: Bool
}

/// Vùng nhớ chung giữa app và widget.
enum SharedStore {
    static let widgetKind = "DuoPlayMusic"
    /// Nil khi công cụ cài đặt không cấp vùng nhớ chung.
    static let directory: URL? = appGroup.flatMap {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
    }

    /// SideStore thêm mã tài khoản vào sau tên nhóm, nên phải đọc tên thật trong hồ sơ ký.
    private static var appGroup: String? {
        let name = "group.com.duoplay.app"
        guard let profile = SigningProfile.current else { return name } // máy giả lập
        return profile.appGroups.first { $0.hasPrefix(name) }
    }

    static func load() -> NowPlaying? {
        read("now.json").flatMap { try? JSONDecoder().decode(NowPlaying.self, from: $0) }
    }
    static var cover: Data? { read("cover.jpg") }
    static var backdrop: Data? { read("backdrop.jpg") }

    static func save(_ now: NowPlaying) {
        write(try? JSONEncoder().encode(now), to: "now.json")
    }
    static func save(cover: Data?, backdrop: Data?) {
        write(cover, to: "cover.jpg")
        write(backdrop, to: "backdrop.jpg")
    }

    private static func read(_ name: String) -> Data? {
        directory.flatMap { try? Data(contentsOf: $0.appending(path: name)) }
    }
    private static func write(_ data: Data?, to name: String) {
        guard let file = directory?.appending(path: name) else { return }
        if let data { try? data.write(to: file, options: .atomic) } else { try? FileManager.default.removeItem(at: file) }
    }
}

/// Hồ sơ ký mà công cụ cài đặt nhúng vào app và vào widget.
struct SigningProfile {
    let expiry: Date?
    let appGroups: [String]

    static let current: SigningProfile? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound,
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any]
        else { return nil }
        let entitlements = plist["Entitlements"] as? [String: Any]
        return SigningProfile(expiry: plist["ExpirationDate"] as? Date,
                              appGroups: entitlements?["com.apple.security.application-groups"] as? [String] ?? [])
    }()
}
