(* MathmlLayout: W3C MathML Core + MathML 3.0 OpenType MATH layout engine
   (docs/plans/lib/mathml.md, M9).

   Implements: MATHML_LAYOUT *)
structure MathmlLayout :> MATHML_LAYOUT =
struct
  structure T = MathmlTypes
  structure OT = OpenTypeMath
  structure G = Geom2d

  type layout_config = {
    typeface : FontBook.typeface_pair,
    fontSizePt : real,
    maxWidthPt : real option,
    cssSheets : CssSheet.t list,
    defaultColor : Color.t,
    limits : MathmlLimits.limits
  }

  datatype prim =
      LGlyph of {
        font : OpenType.font, glyphId : int, codepoint : int option,
        sizePt : real, xPt : real, yPt : real, color : Color.t
      }
    | LRule of {xPt : real, yPt : real, widthPt : real, heightPt : real, color : Color.t}
    | LPath of {
        contours : G.segment list list, stroke : DrawPath.stroke_style option,
        strokeColor : Color.t option, fillColor : Color.t option
      }
    | LBackground of {xPt : real, yPt : real, widthPt : real, heightPt : real, color : Color.t}
    | LTag of {nodeId : int, role : string, xPt : real, yPt : real, widthPt : real, heightPt : real, children : prim list}

  type layout_box = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real,
    prims : prim list
  }

  val defaultConfig : layout_config = {
    typeface = FontBook.latinModernPair,
    fontSizePt = 12.0,
    maxWidthPt = NONE,
    cssSheets = [],
    defaultColor = Color.black,
    limits = MathmlLimits.defaults
  }

  val emptyBox : layout_box = {widthPt = 0.0, ascentPt = 0.0, descentPt = 0.0, italicCorrPt = 0.0, prims = []}

  fun shiftPrim (dx : real, dy : real) (p : prim) : prim =
    case p of
      LGlyph r => LGlyph {font = #font r, glyphId = #glyphId r, codepoint = #codepoint r, sizePt = #sizePt r, xPt = #xPt r + dx, yPt = #yPt r + dy, color = #color r}
    | LRule r => LRule {xPt = #xPt r + dx, yPt = #yPt r + dy, widthPt = #widthPt r, heightPt = #heightPt r, color = #color r}
    | LBackground r => LBackground {xPt = #xPt r + dx, yPt = #yPt r + dy, widthPt = #widthPt r, heightPt = #heightPt r, color = #color r}
    | LPath r =>
        let val m = G.translate (dx, dy)
        in LPath {
          contours = List.map (List.map (fn seg => G.transformSegment (m, seg))) (#contours r),
          stroke = #stroke r, strokeColor = #strokeColor r, fillColor = #fillColor r
        } end
    | LTag r => LTag {
        nodeId = #nodeId r, role = #role r, xPt = #xPt r + dx, yPt = #yPt r + dy,
        widthPt = #widthPt r, heightPt = #heightPt r,
        children = List.map (shiftPrim (dx, dy)) (#children r)
      }

  fun shiftBox (dx, dy, b : layout_box) : prim list =
    List.map (shiftPrim (dx, dy)) (#prims b)

  (* ---- Layout Context (8-state MathML Core style lattice + inheritance) ---- *)

  type ctx = {
    display : bool,
    cramped : bool,
    depth : int,
    sizePt : real,
    color : Color.t,
    variant : MathmlOpDict.math_variant option,
    dir : T.direction
  }

  fun scriptScale (mc : OT.math_constants, newDepth : int) : real =
    if newDepth <= 0 then 1.0
    else if newDepth = 1 then Real.fromInt (#scriptPercentScaleDown mc) / 100.0
    else Real.fromInt (#scriptScriptPercentScaleDown mc) / 100.0

  fun scriptCtx (baseSize : real, mc : OT.math_constants, c : ctx, cramped : bool) : ctx =
    let
      val nd = Int.min (2, #depth c + 1)
    in
      {
        display = false, cramped = cramped, depth = nd,
        sizePt = baseSize * scriptScale (mc, nd),
        color = #color c, variant = #variant c, dir = #dir c
      }
    end

  fun fracCtx (baseSize : real, mc : OT.math_constants, c : ctx, cramped : bool) : ctx =
    if #display c then
      {display = false, cramped = cramped, depth = #depth c, sizePt = #sizePt c, color = #color c, variant = #variant c, dir = #dir c}
    else scriptCtx (baseSize, mc, c, cramped)

  fun nodeTagName (n : T.node) : string =
    case n of
      T.Mi _ => "mi" | T.Mn _ => "mn" | T.Mo _ => "mo" | T.Mtext _ => "mtext"
    | T.Ms _ => "ms" | T.Mspace _ => "mspace" | T.Mrow _ => "mrow"
    | T.Mfrac _ => "mfrac" | T.Msqrt _ => "msqrt" | T.Mroot _ => "mroot"
    | T.Mstyle _ => "mstyle" | T.Merror _ => "merror" | T.Mpadded _ => "mpadded"
    | T.Mphantom _ => "mphantom" | T.Mfenced _ => "mfenced" | T.Menclose _ => "menclose"
    | T.Msub _ => "msub" | T.Msup _ => "msup" | T.Msubsup _ => "msubsup"
    | T.Munder _ => "munder" | T.Mover _ => "mover" | T.Munderover _ => "munderover"
    | T.Mmultiscripts _ => "mmultiscripts" | T.Mtable _ => "mtable"
    | T.Mstack _ => "mstack" | T.Mlongdiv _ => "mlongdiv" | T.Msgroup _ => "msgroup"
    | T.Msrow _ => "msrow" | T.Mscarries _ => "mscarries" | T.Mscarry _ => "mscarry"
    | T.Msline _ => "msline" | T.Maction _ => "maction" | T.Semantics _ => "semantics"
    | _ => "mrow"

  fun applyAttrsAndCss (cssCfgOpt : CssCascade.config option, tagName : string, baseSize : real, mc : OT.math_constants, c : ctx, a : T.common_attrs) : ctx * Color.t option =
    let
      val cssStyleOpt =
        case (cssCfgOpt, #style a) of
          (NONE, NONE) => NONE
        | (cfgOpt, stOpt) =>
            let
              val ccfg = Option.getOpt (cfgOpt, CssCascade.defaultMathmlConfig)
              fun optA (k, SOME v) = [XmlBuild.attr (k, v)] | optA (_, NONE) = []
              val attrs = optA ("id", #id a) @ optA ("class", #class a) @ optA ("style", stOpt)
              val xdoc = XmlBuild.doc (XmlBuild.el tagName attrs [])
              val vec = CssCascade.cascadeDocument ccfg xdoc
            in if Vector.length vec > 0 then SOME (Vector.sub (vec, 0)) else NONE end
      fun cssProp nm =
        case cssStyleOpt of
          NONE => NONE
        | SOME st => CssCascade.get (st, nm)
      val cssDisp =
        case cssProp "math-style" of
          SOME "normal" => SOME true
        | SOME "compact" => SOME false
        | _ => NONE
      val cssCol =
        case Option.mapPartial Color.parse (cssProp "color") of
          SOME cl => if #style a <> NONE orelse Option.isSome cssCfgOpt then
                       (* Distinguish explicit color from default initial black when inheriting *)
                       (case cssProp "color" of SOME "canvastext" => NONE | SOME "black" => if #style a <> NONE then SOME cl else NONE | _ => SOME cl)
                     else NONE
        | NONE => NONE
      val cssBg =
        case cssProp "background-color" of
          SOME "transparent" => NONE
        | SOME s => Color.parse s
        | NONE => NONE
      val cssDir =
        case cssProp "direction" of
          SOME "rtl" => SOME T.Rtl
        | SOME "ltr" => if Option.isSome (#style a) then SOME T.Ltr else NONE
        | _ => NONE
      val disp =
        case #displaystyle a of
          SOME b => b
        | NONE => Option.getOpt (cssDisp, #display c)
      val col =
        case Option.mapPartial Color.parse (#mathcolor a) of
          SOME cl => cl
        | NONE => Option.getOpt (cssCol, #color c)
      val bgCol =
        case Option.mapPartial Color.parse (#mathbackground a) of
          SOME cl => SOME cl
        | NONE => cssBg
      val v = case #mathvariant a of SOME mv => SOME mv | NONE => #variant c
      val dir =
        case #dir a of
          SOME d => d
        | NONE => Option.getOpt (cssDir, #dir c)
      val nd =
        case #scriptlevel a of
          NONE => #depth c
        | SOME s =>
            let val t = Ascii.trim s
            in
              if String.isPrefix "+" t then Int.max (0, #depth c + Option.getOpt (Int.fromString (String.extract (t, 1, NONE)), 0))
              else if String.isPrefix "-" t then Int.max (0, #depth c - Option.getOpt (Int.fromString (String.extract (t, 1, NONE)), 0))
              else Int.max (0, Option.getOpt (Int.fromString t, #depth c))
            end
      val sz0 = if nd <> #depth c then baseSize * scriptScale (mc, nd) else #sizePt c
      val sz =
        case #mathsize a of
          SOME l => Real.max (3.0, Real.min (256.0, T.lengthToPt {emPt = sz0, exPt = sz0 * 0.5, refPt = sz0} l))
        | NONE => sz0
    in ({display = disp, cramped = #cramped c, depth = nd, sizePt = sz, color = col, variant = v, dir = dir}, bgCol) end

  fun mirrorRtl (s : string) : string =
    case s of
      "(" => ")" | ")" => "(" | "[" => "]" | "]" => "[" | "{" => "}" | "}" => "{"
    | "<" => ">" | ">" => "<" | "\226\159\168" => "\226\159\169" | "\226\159\169" => "\226\159\168"
    | _ => s

  fun utf8CodePoints (s : string) : int list =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            NONE => lp (i + 1, acc)
          | SOME (cp, len) => lp (i + len, cp :: acc)
    in lp (0, []) end

  fun isSingleChar s = length (utf8CodePoints s) = 1

  fun layoutNode (book : FontBook.t, cfg : layout_config, initDisp : T.display_mode) (rootNode : T.node) : layout_box =
    let
      val baseSize = Real.max (4.0, Real.min (256.0, #fontSizePt cfg))
      val mathFont = FontBook.resolve (book, {
        families = [#mathFamily (#typeface cfg), "Latin Modern Math", "DejaVu Math TeX Gyre", "Noto Sans Math"],
        weight = 400, slant = FontBook.Upright, stretch = FontBook.NormalStretch, monospace = false
      })
      val proseFont = FontBook.resolve (book, #prose (#typeface cfg))
      val mt = OT.readMathTable mathFont
      val mc = OT.constants mt
      val upm = Real.fromInt (Int.max (1, #unitsPerEm (OpenType.metrics mathFont)))
      val nextTagId = ref 1
      val maxDepth = #maxDepth (#limits cfg)
      val cssCfgOpt : CssCascade.config option =
        if null (#cssSheets cfg) then NONE
        else
          let val dc = CssCascade.defaultMathmlConfig
          in SOME {
            registry = #registry dc, media = #media dc, matchEnv = #matchEnv dc,
            userAgentSheets = #userAgentSheets dc, authorSheets = #cssSheets cfg,
            importResolver = #importResolver dc, presAttrNames = #presAttrNames dc
          } end

      fun fuToPt (sizePt : real, fu : int) : real = Real.fromInt fu * sizePt / upm
      fun ptToFu (sizePt : real, pt : real) : int = Real.round (pt * upm / Real.max (1.0, sizePt))

      fun firstGlyphId [] = NONE
        | firstGlyphId (LGlyph {glyphId, ...} :: _) = SOME glyphId
        | firstGlyphId (LTag {children, ...} :: rest) = (case firstGlyphId children of SOME g => SOME g | NONE => firstGlyphId rest)
        | firstGlyphId (_ :: rest) = firstGlyphId rest

      fun lastGlyphId ps = firstGlyphId (List.rev ps)

      fun glyphMetrics (font : OpenType.font, gid : int, sizePt : real) : {adv : real, asc : real, desc : real} =
        let
          val m = OpenType.metrics font
          val fUpm = Real.fromInt (Int.max (1, #unitsPerEm m))
          val advFu = #advanceWidth (OpenType.horizontalMetric (font, gid))
          val adv = Real.fromInt advFu * sizePt / fUpm
          val (asc, desc) =
            (case #bbox (OpenTypeOutline.glyphOutline (font, gid)) of
               G.Box {minY, maxY, ...} =>
                 (Real.max (0.0, maxY * sizePt / fUpm),
                  Real.max (0.0, (~minY) * sizePt / fUpm))
             | G.EmptyBox =>
                 (Real.fromInt (#ascender m) * sizePt / fUpm * 0.72,
                  Real.fromInt (Int.abs (#descender m)) * sizePt / fUpm * 0.25))
            handle _ =>
              (Real.fromInt (#ascender m) * sizePt / fUpm * 0.72,
               Real.fromInt (Int.abs (#descender m)) * sizePt / fUpm * 0.25)
        in {adv = adv, asc = asc, desc = desc} end

      fun measureGlyphRun (font : OpenType.font, text : string, sizePt : real, col : Color.t) : layout_box =
        let
          val cps = utf8CodePoints text
          fun lp ([], x, maxA, maxD, lastIc, acc) =
                {widthPt = x, ascentPt = maxA, descentPt = maxD, italicCorrPt = lastIc, prims = List.rev acc}
            | lp (cp :: rest, x, maxA, maxD, _, acc) =
                (* Skip invisible operators U+2061..U+2064 *)
                if cp >= 0x2061 andalso cp <= 0x2064 then lp (rest, x, maxA, maxD, 0.0, acc)
                else
                  let
                    val (useFont, gid) =
                      case OpenType.glyphId (font, cp) of
                        SOME g => (font, g)
                      | NONE =>
                          let val fb = FontBook.resolveForCodepoint (book, FontBook.mathQuery, cp)
                          in (fb, Option.getOpt (OpenType.glyphId (fb, cp), 0)) end
                    val {adv, asc, desc} = glyphMetrics (useFont, gid, sizePt)
                    val ic =
                      case OT.italicCorrection (mt, gid) of
                        SOME v => fuToPt (sizePt, v)
                      | NONE => 0.0
                    val gPrim = LGlyph {
                      font = useFont, glyphId = gid, codepoint = SOME cp,
                      sizePt = sizePt, xPt = x, yPt = 0.0, color = col
                    }
                  in lp (rest, x + adv, Real.max (maxA, asc), Real.max (maxD, desc), ic, gPrim :: acc) end
        in lp (cps, 0.0, sizePt * 0.45, 0.0, 0.0, []) end

      (* Vertical or horizontal stretchy operator using OpenType MATH MathVariants + GlyphAssembly *)
      fun stretchOp (opText : string, isVert : bool, targetPt : real, c : ctx) : layout_box =
        let
          val cps = utf8CodePoints opText
          val baseBox = measureGlyphRun (mathFont, opText, #sizePt c, #color c)
        in
          case cps of
            [cp] =>
              (case OpenType.glyphId (mathFont, cp) of
                 NONE => baseBox
               | SOME baseGid =>
                   case OT.construction (mt, isVert, baseGid) of
                     NONE => baseBox
                   | SOME {variants, assembly} =>
                       let
                         val targetFu = Real.round (targetPt * upm / Real.max (1.0, #sizePt c))
                         (* First look for a discrete variant >= targetFu *)
                         fun findVar [] = NONE
                           | findVar (v :: vs) =
                               if #advanceMeasurement v >= targetFu then SOME v
                               else if null vs then SOME v
                               else findVar vs
                         val bestVar = findVar variants
                       in
                         case (bestVar, assembly) of
                           (SOME v, _) =>
                             if #advanceMeasurement v >= targetFu orelse not (Option.isSome assembly) then
                               let
                                 val g = #variantGlyph v
                                 val {adv, asc, desc} = glyphMetrics (mathFont, g, #sizePt c)
                                 val axisPt = fuToPt (#sizePt c, #axisHeight mc)
                                 val dy = if isVert then axisPt - (asc - desc) * 0.5 else 0.0
                                 val ic = case OT.italicCorrection (mt, g) of SOME k => fuToPt (#sizePt c, k) | NONE => 0.0
                               in
                                 {
                                   widthPt = adv,
                                   ascentPt = Real.max (0.0, asc + dy),
                                   descentPt = Real.max (0.0, desc - dy),
                                   italicCorrPt = ic,
                                   prims = [LGlyph {font = mathFont, glyphId = g, codepoint = SOME cp, sizePt = #sizePt c, xPt = 0.0, yPt = dy, color = #color c}]
                                 }
                               end
                             else
                               (* Multi-part GlyphAssembly *)
                               (case assembly of
                                  NONE => baseBox
                                | SOME {italicsCorrection, parts} =>
                                    if null parts then baseBox
                                    else
                                      let
                                        val mco = Real.fromInt (OT.minConnectorOverlap mt)
                                        val nonExt = List.filter (fn p => not (#isExtender p)) parts
                                        val exts = List.filter #isExtender parts
                                        val nonExtAdv = List.foldl (fn (p, a) => a + Real.fromInt (#fullAdvance p)) 0.0 nonExt
                                        val extAdv = List.foldl (fn (p, a) => a + Real.fromInt (#fullAdvance p)) 0.0 exts
                                        val k =
                                          if extAdv <= mco then 0
                                          else Int.min (32, Int.max (0, Real.ceil ((Real.fromInt targetFu - nonExtAdv) / Real.max (1.0, extAdv - mco))))
                                        val expanded = List.concat (List.map (fn p => if #isExtender p then List.tabulate (k, fn _ => p) else [p]) parts)
                                        val stepOverlap = mco
                                        fun placeParts ([], pos, maxW, acc) = (pos, maxW, List.rev acc)
                                          | placeParts (p :: ps, pos, maxW, acc) =
                                              let
                                                val fa = fuToPt (#sizePt c, #fullAdvance p)
                                                val {adv, ...} = glyphMetrics (mathFont, #glyph p, #sizePt c)
                                                val gp =
                                                  if isVert then LGlyph {font = mathFont, glyphId = #glyph p, codepoint = NONE, sizePt = #sizePt c, xPt = 0.0, yPt = pos, color = #color c}
                                                  else LGlyph {font = mathFont, glyphId = #glyph p, codepoint = NONE, sizePt = #sizePt c, xPt = pos, yPt = 0.0, color = #color c}
                                                val ov = if null ps then 0.0 else fuToPt (#sizePt c, Real.round stepOverlap)
                                              in placeParts (ps, pos + Real.max (0.1, fa - ov), Real.max (maxW, adv), gp :: acc) end
                                        val (spanPt, maxW, rawPrims) = placeParts (expanded, 0.0, 0.0, [])
                                        val axisPt = fuToPt (#sizePt c, #axisHeight mc)
                                      in
                                        if isVert then
                                          let val dy = axisPt - spanPt * 0.5
                                          in {widthPt = maxW, ascentPt = spanPt * 0.5 + axisPt, descentPt = Real.max (0.0, spanPt * 0.5 - axisPt),
                                              italicCorrPt = fuToPt (#sizePt c, italicsCorrection),
                                              prims = List.map (shiftPrim (0.0, dy)) rawPrims} end
                                        else
                                          {widthPt = spanPt, ascentPt = #sizePt c * 0.4, descentPt = 0.0,
                                           italicCorrPt = fuToPt (#sizePt c, italicsCorrection), prims = rawPrims}
                                      end)
                         | _ => baseBox
                       end)
          | _ => baseBox
        end

      fun wrapBgAndTag (role : string, a : T.common_attrs, b : layout_box) : layout_box =
        let
          val bgPrims =
            case Option.mapPartial Color.parse (#mathbackground a) of
              SOME bg => [LBackground {xPt = 0.0, yPt = ~(#descentPt b), widthPt = #widthPt b, heightPt = #ascentPt b + #descentPt b, color = bg}]
            | NONE => []
          val tid = !nextTagId
          val () = nextTagId := tid + 1
          val wrapped = LTag {
            nodeId = tid, role = role, xPt = 0.0, yPt = ~(#descentPt b),
            widthPt = #widthPt b, heightPt = #ascentPt b + #descentPt b,
            children = bgPrims @ #prims b
          }
        in {widthPt = #widthPt b, ascentPt = #ascentPt b, descentPt = #descentPt b, italicCorrPt = #italicCorrPt b, prims = [wrapped]} end

      fun withCssBg (NONE, b : layout_box) = b
        | withCssBg (SOME bg, b : layout_box) =
            let val r = LBackground {xPt = 0.0, yPt = ~(#descentPt b), widthPt = #widthPt b, heightPt = #ascentPt b + #descentPt b, color = bg}
            in {widthPt = #widthPt b, ascentPt = #ascentPt b, descentPt = #descentPt b, italicCorrPt = #italicCorrPt b, prims = r :: #prims b} end

      fun lineSegs (x1, y1, x2, y2) : G.segment list list =
        [[G.SegLine (G.pt (x1, y1), G.pt (x2, y2))]]

      fun strokeOf (w : real, col : Color.t, contours : G.segment list list) : prim =
        LPath {
          contours = contours,
          stroke = SOME {widthPt = w, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
          strokeColor = SOME col, fillColor = NONE
        }

      fun lay (depth : int, c0 : ctx, node : T.node) : layout_box =
        if depth > maxDepth then MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-DEPTH", "layout nesting depth exceeded")
        else
          let
            val a = T.attrsOf node
            val (c, cssBg) = applyAttrsAndCss (cssCfgOpt, nodeTagName node, baseSize, mc, c0, a)
            val sz = #sizePt c
            val axisPt = fuToPt (sz, #axisHeight mc)
            val ruleTh = Real.max (0.4, fuToPt (sz, #fractionRuleThickness mc))
            val rawBox =
            case node of
              T.Mi {parts, ...} =>
                let
                  val raw = T.tokenText parts
                  (* MathML Core section 3.2.1: single-character <mi> defaults to italic unless explicit mathvariant! *)
                  val effVar =
                    case #variant c of
                      SOME v => v
                    | NONE => if isSingleChar raw then MathmlOpDict.Italic else MathmlOpDict.Normal
                  val txt = MathmlOpDict.applyVariant (effVar, raw)
                in wrapBgAndTag ("mi", a, measureGlyphRun (mathFont, txt, sz, #color c)) end
            | T.Mn {parts, ...} =>
                let
                  val raw = T.tokenText parts
                  val txt = case #variant c of SOME v => MathmlOpDict.applyVariant (v, raw) | NONE => raw
                in wrapBgAndTag ("mn", a, measureGlyphRun (mathFont, txt, sz, #color c)) end
            | T.Mo {moAttrs, parts, ...} =>
                let
                  val raw0 = T.tokenText parts
                  val raw = if #dir c = T.Rtl then mirrorRtl raw0 else raw0
                  val form = Option.getOpt (#form moAttrs, MathmlOpDict.Infix)
                  val dict = MathmlOpDict.resolve (raw, form)
                  val isLarge = #display c andalso Option.getOpt (#largeop moAttrs, #largeop dict)
                  val box =
                    if isLarge then
                      stretchOp (raw, true, fuToPt (sz, #displayOperatorMinHeight mc), c)
                    else measureGlyphRun (mathFont, raw, sz, #color c)
                in wrapBgAndTag ("mo", a, box) end
            | T.Mtext {parts, ...} =>
                wrapBgAndTag ("mtext", a, measureGlyphRun (proseFont, T.tokenText parts, sz, #color c))
            | T.Ms {lquote, rquote, parts, ...} =>
                let val txt = Option.getOpt (lquote, "\"") ^ T.tokenText parts ^ Option.getOpt (rquote, "\"")
                in wrapBgAndTag ("ms", a, measureGlyphRun (proseFont, txt, sz, #color c)) end
            | T.Mspace {width, height, depth = dep, ...} =>
                let
                  val envL = {emPt = sz, exPt = sz * 0.5, refPt = sz}
                  val w = Real.max (0.0, Option.getOpt (Option.map (T.lengthToPt envL) width, 0.0))
                  val h = Real.max (0.0, Option.getOpt (Option.map (T.lengthToPt envL) height, 0.0))
                  val dp = Real.max (0.0, Option.getOpt (Option.map (T.lengthToPt envL) dep, 0.0))
                in wrapBgAndTag ("mspace", a, {widthPt = w, ascentPt = h, descentPt = dp, italicCorrPt = 0.0, prims = []}) end
            | T.Mrow {children, ...} =>
                layRow (depth + 1, "mrow", a, c, children)
            | T.Mstyle {children, ...} =>
                layRow (depth + 1, "mstyle", a, c, children)
            | T.Merror {children, ...} =>
                let
                  val inner = layRow (depth + 1, "merror-inner", T.emptyAttrs, c, children)
                  val pad = 2.0
                  val w = #widthPt inner + 2.0 * pad
                  val asc = #ascentPt inner + pad
                  val desc = #descentPt inner + pad
                  val red = Option.getOpt (Color.parse "#cc0000", #color c)
                  val pink = Option.getOpt (Color.parse "#fff0f0", Color.white)
                  val bg = LBackground {xPt = 0.0, yPt = ~desc, widthPt = w, heightPt = asc + desc, color = pink}
                  val border = strokeOf (0.75, red, DrawPath.rect {minX = 0.0, minY = ~desc, maxX = w, maxY = asc})
                in
                  wrapBgAndTag ("merror", a, {widthPt = w, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0,
                    prims = bg :: shiftBox (pad, 0.0, inner) @ [border]})
                end
            | T.Mphantom {children, ...} =>
                let val inner = layRow (depth + 1, "mphantom", T.emptyAttrs, c, children)
                in {widthPt = #widthPt inner, ascentPt = #ascentPt inner, descentPt = #descentPt inner, italicCorrPt = 0.0, prims = []} end
            | T.Mpadded {width, height, depth = dep, lspace, voffset, children, ...} =>
                let
                  val inner = layRow (depth + 1, "mpadded-inner", T.emptyAttrs, c, children)
                  fun evalDim (cur : real, dOpt : T.mpadded_dim option) : real =
                    case dOpt of
                      NONE => cur
                    | SOME {relative, value, refDim} =>
                        let
                          val rPt =
                            case refDim of
                              SOME T.RefWidth => #widthPt inner
                            | SOME T.RefHeight => #ascentPt inner
                            | SOME T.RefDepth => #descentPt inner
                            | NONE => cur
                          val delta = T.lengthToPt {emPt = sz, exPt = sz * 0.5, refPt = rPt} value
                        in
                          if relative > 0 then cur + delta
                          else if relative < 0 then cur - delta
                          else delta
                        end
                  val newW = Real.max (0.0, evalDim (#widthPt inner, width))
                  val newA = Real.max (0.0, evalDim (#ascentPt inner, height))
                  val newD = Real.max (0.0, evalDim (#descentPt inner, dep))
                  val dx = evalDim (0.0, lspace)
                  val dy = evalDim (0.0, voffset)
                in
                  wrapBgAndTag ("mpadded", a, {widthPt = newW, ascentPt = newA, descentPt = newD, italicCorrPt = 0.0,
                    prims = shiftBox (dx, dy, inner)})
                end
            | T.Mfenced _ => lay (depth + 1, c, MathmlXml.expandMfenced node)
            | T.Mfrac {num, den, linethickness, numalign, denomalign, bevelled, ...} =>
                let
                  val nc = fracCtx (baseSize, mc, c, #cramped c)
                  val dc = fracCtx (baseSize, mc, c, true)
                  val nb = lay (depth + 1, nc, num)
                  val db = lay (depth + 1, dc, den)
                in
                  if bevelled then
                    let
                      val slashH = Real.max (#ascentPt nb + #descentPt nb, #ascentPt db + #descentPt db) + sz * 0.3
                      val slashB = stretchOp ("/", true, slashH, c)
                      val ny = fuToPt (sz, #skewedFractionVerticalGap mc) * 0.5
                      val dy = ~ny
                      val gap = fuToPt (sz, #skewedFractionHorizontalGap mc) * 0.25
                      val xS = #widthPt nb + gap
                      val xD = xS + #widthPt slashB + gap
                    in
                      wrapBgAndTag ("mfrac", a, {
                        widthPt = xD + #widthPt db,
                        ascentPt = Real.max (#ascentPt nb + ny, Real.max (#ascentPt slashB, #ascentPt db + dy)),
                        descentPt = Real.max (#descentPt nb - ny, Real.max (#descentPt slashB, #descentPt db - dy)),
                        italicCorrPt = 0.0,
                        prims = shiftBox (0.0, ny, nb) @ shiftBox (xS, 0.0, slashB) @ shiftBox (xD, dy, db)
                      })
                    end
                  else
                    let
                      val th =
                        case linethickness of
                          NONE => ruleTh
                        | SOME l => Real.max (0.0, T.lengthToPt {emPt = sz, exPt = sz * 0.5, refPt = ruleTh} l)
                      val pad = sz * 0.1
                      val maxW = Real.max (#widthPt nb, #widthPt db)
                      val totW = maxW + 2.0 * pad
                      fun alignX (bw, alOpt) =
                        case Option.getOpt (alOpt, T.AlignCenter) of
                          T.AlignLeft => pad
                        | T.AlignRight => pad + (maxW - bw)
                        | T.AlignCenter => pad + (maxW - bw) * 0.5
                      val numGap = fuToPt (sz, if #display c then #fractionNumDisplayStyleGapMin mc else #fractionNumeratorGapMin mc)
                      val denGap = fuToPt (sz, if #display c then #fractionDenomDisplayStyleGapMin mc else #fractionDenominatorGapMin mc)
                      val numShift0 = fuToPt (sz, if #display c then #fractionNumeratorDisplayStyleShiftUp mc else #fractionNumeratorShiftUp mc)
                      val denShift0 = fuToPt (sz, if #display c then #fractionDenominatorDisplayStyleShiftDown mc else #fractionDenominatorShiftDown mc)
                      val numY = Real.max (numShift0, axisPt + th * 0.5 + numGap + #descentPt nb)
                      val denY = ~(Real.max (denShift0, #ascentPt db + denGap + th * 0.5 - axisPt))
                      val barPrims =
                        if th <= 0.001 then []
                        else [LRule {xPt = pad * 0.5, yPt = axisPt - th * 0.5, widthPt = maxW + pad, heightPt = th, color = #color c}]
                    in
                      wrapBgAndTag ("mfrac", a, {
                        widthPt = totW,
                        ascentPt = numY + #ascentPt nb,
                        descentPt = Real.max (0.0, ~denY + #descentPt db),
                        italicCorrPt = 0.0,
                        prims = shiftBox (alignX (#widthPt nb, numalign), numY, nb)
                                @ barPrims
                                @ shiftBox (alignX (#widthPt db, denomalign), denY, db)
                      })
                    end
                end
            | T.Msqrt {children, ...} => layRadical (depth + 1, "msqrt", a, c, children, NONE)
            | T.Mroot {base, index, ...} => layRadical (depth + 1, "mroot", a, c, [base], SOME index)
            | T.Msub {base, sub, ...} => layScripts (depth + 1, "msub", a, c, base, [(SOME sub, NONE)], [])
            | T.Msup {base, sup, ...} => layScripts (depth + 1, "msup", a, c, base, [(NONE, SOME sup)], [])
            | T.Msubsup {base, sub, sup, ...} => layScripts (depth + 1, "msubsup", a, c, base, [(SOME sub, SOME sup)], [])
            | T.Mmultiscripts {base, postScripts, preScripts, ...} =>
                layScripts (depth + 1, "mmultiscripts", a, c, base, postScripts, preScripts)
            | T.Munder {base, under, ...} => layUnderOver (depth + 1, "munder", a, c, base, SOME under, NONE, false)
            | T.Mover {base, over, accent, ...} => layUnderOver (depth + 1, "mover", a, c, base, NONE, SOME over, accent = SOME true)
            | T.Munderover {base, under, over, accent, ...} => layUnderOver (depth + 1, "munderover", a, c, base, SOME under, SOME over, accent = SOME true)
            | T.Menclose {notations, children, ...} => layEnclose (depth + 1, a, c, notations, children)
            | T.Mtable {tableAttrs, rows, ...} => layTable (depth + 1, a, c, tableAttrs, rows)
            | T.Mstack {children, ...} => layStack (depth + 1, "mstack", a, c, children)
            | T.Mlongdiv {divisor, result, stackRows, ...} =>
                let
                  val divB = lay (depth + 1, c, divisor)
                  val resB = lay (depth + 1, c, result)
                  val stkB = layStack (depth + 1, "mlongdiv-stack", T.emptyAttrs, c, stackRows)
                  val gap = sz * 0.25
                  val w = #widthPt divB + gap + Real.max (#widthPt resB, #widthPt stkB)
                  val barY = #ascentPt stkB + sz * 0.12
                  val resY = barY + ruleTh + sz * 0.1 + #descentPt resB
                  val xStk = #widthPt divB + gap
                  val arc = strokeOf (ruleTh, #color c, lineSegs (xStk - gap * 0.3, ~(#descentPt divB), xStk, barY))
                  val topBar = LRule {xPt = xStk, yPt = barY, widthPt = Real.max (#widthPt resB, #widthPt stkB), heightPt = ruleTh, color = #color c}
                in
                  wrapBgAndTag ("mlongdiv", a, {
                    widthPt = w, ascentPt = resY + #ascentPt resB, descentPt = Real.max (#descentPt divB, #descentPt stkB),
                    italicCorrPt = 0.0,
                    prims = shiftBox (0.0, 0.0, divB) @ [arc, topBar] @ shiftBox (xStk, resY, resB) @ shiftBox (xStk, 0.0, stkB)
                  })
                end
            | T.Msgroup {children, ...} => layStack (depth + 1, "msgroup", a, c, children)
            | T.Msrow {children, ...} => layRow (depth + 1, "msrow", a, c, children)
            | T.Mscarries {children, ...} =>
                layRow (depth + 1, "mscarries", a, scriptCtx (baseSize, mc, c, false), children)
            | T.Mscarry {children, ...} =>
                layRow (depth + 1, "mscarry", a, scriptCtx (baseSize, mc, c, false), children)
            | T.Msline {length = lenOpt, mslineThickness, ...} =>
                let
                  val w = Real.fromInt (Option.getOpt (lenOpt, 3)) * sz * 0.6
                  val th = case mslineThickness of SOME l => T.lengthToPt {emPt = sz, exPt = sz * 0.5, refPt = ruleTh} l | NONE => ruleTh
                in wrapBgAndTag ("msline", a, {widthPt = w, ascentPt = th, descentPt = 0.0, italicCorrPt = 0.0,
                    prims = [LRule {xPt = 0.0, yPt = 0.0, widthPt = w, heightPt = th, color = #color c}]}) end
            | T.Maction {selection, children, ...} =>
                if selection >= 1 andalso selection <= length children then lay (depth + 1, c, List.nth (children, selection - 1))
                else (case children of x :: _ => lay (depth + 1, c, x) | [] => emptyBox)
            | T.Semantics {body, ...} => lay (depth + 1, c, body)
            | T.Maligngroup _ => emptyBox
            | T.Malignmark _ => emptyBox
            | T.RawElem _ => emptyBox
            | contentNode =>
                (* Content MathML automatically rendered via W3C ctop! *)
                lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) contentNode)
          in
            if Option.isSome (#mathbackground a) then rawBox else withCssBg (cssBg, rawBox)
          end

      and layRow (depth : int, role : string, a : T.common_attrs, c : ctx, rawChildren : T.node list) : layout_box =
        let
          val children = if #dir c = T.Rtl then List.rev rawChildren else rawChildren
          val count = length children
          (* Pass 1: lay out non-stretchy children to determine target vertical stretch height *)
          fun isVertStretchy (T.Mo {moAttrs, parts, ...}, idx) =
                let val d = MathmlOpDict.resolve (T.tokenText parts, Option.getOpt (#form moAttrs, MathmlOpDict.inferForm {index = idx, count = count}))
                in Option.getOpt (#stretchy moAttrs, #stretchy d) andalso not (#accent d) end
            | isVertStretchy _ = false
          val firstPass = List.tabulate (count, fn i =>
            let val ch = List.nth (children, i)
            in if isVertStretchy (ch, i) then NONE else SOME (lay (depth + 1, c, ch)) end)
          val maxNonStretchAsc = List.foldl (fn (SOME b, m) => Real.max (m, #ascentPt b) | (NONE, m) => m) (#sizePt c * 0.5) firstPass
          val maxNonStretchDesc = List.foldl (fn (SOME b, m) => Real.max (m, #descentPt b) | (NONE, m) => m) (#sizePt c * 0.15) firstPass
          val targetH = maxNonStretchAsc + maxNonStretchDesc

          (* Pass 2: measure each item with Operator Dictionary lspace/rspace and linebreak hints *)
          val items = List.tabulate (count, fn i =>
            let val ch = List.nth (children, i)
            in
              case ch of
                T.Mo {moAttrs, parts, ...} =>
                  let
                    val raw0 = T.tokenText parts
                    val raw = if #dir c = T.Rtl then mirrorRtl raw0 else raw0
                    val form = Option.getOpt (#form moAttrs, MathmlOpDict.inferForm {index = i, count = count})
                    val dict = MathmlOpDict.resolve (raw, form)
                    val envL = {emPt = #sizePt c, exPt = #sizePt c * 0.5, refPt = #sizePt c}
                    val ls = if #depth c > 0 then 0.0
                             else Option.getOpt (Option.map (T.lengthToPt envL) (#lspace moAttrs), MathmlOpDict.mathspaceEm (#lspace dict) * #sizePt c)
                    val rs = if #depth c > 0 then 0.0
                             else Option.getOpt (Option.map (T.lengthToPt envL) (#rspace moAttrs), MathmlOpDict.mathspaceEm (#rspace dict) * #sizePt c)
                    val b =
                      case List.nth (firstPass, i) of
                        SOME bx => bx
                      | NONE => stretchOp (raw, true, targetH, c)
                    val lb = #linebreak moAttrs
                    val canBreak = lb <> SOME "nobreak" andalso lb <> SOME "badbreak"
                    val forceBreak = lb = SOME "newline"
                  in (ls, rs, b, canBreak, forceBreak) end
              | _ => (0.0, 0.0, Option.getOpt (List.nth (firstPass, i), emptyBox), false, false)
            end)

          fun buildLine (lineItems : (real * real * layout_box * bool * bool) list) : layout_box =
            let
              fun lp ([], x, ma, md, acc) = {widthPt = x, ascentPt = ma, descentPt = md, italicCorrPt = 0.0, prims = List.rev acc}
                | lp ((ls, rs, b, _, _) :: rest, x, ma, md, acc) =
                    let val x0 = x + ls
                    in lp (rest, x0 + #widthPt b + rs, Real.max (ma, #ascentPt b), Real.max (md, #descentPt b), List.revAppend (shiftBox (x0, 0.0, b), acc)) end
            in lp (lineItems, 0.0, 0.0, 0.0, []) end

          val hasForceBreak = List.exists (fn (_, _, _, _, fb) => fb) items
          val breakLimit = if depth <= 2 then #maxWidthPt cfg else NONE
          val resultBox =
            case (breakLimit, hasForceBreak) of
              (NONE, false) => buildLine items
            | _ =>
                let
                  val limW = Option.getOpt (breakLimit, 1e9)
                  fun split ([], cur, _, acc) = List.rev (if null cur then acc else List.rev cur :: acc)
                    | split ((it as (ls, rs, b, canB, forceB)) :: rest, cur, curW, acc) =
                        let val itW = ls + #widthPt b + rs
                        in
                          if forceB andalso not (null cur) then
                            split (rest, [it], itW, List.rev cur :: acc)
                          else if canB andalso not (null cur) andalso curW + itW > limW then
                            split (rest, [it], itW, List.rev cur :: acc)
                          else split (rest, it :: cur, curW + itW, acc)
                        end
                  val lines = List.map buildLine (split (items, [], 0.0, []))
                in
                  case lines of
                    [] => emptyBox
                  | [single] => single
                  | first :: more =>
                      let
                        val lineGap = #sizePt c * 0.35
                        fun stack ([], _, maxW, totD, acc) =
                              {widthPt = maxW, ascentPt = #ascentPt first, descentPt = totD, italicCorrPt = 0.0, prims = List.rev acc}
                          | stack (lb :: lbs, prevBot, maxW, _, acc) =
                              let val y = prevBot - lineGap - #ascentPt lb
                                  val newBot = y - #descentPt lb
                              in stack (lbs, newBot, Real.max (maxW, #widthPt lb), Real.max (0.0, ~newBot), List.revAppend (shiftBox (0.0, y, lb), acc)) end
                      in stack (more, ~(#descentPt first), #widthPt first, #descentPt first, List.rev (#prims first)) end
                end
        in wrapBgAndTag (role, a, resultBox) end

      and layRadical (depth, role, a, c, radKids, idxOpt) : layout_box =
        let
          val sz = #sizePt c
          val radC : ctx = {display = #display c, cramped = true, depth = #depth c, sizePt = sz, color = #color c, variant = #variant c, dir = #dir c}
          val bodyB = layRow (depth + 1, role ^ "-body", T.emptyAttrs, radC, radKids)
          val gap = fuToPt (sz, if #display c then #radicalDisplayStyleVerticalGap mc else #radicalVerticalGap mc)
          val th = Real.max (0.4, fuToPt (sz, #radicalRuleThickness mc))
          val extra = fuToPt (sz, #radicalExtraAscender mc)
          val topY = #ascentPt bodyB + gap + th
          val radH = topY + #descentPt bodyB
          val surdB = stretchOp ("\226\136\154", true, radH, c)
          val surdW = Real.max (#widthPt surdB, sz * 0.55)
          val (idxPrims, idxW, idxAsc) =
            case idxOpt of
              NONE => ([], 0.0, 0.0)
            | SOME idxNode =>
                let
                  val ic = {display = false, cramped = false, depth = 2, sizePt = baseSize * scriptScale (mc, 2),
                            color = #color c, variant = #variant c, dir = #dir c}
                  val ib = lay (depth + 1, ic, idxNode)
                  val kb = fuToPt (sz, #radicalKernBeforeDegree mc)
                  val ka = fuToPt (sz, #radicalKernAfterDegree mc)
                  val raiseY = (Real.fromInt (#radicalDegreeBottomRaisePercent mc) / 100.0) * radH - #descentPt bodyB
                  val w = Real.max (0.0, kb + #widthPt ib + ka)
                in (shiftBox (kb, raiseY + #descentPt ib, ib), w, raiseY + #ascentPt ib + #descentPt ib) end
          val xBody = idxW + surdW
          val vinc = LRule {xPt = xBody - th * 0.5, yPt = topY - th, widthPt = #widthPt bodyB + sz * 0.08, heightPt = th, color = #color c}
        in
          wrapBgAndTag (role, a, {
            widthPt = xBody + #widthPt bodyB + sz * 0.08,
            ascentPt = Real.max (topY + extra, Real.max (#ascentPt surdB, idxAsc)),
            descentPt = Real.max (#descentPt bodyB, #descentPt surdB),
            italicCorrPt = 0.0,
            prims = idxPrims @ shiftBox (idxW, 0.0, surdB) @ [vinc] @ shiftBox (xBody, 0.0, bodyB)
          })
        end

      and layScripts (depth, role, a, c, baseNode, postPairs, prePairs) : layout_box =
        let
          val sz = #sizePt c
          val baseB = lay (depth + 1, c, baseNode)
          val subC = scriptCtx (baseSize, mc, c, true)
          val supC = scriptCtx (baseSize, mc, c, #cramped c)
          val subShift0 = fuToPt (sz, #subscriptShiftDown mc)
          val supShift0 = fuToPt (sz, if #cramped c then #superscriptShiftUpCramped mc else #superscriptShiftUp mc)
          val gapMin = fuToPt (sz, #subSuperscriptGapMin mc)
          val afterSp = fuToPt (sz, #spaceAfterScript mc)

          val baseLastGid = lastGlyphId (#prims baseB)
          val baseFirstGid = firstGlyphId (#prims baseB)

          fun cornerKern (gidOpt : int option, corner : OT.math_kern_corner, yPt : real) : real =
            case gidOpt of
              NONE => 0.0
            | SOME gid => fuToPt (sz, OT.kern (mt, gid, corner, ptToFu (sz, yPt)))

          fun layoutPair (isPre : bool, sbOpt, spOpt, baseAsc, baseDesc, ic) : layout_box =
            let
              val sbB = Option.map (fn n => lay (depth + 1, subC, n)) sbOpt
              val spB = Option.map (fn n => lay (depth + 1, supC, n)) spOpt
              val (subY, supY) =
                case (sbB, spB) of
                  (SOME sb, SOME sp) =>
                    let
                      val u0 = Real.max (supShift0, Real.max (baseAsc - fuToPt (sz, #superscriptBaselineDropMax mc), fuToPt (sz, #superscriptBottomMin mc) + #descentPt sp))
                      val v0 = Real.max (subShift0, Real.max (baseDesc + fuToPt (sz, #subscriptBaselineDropMin mc), #ascentPt sb - fuToPt (sz, #subscriptTopMax mc)))
                      val curGap = (u0 - #descentPt sp) - (~v0 + #ascentPt sb)
                      val adj = if curGap < gapMin then (gapMin - curGap) * 0.5 else 0.0
                    in (~(v0 + adj), u0 + adj) end
                | (SOME sb, NONE) =>
                    (~(Real.max (subShift0, Real.max (baseDesc + fuToPt (sz, #subscriptBaselineDropMin mc), #ascentPt sb - fuToPt (sz, #subscriptTopMax mc)))), 0.0)
                | (NONE, SOME sp) =>
                    (0.0, Real.max (supShift0, Real.max (baseAsc - fuToPt (sz, #superscriptBaselineDropMax mc), fuToPt (sz, #superscriptBottomMin mc) + #descentPt sp)))
                | (NONE, NONE) => (0.0, 0.0)
              val subK =
                case sbB of
                  NONE => 0.0
                | SOME sb =>
                    if isPre then cornerKern (baseFirstGid, OT.KernBottomLeft, subY + #ascentPt sb)
                    else cornerKern (baseLastGid, OT.KernBottomRight, subY + #ascentPt sb)
              val supK =
                case spB of
                  NONE => 0.0
                | SOME sp =>
                    if isPre then cornerKern (baseFirstGid, OT.KernTopLeft, supY - #descentPt sp)
                    else cornerKern (baseLastGid, OT.KernTopRight, supY - #descentPt sp)
              val subX = if isPre then 0.0 else subK
              val supX = if isPre then 0.0 else ic + supK
              val w = Real.max (0.0, Real.max (Option.getOpt (Option.map (fn sb => subX + #widthPt sb) sbB, 0.0),
                                               Option.getOpt (Option.map (fn sp => supX + #widthPt sp) spB, 0.0))) + afterSp
              val asc = Real.max (0.0, Option.getOpt (Option.map (fn sp => supY + #ascentPt sp) spB, 0.0))
              val desc = Real.max (0.0, Option.getOpt (Option.map (fn sb => ~subY + #descentPt sb) sbB, 0.0))
              val ps =
                (case sbB of SOME sb => shiftBox (subX, subY, sb) | NONE => [])
                @ (case spB of SOME sp => shiftBox (supX, supY, sp) | NONE => [])
            in {widthPt = w, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0, prims = ps} end

          val preBoxes = List.map (fn (sb, sp) => layoutPair (true, sb, sp, #ascentPt baseB, #descentPt baseB, 0.0)) prePairs
          val postBoxes = List.map (fn (sb, sp) => layoutPair (false, sb, sp, #ascentPt baseB, #descentPt baseB, #italicCorrPt baseB)) postPairs
          val all = preBoxes @ [baseB] @ postBoxes
          fun concatH ([], x, ma, md, acc) = {widthPt = x, ascentPt = ma, descentPt = md, italicCorrPt = 0.0, prims = List.rev acc}
            | concatH (b :: bs, x, ma, md, acc) =
                concatH (bs, x + #widthPt b, Real.max (ma, #ascentPt b), Real.max (md, #descentPt b), List.revAppend (shiftBox (x, 0.0, b), acc))
        in wrapBgAndTag (role, a, concatH (all, 0.0, 0.0, 0.0, [])) end

      and layUnderOver (depth, role, a, c, baseNode, underOpt, overOpt, isAccent) : layout_box =
        let
          (* Check movablelimits: in inline mode, movablelimits largeops behave like msub/msup/msubsup! *)
          val movable =
            not (#display c) andalso
            (case baseNode of
               T.Mo {moAttrs, parts, ...} =>
                 let val d = MathmlOpDict.resolve (T.tokenText parts, MathmlOpDict.Prefix)
                 in Option.getOpt (#movablelimits moAttrs, #movablelimits d) end
             | _ => false)
        in
          if movable then layScripts (depth, role, a, c, baseNode, [(underOpt, overOpt)], [])
          else
            let
              val sz = #sizePt c
              val baseB = lay (depth + 1, c, baseNode)
              val sc = scriptCtx (baseSize, mc, c, true)
              fun layStretchable (opt : T.node option) =
                case opt of
                  NONE => NONE
                | SOME (T.Mo {moAttrs, parts, ...}) =>
                    let
                      val s = T.tokenText parts
                      val d = MathmlOpDict.resolve (s, MathmlOpDict.Postfix)
                    in
                      if Option.getOpt (#stretchy moAttrs, #stretchy d) then SOME (stretchOp (s, false, #widthPt baseB, sc))
                      else SOME (lay (depth + 1, sc, T.Mo {attrs = T.emptyAttrs, moAttrs = moAttrs, parts = parts}))
                    end
                | SOME n => SOME (lay (depth + 1, sc, n))
              val underB = layStretchable underOpt
              val overB = layStretchable overOpt
              val maxW = Real.max (#widthPt baseB, Real.max (Option.getOpt (Option.map #widthPt underB, 0.0), Option.getOpt (Option.map #widthPt overB, 0.0)))
              val uGap = fuToPt (sz, if isAccent then #overbarVerticalGap mc * 1 div 2 else #upperLimitGapMin mc)
              val lGap = fuToPt (sz, #lowerLimitGapMin mc)
              val overY = case overB of SOME ob => #ascentPt baseB + uGap + #descentPt ob | NONE => 0.0
              val underY = case underB of SOME ub => ~(#descentPt baseB + lGap + #ascentPt ub) | NONE => 0.0
              val asc = case overB of SOME ob => overY + #ascentPt ob | NONE => #ascentPt baseB
              val desc = case underB of SOME ub => ~underY + #descentPt ub | NONE => #descentPt baseB
              val ps =
                shiftBox ((maxW - #widthPt baseB) * 0.5, 0.0, baseB)
                @ (case overB of SOME ob => shiftBox ((maxW - #widthPt ob) * 0.5, overY, ob) | NONE => [])
                @ (case underB of SOME ub => shiftBox ((maxW - #widthPt ub) * 0.5, underY, ub) | NONE => [])
            in wrapBgAndTag (role, a, {widthPt = maxW, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0, prims = ps}) end
        end

      and layEnclose (depth, a, c, notations, children) : layout_box =
        let
          val sz = #sizePt c
          val inner = layRow (depth + 1, "menclose-inner", T.emptyAttrs, c, children)
          val pad = sz * 0.2
          val w = #widthPt inner + 2.0 * pad
          val asc = #ascentPt inner + pad
          val desc = #descentPt inner + pad
          val th = Real.max (0.5, fuToPt (sz, #fractionRuleThickness mc))
          val col = #color c
          val decors = List.concat (List.map (fn not0 =>
            case not0 of
              T.EnclBox => [strokeOf (th, col, DrawPath.rect {minX = 0.0, minY = ~desc, maxX = w, maxY = asc})]
            | T.EnclRoundedbox => [strokeOf (th, col, DrawPath.roundedRect ({minX = 0.0, minY = ~desc, maxX = w, maxY = asc}, sz * 0.2, sz * 0.2))]
            | T.EnclCircle => [strokeOf (th, col, DrawPath.ellipse (G.pt (w * 0.5, (asc - desc) * 0.5), w * 0.55, (asc + desc) * 0.55))]
            | T.EnclLeft => [strokeOf (th, col, lineSegs (0.0, ~desc, 0.0, asc))]
            | T.EnclRight => [strokeOf (th, col, lineSegs (w, ~desc, w, asc))]
            | T.EnclTop => [strokeOf (th, col, lineSegs (0.0, asc, w, asc))]
            | T.EnclBottom => [strokeOf (th, col, lineSegs (0.0, ~desc, w, ~desc))]
            | T.EnclUpdiagonalstrike => [strokeOf (th, col, lineSegs (0.0, ~desc, w, asc))]
            | T.EnclDowndiagonalstrike => [strokeOf (th, col, lineSegs (0.0, asc, w, ~desc))]
            | T.EnclVerticalstrike => [strokeOf (th, col, lineSegs (w * 0.5, ~desc, w * 0.5, asc))]
            | T.EnclHorizontalstrike => [strokeOf (th, col, lineSegs (0.0, (asc - desc) * 0.5, w, (asc - desc) * 0.5))]
            | T.EnclActuarial => [strokeOf (th, col, lineSegs (0.0, asc, w, asc)), strokeOf (th, col, lineSegs (w, ~desc, w, asc))]
            | T.EnclMadruwb => [strokeOf (th, col, lineSegs (0.0, ~desc, w, ~desc)), strokeOf (th, col, lineSegs (w, ~desc, w, asc))]
            | T.EnclLongdiv => [strokeOf (th, col, lineSegs (0.0, ~desc, pad * 0.7, asc)), strokeOf (th, col, lineSegs (pad * 0.7, asc, w, asc))]
            | T.EnclRadical => [strokeOf (th, col, lineSegs (0.0, 0.0, pad * 0.4, ~desc)), strokeOf (th, col, lineSegs (pad * 0.4, ~desc, pad * 0.9, asc)), strokeOf (th, col, lineSegs (pad * 0.9, asc, w, asc))]
            | T.EnclPhasorangle => [strokeOf (th, col, lineSegs (0.0, ~desc, w, ~desc)), strokeOf (th, col, lineSegs (0.0, ~desc, pad, asc))]
            | T.EnclNortheastarrow => [strokeOf (th, col, lineSegs (0.0, ~desc, w, asc)), strokeOf (th, col, lineSegs (w - 3.0, asc, w, asc)), strokeOf (th, col, lineSegs (w, asc - 3.0, w, asc))]
            | T.EnclUpdiagonalarrow => [strokeOf (th, col, lineSegs (0.0, ~desc, w, asc)), strokeOf (th, col, lineSegs (w - 3.0, asc, w, asc)), strokeOf (th, col, lineSegs (w, asc - 3.0, w, asc))]
            | T.EnclCustom _ => []) notations)
        in
          wrapBgAndTag ("menclose", a, {widthPt = w, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0,
            prims = shiftBox (pad, 0.0, inner) @ decors})
        end

      and layTable (depth, a, c, ta : T.mtable_attrs, rows : T.mtable_row list) : layout_box =
        let
          val sz = #sizePt c
          val cellC : ctx = {
            display = Option.getOpt (#displaystyle ta, false), cramped = false, depth = #depth c,
            sizePt = sz, color = #color c, variant = #variant c, dir = #dir c
          }
          fun rowCells (T.Mtr {cells, ...}) = cells
            | rowCells (T.Mlabeledtr {cells, ...}) = cells
          val grid = List.map (fn r => List.map (fn T.Mtd {children, columnalign, ...} =>
            (layRow (depth + 1, "mtd", T.emptyAttrs, cellC, children), columnalign)) (rowCells r)) rows
          val nCols = List.foldl (fn (r, m) => Int.max (m, length r)) 0 grid
          val colWidths = List.tabulate (nCols, fn j =>
            List.foldl (fn (r, m) => if j < length r then Real.max (m, #widthPt (#1 (List.nth (r, j)))) else m) 0.0 grid)
          val colGap = sz * 0.8
          val rowGap = sz * 0.4
          val pad = if #frame ta = T.LineNone then 0.0 else sz * 0.3
          val totW = 2.0 * pad + List.foldl (op +) 0.0 colWidths + Real.fromInt (Int.max (0, nCols - 1)) * colGap
          val rowMetrics = List.map (fn r =>
            let
              val ma = List.foldl (fn ((b, _), m) => Real.max (m, #ascentPt b)) (sz * 0.6) r
              val md = List.foldl (fn ((b, _), m) => Real.max (m, #descentPt b)) (sz * 0.2) r
            in (ma, md) end) grid
          val totH = 2.0 * pad + List.foldl (fn ((a0, d0), s) => s + a0 + d0) 0.0 rowMetrics + Real.fromInt (Int.max (0, length rows - 1)) * rowGap
          val axisPt = fuToPt (sz, #axisHeight mc)
          val topY = axisPt + totH * 0.5
          val botY = axisPt - totH * 0.5

          fun placeRows ([], _, _, acc) = List.rev acc
            | placeRows ((r :: rs), ((ra, rd) :: rms), curTop, acc) =
                let
                  val baseY = curTop - ra
                  fun placeCols ([], _, _, rAcc) = rAcc
                    | placeCols (((b, caOpt) :: cs), (cw :: cws), cx, rAcc) =
                        let
                          val al = Option.getOpt (caOpt, T.AlignCenter)
                          val dx = case al of T.AlignLeft => cx | T.AlignRight => cx + (cw - #widthPt b) | T.AlignCenter => cx + (cw - #widthPt b) * 0.5
                        in placeCols (cs, cws, cx + cw + colGap, List.revAppend (shiftBox (dx, baseY, b), rAcc)) end
                    | placeCols _ = acc
                  val rowPrims = placeCols (r, colWidths, pad, [])
                in placeRows (rs, rms, curTop - (ra + rd) - rowGap, List.revAppend (rowPrims, acc)) end
            | placeRows _ = []

          val cellPrims = placeRows (grid, rowMetrics, topY - pad, [])
          val framePrims =
            if #frame ta = T.LineNone then []
            else [strokeOf (0.6, #color c, DrawPath.rect {minX = 0.0, minY = botY, maxX = totW, maxY = topY})]
        in
          wrapBgAndTag ("mtable", a, {widthPt = totW, ascentPt = Real.max (0.0, topY), descentPt = Real.max (0.0, ~botY),
            italicCorrPt = 0.0, prims = cellPrims @ framePrims})
        end

      and layStack (depth, role, a, c, rows : T.node list) : layout_box =
        let
          val sz = #sizePt c
          val boxes = List.map (fn r => lay (depth + 1, c, r)) rows
          val maxW = List.foldl (fn (b, m) => Real.max (m, #widthPt b)) 0.0 boxes
          val gap = sz * 0.25
          val totH = List.foldl (fn (b, s) => s + #ascentPt b + #descentPt b) 0.0 boxes + Real.fromInt (Int.max (0, length boxes - 1)) * gap
          fun place ([], _, acc) = List.rev acc
            | place (b :: bs, curTop, acc) =
                let val baseY = curTop - #ascentPt b
                    val dx = maxW - #widthPt b (* right-aligned elementary arithmetic! *)
                in place (bs, curTop - (#ascentPt b + #descentPt b) - gap, List.revAppend (shiftBox (dx, baseY, b), acc)) end
          val topY = totH * 0.5 + fuToPt (sz, #axisHeight mc)
        in
          wrapBgAndTag (role, a, {widthPt = maxW, ascentPt = Real.max (0.0, topY), descentPt = Real.max (0.0, totH - topY),
            italicCorrPt = 0.0, prims = place (boxes, topY, [])})
        end

      val initCtx : ctx = {
        display = (initDisp = T.Block), cramped = false, depth = 0,
        sizePt = baseSize, color = #defaultColor cfg, variant = NONE, dir = T.Ltr
      }
    in lay (0, initCtx, rootNode) end

  fun layout (book : FontBook.t, cfg : layout_config) (doc : T.document) : layout_box =
    let
      val rootColor =
        case Option.mapPartial Color.parse (#mathcolor (#attrs doc)) of
          SOME cl => cl
        | NONE => #defaultColor cfg
      val effCfg : layout_config = {
        typeface = #typeface cfg, fontSizePt = #fontSizePt cfg,
        maxWidthPt = #maxWidthPt cfg, cssSheets = #cssSheets cfg,
        defaultColor = rootColor, limits = #limits cfg
      }
      val wrapped =
        case #body doc of
          [single] => single
        | many => T.Mrow {attrs = #attrs doc, children = many}
    in layoutNode (book, effCfg, #display doc) wrapped end
end
