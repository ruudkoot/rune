# structure Ell

[Elliptic &amp; Hyperelliptic Curves](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Ell**

|  |  |
| --- | --- |
| Signature | [`ELL`](../sig/ELL.md) |
| Status | required |
| Members | 108 |
| Tests | not listed |
| Source | [lib/math/curve/ell.sml](../../../../../lib/math/curve/ell.sml) |

## Synopsis

```sml
structure Ell :> ELL
```

## Members

What each means is on [`ELL`](../sig/ELL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`change`](../sig/ELL.md#type-change) | `{r : 'a, s : 'a, t : 'a, u : 'a}` |
| type | [`curve_c`](../sig/ELL.md#type-curve_c) | *a type of its own* |
| type | [`curve_ff`](../sig/ELL.md#type-curve_ff) | *a type of its own* |
| type | [`curve_nf`](../sig/ELL.md#type-curve_nf) | *a type of its own* |
| type | [`curve_padic`](../sig/ELL.md#type-curve_padic) | *a type of its own* |
| type | [`curve_q`](../sig/ELL.md#type-curve_q) | *a type of its own* |
| type | [`global_red`](../sig/ELL.md#type-global_red) | `{change : Rational.t change, conductor : IntInf.int, localReds : (IntInf.int * local_red) list, tamagawaProd : IntInf.int}` |
| type | [`isogeny_map`](../sig/ELL.md#type-isogeny_map) | `{degree : int, mapX : 'a RatFunc.rfrac, mapY : 'a vector * 'a vector * 'a vector * 'a vector, target : 'a weierstrass}` |
| type | [`local_red`](../sig/ELL.md#type-local_red) | `{change : Rational.t change, condExp : int, kodairaCode : string, tamagawa : int}` |
| datatype | [`point`](../sig/ELL.md#type-point) | `Inf` &#124; `Affine` |
| type | [`rank_ctx`](../sig/ELL.md#type-rank_ctx) | *a type of its own* |
| type | [`rank_result`](../sig/ELL.md#type-rank_result) | `{generators : Rational.t point list, lower : int, proven : bool, sha2Rank : int, upper : int}` |
| type | [`weierstrass`](../sig/ELL.md#type-weierstrass) | `{a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}` |
| val | [`addCtx`](../sig/ELL.md#val-addctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a point * 'a point -> 'a point` |
| val | [`ak`](../sig/ELL.md#val-ak) | `curve_q * IntInf.int -> IntInf.int` |
| val | [`an`](../sig/ELL.md#val-an) | `curve_q * int -> IntInf.int vector` |
| val | [`analyticRank`](../sig/ELL.md#val-analyticrank) | `int -> curve_q * RealBall.t option -> {rigor : MathError.rigor, value : {leadingDeriv : RealBall.t, rank : int}}` |
| val | [`ap`](../sig/ELL.md#val-ap) | `curve_q * IntInf.int -> IntInf.int` |
| val | [`bil`](../sig/ELL.md#val-bil) | `int -> curve_q * Rational.t point * Rational.t point -> RealBall.t` |
| val | [`bsd`](../sig/ELL.md#val-bsd) | `int -> curve_q -> RealBall.t` |
| val | [`cardFf`](../sig/ELL.md#val-cardff) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * curve_ff -> IntInf.int` |
| val | [`changeComposeCtx`](../sig/ELL.md#val-changecomposectx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change * 'a change -> 'a change` |
| val | [`changeCurveCtx`](../sig/ELL.md#val-changecurvectx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a change -> 'a weierstrass` |
| val | [`changeInvertCtx`](../sig/ELL.md#val-changeinvertctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change -> 'a change` |
| val | [`changePointCtx`](../sig/ELL.md#val-changepointctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a point * 'a change -> 'a point` |
| val | [`changePointInvCtx`](../sig/ELL.md#val-changepointinvctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a point * 'a change -> 'a point` |
| val | [`charPolyFf`](../sig/ELL.md#val-charpolyff) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * curve_ff -> IntPoly.t` |
| val | [`divPolCtx`](../sig/ELL.md#val-divpolctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * int -> 'a vector` |
| val | [`eisNum`](../sig/ELL.md#val-eisnum) | `int -> curve_c * int * bool -> ComplexBall.t` |
| val | [`ellJ`](../sig/ELL.md#val-ellj) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`eta`](../sig/ELL.md#val-eta) | `int -> curve_c -> ComplexBall.t * ComplexBall.t` |
| val | [`formalDiff`](../sig/ELL.md#val-formaldiff) | `curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`formalExp`](../sig/ELL.md#val-formalexp) | `curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`formalLog`](../sig/ELL.md#val-formallog) | `curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`formalPoint`](../sig/ELL.md#val-formalpoint) | `curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser` |
| val | [`formalW`](../sig/ELL.md#val-formalw) | `curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`fromEqn`](../sig/ELL.md#val-fromeqn) | `Rational.t vector * (Rational.t * Rational.t) option -> Rational.t weierstrass` |
| val | [`fromJCtx`](../sig/ELL.md#val-fromjctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a -> 'a weierstrass` |
| val | [`generators`](../sig/ELL.md#val-generators) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * curve_q -> Rational.t point list * RealBall.t` |
| val | [`globalRed`](../sig/ELL.md#val-globalred) | `curve_q -> global_red` |
| val | [`globalRedNf`](../sig/ELL.md#val-globalrednf) | `Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}` |
| val | [`groupFf`](../sig/ELL.md#val-groupff) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * curve_ff -> {gens : FiniteField.elt point list, group : {cyc : IntInf.int list, order : IntInf.int}}` |
| val | [`heegner`](../sig/ELL.md#val-heegner) | `int -> curve_q -> Rational.t point` |
| val | [`heegnerTwist`](../sig/ELL.md#val-heegnertwist) | `curve_q * IntInf.int option -> IntInf.int` |
| val | [`height`](../sig/ELL.md#val-height) | `int -> curve_q * Rational.t point -> RealBall.t` |
| val | [`heightMatrix`](../sig/ELL.md#val-heightmatrix) | `int -> curve_q * Rational.t point list -> BallLinAlg.real_mat` |
| val | [`initC`](../sig/ELL.md#val-initc) | `int -> ComplexBall.t weierstrass -> curve_c` |
| val | [`initFf`](../sig/ELL.md#val-initff) | `FiniteField.field * FiniteField.elt weierstrass -> curve_ff` |
| val | [`initNf`](../sig/ELL.md#val-initnf) | `Nf.t * Nf.elt weierstrass -> curve_nf` |
| val | [`initPadic`](../sig/ELL.md#val-initpadic) | `Padic.field * Padic.t weierstrass * int -> curve_padic` |
| val | [`initQ`](../sig/ELL.md#val-initq) | `{model : Rational.t weierstrass, prec : int} -> curve_q` |
| val | [`integralModel`](../sig/ELL.md#val-integralmodel) | `curve_q -> curve_q * Rational.t change` |
| val | [`invariantsCtx`](../sig/ELL.md#val-invariantsctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass -> {b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a}` |
| val | [`isCmQ`](../sig/ELL.md#val-iscmq) | `curve_q -> IntInf.int option` |
| val | [`isDivisible`](../sig/ELL.md#val-isdivisible) | `curve_q * Rational.t point * int -> Rational.t point option` |
| val | [`isIsomQ`](../sig/ELL.md#val-isisomq) | `curve_q * curve_q -> Rational.t change option` |
| val | [`isOnCurveCtx`](../sig/ELL.md#val-isoncurvectx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a point -> bool` |
| val | [`isSupersingularFf`](../sig/ELL.md#val-issupersingularff) | `curve_ff -> bool` |
| val | [`isogenyApplyCtx`](../sig/ELL.md#val-isogenyapplyctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a isogeny_map * 'a point -> 'a point` |
| val | [`isogenyCtx`](../sig/ELL.md#val-isogenyctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a vector -> 'a isogeny_map` |
| val | [`isomatQ`](../sig/ELL.md#val-isomatq) | `curve_q -> {curves : curve_q list, degrees : IntMat.t}` |
| val | [`isotreeQ`](../sig/ELL.md#val-isotreeq) | `curve_q -> {curves : curve_q list, edges : (int * int * int) list}` |
| val | [`l1`](../sig/ELL.md#val-l1) | `int -> curve_q * int -> {rigor : MathError.rigor, value : RealBall.t}` |
| val | [`lSeriesSpec`](../sig/ELL.md#val-lseriesspec) | `curve_q -> {an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`localRed`](../sig/ELL.md#val-localred) | `curve_q * IntInf.int -> local_red` |
| val | [`localRedNf`](../sig/ELL.md#val-localrednf) | `curve_nf * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> {condExp : int, kodairaCode : string, tamagawa : int}` |
| val | [`logFf`](../sig/ELL.md#val-logff) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int option -> IntInf.int option` |
| val | [`maninConstant`](../sig/ELL.md#val-maninconstant) | `curve_q -> IntInf.int` |
| val | [`minimalDisc`](../sig/ELL.md#val-minimaldisc) | `curve_q -> IntInf.int` |
| val | [`minimalModel`](../sig/ELL.md#val-minimalmodel) | `curve_q -> curve_q * Rational.t change` |
| val | [`minimalTwist`](../sig/ELL.md#val-minimaltwist) | `curve_q -> IntInf.int` |
| val | [`modDegree`](../sig/ELL.md#val-moddegree) | `int -> curve_q -> IntInf.int * RealBall.t` |
| val | [`modelQ`](../sig/ELL.md#val-modelq) | `curve_q -> Rational.t weierstrass` |
| val | [`modularEqn`](../sig/ELL.md#val-modulareqn) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * int -> IntPoly.t vector` |
| val | [`mulCtx`](../sig/ELL.md#val-mulctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a point * IntInf.int -> 'a point` |
| val | [`negCtx`](../sig/ELL.md#val-negctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a point -> 'a point` |
| val | [`nonSingularMultiple`](../sig/ELL.md#val-nonsingularmultiple) | `curve_q * Rational.t point * IntInf.int -> int` |
| val | [`orderQ`](../sig/ELL.md#val-orderq) | `curve_q * Rational.t point -> int option` |
| val | [`ordinateQ`](../sig/ELL.md#val-ordinateq) | `curve_q * Rational.t -> Rational.t list` |
| val | [`padicFrobenius`](../sig/ELL.md#val-padicfrobenius) | `curve_q * IntInf.int * int -> Padic.t vector vector` |
| val | [`padicHeight`](../sig/ELL.md#val-padicheight) | `curve_q * IntInf.int * int * Rational.t point -> Padic.t` |
| val | [`padicHeightMatrix`](../sig/ELL.md#val-padicheightmatrix) | `curve_q * IntInf.int * int * Rational.t point list -> Padic.t vector vector` |
| val | [`padicLog`](../sig/ELL.md#val-padiclog) | `curve_q * IntInf.int * int * Rational.t point -> Padic.t` |
| val | [`padicRegulator`](../sig/ELL.md#val-padicregulator) | `curve_q * IntInf.int * int * Rational.t point list -> Padic.t` |
| val | [`padicS2`](../sig/ELL.md#val-padics2) | `curve_q * IntInf.int * int -> Padic.t` |
| val | [`periods`](../sig/ELL.md#val-periods) | `int -> curve_c -> {area : RealBall.t, omega1 : ComplexBall.t, omega2 : ComplexBall.t}` |
| val | [`pointToZ`](../sig/ELL.md#val-pointtoz) | `int -> curve_c * ComplexBall.t point -> ComplexBall.t` |
| val | [`rank`](../sig/ELL.md#val-rank) | `rank_ctx * int * Rational.t point list -> rank_result` |
| val | [`rankInit`](../sig/ELL.md#val-rankinit) | `curve_q -> rank_ctx` |
| val | [`ratPoints`](../sig/ELL.md#val-ratpoints) | `curve_q * IntInf.int -> Rational.t point list` |
| val | [`rootNo`](../sig/ELL.md#val-rootno) | `curve_q * IntInf.int option -> int` |
| val | [`saturation`](../sig/ELL.md#val-saturation) | `curve_q * Rational.t point list * int -> Rational.t point list * IntInf.int` |
| val | [`sigma`](../sig/ELL.md#val-sigma) | `int -> curve_c * ComplexBall.t -> ComplexBall.t` |
| val | [`subCtx`](../sig/ELL.md#val-subctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a point * 'a point -> 'a point` |
| val | [`supersingularJ`](../sig/ELL.md#val-supersingularj) | `IntInf.int -> FiniteField.field * FiniteField.elt` |
| val | [`tamagawa`](../sig/ELL.md#val-tamagawa) | `curve_q * IntInf.int option -> IntInf.int` |
| val | [`taniyama`](../sig/ELL.md#val-taniyama) | `curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser` |
| val | [`tatePairingFf`](../sig/ELL.md#val-tatepairingff) | `curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int -> FiniteField.elt` |
| val | [`torsNf`](../sig/ELL.md#val-torsnf) | `curve_nf -> {gens : Nf.elt point list, group : {cyc : IntInf.int list, order : IntInf.int}}` |
| val | [`torsQ`](../sig/ELL.md#val-torsq) | `curve_q -> {gens : Rational.t point list, group : {cyc : IntInf.int list, order : IntInf.int}}` |
| val | [`traceFf`](../sig/ELL.md#val-traceff) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * curve_ff -> IntInf.int` |
| val | [`twist`](../sig/ELL.md#val-twist) | `curve_q * IntInf.int -> curve_q` |
| val | [`twoCover`](../sig/ELL.md#val-twocover) | `curve_q * IntPoly.t -> Rational.t point option` |
| val | [`weilPairingCtx`](../sig/ELL.md#val-weilpairingctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a point * 'a point * IntInf.int -> 'a` |
| val | [`wp`](../sig/ELL.md#val-wp) | `int -> curve_c * ComplexBall.t -> ComplexBall.t * ComplexBall.t` |
| val | [`xnCtx`](../sig/ELL.md#val-xnctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * int -> 'a vector * 'a vector` |
| val | [`zToPoint`](../sig/ELL.md#val-ztopoint) | `int -> curve_c * ComplexBall.t -> ComplexBall.t point` |
| val | [`zeta`](../sig/ELL.md#val-zeta) | `int -> curve_c * ComplexBall.t -> ComplexBall.t` |

---

<sub>Generated by runedoc from lib/math/curve/ell.sml; do not edit.</sub>
