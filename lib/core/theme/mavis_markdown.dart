import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:url_launcher/url_launcher.dart';

import 'app_font.dart';
import 'mavis_theme.dart';

/// Markdown, rendered by gpt_markdown, themed by Mavis.
///
/// gpt_markdown builds on the `material_ui` package (Flutter 3.50 moved
/// Material out of the SDK), while this app is on the SDK's Material. The two
/// are separate type families, so the markdown gets its own small theme scope
/// instead of being mixed into the app's ThemeData.
class MavisMarkdown extends StatelessWidget {
  const MavisMarkdown(this.data, {super.key, this.onLinkTap});

  final String data;
  final void Function(String url)? onLinkTap;

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return mui.Theme(
      data: mui.ThemeData(
        brightness: Brightness.dark,
        fontFamily: kAppFont,
        colorScheme: mui.ColorScheme.dark(primary: t.accent, surface: t.glass, onSurface: t.textPrimary),
        textTheme: mui.ThemeData.dark().textTheme.apply(fontFamily: kAppFont, bodyColor: t.textPrimary, displayColor: t.textPrimary),
      ),
      child: GptMarkdown(
        data,
        // Nothing here streams: the text is whole when it is handed over.
        // GptMarkdown defaults isStreaming to true, which keeps a reveal
        // ticker and an arrival timer alive for finished content.
        isStreaming: false,
        style: t.body.copyWith(color: t.textPrimary),
        onLinkTap: (url, title) {
          onLinkTap?.call(url);
          _open(url);
        },
      ),
    );
  }
}
