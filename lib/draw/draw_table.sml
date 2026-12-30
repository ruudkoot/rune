(* Constraint-solved grid and table box layout supporting colspan, rowspan,
   hAlign/vAlign, padding, spacing, per-side borders, rounded corners,
   named port bounds, inline LaTeX math, and Graphviz record parsing. *)

(* Implements: DRAW_TABLE *)
structure DrawTable :> DRAW_TABLE =
struct
  structure G = Geom2d
  structure P = DrawPath

  datatype h_align = Left | Center | Right
  datatype v_align = Top | Middle | Bottom

  type sides = {
    left : bool,
    right : bool,
    top : bool,
    bottom : bool
  }

  type cell = {
    row : int,
    col : int,
    rowspan : int,
    colspan : int,
    text : string,
    fontSizePt : real option,
    textColor : Color.t option,
    fill : Color.t option,
    borderWidthPt : real option,
    borderColor : Color.t option,
    sides : sides option,
    cornerRadiusPt : real,
    paddingPt : real option,
    hAlign : h_align,
    vAlign : v_align,
    minWidthPt : real,
    minHeightPt : real,
    port : string option
  }

  type table = {
    cells : cell list,
    cellSpacingPt : real,
    paddingPt : real,
    borderWidthPt : real,
    borderColor : Color.t,
    fill : Color.t option,
    cornerRadiusPt : real,
    sides : sides,
    defaultTextColor : Color.t,
    maxCellWidthPt : real option
  }

  val allSides : sides = {left = true, right = true, top = true, bottom = true}
  val noSides : sides = {left = false, right = false, top = false, bottom = false}

  fun defaultCell {row, col, text} : cell = {
    row = row,
    col = col,
    rowspan = 1,
    colspan = 1,
    text = text,
    fontSizePt = NONE,
    textColor = NONE,
    fill = NONE,
    borderWidthPt = NONE,
    borderColor = NONE,
    sides = NONE,
    cornerRadiusPt = 0.0,
    paddingPt = NONE,
    hAlign = Center,
    vAlign = Middle,
    minWidthPt = 0.0,
    minHeightPt = 0.0,
    port = NONE
  }

  val emptyTable : table = {
    cells = [],
    cellSpacingPt = 0.0,
    paddingPt = 6.0,
    borderWidthPt = 1.0,
    borderColor = Color.black,
    fill = NONE,
    cornerRadiusPt = 0.0,
    sides = allSides,
    defaultTextColor = Color.black,
    maxCellWidthPt = NONE
  }

  val maxGridDim : int = 4096
  val maxRecordDepth : int = 64

  fun nonNegFinite (def : real, x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then x else def

  fun boxContours (box : G.box, radiusPt : real) : G.segment list list =
    let
      val r = nonNegFinite (0.0, radiusPt)
    in
      if r > 1.0e~6 then P.roundedRect (box, r, r)
      else P.rect box
    end

  fun drawBoxNodes (box : G.box, radiusPt : real, fillOpt : Color.t option,
                    bw : real, bCol : Color.t, sd : sides) : Draw.node list =
    let
      val hasFill =
        case fillOpt of
          SOME c => Color.alpha c > 1.0e~9
        | NONE => false
      val hasBorder =
        bw > 1.0e~9 andalso Color.alpha bCol > 1.0e~9
        andalso (#left sd orelse #right sd orelse #top sd orelse #bottom sd)
      val allOn = #left sd andalso #right sd andalso #top sd andalso #bottom sd
      val style : P.stroke_style = {
        widthPt = bw,
        cap = P.CapSquare,
        join = P.JoinMiter 4.0,
        dash = [],
        dashOffset = 0.0
      }
      val fillNodes =
        case fillOpt of
          SOME c =>
            if hasFill then
              [Draw.Fill {contours = boxContours (box, radiusPt), rule = Draw.NonZero, paint = Draw.Solid c}]
            else []
        | NONE => []
      val strokeNodes =
        if not hasBorder then []
        else if allOn then
          [Draw.Stroke {contours = boxContours (box, radiusPt), style = style, paint = Draw.Solid bCol}]
        else
          let
            val pTL = G.pt (#minX box, #minY box)
            val pTR = G.pt (#maxX box, #minY box)
            val pBR = G.pt (#maxX box, #maxY box)
            val pBL = G.pt (#minX box, #maxY box)
            val segs =
              (if #top sd then [[G.SegLine (pTL, pTR)]] else [])
              @ (if #right sd then [[G.SegLine (pTR, pBR)]] else [])
              @ (if #bottom sd then [[G.SegLine (pBR, pBL)]] else [])
              @ (if #left sd then [[G.SegLine (pBL, pTL)]] else [])
          in
            [Draw.Stroke {contours = segs, style = style, paint = Draw.Solid bCol}]
          end
    in
      fillNodes @ strokeNodes
    end

  fun mapHAlign Left = FontLayout.AlignLeft
    | mapHAlign Center = FontLayout.AlignCenter
    | mapHAlign Right = FontLayout.AlignRight

  type measured_cell = {
    cell : cell,
    row : int,
    col : int,
    rs : int,
    cs : int,
    pad : real,
    para : FontLayout.paragraph,
    reqW : real,
    reqH : real
  }

  fun layout {book, typeface, defaultSizePt, table : table} =
    if List.null (#cells table) then
      {node = Draw.Empty, bounds = {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}, ports = []}
    else
      let
        val defSz = if Real.isFinite defaultSizePt andalso defaultSizePt > 0.0 then defaultSizePt else 11.0
        val tblPad = nonNegFinite (0.0, #paddingPt table)
        val spacing = nonNegFinite (0.0, #cellSpacingPt table)
        val tblBw = nonNegFinite (0.0, #borderWidthPt table)

        fun measureCell (c : cell) : measured_cell =
          let
            val r = Int.min (maxGridDim - 1, Int.max (0, #row c))
            val col = Int.min (maxGridDim - 1, Int.max (0, #col c))
            val rs = Int.min (maxGridDim - r, Int.max (1, #rowspan c))
            val cs = Int.min (maxGridDim - col, Int.max (1, #colspan c))
            val pad = case #paddingPt c of SOME p => nonNegFinite (tblPad, p) | NONE => tblPad
            val sz =
              case #fontSizePt c of
                SOME s => if Real.isFinite s andalso s > 0.0 then s else defSz
              | NONE => defSz
            val wrapMode =
              case #maxCellWidthPt table of
                SOME mw =>
                  if Real.isFinite mw andalso mw > 0.0 then FontLayout.GreedyWrap
                  else FontLayout.NoWrap
              | NONE => FontLayout.NoWrap
            val maxWOpt =
              case #maxCellWidthPt table of
                SOME mw => if Real.isFinite mw andalso mw > 0.0 then SOME mw else NONE
              | NONE => NONE
            val para = FontLayout.layoutMixedMath {
              book = book,
              typeface = typeface,
              sizePt = sz,
              maxWidthPt = maxWOpt,
              lineHeightFactor = 1.2,
              baseDir = FontBidi.DirLtr,
              wrap = wrapMode,
              align = mapHAlign (#hAlign c),
              tabularNums = true
            } (#text c)
            val minW = nonNegFinite (0.0, #minWidthPt c)
            val minH = nonNegFinite (0.0, #minHeightPt c)
            val contentW = nonNegFinite (0.0, #widthPt para)
            val contentH = nonNegFinite (0.0, #heightPt para)
          in
            {
              cell = c,
              row = r,
              col = col,
              rs = rs,
              cs = cs,
              pad = pad,
              para = para,
              reqW = Real.max (minW, contentW + 2.0 * pad),
              reqH = Real.max (minH, contentH + 2.0 * pad)
            }
          end

        val mCells = List.map measureCell (#cells table)
        val nRows = List.foldl (fn (m, mx) => Int.max (mx, #row m + #rs m)) 1 mCells
        val nCols = List.foldl (fn (m, mx) => Int.max (mx, #col m + #cs m)) 1 mCells

        val colW = Array.array (nCols, 0.0)
        val rowH = Array.array (nRows, 0.0)

        (* Pass 1: single-column and single-row cells *)
        val () =
          List.app (fn (m : measured_cell) =>
            (if #cs m = 1 then
               Array.update (colW, #col m, Real.max (Array.sub (colW, #col m), #reqW m))
             else ();
             if #rs m = 1 then
               Array.update (rowH, #row m, Real.max (Array.sub (rowH, #row m), #reqH m))
             else ())) mCells

        (* Pass 2: multi-column and multi-row spans in increasing span order *)
        val byCs = ListSort.sort (fn (a : measured_cell, b : measured_cell) => Int.compare (#cs a, #cs b)) mCells
        val () =
          List.app (fn (m : measured_cell) =>
            if #cs m > 1 then
              let
                fun sumCols (k, acc) =
                  if k >= #col m + #cs m then acc
                  else sumCols (k + 1, acc + Array.sub (colW, k))
                val cur = sumCols (#col m, 0.0) + Real.fromInt (#cs m - 1) * spacing
              in
                if #reqW m > cur then
                  let
                    val delta = (#reqW m - cur) / Real.fromInt (#cs m)
                    fun addCols k =
                      if k >= #col m + #cs m then ()
                      else (Array.update (colW, k, Array.sub (colW, k) + delta); addCols (k + 1))
                  in
                    addCols (#col m)
                  end
                else ()
              end
            else ()) byCs

        val byRs = ListSort.sort (fn (a : measured_cell, b : measured_cell) => Int.compare (#rs a, #rs b)) mCells
        val () =
          List.app (fn (m : measured_cell) =>
            if #rs m > 1 then
              let
                fun sumRows (k, acc) =
                  if k >= #row m + #rs m then acc
                  else sumRows (k + 1, acc + Array.sub (rowH, k))
                val cur = sumRows (#row m, 0.0) + Real.fromInt (#rs m - 1) * spacing
              in
                if #reqH m > cur then
                  let
                    val delta = (#reqH m - cur) / Real.fromInt (#rs m)
                    fun addRows k =
                      if k >= #row m + #rs m then ()
                      else (Array.update (rowH, k, Array.sub (rowH, k) + delta); addRows (k + 1))
                  in
                    addRows (#row m)
                  end
                else ()
              end
            else ()) byRs

        val colX = Array.array (nCols, spacing)
        val () =
          let
            fun lp (k, x) =
              if k >= nCols then ()
              else (Array.update (colX, k, x); lp (k + 1, x + Array.sub (colW, k) + spacing))
          in
            lp (0, spacing)
          end

        val rowY = Array.array (nRows, spacing)
        val () =
          let
            fun lp (k, y) =
              if k >= nRows then ()
              else (Array.update (rowY, k, y); lp (k + 1, y + Array.sub (rowH, k) + spacing))
          in
            lp (0, spacing)
          end

        val totalW =
          Array.sub (colX, nCols - 1) + Array.sub (colW, nCols - 1) + spacing
        val totalH =
          Array.sub (rowY, nRows - 1) + Array.sub (rowH, nRows - 1) + spacing
        val tableBox : G.box = {minX = 0.0, minY = 0.0, maxX = totalW, maxY = totalH}

        val outerFillNodes =
          drawBoxNodes (tableBox, #cornerRadiusPt table, #fill table, 0.0, #borderColor table, noSides)

        val (cellNodesRev, portsRev) =
          List.foldl (fn (m : measured_cell, (nAcc, pAcc)) =>
            let
              val c = #cell m
              val x0 = Array.sub (colX, #col m)
              val xLast = #col m + #cs m - 1
              val x1 = Array.sub (colX, xLast) + Array.sub (colW, xLast)
              val y0 = Array.sub (rowY, #row m)
              val yLast = #row m + #rs m - 1
              val y1 = Array.sub (rowY, yLast) + Array.sub (rowH, yLast)
              val cBox : G.box = {minX = x0, minY = y0, maxX = x1, maxY = y1}
              val bw = case #borderWidthPt c of SOME w => nonNegFinite (0.0, w) | NONE => tblBw
              val bCol = getOpt (#borderColor c, #borderColor table)
              val sd = getOpt (#sides c, allSides)
              val boxNs = drawBoxNodes (cBox, #cornerRadiusPt c, #fill c, bw, bCol, sd)

              val innerW = Real.max (0.0, (x1 - x0) - 2.0 * #pad m)
              val innerH = Real.max (0.0, (y1 - y0) - 2.0 * #pad m)
              val pw = #widthPt (#para m)
              val ph = #heightPt (#para m)
              val tx =
                case #hAlign c of
                  Left => x0 + #pad m
                | Center => x0 + #pad m + 0.5 * (innerW - pw)
                | Right => x0 + #pad m + (innerW - pw)
              val ty =
                case #vAlign c of
                  Top => y0 + #pad m
                | Middle => y0 + #pad m + 0.5 * (innerH - ph)
                | Bottom => y0 + #pad m + (innerH - ph)
              val tCol = getOpt (#textColor c, #defaultTextColor table)
              val textNs =
                if List.null (#lines (#para m)) orelse Color.alpha tCol <= 1.0e~9 then []
                else [Draw.Paragraph {origin = G.pt (tx, ty), paragraph = #para m, paint = Draw.Solid tCol}]
              val pAcc' =
                case #port c of
                  SOME pName => (pName, cBox) :: pAcc
                | NONE => pAcc
            in
              (List.revAppend (boxNs @ textNs, nAcc), pAcc')
            end) ([], []) mCells

        val outerBorderNodes =
          drawBoxNodes (tableBox, #cornerRadiusPt table, NONE, tblBw, #borderColor table, #sides table)

        val allNodes = outerFillNodes @ List.rev cellNodesRev @ outerBorderNodes
        val rootNode =
          case allNodes of
            [] => Draw.Empty
          | [single] => single
          | many => Draw.Group many
      in
        {node = rootNode, bounds = tableBox, ports = List.rev portsRev}
      end

  (* ---- Graphviz record / Mrecord parser ---- *)

  datatype rec_item =
      RLeaf of {port : string option, text : string, align : h_align}
    | RGroup of bool * rec_item list (* true = horizontal, false = vertical *)

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun unescapeAndExtractPort (raw : string) : {port : string option, text : string, align : h_align} =
    let
      val n = String.size raw
      val trimmedStart =
        let
          fun skip i = if i < n andalso Char.isSpace (String.sub (raw, i)) then skip (i + 1) else i
        in
          skip 0
        end

      val (portOpt, bodyStart) =
        if trimmedStart < n andalso String.sub (raw, trimmedStart) = #"<" then
          let
            fun findGt i =
              if i >= n then NONE
              else if String.sub (raw, i) = #"\\" andalso i + 1 < n then findGt (i + 2)
              else if String.sub (raw, i) = #">" then SOME i
              else findGt (i + 1)
          in
            case findGt (trimmedStart + 1) of
              SOME gt =>
                let val p = trimAscii (String.substring (raw, trimmedStart + 1, gt - (trimmedStart + 1)))
                in (if p = "" then NONE else SOME p, gt + 1) end
            | NONE => (NONE, 0)
          end
        else (NONE, 0)

      val alignRef = ref Center
      fun decode (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\\" andalso i + 1 < n then
              let val nx = String.sub (raw, i + 1)
              in
                case nx of
                  #"n" => decode (i + 2, #"\n" :: acc)
                | #"l" => (alignRef := Left; decode (i + 2, #"\n" :: acc))
                | #"r" => (alignRef := Right; decode (i + 2, #"\n" :: acc))
                | _ => decode (i + 2, nx :: acc)
              end
            else decode (i + 1, c :: acc)
          end
      val bodyText = trimAscii (decode (bodyStart, []))
    in
      {port = portOpt, text = bodyText, align = !alignRef}
    end

  fun parseRecordAst (s : string) : rec_item =
    let
      val n = String.size s
      fun parseSeq (depth : int, i : int, horiz : bool, stopAtBrace : bool, itemsAcc : rec_item list)
          : rec_item * int =
        let
          fun flushText (bufRev, iNext, acc) =
            let
              val txt = String.implode (List.rev bufRev)
              val {port, text, align} = unescapeAndExtractPort txt
              val leaf = RLeaf {port = port, text = text, align = align}
            in
              (leaf :: acc, iNext)
            end

          fun scanField (j : int, bufRev : char list, sawGroup : rec_item option, acc : rec_item list)
              : rec_item * int =
            if j >= n then
              let
                val acc' =
                  case sawGroup of
                    SOME g => g :: acc
                  | NONE => #1 (flushText (bufRev, j, acc))
              in
                (RGroup (horiz, List.rev acc'), j)
              end
            else
              let val c = String.sub (s, j)
              in
                if c = #"\\" andalso j + 1 < n then
                  scanField (j + 2, String.sub (s, j + 1) :: #"\\" :: bufRev, sawGroup, acc)
                else if c = #"|" then
                  let
                    val acc' =
                      case sawGroup of
                        SOME g => g :: acc
                      | NONE => #1 (flushText (bufRev, j, acc))
                  in
                    scanField (j + 1, [], NONE, acc')
                  end
                else if c = #"{" andalso depth < maxRecordDepth then
                  let
                    val (sub, afterBrace) = parseSeq (depth + 1, j + 1, not horiz, true, [])
                  in
                    scanField (afterBrace, [], SOME sub, acc)
                  end
                else if stopAtBrace andalso c = #"}" then
                  let
                    val acc' =
                      case sawGroup of
                        SOME g => g :: acc
                      | NONE => #1 (flushText (bufRev, j, acc))
                  in
                    (RGroup (horiz, List.rev acc'), j + 1)
                  end
                else
                  scanField (j + 1, c :: bufRev, sawGroup, acc)
              end
        in
          scanField (i, [], NONE, itemsAcc)
        end

      val (ast, _) = parseSeq (0, 0, true, false, [])
    in
      case ast of
        RGroup (_, [single as RGroup _]) => single
      | other => other
    end

  fun gcd (a : int, b : int) : int =
    if b = 0 then Int.abs a else gcd (b, a mod b)

  fun lcmCapped (a : int, b : int) : int =
    if a <= 0 orelse b <= 0 then 1
    else
      let
        val g = gcd (a, b)
        val res = IntInf.* (IntInf.fromInt (a div g), IntInf.fromInt b)
      in
        if IntInf.> (res, IntInf.fromInt 64) then Int.max (a, b)
        else IntInf.toInt res
      end

  datatype sized_item =
      SLeaf of {port : string option, text : string, align : h_align}
    | SGroup of bool * int * int * sized_item list

  fun itemDims (SLeaf _) : int * int = (1, 1)
    | itemDims (SGroup (_, c, r, _)) = (c, r)

  fun annotateSizes (RLeaf x) : sized_item = SLeaf x
    | annotateSizes (RGroup (h, [])) = SGroup (h, 1, 1, [])
    | annotateSizes (RGroup (true, xs)) =
        let
          val sxs = List.map annotateSizes xs
          val (cols, rows) =
            List.foldl (fn (it, (cAcc, rAcc)) =>
              let val (c, r) = itemDims it
              in (cAcc + c, lcmCapped (rAcc, r)) end) (0, 1) sxs
        in
          SGroup (true, cols, rows, sxs)
        end
    | annotateSizes (RGroup (false, xs)) =
        let
          val sxs = List.map annotateSizes xs
          val (cols, rows) =
            List.foldl (fn (it, (cAcc, rAcc)) =>
              let val (c, r) = itemDims it
              in (lcmCapped (cAcc, c), rAcc + r) end) (1, 0) sxs
        in
          SGroup (false, cols, rows, sxs)
        end

  fun mulDivInt (a : int, b : int, d : int) : int =
    IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt a, IntInf.fromInt b), IntInf.fromInt d))

  fun flattenAst (r0 : int, c0 : int, rs : int, cs : int, it : sized_item, acc : cell list) : cell list =
    case it of
      SLeaf {port, text, align} =>
        let
          val base = defaultCell {row = r0, col = c0, text = text}
          val cell1 : cell = {
            row = r0, col = c0, rowspan = rs, colspan = cs,
            text = #text base, fontSizePt = #fontSizePt base, textColor = #textColor base,
            fill = #fill base, borderWidthPt = #borderWidthPt base,
            borderColor = #borderColor base, sides = #sides base,
            cornerRadiusPt = #cornerRadiusPt base, paddingPt = #paddingPt base,
            hAlign = align, vAlign = #vAlign base,
            minWidthPt = #minWidthPt base, minHeightPt = #minHeightPt base,
            port = port
          }
        in
          cell1 :: acc
        end
    | SGroup (_, _, _, []) => acc
    | SGroup (true, totalC, _, xs) =>
        let
          val totalSubC = Int.max (1, totalC)
          val n = List.length xs
          fun place ([], _, _, a) = a
            | place (item :: rest, idx, curC, a) =
                let
                  val (subC, _) = itemDims item
                  val w =
                    if idx = n - 1 then Int.max (1, (c0 + cs) - curC)
                    else Int.max (1, mulDivInt (cs, subC, totalSubC))
                in
                  place (rest, idx + 1, curC + w, flattenAst (r0, curC, rs, w, item, a))
                end
        in
          place (xs, 0, c0, acc)
        end
    | SGroup (false, _, totalR, xs) =>
        let
          val totalSubR = Int.max (1, totalR)
          val n = List.length xs
          fun place ([], _, _, a) = a
            | place (item :: rest, idx, curR, a) =
                let
                  val (_, subR) = itemDims item
                  val h =
                    if idx = n - 1 then Int.max (1, (r0 + rs) - curR)
                    else Int.max (1, mulDivInt (rs, subR, totalSubR))
                in
                  place (rest, idx + 1, curR + h, flattenAst (curR, c0, h, cs, item, a))
                end
        in
          place (xs, 0, r0, acc)
        end

  fun parseRecord (spec : string) : table =
    let
      val ast = annotateSizes (parseRecordAst spec)
      val (cols, rows) = itemDims ast
      val cells = List.rev (flattenAst (0, 0, Int.max (1, rows), Int.max (1, cols), ast, []))
    in
      {
        cells = cells,
        cellSpacingPt = 0.0,
        paddingPt = 6.0,
        borderWidthPt = 1.0,
        borderColor = Color.black,
        fill = NONE,
        cornerRadiusPt = 0.0,
        sides = allSides,
        defaultTextColor = Color.black,
        maxCellWidthPt = NONE
      }
    end
end
