import 'package:flutter/material.dart';

import '../../../core/vision/vision_kit.dart';
import 'docs_spell_check.dart';
import 'docs_ui.dart';

/// Spell review, opened from Writing assists.
Future<void> showDocsSpellSheet(BuildContext context, DocsSpellChecker spell) {
  return showDocsSheet<void>(
    context: context,
    maxWidth: 400,
    child: _DocsSpellSheet(spell: spell),
  );
}

class _DocsSpellSheet extends StatefulWidget {
  const _DocsSpellSheet({required this.spell});

  final DocsSpellChecker spell;

  @override
  State<_DocsSpellSheet> createState() => _DocsSpellSheetState();
}

class _DocsSpellSheetState extends State<_DocsSpellSheet> {
  @override
  void initState() {
    super.initState();
    widget.spell.addListener(_onChanged);
    // An open sheet is a request to check now; waiting for a tap on "Check
    // again" would make the menu item look broken.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.spell.state == DocsSpellState.idle) {
        widget.spell.run();
      }
    });
  }

  @override
  void dispose() {
    widget.spell.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final spell = widget.spell;
    return DocsSheet(
      title: 'Check spelling',
      subtitle: spell.summary,
      footer: spell.hasIssues
          ? Row(
              children: [
                VCircleButton(
                  icon: Icons.keyboard_arrow_up_rounded,
                  size: 30,
                  tooltip: 'Previous issue',
                  onTap: spell.previous,
                ),
                const SizedBox(width: VSpace.xxs),
                VCircleButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  size: 30,
                  tooltip: 'Next issue',
                  onTap: spell.next,
                ),
                const SizedBox(width: VSpace.sm),
                Text(
                  spell.ordinal == null
                      ? ''
                      : '${spell.ordinal} / ${spell.issues.length}',
                  style: VType.caption(),
                ),
                const Spacer(),
                VButton(
                  label: 'Check again',
                  dense: true,
                  onTap: spell.isRunning ? null : spell.run,
                ),
              ],
            )
          : null,
      child: _body(spell),
    );
  }

  Widget _body(DocsSpellChecker spell) {
    switch (spell.state) {
      case DocsSpellState.running:
        return Row(
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: VColors.accentBlue,
              ),
            ),
            const SizedBox(width: VSpace.sm),
            Expanded(
              child: Text(
                'Asking the system dictionary…',
                style: VType.callout(),
              ),
            ),
          ],
        );

      case DocsSpellState.unsupported:
        return const DocsMenuRow(
          title: 'Not available here',
          subtitle:
              'Flutter only implements the spell-check channel on Android and iOS. '
              'On this platform Writer has no dictionary to check against, so '
              'nothing is being reported.',
          icon: Icons.info_outline_rounded,
        );

      case DocsSpellState.idle:
        return Column(
          children: [
            DocsMenuRow(
              title: 'Check spelling',
              subtitle:
                  'Uses the system dictionary. Nothing leaves the device.',
              icon: Icons.spellcheck_rounded,
              onTap: spell.run,
            ),
            const SizedBox(height: VSpace.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'The document changed since the last check.',
                style: VType.caption(),
              ),
            ),
          ],
        );

      case DocsSpellState.done:
        if (!spell.hasIssues) {
          return const DocsMenuRow(
            title: 'Nothing to flag',
            subtitle:
                'Every word in this document is in the system dictionary.',
            icon: Icons.check_circle_outline_rounded,
          );
        }
        return Column(
          children: [
            for (final issue in spell.issues) ...[
              _IssueRow(spell: spell, issue: issue),
              const SizedBox(height: VSpace.xs),
            ],
            const SizedBox(height: VSpace.xxs),
            VButton(
              label: 'Ignore all remaining',
              dense: true,
              icon: Icons.visibility_off_outlined,
              onTap: spell.ignoreAll,
            ),
          ],
        );
    }
  }
}

/// One misspelling: the word, what the dictionary suggests, and the two
/// per-word decisions.
class _IssueRow extends StatelessWidget {
  const _IssueRow({required this.spell, required this.issue});

  final DocsSpellChecker spell;
  final DocsSpellingIssue issue;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(VSpace.sm),
      decoration: BoxDecoration(
        color: VColors.fillCell,
        borderRadius: BorderRadius.circular(VRadius.sm),
        border: Border.all(color: VColors.borderLight, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  issue.word,
                  style: VType.callout(weight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              VCircleButton(
                icon: Icons.my_location_rounded,
                size: 24,
                tooltip: 'Show in document',
                onTap: () => spell.reveal(issue),
              ),
            ],
          ),
          const SizedBox(height: VSpace.xs),
          if (issue.suggestions.isEmpty)
            Text('No suggestions from the dictionary.', style: VType.caption())
          else
            Wrap(
              spacing: VSpace.xs,
              runSpacing: VSpace.xs,
              children: [
                for (final s in issue.suggestions.take(6))
                  VChip(label: s, onTap: () => spell.applySuggestion(issue, s)),
              ],
            ),
          const SizedBox(height: VSpace.xs),
          Row(
            children: [
              VButton(
                label: 'Replace all',
                dense: true,
                onTap: issue.suggestions.isEmpty
                    ? null
                    : () => _replaceAll(context, issue.suggestions.first),
              ),
              const SizedBox(width: VSpace.xs),
              VButton(
                label: 'Ignore',
                dense: true,
                variant: VButtonVariant.ghost,
                onTap: () => spell.ignore(issue),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _replaceAll(BuildContext context, String suggestion) async {
    final count = await spell.replaceAllOccurrences(issue, suggestion);
    if (!context.mounted) return;
    docsToast(
      context,
      'Replaced $count occurrence${count == 1 ? '' : 's'} with "$suggestion".',
    );
  }
}
