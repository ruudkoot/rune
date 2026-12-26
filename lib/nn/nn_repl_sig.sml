(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `NnError.info`, `'a ParamTree.t`, `NnContext.t`, and `NnQuant.qparams`.

   When `lib/nn` is loaded in `rune-repl`, `NnRepl` installs custom
   pretty-printers automatically. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Equivalents: PyTorch Module/state_dict repr, Flax NNX pretty printing;
   `PrettyRepl`.

   Area: Machine learning, NLP, and vision *)
signature NN_REPL =
sig
  (* Display options controlling scalar precision and layout width for REPL printers. *)
  type print_options = {
    precision : int, (* Significant digits for numeric scalars in context summaries (`default: 5`). *)
    lineWidth : int  (* Target layout width in columns (`default: 80`). *)
  }

  (* Default neural-network REPL print options (`precision = 5`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL neural-network print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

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
