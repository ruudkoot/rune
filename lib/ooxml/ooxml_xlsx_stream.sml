(* Constant-memory O(1)-per-row streaming SpreadsheetML worksheet reader and
   writer (docs/plans/lib/ooxml.md, M8).

   Implements: OOXML_XLSX_STREAM *)
structure OoxmlXlsxStream :> OOXML_XLSX_STREAM =
struct
  type streamed_row = {
    rowIndex : int,
    cells : OoxmlXlsx.cell list
  }

  (* ---- Resource & coordinate bounds (31-bit safe) ---- *)

  val maxExcelRow = 1048576
  val maxExcelCol = 16384
  val maxStreamRows = 1048576
  val maxCellsPerRow = 16384
  val maxStreamCells = 20000000
  val maxCellVBytes = 1024 * 1024
  val maxCellFBytes = 65536
  val maxCellIsBytes = 1024 * 1024
  val maxSharedMasters = 16384
  val maxStyleEntries = 65536
  val maxNumStringLen = 1024
  val maxSafeInt = 1073741823

  val streamXmlCfg : XmlConfig.config =
    XmlConfig.withLimits {
      maxInputBytes = SOME (256 * 1024 * 1024),
      maxElementDepth = SOME 128,
      maxEntityDepth = SOME 0,
      maxEntityExpansions = SOME 0,
      maxExpandedBytes = SOME 0,
      maxAttributes = SOME 256,
      maxTokenBytes = SOME (16 * 1024 * 1024),
      maxDtdStates = SOME 0
    } (XmlConfig.withResolver XmlConfig.Deny XmlConfig.default)

  fun limitFail (partLabel : string, msg : string) =
    raise Opc.OpcError {kind = Opc.SecurityLimitExceeded, part = SOME partLabel, message = msg}

  fun rawAttr (attrs : XmlStream.raw_attr list, loc : string) : string option =
    case List.find (fn a => not (isSome (#uri (#name a))) andalso #localName (#name a) = loc) attrs of
      SOME a => SOME (#value a)
    | NONE =>
        (case List.find (fn a => #localName (#name a) = loc) attrs of
           SOME a => SOME (#value a)
         | NONE => NONE)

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
      raise Fail "OoxmlXlsxStream: non-finite number (NaN/Inf) cannot be serialized to SpreadsheetML"
    else if Real.== (r, 0.0) then "0"
    else String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

  fun isXmlWs (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun needsXmlSpace (s : string) : bool =
    let val n = String.size s
    in n > 0 andalso (isXmlWs (String.sub (s, 0)) orelse isXmlWs (String.sub (s, n - 1))) end

  fun parseIsoDateCell (raw : string) : OoxmlXlsx.cell_value =
    let val s = Ascii.trim raw
    in
      if String.size s = 0 then OoxmlXlsx.CEmpty
      else
        (OoxmlXlsx.CDate (CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond s)
         handle _ =>
           (OoxmlXlsx.CDate (DateTime.makePlain (CalendarFormat.fromIsoDate s, TimeOfDay.midnight))
            handle _ =>
              (OoxmlXlsx.CDate (DateTime.instantToUtcPlain
                                  (CalendarFormat.fromRfc3339
                                     {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s))
               handle _ => OoxmlXlsx.CString (OoxmlNs.decodeXstring raw))))
    end

  fun validateSheetName (name : string) : unit =
    let
      val n = String.size name
      val () = if n = 0 then raise Fail "OoxmlXlsxStream: worksheet name cannot be empty" else ()
      val () = if not (Utf8.isValid name) then raise Fail "OoxmlXlsxStream: worksheet name is not valid UTF-8" else ()
      val utf16Len = Utf8.foldl (fn (cp, acc) => acc + (if cp > 0xFFFF then 2 else 1)) 0 name
      val () = if utf16Len > 31 then raise Fail ("OoxmlXlsxStream: worksheet name '" ^ name ^ "' exceeds 31 characters") else ()
      val () =
        if String.sub (name, 0) = #"'" orelse String.sub (name, n - 1) = #"'" then
          raise Fail ("OoxmlXlsxStream: worksheet name '" ^ name ^ "' cannot begin or end with apostrophe")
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
          raise Fail ("OoxmlXlsxStream: worksheet name '" ^ name ^ "' contains forbidden character")
        else checkChars (i + 1)
    in checkChars 0 end

  (* ---- O(1)-memory streaming pull reader via Opc.streamPart -> XmlStream.pushDecoder ---- *)

  fun foldRows (wb : OoxmlXlsx.workbook, sh : OoxmlXlsx.sheet_info) (f : streamed_row * 'a -> 'a) (init : 'a) : 'a =
    if #isChartsheet sh orelse not (Opc.hasPart (OoxmlXlsx.packageOf wb, #partName sh)) then init
    else
      let
        val partLabel = OpcUri.toString (#partName sh)
        val sst = OoxmlXlsx.sharedStrings wb
        val accRef = ref init
        val decRef = ref (XmlStream.pushDecoder streamXmlCfg)
        val elemDepth = ref 0
        val sheetDataDepth = ref (NONE : int option)
        val rowDepth = ref (NONE : int option)
        val cellDepth = ref (NONE : int option)

        val curRowIdx = ref 0
        val nextAutoRow = ref 0
        val nextAutoCol = ref 0
        val totalRows = ref 0
        val totalCells = ref 0
        val rowCellCount = ref 0
        val rowCellsRev = ref ([] : OoxmlXlsx.cell list)

        val cRow = ref 0
        val cCol = ref 0
        val cType = ref "n"
        val cStyle = ref (NONE : int option)
        val hasV = ref false
        val hasF = ref false
        val hasIs = ref false
        val fType = ref "normal"
        val fSi = ref 0
        val fRef = ref (NONE : string option)

        val inV = ref false
        val inF = ref false
        val inIs = ref false
        val inR = ref false
        val inT = ref false

        val vBufRev = ref ([] : string list)
        val vBytes = ref 0
        val fBufRev = ref ([] : string list)
        val fBytes = ref 0
        val tBufRev = ref ([] : string list)
        val isRunsRev = ref ([] : string list)
        val isBytes = ref 0

        val sharedMasters = ref (IntMap.empty : (int * int * Formula.expr) IntMap.map)
        val sharedCount = ref 0

        fun onEvent (ev : XmlStream.event, _ : XmlPos.span) : unit =
          case ev of
            XmlStream.Doctype _ =>
              raise Opc.OpcError {
                kind = Opc.ForbiddenDoctype partLabel,
                part = SOME partLabel,
                message = "ISO/IEC 29500-2 section 9.1.4 forbids <!DOCTYPE> in OPC XML part '" ^ partLabel ^ "'"
              }
          | XmlStream.StartElement {name, attributes, ...} =>
              let
                val d = !elemDepth + 1
                val () = elemDepth := d
                val loc = #localName name
              in
                if not (isSome (!sheetDataDepth)) then
                  if d = 2 andalso loc = "sheetData" then sheetDataDepth := SOME d else ()
                else
                  case (!sheetDataDepth, !rowDepth, !cellDepth) of
                    (SOME sd, NONE, NONE) =>
                      if d = sd + 1 andalso loc = "row" then
                        let
                          val nextTr = !totalRows + 1
                          val () =
                            if nextTr > maxStreamRows then
                              limitFail (partLabel, "streamed worksheet row count exceeds limit")
                            else totalRows := nextTr
                          val rIdx =
                            case rawAttr (attributes, "r") of
                              SOME rStr =>
                                (case parseUnsignedBounded (rStr, 1, maxExcelRow) of
                                   SOME r1 => (nextAutoRow := r1; r1 - 1)
                                 | NONE => limitFail (partLabel, "invalid or out-of-bounds row attribute r='" ^ rStr ^ "'"))
                            | NONE =>
                                let val r = !nextAutoRow
                                in
                                  if r >= maxExcelRow then
                                    limitFail (partLabel, "implicit worksheet row index exceeds Excel limit")
                                  else (nextAutoRow := r + 1; r)
                                end
                        in
                          rowDepth := SOME d;
                          curRowIdx := rIdx;
                          nextAutoCol := 0;
                          rowCellCount := 0;
                          rowCellsRev := []
                        end
                      else ()
                  | (SOME _, SOME rd, NONE) =>
                      if d = rd + 1 andalso loc = "c" then
                        let
                          val nextRc = !rowCellCount + 1
                          val () =
                            if nextRc > maxCellsPerRow then
                              limitFail (partLabel, "streamed worksheet cells per row exceeds limit")
                            else rowCellCount := nextRc
                          val nextTc = !totalCells + 1
                          val () =
                            if nextTc > maxStreamCells then
                              limitFail (partLabel, "streamed worksheet total cell count exceeds limit")
                            else totalCells := nextTc
                          val (r, c) =
                            case rawAttr (attributes, "r") of
                              SOME refStr =>
                                (case Formula.parseA1 refStr of
                                   SOME cr => (nextAutoCol := #col cr + 1; (#row cr, #col cr))
                                 | NONE => limitFail (partLabel, "invalid or out-of-bounds cell reference r='" ^ refStr ^ "'"))
                            | NONE =>
                                let val col = !nextAutoCol
                                in
                                  if col >= maxExcelCol then
                                    limitFail (partLabel, "implicit worksheet column index exceeds Excel limit")
                                  else (nextAutoCol := col + 1; (!curRowIdx, col))
                                end
                        in
                          cellDepth := SOME d;
                          cRow := r; cCol := c;
                          cType := Option.getOpt (rawAttr (attributes, "t"), "n");
                          cStyle := Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxStyleEntries)) (rawAttr (attributes, "s"));
                          hasV := false; hasF := false; hasIs := false;
                          fType := "normal"; fSi := 0; fRef := NONE;
                          inV := false; inF := false; inIs := false; inR := false; inT := false;
                          vBufRev := []; vBytes := 0;
                          fBufRev := []; fBytes := 0;
                          tBufRev := []; isRunsRev := []; isBytes := 0
                        end
                      else ()
                  | (SOME _, SOME _, SOME cd) =>
                      if d = cd + 1 then
                        (case loc of
                           "v" => (hasV := true; inV := true)
                         | "f" =>
                             (hasF := true;
                              inF := true;
                              fType := Option.getOpt (rawAttr (attributes, "t"), "normal");
                              fSi := Option.getOpt (Option.mapPartial (fn s => parseUnsignedBounded (s, 0, maxSafeInt)) (rawAttr (attributes, "si")), 0);
                              fRef := rawAttr (attributes, "ref"))
                         | "is" => (hasIs := true; inIs := true)
                         | _ => ())
                      else if !inIs then
                        if d = cd + 2 then
                          (case loc of
                             "t" => (inT := true; tBufRev := [])
                           | "r" => inR := true
                           | _ => ())
                        else if d = cd + 3 andalso !inR andalso loc = "t" then
                          (inT := true; tBufRev := [])
                        else ()
                      else ()
                  | _ => ()
              end
          | XmlStream.Characters {text, ...} =>
              let val sz = String.size text
              in
                if !inV then
                  if sz > maxCellVBytes - !vBytes then
                    limitFail (partLabel, "streamed cell <v> value exceeds byte limit")
                  else (vBytes := !vBytes + sz; vBufRev := text :: !vBufRev)
                else if !inF then
                  if sz > maxCellFBytes - !fBytes then
                    limitFail (partLabel, "streamed cell <f> formula exceeds byte limit")
                  else (fBytes := !fBytes + sz; fBufRev := text :: !fBufRev)
                else if !inT then
                  if sz > maxCellIsBytes - !isBytes then
                    limitFail (partLabel, "streamed cell <is> inline string exceeds byte limit")
                  else (isBytes := !isBytes + sz; tBufRev := text :: !tBufRev)
                else ()
              end
          | XmlStream.EndElement _ =>
              let
                val d = !elemDepth
                val () =
                  case !cellDepth of
                    SOME cd =>
                      if !inT andalso ((d = cd + 2 andalso not (!inR)) orelse (d = cd + 3 andalso !inR)) then
                        let val decoded = OoxmlNs.decodeXstring (String.concat (List.rev (!tBufRev)))
                        in
                          inT := false;
                          tBufRev := [];
                          isRunsRev := decoded :: !isRunsRev
                        end
                      else if !inR andalso d = cd + 2 then inR := false
                      else if !inIs andalso d = cd + 1 then inIs := false
                      else if !inV andalso d = cd + 1 then inV := false
                      else if !inF andalso d = cd + 1 then inF := false
                      else if d = cd then
                        let
                          val row = !cRow
                          val col = !cCol
                          val vTxt = String.concat (List.rev (!vBufRev))
                          val isTxt = String.concat (List.rev (!isRunsRev))
                          val fTxt = String.concat (List.rev (!fBufRev))
                          val value =
                            case !cType of
                              "s" =>
                                if not (!hasV) then OoxmlXlsx.CEmpty
                                else
                                  (case parseUnsignedBounded (vTxt, 0, Vector.length sst - 1) of
                                     SOME idx => OoxmlXlsx.CString (Vector.sub (sst, idx))
                                   | NONE => OoxmlXlsx.CEmpty)
                            | "inlineStr" =>
                                if !hasIs then OoxmlXlsx.CString isTxt else OoxmlXlsx.CEmpty
                            | "str" =>
                                if !hasV then OoxmlXlsx.CString (OoxmlNs.decodeXstring vTxt) else OoxmlXlsx.CEmpty
                            | "b" =>
                                if not (!hasV) then OoxmlXlsx.CEmpty
                                else
                                  (case OoxmlUnit.parseOnOff vTxt of
                                     SOME b => OoxmlXlsx.CBool b
                                   | NONE => OoxmlXlsx.CEmpty)
                            | "e" =>
                                if not (!hasV) orelse String.size (Ascii.trim vTxt) = 0 then OoxmlXlsx.CEmpty
                                else OoxmlXlsx.CError (Option.getOpt (Formula.parseError vTxt, Formula.ErrValue))
                            | "d" =>
                                if !hasV then parseIsoDateCell vTxt else OoxmlXlsx.CEmpty
                            | _ =>
                                if not (!hasV) then OoxmlXlsx.CEmpty
                                else
                                  (case parseRealStrict vTxt of
                                     SOME r => OoxmlXlsx.CNumber r
                                   | NONE => OoxmlXlsx.CEmpty)
                          val fOpt =
                            if not (!hasF) then NONE
                            else
                              (case !fType of
                                 "shared" =>
                                   let val si = !fSi
                                   in
                                     case !fRef of
                                       SOME refRng =>
                                         (if String.size fTxt > 0 then
                                            let
                                              val () =
                                                if not (IntMap.member (!sharedMasters, si)) then
                                                  if !sharedCount >= maxSharedMasters then
                                                    limitFail (partLabel, "streamed shared formula master count exceeds limit")
                                                  else sharedCount := !sharedCount + 1
                                                else ()
                                            in
                                              (sharedMasters := IntMap.insert (!sharedMasters, si, (row, col, Formula.parse Formula.ExcelA1 fTxt)))
                                              handle Formula.FormulaError _ => ()
                                            end
                                          else ();
                                          SOME {text = fTxt, kind = OoxmlXlsx.FSharedMaster {si = si, refRange = refRng}})
                                     | NONE =>
                                         let
                                           val expanded =
                                             case IntMap.find (!sharedMasters, si) of
                                               SOME (mR, mC, mExpr) =>
                                                 Formula.toString Formula.ExcelA1 (Formula.shift {dRow = row - mR, dCol = col - mC} mExpr)
                                             | NONE =>
                                                 (if String.size fTxt > 0 andalso !sharedCount < maxSharedMasters then
                                                    ((sharedMasters := IntMap.insert (!sharedMasters, si, (row, col, Formula.parse Formula.ExcelA1 fTxt));
                                                      sharedCount := !sharedCount + 1)
                                                     handle Formula.FormulaError _ => ())
                                                  else ();
                                                  fTxt)
                                         in SOME {text = expanded, kind = OoxmlXlsx.FSharedRef si} end
                                   end
                               | "array" => SOME {text = fTxt, kind = OoxmlXlsx.FArray (Option.getOpt (!fRef, ""))}
                               | "dataTable" => SOME {text = fTxt, kind = OoxmlXlsx.FDataTable (Option.getOpt (!fRef, ""))}
                               | _ => SOME {text = fTxt, kind = OoxmlXlsx.FNormal})
                          val cell : OoxmlXlsx.cell = {
                            row = row, col = col, value = value,
                            styleIdx = !cStyle, formula = fOpt, raw = NONE
                          }
                        in
                          rowCellsRev := cell :: !rowCellsRev;
                          cellDepth := NONE;
                          vBufRev := []; fBufRev := []; tBufRev := []; isRunsRev := []
                        end
                      else ()
                  | NONE =>
                      (case !rowDepth of
                         SOME rd =>
                           if d = rd then
                             let val cells = List.rev (!rowCellsRev)
                             in
                               rowDepth := NONE;
                               rowCellsRev := [];
                               rowCellCount := 0;
                               accRef := f ({rowIndex = !curRowIdx, cells = cells}, !accRef)
                             end
                           else ()
                       | NONE =>
                           (case !sheetDataDepth of
                              SOME sd => if d = sd then sheetDataDepth := NONE else ()
                            | NONE => ()))
              in
                elemDepth := (if d > 0 then d - 1 else 0)
              end
          | _ => ()

        val () =
          (Opc.streamPart (OoxmlXlsx.packageOf wb, #partName sh, fn (sl : Word8VectorSlice.slice) =>
             let
               val (bv, base, len) = Word8VectorSlice.base sl
               fun feedChunks (off : int) : unit =
                 if off >= len then ()
                 else
                   let
                     val take = Int.min (4096, len - off)
                     val subSl = Word8VectorSlice.slice (bv, base + off, SOME take)
                     val (evs, dec') = XmlStream.feed (!decRef, subSl)
                   in
                     decRef := dec';
                     List.app onEvent evs;
                     feedChunks (off + take)
                   end
             in feedChunks 0 end);
           let val tailEvs = XmlStream.finishPush (!decRef)
           in List.app onEvent tailEvs end)
          handle XmlPos.XmlError err =>
            let val c = #code err
            in
              if #category err = XmlPos.Limit
                 andalso (c = "LIMIT-ENTITY-DEPTH" orelse c = "LIMIT-ENTITY-EXPANSIONS"
                          orelse c = "LIMIT-EXPANDED-BYTES" orelse c = "LIMIT-DTD-STATES"
                          orelse c = "LIMIT-DTD-DEPTH")
              then
                raise Opc.OpcError {
                  kind = Opc.ForbiddenDoctype partLabel,
                  part = SOME partLabel,
                  message = "ISO/IEC 29500-2 section 9.1.4 forbids <!DOCTYPE> and entity expansion in OPC XML part '" ^ partLabel ^ "'"
                }
              else
                raise Opc.OpcError {kind = Opc.XmlError err, part = SOME partLabel, message = XmlPos.formatError err}
            end
      in !accRef end

  fun appRows pair f = foldRows pair (fn (row, ()) => f row) ()

  (* ---- O(1)-memory streaming writer via XmlStream.writerToByteSink -> ZipStream ---- *)

  type writer = {
    conf : OoxmlNs.conformance,
    dateSys : OoxmlNumFmt.date_system,
    zWriter : ZipStream.writer,
    sheetsRev : (int * string) list ref,
    sheetNames : StringSet.set ref,
    nextIdx : int ref,
    activeSheet : bool ref,
    finished : bool ref
  }

  type sheet_writer = {
    parent : writer,
    ew : ZipStream.entry_writer,
    xw : XmlStream.writer,
    nsUri : string,
    lastRow : int ref,
    closed : bool ref
  }

  fun writeToFile {conformance, dateSystem, zipOptions} path : writer = {
    conf = conformance, dateSys = dateSystem,
    zWriter = ZipStream.writeToFile zipOptions path,
    sheetsRev = ref [], sheetNames = ref StringSet.empty,
    nextIdx = ref 1, activeSheet = ref false, finished = ref false
  }

  fun writeToBytes {conformance, dateSystem, zipOptions} : writer * (unit -> Word8Vector.vector) =
    let val (zw, done) = ZipStream.writeToBytes zipOptions
    in
      ({conf = conformance, dateSys = dateSystem, zWriter = zw,
        sheetsRev = ref [], sheetNames = ref StringSet.empty,
        nextIdx = ref 1, activeSheet = ref false, finished = ref false},
       done)
    end

  fun qSml (nsUri, loc) : XmlName.qname = {uri = SOME nsUri, prefix = NONE, localName = loc}
  fun rawAttrOf (k, v) : XmlStream.raw_attr = {name = XmlBuild.uname k, value = v, attrType = XmlDtd.CData, specified = true}

  fun beginSheet (w : writer) (name : string) : sheet_writer =
    let
      val () = if !(#finished w) then raise Fail "OoxmlXlsxStream: writer already finished" else ()
      val () = if !(#activeSheet w) then raise Fail "OoxmlXlsxStream: close previous sheet before beginSheet" else ()
      val () = validateSheetName name
      val lowNm = Ascii.toLower name
      val () =
        if StringSet.member (!(#sheetNames w), lowNm) then
          raise Fail ("OoxmlXlsxStream: duplicate worksheet name '" ^ name ^ "'")
        else ()
      val idx = !(#nextIdx w)
      val () = #nextIdx w := idx + 1
      val () = #sheetNames w := StringSet.add (!(#sheetNames w), lowNm)
      val () = #sheetsRev w := (idx, name) :: !(#sheetsRev w)
      val () = #activeSheet w := true
      val entryName = "xl/worksheets/sheet" ^ fmtIntA idx ^ ".xml"
      val ew = ZipStream.beginEntry (#zWriter w) (Zip.makeEntryHeader entryName)
      val xw = XmlStream.writerToByteSink
                 {version = XmlName.V1_0, writeXmlDecl = true, encoding = Encoding.Utf8, emptyElementSyntax = true}
                 (fn sl => ZipStream.writeChunk (ew, sl))
      val nsUri = OoxmlNs.nsUri (#conf w, OoxmlNs.NsSml)
      val rUri = OoxmlNs.nsUri (#conf w, OoxmlNs.NsRel)
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qSml (nsUri, "worksheet"),
        namespaces = [{prefix = NONE, uri = nsUri}, {prefix = SOME "r", uri = rUri}],
        attributes = [], empty = false
      })
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qSml (nsUri, "sheetData"), namespaces = [], attributes = [], empty = false
      })
    in
      {parent = w, ew = ew, xw = xw, nsUri = nsUri, lastRow = ref ~1, closed = ref false}
    end

  fun writeRow (sw : sheet_writer) {rowIndex : int, cells : (int * OoxmlXlsx.cell_value) list} =
    let
      val () = if !(#closed sw) then raise Fail "OoxmlXlsxStream: sheet already closed" else ()
      val () =
        if rowIndex < 0 orelse rowIndex >= maxExcelRow then
          raise Fail ("OoxmlXlsxStream: rowIndex out of bounds (" ^ fmtIntA rowIndex ^ ")")
        else ()
      val () =
        if rowIndex <= !(#lastRow sw) then
          raise Fail ("OoxmlXlsxStream: rowIndex " ^ fmtIntA rowIndex ^ " must be strictly greater than previous row " ^ fmtIntA (!(#lastRow sw)))
        else ()
      (* Validate column indices and ensure strictly ascending column order *)
      fun validateAndCheckSorted ([], _, isSorted) = isSorted
        | validateAndCheckSorted ((col, _) :: rest, prevCol, isSorted) =
            if col < 0 orelse col >= maxExcelCol then
              raise Fail ("OoxmlXlsxStream: column index out of bounds (" ^ fmtIntA col ^ ")")
            else
              validateAndCheckSorted (rest, col, isSorted andalso col > prevCol)
      val orderedCells =
        if validateAndCheckSorted (cells, ~1, true) then cells
        else
          let
            val sorted = ListSort.sort (fn ((c1, _), (c2, _)) => Int.compare (c1, c2)) cells
            fun checkNoDup [] = ()
              | checkNoDup [_] = ()
              | checkNoDup ((c1, _) :: (c2, v2) :: rest) =
                  if c1 = c2 then raise Fail ("OoxmlXlsxStream: duplicate column index " ^ fmtIntA c1 ^ " in row " ^ fmtIntA rowIndex)
                  else checkNoDup ((c2, v2) :: rest)
            val () = checkNoDup sorted
          in sorted end
      (* Validate numeric values before emitting start-tag so row XML never stays half-written on Fail *)
      val () =
        List.app (fn (_, cv) =>
          case cv of
            OoxmlXlsx.CNumber r =>
              if not (Real.isFinite r) then
                raise Fail "OoxmlXlsxStream: non-finite number (NaN/Inf) cannot be serialized to SpreadsheetML"
              else ()
          | _ => ()) orderedCells
      val () = #lastRow sw := rowIndex
      val xw = #xw sw
      val ns = #nsUri sw
      val r1 = rowIndex + 1
      val () = XmlStream.writeEvent (xw, XmlStream.StartElement {
        name = qSml (ns, "row"), namespaces = [],
        attributes = [rawAttrOf ("r", fmtIntA r1)], empty = false
      })
      fun emitCell (col : int, cv : OoxmlXlsx.cell_value) : unit =
        let
          val a1 = Formula.formatA1 {row = rowIndex, col = col, rowAbs = false, colAbs = false}
          fun emitV (tOpt : string option, txt : string) : unit =
            let
              val attrs = rawAttrOf ("r", a1) :: (case tOpt of SOME t => [rawAttrOf ("t", t)] | NONE => [])
            in
              XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "c"), namespaces = [], attributes = attrs, empty = false});
              XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "v"), namespaces = [], attributes = [], empty = false});
              if String.size txt > 0 then
                XmlStream.writeEvent (xw, XmlStream.Characters {text = txt, ignorable = false, cdata = false})
              else ();
              XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "v")));
              XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "c")))
            end
        in
          case cv of
            OoxmlXlsx.CEmpty => ()
          | OoxmlXlsx.CNumber r => emitV (NONE, fmtRealA r)
          | OoxmlXlsx.CBool b => emitV (SOME "b", if b then "1" else "0")
          | OoxmlXlsx.CError e => emitV (SOME "e", Formula.errorToString e)
          | OoxmlXlsx.CDate pl =>
              (case #conf (#parent sw) of
                 OoxmlNs.Strict => emitV (SOME "d", CalendarFormat.toIsoPlain pl)
               | OoxmlNs.Transitional => emitV (NONE, fmtRealA (OoxmlNumFmt.dateTimeToSerial (#dateSys (#parent sw)) pl)))
          | OoxmlXlsx.CString str =>
              let
                val enc = OoxmlNs.encodeXstring str
                val spAttr =
                  if needsXmlSpace enc
                  then [{name = {uri = SOME XmlName.xmlNamespace, prefix = SOME "xml", localName = "space"}, value = "preserve", attrType = XmlDtd.CData, specified = true}]
                  else []
              in
                XmlStream.writeEvent (xw, XmlStream.StartElement {
                  name = qSml (ns, "c"), namespaces = [],
                  attributes = [rawAttrOf ("r", a1), rawAttrOf ("t", "inlineStr")], empty = false
                });
                XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "is"), namespaces = [], attributes = [], empty = false});
                XmlStream.writeEvent (xw, XmlStream.StartElement {name = qSml (ns, "t"), namespaces = [], attributes = spAttr, empty = false});
                if String.size enc > 0 then
                  XmlStream.writeEvent (xw, XmlStream.Characters {text = enc, ignorable = false, cdata = false})
                else ();
                XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "t")));
                XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "is")));
                XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "c")))
              end
        end
      val () = List.app emitCell orderedCells
      val () = XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "row")))
    in () end

  fun endSheet (sw : sheet_writer) =
    if !(#closed sw) then ()
    else
      let
        val xw = #xw sw
        val ns = #nsUri sw
      in
        #closed sw := true;
        XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "sheetData")));
        XmlStream.writeEvent (xw, XmlStream.EndElement (qSml (ns, "worksheet")));
        XmlStream.finishWriter xw;
        ZipStream.endEntry (#ew sw);
        #activeSheet (#parent sw) := false
      end

  fun finishWriter (w : writer) =
    let
      val () = if !(#finished w) then raise Fail "OoxmlXlsxStream: writer already finished" else ()
      val () = if !(#activeSheet w) then raise Fail "OoxmlXlsxStream: active sheet not closed before finishWriter" else ()
      val () = #finished w := true
      val conf = #conf w
      val zw = #zWriter w
      val sheets = List.rev (!(#sheetsRev w))
      val xmlCfg : Xml.write_config = {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false}
      fun emitDoc (entryName, root) =
        let
          val doc : Xml.document = {
            version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
            baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
          }
        in ZipStream.addEntry zw (Zip.makeEntryHeader entryName, Byte.stringToBytes (Xml.write xmlCfg doc)) end

      val s = XmlBuild.ns {prefix = NONE, uri = OoxmlNs.nsUri (conf, OoxmlNs.NsSml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
      val pr = XmlBuild.ns {prefix = NONE, uri = "http://schemas.openxmlformats.org/package/2006/relationships"}
      val ct = XmlBuild.ns {prefix = NONE, uri = "http://schemas.openxmlformats.org/package/2006/content-types"}

      val sheetNodes =
        List.map (fn (idx, nm) =>
          #node s "sheet" [XmlBuild.attr ("name", nm), XmlBuild.attr ("sheetId", fmtIntA idx),
                           #attr r ("id", "rId" ^ fmtIntA idx)] []) sheets
      val wbPrAttrs =
        case #dateSys w of
          OoxmlNumFmt.Date1904 => [XmlBuild.attr ("date1904", OoxmlUnit.formatOnOff conf true)]
        | OoxmlNumFmt.Date1900 => []
      val () = emitDoc ("xl/workbook.xml", #el s "workbook" [#decl s, #decl r] [
        #node s "workbookPr" wbPrAttrs [],
        #node s "sheets" [] sheetNodes
      ])
      val wbRelNodes =
        List.map (fn (idx, _) =>
          #node pr "Relationship" [
            XmlBuild.attr ("Id", "rId" ^ fmtIntA idx),
            XmlBuild.attr ("Type", OoxmlNs.relUri (conf, OoxmlNs.RelWorksheet)),
            XmlBuild.attr ("Target", "worksheets/sheet" ^ fmtIntA idx ^ ".xml")
          ] []) sheets
        @ [#node pr "Relationship" [
            XmlBuild.attr ("Id", "rId" ^ fmtIntA (length sheets + 1)),
            XmlBuild.attr ("Type", OoxmlNs.relUri (conf, OoxmlNs.RelStyles)),
            XmlBuild.attr ("Target", "styles.xml")
          ] []]
      val () = emitDoc ("xl/_rels/workbook.xml.rels", #el pr "Relationships" [#decl pr] wbRelNodes)
      val () = emitDoc ("_rels/.rels", #el pr "Relationships" [#decl pr] [
        #node pr "Relationship" [
          XmlBuild.attr ("Id", "rId1"),
          XmlBuild.attr ("Type", OoxmlNs.relUri (conf, OoxmlNs.RelOfficeDocument)),
          XmlBuild.attr ("Target", "xl/workbook.xml")
        ] []
      ])
      val () = emitDoc ("xl/styles.xml", #el s "styleSheet" [#decl s] [
        #node s "fonts" [XmlBuild.attr ("count", "1")] [#node s "font" [] [#node s "sz" [XmlBuild.attr ("val", "11")] [], #node s "name" [XmlBuild.attr ("val", "Calibri")] []]],
        #node s "fills" [XmlBuild.attr ("count", "2")] [
          #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "none")] []],
          #node s "fill" [] [#node s "patternFill" [XmlBuild.attr ("patternType", "gray125")] []]
        ],
        #node s "borders" [XmlBuild.attr ("count", "1")] [#node s "border" [] [#node s "left" [] [], #node s "right" [] [], #node s "top" [] [], #node s "bottom" [] [], #node s "diagonal" [] []]],
        #node s "cellStyleXfs" [XmlBuild.attr ("count", "1")] [#node s "xf" [XmlBuild.attr ("numFmtId", "0"), XmlBuild.attr ("fontId", "0"), XmlBuild.attr ("fillId", "0"), XmlBuild.attr ("borderId", "0")] []],
        #node s "cellXfs" [XmlBuild.attr ("count", "1")] [#node s "xf" [XmlBuild.attr ("numFmtId", "0"), XmlBuild.attr ("fontId", "0"), XmlBuild.attr ("fillId", "0"), XmlBuild.attr ("borderId", "0"), XmlBuild.attr ("xfId", "0")] []]
      ])
      val sheetOverrides =
        List.map (fn (idx, _) =>
          #node ct "Override" [
            XmlBuild.attr ("PartName", "/xl/worksheets/sheet" ^ fmtIntA idx ^ ".xml"),
            XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
          ] []) sheets
      val () = emitDoc ("[Content_Types].xml", #el ct "Types" [#decl ct] (
        [#node ct "Default" [XmlBuild.attr ("Extension", "rels"), XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-package.relationships+xml")] [],
         #node ct "Default" [XmlBuild.attr ("Extension", "xml"), XmlBuild.attr ("ContentType", "application/xml")] [],
         #node ct "Override" [XmlBuild.attr ("PartName", "/xl/workbook.xml"), XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")] [],
         #node ct "Override" [XmlBuild.attr ("PartName", "/xl/styles.xml"), XmlBuild.attr ("ContentType", "application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml")] []]
        @ sheetOverrides
      ))
      val () = ZipStream.finishWriter zw
    in () end
end
