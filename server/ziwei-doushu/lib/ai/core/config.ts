/**
 * AI 解读内核 · 预算与超时配置（L0 纯配置层）
 * 零网络、零文件 IO；硬约束写在代码边界：快速服务端硬顶强制 ≤39s（用户端 ≤40s）。
 */
export function readList(v: string | undefined): string[] {
  return (v || '').split(',').map((s) => s.trim()).filter(Boolean);
}

function clamp(n: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, n));
}

export const AI_ARCHITECTURE_VERSION = '3.0.0';
export const timeoutMs = Math.max(5000, Number(process.env.AI_TIMEOUT_MS) || 90000);
export const firstByteMs = Math.max(3000, Number(process.env.AI_FIRST_BYTE_TIMEOUT_MS) || 25000);
const slowModels = readList(process.env.AI_SLOW_MODELS);
const slowFirstByteMs = Math.max(3000, Number(process.env.AI_SLOW_FIRST_BYTE_MS) || 90000);

export function firstByteFor(model: string): number {
  return slowModels.includes(model) ? slowFirstByteMs : firstByteMs;
}

/** 快速：目标 30 秒内完成；服务端硬预算默认 38 秒（代码强制 ≤39 秒，用户端 ≤40 秒） */
export const FAST_BUDGET_MS = clamp(Number(process.env.AI_FAST_BUDGET_MS) || 38000, 15000, 39000);
export const FAST_FIRST_BYTE_CAP_MS = clamp(Number(process.env.AI_FAST_FIRST_BYTE_CAP_MS) || 8000, 4000, 12000);
/** 完整：正常 1 分半到 2 分钟（prompt 引导 90~110 秒写完），服务端硬预算默认 125 秒 */
export const FULL_BUDGET_MS = clamp(Number(process.env.AI_FULL_BUDGET_MS) || 125000, 90000, 150000);
export const FULL_FIRST_BYTE_CAP_MS = clamp(Number(process.env.AI_FULL_FIRST_BYTE_CAP_MS) || 25000, 10000, 35000);

export const ETA_SECONDS_FAST = Math.min(40, Math.max(25, Number(process.env.AI_ETA_FAST_SEC) || 40));
export const ETA_SECONDS_FULL = Math.max(120, Number(process.env.AI_ETA_FULL_SEC) || 130);

export type InterpretMode = 'fast' | 'full';

export type BudgetProfile = {
  mode: InterpretMode;
  budgetMs: number;
  firstByteCapMs: number;
  minAttemptRemainMs: number;
  etaSeconds: number;
  maxTokens?: number;
};

export function budgetProfile(mode: InterpretMode): BudgetProfile {
  if (mode === 'fast') {
    return { mode: 'fast', budgetMs: FAST_BUDGET_MS, firstByteCapMs: FAST_FIRST_BYTE_CAP_MS, minAttemptRemainMs: 5000, etaSeconds: ETA_SECONDS_FAST, maxTokens: 1400 };
  }
  return { mode: 'full', budgetMs: FULL_BUDGET_MS, firstByteCapMs: FULL_FIRST_BYTE_CAP_MS, minAttemptRemainMs: 15000, etaSeconds: ETA_SECONDS_FULL };
}

/** 只读架构元数据：供内部运行态接口与运维面板展示，不含密钥、不触发任何探测 */
export function architectureMetadata() {
  return {
    version: AI_ARCHITECTURE_VERSION,
    probeFree: true,
    scheduling: {
      textSmart: '群组内全部可用文字模型随机调度；点选优先，失败后进入随机队列；临时冷却层仅来自真实用户请求',
      vision: '图像模型池只供手相/面相等识图链路使用，按运行层冷却过滤，绝不参与文字解读',
      probe: '禁止一切主动测活：无定时探针、无预热请求、无后台测速；读取运行态接口只读内存',
      rateLimit: '全局限流：所有 AI 解读路由共享 1 分钟最多 60 次；超出冷却 5 分钟（冷却期不打模型、不扣积分）',
    },
    profiles: {
      fast: {
        scope: '只带基础盘面事实 + 本次问题；不注入数据参考/古籍资料/历史对话；输出 350～480 字基础要点',
        targetSeconds: 30,
        serverHardBudgetMs: FAST_BUDGET_MS,
        userMaxSeconds: 40,
        firstByteCapMs: FAST_FIRST_BYTE_CAP_MS,
        etaSeconds: ETA_SECONDS_FAST,
        etaDisplay: '预计约 25–40 秒',
      },
      full: {
        scope: '基础盘面 + 本门全量资料与上下文，系统深入展开（约 1500～2000 字）',
        targetSeconds: [90, 110],
        serverHardBudgetMs: FULL_BUDGET_MS,
        firstByteCapMs: FULL_FIRST_BYTE_CAP_MS,
        etaSeconds: ETA_SECONDS_FULL,
        etaDisplay: '预计约 1分30秒–2分10秒',
      },
    },
    layers: [
      { layer: 'L4 routes', files: ['app/api/*/route.ts'], role: '薄控制器：参数校验、密钥/积分守卫、领域排盘事实生成' },
      { layer: 'L3 pipeline', files: ['lib/ai/core/pipeline.ts'], role: '统一解读流水线：模式上下文、惰性资料加载、消息组装' },
      { layer: 'L2 runner/ratelimit', files: ['lib/ai/core/runner.ts', 'lib/ai/core/ratelimit.ts'], role: 'SSE 生命周期、候选循环、预算时钟、单次冷却记账、全局 60次/分限流' },
      { layer: 'L1 planner/transport', files: ['lib/ai/core/planner.ts', 'lib/ai/core/transport.ts'], role: '随机候选计划 / 单次 HTTP 流式传输与硬截止（互不耦合）' },
      { layer: 'L0 config/prompts/safety/http/sources', files: ['lib/ai/core/*.ts'], role: '纯配置、提示词、合规过滤、协议构造、上游配置解析' },
    ],
  };
}
