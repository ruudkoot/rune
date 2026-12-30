# structure ReflectionGroup

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ReflectionGroup**

|  |  |
| --- | --- |
| Signature | [`REFLECTION_GROUP`](../sig/REFLECTION_GROUP.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/lie/reflection\_group.sml](../../../../../lib/math/lie/reflection_group.sml) |

## Synopsis

```sml
structure ReflectionGroup :> REFLECTION_GROUP where type root_sys = RootSys.t and type coxeter_grp = CoxeterGroup.t
```

Real finite reflection groups and Shephard-Todd complex reflection groups
(`H109`) over exact cyclotomic fields and [`AlgClosure`](../../algebra/str/AlgClosure.md).

Covers the infinite imprimitive monomial family `G(m, p, n)`, all 34
exceptional Shephard-Todd groups `G_4..G_37` with verified exact cyclotomic
pseudo-reflection matrix generators, real Coxeter/Weyl reflection groups,
arbitrary finite pseudo-reflection groups with Solomon fundamental degrees
and Orlik-Solomon hyperplane-arrangement codegrees, reflection subgroups,
Steinberg Poincare polynomials, [`AlgClosure`](../../algebra/str/AlgClosure.md) embeddings, and [`RingCtx`](../../algebra/str/RingCtx.md)
group contexts with zero `lib/math/nf` dependency and zero `ref` caches.

## Members

What each means is on [`REFLECTION_GROUP`](../sig/REFLECTION_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/REFLECTION_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`coxeter_grp`](../sig/REFLECTION_GROUP.md#type-coxeter_grp) | `CoxeterGroup.t` |
| type | [`cyc_val`](../sig/REFLECTION_GROUP.md#type-cyc_val) | `{coeffs : Rational.t vector, conductor : int}` |
| type | [`pseudo_reflection`](../sig/REFLECTION_GROUP.md#type-pseudo_reflection) | `{coroot : cyc_val vector, eigenvalue : cyc_val, matrix : cyc_val vector vector, order : int, root : cyc_val vector}` |
| type | [`root_sys`](../sig/REFLECTION_GROUP.md#type-root_sys) | `RootSys.t` |
| datatype | [`st_class`](../sig/REFLECTION_GROUP.md#type-st_class) | `Imprimitive` &#124; `Exceptional` &#124; `RealCoxeter` &#124; `Composite` &#124; `CustomReflection` |
| type | [`t`](../sig/REFLECTION_GROUP.md#type-t) | *a type of its own* |
| val | [`classification`](../sig/REFLECTION_GROUP.md#val-classification) | `t -> st_class` |
| val | [`conductor`](../sig/REFLECTION_GROUP.md#val-conductor) | `t -> int` |
| val | [`coroots`](../sig/REFLECTION_GROUP.md#val-coroots) | `t -> cyc_val vector vector` |
| val | [`dimension`](../sig/REFLECTION_GROUP.md#val-dimension) | `t -> int` |
| val | [`directProduct`](../sig/REFLECTION_GROUP.md#val-directproduct) | `t * t -> t` |
| val | [`elements`](../sig/REFLECTION_GROUP.md#val-elements) | `budget -> t -> (cyc_val vector vector list, cyc_val vector vector list) MathError.decision` |
| val | [`fromCoxeterGroup`](../sig/REFLECTION_GROUP.md#val-fromcoxetergroup) | `budget -> CoxeterGroup.t -> t` |
| val | [`fromPseudoReflections`](../sig/REFLECTION_GROUP.md#val-frompseudoreflections) | `budget -> int * pseudo_reflection list -> t` |
| val | [`fromRootCorootMatrices`](../sig/REFLECTION_GROUP.md#val-fromrootcorootmatrices) | `budget -> {coroots : cyc_val vector vector, orders : int vector, roots : cyc_val vector vector} -> t` |
| val | [`fromRootSystem`](../sig/REFLECTION_GROUP.md#val-fromrootsystem) | `budget -> RootSys.t -> t` |
| val | [`fundamentalCodegrees`](../sig/REFLECTION_GROUP.md#val-fundamentalcodegrees) | `t -> int list` |
| val | [`fundamentalDegrees`](../sig/REFLECTION_GROUP.md#val-fundamentaldegrees) | `t -> int list` |
| val | [`generatingReflections`](../sig/REFLECTION_GROUP.md#val-generatingreflections) | `t -> pseudo_reflection list` |
| val | [`generators`](../sig/REFLECTION_GROUP.md#val-generators) | `t -> cyc_val vector vector list` |
| val | [`groupCtx`](../sig/REFLECTION_GROUP.md#val-groupctx) | `t -> {compare : cyc_val vector vector * cyc_val vector vector -> order, equal : cyc_val vector vector * cyc_val vector vector -> bool, identity : cyc_val vector vector, inv : cyc_val vector vector -> cyc_val vector vector, isAbelian : bool, isIdentity : cyc_val vector vector -> bool, mul : cyc_val vector vector * cyc_val vector vector -> cyc_val vector vector, name : string, orderOpt : IntInf.int option, pow : cyc_val vector vector * IntInf.int -> cyc_val vector vector, randomOpt : (Random.gen -> cyc_val vector vector * Random.gen) option, toString : cyc_val vector vector -> string}` |
| val | [`isCrystallographic`](../sig/REFLECTION_GROUP.md#val-iscrystallographic) | `t -> bool` |
| val | [`isIrreducible`](../sig/REFLECTION_GROUP.md#val-isirreducible) | `t -> bool` |
| val | [`isPseudoReflection`](../sig/REFLECTION_GROUP.md#val-ispseudoreflection) | `cyc_val vector vector -> pseudo_reflection option` |
| val | [`isReal`](../sig/REFLECTION_GROUP.md#val-isreal) | `t -> bool` |
| val | [`isWellGenerated`](../sig/REFLECTION_GROUP.md#val-iswellgenerated) | `t -> bool` |
| val | [`makePseudoReflection`](../sig/REFLECTION_GROUP.md#val-makepseudoreflection) | `cyc_val vector * cyc_val vector * int -> pseudo_reflection` |
| val | [`numHyperplanes`](../sig/REFLECTION_GROUP.md#val-numhyperplanes) | `t -> int` |
| val | [`numReflections`](../sig/REFLECTION_GROUP.md#val-numreflections) | `t -> int` |
| val | [`order`](../sig/REFLECTION_GROUP.md#val-order) | `t -> IntInf.int` |
| val | [`pseudoReflections`](../sig/REFLECTION_GROUP.md#val-pseudoreflections) | `budget -> t -> (pseudo_reflection list, pseudo_reflection list) MathError.decision` |
| val | [`rank`](../sig/REFLECTION_GROUP.md#val-rank) | `t -> int` |
| val | [`reflectionSubgroup`](../sig/REFLECTION_GROUP.md#val-reflectionsubgroup) | `budget -> t * int list -> t` |
| val | [`roots`](../sig/REFLECTION_GROUP.md#val-roots) | `t -> cyc_val vector vector` |
| val | [`shephardToddExceptional`](../sig/REFLECTION_GROUP.md#val-shephardtoddexceptional) | `budget -> int -> t` |
| val | [`shephardToddImprimitive`](../sig/REFLECTION_GROUP.md#val-shephardtoddimprimitive) | `budget -> {m : int, n : int, p : int} -> t` |
| val | [`steinbergPoincarePoly`](../sig/REFLECTION_GROUP.md#val-steinbergpoincarepoly) | `t -> IntPoly.t` |
| val | [`toAlgClosureMatrices`](../sig/REFLECTION_GROUP.md#val-toalgclosurematrices) | `t -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt vector vector list` |

---

<sub>Generated by runedoc from lib/math/lie/reflection\_group.sml; do not edit.</sub>
