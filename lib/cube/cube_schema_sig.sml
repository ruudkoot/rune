(* Declarative multidimensional catalog, cube, virtual multi-cube, measure
   group, additive/non-additive/semi-additive measure, snowflake dimension
   usage, perspective, and dialect schema definitions.

   Area: Databases *)
signature CUBE_SCHEMA =
sig
  (* ---- Types & Exceptions ---- *)

  (* Semantic account classification for `AggByAccount` semi-additive financial measures. *)
  datatype account_type =
      AcctAsset        (* Balance sheet asset (`LastNonEmpty` over Time). *)
    | AcctLiability    (* Balance sheet liability (`LastNonEmpty` over Time). *)
    | AcctEquity       (* Balance sheet equity (`LastNonEmpty` over Time). *)
    | AcctIncome       (* P&L revenue (`Sum` over Time). *)
    | AcctExpense      (* P&L expense (`Sum` over Time). *)
    | AcctFlow         (* Generic flow measure (`Sum` over Time). *)
    | AcctBalance      (* Generic point-in-time balance (`LastNonEmpty` over Time). *)
    | AcctStatistical  (* Statistical / headcount measure (`AverageOfChildren` over Time). *)

  (* Aggregation semantics of a base cube measure. *)
  datatype agg_kind =
      AggSum                                (* Additive sum. *)
    | AggCount                              (* Row / non-null count. *)
    | AggMin                                (* Minimum across cells. *)
    | AggMax                                (* Maximum across cells. *)
    | AggDistinctCount                      (* Non-additive exact distinct count. *)
    | AggAvg                                (* Mean (tracked via sum/count pair for exact rollups). *)
    | AggFirstChild                         (* Semi-additive: first child over Time, sum over non-Time. *)
    | AggLastChild                          (* Semi-additive: last child over Time, sum over non-Time. *)
    | AggFirstNonEmpty                      (* Semi-additive: first non-empty leaf over Time, sum over non-Time. *)
    | AggLastNonEmpty                       (* Semi-additive: last non-empty leaf over Time, sum over non-Time. *)
    | AggAvgOfChildren                      (* Semi-additive: average of non-empty children over Time, sum over non-Time. *)
    | AggByAccount of account_type -> agg_kind (* Account-driven semi-additive aggregation (Chart of Accounts). *)

  (* Storage and rollup numeric precision for a base measure. *)
  datatype precision_mode =
      PrecReal                              (* Unboxed `RealVector` IEEE-754 fast-path. *)
    | PrecRational                          (* Exact `Rational.t` arithmetic (zero floating-point drift). *)
    | PrecInt64                             (* Exact 64-bit integer counts/quantities. *)

  (* MDX semantic compatibility dialect. *)
  datatype dialect_mode =
      DialectSsas                           (* SSAS 2005+ / Mondrian 4: auto-exists enabled, `&[key]`, pass-based `SCOPE`/`FREEZE`. *)
    | DialectMondrian3                      (* Mondrian 3 compatibility: Cartesian intra-dimension tuples (no auto-exists). *)

  (* Base measure specification inside a measure group. *)
  type measure_def = {
    name : string,                          (* Measure name (accessed as `[Measures].[name]`). *)
    sourceCol : string,                     (* Fact table column name (empty for row-count measures). *)
    aggKind : agg_kind,                     (* Additive, non-additive, or semi-additive rule. *)
    precision : precision_mode,             (* `PrecReal`, `PrecRational`, or `PrecInt64`. *)
    formatString : string option,           (* Default Excel/SSAS `FORMAT_STRING`. *)
    visible : bool,                         (* Whether shown in `MDSCHEMA_MEASURES` and `[Measures].Members`. *)
    timeDim : string option,                (* Time dimension role name for semi-additive measures. *)
    accountDim : string option,             (* Account dimension name for `AggByAccount`. *)
    nonEmptyBehavior : string list,         (* Base measure names governing fast `NON EMPTY` pruning. *)
    description : string                    (* Documentation string surfaced in XMLA `Discover`. *)
  }

  (* Snowflake join hop connecting an outer dimension table to a parent lookup table. *)
  type snowflake_join = {
    tableName : string,                     (* Joined dimension table name. *)
    leftKey : string,                       (* Foreign key column on the child table. *)
    rightKey : string                       (* Primary key column on `tableName`. *)
  }

  (* Binding of a conformed or role-playing dimension onto one measure group's fact table. *)
  type dim_usage = {
    roleName : string,                      (* Dimension name as visible in this cube (e.g., `"OrderDate"`). *)
    dimName : string,                       (* Conformed dimension definition name (e.g., `"Date"`). *)
    factKeyCol : string,                    (* Foreign key column in the fact table. *)
    dimKeyCol : string,                     (* Primary key column in the dimension table. *)
    snowflake : snowflake_join list,        (* Optional normalized snowflake join chain. *)
    degenerate : bool                       (* `true` when dimension attributes live directly on the fact table. *)
  }

  (* Fact measure group (one per star/snowflake fact table; multi-cubes combine several). *)
  type measure_group = {
    name : string,                          (* Measure group identifier. *)
    factTable : string,                     (* Logical or SQLite fact table name. *)
    dimUsages : dim_usage list,             (* Dimensions linked to this fact table. *)
    measures : measure_def list,            (* Measures sourced from this fact table. *)
    ignoreUnrelatedDims : bool              (* SSAS `IgnoreUnrelatedDimensions` (`true`: repeat total; `false`: `Empty`). *)
  }

  (* Schema-level calculated member definition (parsed into `MdxAst` on cube load). *)
  type calc_member_def = {
    uniqueName : string,                    (* e.g. `"[Measures].[GrossMarginPct]"`. *)
    formulaMdx : string,                    (* MDX expression text. *)
    solveOrder : int,                       (* Evaluation precedence (`0` default). *)
    formatString : string option,           (* Optional `FORMAT_STRING`. *)
    visible : bool                          (* Visibility flag. *)
  }

  (* Schema-level named set definition. *)
  type named_set_def = {
    name : string,                          (* Named set identifier. *)
    formulaMdx : string                     (* MDX set expression text. *)
  }

  (* Named Perspective exposing a focused subset of a cube's schema. *)
  type perspective_def = {
    name : string,                          (* Perspective name. *)
    measures : string list,                 (* Visible base & calculated measure names. *)
    dimensions : string list,               (* Visible dimension role names. *)
    namedSets : string list                 (* Visible named set names. *)
  }

  (* Complete schema of a single cube or virtual multi-cube. *)
  type cube_def = {
    name : string,                          (* Cube name (`FROM [name]`). *)
    description : string,                   (* Cube description. *)
    measureGroups : measure_group list,     (* One (star/snowflake) or multiple (virtual multi-cube) measure groups. *)
    calcMembers : calc_member_def list,     (* Schema-attached calculated members. *)
    namedSets : named_set_def list,         (* Schema-attached named sets. *)
    mdxScript : string option,              (* Optional pass-based `CALCULATE; SCOPE(...); ...` MDX script. *)
    perspectives : perspective_def list,    (* Named perspectives over this cube. *)
    defaultMeasure : string option,         (* Default measure when `[Measures]` is omitted from slicer. *)
    defaultDialect : dialect_mode           (* Default dialect (`DialectSsas` or `DialectMondrian3`). *)
  }

  (* Catalog grouping one or more cubes and shared conformed dimension metadata. *)
  type catalog_def = {
    name : string,                          (* Catalog name (XMLA `Catalog`). *)
    cubes : cube_def list                   (* Cubes defined in this catalog. *)
  }

  (* Raised on invalid cube/catalog schema definitions. *)
  exception SchemaError of string

  (* ---- Ergonomic Builders & Validation ---- *)

  (* `measure {name, sourceCol, aggKind}` constructs a visible `PrecReal` base `measure_def` with sensible defaults. *)
  val measure : {name : string, sourceCol : string, aggKind : agg_kind} -> measure_def

  (* `rationalMeasure {name, sourceCol, aggKind}` constructs an exact `PrecRational` base `measure_def`. *)
  val rationalMeasure : {name : string, sourceCol : string, aggKind : agg_kind} -> measure_def

  (* `withFormat (fmt, m)` attaches `FORMAT_STRING` `fmt` to `m`. *)
  val withFormat : string * measure_def -> measure_def

  (* `withTimeDim (dimRole, m)` binds semi-additive measure `m` to time dimension role `dimRole`. *)
  val withTimeDim : string * measure_def -> measure_def

  (* `dimUsage {roleName, dimName, factKeyCol, dimKeyCol}` constructs a standard star-schema `dim_usage`. *)
  val dimUsage : {roleName : string, dimName : string, factKeyCol : string, dimKeyCol : string} -> dim_usage

  (* `starCube {name, factTable, dims, measures}` constructs a single-measure-group star-schema `cube_def`. *)
  val starCube : {name : string, factTable : string, dims : dim_usage list, measures : measure_def list} -> cube_def

  (* `virtualCube {name, measureGroups, calcMembers, namedSets}` constructs a multi-cube schema over conformed dimensions. *)
  val virtualCube : {
    name : string,
    measureGroups : measure_group list,
    calcMembers : calc_member_def list,
    namedSets : named_set_def list
  } -> cube_def

  (* `validate cube` returns a list of schema diagnostics (empty list means valid). *)
  val validate : cube_def -> string list

  (* `validateOrRaise cube` raises `SchemaError` if `validate cube` is non-empty. *)
  val validateOrRaise : cube_def -> unit

  (* `allMeasures cube` lists every base `measure_def` across all measure groups of `cube`. *)
  val allMeasures : cube_def -> measure_def list

  (* `allDimRoles cube` returns the deduplicated list of dimension role names across all measure groups of `cube`. *)
  val allDimRoles : cube_def -> string list

  (* `isAdditive k` is `true` for `AggSum`, `AggCount`, `AggMin`, and `AggMax`. *)
  val isAdditive : agg_kind -> bool

  (* `isSemiAdditive k` is `true` for `AggFirstChild`, `AggLastChild`, `AggFirstNonEmpty`, `AggLastNonEmpty`, `AggAvgOfChildren`, and `AggByAccount`. *)
  val isSemiAdditive : agg_kind -> bool
end
