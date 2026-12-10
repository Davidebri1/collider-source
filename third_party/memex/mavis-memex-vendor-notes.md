---
title: "mavis-memex-vendor-notes"
---

# Vendored memex (Smart Gen drop-in)

This directory contains the **entire** memex application, vendored whole.

| Field | Value |
|---|---|
| Upstream | https://github.com/memex-lab/memex |
| Upstream revision | 3804d60c1c5c28764f7b1dd47d20cb33f6b9e9fc |
| License | GPL-3.0 (full text in `LICENSE`) |
| Vendored by | mavis (this integration) |
| Why whole | Dave's spec: "use the real monorepo as the functional base"; a board/editor package alone does not satisfy it |

Upstream git history stays on GitHub. The full upstream README is kept as
`README.md`; `README_CN.md` is the Chinese original.

## Local modifications to the vendored copy

These are the only edits made to upstream source inside this directory:

1. **`file_picker` constraint widened** to `">=8.1.7 <11.0.0"`.
   Upstream pins `^8.1.7`. Ten Collider trees pin `file_picker: ^10.x`.
   `file_picker` 8.x and 10.x expose the same API surface that memex uses
   (`pickFiles`, `getDirectoryPath`, `FilePickerResult`, `PlatformFile.path`),
   so widening the range lets one resolution satisfy both the host tree and
   memex without downgrading the host.
2. **Web support shims** (from the proven GLM integration):
   `sherpa_onnx` behind `local_speech/sherpa_gateway.dart` (web stub),
   `flutter_js` behind `agent/flutter_js_runtime.dart` (web stub),
   avatar split into `dicebear_avatar_body_native.dart` / `_web.dart`.
3. **Asset keys prefixed** `packages/memex/...` so vendored assets resolve
   inside the host app.

The host app also needs two generated web assets at its own `web/` folder:
`drift_worker.js` and `sqlite3.wasm`.

## Distribution note

memex is **GPL-3.0**. Combining it with Collider means a combined release is
GPL-3.0 as well. The licence arrangement must be settled before shipping a
closed-source combined release; local evaluation and internal use are not
publication.
4. **Hardcoded OAuth client secret removed.** Upstream ships a literal
   Google OAuth client secret in lib/data/services/gemini_auth_service.dart.
   It is not carried in this vendored copy: GitHub refuses any push that
   contains a credential-shaped literal. The value is read from the build
   environment instead:
   flutter build web --dart-define=GEMINI_OAUTH_CLIENT_SECRET=value
   memex's Gemini sign-in therefore needs that define at build time.
5. **Web shim for the test-harness check.** Upstream reads
   Platform.environment to detect the Flutter test harness. dart:io is not
   available on the web, so that call throws at runtime and the profile
   setup can never complete in a web build. The lookup is skipped on the
   web. Device builds are unaffected.
6. **Foundation import added to the web shim.** The web shim above uses
   kIsWeb, which the material library does not export. foundation is
   imported explicitly for it.
7. **Web shim for the two dart:io platform reads upstream makes at
   runtime.** Upstream reads Platform.operatingSystem in the Gemini CLI
   user agent (lib/llm_client/gemini_oauth_project.dart) and in the backup
   manifest (lib/data/services/backup_service.dart). On the web target
   dart:io throws "Unsupported operation: Platform._operatingSystem",
   which crashed memex's first-run profile setup inside the host app. Both
   reads now fall back to 'web' on the web target. Device builds are
   unaffected.
8. **Web-safe platform helper (lib/utils/mavis_platform.dart).** dart:io's
   Platform throws for *every* read on the web target, including
   Platform.isIOS and Platform.isAndroid, and upstream calls those in 28
   files. Every one of those reads now goes through MavisPlatform, which
   answers the safe values on the web (not iOS, not Android, 'web', '/'),
   so the device-only branches do nothing on the web instead of crashing
   the host app. Device builds keep upstream's behaviour unchanged.
9. **Honest message where the web target has no device storage.** memex keeps
   its workspace in the device's file system, which the web target cannot
   provide (path_provider has no web implementation there). The profile
   setup now says so on the web instead of showing the raw plugin error:
   "Memex keeps its workspace on the device. Open Collider on Android or iOS
   to use Smart Gen." Upstream ships no web target at all - its repository
   has android/ and ios/ only - so this is the device-only boundary stated
   plainly, not a defect.
