# structure SparseMatBridge

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SparseMatBridge**

|  |  |
| --- | --- |
| Signature | [`SPARSE_MAT_BRIDGE`](../sig/SPARSE_MAT_BRIDGE.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/math/linalg/sparse\_mat\_bridge.sml](../../../../../lib/math/linalg/sparse_mat_bridge.sml) |

## Synopsis

```sml
structure SparseMatBridge :> SPARSE_MAT_BRIDGE
```

Interoperability bridge between dense [`IntMat`](../str/IntMat.md), [`RatMat`](../str/RatMat.md), and [`MatCtx`](../str/MatCtx.md)
matrices and exact sparse [`SparseExactCore.csr`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#type-csr) matrices, plus Magma-style
row-vector sparse matrix helpers (Magma V2.30 Chapter `H28`).

## Members

What each means is on [`SPARSE_MAT_BRIDGE`](../sig/SPARSE_MAT_BRIDGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`clearDenomCsr`](../sig/SPARSE_MAT_BRIDGE.md#val-cleardenomcsr) | `Rational.t SparseExactCore.csr -> IntInf.int SparseExactCore.csr * IntInf.int` |
| val | [`csrToIntMat`](../sig/SPARSE_MAT_BRIDGE.md#val-csrtointmat) | `IntInf.int SparseExactCore.csr -> IntMat.t` |
| val | [`csrToMatCtx`](../sig/SPARSE_MAT_BRIDGE.md#val-csrtomatctx) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr -> 'a vector vector` |
| val | [`csrToRatMat`](../sig/SPARSE_MAT_BRIDGE.md#val-csrtoratmat) | `Rational.t SparseExactCore.csr -> RatMat.t` |
| val | [`density`](../sig/SPARSE_MAT_BRIDGE.md#val-density) | `'a SparseExactCore.csr -> Rational.t` |
| val | [`diagonal`](../sig/SPARSE_MAT_BRIDGE.md#val-diagonal) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a vector -> 'a SparseExactCore.csr` |
| val | [`directSum`](../sig/SPARSE_MAT_BRIDGE.md#val-directsum) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr` |
| val | [`echelonForm`](../sig/SPARSE_MAT_BRIDGE.md#val-echelonform) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr -> {echelon : 'a SparseExactCore.csr, pivots : int vector, rank : int}` |
| val | [`equal`](../sig/SPARSE_MAT_BRIDGE.md#val-equal) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> bool` |
| val | [`hnfInt`](../sig/SPARSE_MAT_BRIDGE.md#val-hnfint) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> IntInf.int SparseExactCore.csr -> IntInf.int SparseExactCore.csr` |
| val | [`horizontalJoin`](../sig/SPARSE_MAT_BRIDGE.md#val-horizontaljoin) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr` |
| val | [`identity`](../sig/SPARSE_MAT_BRIDGE.md#val-identity) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> int -> 'a SparseExactCore.csr` |
| val | [`intCsrToRatCsr`](../sig/SPARSE_MAT_BRIDGE.md#val-intcsrtoratcsr) | `IntInf.int SparseExactCore.csr -> Rational.t SparseExactCore.csr` |
| val | [`intMatToCsr`](../sig/SPARSE_MAT_BRIDGE.md#val-intmattocsr) | `IntMat.t -> IntInf.int SparseExactCore.csr` |
| val | [`kronecker`](../sig/SPARSE_MAT_BRIDGE.md#val-kronecker) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> 'a SparseExactCore.csr` |
| val | [`leftKernel`](../sig/SPARSE_MAT_BRIDGE.md#val-leftkernel) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr -> 'a SparseExactCore.csr` |
| val | [`leftKernelInt`](../sig/SPARSE_MAT_BRIDGE.md#val-leftkernelint) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> IntInf.int SparseExactCore.csr -> IntInf.int SparseExactCore.csr` |
| val | [`matCtxToCsr`](../sig/SPARSE_MAT_BRIDGE.md#val-matctxtocsr) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a vector vector -> 'a SparseExactCore.csr` |
| val | [`matCtxToCsrDims`](../sig/SPARSE_MAT_BRIDGE.md#val-matctxtocsrdims) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> int * int * 'a vector vector -> 'a SparseExactCore.csr` |
| val | [`modularSolution`](../sig/SPARSE_MAT_BRIDGE.md#val-modularsolution) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> IntInf.int SparseExactCore.csr * IntInf.int vector * IntInf.int -> IntInf.int vector option` |
| val | [`rank`](../sig/SPARSE_MAT_BRIDGE.md#val-rank) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr -> int` |
| val | [`ratMatToCsr`](../sig/SPARSE_MAT_BRIDGE.md#val-ratmattocsr) | `RatMat.t -> Rational.t SparseExactCore.csr` |
| val | [`rowSpace`](../sig/SPARSE_MAT_BRIDGE.md#val-rowspace) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr -> 'a SparseExactCore.csr` |
| val | [`snfInt`](../sig/SPARSE_MAT_BRIDGE.md#val-snfint) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> IntInf.int SparseExactCore.csr -> IntInf.int list` |
| val | [`solveAllLeft`](../sig/SPARSE_MAT_BRIDGE.md#val-solveallleft) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr * 'a vector -> {nullBasis : 'a vector list, particular : 'a vector} option` |
| val | [`solveLeft`](../sig/SPARSE_MAT_BRIDGE.md#val-solveleft) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr * 'a vector -> 'a vector option` |
| val | [`solveMatLeft`](../sig/SPARSE_MAT_BRIDGE.md#val-solvematleft) | `{maxFillFactor : int, maxIters : int, maxNnz : int} -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> 'a SparseExactCore.csr option` |
| val | [`submatrix`](../sig/SPARSE_MAT_BRIDGE.md#val-submatrix) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr * {colStart : int, numCols : int, numRows : int, rowStart : int} -> 'a SparseExactCore.csr` |
| val | [`verticalJoin`](../sig/SPARSE_MAT_BRIDGE.md#val-verticaljoin) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr` |
| val | [`zero`](../sig/SPARSE_MAT_BRIDGE.md#val-zero) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> int * int -> 'a SparseExactCore.csr` |

---

<sub>Generated by runedoc from lib/math/linalg/sparse\_mat\_bridge.sml; do not edit.</sub>
