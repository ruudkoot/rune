# signature FD_SET

[Relation](../README.md) &rsaquo; Databases &rsaquo; **FD_SET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/relation/fd\_set\_sig.sml](../../../../lib/relation/fd_set_sig.sml) |

## Synopsis

```sml
signature FD_SET
structure FdSet :> FD_SET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FdSet`](../str/FdSet.md) | Functional dependency algebra: Armstrong axioms, O(\|F\| + \|U\|) Beeri-Bernstein attribute closure, canonical cover, Lucchesi-Osborn candidate-key synthesis, BCNF/3NF verification, and Darwen (1998) algebraic FD propagation. | [lib/relation/fd\_set.sml](../../../../lib/relation/fd_set.sml) |

Functional dependency algebra: Armstrong axioms, O(\|F\| + \|U\|) Beeri-Bernstein
attribute closure, canonical cover, Lucchesi-Osborn candidate-key synthesis,
BCNF/3NF verification, and Darwen (1998) algebraic FD propagation.

## Contents

[Types](#types) &middot;
[Attribute Sets](#attribute-sets) &middot;
[FD Construction &amp; Armstrong Inference](#fd-construction--armstrong-inference) &middot;
[Candidate Keys &amp; Normal Forms](#candidate-keys--normal-forms) &middot;
[Darwen (1998) Algebraic Propagation](#darwen-1998-algebraic-propagation) &middot;
[Empirical Row Verification](#empirical-row-verification)

## Interface

<pre>
signature FD_SET =
sig
  type <a href="#type-attr">attr</a> = string
  type <a href="#type-attr_set">attr_set</a>
  type <a href="#type-fd">fd</a> = {
    <a href="#fld-fd.lhs">lhs</a> : attr_set,
    <a href="#fld-fd.rhs">rhs</a> : attr_set
  }
  type <a href="#type-t">t</a>
  datatype <a href="#type-select_hint">select_hint</a> =
      <a href="#con-consteq">ConstEq</a> of attr
    | <a href="#con-attreq">AttrEq</a> of attr * attr
  val <a href="#val-maxexactprojectattrs">maxExactProjectAttrs</a> : int
  val <a href="#val-setempty">setEmpty</a> : attr_set
  val <a href="#val-setfromlist">setFromList</a> : attr list -&gt; attr_set
  val <a href="#val-settolist">setToList</a> : attr_set -&gt; attr list
  val <a href="#val-setmember">setMember</a> : attr_set * attr -&gt; bool
  val <a href="#val-setunion">setUnion</a> : attr_set * attr_set -&gt; attr_set
  val <a href="#val-setinter">setInter</a> : attr_set * attr_set -&gt; attr_set
  val <a href="#val-setdiff">setDiff</a> : attr_set * attr_set -&gt; attr_set
  val <a href="#val-setsubset">setSubset</a> : attr_set * attr_set -&gt; bool
  val <a href="#val-setequal">setEqual</a> : attr_set * attr_set -&gt; bool
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-fromlist">fromList</a> : fd list -&gt; t
  val <a href="#val-tolist">toList</a> : t -&gt; fd list
  val <a href="#val-fromkeys">fromKeys</a> : {<a href="#fld-fromkeys.universe">universe</a> : attr_set, <a href="#fld-fromkeys.keys">keys</a> : attr_set list} -&gt; t
  val <a href="#val-closure">closure</a> : t * attr_set -&gt; attr_set
  val <a href="#val-implies">implies</a> : t * fd -&gt; bool
  val <a href="#val-impliesall">impliesAll</a> : t * t -&gt; bool
  val <a href="#val-equivalent">equivalent</a> : t * t -&gt; bool
  val <a href="#val-canonicalcover">canonicalCover</a> : t -&gt; t
  val <a href="#val-issuperkey">isSuperkey</a> : {<a href="#fld-issuperkey.universe">universe</a> : attr_set, <a href="#fld-issuperkey.fds">fds</a> : t} * attr_set -&gt; bool
  val <a href="#val-candidatekeys">candidateKeys</a> : {<a href="#fld-candidatekeys.universe">universe</a> : attr_set, <a href="#fld-candidatekeys.fds">fds</a> : t, <a href="#fld-candidatekeys.maxkeys">maxKeys</a> : int} -&gt; attr_set list
  val <a href="#val-isbcnf">isBcnf</a> : {<a href="#fld-isbcnf.universe">universe</a> : attr_set, <a href="#fld-isbcnf.fds">fds</a> : t} -&gt; bool
  val <a href="#val-is3nf">is3nf</a> : {<a href="#fld-is3nf.universe">universe</a> : attr_set, <a href="#fld-is3nf.fds">fds</a> : t} -&gt; bool
  val <a href="#val-propagateselect">propagateSelect</a> : t * select_hint list -&gt; t
  val <a href="#val-propagateproject">propagateProject</a> : {<a href="#fld-propagateproject.universe">universe</a> : attr_set, <a href="#fld-propagateproject.keep">keep</a> : attr_set, <a href="#fld-propagateproject.fds">fds</a> : t} -&gt; t
  val <a href="#val-propagateextend">propagateExtend</a> : {<a href="#fld-propagateextend.fds">fds</a> : t, <a href="#fld-propagateextend.deps">deps</a> : attr_set, <a href="#fld-propagateextend.newattr">newAttr</a> : attr} -&gt; t
  val <a href="#val-propagaterename">propagateRename</a> : {<a href="#fld-propagaterename.fds">fds</a> : t, <a href="#fld-propagaterename.mapping">mapping</a> : (attr * attr) list} -&gt; t
  val <a href="#val-propagatejoin">propagateJoin</a> : {<a href="#fld-propagatejoin.left">left</a> : t, <a href="#fld-propagatejoin.right">right</a> : t, <a href="#fld-propagatejoin.eqpairs">eqPairs</a> : (attr * attr) list} -&gt; t
  val <a href="#val-propagateunion">propagateUnion</a> : {<a href="#fld-propagateunion.universe">universe</a> : attr_set, <a href="#fld-propagateunion.left">left</a> : t, <a href="#fld-propagateunion.right">right</a> : t} -&gt; t
  val <a href="#val-propagategroup">propagateGroup</a> : {<a href="#fld-propagategroup.universe">universe</a> : attr_set, <a href="#fld-propagategroup.by">by</a> : attr_set, <a href="#fld-propagategroup.aggs">aggs</a> : attr_set, <a href="#fld-propagategroup.fds">fds</a> : t} -&gt; t
  val <a href="#val-propagateleftjoin">propagateLeftJoin</a> : {<a href="#fld-propagateleftjoin.left">left</a> : t, <a href="#fld-propagateleftjoin.leftattrs">leftAttrs</a> : attr_set} -&gt; t
  val <a href="#val-verifyonrows">verifyOnRows</a> : {<a href="#fld-verifyonrows.fds">fds</a> : t, <a href="#fld-verifyonrows.get">get</a> : 'r * attr -&gt; string} -&gt; 'r list -&gt; (fd * 'r * 'r) option
end
</pre>

## Types

### <a name="type-attr"></a>`attr`

```sml
type attr = string
```

Attribute (column) name.

### <a name="type-attr_set"></a>`attr_set`

```sml
type attr_set
```

Canonical sorted, deduplicated set of attribute names.

### <a name="type-fd"></a>`fd`

```sml
type fd = {
  lhs : attr_set,
  rhs : attr_set
}
```

Single functional dependency `lhs -> rhs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fd.lhs"></a>`lhs` | `attr_set` | Determinant attribute set. |
| <a name="fld-fd.rhs"></a>`rhs` | `attr_set` | Dependent attribute set. |

### <a name="type-t"></a>`t`

```sml
type t
```

Canonical set of functional dependencies.

### <a name="type-select_hint"></a>`select_hint`

```sml
datatype select_hint =
    ConstEq of attr
  | AttrEq of attr * attr
```

Selection equality hint feeding Darwen FD strengthening during `select`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-consteq"></a>`ConstEq` | `attr` | `A = c` strengthens FDs with `{} -> {A}`. |
| <a name="con-attreq"></a>`AttrEq` | `attr * attr` | `A = B` strengthens FDs with `{A} -> {B}` and `{B} -> {A}`. |

### <a name="val-maxexactprojectattrs"></a>`maxExactProjectAttrs`

```sml
val maxExactProjectAttrs : int
```

Upper bound on schema width (`24`) for exact exponential projection cover before sound bounded fallback.

## Attribute Sets

### <a name="val-setempty"></a>`setEmpty`

```sml
val setEmpty : attr_set
```

[`setEmpty`](#val-setempty) is the empty attribute set.

### <a name="val-setfromlist"></a>`setFromList`

```sml
val setFromList : attr list -> attr_set
```

`setFromList xs` builds a canonical [`attr_set`](#type-attr_set) from attribute names `xs`.

### <a name="val-settolist"></a>`setToList`

```sml
val setToList : attr_set -> attr list
```

`setToList s` returns the attributes of `s` in sorted ascending order.

### <a name="val-setmember"></a>`setMember`

```sml
val setMember : attr_set * attr -> bool
```

`setMember (s, a)` is `true` iff `a` belongs to `s`.

### <a name="val-setunion"></a>`setUnion`

```sml
val setUnion : attr_set * attr_set -> attr_set
```

`setUnion (a, b)` is the union of `a` and `b`.

### <a name="val-setinter"></a>`setInter`

```sml
val setInter : attr_set * attr_set -> attr_set
```

`setInter (a, b)` is the intersection of `a` and `b`.

### <a name="val-setdiff"></a>`setDiff`

```sml
val setDiff : attr_set * attr_set -> attr_set
```

`setDiff (a, b)` is the set difference `a \ b`.

### <a name="val-setsubset"></a>`setSubset`

```sml
val setSubset : attr_set * attr_set -> bool
```

`setSubset (a, b)` is `true` iff every attribute in `a` is in `b`.

### <a name="val-setequal"></a>`setEqual`

```sml
val setEqual : attr_set * attr_set -> bool
```

`setEqual (a, b)` is `true` iff `a` and `b` contain the exact same attributes.

## FD Construction &amp; Armstrong Inference

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty FD set (only trivial reflexive dependencies hold).

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty fds` is `true` iff `fds` holds no non-trivial functional dependencies.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : fd list -> t
```

`fromList fds` canonicalizes `fds` by splitting trivial elements and merging duplicates.

### <a name="val-tolist"></a>`toList`

```sml
val toList : t -> fd list
```

`toList fds` lists the dependencies in `fds` in deterministic canonical order.

### <a name="val-fromkeys"></a>`fromKeys`

```sml
val fromKeys : {universe : attr_set, keys : attr_set list} -> t
```

`fromKeys {universe, keys}` builds the FD set stating each key `k` in `keys` determines `universe`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromkeys.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-fromkeys.keys"></a>`keys` | `attr_set list` |  |

### <a name="val-closure"></a>`closure`

```sml
val closure : t * attr_set -> attr_set
```

`closure (fds, xs)` computes the Armstrong attribute closure `xs^+` under `fds` in `O(|F| + |U|)` time.

### <a name="val-implies"></a>`implies`

```sml
val implies : t * fd -> bool
```

`implies (fds, fd)` is `true` iff `fds |= fd` (`#rhs fd` is a subset of `closure (fds, #lhs fd)`).

### <a name="val-impliesall"></a>`impliesAll`

```sml
val impliesAll : t * t -> bool
```

`impliesAll (f1, f2)` is `true` iff `f1` entails every dependency in `f2`.

### <a name="val-equivalent"></a>`equivalent`

```sml
val equivalent : t * t -> bool
```

`equivalent (f1, f2)` is `true` iff `f1` and `f2` have identical closures.

### <a name="val-canonicalcover"></a>`canonicalCover`

```sml
val canonicalCover : t -> t
```

`canonicalCover fds` computes a minimal equivalent cover free of extraneous attributes and redundant rules.

## Candidate Keys &amp; Normal Forms

### <a name="val-issuperkey"></a>`isSuperkey`

```sml
val isSuperkey : {universe : attr_set, fds : t} * attr_set -> bool
```

`isSuperkey ({universe, fds}, xs)` is `true` iff `universe` is a subset of `closure (fds, xs)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issuperkey.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-issuperkey.fds"></a>`fds` | `t` |  |

### <a name="val-candidatekeys"></a>`candidateKeys`

```sml
val candidateKeys : {universe : attr_set, fds : t, maxKeys : int} -> attr_set list
```

`candidateKeys {universe, fds, maxKeys}` synthesizes up to `maxKeys` minimal candidate keys via Lucchesi-Osborn search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-candidatekeys.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-candidatekeys.fds"></a>`fds` | `t` |  |
| <a name="fld-candidatekeys.maxkeys"></a>`maxKeys` | `int` |  |

### <a name="val-isbcnf"></a>`isBcnf`

```sml
val isBcnf : {universe : attr_set, fds : t} -> bool
```

`isBcnf {universe, fds}` is `true` iff every non-trivial FD in `fds` has a superkey determinant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isbcnf.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-isbcnf.fds"></a>`fds` | `t` |  |

### <a name="val-is3nf"></a>`is3nf`

```sml
val is3nf : {universe : attr_set, fds : t} -> bool
```

`is3nf {universe, fds}` is `true` iff every non-trivial FD has either a superkey determinant or prime dependents.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-is3nf.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-is3nf.fds"></a>`fds` | `t` |  |

## Darwen (1998) Algebraic Propagation

### <a name="val-propagateselect"></a>`propagateSelect`

```sml
val propagateSelect : t * select_hint list -> t
```

`propagateSelect (fds, hints)` strengthens `fds` with constant and attribute equality hints from a filter predicate.

### <a name="val-propagateproject"></a>`propagateProject`

```sml
val propagateProject : {universe : attr_set, keep : attr_set, fds : t} -> t
```

`propagateProject {universe, keep, fds}` computes the sound projected FD cover `fds^+[keep]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagateproject.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-propagateproject.keep"></a>`keep` | `attr_set` |  |
| <a name="fld-propagateproject.fds"></a>`fds` | `t` |  |

### <a name="val-propagateextend"></a>`propagateExtend`

```sml
val propagateExtend : {fds : t, deps : attr_set, newAttr : attr} -> t
```

`propagateExtend {fds, deps, newAttr}` extends `fds` with `deps -> {newAttr}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagateextend.fds"></a>`fds` | `t` |  |
| <a name="fld-propagateextend.deps"></a>`deps` | `attr_set` |  |
| <a name="fld-propagateextend.newattr"></a>`newAttr` | `attr` |  |

### <a name="val-propagaterename"></a>`propagateRename`

```sml
val propagateRename : {fds : t, mapping : (attr * attr) list} -> t
```

`propagateRename {fds, mapping}` applies bijective attribute renamings `mapping` across `fds`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagaterename.fds"></a>`fds` | `t` |  |
| <a name="fld-propagaterename.mapping"></a>`mapping` | `(attr * attr) list` |  |

### <a name="val-propagatejoin"></a>`propagateJoin`

```sml
val propagateJoin : {left : t, right : t, eqPairs : (attr * attr) list} -> t
```

`propagateJoin {left, right, eqPairs}` combines `left` and `right` FDs plus equijoin equivalences `eqPairs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagatejoin.left"></a>`left` | `t` |  |
| <a name="fld-propagatejoin.right"></a>`right` | `t` |  |
| <a name="fld-propagatejoin.eqpairs"></a>`eqPairs` | `(attr * attr) list` |  |

### <a name="val-propagateunion"></a>`propagateUnion`

```sml
val propagateUnion : {universe : attr_set, left : t, right : t} -> t
```

`propagateUnion {universe, left, right}` returns the unconditionally sound FD set surviving set union ([`empty`](#val-empty)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagateunion.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-propagateunion.left"></a>`left` | `t` |  |
| <a name="fld-propagateunion.right"></a>`right` | `t` |  |

### <a name="val-propagategroup"></a>`propagateGroup`

```sml
val propagateGroup : {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} -> t
```

`propagateGroup {universe, by, aggs, fds}` projects `fds` onto `by` and adds `by -> aggs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagategroup.universe"></a>`universe` | `attr_set` |  |
| <a name="fld-propagategroup.by"></a>`by` | `attr_set` |  |
| <a name="fld-propagategroup.aggs"></a>`aggs` | `attr_set` |  |
| <a name="fld-propagategroup.fds"></a>`fds` | `t` |  |

### <a name="val-propagateleftjoin"></a>`propagateLeftJoin`

```sml
val propagateLeftJoin : {left : t, leftAttrs : attr_set} -> t
```

`propagateLeftJoin {left, leftAttrs}` returns the sound FDs preserved on the left side of a left outer join.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propagateleftjoin.left"></a>`left` | `t` |  |
| <a name="fld-propagateleftjoin.leftattrs"></a>`leftAttrs` | `attr_set` |  |

## Empirical Row Verification

### <a name="val-verifyonrows"></a>`verifyOnRows`

```sml
val verifyOnRows : {fds : t, get : 'r * attr -> string} -> 'r list -> (fd * 'r * 'r) option
```

`verifyOnRows {fds, get} rows` checks every FD in `fds` against `rows`, returning `SOME (fd, r1, r2)` for the first violating pair or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyonrows.fds"></a>`fds` | `t` |  |
| <a name="fld-verifyonrows.get"></a>`get` | `'r * attr -> string` |  |

---

<sub>Generated by runedoc from lib/relation/fd\_set\_sig.sml; do not edit.</sub>
