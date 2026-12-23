import Foundation
import Network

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

/// Những gì widget cần để vẽ.
struct NowPlaying: Codable {
    var track: Track
    /// Lúc ghi `track.position`.
    var updatedAt: Date
    /// Ảnh bìa, và ảnh bìa đã làm mờ để làm nền.
    var cover: Data?
    var backdrop: Data?
}

/// Đường nối giữa app và widget: app mở một cổng chỉ nghe trong máy. Widget nối vào, gửi `nowRequest` hoặc tên
/// một `MusicCommand`, rồi nhận `NowPlaying` dạng JSON. Không nối được nghĩa là app không chạy hoặc chưa có bài.
///
/// Không dùng App Group (vùng nhớ chung của iOS) vì nó cần quyền trong chữ ký, mà SideStore bản mới
/// khi cập nhật app lại chép danh sách quyền của lần cài trước.
enum WidgetChannel {
    static let widgetKind = "DuoPlayMusic"
    static let host = NWEndpoint.Host.ipv4(.loopback)
    static let port: NWEndpoint.Port = 47823
    static let nowRequest = "now"
    /// Tạm dừng quá lâu thì app thôi thức chờ, đỡ tốn pin. Lúc đó nút phát của widget đổi thành mở app.
    static let longestPause: TimeInterval = 2 * 60 * 60
}
