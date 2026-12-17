(* OASIS ODF Part 3 section 11 Charts codec (docs/plans/lib/odf.md, M4).

   Implements: ODF_CHART *)
structure OdfChart :> ODF_CHART =
struct
  type series = {
    label : string option,
    valuesRange : string option,
    values : real list,
    styleName : string option
  }

  type chart = {
    chartClass : string,
    title : string option,
    subtitle : string option,
    categories : string list,
    series : series list,
    raw : Xml.document option
  }

  fun parseReal s =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (Ascii.trim s))

  fun parse (doc : Xml.document) : chart =
    let
      val root = #root doc
      val chartElOpt =
        case Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "body"}) of
          SOME body =>
            (case Xml.findChild (body, {uri = SOME OdfNs.nsOffice, localName = "chart"}) of
               SOME oc => Xml.findChild (oc, {uri = SOME OdfNs.nsChart, localName = "chart"})
             | NONE => NONE)
        | NONE => NONE
    in
      case chartElOpt of
        NONE => {chartClass = "chart:bar", title = NONE, subtitle = NONE, categories = [], series = [], raw = SOME doc}
      | SOME ce =>
          let
            val cls = Option.getOpt (Xml.attrValQ (ce, {uri = SOME OdfNs.nsChart, localName = "class"}), "chart:bar")
            val title = Option.map Xml.textContent (Xml.findChild (ce, {uri = SOME OdfNs.nsChart, localName = "title"}))
            val subtitle = Option.map Xml.textContent (Xml.findChild (ce, {uri = SOME OdfNs.nsChart, localName = "subtitle"}))
            (* Read local <table:table> inside <chart:chart> when present *)
            val (cats, colLabels, colVals) =
              case Xml.findChild (ce, {uri = SOME OdfNs.nsTable, localName = "table"}) of
                NONE => ([], [], [])
              | SOME tbl =>
                  let
                    val hdrRow =
                      case Xml.findChild (tbl, {uri = SOME OdfNs.nsTable, localName = "table-header-rows"}) of
                        SOME hr => Xml.findChild (hr, {uri = SOME OdfNs.nsTable, localName = "table-row"})
                      | NONE => NONE
                    val labels =
                      case hdrRow of
                        NONE => []
                      | SOME r =>
                          (case Xml.findChildren (r, {uri = SOME OdfNs.nsTable, localName = "table-cell"}) of
                             _ :: rest => List.map Xml.textContent rest
                           | [] => [])
                    val dataRows =
                      case Xml.findChild (tbl, {uri = SOME OdfNs.nsTable, localName = "table-rows"}) of
                        SOME rs => Xml.findChildren (rs, {uri = SOME OdfNs.nsTable, localName = "table-row"})
                      | NONE => Xml.findChildren (tbl, {uri = SOME OdfNs.nsTable, localName = "table-row"})
                    val parsedRows =
                      List.map (fn r =>
                        let
                          val cells = Xml.findChildren (r, {uri = SOME OdfNs.nsTable, localName = "table-cell"})
                        in
                          case cells of
                            c0 :: rest =>
                              let
                                val cat = Xml.textContent c0
                                val nums = List.map (fn c =>
                                  case Option.mapPartial parseReal (Xml.attrValQ (c, {uri = SOME OdfNs.nsOffice, localName = "value"})) of
                                    SOME x => x
                                  | NONE => Option.getOpt (parseReal (Xml.textContent c), 0.0)) rest
                              in (cat, nums) end
                          | [] => ("", [])
                        end) dataRows
                    val cList = List.map #1 parsedRows
                    val nCols = List.foldl (fn ((_, ns), m) => Int.max (m, length ns)) 0 parsedRows
                    val cols =
                      List.tabulate (nCols, fn ci =>
                        List.map (fn (_, ns) => if ci < length ns then List.nth (ns, ci) else 0.0) parsedRows)
                  in (cList, labels, cols) end

            val plotSeries =
              case Xml.findChild (ce, {uri = SOME OdfNs.nsChart, localName = "plot-area"}) of
                NONE => []
              | SOME pa =>
                  let
                    val sEls = Xml.findChildren (pa, {uri = SOME OdfNs.nsChart, localName = "series"})
                    fun build (i, []) = []
                      | build (i, se :: rest) =
                          let
                            val s : series = {
                              label = if i < length colLabels then SOME (List.nth (colLabels, i)) else NONE,
                              valuesRange = Xml.attrValQ (se, {uri = SOME OdfNs.nsChart, localName = "values-cell-range-address"}),
                              values = if i < length colVals then List.nth (colVals, i) else [],
                              styleName = Xml.attrValQ (se, {uri = SOME OdfNs.nsChart, localName = "style-name"})
                            }
                          in s :: build (i + 1, rest) end
                  in build (0, sEls) end
          in
            {chartClass = cls, title = title, subtitle = subtitle,
             categories = cats, series = plotSeries, raw = SOME doc}
          end
    end

  fun write (ver : OdfNs.odf_version) (ch : chart) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val chartNs = XmlBuild.ns {prefix = SOME "chart", uri = OdfNs.nsChart}
      val table = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val text = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}

      val titleNodes =
        case #title ch of
          NONE => []
        | SOME t => [#node chartNs "title" [] [#node text "p" [] [XmlBuild.txt t]]]
      val subNodes =
        case #subtitle ch of
          NONE => []
        | SOME s => [#node chartNs "subtitle" [] [#node text "p" [] [XmlBuild.txt s]]]
      val seriesNodes =
        List.map (fn s : series =>
          let
            val rngA = case #valuesRange s of SOME r => [#attr chartNs ("values-cell-range-address", r)] | NONE => []
            val stA = case #styleName s of SOME st => [#attr chartNs ("style-name", st)] | NONE => []
          in #node chartNs "series" (rngA @ stA) [] end) (#series ch)

      val nRows = List.foldl (fn (s : series, m) => Int.max (m, length (#values s))) (length (#categories ch)) (#series ch)
      val hdrCells =
        #node table "table-cell" [] [] ::
        List.map (fn s : series =>
          #node table "table-cell" [#attr office ("value-type", "string")]
            [#node text "p" [] [XmlBuild.txt (Option.getOpt (#label s, "Series"))]]) (#series ch)
      val bodyRows =
        List.tabulate (nRows, fn ri =>
          let
            val catStr = if ri < length (#categories ch) then List.nth (#categories ch, ri) else "Row " ^ Int.toString (ri + 1)
            val valCells =
              List.map (fn s : series =>
                let val v = if ri < length (#values s) then List.nth (#values s, ri) else 0.0
                    val vs = OdfUnit.formatReal v
                in
                  #node table "table-cell" [#attr office ("value-type", "float"), #attr office ("value", vs)]
                    [#node text "p" [] [XmlBuild.txt vs]]
                end) (#series ch)
          in
            #node table "table-row" []
              (#node table "table-cell" [#attr office ("value-type", "string")] [#node text "p" [] [XmlBuild.txt catStr]] :: valCells)
          end)
      val tblNode =
        #node table "table" [#attr table ("name", "local-table")] [
          #node table "table-header-rows" [] [#node table "table-row" [] hdrCells],
          #node table "table-rows" [] bodyRows
        ]
      val chartEl =
        #node chartNs "chart" [#attr chartNs ("class", #chartClass ch)]
          (titleNodes @ subNodes @ [#node chartNs "plot-area" [] seriesNodes, tblNode])
      val root =
        #el office "document-content"
          [#decl office, #decl chartNs, #decl table, #decl text,
           #attr office ("version", OdfNs.versionToString ver)]
          [#node office "body" [] [#node office "chart" [] [chartEl]]]
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end

  fun updateSeriesValues {seriesIdx : int, values : real list} (ch : chart) : chart =
    let
      fun upd (_, []) = []
        | upd (i, (s : series) :: rest) =
            if i = seriesIdx then
              {label = #label s, valuesRange = #valuesRange s, values = values, styleName = #styleName s} :: rest
            else s :: upd (i + 1, rest)
    in
      {chartClass = #chartClass ch, title = #title ch, subtitle = #subtitle ch,
       categories = #categories ch, series = upd (0, #series ch), raw = NONE}
    end
end
