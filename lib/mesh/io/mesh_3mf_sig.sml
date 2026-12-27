(* 3MF (3D Manufacturing Format Core 1.3 + Materials & Properties + Production
   extensions) reader and writer over `lib/zip` and `lib/xml` with strict
   ZIP-bomb, entry-count, and XML entity expansion defenses.

   Area: Graphics *)
signature MESH_3MF =
sig
  (* ---- Types ---- *)

  (* 3MF model physical length unit. *)
  datatype unit_3mf =
      Micron     (* 10^-6 meters (`"micron"`). *)
    | Millimeter (* 10^-3 meters (`"millimeter"`, 3MF default). *)
    | Centimeter (* 10^-2 meters (`"centimeter"`). *)
    | Inch       (* 0.0254 meters (`"inch"`). *)
    | Foot       (* 0.3048 meters (`"foot"`). *)
    | Meter      (* 1.0 meter (`"meter"`). *)

  (* Options controlling 3MF package decoding. *)
  type read_options = {
    limits : MeshIoLimits.limits,
    scaleToMeters : bool,
    loadTextures : bool
  }

  (* Options controlling 3MF package encoding. *)
  type write_options = {
    unit : unit_3mf,
    title : string option,
    designer : string option,
    compressLevel : int
  }

  (* Decoded 3MF model package pairing unit, metadata, scene graph, and optional textures. *)
  type model_3mf = {
    unit : unit_3mf,
    metadata : (string * string) list,
    scene : MeshScene.scene,
    images : Image.t option vector
  }

  (* ---- Codecs ---- *)

  (* Default 3MF read options (`MeshIoLimits.default`, `scaleToMeters = false`, `loadTextures = true`). *)
  val defaultReadOptions : read_options

  (* Default 3MF write options (`unit = Millimeter`, default Deflate compression). *)
  val defaultWriteOptions : write_options

  (* `unitToMeters u` returns the exact scale factor converting 3MF unit `u` into meters. *)
  val unitToMeters : unit_3mf -> real

  (* `decode opts bytes` validates and decodes a zipped `.3mf` package into `model_3mf`. *)
  val decode : read_options -> Word8Vector.vector -> model_3mf

  (* `decodeMesh opts bytes` decodes a `.3mf` package and flattens its `<build>` items into a single `Mesh.t`. *)
  val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t

  (* `encode opts model` writes `model` as a spec-compliant zipped `.3mf` OPC package. *)
  val encode : write_options -> model_3mf -> Word8Vector.vector

  (* `encodeMesh opts m` packages a single `Mesh.t` as a valid `.3mf` archive. *)
  val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector

  (* `readFile opts path` loads a `.3mf` file from disk. *)
  val readFile : read_options -> string -> model_3mf

  (* `writeFile opts path model` writes a `.3mf` archive to disk. *)
  val writeFile : write_options -> string -> model_3mf -> unit
end
