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

  fun parseRealAscii (s : string) : real option =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+") then 1 else 0
      val i1 = scanDigits i0
      val hasInt = i1 > i0
      val (hasDot, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in (true, j, j > i1 + 1) end
        else (false, i1, false)
      val valid =
        if not (hasInt orelse hasFrac) then false
        else if i2 = n then true
        else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
          let
            val e0 =
              if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"+") then
                i2 + 2
              else i2 + 1
            val e1 = scanDigits e0
          in e1 > e0 andalso e1 = n end
        else false
    in
      if not valid then NONE
      else
        let
          val buf = CharBuf.new (n + 3)
          val () = if i0 = 1 andalso String.sub (t, 0) = #"-" then CharBuf.pushChar (buf, #"~") else ()
          val () =
            if hasInt then CharBuf.pushString (buf, String.substring (t, i0, i1 - i0))
            else CharBuf.pushChar (buf, #"0")
          val () =
            if hasDot then
              (CharBuf.pushChar (buf, #".");
               if hasFrac then CharBuf.pushString (buf, String.substring (t, i1 + 1, i2 - (i1 + 1)))
               else CharBuf.pushChar (buf, #"0"))
            else ()
          val () =
            if i2 < n then
              let val expStart = i2 + 1
              in
                CharBuf.pushChar (buf, #"e");
                if expStart < n andalso String.sub (t, expStart) = #"-" then
                  (CharBuf.pushChar (buf, #"~"); CharBuf.pushString (buf, String.extract (t, expStart + 1, NONE)))
                else if expStart < n andalso String.sub (t, expStart) = #"+" then
                  CharBuf.pushString (buf, String.extract (t, expStart + 1, NONE))
                else
                  CharBuf.pushString (buf, String.extract (t, expStart, NONE))
              end
            else ()
        in
          case Real.fromString (CharBuf.toString buf) of
            SOME r => if Real.isFinite r then SOME r else NONE
          | NONE => NONE
        end
    end

  fun parseNonNegIntCapped (raw : string, maxVal : int) : int option =
    let
      val t = Ascii.trim raw
      val n = String.size t
      fun lp (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (t, i)
          in
            if not (Char.isDigit c) then NONE
            else
              let
                val d = Char.ord c - Char.ord #"0"
                val next =
                  if acc >= maxVal orelse d > maxVal orelse acc > (maxVal - d) div 10 then maxVal
                  else acc * 10 + d
              in lp (i + 1, next) end
          end
    in
      if n = 0 then NONE else lp (0, 0)
    end

  fun isXmlWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun collapseWsRun (s : string, prevEndedSpace : bool, buf : CharBuf.t) : bool =
    let
      val n = String.size s
      fun loop (i, inSp) =
        if i >= n then inSp
        else
          let val c = String.sub (s, i)
          in
            if isXmlWs c then
              if inSp then loop (i + 1, true)
              else (CharBuf.pushChar (buf, #" "); loop (i + 1, true))
            else (CharBuf.pushChar (buf, c); loop (i + 1, false))
          end
    in loop (0, prevEndedSpace) end

  fun decodeWsNodes (nodes : Xml.node list) : string =
    let
      val buf = CharBuf.new 64
      val spaceBudget = ref 65536
      fun walk (ns : Xml.node list, prevSp : bool) : bool =
        case ns of
          [] => prevSp
        | Xml.Text s :: rest =>
            walk (rest, collapseWsRun (s, prevSp, buf))
        | Xml.Element el :: rest =>
            let
              val uri = Option.getOpt (#uri (#name el), "")
              val loc = #localName (#name el)
            in
              if uri = OdfNs.nsText andalso loc = "s" then
                let
                  val cnt =
                    case Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "c"}) of
                      NONE => 1
                    | SOME s => Option.getOpt (parseNonNegIntCapped (s, 4096), 1)
                  val capped = Int.min (cnt, !spaceBudget)
                  val () = spaceBudget := !spaceBudget - capped
                  val () = if capped > 0 then CharBuf.pushString (buf, CharVector.tabulate (capped, fn _ => #" ")) else ()
                in walk (rest, false) end
              else if uri = OdfNs.nsText andalso loc = "tab" then
                (CharBuf.pushChar (buf, #"\t"); walk (rest, false))
              else if uri = OdfNs.nsText andalso loc = "line-break" then
                (CharBuf.pushChar (buf, #"\n"); walk (rest, false))
              else if uri = OdfNs.nsOffice andalso loc = "annotation" then
                walk (rest, prevSp)
              else if uri = OdfNs.nsText andalso loc = "note" then
                walk (rest, prevSp)
              else
                let val endSp = walk (#children el, prevSp)
                in walk (rest, endSp) end
            end
        | _ :: rest => walk (rest, prevSp)
      val _ = walk (nodes, false)
    in CharBuf.toString buf end

  fun encodeWsNodes (s : string) : Xml.node list =
    let
      val textNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val n = String.size s
      val accRev = ref ([] : Xml.node list)
      val curBuf = CharBuf.new 32
      fun flushText () =
        if CharBuf.length curBuf > 0 then
          (accRev := Xml.Text (CharBuf.toString curBuf) :: !accRev; CharBuf.clear curBuf)
        else ()
      fun emitSpaces (cnt : int, atStart : bool) =
        if cnt <= 0 then ()
        else if atStart then
          let
            val () = flushText ()
            val attrs = if cnt = 1 then [] else [#attr textNs ("c", Int.toString cnt)]
          in accRev := #node textNs "s" attrs [] :: !accRev end
        else if cnt = 1 then
          CharBuf.pushChar (curBuf, #" ")
        else
          let
            val () = CharBuf.pushChar (curBuf, #" ")
            val () = flushText ()
            val rem = cnt - 1
            val attrs = if rem = 1 then [] else [#attr textNs ("c", Int.toString rem)]
          in accRev := #node textNs "s" attrs [] :: !accRev end
      fun loop (i : int, atStart : bool) =
        if i >= n then flushText ()
        else
          let val c = String.sub (s, i)
          in
            if c = #" " then
              let
                fun countSp j = if j < n andalso String.sub (s, j) = #" " then countSp (j + 1) else j
                val j = countSp (i + 1)
              in emitSpaces (j - i, atStart); loop (j, false) end
            else if c = #"\t" then
              (flushText (); accRev := #node textNs "tab" [] [] :: !accRev; loop (i + 1, false))
            else if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in flushText (); accRev := #node textNs "line-break" [] [] :: !accRev; loop (nextI, false) end
            else if c = #"\n" then
              (flushText (); accRev := #node textNs "line-break" [] [] :: !accRev; loop (i + 1, false))
            else
              (CharBuf.pushChar (curBuf, c); loop (i + 1, false))
          end
      val () = loop (0, true)
    in List.rev (!accRev) end

  fun extractParasText (el : Xml.element) : string =
    let
      val ps =
        List.map (fn p => decodeWsNodes (#children p))
          (List.filter (fn ch =>
             #uri (#name ch) = SOME OdfNs.nsText
             andalso (#localName (#name ch) = "p" orelse #localName (#name ch) = "h"))
             (Xml.childElements el))
    in
      if null ps then decodeWsNodes (#children el)
      else String.concatWith "\n" ps
    end

  fun extractCellText (c : Xml.element) : string =
    case Xml.attrValQ (c, {uri = SOME OdfNs.nsOffice, localName = "string-value"}) of
      SOME sv => sv
    | NONE => extractParasText c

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
            val title = Option.map extractParasText (Xml.findChild (ce, {uri = SOME OdfNs.nsChart, localName = "title"}))
            val subtitle = Option.map extractParasText (Xml.findChild (ce, {uri = SOME OdfNs.nsChart, localName = "subtitle"}))
            (* Read local <table:table> inside <chart:chart> when present *)
            val (cats, colLabelsVec, colValsVec) =
              case Xml.findChild (ce, {uri = SOME OdfNs.nsTable, localName = "table"}) of
                NONE => ([], Vector.fromList [], Vector.fromList [])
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
                             _ :: rest => List.map extractCellText rest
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
                                val cat = extractCellText c0
                                val nums =
                                  Vector.fromList (List.map (fn c =>
                                    case Option.mapPartial parseRealAscii (Xml.attrValQ (c, {uri = SOME OdfNs.nsOffice, localName = "value"})) of
                                      SOME x => x
                                    | NONE => Option.getOpt (parseRealAscii (extractCellText c), 0.0)) rest)
                              in (cat, nums) end
                          | [] => ("", Vector.fromList [])
                        end) dataRows
                    val cList = List.map #1 parsedRows
                    val nCols = List.foldl (fn ((_, nv), m) => Int.max (m, Vector.length nv)) 0 parsedRows
                    val cols =
                      Vector.tabulate (nCols, fn ci =>
                        List.map (fn (_, nv) => if ci < Vector.length nv then Vector.sub (nv, ci) else 0.0) parsedRows)
                  in (cList, Vector.fromList labels, cols) end

            val nLabels = Vector.length colLabelsVec
            val nCols = Vector.length colValsVec
            val plotSeries =
              case Xml.findChild (ce, {uri = SOME OdfNs.nsChart, localName = "plot-area"}) of
                NONE => []
              | SOME pa =>
                  let
                    val sEls = Xml.findChildren (pa, {uri = SOME OdfNs.nsChart, localName = "series"})
                    fun build (_, [], acc) = List.rev acc
                      | build (i, se :: rest, acc) =
                          let
                            val s : series = {
                              label = if i < nLabels then SOME (Vector.sub (colLabelsVec, i)) else NONE,
                              valuesRange = Xml.attrValQ (se, {uri = SOME OdfNs.nsChart, localName = "values-cell-range-address"}),
                              values = if i < nCols then Vector.sub (colValsVec, i) else [],
                              styleName = Xml.attrValQ (se, {uri = SOME OdfNs.nsChart, localName = "style-name"})
                            }
                          in build (i + 1, rest, s :: acc) end
                  in build (0, sEls, []) end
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
        | SOME t => [#node chartNs "title" [] [#node text "p" [] (encodeWsNodes t)]]
      val subNodes =
        case #subtitle ch of
          NONE => []
        | SOME s => [#node chartNs "subtitle" [] [#node text "p" [] (encodeWsNodes s)]]
      val seriesNodes =
        List.map (fn s : series =>
          let
            val rngA = case #valuesRange s of SOME r => [#attr chartNs ("values-cell-range-address", r)] | NONE => []
            val stA = case #styleName s of SOME st => [#attr chartNs ("style-name", st)] | NONE => []
          in #node chartNs "series" (rngA @ stA) [] end) (#series ch)

      val catsVec = Vector.fromList (#categories ch)
      val nCats = Vector.length catsVec
      val seriesVecs = List.map (fn s : series => (s, Vector.fromList (#values s))) (#series ch)
      val nSeries = length seriesVecs
      val nRows = List.foldl (fn ((_, v), m) => Int.max (m, Vector.length v)) nCats seriesVecs
      val hdrCells =
        #node table "table-cell" [] [] ::
        List.map (fn (s : series, _) =>
          #node table "table-cell" [#attr office ("value-type", "string")]
            [#node text "p" [] (encodeWsNodes (Option.getOpt (#label s, "Series")))]) seriesVecs
      val bodyRows =
        List.tabulate (nRows, fn ri =>
          let
            val catStr = if ri < nCats then Vector.sub (catsVec, ri) else "Row " ^ Int.toString (ri + 1)
            val valCells =
              List.map (fn (_, vVec) =>
                let
                  val v = if ri < Vector.length vVec then Vector.sub (vVec, ri) else 0.0
                  val vs = OdfUnit.formatReal v
                in
                  #node table "table-cell" [#attr office ("value-type", "float"), #attr office ("value", vs)]
                    [#node text "p" [] [XmlBuild.txt vs]]
                end) seriesVecs
          in
            #node table "table-row" []
              (#node table "table-cell" [#attr office ("value-type", "string")] [#node text "p" [] (encodeWsNodes catStr)] :: valCells)
          end)
      val colHeaderNodes = [#node table "table-header-columns" [] [#node table "table-column" [] []]]
      val colDataNodes =
        if nSeries <= 0 then []
        else if nSeries = 1 then [#node table "table-columns" [] [#node table "table-column" [] []]]
        else [#node table "table-columns" [] [#node table "table-column" [#attr table ("number-columns-repeated", Int.toString nSeries)] []]]
      val rowSections =
        [#node table "table-header-rows" [] [#node table "table-row" [] hdrCells]] @
        (if null bodyRows then [] else [#node table "table-rows" [] bodyRows])
      val tblNode =
        #node table "table" [#attr table ("name", "local-table")]
          (colHeaderNodes @ colDataNodes @ rowSections)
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
    if seriesIdx < 0 then ch
    else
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
