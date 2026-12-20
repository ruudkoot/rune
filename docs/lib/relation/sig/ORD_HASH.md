# signature ORD_HASH

[Relation](../README.md) &rsaquo; Databases &rsaquo; **ORD_HASH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/relation/ord\_hash\_sig.sml](../../../../lib/relation/ord_hash_sig.sml) |

## Synopsis

```sml
signature ORD_HASH
structure OrdHash :> ORD_HASH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrdHash`](../str/OrdHash.md) | Canonical total ordering, deterministic 64-bit mixing hashes, and string formatting witnesses for relational keys, indexes, and sorts. | [lib/relation/ord\_hash.sml](../../../../lib/relation/ord_hash.sml) |

Canonical total ordering, deterministic 64-bit mixing hashes, and
string formatting witnesses for relational keys, indexes, and sorts.

## Contents

[Witness Type &amp; Exceptions](#witness-type--exceptions) &middot;
[Equality &amp; Built-In Witnesses](#equality--built-in-witnesses) &middot;
[Witness Combinators](#witness-combinators)

## Interface

<pre>
signature ORD_HASH =
sig
  type 'a <a href="#type-t">t</a> = {
    <a href="#fld-t.compare">compare</a> : 'a * 'a -&gt; order,
    <a href="#fld-t.hash">hash</a> : 'a -&gt; word,
    <a href="#fld-t.show">show</a> : 'a -&gt; string
  }
  exception <a href="#exn-nankey">NaNKey</a> of string
  val <a href="#val-equal">equal</a> : 'a t -&gt; 'a * 'a -&gt; bool
  val <a href="#val-unit">unit</a> : unit t
  val <a href="#val-bool">bool</a> : bool t
  val <a href="#val-int">int</a> : int t
  val <a href="#val-int64">int64</a> : Int64.int t
  val <a href="#val-word">word</a> : word t
  val <a href="#val-char">char</a> : char t
  val <a href="#val-string">string</a> : string t
  val <a href="#val-realtotal">realTotal</a> : real t
  val <a href="#val-realstrict">realStrict</a> : real t
  val <a href="#val-civildate">civilDate</a> : CivilDate.t t
  val <a href="#val-instant">instant</a> : DateTime.instant t
  val <a href="#val-rational">rational</a> : Rational.t t
  val <a href="#val-option">option</a> : 'a t -&gt; 'a option t
  val <a href="#val-list">list</a> : 'a t -&gt; 'a list t
  val <a href="#val-vector">vector</a> : 'a t -&gt; 'a vector t
  val <a href="#val-pair">pair</a> : 'a t * 'b t -&gt; ('a * 'b) t
  val <a href="#val-triple">triple</a> : 'a t * 'b t * 'c t -&gt; ('a * 'b * 'c) t
  val <a href="#val-contramap">contramap</a> : ('b -&gt; 'a) * ('b -&gt; string) -&gt; 'a t -&gt; 'b t
  val <a href="#val-desc">desc</a> : 'a t -&gt; 'a t
  val <a href="#val-chain">chain</a> : ('a * 'a -&gt; order) list -&gt; 'a * 'a -&gt; order
end
</pre>

## Witness Type &amp; Exceptions

### <a name="type-t"></a>`t`

```sml
type 'a t = {
  compare : 'a * 'a -> order,
  hash : 'a -> word,
  show : 'a -> string
}
```

Total ordering, congruent hash, and display witness for values of type `'a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.compare"></a>`compare` | `'a * 'a -> order` | Total strict weak order congruent with `hash`. |
| <a name="fld-t.hash"></a>`hash` | `'a -> word` | Deterministic hash satisfying `compare (x, y) = EQUAL => hash x = hash y`. |
| <a name="fld-t.show"></a>`show` | `'a -> string` | Human-readable formatting used in diagnostics and tables. |

### <a name="exn-nankey"></a>`NaNKey`

```sml
exception NaNKey of string
```

Raised by [`realStrict`](#val-realstrict) when comparing or hashing an IEEE-754 `NaN` key.

## Equality &amp; Built-In Witnesses

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a t -> 'a * 'a -> bool
```

`equal w (x, y)` is `true` iff `#compare w (x, y) = EQUAL`.

### <a name="val-unit"></a>`unit`

```sml
val unit : unit t
```

Witness for [`unit`](#val-unit).

### <a name="val-bool"></a>`bool`

```sml
val bool : bool t
```

Witness for [`bool`](#val-bool) (`false < true`).

### <a name="val-int"></a>`int`

```sml
val int : int t
```

Witness for 63-bit immediate [`int`](#val-int).

### <a name="val-int64"></a>`int64`

```sml
val int64 : Int64.int t
```

Witness for 64-bit signed [`Int64.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-word"></a>`word`

```sml
val word : word t
```

Witness for 63-bit [`word`](#val-word).

### <a name="val-char"></a>`char`

```sml
val char : char t
```

Witness for [`char`](#val-char).

### <a name="val-string"></a>`string`

```sml
val string : string t
```

Witness for [`string`](#val-string).

### <a name="val-realtotal"></a>`realTotal`

```sml
val realTotal : real t
```

Canonical IEEE-754 `totalOrder` witness for [`real`](../../basis/sig/REAL.md#val-fromint) (`-0.0 = +0.0`, `~inf < finite < +inf < NaN`, all `NaN` payloads equal).

### <a name="val-realstrict"></a>`realStrict`

```sml
val realStrict : real t
```

Strict witness for [`real`](../../basis/sig/REAL.md#val-fromint) that raises [`NaNKey`](#exn-nankey) on any `NaN` operand while unifying `-0.0 = +0.0`.

### <a name="val-civildate"></a>`civilDate`

```sml
val civilDate : CivilDate.t t
```

Witness for [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t) ordered chronologically by Rata Die.

### <a name="val-instant"></a>`instant`

```sml
val instant : DateTime.instant t
```

Witness for [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) ordered chronologically in UTC.

### <a name="val-rational"></a>`rational`

```sml
val rational : Rational.t t
```

Witness for exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t).

## Witness Combinators

### <a name="val-option"></a>`option`

```sml
val option : 'a t -> 'a option t
```

`option w` lifts `w` to `'a option` with `NONE < SOME x` and `NONE = NONE`.

### <a name="val-list"></a>`list`

```sml
val list : 'a t -> 'a list t
```

`list w` lifts `w` lexicographically to `'a list`.

### <a name="val-vector"></a>`vector`

```sml
val vector : 'a t -> 'a vector t
```

`vector w` lifts `w` lexicographically to `'a vector`.

### <a name="val-pair"></a>`pair`

```sml
val pair : 'a t * 'b t -> ('a * 'b) t
```

`pair (wa, wb)` builds a lexicographic witness over `'a * 'b`.

### <a name="val-triple"></a>`triple`

```sml
val triple : 'a t * 'b t * 'c t -> ('a * 'b * 'c) t
```

`triple (wa, wb, wc)` builds a lexicographic witness over `'a * 'b * 'c`.

### <a name="val-contramap"></a>`contramap`

```sml
val contramap : ('b -> 'a) * ('b -> string) -> 'a t -> 'b t
```

`contramap (f, show) w` pulls `w` back along projection `f`.

### <a name="val-desc"></a>`desc`

```sml
val desc : 'a t -> 'a t
```

`desc w` reverses the ordering of `w` while preserving its hash and printer.

### <a name="val-chain"></a>`chain`

```sml
val chain : ('a * 'a -> order) list -> 'a * 'a -> order
```

`chain cmps (x, y)` evaluates comparators `cmps` in order, returning the first non-`EQUAL` result.

---

<sub>Generated by runedoc from lib/relation/ord\_hash\_sig.sml; do not edit.</sub>
