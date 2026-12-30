# signature NON_ASSOC_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **NON_ASSOC_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/non\_assoc\_alg\_sig.sml](../../../../../lib/math/ncalg/non_assoc_alg_sig.sml) |

## Synopsis

```sml
signature NON_ASSOC_ALG
structure NonAssocAlg :> NON_ASSOC_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NonAssocAlg`](../str/NonAssocAlg.md) | Non-associative algebras (`H98`): Cayley-Dickson composition and octonion algebras, split Zorn vector-matrix octonions (valid in all characteristics), Moufang triality triples, special and spin-factor Jordan algebras, and the 27-dimensional exceptional Albert algebra `H_3(O, Gamma)` with Freudenthal adjoint `x#`, cubic norm `N(x)`, generic minimal polynomial, Peirce decomposition, and sparse exact derivation algebra (`F_4` of dimension 52). | [lib/math/ncalg/non\_assoc\_alg.sml](../../../../../lib/math/ncalg/non_assoc_alg.sml) |

Non-associative algebras (`H98`): Cayley-Dickson composition and octonion
algebras, triality triples, special and spin-factor Jordan algebras, and
27-dimensional exceptional Albert algebras `H_3(O)`.

Provides exact norm forms, conjugation, Moufang and Jordan identity checks,
generic minimal polynomials with trace/quadratic/cubic norm invariants,
Freudenthal adjoints, Peirce decompositions, and derivation algebras.

**Equivalents** Magma V2.30 `H98` (`Non-Associative Algebras`),
`CompositionAlgebra`, `OctonionAlgebra`, `SplitOctonionAlgebra`,
`JordanAlgebra`, `SpinFactor`, `AlbertAlgebra`, `GenericMinimalPolynomial`,
`GenericNorm`, `GenericTrace`, `PeirceDecomposition`, `Triality`.

## Contents

[Types](#types) &middot;
[Cayley-Dickson composition algebras and octonions](#cayley-dickson-composition-algebras-and-octonions) &middot;
[Jordan algebras and 27-dimensional exceptional Albert algebras](#jordan-algebras-and-27-dimensional-exceptional-albert-algebras) &middot;
[Unified non-associative wrapper](#unified-non-associative-wrapper)

## Interface

<pre>
signature NON_ASSOC_ALG =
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
  datatype <a href="#type-non_assoc_kind">non_assoc_kind</a> =
      <a href="#con-cayleydicksonalg">CayleyDicksonAlg</a>
    | <a href="#con-octonionalg">OctonionAlg</a>
    | <a href="#con-specialjordanalg">SpecialJordanAlg</a>
    | <a href="#con-spinfactoralg">SpinFactorAlg</a>
    | <a href="#con-albertalg">AlbertAlg</a>
    | <a href="#con-genericnonassoc">GenericNonAssoc</a>
  type 'k <a href="#type-elt">elt</a> = 'k vector
  type 'k <a href="#type-composition_alg">composition_alg</a>
  type 'k <a href="#type-jordan_alg">jordan_alg</a>
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-generic_min_poly">generic_min_poly</a> = {
    <a href="#fld-generic_min_poly.degree">degree</a> : int,
    <a href="#fld-generic_min_poly.poly">poly</a> : 'k PolyCtx.poly,
    <a href="#fld-generic_min_poly.trace">trace</a> : 'k,
    <a href="#fld-generic_min_poly.quadtraceopt">quadTraceOpt</a> : 'k option,
    <a href="#fld-generic_min_poly.cubicnormopt">cubicNormOpt</a> : 'k option
  }
  type 'k <a href="#type-jordan_peirce">jordan_peirce</a> = {
    <a href="#fld-jordan_peirce.idempotent">idempotent</a> : 'k elt,
    <a href="#fld-jordan_peirce.j0">j0</a> : 'k VecSpace.t,
    <a href="#fld-jordan_peirce.jhalf">jHalf</a> : 'k VecSpace.t,
    <a href="#fld-jordan_peirce.j1">j1</a> : 'k VecSpace.t
  }
  type 'k <a href="#type-triality_triple">triality_triple</a> = {
    <a href="#fld-triality_triple.g1">g1</a> : 'k MatCtx.mat,
    <a href="#fld-triality_triple.g2">g2</a> : 'k MatCtx.mat,
    <a href="#fld-triality_triple.g3">g3</a> : 'k MatCtx.mat
  }
  val <a href="#val-cayleydickson">cayleyDickson</a> : 'k RingCtx.field_ctx * 'k list -&gt; 'k composition_alg
  val <a href="#val-octonionalgebra">octonionAlgebra</a> : 'k RingCtx.field_ctx * ('k * 'k * 'k) -&gt; 'k composition_alg
  val <a href="#val-splitoctonionalgebra">splitOctonionAlgebra</a> : 'k RingCtx.field_ctx -&gt; 'k composition_alg
  val <a href="#val-compfield">compField</a> : 'k composition_alg -&gt; 'k RingCtx.field_ctx
  val <a href="#val-compdim">compDim</a> : 'k composition_alg -&gt; int
  val <a href="#val-compone">compOne</a> : 'k composition_alg -&gt; 'k elt
  val <a href="#val-compmul">compMul</a> : 'k composition_alg * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-compconj">compConj</a> : 'k composition_alg * 'k elt -&gt; 'k elt
  val <a href="#val-compnorm">compNorm</a> : 'k composition_alg * 'k elt -&gt; 'k
  val <a href="#val-compbilinearnorm">compBilinearNorm</a> : 'k composition_alg * 'k elt * 'k elt -&gt; 'k
  val <a href="#val-comptrace">compTrace</a> : 'k composition_alg * 'k elt -&gt; 'k
  val <a href="#val-compinvopt">compInvOpt</a> : 'k composition_alg * 'k elt -&gt; 'k elt option
  val <a href="#val-compissplit">compIsSplit</a> : 'k composition_alg -&gt; bool
  val <a href="#val-compnormmatrix">compNormMatrix</a> : 'k composition_alg -&gt; 'k MatCtx.mat
  val <a href="#val-comptomultables">compToMulTables</a> : 'k composition_alg -&gt; 'k MatCtx.mat vector
  val <a href="#val-verifycompositionidentity">verifyCompositionIdentity</a> : 'k composition_alg * 'k elt * 'k elt -&gt; bool
  val <a href="#val-verifymoufangidentities">verifyMoufangIdentities</a> : 'k composition_alg * 'k elt * 'k elt * 'k elt -&gt; bool
  val <a href="#val-trialitycheck">trialityCheck</a> : 'k composition_alg * 'k triality_triple -&gt; bool
  val <a href="#val-trialityfromunit">trialityFromUnit</a> : 'k composition_alg * 'k elt -&gt; 'k triality_triple
  val <a href="#val-specialjordan">specialJordan</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -&gt; 'k jordan_alg
  val <a href="#val-spinfactor">spinFactor</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat -&gt; 'k jordan_alg
  val <a href="#val-albertalgebra">albertAlgebra</a> : 'k composition_alg * ('k * 'k * 'k) -&gt; 'k jordan_alg
  val <a href="#val-splitalbertalgebra">splitAlbertAlgebra</a> : 'k RingCtx.field_ctx -&gt; 'k jordan_alg
  val <a href="#val-jordanfield">jordanField</a> : 'k jordan_alg -&gt; 'k RingCtx.field_ctx
  val <a href="#val-jordandim">jordanDim</a> : 'k jordan_alg -&gt; int
  val <a href="#val-jordankind">jordanKind</a> : 'k jordan_alg -&gt; non_assoc_kind
  val <a href="#val-jordanone">jordanOne</a> : 'k jordan_alg -&gt; 'k elt
  val <a href="#val-jordanmul">jordanMul</a> : 'k jordan_alg * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-jordanuop">jordanUOp</a> : 'k jordan_alg * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-jordansharp">jordanSharp</a> : 'k jordan_alg * 'k elt -&gt; 'k elt
  val <a href="#val-jordantrace">jordanTrace</a> : 'k jordan_alg * 'k elt -&gt; 'k
  val <a href="#val-jordanquadtrace">jordanQuadTrace</a> : 'k jordan_alg * 'k elt -&gt; 'k
  val <a href="#val-jordancubicnorm">jordanCubicNorm</a> : 'k jordan_alg * 'k elt -&gt; 'k
  val <a href="#val-jordangenericminpoly">jordanGenericMinPoly</a> : 'k jordan_alg * 'k elt -&gt; 'k generic_min_poly
  val <a href="#val-jordaninvopt">jordanInvOpt</a> : 'k jordan_alg * 'k elt -&gt; 'k elt option
  val <a href="#val-verifyjordanidentity">verifyJordanIdentity</a> : 'k jordan_alg * 'k elt * 'k elt -&gt; bool
  val <a href="#val-jordanpeircedecomposition">jordanPeirceDecomposition</a> : 'k jordan_alg * 'k elt -&gt; 'k jordan_peirce
  val <a href="#val-jordanderivations">jordanDerivations</a> : budget -&gt; 'k jordan_alg -&gt; 'k MatCtx.mat list
  val <a href="#val-jordantomultables">jordanToMulTables</a> : 'k jordan_alg -&gt; 'k MatCtx.mat vector
  val <a href="#val-fromcomposition">fromComposition</a> : 'k composition_alg -&gt; 'k t
  val <a href="#val-fromjordan">fromJordan</a> : 'k jordan_alg -&gt; 'k t
  val <a href="#val-frommultables">fromMulTables</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -&gt; 'k t
  val <a href="#val-kind">kind</a> : 'k t -&gt; non_assoc_kind
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-mul">mul</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-algebractx">algebraCtx</a> : 'k t -&gt; ('k, 'k elt) RingCtx.algebra_ctx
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

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../sig/NCALG_BUDGET.md#type-t).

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

### <a name="type-non_assoc_kind"></a>`non_assoc_kind`

```sml
datatype non_assoc_kind =
    CayleyDicksonAlg
  | OctonionAlg
  | SpecialJordanAlg
  | SpinFactorAlg
  | AlbertAlg
  | GenericNonAssoc
```

Classification of structured non-associative algebras.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cayleydicksonalg"></a>`CayleyDicksonAlg` |  | Iterated Cayley-Dickson doubling algebra of dimension `2^k`. |
| <a name="con-octonionalg"></a>`OctonionAlg` |  | 8-dimensional alternative composition (octonion) algebra. |
| <a name="con-specialjordanalg"></a>`SpecialJordanAlg` |  | Special Jordan algebra `A^+` with product `(x * y + y * x) / 2`. |
| <a name="con-spinfactoralg"></a>`SpinFactorAlg` |  | Quadratic spin-factor Jordan algebra `K (+) V`. |
| <a name="con-albertalg"></a>`AlbertAlg` |  | 27-dimensional exceptional cubic Jordan algebra `H_3(O, Gamma)`. |
| <a name="con-genericnonassoc"></a>`GenericNonAssoc` |  | Arbitrary structure-constant non-associative algebra. |

### <a name="type-elt"></a>`elt`

```sml
type 'k elt = 'k vector
```

Element represented as a coordinate row vector in the canonical basis.

### <a name="type-composition_alg"></a>`composition_alg`

```sml
type 'k composition_alg
```

Composition algebra (dimension `1, 2, 4, 8`) with multiplicative quadratic norm form and conjugation.

### <a name="type-jordan_alg"></a>`jordan_alg`

```sml
type 'k jordan_alg
```

Jordan algebra (special `A^+`, spin factor, or 27-dimensional exceptional Albert algebra `H_3(O)`).

### <a name="type-t"></a>`t`

```sml
type 'k t
```

General non-associative algebra handle wrapping any structured or custom non-associative algebra.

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

Generic minimal polynomial of an element in a Jordan or composition algebra with degree invariants.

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
  idempotent : 'k elt,
  j0 : 'k VecSpace.t,
  jHalf : 'k VecSpace.t,
  j1 : 'k VecSpace.t
}
```

Jordan Peirce decomposition `J = J_0(e) (+) J_{1/2}(e) (+) J_1(e)` for idempotent `e`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordan_peirce.idempotent"></a>`idempotent` | `'k elt` |  |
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

Triality triple `(g_1, g_2, g_3)` of 8-by-8 orthogonal matrices satisfying `(x * g_1) * (y * g_2) = (x * y) * g_3`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-triality_triple.g1"></a>`g1` | `'k MatCtx.mat` |  |
| <a name="fld-triality_triple.g2"></a>`g2` | `'k MatCtx.mat` |  |
| <a name="fld-triality_triple.g3"></a>`g3` | `'k MatCtx.mat` |  |

## Cayley-Dickson composition algebras and octonions

### <a name="val-cayleydickson"></a>`cayleyDickson`

```sml
val cayleyDickson : 'k RingCtx.field_ctx * 'k list -> 'k composition_alg
```

`cayleyDickson (ctx, params)` builds the `2^(length params)`\-dim Cayley-Dickson algebra over `ctx` (`length params <= 3`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `length params > 3` or any doubling parameter is zero.

**Equivalents** Magma V2.30 `CompositionAlgebra`.

### <a name="val-octonionalgebra"></a>`octonionAlgebra`

```sml
val octonionAlgebra : 'k RingCtx.field_ctx * ('k * 'k * 'k) -> 'k composition_alg
```

`octonionAlgebra (ctx, (a, b, c))` builds the 8-dimensional Cayley-Dickson octonion algebra `O(a, b, c)` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any of `a, b, c` is zero.

**Equivalents** Magma V2.30 `OctonionAlgebra`.

### <a name="val-splitoctonionalgebra"></a>`splitOctonionAlgebra`

```sml
val splitOctonionAlgebra : 'k RingCtx.field_ctx -> 'k composition_alg
```

`splitOctonionAlgebra ctx` constructs the 8-dimensional split Zorn vector-matrix octonion algebra over `ctx` (valid in all characteristics).

**Equivalents** Magma V2.30 `SplitOctonionAlgebra`.

### <a name="val-compfield"></a>`compField`

```sml
val compField : 'k composition_alg -> 'k RingCtx.field_ctx
```

`compField alg` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of composition algebra `alg`.

### <a name="val-compdim"></a>`compDim`

```sml
val compDim : 'k composition_alg -> int
```

`compDim alg` returns the dimension (`1, 2, 4`, or `8`) of `alg`.

### <a name="val-compone"></a>`compOne`

```sml
val compOne : 'k composition_alg -> 'k elt
```

`compOne alg` returns the multiplicative identity `1` of `alg`.

### <a name="val-compmul"></a>`compMul`

```sml
val compMul : 'k composition_alg * 'k elt * 'k elt -> 'k elt
```

`compMul (alg, x, y)` computes the composition-algebra product `x * y`.

### <a name="val-compconj"></a>`compConj`

```sml
val compConj : 'k composition_alg * 'k elt -> 'k elt
```

`compConj (alg, x)` computes the canonical involution `bar(x)` satisfying `x + bar(x) = T(x)*1` and `x * bar(x) = N(x)*1`.

### <a name="val-compnorm"></a>`compNorm`

```sml
val compNorm : 'k composition_alg * 'k elt -> 'k
```

`compNorm (alg, x)` evaluates the multiplicative quadratic norm form `N(x)`.

### <a name="val-compbilinearnorm"></a>`compBilinearNorm`

```sml
val compBilinearNorm : 'k composition_alg * 'k elt * 'k elt -> 'k
```

`compBilinearNorm (alg, x, y)` evaluates the polarized bilinear norm `N(x + y) - N(x) - N(y)`.

### <a name="val-comptrace"></a>`compTrace`

```sml
val compTrace : 'k composition_alg * 'k elt -> 'k
```

`compTrace (alg, x)` evaluates the linear trace `T(x) = N(x, 1)`.

### <a name="val-compinvopt"></a>`compInvOpt`

```sml
val compInvOpt : 'k composition_alg * 'k elt -> 'k elt option
```

`compInvOpt (alg, x)` returns `SOME (bar(x) / N(x))` if `N(x) <> 0`, else `NONE`.

### <a name="val-compissplit"></a>`compIsSplit`

```sml
val compIsSplit : 'k composition_alg -> bool
```

`compIsSplit alg` returns `true` iff `alg` is constructed as split or contains a nonzero zero-norm element.

### <a name="val-compnormmatrix"></a>`compNormMatrix`

```sml
val compNormMatrix : 'k composition_alg -> 'k MatCtx.mat
```

`compNormMatrix alg` returns the upper-triangular quadratic form matrix `A` with `N(x) = x * A * x^T`.

### <a name="val-comptomultables"></a>`compToMulTables`

```sml
val compToMulTables : 'k composition_alg -> 'k MatCtx.mat vector
```

`compToMulTables alg` returns the [`dim`](#val-dim) right-multiplication matrices of `alg`.

### <a name="val-verifycompositionidentity"></a>`verifyCompositionIdentity`

```sml
val verifyCompositionIdentity : 'k composition_alg * 'k elt * 'k elt -> bool
```

`verifyCompositionIdentity (alg, x, y)` checks `N(x * y) = N(x) * N(y)`.

### <a name="val-verifymoufangidentities"></a>`verifyMoufangIdentities`

```sml
val verifyMoufangIdentities : 'k composition_alg * 'k elt * 'k elt * 'k elt -> bool
```

`verifyMoufangIdentities (alg, x, y, z)` checks all three Moufang identities on `(x, y, z)`.

### <a name="val-trialitycheck"></a>`trialityCheck`

```sml
val trialityCheck : 'k composition_alg * 'k triality_triple -> bool
```

`trialityCheck (oct, triple)` verifies that `triple = {g1, g2, g3}` is a valid octonion triality triple.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `compDim oct <> 8`.

**Equivalents** Magma V2.30 `Triality`.

### <a name="val-trialityfromunit"></a>`trialityFromUnit`

```sml
val trialityFromUnit : 'k composition_alg * 'k elt -> 'k triality_triple
```

`trialityFromUnit (oct, u)` builds the canonical Moufang triality triple associated to norm-1 octonion `u`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `compDim oct <> 8` or `N(u) <> 1`.

## Jordan algebras and 27-dimensional exceptional Albert algebras

### <a name="val-specialjordan"></a>`specialJordan`

```sml
val specialJordan : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k jordan_alg
```

`specialJordan (ctx, assocMulTables)` builds the special Jordan algebra `A^+` with `x o y = (x*y + y*x) / 2` (requires `char(K) <> 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `char(K) = 2` or tables are malformed.

**Equivalents** Magma V2.30 `JordanAlgebra`.

### <a name="val-spinfactor"></a>`spinFactor`

```sml
val spinFactor : 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k jordan_alg
```

`spinFactor (ctx, gramMat)` builds the Jordan spin factor `K (+) V` for symmetric bilinear form `gramMat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gramMat` is not symmetric.

**Equivalents** Magma V2.30 `SpinFactor`.

### <a name="val-albertalgebra"></a>`albertAlgebra`

```sml
val albertAlgebra : 'k composition_alg * ('k * 'k * 'k) -> 'k jordan_alg
```

`albertAlgebra (oct, (g1, g2, g3))` constructs the 27-dim exceptional Albert algebra `H_3(oct, diag(g1, g2, g3))`.

Elements are triples `((a1, a2, a3), (x1, x2, x3))` encoding `gamma`\-Hermitian 3-by-3 octonion matrices
(requires `compDim oct = 8`, `char(K) <> 2`, and `g1 * g2 * g3 <> 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid octonion algebra, characteristic `2`, or zero weight.

**Equivalents** Magma V2.30 `AlbertAlgebra`.

### <a name="val-splitalbertalgebra"></a>`splitAlbertAlgebra`

```sml
val splitAlbertAlgebra : 'k RingCtx.field_ctx -> 'k jordan_alg
```

`splitAlbertAlgebra ctx` constructs the 27-dimensional split Albert algebra `H_3(O_split)` over `ctx` (`char(K) <> 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `char(K) = 2`.

**Equivalents** Magma V2.30 `AlbertAlgebra`.

### <a name="val-jordanfield"></a>`jordanField`

```sml
val jordanField : 'k jordan_alg -> 'k RingCtx.field_ctx
```

`jordanField j` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of Jordan algebra `j`.

### <a name="val-jordandim"></a>`jordanDim`

```sml
val jordanDim : 'k jordan_alg -> int
```

`jordanDim j` returns the dimension of `j` (`27` for an Albert algebra).

### <a name="val-jordankind"></a>`jordanKind`

```sml
val jordanKind : 'k jordan_alg -> non_assoc_kind
```

`jordanKind j` returns the [`non_assoc_kind`](#type-non_assoc_kind) of `j`.

### <a name="val-jordanone"></a>`jordanOne`

```sml
val jordanOne : 'k jordan_alg -> 'k elt
```

`jordanOne j` returns the multiplicative identity `1` of unital `j`.

### <a name="val-jordanmul"></a>`jordanMul`

```sml
val jordanMul : 'k jordan_alg * 'k elt * 'k elt -> 'k elt
```

`jordanMul (j, x, y)` computes the commutative Jordan product `x o y`.

### <a name="val-jordanuop"></a>`jordanUOp`

```sml
val jordanUOp : 'k jordan_alg * 'k elt * 'k elt -> 'k elt
```

`jordanUOp (j, x, y)` evaluates the quadratic Jordan operator `U_x(y) = 2 * x o (x o y) - x^2 o y`.

### <a name="val-jordansharp"></a>`jordanSharp`

```sml
val jordanSharp : 'k jordan_alg * 'k elt -> 'k elt
```

`jordanSharp (j, x)` computes the Freudenthal quadratic adjoint `x#` on degree-3 Albert algebras.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `j` is not a degree-3 Albert algebra.

### <a name="val-jordantrace"></a>`jordanTrace`

```sml
val jordanTrace : 'k jordan_alg * 'k elt -> 'k
```

`jordanTrace (j, x)` computes the generic linear trace `T(x)`.

**Equivalents** Magma V2.30 `GenericTrace`.

### <a name="val-jordanquadtrace"></a>`jordanQuadTrace`

```sml
val jordanQuadTrace : 'k jordan_alg * 'k elt -> 'k
```

`jordanQuadTrace (j, x)` computes the generic quadratic trace `S(x)` (second coefficient of generic minimal polynomial).

### <a name="val-jordancubicnorm"></a>`jordanCubicNorm`

```sml
val jordanCubicNorm : 'k jordan_alg * 'k elt -> 'k
```

`jordanCubicNorm (j, x)` computes the generic cubic norm `N(x)` of an Albert algebra element.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `j` is not a degree-3 Albert algebra.

**Equivalents** Magma V2.30 `GenericNorm`.

### <a name="val-jordangenericminpoly"></a>`jordanGenericMinPoly`

```sml
val jordanGenericMinPoly : 'k jordan_alg * 'k elt -> 'k generic_min_poly
```

`jordanGenericMinPoly (j, x)` computes the generic minimal polynomial and invariants of `x` in `j`.

**Equivalents** Magma V2.30 `GenericMinimalPolynomial`.

### <a name="val-jordaninvopt"></a>`jordanInvOpt`

```sml
val jordanInvOpt : 'k jordan_alg * 'k elt -> 'k elt option
```

`jordanInvOpt (j, x)` returns the Jordan inverse `x^-1` when `U_x` is invertible, else `NONE`.

### <a name="val-verifyjordanidentity"></a>`verifyJordanIdentity`

```sml
val verifyJordanIdentity : 'k jordan_alg * 'k elt * 'k elt -> bool
```

`verifyJordanIdentity (j, x, y)` checks `(x^2 o y) o x = x^2 o (y o x)`.

### <a name="val-jordanpeircedecomposition"></a>`jordanPeirceDecomposition`

```sml
val jordanPeirceDecomposition : 'k jordan_alg * 'k elt -> 'k jordan_peirce
```

`jordanPeirceDecomposition (j, e)` computes `J = J_0(e) (+) J_{1/2}(e) (+) J_1(e)` for Jordan idempotent `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e o e <> e` or `char(K) = 2`.

**Equivalents** Magma V2.30 `PeirceDecomposition`.

### <a name="val-jordanderivations"></a>`jordanDerivations`

```sml
val jordanDerivations : budget -> 'k jordan_alg -> 'k MatCtx.mat list
```

`jordanDerivations bdg j` computes a basis of derivations `Der(j)` (52-dim exceptional `F_4` for Albert algebras).

**Equivalents** Magma V2.30 `DerivationAlgebra`.

### <a name="val-jordantomultables"></a>`jordanToMulTables`

```sml
val jordanToMulTables : 'k jordan_alg -> 'k MatCtx.mat vector
```

`jordanToMulTables j` exports the multiplication matrices of `j`.

## Unified non-associative wrapper

### <a name="val-fromcomposition"></a>`fromComposition`

```sml
val fromComposition : 'k composition_alg -> 'k t
```

`fromComposition alg` wraps a composition algebra as a unified [`NON_ASSOC_ALG.t`](#type-t).

### <a name="val-fromjordan"></a>`fromJordan`

```sml
val fromJordan : 'k jordan_alg -> 'k t
```

`fromJordan alg` wraps a Jordan algebra as a unified [`NON_ASSOC_ALG.t`](#type-t).

### <a name="val-frommultables"></a>`fromMulTables`

```sml
val fromMulTables : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k t
```

`fromMulTables (ctx, mulTables)` wraps arbitrary multiplication tables as a [`NON_ASSOC_ALG.t`](#type-t).

### <a name="val-kind"></a>`kind`

```sml
val kind : 'k t -> non_assoc_kind
```

`kind alg` returns the [`non_assoc_kind`](#type-non_assoc_kind) of `alg`.

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim alg` returns the dimension of `alg`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k t * 'k elt * 'k elt -> 'k elt
```

`mul (alg, x, y)` computes `x * y` in `alg`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx alg` exposes `alg` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

---

<sub>Generated by runedoc from lib/math/ncalg/non\_assoc\_alg\_sig.sml; do not edit.</sub>
