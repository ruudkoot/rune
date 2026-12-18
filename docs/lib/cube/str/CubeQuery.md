# structure CubeQuery

[Cube](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **CubeQuery**

|  |  |
| --- | --- |
| Signature | [`CUBE_QUERY`](../sig/CUBE_QUERY.md) |
| Status | required |
| Members | 82 |
| Tests | not listed |
| Source | [lib/cube/cube\_query.sml](../../../../lib/cube/cube_query.sml) |

## Synopsis

```sml
structure CubeQuery :> CUBE_QUERY
```

Idiomatic pure-SML typed OLAP/MDX query builder DSL compiling directly to
[`MdxAst.select_query`](../sig/MDX_AST.md#type-select_query) without string interpolation.

## Members

What each means is on [`CUBE_QUERY`](../sig/CUBE_QUERY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bool_expr`](../sig/CUBE_QUERY.md#type-bool_expr) | *a type of its own* |
| datatype | [`desc_flag`](../sig/CUBE_QUERY.md#type-desc_flag) | `Self` &#124; `After` &#124; `Before` &#124; `BeforeAndAfter` &#124; `SelfAndAfter` &#124; `SelfAndBefore` &#124; `SelfBeforeAfter` &#124; `Leaves` |
| type | [`member_expr`](../sig/CUBE_QUERY.md#type-member_expr) | *a type of its own* |
| type | [`query`](../sig/CUBE_QUERY.md#type-query) | *a type of its own* |
| type | [`set_expr`](../sig/CUBE_QUERY.md#type-set_expr) | *a type of its own* |
| datatype | [`sort_dir`](../sig/CUBE_QUERY.md#type-sort_dir) | `Asc` &#124; `Desc` &#124; `BAsc` &#124; `BDesc` |
| type | [`val_expr`](../sig/CUBE_QUERY.md#type-val_expr) | *a type of its own* |
| val | [`add`](../sig/CUBE_QUERY.md#val-add) | `val_expr * val_expr -> val_expr` |
| val | [`allMembers`](../sig/CUBE_QUERY.md#val-allmembers) | `string list -> set_expr` |
| val | [`andb`](../sig/CUBE_QUERY.md#val-andb) | `bool_expr * bool_expr -> bool_expr` |
| val | [`avg`](../sig/CUBE_QUERY.md#val-avg) | `set_expr * val_expr option -> val_expr` |
| val | [`bottomCount`](../sig/CUBE_QUERY.md#val-bottomcount) | `set_expr * int * val_expr -> set_expr` |
| val | [`cellOf`](../sig/CUBE_QUERY.md#val-cellof) | `member_expr -> val_expr` |
| val | [`children`](../sig/CUBE_QUERY.md#val-children) | `member_expr -> set_expr` |
| val | [`count`](../sig/CUBE_QUERY.md#val-count) | `set_expr * bool -> val_expr` |
| val | [`crossJoin`](../sig/CUBE_QUERY.md#val-crossjoin) | `set_expr * set_expr -> set_expr` |
| val | [`currentMember`](../sig/CUBE_QUERY.md#val-currentmember) | `string list -> member_expr` |
| val | [`descendants`](../sig/CUBE_QUERY.md#val-descendants) | `member_expr * string list option * desc_flag -> set_expr` |
| val | [`divide`](../sig/CUBE_QUERY.md#val-divide) | `val_expr * val_expr -> val_expr` |
| val | [`eq`](../sig/CUBE_QUERY.md#val-eq) | `val_expr * val_expr -> bool_expr` |
| val | [`except`](../sig/CUBE_QUERY.md#val-except) | `set_expr * set_expr -> set_expr` |
| val | [`filter`](../sig/CUBE_QUERY.md#val-filter) | `set_expr * bool_expr -> set_expr` |
| val | [`fromCube`](../sig/CUBE_QUERY.md#val-fromcube) | `string -> query` |
| val | [`fromSubselect`](../sig/CUBE_QUERY.md#val-fromsubselect) | `query -> query` |
| val | [`ge`](../sig/CUBE_QUERY.md#val-ge) | `val_expr * val_expr -> bool_expr` |
| val | [`gt`](../sig/CUBE_QUERY.md#val-gt) | `val_expr * val_expr -> bool_expr` |
| val | [`head`](../sig/CUBE_QUERY.md#val-head) | `set_expr * int -> set_expr` |
| val | [`hierarchize`](../sig/CUBE_QUERY.md#val-hierarchize) | `set_expr -> set_expr` |
| val | [`iif`](../sig/CUBE_QUERY.md#val-iif) | `bool_expr * val_expr * val_expr -> val_expr` |
| val | [`intersect`](../sig/CUBE_QUERY.md#val-intersect) | `set_expr * set_expr -> set_expr` |
| val | [`isEmpty`](../sig/CUBE_QUERY.md#val-isempty) | `val_expr -> bool_expr` |
| val | [`lag`](../sig/CUBE_QUERY.md#val-lag) | `member_expr * int -> member_expr` |
| val | [`lastPeriods`](../sig/CUBE_QUERY.md#val-lastperiods) | `int * member_expr option -> set_expr` |
| val | [`le`](../sig/CUBE_QUERY.md#val-le) | `val_expr * val_expr -> bool_expr` |
| val | [`lead`](../sig/CUBE_QUERY.md#val-lead) | `member_expr * int -> member_expr` |
| val | [`litInt`](../sig/CUBE_QUERY.md#val-litint) | `int -> val_expr` |
| val | [`litRational`](../sig/CUBE_QUERY.md#val-litrational) | `Rational.t -> val_expr` |
| val | [`litReal`](../sig/CUBE_QUERY.md#val-litreal) | `real -> val_expr` |
| val | [`litString`](../sig/CUBE_QUERY.md#val-litstring) | `string -> val_expr` |
| val | [`lt`](../sig/CUBE_QUERY.md#val-lt) | `val_expr * val_expr -> bool_expr` |
| val | [`max`](../sig/CUBE_QUERY.md#val-max) | `set_expr * val_expr option -> val_expr` |
| val | [`measure`](../sig/CUBE_QUERY.md#val-measure) | `string -> member_expr` |
| val | [`median`](../sig/CUBE_QUERY.md#val-median) | `set_expr * val_expr option -> val_expr` |
| val | [`member`](../sig/CUBE_QUERY.md#val-member) | `string list -> member_expr` |
| val | [`memberKey`](../sig/CUBE_QUERY.md#val-memberkey) | `string list * string -> member_expr` |
| val | [`members`](../sig/CUBE_QUERY.md#val-members) | `string list -> set_expr` |
| val | [`min`](../sig/CUBE_QUERY.md#val-min) | `set_expr * val_expr option -> val_expr` |
| val | [`mtd`](../sig/CUBE_QUERY.md#val-mtd) | `member_expr option -> set_expr` |
| val | [`mul`](../sig/CUBE_QUERY.md#val-mul) | `val_expr * val_expr -> val_expr` |
| val | [`nonEmpty`](../sig/CUBE_QUERY.md#val-nonempty) | `set_expr * set_expr option -> set_expr` |
| val | [`notb`](../sig/CUBE_QUERY.md#val-notb) | `bool_expr -> bool_expr` |
| val | [`onAxis`](../sig/CUBE_QUERY.md#val-onaxis) | `{axis : MdxAst.axis_id, expr : set_expr, having : bool_expr option, nonEmpty : bool} -> query -> query` |
| val | [`onColumns`](../sig/CUBE_QUERY.md#val-oncolumns) | `bool * set_expr -> query -> query` |
| val | [`onPages`](../sig/CUBE_QUERY.md#val-onpages) | `bool * set_expr -> query -> query` |
| val | [`onRows`](../sig/CUBE_QUERY.md#val-onrows) | `bool * set_expr -> query -> query` |
| val | [`orb`](../sig/CUBE_QUERY.md#val-orb) | `bool_expr * bool_expr -> bool_expr` |
| val | [`order`](../sig/CUBE_QUERY.md#val-order) | `set_expr * val_expr * sort_dir -> set_expr` |
| val | [`parallelPeriod`](../sig/CUBE_QUERY.md#val-parallelperiod) | `string list * int * member_expr option -> member_expr` |
| val | [`parent`](../sig/CUBE_QUERY.md#val-parent) | `member_expr -> member_expr` |
| val | [`percentile`](../sig/CUBE_QUERY.md#val-percentile) | `set_expr * val_expr * real -> val_expr` |
| val | [`periodsToDate`](../sig/CUBE_QUERY.md#val-periodstodate) | `string list * member_expr option -> set_expr` |
| val | [`qtd`](../sig/CUBE_QUERY.md#val-qtd) | `member_expr option -> set_expr` |
| val | [`range`](../sig/CUBE_QUERY.md#val-range) | `member_expr * member_expr -> set_expr` |
| val | [`rank`](../sig/CUBE_QUERY.md#val-rank) | `member_expr * set_expr * val_expr option -> val_expr` |
| val | [`setOf`](../sig/CUBE_QUERY.md#val-setof) | `member_expr list -> set_expr` |
| val | [`siblings`](../sig/CUBE_QUERY.md#val-siblings) | `member_expr -> set_expr` |
| val | [`stddev`](../sig/CUBE_QUERY.md#val-stddev) | `set_expr * val_expr option -> val_expr` |
| val | [`sub`](../sig/CUBE_QUERY.md#val-sub) | `val_expr * val_expr -> val_expr` |
| val | [`sum`](../sig/CUBE_QUERY.md#val-sum) | `set_expr * val_expr option -> val_expr` |
| val | [`tail`](../sig/CUBE_QUERY.md#val-tail) | `set_expr * int -> set_expr` |
| val | [`toMdxString`](../sig/CUBE_QUERY.md#val-tomdxstring) | `query -> string` |
| val | [`toSelectQuery`](../sig/CUBE_QUERY.md#val-toselectquery) | `query -> MdxAst.select_query` |
| val | [`topCount`](../sig/CUBE_QUERY.md#val-topcount) | `set_expr * int * val_expr -> set_expr` |
| val | [`topPercent`](../sig/CUBE_QUERY.md#val-toppercent) | `set_expr * real * val_expr -> set_expr` |
| val | [`tuple`](../sig/CUBE_QUERY.md#val-tuple) | `member_expr list -> member_expr` |
| val | [`union`](../sig/CUBE_QUERY.md#val-union) | `set_expr * set_expr -> set_expr` |
| val | [`visualTotals`](../sig/CUBE_QUERY.md#val-visualtotals) | `set_expr -> set_expr` |
| val | [`whereSlicer`](../sig/CUBE_QUERY.md#val-whereslicer) | `member_expr -> query -> query` |
| val | [`withMember`](../sig/CUBE_QUERY.md#val-withmember) | `{expr : val_expr, formatString : string option, mun : string list, solveOrder : int option} -> query -> query` |
| val | [`withSet`](../sig/CUBE_QUERY.md#val-withset) | `{expr : set_expr, name : string} -> query -> query` |
| val | [`wtd`](../sig/CUBE_QUERY.md#val-wtd) | `member_expr option -> set_expr` |
| val | [`ytd`](../sig/CUBE_QUERY.md#val-ytd) | `member_expr option -> set_expr` |

---

<sub>Generated by runedoc from lib/cube/cube\_query.sml; do not edit.</sub>
