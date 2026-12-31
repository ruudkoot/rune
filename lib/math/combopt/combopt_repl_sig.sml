(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `SetCover.model`.

   When `lib/math/combopt` is loaded in `rune-repl`, `CombOptRepl` installs
   custom pretty-printers automatically. In batch programs compiled by `rune`,
   registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `OptRepl`; `RoutingRepl`; `CpSatRepl`.

   See also: `COMBOPT_PRETTY`, `SET_COVER`, `PRETTY_REPL` *)
signature COMBOPT_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for combinatorial OR models. *)
  val setPrintOptions : CombOptPretty.print_options -> unit

  (* `getPrintOptions ()` returns the currently active REPL formatting options. *)
  val getPrintOptions : unit -> CombOptPretty.print_options

  (* `prettySetCoverModel depth unitArg m` formats `SetCover.model` for `Compiler.addPrettyPrinter`. *)
  val prettySetCoverModel : int -> unit -> SetCover.model -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `SetCover.model`. *)
  val installPrinters : unit -> unit
end
