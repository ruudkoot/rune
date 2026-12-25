# signature SPARSE_BUILD

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_build\_sig.sml](../../../../lib/sparse/sparse_build_sig.sml) |

## Synopsis

```sml
signature SPARSE_BUILD
structure SparseBuild :> SPARSE_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseBuild`](../str/SparseBuild.md) | Incremental mutable sparse matrix builders ([`CooBuilder`](#str-coobuilder), [`Dok`](#str-dok), [`Lil`](#str-lil)) producing immutable [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t) matrices. | [lib/sparse/sparse\_build.sml](../../../../lib/sparse/sparse_build.sml) |

Incremental mutable sparse matrix builders ([`CooBuilder`](#str-coobuilder), [`Dok`](#str-dok), [`Lil`](#str-lil))
producing immutable [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t) matrices.

External equivalents: SciPy `dok_array` / `lil_array`, Eigen `Triplet`
assembly, Julia `spzeros` incremental builders.

## Interface

<pre>
signature SPARSE_BUILD =
sig
  datatype <a href="#type-duplicate_policy">duplicate_policy</a> =
      <a href="#con-sum">Sum</a>
    | <a href="#con-keeplast">KeepLast</a>
    | <a href="#con-reject">Reject</a>
  structure <a href="#str-coobuilder">CooBuilder</a> :
  sig
    type 'a <a href="#type-coobuilder.t">t</a>
    val <a href="#val-coobuilder.create">create</a> : 'a TensorDtype.dtype -&gt; int * int -&gt; 'a t
    val <a href="#val-coobuilder.createwithlimits">createWithLimits</a> : SparseLimits.t -&gt; 'a TensorDtype.dtype -&gt; int * int -&gt; 'a t
    val <a href="#val-coobuilder.reserve">reserve</a> : 'a t * int -&gt; unit
    val <a href="#val-coobuilder.push">push</a> : 'a t * int * int * 'a -&gt; unit
    val <a href="#val-coobuilder.pushmany">pushMany</a> : 'a t * (int * int * 'a) list -&gt; unit
    val <a href="#val-coobuilder.nnz">nnz</a> : 'a t -&gt; int
    val <a href="#val-coobuilder.tocsr">toCsr</a> : duplicate_policy -&gt; 'a t -&gt; 'a SparseMat.t
    val <a href="#val-coobuilder.tocsc">toCsc</a> : duplicate_policy -&gt; 'a t -&gt; 'a SparseMat.t
    val <a href="#val-coobuilder.tocoo">toCoo</a> : 'a t -&gt; 'a SparseMat.t
    val <a href="#val-coobuilder.tobsr">toBsr</a> : int * int -&gt; duplicate_policy -&gt; 'a t -&gt; 'a SparseMat.t
  end
  structure <a href="#str-dok">Dok</a> :
  sig
    type 'a <a href="#type-dok.t">t</a>
    val <a href="#val-dok.create">create</a> : 'a TensorDtype.dtype -&gt; int * int -&gt; 'a t
    val <a href="#val-dok.get">get</a> : 'a t * int * int -&gt; 'a
    val <a href="#val-dok.set">set</a> : 'a t * int * int * 'a -&gt; unit
    val <a href="#val-dok.addto">addTo</a> : 'a t * int * int * 'a -&gt; unit
    val <a href="#val-dok.delete">delete</a> : 'a t * int * int -&gt; unit
    val <a href="#val-dok.contains">contains</a> : 'a t * int * int -&gt; bool
    val <a href="#val-dok.nnz">nnz</a> : 'a t -&gt; int
    val <a href="#val-dok.tocsr">toCsr</a> : 'a t -&gt; 'a SparseMat.t
    val <a href="#val-dok.tocsc">toCsc</a> : 'a t -&gt; 'a SparseMat.t
    val <a href="#val-dok.tocoo">toCoo</a> : 'a t -&gt; 'a SparseMat.t
  end
  structure <a href="#str-lil">Lil</a> :
  sig
    type 'a <a href="#type-lil.t">t</a>
    val <a href="#val-lil.create">create</a> : 'a TensorDtype.dtype -&gt; int * int -&gt; 'a t
    val <a href="#val-lil.get">get</a> : 'a t * int * int -&gt; 'a
    val <a href="#val-lil.set">set</a> : 'a t * int * int * 'a -&gt; unit
    val <a href="#val-lil.rowentries">rowEntries</a> : 'a t * int -&gt; (int * 'a) list
    val <a href="#val-lil.setrow">setRow</a> : 'a t * int * (int * 'a) list -&gt; unit
    val <a href="#val-lil.nnz">nnz</a> : 'a t -&gt; int
    val <a href="#val-lil.tocsr">toCsr</a> : 'a t -&gt; 'a SparseMat.t
    val <a href="#val-lil.tocsc">toCsc</a> : 'a t -&gt; 'a SparseMat.t
  end
end
</pre>

### <a name="type-duplicate_policy"></a>`duplicate_policy`

```sml
datatype duplicate_policy =
    Sum
  | KeepLast
  | Reject
```

Policy governing duplicate `(row, col)` entries when freezing a builder.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sum"></a>`Sum` |  | Sum values sharing identical `(row, col)` coordinates. |
| <a name="con-keeplast"></a>`KeepLast` |  | Keep the last pushed value for each `(row, col)` coordinate. |
| <a name="con-reject"></a>`Reject` |  | Raise [`SparseError`](../str/SparseError.md) (`InvalidFormat`) on duplicate coordinates. |

### <a name="str-coobuilder"></a>`CooBuilder`

Append-only coordinate triplet buffer freezing into CSR, CSC, COO, or BSR.

#### <a name="type-coobuilder.t"></a>`t`

```sml
type 'a t
```

Mutable coordinate triplet accumulator for element type `'a`.

#### <a name="val-coobuilder.create"></a>`create`

```sml
val create : 'a TensorDtype.dtype -> int * int -> 'a t
```

`create dt (rows, cols)` creates an empty builder for a `rows x cols` matrix of dtype `dt`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if dimensions are negative or exceed [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default).

#### <a name="val-coobuilder.createwithlimits"></a>`createWithLimits`

```sml
val createWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> int * int -> 'a t
```

`createWithLimits lim dt (rows, cols)` creates an empty builder enforcing resource limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if dimensions are negative or exceed `#maxDim lim`.

#### <a name="val-coobuilder.reserve"></a>`reserve`

```sml
val reserve : 'a t * int -> unit
```

`reserve (b, cap)` ensures `b` has capacity for at least `cap` entries without exceeding `maxNnz`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidOption` or `LimitExceeded`).

#### <a name="val-coobuilder.push"></a>`push`

```sml
val push : 'a t * int * int * 'a -> unit
```

`push (b, r, c, v)` appends triplet `(r, c, v)` to `b` (preserving explicit zeros).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `LimitExceeded`).

#### <a name="val-coobuilder.pushmany"></a>`pushMany`

```sml
val pushMany : 'a t * (int * int * 'a) list -> unit
```

`pushMany (b, xs)` appends all `(r, c, v)` triplets in `xs` to `b`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `LimitExceeded`).

#### <a name="val-coobuilder.nnz"></a>`nnz`

```sml
val nnz : 'a t -> int
```

`nnz b` returns the number of triplets currently pushed into `b`.

#### <a name="val-coobuilder.tocsr"></a>`toCsr`

```sml
val toCsr : duplicate_policy -> 'a t -> 'a SparseMat.t
```

`toCsr policy b` freezes `b` into a canonical CSR [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t) using `policy` for duplicates.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `policy = Reject` and duplicates exist.

#### <a name="val-coobuilder.tocsc"></a>`toCsc`

```sml
val toCsc : duplicate_policy -> 'a t -> 'a SparseMat.t
```

`toCsc policy b` freezes `b` into a canonical CSC [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t) using `policy` for duplicates.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`) if `policy = Reject` and duplicates exist.

#### <a name="val-coobuilder.tocoo"></a>`toCoo`

```sml
val toCoo : 'a t -> 'a SparseMat.t
```

`toCoo b` freezes `b` into an immutable COO [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t) preserving insertion order.

#### <a name="val-coobuilder.tobsr"></a>`toBsr`

```sml
val toBsr : int * int -> duplicate_policy -> 'a t -> 'a SparseMat.t
```

`toBsr blockShape policy b` freezes `b` into a canonical BSR [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t) with tile `blockShape`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if `blockShape` or duplicate policy is violated.

### <a name="str-dok"></a>`Dok`

Dictionary-of-Keys mutable sparse builder supporting O(1) expected random updates.

#### <a name="type-dok.t"></a>`t`

```sml
type 'a t
```

Mutable hash-table keyed by `(row, col)` coordinates for element type `'a`.

#### <a name="val-dok.create"></a>`create`

```sml
val create : 'a TensorDtype.dtype -> int * int -> 'a t
```

`create dt (rows, cols)` creates an empty DOK builder of dtype `dt` and shape `(rows, cols)`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if dimensions are negative or exceed [`SparseLimits.default`](../sig/SPARSE_LIMITS.md#val-default).

#### <a name="val-dok.get"></a>`get`

```sml
val get : 'a t * int * int -> 'a
```

`get (d, r, c)` returns the stored value at `(r, c)` or zero if absent.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `(r, c)` is out of bounds.

#### <a name="val-dok.set"></a>`set`

```sml
val set : 'a t * int * int * 'a -> unit
```

`set (d, r, c, v)` inserts or overwrites `(r, c)` with `v` (preserving explicit zeros).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `LimitExceeded`).

#### <a name="val-dok.addto"></a>`addTo`

```sml
val addTo : 'a t * int * int * 'a -> unit
```

`addTo (d, r, c, v)` adds `v` to `(r, c)` (inserting `v` if `(r, c)` is absent).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `LimitExceeded`).

#### <a name="val-dok.delete"></a>`delete`

```sml
val delete : 'a t * int * int -> unit
```

`delete (d, r, c)` removes `(r, c)` from `d` if present.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `(r, c)` is out of bounds.

#### <a name="val-dok.contains"></a>`contains`

```sml
val contains : 'a t * int * int -> bool
```

`contains (d, r, c)` returns `true` iff `(r, c)` is explicitly stored in `d`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `(r, c)` is out of bounds.

#### <a name="val-dok.nnz"></a>`nnz`

```sml
val nnz : 'a t -> int
```

`nnz d` returns the number of keys currently stored in `d`.

#### <a name="val-dok.tocsr"></a>`toCsr`

```sml
val toCsr : 'a t -> 'a SparseMat.t
```

`toCsr d` freezes `d` into a canonical CSR [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t).

#### <a name="val-dok.tocsc"></a>`toCsc`

```sml
val toCsc : 'a t -> 'a SparseMat.t
```

`toCsc d` freezes `d` into a canonical CSC [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t).

#### <a name="val-dok.tocoo"></a>`toCoo`

```sml
val toCoo : 'a t -> 'a SparseMat.t
```

`toCoo d` freezes `d` into a COO [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t).

### <a name="str-lil"></a>`Lil`

Row-based List-of-Lists mutable sparse builder efficient for row-by-row incremental construction.

#### <a name="type-lil.t"></a>`t`

```sml
type 'a t
```

Mutable row-sorted list-of-lists builder for element type `'a`.

#### <a name="val-lil.create"></a>`create`

```sml
val create : 'a TensorDtype.dtype -> int * int -> 'a t
```

`create dt (rows, cols)` creates an empty LIL builder of dtype `dt` and shape `(rows, cols)`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) if dimensions are negative or exceed limits.

#### <a name="val-lil.get"></a>`get`

```sml
val get : 'a t * int * int -> 'a
```

`get (l, r, c)` returns the entry at `(r, c)` or zero if absent.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `(r, c)` is out of bounds.

#### <a name="val-lil.set"></a>`set`

```sml
val set : 'a t * int * int * 'a -> unit
```

`set (l, r, c, v)` inserts or replaces `(r, c)` with `v` in sorted row `r`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `LimitExceeded`).

#### <a name="val-lil.rowentries"></a>`rowEntries`

```sml
val rowEntries : 'a t * int -> (int * 'a) list
```

`rowEntries (l, r)` returns the stored `(col, val)` pairs of row `r` in ascending column order.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds`) if `r` is out of bounds.

#### <a name="val-lil.setrow"></a>`setRow`

```sml
val setRow : 'a t * int * (int * 'a) list -> unit
```

`setRow (l, r, entries)` replaces row `r` with `(col, val)` pairs sorted by column.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`IndexOutOfBounds` or `LimitExceeded`).

#### <a name="val-lil.nnz"></a>`nnz`

```sml
val nnz : 'a t -> int
```

`nnz l` returns the total number of entries currently stored in `l`.

#### <a name="val-lil.tocsr"></a>`toCsr`

```sml
val toCsr : 'a t -> 'a SparseMat.t
```

`toCsr l` freezes `l` into a canonical CSR [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t).

#### <a name="val-lil.tocsc"></a>`toCsc`

```sml
val toCsc : 'a t -> 'a SparseMat.t
```

`toCsc l` freezes `l` into a canonical CSC [`SparseMat.t`](../sig/SPARSE_MAT.md#type-t).

---

<sub>Generated by runedoc from lib/sparse/sparse\_build\_sig.sml; do not edit.</sub>
