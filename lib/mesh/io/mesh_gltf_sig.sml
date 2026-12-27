(* Complete Khronos glTF 2.0 and GLB reader, validator, and writer supporting
   all accessor types, sparse accessors, embedded/external PNG and JPEG textures,
   PBR Metallic-Roughness + Khronos material/lighting/quantization/instancing
   extensions, `EXT_meshopt_compression`, and `KHR_draco_mesh_compression`.

   Area: Graphics *)
signature MESH_GLTF =
sig
  (* ---- Types ---- *)

  (* Sandboxed caller-supplied URI resolver for external `.bin` buffers and textures. *)
  type resolver = string -> Word8Vector.vector option

  (* Texture image compression format when writing glTF/GLB assets. *)
  datatype image_codec =
      EncodePng                  (* Lossless PNG encoding via `lib/png`. *)
    | EncodeJpeg of {quality : int} (* Lossy JPEG encoding (`quality` in `1..100`) via `lib/jpeg`. *)

  (* Geometry compression option when writing glTF/GLB assets. *)
  datatype compression_mode =
      CompressNone                                 (* Uncompressed IEEE-754 / integer glTF buffer views. *)
    | CompressMeshopt of {filterNormals : bool}    (* `EXT_meshopt_compression` with optional octahedral normal filtering. *)
    | CompressDraco of MeshDraco.encode_options    (* `KHR_draco_mesh_compression` bitstream encoding. *)

  (* Options controlling glTF 2.0 / GLB decoding. *)
  type read_options = {
    limits : MeshIoLimits.limits,
    resolver : resolver,
    decodeImages : bool,
    decodeCompressed : bool,
    strictSpec : bool
  }

  (* Options controlling glTF 2.0 / GLB encoding. *)
  type write_options = {
    binaryGlb : bool,
    embedDataUris : bool,
    prettyJson : bool,
    imageCodec : image_codec,
    compression : compression_mode,
    quantizePositions : bool,
    generator : string
  }

  (* Complete loaded glTF 2.0 asset pairing `MeshScene.scene`, decoded `Image.t` textures, and metadata. *)
  type gltf_asset = {
    scene : MeshScene.scene,
    images : Image.t option vector,
    extensionsUsed : string list,
    extensionsRequired : string list,
    assetVersion : string,
    generator : string option,
    copyright : string option,
    extras : Json.value option
  }

  (* Validation finding emitted by `validateAsset`. *)
  type validation_issue = {
    severity : string,
    code : string,
    pointer : string,
    message : string
  }

  (* ---- Defaults and resolvers ---- *)

  (* Default URI resolver denying all external filesystem or network accesses (data URIs still permitted). *)
  val denyExternal : resolver

  (* `sandboxDirResolver baseDir` returns a resolver permitting relative paths strictly inside `baseDir`. *)
  val sandboxDirResolver : string -> resolver

  (* Default glTF read options (`MeshIoLimits.default`, `denyExternal`, `decodeImages = true`, `decodeCompressed = true`, `strictSpec = false`). *)
  val defaultReadOptions : read_options

  (* Default binary GLB write options (`binaryGlb = true`, `EncodePng`, `CompressNone`). *)
  val defaultWriteOptions : write_options

  (* ---- Decoding, encoding, and validation ---- *)

  (* `isGlb bytes` returns `true` iff `bytes` begins with the 4-byte `"glTF"` binary magic (`0x46546C67`). *)
  val isGlb : Word8Vector.vector -> bool

  (* `decode opts bytes` decodes a `.glb` binary container or UTF-8 `.gltf` JSON buffer into `gltf_asset`. *)
  val decode : read_options -> Word8Vector.vector -> gltf_asset

  (* `decodeString opts jsonText` decodes a `.gltf` JSON document string into `gltf_asset`. *)
  val decodeString : read_options -> string -> gltf_asset

  (* `decodeMesh opts bytes` decodes a `.gltf`/`.glb` asset and flattens its default scene rest pose into a single `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `encode opts asset` encodes `gltf_asset` into `.glb` bytes (`binaryGlb = true`) or `.gltf` UTF-8 JSON bytes (`binaryGlb = false`). *)
  val encode : write_options -> gltf_asset -> Word8Vector.vector

  (* `encodeMesh opts m` wraps `m` in a default PBR scene and encodes it as `.glb` or `.gltf` bytes. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `validateAsset asset` checks glTF 2.0 structural invariants (accessor bounds, unit normals/quaternions, tree acyclicity, material/texture refs). *)
  val validateAsset : gltf_asset -> validation_issue list

  (* `readFile opts path` loads a `.gltf` or `.glb` file from disk using `sandboxDirResolver` on its parent directory. *)
  val readFile : read_options -> string -> gltf_asset

  (* `writeFile opts path asset` writes a `.gltf` or `.glb` file to disk. *)
  val writeFile : write_options -> string -> gltf_asset -> unit
end
