import 'package:flutter_test/flutter_test.dart';
import 'package:noteeryk/course.dart';
import 'package:noteeryk/screens/grammar_practice_screen.dart';

void main() {
  for (final type in ['FILL', 'MEANING', 'ERROR', 'ORDER_STAR']) {
    test('$type checks the selected option', () {
      final q = CourseExercise.fromJson({
        'type': type,
        'options': ['a', 'b', 'c', 'd'],
        'answerIndex': 1,
      });
      expect(isCorrect(q, 1), isTrue);
      expect(isCorrect(q, 0), isFalse);
    });
  }

  test('FILL_TEXT trims input and accepts alternatives', () {
    final q = CourseExercise.fromJson({
      'type': 'FILL_TEXT',
      'answerText': 'において',
      'accept': ['に於いて'],
    });
    expect(isCorrect(q, ' において '), isTrue);
    expect(isCorrect(q, 'に於いて'), isTrue);
    expect(isCorrect(q, 'における'), isFalse);
  });

  test('ORDER checks the ordered piece indices', () {
    final q = CourseExercise.fromJson({
      'type': 'ORDER',
      'pieces': ['において', '開会式は', '行われます。', '体育館'],
      'answerOrder': [1, 3, 0, 2],
    });
    expect(isCorrect(q, [1, 3, 0, 2]), isTrue);
    expect(isCorrect(q, [0, 1, 2, 3]), isFalse);
  });
}
