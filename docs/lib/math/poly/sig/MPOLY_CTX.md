# signature MPOLY_CTX

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **MPOLY_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/mpoly\_sig.sml](../../../../../lib/math/poly/mpoly_sig.sml) |

## Synopsis

```sml
signature MPOLY_CTX
structure MPoly :> MPOLY_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MPoly`](../str/MPoly.md) |  | [lib/math/poly/mpoly.sml](../../../../../lib/math/poly/mpoly.sml) |

Sparse multivariate polynomials over any [`RingCtx`](../../algebra/str/RingCtx.md), multivariate
substitution, differential operators (`diffop`), exact division, Zippel/EEZ
and subresultant multivariate GCD, multivariate resultants and
discriminants, and multivariate factorization over `Z`, `Q`, finite fields,
and arbitrary `FieldCtx` domains.

**Equivalents** Magma `PolynomialRing`, `GCD`, `ExactQuotient`, `Resultant`,
`Discriminant`, `Factorization`; PARI/GP `substvec`, `diffop`, [`variables`](#val-variables),
`factor`; FLINT `fmpz_mpoly.h`, `fmpq_mpoly.h`; SageMath `MPolynomialRing`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic, calculus, evaluation, and substitution](#arithmetic-calculus-evaluation-and-substitution) &middot;
[Exact division, multivariate GCD, resultants, and discriminants](#exact-division-multivariate-gcd-resultants-and-discriminants) &middot;
[Multivariate factorization](#multivariate-factorization) &middot;
[Runtime algebraic contexts](#runtime-algebraic-contexts)

## Interface

<pre>
signature MPOLY_CTX =
sig
  type 'a <a href="#type-mpoly">mpoly</a>
  type <a href="#type-mono">mono</a> = int vector
  type <a href="#type-ring_spec">ring_spec</a> = {<a href="#fld-ring_spec.vars">vars</a> : string vector}
  val <a href="#val-zero">zero</a> : ring_spec -&gt; 'a mpoly
  val <a href="#val-const">const</a> : 'a RingCtx.ring_ctx -&gt; ring_spec * 'a -&gt; 'a mpoly
  val <a href="#val-var">var</a> : 'a RingCtx.ring_ctx -&gt; ring_spec * int -&gt; 'a mpoly
  val <a href="#val-fromterms">fromTerms</a> : 'a RingCtx.ring_ctx -&gt; ring_spec * ('a * mono) list -&gt; 'a mpoly
  val <a href="#val-toterms">toTerms</a> : 'a mpoly -&gt; ('a * mono) list
  val <a href="#val-spec">spec</a> : 'a mpoly -&gt; ring_spec
  val <a href="#val-iszero">isZero</a> : 'a mpoly -&gt; bool
  val <a href="#val-totaldegree">totalDegree</a> : 'a mpoly -&gt; int
  val <a href="#val-degreein">degreeIn</a> : 'a mpoly * int -&gt; int
  val <a href="#val-variables">variables</a> : 'a mpoly -&gt; string list
  val <a href="#val-equal">equal</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; bool
  val <a href="#val-compare">compare</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; order
  val <a href="#val-tostring">toString</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly -&gt; string
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-neg">neg</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly -&gt; 'a mpoly
  val <a href="#val-scale">scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-pow">pow</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * int -&gt; 'a mpoly
  val <a href="#val-deriv">deriv</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * int -&gt; 'a mpoly
  val <a href="#val-eval">eval</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a vector -&gt; 'a
  val <a href="#val-substvec">substVec</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * int vector * 'a mpoly vector -&gt; 'a mpoly
  val <a href="#val-diffop">diffOp</a> : 'a RingCtx.ring_ctx -&gt; {<a href="#fld-diffop.expr">expr</a> : 'a mpoly, <a href="#fld-diffop.derivs">derivs</a> : 'a mpoly vector, <a href="#fld-diffop.order">order</a> : int} -&gt; 'a mpoly
  val <a href="#val-exactdivint">exactDivInt</a> : IntInf.int mpoly * IntInf.int mpoly -&gt; IntInf.int mpoly option
  val <a href="#val-exactdivfield">exactDivField</a> : 'a RingCtx.field_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly option
  val <a href="#val-exactdivdomain">exactDivDomain</a> : 'a RingCtx.integral_domain_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly option
  val <a href="#val-gcdint">gcdInt</a> : IntInf.int mpoly * IntInf.int mpoly -&gt; IntInf.int mpoly
  val <a href="#val-gcdrat">gcdRat</a> : Rational.t mpoly * Rational.t mpoly -&gt; Rational.t mpoly
  val <a href="#val-gcdfinitefield">gcdFiniteField</a> : 'a RingCtx.finite_field_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-gcdfield">gcdField</a> : 'a RingCtx.field_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-resultantint">resultantInt</a> : IntInf.int mpoly * IntInf.int mpoly * int -&gt; IntInf.int mpoly
  val <a href="#val-resultantfield">resultantField</a> : 'a RingCtx.field_ctx -&gt; 'a mpoly * 'a mpoly * int -&gt; 'a mpoly
  val <a href="#val-discriminantint">discriminantInt</a> : IntInf.int mpoly * int -&gt; IntInf.int mpoly
  val <a href="#val-discriminantfield">discriminantField</a> : 'a RingCtx.field_ctx -&gt; 'a mpoly * int -&gt; 'a mpoly
  val <a href="#val-factorintmpoly">factorIntMPoly</a> : IntInf.int mpoly -&gt; IntInf.int * (IntInf.int mpoly * int) list
  val <a href="#val-factorrat">factorRat</a> : Rational.t mpoly -&gt; Rational.t * (Rational.t mpoly * int) list
  val <a href="#val-factorfinitefield">factorFiniteField</a> : 'a RingCtx.finite_field_ctx -&gt; 'a mpoly -&gt; 'a * ('a mpoly * int) list
  val <a href="#val-factorfield">factorField</a> :
      'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a mpoly
      -&gt; 'a * ('a mpoly * int) list
  val <a href="#val-factoralgextq">factorAlgExtQ</a> :
      RatPoly.t
      -&gt; Rational.t PolyCtx.poly mpoly
      -&gt; Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly mpoly * int) list
  val <a href="#val-ringctx">ringCtx</a> : 'a RingCtx.ring_ctx * ring_spec -&gt; 'a mpoly RingCtx.ring_ctx
  val <a href="#val-integraldomainctx">integralDomainCtx</a> : 'a RingCtx.field_ctx * ring_spec -&gt; 'a mpoly RingCtx.integral_domain_ctx
end
</pre>

### <a name="type-mpoly"></a>`mpoly`

```sml
type 'a mpoly
```

Sparse canonical multivariate polynomial over coefficient type `'a`.

### <a name="type-mono"></a>`mono`

```sml
type mono = int vector
```

Monomial exponent tuple `[e_0, ..., e_{n-1}]`.

### <a name="type-ring_spec"></a>`ring_spec`

```sml
type ring_spec = {vars : string vector}
```

Variable ordering descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_spec.vars"></a>`vars` | `string vector` |  |

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : ring_spec -> 'a mpoly
```

`zero spec` returns the zero multivariate polynomial in `spec`.

### <a name="val-const"></a>`const`

```sml
val const : 'a RingCtx.ring_ctx -> ring_spec * 'a -> 'a mpoly
```

`const ctx (spec, c)` returns the constant polynomial `c`.

### <a name="val-var"></a>`var`

```sml
val var : 'a RingCtx.ring_ctx -> ring_spec * int -> 'a mpoly
```

`var ctx (spec, idx)` returns the `idx`\-th indeterminate `x_idx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of bounds.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'a RingCtx.ring_ctx -> ring_spec * ('a * mono) list -> 'a mpoly
```

`fromTerms ctx (spec, terms)` builds a canonical multivariate polynomial from `(coeff, mono)` terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid monomials.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'a mpoly -> ('a * mono) list
```

`toTerms p` extracts canonical sorted `(coeff, mono)` pairs.

### <a name="val-spec"></a>`spec`

```sml
val spec : 'a mpoly -> ring_spec
```

`spec p` returns the variable descriptor of `p`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a mpoly -> bool
```

`isZero p` returns `true` iff `p` has no nonzero terms.

### <a name="val-totaldegree"></a>`totalDegree`

```sml
val totalDegree : 'a mpoly -> int
```

`totalDegree p` returns the total degree of `p` (`~1` for zero).

### <a name="val-degreein"></a>`degreeIn`

```sml
val degreeIn : 'a mpoly * int -> int
```

`degreeIn (p, varIdx)` returns the degree of `p` in variable `varIdx` (`~1` for zero).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

### <a name="val-variables"></a>`variables`

```sml
val variables : 'a mpoly -> string list
```

`variables p` returns the list of variable names appearing with positive degree in `p`.

**Equivalents** PARI/GP [`variables`](#val-variables).

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> bool
```

`equal ctx (a, b)` tests equality of `a` and `b` over `ctx`.

### <a name="val-compare"></a>`compare`

```sml
val compare : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> order
```

`compare ctx (a, b)` orders `a` and `b` canonically by GrevLex terms and coefficients.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a RingCtx.ring_ctx -> 'a mpoly -> string
```

`toString ctx p` formats `p` in canonical ASCII polynomial notation.

## Arithmetic, calculus, evaluation, and substitution

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`add ctx (a, b)` returns `a + b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`sub ctx (a, b)` returns `a - b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.ring_ctx -> 'a mpoly -> 'a mpoly
```

`neg ctx a` returns `-a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a RingCtx.ring_ctx -> 'a * 'a mpoly -> 'a mpoly
```

`scale ctx (c, a)` returns `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`mul ctx (a, b)` returns `a * b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly
```

`pow ctx (a, e)` returns `a^e` for `e >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e < 0`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly
```

`deriv ctx (p, varIdx)` computes the partial derivative `dp / dx_{varIdx}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a RingCtx.ring_ctx -> 'a mpoly * 'a vector -> 'a
```

`eval ctx (p, vals)` evaluates `p` at point `vals`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `vals` length mismatches `p`.

### <a name="val-substvec"></a>`substVec`

```sml
val substVec : 'a RingCtx.ring_ctx -> 'a mpoly * int vector * 'a mpoly vector -> 'a mpoly
```

`substVec ctx (p, varIndices, replacements)` performs simultaneous parallel substitution of multiple variables.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `RingMismatch` on invalid inputs.

**Equivalents** PARI/GP `substvec`.

### <a name="val-diffop"></a>`diffOp`

```sml
val diffOp : 'a RingCtx.ring_ctx -> {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} -> 'a mpoly
```

`diffOp ctx {expr, derivs, order}` applies the derivation `D = sum derivs_i * d/dx_i` `order` times to `expr`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `RingMismatch` on invalid inputs.

**Equivalents** PARI/GP `diffop`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffop.expr"></a>`expr` | `'a mpoly` |  |
| <a name="fld-diffop.derivs"></a>`derivs` | `'a mpoly vector` |  |
| <a name="fld-diffop.order"></a>`order` | `int` |  |

## Exact division, multivariate GCD, resultants, and discriminants

### <a name="val-exactdivint"></a>`exactDivInt`

```sml
val exactDivInt : IntInf.int mpoly * IntInf.int mpoly -> IntInf.int mpoly option
```

`exactDivInt (a, b)` returns `SOME q` with `a = q * b` in `Z[x_1, ..., x_n]`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `IsDivisibleBy`, `ExactQuotient`.

### <a name="val-exactdivfield"></a>`exactDivField`

```sml
val exactDivField : 'a RingCtx.field_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly option
```

`exactDivField ctx (a, b)` returns `SOME q` with `a = q * b` in `K[x_1, ..., x_n]`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `IsDivisibleBy`, `ExactQuotient`.

### <a name="val-exactdivdomain"></a>`exactDivDomain`

```sml
val exactDivDomain : 'a RingCtx.integral_domain_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly option
```

`exactDivDomain ctx (a, b)` returns `SOME q` with `a = q * b` over integral domain `ctx`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-gcdint"></a>`gcdInt`

```sml
val gcdInt : IntInf.int mpoly * IntInf.int mpoly -> IntInf.int mpoly
```

`gcdInt (a, b)` computes the exact canonical GCD in `Z[x_1, ..., x_n]` via Zippel sparse modular GCD with PRS fallback.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `GCD`; FLINT `fmpz_mpoly_gcd`.

### <a name="val-gcdrat"></a>`gcdRat`

```sml
val gcdRat : Rational.t mpoly * Rational.t mpoly -> Rational.t mpoly
```

`gcdRat (a, b)` computes the canonical GrevLex-monic GCD in `Q[x_1, ..., x_n]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `GCD`; FLINT `fmpq_mpoly_gcd`.

### <a name="val-gcdfinitefield"></a>`gcdFiniteField`

```sml
val gcdFiniteField : 'a RingCtx.finite_field_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`gcdFiniteField ctx (a, b)` computes the GrevLex-monic GCD in `F_q[x_1, ..., x_n]` via EEZ-GCD and subresultant PRS.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `GCD`; FLINT `fq_nmod_mpoly_gcd`.

### <a name="val-gcdfield"></a>`gcdField`

```sml
val gcdField : 'a RingCtx.field_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`gcdField ctx (a, b)` computes the GrevLex-monic GCD in `K[x_1, ..., x_n]` over any exact field `ctx` via subresultant PRS.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `GCD`.

### <a name="val-resultantint"></a>`resultantInt`

```sml
val resultantInt : IntInf.int mpoly * IntInf.int mpoly * int -> IntInf.int mpoly
```

`resultantInt (a, b, varIdx)` computes the exact multivariate resultant `Res_{x_{varIdx}}(a, b)` in `Z[x_1, ..., x_n]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on mismatched specs or invalid `varIdx`.

**Equivalents** Magma `Resultant`; FLINT `fmpz_mpoly_resultant`.

### <a name="val-resultantfield"></a>`resultantField`

```sml
val resultantField : 'a RingCtx.field_ctx -> 'a mpoly * 'a mpoly * int -> 'a mpoly
```

`resultantField ctx (a, b, varIdx)` computes `Res_{x_{varIdx}}(a, b)` in `K[x_1, ..., x_n]` via Collins subresultant PRS.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on mismatched specs or invalid `varIdx`.

**Equivalents** Magma `Resultant`.

### <a name="val-discriminantint"></a>`discriminantInt`

```sml
val discriminantInt : IntInf.int mpoly * int -> IntInf.int mpoly
```

`discriminantInt (p, varIdx)` computes `Disc_{x_{varIdx}}(p)` in `Z[x_1, ..., x_n]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

**Equivalents** Magma `Discriminant`; FLINT `fmpz_mpoly_discriminant`.

### <a name="val-discriminantfield"></a>`discriminantField`

```sml
val discriminantField : 'a RingCtx.field_ctx -> 'a mpoly * int -> 'a mpoly
```

`discriminantField ctx (p, varIdx)` computes `Disc_{x_{varIdx}}(p)` in `K[x_1, ..., x_n]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

**Equivalents** Magma `Discriminant`.

## Multivariate factorization

### <a name="val-factorintmpoly"></a>`factorIntMPoly`

```sml
val factorIntMPoly : IntInf.int mpoly -> IntInf.int * (IntInf.int mpoly * int) list
```

`factorIntMPoly p` completely factors a multivariate integer polynomial over `Z[x_1, ..., x_n]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `factor` on multivariate polynomials; FLINT `fmpz_mpoly_factor`.

### <a name="val-factorrat"></a>`factorRat`

```sml
val factorRat : Rational.t mpoly -> Rational.t * (Rational.t mpoly * int) list
```

`factorRat p` completely factors `p` over `Q[x_1, ..., x_n]` into `(leadCoeff, [(irredMonic, mult)])`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization`; FLINT `fmpq_mpoly_factor`.

### <a name="val-factorfinitefield"></a>`factorFiniteField`

```sml
val factorFiniteField : 'a RingCtx.finite_field_ctx -> 'a mpoly -> 'a * ('a mpoly * int) list
```

`factorFiniteField ctx p` completely factors `p` over `F_q[x_1, ..., x_n]` via multivariate Hensel lifting and recombination.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization`; FLINT `fq_nmod_mpoly_factor`.

### <a name="val-factorfield"></a>`factorField`

```sml
val factorField :
    'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a mpoly
    -> 'a * ('a mpoly * int) list
```

`factorField ctx factorUni p` factors `p` over `K[x_1, ..., x_n]` given univariate factorizer `factorUni` for `K[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization`.

### <a name="val-factoralgextq"></a>`factorAlgExtQ`

```sml
val factorAlgExtQ :
    RatPoly.t
    -> Rational.t PolyCtx.poly mpoly
    -> Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly mpoly * int) list
```

`factorAlgExtQ minPoly p` factors `p` over `Q(alpha)[x_1, ..., x_n]` where `alpha` has irreducible minimal polynomial `minPoly` over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `NotIrreducible` on invalid inputs.

**Equivalents** Magma `Factorization` over number fields.

## Runtime algebraic contexts

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : 'a RingCtx.ring_ctx * ring_spec -> 'a mpoly RingCtx.ring_ctx
```

`ringCtx (ctx, spec)` exposes `R[x_1, ..., x_n]` as a first-class [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

### <a name="val-integraldomainctx"></a>`integralDomainCtx`

```sml
val integralDomainCtx : 'a RingCtx.field_ctx * ring_spec -> 'a mpoly RingCtx.integral_domain_ctx
```

`integralDomainCtx (ctx, spec)` exposes `K[x_1, ..., x_n]` over field `ctx` as a [`RingCtx.integral_domain_ctx`](../../algebra/sig/RING_CTX.md#type-integral_domain_ctx).

---

<sub>Generated by runedoc from lib/math/poly/mpoly\_sig.sml; do not edit.</sub>
