/// AI 解读历史：写入 / 读回 / 分桶 / 上限 / 删除 / 清空 / 坏数据不炸。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('AI 历史：写入 → 读回（倒序）→ 删除 → 清空', () async {
    await AiHistoryStore.add(
      method: 'ziwei',
      title: '紫微斗数',
      mode: 'quick',
      text: '第一条解读正文',
      scope: 'u1',
    );
    await AiHistoryStore.add(
      method: 'bazi',
      title: '四柱八字',
      mode: 'local',
      text: '  第二条解读正文  ',
      scope: 'u1',
    );
    final all = await AiHistoryStore.load(scope: 'u1');
    expect(all.length, 2);
    expect(all.first.title, '四柱八字');
    expect(all.first.text, '第二条解读正文');
    expect(all.first.snippet, '第二条解读正文');
    final id = all.first.id;
    await AiHistoryStore.remove(id, scope: 'u1');
    expect((await AiHistoryStore.load(scope: 'u1')).length, 1);
    await AiHistoryStore.clear(scope: 'u1');
    expect(await AiHistoryStore.load(scope: 'u1'), isEmpty);
  });

  test('AI 历史：按账号分桶互不干扰', () async {
    await AiHistoryStore.add(
      method: 'ziwei', title: '甲', mode: 'quick', text: '甲的记录', scope: 'u1');
    final guest = await AiHistoryStore.load(scope: 'guest');
    expect(guest, isEmpty);
    expect((await AiHistoryStore.load(scope: 'u1')).length, 1);
  });

  test('AI 历史：最多 100 条，超出丢最老的', () async {
    for (var i = 0; i < 105; i++) {
      await AiHistoryStore.add(
        method: 'ziwei', title: '第 $i 条', mode: 'quick', text: '正文 $i', scope: 'cap');
    }
    final all = await AiHistoryStore.load(scope: 'cap');
    expect(all.length, AiHistoryStore.max);
    expect(all.last.title, '第 5 条');
  });

  test('AI 历史：空正文不入库；坏数据不炸', () async {
    expect(
      await AiHistoryStore.add(method: 'ziwei', title: '空', mode: 'quick', text: '   '),
      isNull,
    );
    SharedPreferences.setMockInitialValues({
      'mj.aiHistory.guest': 'not-json',
    });
    expect(await AiHistoryStore.load(), isEmpty);
  });
}
