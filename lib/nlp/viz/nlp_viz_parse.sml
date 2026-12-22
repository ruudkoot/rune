(* Dependency parse arc diagrams (displaCy-style), hierarchical constituency
   tree layouts, and Draw/Svg/Image/VizFigure export bridges.

   Implements: NLP_VIZ_PARSE *)
structure NlpVizParse :> NLP_VIZ_PARSE =
struct
  structure G = Geom2d
  structure DP = DrawPath
  structure T = NlpVizTheme

  type dep_config = {
    book : FontBook.t,
    theme : T.theme,
    widthPt : real option,
    showPos : bool,
    showMorph : bool,
    showLemma : bool,
    compact : bool,
    title : string option,
    sentenceIndex : int
  }

  type tree_config = {
    book : FontBook.t,
    theme : T.theme,
    widthPt : real option,
    levelGapPt : real,
    siblingGapPt : real,
    title : string option,
    showPosBadge : bool
  }

  fun defaultDepConfig (book : FontBook.t) : dep_config = {
    book = book,
    theme = T.light,
    widthPt = NONE,
    showPos = true,
    showMorph = false,
    showLemma = false,
    compact = false,
    title = NONE,
    sentenceIndex = 0
  }

  fun defaultTreeConfig (book : FontBook.t) : tree_config = {
    book = book,
    theme = T.light,
    widthPt = NONE,
    levelGapPt = 44.0,
    siblingGapPt = 14.0,
    title = NONE,
    showPosBadge = true
  }

  (* ---- Typography helpers ---- *)

  fun layoutText (book : FontBook.t, tp : FontBook.typeface_pair, sizePt : real,
                  bold : bool, align : FontLayout.align, s : string) : FontLayout.paragraph =
    let
      val prose = #prose tp
      val tp' : FontBook.typeface_pair = {
        prose = {
          families = #families prose,
          weight = if bold then 700 else #weight prose,
          slant = #slant prose,
          stretch = #stretch prose,
          monospace = #monospace prose
        },
        mathFamily = #mathFamily tp,
        scaleMathToExHeight = #scaleMathToExHeight tp
      }
    in
      FontLayout.layoutParagraph {
        book = book,
        typeface = tp',
        sizePt = sizePt,
        maxWidthPt = NONE,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = align,
        tabularNums = true
      } s
    end

  fun drawPill (box : G.box, r : real, fillCol : Color.t,
                strokeOpt : (Color.t * real) option) : Draw.node =
    let
      val contours = DP.roundedRect (box, r, r)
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

  fun formatMorph (feats : (string * string) list) : string =
    case feats of
      [] => ""
    | _ =>
        let
          val top = if List.length feats > 2 then List.take (feats, 2) else feats
          fun fmtPair (k, v) = k ^ "=" ^ v
        in
          String.concatWith "|" (List.map fmtPair top)
        end

  (* ---- Dependency arc diagram ---- *)

  fun depArcsToDraw (cfg : dep_config) (doc : NlpDoc.t) : Draw.scene =
    let
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val tp = #typeface base
      val sents = NlpDoc.sentences doc
      val nSents = Vector.length sents
      val () =
        if #sentenceIndex cfg < 0 then
          NlpError.fail (NlpError.Format, "NlpVizParse.depArcsToDraw: negative sentenceIndex")
        else if nSents > 0 andalso #sentenceIndex cfg >= nSents then
          NlpError.fail (NlpError.Format, "NlpVizParse.depArcsToDraw: sentenceIndex out of bounds")
        else ()
      val toks =
        if nSents > 0 then NlpDoc.sentenceTokens (doc, #sentenceIndex cfg)
        else NlpDoc.tokens doc
      val nToks = Vector.length toks
      val bg = #background base
      val fg = #foreground base
      val muted = #mutedForeground base
      val padX = 24.0
      val padY = 16.0
      val titleH = case #title cfg of SOME _ => 26.0 | NONE => 0.0
    in
      if nToks = 0 then
        let
          val w = Option.getOpt (#widthPt cfg, 320.0)
          val h = 72.0 + titleH
          val titleNodes =
            case #title cfg of
              NONE => []
            | SOME t =>
                let val p = layoutText (book, tp, #titleSizePt base, true, FontLayout.AlignLeft, t)
                in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end
          val emptyP = layoutText (book, tp, #labelSizePt base, false, FontLayout.AlignCenter, "(empty sentence)")
          val emptyN = Draw.Paragraph {
            origin = G.pt (0.5 * (w - #widthPt emptyP), padY + titleH + 14.0),
            paragraph = emptyP,
            paint = Draw.Solid muted
          }
        in
          {widthPt = w, heightPt = h, background = SOME bg, root = Draw.Group (titleNodes @ [emptyN])}
        end
      else
        let
          val wordSize = if #compact cfg then 9.5 else 10.5
          val posSize = if #compact cfg then 7.2 else 7.8
          val morphSize = 6.6
          val relSize = if #compact cfg then 7.2 else 7.8
          val minSlotW = if #compact cfg then 44.0 else 56.0
          val tokGap = if #compact cfg then 10.0 else 14.0

          val tokInfos = Vector.tabulate (nToks, fn i =>
            let
              val tok = Vector.sub (toks, i)
              val formP = layoutText (book, tp, wordSize, true, FontLayout.AlignCenter, #form tok)
              val posStr = Option.getOpt (#upos tok, "")
              val posPOpt =
                if #showPos cfg andalso posStr <> "" then
                  SOME (posStr, layoutText (book, tp, posSize, true, FontLayout.AlignCenter, posStr))
                else NONE
              val lemmaStr =
                if #showLemma cfg then
                  case #lemma tok of SOME l => if l <> #form tok then l else "" | NONE => ""
                else ""
              val morphStr =
                if #showMorph cfg then formatMorph (#feats tok) else ""
              val subStr =
                if lemmaStr <> "" andalso morphStr <> "" then lemmaStr ^ "  " ^ morphStr
                else if lemmaStr <> "" then lemmaStr
                else morphStr
              val subPOpt =
                if subStr <> "" then
                  SOME (layoutText (book, tp, morphSize, false, FontLayout.AlignCenter, subStr))
                else NONE
              val posW = case posPOpt of SOME (_, p) => #widthPt p + 12.0 | NONE => 0.0
              val subW = case subPOpt of SOME p => #widthPt p + 4.0 | NONE => 0.0
              val slotW = Real.max (minSlotW, Real.max (#widthPt formP + 14.0, Real.max (posW, subW)))
            in
              {tok = tok, formP = formP, posPOpt = posPOpt, subPOpt = subPOpt, slotW = slotW}
            end)

          val contentW = Vector.foldl (fn (ti, acc) => acc + #slotW ti) 0.0 tokInfos
                         + Real.fromInt (Int.max (0, nToks - 1)) * tokGap
          val rawW = contentW + 2.0 * padX
          val w = case #widthPt cfg of SOME req => Real.max (req, rawW) | NONE => rawW
          val startX = 0.5 * (w - contentW)

          val centers =
            let
              fun build (i, x, acc) =
                if i >= nToks then Vector.fromList (List.rev acc)
                else
                  let
                    val sw = #slotW (Vector.sub (tokInfos, i))
                    val cx = x + 0.5 * sw
                  in
                    build (i + 1, x + sw + tokGap, cx :: acc)
                  end
            in
              build (0, startX, [])
            end

          fun resolveHeadIdx (h : int) : int option =
            if h = 0 then NONE
            else
              let
                fun findById i =
                  if i >= nToks then NONE
                  else if #id (Vector.sub (toks, i)) = h then SOME i
                  else findById (i + 1)
              in
                case findById 0 of
                  SOME idx => SOME idx
                | NONE => if h >= 1 andalso h <= nToks then SOME (h - 1) else NONE
              end

          (* Collect arcs: (isRoot, headIdx, depIdx, label) *)
          val arcs =
            let
              fun collect i acc =
                if i >= nToks then List.rev acc
                else
                  let
                    val tok = Vector.sub (toks, i)
                    val lbl = Option.getOpt (#deprel tok, "dep")
                  in
                    case #head tok of
                      NONE => collect (i + 1) acc
                    | SOME 0 => collect (i + 1) ((true, i, i, lbl) :: acc)
                    | SOME h =>
                        (case resolveHeadIdx h of
                           SOME hi =>
                             if hi = i then collect (i + 1) acc
                             else collect (i + 1) ((false, hi, i, lbl) :: acc)
                         | NONE => collect (i + 1) acc)
                  end
            in
              collect 0 []
            end

          fun spanOf (isRoot, hi, di, _) =
            if isRoot then 0 else Int.abs (hi - di)

          (* Simple insertion sort by span ascending so inner arcs draw cleanly inside outer arcs *)
          fun insertArc (a, []) = [a]
            | insertArc (a, b :: bs) =
                if spanOf a <= spanOf b then a :: b :: bs
                else b :: insertArc (a, bs)
          val sortedArcs = List.foldl insertArc [] arcs

          val maxSpan = List.foldl (fn (a, mx) => Int.max (mx, spanOf a)) 1 sortedArcs
          val baseArchH = if #compact cfg then 24.0 else 30.0
          val stepArchH = if #compact cfg then 14.0 else 18.0
          val hasRoot = List.exists (fn (r, _, _, _) => r) sortedArcs
          val maxArchH =
            if List.null sortedArcs then 18.0
            else
              let
                val arcH = baseArchH + stepArchH * Real.fromInt (maxSpan - 1)
                val rootH = if hasRoot then 44.0 else 0.0
              in
                Real.max (arcH, rootH)
              end

          val arcBaseY = padY + titleH + maxArchH + 14.0
          val boxTopY = arcBaseY + 4.0
          val wordY = boxTopY + 5.0
          val posY = wordY + wordSize * 1.25 + 6.0
          val hasAnyPos = Vector.exists (fn ti => isSome (#posPOpt ti)) tokInfos
          val hasAnySub = Vector.exists (fn ti => isSome (#subPOpt ti)) tokInfos
          val subY = if hasAnyPos then posY + posSize * 1.25 + 8.0 else posY + 2.0
          val bottomContentY =
            if hasAnySub then subY + morphSize * 1.25 + 6.0
            else if hasAnyPos then posY + posSize * 1.25 + 6.0
            else wordY + wordSize * 1.25 + 6.0
          val h = bottomContentY + padY

          val titleNodes =
            case #title cfg of
              NONE => []
            | SOME t =>
                let val p = layoutText (book, tp, #titleSizePt base, true, FontLayout.AlignLeft, t)
                in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end

          (* Draw token cards, words, UPOS badges, and morph subtitles *)
          val tokNodes = List.concat (List.tabulate (nToks, fn i =>
            let
              val ti = Vector.sub (tokInfos, i)
              val cx = Vector.sub (centers, i)
              val sw = #slotW ti
              val cardBox : G.box = {
                minX = cx - 0.5 * sw,
                minY = boxTopY,
                maxX = cx + 0.5 * sw,
                maxY = bottomContentY
              }
              val card = drawPill (cardBox, 4.0, #tokenFill th, SOME (#tokenBorder th, 0.7))
              val fp = #formP ti
              val wordN = Draw.Paragraph {
                origin = G.pt (cx - 0.5 * #widthPt fp, wordY),
                paragraph = fp,
                paint = Draw.Solid fg
              }
              val posNs =
                case #posPOpt ti of
                  NONE => []
                | SOME (posStr, pp) =>
                    let
                      val col = T.uposColor th posStr
                      val pw = #widthPt pp + 8.0
                      val ph = #heightPt pp + 4.0
                      val pBox : G.box = {
                        minX = cx - 0.5 * pw,
                        minY = posY - 2.0,
                        maxX = cx + 0.5 * pw,
                        maxY = posY - 2.0 + ph
                      }
                      val badge = drawPill (pBox, 3.0, col, NONE)
                      val txtCol = T.contrastTextColor col
                      val pTxt = Draw.Paragraph {
                        origin = G.pt (cx - 0.5 * #widthPt pp, posY),
                        paragraph = pp,
                        paint = Draw.Solid txtCol
                      }
                    in
                      [badge, pTxt]
                    end
              val subNs =
                case #subPOpt ti of
                  NONE => []
                | SOME sp =>
                    [Draw.Paragraph {
                      origin = G.pt (cx - 0.5 * #widthPt sp, subY),
                      paragraph = sp,
                      paint = Draw.Solid muted
                    }]
            in
              card :: wordN :: (posNs @ subNs)
            end))

          (* Draw dependency arcs and ROOT arrows *)
          val arrowSpec = DrawArrow.parseGraphvizSpec "normal"
          val arcNodes = List.concat (List.map (fn (isRoot, hi, di, lbl) =>
            if isRoot then
              let
                val cx = Vector.sub (centers, di)
                val topY = arcBaseY - 38.0
                val arr = DrawArrow.placeArrow {
                  spec = arrowSpec,
                  tip = G.pt (cx, arcBaseY),
                  tangentAngleRad = 0.5 * Math.pi,
                  sizePt = 5.0,
                  strokeWidthPt = 1.3,
                  color = #rootStroke th
                }
                val endY = arcBaseY - #trimDistPt arr
                val shaft = Draw.Stroke {
                  contours = DP.polyline (Vector.fromList [G.pt (cx, topY), G.pt (cx, endY)]),
                  style = {widthPt = 1.3, cap = DP.CapRound, join = DP.JoinRound, dash = [3.0, 2.0], dashOffset = 0.0},
                  paint = Draw.Solid (#rootStroke th)
                }
                val lblP = layoutText (book, tp, relSize, true, FontLayout.AlignCenter, lbl)
                val lw = #widthPt lblP + 8.0
                val lh = #heightPt lblP + 3.0
                val pill = drawPill ({
                  minX = cx - 0.5 * lw, minY = topY - lh - 1.0,
                  maxX = cx + 0.5 * lw, maxY = topY - 1.0
                }, 3.0, #rootStroke th, NONE)
                val lblTxt = Draw.Paragraph {
                  origin = G.pt (cx - 0.5 * #widthPt lblP, topY - lh + 0.5),
                  paragraph = lblP,
                  paint = Draw.Solid (T.contrastTextColor (#rootStroke th))
                }
              in
                [shaft, #node arr, pill, lblTxt]
              end
            else
              let
                val xH0 = Vector.sub (centers, hi)
                val xD0 = Vector.sub (centers, di)
                val dir = if di > hi then 1.0 else ~1.0
                val xH = xH0 + dir * 4.5
                val xD = xD0 - dir * 4.5
                val sp = Int.abs (di - hi)
                val archH = baseArchH + stepArchH * Real.fromInt (sp - 1)
                val arr = DrawArrow.placeArrow {
                  spec = arrowSpec,
                  tip = G.pt (xD, arcBaseY),
                  tangentAngleRad = 0.5 * Math.pi,
                  sizePt = 5.0,
                  strokeWidthPt = 1.2,
                  color = #arcStroke th
                }
                val tipBaseY = arcBaseY - #trimDistPt arr
                val p0 = G.pt (xH, arcBaseY)
                val c1 = G.pt (xH, arcBaseY - archH)
                val c2 = G.pt (xD, arcBaseY - archH)
                val p3 = G.pt (xD, tipBaseY)
                val curveN = Draw.Stroke {
                  contours = [[G.SegCubic (p0, c1, c2, p3)]],
                  style = {widthPt = 1.2, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                  paint = Draw.Solid (#arcStroke th)
                }
                val apexX = 0.5 * (xH + xD)
                val apexY = arcBaseY - 0.75 * archH
                val lblP = layoutText (book, tp, relSize, false, FontLayout.AlignCenter, lbl)
                val lw = #widthPt lblP + 6.0
                val lh = #heightPt lblP + 2.0
                val pill = drawPill ({
                  minX = apexX - 0.5 * lw, minY = apexY - 0.5 * lh,
                  maxX = apexX + 0.5 * lw, maxY = apexY + 0.5 * lh
                }, 2.5, #arcLabelFill th, SOME (#tokenBorder th, 0.5))
                val lblTxt = Draw.Paragraph {
                  origin = G.pt (apexX - 0.5 * #widthPt lblP, apexY - 0.5 * #heightPt lblP),
                  paragraph = lblP,
                  paint = Draw.Solid (#arcLabelText th)
                }
              in
                [curveN, #node arr, pill, lblTxt]
              end) sortedArcs)
        in
          {
            widthPt = w,
            heightPt = h,
            background = SOME bg,
            root = Draw.Group (titleNodes @ tokNodes @ arcNodes)
          }
        end
    end

  fun conlluDepToDraw (cfg : dep_config) (sent : NlpCorpus.conllu_sentence) : Draw.scene =
    let
      val wordToks = Vector.foldr (fn (ct : NlpCorpus.conllu_token, acc) =>
        case #id ct of
          NlpCorpus.WordId wid =>
            let
              val tok : NlpDoc.token = {
                id = wid,
                form = #form ct,
                span = {startByte = 0, endByte = 0},
                lemma = #lemma ct,
                upos = #upos ct,
                xpos = #xpos ct,
                feats = #feats ct,
                head = #head ct,
                deprel = #deprel ct,
                spaceAfter = true
              }
            in tok :: acc end
        | _ => acc) [] (#tokens sent)
      val tokVec = Vector.fromList wordToks
      val doc = NlpDoc.fromTokens {text = "", tokens = tokVec, sentences = Vector.fromList []}
    in
      depArcsToDraw cfg doc
    end

  (* ---- Constituency tree layout ---- *)

  datatype layout_node =
      LNode of {
        label : string,
        word : string option,
        isLeaf : bool,
        depth : int,
        xCenter : real,
        boxW : real,
        boxH : real,
        wordW : real,
        children : layout_node list
      }

  fun constituencyToDraw (cfg : tree_config) (tree : NlpParse.tree) : Draw.scene =
    let
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val tp = #typeface base
      val bg = #background base
      val fg = #foreground base
      val padX = 22.0
      val padY = 16.0
      val titleH = case #title cfg of SOME _ => 26.0 | NONE => 0.0
      val nodeSize = 8.8
      val wordSize = 9.5
      val sibGap = Real.max (6.0, #siblingGapPt cfg)
      val lvlGap = Real.max (26.0, #levelGapPt cfg)

      val leafX = ref 0.0
      val maxDepthRef = ref 0

      fun measureLayout (depth : int, t : NlpParse.tree) : layout_node =
        let
          val () = if depth > !maxDepthRef then maxDepthRef := depth else ()
        in
          case t of
            NlpParse.Leaf (pos, word) =>
              let
                val posP = layoutText (book, tp, nodeSize, true, FontLayout.AlignCenter, pos)
                val wordP = layoutText (book, tp, wordSize, false, FontLayout.AlignCenter, word)
                val bw = Real.max (26.0, #widthPt posP + 10.0)
                val bh = #heightPt posP + 5.0
                val ww = Real.max (bw, #widthPt wordP + 6.0)
                val x0 = !leafX
                val cx = x0 + 0.5 * ww
                val () = leafX := x0 + ww + sibGap
              in
                LNode {
                  label = pos, word = SOME word, isLeaf = true, depth = depth,
                  xCenter = cx, boxW = bw, boxH = bh, wordW = ww, children = []
                }
              end
          | NlpParse.Node (lbl, kids) =>
              let
                val lblP = layoutText (book, tp, nodeSize, true, FontLayout.AlignCenter, lbl)
                val bw = Real.max (28.0, #widthPt lblP + 12.0)
                val bh = #heightPt lblP + 6.0
              in
                case kids of
                  [] =>
                    let
                      val x0 = !leafX
                      val cx = x0 + 0.5 * bw
                      val () = leafX := x0 + bw + sibGap
                    in
                      LNode {
                        label = lbl, word = NONE, isLeaf = true, depth = depth,
                        xCenter = cx, boxW = bw, boxH = bh, wordW = bw, children = []
                      }
                    end
                | _ =>
                    let
                      val laidKids = List.map (fn k => measureLayout (depth + 1, k)) kids
                      fun xOf (LNode r) = #xCenter r
                      val firstX = xOf (List.hd laidKids)
                      val lastX = xOf (List.last laidKids)
                      val cx = 0.5 * (firstX + lastX)
                    in
                      LNode {
                        label = lbl, word = NONE, isLeaf = false, depth = depth,
                        xCenter = cx, boxW = bw, boxH = bh, wordW = bw, children = laidKids
                      }
                    end
              end
        end

      val laid = measureLayout (0, tree)
      val treeSpanW = Real.max (80.0, !leafX - sibGap)
      val rawW = treeSpanW + 2.0 * padX
      val w = case #widthPt cfg of SOME req => Real.max (req, rawW) | NONE => rawW
      val offX = 0.5 * (w - treeSpanW)

      val maxD = !maxDepthRef
      val topY = padY + titleH + 8.0
      val leafConnectorH = 22.0
      val h = topY + Real.fromInt maxD * lvlGap + 24.0 + leafConnectorH + padY

      fun levelY (d : int) : real = topY + Real.fromInt d * lvlGap

      val titleNodes =
        case #title cfg of
          NONE => []
        | SOME t =>
            let val p = layoutText (book, tp, #titleSizePt base, true, FontLayout.AlignLeft, t)
            in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end

      val edgesAcc : Draw.node list ref = ref []
      val nodesAcc : Draw.node list ref = ref []

      fun emit (LNode r) : unit =
        let
          val cx = offX + #xCenter r
          val cy = levelY (#depth r)
          val bh = #boxH r
          val bw = #boxW r
          val box : G.box = {minX = cx - 0.5 * bw, minY = cy, maxX = cx + 0.5 * bw, maxY = cy + bh}

          (* Edges to children *)
          val () = List.app (fn (child as LNode cr) =>
            let
              val ccx = offX + #xCenter cr
              val ccy = levelY (#depth cr)
              val p0 = G.pt (cx, cy + bh)
              val p3 = G.pt (ccx, ccy)
              val midY = 0.5 * (#y p0 + #y p3)
              val edgeN = Draw.Stroke {
                contours = [[G.SegCubic (p0, G.pt (cx, midY), G.pt (ccx, midY), p3)]],
                style = {widthPt = 1.1, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                paint = Draw.Solid (#arcStroke th)
              }
            in
              edgesAcc := edgeN :: (!edgesAcc);
              emit child
            end) (#children r)

          (* Node pill + text *)
          val (fillCol, strokeOpt, textCol) =
            if #isLeaf r andalso #showPosBadge cfg then
              let val c = T.uposColor th (#label r)
              in (c, NONE, T.contrastTextColor c) end
            else
              (#tokenFill th, SOME (#tokenBorder th, 0.85), fg)

          val pill = drawPill (box, 4.0, fillCol, strokeOpt)
          val lblP = layoutText (book, tp, nodeSize, true, FontLayout.AlignCenter, #label r)
          val lblN = Draw.Paragraph {
            origin = G.pt (cx - 0.5 * #widthPt lblP, cy + 0.5 * (bh - #heightPt lblP)),
            paragraph = lblP,
            paint = Draw.Solid textCol
          }
          val () = nodesAcc := lblN :: pill :: (!nodesAcc)
        in
          case #word r of
            NONE => ()
          | SOME wStr =>
              let
                val wy = cy + bh + leafConnectorH
                val stem = Draw.Stroke {
                  contours = DP.polyline (Vector.fromList [G.pt (cx, cy + bh), G.pt (cx, wy - 2.0)]),
                  style = {widthPt = 0.9, cap = DP.CapButt, join = DP.JoinRound, dash = [2.5, 2.0], dashOffset = 0.0},
                  paint = Draw.Solid (#tokenBorder th)
                }
                val wordP = layoutText (book, tp, wordSize, false, FontLayout.AlignCenter, wStr)
                val wordN = Draw.Paragraph {
                  origin = G.pt (cx - 0.5 * #widthPt wordP, wy),
                  paragraph = wordP,
                  paint = Draw.Solid fg
                }
              in
                edgesAcc := stem :: (!edgesAcc);
                nodesAcc := wordN :: (!nodesAcc)
              end
        end

      val () = emit laid
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME bg,
        root = Draw.Group (titleNodes @ List.rev (!edgesAcc) @ List.rev (!nodesAcc))
      }
    end

  (* ---- Draw.scene -> Svg.document bridge ---- *)

  fun contoursToSvgPath (closeSubpaths : bool, contours : G.segment list list) : SvgPath.t =
    let
      fun segToCmd (seg : G.segment) : SvgPath.cmd =
        case seg of
          G.SegLine (_, p1) => SvgPath.LineTo {rel = false, pt = p1}
        | G.SegQuad (_, c, p) => SvgPath.QuadTo {rel = false, c = c, pt = p}
        | G.SegCubic (_, c1, c2, p) => SvgPath.CubicTo {rel = false, c1 = c1, c2 = c2, pt = p}
        | G.SegArc {rx, ry, xAxisRotationDeg, largeArc, sweep, to, ...} =>
            SvgPath.ArcTo {
              rel = false, rx = rx, ry = ry, xAxisRotation = xAxisRotationDeg,
              largeArc = largeArc, sweep = sweep, pt = to
            }
      fun segStart (G.SegLine (p0, _)) = p0
        | segStart (G.SegQuad (p0, _, _)) = p0
        | segStart (G.SegCubic (p0, _, _, _)) = p0
        | segStart (G.SegArc {from, ...}) = from
      fun convContour [] = []
        | convContour (segs as s0 :: _) =
            let
              val cmds = SvgPath.MoveTo {rel = false, pt = segStart s0} :: List.map segToCmd segs
            in
              if closeSubpaths then cmds @ [SvgPath.ClosePath] else cmds
            end
    in
      List.concat (List.map convContour contours)
    end

  fun mapCap DP.CapButt = SvgStyle.Butt
    | mapCap DP.CapRound = SvgStyle.RoundCap
    | mapCap DP.CapSquare = SvgStyle.SquareCap

  fun mapJoin (DP.JoinMiter _) = SvgStyle.Miter
    | mapJoin DP.JoinRound = SvgStyle.RoundJoin
    | mapJoin DP.JoinBevel = SvgStyle.Bevel

  fun mapRule Draw.NonZero = SvgStyle.NonZero
    | mapRule Draw.EvenOdd = SvgStyle.EvenOdd

  fun toSvg (sc : Draw.scene) : Svg.document =
    let
      val w = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 1.0
      val h = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 1.0
      val defsRef : SvgBuild.defs_builder ref = ref SvgBuild.emptyDefs

      fun emitPaint (p : Draw.paint) : SvgStyle.paint =
        case p of
          Draw.Solid c => SvgStyle.PaintColor c
        | Draw.LinearGradient {p0, p1, stops, ...} =>
            let
              val svgStops = List.map (fn {offset, color} => (offset, color)) stops
              val (gid, defs') = SvgBuild.addDef "lg" (fn idStr =>
                SvgBuild.linearGradient {
                  id = idStr,
                  x1 = #x p0, y1 = #y p0,
                  x2 = #x p1, y2 = #y p1,
                  stops = svgStops
                }) (!defsRef)
            in
              defsRef := defs';
              SvgStyle.PaintServer {iri = "#" ^ gid, fallback = NONE}
            end
        | Draw.RadialGradient {center, radius, stops, ...} =>
            let
              val svgStops = List.map (fn {offset, color} => (offset, color)) stops
              val (gid, defs') = SvgBuild.addDef "rg" (fn idStr =>
                SvgBuild.radialGradient {
                  id = idStr,
                  cx = #x center, cy = #y center,
                  r = radius,
                  stops = svgStops
                }) (!defsRef)
            in
              defsRef := defs';
              SvgStyle.PaintServer {iri = "#" ^ gid, fallback = NONE}
            end
        | Draw.ImagePattern _ => SvgStyle.PaintColor Color.black

      fun strokeMods (st : DP.stroke_style, p : Draw.paint) : SvgBuild.mod_fn list =
        [
          SvgBuild.stroke (emitPaint p),
          SvgBuild.strokeWidth (#widthPt st),
          SvgBuild.linecap (mapCap (#cap st)),
          SvgBuild.linejoin (mapJoin (#join st))
        ] @ (if List.null (#dash st) then [] else [SvgBuild.dash (#dash st), SvgBuild.dashOffset (#dashOffset st)])

      fun emitText (ox : real, oy : real, sz : real, textStr : string, p : Draw.paint) : Svg.node =
        SvgBuild.text [
          SvgBuild.fill (emitPaint p),
          SvgBuild.fontFamily "sans-serif",
          SvgBuild.fontSize sz
        ] {x = ox, y = oy} textStr

      fun glyphsToUtf8 (cps : int option list) : string =
        let
          val valid = List.foldr (fn (SOME cp, acc) => if Utf8.isScalar cp then cp :: acc else acc | (NONE, acc) => acc) [] cps
        in
          Utf8.implode valid
        end

      fun emitNode (n : Draw.node) : Svg.node list =
        case n of
          Draw.Empty => []
        | Draw.Fill {contours, rule, paint} =>
            let val d = contoursToSvgPath (true, contours)
            in
              if List.null d then []
              else [SvgBuild.path [SvgBuild.fill (emitPaint paint), SvgBuild.fillRule (mapRule rule)] d]
            end
        | Draw.Stroke {contours, style, paint} =>
            let val d = contoursToSvgPath (false, contours)
            in
              if List.null d then []
              else [SvgBuild.path (SvgBuild.noFill :: strokeMods (style, paint)) d]
            end
        | Draw.FillAndStroke {contours, rule, fill, style, stroke} =>
            let val d = contoursToSvgPath (true, contours)
            in
              if List.null d then []
              else [SvgBuild.path ([SvgBuild.fill (emitPaint fill), SvgBuild.fillRule (mapRule rule)] @ strokeMods (style, stroke)) d]
            end
        | Draw.GlyphRun {origin, glyphs, paint} =>
            (case glyphs of
               [] => []
             | g0 :: _ =>
                 let
                   val s = glyphsToUtf8 (List.map #codepoint glyphs)
                   val x = #x origin + #xOffsetPt g0
                   val y = #y origin - #yOffsetPt g0
                 in
                   if s = "" then []
                   else [emitText (x, y, #sizePt g0, s, paint)]
                 end)
        | Draw.Paragraph {origin, paragraph, paint} =>
            let
              val ox = #x origin
              val oy = #y origin
              fun emitLine (ln : FontLayout.line) =
                let
                  val baseY = oy + #baselineYPt ln
                  val gs = #glyphs ln
                  val txtNodes =
                    case gs of
                      [] => []
                    | g0 :: _ =>
                        let
                          val s = glyphsToUtf8 (List.map #codepoint gs)
                        in
                          if s = "" then []
                          else [emitText (ox + #xPt g0, baseY - #yPt g0, #sizePt g0, s, paint)]
                        end
                  val ruleNodes = List.map (fn (rb : FontLayout.rule_box) =>
                    let
                      val x0 = ox + #xPt rb
                      val y1 = baseY - #yPt rb
                    in
                      SvgBuild.rect [SvgBuild.fill (emitPaint paint)] {
                        x = x0, y = y1 - #heightPt rb, width = #widthPt rb, height = #heightPt rb
                      }
                    end) (#rules ln)
                in
                  txtNodes @ ruleNodes
                end
            in
              List.concat (List.map emitLine (#lines paragraph))
            end
        | Draw.Math {origin, mathBox, paint} =>
            let
              val ox = #x origin
              val oy = #y origin
            in
              List.concat (List.map (fn prim =>
                case prim of
                  FontMath.MathGlyph {codepoint = SOME cp, sizePt, xPt, yPt, ...} =>
                    if Utf8.isScalar cp then
                      [emitText (ox + xPt, oy - yPt, sizePt, Utf8.encode cp, paint)]
                    else []
                | FontMath.MathRule {xPt, yPt, widthPt, heightPt} =>
                    [SvgBuild.rect [SvgBuild.fill (emitPaint paint)] {
                      x = ox + xPt, y = oy - yPt - heightPt, width = widthPt, height = heightPt
                    }]
                | _ => []) (#prims mathBox))
            end
        | Draw.Raster {image, dest, ...} =>
            let
              val iw = Image.width image
              val ih = Image.height image
              val cols = Int.min (iw, 48)
              val rows = Int.min (ih, 36)
              val bw = #maxX dest - #minX dest
              val bh = #maxY dest - #minY dest
            in
              if cols <= 0 orelse rows <= 0 orelse bw <= 0.0 orelse bh <= 0.0 then []
              else
                let
                  val cw = bw / Real.fromInt cols
                  val ch = bh / Real.fromInt rows
                  val rects = List.tabulate (rows, fn r =>
                    List.tabulate (cols, fn c =>
                      let
                        val sx = (c * iw) div cols
                        val sy = (r * ih) div rows
                        val (pr, pg, pb, pa) = Image.getChannelsF64 (image, sx, sy)
                        val col = Color.fromSrgb {r = pr, g = pg, b = pb, a = pa}
                      in
                        SvgBuild.rect [SvgBuild.fillColor col] {
                          x = #minX dest + Real.fromInt c * cw,
                          y = #minY dest + Real.fromInt r * ch,
                          width = cw + 0.15,
                          height = ch + 0.15
                        }
                      end))
                in
                  [SvgBuild.g [] (List.concat rects)]
                end
            end
        | Draw.Tagged {id, role, child} =>
            let val kids = emitNode child
            in
              if List.null kids then []
              else [SvgBuild.g [SvgBuild.data ("tag", Int.toString id), SvgBuild.role role] kids]
            end
        | Draw.Group ns => List.concat (List.map emitNode ns)
        | Draw.Transform (mat, child) =>
            let val kids = emitNode child
            in if List.null kids then [] else [SvgBuild.g [SvgBuild.matrix mat] kids] end
        | Draw.Clip {contours, rule, child} =>
            let
              val d = contoursToSvgPath (true, contours)
              val kids = emitNode child
            in
              if List.null d orelse List.null kids then []
              else
                let
                  val (cid, defs') = SvgBuild.addDef "clip" (fn idStr =>
                    Svg.ClipPath {
                      clipPathUnits = SOME Svg.UserSpaceOnUse,
                      common = SvgBuild.id idStr Svg.emptyCommon,
                      children = [SvgBuild.path [SvgBuild.fillRule (mapRule rule)] d]
                    }) (!defsRef)
                  val () = defsRef := defs'
                in
                  [SvgBuild.g [SvgBuild.clipPath cid] kids]
                end
            end
        | Draw.Mask {child, ...} => emitNode child
        | Draw.Opacity (a, child) =>
            let val kids = emitNode child
            in if List.null kids then [] else [SvgBuild.g [SvgBuild.opacity a] kids] end
        | Draw.Blend (_, child) => emitNode child
        | Draw.DropShadow {child, ...} => emitNode child

      val bgNodes =
        case #background sc of
          NONE => []
        | SOME bgCol => [SvgBuild.rect [SvgBuild.fillColor bgCol] {x = 0.0, y = 0.0, width = w, height = h}]
      val bodyNodes = bgNodes @ emitNode (#root sc)
    in
      SvgBuild.buildDoc {width = SOME w, height = SOME h, viewBox = {minX = 0.0, minY = 0.0, width = w, height = h}}
        (!defsRef) bodyNodes
    end

  fun toImage ({dpi} : {dpi : real}) (sc : Draw.scene) : Image.t =
    let
      val opts : DrawRaster.options = {
        dpi = dpi,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
    in
      DrawRaster.rasterize opts sc
    end

  fun toPanel (sc : Draw.scene) : VizFigure.panel =
    VizFigure.fromScene sc
end
