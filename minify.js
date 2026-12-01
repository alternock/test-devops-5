#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const { minify } = require("terser");

const ROOT = __dirname;
const SOURCE = path.join(ROOT, "main.html");
const OUT_DIR = path.join(ROOT, "dist");
const TARGET = path.join(OUT_DIR, "index.html");
const MARK = "\u0000";

function minifyCss(css) {
  return css
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/\s+/g, " ")
    .replace(/\s*([{}:;,>])\s*/g, "$1")
    .replace(/;}/g, "}")
    .replace(/\s*!\s*important/gi, "!important")
    .trim();
}

function minifyStyleTag(tag) {
  return tag.replace(
    /^(<style\b[^>]*>)([\s\S]*?)(<\/style>)$/i,
    (_, open, css, close) => open + minifyCss(css) + close
  );
}

async function minifyHtml(html) {
  const scripts = [];
  let scriptHash;
  const scriptPattern = /<script\b([^>]*)>([\s\S]*?)<\/script>/gi;

  for (const match of html.matchAll(scriptPattern)) {
    const [tag, attributes, content] = match;
    if (!content.trim() || /\bsrc\s*=/i.test(attributes) ||
        (/\btype\s*=/i.test(attributes) && !/\btype\s*=\s*["'](?:module|text\/javascript)["']/i.test(attributes))) {
      scripts.push(tag);
      continue;
    }

    const result = await minify(content, {
      module: /\btype\s*=\s*["']module["']/i.test(attributes),
      format: { comments: false, inline_script: true }
    });
    if (typeof result.code !== "string") throw new Error("No se pudo minificar el script.");
    if (/\bdata-deploy-csp\b/i.test(attributes)) {
      if (scriptHash) throw new Error("Solo se admite un script con data-deploy-csp.");
      scriptHash = crypto.createHash("sha256").update(result.code).digest("base64");
    }
    scripts.push(`<script${attributes}>${result.code}</script>`);
  }

  let scriptIndex = 0;
  html = html.replace(scriptPattern, () => scripts[scriptIndex++]);
  if (scriptHash) {
    let replaced = false;
    html = html.replace(/script-src\s+([^;"]*)/i, (directive) => {
      const updated = directive.replace(/'sha256-[A-Za-z0-9+/]+=*'/, () => {
        replaced = true;
        return `'sha256-${scriptHash}'`;
      });
      return updated;
    });
    if (!replaced) throw new Error("No se encontró el hash CSP del script.");
  }

  const protectedBlocks = [];

  const protect = (value) => {
    const token = MARK + protectedBlocks.length + MARK;
    protectedBlocks.push(value);
    return token;
  };

  let out = html
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, (tag) => protect(minifyStyleTag(tag)))
    .replace(/<(pre|textarea|script)\b[^>]*>[\s\S]*?<\/\1>/gi, (block) => protect(block));

  out = out
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/\s+/g, " ")
    .replace(/>\s+</g, "><")
    .trim();

  return out.replace(new RegExp(MARK + "(\\d+)" + MARK, "g"), (_, index) => protectedBlocks[Number(index)]);
}

async function main() {
  if (!fs.existsSync(SOURCE)) {
    console.error(`No se encontró ${SOURCE}`);
    process.exit(1);
  }

  const html = fs.readFileSync(SOURCE, "utf8");
  const minified = await minifyHtml(html);

  if (!/^<!doctype html>/i.test(minified) || !/<\/html>$/i.test(minified)) {
    console.error("El HTML minificado no parece válido; se aborta para no sobrescribir dist/index.html.");
    process.exit(1);
  }

  fs.mkdirSync(OUT_DIR, { recursive: true });
  fs.writeFileSync(TARGET, minified, "utf8");

  const before = Buffer.byteLength(html, "utf8");
  const after = Buffer.byteLength(minified, "utf8");
  const saved = before - after;
  const pct = before ? ((saved / before) * 100).toFixed(1) : "0.0";

  console.log(`main.html       ${before} B`);
  console.log(`dist/index.html ${after} B`);
  console.log(`Ahorro          ${saved} B (${pct}%)`);
}

main().catch((error) => {
  console.error(`Error al generar dist/index.html: ${error.message}`);
  process.exitCode = 1;
});
