# signature GROEBNER

[Logic, universal algebra, term rewriting, unification, and Groebner bases](../README.md) &rsaquo; Logic and solvers &rsaquo; **GROEBNER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 3 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/logic/groebner\_sig.sml](../../../../lib/logic/groebner_sig.sml) |

## Synopsis

```sml
signature GROEBNER
structure Gf2Groebner : GROEBNER where type coeff = Gf2Field.t
functor GroebnerFn (...) :> GROEBNER
structure RatGroebner : GROEBNER where type coeff = RatField.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gf2Groebner`](../str/Gf2Groebner.md) | Gf2Groebner: Buchberger Groebner basis engine over GF(2). | [lib/logic/groebner.sml](../../../../lib/logic/groebner.sml) |
| `GroebnerFn` | GroebnerFn: Buchberger Groebner bases over an exact coefficient field. | [lib/logic/groebner.sml](../../../../lib/logic/groebner.sml) |
| [`RatGroebner`](../str/RatGroebner.md) | RatGroebner: Buchberger Groebner basis engine over exact rationals Q. | [lib/logic/groebner.sml](../../../../lib/logic/groebner.sml) |

Multivariate polynomial arithmetic and Buchberger's Groebner basis engine
parameterized over an exact [`COEFF_FIELD`](../sig/COEFF_FIELD.md).

## Interface

<pre>
signature GROEBNER =
sig
  eqtype <a href="#type-coeff">coeff</a>
  type <a href="#type-mono">mono</a> = int vector
  datatype <a href="#type-mono_order">mono_order</a> =
      <a href="#con-lex">Lex</a>
    | <a href="#con-grlex">GrLex</a>
    | <a href="#con-grevlex">GrevLex</a>
    | <a href="#con-block">Block</a> of int * mono_order * mono_order
    | <a href="#con-weighted">Weighted</a> of int vector * mono_order
  type <a href="#type-poly">poly</a>
  type <a href="#type-ring">ring</a> = {<a href="#fld-ring.vars">vars</a> : string vector, <a href="#fld-ring.order">order</a> : mono_order}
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
        <a href="#fld-reducedbasis.criteriaskipped">criteriaSkipped</a> : int
      }
    | <a href="#con-basisbudgetexhausted">BasisBudgetExhausted</a> of {
        <a href="#fld-basisbudgetexhausted.partialbasis">partialBasis</a> : poly list,
        <a href="#fld-basisbudgetexhausted.spolysreduced">sPolysReduced</a> : int,
        <a href="#fld-basisbudgetexhausted.reason">reason</a> : string
      }
  type <a href="#type-ring_encoding">ring_encoding</a> = {
    <a href="#fld-ring_encoding.sign">sign</a> : Signature.t,
    <a href="#fld-ring_encoding.ringsort">ringSort</a> : Signature.sort_id,
    <a href="#fld-ring_encoding.zerosym">zeroSym</a> : Signature.symbol_id,
    <a href="#fld-ring_encoding.onesym">oneSym</a> : Signature.symbol_id,
    <a href="#fld-ring_encoding.addsym">addSym</a> : Signature.symbol_id,
    <a href="#fld-ring_encoding.negsym">negSym</a> : Signature.symbol_id option,
    <a href="#fld-ring_encoding.subsym">subSym</a> : Signature.symbol_id option,
    <a href="#fld-ring_encoding.mulsym">mulSym</a> : Signature.symbol_id
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-zeropoly">zeroPoly</a> : ring -&gt; poly
  val <a href="#val-constpoly">constPoly</a> : ring * coeff -&gt; poly
  val <a href="#val-varpoly">varPoly</a> : ring * int -&gt; poly
  val <a href="#val-fromterms">fromTerms</a> : ring * (coeff * mono) list -&gt; poly
  val <a href="#val-toterms">toTerms</a> : poly -&gt; (coeff * mono) list
  val <a href="#val-iszeropoly">isZeroPoly</a> : poly -&gt; bool
  val <a href="#val-equalpoly">equalPoly</a> : poly * poly -&gt; bool
  val <a href="#val-totaldegree">totalDegree</a> : poly -&gt; int
  val <a href="#val-leadingterm">leadingTerm</a> : poly -&gt; (coeff * mono) option
  val <a href="#val-addpoly">addPoly</a> : poly * poly -&gt; poly
  val <a href="#val-subpoly">subPoly</a> : poly * poly -&gt; poly
  val <a href="#val-negpoly">negPoly</a> : poly -&gt; poly
  val <a href="#val-mulpoly">mulPoly</a> : poly * poly -&gt; poly
  val <a href="#val-scalepoly">scalePoly</a> : coeff * poly -&gt; poly
  val <a href="#val-makemonic">makeMonic</a> : poly -&gt; poly
  val <a href="#val-spolynomial">sPolynomial</a> : poly * poly -&gt; poly
  val <a href="#val-divmodwithcofactors">divmodWithCofactors</a> : poly * poly list -&gt; cofactor_cert
  val <a href="#val-verifycofactorcert">verifyCofactorCert</a> : cofactor_cert -&gt; bool
  val <a href="#val-groebnerbasis">groebnerBasis</a> : budget -&gt; ring * poly list -&gt; basis_result
  val <a href="#val-idealmembership">idealMembership</a> : budget -&gt; ring * poly list * poly -&gt; bool * cofactor_cert option
  val <a href="#val-idealequal">idealEqual</a> : budget -&gt; ring * poly list * poly list -&gt; bool option
  val <a href="#val-eliminationideal">eliminationIdeal</a> : budget -&gt; ring * int * poly list -&gt; basis_result
  val <a href="#val-idealintersection">idealIntersection</a> : budget -&gt; ring * poly list * poly list -&gt; basis_result
  val <a href="#val-radicalmembership">radicalMembership</a> : budget -&gt; ring * poly list * poly -&gt; bool option
  val <a href="#val-fromterm">fromTerm</a> : ring * ring_encoding * Term.t -&gt; poly
  val <a href="#val-toterm">toTerm</a> : ring_encoding * poly -&gt; Term.t
  val <a href="#val-formatpoly">formatPoly</a> : poly -&gt; string
end
</pre>

### <a name="type-coeff"></a>`coeff`

```sml
eqtype coeff
```

Coefficient field element type.

### <a name="type-mono"></a>`mono`

```sml
type mono = int vector
```

Dense non-negative exponent tuple `[e_0, ..., e_{n-1}]` representing `x_0^e_0 ... x_{n-1}^e_{n-1}`.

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
| <a name="con-grlex"></a>`GrLex` |  | Graded lexicographic order (total degree, then Lex). |
| <a name="con-grevlex"></a>`GrevLex` |  | Graded reverse lexicographic order (best for Buchberger). |
| <a name="con-block"></a>`Block` | `int * mono_order * mono_order` | Elimination block order separating first `k` vars. |
| <a name="con-weighted"></a>`Weighted` | `int vector * mono_order` | Positive weight vector with tie-breaking [`mono_order`](#type-mono_order). |

### <a name="type-poly"></a>`poly`

```sml
type poly
```

Sparse canonical multivariate polynomial sorted descending by its [`mono_order`](#type-mono_order).

### <a name="type-ring"></a>`ring`

```sml
type ring = {vars : string vector, order : mono_order}
```

Polynomial ring environment naming its ordered indeterminates and monomial order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring.vars"></a>`vars` | `string vector` |  |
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

Resource caps preventing doubly-exponential Buchberger blowup.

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

Checkable division/ideal-membership cofactor certificate `dividend = sum_i q_i * g_i + remainder`.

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
      criteriaSkipped : int
    }
  | BasisBudgetExhausted of {
      partialBasis : poly list,
      sPolysReduced : int,
      reason : string
    }
```

Outcome of Buchberger's algorithm.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reducedbasis"></a>`ReducedBasis` | `{ basis : poly list, sPolysReduced : int, criteriaSkipped : int }` | Unique canonical monic reduced Groebner basis. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-reducedbasis.basis"></a>`basis` | `poly list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-reducedbasis.spolysreduced"></a>`sPolysReduced` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-reducedbasis.criteriaskipped"></a>`criteriaSkipped` | `int` |  |
| <a name="con-basisbudgetexhausted"></a>`BasisBudgetExhausted` | `{ partialBasis : poly list, sPolysReduced : int, reason : string }` | Stopped cleanly upon hitting a resource bound. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-basisbudgetexhausted.partialbasis"></a>`partialBasis` | `poly list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-basisbudgetexhausted.spolysreduced"></a>`sPolysReduced` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-basisbudgetexhausted.reason"></a>`reason` | `string` |  |

### <a name="type-ring_encoding"></a>`ring_encoding`

```sml
type ring_encoding = {
  sign : Signature.t,
  ringSort : Signature.sort_id,
  zeroSym : Signature.symbol_id,
  oneSym : Signature.symbol_id,
  addSym : Signature.symbol_id,
  negSym : Signature.symbol_id option,
  subSym : Signature.symbol_id option,
  mulSym : Signature.symbol_id
}
```

Ring signature mapping for bidirectional `Term.t <-> poly` conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_encoding.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-ring_encoding.ringsort"></a>`ringSort` | `Signature.sort_id` |  |
| <a name="fld-ring_encoding.zerosym"></a>`zeroSym` | `Signature.symbol_id` |  |
| <a name="fld-ring_encoding.onesym"></a>`oneSym` | `Signature.symbol_id` |  |
| <a name="fld-ring_encoding.addsym"></a>`addSym` | `Signature.symbol_id` |  |
| <a name="fld-ring_encoding.negsym"></a>`negSym` | `Signature.symbol_id option` |  |
| <a name="fld-ring_encoding.subsym"></a>`subSym` | `Signature.symbol_id option` |  |
| <a name="fld-ring_encoding.mulsym"></a>`mulSym` | `Signature.symbol_id` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default Buchberger budget (`5000` S-polynomials, `256` basis polys, max degree `64`, `20000` terms).

### <a name="val-zeropoly"></a>`zeroPoly`

```sml
val zeroPoly : ring -> poly
```

`zeroPoly r` returns the zero polynomial in `r`.

### <a name="val-constpoly"></a>`constPoly`

```sml
val constPoly : ring * coeff -> poly
```

`constPoly (r, c)` returns the constant polynomial `c` in `r`.

### <a name="val-varpoly"></a>`varPoly`

```sml
val varPoly : ring * int -> poly
```

`varPoly (r, idx)` returns the single indeterminate `x_idx` in `r`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : ring * (coeff * mono) list -> poly
```

`fromTerms (r, terms)` builds a canonical normalized polynomial from `(coeff * mono)` pairs.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : poly -> (coeff * mono) list
```

`toTerms p` returns the canonical descending `(coeff * mono)` list of `p`.

### <a name="val-iszeropoly"></a>`isZeroPoly`

```sml
val isZeroPoly : poly -> bool
```

`isZeroPoly p` returns `true` iff `p` is the zero polynomial.

**Example** `isZeroPoly (zeroPoly {vars = Vector.fromList ["x"], order = GrevLex})`

### <a name="val-equalpoly"></a>`equalPoly`

```sml
val equalPoly : poly * poly -> bool
```

`equalPoly (p, q)` tests exact polynomial equality in the same ring.

### <a name="val-totaldegree"></a>`totalDegree`

```sml
val totalDegree : poly -> int
```

`totalDegree p` returns the maximum total degree of `p` (`~1` for the zero polynomial).

### <a name="val-leadingterm"></a>`leadingTerm`

```sml
val leadingTerm : poly -> (coeff * mono) option
```

`leadingTerm p` returns `SOME (lc, lm)` for nonzero `p`, or `NONE` for zero.

### <a name="val-addpoly"></a>`addPoly`

```sml
val addPoly : poly * poly -> poly
```

`addPoly (p, q)` returns `p + q`.

### <a name="val-subpoly"></a>`subPoly`

```sml
val subPoly : poly * poly -> poly
```

`subPoly (p, q)` returns `p - q`.

### <a name="val-negpoly"></a>`negPoly`

```sml
val negPoly : poly -> poly
```

`negPoly p` returns `-p`.

### <a name="val-mulpoly"></a>`mulPoly`

```sml
val mulPoly : poly * poly -> poly
```

`mulPoly (p, q)` returns `p * q`.

### <a name="val-scalepoly"></a>`scalePoly`

```sml
val scalePoly : coeff * poly -> poly
```

`scalePoly (c, p)` returns `c * p`.

### <a name="val-makemonic"></a>`makeMonic`

```sml
val makeMonic : poly -> poly
```

`makeMonic p` divides nonzero `p` by its leading coefficient so `lc = 1`.

### <a name="val-spolynomial"></a>`sPolynomial`

```sml
val sPolynomial : poly * poly -> poly
```

`sPolynomial (p, q)` computes the S-polynomial `S(p, q)` of two nonzero polynomials.

### <a name="val-divmodwithcofactors"></a>`divmodWithCofactors`

```sml
val divmodWithCofactors : poly * poly list -> cofactor_cert
```

`divmodWithCofactors (f, gs)` divides `f` by `gs`, returning a checkable [`cofactor_cert`](#type-cofactor_cert).

### <a name="val-verifycofactorcert"></a>`verifyCofactorCert`

```sml
val verifyCofactorCert : cofactor_cert -> bool
```

`verifyCofactorCert cert` independently checks `dividend = sum_i q_i * g_i + remainder`.

### <a name="val-groebnerbasis"></a>`groebnerBasis`

```sml
val groebnerBasis : budget -> ring * poly list -> basis_result
```

`groebnerBasis bdg (r, gens)` computes the reduced Groebner basis via Gebauer-Moller + Sugar.

### <a name="val-idealmembership"></a>`idealMembership`

```sml
val idealMembership : budget -> ring * poly list * poly -> bool * cofactor_cert option
```

`idealMembership bdg (r, gens, f)` tests `f in <gens>` and returns `(isMember, cert)`.

### <a name="val-idealequal"></a>`idealEqual`

```sml
val idealEqual : budget -> ring * poly list * poly list -> bool option
```

`idealEqual bdg (r, gens1, gens2)` checks `<gens1> = <gens2>` via canonical reduced bases.

### <a name="val-eliminationideal"></a>`eliminationIdeal`

```sml
val eliminationIdeal : budget -> ring * int * poly list -> basis_result
```

`eliminationIdeal bdg (r, k, gens)` eliminates the first `k` variables via a [`Block`](#con-block) order.

### <a name="val-idealintersection"></a>`idealIntersection`

```sml
val idealIntersection : budget -> ring * poly list * poly list -> basis_result
```

`idealIntersection bdg (r, gens1, gens2)` computes `<gens1> cap <gens2>` via auxiliary variable `t`.

### <a name="val-radicalmembership"></a>`radicalMembership`

```sml
val radicalMembership : budget -> ring * poly list * poly -> bool option
```

`radicalMembership bdg (r, gens, f)` tests `f in sqrt(<gens>)` via Rabinowitsch's trick.

### <a name="val-fromterm"></a>`fromTerm`

```sml
val fromTerm : ring * ring_encoding * Term.t -> poly
```

`fromTerm (r, enc, tm)` converts a ring [`Term.t`](../sig/TERM.md#type-t) into a canonical [`poly`](#type-poly).

### <a name="val-toterm"></a>`toTerm`

```sml
val toTerm : ring_encoding * poly -> Term.t
```

`toTerm (enc, p)` converts a canonical [`poly`](#type-poly) back into a ring [`Term.t`](../sig/TERM.md#type-t).

### <a name="val-formatpoly"></a>`formatPoly`

```sml
val formatPoly : poly -> string
```

`formatPoly p` renders `p` in readable algebraic notation (e.g. `x^2*y - 3*z + 1`).

---

<sub>Generated by runedoc from lib/logic/groebner\_sig.sml; do not edit.</sub>
