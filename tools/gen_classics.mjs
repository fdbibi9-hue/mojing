/**
 * 把网页端 lib/classics/data/*.ts 转成 Flutter 可读的 assets/data/classics.json。
 *
 * 网页端只收录公版古籍（紫微斗数全集 / 全书 / 骨髓赋），总量 75 段、不到 30KB，
 * 直接进包最稳：知识库与古籍库都能离线打开，不必依赖服务器。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const srcDir = path.join(root, 'reference/web/lib/classics/data');
const outFile = path.join(root, 'assets/data/classics.json');

const files = [
  ['gusuifu.ts', 'guSuiFu'],
  ['quanji.ts', 'ziWeiQuanJi'],
  ['quanshu.ts', 'ziWeiQuanShu'],
];

const books = [];
for (const [file, varName] of files) {
  let code = fs.readFileSync(path.join(srcDir, file), 'utf8');
  code = code.replace(/import[\s\S]*?from\s+['"][^'"]+['"];?/g, '');
  code = code.replace(/export\s+const\s+\w+\s*:\s*Book\s*=/, 'const book =');
  const fn = new Function(`${code}; return book;`);
  const book = fn();
  if (!book || !book.slug || !Array.isArray(book.chapters)) {
    throw new Error(`${file}: 解析失败`);
  }
  books.push(book);
  const paras = book.chapters.reduce((s, c) => s + c.paragraphs.length, 0);
  console.log(`${book.slug}: ${book.chapters.length} 章 / ${paras} 段`);
}

fs.mkdirSync(path.dirname(outFile), { recursive: true });
fs.writeFileSync(outFile, JSON.stringify({ books }, null, 0), 'utf8');
console.log(`→ ${outFile} (${fs.statSync(outFile).size} B)`);
