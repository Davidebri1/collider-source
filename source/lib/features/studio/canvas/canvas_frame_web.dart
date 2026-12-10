// The canvas page on the web build: the same bundled HTML in a sandboxed
// iframe. The web build of webview_flutter has no JavaScript channel and no
// runJavaScript, so the two directions ride on postMessage instead.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'canvas_frame_controller.dart';

/// The channel every message in both directions carries.
const _channel = 'collider-canvas';

class CanvasFrame extends StatefulWidget {
  final String html;
  final CanvasFrameController controller;
  final void Function(String raw) onMessage;

  const CanvasFrame({
    super.key,
    required this.html,
    required this.controller,
    required this.onMessage,
  });

  @override
  State<CanvasFrame> createState() => _CanvasFrameState();
}

class _CanvasFrameState extends State<CanvasFrame> {
  /// Each frame registers its own view type. A shared type would keep the
  /// first frame's element and controller forever, so a frame that is rebuilt
  /// would talk to an iframe that is no longer on screen.
  static int _sequence = 0;

  late final String _viewType = 'collider-canvas-frame-${_sequence++}';

  JSFunction? _listener;

  @override
  void initState() {
    super.initState();

    _listener = ((web.MessageEvent e) {
      final data = e.data?.dartify();
      if (data is String && data.contains('"$_channel"')) widget.onMessage(data);
    }).toJS;
    web.window.addEventListener('message', _listener);

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final frame = web.HTMLIFrameElement()
        ..style.border = '0'
        ..style.width = '100%'
        ..style.height = '100%';
      // No allow-same-origin: the page runs on an origin of its own and can
      // never reach Collider's storage.
      frame.setAttribute('sandbox', 'allow-scripts');
      frame.setAttribute('referrerpolicy', 'no-referrer');
      frame.srcdoc = widget.html.toJS;

      widget.controller.attach((fn, args) async {
        final target = frame.contentWindow;
        if (target == null) return;
        target.postMessage(_encode(fn, args).toJS, '*'.toJS);
      });
      return frame;
    });
  }

  static String _encode(String fn, List<Object?> args) =>
      jsonEncode({'channel': _channel, 'fn': fn, 'args': args});

  @override
  void dispose() {
    widget.controller.detach();
    final l = _listener;
    if (l != null) web.window.removeEventListener('message', l);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
