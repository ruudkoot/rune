# signature MAGMA_ALG_CLFF

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_CLFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_clff\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_clff_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_CLFF
structure MagmaAlgClff :> MAGMA_ALG_CLFF where type 'k alg = 'k CliffordAlg.t and type 'k elt = 'k CliffordAlg.elt and type 'k spinor_rep = 'k CliffordAlg.spinor_rep
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgClff`](../str/MagmaAlgClff.md) | Typed Magma V2.30 Clifford algebra compatibility facade (`H97`: `AlgClff`), dispatching directly to `CliffordAlg`. | [lib/compat/magma/alg/magma\_alg\_clff.sml](../../../../../lib/compat/magma/alg/magma_alg_clff.sml) |

Typed Magma V2.30 Clifford algebra facade (`H97`: `AlgClff`), wrapping
[`CLIFFORD_ALG`](../../../math/ncalg/sig/CLIFFORD_ALG.md) over arbitrary runtime `'k RingCtx.field_ctx` including
characteristic `2`.

**Equivalents** Magma V2.30 `H97` (`Clifford Algebras`), [`CliffordAlgebra`](#val-cliffordalgebra),
[`EvenSubalgebra`](#val-evensubalgebra), [`MainInvolution`](#val-maininvolution), [`MainAntiautomorphism`](#val-mainantiautomorphism), [`Centre`](#val-centre),
[`SpinorNorm`](#val-spinornorm), [`HomogeneousComponent`](#val-homogeneouscomponent), `RepresentationMatrix`.

## Contents

[Types](#types) &middot;
[Construction, arithmetic, grading, conjugations, and spin reps](#construction-arithmetic-grading-conjugations-and-spin-reps)

## Interface

<pre>
signature MAGMA_ALG_CLFF =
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
  type 'k <a href="#type-elt">elt</a>
  type 'k <a href="#type-spinor_rep">spinor_rep</a>
  val <a href="#val-cliffordalgebra">CliffordAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * 'k MatCtx.mat -&gt; 'k alg
  val <a href="#val-cliffordalgebraspace">CliffordAlgebraSpace</a> : budget -&gt; 'k PolarSpace.t -&gt; 'k alg
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-vectordimension">VectorDimension</a> : 'k alg -&gt; int
  val <a href="#val-fromvector">FromVector</a> : 'k alg * 'k vector -&gt; 'k elt
  val <a href="#val-mul">Mul</a> : 'k alg * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-maininvolution">MainInvolution</a> : 'k alg * 'k elt -&gt; 'k elt
  val <a href="#val-mainantiautomorphism">MainAntiautomorphism</a> : 'k alg * 'k elt -&gt; 'k elt
  val <a href="#val-cliffordconjugation">CliffordConjugation</a> : 'k alg * 'k elt -&gt; 'k elt
  val <a href="#val-homogeneouscomponent">HomogeneousComponent</a> : 'k alg * 'k elt * int -&gt; 'k elt
  val <a href="#val-evensubalgebra">EvenSubalgebra</a> : 'k alg -&gt; int * 'k elt vector * 'k MatCtx.mat vector
  val <a href="#val-centre">Centre</a> : 'k alg -&gt; 'k elt vector
  val <a href="#val-spinornorm">SpinorNorm</a> : 'k alg * 'k elt -&gt; 'k option
  val <a href="#val-spinorrepresentation">SpinorRepresentation</a> : budget -&gt; 'k alg -&gt; 'k spinor_rep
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

Clifford algebra handle ([`CLIFFORD_ALG.t`](../../../math/ncalg/sig/CLIFFORD_ALG.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Clifford algebra element ([`CLIFFORD_ALG.elt`](../../../math/ncalg/sig/CLIFFORD_ALG.md#type-elt), refined via `where type`).

### <a name="type-spinor_rep"></a>`spinor_rep`

```sml
type 'k spinor_rep
```

Faithful spinor or matrix representation ([`CLIFFORD_ALG.spinor_rep`](../../../math/ncalg/sig/CLIFFORD_ALG.md#type-spinor_rep), refined via `where type`).

## Construction, arithmetic, grading, conjugations, and spin reps

### <a name="val-cliffordalgebra"></a>`CliffordAlgebra`

```sml
val CliffordAlgebra : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k alg
```

`CliffordAlgebra bdg (ctx, qMat)` builds `Cl(K^n, Q)` for quadratic form `Q(v) = v * qMat * v^T` (including char `2`).

### <a name="val-cliffordalgebraspace"></a>`CliffordAlgebraSpace`

```sml
val CliffordAlgebraSpace : budget -> 'k PolarSpace.t -> 'k alg
```

`CliffordAlgebraSpace bdg space` builds `Cl(V, Q)` from orthogonal [`PolarSpace.t`](../../../math/linalg/sig/POLAR_SPACE.md#type-t).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension cl` returns `2^n = dim(cl)`.

### <a name="val-vectordimension"></a>`VectorDimension`

```sml
val VectorDimension : 'k alg -> int
```

`VectorDimension cl` returns `n = dim(V)`.

### <a name="val-fromvector"></a>`FromVector`

```sml
val FromVector : 'k alg * 'k vector -> 'k elt
```

`FromVector (cl, v)` embeds `v in V` as a degree-1 element of `cl`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'k alg * 'k elt * 'k elt -> 'k elt
```

`Mul (cl, x, y)` computes the Clifford product `x * y`.

### <a name="val-maininvolution"></a>`MainInvolution`

```sml
val MainInvolution : 'k alg * 'k elt -> 'k elt
```

`MainInvolution (cl, x)` applies the grade involution `alpha(v) = -v`.

### <a name="val-mainantiautomorphism"></a>`MainAntiautomorphism`

```sml
val MainAntiautomorphism : 'k alg * 'k elt -> 'k elt
```

`MainAntiautomorphism (cl, x)` applies the reversion anti-involution `beta`.

### <a name="val-cliffordconjugation"></a>`CliffordConjugation`

```sml
val CliffordConjugation : 'k alg * 'k elt -> 'k elt
```

`CliffordConjugation (cl, x)` applies `alpha o beta`.

### <a name="val-homogeneouscomponent"></a>`HomogeneousComponent`

```sml
val HomogeneousComponent : 'k alg * 'k elt * int -> 'k elt
```

`HomogeneousComponent (cl, x, k)` returns the degree-`k` blade projection of `x`.

### <a name="val-evensubalgebra"></a>`EvenSubalgebra`

```sml
val EvenSubalgebra : 'k alg -> int * 'k elt vector * 'k MatCtx.mat vector
```

`EvenSubalgebra cl` returns `(dim, basis, mulTables)` for `Cl_0(V, Q)`.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : 'k alg -> 'k elt vector
```

`Centre cl` returns a basis of `Z(Cl(V, Q))`.

### <a name="val-spinornorm"></a>`SpinorNorm`

```sml
val SpinorNorm : 'k alg * 'k elt -> 'k option
```

`SpinorNorm (cl, x)` returns `SOME (N(x))` for Lipschitz-group element `x`, else `NONE`.

### <a name="val-spinorrepresentation"></a>`SpinorRepresentation`

```sml
val SpinorRepresentation : budget -> 'k alg -> 'k spinor_rep
```

`SpinorRepresentation bdg cl` builds a compact faithful spinor matrix representation of `cl`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_clff\_sig.sml; do not edit.</sub>
