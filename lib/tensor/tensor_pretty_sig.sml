(* NumPy-style Pretty-printing for statically-typed `'a Tensor.t` and
   dynamically-typed `DynTensor.t` using `lib/pretty` layout documents.

   Equivalents: NumPy `numpy.array2string` / `numpy.set_printoptions`,
   PyTorch `torch.set_printoptions`.

   Area: Numerical computing and statistics *)
signature TENSOR_PRETTY =
sig
  (* Formatting options controlling numeric precision, summarization, and metadata display. *)
  type print_options = {
    precision : int,
    threshold : int,
    edgeItems : int,
    lineWidth : int,
    suppressSmall : bool,
    showShape : bool,
    showDtype : bool,
    unicode : bool
  }

  (* Default NumPy-inspired print options (`precision = 4`, `threshold = 1000`, `edgeItems = 3`). *)
  val defaultOptions : print_options

  (* `doc opts t` builds a `unit Pretty.doc` rendering `t` according to `opts`. *)
  val doc : print_options -> 'a Tensor.t -> unit Pretty.doc

  (* `docDyn opts dyn` builds a `unit Pretty.doc` rendering `dyn` according to `opts`. *)
  val docDyn : print_options -> DynTensor.t -> unit Pretty.doc

  (* `toString t` renders `t` to a string using `defaultOptions`. *)
  val toString : 'a Tensor.t -> string

  (* `toStringWith opts t` renders `t` to a string using `opts`. *)
  val toStringWith : print_options -> 'a Tensor.t -> string

  (* `dynToString dyn` renders `dyn` to a string using `defaultOptions`. *)
  val dynToString : DynTensor.t -> string
end
