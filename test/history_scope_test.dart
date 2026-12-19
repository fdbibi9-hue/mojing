/// 历史记录按账号分桶；草稿不受影响。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('不同账号的历史互不串', () async {
    await HistoryStore.add(
      const CastHistoryEntry(
          method: 'liuyao', title: '六爻', headline: '甲的卦', input: {}, at: 1),
      scope: 'userA',
    );
    await HistoryStore.add(
      const CastHistoryEntry(
          method: 'liuyao', title: '六爻', headline: '乙的卦', input: {}, at: 2),
      scope: 'userB',
    );

    final a = await HistoryStore.load(scope: 'userA');
    final b = await HistoryStore.load(scope: 'userB');
    expect(a.length, 1);
    expect(b.length, 1);
    expect(a.first.headline, '甲的卦');
    expect(b.first.headline, '乙的卦');
  });

  test('未登录落 guest，不污染账号历史', () async {
    await HistoryStore.add(const CastHistoryEntry(
        method: 'qimen', title: '奇门', headline: '游客', input: {}, at: 1));
    expect((await HistoryStore.load()).length, 1);
    expect((await HistoryStore.load(scope: 'userA')), isEmpty);
  });

  test('清空只清当前账号', () async {
    await HistoryStore.add(
      const CastHistoryEntry(
          method: 'liuyao', title: '六爻', headline: 'A', input: {}, at: 1),
      scope: 'userA',
    );
    await HistoryStore.add(
      const CastHistoryEntry(
          method: 'liuyao', title: '六爻', headline: 'B', input: {}, at: 1),
      scope: 'userB',
    );
    await HistoryStore.clear(scope: 'userA');
    expect(await HistoryStore.load(scope: 'userA'), isEmpty);
    expect((await HistoryStore.load(scope: 'userB')).length, 1);
  });
}
