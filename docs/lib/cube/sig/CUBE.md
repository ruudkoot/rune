# signature CUBE

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_sig.sml](../../../../lib/cube/cube_sig.sml) |

## Synopsis

```sml
signature CUBE
structure Cube :> CUBE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Cube`](../str/Cube.md) | Top-level pure-SML '97 multidimensional OLAP &amp; MDX cube facade unifying ROLAP, MOLAP, HOLAP, HRU cuboid optimization, RelIvm incremental refresh, DRILLTHROUGH, UPDATE CUBE writeback, role security, and multi-cube catalogs. | [lib/cube/cube.sml](../../../../lib/cube/cube.sml) |

Top-level pure-SML '97 multidimensional OLAP &amp; MDX cube engine unifying
ROLAP ([`Rel`](../../relation/str/Rel.md)/[`RelSqlite`](../../relation/str/RelSqlite.md) pushdown), MOLAP (compressed surrogate cuboids +
HRU greedy advisor), HOLAP (covering-cuboid routing + [`RelIvm`](../../relation/str/RelIvm.md) incremental
refresh), pass-based `SCOPE`/`SOLVE_ORDER` MDX evaluation, `DRILLTHROUGH`,
immutable `UPDATE CUBE` writeback scenarios, and role-based security.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Defaults, Construction &amp; Configuration](#defaults-construction--configuration) &middot;
[Inspection](#inspection) &middot;
[Cuboid Lattice Optimization, Materialization &amp; Incremental Refresh](#cuboid-lattice-optimization-materialization--incremental-refresh) &middot;
[MDX &amp; Typed SML Query Execution, Planning, Drill-Through &amp; Writeback](#mdx--typed-sml-query-execution-planning-drill-through--writeback) &middot;
[Ergonomic High-Level OLAP Navigation](#ergonomic-high-level-olap-navigation) &middot;
[Multi-Cube Catalog](#multi-cube-catalog)

## Interface

<pre>
signature CUBE =
sig
  datatype <a href="#type-fact_source">fact_source</a> =
      <a href="#con-factrel">FactRel</a> of Rel.t
    | <a href="#con-factsqlite">FactSqlite</a> of {
        <a href="#fld-factsqlite.db">db</a> : Sqlite.db,
        <a href="#fld-factsqlite.table">table</a> : string,
        <a href="#fld-factsqlite.cols">cols</a> : RelCol.any_col list
      }
  type <a href="#type-build_options">build_options</a> = {
    <a href="#fld-build_options.mode">mode</a> : CubeStore.storage_mode,
    <a href="#fld-build_options.dialect">dialect</a> : CubeSchema.dialect_mode,
    <a href="#fld-build_options.limits">limits</a> : CubeVal.limits,
    <a href="#fld-build_options.autoadvisecuboids">autoAdviseCuboids</a> : bool,
    <a href="#fld-build_options.maxautocuboids">maxAutoCuboids</a> : int,
    <a href="#fld-build_options.densethreshold">denseThreshold</a> : real
  }
  type <a href="#type-t">t</a>
  type <a href="#type-catalog">catalog</a>
  exception <a href="#exn-cubeerror">CubeError</a> of string
  val <a href="#val-defaultoptions">defaultOptions</a> : build_options
  val <a href="#val-build">build</a> : {
    <a href="#fld-build.schema">schema</a> : CubeSchema.cube_def,
    <a href="#fld-build.dimensions">dimensions</a> : CubeDim.dimension list,
    <a href="#fld-build.facts">facts</a> : (string * fact_source) list
  } -&gt; t
  val <a href="#val-buildwithoptions">buildWithOptions</a> : build_options -&gt; {
    <a href="#fld-buildwithoptions.schema">schema</a> : CubeSchema.cube_def,
    <a href="#fld-buildwithoptions.dimensions">dimensions</a> : CubeDim.dimension list,
    <a href="#fld-buildwithoptions.facts">facts</a> : (string * fact_source) list
  } -&gt; t
  val <a href="#val-withmode">withMode</a> : CubeStore.storage_mode -&gt; t -&gt; t
  val <a href="#val-withdialect">withDialect</a> : CubeSchema.dialect_mode -&gt; t -&gt; t
  val <a href="#val-withlimits">withLimits</a> : CubeVal.limits -&gt; t -&gt; t
  val <a href="#val-withrole">withRole</a> : CubeSecurity.role option -&gt; t -&gt; t
  val <a href="#val-withperspective">withPerspective</a> : string option -&gt; t -&gt; t
  val <a href="#val-withscenario">withScenario</a> : CubeWriteback.scenario option -&gt; t -&gt; t
  val <a href="#val-withscript">withScript</a> : string -&gt; t -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-schema">schema</a> : t -&gt; CubeSchema.cube_def
  val <a href="#val-dimensions">dimensions</a> : t -&gt; CubeDim.dimension list
  val <a href="#val-finddimension">findDimension</a> : t * string -&gt; CubeDim.dimension option
  val <a href="#val-storagemode">storageMode</a> : t -&gt; CubeStore.storage_mode
  val <a href="#val-dialect">dialect</a> : t -&gt; CubeSchema.dialect_mode
  val <a href="#val-limits">limits</a> : t -&gt; CubeVal.limits
  val <a href="#val-activescenario">activeScenario</a> : t -&gt; CubeWriteback.scenario option
  val <a href="#val-activerole">activeRole</a> : t -&gt; CubeSecurity.role option
  val <a href="#val-advisecuboids">adviseCuboids</a> : {
    <a href="#fld-advisecuboids.measuregroup">measureGroup</a> : string,
    <a href="#fld-advisecuboids.budgetbytes">budgetBytes</a> : int,
    <a href="#fld-advisecuboids.maxcuboids">maxCuboids</a> : int,
    <a href="#fld-advisecuboids.workload">workload</a> : CubeStore.cuboid_id list option
  } -&gt; t -&gt; CubeStore.hru_plan
  val <a href="#val-materializecuboids">materializeCuboids</a> : string * CubeStore.cuboid_id list -&gt; t -&gt; t
  val <a href="#val-materializehru">materializeHru</a> : {
    <a href="#fld-materializehru.measuregroup">measureGroup</a> : string,
    <a href="#fld-materializehru.budgetbytes">budgetBytes</a> : int,
    <a href="#fld-materializehru.maxcuboids">maxCuboids</a> : int,
    <a href="#fld-materializehru.workload">workload</a> : CubeStore.cuboid_id list option
  } -&gt; t -&gt; t * CubeStore.hru_plan
  val <a href="#val-cuboidstats">cuboidStats</a> : t -&gt; CubeStore.cuboid_stats list
  val <a href="#val-cuboidasbackend">cuboidAsBackend</a> : string * CubeStore.cuboid_id -&gt; t -&gt; RelPlan.backend_source option
  val <a href="#val-applydelta">applyDelta</a> : {
    <a href="#fld-applydelta.measuregroup">measureGroup</a> : string,
    <a href="#fld-applydelta.insertions">insertions</a> : Rel.t,
    <a href="#fld-applydelta.deletions">deletions</a> : Rel.t
  } -&gt; t -&gt; t
  val <a href="#val-refresh">refresh</a> : t -&gt; t
  val <a href="#val-planmdx">planMdx</a> : t -&gt; string -&gt; CubePlan.t
  val <a href="#val-planselect">planSelect</a> : t -&gt; MdxAst.select_query -&gt; CubePlan.t
  val <a href="#val-explainmdx">explainMdx</a> : t -&gt; string -&gt; string
  val <a href="#val-executemdx">executeMdx</a> : t -&gt; string -&gt; CellSet.t
  val <a href="#val-executeselect">executeSelect</a> : t -&gt; MdxAst.select_query -&gt; CellSet.t
  val <a href="#val-query">query</a> : t -&gt; CubeQuery.query -&gt; CellSet.t
  val <a href="#val-drillthroughmdx">drillthroughMdx</a> : t -&gt; string -&gt; Rel.t
  val <a href="#val-drillthroughcell">drillthroughCell</a> : {
    <a href="#fld-drillthroughcell.cellset">cellSet</a> : CellSet.t,
    <a href="#fld-drillthroughcell.coords">coords</a> : int list,
    <a href="#fld-drillthroughcell.maxrows">maxRows</a> : int option
  } -&gt; t -&gt; Rel.t
  val <a href="#val-updatecubemdx">updateCubeMdx</a> : t -&gt; string -&gt; t * CubeWriteback.alloc_result
  val <a href="#val-slice">slice</a> : {<a href="#fld-slice.cols">cols</a> : string list, <a href="#fld-slice.rows">rows</a> : string list, <a href="#fld-slice.wheremuns">whereMuns</a> : string list} -&gt; t -&gt; CellSet.t
  val <a href="#val-drilldown">drillDown</a> : {<a href="#fld-drilldown.cellset">cellSet</a> : CellSet.t, <a href="#fld-drilldown.axis">axis</a> : MdxAst.axis_id, <a href="#fld-drilldown.membermun">memberMun</a> : string} -&gt; t -&gt; CellSet.t
  val <a href="#val-rollup">rollUp</a> : {<a href="#fld-rollup.cellset">cellSet</a> : CellSet.t, <a href="#fld-rollup.axis">axis</a> : MdxAst.axis_id, <a href="#fld-rollup.membermun">memberMun</a> : string} -&gt; t -&gt; CellSet.t
  val <a href="#val-makecatalog">makeCatalog</a> : {<a href="#fld-makecatalog.name">name</a> : string, <a href="#fld-makecatalog.cubes">cubes</a> : t list} -&gt; catalog
  val <a href="#val-catalogname">catalogName</a> : catalog -&gt; string
  val <a href="#val-catalogcubes">catalogCubes</a> : catalog -&gt; t list
  val <a href="#val-findcube">findCube</a> : catalog * string -&gt; t option
  val <a href="#val-executeincatalog">executeInCatalog</a> : catalog -&gt; string -&gt; CellSet.t
end
</pre>

## Types &amp; Exceptions

### <a name="type-fact_source"></a>`fact_source`

```sml
datatype fact_source =
    FactRel of Rel.t
  | FactSqlite of {
      db : Sqlite.db,
      table : string,
      cols : RelCol.any_col list
    }
```

Fact-table data source backing one measure group (in-memory [`Rel.t`](../../relation/sig/REL.md#type-t) or live SQLite pushdown).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-factrel"></a>`FactRel` | `Rel.t` |  |
| <a name="con-factsqlite"></a>`FactSqlite` | `{ db : Sqlite.db, table : string, cols : RelCol.any_col list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factsqlite.db"></a>`db` | `Sqlite.db` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factsqlite.table"></a>`table` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-factsqlite.cols"></a>`cols` | `RelCol.any_col list` |  |

### <a name="type-build_options"></a>`build_options`

```sml
type build_options = {
  mode : CubeStore.storage_mode,
  dialect : CubeSchema.dialect_mode,
  limits : CubeVal.limits,
  autoAdviseCuboids : bool,
  maxAutoCuboids : int,
  denseThreshold : real
}
```

Build-time options controlling initial storage mode, dialect, cuboid budget, and security/DoS limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_options.mode"></a>`mode` | `CubeStore.storage_mode` | Initial execution mode (`ModeHolap` default). |
| <a name="fld-build_options.dialect"></a>`dialect` | `CubeSchema.dialect_mode` | `DialectSsas` default or `DialectMondrian3`. |
| <a name="fld-build_options.limits"></a>`limits` | `CubeVal.limits` | Explicit DoS / bounded-memory resource caps. |
| <a name="fld-build_options.autoadvisecuboids"></a>`autoAdviseCuboids` | `bool` | When `true` in `ModeHolap`/`ModeMolap`, auto-select cuboids via HRU on build. |
| <a name="fld-build_options.maxautocuboids"></a>`maxAutoCuboids` | `int` | Maximum cuboids selected if `autoAdviseCuboids = true`. |
| <a name="fld-build_options.densethreshold"></a>`denseThreshold` | `real` | Density threshold `[0.0, 1.0]` for `DenseTile` vs. `SparseCsr` (default `0.25`). |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable live OLAP cube instance.

### <a name="type-catalog"></a>`catalog`

```sml
type catalog
```

Immutable named catalog of live cubes for multi-cube `FROM [Cube]` and XMLA `Discover`/`Execute`.

### <a name="exn-cubeerror"></a>`CubeError`

```sml
exception CubeError of string
```

Raised on invalid cube construction, unknown cube/member/measure, or execution failures.

## Defaults, Construction &amp; Configuration

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : build_options
```

Default build options (`ModeHolap`, `DialectSsas`, [`CubeVal.defaultLimits`](../sig/CUBE_VAL.md#val-defaultlimits), `autoAdviseCuboids = false`, `denseThreshold = 0.25`).

### <a name="val-build"></a>`build`

```sml
val build : {
  schema : CubeSchema.cube_def,
  dimensions : CubeDim.dimension list,
  facts : (string * fact_source) list
} -> t
```

`build spec` constructs a live [`Cube.t`](#type-t) under [`defaultOptions`](#val-defaultoptions).

**Raises** [`CubeError`](#exn-cubeerror) or [`CubeSchema.SchemaError`](../sig/CUBE_SCHEMA.md#exn-schemaerror) on schema/dimension mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build.schema"></a>`schema` | `CubeSchema.cube_def` |  |
| <a name="fld-build.dimensions"></a>`dimensions` | `CubeDim.dimension list` |  |
| <a name="fld-build.facts"></a>`facts` | `(string * fact_source) list` |  |

### <a name="val-buildwithoptions"></a>`buildWithOptions`

```sml
val buildWithOptions : build_options -> {
  schema : CubeSchema.cube_def,
  dimensions : CubeDim.dimension list,
  facts : (string * fact_source) list
} -> t
```

`buildWithOptions opts spec` constructs a live [`Cube.t`](#type-t) under explicit `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildwithoptions.schema"></a>`schema` | `CubeSchema.cube_def` |  |
| <a name="fld-buildwithoptions.dimensions"></a>`dimensions` | `CubeDim.dimension list` |  |
| <a name="fld-buildwithoptions.facts"></a>`facts` | `(string * fact_source) list` |  |

### <a name="val-withmode"></a>`withMode`

```sml
val withMode : CubeStore.storage_mode -> t -> t
```

`withMode mode c` returns a view of `c` executing under storage mode `mode` (`ModeRolap`, `ModeMolap`, `ModeHolap`).

### <a name="val-withdialect"></a>`withDialect`

```sml
val withDialect : CubeSchema.dialect_mode -> t -> t
```

`withDialect d c` switches MDX semantic compatibility (`DialectSsas` vs. `DialectMondrian3`).

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : CubeVal.limits -> t -> t
```

`withLimits lim c` attaches explicit DoS/memory limits `lim` to `c`.

### <a name="val-withrole"></a>`withRole`

```sml
val withRole : CubeSecurity.role option -> t -> t
```

`withRole roleOpt c` attaches or clears a [`CubeSecurity.role`](../sig/CUBE_SECURITY.md#type-role) for all subsequent queries, drill-throughs, and writebacks.

### <a name="val-withperspective"></a>`withPerspective`

```sml
val withPerspective : string option -> t -> t
```

`withPerspective nameOpt c` activates or clears a named perspective defined in `schema c`.

### <a name="val-withscenario"></a>`withScenario`

```sml
val withScenario : CubeWriteback.scenario option -> t -> t
```

`withScenario scOpt c` attaches or clears an immutable [`CubeWriteback.scenario`](../sig/CUBE_WRITEBACK.md#type-scenario) overlay on `c`.

### <a name="val-withscript"></a>`withScript`

```sml
val withScript : string -> t -> t
```

`withScript mdxScript c` attaches a pass-based `CALCULATE; SCOPE(...); ...` MDX cube script to `c`.

## Inspection

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name c` returns the cube name.

### <a name="val-schema"></a>`schema`

```sml
val schema : t -> CubeSchema.cube_def
```

`schema c` returns the effective [`CubeSchema.cube_def`](../sig/CUBE_SCHEMA.md#type-cube_def) (after any active perspective).

### <a name="val-dimensions"></a>`dimensions`

```sml
val dimensions : t -> CubeDim.dimension list
```

`dimensions c` returns all compiled [`CubeDim.dimension`](../sig/CUBE_DIM.md#type-dimension)s of `c`.

### <a name="val-finddimension"></a>`findDimension`

```sml
val findDimension : t * string -> CubeDim.dimension option
```

`findDimension (c, roleName)` looks up dimension role `roleName` in `c`.

### <a name="val-storagemode"></a>`storageMode`

```sml
val storageMode : t -> CubeStore.storage_mode
```

`storageMode c` returns the active [`CubeStore.storage_mode`](../sig/CUBE_STORE.md#type-storage_mode) of `c`.

### <a name="val-dialect"></a>`dialect`

```sml
val dialect : t -> CubeSchema.dialect_mode
```

`dialect c` returns the active [`CubeSchema.dialect_mode`](../sig/CUBE_SCHEMA.md#type-dialect_mode) of `c`.

### <a name="val-limits"></a>`limits`

```sml
val limits : t -> CubeVal.limits
```

`limits c` returns the active [`CubeVal.limits`](../sig/CUBE_VAL.md#type-limits) of `c`.

### <a name="val-activescenario"></a>`activeScenario`

```sml
val activeScenario : t -> CubeWriteback.scenario option
```

`activeScenario c` returns the currently attached writeback scenario, if any.

### <a name="val-activerole"></a>`activeRole`

```sml
val activeRole : t -> CubeSecurity.role option
```

`activeRole c` returns the currently attached security role, if any.

## Cuboid Lattice Optimization, Materialization &amp; Incremental Refresh

### <a name="val-advisecuboids"></a>`adviseCuboids`

```sml
val adviseCuboids : {
  measureGroup : string,
  budgetBytes : int,
  maxCuboids : int,
  workload : CubeStore.cuboid_id list option
} -> t -> CubeStore.hru_plan
```

`adviseCuboids {measureGroup, budgetBytes, maxCuboids, workload} c` runs the HRU greedy cuboid advisor on `c`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-advisecuboids.measuregroup"></a>`measureGroup` | `string` |  |
| <a name="fld-advisecuboids.budgetbytes"></a>`budgetBytes` | `int` |  |
| <a name="fld-advisecuboids.maxcuboids"></a>`maxCuboids` | `int` |  |
| <a name="fld-advisecuboids.workload"></a>`workload` | `CubeStore.cuboid_id list option` |  |

### <a name="val-materializecuboids"></a>`materializeCuboids`

```sml
val materializeCuboids : string * CubeStore.cuboid_id list -> t -> t
```

`materializeCuboids (mgName, ids) c` materializes cuboids `ids` for `mgName` into `c`'s [`CubeStore`](../str/CubeStore.md).

### <a name="val-materializehru"></a>`materializeHru`

```sml
val materializeHru : {
  measureGroup : string,
  budgetBytes : int,
  maxCuboids : int,
  workload : CubeStore.cuboid_id list option
} -> t -> t * CubeStore.hru_plan
```

`materializeHru {measureGroup, budgetBytes, maxCuboids, workload} c` runs [`adviseCuboids`](#val-advisecuboids) and materializes every selected cuboid in one step.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-materializehru.measuregroup"></a>`measureGroup` | `string` |  |
| <a name="fld-materializehru.budgetbytes"></a>`budgetBytes` | `int` |  |
| <a name="fld-materializehru.maxcuboids"></a>`maxCuboids` | `int` |  |
| <a name="fld-materializehru.workload"></a>`workload` | `CubeStore.cuboid_id list option` |  |

### <a name="val-cuboidstats"></a>`cuboidStats`

```sml
val cuboidStats : t -> CubeStore.cuboid_stats list
```

`cuboidStats c` returns [`CubeStore.cuboid_stats`](../sig/CUBE_STORE.md#type-cuboid_stats) for every materialized cuboid in `c`.

### <a name="val-cuboidasbackend"></a>`cuboidAsBackend`

```sml
val cuboidAsBackend : string * CubeStore.cuboid_id -> t -> RelPlan.backend_source option
```

`cuboidAsBackend (mgName, id) c` exports materialized cuboid `(mgName, id)` as a pushdown [`RelPlan.backend_source`](../../relation/sig/REL_PLAN.md#type-backend_source) for `lib/relation`.

### <a name="val-applydelta"></a>`applyDelta`

```sml
val applyDelta : {
  measureGroup : string,
  insertions : Rel.t,
  deletions : Rel.t
} -> t -> t
```

`applyDelta spec c` incrementally refreshes facts and additive cuboids of a measure group in O(\|delta\|) using [`RelIvm`](../../relation/str/RelIvm.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applydelta.measuregroup"></a>`measureGroup` | `string` |  |
| <a name="fld-applydelta.insertions"></a>`insertions` | `Rel.t` |  |
| <a name="fld-applydelta.deletions"></a>`deletions` | `Rel.t` |  |

### <a name="val-refresh"></a>`refresh`

```sml
val refresh : t -> t
```

`refresh c` rebuilds all materialized cuboids from the underlying fact sources.

## MDX &amp; Typed SML Query Execution, Planning, Drill-Through &amp; Writeback

### <a name="val-planmdx"></a>`planMdx`

```sml
val planMdx : t -> string -> CubePlan.t
```

`planMdx c mdx` parses and compiles MDX statement `mdx` into a [`CubePlan.t`](../sig/CUBE_PLAN.md#type-t) without executing storage scans.

### <a name="val-planselect"></a>`planSelect`

```sml
val planSelect : t -> MdxAst.select_query -> CubePlan.t
```

`planSelect c q` compiles [`MdxAst.select_query`](../sig/MDX_AST.md#type-select_query) `q` into a [`CubePlan.t`](../sig/CUBE_PLAN.md#type-t).

### <a name="val-explainmdx"></a>`explainMdx`

```sml
val explainMdx : t -> string -> string
```

`explainMdx c mdx` returns a readable text physical execution plan for `mdx`.

### <a name="val-executemdx"></a>`executeMdx`

```sml
val executeMdx : t -> string -> CellSet.t
```

`executeMdx c mdx` parses, plans, and executes MDX `SELECT` string `mdx` against `c`.

### <a name="val-executeselect"></a>`executeSelect`

```sml
val executeSelect : t -> MdxAst.select_query -> CellSet.t
```

`executeSelect c q` plans and executes [`MdxAst.select_query`](../sig/MDX_AST.md#type-select_query) `q` against `c`.

### <a name="val-query"></a>`query`

```sml
val query : t -> CubeQuery.query -> CellSet.t
```

`query c q` executes typed SML [`CubeQuery.query`](../sig/CUBE_QUERY.md#type-query) `q` against `c`.

### <a name="val-drillthroughmdx"></a>`drillthroughMdx`

```sml
val drillthroughMdx : t -> string -> Rel.t
```

`drillthroughMdx c mdx` executes an MDX `DRILLTHROUGH` statement and returns the underlying detail rows as [`Rel.t`](../../relation/sig/REL.md#type-t).

### <a name="val-drillthroughcell"></a>`drillthroughCell`

```sml
val drillthroughCell : {
  cellSet : CellSet.t,
  coords : int list,
  maxRows : int option
} -> t -> Rel.t
```

`drillthroughCell {cellSet, coords, maxRows} c` drills through cell `coords` of `cellSet` to underlying fact/dimension rows as [`Rel.t`](../../relation/sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-drillthroughcell.cellset"></a>`cellSet` | `CellSet.t` |  |
| <a name="fld-drillthroughcell.coords"></a>`coords` | `int list` |  |
| <a name="fld-drillthroughcell.maxrows"></a>`maxRows` | `int option` |  |

### <a name="val-updatecubemdx"></a>`updateCubeMdx`

```sml
val updateCubeMdx : t -> string -> t * CubeWriteback.alloc_result
```

`updateCubeMdx c mdx` executes an MDX `UPDATE CUBE` writeback statement into `c`'s immutable scenario overlay, returning `(updatedCube, allocResult)`.

## Ergonomic High-Level OLAP Navigation

### <a name="val-slice"></a>`slice`

```sml
val slice : {cols : string list, rows : string list, whereMuns : string list} -> t -> CellSet.t
```

`slice {cols, rows, whereMuns} c` executes a concise 2-axis slice query from bracketed MUN lists.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slice.cols"></a>`cols` | `string list` |  |
| <a name="fld-slice.rows"></a>`rows` | `string list` |  |
| <a name="fld-slice.wheremuns"></a>`whereMuns` | `string list` |  |

### <a name="val-drilldown"></a>`drillDown`

```sml
val drillDown : {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} -> t -> CellSet.t
```

`drillDown {cellSet, axis, memberMun} c` expands `memberMun` to its children on `axis` and re-evaluates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-drilldown.cellset"></a>`cellSet` | `CellSet.t` |  |
| <a name="fld-drilldown.axis"></a>`axis` | `MdxAst.axis_id` |  |
| <a name="fld-drilldown.membermun"></a>`memberMun` | `string` |  |

### <a name="val-rollup"></a>`rollUp`

```sml
val rollUp : {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} -> t -> CellSet.t
```

`rollUp {cellSet, axis, memberMun} c` collapses `memberMun` and its siblings to its parent on `axis` and re-evaluates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rollup.cellset"></a>`cellSet` | `CellSet.t` |  |
| <a name="fld-rollup.axis"></a>`axis` | `MdxAst.axis_id` |  |
| <a name="fld-rollup.membermun"></a>`memberMun` | `string` |  |

## Multi-Cube Catalog

### <a name="val-makecatalog"></a>`makeCatalog`

```sml
val makeCatalog : {name : string, cubes : t list} -> catalog
```

`makeCatalog {name, cubes}` creates a named catalog of live cubes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makecatalog.name"></a>`name` | `string` |  |
| <a name="fld-makecatalog.cubes"></a>`cubes` | `t list` |  |

### <a name="val-catalogname"></a>`catalogName`

```sml
val catalogName : catalog -> string
```

`catalogName cat` returns the catalog name.

### <a name="val-catalogcubes"></a>`catalogCubes`

```sml
val catalogCubes : catalog -> t list
```

`catalogCubes cat` lists all live cubes in `cat`.

### <a name="val-findcube"></a>`findCube`

```sml
val findCube : catalog * string -> t option
```

`findCube (cat, cubeName)` looks up cube `cubeName` in `cat` (case-insensitively).

### <a name="val-executeincatalog"></a>`executeInCatalog`

```sml
val executeInCatalog : catalog -> string -> CellSet.t
```

`executeInCatalog cat mdx` parses `mdx`, resolves `FROM [CubeName]` in `cat`, and executes it.

---

<sub>Generated by runedoc from lib/cube/cube\_sig.sml; do not edit.</sub>
