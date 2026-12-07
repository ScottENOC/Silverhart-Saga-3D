/**
 * In-process entry point for the existing Ara garment geometry implementation.
 *
 * This module deliberately has no Node, filesystem, Blender, or process dependencies.
 * Both the CLI preview pipeline and the shipped-game bridge should call this API;
 * garment geometry remains implemented only in the vendored TypeScript sources.
 */
import { makeBody, type Body } from "./vendor/src/core/garments/body";
import { SWIMWEAR } from "./vendor/src/core/garments/swimwear";
import {
  type GCtx,
  type GPart,
  type GarmentStyle,
} from "./vendor/src/core/garments/kit";
import {
  buildParametricSkirt,
  SKIRT_DEFAULTS,
  type SkirtParams,
} from "./vendor/src/core/garments/skirt_param";
import { PATTERNS, type Pattern, type TexOut } from "./vendor/src/core/garments/textures";
import type { Material } from "./vendor/src/core/mesh";
import { transferRuntimeSkinWeights, type RuntimeSkinSource } from "./runtime-skinning";

export type RuntimeGarmentKind = "skirt" | "bikini_top" | "bikini_bottom" | "bikini";

export interface RuntimeBodySurface {
  schema: 1;
  coordinate_system: "Ara XYZ, decimetres";
  coords: Float32Array;
  normals: Float32Array;
  regions: Uint8Array;
  faceSizes: Uint8Array;
  faceVerts: Uint32Array;
  joints?: Record<string, number[]>;
  jointPositions: Record<string, [number, number, number]>;
  piercingFaceIndices?: number[];
  bodyVariant?: "male" | "female";
  /** Live source-surface weights in skeleton-bone index space, plus the output Skin bind remap. */
  skinSource?: RuntimeSkinSource;
}

export interface RuntimeGarmentOptions {
  kind: RuntimeGarmentKind;
  style?: Partial<GarmentStyle>;
  topStyle?: Partial<GarmentStyle>;
  bottomStyle?: Partial<GarmentStyle>;
  skirt?: Partial<SkirtParams> & { opacity?: number };
  /** Optional texture identifiers; defaults to runtime:// URIs. */
  texturePaths?: (key: string) => { map: string; normalMap: string };
}

export interface RuntimeGarmentPart extends GPart {
  sourceGarment: string;
}

export interface RuntimeGarmentResult {
  parts: RuntimeGarmentPart[];
  /** PNG bytes keyed by the stable pattern/material cache key. */
  textures: Record<string, TexOut>;
  diagnostics: Record<string, unknown>;
  body: Body;
}

const DEFAULT_STYLE: GarmentStyle = {
  pattern: "jersey",
  color: "#09090B",
  color2: "#17171C",
};

function validateBodySurface(surface: RuntimeBodySurface): void {
  if (surface.schema !== 1 || surface.coordinate_system !== "Ara XYZ, decimetres")
    throw new Error("Unsupported runtime Ara body-surface schema or coordinate system");
  const vertexCount = surface.regions.length;
  if (surface.coords.length !== vertexCount * 3 || surface.normals.length !== vertexCount * 3)
    throw new Error("Runtime body-surface coordinate, normal, and region arrays have inconsistent lengths");
  for (const value of surface.coords) {
    if (!Number.isFinite(value)) throw new Error("Runtime body-surface coordinates contain non-finite values");
  }
  for (const value of surface.normals) {
    if (!Number.isFinite(value)) throw new Error("Runtime body-surface normals contain non-finite values");
  }
  if (surface.faceSizes.length === 0 || surface.faceVerts.length !== surface.faceSizes.reduce((sum, size) => sum + size, 0) || surface.faceSizes.some((size) => size < 3))
    throw new Error("Runtime body-surface polygon topology is inconsistent");
  for (const index of surface.faceVerts) {
    if (index >= vertexCount) throw new Error("Runtime body-surface topology references a missing vertex");
  }
  for (const region of surface.regions) {
    if (region !== 255 && region > 9) throw new Error("Runtime body-surface contains an unknown anatomical region");
  }
  const requiredJoints = [
    "upperleg01.L____head", "upperleg01.R____head",
    "neck01____head", "upperarm01.L____head", "upperarm01.R____head",
    "chest.L____tail", "chest.R____tail",
  ];
  for (const name of requiredJoints) {
    const joint = surface.jointPositions?.[name];
    if (!joint || joint.length !== 3 || !joint.every(Number.isFinite))
      throw new Error("Runtime body surface is missing a valid body-derived joint landmark: " + name);
  }
  const regionCounts = new Uint32Array(10);
  for (const region of surface.regions) if (region !== 255) regionCounts[region]++;
  if (!regionCounts[0] || !regionCounts[2])
    throw new Error("Runtime body surface must contain head and torso vertices for Ara fitting");
  const limbJoints: Record<number, string[]> = {
    4: ["upperarm01.L____head", "upperarm01.R____head", "lowerarm01.L____head", "lowerarm01.R____head"],
    5: ["lowerarm01.L____head", "lowerarm01.R____head", "wrist.L____head", "wrist.R____head"],
    6: ["wrist.L____head", "wrist.R____head", "finger3-3.L____head", "finger3-3.R____head"],
    7: ["upperleg01.L____head", "upperleg01.R____head", "lowerleg01.L____head", "lowerleg01.R____head"],
    8: ["lowerleg01.L____head", "lowerleg01.R____head", "foot.L____head", "foot.R____head"],
    9: ["foot.L____head", "foot.R____head", "toe3-1.L____head", "toe3-1.R____head"],
  };
  for (const [regionText, names] of Object.entries(limbJoints)) {
    if (!regionCounts[Number(regionText)]) continue;
    for (const name of names) {
      const joint = surface.jointPositions[name];
      if (!joint || joint.length !== 3 || !joint.every(Number.isFinite))
        throw new Error("Runtime body surface is missing a limb landmark required by its anatomical regions: " + name);
    }
  }
}

function createContext(surface: RuntimeBodySurface, texturePaths?: RuntimeGarmentOptions["texturePaths"]): {
  body: Body;
  context: GCtx;
  textures: Record<string, TexOut>;
  diagnostics: Record<string, unknown>;
} {
  validateBodySurface(surface);
  const body = makeBody(
    surface.coords,
    surface.normals,
    surface.regions,
    surface.joints ?? {},
    surface.faceSizes,
    surface.faceVerts,
    surface.jointPositions,
  );
  const textures: Record<string, TexOut> = {};
  const diagnostics: Record<string, unknown> = {};
  const context: GCtx = {
    body,
    bodyVariant: surface.bodyVariant,
    faceVerts: surface.faceVerts,
    piercingFaces: new Set(surface.piercingFaceIndices ?? []),
    diagnostics,
    layered: { top: false, bottom: false },
    underwear: false,
    outfits: {},
    texture(key, make) {
      if (!textures[key]) textures[key] = make();
      const paths = texturePaths?.(key) ?? {
        map: "runtime://" + encodeURIComponent(key) + "#color",
        normalMap: "runtime://" + encodeURIComponent(key) + "#normal",
      };
      return {
        map: paths.map,
        normalMap: textures[key].normal ? paths.normalMap : undefined,
        alpha: textures[key].alpha,
      };
    },
  };
  return { body, context, textures, diagnostics };
}

/**
 * Execute the approved TypeScript garment builders for a live wearer's body.
 * The returned PolyMesh vertex order and skinAt references are left untouched.
 */
export function buildRuntimeGarment(
  surface: RuntimeBodySurface,
  options: RuntimeGarmentOptions,
): RuntimeGarmentResult {
  const { body, context, textures, diagnostics } = createContext(surface, options.texturePaths);
  const style: GarmentStyle = { ...DEFAULT_STYLE, ...options.style };
  for (const candidate of [style, { ...style, ...options.topStyle }, { ...style, ...options.bottomStyle }]) {
    if (!PATTERNS.includes(candidate.pattern))
      throw new Error("Unsupported runtime garment fabric pattern: " + candidate.pattern);
  }

  let parts: RuntimeGarmentPart[];
  if (options.kind === "skirt") {
    const { opacity = 1, ...skirtOptions } = options.skirt ?? {};
    const p = { ...SKIRT_DEFAULTS, ...skirtOptions };
    const built = buildParametricSkirt(context, p);
    if (!Number.isFinite(opacity) || opacity < 0 || opacity > 1)
      throw new Error("Runtime skirt opacity must be between 0 and 1");
    const material = (name: string, color: string): Material => ({
      name,
      color,
      roughness: 0.82,
      metalness: 0,
      alpha: opacity < 1 ? "blend" : "opaque",
      opacity,
      doubleSided: true,
    });
    parts = [
      {
        mesh: built.mesh,
        material: material("Silverhart skirt fabric", style.color),
        sourceGarment: "silverhart_skirt",
        smooth: true,
        skinAt: built.skinAt,
      },
      {
        mesh: built.waistband,
        material: material("Silverhart skirt waistband", style.color2),
        sourceGarment: "silverhart_skirt_waistband",
        smooth: true,
      },
    ];
  } else {
    const ids = options.kind === "bikini_top"
      ? ["bikini_top"]
      : options.kind === "bikini_bottom"
        ? ["bikini_bottom"]
        : ["bikini_top", "bikini_bottom"];
    parts = [];
    for (const id of ids) {
      const definition = SWIMWEAR.find((item) => item.id === id);
      if (!definition) throw new Error("Pinned Ara source is missing " + id);
      const garmentStyle: GarmentStyle = {
        ...DEFAULT_STYLE,
        ...options.style,
        ...(id === "bikini_top" ? options.topStyle : options.bottomStyle),
      };
      for (const part of definition.build(context, garmentStyle))
        parts.push({ ...part, sourceGarment: id });
    }
  }

  if (!parts.length) throw new Error("Runtime garment builder returned no mesh parts");
  if (surface.skinSource) diagnostics.skinning = transferRuntimeSkinWeights(parts, surface.skinSource);
  for (const [index, part] of parts.entries()) {
    const mesh = part.mesh;
    if (!mesh.positions.length || !mesh.faceSizes.length || !mesh.faceVerts.length)
      throw new Error("Runtime garment builder returned an empty mesh at part " + index);
    if (part.skinAt && part.skinAt.length !== mesh.positions.length)
      throw new Error("Runtime garment skinAt length does not match its mesh at part " + index);
    if (mesh.skin && (mesh.skin.j.length !== mesh.positions.length / 3 * 4 || mesh.skin.w.length !== mesh.skin.j.length))
      throw new Error("Runtime garment skin arrays do not match its vertex count at part " + index);
  }

  return { parts, textures, diagnostics, body };
}
