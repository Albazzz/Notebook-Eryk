import 'package:flutter_test/flutter_test.dart';
import 'package:noteeryk/grammar_lookup.dart';

void main() {
  const pattern = GrammarEntry(pattern: 'N + において', meaning: 'tại');

  test('matches the Japanese part of a pattern', () {
    expect(findInText('会議において説明する', [pattern]), [pattern]);
    expect(findInText('こんにちは', [pattern]), isEmpty);
  });

  test('orders by longest matching variant and caps the results', () {
    const longer = GrammarEntry(
      pattern: '<địa điểm / ngày>から ／ V + において説明する',
      meaning: 'giải thích tại',
    );
    const short = GrammarEntry(pattern: '〜説明', meaning: 'giải thích');
    const single = GrammarEntry(pattern: 'N + で', meaning: 'ở');
    expect(
      findInText('会議において説明する', [
        short,
        pattern,
        longer,
        single,
        short,
        short,
        short,
      ]),
      [longer, pattern, short, short, short],
    );
    expect(findInText('家で', [single]), isEmpty);
  });
}
