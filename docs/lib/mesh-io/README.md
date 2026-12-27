# 3D Asset and Mesh I/O

Pure Standard ML '97 3D mesh and scene file format codecs for `lib/mesh`,
supporting ASCII, binary, and O(1)-memory streaming STL ([`MeshStl`](str/MeshStl.md)) and PLY
([`MeshPly`](str/MeshPly.md)), Wavefront OBJ/MTL with PBR extensions and sandboxed path
resolution ([`MeshObj`](str/MeshObj.md)), OFF/COFF/NOFF ([`MeshOff`](str/MeshOff.md)), 3MF Core 1.3 packages over
`lib/zip` and `lib/xml` ([`Mesh3mf`](str/Mesh3mf.md)), `EXT_meshopt_compression` ([`MeshOptCodec`](str/MeshOptCodec.md)),
Google Draco `.drc` and `KHR_draco_mesh_compression` ([`MeshDraco`](str/MeshDraco.md)), Khronos
glTF 2.0 and binary GLB ([`MeshGltf`](str/MeshGltf.md)), and the unified auto-detecting format
dispatcher with transparent `.gz` and `.zst` decompression ([`MeshFormat`](str/MeshFormat.md)).

\#\# Modules

- [`MeshIoError`](str/MeshIoError.md): Source-span diagnostic formatting helpers (`lineSpan`, `failAt`, `formatErrorWithSource`) for text mesh codecs.
- [`MeshIoLimits`](str/MeshIoLimits.md): Codec pre-allocation, decompression, ZIP-entry, and Draco symbol budgets wrapping core `MeshLimits.limits`.
- [`MeshStl`](str/MeshStl.md): ASCII and binary little-endian STL reader, writer, and O(1)-memory streaming codec with VisCAM/Materialise 15-bit per-facet colors.
- [`MeshObj`](str/MeshObj.md): Wavefront OBJ and MTL reader/writer preserving quads and N-gons (`PolyMesh.t`), PBR extensions, and sandboxed external URI resolution.
- [`MeshPly`](str/MeshPly.md): Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`) reader, writer, generic document codec, and O(1)-memory streaming parser/serializer.
- [`MeshOff`](str/MeshOff.md): Princeton / CGAL Object File Format (OFF, COFF, NOFF, CNOFF, STOFF, and binary OFF) codec.
- [`Mesh3mf`](str/Mesh3mf.md): 3MF Core 1.3 + Materials &amp; Properties + Production extensions archive reader and writer.
- [`MeshOptCodec`](str/MeshOptCodec.md): `EXT_meshopt_compression` vertex, triangle-index, index-sequence, and octahedral/quaternion/exponential filter codec.
- [`MeshDraco`](str/MeshDraco.md): Google Draco v2.2 `.drc` and `KHR_draco_mesh_compression` decoder and encoder (EdgeBreaker, sequential, rANS, prediction schemes, and KD-tree point clouds).
- [`MeshGltf`](str/MeshGltf.md): Khronos glTF 2.0 and GLB reader, validator (`validateAsset`), and writer with sparse accessors, PNG/JPEG textures, Khronos extensions, meshopt, and Draco support.
- [`MeshFormat`](str/MeshFormat.md): Unified format auto-detector (`detectByExtension`, `detectBytes`) and mesh/scene dispatcher with transparent `.gz` and `.zst` decompression.

All parsers validate pre-allocation limits ([`MeshIoLimits.limits`](sig/MESH_IO_LIMITS.md#type-limits)) before
allocating vertex, face, or buffer storage and enforce strict sandboxing on
external file references. This is a Rune-only library per
docs/plans/lib/mesh.md (D1).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Graphics

| Signature |  |
| --- | --- |
| [`MESH_3MF`](sig/MESH_3MF.md) | 3MF (3D Manufacturing Format Core 1.3 + Materials &amp; Properties + Production extensions) reader and writer over `lib/zip` and `lib/xml` with strict ZIP-bomb, entry-count, and XML entity expansion defenses. |
| [`MESH_DRACO`](sig/MESH_DRACO.md) | Pure Standard ML '97 Google Draco (`.drc` bitstream v2.2 and glTF 2.0 `KHR_draco_mesh_compression`) decoder and encoder supporting EdgeBreaker and sequential connectivity, rANS 8/16-bit entropy coding, octahedral normals, quantization, Delta/Parallelogram/Multi-Parallelogram/TexCoord prediction, and KD-tree point clouds. |
| [`MESH_FORMAT`](sig/MESH_FORMAT.md) | Unified auto-detecting 3D mesh and scene format dispatcher across glTF/GLB, OBJ, STL, PLY, OFF, 3MF, and standalone Draco (`.drc`) with transparent `.gz` and `.zst` decompression via `lib/compress`. |
| [`MESH_GLTF`](sig/MESH_GLTF.md) | Complete Khronos glTF 2.0 and GLB reader, validator, and writer supporting all accessor types, sparse accessors, embedded/external PNG and JPEG textures, PBR Metallic-Roughness + Khronos material/lighting/quantization/instancing extensions, `EXT_meshopt_compression`, and `KHR_draco_mesh_compression`. |
| [`MESH_IO_ERROR`](sig/MESH_IO_ERROR.md) | Source-span diagnostic helpers for `lib/mesh/io` text parsers (OBJ, MTL, and ASCII STL), formatting `SourcePos.span` locations into `MeshError.MeshError`. |
| [`MESH_IO_LIMITS`](sig/MESH_IO_LIMITS.md) | Pre-allocation, decompression, and bitstream resource budgets for `lib/mesh/io` codecs, wrapping core `MeshLimits.limits` with codec-specific byte, ZIP-entry, and Draco symbol caps. |
| [`MESH_OBJ`](sig/MESH_OBJ.md) | Wavefront OBJ and MTL reader, writer, and line-streaming parser preserving quads/N-gons (`PolyMesh.t`), smoothing groups, material libraries, PBR MTL extensions, vertex colors, and sandboxed external URI resolution. |
| [`MESH_OFF`](sig/MESH_OFF.md) | Princeton / CGAL / Thingi10K Object File Format (OFF, COFF, NOFF, CNOFF, STOFF, and binary OFF) reader and writer for `Mesh.t` and `PolyMesh.t`. |
| [`MESH_OPT_CODEC`](sig/MESH_OPT_CODEC.md) | Pure Standard ML '97 `EXT_meshopt_compression` (meshoptimizer v0/v1) vertex, triangle-index, index-sequence, and octahedral/quaternion/exponential filter encoder and decoder for bit-exact glTF 2.0 buffer-view compression. |
| [`MESH_PLY`](sig/MESH_PLY.md) | Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`) reader, writer, generic property-preserving codec, and O(1)-memory streaming parser/serializer for triangle meshes, polygon meshes, and point clouds. |
| [`MESH_STL`](sig/MESH_STL.md) | ASCII and binary little-endian STL reader, writer, validator, and O(1)-memory streaming codec with VisCAM/Materialise 15-bit per-facet color support and strict binary-vs-ASCII auto-detection. |

---

<sub>Generated by runedoc; do not edit.</sub>
