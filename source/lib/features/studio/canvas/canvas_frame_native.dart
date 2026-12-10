// The canvas page on iOS / Android: the bundled HTML in a WebView
// (webview_flutter), fed the same calls as the web build and reading back the
// same messages.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'canvas_frame_controller.dart';

class CanvasFrame extends StatefulWidget {
  /// The page markup, loaded from the asset bundle.
  final String html;

  /// Handle the host uses to call into the page.
  final CanvasFrameController controller;

  /// Raw JSON message from the page: `{"type": ..., "payload": ...}`.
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
  late final WebViewController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFEEF0F4))
      ..addJavaScriptChannel('FlutterBridge', onMessageReceived: (m) => widget.onMessage(m.message))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _attach(),
          // The page is self-contained: it never navigates away.
          onNavigationRequest: (r) =>
              r.url.startsWith('about:') || r.url.startsWith('data:') ? NavigationDecision.navigate : NavigationDecision.prevent,
        ),
      )
      ..loadHtmlString(widget.html);
  }

  void _attach() {
    widget.controller.attach((fn, args) async {
      await _ctrl.runJavaScript(
        'window.ColliderCanvas && window.ColliderCanvas.call(${jsonEncode(fn)}, ${jsonEncode(args)});',
      );
    });
  }

  @override
  void dispose() {
    widget.controller.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _ctrl);
}
