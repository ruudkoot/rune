(* O(1)-memory streaming .ods spreadsheet reader (Zip.streamEntry ->
   XmlStream.pushDecoder) and writer (XmlStream.writerToByteSink -> ZipStream
   with entry-0 mimetype at offset 30) (docs/plans/lib/odf.md, M8).

   Implements: ODF_ODS_STREAM *)
structure OdfOdsStream :> ODF_ODS_STREAM =
struct
  type stream_cell = {
    col : int,
    value : OdfOds.cell_value,
    formula : string option,
    displayText : string
  }

  type stream_row = {
    sheetName : string,
    row : int,
    cells : stream_cell list
  }

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val hugeRepeatSentinel = Option.valOf (IntInf.fromString "1000000000000000000000000000000")
  val maxIntInf =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => Option.valOf (IntInf.fromString "1000000000000000000")

  fun isDtdLimitCode (code : string) : bool =
    String.isPrefix "LIMIT-ENTITY-" code
    orelse String.isPrefix "LIMIT-EXPANDED-" code
    orelse String.isPrefix "LIMIT-DTD-" code

  val safeStreamXmlConfig : XmlConfig.config =
    let
      val base = XmlConfig.default
      val l = XmlConfig.limitsOf base
      val lim : XmlConfig.limits = {
        maxInputBytes = #maxInputBytes l,
        maxElementDepth = #maxElementDepth l,
        maxEntityDepth = SOME 0,
        maxEntityExpansions = SOME 0,
        maxExpandedBytes = SOME 0,
        maxAttributes = #maxAttributes l,
        maxTokenBytes = #maxTokenBytes l,
        maxDtdStates = SOME 0
      }
    in
      XmlConfig.withReportDtd true
        (XmlConfig.withResolver XmlConfig.Deny
          (XmlConfig.withLimits lim base))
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

  fun findAttrQ (attrs : XmlStream.raw_attr list, ns : string, loc : string) : string option =
    case List.find (fn a => #uri (#name a) = SOME ns andalso #localName (#name a) = loc) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun raiseXmlErr (e : XmlPos.error) =
    if #category e = XmlPos.Limit andalso isDtdLimitCode (#code e) then
      raise OdfPackage.OdfError {
        kind = OdfPackage.ForbiddenDoctype "content.xml",
        entry = SOME "content.xml",
        message = "<!DOCTYPE> / DTD expansion forbidden in ODF XML entry 'content.xml'"
      }
    else
      raise OdfPackage.OdfError {
        kind = OdfPackage.XmlError e,
        entry = SOME "content.xml",
        message = XmlPos.formatError e
      }

  fun raiseLimitErr (msg : string) =
    raise OdfPackage.OdfError {
      kind = OdfPackage.SecurityLimitExceeded,
      entry = SOME "content.xml",
      message = msg
    }

  fun foldRows (lim : OdfOds.read_limits) (pkg : OdfPackage.package) (f : stream_row * 'a -> 'a) (init : 'a) : 'a =
    let
      val maxRowsInf = IntInf.fromInt (Int.max (0, #maxExpandedRows lim))
      val maxCellsInf = IntInf.fromInt (Int.max (0, #maxExpandedCells lim))
      val accRef = ref init
      val decRef = ref (XmlStream.pushDecoder safeStreamXmlConfig)
      val tableDepthRef = ref 0
      val ignoreDepthRef = ref 0
      val sheetNameRef = ref ""
      val curRowRef = ref z1
      val rowRepRef = ref z1
      val inRowRef = ref false
      val curColRef = ref z1
      val inCellRef = ref false
      val cellRepRef = ref z1
      val cellVtRef = ref (NONE : string option)
      val cellValStrRef = ref (NONE : string option)
      val cellCurStrRef = ref (NONE : string option)
      val cellDateStrRef = ref (NONE : string option)
      val cellTimeStrRef = ref (NONE : string option)
      val cellBoolStrRef = ref (NONE : string option)
      val cellStrAttrRef = ref (NONE : string option)
      val cellFormulaRef = ref (NONE : string option)
      val pDepthRef = ref 0
      val pCountRef = ref 0
      val prevSpRef = ref false
      val spaceBudgetRef = ref 65536
      val textBuf = CharBuf.new 64
      val rowCellsRev = ref ([] : (int * int * OdfOds.cell_value * string option * string) list)
      val rowNonEmptyCellsRef = ref z0
      val expandedCells = ref z0
      val expandedRows = ref z0

      fun decodeCurCell () : OdfOds.cell_value * string =
        let
          val disp = CharBuf.toString textBuf
          val v =
            case !cellVtRef of
              NONE => if disp = "" then OdfOds.CellEmpty else OdfOds.CellString disp
            | SOME "float" =>
                (case Option.mapPartial parseRealAscii (!cellValStrRef) of
                   SOME r => OdfOds.CellFloat r | NONE => OdfOds.CellEmpty)
            | SOME "percentage" =>
                (case Option.mapPartial parseRealAscii (!cellValStrRef) of
                   SOME r => OdfOds.CellPercentage r | NONE => OdfOds.CellEmpty)
            | SOME "currency" =>
                OdfOds.CellCurrency {
                  amount = Option.getOpt (Option.mapPartial parseRealAscii (!cellValStrRef), 0.0),
                  currency = Option.getOpt (!cellCurStrRef, "USD")
                }
            | SOME "date" => OdfOds.CellDate (Option.getOpt (!cellDateStrRef, disp))
            | SOME "time" =>
                (case Option.mapPartial OdfUnit.parseIsoDuration (!cellTimeStrRef) of
                   SOME d => OdfOds.CellTime d | NONE => OdfOds.CellEmpty)
            | SOME "boolean" =>
                OdfOds.CellBool (Option.map Ascii.trim (!cellBoolStrRef) = SOME "true")
            | SOME "string" => OdfOds.CellString (Option.getOpt (!cellStrAttrRef, disp))
            | SOME _ => OdfOds.CellEmpty
        in (v, disp) end

      fun handleEvent (ev : XmlStream.event) : unit =
        case ev of
          XmlStream.Doctype _ =>
            raise OdfPackage.OdfError {
              kind = OdfPackage.ForbiddenDoctype "content.xml",
              entry = SOME "content.xml",
              message = "<!DOCTYPE> forbidden in ODF XML entry 'content.xml'"
            }
        | XmlStream.StartElement {name, attributes, ...} =>
            let val uri = Option.getOpt (#uri name, "") val loc = #localName name
            in
              if (uri = OdfNs.nsOffice andalso loc = "annotation")
                 orelse (uri = OdfNs.nsText andalso loc = "note") then
                ignoreDepthRef := !ignoreDepthRef + 1
              else if !ignoreDepthRef > 0 then ()
              else if uri = OdfNs.nsTable andalso loc = "table" then
                let val d = !tableDepthRef
                in
                  tableDepthRef := d + 1;
                  if d = 0 then
                    (sheetNameRef := Option.getOpt (findAttrQ (attributes, OdfNs.nsTable, "name"), "Sheet1");
                     curRowRef := z1)
                  else ()
                end
              else if !tableDepthRef <> 1 then ()
              else if uri = OdfNs.nsTable andalso loc = "table-row" then
                (inRowRef := true;
                 rowRepRef := parseRepeatInf (findAttrQ (attributes, OdfNs.nsTable, "number-rows-repeated"));
                 curColRef := z1;
                 rowCellsRev := [];
                 rowNonEmptyCellsRef := z0)
              else if !inRowRef andalso not (!inCellRef) andalso uri = OdfNs.nsTable andalso loc = "covered-table-cell" then
                let val rep = parseRepeatInf (findAttrQ (attributes, OdfNs.nsTable, "number-columns-repeated"))
                in curColRef := IntInf.+ (!curColRef, rep) end
              else if !inRowRef andalso not (!inCellRef) andalso uri = OdfNs.nsTable andalso loc = "table-cell" then
                (inCellRef := true;
                 cellRepRef := parseRepeatInf (findAttrQ (attributes, OdfNs.nsTable, "number-columns-repeated"));
                 cellVtRef := findAttrQ (attributes, OdfNs.nsOffice, "value-type");
                 cellValStrRef := findAttrQ (attributes, OdfNs.nsOffice, "value");
                 cellCurStrRef := findAttrQ (attributes, OdfNs.nsOffice, "currency");
                 cellDateStrRef := findAttrQ (attributes, OdfNs.nsOffice, "date-value");
                 cellTimeStrRef := findAttrQ (attributes, OdfNs.nsOffice, "time-value");
                 cellBoolStrRef := findAttrQ (attributes, OdfNs.nsOffice, "boolean-value");
                 cellStrAttrRef := findAttrQ (attributes, OdfNs.nsOffice, "string-value");
                 cellFormulaRef := findAttrQ (attributes, OdfNs.nsTable, "formula");
                 CharBuf.clear textBuf;
                 pDepthRef := 0;
                 pCountRef := 0;
                 prevSpRef := false;
                 spaceBudgetRef := 65536)
              else if !inCellRef andalso uri = OdfNs.nsText andalso (loc = "p" orelse loc = "h") then
                (if !pDepthRef = 0 then
                   (if !pCountRef > 0 then CharBuf.pushChar (textBuf, #"\n") else ();
                    pCountRef := !pCountRef + 1;
                    prevSpRef := false)
                 else ();
                 pDepthRef := !pDepthRef + 1)
              else if !pDepthRef > 0 andalso uri = OdfNs.nsText andalso loc = "s" then
                let
                  val cnt =
                    case findAttrQ (attributes, OdfNs.nsText, "c") of
                      NONE => 1
                    | SOME s => Option.getOpt (parseNonNegIntCapped (s, 4096), 1)
                  val capped = Int.min (cnt, !spaceBudgetRef)
                in
                  spaceBudgetRef := !spaceBudgetRef - capped;
                  if capped > 0 then CharBuf.pushString (textBuf, CharVector.tabulate (capped, fn _ => #" ")) else ();
                  prevSpRef := false
                end
              else if !pDepthRef > 0 andalso uri = OdfNs.nsText andalso loc = "tab" then
                (CharBuf.pushChar (textBuf, #"\t"); prevSpRef := false)
              else if !pDepthRef > 0 andalso uri = OdfNs.nsText andalso loc = "line-break" then
                (CharBuf.pushChar (textBuf, #"\n"); prevSpRef := false)
              else ()
            end
        | XmlStream.Characters {text, ...} =>
            if !pDepthRef > 0 andalso !ignoreDepthRef = 0 andalso !tableDepthRef = 1 then
              prevSpRef := collapseWsRun (text, !prevSpRef, textBuf)
            else ()
        | XmlStream.EndElement name =>
            let val uri = Option.getOpt (#uri name, "") val loc = #localName name
            in
              if (uri = OdfNs.nsOffice andalso loc = "annotation")
                 orelse (uri = OdfNs.nsText andalso loc = "note") then
                (if !ignoreDepthRef > 0 then ignoreDepthRef := !ignoreDepthRef - 1 else ())
              else if !ignoreDepthRef > 0 then ()
              else if uri = OdfNs.nsTable andalso loc = "table" then
                (if !tableDepthRef > 0 then tableDepthRef := !tableDepthRef - 1 else ())
              else if !tableDepthRef <> 1 then ()
              else if !inCellRef andalso uri = OdfNs.nsText andalso (loc = "p" orelse loc = "h") then
                (if !pDepthRef > 0 then pDepthRef := !pDepthRef - 1 else ())
              else if !inCellRef andalso uri = OdfNs.nsTable andalso loc = "table-cell" then
                let
                  val (v, disp) = decodeCurCell ()
                  val col0 = !curColRef
                  val rep = !cellRepRef
                  val () = inCellRef := false
                  val () = pDepthRef := 0
                  val () = curColRef := IntInf.+ (col0, rep)
                  val nonEmptyVal = case v of OdfOds.CellEmpty => false | _ => true
                in
                  if nonEmptyVal orelse isSome (!cellFormulaRef) then
                    let
                      val rRep = !rowRepRef
                      val nextRowCells = IntInf.+ (!rowNonEmptyCellsRef, rep)
                      val projRows = IntInf.+ (!expandedRows, rRep)
                      val projCells = IntInf.+ (!expandedCells, IntInf.* (rRep, nextRowCells))
                      val lastRow = IntInf.- (IntInf.+ (!curRowRef, rRep), z1)
                      val lastCol = IntInf.- (IntInf.+ (col0, rep), z1)
                    in
                      if IntInf.> (projRows, maxRowsInf) orelse IntInf.> (projCells, maxCellsInf) then
                        raiseLimitErr "ODF streaming spreadsheet repetition bomb exceeded limit"
                      else if IntInf.> (lastRow, maxIntInf) orelse IntInf.> (lastCol, maxIntInf) then
                        raiseLimitErr "ODF streaming spreadsheet coordinate exceeded integer range"
                      else
                        (rowNonEmptyCellsRef := nextRowCells;
                         rowCellsRev := (IntInf.toInt col0, IntInf.toInt rep, v, !cellFormulaRef, disp) :: !rowCellsRev)
                    end
                  else ()
                end
              else if !inRowRef andalso uri = OdfNs.nsTable andalso loc = "table-row" then
                let
                  val () = inRowRef := false
                  val r0 = !curRowRef
                  val rRep = !rowRepRef
                  val nonEmpty = List.rev (!rowCellsRev)
                  val cellsPerRow = !rowNonEmptyCellsRef
                  val () = rowCellsRev := []
                  val () = rowNonEmptyCellsRef := z0
                  val () = curRowRef := IntInf.+ (r0, rRep)
                in
                  if null nonEmpty then ()
                  else
                    let
                      val newRows = IntInf.+ (!expandedRows, rRep)
                      val newCells = IntInf.+ (!expandedCells, IntInf.* (rRep, cellsPerRow))
                      val () =
                        if IntInf.> (newRows, maxRowsInf) orelse IntInf.> (newCells, maxCellsInf) then
                          raiseLimitErr "ODF streaming spreadsheet repetition bomb exceeded limit"
                        else (expandedRows := newRows; expandedCells := newCells)
                      val r0Int = IntInf.toInt r0
                      val rRepInt = IntInf.toInt rRep
                      val expandedRowCells =
                        List.concat (List.map (fn (c0, cRep, v, fOpt, d) =>
                          List.tabulate (cRep, fn dc => {col = c0 + dc, value = v, formula = fOpt, displayText = d})) nonEmpty)
                      fun emit (dr : int) =
                        if dr >= rRepInt then ()
                        else
                          (accRef := f ({sheetName = !sheetNameRef, row = r0Int + dr, cells = expandedRowCells}, !accRef);
                           emit (dr + 1))
                    in emit 0 end
                end
              else ()
            end
        | _ => ()

      fun feedSlice (sl : Word8VectorSlice.slice) : unit =
        let
          val n = Word8VectorSlice.length sl
          val chunkSz = 4096
          fun lp (off : int) =
            if off >= n then ()
            else
              let
                val take = Int.min (chunkSz, n - off)
                val sub = Word8VectorSlice.subslice (sl, off, SOME take)
                val (evs, dec') = XmlStream.feed (!decRef, sub)
                val () = decRef := dec'
                val () = List.app (fn (ev, _) => handleEvent ev) evs
              in
                lp (off + take)
              end
        in
          lp 0
        end
        handle XmlPos.XmlError e => raiseXmlErr e

      val () = OdfPackage.streamEntry (pkg, "content.xml", feedSlice)
      val tailEvs = XmlStream.finishPush (!decRef)
        handle XmlPos.XmlError e => raiseXmlErr e
      val () = List.app (fn (ev, _) => handleEvent ev) tailEvs
    in
      !accRef
    end

  fun appRows lim pkg f = foldRows lim pkg (fn (r, ()) => f r) ()

  (* ---- O(1)-Memory Streaming .ods Writer ---- *)

  type writer = {
    version : OdfNs.odf_version,
    zipWriter : ZipStream.writer,
    entryWriter : ZipStream.entry_writer,
    xmlWriter : XmlStream.writer,
    inSheet : bool ref,
    finished : bool ref
  }

  type sheet_writer = writer

  fun qn (ns, pref, loc) : XmlName.qname = {uri = SOME ns, prefix = SOME pref, localName = loc}
  fun rawA (ns, pref, loc, v) : XmlStream.raw_attr =
    {name = qn (ns, pref, loc), value = v, attrType = XmlDtd.CData, specified = true}

  fun needsWsEncoding (s : string) : bool =
    let
      val n = String.size s
      fun scan (i, prevSp) =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in
            if c = #"\t" orelse c = #"\n" orelse c = #"\r" then true
            else if c = #" " then
              if i = 0 orelse prevSp then true
              else scan (i + 1, true)
            else scan (i + 1, false)
          end
    in scan (0, false) end

  fun writeWhitespaceEvents (xw : XmlStream.writer, s : string) : unit =
    if s = "" then ()
    else if not (needsWsEncoding s) then
      XmlStream.writeEvent (xw, XmlStream.Characters {text = s, ignorable = false, cdata = false})
    else
      let
        val n = String.size s
        val buf = CharBuf.new (Int.min (n, 256))
        fun flushTxt () =
          if CharBuf.length buf > 0 then
            (XmlStream.writeEvent (xw, XmlStream.Characters {text = CharBuf.toString buf, ignorable = false, cdata = false});
             CharBuf.clear buf)
          else ()
        fun emitEmptyEl (loc : string, attrs : XmlStream.raw_attr list) =
          (XmlStream.writeEvent (xw, XmlStream.StartElement {
             name = qn (OdfNs.nsText, "text", loc), namespaces = [], attributes = attrs, empty = true
           });
           XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsText, "text", loc))))
        fun emitSpaces (cnt : int, atStart : bool) =
          if cnt <= 0 then ()
          else if atStart then
            let val attrs = if cnt = 1 then [] else [rawA (OdfNs.nsText, "text", "c", Int.toString cnt)]
            in flushTxt (); emitEmptyEl ("s", attrs) end
          else if cnt = 1 then
            CharBuf.pushChar (buf, #" ")
          else
            let
              val rem = cnt - 1
              val attrs = if rem = 1 then [] else [rawA (OdfNs.nsText, "text", "c", Int.toString rem)]
            in CharBuf.pushChar (buf, #" "); flushTxt (); emitEmptyEl ("s", attrs) end
        fun lp (i : int, atStart : bool) =
          if i >= n then flushTxt ()
          else
            let val c = String.sub (s, i)
            in
              if c = #" " then
                let
                  fun countSp j = if j < n andalso String.sub (s, j) = #" " then countSp (j + 1) else j
                  val j = countSp (i + 1)
                in emitSpaces (j - i, atStart); lp (j, false) end
              else if c = #"\t" then
                (flushTxt (); emitEmptyEl ("tab", []); lp (i + 1, false))
              else if c = #"\r" then
                let val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
                in flushTxt (); emitEmptyEl ("line-break", []); lp (nextI, false) end
              else if c = #"\n" then
                (flushTxt (); emitEmptyEl ("line-break", []); lp (i + 1, false))
              else
                (CharBuf.pushChar (buf, c); lp (i + 1, false))
            end
      in lp (0, true) end

  fun initWriter (ver : OdfNs.odf_version, zw : ZipStream.writer) : writer =
    let
      val mime = OdfNs.mimeTypeOf OdfNs.Spreadsheet
      (* Entry 0: uncompressed mimetype at exact byte offset 30, zero extra fields! *)
      val () = ZipStream.addStoredRaw zw {name = "mimetype", data = Byte.stringToBytes mime, dosTime = NONE}
      val ew = ZipStream.beginEntry zw (Zip.makeEntryHeader "content.xml")
      val xw = XmlStream.writerToByteSink XmlStream.defaultWriteOptions
                 (fn sl => ZipStream.writeChunk (ew, sl))
      val () = XmlStream.writeEvent (xw, XmlStream.XmlDecl {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE})
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsOffice, "office", "document-content"),
        namespaces = [
          {prefix = SOME "office", uri = OdfNs.nsOffice},
          {prefix = SOME "table", uri = OdfNs.nsTable},
          {prefix = SOME "text", uri = OdfNs.nsText}
        ],
        attributes = [rawA (OdfNs.nsOffice, "office", "version", OdfNs.versionToString ver)],
        empty = false
      })
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsOffice, "office", "body"), namespaces = [], attributes = [], empty = false
      })
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qn (OdfNs.nsOffice, "office", "spreadsheet"), namespaces = [], attributes = [], empty = false
      })
    in
      {version = ver, zipWriter = zw, entryWriter = ew, xmlWriter = xw,
       inSheet = ref false, finished = ref false}
    end

  fun writeToFile {version, zipOptions} path =
    initWriter (version, ZipStream.writeToFile zipOptions path)

  fun writeToBytes {version, zipOptions} =
    let val (zw, done) = ZipStream.writeToBytes zipOptions
    in (initWriter (version, zw), done) end

  fun closeActiveSheet (w : writer) : unit =
    if !(#inSheet w) then
      (#inSheet w := false;
       XmlStream.writeEvent (#xmlWriter w, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table"))))
    else ()

  fun endSheet (sw : sheet_writer) : unit = closeActiveSheet sw

  fun beginSheet (w : writer) (name : string) : sheet_writer =
    if !(#finished w) then raise Fail "OdfOdsStream.beginSheet: writer already finished"
    else
      let
        val () = closeActiveSheet w
        val xw = #xmlWriter w
      in
        #inSheet w := true;
        XmlStream.writeEvent (xw, XmlStream.StartElement {
          name = qn (OdfNs.nsTable, "table", "table"),
          namespaces = [],
          attributes = [rawA (OdfNs.nsTable, "table", "name", name)],
          empty = false
        });
        XmlStream.writeEvent (xw, XmlStream.StartElement {
          name = qn (OdfNs.nsTable, "table", "table-column"),
          namespaces = [], attributes = [], empty = true
        });
        XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-column")));
        w
      end

  fun writeRow (sw : sheet_writer) (cells : OdfOds.cell_value list) : unit =
    if !(#finished sw) then raise Fail "OdfOdsStream.writeRow: writer already finished"
    else if not (!(#inSheet sw)) then raise Fail "OdfOdsStream.writeRow: no active sheet"
    else
      let
        val xw = #xmlWriter sw
        val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
          name = qn (OdfNs.nsTable, "table", "table-row"), namespaces = [], attributes = [], empty = false
        })
        fun writeCell (cv : OdfOds.cell_value) =
          let
            val (attrs, dispOpt) =
              case cv of
                OdfOds.CellEmpty => ([], NONE)
              | OdfOds.CellFloat r =>
                  let val s = OdfUnit.formatReal r
                  in ([rawA (OdfNs.nsOffice, "office", "value-type", "float"), rawA (OdfNs.nsOffice, "office", "value", s)], SOME s) end
              | OdfOds.CellPercentage r =>
                  let val s = OdfUnit.formatReal r
                  in ([rawA (OdfNs.nsOffice, "office", "value-type", "percentage"), rawA (OdfNs.nsOffice, "office", "value", s)], SOME (OdfUnit.formatReal (r * 100.0) ^ "%")) end
              | OdfOds.CellCurrency {amount, currency} =>
                  let val s = OdfUnit.formatReal amount
                  in ([rawA (OdfNs.nsOffice, "office", "value-type", "currency"), rawA (OdfNs.nsOffice, "office", "value", s), rawA (OdfNs.nsOffice, "office", "currency", currency)], SOME (currency ^ " " ^ s)) end
              | OdfOds.CellDate ds => ([rawA (OdfNs.nsOffice, "office", "value-type", "date"), rawA (OdfNs.nsOffice, "office", "date-value", ds)], SOME ds)
              | OdfOds.CellTime dur =>
                  let val s = OdfUnit.formatIsoDuration dur
                  in ([rawA (OdfNs.nsOffice, "office", "value-type", "time"), rawA (OdfNs.nsOffice, "office", "time-value", s)], SOME s) end
              | OdfOds.CellBool b =>
                  let val s = if b then "true" else "false"
                  in ([rawA (OdfNs.nsOffice, "office", "value-type", "boolean"), rawA (OdfNs.nsOffice, "office", "boolean-value", s)], SOME (if b then "TRUE" else "FALSE")) end
              | OdfOds.CellString s => ([rawA (OdfNs.nsOffice, "office", "value-type", "string")], SOME s)
          in
            case dispOpt of
              NONE =>
                (XmlStream.writeEvent (xw, XmlStream.StartElement {
                   name = qn (OdfNs.nsTable, "table", "table-cell"), namespaces = [], attributes = [], empty = true
                 });
                 XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-cell"))))
            | SOME txt =>
                (XmlStream.writeEvent (xw, XmlStream.StartElement {
                   name = qn (OdfNs.nsTable, "table", "table-cell"), namespaces = [], attributes = attrs, empty = false
                 });
                 XmlStream.writeEvent (xw, XmlStream.StartElement {
                   name = qn (OdfNs.nsText, "text", "p"), namespaces = [], attributes = [], empty = false
                 });
                 writeWhitespaceEvents (xw, txt);
                 XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsText, "text", "p")));
                 XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-cell"))))
          end
        val () = List.app writeCell cells
      in
        XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsTable, "table", "table-row")))
      end

  fun finishWriter (w : writer) : unit =
    if !(#finished w) then ()
    else
      let
        val () = #finished w := true
        val () = closeActiveSheet w
        val xw = #xmlWriter w
        val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsOffice, "office", "spreadsheet")))
        val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsOffice, "office", "body")))
        val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qn (OdfNs.nsOffice, "office", "document-content")))
        val () = XmlStream.finishWriter xw
        val () = ZipStream.endEntry (#entryWriter w)
        val verStr = OdfNs.versionToString (#version w)
        val mfStr =
          "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
          "<manifest:manifest xmlns:manifest=\"" ^ OdfNs.nsManifest ^ "\" manifest:version=\"" ^ verStr ^ "\">" ^
          "<manifest:file-entry manifest:full-path=\"/\" manifest:version=\"" ^ verStr ^ "\" manifest:media-type=\"" ^ OdfNs.mimeTypeOf OdfNs.Spreadsheet ^ "\"/>" ^
          "<manifest:file-entry manifest:full-path=\"content.xml\" manifest:media-type=\"text/xml\"/>" ^
          "</manifest:manifest>"
        val () = ZipStream.addEntry (#zipWriter w) (Zip.makeEntryHeader "META-INF/manifest.xml", Byte.stringToBytes mfStr)
      in
        ZipStream.finishWriter (#zipWriter w)
      end
end
