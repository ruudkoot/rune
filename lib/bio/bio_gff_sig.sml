(* Pure-SML GFF3 (Sequence Ontology) and GTF (GFF2) streaming and Tabix-indexed
   reader/writer, cycle-safe `ID`/`Parent` gene-transcript-exon-CDS hierarchy
   assembler, and spliced transcript / CDS sequence extractor over `BioFasta`.

   All 1-based closed GFF3/GTF start/end coordinates are converted into
   validated 0-based half-open `BioCoord.region` values on parse and converted
   back on write.

   Area: Science and engineering *)
signature BIO_GFF =
sig
  (* ---- Types ---- *)

  (* Supported annotation dialects. *)
  datatype dialect =
      Gff3  (* GFF3 (`key=val;key2=v1,v2` with RFC 3986 percent-encoding). *)
    | Gtf   (* GTF / GFF2 (`key "val";` with `gene_id` / `transcript_id`). *)

  (* Single GFF3 or GTF annotation feature record. *)
  type record = {
    region : BioCoord.region,
    source : string,
    featureType : string,
    score : real option,
    phase : int option,            (* CDS reading-frame phase `0`, `1`, or `2`. *)
    attributes : (string * string list) list
  }

  (* GFF3 directive line (`##gff-version`, `##sequence-region`, `###`, etc.). *)
  datatype directive =
      GffVersion of string
    | SequenceRegion of {chrom : string, span : BioCoord.span}
    | SyncMarker
    | OtherDirective of string * string

  (* Assembled transcript model grouping ordered exons, CDS segments, and UTRs. *)
  type transcript = {
    id : string,
    parentGeneId : string option,
    feature : record,
    exons : record list,
    cds : record list,
    utr5 : record list,
    utr3 : record list
  }

  (* Assembled gene locus grouping child transcripts and unattached features. *)
  type gene_model = {
    id : string,
    name : string option,
    feature : record,
    transcripts : transcript list
  }

  (* Configuration for GFF3/GTF parsing. *)
  type read_config = {
    dialect : dialect,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming GFF3/GTF reader. *)
  type reader

  (* Mutable O(1)-memory streaming GFF3/GTF writer. *)
  type writer

  (* ---- Default Config & Attribute Helpers ---- *)

  (* Strict GFF3 default read config with `BioLimits.defaultLimits`. *)
  val defaultGff3Config : read_config

  (* Strict GTF default read config with `BioLimits.defaultLimits`. *)
  val defaultGtfConfig : read_config

  (* `attrFirst (item, key)` returns the first attribute value for `key`, if present. *)
  val attrFirst : record * string -> string option

  (* `attrValues (item, key)` returns all comma/repeated attribute values for `key`. *)
  val attrValues : record * string -> string list

  (* ---- Parsing, Formatting & Streaming ---- *)

  (* `parse cfg text` parses directives and feature records from `text`, stopping before any `##FASTA` trailer.

     Raises: `BioError.BioError` with `Format`, `Coordinate`, or `LimitExceeded`. *)
  val parse : read_config -> string -> {directives : directive list, records : record list}

  (* `format d {directives, records}` formats directives and records in dialect `d`. *)
  val format : dialect -> {directives : directive list, records : record list} -> string

  (* `openReader cfg src` opens a streaming GFF3/GTF reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` reads the next annotation feature record, or `NONE` at EOF or `##FASTA`. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter d sink` opens a streaming GFF3/GTF writer in dialect `d`. *)
  val openWriter : dialect -> ByteSink.sink -> writer

  (* `writeRecord (w, item)` writes one feature record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- Gene Hierarchy, Sequence Extraction & Tabix ---- *)

  (* `buildGeneModels lim recs` resolves `ID`/`Parent` (GFF3) or `gene_id`/`transcript_id` (GTF) links into cycle-checked gene models.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded` on cyclic `Parent` links or excessive hierarchy depth. *)
  val buildGeneModels : BioLimits.limits -> record list -> gene_model list

  (* `extractTranscriptSeq (fasta, tx)` fetches and splices all exons of `tx` in transcript 5'-to-3' orientation. *)
  val extractTranscriptSeq : BioFasta.indexed * transcript -> BioSeq.seq

  (* `extractCdsSeq (fasta, tx)` fetches and splices CDS segments of `tx`, applying initial phase and reverse-complementing on `-` strand. *)
  val extractCdsSeq : BioFasta.indexed * transcript -> BioSeq.seq

  (* `toEntries recs` lifts GFF/GTF records into `BioInterval.entry` values. *)
  val toEntries : record list -> record BioInterval.entry list

  (* `queryTabix cfg {source, index, region}` queries a BGZF+Tabix-indexed GFF3/GTF file for records overlapping `region`. *)
  val queryTabix : read_config -> {
    source : ByteSource.source,
    index : BioIndex.tbi,
    region : BioCoord.region
  } -> record list
end
