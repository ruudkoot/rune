(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   immutable `OptModel.t` handles.

   When `lib/math/opt` is loaded in `rune-repl`, `OptRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `SparseRepl`; `TensorRepl`; Poly/ML `PolyML.addPrettyPrinter`.

   See also: `OPT_PRETTY`, `OPT_MODEL`, `PRETTY_REPL` *)
signature OPT_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for optimization models. *)
  val setPrintOptions : OptPretty.print_options -> unit

  (* `getPrintOptions ()` returns the currently active REPL formatting options. *)
  val getPrintOptions : unit -> OptPretty.print_options

  (* `prettyModel depth unitArg m` formats `OptModel.t` for `Compiler.addPrettyPrinter`. *)
  val prettyModel : int -> unit -> OptModel.t -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `OptModel.t`. *)
  val installPrinters : unit -> unit
end
