(* Persistent 16-way HAMT and AVL snapshot-isolated OLTP table engine with
   typed zero-exn row views, O(log n) single-row mutations, and O(log n + k)
   ordered range scans (`B11`).

   Area: Databases *)
signature REL_OLTP =
sig
  (* ---- Types ---- *)

  (* Persistent snapshot-isolated OLTP table indexed by a primary key. *)
  type t

  (* Opaque typed row handle (no raw `exn` exposed). *)
  type row

  (* Single cell assignment for constructing an OLTP row. *)
  type cell

  (* ---- Row & Cell Construction / Extraction ---- *)

  (* `cell (c, v)` binds non-null value `v` to column witness `c`. *)
  val cell : 'a RelCol.col * 'a -> cell

  (* `cellOpt (c, v)` binds optional value `v` to column witness `c`. *)
  val cellOpt : 'a RelCol.col * 'a option -> cell

  (* `get c r` extracts non-null column `c` from row `r`. *)
  val get : 'a RelCol.col -> row -> 'a

  (* `getOpt c r` extracts nullable column `c` from row `r`. *)
  val getOpt : 'a RelCol.col -> row -> 'a option

  (* ---- Table Construction & Conversion ---- *)

  (* `empty {cols, keyCols, fds, rejectNaN}` builds an empty persistent OLTP table. *)
  val empty : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
               fds : FdSet.t, rejectNaN : bool} -> t

  (* `fromRel keyCols r` indexes materialized relation `r` into a persistent OLTP table keyed by `keyCols`. *)
  val fromRel : RelCol.any_col list -> Rel.t -> t

  (* `toRel tbl` converts `tbl` back to an unboxed columnar `Rel.t`. *)
  val toRel : t -> Rel.t

  (* `size tbl` returns the row count of `tbl` in `O(1)` time. *)
  val size : t -> int

  (* `isEmpty tbl` is `true` iff `size tbl = 0`. *)
  val isEmpty : t -> bool

  (* `schema tbl` returns `(columnName, colKind)` pairs of `tbl`. *)
  val schema : t -> (string * RelCol.col_kind) list

  (* ---- Persistent O(log n) Point & Range Operations ---- *)

  (* `lookup (c, k) tbl` probes single-column primary key `c = k` in `O(log n)` time. *)
  val lookup : 'k RelCol.col * 'k -> t -> row option

  (* `lookupInt k tbl` is the unboxed fast path for single-column `int` primary keys. *)
  val lookupInt : int -> t -> row option

  (* `lookupKey cells tbl` probes a composite primary key given by `cells`. *)
  val lookupKey : cell list -> t -> row option

  (* `insert cells tbl` inserts a new row persistently, raising `Rel.KeyConflict` if the key already exists with a different payload. *)
  val insert : cell list -> t -> t

  (* `upsert cells tbl` inserts or replaces the row matching the primary key in `O(log n)` time. *)
  val upsert : cell list -> t -> t

  (* `insertWith merge cells tbl` inserts `cells`, or replaces an existing row with `merge (oldRow, newRow)` on key collision. *)
  val insertWith : (row * row -> cell list) -> cell list -> t -> t

  (* `delete (c, k) tbl` removes the row with single-column primary key `c = k` persistently. *)
  val delete : 'k RelCol.col * 'k -> t -> t

  (* `deleteInt k tbl` is the unboxed fast path for deleting an `int` primary key. *)
  val deleteInt : int -> t -> t

  (* `deleteKey cells tbl` removes the row matching composite primary key `cells`. *)
  val deleteKey : cell list -> t -> t

  (* `rangeLookup {col, lo, hi, inclusiveLo, inclusiveHi} tbl` scans rows in ascending primary-key order within `[lo, hi]` in `O(log n + k)` time. *)
  val rangeLookup : {col : 'k RelCol.col, lo : 'k option, hi : 'k option,
                     inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
end
