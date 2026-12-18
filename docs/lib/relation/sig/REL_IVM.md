# signature REL_IVM

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_IVM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_ivm\_sig.sml](../../../../lib/relation/rel_ivm_sig.sml) |

## Synopsis

```sml
signature REL_IVM
structure RelIvm :> REL_IVM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelIvm`](../str/RelIvm.md) | Commutative semirings, generic DBSP Z-set incremental operators, and unboxed integer-keyed join-and-sum incremental views. | [lib/relation/rel\_ivm.sml](../../../../lib/relation/rel_ivm.sml) |

Top-level IVM and semiring bundle exporting built-in semirings, generic DBSP
Z-sets, and specialized unboxed integer-keyed incremental views (`B10`).

## Contents

[Built-In Semirings](#built-in-semirings) &middot;
[Generic DBSP Z-Set Incremental Operators](#generic-dbsp-z-set-incremental-operators) &middot;
[Unboxed Integer-Keyed Columnar DBSP Fast Views (\`B10\` &amp; \`lib/cube\` Refresh)](#unboxed-integer-keyed-columnar-dbsp-fast-views-b10--libcube-refresh)

## Interface

<pre>
signature REL_IVM =
sig
  structure <a href="#str-boolsemiring">BoolSemiring</a> : SEMIRING where type w = bool
  structure <a href="#str-natsemiring">NatSemiring</a> : SEMIRING where type w = int
  structure <a href="#str-zsemiring">ZSemiring</a> : SEMIRING where type w = int
  structure <a href="#str-tropicalsemiring">TropicalSemiring</a> : SEMIRING
  structure <a href="#str-whysemiring">WhySemiring</a> : SEMIRING
  type 'a <a href="#type-zrel">zrel</a>
  type ('a, 'b, 'k, 'c) <a href="#type-join_state">join_state</a>
  type ('a, 'k, 'c) <a href="#type-group_sum_state">group_sum_state</a>
  type ('a, 'k, 'c) <a href="#type-group_sum_real_state">group_sum_real_state</a>
  type 'a <a href="#type-distinct_state">distinct_state</a>
  val <a href="#val-empty">empty</a> : 'a OrdHash.t -&gt; 'a zrel
  val <a href="#val-fromlist">fromList</a> : 'a OrdHash.t -&gt; 'a list -&gt; 'a zrel
  val <a href="#val-fromweightedlist">fromWeightedList</a> : 'a OrdHash.t -&gt; ('a * int) list -&gt; 'a zrel
  val <a href="#val-toweightedlist">toWeightedList</a> : 'a zrel -&gt; ('a * int) list
  val <a href="#val-support">support</a> : 'a zrel -&gt; 'a list
  val <a href="#val-weight">weight</a> : 'a zrel -&gt; 'a -&gt; int
  val <a href="#val-add">add</a> : 'a zrel * 'a zrel -&gt; 'a zrel
  val <a href="#val-sub">sub</a> : 'a zrel * 'a zrel -&gt; 'a zrel
  val <a href="#val-neg">neg</a> : 'a zrel -&gt; 'a zrel
  val <a href="#val-select">select</a> : ('a -&gt; bool) -&gt; 'a zrel -&gt; 'a zrel
  val <a href="#val-project">project</a> : 'b OrdHash.t -&gt; ('a -&gt; 'b) -&gt; 'a zrel -&gt; 'b zrel
  val <a href="#val-distinct">distinct</a> : 'a zrel -&gt; 'a zrel
  val <a href="#val-initjoin">initJoin</a> : {<a href="#fld-initjoin.leftkey">leftKey</a> : 'a -&gt; 'k, <a href="#fld-initjoin.rightkey">rightKey</a> : 'b -&gt; 'k, <a href="#fld-initjoin.keyord">keyOrd</a> : 'k OrdHash.t,
                  <a href="#fld-initjoin.combine">combine</a> : 'a * 'b -&gt; 'c, <a href="#fld-initjoin.outord">outOrd</a> : 'c OrdHash.t}
                 -&gt; 'a zrel * 'b zrel -&gt; ('a, 'b, 'k, 'c) join_state * 'c zrel
  val <a href="#val-stepjoin">stepJoin</a> : ('a, 'b, 'k, 'c) join_state * 'a zrel * 'b zrel -&gt; ('a, 'b, 'k, 'c) join_state * 'c zrel
  val <a href="#val-initgroupsum">initGroupSum</a> : {<a href="#fld-initgroupsum.key">key</a> : 'a -&gt; 'k, <a href="#fld-initgroupsum.keyord">keyOrd</a> : 'k OrdHash.t, <a href="#fld-initgroupsum.value">value</a> : 'a -&gt; int,
                      <a href="#fld-initgroupsum.combine">combine</a> : 'k * int -&gt; 'c, <a href="#fld-initgroupsum.outord">outOrd</a> : 'c OrdHash.t}
                     -&gt; 'a zrel -&gt; ('a, 'k, 'c) group_sum_state * 'c zrel
  val <a href="#val-stepgroupsum">stepGroupSum</a> : ('a, 'k, 'c) group_sum_state * 'a zrel -&gt; ('a, 'k, 'c) group_sum_state * 'c zrel
  val <a href="#val-initgroupsumreal">initGroupSumReal</a> : {<a href="#fld-initgroupsumreal.key">key</a> : 'a -&gt; 'k, <a href="#fld-initgroupsumreal.keyord">keyOrd</a> : 'k OrdHash.t, <a href="#fld-initgroupsumreal.value">value</a> : 'a -&gt; real,
                          <a href="#fld-initgroupsumreal.combine">combine</a> : 'k * real -&gt; 'c, <a href="#fld-initgroupsumreal.outord">outOrd</a> : 'c OrdHash.t}
                         -&gt; 'a zrel -&gt; ('a, 'k, 'c) group_sum_real_state * 'c zrel
  val <a href="#val-stepgroupsumreal">stepGroupSumReal</a> : ('a, 'k, 'c) group_sum_real_state * 'a zrel -&gt; ('a, 'k, 'c) group_sum_real_state * 'c zrel
  val <a href="#val-initdistinct">initDistinct</a> : 'a OrdHash.t -&gt; 'a zrel -&gt; 'a distinct_state * 'a zrel
  val <a href="#val-stepdistinct">stepDistinct</a> : 'a distinct_state * 'a zrel -&gt; 'a distinct_state * 'a zrel
  type <a href="#type-int_join_sum_view">int_join_sum_view</a>
  val <a href="#val-initintjoinsum">initIntJoinSum</a> : {<a href="#fld-initintjoinsum.leftkey">leftKey</a> : int RelCol.col, <a href="#fld-initintjoinsum.leftval">leftVal</a> : real RelCol.col,
                        <a href="#fld-initintjoinsum.rightkey">rightKey</a> : int RelCol.col, <a href="#fld-initintjoinsum.rightgroup">rightGroup</a> : int RelCol.col}
                       -&gt; Rel.t * Rel.t -&gt; int_join_sum_view * (int * real) list
  val <a href="#val-stepintjoinsum">stepIntJoinSum</a> : int_join_sum_view * Rel.t * Rel.t * Rel.t * Rel.t
                       -&gt; int_join_sum_view * (int * real) list
  val <a href="#val-snapshotintjoinsum">snapshotIntJoinSum</a> : {<a href="#fld-snapshotintjoinsum.groupcol">groupCol</a> : int RelCol.col, <a href="#fld-snapshotintjoinsum.sumcol">sumCol</a> : real RelCol.col} -&gt; int_join_sum_view -&gt; Rel.t
end
</pre>

## Built-In Semirings

### <a name="str-boolsemiring"></a>`BoolSemiring`

```sml
structure BoolSemiring : SEMIRING where type w = bool
```

A substructure: its members are described on the page of [`SEMIRING`](../sig/SEMIRING.md).

Boolean semiring `(bool, false, true, orelse, andalso)` recovering strict relational sets.

### <a name="str-natsemiring"></a>`NatSemiring`

```sml
structure NatSemiring : SEMIRING where type w = int
```

A substructure: its members are described on the page of [`SEMIRING`](../sig/SEMIRING.md).

Natural-number semiring over `int` with `+` and `op *` recovering SQL/DataFrame bags.

### <a name="str-zsemiring"></a>`ZSemiring`

```sml
structure ZSemiring : SEMIRING where type w = int
```

A substructure: its members are described on the page of [`SEMIRING`](../sig/SEMIRING.md).

Signed integer ring over `int` with `+` and `op *` powering DBSP Z-sets and incremental deltas.

### <a name="str-tropicalsemiring"></a>`TropicalSemiring`

```sml
structure TropicalSemiring : SEMIRING
```

A substructure: its members are described on the page of [`SEMIRING`](../sig/SEMIRING.md).

Min-plus tropical semiring for shortest-path and minimum-cost provenance.

### <a name="str-whysemiring"></a>`WhySemiring`

```sml
structure WhySemiring : SEMIRING
```

A substructure: its members are described on the page of [`SEMIRING`](../sig/SEMIRING.md).

Why-provenance witness-set semiring tracking lineage sets of source tuple tags.

## Generic DBSP Z-Set Incremental Operators

### <a name="type-zrel"></a>`zrel`

```sml
type 'a zrel
```

Signed Z-set relation (`int` weights).

### <a name="type-join_state"></a>`join_state`

```sml
type ('a, 'b, 'k, 'c) join_state
```

Stateful indexed incremental join state maintaining `R` and `S` across delta streams.

### <a name="type-group_sum_state"></a>`group_sum_state`

```sml
type ('a, 'k, 'c) group_sum_state
```

Stateful incremental integer group-sum state.

### <a name="type-group_sum_real_state"></a>`group_sum_real_state`

```sml
type ('a, 'k, 'c) group_sum_real_state
```

Stateful incremental real group-sum state.

### <a name="type-distinct_state"></a>`distinct_state`

```sml
type 'a distinct_state
```

Stateful incremental distinct threshold state.

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a OrdHash.t -> 'a zrel
```

`empty ord` creates an empty Z-set.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : 'a OrdHash.t -> 'a list -> 'a zrel
```

`fromList ord xs` builds a Z-set with weight `+1` per element of `xs`.

### <a name="val-fromweightedlist"></a>`fromWeightedList`

```sml
val fromWeightedList : 'a OrdHash.t -> ('a * int) list -> 'a zrel
```

`fromWeightedList ord kws` builds a Z-set from signed `(tuple, weight)` pairs.

### <a name="val-toweightedlist"></a>`toWeightedList`

```sml
val toWeightedList : 'a zrel -> ('a * int) list
```

`toWeightedList r` returns all non-zero `(tuple, weight)` pairs in ascending order.

### <a name="val-support"></a>`support`

```sml
val support : 'a zrel -> 'a list
```

`support r` returns tuples with weight `> 0`.

### <a name="val-weight"></a>`weight`

```sml
val weight : 'a zrel -> 'a -> int
```

`weight r x` returns the signed integer weight of `x` in `r`.

### <a name="val-add"></a>`add`

```sml
val add : 'a zrel * 'a zrel -> 'a zrel
```

`add (a, b)` computes `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a zrel * 'a zrel -> 'a zrel
```

`sub (a, b)` computes `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a zrel -> 'a zrel
```

`neg r` negates every weight in `r`.

### <a name="val-select"></a>`select`

```sml
val select : ('a -> bool) -> 'a zrel -> 'a zrel
```

`select pred r` filters `r` linearly (`select (a + b) = select a + select b`).

### <a name="val-project"></a>`project`

```sml
val project : 'b OrdHash.t -> ('a -> 'b) -> 'a zrel -> 'b zrel
```

`project outOrd f r` maps and sums colliding weights linearly.

### <a name="val-distinct"></a>`distinct`

```sml
val distinct : 'a zrel -> 'a zrel
```

`distinct r` applies the threshold operator `w > 0 -> 1 | _ -> 0`.

### <a name="val-initjoin"></a>`initJoin`

```sml
val initJoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t}
               -> 'a zrel * 'b zrel -> ('a, 'b, 'k, 'c) join_state * 'c zrel
```

`initJoin spec (r0, s0)` initializes stateful DBSP join maintenance and returns `(state, r0 |><| s0)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initjoin.leftkey"></a>`leftKey` | `'a -> 'k` |  |
| <a name="fld-initjoin.rightkey"></a>`rightKey` | `'b -> 'k` |  |
| <a name="fld-initjoin.keyord"></a>`keyOrd` | `'k OrdHash.t` |  |
| <a name="fld-initjoin.combine"></a>`combine` | `'a * 'b -> 'c` |  |
| <a name="fld-initjoin.outord"></a>`outOrd` | `'c OrdHash.t` |  |

### <a name="val-stepjoin"></a>`stepJoin`

```sml
val stepJoin : ('a, 'b, 'k, 'c) join_state * 'a zrel * 'b zrel -> ('a, 'b, 'k, 'c) join_state * 'c zrel
```

`stepJoin (st, dR, dS)` advances the join state by deltas `(dR, dS)` in `O(|dR| + |dS|)` probes, returning `(st', dOut)`.

### <a name="val-initgroupsum"></a>`initGroupSum`

```sml
val initGroupSum : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> int,
                    combine : 'k * int -> 'c, outOrd : 'c OrdHash.t}
                   -> 'a zrel -> ('a, 'k, 'c) group_sum_state * 'c zrel
```

`initGroupSum spec r0` initializes incremental integer group-sum maintenance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initgroupsum.key"></a>`key` | `'a -> 'k` |  |
| <a name="fld-initgroupsum.keyord"></a>`keyOrd` | `'k OrdHash.t` |  |
| <a name="fld-initgroupsum.value"></a>`value` | `'a -> int` |  |
| <a name="fld-initgroupsum.combine"></a>`combine` | `'k * int -> 'c` |  |
| <a name="fld-initgroupsum.outord"></a>`outOrd` | `'c OrdHash.t` |  |

### <a name="val-stepgroupsum"></a>`stepGroupSum`

```sml
val stepGroupSum : ('a, 'k, 'c) group_sum_state * 'a zrel -> ('a, 'k, 'c) group_sum_state * 'c zrel
```

`stepGroupSum (st, dR)` updates the group-sum state with delta `dR` and emits output delta `dOut`.

### <a name="val-initgroupsumreal"></a>`initGroupSumReal`

```sml
val initGroupSumReal : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> real,
                        combine : 'k * real -> 'c, outOrd : 'c OrdHash.t}
                       -> 'a zrel -> ('a, 'k, 'c) group_sum_real_state * 'c zrel
```

`initGroupSumReal spec r0` initializes incremental [`real`](../../basis/sig/REAL.md#val-fromint) group-sum maintenance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initgroupsumreal.key"></a>`key` | `'a -> 'k` |  |
| <a name="fld-initgroupsumreal.keyord"></a>`keyOrd` | `'k OrdHash.t` |  |
| <a name="fld-initgroupsumreal.value"></a>`value` | `'a -> real` |  |
| <a name="fld-initgroupsumreal.combine"></a>`combine` | `'k * real -> 'c` |  |
| <a name="fld-initgroupsumreal.outord"></a>`outOrd` | `'c OrdHash.t` |  |

### <a name="val-stepgroupsumreal"></a>`stepGroupSumReal`

```sml
val stepGroupSumReal : ('a, 'k, 'c) group_sum_real_state * 'a zrel -> ('a, 'k, 'c) group_sum_real_state * 'c zrel
```

`stepGroupSumReal (st, dR)` updates the [`real`](../../basis/sig/REAL.md#val-fromint) group-sum state with delta `dR`.

### <a name="val-initdistinct"></a>`initDistinct`

```sml
val initDistinct : 'a OrdHash.t -> 'a zrel -> 'a distinct_state * 'a zrel
```

`initDistinct ord r0` initializes incremental distinct threshold maintenance.

### <a name="val-stepdistinct"></a>`stepDistinct`

```sml
val stepDistinct : 'a distinct_state * 'a zrel -> 'a distinct_state * 'a zrel
```

`stepDistinct (st, dR)` computes the exact output delta of [`distinct`](#val-distinct) under input delta `dR`.

## Unboxed Integer-Keyed Columnar DBSP Fast Views (\`B10\` &amp; \`lib/cube\` Refresh)

### <a name="type-int_join_sum_view"></a>`int_join_sum_view`

```sml
type int_join_sum_view
```

Specialized hash-bucketed integer-keyed incremental join + real-sum view (`B10 <500 ms` at 50k rows).

### <a name="val-initintjoinsum"></a>`initIntJoinSum`

```sml
val initIntJoinSum : {leftKey : int RelCol.col, leftVal : real RelCol.col,
                      rightKey : int RelCol.col, rightGroup : int RelCol.col}
                     -> Rel.t * Rel.t -> int_join_sum_view * (int * real) list
```

`initIntJoinSum spec (leftRel, rightRel)` initializes an unboxed integer-keyed incremental join-and-sum view directly from [`Rel.t`](../sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initintjoinsum.leftkey"></a>`leftKey` | `int RelCol.col` |  |
| <a name="fld-initintjoinsum.leftval"></a>`leftVal` | `real RelCol.col` |  |
| <a name="fld-initintjoinsum.rightkey"></a>`rightKey` | `int RelCol.col` |  |
| <a name="fld-initintjoinsum.rightgroup"></a>`rightGroup` | `int RelCol.col` |  |

### <a name="val-stepintjoinsum"></a>`stepIntJoinSum`

```sml
val stepIntJoinSum : int_join_sum_view * Rel.t * Rel.t * Rel.t * Rel.t
                     -> int_join_sum_view * (int * real) list
```

`stepIntJoinSum (view, leftIns, leftDel, rightIns, rightDel)` applies signed delta batches and returns updated `(groupKey, deltaSum)` pairs.

### <a name="val-snapshotintjoinsum"></a>`snapshotIntJoinSum`

```sml
val snapshotIntJoinSum : {groupCol : int RelCol.col, sumCol : real RelCol.col} -> int_join_sum_view -> Rel.t
```

`snapshotIntJoinSum view` returns the current materialized `(groupKey, totalSum)` relation of `view`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snapshotintjoinsum.groupcol"></a>`groupCol` | `int RelCol.col` |  |
| <a name="fld-snapshotintjoinsum.sumcol"></a>`sumCol` | `real RelCol.col` |  |

---

<sub>Generated by runedoc from lib/relation/rel\_ivm\_sig.sml; do not edit.</sub>
