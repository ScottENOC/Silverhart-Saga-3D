/**
 * Godot-facing facade for the existing Ara TypeScript garment builders.
 * This is a GodotJS script, not a Node entry point. Keep the geometry and
 * skin-transfer algorithms in tools/ara_native; this class only converts
 * their result into Godot-friendly packed arrays.
 */
import {
  RefCounted,
  GArray,
  GDictionary,
  PackedByteArray,
  PackedFloat32Array,
  PackedInt32Array,
} from "godot";
import { buildRuntimeGarment } from "../../tools/ara_native/runtime-garment-api";
import { MeshAssembler } from "../../tools/ara_native/vendor/src/core/mesh";
import type {
  RuntimeBodySurface,
  RuntimeGarmentOptions,
} from "../../tools/ara_native/runtime-garment-api";

function asPackedFloat(values: Float32Array): PackedFloat32Array {
  return new PackedFloat32Array(values);
}

function asPackedInt(values: Uint32Array | Uint16Array): PackedInt32Array {
  return new PackedInt32Array(Int32Array.from(values));
}

function asPackedBytes(values: Uint8Array): PackedByteArray {
  return new PackedByteArray(values);
}

function textureKey(uri: string | undefined): string {
  if (!uri || !uri.startsWith("runtime://")) return "";
  const encoded = uri.slice("runtime://".length).split("#", 1)[0];
  return decodeURIComponent(encoded);
}

export default class AraGarmentGeneratorRuntime extends RefCounted {
  /** Build one garment using the live wearer's extracted Ara surface. */
  build_garment(surface: RuntimeBodySurface, options: RuntimeGarmentOptions): GDictionary {
    const built = buildRuntimeGarment(surface, options);
    const outputParts: GDictionary[] = [];

    for (const part of built.parts) {
      // MeshAssembler is the generator's existing UV-seam splitter and normal
      // builder. Reuse it rather than implementing a second mesh conversion.
      const assembler = new MeshAssembler();
      assembler.add(part.mesh, part.material);
      const data = assembler.build();
      if (data.groups.length !== 1) {
        throw new Error("A single runtime garment part unexpectedly produced multiple material groups");
      }
      const group = data.groups[0];
      if (!data.joints || !data.weights) {
        throw new Error("Runtime garment part has no transferred skin weights");
      }
      outputParts.push(GDictionary.create({
        sourceGarment: part.sourceGarment,
        positions: asPackedFloat(data.positions),
        normals: asPackedFloat(data.normals),
        uvs: asPackedFloat(data.uvs),
        indices: asPackedInt(group.indices),
        joints: asPackedInt(data.joints),
        weights: asPackedFloat(data.weights),
        textureKey: textureKey(part.material.map),
        normalTextureKey: textureKey(part.material.normalMap),
        material: GDictionary.create({
          name: part.material.name,
          color: part.material.color,
          roughness: part.material.roughness,
          metalness: part.material.metalness,
          alpha: part.material.alpha,
          opacity: part.material.opacity ?? 1,
          doubleSided: part.material.doubleSided,
        }),
      }));
    }

    const outputTextures = GDictionary.create({});
    for (const [key, texture] of Object.entries(built.textures)) {
      outputTextures.set(key, GDictionary.create({
        colorPng: asPackedBytes(texture.color),
        normalPng: texture.normal ? asPackedBytes(texture.normal) : new PackedByteArray(),
        alpha: texture.alpha,
      }));
    }

    return GDictionary.create({
      parts: GArray.create(outputParts),
      textures: outputTextures,
      diagnostics: GDictionary.create(built.diagnostics),
    });
  }
}
