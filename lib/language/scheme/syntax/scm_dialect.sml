(* Scheme language standard, phasing mode, and opt-in extension flags
   (docs/plans/language/scheme.md, D2, D6, D10, D12, M4).

   Controls lexical rules, identifier case folding, comment forms, bytevector
   syntax, square brackets, and datum label availability across IEEE 1178-1990,
   R4RS, R5RS, R6RS, and R7RS-small.

   Area: Languages *)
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

(* Implements: SCM_DIALECT *)
structure ScmDialect :> SCM_DIALECT =
struct
  datatype std =
      Ieee1178
    | R4rs
    | R5rs
    | R6rs
    | R7rsSmall

  datatype phasing =
      Explicit
    | Implicit

  type ext_flags = {srfi : int list, r4rsMacros : bool}

  type config = {std : std, phasing : phasing, exts : ext_flags}

  fun stdName Ieee1178 = "ieee"
    | stdName R4rs = "r4rs"
    | stdName R5rs = "r5rs"
    | stdName R6rs = "r6rs"
    | stdName R7rsSmall = "r7rs-small"

  fun parseStd "ieee" = SOME Ieee1178
    | parseStd "r4rs" = SOME R4rs
    | parseStd "r5rs" = SOME R5rs
    | parseStd "r6rs" = SOME R6rs
    | parseStd "r7rs-small" = SOME R7rsSmall
    | parseStd _ = NONE

  val emptyExts : ext_flags = {srfi = [], r4rsMacros = false}

  val defaultConfig : config = {
    std = R7rsSmall,
    phasing = Explicit,
    exts = emptyExts
  }

  fun configFor (s : std) : config = {
    std = s,
    phasing = Explicit,
    exts = emptyExts
  }

  fun hasSrfi ({exts, ...} : config, n : int) : bool =
    List.exists (fn x => x = n) (#srfi exts)

  fun isCaseFoldDefault Ieee1178 = true
    | isCaseFoldDefault R4rs = true
    | isCaseFoldDefault R5rs = true
    | isCaseFoldDefault R6rs = false
    | isCaseFoldDefault R7rsSmall = false

  fun supportsBlockComments R6rs = true
    | supportsBlockComments R7rsSmall = true
    | supportsBlockComments _ = false

  fun supportsDatumComments R6rs = true
    | supportsDatumComments R7rsSmall = true
    | supportsDatumComments _ = false

  fun supportsBrackets R6rs = true
    | supportsBrackets _ = false

  fun supportsPipeSymbol R7rsSmall = true
    | supportsPipeSymbol _ = false

  fun supportsDatumLabels R7rsSmall = true
    | supportsDatumLabels _ = false

  fun supportsLongBool R7rsSmall = true
    | supportsLongBool _ = false

  fun supportsInfnan R6rs = true
    | supportsInfnan R7rsSmall = true
    | supportsInfnan _ = false
end
