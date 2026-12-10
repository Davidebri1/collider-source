// Builds the Studio canvas asset.
//
// The canvas is a web page (an HTML/JS drawing surface) hosted in a webview.
// Its drawing engine is Fabric.js, vendored under third_party/fabric, and it
// is inlined into the page rather than linked, because a webview fed
// `loadHtmlString` has no base URL: a <script src> would resolve against
// nowhere and the page would come up blank.
//
// Run from the project root:
//   dart run tool/build_canvas_html.dart
//
// First run vendors the pinned engine from its upstream CDN (MIT). After that
// the build is offline: the vendored file is reused.
//
// Output: assets/html/canvas.html (committed, so the app needs no build step).
import 'dart:io';

const _source = 'tool/canvas/canvas.src.html';
const _engineDir = 'third_party/fabric';
const _engine = '$_engineDir/fabric.min.js';
const _engineLicence = '$_engineDir/LICENSE';
const _marker = '<!--FABRIC-->';
const _output = 'assets/html/canvas.html';

const _engineVersion = '5.3.0';
const _engineUrl = 'https://cdn.jsdelivr.net/npm/fabric@$_engineVersion/dist/fabric.min.js';
const _engineLicenceUrl = 'https://cdn.jsdelivr.net/npm/fabric@$_engineVersion/LICENSE';

Future<void> main() async {
  final source = File(_source);
  if (!source.existsSync()) {
    stderr.writeln('Missing $_source');
    exit(1);
  }

  await _vendorEngine();

  final page = source.readAsStringSync();
  if (!page.contains(_marker)) {
    stderr.writeln('$_source has no $_marker marker');
    exit(1);
  }

  final lib = File(_engine).readAsStringSync();
  // A script tag inside the page must not contain a literal "</script>".
  final safe = lib.replaceAll('</script>', r'<\/script>');

  final out = page.replaceAll(_marker, '<script>\n$safe\n</script>');
  File(_output)
    ..createSync(recursive: true)
    ..writeAsStringSync(out);

  stdout.writeln('Wrote $_output (${out.length} bytes, engine ${lib.length} bytes)');
}

/// Fetch the pinned engine once. After that the vendored copy is the source
/// of truth, so the build never depends on the network.
Future<void> _vendorEngine() async {
  final engine = File(_engine);
  if (!engine.existsSync()) {
    stdout.writeln('Vendoring Fabric.js $_engineVersion');
    engine.createSync(recursive: true);
    engine.writeAsStringSync(await _fetch(_engineUrl));
  }
  final licence = File(_engineLicence);
  if (!licence.existsSync()) {
    licence.createSync(recursive: true);
    licence.writeAsStringSync(await _fetch(_engineLicenceUrl));
  }
}

Future<String> _fetch(String url) async {
  final client = HttpClient();
  try {
    final req = await client.getUrl(Uri.parse(url));
    final res = await req.close();
    if (res.statusCode != 200) {
      stderr.writeln('GET $url -> ${res.statusCode}');
      exit(1);
    }
    final bytes = await res.fold<List<int>>(<int>[], (b, chunk) => b..addAll(chunk));
    return String.fromCharCodes(bytes);
  } finally {
    client.close(force: true);
  }
}
