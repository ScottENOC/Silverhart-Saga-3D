#!/usr/bin/env node
/**
 * Convert a source GLB to a Godot-friendly uncompressed glTF 2.0 binary.
 *
 * Tevy's source backpack uses EXT_meshopt_compression and
 * KHR_mesh_quantization, which Godot 4.7.2's importer in this project does not
 * currently decode. glTF-Transform decodes Meshopt, then dequantizes the
 * vertex attributes while preserving the scene, materials and textures.
 */
import { NodeIO } from '@gltf-transform/core';
import { EXTMeshoptCompression, KHRONOS_EXTENSIONS } from '@gltf-transform/extensions';
import { dequantize } from '@gltf-transform/functions';
import { MeshoptDecoder } from 'meshoptimizer';
import { readFile } from 'node:fs/promises';

const [input, output] = process.argv.slice(2);
if (!input || !output) {
  throw new Error('Usage: node tools/convert-camp-glb.mjs <input.glb> <output.glb>');
}

await MeshoptDecoder.ready;
const io = new NodeIO()
  .registerExtensions([...KHRONOS_EXTENSIONS, EXTMeshoptCompression])
  .registerDependencies({ 'meshopt.decoder': MeshoptDecoder });

const document = await io.read(input);
for (const extension of document.getRoot().listExtensionsUsed()) {
  if (extension.extensionName === EXTMeshoptCompression.EXTENSION_NAME) {
    extension.dispose();
  }
}
await document.transform(dequantize());
await io.write(output, document);

const bytes = await readFile(output);
if (bytes.subarray(0, 4).toString('ascii') !== 'glTF') {
  throw new Error('Converted output is not a GLB file.');
}
const jsonLength = bytes.readUInt32LE(12);
const json = JSON.parse(bytes.subarray(20, 20 + jsonLength).toString('utf8').replace(/\u0000+$/g, '').trim());
const remaining = json.extensionsUsed ?? [];
if (remaining.includes('EXT_meshopt_compression') || remaining.includes('KHR_mesh_quantization')) {
  throw new Error('Output still requires unsupported Meshopt or quantization extensions.');
}
console.log(`Converted ${input} -> ${output} (${bytes.length.toLocaleString()} bytes); extensions: ${remaining.join(', ') || 'none'}`);
