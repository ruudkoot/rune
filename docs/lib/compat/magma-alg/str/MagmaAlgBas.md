# structure MagmaAlgBas

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgBas**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_BAS`](../sig/MAGMA_ALG_BAS.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_bas.sml](../../../../../lib/compat/magma/alg/magma_alg_bas.sml) |

## Synopsis

```sml
structure MagmaAlgBas :> MAGMA_ALG_BAS where type 'k alg = 'k BasicAlg.t and type 'k mod_rep = 'k BasicAlg.mod_rep and type 'k proj_res = 'k BasicAlg.proj_resolution and type 'k cohom_ring = 'k BasicAlg.cohom_ring and type 'k a_inf_map = 'k BasicAlg.a_infinity_map
```

Typed Magma V2.30 basic algebra compatibility facade (`H94`: `AlgBas`),
dispatching directly to [`BasicAlg`](../../../math/ncalg/str/BasicAlg.md).

## Members

What each means is on [`MAGMA_ALG_BAS`](../sig/MAGMA_ALG_BAS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`a_inf_map`](../sig/MAGMA_ALG_BAS.md#type-a_inf_map) | `{arity : int, eval : (int * 'a vector) list -> 'a vector, maxTotalDeg : int}` |
| type | [`alg`](../sig/MAGMA_ALG_BAS.md#type-alg) | `'a BasicAlg.t` |
| type | [`budget`](../sig/MAGMA_ALG_BAS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`cohom_ring`](../sig/MAGMA_ALG_BAS.md#type-cohom_ring) | `{cupProduct : (int * 'a vector) * (int * 'a vector) -> 'a vector, generators : {cocycle : 'a vector vector, degree : int, name : string} list, maxDegree : int, poincareSeries : int vector, relations : (int * string) list}` |
| type | [`mod_rep`](../sig/MAGMA_ALG_BAS.md#type-mod_rep) | `{arrowMats : 'a vector vector vector, dim : int, idempotentMats : 'a vector vector vector, vertexDims : int vector}` |
| type | [`path`](../sig/MAGMA_ALG_BAS.md#type-path) | `{arrows : int list, endVertex : int, startVertex : int}` |
| type | [`proj_res`](../sig/MAGMA_ALG_BAS.md#type-proj_res) | `{differentials : 'a vector vector vector, isMinimal : bool, maxDegree : int, projMultiplicities : int vector vector, ranks : int vector}` |
| type | [`quiver`](../sig/MAGMA_ALG_BAS.md#type-quiver) | `{arrows : {id : int, name : string, source : int, target : int} vector, numVertices : int}` |
| val | [`AInfinityRecord`](../sig/MAGMA_ALG_BAS.md#val-ainfinityrecord) | `budget -> 'a BasicAlg.t * 'a mod_rep * int * int -> 'a a_inf_map list` |
| val | [`BasicAlgebra`](../sig/MAGMA_ALG_BAS.md#val-basicalgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * quiver * (path * 'a) list list -> 'a BasicAlg.t` |
| val | [`BasicAlgebraPGroup`](../sig/MAGMA_ALG_BAS.md#val-basicalgebrapgroup) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b list -> 'a BasicAlg.t` |
| val | [`CartanMatrix`](../sig/MAGMA_ALG_BAS.md#val-cartanmatrix) | `'a BasicAlg.t -> IntMat.t` |
| val | [`CohomologyRing`](../sig/MAGMA_ALG_BAS.md#val-cohomologyring) | `budget -> 'a BasicAlg.t * 'a mod_rep * int -> 'a cohom_ring` |
| val | [`CompactProjectiveResolution`](../sig/MAGMA_ALG_BAS.md#val-compactprojectiveresolution) | `budget -> 'a BasicAlg.t * 'a mod_rep * int -> 'a proj_res` |
| val | [`Dimension`](../sig/MAGMA_ALG_BAS.md#val-dimension) | `'a BasicAlg.t -> int` |
| val | [`Ext`](../sig/MAGMA_ALG_BAS.md#val-ext) | `budget -> 'a BasicAlg.t * 'a mod_rep * 'a mod_rep * int -> int * 'a vector vector list` |
| val | [`InjectiveModule`](../sig/MAGMA_ALG_BAS.md#val-injectivemodule) | `'a BasicAlg.t * int -> 'a mod_rep` |
| val | [`NumberOfProjectives`](../sig/MAGMA_ALG_BAS.md#val-numberofprojectives) | `'a BasicAlg.t -> int` |
| val | [`ProjectiveCover`](../sig/MAGMA_ALG_BAS.md#val-projectivecover) | `'a BasicAlg.t * 'a mod_rep -> 'a mod_rep * 'a vector vector * int vector` |
| val | [`ProjectiveModule`](../sig/MAGMA_ALG_BAS.md#val-projectivemodule) | `'a BasicAlg.t * int -> 'a mod_rep` |
| val | [`SimpleModule`](../sig/MAGMA_ALG_BAS.md#val-simplemodule) | `'a BasicAlg.t * int -> 'a mod_rep` |
| val | [`Tor`](../sig/MAGMA_ALG_BAS.md#val-tor) | `budget -> 'a BasicAlg.t * 'a mod_rep * 'a mod_rep * int -> int * 'a vector list` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_bas.sml; do not edit.</sub>
