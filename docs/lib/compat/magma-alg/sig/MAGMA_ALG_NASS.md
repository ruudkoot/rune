# signature MAGMA_ALG_NASS

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_NASS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_nass\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_nass_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_NASS
structure MagmaAlgNAss :> MAGMA_ALG_NASS where type 'k comp_alg = 'k NonAssocAlg.composition_alg and type 'k jordan_alg = 'k NonAssocAlg.jordan_alg
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgNAss`](../str/MagmaAlgNAss.md) | Typed Magma V2.30 non-associative algebra compatibility facade (`H98`), dispatching directly to `NonAssocAlg`. | [lib/compat/magma/alg/magma\_alg\_nass.sml](../../../../../lib/compat/magma/alg/magma_alg_nass.sml) |

Typed Magma V2.30 non-associative algebra facade (`H98`), wrapping
[`NON_ASSOC_ALG`](../../../math/ncalg/sig/NON_ASSOC_ALG.md) composition/octonion algebras, triality, Jordan algebras,
and 27-dimensional exceptional Albert algebras `H_3(O)`.

**Equivalents** Magma V2.30 `H98` (`Non-Associative Algebras`),
[`CompositionAlgebra`](#val-compositionalgebra), [`OctonionAlgebra`](#val-octonionalgebra), [`SplitOctonionAlgebra`](#val-splitoctonionalgebra),
[`JordanAlgebra`](#val-jordanalgebra), [`SpinFactor`](#val-spinfactor), [`AlbertAlgebra`](#val-albertalgebra), [`GenericMinimalPolynomial`](#val-genericminimalpolynomial),
[`GenericTrace`](#val-generictrace), [`GenericNorm`](#val-genericnorm), [`PeirceDecomposition`](#val-peircedecomposition), `Triality`.

## Contents

[Types](#types) &middot;
[Composition, octonion, Jordan, and Albert algebra intrinsics](#composition-octonion-jordan-and-albert-algebra-intrinsics)

## Interface

<pre>
signature MAGMA_ALG_NASS =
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
  type 'k <a href="#type-comp_alg">comp_alg</a>
  type 'k <a href="#type-jordan_alg">jordan_alg</a>
  type 'k <a href="#type-generic_min_poly">generic_min_poly</a> = {
    <a href="#fld-generic_min_poly.degree">degree</a> : int,
    <a href="#fld-generic_min_poly.poly">poly</a> : 'k PolyCtx.poly,
    <a href="#fld-generic_min_poly.trace">trace</a> : 'k,
    <a href="#fld-generic_min_poly.quadtraceopt">quadTraceOpt</a> : 'k option,
    <a href="#fld-generic_min_poly.cubicnormopt">cubicNormOpt</a> : 'k option
  }
  type 'k <a href="#type-jordan_peirce">jordan_peirce</a> = {
    <a href="#fld-jordan_peirce.idempotent">idempotent</a> : 'k vector,
    <a href="#fld-jordan_peirce.j0">j0</a> : 'k VecSpace.t,
    <a href="#fld-jordan_peirce.jhalf">jHalf</a> : 'k VecSpace.t,
    <a href="#fld-jordan_peirce.j1">j1</a> : 'k VecSpace.t
  }
  type 'k <a href="#type-triality_triple">triality_triple</a> = {
    <a href="#fld-triality_triple.g1">g1</a> : 'k MatCtx.mat,
    <a href="#fld-triality_triple.g2">g2</a> : 'k MatCtx.mat,
    <a href="#fld-triality_triple.g3">g3</a> : 'k MatCtx.mat
  }
  val <a href="#val-compositionalgebra">CompositionAlgebra</a> : 'k RingCtx.field_ctx * 'k list -&gt; 'k comp_alg
  val <a href="#val-octonionalgebra">OctonionAlgebra</a> : 'k RingCtx.field_ctx * ('k * 'k * 'k) -&gt; 'k comp_alg
  val <a href="#val-splitoctonionalgebra">SplitOctonionAlgebra</a> : 'k RingCtx.field_ctx -&gt; 'k comp_alg
  val <a href="#val-octonionmul">OctonionMul</a> : 'k comp_alg * 'k vector * 'k vector -&gt; 'k vector
  val <a href="#val-octonionnorm">OctonionNorm</a> : 'k comp_alg * 'k vector -&gt; 'k
  val <a href="#val-octonionconjugate">OctonionConjugate</a> : 'k comp_alg * 'k vector -&gt; 'k vector
  val <a href="#val-trialityfromunit">TrialityFromUnit</a> : 'k comp_alg * 'k vector -&gt; 'k triality_triple
  val <a href="#val-jordanalgebra">JordanAlgebra</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -&gt; 'k jordan_alg
  val <a href="#val-spinfactor">SpinFactor</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat -&gt; 'k jordan_alg
  val <a href="#val-albertalgebra">AlbertAlgebra</a> : 'k comp_alg * ('k * 'k * 'k) -&gt; 'k jordan_alg
  val <a href="#val-splitalbertalgebra">SplitAlbertAlgebra</a> : 'k RingCtx.field_ctx -&gt; 'k jordan_alg
  val <a href="#val-jordanmul">JordanMul</a> : 'k jordan_alg * 'k vector * 'k vector -&gt; 'k vector
  val <a href="#val-genericminimalpolynomial">GenericMinimalPolynomial</a> : 'k jordan_alg * 'k vector -&gt; 'k generic_min_poly
  val <a href="#val-generictrace">GenericTrace</a> : 'k jordan_alg * 'k vector -&gt; 'k
  val <a href="#val-genericnorm">GenericNorm</a> : 'k jordan_alg * 'k vector -&gt; 'k
  val <a href="#val-peircedecomposition">PeirceDecomposition</a> : 'k jordan_alg * 'k vector -&gt; 'k jordan_peirce
  val <a href="#val-derivationalgebra">DerivationAlgebra</a> : budget -&gt; 'k jordan_alg -&gt; 'k MatCtx.mat list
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

### <a name="type-comp_alg"></a>`comp_alg`

```sml
type 'k comp_alg
```

Composition/octonion algebra ([`NON_ASSOC_ALG.composition_alg`](../../../math/ncalg/sig/NON_ASSOC_ALG.md#type-composition_alg), refined via `where type`).

### <a name="type-jordan_alg"></a>`jordan_alg`

```sml
type 'k jordan_alg
```

Jordan/Albert algebra ([`NON_ASSOC_ALG.jordan_alg`](../../../math/ncalg/sig/NON_ASSOC_ALG.md#type-jordan_alg), refined via `where type`).

### <a name="type-generic_min_poly"></a>`generic_min_poly`

```sml
type 'k generic_min_poly = {
  degree : int,
  poly : 'k PolyCtx.poly,
  trace : 'k,
  quadTraceOpt : 'k option,
  cubicNormOpt : 'k option
}
```

Generic minimal polynomial summary matching [`NON_ASSOC_ALG.generic_min_poly`](../../../math/ncalg/sig/NON_ASSOC_ALG.md#type-generic_min_poly).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generic_min_poly.degree"></a>`degree` | `int` |  |
| <a name="fld-generic_min_poly.poly"></a>`poly` | `'k PolyCtx.poly` |  |
| <a name="fld-generic_min_poly.trace"></a>`trace` | `'k` |  |
| <a name="fld-generic_min_poly.quadtraceopt"></a>`quadTraceOpt` | `'k option` |  |
| <a name="fld-generic_min_poly.cubicnormopt"></a>`cubicNormOpt` | `'k option` |  |

### <a name="type-jordan_peirce"></a>`jordan_peirce`

```sml
type 'k jordan_peirce = {
  idempotent : 'k vector,
  j0 : 'k VecSpace.t,
  jHalf : 'k VecSpace.t,
  j1 : 'k VecSpace.t
}
```

Jordan Peirce decomposition matching [`NON_ASSOC_ALG.jordan_peirce`](../../../math/ncalg/sig/NON_ASSOC_ALG.md#type-jordan_peirce).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordan_peirce.idempotent"></a>`idempotent` | `'k vector` |  |
| <a name="fld-jordan_peirce.j0"></a>`j0` | `'k VecSpace.t` |  |
| <a name="fld-jordan_peirce.jhalf"></a>`jHalf` | `'k VecSpace.t` |  |
| <a name="fld-jordan_peirce.j1"></a>`j1` | `'k VecSpace.t` |  |

### <a name="type-triality_triple"></a>`triality_triple`

```sml
type 'k triality_triple = {
  g1 : 'k MatCtx.mat,
  g2 : 'k MatCtx.mat,
  g3 : 'k MatCtx.mat
}
```

Triality triple matching [`NON_ASSOC_ALG.triality_triple`](../../../math/ncalg/sig/NON_ASSOC_ALG.md#type-triality_triple).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-triality_triple.g1"></a>`g1` | `'k MatCtx.mat` |  |
| <a name="fld-triality_triple.g2"></a>`g2` | `'k MatCtx.mat` |  |
| <a name="fld-triality_triple.g3"></a>`g3` | `'k MatCtx.mat` |  |

## Composition, octonion, Jordan, and Albert algebra intrinsics

### <a name="val-compositionalgebra"></a>`CompositionAlgebra`

```sml
val CompositionAlgebra : 'k RingCtx.field_ctx * 'k list -> 'k comp_alg
```

`CompositionAlgebra (ctx, params)` builds the Cayley-Dickson composition algebra for `params`.

### <a name="val-octonionalgebra"></a>`OctonionAlgebra`

```sml
val OctonionAlgebra : 'k RingCtx.field_ctx * ('k * 'k * 'k) -> 'k comp_alg
```

`OctonionAlgebra (ctx, params)` constructs the 8-dimensional octonion algebra `O(a, b, c)`.

### <a name="val-splitoctonionalgebra"></a>`SplitOctonionAlgebra`

```sml
val SplitOctonionAlgebra : 'k RingCtx.field_ctx -> 'k comp_alg
```

`SplitOctonionAlgebra ctx` constructs the split Zorn octonion algebra over `ctx`.

### <a name="val-octonionmul"></a>`OctonionMul`

```sml
val OctonionMul : 'k comp_alg * 'k vector * 'k vector -> 'k vector
```

`OctonionMul (oct, x, y)` multiplies octonions `x` and `y`.

### <a name="val-octonionnorm"></a>`OctonionNorm`

```sml
val OctonionNorm : 'k comp_alg * 'k vector -> 'k
```

`OctonionNorm (oct, x)` evaluates the multiplicative quadratic norm `N(x)`.

### <a name="val-octonionconjugate"></a>`OctonionConjugate`

```sml
val OctonionConjugate : 'k comp_alg * 'k vector -> 'k vector
```

`OctonionConjugate (oct, x)` computes `bar(x)`.

### <a name="val-trialityfromunit"></a>`TrialityFromUnit`

```sml
val TrialityFromUnit : 'k comp_alg * 'k vector -> 'k triality_triple
```

`TrialityFromUnit (oct, u)` builds the Moufang triality triple for unit octonion `u`.

### <a name="val-jordanalgebra"></a>`JordanAlgebra`

```sml
val JordanAlgebra : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k jordan_alg
```

`JordanAlgebra (ctx, assocTables)` constructs the special Jordan algebra `A^+`.

### <a name="val-spinfactor"></a>`SpinFactor`

```sml
val SpinFactor : 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k jordan_alg
```

`SpinFactor (ctx, gramMat)` constructs the spin-factor Jordan algebra `K (+) V`.

### <a name="val-albertalgebra"></a>`AlbertAlgebra`

```sml
val AlbertAlgebra : 'k comp_alg * ('k * 'k * 'k) -> 'k jordan_alg
```

`AlbertAlgebra (oct, weights)` constructs the 27-dimensional Albert algebra `H_3(oct, weights)`.

### <a name="val-splitalbertalgebra"></a>`SplitAlbertAlgebra`

```sml
val SplitAlbertAlgebra : 'k RingCtx.field_ctx -> 'k jordan_alg
```

`SplitAlbertAlgebra ctx` constructs the 27-dimensional split Albert algebra `H_3(O_split)`.

### <a name="val-jordanmul"></a>`JordanMul`

```sml
val JordanMul : 'k jordan_alg * 'k vector * 'k vector -> 'k vector
```

`JordanMul (j, x, y)` computes the Jordan product `x o y`.

### <a name="val-genericminimalpolynomial"></a>`GenericMinimalPolynomial`

```sml
val GenericMinimalPolynomial : 'k jordan_alg * 'k vector -> 'k generic_min_poly
```

`GenericMinimalPolynomial (j, x)` returns the generic minimal polynomial and trace/norm invariants of `x`.

### <a name="val-generictrace"></a>`GenericTrace`

```sml
val GenericTrace : 'k jordan_alg * 'k vector -> 'k
```

`GenericTrace (j, x)` returns the generic trace `T(x)`.

### <a name="val-genericnorm"></a>`GenericNorm`

```sml
val GenericNorm : 'k jordan_alg * 'k vector -> 'k
```

`GenericNorm (j, x)` returns the cubic generic norm `N(x)` on Albert algebras.

### <a name="val-peircedecomposition"></a>`PeirceDecomposition`

```sml
val PeirceDecomposition : 'k jordan_alg * 'k vector -> 'k jordan_peirce
```

`PeirceDecomposition (j, e)` computes `J = J_0(e) (+) J_{1/2}(e) (+) J_1(e)` for idempotent `e`.

### <a name="val-derivationalgebra"></a>`DerivationAlgebra`

```sml
val DerivationAlgebra : budget -> 'k jordan_alg -> 'k MatCtx.mat list
```

`DerivationAlgebra bdg j` computes a basis of `Der(j)` (`F_4` for Albert algebras).

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_nass\_sig.sml; do not edit.</sub>
