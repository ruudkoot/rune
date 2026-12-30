# signature FP_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **FP_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 65 of 65 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/fp\_alg\_sig.sml](../../../../../lib/math/ncalg/fp_alg_sig.sml) |

## Synopsis

```sml
signature FP_ALG
structure FpAlg :> FP_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FpAlg`](../str/FpAlg.md) | Finitely presented associative algebras (`H91`): free associative algebras `K<x_0, ..., x_{n-1}>`, Bergman's non-commutative Buchberger / Groebner basis algorithm under explicit [`budget`](#type-budget), Ufnarovskii / Aho-Corasick prefix automaton for finiteness and exact rational Hilbert series, finite- dimensional quotient extraction, Levandovskyy-Schoenemann PBW / G-algebras with left Groebner bases, and exterior algebras `Lambda(V)`. | [lib/math/ncalg/fp\_alg.sml](../../../../../lib/math/ncalg/fp_alg.sml) |

Finitely presented associative algebras (`H91`): free associative algebras
`K<x_1, ..., x_n>`, Bergman non-commutative Groebner bases, PBW/G-algebras,
and exterior algebras `Lambda(V)`.

Non-commutative Groebner basis completion is strictly degree- and overlap-
bounded under [`NCALG_BUDGET.t`](../sig/NCALG_BUDGET.md#type-t), returning explicit [`MathError.decision`](../../algebra/sig/MATH_ERROR.md#type-decision)
values with partial bases on budget exhaustion, plus graded Hilbert series
and finite-dimensional quotient extraction to multiplication tables.

**Equivalents** Magma V2.30 `H91` (`Finitely Presented Algebras`),
`FreeAlgebra`, `quo`, `GroebnerBasis`, `NormalForm`, `HilbertSeries`,
`PBWAlgebra`, `ExteriorAlgebra`, `Dimension`; Singular `Letterplace`,
`Plural`.

## Contents

[Types](#types) &middot;
[Free associative algebra and polynomial arithmetic](#free-associative-algebra-and-polynomial-arithmetic) &middot;
[Bergman non-commutative Groebner bases and FP quotients](#bergman-non-commutative-groebner-bases-and-fp-quotients) &middot;
[PBW / G-algebras and exterior algebras](#pbw--g-algebras-and-exterior-algebras)

## Interface

<pre>
signature FP_ALG =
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
  type <a href="#type-word">word</a> = int vector
  datatype <a href="#type-nc_order">nc_order</a> =
      <a href="#con-deglex">DegLex</a>
    | <a href="#con-degrevlex">DegRevLex</a>
    | <a href="#con-lex">Lex</a>
    | <a href="#con-weighteddeglex">WeightedDegLex</a> of int vector
  type 'k <a href="#type-free_alg">free_alg</a>
  type 'k <a href="#type-nc_poly">nc_poly</a>
  type 'k <a href="#type-fp_alg">fp_alg</a>
  type 'k <a href="#type-gb_result">gb_result</a> = {
    <a href="#fld-gb_result.basis">basis</a> : 'k nc_poly list,
    <a href="#fld-gb_result.maxdegreereached">maxDegreeReached</a> : int,
    <a href="#fld-gb_result.overlapsprocessed">overlapsProcessed</a> : int,
    <a href="#fld-gb_result.isreduced">isReduced</a> : bool
  }
  type 'k <a href="#type-gb_partial">gb_partial</a> = {
    <a href="#fld-gb_partial.partialbasis">partialBasis</a> : 'k nc_poly list,
    <a href="#fld-gb_partial.degreereached">degreeReached</a> : int,
    <a href="#fld-gb_partial.overlapsprocessed">overlapsProcessed</a> : int
  }
  type 'k <a href="#type-pbw_spec">pbw_spec</a> = {
    <a href="#fld-pbw_spec.vars">vars</a> : string vector,
    <a href="#fld-pbw_spec.order">order</a> : nc_order,
    <a href="#fld-pbw_spec.qscalars">qScalars</a> : 'k MatCtx.mat,
    <a href="#fld-pbw_spec.tails">tails</a> : 'k nc_poly vector vector
  }
  type 'k <a href="#type-pbw_alg">pbw_alg</a>
  type 'k <a href="#type-exterior_alg">exterior_alg</a>
  type <a href="#type-hilbert_series">hilbert_series</a> = {
    <a href="#fld-hilbert_series.dims">dims</a> : int vector,
    <a href="#fld-hilbert_series.rationalopt">rationalOpt</a> : (IntPoly.t * IntPoly.t) option,
    <a href="#fld-hilbert_series.isfinitedim">isFiniteDim</a> : bool
  }
  type 'k <a href="#type-finite_quotient">finite_quotient</a> = {
    <a href="#fld-finite_quotient.dim">dim</a> : int,
    <a href="#fld-finite_quotient.monomialbasis">monomialBasis</a> : word vector,
    <a href="#fld-finite_quotient.multables">mulTables</a> : 'k MatCtx.mat vector,
    <a href="#fld-finite_quotient.onecoords">oneCoords</a> : 'k vector,
    <a href="#fld-finite_quotient.tocoords">toCoords</a> : 'k nc_poly -&gt; 'k vector,
    <a href="#fld-finite_quotient.fromcoords">fromCoords</a> : 'k vector -&gt; 'k nc_poly
  }
  val <a href="#val-freealgebra">freeAlgebra</a> : 'k RingCtx.field_ctx * string vector * nc_order -&gt; 'k free_alg
  val <a href="#val-freefield">freeField</a> : 'k free_alg -&gt; 'k RingCtx.field_ctx
  val <a href="#val-freenumvars">freeNumVars</a> : 'k free_alg -&gt; int
  val <a href="#val-freevarnames">freeVarNames</a> : 'k free_alg -&gt; string vector
  val <a href="#val-freeorder">freeOrder</a> : 'k free_alg -&gt; nc_order
  val <a href="#val-zero">zero</a> : 'k free_alg -&gt; 'k nc_poly
  val <a href="#val-one">one</a> : 'k free_alg -&gt; 'k nc_poly
  val <a href="#val-var">var</a> : 'k free_alg * int -&gt; 'k nc_poly
  val <a href="#val-const">const</a> : 'k free_alg * 'k -&gt; 'k nc_poly
  val <a href="#val-fromterms">fromTerms</a> : 'k free_alg * (word * 'k) list -&gt; 'k nc_poly
  val <a href="#val-toterms">toTerms</a> : 'k nc_poly -&gt; (word * 'k) list
  val <a href="#val-iszero">isZero</a> : 'k nc_poly -&gt; bool
  val <a href="#val-degree">degree</a> : 'k nc_poly -&gt; int
  val <a href="#val-leadingtermopt">leadingTermOpt</a> : 'k nc_poly -&gt; (word * 'k) option
  val <a href="#val-monic">monic</a> : 'k free_alg * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-add">add</a> : 'k free_alg * 'k nc_poly * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-sub">sub</a> : 'k free_alg * 'k nc_poly * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-neg">neg</a> : 'k free_alg * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-scale">scale</a> : 'k free_alg * 'k * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-mul">mul</a> : 'k free_alg * 'k nc_poly * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-pow">pow</a> : 'k free_alg * 'k nc_poly * int -&gt; 'k nc_poly
  val <a href="#val-commutator">commutator</a> : 'k free_alg * 'k nc_poly * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-evalmatrix">evalMatrix</a> : 'k free_alg * 'k MatCtx.mat vector * 'k nc_poly -&gt; 'k MatCtx.mat
  val <a href="#val-tostring">toString</a> : 'k free_alg * 'k nc_poly -&gt; string
  val <a href="#val-normalform">normalForm</a> : 'k free_alg * 'k nc_poly list * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-interreduce">interreduce</a> : 'k free_alg * 'k nc_poly list -&gt; 'k nc_poly list
  val <a href="#val-isgroebnerbasis">isGroebnerBasis</a> : 'k free_alg * 'k nc_poly list -&gt; bool
  val <a href="#val-groebnerbasis">groebnerBasis</a> : budget -&gt; 'k free_alg * 'k nc_poly list -&gt; ('k gb_result, 'k gb_partial) MathError.decision
  val <a href="#val-groebnerbasistodegree">groebnerBasisToDegree</a> : budget -&gt; 'k free_alg * 'k nc_poly list * int -&gt; 'k gb_result
  val <a href="#val-fpalgebra">fpAlgebra</a> : budget -&gt; 'k free_alg * 'k nc_poly list -&gt; ('k fp_alg, 'k gb_partial) MathError.decision
  val <a href="#val-fpalgebrafrombasis">fpAlgebraFromBasis</a> : 'k free_alg * 'k nc_poly list -&gt; 'k fp_alg
  val <a href="#val-fpfreealg">fpFreeAlg</a> : 'k fp_alg -&gt; 'k free_alg
  val <a href="#val-fpbasis">fpBasis</a> : 'k fp_alg -&gt; 'k nc_poly list
  val <a href="#val-fpreduce">fpReduce</a> : 'k fp_alg * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-fpequal">fpEqual</a> : 'k fp_alg * 'k nc_poly * 'k nc_poly -&gt; bool
  val <a href="#val-fpmul">fpMul</a> : 'k fp_alg * 'k nc_poly * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-isfinitedimensional">isFiniteDimensional</a> : 'k fp_alg -&gt; bool
  val <a href="#val-hilbertseries">hilbertSeries</a> : budget -&gt; 'k fp_alg * int -&gt; hilbert_series
  val <a href="#val-monomialbasis">monomialBasis</a> : budget -&gt; 'k fp_alg -&gt; word vector option
  val <a href="#val-tofinitequotient">toFiniteQuotient</a> : budget -&gt; 'k fp_alg -&gt; 'k finite_quotient option
  val <a href="#val-pbwalgebra">pbwAlgebra</a> : 'k RingCtx.field_ctx * 'k pbw_spec -&gt; 'k pbw_alg
  val <a href="#val-weylalgebra">weylAlgebra</a> : 'k RingCtx.field_ctx * int -&gt; 'k pbw_alg
  val <a href="#val-pbwfreealg">pbwFreeAlg</a> : 'k pbw_alg -&gt; 'k free_alg
  val <a href="#val-pbwnormalize">pbwNormalize</a> : 'k pbw_alg * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-pbwmul">pbwMul</a> : 'k pbw_alg * 'k nc_poly * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-pbwleftgroebnerbasis">pbwLeftGroebnerBasis</a> : budget -&gt; 'k pbw_alg * 'k nc_poly list -&gt; ('k gb_result, 'k gb_partial) MathError.decision
  val <a href="#val-exterioralgebra">exteriorAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k exterior_alg
  val <a href="#val-exteriorrank">exteriorRank</a> : 'k exterior_alg -&gt; int
  val <a href="#val-exteriordim">exteriorDim</a> : 'k exterior_alg -&gt; int
  val <a href="#val-exteriorwedge">exteriorWedge</a> : 'k exterior_alg * 'k vector * 'k vector -&gt; 'k vector
  val <a href="#val-exteriorgradepart">exteriorGradePart</a> : 'k exterior_alg * 'k vector * int -&gt; 'k vector
  val <a href="#val-exteriortomultables">exteriorToMulTables</a> : 'k exterior_alg -&gt; 'k MatCtx.mat vector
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

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Non-commutative monomial word over 0-based generator indices (`#[]` denotes `1`).

### <a name="type-nc_order"></a>`nc_order`

```sml
datatype nc_order =
    DegLex
  | DegRevLex
  | Lex
  | WeightedDegLex of int vector
```

Admissible monomial order on non-commutative words.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deglex"></a>`DegLex` |  | Degree-lexicographic order (shortlex). |
| <a name="con-degrevlex"></a>`DegRevLex` |  | Degree reverse-lexicographic order. |
| <a name="con-lex"></a>`Lex` |  | Pure lexicographic order (not well-founded without degree bound). |
| <a name="con-weighteddeglex"></a>`WeightedDegLex` | `int vector` | Positive weight vector followed by lexicographic tie-break. |

### <a name="type-free_alg"></a>`free_alg`

```sml
type 'k free_alg
```

Free associative algebra `K<x_0, ..., x_{n-1}>` over `'k RingCtx.field_ctx`.

### <a name="type-nc_poly"></a>`nc_poly`

```sml
type 'k nc_poly
```

Canonical sparse non-commutative polynomial in `'k free_alg` sorted descending by [`nc_order`](#type-nc_order).

### <a name="type-fp_alg"></a>`fp_alg`

```sml
type 'k fp_alg
```

Quotient algebra `K<x_0, ..., x_{n-1}> / <R>` carrying its immutable Groebner basis.

### <a name="type-gb_result"></a>`gb_result`

```sml
type 'k gb_result = {
  basis : 'k nc_poly list,
  maxDegreeReached : int,
  overlapsProcessed : int,
  isReduced : bool
}
```

Complete Bergman non-commutative Groebner basis output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gb_result.basis"></a>`basis` | `'k nc_poly list` | Canonical monic Groebner basis polynomials. |
| <a name="fld-gb_result.maxdegreereached"></a>`maxDegreeReached` | `int` | Highest total word degree encountered during completion. |
| <a name="fld-gb_result.overlapsprocessed"></a>`overlapsProcessed` | `int` | Total Bergman overlap ambiguities reduced. |
| <a name="fld-gb_result.isreduced"></a>`isReduced` | `bool` | `true` iff the returned basis is fully interreduced. |

### <a name="type-gb_partial"></a>`gb_partial`

```sml
type 'k gb_partial = {
  partialBasis : 'k nc_poly list,
  degreeReached : int,
  overlapsProcessed : int
}
```

Partial witness returned inside [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) when a Bergman budget ceiling is hit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gb_partial.partialbasis"></a>`partialBasis` | `'k nc_poly list` |  |
| <a name="fld-gb_partial.degreereached"></a>`degreeReached` | `int` |  |
| <a name="fld-gb_partial.overlapsprocessed"></a>`overlapsProcessed` | `int` |  |

### <a name="type-pbw_spec"></a>`pbw_spec`

```sml
type 'k pbw_spec = {
  vars : string vector,
  order : nc_order,
  qScalars : 'k MatCtx.mat,
  tails : 'k nc_poly vector vector
}
```

Specification of a PBW / G-algebra with relations `x_j * x_i = q_{ij} * x_i * x_j + tail_{ij}` for `j > i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pbw_spec.vars"></a>`vars` | `string vector` |  |
| <a name="fld-pbw_spec.order"></a>`order` | `nc_order` |  |
| <a name="fld-pbw_spec.qscalars"></a>`qScalars` | `'k MatCtx.mat` | Nonzero commutation scalars `q_{ji}` for `j > i`. |
| <a name="fld-pbw_spec.tails"></a>`tails` | `'k nc_poly vector vector` | Lower-order tail polynomials `d_{ji}` strictly below `x_i * x_j`. |

### <a name="type-pbw_alg"></a>`pbw_alg`

```sml
type 'k pbw_alg
```

Validated Poincare-Birkhoff-Witt (PBW / G-algebra) ring over `'k RingCtx.field_ctx`.

### <a name="type-exterior_alg"></a>`exterior_alg`

```sml
type 'k exterior_alg
```

Exterior (Grassmann) algebra `Lambda(K^n)` of dimension `2^n`.

### <a name="type-hilbert_series"></a>`hilbert_series`

```sml
type hilbert_series = {
  dims : int vector,
  rationalOpt : (IntPoly.t * IntPoly.t) option,
  isFiniteDim : bool
}
```

Graded Hilbert series summary up to a requested truncation degree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_series.dims"></a>`dims` | `int vector` | Dimensions `[dim A_0, dim A_1, ..., dim A_d]`. |
| <a name="fld-hilbert_series.rationalopt"></a>`rationalOpt` | `(IntPoly.t * IntPoly.t) option` | Exact rational generating function `P(t) / Q(t)` when finite-state. |
| <a name="fld-hilbert_series.isfinitedim"></a>`isFiniteDim` | `bool` | `true` iff the Ufnarovskii word-graph is acyclic. |

### <a name="type-finite_quotient"></a>`finite_quotient`

```sml
type 'k finite_quotient = {
  dim : int,
  monomialBasis : word vector,
  mulTables : 'k MatCtx.mat vector,
  oneCoords : 'k vector,
  toCoords : 'k nc_poly -> 'k vector,
  fromCoords : 'k vector -> 'k nc_poly
}
```

Extracted finite-dimensional quotient algebra ready for [`STRUCT_CONST_ALG`](../sig/STRUCT_CONST_ALG.md) or [`ASSOC_ALG_EXT`](../sig/ASSOC_ALG_EXT.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finite_quotient.dim"></a>`dim` | `int` |  |
| <a name="fld-finite_quotient.monomialbasis"></a>`monomialBasis` | `word vector` |  |
| <a name="fld-finite_quotient.multables"></a>`mulTables` | `'k MatCtx.mat vector` |  |
| <a name="fld-finite_quotient.onecoords"></a>`oneCoords` | `'k vector` |  |
| <a name="fld-finite_quotient.tocoords"></a>`toCoords` | `'k nc_poly -> 'k vector` |  |
| <a name="fld-finite_quotient.fromcoords"></a>`fromCoords` | `'k vector -> 'k nc_poly` |  |

## Free associative algebra and polynomial arithmetic

### <a name="val-freealgebra"></a>`freeAlgebra`

```sml
val freeAlgebra : 'k RingCtx.field_ctx * string vector * nc_order -> 'k free_alg
```

`freeAlgebra (ctx, vars, order)` constructs `K<vars>` over field `ctx` with monomial order `order`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if weighted order has wrong length or non-positive weight.

**Equivalents** Magma V2.30 `FreeAlgebra`.

### <a name="val-freefield"></a>`freeField`

```sml
val freeField : 'k free_alg -> 'k RingCtx.field_ctx
```

`freeField fa` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-freenumvars"></a>`freeNumVars`

```sml
val freeNumVars : 'k free_alg -> int
```

`freeNumVars fa` returns the number of free generators `n`.

### <a name="val-freevarnames"></a>`freeVarNames`

```sml
val freeVarNames : 'k free_alg -> string vector
```

`freeVarNames fa` returns the generator names vector.

### <a name="val-freeorder"></a>`freeOrder`

```sml
val freeOrder : 'k free_alg -> nc_order
```

`freeOrder fa` returns the active [`nc_order`](#type-nc_order).

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k free_alg -> 'k nc_poly
```

`zero fa` returns the zero polynomial in `fa`.

### <a name="val-one"></a>`one`

```sml
val one : 'k free_alg -> 'k nc_poly
```

`one fa` returns the unit polynomial `1` in `fa`.

### <a name="val-var"></a>`var`

```sml
val var : 'k free_alg * int -> 'k nc_poly
```

`var (fa, i)` returns generator `x_i` (`0 <= i < freeNumVars fa`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-const"></a>`const`

```sml
val const : 'k free_alg * 'k -> 'k nc_poly
```

`const (fa, c)` embeds scalar `c` into `fa`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'k free_alg * (word * 'k) list -> 'k nc_poly
```

`fromTerms (fa, terms)` constructs a canonical polynomial summing duplicate words and dropping zeros.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any generator index in any word is out of range.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'k nc_poly -> (word * 'k) list
```

`toTerms p` returns canonical `(word, coeff)` pairs in strictly descending monomial order.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'k nc_poly -> bool
```

`isZero p` returns `true` iff `p` has no nonzero terms.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'k nc_poly -> int
```

`degree p` returns the maximum word length occurring in `p` (`~1` for zero).

### <a name="val-leadingtermopt"></a>`leadingTermOpt`

```sml
val leadingTermOpt : 'k nc_poly -> (word * 'k) option
```

`leadingTermOpt p` returns `SOME (word, coeff)` for nonzero `p`, else `NONE`.

### <a name="val-monic"></a>`monic`

```sml
val monic : 'k free_alg * 'k nc_poly -> 'k nc_poly
```

`monic (fa, p)` scales nonzero `p` to have leading coefficient `1`.

### <a name="val-add"></a>`add`

```sml
val add : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly
```

`add (fa, p, q)` computes `p + q`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly
```

`sub (fa, p, q)` computes `p - q`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k free_alg * 'k nc_poly -> 'k nc_poly
```

`neg (fa, p)` computes `-p`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'k free_alg * 'k * 'k nc_poly -> 'k nc_poly
```

`scale (fa, c, p)` computes `c * p`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly
```

`mul (fa, p, q)` computes the non-commutative product `p * q`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'k free_alg * 'k nc_poly * int -> 'k nc_poly
```

`pow (fa, p, k)` computes `p^k` for `k >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly
```

`commutator (fa, p, q)` computes `p * q - q * p`.

### <a name="val-evalmatrix"></a>`evalMatrix`

```sml
val evalMatrix : 'k free_alg * 'k MatCtx.mat vector * 'k nc_poly -> 'k MatCtx.mat
```

`evalMatrix (fa, mats, p)` evaluates `p` substituting square matrices `mats[i]` for `x_i`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `mats` has wrong length or shapes.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k free_alg * 'k nc_poly -> string
```

`toString (fa, p)` formats `p` in readable ASCII notation.

## Bergman non-commutative Groebner bases and FP quotients

### <a name="val-normalform"></a>`normalForm`

```sml
val normalForm : 'k free_alg * 'k nc_poly list * 'k nc_poly -> 'k nc_poly
```

`normalForm (fa, basis, p)` reduces `p` modulo two-sided ideal generators `basis` to canonical remainder.

**Equivalents** Magma V2.30 `NormalForm`.

### <a name="val-interreduce"></a>`interreduce`

```sml
val interreduce : 'k free_alg * 'k nc_poly list -> 'k nc_poly list
```

`interreduce (fa, gens)` computes an interreduced monic basis from `gens`.

### <a name="val-isgroebnerbasis"></a>`isGroebnerBasis`

```sml
val isGroebnerBasis : 'k free_alg * 'k nc_poly list -> bool
```

`isGroebnerBasis (fa, basis)` checks whether all overlap ambiguities among `basis` reduce to zero.

### <a name="val-groebnerbasis"></a>`groebnerBasis`

```sml
val groebnerBasis : budget -> 'k free_alg * 'k nc_poly list -> ('k gb_result, 'k gb_partial) MathError.decision
```

`groebnerBasis bdg (fa, gens)` runs Bergman's non-commutative Buchberger completion under `bdg`.

Returns [`MathError.Decided`](../../algebra/sig/MATH_ERROR.md#con-decided) when complete, or [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial basis when a degree,
polynomial-count, or overlap ceiling of `bdg` is reached.

**Equivalents** Magma V2.30 `GroebnerBasis`; Singular `Letterplace`.

### <a name="val-groebnerbasistodegree"></a>`groebnerBasisToDegree`

```sml
val groebnerBasisToDegree : budget -> 'k free_alg * 'k nc_poly list * int -> 'k gb_result
```

`groebnerBasisToDegree bdg (fa, gens, degBound)` computes the truncated non-commutative Groebner basis up to total degree `degBound`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `degBound < 0` or exceeds `#maxGbDegree bdg`.

### <a name="val-fpalgebra"></a>`fpAlgebra`

```sml
val fpAlgebra : budget -> 'k free_alg * 'k nc_poly list -> ('k fp_alg, 'k gb_partial) MathError.decision
```

`fpAlgebra bdg (fa, rels)` builds the quotient `fa / <rels>` by completing its Groebner basis within `bdg`.

**Equivalents** Magma V2.30 `quo` on `AlgFr`.

### <a name="val-fpalgebrafrombasis"></a>`fpAlgebraFromBasis`

```sml
val fpAlgebraFromBasis : 'k free_alg * 'k nc_poly list -> 'k fp_alg
```

`fpAlgebraFromBasis (fa, gb)` constructs a quotient handle directly from an already computed Groebner basis `gb`.

### <a name="val-fpfreealg"></a>`fpFreeAlg`

```sml
val fpFreeAlg : 'k fp_alg -> 'k free_alg
```

`fpFreeAlg alg` returns the ambient free algebra of `alg`.

### <a name="val-fpbasis"></a>`fpBasis`

```sml
val fpBasis : 'k fp_alg -> 'k nc_poly list
```

`fpBasis alg` returns the Groebner basis of the defining ideal of `alg`.

### <a name="val-fpreduce"></a>`fpReduce`

```sml
val fpReduce : 'k fp_alg * 'k nc_poly -> 'k nc_poly
```

`fpReduce (alg, p)` reduces `p` to its canonical normal form in `alg`.

### <a name="val-fpequal"></a>`fpEqual`

```sml
val fpEqual : 'k fp_alg * 'k nc_poly * 'k nc_poly -> bool
```

`fpEqual (alg, p, q)` tests whether `p` and `q` represent the same element of `alg`.

### <a name="val-fpmul"></a>`fpMul`

```sml
val fpMul : 'k fp_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly
```

`fpMul (alg, p, q)` multiplies `p` and `q` and reduces modulo the Groebner basis of `alg`.

### <a name="val-isfinitedimensional"></a>`isFiniteDimensional`

```sml
val isFiniteDimensional : 'k fp_alg -> bool
```

`isFiniteDimensional alg` decides whether `alg` has finite `K`\-dimension via the Ufnarovskii graph.

**Equivalents** Magma V2.30 `IsFiniteDimensional`.

### <a name="val-hilbertseries"></a>`hilbertSeries`

```sml
val hilbertSeries : budget -> 'k fp_alg * int -> hilbert_series
```

`hilbertSeries bdg (alg, maxDeg)` computes graded dimensions up to `maxDeg` and the rational Hilbert series.

**Equivalents** Magma V2.30 `HilbertSeries`.

### <a name="val-monomialbasis"></a>`monomialBasis`

```sml
val monomialBasis : budget -> 'k fp_alg -> word vector option
```

`monomialBasis bdg alg` enumerates all normal words spanning finite-dimensional `alg`, or `NONE` if infinite-dimensional.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the dimension exceeds `#maxAlgDim bdg`.

### <a name="val-tofinitequotient"></a>`toFiniteQuotient`

```sml
val toFiniteQuotient : budget -> 'k fp_alg -> 'k finite_quotient option
```

`toFiniteQuotient bdg alg` extracts multiplication tables and coordinate maps for finite-dimensional `alg`, or `NONE` if infinite-dimensional.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dimension exceeds `#maxAlgDim bdg`.

## PBW / G-algebras and exterior algebras

### <a name="val-pbwalgebra"></a>`pbwAlgebra`

```sml
val pbwAlgebra : 'k RingCtx.field_ctx * 'k pbw_spec -> 'k pbw_alg
```

`pbwAlgebra (ctx, spec)` validates the Levandovskyy-Schoenemann non-degeneracy conditions and constructs a PBW G-algebra.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any `q_{ji} = 0`, any tail violates ordering, or Jacobi overlap fails.

**Equivalents** Magma V2.30 `PBWAlgebra`; Singular `Plural`.

### <a name="val-weylalgebra"></a>`weylAlgebra`

```sml
val weylAlgebra : 'k RingCtx.field_ctx * int -> 'k pbw_alg
```

`weylAlgebra (ctx, n)` constructs the `n`\-th Weyl algebra `A_n(K)` generated by `x_1..x_n, d_1..d_n` with `[d_i, x_i] = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

### <a name="val-pbwfreealg"></a>`pbwFreeAlg`

```sml
val pbwFreeAlg : 'k pbw_alg -> 'k free_alg
```

`pbwFreeAlg alg` returns the underlying ordered free algebra of `alg`.

### <a name="val-pbwnormalize"></a>`pbwNormalize`

```sml
val pbwNormalize : 'k pbw_alg * 'k nc_poly -> 'k nc_poly
```

`pbwNormalize (alg, p)` rewrites arbitrary `p` into canonical ordered PBW monomial form.

### <a name="val-pbwmul"></a>`pbwMul`

```sml
val pbwMul : 'k pbw_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly
```

`pbwMul (alg, p, q)` computes the PBW product of `p` and `q` in canonical ordered form.

### <a name="val-pbwleftgroebnerbasis"></a>`pbwLeftGroebnerBasis`

```sml
val pbwLeftGroebnerBasis : budget -> 'k pbw_alg * 'k nc_poly list -> ('k gb_result, 'k gb_partial) MathError.decision
```

`pbwLeftGroebnerBasis bdg (alg, gens)` computes a left Groebner basis in PBW algebra `alg` under `bdg`.

### <a name="val-exterioralgebra"></a>`exteriorAlgebra`

```sml
val exteriorAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k exterior_alg
```

`exteriorAlgebra bdg (ctx, n)` constructs the exterior algebra `Lambda(K^n)` of dimension `2^n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `n < 0` or `n > #maxCliffordDim bdg`.

**Equivalents** Magma V2.30 `ExteriorAlgebra`.

### <a name="val-exteriorrank"></a>`exteriorRank`

```sml
val exteriorRank : 'k exterior_alg -> int
```

`exteriorRank ea` returns the number of degree-1 generators `n`.

### <a name="val-exteriordim"></a>`exteriorDim`

```sml
val exteriorDim : 'k exterior_alg -> int
```

`exteriorDim ea` returns `2^n`.

### <a name="val-exteriorwedge"></a>`exteriorWedge`

```sml
val exteriorWedge : 'k exterior_alg * 'k vector * 'k vector -> 'k vector
```

`exteriorWedge (ea, x, y)` computes the wedge product `x /\ y` of bitmask coordinate vectors in `Lambda(K^n)`.

### <a name="val-exteriorgradepart"></a>`exteriorGradePart`

```sml
val exteriorGradePart : 'k exterior_alg * 'k vector * int -> 'k vector
```

`exteriorGradePart (ea, x, k)` projects `x` onto its homogeneous degree-`k` component `Lambda^k(K^n)`.

### <a name="val-exteriortomultables"></a>`exteriorToMulTables`

```sml
val exteriorToMulTables : 'k exterior_alg -> 'k MatCtx.mat vector
```

`exteriorToMulTables ea` returns the `2^n` right-multiplication matrices of `ea`.

---

<sub>Generated by runedoc from lib/math/ncalg/fp\_alg\_sig.sml; do not edit.</sub>
