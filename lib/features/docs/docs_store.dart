import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// One document page. Same shape as the source project
/// (funwithflutter/google-docs-clone-flutter): an id, a title and a Quill
/// delta. What changed is where it lives: the Appwrite collection is replaced
/// by a local store, so a document works offline and inside a window.
@immutable
class DocsPageData {
  const DocsPageData({required this.id, required this.title, required this.content, required this.updatedAt});

  final String id;
  final String title;
  final List<dynamic> content;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'content': content,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory DocsPageData.fromJson(Map<String, dynamic> json) => DocsPageData(
        id: (json['id'] ?? '') as String,
        title: (json['title'] ?? '') as String,
        content: (json['content'] as List<dynamic>?) ?? const <dynamic>[<String, dynamic>{'insert': '\n'}],
        updatedAt: DateTime.tryParse((json['updatedAt'] ?? '') as String) ?? DateTime.now(),
      );

  DocsPageData copyWith({String? title, List<dynamic>? content, DateTime? updatedAt}) => DocsPageData(
        id: id,
        title: title ?? this.title,
        content: content ?? this.content,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// Local document store (replaces the Appwrite database repository).
class DocsStore {
  DocsStore._();

  static final DocsStore instance = DocsStore._();
  static const String storageKey = 'mavis.docs.pages.v1';

  final ValueNotifier<List<DocsPageData>> pages = ValueNotifier<List<DocsPageData>>(const <DocsPageData>[]);
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        pages.value = <DocsPageData>[
          for (final e in decoded) DocsPageData.fromJson(Map<String, dynamic>.from(e as Map)),
        ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      }
    } on Object catch (error, stack) {
      // A corrupt or unreadable store must not take the window down: start
      // from the seed documents and say why in the log.
      debugPrint('DocsStore.load failed: $error\n$stack');
    }
    if (pages.value.isEmpty) await _seed();
  }

  DocsPageData? byId(String id) {
    for (final p in pages.value) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<DocsPageData> create({String title = 'Untitled'}) async {
    final page = DocsPageData(
      id: const Uuid().v4(),
      title: title,
      content: const <dynamic>[<String, dynamic>{'insert': '\n'}],
      updatedAt: DateTime.now(),
    );
    pages.value = <DocsPageData>[page, ...pages.value];
    await _persist();
    return page;
  }

  Future<void> update(DocsPageData page) async {
    final next = <DocsPageData>[
      page.copyWith(updatedAt: DateTime.now()),
      for (final p in pages.value)
        if (p.id != page.id) p,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    pages.value = next;
    await _persist();
  }

  Future<void> delete(String id) async {
    pages.value = <DocsPageData>[for (final p in pages.value) if (p.id != id) p];
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(<Map<String, dynamic>>[for (final p in pages.value) p.toJson()]));
    } on Object catch (error, stack) {
      debugPrint('DocsStore._persist failed: $error\n$stack');
    }
  }

  Future<void> _seed() async {
    final now = DateTime.now();
    final welcome = DocsPageData(
      id: const Uuid().v4(),
      title: 'Welcome to Docs',
      content: <dynamic>[
        <String, dynamic>{'insert': 'Mavis Docs'},
        <String, dynamic>{'insert': '\n', 'attributes': <String, dynamic>{'header': 1}},
        <String, dynamic>{'insert': 'A document lives in a window, not in a route. Everything you type is saved on this device.'},
        <String, dynamic>{'insert': '\n'},
        <String, dynamic>{'insert': 'Try the toolbar above: headings, lists, quotes, code.'},
        <String, dynamic>{'insert': '\n'},
      ],
      updatedAt: now,
    );
    final notes = DocsPageData(
      id: const Uuid().v4(),
      title: 'Field notes',
      content: <dynamic>[
        <String, dynamic>{'insert': 'Things to try'},
        <String, dynamic>{'insert': '\n', 'attributes': <String, dynamic>{'header': 2}},
        <String, dynamic>{'insert': 'Open a second document from the grid'},
        <String, dynamic>{'insert': '\n', 'attributes': <String, dynamic>{'list': 'bullet'}},
        <String, dynamic>{'insert': 'Rename it and watch the saved indicator'},
        <String, dynamic>{'insert': '\n', 'attributes': <String, dynamic>{'list': 'bullet'}},
        <String, dynamic>{'insert': 'Send a line to the Smart Gen hub'},
        <String, dynamic>{'insert': '\n', 'attributes': <String, dynamic>{'list': 'bullet'}},
      ],
      updatedAt: now.subtract(const Duration(minutes: 12)),
    );
    pages.value = <DocsPageData>[welcome, notes];
    await _persist();
  }
}

/// A delta broadcast. The source project pushed every local delta to
/// Appwrite Realtime so other devices could compose it; here the same bus runs
/// inside the app, so two views of one document stay in step.
@immutable
class DocsDeltaEvent {
  const DocsDeltaEvent({required this.pageId, required this.deviceId, required this.delta});

  final String pageId;
  final String deviceId;
  final Delta delta;
}

class DocsBus {
  DocsBus._();

  static final DocsBus instance = DocsBus._();
  final StreamController<DocsDeltaEvent> _controller = StreamController<DocsDeltaEvent>.broadcast();

  Stream<DocsDeltaEvent> get stream => _controller.stream;

  void publish(DocsDeltaEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }
}

/// Document controller: the source project's DocumentController, minus
/// Riverpod and Appwrite. Debounced save, delta broadcast, remote compose.
class DocsDocumentController extends ChangeNotifier {
  DocsDocumentController({required DocsPageData page})
      : page = page,
        document = Document.fromJson(page.content) {
    quill = QuillController(document: document, selection: const TextSelection.collapsed(offset: 0));
    quill.addListener(_onQuillChanged);
    _docSub = document.changes.listen((change) {
      if (change.source != ChangeSource.local) return;
      DocsBus.instance.publish(DocsDeltaEvent(pageId: page.id, deviceId: _deviceId, delta: change.change));
    });
    _busSub = DocsBus.instance.stream.listen((event) {
      if (event.pageId != page.id || event.deviceId == _deviceId) return;
      quill.compose(event.delta, quill.selection, ChangeSource.remote);
    });
  }

  final String _deviceId = const Uuid().v4();
  DocsPageData page;
  final Document document;
  late final QuillController quill;

  Timer? _debounce;
  StreamSubscription<DocChange>? _docSub;
  StreamSubscription<DocsDeltaEvent>? _busSub;
  bool _saved = true;

  bool get isSaved => _saved;

  void _onQuillChanged() {
    if (_saved) {
      _saved = false;
      notifyListeners();
    }
    _debounceSave(const Duration(seconds: 2));
  }

  void _debounceSave(Duration duration) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(duration, saveNow);
  }

  void setTitle(String title) {
    page = page.copyWith(title: title);
    if (_saved) {
      _saved = false;
      notifyListeners();
    }
    _debounceSave(const Duration(milliseconds: 500));
  }

  Future<void> saveNow() async {
    _debounce?.cancel();
    page = page.copyWith(content: document.toDelta().toJson());
    await DocsStore.instance.update(page);
    if (!_saved) {
      _saved = true;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _docSub?.cancel();
    _busSub?.cancel();
    quill.removeListener(_onQuillChanged);
    quill.dispose();
    super.dispose();
  }
}
