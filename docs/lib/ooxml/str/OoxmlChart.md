# structure OoxmlChart

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlChart**

|  |  |
| --- | --- |
| Signature | [`OOXML_CHART`](../sig/OOXML_CHART.md) |
| Status | required |
| Members | 9 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_chart.sml](../../../../lib/ooxml/ooxml_chart.sml) |

## Synopsis

```sml
structure OoxmlChart :> OOXML_CHART
```

DrawingML Charts (c:, ISO/IEC 29500-1 section 21.2) and ChartEx (cx:)
(docs/plans/lib/ooxml.md, M4).

## Members

What each means is on [`OOXML_CHART`](../sig/OOXML_CHART.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`axis`](../sig/OOXML_CHART.md#type-axis) | `{crossAx : int, id : int, kind : string, maxVal : real option, minVal : real option, numFmt : string option, position : string, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, title : string option}` |
| type | [`chart`](../sig/OOXML_CHART.md#type-chart) | `{axes : axis list, externalDataRelId : string option, legendPos : string option, plots : (chart_kind * series list) list, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option, title : string option}` |
| datatype | [`chart_kind`](../sig/OOXML_CHART.md#type-chart_kind) | `BarChart` &#124; `Bar3dChart` &#124; `LineChart` &#124; `Line3dChart` &#124; `PieChart` &#124; `Pie3dChart` &#124; `DoughnutChart` &#124; `OfPieChart` &#124; `AreaChart` &#124; `Area3dChart` &#124; `ScatterChart` &#124; `BubbleChart` &#124; `RadarChart` &#124; `StockChart` &#124; `SurfaceChart` &#124; `Surface3dChart` &#124; `ChartEx` |
| type | [`num_data`](../sig/OOXML_CHART.md#type-num_data) | `{formatCode : string option, formula : string option, values : (int * real) list}` |
| type | [`series`](../sig/OOXML_CHART.md#type-series) | `{bubbleSizes : num_data option, categories : string_data option, idx : int, name : string_data option, order : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, values : num_data option, xValues : num_data option}` |
| type | [`string_data`](../sig/OOXML_CHART.md#type-string_data) | `{formula : string option, values : (int * string) list}` |
| val | [`parse`](../sig/OOXML_CHART.md#val-parse) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> chart` |
| val | [`updateSeriesValues`](../sig/OOXML_CHART.md#val-updateseriesvalues) | `{formula : string option, seriesIdx : int, values : real list} -> chart -> chart` |
| val | [`write`](../sig/OOXML_CHART.md#val-write) | `OoxmlNs.conformance -> chart -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_chart.sml; do not edit.</sub>
