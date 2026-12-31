(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   immutable `RoutingModel.t` handles.

   When `lib/math/routing` is loaded in `rune-repl`, `RoutingRepl` installs
   custom pretty-printers automatically. In batch programs compiled by `rune`,
   registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `OptRepl`; `SparseRepl`.

   See also: `ROUTING_PRETTY`, `ROUTING_MODEL`, `PRETTY_REPL` *)
signature ROUTING_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for routing models. *)
  val setPrintOptions : RoutingPretty.print_options -> unit

  (* `getPrintOptions ()` returns the currently active REPL formatting options. *)
  val getPrintOptions : unit -> RoutingPretty.print_options

  (* `prettyModel depth unitArg m` formats `RoutingModel.t` for `Compiler.addPrettyPrinter`. *)
  val prettyModel : int -> unit -> RoutingModel.t -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `RoutingModel.t`. *)
  val installPrinters : unit -> unit
end
