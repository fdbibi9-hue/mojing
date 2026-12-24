import Link from 'next/link';
import SiteHeader from '@/components/SiteHeader';

const CAPABILITIES = [
  {
    no: '01',
    title: '长文阅读与脉络整理',
    en: 'LONG CONTEXT',
    body: '把出生资料、排盘结果、历史对话与古籍摘录一起放进上下文，先对齐事实，再谈解释。适合完整命盘、合盘和专题长文。',
  },
  {
    no: '02',
    title: '结构化推理',
    en: 'REASONING',
    body: '把“宫位—星曜—四化—大限”拆成可核对的链条，而不是只给一句吉凶。复杂问题、前后矛盾、需要多步推演时优先。',
  },
  {
    no: '03',
    title: '中文语境与表达',
    en: 'LANGUAGE',
    body: '术数里有大量术语、省略和典故。中文语感好的模型更少把“七杀朝斗”翻译成空泛鸡汤，也更会拿捏分寸。',
  },
  {
    no: '04',
    title: '速度、稳定性与成本',
    en: 'RUNTIME',
    body: '短问答要快，长解读要稳。站内按任务自动调度，也会在模型不可用时换源；你不必为每一次提问手动挑模型。',
  },
];

const SCENES = [
  ['想问一句眼前事', '先用「快速」或「智能」。短问答不需要动用最重的模型，反应快比堆参数重要。'],
  ['想看完整命盘', '用「长文」或「顶尖」。完整盘面信息量大，模型需要同时记住十二宫与四化，不宜频繁截断。'],
  ['问题很绕、涉及多方', '用「推理」。合盘、事业与家庭同时牵扯，或你自己也没想清楚时，让模型先列结构再下判断。'],
  ['日常稳定使用', '用「均衡」或「智能」。不挑活、不容易断，适合大多数解读与追问。'],
];

const TIERS = [
  ['智能', '自动选路', '默认推荐。按问题长度、是否带图、当前可用模型自动换源；不想研究模型时选它。'],
  ['顶尖', '最强综合', '重要解读、正式报告、需要兼顾深度与表达时用。速度通常不是最快。'],
  ['长文', '长资料与完整命盘', '资料多、盘面复杂、需要反复引用前文时用。上下文越长越能体现差别。'],
  ['推理', '复杂问题与结构化分析', '合盘、专题、逻辑链很长的追问。先让模型拆解，再让它给结论。'],
  ['均衡', '日常通用', '稳定、不挑活，适合大多数普通解读与连续对话。'],
  ['快速', '秒回与短问答', '一句问事、术语解释、轻量追问。需要深度时再换档。'],
];

const FAMILIES = [
  ['Claude', '长文与稳健表达', '适合完整命盘、长报告、需要克制语气的解读。'],
  ['Gemini', '多模态与速度', '适合带图的手相面相、快速问答与跨语言资料。'],
  ['国产通用', '中文语境与性价比', '适合日常解读、术语解释、中文长文整理。'],
  ['专用补充', '推理与长上下文', '在主模型不可用或任务特殊时补位，保证站内始终有可用模型。'],
];

export default function ModelsPage() {
  return (
    <main className="models-page">
      <SiteHeader label="模型说明" current="models" />
      <div className="models-shell">
        <header className="models-hero">
          <div className="models-hero__eyebrow">MODEL NOTES · 选型说明</div>
          <h1>模型不是签筒，<em>是解读的镜片</em></h1>
          <p>
            盘面由本地算法计算，模型负责把符号翻译成你能读懂的话。不同镜片的焦距不同：
            有的看得长，有的反应快，有的更会处理图像。这里说明它们各自擅长什么，以及什么时候该换一面。
          </p>
          <div className="models-hero__meta">
            <span>本地排盘</span><i />
            <span>AI 解读</span><i />
            <span>可随时换模型</span>
          </div>
        </header>

        <section className="models-section" aria-labelledby="models-cap-title">
          <div className="models-section__head">
            <span>01 / CAPABILITY</span>
            <h2 id="models-cap-title">先看能力，不迷信排名</h2>
            <p>同一个模型在不同任务上的表现并不一致。选型时看四件事，而不是只看“最强”。</p>
          </div>
          <div className="models-grid">
            {CAPABILITIES.map((c) => (
              <article className="models-card" key={c.no}>
                <div className="models-card__no">{c.no}</div>
                <div className="models-card__en">{c.en}</div>
                <h3>{c.title}</h3>
                <p>{c.body}</p>
              </article>
            ))}
          </div>
        </section>

        <section className="models-section" aria-labelledby="models-scene-title">
          <div className="models-section__head">
            <span>02 / SCENARIO</span>
            <h2 id="models-scene-title">什么场景，选什么模型</h2>
            <p>不用每次研究参数。按你手里的问题选，就够了。</p>
          </div>
          <div className="models-scenes">
            {SCENES.map(([title, body], i) => (
              <div className="models-scene" key={title}>
                <b>0{i + 1}</b>
                <div><h3>{title}</h3><p>{body}</p></div>
              </div>
            ))}
          </div>
        </section>

        <section className="models-section" aria-labelledby="models-tier-title">
          <div className="models-section__head">
            <span>03 / TIERS</span>
            <h2 id="models-tier-title">六档选择，一句话说明</h2>
            <p>模型选择器里的档位不是等级鄙视链，而是任务匹配。选错档位，比选错模型更常见。</p>
          </div>
          <div className="models-tiers">
            {TIERS.map(([tier, sub, body]) => (
              <div className="models-tier" key={tier}>
                <div className="models-tier__name">{tier}<small>{sub}</small></div>
                <p>{body}</p>
              </div>
            ))}
          </div>
        </section>

        <section className="models-section" aria-labelledby="models-family-title">
          <div className="models-section__head">
            <span>04 / FAMILIES</span>
            <h2 id="models-family-title">站内模型族谱</h2>
            <p>不承诺某个模型永远在线；站内会按可用性调度。你只需要知道它们的性格差异。</p>
          </div>
          <div className="models-families">
            {FAMILIES.map(([name, role, body]) => (
              <div className="models-family" key={name}>
                <b>{name}</b>
                <span>{role}</span>
                <p>{body}</p>
              </div>
            ))}
          </div>
        </section>

        <aside className="models-note">
          <b>一句实话</b>
          <p>模型能帮你把盘面讲清楚，但不能替你做决定。同一张盘换一个模型，措辞和侧重点可能不同；盘面事实不变，解释本来就有层次。重要决定请回到现实信息，不把任何一次解读当成命令。</p>
        </aside>

        <div className="models-cta">
          <Link href="/chart" className="models-btn models-btn--solid">去排一张盘 <span aria-hidden>↗</span></Link>
          <Link href="/points" className="models-btn">查看积分与解读消耗</Link>
          <Link href="/" className="models-btn models-btn--ghost">回主页</Link>
        </div>
      </div>
    </main>
  );
}
