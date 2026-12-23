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

1. Tạo một repository **công khai** trên GitHub. Nút cập nhật trong app đọc thẳng từ đó nên để riêng tư là không
   dùng được. Trong project không có mật khẩu hay thông tin cá nhân nào. Nếu repository không phải
   `Tranngocbao231/MUSIC` thì sửa dòng `repository` trong `App/Sources/Updater.swift`.
2. Chọn **Add file > Upload files**, kéo thả tất cả file và thư mục của project vào, kể cả `.github`.
3. Mở tab **Actions > Build IPA**, chờ chạy xong rồi tải `DuoPlay.ipa` ở mục **Releases** của repository.

Nếu GitHub không tự build:

- **Tab Actions không có "Build IPA"**: file build chưa nằm đúng chỗ. Ở trang chính của repository, chọn
  **Add file > Create new file**, gõ tên `.github/workflows/build.yml`, dán nội dung file cùng tên trong
  thư mục này rồi bấm **Commit changes**. GitHub sẽ build ngay sau đó.
- **Có "Build IPA" nhưng chưa chạy lần nào**: mở nó và bấm **Run workflow**.
- **Actions báo đang bị tắt**: vào **Settings > Actions > General**, chọn cho phép chạy.
- **Có chạy nhưng dấu đỏ**: bấm vào lần chạy đó, mở bước bị đỏ và đọc dòng `error`.

## Cách B: tài khoản Apple Developer

1. Đăng ký tại <https://developer.apple.com/programs/>.
2. Dùng Sideloadly trên Windows, đăng nhập tài khoản đó và cài `DuoPlay.ipa` qua cáp.
3. Trên iPhone, bật **Cài đặt > Quyền riêng tư & Bảo mật > Chế độ nhà phát triển**.

## Cách C: SideStore

1. Trên iPhone: cài **LocalDevVPN** từ App Store.
2. Trên Windows: cài iTunes và **iloader**, cắm cáp rồi cài SideStore theo <https://docs.sidestore.io>.
3. Tin cậy Apple ID ở **Cài đặt > Cài đặt chung > VPN & Quản lý thiết bị**, và bật Chế độ nhà phát triển.
4. Bật LocalDevVPN, mở SideStore > **My Apps > +** và chọn `DuoPlay.ipa`.
5. Khi SideStore hỏi **App Contains Extensions**, chọn **Keep App Extensions (Register App ID for Each Extension)**.
   Chọn Remove thì app vẫn chạy nhưng không có widget.

SideStore chỉ tự làm mới khi LocalDevVPN đang kết nối. Nếu chính SideStore hết hạn, phải cắm máy tính chạy
lại iloader. Tài khoản miễn phí chỉ giữ được 3 app cùng lúc. Nên dùng một Apple ID phụ.

## Cập nhật ngay trên điện thoại

Bấm **Cài đặt > Kiểm tra cập nhật** trong app. Có hai loại:

- **Giao diện, trình phát, bộ lọc quảng cáo**: app tự tải từ GitHub, không phải cài lại. App cũng tự kiểm tra mỗi
  lần mở và dùng bản mới từ lần mở sau. Nếu bản mới có lỗi, bấm **Quay về giao diện gốc**.
- **Bản app mới**: nút răng cưa có chấm đỏ. Bấm **Cài bản … bằng SideStore**, SideStore sẽ tải, ký và cài đè. Cần cài
  app theo cách C và bật LocalDevVPN. Cài theo cách B thì vẫn phải dùng máy tính.

SideStore có thể hỏi **App Contains Extensions** mỗi lần cài: luôn chọn **Keep App Extensions**, nếu không widget sẽ mất.

Khi sửa file trong `App/Resources`, nhớ tăng số `version` trong `web.json` thì app mới nhận ra bản mới. Khi sửa code
Swift, GitHub tự build và tạo bản phát hành.

## Dùng app

- Thanh dưới cùng bắt đầu bằng hai nút **Video / Nhạc**. Bên Video có Trang chủ, Shorts, Đăng ký, Bạn. Bên Nhạc có Trộn
  bài, Lặp lại và Mở video (chuyển bài đang nghe sang YouTube). Nút có nền sẫm là đang bật.
- Bên Nhạc chỉ tải tiếng, video ca nhạc hiện ảnh bìa đứng yên cho đỡ tốn 5G. Muốn xem hình thì bấm **Mở video**, hoặc tắt
  **Tab Nhạc chỉ phát tiếng** trong Cài đặt (khi đó có thêm nút Cửa sổ nổi).
- Trang chủ bên Video chỉ hiện video hợp gu: của kênh đã xem trong hai tuần trước (app tự đọc từ "Video đã xem", không tính
  tuần này, chỉ lưu trên máy) hoặc đúng thể loại hay xem. Video lạ, video cũ từ 8 năm của kênh lạ, và video có "chủ tịch",
  "siêu nhân" trong tiêu đề được ẩn đi, không bị xoá. Muốn xem đủ thì chọn mục khác ở hàng trên cùng, ví dụ **Đề xuất mới**.
  Đổi danh sách ở `favoriteWords`, `hiddenWords`, `hiddenYears` đầu file `App/Resources/app.js`.
- Bấm lại nút **Trang chủ** khi đang ở đầu trang (hoặc kéo xuống) để lấy đề xuất mới. Video tự phát thử trên trang chủ không
  bị tính là đã xem.
- Bên Nhạc hỏi trước thông tin của các bài đang thấy trên màn hình để chọn bài là phát nhanh hơn. Mỗi bài khoảng 50 KB,
  tối đa 40 bài trong 10 phút (khoảng 2 MB).
- Trộn bài dùng cho playlist và album; bấm vào sẽ chuyển sang bài khác. Danh sách YouTube tự tạo từ một bài lẻ
  có thể không trộn được.
- Hai bên dùng chung đăng nhập. Phát bên này thì bên kia tự dừng.
- Vuốt về màn hình chính là video tự thành cửa sổ nổi. Nhạc thì phát nền.
- Chọn bài thì chỉ đổi bài, vẫn ở nguyên trang đang xem. Muốn mở trang bài hát thì chạm vào thanh nhạc nhỏ phía dưới.
- Màn hình khoá và Trung tâm điều khiển có nút **bài trước / bài sau** thay cho tua 10 giây, cả nhạc lẫn video.
- Tạm dừng nhạc hoặc video khi app ở nền: app thức thêm 2 giờ để bấm phát ở màn hình khoá hoặc widget là chạy tiếp. Quá 2 giờ, hoặc
  vuốt tắt hẳn app, thì phải mở lại app.
- **Cài đặt** trong app hiện ngày chữ ký hết hạn.

Khi xem video:

| Thao tác | Kết quả |
|---|---|
| Chạm | Hiện hoặc ẩn các nút |
| Chạm đúp bên trái / bên phải | Lùi / tới 10 giây, chạm thêm thì cộng dồn |
| Giữ | Chạy 2x, thả ra về tốc độ cũ |
| Kéo trên thanh thời gian | Tua tới lui từ chỗ đang xem, không cần chạm đúng chấm đỏ. Chạm một cái thì nhảy tới chỗ đó |
| Kéo ngang trên hình | Tua, cả bề ngang là 2 phút (video trên 20 phút thì nhiều hơn) |
| Toàn màn hình: kéo dọc bên trái / bên phải | Độ sáng / âm lượng |
| Toàn màn hình: kéo lên ở giữa, hoặc kéo nút **Video khác** lên | Mở hàng video gợi ý, kéo xuống để cất |
| Toàn màn hình: kéo xuống ở giữa | Thoát toàn màn hình |
| Kéo xuống (cầm dọc) | Thu nhỏ về góc dưới bên phải, trang chủ vẫn ở chỗ đang xem |
| Chạm hoặc kéo khung nhỏ lên | Mở lại |
| Vuốt khung nhỏ sang ngang hoặc xuống | Đóng video |
| Xoay máy, vuốt lên (cầm dọc), hoặc nút ⤢ | Toàn màn hình |
| Chụm hai ngón khi toàn màn hình | Phóng đầy màn hình |
| Nút răng cưa trên video | Chất lượng, tốc độ, phụ đề, lặp lại, hẹn giờ tắt |

Kéo ngang và kéo dọc tắt được ở mục **Cử chỉ khi xem video** trong Cài đặt, tắt rồi thì trở về như cũ.

Video xoay theo tay cầm kể cả khi iPhone đang khoá xoay. Nếu hay nằm xem thì tắt **Tự xoay ngang khi xem video**
trong Cài đặt. Truyền lên TV (Cast) và tải video về máy không có trong app.

Khi nghe nhạc: vuốt trang bài đang phát xuống để thu nhỏ. Vuốt lên, vuốt ngang và kéo thanh tua vẫn như cũ.

## Widget nghe nhạc

Giữ ngón tay ở màn hình chính, bấm **Sửa > Thêm tiện ích**, tìm **DuoPlay** rồi chọn cỡ nhỏ hoặc cỡ vừa.

- Widget hiện ảnh bìa, tên bài, ca sĩ và ba nút: bài trước, phát/dừng, bài tiếp theo. Cỡ vừa có thêm thanh thời gian.
- App còn chạy (kể cả ở nền) thì bấm nút là có tác dụng ngay. App đã bị đóng, hoặc nhạc dừng quá 2 giờ, thì bấm phát
  sẽ mở app và phát lại bài gần nhất.
- Widget chỉ điều khiển bên **Nhạc**, không điều khiển video.
- iOS 18 không cho widget trong suốt tới hình nền, nên nền kính lấy màu từ ảnh bìa.
- Dòng **Widget nghe nhạc** trong Cài đặt của app cho biết widget nhận bài gần nhất lúc nào. "Chưa nhận bài nào" là
  bình thường khi chưa mở nhạc hoặc chưa đặt widget; "Bị bỏ khi cài" thì cài lại và chọn **Keep App Extensions**.
- Widget lấy tên bài qua một cổng chỉ mở bên trong điện thoại, nên không cần quyền đặc biệt nào khi SideStore ký lại.

## Giao diện kính

- **iOS 17 và 18** (máy bạn là 18.5): kính tự dựng, gồm lớp mờ, vệt sáng ở mép và viền tối. Kéo thanh
  **Trong / Mờ** trong Cài đặt để chỉnh. Kính này không bẻ cong hình phía sau như kính thật của Apple.
- Các trang bên trong (danh sách, nút, chip, bảng chọn, tìm kiếm, bình luận) cũng là kính, mỗi dòng một khung. Bên Nhạc, nền
  lấy màu từ ảnh bìa bài đang phát. Phần này nằm trong `App/Resources/app.js`, YouTube đổi trang thì có thể phải sửa lại.
- **iOS 26 trở lên**: tự chuyển sang Liquid Glass của hệ thống. Trên iOS 27, độ trong chỉnh ở phần cài đặt
  Liquid Glass của máy.
- Bật **Giảm độ trong suốt** trong phần Trợ năng của iOS thì kính tự dựng đổi thành nền đặc.
- App cần iOS 17 trở lên, và phải build bằng Xcode 26 trở lên để có kính hệ thống.

## Khi có trục trặc

- **Video xoay mãi hoặc báo lỗi**: tắt "Chặn quảng cáo" trong Cài đặt để thử. YouTube thay đổi thường xuyên
  nên bộ lọc có lúc phải cập nhật; phần này nằm trong `duoplay.user.js` và `blocklist.json`.
- **Các nút trên video biến mất hoặc nằm sai chỗ**: YouTube đã đổi trang. Phần này nằm trong `app.js`.
- **Google không cho đăng nhập** ("trình duyệt không an toàn"): Google đôi khi chặn đăng nhập trong app nhúng.
  Khi đó dùng app không đăng nhập, hoặc dùng cách A.
- **Video thường không phát được bên Nhạc**: YouTube Music chỉ có một phần video của YouTube.

Chặn quảng cáo trái với điều khoản của YouTube, và app này không đưa lên App Store được. Chỉ nên dùng cá nhân.

## Kiểm thử script

Chạy `python -m http.server 8765` trong thư mục project, mở `http://localhost:8765/tests/` (chặn quảng cáo, phát nền)
và `http://localhost:8765/tests/app.html` (trình phát, trang duyệt, nhạc) rồi bấm **Chạy kiểm thử**.

GitHub còn tự chạy app trên iPhone 12 giả lập (iOS 18.5) mỗi khi code đổi. Ảnh chụp và nhật ký nằm ở các nhánh
`anh-chup-widget`, `anh-chup-lenh` và `anh-chup-doi-chung`. Đừng sửa file trong `.github/workflows` lúc **Build IPA** đang
chạy: GitHub sẽ không cho nó phát hành.
