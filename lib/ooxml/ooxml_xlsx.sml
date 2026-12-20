(* ISO/IEC 29500-1 section 18 & Part 4 SpreadsheetML (.xlsx/.xlsm/.xltx/.xltm)
   reader, style/formula resolver, creator, and lossless surgical updater
   (docs/plans/lib/ooxml.md, M7-M8).

   Implements: OOXML_XLSX *)
structure OoxmlXlsx :> OOXML_XLSX =
struct
  datatype sheet_state = Visible | Hidden | VeryHidden

  datatype cell_value =
      CEmpty
    | CNumber of real
    | CString of string
    | CBool of bool
    | CError of Formula.formula_error
    | CDate of DateTime.plain

  datatype formula_kind =
      FNormal
    | FArray of string
    | FSharedMaster of {si : int, refRange : string}
    | FSharedRef of int
    | FDataTable of string

  type cell_formula = {text : string, kind : formula_kind}

  type cell = {
    row : int, col : int, value : cell_value,
    styleIdx : int option, formula : cell_formula option, raw : Xml.element option
  }

  type sheet_info = {
    name : string, sheetId : int, relId : string,
    partName : OpcUri.part_name, state : sheet_state, isChartsheet : bool
  }

  type defined_name = {
    name : string, formula : string, localSheetId : int option, hidden : bool
  }

  type table_def = {
    id : int, name : string, displayName : string, refRange : string,
    columns : string list, totalsRowShown : bool, styleName : string option
  }

  type comment_entry = {
    cellRef : string, author : string, text : string,
    isThreaded : bool, parentId : string option
  }

  type cell_style = {
    numFmtId : int, numFmtCode : string option,
    fontName : string option, fontSizePt : real option,
    bold : bool, italic : bool,
    fontColor : OoxmlColor.color_spec option, fillColor : OoxmlColor.color_spec option,
    hAlign : string option, vAlign : string option, wrapText : bool
  }

  val defaultCellStyle : cell_style = {
    numFmtId = 0, numFmtCode = SOME "General",
    fontName = SOME "Calibri", fontSizePt = SOME 11.0,
    bold = false, italic = false, fontColor = NONE, fillColor = NONE,
    hAlign = NONE, vAlign = NONE, wrapText = false
  }

  type workbook = {
    pkg : Opc.package,
    ownsPkg : bool,
    conf : OoxmlNs.conformance,
    wbPart : OpcUri.part_name,
    dateSys : OoxmlNumFmt.date_system,
    sheetList : sheet_info list,
    defNames : defined_name list,
    sst : string vector,
    stylesVec : cell_style vector,
    numFmtMap : string IntMap.map
  }

  fun findLoc (el, loc) = List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun findLocs (el, loc) = List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun anyAttr (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE
  fun parseIntA s = Int.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun parseRealA s = Real.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun fmtRealA r = String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

  fun findRelPart (pkg : Opc.package, src : OpcUri.part_name option, kind : OoxmlNs.rel_kind) : OpcUri.part_name option =
    let
      val rels = case src of NONE => Opc.packageRelationships pkg | SOME p => Opc.partRelationships (pkg, p)
      val hit = List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (k, _) => k = kind | NONE => false) rels
    in Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, src, r)) hit end

  (* Extract text of <si> or <is> skipping phonetic <rPh> runs *)
  fun extractSstText (si : Xml.element) : string =
    let
      val partsRev = ref ([] : string list)
      val () =
        List.app (fn ch =>
          case #localName (#name ch) of
            "t" => partsRev := OoxmlNs.decodeXstring (Xml.textContent ch) :: !partsRev
          | "r" =>
              (case findLoc (ch, "t") of
                 SOME t => partsRev := OoxmlNs.decodeXstring (Xml.textContent t) :: !partsRev
               | NONE => ())
          | _ => ()) (Xml.childElements si)
    in String.concat (List.rev (!partsRev)) end

  fun parseSharedStrings (pkg : Opc.package, wbPart : OpcUri.part_name) : string vector =
    case findRelPart (pkg, SOME wbPart, OoxmlNs.RelSharedStrings) of
      NONE => Vector.fromList []
    | SOME pn =>
        if not (Opc.hasPart (pkg, pn)) then Vector.fromList []
        else
          let val doc = Opc.readPartXml (pkg, pn)
          in Vector.fromList (List.map extractSstText (findLocs (#root doc, "si"))) end

  fun parseSmlColor (el : Xml.element) : OoxmlColor.color_spec option =
    case anyAttr (el, "rgb") of
      SOME hex => SOME (OoxmlColor.Srgb (hex, []))
    | NONE =>
        (case Option.mapPartial parseIntA (anyAttr (el, "indexed")) of
           SOME idx => SOME (OoxmlColor.ExcelIndexed (idx, Option.mapPartial parseRealA (anyAttr (el, "tint"))))
         | NONE =>
             (case Option.mapPartial parseIntA (anyAttr (el, "theme")) of
                SOME tIdx =>
                  let
                    val sl =
                      case tIdx of
                        0 => OoxmlColor.Lt1 | 1 => OoxmlColor.Dk1 | 2 => OoxmlColor.Lt2 | 3 => OoxmlColor.Dk2
                      | 4 => OoxmlColor.Accent1 | 5 => OoxmlColor.Accent2 | 6 => OoxmlColor.Accent3
                      | 7 => OoxmlColor.Accent4 | 8 => OoxmlColor.Accent5 | 9 => OoxmlColor.Accent6
                      | 10 => OoxmlColor.Hlink | _ => OoxmlColor.FolHlink
                  in SOME (OoxmlColor.Scheme (sl, [])) end
              | NONE => NONE))

  fun parseStyles (pkg : Opc.package, wbPart : OpcUri.part_name) : cell_style vector * string IntMap.map =
    case findRelPart (pkg, SOME wbPart, OoxmlNs.RelStyles) of
      NONE => (Vector.fromList [defaultCellStyle], IntMap.empty)
    | SOME pn =>
        if not (Opc.hasPart (pkg, pn)) then (Vector.fromList [defaultCellStyle], IntMap.empty)
        else
          let
            val doc = Opc.readPartXml (pkg, pn)
            val root = #root doc
            val nfMap =
              case findLoc (root, "numFmts") of
                NONE => IntMap.empty
              | SOME nfs =>
                  List.foldl (fn (nf, m) =>
                    case (Option.mapPartial parseIntA (anyAttr (nf, "numFmtId")), anyAttr (nf, "formatCode")) of
                      (SOME id, SOME code) => IntMap.insert (m, id, code)
                    | _ => m) IntMap.empty (findLocs (nfs, "numFmt"))
            val fonts =
              Vector.fromList (case findLoc (root, "fonts") of
                NONE => []
              | SOME fs =>
                  List.map (fn f => {
                    name = Option.mapPartial (fn e => anyAttr (e, "val")) (findLoc (f, "name")),
                    sz = Option.mapPartial (fn e => Option.mapPartial parseRealA (anyAttr (e, "val"))) (findLoc (f, "sz")),
                    bold = isSome (findLoc (f, "b")),
                    italic = isSome (findLoc (f, "i")),
                    color = Option.mapPartial parseSmlColor (findLoc (f, "color"))
                  }) (findLocs (fs, "font")))
            val fills =
              Vector.fromList (case findLoc (root, "fills") of
                NONE => []
              | SOME fs =>
                  List.map (fn fl =>
                    Option.mapPartial (fn pf => Option.mapPartial parseSmlColor (findLoc (pf, "fgColor"))) (findLoc (fl, "patternFill")))
                    (findLocs (fs, "fill")))
            val xfs =
              case findLoc (root, "cellXfs") of
                NONE => [defaultCellStyle]
              | SOME cx =>
                  List.map (fn xf =>
                    let
                      val nfId = Option.getOpt (Option.mapPartial parseIntA (anyAttr (xf, "numFmtId")), 0)
                      val nfCode =
                        case IntMap.find (nfMap, nfId) of
                          SOME c => SOME c
                        | NONE => OoxmlNumFmt.builtinCode nfId
                      val fIdx = Option.getOpt (Option.mapPartial parseIntA (anyAttr (xf, "fontId")), 0)
                      val flIdx = Option.getOpt (Option.mapPartial parseIntA (anyAttr (xf, "fillId")), 0)
                      val (fnm, fsz, fb, fi, fc) =
                        if fIdx >= 0 andalso fIdx < Vector.length fonts then
                          let val f = Vector.sub (fonts, fIdx) in (#name f, #sz f, #bold f, #italic f, #color f) end
                        else (NONE, NONE, false, false, NONE)
                      val fillC = if flIdx >= 0 andalso flIdx < Vector.length fills then Vector.sub (fills, flIdx) else NONE
                      val al = findLoc (xf, "alignment")
                    in
                      {
                        numFmtId = nfId, numFmtCode = nfCode,
                        fontName = fnm, fontSizePt = fsz, bold = fb, italic = fi,
                        fontColor = fc, fillColor = fillC,
                        hAlign = Option.mapPartial (fn a => anyAttr (a, "horizontal")) al,
                        vAlign = Option.mapPartial (fn a => anyAttr (a, "vertical")) al,
                        wrapText = Option.getOpt (Option.mapPartial (fn a => Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (a, "wrapText"))) al, false)
                      }
                    end) (findLocs (cx, "xf"))
          in (Vector.fromList xfs, nfMap) end

  fun fromPackageOwned (pkg : Opc.package, owns : bool) : workbook =
    let
      val conf = OoxmlNs.detectConformance pkg
      val wbPart = Option.getOpt (findRelPart (pkg, NONE, OoxmlNs.RelOfficeDocument), OpcUri.parse "/xl/workbook.xml")
      val wbDoc = Opc.readPartXml (pkg, wbPart)
      val root = #root wbDoc
      val dateSys =
        case Option.mapPartial (fn wp => Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (wp, "date1904"))) (findLoc (root, "workbookPr")) of
          SOME true => OoxmlNumFmt.Date1904
        | _ => OoxmlNumFmt.Date1900
      val wbRels = Opc.partRelationships (pkg, wbPart)
      val sheetList =
        case findLoc (root, "sheets") of
          NONE => []
        | SOME shs =>
            List.mapPartial (fn sh =>
              case (anyAttr (sh, "name"), anyAttr (sh, "id")) of
                (SOME nm, SOME rId) =>
                  let
                    val sid = Option.getOpt (Option.mapPartial parseIntA (anyAttr (sh, "sheetId")), 1)
                    val st =
                      case anyAttr (sh, "state") of
                        SOME "hidden" => Hidden
                      | SOME "veryHidden" => VeryHidden
                      | _ => Visible
                    val (pn, isChart) =
                      case Opc.findRelById (wbRels, rId) of
                        SOME rel =>
                          let
                            val isCs = case OoxmlNs.classifyRel (#relType rel) of SOME (OoxmlNs.RelChartsheet, _) => true | _ => false
                            val p = Option.getOpt (Opc.resolveRelTarget (pkg, SOME wbPart, rel), OpcUri.parse ("/xl/worksheets/sheet" ^ Int.toString sid ^ ".xml"))
                          in (p, isCs) end
                      | NONE => (OpcUri.parse ("/xl/worksheets/sheet" ^ Int.toString sid ^ ".xml"), false)
                  in SOME {name = nm, sheetId = sid, relId = rId, partName = pn, state = st, isChartsheet = isChart} end
              | _ => NONE) (findLocs (shs, "sheet"))
      val defNames =
        case findLoc (root, "definedNames") of
          NONE => []
        | SOME dns =>
            List.mapPartial (fn dn =>
              case anyAttr (dn, "name") of
                NONE => NONE
              | SOME nm =>
                  SOME {
                    name = nm,
                    formula = Xml.textContent dn,
                    localSheetId = Option.mapPartial parseIntA (anyAttr (dn, "localSheetId")),
                    hidden = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (dn, "hidden")), false)
                  }) (findLocs (dns, "definedName"))
      val sst = parseSharedStrings (pkg, wbPart)
      val (stylesVec, nfMap) = parseStyles (pkg, wbPart)
    in
      {pkg = pkg, ownsPkg = owns, conf = conf, wbPart = wbPart, dateSys = dateSys,
       sheetList = sheetList, defNames = defNames, sst = sst, stylesVec = stylesVec, numFmtMap = nfMap}
    end

  fun fromPackage pkg = fromPackageOwned (pkg, false)
  fun openBytes data = fromPackageOwned (Opc.openBytes data, true)
  fun openFile path = fromPackageOwned (Opc.openFile path, true)
  fun close (wb : workbook) = if #ownsPkg wb then Opc.close (#pkg wb) else ()
  fun packageOf wb = #pkg wb
  fun conformanceOf wb = #conf wb
  fun dateSystemOf wb = #dateSys wb
  fun hasMacros wb = isSome (findRelPart (#pkg wb, SOME (#wbPart wb), OoxmlNs.RelVbaProject))
  fun sheets wb = #sheetList wb
  fun findSheet (wb, name) = List.find (fn s => Ascii.toLower (#name s) = Ascii.toLower name) (#sheetList wb)
  fun definedNames wb = #defNames wb
  fun sharedStrings wb = #sst wb
  fun styleOf (wb, idx) =
    if idx >= 0 andalso idx < Vector.length (#stylesVec wb) then SOME (Vector.sub (#stylesVec wb, idx)) else NONE

  fun theme wb =
    case findRelPart (#pkg wb, SOME (#wbPart wb), OoxmlNs.RelTheme) of
      SOME pn => if Opc.hasPart (#pkg wb, pn) then SOME (OoxmlColor.parseTheme (Opc.readPartXml (#pkg wb, pn))) else NONE
    | NONE => NONE

  (* ---- Reading worksheet cells (with shared-formula master expansion!) ---- *)

  fun decodeCellValue (sst : string vector, typOpt : string option, cEl : Xml.element) : cell_value =
    let
      val vTxtOpt = Option.map Xml.textContent (findLoc (cEl, "v"))
      val typ = Option.getOpt (typOpt, "n")
    in
      case typ of
        "s" =>
          (case Option.mapPartial parseIntA vTxtOpt of
             SOME idx => if idx >= 0 andalso idx < Vector.length sst then CString (Vector.sub (sst, idx)) else CEmpty
           | NONE => CEmpty)
      | "inlineStr" =>
          (case findLoc (cEl, "is") of
             SOME isEl => CString (extractSstText isEl)
           | NONE => CEmpty)
      | "str" => (case vTxtOpt of SOME s => CString (OoxmlNs.decodeXstring s) | NONE => CString "")
      | "b" => (case Option.mapPartial OoxmlUnit.parseOnOff vTxtOpt of SOME b => CBool b | NONE => CBool false)
      | "e" => (case Option.mapPartial Formula.parseError vTxtOpt of SOME err => CError err | NONE => CError Formula.ErrValue)
      | "d" =>
          (case vTxtOpt of
             SOME iso =>
               (CDate (CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond (Ascii.trim iso))
                handle _ =>
                  (CDate (DateTime.makePlain (CalendarFormat.fromIsoDate (Ascii.trim iso), TimeOfDay.midnight))
                   handle _ => CString iso))
           | NONE => CEmpty)
      | _ =>
          (case Option.mapPartial parseRealA vTxtOpt of
             SOME r => CNumber r
           | NONE => CEmpty)
    end

  fun readSheetCells (wb : workbook, sh : sheet_info) : cell list =
    if #isChartsheet sh orelse not (Opc.hasPart (#pkg wb, #partName sh)) then []
    else
      let
        val doc = Opc.readPartXml (#pkg wb, #partName sh)
        val sst = #sst wb
        val sharedMasters = ref (IntMap.empty : (int * int * Formula.expr) IntMap.map)
        val cellsRev = ref ([] : cell list)
        val () =
          case findLoc (#root doc, "sheetData") of
            NONE => ()
          | SOME sd =>
              let val autoRow = ref 0
              in
                List.app (fn rowEl =>
                  let
                    val rIdx =
                      case Option.mapPartial parseIntA (anyAttr (rowEl, "r")) of
                        SOME r1 => (autoRow := r1; r1 - 1)
                      | NONE => let val r = !autoRow in autoRow := r + 1; r end
                    val autoCol = ref 0
                  in
                    List.app (fn cEl =>
                      let
                        val (row, col) =
                          case Option.mapPartial Formula.parseA1 (anyAttr (cEl, "r")) of
                            SOME cr => (autoCol := #col cr + 1; (#row cr, #col cr))
                          | NONE => let val c = !autoCol in autoCol := c + 1; (rIdx, c) end
                        val sIdx = Option.mapPartial parseIntA (anyAttr (cEl, "s"))
                        val v = decodeCellValue (sst, anyAttr (cEl, "t"), cEl)
                        val fOpt =
                          case findLoc (cEl, "f") of
                            NONE => NONE
                          | SOME fEl =>
                              let
                                val rawTxt = Xml.textContent fEl
                                val fType = Option.getOpt (anyAttr (fEl, "t"), "normal")
                              in
                                case fType of
                                  "shared" =>
                                    let val si = Option.getOpt (Option.mapPartial parseIntA (anyAttr (fEl, "si")), 0)
                                    in
                                      case anyAttr (fEl, "ref") of
                                        SOME refRng =>
                                          ((sharedMasters := IntMap.insert (!sharedMasters, si, (row, col, Formula.parse Formula.ExcelA1 rawTxt)))
                                           handle Formula.FormulaError _ => ();
                                           SOME {text = rawTxt, kind = FSharedMaster {si = si, refRange = refRng}})
                                      | NONE =>
                                          let
                                            val expanded =
                                              case IntMap.find (!sharedMasters, si) of
                                                SOME (mR, mC, mExpr) =>
                                                  Formula.toString Formula.ExcelA1 (Formula.shift {dRow = row - mR, dCol = col - mC} mExpr)
                                              | NONE => rawTxt
                                          in SOME {text = expanded, kind = FSharedRef si} end
                                    end
                                | "array" => SOME {text = rawTxt, kind = FArray (Option.getOpt (anyAttr (fEl, "ref"), ""))}
                                | "dataTable" => SOME {text = rawTxt, kind = FDataTable (Option.getOpt (anyAttr (fEl, "ref"), ""))}
                                | _ => SOME {text = rawTxt, kind = FNormal}
                              end
                      in
                        cellsRev := {row = row, col = col, value = v, styleIdx = sIdx, formula = fOpt, raw = SOME cEl} :: !cellsRev
                      end) (findLocs (rowEl, "c"))
                  end) (findLocs (sd, "row"))
              end
      in List.rev (!cellsRev) end

  fun readCell (wb, sh, {row, col}) =
    List.find (fn c => #row c = row andalso #col c = col) (readSheetCells (wb, sh))

  fun formatCell (wb : workbook) (c : cell) : string =
    let
      val fmtCode =
        case Option.mapPartial (fn s => styleOf (wb, s)) (#styleIdx c) of
          SOME st => Option.getOpt (#numFmtCode st, "General")
        | NONE => "General"
      val cf = OoxmlNumFmt.compile fmtCode
    in
      case #value c of
        CEmpty => ""
      | CNumber r => OoxmlNumFmt.formatNumber {dateSystem = #dateSys wb} cf r
      | CString s => OoxmlNumFmt.formatText cf s
      | CBool true => "TRUE"
      | CBool false => "FALSE"
      | CError e => Formula.errorToString e
      | CDate pl => CalendarFormat.toIsoPlain pl
    end

  fun mergedRanges (wb, sh) : string list =
    if #isChartsheet sh orelse not (Opc.hasPart (#pkg wb, #partName sh)) then []
    else
      let val doc = Opc.readPartXml (#pkg wb, #partName sh)
      in
        case findLoc (#root doc, "mergeCells") of
          NONE => []
        | SOME mc => List.mapPartial (fn m => anyAttr (m, "ref")) (findLocs (mc, "mergeCell"))
      end

  fun sheetRelsByKind (wb : workbook, sh : sheet_info, kind : OoxmlNs.rel_kind) : OpcUri.part_name list =
    List.mapPartial (fn r =>
      case OoxmlNs.classifyRel (#relType r) of
        SOME (k, _) => if k = kind then Opc.resolveRelTarget (#pkg wb, SOME (#partName sh), r) else NONE
      | NONE => NONE) (Opc.partRelationships (#pkg wb, #partName sh))

  fun sheetTables (wb, sh) : table_def list =
    List.mapPartial (fn pn =>
      if not (Opc.hasPart (#pkg wb, pn)) then NONE
      else
        let
          val root = #root (Opc.readPartXml (#pkg wb, pn))
          val cols =
            case findLoc (root, "tableColumns") of
              NONE => []
            | SOME tc => List.mapPartial (fn c => anyAttr (c, "name")) (findLocs (tc, "tableColumn"))
        in
          SOME {
            id = Option.getOpt (Option.mapPartial parseIntA (anyAttr (root, "id")), 1),
            name = Option.getOpt (anyAttr (root, "name"), ""),
            displayName = Option.getOpt (anyAttr (root, "displayName"), ""),
            refRange = Option.getOpt (anyAttr (root, "ref"), ""),
            columns = cols,
            totalsRowShown = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (root, "totalsRowShown")), false),
            styleName = Option.mapPartial (fn s => anyAttr (s, "name")) (findLoc (root, "tableStyleInfo"))
          }
        end) (sheetRelsByKind (wb, sh, OoxmlNs.RelTable))

  fun sheetComments (wb, sh) : comment_entry list =
    let
      val legacy =
        List.concat (List.map (fn pn =>
          if not (Opc.hasPart (#pkg wb, pn)) then []
          else
            let
              val root = #root (Opc.readPartXml (#pkg wb, pn))
              val authors =
                Vector.fromList (case findLoc (root, "authors") of
                  NONE => [] | SOME al => List.map Xml.textContent (findLocs (al, "author")))
            in
              case findLoc (root, "commentList") of
                NONE => []
              | SOME cl =>
                  List.map (fn cm =>
                    let
                      val aIdx = Option.getOpt (Option.mapPartial parseIntA (anyAttr (cm, "authorId")), 0)
                      val author = if aIdx >= 0 andalso aIdx < Vector.length authors then Vector.sub (authors, aIdx) else ""
                      val txt = case findLoc (cm, "text") of SOME t => extractSstText t | NONE => ""
                    in
                      {cellRef = Option.getOpt (anyAttr (cm, "ref"), ""), author = author, text = txt, isThreaded = false, parentId = NONE}
                    end) (findLocs (cl, "comment"))
            end) (sheetRelsByKind (wb, sh, OoxmlNs.RelComments)))
      val threaded =
        List.concat (List.map (fn pn =>
          if not (Opc.hasPart (#pkg wb, pn)) then []
          else
            let val root = #root (Opc.readPartXml (#pkg wb, pn))
            in
              List.map (fn tc => {
                cellRef = Option.getOpt (anyAttr (tc, "ref"), ""),
                author = Option.getOpt (anyAttr (tc, "personId"), ""),
                text = case findLoc (tc, "text") of SOME t => Xml.textContent t | NONE => "",
                isThreaded = true,
                parentId = anyAttr (tc, "parentId")
              }) (findLocs (root, "threadedComment"))
            end) (sheetRelsByKind (wb, sh, OoxmlNs.RelThreadedComments)))
    in legacy @ threaded end

  fun sheetDrawings (wb, sh) =
    List.concat (List.map (fn pn =>
      if Opc.hasPart (#pkg wb, pn) then OoxmlDrawing.parseSheetDrawing (Opc.readPartXml (#pkg wb, pn)) else [])
      (sheetRelsByKind (wb, sh, OoxmlNs.RelDrawing)))

  fun sheetCharts (wb, sh) =
    List.concat (List.map (fn dpn =>
      List.mapPartial (fn r =>
        case OoxmlNs.classifyRel (#relType r) of
          SOME (OoxmlNs.RelChart, _) =>
            (case Opc.resolveRelTarget (#pkg wb, SOME dpn, r) of
               SOME cpn => if Opc.hasPart (#pkg wb, cpn) then SOME (cpn, OoxmlChart.parse (Opc.readPartXml (#pkg wb, cpn))) else NONE
             | NONE => NONE)
        | _ => NONE) (Opc.partRelationships (#pkg wb, dpn)))
      (sheetRelsByKind (wb, sh, OoxmlNs.RelDrawing)))

  fun pivotTableParts (wb, sh) = sheetRelsByKind (wb, sh, OoxmlNs.RelPivotTable)

  (* ---- Workbook-wide formula evaluation with cycle guard ---- *)

  fun cellValToFormula (sys : OoxmlNumFmt.date_system) (cv : cell_value) : Formula.value =
    case cv of
      CEmpty => Formula.VEmpty
    | CNumber r => Formula.VNum r
    | CString s => Formula.VStr s
    | CBool b => Formula.VBool b
    | CError e => Formula.VErr e
    | CDate pl => Formula.VNum (OoxmlNumFmt.dateTimeToSerial sys pl)

  fun dateSysToEpoch (sys : OoxmlNumFmt.date_system) : Formula.date_epoch =
    case sys of
      OoxmlNumFmt.Date1900 => Formula.EpochExcel1900
    | OoxmlNumFmt.Date1904 => Formula.EpochExcel1904

  fun evaluateCell (wb : workbook, sheetName : string, {row, col}) : Formula.value =
    let
      (* Cache parsed cell grids per sheet lazily *)
      val gridCache = ref (StringMap.empty : cell StringMap.map StringMap.map)
      val valCache = ref (StringMap.empty : Formula.value StringMap.map)
      fun cellKey (r, c) = Int.toString r ^ ":" ^ Int.toString c
      fun fullKey (sh, r, c) = Ascii.toLower sh ^ "!" ^ cellKey (r, c)

      fun sheetGrid (shName : string) : cell StringMap.map =
        let val sk = Ascii.toLower shName
        in
          case StringMap.find (!gridCache, sk) of
            SOME g => g
          | NONE =>
              let
                val g =
                  case findSheet (wb, shName) of
                    NONE => StringMap.empty
                  | SOME si =>
                      List.foldl (fn (c, m) => StringMap.insert (m, cellKey (#row c, #col c), c))
                        StringMap.empty (readSheetCells (wb, si))
              in gridCache := StringMap.insert (!gridCache, sk, g); g end
        end

      fun evalRec (visiting : StringSet.set) (sh : string, r : int, c : int) : Formula.value =
        let val fk = fullKey (sh, r, c)
        in
          case StringMap.find (!valCache, fk) of
            SOME v => v
          | NONE =>
              if StringSet.member (visiting, fk) then Formula.VErr Formula.ErrRef
              else
                let
                  val g = sheetGrid sh
                  val v =
                    case StringMap.find (g, cellKey (r, c)) of
                      NONE => Formula.VEmpty
                    | SOME cell =>
                        (case #formula cell of
                           NONE => cellValToFormula (#dateSys wb) (#value cell)
                         | SOME {text, ...} =>
                             let
                               val visiting' = StringSet.add (visiting, fk)
                               val env : Formula.eval_env = {
                                 currentSheet = sh,
                                 currentCell = {row = r, col = c},
                                 dateEpoch = dateSysToEpoch (#dateSys wb),
                                 resolveCell = evalRec visiting',
                                 resolveName = fn (_, nm) =>
                                   (case List.find (fn dn => Ascii.toLower (#name dn) = Ascii.toLower nm) (#defNames wb) of
                                      SOME dn => (SOME (Formula.parse Formula.ExcelA1 (#formula dn)) handle _ => NONE)
                                    | NONE => NONE),
                                 resolveStructRef = fn _ => NONE
                               }
                             in
                               Formula.eval env (Formula.parse Formula.ExcelA1 text)
                               handle Formula.FormulaError _ => cellValToFormula (#dateSys wb) (#value cell)
                             end)
                in
                  valCache := StringMap.insert (!valCache, fk, v);
                  v
                end
        end
    in evalRec StringSet.empty (sheetName, row, col) end

  fun toPretty (wb : workbook) : unit Pretty.doc =
    let
      val shs = sheets wb
      val hdr = Pretty.text ("XLSX (" ^ (case #conf wb of OoxmlNs.Strict => "Strict" | OoxmlNs.Transitional => "Transitional")
                             ^ ", " ^ Int.toString (length shs) ^ " sheets)")
      fun vcat [] = Pretty.empty
        | vcat [x] = x
        | vcat (x :: xs) = Pretty.concat [x, Pretty.hardline, vcat xs]
      val lines = List.map (fn s => Pretty.text ("  Sheet '" ^ #name s ^ "' (" ^ OpcUri.toString (#partName s) ^ ")")) shs
    in vcat (hdr :: lines) end

  (* ---- Creation & Lossless Surgical Editor ---- *)

  val ctWorkbook = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"
  val ctWorksheet = "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"
  val ctStyles = "application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"
  val ctSst = "application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"
  val ctComments = "application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml"

  type sheet_edit = {
    info : sheet_info,
    doc : Xml.document ref,
    dirty : bool ref
  }

  type editor = {
    opcEd : Opc.editor,
    ownsOpc : bool,
    basePkg : Opc.package option,
    conf : OoxmlNs.conformance,
    dateSys : OoxmlNumFmt.date_system,
    wbPart : OpcUri.part_name,
    wbCt : string,
    wbDoc : Xml.document ref,
    wbDirty : bool ref,
    sheetsRef : sheet_edit list ref,
    nextSheetId : int ref,
    sstListRev : string list ref,      (* append-only to keep existing indices 100% stable! *)
    sstCount : int ref,
    sstMap : int StringMap.map ref,
    sstDirty : bool ref,
    sstRelAdded : bool ref,
    stylesDoc : Xml.document ref,
    stylesCount : int ref,
    stylesDirty : bool ref,
    dropCalcChain : bool ref
  }

  fun mkXmlDoc root : Xml.document = {
    version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
    baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
  }

  fun emptySheetXml (conf : OoxmlNs.conformance) : Xml.document =
    let
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (conf, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
    in
      mkXmlDoc (#el s "worksheet" [#decl s, #decl r] [
        #node s "sheetData" [] []
      ])
    end

  fun defaultStylesXml (conf : OoxmlNs.conformance) : Xml.document =
    let
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (conf, OoxmlNs.NsSml)}
    in
      mkXmlDoc (#el s "styleSheet" [#decl s] [
        #node s "fonts" [XmlBuild.attr ("count", "1")] [
          #node s "font" [] [
            #node s "sz" [XmlBuild.attr ("val", "11")] [],
            #node s "name" [XmlBuild.attr ("val", "Calibri")] []
          ]
        ],
        (* Excel REQUIRES fills[0]=none and fills[1]=gray125! *)
        #node s "fills" [XmlBuild.attr ("count", "2")] [
          #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "none")] []],
          #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "gray125")] []]
        ],
        #node s "borders" [XmlBuild.attr ("count", "1")] [
          #node s "border" [] [#node s "left" [] [], #node s "right" [] [], #node s "top" [] [], #node s "bottom" [] [], #node s "diagonal" [] []]
        ],
        #node s "cellStyleXfs" [XmlBuild.attr ("count", "1")] [
          #node s "xf" [XmlBuild.attr ("numFmtId", "0"), XmlBuild.attr ("fontId", "0"), XmlBuild.attr ("fillId", "0"), XmlBuild.attr ("borderId", "0")] []
        ],
        #node s "cellXfs" [XmlBuild.attr ("count", "1")] [
          #node s "xf" [XmlBuild.attr ("numFmtId", "0"), XmlBuild.attr ("fontId", "0"), XmlBuild.attr ("fillId", "0"), XmlBuild.attr ("borderId", "0"), XmlBuild.attr ("xfId", "0")] []
        ]
      ])
    end

  fun createEditor {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system} : editor =
    let
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsRel)}
      val wbPart = OpcUri.parse "/xl/workbook.xml"
      val opcEd = Opc.emptyEditor ()
      val () = ignore (Opc.addPackageRel opcEd {relType = OoxmlNs.relUri (conformance, OoxmlNs.RelOfficeDocument), target = "xl/workbook.xml", targetMode = Opc.Internal})
      val () = ignore (Opc.addPartRel opcEd (wbPart, {relType = OoxmlNs.relUri (conformance, OoxmlNs.RelStyles), target = "styles.xml", targetMode = Opc.Internal}))
      val wbPrAttrs =
        case dateSystem of
          OoxmlNumFmt.Date1904 => [XmlBuild.attr ("date1904", OoxmlUnit.formatOnOff conformance true)]
        | OoxmlNumFmt.Date1900 => []
      val wbDoc = mkXmlDoc (#el s "workbook" [#decl s, #decl r] [
        #node s "workbookPr" wbPrAttrs [],
        #node s "sheets" [] []
      ])
    in
      {
        opcEd = opcEd, ownsOpc = true, basePkg = NONE, conf = conformance, dateSys = dateSystem,
        wbPart = wbPart, wbCt = ctWorkbook, wbDoc = ref wbDoc, wbDirty = ref true,
        sheetsRef = ref [], nextSheetId = ref 1,
        sstListRev = ref [], sstCount = ref 0, sstMap = ref StringMap.empty, sstDirty = ref false, sstRelAdded = ref false,
        stylesDoc = ref (defaultStylesXml conformance), stylesCount = ref 1, stylesDirty = ref true,
        dropCalcChain = ref false
      }
    end

  fun editFromWb (wb : workbook, owns : bool) : editor =
    let
      val pkg = #pkg wb
      val opcEd = Opc.editPackage pkg
      val wbDoc = Opc.readPartXml (pkg, #wbPart wb)
      val wbCt = Option.getOpt (Opc.contentTypeOf (pkg, #wbPart wb), ctWorkbook)
      val shEdits =
        List.map (fn si => {
          info = si,
          doc = ref (if Opc.hasPart (pkg, #partName si) then Opc.readPartXml (pkg, #partName si) else emptySheetXml (#conf wb)),
          dirty = ref false
        }) (#sheetList wb)
      val maxSid = List.foldl (fn (s, m) => Int.max (#sheetId s, m)) 0 (#sheetList wb)
      val sstLen = Vector.length (#sst wb)
      val sstListRev = List.rev (List.tabulate (sstLen, fn i => Vector.sub (#sst wb, i)))
      val sstMap =
        let fun lp (i, m) = if i >= sstLen then m else lp (i + 1, StringMap.insert (m, Vector.sub (#sst wb, i), i))
        in lp (0, StringMap.empty) end
      val stDoc =
        case findRelPart (pkg, SOME (#wbPart wb), OoxmlNs.RelStyles) of
          SOME spn => if Opc.hasPart (pkg, spn) then Opc.readPartXml (pkg, spn) else defaultStylesXml (#conf wb)
        | NONE => defaultStylesXml (#conf wb)
    in
      {
        opcEd = opcEd, ownsOpc = owns, basePkg = SOME pkg, conf = #conf wb, dateSys = #dateSys wb,
        wbPart = #wbPart wb, wbCt = wbCt, wbDoc = ref wbDoc, wbDirty = ref false,
        sheetsRef = ref shEdits, nextSheetId = ref (maxSid + 1),
        sstListRev = ref sstListRev, sstCount = ref sstLen, sstMap = ref sstMap, sstDirty = ref false,
        sstRelAdded = ref (isSome (findRelPart (pkg, SOME (#wbPart wb), OoxmlNs.RelSharedStrings))),
        stylesDoc = ref stDoc, stylesCount = ref (Vector.length (#stylesVec wb)), stylesDirty = ref false,
        dropCalcChain = ref false
      }
    end

  fun editWorkbook wb = editFromWb (wb, false)
  fun editBytes data = editFromWb (openBytes data, true)
  fun editFile path = editFromWb (openFile path, true)

  fun closeEditor (ed : editor) =
    (Opc.closeEditor (#opcEd ed);
     if #ownsOpc ed then (case #basePkg ed of SOME p => Opc.close p | NONE => ()) else ())

  fun opcEditorOf ed = #opcEd ed

  fun internSst (ed : editor, txt : string) : int =
    case StringMap.find (!(#sstMap ed), txt) of
      SOME idx => idx
    | NONE =>
        let
          val idx = !(#sstCount ed)
          val () = #sstCount ed := idx + 1
          val () = #sstListRev ed := txt :: !(#sstListRev ed)
          val () = #sstMap ed := StringMap.insert (!(#sstMap ed), txt, idx)
          val () = #sstDirty ed := true
        in idx end

  fun findSheetEdit (ed : editor, name : string) : sheet_edit =
    case List.find (fn se => Ascii.toLower (#name (#info se)) = Ascii.toLower name) (!(#sheetsRef ed)) of
      SOME se => se
    | NONE => raise Fail ("OoxmlXlsx: worksheet '" ^ name ^ "' not found")

  fun addSheet (ed : editor) (name : string) =
    let
      val sid = !(#nextSheetId ed)
      val () = #nextSheetId ed := sid + 1
      val target = "worksheets/sheet" ^ Int.toString sid ^ ".xml"
      val pn = OpcUri.parse ("/xl/" ^ target)
      val rId = Opc.addPartRel (#opcEd ed) (#wbPart ed, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelWorksheet), target = target, targetMode = Opc.Internal
      })
      val info : sheet_info = {name = name, sheetId = sid, relId = rId, partName = pn, state = Visible, isChartsheet = false}
      val se : sheet_edit = {info = info, doc = ref (emptySheetXml (#conf ed)), dirty = ref true}
      val () = #sheetsRef ed := !(#sheetsRef ed) @ [se]
      (* Add <sheet> element to workbook.xml *)
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}
      val shNode = #node s "sheet" [XmlBuild.attr ("name", name), XmlBuild.attr ("sheetId", Int.toString sid), #attr r ("id", rId)] []
      val doc = !(#wbDoc ed)
      val root = #root doc
      val chs = List.map (fn n =>
        case n of
          Xml.Element e =>
            if #localName (#name e) = "sheets" then
              Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = #children e @ [shNode]}
            else n
        | _ => n) (#children root)
      val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}
      val () = #wbDirty ed := true
    in () end

  fun renameSheet (ed : editor) {from, to} =
    let
      val () =
        #sheetsRef ed := List.map (fn se =>
          if Ascii.toLower (#name (#info se)) = Ascii.toLower from then
            let val i = #info se
            in {info = {name = to, sheetId = #sheetId i, relId = #relId i, partName = #partName i, state = #state i, isChartsheet = #isChartsheet i},
                doc = #doc se, dirty = #dirty se} end
          else se) (!(#sheetsRef ed))
      val doc = !(#wbDoc ed)
      val root = #root doc
      fun updSh n =
        case n of
          Xml.Element e =>
            if #localName (#name e) = "sheet" andalso Option.map Ascii.toLower (anyAttr (e, "name")) = SOME (Ascii.toLower from) then
              Xml.Element {
                name = #name e, namespaces = #namespaces e, children = #children e,
                attributes = List.map (fn a => if #localName (#name a) = "name" then {name = #name a, value = to, attrType = #attrType a, specified = true} else a) (#attributes e)
              }
            else Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = List.map updSh (#children e)}
        | other => other
      val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = List.map updSh (#children root)}
      val () = #wbDirty ed := true
    in () end

  fun removeSheet (ed : editor) (name : string) : bool =
    case List.find (fn se => Ascii.toLower (#name (#info se)) = Ascii.toLower name) (!(#sheetsRef ed)) of
      NONE => false
    | SOME targetSe =>
        let
          val () = #sheetsRef ed := List.filter (fn se => #sheetId (#info se) <> #sheetId (#info targetSe)) (!(#sheetsRef ed))
          val () = ignore (Opc.removePart (#opcEd ed) (#partName (#info targetSe)))
          val () = ignore (Opc.removePartRel (#opcEd ed) (#wbPart ed, #relId (#info targetSe)))
          val doc = !(#wbDoc ed)
          val root = #root doc
          fun filterSh n =
            case n of
              Xml.Element e =>
                if #localName (#name e) = "sheets" then
                  Xml.Element {
                    name = #name e, namespaces = #namespaces e, attributes = #attributes e,
                    children = List.filter (fn Xml.Element c => anyAttr (c, "id") <> SOME (#relId (#info targetSe)) | _ => true) (#children e)
                  }
                else n
            | other => other
          val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = List.map filterSh (#children root)}
          val () = #wbDirty ed := true
          val () = #dropCalcChain ed := true
        in true end

  fun buildCellElem (ed : editor, prefixOpt : string option, row : int, col : int, v : cell_value, formulaOpt : string option, styleIdx : int option) : Xml.element =
    let
      val s = XmlBuild.ns {prefix = prefixOpt, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val a1 = Formula.formatA1 {row = row, col = col, rowAbs = false, colAbs = false}
      val styleAttr = case styleIdx of SOME i => [XmlBuild.attr ("s", Int.toString i)] | NONE => []
      val fNodes = case formulaOpt of SOME f => [#node s "f" [] [XmlBuild.txt f]] | NONE => []
      val (tAttr, vNodes) =
        case v of
          CEmpty => ([], [])
        | CNumber r => ([], [#node s "v" [] [XmlBuild.txt (fmtRealA r)]])
        | CString str =>
            (case formulaOpt of
               SOME _ => ([XmlBuild.attr ("t", "str")], [#node s "v" [] [XmlBuild.txt (OoxmlNs.encodeXstring str)]])
             | NONE =>
                 let val idx = internSst (ed, str)
                 in ([XmlBuild.attr ("t", "s")], [#node s "v" [] [XmlBuild.txt (Int.toString idx)]]) end)
        | CBool b => ([XmlBuild.attr ("t", "b")], [#node s "v" [] [XmlBuild.txt (if b then "1" else "0")]])
        | CError e => ([XmlBuild.attr ("t", "e")], [#node s "v" [] [XmlBuild.txt (Formula.errorToString e)]])
        | CDate pl =>
            (case #conf ed of
               OoxmlNs.Strict => ([XmlBuild.attr ("t", "d")], [#node s "v" [] [XmlBuild.txt (CalendarFormat.toIsoPlain pl)]])
             | OoxmlNs.Transitional => ([], [#node s "v" [] [XmlBuild.txt (fmtRealA (OoxmlNumFmt.dateTimeToSerial (#dateSys ed) pl))]]))
    in
      #el s "c" (XmlBuild.attr ("r", a1) :: styleAttr @ tAttr) (fNodes @ vNodes)
    end

  fun mutateSheetCell (ed : editor, sheetName : string, row : int, col : int,
                       mkCellOpt : (string option -> Xml.element) option) =
    let
      val se = findSheetEdit (ed, sheetName)
      val doc = !(#doc se)
      val root = #root doc
      val prefOpt = #prefix (#name root)
      val newCellOpt = Option.map (fn f => f prefOpt) mkCellOpt
      val s = XmlBuild.ns {prefix = prefOpt, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val targetR1 = row + 1
      fun cellColOf (cEl : Xml.element) : int =
        case Option.mapPartial Formula.parseA1 (anyAttr (cEl, "r")) of SOME cr => #col cr | NONE => ~1
      fun rowNumOf (rEl : Xml.element) : int =
        Option.getOpt (Option.mapPartial parseIntA (anyAttr (rEl, "r")), ~1)

      fun insertCellSorted (cells : Xml.node list) : Xml.node list =
        let
          fun go [] = (case newCellOpt of SOME nc => [Xml.Element nc] | NONE => [])
            | go (n :: rest) =
                (case n of
                   Xml.Element ce =>
                     let val cc = cellColOf ce
                     in
                       if cc = col then (case newCellOpt of SOME nc => Xml.Element nc :: rest | NONE => rest)
                       else if cc > col then (case newCellOpt of SOME nc => Xml.Element nc :: n :: rest | NONE => n :: rest)
                       else n :: go rest
                     end
                 | _ => n :: go rest)
        in go cells end

      fun insertRowSorted (rows : Xml.node list) : Xml.node list =
        let
          fun mkNewRow () =
            case newCellOpt of
              NONE => []
            | SOME nc => [#node s "row" [XmlBuild.attr ("r", Int.toString targetR1)] [Xml.Element nc]]
          fun go [] = mkNewRow ()
            | go (n :: rest) =
                (case n of
                   Xml.Element re =>
                     let val rr = rowNumOf re
                     in
                       if rr = targetR1 then
                         Xml.Element {name = #name re, namespaces = #namespaces re, attributes = #attributes re,
                                      children = insertCellSorted (#children re)} :: rest
                       else if rr > targetR1 then mkNewRow () @ (n :: rest)
                       else n :: go rest
                     end
                 | _ => n :: go rest)
        in go rows end

      val newChs =
        List.map (fn n =>
          case n of
            Xml.Element e =>
              if #localName (#name e) = "sheetData" then
                Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = insertRowSorted (#children e)}
              else n
          | _ => n) (#children root)
      (* Drop stale <dimension> so Excel computes exact bounds or recompute cleanly *)
      val cleanedChs = List.filter (fn Xml.Element e => #localName (#name e) <> "dimension" | _ => true) newChs
      val () = #doc se := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = cleanedChs}
      val () = #dirty se := true
      val () = #dropCalcChain ed := true
    in () end

  fun setCell ed {sheet, row, col, value, styleIdx} =
    mutateSheetCell (ed, sheet, row, col, SOME (fn pref => buildCellElem (ed, pref, row, col, value, NONE, styleIdx)))

  fun setFormula ed {sheet, row, col, formula, cachedValue, styleIdx} =
    mutateSheetCell (ed, sheet, row, col, SOME (fn pref => buildCellElem (ed, pref, row, col, Option.getOpt (cachedValue, CEmpty), SOME formula, styleIdx)))

  fun clearCell ed {sheet, row, col} =
    mutateSheetCell (ed, sheet, row, col, NONE)

  fun mergeCells ed {sheet, refRange} =
    let
      val se = findSheetEdit (ed, sheet)
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val doc = !(#doc se)
      val root = #root doc
      val mNode = #node s "mergeCell" [XmlBuild.attr ("ref", refRange)] []
      val hasMc = isSome (findLoc (root, "mergeCells"))
      val chs =
        if hasMc then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "mergeCells" then
                  let val kids = #children e @ [mNode]
                  in Xml.Element {name = #name e, namespaces = #namespaces e,
                                  attributes = [{name = XmlBuild.uname "count", value = Int.toString (length kids), attrType = XmlDtd.CData, specified = true}],
                                  children = kids} end
                else n
            | _ => n) (#children root)
        else
          (* Insert <mergeCells> immediately after <sheetData> per ECMA-376 CT_Worksheet order *)
          let
            fun ins [] = [#node s "mergeCells" [XmlBuild.attr ("count", "1")] [mNode]]
              | ins (n :: rest) =
                  case n of
                    Xml.Element e =>
                      if #localName (#name e) = "sheetData" then n :: #node s "mergeCells" [XmlBuild.attr ("count", "1")] [mNode] :: rest
                      else n :: ins rest
                  | _ => n :: ins rest
          in ins (#children root) end
      val () = #doc se := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}
      val () = #dirty se := true
    in () end

  fun setDefinedName ed ({name, formula, localSheetId, hidden} : defined_name) =
    let
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val attrs =
        XmlBuild.attr ("name", name)
        :: (case localSheetId of SOME i => [XmlBuild.attr ("localSheetId", Int.toString i)] | NONE => [])
        @ (if hidden then [XmlBuild.attr ("hidden", OoxmlUnit.formatOnOff (#conf ed) true)] else [])
      val dnNode = #node s "definedName" attrs [XmlBuild.txt formula]
      val doc = !(#wbDoc ed)
      val root = #root doc
      val hasDns = isSome (findLoc (root, "definedNames"))
      val chs =
        if hasDns then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "definedNames" then
                  let val filtered = List.filter (fn Xml.Element c => anyAttr (c, "name") <> SOME name | _ => true) (#children e)
                  in Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = filtered @ [dnNode]} end
                else n
            | _ => n) (#children root)
        else
          #children root @ [#node s "definedNames" [] [dnNode]]
      val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}
      val () = #wbDirty ed := true
    in () end

  fun addStyle (ed : editor) (st : cell_style) : int =
    let
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val doc = !(#stylesDoc ed)
      val root = #root doc
      val idx = !(#stylesCount ed)
      val () = #stylesCount ed := idx + 1
      (* Ensure custom numFmtId >= 164 if numFmtCode is supplied *)
      val (nfId, root1) =
        case #numFmtCode st of
          SOME code =>
            if #numFmtId st >= 164 then (#numFmtId st, root)
            else if isSome (OoxmlNumFmt.builtinCode (#numFmtId st)) andalso OoxmlNumFmt.builtinCode (#numFmtId st) = SOME code then (#numFmtId st, root)
            else
              let
                val cid = 164 + idx
                val nfNode = #node s "numFmt" [XmlBuild.attr ("numFmtId", Int.toString cid), XmlBuild.attr ("formatCode", code)] []
                val chs =
                  case findLoc (root, "numFmts") of
                    SOME _ =>
                      List.map (fn n =>
                        case n of
                          Xml.Element e =>
                            if #localName (#name e) = "numFmts" then
                              let val ks = #children e @ [nfNode]
                              in Xml.Element {name = #name e, namespaces = #namespaces e,
                                              attributes = [{name = XmlBuild.uname "count", value = Int.toString (length ks), attrType = XmlDtd.CData, specified = true}],
                                              children = ks} end
                            else n
                        | _ => n) (#children root)
                  | NONE => #node s "numFmts" [XmlBuild.attr ("count", "1")] [nfNode] :: #children root
              in (cid, {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}) end
        | NONE => (#numFmtId st, root)
      val xfAttrs = [
        XmlBuild.attr ("numFmtId", Int.toString nfId),
        XmlBuild.attr ("fontId", "0"),
        XmlBuild.attr ("fillId", "0"),
        XmlBuild.attr ("borderId", "0"),
        XmlBuild.attr ("xfId", "0"),
        XmlBuild.attr ("applyNumberFormat", "1")
      ]
      val alAttrs =
        (case #hAlign st of SOME h => [XmlBuild.attr ("horizontal", h)] | NONE => [])
        @ (case #vAlign st of SOME v => [XmlBuild.attr ("vertical", v)] | NONE => [])
        @ (if #wrapText st then [XmlBuild.attr ("wrapText", "1")] else [])
      val xfNode = #node s "xf" xfAttrs (if null alAttrs then [] else [#node s "alignment" alAttrs []])
      val chs2 =
        List.map (fn n =>
          case n of
            Xml.Element e =>
              if #localName (#name e) = "cellXfs" then
                let val ks = #children e @ [xfNode]
                in Xml.Element {name = #name e, namespaces = #namespaces e,
                                attributes = [{name = XmlBuild.uname "count", value = Int.toString (length ks), attrType = XmlDtd.CData, specified = true}],
                                children = ks} end
              else n
          | _ => n) (#children root1)
      val () = #stylesDoc ed := mkXmlDoc {name = #name root1, namespaces = #namespaces root1, attributes = #attributes root1, children = chs2}
      val () = #stylesDirty ed := true
    in idx end

  fun addComment (ed : editor) {sheet, cellRef, author, text} =
    let
      val se = findSheetEdit (ed, sheet)
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val cPn = OpcUri.parse ("/xl/comments" ^ Int.toString (#sheetId (#info se)) ^ ".xml")
      val cDoc = mkXmlDoc (#el s "comments" [#decl s] [
        #node s "authors" [] [#node s "author" [] [XmlBuild.txt author]],
        #node s "commentList" [] [
          #node s "comment" [XmlBuild.attr ("ref", cellRef), XmlBuild.attr ("authorId", "0")] [
            #node s "text" [] [#node s "t" [] [XmlBuild.txt text]]
          ]
        ]
      ])
      val () = Opc.setPartXml (#opcEd ed) {name = cPn, contentType = ctComments, doc = cDoc}
      val () = ignore (Opc.addPartRel (#opcEd ed) (#partName (#info se), {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelComments),
        target = OpcUri.relativeTarget {sourcePart = SOME (#partName (#info se)), targetPart = cPn},
        targetMode = Opc.Internal
      }))
    in () end

  fun flushEditor (ed : editor) =
    let
      val () =
        if !(#dropCalcChain ed) then
          (case #basePkg ed of
             SOME pkg =>
               (case findRelPart (pkg, SOME (#wbPart ed), OoxmlNs.RelCalcChain) of
                  SOME ccPn =>
                    (ignore (Opc.removePart (#opcEd ed) ccPn);
                     List.app (fn r =>
                       case OoxmlNs.classifyRel (#relType r) of
                         SOME (OoxmlNs.RelCalcChain, _) => ignore (Opc.removePartRel (#opcEd ed) (#wbPart ed, #id r))
                       | _ => ()) (Opc.partRelationships (pkg, #wbPart ed)))
                | NONE => ())
           | NONE => ())
        else ()
      val () =
        if !(#wbDirty ed) then
          Opc.setPartXml (#opcEd ed) {name = #wbPart ed, contentType = #wbCt ed, doc = !(#wbDoc ed)}
        else ()
      val () =
        List.app (fn se =>
          if !(#dirty se) then
            Opc.setPartXml (#opcEd ed) {name = #partName (#info se), contentType = ctWorksheet, doc = !(#doc se)}
          else ()) (!(#sheetsRef ed))
      val () =
        if !(#stylesDirty ed) then
          Opc.setPartXml (#opcEd ed) {name = OpcUri.parse "/xl/styles.xml", contentType = ctStyles, doc = !(#stylesDoc ed)}
        else ()
      val () =
        if !(#sstDirty ed) then
          let
            val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
            val items = List.rev (!(#sstListRev ed))
            val cntStr = Int.toString (length items)
            val siNodes = List.map (fn txt =>
              let
                val enc = OoxmlNs.encodeXstring txt
                val spAttr = if size enc > 0 andalso (String.sub (enc, 0) = #" " orelse String.sub (enc, size enc - 1) = #" ")
                             then [XmlBuild.xmlSpace true] else []
              in #node s "si" [] [#node s "t" spAttr [XmlBuild.txt enc]] end) items
            val sstDoc = mkXmlDoc (#el s "sst" [#decl s, XmlBuild.attr ("count", cntStr), XmlBuild.attr ("uniqueCount", cntStr)] siNodes)
            val sstPn = OpcUri.parse "/xl/sharedStrings.xml"
          in
            Opc.setPartXml (#opcEd ed) {name = sstPn, contentType = ctSst, doc = sstDoc};
            if not (!(#sstRelAdded ed)) then
              (#sstRelAdded ed := true;
               ignore (Opc.addPartRel (#opcEd ed) (#wbPart ed, {
                 relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelSharedStrings), target = "sharedStrings.xml", targetMode = Opc.Internal
               })))
            else ()
          end
        else ()
    in () end

  fun recalculate (ed : editor) =
    let
      val () = flushEditor ed
      val snapBytes = Opc.commitToBytes Opc.defaultWriteOptions (#opcEd ed)
      val snapWb = openBytes snapBytes
      val () =
        List.app (fn si =>
          List.app (fn c =>
            case #formula c of
              NONE => ()
            | SOME {text, ...} =>
                let
                  val res = evaluateCell (snapWb, #name si, {row = #row c, col = #col c})
                  val cv =
                    case res of
                      Formula.VEmpty => CEmpty
                    | Formula.VNum r => CNumber r
                    | Formula.VStr s => CString s
                    | Formula.VBool b => CBool b
                    | Formula.VErr e => CError e
                    | Formula.VArray ((Formula.VNum r :: _) :: _) => CNumber r
                    | Formula.VArray ((Formula.VStr s :: _) :: _) => CString s
                    | _ => CEmpty
                in setFormula ed {sheet = #name si, row = #row c, col = #col c, formula = text, cachedValue = SOME cv, styleIdx = #styleIdx c} end)
            (readSheetCells (snapWb, si)))
          (sheets snapWb)
      val () = close snapWb
    in () end

  fun commitToBytes wopts ed = (flushEditor ed; Opc.commitToBytes wopts (#opcEd ed))
  fun commitToFile wopts ed outPath = (flushEditor ed; Opc.commitToFile wopts (#opcEd ed) outPath)
  fun commitAtomic wopts ed targetPath = (flushEditor ed; Opc.commitAtomic wopts (#opcEd ed) targetPath)
end
