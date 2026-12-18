# signature CUBE_QUERY

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_QUERY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 82 of 82 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_query\_sig.sml](../../../../lib/cube/cube_query_sig.sml) |

## Synopsis

```sml
signature CUBE_QUERY
structure CubeQuery :> CUBE_QUERY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeQuery`](../str/CubeQuery.md) | Idiomatic pure-SML typed OLAP/MDX query builder DSL compiling directly to [`MdxAst.select_query`](../sig/MDX_AST.md#type-select_query) without string interpolation. | [lib/cube/cube\_query.sml](../../../../lib/cube/cube_query.sml) |

Idiomatic pure-SML typed OLAP/MDX query builder DSL compiling directly to
[`MdxAst.statement`](../sig/MDX_AST.md#type-statement) / [`MdxAst.select_query`](../sig/MDX_AST.md#type-select_query) without string interpolation.

## Contents

[References &amp; Literals](#references--literals) &middot;
[Hierarchy Navigation &amp; Time Intelligence](#hierarchy-navigation--time-intelligence) &middot;
[Set Combinators](#set-combinators) &middot;
[Numeric, Aggregate &amp; Logical Expressions](#numeric-aggregate--logical-expressions) &middot;
[Query Assembly &amp; Lowering to \`MdxAst\`](#query-assembly--lowering-to-mdxast)

## Interface

<pre>
signature CUBE_QUERY =
sig
  type <a href="#type-set_expr">set_expr</a>
  type <a href="#type-member_expr">member_expr</a>
  type <a href="#type-val_expr">val_expr</a>
  type <a href="#type-bool_expr">bool_expr</a>
  type <a href="#type-query">query</a>
  datatype <a href="#type-sort_dir">sort_dir</a> =
      <a href="#con-asc">Asc</a>
    | <a href="#con-desc">Desc</a>
    | <a href="#con-basc">BAsc</a>
    | <a href="#con-bdesc">BDesc</a>
  datatype <a href="#type-desc_flag">desc_flag</a> =
      <a href="#con-self">Self</a>
    | <a href="#con-after">After</a>
    | <a href="#con-before">Before</a>
    | <a href="#con-beforeandafter">BeforeAndAfter</a>
    | <a href="#con-selfandafter">SelfAndAfter</a>
    | <a href="#con-selfandbefore">SelfAndBefore</a>
    | <a href="#con-selfbeforeafter">SelfBeforeAfter</a>
    | <a href="#con-leaves">Leaves</a>
  val <a href="#val-member">member</a> : string list -&gt; member_expr
  val <a href="#val-memberkey">memberKey</a> : string list * string -&gt; member_expr
  val <a href="#val-measure">measure</a> : string -&gt; member_expr
  val <a href="#val-currentmember">currentMember</a> : string list -&gt; member_expr
  val <a href="#val-tuple">tuple</a> : member_expr list -&gt; member_expr
  val <a href="#val-litreal">litReal</a> : real -&gt; val_expr
  val <a href="#val-litrational">litRational</a> : Rational.t -&gt; val_expr
  val <a href="#val-litint">litInt</a> : int -&gt; val_expr
  val <a href="#val-litstring">litString</a> : string -&gt; val_expr
  val <a href="#val-cellof">cellOf</a> : member_expr -&gt; val_expr
  val <a href="#val-members">members</a> : string list -&gt; set_expr
  val <a href="#val-allmembers">allMembers</a> : string list -&gt; set_expr
  val <a href="#val-children">children</a> : member_expr -&gt; set_expr
  val <a href="#val-parent">parent</a> : member_expr -&gt; member_expr
  val <a href="#val-siblings">siblings</a> : member_expr -&gt; set_expr
  val <a href="#val-lag">lag</a> : member_expr * int -&gt; member_expr
  val <a href="#val-lead">lead</a> : member_expr * int -&gt; member_expr
  val <a href="#val-descendants">descendants</a> : member_expr * string list option * desc_flag -&gt; set_expr
  val <a href="#val-ytd">ytd</a> : member_expr option -&gt; set_expr
  val <a href="#val-qtd">qtd</a> : member_expr option -&gt; set_expr
  val <a href="#val-mtd">mtd</a> : member_expr option -&gt; set_expr
  val <a href="#val-wtd">wtd</a> : member_expr option -&gt; set_expr
  val <a href="#val-periodstodate">periodsToDate</a> : string list * member_expr option -&gt; set_expr
  val <a href="#val-parallelperiod">parallelPeriod</a> : string list * int * member_expr option -&gt; member_expr
  val <a href="#val-lastperiods">lastPeriods</a> : int * member_expr option -&gt; set_expr
  val <a href="#val-setof">setOf</a> : member_expr list -&gt; set_expr
  val <a href="#val-range">range</a> : member_expr * member_expr -&gt; set_expr
  val <a href="#val-crossjoin">crossJoin</a> : set_expr * set_expr -&gt; set_expr
  val <a href="#val-nonempty">nonEmpty</a> : set_expr * set_expr option -&gt; set_expr
  val <a href="#val-filter">filter</a> : set_expr * bool_expr -&gt; set_expr
  val <a href="#val-order">order</a> : set_expr * val_expr * sort_dir -&gt; set_expr
  val <a href="#val-hierarchize">hierarchize</a> : set_expr -&gt; set_expr
  val <a href="#val-union">union</a> : set_expr * set_expr -&gt; set_expr
  val <a href="#val-intersect">intersect</a> : set_expr * set_expr -&gt; set_expr
  val <a href="#val-except">except</a> : set_expr * set_expr -&gt; set_expr
  val <a href="#val-topcount">topCount</a> : set_expr * int * val_expr -&gt; set_expr
  val <a href="#val-bottomcount">bottomCount</a> : set_expr * int * val_expr -&gt; set_expr
  val <a href="#val-toppercent">topPercent</a> : set_expr * real * val_expr -&gt; set_expr
  val <a href="#val-head">head</a> : set_expr * int -&gt; set_expr
  val <a href="#val-tail">tail</a> : set_expr * int -&gt; set_expr
  val <a href="#val-visualtotals">visualTotals</a> : set_expr -&gt; set_expr
  val <a href="#val-add">add</a> : val_expr * val_expr -&gt; val_expr
  val <a href="#val-sub">sub</a> : val_expr * val_expr -&gt; val_expr
  val <a href="#val-mul">mul</a> : val_expr * val_expr -&gt; val_expr
  val <a href="#val-divide">divide</a> : val_expr * val_expr -&gt; val_expr
  val <a href="#val-sum">sum</a> : set_expr * val_expr option -&gt; val_expr
  val <a href="#val-avg">avg</a> : set_expr * val_expr option -&gt; val_expr
  val <a href="#val-min">min</a> : set_expr * val_expr option -&gt; val_expr
  val <a href="#val-max">max</a> : set_expr * val_expr option -&gt; val_expr
  val <a href="#val-count">count</a> : set_expr * bool -&gt; val_expr
  val <a href="#val-median">median</a> : set_expr * val_expr option -&gt; val_expr
  val <a href="#val-stddev">stddev</a> : set_expr * val_expr option -&gt; val_expr
  val <a href="#val-percentile">percentile</a> : set_expr * val_expr * real -&gt; val_expr
  val <a href="#val-rank">rank</a> : member_expr * set_expr * val_expr option -&gt; val_expr
  val <a href="#val-iif">iif</a> : bool_expr * val_expr * val_expr -&gt; val_expr
  val <a href="#val-isempty">isEmpty</a> : val_expr -&gt; bool_expr
  val <a href="#val-eq">eq</a> : val_expr * val_expr -&gt; bool_expr
  val <a href="#val-gt">gt</a> : val_expr * val_expr -&gt; bool_expr
  val <a href="#val-ge">ge</a> : val_expr * val_expr -&gt; bool_expr
  val <a href="#val-lt">lt</a> : val_expr * val_expr -&gt; bool_expr
  val <a href="#val-le">le</a> : val_expr * val_expr -&gt; bool_expr
  val <a href="#val-andb">andb</a> : bool_expr * bool_expr -&gt; bool_expr
  val <a href="#val-orb">orb</a> : bool_expr * bool_expr -&gt; bool_expr
  val <a href="#val-notb">notb</a> : bool_expr -&gt; bool_expr
  val <a href="#val-fromcube">fromCube</a> : string -&gt; query
  val <a href="#val-fromsubselect">fromSubselect</a> : query -&gt; query
  val <a href="#val-withmember">withMember</a> : {
    <a href="#fld-withmember.mun">mun</a> : string list,
    <a href="#fld-withmember.expr">expr</a> : val_expr,
    <a href="#fld-withmember.solveorder">solveOrder</a> : int option,
    <a href="#fld-withmember.formatstring">formatString</a> : string option
  } -&gt; query -&gt; query
  val <a href="#val-withset">withSet</a> : {<a href="#fld-withset.name">name</a> : string, <a href="#fld-withset.expr">expr</a> : set_expr} -&gt; query -&gt; query
  val <a href="#val-onaxis">onAxis</a> : {
    <a href="#fld-onaxis.axis">axis</a> : MdxAst.axis_id,
    <a href="#fld-onaxis.nonempty">nonEmpty</a> : bool,
    <a href="#fld-onaxis.expr">expr</a> : set_expr,
    <a href="#fld-onaxis.having">having</a> : bool_expr option
  } -&gt; query -&gt; query
  val <a href="#val-oncolumns">onColumns</a> : bool * set_expr -&gt; query -&gt; query
  val <a href="#val-onrows">onRows</a> : bool * set_expr -&gt; query -&gt; query
  val <a href="#val-onpages">onPages</a> : bool * set_expr -&gt; query -&gt; query
  val <a href="#val-whereslicer">whereSlicer</a> : member_expr -&gt; query -&gt; query
  val <a href="#val-toselectquery">toSelectQuery</a> : query -&gt; MdxAst.select_query
  val <a href="#val-tomdxstring">toMdxString</a> : query -&gt; string
end
</pre>

### <a name="type-set_expr"></a>`set_expr`

```sml
type set_expr
```

Typed MDX set expression wrapper.

### <a name="type-member_expr"></a>`member_expr`

```sml
type member_expr
```

Typed MDX member or tuple coordinate expression wrapper.

### <a name="type-val_expr"></a>`val_expr`

```sml
type val_expr
```

Typed MDX scalar numeric/value expression wrapper.

### <a name="type-bool_expr"></a>`bool_expr`

```sml
type bool_expr
```

Typed MDX boolean predicate expression wrapper.

### <a name="type-query"></a>`query`

```sml
type query
```

Incremental query builder state.

### <a name="type-sort_dir"></a>`sort_dir`

```sml
datatype sort_dir =
    Asc
  | Desc
  | BAsc
  | BDesc
```

Sort direction for [`order`](#val-order) / `orderBreak`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-asc"></a>`Asc` |  | Hierarchical ascending (`ASC`). |
| <a name="con-desc"></a>`Desc` |  | Hierarchical descending (`DESC`). |
| <a name="con-basc"></a>`BAsc` |  | Hierarchy-breaking ascending (`BASC`). |
| <a name="con-bdesc"></a>`BDesc` |  | Hierarchy-breaking descending (`BDESC`). |

### <a name="type-desc_flag"></a>`desc_flag`

```sml
datatype desc_flag =
    Self
  | After
  | Before
  | BeforeAndAfter
  | SelfAndAfter
  | SelfAndBefore
  | SelfBeforeAfter
  | Leaves
```

Descendants flag for [`descendants`](#val-descendants).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-self"></a>`Self` |  |  |
| <a name="con-after"></a>`After` |  |  |
| <a name="con-before"></a>`Before` |  |  |
| <a name="con-beforeandafter"></a>`BeforeAndAfter` |  |  |
| <a name="con-selfandafter"></a>`SelfAndAfter` |  |  |
| <a name="con-selfandbefore"></a>`SelfAndBefore` |  |  |
| <a name="con-selfbeforeafter"></a>`SelfBeforeAfter` |  |  |
| <a name="con-leaves"></a>`Leaves` |  |  |

## References &amp; Literals

### <a name="val-member"></a>`member`

```sml
val member : string list -> member_expr
```

`member path` references a member by segment list (e.g., `["Measures", "Sales"]`).

### <a name="val-memberkey"></a>`memberKey`

```sml
val memberKey : string list * string -> member_expr
```

`memberKey (prefix, key)` references a member by natural key (`[prefix].&[key]`).

### <a name="val-measure"></a>`measure`

```sml
val measure : string -> member_expr
```

`measure name` is shorthand for `member ["Measures", name]`.

### <a name="val-currentmember"></a>`currentMember`

```sml
val currentMember : string list -> member_expr
```

`currentMember hierPath` produces `[hierPath].CurrentMember`.

### <a name="val-tuple"></a>`tuple`

```sml
val tuple : member_expr list -> member_expr
```

`tuple ms` builds a tuple coordinate `(m1, m2, ...)`.

### <a name="val-litreal"></a>`litReal`

```sml
val litReal : real -> val_expr
```

`litReal x` lifts a [`real`](../../basis/sig/REAL.md#val-fromint) constant into [`val_expr`](#type-val_expr).

### <a name="val-litrational"></a>`litRational`

```sml
val litRational : Rational.t -> val_expr
```

`litRational q` lifts an exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) constant into [`val_expr`](#type-val_expr).

### <a name="val-litint"></a>`litInt`

```sml
val litInt : int -> val_expr
```

`litInt n` lifts an integer constant into [`val_expr`](#type-val_expr).

### <a name="val-litstring"></a>`litString`

```sml
val litString : string -> val_expr
```

`litString s` lifts a string constant into [`val_expr`](#type-val_expr).

### <a name="val-cellof"></a>`cellOf`

```sml
val cellOf : member_expr -> val_expr
```

`cellOf m` evaluates the cell value at member/tuple `m`.

## Hierarchy Navigation &amp; Time Intelligence

### <a name="val-members"></a>`members`

```sml
val members : string list -> set_expr
```

`members path` produces `[path].Members`.

### <a name="val-allmembers"></a>`allMembers`

```sml
val allMembers : string list -> set_expr
```

`allMembers path` produces `[path].AllMembers` (including calculated members).

### <a name="val-children"></a>`children`

```sml
val children : member_expr -> set_expr
```

`children m` produces the MDX `.Children` set of `m`.

### <a name="val-parent"></a>`parent`

```sml
val parent : member_expr -> member_expr
```

`parent m` produces the MDX `.Parent` member of `m`.

### <a name="val-siblings"></a>`siblings`

```sml
val siblings : member_expr -> set_expr
```

`siblings m` produces the MDX `.Siblings` set of `m`.

### <a name="val-lag"></a>`lag`

```sml
val lag : member_expr * int -> member_expr
```

`lag (m, n)` produces `m.Lag(n)`.

### <a name="val-lead"></a>`lead`

```sml
val lead : member_expr * int -> member_expr
```

`lead (m, n)` produces `m.Lead(n)`.

### <a name="val-descendants"></a>`descendants`

```sml
val descendants : member_expr * string list option * desc_flag -> set_expr
```

`descendants (m, levelOpt, flag)` produces `Descendants(m, level, flag)`.

### <a name="val-ytd"></a>`ytd`

```sml
val ytd : member_expr option -> set_expr
```

`ytd mOpt` produces `YTD([m])`.

### <a name="val-qtd"></a>`qtd`

```sml
val qtd : member_expr option -> set_expr
```

`qtd mOpt` produces `QTD([m])`.

### <a name="val-mtd"></a>`mtd`

```sml
val mtd : member_expr option -> set_expr
```

`mtd mOpt` produces `MTD([m])`.

### <a name="val-wtd"></a>`wtd`

```sml
val wtd : member_expr option -> set_expr
```

`wtd mOpt` produces `WTD([m])`.

### <a name="val-periodstodate"></a>`periodsToDate`

```sml
val periodsToDate : string list * member_expr option -> set_expr
```

`periodsToDate (levelPath, mOpt)` produces `PeriodsToDate([levelPath], [m])`.

### <a name="val-parallelperiod"></a>`parallelPeriod`

```sml
val parallelPeriod : string list * int * member_expr option -> member_expr
```

`parallelPeriod (levelPath, n, mOpt)` produces `ParallelPeriod([levelPath], n, [m])`.

### <a name="val-lastperiods"></a>`lastPeriods`

```sml
val lastPeriods : int * member_expr option -> set_expr
```

`lastPeriods (n, mOpt)` produces `LastPeriods(n, [m])`.

## Set Combinators

### <a name="val-setof"></a>`setOf`

```sml
val setOf : member_expr list -> set_expr
```

`setOf ms` builds `{m1, m2, ...}`.

### <a name="val-range"></a>`range`

```sml
val range : member_expr * member_expr -> set_expr
```

`range (m1, m2)` builds `m1 : m2`.

### <a name="val-crossjoin"></a>`crossJoin`

```sml
val crossJoin : set_expr * set_expr -> set_expr
```

`crossJoin (s1, s2)` builds `CrossJoin(s1, s2)`.

### <a name="val-nonempty"></a>`nonEmpty`

```sml
val nonEmpty : set_expr * set_expr option -> set_expr
```

`nonEmpty (s, measureSetOpt)` builds `NonEmpty(s [, measureSet])`.

### <a name="val-filter"></a>`filter`

```sml
val filter : set_expr * bool_expr -> set_expr
```

`filter (s, pred)` builds `Filter(s, pred)`.

### <a name="val-order"></a>`order`

```sml
val order : set_expr * val_expr * sort_dir -> set_expr
```

`order (s, byExpr, dir)` builds `Order(s, byExpr, dir)`.

### <a name="val-hierarchize"></a>`hierarchize`

```sml
val hierarchize : set_expr -> set_expr
```

`hierarchize s` builds `Hierarchize(s)`.

### <a name="val-union"></a>`union`

```sml
val union : set_expr * set_expr -> set_expr
```

`union (s1, s2)` builds `Union(s1, s2)`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : set_expr * set_expr -> set_expr
```

`intersect (s1, s2)` builds `Intersect(s1, s2)`.

### <a name="val-except"></a>`except`

```sml
val except : set_expr * set_expr -> set_expr
```

`except (s1, s2)` builds `Except(s1, s2)`.

### <a name="val-topcount"></a>`topCount`

```sml
val topCount : set_expr * int * val_expr -> set_expr
```

`topCount (s, n, byExpr)` builds `TopCount(s, n, byExpr)`.

### <a name="val-bottomcount"></a>`bottomCount`

```sml
val bottomCount : set_expr * int * val_expr -> set_expr
```

`bottomCount (s, n, byExpr)` builds `BottomCount(s, n, byExpr)`.

### <a name="val-toppercent"></a>`topPercent`

```sml
val topPercent : set_expr * real * val_expr -> set_expr
```

`topPercent (s, pct, byExpr)` builds `TopPercent(s, pct, byExpr)`.

### <a name="val-head"></a>`head`

```sml
val head : set_expr * int -> set_expr
```

`head (s, n)` builds `Head(s, n)`.

### <a name="val-tail"></a>`tail`

```sml
val tail : set_expr * int -> set_expr
```

`tail (s, n)` builds `Tail(s, n)`.

### <a name="val-visualtotals"></a>`visualTotals`

```sml
val visualTotals : set_expr -> set_expr
```

`visualTotals s` builds `VisualTotals(s)`.

## Numeric, Aggregate &amp; Logical Expressions

### <a name="val-add"></a>`add`

```sml
val add : val_expr * val_expr -> val_expr
```

`add (a, b)` builds `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : val_expr * val_expr -> val_expr
```

`sub (a, b)` builds `a - b`.

### <a name="val-mul"></a>`mul`

```sml
val mul : val_expr * val_expr -> val_expr
```

`mul (a, b)` builds `a * b`.

### <a name="val-divide"></a>`divide`

```sml
val divide : val_expr * val_expr -> val_expr
```

`divide (a, b)` builds `a / b`.

### <a name="val-sum"></a>`sum`

```sml
val sum : set_expr * val_expr option -> val_expr
```

`sum (s, vOpt)` builds `Sum(s [, v])`.

### <a name="val-avg"></a>`avg`

```sml
val avg : set_expr * val_expr option -> val_expr
```

`avg (s, vOpt)` builds `Avg(s [, v])`.

### <a name="val-min"></a>`min`

```sml
val min : set_expr * val_expr option -> val_expr
```

`min (s, vOpt)` builds `Min(s [, v])`.

### <a name="val-max"></a>`max`

```sml
val max : set_expr * val_expr option -> val_expr
```

`max (s, vOpt)` builds `Max(s [, v])`.

### <a name="val-count"></a>`count`

```sml
val count : set_expr * bool -> val_expr
```

`count (s, excludeEmpty)` builds `Count(s, EXCLUDEEMPTY | INCLUDEEMPTY)`.

### <a name="val-median"></a>`median`

```sml
val median : set_expr * val_expr option -> val_expr
```

`median (s, vOpt)` builds `Median(s [, v])`.

### <a name="val-stddev"></a>`stddev`

```sml
val stddev : set_expr * val_expr option -> val_expr
```

`stddev (s, vOpt)` builds `Stddev(s [, v])`.

### <a name="val-percentile"></a>`percentile`

```sml
val percentile : set_expr * val_expr * real -> val_expr
```

`percentile (s, v, pct)` builds `Percentile(s, v, pct)`.

### <a name="val-rank"></a>`rank`

```sml
val rank : member_expr * set_expr * val_expr option -> val_expr
```

`rank (m, s, byOpt)` builds `Rank(m, s [, by])`.

### <a name="val-iif"></a>`iif`

```sml
val iif : bool_expr * val_expr * val_expr -> val_expr
```

`iif (cond, tExpr, fExpr)` builds `IIf(cond, tExpr, fExpr)`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : val_expr -> bool_expr
```

`isEmpty v` builds `IsEmpty(v)`.

### <a name="val-eq"></a>`eq`

```sml
val eq : val_expr * val_expr -> bool_expr
```

`eq (a, b)` builds `a = b`.

### <a name="val-gt"></a>`gt`

```sml
val gt : val_expr * val_expr -> bool_expr
```

`gt (a, b)` builds `a > b`.

### <a name="val-ge"></a>`ge`

```sml
val ge : val_expr * val_expr -> bool_expr
```

`ge (a, b)` builds `a >= b`.

### <a name="val-lt"></a>`lt`

```sml
val lt : val_expr * val_expr -> bool_expr
```

`lt (a, b)` builds `a < b`.

### <a name="val-le"></a>`le`

```sml
val le : val_expr * val_expr -> bool_expr
```

`le (a, b)` builds `a <= b`.

### <a name="val-andb"></a>`andb`

```sml
val andb : bool_expr * bool_expr -> bool_expr
```

`andb (a, b)` builds `a AND b`.

### <a name="val-orb"></a>`orb`

```sml
val orb : bool_expr * bool_expr -> bool_expr
```

`orb (a, b)` builds `a OR b`.

### <a name="val-notb"></a>`notb`

```sml
val notb : bool_expr -> bool_expr
```

`notb a` builds `NOT a`.

## Query Assembly &amp; Lowering to \`MdxAst\`

### <a name="val-fromcube"></a>`fromCube`

```sml
val fromCube : string -> query
```

`fromCube name` starts a query targeting cube `name`.

### <a name="val-fromsubselect"></a>`fromSubselect`

```sml
val fromSubselect : query -> query
```

`fromSubselect sub` starts a query over nested subselect `sub`.

### <a name="val-withmember"></a>`withMember`

```sml
val withMember : {
  mun : string list,
  expr : val_expr,
  solveOrder : int option,
  formatString : string option
} -> query -> query
```

`withMember {mun, expr, solveOrder, formatString} q` adds a calculated member to `q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withmember.mun"></a>`mun` | `string list` |  |
| <a name="fld-withmember.expr"></a>`expr` | `val_expr` |  |
| <a name="fld-withmember.solveorder"></a>`solveOrder` | `int option` |  |
| <a name="fld-withmember.formatstring"></a>`formatString` | `string option` |  |

### <a name="val-withset"></a>`withSet`

```sml
val withSet : {name : string, expr : set_expr} -> query -> query
```

`withSet {name, expr} q` adds a named set to `q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withset.name"></a>`name` | `string` |  |
| <a name="fld-withset.expr"></a>`expr` | `set_expr` |  |

### <a name="val-onaxis"></a>`onAxis`

```sml
val onAxis : {
  axis : MdxAst.axis_id,
  nonEmpty : bool,
  expr : set_expr,
  having : bool_expr option
} -> query -> query
```

`onAxis {axis, nonEmpty, expr, having} q` attaches axis `axis` to `q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onaxis.axis"></a>`axis` | `MdxAst.axis_id` |  |
| <a name="fld-onaxis.nonempty"></a>`nonEmpty` | `bool` |  |
| <a name="fld-onaxis.expr"></a>`expr` | `set_expr` |  |
| <a name="fld-onaxis.having"></a>`having` | `bool_expr option` |  |

### <a name="val-oncolumns"></a>`onColumns`

```sml
val onColumns : bool * set_expr -> query -> query
```

`onColumns (nonEmpty, s) q` attaches `s` on `AxisColumns`.

### <a name="val-onrows"></a>`onRows`

```sml
val onRows : bool * set_expr -> query -> query
```

`onRows (nonEmpty, s) q` attaches `s` on `AxisRows`.

### <a name="val-onpages"></a>`onPages`

```sml
val onPages : bool * set_expr -> query -> query
```

`onPages (nonEmpty, s) q` attaches `s` on `AxisPages`.

### <a name="val-whereslicer"></a>`whereSlicer`

```sml
val whereSlicer : member_expr -> query -> query
```

`whereSlicer m q` sets the `WHERE` slicer tuple/member `m` on `q`.

### <a name="val-toselectquery"></a>`toSelectQuery`

```sml
val toSelectQuery : query -> MdxAst.select_query
```

`toSelectQuery q` lowers `q` to an exact [`MdxAst.select_query`](../sig/MDX_AST.md#type-select_query).

### <a name="val-tomdxstring"></a>`toMdxString`

```sml
val toMdxString : query -> string
```

`toMdxString q` renders `q` as canonical MDX text.

---

<sub>Generated by runedoc from lib/cube/cube\_query\_sig.sml; do not edit.</sub>
