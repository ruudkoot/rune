(* Pure-SML GA4GH CRAM v3.0 and v3.1 reader, writer, and `.crai` indexed
   random-access query engine over `BioSam.record`.

   Implements CRAM container/compression-header/slice/block framing, ITF8 and
   LTF8 varints, reference-based differential feature coding with MD5 checks
   (supporting external `BioFasta.indexed` and embedded reference slices), and
   every CRAM 3.0 + 3.1 block entropy codec: raw, GZIP, BZip2, LZMA (via
   `lib/compress`), rANS 4x8 (order-0/1), rANS Nx16 (order-0/1, RLE, bit-pack,
   stripe), adaptive arithmetic coder, FQZComp quality codec, and name
   tokenizer (`tok3`).

   Area: Science and engineering *)
signature BIO_CRAM =
sig
  (* ---- Types ---- *)

  (* Supported CRAM format versions. *)
  datatype version =
      Cram3_0  (* CRAM v3.0 (raw, gzip, bzip2, lzma, rANS 4x8). *)
    | Cram3_1  (* CRAM v3.1 (adds rANS Nx16, adaptive arithmetic, FQZComp, tok3). *)

  (* Reference-sequence resolution strategy for decoding or encoding CRAM slices. *)
  datatype ref_source =
      NoReference                       (* Reference-free / unmapped or embedded-ref slices only. *)
    | IndexedFasta of BioFasta.indexed  (* Indexed FASTA reference checked against slice MD5. *)
    | RefResolver of (string * string option -> BioSeq.seq option) (* Custom `(refName, md5)` callback. *)

  (* CRAM compression profile controlling which block codecs the writer uses. *)
  datatype profile =
      ProfileFast    (* rANS 4x8 / raw for low CPU overhead. *)
    | ProfileNormal  (* Balanced CRAM 3.0/3.1 codecs (rANS + gzip + tok3/fqzcomp in 3.1). *)
    | ProfileSmall   (* Maximum compression enabling bzip2 / lzma / rANS Nx16 / FQZComp / arithmetic. *)

  (* Configuration for CRAM reading. *)
  type read_config = {
    reference : ref_source,
    verifySliceMd5 : bool,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Configuration for CRAM writing. *)
  type write_config = {
    version : version,
    profile : profile,
    reference : ref_source,
    embedReference : bool,
    recordsPerSlice : int,
    slicesPerContainer : int,
    buildCrai : bool
  }

  (* Mutable O(1)-container-memory streaming and seekable CRAM reader. *)
  type reader

  (* Mutable streaming CRAM writer. *)
  type writer

  (* ---- Default Configs ---- *)

  (* `defaultReadConfig refSrc` returns strict CRAM read settings with MD5 verification enabled. *)
  val defaultReadConfig : ref_source -> read_config

  (* `defaultWriteConfig refSrc` returns CRAM 3.0 `ProfileNormal` write settings (`10000` records/slice). *)
  val defaultWriteConfig : ref_source -> write_config

  (* ---- Streaming & Indexed Reading ---- *)

  (* `openReader cfg src` validates the 26-byte CRAM file definition, parses the SAM header container, and opens `r`.

     Raises: `BioError.BioError` with `Format`, `Codec`, `Unsupported`, or `LimitExceeded`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `versionOf r` returns the CRAM version (`Cram3_0` or `Cram3_1`) read from the file definition. *)
  val versionOf : reader -> version

  (* `headerOf r` returns the parsed `BioSam.header` of `r`. *)
  val headerOf : reader -> BioSam.header

  (* `nextRecord r` decodes the next alignment record across containers and slices, or `NONE` at EOF.

     Raises: `BioError.BioError` with `Codec`, `Checksum`, `ReferenceMismatch`, or `LimitExceeded`. *)
  val nextRecord : reader -> BioSam.record option

  (* `queryRegion (r, crai, reg)` seeks only to slices intersecting `reg` via `crai` and returns overlapping records. *)
  val queryRegion : reader * BioIndex.crai * BioCoord.region -> BioSam.record list

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* ---- Streaming Writing & Indexing ---- *)

  (* `openWriter cfg (hdr, sink)` writes the CRAM file definition and SAM header container to `sink`. *)
  val openWriter : write_config -> BioSam.header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` buffers `item` into the active slice, flushing containers automatically. *)
  val writeRecord : writer * BioSam.record -> unit

  (* `finishWriter w` flushes remaining records, emits the CRAM EOF container, closes `w`, and returns `.crai` if `buildCrai = true`. *)
  val finishWriter : writer -> BioIndex.crai option

  (* `buildCrai lim src` scans CRAM container and slice headers without decoding payloads to produce a `.crai` index. *)
  val buildCrai : BioLimits.limits -> ByteSource.source -> BioIndex.crai
end
