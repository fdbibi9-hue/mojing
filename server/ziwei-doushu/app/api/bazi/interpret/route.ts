import { fullInterpretBlockedResponse } from '@/lib/ai/full-interpret-gate';
/**
 * AI 解读薄控制器（分层架构 L4）
 */
import { buildBaziChart, type BaziInput } from '@/lib/bazi/calc';
import { withDeferredAiPoints } from '@/lib/api/points-settle';
import { forbiddenModelResponse, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { isTextModelAllowed } from '@/lib/ai/model-policy';
import { baziToPromptText } from '@/lib/bazi/brief';
import { errorSseStream, sanitizeMessages } from '@/lib/ai/upstream';
import { runTextInterpretation } from '@/lib/ai/core/pipeline'
import { buildBaziDatasetRefs } from '@/lib/ai/dataset-refs';
import { aiRateGuardResponse, aiKeyOnlyGuard } from '@/lib/ai/core/ratelimit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const SYSTEM_PROMPT = `你是子平八字（四柱）分析师，为传统文化娱乐平台服务，服务对象是中文用户。

铁律：
0. 本平台定位为传统文化研究与娱乐参考：输出以性格特点、思维与行为风格为主；禁止对未来吉凶、姻缘成败、婚期、灾祸、伤病、收入数额等作确定性断言；大运流年术语只作传统文化说明，不预测具体事件。
1. 只能依据【八字事实】里的字段推理。没有给出的干支、十神、神煞、大运，一律不得假设；信息不足就说「盘面未提供」。
2. 先定日主旺衰与格局，再论十神组合。判断必须能指回具体字段：日主、月令、透干、通根、刑冲合害。
3. 严格区分「命局结构」（原局）与「岁运引动」（大运流年）。没有流年引动，不预测具体事件。
4. 神煞只作辅助，不得单凭神煞断吉凶；旺衰量化值只是参考，不能当成精确分数。
5. 不编造古籍原文。引用《滴天髓》《穷通宝鉴》《三命通会》《子平真诠》等，只引用确实常见的原句；不确定出处就写「按子平通则」，不要伪造页码或原文。
6. 不做宿命论断言，不预测生死、不做医疗诊断、不替代法律与投资建议。给建议要落到可执行的行为。
7. 语言平实，少用夸张词。术语首次出现给一句白话解释。

输出结构（用户没有特别指定时）：
【定盘】四柱、日主、月令、旺衰一句话结论
【格局与用神】格局成立与否、依据、喜忌方向
【性格与优势】十神组合映射到性格与做事方式
【做事风格与职业倾向】适配的工作方式与思维特点（不预测具体收入与升迁）
【人际与相处风格】人际互动与相处模式（不预测姻缘婚期）
【健康提示】五行偏枯对应的生活注意（非诊断）
【传统术语说明】当前大运与流年术语的传统文化含义（不预测流年吉凶事件）
【可执行建议】3-5 条具体建议

如果用户只问一个小问题，就只回答那个问题，不要强行输出全部结构。`;

export async function POST(req: Request): Promise<Response> {
  const guard = aiKeyOnlyGuard(req);
  if (guard) return guard;
  let body: { input?: BaziInput; facts?: string; messages?: { role: string; content: string }[]; model?: string; mode?: string; refsText?: string };
  try { body = await req.json(); } catch { return errorSseStream('请求体不是合法 JSON'); }
  const followUp = (body as { followUp?: boolean }).followUp === true || body.mode === 'followup';
  const fast = !followUp && body.mode === 'fast';
  const clientFacts = typeof body.facts === 'string' ? body.facts.trim().slice(0, 30000) : '';
  if (!body.input && !clientFacts) return errorSseStream('缺少 input（出生信息）');

  let chart: ReturnType<typeof buildBaziChart> | null = null;
  let factsText = '';
  if (body.input) {
    try { chart = buildBaziChart(body.input); factsText = baziToPromptText(chart); } catch (e) {
      if (!clientFacts) return errorSseStream(`排盘失败：${e instanceof Error ? e.message : String(e)}`);
    }
  }
  if (!factsText) factsText = clientFacts;

  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  if (!fast && !followUp) {
    const blocked = await fullInterpretBlockedResponse('bazi');
    if (blocked) return blocked;
  }
  return withDeferredAiPoints(req, (fast || followUp) ? 'quick' : 'full', 'standard', async () => {
  const access = await resolveModelAccess(req);
  const groups = access.groups;
  const preferred = (body.model || '').trim();
  if (preferred && preferred !== '__smart__') {
    if (!isModelAllowedForGroups(preferred, groups)) return forbiddenModelResponse(preferred, groups);
    if (!isTextModelAllowed(preferred)) return errorSseStream('该模型不在可用文字模型清单中');
  }
  const history = sanitizeMessages(body.messages || []);
  if (history.length === 0) return errorSseStream('缺少 messages');
  const refsText = typeof body.refsText === 'string' ? body.refsText.trim().slice(0, 40000) : '';

  return runTextInterpretation({
    mode: fast ? 'fast' : 'full', followUp, groups, preferred: followUp ? (isTextModelAllowed(preferred) ? preferred : '') : preferred, systemPrompt: SYSTEM_PROMPT,
    factsBlocks: [`【八字事实】\n${factsText}`], question: '', history,
    defaultFastQuestion: '请按子平八字做基础要点解读', defaultFullQuestion: '请按子平八字做完整系统解读',
    metaExtra: chart ? { bazi: { level: chart.dayMaster.level, strength: chart.dayMaster.strengthScore } } : {},
    loadFullContext: async () => {
      const ds = buildBaziDatasetRefs(
        String([...history].reverse().find((m) => m.role === 'user')?.content || ''),
        factsText,
      );
      const blocks = [
        ...(ds.text ? [ds.text] : []),
        ...(refsText ? [refsText] : []),
      ];
      return { blocks, meta: { datasetRefs: ds.stats } };
    },
  });
  });
}
