import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:noteeryk/app_state.dart';
import 'package:noteeryk/course.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

void main() {
  test('loads the bundled course in lesson order', () {
    final source = File('assets/courses/jlas_n2.json').readAsStringSync();
    final course = CourseData.fromJson(
      jsonDecode(source) as Map<String, dynamic>,
    );

    expect(course.units, hasLength(6));
    expect(course.lessons, hasLength(30));
    final first = course.lessons.first;
    expect(first.number, 1);
    expect(first.words, isNotEmpty);
    expect(course.lessonById(first.id), same(first));
  });

  testWidgets('creates six worksheet images and reuses the notebook', (
    tester,
  ) async {
    final state = AppState()..autoSave = false;
    addTearDown(state.dispose);
    final root = Directory.systemTemp.createTempSync('n2-worksheet-test-');
    addTearDown(() => root.deleteSync(recursive: true));
    final provider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _WorksheetPathProvider(root.path);
    addTearDown(() => PathProviderPlatform.instance = provider);

    final notebook = await tester.runAsync(() async {
      final course = await CourseRepository.loadN2();
      final lesson = course.lessons.first;
      final results = await Future.wait([
        state.courseWorksheet(lesson),
        state.courseWorksheet(lesson),
      ]);
      expect(results.last, same(results.first));
      return results.first;
    });
    expect(state.notebooks, [notebook]);
    expect(notebook!.pages, 6);
    for (var page = 1; page <= notebook.pages; page++) {
      final path = state.pageImages[notebook.id]![page]!.single;
      final png = ByteData.sublistView(File(path).readAsBytesSync());
      expect(png.getUint32(16), 1240);
      expect(png.getUint32(20), 1754);
    }
  });
}

class _WorksheetPathProvider extends PathProviderPlatform {
  _WorksheetPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
