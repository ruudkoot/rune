# structure Rel

[Relation](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **Rel**

|  |  |
| --- | --- |
| Signature | [`REL`](../sig/REL.md) |
| Status | required |
| Members | 118 |
| Tests | not listed |
| Source | [lib/relation/rel.sml](../../../../lib/relation/rel.sml) |

## Synopsis

```sml
structure Rel : REL
```

Two-tier pure-SML '97 relational algebra and columnar DataFrame engine
([`Rel.t`](../sig/REL.md#type-t) unordered sets with Darwen FDs + [`Rel.ordered`](../sig/REL.md#type-ordered) explicit sequence
tier), relational-OLAP operators ([`groupingSets`](../sig/REL.md#val-groupingsets), [`rollup`](../sig/REL.md#val-rollup), [`cube`](../sig/REL.md#val-cube), typed
[`pivot`](../sig/REL.md#val-pivot)), zero-box scalar lookups, single-pass windowing, and unboxed
[`asofJoin`](../sig/REL.md#val-asofjoin).

## Members

What each means is on [`REL`](../sig/REL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`describe_row`](../sig/REL.md#type-describe_row) | `{col : string, count : int, maxStr : string option, mean : real option, minStr : string option, nullCount : int, std : real option}` |
| type | [`ordered`](../sig/REL.md#type-ordered) | *a type of its own* |
| datatype | [`pivot_agg`](../sig/REL.md#type-pivot_agg) | `PivotSum` &#124; `PivotMean` &#124; `PivotCount` &#124; `PivotMin` &#124; `PivotMax` &#124; `PivotFirst` &#124; `PivotLast` |
| type | [`row`](../sig/REL.md#type-row) | *a type of its own* |
| type | [`t`](../sig/REL.md#type-t) | *a type of its own* |
| exception | [`ColumnNotFound`](../sig/REL.md#exn-columnnotfound) | `of string` |
| exception | [`ExecError`](../sig/REL.md#exn-execerror) | `of string` |
| exception | [`KeyConflict`](../sig/REL.md#exn-keyconflict) | `of string` |
| exception | [`LengthMismatch`](../sig/REL.md#exn-lengthmismatch) | `of string` |
| exception | [`NaNKey`](../sig/REL.md#exn-nankey) | `of string` |
| exception | [`SchemaError`](../sig/REL.md#exn-schemaerror) | `of string` |
| val | [`addKey`](../sig/REL.md#val-addkey) | `RelCol.any_col list -> t -> t` |
| val | [`aggAll`](../sig/REL.md#val-aggall) | `RelExpr.agg list -> t -> t` |
| val | [`antijoin`](../sig/REL.md#val-antijoin) | `RelCol.any_col list -> t * t -> t` |
| val | [`asofJoin`](../sig/REL.md#val-asofjoin) | `{by : RelCol.any_col list, direction : 'a RelExpr.asof_dir, on : 'a RelCol.col} -> ordered * ordered -> ordered` |
| val | [`bcnfNormalize`](../sig/REL.md#val-bcnfnormalize) | `t -> t list` |
| val | [`buildHashIndex`](../sig/REL.md#val-buildhashindex) | `RelCol.any_col list -> t -> t` |
| val | [`buildOrderedIndex`](../sig/REL.md#val-buildorderedindex) | `'a RelCol.col -> t -> t` |
| val | [`colData`](../sig/REL.md#val-coldata) | `t * string -> RelCol.col_data` |
| val | [`colKind`](../sig/REL.md#val-colkind) | `t * string -> RelCol.col_kind` |
| val | [`colNames`](../sig/REL.md#val-colnames) | `t -> string list` |
| val | [`columns`](../sig/REL.md#val-columns) | `t -> RelCol.col_data list` |
| val | [`concat`](../sig/REL.md#val-concat) | `t list -> t` |
| val | [`crossJoinWithSuffix`](../sig/REL.md#val-crossjoinwithsuffix) | `{leftSuffix : string, rightSuffix : string} -> t * t -> t` |
| val | [`cube`](../sig/REL.md#val-cube) | `RelCol.any_col list -> RelExpr.agg list -> t -> t` |
| val | [`describe`](../sig/REL.md#val-describe) | `t -> describe_row list` |
| val | [`difference`](../sig/REL.md#val-difference) | `t * t -> t` |
| val | [`distinct`](../sig/REL.md#val-distinct) | `t -> t` |
| val | [`distinctOn`](../sig/REL.md#val-distincton) | `RelCol.any_col list -> t -> t` |
| val | [`divide`](../sig/REL.md#val-divide) | `t * t -> t` |
| val | [`dropCols`](../sig/REL.md#val-dropcols) | `string list -> t -> t` |
| val | [`dropMissing`](../sig/REL.md#val-dropmissing) | `t -> t` |
| val | [`dropMissingIn`](../sig/REL.md#val-dropmissingin) | `RelCol.any_col list -> t -> t` |
| val | [`empty`](../sig/REL.md#val-empty) | `RelCol.any_col list -> t` |
| val | [`emptyFromSpec`](../sig/REL.md#val-emptyfromspec) | `{cols : RelCol.any_col list, fds : FdSet.t, keyCols : RelCol.any_col list, rejectNaN : bool} -> t` |
| val | [`equijoin`](../sig/REL.md#val-equijoin) | `RelCol.any_col list -> t * t -> t` |
| val | [`equijoinOn`](../sig/REL.md#val-equijoinon) | `(string * string) list -> t * t -> t` |
| val | [`explain`](../sig/REL.md#val-explain) | `t -> string` |
| val | [`explode`](../sig/REL.md#val-explode) | `'a list RelCol.col * 'a RelCol.col -> t -> t` |
| val | [`explodeOuter`](../sig/REL.md#val-explodeouter) | `'a list RelCol.col * 'a RelCol.col -> t -> t` |
| val | [`extend`](../sig/REL.md#val-extend) | `'a RelCol.col * 'a RelExpr.t -> t -> t` |
| val | [`fds`](../sig/REL.md#val-fds) | `t -> FdSet.t` |
| val | [`fillMissing`](../sig/REL.md#val-fillmissing) | `'a RelCol.col * 'a -> t -> t` |
| val | [`filter`](../sig/REL.md#val-filter) | `bool RelExpr.t -> t -> t` |
| val | [`fromBackend`](../sig/REL.md#val-frombackend) | `RelPlan.backend_source -> t` |
| val | [`fromColumns`](../sig/REL.md#val-fromcolumns) | `RelCol.col_data list -> t` |
| val | [`fromColumnsRaw`](../sig/REL.md#val-fromcolumnsraw) | `{columns : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} -> t` |
| val | [`fromColumnsWithKey`](../sig/REL.md#val-fromcolumnswithkey) | `RelCol.any_col list -> RelCol.col_data list -> t` |
| val | [`fullJoin`](../sig/REL.md#val-fulljoin) | `RelCol.any_col list -> t * t -> t` |
| val | [`getCol`](../sig/REL.md#val-getcol) | `'a RelCol.col -> t -> 'a vector` |
| val | [`getColOpt`](../sig/REL.md#val-getcolopt) | `'a RelCol.col -> t -> 'a option vector` |
| val | [`groupBy`](../sig/REL.md#val-groupby) | `RelCol.any_col list -> RelExpr.agg list -> t -> t` |
| val | [`groupingSets`](../sig/REL.md#val-groupingsets) | `RelCol.any_col list list -> RelExpr.agg list -> t -> t` |
| val | [`hasCol`](../sig/REL.md#val-hascol) | `t * string -> bool` |
| val | [`hasHashIndex`](../sig/REL.md#val-hashashindex) | `t * string list -> bool` |
| val | [`hasOrderedIndex`](../sig/REL.md#val-hasorderedindex) | `t * string -> bool` |
| val | [`hstack`](../sig/REL.md#val-hstack) | `t list -> t` |
| val | [`intersect`](../sig/REL.md#val-intersect) | `t * t -> t` |
| val | [`isEmpty`](../sig/REL.md#val-isempty) | `t -> bool` |
| val | [`isSuperkey`](../sig/REL.md#val-issuperkey) | `RelCol.any_col list -> t -> bool` |
| val | [`keyCols`](../sig/REL.md#val-keycols) | `t -> string list list` |
| val | [`lastTelemetry`](../sig/REL.md#val-lasttelemetry) | `t -> {backendDetail : string, pushedCols : string list, pushedFilter : bool, pushedGroupBy : bool, pushedJoin : bool, pushedLimit : int option, rowsFetched : int}` |
| val | [`leftJoin`](../sig/REL.md#val-leftjoin) | `RelCol.any_col list -> t * t -> t` |
| val | [`limit`](../sig/REL.md#val-limit) | `int -> t -> t` |
| val | [`lookup`](../sig/REL.md#val-lookup) | `'a RelCol.col * 'a -> t -> t` |
| val | [`lookupDate`](../sig/REL.md#val-lookupdate) | `CivilDate.t RelCol.col * CivilDate.t -> t -> row list` |
| val | [`lookupInt`](../sig/REL.md#val-lookupint) | `int RelCol.col * int -> t -> row list` |
| val | [`lookupReal`](../sig/REL.md#val-lookupreal) | `real RelCol.col * real -> t -> row list` |
| val | [`lookupRow`](../sig/REL.md#val-lookuprow) | `'a RelCol.col * 'a -> t -> row option` |
| val | [`lookupRows`](../sig/REL.md#val-lookuprows) | `'a RelCol.col * 'a -> t -> row list` |
| val | [`lookupString`](../sig/REL.md#val-lookupstring) | `string RelCol.col * string -> t -> row list` |
| val | [`materialize`](../sig/REL.md#val-materialize) | `t -> t` |
| val | [`materializeWith`](../sig/REL.md#val-materializewith) | `{autoCyclicWcoj : bool, fuseFilters : bool, latticeRollup : bool, pruneProjections : bool, pushPredicates : bool, pushToBackends : bool} -> t -> t` |
| val | [`melt`](../sig/REL.md#val-melt) | `{idVars : RelCol.any_col list, valName : string, valueVars : RelCol.any_col list, varName : string} -> t -> t` |
| val | [`naturalJoin`](../sig/REL.md#val-naturaljoin) | `t * t -> t` |
| val | [`ncols`](../sig/REL.md#val-ncols) | `t -> int` |
| val | [`nrows`](../sig/REL.md#val-nrows) | `t -> int` |
| val | [`optimizePlan`](../sig/REL.md#val-optimizeplan) | `t -> RelPlan.plan` |
| val | [`orderBy`](../sig/REL.md#val-orderby) | `RelExpr.sort_spec list -> t -> ordered` |
| val | [`orderedColNames`](../sig/REL.md#val-orderedcolnames) | `ordered -> string list` |
| val | [`orderedGetCol`](../sig/REL.md#val-orderedgetcol) | `'a RelCol.col -> ordered -> 'a vector` |
| val | [`orderedGetColOpt`](../sig/REL.md#val-orderedgetcolopt) | `'a RelCol.col -> ordered -> 'a option vector` |
| val | [`orderedHead`](../sig/REL.md#val-orderedhead) | `int -> ordered -> ordered` |
| val | [`orderedNcols`](../sig/REL.md#val-orderedncols) | `ordered -> int` |
| val | [`orderedNrows`](../sig/REL.md#val-orderednrows) | `ordered -> int` |
| val | [`orderedSlice`](../sig/REL.md#val-orderedslice) | `int * int -> ordered -> ordered` |
| val | [`orderedTail`](../sig/REL.md#val-orderedtail) | `int -> ordered -> ordered` |
| val | [`pipe`](../sig/REL.md#val-pipe) | `'a * ('a -> 'b) -> 'b` |
| val | [`pivot`](../sig/REL.md#val-pivot) | `{agg : pivot_agg, columns : RelCol.any_col, index : RelCol.any_col list, values : RelCol.any_col} -> t -> t` |
| val | [`planOf`](../sig/REL.md#val-planof) | `t -> RelPlan.plan` |
| val | [`product`](../sig/REL.md#val-product) | `t * t -> t` |
| val | [`project`](../sig/REL.md#val-project) | `RelCol.any_col list -> t -> t` |
| val | [`projectDroppingKeys`](../sig/REL.md#val-projectdroppingkeys) | `RelCol.any_col list -> t -> t` |
| val | [`projectNames`](../sig/REL.md#val-projectnames) | `string list -> t -> t` |
| val | [`rangeInt`](../sig/REL.md#val-rangeint) | `int RelCol.col * int option * int option * {inclusiveHi : bool, inclusiveLo : bool} -> t -> row list` |
| val | [`rangeLookup`](../sig/REL.md#val-rangelookup) | `'a RelCol.col * 'a option * 'a option * {inclusiveHi : bool, inclusiveLo : bool} -> t -> t` |
| val | [`rangeRows`](../sig/REL.md#val-rangerows) | `'a RelCol.col * 'a option * 'a option * {inclusiveHi : bool, inclusiveLo : bool} -> t -> row list` |
| val | [`rejectNaN`](../sig/REL.md#val-rejectnan) | `t -> bool` |
| val | [`renameCols`](../sig/REL.md#val-renamecols) | `(string * string) list -> t -> t` |
| val | [`rightJoin`](../sig/REL.md#val-rightjoin) | `RelCol.any_col list -> t * t -> t` |
| val | [`rollup`](../sig/REL.md#val-rollup) | `RelCol.any_col list -> RelExpr.agg list -> t -> t` |
| val | [`rowAt`](../sig/REL.md#val-rowat) | `t * int -> row` |
| val | [`rowGet`](../sig/REL.md#val-rowget) | `'a RelCol.col -> row -> 'a` |
| val | [`rowGetOpt`](../sig/REL.md#val-rowgetopt) | `'a RelCol.col -> row -> 'a option` |
| val | [`sample`](../sig/REL.md#val-sample) | `{n : int, seed : int} -> t -> t` |
| val | [`schema`](../sig/REL.md#val-schema) | `t -> (string * RelCol.col_kind) list` |
| val | [`select`](../sig/REL.md#val-select) | `bool RelExpr.t -> t -> t` |
| val | [`semijoin`](../sig/REL.md#val-semijoin) | `RelCol.any_col list -> t * t -> t` |
| val | [`thetaJoin`](../sig/REL.md#val-thetajoin) | `bool RelExpr.t -> t * t -> t` |
| val | [`toRel`](../sig/REL.md#val-torel) | `ordered -> t` |
| val | [`union`](../sig/REL.md#val-union) | `t * t -> t` |
| val | [`unionAll`](../sig/REL.md#val-unionall) | `t * t -> t` |
| val | [`window`](../sig/REL.md#val-window) | `RelCol.any_col list -> RelExpr.sort_spec list -> RelExpr.win_spec list -> t -> ordered` |
| val | [`windowOrdered`](../sig/REL.md#val-windowordered) | `RelCol.any_col list -> RelExpr.win_spec list -> ordered -> ordered` |
| val | [`withCol`](../sig/REL.md#val-withcol) | `'a RelCol.col * 'a RelExpr.t -> t -> t` |
| val | [`withCols`](../sig/REL.md#val-withcols) | `RelPlan.proj_item list -> t -> t` |
| val | [`withFds`](../sig/REL.md#val-withfds) | `FdSet.t -> t -> t` |
| val | [`withRejectNaN`](../sig/REL.md#val-withrejectnan) | `bool -> t -> t` |

---

<sub>Generated by runedoc from lib/relation/rel.sml; do not edit.</sub>
