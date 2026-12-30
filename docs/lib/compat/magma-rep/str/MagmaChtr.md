# structure MagmaChtr

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaChtr**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CHTR`](../sig/MAGMA_CHTR.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_chtr.sml](../../../../../lib/compat/magma/rep/magma_chtr.sml) |

## Synopsis

```sml
structure MagmaChtr :> MAGMA_CHTR where type 'g table = 'g CharTable.t and type chtr = CharTable.char_elt and type 'g brauer_table = 'g CharTable.brauer_table
```

Typed Magma V2.30 finite-group character facade (`H100`: `AlgChtr`),
dispatching directly to [`CharTable`](../../../math/rep/str/CharTable.md).

## Members

What each means is on [`MAGMA_CHTR`](../sig/MAGMA_CHTR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`brauer_table`](../sig/MAGMA_CHTR.md#type-brauer_table) | `{blocks : p_block list, cartanMatrix : IntMat.t, decompositionMatrix : IntMat.t, irreducibles : CharTable.char_elt vector, pRegularClasses : int vector, prime : IntInf.int}` |
| type | [`budget`](../sig/MAGMA_CHTR.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`chtr`](../sig/MAGMA_CHTR.md#type-chtr) | `CharTable.char_elt` |
| type | [`cyc_val`](../sig/MAGMA_CHTR.md#type-cyc_val) | `{coeffs : Rational.t vector, conductor : int}` |
| type | [`p_block`](../sig/MAGMA_CHTR.md#type-p_block) | `{blockId : int, brauerIndices : int list, defect : int, ordinaryIndices : int list}` |
| type | [`table`](../sig/MAGMA_CHTR.md#type-table) | `'a CharTable.t` |
| val | [`Blocks`](../sig/MAGMA_CHTR.md#val-blocks) | `unit brauer_table -> p_block list` |
| val | [`BrauerCharacterTable`](../sig/MAGMA_CHTR.md#val-brauercharactertable) | `budget -> 'a CharTable.t * IntInf.int * Random.gen -> unit brauer_table * Random.gen` |
| val | [`CartanMatrix`](../sig/MAGMA_CHTR.md#val-cartanmatrix) | `unit brauer_table -> IntMat.t` |
| val | [`Centre`](../sig/MAGMA_CHTR.md#val-centre) | `'a CharTable.t * CharTable.char_elt -> int list` |
| val | [`CharacterDegrees`](../sig/MAGMA_CHTR.md#val-characterdegrees) | `'a CharTable.t -> (int * int) list` |
| val | [`CharacterTable`](../sig/MAGMA_CHTR.md#val-charactertable) | `budget -> {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a list -> 'a CharTable.t` |
| val | [`CharacterTablePerm`](../sig/MAGMA_CHTR.md#val-charactertableperm) | `budget -> Perm.t list -> Perm.t CharTable.t` |
| val | [`Decomposition`](../sig/MAGMA_CHTR.md#val-decomposition) | `'a CharTable.t * CharTable.char_elt -> (int * IntInf.int) list` |
| val | [`DecompositionMatrix`](../sig/MAGMA_CHTR.md#val-decompositionmatrix) | `unit brauer_table -> IntMat.t` |
| val | [`Determinant`](../sig/MAGMA_CHTR.md#val-determinant) | `'a CharTable.t * CharTable.char_elt -> CharTable.char_elt` |
| val | [`GaloisConjugate`](../sig/MAGMA_CHTR.md#val-galoisconjugate) | `'a CharTable.t * CharTable.char_elt * int -> CharTable.char_elt` |
| val | [`Indicator`](../sig/MAGMA_CHTR.md#val-indicator) | `'a CharTable.t * CharTable.char_elt -> int` |
| val | [`Induction`](../sig/MAGMA_CHTR.md#val-induction) | `'a CharTable.t * 'b CharTable.t * ('a -> 'b) * CharTable.char_elt -> CharTable.char_elt` |
| val | [`InnerProduct`](../sig/MAGMA_CHTR.md#val-innerproduct) | `'a CharTable.t * CharTable.char_elt * CharTable.char_elt -> cyc_val` |
| val | [`Irreducibles`](../sig/MAGMA_CHTR.md#val-irreducibles) | `'a CharTable.t -> CharTable.char_elt vector` |
| val | [`IsIrreducible`](../sig/MAGMA_CHTR.md#val-isirreducible) | `'a CharTable.t * CharTable.char_elt -> bool` |
| val | [`Kernel`](../sig/MAGMA_CHTR.md#val-kernel) | `'a CharTable.t * CharTable.char_elt -> int list` |
| val | [`PermutationCharacter`](../sig/MAGMA_CHTR.md#val-permutationcharacter) | `'a CharTable.t * ('a -> int) -> CharTable.char_elt` |
| val | [`RationalCharacterTable`](../sig/MAGMA_CHTR.md#val-rationalcharactertable) | `budget -> 'a CharTable.t -> IntInf.int vector vector * int vector * int vector` |
| val | [`Restriction`](../sig/MAGMA_CHTR.md#val-restriction) | `'a CharTable.t * 'b CharTable.t * ('b -> 'a) * CharTable.char_elt -> CharTable.char_elt` |
| val | [`SchurIndex`](../sig/MAGMA_CHTR.md#val-schurindex) | `budget -> 'a CharTable.t * int -> int * (IntInf.int * int) list * int` |
| val | [`Symmetrization`](../sig/MAGMA_CHTR.md#val-symmetrization) | `'a CharTable.t * CharTable.char_elt * int list -> CharTable.char_elt` |
| val | [`TensorProduct`](../sig/MAGMA_CHTR.md#val-tensorproduct) | `CharTable.char_elt * CharTable.char_elt -> CharTable.char_elt` |

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_chtr.sml; do not edit.</sub>
