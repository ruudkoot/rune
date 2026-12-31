(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `CpModel.t`.

   When `lib/math/cpsat` is loaded in `rune-repl`, `CpSatRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `OptRepl`; `SparseRepl`; Poly/ML `PolyML.addPrettyPrinter`.

   See also: `CPSAT_PRETTY`, `CP_MODEL` *)
signature CPSAT_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for CP-SAT models. *)
  val setPrintOptions : CpSatPretty.print_options -> unit

  (* `getPrintOptions ()` returns the currently active REPL formatting options. *)
  val getPrintOptions : unit -> CpSatPretty.print_options

  (* `prettyModel depth unitArg m` formats `CpModel.t` for `Compiler.addPrettyPrinter`. *)
  val prettyModel : int -> unit -> CpModel.t -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `CpModel.t`. *)
  val installPrinters : unit -> unit
end
