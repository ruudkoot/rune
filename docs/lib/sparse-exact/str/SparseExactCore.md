# structure SparseExactCore

[Exact Sparse Linear Algebra Core](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SparseExactCore**

|  |  |
| --- | --- |
| Signature | [`SPARSE_EXACT_CORE`](../sig/SPARSE_EXACT_CORE.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/sparse/exact/sparse\_exact\_core.sml](../../../../lib/sparse/exact/sparse_exact_core.sml) |

## Synopsis

```sml
structure SparseExactCore :> SPARSE_EXACT_CORE
```

Pure, lightweight exact sparse linear algebra over [`RingCtx`](../../math/algebra/str/RingCtx.md): immutable
0-based CSR storage, Gustavson SpGEMM, Markowitz-pivoted exact sparse LU
and RREF, structured Gaussian elimination, scalar and block Wiedemann
(including 64-bit bit-packed GF(2) Block Wiedemann), exact Dixon p-adic
lifting, and sparse exact integer row HNF, ascending SNF elementary
divisors, and modular linear solvers.

## Members

What each means is on [`SPARSE_EXACT_CORE`](../sig/SPARSE_EXACT_CORE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/SPARSE_EXACT_CORE.md#type-budget) | `{maxFillFactor : int, maxIters : int, maxNnz : int}` |
| type | [`csr`](../sig/SPARSE_EXACT_CORE.md#type-csr) | *a type of its own* |
| type | [`lu_result`](../sig/SPARSE_EXACT_CORE.md#type-lu_result) | `{colPerm : int vector, l : 'a csr, pivSign : int, rank : int, rowPerm : int vector, u : 'a csr}` |
| val | [`add`](../sig/SPARSE_EXACT_CORE.md#val-add) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a csr * 'a csr -> 'a csr` |
| val | [`blockWiedemannGf2Nullspace`](../sig/SPARSE_EXACT_CORE.md#val-blockwiedemanngf2nullspace) | `budget -> {maxBasis : int} -> Random.gen * bool csr -> bool vector list * Random.gen` |
| val | [`blockWiedemannNullspaceLeft`](../sig/SPARSE_EXACT_CORE.md#val-blockwiedemannnullspaceleft) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {blockSize : int, maxBasis : int} -> Random.gen * 'a csr -> 'a vector list * Random.gen` |
| val | [`cols`](../sig/SPARSE_EXACT_CORE.md#val-cols) | `'a csr -> int` |
| val | [`defaultBudget`](../sig/SPARSE_EXACT_CORE.md#val-defaultbudget) | `budget` |
| val | [`det`](../sig/SPARSE_EXACT_CORE.md#val-det) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> 'a` |
| val | [`dixonSolveInt`](../sig/SPARSE_EXACT_CORE.md#val-dixonsolveint) | `budget -> IntInf.int csr * IntInf.int vector -> Rational.t vector option` |
| val | [`dixonSolveRat`](../sig/SPARSE_EXACT_CORE.md#val-dixonsolverat) | `budget -> Rational.t csr * Rational.t vector -> Rational.t vector option` |
| val | [`echelonForm`](../sig/SPARSE_EXACT_CORE.md#val-echelonform) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> {echelon : 'a csr, pivots : int vector, rank : int}` |
| val | [`fromTriplets`](../sig/SPARSE_EXACT_CORE.md#val-fromtriplets) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> {cols : int, entries : (int * int * 'a) list, rows : int} -> 'a csr` |
| val | [`leftNullspace`](../sig/SPARSE_EXACT_CORE.md#val-leftnullspace) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> 'a vector list` |
| val | [`markowitzLu`](../sig/SPARSE_EXACT_CORE.md#val-markowitzlu) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> 'a lu_result` |
| val | [`modularSolution`](../sig/SPARSE_EXACT_CORE.md#val-modularsolution) | `budget -> IntInf.int csr * IntInf.int vector * IntInf.int -> IntInf.int vector option` |
| val | [`mul`](../sig/SPARSE_EXACT_CORE.md#val-mul) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a csr * 'a csr -> 'a csr` |
| val | [`nnz`](../sig/SPARSE_EXACT_CORE.md#val-nnz) | `'a csr -> int` |
| val | [`rank`](../sig/SPARSE_EXACT_CORE.md#val-rank) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> int` |
| val | [`rightNullspace`](../sig/SPARSE_EXACT_CORE.md#val-rightnullspace) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> 'a vector list` |
| val | [`rows`](../sig/SPARSE_EXACT_CORE.md#val-rows) | `'a csr -> int` |
| val | [`scale`](../sig/SPARSE_EXACT_CORE.md#val-scale) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a * 'a csr -> 'a csr` |
| val | [`solveAllLeft`](../sig/SPARSE_EXACT_CORE.md#val-solveallleft) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr * 'a vector -> {nullBasis : 'a vector list, particular : 'a vector} option` |
| val | [`solveLeft`](../sig/SPARSE_EXACT_CORE.md#val-solveleft) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr * 'a vector -> 'a vector option` |
| val | [`sparseHnfInt`](../sig/SPARSE_EXACT_CORE.md#val-sparsehnfint) | `budget -> IntInf.int csr -> IntInf.int csr` |
| val | [`sparseSnfInt`](../sig/SPARSE_EXACT_CORE.md#val-sparsesnfint) | `budget -> IntInf.int csr -> IntInf.int list` |
| val | [`spmvLeft`](../sig/SPARSE_EXACT_CORE.md#val-spmvleft) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a vector * 'a csr -> 'a vector` |
| val | [`spmvRight`](../sig/SPARSE_EXACT_CORE.md#val-spmvright) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a csr * 'a vector -> 'a vector` |
| val | [`structuredGe`](../sig/SPARSE_EXACT_CORE.md#val-structuredge) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a csr -> {elimOrder : int vector, reduced : 'a csr}` |
| val | [`sub`](../sig/SPARSE_EXACT_CORE.md#val-sub) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a csr * int * int -> 'a` |
| val | [`subMat`](../sig/SPARSE_EXACT_CORE.md#val-submat) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a csr * 'a csr -> 'a csr` |
| val | [`toTriplets`](../sig/SPARSE_EXACT_CORE.md#val-totriplets) | `'a csr -> (int * int * 'a) list` |
| val | [`transpose`](../sig/SPARSE_EXACT_CORE.md#val-transpose) | `'a csr -> 'a csr` |
| val | [`wiedemannSolveLeft`](../sig/SPARSE_EXACT_CORE.md#val-wiedemannsolveleft) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> Random.gen * 'a csr * 'a vector -> 'a vector option * Random.gen` |

---

<sub>Generated by runedoc from lib/sparse/exact/sparse\_exact\_core.sml; do not edit.</sub>
