(* Princeton / CGAL / Thingi10K Object File Format (OFF, COFF, NOFF, CNOFF,
   STOFF, and binary OFF) reader and writer for `Mesh.t` and `PolyMesh.t`.

   Area: Graphics *)
signature MESH_OFF =
sig
  (* ---- Types ---- *)

  (* OFF format read configuration. *)
  type read_options = {
    limits : MeshIoLimits.limits,
    triangulateMode : PolyMesh.triangulate_mode
  }

  (* OFF format write configuration. *)
  type write_options = {
    binary : bool,
    writeNormals : bool,
    writeColors : bool,
    writeTexcoords : bool
  }

  (* ---- Codecs ---- *)

  (* Default OFF read options (`MeshIoLimits.default`, `Earcut`). *)
  val defaultReadOptions : read_options

  (* Default ASCII OFF write options. *)
  val defaultWriteOptions : write_options

  (* `decodePoly opts bytes` decodes ASCII or binary OFF/COFF/NOFF/CNOFF/STOFF into `PolyMesh.t`. *)
  val decodePoly : read_options -> Word8Vector.vector -> PolyMesh.t

  (* `decodeMesh opts bytes` decodes and triangulates OFF bytes into `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `encodePoly opts pm` serializes `PolyMesh.t` to OFF bytes. *)
  val encodePoly : write_options -> PolyMesh.t -> Word8Vector.vector

  (* `encodeMesh opts m` serializes `Mesh.t` to OFF bytes. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `readFile opts path` loads an OFF file from disk into `Mesh.t`. *)
  val readFile : read_options -> string -> Mesh.t

  (* `writeFile opts path m` writes `m` to disk as an OFF file. *)
  val writeFile : write_options -> string -> Mesh.t -> unit
end
