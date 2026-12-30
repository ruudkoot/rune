# signature LFUN_EXT

[Motivic L-Functions and Hypergeometric Motives](../README.md) &rsaquo; Mathematics &rsaquo; **LFUN_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/math/lfun/lfun\_ext\_sig.sml](../../../../../lib/math/lfun/lfun_ext_sig.sml) |

## Synopsis

```sml
signature LFUN_EXT
structure LFunExt :> LFUN_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LFunExt`](../str/LFunExt.md) |  | [lib/math/lfun/lfun\_ext.sml](../../../../../lib/math/lfun/lfun_ext.sml) |

Extended motivic L-functions (`H139`) built over [`LSeries`](../../realinf/str/LSeries.md) and [`LFun`](../str/LFun.md):
bridges from Dokchitser [`ArtinRep`](../../nf/str/ArtinRep.md), function-field elliptic curves [`EllFun`](../../curve/str/EllFun.md),
Hilbert newforms [`HilbertMF`](../../modform/str/HilbertMF.md), Bianchi newforms [`BianchiMF`](../../modform/str/BianchiMF.md), algebraic
modular eigenforms [`AlgMF`](../../modform/str/AlgMF.md), and modular abelian varieties [`ModAbVar`](../../modform/str/ModAbVar.md), plus
general motivic tensor products, symmetric and exterior powers, quadratic
and Dirichlet twists, products/quotients, certified Taylor expansions,
functional-equation verification, and critical-line zero finding.

**Equivalents** Magma V2.30 H139 [`LSeries`](../../realinf/str/LSeries.md), `TensorProduct`, `SymmetricPower`,
`HodgeStructure`, `Twist`, `CheckFunctionalEquation`, `LTaylor`,
`AnalyticRank`, `LeadingCoefficient`, `LSetPrecision`, `Zeros`.

## Contents

[Types](#types) &middot;
[Motivic constructors](#motivic-constructors) &middot;
[Motivic operations](#motivic-operations) &middot;
[Taylor expansions, functional equation verification, and zeros](#taylor-expansions-functional-equation-verification-and-zeros)

## Interface

<pre>
signature LFUN_EXT =
sig
  type <a href="#type-ell_fun_lfun">ell_fun_lfun</a> = {
    <a href="#fld-ell_fun_lfun.lpoly">lPoly</a> : RatPoly.t,
    <a href="#fld-ell_fun_lfun.degree">degree</a> : int,
    <a href="#fld-ell_fun_lfun.rootnumber">rootNumber</a> : int,
    <a href="#fld-ell_fun_lfun.analyticrank">analyticRank</a> : int,
    <a href="#fld-ell_fun_lfun.functionaleqok">functionalEqOk</a> : bool,
    <a href="#fld-ell_fun_lfun.riemannhypothesisok">riemannHypothesisOk</a> : bool,
    <a href="#fld-ell_fun_lfun.rankbound">rankBound</a> : int
  }
  type <a href="#type-feq_check">feq_check</a> = {
    <a href="#fld-feq_check.residualbits">residualBits</a> : int,
    <a href="#fld-feq_check.ok">ok</a> : bool
  }
  val <a href="#val-fromartinrep">fromArtinRep</a> : ArtinRep.t -&gt; LFun.t
  val <a href="#val-fromellfun">fromEllFun</a> : FiniteField.elt EllFun.curve -&gt; ell_fun_lfun
  val <a href="#val-fromhilbertnewform">fromHilbertNewform</a> : HilbertMF.t * HilbertMF.newform -&gt; LFun.t
  val <a href="#val-frombianchinewform">fromBianchiNewform</a> : BianchiMF.t * BianchiMF.newform -&gt; LFun.t
  val <a href="#val-fromalgnewform">fromAlgNewform</a> : AlgMF.t * AlgMF.eigenform * IntInf.int -&gt; LFun.t
  val <a href="#val-frommodabvar">fromModAbVar</a> : ModAbVar.t -&gt; LFun.t
  val <a href="#val-tensorproduct">tensorProduct</a> : LFun.t * LFun.t -&gt; LFun.t
  val <a href="#val-symmetricpower">symmetricPower</a> : LFun.t * int -&gt; LFun.t
  val <a href="#val-exteriorpower">exteriorPower</a> : LFun.t * int -&gt; LFun.t
  val <a href="#val-twistbyquadratic">twistByQuadratic</a> : LFun.t * IntInf.int -&gt; LFun.t
  val <a href="#val-twistbydirichlet">twistByDirichlet</a> : LFun.t * ZnStar.group * ZnStar.dchar -&gt; LFun.t
  val <a href="#val-product">product</a> : LFun.t * LFun.t -&gt; LFun.t
  val <a href="#val-quotient">quotient</a> : LFun.t * LFun.t -&gt; LFun.t
  val <a href="#val-taylorexpansion">taylorExpansion</a> : LFun.t * ComplexBall.t * int * int -&gt; ComplexBall.t list
  val <a href="#val-analyticorderofvanishing">analyticOrderOfVanishing</a> : LFun.t * int -&gt; int
  val <a href="#val-leadingcoefficient">leadingCoefficient</a> : LFun.t * int -&gt; ComplexBall.t
  val <a href="#val-verifyfunctionalequation">verifyFunctionalEquation</a> : LFun.t * int -&gt; feq_check
  val <a href="#val-zerosupto">zerosUpTo</a> : LFun.t * Rational.t * int -&gt; RealBall.t list
end
</pre>

## Types

### <a name="type-ell_fun_lfun"></a>`ell_fun_lfun`

```sml
type ell_fun_lfun = {
  lPoly : RatPoly.t,
  degree : int,
  rootNumber : int,
  analyticRank : int,
  functionalEqOk : bool,
  riemannHypothesisOk : bool,
  rankBound : int
}
```

Exact rational L-function data for an elliptic curve over `F_q(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ell_fun_lfun.lpoly"></a>`lPoly` | `RatPoly.t` | Exact L-polynomial `L(E / F_q(t), T) in Q[T]`. |
| <a name="fld-ell_fun_lfun.degree"></a>`degree` | `int` | Degree `deg L(E, T) = deg(conductor) - 4`. |
| <a name="fld-ell_fun_lfun.rootnumber"></a>`rootNumber` | `int` | Global sign `eps in {~1, 1}` in `L(1/(q^2 T)) = eps * (q T)^(-deg) * L(T)`. |
| <a name="fld-ell_fun_lfun.analyticrank"></a>`analyticRank` | `int` | Order of vanishing at `T = 1/q`. |
| <a name="fld-ell_fun_lfun.functionaleqok"></a>`functionalEqOk` | `bool` | `true` iff the geometric functional equation holds identically. |
| <a name="fld-ell_fun_lfun.riemannhypothesisok"></a>`riemannHypothesisOk` | `bool` | `true` iff all inverse roots satisfy `\|alpha_i\| = q` (Sturm certified). |
| <a name="fld-ell_fun_lfun.rankbound"></a>`rankBound` | `int` | Proven upper bound on Mordell-Weil rank `rank E(F_q(t))`. |

### <a name="type-feq_check"></a>`feq_check`

```sml
type feq_check = {
  residualBits : int,
  ok : bool
}
```

Result of checking the functional equation of an [`LFun.t`](../sig/LFUN.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feq_check.residualbits"></a>`residualBits` | `int` | Bit accuracy `ceil(log2(\|err\|))` from `LSeries.checkFeq` (`< 0` means good). |
| <a name="fld-feq_check.ok"></a>`ok` | `bool` | `true` iff `residualBits` meets the target precision threshold. |

## Motivic constructors

### <a name="val-fromartinrep"></a>`fromArtinRep`

```sml
val fromArtinRep : ArtinRep.t -> LFun.t
```

`fromArtinRep r` bridges Dokchitser Artin representation `r` into [`LFun.t`](../sig/LFUN.md#type-t).

Preserves the exact Artin conductor, gamma factors, local Euler factors at
all unramified and ramified primes, poles from trivial constituents, and
global Artin root number (including symplectic `W = ~1`).

**Equivalents** Magma V2.30 H139 `LSeries(ArtinRepresentation)`.

### <a name="val-fromellfun"></a>`fromEllFun`

```sml
val fromEllFun : FiniteField.elt EllFun.curve -> ell_fun_lfun
```

`fromEllFun e` computes the exact rational L-polynomial and invariants of `e / F_q(t)`.

Verifies the geometric functional equation `L(1/(q^2 T)) = eps * (q T)^(-deg) * L(T)`,
the analytic rank at `T = 1/q`, and the weight-2 Riemann Hypothesis `|alpha_i| = q`
via exact Sturm sign-variation counting on the palindromic reduced polynomial.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `e` is constant.

**Equivalents** Magma V2.30 H134 `LFunction`, `AnalyticRank`.

### <a name="val-fromhilbertnewform"></a>`fromHilbertNewform`

```sml
val fromHilbertNewform : HilbertMF.t * HilbertMF.newform -> LFun.t
```

`fromHilbertNewform (sp, nf)` constructs the degree-`2*[F:Q]` L-function of rational Hilbert newform `nf` in `sp`.

Uses conductor `d_F^2 * N(level)`, parallel weight-`k` gamma shifts `[0, ..., 0, 1, ..., 1]`,
local Euler factors from prime-ideal eigenvalues `a_p`, and Atkin-Lehner signs at bad primes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `nf` is not rational (`dimension <> 1`) or weight is not parallel.

**Equivalents** Magma V2.30 H139 `LSeries(ModFrmHilElt)`.

### <a name="val-frombianchinewform"></a>`fromBianchiNewform`

```sml
val fromBianchiNewform : BianchiMF.t * BianchiMF.newform -> LFun.t
```

`fromBianchiNewform (sp, nf)` constructs the degree-4 L-function of rational weight-2 Bianchi newform `nf` in `sp`.

Uses conductor `D_K^2 * N(level)`, gamma shifts `[0, 0, 1, 1]`, exact local Euler factors
at split, inert, and ramified primes, and Atkin-Lehner signs at bad primes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `nf` is not rational (`dimension <> 1`) or `weight sp <> 2`.

**Equivalents** Magma V2.30 H139 [`LSeries`](../../realinf/str/LSeries.md).

### <a name="val-fromalgnewform"></a>`fromAlgNewform`

```sml
val fromAlgNewform : AlgMF.t * AlgMF.eigenform * IntInf.int -> LFun.t
```

`fromAlgNewform (sp, eig, conductor)` bridges rational orthogonal [`AlgMF`](../../modform/str/AlgMF.md) eigenform `eig` with given `conductor` into [`LFun.t`](../sig/LFUN.md#type-t).

Supports definite orthogonal genera of ranks `2` (weight 1), `3` (weight 2, Jacquet-Langlands),
and `4` (weight 3 Rankin-Selberg/spin), recovering any missing bad-prime or `p = 2` Euler factors
by functional-equation matching when needed.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `conductor < 1`, `eig` is not rational, or rank is unsupported.

### <a name="val-frommodabvar"></a>`fromModAbVar`

```sml
val fromModAbVar : ModAbVar.t -> LFun.t
```

`fromModAbVar a` bridges modular abelian variety `a` into its degree-`2*dim(a)` motivic [`LFun.t`](../sig/LFUN.md#type-t).

Uses [`ModAbVar.lSeriesData`](../../modform/sig/MOD_AB_VAR.md#val-lseriesdata) directly for dimension-1 factors and exact matrix characteristic
Euler factors `det(I - T * T_p + p * T^2 * I)` for higher-dimensional simple factors.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ModAbVar.dimension a = 0`.

**Equivalents** Magma V2.30 H148 [`LSeries`](../../realinf/str/LSeries.md).

## Motivic operations

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : LFun.t * LFun.t -> LFun.t
```

`tensorProduct (l1, l2)` forms the motivic / Rankin-Selberg tensor product `L(M_1 (x) M_2, s)`.

Computes exact local Euler factors via Newton power-sum products `s_k(M_1 (x) M_2) = s_k(M_1) * s_k(M_2)`,
exact Hodge-Deligne gamma-shift tensor products, and exact coprime conductor `N_1^d_2 * N_2^d_1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if conductors are invalid.

**Equivalents** Magma V2.30 H139 `TensorProduct`.

### <a name="val-symmetricpower"></a>`symmetricPower`

```sml
val symmetricPower : LFun.t * int -> LFun.t
```

`symmetricPower (l, m)` forms the `m`\-th symmetric power L-function `L(Sym^m M, s)` for `m >= 0`.

Delegates elliptic-curve L-functions to Martin-Watkins exact bad-prime arithmetic ([`LFun.symPow`](../sig/LFUN.md#val-sympow))
and handles general motives via Hodge-Deligne gamma shifts and exact symmetric-power local Euler factors.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 0` or `Budget` if `m` exceeds the supported bound.

**Equivalents** Magma V2.30 H139 `SymmetricPower`; PARI/GP `lfunsympow`.

### <a name="val-exteriorpower"></a>`exteriorPower`

```sml
val exteriorPower : LFun.t * int -> LFun.t
```

`exteriorPower (l, m)` forms the `m`\-th exterior power L-function `L(Lambda^m M, s)` for `0 <= m <= deg(l)`.

For `m = deg(l)`, computes the determinant L-function `L(det M, s)` and identifies its exact primitive
character and shift.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 0` or `m > deg(l)`.

### <a name="val-twistbyquadratic"></a>`twistByQuadratic`

```sml
val twistByQuadratic : LFun.t * IntInf.int -> LFun.t
```

`twistByQuadratic (l, disc)` twists `l` by the quadratic Kronecker character of discriminant `disc`.

Reduces `disc` to its fundamental quadratic discriminant (returning `l` when trivial).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `disc = 0`.

**Equivalents** Magma V2.30 H139 `Translate`, `Twist`.

### <a name="val-twistbydirichlet"></a>`twistByDirichlet`

```sml
val twistByDirichlet : LFun.t * ZnStar.group * ZnStar.dchar -> LFun.t
```

`twistByDirichlet (l, g, chi)` twists `l` by the primitive Dirichlet character underlying `(g, chi)`.

**Equivalents** Magma V2.30 H139 `Twist`; PARI/GP `lfuntwist`.

### <a name="val-product"></a>`product`

```sml
val product : LFun.t * LFun.t -> LFun.t
```

`product (l1, l2)` forms the product L-function `L_1(s) * L_2(s)` (exact Euler polynomial product).

**Equivalents** Magma V2.30 H139 `*`; PARI/GP `lfunmul`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : LFun.t * LFun.t -> LFun.t
```

`quotient (l1, l2)` forms the quotient L-function `L_1(s) / L_2(s)` (exact Euler polynomial division).

**Equivalents** Magma V2.30 H139 `/`; PARI/GP `lfundiv`.

## Taylor expansions, functional equation verification, and zeros

### <a name="val-taylorexpansion"></a>`taylorExpansion`

```sml
val taylorExpansion : LFun.t * ComplexBall.t * int * int -> ComplexBall.t list
```

`taylorExpansion (l, s0, order, prec)` returns certified Taylor coefficients `[c_0, c_1, ..., c_order]` of `L(s)` at `s0` to `prec` bits.

Satisfies `L(s) = sum_{j=0}^order c_j * (s - s0)^j + O((s - s0)^(order + 1))` with `c_j = L^(j)(s0) / j!`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `order < 0` or `s0` is non-finite, or `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H139 `LTaylor`.

### <a name="val-analyticorderofvanishing"></a>`analyticOrderOfVanishing`

```sml
val analyticOrderOfVanishing : LFun.t * int -> int
```

`analyticOrderOfVanishing (l, prec)` computes the analytic order of vanishing `ord_{s = k/2} L(s)` at the central point `k/2` to `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H139 `AnalyticRank`; PARI/GP `lfunorderzero`.

### <a name="val-leadingcoefficient"></a>`leadingCoefficient`

```sml
val leadingCoefficient : LFun.t * int -> ComplexBall.t
```

`leadingCoefficient (l, prec)` computes the leading central Taylor coefficient `L^(r)(k/2) / r!` at `s = k/2` to `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H139 `LeadingCoefficient`.

### <a name="val-verifyfunctionalequation"></a>`verifyFunctionalEquation`

```sml
val verifyFunctionalEquation : LFun.t * int -> feq_check
```

`verifyFunctionalEquation (l, prec)` checks the functional equation of `l` at `prec` bits via [`LSeries.checkFeq`](../../realinf/sig/L_SERIES.md#val-checkfeq).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H139 `CheckFunctionalEquation`; PARI/GP `lfuncheckfeq`.

### <a name="val-zerosupto"></a>`zerosUpTo`

```sml
val zerosUpTo : LFun.t * Rational.t * int -> RealBall.t list
```

`zerosUpTo (l, tMax, prec)` locates critical-line zeros `L(k/2 + i*t) = 0` for `t in [0, tMax]` as certified [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) enclosures at `prec` bits.

Scans sign changes of the real-valued Hardy Z-function `Z(t)` and refines each zero by bisection.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tMax < 0` or `Precision` if `prec < 1`.

**Equivalents** Magma V2.30 H139 `Zeros`; PARI/GP `lfunzeros`.

---

<sub>Generated by runedoc from lib/math/lfun/lfun\_ext\_sig.sml; do not edit.</sub>
