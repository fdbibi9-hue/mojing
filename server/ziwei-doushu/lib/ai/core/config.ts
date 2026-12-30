/**
 * AI 解读内核 · 预算与超时配置（L0 纯配置层）
 * 零网络、零文件 IO。当前口径：快速 ≥1000 字、完整 ≥5000 字（不足自动无缝续写），追问自然篇幅。
 */
export function readList(v: string | undefined): string[] {
  return (v || '').split(',').map((s) => s.trim()).filter(Boolean);
}

function clamp(n: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, n));
}

export const AI_ARCHITECTURE_VERSION = '3.1.0';
export const timeoutMs = Math.max(5000, Number(process.env.AI_TIMEOUT_MS) || 90000);
export const firstByteMs = Math.max(3000, Number(process.env.AI_FIRST_BYTE_TIMEOUT_MS) || 25000);
const slowModels = readList(process.env.AI_SLOW_MODELS);
const slowFirstByteMs = Math.max(3000, Number(process.env.AI_SLOW_FIRST_BYTE_MS) || 90000);

export function firstByteFor(model: string): number {
  return slowModels.includes(model) ? slowFirstByteMs : firstByteMs;
}

/** 快速：不少于 1000 字（目标 1150～1350 字），默认硬预算 150 秒（允许环境变量在 90～180 秒之间调整） */
export const FAST_BUDGET_MS = clamp(Number(process.env.AI_FAST_BUDGET_MS) || 150000, 90000, 180000);
export const FAST_FIRST_BYTE_CAP_MS = clamp(Number(process.env.AI_FAST_FIRST_BYTE_CAP_MS) || 20000, 8000, 30000);
/** 完整：不少于 5000 字（目标 5400～6500 字，支持多轮无缝续写），默认硬预算 560 秒（允许 420～600 秒） */
export const FULL_BUDGET_MS = clamp(Number(process.env.AI_FULL_BUDGET_MS) || 560000, 420000, 600000);
export const FULL_FIRST_BYTE_CAP_MS = clamp(Number(process.env.AI_FULL_FIRST_BYTE_CAP_MS) || 35000, 15000, 60000);
/** 追问：带盘面事实与对话历史自然作答，不做长篇字数硬凑，默认硬预算 120 秒 */
export const FOLLOWUP_BUDGET_MS = clamp(Number(process.env.AI_FOLLOWUP_BUDGET_MS) || 120000, 60000, 180000);
export const FOLLOWUP_FIRST_BYTE_CAP_MS = clamp(Number(process.env.AI_FOLLOWUP_FIRST_BYTE_CAP_MS) || 20000, 8000, 30000);

export const ETA_SECONDS_FAST = Math.max(45, Number(process.env.AI_ETA_FAST_SEC) || 75);
export const ETA_SECONDS_FULL = Math.max(180, Number(process.env.AI_ETA_FULL_SEC) || 260);
export const ETA_SECONDS_FOLLOWUP = Math.max(25, Number(process.env.AI_ETA_FOLLOWUP_SEC) || 45);

export type InterpretMode = 'fast' | 'full' | 'followup';

export type BudgetProfile = {
  mode: InterpretMode;
  budgetMs: number;
  firstByteCapMs: number;
  minAttemptRemainMs: number;
  etaSeconds: number;
  maxTokens?: number;
  /** 去空白正文字数下限（0 表示不做续写强制） */
  minChars: number;
  /** 首轮输出后允许的最大自动无缝续写轮数 */
  maxContinueRounds: number;
};

export function budgetProfile(mode: InterpretMode): BudgetProfile {
  if (mode === 'fast') {
    return {
      mode: 'fast',
      budgetMs: FAST_BUDGET_MS,
      firstByteCapMs: FAST_FIRST_BYTE_CAP_MS,
      minAttemptRemainMs: 12000,
      etaSeconds: ETA_SECONDS_FAST,
      maxTokens: 4096,
      minChars: 1000,
      maxContinueRounds: 4,
    };
  }
  if (mode === 'followup') {
    return {
      mode: 'followup',
      budgetMs: FOLLOWUP_BUDGET_MS,
      firstByteCapMs: FOLLOWUP_FIRST_BYTE_CAP_MS,
      minAttemptRemainMs: 12000,
      etaSeconds: ETA_SECONDS_FOLLOWUP,
      maxTokens: 4096,
      minChars: 0,
      maxContinueRounds: 0,
    };
  }
  return {
    mode: 'full',
    budgetMs: FULL_BUDGET_MS,
    firstByteCapMs: FULL_FIRST_BYTE_CAP_MS,
    minAttemptRemainMs: 25000,
    etaSeconds: ETA_SECONDS_FULL,
    maxTokens: 8192,
    minChars: 5000,
    maxContinueRounds: 8,
  };
}

/** 只读架构元数据：供内部运行态接口与运维面板展示，不含密钥、不触发任何探测 */
export function architectureMetadata() {
  return {
    version: AI_ARCHITECTURE_VERSION,
    probeFree: true,
    scheduling: {
      textSmart: '群组内全部可用文字模型随机调度；点选优先，失败后进入随机队列；临时冷却层仅来自真实用户请求',
      vision: '图像模型池只供手相/面相等识图首解使用，按运行层冷却过滤；识图追问与文字追问走文字模型池',
      probe: '禁止一切主动测活：无定时探针、无预热请求、无后台测速；读取运行态接口只读内存',
      rateLimit: '全局限流：所有 AI 解读路由共享 1 分钟最多 60 次；超出冷却 5 分钟（冷却期不打模型、不扣积分）',
      lengthGuarantee: '快速 ≥1000 字 / 完整 ≥5000 字：首轮流式输出后服务端自动检测去空白字数，不足时在同一条 SSE 内无缝续写直至达标（不重复扣积分）',
      followUp: '追问模式 followup：携带盘面事实与多轮对话历史（含首轮解读全文），聚焦问题自然作答，不重复拉取全量资料',
    },
    profiles: {
      fast: {
        scope: '只带基础盘面事实 + 本次问题；不注入全量古籍/数据参考资料；输出不少于 1000 字充实要点长文（不足自动续写）',
        targetSeconds: 75,
        minChars: 1000,
        maxTokens: 4096,
        serverHardBudgetMs: FAST_BUDGET_MS,
        userMaxSeconds: 180,
        firstByteCapMs: FAST_FIRST_BYTE_CAP_MS,
        etaSeconds: ETA_SECONDS_FAST,
        etaDisplay: '预计约 45–100 秒（不少于 1000 字）',
      },
      full: {
        scope: '基础盘面 + 本门全量资料与上下文，系统深入分章展开（不少于 5000 字，不足自动无缝续写）',
        targetSeconds: [210, 320],
        minChars: 5000,
        maxTokens: 8192,
        serverHardBudgetMs: FULL_BUDGET_MS,
        firstByteCapMs: FULL_FIRST_BYTE_CAP_MS,
        etaSeconds: ETA_SECONDS_FULL,
        etaDisplay: '预计约 3分30秒–5分30秒（不少于 5000 字）',
      },
      followup: {
        scope: '针对已生成解读继续追问：盘面事实 + 多轮对话历史，聚焦问题自然作答（一般 400～1200 字）',
        targetSeconds: 45,
        minChars: 0,
        maxTokens: 4096,
        serverHardBudgetMs: FOLLOWUP_BUDGET_MS,
        firstByteCapMs: FOLLOWUP_FIRST_BYTE_CAP_MS,
        etaSeconds: ETA_SECONDS_FOLLOWUP,
        etaDisplay: '预计约 20–45 秒（追问不重复扣长文费，按快速档标准计费）',
      },
    },
    layers: [
      { layer: 'L4 routes', files: ['app/api/*/route.ts'], role: '薄控制器：参数校验、密钥/积分守卫、领域排盘事实生成' },
      { layer: 'L3 pipeline', files: ['lib/ai/core/pipeline.ts'], role: '统一解读流水线：模式上下文（含 followup 追问）、惰性资料加载、消息组装' },
      { layer: 'L2 runner/ratelimit', files: ['lib/ai/core/runner.ts', 'lib/ai/core/ratelimit.ts'], role: 'SSE 生命周期、候选循环、字数下限无缝续写、预算时钟、单次冷却记账、全局 60次/分限流' },
      { layer: 'L1 planner/transport', files: ['lib/ai/core/planner.ts', 'lib/ai/core/transport.ts'], role: '随机候选计划 / 单次 HTTP 流式传输与硬截止（互不耦合）' },
      { layer: 'L0 config/prompts/safety/http/sources', files: ['lib/ai/core/*.ts'], role: '纯配置、提示词（含续写指令）、合规过滤、协议构造（显式 max_tokens）、上游配置解析' },
    ],
  };
}
