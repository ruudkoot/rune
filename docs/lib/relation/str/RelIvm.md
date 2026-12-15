# structure RelIvm

[Relation](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **RelIvm**

|  |  |
| --- | --- |
| Signature | [`REL_IVM`](../sig/REL_IVM.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/relation/rel\_ivm.sml](../../../../lib/relation/rel_ivm.sml) |

## Synopsis

```sml
structure RelIvm :> REL_IVM
```

Commutative semirings, generic DBSP Z-set incremental operators, and
unboxed integer-keyed join-and-sum incremental views.

## Members

What each means is on [`REL_IVM`](../sig/REL_IVM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`distinct_state`](../sig/REL_IVM.md#type-distinct_state) | *a type of its own* |
| type | [`group_sum_real_state`](../sig/REL_IVM.md#type-group_sum_real_state) | *a type of its own* |
| type | [`group_sum_state`](../sig/REL_IVM.md#type-group_sum_state) | *a type of its own* |
| type | [`int_join_sum_view`](../sig/REL_IVM.md#type-int_join_sum_view) | *a type of its own* |
| type | [`join_state`](../sig/REL_IVM.md#type-join_state) | *a type of its own* |
| type | [`zrel`](../sig/REL_IVM.md#type-zrel) | *a type of its own* |
| val | [`add`](../sig/REL_IVM.md#val-add) | `'a zrel * 'a zrel -> 'a zrel` |
| val | [`distinct`](../sig/REL_IVM.md#val-distinct) | `'a zrel -> 'a zrel` |
| val | [`empty`](../sig/REL_IVM.md#val-empty) | `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string} -> 'a zrel` |
| val | [`fromList`](../sig/REL_IVM.md#val-fromlist) | `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string} -> 'a list -> 'a zrel` |
| val | [`fromWeightedList`](../sig/REL_IVM.md#val-fromweightedlist) | `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string} -> ('a * int) list -> 'a zrel` |
| val | [`initDistinct`](../sig/REL_IVM.md#val-initdistinct) | `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string} -> 'a zrel -> 'a distinct_state * 'a zrel` |
| val | [`initGroupSum`](../sig/REL_IVM.md#val-initgroupsum) | `{combine : 'a * int -> 'b, key : 'c -> 'a, keyOrd : {compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string}, outOrd : {compare : 'b * 'b -> order, hash : 'b -> word, show : 'b -> string}, value : 'c -> int} -> 'c zrel -> ('c, 'a, 'b) group_sum_state * 'b zrel` |
| val | [`initGroupSumReal`](../sig/REL_IVM.md#val-initgroupsumreal) | `{combine : 'a * real -> 'b, key : 'c -> 'a, keyOrd : {compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string}, outOrd : {compare : 'b * 'b -> order, hash : 'b -> word, show : 'b -> string}, value : 'c -> real} -> 'c zrel -> ('c, 'a, 'b) group_sum_real_state * 'b zrel` |
| val | [`initIntJoinSum`](../sig/REL_IVM.md#val-initintjoinsum) | `{leftKey : int RelCol.col, leftVal : real RelCol.col, rightGroup : int RelCol.col, rightKey : int RelCol.col} -> Rel.t * Rel.t -> int_join_sum_view * (int * real) list` |
| val | [`initJoin`](../sig/REL_IVM.md#val-initjoin) | `{combine : 'a * 'b -> 'c, keyOrd : {compare : 'd * 'd -> order, hash : 'd -> word, show : 'd -> string}, leftKey : 'a -> 'd, outOrd : {compare : 'c * 'c -> order, hash : 'c -> word, show : 'c -> string}, rightKey : 'b -> 'd} -> 'a zrel * 'b zrel -> ('a, 'b, 'd, 'c) join_state * 'c zrel` |
| val | [`neg`](../sig/REL_IVM.md#val-neg) | `'a zrel -> 'a zrel` |
| val | [`project`](../sig/REL_IVM.md#val-project) | `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string} -> ('b -> 'a) -> 'b zrel -> 'a zrel` |
| val | [`select`](../sig/REL_IVM.md#val-select) | `('a -> bool) -> 'a zrel -> 'a zrel` |
| val | [`snapshotIntJoinSum`](../sig/REL_IVM.md#val-snapshotintjoinsum) | `{groupCol : int RelCol.col, sumCol : real RelCol.col} -> int_join_sum_view -> Rel.t` |
| val | [`stepDistinct`](../sig/REL_IVM.md#val-stepdistinct) | `'a distinct_state * 'a zrel -> 'a distinct_state * 'a zrel` |
| val | [`stepGroupSum`](../sig/REL_IVM.md#val-stepgroupsum) | `('a, 'b, 'c) group_sum_state * 'a zrel -> ('a, 'b, 'c) group_sum_state * 'c zrel` |
| val | [`stepGroupSumReal`](../sig/REL_IVM.md#val-stepgroupsumreal) | `('a, 'b, 'c) group_sum_real_state * 'a zrel -> ('a, 'b, 'c) group_sum_real_state * 'c zrel` |
| val | [`stepIntJoinSum`](../sig/REL_IVM.md#val-stepintjoinsum) | `int_join_sum_view * Rel.t * Rel.t * Rel.t * Rel.t -> int_join_sum_view * (int * real) list` |
| val | [`stepJoin`](../sig/REL_IVM.md#val-stepjoin) | `('a, 'b, 'c, 'd) join_state * 'a zrel * 'b zrel -> ('a, 'b, 'c, 'd) join_state * 'd zrel` |
| val | [`sub`](../sig/REL_IVM.md#val-sub) | `'a zrel * 'a zrel -> 'a zrel` |
| val | [`support`](../sig/REL_IVM.md#val-support) | `'a zrel -> 'a list` |
| val | [`toWeightedList`](../sig/REL_IVM.md#val-toweightedlist) | `'a zrel -> ('a * int) list` |
| val | [`weight`](../sig/REL_IVM.md#val-weight) | `'a zrel -> 'a -> int` |
| structure | [`BoolSemiring`](../str/RelIvm.BoolSemiring.md) | [`SEMIRING`](../sig/SEMIRING.md) |
| structure | [`NatSemiring`](../str/RelIvm.NatSemiring.md) | [`SEMIRING`](../sig/SEMIRING.md) |
| structure | [`TropicalSemiring`](../str/RelIvm.TropicalSemiring.md) | [`SEMIRING`](../sig/SEMIRING.md) |
| structure | [`WhySemiring`](../str/RelIvm.WhySemiring.md) | [`SEMIRING`](../sig/SEMIRING.md) |
| structure | [`ZSemiring`](../str/RelIvm.ZSemiring.md) | [`SEMIRING`](../sig/SEMIRING.md) |

---

<sub>Generated by runedoc from lib/relation/rel\_ivm.sml; do not edit.</sub>
