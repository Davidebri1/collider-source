  /// Page zoom (the address bar's aA): the page lays out at 1/zoom of the
  /// frame and is scaled up, like a browser's zoom.
  final double zoom;
  /// Unsupported on the web build: the page is a cross-origin frame, so its
  /// contents are not reachable. Accepted for API parity; ignored.
  final ValueListenable<String?>? findRequests;
  final ValueListenable<int>? clearRequests;

  const WebFrame({super.key, required this.url, this.zoom = 1, this.findRequests, this.clearRequests});