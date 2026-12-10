/// Host-side handle for the canvas page.
///
/// The page is a webview on a phone and an iframe on the web. Both speak the
/// same protocol, so the rest of the module never knows which one it is
/// running on: the host calls a function in the page with [call], and the
/// page answers with JSON messages on the frame's `onMessage` callback.
class CanvasFrameController {
  Future<void> Function(String fn, List<Object?> args)? _send;

  /// Calls made before the page could be reached, in the order they were made.
  ///
  /// On a phone the page's own "ready" message can arrive before the webview
  /// has finished loading, so the first command would otherwise be dropped on
  /// the floor. They are sent the moment the frame attaches.
  final List<(String, List<Object?>)> _queued = [];

  /// True once the page can be reached.
  bool get isReady => _send != null;

  /// Call a function in the page. Names match `window.ColliderCanvas`.
  Future<void> call(String fn, [List<Object?> args = const []]) async {
    final send = _send;
    if (send == null) {
      _queued.add((fn, args));
      return;
    }
    try {
      await send(fn, args);
    } catch (_) {
      // A page that is not up yet is not an error: the next call will land.
    }
  }

  /// Called by the platform frame once the page can be reached.
  void attach(Future<void> Function(String fn, List<Object?> args) send) {
    _send = send;
    final queued = List.of(_queued);
    _queued.clear();
    for (final q in queued) {
      send(q.$1, q.$2).catchError((_) {});
    }
  }

  /// Called by the platform frame when the page goes away.
  void detach() => _send = null;
}
