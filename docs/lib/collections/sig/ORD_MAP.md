# signature ORD_MAP

[Collections](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **ORD_MAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 3 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/collections/ord\_map\_sig.sml](../../../../lib/collections/ord_map_sig.sml) |

## Synopsis

```sml
signature ORD_MAP
structure IntMap :> ORD_MAP where type key = int
functor OrdMapFn (...) :> ORD_MAP
structure StringMap :> ORD_MAP where type key = string
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IntMap`](../str/IntMap.md) | Ordered maps keyed by `int`. | [lib/collections/ord\_map.sml](../../../../lib/collections/ord_map.sml) |
| `OrdMapFn` | Persistent AVL ordered maps parameterized by a total key order. | [lib/collections/ord\_map.sml](../../../../lib/collections/ord_map.sml) |
| [`StringMap`](../str/StringMap.md) | Ordered maps keyed by `string`. | [lib/collections/ord\_map.sml](../../../../lib/collections/ord_map.sml) |

Persistent AVL ordered maps with deterministic ascending key order and O(1) size.

## Interface

<pre>
signature ORD_MAP =
sig
  type <a href="#type-key">key</a>
  type 'a <a href="#type-map">map</a>
  exception <a href="#exn-notfound">NotFound</a>
  val <a href="#val-empty">empty</a> : 'a map
  val <a href="#val-isempty">isEmpty</a> : 'a map -&gt; bool
  val <a href="#val-singleton">singleton</a> : key * 'a -&gt; 'a map
  val <a href="#val-insert">insert</a> : 'a map * key * 'a -&gt; 'a map
  val <a href="#val-insertwith">insertWith</a> : ('a * 'a -&gt; 'a) -&gt; 'a map * key * 'a -&gt; 'a map
  val <a href="#val-insertifabsent">insertIfAbsent</a> : 'a map * key * 'a -&gt; 'a map
  val <a href="#val-find">find</a> : 'a map * key -&gt; 'a option
  val <a href="#val-lookup">lookup</a> : 'a map * key -&gt; 'a
  val <a href="#val-member">member</a> : 'a map * key -&gt; bool
  val <a href="#val-remove">remove</a> : 'a map * key -&gt; 'a map
  val <a href="#val-minview">minView</a> : 'a map -&gt; ((key * 'a) * 'a map) option
  val <a href="#val-maxview">maxView</a> : 'a map -&gt; ((key * 'a) * 'a map) option
  val <a href="#val-firsti">firsti</a> : 'a map -&gt; (key * 'a) option
  val <a href="#val-lasti">lasti</a> : 'a map -&gt; (key * 'a) option
  val <a href="#val-firstnot">firstNot</a> : (key -&gt; bool) -&gt; 'a map -&gt; key option
  val <a href="#val-lastwhere">lastWhere</a> : (key -&gt; bool) -&gt; 'a map -&gt; key option
  val <a href="#val-size">size</a> : 'a map -&gt; int
  val <a href="#val-values">values</a> : 'a map -&gt; 'a list
  val <a href="#val-tolist">toList</a> : 'a map -&gt; (key * 'a) list
  val <a href="#val-keys">keys</a> : 'a map -&gt; key list
  val <a href="#val-foldl">foldl</a> : ('a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a map -&gt; 'b
  val <a href="#val-foldli">foldli</a> : (key * 'a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a map -&gt; 'b
  val <a href="#val-foldr">foldr</a> : ('a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a map -&gt; 'b
  val <a href="#val-foldri">foldri</a> : (key * 'a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a map -&gt; 'b
  val <a href="#val-foldrange">foldRange</a> : (key * 'a * 'b -&gt; 'b) -&gt; 'b -&gt; key * key -&gt; 'a map -&gt; 'b
  val <a href="#val-app">app</a> : ('a -&gt; unit) -&gt; 'a map -&gt; unit
  val <a href="#val-appi">appi</a> : (key * 'a -&gt; unit) -&gt; 'a map -&gt; unit
  val <a href="#val-map">map</a> : ('a -&gt; 'b) -&gt; 'a map -&gt; 'b map
  val <a href="#val-mapi">mapi</a> : (key * 'a -&gt; 'b) -&gt; 'a map -&gt; 'b map
  val <a href="#val-mapkeep">mapKeep</a> : (unit -&gt; word) -&gt; ('a -&gt; 'a) -&gt; 'a map -&gt; 'a map
  val <a href="#val-filter">filter</a> : ('a -&gt; bool) -&gt; 'a map -&gt; 'a map
  val <a href="#val-filteri">filteri</a> : (key * 'a -&gt; bool) -&gt; 'a map -&gt; 'a map
  val <a href="#val-unionwith">unionWith</a> : ('a * 'a -&gt; 'a) -&gt; 'a map * 'a map -&gt; 'a map
  val <a href="#val-interwith">interWith</a> : ('a * 'b -&gt; 'c) -&gt; 'a map * 'b map -&gt; 'c map
  val <a href="#val-diff">diff</a> : 'a map * 'b map -&gt; 'a map
  val <a href="#val-fromlist">fromList</a> : (key * 'a) list -&gt; 'a map
  val <a href="#val-equal">equal</a> : ('a * 'a -&gt; bool) -&gt; 'a map * 'a map -&gt; bool
  val <a href="#val-collate">collate</a> : ('a * 'a -&gt; order) -&gt; 'a map * 'a map -&gt; order
  val <a href="#val-exists">exists</a> : ('a -&gt; bool) -&gt; 'a map -&gt; bool
  val <a href="#val-all">all</a> : ('a -&gt; bool) -&gt; 'a map -&gt; bool
end
</pre>

### <a name="type-key"></a>`key`

```sml
type key
```

The map's key type.

### <a name="type-map"></a>`map`

```sml
type 'a map
```

An immutable finite map from [`key`](#type-key) to `'a`.

### <a name="exn-notfound"></a>`NotFound`

```sml
exception NotFound
```

Raised by [`lookup`](#val-lookup) when a key is absent.

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a map
```

The empty map.

**Example** `StringMap.isEmpty StringMap.empty`

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : 'a map -> bool
```

`isEmpty m` is `true` iff `m` holds no bindings.

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : key * 'a -> 'a map
```

`singleton (k, v)` is the one-entry map binding `k` to `v`.

**Example** `StringMap.size (StringMap.singleton ("a", 1)) = 1`

### <a name="val-insert"></a>`insert`

```sml
val insert : 'a map * key * 'a -> 'a map
```

`insert (m, k, v)` binds `k` to `v` in `m`, replacing any prior binding.

**Example** `StringMap.find (StringMap.insert (StringMap.empty, "a", 2), "a") = SOME 2`

### <a name="val-insertwith"></a>`insertWith`

```sml
val insertWith : ('a * 'a -> 'a) -> 'a map * key * 'a -> 'a map
```

`insertWith f (m, k, v)` binds `k` to `v` if absent, or `f (old, v)` if already bound.

### <a name="val-insertifabsent"></a>`insertIfAbsent`

```sml
val insertIfAbsent : 'a map * key * 'a -> 'a map
```

`insertIfAbsent (m, k, v)` inserts `(k, v)` only when `k` is not yet in `m`.

### <a name="val-find"></a>`find`

```sml
val find : 'a map * key -> 'a option
```

`find (m, k)` returns `SOME v` if `k` is bound to `v` in `m`, or `NONE`.

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : 'a map * key -> 'a
```

`lookup (m, k)` returns the value bound to `k` in `m`.

**Raises** [`NotFound`](#exn-notfound) if `k` is absent.

### <a name="val-member"></a>`member`

```sml
val member : 'a map * key -> bool
```

`member (m, k)` is `true` iff `k` is bound in `m`.

### <a name="val-remove"></a>`remove`

```sml
val remove : 'a map * key -> 'a map
```

`remove (m, k)` deletes `k` from `m` (returning `m` unchanged if absent).

### <a name="val-minview"></a>`minView`

```sml
val minView : 'a map -> ((key * 'a) * 'a map) option
```

`minView m` removes and returns the least key-value binding and remaining map, or `NONE`.

### <a name="val-maxview"></a>`maxView`

```sml
val maxView : 'a map -> ((key * 'a) * 'a map) option
```

`maxView m` removes and returns the greatest key-value binding and remaining map, or `NONE`.

### <a name="val-firsti"></a>`firsti`

```sml
val firsti : 'a map -> (key * 'a) option
```

`firsti m` returns the least key-value binding of `m`, or `NONE` if empty.

### <a name="val-lasti"></a>`lasti`

```sml
val lasti : 'a map -> (key * 'a) option
```

`lasti m` returns the greatest key-value binding of `m`, or `NONE` if empty.

### <a name="val-firstnot"></a>`firstNot`

```sml
val firstNot : (key -> bool) -> 'a map -> key option
```

`firstNot p m` finds the least key where monotonic predicate `p` is `false` in O(log n).

### <a name="val-lastwhere"></a>`lastWhere`

```sml
val lastWhere : (key -> bool) -> 'a map -> key option
```

`lastWhere p m` finds the greatest key where monotonic predicate `p` is `true` in O(log n).

### <a name="val-size"></a>`size`

```sml
val size : 'a map -> int
```

`size m` returns the number of bindings in `m` in O(1) time.

### <a name="val-values"></a>`values`

```sml
val values : 'a map -> 'a list
```

`values m` returns all bound values in ascending key order.

### <a name="val-tolist"></a>`toList`

```sml
val toList : 'a map -> (key * 'a) list
```

`toList m` returns all `(key, value)` bindings in ascending key order.

### <a name="val-keys"></a>`keys`

```sml
val keys : 'a map -> key list
```

`keys m` returns all keys in ascending order.

### <a name="val-foldl"></a>`foldl`

```sml
val foldl : ('a * 'b -> 'b) -> 'b -> 'a map -> 'b
```

`foldl f init m` folds `f` over values from least to greatest key.

### <a name="val-foldli"></a>`foldli`

```sml
val foldli : (key * 'a * 'b -> 'b) -> 'b -> 'a map -> 'b
```

`foldli f init m` folds `f` over `(key, value)` pairs in ascending key order.

### <a name="val-foldr"></a>`foldr`

```sml
val foldr : ('a * 'b -> 'b) -> 'b -> 'a map -> 'b
```

`foldr f init m` folds `f` over values from greatest to least key.

### <a name="val-foldri"></a>`foldri`

```sml
val foldri : (key * 'a * 'b -> 'b) -> 'b -> 'a map -> 'b
```

`foldri f init m` folds `f` over `(key, value)` pairs in descending key order.

### <a name="val-foldrange"></a>`foldRange`

```sml
val foldRange : (key * 'a * 'b -> 'b) -> 'b -> key * key -> 'a map -> 'b
```

`foldRange f init (lo, hi) m` folds ascending over keys satisfying `lo <= k < hi`.

### <a name="val-app"></a>`app`

```sml
val app : ('a -> unit) -> 'a map -> unit
```

`app f m` applies `f` to every value in ascending key order.

### <a name="val-appi"></a>`appi`

```sml
val appi : (key * 'a -> unit) -> 'a map -> unit
```

`appi f m` applies `f` to every `(key, value)` pair in ascending key order.

### <a name="val-map"></a>`map`

```sml
val map : ('a -> 'b) -> 'a map -> 'b map
```

`map f m` replaces each bound value `v` with `f v`.

### <a name="val-mapi"></a>`mapi`

```sml
val mapi : (key * 'a -> 'b) -> 'a map -> 'b map
```

`mapi f m` replaces each bound value `v` at `k` with `f (k, v)`.

### <a name="val-mapkeep"></a>`mapKeep`

```sml
val mapKeep : (unit -> word) -> ('a -> 'a) -> 'a map -> 'a map
```

`mapKeep changes f m` maps `f` over `m`, reusing untouched subtrees when `changes ()` is unchanged.

### <a name="val-filter"></a>`filter`

```sml
val filter : ('a -> bool) -> 'a map -> 'a map
```

`filter p m` retains bindings whose values satisfy `p`.

### <a name="val-filteri"></a>`filteri`

```sml
val filteri : (key * 'a -> bool) -> 'a map -> 'a map
```

`filteri p m` retains bindings whose `(key, value)` pairs satisfy `p`.

### <a name="val-unionwith"></a>`unionWith`

```sml
val unionWith : ('a * 'a -> 'a) -> 'a map * 'a map -> 'a map
```

`unionWith f (m1, m2)` merges `m1` and `m2`, combining colliding values with `f (v1, v2)`.

### <a name="val-interwith"></a>`interWith`

```sml
val interWith : ('a * 'b -> 'c) -> 'a map * 'b map -> 'c map
```

`interWith f (m1, m2)` intersects keys of `m1` and `m2`, combining values with `f (v1, v2)`.

### <a name="val-diff"></a>`diff`

```sml
val diff : 'a map * 'b map -> 'a map
```

`diff (m1, m2)` removes from `m1` every key present in `m2`.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : (key * 'a) list -> 'a map
```

`fromList kvs` builds a map from `kvs` with later duplicate keys overriding earlier ones.

### <a name="val-equal"></a>`equal`

```sml
val equal : ('a * 'a -> bool) -> 'a map * 'a map -> bool
```

`equal eqV (m1, m2)` is `true` iff `m1` and `m2` have the same keys and `eqV` holds on every pair of bound values.

### <a name="val-collate"></a>`collate`

```sml
val collate : ('a * 'a -> order) -> 'a map * 'a map -> order
```

`collate cmpV (m1, m2)` compares `m1` and `m2` lexicographically in ascending key order using `cmpV` on values.

### <a name="val-exists"></a>`exists`

```sml
val exists : ('a -> bool) -> 'a map -> bool
```

`exists p m` is `true` iff `p v` holds for at least one bound value `v` in `m`.

### <a name="val-all"></a>`all`

```sml
val all : ('a -> bool) -> 'a map -> bool
```

`all p m` is `true` iff `p v` holds for every bound value `v` in `m`.

---

<sub>Generated by runedoc from lib/collections/ord\_map\_sig.sml; do not edit.</sub>
