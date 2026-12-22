(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `Dual.t`, `Dual.hyper`, `'a TensorDual.t`, and `'a Autograd.var`.

   When `lib/autograd` is loaded in `rune-repl`, `AutogradRepl` installs
   custom pretty-printers automatically. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   External equivalents: PyTorch Tensor repr with `grad_fn` metadata,
   JAX Array/Tracer pretty-printing.

   Area: Mathematics, time, and finance *)
signature AUTOGRAD_REPL =
sig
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
