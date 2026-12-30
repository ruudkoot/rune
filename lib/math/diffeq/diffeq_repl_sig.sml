(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Ivp.solution`, `Dae.solution`, `Bvp.solution`,
   `SturmLiouville.eigenpair_result`, and `IntEq.solution`.

   When `lib/math/diffeq` is loaded in `rune-repl`, `DiffEqRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: `TensorRepl`; `SparseRepl`. *)
signature DIFFEQ_REPL =
sig
  (* `setPrintOptions opts` updates the active REPL formatting options for `lib/math/diffeq`. *)
  val setPrintOptions : DiffEqPretty.print_options -> unit

  (* `getPrintOptions ()` returns the active REPL formatting options for `lib/math/diffeq`. *)
  val getPrintOptions : unit -> DiffEqPretty.print_options

  (* `prettyIvp depth args sol` formats `Ivp.solution` for `Compiler.addPrettyPrinter`. *)
  val prettyIvp : int -> unit -> Ivp.solution -> Compiler.pretty

  (* `prettyDae depth args sol` formats `Dae.solution` for `Compiler.addPrettyPrinter`. *)
  val prettyDae : int -> unit -> Dae.solution -> Compiler.pretty

  (* `prettyBvp depth args sol` formats `Bvp.solution` for `Compiler.addPrettyPrinter`. *)
  val prettyBvp : int -> unit -> Bvp.solution -> Compiler.pretty

  (* `prettySlEigenpair depth args r` formats `SturmLiouville.eigenpair_result` for `Compiler.addPrettyPrinter`. *)
  val prettySlEigenpair : int -> unit -> SturmLiouville.eigenpair_result -> Compiler.pretty

  (* `prettyIntEq depth args sol` formats `IntEq.solution` for `Compiler.addPrettyPrinter`. *)
  val prettyIntEq : int -> unit -> IntEq.solution -> Compiler.pretty

  (* `installPrinters ()` registers all five `lib/math/diffeq` `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
