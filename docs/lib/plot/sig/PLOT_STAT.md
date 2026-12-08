# signature PLOT_STAT

[Mathematical and statistical plotting](../README.md) &rsaquo; Graphics &rsaquo; **PLOT_STAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/plot/plot\_stat\_sig.sml](../../../../lib/plot/plot_stat_sig.sml) |

## Synopsis

```sml
signature PLOT_STAT
structure PlotStat :> PLOT_STAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlotStat`](../str/PlotStat.md) |  | [lib/plot/plot\_stat.sml](../../../../lib/plot/plot_stat.sml) |

Polymorphic typed-record Grammar-of-Graphics aesthetics and small-multiple
faceting over arbitrary SML row datasets with zero stringly-typed column
lookups.

## Contents

[Types](#types) &middot;
[Grouped statistical layer combinators](#grouped-statistical-layer-combinators) &middot;
[Small-multiple faceting](#small-multiple-faceting)

## Interface

<pre>
signature PLOT_STAT =
sig
  type 'row <a href="#type-dataset">dataset</a> = 'row vector
  val <a href="#val-scatterby">scatterBy</a> : {
    <a href="#fld-scatterby.x">x</a> : 'row -&gt; real,
    <a href="#fld-scatterby.y">y</a> : 'row -&gt; real,
    <a href="#fld-scatterby.colorby">colorBy</a> : ('row -&gt; string) option,
    <a href="#fld-scatterby.sizeby">sizeBy</a> : ('row -&gt; real) option
  } -&gt; 'row dataset -&gt; Plot.layer2d list
  val <a href="#val-lineby">lineBy</a> : {
    <a href="#fld-lineby.x">x</a> : 'row -&gt; real,
    <a href="#fld-lineby.y">y</a> : 'row -&gt; real,
    <a href="#fld-lineby.groupby">groupBy</a> : ('row -&gt; string) option
  } -&gt; 'row dataset -&gt; Plot.layer2d list
  val <a href="#val-histogramby">histogramBy</a> : {
    <a href="#fld-histogramby.x">x</a> : 'row -&gt; real,
    <a href="#fld-histogramby.groupby">groupBy</a> : ('row -&gt; string) option,
    <a href="#fld-histogramby.bins">bins</a> : Stats.bin_rule,
    <a href="#fld-histogramby.density">density</a> : bool
  } -&gt; 'row dataset -&gt; Plot.layer2d list
  val <a href="#val-kdeby">kdeBy</a> : {
    <a href="#fld-kdeby.x">x</a> : 'row -&gt; real,
    <a href="#fld-kdeby.groupby">groupBy</a> : ('row -&gt; string) option,
    <a href="#fld-kdeby.bandwidth">bandwidth</a> : Stats.bw_rule,
    <a href="#fld-kdeby.filled">filled</a> : bool
  } -&gt; 'row dataset -&gt; Plot.layer2d list
  val <a href="#val-boxplotby">boxplotBy</a> : {
    <a href="#fld-boxplotby.group">group</a> : 'row -&gt; string,
    <a href="#fld-boxplotby.y">y</a> : 'row -&gt; real,
    <a href="#fld-boxplotby.notched">notched</a> : bool
  } -&gt; 'row dataset -&gt; Plot.layer2d
  val <a href="#val-violinby">violinBy</a> : {
    <a href="#fld-violinby.group">group</a> : 'row -&gt; string,
    <a href="#fld-violinby.y">y</a> : 'row -&gt; real,
    <a href="#fld-violinby.showboxplot">showBoxplot</a> : bool
  } -&gt; 'row dataset -&gt; Plot.layer2d
  val <a href="#val-ridgelineby">ridgelineBy</a> : {
    <a href="#fld-ridgelineby.group">group</a> : 'row -&gt; string,
    <a href="#fld-ridgelineby.x">x</a> : 'row -&gt; real,
    <a href="#fld-ridgelineby.overlap">overlap</a> : real
  } -&gt; 'row dataset -&gt; Plot.layer2d
  val <a href="#val-smootholsby">smoothOlsBy</a> : {
    <a href="#fld-smootholsby.x">x</a> : 'row -&gt; real,
    <a href="#fld-smootholsby.y">y</a> : 'row -&gt; real,
    <a href="#fld-smootholsby.groupby">groupBy</a> : ('row -&gt; string) option,
    <a href="#fld-smootholsby.showci95">showCi95</a> : bool
  } -&gt; 'row dataset -&gt; Plot.layer2d list
  val <a href="#val-smoothloessby">smoothLoessBy</a> : {
    <a href="#fld-smoothloessby.x">x</a> : 'row -&gt; real,
    <a href="#fld-smoothloessby.y">y</a> : 'row -&gt; real,
    <a href="#fld-smoothloessby.groupby">groupBy</a> : ('row -&gt; string) option,
    <a href="#fld-smoothloessby.span">span</a> : real,
    <a href="#fld-smoothloessby.showci95">showCi95</a> : bool
  } -&gt; 'row dataset -&gt; Plot.layer2d list
  val <a href="#val-facetwrap">facetWrap</a> : {
    <a href="#fld-facetwrap.by">by</a> : 'row -&gt; string,
    <a href="#fld-facetwrap.cols">cols</a> : int,
    <a href="#fld-facetwrap.freescales">freeScales</a> : bool
  } -&gt; (string * 'row dataset -&gt; Plot.plot2d) -&gt; 'row dataset -&gt; Plot.figure
  val <a href="#val-facetgrid">facetGrid</a> : {
    <a href="#fld-facetgrid.rowby">rowBy</a> : 'row -&gt; string,
    <a href="#fld-facetgrid.colby">colBy</a> : 'row -&gt; string,
    <a href="#fld-facetgrid.freescales">freeScales</a> : bool
  } -&gt; (string * string * 'row dataset -&gt; Plot.plot2d) -&gt; 'row dataset -&gt; Plot.figure
end
</pre>

## Types

### <a name="type-dataset"></a>`dataset`

```sml
type 'row dataset = 'row vector
```

Polymorphic immutable tabular dataset represented as a vector of typed rows.

## Grouped statistical layer combinators

### <a name="val-scatterby"></a>`scatterBy`

```sml
val scatterBy : {
  x : 'row -> real,
  y : 'row -> real,
  colorBy : ('row -> string) option,
  sizeBy : ('row -> real) option
} -> 'row dataset -> Plot.layer2d list
```

`scatterBy aes ds` projects rows of `ds` into grouped scatter or bubble [`Plot.layer2d`](../sig/PLOT.md#type-layer2d) layers.

Partitions by `#colorBy aes` when present and emits area-scaled bubbles when `#sizeBy aes` is given.

**Example** `List.length (scatterBy {x = #1, y = #2, colorBy = NONE, sizeBy = NONE} (Vector.fromList [(1.0, 2.0), (3.0, 4.0)])) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scatterby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-scatterby.y"></a>`y` | `'row -> real` |  |
| <a name="fld-scatterby.colorby"></a>`colorBy` | `('row -> string) option` |  |
| <a name="fld-scatterby.sizeby"></a>`sizeBy` | `('row -> real) option` |  |

### <a name="val-lineby"></a>`lineBy`

```sml
val lineBy : {
  x : 'row -> real,
  y : 'row -> real,
  groupBy : ('row -> string) option
} -> 'row dataset -> Plot.layer2d list
```

`lineBy aes ds` projects rows of `ds` into grouped x-sorted line [`Plot.layer2d`](../sig/PLOT.md#type-layer2d) layers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lineby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-lineby.y"></a>`y` | `'row -> real` |  |
| <a name="fld-lineby.groupby"></a>`groupBy` | `('row -> string) option` |  |

### <a name="val-histogramby"></a>`histogramBy`

```sml
val histogramBy : {
  x : 'row -> real,
  groupBy : ('row -> string) option,
  bins : Stats.bin_rule,
  density : bool
} -> 'row dataset -> Plot.layer2d list
```

`histogramBy aes ds` projects rows of `ds` into grouped histogram [`Plot.layer2d`](../sig/PLOT.md#type-layer2d) layers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-histogramby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-histogramby.groupby"></a>`groupBy` | `('row -> string) option` |  |
| <a name="fld-histogramby.bins"></a>`bins` | `Stats.bin_rule` |  |
| <a name="fld-histogramby.density"></a>`density` | `bool` |  |

### <a name="val-kdeby"></a>`kdeBy`

```sml
val kdeBy : {
  x : 'row -> real,
  groupBy : ('row -> string) option,
  bandwidth : Stats.bw_rule,
  filled : bool
} -> 'row dataset -> Plot.layer2d list
```

`kdeBy aes ds` projects rows of `ds` into grouped 1D KDE [`Plot.layer2d`](../sig/PLOT.md#type-layer2d) layers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kdeby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-kdeby.groupby"></a>`groupBy` | `('row -> string) option` |  |
| <a name="fld-kdeby.bandwidth"></a>`bandwidth` | `Stats.bw_rule` |  |
| <a name="fld-kdeby.filled"></a>`filled` | `bool` |  |

### <a name="val-boxplotby"></a>`boxplotBy`

```sml
val boxplotBy : {
  group : 'row -> string,
  y : 'row -> real,
  notched : bool
} -> 'row dataset -> Plot.layer2d
```

`boxplotBy aes ds` groups rows of `ds` by `#group aes` and constructs a [`Plot.boxplot`](../sig/PLOT.md#val-boxplot) layer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxplotby.group"></a>`group` | `'row -> string` |  |
| <a name="fld-boxplotby.y"></a>`y` | `'row -> real` |  |
| <a name="fld-boxplotby.notched"></a>`notched` | `bool` |  |

### <a name="val-violinby"></a>`violinBy`

```sml
val violinBy : {
  group : 'row -> string,
  y : 'row -> real,
  showBoxplot : bool
} -> 'row dataset -> Plot.layer2d
```

`violinBy aes ds` groups rows of `ds` by `#group aes` and constructs a [`Plot.violin`](../sig/PLOT.md#val-violin) layer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-violinby.group"></a>`group` | `'row -> string` |  |
| <a name="fld-violinby.y"></a>`y` | `'row -> real` |  |
| <a name="fld-violinby.showboxplot"></a>`showBoxplot` | `bool` |  |

### <a name="val-ridgelineby"></a>`ridgelineBy`

```sml
val ridgelineBy : {
  group : 'row -> string,
  x : 'row -> real,
  overlap : real
} -> 'row dataset -> Plot.layer2d
```

`ridgelineBy aes ds` groups rows of `ds` by `#group aes` and constructs a [`Plot.ridgeline`](../sig/PLOT.md#val-ridgeline) layer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgelineby.group"></a>`group` | `'row -> string` |  |
| <a name="fld-ridgelineby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-ridgelineby.overlap"></a>`overlap` | `real` |  |

### <a name="val-smootholsby"></a>`smoothOlsBy`

```sml
val smoothOlsBy : {
  x : 'row -> real,
  y : 'row -> real,
  groupBy : ('row -> string) option,
  showCi95 : bool
} -> 'row dataset -> Plot.layer2d list
```

`smoothOlsBy aes ds` groups rows of `ds` and builds [`Plot.smoothOls`](../sig/PLOT.md#val-smoothols) layers with optional 95% CI bands.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smootholsby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-smootholsby.y"></a>`y` | `'row -> real` |  |
| <a name="fld-smootholsby.groupby"></a>`groupBy` | `('row -> string) option` |  |
| <a name="fld-smootholsby.showci95"></a>`showCi95` | `bool` |  |

### <a name="val-smoothloessby"></a>`smoothLoessBy`

```sml
val smoothLoessBy : {
  x : 'row -> real,
  y : 'row -> real,
  groupBy : ('row -> string) option,
  span : real,
  showCi95 : bool
} -> 'row dataset -> Plot.layer2d list
```

`smoothLoessBy aes ds` groups rows of `ds` and builds [`Plot.smoothLoess`](../sig/PLOT.md#val-smoothloess) layers with optional 95% CI bands.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothloessby.x"></a>`x` | `'row -> real` |  |
| <a name="fld-smoothloessby.y"></a>`y` | `'row -> real` |  |
| <a name="fld-smoothloessby.groupby"></a>`groupBy` | `('row -> string) option` |  |
| <a name="fld-smoothloessby.span"></a>`span` | `real` |  |
| <a name="fld-smoothloessby.showci95"></a>`showCi95` | `bool` |  |

## Small-multiple faceting

### <a name="val-facetwrap"></a>`facetWrap`

```sml
val facetWrap : {
  by : 'row -> string,
  cols : int,
  freeScales : bool
} -> (string * 'row dataset -> Plot.plot2d) -> 'row dataset -> Plot.figure
```

`facetWrap cfg mkPlot ds` partitions `ds` by `#by cfg` into a wrapped multi-panel [`Plot.figure`](../sig/PLOT.md#type-figure).

Enforces shared X and Y axis limits across all panels when `#freeScales cfg` is `false`.

**Example** `let val ds = Vector.fromList [("A", 1.0, 2.0), ("B", 3.0, 4.0)] val fig = facetWrap {by = #1, cols = 2, freeScales = false} (fn (_, sub) => Plot.plot2d (scatterBy {x = #2, y = #3, colorBy = NONE, sizeBy = NONE} sub)) ds in Vector.length (#panels2d (Plot.compile (FontBook.default ()) fig)) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facetwrap.by"></a>`by` | `'row -> string` |  |
| <a name="fld-facetwrap.cols"></a>`cols` | `int` |  |
| <a name="fld-facetwrap.freescales"></a>`freeScales` | `bool` |  |

### <a name="val-facetgrid"></a>`facetGrid`

```sml
val facetGrid : {
  rowBy : 'row -> string,
  colBy : 'row -> string,
  freeScales : bool
} -> (string * string * 'row dataset -> Plot.plot2d) -> 'row dataset -> Plot.figure
```

`facetGrid cfg mkPlot ds` partitions `ds` into a 2D row-by-column small-multiple [`Plot.figure`](../sig/PLOT.md#type-figure).

Enforces shared X and Y axis limits across all grid panels when `#freeScales cfg` is `false`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facetgrid.rowby"></a>`rowBy` | `'row -> string` |  |
| <a name="fld-facetgrid.colby"></a>`colBy` | `'row -> string` |  |
| <a name="fld-facetgrid.freescales"></a>`freeScales` | `bool` |  |

---

<sub>Generated by runedoc from lib/plot/plot\_stat\_sig.sml; do not edit.</sub>
