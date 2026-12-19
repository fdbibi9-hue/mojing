/// 本地模板解读：离线、不耗积分、不调模型，按盘面结构拼出的固定文案。
///
/// 目标：每一篇 ≥ 1000 字（用户 2026-12-15 要求「本地出字至少 1k」）。
/// 只陈述盘面事实 + 读法提示，不做确定性论断。
library;

import 'dart:convert';

import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/constants.dart';
import '../engine/types.dart';
import '../engine/vedic/vedic_engine.dart';
import '../update/app_updater.dart' show readHotText;

const String _tail = '【怎么读这份本地模板】'
    '本页由本地规则引擎按盘面结构自动拼出，不联网、不调用模型、不耗积分：'
    '先看命身二宫与五行局定基调，再看十二宫的星曜组合与庙旺利陷，'
    '四化（禄、权、科、忌）告诉你力气落在哪一宫，大限告诉你十年一换的节奏。'
    '盘面是结构，不是判决：同一颗星落在不同的宫、不同的亮度，意思差得很远；'
    '本页只作盘面要点提示，不构成预测，也不替代你自己的判断。'
    '若要看更细的推演与可执行建议，可以切到「快速」或「完整」解读（需要登录并消耗积分）。';

/// 紫微斗数（也用于合盘 / 卜卦的单盘部分）。
String ziweiLocalText(
  ZiweiChart c, {
  String title = '紫微斗数',
  String? intro,
}) {
  final hot = _hotOf('ziwei');
  if (hot != null && (title == '紫微斗数')) return hot;
  final b = StringBuffer();
  b.writeln('【本地模板 · $title】');
  if (intro != null && intro.trim().isNotEmpty) b.writeln(intro.trim());
  b.writeln('农历 ${c.lunarInfo.lunarYear} 年 ${c.lunarInfo.lunarMonth} 月 '
      '${c.lunarInfo.lunarDay} 日生；命宫在${kEarthlyBranches[c.mingGongBranch]}，'
      '身宫在${kEarthlyBranches[c.shenGongBranch]}；五行局：${c.wuxingJuName}；'
      '命主 ${c.mingZhu ?? '—'}，身主 ${c.shenZhu ?? '—'}；${c.yinYangGender ?? ''}。');
  b.writeln('当前虚岁 ${c.currentAge} 岁，行至第 ${c.currentDaXianIndex + 1} 大限。');
  b.writeln('');
  b.writeln('十二宫要点：');
  for (final p in c.palaces) {
    final hint = _palaceHint[p.name] ?? '';
    final stars = p.stars.map((s) {
      final br = s.brightnessRaw?.label ?? '';
      final hua = s.siHua != null ? '化${s.siHua!.label}' : '';
      return '${s.name}${br.isEmpty ? '' : '($br)'}${hua.isEmpty ? '' : '[$hua]'}';
    }).join('、');
    final tags = [
      if (p.isMingGong) '命宫',
      if (p.isShenGong) '身宫',
      if (p.isCurrentDaXian) '当前大限',
    ].join('/');
    final body = stars.isNotEmpty
        ? stars
        : (p.isEmpty
            ? '空宫（借对宫${p.borrowedFromName ?? ''}${(p.borrowedStars ?? const []).isEmpty ? '' : '：${p.borrowedStars!.join('、')}'}）'
            : '无主星');
    b.writeln('· ${kHeavenlyStems[p.stem]}${kEarthlyBranches[p.branch]} '
        '${p.name}${hint.isEmpty ? '' : '（$hint）'}${tags.isEmpty ? '' : '（$tags）'}：$body');
  }
  final hua = <String>[];
  for (final p in c.palaces) {
    for (final s2 in p.stars) {
      if (s2.siHua != null) hua.add('化${s2.siHua!.label}·${s2.name}（${p.name}）');
    }
  }
  if (hua.isNotEmpty) {
    b.writeln('');
    b.writeln('生年四化落宫：${hua.join('；')}。');
  }
  b.writeln('');
  final dx = c.daXians
      .map((d) =>
          '${d.startAge}–${d.endAge}岁 ${kHeavenlyStems[d.stem]}${kEarthlyBranches[d.branch]}${d.isCurrent ? '（当前）' : ''}')
      .join('；');
  if (dx.isNotEmpty) b.writeln('大限排布：$dx。');
  b.writeln('');
  b.writeln('读法提示：十二宫从命宫起，顺逆按阳男阴女、阴男阳女排布；'
      '看盘先找命宫、身宫与三方四正，再看四化落在哪一宫（禄主资源、权主掌控、科主名声、忌主执着）。'
      '星曜亮度以庙旺得利平不陷为序，庙旺得力、落陷减力；空宫借对宫主星看，力量按七成计。'
      '这些是通行口径的复述，具体断语要结合整套盘面与当下运势，不能只看一颗星。');
  b.writeln('');
  b.writeln(_tail);
  return b.toString();
}

/// 宫位一句话提示（本地模板用，不是断语）。
const Map<String, String> _palaceHint = {
  '命宫': '性格与格局底色',
  '兄弟': '手足与同辈',
  '夫妻': '伴侣与亲密关系',
  '子女': '子女缘与创作',
  '财帛': '进财方式与用钱习惯',
  '疾厄': '体质与耗损点',
  '迁移': '外出际遇与环境',
  '仆役': '朋友与合作伙伴',
  '交友': '朋友与合作伙伴',
  '官禄': '事业与工作方式',
  '田宅': '居所与家业',
  '福德': '精神世界与福分',
  '父母': '长辈与文书长辈缘',
};

/// 四柱八字。
String baziLocalText(BaziChart c) {
  final hot = _hotOf('bazi');
  if (hot != null) return hot;
  final b = StringBuffer();
  String n(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  final dm = kHeavenlyStems[fixIndex(c.dayMaster, 10)];
  final e = c.elementCounts;
  b.writeln('【本地模板 · 四柱八字】');
  b.writeln('${c.birthInfo.year} 年 ${c.birthInfo.month} 月 ${c.birthInfo.day} 日 '
      '${c.birthInfo.hour} 时生（${c.birthInfo.gender == 'female' ? '女' : '男'}）。');
  b.writeln('四柱：年柱 ${c.year.ganZhi}（${c.year.tenGod.label}·${c.year.naYin}）'
      '、月柱 ${c.month.ganZhi}（${c.month.tenGod.label}·${c.month.naYin}）'
      '、日柱 ${c.day.ganZhi}（日元）'
      '、时柱 ${c.hour.ganZhi}（${c.hour.tenGod.label}·${c.hour.naYin}）。');
  b.writeln('日主 $dm（${c.dayMasterElement}）。${c.strengthNote}');
  b.writeln('五行计数：木 ${n(e['木'] ?? 0)} · 火 ${n(e['火'] ?? 0)} · 土 ${n(e['土'] ?? 0)}'
      ' · 金 ${n(e['金'] ?? 0)} · 水 ${n(e['水'] ?? 0)}；旬空 ${c.kongWang.join('、')}。');
  String hid(Pillar p) {
    final parts = <String>[];
    for (var i = 0; i < p.hiddenStems.length; i++) {
      final g = kHeavenlyStems[fixIndex(p.hiddenStems[i], 10)];
      final tg = i < p.hiddenTenGods.length ? p.hiddenTenGods[i].label : '';
      parts.add('$g${tg.isEmpty ? '' : '($tg)'}');
    }
    return parts.join('、');
  }
  b.writeln('藏干：年柱 ${hid(c.year)}；月柱 ${hid(c.month)}；日柱 ${hid(c.day)}；时柱 ${hid(c.hour)}。');
  b.writeln('');
  if (c.daYunList.isNotEmpty) {
    b.writeln('大运（${c.forward ? '顺行' : '逆行'}，${c.startAge} 岁起运'
        '${c.startAgeEstimated ? '·估算' : ''}）：');
    for (final d in c.daYunList) {
      b.writeln('· ${d.startAge}–${d.endAge}岁 ${d.ganZhi}（${d.tenGod.label}）'
          '${d.isCurrent ? '（当前）' : ''}');
    }
  }
  if (c.liuNianList.isNotEmpty) {
    b.writeln('');
    b.writeln('流年（近期）：${c.liuNianList.take(8).map((y) => '${y.year} ${y.ganZhi}·${y.tenGod.label}${y.isCurrent ? '（当前）' : ''}').join('；')}。');
  }
  b.writeln('');
  b.writeln('读法提示：十神以日主为我——比肩劫财为同我，食神伤官为我生，'
      '偏财正财为我克，七杀正官为克我，偏印正印为生我。'
      '先看月令定旺衰，再看全局寒暖燥湿，然后看大运流年引动。'
      '五行缺什么不等于要补什么，要结合日主喜忌来看；'
      '八字讲的是五行气机的平衡与流通，不是宿命。');
  b.writeln('补充：年柱看根、月柱看苗、日柱看花、时柱看果，四柱各主人生不同阶段；'
      '天干透出的十神是显性的性格与际遇，藏干里的十神是潜在的动力。'
      '大运十年一换、流年每年一换，两者与原来的四柱发生刑冲合害，'
      '就是一年里起伏的来源。读盘时把四柱当成一张表，横向看五行分布，纵向看十神关系。');
  b.writeln('');
  b.writeln(_tail);
  return b.toString();
}

/// 吠陀占星（Jyotish）。
String vedicLocalText(VedicChart c) {
  final hot = _hotOf('vedic');
  if (hot != null) return hot;
  final b = StringBuffer();
  final nk = kNakshatras[c.moonNakshatra];
  b.writeln('【本地模板 · 吠陀占星】');
  b.writeln('上升 ${c.lagnaName} ${c.lagnaDegree.toStringAsFixed(2)}°；'
      '月宿 ${nk.$1}（${nk.$2}）第 ${c.moonPada} 足；当前运期：${c.currentDashaLine}。');
  b.writeln('岁差（Ayanamsa）：${c.ayanamsa.toStringAsFixed(2)}°。');
  b.writeln('');
  b.writeln('九曜落宫：');
  for (final g in c.grahas) {
    b.writeln('· ${g.name}：第 ${g.house} 宫 · ${g.rashiName} '
        '${g.degreeInRashi.toStringAsFixed(1)}° · ${g.nakshatraName}·第${g.pada}足'
        '${g.dignity == null ? '' : ' · ${g.dignity}'}'
        '${g.isRetrograde ? ' · 逆行' : ''}');
  }
  b.writeln('');
  if (c.mahadashas.isNotEmpty) {
    b.writeln('大运（Mahadasha）：');
    for (final m in c.mahadashas.take(9)) {
      final s = '${m.start.year}-${m.start.month.toString().padLeft(2, '0')}';
      final e = '${m.end.year}-${m.end.month.toString().padLeft(2, '0')}';
      b.writeln('· ${m.lordName} ${s} → ${e}（${m.years.toStringAsFixed(1)} 年）'
          '${m.isCurrent ? '（当前）' : ''}');
    }
  }
  b.writeln('');
  b.writeln('读法提示：先看上升与月宿定盘性，再看九曜落宫与庙旺，'
      '结合当前大运与流年判断重心。');
  b.writeln('');
  b.writeln(_tail);
  return b.toString();
}


// ---------------------------------------------------------------------------
// 热更资源覆盖：资源包（zip）里的 local_templates.json 可以整体替换三篇本地模板。
// 开场动画后的 AppUpdater 把资源包下载校验并切 current 后，调用 loadHot 载入。
// 没资源包 / 读失败 → 用上面的内置模板（绝不因热更失败影响可用性）。
// ---------------------------------------------------------------------------
Map<String, String> _hotTemplates = const {};

/// 载入热更资源包里的 local_templates.json（没有就保持内置）。
Future<void> loadHotLocalTemplates() async {
  _hotTemplates = const {};
  try {
    final raw = await readHotText('local_templates.json');
    if (raw == null || raw.isEmpty) return;
    final j = jsonDecode(raw);
    if (j is! Map) return;
    final lt = j['localTemplates'];
    if (lt is! Map) return;
    final m = <String, String>{};
    lt.forEach((k, v) {
      final t = '$v';
      if (t.trim().isNotEmpty) m['$k'] = t;
    });
    if (m.isNotEmpty) _hotTemplates = m;
  } catch (_) {
    // 坏资源包不生效，用内置
  }
}

String? _hotOf(String key) {
  final t = _hotTemplates[key];
  return (t == null || t.trim().isEmpty) ? null : t;
}
