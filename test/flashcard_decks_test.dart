import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noteeryk/app_state.dart';
import 'package:noteeryk/flashcard_decks.dart';
import 'package:noteeryk/models.dart';
import 'package:noteeryk/screens/deck_library_screen.dart';
import 'package:noteeryk/widgets/paged_point_picker.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

WeakPoint _word(
  String id,
  String title, {
  String reading = '',
  String hanViet = '',
  String meaning = '',
}) => WeakPoint(
  id: id,
  title: title,
  kind: WeaknessKind.vocabulary,
  content: meaning,
  reminder: '',
  note: '',
  tags: const [],
  notebookId: 'n',
  notebookTitle: 'Vở',
  page: 1,
  ocrText: '',
  createdAt: DateTime(2026),
  reading: reading,
  hanViet: hanViet,
);

final _words = [
  _word('a', '仮設', reading: 'かせつ', hanViet: 'GIẢ THIẾT', meaning: 'tạm thời'),
  _word('b', '被災', reading: 'ひさい', hanViet: 'BỊ TAI', meaning: 'bị thiên tai'),
  _word('c', '発電', reading: 'はつでん', hanViet: 'PHÁT ĐIỆN', meaning: 'phát điện'),
  _word('d', '受け入れる', reading: 'うけいれる', meaning: 'tiếp nhận'),
  _word('e', 'ばったり', reading: 'ばったり', meaning: 'tình cờ'),
];

void main() {
  test('split into balanced decks', () {
    final points = [for (var i = 0; i < 45; i++) _word('$i', 'w$i')];
    final decks = splitIntoDecks(points, 20);
    expect(decks.map((deck) => deck.length), [15, 15, 15]);
    expect(decks.expand((deck) => deck).toSet().length, 45);
    expect(splitIntoDecks(points.take(7).toList(), 20).single.length, 7);
    final shuffled = splitIntoDecks(
      points,
      20,
      shuffle: true,
      random: math.Random(3),
    );
    expect(shuffled.expand((deck) => deck).toSet().length, 45);
  });

  test('quiz uses the chosen fields and only valid cards', () {
    final quiz = buildQuiz(
      _words,
      ask: {QuizField.meaning},
      answer: QuizField.kanji,
      random: math.Random(1),
    );
    // ばったり has no kanji, so it cannot be answered with the Kanji field.
    expect(quiz.map((q) => q.point.id).toSet(), {'a', 'b', 'c', 'd'});
    for (final question in quiz) {
      expect(question.prompt, question.point.content);
      expect(question.correctText, question.point.title);
      expect(question.options.length, 4);
      expect(question.options.toSet().length, 4);
    }

    // A kana-only word has no Kanji layout, and asking its word while the
    // answer is its identical reading would give the answer away.
    final layouts = quizLayoutsFor(_words[4]);
    expect(
      layouts.where(
        (layout) =>
            layout.$2 == QuizField.kanji ||
            layout.$1.any((line) => line.$1 == QuizField.kanji),
      ),
      isEmpty,
    );
    expect(
      quizLayoutsFor(
        _words[4],
        ask: {QuizField.word},
        answer: QuizField.reading,
      ),
      isEmpty,
    );

    final random = buildQuiz(_words, random: math.Random(2));
    expect(random, isNotEmpty);
    for (final question in random) {
      expect(question.ask, isNot(question.answer));
    }

    // Several question fields, like the front of a flashcard.
    // (発電 is left out: its Han-Viet equals its meaning, so that line is
    // hidden to avoid giving the answer away.)
    final multi = buildQuiz(
      _words.take(2).toList(),
      ask: {QuizField.word, QuizField.hanViet},
      answer: QuizField.meaning,
      random: math.Random(3),
    );
    expect(multi, hasLength(2));
    for (final question in multi) {
      expect(question.promptLines.map((line) => line.$1), [
        QuizField.word,
        QuizField.hanViet,
      ]);
      expect(question.correctText, question.point.content);
    }
  });

  test('deck JSON round trip and today suggestion', () {
    final deck =
        FlashcardDeck(
          id: 'd1',
          name: 'Bộ 1',
          pointIds: ['a', 'b'],
          createdAt: DateTime(2026, 1, 1),
        )..record(
          DeckSession(
            at: DateTime(2026, 1, 2, 9),
            activity: DeckActivity.quiz,
            correct: 3,
            total: 4,
          ),
          ['b'],
        );
    final copy = FlashcardDeck.fromJson(deck.toJson());
    expect(copy.pointIds, ['a', 'b']);
    expect(copy.wrongCounts, {'b': 1});
    expect(copy.lastOf(DeckActivity.quiz)?.accuracy, .75);

    final fresh = FlashcardDeck(
      id: 'd2',
      name: 'Bộ 2',
      pointIds: ['c'],
      createdAt: DateTime(2026, 1, 1),
    );
    expect(deckForToday([copy, fresh], DateTime(2026, 1, 2)), fresh);
    expect(deckForToday([copy], DateTime(2026, 1, 2)), isNull);
    expect(deckForToday([copy], DateTime(2026, 1, 3)), copy);
  });

  test('app state splits decks and skips deleted cards', () {
    SharedPreferences.setMockInitialValues({'autoSave': false});
    final state = AppState()..autoSave = false;
    addTearDown(state.dispose);
    state.weakPoints = List.of(_words);
    final decks = state.createSplitDecks(_words, maxSize: 2, shuffle: false);
    expect(decks.map((deck) => deck.name), ['Bộ 1', 'Bộ 2', 'Bộ 3']);
    expect(state.pointIdsInDecks, {'a', 'b', 'c', 'd', 'e'});
    state.deleteWeakPoints(['a']);
    expect(state.pointsForDeck(decks.first).map((p) => p.id), ['b']);
  });

  testWidgets('quiz saves each answer and resumes the same questions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'autoSave': false});
    final state = AppState()
      ..autoSave = false
      ..quizAskFields = {QuizField.meaning}
      ..quizAnswerField = QuizField.reading;
    addTearDown(state.dispose);
    state.weakPoints = List.of(_words);
    final deck = state.createDeck('Bộ N2', _words.take(4));

    await tester.pumpWidget(
      MaterialApp(
        home: DeckDetailScreen(state: state, deck: deck),
      ),
    );
    await tester.tap(find.text('Quiz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bắt đầu 4 câu'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn đáp án đúng · Cách đọc'), findsOneWidget);
    expect(find.text('1/4'), findsOneWidget);

    // A correct answer no longer jumps to the next question by itself.
    final prompt = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data)
        .whereType<String>()
        .firstWhere(
          (text) => _words.take(4).any((word) => word.content == text),
        );
    final point = _words.firstWhere((word) => word.content == prompt);
    await tester.tap(find.text(point.reading).first);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('1/4'), findsOneWidget);
    expect(find.textContaining('Chính xác'), findsOneWidget);
    final session = deck.sessions.single;
    expect(session.correct, 1);
    expect(session.total, 1);
    final nextQuestion = session.quiz!.questions[1];

    // Leave before tapping Continue. The answered question stays graded, and
    // the actual prompt and option order survive reopening the route.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục Quiz'));
    await tester.pumpAndSettle();
    expect(find.text('2/4'), findsOneWidget);
    final promptLines = nextQuestion['promptLines'] as List;
    expect(
      find.text((promptLines.first as List).last as String),
      findsOneWidget,
    );
    final options = nextQuestion['options'] as List<String>;
    for (final (index, option) in options.indexed) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('quiz-option-$index')),
          matching: find.text(option),
        ),
        findsOneWidget,
      );
    }

    for (var question = 1; question < 4; question++) {
      // Always "don't know", then continue.
      await tester.tap(find.text('Bạn không biết?'));
      await tester.pump();
      expect(deck.sessions.single.total, question + 1);
      expect(
        deck.wrongCounts.values.fold(0, (sum, count) => sum + count),
        question,
      );
      await tester.tap(find.text(question == 3 ? 'Xem kết quả' : 'Tiếp tục'));
      await tester.pump();
    }
    expect(find.text('25%'), findsOneWidget);
    expect(deck.sessions.single.total, 4);
    expect(deck.sessions.single.quiz, isNull);
    expect(deck.wrongCounts.length, 3);
    expect(find.text('Làm lại 3 câu sai'), findsOneWidget);
  });

  testWidgets('deck page owns shuffle and starts flashcards directly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'autoSave': false});
    final state = AppState()..autoSave = false;
    addTearDown(state.dispose);
    state.weakPoints = _words
        .map((point) => WeakPoint.fromJson(point.toJson()))
        .toList();
    final deck = state.createDeck('Bộ N2', state.weakPoints.take(3));

    await tester.pumpWidget(
      MaterialApp(
        home: DeckDetailScreen(state: state, deck: deck),
      ),
    );
    await tester.tap(find.text('Trộn ngẫu nhiên'));
    await tester.pump();
    expect(state.flashcardShuffle, isTrue);

    await tester.tap(find.text('Flashcard').first);
    await tester.pumpAndSettle();
    // No card-selection page: the session starts with the whole deck.
    expect(find.text('Tạo phiên flashcard'), findsNothing);
    expect(find.text('Ôn tập · 1/3'), findsOneWidget);

    await tester.tap(find.text('Chưa nhớ'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    final session = deck.sessions.single;
    expect(session.total, 1);
    expect(session.correct, 0);
    final missedId = session.flashcards!.missedIds.single;
    expect(deck.wrongCounts, {missedId: 1});
    expect(
      state.weakPoints.singleWhere((point) => point.id == missedId).lapses,
      1,
    );

    await tester.tap(find.text('Tiếp tục Flashcard'));
    await tester.pumpAndSettle();
    expect(find.text('Ôn tập · 2/3'), findsOneWidget);
    final nextId = session.flashcards!.remainingIds.first;
    expect(
      find.text(
        state.weakPoints.singleWhere((point) => point.id == nextId).title,
      ),
      findsOneWidget,
    );
    for (var index = 0; index < 2; index++) {
      await tester.tap(find.text('Đã nhớ'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Đã ôn 3 lượt, quên 1 lượt.'), findsOneWidget);
    expect(deck.sessions.single.total, 3);
    expect(deck.sessions.single.flashcards, isNull);
    expect(deck.wrongCounts, {missedId: 1});
  });

  test(
    'answer progress and review schedules are committed to the library',
    () async {
      SharedPreferences.setMockInitialValues({'autoSave': false});
      final directory = await Directory.systemTemp.createTemp(
        'noteeryk_study_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final originalProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _StudyPathProvider(directory.path);
      addTearDown(() => PathProviderPlatform.instance = originalProvider);

      final state = AppState();
      addTearDown(state.dispose);
      await state.initialize();
      state.weakPoints = _words
          .map((point) => WeakPoint.fromJson(point.toJson()))
          .toList();
      final deck = state.createDeck('Bộ thử', state.weakPoints);
      await state.flushPersistence();

      final questions = buildQuiz(state.weakPoints, shuffle: false);
      final now = DateTime.now();
      await Future.wait([
        state.recordDeckSession(
          deck,
          DeckSession(
            at: now,
            startedAt: now,
            activity: DeckActivity.quiz,
            correct: 1,
            total: 1,
            quiz: QuizProgress(
              questions: questions
                  .map((question) => question.toJson())
                  .toList(),
              wrongIndexes: [],
              ask: {},
            ),
          ),
        ),
        state.reviewWeakPoint(
          state.weakPoints.first,
          ReviewRating.again,
          session: DeckSession(
            at: now,
            startedAt: now,
            activity: DeckActivity.flashcard,
            correct: 0,
            total: 1,
            flashcards: const FlashcardProgress(
              remainingIds: ['b', 'c'],
              missedIds: ['a'],
              selectionIds: ['a', 'b', 'c'],
            ),
          ),
        ),
        state.flushPersistence(),
      ]);

      // A fresh process can read the current file without the preferences mirror.
      SharedPreferences.setMockInitialValues({'autoSave': false});
      final reopened = AppState();
      addTearDown(reopened.dispose);
      await reopened.initialize();
      expect(reopened.weakPoints.first.lapses, 1);
      expect(reopened.standaloneReview?.flashcards?.remainingIds, ['b', 'c']);
      final savedQuiz = reopened.decks.single.sessions.single;
      expect(savedQuiz.total, 1);
      final byId = {for (final point in reopened.weakPoints) point.id: point};
      final next = QuizQuestion.restore(savedQuiz.quiz!.questions[1], byId)!;
      expect(next.point.id, questions[1].point.id);
      expect(next.options, questions[1].options);
    },
  );

  testWidgets('picker shows 10 items per page and swipes to the next', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final points = [for (var i = 1; i <= 23; i++) _word('$i', 'Từ $i')];
    var selected = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => PagedPointPicker(
              points: points,
              selectedIds: selected,
              onChanged: (ids) => setState(() => selected = ids),
            ),
          ),
        ),
      ),
    );
    expect(find.text('1–10 / 23'), findsOneWidget);
    expect(find.text('Từ 10'), findsOneWidget);
    expect(find.text('Từ 11'), findsNothing);

    await tester.tap(find.text('Chọn trang này'));
    await tester.pump();
    expect(selected.length, 10);

    await tester.fling(find.text('Từ 5'), const Offset(-600, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('11–20 / 23'), findsOneWidget);
    expect(find.text('Từ 11'), findsOneWidget);
  });
}

class _StudyPathProvider extends PathProviderPlatform {
  _StudyPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
