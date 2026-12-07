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
import { assembleRuntimeBodySurface, type RuntimeCharacterSurfaceInput } from "../../tools/ara_native/runtime-body-surface";
import { MeshAssembler } from "../../tools/ara_native/vendor/src/core/mesh";
import type { RuntimeGarmentOptions } from "../../tools/ara_native/runtime-garment-api";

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

/** Convert nested Godot dictionary wrappers as well as the top-level value. */
function dictionaryProxy<T>(value: unknown): T {
  if (value && typeof value === "object") {
    const candidate = value as { proxy?: () => unknown };
    if (typeof candidate.proxy === "function") return candidate.proxy() as T;
  }
  return value as T;
}

export default class AraGarmentGeneratorRuntime extends RefCounted {
  /** Build one garment using the live wearer's extracted Ara surface. */
  build_garment(surfaceInput: RuntimeCharacterSurfaceInput, options: RuntimeGarmentOptions): GDictionary {
    try {
      return this._build_garment_unchecked(surfaceInput, options);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      return GDictionary.create({ error: message });
    }
  }

  private _build_garment_unchecked(surfaceInput: RuntimeCharacterSurfaceInput, options: RuntimeGarmentOptions): GDictionary {
    // GDScript dictionaries can be nested inside GArray values. Convert each
    // wrapper explicitly; a shallow top-level proxy is not sufficient for the
    // surface records, joint map, or nested appearance options.
    const input = dictionaryProxy<RuntimeCharacterSurfaceInput>(surfaceInput);
    const rawOptions = dictionaryProxy<RuntimeGarmentOptions>(options);
    const rawSurfaces = Array.from(input.surfaces as unknown as Iterable<unknown>);
    const normalizedInput: RuntimeCharacterSurfaceInput = {
      ...input,
      skeletonBoneNames: Array.from(input.skeletonBoneNames),
      targetBindIndices: Uint16Array.from(input.targetBindIndices),
      jointPositions: Object.fromEntries(
        Object.entries(dictionaryProxy<Record<string, unknown>>(input.jointPositions))
          .map(([name, position]) => [name, Array.from(position as ArrayLike<number>) as [number, number, number]]),
      ),
      surfaces: rawSurfaces.map((rawSurface) => {
        const surface = dictionaryProxy<RuntimeCharacterSurfaceInput["surfaces"][number]>(rawSurface);
        return {
          ...surface,
          coords: Float32Array.from(surface.coords),
          normals: Float32Array.from(surface.normals),
          faceSizes: Uint8Array.from(surface.faceSizes),
          faceVerts: Uint32Array.from(surface.faceVerts),
          ...(surface.skeletonBoneIndices ? { skeletonBoneIndices: Uint16Array.from(surface.skeletonBoneIndices) } : {}),
          ...(surface.weights ? { weights: Float32Array.from(surface.weights) } : {}),
        };
      }),
    };
    const garmentOptions: RuntimeGarmentOptions = {
      ...rawOptions,
      ...(rawOptions.style ? { style: dictionaryProxy<NonNullable<RuntimeGarmentOptions["style"]>>(rawOptions.style) } : {}),
      ...(rawOptions.topStyle ? { topStyle: dictionaryProxy<NonNullable<RuntimeGarmentOptions["topStyle"]>>(rawOptions.topStyle) } : {}),
      ...(rawOptions.bottomStyle ? { bottomStyle: dictionaryProxy<NonNullable<RuntimeGarmentOptions["bottomStyle"]>>(rawOptions.bottomStyle) } : {}),
      ...(rawOptions.skirt ? { skirt: dictionaryProxy<NonNullable<RuntimeGarmentOptions["skirt"]>>(rawOptions.skirt) } : {}),
    };
    const assembly = assembleRuntimeBodySurface(normalizedInput);
    const built = buildRuntimeGarment(assembly.surface, garmentOptions);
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
      diagnostics: GDictionary.create({
        ...built.diagnostics,
        anatomyVertexCount: assembly.anatomyVertexCount,
        fittingVertexCount: assembly.fittingVertexCount,
        piercingFaceCount: assembly.piercingFaceCount,
        landmarkSource: assembly.landmarkSource,
      }),
    });
  }
}
