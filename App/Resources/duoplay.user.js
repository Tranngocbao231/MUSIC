// ==UserScript==
// @name         DuoPlay
// @description  Chặn quảng cáo, phát nền và PiP cho YouTube + YouTube Music
// @version      1.0.0
// @match        https://www.youtube.com/*
// @match        https://m.youtube.com/*
// @match        https://music.youtube.com/*
// @run-at       document-start
// @inject-into  page
// @grant        none
// @noframes
// ==/UserScript==

// File này chạy ở 2 nơi: được app nhúng vào WKWebView, hoặc cài thẳng vào
// tiện ích Userscripts của Safari. Không dùng innerHTML vì YouTube bật Trusted Types.
(() => {
  'use strict';
  if (window.__duoplay) return;

  const config = Object.assign({ blockAds: true, audioOnly: true }, window.__duoplayConfig);
  const native = window.webkit?.messageHandlers?.duoplay;
  const onMusic = location.hostname === 'music.youtube.com';
  const stats = { prunedFields: 0, skippedAds: 0 };

  function currentVideo() {
    const videos = [...document.querySelectorAll('video, audio')]
      .filter((v) => !v.closest('ytm-video-preview')); // trang chủ tự phát thử, không phải video đang xem
    return videos.find((v) => !v.paused) || videos.find((v) => v.currentSrc) || null;
  }

  // Tiếng vẫn ra loa khi gạt nút im lặng, kể cả lúc vừa chuyển từ nhạc sang video.
  if (navigator.audioSession && ['player', 'music'].includes(config.role)) {
    try { navigator.audioSession.type = 'playback'; } catch { /* bản iOS cũ */ }
  }

  // ------------------------------------ Nhạc chỉ tải tiếng (YouTube Music)

  // Trình phát của YouTube có sẵn chế độ cho loa thông minh: chỉ tải tiếng, trang hiện ảnh bìa.
  // Nó đọc cờ `deviceIsAudioOnly` lúc khởi động. Máy nào không phát được kiểu đó thì chuyển sang
  // `lowest`: vẫn tải hình nhưng ở mức nhỏ nhất và bị ảnh bìa che đi.
  const AUDIO_KEY = 'dp-audio-only'; // 'ok' khi đã từng phát được, hoặc thời điểm phát hiện bị hỏng
  const AUDIO_RETRY = 7 * 24 * 3600 * 1000;

  function chooseAudioMode() {
    if (!onMusic) return 'off';
    if (!config.audioOnly) { // tắt rồi bật lại trong Cài đặt là thử lại từ đầu
      localStorage.removeItem(AUDIO_KEY);
      return 'off';
    }
    return Date.now() - Number(localStorage.getItem(AUDIO_KEY)) < AUDIO_RETRY ? 'lowest' : 'audio';
  }
  const audioMode = chooseAudioMode();

  function keepLowestVideo(streams) {
    if (audioMode !== 'lowest' || !Array.isArray(streams?.adaptiveFormats)) return;
    const lowest = {}; // mỗi kiểu nén giữ một mức, để trình phát còn chọn được kiểu máy hỗ trợ
    for (const format of streams.adaptiveFormats) {
      const codec = format.mimeType?.match(/^video\/.*codecs="(\w+)/)?.[1];
      if (codec && !(lowest[codec]?.height <= format.height)) lowest[codec] = format;
    }
    const kept = new Set(Object.values(lowest));
    streams.adaptiveFormats = streams.adaptiveFormats.filter((f) => !f.mimeType?.startsWith('video/') || kept.has(f));
  }

  function watchAudioMode() {
    Object.defineProperty(Object.prototype, 'deviceIsAudioOnly', { configurable: true, writable: true, value: true });
    let failures = 0;
    let stuckSeconds = 0;
    let listening = null;
    const fail = () => {
      failures++;
      stuckSeconds = 0;
      if (failures < (localStorage.getItem(AUDIO_KEY) === 'ok' ? 4 : 1)) return;
      localStorage.setItem(AUDIO_KEY, String(Date.now()));
      location.reload();
    };
    document.addEventListener('timeupdate', (e) => {
      if (!(e.target instanceof HTMLAudioElement) || e.target.currentTime < 1) return;
      failures = 0;
      if (localStorage.getItem(AUDIO_KEY) !== 'ok') localStorage.setItem(AUDIO_KEY, 'ok');
    }, true);
    setInterval(() => {
      const player = document.querySelector('#movie_player');
      if (!player?.getPlayerState) return;
      if (listening !== player) {
        listening = player;
        // 5: trình duyệt không phát được dữ liệu. Các mã khác là do bài hát, ví dụ bị chặn ở Việt Nam.
        player.addEventListener('onError', (error) => { if ((error?.data ?? error) === 5) fail(); });
      }
      const media = player.querySelector('audio, video');
      const isStuck = player.getPlayerState() === 3 && !(media?.readyState >= 3) && navigator.onLine;
      stuckSeconds = isStuck ? stuckSeconds + 1 : 0;
      // Mạng chậm cũng gây ra cảnh này, nên máy đã từng phát được thì không tính là hỏng.
      if (stuckSeconds >= 15 && localStorage.getItem(AUDIO_KEY) !== 'ok') fail();
    }, 1000);
  }
  if (audioMode === 'audio') watchAudioMode();

  // ---------------------------------------------------------------- Quảng cáo

  const AD_FIELDS = ['adPlacements', 'adSlots', 'playerAds', 'adBreakHeartbeatParams'];

  function cleanPlayerData(data) {
    if (!data || typeof data !== 'object') return data;
    const items = Array.isArray(data) ? (data.length <= 8 ? data : []) : [data];
    for (const item of items) {
      for (const target of [item, item?.playerResponse]) {
        if (!target || typeof target !== 'object') continue;
        keepLowestVideo(target.streamingData);
        // Có bài YouTube Music bắt dừng khi thu nhỏ trang bài hát, làm nút "bài tiếp theo" thành im lặng.
        const mini = target.playabilityStatus?.miniplayer?.miniplayerRenderer;
        if (mini) mini.playbackMode = 'PLAYBACK_MODE_ALLOW';
        for (const field of AD_FIELDS) {
          if (config.blockAds && field in target) {
            delete target[field];
            stats.prunedFields++;
          }
        }
      }
    }
    return data;
  }

  // Lớp 1: gỡ thông tin quảng cáo khỏi dữ liệu trước khi trình phát đọc tới.
  function hookPlayerData() {
    JSON.parse = new Proxy(JSON.parse, {
      apply: (fn, self, args) => cleanPlayerData(Reflect.apply(fn, self, args)),
    });
    Response.prototype.json = new Proxy(Response.prototype.json, {
      apply: (fn, self, args) => Reflect.apply(fn, self, args).then(cleanPlayerData),
    });
    let initial = cleanPlayerData(window.ytInitialPlayerResponse);
    // Safari có thể nạp script trễ, khi trang đã khai báo biến này bằng `var` và
    // không cho định nghĩa lại. Lúc đó dữ liệu đã được gỡ ngay ở dòng trên.
    if (Object.getOwnPropertyDescriptor(window, 'ytInitialPlayerResponse')?.configurable === false) return;
    Object.defineProperty(window, 'ytInitialPlayerResponse', {
      configurable: true,
      enumerable: true,
      get: () => initial,
      set: (value) => { initial = cleanPlayerData(value); },
    });
  }

  // Lớp 2: ẩn các ô quảng cáo trong danh sách.
  function hideAdSlots() {
    const style = document.createElement('style');
    style.textContent = `
      ad-slot-renderer, ytm-companion-ad-renderer, ytm-promoted-video-renderer,
      ytm-promoted-sparkles-web-renderer, ytm-promoted-sparkles-text-search-renderer,
      ytd-ad-slot-renderer, ytd-in-feed-ad-layout-renderer, ytd-display-ad-renderer,
      ytd-promoted-sparkles-web-renderer, ytd-banner-promo-renderer, ytd-companion-slot-renderer,
      ytmusic-mealbar-promo-renderer, ytmusic-statement-banner-renderer,
      #masthead-ad, #player-ads, .ytp-ad-overlay-container, .ytp-ad-image-overlay
      { display: none !important; }
      :is(ytm-rich-item-renderer, ytd-rich-item-renderer):has(ad-slot-renderer, ytd-ad-slot-renderer)
      { display: none !important; }`;
    (document.head || document.documentElement).append(style);
  }

  // Lớp 3: nếu quảng cáo vẫn lọt vào trình phát thì tắt tiếng và tua tới cuối.
  const SKIP_BUTTONS = '.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern';
  const beforeAd = new WeakMap();

  function skipVideoAd(video) {
    const player = video.closest('.html5-video-player');
    const inAd = player?.matches('.ad-showing, .ad-interrupting');
    if (!inAd) {
      if (beforeAd.has(video)) {
        video.muted = beforeAd.get(video);
        beforeAd.delete(video);
      }
      return;
    }
    // Lớp CSS báo quảng cáo có thể còn sót khi video chính đã tải: không được tua nhầm nó.
    const contentLength = Number(player.getPlayerResponse?.()?.videoDetails?.lengthSeconds);
    if (contentLength && Math.abs(contentLength - video.duration) < 2) return;

    if (!beforeAd.has(video)) {
      beforeAd.set(video, video.muted);
      stats.skippedAds++;
    }
    video.muted = true;
    player.querySelector(SKIP_BUTTONS)?.click();
    if (Number.isFinite(video.duration) && video.currentTime < video.duration - 0.5) {
      video.currentTime = video.duration;
    }
  }

  if (config.blockAds || audioMode === 'lowest') hookPlayerData();
  if (config.blockAds) {
    hideAdSlots();
    for (const type of ['loadedmetadata', 'playing', 'timeupdate']) {
      document.addEventListener(type, (e) => {
        if (e.target instanceof HTMLMediaElement) skipVideoAd(e.target);
      }, true);
    }
  }

  // ----------------------------------------------------------------- Phát nền

  const readHidden = Object.getOwnPropertyDescriptor(Document.prototype, 'hidden').get;
  const isReallyHidden = () => readHidden.call(document);

  // Trang luôn nghĩ mình đang hiện, nên không tự dừng khi thoát ra ngoài.
  for (const [name, value] of [['hidden', false], ['visibilityState', 'visible'],
    ['webkitHidden', false], ['webkitVisibilityState', 'visible']]) {
    Object.defineProperty(Document.prototype, name, { configurable: true, get: () => value });
  }

  const RESUME_WINDOW = 4000;
  const RETURN_WINDOW = 1500;
  const pausedByPage = new WeakSet();
  let systemPause = { video: null, at: 0 };
  let resumeTarget = null;
  let resumeUntil = 0;

  HTMLMediaElement.prototype.pause = new Proxy(HTMLMediaElement.prototype.pause, {
    apply(fn, self, args) {
      pausedByPage.add(self);
      return Reflect.apply(fn, self, args);
    },
  });

  // iOS dừng video đúng lúc app vào nền, và có khi cả lúc quay lại. Chỉ phát lại trong
  // vài giây đầu, để nút dừng trên màn hình khoá vẫn có tác dụng sau đó.
  function keepPlaying() {
    const video = resumeTarget;
    if (!video || !video.paused || video.ended || pausedByPage.has(video)) return;
    if (Date.now() < resumeUntil) video.play().catch(() => {});
  }

  function resumeIfStopped(video, duration) {
    resumeTarget = video;
    resumeUntil = Date.now() + duration;
  }

  function onHidden() {
    const video = currentVideo();
    const justStopped = video && systemPause.video === video && Date.now() - systemPause.at < 1500;
    resumeIfStopped(video && (!video.paused || justStopped) ? video : null, RESUME_WINDOW);
    keepPlaying();
  }

  function onVisible() {
    const video = currentVideo();
    resumeIfStopped(video && !video.paused ? video : null, RETURN_WINDOW);
  }

  for (const type of ['visibilitychange', 'webkitvisibilitychange']) {
    window.addEventListener(type, (e) => {
      e.stopImmediatePropagation();
      if (type !== 'visibilitychange') return;
      if (isReallyHidden()) onHidden();
      else onVisible();
    }, true);
  }

  document.addEventListener('play', (e) => pausedByPage.delete(e.target), true);
  document.addEventListener('pause', (e) => {
    if (pausedByPage.has(e.target)) return;
    systemPause = { video: e.target, at: Date.now() };
    // Phát lại ngay: khi trang bị ẩn, trình duyệt dồn mọi hẹn giờ về nhịp 1 giây nên chờ là nghe khựng.
    keepPlaying();
    setTimeout(keepPlaying, 50);
  }, true);

  // Không cho hiện hộp thoại "Bạn vẫn đang xem chứ?" khi nghe lâu.
  setInterval(() => { window._lact = Date.now(); }, 60000);

  // --------------------------------------------------------------------- PiP

  const PIP = 'picture-in-picture';
  let autoEntered = false;

  function enterPiP() {
    const video = currentVideo();
    if (!video) return false;
    video.removeAttribute('disablepictureinpicture');
    if (video.webkitSupportsPresentationMode?.(PIP)) {
      video.webkitSetPresentationMode(PIP);
      return true;
    }
    return false;
  }

  function togglePiP() {
    const video = currentVideo();
    if (video?.webkitPresentationMode === PIP) {
      video.webkitSetPresentationMode('inline');
      return true;
    }
    return enterPiP();
  }

  function autoPiP() {
    const video = currentVideo();
    if (!video || video.paused || video.muted || video.webkitPresentationMode !== 'inline') return false;
    if (!video.videoWidth || audioMode === 'lowest') return false; // chỉ nghe: không có gì để đưa vào cửa sổ
    autoEntered = enterPiP();
    return autoEntered;
  }

  function leaveAutoPiP() {
    const video = currentVideo();
    if (autoEntered && video?.webkitPresentationMode === PIP) {
      if (!video.paused) resumeIfStopped(video, RETURN_WINDOW);
      video.webkitSetPresentationMode('inline');
    }
    autoEntered = false;
  }

  // Giấu việc vào/ra PiP với trang để nó không kéo video về lại.
  let lastMode = 'inline';
  window.addEventListener('webkitpresentationmodechanged', (e) => {
    const mode = e.target.webkitPresentationMode;
    if (mode === PIP || lastMode === PIP) e.stopImmediatePropagation();
    lastMode = mode;
  }, true);

  // ------------------------------------------------- Chuyển YouTube <-> Music

  function trackURL() {
    const playerId = document.querySelector('#movie_player')?.getVideoData?.()?.video_id;
    const id = (onMusic && playerId)
      || new URLSearchParams(location.search).get('v')
      || location.pathname.match(/^\/shorts\/([\w-]{11})/)?.[1];
    if (!id) return null;
    const url = new URL(onMusic ? 'https://m.youtube.com/watch' : 'https://music.youtube.com/watch');
    url.searchParams.set('v', id);
    const seconds = Math.floor(currentVideo()?.currentTime || 0);
    if (seconds > 5) url.searchParams.set('t', String(seconds));
    return url.href;
  }

  // Báo cho app biết để dừng bên còn lại. Bỏ qua video xem trước không tiếng.
  function reportPlaying(e) {
    const media = e.target;
    if (media instanceof HTMLMediaElement && !media.paused && !media.muted) native.postMessage('playing');
  }
  if (native) {
    document.addEventListener('playing', reportPlaying, true);
    document.addEventListener('volumechange', reportPlaying, true);
  }

  // ------------------------------------- Trộn bài và lặp lại (YouTube Music)

  function pressPlayerBar(method, selector) {
    const bar = document.querySelector('ytmusic-player-bar');
    if (typeof bar?.[method] === 'function') bar[method]();
    else bar?.querySelector(selector)?.click();
  }
  const toggleShuffle = () => pressPlayerBar('onShuffleButtonClick', '.shuffle button');
  const cycleRepeat = () => pressPlayerBar('onRepeatButtonClick', '.repeat button');

  // Trang ghi trạng thái vào thuộc tính của thanh phát; báo lại để nút trong app sáng/tắt đúng.
  let reportedModes = {};
  function reportModes() {
    const bar = document.querySelector('ytmusic-player-bar');
    const modes = {
      shuffle: bar?.hasAttribute('shuffle-on') ? 'on' : 'off',
      repeat: bar?.getAttribute('repeat-mode') || 'NONE',
    };
    for (const [name, value] of Object.entries(modes)) {
      if (reportedModes[name] !== value) native.postMessage(`${name}:${value}`);
    }
    reportedModes = modes;
  }
  if (native) {
    reportModes();
    new MutationObserver(reportModes).observe(document, {
      subtree: true, attributes: true, attributeFilter: ['shuffle-on', 'repeat-mode'],
    });
  }

  // Trong Safari không có thanh công cụ của app nên thêm 2 nút nổi.
  function addSafariButtons() {
    const host = document.createElement('div');
    host.id = 'duoplay-controls';
    host.style.cssText = 'position:fixed;right:8px;top:45%;z-index:2147483647;display:grid;gap:8px';
    const root = host.attachShadow({ mode: 'open' });
    const addButton = (text, label, action) => {
      const button = document.createElement('button');
      button.textContent = text;
      button.setAttribute('aria-label', label);
      button.style.cssText = 'width:44px;height:44px;border-radius:22px;color:#fff;'
        + 'font:600 13px -apple-system,sans-serif;border:1px solid rgba(255,255,255,.35);'
        + 'background:linear-gradient(rgba(255,255,255,.2),transparent 50%),rgba(0,0,0,.3);'
        + '-webkit-backdrop-filter:blur(10px) saturate(1.8);backdrop-filter:blur(10px) saturate(1.8);'
        + 'box-shadow:0 0 0 .5px rgba(0,0,0,.35),0 6px 14px rgba(0,0,0,.35)';
      button.addEventListener('click', action);
      root.append(button);
    };
    addButton('PiP', 'Xem trong cửa sổ nổi', togglePiP);
    addButton('⇄', onMusic ? 'Mở bằng YouTube' : 'Mở bằng YouTube Music', () => {
      location.href = trackURL() || (onMusic ? 'https://m.youtube.com/' : 'https://music.youtube.com/');
    });
    document.body.append(host);
  }
  if (!native) {
    if (document.body) addSafariButtons();
    else document.addEventListener('DOMContentLoaded', addSafariButtons, { once: true });
  }

  Object.defineProperty(window, '__duoplay', {
    value: {
      stats, audioMode, keepPlaying, togglePiP, autoPiP, leaveAutoPiP, trackURL, toggleShuffle, cycleRepeat,
      pause: () => currentVideo()?.pause(),
    },
  });
})();
