# signature UNIT_PLOT

[Unit-Aware Scientific Plotting](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/units/plot/unit\_plot\_sig.sml](../../../../lib/units/plot/unit_plot_sig.sml) |

## Synopsis

```sml
signature UNIT_PLOT
structure UnitPlot :> UNIT_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitPlot`](../str/UnitPlot.md) | Unit-aware 2D scientific plotting over `lib/units`, `lib/plot`, and `lib/viz`: automatic series conversion to target display axis units, auto-formatted axis labels, unit-checked error bars from `UncertainQuantity.t`, and delayed adaptive function plotting. | [lib/units/plot/unit\_plot.sml](../../../../lib/units/plot/unit_plot.sml) |

Unit-aware 2D scientific plotting over `lib/units`, `lib/plot`, and
`lib/viz`: automatic series conversion to target display axis units,
auto-formatted axis labels (`"Velocity (km/h)"`), unit-checked error bars
directly from [`UncertainQuantity.t`](../../units/sig/UNCERTAIN_QUANTITY.md#type-t), and delayed adaptive function plotting
over `Quantity.t -> Quantity.t`.

## Contents

[Unit-Checked 2D Layers](#unit-checked-2d-layers) &middot;
[Plot Assembly &amp; Rendering Bridges](#plot-assembly--rendering-bridges)

## Interface

<pre>
signature UNIT_PLOT =
sig
  type <a href="#type-axis_spec">axis_spec</a> = {
    <a href="#fld-axis_spec.label">label</a> : string,
    <a href="#fld-axis_spec.unit">unit</a> : Unit.t,
    <a href="#fld-axis_spec.fmtconfig">fmtConfig</a> : UnitFormat.fmt_config
  }
  type <a href="#type-series_style">series_style</a> = {
    <a href="#fld-series_style.name">name</a> : string option,
    <a href="#fld-series_style.color">color</a> : Color.t option,
    <a href="#fld-series_style.marker">marker</a> : Plot.marker,
    <a href="#fld-series_style.linewidthpt">lineWidthPt</a> : real option
  }
  type <a href="#type-unit_layer">unit_layer</a>
  type <a href="#type-unit_plot2d">unit_plot2d</a>
  val <a href="#val-defaultseriesstyle">defaultSeriesStyle</a> : series_style
  val <a href="#val-axis">axis</a> : {<a href="#fld-axis.label">label</a> : string, <a href="#fld-axis.unit">unit</a> : Unit.t} -&gt; axis_spec
  val <a href="#val-line2d">line2d</a> : series_style -&gt; {<a href="#fld-line2d.x">x</a> : QuantityVec.t, <a href="#fld-line2d.y">y</a> : QuantityVec.t} -&gt; unit_layer
  val <a href="#val-scatter2d">scatter2d</a> : series_style -&gt; {<a href="#fld-scatter2d.x">x</a> : QuantityVec.t, <a href="#fld-scatter2d.y">y</a> : QuantityVec.t} -&gt; unit_layer
  val <a href="#val-errorbars2d">errorBars2d</a> : series_style -&gt; {
    <a href="#fld-errorbars2d.x">x</a> : UncertainQuantity.t vector,
    <a href="#fld-errorbars2d.y">y</a> : UncertainQuantity.t vector,
    <a href="#fld-errorbars2d.k">k</a> : real
  } -&gt; unit_layer
  val <a href="#val-band2d">band2d</a> : series_style -&gt; {
    <a href="#fld-band2d.x">x</a> : QuantityVec.t,
    <a href="#fld-band2d.ylo">yLo</a> : QuantityVec.t,
    <a href="#fld-band2d.yhi">yHi</a> : QuantityVec.t
  } -&gt; unit_layer
  val <a href="#val-fun2d">fun2d</a> : series_style -&gt; {
    <a href="#fld-fun2d.xdomain">xDomain</a> : Quantity.t * Quantity.t,
    <a href="#fld-fun2d.f">f</a> : Quantity.t -&gt; Quantity.t
  } -&gt; unit_layer
  val <a href="#val-histogram">histogram</a> : series_style -&gt; {
    <a href="#fld-histogram.values">values</a> : QuantityVec.t,
    <a href="#fld-histogram.bins">bins</a> : int
  } -&gt; unit_layer
  val <a href="#val-unitplot2d">unitPlot2d</a> : {
    <a href="#fld-unitplot2d.xaxis">xAxis</a> : axis_spec,
    <a href="#fld-unitplot2d.yaxis">yAxis</a> : axis_spec,
    <a href="#fld-unitplot2d.title">title</a> : string option,
    <a href="#fld-unitplot2d.sizept">sizePt</a> : (real * real) option,
    <a href="#fld-unitplot2d.policy">policy</a> : UnitConvert.policy,
    <a href="#fld-unitplot2d.layers">layers</a> : unit_layer list
  } -&gt; unit_plot2d
  val <a href="#val-toplot2d">toPlot2d</a> : unit_plot2d -&gt; Plot.plot2d
  val <a href="#val-topanel">toPanel</a> : unit_plot2d -&gt; VizFigure.panel
end
</pre>

### <a name="type-axis_spec"></a>`axis_spec`

```sml
type axis_spec = {
  label : string,
  unit : Unit.t,
  fmtConfig : UnitFormat.fmt_config
}
```

Axis display specification binding a physical display [`Unit.t`](../../units/sig/UNIT.md#type-t) and human label.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis_spec.label"></a>`label` | `string` |  |
| <a name="fld-axis_spec.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-axis_spec.fmtconfig"></a>`fmtConfig` | `UnitFormat.fmt_config` |  |

### <a name="type-series_style"></a>`series_style`

```sml
type series_style = {
  name : string option,
  color : Color.t option,
  marker : Plot.marker,
  lineWidthPt : real option
}
```

Visual style options for one plotted unit-checked series.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-series_style.name"></a>`name` | `string option` |  |
| <a name="fld-series_style.color"></a>`color` | `Color.t option` |  |
| <a name="fld-series_style.marker"></a>`marker` | `Plot.marker` |  |
| <a name="fld-series_style.linewidthpt"></a>`lineWidthPt` | `real option` |  |

### <a name="type-unit_layer"></a>`unit_layer`

```sml
type unit_layer
```

Unit-checked 2D plot layer awaiting target X/Y axis units during assembly.

### <a name="type-unit_plot2d"></a>`unit_plot2d`

```sml
type unit_plot2d
```

Complete configured unit-aware 2D plot.

### <a name="val-defaultseriesstyle"></a>`defaultSeriesStyle`

```sml
val defaultSeriesStyle : series_style
```

Default series style (`name = NONE`, automatic theme color, [`Plot.MarkerNone`](../../plot/sig/PLOT.md#con-markernone), default width).

### <a name="val-axis"></a>`axis`

```sml
val axis : {label : string, unit : Unit.t} -> axis_spec
```

`axis {label, unit}` creates an [`axis_spec`](#type-axis_spec) using [`UnitFormat.unicodeConfig`](../../units/sig/UNIT_FORMAT.md#val-unicodeconfig).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis.label"></a>`label` | `string` |  |
| <a name="fld-axis.unit"></a>`unit` | `Unit.t` |  |

## Unit-Checked 2D Layers

### <a name="val-line2d"></a>`line2d`

```sml
val line2d : series_style -> {x : QuantityVec.t, y : QuantityVec.t} -> unit_layer
```

`line2d style {x, y}` creates a line series from unit-checked [`QuantityVec.t`](../../units/sig/QUANTITY_VEC.md#type-t) vectors `x` and `y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line2d.x"></a>`x` | `QuantityVec.t` |  |
| <a name="fld-line2d.y"></a>`y` | `QuantityVec.t` |  |

### <a name="val-scatter2d"></a>`scatter2d`

```sml
val scatter2d : series_style -> {x : QuantityVec.t, y : QuantityVec.t} -> unit_layer
```

`scatter2d style {x, y}` creates a scatter series from unit-checked [`QuantityVec.t`](../../units/sig/QUANTITY_VEC.md#type-t) vectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scatter2d.x"></a>`x` | `QuantityVec.t` |  |
| <a name="fld-scatter2d.y"></a>`y` | `QuantityVec.t` |  |

### <a name="val-errorbars2d"></a>`errorBars2d`

```sml
val errorBars2d : series_style -> {
  x : UncertainQuantity.t vector,
  y : UncertainQuantity.t vector,
  k : real
} -> unit_layer
```

`errorBars2d style {x, y, k}` creates a scatter + error-bar layer directly from `UncertainQuantity.t vector` inputs using `k`\-sigma half-widths.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-errorbars2d.x"></a>`x` | `UncertainQuantity.t vector` |  |
| <a name="fld-errorbars2d.y"></a>`y` | `UncertainQuantity.t vector` |  |
| <a name="fld-errorbars2d.k"></a>`k` | `real` |  |

### <a name="val-band2d"></a>`band2d`

```sml
val band2d : series_style -> {
  x : QuantityVec.t,
  yLo : QuantityVec.t,
  yHi : QuantityVec.t
} -> unit_layer
```

`band2d style {x, yLo, yHi}` creates a shaded confidence/envelope band between compatible `yLo` and `yHi`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-band2d.x"></a>`x` | `QuantityVec.t` |  |
| <a name="fld-band2d.ylo"></a>`yLo` | `QuantityVec.t` |  |
| <a name="fld-band2d.yhi"></a>`yHi` | `QuantityVec.t` |  |

### <a name="val-fun2d"></a>`fun2d`

```sml
val fun2d : series_style -> {
  xDomain : Quantity.t * Quantity.t,
  f : Quantity.t -> Quantity.t
} -> unit_layer
```

`fun2d style {xDomain, f}` creates an adaptive curve layer sampling physical function `f : Quantity.t -> Quantity.t` over `[#1 xDomain, #2 xDomain]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fun2d.xdomain"></a>`xDomain` | `Quantity.t * Quantity.t` |  |
| <a name="fld-fun2d.f"></a>`f` | `Quantity.t -> Quantity.t` |  |

### <a name="val-histogram"></a>`histogram`

```sml
val histogram : series_style -> {
  values : QuantityVec.t,
  bins : int
} -> unit_layer
```

`histogram style {values, bins}` creates a unit-checked histogram over [`QuantityVec.t`](../../units/sig/QUANTITY_VEC.md#type-t) values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-histogram.values"></a>`values` | `QuantityVec.t` |  |
| <a name="fld-histogram.bins"></a>`bins` | `int` |  |

## Plot Assembly &amp; Rendering Bridges

### <a name="val-unitplot2d"></a>`unitPlot2d`

```sml
val unitPlot2d : {
  xAxis : axis_spec,
  yAxis : axis_spec,
  title : string option,
  sizePt : (real * real) option,
  policy : UnitConvert.policy,
  layers : unit_layer list
} -> unit_plot2d
```

`unitPlot2d {xAxis, yAxis, title, sizePt, policy, layers}` validates and converts every layer onto `xAxis` and `yAxis`, formatting axis labels as `"label (unit)"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unitplot2d.xaxis"></a>`xAxis` | `axis_spec` |  |
| <a name="fld-unitplot2d.yaxis"></a>`yAxis` | `axis_spec` |  |
| <a name="fld-unitplot2d.title"></a>`title` | `string option` |  |
| <a name="fld-unitplot2d.sizept"></a>`sizePt` | `(real * real) option` |  |
| <a name="fld-unitplot2d.policy"></a>`policy` | `UnitConvert.policy` |  |
| <a name="fld-unitplot2d.layers"></a>`layers` | `unit_layer list` |  |

### <a name="val-toplot2d"></a>`toPlot2d`

```sml
val toPlot2d : unit_plot2d -> Plot.plot2d
```

`toPlot2d up` lowers `up` into a native [`Plot.plot2d`](../../plot/sig/PLOT.md#val-plot2d) for further styling or [`Plot.toDraw`](../../plot/sig/PLOT.md#val-todraw) export.

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : unit_plot2d -> VizFigure.panel
```

`toPanel up` lowers `up` into a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) for heterogeneous multi-panel compositions.

---

<sub>Generated by runedoc from lib/units/plot/unit\_plot\_sig.sml; do not edit.</sub>
