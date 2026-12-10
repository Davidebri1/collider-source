import 'dart:async';

import 'package:flutter/material.dart';
import 'package:memex/config/app_flavor.dart';
import 'package:memex/config/dependencies.dart';
import 'package:memex/main.dart'
    show MemexApp, RootShell, rootNavigatorKey, rootShellKey;
import 'package:memex/routing/router.dart' show createAppRouter;
import 'package:memex/ui/core/themes/bundled_google_fonts.dart';
import 'package:memex/utils/logger.dart';
import 'package:memex/utils/user_storage.dart';
import 'package:provider/provider.dart';

/// Smart Gen is the full memex app (third_party/memex, GPL-3.0), hosted whole
/// as a durable pane surface. The pane bootstraps memex's runtime once —
/// bundled fonts, flavor, logger, localization — and then embeds memex's own
/// app shell ([MemexApp]) with its real router, theme, phone-width frame and
/// messenger, so every memex screen behaves exactly as it does standalone:
/// its GoRouter-backed destinations (memory, persona chat, calendar) work,
/// and its dialogs stay inside the pane instead of covering the host.
///
/// The host's old Smart Gen parameters are accepted and carried, so the host
/// app's call sites keep their existing shape. memex brings its own
/// navigation, so those parameters no longer drive the pane's contents.
///
/// The app's lifecycle services that belong to a standalone phone app
/// (workmanager background workers, the quick-action bridge, the local asset
/// server) are deliberately not started from here; the pane is hosted inside
/// an app that is already running.
///
/// There is no floating close control: the host's Home dock is always visible
/// beneath the pane and is the one-tap way back, so nothing overlays memex's
/// own header controls.
class SmartGenMemexPane extends StatefulWidget {
  const SmartGenMemexPane({
    super.key,
    this.onClose,
    this.viewMode = 'boards',
    this.onViewModeChanged,
    this.newCardTrigger = 0,
    this.newCardTriggerNotifier,
    this.embedded = false,
    this.isPro = false,
    this.isElite = false,
    this.externalSearchQuery = '',
    this.externalHighlightCardId,
    this.searchQuery,
  });

  final VoidCallback? onClose;
  final String viewMode;
  final ValueChanged<String>? onViewModeChanged;
  final int newCardTrigger;
  final ValueNotifier<int>? newCardTriggerNotifier;
  final bool embedded;
  final bool isPro;
  final bool isElite;
  final String externalSearchQuery;
  final String? externalHighlightCardId;
  final String? searchQuery;

  @override
  State<SmartGenMemexPane> createState() => _SmartGenMemexPaneState();
}

class _SmartGenMemexPaneState extends State<SmartGenMemexPane> {
  static bool _bootstrapped = false;

  _PanePhase _phase = _PanePhase.loading;
  String _errorDetail = '';

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    try {
      if (!_bootstrapped) {
        configureBundledGoogleFonts();
        AppFlavor.init('global');
        await setupLogger();
        await UserStorage.initL10n();
        _bootstrapped = true;
      }
      if (mounted) setState(() => _phase = _PanePhase.ready);
    } catch (e) {
      if (mounted) {
        setState(() {
          _phase = _PanePhase.error;
          _errorDetail = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return switch (_phase) {
      _PanePhase.loading => const _PaneLoading(),
      _PanePhase.error => _PaneIssue(
          detail: _errorDetail,
          onRetry: () {
            setState(() => _phase = _PanePhase.loading);
            unawaited(_bootstrap());
          },
        ),
      _PanePhase.ready => MultiProvider(
          providers: dependencyProviders,
          child: MemexApp(
            router: createAppRouter(
              rootNavigatorKey,
              () => RootShell(key: rootShellKey),
            ),
          ),
        ),
    };
  }
}

enum _PanePhase { loading, ready, error }

class _PaneLoading extends StatelessWidget {
  const _PaneLoading();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF07080B),
      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}

class _PaneIssue extends StatelessWidget {
  final String detail;
  final VoidCallback onRetry;

  const _PaneIssue({required this.detail, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF07080B),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 64),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Smart Gen could not start',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              detail,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.5,
                color: Color(0x99FFFFFF),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
