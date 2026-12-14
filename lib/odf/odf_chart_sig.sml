(* OASIS ODF Part 3 section 11 Charts (`<office:chart>` / `.odc` / `Object N/`).

   Area: Data formats *)
signature ODF_CHART =
sig
  (* One plotted data series inside a chart plot area. *)
  type series = {
    label : string option,
    valuesRange : string option,
    values : real list,
    styleName : string option
  }

  (* Parsed ODF chart document model. *)
  type chart = {
    chartClass : string,
    title : string option,
    subtitle : string option,
    categories : string list,
    series : series list,
    raw : Xml.document option
  }

  (* `parse doc` parses an ODF `<office:document-content>` containing `<office:chart>`. *)
  val parse : Xml.document -> chart

  (* `write ver ch` emits a schema-valid ODF `<office:document-content>` chart with embedded local data table. *)
  val write : OdfNs.odf_version -> chart -> Xml.document

  (* `updateSeriesValues {seriesIdx, values} ch` replaces the numeric values of 0-based `seriesIdx` in `ch`. *)
  val updateSeriesValues : {seriesIdx : int, values : real list} -> chart -> chart
end
