# structure MagmaLseries

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaLseries**

|  |  |
| --- | --- |
| Signature | [`MAGMA_LSERIES`](../sig/MAGMA_LSERIES.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

## Synopsis

```sml
structure MagmaLseries :> MAGMA_LSERIES where type lfun = LFun.t
```

Magma V2.30 typed L-Functions compatibility facade (`H139`).

## Members

What each means is on [`MAGMA_LSERIES`](../sig/MAGMA_LSERIES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ell_fun_lfun`](../sig/MAGMA_LSERIES.md#type-ell_fun_lfun) | `{analyticRank : int, degree : int, functionalEqOk : bool, lPoly : RatPoly.t, rankBound : int, riemannHypothesisOk : bool, rootNumber : int}` |
| type | [`feq_check`](../sig/MAGMA_LSERIES.md#type-feq_check) | `{ok : bool, residualBits : int}` |
| type | [`lfun`](../sig/MAGMA_LSERIES.md#type-lfun) | `LFun.t` |
| val | [`AnalyticRank`](../sig/MAGMA_LSERIES.md#val-analyticrank) | `LFun.t * int -> int` |
| val | [`CheckFunctionalEquation`](../sig/MAGMA_LSERIES.md#val-checkfunctionalequation) | `LFun.t * int -> feq_check` |
| val | [`Conductor`](../sig/MAGMA_LSERIES.md#val-conductor) | `int -> LFun.t * (IntInf.int * IntInf.int) option -> IntInf.int option` |
| val | [`Dual`](../sig/MAGMA_LSERIES.md#val-dual) | `LFun.t -> LFun.t` |
| val | [`EvaluateLarge`](../sig/MAGMA_LSERIES.md#val-evaluatelarge) | `int -> LFun.t * ComplexBall.t -> {rigor : MathError.rigor, value : ComplexBall.t}` |
| val | [`ExteriorPower`](../sig/MAGMA_LSERIES.md#val-exteriorpower) | `LFun.t * int -> LFun.t` |
| val | [`LGetCoefficients`](../sig/MAGMA_LSERIES.md#val-lgetcoefficients) | `int -> LFun.t * int -> ComplexBall.t vector` |
| val | [`LSeriesAlgNewform`](../sig/MAGMA_LSERIES.md#val-lseriesalgnewform) | `AlgMF.t * {basis : RatMat.t, dimension : int, eigenvalue : IntInf.int -> Rational.t option, minPoly : IntInf.int -> RatPoly.t} * IntInf.int -> LFun.t` |
| val | [`LSeriesArtin`](../sig/MAGMA_LSERIES.md#val-lseriesartin) | `Nf.t * Galois.t * BallLinAlg.complex_mat list * int -> LFun.t` |
| val | [`LSeriesArtinRep`](../sig/MAGMA_LSERIES.md#val-lseriesartinrep) | `ArtinRep.t -> LFun.t` |
| val | [`LSeriesBianchiNewform`](../sig/MAGMA_LSERIES.md#val-lseriesbianchinewform) | `BianchiMF.t * {basis : RatMat.t, dimension : int, eigenvalue : Ideal.t -> Rational.t option, minPoly : Ideal.t -> RatPoly.t} -> LFun.t` |
| val | [`LSeriesCreate`](../sig/MAGMA_LSERIES.md#val-lseriescreate) | `{an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int} -> LFun.t` |
| val | [`LSeriesDirichlet`](../sig/MAGMA_LSERIES.md#val-lseriesdirichlet) | `ZnStar.group * ZnStar.dchar -> LFun.t` |
| val | [`LSeriesEllFun`](../sig/MAGMA_LSERIES.md#val-lseriesellfun) | `FiniteField.elt EllFun.curve -> ell_fun_lfun` |
| val | [`LSeriesEllipticCurve`](../sig/MAGMA_LSERIES.md#val-lseriesellipticcurve) | `Ell.curve_q -> LFun.t` |
| val | [`LSeriesEtaQuotient`](../sig/MAGMA_LSERIES.md#val-lseriesetaquotient) | `(int * int) list -> LFun.t` |
| val | [`LSeriesGenus2`](../sig/MAGMA_LSERIES.md#val-lseriesgenus2) | `{p : Rational.t vector, q : Rational.t vector} -> LFun.t` |
| val | [`LSeriesGrossencharacter`](../sig/MAGMA_LSERIES.md#val-lseriesgrossencharacter) | `GChar.t * GChar.chi -> LFun.t` |
| val | [`LSeriesHecke`](../sig/MAGMA_LSERIES.md#val-lserieshecke) | `Bnr.t * IntInf.int list -> LFun.t` |
| val | [`LSeriesHilbertNewform`](../sig/MAGMA_LSERIES.md#val-lserieshilbertnewform) | `HilbertMF.t * {basis : RatMat.t, dimension : int, eigenvalue : Ideal.t -> Rational.t option, minPoly : Ideal.t -> RatPoly.t} -> LFun.t` |
| val | [`LSeriesModAbVar`](../sig/MAGMA_LSERIES.md#val-lseriesmodabvar) | `ModAbVar.t -> LFun.t` |
| val | [`LSeriesModularForm`](../sig/MAGMA_LSERIES.md#val-lseriesmodularform) | `ModForm.space * ModForm.form -> LFun.t` |
| val | [`LSeriesNumberField`](../sig/MAGMA_LSERIES.md#val-lseriesnumberfield) | `Nf.t -> LFun.t` |
| val | [`LSeriesQuadraticForm`](../sig/MAGMA_LSERIES.md#val-lseriesquadraticform) | `IntMat.t -> LFun.t` |
| val | [`LTaylor`](../sig/MAGMA_LSERIES.md#val-ltaylor) | `LFun.t * ComplexBall.t * int * int -> ComplexBall.t list` |
| val | [`LeadingCoefficient`](../sig/MAGMA_LSERIES.md#val-leadingcoefficient) | `LFun.t * int -> ComplexBall.t` |
| val | [`ModularFormFromLSeries`](../sig/MAGMA_LSERIES.md#val-modularformfromlseries) | `LFun.t * ModForm.space -> ModForm.form option` |
| val | [`ModularFormPeriodSpec`](../sig/MAGMA_LSERIES.md#val-modularformperiodspec) | `int -> LFun.t * ModForm.space -> ComplexBall.t vector * ComplexBall.t vector` |
| val | [`Parameters`](../sig/MAGMA_LSERIES.md#val-parameters) | `LFun.t -> {conductor : RealBall.t, gammaShifts : ComplexBall.t list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`Product`](../sig/MAGMA_LSERIES.md#val-product) | `LFun.t * LFun.t -> LFun.t` |
| val | [`Quotient`](../sig/MAGMA_LSERIES.md#val-quotient) | `LFun.t * LFun.t -> LFun.t` |
| val | [`RiemannZeta`](../sig/MAGMA_LSERIES.md#val-riemannzeta) | `unit -> LFun.t` |
| val | [`SymmetricPower`](../sig/MAGMA_LSERIES.md#val-symmetricpower) | `LFun.t * int -> LFun.t` |
| val | [`TensorProduct`](../sig/MAGMA_LSERIES.md#val-tensorproduct) | `LFun.t * LFun.t -> LFun.t` |
| val | [`ToSpec`](../sig/MAGMA_LSERIES.md#val-tospec) | `LFun.t -> {an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`Translate`](../sig/MAGMA_LSERIES.md#val-translate) | `LFun.t * Rational.t -> LFun.t` |
| val | [`Twist`](../sig/MAGMA_LSERIES.md#val-twist) | `LFun.t * ZnStar.group * ZnStar.dchar -> LFun.t` |
| val | [`TwistByQuadratic`](../sig/MAGMA_LSERIES.md#val-twistbyquadratic) | `LFun.t * IntInf.int -> LFun.t` |
| val | [`Zeros`](../sig/MAGMA_LSERIES.md#val-zeros) | `LFun.t * Rational.t * int -> RealBall.t list` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun.sml; do not edit.</sub>
