import 'package:flutter_test/flutter_test.dart';
import '../lib/engine/shushu/models.dart';
import '../lib/widgets/shushu_result_view.dart';

/// 盘面区块转换：网页端六种区块的映射必须稳。
///
/// 这些断言盯的是「结构」而不是文案：区块顺序、类型、九宫格解析、
/// 六爻表是否上→初。版式改动不该悄悄把结构改坏。
void main() {
  test('sections 一律转成 kv，且保留标题与键值顺序', () {
    const r = ShushuResult(
      kind: 'meihua',
      title: '梅花易数',
      headline: '山水蒙 · 二爻动',
      sections: [
        ShushuSection(
          title: '卦象',
          rows: [
            ShushuRow('本卦', '山水蒙'),
            ShushuRow('互卦', '地雷复'),
          ],
        ),
      ],
    );
    final b = blocksOf(r);
    expect(b.first, isA<KvBlock>());
    expect(b.whereType<KvBlock>().length, 1);
    final kv = b.first as KvBlock;
    expect(kv.title, '卦象');
    expect(kv.items.map((e) => e.$1).toList(), ['本卦', '互卦']);
    expect(kv.items.first.$2, '山水蒙');
  });

  test('六爻按上 → 初排列，动爻带「动」标记', () {
    const r = ShushuResult(
      kind: 'liuyao',
      title: '六爻',
      headline: '地天泰',
      sections: [],
      lines: [
        YaoLine(yang: true, moving: false, position: 1, ganZhi: '甲子', relation: '妻财'),
        YaoLine(yang: false, moving: true, position: 2, ganZhi: '乙丑', relation: '官鬼'),
      ],
    );
    final t = blocksOf(r).whereType<TableBlock>().single;
    expect(t.head.first, '爻位');
    expect(t.rows.first.first, '二爻');
    expect(t.rows.first[1], '阴 · 动');
    expect(t.rows.last.first, '初爻');
  });

  test('九宫格首行当宫位标签，余下当主文与副文', () {
    const r = ShushuResult(
      kind: 'qimen',
      title: '奇门',
      headline: '阳遁三局',
      sections: [],
      grid: [
        '1宫\n太乙 · 天蓬',
        '2宫\n天芮 · 死门\n九天 · 丙/丁',
        '3宫',
        '4宫', '5宫', '6宫', '7宫', '8宫', '9宫',
      ],
    );
    final g = blocksOf(r).whereType<GridBlock>().single;
    expect(g.cols, 3);
    expect(g.cells.length, 9);
    expect(g.cells[0].head, '1宫');
    expect(g.cells[0].main, '太乙 · 天蓬');
    expect(g.cells[1].main, '天芮 · 死门');
    expect(g.cells[1].sub, '九天 · 丙/丁');
    expect(g.cells[2].main, '3宫');
    expect(g.cells[2].head, '');
  });

  test('口径说明一定出现在最后，不会被吞掉', () {
    const r = ShushuResult(
      kind: 'ziwei',
      title: 'x',
      headline: 'y',
      sections: [],
      disclaimer: '口径：以立春分年。',
    );
    final b = blocksOf(r);
    expect(b.last, isA<TextBlock>());
    expect((b.last as TextBlock).text, contains('立春'));
  });
}
