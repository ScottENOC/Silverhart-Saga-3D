/**
 * Silverhart skirt pattern built from the vendored Ara body/ring geometry.
 * This is our own garment definition: it uses the shared wearer surface and
 * pattern helpers, not Ara's CLI/service or an external Blender clothing add-on.
 */
import { cm } from "./body";
import {
  cloth, hplane, isLegs, isTrunk, points, skirt as buildSkirt,
  type GarmentDef, type GCtx, type GarmentStyle, type GPart,
} from "./kit";
import { solidBand } from "./ring";
import type { PolyMesh } from "../geometry";
import { PATTERNS } from "./textures";

export type SkirtLengthCm = number;

function average(values: number[]): number {
  if (!values.length) throw new Error("Skirt fitting could not find required body landmarks");
  return values.reduce((a, b) => a + b, 0) / values.length;
}

export function buildSilverhartSkirt(
  g: GCtx,
  style: GarmentStyle,
  lengthCm: SkirtLengthCm = 45,
): { mesh: PolyMesh; waistband: PolyMesh; skinAt: Float32Array } {
  const b = g.body;
  const ankleY = average([
    b.joint("foot.L____head")[1],
    b.joint("foot.R____head")[1],
  ]);
  const yTop = b.L.hipY + (b.L.neckY - b.L.hipY) * 0.12;
  if (!Number.isFinite(lengthCm) || lengthCm < 15 || lengthCm > 120)
    throw new Error("Skirt length must be between 15 and 120 cm");
  // Length is measured down from the waistband top along the body Y axis.
  // Because this is a physical cm value, each wearer can have an independent
  // hem length without scaling or distorting the whole skirt mesh.
  const yBot = yTop - cm(lengthCm);
  if (yBot < ankleY - cm(8))
    throw new Error("Requested skirt length extends more than 8 cm below the ankle");

  if (!(yTop > yBot)) throw new Error("Skirt landmarks produced an invalid top/bottom range");

  const fabricPoints = points(b, (v) => isTrunk(v) || isLegs(v));
  const mesh = buildSkirt(b, yTop, yBot, cm(1.2), 0.075, undefined, 64, { tileV: 0.3 });
  if (!mesh || mesh.positions.length < 300 || mesh.faceSizes.length < 40)
    throw new Error("Ara hull-loft skirt builder could not create a stable wearer-specific skirt surface");

  // A distinct narrow waistband sits over the top edge; the skirt body remains
  // independently generated from the wearer's hip/thigh hull rings.
  const waistband = solidBand(
    fabricPoints,
    hplane(b, yTop - cm(0.7)),
    cm(2.0),
    cm(0.35),
    cm(1.2),
    // Match the skirt's adaptive slice fallback for sparse accepted body meshes.
    { samples: 64, slab: cm(7.5), tileU: 0.3 },
  );
  if (!waistband) throw new Error("Skirt waistband could not be fitted to the wearer's waist surface");
  const skinAt = new Float32Array(mesh.positions.length);
  const pelvisWeightY = b.L.hipY - cm(2.5);
  for (let i = 0; i < mesh.positions.length; i += 3) {
    const y = mesh.positions[i + 1];
    const downSkirt = Math.max(0, Math.min(1, (yTop - y) / (yTop - yBot)));
    // Keep the upper skirt anchored to the pelvis, then progressively transfer
    // the lower hem toward the actual wearer surface at its own height. This
    // avoids a rigid pelvis-only bind for knee/long skirts while preventing
    // the waistband and upper panels from snapping to a single leg bone.
    const legInfluence = Math.max(0, Math.min(1, (downSkirt - 0.25) / 0.75));
    const pelvisFollowY = Math.max(y, pelvisWeightY);
    skinAt[i] = mesh.positions[i];
    skinAt[i + 1] = pelvisFollowY * (1 - legInfluence) + y * legInfluence;
    skinAt[i + 2] = mesh.positions[i + 2];
  }
  return { mesh, waistband, skinAt };
}

export const SILVERHART_SKIRT: GarmentDef = {
  id: "silverhart_skirt",
  label: "Silverhart skirt",
  slot: "bottom",
  patterns: PATTERNS,
  color: "#25232A",
  color2: "#17151A",
  build(g: GCtx, style: GarmentStyle, lengthCm: SkirtLengthCm = 45): GPart[] {
    const built = buildSilverhartSkirt(g, style, lengthCm);
    const material = cloth(g, "Silverhart skirt fabric", style, { doubleSided: true });
    const waistbandMaterial = cloth(g, "Silverhart skirt waistband", style, { doubleSided: true });
    return [
      { mesh: built.mesh, material, smooth: true, skinAt: built.skinAt },
      { mesh: built.waistband, material: waistbandMaterial, smooth: true },
    ];
  },
};
