# signature EXACT_LIN_ALG

[N-dimensional tensors, BLAS/LAPACK, einsum, and exact linear algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **EXACT_LIN_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/tensor/exact\_linalg\_sig.sml](../../../../lib/tensor/exact_linalg_sig.sml) |

## Synopsis

```sml
signature EXACT_LIN_ALG
structure ExactLinAlg :> EXACT_LIN_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ExactLinAlg`](../str/ExactLinAlg.md) | Exact linear algebra over `Rational.t`, arbitrary boxed fields ([`TensorDtype.field`](../sig/TENSOR_DTYPE.md#val-field)), and exact `IntInf.int` matrices including fraction-free Bareiss elimination, Hermite Normal Form (HNF), Smith Normal Form (SNF) with unimodular certificates, and integer lattice kernels. | [lib/tensor/exact\_linalg.sml](../../../../lib/tensor/exact_linalg.sml) |

Exact linear algebra over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t), arbitrary boxed fields ([`TensorDtype.field`](../sig/TENSOR_DTYPE.md#val-field)),
and exact [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) matrices including fraction-free Bareiss elimination,
Hermite Normal Form (HNF), Smith Normal Form (SNF) with unimodular certificates,
and integer lattice kernels.

External equivalents: PARI/GP (`mathnf`, `matsnf`, `matdet`, `matker`,
`matsolve`, `charpoly`), SymPy (Matrix.rref, [`nullspace`](#val-nullspace), `hermite_normal_form`,
`smith_normal_form`), SageMath (`hermite_form`, `smith_form`, `saturation`).

## Contents

[Exact Field Linear Algebra (\`Rational.t\` or any \`TensorDtype.field\`)](#exact-field-linear-algebra-rationalt-or-any-tensordtypefield) &middot;
[Exact Integer Matrices (\`IntInf.int\`)](#exact-integer-matrices-intinfint)

## Interface

<pre>
signature EXACT_LIN_ALG =
sig
  datatype <a href="#type-hnf_mode">hnf_mode</a> =
      <a href="#con-rowhnf">RowHnf</a>
    | <a href="#con-colhnf">ColHnf</a>
  val <a href="#val-rref">rref</a> : 'a Tensor.t -&gt; {<a href="#fld-rref.rref">rref</a> : 'a Tensor.t, <a href="#fld-rref.pivots">pivots</a> : int list, <a href="#fld-rref.rank">rank</a> : int}
  val <a href="#val-rrefwithtransform">rrefWithTransform</a> : 'a Tensor.t -&gt; {<a href="#fld-rrefwithtransform.rref">rref</a> : 'a Tensor.t, <a href="#fld-rrefwithtransform.transform">transform</a> : 'a Tensor.t, <a href="#fld-rrefwithtransform.pivots">pivots</a> : int list, <a href="#fld-rrefwithtransform.rank">rank</a> : int}
  val <a href="#val-lu">lu</a> : 'a Tensor.t -&gt; {<a href="#fld-lu.perm">perm</a> : int vector, <a href="#fld-lu.l">l</a> : 'a Tensor.t, <a href="#fld-lu.u">u</a> : 'a Tensor.t, <a href="#fld-lu.sign">sign</a> : int}
  val <a href="#val-det">det</a> : 'a Tensor.t -&gt; 'a
  val <a href="#val-inv">inv</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solve">solve</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solveall">solveAll</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-solveall.particular">particular</a> : 'a Tensor.t, <a href="#fld-solveall.nullbasis">nullBasis</a> : 'a Tensor.t list} option
  val <a href="#val-rank">rank</a> : 'a Tensor.t -&gt; int
  val <a href="#val-nullspace">nullspace</a> : 'a Tensor.t -&gt; 'a Tensor.t list
  val <a href="#val-colspace">colspace</a> : 'a Tensor.t -&gt; 'a Tensor.t list
  val <a href="#val-charpoly">charPoly</a> : 'a Tensor.t -&gt; 'a vector
  val <a href="#val-bareissdet">bareissDet</a> : Tensor.z_t -&gt; IntInf.int
  val <a href="#val-bareisssolve">bareissSolve</a> : Tensor.z_t * Tensor.z_t -&gt; {<a href="#fld-bareisssolve.numer">numer</a> : Tensor.z_t, <a href="#fld-bareisssolve.denom">denom</a> : IntInf.int}
  val <a href="#val-hnf">hnf</a> : hnf_mode -&gt; Tensor.z_t -&gt; Tensor.z_t
  val <a href="#val-hnfwithtransform">hnfWithTransform</a> : hnf_mode -&gt; Tensor.z_t -&gt; {<a href="#fld-hnfwithtransform.h">h</a> : Tensor.z_t, <a href="#fld-hnfwithtransform.u">u</a> : Tensor.z_t, <a href="#fld-hnfwithtransform.rank">rank</a> : int}
  val <a href="#val-snf">snf</a> : Tensor.z_t -&gt; {<a href="#fld-snf.s">s</a> : Tensor.z_t, <a href="#fld-snf.invariantfactors">invariantFactors</a> : IntInf.int list}
  val <a href="#val-snfwithtransforms">snfWithTransforms</a> : Tensor.z_t -&gt; {
    <a href="#fld-snfwithtransforms.s">s</a> : Tensor.z_t,
    <a href="#fld-snfwithtransforms.u">u</a> : Tensor.z_t,
    <a href="#fld-snfwithtransforms.v">v</a> : Tensor.z_t,
    <a href="#fld-snfwithtransforms.invariantfactors">invariantFactors</a> : IntInf.int list
  }
  val <a href="#val-intkernel">intKernel</a> : Tensor.z_t -&gt; Tensor.z_t list
  val <a href="#val-saturate">saturate</a> : Tensor.z_t -&gt; Tensor.z_t
end
</pre>

### <a name="type-hnf_mode"></a>`hnf_mode`

```sml
datatype hnf_mode =
    RowHnf
  | ColHnf
```

Orientation of Hermite Normal Form.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rowhnf"></a>`RowHnf` |  | Row-echelon HNF: `U * A = H` with `U in GL_m(Z)`. |
| <a name="con-colhnf"></a>`ColHnf` |  | Column-echelon HNF (PARI/GP `mathnf` convention): `A * U = H` with `U in GL_n(Z)`. |

## Exact Field Linear Algebra (\`Rational.t\` or any \`TensorDtype.field\`)

### <a name="val-rref"></a>`rref`

```sml
val rref : 'a Tensor.t -> {rref : 'a Tensor.t, pivots : int list, rank : int}
```

`rref a` computes the reduced row-echelon form, pivot columns, and rank of `a`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rref.rref"></a>`rref` | `'a Tensor.t` |  |
| <a name="fld-rref.pivots"></a>`pivots` | `int list` |  |
| <a name="fld-rref.rank"></a>`rank` | `int` |  |

### <a name="val-rrefwithtransform"></a>`rrefWithTransform`

```sml
val rrefWithTransform : 'a Tensor.t -> {rref : 'a Tensor.t, transform : 'a Tensor.t, pivots : int list, rank : int}
```

`rrefWithTransform a` computes `{rref, transform, pivots, rank}` with `transform * a = rref`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rrefwithtransform.rref"></a>`rref` | `'a Tensor.t` |  |
| <a name="fld-rrefwithtransform.transform"></a>`transform` | `'a Tensor.t` |  |
| <a name="fld-rrefwithtransform.pivots"></a>`pivots` | `int list` |  |
| <a name="fld-rrefwithtransform.rank"></a>`rank` | `int` |  |

### <a name="val-lu"></a>`lu`

```sml
val lu : 'a Tensor.t -> {perm : int vector, l : 'a Tensor.t, u : 'a Tensor.t, sign : int}
```

`lu a` computes exact pivoted LU factorization `{perm, l, u, sign}` with `P * a = l * u`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lu.perm"></a>`perm` | `int vector` |  |
| <a name="fld-lu.l"></a>`l` | `'a Tensor.t` |  |
| <a name="fld-lu.u"></a>`u` | `'a Tensor.t` |  |
| <a name="fld-lu.sign"></a>`sign` | `int` |  |

### <a name="val-det"></a>`det`

```sml
val det : 'a Tensor.t -> 'a
```

`det a` computes the exact determinant of square matrix `a`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a Tensor.t -> 'a Tensor.t
```

`inv a` computes the exact multiplicative inverse of square matrix `a`.

**Raises** [`TensorError`](../str/TensorError.md) with `SingularMatrix`, `UnsupportedDtype`, or `ShapeMismatch`.

### <a name="val-solve"></a>`solve`

```sml
val solve : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`solve (a, b)` solves `a * x = b` exactly for invertible square `a` and vector/matrix `b`.

**Raises** [`TensorError`](../str/TensorError.md) with `SingularMatrix`, `DtypeMismatch`, or `ShapeMismatch`.

### <a name="val-solveall"></a>`solveAll`

```sml
val solveAll : 'a Tensor.t * 'a Tensor.t -> {particular : 'a Tensor.t, nullBasis : 'a Tensor.t list} option
```

`solveAll (a, b)` returns `SOME {particular, nullBasis}` if `a * x = b` is consistent, else `NONE`.

**Raises** [`TensorError`](../str/TensorError.md) with `DtypeMismatch`, `UnsupportedDtype`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveall.particular"></a>`particular` | `'a Tensor.t` |  |
| <a name="fld-solveall.nullbasis"></a>`nullBasis` | `'a Tensor.t list` |  |

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a Tensor.t -> int
```

`rank a` returns the exact matrix rank of `a`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-nullspace"></a>`nullspace`

```sml
val nullspace : 'a Tensor.t -> 'a Tensor.t list
```

`nullspace a` returns an exact basis of `{x : a * x = 0}` as 1-D vectors.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-colspace"></a>`colspace`

```sml
val colspace : 'a Tensor.t -> 'a Tensor.t list
```

`colspace a` returns an exact basis of the column space of `a` as 1-D vectors.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : 'a Tensor.t -> 'a vector
```

`charPoly a` computes `det(x * I - a) = sum_{k=0}^n c_k x^k` in ascending degree.

Uses the division-free Berkowitz algorithm over any exact commutative ring
([`IntInf`](../../basis/str/IntInf.md), [`Rational`](../../rational/str/Rational.md), [`TensorDtype.ring`](../sig/TENSOR_DTYPE.md#val-ring), or [`TensorDtype.field`](../sig/TENSOR_DTYPE.md#val-field)).

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

## Exact Integer Matrices (\`IntInf.int\`)

### <a name="val-bareissdet"></a>`bareissDet`

```sml
val bareissDet : Tensor.z_t -> IntInf.int
```

`bareissDet a` computes the exact integer determinant of square `a` via Bareiss elimination.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-bareisssolve"></a>`bareissSolve`

```sml
val bareissSolve : Tensor.z_t * Tensor.z_t -> {numer : Tensor.z_t, denom : IntInf.int}
```

`bareissSolve (a, b)` solves `a * x = b` over [`IntInf`](../../basis/str/IntInf.md) returning `{numer, denom}` with `denom > 0`.

Satisfies `a * numer = denom * b` exactly without fractions.

**Raises** [`TensorError`](../str/TensorError.md) with `SingularMatrix`, `DtypeMismatch`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bareisssolve.numer"></a>`numer` | `Tensor.z_t` |  |
| <a name="fld-bareisssolve.denom"></a>`denom` | `IntInf.int` |  |

### <a name="val-hnf"></a>`hnf`

```sml
val hnf : hnf_mode -> Tensor.z_t -> Tensor.z_t
```

`hnf mode a` computes the canonical Hermite Normal Form of integer matrix `a`.

- [`RowHnf`](#con-rowhnf): first `r` rows nonzero with strictly increasing pivots `H[i, j_i] > 0`
  and `0 <= H[k, j_i] < H[i, j_i]` for `k < i`.
- [`ColHnf`](#con-colhnf): PARI/GP `mathnf` convention where the first `n - r` columns are zero
  and the trailing `r` columns form the upper-echelon `mathnf` basis.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-hnfwithtransform"></a>`hnfWithTransform`

```sml
val hnfWithTransform : hnf_mode -> Tensor.z_t -> {h : Tensor.z_t, u : Tensor.z_t, rank : int}
```

`hnfWithTransform mode a` computes `{h, u, rank}` with unimodular certificate `u`.

Satisfies `u * a = h` ([`RowHnf`](#con-rowhnf)) or `a * u = h` ([`ColHnf`](#con-colhnf)) with `|det u| = 1`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hnfwithtransform.h"></a>`h` | `Tensor.z_t` |  |
| <a name="fld-hnfwithtransform.u"></a>`u` | `Tensor.z_t` |  |
| <a name="fld-hnfwithtransform.rank"></a>`rank` | `int` |  |

### <a name="val-snf"></a>`snf`

```sml
val snf : Tensor.z_t -> {s : Tensor.z_t, invariantFactors : IntInf.int list}
```

`snf a` computes the Smith Normal Form `{s, invariantFactors}` of integer matrix `a`.

Diagonal entries satisfy `d_1 | d_2 | ... | d_r` with `d_i > 0`.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snf.s"></a>`s` | `Tensor.z_t` |  |
| <a name="fld-snf.invariantfactors"></a>`invariantFactors` | `IntInf.int list` |  |

### <a name="val-snfwithtransforms"></a>`snfWithTransforms`

```sml
val snfWithTransforms : Tensor.z_t -> {
  s : Tensor.z_t,
  u : Tensor.z_t,
  v : Tensor.z_t,
  invariantFactors : IntInf.int list
}
```

`snfWithTransforms a` computes `{s, u, v, invariantFactors}` with `u * a * v = s`.

Guarantees `|det u| = 1`, `|det v| = 1`, and `d_1 | d_2 | ... | d_r` (`d_i > 0`).

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snfwithtransforms.s"></a>`s` | `Tensor.z_t` |  |
| <a name="fld-snfwithtransforms.u"></a>`u` | `Tensor.z_t` |  |
| <a name="fld-snfwithtransforms.v"></a>`v` | `Tensor.z_t` |  |
| <a name="fld-snfwithtransforms.invariantfactors"></a>`invariantFactors` | `IntInf.int list` |  |

### <a name="val-intkernel"></a>`intKernel`

```sml
val intKernel : Tensor.z_t -> Tensor.z_t list
```

`intKernel a` computes a Z-basis of `{x in Z^n : a * x = 0}` as 1-D integer tensors.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

### <a name="val-saturate"></a>`saturate`

```sml
val saturate : Tensor.z_t -> Tensor.z_t
```

`saturate b` computes the canonical Row HNF basis of `(Q * rowspace(b)) intersect Z^n`.

Returns an `[rank, n]` matrix whose rows generate the saturated sublattice.

**Raises** [`TensorError`](../str/TensorError.md) with `UnsupportedDtype` or `ShapeMismatch`.

---

<sub>Generated by runedoc from lib/tensor/exact\_linalg\_sig.sml; do not edit.</sub>
