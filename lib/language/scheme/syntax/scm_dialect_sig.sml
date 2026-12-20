(* Scheme language standard, phasing mode, and opt-in extension flags
   (docs/plans/language/scheme.md, D2, D6, D10, D12, M4).

   Controls lexical rules, identifier case folding, comment forms, bytevector
   syntax, square brackets, and datum label availability across IEEE 1178-1990,
   R4RS, R5RS, R6RS, and R7RS-small.

   Area: Compiler and languages *)
signature SCM_DIALECT =
sig
  (* ---- Standards and configurations ---- *)

  (* Supported Scheme standards selectable via `--language`. *)
  datatype std =
      Ieee1178   (* IEEE Std 1178-1990 *)
    | R4rs       (* Revised^4 Report on the Algorithmic Language Scheme *)
    | R5rs       (* Revised^5 Report on the Algorithmic Language Scheme *)
    | R6rs       (* Revised^6 Report on the Algorithmic Language Scheme *)
    | R7rsSmall  (* Revised^7 Report (small language) *)

  (* Library/macro phasing discipline in R6RS mode. *)
  datatype phasing =
      Explicit   (* strict R6RS explicit `(for ... (meta N))` phasing *)
    | Implicit   (* Chez/Guile-compatible implicit phasing *)

  (* Opt-in extension flags, strictly disabled by default. *)
  type ext_flags = {srfi : int list, r4rsMacros : bool}

  (* Full dialect configuration for lexing, reading, expanding, and compiling. *)
  type config = {std : std, phasing : phasing, exts : ext_flags}

  (* ---- Helpers ---- *)

  (* `stdName s` returns the canonical CLI name of standard `s`. *)
  val stdName : std -> string

  (* `parseStd s` parses a standard name (`"ieee"`, `"r4rs"`, `"r5rs"`,
     `"r6rs"`, `"r7rs-small"`), returning `NONE` if unknown. *)
  val parseStd : string -> std option

  (* Empty extension flags. *)
  val emptyExts : ext_flags

  (* Default configuration: strict `R7rsSmall` with `Explicit` phasing and
     no extensions. *)
  val defaultConfig : config

  (* `configFor s` returns the default configuration for standard `s`. *)
  val configFor : std -> config

  (* `hasSrfi (cfg, n)` is `true` iff SRFI `n` is enabled in `cfg`. *)
  val hasSrfi : config * int -> bool

  (* `isCaseFoldDefault s` is `true` iff identifiers are case-folded by
     default in standard `s` (`Ieee1178`, `R4rs`, `R5rs`). *)
  val isCaseFoldDefault : std -> bool

  (* `supportsBlockComments s` is `true` iff `#|...|#` is accepted in `s`. *)
  val supportsBlockComments : std -> bool

  (* `supportsDatumComments s` is `true` iff `#;` is accepted in `s`. *)
  val supportsDatumComments : std -> bool

  (* `supportsBrackets s` is `true` iff `[...]` list delimiters are accepted in `s`. *)
  val supportsBrackets : std -> bool

  (* `supportsPipeSymbol s` is `true` iff `|...|` escaped symbols are accepted in `s`. *)
  val supportsPipeSymbol : std -> bool

  (* `supportsDatumLabels s` is `true` iff `#n=`/`#n#` datum labels are accepted in `s`. *)
  val supportsDatumLabels : std -> bool

  (* `supportsLongBool s` is `true` iff `#true`/`#false` are accepted in `s`. *)
  val supportsLongBool : std -> bool

  (* `supportsInfnan s` is `true` iff `+inf.0`/`-inf.0`/`+nan.0`/`-nan.0` are accepted in `s`. *)
  val supportsInfnan : std -> bool
end
