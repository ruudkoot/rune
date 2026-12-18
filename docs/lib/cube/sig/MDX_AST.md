# signature MDX_AST

[Cube](../README.md) &rsaquo; Databases &rsaquo; **MDX_AST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/cube/mdx\_ast\_sig.sml](../../../../lib/cube/mdx_ast_sig.sml) |

## Synopsis

```sml
signature MDX_AST
structure MdxAst :> MDX_AST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdxAst`](../str/MdxAst.md) | Reified SSAS 2005+ / Mondrian 3/4 MDX abstract syntax tree and lossless canonical formatter / Pretty document layout. | [lib/cube/mdx\_ast.sml](../../../../lib/cube/mdx_ast.sml) |

Reified SSAS 2005+ / Mondrian 3/4 MDX abstract syntax tree covering
multi-axis `SELECT` (with subselects, `NON EMPTY`, `HAVING`, `WHERE`),
`WITH MEMBER` / `WITH SET` / `WITH CELL CALCULATION`, pass-based
`SCOPE`/`FREEZE`/`THIS` scripts, `DRILLTHROUGH`, and `UPDATE CUBE`
writeback statements, plus lossless canonical formatting.

## Contents

[Identifiers, Axes &amp; Operators](#identifiers-axes--operators) &middot;
[Expressions, Clauses &amp; Statements](#expressions-clauses--statements) &middot;
[Helpers &amp; Canonical Formatting](#helpers--canonical-formatting)

## Interface

<pre>
signature MDX_AST =
sig
  datatype <a href="#type-mun_segment">mun_segment</a> =
      <a href="#con-segname">SegName</a> of string
    | <a href="#con-segkey">SegKey</a> of string list
  datatype <a href="#type-axis_id">axis_id</a> =
      <a href="#con-axiscolumns">AxisColumns</a>
    | <a href="#con-axisrows">AxisRows</a>
    | <a href="#con-axispages">AxisPages</a>
    | <a href="#con-axischapters">AxisChapters</a>
    | <a href="#con-axissections">AxisSections</a>
    | <a href="#con-axisnum">AxisNum</a> of int
  datatype <a href="#type-un_op">un_op</a> =
      <a href="#con-unneg">UnNeg</a>
    | <a href="#con-unpos">UnPos</a>
    | <a href="#con-unnot">UnNot</a>
  datatype <a href="#type-bin_op">bin_op</a> =
      <a href="#con-binadd">BinAdd</a> | <a href="#con-binsub">BinSub</a> | <a href="#con-binmul">BinMul</a> | <a href="#con-bindiv">BinDiv</a> | <a href="#con-binpow">BinPow</a>
    | <a href="#con-binconcat">BinConcat</a>
    | <a href="#con-bineq">BinEq</a> | <a href="#con-binne">BinNe</a> | <a href="#con-binlt">BinLt</a> | <a href="#con-binle">BinLe</a> | <a href="#con-bingt">BinGt</a> | <a href="#con-binge">BinGe</a> | <a href="#con-binis">BinIs</a>
    | <a href="#con-binand">BinAnd</a> | <a href="#con-binor">BinOr</a> | <a href="#con-binxor">BinXor</a>
    | <a href="#con-bincrossjoin">BinCrossJoin</a>
    | <a href="#con-binrange">BinRange</a>
  datatype <a href="#type-alloc_mode">alloc_mode</a> =
      <a href="#con-useequalallocation">UseEqualAllocation</a>
    | <a href="#con-useequalincrement">UseEqualIncrement</a>
    | <a href="#con-useweightedallocation">UseWeightedAllocation</a>
    | <a href="#con-useweightedincrement">UseWeightedIncrement</a>
  datatype <a href="#type-expr">expr</a> =
      <a href="#con-litval">LitVal</a> of CubeVal.cell_val
    | <a href="#con-munref">MunRef</a> of mun_segment list
    | <a href="#con-tupleexpr">TupleExpr</a> of expr list
    | <a href="#con-setexpr">SetExpr</a> of expr list
    | <a href="#con-unop">UnOp</a> of un_op * expr
    | <a href="#con-binop">BinOp</a> of bin_op * expr * expr
    | <a href="#con-dotprop">DotProp</a> of expr * string
    | <a href="#con-methodcall">MethodCall</a> of expr * string * expr list
    | <a href="#con-funccall">FuncCall</a> of string * expr list
    | <a href="#con-iifexpr">IIfExpr</a> of expr * expr * expr
    | <a href="#con-casesimple">CaseSimple</a> of expr * (expr * expr) list * expr option
    | <a href="#con-casesearched">CaseSearched</a> of (expr * expr) list * expr option
    | <a href="#con-thisref">ThisRef</a>
  datatype <a href="#type-with_item">with_item</a> =
      <a href="#con-withmember">WithMember</a> of {
        <a href="#fld-withmember.mun">mun</a> : mun_segment list,
        <a href="#fld-withmember.expr">expr</a> : expr,
        <a href="#fld-withmember.solveorder">solveOrder</a> : int option,
        <a href="#fld-withmember.formatstring">formatString</a> : string option,
        <a href="#fld-withmember.nonemptybehavior">nonEmptyBehavior</a> : string list,
        <a href="#fld-withmember.props">props</a> : (string * expr) list
      }
    | <a href="#con-withset">WithSet</a> of {
        <a href="#fld-withset.name">name</a> : mun_segment list,
        <a href="#fld-withset.expr">expr</a> : expr
      }
    | <a href="#con-withcellcalc">WithCellCalc</a> of {
        <a href="#fld-withcellcalc.name">name</a> : string,
        <a href="#fld-withcellcalc.subcube">subcube</a> : expr list,
        <a href="#fld-withcellcalc.expr">expr</a> : expr,
        <a href="#fld-withcellcalc.solveorder">solveOrder</a> : int option,
        <a href="#fld-withcellcalc.calcpassnumber">calcPassNumber</a> : int option,
        <a href="#fld-withcellcalc.calcpassdepth">calcPassDepth</a> : int option,
        <a href="#fld-withcellcalc.condition">condition</a> : expr option,
        <a href="#fld-withcellcalc.formatstring">formatString</a> : string option
      }
  type <a href="#type-axis_spec">axis_spec</a> = {
    <a href="#fld-axis_spec.axis">axis</a> : axis_id,
    <a href="#fld-axis_spec.nonempty">nonEmpty</a> : bool,
    <a href="#fld-axis_spec.expr">expr</a> : expr,
    <a href="#fld-axis_spec.having">having</a> : expr option,
    <a href="#fld-axis_spec.dimprops">dimProps</a> : mun_segment list list
  }
  datatype <a href="#type-cube_source">cube_source</a> =
      <a href="#con-fromcube">FromCube</a> of string
    | <a href="#con-fromsubselect">FromSubselect</a> of select_query
  and <a href="#type-select_query">select_query</a> = <a href="#con-selectquery">SelectQuery</a> of {
    <a href="#fld-selectquery.withitems">withItems</a> : with_item list,
    <a href="#fld-selectquery.axes">axes</a> : axis_spec list,
    <a href="#fld-selectquery.from">from</a> : cube_source,
    <a href="#fld-selectquery.whereslicer">whereSlicer</a> : expr option,
    <a href="#fld-selectquery.cellprops">cellProps</a> : string list
  }
  type <a href="#type-writeback_assign">writeback_assign</a> = {
    <a href="#fld-writeback_assign.tuple">tuple</a> : expr,
    <a href="#fld-writeback_assign.value">value</a> : expr,
    <a href="#fld-writeback_assign.alloc">alloc</a> : alloc_mode,
    <a href="#fld-writeback_assign.weightexpr">weightExpr</a> : expr option
  }
  datatype <a href="#type-statement">statement</a> =
      <a href="#con-selectstmt">SelectStmt</a> of select_query
    | <a href="#con-drillthroughstmt">DrillthroughStmt</a> of {
        <a href="#fld-drillthroughstmt.maxrows">maxRows</a> : int option,
        <a href="#fld-drillthroughstmt.firstrowset">firstRowset</a> : int option,
        <a href="#fld-drillthroughstmt.query">query</a> : select_query,
        <a href="#fld-drillthroughstmt.returncols">returnCols</a> : mun_segment list list
      }
    | <a href="#con-updatecubestmt">UpdateCubeStmt</a> of {
        <a href="#fld-updatecubestmt.cubename">cubeName</a> : string,
        <a href="#fld-updatecubestmt.assignments">assignments</a> : writeback_assign list
      }
  datatype <a href="#type-script_stmt">script_stmt</a> =
      <a href="#con-calculatestmt">CalculateStmt</a>
    | <a href="#con-scopestmt">ScopeStmt</a> of {<a href="#fld-scopestmt.subcube">subcube</a> : expr list, <a href="#fld-scopestmt.body">body</a> : script_stmt list}
    | <a href="#con-assignstmt">AssignStmt</a> of {<a href="#fld-assignstmt.target">target</a> : expr option, <a href="#fld-assignstmt.expr">expr</a> : expr}
    | <a href="#con-freezestmt">FreezeStmt</a> of expr list
    | <a href="#con-creatememberstmt">CreateMemberStmt</a> of {
        <a href="#fld-creatememberstmt.mun">mun</a> : mun_segment list,
        <a href="#fld-creatememberstmt.expr">expr</a> : expr,
        <a href="#fld-creatememberstmt.solveorder">solveOrder</a> : int option,
        <a href="#fld-creatememberstmt.formatstring">formatString</a> : string option
      }
    | <a href="#con-createsetstmt">CreateSetStmt</a> of {
        <a href="#fld-createsetstmt.name">name</a> : mun_segment list,
        <a href="#fld-createsetstmt.expr">expr</a> : expr
      }
  val <a href="#val-axisordinal">axisOrdinal</a> : axis_id -&gt; int
  val <a href="#val-axisfromordinal">axisFromOrdinal</a> : int -&gt; axis_id
  val <a href="#val-muntostring">munToString</a> : mun_segment list -&gt; string
  val <a href="#val-exprtostring">exprToString</a> : expr -&gt; string
  val <a href="#val-querytostring">queryToString</a> : select_query -&gt; string
  val <a href="#val-stmttostring">stmtToString</a> : statement -&gt; string
  val <a href="#val-scripttostring">scriptToString</a> : script_stmt list -&gt; string
  val <a href="#val-stmttodoc">stmtToDoc</a> : statement -&gt; unit Pretty.doc
end
</pre>

## Identifiers, Axes &amp; Operators

### <a name="type-mun_segment"></a>`mun_segment`

```sml
datatype mun_segment =
    SegName of string
  | SegKey of string list
```

One segment of a bracketed or unbracketed MDX unique name (including `&[key]` key references).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-segname"></a>`SegName` | `string` | Named segment such as `[Geography]` or `[USA]`. |
| <a name="con-segkey"></a>`SegKey` | `string list` | Key-based lookup segment such as `&[2026]` or composite `&[2026]&[1]`. |

### <a name="type-axis_id"></a>`axis_id`

```sml
datatype axis_id =
    AxisColumns
  | AxisRows
  | AxisPages
  | AxisChapters
  | AxisSections
  | AxisNum of int
```

Query axis identifier (`COLUMNS` \= 0, `ROWS` \= 1, `PAGES` \= 2, `CHAPTERS` \= 3, `SECTIONS` \= 4, or `AXIS(n)`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-axiscolumns"></a>`AxisColumns` |  | Axis 0 (`ON COLUMNS`). |
| <a name="con-axisrows"></a>`AxisRows` |  | Axis 1 (`ON ROWS`). |
| <a name="con-axispages"></a>`AxisPages` |  | Axis 2 (`ON PAGES`). |
| <a name="con-axischapters"></a>`AxisChapters` |  | Axis 3 (`ON CHAPTERS`). |
| <a name="con-axissections"></a>`AxisSections` |  | Axis 4 (`ON SECTIONS`). |
| <a name="con-axisnum"></a>`AxisNum` | `int` | General axis `AXIS(n)` (`n >= 0`). |

### <a name="type-un_op"></a>`un_op`

```sml
datatype un_op =
    UnNeg
  | UnPos
  | UnNot
```

Unary MDX expression operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unneg"></a>`UnNeg` |  | Unary `-`. |
| <a name="con-unpos"></a>`UnPos` |  | Unary `+`. |
| <a name="con-unnot"></a>`UnNot` |  | Logical `NOT`. |

### <a name="type-bin_op"></a>`bin_op`

```sml
datatype bin_op =
    BinAdd | BinSub | BinMul | BinDiv | BinPow
  | BinConcat
  | BinEq | BinNe | BinLt | BinLe | BinGt | BinGe | BinIs
  | BinAnd | BinOr | BinXor
  | BinCrossJoin
  | BinRange
```

Binary MDX expression operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-binadd"></a>`BinAdd` |  |  |
| <a name="con-binsub"></a>`BinSub` |  |  |
| <a name="con-binmul"></a>`BinMul` |  |  |
| <a name="con-bindiv"></a>`BinDiv` |  |  |
| <a name="con-binpow"></a>`BinPow` |  |  |
| <a name="con-binconcat"></a>`BinConcat` |  | String concatenation `+` / `\|\|`. |
| <a name="con-bineq"></a>`BinEq` |  |  |
| <a name="con-binne"></a>`BinNe` |  |  |
| <a name="con-binlt"></a>`BinLt` |  |  |
| <a name="con-binle"></a>`BinLe` |  |  |
| <a name="con-bingt"></a>`BinGt` |  |  |
| <a name="con-binge"></a>`BinGe` |  |  |
| <a name="con-binis"></a>`BinIs` |  |  |
| <a name="con-binand"></a>`BinAnd` |  |  |
| <a name="con-binor"></a>`BinOr` |  |  |
| <a name="con-binxor"></a>`BinXor` |  |  |
| <a name="con-bincrossjoin"></a>`BinCrossJoin` |  | `*` set crossjoin operator. |
| <a name="con-binrange"></a>`BinRange` |  | `:` member range operator. |

### <a name="type-alloc_mode"></a>`alloc_mode`

```sml
datatype alloc_mode =
    UseEqualAllocation
  | UseEqualIncrement
  | UseWeightedAllocation
  | UseWeightedIncrement
```

Writeback allocation policy for `UPDATE CUBE`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-useequalallocation"></a>`UseEqualAllocation` |  | `USE_EQUAL_ALLOCATION`: divide target evenly across leaves. |
| <a name="con-useequalincrement"></a>`UseEqualIncrement` |  | `USE_EQUAL_INCREMENT`: add delta evenly across leaves. |
| <a name="con-useweightedallocation"></a>`UseWeightedAllocation` |  | `USE_WEIGHTED_ALLOCATION [BY expr]`: allocate target proportionally. |
| <a name="con-useweightedincrement"></a>`UseWeightedIncrement` |  | `USE_WEIGHTED_INCREMENT [BY expr]`: distribute delta proportionally. |

## Expressions, Clauses &amp; Statements

### <a name="type-expr"></a>`expr`

```sml
datatype expr =
    LitVal of CubeVal.cell_val
  | MunRef of mun_segment list
  | TupleExpr of expr list
  | SetExpr of expr list
  | UnOp of un_op * expr
  | BinOp of bin_op * expr * expr
  | DotProp of expr * string
  | MethodCall of expr * string * expr list
  | FuncCall of string * expr list
  | IIfExpr of expr * expr * expr
  | CaseSimple of expr * (expr * expr) list * expr option
  | CaseSearched of (expr * expr) list * expr option
  | ThisRef
```

MDX value, member, tuple, or set expression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-litval"></a>`LitVal` | `CubeVal.cell_val` | Literal numeric, string, bool, date, or `Empty`. |
| <a name="con-munref"></a>`MunRef` | `mun_segment list` | Qualified or unqualified identifier / MUN path. |
| <a name="con-tupleexpr"></a>`TupleExpr` | `expr list` | Explicit tuple `(e1, e2, ...)`. |
| <a name="con-setexpr"></a>`SetExpr` | `expr list` | Explicit set `{e1, e2, ...}`. |
| <a name="con-unop"></a>`UnOp` | `un_op * expr` | Unary operator application. |
| <a name="con-binop"></a>`BinOp` | `bin_op * expr * expr` | Binary operator application. |
| <a name="con-dotprop"></a>`DotProp` | `expr * string` | Postfix property access `e.Children`, `e.Parent`, `e.Members`. |
| <a name="con-methodcall"></a>`MethodCall` | `expr * string * expr list` | Postfix method call `e.Lag(1)`, `e.Properties("Key")`. |
| <a name="con-funccall"></a>`FuncCall` | `string * expr list` | Standard or user function call `TopCount(...)`, `YTD(...)`. |
| <a name="con-iifexpr"></a>`IIfExpr` | `expr * expr * expr` | `IIf(cond, thenExpr, elseExpr)`. |
| <a name="con-casesimple"></a>`CaseSimple` | `expr * (expr * expr) list * expr option` | `CASE e WHEN v THEN r ... ELSE d END`. |
| <a name="con-casesearched"></a>`CaseSearched` | `(expr * expr) list * expr option` | `CASE WHEN p THEN r ... ELSE d END`. |
| <a name="con-thisref"></a>`ThisRef` |  | `THIS` subcube cell reference inside `SCOPE` scripts. |

### <a name="type-with_item"></a>`with_item`

```sml
datatype with_item =
    WithMember of {
      mun : mun_segment list,
      expr : expr,
      solveOrder : int option,
      formatString : string option,
      nonEmptyBehavior : string list,
      props : (string * expr) list
    }
  | WithSet of {
      name : mun_segment list,
      expr : expr
    }
  | WithCellCalc of {
      name : string,
      subcube : expr list,
      expr : expr,
      solveOrder : int option,
      calcPassNumber : int option,
      calcPassDepth : int option,
      condition : expr option,
      formatString : string option
    }
```

`WITH` clause item (calculated member, named set, or cell calculation).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-withmember"></a>`WithMember` | `{ mun : mun_segment list, expr : expr, solveOrder : int option, formatString : string option, nonEmptyBehavior : string list, props : (string * expr) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withmember.mun"></a>`mun` | `mun_segment list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withmember.expr"></a>`expr` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withmember.solveorder"></a>`solveOrder` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withmember.formatstring"></a>`formatString` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withmember.nonemptybehavior"></a>`nonEmptyBehavior` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withmember.props"></a>`props` | `(string * expr) list` |  |
| <a name="con-withset"></a>`WithSet` | `{ name : mun_segment list, expr : expr }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withset.name"></a>`name` | `mun_segment list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withset.expr"></a>`expr` | `expr` |  |
| <a name="con-withcellcalc"></a>`WithCellCalc` | `{ name : string, subcube : expr list, expr : expr, solveOrder : int option, calcPassNumber : int option, calcPassDepth : int option, condition : expr option, formatString : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.subcube"></a>`subcube` | `expr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.expr"></a>`expr` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.solveorder"></a>`solveOrder` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.calcpassnumber"></a>`calcPassNumber` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.calcpassdepth"></a>`calcPassDepth` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.condition"></a>`condition` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-withcellcalc.formatstring"></a>`formatString` | `string option` |  |

### <a name="type-axis_spec"></a>`axis_spec`

```sml
type axis_spec = {
  axis : axis_id,
  nonEmpty : bool,
  expr : expr,
  having : expr option,
  dimProps : mun_segment list list
}
```

Single query axis clause (`[NON EMPTY] <setExpr> [HAVING <pred>] [DIMENSION PROPERTIES ...] ON <axis>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis_spec.axis"></a>`axis` | `axis_id` |  |
| <a name="fld-axis_spec.nonempty"></a>`nonEmpty` | `bool` |  |
| <a name="fld-axis_spec.expr"></a>`expr` | `expr` |  |
| <a name="fld-axis_spec.having"></a>`having` | `expr option` |  |
| <a name="fld-axis_spec.dimprops"></a>`dimProps` | `mun_segment list list` |  |

### <a name="type-cube_source"></a>`cube_source`

```sml
datatype cube_source =
    FromCube of string
  | FromSubselect of select_query
```

`FROM` target: named cube or nested MDX subselect `FROM (SELECT ...)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fromcube"></a>`FromCube` | `string` |  |
| <a name="con-fromsubselect"></a>`FromSubselect` | `select_query` |  |

### <a name="type-select_query"></a>`select_query`

```sml
datatype select_query = SelectQuery of {
  withItems : with_item list,
  axes : axis_spec list,
  from : cube_source,
  whereSlicer : expr option,
  cellProps : string list
}
```

Complete MDX `SELECT` query.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-selectquery"></a>`SelectQuery` | `{ withItems : with_item list, axes : axis_spec list, from : cube_source, whereSlicer : expr option, cellProps : string list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectquery.withitems"></a>`withItems` | `with_item list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectquery.axes"></a>`axes` | `axis_spec list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectquery.from"></a>`from` | `cube_source` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectquery.whereslicer"></a>`whereSlicer` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectquery.cellprops"></a>`cellProps` | `string list` |  |

### <a name="type-writeback_assign"></a>`writeback_assign`

```sml
type writeback_assign = {
  tuple : expr,
  value : expr,
  alloc : alloc_mode,
  weightExpr : expr option
}
```

Single cell assignment inside `UPDATE CUBE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeback_assign.tuple"></a>`tuple` | `expr` |  |
| <a name="fld-writeback_assign.value"></a>`value` | `expr` |  |
| <a name="fld-writeback_assign.alloc"></a>`alloc` | `alloc_mode` |  |
| <a name="fld-writeback_assign.weightexpr"></a>`weightExpr` | `expr option` |  |

### <a name="type-statement"></a>`statement`

```sml
datatype statement =
    SelectStmt of select_query
  | DrillthroughStmt of {
      maxRows : int option,
      firstRowset : int option,
      query : select_query,
      returnCols : mun_segment list list
    }
  | UpdateCubeStmt of {
      cubeName : string,
      assignments : writeback_assign list
    }
```

Top-level executable MDX statement (`SELECT`, `DRILLTHROUGH`, or `UPDATE CUBE`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-selectstmt"></a>`SelectStmt` | `select_query` |  |
| <a name="con-drillthroughstmt"></a>`DrillthroughStmt` | `{ maxRows : int option, firstRowset : int option, query : select_query, returnCols : mun_segment list list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughstmt.maxrows"></a>`maxRows` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughstmt.firstrowset"></a>`firstRowset` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughstmt.query"></a>`query` | `select_query` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughstmt.returncols"></a>`returnCols` | `mun_segment list list` |  |
| <a name="con-updatecubestmt"></a>`UpdateCubeStmt` | `{ cubeName : string, assignments : writeback_assign list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatecubestmt.cubename"></a>`cubeName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatecubestmt.assignments"></a>`assignments` | `writeback_assign list` |  |

### <a name="type-script_stmt"></a>`script_stmt`

```sml
datatype script_stmt =
    CalculateStmt
  | ScopeStmt of {subcube : expr list, body : script_stmt list}
  | AssignStmt of {target : expr option, expr : expr}
  | FreezeStmt of expr list
  | CreateMemberStmt of {
      mun : mun_segment list,
      expr : expr,
      solveOrder : int option,
      formatString : string option
    }
  | CreateSetStmt of {
      name : mun_segment list,
      expr : expr
    }
```

Statement inside a pass-based MDX cube script (`CALCULATE`, `SCOPE`, `FREEZE`, `CREATE MEMBER`/`SET`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-calculatestmt"></a>`CalculateStmt` |  |  |
| <a name="con-scopestmt"></a>`ScopeStmt` | `{subcube : expr list, body : script_stmt list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scopestmt.subcube"></a>`subcube` | `expr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scopestmt.body"></a>`body` | `script_stmt list` |  |
| <a name="con-assignstmt"></a>`AssignStmt` | `{target : expr option, expr : expr}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-assignstmt.target"></a>`target` | `expr option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-assignstmt.expr"></a>`expr` | `expr` |  |
| <a name="con-freezestmt"></a>`FreezeStmt` | `expr list` |  |
| <a name="con-creatememberstmt"></a>`CreateMemberStmt` | `{ mun : mun_segment list, expr : expr, solveOrder : int option, formatString : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creatememberstmt.mun"></a>`mun` | `mun_segment list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creatememberstmt.expr"></a>`expr` | `expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creatememberstmt.solveorder"></a>`solveOrder` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creatememberstmt.formatstring"></a>`formatString` | `string option` |  |
| <a name="con-createsetstmt"></a>`CreateSetStmt` | `{ name : mun_segment list, expr : expr }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-createsetstmt.name"></a>`name` | `mun_segment list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-createsetstmt.expr"></a>`expr` | `expr` |  |

## Helpers &amp; Canonical Formatting

### <a name="val-axisordinal"></a>`axisOrdinal`

```sml
val axisOrdinal : axis_id -> int
```

`axisOrdinal a` returns the 0-based integer ordinal of axis `a`.

### <a name="val-axisfromordinal"></a>`axisFromOrdinal`

```sml
val axisFromOrdinal : int -> axis_id
```

`axisFromOrdinal n` maps `0..4` to named axes and `n >= 5` to `AxisNum n`.

### <a name="val-muntostring"></a>`munToString`

```sml
val munToString : mun_segment list -> string
```

`munToString segs` formats `segs` as canonical bracketed MDX `[a].[b].&[k]`.

### <a name="val-exprtostring"></a>`exprToString`

```sml
val exprToString : expr -> string
```

`exprToString e` formats MDX expression `e` canonically.

### <a name="val-querytostring"></a>`queryToString`

```sml
val queryToString : select_query -> string
```

`queryToString q` formats [`select_query`](#type-select_query) `q` as valid round-trippable MDX text.

### <a name="val-stmttostring"></a>`stmtToString`

```sml
val stmtToString : statement -> string
```

`stmtToString s` formats any [`statement`](#type-statement) (`SELECT`, `DRILLTHROUGH`, `UPDATE CUBE`) as MDX text.

### <a name="val-scripttostring"></a>`scriptToString`

```sml
val scriptToString : script_stmt list -> string
```

`scriptToString stmts` formats a pass-based MDX cube script as MDX text.

### <a name="val-stmttodoc"></a>`stmtToDoc`

```sml
val stmtToDoc : statement -> unit Pretty.doc
```

`stmtToDoc s` lays out statement `s` as an indented `unit Pretty.doc`.

---

<sub>Generated by runedoc from lib/cube/mdx\_ast\_sig.sml; do not edit.</sub>
