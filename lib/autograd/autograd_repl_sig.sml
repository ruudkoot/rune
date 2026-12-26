(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `Dual.t`, `Dual.hyper`, `'a TensorDual.t`, and `'a Autograd.var`.

   When `lib/autograd` is loaded in `rune-repl`, `AutogradRepl` installs
   custom pretty-printers automatically. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Equivalents: PyTorch `Tensor` repr with `grad_fn` metadata,
   JAX `Array`/`Tracer` pretty-printing; `TensorRepl`.

   Area: Numerical computing and statistics *)
signature AUTOGRAD_REPL =
sig
  (* Formatting options controlling REPL display of duals, tensor duals, and AD variables. *)
  type print_options = {
    precision : int,                                  (* Significant digits for scalar `Dual.t` and `Dual.hyper` display (`default: 6`). *)
    lineWidth : int,                                  (* Target layout width in columns (`default: 80`). *)
    tensorOptions : TensorPretty.print_options option (* Optional override for embedded tensor formatting (`NONE` uses `!TensorRepl.replOptions`). *)
  }

  (* Default autograd REPL print options (`precision = 6`, `lineWidth = 80`, `tensorOptions = NONE`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL autograd print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyDual depth args d` formats `Dual.t` for `Compiler.addPrettyPrinter`. *)
  val prettyDual : int -> unit -> Dual.t -> Compiler.pretty

  (* `prettyHyper depth args h` formats `Dual.hyper` for `Compiler.addPrettyPrinter`. *)
  val prettyHyper : int -> unit -> Dual.hyper -> Compiler.pretty

  (* `prettyTensorDual depth showElem td` formats `'a TensorDual.t` for `Compiler.addPrettyPrinter`. *)
  val prettyTensorDual : int -> ('a * int -> Compiler.pretty) -> 'a TensorDual.t -> Compiler.pretty

  (* `prettyVar depth showElem v` formats `'a Autograd.var` for `Compiler.addPrettyPrinter`. *)
  val prettyVar : int -> ('a * int -> Compiler.pretty) -> 'a Autograd.var -> Compiler.pretty

  (* `installPrinters ()` registers all four `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
