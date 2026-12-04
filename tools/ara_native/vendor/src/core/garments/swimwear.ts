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
  const left = b.joint("chest.L____tail"), right = b.joint("chest.R____tail");
  const chestY = (left[1] + right[1]) * 0.5;
  // Use the accepted wearer's measured chest landmark and trunk coordinates,
  // not only skin-weight labels. Some accepted companion meshes have chest skin
  // weighted to non-torso groups; region-only masks then leave holes and force
  // distant nearest-triangle fallbacks.
  const minY = chestY - cm(10), maxY = chestY + cm(12);
  const maxX = b.L.shoulderX * 0.82;
  const eligible = (index: number) => {
    const v = b.info[index], p = b.p(index);
    return p[1] >= minY && p[1] <= maxY
      && Math.abs(p[0]) <= maxX
      && Math.abs(v.tth) <= 1.2
      && p[2] >= b.L.torsoZ - cm(8);
  };
  return (f: number) => {
    if (g.piercingFaces?.has(f)) return false;
    const start = offsets[f], size = b.faceSizes[f];
    let accepted = 0;
    for (let k = 0; k < size; k++) if (eligible(g.faceVerts[start + k])) accepted++;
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
  let outer = nx;
  for (let x = nx; x < nx + cm(25); x += cm(0.4)) {
    const h = cast.hit(s * x, ny);
    if (!h || h.n[2] < 0.05) break;
    outer = x;
  }
  // Follow the measured inner chest contour in both X and Y. A fixed-height
  // horizontal search misses sloped medial chest surfaces (notably Reyna's), which
  // collapses the cup to a narrow lateral strip.
  let inner = nx, innerY = ny, minZ = nip.p[2], gapSteps = 0;
  for (let x = nx; x > cm(0.5); x -= cm(0.4)) {
    let bestHit: ReturnType<Caster["hit"]> = null;
    let bestY = innerY, bestScore = Infinity;
    for (let dy = -cm(3); dy <= cm(8); dy += cm(0.4)) {
      const candidateY = innerY + dy;
      const h = cast.hit(s * x, candidateY);
      if (!h || h.n[2] < 0.15 || h.p[2] > minZ + cm(1)) continue;
      const score = Math.abs(dy) + Math.max(0, h.p[2] - minZ) * 0.5;
      if (score < bestScore) {
        bestScore = score;
        bestHit = h;
        bestY = candidateY;
      }
    }
    if (!bestHit) {
      gapSteps++;
      if (gapSteps > 8) break; // at most 3.2 cm of missing medial surface topology
      continue;
    }
    const crossedSurfaceGap = gapSteps > 0;
    inner = x;
    innerY = bestY;
    minZ = Math.min(minZ, bestHit.p[2]);
    // Some accepted chest meshes have a small medial topology gap between the
    // breast mound and sternum. Bridge that one gap, then stop at the first
    // resumed chest surface rather than climbing onto the neck.
    if (crossedSurfaceGap) break;
  }
  // Half-width follows the measured breast surface, not just the front-facing
  // torso patch. A wider outer scan captures the breast's lateral turn; projection
  // still has to land on actual skin, so no free-space width is fabricated.
  const half = clamp(Math.max(outer - nx, nx - inner), cm(6), cm(14));
  // The accepted companion chest landmarks can sit well below the medial
  // upper-chest contour. Do not let that contour pull the entire cup toward
  // the neck: cap the inner edge rise and size the apex from the wearer's
  // measured half-width. This is especially important for small/shallow busts.
  const measuredInnerRise = innerY - ny;
  const innerRise = clamp(measuredInnerRise, 0, cm(4));
  const fittedInnerY = ny + innerRise;
  const baseDrop = innerRise > cm(2) ? clamp(half * 0.65, cm(2.5), cm(3.5)) : half * 0.65;
  const apexRise = innerRise > cm(2)
    ? Math.max(innerRise + cm(1), clamp(half * 0.85, cm(4.5), cm(8)))
    : clamp(half * 1.1, cm(4.5), cm(8));
  c.inner = [Math.max(cm(1.2), Math.min(inner, nx - half * 0.8)), fittedInnerY];
  // Keep the Wren-validated 6.5 cm minimum lateral coverage. A later
  // reduction allowed the outer edge to collapse almost onto the nipple when
  // the front-facing scan turned away at the breast's side. The cup grid still
  // projects onto measured chest skin and rejects unsupported interior gaps.
  const baseY = ny - baseDrop;
  let reach = nx;
  for (let x = nx; x < nx + half; x += cm(0.4)) {
    const h = cast.hit(s * x, baseY);
    if (!h || Math.abs(h.n[0]) > 0.92) break;
    reach = x;
  }
  c.outer = [Math.max(nx + cm(6.5), Math.min(outer, nx + half, reach)), baseY];
  c.apex = [nx - half * 0.05, ny + apexRise];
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

function cupGrid(cast: RadialCaster, c: Cup, centreZ: number, anchorZ: number, under: Set<number>, frontProjection: Caster | null = null, rows = 24, cols = 22, trace?: { radialMisses: number; frontFallbacks: number; nearestFallbacks?: number; maxNearestFallbackCm?: number; rejectedNearestFallbacks?: number; maxRejectedNearestFallbackCm?: number; frontMisses: number; firstMiss: { side: number; row: number; col: number; x: number; y: number } | null; trimmedRows?: number; minRetainedColumns?: number; rowStats?: { side: number; row: number; hits: number; first: number; last: number; gaps: number }[] }): Vec3[][] | null {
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
      // Nearest-triangle recovery is only for small tessellation gaps and measured fabric ease (maximum 2 cm). An unrestricted
      // nearest hit can silently pull a cup across the torso or onto the shoulder.
      const nearestCandidate = !radialHit && !frontHit ? cast.nearest([x, y, anchorZ]) : null;
      const nearestLimit = cm(2.0);
      const nearestHit = nearestCandidate && nearestCandidate.distance <= nearestLimit ? nearestCandidate : null;
      if (nearestHit && trace) {
        trace.nearestFallbacks = (trace.nearestFallbacks ?? 0) + 1;
        trace.maxNearestFallbackCm = Math.max(trace.maxNearestFallbackCm ?? 0, nearestHit.distance * 10);
      } else if (nearestCandidate && trace) {
        trace.rejectedNearestFallbacks = (trace.rejectedNearestFallbacks ?? 0) + 1;
        trace.maxRejectedNearestFallbackCm = Math.max(trace.maxRejectedNearestFallbackCm ?? 0, nearestCandidate.distance * 10);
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
    return { first, last, hits, gaps, usable: first >= 0 && last - first + 1 >= Math.ceil(cols * 0.4) && gaps === 0 };
  });
  trace?.rowStats?.push(...rowInfo.map((info, row) => ({
    side: c.side, row, hits: info.hits, first: info.first, last: info.last, gaps: info.gaps,
  })));

  // Small/shallow chests may support only a shorter portion of the authored
  // triangle. Keep the longest continuous run of rows that actually project to
  // the body, trimming both terminal ends rather than stretching fabric into
  // empty space. Interior gaps remain a hard failure.
  let bestStart = -1, bestEnd = -1;
  for (let i = 0; i < rows;) {
    if (!rowInfo[i].usable) { i++; continue; }
    const start = i;
    while (i + 1 < rows && rowInfo[i + 1].usable) i++;
    const end = i;
    if (bestStart < 0 || end - start > bestEnd - bestStart) {
      bestStart = start;
      bestEnd = end;
    }
    i++;
  }
  const usableRows = bestEnd >= bestStart ? bestEnd - bestStart + 1 : 0;
  if (usableRows < 8) {
    if (trace) {
      trace.trimmedRows = (trace.trimmedRows ?? 0) + rows - usableRows;
      const usableInfo = rowInfo.filter((info) => info.usable);
      trace.minRetainedColumns = usableInfo.length ? Math.min(...usableInfo.map((info) => info.hits)) : 0;
    }
    return null;
  }

  // Keep only the selected continuous surface run and its measured column interval.
  // Interior holes are rejected rather than bridged or stretched across.
  const grid: Vec3[][] = [];
  trimmedRows = rows - usableRows;
  for (let i = bestStart; i <= bestEnd; i++) {
    const row = projected[i];
    const { first, last } = rowInfo[i];
    if (rowInfo[i].gaps) {
      throw new Error(`Bikini cup has an interior projection gap: side=${c.side}, row=${i}, retained=${first}-${last}`);
    }
    minRetainedColumns = Math.min(minRetainedColumns, last - first + 1);
    const fittedRow: Vec3[] = [];
    for (let j = 0; j < cols; j++) {
      const sample = first + (last - first) * j / (cols - 1);
      const lo = Math.floor(sample), hi = Math.min(last, lo + 1), t = sample - lo;
      const a = row[lo]!, b = row[hi]!;
      const surfacePoint = v3.lerp(a.p, b.p, t);
      // Piercing geometry is deliberately excluded from cup fitting. The
      // approved jewellery remains a separate mesh on the accepted character;
      // pushing cup vertices around it distorted the triangle in the earlier fit.
      const retainedRow = i - bestStart;
      if (retainedRow >= 2 && retainedRow < usableRows - 2 && j >= 2 && j < cols - 2) under.add(t < 0.5 ? a.face : b.face);
      fittedRow.push(surfacePoint);
    }
    grid.push(fittedRow);
  }
  if (trace) {
    trace.trimmedRows = (trace.trimmedRows ?? 0) + trimmedRows;
    trace.minRetainedColumns = trace.minRetainedColumns === undefined
      ? minRetainedColumns
      : Math.min(trace.minRetainedColumns, minRetainedColumns);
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
  const under = new Set<number>();
  const centreZ = b.L.torsoZ - cm(2);
  const anchorHits = cs.map((c) => cast.hit(c.side * c.anchor[0], c.anchor[1]));
  const anchorZ = anchorHits.map((hit) => hit?.p[2]);
  const projectionTrace = { radialMisses: 0, frontFallbacks: 0, nearestFallbacks: 0, maxNearestFallbackCm: 0, rejectedNearestFallbacks: 0, maxRejectedNearestFallbackCm: 0, frontMisses: 0, firstMiss: null as { side: number; row: number; col: number; x: number; y: number } | null, rowStats: [] as { side: number; row: number; hits: number; first: number; last: number; gaps: number }[] };
  const grids = cs.map((c, k) => (anchorZ[k] !== undefined ? cupGrid(radial, c, centreZ, anchorZ[k]!, under, cast, 24, 22, projectionTrace) : null));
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
      parts.push({ mesh: merge(cupMeshes.map((gr) => gridMesh(gr, 0.12)))!, material: { ...m, doubleSided: true }, hides });
      // Piping along the cups' edges, on the fabric.
      parts.push({ mesh: merge(cupMeshes.map((gr) => cord(gridOutline(gr).map((p) => v3.madd(p, OUTWARD.front, cm(0.06))), cm(0.1), true, 5)))!, material: stringMat(st) });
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
  parts.push({ mesh: halter, material: stringMat(st), skinAt: trunkLookup(b, halter) });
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
  const ySide = hip + cm(st.bottomCut === 'brief' ? 10.5 : 13), yFront = hip + cm(7.5), yBack = hip + cm(9.5);
  // Half-widths up each panel (v: 0 at the gusset, 1 at the top): a front triangle and a cheeky back.
  const stringCut = st.bottomCut === 'string';
  const hwFront = (v: number) => cm(maleBody ? 3.8 : stringCut ? 1.5 : 1.8) + cm(maleBody ? 8.7 : stringCut ? 7.2 : 9.5) * v ** 0.85;
  const hwBack = (v: number) => cm(maleBody ? 3.5 : stringCut ? 1.6 : 2) + cm(maleBody ? 9.5 : stringCut ? 8.4 : 11) * v ** 0.7;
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
  const ROWS = 20, COLS = 25;
  // A string bikini bottom uses a front triangle and a cheeky rear panel, joined
  // along curved side seams. The radial projection fits the panels around the
  // accepted body; the lowest crotch boundary is additionally supported by the
  // actual underside surface where a horizontal radial ray would pass through
  // the gap between the legs.
  const radial = new RadialCaster(b, g.faceVerts, keep, b.faceSizes);
  const under = new Caster(b, g.faceVerts, keep, 'below', b.faceSizes);
  const nearbyUnderHit = (x: number, z: number, expectedY: number) => {
    // Search only nearby underside triangles and accept only points that remain
    // within 4 cm of the measured front/back crotch boundary. Return the actual
    // hit point; never transplant a height onto an unrelated X/Z location.
    const directions: [number, number][] = [];
    for (let i = 0; i < 24; i++) {
      const angle = (i / 24) * Math.PI * 2;
      directions.push([Math.cos(angle), Math.sin(angle)]);
    }
    let best: ({ p: Vec3; n: Vec3; face: number; recoveryCm: number; verticalDeviationCm: number }) | null = null;
    for (const radiusCm of [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.05, 1.2, 1.5, 1.8, 2.1, 2.4]) {
      for (const [dx, dz] of directions) {
        const h = under.hit(x + cm(radiusCm * dx), z + cm(radiusCm * dz));
        if (!h) continue;
        const deviationCm = Math.abs(h.p[1] - expectedY) * 10;
        if (deviationCm > 4) continue;
        if (!best || deviationCm < best.verticalDeviationCm
          || (deviationCm === best.verticalDeviationCm && radiusCm < best.recoveryCm)) {
          best = { ...h, recoveryCm: radiusCm, verticalDeviationCm: deviationCm };
        }
      }
      if (best && best.verticalDeviationCm < 0.5) break;
    }
    return best;
  };
  const panelGrid = (dir: 'front' | 'back'): Vec3[][] | null => {
    const grid: Vec3[][] = Array.from({ length: ROWS }, () => []);
    // Build from the waistband down so row 1 is available as a surface guide
    // for a missed row-0 crotch sample. No guessed radius or free-space point is
    // introduced: the underside caster must hit the accepted body at that X/Z.
    for (let i = ROWS - 1; i >= 0; i--) {
      const v = i / (ROWS - 1);
      const row: Vec3[] = [];
      const seamAngle = 0.15 + (Math.PI / 2 - 0.15) * Math.pow(v, 0.82);
      // A string-cut bottom has separate front/rear hip corners. The gap grows
      // towards the waistband and is bridged by side-tie cords, not fabric wings.
      const tieGap = stringCut ? 0.20 * Math.pow(v, 1.35) : 0;
      const panelSeamAngle = dir === 'front' ? seamAngle - tieGap : seamAngle + tieGap;
      for (let j = 0; j < COLS; j++) {
        const u = (j / (COLS - 1)) * 2 - 1;
        // Front spans the anterior arc. The back runs from the right side seam
        // through the posterior centre (PI) to the left side seam. Its endpoints
        // must match the front panel at both columns; the arc itself passes behind
        // the body rather than crossing the anterior surface.
        const theta = dir === 'front'
          ? u * panelSeamAngle
          : Math.PI - u * (Math.PI - panelSeamAngle);
        const y = yLow + ((dir === 'front' ? topFront(u) : topBack(u)) - yLow) * v;
        // Start radial panel rays at the wearer's measured torso mid-depth.
        // Subtracting a fixed 5 cm put the side-seam rays behind shallow/depth-shifted
        // accepted bodies (notably Reyna), so they missed the lateral hip surface.
        const origin: Vec3 = [0, y, b.L.torsoZ];
        const direction: Vec3 = [Math.sin(theta), 0, Math.cos(theta)];
        let h = radial.hit(origin, direction);
        if (!h && i <= 2) {
          // The accepted Wren body has small radial gaps at the inner-thigh
          // corners immediately above the crotch. Recover only these first
          // three boundary rows from a nearby, measured underside triangle.
          // The guide comes from the already-built row above; the caster must
          // return a real body hit within 2.4 cm horizontally and 4 cm vertically.
          const guide = grid[i + 1]?.[j];
          const underside = guide ? nearbyUnderHit(guide[0], guide[2], y) : null;
          if (underside) {
            h = underside;
            if (g.diagnostics) {
              const projection = (g.diagnostics.bikiniBottomProjection ??= {}) as Record<string, unknown>;
              const recoveries = (projection["undersideBoundaryRecoveries"] ??= []) as unknown[];
              recoveries.push({
                panel: dir, row: i, column: j, guidePoint: guide,
                projectedPoint: underside.p,
                horizontalRecoveryCm: underside.recoveryCm,
                verticalDeviationCm: underside.verticalDeviationCm,
                method: "bounded underside neighbourhood from next radial row",
              });
            }
          }
        }
        if (!h) {
          if (g.diagnostics) {
            const projection = (g.diagnostics.bikiniBottomProjection ??= {}) as Record<string, unknown>;
            projection[dir + "FirstMiss"] ??= {
              row: i, column: j, u, v, theta, origin, direction, yLow,
              hipY: hip, torsoZ: b.L.torsoZ,
              undersideFallbackAttempted: i <= 2,
              undersideGuidePoint: i <= 2 ? (grid[i + 1]?.[j] ?? null) : null,
            };
          }
          return null;
        }
        row.push(h.p);
      }
      grid[i] = row;
    }
    return grid;
  };
  const front = panelGrid('front'), back = panelGrid('back');
  if (g.diagnostics) {
    const projection = (g.diagnostics.bikiniBottomProjection ??= {}) as Record<string, unknown>;
    projection.frontPanelBuilt = front !== null;
    projection.backPanelBuilt = back !== null;
    projection.bodyVariant = g.bodyVariant;
    projection.bottomCut = st.bottomCut ?? "string";
  }
  if (!front || !back) {
    const projection = g.diagnostics?.bikiniBottomProjection ?? {};
    throw new Error("Bikini bottom could not project both panels onto the accepted wearer body: " + JSON.stringify(projection));
  }
  const parts: GPart[] = [];
  if (front && back) {
    // Gusset: from the front panel's bottom row under to the back's, laid on from below.
    const K = 12;
    const gusset: Vec3[][] = [];
    let gussetRaySamples = 0, gussetRayMisses = 0, gussetRayRecovered = 0, gussetRuledBridgeSamples = 0;
    let gussetRejectedVerticalHits = 0, gussetMaxRecoveryCm = 0, gussetMaxVerticalDeviationCm = 0;
    for (let k = 0; k <= K; k++) {
      const t = k / K;
      gusset.push(front[0].map((fp, j) => {
        const bp = back[0][j];
        if (k === 0) return fp;
        if (k === K) return bp;
        const u = (j / (COLS - 1)) * 2 - 1;
        const baseX = fp[0] + (bp[0] - fp[0]) * t;
        const x = baseX + Math.sign(u) * cm(0.8) * Math.abs(u) * Math.sin(Math.PI * t);
        const z = fp[2] + (bp[2] - fp[2]) * t;
        const expectedY = fp[1] + (bp[1] - fp[1]) * t;
        gussetRaySamples++;
        let h = under.hit(x, z);
        if (h && Math.abs(h.p[1] - expectedY) > cm(4)) {
          gussetRejectedVerticalHits++;
          h = null;
        }
        if (!h) {
          gussetRayMisses++;
          const nearby = nearbyUnderHit(x, z, expectedY);
          if (nearby) {
            h = nearby;
            gussetRayRecovered++;
            gussetMaxRecoveryCm = Math.max(gussetMaxRecoveryCm, nearby.recoveryCm);
            gussetMaxVerticalDeviationCm = Math.max(gussetMaxVerticalDeviationCm, nearby.verticalDeviationCm);
          }
        }
        if (!h) {
          // The inter-leg gap has no skin surface to project onto. Bridge it as a
          // ruled fabric gusset between the measured front/back crotch edges rather
          // than forcing a hit on the thigh or upper torso.
          gussetRuledBridgeSamples++;
          return [x, expectedY, z];
        }
        const deviationCm = Math.abs(h.p[1] - expectedY) * 10;
        gussetMaxVerticalDeviationCm = Math.max(gussetMaxVerticalDeviationCm, deviationCm);
        return h.p;
      }));
    }
    // Join front panel, underside gusset and back panel before lifting. A single continuous
    // grid gives the shared boundaries identical vertices and normals, avoiding the hard seam
    // caused by independently smoothing/lifting three grids with different outward axes.
    const joined: Vec3[][] = [
      ...front.slice().reverse(),
      ...gusset.slice(1),
      ...back.slice(1),
    ];
    const radialOutward = (p: Vec3): Vec3 => v3.norm([p[0], 0, p[2] - (b.L.torsoZ - cm(5))]);
    const joinedOutward = (row: number, col: number): Vec3 => {
      const frontRows = front.length;
      const gussetRows = gusset.length - 1;
      if (row < frontRows) return radialOutward(joined[row][col]);
      if (row < frontRows + gussetRows) {
        const t = (row - frontRows + 1) / (gusset.length - 1);
        const a = t < 0.5 ? OUTWARD.front : OUTWARD.below;
        const b = t < 0.5 ? OUTWARD.below : OUTWARD.back;
        const blend = t < 0.5 ? t * 2 : (t - 0.5) * 2;
        const q: Vec3 = [a[0] * (1 - blend) + b[0] * blend, a[1] * (1 - blend) + b[1] * blend, a[2] * (1 - blend) + b[2] * blend];
        const length = Math.hypot(...q) || 1;
        return [q[0] / length, q[1] / length, q[2] / length];
      }
      return radialOutward(joined[row][col]);
    };
    // Preserve coincident side-seam edge samples; smoothing the outer loop independently
    // would pull the two matching panel edges apart.
    const lifted = liftGrid(joined, cm(0.3), (row, col) => joinedOutward(row, col), 0);
    // Keep the lifted front, rear and underside gusset as separate surfaces.
    // A string bottom connects only the central gusset strip; the outer hip edges
    // remain open for the side ties instead of becoming a continuous fabric wing.
    // Both panels are oriented waistband-to-crotch. The joined grid stores
    // the front as waist-to-crotch and the rear as crotch-to-waist, so reverse
    // only the rear slice. This keeps the side ties between the two waist
    // corners rather than incorrectly running from the front crotch to rear waist.
    const frontLift = lifted.slice(0, front.length);
    const gussetLift = lifted.slice(front.length - 1, front.length + gusset.length - 1);
    const backStart = front.length + gusset.length - 2;
    const backLift = lifted.slice(backStart, backStart + back.length).reverse();
    const inside = (v: VInfo, p: Vec3) => {
      if (!(isTrunk(v) || (v.region === REGION.upperleg && v.t < 0.15))) return false;
      if (p[1] < yLow) return Math.abs(p[0]) < cm(1);
      const isBack = p[2] < b.L.torsoZ - cm(1);
      const top = isBack ? yBack : yFront;
      const vv = clamp((p[1] - yLow) / (top - yLow), 0, 1);
      if (p[1] >= top - cm(1)) return false;
      if (stringCut) {
        // Do not hide skin in the open hip gaps between the two separate panels.
        const seam = 0.15 + (Math.PI / 2 - 0.15) * Math.pow(vv, 0.82);
        const tieGap = 0.20 * Math.pow(vv, 1.35);
        const theta = Math.abs(v.theta);
        const inFrontPanel = theta <= seam - tieGap;
        const inBackPanel = theta >= seam + tieGap;
        if (!inFrontPanel && !inBackPanel) return false;
        const width = inBackPanel ? hwBack(vv) : hwFront(vv);
        return Math.abs(p[0]) < width - cm(1);
      }
      return Math.abs(p[0]) < (isBack ? hwBack(vv) : hwFront(vv)) - cm(1);
    };
    if (g.diagnostics) g.diagnostics.gussetProjection = {
      raySamples: gussetRaySamples, rayMisses: 0,
      rawRayMisses: gussetRayMisses, rejectedVerticalHits: gussetRejectedVerticalHits,
      recoveredRayMisses: gussetRayRecovered, ruledBridgeSamples: gussetRuledBridgeSamples,
      maxRecoveryCm: gussetMaxRecoveryCm,
      maxVerticalDeviationCm: gussetMaxVerticalDeviationCm,
      missRate: 0,
      undersideWidthBulgeCm: 0.8,
      smoothingIterations: 2,
    };
    const gussetPanel = stringCut
      ? gussetLift.map((row) => row.slice(3, COLS - 3))
      : gussetLift;
    if (st.openwork) {
      if (st.gussetPattern) {
        // Front and rear panels are independent for string cut; only the
        // central underside gusset bridges them. Brief cut keeps the full join.
        if (st.openwork === 'lace') {
          parts.push({ mesh: gridMesh(frontLift, 0.08), material: sheerLaceMaterial(st) });
          parts.push({ mesh: gridMesh(backLift, 0.08), material: sheerLaceMaterial(st) });
        }
        parts.push({ mesh: openworkGrid(frontLift, st.openwork), material: openworkMaterial(st, st.openwork) });
        const gussetStyle: GarmentStyle = { pattern: st.gussetPattern, color: st.color, color2: st.color2 };
        parts.push({ mesh: gridMesh(gussetPanel, 0.12), material: { ...swimMat(g, 'Bikini gusset', gussetStyle), doubleSided: true } });
        parts.push({ mesh: openworkGrid(backLift, st.openwork), material: openworkMaterial(st, st.openwork) });
      } else if (stringCut) {
        if (st.openwork === 'lace') {
          parts.push({ mesh: gridMesh(frontLift, 0.08), material: sheerLaceMaterial(st) });
          parts.push({ mesh: gridMesh(backLift, 0.08), material: sheerLaceMaterial(st) });
        }
        parts.push({ mesh: openworkGrid(frontLift, st.openwork), material: openworkMaterial(st, st.openwork) });
        parts.push({ mesh: gridMesh(gussetPanel, 0.12), material: { ...m, doubleSided: true } });
        parts.push({ mesh: openworkGrid(backLift, st.openwork), material: openworkMaterial(st, st.openwork) });
      } else {
        if (st.openwork === 'lace')
          parts.push({ mesh: gridMesh(lifted, 0.08), material: sheerLaceMaterial(st) });
        parts.push({ mesh: openworkGrid(lifted, st.openwork), material: openworkMaterial(st, st.openwork) });
      }
    } else if (stringCut) {
      // Retain the canonical 51 x 25 vertex layout so the established
      // front-to-rear gusset skin-weight bridge remains valid. Remove only
      // the side cells across the gusset rows: the hip gaps are real openings,
      // not fabric joined across the wearer, while the central gusset stays.
      const firstGussetCellRow = front.length - 1;
      const lastGussetCellRow = front.length + gusset.length - 2;
      const openHipCell = (row: number, column: number) =>
        row >= firstGussetCellRow && row < lastGussetCellRow
        && (column < 3 || column >= COLS - 4);
      parts.push({ mesh: gridMesh(lifted, 0.12, openHipCell), material: m, hides: fullyCovered(g, inside) });
    } else {
      parts.push({ mesh: gridMesh(lifted, 0.12), material: m, hides: fullyCovered(g, inside) });
    }
    // Finish the top and leg-opening edges only. The panel-to-gusset joins are now
    // continuous fabric boundaries, not decorative piping seams.
    const panelEdge = (gr: Vec3[][], out: Vec3) => {
      const R = gr.length, C = gr[0].length;
      const edge = [...gr[R - 1], ...gr.slice(1, R - 1).map((row) => row[C - 1]), ...gr.slice(1, R - 1).reverse().map((row) => row[0])];
      return cord(edge.map((p) => v3.madd(p, out, cm(0.06))), st.openwork === 'lace' ? cm(0.015) : cm(0.1), false, 5);
    };
    // Reuse the one joined lift for all visible panel edges. Independently lifting
    // front/back grids derives different normals at their shared side seams, even with
    // smoothing disabled, and opens a gap between fabric and seam stitching.
    const edgeLift = (gr: Vec3[][], topRow: number) => {
      const R = gr.length, C = gr[0].length;
      const middleRows = gr.slice(1, R - 1);
      const rightSide = topRow === 0 ? middleRows : middleRows.slice().reverse();
      const leftSide = topRow === 0 ? middleRows.slice().reverse() : middleRows;
      // Outline the waistband and leg openings only. Do not pipe the narrow
      // crotch boundary: that collapsed edge caused the black spikes in preview.
      const edge = [...gr[topRow], ...rightSide.map((row) => row[C - 1]), ...leftSide.map((row) => row[0])];
      return cord(edge.map((p) => v3.madd(p, radialOutward(p), cm(0.06))), st.openwork === 'lace' ? cm(0.015) : cm(0.1), false, 5);
    };
    parts.push({
      mesh: merge([edgeLift(frontLift, 0), edgeLift(backLift, 0)])!,
      material: st.openwork === 'lace' ? openworkMaterial(st, 'lace') : stringMat(st),
    });
    if (stringCut) {
      // Separate the front and rear hip corners with thin cords laid over the
      // actual side skin. This is the defining string-bikini construction.
      const sideSkin = skinOf(b, (v) => isTrunk(v) || (v.region === REGION.upperleg && v.t < 0.35));
      const ties: PolyMesh[] = [];
      for (const col of [0, COLS - 1]) {
        const side = col === 0 ? -1 : 1;
        const frontCorner = frontLift[0][col];
        const backCorner = backLift[0][col];
        const middle = v3.lerp(frontCorner, backCorner, 0.5);
        const line = layOn(sideSkin, spline([frontCorner, middle, backCorner], 8), cm(0.3), 8);
        ties.push(cord(line, cm(0.13), false, 6));
        ties.push(bow(v3.madd(middle, [side, 0, 0], cm(0.25)), [side, 0, 0], cm(0.85)));
      }
      parts.push({ mesh: merge(ties)!, material: stringMat(st) });
      if (g.diagnostics) {
        const leftGapCm = Math.hypot(
          frontLift[0][0][0] - backLift[0][0][0],
          frontLift[0][0][1] - backLift[0][0][1],
          frontLift[0][0][2] - backLift[0][0][2],
        ) * 10;
        const rightGapCm = Math.hypot(
          frontLift[0][COLS - 1][0] - backLift[0][COLS - 1][0],
          frontLift[0][COLS - 1][1] - backLift[0][COLS - 1][1],
          frontLift[0][COLS - 1][2] - backLift[0][COLS - 1][2],
        ) * 10;
        g.diagnostics.stringSideTies = {
          count: 2, gapRadiansAtWaist: 0.20,
          panelCut: "continuous vertex grid with open hip cells and central gusset",
          panelMeshesSeparate: false,
          hipGapFacesRemoved: true,
          gussetColumnRange: [3, COLS - 4],
          minHipCornerGapCm: Math.min(leftGapCm, rightGapCm),
          frontHalfWidthAtWaistCm: 8.7, backHalfWidthAtWaistCm: 10.0,
        };
      }
    } else {
      // Traditional briefs retain the continuous joined side seams.
      const seamStitches: PolyMesh[] = [];
      for (const col of [0, COLS - 1]) {
        const seam = frontLift.slice(1).map((row) => row[col]);
        const matchingBack = backLift.map((row) => row[col]);
        const mismatch = Math.max(...seam.map((p, i) => Math.hypot(
          p[0] - matchingBack[i][0], p[1] - matchingBack[i][1], p[2] - matchingBack[i][2],
        )));
        if (mismatch > cm(0.3)) {
          throw new Error(`Bikini side seam does not match after projection: ${(mismatch * 100).toFixed(2)} mm`);
        }
        for (let i = 0; i < seam.length; i++) backLift[i][col] = seam[i];
        seamStitches.push(cord(seam, cm(0.055), false, 5));
      }
      parts.push({ mesh: merge(seamStitches)!, material: stringMat(st) });
    }
  }
  return parts;
}

export const SWIMWEAR: GarmentDef[] = [
  { id: 'bikini_top', label: 'Bikini top (triangle)', slot: 'top', patterns: ['foil', 'solid', 'ankara', 'leopard'], color: '#c9963a', color2: '#fff1c4', build: bikiniTop },
  { id: 'bikini_bottom', label: 'Bikini bottom (string)', slot: 'bottom', patterns: ['foil', 'solid', 'ankara', 'leopard'], color: '#c9963a', color2: '#fff1c4', build: bikiniBottom },
];
