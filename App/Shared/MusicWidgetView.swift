import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// Nội dung widget nghe nhạc.
struct MusicWidgetView: View {
    let track: Track?
    let updatedAt: Date
    let cover: UIImage?
    /// App không còn sẵn sàng: bấm nút phát thì mở app rồi phát, thay vì phát ngầm.
    let opensApp: Bool
    let isWide: Bool

    var body: some View {
        Group {
            if isWide { wide } else { compact }
        }
        .foregroundStyle(.white)
        .widgetURL(track != nil && opensApp ? MusicLink.play : MusicLink.open)
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                CoverView(image: cover, radius: 11).frame(width: 46, height: 46)
                Spacer()
                Image(systemName: "music.note").font(.system(size: 13, weight: .bold)).opacity(0.7)
            }
            Spacer(minLength: 4)
            titles(size: 13)
            Spacer(minLength: 6)
            controls(height: 38)
        }
        .padding(12)
    }

    private var wide: some View {
        HStack(spacing: 14) {
            CoverView(image: cover, radius: 18).aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                titles(size: 16)
                Spacer(minLength: 6)
                progress
                Spacer(minLength: 8)
                controls(height: 46)
            }
        }
        .padding(14)
    }

    private func titles(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(track?.title ?? "DuoPlay").font(.system(size: size, weight: .semibold))
            Text(track?.artist ?? "Chạm để chọn nhạc").font(.system(size: size - 2)).opacity(0.75)
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
    }

    /// Thanh thời gian tự chạy, app không phải cập nhật từng giây.
    @ViewBuilder
    private var progress: some View {
        if let track, track.duration > 0 {
            let position = min(max(track.position, 0), track.duration)
            let start = updatedAt.addingTimeInterval(-position)
            Group {
                if track.isPlaying {
                    ProgressView(timerInterval: start...start.addingTimeInterval(track.duration), countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                } else {
                    ProgressView(value: position, total: track.duration)
                }
            }
            .progressViewStyle(.linear)
            .tint(.white)
        }
    }

    // MARK: Nút

    private func controls(height: CGFloat) -> some View {
        HStack(spacing: 0) {
            control(.previous, icon: "backward.fill", label: "Bài trước", size: height * 0.36)
            control(.toggle, icon: track?.isPlaying == true ? "pause.fill" : "play.fill",
                    label: track?.isPlaying == true ? "Dừng" : "Phát", size: height * 0.46)
                .background { GlassFill(shape: Circle(), strength: 1.6).frame(width: height - 8, height: height - 8) }
            control(.next, icon: "forward.fill", label: "Bài tiếp theo", size: height * 0.36)
        }
        .frame(height: height)
        .background { GlassFill(shape: Capsule(), strength: 1) }
    }

    @ViewBuilder
    private func control(_ command: MusicCommand, icon: String, label: String, size: CGFloat) -> some View {
        let image = Image(systemName: icon)
            .font(.system(size: size, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .accessibilityLabel(label)
        if track == nil || opensApp {
            // Widget nhỏ không nhận liên kết riêng từng nút: chạm đâu cũng theo `widgetURL`.
            image.opacity(command == .toggle ? 1 : 0.4)
        } else {
            Button(intent: MusicIntent(command)) { image }.buttonStyle(.plain)
        }
    }
}

/// Nền widget: ảnh bìa làm mờ như nhìn qua kính.
///
/// iOS 18 không cho widget trong suốt tới hình nền điện thoại, nên lấy màu từ ảnh bìa.
struct MusicWidgetBackdrop: View {
    let image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
            } else {
                LinearGradient(colors: [Color(red: 0.55, green: 0.12, blue: 0.3), Color(red: 0.12, green: 0.1, blue: 0.34)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.42)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .topLeading, endPoint: .center)
            ContainerRelativeShape().strokeBorder(GlassFill<Circle>.rim, lineWidth: 1)
        }
    }
}

private struct CoverView: View {
    let image: UIImage?
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Color.white.opacity(0.14)
            .overlay {
                if let image {
                    fullColor(Image(uiImage: image).resizable())
                } else {
                    Image(systemName: "music.note").font(.system(size: 22, weight: .semibold)).opacity(0.8)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5) }
            .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
    }

    /// Khi người dùng nhuộm màu màn hình chính, ảnh bìa vẫn giữ màu thật.
    @ViewBuilder
    private func fullColor(_ image: Image) -> some View {
        if #available(iOS 18.0, *) {
            image.widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            image.scaledToFill()
        }
    }
}

/// Mảnh kính: sáng ở mép trên, trong dần xuống dưới, viền bắt sáng.
private struct GlassFill<S: InsettableShape>: View {
    let shape: S
    let strength: Double

    static var rim: LinearGradient {
        LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.12), .white.opacity(0.06), .white.opacity(0.4)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        shape
            .fill(LinearGradient(colors: [.white.opacity(0.3 * strength), .white.opacity(0.12 * strength)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay { shape.strokeBorder(Self.rim, lineWidth: 0.8) }
            .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
    }
}
