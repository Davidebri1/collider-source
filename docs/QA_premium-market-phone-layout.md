# QA - Premium Theme Market, phone layout

**Date:** 2026-12-10
**Branch:** `fix/premium-market-phone-layout` (base `origin/main` @ `969c975`, commit `4dd50e1`)
**Worktree:** `C:\Users\D\Documents\collider-source-Mimo\.worktrees\premium-market-phone`
**Build:** `flutter build web --release --base-href /` (no embedded keys; the Worker proxy
default lives in `lib/core/api/media_gen.dart`. Pages serves at the root, so the base
href is `/`; the GitHub Pages release build uses `/collider-app/`.)
**Device:** 405 x 874 CSS px, devicePixelRatio 2, Chrome headless via
`Emulation.setDeviceMetricsOverride` (the real phone viewport - `--window-size`
cannot make one)
**Capture:** `node tool/mavis-capture-market-phone.mjs --out artifacts/qa --label after --width 405 --height 874 --query "?drawer=premium"`

## Acceptance criteria

| # | Criterion | Result | Evidence |
|---|---|---|---|
| 1 | The market title sits at the bottom left | **PASS** | Title glyphs start at CSS x = 21 (the 20 px margin); before: x = 62, centred in the pane. The counter `03 / 14` sits directly above the name, as in the reference screen. |
| 2 | The market fills the screen, no fixed box, no hard edges (phone width) | **PASS** | The market's width went 332 px -> 405 px (the whole viewport). The ambient video box (200 % of the market) went 664 px -> 810 px. The 32 px rounded clip is gone. |
| 3 | Pushed to a branch and a preview URL delivered | **PASS** | Branch `fix/premium-market-phone-layout` on `origin`; preview URL below, captured from the deployed build. |

## Fix 1 - the name sat in the middle of the screen

| | |
|---|---|
| **Symptom** | The theme's name was centred under the cover flow, in the middle of the screen. |
| **Cause** | `_buildLabels()` put the name in the Builder export's centred label form, and that block was positioned under the 384 px stage. |
| **Change** | New `_buildInfo()` block - counter, name, songs, price - anchored at `bottom: barReserve`, `Alignment.bottomLeft`, 20 px left margin (the free gallery's title block). The centred form stays as the wide-host fallback. |
| **Before** | ![before](shots/mavis-premium-market-before-405.png) |
| **After** | ![after](shots/mavis-premium-market-after-405.png) |

## Fix 2 - the market sat in a fixed column with rounded corners

| | |
|---|---|
| **Symptom** | On a phone the market was a 332 px column with 32 px rounded corners in the middle of the screen; the ambient video was clipped to it. |
| **Cause** | `lib/main.dart` hosted the market in `VPaneFrame` + `ClipRRect(VRadius.xl)` (the Settings pane's width) at every viewport. |
| **Change** | Below 700 px the market is hosted full-bleed: no pane, no clip, the ambient fills the viewport. Desktop keeps the pane, unchanged. |
| **Measured** | Market width 332 -> 405 px; ambient video box 664 -> 810 px; no rounded corner left on the screen edge. |

## Measured (raw probes in `shots/`)

| Measure | Before | After |
|---|---|---|
| Market width (semantics root) | 332 px | 405 px (full viewport) |
| Ambient video box (200 % of the market width) | 664 px | 810 px |
| Title text, left edge (CSS px) | 62 (centred) | 21 (20 px margin) |
| Title text, vertical band | centred, under the covers | bottom-left, above the app bar |
| Rounded corner on the screen edge | 32 px clip | none |

## Desktop is unchanged

The host keeps the Settings-pane column above 700 px, so the market stays a
354 px pane there; the identity block sits at the bottom left of that pane.

![desktop](shots/mavis-premium-market-after-desktop-1280.png)

## Preview (deployed build, same screenshots)

- Branch preview: https://fix-premium-market-phone-lay.collider-build-source-main.pages.dev/?drawer=premium
- Deployment URL: https://e75a9529.collider-build-source-main.pages.dev/
- Branch on GitHub: https://github.com/Davidebri1/collider-source/tree/fix/premium-market-phone-layout

![preview](shots/mavis-premium-market-preview-405.png)

The deployed build was captured the same way as the local one
(`--url <preview>`, 405 x 874): the ambient video box is 810 px wide and the
identity block reads `03 / 14 / Drifting through the Pine Valley`.

## Probe JSON

`shots/mavis-premium-market-probe-before-405.json`,
`shots/mavis-premium-market-probe-after-405.json`,
`shots/mavis-premium-market-probe-preview-405.json`,
`shots/mavis-premium-market-probe-after-desktop-1280.json`
