/**
 * Silverhart skirt pattern built from the vendored Ara body/ring geometry.
 * This is our own garment definition: it uses the shared wearer surface and
 * pattern helpers, not Ara's CLI/service or an external Blender clothing add-on.
 */
import { cm, REGION } from "./body";
import {
  cloth, hplane, isLegs, isTrunk, points, skirt as buildSkirt,
  type GarmentDef, type GCtx, type GarmentStyle,
} from "./kit";
import { solidBand } from "./ring";
import type { Vec3 } from "../math";
import type { PolyMesh } from "../geometry";

export type SkirtLength = "short" | "knee" | "long";

function average(values: number[]): number {
  if (!values.length) throw new Error("Skirt fitting could not find required body landmarks");
  return values.reduce((a, b) => a + b, 0) / values.length;
}

export function buildSilverhartSkirt(
  g: GCtx,
  style: GarmentStyle,
  length: SkirtLength = "knee",
): { mesh: PolyMesh; waistband: PolyMesh } {
  const b = g.body;
  const kneeY = average([
    b.joint("lowerleg01.L____head")[1],
    b.joint("lowerleg01.R____head")[1],
  ]);
  const ankleY = average([
    b.joint("foot.L____head")[1],
    b.joint("foot.R____head")[1],
  ]);
  const yTop = b.L.hipY + (b.L.neckY - b.L.hipY) * 0.12;
  const yBot = length === "short"
    ? b.L.hipY + (kneeY - b.L.hipY) * 0.42
    : length === "long" ? ankleY + cm(8) : kneeY;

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
    { samples: 64, slab: cm(2.5), tileU: 0.3 },
  );
  if (!waistband) throw new Error("Skirt waistband could not be fitted to the wearer's waist surface");
  return { mesh, waistband };
}

export const SILVERHART_SKIRT: GarmentDef = {
  id: "silverhart_skirt",
  label: "Silverhart skirt",
  slot: "bottom",
  patterns: ["jersey", "solid", "satin", "leather", "techwear", "foil"],
  color: "#25232A",
  color2: "#17151A",
  build(g: GCtx, style: GarmentStyle): GPart[] {
    const built = buildSilverhartSkirt(g, style, "knee");
    const material = cloth(g, "Silverhart skirt fabric", style, { doubleSided: true });
    const waistbandMaterial = cloth(g, "Silverhart skirt waistband", style, { doubleSided: true });
    return [
      { mesh: built.mesh, material, smooth: true },
      { mesh: built.waistband, material: waistbandMaterial, smooth: true },
    ];
  },
};
