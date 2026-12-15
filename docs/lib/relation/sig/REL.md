# signature REL

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 118 of 118 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_sig.sml](../../../../lib/relation/rel_sig.sml) |

## Synopsis

```sml
signature REL
structure Rel : REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Rel`](../str/Rel.md) | Two-tier pure-SML '97 relational algebra and columnar DataFrame engine ([`Rel.t`](#type-t) unordered sets with Darwen FDs + [`Rel.ordered`](#type-ordered) explicit sequence tier), relational-OLAP operators ([`groupingSets`](#val-groupingsets), [`rollup`](#val-rollup), [`cube`](#val-cube), typed [`pivot`](#val-pivot)), zero-box scalar lookups, single-pass windowing, and unboxed [`asofJoin`](#val-asofjoin). | [lib/relation/rel.sml](../../../../lib/relation/rel.sml) |

Two-tier pure-SML '97 relational algebra and columnar DataFrame engine
([`Rel.t`](#type-t) unordered sets with Darwen FDs + [`Rel.ordered`](#type-ordered) explicit sequence
tier), relational-OLAP operators ([`groupingSets`](#val-groupingsets), [`rollup`](#val-rollup), [`cube`](#val-cube), typed
[`pivot`](#val-pivot)), zero-box scalar lookups, single-pass windowing, and unboxed
[`asofJoin`](#val-asofjoin).

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Construction &amp; Materialization](#construction--materialization) &middot;
[Inspection, Row Access &amp; Plan Diagnostics](#inspection-row-access--plan-diagnostics) &middot;
[Functional Dependencies, Candidate Keys &amp; Normalization](#functional-dependencies-candidate-keys--normalization) &middot;
[Tier-1 Unordered Relational Algebra (0 Silent Safety Gaps)](#tier-1-unordered-relational-algebra-0-silent-safety-gaps) &middot;
[Grouping &amp; Relational-OLAP Substrate (\`GROUPING SETS\`, \`ROLLUP\`, \`CUBE\`)](#grouping--relational-olap-substrate-grouping-sets-rollup-cube) &middot;
[Zero-Box Scalar Lookups &amp; Adaptive Memoized Indexes](#zero-box-scalar-lookups--adaptive-memoized-indexes) &middot;
[Tier-2 Ordered Relation, Fused Single-Pass Windowing &amp; Unboxed \`asofJoin\`](#tier-2-ordered-relation-fused-single-pass-windowing--unboxed-asofjoin) &middot;
[DataFrame Wrangling](#dataframe-wrangling)

## Interface

<pre>
signature REL =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-ordered">ordered</a>
  type <a href="#type-row">row</a>
  datatype <a href="#type-pivot_agg">pivot_agg</a> =
      <a href="#con-pivotsum">PivotSum</a>
    | <a href="#con-pivotmean">PivotMean</a>
    | <a href="#con-pivotcount">PivotCount</a>
    | <a href="#con-pivotmin">PivotMin</a>
    | <a href="#con-pivotmax">PivotMax</a>
    | <a href="#con-pivotfirst">PivotFirst</a>
    | <a href="#con-pivotlast">PivotLast</a>
  type <a href="#type-describe_row">describe_row</a> = {
    <a href="#fld-describe_row.col">col</a> : string,
    <a href="#fld-describe_row.count">count</a> : int,
    <a href="#fld-describe_row.nullcount">nullCount</a> : int,
    <a href="#fld-describe_row.mean">mean</a> : real option,
    <a href="#fld-describe_row.std">std</a> : real option,
    <a href="#fld-describe_row.minstr">minStr</a> : string option,
    <a href="#fld-describe_row.maxstr">maxStr</a> : string option
  }
  exception <a href="#exn-columnnotfound">ColumnNotFound</a> of string
  exception <a href="#exn-lengthmismatch">LengthMismatch</a> of string
  exception <a href="#exn-keyconflict">KeyConflict</a> of string
  exception <a href="#exn-nankey">NaNKey</a> of string
  exception <a href="#exn-schemaerror">SchemaError</a> of string
  exception <a href="#exn-execerror">ExecError</a> of string
  val <a href="#val-empty">empty</a> : RelCol.any_col list -&gt; t
  val <a href="#val-emptyfromspec">emptyFromSpec</a> : {<a href="#fld-emptyfromspec.cols">cols</a> : RelCol.any_col list, <a href="#fld-emptyfromspec.keycols">keyCols</a> : RelCol.any_col list,
                       <a href="#fld-emptyfromspec.fds">fds</a> : FdSet.t, <a href="#fld-emptyfromspec.rejectnan">rejectNaN</a> : bool} -&gt; t
  val <a href="#val-fromcolumns">fromColumns</a> : RelCol.col_data list -&gt; t
  val <a href="#val-fromcolumnswithkey">fromColumnsWithKey</a> : RelCol.any_col list -&gt; RelCol.col_data list -&gt; t
  val <a href="#val-fromcolumnsraw">fromColumnsRaw</a> : {<a href="#fld-fromcolumnsraw.columns">columns</a> : RelCol.col_data list, <a href="#fld-fromcolumnsraw.fds">fds</a> : FdSet.t, <a href="#fld-fromcolumnsraw.rejectnan">rejectNaN</a> : bool} -&gt; t
  val <a href="#val-frombackend">fromBackend</a> : RelPlan.backend_source -&gt; t
  val <a href="#val-materialize">materialize</a> : t -&gt; t
  val <a href="#val-materializewith">materializeWith</a> : RelPlan.opt_config -&gt; t -&gt; t
  val <a href="#val-nrows">nrows</a> : t -&gt; int
  val <a href="#val-ncols">ncols</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-schema">schema</a> : t -&gt; (string * RelCol.col_kind) list
  val <a href="#val-colnames">colNames</a> : t -&gt; string list
  val <a href="#val-hascol">hasCol</a> : t * string -&gt; bool
  val <a href="#val-colkind">colKind</a> : t * string -&gt; RelCol.col_kind
  val <a href="#val-coldata">colData</a> : t * string -&gt; RelCol.col_data
  val <a href="#val-columns">columns</a> : t -&gt; RelCol.col_data list
  val <a href="#val-getcol">getCol</a> : 'a RelCol.col -&gt; t -&gt; 'a vector
  val <a href="#val-getcolopt">getColOpt</a> : 'a RelCol.col -&gt; t -&gt; 'a option vector
  val <a href="#val-rowat">rowAt</a> : t * int -&gt; row
  val <a href="#val-rowget">rowGet</a> : 'a RelCol.col -&gt; row -&gt; 'a
  val <a href="#val-rowgetopt">rowGetOpt</a> : 'a RelCol.col -&gt; row -&gt; 'a option
  val <a href="#val-limit">limit</a> : int -&gt; t -&gt; t
  val <a href="#val-planof">planOf</a> : t -&gt; RelPlan.plan
  val <a href="#val-optimizeplan">optimizePlan</a> : t -&gt; RelPlan.plan
  val <a href="#val-explain">explain</a> : t -&gt; string
  val <a href="#val-lasttelemetry">lastTelemetry</a> : t -&gt; RelPlan.exec_telemetry
  val <a href="#val-fds">fds</a> : t -&gt; FdSet.t
  val <a href="#val-keycols">keyCols</a> : t -&gt; string list list
  val <a href="#val-addkey">addKey</a> : RelCol.any_col list -&gt; t -&gt; t
  val <a href="#val-withfds">withFds</a> : FdSet.t -&gt; t -&gt; t
  val <a href="#val-issuperkey">isSuperkey</a> : RelCol.any_col list -&gt; t -&gt; bool
  val <a href="#val-bcnfnormalize">bcnfNormalize</a> : t -&gt; t list
  val <a href="#val-rejectnan">rejectNaN</a> : t -&gt; bool
  val <a href="#val-withrejectnan">withRejectNaN</a> : bool -&gt; t -&gt; t
  val <a href="#val-select">select</a> : bool RelExpr.t -&gt; t -&gt; t
  val <a href="#val-filter">filter</a> : bool RelExpr.t -&gt; t -&gt; t
  val <a href="#val-project">project</a> : RelCol.any_col list -&gt; t -&gt; t
  val <a href="#val-projectdroppingkeys">projectDroppingKeys</a> : RelCol.any_col list -&gt; t -&gt; t
  val <a href="#val-projectnames">projectNames</a> : string list -&gt; t -&gt; t
  val <a href="#val-dropcols">dropCols</a> : string list -&gt; t -&gt; t
  val <a href="#val-renamecols">renameCols</a> : (string * string) list -&gt; t -&gt; t
  val <a href="#val-extend">extend</a> : 'a RelCol.col * 'a RelExpr.t -&gt; t -&gt; t
  val <a href="#val-withcol">withCol</a> : 'a RelCol.col * 'a RelExpr.t -&gt; t -&gt; t
  val <a href="#val-withcols">withCols</a> : RelPlan.proj_item list -&gt; t -&gt; t
  val <a href="#val-equijoin">equijoin</a> : RelCol.any_col list -&gt; t * t -&gt; t
  val <a href="#val-equijoinon">equijoinOn</a> : (string * string) list -&gt; t * t -&gt; t
  val <a href="#val-naturaljoin">naturalJoin</a> : t * t -&gt; t
  val <a href="#val-thetajoin">thetaJoin</a> : bool RelExpr.t -&gt; t * t -&gt; t
  val <a href="#val-leftjoin">leftJoin</a> : RelCol.any_col list -&gt; t * t -&gt; t
  val <a href="#val-rightjoin">rightJoin</a> : RelCol.any_col list -&gt; t * t -&gt; t
  val <a href="#val-fulljoin">fullJoin</a> : RelCol.any_col list -&gt; t * t -&gt; t
  val <a href="#val-semijoin">semijoin</a> : RelCol.any_col list -&gt; t * t -&gt; t
  val <a href="#val-antijoin">antijoin</a> : RelCol.any_col list -&gt; t * t -&gt; t
  val <a href="#val-product">product</a> : t * t -&gt; t
  val <a href="#val-crossjoinwithsuffix">crossJoinWithSuffix</a> : {<a href="#fld-crossjoinwithsuffix.leftsuffix">leftSuffix</a> : string, <a href="#fld-crossjoinwithsuffix.rightsuffix">rightSuffix</a> : string} -&gt; t * t -&gt; t
  val <a href="#val-divide">divide</a> : t * t -&gt; t
  val <a href="#val-union">union</a> : t * t -&gt; t
  val <a href="#val-unionall">unionAll</a> : t * t -&gt; t
  val <a href="#val-intersect">intersect</a> : t * t -&gt; t
  val <a href="#val-difference">difference</a> : t * t -&gt; t
  val <a href="#val-distinct">distinct</a> : t -&gt; t
  val <a href="#val-distincton">distinctOn</a> : RelCol.any_col list -&gt; t -&gt; t
  val <a href="#val-groupby">groupBy</a> : RelCol.any_col list -&gt; RelExpr.agg list -&gt; t -&gt; t
  val <a href="#val-aggall">aggAll</a> : RelExpr.agg list -&gt; t -&gt; t
  val <a href="#val-groupingsets">groupingSets</a> : RelCol.any_col list list -&gt; RelExpr.agg list -&gt; t -&gt; t
  val <a href="#val-rollup">rollup</a> : RelCol.any_col list -&gt; RelExpr.agg list -&gt; t -&gt; t
  val <a href="#val-cube">cube</a> : RelCol.any_col list -&gt; RelExpr.agg list -&gt; t -&gt; t
  val <a href="#val-lookup">lookup</a> : 'k RelCol.col * 'k -&gt; t -&gt; t
  val <a href="#val-lookuprow">lookupRow</a> : 'k RelCol.col * 'k -&gt; t -&gt; row option
  val <a href="#val-lookuprows">lookupRows</a> : 'k RelCol.col * 'k -&gt; t -&gt; row list
  val <a href="#val-lookupint">lookupInt</a> : int RelCol.col * int -&gt; t -&gt; row list
  val <a href="#val-lookupreal">lookupReal</a> : real RelCol.col * real -&gt; t -&gt; row list
  val <a href="#val-lookupstring">lookupString</a> : string RelCol.col * string -&gt; t -&gt; row list
  val <a href="#val-lookupdate">lookupDate</a> : CivilDate.t RelCol.col * CivilDate.t -&gt; t -&gt; row list
  val <a href="#val-rangelookup">rangeLookup</a> : 'k RelCol.col * 'k option * 'k option * {<a href="#fld-rangelookup.inclusivelo">inclusiveLo</a> : bool, <a href="#fld-rangelookup.inclusivehi">inclusiveHi</a> : bool} -&gt; t -&gt; t
  val <a href="#val-rangerows">rangeRows</a> : 'k RelCol.col * 'k option * 'k option * {<a href="#fld-rangerows.inclusivelo">inclusiveLo</a> : bool, <a href="#fld-rangerows.inclusivehi">inclusiveHi</a> : bool} -&gt; t -&gt; row list
  val <a href="#val-rangeint">rangeInt</a> : int RelCol.col * int option * int option * {<a href="#fld-rangeint.inclusivelo">inclusiveLo</a> : bool, <a href="#fld-rangeint.inclusivehi">inclusiveHi</a> : bool} -&gt; t -&gt; row list
  val <a href="#val-buildhashindex">buildHashIndex</a> : RelCol.any_col list -&gt; t -&gt; t
  val <a href="#val-buildorderedindex">buildOrderedIndex</a> : 'k RelCol.col -&gt; t -&gt; t
  val <a href="#val-hashashindex">hasHashIndex</a> : t * string list -&gt; bool
  val <a href="#val-hasorderedindex">hasOrderedIndex</a> : t * string -&gt; bool
  val <a href="#val-orderby">orderBy</a> : RelExpr.sort_spec list -&gt; t -&gt; ordered
  val <a href="#val-torel">toRel</a> : ordered -&gt; t
  val <a href="#val-orderednrows">orderedNrows</a> : ordered -&gt; int
  val <a href="#val-orderedncols">orderedNcols</a> : ordered -&gt; int
  val <a href="#val-orderedcolnames">orderedColNames</a> : ordered -&gt; string list
  val <a href="#val-orderedgetcol">orderedGetCol</a> : 'a RelCol.col -&gt; ordered -&gt; 'a vector
  val <a href="#val-orderedgetcolopt">orderedGetColOpt</a> : 'a RelCol.col -&gt; ordered -&gt; 'a option vector
  val <a href="#val-orderedhead">orderedHead</a> : int -&gt; ordered -&gt; ordered
  val <a href="#val-orderedtail">orderedTail</a> : int -&gt; ordered -&gt; ordered
  val <a href="#val-orderedslice">orderedSlice</a> : int * int -&gt; ordered -&gt; ordered
  val <a href="#val-window">window</a> : RelCol.any_col list -&gt; RelExpr.sort_spec list -&gt; RelExpr.win_spec list -&gt; t -&gt; ordered
  val <a href="#val-windowordered">windowOrdered</a> : RelCol.any_col list -&gt; RelExpr.win_spec list -&gt; ordered -&gt; ordered
  val <a href="#val-asofjoin">asofJoin</a> : {<a href="#fld-asofjoin.by">by</a> : RelCol.any_col list, <a href="#fld-asofjoin.on">on</a> : 'k RelCol.col,
                  <a href="#fld-asofjoin.direction">direction</a> : 'k RelExpr.asof_dir} -&gt; ordered * ordered -&gt; ordered
  val <a href="#val-fillmissing">fillMissing</a> : 'a RelCol.col * 'a -&gt; t -&gt; t
  val <a href="#val-dropmissing">dropMissing</a> : t -&gt; t
  val <a href="#val-dropmissingin">dropMissingIn</a> : RelCol.any_col list -&gt; t -&gt; t
  val <a href="#val-pivot">pivot</a> : {<a href="#fld-pivot.index">index</a> : RelCol.any_col list, <a href="#fld-pivot.columns">columns</a> : RelCol.any_col,
               <a href="#fld-pivot.values">values</a> : RelCol.any_col, <a href="#fld-pivot.agg">agg</a> : pivot_agg} -&gt; t -&gt; t
  val <a href="#val-melt">melt</a> : {<a href="#fld-melt.idvars">idVars</a> : RelCol.any_col list, <a href="#fld-melt.valuevars">valueVars</a> : RelCol.any_col list,
              <a href="#fld-melt.varname">varName</a> : string, <a href="#fld-melt.valname">valName</a> : string} -&gt; t -&gt; t
  val <a href="#val-explode">explode</a> : 'a list RelCol.col * 'a RelCol.col -&gt; t -&gt; t
  val <a href="#val-explodeouter">explodeOuter</a> : 'a list RelCol.col * 'a RelCol.col -&gt; t -&gt; t
  val <a href="#val-describe">describe</a> : t -&gt; describe_row list
  val <a href="#val-sample">sample</a> : {<a href="#fld-sample.n">n</a> : int, <a href="#fld-sample.seed">seed</a> : int} -&gt; t -&gt; t
  val <a href="#val-concat">concat</a> : t list -&gt; t
  val <a href="#val-hstack">hstack</a> : t list -&gt; t
  val <a href="#val-pipe">pipe</a> : 'a * ('a -&gt; 'b) -&gt; 'b
end
</pre>

## Types &amp; Exceptions

### <a name="type-t"></a>`t`

```sml
type t
```

Tier-1 unordered set-valued relation backed by lazy [`RelPlan.plan`](../sig/REL_PLAN.md#type-plan) or unboxed columnar storage with Darwen FDs and memoized indexes.

### <a name="type-ordered"></a>`ordered`

```sml
type ordered
```

Tier-2 explicitly ordered relation produced by [`orderBy`](#val-orderby), [`window`](#val-window), or [`asofJoin`](#val-asofjoin).

### <a name="type-row"></a>`row`

```sml
type row
```

Zero-copy lightweight row handle into a materialized relation for zero-box [`lookupRow`](#val-lookuprow) / [`rangeRows`](#val-rangerows) probes.

### <a name="type-pivot_agg"></a>`pivot_agg`

```sml
datatype pivot_agg =
    PivotSum
  | PivotMean
  | PivotCount
  | PivotMin
  | PivotMax
  | PivotFirst
  | PivotLast
```

Typed aggregation choice for [`pivot`](#val-pivot).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pivotsum"></a>`PivotSum` |  | Sum numeric values per `(index, pivotCol)` bucket. |
| <a name="con-pivotmean"></a>`PivotMean` |  | Arithmetic mean per bucket. |
| <a name="con-pivotcount"></a>`PivotCount` |  | Row count per bucket. |
| <a name="con-pivotmin"></a>`PivotMin` |  | Minimum value per bucket. |
| <a name="con-pivotmax"></a>`PivotMax` |  | Maximum value per bucket. |
| <a name="con-pivotfirst"></a>`PivotFirst` |  | First non-null value per bucket. |
| <a name="con-pivotlast"></a>`PivotLast` |  | Last non-null value per bucket. |

### <a name="type-describe_row"></a>`describe_row`

```sml
type describe_row = {
  col : string,
  count : int,
  nullCount : int,
  mean : real option,
  std : real option,
  minStr : string option,
  maxStr : string option
}
```

Summary statistics row produced by [`describe`](#val-describe).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-describe_row.col"></a>`col` | `string` | Column name. |
| <a name="fld-describe_row.count"></a>`count` | `int` | Non-null row count. |
| <a name="fld-describe_row.nullcount"></a>`nullCount` | `int` | Missing row count. |
| <a name="fld-describe_row.mean"></a>`mean` | `real option` | Sample mean (numeric columns only). |
| <a name="fld-describe_row.std"></a>`std` | `real option` | Sample standard deviation (numeric columns only). |
| <a name="fld-describe_row.minstr"></a>`minStr` | `string option` | Formatted minimum value. |
| <a name="fld-describe_row.maxstr"></a>`maxStr` | `string option` | Formatted maximum value. |

### <a name="exn-columnnotfound"></a>`ColumnNotFound`

```sml
exception ColumnNotFound of string
```

Raised when referencing a column name absent from the relation's schema.

### <a name="exn-lengthmismatch"></a>`LengthMismatch`

```sml
exception LengthMismatch of string
```

Raised when column vectors have mismatched row counts during construction.

### <a name="exn-keyconflict"></a>`KeyConflict`

```sml
exception KeyConflict of string
```

Raised when inserting or unioning conflicting payloads under an identical candidate key.

### <a name="exn-nankey"></a>`NaNKey`

```sml
exception NaNKey of string
```

Raised when inserting or probing a `NaN` key while `rejectNaN = true`.

### <a name="exn-schemaerror"></a>`SchemaError`

```sml
exception SchemaError of string
```

Raised on duplicate [`extend`](#val-extend) columns, overlapping [`product`](#val-product) schemas, key-dropping [`project`](#val-project), or invalid schemas.

### <a name="exn-execerror"></a>`ExecError`

```sml
exception ExecError of string
```

Raised on runtime execution or DoS-budget violations.

## Construction &amp; Materialization

### <a name="val-empty"></a>`empty`

```sml
val empty : RelCol.any_col list -> t
```

`empty cols` builds an empty relation with schema `cols`.

### <a name="val-emptyfromspec"></a>`emptyFromSpec`

```sml
val emptyFromSpec : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
                     fds : FdSet.t, rejectNaN : bool} -> t
```

`emptyFromSpec {cols, keyCols, fds, rejectNaN}` builds an empty relation with explicit candidate keys, FDs, and NaN policy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emptyfromspec.cols"></a>`cols` | `RelCol.any_col list` |  |
| <a name="fld-emptyfromspec.keycols"></a>`keyCols` | `RelCol.any_col list` |  |
| <a name="fld-emptyfromspec.fds"></a>`fds` | `FdSet.t` |  |
| <a name="fld-emptyfromspec.rejectnan"></a>`rejectNaN` | `bool` |  |

### <a name="val-fromcolumns"></a>`fromColumns`

```sml
val fromColumns : RelCol.col_data list -> t
```

`fromColumns cols` builds a relation from equal-length column vectors `cols`.

**Raises** [`LengthMismatch`](#exn-lengthmismatch) if column lengths differ; [`SchemaError`](#exn-schemaerror) on duplicate column names.

### <a name="val-fromcolumnswithkey"></a>`fromColumnsWithKey`

```sml
val fromColumnsWithKey : RelCol.any_col list -> RelCol.col_data list -> t
```

`fromColumnsWithKey keys cols` builds a relation declaring `keys` as a candidate key and enforcing key uniqueness.

**Raises** [`KeyConflict`](#exn-keyconflict), [`NaNKey`](#exn-nankey), [`LengthMismatch`](#exn-lengthmismatch), or [`SchemaError`](#exn-schemaerror).

### <a name="val-fromcolumnsraw"></a>`fromColumnsRaw`

```sml
val fromColumnsRaw : {columns : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} -> t
```

`fromColumnsRaw {columns, fds, rejectNaN}` constructs a relation with explicit [`FdSet`](../str/FdSet.md) metadata and NaN policy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcolumnsraw.columns"></a>`columns` | `RelCol.col_data list` |  |
| <a name="fld-fromcolumnsraw.fds"></a>`fds` | `FdSet.t` |  |
| <a name="fld-fromcolumnsraw.rejectnan"></a>`rejectNaN` | `bool` |  |

### <a name="val-frombackend"></a>`fromBackend`

```sml
val fromBackend : RelPlan.backend_source -> t
```

`fromBackend src` creates a lazy database- or storage-backed relation over pluggable [`RelPlan.backend_source`](../sig/REL_PLAN.md#type-backend_source) `src`.

### <a name="val-materialize"></a>`materialize`

```sml
val materialize : t -> t
```

`materialize r` forces any lazy plan in `r` into materialized columnar storage.

### <a name="val-materializewith"></a>`materializeWith`

```sml
val materializeWith : RelPlan.opt_config -> t -> t
```

`materializeWith cfg r` optimizes and executes `r` under explicit optimizer config `cfg`.

## Inspection, Row Access &amp; Plan Diagnostics

### <a name="val-nrows"></a>`nrows`

```sml
val nrows : t -> int
```

`nrows r` returns the row count of `r`.

### <a name="val-ncols"></a>`ncols`

```sml
val ncols : t -> int
```

`ncols r` returns the column count of `r`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty r` is `true` iff `nrows r = 0`.

### <a name="val-schema"></a>`schema`

```sml
val schema : t -> (string * RelCol.col_kind) list
```

`schema r` returns `(columnName, colKind)` pairs in column order.

### <a name="val-colnames"></a>`colNames`

```sml
val colNames : t -> string list
```

`colNames r` returns column names in schema order.

### <a name="val-hascol"></a>`hasCol`

```sml
val hasCol : t * string -> bool
```

`hasCol (r, name)` is `true` iff `name` is in `r`'s schema.

### <a name="val-colkind"></a>`colKind`

```sml
val colKind : t * string -> RelCol.col_kind
```

`colKind (r, name)` returns the [`RelCol.col_kind`](../sig/REL_COL.md#type-col_kind) of `name` in `r`.

### <a name="val-coldata"></a>`colData`

```sml
val colData : t * string -> RelCol.col_data
```

`colData (r, name)` returns the materialized [`RelCol.col_data`](../sig/REL_COL.md#type-col_data) for `name`.

### <a name="val-columns"></a>`columns`

```sml
val columns : t -> RelCol.col_data list
```

`columns r` returns all materialized column vectors of `r`.

### <a name="val-getcol"></a>`getCol`

```sml
val getCol : 'a RelCol.col -> t -> 'a vector
```

`getCol c r` extracts non-null column `c` as an `'a vector`.

### <a name="val-getcolopt"></a>`getColOpt`

```sml
val getColOpt : 'a RelCol.col -> t -> 'a option vector
```

`getColOpt c r` extracts nullable column `c` as an `'a option vector`.

### <a name="val-rowat"></a>`rowAt`

```sml
val rowAt : t * int -> row
```

`rowAt (r, i)` returns a zero-copy [`row`](#type-row) handle for row `i` of `r`.

### <a name="val-rowget"></a>`rowGet`

```sml
val rowGet : 'a RelCol.col -> row -> 'a
```

`rowGet c r` extracts non-null column `c` from zero-copy [`row`](#type-row) handle `r`.

### <a name="val-rowgetopt"></a>`rowGetOpt`

```sml
val rowGetOpt : 'a RelCol.col -> row -> 'a option
```

`rowGetOpt c r` extracts nullable column `c` from zero-copy [`row`](#type-row) handle `r`.

### <a name="val-limit"></a>`limit`

```sml
val limit : int -> t -> t
```

`limit n r` returns at most `n` rows of `r` (pushable to external backends).

### <a name="val-planof"></a>`planOf`

```sml
val planOf : t -> RelPlan.plan
```

`planOf r` returns the unoptimized logical plan of `r`.

### <a name="val-optimizeplan"></a>`optimizePlan`

```sml
val optimizePlan : t -> RelPlan.plan
```

`optimizePlan r` returns the optimized physical plan of `r`.

### <a name="val-explain"></a>`explain`

```sml
val explain : t -> string
```

`explain r` renders the optimized physical plan of `r` as text.

### <a name="val-lasttelemetry"></a>`lastTelemetry`

```sml
val lastTelemetry : t -> RelPlan.exec_telemetry
```

`lastTelemetry r` returns backend execution telemetry from the last materialization of `r`.

## Functional Dependencies, Candidate Keys &amp; Normalization

### <a name="val-fds"></a>`fds`

```sml
val fds : t -> FdSet.t
```

`fds r` returns the Darwen-propagated [`FdSet.t`](../sig/FD_SET.md#type-t) of `r`.

### <a name="val-keycols"></a>`keyCols`

```sml
val keyCols : t -> string list list
```

`keyCols r` returns synthesized minimal candidate keys of `r`.

### <a name="val-addkey"></a>`addKey`

```sml
val addKey : RelCol.any_col list -> t -> t
```

`addKey ks r` verifies uniqueness of `ks` and adds `ks -> *` to `r`'s FDs.

### <a name="val-withfds"></a>`withFds`

```sml
val withFds : FdSet.t -> t -> t
```

`withFds f r` verifies `f` holds on `r` and attaches `f`.

### <a name="val-issuperkey"></a>`isSuperkey`

```sml
val isSuperkey : RelCol.any_col list -> t -> bool
```

`isSuperkey ks r` is `true` iff `ks` is a superkey under `fds r`.

### <a name="val-bcnfnormalize"></a>`bcnfNormalize`

```sml
val bcnfNormalize : t -> t list
```

`bcnfNormalize r` decomposes `r` into lossless BCNF projections guided by `fds r`.

### <a name="val-rejectnan"></a>`rejectNaN`

```sml
val rejectNaN : t -> bool
```

`rejectNaN r` reports whether `r` rejects `NaN` in key columns.

### <a name="val-withrejectnan"></a>`withRejectNaN`

```sml
val withRejectNaN : bool -> t -> t
```

`withRejectNaN flag r` toggles strict `NaN` key rejection on `r`.

## Tier-1 Unordered Relational Algebra (0 Silent Safety Gaps)

### <a name="val-select"></a>`select`

```sml
val select : bool RelExpr.t -> t -> t
```

`select pred r` filters rows of `r` satisfying `pred` and strengthens [`fds`](#val-fds) via Darwen hints.

### <a name="val-filter"></a>`filter`

```sml
val filter : bool RelExpr.t -> t -> t
```

`filter pred r` is an alias for `select pred r`.

### <a name="val-project"></a>`project`

```sml
val project : RelCol.any_col list -> t -> t
```

`project cols r` projects `r` onto `cols`, propagating [`FdSet`](../str/FdSet.md).

**Raises** [`ColumnNotFound`](#exn-columnnotfound) if a column is absent; [`SchemaError`](#exn-schemaerror) if `r` carried declared candidate keys/FDs and `cols` drops all candidate keys without an implied surviving key (use [`projectDroppingKeys`](#val-projectdroppingkeys) for intentional lossy projections).

### <a name="val-projectdroppingkeys"></a>`projectDroppingKeys`

```sml
val projectDroppingKeys : RelCol.any_col list -> t -> t
```

`projectDroppingKeys cols r` projects `r` onto `cols` and deduplicates rows, explicitly permitting loss of declared candidate keys.

### <a name="val-projectnames"></a>`projectNames`

```sml
val projectNames : string list -> t -> t
```

`projectNames names r` projects `r` by column name list (enforcing key preservation like [`project`](#val-project)).

### <a name="val-dropcols"></a>`dropCols`

```sml
val dropCols : string list -> t -> t
```

`dropCols names r` removes columns `names` from `r` (enforcing key preservation).

### <a name="val-renamecols"></a>`renameCols`

```sml
val renameCols : (string * string) list -> t -> t
```

`renameCols mapping r` bijectively renames columns according to `(oldName, newName)` pairs.

### <a name="val-extend"></a>`extend`

```sml
val extend : 'a RelCol.col * 'a RelExpr.t -> t -> t
```

`extend (c, e) r` appends a new derived column `c = e` to `r` and extends [`fds`](#val-fds).

**Raises** [`SchemaError`](#exn-schemaerror) if a column named `RelCol.name c` already exists in `r` (use [`withCol`](#val-withcol) to overwrite).

### <a name="val-withcol"></a>`withCol`

```sml
val withCol : 'a RelCol.col * 'a RelExpr.t -> t -> t
```

`withCol (c, e) r` adds or replaces column `c = e` in `r`.

### <a name="val-withcols"></a>`withCols`

```sml
val withCols : RelPlan.proj_item list -> t -> t
```

`withCols items r` adds or replaces multiple derived columns in one fused pass.

### <a name="val-equijoin"></a>`equijoin`

```sml
val equijoin : RelCol.any_col list -> t * t -> t
```

`equijoin keys (l, r)` performs an inner equijoin on shared `keys` (unboxed fast paths; auto-dispatches cyclic chains to WCOJ).

### <a name="val-equijoinon"></a>`equijoinOn`

```sml
val equijoinOn : (string * string) list -> t * t -> t
```

`equijoinOn pairs (l, r)` performs an inner equijoin matching `(leftCol, rightCol)` pairs.

### <a name="val-naturaljoin"></a>`naturalJoin`

```sml
val naturalJoin : t * t -> t
```

`naturalJoin (l, r)` joins `l` and `r` on all identically named columns.

### <a name="val-thetajoin"></a>`thetaJoin`

```sml
val thetaJoin : bool RelExpr.t -> t * t -> t
```

`thetaJoin pred (l, r)` joins `l` and `r` on an arbitrary join predicate `pred`.

### <a name="val-leftjoin"></a>`leftJoin`

```sml
val leftJoin : RelCol.any_col list -> t * t -> t
```

`leftJoin keys (l, r)` performs a left outer equijoin on `keys`.

### <a name="val-rightjoin"></a>`rightJoin`

```sml
val rightJoin : RelCol.any_col list -> t * t -> t
```

`rightJoin keys (l, r)` performs a right outer equijoin on `keys`.

### <a name="val-fulljoin"></a>`fullJoin`

```sml
val fullJoin : RelCol.any_col list -> t * t -> t
```

`fullJoin keys (l, r)` performs a full outer equijoin on `keys`.

### <a name="val-semijoin"></a>`semijoin`

```sml
val semijoin : RelCol.any_col list -> t * t -> t
```

`semijoin keys (l, r)` returns rows of `l` matching at least one row of `r` on `keys`.

### <a name="val-antijoin"></a>`antijoin`

```sml
val antijoin : RelCol.any_col list -> t * t -> t
```

`antijoin keys (l, r)` returns rows of `l` matching no row of `r` on `keys`.

### <a name="val-product"></a>`product`

```sml
val product : t * t -> t
```

`product (l, r)` computes the Cartesian product of `l` and `r`.

**Raises** [`SchemaError`](#exn-schemaerror) if `l` and `r` share any column name (use [`crossJoinWithSuffix`](#val-crossjoinwithsuffix) for automatic suffixing).

### <a name="val-crossjoinwithsuffix"></a>`crossJoinWithSuffix`

```sml
val crossJoinWithSuffix : {leftSuffix : string, rightSuffix : string} -> t * t -> t
```

`crossJoinWithSuffix {leftSuffix, rightSuffix} (l, r)` computes the Cartesian product, disambiguating colliding column names with `leftSuffix` and `rightSuffix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossjoinwithsuffix.leftsuffix"></a>`leftSuffix` | `string` |  |
| <a name="fld-crossjoinwithsuffix.rightsuffix"></a>`rightSuffix` | `string` |  |

### <a name="val-divide"></a>`divide`

```sml
val divide : t * t -> t
```

`divide (r, s)` computes exact relational division `r / s` (tuples in `cols(r) \ cols(s)` paired with every tuple of `s`).

### <a name="val-union"></a>`union`

```sml
val union : t * t -> t
```

`union (l, r)` computes deduplicated set union of schema-compatible relations `l` and `r`.

### <a name="val-unionall"></a>`unionAll`

```sml
val unionAll : t * t -> t
```

`unionAll (l, r)` concatenates rows of `l` and `r` without deduplication.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : t * t -> t
```

`intersect (l, r)` computes set intersection of `l` and `r`.

### <a name="val-difference"></a>`difference`

```sml
val difference : t * t -> t
```

`difference (l, r)` computes set difference `l \ r`.

### <a name="val-distinct"></a>`distinct`

```sml
val distinct : t -> t
```

`distinct r` removes duplicate rows from `r`.

### <a name="val-distincton"></a>`distinctOn`

```sml
val distinctOn : RelCol.any_col list -> t -> t
```

`distinctOn cols r` keeps one representative row per unique combination of `cols`.

## Grouping &amp; Relational-OLAP Substrate (\`GROUPING SETS\`, \`ROLLUP\`, \`CUBE\`)

### <a name="val-groupby"></a>`groupBy`

```sml
val groupBy : RelCol.any_col list -> RelExpr.agg list -> t -> t
```

`groupBy keys aggs r` groups `r` by `keys` and computes `aggs` (propagating `keys -> aggs`).

### <a name="val-aggall"></a>`aggAll`

```sml
val aggAll : RelExpr.agg list -> t -> t
```

`aggAll aggs r` aggregates all rows of `r` into a single summary row.

### <a name="val-groupingsets"></a>`groupingSets`

```sml
val groupingSets : RelCol.any_col list list -> RelExpr.agg list -> t -> t
```

`groupingSets sets aggs r` computes SQL `GROUPING SETS` over `sets` with Agarwal lattice-rollup scan sharing and [`RelExpr.Agg.grouping`](../sig/REL_EXPR.md#val-agg.grouping) bitmasks.

### <a name="val-rollup"></a>`rollup`

```sml
val rollup : RelCol.any_col list -> RelExpr.agg list -> t -> t
```

`rollup cols aggs r` computes hierarchical subtotals `(c1..ck), (c1..c{k-1}), ..., ()` (ROLAP hierarchy rollup substrate for `lib/cube`).

### <a name="val-cube"></a>`cube`

```sml
val cube : RelCol.any_col list -> RelExpr.agg list -> t -> t
```

`cube cols aggs r` computes all `2^|cols|` multidimensional aggregate cuboids in one bottom-up lattice pass (bounded by `maxCubeDims = 12`).

## Zero-Box Scalar Lookups &amp; Adaptive Memoized Indexes

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : 'k RelCol.col * 'k -> t -> t
```

`lookup (c, v) r` returns the sub-relation of rows where `c = v` using a lazy memoized hash index.

### <a name="val-lookuprow"></a>`lookupRow`

```sml
val lookupRow : 'k RelCol.col * 'k -> t -> row option
```

`lookupRow (c, v) r` returns `SOME row` for the first match without allocating an intermediate 1-row relation.

### <a name="val-lookuprows"></a>`lookupRows`

```sml
val lookupRows : 'k RelCol.col * 'k -> t -> row list
```

`lookupRows (c, v) r` returns all matching zero-copy [`row`](#type-row) handles without materializing a sliced relation.

### <a name="val-lookupint"></a>`lookupInt`

```sml
val lookupInt : int RelCol.col * int -> t -> row list
```

`lookupInt (c, k) r` is the unboxed zero-allocation fast path for `int` key probes (`B3`).

### <a name="val-lookupreal"></a>`lookupReal`

```sml
val lookupReal : real RelCol.col * real -> t -> row list
```

`lookupReal (c, k) r` is the unboxed fast path for [`real`](../../basis/sig/REAL.md#val-fromint) key probes under [`OrdHash.realTotal`](../sig/ORD_HASH.md#val-realtotal).

### <a name="val-lookupstring"></a>`lookupString`

```sml
val lookupString : string RelCol.col * string -> t -> row list
```

`lookupString (c, k) r` is the zero-box fast path for `string` key probes.

### <a name="val-lookupdate"></a>`lookupDate`

```sml
val lookupDate : CivilDate.t RelCol.col * CivilDate.t -> t -> row list
```

`lookupDate (c, k) r` is the unboxed Rata Die fast path for [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t) key probes.

### <a name="val-rangelookup"></a>`rangeLookup`

```sml
val rangeLookup : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> t
```

`rangeLookup (c, lo, hi, bounds) r` returns the sub-relation with `c` in `[lo, hi]` using a lazy memoized ordered index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rangelookup.inclusivelo"></a>`inclusiveLo` | `bool` |  |
| <a name="fld-rangelookup.inclusivehi"></a>`inclusiveHi` | `bool` |  |

### <a name="val-rangerows"></a>`rangeRows`

```sml
val rangeRows : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
```

`rangeRows (c, lo, hi, bounds) r` returns matching zero-copy [`row`](#type-row) handles in sorted key order without slicing intermediate frames (`B4`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rangerows.inclusivelo"></a>`inclusiveLo` | `bool` |  |
| <a name="fld-rangerows.inclusivehi"></a>`inclusiveHi` | `bool` |  |

### <a name="val-rangeint"></a>`rangeInt`

```sml
val rangeInt : int RelCol.col * int option * int option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
```

`rangeInt (c, lo, hi, bounds) r` is the unboxed binary-search fast path for `int` range queries (`B4`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rangeint.inclusivelo"></a>`inclusiveLo` | `bool` |  |
| <a name="fld-rangeint.inclusivehi"></a>`inclusiveHi` | `bool` |  |

### <a name="val-buildhashindex"></a>`buildHashIndex`

```sml
val buildHashIndex : RelCol.any_col list -> t -> t
```

`buildHashIndex cols r` eagerly populates the memoized hash index on `cols`.

### <a name="val-buildorderedindex"></a>`buildOrderedIndex`

```sml
val buildOrderedIndex : 'k RelCol.col -> t -> t
```

`buildOrderedIndex c r` eagerly populates the memoized sorted/ordered index on `c`.

### <a name="val-hashashindex"></a>`hasHashIndex`

```sml
val hasHashIndex : t * string list -> bool
```

`hasHashIndex (r, colNames)` reports whether a hash index on `colNames` is currently cached on `r`.

### <a name="val-hasorderedindex"></a>`hasOrderedIndex`

```sml
val hasOrderedIndex : t * string -> bool
```

`hasOrderedIndex (r, colName)` reports whether an ordered index on `colName` is currently cached on `r`.

## Tier-2 Ordered Relation, Fused Single-Pass Windowing &amp; Unboxed \`asofJoin\`

### <a name="val-orderby"></a>`orderBy`

```sml
val orderBy : RelExpr.sort_spec list -> t -> ordered
```

`orderBy specs r` sorts `r` deterministically into an explicit Tier-2 [`ordered`](#type-ordered) sequence.

### <a name="val-torel"></a>`toRel`

```sml
val toRel : ordered -> t
```

`toRel ord` forgets row order and converts `ord` back to a Tier-1 unordered relation.

### <a name="val-orderednrows"></a>`orderedNrows`

```sml
val orderedNrows : ordered -> int
```

`orderedNrows ord` returns the row count of `ord`.

### <a name="val-orderedncols"></a>`orderedNcols`

```sml
val orderedNcols : ordered -> int
```

`orderedNcols ord` returns the column count of `ord`.

### <a name="val-orderedcolnames"></a>`orderedColNames`

```sml
val orderedColNames : ordered -> string list
```

`orderedColNames ord` returns column names of `ord`.

### <a name="val-orderedgetcol"></a>`orderedGetCol`

```sml
val orderedGetCol : 'a RelCol.col -> ordered -> 'a vector
```

`orderedGetCol c ord` extracts non-null column `c` from `ord` in sequence order.

### <a name="val-orderedgetcolopt"></a>`orderedGetColOpt`

```sml
val orderedGetColOpt : 'a RelCol.col -> ordered -> 'a option vector
```

`orderedGetColOpt c ord` extracts nullable column `c` from `ord` in sequence order.

### <a name="val-orderedhead"></a>`orderedHead`

```sml
val orderedHead : int -> ordered -> ordered
```

`orderedHead n ord` returns the first `n` rows of `ord`.

### <a name="val-orderedtail"></a>`orderedTail`

```sml
val orderedTail : int -> ordered -> ordered
```

`orderedTail n ord` returns the last `n` rows of `ord`.

### <a name="val-orderedslice"></a>`orderedSlice`

```sml
val orderedSlice : int * int -> ordered -> ordered
```

`orderedSlice (start, len) ord` returns rows `[start .. start + len - 1]` of `ord`.

### <a name="val-window"></a>`window`

```sml
val window : RelCol.any_col list -> RelExpr.sort_spec list -> RelExpr.win_spec list -> t -> ordered
```

`window partBy orderSpecs specs r` evaluates all window specifications `specs` in a single fused pass per partition.

### <a name="val-windowordered"></a>`windowOrdered`

```sml
val windowOrdered : RelCol.any_col list -> RelExpr.win_spec list -> ordered -> ordered
```

`windowOrdered partBy specs ord` evaluates `specs` over an already-ordered sequence `ord`.

### <a name="val-asofjoin"></a>`asofJoin`

```sml
val asofJoin : {by : RelCol.any_col list, on : 'k RelCol.col,
                direction : 'k RelExpr.asof_dir} -> ordered * ordered -> ordered
```

`asofJoin {by, on, direction} (leftOrd, rightOrd)` aligns each left row to the matching right key via unboxed binary search (`B9`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asofjoin.by"></a>`by` | `RelCol.any_col list` |  |
| <a name="fld-asofjoin.on"></a>`on` | `'k RelCol.col` |  |
| <a name="fld-asofjoin.direction"></a>`direction` | `'k RelExpr.asof_dir` |  |

## DataFrame Wrangling

### <a name="val-fillmissing"></a>`fillMissing`

```sml
val fillMissing : 'a RelCol.col * 'a -> t -> t
```

`fillMissing (c, v) r` replaces missing cells in column `c` with constant `v`.

### <a name="val-dropmissing"></a>`dropMissing`

```sml
val dropMissing : t -> t
```

`dropMissing r` removes every row containing any missing cell.

### <a name="val-dropmissingin"></a>`dropMissingIn`

```sml
val dropMissingIn : RelCol.any_col list -> t -> t
```

`dropMissingIn cols r` removes rows with any missing cell in `cols`.

### <a name="val-pivot"></a>`pivot`

```sml
val pivot : {index : RelCol.any_col list, columns : RelCol.any_col,
             values : RelCol.any_col, agg : pivot_agg} -> t -> t
```

`pivot {index, columns, values, agg} r` reshapes long data into wide runtime-named columns using typed [`pivot_agg`](#type-pivot_agg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pivot.index"></a>`index` | `RelCol.any_col list` |  |
| <a name="fld-pivot.columns"></a>`columns` | `RelCol.any_col` |  |
| <a name="fld-pivot.values"></a>`values` | `RelCol.any_col` |  |
| <a name="fld-pivot.agg"></a>`agg` | `pivot_agg` |  |

### <a name="val-melt"></a>`melt`

```sml
val melt : {idVars : RelCol.any_col list, valueVars : RelCol.any_col list,
            varName : string, valName : string} -> t -> t
```

`melt {idVars, valueVars, varName, valName} r` unpivots wide columns `valueVars` into long `(varName, valName)` rows.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-melt.idvars"></a>`idVars` | `RelCol.any_col list` |  |
| <a name="fld-melt.valuevars"></a>`valueVars` | `RelCol.any_col list` |  |
| <a name="fld-melt.varname"></a>`varName` | `string` |  |
| <a name="fld-melt.valname"></a>`valName` | `string` |  |

### <a name="val-explode"></a>`explode`

```sml
val explode : 'a list RelCol.col * 'a RelCol.col -> t -> t
```

`explode (listCol, outCol) r` unnests each non-empty list element of `listCol` into a row in `outCol`.

### <a name="val-explodeouter"></a>`explodeOuter`

```sml
val explodeOuter : 'a list RelCol.col * 'a RelCol.col -> t -> t
```

`explodeOuter (listCol, outCol) r` unnests `listCol`, preserving empty/null lists as a single null row.

### <a name="val-describe"></a>`describe`

```sml
val describe : t -> describe_row list
```

`describe r` computes summary statistics for every column of `r`.

### <a name="val-sample"></a>`sample`

```sml
val sample : {n : int, seed : int} -> t -> t
```

`sample {n, seed} r` draws a deterministic seeded random sample of up to `n` rows via `lib/random`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sample.n"></a>`n` | `int` |  |
| <a name="fld-sample.seed"></a>`seed` | `int` |  |

### <a name="val-concat"></a>`concat`

```sml
val concat : t list -> t
```

`concat rs` vertically stacks schema-compatible relations `rs`.

### <a name="val-hstack"></a>`hstack`

```sml
val hstack : t list -> t
```

`hstack rs` horizontally concatenates equal-length relations `rs` with disjoint column names.

### <a name="val-pipe"></a>`pipe`

```sml
val pipe : 'a * ('a -> 'b) -> 'b
```

`pipe (x, f)` applies `f x` for left-to-right data pipelines.

---

<sub>Generated by runedoc from lib/relation/rel\_sig.sml; do not edit.</sub>
