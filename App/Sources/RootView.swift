import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: PlayerModel
    @State private var showsSettings = false
    @Namespace private var selection

    private static let barMargin: CGFloat = 8
    /// Phần đáy trang web phải chừa ra để thanh kính không che nút của trang.
    private static let barSpace: CGFloat = 52 + 2 * barMargin

    var body: some View {
        ZStack(alignment: .bottom) {
            // Giữ cả hai trình duyệt trong cây view: gỡ ra là WebKit dừng nhạc.
            ZStack {
                ForEach(Service.allCases) { service in
                    TabPane(tab: model.tab(service), bottomInset: Self.barSpace)
                        .zIndex(service == model.selected ? 1 : 0)
                        .allowsHitTesting(service == model.selected)
                        .accessibilityHidden(service != model.selected)
                }
            }
            // Tab Nhạc có thêm 2 nút, nên máy hẹp sẽ bỏ bớt chữ ở nút chuyển tab.
            ViewThatFits(in: .horizontal) {
                controlBar(titles: .all)
                controlBar(titles: .selectedOnly)
                controlBar(titles: .none)
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 16)
            .padding(.bottom, Self.barMargin)
        }
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $showsSettings) {
            SettingsView(tint: model.tab(model.selected).pageColor)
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
    }

    // MARK: Thanh kính nổi

    private enum TabTitles: String {
        case all, selectedOnly, none
    }

    private func controlBar(titles: TabTitles) -> some View {
        GlassGroup {
            HStack(spacing: 10) {
                tabSwitcher(titles: titles)
                Spacer(minLength: 0)
                actions
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: model.selected)
    }

    private func tabSwitcher(titles: TabTitles) -> some View {
        HStack(spacing: 0) {
            ForEach(Service.allCases) { service in
                let isSelected = service == model.selected
                Button { model.selected = service } label: {
                    HStack(spacing: 6) {
                        Image(systemName: service.icon)
                        if titles == .all || (titles == .selectedOnly && isSelected) { Text(service.title) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.black.opacity(0.45))
                                .matchedGeometryEffect(id: "selection-\(titles.rawValue)", in: selection)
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
            if model.selected == .music {
                PlaybackModeButtons(tab: model.tab(.music))
            }
            BarButton(icon: "arrow.left.arrow.right", label: "Mở ở \(model.selected.other.title)") {
                model.openInOtherService()
            }
            BarButton(icon: "pip.enter", label: "Cửa sổ nổi") {
                model.tab(model.selected).run("togglePiP()")
            }
            BarButton(icon: "gearshape", label: "Cài đặt") { showsSettings = true }
        }
        .padding(4)
        .liquidGlass(in: Capsule(), frost: model.frost)
    }
}

/// Nút trộn bài và lặp lại. Sáng/tắt theo trạng thái trang YouTube Music báo về.
private struct PlaybackModeButtons: View {
    @ObservedObject var tab: WebTab

    var body: some View {
        BarButton(icon: "shuffle", label: "Trộn bài", state: tab.isShuffling ? "Bật" : "Tắt",
                  isOn: tab.isShuffling) {
            tab.run("toggleShuffle()")
        }
        BarButton(icon: tab.repeatMode == .one ? "repeat.1" : "repeat", label: "Lặp lại", state: repeatState,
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
    let label: String
    var state = ""
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background {
                    if isOn { Circle().fill(Color.black.opacity(0.45)) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityValue(state)
    }
}

private struct TabPane: View {
    @ObservedObject var tab: WebTab
    let bottomInset: CGFloat

    var body: some View {
        WebPane(tab: tab, bottomInset: bottomInset)
            .ignoresSafeArea(edges: .bottom)
            .overlay {
                if let message = tab.errorMessage {
                    VStack(spacing: 16) {
                        Text("Không tải được trang").font(.headline)
                        Text(message).font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Thử lại") { tab.reload() }.buttonStyle(.borderedProminent)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
                }
            }
            // Vùng thanh trạng thái ngả theo màu trang, đủ tối để đọc được giờ và pin.
            .background {
                ZStack {
                    Color.black
                    tab.pageColor.opacity(0.4)
                }
                .ignoresSafeArea()
            }
    }
}

private struct SettingsView: View {
    let tint: Color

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
                    Toggle("Chặn quảng cáo", isOn: $model.blockAds)
                } footer: {
                    Text("Đổi mục này sẽ tải lại trang. Nếu video không chạy, tắt thử để biết có phải do bộ lọc.")
                }
                .listRowBackground(rowColor)
                Section {
                    Toggle("Tự bật cửa sổ nổi khi thoát ra", isOn: $model.autoPiP)
                } footer: {
                    Text("Tắt mục này nếu chỉ muốn nghe tiếng khi khoá màn hình hoặc dùng app khác.")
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

    private var rowColor: Color { Color.white.opacity(0.1) }

    /// Đọc ngày hết hạn trong hồ sơ ký mà công cụ cài đặt đã nhúng vào app.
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
