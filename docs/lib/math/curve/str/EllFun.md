# structure EllFun

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **EllFun**

|  |  |
| --- | --- |
| Signature | [`ELL_FUN`](../sig/ELL_FUN.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/math/curve/ell\_fun.sml](../../../../../lib/math/curve/ell_fun.sml) |

## Synopsis

```sml
structure EllFun :> ELL_FUN
```

## Members

What each means is on [`ELL_FUN`](../sig/ELL_FUN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg_curve`](../sig/ELL_FUN.md#type-alg_curve) | *a type of its own* |
| type | [`alg_local_info`](../sig/ELL_FUN.md#type-alg_local_info) | `{condExp : int, discVal : int, kodairaSymbol : kodaira, place : 'a Places.place, reduction : reduction_type, tamagawa : int}` |
| type | [`conductor_divisor`](../sig/ELL_FUN.md#type-conductor_divisor) | `{degree : int, terms : ('a place * int) list}` |
| type | [`curve`](../sig/ELL_FUN.md#type-curve) | *a type of its own* |
| datatype | [`kodaira`](../sig/ELL_FUN.md#type-kodaira) | `I0` &#124; `In` &#124; `II` &#124; `III` &#124; `IV` &#124; `Istar` &#124; `IVstar` &#124; `IIIstar` &#124; `IIstar` |
| type | [`l_function`](../sig/ELL_FUN.md#type-l_function) | `{analyticRank : int, degree : int, functionalEqOk : bool, poly : IntPoly.t, rootNumber : int}` |
| type | [`local_info`](../sig/ELL_FUN.md#type-local_info) | `{c4Val : int option, c6Val : int option, change : {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt}, condExp : int, discVal : int, kodairaSymbol : kodaira, minimalModel : {a1 : 'a RatFunField.uni_elt, a2 : 'a RatFunField.uni_elt, a3 : 'a RatFunField.uni_elt, a4 : 'a RatFunField.uni_elt, a6 : 'a RatFunField.uni_elt}, place : 'a place, reduction : reduction_type, tamagawa : int}` |
| datatype | [`place`](../sig/ELL_FUN.md#type-place) | `FinitePlace` &#124; `InfPlace` |
| datatype | [`reduction_type`](../sig/ELL_FUN.md#type-reduction_type) | `Good` &#124; `SplitMultiplicative` &#124; `NonSplitMultiplicative` &#124; `Additive` |
| type | [`selmer_bound`](../sig/ELL_FUN.md#type-selmer_bound) | `{rankUpperBound : int, shiodaTateBound : int, twoSelmerRank : int, usedTwoIsogeny : bool}` |
| type | [`torsion_info`](../sig/ELL_FUN.md#type-torsion_info) | `{gens : 'a RatFunField.uni_elt Ell.point list, group : {freeRank : int, invariants : IntInf.int list}, points : 'a RatFunField.uni_elt Ell.point list}` |
| val | [`add`](../sig/ELL_FUN.md#val-add) | `'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point` |
| val | [`algAdd`](../sig/ELL_FUN.md#val-algadd) | `'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -> 'a AlgFunField.elt Ell.point` |
| val | [`algConductor`](../sig/ELL_FUN.md#val-algconductor) | `'a alg_curve -> 'a Divisor.divisor` |
| val | [`algLocalInformation`](../sig/ELL_FUN.md#val-alglocalinformation) | `'a alg_curve * 'a Places.place -> 'a alg_local_info` |
| val | [`algModel`](../sig/ELL_FUN.md#val-algmodel) | `'a alg_curve -> {a1 : 'a AlgFunField.elt, a2 : 'a AlgFunField.elt, a3 : 'a AlgFunField.elt, a4 : 'a AlgFunField.elt, a6 : 'a AlgFunField.elt}` |
| val | [`badPlaces`](../sig/ELL_FUN.md#val-badplaces) | `'a curve -> 'a place list` |
| val | [`changeCurve`](../sig/ELL_FUN.md#val-changecurve) | `'a curve * {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt} -> 'a curve` |
| val | [`changePoint`](../sig/ELL_FUN.md#val-changepoint) | `'a curve * 'a RatFunField.uni_elt Ell.point * {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt} -> 'a RatFunField.uni_elt Ell.point` |
| val | [`conductor`](../sig/ELL_FUN.md#val-conductor) | `'a curve -> 'a conductor_divisor` |
| val | [`discriminant`](../sig/ELL_FUN.md#val-discriminant) | `'a curve -> 'a RatFunField.uni_elt` |
| val | [`field`](../sig/ELL_FUN.md#val-field) | `'a curve -> 'a RatFunField.uni_field` |
| val | [`geometricEulerChar`](../sig/ELL_FUN.md#val-geometriceulerchar) | `'a curve -> int` |
| val | [`height`](../sig/ELL_FUN.md#val-height) | `'a curve * 'a RatFunField.uni_elt Ell.point -> Rational.t` |
| val | [`heightPairing`](../sig/ELL_FUN.md#val-heightpairing) | `'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> Rational.t` |
| val | [`initAlgFun`](../sig/ELL_FUN.md#val-initalgfun) | `'a AlgFunField.field * {a1 : 'a AlgFunField.elt, a2 : 'a AlgFunField.elt, a3 : 'a AlgFunField.elt, a4 : 'a AlgFunField.elt, a6 : 'a AlgFunField.elt} -> 'a alg_curve` |
| val | [`initFf`](../sig/ELL_FUN.md#val-initff) | `FiniteField.field * FiniteField.elt RatFunField.uni_field * {a1 : FiniteField.elt RatFunField.uni_elt, a2 : FiniteField.elt RatFunField.uni_elt, a3 : FiniteField.elt RatFunField.uni_elt, a4 : FiniteField.elt RatFunField.uni_elt, a6 : FiniteField.elt RatFunField.uni_elt} -> FiniteField.elt curve` |
| val | [`initQ`](../sig/ELL_FUN.md#val-initq) | `Rational.t RatFunField.uni_field * {a1 : Rational.t RatFunField.uni_elt, a2 : Rational.t RatFunField.uni_elt, a3 : Rational.t RatFunField.uni_elt, a4 : Rational.t RatFunField.uni_elt, a6 : Rational.t RatFunField.uni_elt} -> Rational.t curve` |
| val | [`isConstant`](../sig/ELL_FUN.md#val-isconstant) | `'a curve -> bool` |
| val | [`isIsotrivial`](../sig/ELL_FUN.md#val-isisotrivial) | `'a curve -> bool` |
| val | [`isOnCurve`](../sig/ELL_FUN.md#val-isoncurve) | `'a curve * 'a RatFunField.uni_elt Ell.point -> bool` |
| val | [`jInvariant`](../sig/ELL_FUN.md#val-jinvariant) | `'a curve -> 'a RatFunField.uni_elt` |
| val | [`kodairaSymbol`](../sig/ELL_FUN.md#val-kodairasymbol) | `'a curve * 'a place -> kodaira` |
| val | [`kodairaToString`](../sig/ELL_FUN.md#val-kodairatostring) | `kodaira -> string` |
| val | [`lFunction`](../sig/ELL_FUN.md#val-lfunction) | `FiniteField.elt curve -> l_function` |
| val | [`localInformation`](../sig/ELL_FUN.md#val-localinformation) | `'a curve * 'a place -> 'a local_info` |
| val | [`minimalModel`](../sig/ELL_FUN.md#val-minimalmodel) | `'a curve -> 'a curve * {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt}` |
| val | [`model`](../sig/ELL_FUN.md#val-model) | `'a curve -> {a1 : 'a RatFunField.uni_elt, a2 : 'a RatFunField.uni_elt, a3 : 'a RatFunField.uni_elt, a4 : 'a RatFunField.uni_elt, a6 : 'a RatFunField.uni_elt}` |
| val | [`mul`](../sig/ELL_FUN.md#val-mul) | `'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -> 'a RatFunField.uni_elt Ell.point` |
| val | [`neg`](../sig/ELL_FUN.md#val-neg) | `'a curve * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point` |
| val | [`placeDegree`](../sig/ELL_FUN.md#val-placedegree) | `'a place -> int` |
| val | [`pointEqual`](../sig/ELL_FUN.md#val-pointequal) | `'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> bool` |
| val | [`sub`](../sig/ELL_FUN.md#val-sub) | `'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point` |
| val | [`tamagawaNumber`](../sig/ELL_FUN.md#val-tamagawanumber) | `'a curve * 'a place -> int` |
| val | [`torsionSubgroup`](../sig/ELL_FUN.md#val-torsionsubgroup) | `'a curve -> 'a torsion_info` |
| val | [`twoSelmerRank`](../sig/ELL_FUN.md#val-twoselmerrank) | `'a curve -> selmer_bound` |

---

<sub>Generated by runedoc from lib/math/curve/ell\_fun.sml; do not edit.</sub>
