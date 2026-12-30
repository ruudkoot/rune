# structure RootSys

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **RootSys**

|  |  |
| --- | --- |
| Signature | [`ROOT_SYS`](../sig/ROOT_SYS.md) |
| Status | required |
| Members | 74 |
| Tests | not listed |
| Source | [lib/math/lie/root\_sys.sml](../../../../../lib/math/lie/root_sys.sml) |

## Synopsis

```sml
structure RootSys :> ROOT_SYS where type cartan_t = Cartan.t and type cartan_name = Cartan.cartan_name
```

Finite crystallographic and non-crystallographic root systems (`H106`) over
`Q`, real cyclotomic subfields, and [`AlgClosure`](../../algebra/str/AlgClosure.md).

Generates exact roots and coroots (including `E_8` with 240 roots inside
16 MiB and non-crystallographic `H_3`, `H_4`, `I_2(m)` over exact cyclotomic
numbers with zero `lib/math/nf` dependency), positive/negative/simple roots,
heights, root strings, Chevalley extraspecial signs and structure constants
`N_{alpha,beta}`, Weyl-invariant Coxeter form, simple reflections, root/
weight/coroot/coweight lattices, Weyl orbits, and dominance reduction.

## Members

What each means is on [`ROOT_SYS`](../sig/ROOT_SYS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/ROOT_SYS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_name`](../sig/ROOT_SYS.md#type-cartan_name) | `{dihedralOrder : int option, family : Cartan.family, isAffine : bool, rank : int, twist : int} list` |
| type | [`cartan_t`](../sig/ROOT_SYS.md#type-cartan_t) | `Cartan.t` |
| type | [`cyc_val`](../sig/ROOT_SYS.md#type-cyc_val) | `{coeffs : Rational.t vector, conductor : int}` |
| type | [`root_info`](../sig/ROOT_SYS.md#type-root_info) | `{corootCoords : Rational.t vector, height : IntInf.int, index : int, isLong : bool, isPositive : bool, isShort : bool, isSimple : bool, rootCoords : Rational.t vector, simpleCoords : Rational.t vector}` |
| type | [`root_string`](../sig/ROOT_SYS.md#type-root_string) | `{indices : int list, p : int, q : int}` |
| datatype | [`scalar_domain`](../sig/ROOT_SYS.md#type-scalar_domain) | `RationalDomain` &#124; `CyclotomicDomain` &#124; `AlgClosureDomain` |
| type | [`t`](../sig/ROOT_SYS.md#type-t) | *a type of its own* |
| val | [`cartan`](../sig/ROOT_SYS.md#val-cartan) | `t -> Cartan.t` |
| val | [`cartanMatrix`](../sig/ROOT_SYS.md#val-cartanmatrix) | `t -> IntMat.t` |
| val | [`cartanName`](../sig/ROOT_SYS.md#val-cartanname) | `t -> cartan_name` |
| val | [`corootLatticeBasis`](../sig/ROOT_SYS.md#val-corootlatticebasis) | `t -> RatMat.t` |
| val | [`coroots`](../sig/ROOT_SYS.md#val-coroots) | `t -> Rational.t vector vector` |
| val | [`corootsCyc`](../sig/ROOT_SYS.md#val-corootscyc) | `t -> cyc_val vector vector` |
| val | [`coweightLatticeBasis`](../sig/ROOT_SYS.md#val-coweightlatticebasis) | `t -> RatMat.t` |
| val | [`coxeterForm`](../sig/ROOT_SYS.md#val-coxeterform) | `t -> RatMat.t` |
| val | [`coxeterMatrix`](../sig/ROOT_SYS.md#val-coxetermatrix) | `t -> IntMat.t` |
| val | [`dimension`](../sig/ROOT_SYS.md#val-dimension) | `t -> int` |
| val | [`directSum`](../sig/ROOT_SYS.md#val-directsum) | `t * t -> t` |
| val | [`dominantWeight`](../sig/ROOT_SYS.md#val-dominantweight) | `t * Rational.t vector -> {dominant : Rational.t vector, word : int vector}` |
| val | [`dual`](../sig/ROOT_SYS.md#val-dual) | `t -> t` |
| val | [`extraspecialPairs`](../sig/ROOT_SYS.md#val-extraspecialpairs) | `t -> (int * int) vector` |
| val | [`extraspecialSign`](../sig/ROOT_SYS.md#val-extraspecialsign) | `t * int * int -> int` |
| val | [`fromCartan`](../sig/ROOT_SYS.md#val-fromcartan) | `budget -> Cartan.t -> t` |
| val | [`fromCartanMatrix`](../sig/ROOT_SYS.md#val-fromcartanmatrix) | `budget -> IntMat.t -> t` |
| val | [`fromCyclotomicRoots`](../sig/ROOT_SYS.md#val-fromcyclotomicroots) | `budget -> {simpleCoroots : cyc_val vector vector, simpleRoots : cyc_val vector vector} -> t` |
| val | [`fromName`](../sig/ROOT_SYS.md#val-fromname) | `budget -> string -> t` |
| val | [`fromRootsAndCoroots`](../sig/ROOT_SYS.md#val-fromrootsandcoroots) | `budget -> {simpleCoroots : RatMat.t, simpleRoots : RatMat.t} -> t` |
| val | [`halfSumPosRoots`](../sig/ROOT_SYS.md#val-halfsumposroots) | `t -> Rational.t vector` |
| val | [`highestRootIndex`](../sig/ROOT_SYS.md#val-highestrootindex) | `t -> int option` |
| val | [`highestShortRootIndex`](../sig/ROOT_SYS.md#val-highestshortrootindex) | `t -> int option` |
| val | [`isCrystallographic`](../sig/ROOT_SYS.md#val-iscrystallographic) | `t -> bool` |
| val | [`isDominantWeight`](../sig/ROOT_SYS.md#val-isdominantweight) | `t * Rational.t vector -> bool` |
| val | [`isIrreducible`](../sig/ROOT_SYS.md#val-isirreducible) | `t -> bool` |
| val | [`isLongRoot`](../sig/ROOT_SYS.md#val-islongroot) | `t * int -> bool` |
| val | [`isPositiveRoot`](../sig/ROOT_SYS.md#val-ispositiveroot) | `t * int -> bool` |
| val | [`isReduced`](../sig/ROOT_SYS.md#val-isreduced) | `t -> bool` |
| val | [`isShortRoot`](../sig/ROOT_SYS.md#val-isshortroot) | `t * int -> bool` |
| val | [`lieConstantN`](../sig/ROOT_SYS.md#val-lieconstantn) | `t * int * int -> IntInf.int` |
| val | [`negateRootIndex`](../sig/ROOT_SYS.md#val-negaterootindex) | `t * int -> int` |
| val | [`negativeRoots`](../sig/ROOT_SYS.md#val-negativeroots) | `t -> Rational.t vector vector` |
| val | [`numPosRoots`](../sig/ROOT_SYS.md#val-numposroots) | `t -> int` |
| val | [`numRoots`](../sig/ROOT_SYS.md#val-numroots) | `t -> int` |
| val | [`positiveRoots`](../sig/ROOT_SYS.md#val-positiveroots) | `t -> Rational.t vector vector` |
| val | [`rank`](../sig/ROOT_SYS.md#val-rank) | `t -> int` |
| val | [`reflectRoot`](../sig/ROOT_SYS.md#val-reflectroot) | `t * int * Rational.t vector -> Rational.t vector` |
| val | [`reflectWeight`](../sig/ROOT_SYS.md#val-reflectweight) | `t * int * Rational.t vector -> Rational.t vector` |
| val | [`reflectionMatrix`](../sig/ROOT_SYS.md#val-reflectionmatrix) | `t * int -> RatMat.t` |
| val | [`reflectionPerm`](../sig/ROOT_SYS.md#val-reflectionperm) | `t * int -> Perm.t` |
| val | [`rootHeight`](../sig/ROOT_SYS.md#val-rootheight) | `t * int -> IntInf.int` |
| val | [`rootInfo`](../sig/ROOT_SYS.md#val-rootinfo) | `t * int -> root_info` |
| val | [`rootLatticeBasis`](../sig/ROOT_SYS.md#val-rootlatticebasis) | `t -> RatMat.t` |
| val | [`rootNorm`](../sig/ROOT_SYS.md#val-rootnorm) | `t * int -> Rational.t` |
| val | [`rootPosition`](../sig/ROOT_SYS.md#val-rootposition) | `t * Rational.t vector -> int option` |
| val | [`rootPositionCyc`](../sig/ROOT_SYS.md#val-rootpositioncyc) | `t * cyc_val vector -> int option` |
| val | [`rootString`](../sig/ROOT_SYS.md#val-rootstring) | `t * int * int -> root_string` |
| val | [`rootToWeightCoords`](../sig/ROOT_SYS.md#val-roottoweightcoords) | `t * Rational.t vector -> Rational.t vector` |
| val | [`roots`](../sig/ROOT_SYS.md#val-roots) | `t -> Rational.t vector vector` |
| val | [`rootsCyc`](../sig/ROOT_SYS.md#val-rootscyc) | `t -> cyc_val vector vector` |
| val | [`scalarDomain`](../sig/ROOT_SYS.md#val-scalardomain) | `t -> scalar_domain` |
| val | [`simpleCoroots`](../sig/ROOT_SYS.md#val-simplecoroots) | `t -> RatMat.t` |
| val | [`simpleCorootsCyc`](../sig/ROOT_SYS.md#val-simplecorootscyc) | `t -> cyc_val vector vector` |
| val | [`simpleReflectionMatrix`](../sig/ROOT_SYS.md#val-simplereflectionmatrix) | `t * int -> RatMat.t` |
| val | [`simpleReflectionMatrixCyc`](../sig/ROOT_SYS.md#val-simplereflectionmatrixcyc) | `t * int -> cyc_val vector vector` |
| val | [`simpleReflectionPerms`](../sig/ROOT_SYS.md#val-simplereflectionperms) | `t -> Perm.t vector` |
| val | [`simpleRoots`](../sig/ROOT_SYS.md#val-simpleroots) | `t -> RatMat.t` |
| val | [`simpleRootsAlgClosure`](../sig/ROOT_SYS.md#val-simplerootsalgclosure) | `t -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt vector vector` |
| val | [`simpleRootsCyc`](../sig/ROOT_SYS.md#val-simplerootscyc) | `t -> cyc_val vector vector` |
| val | [`subSystem`](../sig/ROOT_SYS.md#val-subsystem) | `budget -> t * int list -> t` |
| val | [`sumRootIndex`](../sig/ROOT_SYS.md#val-sumrootindex) | `t * int * int -> int option` |
| val | [`weightLatticeBasis`](../sig/ROOT_SYS.md#val-weightlatticebasis) | `t -> RatMat.t` |
| val | [`weightToRootCoords`](../sig/ROOT_SYS.md#val-weighttorootcoords) | `t * Rational.t vector -> Rational.t vector` |
| val | [`weylOrbit`](../sig/ROOT_SYS.md#val-weylorbit) | `budget -> t * Rational.t vector -> (Rational.t vector list, Rational.t vector list) MathError.decision` |
| val | [`weylOrbitSize`](../sig/ROOT_SYS.md#val-weylorbitsize) | `t * Rational.t vector -> IntInf.int` |

---

<sub>Generated by runedoc from lib/math/lie/root\_sys.sml; do not edit.</sub>
