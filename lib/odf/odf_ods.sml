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
    ownedPkg : OdfPackage.package option,
    ownsEd : bool,
    version : OdfNs.odf_version,
    contentDoc : Xml.document ref
  }

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val hugeRepeatSentinel = Option.valOf (IntInf.fromString "1000000000000000000000000000000")
  val maxIntInf =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => Option.valOf (IntInf.fromString "1000000000000000000")
  val maxEvalDepth = 256
  val maxRowContainerDepth = 64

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

  fun parsePosIntCapped (raw : string, maxVal : int) : int option =
    case parseNonNegIntCapped (raw, maxVal) of
      SOME n => if n >= 1 then SOME n else NONE
    | NONE => NONE

  fun parseRepeatInf (rawOpt : string option) : IntInf.int =
    case rawOpt of
      NONE => z1
    | SOME raw =>
        let
          val t = Ascii.trim raw
          val n = String.size t
        in
          if n = 0 orelse not (CharVector.all Char.isDigit t) then z1
          else if n > 30 then hugeRepeatSentinel
          else
            case IntInf.fromString t of
              SOME v => if IntInf.< (v, z1) then z1 else v
            | NONE => z1
        end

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

  fun parseExactDigitsInt (s : string) : int option =
    let
      val n = String.size s
    in
      if n = 0 orelse n > 9 orelse not (CharVector.all Char.isDigit s) then NONE
      else parseNonNegIntCapped (s, 999999999)
    end

  fun parseYmdStrict (raw : string) : CivilDate.t option =
    let
      val t = Ascii.trim raw
      val datePart =
        case String.fields (fn c => c = #"T" orelse c = #"t") t of
          d :: _ => d
        | [] => ""
    in
      case String.fields (fn c => c = #"-") datePart of
        [yS, mS, dS] =>
          (case (parseExactDigitsInt yS, parseExactDigitsInt mS, parseExactDigitsInt dS) of
             (SOME y, SOME m, SOME d) =>
               (SOME (CivilDate.fromYmd {year = y, month = m, day = d}) handle _ => NONE)
           | _ => NONE)
      | _ => NONE
    end

  fun parseTimeFractionOpt (raw : string) : real =
    let
      val t = Ascii.trim raw
      fun findT i =
        if i >= String.size t then NONE
        else if String.sub (t, i) = #"T" orelse String.sub (t, i) = #"t" then SOME i
        else findT (i + 1)
    in
      case findT 0 of
        NONE => 0.0
      | SOME ti =>
          let
            val afterT = String.extract (t, ti + 1, NONE)
            (* Strip trailing timezone Z or +/-HH:MM *)
            fun stripTz i =
              if i >= String.size afterT then i
              else
                let val c = String.sub (afterT, i)
                in
                  if c = #"Z" orelse c = #"z" orelse c = #"+" orelse c = #"-" then i
                  else stripTz (i + 1)
                end
            val timePart = String.substring (afterT, 0, stripTz 0)
          in
            case String.fields (fn c => c = #":") timePart of
              [hS, mS, sS] =>
                (case (parseExactDigitsInt hS, parseExactDigitsInt mS, parseRealAscii sS) of
                   (SOME h, SOME m, SOME s) =>
                     if h >= 0 andalso h < 24 andalso m >= 0 andalso m < 60 andalso s >= 0.0 andalso s < 61.0 then
                       (Real.fromInt (h * 3600 + m * 60) + s) / 86400.0
                     else 0.0
                 | _ => 0.0)
            | [hS, mS] =>
                (case (parseExactDigitsInt hS, parseExactDigitsInt mS) of
                   (SOME h, SOME m) =>
                     if h >= 0 andalso h < 24 andalso m >= 0 andalso m < 60 then
                       Real.fromInt (h * 3600 + m * 60) / 86400.0
                     else 0.0
                 | _ => 0.0)
            | _ => 0.0
          end
    end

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

  fun nullDateFromDoc (doc : Xml.document) : CivilDate.t =
    case findSpreadsheetEl doc of
      NONE => defaultNullDate
    | SOME ss =>
        (case Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "calculation-settings"}) of
           NONE => defaultNullDate
         | SOME cs =>
             (case Xml.findChild (cs, {uri = SOME OdfNs.nsTable, localName = "null-date"}) of
                NONE => defaultNullDate
              | SOME nd =>
                  (case Xml.attrValQ (nd, {uri = SOME OdfNs.nsTable, localName = "date-value"}) of
                     SOME s => Option.getOpt (parseYmdStrict s, defaultNullDate)
                   | NONE => defaultNullDate)))

  fun nullDateOf (wb : workbook) : CivilDate.t = nullDateFromDoc (contentXmlOf wb)

  fun sheetTableName (i : int, t : Xml.element) : string =
    Option.getOpt (Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "name"}), "Sheet" ^ Int.toString (i + 1))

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
                  name = sheetTableName (i, t),
                  protected = Xml.attrValQ (t, {uri = SOME OdfNs.nsTable, localName = "protected"}) = SOME "true"
                } :: go (i + 1, rest)
        in go (0, tbls) end

  fun sheetNames wb = List.map #name (sheets wb)

  fun parseNamedExprsEl (ne : Xml.element) : named_expr list =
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
        end) (Xml.childElements ne)

  fun namedExpressions (wb : workbook) : named_expr list =
    case findSpreadsheetEl (contentXmlOf wb) of
      NONE => []
    | SOME ss =>
        (case Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "named-expressions"}) of
           NONE => []
         | SOME ne => parseNamedExprsEl ne)

  fun styleSheet wb = OdfStyle.parseStyleSheet {stylesXml = stylesXmlOptOf wb, contentXml = SOME (contentXmlOf wb)}
  fun dataStyles wb = OdfDataStyle.parseRegistry {stylesXml = stylesXmlOptOf wb, contentXml = SOME (contentXmlOf wb)}

  (* ---- Safe Cell Decoding & Bounded Repetition Handling ---- *)

  fun cellRepeatInf (el : Xml.element) : IntInf.int =
    parseRepeatInf (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-columns-repeated"}))

  fun rowRepeatInf (el : Xml.element) : IntInf.int =
    parseRepeatInf (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-rows-repeated"}))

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
            CellBool (Option.map Ascii.trim (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "boolean-value"})) = SOME "true")
        | SOME "string" =>
            CellString (Option.getOpt (Xml.attrValQ (el, {uri = SOME OdfNs.nsOffice, localName = "string-value"}), dispTxt))
        | SOME _ => CellEmpty
      val cs =
        Option.getOpt (Option.mapPartial (fn s => parsePosIntCapped (s, 1000000))
          (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-columns-spanned"})), 1)
      val rs =
        Option.getOpt (Option.mapPartial (fn s => parsePosIntCapped (s, 1000000))
          (Xml.attrValQ (el, {uri = SOME OdfNs.nsTable, localName = "number-rows-spanned"})), 1)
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
        let
          val tbls = Xml.findChildren (ss, {uri = SOME OdfNs.nsTable, localName = "table"})
          fun lp (_, []) = NONE
            | lp (i, t :: rest) =
                if sheetTableName (i, t) = sheetName then SOME t else lp (i + 1, rest)
        in lp (0, tbls) end

  fun collectTableRowsAt (depth : int, tbl : Xml.element) : Xml.element list =
    if depth >= maxRowContainerDepth then []
    else
      List.concat (List.map (fn ch =>
        if #uri (#name ch) = SOME OdfNs.nsTable then
          case #localName (#name ch) of
            "table-row" => [ch]
          | "table-header-rows" => collectTableRowsAt (depth + 1, ch)
          | "table-rows" => collectTableRowsAt (depth + 1, ch)
          | "table-row-group" => collectTableRowsAt (depth + 1, ch)
          | _ => []
        else []) (Xml.childElements tbl))

  fun collectTableRows (tbl : Xml.element) : Xml.element list = collectTableRowsAt (0, tbl)

  fun raiseRepBomb (msg : string) =
    raise OdfPackage.OdfError {
      kind = OdfPackage.SecurityLimitExceeded,
      entry = SOME "content.xml",
      message = msg
    }

  fun readSheetCellsFromDoc (lim : read_limits, doc : Xml.document, sheetName : string) : cell list =
    case findTableElem (doc, sheetName) of
      NONE => []
    | SOME tbl =>
        let
          val maxRowsInf = IntInf.fromInt (Int.max (0, #maxExpandedRows lim))
          val maxCellsInf = IntInf.fromInt (Int.max (0, #maxExpandedCells lim))
          val rowEls = collectTableRows tbl
          val accRev = ref ([] : cell list)
          val expandedCells = ref z0
          val expandedRows = ref z0

          fun processRow (curRow : IntInf.int, rEl : Xml.element) : IntInf.int =
            let
              val rRep = rowRepeatInf rEl
              val cellEls = List.filter (fn ch =>
                #uri (#name ch) = SOME OdfNs.nsTable andalso
                (#localName (#name ch) = "table-cell" orelse #localName (#name ch) = "covered-table-cell"))
                (Xml.childElements rEl)
              val decodedCells =
                let
                  fun scan (col : IntInf.int, [], acc) = List.rev acc
                    | scan (col, ce :: rest, acc) =
                        let
                          val cRep = cellRepeatInf ce
                          val isCov = #localName (#name ce) = "covered-table-cell"
                        in
                          if isCov then scan (IntInf.+ (col, cRep), rest, acc)
                          else
                            let val d = decodeCellElem ce
                            in
                              if isCellNonEmpty d then
                                scan (IntInf.+ (col, cRep), rest, (col, cRep, d) :: acc)
                              else scan (IntInf.+ (col, cRep), rest, acc)
                            end
                        end
                in scan (z1, cellEls, []) end
            in
              if null decodedCells then
                (* Empty repeated row: advance row index in IntInf without materializing cells! *)
                IntInf.+ (curRow, rRep)
              else
                let
                  val rowNonEmptyInf = List.foldl (fn ((_, cRep, _), s) => IntInf.+ (s, cRep)) z0 decodedCells
                  val newRows = IntInf.+ (!expandedRows, rRep)
                  val newCells = IntInf.+ (!expandedCells, IntInf.* (rRep, rowNonEmptyInf))
                  val lastRow = IntInf.- (IntInf.+ (curRow, rRep), z1)
                  val () =
                    if IntInf.> (newRows, maxRowsInf) orelse IntInf.> (newCells, maxCellsInf) then
                      raiseRepBomb "ODF spreadsheet repetition bomb exceeded maxExpandedCells/maxExpandedRows"
                    else if IntInf.> (lastRow, maxIntInf) then
                      raiseRepBomb "ODF spreadsheet row coordinate exceeded integer range"
                    else (expandedRows := newRows; expandedCells := newCells)
                  val rRepInt = IntInf.toInt rRep
                  val curRowInt = IntInf.toInt curRow
                  val validatedCells =
                    List.map (fn (cStart, cRep, d) =>
                      let val lastCol = IntInf.- (IntInf.+ (cStart, cRep), z1)
                      in
                        if IntInf.> (lastCol, maxIntInf) then
                          raiseRepBomb "ODF spreadsheet column coordinate exceeded integer range"
                        else (IntInf.toInt cStart, IntInf.toInt cRep, d)
                      end) decodedCells
                  fun emitRows dr =
                    if dr >= rRepInt then ()
                    else
                      (List.app (fn (cStartInt, cRepInt, d) =>
                         let
                           fun emitCols dc =
                             if dc >= cRepInt then ()
                             else
                               (accRev := {
                                  row = curRowInt + dr, col = cStartInt + dc,
                                  value = #value d, formula = #formula d,
                                  displayText = #displayText d, styleName = #styleName d,
                                  colSpan = #colSpan d, rowSpan = #rowSpan d,
                                  annotation = #annotation d
                                } :: !accRev;
                                emitCols (dc + 1))
                         in emitCols 0 end) validatedCells;
                       emitRows (dr + 1))
                  val () = emitRows 0
                in IntInf.+ (curRow, rRep) end
            end

          fun walkRows (_, []) = ()
            | walkRows (r, rEl :: rest) = walkRows (processRow (r, rEl), rest)
          val () = walkRows (z1, rowEls)
        in
          List.rev (!accRev)
        end

  fun readSheetCellsWith lim (wb, sh) = readSheetCellsFromDoc (lim, contentXmlOf wb, sh)
  fun readSheetCells (wb, sh) = readSheetCellsWith defaultReadLimits (wb, sh)

  (* Targeted O(elements) single-cell lookup that avoids materializing the whole sheet. *)
  fun readCell (wb : workbook, sheetName : string, row : int, col : int) : cell option =
    if row < 1 orelse col < 1 then NONE
    else
      case findTableElem (contentXmlOf wb, sheetName) of
        NONE => NONE
      | SOME tbl =>
          let
            val targetR = IntInf.fromInt row
            val targetC = IntInf.fromInt col
            fun findInRow (curCol : IntInf.int, []) : cell option = NONE
              | findInRow (curCol, ce :: rest) =
                  let
                    val loc = #localName (#name ce)
                    val isCell = #uri (#name ce) = SOME OdfNs.nsTable andalso (loc = "table-cell" orelse loc = "covered-table-cell")
                  in
                    if not isCell then findInRow (curCol, rest)
                    else
                      let
                        val cRep = cellRepeatInf ce
                        val nextCol = IntInf.+ (curCol, cRep)
                      in
                        if IntInf.>= (targetC, curCol) andalso IntInf.< (targetC, nextCol) then
                          if loc = "covered-table-cell" then NONE
                          else
                            let val d = decodeCellElem ce
                            in
                              if isCellNonEmpty d then
                                SOME {
                                  row = row, col = col,
                                  value = #value d, formula = #formula d,
                                  displayText = #displayText d, styleName = #styleName d,
                                  colSpan = #colSpan d, rowSpan = #rowSpan d,
                                  annotation = #annotation d
                                }
                              else NONE
                            end
                        else if IntInf.>= (curCol, targetC) then NONE
                        else findInRow (nextCol, rest)
                      end
                  end
            fun findRow (curRow : IntInf.int, []) : cell option = NONE
              | findRow (curRow, rEl :: rest) =
                  let
                    val rRep = rowRepeatInf rEl
                    val nextRow = IntInf.+ (curRow, rRep)
                  in
                    if IntInf.>= (targetR, curRow) andalso IntInf.< (targetR, nextRow) then
                      findInRow (z1, Xml.childElements rEl)
                    else if IntInf.>= (curRow, targetR) then NONE
                    else findRow (nextRow, rest)
                  end
          in findRow (z1, collectTableRows tbl) end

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
        (case parseYmdStrict ds of
           SOME d =>
             let
               val base = Formula.dateToSerial (Formula.EpochNullDate nullDate) d
               val frac = parseTimeFractionOpt ds
             in Formula.VNum (base + frac) end
         | NONE => Formula.VStr ds)

  fun isNcNameChar c =
    Char.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #"."

  fun parseOdfFormula (raw : string) : Formula.expr =
    let
      val t = Ascii.trim raw
      val n = String.size t
      (* Detect XML namespace prefix before '=' (e.g. of:=, oooc:=, msoxl:=, custom:=). *)
      fun findPrefixEnd i =
        if i >= n then NONE
        else
          let val c = String.sub (t, i)
          in
            if c = #":" then
              if i > 0 andalso i + 1 < n andalso String.sub (t, i + 1) = #"=" then SOME i
              else NONE
            else if isNcNameChar c then findPrefixEnd (i + 1)
            else NONE
          end
    in
      case findPrefixEnd 0 of
        SOME colonIdx =>
          let
            val pfx = Ascii.toLower (String.substring (t, 0, colonIdx))
            val body = String.extract (t, colonIdx + 1, NONE)
          in
            if pfx = "msoxl" then Formula.parse Formula.ExcelA1 body
            else Formula.parse Formula.OpenFormula body
          end
      | NONE => Formula.parse Formula.OpenFormula t
    end

  fun parseNamedRangeAddr (addr : string) : Formula.expr =
    let val t = Ascii.trim addr
    in
      if String.size t > 0 andalso String.sub (t, 0) = #"[" then
        Formula.parse Formula.OpenFormula ("of:=" ^ t)
      else
        Formula.parse Formula.OpenFormula ("of:=[" ^ t ^ "]")
    end

  type doc_evaluator = {
    evalAt : string * int * int -> Formula.value,
    sheetCells : (string * cell list) list
  }

  fun makeDocEvaluator (doc : Xml.document, nullDate : CivilDate.t) : doc_evaluator =
    let
      val sheetTables =
        case findSpreadsheetEl doc of
          NONE => []
        | SOME ss =>
            let
              val tbls = Xml.findChildren (ss, {uri = SOME OdfNs.nsTable, localName = "table"})
              fun go (_, []) = []
                | go (i, t :: rest) = (sheetTableName (i, t), t) :: go (i + 1, rest)
            in go (0, tbls) end

      val cellMap = ref StringMap.empty
      fun cellKey (sh, r, c) = sh ^ "\000" ^ Int.toString r ^ "\000" ^ Int.toString c
      val sheetCells =
        List.map (fn (sh, _) =>
          let
            val cs = readSheetCellsFromDoc (defaultReadLimits, doc, sh)
            val () = List.app (fn c => cellMap := StringMap.insert (!cellMap, cellKey (sh, #row c, #col c), c)) cs
          in (sh, cs) end) sheetTables

      fun ingestNamedEl (ne : Xml.element, mapRef : Formula.expr StringMap.map ref) =
        List.app (fn ch =>
          case (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "name"}),
                Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "cell-range-address"}),
                Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "expression"})) of
            (SOME nm, SOME addr, _) =>
              (mapRef := StringMap.insert (!mapRef, CharVector.map Char.toUpper nm, parseNamedRangeAddr addr)
               handle _ => ())
          | (SOME nm, NONE, SOME ex) =>
              (mapRef := StringMap.insert (!mapRef, CharVector.map Char.toUpper nm, parseOdfFormula ex)
               handle _ => ())
          | _ => ()) (Xml.childElements ne)

      val globalNamed = ref StringMap.empty
      val () =
        case findSpreadsheetEl doc of
          NONE => ()
        | SOME ss =>
            Option.app (fn ne => ingestNamedEl (ne, globalNamed))
              (Xml.findChild (ss, {uri = SOME OdfNs.nsTable, localName = "named-expressions"}))

      val localNamed = ref StringMap.empty
      val () =
        List.app (fn (sh, tEl) =>
          case Xml.findChild (tEl, {uri = SOME OdfNs.nsTable, localName = "named-expressions"}) of
            NONE => ()
          | SOME ne =>
              let
                val m = ref StringMap.empty
                val () = ingestNamedEl (ne, m)
              in localNamed := StringMap.insert (!localNamed, sh, !m) end) sheetTables

      fun resolveNameFor (curSh : string) (shOpt : string option, nm : string) : Formula.expr option =
        let
          val up = CharVector.map Char.toUpper nm
          val targetSh = Option.getOpt (shOpt, curSh)
        in
          case Option.mapPartial (fn m => StringMap.find (m, up)) (StringMap.find (!localNamed, targetSh)) of
            SOME e => SOME e
          | NONE => StringMap.find (!globalNamed, up)
        end

      val memo = ref StringMap.empty
      fun evalRec (depth : int, visiting : StringSet.set, hitDepth : bool ref, sh : string, r : int, c : int) : Formula.value =
        let val k = cellKey (sh, r, c)
        in
          if StringSet.member (visiting, k) then
            Formula.VErr (Formula.ErrCode 522) (* circular ref *)
          else if depth > maxEvalDepth then
            (hitDepth := true; Formula.VErr (Formula.ErrCode 522))
          else
            case StringMap.find (!memo, k) of
              SOME v => v
            | NONE =>
                let
                  val subDepth = ref false
                  val res =
                    case StringMap.find (!cellMap, k) of
                      NONE => Formula.VEmpty
                    | SOME ce =>
                        (case #formula ce of
                           NONE => cellValueToFormulaVal (nullDate, #value ce)
                         | SOME fStr =>
                             (let
                                val ast = parseOdfFormula fStr
                                val vis' = StringSet.add (visiting, k)
                                val env : Formula.eval_env = {
                                  currentSheet = sh,
                                  currentCell = {row = r - 1, col = c - 1},
                                  dateEpoch = Formula.EpochNullDate nullDate,
                                  resolveCell = fn (s2, r0, c0) => evalRec (depth + 1, vis', subDepth, s2, r0 + 1, c0 + 1),
                                  resolveName = resolveNameFor sh,
                                  resolveStructRef = fn _ => NONE
                                }
                              in Formula.eval env ast end
                              handle Formula.FormulaError _ => Formula.VErr Formula.ErrName
                                   | Div => Formula.VErr Formula.ErrDiv0
                                   | Overflow => Formula.VErr Formula.ErrNum))
                  val () =
                    if !subDepth then hitDepth := true
                    else memo := StringMap.insert (!memo, k, res)
                in res end
        end
    in
      {evalAt = fn (sh, r, c) => evalRec (0, StringSet.empty, ref false, sh, r, c),
       sheetCells = sheetCells}
    end

  fun evaluateCell (wb, sh, r, c) =
    let
      val doc = contentXmlOf wb
      val ev = makeDocEvaluator (doc, nullDateFromDoc doc)
    in #evalAt ev (sh, r, c) end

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
      {pkgEd = pkgEd, ownedPkg = NONE, ownsEd = true, version = version, contentDoc = ref cDoc}
    end

  fun editPackageWithOwnership (pkg : OdfPackage.package, owned : bool) : editor =
    let
      val cDoc = OdfPackage.readEntryXml (pkg, "content.xml")
    in
      {pkgEd = OdfPackage.editPackage pkg,
       ownedPkg = if owned then SOME pkg else NONE,
       ownsEd = true,
       version = OdfPackage.versionOf pkg,
       contentDoc = ref cDoc}
    end
    handle ex => (if owned then OdfPackage.close pkg else (); raise ex)

  fun editWorkbook (wb : workbook) : editor = editPackageWithOwnership (#pkg wb, false)
  fun editBytes bv = editPackageWithOwnership (OdfPackage.openBytes bv, true)
  fun editFile path = editPackageWithOwnership (OdfPackage.openFile path, true)

  fun closeEditor (ed : editor) =
    (if #ownsEd ed then OdfPackage.closeEditor (#pkgEd ed) else ();
     Option.app OdfPackage.close (#ownedPkg ed))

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

  fun setRepeatAttrInf (el : Xml.element, attrLocal : string, rep : IntInf.int) : Xml.element =
    let
      val filtered = List.filter (fn a =>
        not (#uri (#name a) = SOME OdfNs.nsTable andalso #localName (#name a) = attrLocal)) (#attributes el)
      val extra =
        if IntInf.<= (rep, z1) then []
        else [{name = {uri = SOME OdfNs.nsTable, localName = attrLocal, prefix = SOME "table"},
               value = IntInf.toString rep, attrType = XmlDtd.CData, specified = true}]
    in
      {name = #name el, namespaces = #namespaces el, attributes = filtered @ extra, children = #children el}
    end

  fun mkAttr (nsUri : string, pfx : string, loc : string, v : string) : Xml.attribute =
    {name = {uri = SOME nsUri, localName = loc, prefix = SOME pfx},
     value = v, attrType = XmlDtd.CData, specified = true}

  fun valueAttrsAndDisplay (cv : cell_value) : Xml.attribute list * string option =
    let
      fun offA (loc, v) = mkAttr (OdfNs.nsOffice, "office", loc, v)
    in
      case cv of
        CellEmpty => ([], NONE)
      | CellFloat r =>
          let val s = OdfUnit.formatReal r
          in ([offA ("value-type", "float"), offA ("value", s)], SOME s) end
      | CellPercentage r =>
          let val s = OdfUnit.formatReal r
          in ([offA ("value-type", "percentage"), offA ("value", s)], SOME (OdfUnit.formatReal (r * 100.0) ^ "%")) end
      | CellCurrency {amount, currency} =>
          let val s = OdfUnit.formatReal amount
          in ([offA ("value-type", "currency"), offA ("value", s), offA ("currency", currency)], SOME (currency ^ " " ^ s)) end
      | CellDate ds => ([offA ("value-type", "date"), offA ("date-value", ds)], SOME ds)
      | CellTime dur =>
          let val s = OdfUnit.formatIsoDuration dur
          in ([offA ("value-type", "time"), offA ("time-value", s)], SOME s) end
      | CellBool b =>
          let val s = if b then "true" else "false"
          in ([offA ("value-type", "boolean"), offA ("boolean-value", s)], SOME (if b then "TRUE" else "FALSE")) end
      | CellString s =>
          ([offA ("value-type", "string")], SOME s)
    end

  fun isValueAttr (a : Xml.attribute) : bool =
    #uri (#name a) = SOME OdfNs.nsOffice andalso
    (let val loc = #localName (#name a)
     in loc = "value-type" orelse loc = "value" orelse loc = "currency"
        orelse loc = "date-value" orelse loc = "time-value"
        orelse loc = "boolean-value" orelse loc = "string-value"
     end)

  fun isFormulaAttr (a : Xml.attribute) : bool =
    #uri (#name a) = SOME OdfNs.nsTable andalso #localName (#name a) = "formula"

  fun isTextPNode (Xml.Element c) =
        #uri (#name c) = SOME OdfNs.nsText andalso #localName (#name c) = "p"
    | isTextPNode _ = false

  fun buildCellElem (cv : cell_value, formulaOpt : string option, extraNodes : Xml.node list) : Xml.element =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val txt = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val fAttrs = case formulaOpt of SOME f => [#attr tbl ("formula", f)] | NONE => []
      val (vAttrs, dispOpt) = valueAttrsAndDisplay cv
      val pNodes =
        case dispOpt of
          NONE => []
        | SOME s => [#node txt "p" [] (OdfOdt.encodeWhitespaceNodes s)]
    in
      #el tbl "table-cell" (List.map XmlBuild.Attr vAttrs @ fAttrs) (pNodes @ extraNodes)
    end

  (* Surgically replace value (and optionally formula) while preserving styles, spans, and annotations. *)
  fun updateCellElemPreserving (old : Xml.element, cv : cell_value, formulaUpdate : string option option) : Xml.element =
    let
      val txt = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val keptAttrs =
        List.filter (fn a =>
          not (isValueAttr a)
          andalso (case formulaUpdate of NONE => true | SOME _ => not (isFormulaAttr a)))
          (#attributes old)
      val fAttrs =
        case formulaUpdate of
          SOME (SOME f) => [mkAttr (OdfNs.nsTable, "table", "formula", f)]
        | _ => []
      val (vAttrs, dispOpt) = valueAttrsAndDisplay cv
      val pNodes =
        case dispOpt of
          NONE => []
        | SOME s => [#node txt "p" [] (OdfOdt.encodeWhitespaceNodes s)]
      val keptChildren = List.filter (fn n => not (isTextPNode n)) (#children old)
      val cellName = {uri = SOME OdfNs.nsTable, localName = "table-cell", prefix = SOME "table"}
    in
      {name = cellName, namespaces = #namespaces old,
       attributes = keptAttrs @ vAttrs @ fAttrs,
       children = keptChildren @ pNodes}
    end

  (* Surgically split a repeated cell span at 1-based `targetCol` inside a row! *)
  fun mutateRowCell (rowEl : Xml.element, targetCol : IntInf.int, mutateCell : Xml.element -> Xml.element) : Xml.element =
    let
      val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      fun makeEmptyCell (rep : IntInf.int) =
        if IntInf.<= (rep, z0) then []
        else [Xml.Element (setRepeatAttrInf (#el tbl "table-cell" [] [], "number-columns-repeated", rep))]
      fun walk (curCol : IntInf.int, [], accRev : Xml.node list) : Xml.node list =
            if IntInf.<= (curCol, targetCol) then
              let
                val gap = makeEmptyCell (IntInf.- (targetCol, curCol))
                val fresh = mutateCell (#el tbl "table-cell" [] [])
              in List.rev (Xml.Element fresh :: List.revAppend (gap, accRev)) end
            else List.rev accRev
        | walk (curCol, (n as Xml.Element ch) :: rest, accRev) =
            if #uri (#name ch) = SOME OdfNs.nsTable andalso (#localName (#name ch) = "table-cell" orelse #localName (#name ch) = "covered-table-cell") then
              let
                val rep = cellRepeatInf ch
                val nextCol = IntInf.+ (curCol, rep)
              in
                if IntInf.>= (targetCol, curCol) andalso IntInf.< (targetCol, nextCol) then
                  let
                    val beforeCnt = IntInf.- (targetCol, curCol)
                    val afterCnt = IntInf.- (IntInf.- (nextCol, z1), targetCol)
                    val beforeNs =
                      if IntInf.> (beforeCnt, z0) then [Xml.Element (setRepeatAttrInf (ch, "number-columns-repeated", beforeCnt))]
                      else []
                    val single = setRepeatAttrInf (ch, "number-columns-repeated", z1)
                    val mutated = mutateCell single
                    val afterNs =
                      if IntInf.> (afterCnt, z0) then [Xml.Element (setRepeatAttrInf (ch, "number-columns-repeated", afterCnt))]
                      else []
                  in
                    List.rev accRev @ beforeNs @ [Xml.Element mutated] @ afterNs @ rest
                  end
                else walk (nextCol, rest, n :: accRev)
              end
            else walk (curCol, rest, n :: accRev)
        | walk (curCol, n :: rest, accRev) = walk (curCol, rest, n :: accRev)
    in
      {name = #name rowEl, namespaces = #namespaces rowEl, attributes = #attributes rowEl,
       children = walk (z1, #children rowEl, [])}
    end

  fun isRowGroupElem (ch : Xml.element) : bool =
    #uri (#name ch) = SOME OdfNs.nsTable andalso
    (let val loc = #localName (#name ch)
     in loc = "table-header-rows" orelse loc = "table-rows" orelse loc = "table-row-group" end)

  (* Surgically split a repeated row span at 1-based `targetRow` inside a table
     (descending into table-header-rows / table-rows / table-row-group as needed)! *)
  fun mutateSheetCell (ed : editor, sheetName : string, targetRowInt : int, targetColInt : int,
                       mutateCell : Xml.element -> Xml.element) : unit =
    if targetRowInt < 1 orelse targetColInt < 1 then ()
    else
      let
        val targetRow = IntInf.fromInt targetRowInt
        val targetCol = IntInf.fromInt targetColInt
        val tbl = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
        fun makeEmptyRow (rep : IntInf.int) =
          if IntInf.<= (rep, z0) then []
          else [Xml.Element (setRepeatAttrInf (#el tbl "table-row" [] [], "number-rows-repeated", rep))]

        fun walkNodes (depth : int, curRow : IntInf.int, nodes : Xml.node list, done : bool)
                      : Xml.node list * IntInf.int * bool =
          if depth >= maxRowContainerDepth then (nodes, curRow, done)
          else
            let
              fun lp (r : IntInf.int, [], accRev, d) = (List.rev accRev, r, d)
                | lp (r, (n as Xml.Element ch) :: rest, accRev, d) =
                    if d then lp (r, rest, n :: accRev, true)
                    else if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table-row" then
                      let
                        val rep = rowRepeatInf ch
                        val nextRow = IntInf.+ (r, rep)
                      in
                        if IntInf.>= (targetRow, r) andalso IntInf.< (targetRow, nextRow) then
                          let
                            val beforeCnt = IntInf.- (targetRow, r)
                            val afterCnt = IntInf.- (IntInf.- (nextRow, z1), targetRow)
                            val beforeNs =
                              if IntInf.> (beforeCnt, z0) then [Xml.Element (setRepeatAttrInf (ch, "number-rows-repeated", beforeCnt))]
                              else []
                            val singleRow = setRepeatAttrInf (ch, "number-rows-repeated", z1)
                            val mutatedRow = mutateRowCell (singleRow, targetCol, mutateCell)
                            val afterNs =
                              if IntInf.> (afterCnt, z0) then [Xml.Element (setRepeatAttrInf (ch, "number-rows-repeated", afterCnt))]
                              else []
                            val outNodes = List.rev accRev @ beforeNs @ [Xml.Element mutatedRow] @ afterNs @ rest
                          in (outNodes, nextRow, true) end
                        else lp (nextRow, rest, n :: accRev, false)
                      end
                    else if isRowGroupElem ch then
                      let
                        val (subCh, r', d') = walkNodes (depth + 1, r, #children ch, false)
                        val ch' = {name = #name ch, namespaces = #namespaces ch, attributes = #attributes ch, children = subCh}
                      in lp (r', rest, Xml.Element ch' :: accRev, d') end
                    else lp (r, rest, n :: accRev, false)
                | lp (r, n :: rest, accRev, d) = lp (r, rest, n :: accRev, d)
            in lp (curRow, nodes, [], done) end

        fun editTable (tEl : Xml.element) : Xml.element =
          let
            val (ch1, endRow, done) = walkNodes (0, z1, #children tEl, false)
            val chFinal =
              if done then ch1
              else
                let
                  val gap = makeEmptyRow (IntInf.- (targetRow, endRow))
                  val freshRow = mutateRowCell (#el tbl "table-row" [] [], targetCol, mutateCell)
                in ch1 @ gap @ [Xml.Element freshRow] end
          in
            {name = #name tEl, namespaces = #namespaces tEl, attributes = #attributes tEl, children = chFinal}
          end
      in
        updateSpreadsheet (ed, fn ss =>
          let
            val found = ref false
            val idx = ref 0
            val ch' = List.map (fn n =>
              case n of
                Xml.Element ch =>
                  if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table" then
                    let
                      val i = !idx
                      val () = idx := i + 1
                    in
                      if sheetTableName (i, ch) = sheetName then
                        (found := true; Xml.Element (editTable ch))
                      else n
                    end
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
    mutateSheetCell (ed, sheet, row, col, fn old => updateCellElemPreserving (old, value, SOME NONE))

  fun setFormula (ed : editor) {sheet, row, col, formula, cachedValue} : unit =
    mutateSheetCell (ed, sheet, row, col, fn old =>
      updateCellElemPreserving (old, Option.getOpt (cachedValue, CellEmpty), SOME (SOME formula)))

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
          fun insertAnn ([], acc) = List.rev (annNode :: acc)
            | insertAnn ((n as Xml.Element c) :: rest, acc) =
                if #uri (#name c) = SOME OdfNs.nsTable andalso #localName (#name c) = "cell-range-source" then
                  insertAnn (rest, n :: acc)
                else List.rev acc @ (annNode :: n :: rest)
            | insertAnn (n :: rest, acc) = List.rev acc @ (annNode :: n :: rest)
        in {name = #name old, namespaces = #namespaces old, attributes = #attributes old, children = insertAnn (kept, [])} end)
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

  (* Single-pass O(R + U log U) batch cached-value updater for recalculate. *)
  fun rangeHits (startInf : IntInf.int, repInf : IntInf.int, m : 'a IntMap.map) : (int * 'a) list =
    if IntInf.> (startInf, maxIntInf) then []
    else
      let
        val lo = IntInf.toInt startInf
        val endInf = IntInf.+ (startInf, repInf)
        val hi = if IntInf.> (endInf, maxIntInf) then IntInf.toInt maxIntInf else IntInf.toInt endInf
        val hitsRev = IntMap.foldRange (fn (k, v, acc) => (k, v) :: acc) [] (lo, hi) m
      in
        List.rev hitsRev
      end

  fun updateRowBatch (rowEl : Xml.element, colMap : cell_value IntMap.map) : Xml.element =
    let
      fun splitCell (ch : Xml.element, curCol : IntInf.int, cRep : IntInf.int) : Xml.node list =
        case rangeHits (curCol, cRep, colMap) of
          [] => [Xml.Element ch]
        | hits =>
            let
              val endCol = IntInf.+ (curCol, cRep)
              fun lp (pos : IntInf.int, [], accRev : Xml.node list) =
                    let
                      val tail =
                        if IntInf.> (endCol, pos) then
                          [Xml.Element (setRepeatAttrInf (ch, "number-columns-repeated", IntInf.- (endCol, pos)))]
                        else []
                    in List.revAppend (accRev, tail) end
                | lp (pos, (cIdx, cv) :: rest, accRev) =
                    let
                      val cInf = IntInf.fromInt cIdx
                      val acc1 =
                        if IntInf.> (cInf, pos) then
                          Xml.Element (setRepeatAttrInf (ch, "number-columns-repeated", IntInf.- (cInf, pos))) :: accRev
                        else accRev
                      val single = setRepeatAttrInf (ch, "number-columns-repeated", z1)
                      val updated = updateCellElemPreserving (single, cv, NONE)
                    in lp (IntInf.+ (cInf, z1), rest, Xml.Element updated :: acc1) end
            in lp (curCol, hits, []) end

      fun walkCells (_, [], accRev) = List.rev accRev
        | walkCells (curCol, (n as Xml.Element ch) :: rest, accRev) =
            if #uri (#name ch) = SOME OdfNs.nsTable
               andalso (#localName (#name ch) = "table-cell" orelse #localName (#name ch) = "covered-table-cell") then
              let
                val cRep = cellRepeatInf ch
                val emitted = splitCell (ch, curCol, cRep)
              in walkCells (IntInf.+ (curCol, cRep), rest, List.revAppend (emitted, accRev)) end
            else walkCells (curCol, rest, n :: accRev)
        | walkCells (curCol, n :: rest, accRev) = walkCells (curCol, rest, n :: accRev)
    in
      {name = #name rowEl, namespaces = #namespaces rowEl, attributes = #attributes rowEl,
       children = walkCells (z1, #children rowEl, [])}
    end

  fun updateTableBatch (tEl : Xml.element, rowMap : cell_value IntMap.map IntMap.map) : Xml.element =
    let
      fun splitRow (ch : Xml.element, curRow : IntInf.int, rRep : IntInf.int) : Xml.node list =
        case rangeHits (curRow, rRep, rowMap) of
          [] => [Xml.Element ch]
        | hits =>
            let
              val endRow = IntInf.+ (curRow, rRep)
              fun lp (pos : IntInf.int, [], accRev : Xml.node list) =
                    let
                      val tail =
                        if IntInf.> (endRow, pos) then
                          [Xml.Element (setRepeatAttrInf (ch, "number-rows-repeated", IntInf.- (endRow, pos)))]
                        else []
                    in List.revAppend (accRev, tail) end
                | lp (pos, (rIdx, colMap) :: rest, accRev) =
                    let
                      val rInf = IntInf.fromInt rIdx
                      val acc1 =
                        if IntInf.> (rInf, pos) then
                          Xml.Element (setRepeatAttrInf (ch, "number-rows-repeated", IntInf.- (rInf, pos))) :: accRev
                        else accRev
                      val singleRow = setRepeatAttrInf (ch, "number-rows-repeated", z1)
                      val updatedRow = updateRowBatch (singleRow, colMap)
                    in lp (IntInf.+ (rInf, z1), rest, Xml.Element updatedRow :: acc1) end
            in lp (curRow, hits, []) end

      fun walkNodes (depth : int, curRow : IntInf.int, nodes : Xml.node list) : Xml.node list * IntInf.int =
        if depth >= maxRowContainerDepth then (nodes, curRow)
        else
          let
            fun lp (r, [], accRev) = (List.rev accRev, r)
              | lp (r, (n as Xml.Element ch) :: rest, accRev) =
                  if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table-row" then
                    let
                      val rRep = rowRepeatInf ch
                      val emitted = splitRow (ch, r, rRep)
                    in lp (IntInf.+ (r, rRep), rest, List.revAppend (emitted, accRev)) end
                  else if isRowGroupElem ch then
                    let
                      val (subCh, r') = walkNodes (depth + 1, r, #children ch)
                      val ch' = {name = #name ch, namespaces = #namespaces ch, attributes = #attributes ch, children = subCh}
                    in lp (r', rest, Xml.Element ch' :: accRev) end
                  else lp (r, rest, n :: accRev)
              | lp (r, n :: rest, accRev) = lp (r, rest, n :: accRev)
          in lp (curRow, nodes, []) end
      val (ch', _) = walkNodes (0, z1, #children tEl)
    in
      {name = #name tEl, namespaces = #namespaces tEl, attributes = #attributes tEl, children = ch'}
    end

  fun recalculate (ed : editor) : int =
    let
      val doc = !(#contentDoc ed)
      val nullDate = nullDateFromDoc doc
      val {evalAt, sheetCells} = makeDocEvaluator (doc, nullDate)
      val cnt = ref 0
      val updatesBySheet = ref StringMap.empty
      val () =
        List.app (fn (sh, cs) =>
          let
            val rowMapRef = ref IntMap.empty
            val () =
              List.app (fn c =>
                case #formula c of
                  NONE => ()
                | SOME _ =>
                    let
                      val fv = evalAt (sh, #row c, #col c)
                      val cv =
                        case fv of
                          Formula.VNum r =>
                            if Real.isFinite r then CellFloat r else CellString "#NUM!"
                        | Formula.VStr s => CellString s
                        | Formula.VBool b => CellBool b
                        | Formula.VErr e => CellString (Formula.errorToString e)
                        | _ => CellEmpty
                      val colMap0 = Option.getOpt (IntMap.find (!rowMapRef, #row c), IntMap.empty)
                    in
                      cnt := !cnt + 1;
                      rowMapRef := IntMap.insert (!rowMapRef, #row c, IntMap.insert (colMap0, #col c, cv))
                    end) cs
          in
            if not (IntMap.isEmpty (!rowMapRef)) then
              updatesBySheet := StringMap.insert (!updatesBySheet, sh, !rowMapRef)
            else ()
          end) sheetCells
      val () =
        if !cnt > 0 then
          updateSpreadsheet (ed, fn ss =>
            let
              val idx = ref 0
              val ch' = List.map (fn n =>
                case n of
                  Xml.Element ch =>
                    if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table" then
                      let
                        val i = !idx
                        val () = idx := i + 1
                        val nm = sheetTableName (i, ch)
                      in
                        case StringMap.find (!updatesBySheet, nm) of
                          SOME rowMap => Xml.Element (updateTableBatch (ch, rowMap))
                        | NONE => n
                      end
                    else n
                | _ => n) (#children ss)
            in {name = #name ss, namespaces = #namespaces ss, attributes = #attributes ss, children = ch'} end)
        else ()
    in !cnt end

  fun flushEditor (ed : editor) : unit =
    OdfPackage.setEntryXml (#pkgEd ed) {path = "content.xml", mediaType = "text/xml", doc = !(#contentDoc ed)}

  fun commitToBytes opts ed = (flushEditor ed; OdfPackage.commitToBytes opts (#pkgEd ed))
  fun commitToFile opts ed p = (flushEditor ed; OdfPackage.commitToFile opts (#pkgEd ed) p)
  fun commitAtomic opts ed p = (flushEditor ed; OdfPackage.commitAtomic opts (#pkgEd ed) p)
  fun commitToFlatXml ed = (flushEditor ed; OdfPackage.commitToFlatXml (#pkgEd ed))
end
