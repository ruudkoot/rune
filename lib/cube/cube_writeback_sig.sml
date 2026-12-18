(* Immutable persistent what-if scenario overlays and SSAS/XMLA `UPDATE CUBE`
   splashing/allocation engine supporting all four allocation modes plus custom
   weight expressions, exact `Rational.t` sum conservation, scenario
   fork/diff/merge/rollback, and commit back to `Rel.t` or `Sqlite.db`.

   Area: Databases *)
signature CUBE_WRITEBACK =
sig
  (* ---- Types & Exceptions ---- *)

  (* Leaf coordinate key identifying a single base-grain cube cell: `(measureName, [(dimRole, leafMemberId), ...])`. *)
  type leaf_coord = string * (string * CubeDim.member_id) list

  (* Immutable persistent what-if scenario holding signed delta overlays over a base cube. *)
  type scenario

  (* Diagnostic summary of one writeback/splashing allocation step. *)
  type alloc_result = {
    scenario : scenario,              (* Updated immutable scenario (parent scenario remains unchanged for instant rollback). *)
    leavesUpdated : int,              (* Number of leaf cells modified. *)
    targetDelta : CubeVal.cell_val,   (* Requested aggregate delta at the target cell. *)
    allocatedSum : CubeVal.cell_val   (* Exact sum of deltas applied across all updated leaves (equals `targetDelta` under exact `Rational.t`). *)
  }

  (* Raised on allocation violations (zero total weight, exceeded `maxWritebackLeaves`, non-writable measure, or security denial). *)
  exception WritebackError of string

  (* ---- Scenario Lifecycle ---- *)

  (* `empty name` creates an empty named scenario with zero deltas. *)
  val empty : string -> scenario

  (* `name sc` returns the scenario name. *)
  val name : scenario -> string

  (* `fork (newName, sc)` creates an O(1) persistent branch of scenario `sc` named `newName`. *)
  val fork : string * scenario -> scenario

  (* `deltaCount sc` returns the number of non-zero leaf deltas stored in `sc`. *)
  val deltaCount : scenario -> int

  (* `lookupDelta (sc, coord)` returns the signed delta stored at leaf `coord` (or `CubeVal.Empty` if untouched). *)
  val lookupDelta : scenario * leaf_coord -> CubeVal.cell_val

  (* `allDeltas sc` lists all non-zero `(leaf_coord, delta)` entries in deterministic order. *)
  val allDeltas : scenario -> (leaf_coord * CubeVal.cell_val) list

  (* ---- Allocation & Scenario Operations ---- *)

  (* `allocate spec sc` applies a single `UPDATE CUBE`-style allocation over `leaves` (`(leaf_coord, baseValue, weightOpt)`), respecting `allocMode`, `precision`, and `maxLeaves`.

     Raises: `WritebackError` if `leaves` is empty, exceeds `maxLeaves`, or has zero total weight under weighted allocation. *)
  val allocate : {
    allocMode : MdxAst.alloc_mode,
    precision : CubeSchema.precision_mode,
    currentTotal : CubeVal.cell_val,
    targetValue : CubeVal.cell_val,
    leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
    maxLeaves : int
  } -> scenario -> alloc_result

  (* `merge {name, base, overlay}` combines two scenarios by summing leaf deltas (`overlay` applied atop `base`). *)
  val merge : {name : string, base : scenario, overlay : scenario} -> scenario

  (* `diff (scA, scB)` computes a columnar `Rel.t` showing every leaf coordinate whose delta differs between `scA` and `scB`. *)
  val diff : scenario * scenario -> Rel.t

  (* `toRel sc` materializes all non-zero deltas of `sc` as an audit `Rel.t`. *)
  val toRel : scenario -> Rel.t

  (* `commitToSqlite {db, tableName, scenario}` writes all scenario delta rows into SQLite writeback table `tableName`. *)
  val commitToSqlite : {db : Sqlite.db, tableName : string, scenario : scenario} -> unit
end
