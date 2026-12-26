(* Pretty-printing and ASCII/Unicode visualization for sparse matrices,
   dynamically-typed sparse matrices, N-D sparse tensors, direct solver
   factorizations, and Krylov convergence traces via `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.sparse` `spmatrix.__str__` / MATLAB `spy`;
   `TensorPretty`. *)
signature SPARSE_PRETTY =
sig
  (* Formatting options controlling numeric precision, summarization, spy grid, and metadata. *)
  type print_options = {
    precision : int,    (* Significant or fractional digits for floating-point values (`>= 0`). *)
    threshold : int,    (* Maximum stored entries displayed in full before summarizing with `...`. *)
    edgeItems : int,    (* Leading and trailing entry count displayed when `nnz > threshold`. *)
    lineWidth : int,    (* Target layout width in columns. *)
    spyWidth : int,     (* Default character width of spy grid displays. *)
    spyHeight : int,    (* Default character height of spy grid displays. *)
    showShape : bool,   (* Whether to include `shape=(rows, cols)` metadata. *)
    showFormat : bool,  (* Whether to include storage format metadata (`CSR`, `CSC`, `COO`, ...). *)
    showDtype : bool,   (* Whether to include scalar dtype name metadata. *)
    unicode : bool      (* Whether to use Unicode box-drawing and block glyphs instead of ASCII. *)
  }

  (* Default sparse display options (`precision = 4`, `threshold = 1000`, `edgeItems = 3`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `spyDoc {width, height, unicode} a` renders a binned sparsity pattern grid of `a` as a `Pretty.doc`. *)
  val spyDoc : {width : int, height : int, unicode : bool} -> 'a SparseMat.t -> unit Pretty.doc

  (* `spyString {width, height} a` renders an ASCII sparsity pattern string for `a`. *)
  val spyString : {width : int, height : int} -> 'a SparseMat.t -> string

  (* `summaryDoc opts a` renders a compact single-line metadata summary of `a` as a `Pretty.doc`. *)
  val summaryDoc : print_options -> 'a SparseMat.t -> unit Pretty.doc

  (* `doc opts a` formats sparse matrix `a` and its entries according to `opts`. *)
  val doc : print_options -> 'a SparseMat.t -> unit Pretty.doc

  (* `docDyn opts dyn` formats dynamically-typed sparse matrix `dyn` according to `opts`. *)
  val docDyn : print_options -> DynSparse.t -> unit Pretty.doc

  (* `docTensor opts t` formats N-D sparse tensor `t` and its entries according to `opts`. *)
  val docTensor : print_options -> 'a SparseTensor.t -> unit Pretty.doc

  (* `factorDoc info` formats a direct factorization fill-in and ordering summary table. *)
  val factorDoc : {
    name : string,
    rows : int,
    cols : int,
    nnzA : int,
    nnzL : int,
    nnzU : int,
    ordering : string
  } -> unit Pretty.doc

  (* `convergenceDoc info` formats a Krylov solver convergence summary and residual history trace. *)
  val convergenceDoc : {
    solver : string,
    converged : bool,
    iterations : int,
    residualNorm : real,
    relativeResidual : real,
    history : real vector
  } -> unit Pretty.doc

  (* `toString a` renders `a` to a string using `defaultOptions`. *)
  val toString : 'a SparseMat.t -> string

  (* `toStringWith opts a` renders `a` to a string using `opts`. *)
  val toStringWith : print_options -> 'a SparseMat.t -> string

  (* `dynToString dyn` renders `dyn` to a string using `defaultOptions`. *)
  val dynToString : DynSparse.t -> string

  (* `tensorToString t` renders N-D sparse tensor `t` to a string using `defaultOptions`. *)
  val tensorToString : 'a SparseTensor.t -> string
end
