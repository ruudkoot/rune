(* Pure-SML Binary Call Format (BCF 2.2) reader, writer, `.csi` random-access
   query engine, and on-the-fly `.csi` builder over `BioBgzf` and `BioVcf`.

   Supports BCF typed binary vectors (Int8, Int16, Int32, Float32, Char),
   missing and end-of-vector sentinels, header `IDX` dictionary lookup, and
   bit-packed phased/unphased genotype (`GT`) vectors.

   Area: Science and engineering *)
signature BIO_BCF =
sig
  (* ---- Types ---- *)

  (* Configuration for BCF reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Configuration for BCF writing. *)
  type write_config = {
    level : Deflate.level,
    buildCsi : {minShift : int, depth : int} option
  }

  (* Mutable O(1)-memory streaming and seekable BCF 2.2 reader. *)
  type reader

  (* Mutable O(1)-memory streaming BCF 2.2 writer. *)
  type writer

  (* ---- Default Configs ---- *)

  (* Strict default BCF read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* Default BCF write config (`Deflate.Default`, no index). *)
  val defaultWriteConfig : write_config

  (* ---- Streaming & Indexed BCF Reading ---- *)

  (* `openReader cfg src` validates BCF magic (`BCF\2\2` or `BCF\2\1`), decodes the header and `IDX` tables, and opens `r`.

     Raises: `BioError.BioError` with `Format`, `Codec`, `Checksum`, or `LimitExceeded`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed `BioVcf.header` of `r`. *)
  val headerOf : reader -> BioVcf.header

  (* `nextRecord r` decodes the next BCF variant record into `BioVcf.record`, or `NONE` at EOF. *)
  val nextRecord : reader -> BioVcf.record option

  (* `currentVoffset r` returns the BGZF virtual offset of the next BCF record. *)
  val currentVoffset : reader -> BioBgzf.voffset

  (* `queryRegion (r, csi, reg)` seeks via `csi` and returns all BCF records overlapping `reg`. *)
  val queryRegion : reader * BioIndex.csi * BioCoord.region -> BioVcf.record list

  (* `closeReader r` closes `r` and its underlying `BioBgzf.reader`. *)
  val closeReader : reader -> unit

  (* ---- Streaming Writing & Indexing ---- *)

  (* `openWriter cfg (hdr, sink)` writes the BCF 2.2 header and opens a streaming BGZF BCF writer. *)
  val openWriter : write_config -> BioVcf.header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` encodes `item` into compact binary BCF 2.2 layout and streams it to `w`. *)
  val writeRecord : writer * BioVcf.record -> unit

  (* `finishWriter w` flushes BGZF with EOF marker, closes `w`, and returns the built `.csi` index if requested. *)
  val finishWriter : writer -> BioIndex.csi option

  (* `buildCsi cfg {minShift, depth} src` scans a coordinate-sorted BCF in O(1) memory to build a `.csi` index. *)
  val buildCsi : read_config -> {minShift : int, depth : int} -> ByteSource.source -> BioIndex.csi
end
