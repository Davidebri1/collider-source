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
