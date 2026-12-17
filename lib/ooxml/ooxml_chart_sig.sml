(* DrawingML Charts (`c:`, ISO/IEC 29500-1 section 21.2) and Office 2016+
   ChartEx (`cx:`) reader, creator, and updater.

   Area: Data formats *)
signature OOXML_CHART =
sig
  (* All 16 ECMA-376 standard chart families plus Office 2016+ ChartEx (`cx:`). *)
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

  (* String series reference / cache (`c:strRef` / `c:strLit` / `c:strCache`). *)
  type string_data = {
    formula : string option,
    values : (int * string) list
  }

  (* Numeric series reference / cache (`c:numRef` / `c:numLit` / `c:numCache`). *)
  type num_data = {
    formula : string option,
    formatCode : string option,
    values : (int * real) list
  }

  (* One chart data series (`c:ser`). *)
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

  (* One chart axis (`c:catAx`, `c:valAx`, `c:dateAx`, `c:serAx`). *)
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

  (* Parsed DrawingML ChartSpace (`c:chartSpace` or `cx:chartSpace`). *)
  type chart = {
    title : string option,
    plots : (chart_kind * series list) list,
    axes : axis list,
    legendPos : string option,
    externalDataRelId : string option,
    raw : Xml.document option
  }

  (* `parse doc` parses a `c:chartSpace` or `cx:chartSpace` XML document. *)
  val parse : Xml.document -> chart

  (* `write conf ch` serializes `ch` into a schema-valid `c:chartSpace` XML document. *)
  val write : OoxmlNs.conformance -> chart -> Xml.document

  (* `updateSeriesValues spec ch` updates cached values and optional formula on series `seriesIdx`. *)
  val updateSeriesValues : {seriesIdx : int, values : real list, formula : string option} -> chart -> chart
end
