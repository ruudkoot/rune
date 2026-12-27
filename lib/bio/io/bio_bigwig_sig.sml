(* Pure-SML UCSC Binary Indexed (`bbi`) BigWig (`.bw`) and BigBed (`.bb`)
   reader and writer supporting little- and big-endian files, B+-tree
   chromosome dictionaries, R-tree 2D spatial indexes, multi-resolution zoom
   levels, and ZLIB-compressed data blocks over `ByteSource` / `ByteSink`.

   Area: Science and engineering *)
signature BIO_BIGWIG =
sig
  (* ---- Types ---- *)

  (* BBI file kind identified by magic number (`0x888FFC26` BigWig, `0x8789F2EB` BigBed). *)
  datatype file_kind =
      BigWig
    | BigBed

  (* Chromosome entry stored in the BBI B+-tree dictionary. *)
  type chrom_info = {
    name : string,
    id : int,
    size : Int64.int
  }

  (* Precomputed multi-resolution zoom-level descriptor. *)
  type zoom_level = {
    reductionLevel : int,
    dataOffset : IntInf.int,
    indexOffset : IntInf.int
  }

  (* Aggregate summary statistics for a genomic window or zoom bin. *)
  type summary = {
    region : BioCoord.region,
    validCount : Int64.int,
    minVal : real,
    maxVal : real,
    sumData : real,
    sumSquares : real,
    mean : real
  }

  (* Parsed BBI header metadata. *)
  type header = {
    kind : file_kind,
    version : int,
    chroms : chrom_info vector,
    zoomLevels : zoom_level vector,
    definedFieldCount : int,    (* BigBed BED column count (`3..12`); `0` for BigWig. *)
    fieldCount : int,           (* BigBed total field count including extra columns. *)
    autoSql : string option,    (* Optional AutoSQL schema text stored in BigBed. *)
    totalSummary : {
      basesCovered : Int64.int,
      minVal : real,
      maxVal : real,
      sumData : real,
      sumSquares : real
    }
  }

  (* One quantitative signal interval decoded from a BigWig file. *)
  type wig_interval = {
    region : BioCoord.region,
    value : real
  }

  (* One interval record decoded from a BigBed file. *)
  type bigbed_record = {
    region : BioCoord.region,
    rest : string               (* Tab-separated columns 4..N. *)
  }

  (* Configuration for writing BigWig or BigBed files. *)
  type write_config = {
    chromSizes : BioInterval.genome_sizes,
    blockSize : int,            (* Items per R-tree leaf block (default `256`). *)
    itemsPerSlot : int,         (* Items per data block (default `1024`). *)
    zoomLevels : int list,      (* Reduction factors; empty computes automatic powers of 4. *)
    compress : bool,
    autoSql : string option
  }

  (* Random-access BigWig / BigBed reader handle over a seekable `ByteSource.source`. *)
  type reader

  (* ---- Default Config & Reader API ---- *)

  (* `defaultWriteConfig chromSizes` returns default BigWig/BigBed write settings for `chromSizes`. *)
  val defaultWriteConfig : BioInterval.genome_sizes -> write_config

  (* `openReader lim src` reads and validates the BBI header, B+-tree, and R-tree root from `src`.

     Raises: `BioError.BioError` with `Format`, `Codec`, or `LimitExceeded`. *)
  val openReader : BioLimits.limits -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed BBI header metadata of `r`. *)
  val headerOf : reader -> header

  (* `queryWig (r, region)` returns all BigWig signal intervals overlapping `region`.

     Raises: `BioError.BioError` with `Format` if `r` is a BigBed file. *)
  val queryWig : reader * BioCoord.region -> wig_interval list

  (* `queryWigBins {region, bins} r` summarizes BigWig signal over `region` into `bins` equal-width bins using zoom levels when available.

     Raises: `BioError.BioError` with `InvalidArgument` if `bins <= 0`. *)
  val queryWigBins : {region : BioCoord.region, bins : int} -> reader -> summary vector

  (* `queryBigBed (r, region)` returns all BigBed records overlapping `region`.

     Raises: `BioError.BioError` with `Format` if `r` is a BigWig file. *)
  val queryBigBed : reader * BioCoord.region -> bigbed_record list

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* ---- Writers ---- *)

  (* `writeBigWig cfg (intervals, sink)` writes a valid indexed BigWig file (with B+-tree, R-tree, and zoom levels) to seekable `sink`.

     Raises: `BioError.BioError` on unsorted/overlapping intervals or unknown chromosomes. *)
  val writeBigWig : write_config -> wig_interval list * ByteSink.sink -> unit

  (* `writeBigBed cfg {definedFieldCount, fieldCount, records, sink}` writes a valid indexed BigBed file to seekable `sink`. *)
  val writeBigBed : write_config -> {
    definedFieldCount : int,
    fieldCount : int,
    records : bigbed_record list,
    sink : ByteSink.sink
  } -> unit
end
