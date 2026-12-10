import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../../core/vision/vision_kit.dart';
import 'docs_ui.dart';

/// Find & replace over the whole document.
///
/// Search runs against the Delta (`Document.search`) rather than a plain-text
/// copy, so a match is a real offset in the document and replacing it keeps the
/// surrounding formatting instead of pasting plain text over styled text.
class DocsFindController extends ChangeNotifier {
  DocsFindController(this.controller);

  final QuillController controller;

  String _query = '';
  bool _caseSensitive = false;
  List<int> _matches = const [];
  int _cursor = -1;

  String get query => _query;
  bool get caseSensitive => _caseSensitive;
  int get matchCount => _matches.length;
  int get cursor => _cursor;
  bool get hasMatches => _matches.isNotEmpty;

  /// 1-based position for the "2 of 7" readout; null when there is nothing to
  /// point at.
  int? get ordinal => _matches.isEmpty ? null : _cursor + 1;

  void setCaseSensitive(bool value) {
    if (_caseSensitive == value) return;
    _caseSensitive = value;
    _run();
  }

  void search(String query) {
    _query = query;
    _run();
  }

  void _run() {
    if (_query.trim().isEmpty) {
      _matches = const [];
      _cursor = -1;
      notifyListeners();
      return;
    }
    try {
      _matches = controller.document.search(
        _query,
        caseSensitive: _caseSensitive,
      );
    } catch (_) {
      _matches = const [];
    }
    _cursor = _matches.isEmpty ? -1 : 0;
    _select();
    notifyListeners();
  }

  /// Re-runs the search after the document changed underneath it, without
  /// moving the selection.
  ///
  /// The distinction matters: `updateSelection` always notifies the
  /// controller, and the editor notifies this class again on the next recount,
  /// so selecting here would re-arm that cycle forever.
  void refresh() {
    if (_query.isEmpty) return;
    try {
      _matches = controller.document.search(
        _query,
        caseSensitive: _caseSensitive,
      );
      _cursor = _matches.isEmpty ? -1 : _cursor.clamp(0, _matches.length - 1);
    } catch (_) {
      _matches = const [];
      _cursor = -1;
    }
    notifyListeners();
  }

  void next() => _step(1);

  void previous() => _step(-1);

  void _step(int delta) {
    if (_matches.isEmpty) return;
    _cursor = (_cursor + delta) % _matches.length;
    if (_cursor < 0) _cursor += _matches.length;
    _select();
    notifyListeners();
  }

  void _select() {
    if (_cursor < 0 || _cursor >= _matches.length) return;
    final start = _matches[_cursor];
    controller.updateSelection(
      TextSelection(baseOffset: start, extentOffset: start + _query.length),
      ChangeSource.local,
    );
  }

  /// Replaces the selected match and steps to the next one, which is what a
  /// person holding Cmd-R expects to happen.
  void replaceCurrent(String replacement) {
    if (_query.isEmpty || _cursor < 0 || _cursor >= _matches.length) return;
    final start = _matches[_cursor];
    controller
      ..replaceText(start, _query.length, replacement, null)
      ..updateSelection(
        TextSelection.collapsed(offset: start + replacement.length),
        ChangeSource.local,
      );
    _run();
  }

  void replaceAll(String replacement) {
    if (_query.isEmpty || _matches.isEmpty) return;
    // Back to front, so each replacement leaves the earlier offsets valid.
    for (final at in _matches.reversed) {
      controller.replaceText(at, _query.length, replacement, null);
    }
    _run();
  }
}

/// Find & replace as a Studio overlay, not a Material dialog.
Future<void> showDocsFindReplace(
  BuildContext context,
  DocsFindController find,
) {
  return showDocsSheet<void>(
    context: context,
    maxWidth: 380,
    child: _DocsFindSheet(find: find),
  );
}

class _DocsFindSheet extends StatefulWidget {
  const _DocsFindSheet({required this.find});

  final DocsFindController find;

  @override
  State<_DocsFindSheet> createState() => _DocsFindSheetState();
}

class _DocsFindSheetState extends State<_DocsFindSheet> {
  final TextEditingController _find = TextEditingController();
  final TextEditingController _replace = TextEditingController();
  final FocusNode _findFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.find.addListener(_onFindChanged);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _findFocus.requestFocus(),
    );
  }

  @override
  void dispose() {
    widget.find.removeListener(_onFindChanged);
    _find.dispose();
    _replace.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _onFindChanged() {
    if (mounted) setState(() {});
  }

  void _run() => widget.find.search(_find.text);

  @override
  Widget build(BuildContext context) {
    final f = widget.find;
    return DocsSheet(
      title: 'Find & replace',
      subtitle: f.hasMatches ? '${f.ordinal} of ${f.matchCount}' : 'No matches',
      footer: Row(
        children: [
          VButton(
            label: 'Replace',
            dense: true,
            onTap: f.hasMatches ? () => f.replaceCurrent(_replace.text) : null,
          ),
          const SizedBox(width: VSpace.xs),
          VButton(
            label: 'All',
            dense: true,
            variant: VButtonVariant.primary,
            onTap: f.hasMatches ? () => f.replaceAll(_replace.text) : null,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(
            controller: _find,
            focusNode: _findFocus,
            hint: 'Find',
            icon: Icons.search_rounded,
            onChanged: (_) => _run(),
            onSubmitted: (_) => f.next(),
            trailing: f.hasMatches
                ? Text('${f.matchCount}', style: VType.caption())
                : null,
          ),
          const SizedBox(height: VSpace.xs),
          Row(
            children: [
              VCircleButton(
                icon: Icons.keyboard_arrow_up_rounded,
                size: 30,
                tooltip: 'Previous match',
                onTap: f.hasMatches ? f.previous : null,
              ),
              const SizedBox(width: VSpace.xxs),
              VCircleButton(
                icon: Icons.keyboard_arrow_down_rounded,
                size: 30,
                tooltip: 'Next match',
                onTap: f.hasMatches ? f.next : null,
              ),
              const SizedBox(width: VSpace.sm),
              Expanded(
                child: InkWell(
                  onTap: () => f.setCaseSensitive(!f.caseSensitive),
                  borderRadius: BorderRadius.circular(VRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: VSpace.xs,
                      horizontal: VSpace.xs,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          f.caseSensitive
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 16,
                          color: f.caseSensitive
                              ? VColors.accentBlue
                              : VColors.textTertiary,
                        ),
                        const SizedBox(width: VSpace.xs),
                        Text('Match case', style: VType.callout()),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: VSpace.sm),
          _Field(
            controller: _replace,
            hint: 'Replace with',
            icon: Icons.find_replace_rounded,
          ),
        ],
      ),
    );
  }
}

/// A recessed field matching [VSearchField], plus a leading icon so Find and
/// Replace do not look like two unrelated boxes.
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.trailing,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final IconData icon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: VSpace.sm),
      decoration: BoxDecoration(
        color: VColors.fillRecessed,
        borderRadius: BorderRadius.circular(VRadius.full),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: VColors.textTertiary),
          const SizedBox(width: VSpace.xs),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              cursorColor: VColors.textPrimary,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp('[\n]')),
              ],
              style: VType.callout(weight: FontWeight.w400),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: VType.callout(
                  color: VColors.textTertiary,
                  weight: FontWeight.w400,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
