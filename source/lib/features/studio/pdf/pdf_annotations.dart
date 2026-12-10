import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart' show PdfPoint;

import '../../../core/vision/vision_kit.dart';
import 'pdf_model.dart';

/// The editing tool the user has armed. Placement happens by tapping the page.
enum PdfToolMode { none, select, textBox, image, highlight, ink, note }

/// Draws the overlays for one page inside the page-sized Stack that pdfrx
/// hands us from `pageOverlaysBuilder`.
///
/// Everything is positioned in *normalised* terms derived from
/// [PdfPageGeometry], so overlays land in the right place at any zoom, and they
/// follow the page when it is rotated.
class PdfOverlayLayer extends StatelessWidget {
  final PdfPageGeometry geometry;
  final Rect pageRectInViewer;
  final PdfPageModel page;

  /// Ids of overlays the user has selected.
  final Set<String> selectedIds;

  final PdfToolMode mode;

  final void Function(PdfOverlay overlay) onSelect;
  final void Function(String overlayId, PdfBox box) onMove;
  final void Function(String overlayId) onDelete;
  final void Function(String overlayId) onEditText;
  final void Function(Offset pageSpacePoint) onPlace;

  /// The live text-edit region being previewed, drawn as a whiteout.
  final List<PdfTextEdit> textEdits;

  const PdfOverlayLayer({
    super.key,
    required this.geometry,
    required this.pageRectInViewer,
    required this.page,
    required this.selectedIds,
    required this.mode,
    required this.onSelect,
    required this.onMove,
    required this.onDelete,
    required this.onEditText,
    required this.onPlace,
    this.textEdits = const [],
  });

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];

    // Burned-in text edits read as white patches with the new words on top.
    for (final edit in textEdits) {
      final rect = geometry.toViewerRect(edit.box, pageRectInViewer);
      if (rect.isEmpty) continue;
      children.add(
        Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: Container(
              color: Colors.white,
              alignment: Alignment.topLeft,
              child: Text(
                edit.after,
                maxLines: 4,
                overflow: TextOverflow.clip,
                style: TextStyle(
                  fontSize: _pointsToViewer(edit.box.height * 0.72),
                  height: 1.15,
                  color: Colors.black,
                ),
              ),
            ),
          ),
        ),
      );
    }

    for (final o in page.overlays) {
      switch (o.kind) {
        case PdfOverlayKind.highlight:
          children.add(
            Positioned.fromRect(
              rect: geometry.toViewerRect(o.box, pageRectInViewer),
              child: IgnorePointer(
                child: ColoredBox(
                  color: _argb(o.color.argb).withValues(alpha: 0.45),
                ),
              ),
            ),
          );
        case PdfOverlayKind.ink:
          children.add(_InkStroke(
            points: o.ink ?? const [],
            geometry: geometry,
            pageRectInViewer: pageRectInViewer,
            color: _argb(o.color.argb),
            width: o.fontSize,
          ));
        case PdfOverlayKind.textBox:
          children.add(_SelectableBox(
            key: ValueKey(o.id),
            overlay: o,
            geometry: geometry,
            pageRectInViewer: pageRectInViewer,
            selected: selectedIds.contains(o.id),
            onSelect: () => onSelect(o),
            onMove: (box) => onMove(o.id, box),
            onDelete: () => onDelete(o.id),
            onEdit: o.kind == PdfOverlayKind.textBox ? () => onEditText(o.id) : null,
            child: _TextBoxPreview(overlay: o, geometry: geometry, pageRectInViewer: pageRectInViewer),
          ));
        case PdfOverlayKind.image:
          children.add(_SelectableBox(
            key: ValueKey(o.id),
            overlay: o,
            geometry: geometry,
            pageRectInViewer: pageRectInViewer,
            selected: selectedIds.contains(o.id),
            onSelect: () => onSelect(o),
            onMove: (box) => onMove(o.id, box),
            onDelete: () => onDelete(o.id),
            onEdit: null,
            child: _ImagePreview(overlay: o),
          ));
      }
    }

    // Placement crosshair for the armed tool.
    if (mode == PdfToolMode.textBox ||
        mode == PdfToolMode.image ||
        mode == PdfToolMode.highlight) {
      children.add(
        Positioned.fill(
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.topCenter,
              child: _PlacementHint(mode: mode),
            ),
          ),
        ),
      );
    }

    if (children.isEmpty) return const SizedBox.shrink();
    return Stack(clipBehavior: Clip.none, children: children);
  }

  double _pointsToViewer(double points) {
    final s = pageRectInViewer.width / geometry.displayedSize.width;
    return (points * s).clamp(6.0, 400.0);
  }
}

Color _argb(int argb) => Color(argb);

/// A box the user can drag, with a delete affordance once selected.
///
/// The drag runs on the box itself rather than through
/// `PdfOverlayInteractionRegion` because a region cannot pan; while a box is
/// being dragged the viewer underneath deliberately does not scroll, and the
/// rest of the page still pans and zooms normally.
class _SelectableBox extends StatefulWidget {
  final PdfOverlay overlay;
  final PdfPageGeometry geometry;
  final Rect pageRectInViewer;
  final bool selected;
  final VoidCallback onSelect;
  final void Function(PdfBox box) onMove;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;
  final Widget child;

  const _SelectableBox({
    super.key,
    required this.overlay,
    required this.geometry,
    required this.pageRectInViewer,
    required this.selected,
    required this.onSelect,
    required this.onMove,
    required this.onDelete,
    required this.onEdit,
    required this.child,
  });

  @override
  State<_SelectableBox> createState() => _SelectableBoxState();
}

class _SelectableBoxState extends State<_SelectableBox> {
  PdfBox? _dragStart;

  @override
  Widget build(BuildContext context) {
    final rect = widget.geometry.toViewerRect(widget.overlay.box, widget.pageRectInViewer);
    if (rect.isEmpty) return const SizedBox.shrink();

    return Positioned.fromRect(
      rect: rect,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSelect,
        onDoubleTap: widget.onEdit,
        onPanStart: (_) {
          widget.onSelect();
          // Freeze the box in *displayed* space for the duration of the drag,
          // then convert back to page space once, on the way out.
          _dragStart = widget.geometry.toDisplayedBox(widget.overlay.box);
        },
        onPanUpdate: (details) {
          final start = _dragStart;
          if (start == null) return;
          final scale = widget.pageRectInViewer.width /
              widget.geometry.displayedSize.width;
          if (scale <= 0) return;
          final moved = PdfBox(
            start.left + details.delta.dx / scale,
            start.top - details.delta.dy / scale,
            start.right + details.delta.dx / scale,
            start.bottom - details.delta.dy / scale,
          );
          setState(() {
            _dragStart = moved;
            widget.onMove(widget.geometry.fromDisplayedBox(moved));
          });
        },
        onPanEnd: (_) => _dragStart = null,
        onPanCancel: () => _dragStart = null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: widget.child),
            if (widget.selected) ...[
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: VColors.accentBlue, width: 1.2),
                  ),
                ),
              ),
              Positioned(
                right: -10,
                top: -10,
                child: _MiniButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Delete',
                  color: VColors.accentRed,
                  onTap: widget.onDelete,
                ),
              ),
              if (widget.onEdit != null)
                Positioned(
                  left: -10,
                  top: -10,
                  child: _MiniButton(
                    icon: Icons.edit_rounded,
                    tooltip: 'Edit text',
                    color: VColors.accentBlue,
                    onTap: widget.onEdit!,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _MiniButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: onTap,
      tooltip: tooltip,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, size: 12, color: VColors.textPrimary),
      ),
    );
  }
}

class _TextBoxPreview extends StatelessWidget {
  final PdfOverlay overlay;
  final PdfPageGeometry geometry;
  final Rect pageRectInViewer;

  const _TextBoxPreview({
    required this.overlay,
    required this.geometry,
    required this.pageRectInViewer,
  });

  @override
  Widget build(BuildContext context) {
    final scale = pageRectInViewer.width / geometry.displayedSize.width;
    final size = (overlay.fontSize * scale).clamp(6.0, 200.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: VColors.textPrimary.withValues(alpha: 0.06),
        border: Border.all(color: VColors.borderLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Text(
          overlay.text ?? '',
          style: TextStyle(
            fontSize: size,
            height: 1.2,
            color: _argb(overlay.color.argb),
            fontWeight: overlay.bold ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _ImagePreview extends StatelessWidget {
  final PdfOverlay overlay;
  const _ImagePreview({required this.overlay});

  @override
  Widget build(BuildContext context) {
    final data = overlay.image;
    if (data == null) {
      return const ColoredBox(
        color: VColors.fillCell,
        child: Center(
          child: Icon(Icons.broken_image_rounded, color: VColors.textTertiary, size: 16),
        ),
      );
    }
    return Image.memory(
      data.rgba,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const ColoredBox(
        color: VColors.fillCell,
        child: Center(
          child: Icon(Icons.broken_image_rounded, color: VColors.textTertiary, size: 16),
        ),
      ),
    );
  }
}

class _InkStroke extends StatelessWidget {
  final List<PdfPoint> points;
  final PdfPageGeometry geometry;
  final Rect pageRectInViewer;
  final Color color;
  final double width;

  const _InkStroke({
    required this.points,
    required this.geometry,
    required this.pageRectInViewer,
    required this.color,
    required this.width,
  });

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return const SizedBox.shrink();
    final scale = pageRectInViewer.width / geometry.displayedSize.width;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final p = geometry.toDisplayed(points[i].x, points[i].y);
      final x = pageRectInViewer.left + p.x * scale;
      final y = pageRectInViewer.top + (geometry.displayedSize.height - p.y) * scale;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(painter: _StrokePainter(path, color, (width * scale).clamp(1.0, 24.0))),
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  final Path path;
  final Color color;
  final double width;
  const _StrokePainter(this.path, this.color, this.width);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StrokePainter old) =>
      old.path != path || old.color != color || old.width != width;
}

class _PlacementHint extends StatelessWidget {
  final PdfToolMode mode;
  const _PlacementHint({required this.mode});

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (mode) {
      PdfToolMode.textBox => ('Tap the page to add a text box', Icons.text_fields_rounded),
      PdfToolMode.image => ('Tap the page to place the image', Icons.image_rounded),
      PdfToolMode.highlight => ('Tap the page to place a highlight', Icons.border_color_rounded),
      _ => ('', Icons.add),
    };
    return Padding(
      padding: const EdgeInsets.only(top: VSpace.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: VColors.glassDark,
          borderRadius: BorderRadius.circular(VRadius.full),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: VSpace.xxs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: VColors.textSecondary),
              const SizedBox(width: VSpace.xxs),
              Text(label, style: VType.caption()),
            ],
          ),
        ),
      ),
    );
  }
}
