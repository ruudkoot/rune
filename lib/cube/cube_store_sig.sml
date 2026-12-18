(* Unified MOLAP/HOLAP surrogate-encoded cuboid storage (dense `RealVector` /
   `Rational.t` tiles and compressed sparse CSR blocks), Harinarayan-Rajaraman-
   Ullman (1996) greedy cuboid lattice advisor, bidirectional `RelPlan.backend_source`
   cuboid export, and O(|delta|) `RelIvm` incremental refresh.

   Area: Databases *)
signature CUBE_STORE =
sig
  (* ---- Types & Exceptions ---- *)

  (* Cube query execution and storage routing mode. *)
  datatype storage_mode =
      ModeRolap     (* Always compile subcube batches directly to `Rel` / `RelSqlite` without cuboid lookup. *)
    | ModeMolap     (* Serve queries from materialized surrogate-encoded MOLAP cuboids (materializing base cuboid on build). *)
    | ModeHolap     (* Route queries to cheapest covering materialized cuboid and fall back to ROLAP / `RelSqlite` when uncovered. *)

  (* Physical storage layout selected automatically per cuboid based on fill density. *)
  datatype cuboid_layout =
      DenseTile     (* Flat dense unboxed `RealVector` (or `Rational.t vector`) tile indexed by dense stride. *)
    | SparseCsr     (* Compressed sparse surrogate-tuple CSR/hash block for high-cardinality sparse cuboids. *)

  (* Canonical identifier of one aggregation cuboid in the multidimensional product lattice: sorted `(dimRoleName, levelDepth)` pairs (`[]` is the apex `[All]` cuboid). *)
  type cuboid_id = (string * int) list

  (* Runtime statistics for a single materialized cuboid. *)
  type cuboid_stats = {
    id : cuboid_id,          (* Lattice coordinate of this cuboid. *)
    measureGroup : string,   (* Owning measure group name. *)
    rowCount : int,          (* Number of stored non-empty cells / entries. *)
    memoryBytes : int,       (* Estimated resident heap bytes. *)
    layout : cuboid_layout,  (* `DenseTile` or `SparseCsr`. *)
    hits : int,              (* Number of subcube queries routed to this cuboid. *)
    refreshes : int          (* Number of incremental `RelIvm` delta refreshes applied. *)
  }

  (* Output of the Harinarayan-Rajaraman-Ullman (1996) greedy cuboid lattice advisor. *)
  type hru_plan = {
    selected : cuboid_id list, (* Ordered list of recommended cuboids selected under budget. *)
    estimatedBytes : int,      (* Total estimated memory footprint of `selected`. *)
    estimatedSpeedup : real,   (* Estimated workload scan-cost reduction factor (`>= 1.0`). *)
    latticeNodes : int         (* Total candidate nodes evaluated in the dimension-level lattice. *)
  }

  (* Single materialized MOLAP/HOLAP cuboid. *)
  type cuboid

  (* Immutable collection of materialized cuboids for a cube, with budget enforcement. *)
  type store

  (* Raised on cuboid memory-budget exceedance or schema/coordinate mismatch. *)
  exception StoreError of string

  (* ---- Store Lifecycle & HRU Greedy Lattice Advisor ---- *)

  (* `empty budgetBytes` creates an empty cuboid store bounded by `budgetBytes`. *)
  val empty : int -> store

  (* `budgetBytes st` returns the maximum resident byte budget configured on `st`. *)
  val budgetBytes : store -> int

  (* `totalBytes st` returns the sum of estimated resident bytes across all materialized cuboids in `st`. *)
  val totalBytes : store -> int

  (* `cuboidCount st` returns the number of materialized cuboids in `st`. *)
  val cuboidCount : store -> int

  (* `listStats st` returns `cuboid_stats` for every materialized cuboid in `st`. *)
  val listStats : store -> cuboid_stats list

  (* `adviseHru spec` runs Harinarayan-Rajaraman-Ullman greedy benefit-per-byte selection over the dimension-level lattice under `budgetBytes` and `maxCuboids`. *)
  val adviseHru : {
    dims : (string * int list) list,     (* `(dimRoleName, levelCardinalitiesTopDown)` per dimension. *)
    baseFactRows : int,                  (* Cardinality of the base fact table. *)
    bytesPerCell : int,                  (* Estimated bytes per stored cuboid cell. *)
    budgetBytes : int,                   (* Strict memory cap for selected cuboids. *)
    maxCuboids : int,                    (* Maximum number of cuboids to select. *)
    workload : cuboid_id list option     (* Optional weighted query workload; `NONE` weights all lattice nodes uniformly. *)
  } -> hru_plan

  (* `covers (cuboidId, requestedId)` is `true` iff `cuboidId` is at least as fine-grained as `requestedId` on every dimension and can roll up to answer `requestedId`. *)
  val covers : cuboid_id * cuboid_id -> bool

  (* `findBestCovering (st, mgName, requestedId)` finds the smallest materialized cuboid in `st` covering `(mgName, requestedId)`. *)
  val findBestCovering : store * string * cuboid_id -> cuboid option

  (* `findExact (st, mgName, id)` looks up the exact cuboid `(mgName, id)` in `st`. *)
  val findExact : store * string * cuboid_id -> cuboid option

  (* `materializeCuboid spec st` builds and inserts cuboid `id` from fact/joined `Rel.t` `source`, automatically choosing `DenseTile` vs. `SparseCsr` and enforcing `budgetBytes`.

     Raises: `StoreError` if adding the cuboid would exceed `budgetBytes`. *)
  val materializeCuboid : {
    measureGroup : string,
    id : cuboid_id,
    dimKeyCols : (string * int RelCol.col) list,
    measures : CubeSchema.measure_def list,
    source : Rel.t,
    denseThreshold : real
  } -> store -> store

  (* `dropCuboid (mgName, id) st` removes cuboid `(mgName, id)` from `st`. *)
  val dropCuboid : string * cuboid_id -> store -> store

  (* ---- Probing, `RelIvm` Incremental Refresh & `RelPlan.backend_source` Bridge ---- *)

  (* `probe (c, coords, measureName)` looks up the cell at surrogate `coords` for `measureName` in cuboid `c`. *)
  val probe : cuboid * int list * string -> CubeVal.cell_val

  (* `rollupFrom (c, targetCoords, measureName)` aggregates matching entries of covering cuboid `c` into `targetCoords`. *)
  val rollupFrom : cuboid * (int * int list) list * string -> CubeVal.cell_val

  (* `applyDelta spec st` updates additive cuboids of a measure group with signed fact deltas in O(|delta|) via `RelIvm`. *)
  val applyDelta : {
    measureGroup : string,
    dimKeyCols : (string * int RelCol.col) list,
    measures : CubeSchema.measure_def list,
    insertions : Rel.t,
    deletions : Rel.t
  } -> store -> store

  (* `toBackendSource (c, dimCols, measureCols)` exports cuboid `c` as a pushdown `RelPlan.backend_source` for `Rel.fromBackend`. *)
  val toBackendSource : cuboid * (string * RelCol.any_col) list * (string * RelCol.any_col) list -> RelPlan.backend_source

  (* `cuboidIdToString id` formats `id` canonically for `explain` plans and stats. *)
  val cuboidIdToString : cuboid_id -> string
end
