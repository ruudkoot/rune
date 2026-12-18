# signature OOXML_CHART

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_CHART**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_chart\_sig.sml](../../../../lib/ooxml/ooxml_chart_sig.sml) |

## Synopsis

```sml
signature OOXML_CHART
structure OoxmlChart :> OOXML_CHART
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlChart`](../str/OoxmlChart.md) | DrawingML Charts (c:, ISO/IEC 29500-1 section 21.2) and ChartEx (cx:) (docs/plans/lib/ooxml.md, M4). | [lib/ooxml/ooxml\_chart.sml](../../../../lib/ooxml/ooxml_chart.sml) |

DrawingML Charts (`c:`, ISO/IEC 29500-1 section 21.2) and Office 2016+
ChartEx (`cx:`) reader, creator, and updater.

## Interface

<pre>
signature OOXML_CHART =
sig
  datatype <a href="#type-chart_kind">chart_kind</a> =
      <a href="#con-barchart">BarChart</a> of {<a href="#fld-barchart.direction">direction</a> : string, <a href="#fld-barchart.grouping">grouping</a> : string}
    | <a href="#con-bar3dchart">Bar3dChart</a>
    | <a href="#con-linechart">LineChart</a> of {<a href="#fld-linechart.grouping">grouping</a> : string}
    | <a href="#con-line3dchart">Line3dChart</a>
    | <a href="#con-piechart">PieChart</a>
    | <a href="#con-pie3dchart">Pie3dChart</a>
    | <a href="#con-doughnutchart">DoughnutChart</a>
    | <a href="#con-ofpiechart">OfPieChart</a>
    | <a href="#con-areachart">AreaChart</a> of {<a href="#fld-areachart.grouping">grouping</a> : string}
    | <a href="#con-area3dchart">Area3dChart</a>
    | <a href="#con-scatterchart">ScatterChart</a> of {<a href="#fld-scatterchart.style">style</a> : string}
    | <a href="#con-bubblechart">BubbleChart</a>
    | <a href="#con-radarchart">RadarChart</a>
    | <a href="#con-stockchart">StockChart</a>
    | <a href="#con-surfacechart">SurfaceChart</a>
    | <a href="#con-surface3dchart">Surface3dChart</a>
    | <a href="#con-chartex">ChartEx</a> of string
  type <a href="#type-string_data">string_data</a> = {
    <a href="#fld-string_data.formula">formula</a> : string option,
    <a href="#fld-string_data.values">values</a> : (int * string) list
  }
  type <a href="#type-num_data">num_data</a> = {
    <a href="#fld-num_data.formula">formula</a> : string option,
    <a href="#fld-num_data.formatcode">formatCode</a> : string option,
    <a href="#fld-num_data.values">values</a> : (int * real) list
  }
  type <a href="#type-series">series</a> = {
    <a href="#fld-series.idx">idx</a> : int,
    <a href="#fld-series.order">order</a> : int,
    <a href="#fld-series.name">name</a> : string_data option,
    <a href="#fld-series.categories">categories</a> : string_data option,
    <a href="#fld-series.values">values</a> : num_data option,
    <a href="#fld-series.xvalues">xValues</a> : num_data option,
    <a href="#fld-series.bubblesizes">bubbleSizes</a> : num_data option,
    <a href="#fld-series.raw">raw</a> : Xml.element option
  }
  type <a href="#type-axis">axis</a> = {
    <a href="#fld-axis.id">id</a> : int,
    <a href="#fld-axis.kind">kind</a> : string,
    <a href="#fld-axis.position">position</a> : string,
    <a href="#fld-axis.title">title</a> : string option,
    <a href="#fld-axis.numfmt">numFmt</a> : string option,
    <a href="#fld-axis.crossax">crossAx</a> : int,
    <a href="#fld-axis.minval">minVal</a> : real option,
    <a href="#fld-axis.maxval">maxVal</a> : real option,
    <a href="#fld-axis.raw">raw</a> : Xml.element option
  }
  type <a href="#type-chart">chart</a> = {
    <a href="#fld-chart.title">title</a> : string option,
    <a href="#fld-chart.plots">plots</a> : (chart_kind * series list) list,
    <a href="#fld-chart.axes">axes</a> : axis list,
    <a href="#fld-chart.legendpos">legendPos</a> : string option,
    <a href="#fld-chart.externaldatarelid">externalDataRelId</a> : string option,
    <a href="#fld-chart.raw">raw</a> : Xml.document option
  }
  val <a href="#val-parse">parse</a> : Xml.document -&gt; chart
  val <a href="#val-write">write</a> : OoxmlNs.conformance -&gt; chart -&gt; Xml.document
  val <a href="#val-updateseriesvalues">updateSeriesValues</a> : {<a href="#fld-updateseriesvalues.seriesidx">seriesIdx</a> : int, <a href="#fld-updateseriesvalues.values">values</a> : real list, <a href="#fld-updateseriesvalues.formula">formula</a> : string option} -&gt; chart -&gt; chart
end
</pre>

### <a name="type-chart_kind"></a>`chart_kind`

```sml
datatype chart_kind =
    BarChart of {direction : string, grouping : string}
  | Bar3dChart
  | LineChart of {grouping : string}
  | Line3dChart
  | PieChart
  | Pie3dChart
  | DoughnutChart
  | OfPieChart
  | AreaChart of {grouping : string}
  | Area3dChart
  | ScatterChart of {style : string}
  | BubbleChart
  | RadarChart
  | StockChart
  | SurfaceChart
  | Surface3dChart
  | ChartEx of string
```

All 16 ECMA-376 standard chart families plus Office 2016+ ChartEx (`cx:`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-barchart"></a>`BarChart` | `{direction : string, grouping : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-barchart.direction"></a>`direction` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-barchart.grouping"></a>`grouping` | `string` |  |
| <a name="con-bar3dchart"></a>`Bar3dChart` |  |  |
| <a name="con-linechart"></a>`LineChart` | `{grouping : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-linechart.grouping"></a>`grouping` | `string` |  |
| <a name="con-line3dchart"></a>`Line3dChart` |  |  |
| <a name="con-piechart"></a>`PieChart` |  |  |
| <a name="con-pie3dchart"></a>`Pie3dChart` |  |  |
| <a name="con-doughnutchart"></a>`DoughnutChart` |  |  |
| <a name="con-ofpiechart"></a>`OfPieChart` |  |  |
| <a name="con-areachart"></a>`AreaChart` | `{grouping : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-areachart.grouping"></a>`grouping` | `string` |  |
| <a name="con-area3dchart"></a>`Area3dChart` |  |  |
| <a name="con-scatterchart"></a>`ScatterChart` | `{style : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scatterchart.style"></a>`style` | `string` |  |
| <a name="con-bubblechart"></a>`BubbleChart` |  |  |
| <a name="con-radarchart"></a>`RadarChart` |  |  |
| <a name="con-stockchart"></a>`StockChart` |  |  |
| <a name="con-surfacechart"></a>`SurfaceChart` |  |  |
| <a name="con-surface3dchart"></a>`Surface3dChart` |  |  |
| <a name="con-chartex"></a>`ChartEx` | `string` |  |

### <a name="type-string_data"></a>`string_data`

```sml
type string_data = {
  formula : string option,
  values : (int * string) list
}
```

String series reference / cache (`c:strRef` / `c:strLit` / `c:strCache`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-string_data.formula"></a>`formula` | `string option` |  |
| <a name="fld-string_data.values"></a>`values` | `(int * string) list` |  |

### <a name="type-num_data"></a>`num_data`

```sml
type num_data = {
  formula : string option,
  formatCode : string option,
  values : (int * real) list
}
```

Numeric series reference / cache (`c:numRef` / `c:numLit` / `c:numCache`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-num_data.formula"></a>`formula` | `string option` |  |
| <a name="fld-num_data.formatcode"></a>`formatCode` | `string option` |  |
| <a name="fld-num_data.values"></a>`values` | `(int * real) list` |  |

### <a name="type-series"></a>`series`

```sml
type series = {
  idx : int,
  order : int,
  name : string_data option,
  categories : string_data option,
  values : num_data option,
  xValues : num_data option,
  bubbleSizes : num_data option,
  raw : Xml.element option
}
```

One chart data series (`c:ser`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-series.idx"></a>`idx` | `int` |  |
| <a name="fld-series.order"></a>`order` | `int` |  |
| <a name="fld-series.name"></a>`name` | `string_data option` |  |
| <a name="fld-series.categories"></a>`categories` | `string_data option` |  |
| <a name="fld-series.values"></a>`values` | `num_data option` |  |
| <a name="fld-series.xvalues"></a>`xValues` | `num_data option` |  |
| <a name="fld-series.bubblesizes"></a>`bubbleSizes` | `num_data option` |  |
| <a name="fld-series.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-axis"></a>`axis`

```sml
type axis = {
  id : int,
  kind : string,
  position : string,
  title : string option,
  numFmt : string option,
  crossAx : int,
  minVal : real option,
  maxVal : real option,
  raw : Xml.element option
}
```

One chart axis (`c:catAx`, `c:valAx`, `c:dateAx`, `c:serAx`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis.id"></a>`id` | `int` |  |
| <a name="fld-axis.kind"></a>`kind` | `string` |  |
| <a name="fld-axis.position"></a>`position` | `string` |  |
| <a name="fld-axis.title"></a>`title` | `string option` |  |
| <a name="fld-axis.numfmt"></a>`numFmt` | `string option` |  |
| <a name="fld-axis.crossax"></a>`crossAx` | `int` |  |
| <a name="fld-axis.minval"></a>`minVal` | `real option` |  |
| <a name="fld-axis.maxval"></a>`maxVal` | `real option` |  |
| <a name="fld-axis.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-chart"></a>`chart`

```sml
type chart = {
  title : string option,
  plots : (chart_kind * series list) list,
  axes : axis list,
  legendPos : string option,
  externalDataRelId : string option,
  raw : Xml.document option
}
```

Parsed DrawingML ChartSpace (`c:chartSpace` or `cx:chartSpace`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chart.title"></a>`title` | `string option` |  |
| <a name="fld-chart.plots"></a>`plots` | `(chart_kind * series list) list` |  |
| <a name="fld-chart.axes"></a>`axes` | `axis list` |  |
| <a name="fld-chart.legendpos"></a>`legendPos` | `string option` |  |
| <a name="fld-chart.externaldatarelid"></a>`externalDataRelId` | `string option` |  |
| <a name="fld-chart.raw"></a>`raw` | `Xml.document option` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : Xml.document -> chart
```

`parse doc` parses a `c:chartSpace` or `cx:chartSpace` XML document.

### <a name="val-write"></a>`write`

```sml
val write : OoxmlNs.conformance -> chart -> Xml.document
```

`write conf ch` serializes `ch` into a schema-valid `c:chartSpace` XML document.

### <a name="val-updateseriesvalues"></a>`updateSeriesValues`

```sml
val updateSeriesValues : {seriesIdx : int, values : real list, formula : string option} -> chart -> chart
```

`updateSeriesValues spec ch` updates cached values and optional formula on series `seriesIdx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-updateseriesvalues.seriesidx"></a>`seriesIdx` | `int` |  |
| <a name="fld-updateseriesvalues.values"></a>`values` | `real list` |  |
| <a name="fld-updateseriesvalues.formula"></a>`formula` | `string option` |  |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_chart\_sig.sml; do not edit.</sub>
