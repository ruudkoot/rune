# 3D Asset and Mesh I/O

<!-- Area: Graphics -->

Pure Standard ML '97 3D mesh and scene file format codecs for `lib/mesh`,
supporting ASCII, binary, and O(1)-memory streaming STL (`MeshStl`) and PLY
(`MeshPly`), Wavefront OBJ/MTL with PBR extensions and sandboxed path
resolution (`MeshObj`), OFF/COFF/NOFF (`MeshOff`), 3MF Core 1.3 packages over
`lib/zip` and `lib/xml` (`Mesh3mf`), `EXT_meshopt_compression` (`MeshOptCodec`),
Google Draco `.drc` and `KHR_draco_mesh_compression` (`MeshDraco`), Khronos
glTF 2.0 and binary GLB (`MeshGltf`), and the unified auto-detecting format
dispatcher with transparent `.gz` and `.zst` decompression (`MeshFormat`).

## Modules

- `MeshIoError`: Source-span diagnostic formatting helpers (`lineSpan`, `failAt`, `formatErrorWithSource`) for text mesh codecs.
- `MeshIoLimits`: Codec pre-allocation, decompression, ZIP-entry, and Draco symbol budgets wrapping core `MeshLimits.limits`.
- `MeshStl`: ASCII and binary little-endian STL reader, writer, and O(1)-memory streaming codec with VisCAM/Materialise 15-bit per-facet colors.
- `MeshObj`: Wavefront OBJ and MTL reader/writer preserving quads and N-gons (`PolyMesh.t`), PBR extensions, and sandboxed external URI resolution.
- `MeshPly`: Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`) reader, writer, generic document codec, and O(1)-memory streaming parser/serializer.
- `MeshOff`: Princeton / CGAL Object File Format (OFF, COFF, NOFF, CNOFF, STOFF, and binary OFF) codec.
- `Mesh3mf`: 3MF Core 1.3 + Materials & Properties + Production extensions archive reader and writer.
- `MeshOptCodec`: `EXT_meshopt_compression` vertex, triangle-index, index-sequence, and octahedral/quaternion/exponential filter codec.
- `MeshDraco`: Google Draco v2.2 `.drc` and `KHR_draco_mesh_compression` decoder and encoder (EdgeBreaker, sequential, rANS, prediction schemes, and KD-tree point clouds).
- `MeshGltf`: Khronos glTF 2.0 and GLB reader, validator (`validateAsset`), and writer with sparse accessors, PNG/JPEG textures, Khronos extensions, meshopt, and Draco support.
- `MeshFormat`: Unified format auto-detector (`detectByExtension`, `detectBytes`) and mesh/scene dispatcher with transparent `.gz` and `.zst` decompression.

All parsers validate pre-allocation limits (`MeshIoLimits.limits`) before
allocating vertex, face, or buffer storage and enforce strict sandboxing on
external file references. This is a Rune-only library per
docs/plans/lib/mesh.md (D1).
