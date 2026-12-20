# signature CUBE_FMT

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_FMT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_fmt\_sig.sml](../../../../lib/cube/cube_fmt_sig.sml) |

## Synopsis

```sml
signature CUBE_FMT
structure CubeFmt :> CUBE_FMT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeFmt`](../str/CubeFmt.md) | Demand-loaded stacked multi-level Unicode/ASCII pivot cross-tab formatting, cube summary banners, and CSV export (`lib/csv`) for [`CellSet.t`](../sig/CELL_SET.md#type-t) and [`Cube.t`](../sig/CUBE.md#type-t). | [lib/cube/cube\_fmt.sml](../../../../lib/cube/cube_fmt.sml) |

Demand-loaded stacked multi-level Unicode/ASCII pivot cross-tab formatting
(`role Pretty.doc`), cube summary banners, and CSV export (`lib/csv`) for
[`CellSet.t`](../sig/CELL_SET.md#type-t) and [`Cube.t`](../sig/CUBE.md#type-t).

## Interface

<pre>
signature CUBE_FMT =
sig
  datatype <a href="#type-role">role</a> =
      <a href="#con-roleborder">RoleBorder</a>
    | <a href="#con-roleaxisheader">RoleAxisHeader</a>
    | <a href="#con-rolemember">RoleMember</a>
    | <a href="#con-rolesubtotal">RoleSubtotal</a>
    | <a href="#con-rolemeasure">RoleMeasure</a>
    | <a href="#con-rolenumber">RoleNumber</a>
    | <a href="#con-roleempty">RoleEmpty</a>
    | <a href="#con-roleerror">RoleError</a>
    | <a href="#con-rolebanner">RoleBanner</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.maxrows">maxRows</a> : int,
    <a href="#fld-options.maxcols">maxCols</a> : int,
    <a href="#fld-options.maxcellwidth">maxCellWidth</a> : int,
    <a href="#fld-options.ascii">ascii</a> : bool,
    <a href="#fld-options.showslicer">showSlicer</a> : bool,
    <a href="#fld-options.showstats">showStats</a> : bool,
    <a href="#fld-options.indenthierarchy">indentHierarchy</a> : bool,
    <a href="#fld-options.emptytext">emptyText</a> : string
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-cellsettodoc">cellSetToDoc</a> : options -&gt; CellSet.t -&gt; role Pretty.doc
  val <a href="#val-cellsettostring">cellSetToString</a> : CellSet.t -&gt; string
  val <a href="#val-cellsettostringwith">cellSetToStringWith</a> : options -&gt; CellSet.t -&gt; string
  val <a href="#val-cubesummarytodoc">cubeSummaryToDoc</a> : options -&gt; Cube.t -&gt; role Pretty.doc
  val <a href="#val-cubesummarytostring">cubeSummaryToString</a> : Cube.t -&gt; string
  val <a href="#val-tocsvstring">toCsvString</a> : CellSet.t -&gt; string
  val <a href="#val-tocsvstringwith">toCsvStringWith</a> : CsvConfig.config -&gt; CellSet.t -&gt; string
end
</pre>

### <a name="type-role"></a>`role`

```sml
datatype role =
    RoleBorder
  | RoleAxisHeader
  | RoleMember
  | RoleSubtotal
  | RoleMeasure
  | RoleNumber
  | RoleEmpty
  | RoleError
  | RoleBanner
```

Semantic style role attached to [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) annotations for pivot rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-roleborder"></a>`RoleBorder` |  | Box-drawing borders and cross-tab grid separators. |
| <a name="con-roleaxisheader"></a>`RoleAxisHeader` |  | Hierarchy / level header labels on columns and rows. |
| <a name="con-rolemember"></a>`RoleMember` |  | Ordinary dimension member captions. |
| <a name="con-rolesubtotal"></a>`RoleSubtotal` |  | Bold `[All]` / parent subtotal rows and columns. |
| <a name="con-rolemeasure"></a>`RoleMeasure` |  | Measure captions. |
| <a name="con-rolenumber"></a>`RoleNumber` |  | Right-aligned numeric cell values. |
| <a name="con-roleempty"></a>`RoleEmpty` |  | Faint empty-cell placeholders. |
| <a name="con-roleerror"></a>`RoleError` |  | Highlighted `#DIV/0!`, `#CYCLE!`, `#N/A` cell errors. |
| <a name="con-rolebanner"></a>`RoleBanner` |  | Cube metadata, slicer tuple, and HOLAP/ROLAP telemetry banner. |

### <a name="type-options"></a>`options`

```sml
type options = {
  maxRows : int,
  maxCols : int,
  maxCellWidth : int,
  ascii : bool,
  showSlicer : bool,
  showStats : bool,
  indentHierarchy : bool,
  emptyText : string
}
```

Pivot-grid rendering budget and style options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.maxrows"></a>`maxRows` | `int` | Maximum row positions displayed before eliding middle rows (default `24`). |
| <a name="fld-options.maxcols"></a>`maxCols` | `int` | Maximum column positions displayed before eliding trailing columns (default `12`). |
| <a name="fld-options.maxcellwidth"></a>`maxCellWidth` | `int` | Maximum display columns per cell before truncation (default `28`). |
| <a name="fld-options.ascii"></a>`ascii` | `bool` | `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. |
| <a name="fld-options.showslicer"></a>`showSlicer` | `bool` | Show active `WHERE` slicer tuple banner above the grid. |
| <a name="fld-options.showstats"></a>`showStats` | `bool` | Show MOLAP/ROLAP/SQLite telemetry footer below the grid. |
| <a name="fld-options.indenthierarchy"></a>`indentHierarchy` | `bool` | Indent nested hierarchy levels on axis 1 (`ROWS`). |
| <a name="fld-options.emptytext"></a>`emptyText` | `string` | Placeholder rendered for [`CubeVal.Empty`](../sig/CUBE_VAL.md#con-empty) cells (default `""`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default formatting options (`maxRows = 24`, `maxCols = 12`, `maxCellWidth = 28`, Unicode borders).

### <a name="val-cellsettodoc"></a>`cellSetToDoc`

```sml
val cellSetToDoc : options -> CellSet.t -> role Pretty.doc
```

`cellSetToDoc opts cs` renders `cs` as a stacked multi-level pivot cross-tab `role Pretty.doc` (supporting 0D, 1D, 2D, and N-D page slices).

### <a name="val-cellsettostring"></a>`cellSetToString`

```sml
val cellSetToString : CellSet.t -> string
```

`cellSetToString cs` renders `cs` to a plain string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-cellsettostringwith"></a>`cellSetToStringWith`

```sml
val cellSetToStringWith : options -> CellSet.t -> string
```

`cellSetToStringWith opts cs` renders `cs` to a plain string under `opts`.

### <a name="val-cubesummarytodoc"></a>`cubeSummaryToDoc`

```sml
val cubeSummaryToDoc : options -> Cube.t -> role Pretty.doc
```

`cubeSummaryToDoc opts c` renders a concise schema, dimension, measure, cuboid, and mode overview of `c`.

### <a name="val-cubesummarytostring"></a>`cubeSummaryToString`

```sml
val cubeSummaryToString : Cube.t -> string
```

`cubeSummaryToString c` renders the summary of `c` as a plain string.

### <a name="val-tocsvstring"></a>`toCsvString`

```sml
val toCsvString : CellSet.t -> string
```

`toCsvString cs` exports a flattened 2D/N-D [`CellSet.t`](../sig/CELL_SET.md#type-t) as strict RFC 4180 CSV via `lib/csv`.

### <a name="val-tocsvstringwith"></a>`toCsvStringWith`

```sml
val toCsvStringWith : CsvConfig.config -> CellSet.t -> string
```

`toCsvStringWith cfg cs` exports a flattened 2D/N-D [`CellSet.t`](../sig/CELL_SET.md#type-t) as CSV using `cfg : CsvConfig.config` (for instance `CubeFmt.toCsvStringWith CsvConfig.tsvConfig cs`).

---

<sub>Generated by runedoc from lib/cube/cube\_fmt\_sig.sml; do not edit.</sub>
