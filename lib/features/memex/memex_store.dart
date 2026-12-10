import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Kinds of thing the hub keeps.
enum MemexKind { note, memory, knowledge, insight }

String memexKindLabel(MemexKind kind) => switch (kind) {
      MemexKind.note => 'Note',
      MemexKind.memory => 'Memory',
      MemexKind.knowledge => 'Knowledge',
      MemexKind.insight => 'Insight',
    };

@immutable
class MemexEntry {
  const MemexEntry({
    required this.id,
    required this.text,
    required this.kind,
    required this.createdAt,
    this.pinned = false,
    this.source = 'hub',
    this.tags = const <String>[],
  });

  final String id;
  final String text;
  final MemexKind kind;
  final DateTime createdAt;
  final bool pinned;
  final String source;
  final List<String> tags;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'text': text,
        'kind': kind.name,
        'createdAt': createdAt.toIso8601String(),
        'pinned': pinned,
        'source': source,
        'tags': tags,
      };

  factory MemexEntry.fromJson(Map<String, dynamic> json) => MemexEntry(
        id: (json['id'] ?? '') as String,
        text: (json['text'] ?? '') as String,
        kind: MemexKind.values.firstWhere((k) => k.name == json['kind'], orElse: () => MemexKind.note),
        createdAt: DateTime.tryParse((json['createdAt'] ?? '') as String) ?? DateTime.now(),
        pinned: (json['pinned'] ?? false) as bool,
        source: (json['source'] ?? 'hub') as String,
        tags: <String>[for (final t in (json['tags'] as List<dynamic>? ?? const <dynamic>[])) t.toString()],
      );

  MemexEntry copyWith({bool? pinned, MemexKind? kind, List<String>? tags}) => MemexEntry(
        id: id,
        text: text,
        kind: kind ?? this.kind,
        createdAt: createdAt,
        pinned: pinned ?? this.pinned,
        source: source,
        tags: tags ?? this.tags,
      );
}

/// Something the agent noticed in a message and thinks is worth keeping.
@immutable
class MemexOpportunity {
  const MemexOpportunity({
    required this.id,
    required this.excerpt,
    required this.suggestion,
    required this.kind,
    required this.source,
    required this.createdAt,
  });

  final String id;
  final String excerpt;
  final String suggestion;
  final MemexKind kind;
  final String source;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'excerpt': excerpt,
        'suggestion': suggestion,
        'kind': kind.name,
        'source': source,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MemexOpportunity.fromJson(Map<String, dynamic> json) => MemexOpportunity(
        id: (json['id'] ?? '') as String,
        excerpt: (json['excerpt'] ?? '') as String,
        suggestion: (json['suggestion'] ?? '') as String,
        kind: MemexKind.values.firstWhere((k) => k.name == json['kind'], orElse: () => MemexKind.note),
        source: (json['source'] ?? 'chat') as String,
        createdAt: DateTime.tryParse((json['createdAt'] ?? '') as String) ?? DateTime.now(),
      );
}

/// The watcher. It reads a user message and decides whether something in it
/// is worth keeping. Rules, not a model call: it runs on every message, costs
/// nothing, and never blocks the send.
class MemexAgent {
  MemexAgent._();

  static final RegExp _url = RegExp(r'https?://\S+');
  static final RegExp _reminder = RegExp(r"\b(remind|remember|don't forget|todo|to-do|task)\b", caseSensitive: false);
  static final RegExp _commitment = RegExp(r'\b(meeting|call|deadline|due|tomorrow|tonight|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b', caseSensitive: false);
  static final RegExp _idea = RegExp(r'\b(idea|what if|maybe we|could we|we should|i wonder)\b', caseSensitive: false);

  static List<MemexOpportunity> detect(String message, {required String source}) {
    final text = message.trim();
    if (text.length < 12) return const <MemexOpportunity>[];
    final found = <MemexOpportunity>[];
    final now = DateTime.now();
    void add(String suggestion, MemexKind kind) {
      found.add(MemexOpportunity(
        id: const Uuid().v4(),
        excerpt: text.length > 140 ? '${text.substring(0, 140)}…' : text,
        suggestion: suggestion,
        kind: kind,
        source: source,
        createdAt: now,
      ));
    }

    if (_reminder.hasMatch(text)) add('This reads like something to remember. Keep it as a memory.', MemexKind.memory);
    if (_commitment.hasMatch(text)) add('There is a time commitment here. Keep it on the timeline.', MemexKind.note);
    if (_url.hasMatch(text)) add('There is a link in here. Save it to knowledge.', MemexKind.knowledge);
    if (text.contains('?')) add('This is an open question. Keep it as a knowledge thread.', MemexKind.knowledge);
    if (_idea.hasMatch(text)) add('This sounds like an idea. Capture it as an insight.', MemexKind.insight);
    if (text.length > 220) add('This is a long note. Keep the whole thing.', MemexKind.note);

    return found.take(2).toList(growable: false);
  }
}

/// Local-first store for the hub. Everything is on the device; nothing here
/// talks to a server.
class MemexStore {
  MemexStore._();

  static final MemexStore instance = MemexStore._();
  static const String entriesKey = 'mavis.memex.entries.v1';
  static const String opportunitiesKey = 'mavis.memex.opportunities.v1';

  final ValueNotifier<List<MemexEntry>> entries = ValueNotifier<List<MemexEntry>>(const <MemexEntry>[]);
  final ValueNotifier<List<MemexOpportunity>> opportunities = ValueNotifier<List<MemexOpportunity>>(const <MemexOpportunity>[]);
  final ValueNotifier<List<String>> activity = ValueNotifier<List<String>>(const <String>[]);
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawEntries = prefs.getString(entriesKey);
      if (rawEntries != null && rawEntries.isNotEmpty) {
        final decoded = jsonDecode(rawEntries) as List<dynamic>;
        entries.value = <MemexEntry>[
          for (final e in decoded) MemexEntry.fromJson(Map<String, dynamic>.from(e as Map)),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }
      final rawOps = prefs.getString(opportunitiesKey);
      if (rawOps != null && rawOps.isNotEmpty) {
        final decoded = jsonDecode(rawOps) as List<dynamic>;
        opportunities.value = <MemexOpportunity>[
          for (final e in decoded) MemexOpportunity.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
      }
    } on Object catch (error, stack) {
      debugPrint('MemexStore.load failed: $error\n$stack');
    }
    if (entries.value.isEmpty) await _seed();
  }

  List<MemexEntry> byKind(MemexKind kind) => <MemexEntry>[for (final e in entries.value) if (e.kind == kind) e];

  List<MemexEntry> get memories => <MemexEntry>[for (final e in entries.value) if (e.kind == MemexKind.memory || e.pinned) e];

  Future<MemexEntry> add(String text, {MemexKind kind = MemexKind.note, String source = 'hub', bool pinned = false}) async {
    final entry = MemexEntry(
      id: const Uuid().v4(),
      text: text.trim(),
      kind: kind,
      createdAt: DateTime.now(),
      pinned: pinned,
      source: source,
      tags: _tagsFor(text),
    );
    entries.value = <MemexEntry>[entry, ...entries.value];
    _log('Kept a ${memexKindLabel(kind).toLowerCase()} from $source');
    await _persist();
    return entry;
  }

  Future<void> remove(String id) async {
    entries.value = <MemexEntry>[for (final e in entries.value) if (e.id != id) e];
    await _persist();
  }

  Future<void> togglePin(String id) async {
    entries.value = <MemexEntry>[
      for (final e in entries.value) e.id == id ? e.copyWith(pinned: !e.pinned) : e,
    ];
    await _persist();
  }

  /// The conversation agent's hook: every user message passes through here.
  void observe(String message, {String source = 'chat'}) {
    final found = MemexAgent.detect(message, source: source);
    if (found.isEmpty) return;
    final existing = opportunities.value;
    final fresh = <MemexOpportunity>[
      for (final o in found)
        if (!existing.any((e) => e.excerpt == o.excerpt)) o,
    ];
    if (fresh.isEmpty) return;
    opportunities.value = <MemexOpportunity>[...fresh, ...existing];
    _log('Noticed ${fresh.length} opportunit${fresh.length == 1 ? 'y' : 'ies'} in a $source message');
    _persist();
  }

  Future<void> accept(MemexOpportunity opportunity) async {
    opportunities.value = <MemexOpportunity>[for (final o in opportunities.value) if (o.id != opportunity.id) o];
    await add(opportunity.excerpt, kind: opportunity.kind, source: opportunity.source);
  }

  void dismiss(String id) {
    opportunities.value = <MemexOpportunity>[for (final o in opportunities.value) if (o.id != id) o];
    _log('Dismissed a suggestion');
    _persist();
  }

  String insightMarkdown() {
    final all = entries.value;
    final week = all.where((e) => DateTime.now().difference(e.createdAt).inDays < 7).length;
    final tagCounts = <String, int>{};
    for (final e in all) {
      for (final t in e.tags) {
        tagCounts[t] = (tagCounts[t] ?? 0) + 1;
      }
    }
    final topTags = tagCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final buffer = StringBuffer()
      ..writeln('## Where things stand')
      ..writeln()
      ..writeln('- **${all.length}** entries kept, **$week** in the last seven days')
      ..writeln('- **${memories.length}** memories you can lean on')
      ..writeln('- **${opportunities.value.length}** open suggestions from the agent')
      ..writeln();
    if (topTags.isNotEmpty) {
      buffer
        ..writeln('### Threads')
        ..writeln();
      for (final t in topTags.take(6)) {
        buffer.writeln('- #${t.key} — ${t.value}');
      }
      buffer.writeln();
    }
    if (all.isEmpty) {
      buffer.writeln('Nothing kept yet. Write a line in the composer, or send a message on the home screen and the agent will offer to keep it.');
    }
    return buffer.toString();
  }

  void _log(String line) {
    final stamp = DateTime.now();
    final hh = stamp.hour.toString().padLeft(2, '0');
    final mm = stamp.minute.toString().padLeft(2, '0');
    activity.value = <String>['$hh:$mm  $line', ...activity.value].take(40).toList(growable: false);
  }

  static List<String> _tagsFor(String text) {
    final tags = <String>{};
    for (final m in RegExp(r'#([a-z0-9_]{2,20})', caseSensitive: false).allMatches(text)) {
      tags.add(m.group(1)!.toLowerCase());
    }
    return tags.toList(growable: false);
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(entriesKey, jsonEncode(<Map<String, dynamic>>[for (final e in entries.value) e.toJson()]));
      await prefs.setString(opportunitiesKey, jsonEncode(<Map<String, dynamic>>[for (final o in opportunities.value) o.toJson()]));
    } on Object catch (error, stack) {
      debugPrint('MemexStore._persist failed: $error\n$stack');
    }
  }

  Future<void> _seed() async {
    final now = DateTime.now();
    entries.value = <MemexEntry>[
      MemexEntry(
        id: const Uuid().v4(),
        text: 'The hub keeps what you say, not what the model says. Send a message on the home screen and watch the agent tab.',
        kind: MemexKind.note,
        createdAt: now,
        source: 'hub',
        tags: const <String>['start'],
      ),
      MemexEntry(
        id: const Uuid().v4(),
        text: 'Mavis runs on glass windows over a live wallpaper. Nothing opens full screen.',
        kind: MemexKind.memory,
        createdAt: now.subtract(const Duration(minutes: 30)),
        pinned: true,
        source: 'hub',
      ),
    ];
    await _persist();
  }
}
