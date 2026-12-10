# QA - Premium Theme Market: the title on the thumbnail, and the videos that play

**Date:** 2026-12-10
**Branch / worktree:** `feature/mavis-premium-market-media` (worktree `C:\Users\D\Documents\collider-source-Mimo\.worktrees\mavis-premium-market-media`), pushed to `origin` and fast-forwarded into `origin/main` (`b0301e6 -> f49f000`, no force-push, no history rewrite).
**Build:** `flutter build web --release --base-href /` (no embedded keys).
**Device:** 405 x 874 CSS px, devicePixelRatio 2, Chrome via `Emulation.setDeviceMetricsOverride` (a real phone viewport).
**Preview (production):** https://collider-build-source-main.pages.dev/?drawer=premium
**Deployment:** 2c530ab2-4722-46c4-bbe7-907896402d7d (Production, branch `main`, source `16cff6e` = `origin/main`) - https://2c530ab2.collider-build-source-main.pages.dev (the alias above serves it)

## Acceptance criteria

| # | Criterion | Result | Evidence |
|---|---|---|---|
| 1 | The title block sits in the bottom-left corner of the video thumbnail | **PASS** | The counter, name and price are inside the selected cover card's own bottom-left corner (card face: CSS x 110-295, y 113-515; the block's semantics node: x 108, width 188 - the card's width). The screen's bottom-left is free. |
| 2 | The preview video plays continuously and is not dimmed | **PASS** | On the deployed build the card face is `paused:false`, `readyState:4`, `opacity 1`, `filter: none`; 15.1% of the card's pixels change between frames 7.5 s apart. |
| 3 | The background video plays continuously and is not dimmed | **PASS** | The background column measures luma 24.4 before -> 105.9 after (4.3x) and 36.9% of its pixels change over 7.5 s. The ambient's filter is now `blur(20px)` only. |
| 4 | The causes are named, every deliberate dim / blur / crop is named with file and line | **PASS** | See the tables below. |
| 5 | The fix is on `origin/main` and the live preview shows it | **PASS** | `origin/main` = `f49f000`; production deployment `753f625d`; the captures below are from the production URL. |

## Fix 1 - the title block belonged to the screen, not to the thumbnail

| | |
|---|---|
| **Symptom** | The counter, name and price sat at the bottom left of the *screen*, under the cover flow, while the theme's live video played in the card above them. |
| **Cause** | `premium_theme_market_view.dart` built the block in the screen's Stack (`Positioned(bottom: barReserve)` + `Align.bottomLeft`). |
| **Change** | The block is now built by the market view and handed to the cover flow (`currentInfo`), which puts it inside the selected card's face, anchored to the card's own bottom left (`premium_theme_market_view.dart:850` `_buildCardInfo`, `:1697-1705` the placement). Every size is a fraction of the card's width (`cardWidth / _kCoverSizeMobile`), so the type scales with the thumbnail. The stage no longer reserves room under itself. |
| **Also** | The songs wheel (3 rows x 44 px) cannot fit a 185 px wide thumbnail; the card shows the theme's first track as one line instead. The wide host keeps the export's centred label form with the full wheel. |

Before - the title at the bottom left of the screen:

![before](shots/mavis-premium-market-before-405.png)

After - the title in the thumbnail's own bottom left corner (deployed build):

![after](shots/mavis-premium-market-after-405.png)

## Fix 2 - the background video was dimmed to death

The market's ambient is the theme's own live loop behind the covers. It was dimmed **three times over**:

| Dim | Where | Effect |
|---|---|---|
| `brightness(0.5)` + `opacity 0.7` on the media | `premium_market_ambient_web.dart` (`targetOp()` / `targetBr()`, the CSS filter at `:280` and `:592`) and `premium_market_ambient_io.dart` (the native `ColorFilter`s) | the background played at 35% of its own brightness |
| `rgba(0, 0, 0, 0.2)` overlay over it | `premium_market_ambient.dart:71` (`overlay`), painted at `:102` | 20% more black |
| the market's own root gradient at 35% black | `premium_theme_market_view.dart` (the App root `DecoratedBox`) | the home screen showed through the market |

Together: the background sat at about a fifth of its own brightness - it was playing and nobody could see it, so it read as a dead black screen.

| | |
|---|---|
| **Change** | The brightness and opacity dim is gone (web and native), the 0.2 overlay is off (`premium_market_ambient.dart:71`), and the market's root is the export's opaque `#000 -> #111` again, so the home screen no longer shows through. The ambient is a platform view and is composited above that root, so the video keeps playing on top of it. |
| **Measured** | background column luma 24.4 -> 105.9; 36.9% of the pixels change over 7.5 s (it moves). |

## Fix 3 - the videos played once and were never asked again

| | |
|---|---|
| **Symptom** | The cover video froze on its poster and stayed frozen; the background video did the same. |
| **Cause** | `live_cover_video_web.dart` (from `ecfe647`) created the `<video>` inside the platform-view factory and asserted playback **exactly once**, with the refusal swallowed and no resume path. The browser takes playback away on its own: it pauses a media element when the tab is hidden, it resets an element that was moved, and it refuses the first autoplay before the page has had a gesture. Nothing asked again, so the wallpaper sat frozen for the rest of the session. |
| **Change** | The resume path (commit `9d4a359`, cherry-picked as `4b6e9fc`): playback is re-asserted when the element is emptied / aborted / paused / stalled / waiting, when the tab comes back (`visibilitychange`), when the window regains focus (`focus`, `pageshow`) and on the first touch. The market ambient got the same treatment (`premium_market_ambient_web.dart`, `kick()` / `arm()`). |
| **Measured** | `tool/mavis-probe-resume.mjs`: the browser pauses every video (what a hidden tab does) -> 1 s later all four are `paused:false` again on their own. |

## Fix 4 - `origin/main` did not compile

`lib/main.dart` called three drawers with callbacks the widgets in the tree do not have, so nothing could be built from `origin/main` (that is why the live Pages build was still on `9131cce`):

| Error | Fix |
|---|---|
| `AppsPopupPane` requires `onOpenDocs` and `onOpenGallery` (the Apps grid has those tiles) | both wired to `_requestSwitchSurface('docs' / 'gallery')` |
| `AppsPopupPane` has no `onOpenAccount` | removed - Account is a drill-down inside Settings |
| `MusicCollectionDrawer` takes only `onClose` | the three extra callbacks removed |
| `SettingsDrawer` owns its own Account page | `onAccount` removed |

## Treatments that stay, and what they cost

| Treatment | Where | Cost |
|---|---|---|
| `blur(20px)` on the market's background video | `premium_market_ambient_web.dart:280` (and `:592`), native `premium_market_ambient_io.dart:41` | The export's backdrop blur. It is a backdrop treatment, not a dim: the picture is blurred, not darkened. |
| Quarter-resolution WebGL / 2D ambient | `premium_market_ambient_web.dart:186` (`SCALE = 4`), `:187` (`SIGMA = 20 / SCALE`), mode switch at `:48` | **Not in the shipped build.** The default `COLLIDER_AMBIENT_BLUR=css` path is full resolution; the quarter-resolution path only runs with `--dart-define=COLLIDER_AMBIENT_BLUR=gl\|2d`. |
| Legibility scrim under the title inside the card | `premium_theme_market_view.dart:864-865` (`0x66000000` from 66% down) | The bottom third of the thumbnail only, so white type reads over any frame. It does not touch the rest of the picture. |
| Not-owned card dim (45% black) | `premium_theme_market_view.dart:199` (`_kUnownedCardDim`) | **Off**: it is behind `kOwnedBrighterState = false` (`theme_pack_store.dart:24`), so every cover is fully lit. |
| Poster rasters at `FilterQuality.medium` | `premium_theme_market_view.dart:1754, 1818, 1858, 1885, 1893, 1958` | The still posters only (the reflection and the cover cache). The live video is a real `<video>` and is never resampled by Flutter. |

**No resolution, bitrate or frame rate was reduced. No video was re-encoded, cropped, resized or filtered.** The same files are played at the same decode.

## The asset is large

`tier-2/videos/drifting-through-the-pine-valley.mp4` is 76,476,504 bytes (4K, 15.1 s, `Accept-Ranges: bytes`, `immutable`). The market plays the selected theme's file twice (the ambient and the centre card share one cache entry) and its two neighbours as well. On a slow link the browser stalls the element at the buffer edge; the old player never asked again, so the stall was permanent. The resume path fixes the permanent part; making the file lighter would need a re-encode, which is deliberately not done.

## `ecfe647`: which agent produced it?

**Not recorded.** What the evidence says:

- `git show ecfe647`: author *and* committer `David Ebri <david@collider.local>`, 30 Oct 2026 21:03:06 -0400 - the same identity as every other commit in that batch (v920i ... v920m).
- Agent-authored commits in this repository use `mavis <mavis@collider.local>` (for example `9d4a359`, the resume fix), so this commit was not made under an agent identity.
- The local session store (`C:\Users\D\.minimax\v2\sessions`) has no record of it: the only sessions on 30 Oct are 10:46 and 10:55 (both MiniMax-M4) and neither mentions v920l, `ecfe647` or the commit message. The only hits for `ecfe647` anywhere in the store are from this session.
- The frame-copying player that `ecfe647` replaced was, by its own header in the runtime catalog, "Made by Claude (2026-10-17), after the frame copying in Grok's live_cover_video_web.dart". That is the *predecessor*, not the author of `ecfe647`.

So: the model that wrote `ecfe647` cannot be named from anything on this machine.

## Why `ecfe647` changed the wallpaper player

It replaced a Flutter texture-grab path - a muted `<video>` whose frames were copied into a `ui.Image` at 20 fps and painted with `RawImage` - with a real HTML `<video>` platform view. The reason, in the commit's own words: the texture-grab path "caused stutter and soft frames", so the browser's own decoder was given the job and paints at full quality. The side effect was the one above: the new player asserts playback once and never again.

## Files

- `lib/features/theme/premium_theme_market_view.dart` - the identity block in the card, the opaque market root.
- `lib/features/theme/live_cover_video_web.dart` - the resume path (`9d4a359`).
- `lib/features/theme/premium_market_ambient_web.dart` - no dim, the ambient's resume path.
- `lib/features/theme/premium_market_ambient_io.dart` - no dim (native).
- `lib/features/theme/premium_market_ambient.dart` - the export spec, updated.
- `lib/main.dart` - the five call sites that did not compile.
- `tool/mavis-probe-market-videos.mjs`, `tool/mavis-probe-ambient-visibility.mjs`, `tool/mavis-probe-card-video.mjs`, `tool/mavis-probe-asset-frames.mjs`, `tool/mavis-probe-asset-timeline.mjs`, `tool/mavis-probe-resume.mjs` - the probes used here.

## Frames over time (deployed build, 405 px)

![motion s0](shots/mavis-premium-market-motion-405-s0.png)

![motion s3](shots/mavis-premium-market-motion-405-s3.png)

