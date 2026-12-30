#!/usr/bin/env node
/**
 * Standalone knowledge dataset API for hot updates.
 * Reads manifest + JSON from data node (preferred) or local dir.
 * Listen: 127.0.0.1:3011
 */
const http = require("http");
const fs = require("fs");
const path = require("path");

const PORT = Number(process.env.KB_PORT || 3011);
const NODE = (process.env.KNOWLEDGE_DATA_NODE_URL || "http://10.0.0.20:8088").replace(/\/+$/, "");
const LOCAL = process.env.KNOWLEDGE_DATA_DIR || "/opt/ziwei/ziwei-doushu/public/datasets/shushu";
const TTL = 30_000;
let cache = { at: 0, sets: null };

async function fetchJson(url, timeoutMs = 2500) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const res = await fetch(url, { signal: ctrl.signal, headers: { accept: "application/json" } });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  } finally {
    clearTimeout(t);
  }
}

function readLocal(name) {
  try {
    return JSON.parse(fs.readFileSync(path.join(LOCAL, name), "utf8"));
  } catch {
    return null;
  }
}

async function loadSets() {
  if (cache.sets && Date.now() - cache.at < TTL) return cache.sets;
  const remote = await fetchJson(NODE + "/datasets/shushu/manifest.json");
  let sets = remote && Array.isArray(remote.datasets) ? remote.datasets : null;
  if (!sets) {
    const local = readLocal("manifest.json");
    sets = local && Array.isArray(local.datasets) ? local.datasets : [];
  }
  cache = { at: Date.now(), sets };
  return sets;
}

async function loadDataset(id) {
  const remote = await fetchJson(NODE + "/datasets/shushu/" + encodeURIComponent(id) + ".json");
  if (remote) return remote;
  return readLocal(id + ".json");
}

function send(res, code, obj, extraHeaders = {}) {
  const body = JSON.stringify(obj);
  res.writeHead(code, {
    "content-type": "application/json; charset=utf-8",
    "cache-control": code === 200 ? "public, max-age=60, stale-while-revalidate=300" : "no-store",
    "x-robots-tag": "noindex, nofollow",
    "x-kb-hot": "1",
    ...extraHeaders,
  });
  res.end(body);
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url || "/", "http://127.0.0.1");
    if (url.pathname !== "/api/knowledge/dataset" && url.pathname !== "/dataset") {
      return send(res, 404, { error: "not_found" });
    }
    const listFlag = url.searchParams.get("list");
    const name = (url.searchParams.get("name") || "").trim().toLowerCase();
    const q = (url.searchParams.get("q") || "").trim();
    const sets = await loadSets();

    if (listFlag === "1" || listFlag === "true" || !name) {
      const category = (url.searchParams.get("category") || "").trim();
      const list = category ? sets.filter((d) => d.category === category) : sets;
      return send(res, 200, { datasets: list, total: list.length, categories: ["西玄", "东玄"] });
    }
    if (!/^[a-z0-9_]+$/.test(name) || !sets.some((d) => d.id === name)) {
      return send(res, 400, { error: "unknown_dataset" });
    }
    const data = await loadDataset(name);
    if (!data) return send(res, 404, { error: "dataset_unavailable" });
    const meta = sets.find((d) => d.id === name);
    const allChunks = Array.isArray(data.chunks) ? data.chunks : [];
    if (q) {
      const needle = q.toLowerCase();
      const matched = allChunks.filter((c) => {
        if (!c || typeof c !== "object") return false;
        return [c.title, c.text, c.source].some((x) => String(x || "").toLowerCase().includes(needle));
      });
      return send(res, 200, { ...data, meta, query: q, totalChunks: allChunks.length, matchedCount: matched.length, chunks: matched }, { "cache-control": "no-store" });
    }
    return send(res, 200, { ...data, meta, totalChunks: allChunks.length });
  } catch (e) {
    return send(res, 500, { error: "internal", message: String(e && e.message || e) });
  }
});

server.listen(PORT, "127.0.0.1", () => {
  console.log("kb-hot-api listening on 127.0.0.1:" + PORT);
});
