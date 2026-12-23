import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: PlayerModel
    @State private var isLandscape = false

    /// iPhone nằm ngang nghĩa là đang xem video toàn màn hình.
    private var isFullscreen: Bool {
        isLandscape && UIDevice.current.userInterfaceIdiom == .phone
    }

    var body: some View {
        StageView(model: model)
            .ignoresSafeArea()
            .background(Color.black.ignoresSafeArea())
            .background {
                GeometryReader { proxy in
                    Color.clear.onChange(of: proxy.size, initial: true) { _, size in
                        isLandscape = size.width > size.height
                    }
                }
                .ignoresSafeArea()
            }
            .statusBarHidden(isFullscreen)
            .persistentSystemOverlays(isFullscreen ? .hidden : .automatic)
            .sheet(isPresented: $model.showsSettings) {
                SettingsView(tint: Color(uiColor: model.tab(model.selected).pageColor), updater: model.updater)
                    .environmentObject(model)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                model.willLeave()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                model.didEnterBackground()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                model.didReturn()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                model.willTerminate()
            }
            .onOpenURL { model.openLink($0) }
    }
}

// MARK: - Thanh kính nổi

struct ControlBar: View {
    @EnvironmentObject private var model: PlayerModel
    @ObservedObject var updater: Updater
    @Namespace private var selection

    var body: some View {
        GlassGroup {
            HStack(spacing: 8) {
                switcher
                actions
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.selected)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.section)
    }

    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach(Service.allCases) { service in
                let isSelected = service == model.selected
                Button { model.selected = service } label: {
                    Image(systemName: service.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 44, height: 44)
                        .background {
                            if isSelected {
                                Capsule().fill(Color.black.opacity(0.45))
                                    .matchedGeometryEffect(id: "service", in: selection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(service.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .liquidGlass(in: Capsule(), frost: model.frost)
    }

    private var actions: some View {
        HStack(spacing: 0) {
            if model.selected == .video {
                sectionButton("home", icon: "house", title: "Trang chủ")
                sectionButton("shorts", icon: "bolt", title: "Shorts")
                sectionButton("subscriptions", icon: "rectangle.stack", title: "Đăng ký")
                sectionButton("you", icon: "person.crop.circle", title: "Bạn")
            } else {
                PlaybackModeButtons(tab: model.music)
                BarButton(icon: "arrow.left.arrow.right", title: "Mở video") {
                    model.openInOtherService(from: model.music)
                }
                if !model.musicAudioOnly {
                    BarButton(icon: "pip.enter", title: "Cửa sổ") { model.music.run("togglePiP()") }
                }
            }
            BarButton(icon: "gearshape", title: "Cài đặt", state: updater.newApp == nil ? "" : "Có bản mới") {
                model.showsSettings = true
            }
            .overlay(alignment: .topTrailing) {
                if updater.newApp != nil {
                    Circle().fill(Color.red).frame(width: 8, height: 8).offset(x: -8, y: 5)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(4)
        .liquidGlass(in: Capsule(), frost: model.frost)
    }

    private func sectionButton(_ section: String, icon: String, title: String) -> some View {
        let isOn = model.section == section
        return BarButton(icon: isOn ? icon + ".fill" : icon, title: title, isOn: isOn) {
            if model.browse.isOnYouTube {
                model.browse.runApp("goTo('\(section)')")
            } else {
                model.browse.load(model.browse.role.homeURL) // đang ở trang đăng nhập
            }
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Nút trộn bài và lặp lại. Sáng/tắt theo trạng thái trang YouTube Music báo về.
private struct PlaybackModeButtons: View {
    @ObservedObject var tab: WebTab

    var body: some View {
        BarButton(icon: "shuffle", title: "Trộn bài", state: tab.isShuffling ? "Bật" : "Tắt", isOn: tab.isShuffling) {
            tab.run("toggleShuffle()")
        }
        BarButton(icon: tab.repeatMode == .one ? "repeat.1" : "repeat", title: "Lặp lại", state: repeatState,
                  isOn: tab.repeatMode != .off) {
            tab.run("cycleRepeat()")
        }
    }

    private var repeatState: String {
        switch tab.repeatMode {
        case .off: return "Tắt"
        case .all: return "Cả danh sách"
        case .one: return "Một bài"
        }
    }
}

private struct BarButton: View {
    let icon: String
    let title: String
    var state = ""
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .frame(height: 22)
                Text(title)
                    .font(.system(size: 9.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background {
                if isOn { Capsule().fill(Color.black.opacity(0.45)) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityValue(state)
    }
}

// MARK: - Cài đặt

private struct SettingsView: View {
    let tint: Color
    @ObservedObject var updater: Updater

    @EnvironmentObject private var model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Cài đặt").font(.headline)
                HStack {
                    Spacer()
                    Button("Xong") { dismiss() }.fontWeight(.semibold)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            Form {
                Section {
                    updateRows
                } header: {
                    Text("Cập nhật")
                } footer: {
                    Text("Giao diện và bộ lọc quảng cáo tự tải từ GitHub. Bản app mới được SideStore ký và cài đè, không mất đăng nhập.")
                }
                .listRowBackground(rowColor)
                if !usesSystemGlass {
                    Section {
                        HStack(spacing: 12) {
                            Text("Trong").font(.footnote)
                            Slider(value: $model.frost, in: 0...1) { Text("Độ mờ của kính") }
                            Text("Mờ").font(.footnote)
                        }
                    } header: {
                        Text("Kính")
                    }
                    .listRowBackground(rowColor)
                }
                Section {
                    Toggle("Tự xoay ngang khi xem video", isOn: $model.followsDevice)
                } footer: {
                    Text("Xoay theo tay cầm kể cả khi iPhone đang khoá xoay. Tắt mục này nếu hay nằm xem.")
                }
                .listRowBackground(rowColor)
                Section {
                    Toggle("Kéo ngang để tua", isOn: $model.dragSeek)
                    Toggle("Kéo dọc chỉnh độ sáng, âm lượng", isOn: $model.dragLevels)
                } header: {
                    Text("Cử chỉ khi xem video")
                } footer: {
                    Text("Kéo dọc dùng khi xem toàn màn hình: nửa trái là độ sáng, nửa phải là âm lượng, ở giữa kéo lên để mở hàng video khác. Tắt đi thì trở về như cũ.")
                }
                .listRowBackground(rowColor)
                Section {
                    Toggle("Tab Nhạc chỉ phát tiếng", isOn: $model.musicAudioOnly)
                } footer: {
                    Text("Không tải hình của video ca nhạc, chỉ hiện ảnh bìa đứng yên, đỡ tốn 5G. Đổi mục này sẽ tải lại trang Nhạc.")
                }
                .listRowBackground(rowColor)
                Section {
                    Toggle("Tự bật cửa sổ nổi khi thoát ra", isOn: $model.autoPiP)
                } footer: {
                    Text("Tắt mục này nếu chỉ muốn nghe tiếng khi khoá màn hình hoặc dùng app khác.")
                }
                .listRowBackground(rowColor)
                Section {
                    Toggle("Chặn quảng cáo", isOn: $model.blockAds)
                } footer: {
                    Text("Đổi mục này sẽ tải lại trang. Nếu video không chạy, tắt thử để biết có phải do bộ lọc.")
                }
                .listRowBackground(rowColor)
                Section {
                    LabeledContent("Widget nghe nhạc", value: model.widgetStatus)
                } footer: {
                    Text("Giữ ngón tay ở màn hình chính, bấm Sửa > Thêm tiện ích rồi tìm DuoPlay. Nếu ghi \"Bị bỏ khi cài\", hãy cài lại và chọn Keep App Extensions.")
                }
                .listRowBackground(rowColor)
                Section {
                    LabeledContent("Chữ ký hết hạn", value: Self.signatureExpiry)
                } footer: {
                    Text("Làm mới hoặc cài đè trước ngày này. Cài đè không làm mất đăng nhập.")
                }
                .listRowBackground(rowColor)
            }
            .scrollContentBackground(.hidden)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .micaSheet(tint: tint, frost: model.frost)
    }

    @ViewBuilder
    private var updateRows: some View {
        LabeledContent("Phiên bản", value: "\(updater.appVersion), giao diện \(updater.webVersion)")

        Button { model.checkForUpdates() } label: {
            HStack {
                Text("Kiểm tra cập nhật")
                Spacer()
                if updater.status == .checking { ProgressView() }
            }
        }
        .disabled(updater.status == .checking)

        switch updater.status {
        case .idle, .checking: EmptyView()
        case .latest:
            if updater.newApp == nil { Text("Đang dùng bản mới nhất.").foregroundStyle(.secondary) }
        case .webUpdated:
            if WebFiles.current().info.version > updater.webVersion {
                Button("Dùng giao diện mới ngay") { model.useDownloadedFiles() }
            } else {
                Text("Đã cập nhật giao diện.").foregroundStyle(.secondary)
            }
        case .failed(let message):
            Text("Không kiểm tra được: \(message)").foregroundStyle(.secondary)
        }

        if let release = updater.newApp {
            Button("Cài bản \(release.version) bằng SideStore") { updater.install(release) }
        }
        if updater.needsSideStore {
            Link("Máy chưa có SideStore. Mở trang tải bản mới", destination: Updater.downloadPage)
        }
        if updater.usesDownloadedFiles {
            Button("Quay về giao diện gốc", role: .destructive) { model.restoreBundledFiles() }
        }
    }

    private var rowColor: Color { Color.white.opacity(0.1) }

    /// Đọc ngày hết hạn trong hồ sơ ký mà công cụ cài đặt nhúng vào app.
    private static let signatureExpiry: String = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound,
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let expiry = plist["ExpirationDate"] as? Date
        else { return "Không rõ" }
        return expiry.formatted(date: .abbreviated, time: .shortened)
    }()
}
