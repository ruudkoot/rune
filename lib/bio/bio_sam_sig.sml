(* Unified SAMv1 alignment data model, bit-flags, CIGAR algebra, typed
   auxiliary tags, and streaming SAM text reader/writer.

   `BioSam.header` and `BioSam.record` are the single canonical alignment types
   shared across `BioSam`, `BioBam`, `BioCram`, and `BioPileup`. All reference
   coordinates are stored internally as validated 0-based `BioCoord.pos` /
   `BioCoord.region` values and converted at the 1-based SAM text boundary.

   Area: Science and engineering *)
signature BIO_SAM =
sig
  (* ---- Header Types ---- *)

  (* SAM `@HD SO` sort order tag. *)
  datatype sort_order =
      SortUnknown
    | SortUnsorted
    | SortQueryname
    | SortCoordinate

  (* SAM `@SQ` reference sequence dictionary entry. *)
  type ref_seq = {
    name : string,
    length : Int64.int,
    md5 : string option,
    uri : string option,
    extra : (string * string) list
  }

  (* SAM `@RG` read group entry. *)
  type read_group = {
    id : string,
    tags : (string * string) list
  }

  (* SAM `@PG` program entry. *)
  type program = {
    id : string,
    tags : (string * string) list
  }

  (* Parsed SAM/BAM/CRAM header shared across all alignment codecs. *)
  type header = {
    version : string,
    sortOrder : sort_order,
    groupOrder : string option,
    refSeqs : ref_seq vector,
    readGroups : read_group list,
    programs : program list,
    comments : string list
  }

  (* ---- CIGAR, Flags & Auxiliary Tags ---- *)

  (* SAMv1 CIGAR operation (`MIDNSHP=X`). *)
  datatype cigar_op =
      Match of int    (* `M`: alignment match (sequence match or mismatch). *)
    | Ins of int      (* `I`: insertion to the reference. *)
    | Del of int      (* `D`: deletion from the reference. *)
    | RefSkip of int  (* `N`: skipped region from the reference (intron). *)
    | SoftClip of int (* `S`: soft clipping (clipped bases present in `seq`). *)
    | HardClip of int (* `H`: hard clipping (clipped bases absent from `seq`). *)
    | Pad of int      (* `P`: silent deletion from padded reference. *)
    | SeqMatch of int (* `=`: exact sequence match. *)
    | SeqDiff of int  (* `X`: sequence mismatch. *)

  (* Typed SAMv1 auxiliary tag array (`B:<type>,...`). *)
  datatype aux_array =
      ArrI8 of int vector
    | ArrU8 of Word8Vector.vector
    | ArrI16 of int vector
    | ArrU16 of int vector
    | ArrI32 of Int32.int vector
    | ArrU32 of Word32.word vector
    | ArrF32 of real vector

  (* Typed SAMv1 optional auxiliary tag payload (`A`/`i`/`f`/`Z`/`H`/`B`). *)
  datatype aux_value =
      AuxChar of char
    | AuxInt of Int64.int
    | AuxFloat of real
    | AuxString of string
    | AuxHex of Word8Vector.vector
    | AuxArray of aux_array

  (* Single optional auxiliary tag `(twoCharTag, value)`. *)
  type aux_tag = string * aux_value

  (* Canonical HTS alignment record shared by `BioSam`, `BioBam`, and `BioCram`. *)
  type record = {
    qname : string,
    flag : Word16.word,
    refId : int option,            (* 0-based index into `#refSeqs header`, or `NONE` if unmapped. *)
    pos : BioCoord.pos option,     (* 0-based leftmost mapping position on reference, or `NONE`. *)
    mapq : int option,             (* Mapping quality `0..254`, or `NONE` for unavailable (`255`). *)
    cigar : cigar_op list,
    mateRefId : int option,
    matePos : BioCoord.pos option,
    tlen : Int64.int,
    seq : BioSeq.seq option,       (* `NONE` for SAM `*`. *)
    qual : BioSeq.qual option,     (* `NONE` for SAM `*`. *)
    aux : aux_tag list
  }

  (* Configuration for SAM text parsing. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming SAM text reader. *)
  type reader

  (* Mutable O(1)-memory streaming SAM text writer. *)
  type writer

  (* ---- Flag Bit Constants & Predicates ---- *)

  (* SAM flag `0x1`: template having multiple segments in sequencing. *)
  val flagPaired : Word16.word

  (* SAM flag `0x2`: each segment properly aligned according to the aligner. *)
  val flagProperPair : Word16.word

  (* SAM flag `0x4`: segment unmapped. *)
  val flagUnmapped : Word16.word

  (* SAM flag `0x8`: next segment in the template unmapped. *)
  val flagMateUnmapped : Word16.word

  (* SAM flag `0x10`: sequence being reverse complemented. *)
  val flagReverse : Word16.word

  (* SAM flag `0x20`: sequence of the next segment in the template being reverse complemented. *)
  val flagMateReverse : Word16.word

  (* SAM flag `0x40`: the first segment in the template. *)
  val flagRead1 : Word16.word

  (* SAM flag `0x80`: the last segment in the template. *)
  val flagRead2 : Word16.word

  (* SAM flag `0x100`: secondary alignment. *)
  val flagSecondary : Word16.word

  (* SAM flag `0x200`: not passing filters, such as platform/vendor quality controls. *)
  val flagQcFail : Word16.word

  (* SAM flag `0x400`: PCR or optical duplicate. *)
  val flagDuplicate : Word16.word

  (* SAM flag `0x800`: supplementary alignment. *)
  val flagSupplementary : Word16.word

  (* `hasFlag (flags, bit)` is `true` iff all bits of `bit` are set in `flags`. *)
  val hasFlag : Word16.word * Word16.word -> bool

  (* `isMapped item` is `true` iff `flagUnmapped` is clear and `refId` and `pos` are set. *)
  val isMapped : record -> bool

  (* `isReverse item` is `true` iff `flagReverse` is set. *)
  val isReverse : record -> bool

  (* ---- CIGAR & Alignment Geometry ---- *)

  (* `parseCigar s` parses a SAM CIGAR string (returning `[]` for `"*"`).

     Raises: `BioError.BioError` with `Format` on invalid operators or non-positive lengths. *)
  val parseCigar : string -> cigar_op list

  (* `formatCigar ops` formats `ops` as a SAM CIGAR string (or `"*"` if empty). *)
  val formatCigar : cigar_op list -> string

  (* `cigarRefLength ops` returns the total reference bases consumed (`M`, `D`, `N`, `=`, `X`). *)
  val cigarRefLength : cigar_op list -> Int64.int

  (* `cigarQueryLength ops` returns the total query sequence bases consumed (`M`, `I`, `S`, `=`, `X`). *)
  val cigarQueryLength : cigar_op list -> int

  (* `recordRegion (hdr, item)` computes the mapped reference `BioCoord.region` of `item`, or `NONE` if unmapped. *)
  val recordRegion : header * record -> BioCoord.region option

  (* `findAux (item, tag)` looks up 2-character auxiliary tag `tag` in `item`. *)
  val findAux : record * string -> aux_value option

  (* ---- Header & SAM Streaming I/O ---- *)

  (* Strict default SAM read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `emptyHeader` is a minimal valid SAMv1.6 header with zero reference sequences. *)
  val emptyHeader : header

  (* `findRefId (hdr, name)` resolves contig `name` to its 0-based `refId` in `hdr`. *)
  val findRefId : header * string -> int option

  (* `parseHeader cfg text` parses SAM `@` header lines from `text`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseHeader : read_config -> string -> header

  (* `formatHeader hdr` serializes `hdr` into canonical `@HD`/`@SQ`/`@RG`/`@PG`/`@CO` lines. *)
  val formatHeader : header -> string

  (* `openReader cfg src` opens a streaming SAM reader over plain, GZIP, or BGZF `src` and parses its header. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed SAM header of `r`. *)
  val headerOf : reader -> header

  (* `nextRecord r` reads the next SAM alignment record, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter (hdr, sink)` writes `hdr` and opens a streaming SAM writer to `sink`. *)
  val openWriter : header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one alignment record as a SAM line to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit
end
