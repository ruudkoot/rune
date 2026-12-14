# signature SQLITE_BTREE

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_BTREE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_btree\_sig.sml](../../../../lib/sqlite/sqlite_btree_sig.sml) |

## Synopsis

```sml
signature SQLITE_BTREE
structure SqliteBtree :> SQLITE_BTREE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteBtree`](../str/SqliteBtree.md) | SQLite 3 B-tree storage engine supporting table and index B-trees, `WITHOUT ROWID` tables, overflow chains, freelist and [`auto_vacuum`](#type-auto_vacuum) pointer-map pages, `VACUUM`, and `PRAGMA integrity_check`. | [lib/sqlite/sqlite\_btree.sml](../../../../lib/sqlite/sqlite_btree.sml) |

SQLite 3 B-tree storage engine supporting table and index B-trees,
`WITHOUT ROWID` tables, overflow chains, freelist and [`auto_vacuum`](#type-auto_vacuum)
pointer-map pages, `VACUUM`, and `PRAGMA integrity_check`.

## Interface

<pre>
signature SQLITE_BTREE =
sig
  datatype <a href="#type-tree_kind">tree_kind</a> =
      <a href="#con-tabletree">TableTree</a>
    | <a href="#con-indextree">IndexTree</a>
  datatype <a href="#type-auto_vacuum">auto_vacuum</a> =
      <a href="#con-vacuumnone">VacuumNone</a>
    | <a href="#con-vacuumfull">VacuumFull</a>
    | <a href="#con-vacuumincremental">VacuumIncremental</a>
  datatype <a href="#type-seek_result">seek_result</a> =
      <a href="#con-exact">Exact</a>
    | <a href="#con-before">Before</a>
    | <a href="#con-after">After</a>
    | <a href="#con-empty">Empty</a>
  type <a href="#type-key_cmp">key_cmp</a> = SqliteValue.value list * SqliteValue.value list -&gt; order
  type <a href="#type-btree">btree</a>
  type <a href="#type-cursor">cursor</a>
  exception <a href="#exn-btreeerror">BtreeError</a> of string
  val <a href="#val-openbtree">openBtree</a> : SqlitePager.pager -&gt; btree
  val <a href="#val-pager">pager</a> : btree -&gt; SqlitePager.pager
  val <a href="#val-createtable">createTable</a> : btree * tree_kind -&gt; SqlitePager.page_no
  val <a href="#val-droptable">dropTable</a> : btree * SqlitePager.page_no -&gt; unit
  val <a href="#val-cleartable">clearTable</a> : btree * SqlitePager.page_no -&gt; Int64.int
  val <a href="#val-opencursor">openCursor</a> :
    {<a href="#fld-opencursor.tree">tree</a> : btree,
     <a href="#fld-opencursor.root">root</a> : SqlitePager.page_no,
     <a href="#fld-opencursor.kind">kind</a> : tree_kind,
     <a href="#fld-opencursor.cmp">cmp</a> : key_cmp option,
     <a href="#fld-opencursor.writable">writable</a> : bool} -&gt; cursor
  val <a href="#val-closecursor">closeCursor</a> : cursor -&gt; unit
  val <a href="#val-first">first</a> : cursor -&gt; bool
  val <a href="#val-last">last</a> : cursor -&gt; bool
  val <a href="#val-next">next</a> : cursor -&gt; bool
  val <a href="#val-prev">prev</a> : cursor -&gt; bool
  val <a href="#val-seekrowid">seekRowid</a> : cursor * Int64.int -&gt; seek_result
  val <a href="#val-seekindex">seekIndex</a> : cursor * SqliteValue.value list -&gt; seek_result
  val <a href="#val-currentrowid">currentRowid</a> : cursor -&gt; Int64.int
  val <a href="#val-currentpayload">currentPayload</a> : cursor -&gt; Word8Vector.vector
  val <a href="#val-currentrecord">currentRecord</a> : cursor -&gt; SqliteValue.value list
  val <a href="#val-inserttable">insertTable</a> : cursor * Int64.int * Word8Vector.vector -&gt; unit
  val <a href="#val-insertindex">insertIndex</a> : cursor * SqliteValue.value list * Word8Vector.vector -&gt; unit
  val <a href="#val-deletecurrent">deleteCurrent</a> : cursor -&gt; unit
  val <a href="#val-countentries">countEntries</a> : btree * SqlitePager.page_no -&gt; Int64.int
  val <a href="#val-setautovacuum">setAutoVacuum</a> : btree * auto_vacuum -&gt; unit
  val <a href="#val-incrementalvacuum">incrementalVacuum</a> : btree * int -&gt; int
  val <a href="#val-vacuum">vacuum</a> : btree * string option -&gt; unit
  val <a href="#val-integritycheck">integrityCheck</a> : btree * int -&gt; string list
  val <a href="#val-quickcheck">quickCheck</a> : btree * int -&gt; string list
end
</pre>

### <a name="type-tree_kind"></a>`tree_kind`

```sml
datatype tree_kind =
    TableTree
  | IndexTree
```

Whether a B-tree maps 64-bit `rowid` to payload or ordered record keys.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tabletree"></a>`TableTree` |  |  |
| <a name="con-indextree"></a>`IndexTree` |  |  |

### <a name="type-auto_vacuum"></a>`auto_vacuum`

```sml
datatype auto_vacuum =
    VacuumNone
  | VacuumFull
  | VacuumIncremental
```

Database `PRAGMA auto_vacuum` mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vacuumnone"></a>`VacuumNone` |  |  |
| <a name="con-vacuumfull"></a>`VacuumFull` |  |  |
| <a name="con-vacuumincremental"></a>`VacuumIncremental` |  |  |

### <a name="type-seek_result"></a>`seek_result`

```sml
datatype seek_result =
    Exact
  | Before
  | After
  | Empty
```

Outcome of positioning a cursor on a key.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exact"></a>`Exact` |  |  |
| <a name="con-before"></a>`Before` |  |  |
| <a name="con-after"></a>`After` |  |  |
| <a name="con-empty"></a>`Empty` |  |  |

### <a name="type-key_cmp"></a>`key_cmp`

```sml
type key_cmp = SqliteValue.value list * SqliteValue.value list -> order
```

Comparator for index B-tree key tuples (honoring per-column collations
and `ASC`/`DESC` sort directions).

### <a name="type-btree"></a>`btree`

```sml
type btree
```

A B-tree handle over an open [`SqlitePager.pager`](../sig/SQLITE_PAGER.md#type-pager).

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A positioned cursor over a single B-tree rooted at a `page_no`.

### <a name="exn-btreeerror"></a>`BtreeError`

```sml
exception BtreeError of string
```

Raised on structural corruption, invalid cursor state, or constraint violation.

### <a name="val-openbtree"></a>`openBtree`

```sml
val openBtree : SqlitePager.pager -> btree
```

`openBtree p` wraps pager `p` as a SQLite 3 B-tree layer.

### <a name="val-pager"></a>`pager`

```sml
val pager : btree -> SqlitePager.pager
```

`pager t` is the underlying pager of `t`.

### <a name="val-createtable"></a>`createTable`

```sml
val createTable : btree * tree_kind -> SqlitePager.page_no
```

`createTable (t, kind)` allocates and initializes an empty root page for
a new table or index B-tree and returns its root `page_no`.

### <a name="val-droptable"></a>`dropTable`

```sml
val dropTable : btree * SqlitePager.page_no -> unit
```

`dropTable (t, root)` returns all pages of the B-tree rooted at `root`
(including overflow chains) to the freelist.

### <a name="val-cleartable"></a>`clearTable`

```sml
val clearTable : btree * SqlitePager.page_no -> Int64.int
```

`clearTable (t, root)` deletes all entries from `root` while preserving
the root page, returning the count of deleted entries.

### <a name="val-opencursor"></a>`openCursor`

```sml
val openCursor :
  {tree : btree,
   root : SqlitePager.page_no,
   kind : tree_kind,
   cmp : key_cmp option,
   writable : bool} -> cursor
```

`openCursor spec` opens a read or read-write cursor on B-tree `root`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opencursor.tree"></a>`tree` | `btree` |  |
| <a name="fld-opencursor.root"></a>`root` | `SqlitePager.page_no` |  |
| <a name="fld-opencursor.kind"></a>`kind` | `tree_kind` |  |
| <a name="fld-opencursor.cmp"></a>`cmp` | `key_cmp option` |  |
| <a name="fld-opencursor.writable"></a>`writable` | `bool` |  |

### <a name="val-closecursor"></a>`closeCursor`

```sml
val closeCursor : cursor -> unit
```

`closeCursor c` releases cursor `c`.

### <a name="val-first"></a>`first`

```sml
val first : cursor -> bool
```

`first c` moves `c` to the smallest key, returning `false` if empty.

### <a name="val-last"></a>`last`

```sml
val last : cursor -> bool
```

`last c` moves `c` to the largest key, returning `false` if empty.

### <a name="val-next"></a>`next`

```sml
val next : cursor -> bool
```

`next c` advances `c` to the next entry, returning `false` at EOF.

### <a name="val-prev"></a>`prev`

```sml
val prev : cursor -> bool
```

`prev c` moves `c` to the previous entry, returning `false` before BOF.

### <a name="val-seekrowid"></a>`seekRowid`

```sml
val seekRowid : cursor * Int64.int -> seek_result
```

`seekRowid (c, rowid)` positions table cursor `c` at or adjacent to `rowid`.

### <a name="val-seekindex"></a>`seekIndex`

```sml
val seekIndex : cursor * SqliteValue.value list -> seek_result
```

`seekIndex (c, key)` positions index cursor `c` at or adjacent to `key`.

### <a name="val-currentrowid"></a>`currentRowid`

```sml
val currentRowid : cursor -> Int64.int
```

`currentRowid c` returns the 64-bit `rowid` of the current table entry.

### <a name="val-currentpayload"></a>`currentPayload`

```sml
val currentPayload : cursor -> Word8Vector.vector
```

`currentPayload c` returns the reassembled payload bytes (following any
overflow page chain) at `c`.

### <a name="val-currentrecord"></a>`currentRecord`

```sml
val currentRecord : cursor -> SqliteValue.value list
```

`currentRecord c` decodes `currentPayload c` into SQLite column values.

### <a name="val-inserttable"></a>`insertTable`

```sml
val insertTable : cursor * Int64.int * Word8Vector.vector -> unit
```

`insertTable (c, rowid, payload)` inserts or replaces `(rowid, payload)`,
splitting and balancing B-tree nodes and allocating overflow pages as needed.

### <a name="val-insertindex"></a>`insertIndex`

```sml
val insertIndex : cursor * SqliteValue.value list * Word8Vector.vector -> unit
```

`insertIndex (c, key, payload)` inserts an index record payload ordered by
`key`, balancing pages as needed.

### <a name="val-deletecurrent"></a>`deleteCurrent`

```sml
val deleteCurrent : cursor -> unit
```

`deleteCurrent c` removes the entry at `c`, freeing overflow pages and
rebalancing underfull sibling pages.

### <a name="val-countentries"></a>`countEntries`

```sml
val countEntries : btree * SqlitePager.page_no -> Int64.int
```

`countEntries (t, root)` counts all cells in the B-tree rooted at `root`.

### <a name="val-setautovacuum"></a>`setAutoVacuum`

```sml
val setAutoVacuum : btree * auto_vacuum -> unit
```

`setAutoVacuum (t, mode)` configures [`auto_vacuum`](#type-auto_vacuum) on a fresh database.

### <a name="val-incrementalvacuum"></a>`incrementalVacuum`

```sml
val incrementalVacuum : btree * int -> int
```

`incrementalVacuum (t, maxPages)` reclaims up to `maxPages` (`0` \= all)
freelist pages in incremental-vacuum mode, returning pages reclaimed.

### <a name="val-vacuum"></a>`vacuum`

```sml
val vacuum : btree * string option -> unit
```

`vacuum (t, destPath)` rebuilds `t` compactly in place (`NONE`) or into
a new database file (`SOME path`, implementing `VACUUM INTO`).

### <a name="val-integritycheck"></a>`integrityCheck`

```sml
val integrityCheck : btree * int -> string list
```

`integrityCheck (t, maxErrors)` checks every B-tree structural and key invariant.

Verifies page headers, cell non-overlap, key ordering, overflow chains,
freelist, and pointer-map entries, returning `["ok"]` when clean or up to
`maxErrors` diagnostic strings.

### <a name="val-quickcheck"></a>`quickCheck`

```sml
val quickCheck : btree * int -> string list
```

`quickCheck (t, maxErrors)` checks B-tree structure and freelist without
cross-checking secondary index contents.

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_btree\_sig.sml; do not edit.</sub>
