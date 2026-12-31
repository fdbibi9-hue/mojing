/// 14 门「分开做」的独立资料：每门自己的输入提示与口径资料。
///
/// 用户口径：每门给独立页面（独立输入 + 独立口径资料 + AI 解读），
/// 不再借用别门的盘；资料实在不全的门直接删除（已删：骨卜·石卜·豆卜、神谕卡、古典神谕）。
///
/// `detail` 既是页面上的「本门口径」，也会随解读请求一起给模型（refsText），
/// 让模型按这一门的要义讲，而不是套用别门。
library;

import 'dart:convert';

import '../core/hot_text.dart' show readHotText;

class MethodNote {
  const MethodNote({required this.inputHint, required this.detail});

  /// 输入框上的提示
  final String inputHint;

  /// 本门口径资料
  final String detail;
}

const Map<String, MethodNote> kMethodNotes = {
  'mianxiang': MethodNote(
    inputHint: '上传正面清晰照片；可写想问什么（事业 / 感情 / 性格）',
    detail: '面相：三停（发际至印堂、印堂至鼻准、鼻准至颏）定早年中年晚年；'
        '五官（眉眼鼻口耳）与五岳四渎看气势；十二宫（命宫、财帛、兄弟、田宅、男女、奴仆、妻妾、疾厄、迁移、官禄、福德、父母）'
        '看宫位气色。骨相、痣相、气色与流年只作风格描述，不预言吉凶。',
  ),
  'shouxiang': MethodNote(
    inputHint: '上传手掌清晰照片（掌心朝上）；可写想问什么',
    detail: '手相：三大主线（生命线、智慧线、感情线）看走势与深浅；'
        '掌丘（金星、木星、土星、太阳、水星、月丘、第一火星、第二火星）看饱满度；'
        '掌型（方形/尖形/圆锥/长方）与指形、指纹（斗/箕）、掌色作辅助。'
        '只描述可见特征与风格，不作吉凶断言。',
  ),
  'cezi': MethodNote(
    inputHint: '写下要测的字（一个或多个），并说明所问何事',
    detail: '测字拆字：以字形体势、偏旁、笔画与当下外应取象。'
        '先观字形（上下左右结构、肥瘦长短），再看偏旁与笔画增减，'
        '结合所问之事作象意引申；不拆作定论，只给思路与风格提示。',
  ),
  'mengzhan': MethodNote(
    inputHint: '把梦尽量具体地写下来：人物、场景、情绪、醒来时的感觉',
    detail: '梦占：周公解梦、敦煌梦书与《梦林玄解》的意象分类。'
        '先取梦中主要意象（人物、动物、器物、动作、场景），'
        '再按传统意象分类作联想与情绪层面的解读，不作祸福预言。',
  ),
  'kabbalah': MethodNote(
    inputHint: '写出生年月日时与姓名（拉丁字母或中文均可），可附所问',
    detail: '卡巴拉本命：生命之树十个源质（王冠、智慧、理解、仁慈、严厉、美丽、永恒、荣耀、基础、王国）'
        '与二十二条路径、希伯来二十二字母的对应。'
        '依生辰与名字取对应源质与路径，讲灵魂路径与性格倾向；属现代神秘学体系，仅供文化研习。',
  ),
  'west-palm': MethodNote(
    inputHint: '上传手掌清晰照片（掌心朝上）',
    detail: '西方手相：四元素掌型（火、土、风、水）与八大掌丘；'
        '主线（生命、智慧、感情）与辅助线（命运线、太阳线、水星线、健康线）；'
        '印记（星纹、十字纹、岛纹）与指形、指纹。'
        '重性格与倾向描述，不作吉凶。',
  ),
  'west-face': MethodNote(
    inputHint: '上传正面清晰照片',
    detail: '西方面相 · 颅相：五官比例与轮廓、头骨凸起、面部线条与神态。'
        '按颅相学的传统分区（额、眉骨、颧、下颌等）作性格倾向描述，'
        '属历史体系，仅作文化研习与风格化描述。',
  ),
  'symbol': MethodNote(
    inputHint: '上传徽记、图腾、纹章或物件照片；可写它出现在什么场合',
    detail: '符号与徽相：徽记、图腾、纹章、动物/植物/宝石的象征与物象固有征象。'
        '先认形（形状、构成元素），再取象征义（传统纹样、纹章学配色与图形含义），'
        '结合出现场合作风格解读。',
  ),
  'crystal': MethodNote(
    inputHint: '上传晶体清晰照片；可写它是什么品类',
    detail: '水晶宝石相法：晶体形态、内含物、颜色与纹路对应的传统能量属性。'
        '先描述可见特征（晶形、色带、冰裂、包裹体），'
        '再按通行水晶体系的属性作风格化解读，不作功效承诺。',
  ),
  'sky': MethodNote(
    inputHint: '上传天象照片（云象、光晕、星空等）',
    detail: '天象征象：恒星本性、彗星、日月食、云象与光晕。'
        '按传统星占与物候的象意分类作描述，'
        '重文化意象与风格提示，不作灾异预言。',
  ),
  'horary-astro': MethodNote(
    inputHint: '写下所问之事与起问时刻（精确到小时即可）',
    detail: '卜卦占星：以问事时刻起盘，看主星、征象星、相位、宫位与应期。'
        '先定上升与月亮（问事主星），再看与所问事项对应的宫位与征象星，'
        '按相位容许度与宫位落点讲事态风格，不作成败断言。',
  ),
  'cup': MethodNote(
    inputHint: '上传杯底清晰照片（咖啡渣或茶渣）',
    detail: '杯占：咖啡渣、茶渣的形状、位置与象征图案。'
        '按杯沿到杯底的位置（近杯沿主近事、杯底主远事）与图形象意分类，'
        '作生活化的象征解读，不作定论。',
  ),
  'candle': MethodNote(
    inputHint: '上传燃烧中的蜡烛照片（火焰、烟或蜡泪）',
    detail: '烛占 · 烟占 · 蜡占：火焰形态、烟走向与蜡液凝固形状。'
        '按传统象意（火焰高矮、倾斜方向、烟的直曲、蜡泪走向）作风格描述，'
        '属民间兆占，仅供娱乐参考。',
  ),
  'electional': MethodNote(
    inputHint: '写要做的事、期望的日期范围与地点',
    detail: '择时占星：为启动事务、签约、出行与仪式择时，'
        '看行星力量、相位与上升。'
        '按传统择时原则（月亮状态、上升主星、与事项对应宫位）给出适合的时段倾向，'
        '不保证结果。',
  ),
  'geomancy': MethodNote(
    inputHint: '写下所问之事，点起卦',
    detail: '西方地占术：四母卦点阵转置得女卦，两两异或得侄卦、证人、裁决卦与调和卦。'
        '十六卦名用拉丁传统对译。裁决卦必为偶数卦。不作吉凶断言。',
  ),
  'human_design': MethodNote(
    inputHint: '填写出生年月日时与地点',
    detail: '人类图：个性盘取出生时刻，设计盘取太阳黄经倒推 88°。'
        '64 闸门从黄经 302°（水瓶 2°=41 闸门）起，每闸门 5.625°、每爻 0.9375°。'
        '类型与内在权威按通道与九中心推导。',
  ),
  'ogham': MethodNote(
    inputHint: '写下所问，选单枝或三枝',
    detail: '凯尔特欧甘：传统 20 枝树文（Beith 桦木至 Iodhadh 紫杉），不放回抽取。'
        '三枝对应现状、阻碍、指引。属树文占卜，仅供文化研习。',
  ),
  'mayan_tzolkin': MethodNote(
    inputHint: '填写要查询的公历日期',
    detail: '玛雅卓尔金历采用考古界 GMT 584283 经典相关法，不是 13 月亮梦语历。'
        '2012-12-21 = Kin 160 · 4 Ahau 黄太阳。看 Kin、音调、图腾与五维合盘。',
  ),
  'angel_numbers': MethodNote(
    inputHint: '输入 1–8 位反复看到的数字',
    detail: '天使数字：拆结构（重复、镜像、递增、主数字 11/22/33），'
        '毕达哥拉斯数根归约与逐位象征。用于自我提醒，不是科学预测。',
  ),
  'iching_west': MethodNote(
    inputHint: '写下所问，模拟三硬币六次',
    detail: '易经西传：卫礼贤传统，正面 3 反面 2，6/7/8/9 成爻。'
        '用荣格共时性读法：卦象是与内心同时出现的画面，不是推动未来的齿轮。',
  ),
  'pendulum': MethodNote(
    inputHint: '写一句能用是/否回答的问题',
    detail: '灵摆：四类摆向（顺时针肯定、逆时针暂缓、左右观察、前后换问）与摆幅强弱。'
        '反映当下身体倾向，不能代替医疗或法律决定。',
  ),
  'crystal_healing': MethodNote(
    inputHint: '写下最想调理的身心主题',
    detail: '水晶与脉轮：七脉轮身心对应，定位主导与辅助，给出天然水晶与呼吸建议。'
        '喉轮用青绿/玉绿表述。不承诺疗效，不能替代医疗。',
  ),
  'tasseography': MethodNote(
    inputHint: '写下杯中看到的形状，或留空按三区引导',
    detail: '茶叶咖啡渣：36 种欧洲传统符号，杯缘近事、杯壁中期、杯底长远。'
        '看见什么很大程度上取决于提问者的眼睛。',
  ),
  'tieban': MethodNote(
    inputHint: '填写出生年月日时与性别',
    detail: '铁板神数：太玄数口诀化四柱，推先天上下卦、后天卦与时辰八刻。'
        '本盘只给考刻框架，万二条文需人工核对，不冒充已经查出那一条。',
  ),
  'face': MethodNote(
    inputHint: '写下五官或掌纹特征，照片可选',
    detail: '面相手相：三停五岳与掌型三主线结构化盘。'
        '按《麻衣神相》《柳庄相法》框架描述可见特征，不作吉凶断言。',
  ),
  'jiemeng': MethodNote(
    inputHint: '写下梦里最记得的画面或关键词',
    detail: '周公解梦：四十余类传统意象归五行，再用时辰取梅花小象。'
        '用于理解情绪与生活提示，不能预测祸福。',
  ),
};

/// 资源热更覆盖的内置词条（`hotres/.../method_notes.json`），缺省为空。
Map<String, MethodNote> _hotMethodNotes = const {};

/// 启动时调用：读取资源包里的 `method_notes.json`，热覆盖内置词条资料。
/// 坏包/缺文件不生效，继续用内置 `kMethodNotes`。
Future<void> loadHotMethodNotes() async {
  _hotMethodNotes = const {};
  try {
    final raw = await readHotText('method_notes.json');
    if (raw == null || raw.isEmpty) return;
    final j = jsonDecode(raw);
    if (j is! Map) return;
    final mn = j['methodNotes'];
    if (mn is! Map) return;
    final m = <String, MethodNote>{};
    mn.forEach((k, v) {
      if (v is Map) {
        final hint = '${v['inputHint'] ?? ''}'.trim();
        final detail = '${v['detail'] ?? ''}'.trim();
        if (detail.isNotEmpty) {
          m['$k'] = MethodNote(
            inputHint: hint.isEmpty ? '写下你的问题或信息' : hint,
            detail: detail,
          );
        }
      }
    });
    if (m.isNotEmpty) _hotMethodNotes = m;
  } catch (_) {
    // 坏资源包不生效，用内置
  }
}

MethodNote? methodNoteOf(String id) => _hotMethodNotes[id] ?? kMethodNotes[id];
