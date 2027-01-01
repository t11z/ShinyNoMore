"use strict";

const fs = require("fs");
const path = require("path");

const repoRoot = path.resolve(__dirname, "..");

function walkFiles(dir, predicate, results = []) {
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkFiles(fullPath, predicate, results);
    } else if (entry.isFile() && predicate(entry.name, fullPath)) {
      results.push(fullPath);
    }
  }
  return results;
}

function isPowerOfTwo(n) {
  return n > 0 && (n & (n - 1)) === 0;
}

function fail(message) {
  console.error("ERROR:", message);
  process.exit(1);
}

// 1. UTF-8 BOM check (.lua and .toc)
console.log("=== 1. UTF-8 BOM Check (.lua & .toc) ===");
const sourceDirs = [path.join(repoRoot, "ShinyNoMore"), path.join(repoRoot, "tests")];
const sourceFiles = [];
for (const dir of sourceDirs) {
  walkFiles(dir, (name) => name.endsWith(".lua") || name.endsWith(".toc"), sourceFiles);
}
const bomErrors = [];
for (const file of sourceFiles) {
  const buf = fs.readFileSync(file);
  if (buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf) {
    bomErrors.push(path.relative(repoRoot, file));
  }
}
if (bomErrors.length > 0) {
  for (const rel of bomErrors) {
    console.error("  [BOM]", rel);
  }
  fail(`Found ${bomErrors.length} file(s) with UTF-8 BOM.`);
}
console.log(`  OK: ${sourceFiles.length} files without BOM.`);

// 2. TOC Coverage & exact case-sensitive check
console.log("\n=== 2. TOC Coverage Check ===");
const addonRoot = path.join(repoRoot, "ShinyNoMore");
const tocPath = path.join(addonRoot, "ShinyNoMore.toc");
if (!fs.existsSync(tocPath)) {
  fail("Missing ShinyNoMore/ShinyNoMore.toc");
}

const tocContent = fs.readFileSync(tocPath, "utf8");
const tocEntries = tocContent
  .split(/\r?\n/)
  .map((line) => line.trim())
  .filter((line) => line.length > 0 && !line.startsWith("#"))
  .map((line) => line.replace(/\\/g, "/"));

const diskLuaRel = walkFiles(addonRoot, (name) => name.endsWith(".lua")).map((fullPath) =>
  path.relative(addonRoot, fullPath).split(path.sep).join("/")
);
const diskLuaSet = new Set(diskLuaRel);
const tocEntrySet = new Set(tocEntries);

for (const entry of tocEntries) {
  if (!diskLuaSet.has(entry)) {
    fail(`TOC entry missing or case mismatch on disk: ${entry}`);
  }
}
for (const rel of diskLuaRel) {
  if (!tocEntrySet.has(rel)) {
    fail(`Lua file missing or case mismatch in ShinyNoMore.toc: ${rel}`);
  }
}
console.log(`  OK: ${tocEntries.length} TOC entries match disk with exact casing.`);

// 3. TGA Media Asset Check
console.log("\n=== 3. TGA Media Asset Check ===");
const requiredTgas = [
  "obsidian_tile.tga",
  "bar_gloss.tga",
  "ghost_stripes.tga",
  "corner_filigree.tga",
  "crest_emblem.tga",
  "icon_frame.tga",
  "glow_radial.tga",
  "divider_ornate.tga",
  "shadow_edge.tga",
];

const mediaDir = path.join(addonRoot, "Media");
for (const name of requiredTgas) {
  const fullPath = path.join(mediaDir, name);
  if (!fs.existsSync(fullPath)) {
    fail(`Missing TGA media asset: ${name}`);
  }
  const buf = fs.readFileSync(fullPath);
  if (buf.length < 18) {
    fail(`Invalid TGA (too short): ${name}`);
  }
  const imageType = buf[2];
  const width = buf.readUInt16LE(12);
  const height = buf.readUInt16LE(14);
  const bpp = buf[16];
  if (imageType !== 2 || bpp !== 32 || !isPowerOfTwo(width) || !isPowerOfTwo(height)) {
    fail(`Invalid TGA header for ${name} (type=${imageType} bpp=${bpp} size=${width}x${height})`);
  }
}
console.log(`  OK: ${requiredTgas.length} valid 32-bit power-of-two TGA assets verified.`);
