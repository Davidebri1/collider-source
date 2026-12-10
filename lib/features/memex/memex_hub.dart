import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/mavis_controls.dart';
import '../../core/theme/mavis_markdown.dart';
import '../../core/theme/mavis_theme.dart';
import '../../core/theme/mavis_window.dart';
import '../../core/vision/vision_kit.dart';
import 'memex_store.dart';

enum HubSection { timeline, memory, knowledge, insight, agent }

/// Smart Gen: the hub.
///
/// This is the Memex shape — a local-first journal with a timeline, memories,
/// knowledge, insight and an agent that watches what you say — built as a
/// window inside Mavis. It is not a copy of memex-lab/memex: that project is
/// GPL-3.0 and 233k lines of mobile-only code (drift, sherpa_onnx, ML Kit,
/// health, pedometer), so the parts that matter here are reimplemented
/// against this app's own stores and windows.
class MemexHubWindow extends StatefulWidget {
  const MemexHubWindow({
    super.key,
    required this.onClose,
    this.onOpenDocs,
    this.onOpenBoards,
    this.onOpenGallery,
  });

  final VoidCallback onClose;
  final VoidCallback? onOpenDocs;
  final VoidCallback? onOpenBoards;
  final VoidCallback? onOpenGallery;

  @override
  State<MemexHubWindow> createState() => _MemexHubWindowState();
}

class _MemexHubWindowState extends State<MemexHubWindow> {
  HubSection _section = HubSection.timeline;
  final TextEditingController _composer = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    MemexStore.instance.load().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (text.isEmpty) return;
    _composer.clear();
    await MemexStore.instance.add(text, source: 'hub');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return MavisWindow(
      title: 'Smart Gen',
      subtitle: 'Hub',
      onClose: widget.onClose,
      actions: <Widget>[
        if (widget.onOpenBoards != null)
          MavisGlassButton(label: 'Boards', icon: Icons.view_kanban_outlined, compact: true, onPressed: widget.onOpenBoards),
        if (widget.onOpenDocs != null)
          MavisGlassButton(label: 'Docs', icon: Icons.description_outlined, compact: true, onPressed: widget.onOpenDocs),
      ],
      child: _loading
          ? Center(child: MavisActivity(radius: 12))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: MavisSegmented<HubSection>(
                    value: _section,
                    onChanged: (s) => setState(() => _section = s),
                    segments: const <HubSection, String>{
                      HubSection.timeline: 'Timeline',
                      HubSection.memory: 'Memory',
                      HubSection.knowledge: 'Knowledge',
                      HubSection.insight: 'Insight',
                      HubSection.agent: 'Agent',
                    },
                  ),
                ),
                SizedBox(height: t.spaceSm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: MavisField(
                        controller: _composer,
                        placeholder: 'Write something to keep…',
                        maxLines: 3,
                        minLines: 1,
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    SizedBox(width: t.spaceXs),
                    MavisGlassButton(label: 'Keep', icon: Icons.add_rounded, tone: MavisButtonTone.prominent, onPressed: _send),
                  ],
                ),
                SizedBox(height: t.spaceSm),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: MavisMotion.base,
                    switchInCurve: MavisMotion.glide,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(key: ValueKey<HubSection>(_section), child: _sectionView()),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionView() {
    switch (_section) {
      case HubSection.timeline:
        return _entries(MemexStore.instance.entries.value, empty: 'Nothing kept yet.');
      case HubSection.memory:
        return _entries(MemexStore.instance.memories, empty: 'No memories yet. Pin an entry or write one that starts with “remember”.');
      case HubSection.knowledge:
        return _entries(MemexStore.instance.byKind(MemexKind.knowledge), empty: 'No knowledge threads yet. Ask a question on the home screen and the agent will offer to keep it.', markdown: true);
      case HubSection.insight:
        return _insight();
      case HubSection.agent:
        return _agent();
    }
  }

  Widget _entries(List<MemexEntry> entries, {required String empty, bool markdown = false}) {
    final t = context.mavis;
    if (entries.isEmpty) {
      return Center(child: Text(empty, textAlign: TextAlign.center, style: t.callout.copyWith(color: t.textMuted)));
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        return Padding(
          padding: EdgeInsets.only(bottom: t.spaceXs),
          child: _EntryTile(entry: e, markdown: markdown)
              .animate(delay: (i * 35).ms)
              .fadeIn(duration: MavisMotion.base, curve: MavisMotion.glide)
              .slideY(begin: 0.05, duration: MavisMotion.base, curve: MavisMotion.glide),
        );
      },
    );
  }

  Widget _insight() {
    final t = context.mavis;
    return ValueListenableBuilder<List<MemexEntry>>(
      valueListenable: MemexStore.instance.entries,
      builder: (context, _, __) => SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          child: MavisGlassPanel(
          radius: t.radiusMd,
          tint: t.glass,
            padding: EdgeInsets.all(t.spaceMd),
            child: MavisMarkdown(MemexStore.instance.insightMarkdown()),
          ),
        ),
      ),
    );
  }

  Widget _agent() {
    final t = context.mavis;
    return ValueListenableBuilder<List<MemexOpportunity>>(
      valueListenable: MemexStore.instance.opportunities,
      builder: (context, opportunities, _) {
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            MavisSectionLabel('Suggestions'),
            if (opportunities.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.spaceLg),
                child: Text(
                  'Nothing waiting. The agent reads every message you send on the home screen and offers to keep what looks worth keeping.',
                  textAlign: TextAlign.center,
                  style: t.callout.copyWith(color: t.textMuted),
                ),
              ),
            for (final o in opportunities)
              Padding(
                padding: EdgeInsets.only(bottom: t.spaceXs),
                child: _OpportunityTile(opportunity: o),
              ),
            SizedBox(height: t.spaceMd),
            MavisSectionLabel('Activity'),
            ValueListenableBuilder<List<String>>(
              valueListenable: MemexStore.instance.activity,
              builder: (context, lines, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (lines.isEmpty) Text('Nothing yet.', style: t.caption.copyWith(color: t.textMuted)),
                  for (final line in lines.take(12))
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 2),
                      child: Text(line, style: t.caption.copyWith(color: t.textMuted)),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, this.markdown = false});

  final MemexEntry entry;
  final bool markdown;

  static String _ago(DateTime time) {
    final d = DateTime.now().difference(time);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays == 1) return 'Yesterday';
    return '${d.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return MavisGlassPanel(
      radius: t.radiusMd,
      tint: t.fill,
      blurSigma: t.blurLight,
      shadow: VElev.e2,
      padding: EdgeInsets.all(t.spaceSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: switch (entry.kind) {
                    MemexKind.memory => t.violet.withValues(alpha: 0.22),
                    MemexKind.knowledge => t.cyan.withValues(alpha: 0.22),
                    MemexKind.insight => t.warning.withValues(alpha: 0.22),
                    MemexKind.note => t.fillActive,
                  },
                ),
                child: Text(memexKindLabel(entry.kind), style: t.caption.copyWith(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Text('${_ago(entry.createdAt)} · ${entry.source}', style: t.caption.copyWith(color: t.textMuted)),
              const Spacer(),
              MavisGlassIconButton(
                icon: entry.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                size: 28,
                tooltip: entry.pinned ? 'Unpin' : 'Pin',
                onPressed: () => MemexStore.instance.togglePin(entry.id),
              ),
              const SizedBox(width: 6),
              MavisGlassIconButton(
                icon: Icons.delete_outline_rounded,
                size: 28,
                tooltip: 'Remove',
                tone: MavisButtonTone.destructive,
                onPressed: () => MemexStore.instance.remove(entry.id),
              ),
            ],
          ),
          SizedBox(height: t.spaceXs),
          if (markdown) MavisMarkdown(entry.text) else SelectableText(entry.text, style: t.body),
          if (entry.tags.isNotEmpty) ...[
            SizedBox(height: t.spaceXs),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final tag in entry.tags) Text('#$tag', style: t.caption.copyWith(color: t.cyan))],
            ),
          ],
        ],
      ),
    );
  }
}

class _OpportunityTile extends StatelessWidget {
  const _OpportunityTile({required this.opportunity});

  final MemexOpportunity opportunity;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return MavisGlassPanel(
      radius: t.radiusMd,
      tint: t.fill,
      blurSigma: t.blurLight,
      shadow: VElev.e2,
      padding: EdgeInsets.all(t.spaceSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(opportunity.suggestion, style: t.callout.copyWith(fontWeight: FontWeight.w600)),
          SizedBox(height: t.spaceXs),
          Text('“${opportunity.excerpt}”', style: t.caption.copyWith(color: t.textMuted)),
          SizedBox(height: t.spaceXs),
          Row(
            children: [
              Text('from ${opportunity.source}', style: t.caption.copyWith(color: t.textMuted)),
              const Spacer(),
              MavisGlassButton(label: 'Keep', compact: true, tone: MavisButtonTone.prominent, onPressed: () => MemexStore.instance.accept(opportunity)),
              const SizedBox(width: 6),
              MavisGlassButton(label: 'Dismiss', compact: true, tone: MavisButtonTone.plain, onPressed: () => MemexStore.instance.dismiss(opportunity.id)),
            ],
          ),
        ],
      ),
    );
  }
}
