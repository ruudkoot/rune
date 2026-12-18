(* Top-level pure-SML '97 multidimensional OLAP & MDX cube engine unifying
   ROLAP (`Rel`/`RelSqlite` pushdown), MOLAP (compressed surrogate cuboids +
   HRU greedy advisor), HOLAP (covering-cuboid routing + `RelIvm` incremental
   refresh), pass-based `SCOPE`/`SOLVE_ORDER` MDX evaluation, `DRILLTHROUGH`,
   immutable `UPDATE CUBE` writeback scenarios, and role-based security.

   Area: Databases *)
signature CUBE =
sig
  (* ---- Types & Exceptions ---- *)

  (* Fact-table data source backing one measure group (in-memory `Rel.t` or live SQLite pushdown). *)
  datatype fact_source =
      FactRel of Rel.t
    | FactSqlite of {
        db : Sqlite.db,
        table : string,
        cols : RelCol.any_col list
      }

  (* Build-time options controlling initial storage mode, dialect, cuboid budget, and security/DoS limits. *)
  type build_options = {
    mode : CubeStore.storage_mode,          (* Initial execution mode (`ModeHolap` default). *)
    dialect : CubeSchema.dialect_mode,      (* `DialectSsas` default or `DialectMondrian3`. *)
    limits : CubeVal.limits,                (* Explicit DoS / bounded-memory resource caps. *)
    autoAdviseCuboids : bool,               (* When `true` in `ModeHolap`/`ModeMolap`, auto-select cuboids via HRU on build. *)
    maxAutoCuboids : int,                   (* Maximum cuboids selected if `autoAdviseCuboids = true`. *)
    denseThreshold : real                   (* Density threshold `[0.0, 1.0]` for `DenseTile` vs. `SparseCsr` (default `0.25`). *)
  }

  (* Immutable live OLAP cube instance. *)
  type t

  (* Immutable named catalog of live cubes for multi-cube `FROM [Cube]` and XMLA `Discover`/`Execute`. *)
  type catalog

  (* Raised on invalid cube construction, unknown cube/member/measure, or execution failures. *)
  exception CubeError of string

  (* ---- Defaults, Construction & Configuration ---- *)

  (* Default build options (`ModeHolap`, `DialectSsas`, `CubeVal.defaultLimits`, `autoAdviseCuboids = false`, `denseThreshold = 0.25`). *)
  val defaultOptions : build_options

  (* `build spec` constructs a live `Cube.t` under `defaultOptions`.

     Raises: `CubeError` or `CubeSchema.SchemaError` on schema/dimension mismatch. *)
  val build : {
    schema : CubeSchema.cube_def,
    dimensions : CubeDim.dimension list,
    facts : (string * fact_source) list
  } -> t

  (* `buildWithOptions opts spec` constructs a live `Cube.t` under explicit `opts`. *)
  val buildWithOptions : build_options -> {
    schema : CubeSchema.cube_def,
    dimensions : CubeDim.dimension list,
    facts : (string * fact_source) list
  } -> t

  (* `withMode mode c` returns a view of `c` executing under storage mode `mode` (`ModeRolap`, `ModeMolap`, `ModeHolap`). *)
  val withMode : CubeStore.storage_mode -> t -> t

  (* `withDialect d c` switches MDX semantic compatibility (`DialectSsas` vs. `DialectMondrian3`). *)
  val withDialect : CubeSchema.dialect_mode -> t -> t

  (* `withLimits lim c` attaches explicit DoS/memory limits `lim` to `c`. *)
  val withLimits : CubeVal.limits -> t -> t

  (* `withRole roleOpt c` attaches or clears a `CubeSecurity.role` for all subsequent queries, drill-throughs, and writebacks. *)
  val withRole : CubeSecurity.role option -> t -> t

  (* `withPerspective nameOpt c` activates or clears a named perspective defined in `schema c`. *)
  val withPerspective : string option -> t -> t

  (* `withScenario scOpt c` attaches or clears an immutable `CubeWriteback.scenario` overlay on `c`. *)
  val withScenario : CubeWriteback.scenario option -> t -> t

  (* `withScript mdxScript c` attaches a pass-based `CALCULATE; SCOPE(...); ...` MDX cube script to `c`. *)
  val withScript : string -> t -> t

  (* ---- Inspection ---- *)

  (* `name c` returns the cube name. *)
  val name : t -> string

  (* `schema c` returns the effective `CubeSchema.cube_def` (after any active perspective). *)
  val schema : t -> CubeSchema.cube_def

  (* `dimensions c` returns all compiled `CubeDim.dimension`s of `c`. *)
  val dimensions : t -> CubeDim.dimension list

  (* `findDimension (c, roleName)` looks up dimension role `roleName` in `c`. *)
  val findDimension : t * string -> CubeDim.dimension option

  (* `storageMode c` returns the active `CubeStore.storage_mode` of `c`. *)
  val storageMode : t -> CubeStore.storage_mode

  (* `dialect c` returns the active `CubeSchema.dialect_mode` of `c`. *)
  val dialect : t -> CubeSchema.dialect_mode

  (* `limits c` returns the active `CubeVal.limits` of `c`. *)
  val limits : t -> CubeVal.limits

  (* `activeScenario c` returns the currently attached writeback scenario, if any. *)
  val activeScenario : t -> CubeWriteback.scenario option

  (* `activeRole c` returns the currently attached security role, if any. *)
  val activeRole : t -> CubeSecurity.role option

  (* ---- Cuboid Lattice Optimization, Materialization & Incremental Refresh ---- *)

  (* `adviseCuboids {measureGroup, budgetBytes, maxCuboids, workload} c` runs the HRU greedy cuboid advisor on `c`. *)
  val adviseCuboids : {
    measureGroup : string,
    budgetBytes : int,
    maxCuboids : int,
    workload : CubeStore.cuboid_id list option
  } -> t -> CubeStore.hru_plan

  (* `materializeCuboids (mgName, ids) c` materializes cuboids `ids` for `mgName` into `c`'s `CubeStore`. *)
  val materializeCuboids : string * CubeStore.cuboid_id list -> t -> t

  (* `materializeHru {measureGroup, budgetBytes, maxCuboids, workload} c` runs `adviseCuboids` and materializes every selected cuboid in one step. *)
  val materializeHru : {
    measureGroup : string,
    budgetBytes : int,
    maxCuboids : int,
    workload : CubeStore.cuboid_id list option
  } -> t -> t * CubeStore.hru_plan

  (* `cuboidStats c` returns `CubeStore.cuboid_stats` for every materialized cuboid in `c`. *)
  val cuboidStats : t -> CubeStore.cuboid_stats list

  (* `cuboidAsBackend (mgName, id) c` exports materialized cuboid `(mgName, id)` as a pushdown `RelPlan.backend_source` for `lib/relation`. *)
  val cuboidAsBackend : string * CubeStore.cuboid_id -> t -> RelPlan.backend_source option

  (* `applyDelta spec c` incrementally refreshes facts and additive cuboids of a measure group in O(|delta|) using `RelIvm`. *)
  val applyDelta : {
    measureGroup : string,
    insertions : Rel.t,
    deletions : Rel.t
  } -> t -> t

  (* `refresh c` rebuilds all materialized cuboids from the underlying fact sources. *)
  val refresh : t -> t

  (* ---- MDX & Typed SML Query Execution, Planning, Drill-Through & Writeback ---- *)

  (* `planMdx c mdx` parses and compiles MDX statement `mdx` into a `CubePlan.t` without executing storage scans. *)
  val planMdx : t -> string -> CubePlan.t

  (* `planSelect c q` compiles `MdxAst.select_query` `q` into a `CubePlan.t`. *)
  val planSelect : t -> MdxAst.select_query -> CubePlan.t

  (* `explainMdx c mdx` returns a readable text physical execution plan for `mdx`. *)
  val explainMdx : t -> string -> string

  (* `executeMdx c mdx` parses, plans, and executes MDX `SELECT` string `mdx` against `c`. *)
  val executeMdx : t -> string -> CellSet.t

  (* `executeSelect c q` plans and executes `MdxAst.select_query` `q` against `c`. *)
  val executeSelect : t -> MdxAst.select_query -> CellSet.t

  (* `query c q` executes typed SML `CubeQuery.query` `q` against `c`. *)
  val query : t -> CubeQuery.query -> CellSet.t

  (* `drillthroughMdx c mdx` executes an MDX `DRILLTHROUGH` statement and returns the underlying detail rows as `Rel.t`. *)
  val drillthroughMdx : t -> string -> Rel.t

  (* `drillthroughCell {cellSet, coords, maxRows} c` drills through cell `coords` of `cellSet` to underlying fact/dimension rows as `Rel.t`. *)
  val drillthroughCell : {
    cellSet : CellSet.t,
    coords : int list,
    maxRows : int option
  } -> t -> Rel.t

  (* `updateCubeMdx c mdx` executes an MDX `UPDATE CUBE` writeback statement into `c`'s immutable scenario overlay, returning `(updatedCube, allocResult)`. *)
  val updateCubeMdx : t -> string -> t * CubeWriteback.alloc_result

  (* ---- Ergonomic High-Level OLAP Navigation ---- *)

  (* `slice {cols, rows, whereMuns} c` executes a concise 2-axis slice query from bracketed MUN lists. *)
  val slice : {cols : string list, rows : string list, whereMuns : string list} -> t -> CellSet.t

  (* `drillDown {cellSet, axis, memberMun} c` expands `memberMun` to its children on `axis` and re-evaluates. *)
  val drillDown : {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} -> t -> CellSet.t

  (* `rollUp {cellSet, axis, memberMun} c` collapses `memberMun` and its siblings to its parent on `axis` and re-evaluates. *)
  val rollUp : {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} -> t -> CellSet.t

  (* ---- Multi-Cube Catalog ---- *)

  (* `makeCatalog {name, cubes}` creates a named catalog of live cubes. *)
  val makeCatalog : {name : string, cubes : t list} -> catalog

  (* `catalogName cat` returns the catalog name. *)
  val catalogName : catalog -> string

  (* `catalogCubes cat` lists all live cubes in `cat`. *)
  val catalogCubes : catalog -> t list

  (* `findCube (cat, cubeName)` looks up cube `cubeName` in `cat` (case-insensitively). *)
  val findCube : catalog * string -> t option

  (* `executeInCatalog cat mdx` parses `mdx`, resolves `FROM [CubeName]` in `cat`, and executes it. *)
  val executeInCatalog : catalog -> string -> CellSet.t
end
