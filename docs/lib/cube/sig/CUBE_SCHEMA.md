# signature CUBE_SCHEMA

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_SCHEMA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_schema\_sig.sml](../../../../lib/cube/cube_schema_sig.sml) |

## Synopsis

```sml
signature CUBE_SCHEMA
structure CubeSchema :> CUBE_SCHEMA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeSchema`](../str/CubeSchema.md) | Declarative multidimensional catalog, cube, virtual multi-cube, measure group, additive/non-additive/semi-additive measure, snowflake dimension usage, perspective, and dialect schema builders and validators. | [lib/cube/cube\_schema.sml](../../../../lib/cube/cube_schema.sml) |

Declarative multidimensional catalog, cube, virtual multi-cube, measure
group, additive/non-additive/semi-additive measure, snowflake dimension
usage, perspective, and dialect schema definitions.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Ergonomic Builders &amp; Validation](#ergonomic-builders--validation)

## Interface

<pre>
signature CUBE_SCHEMA =
sig
  datatype <a href="#type-account_type">account_type</a> =
      <a href="#con-acctasset">AcctAsset</a>
    | <a href="#con-acctliability">AcctLiability</a>
    | <a href="#con-acctequity">AcctEquity</a>
    | <a href="#con-acctincome">AcctIncome</a>
    | <a href="#con-acctexpense">AcctExpense</a>
    | <a href="#con-acctflow">AcctFlow</a>
    | <a href="#con-acctbalance">AcctBalance</a>
    | <a href="#con-acctstatistical">AcctStatistical</a>
  datatype <a href="#type-agg_kind">agg_kind</a> =
      <a href="#con-aggsum">AggSum</a>
    | <a href="#con-aggcount">AggCount</a>
    | <a href="#con-aggmin">AggMin</a>
    | <a href="#con-aggmax">AggMax</a>
    | <a href="#con-aggdistinctcount">AggDistinctCount</a>
    | <a href="#con-aggavg">AggAvg</a>
    | <a href="#con-aggfirstchild">AggFirstChild</a>
    | <a href="#con-agglastchild">AggLastChild</a>
    | <a href="#con-aggfirstnonempty">AggFirstNonEmpty</a>
    | <a href="#con-agglastnonempty">AggLastNonEmpty</a>
    | <a href="#con-aggavgofchildren">AggAvgOfChildren</a>
    | <a href="#con-aggbyaccount">AggByAccount</a> of account_type -&gt; agg_kind
  datatype <a href="#type-precision_mode">precision_mode</a> =
      <a href="#con-precreal">PrecReal</a>
    | <a href="#con-precrational">PrecRational</a>
    | <a href="#con-precint64">PrecInt64</a>
  datatype <a href="#type-dialect_mode">dialect_mode</a> =
      <a href="#con-dialectssas">DialectSsas</a>
    | <a href="#con-dialectmondrian3">DialectMondrian3</a>
  type <a href="#type-measure_def">measure_def</a> = {
    <a href="#fld-measure_def.name">name</a> : string,
    <a href="#fld-measure_def.sourcecol">sourceCol</a> : string,
    <a href="#fld-measure_def.aggkind">aggKind</a> : agg_kind,
    <a href="#fld-measure_def.precision">precision</a> : precision_mode,
    <a href="#fld-measure_def.formatstring">formatString</a> : string option,
    <a href="#fld-measure_def.visible">visible</a> : bool,
    <a href="#fld-measure_def.timedim">timeDim</a> : string option,
    <a href="#fld-measure_def.accountdim">accountDim</a> : string option,
    <a href="#fld-measure_def.nonemptybehavior">nonEmptyBehavior</a> : string list,
    <a href="#fld-measure_def.description">description</a> : string
  }
  type <a href="#type-snowflake_join">snowflake_join</a> = {
    <a href="#fld-snowflake_join.tablename">tableName</a> : string,
    <a href="#fld-snowflake_join.leftkey">leftKey</a> : string,
    <a href="#fld-snowflake_join.rightkey">rightKey</a> : string
  }
  type <a href="#type-dim_usage">dim_usage</a> = {
    <a href="#fld-dim_usage.rolename">roleName</a> : string,
    <a href="#fld-dim_usage.dimname">dimName</a> : string,
    <a href="#fld-dim_usage.factkeycol">factKeyCol</a> : string,
    <a href="#fld-dim_usage.dimkeycol">dimKeyCol</a> : string,
    <a href="#fld-dim_usage.snowflake">snowflake</a> : snowflake_join list,
    <a href="#fld-dim_usage.degenerate">degenerate</a> : bool
  }
  type <a href="#type-measure_group">measure_group</a> = {
    <a href="#fld-measure_group.name">name</a> : string,
    <a href="#fld-measure_group.facttable">factTable</a> : string,
    <a href="#fld-measure_group.dimusages">dimUsages</a> : dim_usage list,
    <a href="#fld-measure_group.measures">measures</a> : measure_def list,
    <a href="#fld-measure_group.ignoreunrelateddims">ignoreUnrelatedDims</a> : bool
  }
  type <a href="#type-calc_member_def">calc_member_def</a> = {
    <a href="#fld-calc_member_def.uniquename">uniqueName</a> : string,
    <a href="#fld-calc_member_def.formulamdx">formulaMdx</a> : string,
    <a href="#fld-calc_member_def.solveorder">solveOrder</a> : int,
    <a href="#fld-calc_member_def.formatstring">formatString</a> : string option,
    <a href="#fld-calc_member_def.visible">visible</a> : bool
  }
  type <a href="#type-named_set_def">named_set_def</a> = {
    <a href="#fld-named_set_def.name">name</a> : string,
    <a href="#fld-named_set_def.formulamdx">formulaMdx</a> : string
  }
  type <a href="#type-perspective_def">perspective_def</a> = {
    <a href="#fld-perspective_def.name">name</a> : string,
    <a href="#fld-perspective_def.measures">measures</a> : string list,
    <a href="#fld-perspective_def.dimensions">dimensions</a> : string list,
    <a href="#fld-perspective_def.namedsets">namedSets</a> : string list
  }
  type <a href="#type-cube_def">cube_def</a> = {
    <a href="#fld-cube_def.name">name</a> : string,
    <a href="#fld-cube_def.description">description</a> : string,
    <a href="#fld-cube_def.measuregroups">measureGroups</a> : measure_group list,
    <a href="#fld-cube_def.calcmembers">calcMembers</a> : calc_member_def list,
    <a href="#fld-cube_def.namedsets">namedSets</a> : named_set_def list,
    <a href="#fld-cube_def.mdxscript">mdxScript</a> : string option,
    <a href="#fld-cube_def.perspectives">perspectives</a> : perspective_def list,
    <a href="#fld-cube_def.defaultmeasure">defaultMeasure</a> : string option,
    <a href="#fld-cube_def.defaultdialect">defaultDialect</a> : dialect_mode
  }
  type <a href="#type-catalog_def">catalog_def</a> = {
    <a href="#fld-catalog_def.name">name</a> : string,
    <a href="#fld-catalog_def.cubes">cubes</a> : cube_def list
  }
  exception <a href="#exn-schemaerror">SchemaError</a> of string
  val <a href="#val-measure">measure</a> : {<a href="#fld-measure.name">name</a> : string, <a href="#fld-measure.sourcecol">sourceCol</a> : string, <a href="#fld-measure.aggkind">aggKind</a> : agg_kind} -&gt; measure_def
  val <a href="#val-rationalmeasure">rationalMeasure</a> : {<a href="#fld-rationalmeasure.name">name</a> : string, <a href="#fld-rationalmeasure.sourcecol">sourceCol</a> : string, <a href="#fld-rationalmeasure.aggkind">aggKind</a> : agg_kind} -&gt; measure_def
  val <a href="#val-withformat">withFormat</a> : string * measure_def -&gt; measure_def
  val <a href="#val-withtimedim">withTimeDim</a> : string * measure_def -&gt; measure_def
  val <a href="#val-dimusage">dimUsage</a> : {<a href="#fld-dimusage.rolename">roleName</a> : string, <a href="#fld-dimusage.dimname">dimName</a> : string, <a href="#fld-dimusage.factkeycol">factKeyCol</a> : string, <a href="#fld-dimusage.dimkeycol">dimKeyCol</a> : string} -&gt; dim_usage
  val <a href="#val-starcube">starCube</a> : {<a href="#fld-starcube.name">name</a> : string, <a href="#fld-starcube.facttable">factTable</a> : string, <a href="#fld-starcube.dims">dims</a> : dim_usage list, <a href="#fld-starcube.measures">measures</a> : measure_def list} -&gt; cube_def
  val <a href="#val-virtualcube">virtualCube</a> : {
    <a href="#fld-virtualcube.name">name</a> : string,
    <a href="#fld-virtualcube.measuregroups">measureGroups</a> : measure_group list,
    <a href="#fld-virtualcube.calcmembers">calcMembers</a> : calc_member_def list,
    <a href="#fld-virtualcube.namedsets">namedSets</a> : named_set_def list
  } -&gt; cube_def
  val <a href="#val-validate">validate</a> : cube_def -&gt; string list
  val <a href="#val-validateorraise">validateOrRaise</a> : cube_def -&gt; unit
  val <a href="#val-allmeasures">allMeasures</a> : cube_def -&gt; measure_def list
  val <a href="#val-alldimroles">allDimRoles</a> : cube_def -&gt; string list
  val <a href="#val-isadditive">isAdditive</a> : agg_kind -&gt; bool
  val <a href="#val-issemiadditive">isSemiAdditive</a> : agg_kind -&gt; bool
end
</pre>

## Types &amp; Exceptions

### <a name="type-account_type"></a>`account_type`

```sml
datatype account_type =
    AcctAsset
  | AcctLiability
  | AcctEquity
  | AcctIncome
  | AcctExpense
  | AcctFlow
  | AcctBalance
  | AcctStatistical
```

Semantic account classification for [`AggByAccount`](#con-aggbyaccount) semi-additive financial measures.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-acctasset"></a>`AcctAsset` |  | Balance sheet asset (`LastNonEmpty` over Time). |
| <a name="con-acctliability"></a>`AcctLiability` |  | Balance sheet liability (`LastNonEmpty` over Time). |
| <a name="con-acctequity"></a>`AcctEquity` |  | Balance sheet equity (`LastNonEmpty` over Time). |
| <a name="con-acctincome"></a>`AcctIncome` |  | P&amp;L revenue (`Sum` over Time). |
| <a name="con-acctexpense"></a>`AcctExpense` |  | P&amp;L expense (`Sum` over Time). |
| <a name="con-acctflow"></a>`AcctFlow` |  | Generic flow measure (`Sum` over Time). |
| <a name="con-acctbalance"></a>`AcctBalance` |  | Generic point-in-time balance (`LastNonEmpty` over Time). |
| <a name="con-acctstatistical"></a>`AcctStatistical` |  | Statistical / headcount measure (`AverageOfChildren` over Time). |

### <a name="type-agg_kind"></a>`agg_kind`

```sml
datatype agg_kind =
    AggSum
  | AggCount
  | AggMin
  | AggMax
  | AggDistinctCount
  | AggAvg
  | AggFirstChild
  | AggLastChild
  | AggFirstNonEmpty
  | AggLastNonEmpty
  | AggAvgOfChildren
  | AggByAccount of account_type -> agg_kind
```

Aggregation semantics of a base cube measure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aggsum"></a>`AggSum` |  | Additive sum. |
| <a name="con-aggcount"></a>`AggCount` |  | Row / non-null count. |
| <a name="con-aggmin"></a>`AggMin` |  | Minimum across cells. |
| <a name="con-aggmax"></a>`AggMax` |  | Maximum across cells. |
| <a name="con-aggdistinctcount"></a>`AggDistinctCount` |  | Non-additive exact distinct count. |
| <a name="con-aggavg"></a>`AggAvg` |  | Mean (tracked via sum/count pair for exact rollups). |
| <a name="con-aggfirstchild"></a>`AggFirstChild` |  | Semi-additive: first child over Time, sum over non-Time. |
| <a name="con-agglastchild"></a>`AggLastChild` |  | Semi-additive: last child over Time, sum over non-Time. |
| <a name="con-aggfirstnonempty"></a>`AggFirstNonEmpty` |  | Semi-additive: first non-empty leaf over Time, sum over non-Time. |
| <a name="con-agglastnonempty"></a>`AggLastNonEmpty` |  | Semi-additive: last non-empty leaf over Time, sum over non-Time. |
| <a name="con-aggavgofchildren"></a>`AggAvgOfChildren` |  | Semi-additive: average of non-empty children over Time, sum over non-Time. |
| <a name="con-aggbyaccount"></a>`AggByAccount` | `account_type -> agg_kind` | Account-driven semi-additive aggregation (Chart of Accounts). |

### <a name="type-precision_mode"></a>`precision_mode`

```sml
datatype precision_mode =
    PrecReal
  | PrecRational
  | PrecInt64
```

Storage and rollup numeric precision for a base measure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-precreal"></a>`PrecReal` |  | Unboxed `RealVector` IEEE-754 fast-path. |
| <a name="con-precrational"></a>`PrecRational` |  | Exact `Rational.t` arithmetic (zero floating-point drift). |
| <a name="con-precint64"></a>`PrecInt64` |  | Exact 64-bit integer counts/quantities. |

### <a name="type-dialect_mode"></a>`dialect_mode`

```sml
datatype dialect_mode =
    DialectSsas
  | DialectMondrian3
```

MDX semantic compatibility dialect.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dialectssas"></a>`DialectSsas` |  | SSAS 2005+ / Mondrian 4: auto-exists enabled, `&[key]`, pass-based `SCOPE`/`FREEZE`. |
| <a name="con-dialectmondrian3"></a>`DialectMondrian3` |  | Mondrian 3 compatibility: Cartesian intra-dimension tuples (no auto-exists). |

### <a name="type-measure_def"></a>`measure_def`

```sml
type measure_def = {
  name : string,
  sourceCol : string,
  aggKind : agg_kind,
  precision : precision_mode,
  formatString : string option,
  visible : bool,
  timeDim : string option,
  accountDim : string option,
  nonEmptyBehavior : string list,
  description : string
}
```

Base measure specification inside a measure group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-measure_def.name"></a>`name` | `string` | Measure name (accessed as `[Measures].[name]`). |
| <a name="fld-measure_def.sourcecol"></a>`sourceCol` | `string` | Fact table column name (empty for row-count measures). |
| <a name="fld-measure_def.aggkind"></a>`aggKind` | `agg_kind` | Additive, non-additive, or semi-additive rule. |
| <a name="fld-measure_def.precision"></a>`precision` | `precision_mode` | [`PrecReal`](#con-precreal), [`PrecRational`](#con-precrational), or [`PrecInt64`](#con-precint64). |
| <a name="fld-measure_def.formatstring"></a>`formatString` | `string option` | Default Excel/SSAS `FORMAT_STRING`. |
| <a name="fld-measure_def.visible"></a>`visible` | `bool` | Whether shown in `MDSCHEMA_MEASURES` and `[Measures].Members`. |
| <a name="fld-measure_def.timedim"></a>`timeDim` | `string option` | Time dimension role name for semi-additive measures. |
| <a name="fld-measure_def.accountdim"></a>`accountDim` | `string option` | Account dimension name for [`AggByAccount`](#con-aggbyaccount). |
| <a name="fld-measure_def.nonemptybehavior"></a>`nonEmptyBehavior` | `string list` | Base measure names governing fast `NON EMPTY` pruning. |
| <a name="fld-measure_def.description"></a>`description` | `string` | Documentation string surfaced in XMLA `Discover`. |

### <a name="type-snowflake_join"></a>`snowflake_join`

```sml
type snowflake_join = {
  tableName : string,
  leftKey : string,
  rightKey : string
}
```

Snowflake join hop connecting an outer dimension table to a parent lookup table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snowflake_join.tablename"></a>`tableName` | `string` | Joined dimension table name. |
| <a name="fld-snowflake_join.leftkey"></a>`leftKey` | `string` | Foreign key column on the child table. |
| <a name="fld-snowflake_join.rightkey"></a>`rightKey` | `string` | Primary key column on `tableName`. |

### <a name="type-dim_usage"></a>`dim_usage`

```sml
type dim_usage = {
  roleName : string,
  dimName : string,
  factKeyCol : string,
  dimKeyCol : string,
  snowflake : snowflake_join list,
  degenerate : bool
}
```

Binding of a conformed or role-playing dimension onto one measure group's fact table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dim_usage.rolename"></a>`roleName` | `string` | Dimension name as visible in this cube (e.g., `"OrderDate"`). |
| <a name="fld-dim_usage.dimname"></a>`dimName` | `string` | Conformed dimension definition name (e.g., `"Date"`). |
| <a name="fld-dim_usage.factkeycol"></a>`factKeyCol` | `string` | Foreign key column in the fact table. |
| <a name="fld-dim_usage.dimkeycol"></a>`dimKeyCol` | `string` | Primary key column in the dimension table. |
| <a name="fld-dim_usage.snowflake"></a>`snowflake` | `snowflake_join list` | Optional normalized snowflake join chain. |
| <a name="fld-dim_usage.degenerate"></a>`degenerate` | `bool` | `true` when dimension attributes live directly on the fact table. |

### <a name="type-measure_group"></a>`measure_group`

```sml
type measure_group = {
  name : string,
  factTable : string,
  dimUsages : dim_usage list,
  measures : measure_def list,
  ignoreUnrelatedDims : bool
}
```

Fact measure group (one per star/snowflake fact table; multi-cubes combine several).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-measure_group.name"></a>`name` | `string` | Measure group identifier. |
| <a name="fld-measure_group.facttable"></a>`factTable` | `string` | Logical or SQLite fact table name. |
| <a name="fld-measure_group.dimusages"></a>`dimUsages` | `dim_usage list` | Dimensions linked to this fact table. |
| <a name="fld-measure_group.measures"></a>`measures` | `measure_def list` | Measures sourced from this fact table. |
| <a name="fld-measure_group.ignoreunrelateddims"></a>`ignoreUnrelatedDims` | `bool` | SSAS `IgnoreUnrelatedDimensions` (`true`: repeat total; `false`: `Empty`). |

### <a name="type-calc_member_def"></a>`calc_member_def`

```sml
type calc_member_def = {
  uniqueName : string,
  formulaMdx : string,
  solveOrder : int,
  formatString : string option,
  visible : bool
}
```

Schema-level calculated member definition (parsed into [`MdxAst`](../str/MdxAst.md) on cube load).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calc_member_def.uniquename"></a>`uniqueName` | `string` | e.g. `"[Measures].[GrossMarginPct]"`. |
| <a name="fld-calc_member_def.formulamdx"></a>`formulaMdx` | `string` | MDX expression text. |
| <a name="fld-calc_member_def.solveorder"></a>`solveOrder` | `int` | Evaluation precedence (`0` default). |
| <a name="fld-calc_member_def.formatstring"></a>`formatString` | `string option` | Optional `FORMAT_STRING`. |
| <a name="fld-calc_member_def.visible"></a>`visible` | `bool` | Visibility flag. |

### <a name="type-named_set_def"></a>`named_set_def`

```sml
type named_set_def = {
  name : string,
  formulaMdx : string
}
```

Schema-level named set definition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-named_set_def.name"></a>`name` | `string` | Named set identifier. |
| <a name="fld-named_set_def.formulamdx"></a>`formulaMdx` | `string` | MDX set expression text. |

### <a name="type-perspective_def"></a>`perspective_def`

```sml
type perspective_def = {
  name : string,
  measures : string list,
  dimensions : string list,
  namedSets : string list
}
```

Named Perspective exposing a focused subset of a cube's schema.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-perspective_def.name"></a>`name` | `string` | Perspective name. |
| <a name="fld-perspective_def.measures"></a>`measures` | `string list` | Visible base &amp; calculated measure names. |
| <a name="fld-perspective_def.dimensions"></a>`dimensions` | `string list` | Visible dimension role names. |
| <a name="fld-perspective_def.namedsets"></a>`namedSets` | `string list` | Visible named set names. |

### <a name="type-cube_def"></a>`cube_def`

```sml
type cube_def = {
  name : string,
  description : string,
  measureGroups : measure_group list,
  calcMembers : calc_member_def list,
  namedSets : named_set_def list,
  mdxScript : string option,
  perspectives : perspective_def list,
  defaultMeasure : string option,
  defaultDialect : dialect_mode
}
```

Complete schema of a single cube or virtual multi-cube.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cube_def.name"></a>`name` | `string` | Cube name (`FROM [name]`). |
| <a name="fld-cube_def.description"></a>`description` | `string` | Cube description. |
| <a name="fld-cube_def.measuregroups"></a>`measureGroups` | `measure_group list` | One (star/snowflake) or multiple (virtual multi-cube) measure groups. |
| <a name="fld-cube_def.calcmembers"></a>`calcMembers` | `calc_member_def list` | Schema-attached calculated members. |
| <a name="fld-cube_def.namedsets"></a>`namedSets` | `named_set_def list` | Schema-attached named sets. |
| <a name="fld-cube_def.mdxscript"></a>`mdxScript` | `string option` | Optional pass-based `CALCULATE; SCOPE(...); ...` MDX script. |
| <a name="fld-cube_def.perspectives"></a>`perspectives` | `perspective_def list` | Named perspectives over this cube. |
| <a name="fld-cube_def.defaultmeasure"></a>`defaultMeasure` | `string option` | Default measure when `[Measures]` is omitted from slicer. |
| <a name="fld-cube_def.defaultdialect"></a>`defaultDialect` | `dialect_mode` | Default dialect ([`DialectSsas`](#con-dialectssas) or [`DialectMondrian3`](#con-dialectmondrian3)). |

### <a name="type-catalog_def"></a>`catalog_def`

```sml
type catalog_def = {
  name : string,
  cubes : cube_def list
}
```

Catalog grouping one or more cubes and shared conformed dimension metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-catalog_def.name"></a>`name` | `string` | Catalog name (XMLA `Catalog`). |
| <a name="fld-catalog_def.cubes"></a>`cubes` | `cube_def list` | Cubes defined in this catalog. |

### <a name="exn-schemaerror"></a>`SchemaError`

```sml
exception SchemaError of string
```

Raised on invalid cube/catalog schema definitions.

## Ergonomic Builders &amp; Validation

### <a name="val-measure"></a>`measure`

```sml
val measure : {name : string, sourceCol : string, aggKind : agg_kind} -> measure_def
```

`measure {name, sourceCol, aggKind}` constructs a visible [`PrecReal`](#con-precreal) base [`measure_def`](#type-measure_def) with sensible defaults.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-measure.name"></a>`name` | `string` |  |
| <a name="fld-measure.sourcecol"></a>`sourceCol` | `string` |  |
| <a name="fld-measure.aggkind"></a>`aggKind` | `agg_kind` |  |

### <a name="val-rationalmeasure"></a>`rationalMeasure`

```sml
val rationalMeasure : {name : string, sourceCol : string, aggKind : agg_kind} -> measure_def
```

`rationalMeasure {name, sourceCol, aggKind}` constructs an exact [`PrecRational`](#con-precrational) base [`measure_def`](#type-measure_def).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rationalmeasure.name"></a>`name` | `string` |  |
| <a name="fld-rationalmeasure.sourcecol"></a>`sourceCol` | `string` |  |
| <a name="fld-rationalmeasure.aggkind"></a>`aggKind` | `agg_kind` |  |

### <a name="val-withformat"></a>`withFormat`

```sml
val withFormat : string * measure_def -> measure_def
```

`withFormat (fmt, m)` attaches `FORMAT_STRING` `fmt` to `m`.

### <a name="val-withtimedim"></a>`withTimeDim`

```sml
val withTimeDim : string * measure_def -> measure_def
```

`withTimeDim (dimRole, m)` binds semi-additive measure `m` to time dimension role `dimRole`.

### <a name="val-dimusage"></a>`dimUsage`

```sml
val dimUsage : {roleName : string, dimName : string, factKeyCol : string, dimKeyCol : string} -> dim_usage
```

`dimUsage {roleName, dimName, factKeyCol, dimKeyCol}` constructs a standard star-schema [`dim_usage`](#type-dim_usage).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dimusage.rolename"></a>`roleName` | `string` |  |
| <a name="fld-dimusage.dimname"></a>`dimName` | `string` |  |
| <a name="fld-dimusage.factkeycol"></a>`factKeyCol` | `string` |  |
| <a name="fld-dimusage.dimkeycol"></a>`dimKeyCol` | `string` |  |

### <a name="val-starcube"></a>`starCube`

```sml
val starCube : {name : string, factTable : string, dims : dim_usage list, measures : measure_def list} -> cube_def
```

`starCube {name, factTable, dims, measures}` constructs a single-measure-group star-schema [`cube_def`](#type-cube_def).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-starcube.name"></a>`name` | `string` |  |
| <a name="fld-starcube.facttable"></a>`factTable` | `string` |  |
| <a name="fld-starcube.dims"></a>`dims` | `dim_usage list` |  |
| <a name="fld-starcube.measures"></a>`measures` | `measure_def list` |  |

### <a name="val-virtualcube"></a>`virtualCube`

```sml
val virtualCube : {
  name : string,
  measureGroups : measure_group list,
  calcMembers : calc_member_def list,
  namedSets : named_set_def list
} -> cube_def
```

`virtualCube {name, measureGroups, calcMembers, namedSets}` constructs a multi-cube schema over conformed dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-virtualcube.name"></a>`name` | `string` |  |
| <a name="fld-virtualcube.measuregroups"></a>`measureGroups` | `measure_group list` |  |
| <a name="fld-virtualcube.calcmembers"></a>`calcMembers` | `calc_member_def list` |  |
| <a name="fld-virtualcube.namedsets"></a>`namedSets` | `named_set_def list` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : cube_def -> string list
```

`validate cube` returns a list of schema diagnostics (empty list means valid).

### <a name="val-validateorraise"></a>`validateOrRaise`

```sml
val validateOrRaise : cube_def -> unit
```

`validateOrRaise cube` raises [`SchemaError`](#exn-schemaerror) if `validate cube` is non-empty.

### <a name="val-allmeasures"></a>`allMeasures`

```sml
val allMeasures : cube_def -> measure_def list
```

`allMeasures cube` lists every base [`measure_def`](#type-measure_def) across all measure groups of `cube`.

### <a name="val-alldimroles"></a>`allDimRoles`

```sml
val allDimRoles : cube_def -> string list
```

`allDimRoles cube` returns the deduplicated list of dimension role names across all measure groups of `cube`.

### <a name="val-isadditive"></a>`isAdditive`

```sml
val isAdditive : agg_kind -> bool
```

`isAdditive k` is `true` for [`AggSum`](#con-aggsum), [`AggCount`](#con-aggcount), [`AggMin`](#con-aggmin), and [`AggMax`](#con-aggmax).

### <a name="val-issemiadditive"></a>`isSemiAdditive`

```sml
val isSemiAdditive : agg_kind -> bool
```

`isSemiAdditive k` is `true` for [`AggFirstChild`](#con-aggfirstchild), [`AggLastChild`](#con-agglastchild), [`AggFirstNonEmpty`](#con-aggfirstnonempty), [`AggLastNonEmpty`](#con-agglastnonempty), [`AggAvgOfChildren`](#con-aggavgofchildren), and [`AggByAccount`](#con-aggbyaccount).

---

<sub>Generated by runedoc from lib/cube/cube\_schema\_sig.sml; do not edit.</sub>
