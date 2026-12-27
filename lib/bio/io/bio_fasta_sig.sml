(* Pure-SML FASTA streaming and indexed random-access reader/writer supporting
   plain, GZIP, and BGZF inputs, `.fai` + `.gzi` O(1) region fetching, and
   GA4GH Refget / SAM `@SQ M5` MD5 sequence digests.

   Area: Science and engineering *)
signature BIO_FASTA =
sig
  (* ---- Types ---- *)

  (* A single FASTA record pairing identifier, optional description, and sequence. *)
  type record = {
    id : string,
    description : string option,
    seq : BioSeq.seq
  }

  (* Configuration for FASTA reading. *)
  type read_config = {
    alphabet : BioSeq.alphabet,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Configuration for FASTA writing. *)
  type write_config = {
    lineWidth : int option  (* `SOME 60` or `SOME 80` wraps sequence lines; `NONE` writes one line per record. *)
  }

  (* Mutable O(1)-memory streaming FASTA reader over plain, GZIP, or BGZF input. *)
  type reader

  (* Mutable O(1)-memory streaming FASTA writer. *)
  type writer

  (* Random-access indexed FASTA handle backed by `.fai` (and optional `.gzi` for BGZF FASTA). *)
  type indexed

  (* ---- Default Configs ---- *)

  (* Default DNA strict FASTA read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* Default FASTA write config wrapping lines at 60 bases. *)
  val defaultWriteConfig : write_config

  (* ---- Whole-Buffer & Streaming I/O ---- *)

  (* `parse cfg text` parses all FASTA records in `text` under `cfg`.

     Raises: `BioError.BioError` on malformed headers, invalid alphabet symbols, or exceeded limits. *)
  val parse : read_config -> string -> record list

  (* `format cfg recs` formats `recs` as a FASTA string under `cfg`. *)
  val format : write_config -> record list -> string

  (* `openReader cfg src` opens a streaming FASTA reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` reads and returns the next FASTA record, or `NONE` at EOF.

     Raises: `BioError.BioError` on format, alphabet, or limit errors. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* `openWriter cfg sink` opens a streaming FASTA writer to `sink`. *)
  val openWriter : write_config -> ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one FASTA record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- Indexed O(1) Random Access & Refget MD5 ---- *)

  (* `buildIndex lim src` scans plain or BGZF FASTA `src` in O(1) memory to produce its `.fai` (and `.gzi` if BGZF).

     Raises: `BioError.BioError` if sequence line widths are inconsistent (required by `.fai`). *)
  val buildIndex : BioLimits.limits -> ByteSource.source -> {
    fai : BioIndex.fai,
    gzi : BioBgzf.gzi_index option
  }

  (* `openIndexed cfg {source, fai, gzi}` opens an O(1) random-access FASTA reader.

     Raises: `BioError.BioError` if `source` is BGZF without `gzi` or if `source` is non-BGZF GZIP. *)
  val openIndexed : read_config -> {
    source : ByteSource.source,
    fai : BioIndex.fai,
    gzi : BioBgzf.gzi_index option
  } -> indexed

  (* `indexOf idx` returns the `.fai` table of `idx`. *)
  val indexOf : indexed -> BioIndex.fai

  (* `fetch (idx, region)` fetches the exact subsequence for `region`, reverse-complementing when `strand = Minus`.

     Raises: `BioError.BioError` with `Coordinate` or `Index` if the contig is missing or span exceeds contig length. *)
  val fetch : indexed * BioCoord.region -> BioSeq.seq

  (* `closeIndexed idx` releases handles associated with `idx`. *)
  val closeIndexed : indexed -> unit

  (* `toRefSource idx` adapts an indexed FASTA handle for `BioPileup.config` `#reference`. *)
  val toRefSource : indexed -> BioPileup.ref_source

  (* `seqMd5 s` computes the lowercase 32-hex SAM `@SQ M5` / GA4GH Refget MD5 digest (uppercase ASCII, whitespace stripped). *)
  val seqMd5 : BioSeq.seq -> string
end
