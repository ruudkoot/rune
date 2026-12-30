(* MathmlDraw: Multi-backend Draw.scene, Svg.document, Image.t exporter and
   FontMath.math_ast AST bridge for MathmlLayout (docs/plans/lib/mathml.md, M9).

   Implements: MATHML_DRAW *)
structure MathmlDraw :> MATHML_DRAW =
struct
  structure ML = MathmlLayout
  structure G = Geom2d
  structure T = MathmlTypes
  structure B = MathmlBuild
  structure FM = FontMath

  val maxDimPt : real = 100000.0
  val maxAstDepth : int = #maxDepth MathmlLimits.defaults
  val maxDrawTagDepth : int = 40
  val maxBoxDepth : int = 256

  fun clampReal (lo : real, hi : real, fallback : real, x : real) : real =
    if Real.isFinite x then Real.max (lo, Real.min (hi, x)) else fallback

  fun isFinitePt (p : G.point) : bool =
    Real.isFinite (#x p) andalso Real.isFinite (#y p)

  fun isFiniteSeg (seg : G.segment) : bool =
    case seg of
      G.SegLine (p0, p1) => isFinitePt p0 andalso isFinitePt p1
    | G.SegQuad (p0, p1, p2) => isFinitePt p0 andalso isFinitePt p1 andalso isFinitePt p2
    | G.SegCubic (p0, p1, p2, p3) =>
        isFinitePt p0 andalso isFinitePt p1 andalso isFinitePt p2 andalso isFinitePt p3
    | G.SegArc r =>
        isFinitePt (#from r) andalso isFinitePt (#to r)
        andalso Real.isFinite (#rx r) andalso Real.isFinite (#ry r)
        andalso Real.isFinite (#xAxisRotationDeg r)

  fun sameColor (c1 : Color.t, c2 : Color.t) : bool =
    Color.approxEqual 0.0 (c1, c2)

  fun boxToDraw {paddingPt : real, background : Color.t option} (box : ML.layout_box) : Draw.scene =
    let
      val pad = clampReal (0.0, 10000.0, 0.0, paddingPt)
      val bw = clampReal (0.0, maxDimPt, 0.0, #widthPt box)
      val bAsc = clampReal (0.0, maxDimPt, 0.0, #ascentPt box)
      val bDesc = clampReal (0.0, maxDimPt, 0.0, #descentPt box)
      val w = Real.max (1.0, bw + 2.0 * pad)
      val asc = Real.max (1.0, bAsc)
      val desc = bDesc
      val h = Real.max (1.0, asc + desc + 2.0 * pad)
      val baseY = pad + asc (* top-down Y coordinate of MathML baseline y = 0 *)

      fun flipY (yUp : real) : real = baseY - yUp

      fun flipSeg (seg : G.segment) : G.segment =
        let
          fun fp (p : G.point) = G.pt (#x p + pad, flipY (#y p))
        in
          case seg of
            G.SegLine (p0, p1) => G.SegLine (fp p0, fp p1)
          | G.SegQuad (p0, p1, p2) => G.SegQuad (fp p0, fp p1, fp p2)
          | G.SegCubic (p0, p1, p2, p3) => G.SegCubic (fp p0, fp p1, fp p2, fp p3)
          | G.SegArc r =>
              G.SegArc {
                from = fp (#from r), rx = #rx r, ry = #ry r,
                xAxisRotationDeg = ~(#xAxisRotationDeg r),
                largeArc = #largeArc r, sweep = not (#sweep r), to = fp (#to r)
              }
        end

      fun emitRectFill (xPt : real, yPt : real, widthPt : real, heightPt : real, color : Color.t) : Draw.node option =
        if Real.isFinite xPt andalso Real.isFinite yPt
           andalso Real.isFinite widthPt andalso Real.isFinite heightPt
           andalso widthPt > 0.0 andalso heightPt > 0.0 then
          SOME (Draw.Fill {
            contours = DrawPath.rect {
              minX = pad + xPt, minY = flipY (yPt + heightPt),
              maxX = pad + xPt + widthPt, maxY = flipY yPt
            },
            rule = Draw.NonZero,
            paint = Draw.Solid color
          })
        else NONE

      fun flushGlyphBatch (col : Color.t, revGlyphs) : Draw.node option =
        case revGlyphs of
          [] => NONE
        | _ =>
            let
              val gs = List.rev revGlyphs
              val first = hd gs
              val (minX, maxX, minY, maxY, maxSz) =
                List.foldl (fn (g, (mnX, mxX, mnY, mxY, mxS)) =>
                  let val gx = #xPt g val gy = #yPt g val gs0 = #sizePt g
                  in (Real.min (mnX, gx), Real.max (mxX, gx + gs0 * 0.6),
                      Real.min (mnY, gy), Real.max (mxY, gy), Real.max (mxS, gs0)) end)
                  (#xPt first, #xPt first + #sizePt first * 0.6, #yPt first, #yPt first, #sizePt first)
                  (tl gs)
              val mathPrims =
                List.map (fn g =>
                  FM.MathGlyph {
                    font = #font g, glyphId = #glyphId g, codepoint = #codepoint g,
                    sizePt = #sizePt g, xPt = #xPt g - minX, yPt = #yPt g
                  }) gs
            in
              SOME (Draw.Math {
                origin = G.pt (pad + minX, baseY),
                mathBox = {
                  widthPt = Real.max (0.0, maxX - minX),
                  ascentPt = Real.max (0.0, maxY + maxSz * 0.8),
                  descentPt = Real.max (0.0, ~minY + maxSz * 0.2),
                  italicCorrPt = 0.0,
                  prims = mathPrims
                },
                paint = Draw.Solid col
              })
            end

      fun emitPrims (depth : int, ps : ML.prim list) : Draw.node list =
        if depth > maxBoxDepth then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-DRAW-DEPTH", "layout_box nesting depth exceeded")
        else
          let
            fun flushOpt (NONE, acc) = acc
              | flushOpt (SOME (col, batch), acc) =
                  case flushGlyphBatch (col, batch) of
                    SOME n => n :: acc
                  | NONE => acc
            fun go ([], curBatch, acc) = List.rev (flushOpt (curBatch, acc))
              | go (p :: rest, curBatch, acc) =
                  case p of
                    ML.LGlyph g =>
                      if Real.isFinite (#xPt g) andalso Real.isFinite (#yPt g)
                         andalso Real.isFinite (#sizePt g) andalso #sizePt g > 0.0 then
                        (case curBatch of
                           SOME (col, batch) =>
                             if sameColor (col, #color g) then go (rest, SOME (col, g :: batch), acc)
                             else go (rest, SOME (#color g, [g]), flushOpt (curBatch, acc))
                         | NONE => go (rest, SOME (#color g, [g]), acc))
                      else go (rest, curBatch, acc)
                  | ML.LRule {xPt, yPt, widthPt, heightPt, color} =>
                      let val acc1 = flushOpt (curBatch, acc)
                      in
                        case emitRectFill (xPt, yPt, widthPt, heightPt, color) of
                          SOME n => go (rest, NONE, n :: acc1)
                        | NONE => go (rest, NONE, acc1)
                      end
                  | ML.LBackground {xPt, yPt, widthPt, heightPt, color} =>
                      let val acc1 = flushOpt (curBatch, acc)
                      in
                        case emitRectFill (xPt, yPt, widthPt, heightPt, color) of
                          SOME n => go (rest, NONE, n :: acc1)
                        | NONE => go (rest, NONE, acc1)
                      end
                  | ML.LPath {contours, stroke, strokeColor, fillColor} =>
                      let
                        val acc1 = flushOpt (curBatch, acc)
                        val cs =
                          List.filter (fn c => not (null c))
                            (List.map (fn segs => List.map flipSeg (List.filter isFiniteSeg segs)) contours)
                        val nodeOpt =
                          if null cs then NONE
                          else
                            case (fillColor, stroke, strokeColor) of
                              (SOME fc, SOME st, SOME sc) =>
                                SOME (Draw.FillAndStroke {contours = cs, rule = Draw.NonZero, fill = Draw.Solid fc, style = st, stroke = Draw.Solid sc})
                            | (SOME fc, _, _) =>
                                SOME (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid fc})
                            | (NONE, SOME st, SOME sc) =>
                                SOME (Draw.Stroke {contours = cs, style = st, paint = Draw.Solid sc})
                            | _ => NONE
                      in
                        case nodeOpt of
                          SOME n => go (rest, NONE, n :: acc1)
                        | NONE => go (rest, NONE, acc1)
                      end
                  | ML.LTag {nodeId, role, children, ...} =>
                      let
                        val acc1 = flushOpt (curBatch, acc)
                        val childNodes = emitPrims (depth + 1, children)
                      in
                        case childNodes of
                          [] => go (rest, NONE, acc1)
                        | [single] =>
                            let val n = if depth < maxDrawTagDepth then Draw.Tagged {id = nodeId, role = role, child = single} else single
                            in go (rest, NONE, n :: acc1) end
                        | many =>
                            if depth < maxDrawTagDepth then
                              go (rest, NONE, Draw.Tagged {id = nodeId, role = role, child = Draw.Group many} :: acc1)
                            else
                              go (rest, NONE, List.revAppend (many, acc1))
                      end
          in go (ps, NONE, []) end

      val rootNodes = emitPrims (0, #prims box)
      val rootNode =
        case rootNodes of
          [] => Draw.Empty
        | [single] => single
        | many => Draw.Group many
    in
      {widthPt = w, heightPt = h, background = background, root = rootNode}
    end

  fun toDraw (book, cfg) doc =
    boxToDraw {paddingPt = 4.0, background = NONE} (ML.layout (book, cfg) doc)

  fun toSvg (book, cfg) doc =
    SvgDraw.fromDraw (toDraw (book, cfg) doc)

  fun toImage (book, cfg, {dpi, background}) doc =
    let
      val sc = boxToDraw {paddingPt = 4.0, background = background} (ML.layout (book, cfg) doc)
      val opts : DrawRaster.options = {
        dpi = dpi, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
    in DrawRaster.rasterize opts sc end

  fun styleToVariant st =
    case st of
      FM.MathDefault => NONE
    | FM.MathRoman => SOME MathmlOpDict.Normal
    | FM.MathBold => SOME MathmlOpDict.Bold
    | FM.MathItalic => SOME MathmlOpDict.Italic
    | FM.MathSans => SOME MathmlOpDict.SansSerif
    | FM.MathMono => SOME MathmlOpDict.Monospace
    | FM.MathCal => SOME MathmlOpDict.Script
    | FM.MathBlackboard => SOME MathmlOpDict.DoubleStruck

  fun variantToStyle v =
    case v of
      MathmlOpDict.Normal => FM.MathRoman
    | MathmlOpDict.Bold => FM.MathBold
    | MathmlOpDict.Italic => FM.MathItalic
    | MathmlOpDict.SansSerif => FM.MathSans
    | MathmlOpDict.Monospace => FM.MathMono
    | MathmlOpDict.Script => FM.MathCal
    | MathmlOpDict.DoubleStruck => FM.MathBlackboard
    | _ => FM.MathDefault

  fun isDigitStr (s : string) : bool =
    let
      val n = String.size s
      fun lp (i, hasDigit, dotCount) =
        if i >= n then hasDigit andalso dotCount <= 1
        else
          let val c = String.sub (s, i)
          in
            if Char.isDigit c then lp (i + 1, true, dotCount)
            else if c = #"." then lp (i + 1, hasDigit, dotCount + 1)
            else false
          end
    in n > 0 andalso lp (0, false, 0) end

  fun splitUtf8NonWs (s : string) : string list =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            NONE => lp (i + 1, acc)
          | SOME (cp, len) =>
              if cp = 0x20 orelse cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D then
                lp (i + len, acc)
              else lp (i + len, String.substring (s, i, len) :: acc)
    in lp (0, []) end

  fun fromFontMath (rootAst : FM.math_ast) : T.node =
    let
      fun conv (d : int) (ast : FM.math_ast) : T.node =
        if d > maxAstDepth then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-DRAW-DEPTH", "fromFontMath nesting depth exceeded")
        else
          let val sub = conv (d + 1)
          in
            case ast of
              FM.MOrd s => if isDigitStr s then B.mn s else B.mi s
            | FM.MOp {text, limits} =>
                T.Mo {
                  attrs = T.emptyAttrs,
                  moAttrs = {
                    form = SOME MathmlOpDict.Prefix, fence = NONE, separator = NONE, lspace = NONE, rspace = NONE,
                    stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
                    largeop = SOME true, movablelimits = Option.map not limits, accent = NONE, linebreak = NONE
                  },
                  parts = [T.TokText text]
                }
            | FM.MBin s => B.mo s
            | FM.MRel s => B.mo s
            | FM.MOpen s => B.mo s
            | FM.MClose s => B.mo s
            | FM.MPunct s => B.mo s
            | FM.MFrac {num, den, barThickness} =>
                let
                  val ltOpt =
                    case barThickness of
                      SOME x => if Real.isFinite x andalso x >= 0.0 then SOME (T.Pt (Real.min (1000.0, x))) else NONE
                    | NONE => NONE
                in
                  T.Mfrac {
                    attrs = T.emptyAttrs, num = sub num, den = sub den,
                    linethickness = ltOpt,
                    numalign = NONE, denomalign = NONE, bevelled = false
                  }
                end
            | FM.MSqrt {index = NONE, radicand} => B.msqrt [sub radicand]
            | FM.MSqrt {index = SOME idx, radicand} => B.mroot (sub radicand, sub idx)
            | FM.MScript {base, sub = SOME s, sup = NONE} =>
                (case base of
                   FM.MOp {limits = SOME true, ...} => B.munder (sub base, sub s)
                 | _ => B.msub (sub base, sub s))
            | FM.MScript {base, sub = NONE, sup = SOME p} =>
                (case base of
                   FM.MOp {limits = SOME true, ...} => B.mover (sub base, sub p)
                 | _ => B.msup (sub base, sub p))
            | FM.MScript {base, sub = SOME s, sup = SOME p} =>
                (case base of
                   FM.MOp {limits = SOME true, ...} => B.munderover (sub base, sub s, sub p)
                 | _ => B.msubsup (sub base, sub s, sub p))
            | FM.MScript {base, sub = NONE, sup = NONE} => sub base
            | FM.MAccent {accent, body, ...} =>
                if accent = "overline" then
                  T.Mover {attrs = T.emptyAttrs, base = sub body, over = B.mo "\194\175", accent = SOME true}
                else if accent = "underline" then
                  T.Munder {attrs = T.emptyAttrs, base = sub body, under = B.mo "_", accentunder = SOME true}
                else
                  T.Mover {attrs = T.emptyAttrs, base = sub body, over = B.mo accent, accent = SOME true}
            | FM.MDelim {left, right, body} =>
                let
                  val lPart = if left = "" orelse left = "." then [] else [B.mo left]
                  val rPart = if right = "" orelse right = "." then [] else [B.mo right]
                in B.mrow (lPart @ [sub body] @ rPart) end
            | FM.MMatrix {left, right, rows} =>
                let
                  val tbl = B.mtable (List.map (List.map sub) rows)
                  val lPart = if left = "" orelse left = "." then [] else [B.mo left]
                  val rPart = if right = "" orelse right = "." then [] else [B.mo right]
                in if null lPart andalso null rPart then tbl else B.mrow (lPart @ [tbl] @ rPart) end
            | FM.MText s => B.mtext s
            | FM.MStyled (st, body) =>
                (case styleToVariant st of
                   SOME v => B.withVariant v (sub body)
                 | NONE => sub body)
            | FM.MSpace mu =>
                let val safeMu = clampReal (~1000.0, 1000.0, 0.0, mu)
                in B.mspace (T.Em (safeMu / 18.0)) end
            | FM.MRow xs => B.mrow (List.map sub xs)
          end
    in conv 0 rootAst end

  fun toFontMath (rootNode : T.node) : FM.math_ast =
    let
      fun forceLimits (FM.MOp {text, ...}) = FM.MOp {text = text, limits = SOME true}
        | forceLimits other = other
      fun conv (d : int) (n : T.node) : FM.math_ast =
        if d > maxAstDepth then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-DRAW-DEPTH", "toFontMath nesting depth exceeded")
        else
          let val sub = conv (d + 1)
          in
            case n of
              T.Mi {attrs, parts} =>
                let val base = FM.MOrd (T.tokenText parts)
                in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, base) | NONE => base end
            | T.Mn {attrs, parts} =>
                let val base = FM.MOrd (T.tokenText parts)
                in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, base) | NONE => base end
            | T.Mo {parts, moAttrs, ...} =>
                let
                  val s = T.tokenText parts
                  val e = MathmlOpDict.resolve (s, Option.getOpt (#form moAttrs, MathmlOpDict.Infix))
                in
                  if Option.getOpt (#largeop moAttrs, #largeop e) then FM.MOp {text = s, limits = Option.map not (#movablelimits moAttrs)}
                  else if Option.getOpt (#fence moAttrs, #fence e) then
                    if #form e = MathmlOpDict.Prefix then FM.MOpen s else FM.MClose s
                  else if Option.getOpt (#separator moAttrs, #separator e) then FM.MPunct s
                  else if #lspace e >= 5 then FM.MRel s
                  else FM.MBin s
                end
            | T.Mtext {parts, ...} => FM.MText (T.tokenText parts)
            | T.Ms {lquote, rquote, parts, ...} => FM.MText (Option.getOpt (lquote, "\"") ^ T.tokenText parts ^ Option.getOpt (rquote, "\""))
            | T.Mspace {width, ...} =>
                let
                  val pts =
                    case width of
                      SOME l => clampReal (~12000.0, 12000.0, 0.0, T.lengthToPt {emPt = 12.0, exPt = 6.0, refPt = 12.0} l)
                    | NONE => 0.0
                in FM.MSpace ((pts / 12.0) * 18.0) end
            | T.Mrow {children, ...} => FM.MRow (List.map sub children)
            | T.Mfrac {num, den, linethickness, ...} =>
                let
                  val barOpt =
                    case linethickness of
                      NONE => NONE
                    | SOME (T.NamedSpace "thinmathspace") => SOME 0.24
                    | SOME (T.NamedSpace "mediummathspace") => SOME 0.48
                    | SOME (T.NamedSpace "thickmathspace") => SOME 0.96
                    | SOME l =>
                        let val v = T.lengthToPt {emPt = 12.0, exPt = 6.0, refPt = 0.48} l
                        in if Real.isFinite v andalso v >= 0.0 then SOME (Real.min (1000.0, v)) else NONE end
                in
                  FM.MFrac {num = sub num, den = sub den, barThickness = barOpt}
                end
            | T.Msqrt {children, ...} => FM.MSqrt {index = NONE, radicand = FM.MRow (List.map sub children)}
            | T.Mroot {base, index, ...} => FM.MSqrt {index = SOME (sub index), radicand = sub base}
            | T.Msub {base, sub = sb, ...} => FM.MScript {base = sub base, sub = SOME (sub sb), sup = NONE}
            | T.Msup {base, sup, ...} => FM.MScript {base = sub base, sub = NONE, sup = SOME (sub sup)}
            | T.Msubsup {base, sub = sb, sup, ...} => FM.MScript {base = sub base, sub = SOME (sub sb), sup = SOME (sub sup)}
            | T.Mmultiscripts {base, postScripts, ...} =>
                (case postScripts of
                   [] => sub base
                 | (sbOpt, spOpt) :: _ =>
                     FM.MScript {base = sub base, sub = Option.map sub sbOpt, sup = Option.map sub spOpt})
            | T.Munder {base, under, accentunder, ...} =>
                let
                  val uText = case under of T.Mo {parts, ...} => SOME (T.tokenText parts) | _ => NONE
                in
                  if accentunder = SOME true andalso (uText = SOME "_" orelse uText = SOME "\204\178") then
                    FM.MAccent {accent = "underline", wide = true, body = sub base}
                  else
                    FM.MScript {base = forceLimits (sub base), sub = SOME (sub under), sup = NONE}
                end
            | T.Mover {base, over, accent, ...} =>
                let
                  val oText = case over of T.Mo {parts, ...} => SOME (T.tokenText parts) | _ => NONE
                in
                  if accent = SOME true then
                    let
                      val accStr =
                        case oText of
                          SOME "\194\175" => "overline"
                        | SOME "\226\128\190" => "overline"
                        | SOME "\204\133" => "overline"
                        | SOME s => s
                        | NONE => "^"
                      val isWide = (accStr = "overline")
                    in FM.MAccent {accent = accStr, wide = isWide, body = sub base} end
                  else
                    FM.MScript {base = forceLimits (sub base), sub = NONE, sup = SOME (sub over)}
                end
            | T.Munderover {base, under, over, ...} =>
                FM.MScript {base = forceLimits (sub base), sub = SOME (sub under), sup = SOME (sub over)}
            | T.Mfenced {openDelim, closeDelim, separators, children, ...} =>
                let
                  val seps = splitUtf8NonWs separators
                  fun interleave (_, []) = []
                    | interleave (_, [x]) = [sub x]
                    | interleave ([], x :: xs) = sub x :: interleave ([], xs)
                    | interleave ([lastSep], x :: xs) = sub x :: FM.MPunct lastSep :: interleave ([lastSep], xs)
                    | interleave (s :: restSeps, x :: xs) = sub x :: FM.MPunct s :: interleave (restSeps, xs)
                  val body = FM.MRow (interleave (seps, children))
                  val l = Ascii.trim openDelim
                  val r = Ascii.trim closeDelim
                in
                  if l = "" andalso r = "" then body
                  else FM.MDelim {left = if l = "" then "." else l, right = if r = "" then "." else r, body = body}
                end
            | T.Mtable {rows, ...} =>
                let
                  fun rowCells (T.Mtr {cells, ...}) = List.map (fn T.Mtd {children, ...} => FM.MRow (List.map sub children)) cells
                    | rowCells (T.Mlabeledtr {cells, ...}) = List.map (fn T.Mtd {children, ...} => FM.MRow (List.map sub children)) cells
                in FM.MMatrix {left = "", right = "", rows = List.map rowCells rows} end
            | T.Mstyle {attrs, children} =>
                let val inner = FM.MRow (List.map sub children)
                in case #mathvariant attrs of SOME v => FM.MStyled (variantToStyle v, inner) | NONE => inner end
            | T.Mpadded {children, ...} => FM.MRow (List.map sub children)
            | T.Menclose {children, ...} => FM.MRow (List.map sub children)
            | T.Merror {children, ...} => FM.MRow (List.map sub children)
            | T.Mphantom _ => FM.MSpace 0.0
            | T.Maction {actiontype, selection, children, ...} =>
                let
                  val atLower = Ascii.toLower (Ascii.trim actiontype)
                  val pickIdx = if atLower = "tooltip" orelse atLower = "statusline" then 1 else selection
                in
                  if pickIdx >= 1 andalso pickIdx <= length children then sub (List.nth (children, pickIdx - 1))
                  else case children of x :: _ => sub x | [] => FM.MOrd ""
                end
            | T.Semantics {body, ...} => sub body
            | T.Cn _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Ci _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Cs _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Csymbol _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Capply _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Cbind _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Cbuiltin _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | T.Ccontainer _ => sub (MathmlContent.toPresentation MathmlLimits.defaults n)
            | _ => FM.MOrd ""
          end
    in conv 0 rootNode end
end
