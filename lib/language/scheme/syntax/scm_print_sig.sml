(* Cycle-aware Scheme datum printer (`write`, `write-shared`, `write-simple`,
   `display`) (docs/plans/language/scheme.md, M4).

   Detects cyclic and shared `#n=`/`#n#` datum graphs, formats shortest
   round-trip IEEE-754 binary64 flonums, and escapes strings, characters, and
   symbols cleanly per standard lexical rules.

   Area: Compiler and languages *)
signature SCM_PRINT =
sig
  (* ---- Printing modes ---- *)

  (* Output mode corresponding to R7RS `(scheme write)` procedures. *)
  datatype mode =
      Write        (* emits `#n=`/`#n#` only for cyclic structure *)
    | WriteShared  (* emits `#n=`/`#n#` for all shared and cyclic structure *)
    | WriteSimple  (* writes finite trees without `#n=`/`#n#` labels *)
    | Display      (* human-readable output without string/char/symbol quotes *)

  (* ---- Formatting functions ---- *)

  (* `formatNum n` formats numeric literal `n` in Scheme syntax, using shortest
     round-trip decimal output for finite binary64 flonums. *)
  val formatNum : ScmDatum.num_lit -> string

  (* `formatDatum mode d` formats `d` in mode `mode` using R7RS-small syntax. *)
  val formatDatum : mode -> ScmDatum.datum -> string

  (* `formatDatumFor std mode d` formats `d` in mode `mode` tailored to
     standard `std` (`#vu8(...)` for `R6rs`, `#u8(...)` for `R7rsSmall`, etc.). *)
  val formatDatumFor : ScmDialect.std -> mode -> ScmDatum.datum -> string
end
