  final double zoom; // applied by the WebView's own text zoom where supported

  /// Find-on-page requests from the browser rail's Find bar. Each value is
  /// one `window.find` call — repeated calls with the same query advance the
  /// selection, which is the next/previous behaviour.
  final ValueListenable<String?>? findRequests;

  /// Cache-clear requests from the browser rail / tabs panel. Each increment
  /// clears the WebView cache once.
  final ValueListenable<int>? clearRequests;

  const WebFrame({
    super.key,
    required this.url,
    this.zoom = 1,
    this.findRequests,
    this.clearRequests,
  });