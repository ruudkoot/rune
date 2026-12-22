(* Einstein summation notation parser, typed contraction combinators,
   `Naive`/`Greedy`/`Optimal` contraction path planner lowering binary
   contractions to `Blas.gemm`, plus `tensordot`/`kron`/`outer`/`inner`.

   External equivalents: NumPy `einsum`/`einsum_path`/`tensordot`/`kron`/`outer`/`inner`,
   `opt_einsum`, PyTorch torch.einsum, Julia OMEinsum.jl / Tullio.jl.

   Area: Mathematics, time, and finance *)
signature EINSUM =
sig
  (* Contraction path optimization strategy for multi-operand einsum. *)
  datatype strategy =
      Naive   (* Contract operands left-to-right in input order. *)
    | Greedy  (* Contract pairs minimizing `size(out) - size(A) - size(B)` then FLOPs. *)
    | Optimal (* Exact bitmask DP over subsets for `K <= 14`, falling back to `Greedy`. *)

  (* Opaque parsed or constructed Einstein summation contraction specification. *)
  type spec

  (* Single pairwise contraction step in SSA operand index order (`0..K-1` are inputs,
     step `i` produces intermediate `K + i`). *)
  type step = {
    left : int,
    right : int,
    resultShape : int list,
    flops : IntInf.int
  }

  (* Contraction execution plan with estimated FLOP count and peak element footprint. *)
  type plan = {
    steps : step list,
    totalFlops : IntInf.int,
    peakElements : IntInf.int
  }

  (* `parse expr` parses an Einstein summation subscript string into a `spec`.

     Supports explicit (`"bij,bjk->bik"`), implicit (`"ij,jk"`), ellipsis (`"..."`),
     scalar (`"ii->"`), trace, diagonal (`"ii->i"`), and repeated single-operand
     subscripts (`"iij->ij"`).

     Raises: `TensorError` with `InvalidEinsum` on malformed subscript syntax. *)
  val parse : string -> spec

  (* `makeSpec {inputs, output}` constructs a `spec` from integer axis labels.

     Raises: `TensorError` with `InvalidEinsum` if `inputs` is empty, `output`
     repeats a label, or `output` names a label absent from `inputs`. *)
  val makeSpec : {inputs : int list list, output : int list} -> spec

  (* `plan {strategy} (spec, shapes)` computes a pairwise contraction plan for `shapes`.

     Raises: `TensorError` with `InvalidEinsum`, `BroadcastError`, or `LimitExceeded`. *)
  val plan : {strategy : strategy} -> spec * int list list -> plan

  (* `contract {strategy} (spec, tensors)` evaluates `spec` on `tensors` using `strategy`.

     Raises: `TensorError` on mismatched shapes, dtypes, or limit violations. *)
  val contract : {strategy : strategy} -> spec * 'a Tensor.t list -> 'a Tensor.t

  (* `einsum (expr, tensors)` parses `expr` and contracts `tensors` using `Greedy`.

     Raises: `TensorError` on invalid subscripts, mismatched shapes, or dtypes. *)
  val einsum : string * 'a Tensor.t list -> 'a Tensor.t

  (* `einsumWith {strategy} (expr, tensors)` parses `expr` and contracts using `strategy`.

     Raises: `TensorError` on invalid subscripts, mismatched shapes, or dtypes. *)
  val einsumWith : {strategy : strategy} -> string * 'a Tensor.t list -> 'a Tensor.t

  (* `tensordot {axesA, axesB} (a, b)` contracts `a` along `axesA` with `b` along `axesB`.

     Raises: `TensorError` on dtype mismatch, invalid axes, or dimension mismatch. *)
  val tensordot : {axesA : int list, axesB : int list} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `kron (a, b)` computes the Kronecker product of tensors `a` and `b`.

     Raises: `TensorError` with `DtypeMismatch` or `LimitExceeded`. *)
  val kron : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `outer (a, b)` computes the outer product of flattened `a` and `b`.

     Raises: `TensorError` with `DtypeMismatch` or `LimitExceeded`. *)
  val outer : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `inner (a, b)` contracts the last axes of `a` and `b` (or multiplies scalars).

     Raises: `TensorError` with `DtypeMismatch` or `ShapeMismatch`. *)
  val inner : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
