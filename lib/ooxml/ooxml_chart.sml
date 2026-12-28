(* DrawingML Charts (c:, ISO/IEC 29500-1 section 21.2) and ChartEx (cx:)
   (docs/plans/lib/ooxml.md, M4).

   Implements: OOXML_CHART *)
structure OoxmlChart :> OOXML_CHART =
struct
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

  type string_data = {formula : string option, values : (int * string) list}
  type num_data = {formula : string option, formatCode : string option, values : (int * real) list}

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

  type chart = {
    title : string option,
    plots : (chart_kind * series list) list,
    axes : axis list,
    legendPos : string option,
    externalDataRelId : string option,
    raw : Xml.document option
  }

  fun findLoc (el, loc) = List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun findLocs (el, loc) = List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun valAttr (el, loc) = Option.mapPartial (fn c => Xml.attrVal (c, "val")) (findLoc (el, loc))
  fun isAsciiDigit c = c >= #"0" andalso c <= #"9"

  fun parseInfA (raw : string) : IntInf.int option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 orelse n > 32 then NONE
      else
        let
          val (neg, start) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          fun allDigits i =
            if i >= n then true
            else if isAsciiDigit (String.sub (s, i)) then allDigits (i + 1)
            else false
        in
          if start >= n orelse not (allDigits start) then NONE
          else
            let val body = String.extract (s, start, NONE)
            in IntInf.fromString (if neg then "~" ^ body else body) end
        end
    end

  fun parseIntA (raw : string) : int option =
    case parseInfA raw of
      NONE => NONE
    | SOME v => (SOME (IntInf.toInt v) handle Overflow => NONE)

  fun parseRealA (raw : string) : real option =
    let
      val s = Ascii.trim raw
      val n = String.size s
      fun scanDigits i =
        if i < n andalso isAsciiDigit (String.sub (s, i)) then scanDigits (i + 1) else i
    in
      if n = 0 orelse n > 64 then NONE
      else
        let
          val (neg, i0) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          val i1 = scanDigits i0
          val hasInt = i1 > i0
          val (hasDot, fracStart, i2) =
            if i1 < n andalso String.sub (s, i1) = #"." then (true, i1 + 1, scanDigits (i1 + 1))
            else (false, i1, i1)
          val hasFrac = hasDot andalso i2 > fracStart
        in
          if not hasInt andalso not hasFrac then NONE
          else
            let
              val intPart = if hasInt then String.substring (s, i0, i1 - i0) else "0"
              val fracPart =
                if hasFrac then "." ^ String.substring (s, fracStart, i2 - fracStart)
                else if hasDot then ".0"
                else ""
              val (expOk, expPart) =
                if i2 = n then (true, "")
                else if String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E" then
                  let
                    val (eNeg, e0) =
                      if i2 + 1 < n andalso String.sub (s, i2 + 1) = #"-" then (true, i2 + 2)
                      else if i2 + 1 < n andalso String.sub (s, i2 + 1) = #"+" then (false, i2 + 2)
                      else (false, i2 + 1)
                    val e1 = scanDigits e0
                  in
                    if e1 > e0 andalso e1 = n then
                      (true, "e" ^ (if eNeg then "~" else "") ^ String.substring (s, e0, e1 - e0))
                    else (false, "")
                  end
                else (false, "")
            in
              if not expOk then NONE
              else
                case Real.fromString ((if neg then "~" else "") ^ intPart ^ fracPart ^ expPart) of
                  SOME r => if Real.isFinite r then SOME r else NONE
                | NONE => NONE
            end
        end
    end

  fun fmtIntA (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun fmtRealA (r : real) : string =
    if not (Real.isFinite r) then "0"
    else if Real.== (r, 0.0) then "0"
    else String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

  fun parseStrData (container : Xml.element) : string_data option =
    let
      fun parsePts cEl =
        List.mapPartial (fn pt =>
          case (Option.mapPartial parseIntA (Xml.attrVal (pt, "idx")), findLoc (pt, "v")) of
            (SOME i, SOME v) => SOME (i, Xml.textContent v)
          | _ => NONE) (findLocs (cEl, "pt"))
    in
      case findLoc (container, "strRef") of
        SOME sr =>
          let
            val f = Option.map Xml.textContent (findLoc (sr, "f"))
            val pts = case findLoc (sr, "strCache") of SOME sc => parsePts sc | NONE => []
          in SOME {formula = f, values = pts} end
      | NONE =>
          (case findLoc (container, "strLit") of
             SOME sl => SOME {formula = NONE, values = parsePts sl}
           | NONE =>
               (case findLoc (container, "numRef") of
                  SOME nr =>
                    let
                      val f = Option.map Xml.textContent (findLoc (nr, "f"))
                      val pts = case findLoc (nr, "numCache") of SOME nc => parsePts nc | NONE => []
                    in SOME {formula = f, values = pts} end
                | NONE =>
                    (case findLoc (container, "numLit") of
                       SOME nl => SOME {formula = NONE, values = parsePts nl}
                     | NONE =>
                         (case findLoc (container, "v") of
                            SOME v => SOME {formula = NONE, values = [(0, Xml.textContent v)]}
                          | NONE => NONE))))
    end

  fun parseNumData (container : Xml.element) : num_data option =
    let
      fun parseCache cEl =
        let
          val fc = Option.map Xml.textContent (findLoc (cEl, "formatCode"))
          val pts =
            List.mapPartial (fn pt =>
              case (Option.mapPartial parseIntA (Xml.attrVal (pt, "idx")),
                    Option.mapPartial (fn v => parseRealA (Xml.textContent v)) (findLoc (pt, "v"))) of
                (SOME i, SOME r) => SOME (i, r)
              | _ => NONE) (findLocs (cEl, "pt"))
        in (fc, pts) end
    in
      case findLoc (container, "numRef") of
        SOME nr =>
          let
            val f = Option.map Xml.textContent (findLoc (nr, "f"))
            val (fc, pts) = case findLoc (nr, "numCache") of SOME nc => parseCache nc | NONE => (NONE, [])
          in SOME {formula = f, formatCode = fc, values = pts} end
      | NONE =>
          (case findLoc (container, "numLit") of
             SOME nl => let val (fc, pts) = parseCache nl in SOME {formula = NONE, formatCode = fc, values = pts} end
           | NONE => NONE)
    end

  fun parseSeries (sEl : Xml.element) : series = {
    idx = Option.getOpt (Option.mapPartial parseIntA (valAttr (sEl, "idx")), 0),
    order = Option.getOpt (Option.mapPartial parseIntA (valAttr (sEl, "order")), 0),
    name = Option.mapPartial parseStrData (findLoc (sEl, "tx")),
    categories = Option.mapPartial parseStrData (findLoc (sEl, "cat")),
    values = Option.mapPartial parseNumData (case findLoc (sEl, "val") of SOME e => SOME e | NONE => findLoc (sEl, "yVal")),
    xValues = Option.mapPartial parseNumData (findLoc (sEl, "xVal")),
    bubbleSizes = Option.mapPartial parseNumData (findLoc (sEl, "bubbleSize")),
    raw = SOME sEl
  }

  fun parseTitle (tEl : Xml.element) : string option =
    case findLoc (tEl, "tx") of
      NONE => NONE
    | SOME tx =>
        (case findLoc (tx, "rich") of
           SOME r => SOME (OoxmlDrawing.extractText (OoxmlDrawing.parseTextBody r))
         | NONE =>
             (case parseStrData tx of
                SOME {values = (_, s) :: _, ...} => SOME s
              | _ => NONE))

  fun parseAxis (aEl : Xml.element) : axis =
    let
      val scaling = findLoc (aEl, "scaling")
      val minV = Option.mapPartial (fn sc => Option.mapPartial parseRealA (valAttr (sc, "min"))) scaling
      val maxV = Option.mapPartial (fn sc => Option.mapPartial parseRealA (valAttr (sc, "max"))) scaling
    in
      {
        id = Option.getOpt (Option.mapPartial parseIntA (valAttr (aEl, "axId")), 0),
        kind = #localName (#name aEl),
        position = Option.getOpt (valAttr (aEl, "axPos"), "b"),
        title = Option.mapPartial parseTitle (findLoc (aEl, "title")),
        numFmt = Option.mapPartial (fn nf => Xml.attrVal (nf, "formatCode")) (findLoc (aEl, "numFmt")),
        crossAx = Option.getOpt (Option.mapPartial parseIntA (valAttr (aEl, "crossAx")), 0),
        minVal = minV,
        maxVal = maxV,
        raw = SOME aEl
      }
    end

  fun parse (doc : Xml.document) : chart =
    let
      val root = #root doc
      val extRel =
        case findLoc (root, "externalData") of
          NONE => NONE
        | SOME ed =>
            (case List.find (fn a => #localName (#name a) = "id") (#attributes ed) of
               SOME a => SOME (#value a)
             | NONE => NONE)
    in
      case findLoc (root, "chart") of
        NONE => {title = NONE, plots = [], axes = [], legendPos = NONE, externalDataRelId = extRel, raw = SOME doc}
      | SOME chEl =>
          let
            val title = Option.mapPartial parseTitle (findLoc (chEl, "title"))
            val legendPos = Option.mapPartial (fn lg => valAttr (lg, "legendPos")) (findLoc (chEl, "legend"))
            val (plots, axes) =
              case findLoc (chEl, "plotArea") of
                NONE => ([], [])
              | SOME pa =>
                  let
                    val psRev = ref ([] : (chart_kind * series list) list)
                    val axRev = ref ([] : axis list)
                    val () =
                      List.app
                        (fn e =>
                          let val loc = #localName (#name e)
                              val sers = List.map parseSeries (findLocs (e, "ser"))
                          in
                            case loc of
                              "barChart" =>
                                psRev := (BarChart {direction = Option.getOpt (valAttr (e, "barDir"), "col"),
                                                    grouping = Option.getOpt (valAttr (e, "grouping"), "clustered")}, sers) :: !psRev
                            | "bar3DChart" => psRev := (Bar3dChart, sers) :: !psRev
                            | "lineChart" => psRev := (LineChart {grouping = Option.getOpt (valAttr (e, "grouping"), "standard")}, sers) :: !psRev
                            | "line3DChart" => psRev := (Line3dChart, sers) :: !psRev
                            | "pieChart" => psRev := (PieChart, sers) :: !psRev
                            | "pie3DChart" => psRev := (Pie3dChart, sers) :: !psRev
                            | "doughnutChart" => psRev := (DoughnutChart, sers) :: !psRev
                            | "ofPieChart" => psRev := (OfPieChart, sers) :: !psRev
                            | "areaChart" => psRev := (AreaChart {grouping = Option.getOpt (valAttr (e, "grouping"), "standard")}, sers) :: !psRev
                            | "area3DChart" => psRev := (Area3dChart, sers) :: !psRev
                            | "scatterChart" => psRev := (ScatterChart {style = Option.getOpt (valAttr (e, "scatterStyle"), "lineMarker")}, sers) :: !psRev
                            | "bubbleChart" => psRev := (BubbleChart, sers) :: !psRev
                            | "radarChart" => psRev := (RadarChart, sers) :: !psRev
                            | "stockChart" => psRev := (StockChart, sers) :: !psRev
                            | "surfaceChart" => psRev := (SurfaceChart, sers) :: !psRev
                            | "surface3DChart" => psRev := (Surface3dChart, sers) :: !psRev
                            | "series" =>
                                psRev := (ChartEx (Option.getOpt (Xml.attrVal (e, "layoutId"), "chartEx")), sers) :: !psRev
                            | "plotAreaRegion" =>
                                List.app (fn se =>
                                  if #localName (#name se) = "series" then
                                    psRev := (ChartEx (Option.getOpt (Xml.attrVal (se, "layoutId"), "chartEx")), []) :: !psRev
                                  else ()) (Xml.childElements e)
                            | "catAx" => axRev := parseAxis e :: !axRev
                            | "valAx" => axRev := parseAxis e :: !axRev
                            | "dateAx" => axRev := parseAxis e :: !axRev
                            | "serAx" => axRev := parseAxis e :: !axRev
                            | _ => ()
                          end)
                        (Xml.childElements pa)
                  in (List.rev (!psRev), List.rev (!axRev)) end
          in
            {title = title, plots = plots, axes = axes, legendPos = legendPos, externalDataRelId = extRel, raw = SOME doc}
          end
    end

  fun write (conf : OoxmlNs.conformance) (ch : chart) : Xml.document =
    let
      val c = XmlBuild.ns {prefix = SOME "c", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDmlChart)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
      val b0 = OoxmlUnit.formatOnOff conf false
      val b1 = OoxmlUnit.formatOnOff conf true
      fun cVal (loc, v) = #node c loc [XmlBuild.attr ("val", v)] []

      fun wrTitleNode (t : string) =
        #node c "title" [] [
          #node c "tx" [] [
            #node c "rich" [] [
              #node a "bodyPr" [] [],
              #node a "lstStyle" [] [],
              #node a "p" [] [#node a "r" [] [#node a "t" [] [XmlBuild.txt t]]]
            ]
          ],
          cVal ("overlay", b0)
        ]

      fun wrStrData (tag, {formula, values} : string_data) =
        let
          val pts = List.map (fn (i, s) => #node c "pt" [XmlBuild.attr ("idx", fmtIntA i)] [#node c "v" [] [XmlBuild.txt s]]) values
          val cnt = cVal ("ptCount", fmtIntA (length values))
          val cache = #node c "strCache" [] (cnt :: pts)
        in
          case formula of
            SOME f => #node c tag [] [#node c "strRef" [] [#node c "f" [] [XmlBuild.txt f], cache]]
          | NONE => #node c tag [] [#node c "strLit" [] (cnt :: pts)]
        end

      fun wrNumData (tag, {formula, formatCode, values} : num_data) =
        let
          val fmt = case formatCode of SOME fc => [#node c "formatCode" [] [XmlBuild.txt fc]] | NONE => []
          val finiteVals = List.filter (fn (_, v) => Real.isFinite v) values
          val pts = List.map (fn (i, v) => #node c "pt" [XmlBuild.attr ("idx", fmtIntA i)] [#node c "v" [] [XmlBuild.txt (fmtRealA v)]]) finiteVals
          val cnt = cVal ("ptCount", fmtIntA (length finiteVals))
        in
          case formula of
            SOME f => #node c tag [] [#node c "numRef" [] [#node c "f" [] [XmlBuild.txt f], #node c "numCache" [] (fmt @ [cnt] @ pts)]]
          | NONE => #node c tag [] [#node c "numLit" [] (fmt @ [cnt] @ pts)]
        end

      fun wrSeries (s : series) =
        let
          val items =
            [cVal ("idx", fmtIntA (#idx s)), cVal ("order", fmtIntA (#order s))]
            @ (case #name s of SOME sd => [wrStrData ("tx", sd)] | NONE => [])
            @ (case #categories s of SOME sd => [wrStrData ("cat", sd)] | NONE => [])
            @ (case #xValues s of SOME nd => [wrNumData ("xVal", nd)] | NONE => [])
            @ (case #values s of SOME nd => [wrNumData (if isSome (#xValues s) then "yVal" else "val", nd)] | NONE => [])
            @ (case #bubbleSizes s of SOME nd => [wrNumData ("bubbleSize", nd)] | NONE => [])
        in #node c "ser" [] items end

      val axIds =
        case #axes ch of
          [] => [1001, 1002]
        | axs => List.map #id axs

      fun wrPlot (kind, sers) =
        let
          val sNodes = List.map wrSeries sers
          val axIdNodes = List.map (fn id => cVal ("axId", fmtIntA id)) axIds
        in
          case kind of
            BarChart {direction, grouping} =>
              #node c "barChart" [] ([cVal ("barDir", direction), cVal ("grouping", grouping)] @ sNodes @ axIdNodes)
          | Bar3dChart => #node c "bar3DChart" [] (sNodes @ axIdNodes)
          | LineChart {grouping} => #node c "lineChart" [] ([cVal ("grouping", grouping)] @ sNodes @ axIdNodes)
          | Line3dChart => #node c "line3DChart" [] (sNodes @ axIdNodes)
          | PieChart => #node c "pieChart" [] sNodes
          | Pie3dChart => #node c "pie3DChart" [] sNodes
          | DoughnutChart => #node c "doughnutChart" [] sNodes
          | OfPieChart => #node c "ofPieChart" [] sNodes
          | AreaChart {grouping} => #node c "areaChart" [] ([cVal ("grouping", grouping)] @ sNodes @ axIdNodes)
          | Area3dChart => #node c "area3DChart" [] (sNodes @ axIdNodes)
          | ScatterChart {style} => #node c "scatterChart" [] ([cVal ("scatterStyle", style)] @ sNodes @ axIdNodes)
          | BubbleChart => #node c "bubbleChart" [] (sNodes @ axIdNodes)
          | RadarChart => #node c "radarChart" [] ([cVal ("radarStyle", "marker")] @ sNodes @ axIdNodes)
          | StockChart => #node c "stockChart" [] (sNodes @ axIdNodes)
          | SurfaceChart => #node c "surfaceChart" [] (sNodes @ axIdNodes)
          | Surface3dChart => #node c "surface3DChart" [] (sNodes @ axIdNodes)
          | ChartEx _ => #node c "barChart" [] ([cVal ("barDir", "col"), cVal ("grouping", "clustered")] @ sNodes @ axIdNodes)
        end

      val isPieOnly =
        not (null (#plots ch))
        andalso List.all (fn (PieChart, _) => true | (Pie3dChart, _) => true
                           | (DoughnutChart, _) => true | (OfPieChart, _) => true | _ => false) (#plots ch)

      val isScatterOrBubble =
        List.exists (fn (ScatterChart _, _) => true | (BubbleChart, _) => true | _ => false) (#plots ch)

      val effAxes =
        case #axes ch of
          [] =>
            if isPieOnly then []
            else if isScatterOrBubble then [
              {id = 1001, kind = "valAx", position = "b", title = NONE, numFmt = NONE, crossAx = 1002, minVal = NONE, maxVal = NONE, raw = NONE},
              {id = 1002, kind = "valAx", position = "l", title = NONE, numFmt = NONE, crossAx = 1001, minVal = NONE, maxVal = NONE, raw = NONE}
            ]
            else [
              {id = 1001, kind = "catAx", position = "b", title = NONE, numFmt = NONE, crossAx = 1002, minVal = NONE, maxVal = NONE, raw = NONE},
              {id = 1002, kind = "valAx", position = "l", title = NONE, numFmt = NONE, crossAx = 1001, minVal = NONE, maxVal = NONE, raw = NONE}
            ]
        | axs => axs

      fun wrAxis (ax : axis) =
        let
          val axKind =
            case #kind ax of
              "catAx" => "catAx" | "valAx" => "valAx" | "dateAx" => "dateAx" | "serAx" => "serAx" | _ => "valAx"
          val scChs =
            [cVal ("orientation", "minMax")]
            @ (case #maxVal ax of SOME m => if Real.isFinite m then [cVal ("max", fmtRealA m)] else [] | NONE => [])
            @ (case #minVal ax of SOME m => if Real.isFinite m then [cVal ("min", fmtRealA m)] else [] | NONE => [])
          val titleChs = case #title ax of SOME t => [wrTitleNode t] | NONE => []
          val numFmtChs =
            case #numFmt ax of
              SOME nf => [#node c "numFmt" [XmlBuild.attr ("formatCode", nf), XmlBuild.attr ("sourceLinked", b0)] []]
            | NONE => []
        in
          #node c axKind [] (
            [cVal ("axId", fmtIntA (#id ax)),
             #node c "scaling" [] scChs,
             cVal ("delete", b0),
             cVal ("axPos", #position ax)]
            @ titleChs
            @ numFmtChs
            @ [cVal ("crossAx", fmtIntA (#crossAx ax))]
          )
        end

      val titleNode =
        case #title ch of
          NONE => []
        | SOME t => [wrTitleNode t]
      val legendNode =
        case #legendPos ch of
          NONE => []
        | SOME lp => [#node c "legend" [] [cVal ("legendPos", lp), cVal ("overlay", b0)]]
      val extNode =
        case #externalDataRelId ch of
          NONE => []
        | SOME rid => [#node c "externalData" [#attr r ("id", rid)] []]

      val root =
        #el c "chartSpace" [#decl c, #decl a, #decl r] (
          [#node c "chart" [] (
             titleNode
             @ [#node c "plotArea" [] (List.map wrPlot (#plots ch) @ List.map wrAxis effAxes)]
             @ legendNode
             @ [cVal ("plotVisOnly", b1)]
           )]
          @ extNode
        )
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  fun updateSeriesValues {seriesIdx, values, formula} (ch : chart) : chart =
    let
      fun indexList (_, [], acc) = List.rev acc
        | indexList (i, x :: xs, acc) = indexList (i + 1, xs, (i, x) :: acc)
      val indexed = indexList (0, values, [])
      fun updSer (s : series) =
        if #idx s <> seriesIdx then s
        else
          let
            val oldFmt = Option.mapPartial #formatCode (#values s)
            val newFormula = case formula of SOME f => SOME f | NONE => Option.mapPartial #formula (#values s)
          in
            {
              idx = #idx s, order = #order s, name = #name s, categories = #categories s,
              values = SOME {formula = newFormula, formatCode = oldFmt, values = indexed},
              xValues = #xValues s, bubbleSizes = #bubbleSizes s, raw = NONE
            }
          end
    in
      {
        title = #title ch,
        plots = List.map (fn (k, ss) => (k, List.map updSer ss)) (#plots ch),
        axes = #axes ch,
        legendPos = #legendPos ch,
        externalDataRelId = #externalDataRelId ch,
        raw = NONE
      }
    end
end
