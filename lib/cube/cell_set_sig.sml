(* Multi-axis N-dimensional OLAP query result tensor (`CellSet.t`), execution
   telemetry (`exec_stats`), and zero-glue export bridges to `Rel.t` and
   `Json.value`.

   Area: Databases *)
signature CELL_SET =
sig
  (* ---- Types ---- *)

  (* Single position (member tuple) along one query axis. *)
  type axis_pos = {
    ordinal : int,                         (* 0-based position index along this axis. *)
    members : CubeDim.member_info list     (* One member per hierarchy projected onto this axis. *)
  }

  (* Evaluated query axis (`COLUMNS`, `ROWS`, `PAGES`, ..., `AXIS(n)`). *)
  type axis = {
    axisId : MdxAst.axis_id,               (* Axis identity. *)
    hierarchies : string list,             (* Qualified `[Dim].[Hier]` names on this axis. *)
    positions : axis_pos vector            (* Ordered tuple positions on this axis. *)
  }

  (* Evaluated cell value together with coordinate metadata and formatting. *)
  type cell = {
    ordinal : int,                         (* Linear cell ordinal (`axis0 + len0 * (axis1 + ...)`). *)
    coords : int list,                     (* Coordinate index on each axis `[i0, i1, ...]`. *)
    value : CubeVal.cell_val,              (* Exact or floating-point value, `Empty`, or `VError`. *)
    formatted : string,                    (* String produced by `FORMAT_STRING` or default formatting. *)
    formatString : string option,          (* Active `FORMAT_STRING`, if any. *)
    solveOrder : int                       (* Winning `SOLVE_ORDER` pass that produced this cell. *)
  }

  (* Execution telemetry recorded when evaluating a `CellSet`. *)
  type exec_stats = {
    molapHits : int,                       (* Subcube batches served from materialized MOLAP/HOLAP cuboids. *)
    rolapRelBatches : int,                 (* Subcube batches evaluated by in-memory `lib/relation`. *)
    rolapSqliteBatches : int,              (* Subcube batches pushed down to `RelSqlite`. *)
    sqliteRowsFetched : int,               (* Total rows pulled across `RelSqlite` cursors. *)
    calcPasses : int,                      (* Number of `SCOPE` / `SOLVE_ORDER` / `CELL CALCULATION` passes run. *)
    cellsEvaluated : int,                  (* Total cells evaluated in the result tensor. *)
    cellsNonEmpty : int,                   (* Non-empty cells in the result tensor. *)
    pushedSqls : string list               (* Generated SQL statements from `RelSqlite` pushdown, if any. *)
  }

  (* Immutable multi-axis OLAP query result tensor. *)
  type t

  (* Raised on out-of-range axis or cell coordinate lookups. *)
  exception CellBounds of string

  (* ---- Construction & Accessors ---- *)

  (* `make spec` constructs an immutable `CellSet.t` from evaluated axes, slicer, cells, and stats. *)
  val make : {
    cubeName : string,
    slicer : CubeDim.member_info list,
    axes : axis vector,
    cells : cell vector,
    stats : exec_stats
  } -> t

  (* `cubeName cs` returns the queried cube name. *)
  val cubeName : t -> string

  (* `slicer cs` returns the effective slicer member tuple. *)
  val slicer : t -> CubeDim.member_info list

  (* `axisCount cs` returns the number of axes in `cs`. *)
  val axisCount : t -> int

  (* `axes cs` returns all evaluated axes in ordinal order. *)
  val axes : t -> axis vector

  (* `axisAt (cs, i)` returns axis `i`.

     Raises: `CellBounds` if `i` is out of bounds. *)
  val axisAt : t * int -> axis

  (* `cellCount cs` returns the total number of cells in `cs`. *)
  val cellCount : t -> int

  (* `nonEmptyCount cs` returns the number of non-empty cells in `cs`. *)
  val nonEmptyCount : t -> int

  (* `cellAt (cs, coords)` returns the cell at multi-axis indices `coords`.

     Raises: `CellBounds` if `coords` has wrong arity or out-of-range indices. *)
  val cellAt : t * int list -> cell

  (* `cellByOrdinal (cs, ord)` returns the cell at linear ordinal `ord`.

     Raises: `CellBounds` if `ord` is out of range. *)
  val cellByOrdinal : t * int -> cell

  (* `valueAt (cs, coords)` returns `#value (cellAt (cs, coords))`. *)
  val valueAt : t * int list -> CubeVal.cell_val

  (* `stats cs` returns execution telemetry `exec_stats` for `cs`. *)
  val stats : t -> exec_stats

  (* ---- Ecosystem Export Bridges ---- *)

  (* `toRel cs` flattens multi-axis `cs` into a columnar `Rel.t` (one column per axis hierarchy + `value` / `formatted`) for piping into `lib/relation`, `lib/csv`, or `lib/plot`. *)
  val toRel : t -> Rel.t

  (* `toJson cs` encodes `cs` as a structured `Json.value` object (`axes`, `slicer`, `cells`, `stats`). *)
  val toJson : t -> Json.value
end
