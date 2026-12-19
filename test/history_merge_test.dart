/// 云端历史并入本机：去重、倒序、封顶。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

CastHistoryEntry e(String method, int at, String headline) => CastHistoryEntry(
      method: method,
      title: method,
      headline: headline,
      input: const {},
      at: at,
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('云端历史并入本机，按 method+at 去重', () async {
    await HistoryStore.add(e('liuyao', 1, '本地'), scope: 'u1');
    await HistoryStore.merge([e('liuyao', 1, '云端同一条'), e('qimen', 2, '云端新')],
        scope: 'u1');
    final all = await HistoryStore.load(scope: 'u1');
    expect(all.length, 2);
    expect(all.first.at, 2);
    expect(all.last.headline, '本地', reason: '同一条保留本地那份');
  });

  test('合并后仍按时间倒序且不超过 50 条', () async {
    final cloud = [for (var i = 0; i < 80; i++) e('liuyao', i, 'h$i')];
    await HistoryStore.merge(cloud, scope: 'u1');
    final all = await HistoryStore.load(scope: 'u1');
    expect(all.length, 50);
    expect(all.first.at, 79);
    expect(all.last.at, 30);
  });

  test('空列表不改动本地', () async {
    await HistoryStore.add(e('liuyao', 1, '本地'), scope: 'u1');
    await HistoryStore.merge(const [], scope: 'u1');
    expect((await HistoryStore.load(scope: 'u1')).length, 1);
  });
}
