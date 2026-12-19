/// AI 模型与解读（服务器提供）。
///
/// 对应服务器：
/// - `/api/models` → 当前用户群组可见的模型清单（含「智能」入口，若已配置）
/// - `/api/interpret`、`/api/vedic/interpret`、`/api/shushu/interpret`、`/api/bazi/interpret`
///   → 解读正文
///
/// ## 鉴权要点（读自服务器代码，别猜）
/// 1. **同源请求免 `x-api-key`**：服务器判断 `Origin` 与请求 `Host` 是否一致，
///    一致即视为站内调用，不再校验 `INTERPRET_API_KEY`。
///    Flutter 端会随请求带上与 `MJ_API` 同源的 `Origin` / `Referer`，
///    因此无需在客户端内置任何密钥（内置密钥本身也是安全隐患）。
/// 2. **必须有登录态**：解读接口还需 `x-auth-token`，未登录返回 401。
/// 3. **积分不足返回 402**，要提示用户去签到或邀请，而不是干巴巴"失败"。
library;

import 'dart:convert';

import 'api_client.dart';
import 'auth_api.dart' show MjRewards;

/// 一个可选模型
class AiModel {
  const AiModel({
    required this.id,
    required this.label,
    this.hint,
    this.smart = false,
  });

  /// 复合 ID，形如 `模型名|source`；智能入口固定 `__smart__`
  final String id;
  final String label;

  /// 来源提示，如"讯飞"
  final String? hint;

  /// 是否为"智能"自动选路
  final bool smart;

  factory AiModel.fromJson(Map<String, dynamic> j) => AiModel(
        id: '${j['id'] ?? ''}',
        label: '${j['label'] ?? j['id'] ?? '未知'}',
        hint: j['hint']?.toString(),
        smart: j['smart'] == true || '${j['id']}' == '__smart__',
      );
}

/// 解读档位（与网页版一致：本地 / 快速 / 完整）
enum InterpretMode {
  /// 本地兜底：不联网，用内置规则生成，不耗积分
  local('local', '本地'),

  /// 快速：短提示词，响应快
  quick('quick', '快速'),

  /// 完整：长提示词，更细
  full('full', '完整');

  const InterpretMode(this.key, this.label);
  final String key;
  final String label;
}

/// 解读结果
class InterpretResult {
  const InterpretResult({
    required this.text,
    this.modelId,
    this.pointsCost,
    this.error,
  });

  final String text;
  final String? modelId;
  final int? pointsCost;

  /// 服务端返回的业务错误（如积分不足），与网络异常区分开
  final String? error;

  bool get ok => error == null && text.isNotEmpty;
}

class AiApi {
  const AiApi();

  /// 拉模型清单（带登录 token 时服务器按用户所属模型群组过滤；未登录按「其他国模」）。
  Future<List<AiModel>> models({String? token}) async {
    final data = await MjHttp.instance.getJson('/api/models', token: token);
    final list = (data is Map ? data['models'] : data);
    if (list is! List) return const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(AiModel.fromJson)
        .where((m) => m.id.isNotEmpty)
        .toList();
  }

  /// 紫微解读（`/api/interpret`，SSE）。
  ///
  /// [chart] 传 `ZiweiChart.toJson()` 再补上 `birthInfo`（年月日时支性别），
  /// 服务端 `chartToPromptText()` 需要完整的十二宫与大限；
  /// [facts] 是客户端本地算好的盘面摘要文字：若服务端校验 chart 失败会退回用它，
  /// 保证旧版字段口径变化时解读仍能进行（绝不向用户报 400）。
  Future<InterpretResult> interpretZiwei({
    required String token,
    String? requestId,
    required Map<String, dynamic> chart,
    String? facts,
    String? question,
    InterpretMode mode = InterpretMode.quick,
    String? modelId,
  }) =>
      _sse('/api/interpret', token, {
        'chart': chart,
        if (facts != null && facts.trim().isNotEmpty) 'facts': facts.trim(),
        'messages': [_userMessage(question)],
        'mode': mode == InterpretMode.full ? 'full' : 'fast',
        if (modelId != null && modelId.isNotEmpty) 'model': modelId,
      }, requestId: requestId);

  /// 八字解读（`/api/bazi/interpret`，SSE）。
  ///
  /// 服务端原来只认 `input` 重算盘；客户端已用本地引擎排好盘，
  /// 现在把本地盘面文字放 `facts` 随请求上传，服务端按事实层直接解读。
  Future<InterpretResult> interpretBazi({
    required String token,
    String? requestId,
    required Map<String, dynamic> chart,
    String? question,
    InterpretMode mode = InterpretMode.quick,
    String? modelId,
  }) {
    final facts = baziFactsFromChart(chart);
    return _sse('/api/bazi/interpret', token, {
      'facts': facts,
      'messages': [_userMessage(question)],
      'mode': mode == InterpretMode.full ? 'full' : 'fast',
      if (modelId != null && modelId.isNotEmpty) 'model': modelId,
    }, requestId: requestId);
  }

  /// 吠陀解读（`/api/vedic/interpret`，SSE）。同八字：本地盘面 via `facts`。
  Future<InterpretResult> interpretVedic({
    required String token,
    String? requestId,
    required Map<String, dynamic> chart,
    String? question,
    InterpretMode mode = InterpretMode.quick,
    String? modelId,
  }) {
    final facts = vedicFactsFromChart(chart);
    return _sse('/api/vedic/interpret', token, {
      'facts': facts,
      'messages': [_userMessage(question)],
      'mode': mode == InterpretMode.full ? 'full' : 'fast',
      if (modelId != null && modelId.isNotEmpty) 'model': modelId,
    }, requestId: requestId);
  }

  /// 术数解读（奇门/六爻/梅花等）。
  ///
  /// **服务端口径**（`app/api/shushu/interpret/route.ts`）：
  /// body = `{ input, messages, model, mode, refsText }`，
  /// 服务端会拿 `input` 自己重排一遍盘，再让模型解释盘面。
  /// 所以这里必须传**当时的排盘输入**（method / datetime / seed / numbers …），
  /// 只传结果会被判「未知术数方法」。
  ///
  /// [facts] 是本地已算出的盘面文字，走 `refsText` 通道附给模型，
  /// 保证模型讲的是屏幕上这张盘，而不是它重算出的另一张。
  Future<InterpretResult> interpretShushu({
    required String token,
    String? requestId,
    required Map<String, dynamic> input,
    required List<({String role, String content})> messages,
    String? facts,
    InterpretMode mode = InterpretMode.quick,
    String? modelId,
  }) =>
      // `/api/shushu/interpret` 是 SSE 流式端点（`data: {"delta":{"text":…}}` … `data: [DONE]`），
      // 不是 JSON——早先按 JSON 解必抛 FormatException，解读其实一直失败。
      // 业务错误（未知术数方法、图片不合规）也走 200 + SSE 文本，照常显示。
      _sse('/api/shushu/interpret', token, {
        'input': input,
        'messages': [
          for (final m in messages) {'role': m.role, 'content': m.content},
        ],
        // 服务端只认 'fast' / 其余当 'full'
        'mode': mode == InterpretMode.full ? 'full' : 'fast',
        if (facts != null && facts.isNotEmpty) 'refsText': facts,
        if (modelId != null) 'model': modelId,
      }, requestId: requestId);

  /// 紫微合盘（/api/heming，SSE 流式响应，这里收完整文本再返回）。
  ///
  /// [history] 用于追问：把上一轮完整分析作为 assistant 消息带上，上下文才连续。
  Future<InterpretResult> heming({
    required String token,
    String? requestId,
    required Map<String, dynamic> chartA,
    required Map<String, dynamic> chartB,
    String? model,
    String? question,
    List<Map<String, String>>? history,
    InterpretMode mode = InterpretMode.quick,
  }) =>
      _sse('/api/heming', token, {
        'chartA': chartA,
        'chartB': chartB,
        'mode': mode == InterpretMode.full ? 'full' : 'fast',
        if (model != null) 'model': model,
        if (question != null) 'question': question,
        if (history != null && history.isNotEmpty) 'history': history,
      }, requestId: requestId);

  /// 紫微卜卦（/api/shushu/ziwei-buqua，SSE 流式，同上收全文）。
  ///
  /// 服务端以 [method] 标识口径；datetime 为问事当地时间（YYYY-MM-DD HH:MM）。
  Future<InterpretResult> ziweiBuqua({
    required String token,
    String? requestId,
    required String datetime,
    required String? city,
    required double? longitude,
    required String gender,
    required String question,
    required String category,
    InterpretMode mode = InterpretMode.quick,
    String? model,
    List<Map<String, String>>? history,
  }) =>
      // 服务端 `app/api/shushu/ziwei-buqua/route.ts` 读的是 `input` + `messages`
      // （和 /api/shushu/interpret 同一口径），不是平铺字段——平铺会回「缺少卜卦输入」。
      _sse('/api/shushu/ziwei-buqua', token, {
        'input': {
          'method': 'ziwei-buqua',
          'datetime': datetime,
          'city': city,
          'longitude': longitude,
          'gender': gender,
          'question': question,
          'category': category,
        },
        'messages': [
          {
            'role': 'user',
            'content': question.trim().isEmpty ? '请解这一卦。' : question.trim(),
          },
          ...?history,
        ],
        'mode': mode == InterpretMode.full ? 'full' : 'fast',
        if (model != null) 'model': model,
      }, requestId: requestId);

  /// 调 SSE 端点并解析出全文；模型失败时自动切「智能」重试，前台只重试不报错。
  ///
  /// 重试策略（同一 requestId：服务端按 (userId, type, reference) 去重，不重复扣分）：
  ///  1. 先按请求体原样发（选了模型就先试该模型，没选就是智能队列）；
  ///  2. 空响应 / 可重试错误 → 去掉 model 切「智能」再试；
  ///  3. 仍失败 → 间隔 700ms 再给智能队列一次机会（网络抖动兜底）；
  ///  4. 全部失败只返回一句温和提示，不把上游报错原文甩给用户。
  Future<InterpretResult> _sse(
    String path,
    String token,
    Map<String, dynamic> body, {
    String? requestId,
  }) async {
    final hasModel = '${body['model'] ?? ''}'.trim().isNotEmpty;
    Map<String, dynamic> smartBody() =>
        Map<String, dynamic>.from(body)..remove('model');

    /// 单次请求：返回 null 表示「可重试失败」（网络异常 / 5xx / 429 / 超时）。
    /// 返回 InterpretResult 表示：成功文本、空文本、或不该重试的业务错误（登录 / 积分 / 4xx）。
    Future<InterpretResult?> attempt(Map<String, dynamic> b) async {
      try {
        final raw = await MjHttp.instance.postText(
          path,
          body: b,
          token: token,
          requestId: requestId,
          timeout: const Duration(seconds: 180),
        );
        return _parseAnswer(raw);
      } on MjApiException catch (e) {
        if (e.statusCode == 403) {
          String msg = '当前账号无权使用该模型或功能。';
          try {
            final j = jsonDecode(e.body);
            if (j is Map && j['message'] != null) msg = '${j['message']}';
          } catch (_) {}
          return InterpretResult(text: '', error: msg);
        }
        if (e.needsAuth) {
          return const InterpretResult(
            text: '',
            error: '快速和完整解读需要先登录。点右上角「登录」，登录后再试。',
          );
        }
        if (e.statusCode == 402) {
          return const InterpretResult(
            text: '',
            error: '积分不足。可以在「我的账户」每日签到，或邀请好友注册获得积分。',
          );
        }
        if (e.retryable) return null;
        // 4xx：参数/权限类错误，重试也没用（但不要把上游原文直接甩给用户）
        return InterpretResult(text: '', error: '请求未通过校验（${e.statusCode}），请重新排盘后再试。');
      } catch (_) {
        return null; // 网络异常 / 超时 → 交给重试
      }
    }

    // 1) 第一发：原样请求
    final first = await attempt(body);
    if (first != null) {
      if (first.error != null) return first;
      if (first.ok) return first;
    }
    // 2) 点选模型失败 or 空响应 → 自动切智能重试
    if (hasModel) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final second = await attempt(smartBody());
      if (second != null) {
        if (second.error != null) return second;
        if (second.ok) return second;
      }
    }
    // 3) 最后再给智能队列一次机会（网络抖动 / 上游瞬断）
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final third = await attempt(smartBody());
    if (third != null) {
      if (third.error != null) return third;
      if (third.ok) return third;
    }
    return const InterpretResult(
      text: '',
      error: 'AI 服务繁忙，已自动切换重试仍未完成，请稍后点「重试」（不重复扣分）。',
    );
  }

  /// 解析接口返回：兼容 SSE（`data: {...}` … `data: [DONE]`）与 JSON 两种形态。
  InterpretResult _parseAnswer(String raw) {
    final t = raw.trimLeft();
    if (t.startsWith('{')) {
      try {
        final data = jsonDecode(t);
        if (data is Map) {
          final text = '${data['text'] ?? data['content'] ?? data['answer'] ?? ''}';
          return InterpretResult(
            text: text,
            modelId: data['model']?.toString(),
            pointsCost: (data['points'] as num?)?.toInt(),
            error: data['error']?.toString(),
          );
        }
      } catch (_) {
        // 不是纯 JSON，继续按 SSE 解析
      }
    }
    final out = StringBuffer();
    String? model;
    var unavailable = false;
    String? err;
    for (final line in raw.split('\n')) {
      var l = line.trim();
      if (!l.startsWith('data:')) continue;
      l = l.substring(5).trim();
      if (l.isEmpty) continue;
      if (l == '[DONE]') break;
      try {
        final obj = jsonDecode(l);
        if (obj is! Map) continue;
        final delta = obj['delta'];
        if (delta is Map && delta['text'] != null) out.write('${delta['text']}');
        if (delta == null && obj['text'] != null) out.write('${obj['text']}');
        final meta = obj['meta'];
        if (meta is Map) {
          if (meta['model'] != null) model = '${meta['model']}';
          if (meta['unavailable'] == true) unavailable = true;
          if (meta['error'] != null) err = '${meta['error']}';
        }
        if (obj['error'] != null) err = '${obj['error']}';
      } catch (_) {
        // 单行解析失败跳过，不影响整体
      }
    }
    final text = out.toString();
    return InterpretResult(
      text: text,
      modelId: model,
      error: (text.trim().isEmpty && unavailable) ? null : err,
    );
  }
}


/// 解读要扣多少积分（服务端口径：ziwei 用紫微价、heming 用合盘价、其余标准价）。
/// [rw] 是 /rewards 汇总回来的定价；拿不到时用默认价（20 / 50 分）。
String interpretCostLabel(String system, InterpretMode mode, MjRewards? rw) {
  if (mode == InterpretMode.local) return '免费';
  double v;
  if (system == 'ziwei') {
    v = mode == InterpretMode.quick ? (rw?.ziweiQuick ?? 30) : (rw?.ziweiFull ?? 75);
  } else if (system == 'heming') {
    v = mode == InterpretMode.quick ? (rw?.hemingQuick ?? 60) : (rw?.hemingFull ?? 150);
  } else {
    v = mode == InterpretMode.quick ? (rw?.quick ?? 20) : (rw?.full ?? 50);
  }
  // 邮箱已验证的账号服务端按 discountRate 打折（consume → costFor(..., verified)）。
  if (rw != null && rw.emailVerified) v = v * rw.discountRate;
  final t = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  return '$t 分';
}


/// 一次「解读请求」的请求号：同一 requestId 重发，服务端按 (userId, type, reference)
/// 去重不会再扣积分（consume → alreadyProcessed）。重试不扣分就靠它。
String newRequestId() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final h = identityHashCode(Object()).toRadixString(36);
  return 'app-$t-$h';
}

/// 默认提问（用户没写追问时给模型的任务指令）。
Map<String, String> _userMessage(String? q) => {
      'role': 'user',
      'content': (q != null && q.trim().isNotEmpty)
          ? q.trim()
          : '请对这份盘面做一次完整解读：先给总体定调，再按性格、事业/学业、关系、当前阶段、可执行建议分节展开。',
    };

/// 八字：把本地 BaziChart.toJson() 转成给模型的「事实层」纯文本。
String baziFactsFromChart(Map<String, dynamic> c) {
  final b = StringBuffer();
  b.writeln('【八字命盘事实（由客户端本地排盘引擎生成，请勿质疑其正确性，只在其范围内推理）】');
  final fp = (c['fourPillars'] as List?)?.map((e) => '$e').join(' ') ?? '';
  if (fp.isNotEmpty) b.writeln('四柱：$fp');
  if (c['dayMaster'] != null) {
    b.writeln('日主：${c['dayMaster']}（${c['dayMasterElement'] ?? ''}）${c['dayMasterYinYang'] ?? ''}');
  }
  if (c['strengthNote'] != null) b.writeln('日主强弱：${c['strengthNote']}');
  final pillars = c['pillars'];
  if (pillars is List) {
    b.writeln('【四柱细节】');
    for (final p in pillars) {
      if (p is! Map) continue;
      final hs = (p['hiddenStems'] as List?)?.join('、') ?? '';
      final hg = (p['hiddenTenGods'] as List?)?.join('、') ?? '';
      b.writeln('- ${p['label'] ?? ''}柱 ${p['ganZhi'] ?? ''}｜天干十神：${p['tenGod'] ?? ''}｜藏干：$hs（$hg）｜纳音：${p['naYin'] ?? ''}');
    }
  }
  final ec = c['elementCounts'];
  if (ec is Map && ec.isNotEmpty) {
    b.writeln('五行计数（含藏干加权）：${ec.entries.map((e) => '${e.key} ${e.value}').join('，')}');
  }
  final kw = c['kongWang'];
  if (kw is List && kw.isNotEmpty) b.writeln('旬空：${kw.join('、')}');
  if (c['startAge'] != null) {
    final est = c['startAgeEstimated'] == true ? '（估算，未取节气表）' : '';
    final fw = c['forward'] == true ? '顺排' : '逆排';
    b.writeln('起运：约 ${c['startAge']} 岁 $fw$est');
  }
  final dy = c['daYun'];
  if (dy is List && dy.isNotEmpty) {
    b.writeln('【大运】');
    for (final d in dy) {
      if (d is! Map) continue;
      b.writeln('- ${d['ganZhi'] ?? ''}（${d['startAge'] ?? ''}-${d['endAge'] ?? ''} 岁，${d['tenGod'] ?? ''}）${d['isCurrent'] == true ? ' ←当前大运' : ''}');
    }
  }
  final ln = c['liuNian'];
  if (ln is List && ln.isNotEmpty) {
    b.writeln('【流年】');
    for (final l in ln) {
      if (l is! Map) continue;
      b.writeln('- ${l['year'] ?? ''} ${l['ganZhi'] ?? ''}（${l['tenGod'] ?? ''}）${l['isCurrent'] == true ? ' ←当前流年' : ''}');
    }
  }
  return b.toString().trim();
}

/// 吠陀：把本地 VedicChart.toJson() 转成给模型的「事实层」纯文本。
String vedicFactsFromChart(Map<String, dynamic> c) {
  final b = StringBuffer();
  b.writeln('【吠陀星盘事实（由客户端本地排盘引擎生成，请勿质疑其正确性，只在其范围内推理）】');
  b.writeln('上升（Lagna）：${c['lagnaName'] ?? ''}（落 ${c['lagna'] ?? ''} 宫）${c['lagnaDegree'] ?? ''}°');
  b.writeln('月亮宿（Janma Nakshatra）：${c['moonNakshatraName'] ?? ''}（第 ${(c['moonPada'] ?? '?')} 足）');
  if (c['ayanamsa'] != null) b.writeln('岁差（Ayanamsa）：${c['ayanamsa']}°（真追迹 true_citra 口径）');
  final gs = c['grahas'];
  if (gs is List) {
    b.writeln('【九曜落位】');
    for (final g in gs) {
      if (g is! Map) continue;
      b.writeln('- ${g['name'] ?? ''}：落 ${g['rashiName'] ?? ''} ${g['degree'] ?? ''}°｜第 ${g['house'] ?? ''} 宫｜${g['nakshatraName'] ?? ''} 第 ${(g['pada'] ?? '?')} 足｜${g['dignity'] ?? ''}${g['retrograde'] == true ? '｜逆行' : ''}');
    }
  }
  if (c['currentDashaLine'] != null) b.writeln('【当前运期】${c['currentDashaLine']}');
  final md = c['mahadashas'];
  if (md is List && md.isNotEmpty) {
    b.writeln('【大运序列 Vimshottari】');
    for (final m in md) {
      if (m is! Map) continue;
      b.writeln('- ${m['lordName'] ?? ''}：${m['start'] ?? ''} → ${m['end'] ?? ''}（${m['years'] ?? ''} 年）${m['isCurrent'] == true ? ' ←当前大运' : ''}');
    }
  }
  return b.toString().trim();
}

/// 紫微：把完整命盘 JSON 转成「事实层」纯文本（服务端 chart 校验不过时的兜底）。
String ziweiFactsFromChart(Map<String, dynamic> c) {
  const branch = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
  const stem = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
  final b = StringBuffer('【命盘事实（由本地排盘引擎生成，请勿质疑其正确性，只在其范围内推理）】\n');
  final bi = c['birthInfo'];
  if (bi is Map) {
    b.writeln('公历：${bi['year']}-${bi['month']}-${bi['day']} ${branch[(bi['hour'] as num?)?.toInt() ?? 0]}时｜性别：${bi['gender'] == 'male' ? '男' : '女'}');
  }
  final li = c['lunarInfo'];
  if (li is Map) {
    b.writeln('农历：${li['lunarYear'] ?? ''}年${li['lunarMonth'] ?? ''}月${li['lunarDay'] ?? ''}日｜四柱：${(li['fourPillars'] as List?)?.join(' ') ?? '—'}');
  }
  b.writeln('五行局：${c['wuxingJuName'] ?? ''}｜命宫在${branch[(c['mingGongBranch'] as num?)?.toInt() ?? 0]}｜身宫在${branch[(c['shenGongBranch'] as num?)?.toInt() ?? 0]}｜命主${c['mingZhu'] ?? '未定'}｜身主${c['shenZhu'] ?? '未定'}｜${c['yinYangGender'] ?? ''}');
  final palaces = c['palaces'];
  if (palaces is List) {
    b.writeln('【十二宫】');
    for (final p in palaces) {
      if (p is! Map) continue;
      final stars = (p['stars'] as List?) ?? const [];
      String fmt(String type) => stars
          .whereType<Map>()
          .where((s) => s['type'] == type)
          .map((s) {
            final br = s['brightnessRaw'] != null ? '(${s['brightnessRaw']})' : '';
            final h = s['siHua'] != null ? '化${s['siHua']}' : '';
            return '${s['name']}$br$h';
          })
          .join('、');
      final tags = [
        if (p['isMingGong'] == true) '命宫',
        if (p['isShenGong'] == true) '身宫',
        if (p['isEmpty'] == true) '空宫（借${p['borrowedFromName'] ?? '对宫'}${((p['borrowedStars'] as List?) ?? const []).join('、')}）',
        if (p['isCurrentDaXian'] == true) '当前大限所在宫',
      ].join('/');
      final si = p['selfSihua'];
      final self = (si is List && si.isNotEmpty)
          ? '；宫干自化：${si.map((m) => '${m['starName']}化${m['siHua']}').join('、')}'
          : '';
      final dxx = p['daXianAge'];
      final dx = dxx is List && dxx.length >= 2 ? '；本宫大限 ${dxx[0]}-${dxx[1]} 虚岁' : '';
      b.writeln('${stem[(p['stem'] as num?)?.toInt() ?? 0]}${branch[(p['branch'] as num?)?.toInt() ?? 0]} ${p['name'] ?? ''}${tags.isNotEmpty ? '【$tags】' : ''}｜主星：${fmt('major')}｜煞星：${fmt('sha')}｜辅星杂曜：${fmt('minor')}/${fmt('lucky')}$self$dx');
    }
  }
  final dxs = c['daXians'];
  if (dxs is List) {
    b.writeln('【大限】');
    for (var i = 0; i < dxs.length; i++) {
      final d = dxs[i];
      if (d is! Map) continue;
      b.writeln('第${i + 1}限 ${d['startAge']}-${d['endAge']}虚岁 行${branch[(d['palaceBranch'] as num?)?.toInt() ?? 0]}${d['palaceName'] ?? ''}');
    }
    b.writeln('当前：虚岁 ${c['currentAge'] ?? ''}，第 ${((c['currentDaXianIndex'] as num?)?.toInt() ?? 0) + 1} 限');
  }
  return b.toString().trim();
}
