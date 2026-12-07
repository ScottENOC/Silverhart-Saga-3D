import { deepEqual, ok, throws } from "node:assert/strict";
import { transferRuntimeSkinWeights, type RuntimeSkinnablePart } from "./runtime-skinning.ts";
import { assembleRuntimeBodySurface } from "./runtime-body-surface.ts";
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
    jointPositions: {
      "upperleg01.L____head": [0, 0, 0],
      "upperleg01.R____head": [0, 0, 0],
      "neck01____head": [0, 2, 0],
      "upperarm01.L____head": [1, 1, 0],
      "upperarm01.R____head": [-1, 1, 0],
    },
  }), { kind: "skirt" }),
  /missing a valid body-derived joint landmark: chest.L____tail/,
);


const skinPart: RuntimeSkinnablePart = {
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
ok(String(skinDiagnostics.method).includes("barycentric interpolation"));

console.log("ARA_RUNTIME_SKIN_TRANSFER_OK");

const assembled = assembleRuntimeBodySurface({
  skeletonBoneNames: ["Spine", "LeftArm", "Head"],
  targetBindIndices: new Uint16Array([0, 1, 2]),
  jointPositions: {
    "upperleg01.L____head": [0, 0, 0],
    "upperleg01.R____head": [0, 0, 0],
    "neck01____head": [0, 2, 0],
    "upperarm01.L____head": [1, 1, 0],
    "upperarm01.R____head": [-1, 1, 0],
    "chest.R____tail": [-0.4, 0.6, 0.5],
  },
  bodyVariant: "female",
  surfaces: [
    {
      meshName: "Body",
      surfaceName: "Anatomy",
      materialName: "Skin_Anatomy",
      coords: new Float32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]),
      normals: new Float32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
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
    },
    {
      meshName: "SkinDetails",
      surfaceName: "Details",
      materialName: "Skin Details",
      coords: new Float32Array([0.01, 0, 0, 0.02, 0, 0, 0.03, 0, 0]),
      normals: new Float32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
      faceSizes: new Uint8Array([3]),
      faceVerts: new Uint32Array([0, 1, 2]),
    },
    {
      meshName: "Piercing_Nipple_L_Bar",
      surfaceName: "Piercing",
      materialName: "ara_piercing_silver",
      coords: new Float32Array([0.4, 0.5, 0.3, 0.6, 0.5, 0.3, 0.5, 0.6, 0.3]),
      normals: new Float32Array([0, 0, 1, 0, 0, 1, 0, 0, 1]),
      faceSizes: new Uint8Array([3]),
      faceVerts: new Uint32Array([0, 1, 2]),
    },
  ],
});
deepEqual(Array.from(assembled.surface.regions.slice(0, 3)), [2, 4, 0]);
deepEqual(Array.from(assembled.surface.regions.slice(3, 6)), [2, 2, 2]);
deepEqual(Array.from(assembled.surface.regions.slice(6, 9)), [2, 2, 2]);
deepEqual(Array.from(assembled.surface.piercingFaceIndices ?? []), [2]);
const leftChest = assembled.surface.jointPositions["chest.L____tail"];
ok(Math.abs(leftChest[0] - 0.5) < 1e-6);
ok(Math.abs(leftChest[1] - 0.5333333) < 1e-6);
ok(Math.abs(leftChest[2] - 0.3) < 1e-6);
ok(assembled.surface.skinSource);


console.log("ARA_RUNTIME_GARMENT_API_VALIDATION_OK");
