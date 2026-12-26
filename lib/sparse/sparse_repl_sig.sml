(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `'a SparseMat.t`, `DynSparse.t`, and `'a SparseTensor.t`.

   When `lib/sparse` is loaded in `rune-repl`, `SparseRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.sparse` `__repr__` hooks; Poly/ML
   `PolyML.addPrettyPrinter`; `TensorRepl`. *)
signature SPARSE_REPL =
sig
  (* Global mutable reference holding the active REPL sparse print options. *)
  val replOptions : SparsePretty.print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : SparsePretty.print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> SparsePretty.print_options

  (* `prettySparseMat depth showElem a` formats `'a SparseMat.t` for `Compiler.addPrettyPrinter`. *)
  val prettySparseMat : int -> ('a * int -> Compiler.pretty) -> 'a SparseMat.t -> Compiler.pretty

  (* `prettyDynSparse depth args dyn` formats `DynSparse.t` for `Compiler.addPrettyPrinter`. *)
  val prettyDynSparse : int -> unit -> DynSparse.t -> Compiler.pretty

  (* `prettySparseTensor depth showElem t` formats `'a SparseTensor.t` for `Compiler.addPrettyPrinter`. *)
  val prettySparseTensor : int -> ('a * int -> Compiler.pretty) -> 'a SparseTensor.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all three `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
