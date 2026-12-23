# DuoPlay: hướng dẫn cài trên iOS 18.5

## Chọn cách cài

| Cách | Bị gỡ khi nào | Chi phí | Bạn phải làm gì |
|---|---|---|---|
| **A. Safari + Userscripts** | Không bao giờ | Miễn phí | Cài một lần |
| **B. App IPA + Apple Developer** | Chữ ký có hạn 1 năm | 99 USD/năm | Ký lại mỗi năm |
| **C. App IPA + SideStore** | Sau 7 ngày nếu không được làm mới | Miễn phí | Giữ SideStore và LocalDevVPN hoạt động |

iOS 18.5 không có cách ký app vĩnh viễn miễn phí. TrollStore làm được việc đó nhưng chỉ hỗ trợ
đến iOS 17.0. Nên tránh các dịch vụ bán "chứng chỉ vĩnh viễn": Apple thu hồi chứng chỉ là app ngừng mở.

## Cách A: Safari (không bao giờ hết hạn)

1. Cài **Userscripts** (tác giả Justin Wasack) từ App Store. Mở app và chọn một thư mục lưu script.
2. Chép `App/Resources/duoplay.user.js` sang iPhone (iCloud Drive, email...) và lưu vào thư mục đó.
3. Vào **Cài đặt > Ứng dụng > Safari > Tiện ích > Userscripts**: bật lên, chọn **Cho phép** với
   `youtube.com`.
4. Mở `m.youtube.com` hoặc `music.youtube.com` trong Safari. Có 2 nút nổi bên phải:
   - **PiP**: xem trong cửa sổ nổi. Bấm trước khi thoát ra ngoài.
   - **⇄**: chuyển bài đang phát giữa YouTube và YouTube Music.

Hãy lưu trang bằng **dấu trang**. Đừng dùng "Thêm vào MH chính": trang mở kiểu đó có thể không chạy tiện ích.
Nếu iOS hỏi mở bằng app YouTube, chọn ở lại Safari.

## Tạo file IPA (cho cách B và C)

Máy Windows không build được app iOS, nên dùng máy Mac miễn phí của GitHub:

1. Tạo một repository **riêng tư** trên GitHub.
2. Chọn **Add file > Upload files**, kéo thả tất cả file và thư mục của project vào, kể cả `.github`.
3. Mở tab **Actions > Build IPA**, chờ chạy xong rồi tải **DuoPlay-ipa** và giải nén ra `DuoPlay.ipa`.

## Cách B: tài khoản Apple Developer

1. Đăng ký tại <https://developer.apple.com/programs/>.
2. Dùng Sideloadly trên Windows, đăng nhập tài khoản đó và cài `DuoPlay.ipa` qua cáp.
3. Trên iPhone, bật **Cài đặt > Quyền riêng tư & Bảo mật > Chế độ nhà phát triển**.

## Cách C: SideStore

1. Trên iPhone: cài **LocalDevVPN** từ App Store.
2. Trên Windows: cài iTunes và **iloader**, cắm cáp rồi cài SideStore theo <https://docs.sidestore.io>.
3. Tin cậy Apple ID ở **Cài đặt > Cài đặt chung > VPN & Quản lý thiết bị**, và bật Chế độ nhà phát triển.
4. Bật LocalDevVPN, mở SideStore > **My Apps > +** và chọn `DuoPlay.ipa`.

SideStore chỉ tự làm mới khi LocalDevVPN đang kết nối. Nếu chính SideStore hết hạn, phải cắm máy tính chạy
lại iloader. Tài khoản miễn phí chỉ giữ được 3 app cùng lúc. Nên dùng một Apple ID phụ.

## Dùng app

- Thanh dưới cùng: **Video / Nhạc**, chuyển bài sang bên kia, cửa sổ nổi, cài đặt.
- Ở tab Nhạc, thanh có thêm **Trộn bài** và **Lặp lại** (tắt, cả danh sách, một bài). Nút có nền sẫm là đang bật.
  Trộn bài dùng cho playlist và album; bấm vào sẽ chuyển sang bài khác. Danh sách YouTube tự tạo từ một bài lẻ
  có thể không trộn được.
- Hai bên dùng chung đăng nhập. Phát bên này thì bên kia tự dừng.
- Vuốt về màn hình chính là video tự thành cửa sổ nổi. Bài chỉ có tiếng thì phát nền.
- **Cài đặt** trong app hiện ngày chữ ký hết hạn.

## Giao diện kính

- **iOS 17 và 18** (máy bạn là 18.5): kính tự dựng, gồm lớp mờ, vệt sáng ở mép và viền tối. Kéo thanh
  **Trong / Mờ** trong Cài đặt để chỉnh. Kính này không bẻ cong hình phía sau như kính thật của Apple.
- **iOS 26 trở lên**: tự chuyển sang Liquid Glass của hệ thống. Trên iOS 27, độ trong chỉnh ở phần cài đặt
  Liquid Glass của máy.
- Bật **Giảm độ trong suốt** trong phần Trợ năng của iOS thì kính tự dựng đổi thành nền đặc.
- App cần iOS 17 trở lên, và phải build bằng Xcode 26 trở lên để có kính hệ thống.

## Khi có trục trặc

- **Video xoay mãi hoặc báo lỗi**: tắt "Chặn quảng cáo" trong Cài đặt để thử. YouTube thay đổi thường xuyên
  nên bộ lọc có lúc phải cập nhật; phần này nằm trong `duoplay.user.js` và `blocklist.json`.
- **Google không cho đăng nhập** ("trình duyệt không an toàn"): Google đôi khi chặn đăng nhập trong app nhúng.
  Khi đó dùng app không đăng nhập, hoặc dùng cách A.
- **Video thường không phát được bên Nhạc**: YouTube Music chỉ có một phần video của YouTube.

Chặn quảng cáo trái với điều khoản của YouTube, và app này không đưa lên App Store được. Chỉ nên dùng cá nhân.

## Kiểm thử script

Chạy `python -m http.server 8765` trong thư mục project, mở `http://localhost:8765/tests/` rồi bấm
**Chạy kiểm thử**.
