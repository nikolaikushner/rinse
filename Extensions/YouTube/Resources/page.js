// Page script: runs in YouTube's own JS world, injected by content.js.
// Does only what needs YouTube's JS world:
// 1. Prunes ad payloads out of player responses (initial page data, fetch, XHR).
// 2. Hides "page went to the background" signals from YouTube's code, so it doesn't pause,
//    when background playback is on in the Rinse app.
// Everything else (badge, ad skipping, background resume, PiP) lives in content.js, which
// still works if YouTube's CSP blocks this file.
// Reports to content.js through <html data-rinse-page="…">. Logs with a [rinse] prefix.
(() => {
  // Safari may load this file several ways (manifest "world": "MAIN", registered content
  // script, scripting.executeScript, <script src>). A Safari that ignores "world" runs it in
  // the isolated world, where hooking YouTube is pointless: extension APIs exist only there.
  if (typeof browser !== "undefined" && browser?.runtime?.id) return;
  const root = document.documentElement;
  if (root.dataset.rinsePage) return;
  const log = (...a) => console.log("[rinse]", ...a);
  const stats = { pruned: 0 };
  const publish = () => { root.dataset.rinsePage = JSON.stringify(stats); };
  publish();

  // Not adBreakHeartbeatParams: without it the player waits ~4s before starting the video
  // (3 of 4 runs in tools/youtube/keys.sh), while keeping it lets no ad through.
  const AD_KEYS = ["adPlacements", "adSlots", "playerAds"];
  // Video lengths by id, for content.js: it tells a separate ad video apart from the content
  // by comparing durations. By id, because YouTube also fetches player responses for videos
  // that aren't playing (hover previews, the next video), and one length for "the last
  // response" would then be some other video's.
  const lengths = new Map();
  function noteLength(details) {
    const id = details?.videoId;
    const length = Number(details?.lengthSeconds);
    if (!id || !(length > 0) || lengths.get(id) === length) return;
    lengths.delete(id);
    lengths.set(id, length);
    if (lengths.size > 30) lengths.delete(lengths.keys().next().value);
    root.dataset.rinseLengths = JSON.stringify(Object.fromEntries(lengths));
  }
  // Shorts: ads are entries of the swipe sequence, marked isAd.
  function dropAdEntries(holder) {
    const entries = holder?.entries;
    if (!Array.isArray(entries)) return 0;
    const kept = entries.filter((e) => !e?.command?.reelWatchEndpoint?.adClientParams?.isAd);
    const dropped = entries.length - kept.length;
    if (dropped) holder.entries = kept;
    return dropped;
  }
  function prune(obj, source) {
    // The user turned Rinse off on youtube.com: content.js sets this from the allowlist.
    if (!obj || typeof obj !== "object" || root.dataset.rinseOff === "1") return obj;
    let hit = 0;
    // get_watch answers with a list: [{ playerResponse }, { watchNextResponse }].
    const parts = Array.isArray(obj) ? obj : [obj];
    const targets = [];
    for (const part of parts) {
      if (!part || typeof part !== "object") continue;
      // unserializedPrefetchData: the next page's player response, sent ahead with a link.
      targets.push(part, part.playerResponse, part.endpoint?.watchEndpoint?.unserializedPrefetchData?.playerResponse);
      hit += dropAdEntries(part) + dropAdEntries(part.reelWatchSequenceResponse);
    }
    for (const target of targets) {
      if (!target || typeof target !== "object") continue;
      noteLength(target.videoDetails);
      for (const k of AD_KEYS) if (k in target) { delete target[k]; hit++; }
      // The "Ad blockers are not allowed" popup: YouTube pauses the video and dims the page
      // under it. The Cosmetic blocker hides the popup, which leaves a frozen, dimmed player.
      const messages = target.auxiliaryUi?.messageRenderers;
      if (messages && "enforcementMessageViewModel" in messages) {
        delete messages.enforcementMessageViewModel;
        hit++;
        log("pruned the ad blocker popup from " + source);
      }
    }
    if (hit) {
      stats.pruned += hit;
      log(`pruned ${hit} ad keys from ${source}`);
      publish();
    }
    return obj;
  }

  // Initial page data: YouTube assigns window.ytInitialPlayerResponse in an inline script.
  for (const name of ["ytInitialPlayerResponse", "ytInitialData"]) {
    let value = window[name];
    if (value) log(`${name} already set when page.js ran (late injection)`), prune(value, name + " (late)");
    Object.defineProperty(window, name, {
      configurable: true,
      get: () => value,
      set: (v) => { value = prune(v, name); },
    });
  }

  // player, next: a video and what's around it. get_watch: both in one answer. resolve_url:
  // a link's target, with the player response prefetched. reel_watch_sequence: Shorts.
  const PLAYER_URL = /\/youtubei\/v1\/(player|next|get_midroll_info|get_watch|reel\/reel_watch_sequence|navigation\/resolve_url)/;

  const origFetch = window.fetch;
  window.fetch = async function (input, init) {
    const res = await origFetch.call(this, input, init);
    const url = typeof input === "string" ? input : input?.url ?? "";
    if (!PLAYER_URL.test(url)) return res;
    try {
      const json = prune(await res.clone().json(), "fetch " + url.match(PLAYER_URL)[1]);
      return new Response(JSON.stringify(json), { status: res.status, statusText: res.statusText, headers: res.headers });
    } catch {
      return res;
    }
  };

  const origOpen = XMLHttpRequest.prototype.open;
  // XHR object → which player endpoint its current request goes to (null: not one of ours).
  const xhrSource = new WeakMap();
  XMLHttpRequest.prototype.open = function (method, url, ...rest) {
    // Back to the real getters, in case an earlier request on this object was rewritten.
    delete this.responseText;
    delete this.response;
    const hooked = xhrSource.has(this);
    xhrSource.set(this, String(url).match(PLAYER_URL)?.[1] ?? null);
    if (xhrSource.get(this) && !hooked) {
      this.addEventListener("readystatechange", () => {
        const source = xhrSource.get(this);
        if (!source || this.readyState !== 4 || this.responseType && this.responseType !== "text" && this.responseType !== "json") return;
        try {
          const raw = this.responseType === "json" ? this.response : JSON.parse(this.responseText);
          const text = JSON.stringify(prune(raw, "xhr " + source));
          // configurable: the same XHR object may be opened again for another request.
          Object.defineProperty(this, "responseText", { value: text, configurable: true });
          Object.defineProperty(this, "response", { value: this.responseType === "json" ? JSON.parse(text) : text, configurable: true });
        } catch {}
      });
    }
    return origOpen.call(this, method, url, ...rest);
  };

  // Background playback (only when turned on in the Rinse app; content.js sets the flag):
  // YouTube pauses when it sees the page hidden or unfocused, so hide that from it. The
  // overrides only affect YouTube's JS world; content.js still sees the real values.
  const backgroundOn = () => root.dataset.rinseBackground === "1";
  for (const [prop, value] of [["hidden", false], ["webkitHidden", false], ["visibilityState", "visible"], ["webkitVisibilityState", "visible"]]) {
    const real = Object.getOwnPropertyDescriptor(Document.prototype, prop)?.get;
    if (!real) continue;
    Object.defineProperty(Document.prototype, prop, {
      get() { return backgroundOn() ? value : real.call(this); },
      configurable: true,
    });
  }
  const realHasFocus = Document.prototype.hasFocus;
  Document.prototype.hasFocus = function () { return backgroundOn() || realHasFocus.call(this); };
  for (const ev of ["visibilitychange", "webkitvisibilitychange", "pagehide", "blur", "freeze"]) {
    const swallow = (e) => { if (backgroundOn()) e.stopImmediatePropagation(); };
    window.addEventListener(ev, swallow, true);
    document.addEventListener(ev, swallow, true);
  }

  // "Ad blockers are not allowed". YouTube locks page scroll while this dialog is open and
  // only releases it when the dialog finishes closing (its exit animation) or detaches.
  // Tell it to close, then fire the events that finish that close, then drop the node so it
  // cannot reopen and take the lock again. This does not listen for scroll or wheel.
  function finishOverlayClose(node) {
    try { if (typeof node.close === "function") node.close(); } catch {}
    try { node.opened = false; } catch {}
    try { node.removeAttribute("opened"); } catch {}
    for (const type of ["transitionend", "webkitTransitionEnd"]) {
      try { node.dispatchEvent(new Event(type, { bubbles: true })); } catch {}
    }
    try { node.dispatchEvent(new CustomEvent("neon-animation-finish", { bubbles: true })); } catch {}
  }
  function dropEnforcementBackdrop() {
    const otherDialog = [...document.querySelectorAll("[opened]")].some((el) =>
      el.localName !== "tp-yt-iron-overlay-backdrop" &&
      !el.querySelector?.("ytd-enforcement-message-view-model") &&
      el.getClientRects().length > 0);
    if (otherDialog) return;
    document.querySelector("tp-yt-iron-overlay-backdrop.opened")?.remove();
    for (const el of [document.documentElement, document.body, document.querySelector("ytd-app")]) {
      if (!el?.style) continue;
      if (el.style.overflow === "hidden") el.style.overflow = "";
      if (el.style.overflowY === "hidden") el.style.overflowY = "";
      if (el.style.position === "fixed") {
        el.style.position = "";
        el.style.top = "";
        el.style.left = "";
        el.style.right = "";
        el.style.width = "";
      }
    }
  }
  function closeEnforcementOverlays() {
    if (root.dataset.rinseOff === "1") return;
    const views = [...document.querySelectorAll("ytd-enforcement-message-view-model")];
    if (!views.length) return;
    for (const view of views) {
      const dialog = view.closest("tp-yt-paper-dialog");
      if (dialog) finishOverlayClose(dialog);
      try { view.remove(); } catch {}
      if (dialog?.isConnected) {
        try { dialog.remove(); } catch {}
      }
    }
    dropEnforcementBackdrop();
    requestAnimationFrame(dropEnforcementBackdrop);
    // For content.js: the popup is gone before the pause it came with is even reported, so
    // content.js can't see the two together. This says "a pause around now was the popup's".
    root.dataset.rinsePopupClosed = String(performance.now());
    log("closed the ad blocker popup");
  }
  new MutationObserver((mutations) => {
    for (const m of mutations) {
      if (m.type === "attributes") { closeEnforcementOverlays(); return; }
      for (const n of m.addedNodes) {
        if (n.nodeType !== 1) continue;
        if (n.localName === "ytd-enforcement-message-view-model" || n.querySelector?.("ytd-enforcement-message-view-model")) {
          closeEnforcementOverlays();
          return;
        }
      }
    }
  }).observe(root, { childList: true, subtree: true, attributes: true, attributeFilter: ["data-rinse-close-popup"] });
  closeEnforcementOverlays();

  log("page script installed", location.href);
})();
