/**
 * Silverhart parametric skirt: a loft of rings that start from the wearer's own cross-section hull
 * (so it never enters the body, including between the legs) and open out toward a designed hem.
 * Parameters: waist height, length, hem width, flare profile along the height, optional slits.
 * Nothing here throws on awkward bodies: missing slices reuse the row above, lengths are clamped.
 */
import { cm } from "./body";
import { clamp, hplane, isLegs, isTrunk, points, type GCtx } from "./kit";
import { hullRing, loftRings, merge, orientOutward } from "./ring";
import type { PolyMesh } from "../geometry";

type Vec3 = [number, number, number];

export interface SkirtSlit {
  /** 0 = front, 90 = the character's left (+X), 180 = back, -90 = right. */
  angleDeg: number;
  /** Height of the slit above the hem, cm. */
  heightCm: number;
  /** Opening width at the hem, cm. */
  widthCm: number;
}

export interface SkirtParams {
  top: number;
  lengthCm: number;
  /** Hem full-width as a multiple of the wearer's measured hip width. */
  hemWidthRatio: number;
  hemDepthRatio: number;
  flareStart: number;
  flareCurve: number;
  profile?: [number, number][];
  easeCm: number;
  looseness: number;
  topEaseCm: number;
  slits: SkirtSlit[];
}

export const SKIRT_DEFAULTS: SkirtParams = {
  top: 0.5, lengthCm: 45, hemWidthRatio: 1.12, hemDepthRatio: 0.9,
  flareStart: 0.0, flareCurve: 1.1, easeCm: 0.35, topEaseCm: 0.2,
  looseness: 0.2, slits: [],
};

const smooth = (x: number) => x * x * (3 - 2 * x);

function profileAt(p: SkirtParams, u: number): number {
  if (p.profile && p.profile.length) {
    const pts = [...p.profile].sort((a, b) => a[0] - b[0]);
    if (u <= pts[0][0]) return clamp(pts[0][1], 0, 1);
    for (let i = 0; i < pts.length - 1; i++) {
      if (u <= pts[i + 1][0]) {
        const t = (u - pts[i][0]) / Math.max(1e-6, pts[i + 1][0] - pts[i][0]);
        return clamp(pts[i][1] + (pts[i + 1][1] - pts[i][1]) * smooth(t), 0, 1);
      }
    }
    return clamp(pts[pts.length - 1][1], 0, 1);
  }
  // Use a progressive A-line ramp. Smoothstep delayed too much of the width change
  // until the lower skirt, producing a tight tube that suddenly bell-flared at the hem.
  const s = clamp((u - p.flareStart) / Math.max(1e-6, 1 - p.flareStart), 0, 1);
  return Math.pow(s, Math.max(0.1, p.flareCurve));
}

export function skirtTopRange(g: GCtx): { low: number; high: number } {
  const b = g.body;
  const hip = b.L.hipY;
  const torso = b.L.neckY - hip;
  return { low: hip + 0.135 * torso + cm(1.25), high: hip + 0.27 * torso + cm(2) };
}

export function buildParametricSkirt(g: GCtx, partial: Partial<SkirtParams>): {
  mesh: PolyMesh; waistband: PolyMesh; skinAt: Float32Array; info: Record<string, unknown>;
} {
  const P: SkirtParams = { ...SKIRT_DEFAULTS, ...partial };
  const b = g.body;
  const range = skirtTopRange(g);
  const yTop = range.low + (range.high - range.low) * clamp(P.top, 0, 1);
  const ankleY = (b.joint("foot.L____head")[1] + b.joint("foot.R____head")[1]) / 2;
  let lengthCm = clamp(P.lengthCm, 8, 120);
  let yBot = yTop - cm(lengthCm);
  const floor = ankleY - cm(8);
  let lengthClamped = false;
  if (yBot < floor) { yBot = floor; lengthCm = (yTop - yBot) / cm(1); lengthClamped = true; }

  const src = points(b, (v) => isTrunk(v) || isLegs(v));
  const N = 96, K = Math.max(8, Math.ceil(lengthCm / 2.2));
  const ys = Array.from({ length: K + 1 }, (_, i) => yTop + ((yBot - yTop) * i) / K);
  let prev: Vec3[] | null = null, ringFallbacks = 0;
  const hip = b.L.hipY;
  const hullBlend = (y: number) => smooth(clamp((hip - cm(2) - y) / cm(8), 0, 1));
  const bodyRing = (y: number): Vec3[] => {
    const base = { samples: N, offset: 0 };
    const hull = hullRing(src, hplane(b, y), { ...base, slab: cm(0.9) })
      ?? hullRing(src, hplane(b, y), { ...base, slab: cm(2.5) })
      ?? hullRing(src, hplane(b, y), { ...base, slab: cm(5) })
      ?? hullRing(src, hplane(b, y), { ...base, slab: cm(7.5), nearestFallback: true });
    if (!hull) {
      ringFallbacks++;
      if (prev) return prev.map((p) => [p[0], y, p[2]] as Vec3);
      return Array.from({ length: N }, (_, j) => {
        const a = -Math.PI + (2 * Math.PI * j) / N;
        return [Math.sin(a) * cm(17), y, b.L.torsoZ + Math.cos(a) * cm(12)] as Vec3;
      });
    }
    const w = hullBlend(y);
    let cx = 0, cz = 0;
    for (const p of hull) { cx += p[0] / hull.length; cz += p[2] / hull.length; }
    const far = new Array(N).fill(0), slab = cm(0.9);
    for (const q of src) {
      if (Math.abs(q[1] - y) > slab) continue;
      const dx = q[0] - cx, dz = q[2] - cz;
      const a = Math.atan2(dx, dz);
      const bin = Math.round(((a + Math.PI) / (2 * Math.PI)) * N) % N;
      far[bin] = Math.max(far[bin], Math.hypot(dx, dz));
    }
    const ease = cm(P.topEaseCm) + (cm(P.easeCm) - cm(P.topEaseCm)) * smooth(clamp((yTop - y) / cm(6), 0, 1));
    return hull.map((hp, j) => {
      const dx = hp[0] - cx, dz = hp[2] - cz, rh = Math.hypot(dx, dz) || 1e-6;
      const ang = Math.atan2(dx, dz), bin = Math.round(((ang + Math.PI) / (2 * Math.PI)) * N) % N;
      const nbMax = Math.max(far[(bin + N - 1) % N], far[bin], far[(bin + 1) % N]);
      const star = nbMax > 0 ? Math.min(nbMax, rh) : rh;
      const r = star * (1 - w) + rh * w + ease;
      return [cx + (dx / rh) * r, y, cz + (dz / rh) * r] as Vec3;
    });
  };

  const baseRings: Vec3[][] = [], centres: [number, number][] = [];
  for (let i = 0; i <= K; i++) {
    const base = bodyRing(ys[i]); prev = base;
    let cx = 0, cz = 0;
    for (const p of base) { cx += p[0] / base.length; cz += p[2] / base.length; }
    baseRings.push(base); centres.push([cx, cz]);
  }
  const NJ = baseRings[0].length;
  // Measure the wearer's own hip cross-section; a fixed centimetre hem is
  // disproportionately wide on smaller bodies and restrictive on broader ones.
  const hipRing = hullRing(src, hplane(b, hip), { samples: N, offset: 0, slab: cm(0.9) })
    ?? hullRing(src, hplane(b, hip), { samples: N, offset: 0, slab: cm(2.5) })
    ?? hullRing(src, hplane(b, hip), { samples: N, offset: 0, slab: cm(5) })
    ?? hullRing(src, hplane(b, hip), { samples: N, offset: 0, slab: cm(7.5), nearestFallback: true });
  const hipWidth = hipRing && hipRing.length ? Math.max(...hipRing.map((p) => p[0])) - Math.min(...hipRing.map((p) => p[0])) : cm(34);
  const hemWidth = Math.max(cm(8), hipWidth * clamp(P.hemWidthRatio, 0.8, 2.5));
  const dirs = baseRings.map((ring, i) => ring.map((p) => {
    const dx = p[0] - centres[i][0], dz = p[2] - centres[i][1], r = Math.hypot(dx, dz) || 1e-6;
    return [dx / r, dz / r, r] as [number, number, number];
  }));
  const rBody = dirs.map((row) => row.map((d) => d[2]));
  const rTaut = rBody.map((row) => row.slice());
  for (let i = 1; i <= K; i++) for (let j = 0; j < NJ; j++) rTaut[i][j] = Math.max(rBody[i][j], rTaut[i - 1][j]);
  for (let pass = 0; pass < 3; pass++) {
    for (let i = 1; i < K; i++) for (let j = 0; j < NJ; j++) rTaut[i][j] = Math.max(rBody[i][j], 0.25 * rTaut[i - 1][j] + 0.5 * rTaut[i][j] + 0.25 * rTaut[i + 1][j]);
    for (let i = 1; i <= K; i++) {
      const row = rTaut[i].slice();
      for (let j = 0; j < NJ; j++) rTaut[i][j] = Math.max(rBody[i][j], 0.25 * row[(j + NJ - 1) % NJ] + 0.5 * row[j] + 0.25 * row[(j + 1) % NJ]);
    }
  }
  const lam = clamp(P.looseness, 0, 1), rows: Vec3[][] = [];
  const Rx = hemWidth / 2, Rz = Rx * clamp(P.hemDepthRatio, 0.3, 1.5);
  for (let i = 0; i <= K; i++) {
    const [cx, cz] = centres[i], m = profileAt(P, i / K);
    rows.push(dirs[i].map((d, j) => {
      const [ex, ez] = d, rb = rBody[i][j] * (1 - lam) + rTaut[i][j] * lam;
      const re = 1 / Math.sqrt((ex / Rx) ** 2 + (ez / Rz) ** 2);
      const r = Math.max(d[2], rb, rb + (re - rb) * m);
      return [cx + ex * r, ys[i], cz + ez * r] as Vec3;
    }));
  }

  // Slit cuts are made by opening a narrow angular wedge from the hem to its specified height.
  const plans = P.slits.filter((s) => s.heightCm > 0 && s.widthCm > 0).map((s) => {
    const angle = s.angleDeg * Math.PI / 180;
    let col = 0, best = -Infinity;
    rows[K].forEach((p, j) => {
      const d = ((p[0] - centres[K][0]) * Math.sin(angle) + (p[2] - centres[K][1]) * Math.cos(angle)) / (Math.hypot(p[0] - centres[K][0], p[2] - centres[K][1]) || 1);
      if (d > best) { best = d; col = j; }
    });
    return { col, angle, topY: Math.min(yBot + cm(s.heightCm), yTop - cm(6)), width: cm(s.widthCm) };
  });
  const expanded = rows.map((row, i) => {
    const out: Vec3[] = [];
    row.forEach((p, j) => {
      const slit = plans.find((q) => q.col === j);
      if (!slit) { out.push(p); return; }
      const start = Math.max(0, Math.min(K, Math.floor((yTop - slit.topY) / Math.max(1e-6, yTop - yBot) * K)));
      const amount = i >= start ? slit.width * Math.pow(clamp((slit.topY - ys[i]) / Math.max(1e-6, slit.topY - yBot), 0, 1), 0.85) : 0;
      const tx = Math.cos(slit.angle), tz = -Math.sin(slit.angle);
      out.push([p[0] - tx * amount / 2, p[1], p[2] - tz * amount / 2]);
      out.push([p[0] + tx * amount / 2, p[1], p[2] + tz * amount / 2]);
    });
    return out;
  });
  let mesh = loftRings(expanded, { closedAround: true, tileU: 0.3, tileV: 0.3 });
  if (plans.length) {
    const cols = expanded[0].length, keep: number[] = [];
    for (let f = 0; f < mesh.faceSizes.length; f++) {
      const row = Math.floor(f / cols), col = f % cols;
      if (!plans.some((pl) => col === pl.col * 1 + plans.filter((q) => q.col < pl.col).length && row >= Math.floor((yTop - pl.topY) / Math.max(1e-6, yTop - yBot) * K))) keep.push(f);
    }
    const fv: number[] = [], fu: number[] = [], sizes: number[] = [];
    for (const f of keep) { sizes.push(mesh.faceSizes[f]); for (let q = 0; q < 4; q++) { fv.push(mesh.faceVerts[f * 4 + q]); fu.push(mesh.faceUVs[f * 4 + q]); } }
    mesh = { ...mesh, faceSizes: Uint8Array.from(sizes), faceVerts: Uint32Array.from(fv), faceUVs: Uint32Array.from(fu) };
  }
  mesh = orientOutward(mesh, [0, (yTop + yBot) / 2, b.L.torsoZ]);
  const outward = (row: Vec3[], c: [number, number], d: number) => row.map((p) => {
    const dx = p[0] - c[0], dz = p[2] - c[1], l = Math.hypot(dx, dz) || 1;
    return [p[0] + dx / l * d, p[1], p[2] + dz / l * d] as Vec3;
  });
  const bandRows = Math.min(K, Math.max(1, Math.round(cm(2.2) / Math.max(1e-6, ys[0] - ys[1]))));
  const band = loftRings([outward(rows[0], centres[0], cm(0.12)), outward(rows[bandRows], centres[bandRows], cm(0.12))], { closedAround: true, tileU: 0.3, tileV: 0.3 });
  const rim = loftRings([
    outward(rows[0], centres[0], cm(0)).map((p) => [p[0], p[1] + cm(0.15), p[2]] as Vec3),
    outward(rows[0], centres[0], cm(0.2)).map((p) => [p[0], p[1] + cm(0.15), p[2]] as Vec3),
  ], { closedAround: true, tileU: 0.3, tileV: 0.3 });
  const waistband = merge([orientOutward(band, [0, ys[0], b.L.torsoZ]), orientOutward(rim, [0, ys[0], b.L.torsoZ])]) as PolyMesh;
  // Weight lookup must follow the original wearer cross-section, not the flared cloth.
  // loftRings keeps the expanded rows in row-major order, including duplicated slit columns.
  const expandedSkinAt = baseRings.map((row) => {
    const out: Vec3[] = [];
    row.forEach((point, j) => {
      if (plans.some((plan) => plan.col === j)) out.push(point, point);
      else out.push(point);
    });
    return out;
  });
  const skinAt = new Float32Array(mesh.positions.length), pelvisWeightY = b.L.hipY - cm(2.5);
  let cursor = 0;
  for (let i = 0; i < expandedSkinAt.length; i++) {
    for (const point of expandedSkinAt[i]) {
      const garmentY = mesh.positions[cursor + 1];
      const down = clamp((yTop - garmentY) / (yTop - yBot), 0, 1);
      const legInfluence = clamp((down - 0.25) / 0.75, 0, 1);
      skinAt[cursor] = point[0];
      skinAt[cursor + 1] = Math.max(point[1], pelvisWeightY) * (1 - legInfluence) + point[1] * legInfluence;
      skinAt[cursor + 2] = point[2];
      cursor += 3;
    }
  }
  if (cursor !== mesh.positions.length) throw new Error("Skirt skinAt ring mapping does not match loft vertex order");
  return { mesh, waistband, skinAt, info: { yTopDm: yTop, yBotDm: yBot, lengthCm, lengthClamped, rows: K + 1, columns: expanded[0].length, ringFallbacks, hipWidthCm: hipWidth / cm(1), hemWidthCm: hemWidth / cm(1), hemWidthRatio: P.hemWidthRatio, slits: plans.length, skinAtReference: "body-cross-section-rings", topRangeDm: range } };
}
