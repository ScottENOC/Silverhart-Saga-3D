#!/usr/bin/env node
/**
 * Run the vendored Ara garment builder against any accepted character body
 * surface exported by export_ara_character_body_surface.py. The body geometry
 * and piercings are wearer-specific; no proxy body is substituted.
 */
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { gunzipSync } from "node:zlib";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { makeBody } from "./vendor/src/core/garments/body.ts";
import { SWIMWEAR } from "./vendor/src/core/garments/swimwear.ts";
import { buildSilverhartSkirt } from "./vendor/src/core/garments/skirt.ts";
import { buildParametricSkirt, type SkirtSlit } from "./vendor/src/core/garments/skirt_param.ts";
import { PATTERNS, type Pattern } from "./vendor/src/core/garments/textures.ts";
import type { GCtx, GarmentStyle, GPart } from "./vendor/src/core/garments/kit.ts";

const root = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
function arg(name: string, fallback?: string): string {
  const i = args.indexOf(name);
  if (i < 0) { if (fallback !== undefined) return fallback; throw new Error("Missing " + name); }
  return args[i + 1];
}
const profilePath = resolve(arg("--profile", join(root, "../../character-preview/wren-ara.json")));
const surfacePath = resolve(arg("--body-surface"));
const outDir = resolve(arg("--out", join(root, "build/ara-garments")));
const selectedPattern = arg("--material", "jersey") as Pattern;
const selectedColour = arg("--color", "#09090B");
const selectedAccent = arg("--accent", "#17171C");
const openworkArg = args.includes("--openwork") ? arg("--openwork") as "lace" | "fishnet" : undefined;
const openwork = openworkArg ?? (selectedPattern === "fishnet" ? "fishnet" : undefined);
const gussetPattern = args.includes("--gusset-material") ? arg("--gusset-material") as Pattern : undefined;
const bottomCut = args.includes("--bottom-cut") ? arg("--bottom-cut") as "brief" | "string" : undefined;
const onlyBottom = args.includes("--only-bottom");
const debugColors = args.includes("--debug-colors");
const noGusset = args.includes("--no-gusset");
const slider = (flag: string): number | undefined => (args.includes(flag) ? Number(arg(flag)) : undefined);
const rise = slider("--rise"), frontCoverage = slider("--front-coverage"), backCoverage = slider("--back-coverage"), legCut = slider("--leg-cut"), fabricTension = slider("--fabric-tension");
const onlyTop = args.includes("--only-top");
const garmentKind = arg("--garment", "bikini");
const skirtLengthCm = Number(arg("--skirt-length-cm", "45"));
const skirtNumber = (flag: string, fallback: number): number => args.includes(flag) ? Number(arg(flag)) : fallback;
const skirtTop = skirtNumber("--skirt-top", 0.5);
const skirtHemWidthRatio = skirtNumber("--skirt-hem-width-ratio", 1.12);
const skirtHemDepth = skirtNumber("--skirt-hem-depth-ratio", 0.9);
const skirtFlareStart = skirtNumber("--skirt-flare-start", 0.25);
const skirtFlareCurve = skirtNumber("--skirt-flare-curve", 1.2);
const skirtEase = skirtNumber("--skirt-ease-cm", 0.6);
const skirtLooseness = skirtNumber("--skirt-looseness", 0.7);
const skirtOpacity = skirtNumber("--opacity", 1);
const skirtOver = args.includes("--skirt-over") ? arg("--skirt-over") : "briefs";
const skirtSlitWidth = skirtNumber("--skirt-slit-width-cm", 8);
const slitFlags: [string, number][] = [["--skirt-slit-left", 90], ["--skirt-slit-right", -90], ["--skirt-slit-front", 0], ["--skirt-slit-back", 180]];
const skirtSlits: SkirtSlit[] = slitFlags.filter(([flag]) => args.includes(flag)).map(([flag, angleDeg]) => ({angleDeg, heightCm:Number(arg(flag)), widthCm:skirtSlitWidth}));
const skirtProfile = args.includes("--skirt-profile") ? arg("--skirt-profile").split(",").map(pair => pair.split(":").map(Number) as [number,number]).filter(pair => pair.length===2 && pair.every(Number.isFinite)) : undefined;
if (!["bikini", "skirt"].includes(garmentKind)) throw new Error("Unsupported garment family: " + garmentKind);
if (!Number.isFinite(skirtOpacity) || skirtOpacity < 0 || skirtOpacity > 1) throw new Error("--opacity must be between 0 and 1");
if (!Number.isFinite(skirtLengthCm) || skirtLengthCm < 8 || skirtLengthCm > 120) throw new Error("--skirt-length-cm must be between 8 and 120");
if (!["briefs","none"].includes(skirtOver)) throw new Error("--skirt-over must be briefs or none");
for (const [flag, value] of [["--skirt-top",skirtTop],["--skirt-hem-width-ratio",skirtHemWidthRatio],["--skirt-hem-depth-ratio",skirtHemDepth],["--skirt-flare-start",skirtFlareStart],["--skirt-flare-curve",skirtFlareCurve],["--skirt-ease-cm",skirtEase],["--skirt-looseness",skirtLooseness]] as const) if (!Number.isFinite(value)) throw new Error(flag+" must be finite");
if ((onlyBottom || onlyTop) && garmentKind !== "bikini") throw new Error("--only-top/--only-bottom are only valid for bikini generation");
if (onlyBottom && onlyTop) throw new Error("--only-top and --only-bottom cannot be combined");
if (openwork && !["lace", "fishnet"].includes(openwork)) throw new Error("Unsupported openwork type: " + openwork);
if (gussetPattern && !PATTERNS.includes(gussetPattern)) throw new Error("Unsupported gusset material: " + gussetPattern);
if (bottomCut && !["brief", "string"].includes(bottomCut)) throw new Error("Unsupported bikini bottom cut: " + bottomCut);
for (const [name, value] of [["rise", rise], ["front-coverage", frontCoverage], ["back-coverage", backCoverage], ["leg-cut", legCut], ["fabric-tension", fabricTension]] as const) {
  if (value !== undefined && (!Number.isFinite(value) || value < 0 || value > 1)) throw new Error("--" + name + " must be between 0 and 1");
}
if (!PATTERNS.includes(selectedPattern)) throw new Error("Unsupported fabric material: " + selectedPattern);
mkdirSync(outDir, { recursive: true });
const profile = JSON.parse(readFileSync(profilePath, "utf8"));
if (profile.kind !== "ara-character" || typeof profile.params?.name !== "string") throw new Error("Expected an Ara character profile");
const characterName = profile.params.name;
const characterKey = arg("--character-key", characterName.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, ""));
if (!/^[a-z0-9][a-z0-9-]*$/.test(characterKey)) throw new Error("Invalid --character-key: " + characterKey);
const surface = JSON.parse(gunzipSync(readFileSync(surfacePath)).toString("utf8"));
if (surface.schema !== 1 || surface.coordinate_system !== "Ara XYZ, decimetres") throw new Error("Unsupported Ara character body surface schema");
if (!surface.jointPositions?.["chest.L____tail"] || !surface.jointPositions?.["chest.R____tail"])
  throw new Error("Accepted body surface is missing body-derived chest fitting landmarks");

const coords = Float32Array.from(surface.coords);
const normals = Float32Array.from(surface.normals);
const regions = Uint8Array.from(surface.regions);
const faceSizes = Uint8Array.from(surface.faceSizes);
const faceVerts = Uint32Array.from(surface.faceVerts);
if (coords.length / 3 !== regions.length || coords.length !== normals.length)
  throw new Error("Character body surface vertex arrays have inconsistent lengths");
if (faceSizes.length !== surface.faceCount || faceVerts.length !== faceSizes.reduce((a: number, b: number) => a + b, 0))
  throw new Error("Character body surface polygon topology is inconsistent");
const body = makeBody(coords, normals, regions, {}, faceSizes, faceVerts, surface.jointPositions);

const generatedTextures = new Map<string, { alpha: boolean }>();
const diagnostics: Record<string, unknown> = {};
const g: GCtx = {
  body, bodyVariant: Number(profile.params.gender) === 1 ? "male" : "female", faceVerts: body.faceVerts, piercingFaces: new Set<number>(surface.piercingFaceIndices ?? []),
  diagnostics, layered: { top: false, bottom: false }, underwear: false, outfits: {},
  texture(key, make) {
    const existing = generatedTextures.get(key);
    if (existing) return { map: key + ".png", alpha: existing.alpha };
    const tex = make();
    generatedTextures.set(key, { alpha: tex.alpha });
    writeFileSync(join(outDir, key + ".png"), tex.color);
    if (tex.normal) writeFileSync(join(outDir, key + "_n.png"), tex.normal);
    return { map: key + ".png", normalMap: tex.normal ? key + "_n.png" : undefined, alpha: tex.alpha };
  },
};
const topStyle: GarmentStyle = { pattern: selectedPattern, color: selectedColour, color2: selectedAccent, openwork, debugColors };
const bottomStyle: GarmentStyle = { pattern: selectedPattern, color: selectedColour, color2: selectedAccent, openwork, gussetPattern, bottomCut, debugColors, noGusset, rise, frontCoverage, backCoverage, legCut, fabricTension };
const bottomDef = SWIMWEAR.find(x => x.id === "bikini_bottom");
const topDef = SWIMWEAR.find(x => x.id === "bikini_top");
if (!bottomDef || !topDef) throw new Error("Pinned Ara source is missing bikini_top or bikini_bottom");
let parts: any[];
try {
  parts = garmentKind === "skirt"
    ? (() => {
        const built = buildParametricSkirt(g, {top:skirtTop,lengthCm:skirtLengthCm,hemWidthRatio:skirtHemWidthRatio,hemDepthRatio:skirtHemDepth,flareStart:skirtFlareStart,flareCurve:skirtFlareCurve,easeCm:skirtEase,looseness:skirtLooseness,topEaseCm:skirtOver==="none"?0.2:0.6,profile:skirtProfile,slits:skirtSlits});
        return [
          { mesh: built.mesh, material: { name: "Silverhart skirt fabric", color: selectedColour, roughness: 0.82, metalness: 0, alpha: skirtOpacity < 1 ? "blend" : "opaque", opacity: skirtOpacity, doubleSided: true }, sourceGarment: "silverhart_skirt", hides: undefined, smooth: true, skinAt: built.skinAt },
          { mesh: built.waistband, material: { name: "Silverhart skirt waistband", color: selectedAccent, roughness: 0.82, metalness: 0, alpha: skirtOpacity < 1 ? "blend" : "opaque", opacity: skirtOpacity, doubleSided: true }, sourceGarment: "silverhart_skirt_waistband", hides: undefined, smooth: true },
        ];
      })()
    : onlyTop
      ? topDef.build(g, topStyle).map((p: GPart) => ({ ...p, sourceGarment: "bikini_top" }))
      : onlyBottom
        ? bottomDef.build(g, bottomStyle).map((p: GPart) => ({ ...p, sourceGarment: "bikini_bottom" }))
        : [
          ...topDef.build(g, topStyle).map((p: GPart) => ({ ...p, sourceGarment: "bikini_top" })),
          ...bottomDef.build(g, bottomStyle).map((p: GPart) => ({ ...p, sourceGarment: "bikini_bottom" })),
        ];
} catch (error) {
  // Preserve the exact fitting diagnostics even when a garment fails before OBJ export.
  writeFileSync(join(outDir, "failure-diagnostics.json"), JSON.stringify({
    schema: 1,
    characterKey,
    characterName,
    garmentKind,
    skirtLengthCm: garmentKind === "skirt" ? skirtLengthCm : null,
    coordinateSystem: "Ara XYZ, decimetres",
    bodySurfaceSha256: surface.source_sha256,
    bodyVertexCount: surface.totalSurfaceVertexCount,
    diagnostics,
    error: error instanceof Error ? error.message : String(error),
  }, null, 2) + "\n");
  throw error;
}
if (parts.length < (garmentKind === "skirt" ? 2 : (onlyTop || onlyBottom ? 1 : 3))) throw new Error("Garment builder returned too few parts");
const materials = new Map<string, any>();
const outputStem = garmentKind === "skirt" ? characterKey + "_Silverhart_Skirt_" + String(skirtLengthCm).replace(".", "p") + "cm" : onlyTop ? characterKey + "_Ara_Bikini_Top" : onlyBottom ? characterKey + (bottomCut === "brief" ? "_Ara_Traditional_Briefs" : "_Ara_Bikini_Bottom") : characterKey + "_Ara_Bikini";
const obj: string[] = ["# Ara 3D Gen garment source fitted to accepted " + characterName + " surface", "mtllib " + outputStem + ".mtl"];
const mtl: string[] = [];
let vertexOffset = 0, uvOffset = 0;
const partReport: any[] = [];
const fitParts: any[] = [];
for (let pi = 0; pi < parts.length; pi++) {
  const part: any = parts[pi], mesh = part.mesh, mat = part.material;
  const fitStart = vertexOffset;
  const skinAt = part.skinAt ? Float32Array.from(part.skinAt) : Float32Array.from(mesh.positions);
  if (skinAt.length !== mesh.positions.length) throw new Error("Garment skinAt array does not match its mesh vertex count: " + part.sourceGarment);
  if (!mesh?.positions?.length || !mesh.faceSizes?.length || !mesh.faceVerts?.length) throw new Error("Ara produced an empty garment mesh at part " + pi);
  const materialName = String(mat.name || "AraGarment").replace(/[^A-Za-z0-9_]/g, "_") + "_" + pi;
  obj.push("o " + part.sourceGarment + "_" + pi, "usemtl " + materialName);
  for (let i = 0; i < mesh.positions.length; i += 3)
    obj.push("v " + (mesh.positions[i] * 0.1) + " " + (mesh.positions[i + 1] * 0.1) + " " + (mesh.positions[i + 2] * 0.1));
  for (let i = 0; i < mesh.uvs.length; i += 2) obj.push("vt " + mesh.uvs[i] + " " + (1 - mesh.uvs[i + 1]));
  let corner = 0;
  for (const size of mesh.faceSizes) {
    const face: string[] = [];
    for (let k = 0; k < size; k++) {
      const vi = vertexOffset + mesh.faceVerts[corner + k] + 1;
      const ti = uvOffset + (mesh.faceUVs?.[corner + k] ?? 0) + 1;
      face.push(vi + "/" + ti);
    }
    obj.push("f " + face.join(" "));
    corner += size;
  }
  vertexOffset += mesh.positions.length / 3;
  uvOffset += mesh.uvs.length / 2;
  if (!materials.has(materialName)) {
    materials.set(materialName, mat);
    const colour = String(mat.color ?? "#ffffff").replace("#", "");
    const rgb = [0,2,4].map(i => parseInt(colour.slice(i,i+2),16)/255);
    mtl.push("newmtl " + materialName, "Kd " + rgb.join(" "), "Pr " + Number(mat.roughness ?? 0.4), "Pm " + Number(mat.metalness ?? 0.5), "d " + (mat.opacity ?? 1));
    if (mat.map) mtl.push("map_Kd " + mat.map);
    if (mat.normalMap) mtl.push("map_Bump " + mat.normalMap);
    mtl.push("");
  }
  fitParts.push({ garment: part.sourceGarment, part: pi, vertexStart: fitStart, vertexCount: mesh.positions.length / 3, skinAt: Array.from(skinAt) });
  partReport.push({ garment: part.sourceGarment, part: pi, material: String(mat.name || "AraGarment"), vertices: mesh.positions.length / 3, faces: mesh.faceSizes.length, hasSkinHideMask: !!part.hides });
}
writeFileSync(join(outDir, outputStem + ".obj"), obj.join("\n") + "\n");
writeFileSync(join(outDir, outputStem + ".mtl"), mtl.join("\n") + "\n");
writeFileSync(join(outDir, "fit-data.json"), JSON.stringify({ schema: 1, characterName, characterKey, coordinateSystem: "Ara XYZ, decimetres", bodySurfaceSha256: surface.source_sha256, totalGarmentVertices: vertexOffset, parts: fitParts }, null, 2) + "\n");
const report = {
  schema: 2,
  generator: "Silverhart vendored Ara garment builder",
  characterKey,
  outputKind: garmentKind === "skirt" ? "silverhart_skirt" : onlyTop ? "bikini_top_only" : onlyBottom ? (bottomCut === "brief" ? "traditional_briefs_only" : "bikini_bottom_only") : "bikini_set",
  skirtLengthCm: garmentKind === "skirt" ? skirtLengthCm : null,
  sourceCommit: "b60b5bece6d383d2cbb7067fd50e7c8e68b5a395",
  characterName,
  bodySource: "accepted " + characterName + " GLB geometry",
  bodySurfaceSha256: surface.source_sha256,
  skinObjects: surface.skinObjects,
  includedPiercingObjects: surface.piercingObjects,
  piercingLandmarks: surface.piercingLandmarks,
  bodyVertexCount: surface.totalSurfaceVertexCount,
  skinVertexCount: surface.skinVertexCount,
  bodyFaceCount: surface.faceCount,
  unknownSkinRegionVertexCount: surface.unknownSkinRegionVertexCount,
  garmentPartCount: parts.length,
  garments: partReport,
  textures: [...generatedTextures.keys()],
  selectedMaterial: selectedPattern,
  selectedColour,
  selectedAccent,
  openwork: openwork ?? null,
  gussetPattern: gussetPattern ?? null,
  bottomCut: bottomCut ?? 'string',
  diagnostics,
  bodySkinPreserved: true,
  piercingGeometryUsedDuringGeneration: (surface.piercingObjects ?? []).length > 0,
  araHidesMasksApplied: false,
};
if (garmentKind === "skirt") {
  if (!partReport.some(x => x.garment === "silverhart_skirt") || !partReport.some(x => x.garment === "silverhart_skirt_waistband"))
    throw new Error("Silverhart skirt output is missing its skirt body or waistband");
} else {
  if (onlyTop) {
    const topParts = partReport.filter(x => x.garment === "bikini_top");
    const topFabric = topParts.filter(x => ["Bikini top", "Sheer lace voile"].includes(x.material));
    const stringParts = topParts.filter(x => ["Bikini strings", "Fine embroidered lace threads", "Coarse open fishnet"].includes(x.material));
    if (topParts.length < 3 || topParts.length !== partReport.length || topFabric.length !== 1 || stringParts.length < 2)
      throw new Error("Bikini-top-only output must contain one fitted cup panel and at least two separate string/edge components; got " + JSON.stringify(topParts));
  }
  if (onlyBottom) {
    const bottomParts = partReport.filter(x => x.garment === "bikini_bottom");
    const panelMaterials = new Set(["Bikini bottom", "Bikini gusset", "Sheer lace voile", "Fine embroidered lace threads", "Coarse open fishnet"]);
    const panelParts = bottomParts.filter(x => panelMaterials.has(x.material));
    const unexpectedParts = partReport.filter(x => x.garment !== "bikini_bottom");
    if (!bottomParts.length || unexpectedParts.length || !panelParts.length)
      throw new Error("Bikini-bottom-only output must contain fitted bottom-panel material and only bikini-bottom components; got " + JSON.stringify(partReport));
  }
  if (!onlyTop && !onlyBottom && (!partReport.some(x => x.garment === "bikini_bottom") || !partReport.some(x => x.garment === "bikini_top")))
    throw new Error("Generated bikini set did not contain both top and bottom garments");
}
writeFileSync(join(outDir, "generation-report.json"), JSON.stringify(report, null, 2) + "\n");
console.log("ARA_NATIVE_CHARACTER_BIKINI_OK", JSON.stringify(report));
