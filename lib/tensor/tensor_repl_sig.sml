(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `'a Tensor.t`, `'a Tensor.Mut.t`, `DynTensor.t`, `TensorDtype.Float16.t`,
   and `TensorDtype.BFloat16.t`.

   When `lib/tensor` is loaded in `rune-repl`, `TensorRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: NumPy `numpy.set_printoptions`; PyTorch `torch.set_printoptions`;
   Poly/ML `PolyML.addPrettyPrinter`. *)
signature TENSOR_REPL =
sig
  (* Global mutable reference holding the active REPL tensor print options. *)
  val replOptions : TensorPretty.print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : TensorPretty.print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> TensorPretty.print_options

  (* `prettyTensor depth showElem t` formats `'a Tensor.t` for `Compiler.addPrettyPrinter`. *)
  val prettyTensor : int -> ('a * int -> Compiler.pretty) -> 'a Tensor.t -> Compiler.pretty

  (* `prettyMut depth showElem m` formats `'a Tensor.Mut.t` for `Compiler.addPrettyPrinter`. *)
  val prettyMut : int -> ('a * int -> Compiler.pretty) -> 'a Tensor.Mut.t -> Compiler.pretty

  (* `prettyDyn depth args dyn` formats `DynTensor.t` for `Compiler.addPrettyPrinter`. *)
  val prettyDyn : int -> unit -> DynTensor.t -> Compiler.pretty

  (* `prettyFloat16 depth args x` formats `TensorDtype.Float16.t` for `Compiler.addPrettyPrinter`. *)
  val prettyFloat16 : int -> unit -> TensorDtype.Float16.t -> Compiler.pretty

  (* `prettyBFloat16 depth args x` formats `TensorDtype.BFloat16.t` for `Compiler.addPrettyPrinter`. *)
  val prettyBFloat16 : int -> unit -> TensorDtype.BFloat16.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all five `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
