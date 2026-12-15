# signature REL_EXPR

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_EXPR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 148 of 148 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_expr\_sig.sml](../../../../lib/relation/rel_expr_sig.sml) |

## Synopsis

```sml
signature REL_EXPR
structure RelExpr : REL_EXPR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelExpr`](../str/RelExpr.md) | Typed reified expression ASTs, 2-valued and 3-valued missing-value logic, aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join directions, and single-pass window specifications. | [lib/relation/rel\_expr.sml](../../../../lib/relation/rel_expr.sml) |

Typed reified expression ASTs, 2-valued and 3-valued missing-value logic,
aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join
directions, and single-pass window specifications.

## Contents

[Types](#types) &middot;
[Column References, Literals &amp; Host UDF Escapes](#column-references-literals--host-udf-escapes) &middot;
[Numeric, Cast &amp; String Expressions](#numeric-cast--string-expressions) &middot;
[2-Valued &amp; 3-Valued Kleene Comparisons](#2-valued--3-valued-kleene-comparisons) &middot;
[Expression Inspection &amp; Symbolic Operators](#expression-inspection--symbolic-operators) &middot;
[Aggregates (Including Relational-OLAP \`FILTER\` &amp; \`GROUPING\`)](#aggregates-including-relational-olap-filter--grouping) &middot;
[Sort Orders &amp; As-Of Directions](#sort-orders--as-of-directions) &middot;
[Single-Pass Window Specifications](#single-pass-window-specifications)

## Interface

<pre>
signature REL_EXPR =
sig
  type 'a <a href="#type-t">t</a>
  type 'a <a href="#type-expr">expr</a> = 'a t
  type <a href="#type-agg">agg</a>
  type <a href="#type-sort_spec">sort_spec</a>
  type 'k <a href="#type-asof_dir">asof_dir</a>
  datatype <a href="#type-rolling_op">rolling_op</a> =
      <a href="#con-rollsum">RollSum</a>
    | <a href="#con-rollmean">RollMean</a>
    | <a href="#con-rollmin">RollMin</a>
    | <a href="#con-rollmax">RollMax</a>
    | <a href="#con-rollstd">RollStd</a>
  type <a href="#type-win_spec">win_spec</a>
  val <a href="#val-col">col</a> : 'a RelCol.col -&gt; 'a t
  val <a href="#val-lit">lit</a> : 'a -&gt; 'a t
  val <a href="#val-littyped">litTyped</a> : 'a OrdHash.t * 'a -&gt; 'a t
  val <a href="#val-litforcol">litForCol</a> : 'a RelCol.col * 'a -&gt; 'a t
  val <a href="#val-litint">litInt</a> : int -&gt; int t
  val <a href="#val-litint64">litInt64</a> : Int64.int -&gt; Int64.int t
  val <a href="#val-litreal">litReal</a> : real -&gt; real t
  val <a href="#val-litbool">litBool</a> : bool -&gt; bool t
  val <a href="#val-litstr">litStr</a> : string -&gt; string t
  val <a href="#val-litdate">litDate</a> : CivilDate.t -&gt; CivilDate.t t
  val <a href="#val-litnull">litNull</a> : unit -&gt; 'a t
  val <a href="#val-map">map</a> : ('a -&gt; 'b) -&gt; 'a t -&gt; 'b t
  val <a href="#val-map2">map2</a> : ('a * 'b -&gt; 'c) -&gt; 'a t * 'b t -&gt; 'c t
  val <a href="#val-mapopt">mapOpt</a> : ('a option -&gt; 'b option) -&gt; 'a t -&gt; 'b t
  val <a href="#val-map2opt">map2Opt</a> : ('a option * 'b option -&gt; 'c option) -&gt; 'a t * 'b t -&gt; 'c t
  val <a href="#val-ifthenelse">ifThenElse</a> : bool t * 'a t * 'a t -&gt; 'a t
  val <a href="#val-add">add</a> : real t * real t -&gt; real t
  val <a href="#val-sub">sub</a> : real t * real t -&gt; real t
  val <a href="#val-mul">mul</a> : real t * real t -&gt; real t
  val <a href="#val-divreal">divReal</a> : real t * real t -&gt; real t
  val <a href="#val-neg">neg</a> : real t -&gt; real t
  val <a href="#val-abs">abs</a> : real t -&gt; real t
  val <a href="#val-addint">addInt</a> : int t * int t -&gt; int t
  val <a href="#val-subint">subInt</a> : int t * int t -&gt; int t
  val <a href="#val-mulint">mulInt</a> : int t * int t -&gt; int t
  val <a href="#val-divint">divInt</a> : int t * int t -&gt; int t
  val <a href="#val-modint">modInt</a> : int t * int t -&gt; int t
  val <a href="#val-negint">negInt</a> : int t -&gt; int t
  val <a href="#val-absint">absInt</a> : int t -&gt; int t
  val <a href="#val-addint64">addInt64</a> : Int64.int t * Int64.int t -&gt; Int64.int t
  val <a href="#val-subint64">subInt64</a> : Int64.int t * Int64.int t -&gt; Int64.int t
  val <a href="#val-mulint64">mulInt64</a> : Int64.int t * Int64.int t -&gt; Int64.int t
  val <a href="#val-divint64">divInt64</a> : Int64.int t * Int64.int t -&gt; Int64.int t
  val <a href="#val-toreal">toReal</a> : int t -&gt; real t
  val <a href="#val-int64toreal">int64ToReal</a> : Int64.int t -&gt; real t
  val <a href="#val-realtoint">realToInt</a> : real t -&gt; int t
  val <a href="#val-strconcat">strConcat</a> : string t * string t -&gt; string t
  val <a href="#val-strlen">strLen</a> : string t -&gt; int t
  val <a href="#val-strupper">strUpper</a> : string t -&gt; string t
  val <a href="#val-strlower">strLower</a> : string t -&gt; string t
  val <a href="#val-strcontains">strContains</a> : string t * string -&gt; bool t
  val <a href="#val-eq">eq</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-ne">ne</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-lt">lt</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-le">le</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-gt">gt</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-ge">ge</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-eqmissing">eqMissing</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-andb">andb</a> : bool t * bool t -&gt; bool t
  val <a href="#val-orb">orb</a> : bool t * bool t -&gt; bool t
  val <a href="#val-notb">notb</a> : bool t -&gt; bool t
  val <a href="#val-isnull">isNull</a> : 'a t -&gt; bool t
  val <a href="#val-isnotnull">isNotNull</a> : 'a t -&gt; bool t
  val <a href="#val-coalesce">coalesce</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-coalescelist">coalesceList</a> : 'a t list -&gt; 'a t
  val <a href="#val-isin">isIn</a> : 'a t * 'a list -&gt; bool t
  val <a href="#val-between">between</a> : 'a t * 'a t * 'a t -&gt; bool t
  val <a href="#val-eq3">eq3</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-ne3">ne3</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-lt3">lt3</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-le3">le3</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-gt3">gt3</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-ge3">ge3</a> : 'a t * 'a t -&gt; bool t
  val <a href="#val-and3">and3</a> : bool t * bool t -&gt; bool t
  val <a href="#val-or3">or3</a> : bool t * bool t -&gt; bool t
  val <a href="#val-not3">not3</a> : bool t -&gt; bool t
  val <a href="#val-istrue">isTrue</a> : bool t -&gt; bool t
  val <a href="#val-deps">deps</a> : 'a t -&gt; FdSet.attr_set
  val <a href="#val-selecthints">selectHints</a> : bool t -&gt; FdSet.select_hint list
  val <a href="#val-ispushable">isPushable</a> : 'a t -&gt; bool
  val <a href="#val-showexpr">showExpr</a> : 'a t -&gt; string
  structure <a href="#str-ops">Ops</a> : sig
    val <a href="#val-ops.op-plus-tilde">+~</a> : real t * real t -&gt; real t
    val <a href="#val-ops.op-minus-tilde">-~</a> : real t * real t -&gt; real t
    val <a href="#val-ops.op-star-tilde">*~</a> : real t * real t -&gt; real t
    val <a href="#val-ops.op-slash-tilde">/~</a> : real t * real t -&gt; real t
    val <a href="#val-ops.op-gt-tilde">&gt;~</a> : real t * real t -&gt; bool t
    val <a href="#val-ops.op-lt-tilde">&lt;~</a> : real t * real t -&gt; bool t
    val <a href="#val-ops.op-gt-eq-tilde">&gt;=~</a> : real t * real t -&gt; bool t
    val <a href="#val-ops.op-lt-eq-tilde">&lt;=~</a> : real t * real t -&gt; bool t
    val <a href="#val-ops.op-eq-tilde">=~</a> : real t * real t -&gt; bool t
    val <a href="#val-ops.op-lt-gt-tilde">&lt;&gt;~</a> : real t * real t -&gt; bool t
    val <a href="#val-ops.op-amp-amp-tilde">&amp;&amp;~</a> : bool t * bool t -&gt; bool t
    val <a href="#val-ops.op-bar-bar-tilde">||~</a> : bool t * bool t -&gt; bool t
    val <a href="#val-ops.op-bang-tilde">!~</a> : bool t -&gt; bool t
  end
  structure <a href="#str-agg">Agg</a> : sig
    type <a href="#type-agg.spec">spec</a> = agg
    val <a href="#val-agg.outcol">outCol</a> : spec -&gt; RelCol.any_col
    val <a href="#val-agg.count">count</a> : int RelCol.col -&gt; spec
    val <a href="#val-agg.countnonnull">countNonNull</a> : int RelCol.col * RelCol.any_col -&gt; spec
    val <a href="#val-agg.countdistinct">countDistinct</a> : int RelCol.col * RelCol.any_col -&gt; spec
    val <a href="#val-agg.sum">sum</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-agg.sumint">sumInt</a> : int RelCol.col * int RelCol.col -&gt; spec
    val <a href="#val-agg.sumint64">sumInt64</a> : Int64.int RelCol.col * Int64.int RelCol.col -&gt; spec
    val <a href="#val-agg.sumexpr">sumExpr</a> : real RelCol.col -&gt; real expr -&gt; spec
    val <a href="#val-agg.sumintexpr">sumIntExpr</a> : int RelCol.col -&gt; int expr -&gt; spec
    val <a href="#val-agg.mean">mean</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-agg.meanexpr">meanExpr</a> : real RelCol.col -&gt; real expr -&gt; spec
    val <a href="#val-agg.min">min</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-agg.max">max</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-agg.std">std</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-agg.var">var</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-agg.median">median</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-agg.quantile">quantile</a> : real RelCol.col * real RelCol.col * real -&gt; spec
    val <a href="#val-agg.first">first</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-agg.last">last</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-agg.collect">collect</a> : 'a list RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-agg.the">the</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-agg.fold">fold</a> : {<a href="#fld-agg.fold.out">out</a> : 'b RelCol.col, <a href="#fld-agg.fold.src">src</a> : 'a RelCol.col, <a href="#fld-agg.fold.init">init</a> : 'b, <a href="#fld-agg.fold.step">step</a> : 'a * 'b -&gt; 'b} -&gt; spec
    val <a href="#val-agg.foldexpr">foldExpr</a> : {<a href="#fld-agg.foldexpr.out">out</a> : 'b RelCol.col, <a href="#fld-agg.foldexpr.expr">expr</a> : 'a expr, <a href="#fld-agg.foldexpr.init">init</a> : 'b, <a href="#fld-agg.foldexpr.step">step</a> : 'a * 'b -&gt; 'b} -&gt; spec
    val <a href="#val-agg.filter">filter</a> : bool expr * spec -&gt; spec
    val <a href="#val-agg.grouping">grouping</a> : int RelCol.col * RelCol.any_col list -&gt; spec
  end
  structure <a href="#str-order">Order</a> : sig
    type <a href="#type-order.sort_spec">sort_spec</a> = sort_spec
    type 'k <a href="#type-order.asof_dir">asof_dir</a> = 'k asof_dir
    val <a href="#val-order.asc">asc</a> : 'a RelCol.col -&gt; sort_spec
    val <a href="#val-order.desc">desc</a> : 'a RelCol.col -&gt; sort_spec
    val <a href="#val-order.ascnullslast">ascNullsLast</a> : 'a RelCol.col -&gt; sort_spec
    val <a href="#val-order.descnullsfirst">descNullsFirst</a> : 'a RelCol.col -&gt; sort_spec
    val <a href="#val-order.backward">backward</a> : 'k asof_dir
    val <a href="#val-order.forward">forward</a> : 'k asof_dir
    val <a href="#val-order.nearest">nearest</a> : ('k * 'k -&gt; real) -&gt; 'k asof_dir
    val <a href="#val-order.withtolerance">withTolerance</a> : 'k asof_dir * ('k * 'k -&gt; bool) -&gt; 'k asof_dir
  end
  structure <a href="#str-win">Win</a> : sig
    datatype <a href="#type-win.rolling_op">rolling_op</a> = datatype rolling_op
    type <a href="#type-win.spec">spec</a> = win_spec
    val <a href="#val-win.rownumber">rowNumber</a> : int RelCol.col -&gt; spec
    val <a href="#val-win.rank">rank</a> : int RelCol.col -&gt; spec
    val <a href="#val-win.denserank">denseRank</a> : int RelCol.col -&gt; spec
    val <a href="#val-win.ntile">ntile</a> : int RelCol.col * int -&gt; spec
    val <a href="#val-win.percentrank">percentRank</a> : real RelCol.col -&gt; spec
    val <a href="#val-win.cumedist">cumeDist</a> : real RelCol.col -&gt; spec
    val <a href="#val-win.lag">lag</a> : {<a href="#fld-win.lag.out">out</a> : 'a RelCol.col, <a href="#fld-win.lag.src">src</a> : 'a RelCol.col, <a href="#fld-win.lag.offset">offset</a> : int, <a href="#fld-win.lag.default">default</a> : 'a option} -&gt; spec
    val <a href="#val-win.lead">lead</a> : {<a href="#fld-win.lead.out">out</a> : 'a RelCol.col, <a href="#fld-win.lead.src">src</a> : 'a RelCol.col, <a href="#fld-win.lead.offset">offset</a> : int, <a href="#fld-win.lead.default">default</a> : 'a option} -&gt; spec
    val <a href="#val-win.cumsum">cumsum</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-win.cumsumint">cumsumInt</a> : int RelCol.col * int RelCol.col -&gt; spec
    val <a href="#val-win.cumprod">cumprod</a> : real RelCol.col * real RelCol.col -&gt; spec
    val <a href="#val-win.cummin">cummin</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-win.cummax">cummax</a> : 'a RelCol.col * 'a RelCol.col -&gt; spec
    val <a href="#val-win.rolling">rolling</a> : {<a href="#fld-win.rolling.out">out</a> : real RelCol.col, <a href="#fld-win.rolling.src">src</a> : real RelCol.col, <a href="#fld-win.rolling.windowsize">windowSize</a> : int,
                   <a href="#fld-win.rolling.minperiods">minPeriods</a> : int, <a href="#fld-win.rolling.aggop">aggOp</a> : rolling_op} -&gt; spec
    val <a href="#val-win.rollingrange">rollingRange</a> : {<a href="#fld-win.rollingrange.out">out</a> : real RelCol.col, <a href="#fld-win.rollingrange.src">src</a> : real RelCol.col, <a href="#fld-win.rollingrange.by">by</a> : 'k RelCol.col,
                        <a href="#fld-win.rollingrange.inwindow">inWindow</a> : 'k * 'k -&gt; bool, <a href="#fld-win.rollingrange.aggop">aggOp</a> : rolling_op} -&gt; spec
  end
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Typed reified row expression evaluating to `'a option` per row and inspectable by [`RelPlan`](../str/RelPlan.md) for SQL pushdown and Darwen FD hints.

### <a name="type-expr"></a>`expr`

```sml
type 'a expr = 'a t
```

Alias for `'a t`.

### <a name="type-agg"></a>`agg`

```sml
type agg
```

Aggregate specification for `groupBy`, `groupingSets`, `rollup`, `cube`, and `aggAll`.

### <a name="type-sort_spec"></a>`sort_spec`

```sml
type sort_spec
```

Sort specification for `orderBy` and `window`.

### <a name="type-asof_dir"></a>`asof_dir`

```sml
type 'k asof_dir
```

As-of join alignment direction over ordered key type `'k`.

### <a name="type-rolling_op"></a>`rolling_op`

```sml
datatype rolling_op =
    RollSum
  | RollMean
  | RollMin
  | RollMax
  | RollStd
```

Rolling window aggregation operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rollsum"></a>`RollSum` |  | Window sum. |
| <a name="con-rollmean"></a>`RollMean` |  | Window arithmetic mean. |
| <a name="con-rollmin"></a>`RollMin` |  | Window minimum. |
| <a name="con-rollmax"></a>`RollMax` |  | Window maximum. |
| <a name="con-rollstd"></a>`RollStd` |  | Window sample standard deviation. |

### <a name="type-win_spec"></a>`win_spec`

```sml
type win_spec
```

Partitioned window computation specification for `window` and `windowOrdered`.

## Column References, Literals &amp; Host UDF Escapes

### <a name="val-col"></a>`col`

```sml
val col : 'a RelCol.col -> 'a t
```

`col c` references column `c` in a relation.

### <a name="val-lit"></a>`lit`

```sml
val lit : 'a -> 'a t
```

`lit x` lifts an arbitrary constant `x` into an expression.

### <a name="val-littyped"></a>`litTyped`

```sml
val litTyped : 'a OrdHash.t * 'a -> 'a t
```

`litTyped (w, x)` lifts constant `x` together with its [`OrdHash`](../str/OrdHash.md) witness `w` for polymorphic comparisons.

### <a name="val-litforcol"></a>`litForCol`

```sml
val litForCol : 'a RelCol.col * 'a -> 'a t
```

`litForCol (c, x)` lifts constant `x` carrying `c`'s [`OrdHash`](../str/OrdHash.md) witness.

### <a name="val-litint"></a>`litInt`

```sml
val litInt : int -> int t
```

`litInt n` is a SQL-pushable `int` literal.

### <a name="val-litint64"></a>`litInt64`

```sml
val litInt64 : Int64.int -> Int64.int t
```

`litInt64 n` is a SQL-pushable [`Int64.int`](../../basis/sig/INTEGER.md#type-int) literal.

### <a name="val-litreal"></a>`litReal`

```sml
val litReal : real -> real t
```

`litReal x` is a SQL-pushable [`real`](../../basis/sig/REAL.md#val-fromint) literal.

### <a name="val-litbool"></a>`litBool`

```sml
val litBool : bool -> bool t
```

`litBool b` is a SQL-pushable [`bool`](../../basis/sig/BOOL.md#type-bool) literal.

### <a name="val-litstr"></a>`litStr`

```sml
val litStr : string -> string t
```

`litStr s` is a SQL-pushable `string` literal.

### <a name="val-litdate"></a>`litDate`

```sml
val litDate : CivilDate.t -> CivilDate.t t
```

`litDate d` is a SQL-pushable [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t) literal.

### <a name="val-litnull"></a>`litNull`

```sml
val litNull : unit -> 'a t
```

`litNull ()` is a typed null literal.

### <a name="val-map"></a>`map`

```sml
val map : ('a -> 'b) -> 'a t -> 'b t
```

`map f e` lifts an arbitrary non-null SML function `f` over `e` (evaluated locally as a hybrid residual when backed by SQL).

### <a name="val-map2"></a>`map2`

```sml
val map2 : ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t
```

`map2 f (e1, e2)` lifts a binary non-null SML function `f` over `(e1, e2)`.

### <a name="val-mapopt"></a>`mapOpt`

```sml
val mapOpt : ('a option -> 'b option) -> 'a t -> 'b t
```

`mapOpt f e` lifts an option-aware SML function `f` over `e`.

### <a name="val-map2opt"></a>`map2Opt`

```sml
val map2Opt : ('a option * 'b option -> 'c option) -> 'a t * 'b t -> 'c t
```

`map2Opt f (e1, e2)` lifts a binary option-aware SML function `f` over `(e1, e2)`.

### <a name="val-ifthenelse"></a>`ifThenElse`

```sml
val ifThenElse : bool t * 'a t * 'a t -> 'a t
```

`ifThenElse (cond, tExp, fExp)` evaluates `tExp` when `cond` is `SOME true`, else `fExp`.

## Numeric, Cast &amp; String Expressions

### <a name="val-add"></a>`add`

```sml
val add : real t * real t -> real t
```

`add (a, b)` computes `a + b` on [`real`](../../basis/sig/REAL.md#val-fromint) expressions.

### <a name="val-sub"></a>`sub`

```sml
val sub : real t * real t -> real t
```

`sub (a, b)` computes `a - b` on [`real`](../../basis/sig/REAL.md#val-fromint) expressions.

### <a name="val-mul"></a>`mul`

```sml
val mul : real t * real t -> real t
```

`mul (a, b)` computes `a * b` on [`real`](../../basis/sig/REAL.md#val-fromint) expressions.

### <a name="val-divreal"></a>`divReal`

```sml
val divReal : real t * real t -> real t
```

`divReal (a, b)` computes `a / b` on [`real`](../../basis/sig/REAL.md#val-fromint) expressions.

### <a name="val-neg"></a>`neg`

```sml
val neg : real t -> real t
```

`neg a` negates [`real`](../../basis/sig/REAL.md#val-fromint) expression `a`.

### <a name="val-abs"></a>`abs`

```sml
val abs : real t -> real t
```

`abs a` computes `|a|` on [`real`](../../basis/sig/REAL.md#val-fromint) expression `a`.

### <a name="val-addint"></a>`addInt`

```sml
val addInt : int t * int t -> int t
```

`addInt (a, b)` computes `a + b` on `int` expressions.

### <a name="val-subint"></a>`subInt`

```sml
val subInt : int t * int t -> int t
```

`subInt (a, b)` computes `a - b` on `int` expressions.

### <a name="val-mulint"></a>`mulInt`

```sml
val mulInt : int t * int t -> int t
```

`mulInt (a, b)` computes `a * b` on `int` expressions.

### <a name="val-divint"></a>`divInt`

```sml
val divInt : int t * int t -> int t
```

`divInt (a, b)` computes integer division on `int` expressions.

### <a name="val-modint"></a>`modInt`

```sml
val modInt : int t * int t -> int t
```

`modInt (a, b)` computes integer remainder on `int` expressions.

### <a name="val-negint"></a>`negInt`

```sml
val negInt : int t -> int t
```

`negInt a` negates `int` expression `a`.

### <a name="val-absint"></a>`absInt`

```sml
val absInt : int t -> int t
```

`absInt a` computes `|a|` on `int` expression `a`.

### <a name="val-addint64"></a>`addInt64`

```sml
val addInt64 : Int64.int t * Int64.int t -> Int64.int t
```

`addInt64 (a, b)` computes `a + b` on [`Int64.int`](../../basis/sig/INTEGER.md#type-int) expressions.

### <a name="val-subint64"></a>`subInt64`

```sml
val subInt64 : Int64.int t * Int64.int t -> Int64.int t
```

`subInt64 (a, b)` computes `a - b` on [`Int64.int`](../../basis/sig/INTEGER.md#type-int) expressions.

### <a name="val-mulint64"></a>`mulInt64`

```sml
val mulInt64 : Int64.int t * Int64.int t -> Int64.int t
```

`mulInt64 (a, b)` computes `a * b` on [`Int64.int`](../../basis/sig/INTEGER.md#type-int) expressions.

### <a name="val-divint64"></a>`divInt64`

```sml
val divInt64 : Int64.int t * Int64.int t -> Int64.int t
```

`divInt64 (a, b)` computes integer division on [`Int64.int`](../../basis/sig/INTEGER.md#type-int) expressions.

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : int t -> real t
```

`toReal e` widens an `int` expression to [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-int64toreal"></a>`int64ToReal`

```sml
val int64ToReal : Int64.int t -> real t
```

`int64ToReal e` converts an [`Int64.int`](../../basis/sig/INTEGER.md#type-int) expression to [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-realtoint"></a>`realToInt`

```sml
val realToInt : real t -> int t
```

`realToInt e` truncates a [`real`](../../basis/sig/REAL.md#val-fromint) expression to `int`.

### <a name="val-strconcat"></a>`strConcat`

```sml
val strConcat : string t * string t -> string t
```

`strConcat (a, b)` concatenates two `string` expressions.

### <a name="val-strlen"></a>`strLen`

```sml
val strLen : string t -> int t
```

`strLen e` computes the byte length of `string` expression `e`.

### <a name="val-strupper"></a>`strUpper`

```sml
val strUpper : string t -> string t
```

`strUpper e` converts ASCII letters in `e` to uppercase.

### <a name="val-strlower"></a>`strLower`

```sml
val strLower : string t -> string t
```

`strLower e` converts ASCII letters in `e` to lowercase.

### <a name="val-strcontains"></a>`strContains`

```sml
val strContains : string t * string -> bool t
```

`strContains (e, sub)` is `true` iff `sub` occurs as a substring of `e`.

## 2-Valued &amp; 3-Valued Kleene Comparisons

### <a name="val-eq"></a>`eq`

```sml
val eq : 'a t * 'a t -> bool t
```

`eq (a, b)` compares `a` and `b` using 2-valued equality (nulls return `false`; use [`eqMissing`](#val-eqmissing) for `NULL = NULL`).

### <a name="val-ne"></a>`ne`

```sml
val ne : 'a t * 'a t -> bool t
```

`ne (a, b)` is the 2-valued inequality `a <> b`.

### <a name="val-lt"></a>`lt`

```sml
val lt : 'a t * 'a t -> bool t
```

`lt (a, b)` is the 2-valued ordering test `a < b`.

### <a name="val-le"></a>`le`

```sml
val le : 'a t * 'a t -> bool t
```

`le (a, b)` is the 2-valued ordering test `a <= b`.

### <a name="val-gt"></a>`gt`

```sml
val gt : 'a t * 'a t -> bool t
```

`gt (a, b)` is the 2-valued ordering test `a > b`.

### <a name="val-ge"></a>`ge`

```sml
val ge : 'a t * 'a t -> bool t
```

`ge (a, b)` is the 2-valued ordering test `a >= b`.

### <a name="val-eqmissing"></a>`eqMissing`

```sml
val eqMissing : 'a t * 'a t -> bool t
```

`eqMissing (a, b)` is SQL `IS` / SML [`option`](../../basis/sig/OPTION.md#type-option) equality where `NULL = NULL` is `true`.

### <a name="val-andb"></a>`andb`

```sml
val andb : bool t * bool t -> bool t
```

`andb (a, b)` is 2-valued conjunction (null treated as `false`).

### <a name="val-orb"></a>`orb`

```sml
val orb : bool t * bool t -> bool t
```

`orb (a, b)` is 2-valued disjunction (null treated as `false`).

### <a name="val-notb"></a>`notb`

```sml
val notb : bool t -> bool t
```

`notb a` is 2-valued negation.

### <a name="val-isnull"></a>`isNull`

```sml
val isNull : 'a t -> bool t
```

`isNull e` is `true` iff `e` evaluates to missing.

### <a name="val-isnotnull"></a>`isNotNull`

```sml
val isNotNull : 'a t -> bool t
```

`isNotNull e` is `true` iff `e` evaluates to a non-null value.

### <a name="val-coalesce"></a>`coalesce`

```sml
val coalesce : 'a t * 'a t -> 'a t
```

`coalesce (a, b)` returns `a` when non-null, otherwise `b`.

### <a name="val-coalescelist"></a>`coalesceList`

```sml
val coalesceList : 'a t list -> 'a t
```

`coalesceList es` returns the first non-null expression in `es`.

### <a name="val-isin"></a>`isIn`

```sml
val isIn : 'a t * 'a list -> bool t
```

`isIn (e, xs)` tests whether `e` equals any element of `xs`.

### <a name="val-between"></a>`between`

```sml
val between : 'a t * 'a t * 'a t -> bool t
```

`between (e, lo, hi)` tests `lo <= e <= hi`.

### <a name="val-eq3"></a>`eq3`

```sml
val eq3 : 'a t * 'a t -> bool t
```

`eq3 (a, b)` is 3-valued Kleene equality (null operand yields null).

### <a name="val-ne3"></a>`ne3`

```sml
val ne3 : 'a t * 'a t -> bool t
```

`ne3 (a, b)` is 3-valued Kleene inequality.

### <a name="val-lt3"></a>`lt3`

```sml
val lt3 : 'a t * 'a t -> bool t
```

`lt3 (a, b)` is 3-valued Kleene less-than.

### <a name="val-le3"></a>`le3`

```sml
val le3 : 'a t * 'a t -> bool t
```

`le3 (a, b)` is 3-valued Kleene less-or-equal.

### <a name="val-gt3"></a>`gt3`

```sml
val gt3 : 'a t * 'a t -> bool t
```

`gt3 (a, b)` is 3-valued Kleene greater-than.

### <a name="val-ge3"></a>`ge3`

```sml
val ge3 : 'a t * 'a t -> bool t
```

`ge3 (a, b)` is 3-valued Kleene greater-or-equal.

### <a name="val-and3"></a>`and3`

```sml
val and3 : bool t * bool t -> bool t
```

`and3 (a, b)` is 3-valued Kleene conjunction (`false AND NULL = false`).

### <a name="val-or3"></a>`or3`

```sml
val or3 : bool t * bool t -> bool t
```

`or3 (a, b)` is 3-valued Kleene disjunction (`true OR NULL = true`).

### <a name="val-not3"></a>`not3`

```sml
val not3 : bool t -> bool t
```

`not3 a` is 3-valued Kleene negation (`NOT NULL = NULL`).

### <a name="val-istrue"></a>`isTrue`

```sml
val isTrue : bool t -> bool t
```

`isTrue e` coerces a 3-valued boolean expression to strict 2-valued [`bool`](../../basis/sig/BOOL.md#type-bool) (`NONE -> false`).

## Expression Inspection &amp; Symbolic Operators

### <a name="val-deps"></a>`deps`

```sml
val deps : 'a t -> FdSet.attr_set
```

`deps e` returns the set of column names referenced by `e` (used for projection pruning and Darwen FD propagation).

### <a name="val-selecthints"></a>`selectHints`

```sml
val selectHints : bool t -> FdSet.select_hint list
```

`selectHints e` extracts `ConstEq` and `AttrEq` Darwen FD hints from predicate `e`.

### <a name="val-ispushable"></a>`isPushable`

```sml
val isPushable : 'a t -> bool
```

`isPushable e` is `true` iff `e` contains only pure SQL-translatable AST nodes (no host [`map`](#val-map)/[`mapOpt`](#val-mapopt) closures).

### <a name="val-showexpr"></a>`showExpr`

```sml
val showExpr : 'a t -> string
```

`showExpr e` formats `e` as a human-readable string for `explain` plans.

### <a name="str-ops"></a>`Ops`

Symbolic expression operators for callers defining local infix fixities.

#### <a name="val-ops.op-plus-tilde"></a>`+~`

```sml
val +~ : real t * real t -> real t
```

`+~ (a, b)` is `add (a, b)`.

#### <a name="val-ops.op-minus-tilde"></a>`-~`

```sml
val -~ : real t * real t -> real t
```

`-~ (a, b)` is `sub (a, b)`.

#### <a name="val-ops.op-star-tilde"></a>`*~`

```sml
val *~ : real t * real t -> real t
```

`*~ (a, b)` is `mul (a, b)`.

#### <a name="val-ops.op-slash-tilde"></a>`/~`

```sml
val /~ : real t * real t -> real t
```

`/~ (a, b)` is `divReal (a, b)`.

#### <a name="val-ops.op-gt-tilde"></a>`>~`

```sml
val >~ : real t * real t -> bool t
```

`>~ (a, b)` is `gt (a, b)`.

#### <a name="val-ops.op-lt-tilde"></a>`<~`

```sml
val <~ : real t * real t -> bool t
```

`<~ (a, b)` is `lt (a, b)`.

#### <a name="val-ops.op-gt-eq-tilde"></a>`>=~`

```sml
val >=~ : real t * real t -> bool t
```

`>=~ (a, b)` is `ge (a, b)`.

#### <a name="val-ops.op-lt-eq-tilde"></a>`<=~`

```sml
val <=~ : real t * real t -> bool t
```

`<=~ (a, b)` is `le (a, b)`.

#### <a name="val-ops.op-eq-tilde"></a>`=~`

```sml
val =~ : real t * real t -> bool t
```

`=~ (a, b)` is `eq (a, b)`.

#### <a name="val-ops.op-lt-gt-tilde"></a>`<>~`

```sml
val <>~ : real t * real t -> bool t
```

`<>~ (a, b)` is `ne (a, b)`.

#### <a name="val-ops.op-amp-amp-tilde"></a>`&&~`

```sml
val &&~ : bool t * bool t -> bool t
```

`&&~ (a, b)` is `andb (a, b)`.

#### <a name="val-ops.op-bar-bar-tilde"></a>`||~`

```sml
val ||~ : bool t * bool t -> bool t
```

`||~ (a, b)` is `orb (a, b)`.

#### <a name="val-ops.op-bang-tilde"></a>`!~`

```sml
val !~ : bool t -> bool t
```

`!~ a` is `notb a`.

## Aggregates (Including Relational-OLAP \`FILTER\` &amp; \`GROUPING\`)

### <a name="str-agg"></a>`Agg`

Aggregate combinators for `groupBy`, `groupingSets`, `rollup`, `cube`, and `aggAll`.

#### <a name="type-agg.spec"></a>`spec`

```sml
type spec = agg
```

Aggregate specification type (shared with [`RelExpr.agg`](#type-agg)).

#### <a name="val-agg.outcol"></a>`outCol`

```sml
val outCol : spec -> RelCol.any_col
```

`outCol a` returns the output column witness produced by aggregate `a`.

#### <a name="val-agg.count"></a>`count`

```sml
val count : int RelCol.col -> spec
```

`count out` counts all rows in each group into `int` column `out`.

#### <a name="val-agg.countnonnull"></a>`countNonNull`

```sml
val countNonNull : int RelCol.col * RelCol.any_col -> spec
```

`countNonNull (out, src)` counts non-null values of `src` into `out`.

#### <a name="val-agg.countdistinct"></a>`countDistinct`

```sml
val countDistinct : int RelCol.col * RelCol.any_col -> spec
```

`countDistinct (out, src)` counts distinct non-null values of `src` into `out`.

#### <a name="val-agg.sum"></a>`sum`

```sml
val sum : real RelCol.col * real RelCol.col -> spec
```

`sum (out, src)` sums [`real`](../../basis/sig/REAL.md#val-fromint) column `src` into `out`.

#### <a name="val-agg.sumint"></a>`sumInt`

```sml
val sumInt : int RelCol.col * int RelCol.col -> spec
```

`sumInt (out, src)` sums `int` column `src` into `out`.

#### <a name="val-agg.sumint64"></a>`sumInt64`

```sml
val sumInt64 : Int64.int RelCol.col * Int64.int RelCol.col -> spec
```

`sumInt64 (out, src)` sums [`Int64.int`](../../basis/sig/INTEGER.md#type-int) column `src` into `out`.

#### <a name="val-agg.sumexpr"></a>`sumExpr`

```sml
val sumExpr : real RelCol.col -> real expr -> spec
```

`sumExpr out e` sums [`real`](../../basis/sig/REAL.md#val-fromint) expression `e` into `out`.

#### <a name="val-agg.sumintexpr"></a>`sumIntExpr`

```sml
val sumIntExpr : int RelCol.col -> int expr -> spec
```

`sumIntExpr out e` sums `int` expression `e` into `out`.

#### <a name="val-agg.mean"></a>`mean`

```sml
val mean : real RelCol.col * real RelCol.col -> spec
```

`mean (out, src)` computes the arithmetic mean of [`real`](../../basis/sig/REAL.md#val-fromint) column `src` into `out`.

#### <a name="val-agg.meanexpr"></a>`meanExpr`

```sml
val meanExpr : real RelCol.col -> real expr -> spec
```

`meanExpr out e` computes the arithmetic mean of [`real`](../../basis/sig/REAL.md#val-fromint) expression `e` into `out`.

#### <a name="val-agg.min"></a>`min`

```sml
val min : 'a RelCol.col * 'a RelCol.col -> spec
```

`min (out, src)` computes the minimum value of `src` into `out`.

#### <a name="val-agg.max"></a>`max`

```sml
val max : 'a RelCol.col * 'a RelCol.col -> spec
```

`max (out, src)` computes the maximum value of `src` into `out`.

#### <a name="val-agg.std"></a>`std`

```sml
val std : real RelCol.col * real RelCol.col -> spec
```

`std (out, src)` computes the sample standard deviation of `src` into `out`.

#### <a name="val-agg.var"></a>`var`

```sml
val var : real RelCol.col * real RelCol.col -> spec
```

`var (out, src)` computes the sample variance of `src` into `out`.

#### <a name="val-agg.median"></a>`median`

```sml
val median : real RelCol.col * real RelCol.col -> spec
```

`median (out, src)` computes the median of `src` into `out`.

#### <a name="val-agg.quantile"></a>`quantile`

```sml
val quantile : real RelCol.col * real RelCol.col * real -> spec
```

`quantile (out, src, q)` computes the `q`\-quantile (`0.0 <= q <= 1.0`) of `src` into `out`.

#### <a name="val-agg.first"></a>`first`

```sml
val first : 'a RelCol.col * 'a RelCol.col -> spec
```

`first (out, src)` picks the first non-null value of `src` in the group.

#### <a name="val-agg.last"></a>`last`

```sml
val last : 'a RelCol.col * 'a RelCol.col -> spec
```

`last (out, src)` picks the last non-null value of `src` in the group.

#### <a name="val-agg.collect"></a>`collect`

```sml
val collect : 'a list RelCol.col * 'a RelCol.col -> spec
```

`collect (out, src)` collects non-null values of `src` into a list column `out`.

#### <a name="val-agg.the"></a>`the`

```sml
val the : 'a RelCol.col * 'a RelCol.col -> spec
```

`the (out, src)` asserts every non-null value in the group is identical and returns it, raising [`Domain`](../../basis/sig/GENERAL.md#exn-domain) otherwise.

#### <a name="val-agg.fold"></a>`fold`

```sml
val fold : {out : 'b RelCol.col, src : 'a RelCol.col, init : 'b, step : 'a * 'b -> 'b} -> spec
```

`fold {out, src, init, step}` reduces non-null values of `src` using custom SML accumulator `step`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-agg.fold.out"></a>`out` | `'b RelCol.col` |  |
| <a name="fld-agg.fold.src"></a>`src` | `'a RelCol.col` |  |
| <a name="fld-agg.fold.init"></a>`init` | `'b` |  |
| <a name="fld-agg.fold.step"></a>`step` | `'a * 'b -> 'b` |  |

#### <a name="val-agg.foldexpr"></a>`foldExpr`

```sml
val foldExpr : {out : 'b RelCol.col, expr : 'a expr, init : 'b, step : 'a * 'b -> 'b} -> spec
```

`foldExpr {out, expr, init, step}` reduces non-null values of expression `expr` using `step`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-agg.foldexpr.out"></a>`out` | `'b RelCol.col` |  |
| <a name="fld-agg.foldexpr.expr"></a>`expr` | `'a expr` |  |
| <a name="fld-agg.foldexpr.init"></a>`init` | `'b` |  |
| <a name="fld-agg.foldexpr.step"></a>`step` | `'a * 'b -> 'b` |  |

#### <a name="val-agg.filter"></a>`filter`

```sml
val filter : bool expr * spec -> spec
```

`filter (pred, a)` evaluates aggregate `a` only over rows in each group satisfying `pred` (SQL `FILTER (WHERE ...)`).

#### <a name="val-agg.grouping"></a>`grouping`

```sml
val grouping : int RelCol.col * RelCol.any_col list -> spec
```

`grouping (out, cols)` emits the SQL `GROUPING` subtotal bitmask into `out` (`1` where rolled up, `0` where active).

## Sort Orders &amp; As-Of Directions

### <a name="str-order"></a>`Order`

Sort and as-of join direction combinators.

#### <a name="type-order.sort_spec"></a>`sort_spec`

```sml
type sort_spec = sort_spec
```

Sort order specification (shared with [`RelExpr.sort_spec`](#type-sort_spec)).

#### <a name="type-order.asof_dir"></a>`asof_dir`

```sml
type 'k asof_dir = 'k asof_dir
```

As-of join direction (shared with [`RelExpr.asof_dir`](#type-asof_dir)).

#### <a name="val-order.asc"></a>`asc`

```sml
val asc : 'a RelCol.col -> sort_spec
```

`asc c` sorts column `c` ascending with nulls first.

#### <a name="val-order.desc"></a>`desc`

```sml
val desc : 'a RelCol.col -> sort_spec
```

`desc c` sorts column `c` descending with nulls last.

#### <a name="val-order.ascnullslast"></a>`ascNullsLast`

```sml
val ascNullsLast : 'a RelCol.col -> sort_spec
```

`ascNullsLast c` sorts column `c` ascending with nulls last.

#### <a name="val-order.descnullsfirst"></a>`descNullsFirst`

```sml
val descNullsFirst : 'a RelCol.col -> sort_spec
```

`descNullsFirst c` sorts column `c` descending with nulls first.

#### <a name="val-order.backward"></a>`backward`

```sml
val backward : 'k asof_dir
```

Matches the greatest right key `<=` left key.

#### <a name="val-order.forward"></a>`forward`

```sml
val forward : 'k asof_dir
```

Matches the least right key `>=` left key.

#### <a name="val-order.nearest"></a>`nearest`

```sml
val nearest : ('k * 'k -> real) -> 'k asof_dir
```

`nearest dist` matches the closest right key under distance metric `dist`.

#### <a name="val-order.withtolerance"></a>`withTolerance`

```sml
val withTolerance : 'k asof_dir * ('k * 'k -> bool) -> 'k asof_dir
```

`withTolerance (dir, ok)` restricts as-of matches to key pairs satisfying `ok (leftKey, rightKey)`.

## Single-Pass Window Specifications

### <a name="str-win"></a>`Win`

Partitioned window function combinators evaluated in a single pass per partition.

#### <a name="type-win.rolling_op"></a>`rolling_op`

```sml
datatype rolling_op = datatype rolling_op
```

Rolling operator tag (shared with [`RelExpr.rolling_op`](#type-rolling_op)).

#### <a name="type-win.spec"></a>`spec`

```sml
type spec = win_spec
```

Window specification (shared with [`RelExpr.win_spec`](#type-win_spec)).

#### <a name="val-win.rownumber"></a>`rowNumber`

```sml
val rowNumber : int RelCol.col -> spec
```

`rowNumber out` assigns 1-based row numbers within each partition.

#### <a name="val-win.rank"></a>`rank`

```sml
val rank : int RelCol.col -> spec
```

`rank out` assigns standard competition ranks with gaps on ties.

#### <a name="val-win.denserank"></a>`denseRank`

```sml
val denseRank : int RelCol.col -> spec
```

`denseRank out` assigns dense ranks without gaps on ties.

#### <a name="val-win.ntile"></a>`ntile`

```sml
val ntile : int RelCol.col * int -> spec
```

`ntile (out, buckets)` divides each partition into `buckets` nearly equal 1-based tiles.

#### <a name="val-win.percentrank"></a>`percentRank`

```sml
val percentRank : real RelCol.col -> spec
```

`percentRank out` computes `(rank - 1) / (n - 1)` in `[0.0, 1.0]`.

#### <a name="val-win.cumedist"></a>`cumeDist`

```sml
val cumeDist : real RelCol.col -> spec
```

`cumeDist out` computes cumulative distribution `peers_up_to_row / n`.

#### <a name="val-win.lag"></a>`lag`

```sml
val lag : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec
```

`lag {out, src, offset, default}` reads `src` from `offset` rows earlier in the partition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-win.lag.out"></a>`out` | `'a RelCol.col` |  |
| <a name="fld-win.lag.src"></a>`src` | `'a RelCol.col` |  |
| <a name="fld-win.lag.offset"></a>`offset` | `int` |  |
| <a name="fld-win.lag.default"></a>`default` | `'a option` |  |

#### <a name="val-win.lead"></a>`lead`

```sml
val lead : {out : 'a RelCol.col, src : 'a RelCol.col, offset : int, default : 'a option} -> spec
```

`lead {out, src, offset, default}` reads `src` from `offset` rows later in the partition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-win.lead.out"></a>`out` | `'a RelCol.col` |  |
| <a name="fld-win.lead.src"></a>`src` | `'a RelCol.col` |  |
| <a name="fld-win.lead.offset"></a>`offset` | `int` |  |
| <a name="fld-win.lead.default"></a>`default` | `'a option` |  |

#### <a name="val-win.cumsum"></a>`cumsum`

```sml
val cumsum : real RelCol.col * real RelCol.col -> spec
```

`cumsum (out, src)` computes the cumulative sum of [`real`](../../basis/sig/REAL.md#val-fromint) column `src`.

#### <a name="val-win.cumsumint"></a>`cumsumInt`

```sml
val cumsumInt : int RelCol.col * int RelCol.col -> spec
```

`cumsumInt (out, src)` computes the cumulative sum of `int` column `src`.

#### <a name="val-win.cumprod"></a>`cumprod`

```sml
val cumprod : real RelCol.col * real RelCol.col -> spec
```

`cumprod (out, src)` computes the cumulative product of [`real`](../../basis/sig/REAL.md#val-fromint) column `src`.

#### <a name="val-win.cummin"></a>`cummin`

```sml
val cummin : 'a RelCol.col * 'a RelCol.col -> spec
```

`cummin (out, src)` computes the running minimum of `src`.

#### <a name="val-win.cummax"></a>`cummax`

```sml
val cummax : 'a RelCol.col * 'a RelCol.col -> spec
```

`cummax (out, src)` computes the running maximum of `src`.

#### <a name="val-win.rolling"></a>`rolling`

```sml
val rolling : {out : real RelCol.col, src : real RelCol.col, windowSize : int,
               minPeriods : int, aggOp : rolling_op} -> spec
```

`rolling {out, src, windowSize, minPeriods, aggOp}` computes a trailing count-based rolling aggregate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-win.rolling.out"></a>`out` | `real RelCol.col` |  |
| <a name="fld-win.rolling.src"></a>`src` | `real RelCol.col` |  |
| <a name="fld-win.rolling.windowsize"></a>`windowSize` | `int` |  |
| <a name="fld-win.rolling.minperiods"></a>`minPeriods` | `int` |  |
| <a name="fld-win.rolling.aggop"></a>`aggOp` | `rolling_op` |  |

#### <a name="val-win.rollingrange"></a>`rollingRange`

```sml
val rollingRange : {out : real RelCol.col, src : real RelCol.col, by : 'k RelCol.col,
                    inWindow : 'k * 'k -> bool, aggOp : rolling_op} -> spec
```

`rollingRange {out, src, by, inWindow, aggOp}` computes a trailing range-based rolling aggregate over monotonic key `by`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-win.rollingrange.out"></a>`out` | `real RelCol.col` |  |
| <a name="fld-win.rollingrange.src"></a>`src` | `real RelCol.col` |  |
| <a name="fld-win.rollingrange.by"></a>`by` | `'k RelCol.col` |  |
| <a name="fld-win.rollingrange.inwindow"></a>`inWindow` | `'k * 'k -> bool` |  |
| <a name="fld-win.rollingrange.aggop"></a>`aggOp` | `rolling_op` |  |

---

<sub>Generated by runedoc from lib/relation/rel\_expr\_sig.sml; do not edit.</sub>
