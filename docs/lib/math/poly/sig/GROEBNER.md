# signature GROEBNER

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GROEBNER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 3 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/groebner\_sig.sml](../../../../../lib/math/poly/groebner_sig.sml) |

## Synopsis

```sml
signature GROEBNER
structure Gf2Groebner :> GROEBNER where type coeff = bool
functor GroebnerFn (...) :> GROEBNER
structure RatGroebner :> GROEBNER where type coeff = Rational.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gf2Groebner`](../str/Gf2Groebner.md) | Gf2Groebner: Buchberger Groebner basis engine over GF(2). | [lib/math/poly/groebner.sml](../../../../../lib/math/poly/groebner.sml) |
| `GroebnerFn` | Multivariate polynomial Groebner bases (Buchberger's algorithm with Gebauer-Moeller criteria, Sugar selection, reduced bases, cofactor certificates, and elimination ideals) over `FIELD`, [`MPoly`](../str/MPoly.md), `RingCtx`, `MathError`, and `MathBudget`. | [lib/math/poly/groebner.sml](../../../../../lib/math/poly/groebner.sml) |
| [`RatGroebner`](../str/RatGroebner.md) | RatGroebner: Buchberger Groebner basis engine over exact rationals Q. | [lib/math/poly/groebner.sml](../../../../../lib/math/poly/groebner.sml) |

Multivariate polynomial Groebner bases (Buchberger with Gebauer-Moller
criteria, Sugar selection, reduced bases, cofactor certificates, and ideal
operations) over [`FIELD`](../../algebra/sig/FIELD.md), [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx), [`MPoly.mono`](../sig/MPOLY_CTX.md#type-mono),
[`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error), and [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t).

**Equivalents** Singular `std`/[`groebner`](#val-groebner); SageMath `Ideal.groebner_basis`;
SymPy `sympy.polys.polytools.groebner`; Magma `GroebnerBasis`.

## Interface

<pre>
signature GROEBNER =
sig
  type <a href="#type-coeff">coeff</a>
  type <a href="#type-mono">mono</a> = MPoly.mono
  datatype <a href="#type-mono_order">mono_order</a> =
      <a href="#con-lex">Lex</a>
    | <a href="#con-grlex">GrLex</a>
    | <a href="#con-grevlex">GrevLex</a>
    | <a href="#con-block">Block</a> of int * mono_order * mono_order
    | <a href="#con-weighted">Weighted</a> of int vector * mono_order
  type <a href="#type-poly">poly</a>
  type <a href="#type-ring">ring</a> = {<a href="#fld-ring.spec">spec</a> : MPoly.ring_spec, <a href="#fld-ring.order">order</a> : mono_order}
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  type <a href="#type-cofactor_cert">cofactor_cert</a> = {
    <a href="#fld-cofactor_cert.dividend">dividend</a> : poly,
    <a href="#fld-cofactor_cert.divisors">divisors</a> : poly list,
    <a href="#fld-cofactor_cert.quotients">quotients</a> : poly list,
    <a href="#fld-cofactor_cert.remainder">remainder</a> : poly
  }
  datatype <a href="#type-basis_result">basis_result</a> =
      <a href="#con-reducedbasis">ReducedBasis</a> of {
        <a href="#fld-reducedbasis.basis">basis</a> : poly list,
        <a href="#fld-reducedbasis.spolysreduced">sPolysReduced</a> : int,
        <a href="#fld-reducedbasis.pairsskipped">pairsSkipped</a> : int
      }
    | <a href="#con-budgetexhausted">BudgetExhausted</a> of {
        <a href="#fld-budgetexhausted.partialbasis">partialBasis</a> : poly list,
        <a href="#fld-budgetexhausted.spolysreduced">sPolysReduced</a> : int,
        <a href="#fld-budgetexhausted.reason">reason</a> : string
      }
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-frommpoly">fromMPoly</a> : ring * coeff MPoly.mpoly -&gt; poly
  val <a href="#val-tompoly">toMPoly</a> : coeff RingCtx.ring_ctx * poly -&gt; coeff MPoly.mpoly
  val <a href="#val-fromterms">fromTerms</a> : ring * (coeff * mono) list -&gt; poly
  val <a href="#val-toterms">toTerms</a> : poly -&gt; (coeff * mono) list
  val <a href="#val-zero">zero</a> : ring -&gt; poly
  val <a href="#val-one">one</a> : ring -&gt; poly
  val <a href="#val-iszero">isZero</a> : poly -&gt; bool
  val <a href="#val-add">add</a> : poly * poly -&gt; poly
  val <a href="#val-sub">sub</a> : poly * poly -&gt; poly
  val <a href="#val-mul">mul</a> : poly * poly -&gt; poly
  val <a href="#val-divmod">divMod</a> : poly * poly list -&gt; cofactor_cert
  val <a href="#val-verifycofactor">verifyCofactor</a> : cofactor_cert -&gt; bool
  val <a href="#val-groebnerwith">groebnerWith</a> : budget -&gt; ring * poly list -&gt; basis_result
  val <a href="#val-groebner">groebner</a> : ring * poly list -&gt; basis_result
  val <a href="#val-ismember">isMember</a> : poly list * poly -&gt; bool
  val <a href="#val-eliminatewith">eliminateWith</a> : budget -&gt; ring * poly list * int -&gt; basis_result
  val <a href="#val-tostring">toString</a> : poly -&gt; string
end
</pre>

### <a name="type-coeff"></a>`coeff`

```sml
type coeff
```

Coefficient field element type.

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
  | Block of int * mono_order * mono_order
  | Weighted of int vector * mono_order
```

Monomial ordering over `n` indeterminates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lex"></a>`Lex` |  | Pure lexicographic order (`x_0 > x_1 > ...`). |
| <a name="con-grlex"></a>`GrLex` |  | Graded lexicographic order. |
| <a name="con-grevlex"></a>`GrevLex` |  | Graded reverse lexicographic order. |
| <a name="con-block"></a>`Block` | `int * mono_order * mono_order` | Elimination block order over first `k` variables. |
| <a name="con-weighted"></a>`Weighted` | `int vector * mono_order` | Positive weight vector with tie-breaking order. |

### <a name="type-poly"></a>`poly`

```sml
type poly
```

Sparse canonical multivariate polynomial sorted descending by [`mono_order`](#type-mono_order).

### <a name="type-ring"></a>`ring`

```sml
type ring = {spec : MPoly.ring_spec, order : mono_order}
```

Polynomial ring descriptor pairing [`MPoly.ring_spec`](../sig/MPOLY_CTX.md#type-ring_spec) variables with a monomial order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring.spec"></a>`spec` | `MPoly.ring_spec` |  |
| <a name="fld-ring.order"></a>`order` | `mono_order` |  |

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  maxSPolys : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Explicit Buchberger resource ceilings derived from or paired with [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-cofactor_cert"></a>`cofactor_cert`

```sml
type cofactor_cert = {
  dividend : poly,
  divisors : poly list,
  quotients : poly list,
  remainder : poly
}
```

Checkable ideal-membership certificate `dividend = sum_i q_i * g_i + remainder`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cofactor_cert.dividend"></a>`dividend` | `poly` |  |
| <a name="fld-cofactor_cert.divisors"></a>`divisors` | `poly list` |  |
| <a name="fld-cofactor_cert.quotients"></a>`quotients` | `poly list` |  |
| <a name="fld-cofactor_cert.remainder"></a>`remainder` | `poly` |  |

### <a name="type-basis_result"></a>`basis_result`

```sml
datatype basis_result =
    ReducedBasis of {
      basis : poly list,
      sPolysReduced : int,
      pairsSkipped : int
    }
  | BudgetExhausted of {
      partialBasis : poly list,
      sPolysReduced : int,
      reason : string
    }
```

Outcome of Buchberger's algorithm.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reducedbasis"></a>`ReducedBasis` | `{ basis : poly list, sPolysReduced : int, pairsSkipped : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-reducedbasis.basis"></a>`basis` | `poly list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-reducedbasis.spolysreduced"></a>`sPolysReduced` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-reducedbasis.pairsskipped"></a>`pairsSkipped` | `int` |  |
| <a name="con-budgetexhausted"></a>`BudgetExhausted` | `{ partialBasis : poly list, sPolysReduced : int, reason : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.partialbasis"></a>`partialBasis` | `poly list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.spolysreduced"></a>`sPolysReduced` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.reason"></a>`reason` | `string` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default workstation Buchberger budget.

### <a name="val-frommpoly"></a>`fromMPoly`

```sml
val fromMPoly : ring * coeff MPoly.mpoly -> poly
```

`fromMPoly (r, p)` converts an [`MPoly.mpoly`](../sig/MPOLY_CTX.md#type-mpoly) into [`poly`](#type-poly) ordered under `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs disagree.

### <a name="val-tompoly"></a>`toMPoly`

```sml
val toMPoly : coeff RingCtx.ring_ctx * poly -> coeff MPoly.mpoly
```

`toMPoly (ctx, p)` converts `p` back to an [`MPoly.mpoly`](../sig/MPOLY_CTX.md#type-mpoly) over `ctx`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : ring * (coeff * mono) list -> poly
```

`fromTerms (r, terms)` builds a canonical sorted polynomial in `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid monomials.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : poly -> (coeff * mono) list
```

`toTerms p` extracts descending `(coeff, mono)` pairs.

### <a name="val-zero"></a>`zero`

```sml
val zero : ring -> poly
```

`zero r` returns the zero polynomial in `r`.

### <a name="val-one"></a>`one`

```sml
val one : ring -> poly
```

`one r` returns the multiplicative identity polynomial in `r`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : poly -> bool
```

`isZero p` returns `true` iff `p` has no non-zero terms.

### <a name="val-add"></a>`add`

```sml
val add : poly * poly -> poly
```

`add (a, b)` returns `a + b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-sub"></a>`sub`

```sml
val sub : poly * poly -> poly
```

`sub (a, b)` returns `a - b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-mul"></a>`mul`

```sml
val mul : poly * poly -> poly
```

`mul (a, b)` returns `a * b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-divmod"></a>`divMod`

```sml
val divMod : poly * poly list -> cofactor_cert
```

`divMod (f, gs)` performs multivariate division with remainder, returning a checkable [`cofactor_cert`](#type-cofactor_cert).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if rings differ.

### <a name="val-verifycofactor"></a>`verifyCofactor`

```sml
val verifyCofactor : cofactor_cert -> bool
```

`verifyCofactor cert` independently checks `dividend = sum_i q_i * g_i + remainder`.

### <a name="val-groebnerwith"></a>`groebnerWith`

```sml
val groebnerWith : budget -> ring * poly list -> basis_result
```

`groebnerWith bdg (r, gens)` computes the reduced Groebner basis of `<gens>` in `r` under `bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain).

### <a name="val-groebner"></a>`groebner`

```sml
val groebner : ring * poly list -> basis_result
```

`groebner (r, gens)` computes the reduced Groebner basis using [`defaultBudget`](#val-defaultbudget).

### <a name="val-ismember"></a>`isMember`

```sml
val isMember : poly list * poly -> bool
```

`isMember (gb, f)` tests whether `f` lies in `<gb>` given reduced Groebner basis `gb`.

### <a name="val-eliminatewith"></a>`eliminateWith`

```sml
val eliminateWith : budget -> ring * poly list * int -> basis_result
```

`eliminateWith bdg (r, gens, elimCount)` computes the elimination ideal `<gens> intersect K[x_elimCount, ..., x_{n-1}]`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : poly -> string
```

`toString p` formats `p` in canonical ASCII notation.

---

<sub>Generated by runedoc from lib/math/poly/groebner\_sig.sml; do not edit.</sub>
