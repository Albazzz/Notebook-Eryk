import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'flashcard_decks.dart';
import 'models.dart';

List<T> _readList<T>(Object? value, T Function(dynamic) read) =>
    (value as List<dynamic>? ?? const []).map(read).toList();

@immutable
class CourseData {
  CourseData({
    required this.id,
    required this.title,
    required this.level,
    required List<CourseUnit> units,
  }) : units = List.unmodifiable(units);

  final String id;
  final String title;
  final String level;
  final List<CourseUnit> units;

  factory CourseData.fromJson(Map<String, dynamic> json) => CourseData(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    level: json['level'] as String? ?? '',
    units: _readList(
      json['units'],
      (value) => CourseUnit.fromJson(value as Map<String, dynamic>),
    ),
  );

  Iterable<CourseLesson> get lessons => units.expand((unit) => unit.lessons);

  CourseLesson? lessonById(int id) {
    for (final lesson in lessons) {
      if (lesson.id == id) return lesson;
    }
    return null;
  }
}

@immutable
class CourseUnit {
  CourseUnit({
    required this.id,
    required this.title,
    required List<CourseLesson> lessons,
  }) : lessons = List.unmodifiable(lessons);

  final int id;
  final String title;
  final List<CourseLesson> lessons;

  factory CourseUnit.fromJson(Map<String, dynamic> json) => CourseUnit(
    id: json['id'] as int,
    title: json['title'] as String? ?? '',
    lessons: _readList(
      json['lessons'],
      (value) => CourseLesson.fromJson(value as Map<String, dynamic>),
    ),
  );
}

@immutable
class CourseLesson {
  CourseLesson({
    required this.id,
    required this.number,
    required this.title,
    required List<CourseWord> words,
    required List<CourseGrammar> grammar,
    required this.dialogue,
  }) : words = List.unmodifiable(words),
       grammar = List.unmodifiable(grammar);

  final int id;
  final int number;
  final String title;
  final List<CourseWord> words;
  final List<CourseGrammar> grammar;
  final CourseDialogue? dialogue;

  String get studyTitle => 'N2 · $title';
  String get studyTag => 'N2 · Bài $number';

  factory CourseLesson.fromJson(Map<String, dynamic> json) => CourseLesson(
    id: json['id'] as int,
    number: json['number'] as int,
    title: json['title'] as String? ?? '',
    words: _readList(
      json['words'],
      (value) => CourseWord.fromJson(value as Map<String, dynamic>),
    ),
    grammar: _readList(
      json['grammar'],
      (value) => CourseGrammar.fromJson(value as Map<String, dynamic>),
    ),
    dialogue: json['dialogue'] == null
        ? null
        : CourseDialogue.fromJson(json['dialogue'] as Map<String, dynamic>),
  );
}

@immutable
class CourseWord {
  const CourseWord({
    required this.word,
    required this.reading,
    required this.hanViet,
    required this.meaning,
    required this.type,
    required this.exampleJa,
    required this.exampleVi,
  });

  final String word;
  final String reading;
  final String hanViet;
  final String meaning;
  final String type;
  final String exampleJa;
  final String exampleVi;

  factory CourseWord.fromJson(Map<String, dynamic> json) => CourseWord(
    word: json['word'] as String? ?? '',
    reading: json['reading'] as String? ?? '',
    hanViet: json['hanViet'] as String? ?? '',
    meaning: json['meaning'] as String? ?? '',
    type: json['type'] as String? ?? '',
    exampleJa: json['exampleJa'] as String? ?? '',
    exampleVi: json['exampleVi'] as String? ?? '',
  );
}

@immutable
class CourseGrammar {
  CourseGrammar({
    required this.id,
    required this.pattern,
    required this.meaning,
    required this.exampleJa,
    required this.exampleVi,
    required this.note,
    required List<CourseExercise> exercises,
  }) : exercises = List.unmodifiable(exercises);

  final int id;
  final String pattern;
  final String meaning;
  final String exampleJa;
  final String exampleVi;
  final String note;
  final List<CourseExercise> exercises;

  factory CourseGrammar.fromJson(Map<String, dynamic> json) => CourseGrammar(
    id: json['id'] as int,
    pattern: json['pattern'] as String? ?? '',
    meaning: json['meaning'] as String? ?? '',
    exampleJa: json['exampleJa'] as String? ?? '',
    exampleVi: json['exampleVi'] as String? ?? '',
    note: json['note'] as String? ?? '',
    exercises: _readList(
      json['exercises'],
      (value) => CourseExercise.fromJson(value as Map<String, dynamic>),
    ),
  );
}

@immutable
class CourseExercise {
  CourseExercise({
    required this.code,
    required this.type,
    required this.bank,
    required this.prompt,
    required this.promptFurigana,
    required List<String> options,
    required this.answerIndex,
    required List<String> pieces,
    required List<int> answerOrder,
    required this.answerText,
    required List<String> accept,
    required this.explanation,
  }) : options = List.unmodifiable(options),
       pieces = List.unmodifiable(pieces),
       answerOrder = List.unmodifiable(answerOrder),
       accept = List.unmodifiable(accept);

  final String code;
  final String type;
  final String bank;
  final String prompt;
  final String promptFurigana;
  final List<String> options;
  final int? answerIndex;
  final List<String> pieces;
  final List<int> answerOrder;
  final String answerText;
  final List<String> accept;
  final String explanation;

  factory CourseExercise.fromJson(Map<String, dynamic> json) => CourseExercise(
    code: json['code'] as String? ?? '',
    type: json['type'] as String? ?? '',
    bank: json['bank'] as String? ?? '',
    prompt: json['prompt'] as String? ?? '',
    promptFurigana: json['promptFurigana'] as String? ?? '',
    options: _readList(json['options'], (value) => value as String),
    answerIndex: json['answerIndex'] as int?,
    pieces: _readList(json['pieces'], (value) => value as String),
    answerOrder: _readList(json['answerOrder'], (value) => value as int),
    answerText: json['answerText'] as String? ?? '',
    accept: _readList(json['accept'], (value) => value as String),
    explanation: json['explanation'] as String? ?? '',
  );
}

@immutable
class CourseDialogue {
  CourseDialogue({
    required List<CourseRole> roles,
    required List<CourseLine> lines,
  }) : roles = List.unmodifiable(roles),
       lines = List.unmodifiable(lines);

  final List<CourseRole> roles;
  final List<CourseLine> lines;

  factory CourseDialogue.fromJson(Map<String, dynamic> json) => CourseDialogue(
    roles: _readList(
      json['roles'],
      (value) => CourseRole.fromJson(value as Map<String, dynamic>),
    ),
    lines: _readList(
      json['lines'],
      (value) => CourseLine.fromJson(value as Map<String, dynamic>),
    ),
  );
}

@immutable
class CourseRole {
  const CourseRole({
    required this.code,
    required this.nameVi,
    required this.nameJa,
    required this.description,
  });

  final String code;
  final String nameVi;
  final String nameJa;
  final String description;

  factory CourseRole.fromJson(Map<String, dynamic> json) => CourseRole(
    code: json['code'] as String? ?? '',
    nameVi: json['nameVi'] as String? ?? '',
    nameJa: json['nameJa'] as String? ?? '',
    description: json['description'] as String? ?? '',
  );
}

@immutable
class CourseLine {
  CourseLine({
    required this.role,
    required this.ja,
    required this.vi,
    required List<CourseChunk> chunks,
  }) : chunks = List.unmodifiable(chunks);

  final String role;
  final String ja;
  final String vi;
  final List<CourseChunk> chunks;

  factory CourseLine.fromJson(Map<String, dynamic> json) => CourseLine(
    role: json['role'] as String? ?? '',
    ja: json['ja'] as String? ?? '',
    vi: json['vi'] as String? ?? '',
    chunks: _readList(
      json['chunks'],
      (value) => CourseChunk.fromJson(value as Map<String, dynamic>),
    ),
  );
}

@immutable
class CourseChunk {
  const CourseChunk({required this.surface, required this.meaning});

  final String surface;
  final String meaning;

  factory CourseChunk.fromJson(Map<String, dynamic> json) => CourseChunk(
    surface: json['surface'] as String? ?? '',
    meaning: json['meaning'] as String? ?? '',
  );
}

class CourseRepository {
  static Future<CourseData>? _n2;

  static Future<CourseData> loadN2() => _n2 ??= _loadN2();

  static Future<CourseData> _loadN2() async {
    try {
      final source = await rootBundle.loadString('assets/courses/jlas_n2.json');
      return await compute(_decodeCourse, source);
    } catch (_) {
      _n2 = null;
      rethrow;
    }
  }
}

CourseData _decodeCourse(String source) =>
    CourseData.fromJson(jsonDecode(source) as Map<String, dynamic>);

// ---------------------------------------------------------------------------
// Nhật ký học và lời nhắc "Hôm qua học gì, hôm nay ôn gì".
// ---------------------------------------------------------------------------

/// Một việc học của khoá N2. [kind] là `words` (một lượt Flashcard/Quiz của bộ
/// "N2 · …"), `grammar` (một lượt luyện mẫu ngữ pháp, [label] là pattern) hoặc
/// `worksheet` (tạo trang vở của bài, [count] là số từ).
@immutable
class StudyLogEntry {
  const StudyLogEntry({
    required this.at,
    required this.lessonId,
    required this.kind,
    required this.count,
    required this.correct,
    this.label = '',
  });

  static const words = 'words';
  static const grammar = 'grammar';
  static const worksheet = 'worksheet';

  final DateTime at;
  final int lessonId;
  final String kind;
  final int count;
  final int correct;
  final String label;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'lessonId': lessonId,
    'kind': kind,
    'count': count,
    'correct': correct,
    'label': label,
  };

  factory StudyLogEntry.fromJson(Map<String, dynamic> json) => StudyLogEntry(
    at: DateTime.parse(json['at'] as String),
    lessonId: json['lessonId'] as int,
    kind: json['kind'] as String,
    count: json['count'] as int? ?? 0,
    correct: json['correct'] as int? ?? 0,
    label: json['label'] as String? ?? '',
  );
}

/// Lượt học từ vựng lấy thẳng từ báo cáo của các bộ "N2 · …". Một lượt Flashcard
/// được cập nhật sau mỗi câu trả lời (cùng `startedAt`), nên đọc từ bộ thẻ thay
/// vì ghi thêm mục riêng để không bị đếm trùng.
List<StudyLogEntry> courseDeckLog(
  CourseData course,
  Iterable<FlashcardDeck> decks,
) {
  final lessonByDeck = {
    for (final lesson in course.lessons) lesson.studyTitle: lesson,
  };
  return [
    for (final deck in decks)
      if (lessonByDeck[deck.name] case final lesson?)
        for (final session in deck.sessions)
          StudyLogEntry(
            at: session.at,
            lessonId: lesson.id,
            kind: StudyLogEntry.words,
            count: session.total,
            correct: session.correct,
            label: session.activity.label,
          ),
  ];
}

/// Việc đã làm ở một bài trong một ngày.
class RecapLesson {
  RecapLesson(this.lesson);

  final CourseLesson lesson;
  int words = 0;
  int wordsCorrect = 0;
  final List<StudyLogEntry> grammar = [];
  int worksheetWords = 0;
}

/// Thẻ N2 đến hạn ôn của một bài.
class RecapDue {
  const RecapDue(this.lesson, this.points);

  final CourseLesson lesson;
  final List<WeakPoint> points;
}

/// Mẫu ngữ pháp lần luyện gần nhất (trong 7 ngày) dưới 70%.
class RecapGrammarRetry {
  const RecapGrammarRetry(this.lesson, this.grammar, this.last);

  final CourseLesson lesson;
  final CourseGrammar grammar;
  final StudyLogEntry last;
}

class DailyRecap {
  const DailyRecap({
    required this.everStudied,
    required this.lastDay,
    required this.lastDayIsYesterday,
    required this.lastDayLessons,
    required this.due,
    required this.grammarRetry,
    required this.nextLesson,
  });

  /// Nhật ký có ít nhất một mục.
  final bool everStudied;

  /// Ngày hiện ở khối "Hôm qua": hôm qua nếu hôm qua có học, nếu không thì ngày
  /// gần nhất trước hôm nay có học; null khi trước hôm nay chưa học gì.
  final DateTime? lastDay;
  final bool lastDayIsYesterday;
  final List<RecapLesson> lastDayLessons;

  final List<RecapDue> due;
  final List<RecapGrammarRetry> grammarRetry;
  final CourseLesson? nextLesson;

  int get dueCount => due.fold(0, (sum, item) => sum + item.points.length);

  /// Có việc cần ôn (thẻ đến hạn hoặc mẫu ngữ pháp cần luyện lại).
  bool get hasReview => due.isNotEmpty || grammarRetry.isNotEmpty;
}

DateTime _day(DateTime value) {
  final local = value.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// Tổng hợp lời nhắc từ nhật ký [log] (đã gồm cả [courseDeckLog]) và các điểm
/// yếu [points]. Hàm thuần: chỉ phụ thuộc tham số, [now] tính theo giờ máy.
DailyRecap buildDailyRecap({
  required DateTime now,
  required List<StudyLogEntry> log,
  required List<WeakPoint> points,
  required CourseData course,
}) {
  final lessons = course.lessons.toList();
  final lessonById = {for (final lesson in lessons) lesson.id: lesson};
  final entries = [
    for (final entry in log)
      if (lessonById.containsKey(entry.lessonId)) entry,
  ]..sort((a, b) => a.at.compareTo(b.at));

  if (entries.isEmpty) {
    return DailyRecap(
      everStudied: false,
      lastDay: null,
      lastDayIsYesterday: false,
      lastDayLessons: const [],
      due: const [],
      grammarRetry: const [],
      nextLesson: lessons.firstOrNull,
    );
  }

  // Khối "Hôm qua".
  final today = _day(now);
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  final before = entries.where((entry) => _day(entry.at).isBefore(today));
  final lastDay = before.isEmpty ? null : _day(before.last.at);
  final byLesson = <int, RecapLesson>{};
  if (lastDay != null) {
    for (final entry in before) {
      if (_day(entry.at) != lastDay) continue;
      final item = byLesson.putIfAbsent(
        entry.lessonId,
        () => RecapLesson(lessonById[entry.lessonId]!),
      );
      switch (entry.kind) {
        case StudyLogEntry.words:
          item.words += entry.count;
          item.wordsCorrect += entry.correct;
        case StudyLogEntry.grammar:
          item.grammar.add(entry);
        case StudyLogEntry.worksheet:
          item.worksheetWords += entry.count;
      }
    }
  }
  final lastDayLessons = byLesson.values.toList()
    ..sort((a, b) => a.lesson.number.compareTo(b.lesson.number));

  // a. Thẻ đến hạn, gom theo tag "N2 · Bài n".
  final lessonByTag = {for (final lesson in lessons) lesson.studyTag: lesson};
  final dueByLesson = <CourseLesson, List<WeakPoint>>{};
  for (final point in points) {
    final dueAt = point.dueAt;
    if (!point.tags.contains('N2') || dueAt == null || dueAt.isAfter(now)) {
      continue;
    }
    final lesson = point.tags.map((tag) => lessonByTag[tag]).nonNulls.firstOrNull;
    if (lesson == null) continue;
    dueByLesson.putIfAbsent(lesson, () => []).add(point);
  }
  final due = [
    for (final MapEntry(:key, :value) in dueByLesson.entries) RecapDue(key, value),
  ]..sort((a, b) => a.lesson.number.compareTo(b.lesson.number));

  // b. Mẫu ngữ pháp: lần luyện gần nhất trong 7 ngày dưới 70%.
  final since = now.subtract(const Duration(days: 7));
  final latest = <(int, String), StudyLogEntry>{};
  for (final entry in entries) {
    if (entry.kind != StudyLogEntry.grammar || entry.at.isBefore(since)) {
      continue;
    }
    latest[(entry.lessonId, entry.label)] = entry; // entries are sorted by time
  }
  final grammarRetry = <RecapGrammarRetry>[];
  for (final entry in latest.values) {
    if (entry.count == 0 || entry.correct / entry.count >= 0.7) continue;
    final lesson = lessonById[entry.lessonId]!;
    final grammar = lesson.grammar
        .where((item) => item.pattern == entry.label)
        .firstOrNull;
    if (grammar != null) grammarRetry.add(RecapGrammarRetry(lesson, grammar, entry));
  }
  grammarRetry.sort((a, b) => a.lesson.number.compareTo(b.lesson.number));

  // c. Bài tiếp theo: bài nhỏ nhất chưa có lượt học từ vựng nào.
  final studied = {
    for (final entry in entries)
      if (entry.kind == StudyLogEntry.words) entry.lessonId,
  };
  final nextLesson = lessons
      .where((lesson) => !studied.contains(lesson.id))
      .firstOrNull;

  return DailyRecap(
    everStudied: true,
    lastDay: lastDay,
    lastDayIsYesterday: lastDay == yesterday,
    lastDayLessons: lastDayLessons,
    due: due,
    grammarRetry: grammarRetry,
    nextLesson: nextLesson,
  );
}

/// Một dòng tóm tắt của bài trong khối "Hôm qua", ví dụ
/// "Bài 3: 68 từ (đúng 52), ngữ pháp において (12/15)".
String describeRecapLesson(RecapLesson item) {
  final parts = <String>[
    if (item.words > 0) '${item.words} từ (đúng ${item.wordsCorrect})',
    for (final entry in item.grammar)
      'ngữ pháp ${entry.label} (${entry.correct}/${entry.count})',
    if (item.worksheetWords > 0) 'tạo trang vở ${item.worksheetWords} từ',
  ];
  return 'Bài ${item.lesson.number}: ${parts.join(', ')}';
}

/// Số thẻ từ vựng N2 được ôn lần đầu trong ngày của [day] (giờ máy).
int countNewCourseWordsOn(Iterable<WeakPoint> points, DateTime day) {
  final target = _day(day);
  return points.where((point) {
    final first = point.firstReviewedAt;
    return point.kind == WeaknessKind.vocabulary &&
        point.tags.contains('N2') &&
        first != null &&
        _day(first) == target;
  }).length;
}
