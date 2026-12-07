import assert from "node:assert/strict";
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

assert.throws(
  () => buildRuntimeGarment(surface({ regions: new Uint8Array([0]) }), { kind: "skirt" }),
  /coordinate, normal, and region arrays have inconsistent lengths/,
);

assert.throws(
  () => buildRuntimeGarment(surface({ coordinate_system: "metres" as RuntimeBodySurface["coordinate_system"] }), { kind: "skirt" }),
  /Unsupported runtime Ara body-surface schema or coordinate system/,
);

assert.throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array(),
    faceVerts: new Uint32Array(),
  }), { kind: "skirt" }),
  /polygon topology is inconsistent/,
);

assert.throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([10]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([0, 0, 0]),
  }), { kind: "skirt" }),
  /unknown anatomical region/,
);

assert.throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([0, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([1, 1, 1]),
  }), { kind: "skirt" }),
  /references a missing vertex/,
);

assert.throws(
  () => buildRuntimeGarment(surface({
    coords: new Float32Array([Number.NaN, 0, 0]),
    normals: new Float32Array([0, 1, 0]),
    regions: new Uint8Array([0]),
    faceSizes: new Uint8Array([3]),
    faceVerts: new Uint32Array([0, 0, 0]),
  }), { kind: "skirt" }),
  /coordinates contain non-finite values/,
);

assert.throws(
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

console.log("ARA_RUNTIME_GARMENT_API_VALIDATION_OK");
