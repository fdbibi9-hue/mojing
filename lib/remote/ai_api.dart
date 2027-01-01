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

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../core/smart_model_select.dart';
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
        label: normalizeModelDisplayLabel('${j['label'] ?? j['id'] ?? '未知'}'),
        hint: j['hint']?.toString(),
        smart: j['smart'] == true || '${j['id']}' == '__smart__',
      );
}

/// 解读档位：快速 / 完整 / 墨荆专属（仅紫微斗数）。
enum InterpretMode {
  /// 快速：只依据这张盘的基本信息解读（不少于 1000 字）。
  quick('quick', '快速'),

  /// 完整：基础盘面 + 本门古籍资料目录与原文（不少于 5000 字）。
  full('full', '完整'),

  /// 墨荆专属：完整基础上加入墨荆紫微数据集，仅紫微斗数可用，价格 = 完整 × 2。
  exclusive('exclusive', '墨荆专属');

  const InterpretMode(this.key, this.label);
  final String key;
  final String label;

  /// 完整/专属都走长文模型场景与长文预算。
  bool get isFullLike => this != InterpretMode.quick;

  /// 紫微接口的 mode 字段：fast / full / exclusive。
  String get apiMode => this == InterpretMode.quick
      ? 'fast'
      : (this == InterpretMode.exclusive ? 'exclusive' : 'full');
}

/// 解读结果
class InterpretResult {
  const InterpretResult({
    required this.text,
    this.modelId,
    this.pointsCost,
    this.error,
    this.isRateLimitNotice = false,
  });

  final String text;
  final String? modelId;
  final int? pointsCost;

  /// 服务端 1 分钟 60 次全局限流冷却提示（直接展示，绝不触发自动重试）
  final bool isRateLimitNotice;

  /// 服务端返回的业务错误（如积分不足），与网络异常区分开
  final String? error;

  bool get ok => error == null && text.isNotEmpty;
}

/// AI 解读实时进度（供页面进度条与预计等待时间使用）。
class AiProgress {
  const AiProgress({
    required this.fraction,
    required this.etaSeconds,
    this.elapsedSeconds = 0,
    this.stage = '正在连接模型…',
    this.chars = 0,
  });

  /// 0.0 ~ 1.0
  final double fraction;

  /// 预计还需等待秒数（服务端 meta 估算 + 已收字数动态修正）
  final int etaSeconds;

  /// 本次请求已等待秒数
  final int elapsedSeconds;

  /// 当前阶段文案
  final String stage;

  /// 已收到正文字数
  final int chars;
}

typedef AiProgressCallback = void Function(AiProgress progress);

class AiApi {
  const AiApi();

  /// 拉模型清单（带登录 token 时服务器按用户所属模型群组过滤；未登录按「其他国模」）。
  Future<List<AiModel>> models({String? token}) async {
    final data = await MjHttp.instance.getJson('/api/models', token: token);
    final list = (data is Map ? data['models'] : data);
    if (list is! List) return const [];
    final out = list
        .whereType<Map<String, dynamic>>()
        .map(AiModel.fromJson)
        .where((m) => m.id.isNotEmpty)
        .toList();
    // 顺手缓存「按当前用户群组过滤后的清单」，供智能选模本地评分使用（清单接口，不是测活）。
    MjSmartRuntime.instance.rememberModels(
      [for (final m in out) MjSmartCandidate(id: m.id, label: m.label, smart: m.smart)],
      token,
    );
    return out;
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
    List<Map<String, String>>? history,
    bool followUp = false,
    AiProgressCallback? onProgress,
  }) =>
      _sse('/api/interpret', token, {
        'chart': chart,
        if (facts != null && facts.trim().isNotEmpty) 'facts': facts.trim(),
        'messages': followUp && history != null && history.isNotEmpty
            ? history
            : [_userMessage(question)],
        'mode': mode.apiMode,
        if (followUp) 'followUp': true,
        if (modelId != null && modelId.isNotEmpty) 'model': modelId,
      }, requestId: requestId, onProgress: onProgress);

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
    List<Map<String, String>>? history,
    bool followUp = false,
    AiProgressCallback? onProgress,
  }) {
    final facts = baziFactsFromChart(chart);
    return _sse('/api/bazi/interpret', token, {
      'facts': facts,
      'messages': followUp && history != null && history.isNotEmpty
          ? history
          : [_userMessage(question)],
      'mode': mode == InterpretMode.quick ? 'fast' : 'full',
      if (followUp) 'followUp': true,
      if (modelId != null && modelId.isNotEmpty) 'model': modelId,
    }, requestId: requestId, onProgress: onProgress);
  }

  /// 吠陀解读（`/api/vedic/interpret`，SSE）。同八字：本地盘面 via `facts`。
  Future<InterpretResult> interpretVedic({
    required String token,
    String? requestId,
    required Map<String, dynamic> chart,
    String? question,
    InterpretMode mode = InterpretMode.quick,
    String? modelId,
    List<Map<String, String>>? history,
    bool followUp = false,
    AiProgressCallback? onProgress,
  }) {
    final facts = vedicFactsFromChart(chart);
    return _sse('/api/vedic/interpret', token, {
      'facts': facts,
      'messages': followUp && history != null && history.isNotEmpty
          ? history
          : [_userMessage(question)],
      'mode': mode == InterpretMode.quick ? 'fast' : 'full',
      if (followUp) 'followUp': true,
      if (modelId != null && modelId.isNotEmpty) 'model': modelId,
    }, requestId: requestId, onProgress: onProgress);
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
    bool followUp = false,
    AiProgressCallback? onProgress,
  }) =>
      // `/api/shushu/interpret` 是 SSE 流式端点（`data: {"delta":{"text":…}}` … `data: [DONE]`），
      // 不是 JSON——早先按 JSON 解必抛 FormatException，解读其实一直失败。
      // 业务错误（未知术数方法、图片不合规）也走 200 + SSE 文本，照常显示。
      _sse('/api/shushu/interpret', token, {
        'input': input,
        'messages': [
          for (final m in messages) {'role': m.role, 'content': m.content},
        ],
        // 服务端只认 'fast' / 其余当 'full'；followUp=true 时走追问模式
        'mode': mode == InterpretMode.quick ? 'fast' : 'full',
        if (followUp) 'followUp': true,
        if (facts != null && facts.isNotEmpty) 'refsText': facts,
        if (modelId != null) 'model': modelId,
      }, requestId: requestId, onProgress: onProgress);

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
    bool followUp = false,
    AiProgressCallback? onProgress,
  }) =>
      _sse('/api/heming', token, {
        'chartA': chartA,
        'chartB': chartB,
        'mode': mode == InterpretMode.quick ? 'fast' : 'full',
        if (followUp) 'followUp': true,
        if (model != null) 'model': model,
        if (question != null) 'question': question,
        if (history != null && history.isNotEmpty) 'history': history,
      }, requestId: requestId, onProgress: onProgress);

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
    bool followUp = false,
    AiProgressCallback? onProgress,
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
        'messages': followUp && history != null && history.isNotEmpty
            ? history
            : [
                {
                  'role': 'user',
                  'content': question.trim().isEmpty ? '请解这一卦。' : question.trim(),
                },
                ...?history,
              ],
        'mode': mode == InterpretMode.quick ? 'fast' : 'full',
        if (followUp) 'followUp': true,
        if (model != null) 'model': model,
      }, requestId: requestId, onProgress: onProgress);

  /// 调 SSE 端点并解析出全文；任何模型失败 / 429 都静默切换下一个，不把上游报错甩给用户。
  ///
  /// 重试策略（同一 requestId：服务端按 (userId, type, reference) 去重，不重复扣分）：
  ///  1. 先按请求体原样发（选了模型就先试该模型，没选就是智能队列）；
  ///  2. 空响应 / 429 / 上游报错文本 / 5xx → 去掉 model 切「智能」队列换模型再试；
  ///  3. 仍失败 → 间隔后继续给智能队列机会；
  ///  4. 全部失败只返回一句温和提示，不显示 429、HTTP 状态码或上游报错原文。
  Future<InterpretResult> _sse(
    String path,
    String token,
    Map<String, dynamic> body, {
    String? requestId,
    AiProgressCallback? onProgress,
  }) async {
    final requested = '${body['model'] ?? ''}'.trim();
    final rt = MjSmartRuntime.instance;
    final rules = rt.rules;
    // 「智能」：客户端按群组 + 多维评分本地排序后点名第一名；全程不发任何测活请求。
    final smartMode =
        rules.enabled && (requested.isEmpty || requested == '__smart__');
    if (smartMode && !rt.cacheFresh(token)) {
      try {
        await models(token: token);
      } catch (_) {
        // 清单拉不到：沿用缓存；仍为空则交给服务端智能队列
      }
      // 缓存属于另一个登录态（群组可能不同）时不沿用，交给服务端智能队列。
      if (rt.models.isNotEmpty && rt.modelsToken != token) {
        rt.models = const [];
      }
    }
    final full0 = body['mode'] != 'fast' && body['mode'] != 'followup';
    final followUp0 = body['followUp'] == true;
    final scene = followUp0
        ? MjSmartScene.followUp
        : (path.contains('/shushu/') && !path.contains('ziwei-buqua')
            ? MjSmartScene.creative
            : (full0 ? MjSmartScene.full : MjSmartScene.quick));
    List<MjSmartScore> ranked() => rankSmartModels(
          rt.models,
          scene: scene,
          rules: rules,
          user: rt.userFor(full: full0 && !followUp0),
          cooldowns: rt.cooldowns,
        );
    final tried = <String>{};
    String? pickNext() {
      for (final s in ranked()) {
        if (!tried.contains(s.id)) return s.id;
      }
      return null;
    }

    final smartPick = smartMode ? pickNext() : null;
    if (smartPick != null) {
      body = Map<String, dynamic>.from(body)..['model'] = smartPick;
      tried.add(smartPick);
    } else if (requested.isNotEmpty && requested != '__smart__') {
      tried.add(requested);
    }
    final hasModel = '${body['model'] ?? ''}'.trim().isNotEmpty;
    var failoverRank = 1;

    /// 下一次尝试的请求体：统一按纯评分排序链顺延到下一顺位候选模型；
    /// 排序列表用尽或清单不可用时，退回服务端智能队列（去掉 model）。
    Map<String, dynamic> smartBody() {
      final b = Map<String, dynamic>.from(body)..remove('model');
      if (rules.enabled && rt.models.isNotEmpty && rt.modelsToken == token) {
        final next = pickNext();
        if (next != null) {
          tried.add(next);
          failoverRank++;
          b['model'] = next;
        }
      }
      return b;
    }

    String? currentSmart(Map<String, dynamic> b) {
      if (!rules.enabled) return null;
      final m = '${b['model'] ?? ''}'.trim();
      return m.isEmpty || m == '__smart__' ? null : m;
    }

    final full = body['mode'] != 'fast' && body['mode'] != 'followup';
    final followUp = body['followUp'] == true;
    final defaultEta = _estimateWaitSeconds(path, full, followUp: followUp);
    final sw = Stopwatch()..start();
    int? serverEta;
    var chars = 0;
    double firstTokenAt = 0;
    var stage = smartMode
        ? '正在按评分选用首选模型…'
        : (hasModel ? '正在连接所选模型…' : '正在按评分调度首选模型…');
    var finished = false;

    void report({bool done = false}) {
      if (onProgress == null || finished) return;
      final elapsed = sw.elapsedMilliseconds / 1000.0;
      final baseEta = (serverEta ?? defaultEta).toDouble();
      double fraction;
      int eta;
      if (done) {
        fraction = 1.0;
        eta = 0;
      } else if (chars <= 0) {
        fraction =
            (0.03 + 0.09 * (1 - math.exp(-elapsed / 8))).clamp(0.03, 0.12);
        eta = math.max(2, (baseEta - elapsed).ceil());
      } else {
        final target = _targetChars(path, full, followUp: followUp);
        fraction = (0.12 + 0.84 * (1 - math.exp(-2.2 * chars / target)))
            .clamp(0.12, 0.96);
        final activeSec = math.max(1.0, elapsed - firstTokenAt);
        final rate = chars / activeSec;
        final remain = math.max(0, target - chars);
        eta = remain == 0
            ? math.max(2, (baseEta - elapsed).ceil())
            : (remain / math.max(rate, 14)).ceil();
        eta = eta.clamp(2, 600);
      }
      onProgress(AiProgress(
        fraction: fraction.toDouble(),
        etaSeconds: eta,
        elapsedSeconds: elapsed.floor(),
        stage: stage,
        chars: chars,
      ));
    }

    final ticker = onProgress == null
        ? null
        : Timer.periodic(const Duration(milliseconds: 250), (_) {
            if (!finished) report();
          });
    report();

    Future<InterpretResult> end(InterpretResult result) async {
      if (result.ok) report(done: true);
      finished = true;
      ticker?.cancel();
      return result;
    }

    /// 单次请求：返回 null 表示「可重试失败」（网络异常 / 5xx / 429 / 空响应 / 上游报错文本）。
    /// 返回 InterpretResult 表示：成功文本、空文本、或不该重试的业务错误（登录 / 积分 / 4xx）。
    Future<InterpretResult?> attempt(
      Map<String, dynamic> b, {
      bool switching = false,
    }) async {
      chars = 0;
      firstTokenAt = 0;
      stage = switching
          ? (failoverRank >= 2
              ? '当前线路繁忙，已自动顺延至第 $failoverRank 顺位模型…'
              : '当前线路繁忙，正在自动顺延至备选模型…')
          : (smartMode
              ? '正在按评分选用首选模型…'
              : (hasModel ? '正在连接所选模型…' : '正在按评分调度首选模型…'));
      report();
      final attemptSw = Stopwatch()..start();
      // 增量扫描 SSE 行：只解析新到的完整行，避免大响应反复全量解析拖慢进度更新。
      var scanPos = 0;
      var pendingLine = '';
      var attemptChars = 0;
      try {
        final raw = await MjHttp.instance.postText(
          path,
          body: b,
          token: token,
          requestId: requestId,
          timeout: followUp
              ? const Duration(seconds: 150)
              : (full ? const Duration(seconds: 600) : const Duration(seconds: 175)),
          onData: (acc) {
            if (acc.length <= scanPos) return;
            final added = acc.substring(scanPos);
            scanPos = acc.length;
            pendingLine += added;
            final lines = pendingLine.split('\n');
            pendingLine = lines.removeLast();
            for (final line in lines) {
              final info = _parseSseProgressLine(line);
              if (info.eta != null && info.eta! > 0) serverEta = info.eta;
              if (info.phase == 'expanding') {
                stage = full
                    ? '篇幅续写扩充中，确保不少于 5000 字…'
                    : '篇幅续写扩充中，确保不少于 1000 字…';
              }
              attemptChars += info.chars;
            }
            if (attemptChars > chars) {
              chars = attemptChars;
              if (firstTokenAt <= 0) {
                firstTokenAt = attemptSw.elapsedMilliseconds / 1000.0;
              }
              report();
            }
          },
        );
        final parsed = _parseAnswer(raw);
        // 服务端全局 60 次/分钟保护冷却提示：直接展示给用户，不自动重试、不换模型
        if (parsed.isRateLimitNotice) return parsed;
        // 服务端或中转商把 429 / 限流 / 上游错误当正文或 meta 返回：一律当失败，静默换模型。
        if (parsed.ok && isRetryableAnswerText(parsed.text)) return null;
        if (parsed.error != null && isRetryableAnswerText(parsed.error!)) {
          return null;
        }
        return parsed;
      } on MjApiException catch (e) {
        if (e.statusCode == 403) {
          // 点选模型无权/不可用 → 直接换智能队列；智能队列本身无权才提示。
          if (hasModel) return null;
          String msg = '当前账号无权使用该模型或功能。';
          try {
            final j = jsonDecode(e.body);
            if (j is Map && j['message'] != null) msg = '${j['message']}';
          } catch (_) {}
          return InterpretResult(
            text: '',
            error: isRetryableAnswerText(msg) ? null : msg,
          );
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
        // 429 / 5xx / 网关超时：静默重试并切换模型，不向用户显示状态码。
        if (e.retryable) return null;
        if (e.statusCode == 400 || e.statusCode == 422) {
          return const InterpretResult(
            text: '',
            error: '请求未通过校验，请重新排盘后再试。',
          );
        }
        return null;
      } catch (_) {
        return null; // 网络异常 / 超时 / 断流 → 交给重试
      }
    }

    // 被动降级：只根据真实解读请求的结果记录成功 / 失败，不做任何测活。
    Future<InterpretResult?> tracked(Map<String, dynamic> b,
        {bool switching = false}) async {
      final used = currentSmart(b);
      final r = await attempt(b, switching: switching);
      if (used != null) {
        if (r != null && r.ok) {
          rt.markSuccess(used);
        } else if (r == null || !r.isRateLimitNotice) {
          // 业务错误（未登录 / 积分不足 / 参数错误）不算模型失败
          if (r == null) rt.markFailure(used, rules: rules);
        }
      }
      return r;
    }

    // 1) 第一发：原样请求（点选模型先试所选；智能模式先试本地评分第一名）
    final first = await tracked(body);
    if (first != null) {
      if (first.error != null) return end(first);
      if (first.ok) return end(first);
    }
    // 2) 失败 / 429 / 空响应 → 智能模式顺延到评分下一位；点选模型则切换
    if (hasModel) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final second = await tracked(smartBody(), switching: true);
      if (second != null) {
        if (second.error != null) return end(second);
        if (second.ok) return end(second);
      }
    }
    // 3) 继续顺延兜底（网络抖动 / 上游瞬断），全程不向用户展示 429 等上游报错
    for (var i = 0; i < 2; i++) {
      await Future<void>.delayed(Duration(milliseconds: i == 0 ? 700 : 1500));
      final retry = await tracked(smartBody(), switching: true);
      if (retry != null) {
        if (retry.error != null) return end(retry);
        if (retry.ok) return end(retry);
      }
    }
    return end(const InterpretResult(
      text: '',
      error: 'AI 服务繁忙，已自动切换模型重试，请稍后点「重试」。',
    ));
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
    var rateLimitedNotice = false;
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
          if (meta['rateLimited'] == true) rateLimitedNotice = true;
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
      isRateLimitNotice: rateLimitedNotice,
      error: (text.trim().isEmpty && unavailable) ? null : err,
    );
  }
}


/// 服务端未给 meta 时的初始预计等待秒数。
int _estimateWaitSeconds(String path, bool full, {bool followUp = false}) {
  // 快速不少于 1000 字（初始预估 75 秒）、完整不少于 5000 字（初始预估 260 秒）、追问约 45 秒
  if (followUp) return 45;
  return full ? 260 : 75;
}

/// 用于计算进度条比例的预计正文字数。
int _targetChars(String path, bool full, {bool followUp = false}) {
  if (followUp) return 900;
  if (path.contains('/heming')) return full ? 5500 : 1150;
  if (path.contains('ziwei-buqua')) return full ? 5500 : 1150;
  if (full) return 5500;
  return 1150;
}

/// 进度胶囊的「预计耗时」区间文案（带冗余，随已等待时间平滑收敛，不承诺过窄的单点秒数）。
String interpretEtaRangeText({
  required bool full,
  required int etaSeconds,
  required int elapsedSeconds,
  required int chars,
  bool followUp = false,
}) {
  int round5(num n) => ((n / 5).round() * 5).toInt();
  if (followUp) {
    if (chars <= 0) {
      final high = (45 - elapsedSeconds).clamp(10, 45).toInt();
      final highR = round5(high);
      final lowR = round5((highR * 0.5).clamp(5, 25));
      return '预计约 $lowR–${highR < lowR + 5 ? lowR + 5 : highR} 秒';
    }
  }
  if (chars <= 0) {
    if (full) {
      if (elapsedSeconds >= 290) return '长篇续写收尾中（确保 ≥5000 字）';
      final low = (210 - elapsedSeconds * 0.6).round().clamp(30, 210);
      final lowFinal = round5(low) < 30 ? 30 : round5(low);
      final highRaw = (320 - elapsedSeconds).round();
      final highR = round5(highRaw < 60 ? 60 : highRaw);
      final high = highR < lowFinal + 30 ? lowFinal + 30 : highR;
      return '预计约 ${_etaDurCn(lowFinal)}–${_etaDurCn(high)}';
    }
    if (elapsedSeconds >= 85) return '续写扩充篇幅中（确保 ≥1000 字）';
    final lowRaw = (45 - elapsedSeconds * 0.45).clamp(15.0, 45.0);
    final low = round5(lowRaw) < 15 ? 15 : round5(lowRaw);
    var high = round5(95 - elapsedSeconds);
    if (high > 95) high = 95;
    if (high < low + 10) high = low + 10;
    return '预计约 $low–$high 秒';
  }
  if (full && elapsedSeconds >= 290) return '长篇续写收尾中（确保 ≥5000 字）';
  if (!full && !followUp && elapsedSeconds >= 95) return '正在续写扩充篇幅，即将完成';
  if (followUp && elapsedSeconds >= 60) return '正在生成详细回答，请稍候';
  // 已出字：服务端/本地估算已留余量，这里按区间表达（下限偏紧、上限多留 ~10%+5 秒）
  final lowBase = (etaSeconds * 0.6).round();
  final lowR = (lowBase / 5).round() * 5;
  final low = lowR < 5 ? 5 : lowR;
  final highBase = (etaSeconds * 1.1 + 5).round();
  final highR = (highBase / 5).round() * 5;
  final high = highR < low + 5 ? low + 5 : highR;
  final range = high < 60 ? '$low–$high 秒' : '${_etaDurCn(low)}–${_etaDurCn(high)}';
  return '预计还需约 $range';
}

String _etaDurCn(int s) {
  if (s < 60) return '$s 秒';
  final m = s ~/ 60;
  final r = s % 60;
  return r == 0 ? '$m 分钟' : '$m分${r}秒';
}

/// 解析单行 SSE：提取正文增量字数、服务端预计等待秒数与阶段标识。
({int chars, int? eta, String? phase}) _parseSseProgressLine(String line) {
  var l = line.trim();
  if (!l.startsWith('data:')) return (chars: 0, eta: null, phase: null);
  l = l.substring(5).trim();
  if (l.isEmpty || l == '[DONE]') return (chars: 0, eta: null, phase: null);
  try {
    final obj = jsonDecode(l);
    if (obj is! Map) return (chars: 0, eta: null, phase: null);
    var chars = 0;
    int? eta;
    String? phase;
    final delta = obj['delta'];
    if (delta is Map && delta['text'] != null) {
      chars = '${delta['text']}'.length;
    }
    final meta = obj['meta'];
    if (meta is Map) {
      final e = meta['eta'];
      if (e is num && e > 0) eta = e.toInt();
      if (meta['phase'] != null) phase = '${meta['phase']}';
    }
    return (chars: chars, eta: eta, phase: phase);
  } catch (_) {
    return (chars: 0, eta: null, phase: null);
  }
}

/// 判断一段文本是否其实是可重试的上游错误/限流提示（而不是正常解读正文）。
bool isRetryableAnswerText(String text) {
  final t = text.trim();
  if (t.isEmpty) return true;
  if (t.length > 320) return false;
  return RegExp(
    r'(429|rate[\s_-]?limit|too many requests|quota|限流|请求过于频繁|额度|上游错误|渠道忙|no available channel|服务繁忙|服务暂时|解读未完成|AI\s*服务响应超时|HTTP\s*5\d\d|bad gateway|gateway time-?out|timed? out)',
    caseSensitive: false,
  ).hasMatch(t);
}

/// 把网络层异常收口成用户可读的温和提示，绝不暴露 429、状态码或堆栈。
String friendlyAiError(Object error, {String? fallback}) {
  if (error is MjApiNotConfiguredException) {
    return '联网功能尚未配置服务地址。';
  }
  if (error is MjApiException) {
    if (error.statusCode == 401) {
      return '登录状态已失效，请重新登录后再试。';
    }
    if (error.statusCode == 402) {
      return '积分不足。可以在「我的账户」每日签到，或邀请好友注册获得积分。';
    }
  }
  return fallback ?? 'AI 服务暂时繁忙，已自动重试，请稍后再试。';
}

/// 解读要扣多少积分（服务端口径：ziwei 用紫微价、heming 用合盘价、其余标准价）。
/// [rw] 是 /rewards 汇总回来的定价；拿不到时用默认价（20 / 50 分）。
/// 计算本次解读所需积分数（本地摘要返回 0）。
double? interpretCostPoints(String system, InterpretMode mode, MjRewards? rw) {
  double v;
  if (system == 'ziwei') {
    if (mode == InterpretMode.exclusive) {
      final f = rw?.ziweiFull ?? 75;
      v = rw?.ziweiExclusive ?? f * 2;
    } else if (mode == InterpretMode.quick) {
      v = rw?.ziweiQuick ?? 30;
    } else {
      v = rw?.ziweiFull ?? 75;
    }
  } else if (system == 'heming') {
    v = mode == InterpretMode.quick ? (rw?.hemingQuick ?? 60) : (rw?.hemingFull ?? 150);
  } else {
    v = mode == InterpretMode.quick ? (rw?.quick ?? 20) : (rw?.full ?? 50);
  }
  // 邮箱已验证的账号服务端按 discountRate 打折（consume → costFor(..., verified)）。
  if (rw != null && rw.emailVerified) v = v * rw.discountRate;
  return v;
}

String interpretCostLabel(String system, InterpretMode mode, MjRewards? rw) {
  final v = interpretCostPoints(system, mode, rw);
  if (v == null || v <= 0) return '免费';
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
    b.writeln('【大运序列 星宿大运】');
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
