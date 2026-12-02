import 'package:flutter/material.dart';

import '../app_state.dart';
import '../course.dart';
import '../furigana.dart';
import '../models.dart';
import '../widgets/common.dart';
import 'deck_library_screen.dart';
import 'grammar_practice_screen.dart';
import 'review_screen.dart';

class CourseScreen extends StatefulWidget {
  const CourseScreen({super.key, required this.state, this.active = true});

  final AppState state;
  final bool active;

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  Future<CourseData>? _course;
  CourseLesson? _selected;
  bool _recapOpen = true;

  void _openLesson(CourseLesson lesson, {required bool wide}) {
    if (wide) {
      setState(() => _selected = lesson);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Khoá N2')),
          body: SafeArea(
            child: CourseLessonView(
              state: widget.state,
              lesson: lesson,
              pushed: true,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    return FutureBuilder<CourseData>(
      future: _course ??= CourseRepository.loadN2(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Không mở được khoá học'),
                TextButton(
                  onPressed: () => setState(() {
                    _course = CourseRepository.loadN2();
                  }),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final course = snapshot.requireData;
        final state = widget.state;
        final now = DateTime.now();
        // A new word counts once it is studied for the first time today, not
        // when "Học bài này" adds the lesson's cards to the library.
        final newToday = countNewCourseWordsOn(state.weakPoints, now);
        final selected = _selected ?? course.lessons.first;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final list = ListView(
          key: const PageStorageKey('course-lessons'),
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final unit in course.units) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  unit.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final lesson in unit.lessons)
                ListTile(
                  selected: wide && lesson == selected,
                  title: Text(lesson.title),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${lesson.words.length} từ · ${lesson.grammar.length} mẫu ngữ pháp',
                      ),
                      _LessonProgress(state: state, lesson: lesson),
                    ],
                  ),
                  onTap: () => _openLesson(lesson, wide: wide),
                ),
            ],
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    course.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    'Hôm nay: $newToday/${state.courseDailyWordGoal} từ mới',
                  ),
                ],
              ),
            ),
            _DailyRecapCard(
              recap: buildDailyRecap(
                now: now,
                log: state.courseStudyLog(course),
                points: state.weakPoints,
                course: course,
              ),
              open: _recapOpen,
              onToggle: () => setState(() => _recapOpen = !_recapOpen),
              onReview: (points) => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ReviewScreen(state: state, initialQueue: points),
                ),
              ),
              onPractice: (lesson, grammar) =>
                  openGrammarPractice(context, state, lesson, grammar),
              onOpenLesson: (lesson) => _openLesson(lesson, wide: wide),
            ),
            Expanded(
              child: wide
                  ? Row(
                      children: [
                        SizedBox(width: 320, child: list),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: CourseLessonView(
                            state: widget.state,
                            lesson: selected,
                          ),
                        ),
                      ],
                    )
                  : list,
            ),
          ],
        );
      },
    );
  }
}

class CourseLessonView extends StatefulWidget {
  const CourseLessonView({
    super.key,
    required this.state,
    required this.lesson,
    this.pushed = false,
  });

  final AppState state;
  final CourseLesson lesson;
  final bool pushed;

  @override
  State<CourseLessonView> createState() => _CourseLessonViewState();
}

class _CourseLessonViewState extends State<CourseLessonView> {
  bool _openingWorksheet = false;

  Future<void> _openWorksheet() async {
    setState(() => _openingWorksheet = true);
    final state = widget.state;
    final lesson = widget.lesson;
    try {
      final notebook = await state.courseWorksheet(lesson);
      if (!mounted || widget.lesson.id != lesson.id) return;
      if (widget.pushed) Navigator.of(context).pop();
      state.open(notebook, page: 1);
    } catch (error) {
      if (mounted) showAppSnack(context, 'Không mở được trang vở: $error');
    } finally {
      if (mounted) setState(() => _openingWorksheet = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final lesson = widget.lesson;
    final dialogue = lesson.dialogue;
    return DefaultTabController(
      key: ValueKey(lesson.id),
      length: dialogue == null ? 2 : 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lesson.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ListenableBuilder(
                  listenable: state,
                  builder: (context, _) =>
                      _LessonProgress(state: state, lesson: lesson),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilledButton(
                      onPressed: _openingWorksheet
                          ? null
                          : () {
                              final deck = state.openCourseLessonDeck(lesson);
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DeckDetailScreen(
                                    state: state,
                                    deck: deck,
                                  ),
                                ),
                              );
                            },
                      child: const Text('Học bài này'),
                    ),
                    OutlinedButton(
                      onPressed: _openingWorksheet ? null : _openWorksheet,
                      child: Text(
                        _openingWorksheet
                            ? 'Đang tạo trang vở…'
                            : 'Mở thành trang vở',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          TabBar(
            tabs: [
              const Tab(text: 'Từ vựng'),
              const Tab(text: 'Ngữ pháp'),
              if (dialogue != null) const Tab(text: 'Hội thoại'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                ListView.builder(
                  itemCount: lesson.words.length,
                  itemBuilder: (context, index) =>
                      _WordTile(word: lesson.words[index]),
                ),
                ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: lesson.grammar.length,
                  itemBuilder: (context, index) {
                    final grammar = lesson.grammar[index];
                    return _GrammarCard(
                      grammar: grammar,
                      onPractice: () =>
                          openGrammarPractice(context, state, lesson, grammar),
                    );
                  },
                ),
                if (dialogue != null) _DialogueList(dialogue: dialogue),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ "Hôm nay học gì": tóm tắt buổi học gần nhất và các việc nên làm hôm nay.
class _DailyRecapCard extends StatelessWidget {
  const _DailyRecapCard({
    required this.recap,
    required this.open,
    required this.onToggle,
    required this.onReview,
    required this.onPractice,
    required this.onOpenLesson,
  });

  final DailyRecap recap;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<List<WeakPoint>> onReview;
  final void Function(CourseLesson lesson, CourseGrammar grammar) onPractice;
  final ValueChanged<CourseLesson> onOpenLesson;

  static String _date(DateTime day) =>
      '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final lastDay = recap.lastDay;
    final next = recap.nextLesson;
    final suggestions = <Widget>[
      for (final item in recap.due)
        _RecapAction(
          icon: Icons.style_outlined,
          text: 'Bài ${item.lesson.number}: ${item.points.length} thẻ đến hạn',
          action: 'Ôn ngay',
          onPressed: () => onReview(item.points),
        ),
      for (final item in recap.grammarRetry)
        _RecapAction(
          icon: Icons.replay_outlined,
          text:
              'Luyện lại ${item.grammar.pattern} '
              '(lần trước ${item.last.correct}/${item.last.count})',
          action: 'Luyện',
          onPressed: () => onPractice(item.lesson, item.grammar),
        ),
      if (next != null)
        _RecapAction(
          icon: Icons.play_circle_outline,
          text: recap.everStudied
              ? 'Học tiếp ${next.title}'
              : 'Bắt đầu ${next.title}',
          action: 'Mở bài',
          onPressed: () => onOpenLesson(next),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Card(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.today_outlined),
              title: const Text('Hôm nay học gì'),
              subtitle: open
                  ? null
                  : Text(
                      recap.hasReview
                          ? '${recap.dueCount} thẻ cần ôn · '
                                '${recap.grammarRetry.length} mẫu nên luyện lại'
                          : 'Không có thẻ đến hạn',
                    ),
              trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
              onTap: onToggle,
            ),
            if (open)
              ConstrainedBox(
                // Keep the lesson list visible on short screens.
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .32,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    if (recap.everStudied) ...[
                      Text(
                        lastDay == null
                            ? 'Trước hôm nay'
                            : recap.lastDayIsYesterday
                            ? 'Hôm qua (${_date(lastDay)})'
                            : 'Lần học gần nhất (${_date(lastDay)})',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      if (recap.lastDayLessons.isEmpty)
                        Text('Chưa có buổi học nào trước hôm nay.', style: muted)
                      else
                        for (final item in recap.lastDayLessons)
                          Text(describeRecapLesson(item)),
                      const SizedBox(height: 12),
                    ],
                    Text('Hôm nay nên', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    if (suggestions.isEmpty)
                      Text('Đã ôn hết, đã học hết các bài.', style: muted)
                    else
                      ...suggestions,
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecapAction extends StatelessWidget {
  const _RecapAction({
    required this.icon,
    required this.text,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
        TextButton(onPressed: onPressed, child: Text(action)),
      ],
    ),
  );
}

class _LessonProgress extends StatelessWidget {
  const _LessonProgress({required this.state, required this.lesson});

  final AppState state;
  final CourseLesson lesson;

  @override
  Widget build(BuildContext context) {
    final deck = state.courseLessonDeck(lesson);
    if (deck == null) return const Text('Chưa học');
    final points = state.pointsForDeck(deck);
    final now = DateTime.now();
    // ReviewScheduler sets lastReviewedAt for every answer, including Again.
    final reviewed = points
        .where((point) => point.lastReviewedAt != null)
        .length;
    final due = points
        .where((point) => !(point.dueAt?.isAfter(now) ?? true))
        .length;
    return Text('Đã học $reviewed/${points.length} · Cần ôn: $due');
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({required this.word});

  final CourseWord word;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readingStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final spans = word.reading.isEmpty
        ? const <FuriganaSpan>[]
        : alignFurigana(word.word, word.reading);
    final title = spans.isEmpty
        ? Text(word.word, style: theme.textTheme.titleLarge)
        : Semantics(
            label: '${word.word}, ${word.reading}',
            child: ExcludeSemantics(
              child: Wrap(
                children: [
                  for (var i = 0; i <= spans.length; i++) ...[
                    if ((i == 0 ? 0 : spans[i - 1].end) <
                        (i == spans.length ? word.word.length : spans[i].start))
                      _Ruby(
                        base: word.word.substring(
                          i == 0 ? 0 : spans[i - 1].end,
                          i == spans.length ? word.word.length : spans[i].start,
                        ),
                        readingStyle: readingStyle,
                      ),
                    if (i < spans.length)
                      _Ruby(
                        base: word.word.substring(spans[i].start, spans[i].end),
                        reading: spans[i].reading,
                        readingStyle: readingStyle,
                      ),
                  ],
                ],
              ),
            ),
          );
    final subtitle = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (spans.isEmpty && word.reading.isNotEmpty)
          Text(word.reading, style: readingStyle),
        if (word.hanViet.isNotEmpty)
          Text(word.hanViet.toUpperCase(), style: readingStyle),
        Text(word.meaning),
      ],
    );
    if (word.exampleJa.isEmpty && word.exampleVi.isEmpty) {
      return ListTile(title: title, subtitle: subtitle);
    }
    return ExpansionTile(
      title: title,
      subtitle: subtitle,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      children: [
        if (word.exampleJa.isNotEmpty) Text(word.exampleJa),
        if (word.exampleVi.isNotEmpty) Text(word.exampleVi),
      ],
    );
  }
}

class _Ruby extends StatelessWidget {
  const _Ruby({required this.base, this.reading = '', this.readingStyle});

  final String base;
  final String reading;
  final TextStyle? readingStyle;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(reading.isEmpty ? ' ' : reading, style: readingStyle),
      Text(base, style: Theme.of(context).textTheme.titleLarge),
    ],
  );
}

class _GrammarCard extends StatelessWidget {
  const _GrammarCard({required this.grammar, required this.onPractice});

  final CourseGrammar grammar;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(
            grammar.pattern,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (grammar.meaning.isNotEmpty) Text(grammar.meaning),
          if (grammar.exampleJa.isNotEmpty) Text(grammar.exampleJa),
          if (grammar.exampleVi.isNotEmpty) Text(grammar.exampleVi),
          if (grammar.note.isNotEmpty) Text(grammar.note),
          if (grammar.exercises.isEmpty)
            Text(
              'Chưa có bài tập',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          else
            OutlinedButton(
              onPressed: onPractice,
              child: Text('Luyện tập (${grammar.exercises.length} câu)'),
            ),
        ],
      ),
    ),
  );
}

class _DialogueList extends StatelessWidget {
  const _DialogueList({required this.dialogue});

  final CourseDialogue dialogue;

  @override
  Widget build(BuildContext context) {
    final roles = {for (final role in dialogue.roles) role.code: role};
    return ListView.builder(
      itemCount: dialogue.lines.length,
      itemBuilder: (context, index) {
        final line = dialogue.lines[index];
        final role = roles[line.role];
        return ExpansionTile(
          title: Text(
            role?.nameVi ?? line.role,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(line.ja),
          expandedAlignment: Alignment.centerLeft,
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            if (line.vi.isNotEmpty) Text(line.vi),
            for (final chunk in line.chunks)
              Text('${chunk.surface} — ${chunk.meaning}'),
          ],
        );
      },
    );
  }
}
