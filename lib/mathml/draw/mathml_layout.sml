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

  val maxDimPt : real = 10000.0
  val inheritSentinel : string = "__mathml_inherit__"

  (* Sentinel CSS registry so unspecified inherited properties do not overwrite
     inherited MathML context (e.g., display="block" or dir="rtl"). *)
  val layoutCssRegistry : CssCascade.registry =
    CssCascade.registerAll [
      {name = "math-style", inherited = true, initial = inheritSentinel},
      {name = "math-shift", inherited = true, initial = inheritSentinel},
      {name = "math-depth", inherited = true, initial = inheritSentinel},
      {name = "direction",  inherited = true, initial = inheritSentinel},
      {name = "color",      inherited = true, initial = inheritSentinel},
      {name = "font-size",  inherited = true, initial = inheritSentinel}
    ] MathmlCss.mathmlRegistry

  val layoutCssBaseConfig : CssCascade.config = {
    registry = layoutCssRegistry,
    media = #media MathmlCss.defaultMathmlConfig,
    matchEnv = #matchEnv MathmlCss.defaultMathmlConfig,
    userAgentSheets = #userAgentSheets MathmlCss.defaultMathmlConfig,
    authorSheets = [],
    importResolver = #importResolver MathmlCss.defaultMathmlConfig,
    presAttrNames = #presAttrNames MathmlCss.defaultMathmlConfig
  }

  fun clampReal (lo : real, hi : real, fallback : real, x : real) : real =
    if Real.isFinite x then Real.max (lo, Real.min (hi, x)) else fallback

  fun safeNonNeg (fallback : real, x : real) : real =
    clampReal (0.0, maxDimPt, fallback, x)

  fun safeSigned (fallback : real, x : real) : real =
    clampReal (~maxDimPt, maxDimPt, fallback, x)

  (* ---- Internal O(N) deferred-offset box tree ---- *)

  datatype iprim =
      ILeaf of prim
    | IShift of real * real * iprim list
    | ITag of {
        nodeId : int, role : string, xPt : real, yPt : real,
        widthPt : real, heightPt : real, children : iprim list
      }

  type ibox = {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    italicCorrPt : real,
    firstGid : int option,
    lastGid : int option,
    glyphCount : int,
    prims : iprim list
  }

  val emptyIBox : ibox = {
    widthPt = 0.0, ascentPt = 0.0, descentPt = 0.0, italicCorrPt = 0.0,
    firstGid = NONE, lastGid = NONE, glyphCount = 0, prims = []
  }

  val emptyBox : layout_box = {
    widthPt = 0.0, ascentPt = 0.0, descentPt = 0.0, italicCorrPt = 0.0, prims = []
  }

  fun shiftIPrims (dx : real, dy : real, ps : iprim list) : iprim list =
    if null ps then []
    else if Real.== (dx, 0.0) andalso Real.== (dy, 0.0) then ps
    else [IShift (dx, dy, ps)]

  fun shiftLeafPrim (dx : real, dy : real) (p : prim) : prim =
    if Real.== (dx, 0.0) andalso Real.== (dy, 0.0) then p
    else
      case p of
        LGlyph r => LGlyph {
          font = #font r, glyphId = #glyphId r, codepoint = #codepoint r,
          sizePt = #sizePt r, xPt = #xPt r + dx, yPt = #yPt r + dy, color = #color r
        }
      | LRule r => LRule {
          xPt = #xPt r + dx, yPt = #yPt r + dy,
          widthPt = #widthPt r, heightPt = #heightPt r, color = #color r
        }
      | LBackground r => LBackground {
          xPt = #xPt r + dx, yPt = #yPt r + dy,
          widthPt = #widthPt r, heightPt = #heightPt r, color = #color r
        }
      | LPath r =>
          let val m = G.translate (dx, dy)
          in LPath {
            contours = List.map (List.map (fn seg => G.transformSegment (m, seg))) (#contours r),
            stroke = #stroke r, strokeColor = #strokeColor r, fillColor = #fillColor r
          } end
      | LTag r => LTag {
          nodeId = #nodeId r, role = #role r, xPt = #xPt r + dx, yPt = #yPt r + dy,
          widthPt = #widthPt r, heightPt = #heightPt r,
          children = List.map (shiftLeafPrim (dx, dy)) (#children r)
        }

  (* Single O(N) top-down materialization from deferred-offset iprim list to flat prim list. *)
  fun flattenIPrims (ox : real, oy : real, ps : iprim list) : prim list =
    let
      fun go (_, _, [], acc) = acc
        | go (x, y, ILeaf p :: rest, acc) =
            go (x, y, rest, shiftLeafPrim (x, y) p :: acc)
        | go (x, y, IShift (dx, dy, sub) :: rest, acc) =
            go (x, y, rest, go (x + dx, y + dy, sub, acc))
        | go (x, y, ITag r :: rest, acc) =
            let
              val kids = List.rev (go (x, y, #children r, []))
              val t = LTag {
                nodeId = #nodeId r, role = #role r,
                xPt = #xPt r + x, yPt = #yPt r + y,
                widthPt = #widthPt r, heightPt = #heightPt r,
                children = kids
              }
            in go (x, y, rest, t :: acc) end
    in List.rev (go (ox, oy, ps, [])) end

  fun materializeIBox (b : ibox) : layout_box = {
    widthPt = safeNonNeg (0.0, #widthPt b),
    ascentPt = safeNonNeg (0.0, #ascentPt b),
    descentPt = safeNonNeg (0.0, #descentPt b),
    italicCorrPt = safeSigned (0.0, #italicCorrPt b),
    prims = flattenIPrims (0.0, 0.0, #prims b)
  }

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
    let
      val s1Raw = #scriptPercentScaleDown mc
      val s2Raw = #scriptScriptPercentScaleDown mc
      val s1 = if s1Raw > 0 andalso s1Raw <= 100 then Real.fromInt s1Raw / 100.0 else 0.71
      val s2 = if s2Raw > 0 andalso s2Raw <= 100 then Real.fromInt s2Raw / 100.0 else 0.50
    in
      if newDepth <= 0 then 1.0
      else if newDepth = 1 then s1
      else s2
    end

  fun scaleForDepth (mc : OT.math_constants, oldDepth : int, newDepth : int, curSize : real) : real =
    if oldDepth = newDepth then curSize
    else
      let
        val rOld = scriptScale (mc, oldDepth)
        val rNew = scriptScale (mc, newDepth)
        val scaled = if rOld > 1e~6 then curSize * (rNew / rOld) else curSize
      in clampReal (3.0, 256.0, curSize, scaled) end

  fun scriptCtx (mc : OT.math_constants, c : ctx, cramped : bool) : ctx =
    let
      val nd = Int.min (2, #depth c + 1)
    in
      {
        display = false, cramped = cramped, depth = nd,
        sizePt = scaleForDepth (mc, #depth c, nd, #sizePt c),
        color = #color c, variant = #variant c, dir = #dir c
      }
    end

  fun fracCtx (mc : OT.math_constants, c : ctx, cramped : bool) : ctx =
    if #display c then
      {display = false, cramped = cramped, depth = #depth c, sizePt = #sizePt c, color = #color c, variant = #variant c, dir = #dir c}
    else scriptCtx (mc, c, cramped)

  fun parseBoundedAsciiInt (s : string, lo : int, hi : int) : int option =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun scanDigits (i, acc : IntInf.int) =
        if i >= n then SOME acc
        else
          let val ch = String.sub (t, i)
          in
            if Char.isDigit ch then
              let val d = IntInf.fromInt (Char.ord ch - Char.ord #"0")
                  val next = IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), d)
              in
                if IntInf.> (next, IntInf.fromInt 1000000) then SOME (IntInf.fromInt 1000000)
                else scanDigits (i + 1, next)
              end
            else NONE
          end
    in
      if n = 0 then NONE
      else
        let
          val (neg, startIdx) =
            if String.sub (t, 0) = #"-" then (true, 1)
            else if String.sub (t, 0) = #"+" then (false, 1)
            else (false, 0)
        in
          if startIdx >= n then NONE
          else
            case scanDigits (startIdx, IntInf.fromInt 0) of
              NONE => NONE
            | SOME mag =>
                let
                  val signed = if neg then IntInf.~ mag else mag
                  val clamped =
                    if IntInf.< (signed, IntInf.fromInt lo) then lo
                    else if IntInf.> (signed, IntInf.fromInt hi) then hi
                    else IntInf.toInt signed
                in SOME clamped end
        end
    end

  fun parseScriptlevel (curDepth : int, raw : string) : int =
    let
      val t = Ascii.trim raw
    in
      if String.isPrefix "+" t then
        case parseBoundedAsciiInt (String.extract (t, 1, NONE), 0, 16) of
          SOME delta => Int.min (2, Int.max (0, curDepth + delta))
        | NONE => curDepth
      else if String.isPrefix "-" t then
        case parseBoundedAsciiInt (String.extract (t, 1, NONE), 0, 16) of
          SOME delta => Int.min (2, Int.max (0, curDepth - delta))
        | NONE => curDepth
      else
        case parseBoundedAsciiInt (t, 0, 16) of
          SOME v => Int.min (2, Int.max (0, v))
        | NONE => curDepth
    end

  fun parseCssMathDepth (curDepth : int, raw : string) : int option =
    let
      val t = Ascii.toLower (Ascii.trim raw)
    in
      if t = inheritSentinel orelse t = "" then NONE
      else if String.isPrefix "add(" t andalso String.isSuffix ")" t then
        let val inner = String.substring (t, 4, String.size t - 5)
        in
          Option.map (fn d => Int.min (2, Int.max (0, curDepth + d)))
            (parseBoundedAsciiInt (inner, ~16, 16))
        end
      else
        Option.map (fn v => Int.min (2, Int.max (0, v)))
          (parseBoundedAsciiInt (t, 0, 16))
    end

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

  fun applyAttrsAndCss (cssCfgOpt : CssCascade.config option, tagName : string, mc : OT.math_constants, c : ctx, a : T.common_attrs) : ctx * Color.t option =
    let
      val cssStyleOpt =
        case (cssCfgOpt, #style a) of
          (NONE, NONE) => NONE
        | (cfgOpt, stOpt) =>
            let
              val ccfg = Option.getOpt (cfgOpt, layoutCssBaseConfig)
              fun optA (k, SOME v) = [XmlBuild.attr (k, v)] | optA (_, NONE) = []
              val attrs = optA ("id", #id a) @ optA ("class", #class a) @ optA ("style", stOpt)
              val xdoc = XmlBuild.doc (XmlBuild.el tagName attrs [])
              val vec = XmlCssCascade.cascadeDocument ccfg xdoc
            in if Vector.length vec > 0 then SOME (Vector.sub (vec, 0)) else NONE end
      fun cssExplicit nm =
        case cssStyleOpt of
          NONE => NONE
        | SOME st =>
            (case CssCascade.get (st, nm) of
               SOME v => if v = inheritSentinel then NONE else SOME v
             | NONE => NONE)
      val cssDisp =
        case cssExplicit "math-style" of
          SOME "normal" => SOME true
        | SOME "compact" => SOME false
        | _ => NONE
      val cssCol =
        case cssExplicit "color" of
          NONE => NONE
        | SOME s =>
            if Ascii.toLower (Ascii.trim s) = "canvastext" then NONE
            else Color.parse s
      val cssBg =
        case cssExplicit "background-color" of
          NONE => NONE
        | SOME s =>
            if Ascii.toLower (Ascii.trim s) = "transparent" then NONE
            else Color.parse s
      val cssDir =
        case cssExplicit "direction" of
          SOME "rtl" => SOME T.Rtl
        | SOME "ltr" => SOME T.Ltr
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
          SOME s => parseScriptlevel (#depth c, s)
        | NONE =>
            (case Option.mapPartial (fn s => parseCssMathDepth (#depth c, s)) (cssExplicit "math-depth") of
               SOME d => d
             | NONE => #depth c)
      val sz0 = scaleForDepth (mc, #depth c, nd, #sizePt c)
      val cssFontLen = Option.mapPartial T.parseLength (cssExplicit "font-size")
      val effSizeLen = case #mathsize a of SOME l => SOME l | NONE => cssFontLen
      val sz =
        case effSizeLen of
          SOME l =>
            clampReal (3.0, 256.0, sz0, T.lengthToPt {emPt = sz0, exPt = sz0 * 0.5, refPt = sz0} l)
        | NONE => sz0
    in
      ({display = disp, cramped = #cramped c, depth = nd, sizePt = sz, color = col, variant = v, dir = dir}, bgCol)
    end

  fun mirrorRtl (s : string) : string =
    case s of
      "(" => ")" | ")" => "(" | "[" => "]" | "]" => "[" | "{" => "}" | "}" => "{"
    | "<" => ">" | ">" => "<"
    | "\226\159\168" => "\226\159\169" | "\226\159\169" => "\226\159\168"
    | "\226\159\166" => "\226\159\167" | "\226\159\167" => "\226\159\166"
    | "\226\140\136" => "\226\140\137" | "\226\140\137" => "\226\140\136"
    | "\226\140\138" => "\226\140\139" | "\226\140\139" => "\226\140\138"
    | "\226\137\164" => "\226\137\165" | "\226\137\165" => "\226\137\164"
    | "\226\138\130" => "\226\138\131" | "\226\138\131" => "\226\138\130"
    | "\226\138\134" => "\226\138\135" | "\226\138\135" => "\226\138\134"
    | "\226\136\136" => "\226\136\139" | "\226\136\139" => "\226\136\136"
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

  fun splitUtf8NonWsChars (s : string) : string list =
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

  fun isSingleChar s = length (utf8CodePoints s) = 1

  fun horizCombiningFallback (cp : int) : int option =
    case cp of
      0x005E => SOME 0x0302 (* ^ -> combining circumflex *)
    | 0x02C6 => SOME 0x0302 (* modifier letter circumflex -> combining circumflex *)
    | 0x007E => SOME 0x0303 (* ~ -> combining tilde *)
    | 0x02DC => SOME 0x0303 (* small tilde -> combining tilde *)
    | 0x00AF => SOME 0x0305 (* macron -> combining overline *)
    | 0x203E => SOME 0x0305 (* overline -> combining overline *)
    | 0x005F => SOME 0x0332 (* _ -> combining low line *)
    | 0x02C7 => SOME 0x030C (* caron -> combining caron *)
    | 0x02D8 => SOME 0x0306 (* breve -> combining breve *)
    | _ => NONE

  fun isOverUnderBarCp (cp : int) : bool =
    cp = 0x00AF orelse cp = 0x203E orelse cp = 0x0305 orelse cp = 0x005F orelse cp = 0x0332

  fun listNthOrLast ([], _, default) = default
    | listNthOrLast ([x], _, _) = x
    | listNthOrLast (x :: rest, idx, default) =
        if idx <= 0 then x else listNthOrLast (rest, idx - 1, default)

  fun layoutInternal (book : FontBook.t, cfg : layout_config, initDisp : T.display_mode, rootAttrsOpt : T.common_attrs option, docMaxWidthOpt : T.length option) (rootNode : T.node) : layout_box =
    let
      val baseSize = clampReal (4.0, 256.0, 12.0, #fontSizePt cfg)
      val mathFont = FontBook.resolve (book, {
        families = [#mathFamily (#typeface cfg), "Latin Modern Math", "DejaVu Math TeX Gyre", "Noto Sans Math"],
        weight = 400, slant = FontBook.Upright, stretch = FontBook.NormalStretch, monospace = false
      })
      val proseFont = FontBook.resolve (book, #prose (#typeface cfg))
      val mt = OT.readMathTable mathFont
      val mc = OT.constants mt
      val upmInt = Int.max (1, #unitsPerEm (OpenType.metrics mathFont))
      val upm = Real.fromInt upmInt
      val nextTagId = ref 1

      val maxDepth = Int.max (0, #maxDepth (#limits cfg))
      val maxNodes = Int.max (0, #maxNodes (#limits cfg))
      val maxTokenChars = Int.max (0, #maxTokenChars (#limits cfg))
      val maxTableCells = Int.max (0, #maxTableCells (#limits cfg))
      val maxTableCellsInf = IntInf.fromInt maxTableCells
      val maxMstackCells = Int.max (0, #maxMstackCells (#limits cfg))
      val maxMstackCellsInf = IntInf.fromInt maxMstackCells
      val nodeCount = ref 0
      val tableCellCount = ref (IntInf.fromInt 0)
      val mstackCellCount = ref (IntInf.fromInt 0)

      fun tickNode () =
        (nodeCount := !nodeCount + 1;
         if !nodeCount > maxNodes then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-NODES", "layout node count exceeded maxNodes")
         else ())

      fun checkTokenLen (s : string) =
        if String.size s > maxTokenChars then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-TOKEN", "token length exceeded maxTokenChars")
        else ()

      fun tickTableArea (rs : int, cs : int) =
        let
          val area = IntInf.* (IntInf.fromInt rs, IntInf.fromInt cs)
          val next = IntInf.+ (!tableCellCount, area)
        in
          if IntInf.> (next, maxTableCellsInf) then
            MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-TABLE", "mtable total cell area exceeds maxTableCells")
          else tableCellCount := next
        end

      fun tickMstack (delta : IntInf.int) =
        let val next = IntInf.+ (!mstackCellCount, delta)
        in
          if IntInf.> (next, maxMstackCellsInf) then
            MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-MSTACK", "mstack cells exceed maxMstackCells")
          else mstackCellCount := next
        end

      val effMaxWidthOpt : real option =
        let
          val rawOpt =
            case #maxWidthPt cfg of
              SOME w => SOME w
            | NONE => Option.map (T.lengthToPt {emPt = baseSize, exPt = baseSize * 0.5, refPt = baseSize}) docMaxWidthOpt
        in
          case rawOpt of
            SOME w =>
              if Real.isFinite w andalso w > 0.0 then SOME (Real.max (1.0, Real.min (maxDimPt, w)))
              else NONE
          | NONE => NONE
        end

      val cssCfgOpt : CssCascade.config option =
        if null (#cssSheets cfg) then NONE
        else
          SOME {
            registry = layoutCssRegistry,
            media = #media layoutCssBaseConfig,
            matchEnv = #matchEnv layoutCssBaseConfig,
            userAgentSheets = #userAgentSheets layoutCssBaseConfig,
            authorSheets = #cssSheets cfg,
            importResolver = #importResolver layoutCssBaseConfig,
            presAttrNames = #presAttrNames layoutCssBaseConfig
          }

      fun fuToPt (sizePt : real, fu : int) : real = Real.fromInt fu * sizePt / upm

      fun safeLen (lo : real, hi : real, fallback : real, sz : real, refPt : real, l : T.length) : real =
        clampReal (lo, hi, fallback, T.lengthToPt {emPt = sz, exPt = sz * 0.5, refPt = refPt} l)

      fun boxMetricsOf (b : ibox) : FontMath.box_metrics = {
        widthPt = #widthPt b, ascentPt = #ascentPt b,
        descentPt = #descentPt b, italicCorrPt = #italicCorrPt b
      }

      fun liftMathBox (col : Color.t) (mb : FontMath.math_box) : ibox =
        let
          fun convPrim (FontMath.MathGlyph g) =
                ILeaf (LGlyph {
                  font = #font g, glyphId = #glyphId g, codepoint = #codepoint g,
                  sizePt = #sizePt g, xPt = #xPt g, yPt = #yPt g, color = col
                })
            | convPrim (FontMath.MathRule r) =
                ILeaf (LRule {
                  xPt = #xPt r, yPt = #yPt r,
                  widthPt = #widthPt r, heightPt = #heightPt r, color = col
                })
          fun scanGids ([], fg, lg, cnt) = (fg, lg, cnt)
            | scanGids (FontMath.MathGlyph g :: rest, fg, _, cnt) =
                scanGids (rest, case fg of NONE => SOME (#glyphId g) | SOME _ => fg, SOME (#glyphId g), cnt + 1)
            | scanGids (_ :: rest, fg, lg, cnt) = scanGids (rest, fg, lg, cnt)
          val (fg, lg, cnt) = scanGids (#prims mb, NONE, NONE, 0)
        in
          {
            widthPt = safeNonNeg (0.0, #widthPt mb),
            ascentPt = safeNonNeg (0.0, #ascentPt mb),
            descentPt = safeNonNeg (0.0, #descentPt mb),
            italicCorrPt = safeSigned (0.0, #italicCorrPt mb),
            firstGid = fg,
            lastGid = lg,
            glyphCount = cnt,
            prims = List.map convPrim (#prims mb)
          }
        end

      fun measureGlyphRun (font : OpenType.font, text : string, sizePt : real, col : Color.t) : ibox =
        let
          val () = checkTokenLen text
          val cps = utf8CodePoints text
          fun lp ([], x, maxA, maxD, lastIc, fg, lg, cnt, acc) =
                {
                  widthPt = safeNonNeg (0.0, x),
                  ascentPt = safeNonNeg (0.0, if cnt > 0 then maxA else 0.0),
                  descentPt = safeNonNeg (0.0, maxD),
                  italicCorrPt = safeSigned (0.0, lastIc),
                  firstGid = fg,
                  lastGid = lg,
                  glyphCount = cnt,
                  prims = List.rev acc
                }
            | lp (cp :: rest, x, maxA, maxD, _, fg, lg, cnt, acc) =
                (* Skip invisible operators U+2061..U+2064 *)
                if cp >= 0x2061 andalso cp <= 0x2064 then
                  lp (rest, x, maxA, maxD, 0.0, fg, lg, cnt, acc)
                else
                  let
                    val (useFont, gid) =
                      case OpenType.glyphId (font, cp) of
                        SOME g => (font, g)
                      | NONE =>
                          let val fb = FontBook.resolveForCodepoint (book, FontBook.mathQuery, cp)
                          in (fb, Option.getOpt (OpenType.glyphId (fb, cp), 0)) end
                    val gm = FontMath.glyphMetricsPt {
                      font = useFont, mathTable = SOME mt, glyphId = gid,
                      sizePt = sizePt, emptyAscDescFallback = true
                    }
                    val gPrim = ILeaf (LGlyph {
                      font = useFont, glyphId = gid, codepoint = SOME cp,
                      sizePt = sizePt, xPt = x, yPt = 0.0, color = col
                    })
                    val fg' = case fg of NONE => SOME gid | SOME _ => fg
                  in
                    lp (rest, x + #advancePt gm, Real.max (maxA, #ascentPt gm),
                        Real.max (maxD, #descentPt gm), #italicCorrPt gm,
                        fg', SOME gid, cnt + 1, gPrim :: acc)
                  end
        in
          if null cps then emptyIBox
          else lp (cps, 0.0, sizePt * 0.45, 0.0, 0.0, NONE, NONE, 0, [])
        end

      fun resolveStretchGid (isVert : bool, cp : int) : (int * int) option =
        case OpenType.glyphId (mathFont, cp) of
          SOME g =>
            (case OT.construction (mt, isVert, g) of
               SOME _ => SOME (cp, g)
             | NONE =>
                 if isVert then NONE
                 else
                   case horizCombiningFallback cp of
                     NONE => NONE
                   | SOME altCp =>
                       (case OpenType.glyphId (mathFont, altCp) of
                          SOME ag =>
                            (case OT.construction (mt, false, ag) of
                               SOME _ => SOME (altCp, ag)
                             | NONE => NONE)
                        | NONE => NONE))
        | NONE =>
            if isVert then NONE
            else
              case horizCombiningFallback cp of
                NONE => NONE
              | SOME altCp =>
                  (case OpenType.glyphId (mathFont, altCp) of
                     SOME ag =>
                       (case OT.construction (mt, false, ag) of
                          SOME _ => SOME (altCp, ag)
                        | NONE => NONE)
                   | NONE => NONE)

      fun hasVertConstruction (opText : string) : bool =
        case utf8CodePoints opText of
          [cp] => Option.isSome (resolveStretchGid (true, cp))
        | _ => false

      fun hasHorizStretch (opText : string) : bool =
        case utf8CodePoints opText of
          [cp] => Option.isSome (resolveStretchGid (false, cp)) orelse isOverUnderBarCp cp
        | _ => false

      (* Vertical or horizontal stretchy operator via shared FontMath.stretchGlyph *)
      fun stretchOp (opText : string, isVert : bool, targetPt : real, centerOnAxis : bool, c : ctx) : ibox =
        let
          val safeTarget = safeNonNeg (0.0, targetPt)
          val cps = utf8CodePoints opText
        in
          case cps of
            [cp] =>
              (case resolveStretchGid (isVert, cp) of
                 SOME (useCp, baseGid) =>
                   liftMathBox (#color c) (FontMath.stretchGlyph {
                     mathFont = mathFont,
                     mathTable = mt,
                     codepoint = useCp,
                     glyphId = baseGid,
                     sizePt = #sizePt c,
                     isVertical = isVert,
                     targetPt = safeTarget,
                     centerOnAxis = centerOnAxis
                   })
               | NONE =>
                   if not isVert andalso isOverUnderBarCp cp then
                     let
                       val sz = #sizePt c
                       val th = Real.max (0.4, fuToPt (sz, #overbarRuleThickness mc))
                       val w = Real.max (sz * 0.5, safeTarget)
                     in
                       {
                         widthPt = w, ascentPt = th, descentPt = 0.0, italicCorrPt = 0.0,
                         firstGid = NONE, lastGid = NONE, glyphCount = 0,
                         prims = [ILeaf (LRule {xPt = 0.0, yPt = 0.0, widthPt = w, heightPt = th, color = #color c})]
                       }
                     end
                   else measureGlyphRun (mathFont, opText, #sizePt c, #color c))
          | _ => measureGlyphRun (mathFont, opText, #sizePt c, #color c)
        end

      fun wrapBgAndTag (role : string, bgOpt : Color.t option, b : ibox) : ibox =
        let
          val w = safeNonNeg (0.0, #widthPt b)
          val asc = safeNonNeg (0.0, #ascentPt b)
          val desc = safeNonNeg (0.0, #descentPt b)
          val bgPrims =
            case bgOpt of
              SOME bg =>
                if w > 0.0 andalso (asc + desc) > 0.0 then
                  [ILeaf (LBackground {xPt = 0.0, yPt = ~desc, widthPt = w, heightPt = asc + desc, color = bg})]
                else []
            | NONE => []
          val tid = !nextTagId
          val () = nextTagId := tid + 1
          val wrapped = ITag {
            nodeId = tid, role = role, xPt = 0.0, yPt = ~desc,
            widthPt = w, heightPt = asc + desc,
            children = bgPrims @ #prims b
          }
        in
          {
            widthPt = w, ascentPt = asc, descentPt = desc, italicCorrPt = #italicCorrPt b,
            firstGid = #firstGid b, lastGid = #lastGid b, glyphCount = #glyphCount b,
            prims = [wrapped]
          }
        end

      fun lineSegs (x1, y1, x2, y2) : G.segment list list =
        [[G.SegLine (G.pt (x1, y1), G.pt (x2, y2))]]

      fun strokeStyled (w : real, dash : real list, col : Color.t, contours : G.segment list list) : iprim =
        ILeaf (LPath {
          contours = contours,
          stroke = SOME {widthPt = w, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = dash, dashOffset = 0.0},
          strokeColor = SOME col, fillColor = NONE
        })

      fun strokeOf (w : real, col : Color.t, contours : G.segment list list) : iprim =
        strokeStyled (w, [], col, contours)

      fun lineDashOf (ls : T.line_style) : real list =
        case ls of
          T.LineDashed => [3.0, 2.0]
        | _ => []

      fun clampStretchTarget (sz : real, baseTarget : real, baseRef : real, moAttrs : T.mo_attrs) : real =
        let
          val minPt =
            case #minsize moAttrs of
              NONE => 0.0
            | SOME l => safeLen (0.0, maxDimPt, 0.0, sz, baseRef, l)
          val maxPt =
            case #maxsize moAttrs of
              NONE => maxDimPt
            | SOME l => safeLen (0.0, maxDimPt, maxDimPt, sz, baseRef, l)
          val hi = Real.max (minPt, maxPt)
        in Real.max (minPt, Real.min (hi, baseTarget)) end

      fun resolveRuleThickness (sz : real, ruleTh : real, lenOpt : T.length option) : real =
        case lenOpt of
          NONE => ruleTh
        | SOME (T.NamedSpace "thinmathspace") => ruleTh * 0.5
        | SOME (T.NamedSpace "mediummathspace") => ruleTh
        | SOME (T.NamedSpace "thickmathspace") => ruleTh * 2.0
        | SOME l => safeLen (0.0, Real.min (maxDimPt, sz * 2.0), ruleTh, sz, ruleTh, l)

      fun expandMfencedOneLevel (openDelim : string, closeDelim : string, separators : string, children : T.node list) : T.node list =
        let
          fun mkMoFence (s, form) =
            T.Mo {
              attrs = T.emptyAttrs,
              moAttrs = {
                form = SOME form, fence = SOME true, separator = NONE, lspace = NONE, rspace = NONE,
                stretchy = SOME true, symmetric = NONE, maxsize = NONE, minsize = NONE,
                largeop = NONE, movablelimits = NONE, accent = NONE, linebreak = NONE
              },
              parts = [T.TokText s]
            }
          fun mkMoSep s =
            T.Mo {
              attrs = T.emptyAttrs,
              moAttrs = {
                form = SOME MathmlOpDict.Infix, fence = NONE, separator = SOME true, lspace = NONE, rspace = NONE,
                stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
                largeop = NONE, movablelimits = NONE, accent = NONE, linebreak = NONE
              },
              parts = [T.TokText s]
            }
          val seps = splitUtf8NonWsChars separators
          fun interleave (_, []) = []
            | interleave (_, [x]) = [x]
            | interleave ([], x :: xs) = x :: interleave ([], xs)
            | interleave ([lastSep], x :: xs) = x :: mkMoSep lastSep :: interleave ([lastSep], xs)
            | interleave (s :: restSeps, x :: xs) = x :: mkMoSep s :: interleave (restSeps, xs)
          val inner =
            case children of
              [] => []
            | [single] => [single]
            | _ => [T.Mrow {attrs = T.emptyAttrs, children = interleave (seps, children)}]
          val openTrim = Ascii.trim openDelim
          val closeTrim = Ascii.trim closeDelim
          val openPart = if openTrim = "" then [] else [mkMoFence (openTrim, MathmlOpDict.Prefix)]
          val closePart = if closeTrim = "" then [] else [mkMoFence (closeTrim, MathmlOpDict.Postfix)]
        in openPart @ inner @ closePart end

      fun lay (depth : int, c0 : ctx, node : T.node) : ibox =
        if depth > maxDepth then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-DEPTH", "layout nesting depth exceeded")
        else
          let
            val () = tickNode ()
            val a = T.attrsOf node
            val (c, effBg) = applyAttrsAndCss (cssCfgOpt, nodeTagName node, mc, c0, a)
            val sz = #sizePt c
            val ruleTh = Real.max (0.4, fuToPt (sz, #fractionRuleThickness mc))
          in
            case node of
              T.Mi {parts, ...} =>
                let
                  val raw = T.tokenText parts
                  val effVar =
                    case #variant c of
                      SOME v => v
                    | NONE => if isSingleChar raw then MathmlOpDict.Italic else MathmlOpDict.Normal
                  val txt = MathmlOpDict.applyVariant (effVar, raw)
                in wrapBgAndTag ("mi", effBg, measureGlyphRun (mathFont, txt, sz, #color c)) end
            | T.Mn {parts, ...} =>
                let
                  val raw = T.tokenText parts
                  val txt = case #variant c of SOME v => MathmlOpDict.applyVariant (v, raw) | NONE => raw
                in wrapBgAndTag ("mn", effBg, measureGlyphRun (mathFont, txt, sz, #color c)) end
            | T.Mo {moAttrs, parts, ...} =>
                let
                  val raw0 = T.tokenText parts
                  val raw1 = if #dir c = T.Rtl then mirrorRtl raw0 else raw0
                  val raw = case #variant c of SOME v => MathmlOpDict.applyVariant (v, raw1) | NONE => raw1
                  val form = Option.getOpt (#form moAttrs, MathmlOpDict.Infix)
                  val dict = MathmlOpDict.resolve (raw0, form)
                  val isLarge = #display c andalso Option.getOpt (#largeop moAttrs, #largeop dict)
                  val box =
                    if isLarge then
                      let
                        val minH = fuToPt (sz, #displayOperatorMinHeight mc)
                        val sym = Option.getOpt (#symmetric moAttrs, #symmetric dict)
                        val tgt = clampStretchTarget (sz, minH, sz, moAttrs)
                      in stretchOp (raw, true, tgt, sym, c) end
                    else measureGlyphRun (mathFont, raw, sz, #color c)
                in wrapBgAndTag ("mo", effBg, box) end
            | T.Mtext {parts, ...} =>
                wrapBgAndTag ("mtext", effBg, measureGlyphRun (proseFont, T.tokenText parts, sz, #color c))
            | T.Ms {lquote, rquote, parts, ...} =>
                let val txt = Option.getOpt (lquote, "\"") ^ T.tokenText parts ^ Option.getOpt (rquote, "\"")
                in wrapBgAndTag ("ms", effBg, measureGlyphRun (proseFont, txt, sz, #color c)) end
            | T.Mspace {width, height, depth = dep, ...} =>
                let
                  val w = case width of SOME l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l) | NONE => 0.0
                  val h = case height of SOME l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l) | NONE => 0.0
                  val dp = case dep of SOME l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l) | NONE => 0.0
                in
                  wrapBgAndTag ("mspace", effBg, {
                    widthPt = w, ascentPt = h, descentPt = dp, italicCorrPt = 0.0,
                    firstGid = NONE, lastGid = NONE, glyphCount = 0, prims = []
                  })
                end
            | T.Mrow {children, ...} =>
                layRow (depth, "mrow", effBg, c, children)
            | T.Mstyle {children, ...} =>
                layRow (depth, "mstyle", effBg, c, children)
            | T.Merror {children, ...} =>
                let
                  val inner = layRow (depth, "merror-inner", NONE, c, children)
                  val pad = 2.0
                  val w = #widthPt inner + 2.0 * pad
                  val asc = #ascentPt inner + pad
                  val desc = #descentPt inner + pad
                  val red = Option.getOpt (Color.parse "#cc0000", #color c)
                  val pink = Option.getOpt (Color.parse "#fff0f0", Color.white)
                  val bg = ILeaf (LBackground {xPt = 0.0, yPt = ~desc, widthPt = w, heightPt = asc + desc, color = pink})
                  val border = strokeOf (0.75, red, DrawPath.rect {minX = 0.0, minY = ~desc, maxX = w, maxY = asc})
                in
                  wrapBgAndTag ("merror", effBg, {
                    widthPt = w, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0,
                    firstGid = NONE, lastGid = NONE, glyphCount = 0,
                    prims = bg :: shiftIPrims (pad, 0.0, #prims inner) @ [border]
                  })
                end
            | T.Mphantom {children, ...} =>
                (* MathML Core section 3.3.7: mphantom preserves box metrics with zero visual output (no background either). *)
                let val inner = layRow (depth, "mphantom", NONE, c, children)
                in
                  {
                    widthPt = #widthPt inner, ascentPt = #ascentPt inner,
                    descentPt = #descentPt inner, italicCorrPt = #italicCorrPt inner,
                    firstGid = NONE, lastGid = NONE, glyphCount = 0, prims = []
                  }
                end
            | T.Mpadded {width, height, depth = dep, lspace, voffset, children, ...} =>
                let
                  val inner = layRow (depth, "mpadded-inner", NONE, c, children)
                  fun evalDim (cur : real, defaultPctRef : real, dOpt : T.mpadded_dim option) : real =
                    case dOpt of
                      NONE => cur
                    | SOME {relative, value, refDim} =>
                        let
                          val rPt =
                            case refDim of
                              SOME T.RefWidth => #widthPt inner
                            | SOME T.RefHeight => #ascentPt inner
                            | SOME T.RefDepth => #descentPt inner
                            | NONE => defaultPctRef
                          val delta = safeLen (~maxDimPt, maxDimPt, 0.0, sz, rPt, value)
                        in
                          if relative > 0 then cur + delta
                          else if relative < 0 then cur - delta
                          else delta
                        end
                  val dx = safeSigned (0.0, evalDim (0.0, #widthPt inner, lspace))
                  val dy = safeSigned (0.0, evalDim (0.0, #ascentPt inner, voffset))
                  val defaultW =
                    case (width, lspace) of
                      (NONE, SOME _) => #widthPt inner + Real.max (0.0, dx)
                    | _ => #widthPt inner
                  val newW = safeNonNeg (0.0, evalDim (defaultW, #widthPt inner, width))
                  val newA = safeNonNeg (0.0, evalDim (#ascentPt inner, #ascentPt inner, height))
                  val newD = safeNonNeg (0.0, evalDim (#descentPt inner, #descentPt inner, dep))
                in
                  wrapBgAndTag ("mpadded", effBg, {
                    widthPt = newW, ascentPt = newA, descentPt = newD, italicCorrPt = 0.0,
                    firstGid = #firstGid inner, lastGid = #lastGid inner, glyphCount = #glyphCount inner,
                    prims = shiftIPrims (dx, dy, #prims inner)
                  })
                end
            | T.Mfenced {openDelim, closeDelim, separators, children, ...} =>
                layRow (depth, "mfenced", effBg, c, expandMfencedOneLevel (openDelim, closeDelim, separators, children))
            | T.Mfrac {num, den, linethickness, numalign, denomalign, bevelled, ...} =>
                let
                  val nc = fracCtx (mc, c, #cramped c)
                  val dc = fracCtx (mc, c, true)
                  val nb = lay (depth + 1, nc, num)
                  val db = lay (depth + 1, dc, den)
                in
                  if bevelled then
                    let
                      val slashH = Real.max (#ascentPt nb + #descentPt nb, #ascentPt db + #descentPt db) + sz * 0.3
                      val slashSym = if #dir c = T.Rtl then "\\" else "/"
                      val slashB = stretchOp (slashSym, true, slashH, true, c)
                      val ny = fuToPt (sz, #skewedFractionVerticalGap mc) * 0.5
                      val dy = ~ny
                      val gap = fuToPt (sz, #skewedFractionHorizontalGap mc) * 0.25
                      val (leftB, leftY, rightB, rightY) =
                        if #dir c = T.Rtl then (db, dy, nb, ny) else (nb, ny, db, dy)
                      val xS = #widthPt leftB + gap
                      val xR = xS + #widthPt slashB + gap
                    in
                      wrapBgAndTag ("mfrac", effBg, {
                        widthPt = xR + #widthPt rightB,
                        ascentPt = Real.max (0.0, Real.max (#ascentPt leftB + leftY, Real.max (#ascentPt slashB, #ascentPt rightB + rightY))),
                        descentPt = Real.max (0.0, Real.max (#descentPt leftB - leftY, Real.max (#descentPt slashB, #descentPt rightB - rightY))),
                        italicCorrPt = 0.0,
                        firstGid = NONE, lastGid = NONE, glyphCount = 0,
                        prims = shiftIPrims (0.0, leftY, #prims leftB)
                                @ shiftIPrims (xS, 0.0, #prims slashB)
                                @ shiftIPrims (xR, rightY, #prims rightB)
                      })
                    end
                  else
                    let
                      val th = resolveRuleThickness (sz, ruleTh, linethickness)
                      fun alignInt NONE = 0
                        | alignInt (SOME T.AlignLeft) = ~1
                        | alignInt (SOME T.AlignCenter) = 0
                        | alignInt (SOME T.AlignRight) = 1
                      val g = FontMath.layoutFractionGeom {
                        mathTable = mt,
                        unitsPerEm = upmInt,
                        sizePt = sz,
                        display = #display c,
                        ruleThicknessPt = SOME th,
                        padXPt = sz * 0.1,
                        numAlign = alignInt numalign,
                        denAlign = alignInt denomalign,
                        num = boxMetricsOf nb,
                        den = boxMetricsOf db
                      }
                      val barPrims =
                        case #rule g of
                          NONE => []
                        | SOME r => [ILeaf (LRule {xPt = #xPt r, yPt = #yPt r, widthPt = #widthPt r,
                                                   heightPt = #heightPt r, color = #color c})]
                    in
                      wrapBgAndTag ("mfrac", effBg, {
                        widthPt = #widthPt g,
                        ascentPt = #ascentPt g,
                        descentPt = #descentPt g,
                        italicCorrPt = 0.0,
                        firstGid = NONE, lastGid = NONE, glyphCount = 0,
                        prims = shiftIPrims (#numX g, #numY g, #prims nb)
                                @ barPrims
                                @ shiftIPrims (#denX g, #denY g, #prims db)
                      })
                    end
                end
            | T.Msqrt {children, ...} => layRadical (depth, "msqrt", effBg, c, children, NONE)
            | T.Mroot {base, index, ...} => layRadical (depth, "mroot", effBg, c, [base], SOME index)
            | T.Msub {base, sub, subscriptshift, ...} =>
                let val subMin = Option.map (fn l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l)) subscriptshift
                in layScripts (depth, "msub", effBg, c, base, [(SOME sub, NONE)], [], subMin, NONE) end
            | T.Msup {base, sup, superscriptshift, ...} =>
                let val supMin = Option.map (fn l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l)) superscriptshift
                in layScripts (depth, "msup", effBg, c, base, [(NONE, SOME sup)], [], NONE, supMin) end
            | T.Msubsup {base, sub, sup, subscriptshift, superscriptshift, ...} =>
                let
                  val subMin = Option.map (fn l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l)) subscriptshift
                  val supMin = Option.map (fn l => safeLen (0.0, maxDimPt, 0.0, sz, sz, l)) superscriptshift
                in layScripts (depth, "msubsup", effBg, c, base, [(SOME sub, SOME sup)], [], subMin, supMin) end
            | T.Mmultiscripts {base, postScripts, preScripts, ...} =>
                layScripts (depth, "mmultiscripts", effBg, c, base, postScripts, preScripts, NONE, NONE)
            | T.Munder {base, under, accentunder, ...} =>
                layUnderOver (depth, "munder", effBg, c, base, SOME under, NONE, NONE, accentunder)
            | T.Mover {base, over, accent, ...} =>
                layUnderOver (depth, "mover", effBg, c, base, NONE, SOME over, accent, NONE)
            | T.Munderover {base, under, over, accent, accentunder, ...} =>
                layUnderOver (depth, "munderover", effBg, c, base, SOME under, SOME over, accent, accentunder)
            | T.Menclose {notations, children, ...} => layEnclose (depth, effBg, c, notations, children)
            | T.Mtable {tableAttrs, rows, ...} => layTable (depth, effBg, c, tableAttrs, rows)
            | T.Mstack {children, ...} =>
                (tickMstack (IntInf.fromInt (length children));
                 layStack (depth, "mstack", effBg, c, children))
            | T.Mlongdiv {longdivstyle, divisor, result, stackRows, ...} =>
                let
                  val () = tickMstack (IntInf.fromInt (2 + length stackRows))
                  val divB = lay (depth + 1, c, divisor)
                  val resB = lay (depth + 1, c, result)
                  val stkB = layStack (depth, "mlongdiv-stack", NONE, c, stackRows)
                  val gap = sz * 0.25
                  val bodyW = Real.max (#widthPt resB, #widthPt stkB)
                  val barY = #ascentPt stkB + sz * 0.12
                  val resY = barY + ruleTh + sz * 0.1 + #descentPt resB
                  val totAsc = Real.max (#ascentPt divB, resY + #ascentPt resB)
                  val totDesc = Real.max (#descentPt divB, #descentPt stkB)
                in
                  case longdivstyle of
                    T.LdRightTop =>
                      let
                        val xDiv = bodyW + gap
                        val arc = strokeOf (ruleTh, #color c, lineSegs (bodyW + gap * 0.3, ~(#descentPt divB), bodyW, barY))
                        val topBar = ILeaf (LRule {xPt = 0.0, yPt = barY, widthPt = bodyW, heightPt = ruleTh, color = #color c})
                      in
                        wrapBgAndTag ("mlongdiv", effBg, {
                          widthPt = xDiv + #widthPt divB, ascentPt = totAsc, descentPt = totDesc,
                          italicCorrPt = 0.0, firstGid = NONE, lastGid = NONE, glyphCount = 0,
                          prims = shiftIPrims (0.0, resY, #prims resB) @ [topBar, arc]
                                  @ shiftIPrims (0.0, 0.0, #prims stkB)
                                  @ shiftIPrims (xDiv, 0.0, #prims divB)
                        })
                      end
                  | _ =>
                      let
                        val xStk = #widthPt divB + gap
                        val arc = strokeOf (ruleTh, #color c, lineSegs (xStk - gap * 0.3, ~(#descentPt divB), xStk, barY))
                        val topBar = ILeaf (LRule {xPt = xStk, yPt = barY, widthPt = bodyW, heightPt = ruleTh, color = #color c})
                      in
                        wrapBgAndTag ("mlongdiv", effBg, {
                          widthPt = xStk + bodyW, ascentPt = totAsc, descentPt = totDesc,
                          italicCorrPt = 0.0, firstGid = NONE, lastGid = NONE, glyphCount = 0,
                          prims = shiftIPrims (0.0, 0.0, #prims divB) @ [arc, topBar]
                                  @ shiftIPrims (xStk, resY, #prims resB)
                                  @ shiftIPrims (xStk, 0.0, #prims stkB)
                        })
                      end
                end
            | T.Msgroup {children, ...} =>
                (tickMstack (IntInf.fromInt (length children));
                 layStack (depth, "msgroup", effBg, c, children))
            | T.Msrow {children, ...} =>
                (tickMstack (IntInf.fromInt (length children));
                 layRow (depth, "msrow", effBg, c, children))
            | T.Mscarries {children, ...} =>
                (tickMstack (IntInf.fromInt (length children));
                 layRow (depth, "mscarries", effBg, scriptCtx (mc, c, false), children))
            | T.Mscarry {children, ...} =>
                (tickMstack (IntInf.fromInt (length children));
                 layRow (depth, "mscarry", effBg, scriptCtx (mc, c, false), children))
            | T.Msline {length = lenOpt, mslineThickness, ...} =>
                let
                  val rawLen = Option.getOpt (lenOpt, 3)
                  val effLen =
                    if rawLen < 0 then 0
                    else if IntInf.> (IntInf.fromInt rawLen, maxMstackCellsInf) then
                      MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-MSTACK", "msline length exceeds maxMstackCells")
                    else (tickMstack (IntInf.fromInt rawLen); rawLen)
                  val w = safeNonNeg (0.0, Real.fromInt effLen * sz * 0.6)
                  val th = resolveRuleThickness (sz, ruleTh, mslineThickness)
                in
                  wrapBgAndTag ("msline", effBg, {
                    widthPt = w, ascentPt = th, descentPt = 0.0, italicCorrPt = 0.0,
                    firstGid = NONE, lastGid = NONE, glyphCount = 0,
                    prims = if w > 0.0 andalso th > 0.0 then
                              [ILeaf (LRule {xPt = 0.0, yPt = 0.0, widthPt = w, heightPt = th, color = #color c})]
                            else []
                  })
                end
            | T.Maction {actiontype, selection, children, ...} =>
                let
                  val atLower = Ascii.toLower (Ascii.trim actiontype)
                  val pickIdx =
                    if atLower = "tooltip" orelse atLower = "statusline" then 1
                    else selection
                  val chosen =
                    if pickIdx >= 1 andalso pickIdx <= length children then
                      lay (depth + 1, c, List.nth (children, pickIdx - 1))
                    else
                      case children of x :: _ => lay (depth + 1, c, x) | [] => emptyIBox
                in wrapBgAndTag ("maction", effBg, chosen) end
            | T.Semantics {body, ...} => lay (depth + 1, c, body)
            | T.Maligngroup _ => emptyIBox
            | T.Malignmark _ => emptyIBox
            | T.RawElem _ => emptyIBox
            | T.Cshare _ => emptyIBox
            | T.Cbytes _ => emptyIBox
            | T.Cerror {attrs = ea, operator = f, args} =>
                lay (depth + 1, c, T.Merror {attrs = ea, children = f :: args})
            | T.Cn _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Ci _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Cs _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Csymbol _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Capply _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Cbind _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Cbuiltin _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
            | T.Ccontainer _ => lay (depth + 1, c, MathmlContent.toPresentation (#limits cfg) node)
          end

      and layRow (depth : int, role : string, bgOpt : Color.t option, c : ctx, rawChildren : T.node list) : ibox =
        if depth > maxDepth then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-DEPTH", "layout nesting depth exceeded")
        else
        let
          val count = length rawChildren
          val sz = #sizePt c
          val axisPt = fuToPt (sz, #axisHeight mc)
          val isRtl = (#dir c = T.Rtl)

          (* Determine vertical stretchiness using logical operator position & OpenType MATH table *)
          fun isVertStretchy (T.Mo {moAttrs, parts, ...}, logIdx) =
                let
                  val raw0 = T.tokenText parts
                  val form = Option.getOpt (#form moAttrs, MathmlOpDict.inferForm {index = logIdx, count = count})
                  val d = MathmlOpDict.resolve (raw0, form)
                  val stretchFlag = Option.getOpt (#stretchy moAttrs, #stretchy d)
                  val isAcc = Option.getOpt (#accent moAttrs, #accent d)
                  val visOp = if isRtl then mirrorRtl raw0 else raw0
                in stretchFlag andalso not isAcc andalso hasVertConstruction visOp end
            | isVertStretchy _ = false

          (* Pass 1: lay out non-stretchy children in logical order to determine vertical stretch target *)
          val firstPass =
            let
              fun build (_, [], acc) = List.rev acc
                | build (i, ch :: rest, acc) =
                    let val v = if isVertStretchy (ch, i) then NONE else SOME (lay (depth + 1, c, ch))
                    in build (i + 1, rest, (i, ch, v) :: acc) end
            in build (0, rawChildren, []) end

          val maxNonStretchAsc =
            List.foldl (fn ((_, _, SOME b), m) => Real.max (m, #ascentPt b) | ((_, _, NONE), m) => m) (sz * 0.5) firstPass
          val maxNonStretchDesc =
            List.foldl (fn ((_, _, SOME b), m) => Real.max (m, #descentPt b) | ((_, _, NONE), m) => m) (sz * 0.15) firstPass
          val symTargetH =
            2.0 * Real.max (Real.max (0.0, maxNonStretchAsc - axisPt), Real.max (0.0, maxNonStretchDesc + axisPt))
          val asymTargetH = maxNonStretchAsc + maxNonStretchDesc

          (* Pass 2: measure each logical item with Operator Dictionary lspace/rspace and linebreak hints *)
          val logicalItems =
            let
              fun build ([], acc) = List.rev acc
                | build ((logIdx, ch, bOpt) :: rest, acc) =
                    let
                      val item =
                        case ch of
                          T.Mo {attrs = moCommon, moAttrs, parts} =>
                            let
                              val raw0 = T.tokenText parts
                              val form = Option.getOpt (#form moAttrs, MathmlOpDict.inferForm {index = logIdx, count = count})
                              val dict = MathmlOpDict.resolve (raw0, form)
                              val ls0 =
                                if #depth c > 0 then 0.0
                                else
                                  case #lspace moAttrs of
                                    SOME l => safeLen (~sz * 4.0, maxDimPt, 0.0, sz, sz, l)
                                  | NONE => MathmlOpDict.mathspaceEm (#lspace dict) * sz
                              val rs0 =
                                if #depth c > 0 then 0.0
                                else
                                  case #rspace moAttrs of
                                    SOME l => safeLen (~sz * 4.0, maxDimPt, 0.0, sz, sz, l)
                                  | NONE => MathmlOpDict.mathspaceEm (#rspace dict) * sz
                              val (ls, rs) = if isRtl then (rs0, ls0) else (ls0, rs0)
                              val b =
                                case bOpt of
                                  SOME bx => bx
                                | NONE =>
                                    let
                                      val () = tickNode ()
                                      val (mcCtx, moBg) = applyAttrsAndCss (cssCfgOpt, "mo", mc, c, moCommon)
                                      val msz = #sizePt mcCtx
                                      val vis0 = if #dir mcCtx = T.Rtl then mirrorRtl raw0 else raw0
                                      val vis = case #variant mcCtx of SOME v => MathmlOpDict.applyVariant (v, vis0) | NONE => vis0
                                      val sym = Option.getOpt (#symmetric moAttrs, #symmetric dict)
                                      val isLarge = #display mcCtx andalso Option.getOpt (#largeop moAttrs, #largeop dict)
                                      val rawTarget = if sym then symTargetH else asymTargetH
                                      val withLarge = if isLarge then Real.max (rawTarget, fuToPt (msz, #displayOperatorMinHeight mc)) else rawTarget
                                      val targetH = clampStretchTarget (msz, withLarge, msz, moAttrs)
                                      val sb0 = stretchOp (vis, true, targetH, sym, mcCtx)
                                      val sb =
                                        if sym then sb0
                                        else
                                          (* Align bottom of non-symmetric stretchy glyph to -maxNonStretchDesc *)
                                          let
                                            val dy = (maxNonStretchAsc - maxNonStretchDesc) * 0.5 - (#ascentPt sb0 - #descentPt sb0) * 0.5
                                          in
                                            {
                                              widthPt = #widthPt sb0,
                                              ascentPt = Real.max (0.0, #ascentPt sb0 + dy),
                                              descentPt = Real.max (0.0, #descentPt sb0 - dy),
                                              italicCorrPt = #italicCorrPt sb0,
                                              firstGid = #firstGid sb0, lastGid = #lastGid sb0,
                                              glyphCount = #glyphCount sb0,
                                              prims = shiftIPrims (0.0, dy, #prims sb0)
                                            }
                                          end
                                    in wrapBgAndTag ("mo", moBg, sb) end
                              val lb = #linebreak moAttrs
                              val isFence = Option.getOpt (#fence moAttrs, #fence dict)
                              val canBreak =
                                not isFence andalso lb <> SOME "nobreak" andalso lb <> SOME "badbreak"
                              val forceBreak = lb = SOME "newline"
                            in (ls, rs, b, canBreak, forceBreak) end
                        | T.Mspace {linebreak, ...} =>
                            let val forceBreak = linebreak = SOME "newline"
                            in (0.0, 0.0, Option.getOpt (bOpt, emptyIBox), false, forceBreak) end
                        | _ => (0.0, 0.0, Option.getOpt (bOpt, emptyIBox), false, false)
                    in build (rest, item :: acc) end
            in build (firstPass, []) end

          val items = if isRtl then List.rev logicalItems else logicalItems

          fun buildLine (lineItems : (real * real * ibox * bool * bool) list) : ibox =
            let
              fun lp ([], x, ma, md, fg, lg, cnt, lastIc, acc) =
                {
                  widthPt = Real.max (0.0, x), ascentPt = ma, descentPt = md, italicCorrPt = lastIc,
                  firstGid = fg, lastGid = lg, glyphCount = cnt, prims = List.rev acc
                }
                | lp ((ls, rs, b, _, _) :: rest, x, ma, md, fg, lg, cnt, _, acc) =
                    let
                      val x0 = x + ls
                      val fg' = case fg of NONE => #firstGid b | SOME _ => fg
                      val lg' = case #lastGid b of SOME _ => #lastGid b | NONE => lg
                      val nextX = x0 + #widthPt b + rs
                    in
                      lp (rest, nextX, Real.max (ma, #ascentPt b), Real.max (md, #descentPt b),
                          fg', lg', cnt + #glyphCount b, #italicCorrPt b,
                          List.revAppend (shiftIPrims (x0, 0.0, #prims b), acc))
                    end
            in lp (lineItems, 0.0, 0.0, 0.0, NONE, NONE, 0, 0.0, []) end

          val hasForceBreak = List.exists (fn (_, _, _, _, fb) => fb) items
          val breakLimit = if depth <= 2 then effMaxWidthOpt else NONE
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
                    [] => emptyIBox
                  | [single] => single
                  | first :: more =>
                      let
                        val lineGap = sz * 0.35
                        fun stack ([], _, maxW, totD, acc) =
                              {
                                widthPt = maxW, ascentPt = #ascentPt first, descentPt = totD,
                                italicCorrPt = 0.0, firstGid = #firstGid first, lastGid = NONE,
                                glyphCount = 0, prims = List.rev acc
                              }
                          | stack (lb :: lbs, prevBot, maxW, _, acc) =
                              let
                                val y = prevBot - lineGap - #ascentPt lb
                                val newBot = y - #descentPt lb
                              in
                                stack (lbs, newBot, Real.max (maxW, #widthPt lb), Real.max (0.0, ~newBot),
                                       List.revAppend (shiftIPrims (0.0, y, #prims lb), acc))
                              end
                      in stack (more, ~(#descentPt first), #widthPt first, #descentPt first, List.rev (#prims first)) end
                end
        in wrapBgAndTag (role, bgOpt, resultBox) end

      and layRadical (depth, role, bgOpt, c, radKids, idxOpt) : ibox =
        let
          val sz = #sizePt c
          val radC : ctx = {
            display = #display c, cramped = true, depth = #depth c,
            sizePt = sz, color = #color c, variant = #variant c, dir = #dir c
          }
          val bodyB = layRow (depth, role ^ "-body", NONE, radC, radKids)
          val gap = fuToPt (sz, if #display c then #radicalDisplayStyleVerticalGap mc else #radicalVerticalGap mc)
          val th = Real.max (0.4, fuToPt (sz, #radicalRuleThickness mc))
          val radH = #ascentPt bodyB + gap + th + #descentPt bodyB
          val surdB = stretchOp ("\226\136\154", true, radH, true, c)
          val degBoxOpt =
            Option.map (fn idxNode =>
              let
                val ic = {
                  display = false, cramped = false, depth = 2,
                  sizePt = scaleForDepth (mc, #depth c, 2, sz),
                  color = #color c, variant = #variant c, dir = #dir c
                }
              in lay (depth + 1, ic, idxNode) end) idxOpt
          val g = FontMath.layoutRadicalGeom {
            mathTable = mt,
            unitsPerEm = upmInt,
            sizePt = sz,
            display = #display c,
            radicand = boxMetricsOf bodyB,
            surd = boxMetricsOf surdB,
            degree = Option.map boxMetricsOf degBoxOpt,
            ruleOverhangPt = sz * 0.08
          }
          val degPrims = case degBoxOpt of NONE => [] | SOME db => shiftIPrims (#degX g, #degY g, #prims db)
          val vinc = ILeaf (LRule {
            xPt = #xPt (#rule g), yPt = #yPt (#rule g),
            widthPt = #widthPt (#rule g), heightPt = #heightPt (#rule g), color = #color c
          })
        in
          wrapBgAndTag (role, bgOpt, {
            widthPt = #widthPt g,
            ascentPt = #ascentPt g,
            descentPt = #descentPt g,
            italicCorrPt = 0.0,
            firstGid = NONE, lastGid = NONE, glyphCount = 0,
            prims = degPrims @ shiftIPrims (#surdX g, #surdY g, #prims surdB) @ [vinc] @ shiftIPrims (#radX g, 0.0, #prims bodyB)
          })
        end

      and layScripts (depth, role, bgOpt, c, baseNode, postPairs, prePairs, subShiftMinOpt, supShiftMinOpt) : ibox =
        let
          val sz = #sizePt c
          val baseB = lay (depth + 1, c, baseNode)
          val subC = scriptCtx (mc, c, true)
          val supC = scriptCtx (mc, c, #cramped c)
          val isSingle = (#glyphCount baseB = 1)
          val spaceAfter = fuToPt (sz, #spaceAfterScript mc)
          val isRtl = (#dir c = T.Rtl)

          fun measurePairs pairs =
            List.map (fn (sbOpt, spOpt) =>
              (Option.map (fn n => lay (depth + 1, subC, n)) sbOpt,
               Option.map (fn n => lay (depth + 1, supC, n)) spOpt)) pairs

          val preMeasured = measurePairs prePairs
          val postMeasured = measurePairs postPairs

          fun computePairGeom (isPre : bool, sbB : ibox option, spB : ibox option) =
            let
              val g = FontMath.layoutScriptsGeom {
                mathTable = mt,
                unitsPerEm = upmInt,
                sizePt = sz,
                cramped = #cramped c,
                isPre = isPre,
                singleChar = isSingle,
                baseFirstGid = #firstGid baseB,
                baseLastGid = #lastGid baseB,
                base = boxMetricsOf baseB,
                sub = Option.map boxMetricsOf sbB,
                sup = Option.map boxMetricsOf spB
              }
              val subShift0 = ~(#subY g)
              val supShift0 = #supY g
              val subShift = case subShiftMinOpt of SOME m => Real.max (subShift0, m) | NONE => subShift0
              val supShift = case supShiftMinOpt of SOME m => Real.max (supShift0, m) | NONE => supShift0
            in
              {
                g = g,
                subY = ~subShift,
                supY = supShift,
                asc = case spB of SOME sp => supShift + #ascentPt sp | NONE => 0.0,
                desc = case sbB of SOME sb => subShift + #descentPt sb | NONE => 0.0
              }
            end

          (* Right-aligned script pair (used for preScripts in LTR, postScripts in RTL) *)
          fun placeRightAlignedPairs ([], curX, maxA, maxD, acc) = (curX, maxA, maxD, acc)
            | placeRightAlignedPairs ((sbB, spB) :: rest, curX, maxA, maxD, acc) =
                let
                  val pg = computePairGeom (true, sbB, spB)
                  val subW = case sbB of SOME b => #widthPt b | NONE => 0.0
                  val supW = case spB of SOME b => #widthPt b | NONE => 0.0
                  val colW = Real.max (subW, supW)
                  val subPs = case sbB of SOME sb => shiftIPrims (curX + (colW - subW), #subY pg, #prims sb) | NONE => []
                  val supPs = case spB of SOME sp => shiftIPrims (curX + (colW - supW), #supY pg, #prims sp) | NONE => []
                in
                  placeRightAlignedPairs (rest, curX + colW + spaceAfter,
                    Real.max (maxA, #asc pg), Real.max (maxD, #desc pg),
                    List.revAppend (supPs, List.revAppend (subPs, acc)))
                end

          (* Left-aligned additional script pairs after the base / primary script pair *)
          fun placeLeftAlignedPairs ([], curX, maxA, maxD, acc) = (curX, maxA, maxD, acc)
            | placeLeftAlignedPairs ((sbB, spB) :: rest, curX, maxA, maxD, acc) =
                let
                  val pg = computePairGeom (true, sbB, spB)
                  val subW = case sbB of SOME b => #widthPt b | NONE => 0.0
                  val supW = case spB of SOME b => #widthPt b | NONE => 0.0
                  val colW = Real.max (subW, supW)
                  val subPs = case sbB of SOME sb => shiftIPrims (curX, #subY pg, #prims sb) | NONE => []
                  val supPs = case spB of SOME sp => shiftIPrims (curX, #supY pg, #prims sp) | NONE => []
                in
                  placeLeftAlignedPairs (rest, curX + colW + spaceAfter,
                    Real.max (maxA, #asc pg), Real.max (maxD, #desc pg),
                    List.revAppend (supPs, List.revAppend (subPs, acc)))
                end
        in
          if isRtl then
            let
              val (baseX, a1, d1, acc1) = placeRightAlignedPairs (List.rev postMeasured, 0.0, #ascentPt baseB, #descentPt baseB, [])
              val acc2 = List.revAppend (shiftIPrims (baseX, 0.0, #prims baseB), acc1)
              val (totW, totA, totD, acc3) = placeLeftAlignedPairs (List.rev preMeasured, baseX + #widthPt baseB, a1, d1, acc2)
            in
              wrapBgAndTag (role, bgOpt, {
                widthPt = totW, ascentPt = totA, descentPt = totD, italicCorrPt = 0.0,
                firstGid = NONE, lastGid = NONE, glyphCount = 0, prims = List.rev acc3
              })
            end
          else
            let
              val (baseX, a1, d1, acc1) = placeRightAlignedPairs (preMeasured, 0.0, #ascentPt baseB, #descentPt baseB, [])
              val acc2 = List.revAppend (shiftIPrims (baseX, 0.0, #prims baseB), acc1)
              val (afterFirstX, a2, d2, acc3, morePost) =
                case postMeasured of
                  [] => (baseX + #widthPt baseB, a1, d1, acc2, [])
                | (sbB, spB) :: rest =>
                    let
                      val pg = computePairGeom (false, sbB, spB)
                      val g = #g pg
                      val subX = Real.max (0.0, #subX g)
                      val supX = Real.max (0.0, #supX g)
                      val subPs = case sbB of SOME sb => shiftIPrims (baseX + subX, #subY pg, #prims sb) | NONE => []
                      val supPs = case spB of SOME sp => shiftIPrims (baseX + supX, #supY pg, #prims sp) | NONE => []
                      val subEnd = case sbB of SOME sb => subX + #widthPt sb | NONE => #widthPt baseB
                      val supEnd = case spB of SOME sp => supX + #widthPt sp | NONE => #widthPt baseB
                      val firstW = Real.max (#widthPt baseB, Real.max (subEnd, supEnd)) + spaceAfter
                    in
                      (baseX + firstW, Real.max (a1, #asc pg), Real.max (d1, #desc pg),
                       List.revAppend (supPs, List.revAppend (subPs, acc2)), rest)
                    end
              val (totW, totA, totD, acc4) = placeLeftAlignedPairs (morePost, afterFirstX, a2, d2, acc3)
            in
              wrapBgAndTag (role, bgOpt, {
                widthPt = totW, ascentPt = totA, descentPt = totD, italicCorrPt = 0.0,
                firstGid = NONE, lastGid = NONE, glyphCount = 0, prims = List.rev acc4
              })
            end
        end

      and layUnderOver (depth, role, bgOpt, c, baseNode, underOpt, overOpt, accentOpt, accentUnderOpt) : ibox =
        let
          (* Check movablelimits: in inline mode, movablelimits largeops behave like msub/msup/msubsup *)
          val movable =
            not (#display c) andalso
            (case baseNode of
               T.Mo {moAttrs, parts, ...} =>
                 let val d = MathmlOpDict.resolve (T.tokenText parts, MathmlOpDict.Prefix)
                 in Option.getOpt (#movablelimits moAttrs, #movablelimits d) end
             | _ => false)
        in
          if movable then layScripts (depth, role, bgOpt, c, baseNode, [(underOpt, overOpt)], [], NONE, NONE)
          else
            let
              val sz = #sizePt c
              fun opIsAccent (opt : T.node option) : bool =
                case opt of
                  SOME (T.Mo {moAttrs, parts, ...}) =>
                    let val d = MathmlOpDict.resolve (T.tokenText parts, MathmlOpDict.Postfix)
                    in Option.getOpt (#accent moAttrs, #accent d) end
                | _ => false
              val isAccentOver =
                case accentOpt of SOME b => b | NONE => opIsAccent overOpt
              val isAccentUnder =
                case accentUnderOpt of SOME b => b | NONE => opIsAccent underOpt

              val overC = if isAccentOver then c else scriptCtx (mc, c, #cramped c)
              val underC = if isAccentUnder then c else scriptCtx (mc, c, true)

              fun isHorizStretchyMo (n : T.node) : bool =
                case n of
                  T.Mo {moAttrs, parts, ...} =>
                    let
                      val s = T.tokenText parts
                      val d = MathmlOpDict.resolve (s, MathmlOpDict.Infix)
                    in Option.getOpt (#stretchy moAttrs, #stretchy d) andalso hasHorizStretch s end
                | _ => false

              fun layHorizMo (moCommon : T.common_attrs, moAttrs : T.mo_attrs, parts : T.token_part list, targetW : real, useCtx : ctx) : ibox =
                let
                  val () = tickNode ()
                  val (mcCtx, moBg) = applyAttrsAndCss (cssCfgOpt, "mo", mc, useCtx, moCommon)
                  val s0 = T.tokenText parts
                  val s = if #dir mcCtx = T.Rtl then mirrorRtl s0 else s0
                  val msz = #sizePt mcCtx
                  val tgt = clampStretchTarget (msz, targetW, msz, moAttrs)
                in wrapBgAndTag ("mo", moBg, stretchOp (s, false, tgt, false, mcCtx)) end

              fun layScript (opt : T.node option, targetW : real, useCtx : ctx) : ibox option =
                case opt of
                  NONE => NONE
                | SOME (n as T.Mo {attrs = moCommon, moAttrs, parts}) =>
                    let
                      val s = T.tokenText parts
                      val d = MathmlOpDict.resolve (s, MathmlOpDict.Postfix)
                    in
                      if Option.getOpt (#stretchy moAttrs, #stretchy d) andalso hasHorizStretch s then
                        SOME (layHorizMo (moCommon, moAttrs, parts, targetW, useCtx))
                      else SOME (lay (depth + 1, useCtx, n))
                    end
                | SOME n => SOME (lay (depth + 1, useCtx, n))

              val (baseB, underB, overB) =
                if isHorizStretchyMo baseNode then
                  let
                    val u0 = Option.map (fn n => lay (depth + 1, underC, n)) underOpt
                    val o0 = Option.map (fn n => lay (depth + 1, overC, n)) overOpt
                    val uw = case u0 of SOME b => #widthPt b | NONE => 0.0
                    val ow = case o0 of SOME b => #widthPt b | NONE => 0.0
                    val tgtW = Real.max (sz * 0.8, Real.max (uw, ow) + sz * 0.2)
                    val b0 =
                      case baseNode of
                        T.Mo {attrs = moCommon, moAttrs, parts} => layHorizMo (moCommon, moAttrs, parts, tgtW, c)
                      | _ => lay (depth + 1, c, baseNode)
                  in (b0, u0, o0) end
                else
                  let
                    val b0 = lay (depth + 1, c, baseNode)
                    val u0 = layScript (underOpt, #widthPt b0, underC)
                    val o0 = layScript (overOpt, #widthPt b0, overC)
                  in (b0, u0, o0) end

              val gOver = FontMath.layoutLimitsGeom {
                mathTable = mt, unitsPerEm = upmInt, sizePt = sz,
                isAccent = isAccentOver, base = boxMetricsOf baseB,
                under = NONE, over = Option.map boxMetricsOf overB
              }
              val gUnder = FontMath.layoutLimitsGeom {
                mathTable = mt, unitsPerEm = upmInt, sizePt = sz,
                isAccent = isAccentUnder, base = boxMetricsOf baseB,
                under = Option.map boxMetricsOf underB, over = NONE
              }
              val maxW = Real.max (#widthPt gOver, #widthPt gUnder)
              val baseX = (maxW - #widthPt baseB) * 0.5
              val overX =
                case overB of
                  NONE => 0.0
                | SOME ob =>
                    let val icHalf = if isAccentOver then 0.0 else #italicCorrPt baseB * 0.5
                    in (maxW - #widthPt ob) * 0.5 + icHalf end
              val underX =
                case underB of
                  NONE => 0.0
                | SOME ub =>
                    let val icHalf = if isAccentUnder then 0.0 else #italicCorrPt baseB * 0.5
                    in (maxW - #widthPt ub) * 0.5 - icHalf end
              val ps =
                shiftIPrims (baseX, 0.0, #prims baseB)
                @ (case overB of SOME ob => shiftIPrims (overX, #overY gOver, #prims ob) | NONE => [])
                @ (case underB of SOME ub => shiftIPrims (underX, #underY gUnder, #prims ub) | NONE => [])
            in
              wrapBgAndTag (role, bgOpt, {
                widthPt = maxW,
                ascentPt = #ascentPt gOver,
                descentPt = #descentPt gUnder,
                italicCorrPt = 0.0,
                firstGid = NONE, lastGid = NONE, glyphCount = 0,
                prims = ps
              })
            end
        end

      and layEnclose (depth, bgOpt, c, notations, children) : ibox =
        let
          val sz = #sizePt c
          val inner = layRow (depth, "menclose-inner", NONE, c, children)
          val hasCircle = List.exists (fn T.EnclCircle => true | _ => false) notations
          val pad = if hasCircle then sz * 0.3 else sz * 0.2
          val w = #widthPt inner + 2.0 * pad
          val asc = #ascentPt inner + pad
          val desc = #descentPt inner + pad
          val th = Real.max (0.5, fuToPt (sz, #fractionRuleThickness mc))
          val col = #color c
          val arrowLen = Real.min (sz * 0.3, Real.min (w, asc + desc) * 0.35)
          val decors = List.concat (List.map (fn not0 =>
            case not0 of
              T.EnclBox => [strokeOf (th, col, DrawPath.rect {minX = 0.0, minY = ~desc, maxX = w, maxY = asc})]
            | T.EnclRoundedbox => [strokeOf (th, col, DrawPath.roundedRect ({minX = 0.0, minY = ~desc, maxX = w, maxY = asc}, sz * 0.2, sz * 0.2))]
            | T.EnclCircle => [strokeOf (th, col, DrawPath.ellipse (G.pt (w * 0.5, (asc - desc) * 0.5), w * 0.5, (asc + desc) * 0.5))]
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
            | T.EnclNortheastarrow =>
                [strokeOf (th, col, lineSegs (0.0, ~desc, w, asc)),
                 strokeOf (th, col, lineSegs (w - arrowLen, asc, w, asc)),
                 strokeOf (th, col, lineSegs (w, asc - arrowLen, w, asc))]
            | T.EnclUpdiagonalarrow =>
                [strokeOf (th, col, lineSegs (0.0, ~desc, w, asc)),
                 strokeOf (th, col, lineSegs (w - arrowLen, asc, w, asc)),
                 strokeOf (th, col, lineSegs (w, asc - arrowLen, w, asc))]
            | T.EnclCustom _ => []) notations)
        in
          wrapBgAndTag ("menclose", bgOpt, {
            widthPt = w, ascentPt = asc, descentPt = desc, italicCorrPt = 0.0,
            firstGid = NONE, lastGid = NONE, glyphCount = 0,
            prims = shiftIPrims (pad, 0.0, #prims inner) @ decors
          })
        end

      and layTable (depth, bgOpt, c, ta : T.mtable_attrs, rows : T.mtable_row list) : ibox =
        let
          val nRows = length rows
        in
          if nRows = 0 then wrapBgAndTag ("mtable", bgOpt, emptyIBox)
          else if nRows > maxTableCells then
            MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-TABLE", "mtable row count exceeds maxTableCells")
          else
            let
              val sz = #sizePt c
              val axisPt = fuToPt (sz, #axisHeight mc)
              val isRtl = (#dir c = T.Rtl)
              val cellBaseC : ctx = {
                display = Option.getOpt (#displaystyle ta, false), cramped = false, depth = #depth c,
                sizePt = sz, color = #color c, variant = #variant c, dir = #dir c
              }

              (* Placed cell record with 2D grid coordinates and span *)
              type placed_cell = {
                row : int, col : int, rs : int, cs : int,
                box : ibox, halign : T.halign, valign : T.valign
              }

              fun pruneSpans (r, spans) = List.filter (fn (_, _, endR) => endR > r) spans
              fun findFreeCol (col, []) = col
                | findFreeCol (col, (s, e, _) :: rest) =
                    if col < s then col
                    else if col < e then findFreeCol (e, rest)
                    else findFreeCol (col, rest)
              fun insertSpan (sp as (s, _, _), []) = [sp]
                | insertSpan (sp as (s, _, _), (h as (hs, _, _)) :: rest) =
                    if s <= hs then sp :: h :: rest else h :: insertSpan (sp, rest)

              fun layoutCell (rowC : ctx, rowIdx : int, T.Mtd {attrs = mtdA, rowspan, columnspan, rowalign, columnalign, children}) =
                let
                  val () = tickNode ()
                  val rsDecl = Int.max (1, rowspan)
                  val csDecl = Int.max (1, columnspan)
                  val () = tickTableArea (rsDecl, csDecl)
                  val (c1, cBg) = applyAttrsAndCss (cssCfgOpt, "mtd", mc, rowC, mtdA)
                  val box = layRow (depth + 1, "mtd", cBg, c1, children)
                  val effRs = Int.min (rsDecl, nRows - rowIdx)
                in (effRs, csDecl, box, columnalign, rowalign) end

              val rowLabels = Array.array (nRows, NONE : (ibox * T.valign) option)
              val maxColRef = ref 0

              fun buildGrid ([], _, _, acc) = List.rev acc
                | buildGrid (row :: restRows, rIdx, activeSpans, acc) =
                    let
                      val () = tickNode ()
                      val active0 = pruneSpans (rIdx, activeSpans)
                      val (rowAttrs, labelOpt, cells) =
                        case row of
                          T.Mtr {attrs = ra, cells = cs} => (ra, NONE, cs)
                        | T.Mlabeledtr {attrs = ra, label = lbl, cells = cs} => (ra, SOME lbl, cs)
                      val (rowC, _) = applyAttrsAndCss (cssCfgOpt, "mtr", mc, cellBaseC, rowAttrs)
                      val () =
                        case labelOpt of
                          NONE => ()
                        | SOME (T.Mtd {attrs = la, rowalign = lra, children = lc, ...}) =>
                            let
                              val () = tickNode ()
                              val () = tickTableArea (1, 1)
                              val (lc1, lBg) = applyAttrsAndCss (cssCfgOpt, "mtd", mc, rowC, la)
                              val lb = layRow (depth + 1, "mtd", lBg, lc1, lc)
                              val lva = Option.getOpt (lra, listNthOrLast (#rowalign ta, rIdx, T.VAlignBaseline))
                            in Array.update (rowLabels, rIdx, SOME (lb, lva)) end
                      fun placeRowCells ([], _, act, cAcc) = (act, cAcc)
                        | placeRowCells (cell :: moreCells, curCol, act, cAcc) =
                            let
                              val col = findFreeCol (curCol, act)
                              val (effRs, cs, box, caOpt, raOpt) = layoutCell (rowC, rIdx, cell)
                              val endCol = col + cs
                              val () =
                                if endCol > maxTableCells then
                                  MathmlError.fail (MathmlError.LimitExceeded, "MML-LAY-TABLE", "mtable column count exceeds maxTableCells")
                                else if endCol > !maxColRef then maxColRef := endCol
                                else ()
                              val ha = Option.getOpt (caOpt, listNthOrLast (#columnalign ta, col, T.AlignCenter))
                              val va = Option.getOpt (raOpt, listNthOrLast (#rowalign ta, rIdx, T.VAlignBaseline))
                              val act' = if effRs > 1 then insertSpan ((col, endCol, rIdx + effRs), act) else act
                              val pc : placed_cell = {row = rIdx, col = col, rs = effRs, cs = cs, box = box, halign = ha, valign = va}
                            in placeRowCells (moreCells, endCol, act', pc :: cAcc) end
                      val (active1, acc1) = placeRowCells (cells, 0, active0, acc)
                    in buildGrid (restRows, rIdx + 1, active1, acc1) end

              val placedCells = buildGrid (rows, 0, [], [])
              val nCols = !maxColRef

              val colGaps = Array.tabulate (Int.max (0, nCols - 1), fn j =>
                let val l = listNthOrLast (#columnspacing ta, j, T.Em 0.8)
                in safeLen (0.0, maxDimPt, sz * 0.8, sz, sz, l) end)
              val rowGaps = Array.tabulate (Int.max (0, nRows - 1), fn i =>
                let val l = listNthOrLast (#rowspacing ta, i, T.Em 0.4)
                in safeLen (0.0, maxDimPt, sz * 0.4, sz, sz, l) end)

              (* Column widths: pass 1 single-col, pass 2 multi-col spans *)
              val colWidths = Array.array (nCols, 0.0)
              val () = List.app (fn pc : placed_cell =>
                if #cs pc = 1 andalso #col pc < nCols then
                  let val j = #col pc val w = #widthPt (#box pc)
                  in if w > Array.sub (colWidths, j) then Array.update (colWidths, j, w) else () end
                else ()) placedCells
              val () = List.app (fn pc : placed_cell =>
                if #cs pc > 1 then
                  let
                    val c0 = #col pc
                    val c1 = Int.min (nCols, c0 + #cs pc)
                    fun sumSpan (j, acc) =
                      if j >= c1 then acc
                      else
                        let val g = if j + 1 < c1 then Array.sub (colGaps, j) else 0.0
                        in sumSpan (j + 1, acc + Array.sub (colWidths, j) + g) end
                    val curW = sumSpan (c0, 0.0)
                    val need = #widthPt (#box pc) - curW
                    val spanN = Int.max (1, c1 - c0)
                  in
                    if need > 0.0 then
                      let val extra = need / Real.fromInt spanN
                          fun addLoop j =
                            if j >= c1 then ()
                            else (Array.update (colWidths, j, Array.sub (colWidths, j) + extra); addLoop (j + 1))
                      in addLoop c0 end
                    else ()
                  end
                else ()) placedCells
              val () =
                if #equalcolumns ta andalso nCols > 0 then
                  let
                    val maxW = Array.foldl Real.max 0.0 colWidths
                    fun setAll j = if j >= nCols then () else (Array.update (colWidths, j, maxW); setAll (j + 1))
                  in setAll 0 end
                else ()

              (* Row ascents/descents: pass 1 single-row + labels, pass 2 multi-row spans *)
              val rowAsc = Array.array (nRows, sz * 0.6)
              val rowDesc = Array.array (nRows, sz * 0.2)
              val () = List.app (fn pc : placed_cell =>
                if #rs pc = 1 then
                  let val r = #row pc
                      val a0 = #ascentPt (#box pc)
                      val d0 = #descentPt (#box pc)
                  in
                    if a0 > Array.sub (rowAsc, r) then Array.update (rowAsc, r, a0) else ();
                    if d0 > Array.sub (rowDesc, r) then Array.update (rowDesc, r, d0) else ()
                  end
                else ()) placedCells
              val () =
                let
                  fun checkLbls r =
                    if r >= nRows then ()
                    else
                      (case Array.sub (rowLabels, r) of
                         NONE => ()
                       | SOME (lb, _) =>
                           (if #ascentPt lb > Array.sub (rowAsc, r) then Array.update (rowAsc, r, #ascentPt lb) else ();
                            if #descentPt lb > Array.sub (rowDesc, r) then Array.update (rowDesc, r, #descentPt lb) else ());
                       checkLbls (r + 1))
                in checkLbls 0 end
              val () = List.app (fn pc : placed_cell =>
                if #rs pc > 1 then
                  let
                    val r0 = #row pc
                    val r1 = Int.min (nRows, r0 + #rs pc)
                    fun sumSpan (i, acc) =
                      if i >= r1 then acc
                      else
                        let val g = if i + 1 < r1 then Array.sub (rowGaps, i) else 0.0
                        in sumSpan (i + 1, acc + Array.sub (rowAsc, i) + Array.sub (rowDesc, i) + g) end
                    val curH = sumSpan (r0, 0.0)
                    val need = (#ascentPt (#box pc) + #descentPt (#box pc)) - curH
                  in
                    if need > 0.0 then
                      let val lastR = r1 - 1
                      in Array.update (rowDesc, lastR, Array.sub (rowDesc, lastR) + need) end
                    else ()
                  end
                else ()) placedCells
              val () =
                if #equalrows ta andalso nRows > 0 then
                  let
                    val maxA = Array.foldl Real.max 0.0 rowAsc
                    val maxD = Array.foldl Real.max 0.0 rowDesc
                    fun setAll i =
                      if i >= nRows then ()
                      else (Array.update (rowAsc, i, maxA); Array.update (rowDesc, i, maxD); setAll (i + 1))
                  in setAll 0 end
                else ()

              val (padX, padY) =
                case (#frame ta, #framespacing ta) of
                  (T.LineNone, NONE) => (0.0, 0.0)
                | (_, SOME (fx, fy)) =>
                    (safeLen (0.0, maxDimPt, sz * 0.3, sz, sz, fx),
                     safeLen (0.0, maxDimPt, sz * 0.3, sz, sz, fy))
                | (_, NONE) => (sz * 0.3, sz * 0.3)

              val maxLabelW =
                Array.foldl (fn (SOME (lb, _), m) => Real.max (m, #widthPt lb) | (NONE, m) => m) 0.0 rowLabels
              val hasLabels = maxLabelW > 0.0
              val labelOnLeft =
                case #side ta of
                  SOME s => String.isPrefix "left" (Ascii.toLower (Ascii.trim s))
                | NONE => false
              val labelGap = if hasLabels then sz * 0.8 else 0.0
              val gridLeft = if hasLabels andalso labelOnLeft then maxLabelW + labelGap else 0.0

              (* Column X starts in logical order (or mirrored for RTL) *)
              val colX = Array.array (nCols, gridLeft + padX)
              val innerGridW =
                let
                  fun sumCols (j, x) =
                    if j >= nCols then x
                    else
                      let val g = if j + 1 < nCols then Array.sub (colGaps, j) else 0.0
                      in sumCols (j + 1, x + Array.sub (colWidths, j) + g) end
                in sumCols (0, 0.0) end
              val () =
                let
                  fun setX (j, x) =
                    if j >= nCols then ()
                    else
                      let
                        val cw = Array.sub (colWidths, j)
                        val g = if j + 1 < nCols then Array.sub (colGaps, j) else 0.0
                      in
                        Array.update (colX, j,
                          if isRtl then gridLeft + padX + innerGridW - (x + cw)
                          else gridLeft + padX + x);
                        setX (j + 1, x + cw + g)
                      end
                in setX (0, 0.0) end

              val gridW = 2.0 * padX + innerGridW
              val gridRight = gridLeft + gridW
              val totW = gridW + (if hasLabels then maxLabelW + labelGap else 0.0)

              val innerGridH =
                let
                  fun sumRows (i, h) =
                    if i >= nRows then h
                    else
                      let val g = if i + 1 < nRows then Array.sub (rowGaps, i) else 0.0
                      in sumRows (i + 1, h + Array.sub (rowAsc, i) + Array.sub (rowDesc, i) + g) end
                in sumRows (0, 0.0) end
              val totH = 2.0 * padY + innerGridH

              val alignKey =
                case #align ta of
                  NONE => "axis"
                | SOME s =>
                    let val t = Ascii.toLower (Ascii.trim s)
                    in
                      if String.isPrefix "top" t then "top"
                      else if String.isPrefix "bottom" t then "bottom"
                      else if String.isPrefix "baseline" t then "baseline"
                      else if String.isPrefix "center" t then "center"
                      else "axis"
                    end
              val topY =
                case alignKey of
                  "top" => axisPt
                | "bottom" => axisPt + totH
                | "baseline" => totH * 0.5
                | _ => axisPt + totH * 0.5
              val botY = topY - totH

              val rowTop = Array.array (nRows, topY - padY)
              val () =
                let
                  fun setY (i, y) =
                    if i >= nRows then ()
                    else
                      let
                        val rh = Array.sub (rowAsc, i) + Array.sub (rowDesc, i)
                        val g = if i + 1 < nRows then Array.sub (rowGaps, i) else 0.0
                      in
                        Array.update (rowTop, i, y);
                        setY (i + 1, y - rh - g)
                      end
                in setY (0, topY - padY) end

              fun cellBaseY (r0 : int, rs : int, va : T.valign, b : ibox) : real =
                let
                  val yTop = Array.sub (rowTop, r0)
                  val lastR = Int.min (nRows - 1, r0 + rs - 1)
                  val yBot = Array.sub (rowTop, lastR) - Array.sub (rowAsc, lastR) - Array.sub (rowDesc, lastR)
                in
                  case va of
                    T.VAlignTop => yTop - #ascentPt b
                  | T.VAlignBottom => yBot + #descentPt b
                  | T.VAlignCenter => (yTop + yBot) * 0.5 - (#ascentPt b - #descentPt b) * 0.5
                  | T.VAlignAxis => (yTop + yBot) * 0.5 - axisPt
                  | T.VAlignBaseline => yTop - Array.sub (rowAsc, r0)
                end

              val cellPrims =
                List.foldl (fn (pc : placed_cell, acc) =>
                  let
                    val c0 = #col pc
                    val cLast = Int.min (nCols - 1, c0 + #cs pc - 1)
                    val x0 = Array.sub (colX, c0)
                    val xLast = Array.sub (colX, cLast)
                    val leftEdge = Real.min (x0, xLast)
                    val rightEdge = Real.max (x0 + Array.sub (colWidths, c0), xLast + Array.sub (colWidths, cLast))
                    val spanW = rightEdge - leftEdge
                    val b = #box pc
                    val dx =
                      case #halign pc of
                        T.AlignLeft => leftEdge
                      | T.AlignRight => leftEdge + (spanW - #widthPt b)
                      | T.AlignCenter => leftEdge + (spanW - #widthPt b) * 0.5
                    val dy = cellBaseY (#row pc, #rs pc, #valign pc, b)
                  in List.revAppend (shiftIPrims (dx, dy, #prims b), acc) end) [] placedCells

              val labelPrims =
                let
                  fun lp (r, acc) =
                    if r >= nRows then acc
                    else
                      case Array.sub (rowLabels, r) of
                        NONE => lp (r + 1, acc)
                      | SOME (lb, va) =>
                          let
                            val lx = if labelOnLeft then 0.0 else gridRight + labelGap
                            val ly = cellBaseY (r, 1, va, lb)
                          in lp (r + 1, List.revAppend (shiftIPrims (lx, ly, #prims lb), acc)) end
                in lp (0, []) end

              val rulePrims =
                let
                  val colLinePs =
                    let
                      fun lp (j, acc) =
                        if j >= nCols - 1 then acc
                        else
                          let val ls = listNthOrLast (#columnlines ta, j, T.LineNone)
                          in
                            if ls = T.LineNone then lp (j + 1, acc)
                            else
                              let
                                val gx =
                                  if isRtl then Array.sub (colX, j) - Array.sub (colGaps, j) * 0.5
                                  else Array.sub (colX, j) + Array.sub (colWidths, j) + Array.sub (colGaps, j) * 0.5
                                val st = strokeStyled (0.5, lineDashOf ls, #color c, lineSegs (gx, botY, gx, topY))
                              in lp (j + 1, st :: acc) end
                          end
                    in lp (0, []) end
                  val rowLinePs =
                    let
                      fun lp (i, acc) =
                        if i >= nRows - 1 then acc
                        else
                          let val ls = listNthOrLast (#rowlines ta, i, T.LineNone)
                          in
                            if ls = T.LineNone then lp (i + 1, acc)
                            else
                              let
                                val gy = Array.sub (rowTop, i) - Array.sub (rowAsc, i) - Array.sub (rowDesc, i) - Array.sub (rowGaps, i) * 0.5
                                val st = strokeStyled (0.5, lineDashOf ls, #color c, lineSegs (gridLeft, gy, gridRight, gy))
                              in lp (i + 1, st :: acc) end
                          end
                    in lp (0, []) end
                  val framePs =
                    if #frame ta = T.LineNone then []
                    else [strokeStyled (0.6, lineDashOf (#frame ta), #color c,
                            DrawPath.rect {minX = gridLeft, minY = botY, maxX = gridRight, maxY = topY})]
                in colLinePs @ rowLinePs @ framePs end
            in
              wrapBgAndTag ("mtable", bgOpt, {
                widthPt = totW,
                ascentPt = Real.max (0.0, topY),
                descentPt = Real.max (0.0, ~botY),
                italicCorrPt = 0.0,
                firstGid = NONE, lastGid = NONE, glyphCount = 0,
                prims = List.rev cellPrims @ List.rev labelPrims @ rulePrims
              })
            end
        end

      and layStack (depth, role, bgOpt, c, rows : T.node list) : ibox =
        let
          val sz = #sizePt c
          val boxes = List.map (fn r => lay (depth + 1, c, r)) rows
          val maxW = List.foldl (fn (b, m) => Real.max (m, #widthPt b)) 0.0 boxes
          val gap = sz * 0.25
          val totH = List.foldl (fn (b, s) => s + #ascentPt b + #descentPt b) 0.0 boxes + Real.fromInt (Int.max (0, length boxes - 1)) * gap
          fun place ([], _, acc) = List.rev acc
            | place (b :: bs, curTop, acc) =
                let
                  val baseY = curTop - #ascentPt b
                  val dx = maxW - #widthPt b (* right-aligned elementary arithmetic *)
                in
                  place (bs, curTop - (#ascentPt b + #descentPt b) - gap,
                         List.revAppend (shiftIPrims (dx, baseY, #prims b), acc))
                end
          val topY = totH * 0.5 + fuToPt (sz, #axisHeight mc)
        in
          wrapBgAndTag (role, bgOpt, {
            widthPt = maxW,
            ascentPt = Real.max (0.0, topY),
            descentPt = Real.max (0.0, totH - topY),
            italicCorrPt = 0.0,
            firstGid = NONE, lastGid = NONE, glyphCount = 0,
            prims = place (boxes, topY, [])
          })
        end

      val baseCtx : ctx = {
        display = (initDisp = T.Block), cramped = false, depth = 0,
        sizePt = baseSize, color = #defaultColor cfg, variant = NONE, dir = T.Ltr
      }
      val (initCtx, rootBgOpt) =
        case rootAttrsOpt of
          NONE => (baseCtx, NONE)
        | SOME ra => applyAttrsAndCss (cssCfgOpt, "math", mc, baseCtx, ra)
      val outIBox =
        let val b = lay (0, initCtx, rootNode)
        in
          case rootBgOpt of
            NONE => b
          | SOME _ => wrapBgAndTag ("math", rootBgOpt, b)
        end
    in materializeIBox outIBox end

  fun layoutNode (book : FontBook.t, cfg : layout_config, initDisp : T.display_mode) (rootNode : T.node) : layout_box =
    layoutInternal (book, cfg, initDisp, NONE, NONE) rootNode

  fun layout (book : FontBook.t, cfg : layout_config) (doc : T.document) : layout_box =
    let
      val da = #attrs doc
      val mergedDir = case #dir doc of SOME d => SOME d | NONE => #dir da
      val rootAttrs : T.common_attrs = {
        id = #id da, xref = #xref da, class = #class da, style = #style da, href = #href da,
        dir = mergedDir, mathcolor = #mathcolor da, mathbackground = #mathbackground da,
        mathsize = #mathsize da, mathvariant = #mathvariant da,
        displaystyle = #displaystyle da, scriptlevel = #scriptlevel da,
        intent = #intent da, arg = #arg da, extraAttrs = #extraAttrs da
      }
    in
      case #body doc of
        [] => emptyBox
      | [single] => layoutInternal (book, cfg, #display doc, SOME rootAttrs, #maxwidth doc) single
      | many =>
          layoutInternal (book, cfg, #display doc, SOME rootAttrs, #maxwidth doc)
            (T.Mrow {attrs = T.emptyAttrs, children = many})
    end
end
