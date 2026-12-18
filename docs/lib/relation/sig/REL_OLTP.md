# signature REL_OLTP

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_OLTP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_oltp\_sig.sml](../../../../lib/relation/rel_oltp_sig.sml) |

## Synopsis

```sml
signature REL_OLTP
structure RelOltp :> REL_OLTP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelOltp`](../str/RelOltp.md) | Persistent 16-way HAMT and AVL snapshot-isolated OLTP table engine with typed zero-exn row views, O(log n) single-row mutations, and O(log n + k) ordered range scans (`B11`). | [lib/relation/rel\_oltp.sml](../../../../lib/relation/rel_oltp.sml) |

Persistent 16-way HAMT and AVL snapshot-isolated OLTP table engine with
typed zero-exn row views, O(log n) single-row mutations, and O(log n + k)
ordered range scans (`B11`).

## Contents

[Types](#types) &middot;
[Row &amp; Cell Construction / Extraction](#row--cell-construction--extraction) &middot;
[Table Construction &amp; Conversion](#table-construction--conversion) &middot;
[Persistent O(log n) Point &amp; Range Operations](#persistent-olog-n-point--range-operations)

## Interface

<pre>
signature REL_OLTP =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-row">row</a>
  type <a href="#type-cell">cell</a>
  val <a href="#val-cell">cell</a> : 'a RelCol.col * 'a -&gt; cell
  val <a href="#val-cellopt">cellOpt</a> : 'a RelCol.col * 'a option -&gt; cell
  val <a href="#val-get">get</a> : 'a RelCol.col -&gt; row -&gt; 'a
  val <a href="#val-getopt">getOpt</a> : 'a RelCol.col -&gt; row -&gt; 'a option
  val <a href="#val-empty">empty</a> : {<a href="#fld-empty.cols">cols</a> : RelCol.any_col list, <a href="#fld-empty.keycols">keyCols</a> : RelCol.any_col list,
               <a href="#fld-empty.fds">fds</a> : FdSet.t, <a href="#fld-empty.rejectnan">rejectNaN</a> : bool} -&gt; t
  val <a href="#val-fromrel">fromRel</a> : RelCol.any_col list -&gt; Rel.t -&gt; t
  val <a href="#val-torel">toRel</a> : t -&gt; Rel.t
  val <a href="#val-size">size</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-schema">schema</a> : t -&gt; (string * RelCol.col_kind) list
  val <a href="#val-lookup">lookup</a> : 'k RelCol.col * 'k -&gt; t -&gt; row option
  val <a href="#val-lookupint">lookupInt</a> : int -&gt; t -&gt; row option
  val <a href="#val-lookupkey">lookupKey</a> : cell list -&gt; t -&gt; row option
  val <a href="#val-insert">insert</a> : cell list -&gt; t -&gt; t
  val <a href="#val-upsert">upsert</a> : cell list -&gt; t -&gt; t
  val <a href="#val-insertwith">insertWith</a> : (row * row -&gt; cell list) -&gt; cell list -&gt; t -&gt; t
  val <a href="#val-delete">delete</a> : 'k RelCol.col * 'k -&gt; t -&gt; t
  val <a href="#val-deleteint">deleteInt</a> : int -&gt; t -&gt; t
  val <a href="#val-deletekey">deleteKey</a> : cell list -&gt; t -&gt; t
  val <a href="#val-rangelookup">rangeLookup</a> : {<a href="#fld-rangelookup.col">col</a> : 'k RelCol.col, <a href="#fld-rangelookup.lo">lo</a> : 'k option, <a href="#fld-rangelookup.hi">hi</a> : 'k option,
                     <a href="#fld-rangelookup.inclusivelo">inclusiveLo</a> : bool, <a href="#fld-rangelookup.inclusivehi">inclusiveHi</a> : bool} -&gt; t -&gt; row list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Persistent snapshot-isolated OLTP table indexed by a primary key.

### <a name="type-row"></a>`row`

```sml
type row
```

Opaque typed row handle (no raw `exn` exposed).

### <a name="type-cell"></a>`cell`

```sml
type cell
```

Single cell assignment for constructing an OLTP row.

## Row &amp; Cell Construction / Extraction

### <a name="val-cell"></a>`cell`

```sml
val cell : 'a RelCol.col * 'a -> cell
```

`cell (c, v)` binds non-null value `v` to column witness `c`.

### <a name="val-cellopt"></a>`cellOpt`

```sml
val cellOpt : 'a RelCol.col * 'a option -> cell
```

`cellOpt (c, v)` binds optional value `v` to column witness `c`.

### <a name="val-get"></a>`get`

```sml
val get : 'a RelCol.col -> row -> 'a
```

`get c r` extracts non-null column `c` from row `r`.

### <a name="val-getopt"></a>`getOpt`

```sml
val getOpt : 'a RelCol.col -> row -> 'a option
```

`getOpt c r` extracts nullable column `c` from row `r`.

## Table Construction &amp; Conversion

### <a name="val-empty"></a>`empty`

```sml
val empty : {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
             fds : FdSet.t, rejectNaN : bool} -> t
```

`empty {cols, keyCols, fds, rejectNaN}` builds an empty persistent OLTP table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-empty.cols"></a>`cols` | `RelCol.any_col list` |  |
| <a name="fld-empty.keycols"></a>`keyCols` | `RelCol.any_col list` |  |
| <a name="fld-empty.fds"></a>`fds` | `FdSet.t` |  |
| <a name="fld-empty.rejectnan"></a>`rejectNaN` | `bool` |  |

### <a name="val-fromrel"></a>`fromRel`

```sml
val fromRel : RelCol.any_col list -> Rel.t -> t
```

`fromRel keyCols r` indexes materialized relation `r` into a persistent OLTP table keyed by `keyCols`.

### <a name="val-torel"></a>`toRel`

```sml
val toRel : t -> Rel.t
```

`toRel tbl` converts `tbl` back to an unboxed columnar [`Rel.t`](../sig/REL.md#type-t).

### <a name="val-size"></a>`size`

```sml
val size : t -> int
```

`size tbl` returns the row count of `tbl` in `O(1)` time.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty tbl` is `true` iff `size tbl = 0`.

### <a name="val-schema"></a>`schema`

```sml
val schema : t -> (string * RelCol.col_kind) list
```

`schema tbl` returns `(columnName, colKind)` pairs of `tbl`.

## Persistent O(log n) Point &amp; Range Operations

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : 'k RelCol.col * 'k -> t -> row option
```

`lookup (c, k) tbl` probes single-column primary key `c = k` in `O(log n)` time.

### <a name="val-lookupint"></a>`lookupInt`

```sml
val lookupInt : int -> t -> row option
```

`lookupInt k tbl` is the unboxed fast path for single-column `int` primary keys.

### <a name="val-lookupkey"></a>`lookupKey`

```sml
val lookupKey : cell list -> t -> row option
```

`lookupKey cells tbl` probes a composite primary key given by `cells`.

### <a name="val-insert"></a>`insert`

```sml
val insert : cell list -> t -> t
```

`insert cells tbl` inserts a new row persistently, raising [`Rel.KeyConflict`](../sig/REL.md#exn-keyconflict) if the key already exists with a different payload.

### <a name="val-upsert"></a>`upsert`

```sml
val upsert : cell list -> t -> t
```

`upsert cells tbl` inserts or replaces the row matching the primary key in `O(log n)` time.

### <a name="val-insertwith"></a>`insertWith`

```sml
val insertWith : (row * row -> cell list) -> cell list -> t -> t
```

`insertWith merge cells tbl` inserts `cells`, or replaces an existing row with `merge (oldRow, newRow)` on key collision.

### <a name="val-delete"></a>`delete`

```sml
val delete : 'k RelCol.col * 'k -> t -> t
```

`delete (c, k) tbl` removes the row with single-column primary key `c = k` persistently.

### <a name="val-deleteint"></a>`deleteInt`

```sml
val deleteInt : int -> t -> t
```

`deleteInt k tbl` is the unboxed fast path for deleting an `int` primary key.

### <a name="val-deletekey"></a>`deleteKey`

```sml
val deleteKey : cell list -> t -> t
```

`deleteKey cells tbl` removes the row matching composite primary key `cells`.

### <a name="val-rangelookup"></a>`rangeLookup`

```sml
val rangeLookup : {col : 'k RelCol.col, lo : 'k option, hi : 'k option,
                   inclusiveLo : bool, inclusiveHi : bool} -> t -> row list
```

`rangeLookup {col, lo, hi, inclusiveLo, inclusiveHi} tbl` scans rows in ascending primary-key order within `[lo, hi]` in `O(log n + k)` time.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rangelookup.col"></a>`col` | `'k RelCol.col` |  |
| <a name="fld-rangelookup.lo"></a>`lo` | `'k option` |  |
| <a name="fld-rangelookup.hi"></a>`hi` | `'k option` |  |
| <a name="fld-rangelookup.inclusivelo"></a>`inclusiveLo` | `bool` |  |
| <a name="fld-rangelookup.inclusivehi"></a>`inclusiveHi` | `bool` |  |

---

<sub>Generated by runedoc from lib/relation/rel\_oltp\_sig.sml; do not edit.</sub>
