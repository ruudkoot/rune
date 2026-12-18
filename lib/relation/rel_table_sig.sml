(* Static row-schema parameter for `RelTableFn`, providing compile-time
   row-type safety backed by `Rel.t`'s columnar execution engine.

   Area: Databases *)
signature REL_SCHEMA =
sig
  (* Static SML record or ADT row type. *)
  type row

  (* Primary key type. *)
  type key

  (* Column field bindings mapping `row` to `Rel.t`. *)
  val fields : row RelRecord.field list

  (* Primary key column handle used for uniqueness and fast `lookup`. *)
  val keyCol : key RelCol.col

  (* Optional extra functional dependencies on `row`. *)
  val fds : FdSet.t

  (* `decode r` converts zero-copy `Rel.row` handle `r` back to `row`. *)
  val decode : Rel.row -> row
end

(* Sealed static-row table built over `Rel.t` by `RelTableFn`.

   Area: Databases *)
signature REL_TABLE =
sig
  (* Static SML row type. *)
  type row

  (* Static primary key type. *)
  type key

  (* Abstract typed table backed by `Rel.t`. *)
  type t

  (* Empty typed table. *)
  val empty : t

  (* `fromList rows` builds a key-checked typed table from `rows`. *)
  val fromList : row list -> t

  (* `toList tbl` materializes all rows of `tbl`. *)
  val toList : t -> row list

  (* `size tbl` returns the row count of `tbl`. *)
  val size : t -> int

  (* `lookup (k, tbl)` probes primary key `k` in `O(1)` amortized time via `Rel.lookupRow`. *)
  val lookup : key * t -> row option

  (* `select pred tbl` filters `tbl` by a pushable `RelExpr` predicate. *)
  val select : bool RelExpr.t -> t -> t

  (* `selectRow pred tbl` filters `tbl` by a typed SML predicate `pred : row -> bool`. *)
  val selectRow : (row -> bool) -> t -> t

  (* `union (a, b)` computes deduplicated set union of `a` and `b`. *)
  val union : t * t -> t

  (* `difference (a, b)` computes set difference `a \ b`. *)
  val difference : t * t -> t

  (* `toRel tbl` exposes the underlying `Rel.t` for arbitrary schema-changing joins, `groupBy`, `rollup`, and `RelSqlite` pushdown. *)
  val toRel : t -> Rel.t

  (* `fromRel r` validates schema and primary key compatibility and wraps `r` as a typed table. *)
  val fromRel : Rel.t -> t
end
