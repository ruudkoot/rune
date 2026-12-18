# structure Cube

[Cube](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **Cube**

|  |  |
| --- | --- |
| Signature | [`CUBE`](../sig/CUBE.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/cube/cube.sml](../../../../lib/cube/cube.sml) |

## Synopsis

```sml
structure Cube :> CUBE
```

Top-level pure-SML '97 multidimensional OLAP &amp; MDX cube facade unifying
ROLAP, MOLAP, HOLAP, HRU cuboid optimization, RelIvm incremental refresh,
DRILLTHROUGH, UPDATE CUBE writeback, role security, and multi-cube catalogs.

## Members

What each means is on [`CUBE`](../sig/CUBE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`build_options`](../sig/CUBE.md#type-build_options) | `{autoAdviseCuboids : bool, denseThreshold : real, dialect : CubeSchema.dialect_mode, limits : {maxAxisTuples : int, maxCells : int, maxCuboidBytes : int, maxRecursionDepth : int, maxSchemaBytes : int, maxSetSize : int, maxWritebackLeaves : int, maxXmlDepth : int}, maxAutoCuboids : int, mode : CubeStore.storage_mode}` |
| type | [`catalog`](../sig/CUBE.md#type-catalog) | *a type of its own* |
| datatype | [`fact_source`](../sig/CUBE.md#type-fact_source) | `FactRel` &#124; `FactSqlite` |
| type | [`t`](../sig/CUBE.md#type-t) | *a type of its own* |
| exception | [`CubeError`](../sig/CUBE.md#exn-cubeerror) | `of string` |
| val | [`activeRole`](../sig/CUBE.md#val-activerole) | `t -> {allowedCubes : string list option, allowedMeasures : string list option, cellGrant : {readExpr : MdxAst.expr option, writeExpr : MdxAst.expr option}, deniedMeasures : string list, drillthroughAllowed : bool, hierarchyGrants : {allowedMembers : string list option, defaultMember : string option, deniedMembers : string list, dimName : string, hierName : string, visualTotals : bool} list, name : string, writebackAllowed : bool} option` |
| val | [`activeScenario`](../sig/CUBE.md#val-activescenario) | `t -> CubeWriteback.scenario option` |
| val | [`adviseCuboids`](../sig/CUBE.md#val-advisecuboids) | `{budgetBytes : int, maxCuboids : int, measureGroup : string, workload : (string * int) list list option} -> t -> {estimatedBytes : int, estimatedSpeedup : real, latticeNodes : int, selected : (string * int) list list}` |
| val | [`applyDelta`](../sig/CUBE.md#val-applydelta) | `{deletions : Rel.t, insertions : Rel.t, measureGroup : string} -> t -> t` |
| val | [`build`](../sig/CUBE.md#val-build) | `{dimensions : CubeDim.dimension list, facts : (string * fact_source) list, schema : {calcMembers : {formatString : string option, formulaMdx : string, solveOrder : int, uniqueName : string, visible : bool} list, defaultDialect : CubeSchema.dialect_mode, defaultMeasure : string option, description : string, mdxScript : string option, measureGroups : {dimUsages : {degenerate : bool, dimKeyCol : string, dimName : string, factKeyCol : string, roleName : string, snowflake : {leftKey : string, rightKey : string, tableName : string} list} list, factTable : string, ignoreUnrelatedDims : bool, measures : {accountDim : string option, aggKind : CubeSchema.agg_kind, description : string, formatString : string option, name : string, nonEmptyBehavior : string list, precision : CubeSchema.precision_mode, sourceCol : string, timeDim : string option, visible : bool} list, name : string} list, name : string, namedSets : {formulaMdx : string, name : string} list, perspectives : {dimensions : string list, measures : string list, name : string, namedSets : string list} list}} -> t` |
| val | [`buildWithOptions`](../sig/CUBE.md#val-buildwithoptions) | `build_options -> {dimensions : CubeDim.dimension list, facts : (string * fact_source) list, schema : {calcMembers : {formatString : string option, formulaMdx : string, solveOrder : int, uniqueName : string, visible : bool} list, defaultDialect : CubeSchema.dialect_mode, defaultMeasure : string option, description : string, mdxScript : string option, measureGroups : {dimUsages : {degenerate : bool, dimKeyCol : string, dimName : string, factKeyCol : string, roleName : string, snowflake : {leftKey : string, rightKey : string, tableName : string} list} list, factTable : string, ignoreUnrelatedDims : bool, measures : {accountDim : string option, aggKind : CubeSchema.agg_kind, description : string, formatString : string option, name : string, nonEmptyBehavior : string list, precision : CubeSchema.precision_mode, sourceCol : string, timeDim : string option, visible : bool} list, name : string} list, name : string, namedSets : {formulaMdx : string, name : string} list, perspectives : {dimensions : string list, measures : string list, name : string, namedSets : string list} list}} -> t` |
| val | [`catalogCubes`](../sig/CUBE.md#val-catalogcubes) | `catalog -> t list` |
| val | [`catalogName`](../sig/CUBE.md#val-catalogname) | `catalog -> string` |
| val | [`cuboidAsBackend`](../sig/CUBE.md#val-cuboidasbackend) | `string * (string * int) list -> t -> RelPlan.backend_source option` |
| val | [`cuboidStats`](../sig/CUBE.md#val-cuboidstats) | `t -> {hits : int, id : (string * int) list, layout : CubeStore.cuboid_layout, measureGroup : string, memoryBytes : int, refreshes : int, rowCount : int} list` |
| val | [`defaultOptions`](../sig/CUBE.md#val-defaultoptions) | `build_options` |
| val | [`dialect`](../sig/CUBE.md#val-dialect) | `t -> CubeSchema.dialect_mode` |
| val | [`dimensions`](../sig/CUBE.md#val-dimensions) | `t -> CubeDim.dimension list` |
| val | [`drillDown`](../sig/CUBE.md#val-drilldown) | `{axis : MdxAst.axis_id, cellSet : CellSet.t, memberMun : string} -> t -> CellSet.t` |
| val | [`drillthroughCell`](../sig/CUBE.md#val-drillthroughcell) | `{cellSet : CellSet.t, coords : int list, maxRows : int option} -> t -> Rel.t` |
| val | [`drillthroughMdx`](../sig/CUBE.md#val-drillthroughmdx) | `t -> string -> Rel.t` |
| val | [`executeInCatalog`](../sig/CUBE.md#val-executeincatalog) | `catalog -> string -> CellSet.t` |
| val | [`executeMdx`](../sig/CUBE.md#val-executemdx) | `t -> string -> CellSet.t` |
| val | [`executeSelect`](../sig/CUBE.md#val-executeselect) | `t -> MdxAst.select_query -> CellSet.t` |
| val | [`explainMdx`](../sig/CUBE.md#val-explainmdx) | `t -> string -> string` |
| val | [`findCube`](../sig/CUBE.md#val-findcube) | `catalog * string -> t option` |
| val | [`findDimension`](../sig/CUBE.md#val-finddimension) | `t * string -> CubeDim.dimension option` |
| val | [`limits`](../sig/CUBE.md#val-limits) | `t -> {maxAxisTuples : int, maxCells : int, maxCuboidBytes : int, maxRecursionDepth : int, maxSchemaBytes : int, maxSetSize : int, maxWritebackLeaves : int, maxXmlDepth : int}` |
| val | [`makeCatalog`](../sig/CUBE.md#val-makecatalog) | `{cubes : t list, name : string} -> catalog` |
| val | [`materializeCuboids`](../sig/CUBE.md#val-materializecuboids) | `string * (string * int) list list -> t -> t` |
| val | [`materializeHru`](../sig/CUBE.md#val-materializehru) | `{budgetBytes : int, maxCuboids : int, measureGroup : string, workload : (string * int) list list option} -> t -> t * {estimatedBytes : int, estimatedSpeedup : real, latticeNodes : int, selected : (string * int) list list}` |
| val | [`name`](../sig/CUBE.md#val-name) | `t -> string` |
| val | [`planMdx`](../sig/CUBE.md#val-planmdx) | `t -> string -> CubePlan.t` |
| val | [`planSelect`](../sig/CUBE.md#val-planselect) | `t -> MdxAst.select_query -> CubePlan.t` |
| val | [`query`](../sig/CUBE.md#val-query) | `t -> CubeQuery.query -> CellSet.t` |
| val | [`refresh`](../sig/CUBE.md#val-refresh) | `t -> t` |
| val | [`rollUp`](../sig/CUBE.md#val-rollup) | `{axis : MdxAst.axis_id, cellSet : CellSet.t, memberMun : string} -> t -> CellSet.t` |
| val | [`schema`](../sig/CUBE.md#val-schema) | `t -> {calcMembers : {formatString : string option, formulaMdx : string, solveOrder : int, uniqueName : string, visible : bool} list, defaultDialect : CubeSchema.dialect_mode, defaultMeasure : string option, description : string, mdxScript : string option, measureGroups : {dimUsages : {degenerate : bool, dimKeyCol : string, dimName : string, factKeyCol : string, roleName : string, snowflake : {leftKey : string, rightKey : string, tableName : string} list} list, factTable : string, ignoreUnrelatedDims : bool, measures : {accountDim : string option, aggKind : CubeSchema.agg_kind, description : string, formatString : string option, name : string, nonEmptyBehavior : string list, precision : CubeSchema.precision_mode, sourceCol : string, timeDim : string option, visible : bool} list, name : string} list, name : string, namedSets : {formulaMdx : string, name : string} list, perspectives : {dimensions : string list, measures : string list, name : string, namedSets : string list} list}` |
| val | [`slice`](../sig/CUBE.md#val-slice) | `{cols : string list, rows : string list, whereMuns : string list} -> t -> CellSet.t` |
| val | [`storageMode`](../sig/CUBE.md#val-storagemode) | `t -> CubeStore.storage_mode` |
| val | [`updateCubeMdx`](../sig/CUBE.md#val-updatecubemdx) | `t -> string -> t * {allocatedSum : CubeVal.cell_val, leavesUpdated : int, scenario : CubeWriteback.scenario, targetDelta : CubeVal.cell_val}` |
| val | [`withDialect`](../sig/CUBE.md#val-withdialect) | `CubeSchema.dialect_mode -> t -> t` |
| val | [`withLimits`](../sig/CUBE.md#val-withlimits) | `{maxAxisTuples : int, maxCells : int, maxCuboidBytes : int, maxRecursionDepth : int, maxSchemaBytes : int, maxSetSize : int, maxWritebackLeaves : int, maxXmlDepth : int} -> t -> t` |
| val | [`withMode`](../sig/CUBE.md#val-withmode) | `CubeStore.storage_mode -> t -> t` |
| val | [`withPerspective`](../sig/CUBE.md#val-withperspective) | `string option -> t -> t` |
| val | [`withRole`](../sig/CUBE.md#val-withrole) | `{allowedCubes : string list option, allowedMeasures : string list option, cellGrant : {readExpr : MdxAst.expr option, writeExpr : MdxAst.expr option}, deniedMeasures : string list, drillthroughAllowed : bool, hierarchyGrants : {allowedMembers : string list option, defaultMember : string option, deniedMembers : string list, dimName : string, hierName : string, visualTotals : bool} list, name : string, writebackAllowed : bool} option -> t -> t` |
| val | [`withScenario`](../sig/CUBE.md#val-withscenario) | `CubeWriteback.scenario option -> t -> t` |
| val | [`withScript`](../sig/CUBE.md#val-withscript) | `string -> t -> t` |

---

<sub>Generated by runedoc from lib/cube/cube.sml; do not edit.</sub>
