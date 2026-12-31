(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Pde1dMol.solution`, `PdeHyperbolic.solution`, `Pde2dMol.solution`,
   `PdeElliptic.result_2d`, `PdeElliptic.result_3d`, `PdeFem2d.solution`,
   and `PdeBlackScholes.pde_result`.

   When `lib/math/pde` is loaded in `rune-repl`, `PdeRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `DiffEqRepl`; `SparseRepl`; `TensorRepl`. *)
signature PDE_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for `lib/math/pde`. *)
  val setPrintOptions : PdePretty.print_options -> unit

  (* `getPrintOptions ()` returns the active REPL formatting options for `lib/math/pde`. *)
  val getPrintOptions : unit -> PdePretty.print_options

  (* `pretty1dMol depth args sol` formats `Pde1dMol.solution` for `Compiler.addPrettyPrinter`. *)
  val pretty1dMol : int -> unit -> Pde1dMol.solution -> Compiler.pretty

  (* `prettyHyperbolic depth args sol` formats `PdeHyperbolic.solution` for `Compiler.addPrettyPrinter`. *)
  val prettyHyperbolic : int -> unit -> PdeHyperbolic.solution -> Compiler.pretty

  (* `pretty2dMol depth args sol` formats `Pde2dMol.solution` for `Compiler.addPrettyPrinter`. *)
  val pretty2dMol : int -> unit -> Pde2dMol.solution -> Compiler.pretty

  (* `prettyElliptic2d depth args res` formats `PdeElliptic.result_2d` for `Compiler.addPrettyPrinter`. *)
  val prettyElliptic2d : int -> unit -> PdeElliptic.result_2d -> Compiler.pretty

  (* `prettyElliptic3d depth args res` formats `PdeElliptic.result_3d` for `Compiler.addPrettyPrinter`. *)
  val prettyElliptic3d : int -> unit -> PdeElliptic.result_3d -> Compiler.pretty

  (* `prettyFem2d depth args sol` formats `PdeFem2d.solution` for `Compiler.addPrettyPrinter`. *)
  val prettyFem2d : int -> unit -> PdeFem2d.solution -> Compiler.pretty

  (* `prettyBlackScholes depth args res` formats `PdeBlackScholes.pde_result` for `Compiler.addPrettyPrinter`. *)
  val prettyBlackScholes : int -> unit -> PdeBlackScholes.pde_result -> Compiler.pretty

  (* `installPrinters ()` registers all seven `lib/math/pde` `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
