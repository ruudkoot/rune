(* W3C SVG 1.1 and SVG 2 presentation properties, paint servers, and CSS
   declaration codecs (docs/plans/lib/svg.md, M6 part 2). *)

(* Implements: SVG_STYLE *)
structure SvgStyle : SVG_STYLE =
struct
  datatype paint =
      PaintNone
    | PaintCurrentColor
    | PaintColor of Color.t
    | PaintServer of {iri : string, fallback : paint option}
    | ContextFill
    | ContextStroke

  datatype fill_rule = NonZero | EvenOdd
  datatype linecap = Butt | RoundCap | SquareCap
  datatype linejoin = Miter | MiterClip | RoundJoin | Bevel | ArcsJoin
  datatype paint_step = StepFill | StepStroke | StepMarkers
  datatype vector_effect = VectorEffectNone | NonScalingStroke
  datatype text_anchor = AnchorStart | AnchorMiddle | AnchorEnd
  datatype dominant_baseline =
      BaselineAuto | BaselineCentral | BaselineMiddle
    | BaselineHanging | BaselineAlphabetic | BaselineIdeographic
    | BaselineTextBeforeEdge | BaselineTextAfterEdge
  datatype visibility = Visible | Hidden | Collapse
  datatype color_interp = InterpAuto | InterpSRgb | InterpLinearRgb

  type props = {
    fill : paint option,
    fillRule : fill_rule option,
    fillOpacity : real option,
    stroke : paint option,
    strokeWidth : CssValue.length option,
    strokeOpacity : real option,
    strokeLinecap : linecap option,
    strokeLinejoin : linejoin option,
    strokeMiterlimit : real option,
    strokeDasharray : CssValue.length list option,
    strokeDashoffset : CssValue.length option,
    opacity : real option,
    paintOrder : paint_step list option,
    vectorEffect : vector_effect option,
    markerStart : string option,
    markerMid : string option,
    markerEnd : string option,
    clipPath : string option,
    clipRule : fill_rule option,
    mask : string option,
    filter : string option,
    color : Color.t option,
    colorInterpolation : color_interp option,
    colorInterpolationFilters : color_interp option,
    display : string option,
    visibility : visibility option,
    overflow : string option,
    mixBlendMode : string option,
    isolation : string option,
    fontFamily : string option,
    fontSize : CssValue.length option,
    fontWeight : string option,
    fontStyle : string option,
    textAnchor : text_anchor option,
    dominantBaseline : dominant_baseline option,
    letterSpacing : CssValue.length option,
    whiteSpace : string option,
    customDecls : CssSyntax.declaration list
  }

  val empty : props = {
    fill = NONE,
    fillRule = NONE,
    fillOpacity = NONE,
    stroke = NONE,
    strokeWidth = NONE,
    strokeOpacity = NONE,
    strokeLinecap = NONE,
    strokeLinejoin = NONE,
    strokeMiterlimit = NONE,
    strokeDasharray = NONE,
    strokeDashoffset = NONE,
    opacity = NONE,
    paintOrder = NONE,
    vectorEffect = NONE,
    markerStart = NONE,
    markerMid = NONE,
    markerEnd = NONE,
    clipPath = NONE,
    clipRule = NONE,
    mask = NONE,
    filter = NONE,
    color = NONE,
    colorInterpolation = NONE,
    colorInterpolationFilters = NONE,
    display = NONE,
    visibility = NONE,
    overflow = NONE,
    mixBlendMode = NONE,
    isolation = NONE,
    fontFamily = NONE,
    fontSize = NONE,
    fontWeight = NONE,
    fontStyle = NONE,
    textAnchor = NONE,
    dominantBaseline = NONE,
    letterSpacing = NONE,
    whiteSpace = NONE,
    customDecls = []
  }

  (* ---- Internal ASCII and CSS helpers (via lib/unicode Ascii) ---- *)

  val asciiLower = Ascii.toLower
  val trimAscii = Ascii.trim

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs (cvs : CssSyntax.component_value list) : CssSyntax.component_value list =
    List.rev (dropWs (List.rev (dropWs cvs)))

  fun formatTrimmed (cvs : CssSyntax.component_value list) : string =
    trimAscii (CssSyntax.formatValues (trimWs cvs))

  fun propKey (name : string) : string =
    if String.isPrefix "--" name then name else asciiLower name

  fun removeCustomDecl (key : string, decls : CssSyntax.declaration list) : CssSyntax.declaration list =
    List.filter (fn d => propKey (#name d) <> key) decls

  fun upsertCustomDecl (decl : CssSyntax.declaration, decls : CssSyntax.declaration list)
      : CssSyntax.declaration list =
    let
      val k = propKey (#name decl)
    in
      removeCustomDecl (k, decls) @ [decl]
    end

  fun typedKeyPresent (p : props, k : string) : bool =
    case k of
      "fill" => Option.isSome (#fill p)
    | "fill-rule" => Option.isSome (#fillRule p)
    | "fill-opacity" => Option.isSome (#fillOpacity p)
    | "stroke" => Option.isSome (#stroke p)
    | "stroke-width" => Option.isSome (#strokeWidth p)
    | "stroke-opacity" => Option.isSome (#strokeOpacity p)
    | "stroke-linecap" => Option.isSome (#strokeLinecap p)
    | "stroke-linejoin" => Option.isSome (#strokeLinejoin p)
    | "stroke-miterlimit" => Option.isSome (#strokeMiterlimit p)
    | "stroke-dasharray" => Option.isSome (#strokeDasharray p)
    | "stroke-dashoffset" => Option.isSome (#strokeDashoffset p)
    | "opacity" => Option.isSome (#opacity p)
    | "paint-order" => Option.isSome (#paintOrder p)
    | "vector-effect" => Option.isSome (#vectorEffect p)
    | "marker-start" => Option.isSome (#markerStart p)
    | "marker-mid" => Option.isSome (#markerMid p)
    | "marker-end" => Option.isSome (#markerEnd p)
    | "clip-path" => Option.isSome (#clipPath p)
    | "clip-rule" => Option.isSome (#clipRule p)
    | "mask" => Option.isSome (#mask p)
    | "filter" => Option.isSome (#filter p)
    | "color" => Option.isSome (#color p)
    | "color-interpolation" => Option.isSome (#colorInterpolation p)
    | "color-interpolation-filters" => Option.isSome (#colorInterpolationFilters p)
    | "display" => Option.isSome (#display p)
    | "visibility" => Option.isSome (#visibility p)
    | "overflow" => Option.isSome (#overflow p)
    | "mix-blend-mode" => Option.isSome (#mixBlendMode p)
    | "isolation" => Option.isSome (#isolation p)
    | "font-family" => Option.isSome (#fontFamily p)
    | "font-size" => Option.isSome (#fontSize p)
    | "font-weight" => Option.isSome (#fontWeight p)
    | "font-style" => Option.isSome (#fontStyle p)
    | "text-anchor" => Option.isSome (#textAnchor p)
    | "dominant-baseline" => Option.isSome (#dominantBaseline p)
    | "letter-spacing" => Option.isSome (#letterSpacing p)
    | "white-space" => Option.isSome (#whiteSpace p)
    | _ => false

  fun merge (base : props, over : props) : props =
    let
      val overKeys = List.map (fn d => propKey (#name d)) (#customDecls over)
      fun inOverKeys k = List.exists (fn ok => ok = k) overKeys
      fun optOverKey (k : string, baseOpt : 'a option, overOpt : 'a option) : 'a option =
        case overOpt of
          SOME _ => overOpt
        | NONE => if inOverKeys k then NONE else baseOpt
      val keptBase =
        List.filter (fn d =>
          let val k = propKey (#name d)
          in not (inOverKeys k) andalso not (typedKeyPresent (over, k)) end)
          (#customDecls base)
    in
      {
        fill = optOverKey ("fill", #fill base, #fill over),
        fillRule = optOverKey ("fill-rule", #fillRule base, #fillRule over),
        fillOpacity = optOverKey ("fill-opacity", #fillOpacity base, #fillOpacity over),
        stroke = optOverKey ("stroke", #stroke base, #stroke over),
        strokeWidth = optOverKey ("stroke-width", #strokeWidth base, #strokeWidth over),
        strokeOpacity = optOverKey ("stroke-opacity", #strokeOpacity base, #strokeOpacity over),
        strokeLinecap = optOverKey ("stroke-linecap", #strokeLinecap base, #strokeLinecap over),
        strokeLinejoin = optOverKey ("stroke-linejoin", #strokeLinejoin base, #strokeLinejoin over),
        strokeMiterlimit = optOverKey ("stroke-miterlimit", #strokeMiterlimit base, #strokeMiterlimit over),
        strokeDasharray = optOverKey ("stroke-dasharray", #strokeDasharray base, #strokeDasharray over),
        strokeDashoffset = optOverKey ("stroke-dashoffset", #strokeDashoffset base, #strokeDashoffset over),
        opacity = optOverKey ("opacity", #opacity base, #opacity over),
        paintOrder = optOverKey ("paint-order", #paintOrder base, #paintOrder over),
        vectorEffect = optOverKey ("vector-effect", #vectorEffect base, #vectorEffect over),
        markerStart = optOverKey ("marker-start", #markerStart base, #markerStart over),
        markerMid = optOverKey ("marker-mid", #markerMid base, #markerMid over),
        markerEnd = optOverKey ("marker-end", #markerEnd base, #markerEnd over),
        clipPath = optOverKey ("clip-path", #clipPath base, #clipPath over),
        clipRule = optOverKey ("clip-rule", #clipRule base, #clipRule over),
        mask = optOverKey ("mask", #mask base, #mask over),
        filter = optOverKey ("filter", #filter base, #filter over),
        color = optOverKey ("color", #color base, #color over),
        colorInterpolation = optOverKey ("color-interpolation", #colorInterpolation base, #colorInterpolation over),
        colorInterpolationFilters =
          optOverKey ("color-interpolation-filters", #colorInterpolationFilters base, #colorInterpolationFilters over),
        display = optOverKey ("display", #display base, #display over),
        visibility = optOverKey ("visibility", #visibility base, #visibility over),
        overflow = optOverKey ("overflow", #overflow base, #overflow over),
        mixBlendMode = optOverKey ("mix-blend-mode", #mixBlendMode base, #mixBlendMode over),
        isolation = optOverKey ("isolation", #isolation base, #isolation over),
        fontFamily = optOverKey ("font-family", #fontFamily base, #fontFamily over),
        fontSize = optOverKey ("font-size", #fontSize base, #fontSize over),
        fontWeight = optOverKey ("font-weight", #fontWeight base, #fontWeight over),
        fontStyle = optOverKey ("font-style", #fontStyle base, #fontStyle over),
        textAnchor = optOverKey ("text-anchor", #textAnchor base, #textAnchor over),
        dominantBaseline = optOverKey ("dominant-baseline", #dominantBaseline base, #dominantBaseline over),
        letterSpacing = optOverKey ("letter-spacing", #letterSpacing base, #letterSpacing over),
        whiteSpace = optOverKey ("white-space", #whiteSpace base, #whiteSpace over),
        customDecls = keptBase @ #customDecls over
      }
    end

  (* ---- Paint parsing and formatting ---- *)

  fun parseSimplePaint (cvs : CssSyntax.component_value list) : paint option =
    case trimWs cvs of
      [] => NONE
    | [CssSyntax.Token (CssSyntax.Ident kw)] =>
        (case asciiLower kw of
           "none" => SOME PaintNone
         | "currentcolor" => SOME PaintCurrentColor
         | "context-fill" => SOME ContextFill
         | "context-stroke" => SOME ContextStroke
         | _ => Option.map PaintColor (Color.parse kw))
    | trimmed =>
        Option.map PaintColor (Color.parse (CssSyntax.formatValues trimmed))

  fun parsePaintCvs (cvs : CssSyntax.component_value list) : paint option =
    case trimWs cvs of
      [] => NONE
    | head :: rest =>
        (case CssValue.parseUrl [head] of
           SOME iri =>
             (case trimWs rest of
                [] => SOME (PaintServer {iri = iri, fallback = NONE})
              | fbCvs =>
                  (case parseSimplePaint fbCvs of
                     SOME fb => SOME (PaintServer {iri = iri, fallback = SOME fb})
                   | NONE => NONE))
         | NONE => parseSimplePaint (head :: rest))

  fun parsePaint (s : string) : paint option =
    let
      val trimmed = trimAscii s
    in
      if trimmed = "" then NONE
      else parsePaintCvs (CssSyntax.parseComponentValues trimmed)
    end

  fun formatUrl (iri : string) : string =
    let
      val n = String.size iri
      fun needsQuote i =
        if i >= n then false
        else
          let
            val c = String.sub (iri, i)
            val ordc = Char.ord c
          in
            ordc <= 0x20 orelse ordc >= 0x7F orelse c = #"\"" orelse c = #"'"
            orelse c = #"(" orelse c = #")" orelse c = #"\\"
            orelse needsQuote (i + 1)
          end
      fun hexLowerByte (k : int) : string =
        let
          fun dig d =
            if d < 10 then Char.chr (Char.ord #"0" + d)
            else Char.chr (Char.ord #"a" + (d - 10))
          val hi = k div 16
          val lo = k mod 16
        in
          if hi = 0 then String.str (dig lo)
          else String.implode [dig hi, dig lo]
        end
      fun escapeQuoted i acc =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val c = String.sub (iri, i)
            val ordc = Char.ord c
            val piece =
              if c = #"\"" then "\\\""
              else if c = #"\\" then "\\\\"
              else if ordc < 0x20 orelse ordc = 0x7F then
                "\\" ^ hexLowerByte ordc ^ " "
              else String.str c
          in
            escapeQuoted (i + 1) (piece :: acc)
          end
    in
      if n = 0 orelse needsQuote 0 then
        "url(\"" ^ escapeQuoted 0 [] ^ "\")"
      else
        "url(" ^ iri ^ ")"
    end

  fun formatPaint ({svg1_1} : {svg1_1 : bool}) (p : paint)
      : {value : string, extraOpacity : real option} =
    case p of
      PaintNone => {value = "none", extraOpacity = NONE}
    | PaintCurrentColor => {value = "currentColor", extraOpacity = NONE}
    | ContextFill => {value = "context-fill", extraOpacity = NONE}
    | ContextStroke => {value = "context-stroke", extraOpacity = NONE}
    | PaintColor c =>
        if svg1_1 then
          let val r = Color.toSvg1_1 c
          in {value = #color r, extraOpacity = #opacity r} end
        else
          {value = Color.toCss4 c, extraOpacity = NONE}
    | PaintServer {iri, fallback} =>
        let
          val u = formatUrl iri
        in
          case fallback of
            NONE => {value = u, extraOpacity = NONE}
          | SOME fb =>
              let val fbRes = formatPaint {svg1_1 = svg1_1} fb
              in {value = u ^ " " ^ #value fbRes, extraOpacity = #extraOpacity fbRes} end
        end

  (* ---- Typed property parsers ---- *)

  fun parseKeyword (cvs : CssSyntax.component_value list) : string option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Ident s)] => SOME (asciiLower s)
    | _ => NONE

  fun parseFillRule cvs =
    case parseKeyword cvs of
      SOME "nonzero" => SOME NonZero
    | SOME "evenodd" => SOME EvenOdd
    | _ => NONE

  fun parseLinecap cvs =
    case parseKeyword cvs of
      SOME "butt" => SOME Butt
    | SOME "round" => SOME RoundCap
    | SOME "square" => SOME SquareCap
    | _ => NONE

  fun parseLinejoin cvs =
    case parseKeyword cvs of
      SOME "miter" => SOME Miter
    | SOME "miter-clip" => SOME MiterClip
    | SOME "round" => SOME RoundJoin
    | SOME "bevel" => SOME Bevel
    | SOME "arcs" => SOME ArcsJoin
    | _ => NONE

  fun parseVectorEffect cvs =
    case parseKeyword cvs of
      SOME "none" => SOME VectorEffectNone
    | SOME "non-scaling-stroke" => SOME NonScalingStroke
    | _ => NONE

  fun parseTextAnchor cvs =
    case parseKeyword cvs of
      SOME "start" => SOME AnchorStart
    | SOME "middle" => SOME AnchorMiddle
    | SOME "end" => SOME AnchorEnd
    | _ => NONE

  fun parseDominantBaseline cvs =
    case parseKeyword cvs of
      SOME "auto" => SOME BaselineAuto
    | SOME "central" => SOME BaselineCentral
    | SOME "middle" => SOME BaselineMiddle
    | SOME "hanging" => SOME BaselineHanging
    | SOME "alphabetic" => SOME BaselineAlphabetic
    | SOME "ideographic" => SOME BaselineIdeographic
    | SOME "text-before-edge" => SOME BaselineTextBeforeEdge
    | SOME "text-after-edge" => SOME BaselineTextAfterEdge
    | _ => NONE

  fun parseVisibility cvs =
    case parseKeyword cvs of
      SOME "visible" => SOME Visible
    | SOME "hidden" => SOME Hidden
    | SOME "collapse" => SOME Collapse
    | _ => NONE

  fun parseColorInterp cvs =
    case parseKeyword cvs of
      SOME "auto" => SOME InterpAuto
    | SOME "srgb" => SOME InterpSRgb
    | SOME "linearrgb" => SOME InterpLinearRgb
    | _ => NONE

  fun parseOpacity (cvs : CssSyntax.component_value list) : real option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Number {value, ...})] =>
        if Real.isFinite value then SOME value else NONE
    | [CssSyntax.Token (CssSyntax.Percentage {value, ...})] =>
        if Real.isFinite value then SOME (value / 100.0) else NONE
    | _ => NONE

  fun parseFiniteNumber (cvs : CssSyntax.component_value list) : real option =
    case trimWs cvs of
      [CssSyntax.Token (CssSyntax.Number {value, ...})] =>
        if Real.isFinite value then SOME value else NONE
    | _ => NONE

  fun parseDasharray (cvs : CssSyntax.component_value list) : CssValue.length list option =
    case trimWs cvs of
      [] => NONE
    | [CssSyntax.Token (CssSyntax.Ident s)] =>
        if asciiLower s = "none" then SOME [] else NONE
    | items =>
        let
          fun go ([], expectingVal, acc) =
                if expectingVal then NONE else SOME (List.rev acc)
            | go (CssSyntax.Token CssSyntax.Whitespace :: rest, expectingVal, acc) =
                go (rest, expectingVal, acc)
            | go (CssSyntax.Token CssSyntax.Comma :: rest, expectingVal, acc) =
                if expectingVal orelse List.null acc then NONE
                else go (rest, true, acc)
            | go (cv :: rest, _, acc) =
                (case CssValue.parseLengthOrNumber [cv] of
                   SOME l => go (rest, false, l :: acc)
                 | NONE => NONE)
        in
          go (items, true, [])
        end

  fun parsePaintOrder (cvs : CssSyntax.component_value list) : paint_step list option =
    case trimWs cvs of
      [] => NONE
    | [CssSyntax.Token (CssSyntax.Ident s)] =>
        (case asciiLower s of
           "normal" => SOME [StepFill, StepStroke, StepMarkers]
         | "fill" => SOME [StepFill]
         | "stroke" => SOME [StepStroke]
         | "markers" => SOME [StepMarkers]
         | _ => NONE)
    | items =>
        let
          fun toStep s =
            case asciiLower s of
              "fill" => SOME StepFill
            | "stroke" => SOME StepStroke
            | "markers" => SOME StepMarkers
            | _ => NONE
          fun go ([], acc) =
                if List.null acc then NONE else SOME (List.rev acc)
            | go (CssSyntax.Token CssSyntax.Whitespace :: rest, acc) = go (rest, acc)
            | go (CssSyntax.Token (CssSyntax.Ident s) :: rest, acc) =
                (case toStep s of
                   SOME st =>
                     if List.exists (fn x => x = st) acc then NONE
                     else go (rest, st :: acc)
                 | NONE => NONE)
            | go _ = NONE
        in
          go (items, [])
        end

  (* ---- Field updaters ---- *)

  fun withCustom (p : props, decl : CssSyntax.declaration) : props =
    {
      fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
      stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
      strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
      strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
      strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
      paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
      markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
      clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
      color = #color p, colorInterpolation = #colorInterpolation p,
      colorInterpolationFilters = #colorInterpolationFilters p,
      display = #display p, visibility = #visibility p, overflow = #overflow p,
      mixBlendMode = #mixBlendMode p, isolation = #isolation p,
      fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
      fontStyle = #fontStyle p, textAnchor = #textAnchor p,
      dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
      whiteSpace = #whiteSpace p,
      customDecls = upsertCustomDecl (decl, #customDecls p)
    }

  fun applyOneDecl (decl : CssSyntax.declaration, p : props) : props =
    let
      val key = propKey (#name decl)
      val cvs = #value decl
      fun dropCust () = removeCustomDecl (key, #customDecls p)
      fun keepRaw () = withCustom (p, decl)
      fun nonEmptyStr () =
        let val s = formatTrimmed cvs
        in if s = "" then NONE else SOME s end
    in
      case key of
        "fill" =>
          (case parsePaintCvs cvs of
             SOME v => {
               fill = SOME v, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = NONE, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "fill-rule" =>
          (case parseFillRule cvs of
             SOME v => {
               fill = #fill p, fillRule = SOME v, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = NONE, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "fill-opacity" =>
          (case parseOpacity cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = SOME v,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = NONE,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke" =>
          (case parsePaintCvs cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = SOME v, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = NONE, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-width" =>
          (case CssValue.parseLengthOrNumber cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = SOME v, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = NONE, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-opacity" =>
          (case parseOpacity cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = SOME v,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = NONE,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-linecap" =>
          (case parseLinecap cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = SOME v, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = NONE, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-linejoin" =>
          (case parseLinejoin cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = SOME v,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = NONE,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-miterlimit" =>
          (case parseFiniteNumber cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = SOME v, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = NONE, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-dasharray" =>
          (case parseDasharray cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = SOME v,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = NONE,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "stroke-dashoffset" =>
          (case CssValue.parseLengthOrNumber cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = SOME v, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = NONE, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "opacity" =>
          (case parseOpacity cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = SOME v,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = NONE,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "paint-order" =>
          (case parsePaintOrder cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = SOME v, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = NONE, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "vector-effect" =>
          (case parseVectorEffect cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = SOME v,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = NONE,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "marker-start" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = SOME v, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "marker-mid" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = SOME v, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "marker-end" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = SOME v,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "clip-path" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = SOME v, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "clip-rule" =>
          (case parseFillRule cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = SOME v, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = NONE, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "mask" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = SOME v, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "filter" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = SOME v,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "color" =>
          (case CssValue.parseColor cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = SOME v, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = NONE, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "color-interpolation" =>
          (case parseColorInterp cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = SOME v,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = NONE,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "color-interpolation-filters" =>
          (case parseColorInterp cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = SOME v,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = NONE,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "display" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = SOME v, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "visibility" =>
          (case parseVisibility cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = SOME v, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = NONE, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "overflow" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = SOME v,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "mix-blend-mode" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = SOME v, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "isolation" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = SOME v,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "font-family" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = SOME v, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "font-size" =>
          (case CssValue.parseLengthOrNumber cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = SOME v, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = NONE, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "font-weight" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = SOME v,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "font-style" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = SOME v, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | "text-anchor" =>
          (case parseTextAnchor cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = SOME v,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = NONE,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "dominant-baseline" =>
          (case parseDominantBaseline cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = SOME v, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = NONE, letterSpacing = #letterSpacing p,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "letter-spacing" =>
          (case CssValue.parseLengthOrNumber cvs of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = SOME v,
               whiteSpace = #whiteSpace p, customDecls = dropCust ()
             }
           | NONE => withCustom ({
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = NONE,
               whiteSpace = #whiteSpace p, customDecls = #customDecls p
             }, decl))
      | "white-space" =>
          (case nonEmptyStr () of
             SOME v => {
               fill = #fill p, fillRule = #fillRule p, fillOpacity = #fillOpacity p,
               stroke = #stroke p, strokeWidth = #strokeWidth p, strokeOpacity = #strokeOpacity p,
               strokeLinecap = #strokeLinecap p, strokeLinejoin = #strokeLinejoin p,
               strokeMiterlimit = #strokeMiterlimit p, strokeDasharray = #strokeDasharray p,
               strokeDashoffset = #strokeDashoffset p, opacity = #opacity p,
               paintOrder = #paintOrder p, vectorEffect = #vectorEffect p,
               markerStart = #markerStart p, markerMid = #markerMid p, markerEnd = #markerEnd p,
               clipPath = #clipPath p, clipRule = #clipRule p, mask = #mask p, filter = #filter p,
               color = #color p, colorInterpolation = #colorInterpolation p,
               colorInterpolationFilters = #colorInterpolationFilters p,
               display = #display p, visibility = #visibility p, overflow = #overflow p,
               mixBlendMode = #mixBlendMode p, isolation = #isolation p,
               fontFamily = #fontFamily p, fontSize = #fontSize p, fontWeight = #fontWeight p,
               fontStyle = #fontStyle p, textAnchor = #textAnchor p,
               dominantBaseline = #dominantBaseline p, letterSpacing = #letterSpacing p,
               whiteSpace = SOME v, customDecls = dropCust ()
             }
           | NONE => keepRaw ())
      | _ => keepRaw ()
    end

  fun fromDeclarations (decls : CssSyntax.declaration list) : props =
    let
      fun step (d : CssSyntax.declaration, acc : props) : props =
        if asciiLower (#name d) = "marker" then
          let
            val expanded = CssValue.expandShorthand d
          in
            case expanded of
              [single] =>
                if asciiLower (#name single) = "marker" then withCustom (acc, single)
                else applyOneDecl (single, acc)
            | many => List.foldl applyOneDecl acc many
          end
        else
          applyOneDecl (d, acc)
    in
      List.foldl step empty decls
    end

  (* ---- Serialization to CssSyntax.declaration list ---- *)

  fun lengthUnitName (u : CssValue.length_unit) : string =
    case u of
      CssValue.Px => "px"
    | CssValue.Pt => "pt"
    | CssValue.Pc => "pc"
    | CssValue.Mm => "mm"
    | CssValue.Cm => "cm"
    | CssValue.In => "in"
    | CssValue.Q => "q"
    | CssValue.Em => "em"
    | CssValue.Ex => "ex"
    | CssValue.Ch => "ch"
    | CssValue.Rem => "rem"
    | CssValue.Lh => "lh"
    | CssValue.Vw => "vw"
    | CssValue.Vh => "vh"
    | CssValue.Vmin => "vmin"
    | CssValue.Vmax => "vmax"
    | CssValue.Percent => "%"

  fun angleUnitName (u : CssValue.angle_unit) : string =
    case u of
      CssValue.Deg => "deg"
    | CssValue.Grad => "grad"
    | CssValue.Rad => "rad"
    | CssValue.Turn => "turn"

  fun formatCalcPrec (prec : int) (parentPrec : int) (expr : CssValue.calc_expr) : string =
    let
      val fmt = SvgNum.formatWith prec
      fun wrap (myPrec, s) = if myPrec < parentPrec then "(" ^ s ^ ")" else s
    in
      case expr of
        CssValue.CalcNum x => fmt x
      | CssValue.CalcLen (x, u) => fmt x ^ lengthUnitName u
      | CssValue.CalcAngle (x, u) => fmt x ^ angleUnitName u
      | CssValue.CalcAdd (a, b) =>
          wrap (1, formatCalcPrec prec 1 a ^ " + " ^ formatCalcPrec prec 1 b)
      | CssValue.CalcSub (a, b) =>
          wrap (1, formatCalcPrec prec 1 a ^ " - " ^ formatCalcPrec prec 2 b)
      | CssValue.CalcMul (a, b) =>
          wrap (2, formatCalcPrec prec 2 a ^ " * " ^ formatCalcPrec prec 2 b)
      | CssValue.CalcDiv (a, b) =>
          wrap (2, formatCalcPrec prec 2 a ^ " / " ^ formatCalcPrec prec 3 b)
      | CssValue.CalcMin es =>
          "min(" ^ String.concatWith ", " (List.map (formatCalcPrec prec 0) es) ^ ")"
      | CssValue.CalcMax es =>
          "max(" ^ String.concatWith ", " (List.map (formatCalcPrec prec 0) es) ^ ")"
      | CssValue.CalcClamp (lo, v, hi) =>
          "clamp(" ^ formatCalcPrec prec 0 lo ^ ", " ^ formatCalcPrec prec 0 v
          ^ ", " ^ formatCalcPrec prec 0 hi ^ ")"
    end

  fun formatLengthPrec (prec : int) (len : CssValue.length) : string =
    case len of
      CssValue.ZeroLen => "0"
    | CssValue.DimLen (v, u) => SvgNum.formatWith prec v ^ lengthUnitName u
    | CssValue.CalcLength (e as CssValue.CalcMin _) => formatCalcPrec prec 0 e
    | CssValue.CalcLength (e as CssValue.CalcMax _) => formatCalcPrec prec 0 e
    | CssValue.CalcLength (e as CssValue.CalcClamp _) => formatCalcPrec prec 0 e
    | CssValue.CalcLength expr => "calc(" ^ formatCalcPrec prec 0 expr ^ ")"

  fun formatFillRule NonZero = "nonzero"
    | formatFillRule EvenOdd = "evenodd"

  fun formatLinecap Butt = "butt"
    | formatLinecap RoundCap = "round"
    | formatLinecap SquareCap = "square"

  fun formatLinejoin Miter = "miter"
    | formatLinejoin MiterClip = "miter-clip"
    | formatLinejoin RoundJoin = "round"
    | formatLinejoin Bevel = "bevel"
    | formatLinejoin ArcsJoin = "arcs"

  fun formatPaintStep StepFill = "fill"
    | formatPaintStep StepStroke = "stroke"
    | formatPaintStep StepMarkers = "markers"

  fun formatVectorEffect VectorEffectNone = "none"
    | formatVectorEffect NonScalingStroke = "non-scaling-stroke"

  fun formatColorInterp InterpAuto = "auto"
    | formatColorInterp InterpSRgb = "sRGB"
    | formatColorInterp InterpLinearRgb = "linearRGB"

  fun formatVisibility Visible = "visible"
    | formatVisibility Hidden = "hidden"
    | formatVisibility Collapse = "collapse"

  fun formatTextAnchor AnchorStart = "start"
    | formatTextAnchor AnchorMiddle = "middle"
    | formatTextAnchor AnchorEnd = "end"

  fun formatDominantBaseline BaselineAuto = "auto"
    | formatDominantBaseline BaselineCentral = "central"
    | formatDominantBaseline BaselineMiddle = "middle"
    | formatDominantBaseline BaselineHanging = "hanging"
    | formatDominantBaseline BaselineAlphabetic = "alphabetic"
    | formatDominantBaseline BaselineIdeographic = "ideographic"
    | formatDominantBaseline BaselineTextBeforeEdge = "text-before-edge"
    | formatDominantBaseline BaselineTextAfterEdge = "text-after-edge"

  fun mkDecl (name : string, valueStr : string) : CssSyntax.declaration =
    {name = name, value = CssSyntax.parseComponentValues valueStr, important = false}

  fun combineOpacity (extra : real option, existing : real option) : real option =
    case (extra, existing) of
      (SOME a, SOME b) => SOME (a * b)
    | (SOME a, NONE) => SOME a
    | (NONE, opt) => opt

  fun toDeclarations ({svg1_1, precision} : {svg1_1 : bool, precision : int}) (p : props)
      : CssSyntax.declaration list =
    let
      val fmtNum = SvgNum.formatWith precision
      val fmtLen = formatLengthPrec precision
      val accRef = ref ([] : CssSyntax.declaration list)
      fun emit (name, valueStr) = accRef := mkDecl (name, valueStr) :: !accRef
      fun emitOpt (name, f, opt) =
        case opt of
          NONE => ()
        | SOME v => emit (name, f v)

      val fillExtraOp =
        case #fill p of
          NONE => NONE
        | SOME pt =>
            let val r = formatPaint {svg1_1 = svg1_1} pt
            in emit ("fill", #value r); #extraOpacity r end
      val effFillOp = combineOpacity (fillExtraOp, #fillOpacity p)

      val () = emitOpt ("fill-rule", formatFillRule, #fillRule p)
      val () = emitOpt ("fill-opacity", fmtNum, effFillOp)

      val strokeExtraOp =
        case #stroke p of
          NONE => NONE
        | SOME pt =>
            let val r = formatPaint {svg1_1 = svg1_1} pt
            in emit ("stroke", #value r); #extraOpacity r end
      val effStrokeOp = combineOpacity (strokeExtraOp, #strokeOpacity p)

      val () = emitOpt ("stroke-width", fmtLen, #strokeWidth p)
      val () = emitOpt ("stroke-opacity", fmtNum, effStrokeOp)
      val () = emitOpt ("stroke-linecap", formatLinecap, #strokeLinecap p)
      val () = emitOpt ("stroke-linejoin", formatLinejoin, #strokeLinejoin p)
      val () = emitOpt ("stroke-miterlimit", fmtNum, #strokeMiterlimit p)
      val () =
        emitOpt
          ("stroke-dasharray",
           fn [] => "none" | ls => String.concatWith " " (List.map fmtLen ls),
           #strokeDasharray p)
      val () = emitOpt ("stroke-dashoffset", fmtLen, #strokeDashoffset p)
      val () = emitOpt ("opacity", fmtNum, #opacity p)
      val () =
        emitOpt
          ("paint-order",
           fn [] => "normal" | ss => String.concatWith " " (List.map formatPaintStep ss),
           #paintOrder p)
      val () = emitOpt ("vector-effect", formatVectorEffect, #vectorEffect p)
      val () = emitOpt ("marker-start", fn s => s, #markerStart p)
      val () = emitOpt ("marker-mid", fn s => s, #markerMid p)
      val () = emitOpt ("marker-end", fn s => s, #markerEnd p)
      val () = emitOpt ("clip-path", fn s => s, #clipPath p)
      val () = emitOpt ("clip-rule", formatFillRule, #clipRule p)
      val () = emitOpt ("mask", fn s => s, #mask p)
      val () = emitOpt ("filter", fn s => s, #filter p)
      val () =
        emitOpt
          ("color",
           fn c => if svg1_1 then #color (Color.toSvg1_1 c) else Color.toCss4 c,
           #color p)
      val () = emitOpt ("color-interpolation", formatColorInterp, #colorInterpolation p)
      val () =
        emitOpt ("color-interpolation-filters", formatColorInterp, #colorInterpolationFilters p)
      val () = emitOpt ("display", fn s => s, #display p)
      val () = emitOpt ("visibility", formatVisibility, #visibility p)
      val () = emitOpt ("overflow", fn s => s, #overflow p)
      val () = emitOpt ("mix-blend-mode", fn s => s, #mixBlendMode p)
      val () = emitOpt ("isolation", fn s => s, #isolation p)
      val () = emitOpt ("font-family", fn s => s, #fontFamily p)
      val () = emitOpt ("font-size", fmtLen, #fontSize p)
      val () = emitOpt ("font-weight", fn s => s, #fontWeight p)
      val () = emitOpt ("font-style", fn s => s, #fontStyle p)
      val () = emitOpt ("text-anchor", formatTextAnchor, #textAnchor p)
      val () = emitOpt ("dominant-baseline", formatDominantBaseline, #dominantBaseline p)
      val () = emitOpt ("letter-spacing", fmtLen, #letterSpacing p)
      val () = emitOpt ("white-space", fn s => s, #whiteSpace p)
    in
      List.rev (!accRef) @ #customDecls p
    end
end
