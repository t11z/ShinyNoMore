"use strict";

const fs = require("fs");
const path = require("path");

const inputRawPath = process.argv[2];
const outputTgaPath = process.argv[3];
const previewRawPath = process.argv[4] || null;

if (!inputRawPath || !outputTgaPath) {
    console.error("Usage: node scripts/build_logo_tga.js <input-1024-bgra.raw> <output.tga> [preview-256-bgra.raw]");
    process.exit(1);
}

const SRC_W = 1024;
const SRC_H = 1024;
const SRC_PIXELS = SRC_W * SRC_H;
const EXPECTED_BYTES = SRC_PIXELS * 4;
const DST_W = 256;
const DST_H = 256;

const raw = fs.readFileSync(inputRawPath);
if (raw.length !== EXPECTED_BYTES) {
    console.error(`Expected ${EXPECTED_BYTES} bytes (${SRC_W}x${SRC_H} BGRA), got ${raw.length}`);
    process.exit(1);
}

function clamp01(v) {
    return v < 0 ? 0 : (v > 1 ? 1 : v);
}

function clamp255(v) {
    const n = Math.round(v);
    return n < 0 ? 0 : (n > 255 ? 255 : n);
}

// 1. Measure corner background RGB by averaging the four 8x8 corners.
let sumR = 0, sumG = 0, sumB = 0, cornerCount = 0;
const cornerPatches = [
    [0, 0],
    [SRC_W - 8, 0],
    [0, SRC_H - 8],
    [SRC_W - 8, SRC_H - 8],
];
for (const [ox, oy] of cornerPatches) {
    for (let y = oy; y < oy + 8; y++) {
        for (let x = ox; x < ox + 8; x++) {
            const idx = (y * SRC_W + x) * 4;
            sumB += raw[idx];
            sumG += raw[idx + 1];
            sumR += raw[idx + 2];
            cornerCount++;
        }
    }
}
const bgR = sumR / cornerCount;
const bgG = sumG / cornerCount;
const bgB = sumB / cornerCount;

function bgDist(p) {
    const idx = p * 4;
    const db = raw[idx] - bgB;
    const dg = raw[idx + 1] - bgG;
    const dr = raw[idx + 2] - bgR;
    return Math.hypot(dr, dg, db);
}

// 2. 8-connected exterior BFS flood-fill from outer border edges only.
const flooded = new Uint8Array(SRC_PIXELS);
const queue = new Int32Array(SRC_PIXELS);
let qHead = 0;
let qTail = 0;
const FLOOD_THRESHOLD = 26;

function trySeed(x, y) {
    const p = y * SRC_W + x;
    if (!flooded[p] && bgDist(p) < FLOOD_THRESHOLD) {
        flooded[p] = 1;
        queue[qTail++] = p;
    }
}

for (let x = 0; x < SRC_W; x++) {
    trySeed(x, 0);
    trySeed(x, SRC_H - 1);
}
for (let y = 1; y < SRC_H - 1; y++) {
    trySeed(0, y);
    trySeed(SRC_W - 1, y);
}

while (qHead < qTail) {
    const p = queue[qHead++];
    const x = p % SRC_W;
    const y = (p - x) / SRC_W;
    for (let dy = -1; dy <= 1; dy++) {
        const ny = y + dy;
        if (ny < 0 || ny >= SRC_H) continue;
        const row = ny * SRC_W;
        for (let dx = -1; dx <= 1; dx++) {
            if (dx === 0 && dy === 0) continue;
            const nx = x + dx;
            if (nx < 0 || nx >= SRC_W) continue;
            const np = row + nx;
            if (!flooded[np] && bgDist(np) < FLOOD_THRESHOLD) {
                flooded[np] = 1;
                queue[qTail++] = np;
            }
        }
    }
}

// 3. Build floating RGB + alpha arrays with 2px exterior feather & matte de-halo.
const outR = new Float32Array(SRC_PIXELS);
const outG = new Float32Array(SRC_PIXELS);
const outB = new Float32Array(SRC_PIXELS);
const outA = new Float32Array(SRC_PIXELS);

const ring1 = new Uint8Array(SRC_PIXELS);
for (let y = 0; y < SRC_H; y++) {
    const row = y * SRC_W;
    for (let x = 0; x < SRC_W; x++) {
        const p = row + x;
        const idx = p * 4;
        outB[p] = raw[idx];
        outG[p] = raw[idx + 1];
        outR[p] = raw[idx + 2];
        if (flooded[p]) {
            outA[p] = 0;
            continue;
        }
        outA[p] = 1;
        let touchesFlooded = false;
        for (let dy = -1; dy <= 1 && !touchesFlooded; dy++) {
            const ny = y + dy;
            if (ny < 0 || ny >= SRC_H) continue;
            for (let dx = -1; dx <= 1; dx++) {
                if (dx === 0 && dy === 0) continue;
                const nx = x + dx;
                if (nx < 0 || nx >= SRC_W) continue;
                if (flooded[ny * SRC_W + nx]) {
                    touchesFlooded = true;
                    break;
                }
            }
        }
        if (touchesFlooded) {
            ring1[p] = 1;
        }
    }
}

const ring2 = new Uint8Array(SRC_PIXELS);
for (let y = 0; y < SRC_H; y++) {
    const row = y * SRC_W;
    for (let x = 0; x < SRC_W; x++) {
        const p = row + x;
        if (flooded[p] || ring1[p]) continue;
        let touchesRing1 = false;
        for (let dy = -1; dy <= 1 && !touchesRing1; dy++) {
            const ny = y + dy;
            if (ny < 0 || ny >= SRC_H) continue;
            for (let dx = -1; dx <= 1; dx++) {
                if (dx === 0 && dy === 0) continue;
                const nx = x + dx;
                if (nx < 0 || nx >= SRC_W) continue;
                if (ring1[ny * SRC_W + nx]) {
                    touchesRing1 = true;
                    break;
                }
            }
        }
        if (touchesRing1) {
            ring2[p] = 1;
        }
    }
}

function applyFeather(p) {
    const dist = bgDist(p);
    if (dist >= 50) return;
    const alpha = clamp01((dist - 14) / 38);
    outA[p] = alpha;
    if (alpha > 0.05 && alpha < 0.99) {
        outR[p] = clamp255((outR[p] - bgR * (1 - alpha)) / alpha);
        outG[p] = clamp255((outG[p] - bgG * (1 - alpha)) / alpha);
        outB[p] = clamp255((outB[p] - bgB * (1 - alpha)) / alpha);
    }
}

for (let p = 0; p < SRC_PIXELS; p++) {
    if (ring1[p] || ring2[p]) {
        applyFeather(p);
    }
}

// 4. Find tight bounding box of visible artwork and square-crop with 4% breathing room.
let minX = SRC_W, maxX = -1, minY = SRC_H, maxY = -1;
for (let y = 0; y < SRC_H; y++) {
    const row = y * SRC_W;
    for (let x = 0; x < SRC_W; x++) {
        if (outA[row + x] > 0.1) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
        }
    }
}
if (maxX < minX || maxY < minY) {
    console.error("Failed to detect artwork bounding box.");
    process.exit(1);
}

const bboxW = maxX - minX + 1;
const bboxH = maxY - minY + 1;
const cx = (minX + maxX) / 2;
const cy = (minY + maxY) / 2;
const cropSide = Math.max(bboxW, bboxH) * 1.04;
const startX = cx - cropSide / 2;
const startY = cy - cropSide / 2;

function sampleBilinearPremul(fx, fy) {
    if (fx < 0 || fy < 0 || fx > SRC_W - 1 || fy > SRC_H - 1) {
        return [0, 0, 0, 0];
    }
    const x0 = Math.floor(fx);
    const y0 = Math.floor(fy);
    const x1 = Math.min(SRC_W - 1, x0 + 1);
    const y1 = Math.min(SRC_H - 1, y0 + 1);
    const tx = fx - x0;
    const ty = fy - y0;

    const p00 = y0 * SRC_W + x0;
    const p10 = y0 * SRC_W + x1;
    const p01 = y1 * SRC_W + x0;
    const p11 = y1 * SRC_W + x1;

    const w00 = (1 - tx) * (1 - ty);
    const w10 = tx * (1 - ty);
    const w01 = (1 - tx) * ty;
    const w11 = tx * ty;

    const a = outA[p00] * w00 + outA[p10] * w10 + outA[p01] * w01 + outA[p11] * w11;
    const pr = outR[p00] * outA[p00] * w00 + outR[p10] * outA[p10] * w10 + outR[p01] * outA[p01] * w01 + outR[p11] * outA[p11] * w11;
    const pg = outG[p00] * outA[p00] * w00 + outG[p10] * outA[p10] * w10 + outG[p01] * outA[p01] * w01 + outG[p11] * outA[p11] * w11;
    const pb = outB[p00] * outA[p00] * w00 + outB[p10] * outA[p10] * w10 + outB[p01] * outA[p01] * w01 + outB[p11] * outA[p11] * w11;
    return [pr, pg, pb, a];
}

// 5. 4x4 supersampled downsample in premultiplied-alpha space into 256x256 BGRA TGA.
const header = Buffer.alloc(18, 0);
header[2] = 2; // uncompressed true-color
header.writeUInt16LE(DST_W, 12);
header.writeUInt16LE(DST_H, 14);
header[16] = 32; // 32-bit BGRA
header[17] = 0x28; // top-left origin + 8-bit alpha

const pixels = Buffer.alloc(DST_W * DST_H * 4);
const preview = previewRawPath ? Buffer.alloc(DST_W * DST_H * 4) : null;
const SAMPLES = 4;

for (let y = 0; y < DST_H; y++) {
    for (let x = 0; x < DST_W; x++) {
        let sumPR = 0, sumPG = 0, sumPB = 0, sumA = 0;
        for (let sy = 0; sy < SAMPLES; sy++) {
            const fy = startY + ((y + (sy + 0.5) / SAMPLES) / DST_H) * cropSide - 0.5;
            for (let sx = 0; sx < SAMPLES; sx++) {
                const fx = startX + ((x + (sx + 0.5) / SAMPLES) / DST_W) * cropSide - 0.5;
                const [pr, pg, pb, a] = sampleBilinearPremul(fx, fy);
                sumPR += pr;
                sumPG += pg;
                sumPB += pb;
                sumA += a;
            }
        }
        const inv = 1 / (SAMPLES * SAMPLES);
        const a = clamp01(sumA * inv);
        let r = 0, g = 0, b = 0;
        if (a > 0.001) {
            r = clamp255((sumPR * inv) / a);
            g = clamp255((sumPG * inv) / a);
            b = clamp255((sumPB * inv) / a);
        }
        const idx = (y * DST_W + x) * 4;
        pixels[idx] = b;
        pixels[idx + 1] = g;
        pixels[idx + 2] = r;
        pixels[idx + 3] = clamp255(a * 255);

        if (preview) {
            const isLight = (((x >> 4) + (y >> 4)) & 1) === 0;
            const c = isLight ? 112 : 52;
            preview[idx] = clamp255(b * a + c * (1 - a));
            preview[idx + 1] = clamp255(g * a + c * (1 - a));
            preview[idx + 2] = clamp255(r * a + c * (1 - a));
            preview[idx + 3] = 255;
        }
    }
}

fs.mkdirSync(path.dirname(outputTgaPath), { recursive: true });
fs.writeFileSync(outputTgaPath, Buffer.concat([header, pixels]));

if (previewRawPath && preview) {
    fs.mkdirSync(path.dirname(previewRawPath), { recursive: true });
    fs.writeFileSync(previewRawPath, preview);
}

console.log(
    `Built ${outputTgaPath} (${DST_W}x${DST_H}, ${header.length + pixels.length} bytes) | ` +
    `bg=(${bgR.toFixed(1)},${bgG.toFixed(1)},${bgB.toFixed(1)}) | ` +
    `flooded=${qTail} px | bbox=(${minX},${minY})-(${maxX},${maxY}) (${bboxW}x${bboxH}) | cropSide=${cropSide.toFixed(1)}`
);
