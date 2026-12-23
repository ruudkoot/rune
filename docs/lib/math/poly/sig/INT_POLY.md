# signature INT_POLY

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **INT_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/int\_poly\_sig.sml](../../../../../lib/math/poly/int_poly_sig.sml) |

## Synopsis

```sml
signature INT_POLY
structure IntPoly :> INT_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IntPoly`](../str/IntPoly.md) |  | [lib/math/poly/int\_poly.sml](../../../../../lib/math/poly/int_poly.sml) |

Dense univariate polynomials over `Z` ([`IntInf.int`](../../../basis/sig/INTEGER.md#type-int)) with Karatsuba/Kronecker
multiplication, subresultant PRS, half-GCD, resultants, discriminants,
Hensel lifting, and symbolic calculus.

**Equivalents** PARI/GP `Pol`, `Polrev`, `poldegree`, `pollead`, `polcoef`,
[`content`](#val-content), [`deriv`](#val-deriv), `derivn`, `intformal`, `sumformal`, [`eval`](#val-eval), [`subst`](#val-subst),
`substpol`, `polresultant`, `polresultantext`, `bezoutres`, `poldisc`,
`poldiscfactors`, `poldiscreduced`, `polsylvestermatrix`, `polsym`,
`polrecip`, `poltomonic`, `polgraeffe`, `polhensellift`; FLINT `fmpz_poly.h`;
SageMath `ZZ[x]`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic, division, GCD, resultants, and discriminants](#arithmetic-division-gcd-resultants-and-discriminants) &middot;
[Calculus, evaluation, substitution, and transforms](#calculus-evaluation-substitution-and-transforms)

## Interface

<pre>
signature INT_POLY =
sig
  eqtype <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-x">x</a> : t
  val <a href="#val-const">const</a> : IntInf.int -&gt; t
  val <a href="#val-fromcoeffs">fromCoeffs</a> : IntInf.int vector -&gt; t
  val <a href="#val-fromdesccoeffs">fromDescCoeffs</a> : IntInf.int list -&gt; t
  val <a href="#val-tocoeffs">toCoeffs</a> : t -&gt; IntInf.int vector
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-lead">lead</a> : t -&gt; IntInf.int
  val <a href="#val-coeff">coeff</a> : t * int -&gt; IntInf.int
  val <a href="#val-content">content</a> : t -&gt; IntInf.int
  val <a href="#val-primitivepart">primitivePart</a> : t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : IntInf.int * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-pseudodivrem">pseudoDivRem</a> : t * t -&gt; t * t
  val <a href="#val-exactdiv">exactDiv</a> : t * t -&gt; t option
  val <a href="#val-gcd">gcd</a> : t * t -&gt; t
  val <a href="#val-resultant">resultant</a> : t * t -&gt; IntInf.int
  val <a href="#val-resultantext">resultantExt</a> : t * t -&gt; {<a href="#fld-resultantext.res">res</a> : IntInf.int, <a href="#fld-resultantext.u">u</a> : t, <a href="#fld-resultantext.v">v</a> : t}
  val <a href="#val-disc">disc</a> : t -&gt; IntInf.int
  val <a href="#val-discfactors">discFactors</a> : t * bool -&gt; IntInf.int * FactorInt.factorization
  val <a href="#val-discreduced">discReduced</a> : t -&gt; IntInf.int
  val <a href="#val-sylvestermatrix">sylvesterMatrix</a> : t * t -&gt; IntInf.int vector vector
  val <a href="#val-newtonsym">newtonSym</a> : t * int -&gt; IntInf.int vector
  val <a href="#val-deriv">deriv</a> : t -&gt; t
  val <a href="#val-derivn">derivN</a> : t * int -&gt; t
  val <a href="#val-eval">eval</a> : t * IntInf.int -&gt; IntInf.int
  val <a href="#val-subst">subst</a> : t * t -&gt; t
  val <a href="#val-substpol">substPol</a> : t * t * t -&gt; t
  val <a href="#val-recip">recip</a> : t -&gt; t
  val <a href="#val-tomonic">toMonic</a> : t -&gt; t
  val <a href="#val-graeffe">graeffe</a> : t -&gt; t
  val <a href="#val-hensellift">henselLift</a> : {<a href="#fld-hensellift.poly">poly</a> : t, <a href="#fld-hensellift.factors">factors</a> : t list, <a href="#fld-hensellift.prime">prime</a> : IntInf.int, <a href="#fld-hensellift.liftexp">liftExp</a> : int} -&gt; t list
  val <a href="#val-tostring">toString</a> : string * t -&gt; string
  val <a href="#val-ringctx">ringCtx</a> : t RingCtx.ring_ctx
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Dense univariate integer polynomial `sum_{k=0}^d c_k x^k` with nonzero leading term (zero poly has degree `~1`).

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Zero polynomial.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Constant polynomial `1`.

### <a name="val-x"></a>`x`

```sml
val x : t
```

Indeterminate polynomial [`x`](#val-x).

### <a name="val-const"></a>`const`

```sml
val const : IntInf.int -> t
```

`const c` constructs the constant polynomial `c`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : IntInf.int vector -> t
```

`fromCoeffs cs` constructs a canonical polynomial from ascending coefficients `[c_0, c_1, ..., c_d]`.

**Equivalents** PARI/GP `Polrev`.

### <a name="val-fromdesccoeffs"></a>`fromDescCoeffs`

```sml
val fromDescCoeffs : IntInf.int list -> t
```

`fromDescCoeffs cs` constructs a canonical polynomial from descending coefficients `[c_d, ..., c_0]`.

**Equivalents** PARI/GP `Pol`.

### <a name="val-tocoeffs"></a>`toCoeffs`

```sml
val toCoeffs : t -> IntInf.int vector
```

`toCoeffs p` returns the canonical ascending coefficient vector (length `0` for [`zero`](#val-zero)).

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero p` returns `true` iff `p = zero`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree p` returns the degree of `p`, or `~1` for [`zero`](#val-zero).

**Equivalents** PARI/GP `poldegree`.

### <a name="val-lead"></a>`lead`

```sml
val lead : t -> IntInf.int
```

`lead p` returns the leading coefficient of `p` (`0` for [`zero`](#val-zero)).

**Equivalents** PARI/GP `pollead`.

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : t * int -> IntInf.int
```

`coeff (p, k)` returns the coefficient of `x^k` (`0` if `k < 0` or `k > degree p`).

**Equivalents** PARI/GP `polcoef`, `polcoeff`.

### <a name="val-content"></a>`content`

```sml
val content : t -> IntInf.int
```

`content p` returns the non-negative GCD of all coefficients of `p`.

**Equivalents** PARI/GP [`content`](#val-content); FLINT `fmpz_poly_content`.

### <a name="val-primitivepart"></a>`primitivePart`

```sml
val primitivePart : t -> t
```

`primitivePart p` returns `p / content p` normalized with positive leading coefficient.

**Equivalents** FLINT `fmpz_poly_primitive_part`.

## Arithmetic, division, GCD, resultants, and discriminants

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` returns `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` returns `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg a` returns `-a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : IntInf.int * t -> t
```

`scale (c, a)` returns `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns `a * b` (Karatsuba / Kronecker substitution for large degree).

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (a, n)` returns `a^n` (`n >= 0`).

### <a name="val-pseudodivrem"></a>`pseudoDivRem`

```sml
val pseudoDivRem : t * t -> t * t
```

`pseudoDivRem (a, b)` returns `(q, r)` with `lead(b)^(deg a - deg b + 1) * a = q * b + r`.

### <a name="val-exactdiv"></a>`exactDiv`

```sml
val exactDiv : t * t -> t option
```

`exactDiv (a, b)` returns `SOME q` with `a = q * b` in `Z[x]`, or `NONE`.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : t * t -> t
```

`gcd (a, b)` computes the canonical primitive GCD in `Z[x]` via modular / subresultant algorithm.

**Equivalents** PARI/GP [`gcd`](#val-gcd); FLINT `fmpz_poly_gcd`.

### <a name="val-resultant"></a>`resultant`

```sml
val resultant : t * t -> IntInf.int
```

`resultant (a, b)` computes the exact Sylvester resultant `Res(a, b)`.

**Equivalents** PARI/GP `polresultant`; FLINT `fmpz_poly_resultant`.

### <a name="val-resultantext"></a>`resultantExt`

```sml
val resultantExt : t * t -> {res : IntInf.int, u : t, v : t}
```

`resultantExt (a, b)` returns `{res, u, v}` satisfying `u * a + v * b = res = Res(a, b)`.

**Equivalents** PARI/GP `polresultantext`, `bezoutres`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resultantext.res"></a>`res` | `IntInf.int` |  |
| <a name="fld-resultantext.u"></a>`u` | `t` |  |
| <a name="fld-resultantext.v"></a>`v` | `t` |  |

### <a name="val-disc"></a>`disc`

```sml
val disc : t -> IntInf.int
```

`disc p` computes the exact polynomial discriminant `Disc(p)`.

**Equivalents** PARI/GP `poldisc`; FLINT `fmpz_poly_discriminant`.

### <a name="val-discfactors"></a>`discFactors`

```sml
val discFactors : t * bool -> IntInf.int * FactorInt.factorization
```

`discFactors (p, partial)` returns `(disc p, factorization)` computed via discriminant factoring shortcuts.

**Equivalents** PARI/GP `poldiscfactors`.

### <a name="val-discreduced"></a>`discReduced`

```sml
val discReduced : t -> IntInf.int
```

`discReduced p` returns the reduced discriminant (smallest positive `d` in `p * Z[x] + p' * Z[x]`).

**Equivalents** PARI/GP `poldiscreduced`.

### <a name="val-sylvestermatrix"></a>`sylvesterMatrix`

```sml
val sylvesterMatrix : t * t -> IntInf.int vector vector
```

`sylvesterMatrix (a, b)` returns the `(deg a + deg b)`\-by-`(deg a + deg b)` Sylvester matrix rows.

**Equivalents** PARI/GP `polsylvestermatrix`.

### <a name="val-newtonsym"></a>`newtonSym`

```sml
val newtonSym : t * int -> IntInf.int vector
```

`newtonSym (p, k)` returns the Newton power sums `[s_0, s_1, ..., s_k]` of the roots of monic `p`.

**Equivalents** PARI/GP `polsym`.

## Calculus, evaluation, substitution, and transforms

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : t -> t
```

`deriv p` returns the formal derivative `p'`.

**Equivalents** PARI/GP [`deriv`](#val-deriv).

### <a name="val-derivn"></a>`derivN`

```sml
val derivN : t * int -> t
```

`derivN (p, k)` returns the `k`\-th formal derivative `p^(k)` (`k >= 0`).

**Equivalents** PARI/GP `derivn`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * IntInf.int -> IntInf.int
```

`eval (p, v)` evaluates `p(v)` at integer `v` via Horner's rule.

**Equivalents** PARI/GP [`eval`](#val-eval).

### <a name="val-subst"></a>`subst`

```sml
val subst : t * t -> t
```

`subst (p, q)` computes the polynomial composition `p(q(x))`.

**Equivalents** PARI/GP [`subst`](#val-subst).

### <a name="val-substpol"></a>`substPol`

```sml
val substPol : t * t * t -> t
```

`substPol (p, oldSub, newSub)` replaces occurrences of polynomial `oldSub` in `p` by `newSub`.

**Equivalents** PARI/GP `substpol`.

### <a name="val-recip"></a>`recip`

```sml
val recip : t -> t
```

`recip p` returns the reciprocal polynomial `x^(deg p) * p(1/x)`.

**Equivalents** PARI/GP `polrecip`.

### <a name="val-tomonic"></a>`toMonic`

```sml
val toMonic : t -> t
```

`toMonic p` returns monic `a^(d-1) * p(x / a)` (`a = lead p`, `d = deg p`), preserving the splitting field.

**Equivalents** PARI/GP `poltomonic`.

### <a name="val-graeffe"></a>`graeffe`

```sml
val graeffe : t -> t
```

`graeffe p` returns `g` such that `g(x^2) = p(x) * p(-x)` (roots squared).

**Equivalents** PARI/GP `polgraeffe`.

### <a name="val-hensellift"></a>`henselLift`

```sml
val henselLift : {poly : t, factors : t list, prime : IntInf.int, liftExp : int} -> t list
```

`henselLift {poly, factors, prime, liftExp}` lifts a pairwise-coprime factorization modulo `prime` to `prime^liftExp`.

**Equivalents** PARI/GP `polhensellift`; FLINT `fmpz_poly_hensel_lift`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hensellift.poly"></a>`poly` | `t` |  |
| <a name="fld-hensellift.factors"></a>`factors` | `t list` |  |
| <a name="fld-hensellift.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-hensellift.liftexp"></a>`liftExp` | `int` |  |

### <a name="val-tostring"></a>`toString`

```sml
val toString : string * t -> string
```

`toString (varName, p)` formats `p` in canonical descending ASCII notation.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : t RingCtx.ring_ctx
```

[`ringCtx`](#val-ringctx) exposes `Z[x]` as a first-class [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/math/poly/int\_poly\_sig.sml; do not edit.</sub>
