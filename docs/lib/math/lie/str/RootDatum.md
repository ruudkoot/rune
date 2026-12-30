# structure RootDatum

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **RootDatum**

|  |  |
| --- | --- |
| Signature | [`ROOT_DATUM`](../sig/ROOT_DATUM.md) |
| Status | required |
| Members | 56 |
| Tests | not listed |
| Source | [lib/math/lie/root\_datum.sml](../../../../../lib/math/lie/root_datum.sml) |

## Synopsis

```sml
structure RootDatum :> ROOT_DATUM where type cartan_t = Cartan.t and type cartan_name = Cartan.cartan_name and type root_sys = RootSys.t
```

Split, twisted, extended, and non-reduced crystallographic root data
(`H107`) with explicit isogeny lattices, fundamental groups, duality, and
[`MathMap`](../../algebra/str/MathMap.md) morphisms.

Supports adjoint, simply connected, and arbitrary custom intermediate
sublattice isogenies, twisted diagram automorphisms (`2A_n`, `2D_n`, `3D_4`,
`2E_6`, `2B_2`, `2G_2`, `2F_4`), toral extensions (`GL_n`), non-reduced
`BC_n` root data, exact [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) fundamental/isogeny/coisogeny
groups via [`IntMat.snf`](../../linalg/sig/INT_MAT.md#val-snf), and isomorphism/isogeny decision procedures.

## Members

What each means is on [`ROOT_DATUM`](../sig/ROOT_DATUM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/ROOT_DATUM.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_name`](../sig/ROOT_DATUM.md#type-cartan_name) | `{dihedralOrder : int option, family : Cartan.family, isAffine : bool, rank : int, twist : int} list` |
| type | [`cartan_t`](../sig/ROOT_DATUM.md#type-cartan_t) | `Cartan.t` |
| type | [`datum_hom`](../sig/ROOT_DATUM.md#type-datum_hom) | `{codomain : t, coweightMap : {imageGensOpt : IntInf.int vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : IntInf.int vector list option, kind : MathMap.hom_kind, map : {applyOpt : IntInf.int vector -> IntInf.int vector option, codomainName : string, domainName : string, preimageOpt : (IntInf.int vector -> IntInf.int vector option) option}}, domain : t, isIsogeny : bool, matrix : IntMat.t, weightMap : {imageGensOpt : IntInf.int vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : IntInf.int vector list option, kind : MathMap.hom_kind, map : {applyOpt : IntInf.int vector -> IntInf.int vector option, codomainName : string, domainName : string, preimageOpt : (IntInf.int vector -> IntInf.int vector option) option}}}` |
| datatype | [`isogeny_type`](../sig/ROOT_DATUM.md#type-isogeny_type) | `Adjoint` &#124; `SC` &#124; `CustomIsogeny` |
| type | [`root_sys`](../sig/ROOT_DATUM.md#type-root_sys) | `RootSys.t` |
| type | [`t`](../sig/ROOT_DATUM.md#type-t) | *a type of its own* |
| datatype | [`twist_spec`](../sig/ROOT_DATUM.md#type-twist_spec) | `Split` &#124; `Twisted` |
| val | [`cartan`](../sig/ROOT_DATUM.md#val-cartan) | `t -> Cartan.t` |
| val | [`cartanMatrix`](../sig/ROOT_DATUM.md#val-cartanmatrix) | `t -> IntMat.t` |
| val | [`cartanName`](../sig/ROOT_DATUM.md#val-cartanname) | `t -> cartan_name` |
| val | [`chevalleySign`](../sig/ROOT_DATUM.md#val-chevalleysign) | `t * int * int -> int` |
| val | [`coisogenyGroup`](../sig/ROOT_DATUM.md#val-coisogenygroup) | `t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`composeHom`](../sig/ROOT_DATUM.md#val-composehom) | `datum_hom * datum_hom -> datum_hom` |
| val | [`coroots`](../sig/ROOT_DATUM.md#val-coroots) | `t -> IntInf.int vector vector` |
| val | [`dimension`](../sig/ROOT_DATUM.md#val-dimension) | `t -> int` |
| val | [`directSum`](../sig/ROOT_DATUM.md#val-directsum) | `t * t -> t` |
| val | [`dual`](../sig/ROOT_DATUM.md#val-dual) | `t -> t` |
| val | [`extended`](../sig/ROOT_DATUM.md#val-extended) | `budget -> t * int -> t` |
| val | [`fromCartan`](../sig/ROOT_DATUM.md#val-fromcartan) | `budget -> Cartan.t * isogeny_type -> t` |
| val | [`fromCartanMatrix`](../sig/ROOT_DATUM.md#val-fromcartanmatrix) | `budget -> IntMat.t * isogeny_type -> t` |
| val | [`fromName`](../sig/ROOT_DATUM.md#val-fromname) | `budget -> string * isogeny_type -> t` |
| val | [`fromRootsAndCoroots`](../sig/ROOT_DATUM.md#val-fromrootsandcoroots) | `budget -> {simpleCoroots : IntMat.t, simpleRoots : IntMat.t} -> t` |
| val | [`fundamentalGroup`](../sig/ROOT_DATUM.md#val-fundamentalgroup) | `t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`homFromMatrix`](../sig/ROOT_DATUM.md#val-homfrommatrix) | `t * t * IntMat.t -> datum_hom` |
| val | [`identityHom`](../sig/ROOT_DATUM.md#val-identityhom) | `t -> datum_hom` |
| val | [`isAdjoint`](../sig/ROOT_DATUM.md#val-isadjoint) | `t -> bool` |
| val | [`isIrreducible`](../sig/ROOT_DATUM.md#val-isirreducible) | `t -> bool` |
| val | [`isIsogenous`](../sig/ROOT_DATUM.md#val-isisogenous) | `t * t -> datum_hom option` |
| val | [`isIsomorphic`](../sig/ROOT_DATUM.md#val-isisomorphic) | `t * t -> datum_hom option` |
| val | [`isReduced`](../sig/ROOT_DATUM.md#val-isreduced) | `t -> bool` |
| val | [`isSemisimple`](../sig/ROOT_DATUM.md#val-issemisimple) | `t -> bool` |
| val | [`isSimplyConnected`](../sig/ROOT_DATUM.md#val-issimplyconnected) | `t -> bool` |
| val | [`isSplit`](../sig/ROOT_DATUM.md#val-issplit) | `t -> bool` |
| val | [`isTwisted`](../sig/ROOT_DATUM.md#val-istwisted) | `t -> bool` |
| val | [`isogenyGroup`](../sig/ROOT_DATUM.md#val-isogenygroup) | `t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`isogenyType`](../sig/ROOT_DATUM.md#val-isogenytype) | `t -> isogeny_type` |
| val | [`lieConstantN`](../sig/ROOT_DATUM.md#val-lieconstantn) | `t * int * int -> IntInf.int` |
| val | [`nonReducedBC`](../sig/ROOT_DATUM.md#val-nonreducedbc) | `budget -> int * isogeny_type -> t` |
| val | [`numPosRoots`](../sig/ROOT_DATUM.md#val-numposroots) | `t -> int` |
| val | [`numRoots`](../sig/ROOT_DATUM.md#val-numroots) | `t -> int` |
| val | [`rank`](../sig/ROOT_DATUM.md#val-rank) | `t -> int` |
| val | [`rootSystem`](../sig/ROOT_DATUM.md#val-rootsystem) | `t -> RootSys.t` |
| val | [`roots`](../sig/ROOT_DATUM.md#val-roots) | `t -> IntInf.int vector vector` |
| val | [`simpleCoroots`](../sig/ROOT_DATUM.md#val-simplecoroots) | `t -> IntMat.t` |
| val | [`simpleRoots`](../sig/ROOT_DATUM.md#val-simpleroots) | `t -> IntMat.t` |
| val | [`subDatum`](../sig/ROOT_DATUM.md#val-subdatum) | `budget -> t * int list -> t` |
| val | [`toAdjoint`](../sig/ROOT_DATUM.md#val-toadjoint) | `t -> t` |
| val | [`toSimplyConnected`](../sig/ROOT_DATUM.md#val-tosimplyconnected) | `t -> t` |
| val | [`toral`](../sig/ROOT_DATUM.md#val-toral) | `int -> t` |
| val | [`toralRank`](../sig/ROOT_DATUM.md#val-toralrank) | `t -> int` |
| val | [`twistOrder`](../sig/ROOT_DATUM.md#val-twistorder) | `t -> int` |
| val | [`twistSpec`](../sig/ROOT_DATUM.md#val-twistspec) | `t -> twist_spec` |
| val | [`twisted`](../sig/ROOT_DATUM.md#val-twisted) | `budget -> string * isogeny_type * twist_spec -> t` |
| val | [`twistedOrbits`](../sig/ROOT_DATUM.md#val-twistedorbits) | `t -> int list list` |
| val | [`twistedRank`](../sig/ROOT_DATUM.md#val-twistedrank) | `t -> int` |

---

<sub>Generated by runedoc from lib/math/lie/root\_datum.sml; do not edit.</sub>
