(* OASIS ODF Part 3 Spreadsheets (.ods/.ots/.fods) reader, OpenFormula
   evaluator with cycle detection, RELAX-NG-valid creator, and surgical
   updater with automatic repeated-row/col splitting (docs/plans/lib/odf.md, M7-M8).

   Implements: ODF_ODS *)
structure OdfOds :> ODF_ODS =
struct
  datatype cell_value =
      CellEmpty
    | CellFloat of real
    | CellPercentage of real
    | CellCurrency of {amount : real, currency : string}
    | CellDate of string
    | CellTime of DateTime.duration
    | CellBool of bool
    | CellString of string

  type cell = {
    row : int,
    col : int,
    value : cell_value,
    formula : string option,
    displayText : string,
    styleName : string option,
    colSpan : int,
    rowSpan : int,
    annotation : string option
  }

  type sheet_info = {
    index : int,
    name : string,
    protected : bool
  }

  type named_expr = {
    name : string,
    expression : string,
    baseCell : string option
  }

  type read_limits = {
    maxExpandedCells : int,
    maxExpandedRows : int
  }

  val defaultReadLimits : read_limits = {
    maxExpandedCells = 500000,
    maxExpandedRows = 200000
  }

  type workbook = {
    pkg : OdfPackage.package,
    ownsPkg : bool
  }

  type editor = {
    pkgEd : OdfPackage.editor,
    ownsEd : bool,
    version : OdfNs.odf_version,
    contentDoc : Xml.document ref
  }

  fun fromPackage pkg : workbook = {pkg = pkg, ownsPkg = false}
  fun openBytes bv : workbook = {pkg = OdfPackage.openBytes bv, ownsPkg = true}
  fun openFile path : workbook = {pkg = OdfPackage.openFile path, ownsPkg = true}
  fun close ({pkg, ownsPkg} : workbook) = if ownsPkg then OdfPackage.close pkg else ()
  fun packageOf ({pkg, ...} : workbook) = pkg

  fun contentXmlOf (wb : workbook) : Xml.document =
    OdfPackage.readEntryXml (#pkg wb, "content.xml")

  fun stylesXmlOptOf (wb : workbook) : Xml.document option =
    if OdfPackage.hasEntry (#pkg wb, "styles.xml") then
      SOME (OdfPackage.readEntryXml (#pkg wb, "styles.xml"))
    else NONE

  fun findSpreadsheetEl (doc : Xml.document) : Xml.element option =
    case Xml.findChild (#root doc, {uri = SOME OdfNs.nsOffice, localName = "body"}) of
      SOME b => Xml.findChild (b, {uri = SOME OdfNs.nsOffice, localName = "spreadsheet"})
    | NONE => NONE

  val defaultNullDate = CivilDate.fromYmd {year = 1899, month = 12, day = 30}

  fun nullDateOf (wb : workbook) : CivilDate.t =
    case findSpreadsheetEl (contentXmlOf wb) of
      NONE => defaultNullDate
    | SOME ss =>
        (case Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "calculation-settings"}) of
           NONE => defaultNullDate
         | SOME cs =>
             (case Xml.findChild (cs, {uri = SOME OdfNs.nsTable, localName = "null-date"}) of
                NONE => defaultNullDate
              | SOME nd =>
                  (case Xml.attrValQ (nd, {uri = SOME OdfNs.nsTable, localName = "date-value"}) of
                     SOME s =>
                       (case String.fields (fn c => c = #"-") (Ascii.trim s) of
                          [yS, mS, dS] =>
                            (case (Int.fromString yS, Int.fromString mS, Int.fromString dS) of
                               (SOME y, SOME m, SOME d) =>
                                 (CivilDate.fromYmd {year = y, month = m, day = d} handle _ => defaultNullDate)
                             | _ => defaultNullDate)
                        | _ => defaultNullDate)
                   | NONE => defaultNullDate)))

  fun sheets (wb : workbook) : sheet_info list =
    case findSpreadsheetEl (contentXmlOf wb) of
      NONE => []
    | SOME ss =>
        let
          val tbls = Xml.findChildren (ss, {uri = SOME OdfNs.nsTable, localName = "table"})
          fun go (_, []) = []
            | go (i, t :: rest) =
                {
                  index = i,
                  name = Option.getOpt (Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "name"}), "Sheet" ^ Int.toString (i + 1)),
                  protected = Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "protected"}) = SOME "true"
                } :: go (i + 1, rest)
        in go (0, tbls) end

  fun sheetNames wb = List.map #name (sheets wb)

  fun namedExpressions (wb : workbook) : named_expr list =
    case findSpreadsheetEl (contentXmlOf wb) of
      NONE => []
    | SOME ss =>
        (case Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "named-expressions"}) of
           NONE => []
         | SOME ne =>
             List.mapPartial (fn ch =>
               if #uri (#name ch) <> SOME OdfNs.nsTable then NONE
               else
                 let val loc = #localName (#name ch)
                 in
                   if loc = "named-range" then
                     (case (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}),
                            Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "cell-range-address"})) of
                        (SOME nm, SOME addr) =>
                          SOME {name = nm, expression = addr,
                                baseCell = Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "base-cell-address"})}
                      | _ => NONE)
                   else if loc = "named-expression" then
                     (case (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}),
                            Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "expression"})) of
                        (SOME nm, SOME expr) =>
                          SOME {name = nm, expression = expr,
                                baseCell = Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "base-cell-address"})}
                      | _ => NONE)
                   else NONE
                 end) (Xml.childElements ne))

  fun styleSheet wb = OdfStyle.parseStyleSheet {stylesXml = stylesXmlOptOf wb, contentXml = SOME (contentXmlOf wb)}
  fun dataStyles wb = OdfDataStyle.parseRegistry {stylesXml = stylesXmlOptOf wb, contentXml = SOME (contentXmlOf wb)}

  (* ---- Safe Cell Decoding & Bounded Repetition Handling ---- *)

  fun parseRealAscii s =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (Ascii.trim s))

  fun cellRepeatOf (el : Xml.element) : int =
    Option.getOpt (Option.mapPartial Int.fromString
      (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-columns-repeated"})), 1)

  fun rowRepeatOf (el : Xml.element) : int =
    Option.getOpt (Option.mapPartial Int.fromString
      (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-rows-repeated"})), 1)

  type decoded_cell = {
    value : cell_value, formula : string option, displayText : string,
    styleName : string option, colSpan : int, rowSpan : int, annotation : string option
  }

  fun decodeCellElem (el : Xml.element) : decoded_cell =
    let
      val vt = Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "value-type"})
      val formula = Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "formula"})
      val dispPs =
        List.map (fn p => OdfOdt.decodeWhitespaceNodes (#children p))
          (Xml.findChildren (el, {uri = SOME OdfNs.nsText, localName = "p"}))
      val dispTxt = String.concatWith "\n" dispPs
      val annOpt =
        Option.map (fn ae =>
          String.concatWith "\n" (List.map (fn p => OdfOdt.decodeWhitespaceNodes (#children p))
            (Xml.findChildren (ae, {uri = SOME OdfNs.nsText, localName = "p"}))))
          (Xml.findChild (el, {uri = SOME OdfNs.nsOffice, localName = "annotation"}))
      val value =
        case vt of
          NONE => if dispTxt = "" then CellEmpty else CellString dispTxt
        | SOME "float" =>
            (case Option.mapPartial parseRealAscii (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "value"})) of
               SOME r => CellFloat r | NONE => CellEmpty)
        | SOME "percentage" =>
            (case Option.mapPartial parseRealAscii (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "value"})) of
               SOME r => CellPercentage r | NONE => CellEmpty)
        | SOME "currency" =>
            let
              val amt = Option.getOpt (Option.mapPartial parseRealAscii (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "value"})), 0.0)
              val cur = Option.getOpt (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "currency"}), "USD")
            in CellCurrency {amount = amt, currency = cur} end
        | SOME "date" =>
            CellDate (Option.getOpt (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "date-value"}), dispTxt))
        | SOME "time" =>
            (case Option.mapPartial OdfUnit.parseIsoDuration (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "time-value"})) of
               SOME d => CellTime d | NONE => CellEmpty)
        | SOME "boolean" =>
            CellBool (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "boolean-value"}) = SOME "true")
        | SOME "string" =>
            CellString (Option.getOpt (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "string-value"}), dispTxt))
        | SOME _ => CellEmpty
      val cs = Option.getOpt (Option.mapPartial Int.fromString (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-columns-spanned"})), 1)
      val rs = Option.getOpt (Option.mapPartial Int.fromString (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-rows-spanned"})), 1)
      val st = Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "style-name"})
    in
      {value = value, formula = formula, displayText = dispTxt,
       styleName = st, colSpan = cs, rowSpan = rs, annotation = annOpt}
    end

  fun isCellNonEmpty (d : decoded_cell) : bool =
    (case #value d of CellEmpty => false | _ => true) orelse isSome (#formula d) orelse isSome (#annotation d)

  fun findTableElem (doc : Xml.document, sheetName : string) : Xml.element option =
    case findSpreadsheetEl doc of
      NONE => NONE
    | SOME ss =>
        List.find (fn t => Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "name"}) = SOME sheetName)
          (Xml.findChildren (ss, {uri = SOME OdfNs.nsTable, localName = "table"}))

  fun collectTableRows (tbl : Xml.element) : Xml.element list =
    List.concat (List.map (fn ch =>
      if #uri (#name ch) = SOME OdfNs.nsTable then
        case #localName (#name ch) of
          "table-row" => [ch]
        | "table-header-rows" => collectTableRows ch
        | "table-rows" => collectTableRows ch
        | "table-row-group" => collectTableRows ch
        | _ => []
      else []) (Xml.childElements tbl))

  fun readSheetCellsFromDoc (lim : read_limits, doc : Xml.document, sheetName : string) : cell list =
    case findTableElem (doc, sheetName) of
      NONE => []
    | SOME tbl =>
        let
          val rowEls = collectTableRows tbl
          val accRev = ref ([] : cell list)
          val expandedCells = ref 0
          val expandedRows = ref 0

          fun processRow (curRow : int, rEl : Xml.element) : int =
            let
              val rRep = Int.max (1, rowRepeatOf rEl)
              val cellEls = List.filter (fn ch =>
                #uri (#name ch) = SOME OdfNs.nsTable andalso
                (#localName (#name ch) = "table-cell" orelse #localName (#name ch) = "covered-table-cell"))
                (Xml.childElements rEl)
              (* Decode row cells once; check if row has ANY non-empty payload *)
              val decodedCells =
                let
                  fun scan (col, [], acc) = List.rev acc
                    | scan (col, ce :: rest, acc) =
                        let
                          val cRep = Int.max (1, cellRepeatOf ce)
                          val isCov = #localName (#name ce) = "covered-table-cell"
                        in
                          if isCov then scan (col + cRep, rest, acc)
                          else
                            let val d = decodeCellElem ce
                            in
                              if isCellNonEmpty d then
                                scan (col + cRep, rest, (col, cRep, d) :: acc)
                              else scan (col + cRep, rest, acc)
                            end
                        end
                in scan (1, cellEls, []) end
            in
              if null decodedCells then
                (* Empty repeated row: skip without materializing a single cell! *)
                curRow + rRep
              else
                let
                  val rowNonEmptyCount = List.foldl (fn ((_, cRep, _), s) => s + cRep) 0 decodedCells
                  val newRows = !expandedRows + rRep
                  val newCells = !expandedCells + rRep * rowNonEmptyCount
                  val () =
                    if newRows > #maxExpandedRows lim orelse newCells > #maxExpandedCells lim then
                      raise OdfPackage.OdfError {
                        kind = OdfPackage.SecurityLimitExceeded,
                        entry = SOME "content.xml",
                        message = "ODF spreadsheet repetition bomb exceeded maxExpandedCells/maxExpandedRows"
                      }
                    else (expandedRows := newRows; expandedCells := newCells)
                  fun emitRows dr =
                    if dr >= rRep then ()
                    else
                      (List.app (fn (cStart, cRep, d) =>
                         let
                           fun emitCols dc =
                             if dc >= cRep then ()
                             else
                               (accRev := {
                                  row = curRow + dr, col = cStart + dc,
                                  value = #value d, formula = #formula d,
                                  displayText = #displayText d, styleName = #styleName d,
                                  colSpan = #colSpan d, rowSpan = #rowSpan d,
                                  annotation = #annotation d
                                } :: !accRev;
                                emitCols (dc + 1))
                         in emitCols 0 end) decodedCells;
                       emitRows (dr + 1))
                  val () = emitRows 0
                in curRow + rRep end
            end

          fun walkRows (r, []) = ()
            | walkRows (r, rEl :: rest) = walkRows (processRow (r, rEl), rest)
          val () = walkRows (1, rowEls)
        in
          List.rev (!accRev)
        end

  fun readSheetCellsWith lim (wb, sh) = readSheetCellsFromDoc (lim, contentXmlOf wb, sh)
  fun readSheetCells (wb, sh) = readSheetCellsWith defaultReadLimits (wb, sh)

  fun readCell (wb : workbook, sheetName : string, row : int, col : int) : cell option =
    List.find (fn c => #row c = row andalso #col c = col) (readSheetCells (wb, sheetName))

  fun cellValueToFormulaVal (nullDate : CivilDate.t, cv : cell_value) : Formula.value =
    case cv of
      CellEmpty => Formula.VEmpty
    | CellFloat r => Formula.VNum r
    | CellPercentage r => Formula.VNum r
    | CellCurrency {amount, ...} => Formula.VNum amount
    | CellBool b => Formula.VBool b
    | CellString s => Formula.VStr s
    | CellTime dur => Formula.VNum (DateTime.durationToSecondsReal dur / 86400.0)
    | CellDate ds =>
        (case String.fields (fn c => c = #"-") (if size ds >= 10 then String.substring (ds, 0, 10) else ds) of
           [yS, mS, dS] =>
             (case (Int.fromString yS, Int.fromString mS, Int.fromString dS) of
                (SOME y, SOME m, SOME d) =>
                  (Formula.VNum (Formula.dateToSerial (Formula.EpochNullDate nullDate) (CivilDate.fromYmd {year = y, month = m, day = d}))
                   handle _ => Formula.VStr ds)
              | _ => Formula.VStr ds)
         | _ => Formula.VStr ds)

  fun evalInDoc (doc : Xml.document, nullDate : CivilDate.t, sheetName : string, row : int, col : int) : Formula.value =
    let
      val allSheets =
        case findSpreadsheetEl doc of
          NONE => []
        | SOME ss =>
            List.mapPartial (fn t => Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "name"}))
              (Xml.findChildren (ss, {uri = SOME OdfNs.nsTable, localName = "table"}))
      val cellMap = ref StringMap.empty
      fun cellKey (sh, r, c) = sh ^ "\000" ^ Int.toString r ^ "\000" ^ Int.toString c
      val () =
        List.app (fn sh =>
          List.app (fn c =>
            cellMap := StringMap.insert (!cellMap, cellKey (sh, #row c, #col c), c))
            (readSheetCellsFromDoc (defaultReadLimits, doc, sh))) allSheets
      val namedMap = ref StringMap.empty
      val () =
        case findSpreadsheetEl doc of
          NONE => ()
        | SOME ss =>
            (case Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "named-expressions"}) of
               NONE => ()
             | SOME ne =>
                 List.app (fn ch =>
                   case (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}),
                         Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "cell-range-address"}),
                         Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "expression"})) of
                     (SOME nm, SOME addr, _) =>
                       (namedMap := StringMap.insert (!namedMap, CharVector.map Char.toUpper nm, Formula.parse Formula.OpenFormula ("of:=[" ^ addr ^ "]"))
                        handle _ => ())
                   | (SOME nm, NONE, SOME ex) =>
                       (namedMap := StringMap.insert (!namedMap, CharVector.map Char.toUpper nm, Formula.parse Formula.OpenFormula ex)
                        handle _ => ())
                   | _ => ()) (Xml.childElements ne))

      val memo = ref StringMap.empty
      fun evalAt (visiting : StringSet.set, sh : string, r : int, c : int) : Formula.value =
        let val k = cellKey (sh, r, c)
        in
          if StringSet.member (visiting, k) then Formula.VErr (Formula.ErrCode 522) (* circular ref *)
          else
            case StringMap.find (!memo, k) of
              SOME v => v
            | NONE =>
                let
                  val res =
                    case StringMap.find (!cellMap, k) of
                      NONE => Formula.VEmpty
                    | SOME ce =>
                        (case #formula ce of
                           NONE => cellValueToFormulaVal (nullDate, #value ce)
                         | SOME fStr =>
                             let
                               val ast = Formula.parse Formula.OpenFormula fStr
                               val vis' = StringSet.add (visiting, k)
                               val env : Formula.eval_env = {
                                 currentSheet = sh,
                                 currentCell = {row = r - 1, col = c - 1},
                                 dateEpoch = Formula.EpochNullDate nullDate,
                                 resolveCell = fn (s2, r0, c0) => evalAt (vis', s2, r0 + 1, c0 + 1),
                                 resolveName = fn (_, nm) => StringMap.find (!namedMap, CharVector.map Char.toUpper nm),
                                 resolveStructRef = fn _ => NONE
                               }
                             in Formula.eval env ast end
                             handle Formula.FormulaError _ => Formula.VErr Formula.ErrName)
                  val () = memo := StringMap.insert (!memo, k, res)
                in res end
        end
    in
      evalAt (StringSet.empty, sheetName, row, col)
    end

  fun evaluateCell (wb, sh, r, c) =
    evalInDoc (contentXmlOf wb, nullDateOf wb, sh, r, c)

  fun extractText (wb : workbook) : string =
    String.concatWith "\n" (List.map (fn sh =>
      let
        val cs = readSheetCells (wb, sh)
        val lines = List.map (fn c => #displayText c) cs
      in sh ^ ":\n" ^ String.concatWith "\t" (List.filter (fn s => s <> "") lines) end) (sheetNames wb))

  fun toPretty (wb : workbook) : unit Pretty.doc =
    Pretty.concat [
      Pretty.text ("ODS (" ^ Int.toString (length (sheets wb)) ^ " sheets)"),
      Pretty.hardline,
      OdfPackage.toPretty (packageOf wb)
    ]

  (* ---- Creation & Lossless Surgical Editor (with Repeated Row/Col Splitting!) ---- *)

  fun makeEmptyOdsContent (ver : OdfNs.odf_version) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val style  = XmlBuild.ns {prefix = SOME "style", uri = OdfNs.nsStyle}
      val text   = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val table  = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val dc     = XmlBuild.ns {prefix = SOME "dc", uri = OdfNs.nsDc}
      val ofNs   = XmlBuild.ns {prefix = SOME "of", uri = OdfNs.nsOf}
      val root =
        #el office "document-content"
          [#decl office, #decl style, #decl text, #decl table, #decl dc, #decl ofNs,
           #attr office ("version", OdfNs.versionToString ver)]
          [#node office "automatic-styles" [] [],
           #node office "body" [] [#node office "spreadsheet" [] []]]
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  fun createEditor {version : OdfNs.odf_version} : editor =
    let
      val pkgEd = OdfPackage.emptyEditor {kind = OdfNs.Spreadsheet, version = version}
      val cDoc = makeEmptyOdsContent version
      val () = OdfPackage.setMetadata pkgEd OdfMeta.emptyMeta
    in
      {pkgEd = pkgEd, ownsEd = true, version = version, contentDoc = ref cDoc}
    end

  fun editWorkbook (wb : workbook) : editor =
    {pkgEd = OdfPackage.editPackage (#pkg wb), ownsEd = true,
     version = OdfPackage.versionOf (#pkg wb), contentDoc = ref (contentXmlOf wb)}

  fun editBytes bv = editWorkbook (openBytes bv)
  fun editFile path = editWorkbook (openFile path)
  fun closeEditor (ed : editor) = if #ownsEd ed then OdfPackage.closeEditor (#pkgEd ed) else ()
  fun packageEditor (ed : editor) = #pkgEd ed

  fun updateSpreadsheet (ed : editor, f : Xml.element -> Xml.element) : unit =
    let
      val doc = !(#contentDoc ed)
      fun mapBody (el : Xml.element) =
        {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
         children = List.map (fn n =>
           case n of
             Xml.Element ch =>
               if #uri (#name ch) = SOME OdfNs.nsOffice andalso #localName (#name ch) = "spreadsheet" then
                 Xml.Element (f ch)
               else n
           | _ => n) (#children el)}
      val root = #root doc
      val root' =
        {name = #name root, namespaces = #namespaces root, attributes = #attributes root,
         children = List.map (fn n =>
           case n of
             Xml.Element ch =>
               if #uri (#name ch) = SOME OdfNs.nsOffice andalso #localName (#name ch) = "body" then
                 Xml.Element (mapBody ch)
               else n
           | _ => n) (#children root)}
    in
      #contentDoc ed := {
        version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
        baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
        root = root', epilog = #epilog doc
      }
    end

  fun addSheet (ed : editor) (name : string) : unit =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val sheetNode = #node tbl "table" [#attr tbl ("name", name)] [#node tbl "table-column" [] []]
    in
      updateSpreadsheet (ed, fn ss =>
        {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss,
         children = #children ss @ [sheetNode]})
    end

  fun renameSheet (ed : editor) {from : string, to : string} : bool =
    let
      val found = ref false
      val () =
        updateSpreadsheet (ed, fn ss =>
          {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss,
           children = List.map (fn n =>
             case n of
               Xml.Element ch =>
                 if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table"
                    andalso Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}) = SOME from then
                   (found := true;
                    let
                      val attrs' = List.map (fn a =>
                        if #uri (#name a) = SOME OdfNs.nsTable andalso #localName (#name a) = "name" then
                          {name = #name a, value = to, attrType = #attrType a, specified = true}
                        else a) (#attributes ch)
                    in Xml.Element {name = #name ch, namespaces = #namespaces ch, attributes = attrs', children = #children ch} end)
                 else n
             | _ => n) (#children ss)})
    in !found end

  fun removeSheet (ed : editor) (name : string) : bool =
    let
      val found = ref false
      val () =
        updateSpreadsheet (ed, fn ss =>
          {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss,
           children = List.filter (fn n =>
             case n of
               Xml.Element ch =>
                 if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table"
                    andalso Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}) = SOME name then
                   (found := true; false)
                 else true
             | _ => true) (#children ss)})
    in !found end

  fun setRepeatAttr (el : Xml.element, attrLocal : string, rep : int) : Xml.element =
    let
      val filtered = List.filter (fn a =>
        not (#uri (#name a) = SOME OdfNs.nsTable andalso #localName (#name a) = attrLocal)) (#attributes el)
      val extra =
        if rep <= 1 then []
        else [{name = {uri = SOME OdfNs.nsTable, localName = attrLocal, prefix = SOME "table"},
               value = Int.toString rep, attrType = XmlDtd.CData, specified = true}]
    in
      {name = #name el, namespaces = #namespaces el, attributes = filtered @ extra, children = #children el}
    end

  fun buildCellElem (cv : cell_value, formulaOpt : string option, extraNodes : Xml.node list) : Xml.element =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val off = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val txt = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val fAttrs = case formulaOpt of SOME f => [#attr tbl ("formula", f)] | NONE => []
      val (vAttrs, dispOpt) =
        case cv of
          CellEmpty => ([], NONE)
        | CellFloat r =>
            let val s = OdfUnit.formatReal r
            in ([#attr off ("value-type", "float"), #attr off ("value", s)], SOME s) end
        | CellPercentage r =>
            let val s = OdfUnit.formatReal r
            in ([#attr off ("value-type", "percentage"), #attr off ("value", s)], SOME (OdfUnit.formatReal (r * 100.0) ^ "%")) end
        | CellCurrency {amount, currency} =>
            let val s = OdfUnit.formatReal amount
            in ([#attr off ("value-type", "currency"), #attr off ("value", s), #attr off ("currency", currency)], SOME (currency ^ " " ^ s)) end
        | CellDate ds => ([#attr off ("value-type", "date"), #attr off ("date-value", ds)], SOME ds)
        | CellTime dur =>
            let val s = OdfUnit.formatIsoDuration dur
            in ([#attr off ("value-type", "time"), #attr off ("time-value", s)], SOME s) end
        | CellBool b =>
            let val s = if b then "true" else "false"
            in ([#attr off ("value-type", "boolean"), #attr off ("boolean-value", s)], SOME (if b then "TRUE" else "FALSE")) end
        | CellString s =>
            ([#attr off ("value-type", "string")], SOME s)
      val pNodes =
        case dispOpt of
          NONE => []
        | SOME s => [#node txt "p" [] (OdfOdt.encodeWhitespaceNodes s)]
    in
      #el tbl "table-cell" (vAttrs @ fAttrs) (pNodes @ extraNodes)
    end

  (* Surgically split a repeated cell span at 1-based `targetCol` inside a row! *)
  fun mutateRowCell (rowEl : Xml.element, targetCol : int, mutateCell : Xml.element -> Xml.element) : Xml.element =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      fun makeEmptyCell rep =
        if rep <= 0 then []
        else [Xml.Element (setRepeatAttr (#el tbl "table-cell" [] [], "number-columns-repeated", rep))]
      fun walk (curCol : int, [], accRev : Xml.node list) : Xml.node list =
            if curCol <= targetCol then
              let
                val gap = makeEmptyCell (targetCol - curCol)
                val fresh = mutateCell (#el tbl "table-cell" [] [])
              in List.rev (Xml.Element fresh :: List.revAppend (gap, accRev)) end
            else List.rev accRev
        | walk (curCol, (n as Xml.Element ch) :: rest, accRev) =
            if #uri (#name ch) = SOME OdfNs.nsTable andalso (#localName (#name ch) = "table-cell" orelse #localName (#name ch) = "covered-table-cell") then
              let val rep = Int.max (1, cellRepeatOf ch)
              in
                if targetCol >= curCol andalso targetCol < curCol + rep then
                  let
                    val beforeCnt = targetCol - curCol
                    val afterCnt = curCol + rep - 1 - targetCol
                    val beforeNs = if beforeCnt > 0 then [Xml.Element (setRepeatAttr (ch, "number-columns-repeated", beforeCnt))] else []
                    val single = setRepeatAttr (ch, "number-columns-repeated", 1)
                    val mutated = mutateCell single
                    val afterNs = if afterCnt > 0 then [Xml.Element (setRepeatAttr (ch, "number-columns-repeated", afterCnt))] else []
                  in
                    List.rev accRev @ beforeNs @ [Xml.Element mutated] @ afterNs @ rest
                  end
                else walk (curCol + rep, rest, n :: accRev)
              end
            else walk (curCol, rest, n :: accRev)
        | walk (curCol, n :: rest, accRev) = walk (curCol, rest, n :: accRev)
    in
      {name = #name rowEl, namespaces = #namespaces rowEl, attributes = #attributes rowEl,
       children = walk (1, #children rowEl, [])}
    end

  (* Surgically split a repeated row span at 1-based `targetRow` inside a table! *)
  fun mutateSheetCell (ed : editor, sheetName : string, targetRow : int, targetCol : int,
                       mutateCell : Xml.element -> Xml.element) : unit =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      fun makeEmptyRow rep =
        if rep <= 0 then []
        else [Xml.Element (setRepeatAttr (#el tbl "table-row" [] [], "number-rows-repeated", rep))]
      fun editTable (tEl : Xml.element) : Xml.element =
        let
          fun walk (curRow : int, [], accRev : Xml.node list) : Xml.node list =
                if curRow <= targetRow then
                  let
                    val gap = makeEmptyRow (targetRow - curRow)
                    val freshRow = mutateRowCell (#el tbl "table-row" [] [], targetCol, mutateCell)
                  in List.rev (Xml.Element freshRow :: List.revAppend (gap, accRev)) end
                else List.rev accRev
            | walk (curRow, (n as Xml.Element ch) :: rest, accRev) =
                if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table-row" then
                  let val rep = Int.max (1, rowRepeatOf ch)
                  in
                    if targetRow >= curRow andalso targetRow < curRow + rep then
                      let
                        val beforeCnt = targetRow - curRow
                        val afterCnt = curRow + rep - 1 - targetRow
                        val beforeNs = if beforeCnt > 0 then [Xml.Element (setRepeatAttr (ch, "number-rows-repeated", beforeCnt))] else []
                        val singleRow = setRepeatAttr (ch, "number-rows-repeated", 1)
                        val mutatedRow = mutateRowCell (singleRow, targetCol, mutateCell)
                        val afterNs = if afterCnt > 0 then [Xml.Element (setRepeatAttr (ch, "number-rows-repeated", afterCnt))] else []
                      in
                        List.rev accRev @ beforeNs @ [Xml.Element mutatedRow] @ afterNs @ rest
                      end
                    else walk (curRow + rep, rest, n :: accRev)
                  end
                else walk (curRow, rest, n :: accRev)
            | walk (curRow, n :: rest, accRev) = walk (curRow, rest, n :: accRev)
        in
          {name = #name tEl, namespaces = #namespaces tEl, attributes = #attributes tEl,
           children = walk (1, #children tEl, [])}
        end
    in
      updateSpreadsheet (ed, fn ss =>
        let
          val found = ref false
          val ch' = List.map (fn n =>
            case n of
              Xml.Element ch =>
                if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table"
                   andalso Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}) = SOME sheetName then
                  (found := true; Xml.Element (editTable ch))
                else n
            | _ => n) (#children ss)
        in
          if !found then
            {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss, children = ch'}
          else
            let val freshTbl = editTable (#el tbl "table" [#attr tbl ("name", sheetName)] [#node tbl "table-column" [] []])
            in {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss, children = ch' @ [Xml.Element freshTbl]} end
        end)
    end

  fun setCell (ed : editor) {sheet, row, col, value} : unit =
    mutateSheetCell (ed, sheet, row, col, fn _ => buildCellElem (value, NONE, []))

  fun setFormula (ed : editor) {sheet, row, col, formula, cachedValue} : unit =
    mutateSheetCell (ed, sheet, row, col, fn _ =>
      buildCellElem (Option.getOpt (cachedValue, CellEmpty), SOME formula, []))

  fun clearCell (ed : editor) {sheet, row, col} : unit =
    mutateSheetCell (ed, sheet, row, col, fn _ => buildCellElem (CellEmpty, NONE, []))

  fun addComment (ed : editor) {sheet, row, col, creator, text} : unit =
    let
      val off = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val dc = XmlBuild.ns {prefix = SOME "dc", uri = OdfNs.nsDc}
      val txt = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val annNode =
        #node off "annotation" [] [
          #node dc "creator" [] [XmlBuild.txt creator],
          #node txt "p" [] (OdfOdt.encodeWhitespaceNodes text)
        ]
    in
      mutateSheetCell (ed, sheet, row, col, fn old =>
        let
          val kept = List.filter (fn Xml.Element c =>
            not (#uri (#name c) = SOME OdfNs.nsOffice andalso #localName (#name c) = "annotation")
          | _ => true) (#children old)
        in {name = #name old, namespaces = #namespaces old, attributes = #attributes old, children = kept @ [annNode]} end)
    end

  fun setNamedRange (ed : editor) {name, range, baseCell} : unit =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val nrNode =
        #node tbl "named-range" [
          #attr tbl ("name", name),
          #attr tbl ("base-cell-address", baseCell),
          #attr tbl ("cell-range-address", range)
        ] []
    in
      updateSpreadsheet (ed, fn ss =>
        let
          val hasNe = isSome (Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "named-expressions"}))
          val ch' =
            if hasNe then
              List.map (fn n =>
                case n of
                  Xml.Element ch =>
                    if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "named-expressions" then
                      let
                        val kept = List.filter (fn Xml.Element e =>
                          Xml.attrValQ (e, {uri = SOME OdfNs.nsTable, localName = "name"}) <> SOME name
                        | _ => true) (#children ch)
                      in Xml.Element {name = #name ch, namespaces = #namespaces ch, attributes = #attributes ch, children = kept @ [nrNode]} end
                    else n
                | _ => n) (#children ss)
            else #children ss @ [#node tbl "named-expressions" [] [nrNode]]
        in {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss, children = ch'} end)
    end

  fun recalculate (ed : editor) : int =
    let
      val doc = !(#contentDoc ed)
      val shNames =
        case findSpreadsheetEl doc of
          NONE => []
        | SOME ss =>
            List.mapPartial (fn t => Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "name"}))
              (Xml.findChildren (ss, {uri = SOME OdfNs.nsTable, localName = "table"}))
      val cnt = ref 0
      val () =
        List.app (fn sh =>
          List.app (fn c =>
            case #formula c of
              NONE => ()
            | SOME fStr =>
                let
                  val fv = evalInDoc (doc, defaultNullDate, sh, #row c, #col c)
                  val cv =
                    case fv of
                      Formula.VNum r => CellFloat r
                    | Formula.VStr s => CellString s
                    | Formula.VBool b => CellBool b
                    | Formula.VErr e => CellString (Formula.errorToString e)
                    | _ => CellEmpty
                in
                  cnt := !cnt + 1;
                  setFormula ed {sheet = sh, row = #row c, col = #col c, formula = fStr, cachedValue = SOME cv}
                end) (readSheetCellsFromDoc (defaultReadLimits, doc, sh))) shNames
    in !cnt end

  fun flushEditor (ed : editor) : unit =
    OdfPackage.setEntryXml (#pkgEd ed) {path = "content.xml", mediaType = "text/xml", doc = !(#contentDoc ed)}

  fun commitToBytes opts ed = (flushEditor ed; OdfPackage.commitToBytes opts (#pkgEd ed))
  fun commitToFile opts ed p = (flushEditor ed; OdfPackage.commitToFile opts (#pkgEd ed) p)
  fun commitAtomic opts ed p = (flushEditor ed; OdfPackage.commitAtomic opts (#pkgEd ed) p)
  fun commitToFlatXml ed = (flushEditor ed; OdfPackage.commitToFlatXml (#pkgEd ed))
end
