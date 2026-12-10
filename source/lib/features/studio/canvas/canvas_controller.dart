import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/vision/vision_kit.dart';
import '../shared/studio_intake.dart';
import '../shared/studio_product.dart';
import '../shared/studio_session.dart';
import 'canvas_export.dart';
import 'canvas_frame.dart';
import 'canvas_frame_controller.dart';
import 'canvas_module.dart';
import 'canvas_session.dart';

/// The Studio "Canvas" surface.
///
/// The drawing itself lives in a web page (a vendored Fabric.js canvas). This
/// widget owns the Studio side of it: the document, the toolbar, the file
/// intake and the save/share path. The page talks back over one protocol:
/// it reports `changed` with the document, and answers `exportPng` with a
/// `png` message carrying the rendered image.
class CanvasController extends StatefulWidget {
  const CanvasController({super.key});

  @override
  State<CanvasController> createState() => _CanvasControllerState();
}

class _CanvasControllerState extends State<CanvasController> {
  final CanvasSession _session = CanvasSession();
  final CanvasFrameController _frame = CanvasFrameController();

  String? _html;
  String _tool = 'select';
  String _colour = '#12151b';
  String _status = '';
  bool _ready = false;

  /// True once the user has a drawing open. The page is only mounted then,
  /// so the app does not carry a webview until it is needed.
  bool _started = false;

  /// Calls made before the page was ready, replayed when it is.
  final List<(String, List<Object?>)> _pending = [];

  /// Set while a render is on its way back from the page.
  bool _shareAfterRender = false;

  /// Ink colours on the tool strip.
  static const _colours = <String>[
    '#12151b',
    '#2f6bff',
    '#c0392b',
    '#0f9d58',
    '#f2b705',
  ];

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    rootBundle.loadString('assets/html/canvas.html').then((html) {
      if (!mounted) return;
      setState(() => _html = html);
    }).catchError((_) {
      if (mounted) setState(() => _status = 'The canvas page could not be loaded.');
    });
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    unawaited(_session.disposeSession());
    super.dispose();
  }

  // ---- page protocol -----------------------------------------------------

  void _onPageMessage(String raw) {
    Map<String, dynamic>? msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>?;
    } catch (_) {
      return;
    }
    if (msg == null) return;
    final type = msg['type'];
    final payload = msg['payload'];

    if (type == 'ready') {
      _ready = true;
      final pending = List.of(_pending);
      _pending.clear();
      for (final p in pending) {
        _frame.call(p.$1, p.$2);
      }
    } else if (type == 'changed') {
      final doc = payload is Map ? payload['doc'] : null;
      if (doc is String && doc.isNotEmpty) _session.update(doc);
    } else if (type == 'tool') {
      // The page reports the tool it is actually on, so the toolbar never
      // shows a tool the sheet is not using.
      final tool = payload is Map ? payload['tool'] : null;
      if (tool is String && tool != _tool) setState(() => _tool = tool);
    } else if (type == 'png') {
      final data = payload is Map ? payload['data'] : null;
      if (data is String) _onRendered(data);
    }
  }

  /// Run a page call, or hold it until the page says it is ready.
  void _run(String fn, [List<Object?> args = const []]) {
    if (_ready) {
      _frame.call(fn, args);
    } else {
      _pending.add((fn, args));
    }
  }

  // ---- actions -----------------------------------------------------------

  Future<void> _newDrawing() async {
    _started = true;
    _session.startBlank();
    _run('clear');
    if (mounted) setState(() => _status = '');
  }

  Future<void> _openFile() async {
    final file = await StudioProductModule.openFile(context, canvasAcceptedExtensions);
    if (file == null) return;
    _started = true;
    final ext = file.extension.toLowerCase();
    if (ext == 'json') {
      final text = utf8.decode(file.bytes, allowMalformed: true);
      _session.adopt(file, text);
      _run('load', [text]);
    } else if (ext == 'svg') {
      final text = utf8.decode(file.bytes, allowMalformed: true);
      _session.adopt(file, null);
      _run('loadSvg', [text]);
    } else {
      // An image lands on the sheet as a picture.
      _session.adopt(file, null);
      _run('addImage', [_dataUrl(file)]);
    }
    if (mounted) setState(() {});
  }

  void _setTool(String tool) {
    if (tool == 'select' || tool == 'pen') {
      setState(() => _tool = tool);
      _run('tool', [tool]);
    } else {
      // A shape lands on the sheet as a one-shot action. The page returns to
      // the select tool so the new shape can be moved straight away, so the
      // toolbar goes back to select too -- otherwise the highlighted button
      // would not match what the sheet is doing.
      _run('addShape', [tool]);
      if (_tool != 'select') setState(() => _tool = 'select');
    }
  }

  void _setColour(String hex) {
    setState(() => _colour = hex);
    _run('color', [hex]);
  }

  Future<void> _savePng({bool share = false}) async {
    _shareAfterRender = share;
    setState(() => _status = 'Rendering...');
    _run('exportPng', [2]);
  }

  Future<void> _saveDrawing() async {
    final doc = _session.document;
    if (doc == null) {
      setState(() => _status = 'Nothing to save yet.');
      return;
    }
    try {
      final bytes = Uint8List.fromList(utf8.encode(doc));
      final name = _fileNameFor('drawing.json');
      final saved = await CanvasExport.save(bytes, name);
      _session.markSaved(bytes, name: saved);
      if (mounted) setState(() => _status = 'Saved $saved');
    } catch (e) {
      if (mounted) setState(() => _status = 'Could not save the drawing.');
    }
  }

  /// The page answered with a rendered PNG.
  Future<void> _onRendered(String dataUrl) async {
    final bytes = _decodeDataUrl(dataUrl);
    if (bytes.isEmpty) {
      if (mounted) setState(() => _status = 'The sheet could not be rendered.');
      return;
    }
    _session.setPng(bytes);
    try {
      final name = _fileNameFor('png');
      if (_shareAfterRender) {
        await CanvasExport.share(bytes, name);
        if (mounted) setState(() => _status = 'Shared $name');
      } else {
        final saved = await CanvasExport.save(bytes, name);
        _session.markSaved(bytes, name: saved);
        if (mounted) setState(() => _status = 'Saved $saved');
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'The sheet could not be saved.');
    } finally {
      _shareAfterRender = false;
    }
  }

  Future<void> _openMenu() async {
    await showDialog<void>(
      context: context,
      barrierColor: VOverlay.scrim,
      builder: (ctx) => Center(
        child: VGlass(
          material: VMaterial.modal,
          radius: VRadius.card,
          padding: const EdgeInsets.all(VSpace.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MenuButton(icon: Icons.add_rounded, label: 'New drawing', onTap: () {
                Navigator.pop(ctx);
                _newDrawing();
              }),
              _MenuButton(icon: Icons.folder_open_rounded, label: 'Open file', onTap: () {
                Navigator.pop(ctx);
                _openFile();
              }),
              _MenuButton(icon: Icons.image_rounded, label: 'Save PNG', onTap: () {
                Navigator.pop(ctx);
                _savePng();
              }),
              _MenuButton(icon: Icons.data_object_rounded, label: 'Save drawing', onTap: () {
                Navigator.pop(ctx);
                _saveDrawing();
              }),
              _MenuButton(icon: Icons.ios_share_rounded, label: 'Share PNG', onTap: () {
                Navigator.pop(ctx);
                _savePng(share: true);
              }),
              _MenuButton(icon: Icons.delete_sweep_rounded, label: 'Clear sheet', onTap: () {
                Navigator.pop(ctx);
                _run('clear');
              }),
            ],
          ),
        ),
      ),
    );
  }

  String _fileNameFor(String suffix) {
    final raw = _session.fileName ?? 'Untitled';
    final stem = raw.contains('.') ? raw.substring(0, raw.lastIndexOf('.')) : raw;
    final safe = stem.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '_').trim();
    return '${safe.isEmpty ? 'Untitled' : safe}.$suffix';
  }

  static String _dataUrl(StudioFile file) {
    final mime = switch (file.extension.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'svg' => 'image/svg+xml',
      _ => 'image/png',
    };
    return 'data:$mime;base64,${base64Encode(file.bytes)}';
  }

  static Uint8List _decodeDataUrl(String url) {
    final comma = url.indexOf(',');
    if (comma < 0) return Uint8List(0);
    try {
      return base64Decode(url.substring(comma + 1));
    } catch (_) {
      return Uint8List(0);
    }
  }

  // ---- surface -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (!_started && _session.kind == SessionKind.empty) return _emptyState();
    return Stack(
      children: [
        Positioned.fill(child: _sheet()),
        // The tools float under the module bar, not along the bottom edge:
        // the app's own navigation sits at the bottom of the screen and would
        // sit on top of them.
        Positioned(left: 0, right: 0, top: VSpace.sm, child: Center(child: _toolStrip())),
        Positioned(right: VSpace.sm, top: VSpace.sm, child: _sideCluster()),
        if (_status.isNotEmpty)
          Positioned(left: VSpace.sm, bottom: VSpace.md, child: _statusChip()),
      ],
    );
  }

  Widget _sheet() {
    final html = _html;
    if (html == null) {
      return const ColoredBox(
        color: Color(0xFFEEF0F4),
        child: Center(
          child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: VColors.textSecondary)),
        ),
      );
    }
    return CanvasFrame(html: html, controller: _frame, onMessage: _onPageMessage);
  }

  Widget _toolStrip() {
    const tools = <(IconData, String)>[
      (Icons.near_me_outlined, 'select'),
      (Icons.edit_rounded, 'pen'),
      (Icons.crop_square_rounded, 'rect'),
      (Icons.circle_outlined, 'ellipse'),
      (Icons.show_chart_rounded, 'line'),
      (Icons.title_rounded, 'text'),
    ];
    return VGlass(
      material: VMaterial.work,
      radius: VRadius.full,
      padding: const EdgeInsets.symmetric(horizontal: VSpace.xs, vertical: VSpace.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in tools)
            _ToolButton(icon: t.$1, tooltip: t.$2, active: _tool == t.$2, onTap: () => _setTool(t.$2)),
        ],
      ),
    );
  }

  Widget _sideCluster() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        VGlass(
          material: VMaterial.work,
          radius: VRadius.lg,
          padding: const EdgeInsets.all(VSpace.xs),
          child: Column(
            children: [
              for (final c in _colours)
                GestureDetector(
                  onTap: () => _setColour(c),
                  child: Container(
                    width: 20,
                    height: 20,
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(int.parse('FF${c.substring(1)}', radix: 16)),
                      border: Border.all(
                        color: _colour == c ? VColors.textPrimary : VColors.borderLight,
                        width: _colour == c ? 2 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: VSpace.xs),
        VGlass(
          material: VMaterial.work,
          radius: VRadius.lg,
          padding: const EdgeInsets.all(VSpace.xs),
          child: Column(
            children: [
              _ToolButton(icon: Icons.undo_rounded, tooltip: 'Undo', onTap: () => _run('undo')),
              _ToolButton(icon: Icons.redo_rounded, tooltip: 'Redo', onTap: () => _run('redo')),
              _ToolButton(icon: Icons.more_horiz_rounded, tooltip: 'More', onTap: _openMenu),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusChip() {
    return VGlass(
      material: VMaterial.work,
      radius: VRadius.full,
      padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: VSpace.xs),
      child: Text(_status, style: VType.caption()),
    );
  }

  Widget _emptyState() {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: VGlass(
            material: VMaterial.prompt,
            radius: VRadius.card,
            padding: const EdgeInsets.all(VSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFC4B5FD), Color(0xFF6D28D9)],
                    ),
                  ),
                  child: const Icon(Icons.draw_rounded, color: Colors.white, size: 30),
                ),
                const SizedBox(height: VSpace.lg),
                Text('Open or create a drawing', style: VType.title2(), textAlign: TextAlign.center),
                const SizedBox(height: VSpace.xs),
                Text(
                  'Sketch on a sheet, or open a saved drawing, an image or an .svg to keep working on it.',
                  style: VType.footnote(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: VSpace.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: VSpace.sm,
                  runSpacing: VSpace.sm,
                  children: [
                    VButton(
                      label: 'Open file',
                      icon: Icons.folder_open_rounded,
                      variant: VButtonVariant.primary,
                      onTap: _openFile,
                    ),
                    VButton(
                      label: 'New drawing',
                      icon: Icons.add_rounded,
                      onTap: _newDrawing,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One tool on the strip.
class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: onTap,
      tooltip: tooltip,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: active ? VColors.accentBlue : VColors.fillCell,
          borderRadius: BorderRadius.circular(VRadius.sm),
        ),
        child: Icon(icon, size: 18, color: active ? Colors.white : VColors.textSecondary),
      ),
    );
  }
}

/// One row in the sheet menu.
class _MenuButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MenuButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: onTap,
      tooltip: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: VSpace.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: VColors.textSecondary),
            const SizedBox(width: VSpace.sm),
            Text(label, style: VType.body()),
          ],
        ),
      ),
    );
  }
}
