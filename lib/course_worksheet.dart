import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'course.dart';

const _wordsPerPage = 12;
const _boxSize = 110.0;
const _ink = Color(0xff242424);
const _muted = Color(0xff595959);
final _kanji = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff々]');

Future<List<Uint8List>> renderLessonWorksheet(CourseLesson lesson) async {
  final pageCount = (lesson.words.length / _wordsPerPage).ceil();
  final pages = <Uint8List>[];
  for (var page = 0; page < pageCount; page++) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xffffffff), BlendMode.src);
    _paintText(
      canvas,
      'Tiếng Nhật N2 · ${lesson.title} · trang ${page + 1}/$pageCount',
      const Offset(40, 40),
      const TextStyle(color: _ink, fontSize: 29, fontWeight: FontWeight.bold),
      maxWidth: 1160,
    );
    final words = lesson.words.skip(page * _wordsPerPage).take(_wordsPerPage);
    for (final (index, word) in words.indexed) {
      _drawWordRow(canvas, word, 108.0 + index * 132);
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(1240, 1754);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Không tạo được ảnh trang vở');
        pages.add(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }
  return pages;
}

void _drawWordRow(Canvas canvas, CourseWord word, double top) {
  _paintText(
    canvas,
    word.word,
    Offset(40, top),
    const TextStyle(color: _ink, fontSize: 32, fontWeight: FontWeight.bold),
  );
  _paintText(
    canvas,
    word.reading,
    Offset(40, top + 39),
    const TextStyle(color: _muted, fontSize: 20),
  );
  _paintText(
    canvas,
    word.hanViet,
    Offset(40, top + 64),
    const TextStyle(color: _muted, fontSize: 18),
  );
  _paintText(
    canvas,
    word.meaning,
    Offset(40, top + 88),
    const TextStyle(color: _ink, fontSize: 20),
    maxLines: 2,
  );

  final stroke = Paint()
    ..color = const Color(0xff929292)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final guide = Paint()
    ..color = const Color(0xffc9c9c9)
    ..strokeWidth = 1;
  for (var cell = 0; cell < 6; cell++) {
    final left = 540.0 + cell * _boxSize;
    final box = Rect.fromLTWH(left, top, _boxSize, _boxSize);
    canvas.drawRect(box, stroke);
    for (var dash = 6.0; dash + 6 < _boxSize; dash += 12) {
      canvas.drawLine(
        Offset(left + dash, box.center.dy),
        Offset(left + dash + 6, box.center.dy),
        guide,
      );
      canvas.drawLine(
        Offset(box.center.dx, top + dash),
        Offset(box.center.dx, top + dash + 6),
        guide,
      );
    }
    if (cell == 0) {
      final kanji = _kanji.firstMatch(word.word)?.group(0);
      final text = kanji ?? (word.reading.isEmpty ? word.word : word.reading);
      final sample = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: _ink.withValues(alpha: .15),
            fontSize: kanji == null ? 24 : 76,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: _boxSize - 8);
      sample.paint(
        canvas,
        box.center - Offset(sample.width / 2, sample.height / 2),
      );
      sample.dispose();
    }
  }
}

void _paintText(
  Canvas canvas,
  String text,
  Offset offset,
  TextStyle style, {
  double maxWidth = 480,
  int maxLines = 1,
}) {
  if (text.isEmpty) return;
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: maxLines,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  painter.paint(canvas, offset);
  painter.dispose();
}
