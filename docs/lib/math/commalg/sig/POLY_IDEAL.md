# signature POLY_IDEAL

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **POLY_IDEAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/poly\_ideal\_sig.sml](../../../../../lib/math/commalg/poly_ideal_sig.sml) |

## Synopsis

```sml
signature POLY_IDEAL
structure PolyIdeal :> POLY_IDEAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolyIdeal`](../str/PolyIdeal.md) |  | [lib/math/commalg/poly\_ideal.sml](../../../../../lib/math/commalg/poly_ideal.sml) |

Polynomial ideal theory over arbitrary [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) domains:
elimination, intersection, colon/quotient, saturation, Bayer-Stillman
Hilbert series and Hilbert polynomials, exact Krull dimension and degree,
radical, Gianni-Trager-Zacharias (GTZ) and Shimoyama-Yokoyama (SY) primary
decomposition, triangular decomposition, zero-dimensional varieties, and
de Jong normalization.

**Equivalents** Magma `Ideal`, `EliminationIdeal`, `ColonIdeal`, `Saturation`,
`Radical`, `PrimaryDecomposition`, `TriangularDecomposition`, `Dimension`,
`HilbertSeries`, `HilbertPolynomial`, `Variety`, `Normalization`; Singular
[`intersect`](#val-intersect), `quotient`, `sat`, [`radical`](#val-radical), `primdecGTZ`, `primdecSY`,
`dim`, `hilb`, `normal`.

## Contents

[Construction and basic predicates](#construction-and-basic-predicates) &middot;
[Ideal algebra](#ideal-algebra) &middot;
[Dimension, Hilbert series, and degree](#dimension-hilbert-series-and-degree) &middot;
[Radical, primary decomposition, triangular sets, variety, and normalization](#radical-primary-decomposition-triangular-sets-variety-and-normalization)

## Interface

<pre>
signature POLY_IDEAL =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  type 'a <a href="#type-ideal">ideal</a>
  type <a href="#type-hilbert_data">hilbert_data</a> = {
    <a href="#fld-hilbert_data.numerator">numerator</a> : IntPoly.t,
    <a href="#fld-hilbert_data.denominatorexp">denominatorExp</a> : int,
    <a href="#fld-hilbert_data.hilbertpoly">hilbertPoly</a> : RatPoly.t,
    <a href="#fld-hilbert_data.dimension">dimension</a> : int,
    <a href="#fld-hilbert_data.degree">degree</a> : IntInf.int
  }
  type 'a <a href="#type-primary_component">primary_component</a> = {
    <a href="#fld-primary_component.primary">primary</a> : 'a ideal,
    <a href="#fld-primary_component.associatedprime">associatedPrime</a> : 'a ideal
  }
  type 'a <a href="#type-triangular_set">triangular_set</a> = {
    <a href="#fld-triangular_set.polys">polys</a> : 'a MPoly.mpoly list,
    <a href="#fld-triangular_set.initials">initials</a> : 'a MPoly.mpoly list
  }
  type 'a <a href="#type-normalization_result">normalization_result</a> = {
    <a href="#fld-normalization_result.algebraspec">algebraSpec</a> : MPoly.ring_spec,
    <a href="#fld-normalization_result.relations">relations</a> : 'a MPoly.mpoly list,
    <a href="#fld-normalization_result.embedding">embedding</a> : 'a MPoly.mpoly vector,
    <a href="#fld-normalization_result.conductor">conductor</a> : 'a ideal
  }
  val <a href="#val-fromgens">fromGens</a> : 'a RingCtx.field_ctx -&gt; GroebnerCtx.ring * 'a MPoly.mpoly list -&gt; 'a ideal
  val <a href="#val-fromgroebnerbasis">fromGroebnerBasis</a> : GroebnerCtx.ring * 'a GroebnerCtx.poly list -&gt; 'a ideal
  val <a href="#val-ringof">ringOf</a> : 'a ideal -&gt; GroebnerCtx.ring
  val <a href="#val-gens">gens</a> : 'a ideal -&gt; 'a MPoly.mpoly list
  val <a href="#val-groebnerbasis">groebnerBasis</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal
      -&gt; ('a ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-iszero">isZero</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal -&gt; bool
  val <a href="#val-isunit">isUnit</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal -&gt; bool
  val <a href="#val-ismember">isMember</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * 'a MPoly.mpoly -&gt; bool
  val <a href="#val-issubset">isSubset</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal -&gt; bool
  val <a href="#val-equal">equal</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal -&gt; bool
  val <a href="#val-ishomogeneous">isHomogeneous</a> : 'a ideal -&gt; bool
  val <a href="#val-iszerodimensional">isZeroDimensional</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal -&gt; bool
  val <a href="#val-add">add</a> : 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-mul">mul</a> : 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal -&gt; 'a ideal
  val <a href="#val-pow">pow</a> : 'a RingCtx.field_ctx -&gt; 'a ideal * int -&gt; 'a ideal
  val <a href="#val-intersect">intersect</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal
      -&gt; ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-colon">colon</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal
      -&gt; ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-saturation">saturation</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * 'a ideal
      -&gt; ('a ideal * int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-eliminate">eliminate</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal * int list
      -&gt; ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-leadingideal">leadingIdeal</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal
      -&gt; ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-hilbertdata">hilbertData</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal
      -&gt; (hilbert_data, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-dimension">dimension</a> : budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-independentsets">independentSets</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a ideal
      -&gt; (int list list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-radical">radical</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal
      -&gt; ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-primarydecomposition">primaryDecomposition</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal
      -&gt; ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-associatedprimes">associatedPrimes</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal
      -&gt; ('a ideal list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isradical">isRadical</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal -&gt; bool
  val <a href="#val-isprime">isPrime</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal -&gt; bool
  val <a href="#val-isprimary">isPrimary</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal -&gt; bool
  val <a href="#val-triangulardecomposition">triangularDecomposition</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal
      -&gt; ('a triangular_set list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-variety">variety</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal
      -&gt; ('a vector list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-varietyalgclosure">varietyAlgClosure</a> :
      budget -&gt; 'k AlgClosure.closure * 'k ideal
      -&gt; ('k AlgClosure.closure * 'k AlgClosure.elt vector list, 'k GroebnerCtx.poly list) MathError.decision
  val <a href="#val-normalization">normalization</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a ideal
      -&gt; ('a normalization_result, 'a GroebnerCtx.poly list) MathError.decision
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxSPolys : int,
  maxMatrixRows : int,
  maxMatrixCols : int,
  maxNnz : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Commutative algebra resource budget matching [`COMM_ALG_BUDGET.t`](../sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-budget.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-ideal"></a>`ideal`

```sml
type 'a ideal
```

Immutable polynomial ideal handle carrying ring, generators, and optional reduced Groebner basis witness.

### <a name="type-hilbert_data"></a>`hilbert_data`

```sml
type hilbert_data = {
  numerator : IntPoly.t,
  denominatorExp : int,
  hilbertPoly : RatPoly.t,
  dimension : int,
  degree : IntInf.int
}
```

Graded Hilbert invariants of `K[x_1, ..., x_n] / I`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_data.numerator"></a>`numerator` | `IntPoly.t` |  |
| <a name="fld-hilbert_data.denominatorexp"></a>`denominatorExp` | `int` |  |
| <a name="fld-hilbert_data.hilbertpoly"></a>`hilbertPoly` | `RatPoly.t` |  |
| <a name="fld-hilbert_data.dimension"></a>`dimension` | `int` |  |
| <a name="fld-hilbert_data.degree"></a>`degree` | `IntInf.int` |  |

### <a name="type-primary_component"></a>`primary_component`

```sml
type 'a primary_component = {
  primary : 'a ideal,
  associatedPrime : 'a ideal
}
```

Primary component `Q` paired with its associated prime ideal `P = sqrt(Q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-primary_component.primary"></a>`primary` | `'a ideal` |  |
| <a name="fld-primary_component.associatedprime"></a>`associatedPrime` | `'a ideal` |  |

### <a name="type-triangular_set"></a>`triangular_set`

```sml
type 'a triangular_set = {
  polys : 'a MPoly.mpoly list,
  initials : 'a MPoly.mpoly list
}
```

Regular triangular set with explicit non-vanishing initials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-triangular_set.polys"></a>`polys` | `'a MPoly.mpoly list` |  |
| <a name="fld-triangular_set.initials"></a>`initials` | `'a MPoly.mpoly list` |  |

### <a name="type-normalization_result"></a>`normalization_result`

```sml
type 'a normalization_result = {
  algebraSpec : MPoly.ring_spec,
  relations : 'a MPoly.mpoly list,
  embedding : 'a MPoly.mpoly vector,
  conductor : 'a ideal
}
```

Integral closure presentation of an affine domain `K[x]/I` computed by de Jong's algorithm.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalization_result.algebraspec"></a>`algebraSpec` | `MPoly.ring_spec` |  |
| <a name="fld-normalization_result.relations"></a>`relations` | `'a MPoly.mpoly list` |  |
| <a name="fld-normalization_result.embedding"></a>`embedding` | `'a MPoly.mpoly vector` |  |
| <a name="fld-normalization_result.conductor"></a>`conductor` | `'a ideal` |  |

## Construction and basic predicates

### <a name="val-fromgens"></a>`fromGens`

```sml
val fromGens : 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a MPoly.mpoly list -> 'a ideal
```

`fromGens fctx (r, gens)` constructs the polynomial ideal `<gens>` in `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if generator specs disagree with `r`.

### <a name="val-fromgroebnerbasis"></a>`fromGroebnerBasis`

```sml
val fromGroebnerBasis : GroebnerCtx.ring * 'a GroebnerCtx.poly list -> 'a ideal
```

`fromGroebnerBasis (r, gb)` constructs an ideal certified by already-reduced Groebner basis `gb`.

### <a name="val-ringof"></a>`ringOf`

```sml
val ringOf : 'a ideal -> GroebnerCtx.ring
```

`ringOf id` returns the underlying [`GroebnerCtx.ring`](../../poly/sig/GROEBNER_CTX.md#type-ring) of `id`.

### <a name="val-gens"></a>`gens`

```sml
val gens : 'a ideal -> 'a MPoly.mpoly list
```

`gens id` returns the generating polynomials of `id`.

### <a name="val-groebnerbasis"></a>`groebnerBasis`

```sml
val groebnerBasis :
    budget -> 'a RingCtx.field_ctx -> 'a ideal
    -> ('a ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision
```

`groebnerBasis bdg fctx id` computes and attaches the reduced Groebner basis witness of `id`.

**Equivalents** Magma `GroebnerBasis`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : budget -> 'a RingCtx.field_ctx -> 'a ideal -> bool
```

`isZero bdg fctx id` tests whether `id` is the zero ideal.

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : budget -> 'a RingCtx.field_ctx -> 'a ideal -> bool
```

`isUnit bdg fctx id` tests whether `1 in id`.

### <a name="val-ismember"></a>`isMember`

```sml
val isMember : budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a MPoly.mpoly -> bool
```

`isMember bdg fctx (id, f)` tests whether `f` lies in `id`.

### <a name="val-issubset"></a>`isSubset`

```sml
val isSubset : budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> bool
```

`isSubset bdg fctx (i1, i2)` tests ideal inclusion `i1 subseteq i2`.

### <a name="val-equal"></a>`equal`

```sml
val equal : budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> bool
```

`equal bdg fctx (i1, i2)` tests ideal equality `i1 = i2`.

### <a name="val-ishomogeneous"></a>`isHomogeneous`

```sml
val isHomogeneous : 'a ideal -> bool
```

`isHomogeneous id` tests whether all generators of `id` are homogeneous.

### <a name="val-iszerodimensional"></a>`isZeroDimensional`

```sml
val isZeroDimensional : budget -> 'a RingCtx.field_ctx -> 'a ideal -> bool
```

`isZeroDimensional bdg fctx id` tests whether `dim(K[x]/id) <= 0`.

## Ideal algebra

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> 'a ideal
```

`add fctx (i1, i2)` returns the ideal sum `i1 + i2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.field_ctx -> 'a ideal * 'a ideal -> 'a ideal
```

`mul fctx (i1, i2)` returns the ideal product `i1 * i2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a RingCtx.field_ctx -> 'a ideal * int -> 'a ideal
```

`pow fctx (id, k)` returns `id^k` for `k >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect :
    budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal
    -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`intersect bdg fctx (i1, i2)` computes the ideal intersection `i1 cap i2` via tag-variable elimination.

**Equivalents** Magma `meet`; Singular [`intersect`](#val-intersect).

### <a name="val-colon"></a>`colon`

```sml
val colon :
    budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal
    -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`colon bdg fctx (i1, i2)` computes the ideal quotient `(i1 : i2) = {f : f * i2 subseteq i1}`.

**Equivalents** Magma `ColonIdeal`; Singular `quotient`.

### <a name="val-saturation"></a>`saturation`

```sml
val saturation :
    budget -> 'a RingCtx.field_ctx -> 'a ideal * 'a ideal
    -> ('a ideal * int, 'a GroebnerCtx.poly list) MathError.decision
```

`saturation bdg fctx (i1, i2)` computes `(i1 : i2^oo)` together with the minimal saturation exponent `k`.

**Equivalents** Magma `Saturation`; Singular `sat`.

### <a name="val-eliminate"></a>`eliminate`

```sml
val eliminate :
    budget -> 'a RingCtx.field_ctx -> 'a ideal * int list
    -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`eliminate bdg fctx (id, elimVars)` computes the elimination ideal eliminating variable indices `elimVars`.

**Equivalents** Magma `EliminationIdeal`; Singular [`eliminate`](#val-eliminate).

### <a name="val-leadingideal"></a>`leadingIdeal`

```sml
val leadingIdeal :
    budget -> 'a RingCtx.field_ctx -> 'a ideal
    -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`leadingIdeal bdg fctx id` computes the monomial ideal generated by leading monomials of `id`.

## Dimension, Hilbert series, and degree

### <a name="val-hilbertdata"></a>`hilbertData`

```sml
val hilbertData :
    budget -> 'a RingCtx.field_ctx -> 'a ideal
    -> (hilbert_data, 'a GroebnerCtx.poly list) MathError.decision
```

`hilbertData bdg fctx id` computes the Hilbert series, Hilbert polynomial, Krull dimension, and degree of `K[x]/id`.

**Equivalents** Magma `HilbertSeries`, `HilbertPolynomial`, `Dimension`, `Degree`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : budget -> 'a RingCtx.field_ctx -> 'a ideal -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`dimension bdg fctx id` computes the exact Krull dimension of `K[x]/id` (`~1` for unit ideal).

**Equivalents** Magma `Dimension`; Singular `dim`.

### <a name="val-independentsets"></a>`independentSets`

```sml
val independentSets :
    budget -> 'a RingCtx.field_ctx -> 'a ideal
    -> (int list list, 'a GroebnerCtx.poly list) MathError.decision
```

`independentSets bdg fctx id` returns all maximal strongly independent sets of variables modulo `id`.

## Radical, primary decomposition, triangular sets, variety, and normalization

### <a name="val-radical"></a>`radical`

```sml
val radical :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal
    -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`radical bdg fctx factorUni id` computes the radical ideal `sqrt(id)` (char 0 and char `p`).

**Equivalents** Magma `Radical`; Singular [`radical`](#val-radical).

### <a name="val-primarydecomposition"></a>`primaryDecomposition`

```sml
val primaryDecomposition :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal
    -> ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision
```

`primaryDecomposition bdg fctx factorUni id` computes an irredundant primary decomposition via GTZ (dim 0) and Shimoyama-Yokoyama (dim \> 0).

**Equivalents** Magma `PrimaryDecomposition`; Singular `primdecGTZ`, `primdecSY`.

### <a name="val-associatedprimes"></a>`associatedPrimes`

```sml
val associatedPrimes :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal
    -> ('a ideal list, 'a GroebnerCtx.poly list) MathError.decision
```

`associatedPrimes bdg fctx factorUni id` returns all associated prime ideals of `id`.

**Equivalents** Magma `AssociatedPrimes`; Singular `assPrimes`.

### <a name="val-isradical"></a>`isRadical`

```sml
val isRadical :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal -> bool
```

`isRadical bdg fctx factorUni id` tests whether `id = sqrt(id)`.

### <a name="val-isprime"></a>`isPrime`

```sml
val isPrime :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal -> bool
```

`isPrime bdg fctx factorUni id` tests whether `id` is a prime ideal.

### <a name="val-isprimary"></a>`isPrimary`

```sml
val isPrimary :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal -> bool
```

`isPrimary bdg fctx factorUni id` tests whether `id` is a primary ideal.

### <a name="val-triangulardecomposition"></a>`triangularDecomposition`

```sml
val triangularDecomposition :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal
    -> ('a triangular_set list, 'a GroebnerCtx.poly list) MathError.decision
```

`triangularDecomposition bdg fctx factorUni id` decomposes zero-dimensional `id` into Lazard/Kalkbrener triangular sets.

**Equivalents** Magma `TriangularDecomposition`.

### <a name="val-variety"></a>`variety`

```sml
val variety :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal
    -> ('a vector list, 'a GroebnerCtx.poly list) MathError.decision
```

`variety bdg fctx factorUni id` returns all `K`\-rational zeros of zero-dimensional `id`.

**Equivalents** Magma `Variety`.

### <a name="val-varietyalgclosure"></a>`varietyAlgClosure`

```sml
val varietyAlgClosure :
    budget -> 'k AlgClosure.closure * 'k ideal
    -> ('k AlgClosure.closure * 'k AlgClosure.elt vector list, 'k GroebnerCtx.poly list) MathError.decision
```

`varietyAlgClosure bdg (ac, id)` returns all geometric zeros of zero-dimensional `id` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Equivalents** Magma `Variety` over `FldAC`.

### <a name="val-normalization"></a>`normalization`

```sml
val normalization :
    budget -> 'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a ideal
    -> ('a normalization_result, 'a GroebnerCtx.poly list) MathError.decision
```

`normalization bdg fctx factorUni id` computes the integral closure of affine domain `K[x]/id` via de Jong's algorithm.

**Equivalents** Magma `Normalization`; Singular `normal`.

---

<sub>Generated by runedoc from lib/math/commalg/poly\_ideal\_sig.sml; do not edit.</sub>
