# KuroCat iOS

Unofficial iOS adaptation of [qianyiai/KuroCat](https://github.com/qianyiai/KuroCat)
(v5.2.7, MIT), the 3D/2D desktop black-cat pet.

Upstream ships Windows / macOS / Linux / Android only. Android is a native
WebView shell around a mobile web frontend (`src/androidEntry.ts`, built by
`android/vite.android.config.ts`). This repo reuses that exact frontend
inside a Swift `WKWebView` shell:

- `KuroCatIOS/` — minimal UIKit app (bundle id `com.kurocat.pet.ios`,
  iOS 16+, arm64), fullscreen web view, inline media + audio autoplay,
  persistent `localStorage`, external links open in Safari.
- `KuroCatIOS/BridgeShim.swift` — JS shim injected at document start that
  re-implements the Android `@JavascriptInterface` bridges
  (`KuroAndroidHost`, `KuroSkillAndroid`, `KuroAquariumAndroid`).
  WKWebView cannot return values synchronously from native code, so
  synchronous getters read `localStorage`; setters write `localStorage`
  and mirror to `UserDefaults`; native-UI actions (share sheet,
  clipboard, open skill page, close) post messages to Swift.
- `build-ipa.yml` — GitHub Actions workflow (kept at repo root; move to
  `.github/workflows/build-ipa.yml` to enable). It clones upstream,
  builds the mobile web frontend into `KuroCatIOS/web`, takes the app
  icon from upstream artwork, compiles unsigned with `xcodebuild`
  (`CODE_SIGNING_ALLOWED=NO`), packages `Payload/` into an unsigned IPA
  and publishes a GitHub Release. This repo intentionally does not vendor
  upstream source; the build always pulls upstream `main`.

## What works / what doesn't

Kept (web frontend features): the cat (2D default), touch interaction,
fishing, knitting, cafe, piano, teaser wand, aquarium page, skill host
page shell, per-skill storage, fishing/knitting/aquarium state persisted
in `localStorage` + `UserDefaults` mirror, image/text export via share
sheet, copy image to clipboard.

Stubbed / dropped (iOS sandbox or not ported yet):

- Overlay window, always-on-top transparent pet, global keyboard/mouse
  listening, tray icon, typing sync with other apps — impossible on iOS.
- Skill packages are not installed (`loadSkillPackage` returns `null`),
  skill plaza install/import, wardrobe plaza assets.
- Visit/co-op rooms, reminders, activity/workday tracking, pet snapshot
  capture — bridge methods return safe empty values.
- Settings UI: defaults are injected (2D, sound on, system locale);
  there is no native settings screen yet.

## Install

The IPA is **unsigned**. Sign it yourself before installing
(AltStore / SideStore / your own developer certificate).

## License

Upstream KuroCat is MIT licensed; see the upstream repository. This iOS
shell is provided under the same terms.
