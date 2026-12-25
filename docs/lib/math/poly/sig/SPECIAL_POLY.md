# signature SPECIAL_POLY

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPECIAL_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/special\_poly\_sig.sml](../../../../../lib/math/poly/special_poly_sig.sml) |

## Synopsis

```sml
signature SPECIAL_POLY
structure SpecialPoly :> SPECIAL_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpecialPoly`](../str/SpecialPoly.md) |  | [lib/math/poly/special\_poly.sml](../../../../../lib/math/poly/special_poly.sml) |

Named families of exact number-theoretic, orthogonal, and modular
polynomials.

Covers cyclotomic, subcyclotomic, Chebyshev, Legendre, Hermite, Laguerre,
Bernoulli, Euler, Eulerian, Zagier, Hilbert class polynomials, and
classical / Weber / Atkin modular polynomials (`seadata` \+ on-the-fly
`q`\-expansion / CRT).

**Equivalents** PARI/GP `polcyclo`, `polcyclofactors`, `poliscyclo`,
`poliscycloprod`, `polsubcyclo`, `polsubcyclofast`, `polchebyshev`,
`poltchebi`, `pollegendre`, `polhermite`, `pollaguerre`, `bernpol`,
`eulerpol`, `eulerianpol`, `polzagier`, `polclass`, `polisclass`,
`polmodular`.

## Contents

[Cyclotomic and subcyclotomic polynomials](#cyclotomic-and-subcyclotomic-polynomials) &middot;
[Classical orthogonal, Bernoulli, Euler, and Zagier polynomials](#classical-orthogonal-bernoulli-euler-and-zagier-polynomials) &middot;
[Hilbert class polynomials and modular polynomials](#hilbert-class-polynomials-and-modular-polynomials)

## Interface

<pre>
signature SPECIAL_POLY =
sig
  datatype <a href="#type-modular_inv">modular_inv</a> =
      <a href="#con-invj">InvJ</a>
    | <a href="#con-invweberf">InvWeberF</a>
    | <a href="#con-invdoubleeta">InvDoubleEta</a>
    | <a href="#con-invcode">InvCode</a> of int
  val <a href="#val-cyclo">cyclo</a> : int -&gt; IntPoly.t
  val <a href="#val-cyclofactors">cycloFactors</a> : IntPoly.t -&gt; IntPoly.t list
  val <a href="#val-iscyclo">isCyclo</a> : IntPoly.t -&gt; int option
  val <a href="#val-iscycloprod">isCycloProd</a> : IntPoly.t -&gt; bool
  val <a href="#val-subcyclo">subcyclo</a> : IntInf.int * int -&gt; IntPoly.t list
  val <a href="#val-subcyclofast">subcycloFast</a> : IntInf.int * int -&gt; IntPoly.t
  val <a href="#val-chebyshev">chebyshev</a> : int * int -&gt; IntPoly.t
  val <a href="#val-legendre">legendre</a> : int -&gt; RatPoly.t
  val <a href="#val-hermite">hermite</a> : int -&gt; IntPoly.t
  val <a href="#val-laguerre">laguerre</a> : int * Rational.t option -&gt; RatPoly.t
  val <a href="#val-bernpol">bernPol</a> : int -&gt; RatPoly.t
  val <a href="#val-eulerpol">eulerPol</a> : int -&gt; RatPoly.t
  val <a href="#val-eulerianpol">eulerianPol</a> : int -&gt; IntPoly.t
  val <a href="#val-zagier">zagier</a> : int * int -&gt; RatPoly.t
  val <a href="#val-hilbertclasspoly">hilbertClassPoly</a> : {<a href="#fld-hilbertclasspoly.disc">disc</a> : IntInf.int, <a href="#fld-hilbertclasspoly.inv">inv</a> : modular_inv} -&gt; IntPoly.t
  val <a href="#val-isclasspoly">isClassPoly</a> : IntPoly.t * IntInf.int option -&gt; (IntInf.int * modular_inv) option
  val <a href="#val-modularpoly">modularPoly</a> : {
    <a href="#fld-modularpoly.level">level</a> : int,
    <a href="#fld-modularpoly.inv">inv</a> : modular_inv,
    <a href="#fld-modularpoly.seadatahook">seadataHook</a> : (int -&gt; IntInf.int vector vector option) option
  } -&gt; IntPoly.t vector
end
</pre>

### <a name="type-modular_inv"></a>`modular_inv`

```sml
datatype modular_inv =
    InvJ
  | InvWeberF
  | InvDoubleEta
  | InvCode of int
```

Modular invariant family for [`hilbertClassPoly`](#val-hilbertclasspoly), [`isClassPoly`](#val-isclasspoly), and [`modularPoly`](#val-modularpoly).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invj"></a>`InvJ` |  | Classical j-invariant (`0`). |
| <a name="con-invweberf"></a>`InvWeberF` |  | Weber `f` function (`1`). |
| <a name="con-invdoubleeta"></a>`InvDoubleEta` |  | Double eta quotient / Atkin canonical invariant. |
| <a name="con-invcode"></a>`InvCode` | `int` | Explicit PARI invariant code `inv`. |

## Cyclotomic and subcyclotomic polynomials

### <a name="val-cyclo"></a>`cyclo`

```sml
val cyclo : int -> IntPoly.t
```

`cyclo n` computes the `n`\-th cyclotomic polynomial `Phi_n(x) in Z[x]` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** PARI/GP `polcyclo`; FLINT `fmpz_poly_cyclotomic`; Mathematica `Cyclotomic`.

### <a name="val-cyclofactors"></a>`cycloFactors`

```sml
val cycloFactors : IntPoly.t -> IntPoly.t list
```

`cycloFactors p` returns all irreducible cyclotomic factors `Phi_d` dividing `p in Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polcyclofactors`.

### <a name="val-iscyclo"></a>`isCyclo`

```sml
val isCyclo : IntPoly.t -> int option
```

`isCyclo p` returns `SOME n` if `p = Phi_n(x)`, or `NONE`.

**Equivalents** PARI/GP `poliscyclo`.

### <a name="val-iscycloprod"></a>`isCycloProd`

```sml
val isCycloProd : IntPoly.t -> bool
```

`isCycloProd p` returns `true` iff `p` is a monic product of cyclotomic polynomials of degree \>= 1.

**Equivalents** PARI/GP `poliscycloprod`.

### <a name="val-subcyclo"></a>`subcyclo`

```sml
val subcyclo : IntInf.int * int -> IntPoly.t list
```

`subcyclo (n, d)` returns defining polynomials of all subfields of `Q(zeta_n)` of degree `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1` or `d < 1`.

**Equivalents** PARI/GP `polsubcyclo`.

### <a name="val-subcyclofast"></a>`subcycloFast`

```sml
val subcycloFast : IntInf.int * int -> IntPoly.t
```

`subcycloFast (p, d)` rapidly computes the unique degree-`d` subfield polynomial of `Q(zeta_p)` for prime `p` (`d | p - 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1` or `d` does not divide `p - 1`.

**Equivalents** PARI/GP `polsubcyclofast`.

## Classical orthogonal, Bernoulli, Euler, and Zagier polynomials

### <a name="val-chebyshev"></a>`chebyshev`

```sml
val chebyshev : int * int -> IntPoly.t
```

`chebyshev (n, kind)` computes Chebyshev `T_n(x)` (`kind = 1`) or `U_n(x)` (`kind = 2`) in `Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `kind` is not `1` or `2`.

**Equivalents** PARI/GP `polchebyshev`, `poltchebi`; FLINT `fmpz_poly_chebyshev_t`.

### <a name="val-legendre"></a>`legendre`

```sml
val legendre : int -> RatPoly.t
```

`legendre n` computes the `n`\-th Legendre polynomial `P_n(x) in Q[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `pollegendre`; FLINT `fmpq_poly_legendre_p`.

### <a name="val-hermite"></a>`hermite`

```sml
val hermite : int -> IntPoly.t
```

`hermite n` computes the physicist's Hermite polynomial `H_n(x) in Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `polhermite`.

### <a name="val-laguerre"></a>`laguerre`

```sml
val laguerre : int * Rational.t option -> RatPoly.t
```

`laguerre (n, alphaOpt)` computes the generalized Laguerre polynomial `L_n^(alpha)(x)` (`alpha = 0` when `NONE`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `pollaguerre`.

### <a name="val-bernpol"></a>`bernPol`

```sml
val bernPol : int -> RatPoly.t
```

`bernPol n` computes the `n`\-th Bernoulli polynomial `B_n(x) in Q[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `bernpol`.

### <a name="val-eulerpol"></a>`eulerPol`

```sml
val eulerPol : int -> RatPoly.t
```

`eulerPol n` computes the `n`\-th Euler polynomial `E_n(x) in Q[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `eulerpol`.

### <a name="val-eulerianpol"></a>`eulerianPol`

```sml
val eulerianPol : int -> IntPoly.t
```

`eulerianPol n` computes the `n`\-th Eulerian polynomial `A_n(x) in Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `eulerianpol`.

### <a name="val-zagier"></a>`zagier`

```sml
val zagier : int * int -> RatPoly.t
```

`zagier (n, m)` computes Zagier's polynomial `P_n^(m)(x) in Q[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `polzagier`.

## Hilbert class polynomials and modular polynomials

### <a name="val-hilbertclasspoly"></a>`hilbertClassPoly`

```sml
val hilbertClassPoly : {disc : IntInf.int, inv : modular_inv} -> IntPoly.t
```

`hilbertClassPoly {disc, inv}` computes the Hilbert or class-invariant polynomial `H_D(x) in Z[x]` for `disc < 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `disc >= 0`, `disc mod 4` not in `{0, 1}`, or `inv` is incompatible with `disc`.

**Equivalents** PARI/GP `polclass`; FLINT `acb_modular_hilbert_class_poly`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertclasspoly.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-hilbertclasspoly.inv"></a>`inv` | `modular_inv` |  |

### <a name="val-isclasspoly"></a>`isClassPoly`

```sml
val isClassPoly : IntPoly.t * IntInf.int option -> (IntInf.int * modular_inv) option
```

`isClassPoly (p, discOpt)` tests whether `p` is a class polynomial and returns `SOME (D, inv)` when identified.

**Equivalents** PARI/GP `polisclass`.

### <a name="val-modularpoly"></a>`modularPoly`

```sml
val modularPoly : {
  level : int,
  inv : modular_inv,
  seadataHook : (int -> IntInf.int vector vector option) option
} -> IntPoly.t vector
```

`modularPoly {level, inv, seadataHook}` computes the symmetric bivariate modular polynomial `Phi_level(X, Y)`.

Consults `seadataHook` when provided or computes on the fly via exact `q`\-expansion.
Returns ascending coefficients in `X` as polynomials in `Y`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `NotPrime` if `level` is not a compatible prime.

**Equivalents** PARI/GP `polmodular`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modularpoly.level"></a>`level` | `int` |  |
| <a name="fld-modularpoly.inv"></a>`inv` | `modular_inv` |  |
| <a name="fld-modularpoly.seadatahook"></a>`seadataHook` | `(int -> IntInf.int vector vector option) option` |  |

---

<sub>Generated by runedoc from lib/math/poly/special\_poly\_sig.sml; do not edit.</sub>
