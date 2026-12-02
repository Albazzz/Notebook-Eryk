import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import '../course.dart';
import '../models.dart';

/// Lần mở app đầu tiên trong ngày: nếu hôm nay có thẻ N2 đến hạn hoặc mẫu ngữ
/// pháp nên luyện lại, hiện một banner trên màn đầu tiên. Mỗi ngày chỉ hiện một
/// lần (ngày đã nhắc lưu ở `courseRecapShownOn`), tắt được trong Cài đặt.
class CourseRecapBanner extends StatefulWidget {
  const CourseRecapBanner({super.key, required this.state});

  final AppState state;

  static const shownOnKey = 'courseRecapShownOn';

  @override
  State<CourseRecapBanner> createState() => _CourseRecapBannerState();
}

class _CourseRecapBannerState extends State<CourseRecapBanner> {
  bool _checked = false;
  String? _message;

  static String _dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  Future<void> _check() async {
    final state = widget.state;
    if (!state.courseRecapReminder) return;
    final now = DateTime.now();
    final today = _dayKey(now);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(CourseRecapBanner.shownOnKey) == today) return;
    final CourseData course;
    try {
      course = await CourseRepository.loadN2();
    } catch (error) {
      debugPrint('[NoteEryk][Course] recap skipped: $error');
      return;
    }
    final recap = buildDailyRecap(
      now: now,
      log: state.courseStudyLog(course),
      points: state.weakPoints,
      course: course,
    );
    if (!mounted || !recap.hasReview || !state.courseRecapReminder) return;
    await prefs.setString(CourseRecapBanner.shownOnKey, today);
    if (!mounted) return;
    setState(() {
      _message =
          'Hôm nay có ${recap.dueCount} thẻ N2 cần ôn và '
          '${recap.grammarRetry.length} mẫu ngữ pháp nên luyện lại.';
    });
  }

  void _close() => setState(() => _message = null);

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    // Wait until saved progress is loaded; widget tests that never call
    // initialize() therefore never see the banner.
    if (!_checked && state.storageReady) {
      _checked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
    final message = _message;
    if (message == null || !state.courseRecapReminder) {
      return const SizedBox.shrink();
    }
    return MaterialBanner(
      leading: const Icon(Icons.today_outlined),
      content: Text(message),
      actions: [
        TextButton(onPressed: _close, child: const Text('Để sau')),
        TextButton(
          onPressed: () {
            _close();
            state.goTo(AppDestination.course);
          },
          child: const Text('Xem'),
        ),
      ],
    );
  }
}
