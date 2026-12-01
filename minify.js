#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");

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

function minifyHtml(html) {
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

function main() {
  if (!fs.existsSync(SOURCE)) {
    console.error(`No se encontró ${SOURCE}`);
    process.exit(1);
  }

  const html = fs.readFileSync(SOURCE, "utf8");
  const minified = minifyHtml(html);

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

main();
