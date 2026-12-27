(* Structured bioinformatics error diagnostics and strict/lenient parsing modes
   shared across all `lib/bio` codecs, indexes, and analysis engines.

   Area: Science and engineering

   Equivalents: Biopython `Bio` exceptions; HTSlib `errno` and `samtools`
   diagnostic codes.

   See also: `BIO_LIMITS` *)
signature BIO_ERROR =
sig
  (* ---- Types & Exceptions ---- *)

  (* Structured failure category identifying why a bioinformatics operation failed. *)
  datatype kind =
      Io                (* Underlying file or stream I/O failure. *)
    | Format            (* Malformed syntax, truncated record, or header violation. *)
    | Codec             (* Compression, BGZF, rANS, FQZComp, or binary encoding failure. *)
    | Checksum          (* CRC-32, MD5, or sequence digest mismatch. *)
    | Coordinate        (* Invalid genomic coordinate, negative span, or out-of-bounds offset. *)
    | LimitExceeded     (* Pre-allocation or streaming DoS resource cap exceeded. *)
    | Alphabet          (* Invalid nucleotide, amino acid, IUPAC, or Phred quality symbol. *)
    | Index             (* Corrupt or incompatible `.fai`, `.gzi`, `.bai`, `.csi`, `.tbi`, or `.crai` index. *)
    | ReferenceMismatch (* External or embedded reference sequence missing or MD5-mismatched. *)
    | InvalidArgument   (* Domain error in caller-supplied parameters or matrices. *)
    | Unsupported       (* Unsupported format version or optional feature. *)

  (* Canonical D12 alias for `kind`. *)
  type error_code = kind

  (* Diagnostic payload attached to `BioError`. *)
  type info = {
    kind : kind,
    code : string,
    message : string,
    source : string option,
    line : int option,
    offset : IntInf.int option
  }

  (* Strictness policy for text and binary parsers. *)
  datatype parse_mode =
      Strict   (* Enforce specification invariants and reject ambiguous or malformed records. *)
    | Lenient  (* Tolerate benign real-world tool quirks while still enforcing `BioLimits.limits`. *)

  (* Single structured exception raised across all `lib/bio` modules. *)
  exception BioError of info

  (* ---- Constructors & Formatting ---- *)

  (* `make {kind, code, message, source, line, offset}` constructs an error `info` record. *)
  val make : {
    kind : kind,
    code : string,
    message : string,
    source : string option,
    line : int option,
    offset : IntInf.int option
  } -> info

  (* `fail info` raises `BioError info`.

     Raises: `BioError` always with `info`. *)
  val fail : info -> 'a

  (* `kindName k` returns the canonical uppercase ASCII name of `k`. *)
  val kindName : kind -> string

  (* `codeToString k` returns the canonical uppercase ASCII name of `k` (alias for `kindName`). *)
  val codeToString : kind -> string

  (* `format info` formats `info` into a single-line human-readable diagnostic string. *)
  val format : info -> string
end
