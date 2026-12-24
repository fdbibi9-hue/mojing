#!/usr/bin/env node
/**
 * 打包前静态资源密钥扫描。
 * 只扫客户端会带走的 .next/static 与 public（跳过 datasets 古籍正文、下载包和图片），
 * 防止 NEXT_PUBLIC_* 误用或把服务端 key 写进前端。
 */
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, extname } from 'node:path';

const ROOTS = process.argv.slice(2);
const targets = ROOTS.length ? ROOTS : ['.next/static', 'public'];
const TEXT = new Set(['.js', '.mjs', '.cjs', '.json', '.html', '.css', '.txt', '.xml', '.svg', '.map']);
const SKIP_DIRS = new Set(['datasets', 'download', 'files', 'node_modules']);
const PATTERNS = [
  [/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/, '私钥'],
  [/\bsk-[A-Za-z0-9_-]{20,}\b/, '疑似 API Key（sk-）'],
  [/\b(?:INTERPRET_API_KEY|AI_API_KEY|AI_\d+_KEY|NETEASE_COOKIE|MUSIC_PROXY_SECRET|AUTH_SERVICE_URL)\b/, '服务端密钥变量名'],
  [/\b(?:service_role|SUPABASE_SERVICE_ROLE_KEY)\b/, '数据库服务角色'],
];

function walk(dir, out = []) {
  let entries;
  try { entries = readdirSync(dir); } catch { return out; }
  for (const name of entries) {
    const full = join(dir, name);
    const st = statSync(full);
    if (st.isDirectory()) {
      if (SKIP_DIRS.has(name)) continue;
      walk(full, out);
    } else if (TEXT.has(extname(name).toLowerCase()) && st.size < 8 * 1024 * 1024) {
      out.push(full);
    }
  }
  return out;
}

const hits = [];
for (const root of targets) {
  for (const file of walk(root)) {
    const text = readFileSync(file, 'utf8');
    for (const [re, label] of PATTERNS) {
      if (re.test(text)) hits.push(`${label}: ${file}`);
    }
  }
}
if (hits.length) {
  console.error('客户端静态资源中发现敏感信息：');
  for (const hit of hits) console.error(' - ' + hit);
  process.exit(1);
}
console.log(`客户端密钥扫描通过：${targets.join(', ')}`);
