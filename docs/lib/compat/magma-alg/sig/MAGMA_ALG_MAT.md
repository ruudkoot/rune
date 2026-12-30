# signature MAGMA_ALG_MAT

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_MAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_mat\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_MAT
structure MagmaAlgMat :> MAGMA_ALG_MAT where type 'k alg = 'k MatAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgMat`](../str/MagmaAlgMat.md) | Typed Magma V2.30 matrix algebra compatibility facade (`H92`: `AlgMat`), dispatching directly to `MatAlg`. | [lib/compat/magma/alg/magma\_alg\_mat.sml](../../../../../lib/compat/magma/alg/magma_alg_mat.sml) |

Typed Magma V2.30 matrix algebra facade (`H92`: `AlgMat`), wrapping
[`MAT_ALG`](../../../math/ncalg/sig/MAT_ALG.md) over arbitrary runtime `'k RingCtx.field_ctx`.

**Equivalents** Magma V2.30 `H92` (`Matrix Algebras`), [`MatrixAlgebra`](#val-matrixalgebra),
`Subalgebra`, [`Degree`](#val-degree), [`Dimension`](#val-dimension), [`Basis`](#val-basis), [`Centralizer`](#val-centralizer), [`Centre`](#val-centre),
[`JacobsonRadical`](#val-jacobsonradical), [`CentralIdempotents`](#val-centralidempotents), `PrimitiveIdempotents`,
`WedderburnDecomposition`, [`MinimalPolynomial`](#val-minimalpolynomial), [`CharacteristicPolynomial`](#val-characteristicpolynomial).

## Contents

[Types](#types) &middot;
[Construction, inspection, and structural decomposition](#construction-inspection-and-structural-decomposition)

## Interface

<pre>
signature MAGMA_ALG_MAT =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type 'k <a href="#type-alg">alg</a>
  type 'k <a href="#type-wedderburn_block">wedderburn_block</a> = {
    <a href="#fld-wedderburn_block.basis">basis</a> : 'k MatCtx.mat vector,
    <a href="#fld-wedderburn_block.idempotent">idempotent</a> : 'k MatCtx.mat,
    <a href="#fld-wedderburn_block.matrixdeg">matrixDeg</a> : int,
    <a href="#fld-wedderburn_block.fielddeg">fieldDeg</a> : int,
    <a href="#fld-wedderburn_block.dim">dim</a> : int
  }
  type 'k <a href="#type-wedderburn_decomp">wedderburn_decomp</a> = {
    <a href="#fld-wedderburn_decomp.radicalbasis">radicalBasis</a> : 'k MatCtx.mat vector,
    <a href="#fld-wedderburn_decomp.blocks">blocks</a> : 'k wedderburn_block list,
    <a href="#fld-wedderburn_decomp.issemisimple">isSemisimple</a> : bool
  }
  val <a href="#val-matrixalgebra">MatrixAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k alg
  val <a href="#val-matrixsubalgebra">MatrixSubalgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k alg
  val <a href="#val-degree">Degree</a> : 'k alg -&gt; int
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-basis">Basis</a> : 'k alg -&gt; 'k MatCtx.mat vector
  val <a href="#val-ismember">IsMember</a> : 'k MatCtx.mat * 'k alg -&gt; bool
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'k alg * 'k MatCtx.mat -&gt; 'k PolyCtx.poly
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : 'k alg * 'k MatCtx.mat -&gt; 'k PolyCtx.poly
  val <a href="#val-centralizer">Centralizer</a> : budget -&gt; 'k alg -&gt; 'k alg
  val <a href="#val-centre">Centre</a> : budget -&gt; 'k alg -&gt; 'k alg
  val <a href="#val-jacobsonradical">JacobsonRadical</a> : budget -&gt; 'k alg -&gt; 'k MatCtx.mat vector
  val <a href="#val-centralidempotents">CentralIdempotents</a> : budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k alg -&gt; 'k MatCtx.mat list
  val <a href="#val-primitiveidempotentsfinite">PrimitiveIdempotentsFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k alg -&gt; 'k MatCtx.mat list * Random.gen
  val <a href="#val-wedderburndecompositionfinite">WedderburnDecompositionFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k alg -&gt; 'k wedderburn_decomp * Random.gen
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-alg"></a>`alg`

```sml
type 'k alg
```

Matrix algebra handle ([`MAT_ALG.t`](../../../math/ncalg/sig/MAT_ALG.md#type-t), refined via `where type`).

### <a name="type-wedderburn_block"></a>`wedderburn_block`

```sml
type 'k wedderburn_block = {
  basis : 'k MatCtx.mat vector,
  idempotent : 'k MatCtx.mat,
  matrixDeg : int,
  fieldDeg : int,
  dim : int
}
```

Finite-field Wedderburn decomposition matching [`MAT_ALG.wedderburn_decomp`](../../../math/ncalg/sig/MAT_ALG.md#type-wedderburn_decomp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wedderburn_block.basis"></a>`basis` | `'k MatCtx.mat vector` |  |
| <a name="fld-wedderburn_block.idempotent"></a>`idempotent` | `'k MatCtx.mat` |  |
| <a name="fld-wedderburn_block.matrixdeg"></a>`matrixDeg` | `int` |  |
| <a name="fld-wedderburn_block.fielddeg"></a>`fieldDeg` | `int` |  |
| <a name="fld-wedderburn_block.dim"></a>`dim` | `int` |  |

### <a name="type-wedderburn_decomp"></a>`wedderburn_decomp`

```sml
type 'k wedderburn_decomp = {
  radicalBasis : 'k MatCtx.mat vector,
  blocks : 'k wedderburn_block list,
  isSemisimple : bool
}
```

Full Wedderburn summary matching [`MAT_ALG.wedderburn_decomp`](../../../math/ncalg/sig/MAT_ALG.md#type-wedderburn_decomp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wedderburn_decomp.radicalbasis"></a>`radicalBasis` | `'k MatCtx.mat vector` |  |
| <a name="fld-wedderburn_decomp.blocks"></a>`blocks` | `'k wedderburn_block list` |  |
| <a name="fld-wedderburn_decomp.issemisimple"></a>`isSemisimple` | `bool` |  |

## Construction, inspection, and structural decomposition

### <a name="val-matrixalgebra"></a>`MatrixAlgebra`

```sml
val MatrixAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k alg
```

`MatrixAlgebra bdg (ctx, n)` builds the full matrix algebra `M_n(K)`.

### <a name="val-matrixsubalgebra"></a>`MatrixSubalgebra`

```sml
val MatrixSubalgebra : budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k alg
```

`MatrixSubalgebra bdg (ctx, n, gens)` spins the unital enveloping subalgebra `<I_n, gens> <= M_n(K)`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'k alg -> int
```

`Degree a` returns matrix size `n`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension a` returns `dim_K(a)`.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : 'k alg -> 'k MatCtx.mat vector
```

`Basis a` returns the spun matrix basis of `a`.

### <a name="val-ismember"></a>`IsMember`

```sml
val IsMember : 'k MatCtx.mat * 'k alg -> bool
```

`IsMember (m, a)` tests whether `m` belongs to `a`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'k alg * 'k MatCtx.mat -> 'k PolyCtx.poly
```

`MinimalPolynomial (a, m)` computes the minimal polynomial of `m` over the base field of `a`.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : 'k alg * 'k MatCtx.mat -> 'k PolyCtx.poly
```

`CharacteristicPolynomial (a, m)` computes the characteristic polynomial of `m`.

### <a name="val-centralizer"></a>`Centralizer`

```sml
val Centralizer : budget -> 'k alg -> 'k alg
```

`Centralizer bdg a` computes `C_{M_n(K)}(a)`.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : budget -> 'k alg -> 'k alg
```

`Centre bdg a` computes `Z(a)`.

### <a name="val-jacobsonradical"></a>`JacobsonRadical`

```sml
val JacobsonRadical : budget -> 'k alg -> 'k MatCtx.mat vector
```

`JacobsonRadical bdg a` returns a basis of `J(a)`.

### <a name="val-centralidempotents"></a>`CentralIdempotents`

```sml
val CentralIdempotents : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k MatCtx.mat list
```

`CentralIdempotents bdg factorPoly a` returns central primitive idempotents of `a`.

### <a name="val-primitiveidempotentsfinite"></a>`PrimitiveIdempotentsFinite`

```sml
val PrimitiveIdempotentsFinite :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> 'k MatCtx.mat list * Random.gen
```

`PrimitiveIdempotentsFinite bdg ffCtx (rng, a)` computes a complete orthogonal set of primitive idempotents over `ffCtx`.

### <a name="val-wedderburndecompositionfinite"></a>`WedderburnDecompositionFinite`

```sml
val WedderburnDecompositionFinite :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> 'k wedderburn_decomp * Random.gen
```

`WedderburnDecompositionFinite bdg ffCtx (rng, a)` decomposes finite-field `a / J(a)` into simple matrix blocks.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_mat\_sig.sml; do not edit.</sub>
