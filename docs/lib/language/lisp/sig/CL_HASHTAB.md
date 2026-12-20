# signature CL_HASHTAB

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_HASHTAB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_hashtab\_sig.sml](../../../../../lib/language/lisp/runtime/cl_hashtab_sig.sml) |

## Synopsis

```sml
signature CL_HASHTAB
structure ClHashtab :> CL_HASHTAB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClHashtab`](../str/ClHashtab.md) | GC-safe ANSI Common Lisp hash tables ([`CL_HASHTAB`](CL_HASHTAB.md)). | [lib/language/lisp/runtime/cl\_hashtab.sml](../../../../../lib/language/lisp/runtime/cl_hashtab.sml) |

GC-safe ANSI Common Lisp hash tables (`EQ`, `EQL`, `EQUAL`, `EQUALP`) backed
by [`ClVal.objId`](../sig/CL_VAL.md#val-objid) and [`ClEqual`](../str/ClEqual.md) hashing (docs/plans/language/lisp.md, D20, M7, M15).

## Interface

<pre>
signature CL_HASHTAB =
sig
  val <a href="#val-makehashtable">makeHashTable</a> : {
    <a href="#fld-makehashtable.test">test</a> : ClVal.hashtab_test,
    <a href="#fld-makehashtable.size">size</a> : int,
    <a href="#fld-makehashtable.rehashsize">rehashSize</a> : real,
    <a href="#fld-makehashtable.rehashsizeval">rehashSizeVal</a> : ClVal.cl_val option,
    <a href="#fld-makehashtable.rehashthreshold">rehashThreshold</a> : real
  } -&gt; ClVal.cl_hashtab
  val <a href="#val-test">test</a> : ClVal.cl_hashtab -&gt; ClVal.hashtab_test
  val <a href="#val-count">count</a> : ClVal.cl_hashtab -&gt; int
  val <a href="#val-size">size</a> : ClVal.cl_hashtab -&gt; int
  val <a href="#val-rehashsize">rehashSize</a> : ClVal.cl_hashtab -&gt; real
  val <a href="#val-rehashsizeval">rehashSizeVal</a> : ClVal.cl_hashtab -&gt; ClVal.cl_val
  val <a href="#val-rehashthreshold">rehashThreshold</a> : ClVal.cl_hashtab -&gt; real
  val <a href="#val-gethash">gethash</a> : ClVal.cl_hashtab * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val * bool
  val <a href="#val-puthash">puthash</a> : ClVal.cl_hashtab * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-remhash">remhash</a> : ClVal.cl_hashtab * ClVal.cl_val -&gt; bool
  val <a href="#val-clrhash">clrhash</a> : ClVal.cl_hashtab -&gt; ClVal.cl_hashtab
  val <a href="#val-maphash">maphash</a> : (ClVal.cl_val * ClVal.cl_val -&gt; unit) * ClVal.cl_hashtab -&gt; unit
  val <a href="#val-entries">entries</a> : ClVal.cl_hashtab -&gt; (ClVal.cl_val * ClVal.cl_val) list
end
</pre>

### <a name="val-makehashtable"></a>`makeHashTable`

```sml
val makeHashTable : {
  test : ClVal.hashtab_test,
  size : int,
  rehashSize : real,
  rehashSizeVal : ClVal.cl_val option,
  rehashThreshold : real
} -> ClVal.cl_hashtab
```

`makeHashTable spec` allocates a mutable GC-safe hash table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makehashtable.test"></a>`test` | `ClVal.hashtab_test` |  |
| <a name="fld-makehashtable.size"></a>`size` | `int` |  |
| <a name="fld-makehashtable.rehashsize"></a>`rehashSize` | `real` |  |
| <a name="fld-makehashtable.rehashsizeval"></a>`rehashSizeVal` | `ClVal.cl_val option` |  |
| <a name="fld-makehashtable.rehashthreshold"></a>`rehashThreshold` | `real` |  |

### <a name="val-test"></a>`test`

```sml
val test : ClVal.cl_hashtab -> ClVal.hashtab_test
```

`test ht` returns the equality predicate selector of `ht`.

### <a name="val-count"></a>`count`

```sml
val count : ClVal.cl_hashtab -> int
```

`count ht` returns the number of entries currently stored in `ht`.

### <a name="val-size"></a>`size`

```sml
val size : ClVal.cl_hashtab -> int
```

`size ht` returns the current bucket capacity of `ht`.

### <a name="val-rehashsize"></a>`rehashSize`

```sml
val rehashSize : ClVal.cl_hashtab -> real
```

`rehashSize ht` returns the rehash growth parameter of `ht`.

### <a name="val-rehashsizeval"></a>`rehashSizeVal`

```sml
val rehashSizeVal : ClVal.cl_hashtab -> ClVal.cl_val
```

`rehashSizeVal ht` returns the exact ANSI Common Lisp `:rehash-size`
value (integer `>= 1` or float `> 1.0`) stored for `ht`.

### <a name="val-rehashthreshold"></a>`rehashThreshold`

```sml
val rehashThreshold : ClVal.cl_hashtab -> real
```

`rehashThreshold ht` returns the load-factor threshold of `ht`.

### <a name="val-gethash"></a>`gethash`

```sml
val gethash : ClVal.cl_hashtab * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val * bool
```

`gethash (ht, key, defaultVal)` returns `(valueOrDefault, foundP)`.

### <a name="val-puthash"></a>`puthash`

```sml
val puthash : ClVal.cl_hashtab * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`puthash (ht, key, value)` inserts or updates `key` to `value`, returning `value`.

### <a name="val-remhash"></a>`remhash`

```sml
val remhash : ClVal.cl_hashtab * ClVal.cl_val -> bool
```

`remhash (ht, key)` removes `key` from `ht`, returning `true` iff it was present.

### <a name="val-clrhash"></a>`clrhash`

```sml
val clrhash : ClVal.cl_hashtab -> ClVal.cl_hashtab
```

`clrhash ht` removes all entries from `ht` and returns `ht`.

### <a name="val-maphash"></a>`maphash`

```sml
val maphash : (ClVal.cl_val * ClVal.cl_val -> unit) * ClVal.cl_hashtab -> unit
```

`maphash (f, ht)` invokes `f (key, value)` for each entry in `ht`.

### <a name="val-entries"></a>`entries`

```sml
val entries : ClVal.cl_hashtab -> (ClVal.cl_val * ClVal.cl_val) list
```

`entries ht` returns a snapshot list of all `(key, value)` pairs in `ht`.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_hashtab\_sig.sml; do not edit.</sub>
