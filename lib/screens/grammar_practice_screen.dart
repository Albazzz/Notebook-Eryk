import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../course.dart';

bool isCorrect(CourseExercise q, Object answer) => switch (q.type) {
  'FILL' ||
  'MEANING' ||
  'ERROR' ||
  'ORDER_STAR' => answer is int && answer == q.answerIndex,
  'FILL_TEXT' =>
    answer is String &&
        (answer.trim() == q.answerText || q.accept.contains(answer.trim())),
  'ORDER' => answer is List<int> && listEquals(answer, q.answerOrder),
  _ => false,
};

Future<void> openGrammarPractice(
  BuildContext context,
  AppState state,
  CourseLesson lesson,
  CourseGrammar grammar,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => GrammarPracticeScreen(
      grammar: grammar,
      lessonId: lesson.id,
      lessonNumber: lesson.number,
      state: state,
    ),
  ),
);

class GrammarPracticeScreen extends StatefulWidget {
  const GrammarPracticeScreen({
    super.key,
    required this.grammar,
    required this.lessonId,
    required this.lessonNumber,
    required this.state,
  });

  final CourseGrammar grammar;
  final int lessonId;
  final int lessonNumber;
  final AppState state;

  @override
  State<GrammarPracticeScreen> createState() => _GrammarPracticeScreenState();
}

class _GrammarPracticeScreenState extends State<GrammarPracticeScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _mistakes = <({int number, CourseExercise question})>[];
  final _pickedPieces = <int>[];
  late List<CourseExercise> _questions;
  List<int> _pieceOrder = [];
  int _questionIndex = 0;
  int _correct = 0;
  Object? _answer;
  bool _complete = false;

  @override
  void initState() {
    super.initState();
    _questions = widget.grammar.exercises;
    if (_questions.isNotEmpty) _pieceOrder = _shuffledPieces(_question);
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  CourseExercise get _question => _questions[_questionIndex];

  List<int> _shuffledPieces(CourseExercise question) =>
      List.generate(question.pieces.length, (index) => index)..shuffle();

  void _submit(Object answer) {
    if (_answer != null) return;
    final correct = isCorrect(_question, answer);
    setState(() {
      _answer = answer;
      if (correct) {
        _correct++;
      } else {
        _mistakes.add((number: _questionIndex + 1, question: _question));
      }
    });
    if (!correct) {
      widget.state.addCourseGrammarWeakPoint(
        widget.grammar,
        widget.lessonNumber,
      );
    }
  }

  void _submitText() {
    if (_text.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    _submit(_text.text);
  }

  void _advance() {
    if (_questionIndex + 1 == _questions.length) {
      setState(() => _complete = true);
      // Each finished round (the full set or a retry of the mistakes) goes to
      // the study log, so the daily recap can suggest patterns under 70%.
      widget.state.logCourseStudy(
        StudyLogEntry(
          at: DateTime.now(),
          lessonId: widget.lessonId,
          kind: StudyLogEntry.grammar,
          count: _questions.length,
          correct: _correct,
          label: widget.grammar.pattern,
        ),
      );
    } else {
      setState(() {
        _questionIndex++;
        _resetQuestion();
      });
    }
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _retryMistakes() {
    setState(() {
      _questions = [for (final item in _mistakes) item.question];
      _mistakes.clear();
      _questionIndex = 0;
      _correct = 0;
      _complete = false;
      _resetQuestion();
    });
  }

  void _resetQuestion() {
    _text.clear();
    _pickedPieces.clear();
    _answer = null;
    _pieceOrder = _shuffledPieces(_question);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.grammar.pattern)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _questions.isEmpty
              ? const Text('Chưa có bài tập')
              : _complete
              ? _buildResult(context)
              : _buildQuestion(context),
        ),
      ),
    ),
  );

  Widget _buildQuestion(BuildContext context) {
    final theme = Theme.of(context);
    final q = _question;
    final answer = _answer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text('Câu ${_questionIndex + 1}/${_questions.length}'),
              LinearProgressIndicator(
                value: (_questionIndex + 1) / _questions.length,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                q.type == 'ORDER' ? 'Chạm theo thứ tự để xếp câu.' : q.prompt,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              switch (q.type) {
                'FILL_TEXT' => _buildTextEntry(),
                'ORDER' => _buildOrder(),
                _ => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    for (final (index, option) in q.options.indexed)
                      OutlinedButton(
                        onPressed: answer == null ? () => _submit(index) : null,
                        style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerLeft,
                        ),
                        child: Text(option),
                      ),
                  ],
                ),
              },
              if (answer != null) ...[
                const SizedBox(height: 16),
                _AnswerDetails(question: q, correct: isCorrect(q, answer)),
              ],
            ],
          ),
        ),
        if (answer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: FilledButton(
              onPressed: _advance,
              child: const Text('Câu tiếp'),
            ),
          ),
      ],
    );
  }

  Widget _buildTextEntry() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      TextField(
        controller: _text,
        readOnly: _answer != null,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Nhập đáp án'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submitText(),
      ),
      if (_answer == null)
        FilledButton(
          onPressed: _text.text.trim().isEmpty ? null : _submitText,
          child: const Text('Kiểm tra'),
        ),
    ],
  );

  Widget _buildOrder() {
    final q = _question;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        if (_pickedPieces.isNotEmpty)
          Text(_pickedPieces.map((index) => q.pieces[index]).join(' ')),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final index in _pieceOrder)
              OutlinedButton(
                onPressed: _answer != null || _pickedPieces.contains(index)
                    ? null
                    : () => setState(() {
                        _pickedPieces.add(index);
                      }),
                child: Text(q.pieces[index]),
              ),
          ],
        ),
        if (_answer == null)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: _pickedPieces.isEmpty
                    ? null
                    : () => setState(_pickedPieces.clear),
                child: const Text('Xếp lại'),
              ),
              FilledButton(
                onPressed: _pickedPieces.length == q.pieces.length
                    ? () => _submit(List<int>.of(_pickedPieces))
                    : null,
                child: const Text('Kiểm tra'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Đúng $_correct/${_questions.length} câu',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (_mistakes.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Câu sai'),
              for (final mistake in _mistakes)
                ExpansionTile(
                  title: Text('Câu ${mistake.number}'),
                  subtitle: Text(mistake.question.prompt),
                  children: [_AnswerDetails(question: mistake.question)],
                ),
            ],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: _mistakes.isEmpty ? null : _retryMistakes,
              child: const Text('Làm lại câu sai'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Xong'),
            ),
          ],
        ),
      ),
    ],
  );
}

class _AnswerDetails extends StatelessWidget {
  const _AnswerDetails({required this.question, this.correct});

  final CourseExercise question;
  final bool? correct;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final answer = switch (question.type) {
      'FILL_TEXT' => question.answerText,
      'ORDER' => question.answerOrder.map((i) => question.pieces[i]).join(' '),
      _ => question.options[question.answerIndex!],
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          if (correct case final value?)
            Text(
              value ? 'Đúng' : 'Sai',
              style: TextStyle(
                color: value ? scheme.primary : scheme.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          Text('Đáp án đúng: $answer'),
          if (question.explanation.isNotEmpty) Text(question.explanation),
        ],
      ),
    );
  }
}
