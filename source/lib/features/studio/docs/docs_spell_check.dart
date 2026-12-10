import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show DefaultSpellCheckService, SpellCheckService, SuggestionSpan;
import 'package:flutter_quill/flutter_quill.dart';

/// One misspelled word, positioned against the **document**, not the chunk it
/// arrived in.
///
/// Offsets are document-relative on purpose: `Document.search`, `replaceText`
/// and this class then all speak the same coordinate system, so a fix lands
/// where the word actually is.
@immutable
class DocsSpellingIssue {
  const DocsSpellingIssue({
    required this.start,
    required this.end,
    required this.word,
    required this.suggestions,
  });

  final int start;
  final int end;
  final String word;
  final List<String> suggestions;

  int get length => end - start;

  /// Ignore lists are per-word, not per-occurrence: a person who does not want
  /// "collider" flagged does not want it flagged nine times either.
  String get key => word.toLowerCase();
}

enum DocsSpellState { idle, running, done, unsupported }

/// A document slice handed to the platform in one call.
class _SpellChunk {
  const _SpellChunk(this.text, this.start);

  final String text;

  /// Offset of this chunk inside the canonical document text.
  final int start;
}

/// Spell check over the whole document, using the OS dictionary.
///
/// Flutter exposes spell checking only as a service taking arbitrary text, so
/// this drives that service directly instead of a `TextField`. The platform
/// side (AndroidSpellChecker, UITextChecker) is offline and free; on web and
/// desktop there is no implementation and the call comes back `null`, which is
/// reported as unavailable rather than as "no misspellings".
class DocsSpellChecker extends ChangeNotifier {
  DocsSpellChecker(this._controller);

  final QuillController _controller;
  final SpellCheckService _service = DefaultSpellCheckService();

  /// Comfortably inside what the platform side will accept in one message.
  static const int chunkSize = 1200;

  static const Locale locale = Locale('en', 'US');

  DocsSpellState _state = DocsSpellState.idle;
  List<DocsSpellingIssue> _issues = const [];
  final Set<String> _ignored = <String>{};

  /// The exact text the current results describe. Every offset below is an
  /// index into this string, and a fix is refused outright if the document has
  /// moved on.
  String _checkedText = '';

  int _checkedWords = 0;
  int _uncheckedChunks = 0;
  int _cursor = -1;

  /// Bumped to abandon an in-flight pass when a newer one starts.
  int _pass = 0;

  /// Once the platform has proved it has no checker there is nothing to gain
  /// from asking again.
  bool _platformLacksChecker = false;

  /// Chunk answers, keyed by the exact text sent. Chunk-relative offsets are
  /// only valid for their own chunk, and an identical chunk always produces an
  /// identical answer, so the cache is safe across passes.
  final Map<String, List<SuggestionSpan>> _cache = {};

  DocsSpellState get state => _state;
  List<DocsSpellingIssue> get issues => _issues;
  int get cursor => _cursor;
  int get uncheckedChunks => _uncheckedChunks;
  bool get hasIssues => _issues.isNotEmpty;
  bool get isRunning => _state == DocsSpellState.running;

  /// 1-based position for the "2 of 7" readout.
  int? get ordinal => _issues.isEmpty ? null : _cursor + 1;

  String get summary => switch (_state) {
    DocsSpellState.idle => 'Not checked yet',
    DocsSpellState.running => 'Checking with the system dictionary…',
    DocsSpellState.unsupported =>
      'Spell check needs Android or iOS. This platform has no system '
          'dictionary to check against.',
    DocsSpellState.done => _doneSummary(),
  };

  String _doneSummary() {
    final n = _issues.length;
    final base = n == 0
        ? 'No misspellings'
        : '$n ${n == 1 ? 'issue' : 'issues'}';
    final skipped = _uncheckedChunks == 0
        ? ''
        : ' · $_uncheckedChunks section(s) unchecked';
    return '$base in $_checkedWords words$skipped';
  }

  @override
  void dispose() {
    // Abandon anything in flight so it cannot notify after disposal.
    _pass++;
    super.dispose();
  }

  /// Throw the results away when the document really changed.
  ///
  /// Moving the caret is not an edit, and revealing an issue selects it, so
  /// comparing text is what keeps a review session from cancelling itself.
  void invalidate() {
    if (_state == DocsSpellState.idle) return;
    if (_controller.document.toPlainText() == _checkedText) return;
    _issues = const [];
    _checkedText = '';
    _checkedWords = 0;
    _uncheckedChunks = 0;
    _cursor = -1;
    _state = DocsSpellState.idle;
    notifyListeners();
  }

  Future<void> run() async {
    if (_platformLacksChecker) {
      _state = DocsSpellState.unsupported;
      notifyListeners();
      return;
    }

    final pass = ++_pass;

    // One canonical text per pass. The service is fed slices of this exact
    // string and every offset comes back out of it, which is what keeps
    // replacements landing in the right place.
    final text = _controller.document.toPlainText();
    _checkedText = text;
    _checkedWords = _countWords(text);
    _issues = const [];
    _uncheckedChunks = 0;
    _cursor = -1;
    _state = DocsSpellState.running;
    notifyListeners();

    final chunks = _split(text);
    final found = <DocsSpellingIssue>[];
    var anySucceeded = false;

    for (final chunk in chunks) {
      if (pass != _pass) return;

      final List<SuggestionSpan>? spans = await _spansFor(chunk.text);
      if (pass != _pass) return;

      if (spans == null) {
        // Nothing has answered yet, so the platform simply has no checker.
        if (!anySucceeded) {
          _platformLacksChecker = true;
          _state = DocsSpellState.unsupported;
          notifyListeners();
          return;
        }
        // A later chunk failing is a transient cancellation, not a missing
        // dictionary. Skip it and say so rather than pretending it was clean.
        _uncheckedChunks++;
        continue;
      }

      anySucceeded = true;
      for (final span in spans) {
        final start = chunk.start + span.range.start;
        final end = chunk.start + span.range.end;
        if (end > text.length || start >= end) continue;
        final word = text.substring(start, end);
        if (word.trim().isEmpty) continue;
        // An embed renders as the object-replacement character; there is no
        // word there to spell check.
        if (word.contains('�')) continue;
        found.add(
          DocsSpellingIssue(
            start: start,
            end: end,
            word: word,
            suggestions: span.suggestions.where((s) => s != word).toList(),
          ),
        );
      }
    }

    if (pass != _pass) return;
    found.sort((a, b) => a.start.compareTo(b.start));
    _issues = found.where((i) => !_ignored.contains(i.key)).toList();
    _cursor = _issues.isEmpty ? -1 : 0;
    _state = DocsSpellState.done;
    notifyListeners();
  }

  /// Cached platform call. A null answer is retried once — on Android a
  /// request can be cancelled because another one is pending — and is only
  /// then treated as "no checker here".
  Future<List<SuggestionSpan>?> _spansFor(String text) async {
    final cached = _cache[text];
    if (cached != null) return cached;

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final spans = await _service.fetchSpellCheckSuggestions(locale, text);
        if (spans == null) continue;
        if (_cache.length > 400) _cache.clear();
        _cache[text] = spans;
        return spans;
      } catch (_) {
        // fetchSpellCheckSuggestions swallows channel failures and returns
        // null, so anything thrown here is unexpected. Treat it the same way.
      }
    }
    return null;
  }

  /// Splits on the last paragraph break, else the last space, so no word is cut
  /// in half by the platform boundary.
  static List<_SpellChunk> _split(String text) {
    if (text.isEmpty) return const [];
    final out = <_SpellChunk>[];
    var i = 0;
    while (i < text.length) {
      var end = (i + chunkSize).clamp(0, text.length);
      if (end < text.length) {
        final window = text.substring(i, end);
        const floor = chunkSize ~/ 2;
        final paragraph = window.lastIndexOf('\n\n');
        final space = window.lastIndexOf(' ');
        final cut = paragraph > floor
            ? paragraph + 2
            : space > floor
            ? space + 1
            : -1;
        if (cut > 0) end = i + cut;
      }
      out.add(_SpellChunk(text.substring(i, end), i));
      i = end;
    }
    return out;
  }

  static int _countWords(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
  }

  bool get _isStale => _controller.document.toPlainText() != _checkedText;

  /// Replaces this occurrence and re-checks, so the list the person is reading
  /// always describes the document in front of them.
  Future<void> applySuggestion(
    DocsSpellingIssue issue,
    String suggestion,
  ) async {
    if (_isStale) {
      invalidate();
      return;
    }
    final replacement = _matchCase(issue.word, suggestion);
    _controller.replaceText(
      issue.start,
      issue.length,
      replacement,
      TextSelection.collapsed(offset: issue.start + replacement.length),
    );
    await run();
  }

  /// Every exact occurrence of the word, back to front so earlier offsets stay
  /// valid. Capped: a document that says one word two thousand times should not
  /// push two thousand edits onto the undo stack in one tap.
  Future<int> replaceAllOccurrences(
    DocsSpellingIssue issue,
    String suggestion,
  ) async {
    if (_isStale) {
      invalidate();
      return 0;
    }
    final hits = _occurrences(_checkedText, issue.word);
    if (hits.isEmpty) return 0;
    final capped = hits.take(_maxReplaceAll).toList();
    for (final at in capped.reversed) {
      _controller.replaceText(
        at,
        issue.word.length,
        _matchCase(issue.word, suggestion),
        null,
      );
    }
    await run();
    return capped.length;
  }

  static const int _maxReplaceAll = 200;

  static List<int> _occurrences(String haystack, String needle) {
    final out = <int>[];
    if (needle.isEmpty) return out;
    var at = haystack.indexOf(needle);
    while (at != -1) {
      out.add(at);
      at = haystack.indexOf(needle, at + needle.length);
    }
    return out;
  }

  /// Keeps the capitalisation the author wrote: "Wrold" should become "World",
  /// not "world".
  static String _matchCase(String original, String suggestion) {
    if (original.isEmpty || suggestion.isEmpty) return suggestion;
    final first = original[0];
    final isUpper =
        first == first.toUpperCase() && first != first.toLowerCase();
    final allUpper =
        original == original.toUpperCase() &&
        original != original.toLowerCase();
    if (allUpper) return suggestion.toUpperCase();
    if (isUpper) return suggestion[0].toUpperCase() + suggestion.substring(1);
    return suggestion;
  }

  void ignore(DocsSpellingIssue issue) {
    _ignored.add(issue.key);
    _dropIgnored();
    notifyListeners();
  }

  void ignoreAll() {
    for (final i in _issues) {
      _ignored.add(i.key);
    }
    _dropIgnored();
    notifyListeners();
  }

  void _dropIgnored() {
    if (_issues.isEmpty) return;
    _issues = _issues.where((i) => !_ignored.contains(i.key)).toList();
    if (_issues.isEmpty) {
      _cursor = -1;
    } else {
      _cursor = _cursor.clamp(0, _issues.length - 1);
    }
  }

  void next() => _step(1);

  void previous() => _step(-1);

  void _step(int delta) {
    if (_issues.isEmpty) return;
    _cursor = (_cursor + delta) % _issues.length;
    if (_cursor < 0) _cursor += _issues.length;
    revealCurrent();
    notifyListeners();
  }

  /// Selects the issue in the document, which is the only "where is this?"
  /// affordance available without rewriting the Delta to draw a squiggle.
  void reveal(DocsSpellingIssue issue) {
    try {
      _controller.updateSelection(
        TextSelection(baseOffset: issue.start, extentOffset: issue.end),
        ChangeSource.local,
      );
    } catch (_) {
      // The document moved under a stale issue. The next pass will correct it.
    }
  }

  void revealCurrent() {
    if (_cursor >= 0 && _cursor < _issues.length) reveal(_issues[_cursor]);
  }
}
