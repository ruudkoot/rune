(* Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`)
   reader, writer, generic property-preserving codec, and O(1)-memory streaming
   parser/serializer for triangle meshes, polygon meshes, and point clouds.

   Area: Graphics *)
signature MESH_PLY =
sig
  (* ---- Types ---- *)

  (* PLY wire encoding format. *)
  datatype ply_format =
      PlyAscii        (* Human-readable decimal ASCII (`format ascii 1.0`). *)
    | PlyBinaryLittle (* IEEE-754 / two's-complement little-endian binary (`format binary_little_endian 1.0`). *)
    | PlyBinaryBig    (* IEEE-754 / two's-complement big-endian binary (`format binary_big_endian 1.0`). *)

  (* PLY primitive scalar type tag. *)
  datatype scalar_type =
      PlyInt8    (* Signed 8-bit integer (`char` / `int8`). *)
    | PlyUInt8   (* Unsigned 8-bit integer (`uchar` / `uint8`). *)
    | PlyInt16   (* Signed 16-bit integer (`short` / `int16`). *)
    | PlyUInt16  (* Unsigned 16-bit integer (`ushort` / `uint16`). *)
    | PlyInt32   (* Signed 32-bit integer (`int` / `int32`). *)
    | PlyUInt32  (* Unsigned 32-bit integer (`uint` / `uint32`). *)
    | PlyFloat32 (* 32-bit IEEE-754 float (`float` / `float32`). *)
    | PlyFloat64 (* 64-bit IEEE-754 double (`double` / `float64`). *)

  (* Typed PLY property declaration inside an element header. *)
  datatype property_decl =
      PropScalar of {name : string, ty : scalar_type}                           (* Single scalar property. *)
    | PropList of {name : string, countTy : scalar_type, itemTy : scalar_type}  (* Variable-length list property. *)

  (* Element block declaration in a PLY header. *)
  type element_decl = {
    name : string,
    count : int,
    properties : property_decl list
  }

  (* Parsed PLY header metadata. *)
  type ply_header = {
    format : ply_format,
    comments : string list,
    objInfo : string list,
    elements : element_decl list
  }

  (* Runtime typed scalar value in a generic `ply_document`. *)
  datatype prop_value =
      ValInt of int                    (* Scalar integer property value. *)
    | ValReal of real                  (* Scalar floating-point property value. *)
    | ValIntList of int vector         (* Integer list property value (e.g. `vertex_indices`). *)
    | ValRealList of RealVector.vector (* Floating-point list property value (e.g. `texcoord`). *)

  (* Generic lossless PLY document preserving arbitrary custom elements and properties. *)
  type ply_document = {
    header : ply_header,
    elements : (string * prop_value vector vector) list
  }

  (* Options controlling PLY decoding. *)
  type read_options = {
    limits : MeshIoLimits.limits,
    triangulateMode : PolyMesh.triangulate_mode
  }

  (* Options controlling PLY encoding. *)
  type write_options = {
    format : ply_format,
    doublePrecision : bool,
    comments : string list
  }

  (* ---- Defaults and header inspection ---- *)

  (* Default PLY read options (`MeshIoLimits.default`, `Earcut`). *)
  val defaultReadOptions : read_options

  (* Default binary little-endian float32 PLY write options. *)
  val defaultWriteOptions : write_options

  (* `readHeader limits src` parses only the PLY header in O(1) memory, returning the header and byte offset of the payload. *)
  val readHeader : MeshIoLimits.limits -> ByteSource.source -> {header : ply_header, dataOffset : IntInf.int}

  (* ---- High-level mesh and point-cloud codecs ---- *)

  (* `decodeMesh opts bytes` decodes a PLY buffer (triangles, N-gons, or `tristrips`) into `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `decodePoly opts bytes` decodes a PLY buffer losslessly into `PolyMesh.t`. *)
  val decodePoly : read_options -> Word8Vector.vector -> PolyMesh.t

  (* `decodePointCloud limits bytes` decodes vertex positions, normals, colors, and custom properties into `MeshPointCloud.t`. *)
  val decodePointCloud : MeshIoLimits.limits -> Word8Vector.vector -> MeshPointCloud.t

  (* `decodeDocument limits bytes` decodes an arbitrary PLY file losslessly into `ply_document`. *)
  val decodeDocument : MeshIoLimits.limits -> Word8Vector.vector -> ply_document

  (* `encodeMesh opts m` encodes `Mesh.t` (positions, normals, UVs, colors, custom attrs) to PLY bytes. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `encodePoly opts pm` encodes `PolyMesh.t` to PLY bytes preserving quads and N-gons. *)
  val encodePoly : write_options -> PolyMesh.t -> Word8Vector.vector

  (* `encodePointCloud opts pc` encodes `MeshPointCloud.t` to PLY bytes. *)
  val encodePointCloud : write_options -> MeshPointCloud.t -> Word8Vector.vector

  (* `encodeDocument doc` serializes a generic `ply_document` according to `#format (#header doc)`. *)
  val encodeDocument : ply_document -> Word8Vector.vector

  (* `readMeshFile opts path` reads a PLY file from disk into `Mesh.t`. *)
  val readMeshFile : read_options -> string -> Mesh.t

  (* `writeMeshFile opts path m` writes `m` to disk as a PLY file. *)
  val writeMeshFile : write_options -> string -> Mesh.t -> unit

  (* ---- O(1)-memory streaming codecs ---- *)

  (* `streamRead opts src callbacks` streams vertex and face records from a `ByteSource.source` in O(1) memory. *)
  val streamRead : read_options -> ByteSource.source -> {
    onHeader : ply_header -> unit,
    onVertex : Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit,
    onFace : int vector -> unit
  } -> unit

  (* `streamWriteMesh opts cfg sink` writes a binary or ASCII PLY mesh into `ByteSink.sink` in O(1) memory. *)
  val streamWriteMesh : write_options -> {
    vertexCount : int,
    faceCount : int,
    hasNormals : bool,
    hasColors : bool,
    writeVertices : (Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit) -> unit,
    writeFaces : (int vector -> unit) -> unit
  } -> ByteSink.sink -> unit
end
