(* Multi-line bidirectional paragraph layout with greedy wrapping, Knuth-Plass
   (1981) minimum-demerits DP optimal line breaking, and mixed prose / inline
   LaTeX math spans aligned onto a single shared y = 0 baseline. *)

(* Implements: FONT_LAYOUT *)
structure FontLayout :> FONT_LAYOUT =
struct
  datatype wrap_mode = NoWrap | GreedyWrap | KnuthPlassOptimal
  datatype align = AlignLeft | AlignCenter | AlignRight | AlignJustify

  datatype inline =
      TextSpan of {
        text : string,
        query : FontBook.query,
        sizePt : real,
        features : FontShape.feature list
      }
    | InlineMath of {latex : string, sizePt : real, style : FontMath.math_style}

  type positioned_glyph = {
    font : OpenType.font,
    glyphId : int,
    codepoint : int option,
    sizePt : real,
    xPt : real,
    yPt : real,
    cluster : int
  }

  type rule_box = {xPt : real, yPt : real, widthPt : real, heightPt : real}

  type line = {
    glyphs : positioned_glyph list,
    rules : rule_box list,
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    baselineYPt : real
  }

  type paragraph = {
    lines : line list,
    widthPt : real,
    heightPt : real,
    firstBaselineYPt : real
  }

  type paragraph_options = {
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    sizePt : real,
    maxWidthPt : real option,
    lineHeightFactor : real,
    baseDir : FontBidi.base_dir,
    wrap : wrap_mode,
    align : align,
    tabularNums : bool
  }

  (* ---- Atomic breakable layout token ---- *)

  type token = {
    isSpace : bool,
    breakAfter : bool,
    hardBreak : bool,
    widthPt : real,
    stretchPt : real,
    shrinkPt : real,
    ascentPt : real,
    descentPt : real,
    bidiLevel : int,
    glyphs : positioned_glyph list,
    rules : rule_box list
  }

  fun shiftGlyph (dx : real) (g : positioned_glyph) : positioned_glyph = {
    font = #font g, glyphId = #glyphId g, codepoint = #codepoint g,
    sizePt = #sizePt g, xPt = #xPt g + dx, yPt = #yPt g, cluster = #cluster g
  }

  fun shiftRule (dx : real) (r : rule_box) : rule_box = {
    xPt = #xPt r + dx, yPt = #yPt r, widthPt = #widthPt r, heightPt = #heightPt r
  }

  fun isAllAsciiSpace (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in if c = #" " orelse c = #"\t" then lp (i + 1) else false end
    in n > 0 andalso lp 0 end

  fun isNewlineSlice (s : string) : bool =
    s = "\n" orelse s = "\r" orelse s = "\r\n"

  fun fontLineMetrics (font : OpenType.font, sizePt : real) : real * real =
    let
      val m = OpenType.metrics font
      val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
      val sc = sizePt / upm
    in
      (Real.fromInt (#ascender m) * sc, Real.abs (Real.fromInt (#descender m)) * sc)
    end

  fun shapedToToken (shaped : FontShape.shaped_glyph list, isSpace : bool,
                     breakAfter : bool, bidiLevel : int,
                     fallbackAsc : real, fallbackDesc : real) : token =
    let
      fun lp ([], x, asc, desc, acc) = (x, asc, desc, List.rev acc)
        | lp (g :: rest, x, asc, desc, acc) =
            let
              val (fa, fd) = fontLineMetrics (#font g, #sizePt g)
              val pg : positioned_glyph = {
                font = #font g,
                glyphId = #glyphId g,
                codepoint = #codepoint g,
                sizePt = #sizePt g,
                xPt = x + #xOffsetPt g,
                yPt = #yOffsetPt g,
                cluster = #cluster g
              }
            in
              lp (rest, x + #xAdvancePt g, Real.max (asc, fa), Real.max (desc, fd), pg :: acc)
            end
      val (w, asc, desc, gs) = lp (shaped, 0.0, fallbackAsc, fallbackDesc, [])
    in
      {
        isSpace = isSpace,
        breakAfter = breakAfter,
        hardBreak = false,
        widthPt = w,
        stretchPt = if isSpace then w * 0.5 else 0.0,
        shrinkPt = if isSpace then w * 0.333333 else 0.0,
        ascentPt = asc,
        descentPt = desc,
        bidiLevel = bidiLevel,
        glyphs = gs,
        rules = []
      }
    end

  (* Tokenize a single TextSpan using UAX #9 BiDi + UAX #24 Scripts + UAX #14 line breaks *)
  fun tokenizeTextSpan (book : FontBook.t, baseDir : FontBidi.base_dir,
                        tabularNums : bool,
                        {text, query, sizePt, features} :
                          {text : string, query : FontBook.query, sizePt : real,
                           features : FontShape.feature list}) : token list =
    let
      val n = String.size text
      val primaryFont = FontBook.resolveOptical (book, query, sizePt)
      val (defAsc, defDesc) = fontLineMetrics (primaryFont, sizePt)
    in
      if n = 0 then []
      else
        let
          val bidiRes = FontBidi.itemize baseDir text
          val breaksVec = FontBidi.lineBreakOpportunities text
          val nBrk = Vector.length breaksVec

          (* Lookup break kind at byte boundary `off` *)
          fun breakAt (off : int) : FontBidi.break_kind =
            let
              fun bsearch (lo, hi) =
                if lo > hi then FontBidi.BreakProhibited
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val (bOff, bk) = Vector.sub (breaksVec, mid)
                  in
                    if off < bOff then bsearch (lo, mid - 1)
                    else if off > bOff then bsearch (mid + 1, hi)
                    else bk
                  end
            in bsearch (0, nBrk - 1) end

          (* Split each BiDi run at whitespace/newline/break boundaries into tokens *)
          fun splitRun (run : FontBidi.bidi_run) : token list =
            let
              val rStart = #startByte run
              val rEnd = #endByte run
              val shapeOpts : FontShape.shape_options = {
                sizePt = sizePt,
                script = SOME (#script run),
                language = NONE,
                dir = #dir run,
                features = features,
                tabularNums = tabularNums
              }
              fun makeChunkToken (sOff, eOff, allowAfter) =
                let
                  val sub = String.substring (text, sOff, eOff - sOff)
                in
                  if isNewlineSlice sub then
                    {
                      isSpace = false, breakAfter = true, hardBreak = true,
                      widthPt = 0.0, stretchPt = 0.0, shrinkPt = 0.0,
                      ascentPt = defAsc, descentPt = defDesc,
                      bidiLevel = #level run, glyphs = [], rules = []
                    }
                  else
                    let
                      val isSp = isAllAsciiSpace sub
                      val shaped = FontShape.shapeRun (book, query, shapeOpts, sub)
                    in
                      shapedToToken (shaped, isSp, allowAfter, #level run, defAsc, defDesc)
                    end
                end

              (* Walk UTF-8 characters inside [rStart, rEnd) splitting on newlines,
                 space transitions, and UAX #14 BreakAllowed/BreakMandatory *)
              fun walk (i, curStart, curIsSp, acc) =
                if i >= rEnd then
                  let
                    val acc' =
                      if curStart < rEnd then
                        let val bk = breakAt rEnd
                            val allow = (bk <> FontBidi.BreakProhibited)
                        in makeChunkToken (curStart, rEnd, allow) :: acc end
                      else acc
                  in List.rev acc' end
                else
                  let
                    val (cp, len) = Utf8.next (text, i)
                    val nxt = i + len
                    val isNl = (cp = 0x0A orelse cp = 0x0D)
                    val isSp = (cp = 0x20 orelse cp = 0x09)
                  in
                    if isNl then
                      let
                        val acc1 =
                          if curStart < i then makeChunkToken (curStart, i, false) :: acc
                          else acc
                        val nlEnd =
                          if cp = 0x0D andalso nxt < rEnd andalso String.sub (text, nxt) = #"\n"
                          then nxt + 1 else nxt
                        val nlTok = makeChunkToken (i, nlEnd, true)
                      in
                        walk (nlEnd, nlEnd, false, nlTok :: acc1)
                      end
                    else if curStart < i andalso isSp <> curIsSp then
                      let
                        val bk = breakAt i
                        val tok = makeChunkToken (curStart, i, bk <> FontBidi.BreakProhibited)
                      in
                        walk (i, i, isSp, tok :: acc)
                      end
                    else
                      let val bk = breakAt nxt
                      in
                        if bk <> FontBidi.BreakProhibited then
                          let val tok = makeChunkToken (curStart, nxt, true)
                          in walk (nxt, nxt, false, tok :: acc) end
                        else
                          walk (nxt, curStart, isSp, acc)
                      end
                  end
            in
              walk (rStart, rStart, false, [])
            end
        in
          List.concat (List.map splitRun (#runs bidiRes))
        end
    end

  fun mathBoxToToken (box : FontMath.math_box, bidiLevel : int) : token =
    let
      fun splitPrims ([], gs, rs) = (List.rev gs, List.rev rs)
        | splitPrims (FontMath.MathGlyph g :: rest, gs, rs) =
            let
              val pg : positioned_glyph = {
                font = #font g, glyphId = #glyphId g, codepoint = #codepoint g,
                sizePt = #sizePt g, xPt = #xPt g, yPt = #yPt g, cluster = 0
              }
            in splitPrims (rest, pg :: gs, rs) end
        | splitPrims (FontMath.MathRule r :: rest, gs, rs) =
            splitPrims (rest, gs, r :: rs)
      val (gs, rs) = splitPrims (#prims box, [], [])
    in
      {
        isSpace = false,
        breakAfter = false,
        hardBreak = false,
        widthPt = #widthPt box,
        stretchPt = 0.0,
        shrinkPt = 0.0,
        ascentPt = #ascentPt box,
        descentPt = #descentPt box,
        bidiLevel = bidiLevel,
        glyphs = gs,
        rules = rs
      }
    end

  (* ---- Split token list into hard paragraphs separated by hardBreak ---- *)

  fun splitHardParagraphs (toks : token list) : token list list =
    let
      fun go ([], cur, acc) = List.rev (List.rev cur :: acc)
        | go (t :: rest, cur, acc) =
            if #hardBreak t then go (rest, [], List.rev cur :: acc)
            else go (rest, t :: cur, acc)
    in
      if List.null toks then [[]]
      else go (toks, [], [])
    end

  (* Strip trailing space tokens from a line slice *)
  fun stripTrailingSpaces (toks : token list) : token list =
    let
      fun dropSp [] = []
        | dropSp (t :: r) = if #isSpace t then dropSp r else t :: r
    in List.rev (dropSp (List.rev toks)) end

  fun stripLeadingSpaces (toks : token list) : token list =
    case toks of
      [] => []
    | t :: r => if #isSpace t then stripLeadingSpaces r else toks

  (* ---- Greedy Line Breaker ---- *)

  fun breakGreedy (toks : token list, maxW : real) : token list list =
    let
      val tv = Vector.fromList toks
      val n = Vector.length tv
      fun lineWidth (lo, hi) =
        let
          fun endNonSp k =
            if k > lo andalso #isSpace (Vector.sub (tv, k - 1)) then endNonSp (k - 1)
            else k
          val e = endNonSp hi
          fun sum (k, acc) = if k >= e then acc else sum (k + 1, acc + #widthPt (Vector.sub (tv, k)))
        in sum (lo, 0.0) end

      fun buildLine (startIdx : int, accLines : token list list) : token list list =
        let
          fun skipLead k =
            if k < n andalso startIdx > 0 andalso #isSpace (Vector.sub (tv, k)) then skipLead (k + 1)
            else k
          val lo = skipLead startIdx
        in
          if lo >= n then List.rev accLines
          else
            let
              fun scan (k, lastFitBreak) =
                if k > n then
                  let val cut = if lastFitBreak > lo then lastFitBreak else n
                  in (cut, List.tabulate (cut - lo, fn d => Vector.sub (tv, lo + d))) end
                else
                  let
                    val w = lineWidth (lo, k)
                    val canBreak = (k = n) orelse #breakAfter (Vector.sub (tv, k - 1))
                  in
                    if w <= maxW + 1.0e~6 then
                      scan (k + 1, if canBreak then k else lastFitBreak)
                    else if lastFitBreak > lo then
                      (lastFitBreak, List.tabulate (lastFitBreak - lo, fn d => Vector.sub (tv, lo + d)))
                    else if canBreak then
                      (k, List.tabulate (k - lo, fn d => Vector.sub (tv, lo + d)))
                    else
                      scan (k + 1, lastFitBreak)
                  end
              val (nextIdx, rawLine) = scan (lo + 1, lo)
            in
              buildLine (nextIdx, stripTrailingSpaces rawLine :: accLines)
            end
        end
    in
      if n = 0 then [[]]
      else buildLine (0, [])
    end

  (* ---- Knuth-Plass (1981) Minimum-Demerits Dynamic Programming Breaker ---- *)

  fun breakKnuthPlass (toks : token list, maxW : real, alignment : align) : token list list =
    let
      val tv = Vector.fromList toks
      val n = Vector.length tv
    in
      if n = 0 then [[]]
      else
        let
          (* Collect candidate breakpoint indices: 0, all k where token[k-1].breakAfter, and n *)
          val bps : int vector =
            let
              fun collect (k, acc) =
                if k >= n then Vector.fromList (List.rev (n :: acc))
                else if #breakAfter (Vector.sub (tv, k - 1)) then collect (k + 1, k :: acc)
                else collect (k + 1, acc)
            in collect (1, [0]) end
          val m = Vector.length bps

          (* Prefix sums of width, stretch, shrink for O(1) line metric queries *)
          val prefW = Array.array (n + 1, 0.0)
          val prefSt = Array.array (n + 1, 0.0)
          val prefSh = Array.array (n + 1, 0.0)
          fun buildPref i =
            if i >= n then ()
            else
              let val t = Vector.sub (tv, i)
              in
                Array.update (prefW, i + 1, Array.sub (prefW, i) + #widthPt t);
                Array.update (prefSt, i + 1, Array.sub (prefSt, i) + #stretchPt t);
                Array.update (prefSh, i + 1, Array.sub (prefSh, i) + #shrinkPt t);
                buildPref (i + 1)
              end
          val () = buildPref 0

          fun trimBounds (lo0 : int, hi0 : int) : int * int =
            let
              fun skipL k =
                if lo0 > 0 andalso k < hi0 andalso #isSpace (Vector.sub (tv, k)) then skipL (k + 1)
                else k
              val lo = skipL lo0
              fun skipR k =
                if k > lo andalso #isSpace (Vector.sub (tv, k - 1)) then skipR (k - 1)
                else k
              val hi = skipR hi0
            in (lo, hi) end

          val isJustified = (alignment = AlignJustify)
          (* Ragged-right finite stretch (TeX rightskip) enables balanced ragged lines *)
          val raggedStretch = if isJustified then 0.0 else maxW * 0.14

          (* Compute (demerits, fitnessClass) for breaking from bp[i] to bp[j] *)
          fun lineCost (bi : int, bj : int, isLastLine : bool) : real * int =
            let
              val (lo, hi) = trimBounds (Vector.sub (bps, bi), Vector.sub (bps, bj))
              val w = Array.sub (prefW, hi) - Array.sub (prefW, lo)
              val st = (Array.sub (prefSt, hi) - Array.sub (prefSt, lo)) + raggedStretch
              val sh = if isJustified then Array.sub (prefSh, hi) - Array.sub (prefSh, lo) else 0.0
              val diff = maxW - w
            in
              if w > maxW + 1.0e~6 then
                if sh > 1.0e~6 andalso (~diff) <= sh then
                  let
                    val r = diff / sh (* negative in [-1, 0) *)
                    val b = 100.0 * Real.abs (r * r * r)
                    val fc = if r < ~0.5 then 0 else 1
                  in ((1.0 + b) * (1.0 + b), fc) end
                else
                  (* Overfull line emergency cost *)
                  let val over = w - maxW
                  in (1.0e9 + over * over * 1000.0, 0) end
              else if isLastLine then
                (* Mild orphan avoidance on last line while allowing natural shorter endings *)
                let
                  val fillRatio = if maxW > 1.0e~6 then w / maxW else 1.0
                  val shortPen = if fillRatio < 0.25 andalso bi > 0 then 180.0 * (0.25 - fillRatio) else 0.0
                in ((1.0 + shortPen) * (1.0 + shortPen), 1) end
              else
                let
                  val effSt = Real.max (st, maxW * 0.08)
                  val r = diff / effSt
                  val b = Real.min (10000.0, 100.0 * r * r * r)
                  val fc =
                    if r < ~0.5 then 0
                    else if r <= 0.5 then 1
                    else if r <= 1.0 then 2
                    else 3
                in
                  ((1.0 + b) * (1.0 + b), fc)
                end
            end

          (* DP over (bpIndex, fitnessClass 0..3) *)
          val inf = 1.0e30
          val dpCost = Array.array (m * 4, inf)
          val dpPrev = Array.array (m * 4, ~1)
          val () = Array.update (dpCost, 1, 0.0) (* start at bp 0, normal fitness 1 *)

          fun runDp j =
            if j >= m then ()
            else
              let
                val isLast = (j = m - 1)
                fun tryPrev i =
                  if i >= j then ()
                  else
                    let
                      val (lo, hi) = trimBounds (Vector.sub (bps, i), Vector.sub (bps, j))
                      val w = Array.sub (prefW, hi) - Array.sub (prefW, lo)
                    in
                      (* Prune huge overfull spans except single-step fallback *)
                      if w <= maxW * 1.5 orelse j = i + 1 then
                        let
                          val (lc, fc) = lineCost (i, j, isLast)
                          fun checkPrevFc pfc =
                            if pfc >= 4 then ()
                            else
                              let val prevC = Array.sub (dpCost, i * 4 + pfc)
                              in
                                if prevC < inf * 0.5 then
                                  let
                                    val adjPen = if Int.abs (pfc - fc) > 1 then 3000.0 else 0.0
                                    val cand = prevC + lc + adjPen
                                    val slot = j * 4 + fc
                                  in
                                    if cand < Array.sub (dpCost, slot) then
                                      (Array.update (dpCost, slot, cand);
                                       Array.update (dpPrev, slot, i * 4 + pfc))
                                    else ()
                                  end
                                else ();
                                checkPrevFc (pfc + 1)
                              end
                        in checkPrevFc 0 end
                      else ();
                      tryPrev (i + 1)
                    end
              in
                tryPrev 0;
                runDp (j + 1)
              end
          val () = runDp 1

          (* Backtrack optimal breakpoint sequence *)
          fun bestEndSlot (fc, bestSlot, bestVal) =
            if fc >= 4 then bestSlot
            else
              let val v = Array.sub (dpCost, (m - 1) * 4 + fc)
              in
                if v < bestVal then bestEndSlot (fc + 1, (m - 1) * 4 + fc, v)
                else bestEndSlot (fc + 1, bestSlot, bestVal)
              end
          val endSlot = bestEndSlot (0, (m - 1) * 4 + 1, inf)

          fun backtrack (slot, accBps) =
            let
              val bpIdx = slot div 4
              val prevSlot = Array.sub (dpPrev, slot)
            in
              if bpIdx <= 0 orelse prevSlot < 0 then 0 :: accBps
              else backtrack (prevSlot, bpIdx :: accBps)
            end
          val chosenBps = backtrack (endSlot, [])

          fun materialize ([], acc) = List.rev acc
            | materialize ([_], acc) = List.rev acc
            | materialize (bi :: (rest as (bj :: _)), acc) =
                let
                  val (lo, hi) = trimBounds (Vector.sub (bps, bi), Vector.sub (bps, bj))
                  val lineToks = List.tabulate (hi - lo, fn d => Vector.sub (tv, lo + d))
                in
                  materialize (rest, lineToks :: acc)
                end
        in
          materialize (chosenBps, [])
        end
    end

  (* ---- Visual UAX #9 L2 Reordering of Tokens on a Line ---- *)

  fun reorderTokensVisual (toks : token list) : token list =
    case toks of
      [] => []
    | [_] => toks
    | _ =>
        let
          val arr = Array.fromList toks
          val n = Array.length arr
          val maxLvl = Array.foldl (fn (t : token, m) => Int.max (#bidiLevel t, m)) 0 arr
          val minOdd = Array.foldl (fn (t : token, m) =>
            if #bidiLevel t mod 2 = 1 then Int.min (#bidiLevel t, m) else m) (maxLvl + 1) arr
          fun revRange (lo, hi) =
            if lo >= hi then ()
            else
              let val a = Array.sub (arr, lo)
                  val b = Array.sub (arr, hi)
              in Array.update (arr, lo, b); Array.update (arr, hi, a); revRange (lo + 1, hi - 1) end
          fun pass lvl =
            if lvl < minOdd then ()
            else
              let
                fun scan i =
                  if i >= n then ()
                  else if #bidiLevel (Array.sub (arr, i)) >= lvl then
                    let
                      fun findEnd j =
                        if j < n andalso #bidiLevel (Array.sub (arr, j)) >= lvl then findEnd (j + 1)
                        else j
                      val e = findEnd (i + 1)
                    in revRange (i, e - 1); scan e end
                  else scan (i + 1)
              in scan 0; pass (lvl - 1) end
          val () = if minOdd <= maxLvl then pass maxLvl else ()
        in
          List.tabulate (n, fn i => Array.sub (arr, i))
        end

  (* ---- Assemble Lines & Stack Paragraph ---- *)

  fun assembleParagraph {
    maxWidthPt : real option,
    lineHeightFactor : real,
    wrap : wrap_mode,
    align : align,
    defaultAsc : real,
    defaultDesc : real,
    defaultSizePt : real
  } (allTokens : token list) : paragraph =
    let
      val hardParas = splitHardParagraphs allTokens
      (* Break each hard paragraph into (tokens, isLastLineOfHardPara) *)
      val brokenLines : (token list * bool) list =
        List.concat (List.map (fn pToks =>
          let
            val rawLines =
              case (wrap, maxWidthPt) of
                (NoWrap, _) => [stripTrailingSpaces pToks]
              | (_, NONE) => [stripTrailingSpaces pToks]
              | (GreedyWrap, SOME mw) => breakGreedy (pToks, Real.max (1.0, mw))
              | (KnuthPlassOptimal, SOME mw) => breakKnuthPlass (pToks, Real.max (1.0, mw), align)
            val cnt = List.length rawLines
          in
            List.tabulate (cnt, fn i => (List.nth (rawLines, i), i = cnt - 1))
          end) hardParas)

      (* Measure natural widths first so AlignCenter/AlignRight work even when maxWidthPt = NONE *)
      val naturalWidths =
        List.map (fn (ts, _) => List.foldl (fn (t : token, s) => s + #widthPt t) 0.0 ts) brokenLines
      val maxNatW = List.foldl Real.max 0.0 naturalWidths
      val targetMeasure = case maxWidthPt of SOME mw => mw | NONE => maxNatW

      (* Build each line's positioned glyphs and rules on its shared y = 0 baseline *)
      fun buildLine ((toks, isLast), natW) : {glyphs : positioned_glyph list, rules : rule_box list,
                                              widthPt : real, ascentPt : real, descentPt : real} =
        let
          val visToks = reorderTokensVisual toks
          val spaceCount = List.length (List.filter (fn t : token => #isSpace t) visToks)
          val extraPerSpace =
            if align = AlignJustify andalso (not isLast) andalso spaceCount > 0
               andalso Real.abs (targetMeasure - natW) > 1.0e~6
            then (targetMeasure - natW) / Real.fromInt spaceCount
            else 0.0
          val lineW = natW + extraPerSpace * Real.fromInt spaceCount
          val startX =
            case align of
              AlignLeft => 0.0
            | AlignJustify => 0.0
            | AlignCenter => Real.max (0.0, (targetMeasure - lineW) * 0.5)
            | AlignRight => Real.max (0.0, targetMeasure - lineW)

          fun place ([], _, asc, desc, gsAcc, rsAcc) =
                {
                  glyphs = List.rev gsAcc,
                  rules = List.rev rsAcc,
                  widthPt = lineW,
                  ascentPt = asc,
                  descentPt = desc
                }
            | place (t :: rest, curX, asc, desc, gsAcc, rsAcc) =
                let
                  val movedGs = List.map (shiftGlyph curX) (#glyphs t)
                  val movedRs = List.map (shiftRule curX) (#rules t)
                  val adv = #widthPt t + (if #isSpace t then extraPerSpace else 0.0)
                in
                  place (rest, curX + adv,
                         Real.max (asc, #ascentPt t),
                         Real.max (desc, #descentPt t),
                         List.revAppend (movedGs, gsAcc),
                         List.revAppend (movedRs, rsAcc))
                end
        in
          place (visToks, startX, defaultAsc, defaultDesc, [], [])
        end

      val builtLines = ListPair.map buildLine (brokenLines, naturalWidths)
      val minLineAdvance = defaultSizePt * lineHeightFactor

      fun stackLines ([], _, _, acc) = List.rev acc
        | stackLines (bl :: rest, prevBaseOpt, prevDesc, acc) =
            let
              val baseY =
                case prevBaseOpt of
                  NONE => #ascentPt bl
                | SOME pb =>
                    pb + Real.max (minLineAdvance, (prevDesc + #ascentPt bl) * Real.max (1.0, lineHeightFactor))
              val ln : line = {
                glyphs = #glyphs bl,
                rules = #rules bl,
                widthPt = #widthPt bl,
                ascentPt = #ascentPt bl,
                descentPt = #descentPt bl,
                baselineYPt = baseY
              }
            in
              stackLines (rest, SOME baseY, #descentPt bl, ln :: acc)
            end

      val finalLines = stackLines (builtLines, NONE, 0.0, [])
      val totalW = List.foldl (fn (l : line, m) => Real.max (m, #widthPt l)) 0.0 finalLines
      val (firstBase, totalH) =
        case finalLines of
          [] => (0.0, 0.0)
        | first :: _ =>
            let
              fun lastOf [x] = x
                | lastOf (_ :: r) = lastOf r
                | lastOf [] = first
              val last = lastOf finalLines
            in (#baselineYPt first, #baselineYPt last + #descentPt last) end
    in
      {
        lines = finalLines,
        widthPt = totalW,
        heightPt = totalH,
        firstBaselineYPt = firstBase
      }
    end

  (* ---- Public Entry Points ---- *)

  fun layoutParagraph (opts : paragraph_options) (text : string) : paragraph =
    let
      val f = FontBook.resolveOptical (#book opts, #prose (#typeface opts), #sizePt opts)
      val (defAsc, defDesc) = fontLineMetrics (f, #sizePt opts)
      val toks = tokenizeTextSpan (#book opts, #baseDir opts, #tabularNums opts, {
        text = text,
        query = #prose (#typeface opts),
        sizePt = #sizePt opts,
        features = []
      })
    in
      assembleParagraph {
        maxWidthPt = #maxWidthPt opts,
        lineHeightFactor = #lineHeightFactor opts,
        wrap = #wrap opts,
        align = #align opts,
        defaultAsc = defAsc,
        defaultDesc = defDesc,
        defaultSizePt = #sizePt opts
      } toks
    end

  (* Split prose on unescaped $...$ and $$...$$ honoring \$ escape *)
  datatype mixed_seg = SegProse of string | SegMath of string * FontMath.math_style

  fun splitMixedMath (s : string) : mixed_seg list =
    let
      val n = String.size s
      fun flushProse (charsRev, acc) =
        if List.null charsRev then acc
        else SegProse (String.concat (List.rev charsRev)) :: acc

      (* Search for matching closing $ (or $$ when isDisp) skipping \$ *)
      fun findClose (j : int, isDisp : bool) : int option =
        if j >= n then NONE
        else if String.sub (s, j) = #"\\" andalso j + 1 < n then
          findClose (j + 2, isDisp)
        else if String.sub (s, j) = #"$" then
          if isDisp then
            if j + 1 < n andalso String.sub (s, j + 1) = #"$" then SOME j
            else findClose (j + 1, true)
          else SOME j
        else findClose (j + 1, isDisp)

      fun scan (i : int, proseAcc : string list, outAcc : mixed_seg list) : mixed_seg list =
        if i >= n then List.rev (flushProse (proseAcc, outAcc))
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" andalso i + 1 < n andalso String.sub (s, i + 1) = #"$" then
              scan (i + 2, "$" :: proseAcc, outAcc)
            else if c = #"$" then
              let
                val isDisp = (i + 1 < n andalso String.sub (s, i + 1) = #"$")
                val bodyStart = if isDisp then i + 2 else i + 1
              in
                case findClose (bodyStart, isDisp) of
                  NONE =>
                    (* Unmatched literal dollar: keep as prose *)
                    scan (i + 1, "$" :: proseAcc, outAcc)
                | SOME closePos =>
                    let
                      val latex = String.substring (s, bodyStart, closePos - bodyStart)
                      val nextPos = if isDisp then closePos + 2 else closePos + 1
                      val style = if isDisp then FontMath.DisplayStyle else FontMath.TextStyle
                      val out1 = flushProse (proseAcc, outAcc)
                    in
                      if String.size latex = 0 then scan (nextPos, [], out1)
                      else scan (nextPos, [], SegMath (latex, style) :: out1)
                    end
              end
            else
              let val (cp, len) = Utf8.next (s, i)
              in scan (i + len, Utf8.encode cp :: proseAcc, outAcc) end
          end
    in
      scan (0, [], [])
    end

  fun layoutMixedMath (opts : paragraph_options) (text : string) : paragraph =
    let
      val f = FontBook.resolveOptical (#book opts, #prose (#typeface opts), #sizePt opts)
      val (defAsc, defDesc) = fontLineMetrics (f, #sizePt opts)
      val segs = splitMixedMath text
      val baseLvl = case #baseDir opts of FontBidi.DirRtl => 1 | _ => 0

      fun segToTokens (SegProse s) =
            tokenizeTextSpan (#book opts, #baseDir opts, #tabularNums opts, {
              text = s,
              query = #prose (#typeface opts),
              sizePt = #sizePt opts,
              features = []
            })
        | segToTokens (SegMath (latex, st)) =
            (let
               val box = FontMath.typeset (#book opts, {
                 typeface = #typeface opts,
                 sizePt = #sizePt opts,
                 style = st
               }) latex
             in
               [mathBoxToToken (box, baseLvl)]
             end
             handle FontMath.MathParseError _ =>
               tokenizeTextSpan (#book opts, #baseDir opts, #tabularNums opts, {
                 text = "$" ^ latex ^ "$",
                 query = #prose (#typeface opts),
                 sizePt = #sizePt opts,
                 features = []
               }))

      val allToks = List.concat (List.map segToTokens segs)
    in
      assembleParagraph {
        maxWidthPt = #maxWidthPt opts,
        lineHeightFactor = #lineHeightFactor opts,
        wrap = #wrap opts,
        align = #align opts,
        defaultAsc = defAsc,
        defaultDesc = defDesc,
        defaultSizePt = #sizePt opts
      } allToks
    end

  fun layoutRich (cfg : {
    book : FontBook.t,
    maxWidthPt : real option,
    lineHeightFactor : real,
    baseDir : FontBidi.base_dir,
    wrap : wrap_mode,
    align : align
  }) (spans : inline list) : paragraph =
    let
      val baseLvl = case #baseDir cfg of FontBidi.DirRtl => 1 | _ => 0
      val refSizePt =
        case spans of
          TextSpan {sizePt, ...} :: _ => sizePt
        | InlineMath {sizePt, ...} :: _ => sizePt
        | [] => 12.0
      val refQuery =
        case List.find (fn TextSpan _ => true | _ => false) spans of
          SOME (TextSpan {query, ...}) => query
        | _ => FontBook.defaultQuery
      val refPair : FontBook.typeface_pair = {
        prose = refQuery,
        mathFamily = "Latin Modern Math",
        scaleMathToExHeight = true
      }
      val refFont = FontBook.resolveOptical (#book cfg, refQuery, refSizePt)
      val (defAsc, defDesc) = fontLineMetrics (refFont, refSizePt)

      fun spanToTokens (TextSpan sp) =
            tokenizeTextSpan (#book cfg, #baseDir cfg, true, sp)
        | spanToTokens (InlineMath {latex, sizePt, style}) =
            let
              val box = FontMath.typeset (#book cfg, {
                typeface = refPair,
                sizePt = sizePt,
                style = style
              }) latex
            in
              [mathBoxToToken (box, baseLvl)]
            end

      val allToks = List.concat (List.map spanToTokens spans)
    in
      assembleParagraph {
        maxWidthPt = #maxWidthPt cfg,
        lineHeightFactor = #lineHeightFactor cfg,
        wrap = #wrap cfg,
        align = #align cfg,
        defaultAsc = defAsc,
        defaultDesc = defDesc,
        defaultSizePt = refSizePt
      } allToks
    end
end
