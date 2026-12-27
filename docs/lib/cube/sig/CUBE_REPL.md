# signature CUBE_REPL

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_repl\_sig.sml](../../../../lib/cube/cube_repl_sig.sml) |

## Synopsis

```sml
signature CUBE_REPL
structure CubeRepl :> CUBE_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeRepl`](../str/CubeRepl.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`Cube.t`](../sig/CUBE.md#type-t), [`CellSet.t`](../sig/CELL_SET.md#type-t), [`MdxAst.statement`](../sig/MDX_AST.md#type-statement), and [`CubePlan.t`](../sig/CUBE_PLAN.md#type-t) activated upon `rune-repl --library cube` or `:load cube`. | [lib/cube/cube\_repl.sml](../../../../lib/cube/cube_repl.sml) |

Display-only REPL configuration and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter)
hooks for [`Cube.t`](../sig/CUBE.md#type-t), [`CellSet.t`](../sig/CELL_SET.md#type-t), [`MdxAst.statement`](../sig/MDX_AST.md#type-statement), and [`CubePlan.t`](../sig/CUBE_PLAN.md#type-t)
activated upon `rune-repl --library cube` or `:load cube`.

**Equivalents** `atoti` / `Microsoft SSAS` / `Mondrian` REPL pivot printers.

## Interface

<pre>
signature CUBE_REPL =
sig
  type <a href="#type-print_options">print_options</a> = CubeFmt.options
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-maxrows">maxRows</a> : int ref
  val <a href="#val-maxcols">maxCols</a> : int ref
  val <a href="#val-maxcellwidth">maxCellWidth</a> : int ref
  val <a href="#val-ascii">ascii</a> : bool ref
  val <a href="#val-showslicer">showSlicer</a> : bool ref
  val <a href="#val-showstats">showStats</a> : bool ref
  val <a href="#val-indenthierarchy">indentHierarchy</a> : bool ref
  val <a href="#val-prettycube">prettyCube</a> : int -&gt; Cube.t -&gt; Compiler.pretty
  val <a href="#val-prettycellset">prettyCellSet</a> : int -&gt; CellSet.t -&gt; Compiler.pretty
  val <a href="#val-prettystmt">prettyStmt</a> : int -&gt; MdxAst.statement -&gt; Compiler.pretty
  val <a href="#val-prettyplan">prettyPlan</a> : int -&gt; CubePlan.t -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = CubeFmt.options
```

Display options controlling pivot row/col caps, cell width, borders, slicer, and telemetry.

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options ([`CubeFmt.defaultOptions`](../sig/CUBE_FMT.md#val-defaultoptions)).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL cube print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) and legacy refs to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the synchronized active print options.

### <a name="val-maxrows"></a>`maxRows`

```sml
val maxRows : int ref
```

Maximum pivot rows printed in the REPL (default `24`). Display only.

### <a name="val-maxcols"></a>`maxCols`

```sml
val maxCols : int ref
```

Maximum pivot columns printed in the REPL (default `12`). Display only.

### <a name="val-maxcellwidth"></a>`maxCellWidth`

```sml
val maxCellWidth : int ref
```

Maximum cell width in terminal columns (default `28`). Display only.

### <a name="val-ascii"></a>`ascii`

```sml
val ascii : bool ref
```

When `true`, render 7-bit ASCII borders instead of UTF-8 box drawing (default `false`).

### <a name="val-showslicer"></a>`showSlicer`

```sml
val showSlicer : bool ref
```

When `true`, display slicer tuple banner above pivot grids (default `true`).

### <a name="val-showstats"></a>`showStats`

```sml
val showStats : bool ref
```

When `true`, display MOLAP/ROLAP/SQLite telemetry footer below pivot grids (default `true`).

### <a name="val-indenthierarchy"></a>`indentHierarchy`

```sml
val indentHierarchy : bool ref
```

When `true`, indent parent/child hierarchy levels on the `ROWS` axis (default `true`).

### <a name="val-prettycube"></a>`prettyCube`

```sml
val prettyCube : int -> Cube.t -> Compiler.pretty
```

`prettyCube depth c` formats `c` as a styled [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document.

### <a name="val-prettycellset"></a>`prettyCellSet`

```sml
val prettyCellSet : int -> CellSet.t -> Compiler.pretty
```

`prettyCellSet depth cs` formats `cs` as a stacked pivot-grid [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document.

### <a name="val-prettystmt"></a>`prettyStmt`

```sml
val prettyStmt : int -> MdxAst.statement -> Compiler.pretty
```

`prettyStmt depth stmt` formats parsed MDX statement `stmt` as a [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document.

### <a name="val-prettyplan"></a>`prettyPlan`

```sml
val prettyPlan : int -> CubePlan.t -> Compiler.pretty
```

`prettyPlan depth plan` formats physical plan `plan` as a [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) document.

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for [`Cube.t`](../sig/CUBE.md#type-t), [`CellSet.t`](../sig/CELL_SET.md#type-t), [`MdxAst.statement`](../sig/MDX_AST.md#type-statement), and [`CubePlan.t`](../sig/CUBE_PLAN.md#type-t).

---

<sub>Generated by runedoc from lib/cube/cube\_repl\_sig.sml; do not edit.</sub>
