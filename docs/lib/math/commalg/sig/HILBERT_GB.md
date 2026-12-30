# signature HILBERT_GB

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **HILBERT_GB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/hilbert\_gb\_sig.sml](../../../../../lib/math/commalg/hilbert_gb_sig.sml) |

## Synopsis

```sml
signature HILBERT_GB
structure HilbertGb :> HILBERT_GB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HilbertGb`](../str/HilbertGb.md) |  | [lib/math/commalg/hilbert\_gb.sml](../../../../../lib/math/commalg/hilbert_gb.sml) |

Traverso's Hilbert-driven Groebner basis algorithm using Bayer-Stillman
monomial-ideal Hilbert series computation to prune redundant critical pairs
whenever the target Hilbert series is known in advance.

**Equivalents** Magma `GroebnerBasis` (Hilbert-driven); Singular `stdhilb`,
`hilb`.

## Interface

<pre>
signature HILBERT_GB =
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
  type <a href="#type-hilbert_series">hilbert_series</a> = {
    <a href="#fld-hilbert_series.numerator">numerator</a> : IntPoly.t,
    <a href="#fld-hilbert_series.denominatorexp">denominatorExp</a> : int
  }
  type 'a <a href="#type-hilbert_result">hilbert_result</a> = {
    <a href="#fld-hilbert_result.basis">basis</a> : 'a GroebnerCtx.poly list,
    <a href="#fld-hilbert_result.pairsskippedbyhilbert">pairsSkippedByHilbert</a> : int,
    <a href="#fld-hilbert_result.rounds">rounds</a> : int
  }
  val <a href="#val-monomialhilbertseries">monomialHilbertSeries</a> : int * MPoly.mono list -&gt; hilbert_series
  val <a href="#val-groebnerdriven">groebnerDriven</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; {<a href="#fld-groebnerdriven.ring">ring</a> : GroebnerCtx.ring, <a href="#fld-groebnerdriven.gens">gens</a> : 'a GroebnerCtx.poly list, <a href="#fld-groebnerdriven.knownhilbert">knownHilbert</a> : hilbert_series}
      -&gt; ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-changeorderdriven">changeOrderDriven</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; {<a href="#fld-changeorderdriven.sourcegb">sourceGb</a> : 'a GroebnerCtx.poly list, <a href="#fld-changeorderdriven.targetorder">targetOrder</a> : GroebnerCtx.mono_order}
      -&gt; ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision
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

### <a name="type-hilbert_series"></a>`hilbert_series`

```sml
type hilbert_series = {
  numerator : IntPoly.t,
  denominatorExp : int
}
```

Rational Hilbert series `numerator(t) / (1 - t)^denominatorExp` of a graded quotient.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_series.numerator"></a>`numerator` | `IntPoly.t` |  |
| <a name="fld-hilbert_series.denominatorexp"></a>`denominatorExp` | `int` |  |

### <a name="type-hilbert_result"></a>`hilbert_result`

```sml
type 'a hilbert_result = {
  basis : 'a GroebnerCtx.poly list,
  pairsSkippedByHilbert : int,
  rounds : int
}
```

Completed Hilbert-driven Groebner basis and pruning statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_result.basis"></a>`basis` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-hilbert_result.pairsskippedbyhilbert"></a>`pairsSkippedByHilbert` | `int` |  |
| <a name="fld-hilbert_result.rounds"></a>`rounds` | `int` |  |

### <a name="val-monomialhilbertseries"></a>`monomialHilbertSeries`

```sml
val monomialHilbertSeries : int * MPoly.mono list -> hilbert_series
```

`monomialHilbertSeries (numVars, leadMonos)` computes the Hilbert series of `K[x_1, ..., x_n] / <leadMonos>` via Bayer-Stillman divide-and-conquer.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid monomials.

**Equivalents** Magma `HilbertSeries`; Singular `hilb`.

### <a name="val-groebnerdriven"></a>`groebnerDriven`

```sml
val groebnerDriven :
    budget -> 'a RingCtx.field_ctx
    -> {ring : GroebnerCtx.ring, gens : 'a GroebnerCtx.poly list, knownHilbert : hilbert_series}
    -> ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision
```

`groebnerDriven bdg fctx {ring, gens, knownHilbert}` computes the reduced Groebner basis of homogeneous `<gens>` pruned against `knownHilbert`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` on invalid or inhomogeneous inputs.

**Equivalents** Singular `stdhilb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groebnerdriven.ring"></a>`ring` | `GroebnerCtx.ring` |  |
| <a name="fld-groebnerdriven.gens"></a>`gens` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-groebnerdriven.knownhilbert"></a>`knownHilbert` | `hilbert_series` |  |

### <a name="val-changeorderdriven"></a>`changeOrderDriven`

```sml
val changeOrderDriven :
    budget -> 'a RingCtx.field_ctx
    -> {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order}
    -> ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision
```

`changeOrderDriven bdg fctx {sourceGb, targetOrder}` computes the Hilbert series from `sourceGb` and runs Hilbert-driven conversion to `targetOrder`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `targetOrder` is not global.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-changeorderdriven.sourcegb"></a>`sourceGb` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-changeorderdriven.targetorder"></a>`targetOrder` | `GroebnerCtx.mono_order` |  |

---

<sub>Generated by runedoc from lib/math/commalg/hilbert\_gb\_sig.sml; do not edit.</sub>
