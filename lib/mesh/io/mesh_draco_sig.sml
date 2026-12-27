(* Pure Standard ML '97 Google Draco (`.drc` bitstream v2.2 and glTF 2.0
   `KHR_draco_mesh_compression`) decoder and encoder supporting EdgeBreaker
   and sequential connectivity, rANS 8/16-bit entropy coding, octahedral normals,
   quantization, Delta/Parallelogram/Multi-Parallelogram/TexCoord prediction,
   and KD-tree point clouds.

   Area: Graphics *)
signature MESH_DRACO =
sig
  (* ---- Types ---- *)

  (* Encoded Draco geometry kind stored in the 10-byte `DRACO` bitstream header. *)
  datatype geometry_kind =
      DracoPointCloud (* Unconnected 3D point cloud (Sequential or KD-tree). *)
    | DracoTriMesh    (* Indexed triangle mesh (Sequential or EdgeBreaker). *)

  (* Draco connectivity / spatial encoding method. *)
  datatype encoding_method =
      MethodSequential  (* Direct sequential connectivity / attribute coding. *)
    | MethodEdgeBreaker (* Standard or valence-based EdgeBreaker CLERS connectivity coding. *)
    | MethodKdTree      (* Integer KD-tree point-cloud coding. *)

  (* Draco attribute prediction scheme. *)
  datatype prediction_scheme =
      PredNone                          (* No attribute prediction; encode raw quantized values. *)
    | PredDifference                    (* Simple previous-element delta prediction. *)
    | PredParallelogram                 (* Single-triangle parallelogram corner prediction. *)
    | PredMultiParallelogram            (* Averaged multi-parallelogram prediction over visited adjacent faces. *)
    | PredConstrainedMultiParallelogram (* Edge-constrained multi-parallelogram prediction (Draco default for positions). *)
    | PredTexCoordsPortable             (* UV-seam-aware portable texture coordinate prediction. *)
    | PredGeometricNormal               (* Local face-normal prediction for octahedral vertex normals. *)

  (* Semantic attribute role matching Draco `GeometryAttribute::Type`. *)
  datatype attr_kind =
      AttrPosition (* 3D spatial position attribute (`0`). *)
    | AttrNormal   (* Unit surface normal attribute (`1`). *)
    | AttrColor    (* RGB or RGBA vertex color attribute (`2`). *)
    | AttrTexCoord (* 2D texture coordinate attribute (`3`). *)
    | AttrGeneric  (* Arbitrary custom/skinning/tangent generic attribute (`4`). *)

  (* Decoded or encoded Draco attribute channel carrying its unique ID for glTF "KHR_draco_mesh_compression.attributes". *)
  type draco_attribute = {
    uniqueId : int,
    kind : attr_kind,
    components : int,
    normalized : bool,
    data : Mesh.custom_attr
  }

  (* Parsed Draco bitstream header metadata. *)
  type draco_header = {
    majorVersion : int,
    minorVersion : int,
    geometryKind : geometry_kind,
    method : encoding_method,
    hasMetadata : bool
  }

  (* Complete decoded Draco payload preserving attribute unique IDs for glTF mapping. *)
  type draco_payload = {
    header : draco_header,
    vertexCount : int,
    indices : int vector option,
    attributes : draco_attribute vector
  }

  (* Quantization and compression configuration for Draco encoding. *)
  type encode_options = {
    method : encoding_method,
    useValenceEdgeBreaker : bool,
    positionBits : int,
    normalBits : int,
    texcoordBits : int,
    colorBits : int,
    genericBits : int,
    octahedralNormals : bool,
    prediction : prediction_scheme
  }

  (* ---- Defaults, inspection, decoding, and encoding ---- *)

  (* Default balanced Draco encode options (valence EdgeBreaker, 14-bit pos, 10-bit octahedral normal, 12-bit UV). *)
  val defaultEncodeOptions : encode_options

  (* `inspectHeader bytes` parses and validates the 10-byte `DRACO` bitstream header without decoding payload. *)
  val inspectHeader : Word8Vector.vector -> draco_header

  (* `decodePayload limits bytes` decodes a `.drc` bitstream into `draco_payload`, enforcing `MeshIoLimits.limits`. *)
  val decodePayload : MeshIoLimits.limits -> Word8Vector.vector -> draco_payload

  (* `decodeMesh limits bytes` decodes a `.drc` triangle-mesh bitstream directly into `Mesh.t`. *)
  val decodeMesh : MeshIoLimits.limits -> Word8Vector.vector -> Mesh.t

  (* `decodePointCloud limits bytes` decodes a `.drc` point-cloud bitstream directly into `MeshPointCloud.t`. *)
  val decodePointCloud : MeshIoLimits.limits -> Word8Vector.vector -> MeshPointCloud.t

  (* `encodeMesh opts m` encodes `Mesh.t` into a Draco v2.2 `.drc` bitstream and returns its attribute unique-ID mapping. *)
  val encodeMesh : encode_options -> Mesh.t -> {
    bytes : Word8Vector.vector,
    attrIds : (string * int) list
  }

  (* `encodePointCloud opts pc` encodes `MeshPointCloud.t` into a Draco v2.2 `.drc` point-cloud bitstream. *)
  val encodePointCloud : encode_options -> MeshPointCloud.t -> Word8Vector.vector

  (* `readMeshFile limits path` loads a standalone `.drc` file from disk into `Mesh.t`. *)
  val readMeshFile : MeshIoLimits.limits -> string -> Mesh.t

  (* `writeMeshFile opts path m` writes `m` as a standalone `.drc` file. *)
  val writeMeshFile : encode_options -> string -> Mesh.t -> unit
end
