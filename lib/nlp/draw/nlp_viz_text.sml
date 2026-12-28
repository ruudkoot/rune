(* Text-level linguistic visualizations: multi-line NER/POS entity highlight
   strips, subword token boundary and ID strips, BPE merge dendrograms, and
   classification confusion matrix heatmaps.

   Implements: NLP_VIZ_TEXT *)
structure NlpVizText :> NLP_VIZ_TEXT =
struct
  structure G = Geom2d
  structure DP = DrawPath
  structure T = NlpVizTheme

  type highlight_config = {
    book : FontBook.t,
    theme : T.t,
    maxWidthPt : real,
    fontSizePt : real,
    showPos : bool,
    showEntityLabels : bool,
    title : string option
  }

  type subword_config = {
    book : FontBook.t,
    theme : T.t,
    maxWidthPt : real,
    fontSizePt : real,
    showIds : bool,
    showOffsets : bool,
    title : string option
  }

  type bpe_merge_step = {
    left : string,
    right : string,
    merged : string,
    rank : int
  }

  type bpe_tree_config = {
    book : FontBook.t,
    theme : T.t,
    widthPt : real option,
    title : string option
  }

  type confusion_config = {
    book : FontBook.t,
    theme : T.t,
    sizePt : real,
    normalize : bool,
    annotate : bool,
    title : string option
  }

  fun defaultHighlightConfig (book : FontBook.t) : highlight_config = {
    book = book,
    theme = T.light,
    maxWidthPt = 480.0,
    fontSizePt = 10.0,
    showPos = true,
    showEntityLabels = true,
    title = NONE
  }

  fun defaultSubwordConfig (book : FontBook.t) : subword_config = {
    book = book,
    theme = T.light,
    maxWidthPt = 480.0,
    fontSizePt = 9.5,
    showIds = true,
    showOffsets = false,
    title = NONE
  }

  fun defaultBpeTreeConfig (book : FontBook.t) : bpe_tree_config = {
    book = book,
    theme = T.light,
    widthPt = NONE,
    title = NONE
  }

  fun defaultConfusionConfig (book : FontBook.t) : confusion_config = {
    book = book,
    theme = T.light,
    sizePt = 220.0,
    normalize = true,
    annotate = true,
    title = NONE
  }

  (* ---- Shared layout helpers ---- *)

  fun withBold (base : VizTheme.t, bold : bool) : VizTheme.t =
    if not bold then base
    else
      let
        val tp = #typeface base
        val prose = #prose tp
      in
        {
          name = #name base,
          background = #background base,
          surface = #surface base,
          foreground = #foreground base,
          mutedForeground = #mutedForeground base,
          borderColor = #borderColor base,
          typeface = {
            prose = {
              families = #families prose,
              weight = 700,
              slant = #slant prose,
              stretch = #stretch prose,
              monospace = #monospace prose
            },
            mathFamily = #mathFamily tp,
            scaleMathToExHeight = #scaleMathToExHeight tp
          },
          titleSizePt = #titleSizePt base,
          subtitleSizePt = #subtitleSizePt base,
          labelSizePt = #labelSizePt base,
          smallSizePt = #smallSizePt base,
          palette = #palette base,
          colormap = #colormap base,
          divergingColormap = #divergingColormap base
        }
      end

  fun layoutLabel (book : FontBook.t, base : VizTheme.t, sizePt : real,
                   bold : bool, align : FontLayout.align, s : string) : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = withBold (base, bold),
      sizePt = sizePt,
      maxWidthPt = NONE,
      align = align,
      tabularNums = true
    } s

  fun drawPill (box : G.box, r : real, fillCol : Color.t,
                strokeOpt : (Color.t * real) option) : Draw.node =
    let val contours = DP.roundedRect (box, r, r)
    in
      case strokeOpt of
        NONE => Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid fillCol}
      | SOME (scol, sw) =>
          Draw.FillAndStroke {
            contours = contours,
            rule = Draw.NonZero,
            fill = Draw.Solid fillCol,
            style = {widthPt = sw, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
            stroke = Draw.Solid scol
          }
    end

  fun fmtReal (dec : int, r : real) : string =
    if not (Real.isFinite r) then "n/a"
    else
      let
        val raw = Real.fmt (StringCvt.FIX (SOME dec)) r
      in
        CharVector.map (fn #"~" => #"-" | c => c) raw
      end

  fun safeFiniteMin (v : real, lo : real, fallback : real) : real =
    if Real.isFinite v then Real.max (lo, v) else fallback

  fun safeOptWidth (reqOpt : real option, fallback : real, minW : real) : real =
    case reqOpt of
      SOME req => if Real.isFinite req andalso req > 0.0 then Real.max (minW, req) else fallback
    | NONE => fallback

  fun mergeSort leq xs =
    let
      fun splitAt (0, ys, acc) = (List.rev acc, ys)
        | splitAt (_, [], acc) = (List.rev acc, [])
        | splitAt (k, y :: ys, acc) = splitAt (k - 1, ys, y :: acc)
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs', [], acc) = List.revAppend (acc, xs')
        | merge (x :: xs', y :: ys', acc) =
            if leq (x, y) then merge (xs', y :: ys', x :: acc)
            else merge (x :: xs', ys', y :: acc)
      fun sort (ys, n) =
        if n <= 1 then ys
        else
          let
            val mid = n div 2
            val (l, r) = splitAt (mid, ys, [])
          in
            merge (sort (l, mid), sort (r, n - mid), [])
          end
    in
      sort (xs, List.length xs)
    end

  (* ---- 1. NER & UPOS highlight strip ---- *)

  datatype strip_item =
      PlainToken of {form : string, upos : string option}
    | EntitySpan of {label : string, text : string, uposSummary : string option}

  fun entitiesToDraw (cfg : highlight_config) (doc : NlpDoc.t) : Draw.scene =
    let
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val bg = #background base
      val fg = #foreground base
      val muted = #mutedForeground base
      val padX = 18.0
      val padY = 14.0
      val maxW = safeFiniteMin (#maxWidthPt cfg, 180.0, 480.0)
      val availW = maxW - 2.0 * padX
      val titleH = case #title cfg of SOME _ => 24.0 | NONE => 0.0
      val fontSize = safeFiniteMin (#fontSizePt cfg, 6.5, 10.0)
      val posSize = Real.max (5.8, fontSize * 0.68)
      val badgeSize = Real.max (6.0, fontSize * 0.72)

      val toks = NlpDoc.tokens doc
      val nToks = Vector.length toks
      val ents = NlpDoc.entities doc

      (* Build ordered strip items merging entity token intervals in O(N + E log E) *)
      val items : strip_item list =
        if nToks = 0 then
          let val raw = NlpDoc.text doc
          in if raw = "" then [] else [PlainToken {form = raw, upos = NONE}] end
        else
          let
            val validEnts =
              let
                fun collect (k, acc) =
                  if k >= Vector.length ents then List.rev acc
                  else
                    let
                      val e = Vector.sub (ents, k)
                      val s = #startToken e
                      val eEnd = Int.min (nToks, #endToken e)
                    in
                      if s >= 0 andalso s < nToks andalso eEnd > s then
                        collect (k + 1, (s, eEnd, #label e) :: acc)
                      else
                        collect (k + 1, acc)
                    end
              in
                collect (0, [])
              end
            (* Sort by start ascending, then longer span first so outer nested spans win *)
            val sortedEnts =
              mergeSort (fn ((s1, e1, _), (s2, e2, _)) =>
                s1 < s2 orelse (s1 = s2 andalso e1 >= e2)) validEnts

            fun build (i, remEnts, acc) =
              if i >= nToks then List.rev acc
              else
                let
                  fun skipPast [] = []
                    | skipPast (es as ((s, _, _) :: rest)) =
                        if s < i then skipPast rest else es
                  val rem' = skipPast remEnts
                in
                  case rem' of
                    (s, eEnd, lbl) :: rest =>
                      if s = i then
                        let
                          fun joinTokens (j, parts, posParts) =
                            if j >= eEnd then (List.rev parts, List.rev posParts)
                            else
                              let
                                val t = Vector.sub (toks, j)
                                val p = case #upos t of SOME u => u :: posParts | NONE => posParts
                              in
                                joinTokens (j + 1, #form t :: parts, p)
                              end
                          val (fParts, pParts) = joinTokens (i, [], [])
                          val spanTxt = String.concatWith " " fParts
                          val uposSum =
                            if List.null pParts then NONE
                            else SOME (String.concatWith "+" pParts)
                          val item = EntitySpan {label = lbl, text = spanTxt, uposSummary = uposSum}
                        in
                          build (eEnd, rest, item :: acc)
                        end
                      else
                        let val t = Vector.sub (toks, i)
                        in build (i + 1, rem', PlainToken {form = #form t, upos = #upos t} :: acc) end
                  | [] =>
                      let val t = Vector.sub (toks, i)
                      in build (i + 1, [], PlainToken {form = #form t, upos = #upos t} :: acc) end
                end
          in
            build (0, sortedEnts, [])
          end

      (* Measure each strip item *)
      type measured_item = {
        item : strip_item,
        widthPt : real,
        heightPt : real,
        mainP : FontLayout.paragraph,
        badgePOpt : (string * FontLayout.paragraph) option,
        posPOpt : (string * FontLayout.paragraph) option
      }

      val measured = List.map (fn it =>
        case it of
          PlainToken {form, upos} =>
            let
              val mainP = layoutLabel (book, base, fontSize, false, FontLayout.AlignLeft, form)
              val posPOpt =
                if #showPos cfg then
                  case upos of
                    SOME u => SOME (u, layoutLabel (book, base, posSize, true, FontLayout.AlignCenter, u))
                  | NONE => NONE
                else NONE
              val posW = case posPOpt of SOME (_, pp) => #widthPt pp + 8.0 | NONE => 0.0
              val itemW = Real.max (#widthPt mainP + 8.0, posW)
              val itemH = #heightPt mainP + 6.0 + (if isSome posPOpt then posSize * 1.3 + 5.0 else 0.0)
            in
              {item = it, widthPt = itemW, heightPt = itemH, mainP = mainP, badgePOpt = NONE, posPOpt = posPOpt}
            end
        | EntitySpan {label, text, uposSummary} =>
            let
              val mainP = layoutLabel (book, base, fontSize, true, FontLayout.AlignLeft, text)
              val badgePOpt =
                if #showEntityLabels cfg then
                  SOME (label, layoutLabel (book, base, badgeSize, true, FontLayout.AlignCenter, label))
                else NONE
              val posPOpt =
                if #showPos cfg then
                  case uposSummary of
                    SOME u => SOME (u, layoutLabel (book, base, posSize, true, FontLayout.AlignCenter, u))
                  | NONE => NONE
                else NONE
              val badgeW = case badgePOpt of SOME (_, bp) => #widthPt bp + 14.0 | NONE => 0.0
              val topW = #widthPt mainP + 14.0 + badgeW
              val posW = case posPOpt of SOME (_, pp) => #widthPt pp + 8.0 | NONE => 0.0
              val itemW = Real.max (topW, posW)
              val itemH = #heightPt mainP + 8.0 + (if isSome posPOpt then posSize * 1.3 + 6.0 else 0.0)
            in
              {item = it, widthPt = itemW, heightPt = itemH, mainP = mainP, badgePOpt = badgePOpt, posPOpt = posPOpt}
            end) items

      (* Greedy line wrapping *)
      val gapX = 6.0
      val rowGap = 10.0

      fun wrapRows ([], curRow, curW, rows) =
            let val rows' = if List.null curRow then rows else List.rev curRow :: rows
            in List.rev rows' end
        | wrapRows (m :: rest, curRow, curW, rows) =
            let val mw = #widthPt m
            in
              if not (List.null curRow) andalso curW + gapX + mw > availW then
                wrapRows (rest, [m], mw, List.rev curRow :: rows)
              else
                let val nextW = if List.null curRow then mw else curW + gapX + mw
                in wrapRows (rest, m :: curRow, nextW, rows) end
            end

      val rows = wrapRows (measured, [], 0.0, [])
      val totalRows = List.length rows

      val (renderedNodes, totalH) =
        if totalRows = 0 then
          let
            val p = layoutLabel (book, base, fontSize, false, FontLayout.AlignCenter, "(empty document)")
            val n = Draw.Paragraph {origin = G.pt (0.5 * (maxW - #widthPt p), padY + titleH + 10.0), paragraph = p, paint = Draw.Solid muted}
          in
            ([n], padY + titleH + 34.0 + padY)
          end
        else
          let
            fun renderRows ([], y, acc) = (List.rev acc, y)
              | renderRows (row :: rest, y, acc) =
                  let
                    val rowH = List.foldl (fn (m : measured_item, mx) => Real.max (mx, #heightPt m)) 20.0 row
                    fun renderItems ([], _, iAcc) = List.rev iAcc
                      | renderItems ((m : measured_item) :: ms, x, iAcc) =
                          let
                            val itemNodes =
                              case #item m of
                                PlainToken _ =>
                                  let
                                    val mw = #widthPt m
                                    val mainP = #mainP m
                                    val topH = #heightPt mainP + 6.0
                                    val txtN = Draw.Paragraph {
                                      origin = G.pt (x + 4.0, y + 3.0),
                                      paragraph = mainP,
                                      paint = Draw.Solid fg
                                    }
                                    val posNs =
                                      case #posPOpt m of
                                        NONE => []
                                      | SOME (posStr, pp) =>
                                          let
                                            val col = T.uposColor th posStr
                                            val pw = #widthPt pp + 6.0
                                            val ph = #heightPt pp + 2.0
                                            val px = x + 0.5 * (mw - pw)
                                            val py = y + topH + 1.0
                                            val pill = drawPill ({minX = px, minY = py, maxX = px + pw, maxY = py + ph}, 2.5, col, NONE)
                                            val pTxt = Draw.Paragraph {
                                              origin = G.pt (px + 3.0, py + 1.0),
                                              paragraph = pp,
                                              paint = Draw.Solid (T.contrastTextColor col)
                                            }
                                          in
                                            [pill, pTxt]
                                          end
                                  in
                                    txtN :: posNs
                                  end
                              | EntitySpan {label, ...} =>
                                  let
                                    val mw = #widthPt m
                                    val mainP = #mainP m
                                    val fillCol = T.nerColor th label
                                    val borderCol = ColorPalette.mix ColorPalette.InterpSrgb 0.35 (fillCol, fg)
                                    val txtCol = T.contrastTextColor fillCol
                                    val topH = #heightPt mainP + 8.0
                                    val pill = drawPill ({
                                      minX = x, minY = y, maxX = x + mw, maxY = y + topH
                                    }, 4.5, fillCol, SOME (borderCol, 0.8))
                                    val txtN = Draw.Paragraph {
                                      origin = G.pt (x + 6.0, y + 4.0),
                                      paragraph = mainP,
                                      paint = Draw.Solid txtCol
                                    }
                                    val badgeNs =
                                      case #badgePOpt m of
                                        NONE => []
                                      | SOME (_, bp) =>
                                          let
                                            val bw = #widthPt bp + 8.0
                                            val bh = #heightPt bp + 3.0
                                            val bx = x + mw - bw - 4.0
                                            val by = y + 0.5 * (topH - bh)
                                            val bFill = ColorPalette.mix ColorPalette.InterpSrgb 0.28 (fillCol, fg)
                                            val bPill = drawPill ({minX = bx, minY = by, maxX = bx + bw, maxY = by + bh}, 2.5, bFill, NONE)
                                            val bTxt = Draw.Paragraph {
                                              origin = G.pt (bx + 4.0, by + 1.5),
                                              paragraph = bp,
                                              paint = Draw.Solid (T.contrastTextColor bFill)
                                            }
                                          in
                                            [bPill, bTxt]
                                          end
                                    val posNs =
                                      case #posPOpt m of
                                        NONE => []
                                      | SOME (posStr, pp) =>
                                          let
                                            val firstTag =
                                              case String.tokens (fn c => c = #"+") posStr of
                                                t0 :: _ => t0
                                              | [] => posStr
                                            val pCol = T.uposColor th firstTag
                                            val pw = #widthPt pp + 6.0
                                            val ph = #heightPt pp + 2.0
                                            val px = x + 0.5 * (mw - pw)
                                            val py = y + topH + 2.0
                                            val pPill = drawPill ({minX = px, minY = py, maxX = px + pw, maxY = py + ph}, 2.5, Color.withAlpha 0.85 pCol, NONE)
                                            val pTxt = Draw.Paragraph {
                                              origin = G.pt (px + 3.0, py + 1.0),
                                              paragraph = pp,
                                              paint = Draw.Solid (T.contrastTextColor pCol)
                                            }
                                          in
                                            [pPill, pTxt]
                                          end
                                  in
                                    pill :: txtN :: (badgeNs @ posNs)
                                  end
                          in
                            renderItems (ms, x + #widthPt m + gapX, List.revAppend (itemNodes, iAcc))
                          end
                    val rowNodes = renderItems (row, padX, [])
                    val nextY = if List.null rest then y + rowH else y + rowH + rowGap
                  in
                    renderRows (rest, nextY, List.revAppend (rowNodes, acc))
                  end
            val (ns, endY) = renderRows (rows, padY + titleH, [])
          in
            (ns, endY + padY)
          end

      val titleNodes =
        case #title cfg of
          NONE => []
        | SOME t =>
            let val p = layoutLabel (book, base, #titleSizePt base, true, FontLayout.AlignLeft, t)
            in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end
    in
      {
        widthPt = maxW,
        heightPt = totalH,
        background = SOME bg,
        root = Draw.Group (titleNodes @ renderedNodes)
      }
    end

  (* ---- 2. Subword token boundary & ID strips ---- *)

  fun renderSubwordItems (cfg : subword_config)
      (items : {token : string, id : int, startByte : int, endByte : int} list) : Draw.scene =
    let
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val bg = #background base
      val fg = #foreground base
      val muted = #mutedForeground base
      val padX = 18.0
      val padY = 14.0
      val maxW = safeFiniteMin (#maxWidthPt cfg, 180.0, 480.0)
      val availW = maxW - 2.0 * padX
      val titleH = case #title cfg of SOME _ => 24.0 | NONE => 0.0
      val fontSize = safeFiniteMin (#fontSizePt cfg, 6.5, 9.5)
      val metaSize = Real.max (5.8, fontSize * 0.70)

      val measured =
        let
          fun loop ([], _, acc) = List.rev acc
            | loop (it :: rest, idx, acc) =
                let
                  val tokStr = if #token it = "" then "<eps>" else #token it
                  val tokP = layoutLabel (book, base, fontSize, true, FontLayout.AlignCenter, tokStr)
                  val idStr =
                    if #showIds cfg andalso #showOffsets cfg then
                      Int.toString (#id it) ^ " [" ^ Int.toString (#startByte it) ^ ".." ^ Int.toString (#endByte it) ^ ")"
                    else if #showIds cfg then
                      "#" ^ Int.toString (#id it)
                    else if #showOffsets cfg then
                      "[" ^ Int.toString (#startByte it) ^ ".." ^ Int.toString (#endByte it) ^ ")"
                    else ""
                  val metaPOpt =
                    if idStr <> "" then
                      SOME (layoutLabel (book, base, metaSize, false, FontLayout.AlignCenter, idStr))
                    else NONE
                  val metaW = case metaPOpt of SOME mp => #widthPt mp + 8.0 | NONE => 0.0
                  val w = Real.max (22.0, Real.max (#widthPt tokP + 12.0, metaW))
                  val h = #heightPt tokP + 8.0 + (case metaPOpt of SOME mp => #heightPt mp + 5.0 | NONE => 0.0)
                in
                  loop (rest, idx + 1, {idx = idx, widthPt = w, heightPt = h, tokP = tokP, metaPOpt = metaPOpt} :: acc)
                end
        in
          loop (items, 0, [])
        end

      val gapX = 4.0
      val rowGap = 8.0

      fun wrap ([], cur, curW, acc) =
            let val acc' = if List.null cur then acc else List.rev cur :: acc
            in List.rev acc' end
        | wrap (m :: ms, cur, curW, acc) =
            let val mw = #widthPt m
            in
              if not (List.null cur) andalso curW + gapX + mw > availW then
                wrap (ms, [m], mw, List.rev cur :: acc)
              else
                let val nw = if List.null cur then mw else curW + gapX + mw
                in wrap (ms, m :: cur, nw, acc) end
            end

      val rows = wrap (measured, [], 0.0, [])
      val (nodes, totalH) =
        if List.null rows then
          let
            val p = layoutLabel (book, base, fontSize, false, FontLayout.AlignCenter, "(no subword tokens)")
            val n = Draw.Paragraph {origin = G.pt (0.5 * (maxW - #widthPt p), padY + titleH + 10.0), paragraph = p, paint = Draw.Solid muted}
          in
            ([n], padY + titleH + 34.0 + padY)
          end
        else
          let
            fun drawRows ([], y, acc) = (List.rev acc, y)
              | drawRows (row :: rest, y, acc) =
                  let
                    val rowH = List.foldl (fn (m, mx) => Real.max (mx, #heightPt m)) 18.0 row
                    fun drawRow ([], _, rAcc) = List.rev rAcc
                      | drawRow (m :: ms, x, rAcc) =
                          let
                            val mw = #widthPt m
                            val tokP = #tokP m
                            val topH = #heightPt tokP + 8.0
                            val fillCol = T.subwordBandColor th (#idx m)
                            val borderCol = ColorPalette.mix ColorPalette.InterpSrgb 0.25 (fillCol, #tokenBorder th)
                            val pill = drawPill ({minX = x, minY = y, maxX = x + mw, maxY = y + topH}, 3.5, fillCol, SOME (borderCol, 0.7))
                            val tokN = Draw.Paragraph {
                              origin = G.pt (x + 0.5 * (mw - #widthPt tokP), y + 4.0),
                              paragraph = tokP,
                              paint = Draw.Solid (T.contrastTextColor fillCol)
                            }
                            val metaNs =
                              case #metaPOpt m of
                                NONE => []
                              | SOME mp =>
                                  [Draw.Paragraph {
                                    origin = G.pt (x + 0.5 * (mw - #widthPt mp), y + topH + 2.5),
                                    paragraph = mp,
                                    paint = Draw.Solid muted
                                  }]
                          in
                            drawRow (ms, x + mw + gapX, List.revAppend (pill :: tokN :: metaNs, rAcc))
                          end
                    val rNodes = drawRow (row, padX, [])
                    val nextY = if List.null rest then y + rowH else y + rowH + rowGap
                  in
                    drawRows (rest, nextY, List.revAppend (rNodes, acc))
                  end
            val (ns, endY) = drawRows (rows, padY + titleH, [])
          in
            (ns, endY + padY)
          end

      val titleNodes =
        case #title cfg of
          NONE => []
        | SOME t =>
            let val p = layoutLabel (book, base, #titleSizePt base, true, FontLayout.AlignLeft, t)
            in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end
    in
      {
        widthPt = maxW,
        heightPt = totalH,
        background = SOME bg,
        root = Draw.Group (titleNodes @ nodes)
      }
    end

  fun bpeSpansToDraw (cfg : subword_config) (spans : BpeTokenizer.token_span list) : Draw.scene =
    renderSubwordItems cfg (List.map (fn s => {
      token = #token s, id = #id s, startByte = #startByte s, endByte = #endByte s
    }) spans)

  fun subwordsToDraw (cfg : subword_config) (enc : Tokenizer.encoding) : Draw.scene =
    let
      val ids = Tokenizer.ids enc
      val toks = Tokenizer.tokens enc
      val offs = Tokenizer.offsets enc
      val n = Int.min (Vector.length ids, Int.min (Vector.length toks, Vector.length offs))
      val items = List.tabulate (n, fn i =>
        let
          val sp = Vector.sub (offs, i)
        in
          {
            token = Vector.sub (toks, i),
            id = Vector.sub (ids, i),
            startByte = #startByte sp,
            endByte = #endByte sp
          }
        end)
    in
      renderSubwordItems cfg items
    end

  (* ---- 3. BPE merge dendrograms ---- *)

  datatype merge_node =
      MLeaf of {label : string, labelP : FontLayout.paragraph, idx : int, xCenter : real, widthPt : real}
    | MMerge of {
        label : string,
        labelP : FontLayout.paragraph,
        rank : int,
        height : int,
        xCenter : real,
        widthPt : real,
        leftChild : merge_node,
        rightChild : merge_node
      }

  fun bpeMergeTreeToDraw (cfg : bpe_tree_config)
      ({tokens, merges} : {tokens : string list, merges : bpe_merge_step list}) : Draw.scene =
    let
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val bg = #background base
      val fg = #foreground base
      val muted = #mutedForeground base
      val padX = 20.0
      val padY = 16.0
      val titleH = case #title cfg of SOME _ => 24.0 | NONE => 0.0
      val leafSize = 9.0
      val nodeSize = 8.4
      val rankSize = 6.8
      val leafGap = 8.0
      val levelH = 38.0

      (* Build initial leaves with measured widths *)
      val leafCount = List.length tokens
    in
      if leafCount = 0 then
        let
          val w = safeOptWidth (#widthPt cfg, 320.0, 120.0)
          val h = 68.0 + titleH
          val titleNodes =
            case #title cfg of
              NONE => []
            | SOME t =>
                let val p = layoutLabel (book, base, #titleSizePt base, true, FontLayout.AlignLeft, t)
                in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end
        in
          {widthPt = w, heightPt = h, background = SOME bg, root = Draw.Group titleNodes}
        end
      else
        let
          val minNodeXRef = ref 0.0
          val maxNodeXRef = ref 0.0
          fun trackSpan (cx : real, halfW : real) : unit =
            let val lo = cx - halfW; val hi = cx + halfW
            in
              if lo < !minNodeXRef then minNodeXRef := lo else ();
              if hi > !maxNodeXRef then maxNodeXRef := hi else ()
            end

          val leavesRev =
            let
              fun mk ([], _, x, acc) = (acc, x)
                | mk (tok :: ts, i, x, acc) =
                    let
                      val p = layoutLabel (book, base, leafSize, true, FontLayout.AlignCenter, tok)
                      val lw = Real.max (24.0, #widthPt p + 10.0)
                      val cx = x + 0.5 * lw
                      val () = trackSpan (cx, 0.5 * lw)
                      val node = MLeaf {label = tok, labelP = p, idx = i, xCenter = cx, widthPt = lw}
                    in
                      mk (ts, i + 1, x + lw + leafGap, node :: acc)
                    end
            in
              mk (tokens, 0, 0.0, [])
            end
          val initialForest = List.rev (#1 leavesRev)
          val leafSpanW = Real.max (0.0, #2 leavesRev - leafGap)

          fun nodeLabel (MLeaf r) = #label r
            | nodeLabel (MMerge r) = #label r
          fun nodeX (MLeaf r) = #xCenter r
            | nodeX (MMerge r) = #xCenter r
          fun nodeHeight (MLeaf _) = 0
            | nodeHeight (MMerge r) = #height r

          fun applyMerge (step : bpe_merge_step, forest : merge_node list) : merge_node list =
            let
              fun scan ([], acc) = List.rev acc
                | scan ([a], acc) = List.rev (a :: acc)
                | scan (a :: b :: rest, acc) =
                    if nodeLabel a = #left step andalso nodeLabel b = #right step then
                      let
                        val h = Int.max (nodeHeight a, nodeHeight b) + 1
                        val cx = 0.5 * (nodeX a + nodeX b)
                        val p = layoutLabel (book, base, nodeSize, true, FontLayout.AlignCenter, #merged step)
                        val nw = Real.max (28.0, #widthPt p + 12.0)
                        val () = trackSpan (cx, 0.5 * nw)
                        val m = MMerge {
                          label = #merged step,
                          labelP = p,
                          rank = #rank step,
                          height = h,
                          xCenter = cx,
                          widthPt = nw,
                          leftChild = a,
                          rightChild = b
                        }
                      in
                        List.revAppend (acc, m :: rest)
                      end
                    else scan (b :: rest, a :: acc)
            in
              scan (forest, [])
            end

          val finalForest = List.foldl applyMerge initialForest merges
          val maxH = List.foldl (fn (nd, mx) => Int.max (mx, nodeHeight nd)) 0 finalForest

          val spanMin = Real.min (0.0, !minNodeXRef)
          val spanMax = Real.max (leafSpanW, !maxNodeXRef)
          val spanW = Real.max (80.0, spanMax - spanMin)
          val rawW = spanW + 2.0 * padX
          val w = safeOptWidth (#widthPt cfg, rawW, rawW)
          val offX = 0.5 * (w - spanW) - spanMin
          val leafY = padY + titleH + Real.fromInt maxH * levelH + 14.0
          val leafBoxH = 22.0
          val h = leafY + leafBoxH + padY

          fun yForHeight (ht : int) : real =
            leafY - Real.fromInt ht * levelH

          val titleNodes =
            case #title cfg of
              NONE => []
            | SOME t =>
                let val p = layoutLabel (book, base, #titleSizePt base, true, FontLayout.AlignLeft, t)
                in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end

          val edgesAcc : Draw.node list ref = ref []
          val nodesAcc : Draw.node list ref = ref []

          fun emit (nd : merge_node) : unit =
            case nd of
              MLeaf {labelP, idx, xCenter, widthPt, ...} =>
                let
                  val cx = offX + xCenter
                  val fillCol = T.subwordBandColor th idx
                  val borderCol = ColorPalette.mix ColorPalette.InterpSrgb 0.25 (fillCol, #tokenBorder th)
                  val box : G.box = {
                    minX = cx - 0.5 * widthPt, minY = leafY,
                    maxX = cx + 0.5 * widthPt, maxY = leafY + leafBoxH
                  }
                  val pill = drawPill (box, 3.5, fillCol, SOME (borderCol, 0.7))
                  val txtN = Draw.Paragraph {
                    origin = G.pt (cx - 0.5 * #widthPt labelP, leafY + 0.5 * (leafBoxH - #heightPt labelP)),
                    paragraph = labelP,
                    paint = Draw.Solid (T.contrastTextColor fillCol)
                  }
                in
                  nodesAcc := txtN :: pill :: (!nodesAcc)
                end
            | MMerge {labelP, rank, height, xCenter, widthPt, leftChild, rightChild, ...} =>
                let
                  val () = (emit leftChild; emit rightChild)
                  val cx = offX + xCenter
                  val ny = yForHeight height
                  val nbh = 20.0
                  val lcx = offX + nodeX leftChild
                  val rcx = offX + nodeX rightChild
                  val ly = yForHeight (nodeHeight leftChild)
                  val ry = yForHeight (nodeHeight rightChild)
                  val parentBotY = ny + nbh
                  val midY = ny + nbh + 0.5 * (Real.min (ly, ry) - parentBotY)
                  (* Orthogonal / rounded elbow dendrogram branches *)
                  val leftBranch = Draw.Stroke {
                    contours = DP.polyline (Vector.fromList [
                      G.pt (lcx, ly), G.pt (lcx, midY), G.pt (cx, midY), G.pt (cx, parentBotY)
                    ]),
                    style = {widthPt = 1.1, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                    paint = Draw.Solid (#arcStroke th)
                  }
                  val rightBranch = Draw.Stroke {
                    contours = DP.polyline (Vector.fromList [
                      G.pt (rcx, ry), G.pt (rcx, midY), G.pt (cx, midY)
                    ]),
                    style = {widthPt = 1.1, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                    paint = Draw.Solid (#arcStroke th)
                  }
                  val box : G.box = {
                    minX = cx - 0.5 * widthPt, minY = ny,
                    maxX = cx + 0.5 * widthPt, maxY = ny + nbh
                  }
                  val pill = drawPill (box, 4.0, #tokenFill th, SOME (#arcStroke th, 0.85))
                  val txtN = Draw.Paragraph {
                    origin = G.pt (cx - 0.5 * #widthPt labelP, ny + 0.5 * (nbh - #heightPt labelP)),
                    paragraph = labelP,
                    paint = Draw.Solid fg
                  }
                  val rankP = layoutLabel (book, base, rankSize, false, FontLayout.AlignCenter, "#" ^ Int.toString rank)
                  val rankN = Draw.Paragraph {
                    origin = G.pt (cx - 0.5 * #widthPt rankP, midY + 1.5),
                    paragraph = rankP,
                    paint = Draw.Solid muted
                  }
                in
                  edgesAcc := rankN :: rightBranch :: leftBranch :: (!edgesAcc);
                  nodesAcc := txtN :: pill :: (!nodesAcc)
                end

          val () = List.app emit finalForest
        in
          {
            widthPt = w,
            heightPt = h,
            background = SOME bg,
            root = Draw.Group (titleNodes @ List.rev (!edgesAcc) @ List.rev (!nodesAcc))
          }
        end
    end

  fun bpeWordMergeTreeToDraw (cfg : bpe_tree_config) (model : BpeTokenizer.bpe_model) (word : string) : Draw.scene =
    let
      val bcfg = BpeTokenizer.bpeConfig model
      val merges = #merges bcfg
      val cps = Utf8.explode word
      val nCp = List.length cps
      val initialSyms =
        let
          fun build ([], _, acc) = List.rev acc
            | build (cp :: rest, i, acc) =
                let
                  val s0 = Utf8.encode cp
                  val s1 =
                    if i > 0 then
                      case #continuingSubwordPrefix bcfg of SOME p => p ^ s0 | NONE => s0
                    else s0
                  val s2 =
                    if i = nCp - 1 then
                      case #endOfWordSuffix bcfg of SOME suf => s1 ^ suf | NONE => s1
                    else s1
                in
                  build (rest, i + 1, s2 :: acc)
                end
        in
          build (cps, 0, [])
        end
      (* Pre-sort merge rules for O(log M) rank lookup *)
      fun pairCmp ((a1 : string, b1 : string), (a2 : string, b2 : string)) : order =
        case String.compare (a1, a2) of
          EQUAL => String.compare (b1, b2)
        | ord => ord
      val mergeIndex : ((string * string) * int) vector =
        let
          fun tag ([], _, acc) = List.rev acc
            | tag (p :: rest, k, acc) = tag (rest, k + 1, (p, k) :: acc)
          val tagged = tag (merges, 0, [])
          val sorted = mergeSort (fn ((p1, r1), (p2, r2)) =>
            case pairCmp (p1, p2) of
              LESS => true
            | GREATER => false
            | EQUAL => r1 <= r2) tagged
          fun dedup ([], acc) = Vector.fromList (List.rev acc)
            | dedup ((p, r) :: rest, []) = dedup (rest, [(p, r)])
            | dedup ((p, r) :: rest, acc as ((pp, _) :: _)) =
                if pairCmp (p, pp) = EQUAL then dedup (rest, acc)
                else dedup (rest, (p, r) :: acc)
        in
          dedup (sorted, [])
        end
      fun rankOf (a : string, b : string) : int option =
        let
          fun bsearch (lo, hi) =
            if lo > hi then NONE
            else
              let
                val mid = lo + (hi - lo) div 2
                val (mp, r) = Vector.sub (mergeIndex, mid)
              in
                case pairCmp ((a, b), mp) of
                  EQUAL => SOME r
                | LESS => bsearch (lo, mid - 1)
                | GREATER => bsearch (mid + 1, hi)
              end
        in
          bsearch (0, Vector.length mergeIndex - 1)
        end
      fun stepAll (syms : string list, acc : bpe_merge_step list) : bpe_merge_step list =
        let
          fun findBest ([], best) = best
            | findBest ([_], best) = best
            | findBest (a :: (rest as b :: _), best) =
                let
                  val best' =
                    case rankOf (a, b) of
                      NONE => best
                    | SOME r =>
                        (case best of
                           NONE => SOME (r, a, b)
                         | SOME (br, _, _) => if r < br then SOME (r, a, b) else best)
                in
                  findBest (rest, best')
                end
        in
          case findBest (syms, NONE) of
            NONE => List.rev acc
          | SOME (r, a, b) =>
              let
                val merged = a ^ b
                fun applyOne ([], out) = List.rev out
                  | applyOne ([x], out) = List.rev (x :: out)
                  | applyOne (x :: y :: rest, out) =
                      if x = a andalso y = b then List.revAppend (out, merged :: rest)
                      else applyOne (y :: rest, x :: out)
                val step : bpe_merge_step = {left = a, right = b, merged = merged, rank = r}
              in
                stepAll (applyOne (syms, []), step :: acc)
              end
        end
      val steps = stepAll (initialSyms, [])
    in
      bpeMergeTreeToDraw cfg {tokens = initialSyms, merges = steps}
    end

  (* ---- 4. Confusion matrix heatmap ---- *)

  fun confusionMatrixToDraw (cfg : confusion_config) (rep : NlpEval.classification_report) : Draw.scene =
    let
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val bg = #background base
      val fg = #foreground base
      val muted = #mutedForeground base
      val labels = #labels rep
      val mat = #confusion rep
      val k = Vector.length labels
      val pad = 18.0
      val titleH = case #title cfg of SOME _ => 24.0 | NONE => 0.0
      val footerH = 22.0
      val labelSize = 8.0
      val cellTextSize = 8.2

      val rowLabelW =
        if k = 0 then 24.0
        else
          Vector.foldl (fn (lbl, mx) =>
            let val p = layoutLabel (book, base, labelSize, true, FontLayout.AlignRight, lbl)
            in Real.max (mx, #widthPt p + 8.0) end) 28.0 labels
      val topLabelH = 28.0
      val axisTitleSpace = 18.0
      val gridSide = safeFiniteMin (#sizePt cfg, 100.0, 220.0)
      val cbWidth = 14.0
      val cbSpace = 52.0
      val leftX = pad + axisTitleSpace + rowLabelW
      val topY = pad + titleH + axisTitleSpace + topLabelH
      val w = leftX + gridSide + 14.0 + cbWidth + cbSpace + pad
      val h = topY + gridSide + 14.0 + footerH + pad

      val titleNodes =
        case #title cfg of
          NONE => []
        | SOME t =>
            let val p = layoutLabel (book, base, #titleSizePt base, true, FontLayout.AlignLeft, t)
            in [Draw.Paragraph {origin = G.pt (pad, pad), paragraph = p, paint = Draw.Solid fg}] end

      fun cellCount (r : int, c : int) : int =
        if r < 0 orelse r >= Vector.length mat then 0
        else
          let val rowV = Vector.sub (mat, r)
          in if c < 0 orelse c >= Vector.length rowV then 0 else Int.max (0, Vector.sub (rowV, c)) end

      val (values, maxVal) =
        if k = 0 then (Vector.fromList [], 1.0)
        else
          let
            val rows = Vector.tabulate (k, fn r =>
              let
                fun sumRow (c, acc) =
                  if c >= k then acc
                  else sumRow (c + 1, acc + Real.fromInt (cellCount (r, c)))
                val rowSum = sumRow (0, 0.0)
              in
                Vector.tabulate (k, fn c =>
                  let val cnt = Real.fromInt (cellCount (r, c))
                  in
                    if #normalize cfg then
                      if rowSum > 0.0 then cnt / rowSum else 0.0
                    else cnt
                  end)
              end)
            val mx =
              if #normalize cfg then 1.0
              else
                Vector.foldl (fn (rv, m0) =>
                  Vector.foldl (fn (v, m1) => Real.max (m1, v)) m0 rv) 1.0 rows
          in
            (rows, if Real.isFinite mx andalso mx > 0.0 then mx else 1.0)
          end

      val cmap = ColorPalette.viridis
      val cs = VizScale.Sequential cmap
      val cellW = if k > 0 then gridSide / Real.fromInt k else gridSide

      val cellNodes =
        if k = 0 then []
        else
          List.concat (List.tabulate (k, fn r =>
            List.concat (List.tabulate (k, fn c =>
              let
                val v = Vector.sub (Vector.sub (values, r), c)
                val rawCnt = cellCount (r, c)
                val fillCol = VizScale.sampleColor (cs, (0.0, maxVal)) v
                val x0 = leftX + Real.fromInt c * cellW
                val y0 = topY + Real.fromInt r * cellW
                val rectN = Draw.FillAndStroke {
                  contours = DP.rect {minX = x0, minY = y0, maxX = x0 + cellW, maxY = y0 + cellW},
                  rule = Draw.NonZero,
                  fill = Draw.Solid fillCol,
                  style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                  stroke = Draw.Solid bg
                }
                val txtNs =
                  if #annotate cfg then
                    let
                      val s =
                        if #normalize cfg then
                          fmtReal (0, v * 100.0) ^ "%"
                        else
                          Int.toString rawCnt
                      val p = layoutLabel (book, base, cellTextSize, r = c, FontLayout.AlignCenter, s)
                      val txtCol = T.contrastTextColor fillCol
                    in
                      [Draw.Paragraph {
                        origin = G.pt (x0 + 0.5 * (cellW - #widthPt p), y0 + 0.5 * (cellW - #heightPt p)),
                        paragraph = p,
                        paint = Draw.Solid txtCol
                      }]
                    end
                  else []
              in
                rectN :: txtNs
              end))))

      val labelNodes =
        if k = 0 then []
        else
          let
            val rowLabels = List.tabulate (k, fn r =>
              let
                val lbl = Vector.sub (labels, r)
                val p = layoutLabel (book, base, labelSize, true, FontLayout.AlignRight, lbl)
                val y0 = topY + (Real.fromInt r + 0.5) * cellW - 0.5 * #heightPt p
              in
                Draw.Paragraph {origin = G.pt (leftX - #widthPt p - 6.0, y0), paragraph = p, paint = Draw.Solid fg}
              end)
            val colLabels = List.tabulate (k, fn c =>
              let
                val lbl = Vector.sub (labels, c)
                val p = layoutLabel (book, base, labelSize, true, FontLayout.AlignCenter, lbl)
                val x0 = leftX + (Real.fromInt c + 0.5) * cellW - 0.5 * #widthPt p
              in
                Draw.Paragraph {origin = G.pt (x0, topY - #heightPt p - 5.0), paragraph = p, paint = Draw.Solid fg}
              end)
            val predHdrP = layoutLabel (book, base, 8.8, true, FontLayout.AlignCenter, "Predicted Label")
            val predHdr = Draw.Paragraph {
              origin = G.pt (leftX + 0.5 * (gridSide - #widthPt predHdrP), pad + titleH + 2.0),
              paragraph = predHdrP,
              paint = Draw.Solid muted
            }
            val goldHdrP = layoutLabel (book, base, 8.8, true, FontLayout.AlignCenter, "Gold")
            val goldHdr = Draw.Paragraph {
              origin = G.pt (pad, topY + 0.5 * (gridSide - #heightPt goldHdrP)),
              paragraph = goldHdrP,
              paint = Draw.Solid muted
            }
          in
            predHdr :: goldHdr :: (rowLabels @ colLabels)
          end

      val cbN = VizLegend.buildColorbar {
        book = book,
        theme = base,
        rect = {minX = leftX + gridSide + 14.0, minY = topY, maxX = leftX + gridSide + 14.0 + cbWidth, maxY = topY + gridSide},
        fontSizePt = 7.6,
        spec = {
          colorScale = cs,
          minVal = 0.0,
          maxVal = maxVal,
          label = SOME (if #normalize cfg then "Share" else "Count"),
          orientation = VizLegend.Vertical
        }
      }

      val footerStr =
        "Accuracy: " ^ fmtReal (3, #accuracy rep)
        ^ "   |   Macro-F1: " ^ fmtReal (3, #macroF1 rep)
        ^ "   |   Kappa: " ^ fmtReal (3, #kappa rep)
      val footerP = layoutLabel (book, base, 8.0, false, FontLayout.AlignLeft, footerStr)
      val footerN = Draw.Paragraph {
        origin = G.pt (leftX, topY + gridSide + 12.0),
        paragraph = footerP,
        paint = Draw.Solid muted
      }

      val frameN = Draw.Stroke {
        contours = DP.rect {minX = leftX, minY = topY, maxX = leftX + gridSide, maxY = topY + gridSide},
        style = {widthPt = 0.8, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
        paint = Draw.Solid (#borderColor base)
      }
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME bg,
        root = Draw.Group (titleNodes @ cellNodes @ [frameN, cbN, footerN] @ labelNodes)
      }
    end
end
