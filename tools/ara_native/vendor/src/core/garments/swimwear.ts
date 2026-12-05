/**
 * Swimwear: a string bikini. Triangle cups on a halter string tied behind the neck and a band
 * round the back; a string bottom (front triangle, cheeky back) on side strings tied at the hips.
 * Cups and panels are fitted shells; strings are cords laid over the body surface.
 */
import type { PolyMesh } from '../geometry';
import type { Vec3 } from '../math';
import type { Material } from '../mesh';
import { cm, REGION, type Body, type VInfo } from './body';
import { clamp, hplane, isTrunk, mat, points, type GarmentDef, type GarmentStyle, type GCtx, type GPart } from './kit';
import { Caster, gridMesh, gridOutline, liftGrid, OUTWARD, RadialCaster } from './project';
import { cord, ellipsoid, frameOf, hullRing, merge, v3 } from './ring';
import { makePattern } from './textures';

/** Starting vertex offset of a polygon in a flattened face-vertex array. */
function faceOffsets(sizes: Uint8Array): Uint32Array {
  const offsets = new Uint32Array(sizes.length);
  for (let i = 1; i < sizes.length; i++) offsets[i] = offsets[i - 1] + sizes[i - 1];
  return offsets;
}

/** Shiny swim fabric (metallic for foil). */
function swimMat(g: GCtx, name: string, st: GarmentStyle): Material {
  const tex = g.texture(`${st.pattern}_${st.color}_${st.color2}`, () => makePattern(st.pattern, st.color, st.color2));
  const foil = st.pattern === 'foil';
  const roughness = foil ? 0.32 : st.pattern === 'satin' ? 0.48 : 0.82;
  return mat(name, tex, { roughness, metalness: foil ? 0.7 : 0 });
}

const dbg = (name: string, color: string): Material => ({ ...mat(name, null, { color, roughness: 0.9, metalness: 0 }), doubleSided: true });

const stringMat = (st: GarmentStyle): Material => mat('Bikini strings', null, { color: st.color, roughness: st.pattern === 'foil' ? 0.38 : 0.78, metalness: st.pattern === 'foil' ? 0.6 : 0 });

/** Sample a fitted surface grid in normalized row/column coordinates. */
function sampleGarmentGrid(grid: Vec3[][], row: number, col: number): Vec3 {
  const r = clamp(row, 0, grid.length - 1), c = clamp(col, 0, grid[0].length - 1);
  const r0 = Math.floor(r), c0 = Math.floor(c);
  const r1 = Math.min(grid.length - 1, r0 + 1), c1 = Math.min(grid[0].length - 1, c0 + 1);
  const a = v3.lerp(grid[r0][c0], grid[r0][c1], c - c0);
  const b = v3.lerp(grid[r1][c0], grid[r1][c1], c - c0);
  return v3.lerp(a, b, r - r0);
}

/**
 * Floral open lace: repeated scalloped medallions, six looped petals and a small centre eyelet.
 * Every element is a separate cord swept over the fitted surface; there is no backing fabric.
 */
function openLaceGrid(grid: Vec3[][]): PolyMesh {
  const rows = grid.length, cols = grid[0]?.length ?? 0;
  const strands: PolyMesh[] = [];
  // Micro-scale embroidery: much finer than fishnet, with near-invisible micro-thread and tightly repeated floral eyelets.
  const pitch = 2.2;
  // 0.12 mm thread radius: fine enough that individual cords do not dominate the floral pattern,
  // not as raised cords or fishnet at ordinary viewing distance.
  const radius = cm(0.012);
  const loop = (cr: number, cc: number, rr: number, rc: number, phase = 0) => {
    const path: Vec3[] = [];
    for (let n = 0; n <= 24; n++) {
      const t = n / 24 * Math.PI * 2;
      path.push(sampleGarmentGrid(grid, cr + Math.sin(t + phase) * rr, cc + Math.cos(t + phase) * rc));
    }
    strands.push(cord(path, radius, true, 4));
  };
  for (let cr = 1.8; cr < rows - 1; cr += pitch) {
    for (let cc = 1.8; cc < cols - 1; cc += pitch) {
      // A very small scalloped flower outline, not a diamond net.
      const border: Vec3[] = [];
      for (let n = 0; n <= 48; n++) {
        const t = n / 48 * Math.PI * 2;
        const scallop = 1.18 + 0.12 * Math.cos(6 * t);
        border.push(sampleGarmentGrid(grid, cr + Math.sin(t) * scallop, cc + Math.cos(t) * scallop));
      }
      strands.push(cord(border, radius * 1.08, true, 4));
      // Six fine open petals and a pin-sized centre eyelet.
      for (let petal = 0; petal < 6; petal++) {
        const t = petal / 6 * Math.PI * 2;
        loop(cr + Math.sin(t) * 0.52, cc + Math.cos(t) * 0.52, 0.43, 0.29, t);
      }
      loop(cr, cc, 0.16, 0.16);
    }
  }
  // Delicate connecting stems; the open spaces remain dominant.
  for (let cr = 1.8; cr < rows - 1; cr += pitch) {
    for (let cc = 1.8; cc < cols - 1; cc += pitch) {
      if (cc + pitch < cols - 1) {
        const stem = [sampleGarmentGrid(grid, cr, cc + 1.3), sampleGarmentGrid(grid, cr, cc + pitch - 1.3)];
        strands.push(cord(stem, radius * 0.7, false, 4));
      }
      if (cr + pitch < rows - 1) {
        const stem = [sampleGarmentGrid(grid, cr + 1.3, cc), sampleGarmentGrid(grid, cr + pitch - 1.3, cc)];
        strands.push(cord(stem, radius * 0.7, false, 4));
      }
    }
  }
  return merge(strands)!;
}

/** Fishnet remains a coarse, open diamond net with no filler material. */
function openworkGrid(grid: Vec3[][], mode: 'lace' | 'fishnet'): PolyMesh {
  if (mode === 'lace') return openLaceGrid(grid);
  const rows = grid.length, cols = grid[0]?.length ?? 0;
  const strands: PolyMesh[] = [];
  const step = 5;
  const radius = cm(0.24);
  for (let k = -rows; k < cols; k += step) {
    const down: Vec3[] = [], up: Vec3[] = [];
    for (let i = 0; i < rows; i++) {
      const j = i + k;
      if (j >= 0 && j < cols) down.push(grid[i][j]);
      const mirror = cols - 1 - j;
      if (mirror >= 0 && mirror < cols) up.push(grid[i][mirror]);
    }
    if (down.length > 1) strands.push(cord(down, radius, false, 5));
    if (up.length > 1) strands.push(cord(up, radius, false, 5));
  }
  return merge(strands)!;
}

function openworkMaterial(st: GarmentStyle, mode: 'lace' | 'fishnet'): Material {
  return mat(mode === 'lace' ? 'Fine embroidered lace threads' : 'Coarse open fishnet', null, {
    color: mode === 'lace' ? st.color2 : st.color,
    roughness: mode === 'lace' ? 0.72 : 0.78,
    metalness: 0,
    ...(mode === 'lace' ? { opacity: 0.42, alpha: 'blend' as const } : {}),
  });
}

/** A nearly transparent sheer ground, visible mainly through its subtle light-catching tint. */
function sheerLaceMaterial(st: GarmentStyle): Material {
  return mat('Sheer lace voile', null, {
    color: st.color2,
    roughness: 0.9,
    metalness: 0,
    opacity: 0.1,
    alpha: 'blend',
    doubleSided: true,
  });
}

/** Trunk and neck vertices with their normals: the skin strings are laid on. */
interface Skin {
  p: Vec3[];
  n: Vec3[];
}

function skinOf(b: Body, test: (v: VInfo) => boolean): Skin {
  const p: Vec3[] = [], n: Vec3[] = [];
  for (let v = 0; v < b.info.length; v++) {
    if (b.regions[v] === 255 || !test(b.info[v])) continue;
    p.push(b.p(v));
    n.push([b.normals[v * 3], b.normals[v * 3 + 1], b.normals[v * 3 + 2]]);
  }
  return { p, n };
}

const upperSkin = (b: Body) => skinOf(b, (v) => isTrunk(v) || v.region === REGION.neck || (v.region === REGION.upperarm && v.t < 0.1));

/**
 * Lay a string on the skin like a cord under tension: smooth it, then set every point `offset`
 * off the skin along the nearest vertex's normal; repeat. Each point only snaps to skin facing the
 * same way as where it started (front or back), so a string can't slip over a shoulder to the
 * other side. Ends stay where they are.
 */
function layOn(skin: Skin, line: Vec3[], offset: number, passes = 6): Vec3[] {
  // Which side each point starts on, from the skin under it.
  const nearest = (p: Vec3, side: number) => {
    let best = -1, bd = Infinity;
    for (let i = 0; i < skin.p.length; i++) {
      if (side && Math.sign(skin.n[i][2]) !== side && Math.abs(skin.n[i][2]) > 0.15) continue;
      const q = skin.p[i];
      const d = (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2;
      if (d < bd) [bd, best] = [d, i];
    }
    return best;
  };
  const sides = line.map((p) => {
    const i = nearest(p, 0);
    return i < 0 || Math.abs(skin.n[i][2]) < 0.15 ? 0 : Math.sign(skin.n[i][2]);
  });
  const snap = (p: Vec3, side: number): Vec3 => {
    const i = nearest(p, side);
    if (i < 0) return p;
    const n = v3.norm(skin.n[i]);
    return v3.madd(p, n, offset - v3.dot(v3.sub(p, skin.p[i]), n));
  };
  let l = line.map((p) => [...p] as Vec3);
  for (let it = 0; it < passes; it++)
    l = l.map((p, i) => (i === 0 || i === l.length - 1 ? p : snap(v3.scale(v3.add(v3.add(l[i - 1], l[i + 1]), v3.scale(p, 2)), 0.25), sides[i])));
  return l;
}

/** Smooth polyline through key points (Catmull-Rom), `n` points per span. */
function spline(keys: Vec3[], n = 10): Vec3[] {
  const out: Vec3[] = [];
  for (let i = 0; i < keys.length - 1; i++) {
    const p0 = keys[Math.max(0, i - 1)], p1 = keys[i], p2 = keys[i + 1], p3 = keys[Math.min(keys.length - 1, i + 2)];
    for (let k = 0; k < n; k++) {
      const t = k / n, t2 = t * t, t3 = t2 * t;
      out.push([0, 1, 2].map((d) => 0.5 * (2 * p1[d] + (-p0[d] + p2[d]) * t + (2 * p0[d] - 5 * p1[d] + 4 * p2[d] - p3[d]) * t2 + (-p0[d] + 3 * p1[d] - 3 * p2[d] + p3[d]) * t3)) as Vec3);
    }
  }
  out.push(keys[keys.length - 1]);
  return out;
}

/**
 * Skin lookup for strings over the chest, shoulders and neck: weights come from points pulled in
 * toward the midline, so the strings follow the chest and neck rather than the arms (otherwise a
 * lowered arm drags them down the back).
 */
function trunkLookup(b: Body, m: PolyMesh): Float32Array {
  const P = m.positions, out = new Float32Array(P.length);
  const lim = 0.5 * b.L.shoulderX;
  for (let i = 0; i < P.length; i += 3) {
    out[i] = clamp(P[i], -lim, lim);
    out[i + 1] = P[i + 1];
    out[i + 2] = P[i + 2];
  }
  return out;
}

/** A small bow: two loops and two hanging ends, at p facing out. */
function bow(p: Vec3, out: Vec3, r: number): PolyMesh {
  const f = frameOf(p, out, [0, 1, 0]);
  const loop = (s: number) => {
    const pts: Vec3[] = [];
    for (let i = 0; i <= 16; i++) {
      const a = (i / 16) * Math.PI * 2;
      pts.push(v3.add(p, v3.add(v3.scale(f.x, s * (r * 1.1 + Math.cos(a) * r * 1.1)), v3.add(v3.scale(f.y, Math.sin(a) * r * 0.55), v3.scale(f.z, cm(0.15))))));
    }
    return cord(pts, cm(0.11), true, 5);
  };
  const end = (s: number) => cord(spline([p, v3.add(p, v3.add(v3.scale(f.x, s * r * 0.6), v3.add(v3.scale(f.y, -r * 2.6), v3.scale(f.z, cm(0.2))))), v3.add(p, v3.add(v3.scale(f.x, s * r * 0.9), v3.scale(f.y, -r * 4.5)))], 6), cm(0.1), false, 5);
  return merge([loop(1), loop(-1), end(1), end(-1), ellipsoid(frameOf(v3.madd(p, out, cm(0.15)), out, [0, 1, 0]), [cm(0.35), cm(0.3), cm(0.2)], [0.5, 0.5], 8, 4)])!;
}

// --- Top ----------------------------------------------------------------------------------

interface Cup {
  side: number;
  /** Front-view body-derived chest anchor (x as a distance from the midline). */
  anchor: [number, number];
  /** Front-view triangle (x, y): inner base, outer base, apex. */
  inner: [number, number];
  outer: [number, number];
  apex: [number, number];
}

function cups(b: Body): Cup[] {
  return [1, -1].map((s) => {
    const n = b.joint(`chest${s > 0 ? '.L' : '.R'}____tail`);
    const nx = Math.abs(n[0]), ny = n[1];
    return {
      side: s,
      anchor: [nx, ny],
      inner: [Math.max(cm(1.2), nx - cm(10)), ny - cm(7.5)],
      outer: [nx + cm(7.5), ny - cm(6.5)],
      apex: [nx - cm(1.5), ny + cm(11)],
    };
  });
}

/**
 * Upper-body faces for casting the cups onto: the trunk plus the neck and shoulder regions (the
 * base mesh's weight-based regions label parts of the upper chest as neck or upper arm).
 */
const chestFaces = (g: GCtx) => {
  const b = g.body, offsets = faceOffsets(b.faceSizes);
  return (f: number) => {
  const start = offsets[f], size = b.faceSizes[f];
  let accepted = 0;
  for (let k = 0; k < size; k++) {
    const v = b.info[g.faceVerts[start + k]];
    if (isTrunk(v) || v.region === REGION.neck || (v.region === REGION.upperarm && v.t < 0.25)) accepted++;
  }
  // Accepted Ara bodies can classify the outer upper chest as shoulder/upper-arm
  // vertices. Include those boundary faces so shallow/small chests still have a
  // continuous projection surface for the fitted cup panels.
  return accepted >= Math.ceil(size / 3);
  };
};

/**
 * Size a cup's triangle to its breast. Rays are cast from the front along the chest anchor's height:
 * outward until the surface faces sideways (the chest's outer side), inward to the cleavage.
 */
function fitCup(cast: Caster, c: Cup): void {
  let [nx, ny] = c.anchor;
  const s = c.side;
  let nip = cast.hit(s * nx, ny);
  // Very small or shallow chests can put the authored chest landmark just
  // outside the accepted front-surface triangles. Search a small body-derived
  // neighbourhood for the nearest front-facing sample rather than dropping
  // the entire cup and leaving only its strings.
  if (!nip) {
    let bestDistance = Infinity;
    let bestX = nx, bestY = ny;
    let bestHit: ReturnType<Caster["hit"]> = null;
    for (let dx = -cm(10); dx <= cm(10); dx += cm(0.5)) {
      for (let dy = -cm(10); dy <= cm(10); dy += cm(0.5)) {
        const candidateX = Math.max(cm(0.5), nx + dx);
        const candidateY = ny + dy;
        const hit = cast.hit(s * candidateX, candidateY);
        if (!hit || hit.n[2] < 0.15) continue;
        const distance = dx * dx + dy * dy;
        if (distance < bestDistance) {
          bestDistance = distance;
          bestX = candidateX;
          bestY = candidateY;
          bestHit = hit;
        }
      }
    }
    if (!bestHit) return;
    nx = bestX;
    ny = bestY;
    c.anchor = [nx, ny];
    nip = bestHit;
  }
  // Silverhart: centre the triangle on the nipple. Ara stopped the outer corner where the chest surface
  // turns sideways, so on a full chest the nipple ended up at the outer edge with the long side
  // running toward the cleavage. Here the half-width is symmetric about the nipple: as wide as fits
  // between the cleavage and the side of the chest (to the silhouette, not the front-facing limit),
  // limited to 6-11 cm. The base and apex heights keep Ara's proportions.
  let silhouette = nx;
  for (let x = nx; x < nx + cm(25); x += cm(0.4)) {
    const h = cast.hit(s * x, ny);
    if (!h) break;
    silhouette = x;
  }
  // The outer corner may pass the chest's front silhouette: the cup then wraps onto the flank, which is
  // what puts the nipple in the middle of the cup's surface (not just of its front view).
  const half = clamp(nx - cm(1.2), cm(6), cm(9));
  const baseY = ny - half * 0.7;
  const kIn = Number(process.env.CUP_IN ?? 0.5), kOut = Number(process.env.CUP_OUT ?? 1.5);
  c.inner = [nx - half * kIn, baseY];
  c.outer = [nx + half * kOut, baseY];
  c.apex = [nx, ny + half * 1.25];
}

/**
 * Size a men's triangle panel to the pectoral area, not to a chest mound.
 * The chest landmark is only a vertical/lateral anchor; width and height come from
 * a restrained flat-panel proportion. Surface projection then follows the actual
 * accepted torso, including muscle shape, without inventing a chest volume.
 */
function fitMaleCup(c: Cup): void {
  const [nx, ny] = c.anchor;
  const halfWidth = cm(6.5);
  const baseY = ny - cm(4.5);
  c.inner = [Math.max(cm(1.2), nx - halfWidth), baseY];
  c.outer = [nx + halfWidth, baseY];
  c.apex = [nx - cm(0.4), ny + cm(7.5)];
}

/**
 * A cup laid onto the chest: rows from the base (along the underchest) up to a narrow top at the
 * apex. Each point of the front-view triangle is projected radially from a point inside the chest
 * behind the chest anchor, so the cup wraps round the chest's side without notches.
 */
/** Where a cup's rays start: inside the chest, behind and a little inward of the chest anchor. */
const cupOrigin = (c: Cup, centreZ: number): Vec3 => [c.side * c.anchor[0] * 0.7, c.anchor[1] - cm(1), centreZ];

/** Inside a cup's front-view triangle by at least `margin`. */
function inTriangle(c: Cup, x: number, y: number, margin: number): boolean {
  const tri = [c.inner, c.outer, c.apex];
  // Signed distances to each edge, positive inside (the triangle winds either way).
  let sign = 0;
  for (let k = 0; k < 3; k++) {
    const [ax, ay] = tri[k], [bx, by] = tri[(k + 1) % 3];
    const len = Math.hypot(bx - ax, by - ay) || 1;
    const d = ((bx - ax) * (y - ay) - (by - ay) * (x - ax)) / len;
    if (!sign) sign = Math.sign(((bx - ax) * (tri[(k + 2) % 3][1] - ay) - (by - ay) * (tri[(k + 2) % 3][0] - ax))) || 1;
    if (d * sign < margin) return false;
  }
  return true;
}

function cupGrid(cast: RadialCaster, c: Cup, centreZ: number, anchorZ: number, under: Set<number>, piercingCast: RadialCaster | null, diagnostics: { piercingSamples: number; maxClearanceCm: number }, frontProjection: Caster | null = null, rows = 24, cols = 22, trace?: { radialMisses: number; frontFallbacks: number; nearestFallbacks?: number; maxNearestFallbackCm?: number; frontMisses: number; firstMiss: { side: number; row: number; col: number; x: number; y: number } | null; trimmedRows?: number; minRetainedColumns?: number; rowStats?: { side: number; row: number; hits: number; first: number; last: number; gaps: number }[] }): Vec3[][] | null {
  const o = cupOrigin(c, centreZ);
  const projected: ({ p: Vec3; face: number } | null)[][] = [];
  let minRetainedColumns = cols;
  let trimmedRows = 0;
  for (let i = 0; i < rows; i++) {
    // Stop just short of the apex: a narrow top where the halter string attaches.
    const v = (i / (rows - 1)) * 0.95;
    const row: ({ p: Vec3; face: number } | null)[] = [];
    for (let j = 0; j < cols; j++) {
      const u = j / (cols - 1);
      const bx = c.inner[0] + (c.outer[0] - c.inner[0]) * u, by = c.inner[1] + (c.outer[1] - c.inner[1]) * u;
      // Slightly convex sides (a cup, not a flat triangle).
      const bulge = cm(0.8) * Math.sin(Math.PI * v) * (u - 0.5) * 2;
      const x = c.side * (bx + (c.apex[0] - bx) * v + bulge), y = by + (c.apex[1] - by) * v;
      const direction = v3.norm([x - o[0], y - o[1], anchorZ - o[2]]);
      const radialHit = cast.hit(o, direction);
      const frontHit = radialHit ? null : frontProjection?.hit(x, y) ?? null;
      if (!radialHit && trace) trace.radialMisses++;
      if (frontHit && trace) trace.frontFallbacks++;
      // Diagnostic mode removes the projection distance gate: if neither ray reaches
      // the accepted chest surface, use its nearest triangle at any distance. The caster
      // still contains only anatomically eligible chest/neck/shoulder faces.
      const nearestHit = !radialHit && !frontHit ? cast.nearest([x, y, anchorZ]) : null;
      if (nearestHit && trace) {
        trace.nearestFallbacks = (trace.nearestFallbacks ?? 0) + 1;
        trace.maxNearestFallbackCm = Math.max(trace.maxNearestFallbackCm ?? 0, nearestHit.distance * 10);
      }
      const h = radialHit ?? frontHit ?? nearestHit;
      if (!h) {
        if (trace) {
          trace.frontMisses++;
          trace.firstMiss ??= { side: c.side, row: i, col: j, x, y };
        }
        row.push(null);
        continue;
      }
      row.push({ p: h.p, face: h.face });
    }
    projected.push(row);
  }

  // The cup's upper edge may reach beyond the wearer's actual chest surface.
  // Trim only a terminal upper interval with no usable projection; never bridge an
  // interior hole or discard a missing base row. This lets the cup finish at the
  // real upper-chest boundary, with the halter attaching to its last fitted row.
  const rowInfo = projected.map((row) => {
    const first = row.findIndex((hit) => hit !== null);
    let last = row.length - 1;
    while (last >= 0 && row[last] === null) last--;
    const hits = row.reduce((n, hit) => n + (hit ? 1 : 0), 0);
    let gaps = 0, seenHit = false, seenGapAfterHit = false;
    for (const hit of row) {
      if (hit) { if (seenGapAfterHit) gaps++; seenHit = true; }
      else if (seenHit) seenGapAfterHit = true;
    }
    return { first, last, hits, gaps, usable: first >= 0 && last - first + 1 >= Math.ceil(cols * 0.55) && gaps === 0 };
  });
  trace?.rowStats?.push(...rowInfo.map((info, row) => ({
    side: c.side, row, hits: info.hits, first: info.first, last: info.last, gaps: info.gaps,
  })));
  let usableRows = rows;
  const firstInvalid = rowInfo.findIndex((info) => !info.usable);
  if (firstInvalid >= 0) {
    const laterUsable = rowInfo.slice(firstInvalid + 1).some((info) => info.usable);
    if (firstInvalid < Math.ceil(rows * 0.5) || laterUsable || firstInvalid < 8) {
      if (trace) {
        trace.trimmedRows = 0;
        trace.minRetainedColumns = Math.min(...rowInfo.map((info) => info.hits));
      }
      return null;
    }
    usableRows = firstInvalid;
  }
  if (usableRows < Math.ceil(rows * 0.5)) return null;

  // Keep only the continuous, actually projected surface interval on each retained row.
  // Interior holes are rejected rather than stretched across.
  const grid: Vec3[][] = [];
  trimmedRows = rows - usableRows;
  for (let i = 0; i < usableRows; i++) {
    const row = projected[i];
    const { first, last } = rowInfo[i];
    if (rowInfo[i].gaps) {
      throw new Error(`Bikini cup has an interior projection gap: side=${c.side}, row=${i}, retained=${first}-${last}`);
    }
    if (first > 0 || last < cols - 1) trimmedRows++;
    minRetainedColumns = Math.min(minRetainedColumns, last - first + 1);
    const fittedRow: Vec3[] = [];
    for (let j = 0; j < cols; j++) {
      const sample = first + (last - first) * j / (cols - 1);
      const lo = Math.floor(sample), hi = Math.min(last, lo + 1), t = sample - lo;
      const a = row[lo]!, b = row[hi]!;
      const surfacePoint = v3.lerp(a.p, b.p, t);
      // Preserve the existing piercing clearance pass after the surface interval is resampled.
      const piercing = piercingCast?.nearest(surfacePoint) ?? null;
      let fittedPoint = surfacePoint;
      if (piercing && piercing.distance < cm(1.2)) {
        const cleared = v3.madd(piercing.p, piercing.n, cm(0.65));
        const displacement = Math.max(0, cleared[2] - surfacePoint[2]);
        if (displacement > 0) {
          fittedPoint = cleared;
          diagnostics.piercingSamples++;
          diagnostics.maxClearanceCm = Math.max(diagnostics.maxClearanceCm, displacement * 10);
        }
      }
      // Faces well inside the cup may hide their skin.
      if (i >= 2 && i < usableRows - 2 && j >= 2 && j < cols - 2) under.add(t < 0.5 ? a.face : b.face);
      fittedRow.push(fittedPoint);
    }
    grid.push(fittedRow);
  }
  if (trace) {
    trace.trimmedRows = trimmedRows;
    trace.minRetainedColumns = minRetainedColumns;
  }
  return grid;
}

/** Body faces whose four corners all pass `inside` (skin hidden only where the cloth surely covers it). */
function fullyCovered(g: GCtx, inside: (v: VInfo, p: Vec3) => boolean): Uint8Array {
  const b = g.body, fv = g.faceVerts, sizes = b.faceSizes, out = new Uint8Array(sizes.length);
  for (let f = 0, c = 0; f < out.length; c += sizes[f++]) {
    let ok = true;
    for (let k = 0; k < sizes[f] && ok; k++) {
      const v = fv[c + k];
      ok = b.regions[v] !== 255 && inside(b.info[v], b.p(v));
    }
    out[f] = ok ? 1 : 0;
  }
  return out;
}

function bikiniTop(g: GCtx, st: GarmentStyle): GPart[] {
  const b = g.body;
  const m = swimMat(g, 'Bikini top', st);
  const cs = cups(b);
  const cast = new Caster(b, g.faceVerts, chestFaces(g), 'front', b.faceSizes);
  // Fit each cup to the chest under it: march out from the chest anchor to where the chest's side turns
  // away (the outer edge) and in to the cleavage, then size the triangle around those.
  for (const c of cs) {
    if (g.bodyVariant === 'male') fitMaleCup(c);
    else fitCup(cast, c);
  }
  const radial = new RadialCaster(b, g.faceVerts, chestFaces(g), b.faceSizes);
  const piercingRadial = g.piercingFaces?.size
    ? new RadialCaster(b, g.faceVerts, (f) => g.piercingFaces!.has(f), b.faceSizes)
    : null;
  const piercingDiagnostics = { piercingSamples: 0, maxClearanceCm: 0 };
  const under = new Set<number>();
  const centreZ = b.L.torsoZ - cm(2);
  const anchorHits = cs.map((c) => cast.hit(c.side * c.anchor[0], c.anchor[1]));
  const anchorZ = anchorHits.map((hit) => hit?.p[2]);
  const projectionTrace = { radialMisses: 0, frontFallbacks: 0, nearestFallbacks: 0, maxNearestFallbackCm: 0, frontMisses: 0, firstMiss: null as { side: number; row: number; col: number; x: number; y: number } | null, rowStats: [] as { side: number; row: number; hits: number; first: number; last: number; gaps: number }[] };
  const grids = cs.map((c, k) => (anchorZ[k] !== undefined ? cupGrid(radial, c, centreZ, anchorZ[k]!, under, piercingRadial, piercingDiagnostics, cast, 24, 22, projectionTrace) : null));
  if (g.diagnostics) g.diagnostics.cupProjectionTrace = {
    coordinateSystem: "Ara XYZ, decimetres",
    anchors: cs.map((c, k) => ({
      side: c.side, x: c.side * c.anchor[0], y: c.anchor[1], z: anchorZ[k] ?? null,
      hit: !!anchorHits[k],
    })),
    cups: cs.map((c) => ({
      side: c.side,
      anchor: [c.side * c.anchor[0], c.anchor[1]],
      inner: [c.side * c.inner[0], c.inner[1]],
      outer: [c.side * c.outer[0], c.outer[1]],
      apex: [c.side * c.apex[0], c.apex[1]],
      radialOrigin: cupOrigin(c, centreZ),
    })),
    gridResolution: { rows: 24, columns: 22 },
    grids: grids.map((grid, k) => ({ side: cs[k].side, built: !!grid })),
    ...projectionTrace,
  };
  if (grids.some((grid) => !grid)) {
    throw new Error(`Bikini cup projection failed: ${JSON.stringify(g.diagnostics?.cupProjectionTrace ?? projectionTrace)}`);
  }
  if (g.diagnostics) g.diagnostics.piercingClearance = {
    adjustedCupVertices: piercingDiagnostics.piercingSamples,
    maxOutwardAdjustmentCm: piercingDiagnostics.maxClearanceCm,
    searchRadiusCm: 1.2,
    targetClearanceCm: 0.65,
  };
  // Skin is hidden only where the cup surely covers it: faces under its interior whose corners all
  // project (radially, as the cup was cast) to 1.2 cm or more inside its triangle.
  const insideCup = (p: Vec3) =>
    cs.some((c, k) => {
      if (anchorZ[k] === undefined || Math.sign(p[0]) !== c.side) return false;
      const o = cupOrigin(c, centreZ);
      const t = (anchorZ[k]! - o[2]) / (p[2] - o[2] || 1e-9);
      if (t <= 0) return false;
      const x = Math.abs(o[0] + (p[0] - o[0]) * t), y = o[1] + (p[1] - o[1]) * t;
      return inTriangle(c, x, y, cm(1.2));
    });
  const hides = new Uint8Array(b.faceSizes.length);
  const offsets = faceOffsets(b.faceSizes);
  for (const f of under) {
    const start = offsets[f];
    let ok = true;
    for (let k = 0; k < b.faceSizes[f] && ok; k++) ok = insideCup(b.p(g.faceVerts[start + k]));
    if (ok) hides[f] = 1;
  }
  const parts: GPart[] = [];
  const lifted = grids.map((gr) => (gr ? liftGrid(gr, cm(0.35), OUTWARD.front, 3) : null));
  const cupMeshes = lifted.filter((x): x is Vec3[][] => !!x);
  if (cupMeshes.length) {
    if (st.openwork) {
      if (st.openwork === 'lace') {
        // A barely-there voile underlay gives the lace a sheer, skin-visible appearance.
        parts.push({ mesh: merge(cupMeshes.map((gr) => gridMesh(gr, 0.08)))!, material: sheerLaceMaterial(st) });
      }
      parts.push({ mesh: merge(cupMeshes.map((gr) => openworkGrid(gr, st.openwork!)))!, material: openworkMaterial(st, st.openwork) });
      const edgeRadius = st.openwork === 'lace' ? cm(0.015) : cm(0.12);
      const edgeMaterial = st.openwork === 'lace' ? openworkMaterial(st, 'lace') : stringMat(st);
      parts.push({ mesh: merge(cupMeshes.map((gr) => cord(gridOutline(gr).map((p) => v3.madd(p, OUTWARD.front, cm(0.08))), edgeRadius, true, 5)))!, material: edgeMaterial });
    } else {
      if (st.debugColors) {
        // One mesh per cup (left of the character first), distinct colours.
        grids.forEach((gr, k) => {
          const lg = lifted[k]; if (!lg) return;
          parts.push({ mesh: gridMesh(lg, 0.12), material: dbg(k === 0 ? 'DBG left cup' : 'DBG right cup', k === 0 ? '#00c8d4' : '#ff7ad9'), hides: k === 0 ? hides : undefined });
        });
        parts.push({ mesh: merge(cupMeshes.map((gr) => cord(gridOutline(gr).map((p) => v3.madd(p, OUTWARD.front, cm(0.06))), cm(0.1), true, 5)))!, material: dbg('DBG cup piping', '#ffffff') });
      } else {
      parts.push({ mesh: merge(cupMeshes.map((gr) => gridMesh(gr, 0.12)))!, material: { ...m, doubleSided: true }, hides });
      // Piping along the cups' edges, on the fabric.
      parts.push({ mesh: merge(cupMeshes.map((gr) => cord(gridOutline(gr).map((p) => v3.madd(p, OUTWARD.front, cm(0.06))), cm(0.1), true, 5)))!, material: stringMat(st) });
      }
    }
  }
  const skin = upperSkin(b);
  const strings: PolyMesh[] = [];
  // Back band: from one cup's outer corner, round the back at the same height, to the other's.
  const corners = grids.map((gr) => (gr ? gr[0][gr[0].length - 1] : null));
  if (corners[0] && corners[1]) {
    const bandY = (corners[0][1] + corners[1][1]) / 2;
    const back = hullRing(points(b, isTrunk), hplane(b, bandY), { slab: cm(1.2), samples: 64, offset: cm(0.3), arc: [Math.PI - 1.6, Math.PI + 1.6] });
    if (back) {
      // Ring runs from the character's left side round the back to the right: join it to the matching corners.
      const [l, r] = back[0][0] > 0 ? [corners[0], corners[1]] : [corners[1], corners[0]];
      strings.push(cord(layOn(skin, spline([l, ...back.filter((_, i) => i % 4 === 0), r], 4), cm(0.3)), cm(0.14), false, 6));
    }
  }
  // Centre: a short string between the cups' inner corners, lying on the sternum.
  const far = b.L.torsoZ + 9;
  const ic = lifted.map((gr) => (gr ? gr[0][0] : null));
  if (ic[0] && ic[1]) {
    const mid = dropOnto(b, skin, [[0, (ic[0][1] + ic[1][1]) / 2 + cm(0.3), far]])[0];
    strings.push(cord(layOn(skin, spline([ic[0], mid, ic[1]], 6), cm(0.3), 2), cm(0.12), false, 5));
  }
  // Halter: from each apex up over the trapezius to a bow at the back of the neck.
  const neck = b.joint('neck01____head');
  const tie: Vec3 = [0, neck[1] + cm(1.5), neck[2] - cm(5.5)];
  for (const [ci, c] of cs.entries()) {
    const s = c.side;
    // Start at the cup's actual tip (the middle of its top row) so the string meets it.
    const gr = lifted[ci];
    const tip: Vec3 | null = gr ? gr[gr.length - 1][Math.floor(gr[0].length / 2)] : null;
    const keys: Vec3[] = [
      tip ?? [s * c.apex[0], c.apex[1], far],
      [s * (c.apex[0] - cm(1.5)), c.apex[1] + cm(6), far],
      [s * cm(5.5), neck[1] - cm(1), neck[2]],
      [s * cm(4.5), neck[1] + cm(1.5), neck[2] - cm(4)],
      [s * cm(1.2), tie[1], tie[2]],
    ];
    // The front stretch is laid onto the chest; the rest is pushed out over the neck and shoulders.
    const laid = layOn(skin, spline(dropOnto(b, skin, keys), 12), cm(0.3), 10);
    strings.push(cord(laid, cm(0.13), false, 6));
  }
  const halter = merge([...strings, bow(layOn(skin, [tie, tie, tie], cm(0.3), 1)[1], [0, 0.3, -1], cm(1.6))])!;
  parts.push({ mesh: halter, material: st.debugColors ? dbg('DBG neck, back and centre strings', '#ff2a2a') : stringMat(st), skinAt: trunkLookup(b, halter) });
  return parts;
}

/**
 * Bring points that start far in front of the body back onto its front surface (along -Z).
 */
function dropOnto(b: Body, skin: Skin, line: Vec3[]): Vec3[] {
  return line.map((p) => {
    if (p[2] < b.L.torsoZ + 5) return p;
    let z = -Infinity;
    for (const q of skin.p) if (Math.abs(q[0] - p[0]) < cm(1.2) && Math.abs(q[1] - p[1]) < cm(1.2)) z = Math.max(z, q[2]);
    return [p[0], p[1], z > -Infinity ? z + cm(0.45) : b.L.torsoZ];
  });
}

// --- Bottom -------------------------------------------------------------------------------

function bikiniBottom(g: GCtx, st: GarmentStyle): GPart[] {
  const b = g.body;
  const m = { ...swimMat(g, 'Bikini bottom', st), doubleSided: true };
  const hip = b.L.hipY;
  // The lowest point of the trunk between the legs.
  let crotch = Infinity;
  for (let v = 0; v < b.info.length; v++) if (isTrunk(b.info[v]) && Math.abs(b.coords[v * 3]) < cm(1.5)) crotch = Math.min(crotch, b.coords[v * 3 + 1]);
  // Male anatomy extends below the narrow female-cut gusset. Bring the panel down to the
  // accepted body's actual lower crotch contour and widen its base so the garment follows
  // the anatomy instead of terminating above it. This is fitting geometry only; the body is untouched.
  const maleBody = g.bodyVariant === 'male';
  const yLow = crotch + cm(maleBody ? 2 : 3);
  // Coverage sliders (all 0..1). rise: low-rise to high-rise waist. frontCoverage / backCoverage: how much of the
  // front / seat is covered, from a small triangle / thong strip to full. legCut: how high the leg openings run
  // (0 = string-high, 1 = low and modest). Boy-leg (hems down the thighs) needs leg sleeves and is not built yet.
  const slider = (v: number | undefined, d: number) => clamp(Number.isFinite(v as number) ? (v as number) : d, 0, 1);
  const rise = slider(st.rise, 0.6), cFront = slider(st.frontCoverage, 0.8), cBack = slider(st.backCoverage, 0.5), cLeg = slider(st.legCut, 0.2);
  const yFront = hip + cm(1.5 + 10 * rise), yBack = yFront + cm(2);
  const ySide = yBack + cm(st.bottomCut === 'brief' ? 1 : 3.5);
  // Half-widths up each panel (v: 0 at the gusset, 1 at the top): a front triangle and a cheeky back.
  const hwFront = (v: number) => cm(maleBody ? 3.8 : 1.8) + cm(maleBody ? 8.7 : 9.5) * v ** 0.85;
  const hwBack = (v: number) => cm(maleBody ? 3.5 : 2) + cm(maleBody ? 9.5 : 11) * v ** 0.7;
  // Both panels meet at the same side-seam height. The centre front/back waistlines
  // retain their different rises, while their outer corners share the side seam.
  const topFront = (u: number) => yFront + (ySide - yFront) * u * u;
  const topBack = (u: number) => yBack + (ySide - yBack) * u * u;
  const offsets = faceOffsets(b.faceSizes);
  const keep = (f: number) => {
    const start = offsets[f], size = b.faceSizes[f];
    let accepted = 0;
    for (let k = 0; k < size; k++) {
      const v = b.info[g.faceVerts[start + k]];
      if (isTrunk(v) || (v.region === REGION.upperleg && v.t < 0.5)) accepted++;
    }
    return accepted >= Math.ceil(size / 2);
  };
  // ---- Silverhart brief pattern -------------------------------------------------------------
  // Two panels around the trunk, each in (angle, height) space and bounded below by its own leg
  // opening, plus a narrow crotch gusset. (Ara cast the back panel over everything not in the front
  // panel, which wrapped the thighs like shorts.) The front and back share a vertical side seam at the
  // hip, built from identical samples so the seam closes exactly. Nothing here throws: ray misses are
  // filled from neighbouring samples.
  const ROWS = 20;
  const SIDE = Math.PI / 2;
  // The gusset joins each panel where that panel's bottom edge is, so its width follows the sliders: a cord at
  // low values, a funnel opening out to meet wide panels at high values.
  const thetaF = 0.10 + 0.14 * cFront, thetaB = 0.035 + 0.22 * cBack;
  const sideSeam = cm(0.6 + 15 * cLeg);                    // 0 = a string-width ribbon at the sides
  const legSide = Math.max(ySide - sideSeam, yLow + cm(3)); // where the leg openings meet the side seams
  const yLowBack = yLow + cm(5 - 6 * cBack);               // the back's lowest edge: thong strip high in the cleft ... full cover below the crotch line
  const pFront = 0.12 + 1.68 * cFront, pBack = 0.12 + 1.9 * cBack;   // leg-opening curve exponents: small exponent = narrow panel
  const nS = 8, nC = 5;
  const makePhi = (tg: number): number[] => {
    const a: number[] = [];
    for (let i = 0; i < nS; i++) a.push(-SIDE + ((SIDE - tg) * i) / nS);
    for (let i = 0; i < nC; i++) a.push(-tg + (2 * tg * i) / (nC - 1));
    for (let i = 0; i < nS; i++) a.push(tg + ((SIDE - tg) * (i + 1)) / nS);
    return a;
  };
  const phiF = makePhi(thetaF), phiB = makePhi(thetaB);
  const COLS = phiF.length;
  const idxC = Array.from({ length: nC }, (_, i) => nS + i);
  const legEdge = (a: number, low: number, p: number, tg: number) => {
    const s = clamp((Math.abs(a) - tg) / (SIDE - tg), 0, 1);
    return low + (legSide - low) * Math.pow(s, p);
  };
  const waist = (a: number, centre: number) => centre + (ySide - centre) * (a / SIDE) ** 2;
  const radial = new RadialCaster(b, g.faceVerts, keep, b.faceSizes);
  const origin0 = b.L.torsoZ - cm(5);
  const panelGrid = (dir: 'front' | 'back'): Vec3[][] => {
    const low = dir === 'front' ? yLow : yLowBack;
    const phi = dir === 'front' ? phiF : phiB, tg = dir === 'front' ? thetaF : thetaB;
    const grid: (Vec3 | null)[][] = Array.from({ length: ROWS }, () => new Array(COLS).fill(null));
    for (let j = 0; j < COLS; j++) {
      const a = phi[j], theta = dir === 'front' ? a : Math.PI - a;
      const e = legEdge(a, low, dir === 'front' ? pFront : pBack, tg);
      const top = Math.max(waist(a, dir === 'front' ? yFront : yBack), e + cm(1.5));
      for (let i = 0; i < ROWS; i++) {
        const y = e + (top - e) * (i / (ROWS - 1));
        const h = radial.hit([0, y, origin0], [Math.sin(theta), 0, Math.cos(theta)]);
        if (h) grid[i][j] = h.p;
      }
    }
    // Fill any ray misses from their neighbours; as a last resort use a circle round the trunk.
    for (let pass = 0; pass < 12; pass++) {
      let missing = 0;
      for (let i = 0; i < ROWS; i++) for (let j = 0; j < COLS; j++) {
        if (grid[i][j]) continue;
        const nb = [[i - 1, j], [i + 1, j], [i, j - 1], [i, j + 1]].map(([r, c]) => (r >= 0 && r < ROWS && c >= 0 && c < COLS ? grid[r][c] : null)).filter((x): x is Vec3 => !!x);
        if (nb.length) grid[i][j] = [nb.reduce((t, q) => t + q[0], 0) / nb.length, nb.reduce((t, q) => t + q[1], 0) / nb.length, nb.reduce((t, q) => t + q[2], 0) / nb.length];
        else missing++;
      }
      if (!missing) break;
    }
    for (let i = 0; i < ROWS; i++) for (let j = 0; j < COLS; j++) if (!grid[i][j]) {
      const a = phi[j], theta = dir === 'front' ? a : Math.PI - a;
      grid[i][j] = [Math.sin(theta) * cm(12), legEdge(a, low, dir === 'front' ? pFront : pBack, tg) + i * cm(1), origin0 + Math.cos(theta) * cm(12)];
    }
    return grid as Vec3[][];
  };
  // Fabric tension: cloth spans narrow concave notches instead of dipping into them.
  // A grey-scale closing of each panel's radial depth map: dilate then erode over a 1–3.5 cm window.
  // Seam columns stay fixed so front/back still close; the closing only moves cloth outward.
  const tension = clamp(Number.isFinite(st.fabricTension as number) ? (st.fabricTension as number) : 0.6, 0, 1);
  const drapeHalf = cm(0.8 + 2.7 * tension);
  const drape = (grid: Vec3[][]): Vec3[][] => {
    const R = grid.length, C = grid[0].length;
    const depth = grid.map((row) => row.map((p) => Math.hypot(p[0], p[2] - origin0)));
    const unit = grid.map((row) => row.map((p) => { const l = Math.hypot(p[0], p[2] - origin0) || 1e-6; return [p[0] / l, (p[2] - origin0) / l] as [number, number]; }));
    const arc = grid.map((row) => { const a = [0]; for (let j = 1; j < C; j++) a.push(a[j - 1] + Math.hypot(row[j][0] - row[j - 1][0], row[j][2] - row[j - 1][2])); return a; });
    const rowsFor = (j: number) => Math.max(1, Math.min(6, Math.round(drapeHalf / Math.max(1e-6, Math.abs(grid[R - 1][j][1] - grid[0][j][1]) / (R - 1)))));
    const window = (i: number, j: number): [number, number][] => {
      const out: [number, number][] = [];
      const a = rowsFor(j);
      for (let l = Math.max(0, i - a); l <= Math.min(R - 1, i + a); l++) for (let k = 0; k < C; k++) if (Math.abs(arc[i][k] - arc[i][j]) <= drapeHalf) out.push([l, k]);
      return out;
    };
    const win = Array.from({ length: R }, (_, i) => Array.from({ length: C }, (_, j) => window(i, j)));
    const dil = depth.map((row, i) => row.map((_, j) => Math.max(...win[i][j].map(([l, k]) => depth[l][k]))));
    const clo = dil.map((row, i) => row.map((_, j) => Math.min(...win[i][j].map(([l, k]) => dil[l][k]))));
    const smoothstepLocal = (x: number) => x * x * (3 - 2 * x);
    return grid.map((row, i) => row.map((p, j) => {
      const edge = Math.min(j, C - 1 - j);
      const w = smoothstepLocal(clamp(edge / 3, 0, 1));
      const r = depth[i][j] + (Math.max(depth[i][j], clo[i][j]) - depth[i][j]) * w;
      return [unit[i][j][0] * r, p[1], origin0 + unit[i][j][1] * r] as Vec3;
    }));
  };
  const front = drape(panelGrid('front')), back = drape(panelGrid('back'));
  const parts: GPart[] = [];
  {
    const radialOutward = (p: Vec3): Vec3 => v3.norm([p[0], 0, p[2] - origin0]);
    const lf = liftGrid(front, cm(0.3), (r, c) => radialOutward(front[r][c]), 0);
    const lb = liftGrid(back, cm(0.3), (r, c) => radialOutward(back[r][c]), 0);
    // ---- Gusset ------------------------------------------------------------------------------
    // One continuous piece with the panels: its first and last rows ARE the panels' centre bottom
    // edges (same vertices), so the three read as a single sewn garment. Between them it spans the
    // crotch like taut cloth: for each column the body's underside profile is sampled front to back and
    // the cloth follows its lower convex hull, minus a clearance. That clears the anatomy (never inside
    // it) without clinging to every contour; any gap in the body is bridged by the hull as well.
    const under = new Caster(b, g.faceVerts, keep, 'below', b.faceSizes);
    const K = 14, N = 48;
    const clearance = cm(0.45);
    const fA = idxC.map((j) => lf[0][j]), bA = idxC.map((j) => lb[0][j]);
    let gussetRaySamples = 0, gussetRayMisses = 0;
    const lowerHull = (ts: number[], ys: number[]): number[] => {
      const hull: number[] = [];
      for (let i = 0; i < ts.length; i++) {
        while (hull.length >= 2) {
          const o = hull[hull.length - 2], a2 = hull[hull.length - 1];
          const cross = (ts[a2] - ts[o]) * (ys[i] - ys[o]) - (ys[a2] - ys[o]) * (ts[i] - ts[o]);
          if (cross <= 0) hull.pop(); else break;
        }
        hull.push(i);
      }
      const out: number[] = new Array(ts.length);
      for (let h = 0; h < hull.length - 1; h++) {
        const i0 = hull[h], i1 = hull[h + 1];
        for (let i = i0; i <= i1; i++) out[i] = ys[i0] + ((ys[i1] - ys[i0]) * (ts[i] - ts[i0])) / (ts[i1] - ts[i0] || 1);
      }
      return out;
    };
    const taper = (t: number) => Math.sqrt(Math.max(0, Math.sin(Math.PI * t)));
    // Width along the gusset: the panels' own widths at the two joins, narrowing through the crotch. The narrowing is
    // deeper at low slider values (a cord) and shallower at high values (a funnel that opens out to the panels).
    const narrow = 0.3 + 0.4 * Math.min(cFront, cBack);
    const xz = (c: number, t: number): [number, number] => {
      const funnel = narrow + (1 - narrow) * Math.pow(Math.abs(2 * t - 1), 1.6);
      const baseX = fA[c][0] + (bA[c][0] - fA[c][0]) * t;
      return [baseX * funnel, fA[c][2] + (bA[c][2] - fA[c][2]) * t];
    };
    const profileB: number[][] = [], clothY: number[][] = [];
    for (let c = 0; c < nC; c++) {
      const yAnchorLo = Math.min(fA[c][1], bA[c][1]) - cm(3.5), yAnchorHi = Math.max(fA[c][1], bA[c][1]) + cm(3.5);
      const ts: number[] = [], ys: (number | null)[] = [];
      for (let i = 0; i <= N; i++) {
        const t = i / N;
        const [x, z] = xz(c, t);
        gussetRaySamples++;
        const h = under.hit(x, z);
        const ok = h && h.p[1] >= yAnchorLo && h.p[1] <= yAnchorHi;
        if (!ok) gussetRayMisses++;
        ts.push(t); ys.push(ok ? h!.p[1] : null);
      }
      ys[0] = fA[c][1]; ys[N] = bA[c][1];
      // Fill misses by interpolating between the nearest valid samples on either side.
      const filled = ys.map((v, i) => {
        if (v !== null) return v;
        let l = i - 1, r = i + 1;
        while (l >= 0 && ys[l] === null) l--;
        while (r <= N && ys[r] === null) r++;
        const yl = ys[l] as number, yr = ys[r] as number;
        return yl + ((yr - yl) * (i - l)) / (r - l);
      });
      profileB.push(filled);
      const hull = lowerHull(ts, filled);
      clothY.push(hull.map((y, i) => y - clearance * taper(ts[i])));
    }
    // Neighbouring columns should agree (the cloth is a sheet, not strips): average across columns, then
    // re-impose the clearance so the average can never pull cloth into the body.
    const averaged = clothY.map((col, c) => col.map((y, i) => {
      const nb = [clothY[Math.max(0, c - 1)][i], y, clothY[Math.min(nC - 1, c + 1)][i]];
      return (nb[0] + 2 * nb[1] + nb[2]) / 4;
    }));
    const gusset: Vec3[][] = [];
    for (let k = 0; k <= K; k++) {
      const t = k / K;
      gusset.push(idxC.map((_, c) => {
        if (k === 0) return fA[c];
        if (k === K) return bA[c];
        const f = t * N, i0 = Math.min(N - 1, Math.floor(f)), w = f - i0;
        const y = Math.min(averaged[c][i0] * (1 - w) + averaged[c][i0 + 1] * w, profileB[c][i0] * (1 - w) + profileB[c][i0 + 1] * w - clearance * taper(t));
        const [x, z] = xz(c, t);
        return [x, y, z] as Vec3;
      }));
    }
    if (g.diagnostics) g.diagnostics.gussetProjection = {
      raySamples: gussetRaySamples, rayMisses: gussetRayMisses, rawRayMisses: gussetRayMisses, recoveredRayMisses: 0,
      maxRecoveryCm: 0, missRate: gussetRaySamples ? gussetRayMisses / gussetRaySamples : 0,
      undersideWidthBulgeCm: 0.8, smoothingIterations: 0, method: 'lower convex hull of the underside profile',
    };
    const lg = gusset;
    const edgeRadius = st.openwork === 'lace' ? cm(0.015) : cm(0.1);
    const trim = (pts: Vec3[]) => cord(pts.map((p) => v3.madd(p, radialOutward(p), cm(0.06))), edgeRadius, false, 5);
    if (st.openwork) {
      const gussetStyle: GarmentStyle = { pattern: st.gussetPattern ?? st.pattern, color: st.color, color2: st.color2 };
      for (const grid of [lf, lb]) {
        if (st.openwork === 'lace') parts.push({ mesh: gridMesh(grid, 0.08), material: sheerLaceMaterial(st) });
        parts.push({ mesh: openworkGrid(grid, st.openwork), material: openworkMaterial(st, st.openwork) });
      }
      if (!st.noGusset) {
        if (st.gussetPattern) parts.push({ mesh: gridMesh(lg, 0.12), material: { ...swimMat(g, 'Bikini gusset', gussetStyle), doubleSided: true } });
        else parts.push({ mesh: openworkGrid(lg, st.openwork), material: openworkMaterial(st, st.openwork) });
      }
    } else if (st.debugColors) {
      parts.push({ mesh: gridMesh(lf, 0.12), material: dbg('DBG front panel', '#1f5bff') });
      if (!st.noGusset) parts.push({ mesh: gridMesh(lg, 0.12), material: dbg('DBG gusset', '#ffd400') });
      parts.push({ mesh: gridMesh(lb, 0.12), material: dbg('DBG back panel', '#18b83a') });
    } else {
      const meshes = [gridMesh(lf, 0.12), gridMesh(lb, 0.12)];
      if (!st.noGusset) meshes.push(gridMesh(lg, 0.12));
      parts.push({ mesh: merge(meshes)!, material: m });
    }
    // Trims: waist and leg openings of each panel, the gusset's two edges, and a stitch on each side seam.
    // The gusset's edge cords sit on the edge itself: the panels' radial 'outward' is meaningless under the body and pushed them through the front panel.
    const flatTrim = (pts: Vec3[]) => cord(pts, edgeRadius, false, 5);
    const frontTrim = merge([trim(lf[ROWS - 1]), trim(lf[0]), flatTrim(lg.map((r) => r[0])), flatTrim(lg.map((r) => r[nC - 1]))])!;
    const backTrim = merge([trim(lb[ROWS - 1]), trim(lb[0])])!;
    const seams = merge([0, COLS - 1].map((col) => cord(lf.map((row) => row[col]), cm(0.055), false, 5)))!;
    if (st.debugColors) {
      parts.push({ mesh: frontTrim, material: dbg('DBG front trim', '#ff2a2a') });
      parts.push({ mesh: backTrim, material: dbg('DBG back trim', '#ff8a00') });
      parts.push({ mesh: seams, material: dbg('DBG side seams', '#e000e0') });
    } else {
      const em = st.openwork === 'lace' ? openworkMaterial(st, 'lace') : stringMat(st);
      parts.push({ mesh: merge([frontTrim, backTrim])!, material: em });
      parts.push({ mesh: seams, material: stringMat(st) });
    }
  }
  return parts;
}

export const SWIMWEAR: GarmentDef[] = [
  { id: 'bikini_top', label: 'Bikini top (triangle)', slot: 'top', patterns: ['foil', 'solid', 'ankara', 'leopard'], color: '#c9963a', color2: '#fff1c4', build: bikiniTop },
  { id: 'bikini_bottom', label: 'Bikini bottom (string)', slot: 'bottom', patterns: ['foil', 'solid', 'ankara', 'leopard'], color: '#c9963a', color2: '#fff1c4', build: bikiniBottom },
];
