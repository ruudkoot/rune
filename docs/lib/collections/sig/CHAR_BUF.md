# signature CHAR_BUF

[Collections](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **CHAR_BUF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/collections/char\_buf\_sig.sml](../../../../lib/collections/char_buf_sig.sml) |

## Synopsis

```sml
signature CHAR_BUF
structure CharBuf :> CHAR_BUF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CharBuf`](../str/CharBuf.md) | Growable mutable CharArray-backed string builder with optional capacity cap. | [lib/collections/char\_buf.sml](../../../../lib/collections/char_buf.sml) |

Growable mutable [`CharArray`](../../basis/str/CharArray.md)\-backed string builder with optional capacity cap.

## Interface

<pre>
signature CHAR_BUF =
sig
  type <a href="#type-t">t</a>
  exception <a href="#exn-capacityexceeded">CapacityExceeded</a>
  val <a href="#val-new">new</a> : int -&gt; t
  val <a href="#val-newbounded">newBounded</a> : {<a href="#fld-newbounded.initial">initial</a> : int, <a href="#fld-newbounded.maxlen">maxLen</a> : int} -&gt; t
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-sub">sub</a> : t * int -&gt; char
  val <a href="#val-ensure">ensure</a> : t * int -&gt; unit
  val <a href="#val-reserve">reserve</a> : t * int -&gt; unit
  val <a href="#val-pushchar">pushChar</a> : t * char -&gt; unit
  val <a href="#val-pushstring">pushString</a> : t * string -&gt; unit
  val <a href="#val-pushsubstring">pushSubstring</a> : t * Substring.substring -&gt; unit
  val <a href="#val-truncate">truncate</a> : t * int -&gt; unit
  val <a href="#val-clear">clear</a> : t -&gt; unit
  val <a href="#val-tostring">toString</a> : t -&gt; string
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

A mutable character buffer.

### <a name="exn-capacityexceeded"></a>`CapacityExceeded`

```sml
exception CapacityExceeded
```

Raised when an append would exceed a bounded buffer's `maxLen` or [`CharArray.maxLen`](../../basis/sig/MONO_ARRAY.md#val-maxlen).

### <a name="val-new"></a>`new`

```sml
val new : int -> t
```

`new initialCap` allocates an unbounded character buffer with initial capacity `initialCap`.

**Example** `let val b = CharBuf.new 16 in CharBuf.pushString (b, "hi"); CharBuf.pushChar (b, #"!"); CharBuf.toString b = "hi!" end`

### <a name="val-newbounded"></a>`newBounded`

```sml
val newBounded : {initial : int, maxLen : int} -> t
```

`newBounded {initial, maxLen}` allocates a buffer capped at `maxLen` characters.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxLen < 0` or `initial < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newbounded.initial"></a>`initial` | `int` |  |
| <a name="fld-newbounded.maxlen"></a>`maxLen` | `int` |  |

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length b` returns the number of characters currently buffered in `b`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty b` is `true` iff `length b = 0`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * int -> char
```

`sub (b, i)` returns the character at index `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= length b`.

### <a name="val-ensure"></a>`ensure`

```sml
val ensure : t * int -> unit
```

`ensure (b, minCap)` ensures total backing capacity is at least `minCap`.

**Raises** [`CapacityExceeded`](#exn-capacityexceeded) if `minCap` exceeds the buffer's limit.

### <a name="val-reserve"></a>`reserve`

```sml
val reserve : t * int -> unit
```

`reserve (b, extra)` ensures room for at least `extra` additional characters.

**Raises** [`CapacityExceeded`](#exn-capacityexceeded) if `length b + extra` exceeds the buffer's limit.

### <a name="val-pushchar"></a>`pushChar`

```sml
val pushChar : t * char -> unit
```

`pushChar (b, c)` appends character `c` to `b`.

**Raises** [`CapacityExceeded`](#exn-capacityexceeded) if the buffer's limit would be exceeded.

### <a name="val-pushstring"></a>`pushString`

```sml
val pushString : t * string -> unit
```

`pushString (b, s)` appends every character of `s` to `b`.

**Raises** [`CapacityExceeded`](#exn-capacityexceeded) if the buffer's limit would be exceeded.

### <a name="val-pushsubstring"></a>`pushSubstring`

```sml
val pushSubstring : t * Substring.substring -> unit
```

`pushSubstring (b, ss)` appends substring `ss` to `b`.

**Raises** [`CapacityExceeded`](#exn-capacityexceeded) if the buffer's limit would be exceeded.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : t * int -> unit
```

`truncate (b, n)` shrinks `length b` to `n` (clamped to `[0, length b]`).

### <a name="val-clear"></a>`clear`

```sml
val clear : t -> unit
```

`clear b` resets `length b` to `0` while keeping backing storage.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString b` extracts the buffered characters as an immutable `string`.

---

<sub>Generated by runedoc from lib/collections/char\_buf\_sig.sml; do not edit.</sub>
