'use client';

/**
 * 客户端 v4.0 数据缓存。
 *
 * 服务端按需解压年份文件，只把当前命盘的一条记录发给客户端；
 * 客户端用 IndexedDB 保存已下载记录，积分面板里可逐条删除或清空。
 */
export type V4CachePayload = {
  found: boolean;
  k: string;
  y?: number;
  m?: number;
  d?: number;
  h?: number;
  g?: string;
  ms?: string | null;
  t?: Record<string, number> | null;
  c: Record<string, string>;
  topics?: [string, string][];
  source?: { attribution?: string; license?: string; generatedAt?: string };
  error?: string;
};

export type V4CachedRecord = {
  k: string;
  label: string;
  savedAt: number;
  bytes: number;
  data: V4CachePayload;
};

const DB_NAME = 'zw-v4-cache';
const STORE = 'records';
const VERSION = 1;
const EVENT = 'zw:v4-cache-updated';

let dbPromise: Promise<IDBDatabase> | null = null;

function openDB(): Promise<IDBDatabase> {
  if (typeof window === 'undefined' || !('indexedDB' in window)) {
    return Promise.reject(new Error('IndexedDB 不可用'));
  }
  if (dbPromise) return dbPromise;
  dbPromise = new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(STORE)) {
        db.createObjectStore(STORE, { keyPath: 'k' });
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error || new Error('打开缓存失败'));
  });
  return dbPromise;
}

function reqDone<T>(req: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error || new Error('缓存操作失败'));
  });
}

function notify() {
  try {
    window.dispatchEvent(new Event(EVENT));
  } catch {
    /* ignore */
  }
}

export function v4CacheSize(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 KB';
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  return `${(bytes / 1024 / 1024).toFixed(1)} MB`;
}

export function v4RecordLabel(p: Pick<V4CachePayload, 'y' | 'm' | 'd' | 'h' | 'g'>): string {
  const pad = (n?: number) => String(n ?? 0).padStart(2, '0');
  const hourNames = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
  const h = typeof p.h === 'number' && p.h >= 0 && p.h <= 11 ? `${hourNames[p.h]}时` : '—';
  const g = p.g === 'male' ? '男' : p.g === 'female' ? '女' : '—';
  return `${p.y ?? '—'}-${pad(p.m)}-${pad(p.d)} ${h} · ${g}`;
}

export async function getV4Cache(k: string): Promise<V4CachedRecord | null> {
  if (typeof window === 'undefined') return null;
  try {
    const db = await openDB();
    const tx = db.transaction(STORE, 'readonly');
    const rec = await reqDone(tx.objectStore(STORE).get(k) as IDBRequest<V4CachedRecord | undefined>);
    return rec ?? null;
  } catch {
    return null;
  }
}

export async function listV4Cache(): Promise<V4CachedRecord[]> {
  if (typeof window === 'undefined') return [];
  try {
    const db = await openDB();
    const tx = db.transaction(STORE, 'readonly');
    const all = await reqDone(tx.objectStore(STORE).getAll() as IDBRequest<V4CachedRecord[]>);
    return all.sort((a, b) => b.savedAt - a.savedAt);
  } catch {
    return [];
  }
}

export async function saveV4Cache(data: V4CachePayload, label?: string): Promise<boolean> {
  if (typeof window === 'undefined' || !data?.k || !data.c) return false;
  try {
    const db = await openDB();
    const payload = JSON.stringify(data);
    const bytes = new Blob([payload]).size;
    const entry: V4CachedRecord = {
      k: data.k,
      label: label || v4RecordLabel(data),
      savedAt: Date.now(),
      bytes,
      data,
    };
    const tx = db.transaction(STORE, 'readwrite');
    tx.objectStore(STORE).put(entry);
    await new Promise<void>((resolve, reject) => {
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error || new Error('写入缓存失败'));
      tx.onabort = () => reject(tx.error || new Error('写入缓存已取消'));
    });
    notify();
    return true;
  } catch {
    return false;
  }
}

export async function removeV4Cache(k: string): Promise<void> {
  if (typeof window === 'undefined' || !k) return;
  try {
    const db = await openDB();
    const tx = db.transaction(STORE, 'readwrite');
    tx.objectStore(STORE).delete(k);
    await new Promise<void>((resolve) => {
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
      tx.onabort = () => resolve();
    });
    notify();
  } catch {
    /* ignore */
  }
}

export async function removeV4CacheByPrefix(prefix: string): Promise<void> {
  if (typeof window === 'undefined' || !prefix) return;
  const all = await listV4Cache();
  for (const rec of all) {
    if (rec.k.startsWith(prefix)) await removeV4Cache(rec.k);
  }
}

export async function clearV4Cache(): Promise<void> {
  if (typeof window === 'undefined') return;
  try {
    const db = await openDB();
    const tx = db.transaction(STORE, 'readwrite');
    tx.objectStore(STORE).clear();
    await new Promise<void>((resolve) => {
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
      tx.onabort = () => resolve();
    });
    notify();
  } catch {
    /* ignore */
  }
}

export function onV4CacheChange(fn: () => void): () => void {
  if (typeof window === 'undefined') return () => {};
  window.addEventListener(EVENT, fn);
  return () => window.removeEventListener(EVENT, fn);
}
