#if DEBUG
/// Trang Nhạc giả để kiểm thử widget trên máy giả lập (App/Tests): YouTube không cho máy của GitHub phát nhạc.
enum DemoPage {
    static let html = """
    <!doctype html>
    <meta charset="utf-8"><meta name="viewport" content="width=device-width">
    <body style="background:#222; color:#fff; font:20px -apple-system; padding:80px 20px">
    <h1>Trang thử</h1>
    <div id="movie_player"><audio loop></audio></div>
    <ytmusic-player-bar>
      <div class="previous-button"><button>Trước</button></div>
      <div class="next-button"><button>Sau</button></div>
    </ytmusic-player-bar>
    <script>
      const songs = [
        { video_id: 'k6jscLH3p2g', title: 'Bài thử số 1', author: 'Ca sĩ A - Topic' },
        { video_id: 'dQw4w9WgXcQ', title: 'Bài thử số 2', author: 'Ca sĩ B' },
      ];
      let index = 0;
      const player = document.querySelector('#movie_player');
      const video = player.querySelector('audio'); // tab Nhạc chỉ phát tiếng nên trang thật cũng dùng thẻ này

      // File WAV 200 giây: 8000 mẫu mỗi giây, 1 kênh, 8 bit, tiếng rất nhỏ.
      const rate = 8000, length = rate * 200;
      const file = new Uint8Array(44 + length);
      const view = new DataView(file.buffer);
      const text = (at, value) => [...value].forEach((c, i) => view.setUint8(at + i, c.charCodeAt(0)));
      text(0, 'RIFF'); view.setUint32(4, 36 + length, true); text(8, 'WAVEfmt ');
      view.setUint32(16, 16, true); view.setUint16(20, 1, true); view.setUint16(22, 1, true);
      view.setUint32(24, rate, true); view.setUint32(28, rate, true);
      view.setUint16(32, 1, true); view.setUint16(34, 8, true);
      text(36, 'data'); view.setUint32(40, length, true);
      for (let i = 0; i < length; i++) file[44 + i] = 128 + Math.round(4 * Math.sin(i / 3));
      video.src = URL.createObjectURL(new Blob([file], { type: 'audio/wav' }));

      Object.assign(player, {
        getVideoData: () => songs[index],
        getPlayerResponse: () => ({ videoDetails: { thumbnail: { thumbnails: [
          { url: `https://i.ytimg.com/vi/${songs[index].video_id}/hqdefault.jpg` },
        ] } } }),
        playVideo: () => video.play(),
        pauseVideo: () => video.pause(),
      });
      const go = (step) => {
        index = (index + step + songs.length) % songs.length;
        video.currentTime = 0;
        video.play();
      };
      document.querySelector('.next-button button').onclick = () => go(1);
      document.querySelector('.previous-button button').onclick = () => go(-1);

      // Để đo khoảng lặng khi ra vào app: xem nhat-ky.txt.
      for (const type of ['pause', 'playing']) {
        video.addEventListener(type, () => {
          webkit.messageHandlers.duoplay.postMessage(`demo:${type} ${video.currentTime.toFixed(2)}s`);
        });
      }
      video.play();

      // Kéo dọc chỉnh độ sáng, âm lượng: app phải nhận được mà không văng.
      setTimeout(() => {
        for (const move of ['brightness,-0.1', 'volume,0.1', 'volume,0.1', 'end']) {
          webkit.messageHandlers.duoplay.postMessage(`level:${move}`);
        }
      }, 1500);
    </script>
    """

    /// Thử đúng cách YouTube phát tiếng trên iPhone: thẻ <audio> nhận dữ liệu MP4 qua ManagedMediaSource.
    /// Dữ liệu tự thu lấy, kết quả nằm ở dòng `demo mms` của nhat-ky.txt.
    static let audioStreamTest = """
    <!doctype html>
    <meta charset="utf-8"><meta name="viewport" content="width=device-width">
    <body style="background:#222">
    <script>
      const say = (text) => webkit.messageHandlers.duoplay.postMessage(`demo:mms ${text}`);
      const next = (target, type) => new Promise((done) => target.addEventListener(type, done, { once: true }));
      (async () => {
        const type = 'audio/mp4; codecs="mp4a.40.2"';
        say(`có ManagedMediaSource: ${!!window.ManagedMediaSource}, MediaSource: ${!!window.MediaSource}, `
          + `nhận AAC: ${window.ManagedMediaSource?.isTypeSupported(type)}, `
          + `nhận Opus: ${window.ManagedMediaSource?.isTypeSupported('audio/webm; codecs="opus"')}, `
          + `audioSession: ${navigator.audioSession?.type}, chế độ: ${window.__duoplay?.audioMode}`);
        const context = new AudioContext();
        const output = context.createMediaStreamDestination();
        const tone = context.createOscillator();
        tone.connect(output);
        tone.start();
        await context.resume();
        const recorder = new MediaRecorder(output.stream, { mimeType: 'audio/mp4' });
        const parts = [];
        recorder.ondataavailable = (e) => parts.push(e.data);
        recorder.start();
        setTimeout(() => recorder.stop(), 4000);
        await next(recorder, 'stop');
        const data = await new Blob(parts).arrayBuffer();
        say(`thu được ${data.byteLength} byte, kiểu ${recorder.mimeType}`);

        const media = document.createElement('audio');
        media.disableRemotePlayback = true;
        const source = new ManagedMediaSource();
        media.src = URL.createObjectURL(source);
        document.body.append(media);
        await next(source, 'sourceopen');
        const buffer = source.addSourceBuffer(type);
        buffer.appendBuffer(data);
        await next(buffer, 'updateend');
        await media.play();
        setTimeout(() => say(`KẾT QUẢ: đang phát ${!media.paused}, tới giây ${media.currentTime.toFixed(1)}, `
          + `lỗi ${media.error?.message}`), 2500);
      })().catch((error) => say(`KẾT QUẢ: lỗi ${error}`));
    </script>
    """
}
#endif
