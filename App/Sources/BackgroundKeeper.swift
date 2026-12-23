import AVFoundation

/// Giữ app thức khi nhạc tạm dừng lúc app nằm nền.
///
/// iOS cho app ngủ ngay khi hết tiếng, nên nút phát ở màn hình khoá và ở widget không còn ai trả lời.
/// Phát một đoạn im lặng, trộn được với tiếng của app khác, thì iOS vẫn coi như app đang phát.
@MainActor
final class BackgroundKeeper {
    /// Đã dừng quá `WidgetChannel.longestPause` mà không ai bấm phát.
    var onExpire: (() -> Void)?

    private let silence = SilentPlayer()
    private var expiry: Task<Void, Never>?
    private var isOn = false

    init() {
        let center = NotificationCenter.default
        // Cuộc gọi hay app khác chen ngang xong thì phát tiếp.
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard type == AVAudioSession.InterruptionType.ended.rawValue else { return }
            Task { @MainActor [weak self] in self?.resume() }
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.silence.reset()
                self?.resume()
            }
        }
    }

    /// Gọi lại nhiều lần cũng được: chưa phát thì phát. Chỉ tính giờ khi nhạc đang dừng.
    func hold(isMusicPlaying: Bool) {
        isOn = true
        silence.play()
        expiry?.cancel()
        expiry = nil
        guard !isMusicPlaying else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(WidgetChannel.longestPause) * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.release()
            self.onExpire?()
        }
    }

    func release() {
        isOn = false
        expiry?.cancel()
        expiry = nil
        silence.stop()
    }

    private func resume() {
        if isOn { silence.play() }
    }
}

/// Lệnh âm thanh của iOS có lúc rất lâu mới trả về, nên chạy ở hàng đợi riêng để app không bị đứng.
private final class SilentPlayer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.duoplay.silence")
    /// Chỉ được đụng tới trên `queue`.
    private var player: AVAudioPlayer?
    @MainActor private var queuePlayer: AVQueuePlayer?
    @MainActor private var looper: AVPlayerLooper?
    private let usesQueuePlayer = CommandLine.arguments.contains("--avplayer")

    func play() {
        queue.async { [self] in
            guard player?.isPlaying != true else { return }
            log("bắt đầu")
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
                log("đặt loại xong")
                try session.setActive(true)
                log("bật phiên xong")
                if usesQueuePlayer {
                    let file = FileManager.default.temporaryDirectory.appending(path: "im-lang.wav")
                    try Self.silence.write(to: file)
                    Task { @MainActor [self] in playInQueue(file) }
                } else {
                    if player == nil {
                        player = try AVAudioPlayer(data: Self.silence, fileTypeHint: AVFileType.wav.rawValue)
                        player?.numberOfLoops = -1
                    }
                    log("AVAudioPlayer phát: \(player?.play() == true)")
                }
            } catch {
                log("lỗi \(error)")
            }
        }
    }

    @MainActor
    private func playInQueue(_ file: URL) {
        if queuePlayer == nil {
            let new = AVQueuePlayer()
            looper = AVPlayerLooper(player: new, templateItem: AVPlayerItem(url: file))
            queuePlayer = new
        }
        queuePlayer?.play()
        log("AVPlayer rate \(queuePlayer?.rate ?? -1)")
    }

    @MainActor
    func stop() {
        queue.async { [self] in player?.stop() }
        queuePlayer?.pause()
    }

    @MainActor
    func reset() {
        queue.async { [self] in player = nil }
        looper = nil
        queuePlayer = nil
    }

    private func log(_ text: String) {
        #if DEBUG
        NSLog("[dp] giu-app %@", text)
        #endif
    }

    /// File WAV 10 giây im lặng: 8000 mẫu mỗi giây, 1 kênh, 16 bit.
    private static let silence: Data = {
        let rate: UInt32 = 8000, size = rate * 2 * 10
        var file = Data()
        func add<Value: FixedWidthInteger>(_ value: Value) {
            withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) }
        }
        file.append(contentsOf: Data("RIFF".utf8)); add(36 + size)
        file.append(contentsOf: Data("WAVEfmt ".utf8)); add(UInt32(16))
        add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        file.append(contentsOf: Data("data".utf8)); add(size)
        file.append(Data(count: Int(size)))
        return file
    }()
}
