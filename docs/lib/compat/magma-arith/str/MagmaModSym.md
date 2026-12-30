# structure MagmaModSym

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModSym**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_SYM`](../sig/MAGMA_MOD_SYM.md) |
| Status | required |
| Members | 61 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

## Synopsis

```sml
structure MagmaModSym :> MAGMA_MOD_SYM where type space = ModSym.space and type subspace = ModSym.subspace and type sym = ModSym.sym and type oms_classic = ModSym.oms and type padic_ctx = ModSym.padic_ctx and type padic_moments = ModSym.padic_moments and type dist = ModFormExt.dist and type oms_space = ModFormExt.oms_space and type oms = ModFormExt.oms
```

Magma V2.30 typed Modular Symbols compatibility facade (`H145`).

## Members

What each means is on [`MAGMA_MOD_SYM`](../sig/MAGMA_MOD_SYM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dist`](../sig/MAGMA_MOD_SYM.md#type-dist) | `ModFormExt.dist` |
| type | [`farey_poly`](../sig/MAGMA_MOD_SYM.md#type-farey_poly) | `{cusps : Rational.t option vector, gens : {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} vector, pairing : int vector}` |
| type | [`oms`](../sig/MAGMA_MOD_SYM.md#type-oms) | `ModFormExt.oms` |
| type | [`oms_classic`](../sig/MAGMA_MOD_SYM.md#type-oms_classic) | `ModSym.oms` |
| type | [`oms_space`](../sig/MAGMA_MOD_SYM.md#type-oms_space) | `ModFormExt.oms_space` |
| type | [`padic_ctx`](../sig/MAGMA_MOD_SYM.md#type-padic_ctx) | `ModSym.padic_ctx` |
| type | [`padic_moments`](../sig/MAGMA_MOD_SYM.md#type-padic_moments) | `ModSym.padic_moments` |
| type | [`space`](../sig/MAGMA_MOD_SYM.md#type-space) | `ModSym.space` |
| type | [`subspace`](../sig/MAGMA_MOD_SYM.md#type-subspace) | `ModSym.subspace` |
| type | [`sym`](../sig/MAGMA_MOD_SYM.md#type-sym) | `ModSym.sym` |
| val | [`AtkinLehnerOperator`](../sig/MAGMA_MOD_SYM.md#val-atkinlehneroperator) | `ModSym.space * int * ModSym.subspace option -> RatMat.t` |
| val | [`Cosets`](../sig/MAGMA_MOD_SYM.md#val-cosets) | `ModSym.space -> {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} vector` |
| val | [`CuspidalSubspace`](../sig/MAGMA_MOD_SYM.md#val-cuspidalsubspace) | `ModSym.space -> ModSym.subspace` |
| val | [`Decomposition`](../sig/MAGMA_MOD_SYM.md#val-decomposition) | `ModSym.space * ModSym.subspace option * int option -> ModSym.subspace list` |
| val | [`Dimension`](../sig/MAGMA_MOD_SYM.md#val-dimension) | `ModSym.space -> int` |
| val | [`DistributionAct`](../sig/MAGMA_MOD_SYM.md#val-distributionact) | `ModFormExt.dist * {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} -> ModFormExt.dist` |
| val | [`DistributionAdd`](../sig/MAGMA_MOD_SYM.md#val-distributionadd) | `ModFormExt.dist * ModFormExt.dist -> ModFormExt.dist` |
| val | [`DistributionFromMoments`](../sig/MAGMA_MOD_SYM.md#val-distributionfrommoments) | `{moments : IntInf.int vector, prec : int, prime : IntInf.int, weight : int} -> ModFormExt.dist` |
| val | [`DistributionMoments`](../sig/MAGMA_MOD_SYM.md#val-distributionmoments) | `ModFormExt.dist -> IntInf.int vector` |
| val | [`DistributionScale`](../sig/MAGMA_MOD_SYM.md#val-distributionscale) | `IntInf.int * ModFormExt.dist -> ModFormExt.dist` |
| val | [`DistributionSpecialize`](../sig/MAGMA_MOD_SYM.md#val-distributionspecialize) | `ModFormExt.dist -> IntInf.int vector` |
| val | [`EisensteinSubspace`](../sig/MAGMA_MOD_SYM.md#val-eisensteinsubspace) | `ModSym.space -> ModSym.subspace` |
| val | [`EllipticPadicBSD`](../sig/MAGMA_MOD_SYM.md#val-ellipticpadicbsd) | `Ell.curve_q * IntInf.int * int * IntInf.int option -> {leadingTerm : Padic.t, rank : int}` |
| val | [`EllipticPadicL`](../sig/MAGMA_MOD_SYM.md#val-ellipticpadicl) | `Ell.curve_q * IntInf.int * int * int * IntInf.int option -> Padic.t` |
| val | [`EllipticPadicLambdaMu`](../sig/MAGMA_MOD_SYM.md#val-ellipticpadiclambdamu) | `Ell.curve_q * IntInf.int * IntInf.int option -> int * int` |
| val | [`EllipticWeilCurve`](../sig/MAGMA_MOD_SYM.md#val-ellipticweilcurve) | `Ell.curve_q -> {classCurves : Ell.curve_q list, periods : ComplexBall.t list, strongWeil : Ell.curve_q}` |
| val | [`EvalOverconvergentClassic`](../sig/MAGMA_MOD_SYM.md#val-evaloverconvergentclassic) | `ModSym.padic_ctx * ModSym.oms * (Rational.t option * Rational.t option) -> Padic.t vector` |
| val | [`Evaluate`](../sig/MAGMA_MOD_SYM.md#val-evaluate) | `ModSym.space * ModSym.sym * (Rational.t option * Rational.t option) option -> RatPoly.t` |
| val | [`EvaluateOverconvergent`](../sig/MAGMA_MOD_SYM.md#val-evaluateoverconvergent) | `ModFormExt.oms_space * ModFormExt.oms * (Rational.t option * Rational.t option) -> ModFormExt.dist` |
| val | [`FareySymbol`](../sig/MAGMA_MOD_SYM.md#val-fareysymbol) | `int -> farey_poly` |
| val | [`FromCusp`](../sig/MAGMA_MOD_SYM.md#val-fromcusp) | `ModSym.space * Rational.t option -> ModSym.sym` |
| val | [`FromEllipticCurve`](../sig/MAGMA_MOD_SYM.md#val-fromellipticcurve) | `Ell.curve_q * int -> ModSym.space * ModSym.sym` |
| val | [`FromHecke`](../sig/MAGMA_MOD_SYM.md#val-fromhecke) | `ModSym.space * (int * IntPoly.t) list -> ModSym.subspace` |
| val | [`FundamentalPolygon`](../sig/MAGMA_MOD_SYM.md#val-fundamentalpolygon) | `int -> farey_poly` |
| val | [`HeckeOperator`](../sig/MAGMA_MOD_SYM.md#val-heckeoperator) | `ModSym.space * int * ModSym.subspace option -> RatMat.t` |
| val | [`IntegralLattice`](../sig/MAGMA_MOD_SYM.md#val-integrallattice) | `ModSym.space * ModSym.subspace -> IntMat.t` |
| val | [`IntersectionPairing`](../sig/MAGMA_MOD_SYM.md#val-intersectionpairing) | `ModSym.space * ModSym.subspace option -> IntMat.t` |
| val | [`IsModularSymbol`](../sig/MAGMA_MOD_SYM.md#val-ismodularsymbol) | `ModSym.space * ModSym.sym -> bool` |
| val | [`IsUpEigensymbol`](../sig/MAGMA_MOD_SYM.md#val-isupeigensymbol) | `ModFormExt.oms_space * ModFormExt.oms * Padic.t -> bool` |
| val | [`Level`](../sig/MAGMA_MOD_SYM.md#val-level) | `ModSym.space -> int` |
| val | [`LiftClassicalEigensymbol`](../sig/MAGMA_MOD_SYM.md#val-liftclassicaleigensymbol) | `ModFormExt.oms_space * ModSym.sym -> {slope : int, symbol : ModFormExt.oms, upEigenvalue : Padic.t}` |
| val | [`ModularDegree`](../sig/MAGMA_MOD_SYM.md#val-modulardegree) | `ModSym.space * ModSym.subspace -> IntInf.int` |
| val | [`ModularSymbols`](../sig/MAGMA_MOD_SYM.md#val-modularsymbols) | `{level : int, sign : int, weight : int} -> ModSym.space` |
| val | [`NewSubspace`](../sig/MAGMA_MOD_SYM.md#val-newsubspace) | `ModSym.space -> ModSym.subspace` |
| val | [`OverconvergentModularSymbols`](../sig/MAGMA_MOD_SYM.md#val-overconvergentmodularsymbols) | `{level : int, prec : int, prime : IntInf.int, weight : int} -> ModFormExt.oms_space` |
| val | [`PadicInit`](../sig/MAGMA_MOD_SYM.md#val-padicinit) | `ModSym.space * IntInf.int * int * int option -> ModSym.padic_ctx` |
| val | [`PadicLSeries`](../sig/MAGMA_MOD_SYM.md#val-padiclseries) | `ModSym.padic_moments * int -> Padic.t PowerSeries.ser` |
| val | [`PadicLValue`](../sig/MAGMA_MOD_SYM.md#val-padiclvalue) | `ModSym.padic_moments * int option * int -> Padic.t` |
| val | [`PadicMoments`](../sig/MAGMA_MOD_SYM.md#val-padicmoments) | `ModSym.padic_ctx * ModSym.sym * IntInf.int option -> ModSym.padic_moments` |
| val | [`PathGenerators`](../sig/MAGMA_MOD_SYM.md#val-pathgenerators) | `ModSym.space -> {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} vector * IntMat.t` |
| val | [`PathLog`](../sig/MAGMA_MOD_SYM.md#val-pathlog) | `ModSym.space * {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} -> int list` |
| val | [`PeterssonPairing`](../sig/MAGMA_MOD_SYM.md#val-peterssonpairing) | `ModSym.space * ModSym.sym * ModSym.sym -> Rational.t` |
| val | [`Sign`](../sig/MAGMA_MOD_SYM.md#val-sign) | `ModSym.space -> int` |
| val | [`StarInvolution`](../sig/MAGMA_MOD_SYM.md#val-starinvolution) | `ModSym.space * ModSym.subspace option -> RatMat.t` |
| val | [`ToOverconvergentClassic`](../sig/MAGMA_MOD_SYM.md#val-tooverconvergentclassic) | `ModSym.padic_ctx * ModSym.sym -> ModSym.oms` |
| val | [`UpOperator`](../sig/MAGMA_MOD_SYM.md#val-upoperator) | `ModFormExt.oms_space * ModFormExt.oms -> ModFormExt.oms` |
| val | [`Weight`](../sig/MAGMA_MOD_SYM.md#val-weight) | `ModSym.space -> int` |
| val | [`WindingElement`](../sig/MAGMA_MOD_SYM.md#val-windingelement) | `ModSym.space * ModSym.subspace option -> {coords : Rational.t vector, cuspidalOrder : IntInf.int}` |
| val | [`WindingEvaluate`](../sig/MAGMA_MOD_SYM.md#val-windingevaluate) | `ModSym.space * ModSym.sym -> RatPoly.t` |
| val | [`ZeroDistribution`](../sig/MAGMA_MOD_SYM.md#val-zerodistribution) | `{prec : int, prime : IntInf.int, weight : int} -> ModFormExt.dist` |
| val | [`qExpansion`](../sig/MAGMA_MOD_SYM.md#val-qexpansion) | `ModSym.space * ModSym.subspace * int -> RatPoly.t vector` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform.sml; do not edit.</sub>
