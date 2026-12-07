import { deepEqual, ok, throws } from "node:assert/strict";
import { transferRuntimeSkinWeights } from "./runtime-skinning.ts";
import { buildRuntimeGarment, type RuntimeBodySurface } from "./runtime-garment-api.ts";

const landmarks: Record<string, [number, number, number]> = {
  "chest.L____tail": [1, 1, 1],
  "chest.R____tail": [-1, 1, 1],
};

function surface(overrides: Partial<RuntimeBodySurface> = {}): RuntimeBodySurface {
  return {
    schema: 1,
    coordinate_system: "Ara XYZ, decimetres",
    coords: new Float32Array(),
    normals: new Float32Array(),
    regions: new Uint8Array(),
    faceSizes: new Uint8Array(),
    faceVerts: new Uint32Array(),
    joints: {},
    jointPositions: landmarks,
    ...overrides,
  };
}

throws(
  () => buildRuntimeGarment(surface({ regions: new Uint8Array([0]) }), { kind: "skirt" }),
  /coordinate, normal, and region arrays have inconsistent lengths/,
);

throws(
  () => buildRuntimeGarment(surface({ coordinate_system: "metres" as RuntimeBodySurface["coordinate_system"] }), { kind: "skirt" }),
  /Unsupported runtime Ara body-surface schema or coordinate system/,
);

throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array(),
    faceVerts: new Uint32Array(),
  }), { kind: "skirt" }),
  /polygon topology is inconsistent/,
);

throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([10]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([0, 0, 0]),
  }), { kind: "skirt" }),
  /unknown anatomical region/,
);

throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([1, 1, 1]),
  }), { kind: "skirt" }),
  /references a missing vertex/,
);

throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([Number.NaN, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([0, 0, 0]),
  }), { kind: "skirt" }),
  /coordinates contain non-finite values/,
);

throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([0, 0, 0]),
    jointPositions: {},
  }), { kind: "skirt" }),
  /missing body-derived chest fitting landmarks/,
);


const skinPart = {
  mesh: { positions: new Float32Array([0.25, 0.25, 0]) },
  skinAt: new Float32Array([0.25, 0.25, 0]),
};
const skinDiagnostics = transferRuntimeSkinWeights(
  [skinPart],
  {
    coords: new Float32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([0, 1, 2]),
    influencesPerVertex: 4,
    skeletonBoneIndices: new Uint16Array([
      0, 0, 0, 0,
      1, 1, 1, 1,
      2, 2, 2, 2,
    ]),
    weights: new Float32Array([
      1, 0, 0, 0,
      1, 0, 0, 0,
      1, 0, 0, 0,
    ]),
    targetBindIndices: new Uint16Array([3, 1, 2]),
  },
);
if (!skinPart.mesh.skin) throw new Error("Runtime skin transfer did not assign mesh skin arrays");
deepEqual(Array.from(skinPart.mesh.skin.j), [3, 1, 2, 0]);
ok(Math.abs(skinPart.mesh.skin.w[0] - 0.5) < 1e-6);
ok(Math.abs(skinPart.mesh.skin.w[1] - 0.25) < 1e-6);
ok(Math.abs(skinPart.mesh.skin.w[2] - 0.25) < 1e-6);
ok(Math.abs(skinPart.mesh.skin.w[0] + skinPart.mesh.skin.w[1] + skinPart.mesh.skin.w[2] - 1) < 1e-6);
ok(skinDiagnostics.method.includes("barycentric interpolation"));

console.log("ARA_RUNTIME_SKIN_TRANSFER_OK");

console.log("ARA_RUNTIME_GARMENT_API_VALIDATION_OK");
