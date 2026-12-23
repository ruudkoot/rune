(* Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model,
   streaming reader/writer (plain, GZIP, and BGZF), Tabix/CSI region queries,
   variant classification, and Tan et al. (2015) parsimonious left-normalization.

   `BioVcf.header` and `BioVcf.record` are shared verbatim by `BioBcf` and
   `BioPopGen`. Genomic `pos` is stored internally as 0-based `BioCoord.pos`
   and converted at the 1-based VCF text boundary.

   Area: Science and engineering *)
signature BIO_VCF =
sig
  (* ---- Header Types ---- *)

  (* VCF INFO/FORMAT field cardinality specification (`Number=`). *)
  datatype field_number =
      NumFixed of int  (* Fixed count (`0`, `1`, `2`, ...). *)
    | NumAllele        (* `A`: one value per alternate allele. *)
    | NumRefAllele     (* `R`: one value per allele including REF. *)
    | NumGenotype      (* `G`: one value per possible genotype. *)
    | NumUnknown       (* `.`: variable or unknown count. *)

  (* VCF INFO/FORMAT scalar value type (`Type=`). *)
  datatype field_type =
      TypeInteger
    | TypeFloat
    | TypeFlag
    | TypeCharacter
    | TypeString

  (* Structured `##INFO` or `##FORMAT` header metadata line. *)
  type field_meta = {
    id : string,
    number : field_number,
    fieldType : field_type,
    description : string,
    extra : (string * string) list
  }

  (* Structured `##FILTER` or `##ALT` header metadata line. *)
  type simple_meta = {
    id : string,
    description : string,
    extra : (string * string) list
  }

  (* Structured `##contig` header entry. *)
  type contig_meta = {
    id : string,
    length : Int64.int option,
    extra : (string * string) list
  }

  (* Complete parsed VCF/BCF header shared by `BioVcf` and `BioBcf`. *)
  type header = {
    fileFormat : string,
    contigs : contig_meta vector,
    filters : simple_meta list,
    infos : field_meta list,
    formats : field_meta list,
    alts : simple_meta list,
    otherMeta : (string * string) list,
    samples : string vector
  }

  (* ---- Variant, Allele, Genotype & Typed INFO/FORMAT Values ---- *)

  (* Parsed VCF ALT allele classification. *)
  datatype alt_allele =
      AltBases of string        (* Concrete nucleotide replacement sequence. *)
    | AltSymbolic of string     (* Symbolic allele such as `<DEL>`, `<INS>`, `<DUP>`, `<CNV>`. *)
    | AltBreakend of string     (* Structural-variant breakend notation (`t[p[`, `]p]t`, etc.). *)
    | AltSpanningDel            (* Upstream spanning deletion `*`. *)
    | AltNonRef                 (* gVCF `<NON_REF>` / `<*>` reference block allele. *)

  (* Coarse variant class derived from `(refAllele, altAlleles)`. *)
  datatype variant_kind =
      KindRef
    | KindSnv
    | KindMnv
    | KindIndel
    | KindSymbolic
    | KindBreakend
    | KindMixed

  (* Single allele call inside a sample genotype (`GT`). *)
  type gt_allele = {
    allele : int option, (* `SOME 0` for REF, `SOME k` for ALT k, `NONE` for missing `.`. *)
    phased : bool        (* `true` if preceded by `|` rather than `/`. *)
  }

  (* Parsed arbitrary-ploidy sample genotype (`GT`). *)
  type genotype = gt_allele list

  (* Typed value stored in an INFO or per-sample FORMAT field. *)
  datatype field_value =
      ValFlag
    | ValInts of int option list
    | ValFloats of real option list
    | ValChars of char option list
    | ValStrings of string option list
    | ValGenotype of genotype

  (* Canonical VCF/BCF variant record shared by `BioVcf`, `BioBcf`, and `BioPopGen`. *)
  type record = {
    chrom : string,
    pos : BioCoord.pos,              (* 0-based start position of `refAllele`. *)
    ids : string list,               (* Empty list corresponds to `.`. *)
    refAllele : string,
    altAlleles : alt_allele list,
    qual : real option,
    filters : string list,           (* Empty for `.`, `["PASS"]` for passing. *)
    info : (string * field_value) list,
    formatKeys : string list,
    samples : (string * field_value) list vector
  }

  (* Configuration for VCF reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming VCF reader (plain, GZIP, or BGZF). *)
  type reader

  (* Mutable O(1)-memory streaming VCF writer. *)
  type writer

  (* ---- Default Config & Record Helpers ---- *)

  (* Strict default VCF read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `recordRegion item` returns the 0-based half-open `BioCoord.region` spanned by `item` (honoring `INFO/END` for symbolic variants). *)
  val recordRegion : record -> BioCoord.region

  (* `classify item` returns the `variant_kind` of `item`. *)
  val classify : record -> variant_kind

  (* `parseGenotype s` parses a VCF `GT` field (`"0/1"`, `"1|0"`, `"./."`, `"1"`).

     Raises: `BioError.BioError` with `Format` on malformed genotype syntax. *)
  val parseGenotype : string -> genotype

  (* `formatGenotype gt` formats `gt` back into VCF `GT` notation. *)
  val formatGenotype : genotype -> string

  (* `findInfo (item, key)` returns the typed INFO value for `key`, if present. *)
  val findInfo : record * string -> field_value option

  (* `findSampleFormat (item, sampleIdx, key)` returns the typed FORMAT value for `sampleIdx` and `key`. *)
  val findSampleFormat : record * int * string -> field_value option

  (* `normalize (fasta, item)` applies Tan et al. (2015) parsimonious left-alignment normalization against `fasta`.

     Raises: `BioError.BioError` with `ReferenceMismatch` if `refAllele` disagrees with `fasta`. *)
  val normalize : BioFasta.indexed * record -> record

  (* ---- Streaming I/O & Tabix / CSI Queries ---- *)

  (* `parseHeader cfg text` parses VCF `##` meta lines and `#CHROM` header line. *)
  val parseHeader : read_config -> string -> header

  (* `formatHeader hdr` formats `hdr` as canonical VCF header lines. *)
  val formatHeader : header -> string

  (* `openReader cfg src` opens a streaming VCF reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed `header` of `r`. *)
  val headerOf : reader -> header

  (* `nextRecord r` decodes the next VCF record in O(1) memory, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter (hdr, sink)` writes `hdr` and opens a streaming VCF writer to `sink`. *)
  val openWriter : header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams `item` as a tab-delimited VCF line to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* `queryTabix cfg {source, index, region}` queries a BGZF+Tabix-indexed VCF for records overlapping `region`. *)
  val queryTabix : read_config -> {
    source : ByteSource.source,
    index : BioIndex.tbi,
    region : BioCoord.region
  } -> record list
end
