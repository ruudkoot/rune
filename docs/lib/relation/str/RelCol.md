# structure RelCol

[Relation](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **RelCol**

|  |  |
| --- | --- |
| Signature | [`REL_COL`](../sig/REL_COL.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/relation/rel\_col.sml](../../../../lib/relation/rel_col.sml) |

## Synopsis

```sml
structure RelCol : REL_COL
```

Open extensible generative typed-column witnesses and unboxed columnar
vector stores with packed validity bitmaps.

## Members

What each means is on [`REL_COL`](../sig/REL_COL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`any_col`](../sig/REL_COL.md#type-any_col) | *a type of its own* |
| type | [`col`](../sig/REL_COL.md#type-col) | *a type of its own* |
| type | [`col_data`](../sig/REL_COL.md#type-col_data) | *a type of its own* |
| datatype | [`col_kind`](../sig/REL_COL.md#type-col_kind) | `KInt` &#124; `KInt64` &#124; `KReal` &#124; `KBool` &#124; `KString` &#124; `KDate` &#124; `KInstant` &#124; `KRational` &#124; `KList` &#124; `KCustom` |
| exception | [`NullValue`](../sig/REL_COL.md#exn-nullvalue) | `of string` |
| exception | [`TypeMismatch`](../sig/REL_COL.md#exn-typemismatch) | `of string` |
| val | [`any`](../sig/REL_COL.md#val-any) | `'a col -> any_col` |
| val | [`anyKind`](../sig/REL_COL.md#val-anykind) | `any_col -> col_kind` |
| val | [`anyName`](../sig/REL_COL.md#val-anyname) | `any_col -> string` |
| val | [`anyPrismId`](../sig/REL_COL.md#val-anyprismid) | `any_col -> int` |
| val | [`bool`](../sig/REL_COL.md#val-bool) | `string -> bool col` |
| val | [`custom`](../sig/REL_COL.md#val-custom) | `{name : string, ordHash : {compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string}} -> 'a col` |
| val | [`customTyped`](../sig/REL_COL.md#val-customtyped) | `{name : string, ordHash : {compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string}, typeName : string} -> 'a col` |
| val | [`dataKind`](../sig/REL_COL.md#val-datakind) | `col_data -> col_kind` |
| val | [`dataLen`](../sig/REL_COL.md#val-datalen) | `col_data -> int` |
| val | [`dataName`](../sig/REL_COL.md#val-dataname) | `col_data -> string` |
| val | [`date`](../sig/REL_COL.md#val-date) | `string -> CivilDate.t col` |
| val | [`fromList`](../sig/REL_COL.md#val-fromlist) | `'a col -> 'a list -> col_data` |
| val | [`fromOptList`](../sig/REL_COL.md#val-fromoptlist) | `'a col -> 'a option list -> col_data` |
| val | [`fromOptVector`](../sig/REL_COL.md#val-fromoptvector) | `'a col -> 'a option vector -> col_data` |
| val | [`fromRealVector`](../sig/REL_COL.md#val-fromrealvector) | `real col -> RealVector.vector -> col_data` |
| val | [`fromVector`](../sig/REL_COL.md#val-fromvector) | `'a col -> 'a vector -> col_data` |
| val | [`get`](../sig/REL_COL.md#val-get) | `'a col -> col_data * int -> 'a` |
| val | [`getOpt`](../sig/REL_COL.md#val-getopt) | `'a col -> col_data * int -> 'a option` |
| val | [`hasNulls`](../sig/REL_COL.md#val-hasnulls) | `col_data -> bool` |
| val | [`instant`](../sig/REL_COL.md#val-instant) | `string -> DateTime.instant col` |
| val | [`int`](../sig/REL_COL.md#val-int) | `string -> int col` |
| val | [`int64`](../sig/REL_COL.md#val-int64) | `string -> Int64.int col` |
| val | [`isNullAt`](../sig/REL_COL.md#val-isnullat) | `col_data * int -> bool` |
| val | [`kind`](../sig/REL_COL.md#val-kind) | `'a col -> col_kind` |
| val | [`kindToString`](../sig/REL_COL.md#val-kindtostring) | `col_kind -> string` |
| val | [`listOf`](../sig/REL_COL.md#val-listof) | `string * 'a col -> 'a list col` |
| val | [`name`](../sig/REL_COL.md#val-name) | `'a col -> string` |
| val | [`nullCount`](../sig/REL_COL.md#val-nullcount) | `col_data -> int` |
| val | [`ordHash`](../sig/REL_COL.md#val-ordhash) | `'a col -> {compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string}` |
| val | [`prismId`](../sig/REL_COL.md#val-prismid) | `'a col -> int` |
| val | [`rational`](../sig/REL_COL.md#val-rational) | `string -> Rational.t col` |
| val | [`real`](../sig/REL_COL.md#val-real) | `string -> real col` |
| val | [`rename`](../sig/REL_COL.md#val-rename) | `'a col * string -> 'a col` |
| val | [`renameAny`](../sig/REL_COL.md#val-renameany) | `any_col * string -> any_col` |
| val | [`showAt`](../sig/REL_COL.md#val-showat) | `col_data * int -> string` |
| val | [`showOptAt`](../sig/REL_COL.md#val-showoptat) | `col_data * int -> string option` |
| val | [`string`](../sig/REL_COL.md#val-string) | `string -> string col` |
| val | [`tabulate`](../sig/REL_COL.md#val-tabulate) | `'a col -> int -> (int -> 'a) -> col_data` |
| val | [`tabulateOpt`](../sig/REL_COL.md#val-tabulateopt) | `'a col -> int -> (int -> 'a option) -> col_data` |
| val | [`toList`](../sig/REL_COL.md#val-tolist) | `'a col -> col_data -> 'a list` |
| val | [`toOptList`](../sig/REL_COL.md#val-tooptlist) | `'a col -> col_data -> 'a option list` |
| val | [`toOptVector`](../sig/REL_COL.md#val-tooptvector) | `'a col -> col_data -> 'a option vector` |
| val | [`toRealVector`](../sig/REL_COL.md#val-torealvector) | `real col -> col_data -> RealVector.vector` |
| val | [`toVector`](../sig/REL_COL.md#val-tovector) | `'a col -> col_data -> 'a vector` |

---

<sub>Generated by runedoc from lib/relation/rel\_col.sml; do not edit.</sub>
