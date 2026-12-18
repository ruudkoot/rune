# signature ORD_SET

[Collections](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **ORD_SET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 3 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/collections/ord\_set\_sig.sml](../../../../lib/collections/ord_set_sig.sml) |

## Synopsis

```sml
signature ORD_SET
structure IntSet :> ORD_SET where type item = int
functor OrdSetFn (...) :> ORD_SET
structure StringSet :> ORD_SET where type item = string
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IntSet`](../str/IntSet.md) | Ordered sets of `int` values. | [lib/collections/ord\_set.sml](../../../../lib/collections/ord_set.sml) |
| `OrdSetFn` | Persistent AVL ordered sets parameterized by a total element order. | [lib/collections/ord\_set.sml](../../../../lib/collections/ord_set.sml) |
| [`StringSet`](../str/StringSet.md) | Ordered sets of `string` values. | [lib/collections/ord\_set.sml](../../../../lib/collections/ord_set.sml) |

Persistent AVL ordered sets with deterministic ascending order and O(1) cardinality.

## Interface

<pre>
signature ORD_SET =
sig
  type <a href="#type-item">item</a>
  type <a href="#type-set">set</a>
  val <a href="#val-empty">empty</a> : set
  val <a href="#val-isempty">isEmpty</a> : set -&gt; bool
  val <a href="#val-singleton">singleton</a> : item -&gt; set
  val <a href="#val-add">add</a> : set * item -&gt; set
  val <a href="#val-member">member</a> : set * item -&gt; bool
  val <a href="#val-remove">remove</a> : set * item -&gt; set
  val <a href="#val-minview">minView</a> : set -&gt; (item * set) option
  val <a href="#val-maxview">maxView</a> : set -&gt; (item * set) option
  val <a href="#val-first">first</a> : set -&gt; item option
  val <a href="#val-last">last</a> : set -&gt; item option
  val <a href="#val-size">size</a> : set -&gt; int
  val <a href="#val-union">union</a> : set * set -&gt; set
  val <a href="#val-intersection">intersection</a> : set * set -&gt; set
  val <a href="#val-difference">difference</a> : set * set -&gt; set
  val <a href="#val-issubset">isSubset</a> : set * set -&gt; bool
  val <a href="#val-foldl">foldl</a> : (item * 'a -&gt; 'a) -&gt; 'a -&gt; set -&gt; 'a
  val <a href="#val-foldr">foldr</a> : (item * 'a -&gt; 'a) -&gt; 'a -&gt; set -&gt; 'a
  val <a href="#val-app">app</a> : (item -&gt; unit) -&gt; set -&gt; unit
  val <a href="#val-filter">filter</a> : (item -&gt; bool) -&gt; set -&gt; set
  val <a href="#val-tolist">toList</a> : set -&gt; item list
  val <a href="#val-fromlist">fromList</a> : item list -&gt; set
  val <a href="#val-equal">equal</a> : set * set -&gt; bool
  val <a href="#val-compare">compare</a> : set * set -&gt; order
  val <a href="#val-disjoint">disjoint</a> : set * set -&gt; bool
  val <a href="#val-exists">exists</a> : (item -&gt; bool) -&gt; set -&gt; bool
  val <a href="#val-all">all</a> : (item -&gt; bool) -&gt; set -&gt; bool
end
</pre>

### <a name="type-item"></a>`item`

```sml
type item
```

The element type stored in the set.

### <a name="type-set"></a>`set`

```sml
type set
```

An immutable finite set of [`item`](#type-item) values.

### <a name="val-empty"></a>`empty`

```sml
val empty : set
```

The empty set.

**Example** `StringSet.isEmpty StringSet.empty`

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : set -> bool
```

`isEmpty s` is `true` iff `s` has no elements.

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : item -> set
```

`singleton x` is the one-element set `{x}`.

### <a name="val-add"></a>`add`

```sml
val add : set * item -> set
```

`add (s, x)` returns `s` with `x` inserted.

**Example** `StringSet.member (StringSet.add (StringSet.empty, "x"), "x")`

### <a name="val-member"></a>`member`

```sml
val member : set * item -> bool
```

`member (s, x)` is `true` iff `x` belongs to `s`.

### <a name="val-remove"></a>`remove`

```sml
val remove : set * item -> set
```

`remove (s, x)` removes `x` from `s` (unchanged if absent).

### <a name="val-minview"></a>`minView`

```sml
val minView : set -> (item * set) option
```

`minView s` removes and returns the least element and remaining set, or `NONE`.

### <a name="val-maxview"></a>`maxView`

```sml
val maxView : set -> (item * set) option
```

`maxView s` removes and returns the greatest element and remaining set, or `NONE`.

### <a name="val-first"></a>`first`

```sml
val first : set -> item option
```

`first s` returns the least element of `s`, or `NONE` if empty.

### <a name="val-last"></a>`last`

```sml
val last : set -> item option
```

`last s` returns the greatest element of `s`, or `NONE` if empty.

### <a name="val-size"></a>`size`

```sml
val size : set -> int
```

`size s` returns the cardinality of `s` in O(1) time.

### <a name="val-union"></a>`union`

```sml
val union : set * set -> set
```

`union (s1, s2)` returns the set union of `s1` and `s2`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : set * set -> set
```

`intersection (s1, s2)` returns the set intersection of `s1` and `s2`.

### <a name="val-difference"></a>`difference`

```sml
val difference : set * set -> set
```

`difference (s1, s2)` returns elements of `s1` absent from `s2`.

### <a name="val-issubset"></a>`isSubset`

```sml
val isSubset : set * set -> bool
```

`isSubset (s1, s2)` is `true` iff every element of `s1` belongs to `s2`.

### <a name="val-foldl"></a>`foldl`

```sml
val foldl : (item * 'a -> 'a) -> 'a -> set -> 'a
```

`foldl f init s` folds `f` over elements in ascending order.

### <a name="val-foldr"></a>`foldr`

```sml
val foldr : (item * 'a -> 'a) -> 'a -> set -> 'a
```

`foldr f init s` folds `f` over elements in descending order.

### <a name="val-app"></a>`app`

```sml
val app : (item -> unit) -> set -> unit
```

`app f s` applies `f` to every element in ascending order.

### <a name="val-filter"></a>`filter`

```sml
val filter : (item -> bool) -> set -> set
```

`filter p s` retains elements of `s` satisfying `p`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : set -> item list
```

`toList s` returns all elements of `s` in ascending order.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : item list -> set
```

`fromList xs` builds a set containing all elements of `xs`.

### <a name="val-equal"></a>`equal`

```sml
val equal : set * set -> bool
```

`equal (s1, s2)` is `true` iff `s1` and `s2` contain the same elements.

### <a name="val-compare"></a>`compare`

```sml
val compare : set * set -> order
```

`compare (s1, s2)` compares `s1` and `s2` lexicographically in ascending element order.

### <a name="val-disjoint"></a>`disjoint`

```sml
val disjoint : set * set -> bool
```

`disjoint (s1, s2)` is `true` iff `s1` and `s2` have no elements in common.

### <a name="val-exists"></a>`exists`

```sml
val exists : (item -> bool) -> set -> bool
```

`exists p s` is `true` iff `p x` holds for at least one element `x` in `s`.

### <a name="val-all"></a>`all`

```sml
val all : (item -> bool) -> set -> bool
```

`all p s` is `true` iff `p x` holds for every element `x` in `s`.

---

<sub>Generated by runedoc from lib/collections/ord\_set\_sig.sml; do not edit.</sub>
