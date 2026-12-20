import Foundation

/// JavaScript injected at document start on every page.
///
/// The upstream Android frontend talks to native code through synchronous
/// `window.KuroAndroidHost` / `window.KuroSkillAndroid` /
/// `window.KuroAquariumAndroid` objects (Android `@JavascriptInterface`).
/// WKWebView cannot return values synchronously from native code, so this
/// shim implements the same objects in JS:
///   - synchronous getters read from `localStorage` (persisted by
///     WKWebsiteDataStore.default(), survives relaunch);
///   - setters write `localStorage` and mirror to native UserDefaults via
///     `webkit.messageHandlers.kuroNative` (fire-and-forget);
///   - actions that need native UI (share sheet, clipboard, open URL,
///     close/return to main page) post a message to native.
/// Features that cannot exist on iOS (overlay window, global key/mouse
/// hooks, tray) are safe no-op stubs. See README for the coverage table.
enum BridgeShim {
    static let script = #"""
    (function () {
      if (window.__kuroIOSShimInstalled) return;
      window.__kuroIOSShimInstalled = true;

      var PREFIX = 'kuro_ios_';
      function lsGet(key, fallback) {
        try {
          var v = window.localStorage.getItem(PREFIX + key);
          return v === null || v === undefined ? fallback : v;
        } catch (e) { return fallback; }
      }
      function lsSet(key, value) {
        try { window.localStorage.setItem(PREFIX + key, value); } catch (e) {}
        post({ type: 'persist', key: key, value: value });
      }
      function post(msg) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.kuroNative) {
            window.webkit.messageHandlers.kuroNative.postMessage(msg);
          }
        } catch (e) {}
      }
      function okJson(extra) {
        var o = { ok: true };
        if (extra) { for (var k in extra) o[k] = extra[k]; }
        return JSON.stringify(o);
      }
      function locale() {
        return (navigator.language || 'zh-CN');
      }

      // ---- Main page bridge (Android: KuroAndroidHost) ----
      window.KuroAndroidHost = {
        onTreatEnded: function () {},
        onTreatEndedWithSession: function (sessionId) {},
        onTreatSyncActive: function (active, sessionId) {},
        onMemoryTrimHint: function () {},
        getFishingStateJson: function () { return lsGet('fishingState', ''); },
        getKnittingStateJson: function () { return lsGet('knittingState', ''); },
        onFishingStateChanged: function (json) { lsSet('fishingState', String(json)); },
        onKnittingStateChanged: function (json) { lsSet('knittingState', String(json)); },
        onFishingDragRequested: function () {},
        onInteractiveDragRequested: function () {},
        onCafeStateChanged: function (active) {},
        onVisitHostAppearance: function (json) { lsSet('visitHostAppearance', String(json)); },
        onVisitGuestTap: function (zone) {},
        onSantaBubbleVisible: function (visible) {},
        onSkillSnapshotResult: function (reqId, dataUrl) {},
        onOpenSkillRequested: function (skillId) {
          post({ type: 'openSkill', skillId: String(skillId || '') });
        },
        onSkillDockAction: function (skillId, actionId) {
          post({ type: 'openSkill', skillId: String(skillId || '') });
        },
        onFishCaught: function (json) {
          // Record into aquarium state the same way the aquarium page reads it.
          try {
            var raw = lsGet('aquariumState', '');
            var state = raw ? JSON.parse(raw) : {};
            var fish = JSON.parse(String(json));
            if (!Array.isArray(state.fish)) state.fish = [];
            state.fish.push(fish);
            lsSet('aquariumState', JSON.stringify(state));
          } catch (e) {}
        },
        onPianoStateChanged: function (json) { lsSet('pianoState', String(json)); },
        onTeaserWandStateChanged: function (json) {}
      };

      // ---- Aquarium page bridge (Android: KuroAquariumAndroid) ----
      window.KuroAquariumAndroid = {
        getAquariumStateJson: function () { return lsGet('aquariumState', '{}'); },
        saveAquariumStateJson: function (json) { lsSet('aquariumState', String(json)); return true; },
        getFishingStateJson: function () { return lsGet('fishingState', '{}'); },
        saveFishingStateJson: function (json) { lsSet('fishingState', String(json)); return true; },
        getLocale: function () { return locale(); },
        closeWindow: function () { post({ type: 'closeWindow' }); },
        feedTreat: function (flavor) {}
      };

      // ---- Skill host page bridge (Android: KuroSkillAndroid) ----
      // Skill packages are not installed on iOS in this build, so
      // loadSkillPackage returns "null" (frontend shows its empty state).
      // Per-skill storage is real (localStorage-backed).
      window.KuroSkillAndroid = {
        loadSkillPackage: function (skillId) { return 'null'; },
        storageGet: function (skillId, key) {
          return lsGet('skill:' + skillId + ':' + key, 'null');
        },
        storageSet: function (skillId, key, valJson) {
          lsSet('skill:' + skillId + ':' + key, String(valJson));
          return okJson();
        },
        storageListKeys: function (skillId) {
          var keys = [];
          try {
            var p = PREFIX + 'skill:' + skillId + ':';
            for (var i = 0; i < window.localStorage.length; i++) {
              var k = window.localStorage.key(i);
              if (k && k.indexOf(p) === 0) keys.push(k.slice(p.length));
            }
          } catch (e) {}
          return JSON.stringify(keys);
        },
        activityGetDay: function (date) { return 'null'; },
        activityGetHistory: function (limit) { return '[]'; },
        activityGetLiveState: function () { return 'null'; },
        activityClockOut: function () { return 'null'; },
        activityClearClockOut: function () { return 'null'; },
        activityGetWorkdayConfig: function () { return lsGet('workdayConfig', '{}'); },
        activitySetWorkdayConfig: function (cfgJson) {
          lsSet('workdayConfig', String(cfgJson));
          return okJson();
        },
        systemGetStatus: function () {
          return JSON.stringify({ platform: 'ios', online: navigator.onLine });
        },
        reminderUpsert: function (skillId, ruleJson) { return okJson(); },
        reminderList: function (skillId) { return '[]'; },
        reminderRemove: function (skillId, ruleId) { return okJson(); },
        reminderClear: function (skillId) { return okJson(); },
        petGetMeta: function () {
          return JSON.stringify({ name: 'KuroCat', platform: 'ios' });
        },
        petGetMemory: function () { return lsGet('companionMemory', '{}'); },
        petCommand: function (cmdJson) { return okJson(); },
        petCaptureSnapshotAsync: function (reqId, optionsJson) {
          if (typeof window.__kuroAndroidSnapshotResult === 'function') {
            window.__kuroAndroidSnapshotResult(reqId, false, 'snapshot unavailable on iOS');
          }
        },
        getStageScreenState: function () { return 'null'; },
        imageSavePng: function (dataUrl, filename) {
          post({ type: 'saveImage', dataUrl: String(dataUrl || ''), filename: String(filename || 'kurocat.png') });
          return okJson();
        },
        imageCopyPng: function (dataUrl) {
          post({ type: 'copyImage', dataUrl: String(dataUrl || '') });
          return okJson();
        },
        fileSaveText: function (defaultName, content) {
          post({ type: 'saveText', filename: String(defaultName || 'kurocat.txt'), content: String(content || '') });
          return okJson();
        },
        openSourceUrl: function (skillId) {},
        closeWindow: function () { post({ type: 'closeWindow' }); },
        visitGetRoom: function () { return 'null'; },
        visitSendPacket: function (packetJson) { return okJson(); },
        visitSendBubble: function (optsJson) { return okJson(); },
        visitFriendAction: function (action) { return okJson(); },
        getLocale: function () { return locale(); }
      };

      // ---- Settings bootstrap (main page only) ----
      // Android pushes settings via window.KuroAndroid.setSettings() after
      // page load. Do the same from stored settings, or defaults, so the
      // engine starts in preview role with sound on instead of waiting for
      // the standalone-browser fallback.
      if (location.pathname.indexOf('android-web') !== -1) {
        var tries = 0;
        var timer = setInterval(function () {
          tries += 1;
          if (window.KuroAndroid && typeof window.KuroAndroid.setSettings === 'function') {
            clearInterval(timer);
            var stored = {};
            try { stored = JSON.parse(lsGet('settings', '{}')) || {}; } catch (e) {}
            var payload = {
              catBreed: 'black',
              renderMode: '2d',
              language: locale(),
              resolvedLocale: locale(),
              hostRole: 'preview',
              countTypingKeys: false,
              soundEnabled: true,
              idlePurrEnabled: true,
              typingSoundEnabled: true,
              soundVolume: 1,
              opacity: 1,
              showMouse: true
            };
            for (var k in stored) payload[k] = stored[k];
            payload.hostRole = 'preview';
            try { window.KuroAndroid.setSettings(JSON.stringify(payload)); } catch (e) {}
          } else if (tries > 50) {
            clearInterval(timer);
          }
        }, 100);
      }
    })();
    """#
}
