(* Demand-loaded stacked multi-level Unicode/ASCII pivot cross-tab formatting,
   cube summary banners, and CSV export (`lib/csv`) for `CellSet.t` and `Cube.t`.

   Implements: CUBE_FMT *)
structure CubeFmt :> CUBE_FMT =
struct
  (* ---- Types & Defaults ---- *)

  datatype role =
      RoleBorder
    | RoleAxisHeader
    | RoleMember
    | RoleSubtotal
    | RoleMeasure
    | RoleNumber
    | RoleEmpty
    | RoleError
    | RoleBanner

  type options = {
    maxRows : int,
    maxCols : int,
    maxCellWidth : int,
    ascii : bool,
    showSlicer : bool,
    showStats : bool,
    indentHierarchy : bool,
    emptyText : string
  }

  val defaultOptions : options = {
    maxRows = 24,
    maxCols = 12,
    maxCellWidth = 28,
    ascii = false,
    showSlicer = true,
    showStats = true,
    indentHierarchy = true,
    emptyText = ""
  }

  (* ---- String Sanitization, DisplayWidth Truncation & Padding ---- *)

  fun lowerAscii (s : string) : string =
    String.map Char.toLower s

  fun sanitizeCell (s : string) : string =
    let
      val n = String.size s
      fun needsEscape i =
        if i >= n then false
        else
          let val c = Char.ord (String.sub (s, i))
          in c < 32 orelse c = 127 orelse needsEscape (i + 1) end
    in
      if not (needsEscape 0) then s
      else
        let
          val buf = CharBuf.new n
          fun loop i =
            if i >= n then ()
            else
              let
                val ch = String.sub (s, i)
                val code = Char.ord ch
              in
                (case ch of
                   #"\n" => CharBuf.pushString (buf, "\\n")
                 | #"\r" => CharBuf.pushString (buf, "\\r")
                 | #"\t" => CharBuf.pushString (buf, "\\t")
                 | _ =>
                     if code < 32 orelse code = 127 then
                       CharBuf.pushChar (buf, #" ")
                     else
                       CharBuf.pushChar (buf, ch));
                loop (i + 1)
              end
        in
          loop 0;
          CharBuf.toString buf
        end
    end

  fun truncateCell (maxW : int, raw : string) : string * int =
    let
      val s = sanitizeCell raw
      val w = DisplayWidth.columns s
      val lim = Int.max (0, maxW)
    in
      if w <= lim then (s, w)
      else if lim <= 0 then ("", 0)
      else if lim <= 3 then (String.substring ("...", 0, lim), lim)
      else
        let
          val target = lim - 3
          val n = String.size s
          fun cut (i, cols) =
            if i >= n then (i, cols)
            else
              let
                val (cp, step) = Utf8.next (s, i)
                val cw = DisplayWidth.codePoint cp
              in
                if cols + cw > target then (i, cols)
                else cut (i + step, cols + cw)
              end
          val (byteEnd, usedCols) = cut (0, 0)
        in
          (String.substring (s, 0, byteEnd) ^ "...", usedCols + 3)
        end
    end

  fun repeatStr (unitStr : string, k : int) : string =
    if k <= 0 then ""
    else if String.size unitStr = 1 then
      CharVector.tabulate (k, fn _ => String.sub (unitStr, 0))
    else
      let
        val buf = CharBuf.new (k * String.size unitStr)
        fun loop i =
          if i >= k then ()
          else (CharBuf.pushString (buf, unitStr); loop (i + 1))
      in
        loop 0;
        CharBuf.toString buf
      end

  fun padLeft (s : string, w : int, targetW : int) : string =
    if w >= targetW then s else repeatStr (" ", targetW - w) ^ s

  fun padRight (s : string, w : int, targetW : int) : string =
    if w >= targetW then s else s ^ repeatStr (" ", targetW - w)

  fun padCenter (s : string, w : int, targetW : int) : string =
    if w >= targetW then s
    else
      let
        val total = targetW - w
        val left = total div 2
        val right = total - left
      in
        repeatStr (" ", left) ^ s ^ repeatStr (" ", right)
      end

  (* ---- Box-Drawing & Annotations ---- *)

  type box_chars = {
    tl : string, tm : string, tr : string,
    ml : string, mm : string, mr : string,
    bl : string, bm : string, br : string,
    hz : string, vt : string
  }

  val unicodeBox : box_chars = {
    tl = "\226\148\140",
    tm = "\226\148\172",
    tr = "\226\148\144",
    ml = "\226\148\156",
    mm = "\226\148\188",
    mr = "\226\148\164",
    bl = "\226\148\148",
    bm = "\226\148\180",
    br = "\226\148\152",
    hz = "\226\148\128",
    vt = "\226\148\130"
  }

  val asciiBox : box_chars = {
    tl = "+", tm = "+", tr = "+",
    ml = "+", mm = "+", mr = "+",
    bl = "+", bm = "+", br = "+",
    hz = "-", vt = "|"
  }

  fun ann (r : role, s : string) : role Pretty.doc =
    Pretty.annotate (r, Pretty.text s)

  fun joinHard ([] : role Pretty.doc list) : role Pretty.doc list = []
    | joinHard [d] = [d]
    | joinHard (d :: ds) = d :: Pretty.hardline :: joinHard ds

  fun boxedMessage (box : box_chars, rl : role, msg : string) : role Pretty.doc =
    let
      val w = DisplayWidth.columns msg
      val top = ann (RoleBorder, #tl box ^ repeatStr (#hz box, w + 2) ^ #tr box)
      val mid = Pretty.concat [ann (RoleBorder, #vt box ^ " "),
                               ann (rl, msg),
                               ann (RoleBorder, " " ^ #vt box)]
      val bot = ann (RoleBorder, #bl box ^ repeatStr (#hz box, w + 2) ^ #br box)
    in
      Pretty.concat [top, Pretty.hardline, mid, Pretty.hardline, bot]
    end

  (* ---- Hierarchy & Cell Formatting Helpers ---- *)

  fun formatHierLabel (hStr : string) : string =
    let
      val segs =
        MdxParse.parseMun hStr
        handle MdxParse.SyntaxError _ => []
    in
      case segs of
        [MdxAst.SegName d, MdxAst.SegName h] =>
          if lowerAscii d = lowerAscii h then d else d ^ "." ^ h
      | [MdxAst.SegName d] => d
      | _ => hStr
    end

  fun memberRole (m : CubeDim.member_info) : role =
    if lowerAscii (#dimName m) = "measures" then RoleMeasure
    else if #isAll m orelse not (#isLeaf m) then RoleSubtotal
    else RoleMember

  fun cellDisplay (opts : options) (cell : CellSet.cell) : string * int * role * bool =
    let val maxCellW = Int.max (1, #maxCellWidth opts)
    in
      case #value cell of
        CubeVal.Empty =>
          if #emptyText opts = "" then ("", 0, RoleEmpty, false)
          else
            let val (s, w) = truncateCell (maxCellW, #emptyText opts)
            in (s, w, RoleEmpty, false) end
      | CubeVal.VError e =>
          let
            val raw = if #formatted cell <> "" then #formatted cell else CubeVal.errorTag e
            val (s, w) = truncateCell (maxCellW, raw)
          in
            (s, w, RoleError, false)
          end
      | CubeVal.VReal _ =>
          let
            val raw = if #formatted cell <> "" then #formatted cell else CubeVal.toString (#value cell)
            val (s, w) = truncateCell (maxCellW, raw)
          in
            (s, w, RoleNumber, true)
          end
      | CubeVal.VRational _ =>
          let
            val raw = if #formatted cell <> "" then #formatted cell else CubeVal.toString (#value cell)
            val (s, w) = truncateCell (maxCellW, raw)
          in
            (s, w, RoleNumber, true)
          end
      | CubeVal.VInt64 _ =>
          let
            val raw = if #formatted cell <> "" then #formatted cell else CubeVal.toString (#value cell)
            val (s, w) = truncateCell (maxCellW, raw)
          in
            (s, w, RoleNumber, true)
          end
      | _ =>
          let
            val raw = if #formatted cell <> "" then #formatted cell else CubeVal.toString (#value cell)
            val (s, w) = truncateCell (maxCellW, raw)
          in
            (s, w, RoleMember, false)
          end
    end

  fun slicerDoc (opts : options, cs : CellSet.t) : role Pretty.doc option =
    if not (#showSlicer opts) then NONE
    else
      case CellSet.slicer cs of
        [] => NONE
      | sl =>
          let
            val items = List.map (fn (m : CubeDim.member_info) => #uniqueName m) sl
          in
            SOME (ann (RoleBanner, "Where: " ^ String.concatWith ", " items))
          end

  fun statsDoc (opts : options, cs : CellSet.t) : role Pretty.doc option =
    if not (#showStats opts) then NONE
    else
      let
        val st = CellSet.stats cs
        val sqlPart =
          if #rolapSqliteBatches st > 0 orelse #sqliteRowsFetched st > 0 then
            ", sqlite=" ^ Int.toString (#rolapSqliteBatches st)
            ^ " (" ^ Int.toString (#sqliteRowsFetched st) ^ " rows)"
          else ""
        val txt =
          "(" ^ CellSet.cubeName cs
          ^ ": " ^ Int.toString (#cellsNonEmpty st)
          ^ "/" ^ Int.toString (#cellsEvaluated st) ^ " non-empty"
          ^ " | molap=" ^ Int.toString (#molapHits st)
          ^ ", rolap=" ^ Int.toString (#rolapRelBatches st)
          ^ sqlPart
          ^ ", passes=" ^ Int.toString (#calcPasses st) ^ ")"
      in
        SOME (ann (RoleBanner, txt))
      end

  fun axisIdLabel (id : MdxAst.axis_id) : string =
    case id of
      MdxAst.AxisColumns => "COLUMNS"
    | MdxAst.AxisRows => "ROWS"
    | MdxAst.AxisPages => "PAGES"
    | MdxAst.AxisChapters => "CHAPTERS"
    | MdxAst.AxisSections => "SECTIONS"
    | MdxAst.AxisNum n => "AXIS(" ^ Int.toString n ^ ")"

  (* ---- 0D Scalar Grid ---- *)

  fun render0D (opts : options, box : box_chars, cs : CellSet.t) : role Pretty.doc =
    if CellSet.cellCount cs = 0 then
      boxedMessage (box, RoleEmpty, "(empty scalar)")
    else
      let
        val maxCellW = Int.max (1, #maxCellWidth opts)
        val cell = CellSet.cellByOrdinal (cs, 0)
        val (hdrS, hdrW) = truncateCell (maxCellW, "Value")
        val (valS, valW, valRole, rightAlign) = cellDisplay opts cell
        val w = Int.max (1, Int.max (hdrW, valW))
        val top = ann (RoleBorder, #tl box ^ repeatStr (#hz box, w + 2) ^ #tr box)
        val hdr = Pretty.concat [ann (RoleBorder, #vt box ^ " "),
                                 ann (RoleAxisHeader, padRight (hdrS, hdrW, w)),
                                 ann (RoleBorder, " " ^ #vt box)]
        val sep = ann (RoleBorder, #ml box ^ repeatStr (#hz box, w + 2) ^ #mr box)
        val paddedVal = if rightAlign then padLeft (valS, valW, w) else padRight (valS, valW, w)
        val row = Pretty.concat [ann (RoleBorder, #vt box ^ " "),
                                 ann (valRole, paddedVal),
                                 ann (RoleBorder, " " ^ #vt box)]
        val bot = ann (RoleBorder, #bl box ^ repeatStr (#hz box, w + 2) ^ #br box)
      in
        Pretty.concat (joinHard [top, hdr, sep, row, bot])
      end

  (* ---- Unified 1D / 2D Stacked Multi-Level Pivot Cross-Tab Renderer ---- *)

  type header_span = {
    cStart : int,
    cEnd : int,
    text : string,
    width : int,
    role : role
  }

  fun renderPivotGrid (opts : options,
                       box : box_chars,
                       cs : CellSet.t,
                       colAxis : CellSet.axis,
                       rowAxisOpt : CellSet.axis option,
                       sliceCoords : int list) : role Pretty.doc =
    let
      val maxRows = Int.max (0, #maxRows opts)
      val maxCols = Int.max (0, #maxCols opts)
      val maxCellW = Int.max (1, #maxCellWidth opts)

      val colPositions = #positions colAxis
      val nCols = Vector.length colPositions

      val (nRows, rowPositionsOpt) =
        case rowAxisOpt of
          NONE => (1, NONE)
        | SOME ra => (Vector.length (#positions ra), SOME (#positions ra))
    in
      if nCols = 0 orelse nRows = 0 then
        boxedMessage (box, RoleEmpty,
          "(empty result: " ^ Int.toString nRows ^ " rows x " ^ Int.toString nCols ^ " cols)")
      else
        let
          (* Determine shown columns & rows *)
          val elidedCols = nCols > maxCols
          val shownColN = Int.min (nCols, maxCols)

          val (topIndices, elidedRows, botIndices) =
            case rowAxisOpt of
              NONE => ([0], false, [])
            | SOME _ =>
                if nRows <= maxRows then
                  (List.tabulate (nRows, fn i => i), false, [])
                else if maxRows = 0 then
                  ([], true, [])
                else
                  let
                    val topN = (maxRows + 1) div 2
                    val botN = maxRows - topN
                  in
                    (List.tabulate (topN, fn i => i),
                     true,
                     List.tabulate (botN, fn k => nRows - botN + k))
                  end
          val allRowIndices = topIndices @ botIndices
          val topLen = List.length topIndices

          (* Row stub hierarchy metadata *)
          val rowHierNames =
            case rowAxisOpt of
              NONE => []
            | SOME ra =>
                (case #hierarchies ra of
                   [] =>
                     if nRows > 0 then
                       List.map (fn (m : CubeDim.member_info) =>
                         "[" ^ #dimName m ^ "].[" ^ #hierName m ^ "]")
                         (#members (Vector.sub (#positions ra, 0)))
                     else []
                 | hs => hs)
          val kRowHiers = List.length rowHierNames

          val rowStubData =
            case rowPositionsOpt of
              NONE => Vector.fromList []
            | SOME rowPos =>
                Vector.tabulate (kRowHiers, fn hIdx =>
                  let
                    val (hdrS, hdrW) = truncateCell (maxCellW, formatHierLabel (List.nth (rowHierNames, hIdx)))
                    val minDepth =
                      if not (#indentHierarchy opts) orelse List.null allRowIndices then 0
                      else
                        List.foldl (fn (rIdx, mn) =>
                          let val ms = #members (Vector.sub (rowPos, rIdx))
                          in
                            if hIdx < List.length ms then
                              Int.min (mn, #levelDepth (List.nth (ms, hIdx)))
                            else mn
                          end) 1000000 allRowIndices
                    val rowCells =
                      List.map (fn rIdx =>
                        let val ms = #members (Vector.sub (rowPos, rIdx))
                        in
                          if hIdx < List.length ms then
                            let
                              val m = List.nth (ms, hIdx)
                              val indentStr =
                                if #indentHierarchy opts then
                                  repeatStr (" ", 2 * Int.max (0, #levelDepth m - minDepth))
                                else ""
                              val (s, w) = truncateCell (maxCellW, indentStr ^ #name m)
                            in
                              (s, w, memberRole m)
                            end
                          else ("", 0, RoleMember)
                        end) allRowIndices
                    val maxRowW =
                      List.foldl (fn ((_, cw, _), acc) => Int.max (cw, acc))
                        (if elidedRows then 3 else 0) rowCells
                    val width = Int.max (1, Int.max (hdrW, maxRowW))
                    val cellsVec = Vector.fromList rowCells
                  in
                    {hdr = (hdrS, hdrW), width = width, cells = cellsVec}
                  end)

          val stubWidths = List.tabulate (kRowHiers, fn h => #width (Vector.sub (rowStubData, h)))

          (* Column hierarchy depth *)
          val kColHiers =
            let val hLen = List.length (#hierarchies colAxis)
            in
              if hLen > 0 then hLen
              else if nCols > 0 then
                Int.max (1, List.length (#members (Vector.sub (colPositions, 0))))
              else 1
            end

          (* Pre-evaluate shown body cells: bodyCells[c][rPos] *)
          val bodyCells =
            Vector.tabulate (shownColN, fn cIdx =>
              Vector.fromList (List.map (fn rIdx =>
                let
                  val coords =
                    case rowAxisOpt of
                      NONE => cIdx :: sliceCoords
                    | SOME _ => cIdx :: rIdx :: sliceCoords
                in
                  cellDisplay opts (CellSet.cellAt (cs, coords))
                end) allRowIndices))

          (* Column member extraction at (cIdx, lvl) *)
          fun colMemberAt (cIdx : int, lvl : int) : CubeDim.member_info option =
            let val ms = #members (Vector.sub (colPositions, cIdx))
            in if lvl < List.length ms then SOME (List.nth (ms, lvl)) else NONE end

          fun colPrefixAt (cIdx : int, lvl : int) : string list =
            List.tabulate (lvl + 1, fn l =>
              case colMemberAt (cIdx, l) of
                NONE => ""
              | SOME m => #uniqueName m)

          (* Compute spans per column header level: 0 .. kColHiers - 1 *)
          (* Innermost level (kColHiers - 1) always keeps 1 span per column *)
          fun computeLevelSpans (lvl : int) : header_span list * int vector =
            if shownColN = 0 then ([], Vector.fromList [])
            else if lvl = kColHiers - 1 then
              let
                val spans =
                  List.tabulate (shownColN, fn cIdx =>
                    let
                      val (txt, w, rl) =
                        case colMemberAt (cIdx, lvl) of
                          NONE => ("", 0, RoleAxisHeader)
                        | SOME m =>
                            let val (s, cw) = truncateCell (maxCellW, #name m)
                            in (s, cw, memberRole m) end
                    in
                      {cStart = cIdx, cEnd = cIdx, text = txt, width = w, role = rl}
                    end)
                val spanIds = Vector.tabulate (shownColN, fn c => c)
              in
                (spans, spanIds)
              end
            else
              let
                val spanArr = Array.array (shownColN, 0)
                fun build (cStart, spanId, acc) =
                  if cStart >= shownColN then List.rev acc
                  else
                    let
                      val p0 = colPrefixAt (cStart, lvl)
                      fun extend c =
                        if c + 1 < shownColN andalso colPrefixAt (c + 1, lvl) = p0 then
                          extend (c + 1)
                        else c
                      val cEnd = extend cStart
                      fun mark k =
                        if k > cEnd then ()
                        else (Array.update (spanArr, k, spanId); mark (k + 1))
                      val () = mark cStart
                      val (txt, w, rl) =
                        case colMemberAt (cStart, lvl) of
                          NONE => ("", 0, RoleAxisHeader)
                        | SOME m =>
                            let val (s, cw) = truncateCell (maxCellW, #name m)
                            in (s, cw, memberRole m) end
                      val sp : header_span = {
                        cStart = cStart,
                        cEnd = cEnd,
                        text = txt,
                        width = w,
                        role = rl
                      }
                    in
                      build (cEnd + 1, spanId + 1, sp :: acc)
                    end
                val spans = build (0, 0, [])
              in
                (spans, Array.vector spanArr)
              end

          val levelData = Vector.tabulate (kColHiers, computeLevelSpans)

          (* Compute column widths bottom-up, widening columns if outer span headers exceed span width *)
          val colWidthArr =
            Array.tabulate (shownColN, fn cIdx =>
              let
                val innerSpan = List.nth (#1 (Vector.sub (levelData, kColHiers - 1)), cIdx)
                val hdrW = #width innerSpan
                val cellVec = Vector.sub (bodyCells, cIdx)
                val maxBodyW =
                  Vector.foldl (fn ((_, w, _, _), acc) => Int.max (w, acc))
                    (if elidedRows then 3 else 0) cellVec
              in
                Int.max (1, Int.max (hdrW, maxBodyW))
              end)

          val () =
            let
              fun widenLvl lvl =
                if lvl < 0 then ()
                else
                  let
                    val (spans, _) = Vector.sub (levelData, lvl)
                    fun checkSpan ({cStart, cEnd, width = hdrW, ...} : header_span) =
                      let
                        val spanLen = cEnd - cStart + 1
                        fun sumCols (k, acc) =
                          if k > cEnd then acc
                          else sumCols (k + 1, acc + Array.sub (colWidthArr, k))
                        val curInnerW = sumCols (cStart, 0) + 3 * (spanLen - 1)
                      in
                        if hdrW > curInnerW then
                          let
                            val deficit = hdrW - curInnerW
                            val q = deficit div spanLen
                            val rem = deficit mod spanLen
                            fun addAt k =
                              if k > cEnd then ()
                              else
                                let
                                  val extra = q + (if (k - cStart) < rem then 1 else 0)
                                in
                                  Array.update (colWidthArr, k, Array.sub (colWidthArr, k) + extra);
                                  addAt (k + 1)
                                end
                          in
                            addAt cStart
                          end
                        else ()
                      end
                  in
                    List.app checkSpan spans;
                    widenLvl (lvl - 1)
                  end
            in
              widenLvl (kColHiers - 2)
            end

          val colWidths = Array.vector colWidthArr
          val dataWidthsList =
            let
              val base = List.tabulate (shownColN, fn c => Vector.sub (colWidths, c))
            in
              if elidedCols then base @ [3] else base
            end
          val allWidthsList = stubWidths @ dataWidthsList

          fun spanInnerWidth (cStart : int, cEnd : int) : int =
            let
              fun sumCols (k, acc) =
                if k > cEnd then acc
                else sumCols (k + 1, acc + Vector.sub (colWidths, k))
            in
              sumCols (cStart, 0) + 3 * (cEnd - cStart)
            end

          (* Border constructors *)
          fun fullBorder (leftCh : string, midCh : string, rightCh : string) : role Pretty.doc =
            let val segs = List.map (fn w => repeatStr (#hz box, w + 2)) allWidthsList
            in ann (RoleBorder, leftCh ^ String.concatWith midCh segs ^ rightCh) end

          fun topBorder () : role Pretty.doc =
            let
              val (_, topSpanIds) = Vector.sub (levelData, 0)
              val buf = CharBuf.new 128
              val () = CharBuf.pushString (buf, #tl box)
              (* Stub columns *)
              val () =
                let
                  fun pushStub [] = ()
                    | pushStub [w] =
                        (CharBuf.pushString (buf, repeatStr (#hz box, w + 2));
                         if shownColN > 0 orelse elidedCols then CharBuf.pushString (buf, #tm box) else ())
                    | pushStub (w :: ws) =
                        (CharBuf.pushString (buf, repeatStr (#hz box, w + 2));
                         CharBuf.pushString (buf, #tm box);
                         pushStub ws)
                in
                  pushStub stubWidths
                end
              (* Data columns *)
              val () =
                let
                  fun pushData c =
                    if c >= shownColN then ()
                    else
                      (CharBuf.pushString (buf, repeatStr (#hz box, Vector.sub (colWidths, c) + 2));
                       if c + 1 < shownColN then
                         let
                           val sameSpan =
                             Vector.sub (topSpanIds, c) = Vector.sub (topSpanIds, c + 1)
                         in
                           CharBuf.pushString (buf, if sameSpan then #hz box else #tm box);
                           pushData (c + 1)
                         end
                       else if elidedCols then
                         CharBuf.pushString (buf, #tm box)
                       else ())
                in
                  pushData 0
                end
              val () =
                if elidedCols then CharBuf.pushString (buf, repeatStr (#hz box, 5))
                else ()
              val () = CharBuf.pushString (buf, #tr box)
            in
              ann (RoleBorder, CharBuf.toString buf)
            end

          fun headerBetweenSep (lvl : int) : role Pretty.doc =
            let
              val (_, aboveIds) = Vector.sub (levelData, lvl)
              val (_, belowIds) = Vector.sub (levelData, lvl + 1)
              val parts = ref ([] : role Pretty.doc list)
              fun emit d = parts := d :: !parts
              val () =
                if kRowHiers > 0 then
                  (emit (ann (RoleBorder, #vt box));
                   let
                     fun pushStub [] = ()
                       | pushStub [w] =
                           (emit (Pretty.text (repeatStr (" ", w + 2)));
                            emit (ann (RoleBorder, #ml box)))
                       | pushStub (w :: ws) =
                           (emit (Pretty.text (repeatStr (" ", w + 2)));
                            emit (ann (RoleBorder, #vt box));
                            pushStub ws)
                   in
                     pushStub stubWidths
                   end)
                else
                  emit (ann (RoleBorder, #ml box))
              val buf = CharBuf.new 128
              val () =
                let
                  fun pushData c =
                    if c >= shownColN then ()
                    else
                      (CharBuf.pushString (buf, repeatStr (#hz box, Vector.sub (colWidths, c) + 2));
                       if c + 1 < shownColN then
                         let
                           val splitAbove = Vector.sub (aboveIds, c) <> Vector.sub (aboveIds, c + 1)
                           val splitBelow = Vector.sub (belowIds, c) <> Vector.sub (belowIds, c + 1)
                           val junc =
                             if splitAbove andalso splitBelow then #mm box
                             else if splitBelow then #tm box
                             else if splitAbove then #bm box
                             else #hz box
                         in
                           CharBuf.pushString (buf, junc);
                           pushData (c + 1)
                         end
                       else if elidedCols then
                         CharBuf.pushString (buf, #mm box)
                       else ())
                in
                  pushData 0
                end
              val () =
                if elidedCols then CharBuf.pushString (buf, repeatStr (#hz box, 5))
                else ()
              val () = CharBuf.pushString (buf, #mr box)
              val () = emit (ann (RoleBorder, CharBuf.toString buf))
            in
              Pretty.concat (List.rev (!parts))
            end

          fun renderHeaderLevel (lvl : int) : role Pretty.doc =
            let
              val (spans, _) = Vector.sub (levelData, lvl)
              val vBar = ann (RoleBorder, #vt box)
              val isBottomHdr = (lvl = kColHiers - 1)
              val stubDocs =
                List.tabulate (kRowHiers, fn h =>
                  let val entry = Vector.sub (rowStubData, h)
                  in
                    if isBottomHdr then
                      let val (hs, hw) = #hdr entry
                      in ann (RoleAxisHeader, " " ^ padRight (hs, hw, #width entry) ^ " ") end
                    else
                      Pretty.text (repeatStr (" ", #width entry + 2))
                  end)
              val spanDocs =
                List.map (fn ({cStart, cEnd, text, width, role} : header_span) =>
                  let
                    val innerW = spanInnerWidth (cStart, cEnd)
                    val padded =
                      if cEnd > cStart then padCenter (text, width, innerW)
                      else padRight (text, width, innerW)
                  in
                    ann (role, " " ^ padded ^ " ")
                  end) spans
              val elideDocs =
                if elidedCols then
                  [ann (RoleEmpty, if isBottomHdr then " ... " else "     ")]
                else []
              val allCells = stubDocs @ spanDocs @ elideDocs
              fun interleave [] = [vBar]
                | interleave (c :: cs) = vBar :: c :: interleave cs
            in
              Pretty.concat (interleave allCells)
            end

          val headerDocs =
            let
              fun buildLvl lvl =
                if lvl >= kColHiers then []
                else
                  let
                    val rowDoc = renderHeaderLevel lvl
                    val sepDoc =
                      if lvl + 1 < kColHiers then headerBetweenSep lvl
                      else fullBorder (#ml box, #mm box, #mr box)
                  in
                    rowDoc :: sepDoc :: buildLvl (lvl + 1)
                  end
            in
              topBorder () :: buildLvl 0
            end

          fun renderBodyRow (rowPos : int) : role Pretty.doc =
            let
              val vBar = ann (RoleBorder, #vt box)
              val stubDocs =
                List.tabulate (kRowHiers, fn h =>
                  let
                    val entry = Vector.sub (rowStubData, h)
                    val (s, w, rl) = Vector.sub (#cells entry, rowPos)
                  in
                    ann (rl, " " ^ padRight (s, w, #width entry) ^ " ")
                  end)
              val dataDocs =
                List.tabulate (shownColN, fn cIdx =>
                  let
                    val (s, w, rl, ra) = Vector.sub (Vector.sub (bodyCells, cIdx), rowPos)
                    val cw = Vector.sub (colWidths, cIdx)
                    val padded = if ra then padLeft (s, w, cw) else padRight (s, w, cw)
                  in
                    ann (rl, " " ^ padded ^ " ")
                  end)
              val elideDocs =
                if elidedCols then [ann (RoleEmpty, " ... ")] else []
              val allCells = stubDocs @ dataDocs @ elideDocs
              fun interleave [] = [vBar]
                | interleave (c :: cs) = vBar :: c :: interleave cs
            in
              Pretty.concat (interleave allCells)
            end

          val elideRowDoc =
            let
              val vBar = ann (RoleBorder, #vt box)
              val allCells =
                List.map (fn w => ann (RoleEmpty, " " ^ padRight ("...", 3, w) ^ " ")) allWidthsList
              fun interleave [] = [vBar]
                | interleave (c :: cs) = vBar :: c :: interleave cs
            in
              Pretty.concat (interleave allCells)
            end

          val topDocs = List.tabulate (topLen, renderBodyRow)
          val botDocs = List.tabulate (List.length botIndices, fn k => renderBodyRow (topLen + k))
          val bodyDocs =
            if elidedRows then topDocs @ [elideRowDoc] @ botDocs
            else topDocs

          val tableLines = headerDocs @ bodyDocs @ [fullBorder (#bl box, #bm box, #br box)]
        in
          Pretty.concat (joinHard tableLines)
        end
    end

  (* ---- N-D Slice Enumeration ---- *)

  fun sliceTuples (axes : CellSet.axis vector, startIdx : int, maxSlices : int) : (int list * string) list * int =
    let
      val nAxes = Vector.length axes
      fun enumAxis aIdx =
        if aIdx >= nAxes then [([], [])]
        else
          let
            val ax = Vector.sub (axes, aIdx)
            val axLbl = axisIdLabel (#axisId ax)
            val posVec = #positions ax
            val len = Vector.length posVec
            val rest = enumAxis (aIdx + 1)
          in
            if len = 0 orelse List.null rest then []
            else
              let
                fun loop i acc =
                  if i >= len then List.rev acc
                  else
                    let
                      val pos = Vector.sub (posVec, i)
                      val memStr =
                        String.concatWith ", "
                          (List.map (fn (m : CubeDim.member_info) => #uniqueName m) (#members pos))
                      val lbl = axLbl ^ "=" ^ memStr
                      val combined = List.map (fn (cs, ls) => (i :: cs, lbl :: ls)) rest
                      val acc' = List.revAppend (combined, acc)
                    in
                      if List.length acc' >= maxSlices then
                        List.rev (List.take (List.rev acc', List.length acc'))
                      else
                        loop (i + 1) acc'
                    end
              in
                loop 0 []
              end
          end
      val totalCount =
        let
          fun prod aIdx acc =
            if aIdx >= nAxes then acc
            else
              let val len = Vector.length (#positions (Vector.sub (axes, aIdx)))
              in prod (aIdx + 1) (acc * len) end
        in
          prod startIdx 1
        end
      val rawSlices = enumAxis startIdx
      val capped =
        if List.length rawSlices > maxSlices then List.take (rawSlices, maxSlices)
        else rawSlices
    in
      (List.map (fn (cs, ls) => (cs, String.concatWith " | " ls)) capped, totalCount)
    end

  (* ---- Public CellSet Formatting API ---- *)

  fun cellSetToDoc (opts : options) (cs : CellSet.t) : role Pretty.doc =
    let
      val box = if #ascii opts then asciiBox else unicodeBox
      val nAxes = CellSet.axisCount cs
      val bodyDocs =
        if nAxes = 0 then
          [render0D (opts, box, cs)]
        else if nAxes = 1 then
          [renderPivotGrid (opts, box, cs, CellSet.axisAt (cs, 0), NONE, [])]
        else if nAxes = 2 then
          [renderPivotGrid (opts, box, cs, CellSet.axisAt (cs, 0), SOME (CellSet.axisAt (cs, 1)), [])]
        else
          let
            val maxSlices = Int.max (24, #maxRows opts)
            val axs = CellSet.axes cs
            val colAx = Vector.sub (axs, 0)
            val rowAx = Vector.sub (axs, 1)
            val (slices, totalSlices) = sliceTuples (axs, 2, maxSlices)
          in
            if totalSlices = 0 then
              [boxedMessage (box, RoleEmpty, "(empty result: 0 slices)")]
            else
              let
                fun renderOne (idx, (coords, lbl)) =
                  let
                    val hdr =
                      ann (RoleBanner,
                        "Slice " ^ Int.toString (idx + 1) ^ "/" ^ Int.toString totalSlices
                        ^ ": " ^ lbl)
                    val grid = renderPivotGrid (opts, box, cs, colAx, SOME rowAx, coords)
                  in
                    [hdr, grid]
                  end
                fun concatIndexed (_, []) = []
                  | concatIndexed (i, s :: rest) = renderOne (i, s) @ concatIndexed (i + 1, rest)
                val sliceDocs = concatIndexed (0, slices)
                val extraDoc =
                  if totalSlices > List.length slices then
                    [ann (RoleEmpty, "... (" ^ Int.toString (totalSlices - List.length slices) ^ " more slices)")]
                  else []
              in
                sliceDocs @ extraDoc
              end
          end
      val prefix =
        case slicerDoc (opts, cs) of
          NONE => []
        | SOME d => [d]
      val suffix =
        case statsDoc (opts, cs) of
          NONE => []
        | SOME d => [d]
    in
      Pretty.concat (joinHard (prefix @ bodyDocs @ suffix))
    end

  fun cellSetToStringWith (opts : options) (cs : CellSet.t) : string =
    Pretty.render 10000 (cellSetToDoc opts cs)

  fun cellSetToString (cs : CellSet.t) : string =
    cellSetToStringWith defaultOptions cs

  (* ---- Cube Summary Formatting ---- *)

  fun modeStr (m : CubeStore.storage_mode) : string =
    case m of
      CubeStore.ModeRolap => "ROLAP"
    | CubeStore.ModeMolap => "MOLAP"
    | CubeStore.ModeHolap => "HOLAP"

  fun dialectStr (d : CubeSchema.dialect_mode) : string =
    case d of
      CubeSchema.DialectSsas => "SSAS"
    | CubeSchema.DialectMondrian3 => "Mondrian3"

  fun hierKindStr (k : CubeDim.hierarchy_kind) : string =
    case k of
      CubeDim.Balanced => "Balanced"
    | CubeDim.Ragged => "Ragged"
    | CubeDim.ParentChild => "ParentChild"

  fun aggKindStr (k : CubeSchema.agg_kind) : string =
    case k of
      CubeSchema.AggSum => "Sum"
    | CubeSchema.AggCount => "Count"
    | CubeSchema.AggMin => "Min"
    | CubeSchema.AggMax => "Max"
    | CubeSchema.AggDistinctCount => "DistinctCount"
    | CubeSchema.AggAvg => "Avg"
    | CubeSchema.AggFirstChild => "FirstChild"
    | CubeSchema.AggLastChild => "LastChild"
    | CubeSchema.AggFirstNonEmpty => "FirstNonEmpty"
    | CubeSchema.AggLastNonEmpty => "LastNonEmpty"
    | CubeSchema.AggAvgOfChildren => "AvgOfChildren"
    | CubeSchema.AggByAccount _ => "ByAccount"

  fun precStr (p : CubeSchema.precision_mode) : string =
    case p of
      CubeSchema.PrecReal => "real"
    | CubeSchema.PrecRational => "rational"
    | CubeSchema.PrecInt64 => "int64"

  fun layoutStr (l : CubeStore.cuboid_layout) : string =
    case l of
      CubeStore.DenseTile => "DenseTile"
    | CubeStore.SparseCsr => "SparseCsr"

  fun cubeSummaryToDoc (opts : options) (c : Cube.t) : role Pretty.doc =
    let
      val box = if #ascii opts then asciiBox else unicodeBox
      val sch = Cube.schema c
      val dims = Cube.dimensions c
      val mgs = #measureGroups sch
      val calcMs = #calcMembers sch
      val cuboids = Cube.cuboidStats c
      val maxRows = Int.max (1, #maxRows opts)

      val titleText =
        "Cube: " ^ Cube.name c
        ^ " | mode=" ^ modeStr (Cube.storageMode c)
        ^ " | dialect=" ^ dialectStr (Cube.dialect c)
        ^ (case Cube.activeRole c of
             NONE => ""
           | SOME r => " | role=" ^ #name r)
        ^ (case Cube.activeScenario c of
             NONE => ""
           | SOME sc =>
               " | scenario=" ^ CubeWriteback.name sc
               ^ " (" ^ Int.toString (CubeWriteback.deltaCount sc) ^ " deltas)")

      val dimLines : (role * string) list =
        List.map (fn d =>
          let
            val hStrs =
              List.map (fn h =>
                CubeDim.hierName h
                ^ " (" ^ hierKindStr (CubeDim.hierKind h)
                ^ ", " ^ Int.toString (List.length (CubeDim.levels h)) ^ " lvls"
                ^ ", " ^ Int.toString (CubeDim.memberCount h) ^ " members)")
                (CubeDim.hierarchies d)
          in
            (RoleMember, "Dim " ^ CubeDim.dimName d ^ ": " ^ String.concatWith "; " hStrs)
          end) dims

      val mgLines : (role * string) list =
        List.map (fn (mg : CubeSchema.measure_group) =>
          let
            val mStrs =
              List.map (fn (m : CubeSchema.measure_def) =>
                #name m ^ " [" ^ aggKindStr (#aggKind m) ^ ", " ^ precStr (#precision m) ^ "]")
                (#measures mg)
          in
            (RoleMeasure,
             "MG " ^ #name mg ^ " (fact=" ^ #factTable mg ^ "): " ^ String.concatWith ", " mStrs)
          end) mgs

      val calcLine : (role * string) list =
        case calcMs of
          [] => []
        | cms =>
            [(RoleMeasure,
              "CalcMembers: " ^ String.concatWith ", "
                (List.map (fn (cm : CubeSchema.calc_member_def) => #uniqueName cm) cms))]

      val totalBytes =
        List.foldl (fn (st : CubeStore.cuboid_stats, acc) => acc + #memoryBytes st) 0 cuboids

      val cuboidHdrLine =
        (RoleAxisHeader,
         "Cuboids: " ^ Int.toString (List.length cuboids)
         ^ " materialized (" ^ Int.toString totalBytes ^ " bytes)")

      val shownCuboids =
        if List.length cuboids <= maxRows then cuboids
        else List.take (cuboids, maxRows)

      val cuboidDetailLines : (role * string) list =
        List.map (fn (st : CubeStore.cuboid_stats) =>
          (RoleNumber,
           "  " ^ #measureGroup st ^ " " ^ CubeStore.cuboidIdToString (#id st)
           ^ " [" ^ layoutStr (#layout st) ^ ", rows=" ^ Int.toString (#rowCount st)
           ^ ", bytes=" ^ Int.toString (#memoryBytes st)
           ^ ", hits=" ^ Int.toString (#hits st)
           ^ ", refreshes=" ^ Int.toString (#refreshes st) ^ "]")) shownCuboids

      val cuboidMoreLine =
        if List.length cuboids > maxRows then
          [(RoleEmpty, "  ... (" ^ Int.toString (List.length cuboids - maxRows) ^ " more cuboids)")]
        else []

      val allBodyLines =
        dimLines @ mgLines @ calcLine @ [cuboidHdrLine] @ cuboidDetailLines @ cuboidMoreLine

      val sanitizedTitle = sanitizeCell titleText
      val titleW = DisplayWidth.columns sanitizedTitle
      val sanitizedBody =
        List.map (fn (rl, txt) =>
          let val s = sanitizeCell txt
          in (rl, s, DisplayWidth.columns s) end) allBodyLines
      val innerW =
        List.foldl (fn ((_, _, w), acc) => Int.max (w, acc)) titleW sanitizedBody

      val top = ann (RoleBorder, #tl box ^ repeatStr (#hz box, innerW + 2) ^ #tr box)
      val titleRow =
        Pretty.concat [ann (RoleBorder, #vt box ^ " "),
                       ann (RoleBanner, padRight (sanitizedTitle, titleW, innerW)),
                       ann (RoleBorder, " " ^ #vt box)]
      val sep = ann (RoleBorder, #ml box ^ repeatStr (#hz box, innerW + 2) ^ #mr box)
      val bodyRows =
        List.map (fn (rl, s, w) =>
          Pretty.concat [ann (RoleBorder, #vt box ^ " "),
                         ann (rl, padRight (s, w, innerW)),
                         ann (RoleBorder, " " ^ #vt box)]) sanitizedBody
      val bot = ann (RoleBorder, #bl box ^ repeatStr (#hz box, innerW + 2) ^ #br box)
    in
      Pretty.concat (joinHard ([top, titleRow, sep] @ bodyRows @ [bot]))
    end

  fun cubeSummaryToString (c : Cube.t) : string =
    Pretty.render 10000 (cubeSummaryToDoc defaultOptions c)

  (* ---- CSV Export ---- *)

  fun toCsvString (cs : CellSet.t) : string =
    let
      val r = Rel.materialize (CellSet.toRel cs)
      val cols = Rel.columns r
      val headers = Vector.fromList (List.map RelCol.dataName cols)
      val nr = Rel.nrows r
      val rows =
        Vector.tabulate (nr, fn rowIdx =>
          Vector.fromList
            (List.map (fn cd =>
               case RelCol.showOptAt (cd, rowIdx) of
                 NONE => ""
               | SOME s => s) cols))
    in
      Csv.toString Csv.defaultOptions {headers = headers, rows = rows}
    end
end
