# structure SymRep

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SymRep**

|  |  |
| --- | --- |
| Signature | [`SYM_REP`](../sig/SYM_REP.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/math/rep/sym\_rep.sml](../../../../../lib/math/rep/sym_rep.sml) |

## Synopsis

```sml
structure SymRep :> SYM_REP
```

## Members

What each means is on [`SYM_REP`](../sig/SYM_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alt_rep_result`](../sig/SYM_REP.md#type-alt_rep_result) | `{closure : Rational.t AlgClosure.closure, isSplit : bool, n : int, partition : partition, reps : {dim : int, evalPerm : Perm.t -> Rational.t AlgClosure.elt vector vector} list}` |
| type | [`budget`](../sig/SYM_REP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`partition`](../sig/SYM_REP.md#type-partition) | `int list` |
| type | [`quad_val`](../sig/SYM_REP.md#type-quad_val) | `{radicand : IntInf.int, ratPart : Rational.t, sqrtPart : Rational.t}` |
| type | [`specht_rep`](../sig/SYM_REP.md#type-specht_rep) | `{adjacentTranspositions : 'a vector vector vector, dim : int, evalPerm : Perm.t -> 'a vector vector, form : young_form, n : int, partition : partition, tableaux : tableau vector}` |
| type | [`tableau`](../sig/SYM_REP.md#type-tableau) | `partition list` |
| datatype | [`young_form`](../sig/SYM_REP.md#type-young_form) | `NaturalForm` &#124; `SeminormalForm` &#124; `OrthogonalForm` |
| val | [`altCharacterSplit`](../sig/SYM_REP.md#val-altcharactersplit) | `partition * Perm.t -> {isSplit : bool, minusVal : quad_val, plusVal : quad_val}` |
| val | [`altRepresentation`](../sig/SYM_REP.md#val-altrepresentation) | `budget -> Rational.t AlgClosure.closure * partition -> alt_rep_result` |
| val | [`axialDistance`](../sig/SYM_REP.md#val-axialdistance) | `tableau * int * int -> int` |
| val | [`branchingDown`](../sig/SYM_REP.md#val-branchingdown) | `partition -> tableau` |
| val | [`branchingUp`](../sig/SYM_REP.md#val-branchingup) | `partition -> tableau` |
| val | [`characterOfPerm`](../sig/SYM_REP.md#val-characterofperm) | `partition * Perm.t -> IntInf.int` |
| val | [`conjugatePartition`](../sig/SYM_REP.md#val-conjugatepartition) | `partition -> partition` |
| val | [`hookLengthDimension`](../sig/SYM_REP.md#val-hooklengthdimension) | `partition -> IntInf.int` |
| val | [`hookLengths`](../sig/SYM_REP.md#val-hooklengths) | `partition -> tableau` |
| val | [`isPartition`](../sig/SYM_REP.md#val-ispartition) | `partition -> bool` |
| val | [`isSelfConjugate`](../sig/SYM_REP.md#val-isselfconjugate) | `partition -> bool` |
| val | [`kroneckerCoeff`](../sig/SYM_REP.md#val-kroneckercoeff) | `budget -> partition * partition * partition -> IntInf.int` |
| val | [`littlewoodRichardson`](../sig/SYM_REP.md#val-littlewoodrichardson) | `budget -> partition * partition * partition -> IntInf.int` |
| val | [`murnaghanNakayama`](../sig/SYM_REP.md#val-murnaghannakayama) | `partition * partition -> IntInf.int` |
| val | [`partitionWeight`](../sig/SYM_REP.md#val-partitionweight) | `partition -> int` |
| val | [`partitions`](../sig/SYM_REP.md#val-partitions) | `int -> tableau` |
| val | [`spechtOverField`](../sig/SYM_REP.md#val-spechtoverfield) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * partition -> 'a specht_rep` |
| val | [`standardTableaux`](../sig/SYM_REP.md#val-standardtableaux) | `budget -> partition -> tableau vector` |
| val | [`symmetricCharacterTable`](../sig/SYM_REP.md#val-symmetriccharactertable) | `budget -> int -> {partitions : partition vector, table : IntMat.t}` |
| val | [`verifySymmetricRelations`](../sig/SYM_REP.md#val-verifysymmetricrelations) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a specht_rep -> bool` |
| val | [`youngNatural`](../sig/SYM_REP.md#val-youngnatural) | `budget -> partition -> IntInf.int specht_rep` |
| val | [`youngOrthogonal`](../sig/SYM_REP.md#val-youngorthogonal) | `budget -> Rational.t AlgClosure.closure * partition -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep` |
| val | [`youngSeminormal`](../sig/SYM_REP.md#val-youngseminormal) | `budget -> partition -> Rational.t specht_rep` |

---

<sub>Generated by runedoc from lib/math/rep/sym\_rep.sml; do not edit.</sub>
