# structure MathTables

[Math Data](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MathTables**

|  |  |
| --- | --- |
| Signature | [`MATH_TABLES`](../sig/MATH_TABLES.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/math/data/math\_tables.sml](../../../../../lib/math/data/math_tables.sml) |

## Synopsis

```sml
structure MathTables :> MATH_TABLES
```

## Members

What each means is on [`MATH_TABLES`](../sig/MATH_TABLES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bklc_hook`](../sig/MATH_TABLES.md#type-bklc_hook) | `IntInf.int * int * int -> {genRowsOpt : IntInf.int vector vector option, lowerBound : int, upperBound : int} option` |
| type | [`conway_hook`](../sig/MATH_TABLES.md#type-conway_hook) | `IntInf.int * int -> IntInf.int vector option` |
| type | [`ell_entry_raw`](../sig/MATH_TABLES.md#type-ell_entry_raw) | `{generators : (Rational.t * Rational.t) list, model : Rational.t list, name : string}` |
| type | [`ell_hook`](../sig/MATH_TABLES.md#type-ell_hook) | `int -> ell_entry_raw list option` |
| type | [`gal_hook`](../sig/MATH_TABLES.md#type-gal_hook) | `{readBytes : string -> Word8Vector.vector option, readNames : int -> string vector option, readPolText : int * int * string -> string option}` |
| type | [`lmfdb_hook`](../sig/MATH_TABLES.md#type-lmfdb_hook) | `string * string -> (string * string) list option` |
| type | [`nf_hook`](../sig/MATH_TABLES.md#type-nf_hook) | `{readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option, readNfTable : string -> (IntInf.int vector * IntInf.int) list option, readQtExprs : int * int * IntInf.int -> IntInf.int vector list option}` |
| type | [`perm_db_hook`](../sig/MATH_TABLES.md#type-perm_db_hook) | `{countOfDegree : int -> int option, loadGens : int * int -> {gens : int vector list, name : string, order : IntInf.int} option}` |
| type | [`polytope_hook`](../sig/MATH_TABLES.md#type-polytope_hook) | `int * int -> IntInf.int vector vector option` |
| type | [`sea_hook`](../sig/MATH_TABLES.md#type-sea_hook) | `int -> IntInf.int vector vector option` |
| type | [`small_group_hook`](../sig/MATH_TABLES.md#type-small_group_hook) | `{countOfOrder : int -> int option, loadSpec : int * int -> MathData.datum option}` |
| val | [`bklcHook`](../sig/MATH_TABLES.md#val-bklchook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> bklc_hook` |
| val | [`conwayHook`](../sig/MATH_TABLES.md#val-conwayhook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> conway_hook` |
| val | [`ellHook`](../sig/MATH_TABLES.md#val-ellhook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> ell_hook` |
| val | [`galHook`](../sig/MATH_TABLES.md#val-galhook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> gal_hook` |
| val | [`lmfdbHook`](../sig/MATH_TABLES.md#val-lmfdbhook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> lmfdb_hook` |
| val | [`nfHook`](../sig/MATH_TABLES.md#val-nfhook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> nf_hook` |
| val | [`polytopeHook`](../sig/MATH_TABLES.md#val-polytopehook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> polytope_hook` |
| val | [`primGroupHook`](../sig/MATH_TABLES.md#val-primgrouphook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> perm_db_hook` |
| val | [`seaHook`](../sig/MATH_TABLES.md#val-seahook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> sea_hook` |
| val | [`smallGroupHook`](../sig/MATH_TABLES.md#val-smallgrouphook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> small_group_hook` |
| val | [`transGroupHook`](../sig/MATH_TABLES.md#val-transgrouphook) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} -> perm_db_hook` |

---

<sub>Generated by runedoc from lib/math/data/math\_tables.sml; do not edit.</sub>
