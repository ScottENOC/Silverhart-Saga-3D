/**
 * Assemble the exact live Ara fitting surface from the wearer's imported
 * MeshInstance3D surfaces. Material selection, bone-region classification,
 * detail-region projection, piercing inclusion and chest landmark estimation
 * mirror export_ara_character_body_surface.py.
 *
 * All positions/normals are already converted by the Godot host into Ara XYZ
 * decimetres and the common model-root coordinate space.
 */
import type { RuntimeBodySurface } from "./runtime-garment-api";
import type { RuntimeSkinSource } from "./runtime-skinning";

export interface RuntimeMeshSurfaceInput {
  meshName: string;
  surfaceName: string;
  materialName: string;
  coords: Float32Array;
  normals: Float32Array;
  faceSizes: Uint8Array;
  faceVerts: Uint32Array;
  /** Skeleton bone indices (the host resolves each source Skin bind first). */
  skeletonBoneIndices?: Uint16Array;
  weights?: Float32Array;
  influencesPerVertex?: number;
}

export interface RuntimeCharacterSurfaceInput {
  surfaces: RuntimeMeshSurfaceInput[];
  skeletonBoneNames: string[];
  /** Skeleton bone index -> bind index in the output Skin. */
  targetBindIndices: Uint16Array;
  jointPositions: Record<string, [number, number, number]>;
  bodyVariant?: "male" | "female";
}

export interface RuntimeBodySurfaceAssembly {
  surface: RuntimeBodySurface;
  anatomyVertexCount: number;
  fittingVertexCount: number;
  piercingFaceCount: number;
  landmarkSource: string;
}

const REGION = {
  head: 0, neck: 1, torso: 2, hips: 3, upperarm: 4,
  lowerarm: 5, hand: 6, upperleg: 7, lowerleg: 8, foot: 9,
} as const;

function regionForBone(name: string): number {
  const n = name.toLowerCase().split(":").pop()!.replace(/_/g, "");
  if (n.startsWith("anatomy")) return REGION.hips;
  if (["hips", "pelvis", "root"].includes(n)) return REGION.hips;
  if (["spine", "chest", "breast", "clavicle"].some((p) => n.startsWith(p))) return REGION.torso;
  if (n.startsWith("neck")) return REGION.neck;
  if (["head", "jaw", "eye"].some((p) => n.startsWith(p))) return REGION.head;
  if (n.includes("forearm") || n.includes("lowerarm")) return REGION.lowerarm;
  if (n.includes("shoulder") || n.includes("upperarm") || n.endsWith("arm") || n.includes("arm.")) return REGION.upperarm;
  if (n.includes("hand") || n.includes("wrist") || n.includes("finger") || ["thumb", "index", "middle", "ring", "pinky"].some((p) => n.includes(p))) return REGION.hand;
  if (n.includes("upperleg") || n.includes("upleg") || n.includes("thigh")) return REGION.upperleg;
  if (n.includes("lowerleg") || n.includes("calf") || n.endsWith("leg")) return REGION.lowerleg;
  if (n.includes("foot") || n.includes("toe")) return REGION.foot;
  return 255;
}

function materialKind(surface: RuntimeMeshSurfaceInput): "anatomy" | "detail" | "piercing" | "other" {
  const material = surface.materialName.toLowerCase().trim().replace(/[_-]+/g, " ");
  const surfaceName = surface.surfaceName.toLowerCase().trim().replace(/[_-]+/g, " ");
  const mesh = surface.meshName.toLowerCase();
  if (mesh.startsWith("piercing") || material.includes("ara piercing") || material === "piercing" || surfaceName.includes("piercing")) return "piercing";
  if (material.includes("skin anatomy") || surfaceName.includes("skin anatomy") || material === "skin" || surfaceName === "skin" || surfaceName === "anatomy") return "anatomy";
  if ((material.includes("skin") && material.includes("detail")) || (surfaceName.includes("skin") && surfaceName.includes("detail")) || surfaceName === "details") return "detail";
  return "other";
}

type Vec3 = [number, number, number];
type KDNode = { index: number; axis: number; left: KDNode | null; right: KDNode | null };

function point(coords: Float32Array, index: number): Vec3 {
  const o = index * 3;
  return [coords[o], coords[o + 1], coords[o + 2]];
}

function buildKDTree(coords: Float32Array, indices: number[]): KDNode | null {
  if (!indices.length) return null;
  const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
  for (const index of indices) {
    const p = point(coords, index);
    for (let axis = 0; axis < 3; axis++) { min[axis] = Math.min(min[axis], p[axis]); max[axis] = Math.max(max[axis], p[axis]); }
  }
  const extent = max.map((value, axis) => value - min[axis]);
  const axis = extent[0] >= extent[1] && extent[0] >= extent[2] ? 0 : extent[1] >= extent[2] ? 1 : 2;
  indices.sort((a, b) => point(coords, a)[axis] - point(coords, b)[axis]);
  const middle = Math.floor(indices.length / 2);
  return {
    index: indices[middle],
    axis,
    left: buildKDTree(coords, indices.slice(0, middle)),
    right: buildKDTree(coords, indices.slice(middle + 1)),
  };
}

function nearestVertex(coords: Float32Array, tree: KDNode, query: Vec3): number {
  let bestIndex = tree.index;
  let bestDistance = Infinity;
  const visit = (node: KDNode | null): void => {
    if (!node) return;
    const candidate = point(coords, node.index);
    const dx = query[0] - candidate[0], dy = query[1] - candidate[1], dz = query[2] - candidate[2];
    const distance = dx * dx + dy * dy + dz * dz;
    if (distance < bestDistance) { bestDistance = distance; bestIndex = node.index; }
    const delta = query[node.axis] - candidate[node.axis];
    const first = delta < 0 ? node.left : node.right;
    const second = delta < 0 ? node.right : node.left;
    visit(first);
    if (delta * delta < bestDistance) visit(second);
  };
  visit(tree);
  return bestIndex;
}

function validateMeshSurface(surface: RuntimeMeshSurfaceInput): number {
  const vertexCount = surface.coords.length / 3;
  if (!Number.isInteger(vertexCount) || surface.normals.length !== surface.coords.length)
    throw new Error("Live Ara mesh surface has inconsistent coordinate/normal arrays: " + surface.meshName);
  if (surface.faceVerts.length !== surface.faceSizes.reduce((sum, size) => sum + size, 0) || surface.faceSizes.some((size) => size < 3 || size > 255))
    throw new Error("Live Ara mesh surface has invalid polygon topology: " + surface.meshName);
  for (const value of surface.coords) if (!Number.isFinite(value)) throw new Error("Live Ara mesh surface has non-finite coordinates: " + surface.meshName);
  for (const index of surface.faceVerts) if (index >= vertexCount) throw new Error("Live Ara mesh surface references a missing vertex: " + surface.meshName);
  return vertexCount;
}

function appendSurface(
  input: RuntimeMeshSurfaceInput,
  regionsForVertices: Uint8Array,
  coords: number[],
  normals: number[],
  regions: number[],
  faceSizes: number[],
  faceVerts: number[],
): void {
  const offset = coords.length / 3;
  for (const value of input.coords) coords.push(value);
  for (const value of input.normals) normals.push(value);
  for (const region of regionsForVertices) regions.push(region);
  for (const size of input.faceSizes) faceSizes.push(size);
  for (const index of input.faceVerts) faceVerts.push(index + offset);
}

function weightedRegions(surface: RuntimeMeshSurfaceInput, skeletonBoneNames: string[], influences: number): Uint8Array {
  const vertexCount = surface.coords.length / 3;
  if (!surface.skeletonBoneIndices || !surface.weights || surface.influencesPerVertex !== influences ||
      surface.skeletonBoneIndices.length !== vertexCount * influences || surface.weights.length !== vertexCount * influences)
    throw new Error("Anatomical Ara skin surface is missing compatible skin weights: " + surface.meshName);
  const regions = new Uint8Array(vertexCount);
  regions.fill(255);
  for (let vertex = 0; vertex < vertexCount; vertex++) {
    let bestWeight = 0, bestRegion = 255;
    for (let influence = 0; influence < influences; influence++) {
      const offset = vertex * influences + influence;
      const weight = surface.weights[offset];
      if (weight <= bestWeight || !Number.isFinite(weight)) continue;
      const boneName = skeletonBoneNames[surface.skeletonBoneIndices[offset]];
      if (!boneName) continue;
      const region = regionForBone(boneName);
      if (region !== 255) { bestWeight = weight; bestRegion = region; }
    }
    regions[vertex] = bestRegion;
  }
  return regions;
}

function estimateChestAnchor(
  coords: Float32Array,
  regions: Uint8Array,
  joints: Record<string, Vec3>,
  side: number,
): Vec3 {
  const hipY = (joints["upperleg01.L____head"][1] + joints["upperleg01.R____head"][1]) * 0.5;
  const neckY = joints["neck01____head"][1];
  const shoulderX = (Math.abs(joints["upperarm01.L____head"][0]) + Math.abs(joints["upperarm01.R____head"][0])) * 0.5;
  const targetY = hipY + (neckY - hipY) * 0.62;
  let candidates: number[] = [];
  for (let i = 0; i < regions.length; i++) {
    const p = point(coords, i);
    if (regions[i] === REGION.torso && p[0] * side > shoulderX * 0.12 && Math.abs(p[0]) < shoulderX * 0.78 && Math.abs(p[1] - targetY) < 0.8)
      candidates.push(i);
  }
  if (!candidates.length) {
    for (let i = 0; i < regions.length; i++) if (regions[i] === REGION.torso && point(coords, i)[0] * side > 0) candidates.push(i);
  }
  if (!candidates.length) throw new Error("Could not estimate a chest fitting landmark from the live anatomical skin");
  let best = candidates[0];
  for (const candidate of candidates) if (coords[candidate * 3 + 2] > coords[best * 3 + 2]) best = candidate;
  return point(coords, best);
}

function mean(points: Vec3[]): Vec3 {
  if (!points.length) throw new Error("Cannot average an empty chest landmark point set");
  const total: Vec3 = [0, 0, 0];
  for (const p of points) { total[0] += p[0]; total[1] += p[1]; total[2] += p[2]; }
  return [total[0] / points.length, total[1] / points.length, total[2] / points.length];
}

export function assembleRuntimeBodySurface(input: RuntimeCharacterSurfaceInput): RuntimeBodySurfaceAssembly {
  const anatomy = input.surfaces.filter((s) => materialKind(s) === "anatomy");
  const details = input.surfaces.filter((s) => materialKind(s) === "detail");
  const piercings = input.surfaces.filter((s) => materialKind(s) === "piercing");
  if (!anatomy.length) throw new Error("Live Ara character has no Skin_Anatomy surface");

  const anatomyInfluences = Math.max(...anatomy.map((s) => s.influencesPerVertex ?? 0));
  if (!Number.isInteger(anatomyInfluences) || anatomyInfluences < 1)
    throw new Error("Live Ara anatomical surfaces have no usable skin influences");

  const anatomyCoords: number[] = [], anatomyNormals: number[] = [], anatomyRegions: number[] = [];
  const anatomyFaceSizes: number[] = [], anatomyFaceVerts: number[] = [];
  const anatomyBoneIndices: number[] = [], anatomyWeights: number[] = [];
  for (const surface of anatomy) {
    const vertexCount = validateMeshSurface(surface);
    const vertexRegions = weightedRegions(surface, input.skeletonBoneNames, surface.influencesPerVertex!);
    appendSurface(surface, vertexRegions, anatomyCoords, anatomyNormals, anatomyRegions, anatomyFaceSizes, anatomyFaceVerts);
    for (let vertex = 0; vertex < vertexCount; vertex++) {
      const sourceInfluences = surface.influencesPerVertex!;
      for (let i = 0; i < anatomyInfluences; i++) {
        const offset = vertex * sourceInfluences + i;
        anatomyBoneIndices.push(i < sourceInfluences ? surface.skeletonBoneIndices![offset] : 0);
        anatomyWeights.push(i < sourceInfluences ? surface.weights![offset] : 0);
      }
    }
  }
  const anatomyCoordArray = Float32Array.from(anatomyCoords);
  const anatomyRegionArray = Uint8Array.from(anatomyRegions);
  const anatomyVertexCount = anatomyRegionArray.length;
  const unknown = anatomyRegionArray.reduce((count, region) => count + (region === 255 ? 1 : 0), 0);
  if (unknown / Math.max(1, anatomyVertexCount) > 0.08)
    throw new Error("Too many live anatomical skin vertices lack semantic bone regions: " + unknown + "/" + anatomyVertexCount);
  const tree = buildKDTree(anatomyCoordArray, Array.from({ length: anatomyVertexCount }, (_, i) => i));
  if (!tree) throw new Error("Live Ara anatomical skin surface is empty");

  const coords = [...anatomyCoords], normals = [...anatomyNormals], regions = [...anatomyRegions];
  const faceSizes = [...anatomyFaceSizes], faceVerts = [...anatomyFaceVerts];
  const piercingFaceIndices: number[] = [];
  const leftNipplePoints: Vec3[] = [], rightNipplePoints: Vec3[] = [];
  for (const surface of [...details, ...piercings]) {
    validateMeshSurface(surface);
    const vertexRegions = new Uint8Array(surface.coords.length / 3);
    const name = surface.meshName.toLowerCase();
    const nipple = name.includes("nipple");
    if (nipple) vertexRegions.fill(REGION.torso);
    else {
      for (let vertex = 0; vertex < vertexRegions.length; vertex++)
        vertexRegions[vertex] = anatomyRegionArray[nearestVertex(anatomyCoordArray, tree, point(surface.coords, vertex))];
    }
    if (materialKind(surface) === "piercing") piercingFaceIndices.push(...Array.from({ length: surface.faceSizes.length }, (_, i) => faceSizes.length + i));
    appendSurface(surface, vertexRegions, coords, normals, regions, faceSizes, faceVerts);
    if (nipple && name.includes("bar")) {
      const points = Array.from({ length: surface.coords.length / 3 }, (_, i) => point(surface.coords, i));
      if (name.includes("_l_") || name.includes("left")) leftNipplePoints.push(...points);
      if (name.includes("_r_") || name.includes("right")) rightNipplePoints.push(...points);
    }
  }

  const jointPositions: Record<string, Vec3> = { ...input.jointPositions };
  jointPositions["chest.L____tail"] = jointPositions["chest.L____tail"] ?? (leftNipplePoints.length ? mean(leftNipplePoints) : estimateChestAnchor(anatomyCoordArray, anatomyRegionArray, jointPositions, 1));
  jointPositions["chest.R____tail"] = jointPositions["chest.R____tail"] ?? (rightNipplePoints.length ? mean(rightNipplePoints) : estimateChestAnchor(anatomyCoordArray, anatomyRegionArray, jointPositions, -1));

  const surface: RuntimeBodySurface = {
    schema: 1,
    coordinate_system: "Ara XYZ, decimetres",
    coords: Float32Array.from(coords),
    normals: Float32Array.from(normals),
    regions: Uint8Array.from(regions),
    faceSizes: Uint8Array.from(faceSizes),
    faceVerts: Uint32Array.from(faceVerts),
    jointPositions,
    piercingFaceIndices,
    bodyVariant: input.bodyVariant,
    skinSource: {
      coords: anatomyCoordArray,
      faceSizes: Uint8Array.from(anatomyFaceSizes),
      faceVerts: Uint32Array.from(anatomyFaceVerts),
      influencesPerVertex: anatomyInfluences,
      skeletonBoneIndices: Uint16Array.from(anatomyBoneIndices),
      weights: Float32Array.from(anatomyWeights),
      targetBindIndices: input.targetBindIndices,
    },
  };
  return {
    surface,
    anatomyVertexCount,
    fittingVertexCount: surface.regions.length,
    piercingFaceCount: piercingFaceIndices.length,
    landmarkSource: leftNipplePoints.length || rightNipplePoints.length ? "live nipple-piercing geometry" : "live anatomical skin estimate",
  };
}
