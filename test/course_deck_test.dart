import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noteeryk/app_state.dart';
import 'package:noteeryk/course.dart';
import 'package:noteeryk/screens/course_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final source = File('assets/courses/jlas_n2.json').readAsStringSync();
  final course = CourseData.fromJson(
    jsonDecode(source) as Map<String, dynamic>,
  );
  final lesson = course.lessons.first;

  test('opening an N2 lesson twice reuses its deck and weak points', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    addTearDown(state.dispose);
    final deck = state.openCourseLessonDeck(lesson);
    final pointCount = state.weakPoints.length;
    expect(deck.pointIds, hasLength(68));
    expect(
      state.pointsForDeck(deck).any((point) => point.hanViet.isNotEmpty),
      isTrue,
    );

    expect(state.openCourseLessonDeck(lesson), same(deck));
    expect(state.decks, [deck]);
    expect(state.weakPoints, hasLength(pointCount));
    await state.flushPersistence();
  });

  testWidgets('lesson opens a deck and its flashcard shows Hán Việt', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState()..autoSave = false;
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CourseLessonView(state: state, lesson: lesson),
        ),
      ),
    );
    await tester.tap(find.text('Học bài này'));
    await tester.pumpAndSettle();
    expect(find.text(lesson.studyTitle), findsOneWidget);
    await tester.tap(find.text('Flashcard'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flashcard-tap')));
    await tester.pumpAndSettle();
    expect(find.text('Mặt sau'), findsOneWidget);
    expect(find.text(lesson.words.first.hanViet), findsOneWidget);
  });
}
