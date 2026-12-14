(* file: lib/sqlite/sqlite_btree_sig.sml *)
(* SQLite 3 B-tree storage engine supporting table and index B-trees,
   `WITHOUT ROWID` tables, overflow chains, freelist and `auto_vacuum`
   pointer-map pages, `VACUUM`, and `PRAGMA integrity_check`.

   Area: Databases *)
signature SQLITE_BTREE =
sig
  (* Whether a B-tree maps 64-bit `rowid` to payload or ordered record keys. *)
  datatype tree_kind =
      TableTree
    | IndexTree

  (* Database `PRAGMA auto_vacuum` mode. *)
  datatype auto_vacuum =
      VacuumNone
    | VacuumFull
    | VacuumIncremental

  (* Outcome of positioning a cursor on a key. *)
  datatype seek_result =
      Exact
    | Before
    | After
    | Empty

  (* Comparator for index B-tree key tuples (honoring per-column collations
     and `ASC`/`DESC` sort directions). *)
  type key_cmp = SqliteValue.value list * SqliteValue.value list -> order

  (* A B-tree handle over an open `SqlitePager.pager`. *)
  type btree

  (* A positioned cursor over a single B-tree rooted at a `page_no`. *)
  type cursor

  (* Raised on structural corruption, invalid cursor state, or constraint violation. *)
  exception BtreeError of string

  (* `openBtree p` wraps pager `p` as a SQLite 3 B-tree layer. *)
  val openBtree : SqlitePager.pager -> btree

  (* `pager t` is the underlying pager of `t`. *)
  val pager : btree -> SqlitePager.pager

  (* `createTable (t, kind)` allocates and initializes an empty root page for
     a new table or index B-tree and returns its root `page_no`. *)
  val createTable : btree * tree_kind -> SqlitePager.page_no

  (* `dropTable (t, root)` returns all pages of the B-tree rooted at `root`
     (including overflow chains) to the freelist. *)
  val dropTable : btree * SqlitePager.page_no -> unit

  (* `clearTable (t, root)` deletes all entries from `root` while preserving
     the root page, returning the count of deleted entries. *)
  val clearTable : btree * SqlitePager.page_no -> Int64.int

  (* `openCursor spec` opens a read or read-write cursor on B-tree `root`. *)
  val openCursor :
    {tree : btree,
     root : SqlitePager.page_no,
     kind : tree_kind,
     cmp : key_cmp option,
     writable : bool} -> cursor

  (* `closeCursor c` releases cursor `c`. *)
  val closeCursor : cursor -> unit

  (* `first c` moves `c` to the smallest key, returning `false` if empty. *)
  val first : cursor -> bool

  (* `last c` moves `c` to the largest key, returning `false` if empty. *)
  val last : cursor -> bool

  (* `next c` advances `c` to the next entry, returning `false` at EOF. *)
  val next : cursor -> bool

  (* `prev c` moves `c` to the previous entry, returning `false` before BOF. *)
  val prev : cursor -> bool

  (* `seekRowid (c, rowid)` positions table cursor `c` at or adjacent to `rowid`. *)
  val seekRowid : cursor * Int64.int -> seek_result

  (* `seekIndex (c, key)` positions index cursor `c` at or adjacent to `key`. *)
  val seekIndex : cursor * SqliteValue.value list -> seek_result

  (* `currentRowid c` returns the 64-bit `rowid` of the current table entry. *)
  val currentRowid : cursor -> Int64.int

  (* `currentPayload c` returns the reassembled payload bytes (following any
     overflow page chain) at `c`. *)
  val currentPayload : cursor -> Word8Vector.vector

  (* `currentRecord c` decodes `currentPayload c` into SQLite column values. *)
  val currentRecord : cursor -> SqliteValue.value list

  (* `insertTable (c, rowid, payload)` inserts or replaces `(rowid, payload)`,
     splitting and balancing B-tree nodes and allocating overflow pages as needed. *)
  val insertTable : cursor * Int64.int * Word8Vector.vector -> unit

  (* `insertIndex (c, key, payload)` inserts an index record payload ordered by
     `key`, balancing pages as needed. *)
  val insertIndex : cursor * SqliteValue.value list * Word8Vector.vector -> unit

  (* `deleteCurrent c` removes the entry at `c`, freeing overflow pages and
     rebalancing underfull sibling pages. *)
  val deleteCurrent : cursor -> unit

  (* `countEntries (t, root)` counts all cells in the B-tree rooted at `root`. *)
  val countEntries : btree * SqlitePager.page_no -> Int64.int

  (* `setAutoVacuum (t, mode)` configures `auto_vacuum` on a fresh database. *)
  val setAutoVacuum : btree * auto_vacuum -> unit

  (* `incrementalVacuum (t, maxPages)` reclaims up to `maxPages` (`0` = all)
     freelist pages in incremental-vacuum mode, returning pages reclaimed. *)
  val incrementalVacuum : btree * int -> int

  (* `vacuum (t, destPath)` rebuilds `t` compactly in place (`NONE`) or into
     a new database file (`SOME path`, implementing `VACUUM INTO`). *)
  val vacuum : btree * string option -> unit

  (* `integrityCheck (t, maxErrors)` checks every B-tree structural and key invariant.

     Verifies page headers, cell non-overlap, key ordering, overflow chains,
     freelist, and pointer-map entries, returning `["ok"]` when clean or up to
     `maxErrors` diagnostic strings. *)
  val integrityCheck : btree * int -> string list

  (* `quickCheck (t, maxErrors)` checks B-tree structure and freelist without
     cross-checking secondary index contents. *)
  val quickCheck : btree * int -> string list
end
