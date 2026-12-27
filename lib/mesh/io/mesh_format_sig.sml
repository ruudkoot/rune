(* Unified auto-detecting 3D mesh and scene format dispatcher across glTF/GLB,
   OBJ, STL, PLY, OFF, 3MF, and standalone Draco (`.drc`) with transparent
   `.gz` and `.zst` decompression via `lib/compress`.

   Area: Graphics *)
signature MESH_FORMAT =
sig
  (* ---- Types ---- *)

  (* Supported 3D asset container and mesh file formats. *)
  datatype format =
      FmtGltf      (* Khronos glTF 2.0 JSON (`.gltf`). *)
    | FmtGlb       (* Khronos glTF 2.0 binary container (`.glb`). *)
    | FmtObj       (* Wavefront OBJ text geometry (`.obj`). *)
    | FmtStlAscii  (* ASCII STL triangle soup (`.stl`). *)
    | FmtStlBinary (* Little-endian binary STL triangle soup (`.stl`). *)
    | FmtPly       (* Stanford PLY ASCII or binary (`.ply`). *)
    | FmtOff       (* Princeton / CGAL Object File Format (`.off`). *)
    | Fmt3mf       (* 3D Manufacturing Format ZIP/XML package (`.3mf`). *)
    | FmtDraco     (* Standalone Google Draco compressed bitstream (`.drc`). *)

  (* Unified loaded 3D asset wrapper returned by `loadScene` / `loadSceneFile`. *)
  type loaded_asset = {
    format : format,
    scene : MeshScene.scene,
    images : Image.t option vector
  }

  (* ---- Detection and unified dispatch ---- *)

  (* `formatName fmt` returns the canonical lowercase name of `fmt` (e.g. `"glb"`, `"obj"`, `"stl"`, `"3mf"`). *)
  val formatName : format -> string

  (* `detectByExtension path` infers `format` from filename extension (stripping trailing `.gz` or `.zst`), or `NONE`. *)
  val detectByExtension : string -> format option

  (* `detectBytes {filenameHint} bytes` sniffs magic headers (GLB, ZIP/3MF, PLY, DRACO, OFF, JSON glTF, STL, OBJ) after transparent `.gz`/`.zst` detection. *)
  val detectBytes : {filenameHint : string option} -> Word8Vector.vector -> format option

  (* `loadMesh {limits, formatHint} bytes` auto-detects format (decompressing `.gz`/`.zst` under `limits`) and decodes into a single `Mesh.t`. *)
  val loadMesh : {limits : MeshIoLimits.limits, formatHint : format option} -> Word8Vector.vector -> Mesh.t

  (* `loadScene {limits, formatHint, resolver} bytes` auto-detects format and decodes full scene hierarchy, PBR materials, and images. *)
  val loadScene : {
    limits : MeshIoLimits.limits,
    formatHint : format option,
    resolver : MeshGltf.resolver
  } -> Word8Vector.vector -> loaded_asset

  (* `saveMesh fmt m` encodes `m` using the default write configuration of `fmt`. *)
  val saveMesh : format -> Mesh.t -> Word8Vector.vector

  (* `saveScene fmt asset` encodes `asset` in a scene-capable format (`FmtGltf`, `FmtGlb`, `Fmt3mf`, or flattened `FmtObj`/`FmtStl*`/`FmtPly`/`FmtOff`/`FmtDraco`). *)
  val saveScene : format -> {scene : MeshScene.scene, images : Image.t option vector} -> Word8Vector.vector

  (* `loadMeshFile limits path` reads and decodes any supported 3D file (including `.gz`/`.zst` compressed files) from disk into `Mesh.t`. *)
  val loadMeshFile : MeshIoLimits.limits -> string -> Mesh.t

  (* `loadSceneFile limits path` reads and decodes any supported 3D scene file from disk with sandboxed sibling-file resolution. *)
  val loadSceneFile : MeshIoLimits.limits -> string -> loaded_asset

  (* `saveMeshFile path m` infers format from `path` extension and writes `m` to disk. *)
  val saveMeshFile : string -> Mesh.t -> unit
end
