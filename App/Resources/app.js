// Giao diện chỉ dùng trong app: bố cục vừa màn hình iPhone, trình phát video, trang nhạc.
// Chạy sau duoplay.user.js. Không dùng innerHTML vì YouTube bật Trusted Types.
//
// App có 3 trang web, phân biệt bằng `role`:
//   browse: YouTube (trang chủ, tìm kiếm, Shorts)   player: video đang xem   music: YouTube Music
(() => {
  'use strict';
  const core = window.__duoplay;
  if (!core || window.__duoplayApp || window.top !== window) return;

  const config = Object.assign({ role: 'browse' }, window.__duoplayConfig);
  const root = document.documentElement;
  const send = (message) => window.webkit?.messageHandlers?.duoplay?.postMessage(message);
  const onReady = (fn) => (document.body ? fn() : document.addEventListener('DOMContentLoaded', fn, { once: true }));
  const api = {};
  Object.defineProperty(window, '__duoplayApp', { value: api });

  // ------------------------------------------------------------------ Công cụ

  function el(tag, props = {}, ...children) {
    const node = document.createElement(tag);
    for (const [key, value] of Object.entries(props)) {
      if (key === 'class') node.className = value;
      else if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
      else if (key.startsWith('aria-') || key === 'role') node.setAttribute(key, value);
      else node[key] = value;
    }
    node.append(...children);
    return node;
  }

  const ICONS = {
    down: 'M7.41 8.59 12 13.17l4.59-4.58L18 10l-6 6-6-6z',
    play: 'M8 5v14l11-7z',
    pause: 'M6 19h4V5H6v14zm8-14v14h4V5h-4z',
    replay: 'M12 5V1L7 6l5 5V7c3.31 0 6 2.69 6 6s-2.69 6-6 6-6-2.69-6-6H4c0 4.42 3.58 8 8 8s8-3.58 8-8-3.58-8-8-8z',
    forward: 'M12 5V1l5 5-5 5V7c-3.31 0-6 2.69-6 6s2.69 6 6 6 6-2.69 6-6h2c0 4.42-3.58 8-8 8s-8-3.58-8-8 3.58-8 8-8z',
    previous: 'M6 6h2v12H6zm3.5 6 8.5 6V6z',
    next: 'M6 18l8.5-6L6 6v12zM16 6v12h2V6h-2z',
    full: 'M7 14H5v5h5v-2H7v-3zm-2-4h2V7h3V5H5v5zm12 7h-3v2h5v-5h-2v3zM14 5v2h3v3h2V5h-5z',
    exitFull: 'M5 16h3v3h2v-5H5v2zm3-8H5v2h5V5H8v3zm6 11h2v-3h3v-2h-5v5zm2-11V5h-2v5h5V8h-3z',
    captions: 'M19 4H5a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6a2 2 0 0 0-2-2zm-8 7H9.5v-.5h-2v3h2V13H11v1a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1v1zm7 0h-1.5v-.5h-2v3h2V13H18v1a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1v1z',
    pip: 'M19 7h-8v6h8V7zm2-4H3a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h18a2 2 0 0 0 2-2V5a2 2 0 0 0-2-2zm0 16H3V5h18v14z',
    swap: 'M6.99 11 3 15l3.99 4v-3H14v-2H6.99v-3zM21 9l-3.99-4v3H10v2h7.01v3L21 9z',
    settings: 'M19.14 12.94c.04-.3.06-.61.06-.94s-.02-.64-.07-.94l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.49.49 0 0 0-.59-.22l-2.39.96a7.03 7.03 0 0 0-1.62-.94l-.36-2.54a.48.48 0 0 0-.48-.41h-3.84a.47.47 0 0 0-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96a.48.48 0 0 0-.59.22L2.74 8.87a.48.48 0 0 0 .12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32a.48.48 0 0 0-.12-.61l-2.01-1.58zM12 15.6a3.6 3.6 0 1 1 0-7.2 3.6 3.6 0 0 1 0 7.2z',
    check: 'M9 16.17 4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z',
    like: 'M1 21h4V9H1v12zm22-11a2 2 0 0 0-2-2h-6.31l.95-4.57.03-.32c0-.41-.17-.79-.44-1.06L14.17 1 7.59 7.59C7.22 7.95 7 8.45 7 9v10a2 2 0 0 0 2 2h9c.83 0 1.54-.5 1.84-1.22l3.02-7.05c.09-.23.14-.47.14-.73v-2z',
    dislike: 'M15 3H6c-.83 0-1.54.5-1.84 1.22l-3.02 7.05c-.09.23-.14.47-.14.73v2a2 2 0 0 0 2 2h6.31l-.95 4.57-.03.32c0 .41.17.79.44 1.06L9.83 23l6.59-6.59c.36-.36.58-.86.58-1.41V5a2 2 0 0 0-2-2zm4 0v12h4V3h-4z',
    share: 'M14 9V5l7 7-7 7v-4.1c-5 0-8.5 1.6-11 5.1 1-5 4-10 11-11z',
  };

  function svg(tag, attributes, ...children) {
    const node = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
    node.append(...children);
    return node;
  }
  function icon(name, label) {
    const image = svg('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' }, svg('path', { d: ICONS[name] }));
    if (label) image.append(svg('text', { x: 12, y: 15.7, 'text-anchor': 'middle' }, label));
    return image;
  }
  const button = (name, label, onclick, extra = {}) =>
    el('button', { type: 'button', 'aria-label': label, onclick, ...extra }, icon(name));

  // Khung riêng (shadow DOM) để CSS của trang và của app không lẫn vào nhau.
  function shadowHost(id, css, ...children) {
    const host = el('div', { id });
    host.attachShadow({ mode: 'open' }).append(el('style', { textContent: css }), ...children);
    return host;
  }

  // ------------------------------------------------------------------- Bố cục

  // App báo phần màn hình bị che: tai thỏ, thanh vuốt ở đáy và thanh kính nổi.
  api.setInsets = (insets) => {
    for (const [name, value] of Object.entries(insets)) root.style.setProperty(`--dp-${name}`, `${value}px`);
  };
  api.setInsets(Object.assign({ top: 0, bottom: 0, home: 0 }, config.insets));
  root.classList.add('dp', `dp-${config.role}`);

  const LAYOUT = {
    browse: `
      ytm-pivot-bar-renderer { display: none !important; }
      ytm-app { padding-bottom: calc(var(--dp-bottom) + 12px) !important; }
      yt-reel-player-overlay-view-model { transform: translateY(calc(-1 * var(--dp-bottom))); }`,

    player: `
      html, body { background: #0f0f0f !important; }
      ytm-mobile-topbar-renderer, .mobile-topbar-header-background, ytm-pivot-bar-renderer
        { display: none !important; }
      ytm-app { padding: var(--dp-top) 0 calc(var(--dp-home) + 16px) !important; }
      body::before { content: ''; position: fixed; inset: 0 0 auto; height: var(--dp-top); background: #000; z-index: 4; }
      #player-container-id { top: var(--dp-top) !important; z-index: 5 !important; background: #000; }
      #player-control-container, #player-endscreen-container, .ytp-unmute
        { opacity: 0 !important; pointer-events: none !important; }

      html.dp-full, html.dp-full body { overflow: hidden !important; }
      html.dp-full ytm-app { visibility: hidden; }
      html.dp-full #player-container-id
        { inset: 0 !important; width: 100vw !important; height: 100vh !important; max-width: none !important; }
      html.dp-full :is(#player, #movie_player)
        { width: 100% !important; height: 100% !important; max-height: none !important; padding: 0 !important; }
      html.dp-full #movie_player .html5-video-container { height: 100% !important; }
      html.dp-full #movie_player video
        { inset: 0 !important; width: 100% !important; height: 100% !important; object-fit: contain !important; }
      html.dp-full.dp-fill #movie_player video { object-fit: cover !important; }`,

    music: `
      html {
        --ytmusic-nav-bar-height: calc(52px + var(--dp-top)) !important;
        --ytmusic-scrollbar-width: 0px !important;
      }
      .app-install-link { display: none !important; }
      ytmusic-nav-bar { padding-top: var(--dp-top) !important; }
      .center-content.ytmusic-nav-bar { height: 52px !important; padding: 0 !important; }
      ytmusic-app-layout > #content { margin-bottom: calc(var(--dp-bottom) + 12px) !important; }
      ytmusic-app-layout[player-visible] > #content { margin-bottom: calc(var(--dp-bottom) + 80px) !important; }

      /* Thanh bài đang phát: nổi ngay trên thanh kính thay vì nằm bên dưới nó. */
      ytmusic-app-layout > #player-bar-background { display: none !important; }
      ytmusic-app-layout > ytmusic-player-bar {
        left: 12px !important; bottom: calc(var(--dp-bottom) + 4px) !important;
        width: calc(100vw - 24px) !important; border-radius: 16px; overflow: hidden;
        box-shadow: 0 0 0 .5px rgba(255,255,255,.22), 0 8px 24px rgba(0,0,0,.5);
      }

      /* Ảnh/video nhỏ trong thanh đó thật ra là trình phát, định vị theo trang bài đang phát. */
      ytmusic-app-layout:not([player-page-open]) ytmusic-player#player {
        left: 20px !important; top: auto !important; bottom: calc(var(--dp-bottom) + 12px - var(--dp-home)) !important;
        border-radius: 8px; overflow: hidden;
      }

      /* Trang bài đang phát: chừa tai thỏ và thanh vuốt. */
      ytmusic-app-layout > ytmusic-player-page {
        top: var(--dp-top) !important; bottom: auto !important;
        height: calc(100vh - var(--dp-top) - var(--dp-home)) !important;
        --ytmusic-player-page-inner-height: calc(100vh - var(--dp-top) - var(--dp-home)) !important;
      }
      ytmusic-app-layout > ytmusic-player-page::before {
        content: ''; position: absolute; left: 0; right: 0; z-index: -1; background: #030303;
        top: calc(-1 * var(--dp-top)); height: 100vh;
      }

      /* Đang vuốt xuống: cho thấy danh sách phía sau, bình thường trang ẩn nó đi. */
      ytmusic-app-layout.dp-dragging > #content { visibility: visible !important; }

      /* Khi mở danh sách "Tiếp theo", trang tự tính chỗ đặt ảnh bìa nhỏ mà không biết tới tai thỏ. */
      ytmusic-player-page[player-page-ui-state=TABS_VIEW] ytmusic-player#player { translate: 0 calc(var(--dp-top) - 6px); }
      body:has(ytmusic-player-page[player-page-ui-state=TABS_VIEW]) > #dp-music-tools { display: none; }

      /* Chỉ phát tiếng: video ca nhạc hiện ảnh đứng yên thay cho hình. */
      html.dp-still ytmusic-player #movie_player { background: #000 var(--dp-cover) center / contain no-repeat !important; }
      html.dp-still ytmusic-player .html5-video-container { opacity: 0 !important; }

      /* Trang này giãn dòng rất rộng cho chữ Việt; thu lại để iPhone thấy được nhiều hơn. */
      ytmusic-chip-cloud-renderer, ytmusic-chip-cloud-renderer #chips { height: 56px !important; }
      ytmusic-chip-cloud-chip-renderer { padding: 6px 0 !important; }
      ytmusic-carousel-shelf-renderer { margin-bottom: 4px !important; }
      ytmusic-carousel-shelf-basic-header-renderer .title { font-size: 22px !important; line-height: 1.3 !important; }
      ytmusic-carousel-shelf-basic-header-renderer .strapline { line-height: 1.3 !important; }
      :is(ytmusic-two-row-item-renderer, ytmusic-responsive-list-item-renderer)
        :is(.title, .subtitle, .secondary-flex-columns) { line-height: 1.4 !important; }
      ytmusic-carousel-shelf-renderer :is(#previous-items-button, #next-items-button) { display: none !important; }`,
  };
  root.append(el('style', { textContent: LAYOUT[config.role] }));

  // ------------------------------------------------------ Trang YouTube (browse)

  // Video mở ở trang riêng (role `player`) để trang này giữ nguyên chỗ đang cuộn.
  function watchURL(href) {
    const url = new URL(href, location.href);
    return url.origin === location.origin && url.pathname === '/watch' ? url.href : null;
  }

  // Liên kết được bấm, trừ khi người dùng bấm vào một nút nằm trong nó.
  function clickedLink(e) {
    const target = e.composedPath().find((node) => node.localName === 'a' || node.localName === 'button');
    return target?.localName === 'a' && target.href ? target : null;
  }

  function takeOver(e, message) {
    e.preventDefault();
    e.stopImmediatePropagation();
    send(message);
  }

  // YouTube chuyển trang bằng sự kiện `navigate` của riêng nó, kể cả khi thứ được bấm không phải liên kết,
  // ví dụ ảnh kênh dưới video. Script này nghe trước trang nên giành được những địa chỉ app phải tự mở.
  // `messageFor` trả về tin gửi cho app, hoặc null nếu để trang tự chuyển.
  function interceptNavigation(messageFor) {
    window.addEventListener('navigate', (e) => {
      const message = e.detail?.href && messageFor(new URL(e.detail.href, location.href));
      if (message) takeOver(e, message);
    }, true);
    history.pushState = new Proxy(history.pushState, {
      apply(fn, self, args) {
        const result = Reflect.apply(fn, self, args);
        const message = messageFor(new URL(location.href));
        if (message) { // trang đã chuyển mất rồi: quay lại chỗ cũ
          send(message);
          history.back();
        }
        return result;
      },
    });
  }

  // Tên lớp là nút tương ứng trên thanh điều hướng của trang (đang bị ẩn, app có nút riêng).
  const SECTIONS = {
    home: { path: '/', tab: 'pivot-w2w' },
    shorts: { path: '/shorts/', tab: 'pivot-shorts' },
    subscriptions: { path: '/feed/subscriptions', tab: 'pivot-subs' },
    you: { path: '/feed/library', tab: 'pivot-you' },
  };

  function setUpBrowse() {
    window.addEventListener('click', (e) => {
      const link = clickedLink(e);
      const video = link && watchURL(link.href);
      if (video) takeOver(e, `open:${video}`);
    }, true);

    const sectionOf = (path) => (path === '/' ? 'home' : path.startsWith('/shorts') ? 'shorts'
      : path === SECTIONS.subscriptions.path ? 'subscriptions' : /^\/feed\/(library|you)/.test(path) ? 'you' : '');
    const report = () => send(`section:${sectionOf(location.pathname)}`);
    interceptNavigation((url) => (watchURL(url.href) ? `open:${url.href}` : null));
    for (const name of ['pushState', 'replaceState']) {
      history[name] = new Proxy(history[name], {
        apply(fn, self, args) {
          const result = Reflect.apply(fn, self, args);
          report();
          return result;
        },
      });
    }
    window.addEventListener('popstate', report);
    report();

    api.goTo = (section) => {
      if (sectionOf(location.pathname) === section) {
        window.scrollTo({ top: 0, behavior: 'smooth' });
        return;
      }
      // Ưu tiên bấm hộ nút của trang: mở Shorts bằng đường dẫn thì trang không tải video.
      const { path, tab } = SECTIONS[section];
      const siteTab = document.querySelector(`.pivot-bar-item-tab.${tab}`);
      if (siteTab) siteTab.click();
      else navigate(path);
    };
    api.open = navigate;
  }

  // Chuyển trang mà không nạp lại từ đầu: bộ điều hướng của YouTube bắt sự kiện bấm liên kết.
  function navigate(href) {
    const app = document.querySelector('ytm-app');
    if (!app) { location.href = href; return; }
    const link = el('a', { href });
    link.style.display = 'none';
    app.append(link);
    link.click();
    link.remove();
  }

  // ---------------------------------------------------------- Trình phát video

  const PLAYER_CSS = `
    :host { position: absolute; inset: 0; z-index: 60; font: 500 13px -apple-system, system-ui, sans-serif; color: #fff;
      -webkit-user-select: none; user-select: none; -webkit-tap-highlight-color: transparent; }
    * { box-sizing: border-box; }
    button { all: unset; box-sizing: border-box; display: grid; place-items: center; width: 44px; height: 44px;
      flex: none; cursor: pointer; -webkit-tap-highlight-color: transparent; }
    button:active { transform: scale(.88); }
    button:focus-visible { outline: 2px solid #fff; border-radius: 10px; }
    button[disabled] { opacity: .3; pointer-events: none; }
    svg { width: 24px; height: 24px; fill: #fff; filter: drop-shadow(0 0 3px rgba(0,0,0,.6)); pointer-events: none; }
    svg text { font: 700 7.5px -apple-system, system-ui, sans-serif; }
    [hidden] { display: none !important; }

    .touch { position: absolute; inset: 0; touch-action: none; }
    .shade { position: absolute; inset: 0; pointer-events: none; background: rgba(0,0,0,.4); }
    .controls, .shade { opacity: 0; transition: opacity .2s; }
    .controls { position: absolute; inset: 0; pointer-events: none; }
    .shown .controls, .shown .shade { opacity: 1; }
    .shown .controls button { pointer-events: auto; }
    .scrubbing .top, .scrubbing .middle, .scrubbing .extras { opacity: 0; }

    .top { position: absolute; left: 4px; right: 4px; top: 4px; display: flex; align-items: flex-start; }
    .heading { flex: 1; min-width: 0; padding: 4px 12px; visibility: hidden; }
    .heading div { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .title { font-weight: 600; font-size: 16px; line-height: 20px; }
    .channel { font-size: 12px; line-height: 16px; opacity: .75; }
    .on { position: relative; }
    .on::after { content: ''; position: absolute; left: 11px; right: 11px; bottom: 5px; height: 2.5px; border-radius: 2px; background: #f03; }
    .switch { width: 52px; }
    .switch span { position: relative; width: 38px; height: 16px; border-radius: 8px; background: rgba(255,255,255,.35); }
    .switch svg { position: absolute; top: -3px; left: -2px; width: 22px; height: 22px; padding: 4px; border-radius: 50%;
      background: #5b5b5b; transition: transform .15s; filter: none; }
    .switch[aria-checked=true] svg { transform: translateX(20px); background: #fff; fill: #0f0f0f; }

    .middle { position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%); display: flex; align-items: center; gap: 14px; }
    .middle button, .round { border-radius: 50%; background: rgba(0,0,0,.4); }
    .middle .skip svg { width: 28px; height: 28px; }
    .middle .main { width: 58px; height: 58px; }
    .middle .main svg { width: 36px; height: 36px; }

    .row { position: absolute; left: 8px; right: 8px; bottom: 10px; display: flex; align-items: center; justify-content: space-between; }
    .round { width: 38px; height: 38px; }
    .time { display: flex; align-items: center; height: 24px; padding: 0 10px; border-radius: 12px; background: rgba(0,0,0,.45);
      font-size: 12px; font-variant-numeric: tabular-nums; white-space: pre; }
    .live { width: auto; height: 24px; font-weight: 700; display: flex; }
    .live::before { content: '●'; color: #aaa; margin-right: 5px; }
    .live.edge::before { color: #f03; }

    /* Thanh tua nằm ngoài .controls: cầm dọc thì luôn thấy một vạch mảnh ở mép dưới video. */
    .bar { position: absolute; left: 0; right: 0; bottom: 0; height: 20px; touch-action: none; cursor: pointer; pointer-events: none; }
    .shown .bar { pointer-events: auto; }
    .track { position: absolute; left: 0; right: 0; bottom: 0; height: 2px; background: rgba(255,255,255,.3); overflow: hidden; }
    .track i { position: absolute; inset: 0; transform-origin: left; transform: scaleX(0); }
    .loaded { background: rgba(255,255,255,.4); }
    .played { background: #f03; }
    .knob { position: absolute; bottom: -5px; width: 13px; height: 13px; margin-left: -6.5px; border-radius: 50%; background: #f03; display: none; }
    .shown .knob { display: block; }
    .scrubbing .track { height: 4px; }
    .scrubbing .knob { transform: scale(1.4); }
    .extras { display: none; }

    .full { --side: max(16px, env(safe-area-inset-left), var(--dp-left, 0px), var(--dp-right, 0px)); }
    .full .top { top: 10px; left: calc(var(--side) - 8px); right: calc(var(--side) - 8px); }
    .full .top > :first-child { display: none; }
    .full .heading { visibility: visible; }
    .full .middle { gap: 28px; }
    .full .row { left: var(--side); right: var(--side); bottom: 92px; }
    .full .bar { left: var(--side); right: var(--side); bottom: 70px; opacity: 0; transition: opacity .2s; }
    .full.shown .bar { opacity: 1; }
    .full .track { border-radius: 2px; height: 3px; bottom: 4px; }
    .full .knob { bottom: -1px; }
    .full .extras { position: absolute; left: var(--side); right: var(--side); bottom: 18px; display: flex; justify-content: space-between; }
    .pill { display: flex; align-items: center; height: 44px; padding: 0 6px; border-radius: 22px; background: rgba(0,0,0,.45); }
    .pill button { width: 48px; }
    .pill .more { display: flex; gap: 10px; width: auto; padding: 0 2px 0 12px; font-size: 13px; }
    .pill img { width: 54px; height: 30px; object-fit: cover; border-radius: 8px; border: 1.5px solid #fff; }

    .related { position: absolute; left: 0; right: 0; bottom: 0; padding: 12px var(--side) 22px; display: flex; gap: 12px; overflow-x: auto;
      background: linear-gradient(transparent, rgba(0,0,0,.9) 30%); overscroll-behavior: contain; scrollbar-width: none; }
    .related button { display: block; width: 176px; height: auto; font-size: 12px; line-height: 1.3; }
    .related img { display: block; width: 176px; height: 99px; object-fit: cover; border-radius: 10px; margin-bottom: 6px; background: #333; }
    .related span { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; overflow: hidden; }
    .preview { position: absolute; bottom: 52px; transform: translateX(-50%); text-align: center; pointer-events: none;
      font-weight: 600; text-shadow: 0 0 4px #000; }
    .full .preview { bottom: 136px; }
    .frame { overflow: hidden; border-radius: 8px; margin: 0 auto 4px; border: 1.5px solid #fff; background-repeat: no-repeat; }

    .ripple { position: absolute; top: 0; bottom: 0; width: 38%; display: grid; place-content: center; justify-items: center;
      gap: 4px; background: rgba(255,255,255,.16); pointer-events: none; opacity: 0; transition: opacity .25s; font-weight: 600; }
    .ripple.left { left: 0; border-radius: 0 50% 50% 0 / 0 100% 100% 0; }
    .ripple.right { right: 0; border-radius: 50% 0 0 50% / 100% 0 0 100%; }
    .ripple.show { opacity: 1; transition: none; }
    .ripple svg { width: 34px; height: 34px; }
    .toast { position: absolute; top: 14%; left: 50%; transform: translateX(-50%); padding: 7px 14px; border-radius: 16px;
      background: rgba(0,0,0,.65); font-weight: 600; pointer-events: none; white-space: nowrap; }
    .spinner { position: absolute; left: 50%; top: 50%; width: 46px; height: 46px; margin: -23px; border-radius: 50%;
      border: 3px solid rgba(255,255,255,.25); border-top-color: #fff; animation: spin .8s linear infinite; pointer-events: none; }
    @keyframes spin { to { transform: rotate(1turn); } }
    .waiting .main { visibility: hidden; }`;

  const SHEET_CSS = `
    :host { position: fixed; inset: 0; z-index: 2147483000; font: 500 16px -apple-system, system-ui, sans-serif; color: #fff; }
    * { box-sizing: border-box; }
    .back { position: absolute; inset: 0; background: rgba(0,0,0,.45); }
    .sheet { position: absolute; left: 8px; right: 8px; bottom: max(8px, calc(var(--dp-home) - 14px)); max-width: 440px; margin: 0 auto;
      max-height: 70vh; overflow-y: auto; overscroll-behavior: contain; padding: 8px; border-radius: 26px;
      background: linear-gradient(rgba(255,255,255,.12), transparent 90px), rgba(28,28,30,.78);
      -webkit-backdrop-filter: blur(30px) saturate(1.8); backdrop-filter: blur(30px) saturate(1.8);
      box-shadow: inset 0 0 0 .5px rgba(255,255,255,.35), 0 12px 40px rgba(0,0,0,.5); animation: rise .22s ease-out; }
    @keyframes rise { from { transform: translateY(40px); opacity: 0; } }
    h2 { margin: 8px 12px 6px; font-size: 13px; font-weight: 600; opacity: .7; }
    button { all: unset; box-sizing: border-box; display: flex; align-items: center; gap: 12px; width: 100%; min-height: 48px;
      padding: 8px 12px; border-radius: 16px; cursor: pointer; -webkit-tap-highlight-color: transparent; }
    button:active { background: rgba(255,255,255,.14); }
    button:focus-visible { outline: 2px solid #fff; }
    .value { margin-left: auto; opacity: .7; }
    svg { width: 22px; height: 22px; fill: #fff; margin-left: auto; }`;

  let sheet = null;
  function closeSheet() {
    sheet?.remove();
    sheet = null;
  }
  // Mỗi dòng: { label, value?, checked?, action }.
  function openSheet(title, rows) {
    closeSheet();
    const list = rows.filter(Boolean).map(({ label, value, checked, action }) => el('button', {
      type: 'button', role: 'menuitem', onclick: () => { closeSheet(); action?.(); },
    }, label, value === undefined ? '' : el('span', { class: 'value' }, value), checked ? icon('check') : ''));
    sheet = shadowHost('dp-sheet', SHEET_CSS, el('div', { class: 'back', onclick: closeSheet }),
      el('div', { class: 'sheet', role: 'menu' }, el('h2', {}, title), ...list));
    document.body.append(sheet);
  }

  function formatTime(seconds) {
    const total = Math.max(0, Math.floor(seconds || 0));
    const pad = (n) => String(n).padStart(2, '0');
    const hours = Math.floor(total / 3600);
    return `${hours ? `${hours}:` : ''}${hours ? pad(Math.floor(total / 60) % 60) : Math.floor(total / 60)}:${pad(total % 60)}`;
  }

  function setUpPlayer() {
    const player = () => document.querySelector('#movie_player');
    const call = (method, ...args) => {
      try { return player()?.[method]?.(...args); } catch { return undefined; }
    };
    const video = () => document.querySelector('#movie_player video');
    const isPhone = Math.min(screen.width, screen.height) < 500;

    let full = false;
    let manualFull = false; // iPad không cần xoay máy để xem toàn màn hình
    let shown = false;
    let mini = false;
    let hideTimer = 0;
    let scrubTo = null;
    let sleepAt = 0;
    let sleepAtEnd = false;

    // --- Dựng khung

    const previous = button('previous', 'Video trước', () => pressSite(0) || call('previousVideo'));
    const next = button('next', 'Video tiếp theo', () => playNext());
    const main = button('pause', 'Tạm dừng', () => togglePlay(), { class: 'main' });
    const skip = (seconds) => el('button', {
      type: 'button', class: 'skip', 'aria-label': seconds < 0 ? 'Tua lại 10 giây' : 'Tua tới 10 giây',
      onclick: () => { seekBy(seconds); keepShown(); },
    }, icon(seconds < 0 ? 'replay' : 'forward', '10'));
    const captions = button('captions', 'Phụ đề', () => toggleCaptions());
    const fullButton = button('full', 'Toàn màn hình', () => setFull(!full), { class: 'round' });
    const autoSwitch = el('button', { type: 'button', class: 'switch', role: 'switch', 'aria-label': 'Tự phát video tiếp theo',
      onclick: () => {
        localStorage.setItem('dp-auto-next', autoNext() ? 'off' : 'on');
        showToast(autoNext() ? 'Tự phát đang bật' : 'Tự phát đang tắt');
        show(true);
      } }, el('span'));
    const title = el('div', { class: 'title' });
    const channel = el('div', { class: 'channel' });
    const time = el('div', { class: 'time' });
    const like = button('like', 'Thích', () => pressAction(0));
    const dislike = button('dislike', 'Không thích', () => pressAction(1));
    const moreImage = el('img', { alt: '' });
    const related = el('div', { class: 'related', hidden: true });    const loaded = el('i', { class: 'loaded' });
    const played = el('i', { class: 'played' });
    const knob = el('div', { class: 'knob' });
    const bar = el('div', { class: 'bar', role: 'slider', tabIndex: 0, 'aria-label': 'Vị trí phát' },
      el('div', { class: 'track' }, loaded, played), knob);
    const frame = el('div', { class: 'frame' });
    const previewTime = el('div');
    const preview = el('div', { class: 'preview', hidden: true }, frame, previewTime);
    const ripples = {
      [-1]: el('div', { class: 'ripple left' }, icon('replay'), el('span')),
      1: el('div', { class: 'ripple right' }, icon('forward'), el('span')),
    };
    const toast = el('div', { class: 'toast', hidden: true });
    const spinner = el('div', { class: 'spinner', hidden: true });
    const touch = el('div', { class: 'touch' });

    const ui = el('div', { class: 'ui' },
      el('div', { class: 'shade' }), touch, ripples[-1], ripples[1], spinner,
      el('div', { class: 'controls' },
        el('div', { class: 'top' },
          button('down', 'Thu nhỏ', () => send('minimize')),
          el('div', { class: 'heading' }, title, channel),
          autoSwitch,
          button('pip', 'Cửa sổ nổi', () => core.togglePiP()),
          captions,
          button('settings', 'Cài đặt video', () => openSettings())),
        el('div', { class: 'middle' }, previous, skip(-10), main, skip(10), next),
        el('div', { class: 'row' }, time, fullButton),
        el('div', { class: 'extras' },
          el('div', { class: 'pill' }, like, dislike,
            button('share', 'Chia sẻ', () => send(`share:https://youtu.be/${new URLSearchParams(location.search).get('v')}`)),
            button('swap', 'Mở ở YouTube Music', () => send('swap'))),
          el('div', { class: 'pill' }, el('button', { type: 'button', class: 'more', onclick: () => openRelated() },
            'Video khác', moreImage)))),
      bar, related, preview, toast);    const host = shadowHost('dp-player', PLAYER_CSS, ui);
    // Không để trình phát gốc phản ứng với các lần chạm dành cho lớp này.
    for (const type of ['click', 'touchstart', 'touchend', 'pointerdown', 'pointerup', 'mousedown', 'mouseup']) {
      host.addEventListener(type, (e) => e.stopPropagation());
    }

    function attach() {
      const container = document.querySelector('#player-container-id');
      if (container && host.parentNode !== container) container.append(host);
    }

    // --- Hiện và ẩn nút

    function show(visible) {
      shown = visible && !mini;
      ui.classList.toggle('shown', shown);
      related.hidden = true;
      clearTimeout(hideTimer);
      if (shown) drawStatic();
      if (shown && !video()?.paused) hideTimer = setTimeout(() => show(false), 3000);
      render();
    }    const keepShown = () => { if (shown) show(true); };

    let toastTimer = 0;
    function showToast(text, lasting = false) {
      toast.textContent = text;
      toast.hidden = false;
      clearTimeout(toastTimer);
      if (!lasting) toastTimer = setTimeout(() => { toast.hidden = true; }, 1200);
    }

    // --- Vẽ trạng thái

    function progress() {
      const state = call('getProgressState');
      const media = video();
      const length = state?.duration || media?.duration || 0;
      const live = !!call('getVideoData')?.isLive;
      const start = live ? state?.seekableStart || 0 : 0;
      const end = live ? state?.seekableEnd || length : length;
      return { live, start, end, now: state?.current ?? media?.currentTime ?? 0, loaded: state?.loaded || 0, atEdge: !!state?.isAtLiveHead };
    }

    let mainIcon = 'pause';
    function render() {
      const media = video();
      if (!media) return;
      const ended = media.ended;
      const wanted = ended ? 'replay' : media.paused ? 'play' : 'pause';
      if (wanted !== mainIcon) {
        mainIcon = wanted;
        main.replaceChildren(icon(wanted));
        main.setAttribute('aria-label', { replay: 'Phát lại', play: 'Phát', pause: 'Tạm dừng' }[wanted]);
      }
      if (!shown && scrubTo === null && (full || mini)) return;

      const p = progress();
      const at = scrubTo ?? p.now;
      const span = Math.max(p.end - p.start, 0.001);
      const ratio = Math.min(1, Math.max(0, (at - p.start) / span));
      played.style.transform = `scaleX(${ratio})`;
      loaded.style.transform = `scaleX(${Math.min(1, Math.max(0, (p.loaded - p.start) / span))})`;
      knob.style.left = `${ratio * 100}%`;
      if (!shown) return;
      bar.setAttribute('aria-valuetext', formatTime(at));
      if (p.live) {
        time.replaceChildren(el('button', {
          type: 'button', class: `live${p.atEdge ? ' edge' : ''}`, onclick: () => call('seekToLiveHead'),
        }, 'TRỰC TIẾP'));
      } else {
        time.textContent = `${formatTime(at)} / ${formatTime(p.end)}`;
      }
    }

    // Những thứ chỉ cần cập nhật khi mở lớp nút, không phải mỗi nhịp phát.
    function drawStatic() {
      const data = call('getVideoData');
      title.textContent = data?.title || '';
      channel.textContent = data?.author || '';
      captions.classList.toggle('on', tracks().length > 0 && !!call('isSubtitlesOn'));
      previous.toggleAttribute('disabled', !usable(siteButtons()[0]));
      autoSwitch.setAttribute('aria-checked', String(autoNext()));
      autoSwitch.firstChild.replaceChildren(icon(autoNext() ? 'play' : 'pause'));
      const [liked, disliked] = actionButtons();
      like.classList.toggle('on', liked?.getAttribute('aria-pressed') === 'true');
      dislike.classList.toggle('on', disliked?.getAttribute('aria-pressed') === 'true');
      const first = relatedVideos()[0];
      if (first) moreImage.src = first.image;
      moreImage.closest('.pill').hidden = !first;
    }
    // --- Điều khiển

    function togglePlay() {
      const media = video();
      if (!media) return;
      if (media.ended) { seekTo(0); call('playVideo'); }
      else if (media.paused) call('playVideo');
      else media.pause();
      show(true);
    }

    function seekTo(seconds) {
      const p = progress();
      const target = Math.min(Math.max(seconds, p.start), Math.max(p.end - 0.1, p.start));
      if (player()?.seekTo) call('seekTo', target, true);
      else if (video()) video().currentTime = target;
      return target;
    }
    const seekBy = (seconds) => seekTo(progress().now + seconds);

    // Nút trước/sau của trang tự đổi cả tiêu đề, bình luận; hàm của trình phát thì không chắc.
    const usable = (node) => !!node && !node.matches('.icon-disable, [disabled], [aria-disabled=true]');
    const siteButtons = () => [...document.querySelectorAll('#player-control-container .player-middle-controls-prev-next-button')];
    function pressSite(index) {
      const target = siteButtons()[index];
      if (!usable(target)) return false;
      target.click();
      return true;
    }
    function playNext() {
      if (pressSite(1)) return;
      const first = relatedVideos()[0];
      if (first) navigate(first.href);
      else call('nextVideo');
    }

    // Thích và Không thích: bấm hộ nút của trang ở bên dưới video.
    const actionButtons = () => [...document.querySelectorAll(
      'like-button-view-model button, dislike-button-view-model button')].slice(0, 2);
    function pressAction(index) {
      actionButtons()[index]?.click();
      setTimeout(() => show(true), 300);
    }

    function relatedVideos() {
      const found = new Map();
      const playing = new URLSearchParams(location.search).get('v');
      for (const link of document.querySelectorAll('.watch-below-the-player a[href*="/watch?"]')) {
        const id = new URL(link.href).searchParams.get('v');
        const name = link.textContent.trim();
        if (!id || id === playing) continue;
        const known = found.get(id);
        if (!known) found.set(id, { href: link.href, image: `https://i.ytimg.com/vi/${id}/mqdefault.jpg`, name });
        else if (name.length > known.name.length) known.name = name;
        if (found.size >= 12) break;
      }
      return [...found.values()];
    }
    function openRelated() {
      const cards = relatedVideos().map(({ href, image, name }) => el('button', {
        type: 'button', 'aria-label': name, onclick: () => { related.hidden = true; navigate(href); },
      }, el('img', { src: image, alt: '' }), el('span', {}, name)));
      show(false);
      related.replaceChildren(...cards);
      related.hidden = !cards.length;
    }
    function setRate(rate) {
      call('setPlaybackRate', rate);
      showToast(rate === 1 ? 'Tốc độ thường' : `Tốc độ ${rate}x`);
    }

    // --- Phụ đề

    const tracks = () => call('getOption', 'captions', 'tracklist', { includeAsr: true }) || [];
    const currentTrack = () => call('getOption', 'captions', 'track') || {};
    function toggleCaptions() {
      call('loadModule', 'captions');
      const turningOn = !call('isSubtitlesOn');
      if (turningOn && !tracks().length) { showToast('Video này không có phụ đề'); return; }
      call('toggleSubtitles');
      showToast(turningOn ? 'Đã bật phụ đề' : 'Đã tắt phụ đề');
      show(true);
    }
    function openCaptions() {
      call('loadModule', 'captions');
      const on = call('isSubtitlesOn');
      const now = currentTrack();
      const choose = (track) => {
        if (!call('isSubtitlesOn')) call('toggleSubtitles');
        call('setOption', 'captions', 'track', track);
      };
      const list = tracks();
      const translatable = list.find((t) => t.is_translateable !== false);
      const vietnamese = { languageCode: 'vi', languageName: 'Tiếng Việt' };
      openSheet('Phụ đề', [
        { label: 'Tắt', checked: !on, action: () => on && call('toggleSubtitles') },
        ...list.map((track) => ({
          label: track.displayName || track.languageName,
          checked: on && now.vss_id === track.vss_id && !now.translationLanguage,
          action: () => choose(track),
        })),
        translatable && !list.some((t) => t.languageCode?.startsWith('vi')) && {
          label: 'Tự dịch sang tiếng Việt', checked: on && !!now.translationLanguage,
          action: () => choose({ ...translatable, translationLanguage: vietnamese }),
        },
      ]);
    }

    // --- Cài đặt

    function qualityName(quality) {
      const known = (call('getAvailableQualityData') || []).find((q) => q.quality === quality);
      return known?.qualityLabel || { auto: 'Tự động' }[quality] || quality;
    }
    let chosenQuality = 'auto';
    function openQuality() {
      const levels = call('getAvailableQualityLevels') || [];
      openSheet('Chất lượng', levels.map((quality) => ({
        label: qualityName(quality), checked: quality === chosenQuality,
        action: () => {
          chosenQuality = quality;
          call('setPlaybackQualityRange', quality, quality);
          showToast(`Chất lượng: ${qualityName(quality)}`);
        },
      })));
    }
    function openSpeed() {
      const now = call('getPlaybackRate');
      const rates = call('getAvailablePlaybackRates') || [0.5, 0.75, 1, 1.25, 1.5, 2];
      openSheet('Tốc độ phát', rates.map((rate) => ({
        label: rate === 1 ? 'Thường' : `${rate}x`, checked: rate === now, action: () => setRate(rate),
      })));
    }
    function openSleep() {
      const choose = (minutes, atEnd) => () => {
        sleepAt = minutes ? Date.now() + minutes * 60000 : 0;
        sleepAtEnd = !!atEnd;
        showToast(atEnd ? 'Dừng khi hết video' : minutes ? `Dừng sau ${minutes} phút` : 'Đã tắt hẹn giờ');
      };
      openSheet('Hẹn giờ tắt', [
        { label: 'Tắt', checked: !sleepAt && !sleepAtEnd, action: choose(0) },
        ...[10, 20, 30, 45, 60].map((m) => ({ label: `${m} phút`, action: choose(m) })),
        { label: 'Khi hết video này', checked: sleepAtEnd, action: choose(0, true) },
      ]);
    }
    const autoNext = () => localStorage.getItem('dp-auto-next') !== 'off';

    function openSettings() {
      const levels = call('getAvailableQualityLevels') || [];
      const rate = call('getPlaybackRate') || 1;
      const looping = !!video()?.loop;
      const left = Math.ceil((sleepAt - Date.now()) / 60000);
      openSheet('Cài đặt video', [
        levels.length > 1 && {
          label: 'Chất lượng', action: openQuality,
          value: chosenQuality === 'auto' ? `Tự động (${qualityName(call('getPlaybackQuality'))})` : qualityName(chosenQuality),
        },
        { label: 'Tốc độ phát', value: rate === 1 ? 'Thường' : `${rate}x`, action: openSpeed },
        { label: 'Phụ đề', value: !tracks().length ? 'Không có' : call('isSubtitlesOn') ? 'Bật' : 'Tắt', action: openCaptions },
        { label: 'Lặp lại video này', checked: looping, value: looping ? undefined : 'Tắt', action: () => {
          video().loop = !looping;
          showToast(looping ? 'Đã tắt lặp lại' : 'Đang lặp lại video này');
        } },
        { label: 'Tự phát video tiếp theo', checked: autoNext(), value: autoNext() ? undefined : 'Tắt', action: () => {
          localStorage.setItem('dp-auto-next', autoNext() ? 'off' : 'on');
        } },
        !full && { label: 'Mở ở YouTube Music', action: () => send('swap') },
        { label: 'Hẹn giờ tắt', value: sleepAtEnd ? 'Hết video' : sleepAt ? `Còn ${left} phút` : 'Tắt', action: openSleep },
        full && { label: 'Phóng đầy màn hình', checked: root.classList.contains('dp-fill'),
          value: root.classList.contains('dp-fill') ? undefined : 'Tắt',
          action: () => setFill(!root.classList.contains('dp-fill')) },
      ]);
    }

    // --- Toàn màn hình

    function setFull(value) {
      if (isPhone) send(value ? 'rotate:landscape' : 'rotate:portrait');
      else { manualFull = value; updateFull(); }
    }
    function setFill(value) {
      root.classList.toggle('dp-fill', value);
      showToast(value ? 'Phóng đầy màn hình' : 'Hiện toàn bộ hình');
    }
    function updateFull() {
      const now = !mini && (manualFull || (innerWidth > innerHeight && innerHeight < 500));
      if (now === full) return;
      full = now;
      root.classList.toggle('dp-full', full);
      ui.classList.toggle('full', full);
      fullButton.replaceChildren(icon(full ? 'exitFull' : 'full'));
      fullButton.setAttribute('aria-label', full ? 'Thoát toàn màn hình' : 'Toàn màn hình');
      if (!full) root.classList.remove('dp-fill');
      closeSheet();
      // Trình phát tính lại chỗ đặt phụ đề theo kích thước mới.
      setTimeout(() => window.dispatchEvent(new Event('resize')), 60);
    }
    window.addEventListener('resize', updateFull);

    // --- Thanh tua

    function drawPreview(seconds, ratio) {
      const level = 1;
      const index = call('getStoryboardFrameIndex', seconds, level);
      const image = index >= 0 ? call('getStoryboardFrame', index, level) : null;
      const width = image?.url ? image.width : 0;
      frame.hidden = !width;
      if (width) {
        const scale = (full ? 180 : 130) / image.width;
        Object.assign(frame.style, {
          width: `${image.width * scale}px`, height: `${image.height * scale}px`,
          backgroundImage: `url("${image.url}")`,
          backgroundPosition: `${-image.left * scale}px ${-image.top * scale}px`,
          backgroundSize: `${image.columns * image.width * scale}px ${image.rows * image.height * scale}px`,
        });
      }
      previewTime.textContent = formatTime(seconds);
      const box = ui.getBoundingClientRect();
      const track = bar.getBoundingClientRect();
      const half = width ? (full ? 92 : 67) : 30;
      const x = track.left - box.left + ratio * track.width;
      preview.style.left = `${Math.min(Math.max(x, half + 8), box.width - half - 8)}px`;
      preview.hidden = false;
    }

    function scrub(e) {
      const track = bar.getBoundingClientRect();
      const ratio = Math.min(1, Math.max(0, (e.clientX - track.left) / track.width));
      const p = progress();
      scrubTo = p.start + ratio * (p.end - p.start);
      drawPreview(scrubTo, ratio);
      render();
    }
    function endScrub(commit) {
      if (scrubTo === null) return;
      if (commit) seekTo(scrubTo);
      scrubTo = null;
      preview.hidden = true;
      ui.classList.remove('scrubbing');
      send('scrub:off');
      show(true);
    }
    bar.addEventListener('pointerdown', (e) => {
      bar.setPointerCapture(e.pointerId);
      clearTimeout(hideTimer);
      ui.classList.add('scrubbing');
      send('scrub:on');
      scrub(e);
    });
    bar.addEventListener('pointermove', (e) => { if (scrubTo !== null) scrub(e); });
    bar.addEventListener('pointerup', () => endScrub(true));
    bar.addEventListener('pointercancel', () => endScrub(false));
    bar.addEventListener('keydown', (e) => {
      const step = { ArrowLeft: -10, ArrowRight: 10 }[e.key];
      if (step) { e.preventDefault(); seekBy(step); keepShown(); }
    });

    // --- Cử chỉ trên hình: chạm, chạm đúp, giữ, vuốt dọc, chụm hai ngón

    const pointers = new Map();
    let gesture = null;
    let lastTap = { side: 0, at: 0 };
    let tapTimer = 0;
    let burst = { side: 0, total: 0, timer: 0 };

    function skipBurst(side) {
      if (burst.side !== side) burst = { side, total: 0, timer: 0 };
      burst.total += 10;
      seekBy(side * 10);
      const ripple = ripples[side];
      ripple.lastChild.textContent = `${burst.total} giây`;
      ripple.classList.add('show');
      clearTimeout(burst.timer);
      burst.timer = setTimeout(() => {
        ripple.classList.remove('show');
        burst = { side: 0, total: 0, timer: 0 };
      }, 650);
    }

    function tapped(x) {
      const box = touch.getBoundingClientRect();
      const ratio = (x - box.left) / box.width;
      const side = ratio < 0.35 ? -1 : ratio > 0.65 ? 1 : 0;
      const now = performance.now();
      const doubled = side && lastTap.side === side && now - lastTap.at < 320;
      lastTap = { side, at: now };
      clearTimeout(tapTimer);
      if (doubled || (side && burst.side === side)) { skipBurst(side); return; }
      tapTimer = setTimeout(() => show(related.hidden && !shown), side ? 260 : 0);
    }

    const distance = () => {
      const [a, b] = [...pointers.values()];
      return Math.hypot(a.x - b.x, a.y - b.y);
    };

    function endGesture() {
      clearTimeout(gesture?.holdTimer);
      if (gesture?.holding) {
        call('setPlaybackRate', gesture.rate);
        toast.hidden = true;
      }
      gesture = null;
    }

    touch.addEventListener('pointerdown', (e) => {
      touch.setPointerCapture(e.pointerId);
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (pointers.size === 2) {
        endGesture();
        gesture = { pinch: distance() };
      } else if (pointers.size === 1) {
        gesture = { x: e.clientX, y: e.clientY, moved: false };
        gesture.holdTimer = setTimeout(() => {
          if (!gesture || gesture.moved || video()?.paused) return;
          gesture.holding = true;
          gesture.rate = call('getPlaybackRate') || 1;
          call('setPlaybackRate', 2);
          showToast('Đang phát 2x', true);
        }, 450);
      }
    });
    touch.addEventListener('pointermove', (e) => {
      if (!pointers.has(e.pointerId)) return;
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (gesture?.pinch && pointers.size === 2 && full) {
        const ratio = distance() / gesture.pinch;
        if (ratio > 1.2 || ratio < 0.83) {
          if ((ratio > 1) !== root.classList.contains('dp-fill')) setFill(ratio > 1);
          gesture.pinch = distance();
        }
      } else if (gesture && !gesture.holding && Math.hypot(e.clientX - gesture.x, e.clientY - gesture.y) > 10) {
        gesture.moved = true;
        clearTimeout(gesture.holdTimer);
      }
    });
    function lift(e, cancelled) {
      if (!pointers.delete(e.pointerId) || !gesture) return;
      const { pinch, moved, holding, y } = gesture;
      endGesture();
      if (cancelled || pinch || holding) return;
      const dy = e.clientY - y;
      if (!moved) tapped(e.clientX);
      else if (full && dy > 60) setFull(false);
      else if (!full && dy < -50) setFull(true);
    }
    touch.addEventListener('pointerup', (e) => lift(e, false));
    touch.addEventListener('pointercancel', (e) => lift(e, true));

    // --- Theo dõi video

    const isMain = (e) => e.target === video();
    const listen = (types, fn) => types.forEach((type) => document.addEventListener(type, (e) => { if (isMain(e)) fn(e); }, true));
    const setWaiting = (waiting) => {
      spinner.hidden = !waiting;
      ui.classList.toggle('waiting', waiting);
    };
    listen(['play', 'playing', 'pause', 'ended'], (e) => {
      attach();
      send(`state:${e.target.paused ? 'paused' : 'playing'}`);
      if (e.type === 'playing') setWaiting(false);
      if (shown || e.type === 'ended') show(true);
      render();
    });
    listen(['waiting', 'seeking'], () => setWaiting(true));
    listen(['canplay', 'seeked'], () => setWaiting(false));
    listen(['timeupdate', 'progress', 'durationchange'], () => {
      if (sleepAt && Date.now() >= sleepAt) {
        sleepAt = 0;
        video().pause();
        showToast('Hẹn giờ: đã dừng', false);
      }
      render();
    });
    listen(['ended'], () => {
      if (sleepAtEnd) { sleepAtEnd = false; return; }
      const finished = location.href;
      if (!video().loop && autoNext()) setTimeout(() => {
        if (location.href === finished && video()?.ended) playNext();
      }, 1500);
    });

    // YouTube tự tắt tiếng khi ngờ rằng trình duyệt không cho tự phát, mà nút bật tiếng của trang
    // lại nằm dưới lớp nút này. Lớp này không có nút tắt tiếng nên video chính luôn phải có tiếng.
    let unmutes = 0;
    listen(['loadstart', 'emptied'], () => { unmutes = 0; });
    listen(['playing', 'volumechange', 'timeupdate'], ({ target: media }) => {
      if (!media.muted || media.paused || unmutes >= 5 || player().matches('.ad-showing, .ad-interrupting')) return;
      unmutes++;
      call('unMute');
      media.muted = false;
      if (media.paused) call('playVideo');
    });

    // Kênh, hashtag, danh sách phát... mở ở trang YouTube chính, video thu nhỏ lại. Nếu để trang tự mở thì
    // chúng hiện ngay trong khung video, che mất thanh nút của app.
    const browseMessage = (url) =>
      (url.origin === location.origin && !['/watch', '/redirect'].includes(url.pathname) ? `browse:${url.href}` : null);
    window.addEventListener('click', (e) => {
      const link = clickedLink(e);
      const message = link && browseMessage(new URL(link.href, location.href));
      if (message) takeOver(e, message);
    }, true);
    interceptNavigation(browseMessage);

    api.open = (href) => {
      const same = new URL(href).searchParams.get('v') === new URLSearchParams(location.search).get('v');
      if (same) call('playVideo');
      else navigate(href);
    };
    api.setMini = (value) => {
      mini = value;
      closeSheet();
      show(false);
      updateFull();
    };
    api.togglePlay = () => {
      const media = video();
      if (media?.paused) call('playVideo');
      else media?.pause();
    };
    api.stop = () => video()?.pause();

    onReady(() => {
      attach();
      updateFull();
      new MutationObserver(attach).observe(document.body, { childList: true });
    });
  }

  // ------------------------------------------------------------ YouTube Music

  const TOOLS_CSS = `
    :host { position: fixed; top: calc(var(--dp-top) + 8px); right: 60px; z-index: 20; display: flex; }
    button { all: unset; display: grid; place-items: center; width: 44px; height: 44px; cursor: pointer;
      -webkit-tap-highlight-color: transparent; }
    button:active { transform: scale(.88); }
    svg { width: 22px; height: 22px; fill: #fff; }`;

  function setUpMusic() {
    const hasPicture = core.audioMode === 'off';
    root.classList.toggle('dp-still', !hasPicture);
    const tools = shadowHost('dp-music-tools', TOOLS_CSS,
      hasPicture ? button('pip', 'Cửa sổ nổi', () => core.togglePiP()) : '',
      button('swap', 'Mở ở YouTube', () => send('swap')));

    // Trang bài đang phát mở ra thì app cất thanh kính đi, nhường chỗ cho các nút ở đáy trang.
    let wasOpen = null;
    const report = () => {
      const open = !!document.querySelector('ytmusic-app-layout')?.hasAttribute('player-page-open');
      if (open === wasOpen) return;
      wasOpen = open;
      send(`page:${open ? 'open' : 'closed'}`);
      if (open) document.body.append(tools);
      else tools.remove();
    };
    onReady(() => {
      report();
      new MutationObserver(report).observe(document.body, {
        subtree: true, attributes: true, attributeFilter: ['player-page-open'],
      });
    });
    setUpSwipeDown(tools);
    setUpTrackReports();
  }

  // Bấm hộ một nút. Sau mỗi lần chạm, YouTube Music bỏ qua các cú bấm trong 2,5 giây (chống bấm nhầm),
  // trừ khi cú bấm tự nhận là không đến từ màn hình cảm ứng.
  function press(node) {
    if (!node) return;
    const click = new MouseEvent('click', { bubbles: true, cancelable: true, composed: true, view: window });
    Object.defineProperty(click, 'sourceCapabilities', { value: { firesTouchEvents: false } });
    node.dispatchEvent(click);
  }

  // Vuốt xuống ở trang bài đang phát để thu nhỏ. Trang web chỉ có nút mũi tên, nên cho trang
  // đi theo ngón tay rồi bấm hộ nút đó.
  function setUpSwipeDown(tools) {
    const NOT_HERE = '#side-panel, .progress-bar-container, tp-yt-paper-slider, .ytp-progress-bar-container, ytmusic-menu-popup-renderer';
    const page = () => document.querySelector('ytmusic-app-layout > ytmusic-player-page');
    const isOpen = () => {
      const node = page();
      return !!node?.hasAttribute('player-page-open') && node.getAttribute('player-page-ui-state') !== 'TABS_VIEW';
    };
    let drag = null;

    function place(y, transition = 'none') {
      page().parentElement.classList.add('dp-dragging');
      for (const node of [page(), tools]) {
        node?.style.setProperty('transition', transition, 'important');
        node?.style.setProperty('transform', `translateY(${y}px)`, 'important');
      }
    }
    function release() {
      page()?.parentElement.classList.remove('dp-dragging');
      for (const node of [page(), tools]) {
        node?.style.removeProperty('transition');
        node?.style.removeProperty('transform');
      }
    }

    async function minimize() {
      const node = page();
      place(innerHeight, 'transform .24s cubic-bezier(.3, 0, .6, 1)');
      // Bấm nút sau khi trang đã bắt đầu trượt: việc nặng của trang web không làm khựng chuyển động nữa.
      await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
      press(node.querySelector('#collapse-button button'));
      // Trang có hoạt cảnh thu nhỏ riêng, chờ nó xong rồi mới trả trang về chỗ cũ.
      const start = performance.now();
      const isDone = () => performance.now() - start > 260 && node.style.visibility === 'hidden';
      while (performance.now() - start < 1500 && !isDone()) await new Promise((done) => setTimeout(done, 30));
      if (!drag) release();
    }

    window.addEventListener('touchstart', (e) => {
      const inPage = e.composedPath().includes(page());
      const blocked = e.composedPath().some((node) => node.matches?.(NOT_HERE));
      const [touch] = e.touches;
      drag = e.touches.length === 1 && inPage && !blocked && isOpen()
        ? { x: touch.clientX, y: touch.clientY, moved: 0, speed: 0, lastY: touch.clientY, lastTime: e.timeStamp }
        : null;
    }, { capture: true, passive: true });

    window.addEventListener('touchmove', (e) => {
      if (!drag) return;
      const [touch] = e.touches;
      const dx = touch.clientX - drag.x, dy = touch.clientY - drag.y;
      if (!drag.moved && (dy < -6 || (Math.abs(dx) > 8 && Math.abs(dx) > dy))) { drag = null; return; }
      if (dy <= 0 && !drag.moved) return;
      e.preventDefault(); // giữ cử chỉ này cho mình, không để iOS cuộn hoặc "kéo để tải lại"
      if (dy < 8 && !drag.moved) return;
      drag.moved = Math.max(dy - 8, 1);
      const elapsed = e.timeStamp - drag.lastTime;
      if (elapsed > 0) drag.speed = (touch.clientY - drag.lastY) / elapsed;
      drag.lastY = touch.clientY;
      drag.lastTime = e.timeStamp;
      place(drag.moved);
    }, { capture: true, passive: false });

    const end = (e) => {
      if (!drag?.moved) { drag = null; return; }
      e.preventDefault(); // không tính là một lần chạm vào nút bên dưới
      const { moved } = drag;
      const speed = e.timeStamp - drag.lastTime > 80 ? 0 : drag.speed; // ngón tay đã dừng trước khi nhấc
      drag = null;
      if (e.type === 'touchend' && (speed > 0.5 || (moved > innerHeight * 0.22 && speed > -0.2))) {
        minimize();
      } else {
        place(0, 'transform .22s ease-out');
        setTimeout(() => { if (!drag) release(); }, 240);
      }
    };
    for (const type of ['touchend', 'touchcancel']) {
      window.addEventListener(type, end, { capture: true, passive: false });
    }
  }

  // Tên bài, ảnh bìa và trạng thái phát, để widget ngoài màn hình chính hiện lại.
  function setUpTrackReports() {
    const player = () => document.querySelector('#movie_player');
    const pressBar = (name) => press(document.querySelector(`ytmusic-player-bar .${name}-button button`));
    let reported = '';
    let list = '';

    const cover = () => {
      const images = player()?.getPlayerResponse?.()?.videoDetails?.thumbnail?.thumbnails || [];
      return images[images.length - 1]?.url || '';
    };
    for (const type of ['loadstart', 'loadedmetadata', 'playing']) {
      document.addEventListener(type, () => root.style.setProperty('--dp-cover', `url("${cover()}")`), true);
    }

    function report(always) {
      const node = player();
      const video = node?.querySelector('video, audio');
      const data = node?.getVideoData?.();
      if (!video || !data?.video_id || !data.title || node.matches('.ad-showing, .ad-interrupting')) return;
      const url = new URL(location.href);
      if (url.pathname === '/watch') list = url.searchParams.get('list') || '';
      const track = {
        id: data.video_id,
        list,
        title: data.title,
        artist: (data.author || '').replace(/ - (Topic|Chủ đề)$/, ''),
        image: cover(),
        isPlaying: !video.paused && !video.ended,
      };
      const key = JSON.stringify(track);
      if (key === reported && !always) return;
      reported = key;
      const seconds = (value) => (Number.isFinite(value) ? Math.round(value) : 0);
      send(`track:${JSON.stringify({ ...track, position: seconds(video.currentTime), duration: seconds(video.duration) })}`);
    }

    send('track:null'); // trang vừa nạp lại: chưa có bài nào sẵn sàng phát
    for (const type of ['playing', 'pause', 'ended', 'seeked', 'durationchange']) {
      document.addEventListener(type, (e) => {
        if (e.target instanceof HTMLMediaElement) report(type === 'seeked' || type === 'durationchange');
      }, true);
    }

    api.play = () => player()?.playVideo?.();
    api.pause = () => player()?.pauseVideo?.();
    api.next = () => pressBar('next');
    api.previous = () => pressBar('previous');
  }

  ({ browse: setUpBrowse, player: setUpPlayer, music: setUpMusic })[config.role]();
})();
