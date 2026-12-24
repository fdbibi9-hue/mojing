#!/usr/bin/env node
/**
 * 动态 00 模型池刷新（每 10 天一次，仅 Cloudflare）：
 *   node scripts/refresh-dynamic-00.mjs
 *
 * 规则：
 * - 只读取 /run/ziwei-env 的 AI_SOURCES（含密钥，不落盘不打印密钥）。
 * - 只从 Cloudflare 目录中筛选 Text Generation 且非 paid 的模型，按能力评分排序后直接取第一名。
 * - 全程不测活、不调用任何 chat/completions；只保留当前唯一最优的 1 个模型；
 *   每次重写 data/ai-dynamic-pool.json，不保留旧历史。
 * - nextRefreshAt 固定为本次执行后 10 天；systemd timer 也按 10 天间隔触发。
 *   「最好模型」的评分选择机制与 10 天刷新口径保持不变，仅移除了逐个测活。
 */
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
import path from 'node:path';

const ROOT = path.resolve(process.cwd());
const ENV_FILE = process.env.ZIWEI_ENV_FILE || '/run/ziwei-env';
const TEXT_FILE = path.join(ROOT, 'data', 'ai-dynamic-pool.json');
const VISION_FILE = path.join(ROOT, 'data', 'ai-vision-pool.json');
const PER_SOURCE = 1;
const INTERVAL_DAYS = 10;

function log(...args) { console.log(new Date().toISOString(), ...args); }

function readEnv() {
  const text = fs.readFileSync(ENV_FILE, 'utf8');
  const out = {};
  for (const line of text.split(/\r?\n/)) {
    const i = line.indexOf('=');
    if (i <= 0) continue;
    const k = line.slice(0, i).trim();
    let v = line.slice(i + 1).trim();
    if ((v.startsWith("'") && v.endsWith("'")) || (v.startsWith('"') && v.endsWith('"'))) v = v.slice(1, -1);
    out[k] = v;
  }
  return out;
}

function sources(env) {
  try {
    const arr = JSON.parse(env.AI_SOURCES || '[]');
    return Array.isArray(arr) ? arr : [];
  } catch { return []; }
}

function writeJson(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.tmp-${process.pid}`;
  fs.writeFileSync(tmp, JSON.stringify(data, null, 2) + '\n');
  fs.renameSync(tmp, file);
}

function nextRefreshAt(nowMs = Date.now()) {
  return new Date(nowMs + INTERVAL_DAYS * 24 * 60 * 60 * 1000).toISOString();
}

function prettyName(id) {
  const tail = id.split('/').pop() || id;
  return tail
    .replace(/^@cf\//, '')
    .replace(/:free$/i, ' (Free)')
    .replace(/\b([0-9]+(?:\.[0-9]+)?)b\b/gi, '$1B')
    .replace(/\bit\b/gi, 'IT')
    .replace(/[-_]/g, ' ')
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

function propsOf(model) {
  const map = {};
  for (const p of model.properties || []) map[p.property_id] = p.value;
  return map;
}

function priceOf(model) {
  const p = propsOf(model).price;
  if (!Array.isArray(p)) return 0;
  let v = 0;
  for (const x of p) {
    if (/input|output/i.test(String(x.unit || ''))) v += Number(x.price) || 0;
  }
  return v;
}

function contextOf(model) {
  const p = propsOf(model).context_window;
  return Number(p) || 0;
}

function isTextGen(model) {
  return (model.task?.name || '').toLowerCase() === 'text generation';
}

/** 能力评分：强模型家族 + 价格 + 上下文 + 新近度；免费模型小额加分，付费墙模型排后。 */
function score(model) {
  const id = String(model.id || model.name || '').toLowerCase();
  let s = 0;
  const family = [
    [/claude.*(opus|sonnet)/, 120], [/gpt-6|gpt-5\.5|gpt-5\.4|gpt-5\.2|gpt-5/, 115],
    [/gemini-4|gemini-3\.1-pro|gemini-3-pro/, 110], [/deepseek.*(v4|r2)/, 95],
    [/qwen.*(max|4)/, 90], [/nemotron.*ultra|nemotron.*550b/, 100],
    [/kimi.*k2|kimi.*k3/, 85], [/llama-4.*(maverick|scout)/, 75],
    [/glm-5\.[34]|glm-5/, 80], [/minimax.*m4/, 80], [/grok-4/, 90],
    [/qwen3\.8|qwen3|gpt-oss|llama-3\.3-70b|gemma-4/, 55],
  ];
  for (const [re, v] of family) if (re.test(id)) { s += v; break; }
  if (/flash|lite|mini|small|nano|micro|phonellm/.test(id)) s -= 22;
  if (/:free$/.test(id)) s += 6;
  const ctx = contextOf(model);
  s += Math.min(25, Math.log2(Math.max(1, ctx) / 8192) * 3);
  const price = priceOf(model);
  if (price > 0) s += Math.min(30, Math.log10(1 + price) * 8);
  const created = Date.parse(model.created_at || '');
  if (created) s += Math.max(0, Math.min(12, (created - Date.parse('2025-01-01')) / (1000 * 60 * 60 * 24 * 30)));
  if (propsOf(model).require_workers_paid === 'true') s -= 10;
  return s;
}

async function fetchJson(url, headers, timeout = 60000) {
  let last;
  for (let attempt = 1; attempt <= 3; attempt++) {
    const c = new AbortController();
    const t = setTimeout(() => c.abort(), timeout);
    try {
      const r = await fetch(url, { headers, signal: c.signal });
      if (!r.ok) throw new Error(`http ${r.status}`);
      return await r.json();
    } catch (e) {
      last = e;
      if (attempt < 3) await new Promise((res) => setTimeout(res, 1500 * attempt));
    } finally { clearTimeout(t); }
  }
  try {
    const args = ['-sS', '--max-time', String(Math.ceil(timeout / 1000))];
    for (const [k, v] of Object.entries(headers)) args.push('-H', `${k}: ${v}`);
    args.push(url);
    const out = execFileSync('/usr/bin/curl', args, { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024, timeout: timeout + 15000 });
    return JSON.parse(out);
  } catch (e) {
    throw last || e;
  }
}

async function main() {
  const FORCE = process.argv.includes('--force');
  if (!FORCE) {
    try {
      const prev = JSON.parse(fs.readFileSync(TEXT_FILE, 'utf8'));
      const nextMs = Date.parse(prev?.text?.nextRefreshAt || prev?.nextRefreshAt || '');
      const hasPick = Array.isArray(prev?.text?.picks?.cloudflare) && prev.text.picks.cloudflare.length > 0;
      if (nextMs && hasPick && Date.now() < nextMs) {
        log(`[00] not due yet, next=${new Date(nextMs).toISOString()}`);
        return;
      }
    } catch { /* 文件缺失/损坏则执行刷新 */ }
  }
  const env = readEnv();
  const cf = sources(env).find((x) => x.id === 'cloudflare');
  if (!cf?.base || !cf?.key) throw new Error('missing cloudflare source');

  const cfAcc = (cf.base.match(/\/accounts\/([^/]+)\//) || [])[1];
  const cfCat = await fetchJson(
    `https://api.cloudflare.com/client/v4/accounts/${cfAcc}/ai/models/search?per_page=100`,
    { Authorization: `Bearer ${cf.key}` },
  );

  const candidates = (cfCat.result || [])
    .filter((m) => isTextGen(m) && m.name)
    .map((m) => ({ id: m.name, label: prettyName(m.name), score: score(m), paid: propsOf(m).require_workers_paid === 'true' }))
    .filter((m) => !m.paid)
    .sort((a, b) => b.score - a.score);

  const picks = [];
  const failures = [];
  let previous = null;
  try {
    previous = JSON.parse(fs.readFileSync(TEXT_FILE, 'utf8'))?.text?.picks?.cloudflare?.[0] || null;
  } catch { /* 无旧文件 */ }

  // 2026-12-21：全程不测活。直接按能力评分取第一名（评分口径与 10 天刷新周期不变）。
  const best = candidates[0];
  if (best) {
    picks.push({
      id: best.id,
      label: best.label,
      score: Math.round(best.score),
      latencyMs: null,
      at: new Date().toISOString(),
      vision: false,
      free: true,
    });
    log(`[00] cloudflare pick ${best.id} score=${Math.round(best.score)} (no probe)`);
  } else if (previous?.id) {
    // Cloudflare 目录临时不可用/没有候选时保留当前那一条，不删除已生效的唯一模型。
    picks.push(previous);
    log(`[00] cloudflare catalog empty, keep previous ${previous.id}`);
  }

  const now = new Date();
  const updatedAt = now.toISOString();
  const nextAt = nextRefreshAt(now.getTime());
  const data = {
    version: 2,
    intervalDays: INTERVAL_DAYS,
    perSource: PER_SOURCE,
    updatedAt,
    nextRefreshAt: nextAt,
    text: {
      updatedAt,
      nextRefreshAt: nextAt,
      intervalDays: INTERVAL_DAYS,
      perSource: PER_SOURCE,
      picks: { cloudflare: picks },
      failures: failures.slice(-30),
    },
    vision: {
      updatedAt,
      nextRefreshAt: nextAt,
      models: [],
      count: 0,
      note: '动态视觉池已停用；手相/面相固定使用 model-policy.ts VISION_ORDER',
    },
  };
  writeJson(TEXT_FILE, data);
  writeJson(VISION_FILE, {
    vision: {
      updatedAt,
      nextRefreshAt: nextAt,
      models: [],
      count: 0,
      note: '动态视觉池已停用；手相/面相固定使用 model-policy.ts VISION_ORDER',
    },
  });
  log(`[00] done: cf=${picks.length} (${picks[0]?.id || 'none'}) score=${picks[0]?.score ?? 'n/a'} no-probe next=${nextAt}`);
}

main().catch((e) => {
  log(`[00] failed: ${e?.stack || e}`);
  process.exit(1);
});