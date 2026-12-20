# signature SCM_SCOPES

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_SCOPES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/expand/scm\_scopes\_sig.sml](../../../../../lib/language/scheme/expand/scm_scopes_sig.sml) |

## Synopsis

```sml
signature SCM_SCOPES
structure ScmScopes :> SCM_SCOPES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmScopes`](../str/ScmScopes.md) |  | [lib/language/scheme/expand/scm\_scopes.sml](../../../../../lib/language/scheme/expand/scm_scopes.sml) |

Canonical scope sets for Flatt sets-of-scopes hygiene
(docs/plans/language/scheme.md, D5 and M5).

Represents a set of integer scope identifiers as a canonical strictly
increasing `int vector` with deterministic comparison, symmetric-difference
flipping, subset testing, and lossless serialization for `ScmIface`.

## Contents

[Types and generators](#types-and-generators) &middot;
[Construction and set operations](#construction-and-set-operations) &middot;
[Queries, ordering, and serialization](#queries-ordering-and-serialization)

## Interface

<pre>
signature SCM_SCOPES =
sig
  type <a href="#type-scope">scope</a> = int
  type <a href="#type-t">t</a>
  type <a href="#type-gen">gen</a>
  val <a href="#val-newgen">newGen</a> : scope -&gt; gen
  val <a href="#val-fresh">fresh</a> : gen -&gt; scope
  val <a href="#val-peeknext">peekNext</a> : gen -&gt; scope
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-singleton">singleton</a> : scope -&gt; t
  val <a href="#val-add">add</a> : t * scope -&gt; t
  val <a href="#val-remove">remove</a> : t * scope -&gt; t
  val <a href="#val-flip">flip</a> : t * scope -&gt; t
  val <a href="#val-union">union</a> : t * t -&gt; t
  val <a href="#val-symdiff">symDiff</a> : t * t -&gt; t
  val <a href="#val-subtract">subtract</a> : t * t -&gt; t
  val <a href="#val-member">member</a> : t * scope -&gt; bool
  val <a href="#val-issubset">isSubset</a> : t * t -&gt; bool
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-size">size</a> : t -&gt; int
  val <a href="#val-tolist">toList</a> : t -&gt; scope list
  val <a href="#val-fromlist">fromList</a> : scope list -&gt; t
  val <a href="#val-tovector">toVector</a> : t -&gt; scope vector
  val <a href="#val-fromvector">fromVector</a> : scope vector -&gt; t
  val <a href="#val-shift">shift</a> : t * int -&gt; t
  val <a href="#val-maxscope">maxScope</a> : t -&gt; scope option
  val <a href="#val-hash">hash</a> : t -&gt; word
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-encode">encode</a> : t -&gt; string
  val <a href="#val-decode">decode</a> : string -&gt; t option
end
</pre>

## Types and generators

### <a name="type-scope"></a>`scope`

```sml
type scope = int
```

Individual non-negative integer scope identifier.

### <a name="type-t"></a>`t`

```sml
type t
```

Canonical immutable set of scope identifiers stored in ascending order.

### <a name="type-gen"></a>`gen`

```sml
type gen
```

Deterministic monotonic generator for allocating fresh scope identifiers.

### <a name="val-newgen"></a>`newGen`

```sml
val newGen : scope -> gen
```

`newGen start` creates a scope generator beginning at identifier `start`.

### <a name="val-fresh"></a>`fresh`

```sml
val fresh : gen -> scope
```

`fresh g` allocates and returns the next distinct scope identifier from `g`.

### <a name="val-peeknext"></a>`peekNext`

```sml
val peekNext : gen -> scope
```

`peekNext g` returns the next scope identifier `g` will allocate without advancing it.

## Construction and set operations

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty scope set.

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : scope -> t
```

`singleton s` returns the scope set containing only `s`.

### <a name="val-add"></a>`add`

```sml
val add : t * scope -> t
```

`add (ss, s)` returns the scope set `ss` with scope `s` inserted.

### <a name="val-remove"></a>`remove`

```sml
val remove : t * scope -> t
```

`remove (ss, s)` returns the scope set `ss` with scope `s` removed.

### <a name="val-flip"></a>`flip`

```sml
val flip : t * scope -> t
```

`flip (ss, s)` toggles membership of `s` in `ss` (symmetric difference).

### <a name="val-union"></a>`union`

```sml
val union : t * t -> t
```

`union (a, b)` returns the union of scope sets `a` and `b`.

### <a name="val-symdiff"></a>`symDiff`

```sml
val symDiff : t * t -> t
```

`symDiff (a, b)` returns the symmetric difference of scope sets `a` and `b`.

### <a name="val-subtract"></a>`subtract`

```sml
val subtract : t * t -> t
```

`subtract (a, b)` returns `a` with every scope in `b` removed.

## Queries, ordering, and serialization

### <a name="val-member"></a>`member`

```sml
val member : t * scope -> bool
```

`member (ss, s)` returns `true` iff scope `s` belongs to `ss`.

### <a name="val-issubset"></a>`isSubset`

```sml
val isSubset : t * t -> bool
```

`isSubset (a, b)` returns `true` iff every scope in `a` is also in `b`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (a, b)` returns `true` iff `a` and `b` contain the exact same scopes.

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` defines a deterministic total order on scope sets.

### <a name="val-size"></a>`size`

```sml
val size : t -> int
```

`size ss` returns the number of scopes in `ss`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : t -> scope list
```

`toList ss` returns the scopes of `ss` in ascending order.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : scope list -> t
```

`fromList xs` constructs a canonical scope set from arbitrary list `xs`.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : t -> scope vector
```

`toVector ss` returns the canonical sorted `scope vector` backing `ss`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : scope vector -> t
```

`fromVector v` constructs a canonical scope set from vector `v`.

### <a name="val-shift"></a>`shift`

```sml
val shift : t * int -> t
```

`shift (ss, delta)` adds `delta` to every scope identifier in `ss`.

### <a name="val-maxscope"></a>`maxScope`

```sml
val maxScope : t -> scope option
```

`maxScope ss` returns `SOME s` for the greatest scope in `ss`, or `NONE` if empty.

### <a name="val-hash"></a>`hash`

```sml
val hash : t -> word
```

`hash ss` computes a deterministic hash word for `ss`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString ss` formats `ss` as `"{s1,s2,...}"` for diagnostics.

### <a name="val-encode"></a>`encode`

```sml
val encode : t -> string
```

`encode ss` serializes `ss` deterministically for `ScmIface`.

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> t option
```

`decode s` deserializes a scope set encoded by [`encode`](#val-encode), returning `NONE` if malformed.

---

<sub>Generated by runedoc from lib/language/scheme/expand/scm\_scopes\_sig.sml; do not edit.</sub>
