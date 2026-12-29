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

  (* ---- Resource & coordinate bounds (31-bit safe) ---- *)

  val maxExcelRow = 1048576
  val maxExcelCol = 16384
  val maxSheets = 10000
  val maxDefinedNames = 100000
  val maxSstEntries = 1000000
  val maxSstBytes = 64 * 1024 * 1024
  val maxStyleEntries = 65536
  val maxDomRows = 1048576
  val maxDomCells = 500000
  val maxDomStringBytes = 64 * 1024 * 1024
  val maxSharedMasters = 16384
  val maxFormulaLen = 65536
  val maxMergeCells = 200000
  val maxComments = 100000
  val maxAuthors = 100000
  val maxTables = 10000
  val maxFormulaEvalDepth = 128
  val maxTotalCellEvals = 100000
  val maxNumStringLen = 1024
  val maxSafeInt = 1073741823

  fun limitFail (partOpt : string option, msg : string) =
    raise Opc.OpcError {kind = Opc.SecurityLimitExceeded, part = partOpt, message = msg}

  (* ---- XML & strict numeric helpers ---- *)

  fun findLoc (el : Xml.element, loc : string) : Xml.element option =
    List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)

  fun findLocs (el : Xml.element, loc : string) : Xml.element list =
    List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)

  fun anyAttr (el : Xml.element, loc : string) : string option =
    case List.find (fn a => not (isSome (#uri (#name a))) andalso #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE =>
        (case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
           SOME a => SOME (#value a)
         | NONE => NONE)

  fun relIdAttr (el : Xml.element) : string option =
    case List.find (fn a => #localName (#name a) = "id" andalso OoxmlNs.isFamily OoxmlNs.NsRel (#name a)) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => anyAttr (el, "id")

  fun parseUnsignedBounded (raw : string, minV : int, maxV : int) : int option =
    if maxV < minV orelse maxV < 0 then NONE
    else
      let
        val s = Ascii.trim raw
        val n = String.size s
      in
        if n = 0 orelse n > maxNumStringLen then NONE
        else
          let
            val i0 = if String.sub (s, 0) = #"+" then 1 else 0
            fun lp (i, acc) =
              if i >= n then
                if acc >= minV andalso acc <= maxV then SOME acc else NONE
              else
                let val c = String.sub (s, i)
                in
                  if c >= #"0" andalso c <= #"9" then
                    let val d = Char.ord c - Char.ord #"0"
                    in
                      if acc > (maxV - d) div 10 then NONE
                      else lp (i + 1, acc * 10 + d)
                    end
                  else NONE
                end
          in if i0 >= n then NONE else lp (i0, 0) end
      end

  fun parseRealStrict (raw : string) : real option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 orelse n > maxNumStringLen then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun isAscDig c = c >= #"0" andalso c <= #"9"
          fun rdDigs j = if j < n andalso isAscDig (String.sub (s, j)) then rdDigs (j + 1) else j
          val i1 = rdDigs i0
          val hasInt = i1 > i0
          val (i2, sawDot, hasFrac) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let val j = rdDigs (i1 + 1)
              in (j, true, j > i1 + 1) end
            else (i1, false, false)
          val hasMant = hasInt orelse hasFrac
          val (i3, expNeg, expStart, expOk) =
            if i2 < n andalso (String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E") then
              let
                val (eNeg, k0) =
                  if i2 + 1 < n then
                    case String.sub (s, i2 + 1) of
                      #"-" => (true, i2 + 2)
                    | #"+" => (false, i2 + 2)
                    | _ => (false, i2 + 1)
                  else (false, i2 + 1)
                val k1 = rdDigs k0
              in (k1, eNeg, k0, k1 > k0) end
            else (i2, false, i2, true)
        in
          if not hasMant orelse not expOk orelse i3 <> n then NONE
          else
            let
              val signStr = if neg then "~" else ""
              val intStr = if hasInt then String.substring (s, i0, i1 - i0) else "0"
              val fracStr =
                if hasFrac then "." ^ String.substring (s, i1 + 1, i2 - (i1 + 1))
                else if sawDot then ".0"
                else ""
              val expStr =
                if i3 > i2 then
                  "e" ^ (if expNeg then "~" else "") ^ String.substring (s, expStart, i3 - expStart)
                else ""
              val smlNum = signStr ^ intStr ^ fracStr ^ expStr
            in
              case Real.fromString smlNum of
                SOME r => if Real.isFinite r then SOME r else NONE
              | NONE => NONE
            end
        end
    end

  fun fmtIntA (n : int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int.toString n)

  fun fmtRealA (r : real) : string =
    if not (Real.isFinite r) then
      raise Fail "OoxmlXlsx: non-finite number (NaN/Inf) cannot be serialized to SpreadsheetML"
    else if Real.== (r, 0.0) then "0"
    else String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

  fun isXmlWs (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun needsXmlSpace (s : string) : bool =
    let val n = String.size s
    in n > 0 andalso (isXmlWs (String.sub (s, 0)) orelse isXmlWs (String.sub (s, n - 1))) end

  fun stripLeadingEq (s : string) : string =
    let val t = Ascii.trimLeft s
    in if String.size t > 0 andalso String.sub (t, 0) = #"=" then String.extract (t, 1, NONE) else s end

  fun validateSheetName (name : string) : unit =
    let
      val n = String.size name
      val () = if n = 0 then raise Fail "OoxmlXlsx: worksheet name cannot be empty" else ()
      val () = if not (Utf8.isValid name) then raise Fail "OoxmlXlsx: worksheet name is not valid UTF-8" else ()
      val utf16Len = Utf8.foldl (fn (cp, acc) => acc + (if cp > 0xFFFF then 2 else 1)) 0 name
      val () = if utf16Len > 31 then raise Fail ("OoxmlXlsx: worksheet name '" ^ name ^ "' exceeds 31 characters") else ()
      val () =
        if String.sub (name, 0) = #"'" orelse String.sub (name, n - 1) = #"'" then
          raise Fail ("OoxmlXlsx: worksheet name '" ^ name ^ "' cannot begin or end with apostrophe")
        else ()
      fun badChar c =
        let val code = Char.ord c
        in
          code < 0x20
          orelse c = #"\\" orelse c = #"/" orelse c = #"?"
          orelse c = #"*" orelse c = #"[" orelse c = #"]" orelse c = #":"
        end
      fun checkChars i =
        if i >= n then ()
        else if badChar (String.sub (name, i)) then
          raise Fail ("OoxmlXlsx: worksheet name '" ^ name ^ "' contains forbidden character")
        else checkChars (i + 1)
    in checkChars 0 end

  fun validateCellPos (row : int, col : int) : unit =
    if row < 0 orelse row >= maxExcelRow orelse col < 0 orelse col >= maxExcelCol then
      raise Fail ("OoxmlXlsx: cell coordinate out of bounds (row=" ^ fmtIntA row ^ ", col=" ^ fmtIntA col ^ ")")
    else ()

  fun validateMergeRange (refRange : string) : string =
    let
      val s = Ascii.trim refRange
      val parts = String.fields (fn c => c = #":") s
    in
      case parts of
        [a] =>
          (case Formula.parseA1 a of
             SOME _ => s
           | NONE => raise Fail ("OoxmlXlsx: invalid merge range '" ^ refRange ^ "'"))
      | [a, b] =>
          (case (Formula.parseA1 a, Formula.parseA1 b) of
             (SOME _, SOME _) => s
           | _ => raise Fail ("OoxmlXlsx: invalid merge range '" ^ refRange ^ "'"))
      | _ => raise Fail ("OoxmlXlsx: invalid merge range '" ^ refRange ^ "'")
    end

  fun parseBoolProp (parent : Xml.element, loc : string) : bool =
    case findLoc (parent, loc) of
      NONE => false
    | SOME el =>
        (case anyAttr (el, "val") of
           NONE => true
         | SOME v => Option.getOpt (OoxmlUnit.parseOnOff v, true))

  fun parseIsoDateCell (raw : string) : cell_value =
    let val s = Ascii.trim raw
    in
      if String.size s = 0 then CEmpty
      else
        (CDate (CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond s)
         handle _ =>
           (CDate (DateTime.makePlain (CalendarFormat.fromIsoDate s, TimeOfDay.midnight))
            handle _ =>
              (CDate (DateTime.instantToUtcPlain
                        (CalendarFormat.fromRfc3339
                           {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s))
               handle _ => CString (OoxmlNs.decodeXstring raw))))
    end

  fun findRelPart (pkg : Opc.package, src : OpcUri.part_name option, kind : OoxmlNs.rel_kind) : OpcUri.part_name option =
    let
      val rels = case src of NONE => Opc.packageRelationships pkg | SOME p => Opc.partRelationships (pkg, p)
      val hit = List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (k, _) => k = kind | NONE => false) rels
    in Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, src, r)) hit end

  (* Extract text of <si> or <is> skipping phonetic <rPh> runs, decoding ST_Xstring per <t>. *)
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
          let
            val partLabel = OpcUri.toString pn
            val doc = Opc.readPartXml (pkg, pn)
            val cnt = ref 0
            val totalBytes = ref 0
            val outRev = ref ([] : string list)
            val () =
              List.app (fn si =>
                let
                  val nextCnt = !cnt + 1
                  val () =
                    if nextCnt > maxSstEntries then
                      limitFail (SOME partLabel, "sharedStrings entry count exceeds limit")
                    else cnt := nextCnt
                  val txt = extractSstText si
                  val sz = String.size txt
                  val () =
                    if sz > maxSstBytes - !totalBytes then
                      limitFail (SOME partLabel, "sharedStrings decoded byte budget exceeded")
                    else totalBytes := !totalBytes + sz
                in outRev := txt :: !outRev end) (findLocs (#root doc, "si"))
          in Vector.fromList (List.rev (!outRev)) end

  fun tintTransforms (tintOpt : real option) : OoxmlColor.color_transform list =
    case tintOpt of
      NONE => []
    | SOME t =>
        if not (Real.isFinite t) orelse Real.== (t, 0.0) then []
        else if t < 0.0 then
          let val k = if t < ~1.0 then 0.0 else 1.0 + t
          in [OoxmlColor.LumMod k] end
        else
          let val tc = if t > 1.0 then 1.0 else t
          in [OoxmlColor.LumMod (1.0 - tc), OoxmlColor.LumOff tc] end

  fun parseSmlColor (el : Xml.element) : OoxmlColor.color_spec option =
    let val tintOpt = Option.mapPartial parseRealStrict (anyAttr (el, "tint"))
    in
      case anyAttr (el, "rgb") of
        SOME hex => SOME (OoxmlColor.Srgb (hex, tintTransforms tintOpt))
      | NONE =>
          (case Option.mapPartial (fn s => parseUnsignedBounded (s, 0, 255)) (anyAttr (el, "indexed")) of
             SOME idx => SOME (OoxmlColor.ExcelIndexed (idx, tintOpt))
           | NONE =>
               (case Option.mapPartial (fn s => parseUnsignedBounded (s, 0, 11)) (anyAttr (el, "theme")) of
                  SOME tIdx =>
                    let
                      val sl =
                        case tIdx of
                          0 => OoxmlColor.Lt1 | 1 => OoxmlColor.Dk1 | 2 => OoxmlColor.Lt2 | 3 => OoxmlColor.Dk2
                        | 4 => OoxmlColor.Accent1 | 5 => OoxmlColor.Accent2 | 6 => OoxmlColor.Accent3
                        | 7 => OoxmlColor.Accent4 | 8 => OoxmlColor.Accent5 | 9 => OoxmlColor.Accent6
                        | 10 => OoxmlColor.Hlink | _ => OoxmlColor.FolHlink
                    in SOME (OoxmlColor.Scheme (sl, tintTransforms tintOpt)) end
                | NONE => NONE))
    end

  fun parseStyles (pkg : Opc.package, wbPart : OpcUri.part_name) : cell_style vector * string IntMap.map =
    case findRelPart (pkg, SOME wbPart, OoxmlNs.RelStyles) of
      NONE => (Vector.fromList [defaultCellStyle], IntMap.empty)
    | SOME pn =>
        if not (Opc.hasPart (pkg, pn)) then (Vector.fromList [defaultCellStyle], IntMap.empty)
        else
          let
            val partLabel = OpcUri.toString pn
            val doc = Opc.readPartXml (pkg, pn)
            val root = #root doc
            fun checkBound (label, xs) =
              if length xs > maxStyleEntries then
                limitFail (SOME partLabel, "styles " ^ label ^ " count exceeds limit")
              else xs
            val nfMap =
              case findLoc (root, "numFmts") of
                NONE => IntMap.empty
              | SOME nfs =>
                  List.foldl (fn (nf, m) =>
                    case (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSafeInt)) (anyAttr (nf, "numFmtId")),
                          anyAttr (nf, "formatCode")) of
                      (SOME id, SOME code) => IntMap.insert (m, id, code)
                    | _ => m) IntMap.empty (checkBound ("numFmts", findLocs (nfs, "numFmt")))
            val fonts =
              Vector.fromList (case findLoc (root, "fonts") of
                NONE => []
              | SOME fs =>
                  List.map (fn f => {
                    name = Option.mapPartial (fn e => anyAttr (e, "val")) (findLoc (f, "name")),
                    sz = Option.mapPartial (fn e => Option.mapPartial parseRealStrict (anyAttr (e, "val"))) (findLoc (f, "sz")),
                    bold = parseBoolProp (f, "b"),
                    italic = parseBoolProp (f, "i"),
                    color = Option.mapPartial parseSmlColor (findLoc (f, "color"))
                  }) (checkBound ("fonts", findLocs (fs, "font"))))
            val fills =
              Vector.fromList (case findLoc (root, "fills") of
                NONE => []
              | SOME fs =>
                  List.map (fn fl =>
                    Option.mapPartial (fn pf =>
                      if anyAttr (pf, "patternType") = SOME "none" then NONE
                      else Option.mapPartial parseSmlColor (findLoc (pf, "fgColor"))) (findLoc (fl, "patternFill")))
                    (checkBound ("fills", findLocs (fs, "fill"))))
            val xfs =
              case findLoc (root, "cellXfs") of
                NONE => [defaultCellStyle]
              | SOME cx =>
                  List.map (fn xf =>
                    let
                      val nfId = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSafeInt)) (anyAttr (xf, "numFmtId")), 0)
                      val nfCode =
                        case IntMap.find (nfMap, nfId) of
                          SOME c => SOME c
                        | NONE => OoxmlNumFmt.builtinCode nfId
                      val fIdx = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxStyleEntries)) (anyAttr (xf, "fontId")), 0)
                      val flIdx = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxStyleEntries)) (anyAttr (xf, "fillId")), 0)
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
                    end) (checkBound ("cellXfs", findLocs (cx, "xf")))
          in (Vector.fromList xfs, nfMap) end

  fun fromPackageOwned (pkg : Opc.package, owns : bool) : workbook =
    let
      val conf = OoxmlNs.detectConformance pkg
      val wbPart = Option.getOpt (findRelPart (pkg, NONE, OoxmlNs.RelOfficeDocument), OpcUri.parse "/xl/workbook.xml")
      val wbLabel = OpcUri.toString wbPart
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
            let
              val shElems = findLocs (shs, "sheet")
              val () =
                if length shElems > maxSheets then
                  limitFail (SOME wbLabel, "workbook sheet count exceeds limit")
                else ()
            in
              List.mapPartial (fn sh =>
                case (anyAttr (sh, "name"), relIdAttr sh) of
                  (SOME nm, SOME rId) =>
                    let
                      val sid = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 1, maxSafeInt)) (anyAttr (sh, "sheetId")), 1)
                      val st =
                        case anyAttr (sh, "state") of
                          SOME "hidden" => Hidden
                        | SOME "veryHidden" => VeryHidden
                        | _ => Visible
                      val resolvedOpt =
                        case Opc.findRelById (wbRels, rId) of
                          SOME rel =>
                            if #targetMode rel = Opc.External then NONE
                            else
                              let
                                val isCs = case OoxmlNs.classifyRel (#relType rel) of SOME (OoxmlNs.RelChartsheet, _) => true | _ => false
                                val pOpt = Opc.resolveRelTarget (pkg, SOME wbPart, rel)
                              in Option.map (fn p => (p, isCs)) pOpt end
                        | NONE => SOME (OpcUri.parse ("/xl/worksheets/sheet" ^ fmtIntA sid ^ ".xml"), false)
                    in
                      Option.map (fn (pn, isChart) =>
                        {name = nm, sheetId = sid, relId = rId, partName = pn, state = st, isChartsheet = isChart}) resolvedOpt
                    end
                | _ => NONE) shElems
            end
      val defNames =
        case findLoc (root, "definedNames") of
          NONE => []
        | SOME dns =>
            let
              val dnElems = findLocs (dns, "definedName")
              val () =
                if length dnElems > maxDefinedNames then
                  limitFail (SOME wbLabel, "workbook definedName count exceeds limit")
                else ()
            in
              List.mapPartial (fn dn =>
                case anyAttr (dn, "name") of
                  NONE => NONE
                | SOME nm =>
                    SOME {
                      name = nm,
                      formula = Xml.textContent dn,
                      localSheetId = Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSheets)) (anyAttr (dn, "localSheetId")),
                      hidden = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (dn, "hidden")), false)
                    }) dnElems
            end
      val sst = parseSharedStrings (pkg, wbPart)
      val (stylesVec, nfMap) = parseStyles (pkg, wbPart)
    in
      {pkg = pkg, ownsPkg = owns, conf = conf, wbPart = wbPart, dateSys = dateSys,
       sheetList = sheetList, defNames = defNames, sst = sst, stylesVec = stylesVec, numFmtMap = nfMap}
    end

  fun fromPackage pkg = fromPackageOwned (pkg, false)

  fun openBytes data =
    let val pkg = Opc.openBytes data
    in fromPackageOwned (pkg, true) handle ex => (Opc.close pkg; raise ex) end

  fun openFile path =
    let val pkg = Opc.openFile path
    in fromPackageOwned (pkg, true) handle ex => (Opc.close pkg; raise ex) end

  fun close (wb : workbook) = if #ownsPkg wb then Opc.close (#pkg wb) else ()
  fun packageOf wb = #pkg wb
  fun conformanceOf wb = #conf wb
  fun dateSystemOf wb = #dateSys wb
  fun hasMacros wb = isSome (findRelPart (#pkg wb, SOME (#wbPart wb), OoxmlNs.RelVbaProject))
  fun sheets wb = #sheetList wb
  fun findSheet (wb, name) = List.find (fn s => Ascii.eqIgnoreCase (#name s, name)) (#sheetList wb)
  fun definedNames wb = #defNames wb
  fun sharedStrings wb = #sst wb
  fun styleOf (wb, idx) =
    if idx >= 0 andalso idx < Vector.length (#stylesVec wb) then SOME (Vector.sub (#stylesVec wb, idx)) else NONE

  fun theme wb =
    case findRelPart (#pkg wb, SOME (#wbPart wb), OoxmlNs.RelTheme) of
      SOME pn => if Opc.hasPart (#pkg wb, pn) then SOME (OoxmlColor.parseTheme (Opc.readPartXml (#pkg wb, pn))) else NONE
    | NONE => NONE

  (* ---- Reading worksheet cells (with shared-formula master expansion & strict bounds) ---- *)

  fun decodeCellValue (sst : string vector, typOpt : string option, cEl : Xml.element) : cell_value =
    let
      val vTxtOpt = Option.map Xml.textContent (findLoc (cEl, "v"))
      val typ = Option.getOpt (typOpt, "n")
    in
      case typ of
        "s" =>
          (case Option.mapPartial (fn s => parseUnsignedBounded (s, 0, Vector.length sst - 1)) vTxtOpt of
             SOME idx => CString (Vector.sub (sst, idx))
           | NONE => CEmpty)
      | "inlineStr" =>
          (case findLoc (cEl, "is") of
             SOME isEl => CString (extractSstText isEl)
           | NONE => CEmpty)
      | "str" =>
          (case vTxtOpt of
             SOME s => CString (OoxmlNs.decodeXstring s)
           | NONE => CEmpty)
      | "b" =>
          (case Option.mapPartial OoxmlUnit.parseOnOff vTxtOpt of
             SOME b => CBool b
           | NONE => CEmpty)
      | "e" =>
          (case vTxtOpt of
             NONE => CEmpty
           | SOME raw =>
               if String.size (Ascii.trim raw) = 0 then CEmpty
               else CError (Option.getOpt (Formula.parseError raw, Formula.ErrValue)))
      | "d" =>
          (case vTxtOpt of
             SOME iso => parseIsoDateCell iso
           | NONE => CEmpty)
      | _ =>
          (case Option.mapPartial parseRealStrict vTxtOpt of
             SOME r => CNumber r
           | NONE => CEmpty)
    end

  fun readSheetCells (wb : workbook, sh : sheet_info) : cell list =
    if #isChartsheet sh orelse not (Opc.hasPart (#pkg wb, #partName sh)) then []
    else
      let
        val partLabel = OpcUri.toString (#partName sh)
        val doc = Opc.readPartXml (#pkg wb, #partName sh)
        val sst = #sst wb
        val sharedMasters = ref (IntMap.empty : (int * int * Formula.expr) IntMap.map)
        val sharedCount = ref 0
        val rowCount = ref 0
        val cellCount = ref 0
        val strBytes = ref 0
        val cellsRev = ref ([] : cell list)

        fun chargeBytes n =
          if n > maxDomStringBytes - !strBytes then
            limitFail (SOME partLabel, "worksheet decoded string byte budget exceeded")
          else strBytes := !strBytes + n

        val () =
          case findLoc (#root doc, "sheetData") of
            NONE => ()
          | SOME sd =>
              let val autoRow = ref 0
              in
                List.app (fn rowEl =>
                  let
                    val nextRc = !rowCount + 1
                    val () =
                      if nextRc > maxDomRows then
                        limitFail (SOME partLabel, "worksheet row count exceeds limit")
                      else rowCount := nextRc
                    val rIdx =
                      case anyAttr (rowEl, "r") of
                        SOME rStr =>
                          (case parseUnsignedBounded (rStr, 1, maxExcelRow) of
                             SOME r1 => (autoRow := r1; r1 - 1)
                           | NONE => limitFail (SOME partLabel, "invalid or out-of-bounds row attribute r='" ^ rStr ^ "'"))
                      | NONE =>
                          let val r = !autoRow
                          in
                            if r >= maxExcelRow then
                              limitFail (SOME partLabel, "implicit worksheet row index exceeds Excel limit")
                            else (autoRow := r + 1; r)
                          end
                    val autoCol = ref 0
                  in
                    List.app (fn cEl =>
                      let
                        val nextCc = !cellCount + 1
                        val () =
                          if nextCc > maxDomCells then
                            limitFail (SOME partLabel, "worksheet cell count exceeds DOM budget")
                          else cellCount := nextCc
                        val (row, col) =
                          case anyAttr (cEl, "r") of
                            SOME refStr =>
                              (case Formula.parseA1 refStr of
                                 SOME cr => (autoCol := #col cr + 1; (#row cr, #col cr))
                               | NONE => limitFail (SOME partLabel, "invalid or out-of-bounds cell reference r='" ^ refStr ^ "'"))
                          | NONE =>
                              let val c = !autoCol
                              in
                                if c >= maxExcelCol then
                                  limitFail (SOME partLabel, "implicit worksheet column index exceeds Excel limit")
                                else (autoCol := c + 1; (rIdx, c))
                              end
                        val sIdx = Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxStyleEntries)) (anyAttr (cEl, "s"))
                        val v = decodeCellValue (sst, anyAttr (cEl, "t"), cEl)
                        val () =
                          case v of
                            CString s =>
                              (case anyAttr (cEl, "t") of
                                 SOME "s" => () (* SST already budgeted once in parseSharedStrings *)
                               | _ => chargeBytes (String.size s))
                          | _ => ()
                        val fOpt =
                          case findLoc (cEl, "f") of
                            NONE => NONE
                          | SOME fEl =>
                              let
                                val rawTxt = Xml.textContent fEl
                                val () =
                                  if String.size rawTxt > maxFormulaLen then
                                    limitFail (SOME partLabel, "cell formula exceeds maxFormulaLen")
                                  else ()
                                val fType = Option.getOpt (anyAttr (fEl, "t"), "normal")
                              in
                                case fType of
                                  "shared" =>
                                    let val si = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSafeInt)) (anyAttr (fEl, "si")), 0)
                                    in
                                      case anyAttr (fEl, "ref") of
                                        SOME refRng =>
                                          (if String.size rawTxt > 0 then
                                             let
                                               val () =
                                                 if not (IntMap.member (!sharedMasters, si)) then
                                                   if !sharedCount >= maxSharedMasters then
                                                     limitFail (SOME partLabel, "shared formula master count exceeds limit")
                                                   else sharedCount := !sharedCount + 1
                                                 else ()
                                             in
                                               (sharedMasters := IntMap.insert (!sharedMasters, si, (row, col, Formula.parse Formula.ExcelA1 rawTxt)))
                                               handle Formula.FormulaError _ => ()
                                             end
                                           else ();
                                           chargeBytes (String.size rawTxt);
                                           SOME {text = rawTxt, kind = FSharedMaster {si = si, refRange = refRng}})
                                      | NONE =>
                                          let
                                            val expanded =
                                              case IntMap.find (!sharedMasters, si) of
                                                SOME (mR, mC, mExpr) =>
                                                  Formula.toString Formula.ExcelA1 (Formula.shift {dRow = row - mR, dCol = col - mC} mExpr)
                                              | NONE =>
                                                  (if String.size rawTxt > 0 andalso !sharedCount < maxSharedMasters then
                                                     ((sharedMasters := IntMap.insert (!sharedMasters, si, (row, col, Formula.parse Formula.ExcelA1 rawTxt));
                                                       sharedCount := !sharedCount + 1)
                                                      handle Formula.FormulaError _ => ())
                                                   else ();
                                                   rawTxt)
                                            val () = chargeBytes (String.size expanded)
                                          in SOME {text = expanded, kind = FSharedRef si} end
                                    end
                                | "array" => (chargeBytes (String.size rawTxt); SOME {text = rawTxt, kind = FArray (Option.getOpt (anyAttr (fEl, "ref"), ""))})
                                | "dataTable" => (chargeBytes (String.size rawTxt); SOME {text = rawTxt, kind = FDataTable (Option.getOpt (anyAttr (fEl, "ref"), ""))})
                                | _ => (chargeBytes (String.size rawTxt); SOME {text = rawTxt, kind = FNormal})
                              end
                      in
                        cellsRev := {row = row, col = col, value = v, styleIdx = sIdx, formula = fOpt, raw = SOME cEl} :: !cellsRev
                      end) (findLocs (rowEl, "c"))
                  end) (findLocs (sd, "row"))
              end
      in List.rev (!cellsRev) end

  fun readCell (wb, sh, {row, col}) =
    if row < 0 orelse row >= maxExcelRow orelse col < 0 orelse col >= maxExcelCol then NONE
    else List.find (fn c => #row c = row andalso #col c = col) (readSheetCells (wb, sh))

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
      | CDate pl =>
          if OoxmlNumFmt.isDateFormat fmtCode then
            OoxmlNumFmt.formatNumber {dateSystem = #dateSys wb} cf (OoxmlNumFmt.dateTimeToSerial (#dateSys wb) pl)
          else CalendarFormat.toIsoPlain pl
    end

  fun mergedRanges (wb, sh) : string list =
    if #isChartsheet sh orelse not (Opc.hasPart (#pkg wb, #partName sh)) then []
    else
      let
        val partLabel = OpcUri.toString (#partName sh)
        val doc = Opc.readPartXml (#pkg wb, #partName sh)
      in
        case findLoc (#root doc, "mergeCells") of
          NONE => []
        | SOME mc =>
            let
              val mcs = findLocs (mc, "mergeCell")
              val () =
                if length mcs > maxMergeCells then
                  limitFail (SOME partLabel, "worksheet mergeCell count exceeds limit")
                else ()
            in List.mapPartial (fn m => anyAttr (m, "ref")) mcs end
      end

  fun sheetRelsByKind (wb : workbook, sh : sheet_info, kind : OoxmlNs.rel_kind) : OpcUri.part_name list =
    List.mapPartial (fn r =>
      case OoxmlNs.classifyRel (#relType r) of
        SOME (k, _) => if k = kind then Opc.resolveRelTarget (#pkg wb, SOME (#partName sh), r) else NONE
      | NONE => NONE) (Opc.partRelationships (#pkg wb, #partName sh))

  fun sheetTables (wb, sh) : table_def list =
    let
      val relParts = sheetRelsByKind (wb, sh, OoxmlNs.RelTable)
      val () =
        if length relParts > maxTables then
          limitFail (SOME (OpcUri.toString (#partName sh)), "worksheet table count exceeds limit")
        else ()
    in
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
              id = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 1, maxSafeInt)) (anyAttr (root, "id")), 1),
              name = Option.getOpt (anyAttr (root, "name"), ""),
              displayName = Option.getOpt (anyAttr (root, "displayName"), ""),
              refRange = Option.getOpt (anyAttr (root, "ref"), ""),
              columns = cols,
              totalsRowShown = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (root, "totalsRowShown")), false),
              styleName = Option.mapPartial (fn s => anyAttr (s, "name")) (findLoc (root, "tableStyleInfo"))
            }
          end) relParts
    end

  fun sheetComments (wb, sh) : comment_entry list =
    let
      val legacy =
        List.concat (List.map (fn pn =>
          if not (Opc.hasPart (#pkg wb, pn)) then []
          else
            let
              val partLabel = OpcUri.toString pn
              val root = #root (Opc.readPartXml (#pkg wb, pn))
              val authorEls =
                case findLoc (root, "authors") of
                  NONE => []
                | SOME al => findLocs (al, "author")
              val () =
                if length authorEls > maxAuthors then
                  limitFail (SOME partLabel, "comments author count exceeds limit")
                else ()
              val authors = Vector.fromList (List.map (fn a => OoxmlNs.decodeXstring (Xml.textContent a)) authorEls)
            in
              case findLoc (root, "commentList") of
                NONE => []
              | SOME cl =>
                  let
                    val cmEls = findLocs (cl, "comment")
                    val () =
                      if length cmEls > maxComments then
                        limitFail (SOME partLabel, "comments count exceeds limit")
                      else ()
                  in
                    List.map (fn cm =>
                      let
                        val aIdx = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, Vector.length authors - 1)) (anyAttr (cm, "authorId")), ~1)
                        val author = if aIdx >= 0 andalso aIdx < Vector.length authors then Vector.sub (authors, aIdx) else ""
                        val txt = case findLoc (cm, "text") of SOME t => extractSstText t | NONE => ""
                      in
                        {cellRef = Option.getOpt (anyAttr (cm, "ref"), ""), author = author, text = txt, isThreaded = false, parentId = NONE}
                      end) cmEls
                  end
            end) (sheetRelsByKind (wb, sh, OoxmlNs.RelComments)))
      val threaded =
        List.concat (List.map (fn pn =>
          if not (Opc.hasPart (#pkg wb, pn)) then []
          else
            let
              val partLabel = OpcUri.toString pn
              val root = #root (Opc.readPartXml (#pkg wb, pn))
              val tcEls = findLocs (root, "threadedComment")
              val () =
                if length tcEls > maxComments then
                  limitFail (SOME partLabel, "threaded comments count exceeds limit")
                else ()
            in
              List.map (fn tc => {
                cellRef = Option.getOpt (anyAttr (tc, "ref"), ""),
                author = Option.getOpt (anyAttr (tc, "personId"), ""),
                text = case findLoc (tc, "text") of SOME t => OoxmlNs.decodeXstring (Xml.textContent t) | NONE => "",
                isThreaded = true,
                parentId = anyAttr (tc, "parentId")
              }) tcEls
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

  (* ---- Workbook-wide formula evaluation with cycle, depth, and step guards ---- *)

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

  fun makeEvaluator (wb : workbook) : string * {row : int, col : int} -> Formula.value =
    let
      (* Index sheets 0..K-1 for O(log N) IntMap grid/value caches and localSheetId resolution *)
      val sheetLookup : (int * sheet_info) StringMap.map =
        let
          fun lp ([], _, m) = m
            | lp (si :: rest, idx, m) = lp (rest, idx + 1, StringMap.insert (m, Ascii.toLower (#name si), (idx, si)))
        in lp (#sheetList wb, 0, StringMap.empty) end

      (* Pre-index workbook-scoped & sheet-scoped defined names with lazy AST cache *)
      val (wbNames, sheetNames) =
        List.foldl (fn (dn : defined_name, (wbm, shm)) =>
          let
            val k = Ascii.toLower (#name dn)
            val entry = (#formula dn, ref (NONE : Formula.expr option option))
          in
            case #localSheetId dn of
              NONE => (StringMap.insert (wbm, k, entry), shm)
            | SOME sid =>
                let
                  val sub = Option.getOpt (IntMap.find (shm, sid), StringMap.empty)
                in (wbm, IntMap.insert (shm, sid, StringMap.insert (sub, k, entry))) end
          end) (StringMap.empty, IntMap.empty) (#defNames wb)

      fun resolveDefName (curShIdx : int) (sheetOpt : string option, nm : string) : Formula.expr option =
        let
          val lowNm = Ascii.toLower nm
          val targetIdxOpt =
            case sheetOpt of
              SOME s => Option.map #1 (StringMap.find (sheetLookup, Ascii.toLower s))
            | NONE => SOME curShIdx
          val localHit =
            case targetIdxOpt of
              SOME sid => Option.mapPartial (fn m => StringMap.find (m, lowNm)) (IntMap.find (sheetNames, sid))
            | NONE => NONE
          val hit =
            case localHit of
              SOME e => SOME e
            | NONE => if isSome sheetOpt then NONE else StringMap.find (wbNames, lowNm)
        in
          case hit of
            NONE => NONE
          | SOME (fTxt, astRef) =>
              (case !astRef of
                 SOME cached => cached
               | NONE =>
                   let
                     val parsed =
                       if String.size fTxt > maxFormulaLen then NONE
                       else ((SOME (Formula.parse Formula.ExcelA1 fTxt)) handle Formula.FormulaError _ => NONE)
                   in astRef := SOME parsed; parsed end)
        end

      val gridCache = ref (IntMap.empty : cell IntMap.map IntMap.map IntMap.map)
      val valCache = ref (IntMap.empty : Formula.value IntMap.map IntMap.map IntMap.map)
      val evalCount = ref 0

      fun lookupCell (g : cell IntMap.map IntMap.map, r : int, c : int) : cell option =
        case IntMap.find (g, r) of
          NONE => NONE
        | SOME rm => IntMap.find (rm, c)

      fun lookupVal (shIdx : int, r : int, c : int) : Formula.value option =
        case IntMap.find (!valCache, shIdx) of
          NONE => NONE
        | SOME sm =>
            (case IntMap.find (sm, r) of
               NONE => NONE
             | SOME rm => IntMap.find (rm, c))

      fun storeVal (shIdx : int, r : int, c : int, v : Formula.value) : unit =
        let
          val sm = Option.getOpt (IntMap.find (!valCache, shIdx), IntMap.empty)
          val rm = Option.getOpt (IntMap.find (sm, r), IntMap.empty)
          val sm' = IntMap.insert (sm, r, IntMap.insert (rm, c, v))
        in valCache := IntMap.insert (!valCache, shIdx, sm') end

      fun sheetGrid (shIdx : int, si : sheet_info) : cell IntMap.map IntMap.map =
        case IntMap.find (!gridCache, shIdx) of
          SOME g => g
        | NONE =>
            let
              val g =
                List.foldl (fn (c : cell, m) =>
                  let val rm = Option.getOpt (IntMap.find (m, #row c), IntMap.empty)
                  in IntMap.insert (m, #row c, IntMap.insert (rm, #col c, c)) end)
                  IntMap.empty (readSheetCells (wb, si))
            in gridCache := IntMap.insert (!gridCache, shIdx, g); g end

      fun visitKey (shIdx : int, r : int, c : int) : string =
        fmtIntA shIdx ^ ":" ^ fmtIntA r ^ ":" ^ fmtIntA c

      fun evalRec (visiting : StringSet.set, depth : int, tainted : bool ref) (sh : string, r : int, c : int) : Formula.value =
        if r < 0 orelse r >= maxExcelRow orelse c < 0 orelse c >= maxExcelCol then
          Formula.VErr Formula.ErrRef
        else
          case StringMap.find (sheetLookup, Ascii.toLower sh) of
            NONE => Formula.VErr Formula.ErrRef
          | SOME (shIdx, si) =>
              let val g = sheetGrid (shIdx, si)
              in
                case lookupCell (g, r, c) of
                  NONE => Formula.VEmpty
                | SOME cell =>
                    (case #formula cell of
                       NONE => cellValToFormula (#dateSys wb) (#value cell)
                     | SOME {text, ...} =>
                         (case lookupVal (shIdx, r, c) of
                            SOME v => v
                          | NONE =>
                              let val vk = visitKey (shIdx, r, c)
                              in
                                if StringSet.member (visiting, vk) then
                                  (tainted := true; Formula.VErr Formula.ErrRef)
                                else if depth >= maxFormulaEvalDepth then
                                  (tainted := true; Formula.VErr Formula.ErrRef)
                                else if !evalCount >= maxTotalCellEvals then
                                  (tainted := true; Formula.VErr Formula.ErrNum)
                                else if String.size text > maxFormulaLen then
                                  Formula.VErr Formula.ErrValue
                                else
                                  let
                                    val () = evalCount := !evalCount + 1
                                    val visiting' = StringSet.add (visiting, vk)
                                    val childTainted = ref false
                                    val env : Formula.eval_env = {
                                      currentSheet = #name si,
                                      currentCell = {row = r, col = c},
                                      dateEpoch = dateSysToEpoch (#dateSys wb),
                                      resolveCell = evalRec (visiting', depth + 1, childTainted),
                                      resolveName = resolveDefName shIdx,
                                      resolveStructRef = fn _ => NONE
                                    }
                                    val v =
                                      (Formula.eval env (Formula.parse Formula.ExcelA1 text))
                                      handle Formula.FormulaError _ => cellValToFormula (#dateSys wb) (#value cell)
                                  in
                                    if !childTainted then tainted := true
                                    else storeVal (shIdx, r, c, v);
                                    v
                                  end
                              end))
              end
    in
      fn (sheetName, {row, col}) =>
        let val t = ref false
        in evalRec (StringSet.empty, 0, t) (sheetName, row, col) end
    end

  fun evaluateCell (wb : workbook, sheetName : string, pos : {row : int, col : int}) : Formula.value =
    makeEvaluator wb (sheetName, pos)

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
    dirty : bool ref,
    pendingCells : (Xml.element option) IntMap.map IntMap.map ref,
    commentsDoc : (OpcUri.part_name * Xml.document * bool) option ref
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
    nextSheetFileNum : int ref,
    sstPart : OpcUri.part_name,
    origSstRoot : Xml.element option,
    origSstCountAttr : int,
    newSstRev : string list ref,      (* append-only to keep existing indices 100% stable! *)
    sstCount : int ref,
    sstMap : int StringMap.map ref,
    sstDirty : bool ref,
    sstRelAdded : bool ref,
    stylesPart : OpcUri.part_name,
    stylesDoc : Xml.document ref,
    stylesCount : int ref,
    fontCount : int ref,
    fillCount : int ref,
    nextNumFmtId : int ref,
    stylesDirty : bool ref,
    stylesRelAdded : bool ref,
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

  fun countElemChildren (nodes : Xml.node list, loc : string) : int =
    List.foldl (fn (n, acc) =>
      case n of
        Xml.Element e => if #localName (#name e) = loc then acc + 1 else acc
      | _ => acc) 0 nodes

  fun setCountAttr (attrs : Xml.attribute list, cnt : int) : Xml.attribute list =
    let
      val cAttr : Xml.attribute = {name = XmlBuild.uname "count", value = fmtIntA cnt, attrType = XmlDtd.CData, specified = true}
      fun go [] = [cAttr]
        | go (a :: rest) =
            if not (isSome (#uri (#name a))) andalso #localName (#name a) = "count" then cAttr :: rest
            else a :: go rest
    in go attrs end

  fun insertInXsdOrder (beforeSet : string list, newNode : Xml.node, nodes : Xml.node list) : Xml.node list =
    let
      fun isBefore loc = List.exists (fn x => x = loc) beforeSet
      fun go [] = [newNode]
        | go (n :: rest) =
            (case n of
               Xml.Element e =>
                 if isBefore (#localName (#name e)) then n :: go rest
                 else newNode :: n :: rest
             | _ => n :: go rest)
    in go nodes end

  fun createEditor {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system} : editor =
    let
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsRel)}
      val wbPart = OpcUri.parse "/xl/workbook.xml"
      val stylesPart = OpcUri.parse "/xl/styles.xml"
      val sstPart = OpcUri.parse "/xl/sharedStrings.xml"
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
        sheetsRef = ref [], nextSheetId = ref 1, nextSheetFileNum = ref 1,
        sstPart = sstPart, origSstRoot = NONE, origSstCountAttr = 0, newSstRev = ref [],
        sstCount = ref 0, sstMap = ref StringMap.empty, sstDirty = ref false, sstRelAdded = ref false,
        stylesPart = stylesPart, stylesDoc = ref (defaultStylesXml conformance),
        stylesCount = ref 1, fontCount = ref 1, fillCount = ref 2, nextNumFmtId = ref 164,
        stylesDirty = ref true, stylesRelAdded = ref true,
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
          dirty = ref false,
          pendingCells = ref IntMap.empty,
          commentsDoc = ref NONE
        }) (#sheetList wb)
      val maxSid = List.foldl (fn (s, m) => Int.max (#sheetId s, m)) 0 (#sheetList wb)
      val sstLen = Vector.length (#sst wb)
      val (sstPart, sstRelExists, origSstRoot, origSstCountAttr) =
        case findRelPart (pkg, SOME (#wbPart wb), OoxmlNs.RelSharedStrings) of
          SOME spn =>
            if Opc.hasPart (pkg, spn) then
              let
                val sdoc = Opc.readPartXml (pkg, spn)
                val r = #root sdoc
                val sis = findLocs (r, "si")
                val cntAttr = Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSafeInt)) (anyAttr (r, "count")), length sis)
              in (spn, true, SOME r, cntAttr) end
            else (spn, true, NONE, 0)
        | NONE =>
            (OpcUri.resolveTarget {sourcePart = SOME (#wbPart wb), target = "sharedStrings.xml"}, false, NONE, 0)
      val sstMap =
        let fun lp (i, m) = if i >= sstLen then m else lp (i + 1, StringMap.insert (m, Vector.sub (#sst wb, i), i))
        in lp (0, StringMap.empty) end
      val (stylesPart, stylesRelExists, stDoc) =
        case findRelPart (pkg, SOME (#wbPart wb), OoxmlNs.RelStyles) of
          SOME spn =>
            if Opc.hasPart (pkg, spn) then (spn, true, Opc.readPartXml (pkg, spn))
            else (spn, true, defaultStylesXml (#conf wb))
        | NONE =>
            (OpcUri.resolveTarget {sourcePart = SOME (#wbPart wb), target = "styles.xml"}, false, defaultStylesXml (#conf wb))
      val stRoot = #root stDoc
      val fontCnt = case findLoc (stRoot, "fonts") of SOME fs => length (findLocs (fs, "font")) | NONE => 0
      val fillCnt = case findLoc (stRoot, "fills") of SOME fs => length (findLocs (fs, "fill")) | NONE => 0
      val xfCnt = case findLoc (stRoot, "cellXfs") of SOME cx => length (findLocs (cx, "xf")) | NONE => 0
      val maxCustomNf =
        case findLoc (stRoot, "numFmts") of
          NONE => 163
        | SOME nfs =>
            List.foldl (fn (nf, m) =>
              case Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSafeInt)) (anyAttr (nf, "numFmtId")) of
                SOME id => Int.max (id, m)
              | NONE => m) 163 (findLocs (nfs, "numFmt"))
    in
      {
        opcEd = opcEd, ownsOpc = owns, basePkg = SOME pkg, conf = #conf wb, dateSys = #dateSys wb,
        wbPart = #wbPart wb, wbCt = wbCt, wbDoc = ref wbDoc, wbDirty = ref false,
        sheetsRef = ref shEdits, nextSheetId = ref (maxSid + 1), nextSheetFileNum = ref (maxSid + 1),
        sstPart = sstPart, origSstRoot = origSstRoot, origSstCountAttr = origSstCountAttr,
        newSstRev = ref [], sstCount = ref sstLen, sstMap = ref sstMap, sstDirty = ref false,
        sstRelAdded = ref sstRelExists,
        stylesPart = stylesPart, stylesDoc = ref stDoc,
        stylesCount = ref xfCnt, fontCount = ref fontCnt, fillCount = ref fillCnt,
        nextNumFmtId = ref (Int.max (164, maxCustomNf + 1)),
        stylesDirty = ref false, stylesRelAdded = ref stylesRelExists,
        dropCalcChain = ref false
      }
    end

  fun editWorkbook wb = editFromWb (wb, false)

  fun editBytes data =
    let val wb = openBytes data
    in editFromWb (wb, true) handle ex => (close wb; raise ex) end

  fun editFile path =
    let val wb = openFile path
    in editFromWb (wb, true) handle ex => (close wb; raise ex) end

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
          val () = #newSstRev ed := txt :: !(#newSstRev ed)
          val () = #sstMap ed := StringMap.insert (!(#sstMap ed), txt, idx)
          val () = #sstDirty ed := true
        in idx end

  fun findSheetEdit (ed : editor, name : string) : sheet_edit =
    case List.find (fn se => Ascii.eqIgnoreCase (#name (#info se), name)) (!(#sheetsRef ed)) of
      SOME se => se
    | NONE => raise Fail ("OoxmlXlsx: worksheet '" ^ name ^ "' not found")

  fun sheetPartInUse (ed : editor, pn : OpcUri.part_name) : bool =
    List.exists (fn se => OpcUri.equal (#partName (#info se), pn)) (!(#sheetsRef ed))
    orelse (case #basePkg ed of SOME pkg => Opc.hasPart (pkg, pn) | NONE => false)

  fun allocWorksheetPart (ed : editor) : OpcUri.part_name * string =
    let
      fun lp n =
        let
          val target = "worksheets/sheet" ^ fmtIntA n ^ ".xml"
          val pn = OpcUri.resolveTarget {sourcePart = SOME (#wbPart ed), target = target}
        in
          if sheetPartInUse (ed, pn) then lp (n + 1)
          else (#nextSheetFileNum ed := n + 1; (pn, OpcUri.relativeTarget {sourcePart = SOME (#wbPart ed), targetPart = pn}))
        end
    in lp (!(#nextSheetFileNum ed)) end

  fun addSheet (ed : editor) (name : string) =
    let
      val () = validateSheetName name
      val () =
        if List.exists (fn se => Ascii.eqIgnoreCase (#name (#info se), name)) (!(#sheetsRef ed)) then
          raise Fail ("OoxmlXlsx: duplicate worksheet name '" ^ name ^ "'")
        else ()
      val sid = !(#nextSheetId ed)
      val () = #nextSheetId ed := sid + 1
      val (pn, relTarget) = allocWorksheetPart ed
      val rId = Opc.addPartRel (#opcEd ed) (#wbPart ed, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelWorksheet), target = relTarget, targetMode = Opc.Internal
      })
      val info : sheet_info = {name = name, sheetId = sid, relId = rId, partName = pn, state = Visible, isChartsheet = false}
      val se : sheet_edit = {
        info = info, doc = ref (emptySheetXml (#conf ed)), dirty = ref true,
        pendingCells = ref IntMap.empty, commentsDoc = ref NONE
      }
      val () = #sheetsRef ed := !(#sheetsRef ed) @ [se]
      val doc = !(#wbDoc ed)
      val root = #root doc
      val s = XmlBuild.ns {prefix = #prefix (#name root), uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}
      val shNode = #node s "sheet" [XmlBuild.attr ("name", name), XmlBuild.attr ("sheetId", fmtIntA sid), #attr r ("id", rId)] []
      val chs =
        if isSome (findLoc (root, "sheets")) then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "sheets" then
                  Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = #children e @ [shNode]}
                else n
            | _ => n) (#children root)
        else
          insertInXsdOrder (["fileVersion", "fileSharing", "workbookPr", "workbookProtection", "bookViews"],
                            #node s "sheets" [] [shNode], #children root)
      val rootNss =
        if List.exists (fn ns => #prefix ns = SOME "r") (#namespaces root) then #namespaces root
        else #namespaces root @ [{prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}]
      val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = rootNss, attributes = #attributes root, children = chs}
      val () = #wbDirty ed := true
    in () end

  fun renameSheet (ed : editor) {from, to} =
    let
      val targetSe = findSheetEdit (ed, from)
      val () = validateSheetName to
      val () =
        if List.exists (fn se => #sheetId (#info se) <> #sheetId (#info targetSe)
                                 andalso Ascii.eqIgnoreCase (#name (#info se), to)) (!(#sheetsRef ed)) then
          raise Fail ("OoxmlXlsx: duplicate worksheet name '" ^ to ^ "'")
        else ()
      val () =
        #sheetsRef ed := List.map (fn se =>
          if #sheetId (#info se) = #sheetId (#info targetSe) then
            let val i = #info se
            in {info = {name = to, sheetId = #sheetId i, relId = #relId i, partName = #partName i, state = #state i, isChartsheet = #isChartsheet i},
                doc = #doc se, dirty = #dirty se, pendingCells = #pendingCells se, commentsDoc = #commentsDoc se} end
          else se) (!(#sheetsRef ed))
      val doc = !(#wbDoc ed)
      val root = #root doc
      val targetRelId = #relId (#info targetSe)
      fun updSh n =
        case n of
          Xml.Element e =>
            if #localName (#name e) = "sheet" andalso relIdAttr e = SOME targetRelId then
              Xml.Element {
                name = #name e, namespaces = #namespaces e, children = #children e,
                attributes = List.map (fn a => if not (isSome (#uri (#name a))) andalso #localName (#name a) = "name"
                                               then {name = #name a, value = to, attrType = #attrType a, specified = true} else a) (#attributes e)
              }
            else Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = List.map updSh (#children e)}
        | other => other
      val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = List.map updSh (#children root)}
      val () = #wbDirty ed := true
      val () = #dropCalcChain ed := true
    in () end

  fun removeSheet (ed : editor) (name : string) : bool =
    case List.find (fn se => Ascii.eqIgnoreCase (#name (#info se), name)) (!(#sheetsRef ed)) of
      NONE => false
    | SOME targetSe =>
        let
          val () = #sheetsRef ed := List.filter (fn se => #sheetId (#info se) <> #sheetId (#info targetSe)) (!(#sheetsRef ed))
          val () = ignore (Opc.removePart (#opcEd ed) (#partName (#info targetSe)))
          val () = ignore (Opc.removePartRel (#opcEd ed) (#wbPart ed, #relId (#info targetSe)))
          val doc = !(#wbDoc ed)
          val root = #root doc
          val targetRelId = #relId (#info targetSe)
          fun filterSh n =
            case n of
              Xml.Element e =>
                if #localName (#name e) = "sheets" then
                  Xml.Element {
                    name = #name e, namespaces = #namespaces e, attributes = #attributes e,
                    children = List.filter (fn Xml.Element c => relIdAttr c <> SOME targetRelId | _ => true) (#children e)
                  }
                else n
            | other => other
          val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = List.map filterSh (#children root)}
          val () = #wbDirty ed := true
          val () = #dropCalcChain ed := true
        in true end

  fun buildCellElem (ed : editor, prefixOpt : string option, row : int, col : int, v : cell_value,
                     formulaSpecOpt : (string * formula_kind) option, styleIdx : int option) : Xml.element =
    let
      val () = validateCellPos (row, col)
      val () =
        case styleIdx of
          SOME i => if i < 0 then raise Fail ("OoxmlXlsx: negative styleIdx " ^ fmtIntA i) else ()
        | NONE => ()
      val s = XmlBuild.ns {prefix = prefixOpt, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val a1 = Formula.formatA1 {row = row, col = col, rowAbs = false, colAbs = false}
      val styleAttr = case styleIdx of SOME i => [XmlBuild.attr ("s", fmtIntA i)] | NONE => []
      val fNodes =
        case formulaSpecOpt of
          NONE => []
        | SOME (rawF, kind) =>
            let
              val cleanF = stripLeadingEq rawF
              val fAttrs =
                case kind of
                  FArray refRng =>
                    XmlBuild.attr ("t", "array")
                    :: (if String.size refRng > 0 then [XmlBuild.attr ("ref", refRng)] else [])
                | _ => []
            in [#node s "f" fAttrs (if String.size cleanF > 0 then [XmlBuild.txt cleanF] else [])] end
      val (tAttr, vNodes) =
        case v of
          CEmpty => ([], [])
        | CNumber r => ([], [#node s "v" [] [XmlBuild.txt (fmtRealA r)]])
        | CString str =>
            (case formulaSpecOpt of
               SOME _ =>
                 let
                   val enc = OoxmlNs.encodeXstring str
                   val spAttr = if needsXmlSpace enc then [XmlBuild.xmlSpace true] else []
                 in ([XmlBuild.attr ("t", "str")], [#node s "v" spAttr (if String.size enc > 0 then [XmlBuild.txt enc] else [])]) end
             | NONE =>
                 let val idx = internSst (ed, str)
                 in ([XmlBuild.attr ("t", "s")], [#node s "v" [] [XmlBuild.txt (fmtIntA idx)]]) end)
        | CBool b => ([XmlBuild.attr ("t", "b")], [#node s "v" [] [XmlBuild.txt (if b then "1" else "0")]])
        | CError e => ([XmlBuild.attr ("t", "e")], [#node s "v" [] [XmlBuild.txt (Formula.errorToString e)]])
        | CDate pl =>
            (case #conf ed of
               OoxmlNs.Strict => ([XmlBuild.attr ("t", "d")], [#node s "v" [] [XmlBuild.txt (CalendarFormat.toIsoPlain pl)]])
             | OoxmlNs.Transitional => ([], [#node s "v" [] [XmlBuild.txt (fmtRealA (OoxmlNumFmt.dateTimeToSerial (#dateSys ed) pl))]]))
    in
      #el s "c" (XmlBuild.attr ("r", a1) :: styleAttr @ tAttr) (fNodes @ vNodes)
    end

  fun queueCellMutation (ed : editor, sheetName : string, row : int, col : int,
                         mkCellOpt : (string option -> Xml.element) option) : unit =
    let
      val () = validateCellPos (row, col)
      val se = findSheetEdit (ed, sheetName)
      val prefOpt = #prefix (#name (#root (!(#doc se))))
      val cellOpt = Option.map (fn f => f prefOpt) mkCellOpt
      val curRows = !(#pendingCells se)
      val curCols = Option.getOpt (IntMap.find (curRows, row), IntMap.empty)
      val () = #pendingCells se := IntMap.insert (curRows, row, IntMap.insert (curCols, col, cellOpt))
      val () = #dirty se := true
      val () = #dropCalcChain ed := true
    in () end

  fun materializeSheet (conf : OoxmlNs.conformance, se : sheet_edit) : unit =
    if IntMap.isEmpty (!(#pendingCells se)) then ()
    else
      let
        val pendingRows = !(#pendingCells se)
        val doc = !(#doc se)
        val root = #root doc
        val prefOpt = #prefix (#name root)
        val s = XmlBuild.ns {prefix = prefOpt, uri = OoxmlNs.nsUri (conf, OoxmlNs.NsSml)}

        fun mkNewRowNode (rowIdx : int, colMap : Xml.element option IntMap.map) : Xml.node option =
          let
            val elems =
              List.mapPartial (fn (_, opt) => Option.map Xml.Element opt) (IntMap.toList colMap)
          in
            if null elems then NONE
            else SOME (#node s "row" [XmlBuild.attr ("r", fmtIntA (rowIdx + 1))] elems)
          end

        fun ensureAttr (el : Xml.element, attrName : string, attrVal : string) : Xml.element =
          if isSome (anyAttr (el, attrName)) then el
          else
            {
              name = #name el, namespaces = #namespaces el, children = #children el,
              attributes = {name = XmlBuild.uname attrName, value = attrVal, attrType = XmlDtd.CData, specified = true} :: #attributes el
            }

        fun mergeRowCells (rowIdx : int, existingNodes : Xml.node list, colMap : Xml.element option IntMap.map) : Xml.node list =
          let
            val autoCol = ref 0
            val prevCol = ref ~1
            val sorted = ref true
            val taggedRev = ref ([] : (int option * Xml.node) list)
            val () =
              List.app (fn n =>
                case n of
                  Xml.Element ce =>
                    if #localName (#name ce) = "c" then
                      let
                        val cc =
                          case Option.mapPartial Formula.parseA1 (anyAttr (ce, "r")) of
                            SOME cr => (autoCol := #col cr + 1; #col cr)
                          | NONE => let val c = !autoCol in autoCol := c + 1; c end
                        val () = if cc <= !prevCol then sorted := false else prevCol := cc
                        val a1 = Formula.formatA1 {row = rowIdx, col = cc, rowAbs = false, colAbs = false}
                        val stamped = Xml.Element (ensureAttr (ce, "r", a1))
                      in taggedRev := (SOME cc, stamped) :: !taggedRev end
                    else taggedRev := (NONE, n) :: !taggedRev
                | _ => taggedRev := (NONE, n) :: !taggedRev) existingNodes
            val tagged = List.rev (!taggedRev)
          in
            if !sorted then
              let
                fun merge ([], [], accRev) = List.rev accRev
                  | merge ([], (_, opt) :: ps, accRev) =
                      merge ([], ps, case opt of SOME nc => Xml.Element nc :: accRev | NONE => accRev)
                  | merge ((_, n) :: es, [], accRev) = merge (es, [], n :: accRev)
                  | merge ((NONE, n) :: es, ps, accRev) = merge (es, ps, n :: accRev)
                  | merge ((SOME ec, n) :: es, (pc, opt) :: ps, accRev) =
                      if pc < ec then
                        merge ((SOME ec, n) :: es, ps, case opt of SOME nc => Xml.Element nc :: accRev | NONE => accRev)
                      else if pc = ec then
                        merge (es, ps, case opt of SOME nc => Xml.Element nc :: accRev | NONE => accRev)
                      else
                        merge (es, (pc, opt) :: ps, n :: accRev)
              in merge (tagged, IntMap.toList colMap, []) end
            else
              let
                val rem = ref colMap
                val outRev = ref ([] : Xml.node list)
                val () =
                  List.app (fn (cOpt, n) =>
                    case cOpt of
                      NONE => outRev := n :: !outRev
                    | SOME ec =>
                        (case IntMap.find (!rem, ec) of
                           NONE => outRev := n :: !outRev
                         | SOME opt =>
                             (rem := IntMap.remove (!rem, ec);
                              case opt of SOME nc => outRev := Xml.Element nc :: !outRev | NONE => ()))) tagged
                val () =
                  List.app (fn (_, opt) =>
                    case opt of SOME nc => outRev := Xml.Element nc :: !outRev | NONE => ()) (IntMap.toList (!rem))
              in List.rev (!outRev) end
          end

        fun mergeSheetRows (existingRows : Xml.node list) : Xml.node list =
          let
            val autoRow = ref 0
            val prevRow = ref ~1
            val sorted = ref true
            val taggedRev = ref ([] : (int option * Xml.node) list)
            val () =
              List.app (fn n =>
                case n of
                  Xml.Element re =>
                    if #localName (#name re) = "row" then
                      let
                        val rr =
                          case Option.mapPartial (fn str => parseUnsignedBounded (str, 1, maxExcelRow)) (anyAttr (re, "r")) of
                            SOME r1 => (autoRow := r1; r1 - 1)
                          | NONE => let val r = !autoRow in autoRow := r + 1; r end
                        val () = if rr <= !prevRow then sorted := false else prevRow := rr
                        val stamped = Xml.Element (ensureAttr (re, "r", fmtIntA (rr + 1)))
                      in taggedRev := (SOME rr, stamped) :: !taggedRev end
                    else taggedRev := (NONE, n) :: !taggedRev
                | _ => taggedRev := (NONE, n) :: !taggedRev) existingRows
            val tagged = List.rev (!taggedRev)
            fun updateExistingRow (rr : int, n : Xml.node, colMap : Xml.element option IntMap.map) : Xml.node =
              case n of
                Xml.Element re =>
                  Xml.Element {
                    name = #name re, namespaces = #namespaces re, attributes = #attributes re,
                    children = mergeRowCells (rr, #children re, colMap)
                  }
              | other => other
          in
            if !sorted then
              let
                fun merge ([], [], accRev) = List.rev accRev
                  | merge ([], (pr, cm) :: ps, accRev) =
                      merge ([], ps, case mkNewRowNode (pr, cm) of SOME rn => rn :: accRev | NONE => accRev)
                  | merge ((_, n) :: es, [], accRev) = merge (es, [], n :: accRev)
                  | merge ((NONE, n) :: es, ps, accRev) = merge (es, ps, n :: accRev)
                  | merge ((SOME er, n) :: es, (pr, cm) :: ps, accRev) =
                      if pr < er then
                        merge ((SOME er, n) :: es, ps, case mkNewRowNode (pr, cm) of SOME rn => rn :: accRev | NONE => accRev)
                      else if pr = er then
                        merge (es, ps, updateExistingRow (er, n, cm) :: accRev)
                      else
                        merge (es, (pr, cm) :: ps, n :: accRev)
              in merge (tagged, IntMap.toList pendingRows, []) end
            else
              let
                val rem = ref pendingRows
                val outRev = ref ([] : Xml.node list)
                val () =
                  List.app (fn (rOpt, n) =>
                    case rOpt of
                      NONE => outRev := n :: !outRev
                    | SOME er =>
                        (case IntMap.find (!rem, er) of
                           NONE => outRev := n :: !outRev
                         | SOME cm =>
                             (rem := IntMap.remove (!rem, er);
                              outRev := updateExistingRow (er, n, cm) :: !outRev))) tagged
                val () =
                  List.app (fn (pr, cm) =>
                    case mkNewRowNode (pr, cm) of SOME rn => outRev := rn :: !outRev | NONE => ()) (IntMap.toList (!rem))
              in List.rev (!outRev) end
          end

        val hasSd = isSome (findLoc (root, "sheetData"))
        val newChs =
          if hasSd then
            List.map (fn n =>
              case n of
                Xml.Element e =>
                  if #localName (#name e) = "sheetData" then
                    Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = mergeSheetRows (#children e)}
                  else n
              | _ => n) (#children root)
          else
            insertInXsdOrder (["sheetPr", "dimension", "sheetViews", "sheetFormatPr", "cols"],
                              #node s "sheetData" [] (mergeSheetRows []), #children root)
        (* Drop stale <dimension> so Excel computes exact bounds *)
        val cleanedChs = List.filter (fn Xml.Element e => #localName (#name e) <> "dimension" | _ => true) newChs
        val () = #doc se := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = cleanedChs}
        val () = #pendingCells se := IntMap.empty
      in () end

  fun setCell ed {sheet, row, col, value, styleIdx} =
    queueCellMutation (ed, sheet, row, col, SOME (fn pref => buildCellElem (ed, pref, row, col, value, NONE, styleIdx)))

  fun setFormulaWithKind (ed : editor, sheet : string, row : int, col : int, formula : string,
                          kind : formula_kind, cachedValue : cell_value option, styleIdx : int option) =
    queueCellMutation (ed, sheet, row, col,
                       SOME (fn pref => buildCellElem (ed, pref, row, col, Option.getOpt (cachedValue, CEmpty), SOME (formula, kind), styleIdx)))

  fun setFormula ed {sheet, row, col, formula, cachedValue, styleIdx} =
    setFormulaWithKind (ed, sheet, row, col, formula, FNormal, cachedValue, styleIdx)

  fun clearCell ed {sheet, row, col} =
    queueCellMutation (ed, sheet, row, col, NONE)

  val preMergeCellsOrder = [
    "sheetPr", "dimension", "sheetViews", "sheetFormatPr", "cols", "sheetData",
    "sheetCalcPr", "sheetProtection", "protectedRanges", "scenarios", "autoFilter",
    "sortState", "dataConsolidate", "customSheetViews"
  ]

  fun mergeCells ed {sheet, refRange} =
    let
      val cleanRef = validateMergeRange refRange
      val se = findSheetEdit (ed, sheet)
      val doc = !(#doc se)
      val root = #root doc
      val s = XmlBuild.ns {prefix = #prefix (#name root), uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val mNode = #node s "mergeCell" [XmlBuild.attr ("ref", cleanRef)] []
      val hasMc = isSome (findLoc (root, "mergeCells"))
      val chs =
        if hasMc then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "mergeCells" then
                  let
                    val already =
                      List.exists (fn Xml.Element c =>
                        #localName (#name c) = "mergeCell"
                        andalso (case anyAttr (c, "ref") of SOME r => Ascii.eqIgnoreCase (r, cleanRef) | NONE => false)
                        | _ => false) (#children e)
                    val kids = if already then #children e else #children e @ [mNode]
                    val cnt = countElemChildren (kids, "mergeCell")
                  in Xml.Element {name = #name e, namespaces = #namespaces e,
                                  attributes = setCountAttr (#attributes e, cnt),
                                  children = kids} end
                else n
            | _ => n) (#children root)
        else
          insertInXsdOrder (preMergeCellsOrder, #node s "mergeCells" [XmlBuild.attr ("count", "1")] [mNode], #children root)
      val () = #doc se := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}
      val () = #dirty se := true
    in () end

  val preDefinedNamesOrder = [
    "fileVersion", "fileSharing", "workbookPr", "workbookProtection",
    "bookViews", "sheets", "functionGroups", "externalReferences"
  ]

  fun setDefinedName ed ({name, formula, localSheetId, hidden} : defined_name) =
    let
      val () = if String.size name = 0 then raise Fail "OoxmlXlsx: definedName cannot be empty" else ()
      val () =
        case localSheetId of
          SOME i => if i < 0 then raise Fail ("OoxmlXlsx: negative localSheetId " ^ fmtIntA i) else ()
        | NONE => ()
      val doc = !(#wbDoc ed)
      val root = #root doc
      val s = XmlBuild.ns {prefix = #prefix (#name root), uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val cleanF = stripLeadingEq formula
      val attrs =
        XmlBuild.attr ("name", name)
        :: (case localSheetId of SOME i => [XmlBuild.attr ("localSheetId", fmtIntA i)] | NONE => [])
        @ (if hidden then [XmlBuild.attr ("hidden", OoxmlUnit.formatOnOff (#conf ed) true)] else [])
      val dnNode = #node s "definedName" attrs (if String.size cleanF > 0 then [XmlBuild.txt cleanF] else [])
      fun sameScope c =
        case anyAttr (c, "name") of
          SOME nm =>
            Ascii.eqIgnoreCase (nm, name)
            andalso Option.mapPartial (fn str => parseUnsignedBounded (str, 0, maxSheets)) (anyAttr (c, "localSheetId")) = localSheetId
        | NONE => false
      val hasDns = isSome (findLoc (root, "definedNames"))
      val chs =
        if hasDns then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "definedNames" then
                  let val filtered = List.filter (fn Xml.Element c => not (sameScope c) | _ => true) (#children e)
                  in Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = filtered @ [dnNode]} end
                else n
            | _ => n) (#children root)
        else
          insertInXsdOrder (preDefinedNamesOrder, #node s "definedNames" [] [dnNode], #children root)
      val () = #wbDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}
      val () = #wbDirty ed := true
      val () = #dropCalcChain ed := true
    in () end

  fun buildSmlColorNode (s : {decl : XmlBuild.attr_item, qname : string -> XmlName.qname,
                              el : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.element,
                              node : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.node,
                              attr : string * string -> XmlBuild.attr_item},
                         elemName : string, spec : OoxmlColor.color_spec) : Xml.node =
    let
      fun normArgb hex =
        let val h = Ascii.toUpper (Ascii.trim hex)
        in if String.size h = 6 then "FF" ^ h else h end
      fun slotToThemeIdx sl =
        case sl of
          OoxmlColor.Lt1 => 0 | OoxmlColor.Bg1 => 0
        | OoxmlColor.Dk1 => 1 | OoxmlColor.Tx1 => 1
        | OoxmlColor.Lt2 => 2 | OoxmlColor.Bg2 => 2
        | OoxmlColor.Dk2 => 3 | OoxmlColor.Tx2 => 3
        | OoxmlColor.Accent1 => 4 | OoxmlColor.Accent2 => 5 | OoxmlColor.Accent3 => 6
        | OoxmlColor.Accent4 => 7 | OoxmlColor.Accent5 => 8 | OoxmlColor.Accent6 => 9
        | OoxmlColor.Hlink => 10 | OoxmlColor.FolHlink => 11 | OoxmlColor.PhClr => 1
      fun tintAttrFromTransforms trs =
        case trs of
          [OoxmlColor.LumMod k] =>
            if Real.isFinite k andalso k >= 0.0 andalso k < 1.0 then [XmlBuild.attr ("tint", fmtRealA (k - 1.0))] else []
        | [OoxmlColor.LumMod _, OoxmlColor.LumOff t] =>
            if Real.isFinite t andalso t > 0.0 andalso t <= 1.0 then [XmlBuild.attr ("tint", fmtRealA t)] else []
        | _ => []
    in
      case spec of
        OoxmlColor.Srgb (hex, trs) =>
          #node s elemName (XmlBuild.attr ("rgb", normArgb hex) :: tintAttrFromTransforms trs) []
      | OoxmlColor.ExcelIndexed (idx, tintOpt) =>
          let
            val tAttrs =
              case tintOpt of
                SOME t => if Real.isFinite t then [XmlBuild.attr ("tint", fmtRealA t)] else []
              | NONE => []
          in #node s elemName (XmlBuild.attr ("indexed", fmtIntA (if idx < 0 then 0 else idx)) :: tAttrs) [] end
      | OoxmlColor.Scheme (sl, trs) =>
          #node s elemName (XmlBuild.attr ("theme", fmtIntA (slotToThemeIdx sl)) :: tintAttrFromTransforms trs) []
      | other =>
          let
            val c = OoxmlColor.resolve {theme = NONE, colorMap = [], phClr = NONE} other
            val hex6 = Ascii.toUpper (String.extract (Color.toHex6 c, 1, NONE))
          in #node s elemName [XmlBuild.attr ("rgb", "FF" ^ hex6)] [] end
    end

  fun addStyle (ed : editor) (st : cell_style) : int =
    let
      val () = if #numFmtId st < 0 then raise Fail ("OoxmlXlsx: negative numFmtId " ^ fmtIntA (#numFmtId st)) else ()
      val () =
        case #fontSizePt st of
          SOME pt => if not (Real.isFinite pt) orelse pt <= 0.0 then raise Fail "OoxmlXlsx: invalid fontSizePt" else ()
        | NONE => ()
      val doc = !(#stylesDoc ed)
      val root0 = #root doc
      val s = XmlBuild.ns {prefix = #prefix (#name root0), uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val onStr = OoxmlUnit.formatOnOff (#conf ed) true
      val idx = !(#stylesCount ed)

      fun insertNumFmt (r : Xml.element, cid : int, code : string) : Xml.element =
        let
          val nfNode = #node s "numFmt" [XmlBuild.attr ("numFmtId", fmtIntA cid), XmlBuild.attr ("formatCode", code)] []
          val chs =
            case findLoc (r, "numFmts") of
              SOME _ =>
                List.map (fn n =>
                  case n of
                    Xml.Element e =>
                      if #localName (#name e) = "numFmts" then
                        let
                          val ks = #children e @ [nfNode]
                          val cnt = countElemChildren (ks, "numFmt")
                        in Xml.Element {name = #name e, namespaces = #namespaces e,
                                        attributes = setCountAttr (#attributes e, cnt), children = ks} end
                      else n
                  | _ => n) (#children r)
            | NONE => #node s "numFmts" [XmlBuild.attr ("count", "1")] [nfNode] :: #children r
        in {name = #name r, namespaces = #namespaces r, attributes = #attributes r, children = chs} end

      fun hasCustomNumFmt (r : Xml.element, cid : int) : bool =
        case findLoc (r, "numFmts") of
          NONE => false
        | SOME nfs =>
            List.exists (fn nf =>
              Option.mapPartial (fn str => parseUnsignedBounded (str, 0, maxSafeInt)) (anyAttr (nf, "numFmtId")) = SOME cid)
              (findLocs (nfs, "numFmt"))

      (* Resolve numFmtId and register custom formatCode if needed *)
      val (nfId, root1) =
        case #numFmtCode st of
          NONE => (#numFmtId st, root0)
        | SOME code =>
            if #numFmtId st >= 164 then
              if hasCustomNumFmt (root0, #numFmtId st) then (#numFmtId st, root0)
              else
                let val () = #nextNumFmtId ed := Int.max (!(#nextNumFmtId ed), #numFmtId st + 1)
                in (#numFmtId st, insertNumFmt (root0, #numFmtId st, code)) end
            else if OoxmlNumFmt.builtinCode (#numFmtId st) = SOME code then (#numFmtId st, root0)
            else
              let
                val cid = !(#nextNumFmtId ed)
                val () = #nextNumFmtId ed := cid + 1
              in (cid, insertNumFmt (root0, cid, code)) end

      (* Optionally append custom <font> *)
      val hasCustomFont =
        isSome (#fontName st) orelse isSome (#fontSizePt st) orelse #bold st orelse #italic st orelse isSome (#fontColor st)
      val (fontId, root2) =
        if not hasCustomFont then (0, root1)
        else
          let
            val fKids =
              (if #bold st then [#node s "b" [] []] else [])
              @ (if #italic st then [#node s "i" [] []] else [])
              @ (case #fontSizePt st of SOME pt => [#node s "sz" [XmlBuild.attr ("val", fmtRealA pt)] []] | NONE => [])
              @ (case #fontColor st of SOME fc => [buildSmlColorNode (s, "color", fc)] | NONE => [])
              @ (case #fontName st of SOME nm => [#node s "name" [XmlBuild.attr ("val", nm)] []] | NONE => [])
            val fNode = #node s "font" [] fKids
            val newFontId = !(#fontCount ed)
            val () = #fontCount ed := newFontId + 1
            val chs =
              if isSome (findLoc (root1, "fonts")) then
                List.map (fn n =>
                  case n of
                    Xml.Element e =>
                      if #localName (#name e) = "fonts" then
                        let
                          val ks = #children e @ [fNode]
                          val cnt = countElemChildren (ks, "font")
                        in Xml.Element {name = #name e, namespaces = #namespaces e,
                                        attributes = setCountAttr (#attributes e, cnt), children = ks} end
                      else n
                  | _ => n) (#children root1)
              else
                insertInXsdOrder (["numFmts"], #node s "fonts" [XmlBuild.attr ("count", "1")] [fNode], #children root1)
          in (newFontId, {name = #name root1, namespaces = #namespaces root1, attributes = #attributes root1, children = chs}) end

      (* Optionally append custom <fill> *)
      val hasCustomFill = isSome (#fillColor st)
      val (fillId, root3) =
        case #fillColor st of
          NONE => (0, root2)
        | SOME fc =>
            let
              val flNode = #node s "fill" [] [
                #node s "patternFill" [XmlBuild.attr ("patternType", "solid")] [
                  buildSmlColorNode (s, "fgColor", fc)
                ]
              ]
              val (newFillId, chs) =
                if isSome (findLoc (root2, "fills")) then
                  let
                    val fid = !(#fillCount ed)
                    val () = #fillCount ed := fid + 1
                    val updated =
                      List.map (fn n =>
                        case n of
                          Xml.Element e =>
                            if #localName (#name e) = "fills" then
                              let
                                val ks = #children e @ [flNode]
                                val cnt = countElemChildren (ks, "fill")
                              in Xml.Element {name = #name e, namespaces = #namespaces e,
                                              attributes = setCountAttr (#attributes e, cnt), children = ks} end
                            else n
                        | _ => n) (#children root2)
                  in (fid, updated) end
                else
                  (* Excel requires fills[0]=none and fills[1]=gray125 *)
                  let
                    val f0 = #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "none")] []]
                    val f1 = #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "gray125")] []]
                    val () = #fillCount ed := 3
                  in
                    (2, insertInXsdOrder (["numFmts", "fonts"],
                                          #node s "fills" [XmlBuild.attr ("count", "3")] [f0, f1, flNode],
                                          #children root2))
                  end
            in (newFillId, {name = #name root2, namespaces = #namespaces root2, attributes = #attributes root2, children = chs}) end

      val alAttrs =
        (case #hAlign st of SOME h => [XmlBuild.attr ("horizontal", h)] | NONE => [])
        @ (case #vAlign st of SOME v => [XmlBuild.attr ("vertical", v)] | NONE => [])
        @ (if #wrapText st then [XmlBuild.attr ("wrapText", onStr)] else [])
      val hasAlign = not (null alAttrs)
      val xfAttrs =
        [
          XmlBuild.attr ("numFmtId", fmtIntA nfId),
          XmlBuild.attr ("fontId", fmtIntA fontId),
          XmlBuild.attr ("fillId", fmtIntA fillId),
          XmlBuild.attr ("borderId", "0"),
          XmlBuild.attr ("xfId", "0"),
          XmlBuild.attr ("applyNumberFormat", onStr)
        ]
        @ (if hasCustomFont then [XmlBuild.attr ("applyFont", onStr)] else [])
        @ (if hasCustomFill then [XmlBuild.attr ("applyFill", onStr)] else [])
        @ (if hasAlign then [XmlBuild.attr ("applyAlignment", onStr)] else [])
      val xfNode = #node s "xf" xfAttrs (if hasAlign then [#node s "alignment" alAttrs []] else [])
      val () = #stylesCount ed := idx + 1
      val chs4 =
        if isSome (findLoc (root3, "cellXfs")) then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "cellXfs" then
                  let
                    val ks = #children e @ [xfNode]
                    val cnt = countElemChildren (ks, "xf")
                  in Xml.Element {name = #name e, namespaces = #namespaces e,
                                  attributes = setCountAttr (#attributes e, cnt), children = ks} end
                else n
            | _ => n) (#children root3)
        else
          insertInXsdOrder (["numFmts", "fonts", "fills", "borders", "cellStyleXfs"],
                            #node s "cellXfs" [XmlBuild.attr ("count", "1")] [xfNode],
                            #children root3)
      val () = #stylesDoc ed := mkXmlDoc {name = #name root3, namespaces = #namespaces root3, attributes = #attributes root3, children = chs4}
      val () = #stylesDirty ed := true
    in idx end

  fun addComment (ed : editor) {sheet, cellRef, author, text} =
    let
      val normRef =
        case Formula.parseA1 cellRef of
          SOME cr => Formula.formatA1 {row = #row cr, col = #col cr, rowAbs = false, colAbs = false}
        | NONE => raise Fail ("OoxmlXlsx: invalid comment cellRef '" ^ cellRef ^ "'")
      val se = findSheetEdit (ed, sheet)
      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val (cPn, baseDoc, relExists) =
        case !(#commentsDoc se) of
          SOME entry => entry
        | NONE =>
            let
              val existingOpt =
                case #basePkg ed of
                  NONE => NONE
                | SOME pkg =>
                    let
                      val rels = Opc.partRelationships (pkg, #partName (#info se))
                      val hit = List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (OoxmlNs.RelComments, _) => true | _ => false) rels
                    in
                      case Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, SOME (#partName (#info se)), r)) hit of
                        SOME pn => if Opc.hasPart (pkg, pn) then SOME (pn, Opc.readPartXml (pkg, pn)) else NONE
                      | NONE => NONE
                    end
            in
              case existingOpt of
                SOME (pn, doc) => (pn, doc, true)
              | NONE =>
                  let
                    fun commentPartUsed pn =
                      List.exists (fn sEdit =>
                        case !(#commentsDoc sEdit) of
                          SOME (cp, _, _) => OpcUri.equal (cp, pn)
                        | NONE => false) (!(#sheetsRef ed))
                      orelse (case #basePkg ed of SOME pkg => Opc.hasPart (pkg, pn) | NONE => false)
                    fun allocCommentPart n =
                      let
                        val cand = OpcUri.resolveTarget {sourcePart = SOME (#wbPart ed),
                                                         target = "comments" ^ fmtIntA n ^ ".xml"}
                      in if commentPartUsed cand then allocCommentPart (n + 1) else cand end
                    val pn = allocCommentPart (#sheetId (#info se))
                    val emptyDoc = mkXmlDoc (#el s "comments" [#decl s] [
                      #node s "authors" [] [],
                      #node s "commentList" [] []
                    ])
                  in (pn, emptyDoc, false) end
            end
      val root = #root baseDoc
      val cs = XmlBuild.ns {prefix = #prefix (#name root), uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
      val encAuthor = OoxmlNs.encodeXstring author
      val encText = OoxmlNs.encodeXstring text
      val existingAuthors =
        case findLoc (root, "authors") of
          NONE => []
        | SOME al => List.map (fn a => OoxmlNs.decodeXstring (Xml.textContent a)) (findLocs (al, "author"))
      fun findAuthorIdx ([], _) = NONE
        | findAuthorIdx (a :: rest, i) = if a = author then SOME i else findAuthorIdx (rest, i + 1)
      val (authorIdx, addAuthorNodeOpt) =
        case findAuthorIdx (existingAuthors, 0) of
          SOME i => (i, NONE)
        | NONE =>
            let
              val aSp = if needsXmlSpace encAuthor then [XmlBuild.xmlSpace true] else []
              val aNode = #node cs "author" aSp (if String.size encAuthor > 0 then [XmlBuild.txt encAuthor] else [])
            in (length existingAuthors, SOME aNode) end
      val tSp = if needsXmlSpace encText then [XmlBuild.xmlSpace true] else []
      val cmNode = #node cs "comment" [XmlBuild.attr ("ref", normRef), XmlBuild.attr ("authorId", fmtIntA authorIdx)] [
        #node cs "text" [] [#node cs "t" tSp (if String.size encText > 0 then [XmlBuild.txt encText] else [])]
      ]
      val chs1 =
        case addAuthorNodeOpt of
          NONE => #children root
        | SOME aNode =>
            if isSome (findLoc (root, "authors")) then
              List.map (fn n =>
                case n of
                  Xml.Element e =>
                    if #localName (#name e) = "authors" then
                      Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = #children e @ [aNode]}
                    else n
                | _ => n) (#children root)
            else #node cs "authors" [] [aNode] :: #children root
      val chs2 =
        if isSome (findLoc (root, "commentList")) then
          List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "commentList" then
                  let
                    val filtered =
                      List.filter (fn Xml.Element c =>
                        not (#localName (#name c) = "comment"
                             andalso (case anyAttr (c, "ref") of SOME r => Ascii.eqIgnoreCase (r, normRef) | NONE => false))
                        | _ => true) (#children e)
                  in Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = filtered @ [cmNode]} end
                else n
            | _ => n) chs1
        else chs1 @ [#node cs "commentList" [] [cmNode]]
      val newDoc = mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs2}
      val () = Opc.setPartXml (#opcEd ed) {name = cPn, contentType = ctComments, doc = newDoc}
      val () =
        if not relExists then
          ignore (Opc.addPartRel (#opcEd ed) (#partName (#info se), {
            relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelComments),
            target = OpcUri.relativeTarget {sourcePart = SOME (#partName (#info se)), targetPart = cPn},
            targetMode = Opc.Internal
          }))
        else ()
      val () = #commentsDoc se := SOME (cPn, newDoc, true)
    in () end

  fun flushEditor (ed : editor) =
    let
      val () =
        if !(#dropCalcChain ed) then
          (#dropCalcChain ed := false;
           case #basePkg ed of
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
          (Opc.setPartXml (#opcEd ed) {name = #wbPart ed, contentType = #wbCt ed, doc = !(#wbDoc ed)};
           #wbDirty ed := false)
        else ()
      val () =
        List.app (fn se =>
          (materializeSheet (#conf ed, se);
           if !(#dirty se) then
             (Opc.setPartXml (#opcEd ed) {name = #partName (#info se), contentType = ctWorksheet, doc = !(#doc se)};
              #dirty se := false)
           else ())) (!(#sheetsRef ed))
      val () =
        if !(#stylesDirty ed) then
          (Opc.setPartXml (#opcEd ed) {name = #stylesPart ed, contentType = ctStyles, doc = !(#stylesDoc ed)};
           if not (!(#stylesRelAdded ed)) then
             (#stylesRelAdded ed := true;
              ignore (Opc.addPartRel (#opcEd ed) (#wbPart ed, {
                relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelStyles),
                target = OpcUri.relativeTarget {sourcePart = SOME (#wbPart ed), targetPart = #stylesPart ed},
                targetMode = Opc.Internal
              })))
           else ();
           #stylesDirty ed := false)
        else ()
      val () =
        if !(#sstDirty ed) then
          let
            val newItems = List.rev (!(#newSstRev ed))
            val uniqueCnt = !(#sstCount ed)
            val totalCnt = Int.max (#origSstCountAttr ed, uniqueCnt)
            fun mkSiNodes prefOpt =
              let val s = XmlBuild.ns {prefix = prefOpt, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
              in
                List.map (fn txt =>
                  let
                    val enc = OoxmlNs.encodeXstring txt
                    val spAttr = if needsXmlSpace enc then [XmlBuild.xmlSpace true] else []
                  in #node s "si" [] [#node s "t" spAttr (if String.size enc > 0 then [XmlBuild.txt enc] else [])] end) newItems
              end
            fun setNamedAttr (attrs : Xml.attribute list, k : string, v : string) : Xml.attribute list =
              let
                val na : Xml.attribute = {name = XmlBuild.uname k, value = v, attrType = XmlDtd.CData, specified = true}
                fun go [] = [na]
                  | go (a :: rest) =
                      if not (isSome (#uri (#name a))) andalso #localName (#name a) = k then na :: rest
                      else a :: go rest
              in go attrs end
            val sstRoot =
              case #origSstRoot ed of
                SOME origR =>
                  let
                    val newSiNodes = mkSiNodes (#prefix (#name origR))
                    val attrs1 = setNamedAttr (#attributes origR, "count", fmtIntA totalCnt)
                    val attrs2 = setNamedAttr (attrs1, "uniqueCount", fmtIntA uniqueCnt)
                    fun appendBeforeExtLst [] = newSiNodes
                      | appendBeforeExtLst (n :: rest) =
                          (case n of
                             Xml.Element e =>
                               if #localName (#name e) = "extLst" then newSiNodes @ (n :: rest)
                               else n :: appendBeforeExtLst rest
                           | _ => n :: appendBeforeExtLst rest)
                  in
                    {name = #name origR, namespaces = #namespaces origR, attributes = attrs2,
                     children = appendBeforeExtLst (#children origR)}
                  end
              | NONE =>
                  let val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsSml)}
                  in #el s "sst" [#decl s, XmlBuild.attr ("count", fmtIntA totalCnt), XmlBuild.attr ("uniqueCount", fmtIntA uniqueCnt)] (mkSiNodes NONE) end
            val sstDoc = mkXmlDoc sstRoot
          in
            Opc.setPartXml (#opcEd ed) {name = #sstPart ed, contentType = ctSst, doc = sstDoc};
            if not (!(#sstRelAdded ed)) then
              (#sstRelAdded ed := true;
               ignore (Opc.addPartRel (#opcEd ed) (#wbPart ed, {
                 relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelSharedStrings),
                 target = OpcUri.relativeTarget {sourcePart = SOME (#wbPart ed), targetPart = #sstPart ed},
                 targetMode = Opc.Internal
               })))
            else ();
            #sstDirty ed := false
          end
        else ()
    in () end

  fun formulaValToCellVal (v : Formula.value) : cell_value =
    case v of
      Formula.VEmpty => CEmpty
    | Formula.VNum r => if Real.isFinite r then CNumber r else CError Formula.ErrNum
    | Formula.VStr s => CString s
    | Formula.VBool b => CBool b
    | Formula.VErr e => CError e
    | Formula.VArray ((head :: _) :: _) => formulaValToCellVal head
    | Formula.VArray _ => CEmpty

  fun recalculate (ed : editor) =
    let
      val () = flushEditor ed
      val snapBytes = Opc.commitToBytes Opc.defaultWriteOptions (#opcEd ed)
      val snapWb = openBytes snapBytes
      val () =
        (let val eval = makeEvaluator snapWb
         in
           List.app (fn si =>
             List.app (fn c =>
               case #formula c of
                 NONE => ()
               | SOME {kind = FDataTable _, ...} => ()
               | SOME {text, kind} =>
                   let
                     val res = eval (#name si, {row = #row c, col = #col c})
                     val cv = formulaValToCellVal res
                     val keepKind = case kind of FArray r => FArray r | _ => FNormal
                   in
                     setFormulaWithKind (ed, #name si, #row c, #col c, text, keepKind, SOME cv, #styleIdx c)
                   end)
               (readSheetCells (snapWb, si)))
             (sheets snapWb)
         end)
        handle ex => (close snapWb; raise ex)
      val () = close snapWb
    in () end

  fun commitToBytes wopts ed = (flushEditor ed; Opc.commitToBytes wopts (#opcEd ed))
  fun commitToFile wopts ed outPath = (flushEditor ed; Opc.commitToFile wopts (#opcEd ed) outPath)
  fun commitAtomic wopts ed targetPath = (flushEditor ed; Opc.commitAtomic wopts (#opcEd ed) targetPath)
end
