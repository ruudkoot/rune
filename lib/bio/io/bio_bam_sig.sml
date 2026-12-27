(* Pure-SML SAMv1 Binary Alignment/Map (BAM) reader, writer, `.bai`/`.csi`
   random-access query engine, on-the-fly index builder, and `flagstat` /
   `idxstats` QC summaries over `BioBgzf` and `BioSam`.

   Area: Science and engineering *)
signature BIO_BAM =
sig
  (* ---- Types ---- *)

  (* Configuration for BAM reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Index kind built on the fly during streaming BAM writing. *)
  datatype write_index =
      WriteIndexNone
    | WriteIndexBai
    | WriteIndexCsi of {minShift : int, depth : int}

  (* Configuration for BAM writing. *)
  type write_config = {
    level : Deflate.level,
    index : write_index
  }

  (* Built index returned by `finishWriter` when requested. *)
  datatype built_index =
      BuiltNone
    | BuiltBai of BioIndex.bai
    | BuiltCsi of BioIndex.csi

  (* Random-access index handle accepted by `queryRegion`. *)
  datatype index_handle =
      BaiIndex of BioIndex.bai
    | CsiIndex of BioIndex.csi

  (* `samtools flagstat`-compatible alignment flag breakdown. *)
  type flagstat = {
    total : IntInf.int,
    primary : IntInf.int,
    secondary : IntInf.int,
    supplementary : IntInf.int,
    duplicates : IntInf.int,
    mapped : IntInf.int,
    paired : IntInf.int,
    read1 : IntInf.int,
    read2 : IntInf.int,
    properlyPaired : IntInf.int,
    withItselfAndMateMapped : IntInf.int,
    singletons : IntInf.int,
    mateDiffChr : IntInf.int,
    qcFailed : IntInf.int
  }

  (* `samtools idxstats`-compatible per-reference mapped/unmapped count row. *)
  type idxstats_row = {
    refName : string,
    refLength : Int64.int,
    mapped : Word64.word,
    unmapped : Word64.word
  }

  (* Mutable O(1)-memory streaming and seekable BAM reader. *)
  type reader

  (* Mutable O(1)-memory streaming BAM writer. *)
  type writer

  (* ---- Default Configs ---- *)

  (* Strict default BAM read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* Default BAM write config (`Deflate.Default`, `WriteIndexNone`). *)
  val defaultWriteConfig : write_config

  (* ---- Streaming & Random-Access BAM Reading ---- *)

  (* `openReader cfg src` validates BAM magic (`BAM\1`), parses the SAM header and binary reference dictionary, and opens `r`.

     Raises: `BioError.BioError` with `Format`, `Codec`, `Checksum`, or `LimitExceeded`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed `BioSam.header` of `r`. *)
  val headerOf : reader -> BioSam.header

  (* `nextRecord r` decodes the next BAM record in O(1) memory, or `NONE` at EOF.

     Raises: `BioError.BioError` on malformed CIGAR, auxiliary tags, or exceeded caps. *)
  val nextRecord : reader -> BioSam.record option

  (* `currentVoffset r` returns the BGZF virtual offset of the next BAM record to be read. *)
  val currentVoffset : reader -> BioBgzf.voffset

  (* `queryRegion (r, idx, reg)` seeks through merged BGZF chunks from `idx` and returns all records overlapping `reg`.

     Raises: `BioError.BioError` with `Index` or `Coordinate` if the contig is absent from the BAM header. *)
  val queryRegion : reader * index_handle * BioCoord.region -> BioSam.record list

  (* `closeReader r` closes `r` and its underlying `BioBgzf.reader`. *)
  val closeReader : reader -> unit

  (* ---- Streaming BAM Writing & Index Building ---- *)

  (* `openWriter cfg (hdr, sink)` writes the BAM header and reference table to `sink` via BGZF. *)
  val openWriter : write_config -> BioSam.header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` encodes and streams `item` (including long CIGAR `CG:B,I` support for >65,535 ops). *)
  val writeRecord : writer * BioSam.record -> unit

  (* `finishWriter w` flushes BGZF with EOF marker, closes `w`, and returns any requested `.bai` or `.csi` index. *)
  val finishWriter : writer -> built_index

  (* `buildBai cfg src` scans a coordinate-sorted BAM in O(1) memory and constructs its `.bai` index. *)
  val buildBai : read_config -> ByteSource.source -> BioIndex.bai

  (* `buildCsi cfg {minShift, depth} src` scans a coordinate-sorted BAM in O(1) memory and constructs its `.csi` index. *)
  val buildCsi : read_config -> {minShift : int, depth : int} -> ByteSource.source -> BioIndex.csi

  (* ---- QC & Index Summaries ---- *)

  (* `computeFlagstat r` streams all remaining records of `r` in O(1) memory to compute `flagstat`. *)
  val computeFlagstat : reader -> flagstat

  (* `idxstats (hdr, idx)` computes O(1) `samtools idxstats` counts directly from BAI or CSI pseudo-bin metadata. *)
  val idxstats : BioSam.header * index_handle -> idxstats_row list
end
