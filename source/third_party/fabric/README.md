# Fabric.js (vendored)

The Studio Canvas module draws in a webview, so the drawing engine is
Fabric.js rather than a hand-written canvas.

- Version: 5.3.0
- Upstream: https://github.com/fabricjs/fabric.js
- Licence: MIT (see `LICENSE` in this folder)
- File: `fabric.min.js`, the upstream minified build, unmodified.

What MIT actually requires here: keep the copyright notice and the licence
text with the software. Nothing else. It permits commercial use, modification
and redistribution, and it does not oblige the Collider app to be open source
or to publish the app's own source.

The build inlines this file into `assets/html/canvas.html`, because a webview
fed `loadHtmlString` has no base URL and a `<script src>` would resolve
against nothing. Rebuild the page after changing either file:

```
dart run tool/build_canvas_html.dart
```
