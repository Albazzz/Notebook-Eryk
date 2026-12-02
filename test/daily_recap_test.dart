import 'package:flutter_test/flutter_test.dart';
import 'package:noteeryk/course.dart';
import 'package:noteeryk/flashcard_decks.dart';
import 'package:noteeryk/models.dart';
import 'package:noteeryk/review.dart';

/// Ba bài, bài 1 có mẫu において, bài 2 có mẫu わけではない.
CourseData _course() => CourseData.fromJson({
  'id': 'jlas_n2',
  'title': 'Tiếng Nhật N2',
  'level': 'N2',
  'units': [
    {
      'id': 1,
      'title': 'N2 — Phần 1',
      'lessons': [
        {
          'id': 101,
          'number': 1,
          'title': 'Bài 1: Phỏng vấn xin việc',
          'words': [],
          'grammar': [
            {'id': 11, 'pattern': 'N + において', 'exercises': []},
          ],
          'dialogue': null,
        },
        {
          'id': 102,
          'number': 2,
          'title': 'Bài 2: Báo cáo tiến độ',
          'words': [],
          'grammar': [
            {'id': 12, 'pattern': 'Thể thường + わけではない', 'exercises': []},
          ],
          'dialogue': null,
        },
        {
          'id': 103,
          'number': 3,
          'title': 'Bài 3: Nhân dịp, khi',
          'words': [],
          'grammar': [],
          'dialogue': null,
        },
      ],
    },
  ],
});

WeakPoint _point(String id, List<String> tags, {DateTime? dueAt}) => WeakPoint(
  id: id,
  title: id,
  kind: WeaknessKind.vocabulary,
  content: '',
  reminder: '',
  note: '',
  tags: tags,
  notebookId: '',
  notebookTitle: 'Khoá N2',
  page: 0,
  ocrText: '',
  createdAt: DateTime(2026, 11, 1),
  dueAt: dueAt,
);

StudyLogEntry _words(DateTime at, int lessonId, int count, int correct) =>
    StudyLogEntry(
      at: at,
      lessonId: lessonId,
      kind: StudyLogEntry.words,
      count: count,
      correct: correct,
    );

StudyLogEntry _grammar(DateTime at, String pattern, int correct) =>
    StudyLogEntry(
      at: at,
      lessonId: pattern.contains('において') ? 101 : 102,
      kind: StudyLogEntry.grammar,
      count: 15,
      correct: correct,
      label: pattern,
    );

void main() {
  final course = _course();
  final now = DateTime(2026, 12, 2, 9, 30);

  test('nhật ký rỗng: chỉ gợi ý bắt đầu Bài 1', () {
    final recap = buildDailyRecap(
      now: now,
      log: const [],
      points: const [],
      course: course,
    );
    expect(recap.everStudied, isFalse);
    expect(recap.due, isEmpty);
    expect(recap.grammarRetry, isEmpty);
    expect(recap.nextLesson?.number, 1);
    expect(recap.hasReview, isFalse);
  });

  test('có học hôm qua: tóm tắt theo bài và gợi ý bài tiếp theo', () {
    final recap = buildDailyRecap(
      now: now,
      log: [
        _words(DateTime(2026, 12, 1, 20), 101, 68, 52),
        _grammar(DateTime(2026, 12, 1, 21), 'N + において', 12),
        _words(DateTime(2026, 12, 2, 8), 102, 10, 9), // hôm nay: không vào "Hôm qua"
      ],
      points: const [],
      course: course,
    );
    expect(recap.lastDay, DateTime(2026, 12, 1));
    expect(recap.lastDayIsYesterday, isTrue);
    expect(recap.lastDayLessons, hasLength(1));
    expect(
      describeRecapLesson(recap.lastDayLessons.single),
      'Bài 1: 68 từ (đúng 52), ngữ pháp N + において (12/15)',
    );
    expect(recap.nextLesson?.number, 3);
  });

  test('hôm qua không học: hiện ngày gần nhất có học', () {
    final recap = buildDailyRecap(
      now: now,
      log: [_words(DateTime(2026, 11, 29, 19), 101, 20, 15)],
      points: const [],
      course: course,
    );
    expect(recap.lastDay, DateTime(2026, 11, 29));
    expect(recap.lastDayIsYesterday, isFalse);
    expect(recap.lastDayLessons.single.lesson.number, 1);
  });

  test('thẻ đến hạn được gom theo bài, thẻ chưa đến hạn bị bỏ', () {
    final recap = buildDailyRecap(
      now: now,
      log: [_words(DateTime(2026, 12, 1), 101, 1, 1)],
      points: [
        _point('a', ['N2', 'N2 · Bài 1'], dueAt: DateTime(2026, 12, 1)),
        _point('b', ['N2', 'N2 · Bài 1'], dueAt: DateTime(2026, 12, 2, 9)),
        _point('c', ['N2', 'N2 · Bài 2'], dueAt: DateTime(2026, 11, 30)),
        _point('d', ['N2', 'N2 · Bài 2'], dueAt: DateTime(2026, 12, 3)),
        _point('e', ['Khác'], dueAt: DateTime(2026, 11, 1)),
      ],
      course: course,
    );
    expect([for (final item in recap.due) item.lesson.number], [1, 2]);
    expect([for (final item in recap.due) item.points.length], [2, 1]);
    expect(recap.dueCount, 3);
  });

  test('mẫu ngữ pháp dưới 70% cần luyện lại, đạt rồi thì biến mất', () {
    final weak = buildDailyRecap(
      now: now,
      log: [
        _grammar(DateTime(2026, 11, 30), 'N + において', 8),
        _grammar(DateTime(2026, 11, 30), 'Thể thường + わけではない', 14),
        _grammar(DateTime(2026, 11, 20), 'Thể thường + わけではない', 2), // quá 7 ngày
      ],
      points: const [],
      course: course,
    );
    expect(
      [for (final item in weak.grammarRetry) item.grammar.pattern],
      ['N + において'],
    );

    final passed = buildDailyRecap(
      now: now,
      log: [
        _grammar(DateTime(2026, 11, 30), 'N + において', 8),
        _grammar(DateTime(2026, 12, 1), 'N + において', 13),
      ],
      points: const [],
      course: course,
    );
    expect(passed.grammarRetry, isEmpty);
  });

  test('lượt học của bộ "N2 · …" được đọc thành mục từ vựng', () {
    final lesson = course.lessons.first;
    final deck = FlashcardDeck(
      id: 'deck',
      name: lesson.studyTitle,
      pointIds: const [],
      createdAt: DateTime(2026, 11, 1),
      sessions: [
        DeckSession(
          at: DateTime(2026, 12, 1, 20),
          activity: DeckActivity.flashcard,
          correct: 30,
          total: 34,
        ),
      ],
    );
    final other = FlashcardDeck(
      id: 'other',
      name: 'Bộ 1',
      pointIds: const [],
      createdAt: DateTime(2026, 11, 1),
      sessions: [
        DeckSession(
          at: DateTime(2026, 12, 1, 20),
          activity: DeckActivity.quiz,
          correct: 1,
          total: 1,
        ),
      ],
    );
    final log = courseDeckLog(course, [deck, other]);
    expect(log, hasLength(1));
    expect(log.single.lessonId, lesson.id);
    expect(log.single.kind, StudyLogEntry.words);
    expect(log.single.count, 34);
  });

  test('nhật ký lưu và đọc lại không mất dữ liệu', () {
    final entry = _grammar(DateTime(2026, 12, 1, 21), 'N + において', 12);
    final copy = StudyLogEntry.fromJson(entry.toJson());
    expect(copy.at, entry.at);
    expect(copy.lessonId, entry.lessonId);
    expect(copy.kind, entry.kind);
    expect(copy.count, entry.count);
    expect(copy.correct, entry.correct);
    expect(copy.label, entry.label);
  });

  test('từ mới hôm nay: chỉ đếm thẻ N2 được ôn lần đầu trong ngày', () {
    const scheduler = ReviewScheduler();
    final added = _point('a', ['N2', 'N2 · Bài 1']); // mới thêm vào bộ, chưa ôn
    final first = _point('b', ['N2', 'N2 · Bài 1']);
    final older = _point('c', ['N2', 'N2 · Bài 1']);
    final other = _point('d', ['Khác']);
    scheduler.apply(older, ReviewRating.good, now: DateTime(2026, 12, 1, 20));
    scheduler.apply(older, ReviewRating.good, now: DateTime(2026, 12, 2, 8));
    scheduler.apply(first, ReviewRating.again, now: DateTime(2026, 12, 2, 8));
    scheduler.apply(first, ReviewRating.good, now: DateTime(2026, 12, 2, 9));
    scheduler.apply(other, ReviewRating.good, now: DateTime(2026, 12, 2, 8));

    expect(first.firstReviewedAt, DateTime(2026, 12, 2, 8));
    expect(older.firstReviewedAt, DateTime(2026, 12, 1, 20));
    expect(countNewCourseWordsOn([added, first, older, other], now), 1);
  });
}
