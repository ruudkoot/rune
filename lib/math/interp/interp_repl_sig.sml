(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Interp1d.t`, `InterpGrid.t`, `InterpScattered.t`, `BSplineFit.curve`,
   `BSplineFit.surface`, `ChebFit.poly1d`, `ChebFit.poly2d`,
   `RationalApprox.t`, and `RationalApprox.complex_t`.

   When `lib/math/interp` is loaded in `rune-repl`, `InterpRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `TensorRepl`; `SparseRepl`. *)
signature INTERP_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for `lib/math/interp`. *)
  val setPrintOptions : InterpPretty.print_options -> unit

  (* `getPrintOptions ()` returns the active REPL formatting options for `lib/math/interp`. *)
  val getPrintOptions : unit -> InterpPretty.print_options

  (* `pretty1d depth args p` formats `Interp1d.t` for `Compiler.addPrettyPrinter`. *)
  val pretty1d : int -> unit -> Interp1d.t -> Compiler.pretty

  (* `prettyGrid depth args g` formats `InterpGrid.t` for `Compiler.addPrettyPrinter`. *)
  val prettyGrid : int -> unit -> InterpGrid.t -> Compiler.pretty

  (* `prettyScattered depth args s` formats `InterpScattered.t` for `Compiler.addPrettyPrinter`. *)
  val prettyScattered : int -> unit -> InterpScattered.t -> Compiler.pretty

  (* `prettyCurve depth args c` formats `BSplineFit.curve` for `Compiler.addPrettyPrinter`. *)
  val prettyCurve : int -> unit -> BSplineFit.curve -> Compiler.pretty

  (* `prettySurface depth args s` formats `BSplineFit.surface` for `Compiler.addPrettyPrinter`. *)
  val prettySurface : int -> unit -> BSplineFit.surface -> Compiler.pretty

  (* `prettyCheb1d depth args p` formats `ChebFit.poly1d` for `Compiler.addPrettyPrinter`. *)
  val prettyCheb1d : int -> unit -> ChebFit.poly1d -> Compiler.pretty

  (* `prettyCheb2d depth args p` formats `ChebFit.poly2d` for `Compiler.addPrettyPrinter`. *)
  val prettyCheb2d : int -> unit -> ChebFit.poly2d -> Compiler.pretty

  (* `prettyRational depth args r` formats `RationalApprox.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRational : int -> unit -> RationalApprox.t -> Compiler.pretty

  (* `prettyRationalComplex depth args r` formats `RationalApprox.complex_t` for `Compiler.addPrettyPrinter`. *)
  val prettyRationalComplex : int -> unit -> RationalApprox.complex_t -> Compiler.pretty

  (* `installPrinters ()` registers all nine `lib/math/interp` `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
