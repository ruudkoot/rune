# structure LieStruct

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LieStruct**

|  |  |
| --- | --- |
| Signature | [`LIE_STRUCT`](../sig/LIE_STRUCT.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/math/lie/lie\_struct.sml](../../../../../lib/math/lie/lie_struct.sml) |

## Synopsis

```sml
structure LieStruct :> LIE_STRUCT where type cartan_name = Cartan.cartan_name and type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t
```

de Graaf structure theory of finite-dimensional Lie algebras (`H110`):
Jacobi validation, derived/central series, Killing form, solvable radical,
nilradical, Cartan subalgebras, root space decomposition, Chevalley bases,
Levi decomposition, semisimple/reductive classification, Jordan-Chevalley
decomposition, Jacobson-Morozov `sl_2`\-triples, weighted Dynkin diagrams,
and Dynkin-Kostant / Bala-Carter nilpotent orbits.

## Members

What each means is on [`LIE_STRUCT`](../sig/LIE_STRUCT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/LIE_STRUCT.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan_name`](../sig/LIE_STRUCT.md#type-cartan_name) | `{dihedralOrder : int option, family : Cartan.family, isAffine : bool, rank : int, twist : int} list` |
| type | [`chevalley_basis`](../sig/LIE_STRUCT.md#type-chevalley_basis) | `{cartanVecs : 'a vector vector, negRootVecs : 'a vector vector, posRootVecs : 'a vector vector, rootDatum : RootDatum.t}` |
| type | [`elt`](../sig/LIE_STRUCT.md#type-elt) | `'a vector` |
| type | [`levi_decomp`](../sig/LIE_STRUCT.md#type-levi_decomp) | `{leviBasis : 'a vector vector, leviSubalg : 'a LieAlg.t, radicalBasis : 'a vector vector, radicalSubalg : 'a LieAlg.t}` |
| type | [`lie_alg`](../sig/LIE_STRUCT.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`nilpotent_orbit`](../sig/LIE_STRUCT.md#type-nilpotent_orbit) | `{balaCarterLabel : string, orbitDim : int, partitionOpt : int list option, triple : 'a sl2_triple, weightedDynkin : int vector}` |
| type | [`root_datum`](../sig/LIE_STRUCT.md#type-root_datum) | `RootDatum.t` |
| type | [`root_decomp`](../sig/LIE_STRUCT.md#type-root_decomp) | `{cartanBasis : 'a vector list, isSplit : bool, rootSpaces : 'a root_space list}` |
| type | [`root_space`](../sig/LIE_STRUCT.md#type-root_space) | `{basis : 'a vector list, root : 'a vector}` |
| type | [`sl2_triple`](../sig/LIE_STRUCT.md#type-sl2_triple) | `{e : 'a vector, f : 'a vector, h : 'a vector}` |
| val | [`cartanSubalgebra`](../sig/LIE_STRUCT.md#val-cartansubalgebra) | `budget -> Random.gen * 'a LieAlg.t -> 'a VecSpace.t * Random.gen` |
| val | [`cartanSubalgebraDet`](../sig/LIE_STRUCT.md#val-cartansubalgebradet) | `budget -> 'a LieAlg.t -> 'a VecSpace.t` |
| val | [`chevalleyBasis`](../sig/LIE_STRUCT.md#val-chevalleybasis) | `budget -> 'a LieAlg.t * 'a VecSpace.t -> 'a chevalley_basis` |
| val | [`derivedSeries`](../sig/LIE_STRUCT.md#val-derivedseries) | `'a LieAlg.t -> 'a VecSpace.t list` |
| val | [`directSumDecomposition`](../sig/LIE_STRUCT.md#val-directsumdecomposition) | `budget -> 'a LieAlg.t -> 'a LieAlg.t list` |
| val | [`isAbelian`](../sig/LIE_STRUCT.md#val-isabelian) | `'a LieAlg.t -> bool` |
| val | [`isLieAlgebra`](../sig/LIE_STRUCT.md#val-isliealgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> bool` |
| val | [`isNilpotent`](../sig/LIE_STRUCT.md#val-isnilpotent) | `'a LieAlg.t -> bool` |
| val | [`isReductive`](../sig/LIE_STRUCT.md#val-isreductive) | `'a LieAlg.t -> bool` |
| val | [`isSemisimple`](../sig/LIE_STRUCT.md#val-issemisimple) | `'a LieAlg.t -> bool` |
| val | [`isSimple`](../sig/LIE_STRUCT.md#val-issimple) | `'a LieAlg.t -> bool` |
| val | [`isSolvable`](../sig/LIE_STRUCT.md#val-issolvable) | `'a LieAlg.t -> bool` |
| val | [`isSplitCartan`](../sig/LIE_STRUCT.md#val-issplitcartan) | `'a LieAlg.t * 'a VecSpace.t -> bool` |
| val | [`jordanDecomposition`](../sig/LIE_STRUCT.md#val-jordandecomposition) | `'a LieAlg.t * 'a vector -> {nilpotent : 'a vector, semisimple : 'a vector}` |
| val | [`killingEval`](../sig/LIE_STRUCT.md#val-killingeval) | `'a LieAlg.t * 'a vector * 'a vector -> 'a` |
| val | [`killingForm`](../sig/LIE_STRUCT.md#val-killingform) | `'a LieAlg.t -> 'a vector vector` |
| val | [`leviDecomposition`](../sig/LIE_STRUCT.md#val-levidecomposition) | `budget -> 'a LieAlg.t -> 'a levi_decomp` |
| val | [`lowerCentralSeries`](../sig/LIE_STRUCT.md#val-lowercentralseries) | `'a LieAlg.t -> 'a VecSpace.t list` |
| val | [`nilpotentOrbits`](../sig/LIE_STRUCT.md#val-nilpotentorbits) | `budget -> 'a LieAlg.t -> 'a nilpotent_orbit list` |
| val | [`nilradical`](../sig/LIE_STRUCT.md#val-nilradical) | `'a LieAlg.t -> 'a VecSpace.t` |
| val | [`reductiveType`](../sig/LIE_STRUCT.md#val-reductivetype) | `budget -> 'a LieAlg.t -> {rootDatumOpt : RootDatum.t option, semisimple : cartan_name, toralDim : int}` |
| val | [`rootSpaceDecomposition`](../sig/LIE_STRUCT.md#val-rootspacedecomposition) | `budget -> 'a LieAlg.t * 'a VecSpace.t -> 'a root_decomp` |
| val | [`semisimpleType`](../sig/LIE_STRUCT.md#val-semisimpletype) | `budget -> 'a LieAlg.t -> cartan_name` |
| val | [`sl2Triple`](../sig/LIE_STRUCT.md#val-sl2triple) | `budget -> 'a LieAlg.t * 'a vector -> 'a sl2_triple` |
| val | [`solvableRadical`](../sig/LIE_STRUCT.md#val-solvableradical) | `'a LieAlg.t -> 'a VecSpace.t` |
| val | [`upperCentralSeries`](../sig/LIE_STRUCT.md#val-uppercentralseries) | `'a LieAlg.t -> 'a VecSpace.t list` |
| val | [`weightedDynkinDiagram`](../sig/LIE_STRUCT.md#val-weighteddynkindiagram) | `budget -> 'a LieAlg.t * 'a vector -> int vector` |

---

<sub>Generated by runedoc from lib/math/lie/lie\_struct.sml; do not edit.</sub>
