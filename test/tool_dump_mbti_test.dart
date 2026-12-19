import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/mbti_bank.dart';

void main() {
  test('dump mbti.json for hot resource pack', () {
    List<Map<String, dynamic>> dump(List<MbtiQ> qs) => [
          for (final q in qs)
            {'q': q.q, 'a': q.a, 'b': q.b, 'dim': q.dim, 'aFirst': q.aFirst}
        ];
    final out = {
      'version': 1,
      'formG': dump(kMbtiFormG),
      'formM': dump(kMbtiFormM),
    };
    final dir = Directory('build/dump')..createSync(recursive: true);
    final f = File('${dir.path}/mbti.json');
    f.writeAsStringSync(jsonEncode(out));
    // ignore: avoid_print
    print('WROTE mbti ${kMbtiFormG.length}/${kMbtiFormM.length} ${f.lengthSync()}');
  });
}
