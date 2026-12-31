# signature DYN_ARRAY

[Collections](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **DYN_ARRAY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/collections/dyn\_array\_sig.sml](../../../../lib/collections/dyn_array_sig.sml) |

## Synopsis

```sml
signature DYN_ARRAY
structure DynArray :> DYN_ARRAY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DynArray`](../str/DynArray.md) | Mutable dynamically resizing polymorphic arrays. | [lib/collections/dyn\_array.sml](../../../../lib/collections/dyn_array.sml) |

Mutable dynamically resizing polymorphic arrays.

The function that [`app`](#val-app), [`appi`](#val-appi), [`foldl`](#val-foldl), [`foldli`](#val-foldli), [`foldr`](#val-foldr) or [`peek`](#val-peek) calls
may change the array: the walk gives it every element as it is when it is
reached, leaves out those removed before, and does not reach an element
whose index is not below the length at the start.

## Interface

<pre>
signature DYN_ARRAY =
sig
  type 'a <a href="#type-t">t</a>
  val <a href="#val-new">new</a> : int * 'a -&gt; 'a t
  val <a href="#val-fromlist">fromList</a> : 'a list -&gt; 'a t
  val <a href="#val-fromvector">fromVector</a> : 'a vector -&gt; 'a t
  val <a href="#val-length">length</a> : 'a t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : 'a t -&gt; bool
  val <a href="#val-sub">sub</a> : 'a t * int -&gt; 'a
  val <a href="#val-update">update</a> : 'a t * int * 'a -&gt; unit
  val <a href="#val-push">push</a> : 'a t * 'a -&gt; unit
  val <a href="#val-pop">pop</a> : 'a t -&gt; 'a option
  val <a href="#val-ensure">ensure</a> : 'a t * int -&gt; unit
  val <a href="#val-truncate">truncate</a> : 'a t * int -&gt; unit
  val <a href="#val-clear">clear</a> : 'a t -&gt; unit
  val <a href="#val-tovector">toVector</a> : 'a t -&gt; 'a vector
  val <a href="#val-tolist">toList</a> : 'a t -&gt; 'a list
  val <a href="#val-app">app</a> : ('a -&gt; unit) -&gt; 'a t -&gt; unit
  val <a href="#val-appi">appi</a> : (int * 'a -&gt; unit) -&gt; 'a t -&gt; unit
  val <a href="#val-foldl">foldl</a> : ('a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a t -&gt; 'b
  val <a href="#val-foldli">foldli</a> : (int * 'a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a t -&gt; 'b
  val <a href="#val-foldr">foldr</a> : ('a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a t -&gt; 'b
  val <a href="#val-peek">peek</a> : ('a -&gt; bool) -&gt; 'a t -&gt; 'a option
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

A growable mutable array of `'a` elements.

### <a name="val-new"></a>`new`

```sml
val new : int * 'a -> 'a t
```

`new (initialCap, dummy)` allocates an empty growable array with initial capacity `initialCap`.

**Example** `let val a = DynArray.new (4, 0) in DynArray.push (a, 10); DynArray.sub (a, 0) = 10 end`

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : 'a list -> 'a t
```

`fromList xs` constructs a growable array initialized with the elements of `xs`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : 'a vector -> 'a t
```

`fromVector v` constructs a growable array initialized with the elements of `v`.

### <a name="val-length"></a>`length`

```sml
val length : 'a t -> int
```

`length a` returns the current number of elements in `a`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : 'a t -> bool
```

`isEmpty a` is `true` iff `length a = 0`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a t * int -> 'a
```

`sub (a, i)` returns element `i` of `a`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= length a`.

### <a name="val-update"></a>`update`

```sml
val update : 'a t * int * 'a -> unit
```

`update (a, i, x)` sets element `i` of `a` to `x`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= length a`.

### <a name="val-push"></a>`push`

```sml
val push : 'a t * 'a -> unit
```

`push (a, x)` appends `x` to the end of `a`, growing capacity geometrically if needed.

### <a name="val-pop"></a>`pop`

```sml
val pop : 'a t -> 'a option
```

`pop a` removes and returns the last element of `a`, or `NONE` if empty.

### <a name="val-ensure"></a>`ensure`

```sml
val ensure : 'a t * int -> unit
```

`ensure (a, minCap)` ensures backing capacity is at least `minCap`.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : 'a t * int -> unit
```

`truncate (a, n)` shrinks `length a` to `n` (clamped to `[0, length a]`).

### <a name="val-clear"></a>`clear`

```sml
val clear : 'a t -> unit
```

`clear a` resets `length a` to `0` while retaining backing capacity.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : 'a t -> 'a vector
```

`toVector a` copies the active elements `0 .. length a - 1` into an immutable vector.

### <a name="val-tolist"></a>`toList`

```sml
val toList : 'a t -> 'a list
```

`toList a` returns the active elements of `a` as a list in index order.

### <a name="val-app"></a>`app`

```sml
val app : ('a -> unit) -> 'a t -> unit
```

`app f a` applies `f` to every active element in index order.

### <a name="val-appi"></a>`appi`

```sml
val appi : (int * 'a -> unit) -> 'a t -> unit
```

`appi f a` applies `f (i, x)` to every active `(index, element)` pair in ascending order.

### <a name="val-foldl"></a>`foldl`

```sml
val foldl : ('a * 'b -> 'b) -> 'b -> 'a t -> 'b
```

`foldl f init a` folds `f` left-to-right over active elements of `a`.

### <a name="val-foldli"></a>`foldli`

```sml
val foldli : (int * 'a * 'b -> 'b) -> 'b -> 'a t -> 'b
```

`foldli f init a` folds `f` left-to-right over active `(index, element)` pairs of `a`.

### <a name="val-foldr"></a>`foldr`

```sml
val foldr : ('a * 'b -> 'b) -> 'b -> 'a t -> 'b
```

`foldr f init a` folds `f` right-to-left over active elements of `a`.

### <a name="val-peek"></a>`peek`

```sml
val peek : ('a -> bool) -> 'a t -> 'a option
```

`peek p a` returns the first active element of `a` satisfying `p`, or `NONE`.

---

<sub>Generated by runedoc from lib/collections/dyn\_array\_sig.sml; do not edit.</sub>
