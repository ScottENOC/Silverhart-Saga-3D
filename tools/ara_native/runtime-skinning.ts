/**
 * Runtime equivalent of the accepted Blender attachment transfer:
 * nearest anatomical skin triangle, barycentric interpolation, strongest
 * four deform-bone influences, then normalisation.
 *
 * Inputs are expressed in Ara XYZ decimetres. No nearest-vertex fallback is
 * permitted: a garment vertex must resolve to a real source triangle.
 */

export interface RuntimeSkinSource {
  /** Anatomical skin surface only; fitting details and piercings are deliberately excluded. */
  coords: Float32Array;
  faceSizes: Uint8Array;
  faceVerts: Uint32Array;
  /** Number of source influences stored for each body vertex (normally 4 or 8). */
  influencesPerVertex: number;
  /** Source Skeleton3D bone indices, not Skin bind indices. */
  skeletonBoneIndices: Uint16Array;
  /** Source influence weights. */
  weights: Float32Array;
  /** Maps Skeleton3D bone index -> bind index in the output MeshInstance3D Skin. */
  targetBindIndices: Uint16Array;
}

export interface RuntimeSkinSurface {
  coords: Float32Array;
  faceSizes: Uint8Array;
  faceVerts: Uint32Array;
}

export interface RuntimeSkinnablePart {
  mesh: {
    positions: Float32Array;
    skin?: { j: Uint16Array; w: Float32Array };
  };
  skinAt?: Float32Array;
}

type Vec3 = [number, number, number];
type Triangle = { a: number; b: number; c: number; min: Vec3; max: Vec3; center: Vec3 };
type Bounds = { min: Vec3; max: Vec3 };
type BvhNode = Bounds & { left?: BvhNode; right?: BvhNode; triangles?: Triangle[] };

const INF = Number.POSITIVE_INFINITY;
const dot = (a: Vec3, b: Vec3): number => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const sub = (a: Vec3, b: Vec3): Vec3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const addScaled = (a: Vec3, b: Vec3, t: number): Vec3 => [a[0] + b[0] * t, a[1] + b[1] * t, a[2] + b[2] * t];

function pointAt(coords: Float32Array, index: number): Vec3 {
  const offset = index * 3;
  return [coords[offset], coords[offset + 1], coords[offset + 2]];
}

function triangleBounds(a: Vec3, b: Vec3, c: Vec3): Triangle {
  const min: Vec3 = [
    Math.min(a[0], b[0], c[0]),
    Math.min(a[1], b[1], c[1]),
    Math.min(a[2], b[2], c[2]),
  ];
  const max: Vec3 = [
    Math.max(a[0], b[0], c[0]),
    Math.max(a[1], b[1], c[1]),
    Math.max(a[2], b[2], c[2]),
  ];
  return {
    a: -1, b: -1, c: -1, min, max,
    center: [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5, (min[2] + max[2]) * 0.5],
  };
}

function boundsOf(triangles: Triangle[]): Bounds {
  const min: Vec3 = [INF, INF, INF];
  const max: Vec3 = [-INF, -INF, -INF];
  for (const triangle of triangles) {
    for (let axis = 0; axis < 3; axis++) {
      min[axis] = Math.min(min[axis], triangle.min[axis]);
      max[axis] = Math.max(max[axis], triangle.max[axis]);
    }
  }
  return { min, max };
}

function buildBvh(triangles: Triangle[], leafSize = 8): BvhNode {
  const bounds = boundsOf(triangles);
  if (triangles.length <= leafSize) return { ...bounds, triangles };
  const extent = sub(bounds.max, bounds.min);
  const axis = extent[0] >= extent[1] && extent[0] >= extent[2] ? 0 : extent[1] >= extent[2] ? 1 : 2;
  triangles.sort((a, b) => a.center[axis] - b.center[axis]);
  const middle = Math.floor(triangles.length / 2);
  return {
    ...bounds,
    left: buildBvh(triangles.slice(0, middle), leafSize),
    right: buildBvh(triangles.slice(middle), leafSize),
  };
}

function distanceSquaredToBounds(point: Vec3, bounds: Bounds): number {
  let result = 0;
  for (let axis = 0; axis < 3; axis++) {
    const delta = point[axis] < bounds.min[axis]
      ? bounds.min[axis] - point[axis]
      : point[axis] > bounds.max[axis] ? point[axis] - bounds.max[axis] : 0;
    result += delta * delta;
  }
  return result;
}

function closestPointOnSegment(point: Vec3, a: Vec3, b: Vec3): { point: Vec3; bary: [number, number, number] } {
  const ab = sub(b, a);
  const denominator = dot(ab, ab);
  const t = denominator > 1e-20 ? Math.max(0, Math.min(1, dot(sub(point, a), ab) / denominator)) : 0;
  return { point: addScaled(a, ab, t), bary: [1 - t, t, 0] };
}

/** Closest point and barycentric coordinates on a triangle (Ericson). */
function closestPointOnTriangle(point: Vec3, a: Vec3, b: Vec3, c: Vec3): { point: Vec3; bary: [number, number, number] } {
  const ab = sub(b, a), ac = sub(c, a), ap = sub(point, a);
  const d1 = dot(ab, ap), d2 = dot(ac, ap);
  if (d1 <= 0 && d2 <= 0) return { point: a, bary: [1, 0, 0] };

  const bp = sub(point, b);
  const d3 = dot(ab, bp), d4 = dot(ac, bp);
  if (d3 >= 0 && d4 <= d3) return { point: b, bary: [0, 1, 0] };

  const vc = d1 * d4 - d3 * d2;
  if (vc <= 0 && d1 >= 0 && d3 <= 0) {
    const v = d1 / (d1 - d3);
    return { point: addScaled(a, ab, v), bary: [1 - v, v, 0] };
  }

  const cp = sub(point, c);
  const d5 = dot(ab, cp), d6 = dot(ac, cp);
  if (d6 >= 0 && d5 <= d6) return { point: c, bary: [0, 0, 1] };

  const vb = d5 * d2 - d1 * d6;
  if (vb <= 0 && d2 >= 0 && d6 <= 0) {
    const w = d2 / (d2 - d6);
    return { point: addScaled(a, ac, w), bary: [1 - w, 0, w] };
  }

  const va = d3 * d6 - d5 * d4;
  if (va <= 0 && (d4 - d3) >= 0 && (d5 - d6) >= 0) {
    const edge = sub(c, b);
    const w = (d4 - d3) / ((d4 - d3) + (d5 - d6));
    return { point: addScaled(b, edge, w), bary: [0, 1 - w, w] };
  }

  const denominator = va + vb + vc;
  if (Math.abs(denominator) < 1e-20) {
    const candidates = [
      closestPointOnSegment(point, a, b),
      closestPointOnSegment(point, b, c),
      closestPointOnSegment(point, c, a),
    ];
    candidates[1].bary = [0, candidates[1].bary[0], candidates[1].bary[1]];
    candidates[2].bary = [candidates[2].bary[1], 0, candidates[2].bary[0]];
    let best = candidates[0];
    let bestDistance = dot(sub(point, best.point), sub(point, best.point));
    for (let i = 1; i < candidates.length; i++) {
      const distance = dot(sub(point, candidates[i].point), sub(point, candidates[i].point));
      if (distance < bestDistance) { best = candidates[i]; bestDistance = distance; }
    }
    return best;
  }
  const inverse = 1 / denominator;
  const v = vb * inverse, w = vc * inverse, u = 1 - v - w;
  return { point: [a[0] * u + b[0] * v + c[0] * w, a[1] * u + b[1] * v + c[1] * w, a[2] * u + b[2] * v + c[2] * w], bary: [u, v, w] };
}

function makeTriangles(surface: RuntimeSkinSurface): Triangle[] {
  const triangles: Triangle[] = [];
  let cursor = 0;
  for (const faceSize of surface.faceSizes) {
    const first = surface.faceVerts[cursor];
    for (let i = 1; i + 1 < faceSize; i++) {
      const ia = first, ib = surface.faceVerts[cursor + i], ic = surface.faceVerts[cursor + i + 1];
      const triangle = triangleBounds(pointAt(surface.coords, ia), pointAt(surface.coords, ib), pointAt(surface.coords, ic));
      triangle.a = ia; triangle.b = ib; triangle.c = ic;
      triangles.push(triangle);
    }
    cursor += faceSize;
  }
  return triangles;
}

function nearestTriangle(point: Vec3, node: BvhNode, coords: Float32Array, best: { distance: number; triangle: Triangle | null; bary: [number, number, number] }): void {
  if (distanceSquaredToBounds(point, node) > best.distance) return;
  if (node.triangles) {
    for (const triangle of node.triangles) {
      const closest = closestPointOnTriangle(point, pointAt(coords, triangle.a), pointAt(coords, triangle.b), pointAt(coords, triangle.c));
      const delta = sub(point, closest.point);
      const distance = dot(delta, delta);
      if (distance < best.distance) {
        best.distance = distance;
        best.triangle = triangle;
        best.bary = closest.bary;
      }
    }
    return;
  }
  if (node.left && node.right) {
    const leftDistance = distanceSquaredToBounds(point, node.left);
    const rightDistance = distanceSquaredToBounds(point, node.right);
    if (leftDistance <= rightDistance) {
      nearestTriangle(point, node.left, coords, best);
      nearestTriangle(point, node.right, coords, best);
    } else {
      nearestTriangle(point, node.right, coords, best);
      nearestTriangle(point, node.left, coords, best);
    }
  } else if (node.left) nearestTriangle(point, node.left, coords, best);
  else if (node.right) nearestTriangle(point, node.right, coords, best);
}

export function transferRuntimeSkinWeights(
  parts: RuntimeSkinnablePart[],
  source: RuntimeSkinSource,
): Record<string, number | string> {
  const vertexCount = source.coords.length / 3;
  const influences = source.influencesPerVertex;
  if (!Number.isInteger(vertexCount) || vertexCount < 3 || !Number.isInteger(influences) || influences < 1 || source.skeletonBoneIndices.length !== vertexCount * influences || source.weights.length !== vertexCount * influences)
    throw new Error("Runtime source skin arrays do not match the declared influences per anatomical vertex");
  if (!source.targetBindIndices.length) throw new Error("Runtime output Skin has no bone bindings");
  if (!source.faceSizes.length || source.faceVerts.length !== source.faceSizes.reduce((sum, size) => sum + size, 0) || source.faceSizes.some((size) => size < 3))
    throw new Error("Runtime anatomical skin topology is inconsistent");
  for (const value of source.coords) if (!Number.isFinite(value)) throw new Error("Runtime anatomical skin coordinates contain non-finite values");
  for (const index of source.faceVerts) if (index >= vertexCount) throw new Error("Runtime anatomical skin topology references a missing vertex");
  for (let i = 0; i < source.weights.length; i++) {
    if (!Number.isFinite(source.weights[i]) || source.weights[i] < 0)
      throw new Error("Runtime source skin contains an invalid weight");
  }
  if (source.faceVerts.length !== source.faceSizes.reduce((sum, size) => sum + size, 0) || source.faceSizes.some((size) => size < 3))
    throw new Error("Runtime anatomical skin topology is inconsistent");
  const triangles = makeTriangles(source);
  if (!triangles.length) throw new Error("Runtime skin source contains no triangles");
  const tree = buildBvh(triangles);
  let garmentVertices = 0, maxDistance = 0, totalInfluences = 0, maxInfluences = 0;
  for (const part of parts) {
      const positions = part.mesh.positions;
      const vertexTotal = positions.length / 3;
      if (!Number.isInteger(vertexTotal) || vertexTotal < 1) throw new Error("Runtime garment part has invalid vertex positions");
      const queries = part.skinAt ?? positions;
      if (queries.length !== positions.length)
        throw new Error("Runtime skinAt lookup length does not match garment vertex count");
      const outputJoints = new Uint16Array(vertexTotal * 4);
      const outputWeights = new Float32Array(vertexTotal * 4);
      for (let vertex = 0; vertex < vertexTotal; vertex++) {
        const offset = vertex * 3;
        const query: Vec3 = [queries[offset], queries[offset + 1], queries[offset + 2]];
        if (!query.every(Number.isFinite)) throw new Error("Runtime garment skinAt contains non-finite coordinates");
        const best = { distance: INF, triangle: null as Triangle | null, bary: [1, 0, 0] as [number, number, number] };
        nearestTriangle(query, tree, source.coords, best);
        if (!best.triangle) throw new Error("Could not find an anatomical skin triangle for garment vertex " + vertex);
        const triangle = best.triangle;
        const sourceVertices = [triangle.a, triangle.b, triangle.c];
        const combined = new Map<number, number>();
        for (let corner = 0; corner < 3; corner++) {
          const bodyVertex = sourceVertices[corner];
          const factor = best.bary[corner];
          if (factor <= 0) continue;
          for (let influence = 0; influence < influences; influence++) {
            const sourceOffset = bodyVertex * influences + influence;
            const weight = source.weights[sourceOffset] * factor;
            if (weight <= 1e-5) continue;
            const skeletonBone = source.skeletonBoneIndices[sourceOffset];
            const targetBind = source.targetBindIndices[skeletonBone];
            if (targetBind === undefined || targetBind === 65535)
              throw new Error("Runtime garment skinning cannot map skeleton bone " + skeletonBone + " into the output Skin");
            combined.set(targetBind, (combined.get(targetBind) ?? 0) + weight);
          }
        }
        const strongest = [...combined.entries()].sort((a, b) => b[1] - a[1]).slice(0, 4);
        const total = strongest.reduce((sum, entry) => sum + entry[1], 0);
        if (total <= 1e-8) throw new Error("No deform-bone weights could be transferred for garment vertex " + vertex);
        for (let influence = 0; influence < strongest.length; influence++) {
          outputJoints[vertex * 4 + influence] = strongest[influence][0];
          outputWeights[vertex * 4 + influence] = strongest[influence][1] / total;
        }
        garmentVertices++;
        totalInfluences += strongest.length;
        maxInfluences = Math.max(maxInfluences, strongest.length);
        maxDistance = Math.max(maxDistance, Math.sqrt(best.distance));
      }
    part.mesh.skin = { j: outputJoints, w: outputWeights };
  }
  return {
    sourceTriangleCount: triangles.length,
    garmentVertexCount: garmentVertices,
    maxLookupDistanceAra: maxDistance,
    averageInfluencesPerVertex: totalInfluences / Math.max(1, garmentVertices),
    maxInfluencesPerVertex: maxInfluences,
    method: "nearest anatomical skin triangle; barycentric interpolation; strongest four mapped deform-bone influences normalised",
  };
}
