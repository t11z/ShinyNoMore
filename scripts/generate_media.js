"use strict";

const fs = require("fs");
const path = require("path");

const OUT_DIR = path.join(__dirname, "..", "ShinyNoMore", "Media");
fs.mkdirSync(OUT_DIR, { recursive: true });

function clamp01(v) {
    return v < 0 ? 0 : (v > 1 ? 1 : v);
}

function clamp255(v) {
    const n = Math.round(v);
    return n < 0 ? 0 : (n > 255 ? 255 : n);
}

function smoothstep(edge0, edge1, x) {
    const t = clamp01((x - edge0) / (edge1 - edge0));
    return t * t * (3 - 2 * t);
}

function lerp(a, b, t) {
    return a + (b - a) * t;
}

function writeTGA(filename, width, height, painter) {
    const header = Buffer.alloc(18, 0);
    header[2] = 2; // uncompressed true-color
    header.writeUInt16LE(width, 12);
    header.writeUInt16LE(height, 14);
    header[16] = 32; // 32-bit BGRA
    header[17] = 0x28; // top-left origin + 8-bit alpha

    const pixels = Buffer.alloc(width * height * 4);
    for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
            const [r, g, b, a] = painter(x, y, width, height);
            const idx = (y * width + x) * 4;
            pixels[idx] = clamp255(b);
            pixels[idx + 1] = clamp255(g);
            pixels[idx + 2] = clamp255(r);
            pixels[idx + 3] = clamp255(a);
        }
    }

    const fullPath = path.join(OUT_DIR, filename);
    fs.writeFileSync(fullPath, Buffer.concat([header, pixels]));
    console.log(`Generated ${filename} (${width}x${height}, ${header.length + pixels.length} bytes)`);
}

// Seamless periodic hash noise for brushed obsidian slate
function periodicHash(ix, iy, period) {
    const x = ((ix % period) + period) % period;
    const y = ((iy % period) + period) % period;
    let h = Math.imul(x, 374761393) + Math.imul(y, 668265263);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}

// 1. Brushed obsidian stone grain tile (128x128, seamless)
writeTGA("obsidian_tile.tga", 128, 128, (x, y, w, h) => {
    const fine = periodicHash(x, y, 128);
    const coarseX = Math.floor(x / 4);
    const coarseY = Math.floor(y / 2);
    const coarse = periodicHash(coarseX, coarseY, 32);
    // Subtle horizontal brushed sheen + diagonal slate vein
    const wave = Math.sin((y / h) * Math.PI * 8) * 0.5 + 0.5;
    const vein = Math.pow(Math.sin(((x + y * 0.5) / w) * Math.PI * 4) * 0.5 + 0.5, 6);
    const lum = 195 + (fine - 0.5) * 26 + (coarse - 0.5) * 18 + (wave - 0.5) * 14 + vein * 18;
    const coolR = lum * 0.96;
    const coolG = lum * 0.99;
    const coolB = lum * 1.05;
    return [coolR, coolG, coolB, 255];
});

// 2. Glossy metallic RPG bar fill (256x32, white-tinted for clean SetVertexColor)
writeTGA("bar_gloss.tga", 256, 32, (x, y, w, h) => {
    const v = y / (h - 1);
    const u = x / (w - 1);
    // Top specular glass band, crisp midtone, deep bottom shadow bevel
    let lum;
    if (v < 0.12) {
        lum = lerp(255, 240, v / 0.12);
    } else if (v < 0.45) {
        lum = lerp(240, 200, (v - 0.12) / 0.33);
    } else if (v < 0.52) {
        lum = lerp(200, 168, (v - 0.45) / 0.07); // subtle RPG crease
    } else if (v < 0.88) {
        lum = lerp(168, 128, (v - 0.52) / 0.36);
    } else {
        lum = lerp(128, 92, (v - 0.88) / 0.12);
    }
    // Very subtle diagonal brushed metal highlight
    const sheen = Math.sin((u * 6 + v * 0.8) * Math.PI * 2) * 5;
    const val = lum + sheen;
    return [val, val, val, 255];
});

// 3. Seamless diagonal spectral stripes for Ghost-Bar overlay (64x64)
writeTGA("ghost_stripes.tga", 64, 64, (x, y) => {
    const period = 16;
    const d = (x + y) % period;
    // Soft anti-aliased stripe centered at d = 4, width ~6px
    const dist = Math.min(Math.abs(d - 4), period - Math.abs(d - 4));
    const stripe = 1 - smoothstep(1.8, 3.6, dist);
    const alpha = lerp(18, 155, stripe);
    return [245, 232, 255, alpha];
});

// 4. Ornate golden Warcraft corner filigree bracket (64x64, top-left orientation)
writeTGA("corner_filigree.tga", 64, 64, (x, y) => {
    // Primary L-bracket frame along top & left edges
    const dTop = Math.abs(y - 3.5);
    const dLeft = Math.abs(x - 3.5);
    const armLen = 58;
    const taperTop = clamp01(1 - (x - 4) / armLen);
    const taperLeft = clamp01(1 - (y - 4) / armLen);

    let alpha = 0;
    let bright = 210;

    // Main outer beveled bars
    const topBar = (1 - smoothstep(1.2, 3.2, dTop)) * smoothstep(0.0, 0.25, taperTop) * (x >= 1 ? 1 : 0);
    const leftBar = (1 - smoothstep(1.2, 3.2, dLeft)) * smoothstep(0.0, 0.25, taperLeft) * (y >= 1 ? 1 : 0);
    alpha = Math.max(alpha, topBar, leftBar);

    // Inner thinner parallel trim line
    const dTop2 = Math.abs(y - 9.5);
    const dLeft2 = Math.abs(x - 9.5);
    const topTrim = (1 - smoothstep(0.4, 1.4, dTop2)) * smoothstep(0.15, 0.55, 1 - x / 38) * (x >= 8 ? 1 : 0);
    const leftTrim = (1 - smoothstep(0.4, 1.4, dLeft2)) * smoothstep(0.15, 0.55, 1 - y / 38) * (y >= 8 ? 1 : 0);
    alpha = Math.max(alpha, topTrim * 0.85, leftTrim * 0.85);

    // Ornate corner diamond/shield medallion centered at (8, 8)
    const cx = x - 7.5;
    const cy = y - 7.5;
    const diamond = Math.abs(cx) + Math.abs(cy);
    const med = 1 - smoothstep(6.2, 8.0, diamond);
    const medInner = 1 - smoothstep(2.4, 3.8, Math.hypot(cx, cy));
    if (med > 0) {
        alpha = Math.max(alpha, med);
        bright = lerp(bright, 255, medInner);
    }

    // Diagonal curved flourish curl inside the corner
    const fx = x - 14;
    const fy = y - 14;
    const r = Math.hypot(fx, fy);
    const ang = Math.atan2(fy, fx);
    if (ang > -Math.PI * 0.15 && ang < Math.PI * 0.65) {
        const flourish = 1 - smoothstep(0.5, 1.7, Math.abs(r - 8.5));
        alpha = Math.max(alpha, flourish * 0.72);
    }

    // Highlight ridge along outer bevel
    const ridge = (y < 4 || x < 4) ? 255 : 210;
    const bevel = lerp(175, ridge, clamp01(1 - Math.min(x, y) / 14));
    const lum = Math.max(bevel, bright * 0.92);

    // Slightly warm neutral gold-white so SetVertexColor handles both gold & crimson cleanly
    return [lum, lum * 0.97, lum * 0.91, alpha * 255];
});

// 5. Custom ShinyNoMore Focus Crest emblem (preserve custom artwork TGA when present)
const customLogoSrc = path.join(__dirname, "..", "assets", "logo-icon.jpg");
const crestTgaPath = path.join(OUT_DIR, "crest_emblem.tga");
if (fs.existsSync(customLogoSrc) && fs.existsSync(crestTgaPath)) {
    console.log("Preserved custom artwork crest_emblem.tga (use scripts/build_logo_tga.ps1 to rebuild)");
} else {
writeTGA("crest_emblem.tga", 128, 128, (x, y, w, h) => {
    const cx = x - (w - 1) / 2;
    const cy = y - (h - 1) / 2;
    const r = Math.hypot(cx, cy);
    const ang = Math.atan2(cy, cx);

    let cr = 0, cg = 0, cb = 0, ca = 0;

    function blendOver(r2, g2, b2, a2) {
        const a = clamp01(a2);
        if (a <= 0) return;
        const outA = a + ca * (1 - a);
        if (outA > 0) {
            cr = (r2 * a + cr * ca * (1 - a)) / outA;
            cg = (g2 * a + cg * ca * (1 - a)) / outA;
            cb = (b2 * a + cb * ca * (1 - a)) / outA;
            ca = outA;
        }
    }

    // Outer soft drop halo
    const halo = (1 - smoothstep(50, 62, r)) * 0.55;
    blendOver(8, 10, 14, halo);

    // Forged gold outer ring (r = 45..55)
    const ringOuter = 1 - smoothstep(54, 56, r);
    const ringInner = smoothstep(43, 45, r);
    const ringMask = ringOuter * ringInner;
    if (ringMask > 0) {
        const bevel = Math.sin(((r - 44) / 11) * Math.PI);
        const topLight = 0.72 + 0.35 * clamp01(-cy / 55);
        const rivets = Math.pow(Math.cos(ang * 4) * 0.5 + 0.5, 16) * 0.3;
        const gr = clamp255((175 + 80 * bevel + rivets * 60) * topLight);
        const gg = clamp255((130 + 68 * bevel + rivets * 55) * topLight);
        const gb = clamp255((42 + 40 * bevel + rivets * 35) * topLight);
        blendOver(gr, gg, gb, ringMask);
    }

    // 8-point compass spikes outside ring (cardinal longer)
    const spikeWave4 = Math.pow(Math.abs(Math.cos(ang * 2)), 20);
    const spikeWaveDiag = Math.pow(Math.abs(Math.cos(ang * 2 + Math.PI / 4)), 28);
    const cardinalTip = 1 - smoothstep(53, 62, r - spikeWave4 * 9);
    const diagTip = 1 - smoothstep(52, 57, r - spikeWaveDiag * 6);
    const spikes = Math.max(cardinalTip * smoothstep(49, 53, r) * (spikeWave4 > 0.25 ? 1 : 0),
        diagTip * smoothstep(49, 53, r) * (spikeWaveDiag > 0.35 ? 1 : 0));
    blendOver(235, 192, 88, spikes);

    // Inner obsidian disc (r < 44)
    const disc = 1 - smoothstep(43, 44.5, r);
    if (disc > 0) {
        const radShade = 1 - clamp01(r / 48) * 0.45;
        blendOver(20 * radShade, 24 * radShade, 34 * radShade, disc);
    }

    // Subtle arcane inner circle etched at r = 36
    const etched = (1 - smoothstep(0.6, 1.8, Math.abs(r - 36))) * 0.55;
    blendOver(120, 170, 230, etched);

    // Stylized golden hourglass inside disc (symbolizing reclaimed /played time!)
    const absX = Math.abs(cx);
    const absY = Math.abs(cy);
    if (absY <= 25 && absX <= 22) {
        // Hourglass outer triangle waist width
        const waistW = lerp(1.8, 17.5, smoothstep(0, 21, absY));
        const edgeDist = Math.abs(absX - waistW);
        const frameMask = (1 - smoothstep(1.2, 2.7, edgeDist)) * (absY < 22 ? 1 : 0);
        const capMask = (1 - smoothstep(1.6, 3.0, Math.abs(absY - 22))) * (1 - smoothstep(18, 20.5, absX));
        const glassFill = (1 - smoothstep(waistW - 2.0, waistW - 0.5, absX)) * (absY < 20.5 ? 1 : 0);

        // Spectral violet-blue sand in bottom half + small top reserve
        if (glassFill > 0) {
            if (cy > 2 && cy < 20) {
                const sand = smoothstep(4, 9, cy);
                blendOver(135, 108, 255, glassFill * (0.42 + 0.52 * sand));
            } else if (cy < -2 && cy > -15) {
                const topSand = smoothstep(-14, -6, cy);
                blendOver(232, 194, 94, glassFill * (0.35 + 0.5 * topSand));
            } else {
                blendOver(220, 200, 255, glassFill * 0.25);
            }
        }
        blendOver(238, 196, 92, Math.max(frameMask, capMask));
    }

    // Center diamond jewel flare
    const core = Math.exp(-(r * r) / 18);
    blendOver(255, 236, 170, core * 0.9);
    const gemD = Math.abs(cx) + Math.abs(cy);
    blendOver(160, 228, 255, (1 - smoothstep(2.5, 4.2, gemD)) * 0.85);

    return [cr, cg, cb, ca * 255];
});
}

// 6. Beveled metallic RPG icon frame (64x64, transparent center window)
writeTGA("icon_frame.tga", 64, 64, (x, y, w, h) => {
    const dx = Math.min(x, w - 1 - x);
    const dy = Math.min(y, h - 1 - y);
    const edge = Math.min(dx, dy);

    if (edge > 7.5) {
        return [0, 0, 0, 0];
    }

    // Outer dark rim (0..1.5), beveled bright metal band (1.5..5.2), inner dark shadow (5.2..7.5)
    let lum = 0;
    let alpha = 255;
    if (edge < 1.2) {
        lum = 40;
    } else if (edge < 5.0) {
        const t = (edge - 1.2) / 3.8;
        const topBias = (y < x && y < h - x) ? 1.18 : 0.92;
        lum = lerp(248, 158, Math.abs(t - 0.35) * 1.6) * topBias;
    } else if (edge < 6.2) {
        lum = 52;
    } else {
        lum = 0;
        alpha = lerp(165, 0, (edge - 6.2) / 1.3);
    }

    // Tiny corner studs
    const cx = Math.min(x, w - 1 - x) - 3.2;
    const cy = Math.min(y, h - 1 - y) - 3.2;
    const stud = 1 - smoothstep(1.2, 2.2, Math.hypot(cx, cy));
    lum = lerp(lum, 255, stud * 0.6);

    return [lum, lum * 0.96, lum * 0.88, alpha];
});

// 7. Smooth radial Gaussian aura glow (128x128, white-with-alpha for ADD blending)
writeTGA("glow_radial.tga", 128, 128, (x, y, w, h) => {
    const dx = (x - (w - 1) / 2) / ((w - 1) / 2);
    const dy = (y - (h - 1) / 2) / ((h - 1) / 2);
    const r2 = dx * dx + dy * dy;
    const alpha = Math.pow(clamp01(1 - Math.sqrt(r2)), 2.2) * Math.exp(-r2 * 1.4);
    return [255, 255, 255, alpha * 255];
});

// 8. Ornate tapered horizontal divider with center diamond jewel (256x16)
writeTGA("divider_ornate.tga", 256, 16, (x, y, w, h) => {
    const nx = Math.abs((x - (w - 1) / 2) / ((w - 1) / 2)); // 0 center .. 1 edge
    const cy = y - (h - 1) / 2;
    const absY = Math.abs(cy);
    const absX = Math.abs(x - (w - 1) / 2);

    // Tapered metallic line
    const lineFade = 1 - smoothstep(0.05, 0.98, nx);
    const lineThick = lerp(1.6, 0.6, nx);
    const line = (1 - smoothstep(lineThick - 0.5, lineThick + 0.8, absY)) * lineFade;

    // Soft center glow behind diamond
    const centerGlow = Math.exp(-((absX * absX) / 480 + (cy * cy) / 14)) * 0.55;

    // Center diamond ornament
    const diam = absX * 0.72 + absY * 1.1;
    const gem = 1 - smoothstep(4.2, 5.8, diam);
    const gemCore = 1 - smoothstep(1.5, 2.8, diam);

    // Side pips at +/- 22px
    const pipDist = Math.hypot(absX - 18, cy);
    const pip = 1 - smoothstep(1.6, 2.8, pipDist);

    const alpha = clamp01(Math.max(line, centerGlow, gem, pip));
    const lum = lerp(200, 255, clamp01(Math.max(gemCore, pip * 0.7, centerGlow * 0.5)));
    return [lum, lum * 0.97, lum * 0.90, alpha * 255];
});

// 9. Soft outer drop shadow edge strip (32x32, alpha fades top->bottom from 0.62 to 0)
writeTGA("shadow_edge.tga", 32, 32, (x, y, w, h) => {
    const t = y / (h - 1);
    const alpha = Math.pow(1 - t, 1.8) * 0.64;
    return [0, 0, 0, alpha * 255];
});
