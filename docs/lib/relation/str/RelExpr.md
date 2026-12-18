# structure RelExpr

[Relation](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **RelExpr**

|  |  |
| --- | --- |
| Signature | [`REL_EXPR`](../sig/REL_EXPR.md) |
| Status | required |
| Members | 82 |
| Tests | not listed |
| Source | [lib/relation/rel\_expr.sml](../../../../lib/relation/rel_expr.sml) |

## Synopsis

```sml
structure RelExpr : REL_EXPR
```

Typed reified expression ASTs, 2-valued and 3-valued missing-value logic,
aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join
directions, and single-pass window specifications.

## Members

What each means is on [`REL_EXPR`](../sig/REL_EXPR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`agg`](../sig/REL_EXPR.md#type-agg) | *a type of its own* |
| type | [`asof_dir`](../sig/REL_EXPR.md#type-asof_dir) | *a type of its own* |
| type | [`expr`](../sig/REL_EXPR.md#type-expr) | `'a t` |
| datatype | [`rolling_op`](../sig/REL_EXPR.md#type-rolling_op) | `RollSum` &#124; `RollMean` &#124; `RollMin` &#124; `RollMax` &#124; `RollStd` |
| type | [`sort_spec`](../sig/REL_EXPR.md#type-sort_spec) | *a type of its own* |
| type | [`t`](../sig/REL_EXPR.md#type-t) | *a type of its own* |
| type | [`win_spec`](../sig/REL_EXPR.md#type-win_spec) | *a type of its own* |
| val | [`abs`](../sig/REL_EXPR.md#val-abs) | `real t -> real t` |
| val | [`absInt`](../sig/REL_EXPR.md#val-absint) | `int t -> int t` |
| val | [`add`](../sig/REL_EXPR.md#val-add) | `real t * real t -> real t` |
| val | [`addInt`](../sig/REL_EXPR.md#val-addint) | `int t * int t -> int t` |
| val | [`addInt64`](../sig/REL_EXPR.md#val-addint64) | `Int64.int t * Int64.int t -> Int64.int t` |
| val | [`and3`](../sig/REL_EXPR.md#val-and3) | `bool t * bool t -> bool t` |
| val | [`andb`](../sig/REL_EXPR.md#val-andb) | `bool t * bool t -> bool t` |
| val | [`between`](../sig/REL_EXPR.md#val-between) | `'a t * 'a t * 'a t -> bool t` |
| val | [`coalesce`](../sig/REL_EXPR.md#val-coalesce) | `'a t * 'a t -> 'a t` |
| val | [`coalesceList`](../sig/REL_EXPR.md#val-coalescelist) | `'a t list -> 'a t` |
| val | [`col`](../sig/REL_EXPR.md#val-col) | `'a RelCol.col -> 'a t` |
| val | [`deps`](../sig/REL_EXPR.md#val-deps) | `'a t -> FdSet.attr_set` |
| val | [`divInt`](../sig/REL_EXPR.md#val-divint) | `int t * int t -> int t` |
| val | [`divInt64`](../sig/REL_EXPR.md#val-divint64) | `Int64.int t * Int64.int t -> Int64.int t` |
| val | [`divReal`](../sig/REL_EXPR.md#val-divreal) | `real t * real t -> real t` |
| val | [`eq`](../sig/REL_EXPR.md#val-eq) | `'a t * 'a t -> bool t` |
| val | [`eq3`](../sig/REL_EXPR.md#val-eq3) | `'a t * 'a t -> bool t` |
| val | [`eqMissing`](../sig/REL_EXPR.md#val-eqmissing) | `'a t * 'a t -> bool t` |
| val | [`ge`](../sig/REL_EXPR.md#val-ge) | `'a t * 'a t -> bool t` |
| val | [`ge3`](../sig/REL_EXPR.md#val-ge3) | `'a t * 'a t -> bool t` |
| val | [`gt`](../sig/REL_EXPR.md#val-gt) | `'a t * 'a t -> bool t` |
| val | [`gt3`](../sig/REL_EXPR.md#val-gt3) | `'a t * 'a t -> bool t` |
| val | [`ifThenElse`](../sig/REL_EXPR.md#val-ifthenelse) | `bool t * 'a t * 'a t -> 'a t` |
| val | [`int64ToReal`](../sig/REL_EXPR.md#val-int64toreal) | `Int64.int t -> real t` |
| val | [`isIn`](../sig/REL_EXPR.md#val-isin) | `'a t * 'a list -> bool t` |
| val | [`isNotNull`](../sig/REL_EXPR.md#val-isnotnull) | `'a t -> bool t` |
| val | [`isNull`](../sig/REL_EXPR.md#val-isnull) | `'a t -> bool t` |
| val | [`isPushable`](../sig/REL_EXPR.md#val-ispushable) | `'a t -> bool` |
| val | [`isTrue`](../sig/REL_EXPR.md#val-istrue) | `bool t -> bool t` |
| val | [`le`](../sig/REL_EXPR.md#val-le) | `'a t * 'a t -> bool t` |
| val | [`le3`](../sig/REL_EXPR.md#val-le3) | `'a t * 'a t -> bool t` |
| val | [`lit`](../sig/REL_EXPR.md#val-lit) | `'a -> 'a t` |
| val | [`litBool`](../sig/REL_EXPR.md#val-litbool) | `bool -> bool t` |
| val | [`litDate`](../sig/REL_EXPR.md#val-litdate) | `CivilDate.t -> CivilDate.t t` |
| val | [`litForCol`](../sig/REL_EXPR.md#val-litforcol) | `'a RelCol.col * 'a -> 'a t` |
| val | [`litInt`](../sig/REL_EXPR.md#val-litint) | `int -> int t` |
| val | [`litInt64`](../sig/REL_EXPR.md#val-litint64) | `Int64.int -> Int64.int t` |
| val | [`litNull`](../sig/REL_EXPR.md#val-litnull) | `unit -> 'a t` |
| val | [`litReal`](../sig/REL_EXPR.md#val-litreal) | `real -> real t` |
| val | [`litStr`](../sig/REL_EXPR.md#val-litstr) | `string -> string t` |
| val | [`litTyped`](../sig/REL_EXPR.md#val-littyped) | `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string} * 'a -> 'a t` |
| val | [`lt`](../sig/REL_EXPR.md#val-lt) | `'a t * 'a t -> bool t` |
| val | [`lt3`](../sig/REL_EXPR.md#val-lt3) | `'a t * 'a t -> bool t` |
| val | [`map`](../sig/REL_EXPR.md#val-map) | `('a -> 'b) -> 'a t -> 'b t` |
| val | [`map2`](../sig/REL_EXPR.md#val-map2) | `('a * 'b -> 'c) -> 'a t * 'b t -> 'c t` |
| val | [`map2Opt`](../sig/REL_EXPR.md#val-map2opt) | `('a option * 'b option -> 'c option) -> 'a t * 'b t -> 'c t` |
| val | [`mapOpt`](../sig/REL_EXPR.md#val-mapopt) | `('a option -> 'b option) -> 'a t -> 'b t` |
| val | [`modInt`](../sig/REL_EXPR.md#val-modint) | `int t * int t -> int t` |
| val | [`mul`](../sig/REL_EXPR.md#val-mul) | `real t * real t -> real t` |
| val | [`mulInt`](../sig/REL_EXPR.md#val-mulint) | `int t * int t -> int t` |
| val | [`mulInt64`](../sig/REL_EXPR.md#val-mulint64) | `Int64.int t * Int64.int t -> Int64.int t` |
| val | [`ne`](../sig/REL_EXPR.md#val-ne) | `'a t * 'a t -> bool t` |
| val | [`ne3`](../sig/REL_EXPR.md#val-ne3) | `'a t * 'a t -> bool t` |
| val | [`neg`](../sig/REL_EXPR.md#val-neg) | `real t -> real t` |
| val | [`negInt`](../sig/REL_EXPR.md#val-negint) | `int t -> int t` |
| val | [`not3`](../sig/REL_EXPR.md#val-not3) | `bool t -> bool t` |
| val | [`notb`](../sig/REL_EXPR.md#val-notb) | `bool t -> bool t` |
| val | [`or3`](../sig/REL_EXPR.md#val-or3) | `bool t * bool t -> bool t` |
| val | [`orb`](../sig/REL_EXPR.md#val-orb) | `bool t * bool t -> bool t` |
| val | [`realToInt`](../sig/REL_EXPR.md#val-realtoint) | `real t -> int t` |
| val | [`selectHints`](../sig/REL_EXPR.md#val-selecthints) | `bool t -> FdSet.select_hint list` |
| val | [`showExpr`](../sig/REL_EXPR.md#val-showexpr) | `'a t -> string` |
| val | [`strConcat`](../sig/REL_EXPR.md#val-strconcat) | `string t * string t -> string t` |
| val | [`strContains`](../sig/REL_EXPR.md#val-strcontains) | `string t * string -> bool t` |
| val | [`strLen`](../sig/REL_EXPR.md#val-strlen) | `string t -> int t` |
| val | [`strLower`](../sig/REL_EXPR.md#val-strlower) | `string t -> string t` |
| val | [`strUpper`](../sig/REL_EXPR.md#val-strupper) | `string t -> string t` |
| val | [`sub`](../sig/REL_EXPR.md#val-sub) | `real t * real t -> real t` |
| val | [`subInt`](../sig/REL_EXPR.md#val-subint) | `int t * int t -> int t` |
| val | [`subInt64`](../sig/REL_EXPR.md#val-subint64) | `Int64.int t * Int64.int t -> Int64.int t` |
| val | [`toReal`](../sig/REL_EXPR.md#val-toreal) | `int t -> real t` |
| structure | [`Agg`](../str/RelExpr.Agg.md) |  |
| structure | [`Ops`](../str/RelExpr.Ops.md) |  |
| structure | [`Order`](../str/RelExpr.Order.md) |  |
| structure | [`Win`](../str/RelExpr.Win.md) |  |

---

<sub>Generated by runedoc from lib/relation/rel\_expr.sml; do not edit.</sub>
