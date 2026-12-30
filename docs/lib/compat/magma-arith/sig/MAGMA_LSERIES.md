# signature MAGMA_LSERIES

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_LSERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun_sig.sml) |

## Synopsis

```sml
signature MAGMA_LSERIES
structure MagmaLseries :> MAGMA_LSERIES where type lfun = LFun.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaLseries`](../str/MagmaLseries.md) | Magma V2.30 typed L-Functions compatibility facade (`H139`). | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

Magma V2.30 L-Functions compatibility facade (`H139`).

**Equivalents** Magma V2.30 `H139` ([`LSeries`](../../../math/realinf/str/LSeries.md), [`RiemannZeta`](#val-riemannzeta), [`TensorProduct`](#val-tensorproduct),
[`SymmetricPower`](#val-symmetricpower), [`Translate`](#val-translate), [`Twist`](#val-twist), [`CheckFunctionalEquation`](#val-checkfunctionalequation),
[`LTaylor`](#val-ltaylor), [`AnalyticRank`](#val-analyticrank), [`LeadingCoefficient`](#val-leadingcoefficient), [`Zeros`](#val-zeros),
[`LGetCoefficients`](#val-lgetcoefficients)).

## Contents

[Motivic L-series constructors](#motivic-l-series-constructors) &middot;
[Motivic operations](#motivic-operations) &middot;
[Inspection, evaluation, Taylor expansions, functional equation, and zeros](#inspection-evaluation-taylor-expansions-functional-equation-and-zeros)

## Interface

<pre>
signature MAGMA_LSERIES =
sig
  type <a href="#type-lfun">lfun</a>
  type <a href="#type-ell_fun_lfun">ell_fun_lfun</a> = LFunExt.ell_fun_lfun
  type <a href="#type-feq_check">feq_check</a> = LFunExt.feq_check
  val <a href="#val-lseriescreate">LSeriesCreate</a> : LSeries.spec -&gt; lfun
  val <a href="#val-riemannzeta">RiemannZeta</a> : unit -&gt; lfun
  val <a href="#val-lseriesdirichlet">LSeriesDirichlet</a> : ZnStar.group * ZnStar.dchar -&gt; lfun
  val <a href="#val-lseriesnumberfield">LSeriesNumberField</a> : Nf.t -&gt; lfun
  val <a href="#val-lserieshecke">LSeriesHecke</a> : Bnr.t * Bnr.ray_char -&gt; lfun
  val <a href="#val-lseriesgrossencharacter">LSeriesGrossencharacter</a> : GChar.t * GChar.chi -&gt; lfun
  val <a href="#val-lseriesellipticcurve">LSeriesEllipticCurve</a> : Ell.curve_q -&gt; lfun
  val <a href="#val-lseriesgenus2">LSeriesGenus2</a> : Rational.t Hyperell.curve -&gt; lfun
  val <a href="#val-lseriesmodularform">LSeriesModularForm</a> : ModForm.space * ModForm.form -&gt; lfun
  val <a href="#val-lseriesetaquotient">LSeriesEtaQuotient</a> : (int * int) list -&gt; lfun
  val <a href="#val-lseriesquadraticform">LSeriesQuadraticForm</a> : IntMat.t -&gt; lfun
  val <a href="#val-lseriesartin">LSeriesArtin</a> : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -&gt; lfun
  val <a href="#val-lseriesartinrep">LSeriesArtinRep</a> : ArtinRep.t -&gt; lfun
  val <a href="#val-lseriesellfun">LSeriesEllFun</a> : FiniteField.elt EllFun.curve -&gt; ell_fun_lfun
  val <a href="#val-lserieshilbertnewform">LSeriesHilbertNewform</a> : HilbertMF.t * HilbertMF.newform -&gt; lfun
  val <a href="#val-lseriesbianchinewform">LSeriesBianchiNewform</a> : BianchiMF.t * BianchiMF.newform -&gt; lfun
  val <a href="#val-lseriesalgnewform">LSeriesAlgNewform</a> : AlgMF.t * AlgMF.eigenform * IntInf.int -&gt; lfun
  val <a href="#val-lseriesmodabvar">LSeriesModAbVar</a> : ModAbVar.t -&gt; lfun
  val <a href="#val-product">Product</a> : lfun * lfun -&gt; lfun
  val <a href="#val-quotient">Quotient</a> : lfun * lfun -&gt; lfun
  val <a href="#val-dual">Dual</a> : lfun -&gt; lfun
  val <a href="#val-translate">Translate</a> : lfun * Rational.t -&gt; lfun
  val <a href="#val-tensorproduct">TensorProduct</a> : lfun * lfun -&gt; lfun
  val <a href="#val-symmetricpower">SymmetricPower</a> : lfun * int -&gt; lfun
  val <a href="#val-exteriorpower">ExteriorPower</a> : lfun * int -&gt; lfun
  val <a href="#val-twistbyquadratic">TwistByQuadratic</a> : lfun * IntInf.int -&gt; lfun
  val <a href="#val-twist">Twist</a> : lfun * ZnStar.group * ZnStar.dchar -&gt; lfun
  val <a href="#val-tospec">ToSpec</a> : lfun -&gt; LSeries.spec
  val <a href="#val-lgetcoefficients">LGetCoefficients</a> : int -&gt; lfun * int -&gt; ComplexBall.t vector
  val <a href="#val-parameters">Parameters</a> : lfun -&gt; {
    <a href="#fld-parameters.conductor">conductor</a> : RealBall.t,
    <a href="#fld-parameters.weight">weight</a> : int,
    <a href="#fld-parameters.gammashifts">gammaShifts</a> : ComplexBall.t list,
    <a href="#fld-parameters.rootnumber">rootNumber</a> : ComplexBall.t option
  }
  val <a href="#val-conductor">Conductor</a> : int -&gt; lfun * (IntInf.int * IntInf.int) option -&gt; IntInf.int option
  val <a href="#val-evaluatelarge">EvaluateLarge</a> : int -&gt; lfun * ComplexBall.t -&gt; ComplexBall.t BallAnalysis.approx
  val <a href="#val-modularformperiodspec">ModularFormPeriodSpec</a> : int -&gt; lfun * ModForm.space -&gt; ComplexBall.t vector * ComplexBall.t vector
  val <a href="#val-modularformfromlseries">ModularFormFromLSeries</a> : lfun * ModForm.space -&gt; ModForm.form option
  val <a href="#val-ltaylor">LTaylor</a> : lfun * ComplexBall.t * int * int -&gt; ComplexBall.t list
  val <a href="#val-analyticrank">AnalyticRank</a> : lfun * int -&gt; int
  val <a href="#val-leadingcoefficient">LeadingCoefficient</a> : lfun * int -&gt; ComplexBall.t
  val <a href="#val-checkfunctionalequation">CheckFunctionalEquation</a> : lfun * int -&gt; feq_check
  val <a href="#val-zeros">Zeros</a> : lfun * Rational.t * int -&gt; RealBall.t list
end
</pre>

### <a name="type-lfun"></a>`lfun`

```sml
type lfun
```

High-level motivic L-function handle ([`LFun.t`](../../../math/lfun/sig/LFUN.md#type-t), refined via `where type`).

### <a name="type-ell_fun_lfun"></a>`ell_fun_lfun`

```sml
type ell_fun_lfun = LFunExt.ell_fun_lfun
```

Exact rational L-function data for an elliptic curve over `F_q(t)` ([`LFunExt.ell_fun_lfun`](../../../math/lfun/sig/LFUN_EXT.md#type-ell_fun_lfun)).

### <a name="type-feq_check"></a>`feq_check`

```sml
type feq_check = LFunExt.feq_check
```

Functional-equation check result ([`LFunExt.feq_check`](../../../math/lfun/sig/LFUN_EXT.md#type-feq_check)).

## Motivic L-series constructors

### <a name="val-lseriescreate"></a>`LSeriesCreate`

```sml
val LSeriesCreate : LSeries.spec -> lfun
```

`LSeriesCreate spec` wraps a user-supplied [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec) as an [`lfun`](#type-lfun).

### <a name="val-riemannzeta"></a>`RiemannZeta`

```sml
val RiemannZeta : unit -> lfun
```

`RiemannZeta ()` constructs the Riemann zeta function `zeta(s)`.

### <a name="val-lseriesdirichlet"></a>`LSeriesDirichlet`

```sml
val LSeriesDirichlet : ZnStar.group * ZnStar.dchar -> lfun
```

`LSeriesDirichlet (g, chi)` constructs the Dirichlet L-function `L(s, chi)`.

### <a name="val-lseriesnumberfield"></a>`LSeriesNumberField`

```sml
val LSeriesNumberField : Nf.t -> lfun
```

`LSeriesNumberField k` constructs the Dedekind zeta function `zeta_K(s)`.

### <a name="val-lserieshecke"></a>`LSeriesHecke`

```sml
val LSeriesHecke : Bnr.t * Bnr.ray_char -> lfun
```

`LSeriesHecke (bnr, chi)` constructs the Hecke ray-class L-function `L(s, chi)`.

### <a name="val-lseriesgrossencharacter"></a>`LSeriesGrossencharacter`

```sml
val LSeriesGrossencharacter : GChar.t * GChar.chi -> lfun
```

`LSeriesGrossencharacter (gc, chi)` constructs the Hecke Grossencharacter L-function.

### <a name="val-lseriesellipticcurve"></a>`LSeriesEllipticCurve`

```sml
val LSeriesEllipticCurve : Ell.curve_q -> lfun
```

`LSeriesEllipticCurve e` constructs the Hasse-Weil L-function `L(E, s)`.

### <a name="val-lseriesgenus2"></a>`LSeriesGenus2`

```sml
val LSeriesGenus2 : Rational.t Hyperell.curve -> lfun
```

`LSeriesGenus2 c` constructs the Hasse-Weil L-function `L(C, s)` of genus-2 curve `c`.

### <a name="val-lseriesmodularform"></a>`LSeriesModularForm`

```sml
val LSeriesModularForm : ModForm.space * ModForm.form -> lfun
```

`LSeriesModularForm (s, f)` constructs `L(f, s)` for modular eigenform `f`.

### <a name="val-lseriesetaquotient"></a>`LSeriesEtaQuotient`

```sml
val LSeriesEtaQuotient : (int * int) list -> lfun
```

`LSeriesEtaQuotient pairs` constructs the L-function of an eigenform eta quotient.

### <a name="val-lseriesquadraticform"></a>`LSeriesQuadraticForm`

```sml
val LSeriesQuadraticForm : IntMat.t -> lfun
```

`LSeriesQuadraticForm gram` constructs the Epstein zeta function of even lattice `gram`.

### <a name="val-lseriesartin"></a>`LSeriesArtin`

```sml
val LSeriesArtin : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -> lfun
```

`LSeriesArtin (k, gal, repMatrices, ord)` constructs an Artin L-function via [`LFun.fromArtin`](../../../math/lfun/sig/LFUN.md#val-fromartin).

### <a name="val-lseriesartinrep"></a>`LSeriesArtinRep`

```sml
val LSeriesArtinRep : ArtinRep.t -> lfun
```

`LSeriesArtinRep r` bridges Dokchitser [`ArtinRep.t`](../../../math/nf/sig/ARTIN_REP.md#type-t) into [`lfun`](#type-lfun).

### <a name="val-lseriesellfun"></a>`LSeriesEllFun`

```sml
val LSeriesEllFun : FiniteField.elt EllFun.curve -> ell_fun_lfun
```

`LSeriesEllFun e` computes the exact rational L-function data of `e / F_q(t)`.

### <a name="val-lserieshilbertnewform"></a>`LSeriesHilbertNewform`

```sml
val LSeriesHilbertNewform : HilbertMF.t * HilbertMF.newform -> lfun
```

`LSeriesHilbertNewform (sp, nf)` constructs the L-function of a rational Hilbert newform.

### <a name="val-lseriesbianchinewform"></a>`LSeriesBianchiNewform`

```sml
val LSeriesBianchiNewform : BianchiMF.t * BianchiMF.newform -> lfun
```

`LSeriesBianchiNewform (sp, nf)` constructs the L-function of a rational Bianchi newform.

### <a name="val-lseriesalgnewform"></a>`LSeriesAlgNewform`

```sml
val LSeriesAlgNewform : AlgMF.t * AlgMF.eigenform * IntInf.int -> lfun
```

`LSeriesAlgNewform (sp, eig, conductor)` bridges a rational orthogonal [`AlgMF`](../../../math/modform/str/AlgMF.md) eigenform into [`lfun`](#type-lfun).

### <a name="val-lseriesmodabvar"></a>`LSeriesModAbVar`

```sml
val LSeriesModAbVar : ModAbVar.t -> lfun
```

`LSeriesModAbVar a` bridges modular abelian variety `a` into [`lfun`](#type-lfun).

## Motivic operations

### <a name="val-product"></a>`Product`

```sml
val Product : lfun * lfun -> lfun
```

`Product (l1, l2)` forms the product L-function `L_1(s) * L_2(s)`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : lfun * lfun -> lfun
```

`Quotient (l1, l2)` forms the quotient L-function `L_1(s) / L_2(s)`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : lfun -> lfun
```

`Dual l` returns the dual L-function `L*(s)`.

### <a name="val-translate"></a>`Translate`

```sml
val Translate : lfun * Rational.t -> lfun
```

`Translate (l, d)` returns the shifted L-function `L(s - d)`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : lfun * lfun -> lfun
```

`TensorProduct (l1, l2)` forms the motivic tensor product `L(M_1 (x) M_2, s)`.

### <a name="val-symmetricpower"></a>`SymmetricPower`

```sml
val SymmetricPower : lfun * int -> lfun
```

`SymmetricPower (l, m)` forms the `m`\-th symmetric power `L(Sym^m M, s)`.

### <a name="val-exteriorpower"></a>`ExteriorPower`

```sml
val ExteriorPower : lfun * int -> lfun
```

`ExteriorPower (l, m)` forms the `m`\-th exterior power `L(Lambda^m M, s)`.

### <a name="val-twistbyquadratic"></a>`TwistByQuadratic`

```sml
val TwistByQuadratic : lfun * IntInf.int -> lfun
```

`TwistByQuadratic (l, disc)` twists `l` by the quadratic Kronecker character of discriminant `disc`.

### <a name="val-twist"></a>`Twist`

```sml
val Twist : lfun * ZnStar.group * ZnStar.dchar -> lfun
```

`Twist (l, g, chi)` twists `l` by the primitive Dirichlet character `(g, chi)`.

## Inspection, evaluation, Taylor expansions, functional equation, and zeros

### <a name="val-tospec"></a>`ToSpec`

```sml
val ToSpec : lfun -> LSeries.spec
```

`ToSpec l` extracts the underlying [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec).

### <a name="val-lgetcoefficients"></a>`LGetCoefficients`

```sml
val LGetCoefficients : int -> lfun * int -> ComplexBall.t vector
```

`LGetCoefficients prec (l, n)` computes Dirichlet coefficients `[a_1, ..., a_n]` at `prec` bits.

### <a name="val-parameters"></a>`Parameters`

```sml
val Parameters : lfun -> {
  conductor : RealBall.t,
  weight : int,
  gammaShifts : ComplexBall.t list,
  rootNumber : ComplexBall.t option
}
```

`Parameters l` returns `{conductor, weight, gammaShifts, rootNumber}` of `l`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parameters.conductor"></a>`conductor` | `RealBall.t` |  |
| <a name="fld-parameters.weight"></a>`weight` | `int` |  |
| <a name="fld-parameters.gammashifts"></a>`gammaShifts` | `ComplexBall.t list` |  |
| <a name="fld-parameters.rootnumber"></a>`rootNumber` | `ComplexBall.t option` |  |

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : int -> lfun * (IntInf.int * IntInf.int) option -> IntInf.int option
```

`Conductor prec (l, setOpt)` numerically identifies an unknown integer conductor of `l`.

### <a name="val-evaluatelarge"></a>`EvaluateLarge`

```sml
val EvaluateLarge : int -> lfun * ComplexBall.t -> ComplexBall.t BallAnalysis.approx
```

`EvaluateLarge prec (l, s)` evaluates `L(s)` at large imaginary height.

### <a name="val-modularformperiodspec"></a>`ModularFormPeriodSpec`

```sml
val ModularFormPeriodSpec : int -> lfun * ModForm.space -> ComplexBall.t vector * ComplexBall.t vector
```

`ModularFormPeriodSpec prec (l, s)` computes even and odd critical-value period polynomials.

### <a name="val-modularformfromlseries"></a>`ModularFormFromLSeries`

```sml
val ModularFormFromLSeries : lfun * ModForm.space -> ModForm.form option
```

`ModularFormFromLSeries (l, space)` reconstructs a modular form in `space` matching `l`.

### <a name="val-ltaylor"></a>`LTaylor`

```sml
val LTaylor : lfun * ComplexBall.t * int * int -> ComplexBall.t list
```

`LTaylor (l, s0, derivOrder, prec)` computes certified Taylor coefficients at `s0` to `prec` bits.

### <a name="val-analyticrank"></a>`AnalyticRank`

```sml
val AnalyticRank : lfun * int -> int
```

`AnalyticRank (l, prec)` computes the analytic order of vanishing at the central point `k/2`.

### <a name="val-leadingcoefficient"></a>`LeadingCoefficient`

```sml
val LeadingCoefficient : lfun * int -> ComplexBall.t
```

`LeadingCoefficient (l, prec)` computes `L^(r)(k/2) / r!` at `prec` bits.

### <a name="val-checkfunctionalequation"></a>`CheckFunctionalEquation`

```sml
val CheckFunctionalEquation : lfun * int -> feq_check
```

`CheckFunctionalEquation (l, prec)` verifies the functional equation of `l` at `prec` bits.

### <a name="val-zeros"></a>`Zeros`

```sml
val Zeros : lfun * Rational.t * int -> RealBall.t list
```

`Zeros (l, tMax, prec)` locates critical-line zeros `L(k/2 + i*t) = 0` for `t in [0, tMax]`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml; do not edit.</sub>
