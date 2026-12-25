(* ASCII and binary little-endian STL reader, writer, validator, and O(1)-memory
   streaming codec with VisCAM/Materialise 15-bit per-facet color support and
   strict binary-vs-ASCII auto-detection.

   Area: Graphics *)
signature MESH_STL =
sig
  (* ---- Types ---- *)

  (* STL serialization encoding. *)
  datatype stl_format =
      StlAscii  (* Human-readable `solid ... endsolid` text format. *)
    | StlBinary (* Compact 80-byte header + uint32 count + 50-byte facet records. *)

  (* Single raw STL triangle facet with stored normal and 16-bit binary attribute word. *)
  type facet = {
    normal : Geom3d.vec3,
    v0 : Geom3d.point3,
    v1 : Geom3d.point3,
    v2 : Geom3d.point3,
    attr : Word16.word
  }

  (* Options controlling STL reading. *)
  type read_options = {
    limits : MeshIoLimits.limits,
    weldTolerance : real option,
    decodeVisCamColors : bool,
    strictCounts : bool
  }

  (* Options controlling STL writing. *)
  type write_options = {
    format : stl_format,
    header : string,
    encodeVisCamColors : bool
  }

  (* ---- Defaults and whole-buffer codecs ---- *)

  (* Default STL read options (`MeshIoLimits.default`, exact vertex welding `SOME 0.0`, `strictCounts = true`). *)
  val defaultReadOptions : read_options

  (* Default binary STL write options. *)
  val defaultWriteOptions : write_options

  (* `detectFormat bytes` determines whether `bytes` is `StlAscii` or `StlBinary` (handling binary headers beginning with `"solid "`). *)
  val detectFormat : Word8Vector.vector -> stl_format

  (* `decode opts bytes` parses an ASCII or binary STL buffer into `Mesh.t`. *)
  val decode : read_options -> Word8Vector.vector -> Mesh.t

  (* `decodeString opts text` parses an ASCII STL string into `Mesh.t`. *)
  val decodeString : read_options -> string -> Mesh.t

  (* `encode opts m` encodes `m` to ASCII or binary STL bytes. *)
  val encode : write_options -> Mesh.t -> Word8Vector.vector

  (* `encodeString {solidName} m` encodes `m` to an ASCII STL string. *)
  val encodeString : {solidName : string} -> Mesh.t -> string

  (* `readFile opts path` loads an STL file via `ByteSource.fromFile`. *)
  val readFile : read_options -> string -> Mesh.t

  (* `writeFile opts path m` writes `m` to `path` via `ByteSink.toFile`. *)
  val writeFile : write_options -> string -> Mesh.t -> unit

  (* ---- O(1)-memory streaming codecs ---- *)

  (* `streamRead opts src f acc` folds over every facet of an ASCII or binary STL `ByteSource.source` in O(1) memory. *)
  val streamRead : read_options -> ByteSource.source -> (facet * 'a -> 'a) -> 'a -> 'a

  (* `streamWrite opts {triangleCount, writeFacets} sink` streams STL facets into `ByteSink.sink` in O(1) memory, backpatching the binary count if needed. *)
  val streamWrite : write_options -> {
    triangleCount : int option,
    writeFacets : (facet -> unit) -> unit
  } -> ByteSink.sink -> unit
end
