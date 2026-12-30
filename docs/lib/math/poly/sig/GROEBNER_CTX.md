# signature GROEBNER_CTX

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **GROEBNER_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/groebner\_ctx\_sig.sml](../../../../../lib/math/poly/groebner_ctx_sig.sml) |

## Synopsis

```sml
signature GROEBNER_CTX
structure GroebnerCtx :> GROEBNER_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroebnerCtx`](../str/GroebnerCtx.md) |  | [lib/math/poly/groebner\_ctx.sml](../../../../../lib/math/poly/groebner_ctx.sml) |

Runtime-context multivariate Groebner and standard bases over arbitrary
[`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) and [`RingCtx.euclidean_ctx`](../../algebra/sig/RING_CTX.md#type-euclidean_ctx) (including Kandri-Rody-Kapur
strong Groebner bases over `Z` via D-polynomials and S-polynomials).

Supports global ([`Lex`](#con-lex), [`GrLex`](#con-grlex), [`GrevLex`](#con-grevlex), [`Block`](#con-block), [`ProductOrder`](#con-productorder),
[`Weighted`](#con-weighted)), local ([`NegLex`](#con-neglex), [`NegGrevLex`](#con-neggrevlex)), and general [`MatrixOrder`](#con-matrixorder)
monomial orderings, using Gebauer-Moeller + Sugar Buchberger on global
orders and Mora ecart-ordered standard bases on local/mixed orders, with
explicit [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t) ceilings returning [`MathError.decision`](../../algebra/sig/MATH_ERROR.md#type-decision).

**Equivalents** Magma `GroebnerBasis`, `NormalForm`, `EliminationIdeal`;
Singular `std`, `groebner`, `NF`; SymPy `groebner`.

## Contents

[Types](#types) &middot;
[Budgets and monomial order inspection](#budgets-and-monomial-order-inspection) &middot;
[Polynomial construction, inspection, and ring arithmetic](#polynomial-construction-inspection-and-ring-arithmetic) &middot;
[Field Groebner and standard bases](#field-groebner-and-standard-bases) &middot;
[Euclidean-domain strong Groebner bases (D-polynomials / Kandri-Rody-Kapur)](#euclidean-domain-strong-groebner-bases-d-polynomials--kandri-rody-kapur)

## Interface

<pre>
signature GROEBNER_CTX =
sig
  type <a href="#type-mono">mono</a> = MPoly.mono
  datatype <a href="#type-mono_order">mono_order</a> =
      <a href="#con-lex">Lex</a>
    | <a href="#con-grlex">GrLex</a>
    | <a href="#con-grevlex">GrevLex</a>
    | <a href="#con-neglex">NegLex</a>
    | <a href="#con-neggrevlex">NegGrevLex</a>
    | <a href="#con-block">Block</a> of int * mono_order * mono_order
    | <a href="#con-productorder">ProductOrder</a> of (int * mono_order) list
    | <a href="#con-weighted">Weighted</a> of int vector * mono_order
    | <a href="#con-matrixorder">MatrixOrder</a> of IntInf.int vector vector
  type <a href="#type-ring">ring</a> = {<a href="#fld-ring.spec">spec</a> : MPoly.ring_spec, <a href="#fld-ring.order">order</a> : mono_order}
  type 'a <a href="#type-poly">poly</a>
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  type 'a <a href="#type-cofactor_cert">cofactor_cert</a> = {
    <a href="#fld-cofactor_cert.dividend">dividend</a> : 'a poly,
    <a href="#fld-cofactor_cert.divisors">divisors</a> : 'a poly list,
    <a href="#fld-cofactor_cert.quotients">quotients</a> : 'a poly list,
    <a href="#fld-cofactor_cert.remainder">remainder</a> : 'a poly
  }
  type 'a <a href="#type-basis_info">basis_info</a> = {
    <a href="#fld-basis_info.basis">basis</a> : 'a poly list,
    <a href="#fld-basis_info.spolysreduced">sPolysReduced</a> : int,
    <a href="#fld-basis_info.dpolysreduced">dPolysReduced</a> : int,
    <a href="#fld-basis_info.pairsskipped">pairsSkipped</a> : int
  }
  type 'a <a href="#type-partial_info">partial_info</a> = {
    <a href="#fld-partial_info.partialbasis">partialBasis</a> : 'a poly list,
    <a href="#fld-partial_info.spolysreduced">sPolysReduced</a> : int,
    <a href="#fld-partial_info.dpolysreduced">dPolysReduced</a> : int
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-strict16mibbudget">strict16MiBBudget</a> : budget
  val <a href="#val-frommathbudget">fromMathBudget</a> : MathBudget.t -&gt; budget
  val <a href="#val-isglobalorder">isGlobalOrder</a> : int * mono_order -&gt; bool
  val <a href="#val-islocalorder">isLocalOrder</a> : int * mono_order -&gt; bool
  val <a href="#val-comparemono">compareMono</a> : int * mono_order -&gt; mono * mono -&gt; order
  val <a href="#val-ringof">ringOf</a> : 'a poly -&gt; ring
  val <a href="#val-frommpoly">fromMPoly</a> : 'a RingCtx.ring_ctx -&gt; ring * 'a MPoly.mpoly -&gt; 'a poly
  val <a href="#val-tompoly">toMPoly</a> : 'a RingCtx.ring_ctx -&gt; 'a poly -&gt; 'a MPoly.mpoly
  val <a href="#val-fromterms">fromTerms</a> : 'a RingCtx.ring_ctx -&gt; ring * ('a * mono) list -&gt; 'a poly
  val <a href="#val-toterms">toTerms</a> : 'a poly -&gt; ('a * mono) list
  val <a href="#val-zero">zero</a> : ring -&gt; 'a poly
  val <a href="#val-one">one</a> : 'a RingCtx.ring_ctx -&gt; ring -&gt; 'a poly
  val <a href="#val-iszero">isZero</a> : 'a poly -&gt; bool
  val <a href="#val-leadterm">leadTerm</a> : 'a poly -&gt; ('a * mono) option
  val <a href="#val-leadcoeff">leadCoeff</a> : 'a RingCtx.ring_ctx -&gt; 'a poly -&gt; 'a
  val <a href="#val-leadmono">leadMono</a> : 'a poly -&gt; mono option
  val <a href="#val-equal">equal</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; bool
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-neg">neg</a> : 'a RingCtx.ring_ctx -&gt; 'a poly -&gt; 'a poly
  val <a href="#val-scale">scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a poly -&gt; 'a poly
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-tostring">toString</a> : 'a RingCtx.ring_ctx -&gt; 'a poly -&gt; string
  val <a href="#val-divmodfield">divModField</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly list -&gt; 'a cofactor_cert
  val <a href="#val-normalformfield">normalFormField</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly list -&gt; 'a poly
  val <a href="#val-verifycofactor">verifyCofactor</a> : 'a RingCtx.ring_ctx -&gt; 'a cofactor_cert -&gt; bool
  val <a href="#val-groebnerfield">groebnerField</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; ring * 'a poly list
      -&gt; ('a basis_info, 'a partial_info) MathError.decision
  val <a href="#val-ismemberfield">isMemberField</a> : 'a RingCtx.field_ctx -&gt; 'a poly list * 'a poly -&gt; bool
  val <a href="#val-eliminatefield">eliminateField</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; ring * 'a poly list * int
      -&gt; ('a basis_info, 'a partial_info) MathError.decision
  val <a href="#val-divmodeuclidean">divModEuclidean</a> : 'a RingCtx.euclidean_ctx -&gt; 'a poly * 'a poly list -&gt; 'a cofactor_cert
  val <a href="#val-normalformeuclidean">normalFormEuclidean</a> : 'a RingCtx.euclidean_ctx -&gt; 'a poly * 'a poly list -&gt; 'a poly
  val <a href="#val-groebnereuclidean">groebnerEuclidean</a> :
      budget -&gt; 'a RingCtx.euclidean_ctx -&gt; ring * 'a poly list
      -&gt; ('a basis_info, 'a partial_info) MathError.decision
  val <a href="#val-ismembereuclidean">isMemberEuclidean</a> : 'a RingCtx.euclidean_ctx -&gt; 'a poly list * 'a poly -&gt; bool
  val <a href="#val-verifystrongbasiseuclidean">verifyStrongBasisEuclidean</a> : 'a RingCtx.euclidean_ctx -&gt; 'a poly list -&gt; bool
end
</pre>

## Types

### <a name="type-mono"></a>`mono`

```sml
type mono = MPoly.mono
```

Monomial exponent tuple shared directly with [`MPoly.mono`](../sig/MPOLY_CTX.md#type-mono).

### <a name="type-mono_order"></a>`mono_order`

```sml
datatype mono_order =
    Lex
  | GrLex
  | GrevLex
  | NegLex
  | NegGrevLex
  | Block of int * mono_order * mono_order
  | ProductOrder of (int * mono_order) list
  | Weighted of int vector * mono_order
  | MatrixOrder of IntInf.int vector vector
```

Global, local, product, weighted, and matrix monomial orderings over `n` variables.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lex"></a>`Lex` |  | Global lexicographic (`x_0 > x_1 > ...`). |
| <a name="con-grlex"></a>`GrLex` |  | Global graded lexicographic. |
| <a name="con-grevlex"></a>`GrevLex` |  | Global graded reverse lexicographic. |
| <a name="con-neglex"></a>`NegLex` |  | Local negative lexicographic (`1 > x_0, x_1, ...`). |
| <a name="con-neggrevlex"></a>`NegGrevLex` |  | Local negative graded reverse lexicographic (Singular `ds`). |
| <a name="con-block"></a>`Block` | `int * mono_order * mono_order` | Elimination block order over first `k` variables. |
| <a name="con-productorder"></a>`ProductOrder` | `(int * mono_order) list` | Product of block orders `(k_i, ord_i)` summing to `n`. |
| <a name="con-weighted"></a>`Weighted` | `int vector * mono_order` | Weight vector with tie-breaking order. |
| <a name="con-matrixorder"></a>`MatrixOrder` | `IntInf.int vector vector` | Full-column-rank integer matrix order `M * a` compared lex. |

### <a name="type-ring"></a>`ring`

```sml
type ring = {spec : MPoly.ring_spec, order : mono_order}
```

Polynomial ring descriptor pairing [`MPoly.ring_spec`](../sig/MPOLY_CTX.md#type-ring_spec) variables with a monomial order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring.spec"></a>`spec` | `MPoly.ring_spec` |  |
| <a name="fld-ring.order"></a>`order` | `mono_order` |  |

### <a name="type-poly"></a>`poly`

```sml
type 'a poly
```

Sparse canonical multivariate polynomial sorted descending by [`mono_order`](#type-mono_order).

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxSPolys : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Explicit resource ceilings paired with [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-cofactor_cert"></a>`cofactor_cert`

```sml
type 'a cofactor_cert = {
  dividend : 'a poly,
  divisors : 'a poly list,
  quotients : 'a poly list,
  remainder : 'a poly
}
```

Checkable division certificate `dividend = sum_i q_i * g_i + remainder`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cofactor_cert.dividend"></a>`dividend` | `'a poly` |  |
| <a name="fld-cofactor_cert.divisors"></a>`divisors` | `'a poly list` |  |
| <a name="fld-cofactor_cert.quotients"></a>`quotients` | `'a poly list` |  |
| <a name="fld-cofactor_cert.remainder"></a>`remainder` | `'a poly` |  |

### <a name="type-basis_info"></a>`basis_info`

```sml
type 'a basis_info = {
  basis : 'a poly list,
  sPolysReduced : int,
  dPolysReduced : int,
  pairsSkipped : int
}
```

Completed reduced Groebner or standard basis statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basis_info.basis"></a>`basis` | `'a poly list` |  |
| <a name="fld-basis_info.spolysreduced"></a>`sPolysReduced` | `int` |  |
| <a name="fld-basis_info.dpolysreduced"></a>`dPolysReduced` | `int` |  |
| <a name="fld-basis_info.pairsskipped"></a>`pairsSkipped` | `int` |  |

### <a name="type-partial_info"></a>`partial_info`

```sml
type 'a partial_info = {
  partialBasis : 'a poly list,
  sPolysReduced : int,
  dPolysReduced : int
}
```

Partial witness returned cleanly when a budget ceiling is reached.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partial_info.partialbasis"></a>`partialBasis` | `'a poly list` |  |
| <a name="fld-partial_info.spolysreduced"></a>`sPolysReduced` | `int` |  |
| <a name="fld-partial_info.dpolysreduced"></a>`dPolysReduced` | `int` |  |

## Budgets and monomial order inspection

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default workstation budget.

### <a name="val-strict16mibbudget"></a>`strict16MiBBudget`

```sml
val strict16MiBBudget : budget
```

Tight budget proven safe inside a 16 MiB fixed-heap VM.

### <a name="val-frommathbudget"></a>`fromMathBudget`

```sml
val fromMathBudget : MathBudget.t -> budget
```

`fromMathBudget mb` derives a [`GroebnerCtx.budget`](#type-budget) bounded by `mb`.

### <a name="val-isglobalorder"></a>`isGlobalOrder`

```sml
val isGlobalOrder : int * mono_order -> bool
```

`isGlobalOrder (n, ord)` returns `true` iff `x_i > 1` for all `0 <= i < n` under `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `ord` is invalid for `n`.

### <a name="val-islocalorder"></a>`isLocalOrder`

```sml
val isLocalOrder : int * mono_order -> bool
```

`isLocalOrder (n, ord)` returns `true` iff `x_i < 1` for all `0 <= i < n` under `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `ord` is invalid for `n`.

### <a name="val-comparemono"></a>`compareMono`

```sml
val compareMono : int * mono_order -> mono * mono -> order
```

`compareMono (n, ord) (a, b)` compares exponent vectors `a` and `b` under `ord`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid inputs.

## Polynomial construction, inspection, and ring arithmetic

### <a name="val-ringof"></a>`ringOf`

```sml
val ringOf : 'a poly -> ring
```

`ringOf p` returns the ring descriptor of `p`.

### <a name="val-frommpoly"></a>`fromMPoly`

```sml
val fromMPoly : 'a RingCtx.ring_ctx -> ring * 'a MPoly.mpoly -> 'a poly
```

`fromMPoly ctx (r, p)` converts an [`MPoly.mpoly`](../sig/MPOLY_CTX.md#type-mpoly) into [`poly`](#type-poly) ordered under `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if specs disagree or `r` is invalid.

### <a name="val-tompoly"></a>`toMPoly`

```sml
val toMPoly : 'a RingCtx.ring_ctx -> 'a poly -> 'a MPoly.mpoly
```

`toMPoly ctx p` converts `p` back to an [`MPoly.mpoly`](../sig/MPOLY_CTX.md#type-mpoly) over `ctx`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'a RingCtx.ring_ctx -> ring * ('a * mono) list -> 'a poly
```

`fromTerms ctx (r, terms)` builds a canonical sorted polynomial in `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid monomials or order.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'a poly -> ('a * mono) list
```

`toTerms p` extracts descending `(coeff, mono)` pairs.

### <a name="val-zero"></a>`zero`

```sml
val zero : ring -> 'a poly
```

`zero r` returns the zero polynomial in `r`.

### <a name="val-one"></a>`one`

```sml
val one : 'a RingCtx.ring_ctx -> ring -> 'a poly
```

`one ctx r` returns the multiplicative identity polynomial in `r`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a poly -> bool
```

`isZero p` returns `true` iff `p` has no nonzero terms.

### <a name="val-leadterm"></a>`leadTerm`

```sml
val leadTerm : 'a poly -> ('a * mono) option
```

`leadTerm p` returns `SOME (lc, lm)` for nonzero `p`, or `NONE` for zero.

### <a name="val-leadcoeff"></a>`leadCoeff`

```sml
val leadCoeff : 'a RingCtx.ring_ctx -> 'a poly -> 'a
```

`leadCoeff ctx p` returns the leading coefficient (`#zero ctx` for zero).

### <a name="val-leadmono"></a>`leadMono`

```sml
val leadMono : 'a poly -> mono option
```

`leadMono p` returns `SOME lm` for nonzero `p`, or `NONE` for zero.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> bool
```

`equal ctx (a, b)` tests equality of `a` and `b` in the same ring.

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`add ctx (a, b)` returns `a + b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`sub ctx (a, b)` returns `a - b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly
```

`neg ctx a` returns `-a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a RingCtx.ring_ctx -> 'a * 'a poly -> 'a poly
```

`scale ctx (c, a)` returns `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`mul ctx (a, b)` returns `a * b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a RingCtx.ring_ctx -> 'a poly -> string
```

`toString ctx p` formats `p` in canonical ASCII notation.

## Field Groebner and standard bases

### <a name="val-divmodfield"></a>`divModField`

```sml
val divModField : 'a RingCtx.field_ctx -> 'a poly * 'a poly list -> 'a cofactor_cert
```

`divModField fctx (f, gs)` performs certified global multivariate division over `fctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if rings differ or order is non-global.

### <a name="val-normalformfield"></a>`normalFormField`

```sml
val normalFormField : 'a RingCtx.field_ctx -> 'a poly * 'a poly list -> 'a poly
```

`normalFormField fctx (f, gs)` computes normal form over `fctx` (exact division for global orders, Mora ecart normal form for local/mixed orders).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-verifycofactor"></a>`verifyCofactor`

```sml
val verifyCofactor : 'a RingCtx.ring_ctx -> 'a cofactor_cert -> bool
```

`verifyCofactor ctx cert` independently checks `dividend = sum_i q_i * g_i + remainder`.

### <a name="val-groebnerfield"></a>`groebnerField`

```sml
val groebnerField :
    budget -> 'a RingCtx.field_ctx -> ring * 'a poly list
    -> ('a basis_info, 'a partial_info) MathError.decision
```

`groebnerField bdg fctx (r, gens)` computes a reduced Groebner basis (global orders) or Mora standard basis (local/mixed orders) over `fctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma `GroebnerBasis`; Singular `std`, `groebner`.

### <a name="val-ismemberfield"></a>`isMemberField`

```sml
val isMemberField : 'a RingCtx.field_ctx -> 'a poly list * 'a poly -> bool
```

`isMemberField fctx (gb, f)` tests ideal membership `f in <gb>` over `fctx`.

### <a name="val-eliminatefield"></a>`eliminateField`

```sml
val eliminateField :
    budget -> 'a RingCtx.field_ctx -> ring * 'a poly list * int
    -> ('a basis_info, 'a partial_info) MathError.decision
```

`eliminateField bdg fctx (r, gens, elimCount)` computes the elimination ideal `<gens> intersect K[x_elimCount, ..., x_{n-1}]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma `EliminationIdeal`; Singular `eliminate`.

## Euclidean-domain strong Groebner bases (D-polynomials / Kandri-Rody-Kapur)

### <a name="val-divmodeuclidean"></a>`divModEuclidean`

```sml
val divModEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly * 'a poly list -> 'a cofactor_cert
```

`divModEuclidean ectx (f, gs)` performs strong Euclidean multivariate division over `ectx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if rings differ or order is non-global.

### <a name="val-normalformeuclidean"></a>`normalFormEuclidean`

```sml
val normalFormEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly * 'a poly list -> 'a poly
```

`normalFormEuclidean ectx (f, gs)` computes strong Euclidean normal form over `ectx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if rings differ or order is non-global.

### <a name="val-groebnereuclidean"></a>`groebnerEuclidean`

```sml
val groebnerEuclidean :
    budget -> 'a RingCtx.euclidean_ctx -> ring * 'a poly list
    -> ('a basis_info, 'a partial_info) MathError.decision
```

`groebnerEuclidean bdg ectx (r, gens)` computes a minimal strong Groebner basis over Euclidean domain `ectx` (such as `Z`) via Kandri-Rody-Kapur D- and S-polynomials.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if inputs are invalid or order is non-global.

**Equivalents** Magma `GroebnerBasis` over `Z`; Singular `std` over `integer`.

### <a name="val-ismembereuclidean"></a>`isMemberEuclidean`

```sml
val isMemberEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly list * 'a poly -> bool
```

`isMemberEuclidean ectx (gb, f)` tests ideal membership `f in <gb>` given strong Groebner basis `gb` over `ectx`.

### <a name="val-verifystrongbasiseuclidean"></a>`verifyStrongBasisEuclidean`

```sml
val verifyStrongBasisEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly list -> bool
```

`verifyStrongBasisEuclidean ectx gb` certifies Kandri-Rody-Kapur's criterion: every S-polynomial and D-polynomial of `gb` strongly reduces to zero.

---

<sub>Generated by runedoc from lib/math/poly/groebner\_ctx\_sig.sml; do not edit.</sub>
