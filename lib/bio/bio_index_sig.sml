(* Shared HTSlib / SAMv1 genomic indexing codecs and UCSC hierarchical binning
   math: `.fai` (FASTA index), `.bai` (BAM index), `.csi` (Coordinate-Sorted
   Index supporting >512 Mbp chromosomes), `.tbi` (Tabix generic BGZF index),
   and `.crai` (CRAM index).

   Area: Science and engineering *)
signature BIO_INDEX =
sig
  (* ---- Types ---- *)

  (* Single sequence entry in a `.fai` FASTA index. *)
  type fai_entry = {
    name : string,
    length : Int64.int,
    offset : IntInf.int,
    lineBases : int,
    lineBytes : int
  }

  (* Parsed `.fai` FASTA index. *)
  type fai = {
    entries : fai_entry vector
  }

  (* Contiguous BGZF virtual-offset chunk `[start, stop)`. *)
  type chunk = {
    start : BioBgzf.voffset,
    stop : BioBgzf.voffset
  }

  (* Single UCSC/HTSlib hierarchical bin with its sorted BGZF chunks. *)
  type bin = {
    binId : Word32.word,
    loffset : BioBgzf.voffset option, (* Set in CSI; `NONE` in BAI/TBI. *)
    chunks : chunk vector
  }

  (* Per-reference metadata stored in the pseudo-bin (`37450` in BAI/TBI or `(1 << (3 * depth + 3)) / 7` in CSI). *)
  type ref_meta = {
    unmappedBegin : BioBgzf.voffset,
    unmappedEnd : BioBgzf.voffset,
    mappedCount : Word64.word,
    unmappedCount : Word64.word
  }

  (* Per-reference index entry in a BAI, CSI, or TBI index. *)
  type ref_index = {
    bins : bin vector,
    linearOffsets : BioBgzf.voffset vector, (* Populated in BAI/TBI; empty in CSI. *)
    meta : ref_meta option
  }

  (* Tabix preset format flags stored in `.tbi` headers. *)
  datatype tbi_format =
      TbiGeneric  (* Generic tab-delimited format (`0`). *)
    | TbiSam      (* SAM format (`1`). *)
    | TbiVcf      (* VCF format (`2`). *)

  (* Parsed `.bai` BAM index. *)
  type bai = {
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  (* Parsed `.csi` Coordinate-Sorted Index with arbitrary `minShift` and `depth`. *)
  type csi = {
    minShift : int,
    depth : int,
    aux : Word8Vector.vector,
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  (* Parsed `.tbi` Tabix index for BGZF-compressed BED, GFF3/GTF, SAM, and VCF files. *)
  type tbi = {
    format : tbi_format,
    zeroBasedHalfOpen : bool,
    seqCol : int,
    begCol : int,
    endCol : int,
    metaChar : char,
    skipLines : int,
    names : string vector,
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  (* Single slice entry in a `.crai` CRAM index. *)
  type crai_entry = {
    refId : int,              (* `-1` for unmapped slices, `-2` for multi-ref slices. *)
    alignStart : Int64.int,   (* 1-based alignment start (`0` when unmapped). *)
    alignSpan : Int64.int,    (* Alignment span (`0` when unmapped). *)
    containerOffset : IntInf.int,
    sliceOffset : IntInf.int,
    sliceLength : IntInf.int
  }

  (* Parsed `.crai` CRAM index. *)
  type crai = {
    entries : crai_entry vector
  }

  (* ---- Hierarchical Binning Math ---- *)

  (* `reg2bin {minShift, depth} span` returns the smallest CSI/BAI bin enclosing 0-based half-open `span`. *)
  val reg2bin : {minShift : int, depth : int} -> BioCoord.span -> Word32.word

  (* `reg2bins {minShift, depth} span` returns all CSI/BAI bin IDs overlapping `span`. *)
  val reg2bins : {minShift : int, depth : int} -> BioCoord.span -> Word32.word list

  (* `mergeChunks chunks` sorts and merges overlapping or adjacent BGZF chunks for minimal seeks. *)
  val mergeChunks : chunk list -> chunk list

  (* ---- .fai Codecs ---- *)

  (* `parseFai text` parses a tab-separated `.fai` FASTA index.

     Raises: `BioError.BioError` with `Index` on malformed lines. *)
  val parseFai : string -> fai

  (* `formatFai idx` formats `idx` as a canonical `.fai` file. *)
  val formatFai : fai -> string

  (* `findFai (idx, name)` looks up contig `name` in `idx`. *)
  val findFai : fai * string -> fai_entry option

  (* ---- .bai Codecs & Queries ---- *)

  (* `decodeBai lim bytes` decodes a binary `.bai` file (`BAI\1`).

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeBai : BioLimits.limits -> Word8Vector.vector -> bai

  (* `encodeBai idx` serializes `idx` to binary `.bai` format. *)
  val encodeBai : bai -> Word8Vector.vector

  (* `queryBai (idx, refId, span)` returns merged BGZF chunks overlapping `(refId, span)`. *)
  val queryBai : bai * int * BioCoord.span -> chunk list

  (* ---- .csi Codecs & Queries ---- *)

  (* `decodeCsi lim bytes` decodes a BGZF-compressed binary `.csi` file (`CSI\1`).

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeCsi : BioLimits.limits -> Word8Vector.vector -> csi

  (* `encodeCsi idx` serializes `idx` to BGZF-compressed `.csi` format. *)
  val encodeCsi : csi -> Word8Vector.vector

  (* `queryCsi (idx, refId, span)` returns merged BGZF chunks overlapping `(refId, span)`. *)
  val queryCsi : csi * int * BioCoord.span -> chunk list

  (* ---- .tbi Codecs & Queries ---- *)

  (* `decodeTbi lim bytes` decodes a BGZF-compressed `.tbi` Tabix index (`TBI\1`).

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeTbi : BioLimits.limits -> Word8Vector.vector -> tbi

  (* `encodeTbi idx` serializes `idx` to BGZF-compressed `.tbi` format. *)
  val encodeTbi : tbi -> Word8Vector.vector

  (* `queryTbi (idx, chrom, span)` returns merged BGZF chunks overlapping `(chrom, span)`. *)
  val queryTbi : tbi * string * BioCoord.span -> chunk list

  (* ---- .crai Codecs & Queries ---- *)

  (* `decodeCrai lim bytes` decodes a GZIP-compressed or plain `.crai` CRAM index.

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeCrai : BioLimits.limits -> Word8Vector.vector -> crai

  (* `encodeCrai idx` serializes `idx` to GZIP-compressed `.crai` format. *)
  val encodeCrai : crai -> Word8Vector.vector

  (* `queryCrai (idx, refId, span)` returns all CRAM slices overlapping `(refId, span)`. *)
  val queryCrai : crai * int * BioCoord.span -> crai_entry list
end
