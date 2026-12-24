(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `NnError.info`, `'a ParamTree.t`, `NnContext.t`, and `NnQuant.qparams`.

   When `lib/nn` is loaded in `rune-repl`, `NnRepl` installs custom
   pretty-printers automatically. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   External equivalents: PyTorch Module/state_dict repr, Flax NNX pretty printing.

   Area: Machine learning, NLP, and vision *)
signature NN_REPL =
sig
  (* `prettyError depth args info` formats `NnError.info` for `Compiler.addPrettyPrinter`. *)
  val prettyError : int -> unit -> NnError.info -> Compiler.pretty

  (* `prettyParamTree depth showElem tree` formats `'a ParamTree.t` for `Compiler.addPrettyPrinter`. *)
  val prettyParamTree : int -> ('a * int -> Compiler.pretty) -> 'a ParamTree.t -> Compiler.pretty

  (* `prettyContext depth args ctx` formats `NnContext.t` for `Compiler.addPrettyPrinter`. *)
  val prettyContext : int -> unit -> NnContext.t -> Compiler.pretty

  (* `prettyQParams depth args qp` formats `NnQuant.qparams` for `Compiler.addPrettyPrinter`. *)
  val prettyQParams : int -> unit -> NnQuant.qparams -> Compiler.pretty

  (* `installPrinters ()` registers all `lib/nn` `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
