// Offline docs search MCP server. Indexes docs/<library>/**/*.md(x) by heading section, ranks with BM25.
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative, resolve, dirname, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";

const here = dirname(fileURLToPath(import.meta.url));
const DOCS_DIR = resolve(process.env.DOCS_DIR ?? join(here, "..", "..", "docs"));
const MAX_SECTION_CHARS = 2000;

const tokenize = (text) => text.toLowerCase().match(/[a-z0-9_]{2,}/g) ?? [];

function walk(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...walk(p));
    else if (/\.mdx?$/i.test(name)) out.push(p);
  }
  return out;
}

function buildIndex() {
  const sections = [];
  let libraries = [];
  try {
    libraries = readdirSync(DOCS_DIR).filter((d) => statSync(join(DOCS_DIR, d)).isDirectory());
  } catch {
    return { sections, libraries, df: new Map(), avgLen: 1 };
  }
  for (const library of libraries) {
    for (const file of walk(join(DOCS_DIR, library))) {
      const path = relative(DOCS_DIR, file).split(sep).join("/");
      const text = readFileSync(file, "utf8").replace(/^---[\s\S]*?---\s*/, ""); // strip frontmatter
      let heading = path;
      let buf = [];
      const flush = () => {
        const body = buf.join("\n").trim();
        if (body) sections.push({ library, path, heading, body });
        buf = [];
      };
      for (const line of text.split(/\r?\n/)) {
        const h = /^#{1,3}\s+(.*)/.exec(line);
        if (h) { flush(); heading = h[1].trim(); }
        buf.push(line);
      }
      flush();
    }
  }
  const df = new Map();
  let total = 0;
  for (const s of sections) {
    const tokens = tokenize(`${s.heading} ${s.heading} ${s.path} ${s.body}`);
    s.len = tokens.length;
    total += tokens.length;
    s.tf = new Map();
    for (const t of tokens) s.tf.set(t, (s.tf.get(t) ?? 0) + 1);
    for (const t of s.tf.keys()) df.set(t, (df.get(t) ?? 0) + 1);
  }
  return { sections, libraries, df, avgLen: total / Math.max(1, sections.length) };
}

const index = buildIndex();

function search(query, library, limit) {
  const terms = [...new Set(tokenize(query))];
  const N = index.sections.length;
  const k1 = 1.2, b = 0.75;
  const scored = [];
  for (const s of index.sections) {
    if (library && s.library !== library) continue;
    let score = 0;
    for (const t of terms) {
      const f = s.tf.get(t);
      if (!f) continue;
      const idf = Math.log(1 + (N - index.df.get(t) + 0.5) / (index.df.get(t) + 0.5));
      score += idf * ((f * (k1 + 1)) / (f + k1 * (1 - b + (b * s.len) / index.avgLen)));
    }
    if (score > 0) scored.push({ s, score });
  }
  return scored.sort((a, b2) => b2.score - a.score).slice(0, limit).map((x) => x.s);
}

const text = (t) => ({ content: [{ type: "text", text: t }] });
const server = new McpServer({ name: "offline-docs", version: "1.0.0" });

server.tool(
  "list_doc_libraries",
  "List the offline documentation libraries available (e.g. nextjs, react, tailwind).",
  {},
  async () => text(index.libraries.length ? index.libraries.join("\n") : `No docs found in ${DOCS_DIR}. Run scripts/get-docs.ps1.`)
);

server.tool(
  "search_docs",
  "Search offline framework docs. Use before writing framework-specific code.",
  {
    query: z.string().min(2).describe("What to look for, e.g. 'server actions form validation'"),
    library: z.string().optional().describe("Limit to one library: " + index.libraries.join(", ")),
    limit: z.number().int().min(1).max(10).optional(),
  },
  async ({ query, library, limit }) => {
    const hits = search(query, library, limit ?? 5);
    if (!hits.length) return text("No matches. Try other words or another library.");
    return text(
      hits
        .map((h) => `## [${h.library}] ${h.heading}\nfile: ${h.path}\n\n${h.body.slice(0, MAX_SECTION_CHARS)}`)
        .join("\n\n---\n\n")
    );
  }
);

server.tool(
  "read_doc",
  "Read a full doc file by the path returned from search_docs.",
  { path: z.string().describe("Path like 'nextjs/01-app/...md'") },
  async ({ path }) => {
    const full = resolve(DOCS_DIR, path);
    if (!full.startsWith(DOCS_DIR + sep)) return text("Path is outside the docs folder.");
    try {
      return text(readFileSync(full, "utf8").slice(0, 20000));
    } catch {
      return text(`Not found: ${path}`);
    }
  }
);

await server.connect(new StdioServerTransport());
console.error(`offline-docs: ${index.sections.length} sections from ${index.libraries.length} libraries`);
