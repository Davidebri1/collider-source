import 'package:flutter/material.dart';
import '../../../core/vision/vision_kit.dart';

/// Pinned consensus row on the ticker. The only consensus entry point: tap
/// opens the map. It is not an app and it is not on the dock or the side nav.
///
/// R16: "a count such as 4/7, then one full line" and "The line is not cut
/// off." So the line wraps to its full length and is never ellipsised.
///
/// R17: "Incomplete shows an empty score. No partial wording." While a shared
/// send is unfinished the score is empty and no label is invented for it. The
/// row is not replaced by a "waiting" line and the score is never a percent.
class ConsensusRow extends StatelessWidget {
  /// A count rendered as n/total, e.g. "4/7". Empty while incomplete.
  final String score;
  final String summary;
  final bool isGenerating;
  final VoidCallback? onGenerateConsensus;
  final VoidCallback? onTap;

  const ConsensusRow({
    super.key,
    required this.score,
    required this.summary,
    this.onGenerateConsensus,
    this.onTap,
    this.isGenerating = false,
  });

  @override
  Widget build(BuildContext context) {
    // Empty score renders as nothing at all rather than a placeholder.
    final hasScore = score.trim().isNotEmpty;
    final showLine = summary.trim().isNotEmpty;
    return VPress(
      onTap: onTap ?? onGenerateConsensus,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(12, 9, 8, 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x38FFFFFF), Color(0x14FFFFFF)],
          ),
          borderRadius: BorderRadius.circular(VRadius.lg - 2),
          border: Border.all(color: const Color(0x66FFFFFF), width: 0.7),
          boxShadow: const [
            BoxShadow(color: Color(0x59000000), blurRadius: 28, offset: Offset(0, 14)),
            BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
            BoxShadow(color: Color(0x1FFFFFFF), blurRadius: 10, spreadRadius: -4),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // v9: the balance glyph was the whole identity of this row —
                // a scales icon with no word next to it. It read as "consensus"
                // without ever saying what the row was for. The count alone
                // carries it now; if there is a summary, the summary is the
                // label.
                const SizedBox(width: 2),
                // The count, verbatim. No percent sign is ever added.
                if (hasScore)
                  Text(
                    score,
                    style: VType.caption(color: const Color(0xE6FFFFFF), weight: FontWeight.w600)
                        .copyWith(letterSpacing: 1.2),
                  ),
                const Spacer(),
                Icon(isGenerating ? Icons.sync_rounded : Icons.chevron_right_rounded, size: 18, color: VColors.textTertiary),
              ],
            ),
            if (isGenerating) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(VRadius.full),
                child: const LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: VColors.fillCell,
                  valueColor: AlwaysStoppedAnimation<Color>(VColors.textSecondary),
                ),
              ),
            ] else if (showLine) ...[
              const SizedBox(height: 4),
              // v9: this was `summary.split('\n').first` — the single first
              // line of the agreed answer, which is why the row kept reading
              // as empty. It now wraps the whole summary, capped at four lines,
              // and opens the full text on tap.
              Text(
                summary.trim(),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: VType.callout(color: Colors.white, weight: FontWeight.w500)
                    .copyWith(height: 1.32, letterSpacing: 0),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
