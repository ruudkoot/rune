# structure CoxeterGroup

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **CoxeterGroup**

|  |  |
| --- | --- |
| Signature | [`COXETER_GROUP`](../sig/COXETER_GROUP.md) |
| Status | required |
| Members | 67 |
| Tests | not listed |
| Source | [lib/math/lie/coxeter\_group.sml](../../../../../lib/math/lie/coxeter_group.sml) |

## Synopsis

```sml
structure CoxeterGroup :> COXETER_GROUP where type cartan_t = Cartan.t and type root_sys = RootSys.t and type root_datum = RootDatum.t and type perm_grp = PermGroup.t and type 'k mat_grp = 'k MatGroup.t and type fp_grp = FpGroup.t and type braid_grp = BraidGroup.t and type braid_elt = BraidGroup.braid
```

Coxeter groups (`H108`) with interoperable finitely presented ([`FpCoxeter`](../sig/COXETER_GROUP.md#con-fpcoxeter)),
root-permutation ([`PermCoxeter`](../sig/COXETER_GROUP.md#con-permcoxeter)), and Tits matrix reflection ([`MatCoxeter`](../sig/COXETER_GROUP.md#con-matcoxeter))
realizations.

Implements exact Tits shortlex-minimal reduced-word normal form and exchange
reduction (for both finite and infinite Coxeter groups), length `l(w)`,
left/right descents, strong Bruhat order via the Deodhar lifting property,
Bruhat covers/descendants/intervals, parabolic subgroups and minimal coset /
double-coset transversals, longest element `w_0`, Poincare polynomials,
pure-functionally memoized Kazhdan-Lusztig `R`\- and `P`\-polynomials and
`mu(x, y)` (zero `ref` caches), and links to [`PermGroup`](../../group/str/PermGroup.md), [`MatGroup`](../../group/str/MatGroup.md),
[`FpGroup`](../../group/str/FpGroup.md), and [`BraidGroup`](../../group/str/BraidGroup.md).

## Members

What each means is on [`COXETER_GROUP`](../sig/COXETER_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`braid_elt`](../sig/COXETER_GROUP.md#type-braid_elt) | `BraidGroup.braid` |
| type | [`braid_grp`](../sig/COXETER_GROUP.md#type-braid_grp) | `BraidGroup.t` |
| type | [`budget`](../sig/COXETER_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_t`](../sig/COXETER_GROUP.md#type-cartan_t) | `Cartan.t` |
| type | [`coxeter_word`](../sig/COXETER_GROUP.md#type-coxeter_word) | `int vector` |
| type | [`elt`](../sig/COXETER_GROUP.md#type-elt) | *a type of its own* |
| type | [`fp_grp`](../sig/COXETER_GROUP.md#type-fp_grp) | `FpGroup.t` |
| type | [`mat_grp`](../sig/COXETER_GROUP.md#type-mat_grp) | `'a MatGroup.t` |
| type | [`parabolic_sub`](../sig/COXETER_GROUP.md#type-parabolic_sub) | `{gens : int list, group : t, rank : int}` |
| type | [`perm_grp`](../sig/COXETER_GROUP.md#type-perm_grp) | `PermGroup.t` |
| datatype | [`realization`](../sig/COXETER_GROUP.md#type-realization) | `FpCoxeter` &#124; `PermCoxeter` &#124; `MatCoxeter` |
| type | [`root_datum`](../sig/COXETER_GROUP.md#type-root_datum) | `RootDatum.t` |
| type | [`root_sys`](../sig/COXETER_GROUP.md#type-root_sys) | `RootSys.t` |
| type | [`t`](../sig/COXETER_GROUP.md#type-t) | *a type of its own* |
| val | [`asFpCoxeter`](../sig/COXETER_GROUP.md#val-asfpcoxeter) | `t -> t` |
| val | [`asMatCoxeter`](../sig/COXETER_GROUP.md#val-asmatcoxeter) | `t -> t` |
| val | [`asPermCoxeter`](../sig/COXETER_GROUP.md#val-aspermcoxeter) | `t -> t` |
| val | [`braidRelation`](../sig/COXETER_GROUP.md#val-braidrelation) | `t * int * int -> coxeter_word * coxeter_word` |
| val | [`bruhatCovers`](../sig/COXETER_GROUP.md#val-bruhatcovers) | `t * elt -> elt list` |
| val | [`bruhatDescendants`](../sig/COXETER_GROUP.md#val-bruhatdescendants) | `budget -> t * elt -> (elt list, elt list) MathError.decision` |
| val | [`bruhatInterval`](../sig/COXETER_GROUP.md#val-bruhatinterval) | `budget -> t * elt * elt -> (elt list, elt list) MathError.decision` |
| val | [`bruhatLessOrEqual`](../sig/COXETER_GROUP.md#val-bruhatlessorequal) | `t * elt * elt -> bool` |
| val | [`cartan`](../sig/COXETER_GROUP.md#val-cartan) | `t -> Cartan.t` |
| val | [`conjugate`](../sig/COXETER_GROUP.md#val-conjugate) | `t * elt * elt -> elt` |
| val | [`coxeterMatrix`](../sig/COXETER_GROUP.md#val-coxetermatrix) | `t -> IntMat.t` |
| val | [`doubleCosetReps`](../sig/COXETER_GROUP.md#val-doublecosetreps) | `budget -> t * int list * int list -> (elt list, elt list) MathError.decision` |
| val | [`elements`](../sig/COXETER_GROUP.md#val-elements) | `budget -> t -> (elt list, elt list) MathError.decision` |
| val | [`fromCartan`](../sig/COXETER_GROUP.md#val-fromcartan) | `budget -> Cartan.t * realization -> t` |
| val | [`fromCoxeterMatrix`](../sig/COXETER_GROUP.md#val-fromcoxetermatrix) | `budget -> IntMat.t * realization -> t` |
| val | [`fromName`](../sig/COXETER_GROUP.md#val-fromname) | `budget -> string * realization -> t` |
| val | [`fromPermOpt`](../sig/COXETER_GROUP.md#val-frompermopt) | `t * Perm.t -> elt option` |
| val | [`fromRootDatum`](../sig/COXETER_GROUP.md#val-fromrootdatum) | `budget -> RootDatum.t * realization -> t` |
| val | [`fromRootSystem`](../sig/COXETER_GROUP.md#val-fromrootsystem) | `budget -> RootSys.t * realization -> t` |
| val | [`fromWord`](../sig/COXETER_GROUP.md#val-fromword) | `t * coxeter_word -> elt` |
| val | [`generator`](../sig/COXETER_GROUP.md#val-generator) | `t * int -> elt` |
| val | [`generators`](../sig/COXETER_GROUP.md#val-generators) | `t -> elt list` |
| val | [`groupCtx`](../sig/COXETER_GROUP.md#val-groupctx) | `t -> {compare : elt * elt -> order, equal : elt * elt -> bool, identity : elt, inv : elt -> elt, isAbelian : bool, isIdentity : elt -> bool, mul : elt * elt -> elt, name : string, orderOpt : IntInf.int option, pow : elt * IntInf.int -> elt, randomOpt : (Random.gen -> elt * Random.gen) option, toString : elt -> string}` |
| val | [`identity`](../sig/COXETER_GROUP.md#val-identity) | `t -> elt` |
| val | [`inv`](../sig/COXETER_GROUP.md#val-inv) | `t * elt -> elt` |
| val | [`isCrystallographic`](../sig/COXETER_GROUP.md#val-iscrystallographic) | `t -> bool` |
| val | [`isFinite`](../sig/COXETER_GROUP.md#val-isfinite) | `t -> bool` |
| val | [`isLeftDescent`](../sig/COXETER_GROUP.md#val-isleftdescent) | `t * elt * int -> bool` |
| val | [`isRightDescent`](../sig/COXETER_GROUP.md#val-isrightdescent) | `t * elt * int -> bool` |
| val | [`kazhdanLusztigPolynomial`](../sig/COXETER_GROUP.md#val-kazhdanlusztigpolynomial) | `budget -> t * elt * elt -> (IntPoly.t, int) MathError.decision` |
| val | [`klMu`](../sig/COXETER_GROUP.md#val-klmu) | `budget -> t * elt * elt -> (IntInf.int, int) MathError.decision` |
| val | [`leftDescents`](../sig/COXETER_GROUP.md#val-leftdescents) | `t * elt -> int list` |
| val | [`length`](../sig/COXETER_GROUP.md#val-length) | `t * elt -> int` |
| val | [`liftToBraidOpt`](../sig/COXETER_GROUP.md#val-lifttobraidopt) | `t * elt -> BraidGroup.braid option` |
| val | [`longestElementOpt`](../sig/COXETER_GROUP.md#val-longestelementopt) | `t -> elt option` |
| val | [`minimalCosetReps`](../sig/COXETER_GROUP.md#val-minimalcosetreps) | `budget -> t * int list -> (elt list, elt list) MathError.decision` |
| val | [`mul`](../sig/COXETER_GROUP.md#val-mul) | `t * elt * elt -> elt` |
| val | [`orderOpt`](../sig/COXETER_GROUP.md#val-orderopt) | `t -> IntInf.int option` |
| val | [`parabolicCosetDecomp`](../sig/COXETER_GROUP.md#val-paraboliccosetdecomp) | `t * int list * elt -> {minimalRep : elt, parabolic : elt}` |
| val | [`parabolicSubgroup`](../sig/COXETER_GROUP.md#val-parabolicsubgroup) | `t * int list -> parabolic_sub` |
| val | [`poincarePolynomial`](../sig/COXETER_GROUP.md#val-poincarepolynomial) | `t -> IntPoly.t option` |
| val | [`pow`](../sig/COXETER_GROUP.md#val-pow) | `t * elt * IntInf.int -> elt` |
| val | [`rPolynomial`](../sig/COXETER_GROUP.md#val-rpolynomial) | `budget -> t * elt * elt -> (IntPoly.t, int) MathError.decision` |
| val | [`rank`](../sig/COXETER_GROUP.md#val-rank) | `t -> int` |
| val | [`realizationKind`](../sig/COXETER_GROUP.md#val-realizationkind) | `t -> realization` |
| val | [`reducedWord`](../sig/COXETER_GROUP.md#val-reducedword) | `t * elt -> coxeter_word` |
| val | [`rightDescents`](../sig/COXETER_GROUP.md#val-rightdescents) | `t * elt -> int list` |
| val | [`toBraidGroupOpt`](../sig/COXETER_GROUP.md#val-tobraidgroupopt) | `t -> BraidGroup.t option` |
| val | [`toFpGroup`](../sig/COXETER_GROUP.md#val-tofpgroup) | `t -> FpGroup.t` |
| val | [`toMatGroupOpt`](../sig/COXETER_GROUP.md#val-tomatgroupopt) | `t -> Rational.t MatGroup.t option` |
| val | [`toMatrixOpt`](../sig/COXETER_GROUP.md#val-tomatrixopt) | `t * elt -> RatMat.t option` |
| val | [`toPermGroupOpt`](../sig/COXETER_GROUP.md#val-topermgroupopt) | `t -> PermGroup.t option` |
| val | [`toPermOpt`](../sig/COXETER_GROUP.md#val-topermopt) | `t * elt -> Perm.t option` |

---

<sub>Generated by runedoc from lib/math/lie/coxeter\_group.sml; do not edit.</sub>
