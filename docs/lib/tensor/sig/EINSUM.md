# signature EINSUM

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **EINSUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/tensor/einsum\_sig.sml](../../../../lib/tensor/einsum_sig.sml) |

## Synopsis

```sml
signature EINSUM
structure Einsum :> EINSUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Einsum`](../str/Einsum.md) | Einstein summation notation parser, typed contraction combinators, [`Naive`](#con-naive)/[`Greedy`](#con-greedy)/[`Optimal`](#con-optimal) contraction path planner lowering binary contractions to [`Blas.gemm`](../sig/BLAS.md#val-gemm), plus [`tensordot`](#val-tensordot)/[`kron`](#val-kron)/[`outer`](#val-outer)/[`inner`](#val-inner). | [lib/tensor/einsum.sml](../../../../lib/tensor/einsum.sml) |

Einstein summation notation parser, typed contraction combinators,
[`Naive`](#con-naive)/[`Greedy`](#con-greedy)/[`Optimal`](#con-optimal) contraction path planner lowering binary
contractions to [`Blas.gemm`](../sig/BLAS.md#val-gemm), plus [`tensordot`](#val-tensordot)/[`kron`](#val-kron)/[`outer`](#val-outer)/[`inner`](#val-inner).

External equivalents: NumPy [`einsum`](#val-einsum)/`einsum_path`/[`tensordot`](#val-tensordot)/[`kron`](#val-kron)/[`outer`](#val-outer)/[`inner`](#val-inner),
`opt_einsum`, PyTorch torch.einsum, Julia OMEinsum.jl / Tullio.jl.

## Interface

<pre>
signature EINSUM =
sig
  datatype <a href="#type-strategy">strategy</a> =
      <a href="#con-naive">Naive</a>
    | <a href="#con-greedy">Greedy</a>
    | <a href="#con-optimal">Optimal</a>
  type <a href="#type-spec">spec</a>
  type <a href="#type-step">step</a> = {
    <a href="#fld-step.left">left</a> : int,
    <a href="#fld-step.right">right</a> : int,
    <a href="#fld-step.resultshape">resultShape</a> : int list,
    <a href="#fld-step.flops">flops</a> : IntInf.int
  }
  type <a href="#type-plan">plan</a> = {
    <a href="#fld-plan.steps">steps</a> : step list,
    <a href="#fld-plan.totalflops">totalFlops</a> : IntInf.int,
    <a href="#fld-plan.peakelements">peakElements</a> : IntInf.int
  }
  val <a href="#val-parse">parse</a> : string -&gt; spec
  val <a href="#val-makespec">makeSpec</a> : {<a href="#fld-makespec.inputs">inputs</a> : int list list, <a href="#fld-makespec.output">output</a> : int list} -&gt; spec
  val <a href="#val-plan">plan</a> : {<a href="#fld-plan.strategy">strategy</a> : strategy} -&gt; spec * int list list -&gt; plan
  val <a href="#val-contract">contract</a> : {<a href="#fld-contract.strategy">strategy</a> : strategy} -&gt; spec * 'a Tensor.t list -&gt; 'a Tensor.t
  val <a href="#val-einsum">einsum</a> : string * 'a Tensor.t list -&gt; 'a Tensor.t
  val <a href="#val-einsumwith">einsumWith</a> : {<a href="#fld-einsumwith.strategy">strategy</a> : strategy} -&gt; string * 'a Tensor.t list -&gt; 'a Tensor.t
  val <a href="#val-tensordot">tensordot</a> : {<a href="#fld-tensordot.axesa">axesA</a> : int list, <a href="#fld-tensordot.axesb">axesB</a> : int list} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-kron">kron</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-outer">outer</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-inner">inner</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
end
</pre>

### <a name="type-strategy"></a>`strategy`

```sml
datatype strategy =
    Naive
  | Greedy
  | Optimal
```

Contraction path optimization strategy for multi-operand einsum.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-naive"></a>`Naive` |  | Contract operands left-to-right in input order. |
| <a name="con-greedy"></a>`Greedy` |  | Contract pairs minimizing `size(out) - size(A) - size(B)` then FLOPs. |
| <a name="con-optimal"></a>`Optimal` |  | Exact bitmask DP over subsets for `K <= 14`, falling back to [`Greedy`](#con-greedy). |

### <a name="type-spec"></a>`spec`

```sml
type spec
```

Opaque parsed or constructed Einstein summation contraction specification.

### <a name="type-step"></a>`step`

```sml
type step = {
  left : int,
  right : int,
  resultShape : int list,
  flops : IntInf.int
}
```

Single pairwise contraction step in SSA operand index order (`0..K-1` are inputs,
step `i` produces intermediate `K + i`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-step.left"></a>`left` | `int` |  |
| <a name="fld-step.right"></a>`right` | `int` |  |
| <a name="fld-step.resultshape"></a>`resultShape` | `int list` |  |
| <a name="fld-step.flops"></a>`flops` | `IntInf.int` |  |

### <a name="type-plan"></a>`plan`

```sml
type plan = {
  steps : step list,
  totalFlops : IntInf.int,
  peakElements : IntInf.int
}
```

Contraction execution plan with estimated FLOP count and peak element footprint.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plan.steps"></a>`steps` | `step list` |  |
| <a name="fld-plan.totalflops"></a>`totalFlops` | `IntInf.int` |  |
| <a name="fld-plan.peakelements"></a>`peakElements` | `IntInf.int` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> spec
```

`parse expr` parses an Einstein summation subscript string into a [`spec`](#type-spec).

Supports explicit (`"bij,bjk->bik"`), implicit (`"ij,jk"`), ellipsis (`"..."`),
scalar (`"ii->"`), trace, diagonal (`"ii->i"`), and repeated single-operand
subscripts (`"iij->ij"`).

**Raises** [`TensorError`](../str/TensorError.md) with `InvalidEinsum` on malformed subscript syntax.

### <a name="val-makespec"></a>`makeSpec`

```sml
val makeSpec : {inputs : int list list, output : int list} -> spec
```

`makeSpec {inputs, output}` constructs a [`spec`](#type-spec) from integer axis labels.

**Raises** [`TensorError`](../str/TensorError.md) with `InvalidEinsum` if `inputs` is empty, `output`
repeats a label, or `output` names a label absent from `inputs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makespec.inputs"></a>`inputs` | `int list list` |  |
| <a name="fld-makespec.output"></a>`output` | `int list` |  |

### <a name="val-plan"></a>`plan`

```sml
val plan : {strategy : strategy} -> spec * int list list -> plan
```

`plan {strategy} (spec, shapes)` computes a pairwise contraction plan for `shapes`.

**Raises** [`TensorError`](../str/TensorError.md) with `InvalidEinsum`, `BroadcastError`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plan.strategy"></a>`strategy` | `strategy` |  |

### <a name="val-contract"></a>`contract`

```sml
val contract : {strategy : strategy} -> spec * 'a Tensor.t list -> 'a Tensor.t
```

`contract {strategy} (spec, tensors)` evaluates `spec` on `tensors` using `strategy`.

**Raises** [`TensorError`](../str/TensorError.md) on mismatched shapes, dtypes, or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contract.strategy"></a>`strategy` | `strategy` |  |

### <a name="val-einsum"></a>`einsum`

```sml
val einsum : string * 'a Tensor.t list -> 'a Tensor.t
```

`einsum (expr, tensors)` parses `expr` and contracts `tensors` using [`Greedy`](#con-greedy).

**Raises** [`TensorError`](../str/TensorError.md) on invalid subscripts, mismatched shapes, or dtypes.

### <a name="val-einsumwith"></a>`einsumWith`

```sml
val einsumWith : {strategy : strategy} -> string * 'a Tensor.t list -> 'a Tensor.t
```

`einsumWith {strategy} (expr, tensors)` parses `expr` and contracts using `strategy`.

**Raises** [`TensorError`](../str/TensorError.md) on invalid subscripts, mismatched shapes, or dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-einsumwith.strategy"></a>`strategy` | `strategy` |  |

### <a name="val-tensordot"></a>`tensordot`

```sml
val tensordot : {axesA : int list, axesB : int list} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`tensordot {axesA, axesB} (a, b)` contracts `a` along `axesA` with `b` along `axesB`.

**Raises** [`TensorError`](../str/TensorError.md) on dtype mismatch, invalid axes, or dimension mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tensordot.axesa"></a>`axesA` | `int list` |  |
| <a name="fld-tensordot.axesb"></a>`axesB` | `int list` |  |

### <a name="val-kron"></a>`kron`

```sml
val kron : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`kron (a, b)` computes the Kronecker product of tensors `a` and `b`.

**Raises** [`TensorError`](../str/TensorError.md) with `DtypeMismatch` or `LimitExceeded`.

### <a name="val-outer"></a>`outer`

```sml
val outer : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`outer (a, b)` computes the outer product of flattened `a` and `b`.

**Raises** [`TensorError`](../str/TensorError.md) with `DtypeMismatch` or `LimitExceeded`.

### <a name="val-inner"></a>`inner`

```sml
val inner : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`inner (a, b)` contracts the last axes of `a` and `b` (or multiplies scalars).

**Raises** [`TensorError`](../str/TensorError.md) with `DtypeMismatch` or `ShapeMismatch`.

---

<sub>Generated by runedoc from lib/tensor/einsum\_sig.sml; do not edit.</sub>
