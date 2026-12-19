/// 草稿与历史记录：存得下、读得出、坏数据不炸。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('草稿：写入 → 读回 → 清除', () async {
    expect(await DraftStore.load('shushu.liuyao'), isEmpty);
    await DraftStore.save('shushu.liuyao', {'question': '问事', 'mbtiAnswers': {'0': 1}});
    final d = await DraftStore.load('shushu.liuyao');
    expect(d['question'], '问事');
    expect((d['mbtiAnswers'] as Map)['0'], 1);
    await DraftStore.clear('shushu.liuyao');
    expect(await DraftStore.load('shushu.liuyao'), isEmpty);
  });

  test('历史：按时间倒序，最多留 50 条', () async {
    for (var i = 0; i < 60; i++) {
      await HistoryStore.add(CastHistoryEntry(
        method: 'liuyao',
        title: '六爻',
        headline: '第 $i 卦',
        input: const {},
        at: i,
      ));
    }
    final all = await HistoryStore.load();
    expect(all.length, 50);
    expect(all.first.headline, '第 59 卦');
    expect(all.last.headline, '第 10 卦');
  });

  test('历史：坏数据不炸，缺的字段给默认值', () async {
    SharedPreferences.setMockInitialValues({
      'mj.castHistory.guest': '[{"method":"liuyao"},{"nope":1},"bad"]',
    });
    final all = await HistoryStore.load();
    expect(all.length, 1);
    expect(all.first.method, 'liuyao');
    expect(all.first.headline, '');
    expect(all.first.input, isEmpty);
  });

  test('历史：可清空', () async {
    await HistoryStore.add(const CastHistoryEntry(
      method: 'qimen', title: '奇门', headline: 'x', input: {}, at: 1,
    ));
    expect((await HistoryStore.load()).length, 1);
    await HistoryStore.clear();
    expect(await HistoryStore.load(), isEmpty);
  });
}
