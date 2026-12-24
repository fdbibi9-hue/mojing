/**
 * 本机适配 · 设备画像
 *
 * 在浏览器本地识别：系统 / 芯片（GPU 反推 + 原生桥）/ CPU 核心 / 内存 / 屏幕，
 * 计算性能档位（low / mid / high），只写入本机 localStorage，不上传任何信息。
 * 同一台设备的不同浏览器各自独立，互不影响。
 */

export type PerfTier = 'ultralow' | 'minimal' | 'low' | 'mid' | 'high' | 'ultra' | 'extreme';
export type PerfOverride = 'auto' | PerfTier;
export type FpsOverride = 'auto' | 30 | 60 | 120 | 0;
export type DeviceKind = 'phone' | 'tablet' | 'desktop';
export type ScreenMode = 'compact' | 'standard' | 'large' | 'tablet' | 'desktop';
export type Orientation = 'portrait' | 'landscape';
export type GpuClass = 'high' | 'mid' | 'low' | 'software';
export type InfoSource = 'native' | 'webgl' | 'browser' | 'estimated' | 'unavailable';
export type SocFamily = 'kirin' | 'dimensity' | 'snapdragon' | 'exynos' | 'tensor' | 'apple' | 'other';
export type SocFx = 'lite' | 'balanced' | 'full';

export interface DeviceProfile {
  v: 3;
  at: number;
  kind: DeviceKind;
  osFamily: string;
  osName: string;
  /** 系统版本 / 构建号；浏览器拿不到精确构建时可能只有主版本 */
  osVersion?: string;
  /** CPU 架构，例如 x86_64 / arm64 */
  arch?: string;
  chip: string;
  gpu: string;
  cpu?: string;
  model?: string;
  cores: number;
  coresSource: InfoSource;
  memoryGB?: number;
  memorySource: InfoSource;
  refreshHz?: number;
  fps?: number;
  dpr: number;
  screen: string;
  screenSource: InfoSource;
  /** 当前 CSS 视口（不是物理像素），用于排版分档 */
  cssWidth?: number;
  cssHeight?: number;
  screenMode?: ScreenMode;
  orientation?: Orientation;
  chipSource: InfoSource;
  gpuSource: InfoSource;
  gpuSoftware: boolean;
  tier: PerfTier;
  score: number;
  gpuClass: GpuClass;
  soc: SocFamily;
  socName: string;
  socFx: SocFx;
  socSource: InfoSource;
  reasons: string[];
  signature: string;
}

const PROFILE_KEY = 'zwDeviceProfileV3';
const OVERRIDE_KEY = 'zwPerfOverride';
const FPS_KEY = 'zwFpsOverride';

const TIER_LABEL: Record<PerfTier, string> = {
  ultralow: '超低画质',
  minimal: '极低画质',
  low: '低画质',
  mid: '中画质',
  high: '高画质',
  ultra: '超高画质',
  extreme: '极高画质',
};

const KIND_LABEL: Record<DeviceKind, string> = {
  phone: '手机',
  tablet: '平板 / 触屏',
  desktop: '电脑',
};

export function tierLabel(tier: PerfTier): string {
  return TIER_LABEL[tier];
}

export function kindLabel(kind: DeviceKind): string {
  return KIND_LABEL[kind];
}

const SCREEN_LABEL: Record<ScreenMode, string> = {
  compact: '紧凑小屏 · 单列',
  standard: '标准手机 · 单列',
  large: '大屏手机 · 单列',
  tablet: '平板 · 宽版',
  desktop: '桌面 · 多列',
};

/** 屏幕只决定排版：按 CSS 视口分档，不再把物理分辨率当成排版宽度。 */
export function screenModeOf(width: number, height: number): ScreenMode {
  const w = Math.max(1, Math.round(width || 0));
  const h = Math.max(1, Math.round(height || 0));
  const shortSide = Math.min(w, h);
  if (w >= 1024 || (h >= 700 && shortSide >= 900)) return 'desktop';
  if (shortSide >= 600 || w >= 700) return 'tablet';
  if (w < 360) return 'compact';
  if (w < 430) return 'standard';
  if (w < 600) return 'large';
  return 'tablet';
}

export function screenModeLabel(mode: ScreenMode | undefined): string {
  return SCREEN_LABEL[mode || 'standard'];
}

export function currentScreen(): { width: number; height: number; mode: ScreenMode; orientation: Orientation } {
  if (typeof window === 'undefined') {
    return { width: 390, height: 844, mode: 'standard', orientation: 'portrait' };
  }
  const width = Math.round(window.innerWidth || 390);
  const height = Math.round(window.innerHeight || 844);
  return {
    width,
    height,
    mode: screenModeOf(width, height),
    orientation: height >= width ? 'portrait' : 'landscape',
  };
}


/* ── 芯片厂商画像 ─────────────────────────────────────────────
   麒麟 / 天玑 / 骁龙三条独立策略：不是简单按跑分降级，而是按 GPU 驱动、
   WebView 合成路径和内存带宽各给一套预算。识别不到时用 other 通用策略。 */
export interface SocTuning {
  family: SocFamily;
  label: string;
  fx: SocFx;
  starScale: number;
  maxFps: number;
  allowBlur: boolean;
  note: string;
}

const SOC_LABEL: Record<SocFamily, string> = {
  kirin: '华为麒麟',
  dimensity: '联发科天玑',
  snapdragon: '高通骁龙',
  exynos: '三星 Exynos',
  tensor: 'Google Tensor',
  apple: 'Apple',
  other: '通用移动芯片',
};

/** 电脑（Windows / macOS / Linux 桌面壳）单独一套预算，不复用移动 GPU 策略。 */
const DESKTOP_TUNING: SocTuning = {
  family: 'other',
  label: '电脑',
  fx: 'balanced',
  starScale: 0.55,
  maxFps: 60,
  allowBlur: false,
  note: '电脑：关闭实时毛玻璃与大面积阴影，星空降密度，优先稳定帧率',
};

export function socTuning(family: SocFamily, kind?: DeviceKind): SocTuning {
  if (kind === 'desktop') return DESKTOP_TUNING;
  if (family === 'kirin') {
    return {
      family, label: SOC_LABEL[family], fx: 'lite', starScale: 0.5, maxFps: 60, allowBlur: false,
      note: '麒麟：Mali GPU + 华为 WebView，优先关毛玻璃与大面积阴影，星空减半，60 帧封顶',
    };
  }
  if (family === 'dimensity') {
    return {
      family, label: SOC_LABEL[family], fx: 'balanced', starScale: 0.7, maxFps: 60, allowBlur: false,
      note: '天玑：Mali GPU 带宽敏感，保留层次但关闭实时模糊，星空 0.7 密度，60 帧封顶',
    };
  }
  if (family === 'snapdragon') {
    return {
      family, label: SOC_LABEL[family], fx: 'full', starScale: 1, maxFps: 60, allowBlur: true,
      note: '骁龙：Adreno GPU 合成余量充足，保留毛玻璃与完整星空，60 帧封顶',
    };
  }
  return {
    family, label: SOC_LABEL[family], fx: 'balanced', starScale: 0.75, maxFps: 60, allowBlur: false,
    note: `${SOC_LABEL[family]}：按通用移动 GPU 预算，关闭实时模糊，60 帧封顶`,
  };
}

function socFromText(text: string): SocFamily | null {
  const t = text.toLowerCase();
  // 先认芯片/GPU 明确型号，再认品牌：荣耀既有麒麟也有骁龙，不能只看 HONOR
  if (/snapdragon|qualcomm|qcom|adreno|sm[- ]?[a-z]?\d{3,4}/.test(t)) return 'snapdragon';
  if (/dimensity|mediatek|mt\d{4}/.test(t)) return 'dimensity';
  if (/kirin|hi3\d{3}|hisilicon/.test(t)) return 'kirin';
  if (/huawei|honor/.test(t)) return 'kirin';
  if (/exynos/.test(t)) return 'exynos';
  if (/tensor/.test(t)) return 'tensor';
  if (/apple\s+(m\d|gpu|a\d)/.test(t)) return 'apple';
  return null;
}

export function detectSoc(chip: string, gpu: string, ua: string, model?: string): { family: SocFamily; name: string; source: InfoSource } {
  const direct = socFromText(`${chip} ${model || ''} ${ua}`);
  if (direct) {
    const clean = chip && !/gpu|浏览器未公开|软件渲染/i.test(chip) ? chip : SOC_LABEL[direct];
    return { family: direct, name: clean, source: 'native' };
  }
  // GPU 只能反推厂商，不能可靠区分麒麟/天玑（两者都是 Mali）；有品牌 UA 才落厂商。
  const byGpu = socFromText(gpu);
  if (byGpu) return { family: byGpu, name: byGpu === 'snapdragon' ? (chip || '骁龙 GPU') : SOC_LABEL[byGpu], source: 'webgl' };
  return { family: 'other', name: chip || '通用移动芯片', source: 'estimated' };
}

/* ── localStorage ───────────────────────────────────────────── */

export function readProfile(): DeviceProfile | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = localStorage.getItem(PROFILE_KEY);
    if (!raw) return null;
    const obj = JSON.parse(raw) as DeviceProfile;
    if (!obj || obj.v !== 3 || !obj.tier) return null;
    return obj;
  } catch {
    return null;
  }
}

export function saveProfile(p: DeviceProfile): void {
  try {
    localStorage.setItem(PROFILE_KEY, JSON.stringify(p));
  } catch {
    /* 隐私模式 / 配额满：静默失败，本次会话仍然生效 */
  }
}

export function getOverride(): PerfOverride {
  if (typeof window === 'undefined') return 'auto';
  try {
    const v = localStorage.getItem(OVERRIDE_KEY);
    if (v === 'ultralow' || v === 'minimal' || v === 'low' || v === 'mid' || v === 'high' || v === 'ultra' || v === 'extreme') return v;
  } catch {
    /* ignore */
  }
  return 'auto';
}

export function setOverride(o: PerfOverride): void {
  try {
    if (o === 'auto') localStorage.removeItem(OVERRIDE_KEY);
    else localStorage.setItem(OVERRIDE_KEY, o);
  } catch {
    /* ignore */
  }
  const p = readProfile();
  if (p) applyProfile(p);
}

export function getFpsOverride(): FpsOverride {
  if (typeof window === 'undefined') return 'auto';
  try {
    const v = localStorage.getItem(FPS_KEY);
    if (v === '30') return 30;
    if (v === '60') return 60;
    if (v === '120') return 120;
    if (v === '0') return 0;
  } catch {
    /* ignore */
  }
  return 'auto';
}

export function setFpsOverride(o: FpsOverride): void {
  try {
    if (o === 'auto') localStorage.removeItem(FPS_KEY);
    else localStorage.setItem(FPS_KEY, String(o));
  } catch {
    /* ignore */
  }
  const p = readProfile();
  if (p) applyProfile(p);
}

/** 自动帧率：低端 30，其余 60；手动覆盖优先。 */
export function resolveFps(p: DeviceProfile): number {
  const o = getFpsOverride();
  if (o !== 'auto') return o;
  const hz = p.refreshHz && p.refreshHz > 0 ? p.refreshHz : 60;
  // 自动模式直接采用当前画质档位：低端 30，其余 60；手动提高画质时
  // 帧率也必须跟着档位走，不能再用检测时的 p.tier 把动画锁在 30。
  // 帧率上限只影响星空画布和动画刷新，不改变系统合成器本身的刷新率。
  const tier = resolveTier(p);
  const cap = tier === 'low' || tier === 'minimal' || tier === 'ultralow'
    ? 30
    : 60;
  return Math.max(30, Math.min(hz, cap));
}

export function fpsLabel(fps: number): string {
  return fps === 0 ? '无限制' : `${fps} 帧`;
}

/** 实测屏幕刷新率（约 240ms）；后台标签页拿不到 RAF 时回落到 60 */
export function measureRefreshRate(): Promise<number> {
  if (typeof window === 'undefined') return Promise.resolve(60);
  return new Promise((resolve) => {
    let frames = 0;
    let done = false;
    const start = performance.now();
    const finish = () => {
      if (done) return;
      done = true;
      const elapsed = performance.now() - start;
      const hz = elapsed > 0 ? Math.round((frames * 1000) / elapsed) : 60;
      resolve(hz >= 20 && hz <= 360 ? hz : 60);
    };
    const tick = () => {
      frames += 1;
      if (performance.now() - start >= 240) finish();
      else requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
    setTimeout(finish, 500);
  });
}

/** 兼容旧调用：自动模式在当前检测档位基础上固定降三档。 */
const TIER_ORDER: PerfTier[] = ['ultralow', 'minimal', 'low', 'mid', 'high', 'ultra', 'extreme'];
export const AUTO_DOWNGRADE_STEPS = 3;

export function downgradeTier(t: PerfTier, steps = AUTO_DOWNGRADE_STEPS): PerfTier {
  const i = TIER_ORDER.indexOf(t);
  if (i < 0) return t;
  return TIER_ORDER[Math.max(0, i - Math.max(0, steps))];
}

/** 各画质档位对应的帧率上限（手动自动共用基础值） */
export function fpsCapForTier(t: PerfTier): number {
  if (t === 'ultralow' || t === 'minimal' || t === 'low') return 30;
  return 60;
}

/** 自动帧率直接按档位取值，不再二次折半。 */
export function autoFpsForTier(t: PerfTier): number {
  return fpsCapForTier(t);
}

/** 手动档位优先；自动档位在检测结果基础上自动降三档。 */
export function resolveTier(p: DeviceProfile): PerfTier {
  const o = getOverride();
  return o === 'auto' ? downgradeTier(p.tier) : o;
}

/** 把档位与设备类型写到 <html>，CSS / 星空据此降级 */

/** 旧 WebView（Chrome 64–79）统一走极简渲染，避免高斯模糊/大面积滤镜拖死。 */
function isLegacyWebView(): boolean {
  if (typeof navigator === 'undefined') return false;
  const ua = navigator.userAgent || '';
  const m = /Chrome\/(\d+)/.exec(ua);
  if (!m) return false;
  const v = Number(m[1]);
  return v >= 64 && v <= 79;
}

export function applyProfile(p: DeviceProfile): PerfTier {
  if (typeof document === 'undefined') return p.tier;
  const tier = resolveTier(p);
  const fps = resolveFps(p);
  const screen = currentScreen();
  const html = document.documentElement;
  const soc = socTuning(p.soc || 'other', p.kind);
  if (isLegacyWebView()) {
    html.setAttribute('data-legacy', '1');
    html.setAttribute('data-perf', 'minimal');
    html.setAttribute('data-fps', '30');
    html.setAttribute('data-soc-blur', '0');
    html.style.setProperty('--soc-star-scale', '0.45');
    try { window.dispatchEvent(new CustomEvent('zw-perf-change', { detail: { tier: 'minimal', fps: 30, profile: p } })); } catch {}
    return 'minimal';
  }
  html.setAttribute('data-perf', tier);
  html.setAttribute('data-fps', String(fps));
  html.setAttribute('data-device', p.kind);
  html.setAttribute('data-os', p.osFamily.toLowerCase());
  html.setAttribute('data-soc', p.kind === 'desktop' ? 'desktop' : soc.family);
  html.setAttribute('data-soc-fx', soc.fx);
  html.setAttribute('data-soc-blur', soc.allowBlur ? '1' : '0');
  // 屏幕档位：只负责排版；性能档位仍由芯片/GPU 决定，两者互不替代。
  html.setAttribute('data-screen', screen.mode);
  html.setAttribute('data-orientation', screen.orientation);
  html.style.setProperty('--screen-w', `${screen.width}px`);
  html.style.setProperty('--screen-h', `${screen.height}px`);
  html.style.setProperty('--screen-vw', `${(screen.width / 100).toFixed(2)}px`);
  html.style.setProperty('--soc-star-scale', String(soc.starScale));
  html.style.setProperty('--soc-max-fps', String(soc.maxFps));
  try {
    window.dispatchEvent(new CustomEvent('zw-perf-change', { detail: { tier, fps, profile: p, screen } }));
  } catch {
    /* ignore */
  }
  return tier;
}

/* ── GPU / 芯片识别 ─────────────────────────────────────────── */

let gpuCache: { renderer: string; vendor: string } | null | undefined;

export function getGpuInfo(): { renderer: string; vendor: string } | null {
  if (gpuCache !== undefined) return gpuCache;
  if (typeof document === 'undefined') return null;
  try {
    const canvas = document.createElement('canvas');
    const gl = (canvas.getContext('webgl2') || canvas.getContext('webgl')) as WebGLRenderingContext | null;
    if (!gl) {
      gpuCache = null;
      return null;
    }
    const ext = gl.getExtension('WEBGL_debug_renderer_info');
    const renderer = ext
      ? String(gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) || '')
      : String(gl.getParameter(gl.RENDERER) || '');
    const vendor = ext
      ? String(gl.getParameter(ext.UNMASKED_VENDOR_WEBGL) || '')
      : String(gl.getParameter(gl.VENDOR) || '');
    gpuCache = renderer || vendor ? { renderer, vendor } : null;
  } catch {
    gpuCache = null;
  }
  return gpuCache;
}

interface GpuFriendly {
  chip: string;
  gpuClass: GpuClass;
  software: boolean;
}

/** 只展示 WebGL 能确认的 GPU 型号，不再用 GPU 反推手机 SoC */
function friendlyChip(renderer: string, vendor: string): GpuFriendly {
  const r = (renderer || '').replace(/\s+/g, ' ').trim();

  if (!r) {
    return {
      chip: vendor ? `${vendor} GPU` : '浏览器未公开 GPU',
      gpuClass: 'software',
      software: false,
    };
  }

  if (/llvmpipe|swiftshader|software (rasterizer|adapter)|microsoft basic render/i.test(r)) {
    return { chip: '软件渲染（非设备 GPU）', gpuClass: 'software', software: true };
  }

  const appleM = /Apple\s+M(\d+)(?:\s+(Pro|Max|Ultra))?/i.exec(r);
  if (appleM) {
    return { chip: `Apple M${appleM[1]}${appleM[2] ? ` ${appleM[2]}` : ''}`, gpuClass: 'high', software: false };
  }
  if (/Apple GPU/i.test(r)) return { chip: 'Apple GPU', gpuClass: 'high', software: false };

  const adreno = /Adreno\s*(?:\(TM\)\s*)?(\d{3})/i.exec(r);
  if (adreno) {
    const num = adreno[1];
    const gpuClass: GpuClass = Number(num) >= 700 ? 'high' : Number(num) >= 600 ? 'mid' : 'low';
    return { chip: `Adreno ${num}`, gpuClass, software: false };
  }

  const mali = /Mali-([A-Z0-9]+)/i.exec(r);
  if (mali) {
    const model = mali[1].toUpperCase();
    const gpuClass: GpuClass = /^G7/.test(model) ? 'high' : /^G(5|6)/.test(model) ? 'mid' : 'low';
    return { chip: `Mali-${model}`, gpuClass, software: false };
  }

  const nv = /(?:NVIDIA|GeForce)\s*(?:GeForce\s*)?(RTX|GTX|MX)?\s*(\d{3,4})/i.exec(r);
  if (nv) {
    const series = (nv[1] || '').toUpperCase();
    const num = Number(nv[2]);
    const gpuClass: GpuClass = series === 'RTX' || (series === 'GTX' && num >= 1600) ? 'high' : 'mid';
    return { chip: `NVIDIA ${series ? `${series} ` : ''}${nv[2]}`, gpuClass, software: false };
  }

  if (/Intel/i.test(r)) {
    if (/Arc/i.test(r)) return { chip: 'Intel Arc', gpuClass: 'high', software: false };
    if (/Iris Xe/i.test(r)) return { chip: 'Intel Iris Xe', gpuClass: 'mid', software: false };
    if (/Iris/i.test(r)) return { chip: 'Intel Iris', gpuClass: 'mid', software: false };
    if (/UHD/i.test(r)) return { chip: 'Intel UHD Graphics', gpuClass: 'mid', software: false };
    if (/HD Graphics/i.test(r)) return { chip: 'Intel HD Graphics', gpuClass: 'low', software: false };
    return { chip: 'Intel 核显', gpuClass: 'mid', software: false };
  }

  const amd = /(?:AMD|Radeon)\s*(RX)?\s*(\d{3,4})/i.exec(r);
  if (amd) {
    const gpuClass: GpuClass = amd[1] ? 'high' : 'mid';
    return { chip: `AMD Radeon${amd[1] ? ' RX' : ''} ${amd[2]}`, gpuClass, software: false };
  }

  const short = r.replace(/^ANGLE\s*\((.*)\)$/i, '$1').slice(0, 64);
  return { chip: short, gpuClass: 'mid', software: false };
}

/* ── 系统识别 ───────────────────────────────────────────────── */

interface HighEntropy {
  model?: string;
  platformVersion?: string;
  architecture?: string;
  bitness?: string;
}

async function uaHighEntropy(): Promise<HighEntropy | null> {
  if (typeof navigator === 'undefined') return null;
  const nav = navigator as Navigator & {
    userAgentData?: { getHighEntropyValues?: (hints: string[]) => Promise<HighEntropy> };
  };
  const uad = nav.userAgentData;
  if (!uad?.getHighEntropyValues) return null;
  try {
    return await Promise.race([
      uad.getHighEntropyValues(['model', 'platformVersion', 'architecture', 'bitness']),
      new Promise<null>((resolve) => setTimeout(() => resolve(null), 350)),
    ]);
  } catch {
    return null;
  }
}

function parseOs(ua: string, ch: HighEntropy | null): { family: string; name: string; version?: string } {
  const pv = ch?.platformVersion ? String(ch.platformVersion) : '';

  const android = /Android\s+([\d.]+)/i.exec(ua);
  if (android || /Android/i.test(ua)) {
    const version = pv || android?.[1] || '';
    const major = version ? version.split('.')[0] : '';
    return { family: 'Android', name: major ? `Android ${major}` : 'Android', version: version || undefined };
  }

  if (/HarmonyOS|OpenHarmony/i.test(ua)) {
    const m = /HarmonyOS\s*([\d.]+)?/i.exec(ua);
    return { family: 'HarmonyOS', name: `HarmonyOS${m?.[1] ? ` ${m[1]}` : ''}`, version: m?.[1] };
  }

  if (/iPad|iPhone|iPod/i.test(ua)) {
    const m = /OS\s+(\d+)[_.](\d+)/i.exec(ua);
    const version = m ? `${m[1]}.${m[2]}` : undefined;
    return { family: 'iOS', name: version ? `iOS ${version}` : 'iOS', version };
  }

  if (/Windows NT/i.test(ua) || /^Windows/i.test(pv)) {
    const major = pv ? Number(pv.split('.')[0]) : 0;
    const nt = /Windows NT ([\d.]+)/i.exec(ua)?.[1];
    if (major >= 13 || nt === '10.0') {
      // Windows 11 与 Win10 的 UA 都是 NT 10.0；有 UA-CH 时以主版本判断
      return {
        family: 'Windows',
        name: major >= 13 ? 'Windows 11' : 'Windows 10 / 11',
        version: pv || nt || undefined,
      };
    }
    return { family: 'Windows', name: nt ? `Windows NT ${nt}` : 'Windows', version: pv || nt };
  }

  if (/Mac OS X|Macintosh/i.test(ua)) {
    const m = /Mac OS X\s+(\d+)[_.](\d+)/i.exec(ua);
    const version = m ? `${m[1]}.${m[2]}` : undefined;
    return { family: 'macOS', name: version ? `macOS ${version}` : 'macOS', version };
  }

  if (/Linux/i.test(ua)) return { family: 'Linux', name: 'Linux', version: pv || undefined };
  return { family: 'Other', name: '未知系统' };
}

/** 桌面壳 os.getOSInfo 只给 name/version；Windows 用 build 号区分 10 / 11。 */
function desktopOsName(rawName: string, version: string): string {
  const name = (rawName || '').trim();
  if (/windows/i.test(name)) {
    const build = Number((/(?:build\s*)?(\d{5,})/i.exec(version) || [])[1] || 0);
    if (build >= 22000) return 'Windows 11';
    if (build >= 10240) return 'Windows 10';
    return version ? `Windows ${version}` : 'Windows';
  }
  if (/mac|darwin/i.test(name)) {
    const m = /(\d+)[._](\d+)/.exec(version);
    return m ? `macOS ${m[1]}.${m[2]}` : 'macOS';
  }
  return version ? `${name} ${version}`.trim() : name;
}

function detectKind(ua: string): DeviceKind {
  if (typeof window === 'undefined') return 'desktop';
  const touch = navigator.maxTouchPoints > 1;
  const iPadOs = /Macintosh/i.test(ua) && touch;
  if (/iPad/i.test(ua) || iPadOs) return 'tablet';
  if (/Android|iPhone|iPod|Mobile/i.test(ua)) {
    // 大屏 Android 且无电话段，多半是平板
    if (/Android/i.test(ua) && !/Mobile/i.test(ua) && Math.min(screen.width, screen.height) >= 600) return 'tablet';
    return 'phone';
  }
  if (touch && window.innerWidth < 900) return 'phone';
  return 'desktop';
}

/* ── 原生壳（Windows / Android）可选增强 ───────────────────── */

interface NativeDisplay {
  width: number;
  height: number;
  scale?: number;
}

interface NativeBits {
  chip?: string;
  cpu?: string;
  model?: string;
  osName?: string;
  osVersion?: string;
  arch?: string;
  cores?: number;
  display?: NativeDisplay;
}

async function nativeBits(): Promise<NativeBits> {
  const out: NativeBits = {};
  if (typeof window === 'undefined') return out;
  const w = window as unknown as {
    ShushuNative?: { getDeviceInfo?: () => string };
    Neutralino?: {
      computer?: {
        getCPUInfo?: () => Promise<{
          vendor?: string;
          model?: string;
          logicalCores?: number;
          physicalCores?: number;
        }>;
        getDisplays?: () => Promise<Array<{
          resolution?: { width?: number; height?: number };
          width?: number;
          height?: number;
          scale?: number;
        }>>;
      };
      os?: { getOSInfo?: () => Promise<{ name?: string; version?: string }> };
    };
  };

  const tasks: Promise<void>[] = [];

  // Android APK 原生桥（旧版没有该方法，自动跳过）
  if (w.ShushuNative?.getDeviceInfo) {
    tasks.push((async () => {
      try {
        const d = JSON.parse(w.ShushuNative!.getDeviceInfo!()) as Record<string, string>;
        const soc = d.soc || d.chip;
        if (soc) out.chip = soc;
        const model = [d.manufacturer, d.model].filter(Boolean).join(' ');
        if (model) out.model = model;
        if (d.release) out.osName = `Android ${d.release}`;
        if (d.sdkInt || d.buildId) {
          out.osVersion = [d.sdkInt ? `API ${d.sdkInt}` : '', d.buildId || ''].filter(Boolean).join(' · ');
        } else if (d.release) {
          out.osVersion = d.release;
        }
        if (d.arch) out.arch = d.arch;
        const cores = Number(d.cores || d.cpuCount);
        if (Number.isFinite(cores) && cores > 0) out.cores = cores;
        const dw = Number(d.displayWidth);
        const dh = Number(d.displayHeight);
        if (Number.isFinite(dw) && dw > 0 && Number.isFinite(dh) && dh > 0) {
          const scale = Number(d.scale);
          out.display = { width: Math.round(dw), height: Math.round(dh), scale: Number.isFinite(scale) && scale > 0 ? scale : undefined };
        }
      } catch {
        /* ignore */
      }
    })());
  }

  if (w.Neutralino?.computer?.getCPUInfo) {
    tasks.push((async () => {
      try {
        const c = await w.Neutralino!.computer!.getCPUInfo!();
        const cpu = [c?.vendor, c?.model].filter(Boolean).join(' ').trim();
        if (cpu) out.cpu = cpu;
        const cores = Number(c?.logicalCores || c?.physicalCores);
        if (Number.isFinite(cores) && cores > 0) out.cores = cores;
      } catch {
        /* ignore */
      }
    })());
  }

  // Windows 桌面壳可直接拿到主显示器物理分辨率，比浏览器 screen 更准
  if (w.Neutralino?.computer?.getDisplays) {
    tasks.push((async () => {
      try {
        const displays = await w.Neutralino!.computer!.getDisplays!();
        const d = Array.isArray(displays) ? displays[0] : null;
        const width = Number(d?.resolution?.width ?? d?.width);
        const height = Number(d?.resolution?.height ?? d?.height);
        const scale = Number(d?.scale);
        if (Number.isFinite(width) && width > 0 && Number.isFinite(height) && height > 0) {
          out.display = {
            width: Math.round(width),
            height: Math.round(height),
            scale: Number.isFinite(scale) && scale > 0 ? scale : undefined,
          };
        }
      } catch {
        /* ignore */
      }
    })());
  }

  if (w.Neutralino?.os?.getOSInfo) {
    tasks.push((async () => {
      try {
        const o = await w.Neutralino!.os!.getOSInfo!();
        if (o?.name) {
          const ver = String(o.version || '');
          out.osName = desktopOsName(String(o.name), ver);
          if (ver) out.osVersion = ver;
        }
      } catch {
        /* ignore */
      }
    })());
  }

  await Promise.all(tasks);
  return out;
}

/* ── 综合检测 ───────────────────────────────────────────────── */

let detection: Promise<DeviceProfile> | null = null;

export function detectProfile(force = false): Promise<DeviceProfile> {
  if (!detection || force) detection = runDetection();
  return detection;
}

async function runDetection(): Promise<DeviceProfile> {
  const ua = typeof navigator !== 'undefined' ? navigator.userAgent : '';
  const noNative: NativeBits = {};
  const [ch, native, refreshHz] = await Promise.all([
    uaHighEntropy(),
    // 原生桥异常时不能卡住开机流程
    Promise.race([nativeBits(), new Promise<NativeBits>((resolve) => setTimeout(() => resolve(noNative), 500))]),
    measureRefreshRate(),
  ]);
  const gpu = getGpuInfo();
  const gpuFriendly = friendlyChip(gpu?.renderer || '', gpu?.vendor || '');

  const browserCores = Number(navigator.hardwareConcurrency);
  const nativeCores = Number(native.cores);
  const cores = nativeCores > 0
    ? Math.round(nativeCores)
    : browserCores > 0
      ? Math.round(browserCores)
      : 4;
  const coresSource: InfoSource = nativeCores > 0 ? 'native' : browserCores > 0 ? 'browser' : 'estimated';

  const rawMem = Number((navigator as Navigator & { deviceMemory?: number }).deviceMemory);
  const memoryGB = Number.isFinite(rawMem) && rawMem > 0 ? rawMem : undefined;
  const memorySource: InfoSource = memoryGB ? 'browser' : 'unavailable';

  const rawDpr = Number(window.devicePixelRatio) || 1;
  const os = parseOs(ua, ch);
  if (native.osName) os.name = native.osName;
  if (native.osVersion) os.version = native.osVersion;
  const kind = detectKind(ua);

  // 屏幕：原生显示器 > screen × dpr 换算 > 未公开
  const screenW = typeof screen !== 'undefined' ? Number(screen.width) : 0;
  const screenH = typeof screen !== 'undefined' ? Number(screen.height) : 0;
  const cssW = Math.round(screenW || window.innerWidth || 0);
  const cssH = Math.round(screenH || window.innerHeight || 0);
  const viewW = Math.round(window.innerWidth || cssW || 0);
  const viewH = Math.round(window.innerHeight || cssH || 0);
  const screenMode = screenModeOf(viewW, viewH);
  const orientation: Orientation = viewH >= viewW ? 'portrait' : 'landscape';
  let physW = 0;
  let physH = 0;
  let screenText = '浏览器未公开';
  let screenSource: InfoSource = 'unavailable';

  if (native.display && native.display.width > 0 && native.display.height > 0) {
    physW = native.display.width;
    physH = native.display.height;
    screenSource = 'native';
    const scale = native.display.scale;
    screenText = `${physW}×${physH}${scale && Math.abs(scale - 1) > 0.01 ? `（缩放 ${Math.round(scale * 100)}%）` : ''}`;
  } else if (cssW > 0 && cssH > 0) {
    physW = Math.round(cssW * rawDpr);
    physH = Math.round(cssH * rawDpr);
    screenSource = 'browser';
    screenText = rawDpr === 1
      ? `${physW}×${physH}`
      : `${physW}×${physH}（CSS ${cssW}×${cssH} @${Number(rawDpr.toFixed(2))}x 换算）`;
  }

  const chip = native.chip || gpuFriendly.chip;
  const chipSource: InfoSource = native.chip ? 'native' : gpu ? 'webgl' : 'unavailable';
  const gpuSource: InfoSource = gpu ? 'webgl' : 'unavailable';
  const model = ch?.model ? String(ch.model) : native.model;
  const socInfo = detectSoc(chip, gpu?.renderer || '', ua, model);

  let score = 50;
  const reasons: string[] = [];

  if (cores >= 12) score += 18;
  else if (cores >= 8) score += 14;
  else if (cores >= 6) score += 8;
  else if (cores >= 4) score += 2;
  else if (cores >= 3) score -= 4;
  else score -= 16;
  reasons.push(`${cores} 核 CPU${coresSource === 'estimated' ? '（估算）' : ''}`);

  if (memoryGB !== undefined) {
    if (memoryGB >= 16) score += 12;
    else if (memoryGB >= 8) score += 8;
    else if (memoryGB >= 6) score += 5;
    else if (memoryGB >= 4) score += 2;
    else score -= 12;
    reasons.push(`${memoryGB >= 8 ? '≥' : ''}${memoryGB}GB 内存`);
  }

  if (gpuFriendly.gpuClass === 'high') score += 20;
  else if (gpuFriendly.gpuClass === 'mid') score += 8;
  else if (gpuFriendly.gpuClass === 'low') score -= 12;
  else score -= 35;
  reasons.push(`GPU：${gpuFriendly.chip}`);
  if (native.chip) reasons.push(`芯片：${native.chip}`);
  if (native.cpu) reasons.push(`CPU：${native.cpu}`);

  // 高 DPR 小屏 = 像素填充压力更大，轻微降分
  if (kind === 'phone' && rawDpr >= 3 && Math.min(cssW, cssH) <= 430) {
    score -= 3;
    reasons.push('高像素密度小屏');
  }

  score = Math.max(0, Math.min(100, Math.round(score)));
  // 高分还不够，必须 GPU 不是低端档才给 high；避免“8 核 + 中端 GPU”被误判成旗舰。
  const tier: PerfTier = score >= 76 && gpuFriendly.gpuClass !== 'low'
    ? 'high'
    : score >= 52
      ? 'mid'
      : 'low';
  const fps = Math.max(30, Math.min(refreshHz, fpsCapForTier(tier)));

  const signature = [
    cores,
    `${refreshHz}hz`,
    gpuFriendly.chip.slice(0, 40),
    `${physW}x${physH}`,
    rawDpr.toFixed(2),
    os.family,
  ].join('|');

  return {
    v: 3,
    at: Date.now(),
    kind,
    osFamily: os.family,
    osName: os.name,
    osVersion: os.version,
    arch: ch?.architecture ? `${ch.architecture}${ch.bitness ? ` ${ch.bitness}` : ''}` : native.arch,
    chip,
    gpu: gpu?.renderer || (gpuFriendly.software ? '浏览器未提供 WebGL 渲染器' : '未获取到 GPU 信息'),
    cpu: native.cpu,
    model,
    cores,
    coresSource,
    memoryGB,
    memorySource,
    refreshHz,
    fps,
    dpr: Number(rawDpr.toFixed(2)),
    screen: screenText,
    screenSource,
    cssWidth: viewW,
    cssHeight: viewH,
    screenMode,
    orientation,
    chipSource,
    gpuSource,
    gpuSoftware: gpuFriendly.software,
    tier,
    score,
    gpuClass: gpuFriendly.gpuClass,
    soc: socInfo.family,
    socName: socInfo.name,
    socFx: socTuning(socInfo.family, kind).fx,
    socSource: socInfo.source,
    reasons,
    signature,
  };
}

/** 一句话描述，抽屉入口 / 弹窗标题复用 */
export function profileLine(p: DeviceProfile): string {
  return `${p.chip} · ${p.osName}${p.osVersion ? ` · ${p.osVersion}` : ''}`;
}
