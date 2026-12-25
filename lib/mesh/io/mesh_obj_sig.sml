(* Wavefront OBJ and MTL reader, writer, and line-streaming parser preserving
   quads/N-gons (`PolyMesh.t`), smoothing groups, material libraries, PBR MTL
   extensions, vertex colors, and sandboxed external URI resolution.

   Area: Graphics *)
signature MESH_OBJ =
sig
  (* ---- Types ---- *)

  (* Caller-supplied sandboxed resolver for external `.mtl` and texture image references. *)
  type resolver = string -> Word8Vector.vector option

  (* Parsed Wavefront `.mtl` material entry (classic Phong + PBR extensions). *)
  type mtl_material = {
    name : string,
    ambient : MeshScene.rgb,
    diffuse : MeshScene.rgb,
    specular : MeshScene.rgb,
    emissive : MeshScene.rgb,
    shininess : real,
    opacity : real,
    ior : real,
    metallic : real option,
    roughness : real option,
    illumModel : int,
    mapDiffuse : string option,
    mapBump : string option,
    mapNormal : string option,
    mapMetallic : string option,
    mapRoughness : string option,
    mapEmissive : string option
  }

  (* Options controlling OBJ/MTL decoding. *)
  type read_options = {
    limits : MeshIoLimits.limits,
    resolver : resolver,
    triangulateMode : PolyMesh.triangulate_mode,
    flipV : bool,
    loadTextures : bool
  }

  (* Options controlling OBJ/MTL encoding. *)
  type write_options = {
    mtlFilename : string option,
    writeNormals : bool,
    writeTexcoords : bool,
    writeVertexColors : bool,
    flipV : bool
  }

  (* Loaded OBJ scene pairing `MeshScene.scene`, decoded textures, and raw `.mtl` records. *)
  type loaded_obj = {
    scene : MeshScene.scene,
    images : Image.t option vector,
    materials : mtl_material list
  }

  (* ---- Defaults and resolvers ---- *)

  (* Resolver that denies all external `.mtl` and texture reads (default safe policy for untrusted buffers). *)
  val denyExternal : resolver

  (* `sandboxDirResolver baseDir` returns a resolver permitting reads strictly within `baseDir` (rejecting `..` traversal and symlinks). *)
  val sandboxDirResolver : string -> resolver

  (* Default OBJ read options (`MeshIoLimits.default`, `denyExternal`, `Earcut`, `flipV = false`). *)
  val defaultReadOptions : read_options

  (* Default OBJ write options. *)
  val defaultWriteOptions : write_options

  (* ---- OBJ and MTL codecs ---- *)

  (* `decodePoly opts text` parses OBJ text losslessly into a `PolyMesh.t` preserving quads and arbitrary N-gons. *)
  val decodePoly : read_options -> string -> PolyMesh.t

  (* `decodeMesh opts text` parses and triangulates OBJ text into a single `Mesh.t`. *)
  val decodeMesh : read_options -> string -> Mesh.t

  (* `decodeScene opts text` parses OBJ objects, groups, and referenced `.mtl`/textures into `loaded_obj`. *)
  val decodeScene : read_options -> string -> loaded_obj

  (* `decodeMtl limits text` parses a Wavefront `.mtl` library into `mtl_material list`. *)
  val decodeMtl : MeshIoLimits.limits -> string -> mtl_material list

  (* `encodeMesh opts m` serializes triangle `Mesh.t` to Wavefront OBJ text. *)
  val encodeMesh : write_options -> Mesh.t -> string

  (* `encodePoly opts pm` serializes `PolyMesh.t` to Wavefront OBJ text preserving all quads and N-gons. *)
  val encodePoly : write_options -> PolyMesh.t -> string

  (* `encodeMtl mats` serializes `mtl_material list` to Wavefront `.mtl` text. *)
  val encodeMtl : mtl_material list -> string

  (* `readFile opts path` loads an OBJ file from disk using `sandboxDirResolver` on its parent directory. *)
  val readFile : read_options -> string -> loaded_obj

  (* `writeFile opts path m` writes `m` to an OBJ file at `path`. *)
  val writeFile : write_options -> string -> Mesh.t -> unit
end
