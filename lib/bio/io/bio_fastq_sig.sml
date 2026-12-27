(* Pure-SML FASTQ streaming reader/writer (plain, GZIP, and BGZF), synchronized
   paired-end I/O, quality-encoding detection, FastQC-style summary statistics,
   and read quality/adapter trimming.

   Area: Science and engineering *)
signature BIO_FASTQ =
sig
  (* ---- Types ---- *)

  (* A single FASTQ sequencing read pairing identifier, description, sequence, and qualities. *)
  type record = {
    id : string,
    description : string option,
    seq : BioSeq.seq,
    qual : BioSeq.qual
  }

  (* Configuration for FASTQ reading. *)
  type read_config = {
    alphabet : BioSeq.alphabet,
    qualEncoding : BioSeq.qual_encoding,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Per-cycle quality summary matching FastQC boxplots. *)
  type cycle_stats = {
    cycle : int,
    count : IntInf.int,
    mean : real,
    q10 : int,
    q25 : int,
    median : int,
    q75 : int,
    q90 : int
  }

  (* Aggregate read-set quality control summary computed in streaming memory. *)
  type qc_summary = {
    readCount : IntInf.int,
    totalBases : IntInf.int,
    minLength : int,
    maxLength : int,
    meanLength : real,
    gcFraction : real,
    q20Fraction : real,
    q30Fraction : real,
    perCycle : cycle_stats vector
  }

  (* Mutable O(1)-memory streaming FASTQ reader. *)
  type reader

  (* Mutable O(1)-memory streaming FASTQ writer. *)
  type writer

  (* Mutable O(1)-memory synchronized paired-end `(R1, R2)` FASTQ reader. *)
  type paired_reader

  (* ---- Default Configs & Detection ---- *)

  (* Default DNA Phred+33 strict FASTQ read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `detectQualEncoding recs` infers `Phred33`, `Phred64`, or `Solexa64` from raw quality byte ranges. *)
  val detectQualEncoding : string list -> BioSeq.qual_encoding option

  (* ---- Whole-Buffer & Streaming I/O ---- *)

  (* `parse cfg text` parses all FASTQ records in `text` under `cfg`.

     Raises: `BioError.BioError` on malformed 4-line records, sequence/quality length mismatches, or exceeded limits. *)
  val parse : read_config -> string -> record list

  (* `format enc recs` formats `recs` as FASTQ text under quality encoding `enc`. *)
  val format : BioSeq.qual_encoding -> record list -> string

  (* `openReader cfg src` opens a streaming FASTQ reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` reads the next FASTQ record, or `NONE` at EOF.

     Raises: `BioError.BioError` on syntax, alphabet, length-mismatch, or limit errors. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* `openWriter enc sink` opens a streaming FASTQ writer encoding qualities under `enc`. *)
  val openWriter : BioSeq.qual_encoding -> ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one FASTQ record to `w`, verifying `seq` and `qual` lengths match.

     Raises: `BioError.BioError` with `Format` if `BioSeq.length (#seq item) <> BioSeq.qualLength (#qual item)`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- Paired-End I/O, Trimming & QC ---- *)

  (* `openPairedReader cfg (src1, src2)` opens synchronized R1/R2 readers verifying matching read names (ignoring `/1` and `/2` suffixes). *)
  val openPairedReader : read_config -> ByteSource.source * ByteSource.source -> paired_reader

  (* `nextPair pr` reads the next synchronized `(r1, r2)` pair, or `NONE` if both streams hit EOF together.

     Raises: `BioError.BioError` with `Format` if one stream ends early or read IDs disagree. *)
  val nextPair : paired_reader -> (record * record) option

  (* `closePairedReader pr` closes both underlying readers. *)
  val closePairedReader : paired_reader -> unit

  (* `trimQuality {cutoff, minLength} item` applies Mott quality trimming and returns `NONE` if shorter than `minLength`. *)
  val trimQuality : {cutoff : int, minLength : int} -> record -> record option

  (* `summarizeReader r` streams all remaining reads from `r` in bounded memory and computes `qc_summary`. *)
  val summarizeReader : reader -> qc_summary
end
