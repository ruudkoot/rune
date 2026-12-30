# signature POLY_FACTOR

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **POLY_FACTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/poly\_factor\_sig.sml](../../../../../lib/math/poly/poly_factor_sig.sml) |

## Synopsis

```sml
signature POLY_FACTOR
structure PolyFactor :> POLY_FACTOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolyFactor`](../str/PolyFactor.md) |  | [lib/math/poly/poly\_factor.sml](../../../../../lib/math/poly/poly_factor.sml) |

Exact univariate factorization over `Z[x]`, `Q[x]`, rational function fields
`K(t)[x]`, local rings `(Z/p^k Z)[x]`, algebraic extensions `Q(alpha)[x]`,
and [`AlgClosure`](../../algebra/str/AlgClosure.md), plus root bounds, Sturm counting, VCA real root isolation,
and certified complex roots.

Uses Hensel lifting and van Hoeij LLL recombination over `Z[x]`/`Q[x]`,
Gauss content and bivariate factorization over `K(t)[x]`, Weierstrass
preparation and Hensel lifting over `(Z/p^k Z)[x]`, Trager norm
factorization over `Q(alpha)[x]`, Vincent-Collins-Akritas (VCA) for real
root isolation, and Aberth-Ehrlich / Krawczyk certification for complex
roots.

**Equivalents** Magma `Factorization`, `Roots`; PARI/GP `factor`,
`polisirreducible`, `polrootsbound`, `polsturm`, `polrootsreal`, `polroots`;
FLINT `fmpz_poly_factor`, `arb_fmpz_poly`; SageMath `Polynomial.factor`,
`Polynomial.roots`.

## Contents

[Factorization over \`Z\[x\]\` and \`Q\[x\]\`](#factorization-over-zx-and-qx) &middot;
[Factorization over \`K(t)\[x\]\`, \`(Z/p^k Z)\[x\]\`, \`Q(alpha)\[x\]\`, and \`AlgClosure\`](#factorization-over-ktx-zpk-zx-qalphax-and-algclosure) &middot;
[Root bounds, Sturm sequences, real and complex roots](#root-bounds-sturm-sequences-real-and-complex-roots)

## Interface

<pre>
signature POLY_FACTOR =
sig
  type <a href="#type-prime_power_factorization">prime_power_factorization</a> = {
    <a href="#fld-prime_power_factorization.pval">pVal</a> : int,
    <a href="#fld-prime_power_factorization.unitpoly">unitPoly</a> : IntPoly.t,
    <a href="#fld-prime_power_factorization.factors">factors</a> : (IntPoly.t * int) list
  }
  val <a href="#val-factorintpoly">factorIntPoly</a> : IntPoly.t -&gt; IntInf.int * (IntPoly.t * int) list
  val <a href="#val-factorratpoly">factorRatPoly</a> : RatPoly.t -&gt; Rational.t * (RatPoly.t * int) list
  val <a href="#val-isirreducibleint">isIrreducibleInt</a> : IntPoly.t -&gt; bool
  val <a href="#val-isirreduciblerat">isIrreducibleRat</a> : RatPoly.t -&gt; bool
  val <a href="#val-factorratfuncq">factorRatFuncQ</a> :
      Rational.t RatFunc.rfrac PolyCtx.poly
      -&gt; Rational.t RatFunc.rfrac * (Rational.t RatFunc.rfrac PolyCtx.poly * int) list
  val <a href="#val-factorratfuncfinitefield">factorRatFuncFiniteField</a> :
      'a RingCtx.finite_field_ctx
      -&gt; 'a RatFunc.rfrac PolyCtx.poly
      -&gt; 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list
  val <a href="#val-factorratfuncfield">factorRatFuncField</a> :
      'a RingCtx.field_ctx
      -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list)
      -&gt; 'a RatFunc.rfrac PolyCtx.poly
      -&gt; 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list
  val <a href="#val-factormodprimepower">factorModPrimePower</a> :
      {<a href="#fld-factormodprimepower.prime">prime</a> : IntInf.int, <a href="#fld-factormodprimepower.exp">exp</a> : int, <a href="#fld-factormodprimepower.poly">poly</a> : IntPoly.t} -&gt; prime_power_factorization
  val <a href="#val-factoralgextq">factorAlgExtQ</a> :
      RatPoly.t * Rational.t PolyCtx.poly PolyCtx.poly
      -&gt; Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly PolyCtx.poly * int) list
  val <a href="#val-factoralgclosure">factorAlgClosure</a> :
      'k AlgClosure.closure * 'k AlgClosure.elt PolyCtx.poly
      -&gt; 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt PolyCtx.poly * int) list)
  val <a href="#val-splitalgclosure">splitAlgClosure</a> :
      'k AlgClosure.closure * 'k PolyCtx.poly
      -&gt; 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt * int) list)
  val <a href="#val-rootsbound">rootsBound</a> : int -&gt; RatPoly.t -&gt; RealBall.t
  val <a href="#val-sturmcount">sturmCount</a> : RatPoly.t * (Rational.t * Rational.t) option -&gt; int
  val <a href="#val-rootsreal">rootsReal</a> : int -&gt; RatPoly.t * (Rational.t * Rational.t) option -&gt; (RealBall.t * int) list
  val <a href="#val-rootscomplex">rootsComplex</a> : int -&gt; RatPoly.t -&gt; (ComplexBall.t * int) list
  val <a href="#val-rootscomplexball">rootsComplexBall</a> : int -&gt; ComplexBall.t vector -&gt; ComplexBall.t list
end
</pre>

### <a name="type-prime_power_factorization"></a>`prime_power_factorization`

```sml
type prime_power_factorization = {
  pVal : int,
  unitPoly : IntPoly.t,
  factors : (IntPoly.t * int) list
}
```

Result of Hensel factorization over local ring `(Z/p^k Z)[x]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prime_power_factorization.pval"></a>`pVal` | `int` |  |
| <a name="fld-prime_power_factorization.unitpoly"></a>`unitPoly` | `IntPoly.t` |  |
| <a name="fld-prime_power_factorization.factors"></a>`factors` | `(IntPoly.t * int) list` |  |

## Factorization over \`Z\[x\]\` and \`Q\[x\]\`

### <a name="val-factorintpoly"></a>`factorIntPoly`

```sml
val factorIntPoly : IntPoly.t -> IntInf.int * (IntPoly.t * int) list
```

`factorIntPoly p` factors `p in Z[x]` into `(content, [(irredPrimitive, mult)])` via Hensel + van Hoeij LLL.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `factor(P)`; FLINT `fmpz_poly_factor`; SymPy `factor_list`.

### <a name="val-factorratpoly"></a>`factorRatPoly`

```sml
val factorRatPoly : RatPoly.t -> Rational.t * (RatPoly.t * int) list
```

`factorRatPoly p` factors `p in Q[x]` into `(leadCoeff, [(irredMonic, mult)])`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `factor(P)`; FLINT `fmpq_poly_factor`.

### <a name="val-isirreducibleint"></a>`isIrreducibleInt`

```sml
val isIrreducibleInt : IntPoly.t -> bool
```

`isIrreducibleInt p` tests irreducibility of primitive `p in Z[x]`.

**Equivalents** PARI/GP `polisirreducible`.

### <a name="val-isirreduciblerat"></a>`isIrreducibleRat`

```sml
val isIrreducibleRat : RatPoly.t -> bool
```

`isIrreducibleRat p` tests irreducibility of `p in Q[x]`.

## Factorization over \`K(t)\[x\]\`, \`(Z/p^k Z)\[x\]\`, \`Q(alpha)\[x\]\`, and \`AlgClosure\`

### <a name="val-factorratfuncq"></a>`factorRatFuncQ`

```sml
val factorRatFuncQ :
    Rational.t RatFunc.rfrac PolyCtx.poly
    -> Rational.t RatFunc.rfrac * (Rational.t RatFunc.rfrac PolyCtx.poly * int) list
```

`factorRatFuncQ p` factors `p in Q(t)[x]` into `(leadCoeff, [(irredMonic, mult)])` via Gauss content and bivariate factoring.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization` over `FldFunRat`.

### <a name="val-factorratfuncfinitefield"></a>`factorRatFuncFiniteField`

```sml
val factorRatFuncFiniteField :
    'a RingCtx.finite_field_ctx
    -> 'a RatFunc.rfrac PolyCtx.poly
    -> 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list
```

`factorRatFuncFiniteField ffctx p` factors `p in F_q(t)[x]` via Gauss content and bivariate finite-field factoring.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization` over `FldFunRat`.

### <a name="val-factorratfuncfield"></a>`factorRatFuncField`

```sml
val factorRatFuncField :
    'a RingCtx.field_ctx
    -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
    -> 'a RatFunc.rfrac PolyCtx.poly
    -> 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list
```

`factorRatFuncField fctx factorUni p` factors `p in K(t)[x]` using base-field univariate factorizer `factorUni`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization` over `FldFunRat`.

### <a name="val-factormodprimepower"></a>`factorModPrimePower`

```sml
val factorModPrimePower :
    {prime : IntInf.int, exp : int, poly : IntPoly.t} -> prime_power_factorization
```

`factorModPrimePower {prime, exp, poly}` factors `poly` over local ring `(Z/prime^exp Z)[x]` via Weierstrass preparation and Hensel lifting.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prime` is not prime, `exp < 1`, or `poly` vanishes mod `prime^exp`.

**Equivalents** Magma `Factorization` over `RngIntRes`; PARI/GP `polhensellift`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factormodprimepower.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-factormodprimepower.exp"></a>`exp` | `int` |  |
| <a name="fld-factormodprimepower.poly"></a>`poly` | `IntPoly.t` |  |

### <a name="val-factoralgextq"></a>`factorAlgExtQ`

```sml
val factorAlgExtQ :
    RatPoly.t * Rational.t PolyCtx.poly PolyCtx.poly
    -> Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly PolyCtx.poly * int) list
```

`factorAlgExtQ (minPoly, p)` factors `p in Q(alpha)[x]` where `minPoly` is irreducible over `Q` via Trager's norm algorithm.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotIrreducible` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma `Factorization` over `FldNum`.

### <a name="val-factoralgclosure"></a>`factorAlgClosure`

```sml
val factorAlgClosure :
    'k AlgClosure.closure * 'k AlgClosure.elt PolyCtx.poly
    -> 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt PolyCtx.poly * int) list)
```

`factorAlgClosure (ac, p)` splits `p` over algebraic closure `ac` into `(ac', (leadCoeff, [(x - r_i, mult)]))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Factorization` over `FldAC`.

### <a name="val-splitalgclosure"></a>`splitAlgClosure`

```sml
val splitAlgClosure :
    'k AlgClosure.closure * 'k PolyCtx.poly
    -> 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt * int) list)
```

`splitAlgClosure (ac, p)` lifts base-field polynomial `p in K[x]` into `ac` and returns `(ac', (leadCoeff, [(root, mult)]))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** Magma `Roots` over `FldAC`.

## Root bounds, Sturm sequences, real and complex roots

### <a name="val-rootsbound"></a>`rootsBound`

```sml
val rootsBound : int -> RatPoly.t -> RealBall.t
```

`rootsBound prec p` computes a sharp certified upper bound (Fujiwara/Cauchy/Graeffe) on `max |z|` over roots of `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polrootsbound`.

### <a name="val-sturmcount"></a>`sturmCount`

```sml
val sturmCount : RatPoly.t * (Rational.t * Rational.t) option -> int
```

`sturmCount (p, rangeOpt)` returns the exact number of distinct real roots of `p` in `(a, b]` (or `(-oo, +oo)` when `NONE`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polsturm`; SymPy `count_roots`.

### <a name="val-rootsreal"></a>`rootsReal`

```sml
val rootsReal : int -> RatPoly.t * (Rational.t * Rational.t) option -> (RealBall.t * int) list
```

`rootsReal prec (p, rangeOpt)` computes certified ascending [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) enclosures of all real roots of `p` in `[a, b]` (with multiplicities).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polrootsreal`; FLINT `arb_fmpz_poly_complex_roots`.

### <a name="val-rootscomplex"></a>`rootsComplex`

```sml
val rootsComplex : int -> RatPoly.t -> (ComplexBall.t * int) list
```

`rootsComplex prec p` computes certified [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t) enclosures of all complex roots of `p` with multiplicities.

Uses square-free decomposition, Aberth-Ehrlich iteration, and Krawczyk / Smith disk certification.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polroots`; FLINT `arb_fmpz_poly_complex_roots`.

### <a name="val-rootscomplexball"></a>`rootsComplexBall`

```sml
val rootsComplexBall : int -> ComplexBall.t vector -> ComplexBall.t list
```

`rootsComplexBall prec coeffs` computes certified roots of an arbitrary-precision complex ball polynomial `sum c_k z^k`.

**Equivalents** PARI/GP `polroots` on `t_REAL`/`t_COMPLEX` polynomials.

---

<sub>Generated by runedoc from lib/math/poly/poly\_factor\_sig.sml; do not edit.</sub>
