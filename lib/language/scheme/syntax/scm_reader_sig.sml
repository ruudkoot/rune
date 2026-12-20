(* Multi-standard Scheme datum reader (IEEE 1178-1990, R4RS, R5RS, R6RS,
   R7RS-small) (docs/plans/language/scheme.md, M4).

   Parses tokens from `ScmLexer` into spanned or unspanned `ScmDatum`
   values, resolving R7RS `#n=`/`#n#` datum labels (rejecting duplicate,
   forward, and self-referential labels), enforcing dialect rules for `[...]`,
   `#u8(`/`#vu8(`, and `#;` datum comments, and converting decimal flonums
   accurately via Clinger (1990) exact rational conversion.

   Area: Compiler and languages *)
signature SCM_READER =
sig
  (* ---- Errors and streams ---- *)

  (* Raised on any lexical or syntactic error while reading a datum. *)
  exception ReadError of ScmSource.span * string

  (* Streaming reader state preserving `#!fold-case` across top-level datums. *)
  type stream

  (* `openString (cfg, file, src)` opens a streaming reader over UTF-8 string
     `src` with source file name `file` and dialect configuration `cfg`. *)
  val openString : ScmDialect.config * string * string -> stream

  (* `openInStream (cfg, file, ins)` opens a streaming reader over `ins`. *)
  val openInStream : ScmDialect.config * string * TextIO.instream -> stream

  (* ---- Reading datums ---- *)

  (* `readOneSpanned strm` reads the next top-level spanned datum, or `NONE` at
     end of input, returning the advanced stream.

     Raises: `ReadError` on lexical, syntactic, or datum-label errors. *)
  val readOneSpanned : stream -> ScmDatum.spanned option * stream

  (* `readOne strm` reads the next top-level `(datum, span)` pair, or `NONE` at
     end of input, returning the advanced stream.

     Raises: `ReadError` on lexical, syntactic, or datum-label errors. *)
  val readOne : stream -> (ScmDatum.datum * ScmSource.span) option * stream

  (* `readSpanned (cfg, file, src)` reads all top-level spanned datums in `src`.

     Raises: `ReadError` on lexical, syntactic, or datum-label errors. *)
  val readSpanned : ScmDialect.config * string * string -> ScmDatum.spanned list

  (* `readDatum (cfg, file, src)` reads all top-level `(datum, span)` pairs in
     `src`.

     Raises: `ReadError` on lexical, syntactic, or datum-label errors. *)
  val readDatum : ScmDialect.config * string * string -> (ScmDatum.datum * ScmSource.span) list

  (* ---- Numeric literal conversion and diagnostics ---- *)

  (* `parseNumber (std, s)` parses Scheme numeric literal `s` under standard
     `std`, returning `NONE` if malformed, non-finite with `#e`, or zero
     denominator. *)
  val parseNumber : ScmDialect.std * string -> ScmDatum.num_lit option

  (* `formatError (sp, msg)` formats a reader diagnostic as `FILE:LINE:COL: read error: MSG`. *)
  val formatError : ScmSource.span * string -> string
end
