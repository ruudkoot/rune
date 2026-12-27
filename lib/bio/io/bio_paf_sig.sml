(* Pure-SML minimap2 Pairwise mApping Format (PAF) streaming reader/writer,
   SAM-style typed auxiliary tags (`cg`, `tp`, `dv`, `NM`), and `cs` short/long
   difference-string parser and generator.

   Area: Science and engineering *)
signature BIO_PAF =
sig
  (* ---- Types ---- *)

  (* Single operation inside a minimap2 `cs` difference string. *)
  datatype cs_op =
      CsMatchLen of int           (* `:N`: `N` identical bases (short `cs`). *)
    | CsMatchSeq of string        (* `=ACGT`: exact matching sequence (long `cs`). *)
    | CsSub of char * char        (* `*ra`: substitution from reference `r` to query `a`. *)
    | CsIns of string             (* `+acgt`: insertion in query. *)
    | CsDel of string             (* `-acgt`: deletion from reference. *)
    | CsIntron of {
        donor : string,           (* 2-bp donor splice motif. *)
        length : int,             (* Intron length. *)
        acceptor : string         (* 2-bp acceptor splice motif. *)
      }                           (* `~gt123ag`: spliced intron. *)

  (* Single PAF alignment record (12 mandatory columns + optional typed tags). *)
  type record = {
    queryName : string,
    queryLength : Int64.int,
    querySpan : BioCoord.span,    (* 0-based half-open `[qstart, qend)`. *)
    strand : BioCoord.strand,     (* `Plus` or `Minus` relative strand. *)
    targetName : string,
    targetLength : Int64.int,
    targetSpan : BioCoord.span,   (* 0-based half-open `[tstart, tend)`. *)
    residueMatches : Int64.int,
    alignBlockLen : Int64.int,
    mapq : int,                   (* `0..255` (`255` = missing). *)
    tags : BioSam.aux_tag list
  }

  (* Configuration for PAF reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming PAF reader. *)
  type reader

  (* Mutable O(1)-memory streaming PAF writer. *)
  type writer

  (* ---- Default Config & Parsing ---- *)

  (* Strict default PAF read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `parse cfg text` parses all PAF records from `text`.

     Raises: `BioError.BioError` with `Format`, `Coordinate`, or `LimitExceeded`. *)
  val parse : read_config -> string -> record list

  (* `format recs` formats `recs` as tab-delimited PAF lines. *)
  val format : record list -> string

  (* `openReader cfg src` opens a streaming PAF reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` returns the next PAF record, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter sink` opens a streaming PAF writer to `sink`. *)
  val openWriter : ByteSink.sink -> writer

  (* `writeRecord (w, item)` writes one PAF record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- cs String, CIGAR & Region Helpers ---- *)

  (* `parseCs s` parses a minimap2 short or long `cs` difference string into `cs_op list`.

     Raises: `BioError.BioError` with `Format` on malformed `cs` syntax. *)
  val parseCs : string -> cs_op list

  (* `formatCs ops` formats `ops` as a minimap2 `cs` string. *)
  val formatCs : cs_op list -> string

  (* `cigarOf item` parses the `cg:Z` CIGAR tag of `item` if present. *)
  val cigarOf : record -> BioSam.cigar_op list option

  (* `targetRegion item` returns the target `BioCoord.region` of `item`. *)
  val targetRegion : record -> BioCoord.region

  (* `queryRegion item` returns the query `BioCoord.region` of `item`. *)
  val queryRegion : record -> BioCoord.region

  (* `blastIdentity item` computes `residueMatches / alignBlockLen` (or `0.0` if `alignBlockLen = 0`). *)
  val blastIdentity : record -> real
end
