(* Pure-SML UCSC BED (BED3 through BED12), bedGraph, ENCODE narrowPeak, and
   broadPeak streaming and Tabix/CSI-indexed reader/writer over 0-based
   half-open `BioCoord.region` intervals.

   Area: Science and engineering *)
signature BIO_BED =
sig
  (* ---- Types ---- *)

  (* 8-bit RGB display color stored in BED9+ `itemRgb`. *)
  type rgb = {r : int, g : int, b : int}

  (* Single sub-exon block within a BED12 record (`start` is 0-based relative to record start). *)
  type block = {
    relStart : Int64.int,
    size : Int64.int
  }

  (* General BED3 through BED12 record with optional extra columns. *)
  type record = {
    region : BioCoord.region,
    name : string option,
    score : real option,
    thickSpan : BioCoord.span option,
    itemRgb : rgb option,
    blocks : block list option,
    extraFields : string list
  }

  (* Quantitative bedGraph interval record. *)
  type bedgraph_record = {
    region : BioCoord.region,
    value : real
  }

  (* ENCODE narrowPeak (BED6+4) ChIP-seq / ATAC-seq peak record. *)
  type narrow_peak = {
    region : BioCoord.region,
    name : string,
    score : int,
    signalValue : real,
    pValue : real,
    qValue : real,
    peakOffset : Int64.int option (* 0-based offset of summit from `start`, or `NONE` for `-1`. *)
  }

  (* ENCODE broadPeak (BED6+3) record. *)
  type broad_peak = {
    region : BioCoord.region,
    name : string,
    score : int,
    signalValue : real,
    pValue : real,
    qValue : real
  }

  (* Configuration for BED parsing. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming BED reader (supports plain, GZIP, and BGZF). *)
  type reader

  (* Mutable O(1)-memory streaming BED writer. *)
  type writer

  (* ---- Default Config ---- *)

  (* Strict default BED read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* ---- BED3-12 I/O ---- *)

  (* `parse cfg text` parses BED3-12 records from `text`, skipping `track`/`browser`/`#` headers.

     Raises: `BioError.BioError` with `Format`, `Coordinate`, or `LimitExceeded`. *)
  val parse : read_config -> string -> record list

  (* `format recs` serializes `recs` as tab-delimited BED lines. *)
  val format : record list -> string

  (* `openReader cfg src` opens a streaming BED reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` returns the next BED record, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* `openWriter sink` opens a streaming BED writer to `sink`. *)
  val openWriter : ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one BED record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- bedGraph, narrowPeak & broadPeak ---- *)

  (* `parseBedGraph cfg text` parses bedGraph signal intervals from `text`. *)
  val parseBedGraph : read_config -> string -> bedgraph_record list

  (* `formatBedGraph recs` formats `recs` as 4-column tab-delimited bedGraph text. *)
  val formatBedGraph : bedgraph_record list -> string

  (* `parseNarrowPeak cfg text` parses ENCODE narrowPeak records from `text`. *)
  val parseNarrowPeak : read_config -> string -> narrow_peak list

  (* `formatNarrowPeak recs` formats `recs` as 10-column narrowPeak text. *)
  val formatNarrowPeak : narrow_peak list -> string

  (* `parseBroadPeak cfg text` parses ENCODE broadPeak records from `text`. *)
  val parseBroadPeak : read_config -> string -> broad_peak list

  (* `formatBroadPeak recs` formats `recs` as 9-column broadPeak text. *)
  val formatBroadPeak : broad_peak list -> string

  (* ---- BED12 Expansion, Tabix Query & BioInterval Bridge ---- *)

  (* `expandBlocks item` expands a BED12 record's `blocks` into absolute genomic exon regions (or `[#region item]` if no blocks). *)
  val expandBlocks : record -> BioCoord.region list

  (* `toEntries recs` lifts BED records into `BioInterval.entry` values for interval algebra. *)
  val toEntries : record list -> record BioInterval.entry list

  (* `queryTabix cfg {source, index, region}` performs an indexed BGZF+Tabix region query on a BED file. *)
  val queryTabix : read_config -> {
    source : ByteSource.source,
    index : BioIndex.tbi,
    region : BioCoord.region
  } -> record list
end
