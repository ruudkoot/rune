# signature AFFINE_RELATION

[Finite-domain constraint solver](../README.md) &rsaquo; Logic and solvers &rsaquo; **AFFINE_RELATION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/fd/affine\_relation\_sig.sml](../../../../lib/fd/affine_relation_sig.sml) |

## Synopsis

```sml
signature AFFINE_RELATION
structure AffineRelation :> AFFINE_RELATION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AffineRelation`](../str/AffineRelation.md) |  | [lib/fd/affine\_relation.sml](../../../../lib/fd/affine_relation.sml) |

Immutable weighted union-find for exact [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) affine equivalences.

Maintains cycle-free canonical variable relations `x = coeff * y + offset`
for CP and CP-SAT presolve substitution.

**Equivalents** Google OR-Tools v10.0 `ortools/util/affine_relation.h`
([`AffineRelation`](../str/AffineRelation.md)).

## Interface

<pre>
signature AFFINE_RELATION =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-relation">relation</a> = {
    <a href="#fld-relation.representative">representative</a> : int,
    <a href="#fld-relation.coeff">coeff</a> : IntInf.int,
    <a href="#fld-relation.offset">offset</a> : IntInf.int
  }
  datatype <a href="#type-try_result">try_result</a> =
      <a href="#con-added">Added</a> of t
    | <a href="#con-alreadyimplied">AlreadyImplied</a>
    | <a href="#con-conflicting">Conflicting</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-numrelations">numRelations</a> : t -&gt; int
  val <a href="#val-tryadd">tryAdd</a> : int * int * IntInf.int * IntInf.int -&gt; t -&gt; try_result
  val <a href="#val-get">get</a> : int * t -&gt; relation
  val <a href="#val-classsize">classSize</a> : int * t -&gt; int
  val <a href="#val-ignorefromclasssize">ignoreFromClassSize</a> : int * t -&gt; t
  val <a href="#val-allrelations">allRelations</a> : t -&gt; (int * relation) list
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable set of exact affine equivalences over 0-based variable indices.

### <a name="type-relation"></a>`relation`

```sml
type relation = {
  representative : int,
  coeff : IntInf.int,
  offset : IntInf.int
}
```

Canonical representation of `x = coeff * representative + offset` (`coeff <> 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relation.representative"></a>`representative` | `int` | Canonical root variable index (`>= 0`). |
| <a name="fld-relation.coeff"></a>`coeff` | `IntInf.int` | Exact non-zero multiplicative scale factor. |
| <a name="fld-relation.offset"></a>`offset` | `IntInf.int` | Exact additive offset. |

### <a name="type-try_result"></a>`try_result`

```sml
datatype try_result =
    Added of t
  | AlreadyImplied
  | Conflicting
```

Outcome of attempting to assert `x = coeff * y + offset`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-added"></a>`Added` | `t` | New equivalence recorded consistently. |
| <a name="con-alreadyimplied"></a>`AlreadyImplied` |  | Equivalence was already implied by existing relations. |
| <a name="con-conflicting"></a>`Conflicting` |  | Equivalence contradicts or cannot merge with existing relations. |

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty affine relation store with zero equivalences.

### <a name="val-numrelations"></a>`numRelations`

```sml
val numRelations : t -> int
```

`numRelations rel` returns the number of non-trivial variable equivalences stored in `rel`.

### <a name="val-tryadd"></a>`tryAdd`

```sml
val tryAdd : int * int * IntInf.int * IntInf.int -> t -> try_result
```

`tryAdd (x, y, coeff, offset) rel` asserts `x = coeff * y + offset` (`coeff <> 0`).

Prefers keeping smaller or designated canonical representatives and rejects
non-divisible fractional merges cleanly without mutating `rel`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `x < 0`, `y < 0`, or `coeff = 0`.

### <a name="val-get"></a>`get`

```sml
val get : int * t -> relation
```

`get (x, rel)` returns the canonical [`relation`](#type-relation) expressing `x` in terms of its root representative.

Variables never added map to `{representative = x, coeff = 1, offset = 0}`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `x < 0`.

### <a name="val-classsize"></a>`classSize`

```sml
val classSize : int * t -> int
```

`classSize (x, rel)` returns the number of variables sharing `x`'s equivalence class.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `x < 0`.

### <a name="val-ignorefromclasssize"></a>`ignoreFromClassSize`

```sml
val ignoreFromClassSize : int * t -> t
```

`ignoreFromClassSize (x, rel)` excludes variable `x` from representative selection heuristics.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `x < 0`.

### <a name="val-allrelations"></a>`allRelations`

```sml
val allRelations : t -> (int * relation) list
```

`allRelations rel` lists every non-root `(var, relation)` mapping in ascending `var` order.

## See also

[`FD_DOMAIN`](../sig/FD_DOMAIN.md), [`FD_SOLVER`](../sig/FD_SOLVER.md)

---

<sub>Generated by runedoc from lib/fd/affine\_relation\_sig.sml; do not edit.</sub>
