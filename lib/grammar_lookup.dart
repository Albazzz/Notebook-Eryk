import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef GrammarExample = ({String ja, String vi});

@immutable
class GrammarEntry {
  const GrammarEntry({
    required this.pattern,
    required this.meaning,
    this.connection = '',
    this.level = '',
    this.examples = const [],
  });

  final String pattern;
  final String meaning;
  final String connection;
  final String level;
  final List<GrammarExample> examples;

  factory GrammarEntry.fromJson(Map<String, dynamic> json) => GrammarEntry(
    pattern: json['pattern'] as String,
    meaning: json['meaning'] as String,
    connection: json['connection'] as String,
    level: json['level'] as String,
    examples: List.unmodifiable([
      for (final example in json['examples'] as List<dynamic>)
        (ja: example['ja'] as String, vi: example['vi'] as String),
    ]),
  );
}

class GrammarRepository {
  static Future<List<GrammarEntry>>? _entries;

  static Future<List<GrammarEntry>> load() => _entries ??= _load();

  static Future<List<GrammarEntry>> _load() async {
    try {
      final json = await rootBundle.loadString('assets/japanese_grammar.json');
      return await compute(_parseEntries, json);
    } catch (_) {
      _entries = null;
      rethrow;
    }
  }
}

List<GrammarEntry> _parseEntries(String json) => List.unmodifiable([
  for (final item in jsonDecode(json) as List<dynamic>)
    GrammarEntry.fromJson(item as Map<String, dynamic>),
]);

final _variants = RegExp(r'[/／]');
final _placeholders = RegExp(r'<[^>]*>');
final _nonJapanese = RegExp(r'[^ぁ-ゖゝゞァ-ヺヽヾー\u3400-\u4dbf\u4e00-\u9fff々]');

List<GrammarEntry> findInText(String text, List<GrammarEntry> all) {
  if (text.length < 2) return [];
  final matches = <({int index, int length})>[];
  for (final (index, entry) in all.indexed) {
    var longest = 1;
    final pattern = entry.pattern.replaceAll(_placeholders, '');
    for (final variant in pattern.split(_variants)) {
      final core = variant.replaceAll(_nonJapanese, '');
      if (core.length > longest && text.contains(core)) {
        longest = core.length;
      }
    }
    if (longest > 1) matches.add((index: index, length: longest));
  }
  matches.sort((a, b) {
    final length = b.length.compareTo(a.length);
    return length == 0 ? a.index.compareTo(b.index) : length;
  });
  return [for (final match in matches.take(5)) all[match.index]];
}
