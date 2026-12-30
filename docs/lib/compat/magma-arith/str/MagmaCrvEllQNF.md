# structure MagmaCrvEllQNF

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvEllQNF**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_ELL_QNF`](../sig/MAGMA_CRV_ELL_QNF.md) |
| Status | required |
| Members | 98 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

## Synopsis

```sml
structure MagmaCrvEllQNF :> MAGMA_CRV_ELL_QNF where type curve_q = Ell.curve_q and type curve_nf = Ell.curve_nf and type rank_ctx = Ell.rank_ctx
```

Magma V2.30 typed Elliptic Curves over `Q` and Number Fields compatibility facade (`H133`).

## Members

What each means is on [`MAGMA_CRV_ELL_QNF`](../sig/MAGMA_CRV_ELL_QNF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`binary_quartic`](../sig/MAGMA_CRV_ELL_QNF.md#type-binary_quartic) | `{a : Rational.t, b : Rational.t, c : Rational.t, d : Rational.t, e : Rational.t}` |
| type | [`cassels_tate_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-cassels_tate_result) | `{adjustedRankUpper : int, generators : IntInf.int list, matrix : IntMat.t, pairingRank : int, sha2LowerDim : int}` |
| type | [`curve_nf`](../sig/MAGMA_CRV_ELL_QNF.md#type-curve_nf) | `Ell.curve_nf` |
| type | [`curve_q`](../sig/MAGMA_CRV_ELL_QNF.md#type-curve_q) | `Ell.curve_q` |
| type | [`db_entry`](../sig/MAGMA_CRV_ELL_QNF.md#type-db_entry) | `{conductor : int, curveNum : int, generators : Rational.t Ell.point list, isoClass : string, model : {a1 : Rational.t, a2 : Rational.t, a3 : Rational.t, a4 : Rational.t, a6 : Rational.t}, name : string}` |
| type | [`eight_descent_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-eight_descent_result) | `{proven : bool, rankUpper : int, selmer8Bound : int, sha4LowerDim : int}` |
| type | [`ell_hook`](../sig/MAGMA_CRV_ELL_QNF.md#type-ell_hook) | `int -> {generators : (Rational.t * Rational.t) list, model : Rational.t list, name : string} list option` |
| type | [`four_descent_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-four_descent_result) | `{coverings : quadric_intersection list, obstructedCount : int, pointsFound : Rational.t Ell.point list, rankUpper : int, selmer4Dim : int}` |
| type | [`global_red`](../sig/MAGMA_CRV_ELL_QNF.md#type-global_red) | `{change : {r : Rational.t, s : Rational.t, t : Rational.t, u : Rational.t}, conductor : IntInf.int, localReds : (IntInf.int * local_red) list, tamagawaProd : IntInf.int}` |
| type | [`integral_points_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-integral_points_result) | `{coeffBound : IntInf.int, generators : Rational.t Ell.point list, points : Rational.t Ell.point list, proven : bool}` |
| type | [`lmfdb_entry`](../sig/MAGMA_CRV_ELL_QNF.md#type-lmfdb_entry) | `{conductor : IntInf.int, generators : Rational.t Ell.point list, label : string, model : {a1 : Rational.t, a2 : Rational.t, a3 : Rational.t, a4 : Rational.t, a6 : Rational.t}, rank : int, shaOrder : int}` |
| type | [`lmfdb_hook`](../sig/MAGMA_CRV_ELL_QNF.md#type-lmfdb_hook) | `string -> lmfdb_entry option` |
| type | [`local_red`](../sig/MAGMA_CRV_ELL_QNF.md#type-local_red) | `{change : {r : Rational.t, s : Rational.t, t : Rational.t, u : Rational.t}, condExp : int, kodairaCode : string, tamagawa : int}` |
| type | [`quadric_intersection`](../sig/MAGMA_CRV_ELL_QNF.md#type-quadric_intersection) | `{q1 : RatMat.t, q2 : RatMat.t}` |
| type | [`rank_ctx`](../sig/MAGMA_CRV_ELL_QNF.md#type-rank_ctx) | `Ell.rank_ctx` |
| type | [`rank_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-rank_result) | `{generators : Rational.t Ell.point list, lower : int, proven : bool, sha2Rank : int, upper : int}` |
| type | [`saturation_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-saturation_result) | `{boundUsed : int, generators : Rational.t Ell.point list, index : IntInf.int, regulator : RealBall.t}` |
| type | [`ternary_cubic`](../sig/MAGMA_CRV_ELL_QNF.md#type-ternary_cubic) | `{a : Rational.t, a2 : Rational.t, a3 : Rational.t, b : Rational.t, b1 : Rational.t, b3 : Rational.t, c : Rational.t, c1 : Rational.t, c2 : Rational.t, m : Rational.t}` |
| type | [`three_descent_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-three_descent_result) | `{coverings : ternary_cubic list, hasThreeIsogeny : bool, pointsFound : Rational.t Ell.point list, rankUpper : int, selmer3Dim : int, threeTorsionDim : int}` |
| type | [`two_descent_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-two_descent_result) | `{coverings : binary_quartic list, hasTwoTorsion : bool, pointsFound : Rational.t Ell.point list, rankUpper : int, selmer2Dim : int, selmerElements : IntInf.int list, twoTorsionDim : int}` |
| type | [`two_isogeny_result`](../sig/MAGMA_CRV_ELL_QNF.md#type-two_isogeny_result) | `{coveringsPhi : binary_quartic list, coveringsPhiHat : binary_quartic list, dualCurve : Ell.curve_q, pointsFound : Rational.t Ell.point list, rankUpper : int, selmerPhi : IntInf.int list, selmerPhiHat : IntInf.int list}` |
| val | [`AnalyticRank`](../sig/MAGMA_CRV_ELL_QNF.md#val-analyticrank) | `int -> Ell.curve_q * RealBall.t option -> {rigor : MathError.rigor, value : {leadingDeriv : RealBall.t, rank : int}}` |
| val | [`BSDConstant`](../sig/MAGMA_CRV_ELL_QNF.md#val-bsdconstant) | `int -> Ell.curve_q -> RealBall.t` |
| val | [`CasselsTateMatrix`](../sig/MAGMA_CRV_ELL_QNF.md#val-casselstatematrix) | `Ell.curve_q -> cassels_tate_result` |
| val | [`CasselsTatePairing`](../sig/MAGMA_CRV_ELL_QNF.md#val-casselstatepairing) | `Ell.curve_q * IntInf.int * IntInf.int -> int` |
| val | [`ConductorInformation`](../sig/MAGMA_CRV_ELL_QNF.md#val-conductorinformation) | `Ell.curve_q -> global_red` |
| val | [`CremonaReference`](../sig/MAGMA_CRV_ELL_QNF.md#val-cremonareference) | `ell_hook option * Ell.curve_q -> (db_entry * {r : Rational.t, s : Rational.t, t : Rational.t, u : Rational.t}) option` |
| val | [`EightDescent`](../sig/MAGMA_CRV_ELL_QNF.md#val-eightdescent) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * Ell.curve_q -> (eight_descent_result, int) MathError.decision` |
| val | [`EllipticCurveFromEquation`](../sig/MAGMA_CRV_ELL_QNF.md#val-ellipticcurvefromequation) | `Rational.t vector * (Rational.t * Rational.t) option -> {a1 : Rational.t, a2 : Rational.t, a3 : Rational.t, a4 : Rational.t, a6 : Rational.t}` |
| val | [`EllipticCurveNf`](../sig/MAGMA_CRV_ELL_QNF.md#val-ellipticcurvenf) | `Nf.t * {a1 : Nf.elt, a2 : Nf.elt, a3 : Nf.elt, a4 : Nf.elt, a6 : Nf.elt} -> Ell.curve_nf` |
| val | [`EllipticCurveQ`](../sig/MAGMA_CRV_ELL_QNF.md#val-ellipticcurveq) | `{model : {a1 : Rational.t, a2 : Rational.t, a3 : Rational.t, a4 : Rational.t, a6 : Rational.t}, prec : int} -> Ell.curve_q` |
| val | [`EvalBinaryQuartic`](../sig/MAGMA_CRV_ELL_QNF.md#val-evalbinaryquartic) | `binary_quartic * Rational.t * Rational.t -> Rational.t` |
| val | [`EvalTernaryCubic`](../sig/MAGMA_CRV_ELL_QNF.md#val-evalternarycubic) | `ternary_cubic * Rational.t * Rational.t * Rational.t -> Rational.t` |
| val | [`ForEllipticCurves`](../sig/MAGMA_CRV_ELL_QNF.md#val-forellipticcurves) | `ell_hook option * int * int * bool -> db_entry MathIter.stream` |
| val | [`FormalDifferential`](../sig/MAGMA_CRV_ELL_QNF.md#val-formaldifferential) | `Ell.curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`FormalExp`](../sig/MAGMA_CRV_ELL_QNF.md#val-formalexp) | `Ell.curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`FormalLog`](../sig/MAGMA_CRV_ELL_QNF.md#val-formallog) | `Ell.curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`FormalPoint`](../sig/MAGMA_CRV_ELL_QNF.md#val-formalpoint) | `Ell.curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser` |
| val | [`FormalW`](../sig/MAGMA_CRV_ELL_QNF.md#val-formalw) | `Ell.curve_q * int -> Rational.t PowerSeries.ser` |
| val | [`FormatCremonaLabel`](../sig/MAGMA_CRV_ELL_QNF.md#val-formatcremonalabel) | `{conductor : int, curveNum : int, isoClass : int} -> string` |
| val | [`FourDescent`](../sig/MAGMA_CRV_ELL_QNF.md#val-fourdescent) | `Ell.curve_q -> four_descent_result` |
| val | [`Generators`](../sig/MAGMA_CRV_ELL_QNF.md#val-generators) | `ell_hook option * Ell.curve_q -> Rational.t Ell.point list * RealBall.t` |
| val | [`GlobalReductionNf`](../sig/MAGMA_CRV_ELL_QNF.md#val-globalreductionnf) | `Bnf.t * Ell.curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}` |
| val | [`HasComplexMultiplication`](../sig/MAGMA_CRV_ELL_QNF.md#val-hascomplexmultiplication) | `Ell.curve_q -> bool * IntInf.int option` |
| val | [`HeegnerDiscriminant`](../sig/MAGMA_CRV_ELL_QNF.md#val-heegnerdiscriminant) | `Ell.curve_q * IntInf.int option -> IntInf.int` |
| val | [`HeegnerPoint`](../sig/MAGMA_CRV_ELL_QNF.md#val-heegnerpoint) | `int * Ell.curve_q -> Rational.t Ell.point option` |
| val | [`HeegnerPointDirect`](../sig/MAGMA_CRV_ELL_QNF.md#val-heegnerpointdirect) | `int -> Ell.curve_q -> Rational.t Ell.point` |
| val | [`Height`](../sig/MAGMA_CRV_ELL_QNF.md#val-height) | `int -> Ell.curve_q * Rational.t Ell.point -> RealBall.t` |
| val | [`HeightPairing`](../sig/MAGMA_CRV_ELL_QNF.md#val-heightpairing) | `int -> Ell.curve_q * Rational.t Ell.point * Rational.t Ell.point -> RealBall.t` |
| val | [`HeightPairingMatrix`](../sig/MAGMA_CRV_ELL_QNF.md#val-heightpairingmatrix) | `int -> Ell.curve_q * Rational.t Ell.point list -> BallLinAlg.real_mat` |
| val | [`IntegralModel`](../sig/MAGMA_CRV_ELL_QNF.md#val-integralmodel) | `Ell.curve_q -> Ell.curve_q * {r : Rational.t, s : Rational.t, t : Rational.t, u : Rational.t}` |
| val | [`IntegralPoints`](../sig/MAGMA_CRV_ELL_QNF.md#val-integralpoints) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * Ell.curve_q * Rational.t Ell.point list option -> (integral_points_result, Rational.t Ell.point list) MathError.decision` |
| val | [`IsDivisible`](../sig/MAGMA_CRV_ELL_QNF.md#val-isdivisible) | `Ell.curve_q * Rational.t Ell.point * int -> Rational.t Ell.point option` |
| val | [`IsIsomorphic`](../sig/MAGMA_CRV_ELL_QNF.md#val-isisomorphic) | `Ell.curve_q * Ell.curve_q -> bool * {r : Rational.t, s : Rational.t, t : Rational.t, u : Rational.t} option` |
| val | [`IsLocallySolvableQuartic`](../sig/MAGMA_CRV_ELL_QNF.md#val-islocallysolvablequartic) | `binary_quartic -> bool` |
| val | [`IsogenyClass`](../sig/MAGMA_CRV_ELL_QNF.md#val-isogenyclass) | `Ell.curve_q -> {curves : Ell.curve_q list, degrees : IntMat.t}` |
| val | [`IsogenyTree`](../sig/MAGMA_CRV_ELL_QNF.md#val-isogenytree) | `Ell.curve_q -> {curves : Ell.curve_q list, edges : (int * int * int) list}` |
| val | [`LSeriesCoefficient`](../sig/MAGMA_CRV_ELL_QNF.md#val-lseriescoefficient) | `Ell.curve_q * IntInf.int -> IntInf.int` |
| val | [`LSeriesCoefficients`](../sig/MAGMA_CRV_ELL_QNF.md#val-lseriescoefficients) | `Ell.curve_q * int -> IntInf.int vector` |
| val | [`LSeriesSpec`](../sig/MAGMA_CRV_ELL_QNF.md#val-lseriesspec) | `Ell.curve_q -> {an : int -> int -> ComplexBall.t vector, conductor : RealBall.t, dualAn : (int -> int -> ComplexBall.t vector) option, gammaShifts : ComplexBall.t list, poles : {pole : ComplexBall.t, principalPart : ComplexBall.t list} list, rootNumber : ComplexBall.t option, weight : int}` |
| val | [`LValueAtOne`](../sig/MAGMA_CRV_ELL_QNF.md#val-lvalueatone) | `int -> Ell.curve_q * int -> {rigor : MathError.rigor, value : RealBall.t}` |
| val | [`LocalInformation`](../sig/MAGMA_CRV_ELL_QNF.md#val-localinformation) | `Ell.curve_q * IntInf.int -> local_red` |
| val | [`LocalInformationNf`](../sig/MAGMA_CRV_ELL_QNF.md#val-localinformationnf) | `Ell.curve_nf * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> {condExp : int, kodairaCode : string, tamagawa : int}` |
| val | [`LookupCurve`](../sig/MAGMA_CRV_ELL_QNF.md#val-lookupcurve) | `lmfdb_hook option * string -> lmfdb_entry option` |
| val | [`ManinConstant`](../sig/MAGMA_CRV_ELL_QNF.md#val-maninconstant) | `Ell.curve_q -> IntInf.int` |
| val | [`MinimalDiscriminant`](../sig/MAGMA_CRV_ELL_QNF.md#val-minimaldiscriminant) | `Ell.curve_q -> IntInf.int` |
| val | [`MinimalModel`](../sig/MAGMA_CRV_ELL_QNF.md#val-minimalmodel) | `Ell.curve_q -> Ell.curve_q * {r : Rational.t, s : Rational.t, t : Rational.t, u : Rational.t}` |
| val | [`MinimalTwist`](../sig/MAGMA_CRV_ELL_QNF.md#val-minimaltwist) | `Ell.curve_q -> IntInf.int` |
| val | [`ModularDegree`](../sig/MAGMA_CRV_ELL_QNF.md#val-modulardegree) | `int -> Ell.curve_q -> IntInf.int * RealBall.t` |
| val | [`ModularParametrization`](../sig/MAGMA_CRV_ELL_QNF.md#val-modularparametrization) | `Ell.curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser` |
| val | [`MordellWeilRank`](../sig/MAGMA_CRV_ELL_QNF.md#val-mordellweilrank) | `Ell.rank_ctx * int * Rational.t Ell.point list -> rank_result` |
| val | [`NonSingularMultiple`](../sig/MAGMA_CRV_ELL_QNF.md#val-nonsingularmultiple) | `Ell.curve_q * Rational.t Ell.point * IntInf.int -> int` |
| val | [`Ordinate`](../sig/MAGMA_CRV_ELL_QNF.md#val-ordinate) | `Ell.curve_q * Rational.t -> Rational.t list` |
| val | [`PadicFrobenius`](../sig/MAGMA_CRV_ELL_QNF.md#val-padicfrobenius) | `Ell.curve_q * IntInf.int * int -> Padic.t vector vector` |
| val | [`PadicHeight`](../sig/MAGMA_CRV_ELL_QNF.md#val-padicheight) | `Ell.curve_q * IntInf.int * int * Rational.t Ell.point -> Padic.t` |
| val | [`PadicHeightMatrix`](../sig/MAGMA_CRV_ELL_QNF.md#val-padicheightmatrix) | `Ell.curve_q * IntInf.int * int * Rational.t Ell.point list -> Padic.t vector vector` |
| val | [`PadicLog`](../sig/MAGMA_CRV_ELL_QNF.md#val-padiclog) | `Ell.curve_q * IntInf.int * int * Rational.t Ell.point -> Padic.t` |
| val | [`PadicRegulator`](../sig/MAGMA_CRV_ELL_QNF.md#val-padicregulator) | `Ell.curve_q * IntInf.int * int * Rational.t Ell.point list -> Padic.t` |
| val | [`PadicS2`](../sig/MAGMA_CRV_ELL_QNF.md#val-padics2) | `Ell.curve_q * IntInf.int * int -> Padic.t` |
| val | [`ParseCremonaLabel`](../sig/MAGMA_CRV_ELL_QNF.md#val-parsecremonalabel) | `string -> {conductor : int, curveNum : int, isoClass : int}` |
| val | [`PointOrder`](../sig/MAGMA_CRV_ELL_QNF.md#val-pointorder) | `Ell.curve_q * Rational.t Ell.point -> int option` |
| val | [`QuadraticTwist`](../sig/MAGMA_CRV_ELL_QNF.md#val-quadratictwist) | `Ell.curve_q * IntInf.int -> Ell.curve_q` |
| val | [`RankInit`](../sig/MAGMA_CRV_ELL_QNF.md#val-rankinit) | `Ell.curve_q -> Ell.rank_ctx` |
| val | [`RationalPoints`](../sig/MAGMA_CRV_ELL_QNF.md#val-rationalpoints) | `Ell.curve_q * IntInf.int -> Rational.t Ell.point list` |
| val | [`RootNumber`](../sig/MAGMA_CRV_ELL_QNF.md#val-rootnumber) | `Ell.curve_q * IntInf.int option -> int` |
| val | [`SIntegralPoints`](../sig/MAGMA_CRV_ELL_QNF.md#val-sintegralpoints) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * Ell.curve_q * IntInf.int list * Rational.t Ell.point list option -> (integral_points_result, Rational.t Ell.point list) MathError.decision` |
| val | [`Saturation`](../sig/MAGMA_CRV_ELL_QNF.md#val-saturation) | `Ell.curve_q * Rational.t Ell.point list * int -> saturation_result` |
| val | [`SearchByConductor`](../sig/MAGMA_CRV_ELL_QNF.md#val-searchbyconductor) | `ell_hook option * int -> db_entry list` |
| val | [`SearchByName`](../sig/MAGMA_CRV_ELL_QNF.md#val-searchbyname) | `ell_hook option * string -> db_entry list` |
| val | [`TamagawaNumber`](../sig/MAGMA_CRV_ELL_QNF.md#val-tamagawanumber) | `Ell.curve_q * IntInf.int option -> IntInf.int` |
| val | [`ThreeDescent`](../sig/MAGMA_CRV_ELL_QNF.md#val-threedescent) | `Ell.curve_q -> three_descent_result` |
| val | [`TorsionSubgroup`](../sig/MAGMA_CRV_ELL_QNF.md#val-torsionsubgroup) | `Ell.curve_q -> {gens : Rational.t Ell.point list, group : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`TorsionSubgroupNf`](../sig/MAGMA_CRV_ELL_QNF.md#val-torsionsubgroupnf) | `Ell.curve_nf -> {gens : Nf.elt Ell.point list, group : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`TraceOfFrobenius`](../sig/MAGMA_CRV_ELL_QNF.md#val-traceoffrobenius) | `Ell.curve_q * IntInf.int -> IntInf.int` |
| val | [`TwoCoverPoint`](../sig/MAGMA_CRV_ELL_QNF.md#val-twocoverpoint) | `Ell.curve_q * IntPoly.t -> Rational.t Ell.point option` |
| val | [`TwoDescent`](../sig/MAGMA_CRV_ELL_QNF.md#val-twodescent) | `Ell.curve_q -> two_descent_result` |
| val | [`TwoIsogenyDescent`](../sig/MAGMA_CRV_ELL_QNF.md#val-twoisogenydescent) | `Ell.curve_q -> two_isogeny_result option` |
| val | [`WeierstrassModel`](../sig/MAGMA_CRV_ELL_QNF.md#val-weierstrassmodel) | `Ell.curve_q -> {a1 : Rational.t, a2 : Rational.t, a3 : Rational.t, a4 : Rational.t, a6 : Rational.t}` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell.sml; do not edit.</sub>
