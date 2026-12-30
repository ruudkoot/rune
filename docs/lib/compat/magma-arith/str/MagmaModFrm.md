# structure MagmaModFrm

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModFrm**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_FRM`](../sig/MAGMA_MOD_FRM.md) |
| Status | required |
| Members | 84 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

## Synopsis

```sml
structure MagmaModFrm :> MAGMA_MOD_FRM where type space = ModForm.space and type form = ModForm.form and type atkin_data = ModForm.atkin_data and type mf_symbol = ModForm.mf_symbol and type half_space = ModFormExt.half_space
```

Magma V2.30 typed compatibility facades for Modular Forms (`H144`), Modular
Symbols (`H145`), Brandt Modules (`H146`), Supersingular Divisors on Modular
Curves (`H147`), and Modular Abelian Varieties (`H148`).

## Members

What each means is on [`MAGMA_MOD_FRM`](../sig/MAGMA_MOD_FRM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`atkin_data`](../sig/MAGMA_MOD_FRM.md#type-atkin_data) | `ModForm.atkin_data` |
| type | [`form`](../sig/MAGMA_MOD_FRM.md#type-form) | `ModForm.form` |
| type | [`half_space`](../sig/MAGMA_MOD_FRM.md#type-half_space) | `ModFormExt.half_space` |
| type | [`mf_symbol`](../sig/MAGMA_MOD_FRM.md#type-mf_symbol) | `ModForm.mf_symbol` |
| type | [`params`](../sig/MAGMA_MOD_FRM.md#type-params) | `{level : int, nebentypus : ZnStar.group * ZnStar.dchar, weight : Rational.t}` |
| type | [`space`](../sig/MAGMA_MOD_FRM.md#type-space) | `ModForm.space` |
| type | [`subspace_kind`](../sig/MAGMA_MOD_FRM.md#type-subspace_kind) | `ModForm.subspace_kind` |
| val | [`AtkinLehnerEigenvalues`](../sig/MAGMA_MOD_FRM.md#val-atkinlehnereigenvalues) | `ModForm.space * int -> ComplexBall.t vector list` |
| val | [`AtkinLehnerInit`](../sig/MAGMA_MOD_FRM.md#val-atkinlehnerinit) | `ModForm.space * int -> ModForm.atkin_data` |
| val | [`AtkinLehnerOperator`](../sig/MAGMA_MOD_FRM.md#val-atkinlehneroperator) | `ModForm.atkin_data * ModForm.form -> ModForm.form` |
| val | [`Basis`](../sig/MAGMA_MOD_FRM.md#val-basis) | `ModForm.space -> ModForm.form list` |
| val | [`Coefficient`](../sig/MAGMA_MOD_FRM.md#val-coefficient) | `ModForm.form * int -> RatPoly.t` |
| val | [`CohenEisenstein`](../sig/MAGMA_MOD_FRM.md#val-coheneisenstein) | `int -> ModForm.form` |
| val | [`CohenEisensteinSeries`](../sig/MAGMA_MOD_FRM.md#val-coheneisensteinseries) | `Rational.t -> ModForm.form` |
| val | [`Conductor`](../sig/MAGMA_MOD_FRM.md#val-conductor) | `ModForm.space * ModForm.form -> int` |
| val | [`Coordinates`](../sig/MAGMA_MOD_FRM.md#val-coordinates) | `ModForm.space * ModForm.form -> Rational.t vector option` |
| val | [`Cosets`](../sig/MAGMA_MOD_FRM.md#val-cosets) | `int -> {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} vector` |
| val | [`CuspValuation`](../sig/MAGMA_MOD_FRM.md#val-cuspvaluation) | `ModForm.space * ModForm.form * Rational.t option -> Rational.t` |
| val | [`CuspWidth`](../sig/MAGMA_MOD_FRM.md#val-cuspwidth) | `int * Rational.t option -> int` |
| val | [`Cusps`](../sig/MAGMA_MOD_FRM.md#val-cusps) | `int -> Rational.t option list` |
| val | [`DegeneracyOperator`](../sig/MAGMA_MOD_FRM.md#val-degeneracyoperator) | `ModForm.form * int -> ModForm.form` |
| val | [`Delta`](../sig/MAGMA_MOD_FRM.md#val-delta) | `unit -> ModForm.form` |
| val | [`Describe`](../sig/MAGMA_MOD_FRM.md#val-describe) | `ModForm.form -> string` |
| val | [`Dimension`](../sig/MAGMA_MOD_FRM.md#val-dimension) | `params * ModForm.subspace_kind -> int` |
| val | [`EigenSearch`](../sig/MAGMA_MOD_FRM.md#val-eigensearch) | `params * (int * IntInf.int) list -> ModForm.form list` |
| val | [`EisensteinChi`](../sig/MAGMA_MOD_FRM.md#val-eisensteinchi) | `int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> ModForm.form` |
| val | [`EisensteinSeries`](../sig/MAGMA_MOD_FRM.md#val-eisensteinseries) | `int -> ModForm.form` |
| val | [`Embed`](../sig/MAGMA_MOD_FRM.md#val-embed) | `int -> ModForm.form * int option -> ComplexBall.t vector` |
| val | [`EtaQuotient`](../sig/MAGMA_MOD_FRM.md#val-etaquotient) | `(int * int) list -> ModForm.form` |
| val | [`Evaluate`](../sig/MAGMA_MOD_FRM.md#val-evaluate) | `int -> ModForm.space * ModForm.form * ComplexBall.t -> ComplexBall.t` |
| val | [`EvaluateSymbol`](../sig/MAGMA_MOD_FRM.md#val-evaluatesymbol) | `int -> ModForm.mf_symbol * Rational.t option * Rational.t option -> ComplexBall.t` |
| val | [`GaloisProjRep`](../sig/MAGMA_MOD_FRM.md#val-galoisprojrep) | `ModForm.space * ModForm.form -> IntPoly.t` |
| val | [`GaloisType`](../sig/MAGMA_MOD_FRM.md#val-galoistype) | `ModForm.space * ModForm.form -> string` |
| val | [`HalfIntegralWeightForms`](../sig/MAGMA_MOD_FRM.md#val-halfintegralweightforms) | `{cuspidal : bool, level4N : int, nebentypusOpt : (ZnStar.group * ZnStar.dchar) option, twoWeight : int} -> ModFormExt.half_space` |
| val | [`HalfWeightBasis`](../sig/MAGMA_MOD_FRM.md#val-halfweightbasis) | `ModFormExt.half_space -> ModForm.form list` |
| val | [`HalfWeightDimension`](../sig/MAGMA_MOD_FRM.md#val-halfweightdimension) | `ModFormExt.half_space -> int` |
| val | [`HasCM`](../sig/MAGMA_MOD_FRM.md#val-hascm) | `ModForm.form -> bool * IntInf.int option` |
| val | [`HeckeFields`](../sig/MAGMA_MOD_FRM.md#val-heckefields) | `ModForm.space -> IntPoly.t list` |
| val | [`HeckeMatrix`](../sig/MAGMA_MOD_FRM.md#val-heckematrix) | `ModForm.space * int -> RatMat.t` |
| val | [`HeckeOperator`](../sig/MAGMA_MOD_FRM.md#val-heckeoperator) | `ModForm.space * ModForm.form * int -> ModForm.form` |
| val | [`IsEqual`](../sig/MAGMA_MOD_FRM.md#val-isequal) | `ModForm.form * ModForm.form -> bool` |
| val | [`IsEtaQuotient`](../sig/MAGMA_MOD_FRM.md#val-isetaquotient) | `ModForm.form -> bool * (int * int) list option` |
| val | [`IsRegularCusp`](../sig/MAGMA_MOD_FRM.md#val-isregularcusp) | `params * Rational.t option -> bool` |
| val | [`JacobiTheta`](../sig/MAGMA_MOD_FRM.md#val-jacobitheta) | `unit -> ModForm.form` |
| val | [`KohnenBasisClassical`](../sig/MAGMA_MOD_FRM.md#val-kohnenbasisclassical) | `ModForm.space -> ModForm.form list` |
| val | [`KohnenBijection`](../sig/MAGMA_MOD_FRM.md#val-kohnenbijection) | `ModForm.space -> RatMat.t` |
| val | [`KohnenEigenBasisClassical`](../sig/MAGMA_MOD_FRM.md#val-kohneneigenbasisclassical) | `ModForm.space * ModForm.form list -> ModForm.form list` |
| val | [`KohnenPlusDimension`](../sig/MAGMA_MOD_FRM.md#val-kohnenplusdimension) | `{cuspidal : bool, level4N : int, twoWeight : int} -> int` |
| val | [`KohnenPlusSpace`](../sig/MAGMA_MOD_FRM.md#val-kohnenplusspace) | `ModFormExt.half_space -> ModForm.form list` |
| val | [`LSeriesSpec`](../sig/MAGMA_MOD_FRM.md#val-lseriesspec) | `ModForm.space * ModForm.form -> {an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`LinearCombination`](../sig/MAGMA_MOD_FRM.md#val-linearcombination) | `ModForm.form list * Rational.t list -> ModForm.form` |
| val | [`ManinPeriods`](../sig/MAGMA_MOD_FRM.md#val-maninperiods) | `int -> ModForm.mf_symbol -> ComplexBall.t * ComplexBall.t` |
| val | [`ModularForms`](../sig/MAGMA_MOD_FRM.md#val-modularforms) | `params * ModForm.subspace_kind -> ModForm.space` |
| val | [`ModularSymbolOfForm`](../sig/MAGMA_MOD_FRM.md#val-modularsymbolofform) | `ModForm.space * ModForm.form -> ModForm.mf_symbol` |
| val | [`Mul`](../sig/MAGMA_MOD_FRM.md#val-mul) | `ModForm.form * ModForm.form -> ModForm.form` |
| val | [`NewformFromEllipticCurve`](../sig/MAGMA_MOD_FRM.md#val-newformfromellipticcurve) | `Ell.curve_q -> ModForm.form` |
| val | [`Newforms`](../sig/MAGMA_MOD_FRM.md#val-newforms) | `ModForm.space -> ModForm.form list` |
| val | [`NumberOfCusps`](../sig/MAGMA_MOD_FRM.md#val-numberofcusps) | `int -> int` |
| val | [`Parameters`](../sig/MAGMA_MOD_FRM.md#val-parameters) | `ModForm.form -> params * IntPoly.t` |
| val | [`PeriodPolynomial`](../sig/MAGMA_MOD_FRM.md#val-periodpolynomial) | `int -> ModForm.mf_symbol * int option -> ComplexBall.t vector` |
| val | [`PeriodPolynomialBasis`](../sig/MAGMA_MOD_FRM.md#val-periodpolynomialbasis) | `int * int option -> RatPoly.t list` |
| val | [`PeterssonInnerProduct`](../sig/MAGMA_MOD_FRM.md#val-peterssoninnerproduct) | `int -> ModForm.mf_symbol * ModForm.mf_symbol -> ComplexBall.t` |
| val | [`Pow`](../sig/MAGMA_MOD_FRM.md#val-pow) | `ModForm.form * int -> ModForm.form` |
| val | [`Quotient`](../sig/MAGMA_MOD_FRM.md#val-quotient) | `ModForm.form * ModForm.form -> ModForm.form` |
| val | [`RankinCohenBracket`](../sig/MAGMA_MOD_FRM.md#val-rankincohenbracket) | `ModForm.form * ModForm.form * int -> ModForm.form` |
| val | [`Search`](../sig/MAGMA_MOD_FRM.md#val-search) | `params * int -> ModForm.form list` |
| val | [`SerreDerivative`](../sig/MAGMA_MOD_FRM.md#val-serrederivative) | `ModForm.form * int -> ModForm.form` |
| val | [`Shift`](../sig/MAGMA_MOD_FRM.md#val-shift) | `ModForm.form * int -> ModForm.form` |
| val | [`ShimuraCoefficients`](../sig/MAGMA_MOD_FRM.md#val-shimuracoefficients) | `ModForm.form * int * IntInf.int * int -> RatPoly.t vector` |
| val | [`ShimuraLift`](../sig/MAGMA_MOD_FRM.md#val-shimuralift) | `ModFormExt.half_space * ModForm.form * IntInf.int -> ModForm.space * ModForm.form` |
| val | [`ShimuraLiftClassical`](../sig/MAGMA_MOD_FRM.md#val-shimuraliftclassical) | `ModForm.space * ModForm.form * IntInf.int -> ModForm.space * ModForm.form` |
| val | [`SlashExpansion`](../sig/MAGMA_MOD_FRM.md#val-slashexpansion) | `ModForm.space * ModForm.form * {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} * int -> ComplexBall.t vector` |
| val | [`SpaceOf`](../sig/MAGMA_MOD_FRM.md#val-spaceof) | `params * ModForm.subspace_kind -> ModForm.space` |
| val | [`SplitSpace`](../sig/MAGMA_MOD_FRM.md#val-splitspace) | `ModForm.space * int option -> {fields : IntPoly.t list, forms : ModForm.form list}` |
| val | [`SturmBound`](../sig/MAGMA_MOD_FRM.md#val-sturmbound) | `params * ModForm.subspace_kind -> int` |
| val | [`TaylorExpansion`](../sig/MAGMA_MOD_FRM.md#val-taylorexpansion) | `int -> ModForm.form * ComplexBall.t * int -> ComplexBall.t vector` |
| val | [`ThetaDerivative`](../sig/MAGMA_MOD_FRM.md#val-thetaderivative) | `ModForm.form * int -> ModForm.form` |
| val | [`ThetaSeries`](../sig/MAGMA_MOD_FRM.md#val-thetaseries) | `(ZnStar.group * ZnStar.dchar) option -> ModForm.form` |
| val | [`ThetaSeriesFromGram`](../sig/MAGMA_MOD_FRM.md#val-thetaseriesfromgram) | `IntMat.t * IntPoly.t option -> ModForm.form` |
| val | [`ToCoset`](../sig/MAGMA_MOD_FRM.md#val-tocoset) | `int * {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} -> {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} * int` |
| val | [`ToNewforms`](../sig/MAGMA_MOD_FRM.md#val-tonewforms) | `ModForm.space * ModForm.form -> (int * ModForm.form) list` |
| val | [`TraceForm`](../sig/MAGMA_MOD_FRM.md#val-traceform) | `params -> ModForm.form` |
| val | [`Twist`](../sig/MAGMA_MOD_FRM.md#val-twist) | `ModForm.form * IntInf.int -> ModForm.form` |
| val | [`qExpansionCoefficients`](../sig/MAGMA_MOD_FRM.md#val-qexpansioncoefficients) | `ModForm.form * int * int option -> RatPoly.t vector` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform.sml; do not edit.</sub>
