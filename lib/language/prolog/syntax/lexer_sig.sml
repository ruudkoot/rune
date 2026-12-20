(* UTF-8 and ISO/IEC WD TS 13211-4 lexical analyzer for ISO Prolog and
   feature-flagged SWI-7 extensions.

   Supports ISO/IEC 13211-1 Clause 6.4 lexical rules, `char_conversion` tables,
   all ISO escape sequences plus WD TS 13211-4 `\uXXXX` and `\UXXXXXXXX`
   Unicode escapes with surrogate rejection, `TokOpenCT` versus `TokOpen`
   tracking, and opt-in SWI-7 strings, dicts, and rational literals.

   Area: Compiler and languages *)
signature PL_LEXER =
sig
  (* How double-quoted literals `"..."` are interpreted (ISO `double_quotes` flag). *)
  datatype double_quotes =
      DQCodes      (* list of Unicode code points (ISO default) *)
    | DQChars      (* list of single-character atoms *)
    | DQAtom       (* single atom *)
    | DQSwiString  (* SWI-7 atomic string, requires `swiStrings = true` *)

  (* How back-quoted literals are interpreted (ISO `back_quotes` flag). *)
  datatype back_quotes =
      BQCodes   (* list of Unicode code points *)
    | BQChars   (* list of single-character atoms *)
    | BQAtom    (* single atom *)
    | BQString  (* SWI-7 atomic string, requires `swiStrings = true` *)

  (* An immutable ISO `char_conversion/2` code-point mapping table. *)
  type char_conv

  (* The empty character conversion table (identity mapping). *)
  val emptyCharConv : char_conv

  (* `setCharConv (tbl, fromCp, toCp)` maps code point `fromCp` to `toCp` in
     `tbl`, removing the mapping when `fromCp = toCp`. *)
  val setCharConv : char_conv * int * int -> char_conv

  (* `lookupCharConv (tbl, cp)` returns the converted code point for `cp`, or
     `cp` itself when unmapped. *)
  val lookupCharConv : char_conv * int -> int

  (* `allCharConv tbl` lists all active `(fromCp, toCp)` conversions in
     ascending order of `fromCp`. *)
  val allCharConv : char_conv -> (int * int) list

  (* Lexer configuration controlling ISO flags and feature-flagged extensions. *)
  type config = {
    doubleQuotes : double_quotes,
    backQuotes : back_quotes,
    characterEscapes : bool,
    charConversion : bool,
    charConvTable : char_conv,
    rationals : bool,
    swiStrings : bool,
    swiDicts : bool,
    unicodeIdentifiers : bool
  }

  (* Strict ISO/IEC 13211-1..4 default configuration with all SWI extensions off. *)
  val strictIsoConfig : config

  (* SWI-Prolog parity configuration with SWI-7 strings, dicts, rationals, and
     Unicode identifiers enabled. *)
  val swiConfig : config

  (* An immutable cursor over a `PlSource.text` buffer for incremental lexing. *)
  type state

  (* `init text` initializes a lexer cursor at the start of `text`, skipping
     any leading UTF-8 byte order mark. *)
  val init : PlSource.text -> state

  (* `isEof st` is `true` when `st` has reached the end of its source buffer. *)
  val isEof : state -> bool

  (* `nextToken (cfg, st)` reads the next located token from `st` under `cfg`,
     returning the token and the advanced cursor.

     At end of input, returns `TokEof` with an unchanged end-of-file cursor.
     When reading a full stop `TokEnd`, the terminating layout character or
     comment after `.` is not consumed so subsequent configuration changes
     apply cleanly to the next term.

     Raises: `PlSource.SyntaxError` on any lexical or UTF-8 decoding error. *)
  val nextToken : config * state -> PlToken.located * state

  (* `tokenize (cfg, text)` lexes all tokens of `text` under `cfg`, ending with
     `TokEof`.

     Raises: `PlSource.SyntaxError` on any lexical or UTF-8 decoding error. *)
  val tokenize : config * PlSource.text -> PlToken.located list

  (* `tokenizeString (cfg, file, src)` lexes `src` (named `file`) under `cfg`,
     ending with `TokEof`.

     Raises: `PlSource.SyntaxError` on any lexical or UTF-8 decoding error. *)
  val tokenizeString : config * string * string -> PlToken.located list
end
