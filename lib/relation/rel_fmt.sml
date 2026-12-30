(* Demand-loaded `Pretty.doc` Unicode and ASCII tabular rendering for `Rel.t`,
   `Rel.ordered`, and `RelOltp.t`.

   Implements: REL_FMT *)
structure RelFmt :> REL_FMT =
struct
  datatype role =
      RoleBorder
    | RoleHeader
    | RoleType
    | RoleNumber
    | RoleNull
    | RoleText

  type options = {
    maxRows : int,
    maxCols : int,
    maxCellWidth : int,
    ascii : bool,
    showTypes : bool,
    showFds : bool
  }

  val defaultOptions : options = {
    maxRows = 20,
    maxCols = 12,
    maxCellWidth = 32,
    ascii = false,
    showTypes = true,
    showFds = true
  }

  (* ---- String Sanitization, UTF-8 Codepoint Width & Truncation ---- *)

  fun sanitizeCell (s : string) : string =
    let
      val n = String.size s
      fun isUtf8C1 (i : int) : bool =
        i + 1 < n
        andalso Char.ord (String.sub (s, i)) = 194
        andalso let val b1 = Char.ord (String.sub (s, i + 1))
                in b1 >= 128 andalso b1 <= 159 end
      fun needsEscape i =
        if i >= n then false
        else
          let val c = Char.ord (String.sub (s, i))
          in c < 32 orelse c = 127 orelse isUtf8C1 i orelse needsEscape (i + 1) end
    in
      if not (needsEscape 0) then s
      else
        let
          val buf = CharBuf.new n
          fun loop i =
            if i >= n then ()
            else if isUtf8C1 i then
              (CharBuf.pushChar (buf, #" ");
               loop (i + 2))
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

  fun isNumericKind (k : RelCol.col_kind) : bool =
    case k of
      RelCol.KInt => true
    | RelCol.KInt64 => true
    | RelCol.KReal => true
    | RelCol.KRational => true
    | _ => false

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

  fun formatBanner (cols : RelCol.col_data vector, nrows : int, shownRowCount : int,
                    shownColCount : int, fds : FdSet.t, isOrdered : bool,
                    showFds : bool) : role Pretty.doc =
    let
      val ncols = Vector.length cols
      val rowLabel = if nrows = 1 then "1 row" else Int.toString nrows ^ " rows"
      val colLabel = if ncols = 1 then "1 col" else Int.toString ncols ^ " cols"
      val elidePart =
        if shownRowCount < nrows orelse shownColCount < ncols then
          ", showing " ^ Int.toString shownRowCount ^ "x" ^ Int.toString shownColCount
        else ""
      val ordPart = if isOrdered then ", ordered" else ""
      val shapeStr = "(" ^ rowLabel ^ " x " ^ colLabel ^ elidePart ^ ordPart ^ ")"
      val fdPart =
        if not showFds orelse ncols = 0 orelse FdSet.isEmpty fds then ""
        else
          let
            val colNames = List.tabulate (ncols, fn j => RelCol.dataName (Vector.sub (cols, j)))
            val universe = FdSet.setFromList colNames
            val keys = FdSet.candidateKeys {universe = universe, fds = fds, maxKeys = 4}
            val fdList = FdSet.toList fds
            fun fmtSet s = "{" ^ String.concatWith ", " (FdSet.setToList s) ^ "}"
            val keysStr =
              if List.null keys then ""
              else " | keys: " ^ String.concatWith ", " (List.map fmtSet keys)
            val maxShowFds = 6
            val shownFds =
              if List.length fdList <= maxShowFds then fdList
              else List.take (fdList, maxShowFds)
            val fdsBody =
              String.concatWith "; "
                (List.map (fn {lhs, rhs} => fmtSet lhs ^ " -> " ^ fmtSet rhs) shownFds)
            val fdsTail = if List.length fdList > maxShowFds then "; ..." else ""
            val fdsStr =
              if List.null fdList then ""
              else " | fds: " ^ fdsBody ^ fdsTail
          in
            keysStr ^ fdsStr
          end
    in
      ann (RoleType, shapeStr ^ fdPart)
    end

  fun renderTableDoc (opts : options, cols : RelCol.col_data vector, nrows : int,
                      fds : FdSet.t, isOrdered : bool) : role Pretty.doc =
    let
      val ncols = Vector.length cols
      val maxRows = Int.max (0, #maxRows opts)
      val maxCols = Int.max (0, #maxCols opts)
      val maxCellW = Int.max (1, #maxCellWidth opts)
      val box = if #ascii opts then asciiBox else unicodeBox
    in
      if ncols = 0 then
        let
          val msg = "(empty schema: " ^ Int.toString nrows ^ " rows x 0 cols)"
          val w = String.size msg
          val top = ann (RoleBorder, #tl box ^ repeatStr (#hz box, w + 2) ^ #tr box)
          val mid = Pretty.concat [ann (RoleBorder, #vt box ^ " "),
                                   ann (RoleType, msg),
                                   ann (RoleBorder, " " ^ #vt box)]
          val bot = ann (RoleBorder, #bl box ^ repeatStr (#hz box, w + 2) ^ #br box)
        in
          Pretty.concat [top, Pretty.hardline, mid, Pretty.hardline, bot]
        end
      else
        let
          val elidedCols = ncols > maxCols
          val shownColN = Int.min (ncols, maxCols)

          val (topIndices, elidedRows, botIndices) =
            if nrows <= maxRows then
              (List.tabulate (nrows, fn i => i), false, [])
            else if maxRows = 0 then
              ([], true, [])
            else
              let
                val topN = (maxRows + 1) div 2
                val botN = maxRows - topN
              in
                (List.tabulate (topN, fn i => i),
                 true,
                 List.tabulate (botN, fn k => nrows - botN + k))
              end
          val allRowIndices = topIndices @ botIndices
          val shownRowN = List.length allRowIndices

          (* Pre-format headers, types, and shown cells *)
          val colEntries =
            Vector.tabulate (shownColN, fn j =>
              let
                val d = Vector.sub (cols, j)
                val (hdrStr, hdrW) = truncateCell (maxCellW, RelCol.dataName d)
                val (tyStr, tyW) =
                  if #showTypes opts then
                    truncateCell (maxCellW, RelCol.kindToString (RelCol.dataKind d))
                  else ("", 0)
                val isNum = isNumericKind (RelCol.dataKind d)
                val cells =
                  List.map (fn rowIdx =>
                    case RelCol.showOptAt (d, rowIdx) of
                      NONE =>
                        let val (s, w) = truncateCell (maxCellW, "NULL")
                        in (s, w, RoleNull) end
                    | SOME raw =>
                        let val (s, w) = truncateCell (maxCellW, raw)
                        in (s, w, if isNum then RoleNumber else RoleText) end) allRowIndices
                val maxDataW =
                  List.foldl (fn ((_, cw, _), acc) => Int.max (cw, acc))
                    (if elidedRows then 3 else 0) cells
                val colW = Int.max (1, Int.max (hdrW, Int.max (tyW, maxDataW)))
                val topCells = List.take (cells, List.length topIndices)
                val botCells = List.drop (cells, List.length topIndices)
              in
                {hdr = (hdrStr, hdrW),
                 ty = (tyStr, tyW),
                 isNum = isNum,
                 width = colW,
                 topCells = Vector.fromList topCells,
                 botCells = Vector.fromList botCells}
              end)

          val widthsList =
            let
              val base = List.tabulate (shownColN, fn j => #width (Vector.sub (colEntries, j)))
            in
              if elidedCols then base @ [3] else base
            end

          fun borderLine (leftCh : string, midCh : string, rightCh : string) : role Pretty.doc =
            let
              val segs = List.map (fn w => repeatStr (#hz box, w + 2)) widthsList
            in
              ann (RoleBorder, leftCh ^ String.concatWith midCh segs ^ rightCh)
            end

          fun renderRow (cells : (string * int * role * bool) list) : role Pretty.doc =
            let
              val vBar = ann (RoleBorder, #vt box)
              fun cellDoc (s, w, rl, rightAlign, targetW) =
                let
                  val padded = if rightAlign then padLeft (s, w, targetW) else padRight (s, w, targetW)
                in
                  ann (rl, " " ^ padded ^ " ")
                end
              fun interleave ([], _) = [vBar]
                | interleave ((s, w, rl, ra) :: rest, tw :: ws) =
                    vBar :: cellDoc (s, w, rl, ra, tw) :: interleave (rest, ws)
                | interleave (_, []) = [vBar]
            in
              Pretty.concat (interleave (cells, widthsList))
            end

          val headerCells =
            let
              val base = List.tabulate (shownColN, fn j =>
                let val (s, w) = #hdr (Vector.sub (colEntries, j))
                in (s, w, RoleHeader, false) end)
            in
              if elidedCols then base @ [("...", 3, RoleNull, false)] else base
            end

          val typeCells =
            let
              val base = List.tabulate (shownColN, fn j =>
                let val (s, w) = #ty (Vector.sub (colEntries, j))
                in (s, w, RoleType, false) end)
            in
              if elidedCols then base @ [("", 0, RoleType, false)] else base
            end

          fun dataRowDocs (k : int, useTop : bool) : role Pretty.doc =
            let
              val base = List.tabulate (shownColN, fn j =>
                let
                  val entry = Vector.sub (colEntries, j)
                  val cellVec = if useTop then #topCells entry else #botCells entry
                  val (s, w, rl) = Vector.sub (cellVec, k)
                in
                  (s, w, rl, #isNum entry)
                end)
              val cells = if elidedCols then base @ [("...", 3, RoleNull, false)] else base
            in
              renderRow cells
            end

          val elideRowDoc =
            let
              val base = List.tabulate (shownColN, fn _ => ("...", 3, RoleNull, false))
              val cells = if elidedCols then base @ [("...", 3, RoleNull, false)] else base
            in
              renderRow cells
            end

          val topDocs = List.tabulate (List.length topIndices, fn k => dataRowDocs (k, true))
          val botDocs = List.tabulate (List.length botIndices, fn k => dataRowDocs (k, false))
          val bodyDocs =
            if elidedRows then topDocs @ [elideRowDoc] @ botDocs
            else topDocs

          val headerLines =
            [borderLine (#tl box, #tm box, #tr box),
             renderRow headerCells]
            @ (if #showTypes opts then [renderRow typeCells] else [])
            @ (if List.null bodyDocs then [] else [borderLine (#ml box, #mm box, #mr box)])

          val allTableLines =
            headerLines @ bodyDocs @ [borderLine (#bl box, #bm box, #br box)]

          val banner = formatBanner (cols, nrows, shownRowN, shownColN, fds, isOrdered, #showFds opts)
          fun joinHard [] = []
            | joinHard [d] = [d]
            | joinHard (d :: ds) = d :: Pretty.hardline :: joinHard ds
        in
          Pretty.concat (joinHard (allTableLines @ [banner]))
        end
    end

  fun toDoc (opts : options) (r : Rel.t) : role Pretty.doc =
    renderTableDoc (opts, RelInternal.colVecOf r, Rel.nrows r, RelInternal.fdsOf r, false)

  fun toStringWith (opts : options) (r : Rel.t) : string =
    Pretty.render 10000 (toDoc opts r)

  fun toString (r : Rel.t) : string =
    toStringWith defaultOptions r

  fun orderedToDoc (opts : options) (ord : Rel.ordered) : role Pretty.doc =
    renderTableDoc (opts, RelInternal.orderedColVecOf ord, Rel.orderedNrows ord,
                    RelInternal.orderedFdsOf ord, true)

  fun orderedToString (ord : Rel.ordered) : string =
    Pretty.render 10000 (orderedToDoc defaultOptions ord)

  fun oltpToDoc (opts : options) (tbl : RelOltp.t) : role Pretty.doc =
    toDoc opts (RelOltp.toRel tbl)
end
