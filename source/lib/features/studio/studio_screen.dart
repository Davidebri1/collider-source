import 'package:flutter/material.dart';

import '../../core/vision/vision_kit.dart';
import 'canvas/canvas_module.dart';
import 'docs/docs_module.dart';
import 'pdf/pdf_module.dart';
import 'sheets/sheets_module.dart';
import 'studio_module.dart';

/// Studio: the container that houses the document products.
///
/// The selector is a light overlay, not a page — consistent with the kit's
/// overlay law (a pause menu is small, temporary, content-hugging). Tapping a
/// module swaps the surface in place, keeping each module's state alive.
class StudioScreen extends StatefulWidget {
  final VoidCallback onClose;

  /// The module currently open, owned by the host so the app's side rail can
  /// drive it. Null means the selector is showing.
  final StudioModule? activeModule;

  /// Fires when the selector or the in-module back arrow changes the open
  /// module, so the host can keep its rail in sync.
  final ValueChanged<StudioModule?> onModuleChanged;

  const StudioScreen({
    super.key,
    required this.onClose,
    required this.onModuleChanged,
    this.activeModule,
  });

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  /// Built once each, then kept alive so switching modules preserves an open
  /// document.
  final _docsKey = GlobalKey();
  final _pdfKey = GlobalKey();
  final _sheetsKey = GlobalKey();
  final _canvasKey = GlobalKey();

  GlobalKey _keyFor(StudioModule m) => switch (m) {
        StudioModule.docs => _docsKey,
        StudioModule.pdf => _pdfKey,
        StudioModule.sheets => _sheetsKey,
        StudioModule.canvas => _canvasKey,
      };

  StudioProduct _productFor(StudioModule m) => switch (m) {
        StudioModule.docs => DocsModule(),
        StudioModule.pdf => PdfModule(),
        StudioModule.sheets => SheetsModule(),
        StudioModule.canvas => CanvasModule(),
      };

  // The host owns which module is open; this widget only reports changes.
  StudioModule? get _open => widget.activeModule;

  void _openModule(StudioModule m) {
    widget.onModuleChanged(m);
    setState(() {});
  }

  void _backToSelector() {
    widget.onModuleChanged(null);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 768;

    return Stack(
      children: [
        // One shared scrim for the whole Studio, exactly like the other
        // durable work surfaces (Smart Gen / Market / Files).
        const Positioned.fill(child: VScrim()),

        // The active module, inset like every other Collider surface so the
        // wallpaper stays visible at the edges. Nothing is full-bleed — the
        // narrow layout used to sit at 0/0/0/78, which read as a full-screen
        // app rather than a floating panel.
        Positioned(
          left: isMobile ? 10 : 24,
          right: isMobile ? 10 : 24,
          top: isMobile ? 10 : 24,
          bottom: isMobile ? 78 : 24,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(VRadius.card),
            child: _OpenModuleSurface(
              module: _open,
              keyFor: _keyFor,
              productFor: _productFor,
              onBack: _backToSelector,
              onClose: widget.onClose,
            ),
          ),
        ),

        // Selector overlay, summoned when no module is open.
        if (_open == null)
          Positioned.fill(child: _StudioSelector(onPick: _openModule, onClose: widget.onClose)),
      ],
    );
  }
}

/// Keeps each module's widget alive across switches by giving every module a
/// stable GlobalKey and building all three offstage.
class _OpenModuleSurface extends StatelessWidget {
  final StudioModule? module;
  final GlobalKey Function(StudioModule) keyFor;
  final StudioProduct Function(StudioModule) productFor;
  final VoidCallback onBack;
  final VoidCallback onClose;

  const _OpenModuleSurface({
    required this.module,
    required this.keyFor,
    required this.productFor,
    required this.onBack,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        for (final m in StudioModule.values)
          Offstage(
            // Keep the tree alive (state preserved) but only paint the active one.
            offstage: module != m,
            child: KeyedSubtree(
              key: keyFor(m),
              child: _ModuleFrame(
                module: m,
                product: productFor(m),
                active: module == m,
                onBack: onBack,
                onClose: onClose,
              ),
            ),
          ),
      ],
    );
  }
}

/// The shared chrome around a module: a window bar with a back arrow, the
/// module name, and the module's own menu (supplied by the module itself).
class _ModuleFrame extends StatelessWidget {
  final StudioModule module;
  final StudioProduct product;
  final bool active;
  final VoidCallback onBack;
  final VoidCallback onClose;

  const _ModuleFrame({
    required this.module,
    required this.product,
    required this.active,
    required this.onBack,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return VGlass(
      material: VMaterial.work,
      radius: VRadius.card,
      child: Column(
        children: [
          _ModuleBar(module: module, product: product, onBack: onBack, onClose: onClose),
          Expanded(child: product.buildSurface(context)),
        ],
      ),
    );
  }
}

class _ModuleBar extends StatelessWidget {
  final StudioModule module;
  final StudioProduct product;
  final VoidCallback onBack;
  final VoidCallback onClose;

  const _ModuleBar({
    required this.module,
    required this.product,
    required this.onBack,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.sm, VSpace.sm, VSpace.xs),
      child: Row(
        children: [
          VCircleButton(icon: Icons.arrow_back_rounded, tooltip: 'Back to Studio', onTap: onBack),
          const SizedBox(width: VSpace.sm),
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: module.colors),
            ),
            child: Icon(module.icon, size: 15, color: Colors.white),
          ),
          const SizedBox(width: VSpace.xs),
          Text(module.label, style: VType.title2()),
          const Spacer(),
          const SizedBox(width: VSpace.xs),
          VCircleButton(icon: Icons.close_rounded, tooltip: 'Close Studio', floating: true, onTap: onClose),
        ],
      ),
    );
  }
}

/// The "choose your product" selector. Floats over the dimmed app, one
/// column of product cards, nothing full-bleed.
class _StudioSelector extends StatelessWidget {
  final void Function(StudioModule) onPick;
  final VoidCallback onClose;

  const _StudioSelector({required this.onPick, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Click-away closes (the scrim already blurs the app behind).
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
          ),
        ),
        Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 768 ? 380 : 560),
              child: Padding(
                padding: const EdgeInsets.all(VSpace.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Studio', style: VType.display()),
                    const SizedBox(height: VSpace.xxs),
                    Text('Choose a document workspace', style: VType.footnote()),
                    const SizedBox(height: VSpace.lg),
                    for (final m in StudioModule.values) ...[
                      _ProductCard(module: m, onTap: () => onPick(m)),
                      const SizedBox(height: VSpace.sm),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: VSpace.md,
          right: VSpace.md,
          child: SafeArea(child: VCircleButton(icon: Icons.close_rounded, tooltip: 'Close Studio', floating: true, onTap: onClose)),
        ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  final StudioModule module;
  final VoidCallback onTap;

  const _ProductCard({required this.module, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: onTap,
      tooltip: module.label,
      child: VGlass(
        material: VMaterial.elevated,
        radius: VRadius.card,
        padding: const EdgeInsets.all(VSpace.md),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: module.colors),
                boxShadow: VShadow.subtle,
              ),
              child: Icon(module.icon, color: Colors.white, size: 28),
            ),
            const SizedBox(width: VSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(module.label, style: VType.title2()),
                  const SizedBox(height: 2),
                  Text(module.tagline, style: VType.caption()),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: VColors.textTertiary),
          ],
        ),
      ),
    );
  }
}