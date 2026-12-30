# structure MagmaFldFunG

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaFldFunG**

|  |  |
| --- | --- |
| Signature | [`MAGMA_FLD_FUN_G`](../sig/MAGMA_FLD_FUN_G.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../../lib/compat/magma/fields/magma_fld_fun.sml) |

## Synopsis

```sml
structure MagmaFldFunG :> MAGMA_FLD_FUN_G where type 'a fld = 'a AlgFunField.field and type 'a elt = 'a AlgFunField.elt and type 'a ord = 'a FunOrder.order and type 'a idl = 'a FunOrder.ideal and type 'a place = 'a Places.place and type 'a res_elt = 'a Places.res_elt and type 'a div_elt = 'a Divisor.divisor and type 'a diff_elt = 'a Divisor.differential
```

Magma V2.30 typed Algebraic Function Fields compatibility facade (`H46`).

## Members

What each means is on [`MAGMA_FLD_FUN_G`](../sig/MAGMA_FLD_FUN_G.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_FLD_FUN_G.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int}` |
| type | [`diff_elt`](../sig/MAGMA_FLD_FUN_G.md#type-diff_elt) | `'a Divisor.differential` |
| type | [`div_elt`](../sig/MAGMA_FLD_FUN_G.md#type-div_elt) | `'a Divisor.divisor` |
| type | [`elt`](../sig/MAGMA_FLD_FUN_G.md#type-elt) | `'a AlgFunField.elt` |
| type | [`fld`](../sig/MAGMA_FLD_FUN_G.md#type-fld) | `'a AlgFunField.field` |
| type | [`idl`](../sig/MAGMA_FLD_FUN_G.md#type-idl) | `'a FunOrder.ideal` |
| type | [`ord`](../sig/MAGMA_FLD_FUN_G.md#type-ord) | `'a FunOrder.order` |
| type | [`place`](../sig/MAGMA_FLD_FUN_G.md#type-place) | `'a Places.place` |
| type | [`res_elt`](../sig/MAGMA_FLD_FUN_G.md#type-res_elt) | `'a Places.res_elt` |
| val | [`Automorphisms`](../sig/MAGMA_FLD_FUN_G.md#val-automorphisms) | `'a AlgFunField.field -> {field : 'a AlgFunField.field, hom : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, xImage : 'a AlgFunField.elt, yImage : 'a AlgFunField.elt} list` |
| val | [`BaseGenerator`](../sig/MAGMA_FLD_FUN_G.md#val-basegenerator) | `'a AlgFunField.field -> 'a AlgFunField.elt` |
| val | [`CanonicalDivisor`](../sig/MAGMA_FLD_FUN_G.md#val-canonicaldivisor) | `'a AlgFunField.field -> 'a Divisor.divisor` |
| val | [`Cartier`](../sig/MAGMA_FLD_FUN_G.md#val-cartier) | `'a Divisor.differential -> 'a Divisor.differential` |
| val | [`ClassGroup`](../sig/MAGMA_FLD_FUN_G.md#val-classgroup) | `'a AlgFunField.field -> {classNumber : IntInf.int, field : 'a AlgFunField.field, fromDivisor : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a Divisor.divisor list option, kind : MathMap.hom_kind, map : {applyOpt : 'a Divisor.divisor -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> 'a Divisor.divisor option) option}}, generators : 'a Divisor.divisor vector, group : {freeRank : int, invariants : IntInf.int list}, toDivisor : {imageGensOpt : 'a Divisor.divisor list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> 'a Divisor.divisor option, codomainName : string, domainName : string, preimageOpt : ('a Divisor.divisor -> AbelianGroup.elt option) option}}}` |
| val | [`ClassNumber`](../sig/MAGMA_FLD_FUN_G.md#val-classnumber) | `'a AlgFunField.field -> IntInf.int` |
| val | [`Decomposition`](../sig/MAGMA_FLD_FUN_G.md#val-decomposition) | `'a AlgFunField.field * 'a vector option -> ('a Places.place * int) list` |
| val | [`DefaultBudget`](../sig/MAGMA_FLD_FUN_G.md#val-defaultbudget) | `budget` |
| val | [`Degree`](../sig/MAGMA_FLD_FUN_G.md#val-degree) | `'a AlgFunField.field -> int` |
| val | [`Different`](../sig/MAGMA_FLD_FUN_G.md#val-different) | `'a FunOrder.order -> 'a FunOrder.ideal` |
| val | [`DifferentDivisor`](../sig/MAGMA_FLD_FUN_G.md#val-differentdivisor) | `'a AlgFunField.field -> 'a Divisor.divisor` |
| val | [`Differential`](../sig/MAGMA_FLD_FUN_G.md#val-differential) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a Divisor.differential` |
| val | [`Dimension`](../sig/MAGMA_FLD_FUN_G.md#val-dimension) | `'a Divisor.divisor -> int` |
| val | [`Discriminant`](../sig/MAGMA_FLD_FUN_G.md#val-discriminant) | `'a AlgFunField.field -> 'a RatFunc.rfrac` |
| val | [`DivisorFromList`](../sig/MAGMA_FLD_FUN_G.md#val-divisorfromlist) | `'a AlgFunField.field * ('a Places.place * int) list -> 'a Divisor.divisor` |
| val | [`EquationOrderFinite`](../sig/MAGMA_FLD_FUN_G.md#val-equationorderfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`EquationOrderInfinite`](../sig/MAGMA_FLD_FUN_G.md#val-equationorderinfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`Evaluate`](../sig/MAGMA_FLD_FUN_G.md#val-evaluate) | `'a Places.place * 'a AlgFunField.elt -> 'a Places.res_elt` |
| val | [`ExactConstantField`](../sig/MAGMA_FLD_FUN_G.md#val-exactconstantfield) | `'a AlgFunField.field -> {basis : 'a AlgFunField.elt vector, degree : int, generator : 'a AlgFunField.elt, minPoly : 'a vector}` |
| val | [`Expand`](../sig/MAGMA_FLD_FUN_G.md#val-expand) | `'a Places.place * 'a AlgFunField.elt * int -> 'a Places.res_elt PowerSeries.ser` |
| val | [`Extend`](../sig/MAGMA_FLD_FUN_G.md#val-extend) | `'a AlgFunField.field * 'a AlgFunField.elt vector * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`FunctionField`](../sig/MAGMA_FLD_FUN_G.md#val-functionfield) | `budget * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac vector * {xName : string, yName : string} -> 'a AlgFunField.field` |
| val | [`FunctionFieldFiniteField`](../sig/MAGMA_FLD_FUN_G.md#val-functionfieldfinitefield) | `budget * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunc.rfrac vector * {xName : string, yName : string} -> 'a AlgFunField.field` |
| val | [`FunctionFieldRat`](../sig/MAGMA_FLD_FUN_G.md#val-functionfieldrat) | `budget * Rational.t RatFunc.rfrac vector * {xName : string, yName : string} -> Rational.t AlgFunField.field` |
| val | [`GapNumbers`](../sig/MAGMA_FLD_FUN_G.md#val-gapnumbers) | `'a Places.place -> int list` |
| val | [`Generator`](../sig/MAGMA_FLD_FUN_G.md#val-generator) | `'a AlgFunField.field -> 'a AlgFunField.elt` |
| val | [`Genus`](../sig/MAGMA_FLD_FUN_G.md#val-genus) | `'a AlgFunField.field -> int` |
| val | [`IndexOfSpeciality`](../sig/MAGMA_FLD_FUN_G.md#val-indexofspeciality) | `'a Divisor.divisor -> int` |
| val | [`InfinitePlaces`](../sig/MAGMA_FLD_FUN_G.md#val-infiniteplaces) | `'a AlgFunField.field -> 'a Places.place list` |
| val | [`IsGlobal`](../sig/MAGMA_FLD_FUN_G.md#val-isglobal) | `'a AlgFunField.field -> bool` |
| val | [`IsPrincipalDivisor`](../sig/MAGMA_FLD_FUN_G.md#val-isprincipaldivisor) | `'a Divisor.divisor -> bool * 'a AlgFunField.elt option` |
| val | [`IsSeparable`](../sig/MAGMA_FLD_FUN_G.md#val-isseparable) | `'a AlgFunField.field -> bool` |
| val | [`LPolynomial`](../sig/MAGMA_FLD_FUN_G.md#val-lpolynomial) | `'a AlgFunField.field -> IntPoly.t` |
| val | [`MaximalOrderFinite`](../sig/MAGMA_FLD_FUN_G.md#val-maximalorderfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`MaximalOrderInfinite`](../sig/MAGMA_FLD_FUN_G.md#val-maximalorderinfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`MinimalPolynomial`](../sig/MAGMA_FLD_FUN_G.md#val-minimalpolynomial) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a RatFunc.rfrac vector` |
| val | [`Norm`](../sig/MAGMA_FLD_FUN_G.md#val-norm) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a RatFunc.rfrac` |
| val | [`Places`](../sig/MAGMA_FLD_FUN_G.md#val-places) | `'a AlgFunField.field * int -> 'a Places.place list` |
| val | [`Poles`](../sig/MAGMA_FLD_FUN_G.md#val-poles) | `'a AlgFunField.field * 'a AlgFunField.elt -> ('a Places.place * int) list` |
| val | [`PrincipalDivisor`](../sig/MAGMA_FLD_FUN_G.md#val-principaldivisor) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a Divisor.divisor` |
| val | [`RationalPlaces`](../sig/MAGMA_FLD_FUN_G.md#val-rationalplaces) | `'a AlgFunField.field -> 'a Places.place list` |
| val | [`Regulator`](../sig/MAGMA_FLD_FUN_G.md#val-regulator) | `'a AlgFunField.field * 'a Places.place list -> IntInf.int` |
| val | [`RepresentationMatrix`](../sig/MAGMA_FLD_FUN_G.md#val-representationmatrix) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a RatFunc.rfrac vector vector` |
| val | [`Residue`](../sig/MAGMA_FLD_FUN_G.md#val-residue) | `'a Divisor.differential * 'a Places.place -> 'a Places.res_elt` |
| val | [`ResidueClassField`](../sig/MAGMA_FLD_FUN_G.md#val-residueclassfield) | `'a Places.place -> {divF : 'a Places.res_elt * 'a Places.res_elt -> 'a Places.res_elt, fromRational : Rational.t -> 'a Places.res_elt, inv : 'a Places.res_elt -> 'a Places.res_elt, ring : {add : 'a Places.res_elt * 'a Places.res_elt -> 'a Places.res_elt, characteristic : IntInf.int, compare : 'a Places.res_elt * 'a Places.res_elt -> order, equal : 'a Places.res_elt * 'a Places.res_elt -> bool, fromInt : IntInf.int -> 'a Places.res_elt, invOpt : 'a Places.res_elt -> 'a Places.res_elt option, isCommutative : bool, isZero : 'a Places.res_elt -> bool, mul : 'a Places.res_elt * 'a Places.res_elt -> 'a Places.res_elt, name : string, neg : 'a Places.res_elt -> 'a Places.res_elt, one : 'a Places.res_elt, sub : 'a Places.res_elt * 'a Places.res_elt -> 'a Places.res_elt, toString : 'a Places.res_elt -> string, zero : 'a Places.res_elt}}` |
| val | [`RiemannRochSpace`](../sig/MAGMA_FLD_FUN_G.md#val-riemannrochspace) | `'a Divisor.divisor -> {basis : 'a AlgFunField.elt vector, dim : int, divisor : 'a Divisor.divisor, map : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a vector option) option}}}` |
| val | [`SUnitGroup`](../sig/MAGMA_FLD_FUN_G.md#val-sunitgroup) | `'a AlgFunField.field * 'a Places.place list -> {field : 'a AlgFunField.field, fundamentalUnits : 'a AlgFunField.elt vector, group : {freeRank : int, invariants : IntInf.int list}, places : 'a Places.place vector, regulator : IntInf.int, toElement : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> AbelianGroup.elt option) option}}, torsionGen : 'a AlgFunField.elt}` |
| val | [`Trace`](../sig/MAGMA_FLD_FUN_G.md#val-trace) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a RatFunc.rfrac` |
| val | [`UniformizingElement`](../sig/MAGMA_FLD_FUN_G.md#val-uniformizingelement) | `'a Places.place -> 'a AlgFunField.elt` |
| val | [`Valuation`](../sig/MAGMA_FLD_FUN_G.md#val-valuation) | `'a Places.place * 'a AlgFunField.elt -> int` |
| val | [`WeierstrassPlaces`](../sig/MAGMA_FLD_FUN_G.md#val-weierstrassplaces) | `'a AlgFunField.field -> ('a Places.place * int) list` |
| val | [`Zeros`](../sig/MAGMA_FLD_FUN_G.md#val-zeros) | `'a AlgFunField.field * 'a AlgFunField.elt -> ('a Places.place * int) list` |
| val | [`ZetaFunction`](../sig/MAGMA_FLD_FUN_G.md#val-zetafunction) | `'a AlgFunField.field -> {classNumber : IntInf.int, constFieldOrder : IntInf.int, denPoly : IntPoly.t, genus : int, lPoly : IntPoly.t}` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_fun.sml; do not edit.</sub>
