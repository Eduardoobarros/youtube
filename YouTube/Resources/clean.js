/* YouTube Clean - injetado em document start, main frame. */
(function () {
  "use strict";
  if (!/(^|\.)youtube\.com$/.test(location.hostname)) return;
  if (window.__ytClean) return;

  var HOME_TARGET = "/feed/subscriptions";
  var IDLE_MS = 2500;

  /* ------------------------------------------------------------------ */
  /* Redirecionamentos imediatos (antes de qualquer render)              */
  /* ------------------------------------------------------------------ */
  function shortsId(path) {
    var m = /^\/shorts\/([A-Za-z0-9_-]{6,})/.exec(path || "");
    return m ? m[1] : null;
  }
  function shortsToWatch(url) {
    try {
      var u = new URL(url, location.href);
      var id = shortsId(u.pathname);
      if (!id) return null;
      return "/watch?v=" + id;
    } catch (e) {
      return null;
    }
  }
  (function earlyRedirect() {
    var id = shortsId(location.pathname);
    if (id) {
      location.replace("/watch?v=" + id);
      return;
    }
    if (location.pathname === "/") {
      location.replace(HOME_TARGET);
    }
  })();

  /* ------------------------------------------------------------------ */
  /* Navegação SPA                                                       */
  /* ------------------------------------------------------------------ */
  var BROWSE_IDS = {
    "/feed/subscriptions": "FEsubscriptions",
    "/feed/history": "FEhistory",
    "/feed/library": "FElibrary",
    "/feed/you": "FEyou",
    "/feed/playlists": "FEplaylist_aggregation",
    "/feed/trending": "FEtrending",
    "/feed/channels": "FEchannels",
  };

  function buildEndpoint(url) {
    var u = new URL(url, location.origin);
    var rel = u.pathname + u.search + u.hash;
    var meta = { url: rel };
    var ep = { commandMetadata: { webCommandMetadata: meta } };
    var p = u.pathname;
    if (p === "/watch" && u.searchParams.get("v")) {
      meta.webPageType = "WEB_PAGE_TYPE_WATCH";
      meta.rootVe = 3832;
      ep.watchEndpoint = { videoId: u.searchParams.get("v") };
      var list = u.searchParams.get("list");
      if (list) ep.watchEndpoint.playlistId = list;
      var t = parseInt(u.searchParams.get("t") || "", 10);
      if (t > 0) ep.watchEndpoint.startTimeSeconds = t;
    } else if (p === "/results") {
      meta.webPageType = "WEB_PAGE_TYPE_SEARCH";
      meta.rootVe = 4724;
      ep.searchEndpoint = { query: u.searchParams.get("search_query") || "" };
    } else if (BROWSE_IDS[p]) {
      meta.webPageType = "WEB_PAGE_TYPE_BROWSE";
      ep.browseEndpoint = { browseId: BROWSE_IDS[p] };
    } else if (p === "/playlist" && u.searchParams.get("list")) {
      meta.webPageType = "WEB_PAGE_TYPE_PLAYLIST";
      meta.rootVe = 5754;
      ep.browseEndpoint = { browseId: "VL" + u.searchParams.get("list") };
    } else if (/^\/channel\/(UC[\w-]+)/.test(p)) {
      var parts = p.split("/");
      meta.webPageType = "WEB_PAGE_TYPE_CHANNEL";
      meta.rootVe = 3611;
      ep.browseEndpoint = { browseId: parts[2] };
    } else {
      return null; // desconhecido (ex. /@handle): deixa o YouTube resolver via <a>
    }
    return ep;
  }

  function sameUrl(a, b) {
    try {
      var x = new URL(a, location.href), y = new URL(b, location.href);
      return x.pathname + x.search === y.pathname + y.search;
    } catch (e) {
      return false;
    }
  }

  function navigate(url) {
    if (!url) return;
    var w = shortsToWatch(url);
    if (w) url = w;
    var abs;
    try {
      abs = new URL(url, location.origin);
    } catch (e) {
      return;
    }
    if (!/(^|\.)youtube\.com$/.test(abs.hostname)) {
      location.href = abs.href;
      return;
    }
    if (abs.pathname === "/") abs = new URL(HOME_TARGET, location.origin);
    var rel = abs.pathname + abs.search + abs.hash;
    var app = document.querySelector("ytd-app");
    if (!app) {
      location.href = rel;
      return;
    }
    var fallbackTimer = null;
    function armFallback() {
      // Se nada mudou em 3s, carrega a URL de verdade.
      clearTimeout(fallbackTimer);
      fallbackTimer = setTimeout(function () {
        if (!sameUrl(location.href, rel)) location.href = rel;
      }, 3000);
    }
    function dispatch(ep) {
      app.dispatchEvent(
        new CustomEvent("yt-navigate", {
          bubbles: true,
          composed: true,
          detail: { endpoint: ep },
        })
      );
      armFallback();
    }
    var ep = null;
    try { ep = buildEndpoint(rel); } catch (e) {}
    if (ep) {
      try { dispatch(ep); } catch (e) { location.href = rel; }
      return;
    }
    // URL desconhecida (ex. /@handle, /@handle/videos): pede ao próprio
    // YouTube o endpoint correspondente e navega por SPA.
    resolveEndpoint(rel)
      .then(function (resolved) {
        if (!resolved) throw new Error("no endpoint");
        dispatch(resolved);
      })
      .catch(function () {
        location.href = rel;
      });
  }

  function resolveEndpoint(rel) {
    var cfg = window.ytcfg;
    var ctx = cfg && typeof cfg.get === "function" ? cfg.get("INNERTUBE_CONTEXT") : null;
    if (!ctx || !window.fetch) return Promise.resolve(null);
    return fetch("/youtubei/v1/navigation/resolve_url?prettyPrint=false", {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ context: ctx, url: location.origin + rel }),
    })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (j) {
        var ep = j && j.endpoint;
        if (!ep || !ep.commandMetadata || !ep.commandMetadata.webCommandMetadata) return null;
        if (ep.urlEndpoint) return null; // externo / não-SPA
        // resolve_url devolve a própria URL da API; restaura a URL real
        ep.commandMetadata.webCommandMetadata.url = rel;
        return ep;
      });
  }

  // Cliques em links /shorts/ → /watch (captura antes do YouTube)
  document.addEventListener(
    "click",
    function (ev) {
      var a = ev.target && ev.target.closest && ev.target.closest('a[href*="/shorts/"]');
      if (!a) return;
      var w = shortsToWatch(a.getAttribute("href"));
      if (!w) return;
      ev.preventDefault();
      ev.stopImmediatePropagation();
      navigate(w);
    },
    true
  );

  // Navegação interna para /shorts/ (ex. via yt-navigate-start)
  window.addEventListener(
    "yt-navigate-start",
    function (ev) {
      try {
        var url =
          (ev.detail && ev.detail.url) ||
          (ev.detail &&
            ev.detail.endpoint &&
            ev.detail.endpoint.commandMetadata &&
            ev.detail.endpoint.commandMetadata.webCommandMetadata.url);
        if (!url) return;
        var w = shortsToWatch(url);
        if (w) setTimeout(function () { navigate(w); }, 0);
      } catch (e) {}
    },
    true
  );

  // pushState/replaceState para /shorts/
  ["pushState", "replaceState"].forEach(function (fn) {
    var orig = history[fn];
    if (typeof orig !== "function") return;
    history[fn] = function (state, title, url) {
      var r = orig.apply(this, arguments);
      if (url != null) {
        var w = shortsToWatch(String(url));
        if (w) setTimeout(function () { navigate(w); }, 0);
      }
      return r;
    };
  });

  /* ------------------------------------------------------------------ */
  /* Player helpers                                                      */
  /* ------------------------------------------------------------------ */
  function mainVideo() {
    return (
      document.querySelector("#movie_player video.html5-main-video") ||
      document.querySelector("#movie_player video") ||
      document.querySelector("video")
    );
  }

  function pip() {
    var v = mainVideo();
    if (!v) return;
    try {
      if (document.pictureInPictureElement) {
        document.exitPictureInPicture();
        return;
      }
      if (typeof v.webkitSetPresentationMode === "function" &&
          v.webkitPresentationMode === "picture-in-picture") {
        v.webkitSetPresentationMode("inline");
        return;
      }
      if (typeof v.requestPictureInPicture === "function") {
        v.requestPictureInPicture().catch(function () {
          if (typeof v.webkitSetPresentationMode === "function")
            v.webkitSetPresentationMode("picture-in-picture");
        });
      } else if (typeof v.webkitSetPresentationMode === "function") {
        v.webkitSetPresentationMode("picture-in-picture");
      }
    } catch (e) {
      try { v.webkitSetPresentationMode("picture-in-picture"); } catch (e2) {}
    }
  }

  function isFullscreen() {
    return !!(document.fullscreenElement || document.webkitFullscreenElement);
  }

  function toggleFullscreen() {
    var btn = document.querySelector("#movie_player .ytp-fullscreen-button");
    if (btn) {
      btn.click();
      return;
    }
    if (isFullscreen()) {
      (document.exitFullscreen || document.webkitExitFullscreen).call(document);
      return;
    }
    var el = document.querySelector("#movie_player") || mainVideo();
    if (!el) return;
    if (el.requestFullscreen) el.requestFullscreen();
    else if (el.webkitRequestFullscreen) el.webkitRequestFullscreen();
  }

  function goBack() {
    if (isFullscreen()) {
      try { (document.exitFullscreen || document.webkitExitFullscreen).call(document); } catch (e) {}
    }
    if (history.length > 1) {
      var before = location.href;
      var moved = false;
      var onPop = function () { moved = true; };
      window.addEventListener("popstate", onPop, { once: true });
      history.back();
      setTimeout(function () {
        window.removeEventListener("popstate", onPop);
        if (!moved && location.href === before) navigate(HOME_TARGET);
      }, 1000);
    } else {
      navigate(HOME_TARGET);
    }
  }

  function focusPlayer() {
    var p = document.querySelector("#movie_player");
    if (!p) return;
    var ae = document.activeElement;
    if (ae && (ae.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(ae.tagName))) return;
    try { p.focus({ preventScroll: true }); } catch (e) {}
  }

  /* ------------------------------------------------------------------ */
  /* Overlay do modo cinema                                              */
  /* ------------------------------------------------------------------ */
  var overlay, titleEl, idleTimer;

  function ensureOverlay() {
    if (overlay && overlay.isConnected) return;
    if (!document.body) return;
    overlay = document.createElement("div");
    overlay.id = "ytc-overlay";
    var btn = document.createElement("button");
    btn.id = "ytc-close";
    btn.type = "button";
    btn.setAttribute("aria-label", "Voltar");
    btn.textContent = "×";
    btn.addEventListener("click", function (e) {
      e.preventDefault();
      e.stopPropagation();
      goBack();
    });
    titleEl = document.createElement("div");
    titleEl.id = "ytc-title";
    overlay.appendChild(btn);
    overlay.appendChild(titleEl);
    document.body.appendChild(overlay);
  }

  function videoTitle() {
    var el =
      document.querySelector("ytd-watch-metadata h1 yt-formatted-string") ||
      document.querySelector("#title h1 yt-formatted-string") ||
      document.querySelector("#movie_player .ytp-title-link");
    var t = el && el.textContent && el.textContent.trim();
    if (!t) t = document.title.replace(/\s*-\s*YouTube\s*$/, "").replace(/^\(\d+\)\s*/, "");
    return t || "";
  }

  function updateTitle() {
    if (!titleEl) return;
    var t = videoTitle();
    if (titleEl.textContent !== t) titleEl.textContent = t;
  }

  function wake() {
    var h = document.documentElement;
    if (h.classList.contains("ytc-idle")) h.classList.remove("ytc-idle");
    clearTimeout(idleTimer);
    idleTimer = setTimeout(function () {
      if (isWatch()) h.classList.add("ytc-idle");
    }, IDLE_MS);
  }
  document.addEventListener("mousemove", wake, true);
  document.addEventListener("mousedown", wake, true);

  /* ------------------------------------------------------------------ */
  /* Teclado                                                             */
  /* ------------------------------------------------------------------ */
  document.addEventListener(
    "keydown",
    function (e) {
      if (!isWatch()) return;
      var t = e.target;
      if (t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName))) return;
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      // Esc é tratado pelo app nativo (Swift) — não duplicar aqui.
      if ((e.key === "p" || e.key === "P") && !e.shiftKey) {
        e.preventDefault();
        e.stopPropagation();
        pip();
        return;
      }
      // Espaço fora do player: garante pausa em vez de rolar.
      if (e.key === " " || e.code === "Space") {
        var p = document.querySelector("#movie_player");
        if (p && !p.contains(t)) {
          focusPlayer();
        }
      }
    },
    true
  );

  /* ------------------------------------------------------------------ */
  /* Autoplay off                                                        */
  /* ------------------------------------------------------------------ */
  var autoplayHandledFor = null;
  var autoplayLastClick = 0;
  function currentVideoId() {
    try { return new URL(location.href).searchParams.get("v"); } catch (e) { return null; }
  }
  function disableAutoplay() {
    if (!isWatch()) return;
    var vid = currentVideoId();
    if (!vid || autoplayHandledFor === vid) return;
    var player = document.querySelector("#movie_player");
    if (!player || player.classList.contains("ad-showing")) return;
    var btn = player.querySelector(".ytp-autonav-toggle-button");
    if (!btn) return;
    var state = btn.getAttribute("aria-checked");
    if (state === "false") {
      // confirmado desligado: não mexe mais neste vídeo (usuário pode religar)
      autoplayHandledFor = vid;
      return;
    }
    if (state === "true" && Date.now() - autoplayLastClick > 1500) {
      autoplayLastClick = Date.now();
      btn.click();
      setTimeout(disableAutoplay, 1600);
    }
  }

  /* ------------------------------------------------------------------ */
  /* Limpeza que o CSS não resolve                                       */
  /* ------------------------------------------------------------------ */
  function textOf(el) {
    return ((el && (el.getAttribute("tab-title") || el.getAttribute("title") || el.textContent)) || "").trim();
  }
  function hide(el) {
    if (el && !el.classList.contains("ytc-hide")) el.classList.add("ytc-hide");
  }
  function cleanDom() {
    // Abas de canal "Shorts"
    document.querySelectorAll("yt-tab-shape, tp-yt-paper-tab").forEach(function (t) {
      if (textOf(t) === "Shorts") hide(t);
    });
    // Chips "Shorts"
    document
      .querySelectorAll("yt-chip-cloud-chip-renderer, chip-view-model, chip-shape")
      .forEach(function (c) {
        if (textOf(c) === "Shorts") hide(c.closest("yt-chip-cloud-chip-renderer, chip-view-model") || c);
      });
    // Prateleiras com título "Shorts"
    document
      .querySelectorAll(
        "ytd-rich-section-renderer, ytd-shelf-renderer, grid-shelf-view-model, ytd-reel-shelf-renderer"
      )
      .forEach(function (s) {
        if (s.classList.contains("ytc-hide")) return;
        var h = s.querySelector(
          "#title, h2, .yt-shelf-header-layout__title, yt-section-header-view-model span"
        );
        if (h && h.textContent.trim() === "Shorts") hide(s);
      });
    // Prateleiras cujos itens são todos Shorts (ex. "Principais notícias" na busca)
    document
      .querySelectorAll("ytd-shelf-renderer, ytd-horizontal-card-list-renderer, yt-horizontal-list-renderer")
      .forEach(function (s) {
        if (s.classList.contains("ytc-hide")) return;
        var items = s.querySelectorAll(
          "ytd-grid-video-renderer, ytd-video-renderer, ytd-compact-video-renderer, yt-lockup-view-model, ytm-shorts-lockup-view-model, ytm-shorts-lockup-view-model-v2"
        );
        if (!items.length) return;
        for (var i = 0; i < items.length; i++) {
          if (!items[i].querySelector('a[href^="/shorts/"]')) return;
        }
        hide(s);
      });
    // Entrada do guia
    document
      .querySelectorAll("ytd-guide-entry-renderer, ytd-mini-guide-entry-renderer")
      .forEach(function (g) {
        if (textOf(g.querySelector("a, .title")) === "Shorts") hide(g);
      });
    disableAutoplay();
    if (isWatch()) {
      ensureOverlay();
      updateTitle();
    }
  }

  var scheduled = false;
  function schedule() {
    if (scheduled) return;
    scheduled = true;
    setTimeout(function () {
      requestAnimationFrame(function () {
        scheduled = false;
        cleanDom();
      });
    }, 150);
  }

  /* ------------------------------------------------------------------ */
  /* Rotas                                                               */
  /* ------------------------------------------------------------------ */
  function isWatch() {
    return location.pathname === "/watch";
  }

  var lastRouteSent = null;

  // Foto da conta. O masthead fica escondido, então a <img> do avatar nunca
  // carrega; a URL vem dos dados da barra do YouTube (ytInitialData ou os dados
  // do componente), com a <img> só como último recurso.
  var lastAvatar = null;
  function findAvatar(obj, depth) {
    if (!obj || typeof obj !== "object" || depth > 8) return null;
    if (obj.avatar && obj.avatar.thumbnails && obj.avatar.thumbnails.length) {
      var t = obj.avatar.thumbnails;
      return t[t.length - 1].url;
    }
    for (var k in obj) {
      if (!Object.prototype.hasOwnProperty.call(obj, k)) continue;
      var found = findAvatar(obj[k], depth + 1);
      if (found) return found;
    }
    return null;
  }
  function avatarURL() {
    var url = null;
    try {
      var topbar = window.ytInitialData && window.ytInitialData.topbar;
      url = findAvatar(topbar, 0);
    } catch (e) {}
    if (!url) {
      var els = document.querySelectorAll("ytd-topbar-menu-button-renderer, ytd-masthead");
      for (var i = 0; i < els.length && !url; i++) {
        try {
          url = findAvatar(els[i].data || (els[i].__data && els[i].__data.data), 0);
        } catch (e) {}
      }
    }
    if (!url) {
      var img = document.querySelector("#avatar-btn img");
      url = img && (img.currentSrc || img.src);
    }
    if (!url) return null;
    if (url.indexOf("//") === 0) url = "https:" + url;
    return url.indexOf("https://") === 0 ? url.replace(/=s\d+(-[a-z0-9-]+)?$/, "=s96-c-k-c0x00ffffff-no-rj") : null;
  }
  function sendAvatar() {
    var src = avatarURL();
    if (!src || src === lastAvatar) return;
    lastAvatar = src;
    try {
      window.webkit.messageHandlers.ytc.postMessage({ type: "avatar", url: src });
    } catch (e) {}
  }

  function onRoute() {
    // Redireciona rotas proibidas que chegaram por SPA
    var id = shortsId(location.pathname);
    if (id) {
      navigate("/watch?v=" + id);
      return;
    }
    if (location.pathname === "/") {
      navigate(HOME_TARGET);
      return;
    }

    var watch = isWatch();
    var html = document.documentElement;
    html.classList.toggle("ytc-watch", watch);
    if (!watch) html.classList.remove("ytc-idle");

    if (watch) {
      ensureOverlay();
      updateTitle();
      wake();
      // Recalcula tamanho do <video> após o layout fixo
      [0, 300, 1000].forEach(function (d) {
        setTimeout(function () {
          window.dispatchEvent(new Event("resize"));
        }, d);
      });
      setTimeout(focusPlayer, 50);
      setTimeout(focusPlayer, 800);
      setTimeout(disableAutoplay, 500);
      setTimeout(disableAutoplay, 2000);
    }

    if (lastRouteSent !== location.href) {
      lastRouteSent = location.href;
      try {
        window.webkit &&
          window.webkit.messageHandlers &&
          window.webkit.messageHandlers.ytc &&
          window.webkit.messageHandlers.ytc.postMessage({
            type: "route",
            url: location.href,
            isWatch: watch,
          });
      } catch (e) {}
    }
    sendAvatar();
    setTimeout(sendAvatar, 1500);
    setTimeout(sendAvatar, 5000);
    schedule();
  }

  window.addEventListener("yt-navigate-finish", onRoute);
  window.addEventListener("yt-page-data-updated", onRoute);
  document.addEventListener("yt-navigate-finish", onRoute);
  window.addEventListener("popstate", onRoute);
  window.addEventListener("load", onRoute);
  function init() {
    onRoute();
    var mo = new MutationObserver(schedule);
    mo.observe(document.documentElement, { childList: true, subtree: true });
  }
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init, { once: true });
  } else {
    init();
  }
  document.addEventListener("fullscreenchange", function () {
    document.documentElement.classList.toggle("ytc-fs", isFullscreen());
    setTimeout(function () { window.dispatchEvent(new Event("resize")); }, 100);
  });
  document.addEventListener("webkitfullscreenchange", function () {
    document.documentElement.classList.toggle("ytc-fs", isFullscreen());
  });

  // classe inicial o quanto antes
  if (document.documentElement) {
    document.documentElement.classList.toggle("ytc-watch", isWatch());
  }

  window.__ytClean = {
    navigate: navigate,
    pip: pip,
    toggleFullscreen: toggleFullscreen,
  };
})();
