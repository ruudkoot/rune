(* Cycle-aware ANSI Common Lisp base printer supporting `*print-escape*`,
   `*print-readably*`, `*print-case*`, `*print-base*`, `*print-radix*`,
   `*print-circle*`, `*print-level*`, `*print-length*`, `*print-array*`, and
   `*print-gensym*` (docs/plans/language/lisp.md, M4).

   Area: Compiler and languages *)
signature CL_PRINT =
sig
  (* ---- Types and exceptions ---- *)

  (* ANSI CLHS section 22.1.3.3.2 `*print-case*` symbol case conversion mode. *)
  datatype print_case =
      CaseUpcase
    | CaseDowncase
    | CaseCapitalize

  (* Printer configuration mirroring ANSI CLHS Chapter 22 printer variables. *)
  type config = {
    escape : bool,
    readably : bool,
    printCase : print_case,
    printBase : int,
    radix : bool,
    circle : bool,
    level : int option,
    length : int option,
    array : bool,
    gensym : bool,
    pkgReg : ClPackage.registry option,
    currentPkg : ClPackage.package option,
    readtableCase : ClReadtable.readtable_case,
    defaultFloatFormat : ClReader.float_format
  }

  (* Raised when `*print-readably*` is `true` and a datum cannot be printed
     readably (e.g. non-finite float). *)
  exception PrintNotReadable of string

  (* ---- Configuration constructors ---- *)

  (* `defaultConfig (regOpt, pkgOpt)` builds the standard ANSI printer config
     (`escape = true`, `printBase = 10`, `printCase = CaseUpcase`, `array = true`,
     `gensym = true`). *)
  val defaultConfig : ClPackage.registry option * ClPackage.package option -> config

  (* `prin1Config (regOpt, pkgOpt)` builds a `PRIN1` config (`escape = true`). *)
  val prin1Config : ClPackage.registry option * ClPackage.package option -> config

  (* `princConfig (regOpt, pkgOpt)` builds a `PRINC` config (`escape = false`,
     `readably = false`). *)
  val princConfig : ClPackage.registry option * ClPackage.package option -> config

  (* ---- Formatting functions ---- *)

  (* `writeToString cfg d` prints datum `d` according to `cfg`.

     Raises: `PrintNotReadable` when `readably` is `true` and `d` is unreadable. *)
  val writeToString : config -> ClReader.datum -> string

  (* `writeSpannedToString cfg sp` prints spanned datum `sp` according to `cfg`.

     Raises: `PrintNotReadable` when `readably` is `true` and `sp` is unreadable. *)
  val writeSpannedToString : config -> ClReader.spanned -> string

  (* `prin1ToString (regOpt, pkgOpt) d` prints `d` with escaping enabled. *)
  val prin1ToString : ClPackage.registry option * ClPackage.package option -> ClReader.datum -> string

  (* `princToString (regOpt, pkgOpt) d` prints `d` in human-readable mode without
     escapes or package prefixes. *)
  val princToString : ClPackage.registry option * ClPackage.package option -> ClReader.datum -> string

  (* `formatNum cfg n` formats numeric literal `n` respecting `*print-base*`,
     `*print-radix*`, and `*read-default-float-format*`. *)
  val formatNum : config -> ClReader.num_lit -> string

  (* `formatSym cfg sym` formats symbol `sym` respecting `*print-escape*`,
     `*print-case*`, `*print-gensym*`, package accessibility, and `readtable-case`. *)
  val formatSym : config -> ClSym.sym -> string
end
