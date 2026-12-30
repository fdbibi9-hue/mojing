/**
 * 完整解读是否开放：按知识库资料是否已经整理好判断。
 * 资料文件存在且有内容时开放；补齐资料后自动开放。
 * 远程配置 fullInterpret 可追加 extraAvailable、forceDisabled，以及按钮文字和提示语。
 * 若配置里写了 available 列表，则以该列表为准。
 */
import { promises as fs } from 'fs';
import path from 'path';

const CONFIG_FILE = path.join(process.cwd(), 'data', 'app-remote-config.json');
const DATASET_DIRS = [
  '/opt/ziwei-data/datasets/shushu',
  '/opt/shushu-data/datasets/shushu',
  path.join(process.cwd(), 'public', 'datasets', 'shushu'),
];

const METHOD_DATASET: Record<string, string> = {
  bazi: 'bazi',
  ziwei: 'ziwei',
  heming: 'ziwei',
  buqua: 'ziwei',
  vedic: 'vedic_astro',
  tarot: 'tarot',
  lenormand: 'lenormand',
  astrology: 'western_astro',
  rune: 'runes',
  runes: 'runes',
  numerology: 'numerology',
  dice: 'astro_dice',
  astro_dice: 'astro_dice',
  qimen: 'qimen',
  liuyao: 'liuyao',
  meihua: 'meihua',
  huangli: 'zeji',
  huangji: 'huangji',
  xiangshu: 'face',
  xiangtu: 'face',
  cezi: 'cezi',
  chenggu: 'chenggu',
  crystal: 'crystal_healing',
  daliuren: 'daliuren',
  kabbalah: 'kabbalah',
  mengzhan: 'jiemeng',
  dream: 'jiemeng',
  taiyi: 'taiyi',
  bazhai: 'fengshui',
  xuankong: 'fengshui',
};

export const FULL_DISABLED_LABEL = '完整解读 · 资料整理中';
export const FULL_DISABLED_HINT =
  '这门的书籍资料还在整理，完整解读暂时用不了。可以先用快速解读，资料补齐后会自动开放。';

async function readConfig(): Promise<Record<string, unknown>> {
  try {
    const parsed = JSON.parse(await fs.readFile(CONFIG_FILE, 'utf8'));
    return parsed && typeof parsed === 'object' && !Array.isArray(parsed) ? parsed : {};
  } catch {
    return {};
  }
}

async function datasetReady(id: string): Promise<boolean> {
  for (const dir of DATASET_DIRS) {
    const file = path.join(dir, id + '.json');
    try {
      const st = await fs.stat(file);
      if (!st.isFile() || st.size < 20) continue;
      const data = JSON.parse(await fs.readFile(file, 'utf8'));
      const items = Array.isArray(data)
        ? data
        : Array.isArray(data?.chunks)
          ? data.chunks
          : Array.isArray(data?.items)
            ? data.items
            : Array.isArray(data?.entries)
              ? data.entries
              : null;
      if (items && items.length > 0) return true;
    } catch {
      // try next dir
    }
  }
  return false;
}

function strList(v: unknown): string[] | null {
  if (!Array.isArray(v)) return null;
  return v.map((x) => String(x).trim()).filter(Boolean);
}

export async function fullInterpretPublicConfig(): Promise<{
  available: string[];
  disabledLabel: string;
  disabledHint: string;
}> {
  const cfg = await readConfig();
  const fi = (cfg.fullInterpret && typeof cfg.fullInterpret === 'object'
    ? cfg.fullInterpret
    : {}) as Record<string, unknown>;
  const override = fi.useAvailableList === true ? strList(fi.available) : null;
  let available: string[];
  if (override) {
    available = override;
  } else {
    const ready = new Map<string, boolean>();
    available = [];
    for (const [method, ds] of Object.entries(METHOD_DATASET)) {
      if (!ready.has(ds)) ready.set(ds, await datasetReady(ds));
      if (ready.get(ds)) available.push(method);
    }
    for (const extra of strList(fi.extraAvailable) ?? []) {
      if (!available.includes(extra)) available.push(extra);
    }
    const blocked = new Set(strList(fi.forceDisabled) ?? []);
    available = available.filter((m) => !blocked.has(m));
  }
  const label = typeof fi.disabledLabel === 'string' && fi.disabledLabel.trim()
    ? fi.disabledLabel.trim()
    : FULL_DISABLED_LABEL;
  const hint = typeof fi.disabledHint === 'string' && fi.disabledHint.trim()
    ? fi.disabledHint.trim()
    : FULL_DISABLED_HINT;
  return { available, disabledLabel: label, disabledHint: hint };
}

export async function isFullInterpretAvailable(method: string): Promise<boolean> {
  const pub = await fullInterpretPublicConfig();
  const id = method.trim();
  if (pub.available.includes(id)) return true;
  if (id === 'rune' && pub.available.includes('runes')) return true;
  if (id === 'runes' && pub.available.includes('rune')) return true;
  if (id === 'dice' && pub.available.includes('astro_dice')) return true;
  if (id === 'astro_dice' && pub.available.includes('dice')) return true;
  return false;
}

export async function fullInterpretBlockedResponse(method: string): Promise<Response | null> {
  if (await isFullInterpretAvailable(method)) return null;
  const pub = await fullInterpretPublicConfig();
  const text = pub.disabledHint;
  const enc = new TextEncoder();
  const stream = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(enc.encode('data: ' + JSON.stringify({ delta: { text } }) + '\n\n'));
      controller.enqueue(enc.encode('data: [DONE]\n\n'));
      controller.close();
    },
  });
  return new Response(stream, {
    status: 200,
    headers: {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-store',
      'X-Accel-Buffering': 'no',
    },
  });
}
