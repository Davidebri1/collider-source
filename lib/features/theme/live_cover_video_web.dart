import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Plays [url] muted and looping with BoxFit.cover via a real HTML <video>
/// platform view. Texture-grabbing at 20fps (previous path) caused stutter
/// and soft frames; the browser's own decoder paints at full quality.
///
/// The element stays CSS-hidden until it has a decoded frame so the poster
/// underneath is never covered by a black video rectangle.
///
/// The browser owns the element, and it takes playback away on its own: it
/// pauses a media element when the tab is hidden, it resets an element that
/// was moved in the document, and it refuses the first autoplay when the page
/// has not had a gesture yet. Flutter never re-asserts playback for a raw
/// <video>, so this widget does it: every event that means "not playing right
/// now" asks for playback again, and the page's own visibility, focus and
/// first-gesture events do the same. Without that the wallpaper plays once
/// and then stops for the rest of the session.
class LiveCoverVideo extends StatefulWidget {
  final String url;
  const LiveCoverVideo({super.key, required this.url});

  @override
  State<LiveCoverVideo> createState() => _LiveCoverVideoState();
}

class _LiveCoverVideoState extends State<LiveCoverVideo> {
  /// A view type per instance, from a counter. An identity hash can repeat
  /// once the old State is collected, and a view type cannot be registered
  /// twice.
  static int _seq = 0;

  late final String _viewType;
  web.HTMLVideoElement? _v;
  bool _gone = false;

  // The same JS function objects, so every listener can be taken off again.
  late final JSFunction _onVisibilityJs = _onVisibility.toJS;
  late final JSFunction _onWindowJs = _onWindow.toJS;
  late final JSFunction _onGestureJs = _onGesture.toJS;
  late final JSFunction _onMediaJs = _onMedia.toJS;

  @override
  void initState() {
    super.initState();
    _viewType = 'collider-live-cover-${_seq++}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int id) {
      final v = web.document.createElement('video') as web.HTMLVideoElement;
      v.muted = true;
      v.defaultMuted = true;
      v.loop = true;
      v.autoplay = true;
      v.playsInline = true;
      v.preload = 'auto';
      v.setAttribute('muted', '');
      v.setAttribute('playsinline', '');
      v.setAttribute('autoplay', '');
      v.crossOrigin = 'anonymous';
      final s = v.style;
      s.width = '100%';
      s.height = '100%';
      s.objectFit = 'cover';
      s.border = '0';
      s.display = 'block';
      s.background = 'transparent';
      // Hide until a frame is ready — otherwise a black <video> blanks the poster.
      s.opacity = '0';
      s.transition = 'opacity 280ms ease-out';
      void reveal(web.Event _) {
        if (v.style.opacity == '1') return;
        v.style.opacity = '1';
      }
      v.addEventListener('loadeddata', reveal.toJS);
      v.addEventListener('playing', reveal.toJS);
      v.addEventListener('canplay', reveal.toJS);
      // The browser paused or reset the element. Each of these means "not
      // playing right now", so playback is asked for again.
      v.addEventListener('emptied', _onMediaJs);
      v.addEventListener('abort', _onMediaJs);
      v.addEventListener('pause', _onMediaJs);
      v.addEventListener('stalled', _onMediaJs);
      v.addEventListener('waiting', _onMediaJs);
      // Its own CORS cache entry: the same file may be loaded without CORS
      // elsewhere, and a cached copy without CORS headers cannot answer a
      // request that wants them.
      v.src = widget.url + (widget.url.contains('?') ? '&cors=1' : '?cors=1');
      _v = v;
      _play(v);
      return v;
    });
    // The page's own state: a tab that comes back, a window that regains
    // focus, and the first touch (autoplay may have been refused before it).
    web.document.addEventListener('visibilitychange', _onVisibilityJs);
    web.window.addEventListener('focus', _onWindowJs);
    web.window.addEventListener('pageshow', _onWindowJs);
    web.window.addEventListener('pointerdown', _onGestureJs, true.toJS);
    web.window.addEventListener('touchstart', _onGestureJs, true.toJS);
  }

  /// Asks the element to play, whatever stopped it.
  void _play(web.HTMLVideoElement v) {
    if (_gone) return;
    if (!v.paused) return;
    v.play().toDart.catchError((_) => null);
  }

  void _resume() {
    final v = _v;
    if (v == null) return;
    _play(v);
  }

  /// The browser paused or reset the element. A hidden tab is left alone: it
  /// resumes when the tab comes back.
  void _onMedia(web.Event _) {
    if (web.document.hidden) return;
    _resume();
  }

  /// The tab came back.
  void _onVisibility(web.Event _) {
    if (web.document.hidden) return;
    _resume();
  }

  /// The window came back.
  void _onWindow(web.Event _) => _resume();

  /// The first touch: autoplay may have been refused before it.
  void _onGesture(web.Event _) => _resume();

  @override
  void dispose() {
    _gone = true;
    web.document.removeEventListener('visibilitychange', _onVisibilityJs);
    web.window.removeEventListener('focus', _onWindowJs);
    web.window.removeEventListener('pageshow', _onWindowJs);
    web.window.removeEventListener('pointerdown', _onGestureJs, true.toJS);
    web.window.removeEventListener('touchstart', _onGestureJs, true.toJS);
    final v = _v;
    if (v != null) {
      v.pause();
      v.removeAttribute('src');
      v.load();
    }
    _v = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
