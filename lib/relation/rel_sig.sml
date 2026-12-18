(* Two-tier pure-SML '97 relational algebra and columnar DataFrame engine
   (`Rel.t` unordered sets with Darwen FDs + `Rel.ordered` explicit sequence
   tier), relational-OLAP operators (`groupingSets`, `rollup`, `cube`, typed
   `pivot`), zero-box scalar lookups, single-pass windowing, and unboxed
   `asofJoin`.

   Area: Databases *)
signature REL =
sig
  (* ---- Types & Exceptions ---- *)

  (* Tier-1 unordered set-valued relation backed by lazy `RelPlan.plan` or unboxed columnar storage with Darwen FDs and memoized indexes. *)
  type t

  (* Tier-2 explicitly ordered relation produced by `orderBy`, `window`, or `asofJoin`. *)
  type ordered

  (* Zero-copy lightweight row handle into a materialized relation for zero-box `lookupRow` / `rangeRows` probes. *)
  type row

  (* Typed aggregation choice for `pivot`. *)
  datatype pivot_agg =
      PivotSum     (* Sum numeric values per `(index, pivotCol)` bucket. *)
    | PivotMean    (* Arithmetic mean per bucket. *)
    | PivotCount   (* Row count per bucket. *)
    | PivotMin     (* Minimum value per bucket. *)
    | PivotMax     (* Maximum value per bucket. *)
    | PivotFirst   (* First non-null value per bucket. *)
    | PivotLast    (* Last non-null value per bucket. *)

  (* Summary statistics row produced by `describe`. *)
  type describe_row = {
    col : string,          (* Column name. *)
    count : int,           (* Non-null row count. *)
    nullCount : int,       (* Missing row count. *)
    mean : real option,    (* Sample mean (numeric columns only). *)
    std : real option,     (* Sample standard deviation (numeric columns only). *)
    minStr : string option, (* Formatted minimum value. *)
    maxStr : string option  (* Formatted maximum value. *)
  }

  (* Raised when referencing a column name absent from the relation's schema. *)
  exception ColumnNotFound of string

  (* Raised when column vectors have mismatched row counts during construction. *)
  exception LengthMismatch of string

  (* Raised when inserting or unioning conflicting payloads under an identical candidate key. *)
  exception KeyConflict of string

  (* Raised when inserting or probing a `NaN` key while `rejectNaN = true`. *)
  exception NaNKey of string

  (* Raised on duplicate `extend` columns, overlapping `product` schemas, key-dropping `project`, or invalid schemas. *)
  exception SchemaError of string

  (* Raised on runtime execution or DoS-budget violations. *)
  exception ExecError of string

  (* ---- Construction & Materialization ---- *)

  (* `empty cols` builds an empty relation with schema `cols`. *)
  val empty : RelCol.any_col list -> t

  (* `emptyFromSpec {cols, keyCols, fds, rejectNaN}` builds an empty relation with explicit candidate keys, FDs, and NaN policy. *)
  val emptyFromSpec : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
                       fds : FdSet.t, rejectNaN : bool} -> t

  (* `fromColumns cols` builds a relation from equal-length column vectors `cols`.

     Raises: `LengthMismatch` if column lengths differ; `SchemaError` on duplicate column names. *)
  val fromColumns : RelCol.col_data list -> t

  (* `fromColumnsWithKey keys cols` builds a relation declaring `keys` as a candidate key and enforcing key uniqueness.

     Raises: `KeyConflict`, `NaNKey`, `LengthMismatch`, or `SchemaError`. *)
  val fromColumnsWithKey : RelCol.any_col list -> RelCol.col_data list -> t

  (* `fromColumnsRaw {columns, fds, rejectNaN}` constructs a relation with explicit `FdSet` metadata and NaN policy. *)
  val fromColumnsRaw : {columns : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool} -> t

  (* `fromBackend src` creates a lazy database- or storage-backed relation over pluggable `RelPlan.backend_source` `src`. *)
  val fromBackend : RelPlan.backend_source -> t

  (* `materialize r` forces any lazy plan in `r` into materialized columnar storage. *)
  val materialize : t -> t

  (* `materializeWith cfg r` optimizes and executes `r` under explicit optimizer config `cfg`. *)
  val materializeWith : RelPlan.opt_config -> t -> t

  (* ---- Inspection, Row Access & Plan Diagnostics ---- *)

  (* `nrows r` returns the row count of `r`. *)
  val nrows : t -> int

  (* `ncols r` returns the column count of `r`. *)
  val ncols : t -> int

  (* `isEmpty r` is `true` iff `nrows r = 0`. *)
  val isEmpty : t -> bool

  (* `schema r` returns `(columnName, colKind)` pairs in column order. *)
  val schema : t -> (string * RelCol.col_kind) list

  (* `colNames r` returns column names in schema order. *)
  val colNames : t -> string list

  (* `hasCol (r, name)` is `true` iff `name` is in `r`'s schema. *)
  val hasCol : t * string -> bool

  (* `colKind (r, name)` returns the `RelCol.col_kind` of `name` in `r`. *)
  val colKind : t * string -> RelCol.col_kind

  (* `colData (r, name)` returns the materialized `RelCol.col_data` for `name`. *)
  val colData : t * string -> RelCol.col_data

  (* `columns r` returns all materialized column vectors of `r`. *)
  val columns : t -> RelCol.col_data list

  (* `getCol c r` extracts non-null column `c` as an `'a vector`. *)
  val getCol : 'a RelCol.col -> t -> 'a vector

  (* `getColOpt c r` extracts nullable column `c` as an `'a option vector`. *)
  val getColOpt : 'a RelCol.col -> t -> 'a option vector

  (* `rowAt (r, i)` returns a zero-copy `row` handle for row `i` of `r`. *)
  val rowAt : t * int -> row

  (* `rowGet c r` extracts non-null column `c` from zero-copy `row` handle `r`. *)
  val rowGet : 'a RelCol.col -> row -> 'a

  (* `rowGetOpt c r` extracts nullable column `c` from zero-copy `row` handle `r`. *)
  val rowGetOpt : 'a RelCol.col -> row -> 'a option

  (* `limit n r` returns at most `n` rows of `r` (pushable to external backends). *)
  val limit : int -> t -> t

  (* `planOf r` returns the unoptimized logical plan of `r`. *)
  val planOf : t -> RelPlan.plan

  (* `optimizePlan r` returns the optimized physical plan of `r`. *)
  val optimizePlan : t -> RelPlan.plan

  (* `explain r` renders the optimized physical plan of `r` as text. *)
  val explain : t -> string

  (* `lastTelemetry r` returns backend execution telemetry from the last materialization of `r`. *)
  val lastTelemetry : t -> RelPlan.exec_telemetry

  (* ---- Functional Dependencies, Candidate Keys & Normalization ---- *)

  (* `fds r` returns the Darwen-propagated `FdSet.t` of `r`. *)
  val fds : t -> FdSet.t

  (* `keyCols r` returns synthesized minimal candidate keys of `r`. *)
  val keyCols : t -> string list list

  (* `addKey ks r` verifies uniqueness of `ks` and adds `ks -> *` to `r`'s FDs. *)
  val addKey : RelCol.any_col list -> t -> t

  (* `withFds f r` verifies `f` holds on `r` and attaches `f`. *)
  val withFds : FdSet.t -> t -> t

  (* `isSuperkey ks r` is `true` iff `ks` is a superkey under `fds r`. *)
  val isSuperkey : RelCol.any_col list -> t -> bool

  (* `bcnfNormalize r` decomposes `r` into lossless BCNF projections guided by `fds r`. *)
  val bcnfNormalize : t -> t list

  (* `rejectNaN r` reports whether `r` rejects `NaN` in key columns. *)
  val rejectNaN : t -> bool

  (* `withRejectNaN flag r` toggles strict `NaN` key rejection on `r`. *)
  val withRejectNaN : bool -> t -> t

  (* ---- Tier-1 Unordered Relational Algebra (0 Silent Safety Gaps) ---- *)

  (* `select pred r` filters rows of `r` satisfying `pred` and strengthens `fds` via Darwen hints. *)
  val select : bool RelExpr.t -> t -> t

  (* `filter pred r` is an alias for `select pred r`. *)
  val filter : bool RelExpr.t -> t -> t

  (* `project cols r` projects `r` onto `cols`, propagating `FdSet`.

     Raises: `ColumnNotFound` if a column is absent; `SchemaError` if `r` carried declared candidate keys/FDs and `cols` drops all candidate keys without an implied surviving key (use `projectDroppingKeys` for intentional lossy projections). *)
  val project : RelCol.any_col list -> t -> t

  (* `projectDroppingKeys cols r` projects `r` onto `cols` and deduplicates rows, explicitly permitting loss of declared candidate keys. *)
  val projectDroppingKeys : RelCol.any_col list -> t -> t

  (* `projectNames names r` projects `r` by column name list (enforcing key preservation like `project`). *)
  val projectNames : string list -> t -> t

  (* `dropCols names r` removes columns `names` from `r` (enforcing key preservation). *)
  val dropCols : string list -> t -> t

  (* `renameCols mapping r` bijectively renames columns according to `(oldName, newName)` pairs. *)
  val renameCols : (string * string) list -> t -> t

  (* `extend (c, e) r` appends a new derived column `c = e` to `r` and extends `fds`.

     Raises: `SchemaError` if a column named `RelCol.name c` already exists in `r` (use `withCol` to overwrite). *)
  val extend : 'a RelCol.col * 'a RelExpr.t -> t -> t

  (* `withCol (c, e) r` adds or replaces column `c = e` in `r`. *)
  val withCol : 'a RelCol.col * 'a RelExpr.t -> t -> t

  (* `withCols items r` adds or replaces multiple derived columns in one fused pass. *)
  val withCols : RelPlan.proj_item list -> t -> t

  (* `equijoin keys (l, r)` performs an inner equijoin on shared `keys` (unboxed fast paths; auto-dispatches cyclic chains to WCOJ). *)
  val equijoin : RelCol.any_col list -> t * t -> t

  (* `equijoinOn pairs (l, r)` performs an inner equijoin matching `(leftCol, rightCol)` pairs. *)
  val equijoinOn : (string * string) list -> t * t -> t

  (* `naturalJoin (l, r)` joins `l` and `r` on all identically named columns. *)
  val naturalJoin : t * t -> t

  (* `thetaJoin pred (l, r)` joins `l` and `r` on an arbitrary join predicate `pred`. *)
  val thetaJoin : bool RelExpr.t -> t * t -> t

  (* `leftJoin keys (l, r)` performs a left outer equijoin on `keys`. *)
  val leftJoin : RelCol.any_col list -> t * t -> t

  (* `rightJoin keys (l, r)` performs a right outer equijoin on `keys`. *)
  val rightJoin : RelCol.any_col list -> t * t -> t

  (* `fullJoin keys (l, r)` performs a full outer equijoin on `keys`. *)
  val fullJoin : RelCol.any_col list -> t * t -> t

  (* `semijoin keys (l, r)` returns rows of `l` matching at least one row of `r` on `keys`. *)
  val semijoin : RelCol.any_col list -> t * t -> t

  (* `antijoin keys (l, r)` returns rows of `l` matching no row of `r` on `keys`. *)
  val antijoin : RelCol.any_col list -> t * t -> t

  (* `product (l, r)` computes the Cartesian product of `l` and `r`.

     Raises: `SchemaError` if `l` and `r` share any column name (use `crossJoinWithSuffix` for automatic suffixing). *)
  val product : t * t -> t

  (* `crossJoinWithSuffix {leftSuffix, rightSuffix} (l, r)` computes the Cartesian product, disambiguating colliding column names with `leftSuffix` and `rightSuffix`. *)
  val crossJoinWithSuffix : {leftSuffix : string, rightSuffix : string} -> t * t -> t

  (* `divide (r, s)` computes exact relational division `r / s` (tuples in `cols(r) \ cols(s)` paired with every tuple of `s`). *)
  val divide : t * t -> t

  (* `union (l, r)` computes deduplicated set union of schema-compatible relations `l` and `r`. *)
  val union : t * t -> t

  (* `unionAll (l, r)` concatenates rows of `l` and `r` without deduplication. *)
  val unionAll : t * t -> t

  (* `intersect (l, r)` computes set intersection of `l` and `r`. *)
  val intersect : t * t -> t

  (* `difference (l, r)` computes set difference `l \ r`. *)
  val difference : t * t -> t

  (* `distinct r` removes duplicate rows from `r`. *)
  val distinct : t -> t

  (* `distinctOn cols r` keeps one representative row per unique combination of `cols`. *)
  val distinctOn : RelCol.any_col list -> t -> t

  (* ---- Grouping & Relational-OLAP Substrate (`GROUPING SETS`, `ROLLUP`, `CUBE`) ---- *)

  (* `groupBy keys aggs r` groups `r` by `keys` and computes `aggs` (propagating `keys -> aggs`). *)
  val groupBy : RelCol.any_col list -> RelExpr.agg list -> t -> t

  (* `aggAll aggs r` aggregates all rows of `r` into a single summary row. *)
  val aggAll : RelExpr.agg list -> t -> t

  (* `groupingSets sets aggs r` computes SQL `GROUPING SETS` over `sets` with Agarwal lattice-rollup scan sharing and `RelExpr.Agg.grouping` bitmasks. *)
  val groupingSets : RelCol.any_col list list -> RelExpr.agg list -> t -> t

  (* `rollup cols aggs r` computes hierarchical subtotals `(c1..ck), (c1..c{k-1}), ..., ()` (ROLAP hierarchy rollup substrate for `lib/cube`). *)
  val rollup : RelCol.any_col list -> RelExpr.agg list -> t -> t

  (* `cube cols aggs r` computes all `2^|cols|` multidimensional aggregate cuboids in one bottom-up lattice pass (bounded by `maxCubeDims = 12`). *)
  val cube : RelCol.any_col list -> RelExpr.agg list -> t -> t

  (* ---- Zero-Box Scalar Lookups & Adaptive Memoized Indexes ---- *)

  (* `lookup (c, v) r` returns the sub-relation of rows where `c = v` using a lazy memoized hash index. *)
  val lookup : 'k RelCol.col * 'k -> t -> t

  (* `lookupRow (c, v) r` returns `SOME row` for the first match without allocating an intermediate 1-row relation. *)
  val lookupRow : 'k RelCol.col * 'k -> t -> row option

  (* `lookupRows (c, v) r` returns all matching zero-copy `row` handles without materializing a sliced relation. *)
  val lookupRows : 'k RelCol.col * 'k -> t -> row list

  (* `lookupInt (c, k) r` is the unboxed zero-allocation fast path for `int` key probes (`B3`). *)
  val lookupInt : int RelCol.col * int -> t -> row list

  (* `lookupReal (c, k) r` is the unboxed fast path for `real` key probes under `OrdHash.realTotal`. *)
  val lookupReal : real RelCol.col * real -> t -> row list

  (* `lookupString (c, k) r` is the zero-box fast path for `string` key probes. *)
  val lookupString : string RelCol.col * string -> t -> row list

  (* `lookupDate (c, k) r` is the unboxed Rata Die fast path for `CivilDate.t` key probes. *)
  val lookupDate : CivilDate.t RelCol.col * CivilDate.t -> t -> row list

  (* `rangeLookup (c, lo, hi, bounds) r` returns the sub-relation with `c` in `[lo, hi]` using a lazy memoized ordered index. *)
  val rangeLookup : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> t

  (* `rangeRows (c, lo, hi, bounds) r` returns matching zero-copy `row` handles in sorted key order without slicing intermediate frames (`B4`). *)
  val rangeRows : 'k RelCol.col * 'k option * 'k option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list

  (* `rangeInt (c, lo, hi, bounds) r` is the unboxed binary-search fast path for `int` range queries (`B4`). *)
  val rangeInt : int RelCol.col * int option * int option * {inclusiveLo : bool, inclusiveHi : bool} -> t -> row list

  (* `buildHashIndex cols r` eagerly populates the memoized hash index on `cols`. *)
  val buildHashIndex : RelCol.any_col list -> t -> t

  (* `buildOrderedIndex c r` eagerly populates the memoized sorted/ordered index on `c`. *)
  val buildOrderedIndex : 'k RelCol.col -> t -> t

  (* `hasHashIndex (r, colNames)` reports whether a hash index on `colNames` is currently cached on `r`. *)
  val hasHashIndex : t * string list -> bool

  (* `hasOrderedIndex (r, colName)` reports whether an ordered index on `colName` is currently cached on `r`. *)
  val hasOrderedIndex : t * string -> bool

  (* ---- Tier-2 Ordered Relation, Fused Single-Pass Windowing & Unboxed `asofJoin` ---- *)

  (* `orderBy specs r` sorts `r` deterministically into an explicit Tier-2 `ordered` sequence. *)
  val orderBy : RelExpr.sort_spec list -> t -> ordered

  (* `toRel ord` forgets row order and converts `ord` back to a Tier-1 unordered relation. *)
  val toRel : ordered -> t

  (* `orderedNrows ord` returns the row count of `ord`. *)
  val orderedNrows : ordered -> int

  (* `orderedNcols ord` returns the column count of `ord`. *)
  val orderedNcols : ordered -> int

  (* `orderedColNames ord` returns column names of `ord`. *)
  val orderedColNames : ordered -> string list

  (* `orderedGetCol c ord` extracts non-null column `c` from `ord` in sequence order. *)
  val orderedGetCol : 'a RelCol.col -> ordered -> 'a vector

  (* `orderedGetColOpt c ord` extracts nullable column `c` from `ord` in sequence order. *)
  val orderedGetColOpt : 'a RelCol.col -> ordered -> 'a option vector

  (* `orderedHead n ord` returns the first `n` rows of `ord`. *)
  val orderedHead : int -> ordered -> ordered

  (* `orderedTail n ord` returns the last `n` rows of `ord`. *)
  val orderedTail : int -> ordered -> ordered

  (* `orderedSlice (start, len) ord` returns rows `[start .. start + len - 1]` of `ord`. *)
  val orderedSlice : int * int -> ordered -> ordered

  (* `window partBy orderSpecs specs r` evaluates all window specifications `specs` in a single fused pass per partition. *)
  val window : RelCol.any_col list -> RelExpr.sort_spec list -> RelExpr.win_spec list -> t -> ordered

  (* `windowOrdered partBy specs ord` evaluates `specs` over an already-ordered sequence `ord`. *)
  val windowOrdered : RelCol.any_col list -> RelExpr.win_spec list -> ordered -> ordered

  (* `asofJoin {by, on, direction} (leftOrd, rightOrd)` aligns each left row to the matching right key via unboxed binary search (`B9`). *)
  val asofJoin : {by : RelCol.any_col list, on : 'k RelCol.col,
                  direction : 'k RelExpr.asof_dir} -> ordered * ordered -> ordered

  (* ---- DataFrame Wrangling ---- *)

  (* `fillMissing (c, v) r` replaces missing cells in column `c` with constant `v`. *)
  val fillMissing : 'a RelCol.col * 'a -> t -> t

  (* `dropMissing r` removes every row containing any missing cell. *)
  val dropMissing : t -> t

  (* `dropMissingIn cols r` removes rows with any missing cell in `cols`. *)
  val dropMissingIn : RelCol.any_col list -> t -> t

  (* `pivot {index, columns, values, agg} r` reshapes long data into wide runtime-named columns using typed `pivot_agg`. *)
  val pivot : {index : RelCol.any_col list, columns : RelCol.any_col,
               values : RelCol.any_col, agg : pivot_agg} -> t -> t

  (* `melt {idVars, valueVars, varName, valName} r` unpivots wide columns `valueVars` into long `(varName, valName)` rows. *)
  val melt : {idVars : RelCol.any_col list, valueVars : RelCol.any_col list,
              varName : string, valName : string} -> t -> t

  (* `explode (listCol, outCol) r` unnests each non-empty list element of `listCol` into a row in `outCol`. *)
  val explode : 'a list RelCol.col * 'a RelCol.col -> t -> t

  (* `explodeOuter (listCol, outCol) r` unnests `listCol`, preserving empty/null lists as a single null row. *)
  val explodeOuter : 'a list RelCol.col * 'a RelCol.col -> t -> t

  (* `describe r` computes summary statistics for every column of `r`. *)
  val describe : t -> describe_row list

  (* `sample {n, seed} r` draws a deterministic seeded random sample of up to `n` rows via `lib/random`. *)
  val sample : {n : int, seed : int} -> t -> t

  (* `concat rs` vertically stacks schema-compatible relations `rs`. *)
  val concat : t list -> t

  (* `hstack rs` horizontally concatenates equal-length relations `rs` with disjoint column names. *)
  val hstack : t list -> t

  (* `pipe (x, f)` applies `f x` for left-to-right data pipelines. *)
  val pipe : 'a * ('a -> 'b) -> 'b
end
