(* Plotting and diagram builder DSL for lib/svg (docs/plans/lib/svg.md, M8). *)

(* Implements: SVG_BUILD *)
structure SvgBuild :> SVG_BUILD =
struct
  type mod_fn = Svg.common -> Svg.common

  (* ---- Small deterministic ASCII helpers ---- *)

  fun isWsp (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun left i = if i < n andalso isWsp (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isWsp (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun asciiLowerChar (c : char) : char =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun asciiLower (s : string) : string =
    CharVector.tabulate (String.size s, fn i => asciiLowerChar (String.sub (s, i)))

  fun pxLen (v : real) : CssValue.length =
    CssValue.DimLen (v, CssValue.Px)

  fun normalizeUrlRef (raw : string) : string =
    let
      val t = trimAscii raw
      val lo = asciiLower t
    in
      if lo = "none" then "none"
      else if String.isPrefix "url(" lo then t
      else if String.isPrefix "#" t then "url(" ^ t ^ ")"
      else "url(#" ^ t ^ ")"
    end

  (* ---- Record updaters for Svg.common and SvgStyle.props ---- *)

  fun withStyle (f : SvgStyle.props -> SvgStyle.props) (c : Svg.common) : Svg.common = {
    id = #id c,
    classes = #classes c,
    lang = #lang c,
    tabindex = #tabindex c,
    transform = #transform c,
    style = f (#style c),
    inlineStyle = #inlineStyle c,
    ariaLabel = #ariaLabel c,
    role = #role c,
    dataAttrs = #dataAttrs c,
    extraAttrs = #extraAttrs c
  }

  fun setFill (p : SvgStyle.paint option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = p,
    fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setFillRule (r : SvgStyle.fill_rule option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = r, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setFillOpacity (a : real option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = a,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setStroke (p : SvgStyle.paint option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = p, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setStrokeWidth (w : CssValue.length option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = w, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setStrokeOpacity (a : real option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = a,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setLinecap (lc : SvgStyle.linecap option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = lc, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setLinejoin (lj : SvgStyle.linejoin option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = lj,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setDash (ds : CssValue.length list option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = ds,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setDashOffset (d : CssValue.length option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = d, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setOpacity (a : real option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = a,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setPaintOrder (po : SvgStyle.paint_step list option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = po, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setVectorEffect (ve : SvgStyle.vector_effect option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = ve,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setMarkerStart (m : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = m, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setMarkerMid (m : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = m, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setMarkerEnd (m : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = m,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setClipPath (cp : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = cp, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setMask (m : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = m, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setFilter (f : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = f,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setFontFamily (fam : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = fam, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setFontSize (sz : CssValue.length option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = sz, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setFontWeight (w : string option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = w,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setTextAnchor (a : SvgStyle.text_anchor option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = a,
    dominantBaseline = #dominantBaseline s, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  fun setDominantBaseline (b : SvgStyle.dominant_baseline option) (s : SvgStyle.props) : SvgStyle.props = {
    fill = #fill s, fillRule = #fillRule s, fillOpacity = #fillOpacity s,
    stroke = #stroke s, strokeWidth = #strokeWidth s, strokeOpacity = #strokeOpacity s,
    strokeLinecap = #strokeLinecap s, strokeLinejoin = #strokeLinejoin s,
    strokeMiterlimit = #strokeMiterlimit s, strokeDasharray = #strokeDasharray s,
    strokeDashoffset = #strokeDashoffset s, opacity = #opacity s,
    paintOrder = #paintOrder s, vectorEffect = #vectorEffect s,
    markerStart = #markerStart s, markerMid = #markerMid s, markerEnd = #markerEnd s,
    clipPath = #clipPath s, clipRule = #clipRule s, mask = #mask s, filter = #filter s,
    color = #color s, colorInterpolation = #colorInterpolation s,
    colorInterpolationFilters = #colorInterpolationFilters s,
    display = #display s, visibility = #visibility s, overflow = #overflow s,
    mixBlendMode = #mixBlendMode s, isolation = #isolation s,
    fontFamily = #fontFamily s, fontSize = #fontSize s, fontWeight = #fontWeight s,
    fontStyle = #fontStyle s, textAnchor = #textAnchor s,
    dominantBaseline = b, letterSpacing = #letterSpacing s,
    whiteSpace = #whiteSpace s, customDecls = #customDecls s
  }

  (* ---- Public modifiers ---- *)

  fun id (s : string) (c : Svg.common) : Svg.common = {
    id = SOME s,
    classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
    ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c,
    extraAttrs = #extraAttrs c
  }

  fun cls (name : string) (c : Svg.common) : Svg.common =
    let val t = trimAscii name
    in
      if t = "" orelse List.exists (fn x => x = t) (#classes c) then c
      else {
        id = #id c,
        classes = #classes c @ [t], lang = #lang c, tabindex = #tabindex c,
        transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
        ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c,
        extraAttrs = #extraAttrs c
      }
    end

  fun classes (names : string list) (c : Svg.common) : Svg.common =
    List.foldl (fn (name, acc) => cls name acc) c names

  fun fill (p : SvgStyle.paint) : mod_fn = withStyle (setFill (SOME p))
  fun fillColor (col : Color.t) : mod_fn = fill (SvgStyle.PaintColor col)

  fun fillHex (s : string) : mod_fn =
    case Color.parse s of
      SOME col => fillColor col
    | NONE => raise Svg.SvgError {code = "SVG-INVALID-COLOR", message = "invalid fill color: " ^ s}

  fun fillRef (idStr : string) : mod_fn =
    let
      val t = trimAscii idStr
      val iri = if String.isPrefix "#" t then t else "#" ^ t
    in
      fill (SvgStyle.PaintServer {iri = iri, fallback = NONE})
    end

  val noFill : mod_fn = fill SvgStyle.PaintNone
  fun fillOpacity (a : real) : mod_fn = withStyle (setFillOpacity (SOME a))
  fun fillRule (r : SvgStyle.fill_rule) : mod_fn = withStyle (setFillRule (SOME r))

  fun stroke (p : SvgStyle.paint) : mod_fn = withStyle (setStroke (SOME p))
  fun strokeColor (col : Color.t) : mod_fn = stroke (SvgStyle.PaintColor col)

  fun strokeHex (s : string) : mod_fn =
    case Color.parse s of
      SOME col => strokeColor col
    | NONE => raise Svg.SvgError {code = "SVG-INVALID-COLOR", message = "invalid stroke color: " ^ s}

  fun strokeWidth (w : real) : mod_fn = withStyle (setStrokeWidth (SOME (pxLen w)))
  fun strokeOpacity (a : real) : mod_fn = withStyle (setStrokeOpacity (SOME a))
  fun linecap (lc : SvgStyle.linecap) : mod_fn = withStyle (setLinecap (SOME lc))
  fun linejoin (lj : SvgStyle.linejoin) : mod_fn = withStyle (setLinejoin (SOME lj))
  fun dash (xs : real list) : mod_fn = withStyle (setDash (SOME (List.map pxLen xs)))
  fun dashOffset (off : real) : mod_fn = withStyle (setDashOffset (SOME (pxLen off)))
  fun opacity (a : real) : mod_fn = withStyle (setOpacity (SOME a))
  fun paintOrder (steps : SvgStyle.paint_step list) : mod_fn = withStyle (setPaintOrder (SOME steps))
  val nonScalingStroke : mod_fn = withStyle (setVectorEffect (SOME SvgStyle.NonScalingStroke))

  fun appendTransform (ts : SvgTransform.t) (c : Svg.common) : Svg.common = {
    id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = #transform c @ ts,
    style = #style c, inlineStyle = #inlineStyle c,
    ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c,
    extraAttrs = #extraAttrs c
  }

  fun translate (dx : real, dy : real) : mod_fn =
    appendTransform [SvgTransform.Translate (dx, SOME dy)]

  fun scale (sx : real, sy : real) : mod_fn =
    appendTransform [SvgTransform.Scale (sx, SOME sy)]

  fun rotate (deg : real) : mod_fn =
    appendTransform [SvgTransform.Rotate {angleDeg = deg, center = NONE}]

  fun rotateAround (deg : real, cx : real, cy : real) : mod_fn =
    appendTransform [SvgTransform.Rotate {angleDeg = deg, center = SOME (cx, cy)}]

  fun matrix (m : Geom2d.matrix) : mod_fn =
    appendTransform [SvgTransform.Matrix m]

  fun transform (ts : SvgTransform.t) : mod_fn =
    appendTransform ts

  fun markerStart (s : string) : mod_fn = withStyle (setMarkerStart (SOME (normalizeUrlRef s)))
  fun markerMid (s : string) : mod_fn = withStyle (setMarkerMid (SOME (normalizeUrlRef s)))
  fun markerEnd (s : string) : mod_fn = withStyle (setMarkerEnd (SOME (normalizeUrlRef s)))
  fun clipPath (s : string) : mod_fn = withStyle (setClipPath (SOME (normalizeUrlRef s)))
  fun mask (s : string) : mod_fn = withStyle (setMask (SOME (normalizeUrlRef s)))
  fun filter (s : string) : mod_fn = withStyle (setFilter (SOME (normalizeUrlRef s)))

  fun fontFamily (fam : string) : mod_fn = withStyle (setFontFamily (SOME fam))
  fun fontSize (px : real) : mod_fn = withStyle (setFontSize (SOME (pxLen px)))
  fun fontWeight (w : string) : mod_fn = withStyle (setFontWeight (SOME w))
  val anchorStart : mod_fn = withStyle (setTextAnchor (SOME SvgStyle.AnchorStart))
  val anchorMiddle : mod_fn = withStyle (setTextAnchor (SOME SvgStyle.AnchorMiddle))
  val anchorEnd : mod_fn = withStyle (setTextAnchor (SOME SvgStyle.AnchorEnd))
  val baselineMiddle : mod_fn = withStyle (setDominantBaseline (SOME SvgStyle.BaselineMiddle))
  val baselineCentral : mod_fn = withStyle (setDominantBaseline (SOME SvgStyle.BaselineCentral))
  val baselineHanging : mod_fn = withStyle (setDominantBaseline (SOME SvgStyle.BaselineHanging))

  fun ariaLabel (label : string) (c : Svg.common) : Svg.common = {
    id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
    ariaLabel = SOME label, role = #role c, dataAttrs = #dataAttrs c,
    extraAttrs = #extraAttrs c
  }

  fun role (r : string) (c : Svg.common) : Svg.common = {
    id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
    transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
    ariaLabel = #ariaLabel c, role = SOME r, dataAttrs = #dataAttrs c,
    extraAttrs = #extraAttrs c
  }

  fun upsertData (k : string, v : string, xs : (string * string) list) : (string * string) list =
    case xs of
      [] => [(k, v)]
    | (k0, v0) :: rest =>
        if k0 = k then (k, v) :: rest
        else (k0, v0) :: upsertData (k, v, rest)

  fun data (k : string, v : string) (c : Svg.common) : Svg.common =
    let
      val key =
        if String.isPrefix "data-" k andalso String.size k > 5 then
          String.extract (k, 5, NONE)
        else k
    in
      {
        id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
        transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
        ariaLabel = #ariaLabel c, role = #role c,
        dataAttrs = upsertData (key, v, #dataAttrs c),
        extraAttrs = #extraAttrs c
      }
    end

  fun upsertExtraAttr (a : Xml.attribute, xs : Xml.attribute list) : Xml.attribute list =
    case xs of
      [] => [a]
    | x :: rest =>
        if #uri (#name x) = #uri (#name a) andalso #localName (#name x) = #localName (#name a) then
          a :: rest
        else x :: upsertExtraAttr (a, rest)

  fun rawAttr (k : string, v : string) (c : Svg.common) : Svg.common =
    let
      val attr : Xml.attribute = {
        name = {uri = NONE, localName = k, prefix = NONE},
        value = v,
        attrType = XmlDtd.CData,
        specified = true
      }
    in
      {
        id = #id c, classes = #classes c, lang = #lang c, tabindex = #tabindex c,
        transform = #transform c, style = #style c, inlineStyle = #inlineStyle c,
        ariaLabel = #ariaLabel c, role = #role c, dataAttrs = #dataAttrs c,
        extraAttrs = upsertExtraAttr (attr, #extraAttrs c)
      }
    end

  fun applyMods (mods : mod_fn list) : Svg.common =
    List.foldl (fn (m, c) => m c) Svg.emptyCommon mods

  (* ---- Constructors ---- *)

  fun docViewBox
        ({width, height, viewBox} : {width : real option, height : real option, viewBox : Svg.view_box})
        (children : Svg.node list) : Svg.document = {
    profile = Svg.Svg2,
    baseUri = NONE,
    prolog = [],
    root = {
      width = Option.map pxLen width,
      height = Option.map pxLen height,
      viewBox = SOME viewBox,
      preserveAspectRatio = NONE,
      namespaces = [{prefix = NONE, uri = Svg.svgNamespace}],
      common = Svg.emptyCommon,
      children = children
    },
    epilog = []
  }

  fun doc ({width, height} : {width : real, height : real}) (children : Svg.node list) : Svg.document =
    docViewBox
      {width = SOME width, height = SOME height,
       viewBox = {minX = 0.0, minY = 0.0, width = width, height = height}}
      children

  fun g (mods : mod_fn list) (children : Svg.node list) : Svg.node =
    Svg.Group {common = applyMods mods, children = children}

  fun defs (children : Svg.node list) : Svg.node =
    Svg.Defs {common = Svg.emptyCommon, children = children}

  fun symbol (mods : mod_fn list) (vb : Svg.view_box) (children : Svg.node list) : Svg.node =
    Svg.Symbol {
      viewBox = SOME vb,
      preserveAspectRatio = NONE,
      refX = NONE,
      refY = NONE,
      width = NONE,
      height = NONE,
      common = applyMods mods,
      children = children
    }

  fun use (mods : mod_fn list) ({href, x, y} : {href : string, x : real, y : real}) : Svg.node =
    Svg.Use {
      href = href,
      x = SOME (pxLen x),
      y = SOME (pxLen y),
      width = NONE,
      height = NONE,
      common = applyMods mods
    }

  fun anchor (mods : mod_fn list) (href : string) (children : Svg.node list) : Svg.node =
    Svg.Anchor {
      href = SOME href,
      target = NONE,
      download = NONE,
      rel = NONE,
      common = applyMods mods,
      children = children
    }

  fun rect (mods : mod_fn list) ({x, y, width, height} : {x : real, y : real, width : real, height : real})
      : Svg.node =
    Svg.Shape {
      shape = Svg.Rect {
        x = SOME (pxLen x),
        y = SOME (pxLen y),
        width = pxLen width,
        height = pxLen height,
        rx = NONE,
        ry = NONE
      },
      common = applyMods mods,
      children = []
    }

  fun roundedRect (mods : mod_fn list)
        ({x, y, width, height, rx, ry} : {x : real, y : real, width : real, height : real, rx : real, ry : real})
      : Svg.node =
    Svg.Shape {
      shape = Svg.Rect {
        x = SOME (pxLen x),
        y = SOME (pxLen y),
        width = pxLen width,
        height = pxLen height,
        rx = SOME (pxLen rx),
        ry = SOME (pxLen ry)
      },
      common = applyMods mods,
      children = []
    }

  fun circle (mods : mod_fn list) ({cx, cy, r} : {cx : real, cy : real, r : real}) : Svg.node =
    Svg.Shape {
      shape = Svg.Circle {cx = SOME (pxLen cx), cy = SOME (pxLen cy), r = pxLen r},
      common = applyMods mods,
      children = []
    }

  fun ellipse (mods : mod_fn list) ({cx, cy, rx, ry} : {cx : real, cy : real, rx : real, ry : real})
      : Svg.node =
    Svg.Shape {
      shape = Svg.Ellipse {cx = SOME (pxLen cx), cy = SOME (pxLen cy), rx = pxLen rx, ry = pxLen ry},
      common = applyMods mods,
      children = []
    }

  fun line (mods : mod_fn list) ({x1, y1, x2, y2} : {x1 : real, y1 : real, x2 : real, y2 : real})
      : Svg.node =
    Svg.Shape {
      shape = Svg.Line {
        x1 = SOME (pxLen x1),
        y1 = SOME (pxLen y1),
        x2 = SOME (pxLen x2),
        y2 = SOME (pxLen y2)
      },
      common = applyMods mods,
      children = []
    }

  fun polyline (mods : mod_fn list) (pts : Geom2d.point list) : Svg.node =
    Svg.Shape {shape = Svg.Polyline pts, common = applyMods mods, children = []}

  fun polygon (mods : mod_fn list) (pts : Geom2d.point list) : Svg.node =
    Svg.Shape {shape = Svg.Polygon pts, common = applyMods mods, children = []}

  fun path (mods : mod_fn list) (d : SvgPath.t) : Svg.node =
    Svg.Shape {shape = Svg.Path {d = d, pathLength = NONE}, common = applyMods mods, children = []}

  fun textSpans (mods : mod_fn list) ({x, y} : {x : real, y : real}) (spans : Svg.text_child list)
      : Svg.node =
    Svg.Text {
      x = [pxLen x],
      y = [pxLen y],
      dx = [],
      dy = [],
      rotate = [],
      textLength = NONE,
      common = applyMods mods,
      children = spans
    }

  fun text (mods : mod_fn list) (pos : {x : real, y : real}) (s : string) : Svg.node =
    textSpans mods pos (if s = "" then [] else [Svg.TextChars s])

  fun tspan (mods : mod_fn list) (s : string) : Svg.text_child =
    Svg.TSpan {
      x = [],
      y = [],
      dx = [],
      dy = [],
      rotate = [],
      common = applyMods mods,
      children = if s = "" then [] else [Svg.TextChars s]
    }

  fun title (s : string) : Svg.node =
    Svg.Title {text = s, common = Svg.emptyCommon}

  fun desc (s : string) : Svg.node =
    Svg.Desc {text = s, common = Svg.emptyCommon}

  fun styleSheet (css : string) : Svg.node =
    Svg.StyleSheet {
      media = NONE,
      cssType = NONE,
      rawText = css,
      sheet = CssSheet.parse css,
      common = Svg.emptyCommon
    }

  fun mkStops (stops : (real * Color.t) list) : Svg.gradient_stop list =
    List.map (fn (off, col) => {
      offset = off,
      color = SOME col,
      opacity = NONE,
      common = Svg.emptyCommon
    }) stops

  fun linearGradient
        ({id = gid, x1, y1, x2, y2, stops} :
          {id : string, x1 : real, y1 : real, x2 : real, y2 : real, stops : (real * Color.t) list})
      : Svg.node =
    Svg.LinearGradient {
      x1 = SOME (pxLen x1),
      y1 = SOME (pxLen y1),
      x2 = SOME (pxLen x2),
      y2 = SOME (pxLen y2),
      gradientUnits = NONE,
      gradientTransform = [],
      spreadMethod = NONE,
      href = NONE,
      common = id gid Svg.emptyCommon,
      stops = mkStops stops
    }

  fun radialGradient
        ({id = gid, cx, cy, r, stops} :
          {id : string, cx : real, cy : real, r : real, stops : (real * Color.t) list})
      : Svg.node =
    Svg.RadialGradient {
      cx = SOME (pxLen cx),
      cy = SOME (pxLen cy),
      r = SOME (pxLen r),
      fx = NONE,
      fy = NONE,
      fr = NONE,
      gradientUnits = NONE,
      gradientTransform = [],
      spreadMethod = NONE,
      href = NONE,
      common = id gid Svg.emptyCommon,
      stops = mkStops stops
    }

  fun arrowMarker
        ({id = mid, size, paint, bidirectional} :
          {id : string, size : real, paint : SvgStyle.paint, bidirectional : bool})
      : Svg.node =
    let
      val half = size * 0.5
      val tri =
        polygon [fill paint] [
          Geom2d.pt (0.0, 0.0),
          Geom2d.pt (size, half),
          Geom2d.pt (0.0, size)
        ]
    in
      Svg.Marker {
        viewBox = SOME {minX = 0.0, minY = 0.0, width = size, height = size},
        preserveAspectRatio = NONE,
        refX = SOME (Svg.RefLen (pxLen half)),
        refY = SOME (Svg.RefLen (pxLen half)),
        markerWidth = SOME (pxLen size),
        markerHeight = SOME (pxLen size),
        markerUnits = SOME "strokeWidth",
        orient = SOME (if bidirectional then Svg.OrientAutoStartReverse else Svg.OrientAuto),
        common = id mid Svg.emptyCommon,
        children = [tri]
      }
    end

  fun clipRect ({id = cid, x, y, width, height} : {id : string, x : real, y : real, width : real, height : real})
      : Svg.node =
    Svg.ClipPath {
      clipPathUnits = NONE,
      common = id cid Svg.emptyCommon,
      children = [rect [] {x = x, y = y, width = width, height = height}]
    }

  fun dropShadowFilter
        ({id = fid, dx, dy, stdDeviation, color} :
          {id : string, dx : real, dy : real, stdDeviation : real, color : Color.t})
      : Svg.node =
    Svg.Filter {
      x = NONE,
      y = NONE,
      width = NONE,
      height = NONE,
      filterUnits = NONE,
      primitiveUnits = NONE,
      common = id fid Svg.emptyCommon,
      primitives = [
        Svg.FeDropShadow {
          in1 = NONE,
          dx = SOME dx,
          dy = SOME dy,
          stdDeviation = (stdDeviation, NONE),
          floodColor = SOME color,
          floodOpacity = NONE,
          result = NONE,
          common = Svg.emptyCommon
        }
      ]
    }

  (* ---- Pure collision-free <defs> builder ---- *)

  datatype 'a smap =
      Empty
    | Node of int * string * 'a * 'a smap * 'a smap

  fun height Empty = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun balance (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, lk, lv, ll, lr) =>
             if height ll >= height lr then
               mkNode (lk, lv, ll, mkNode (k, v, lr, r))
             else
               (case lr of
                  Node (_, lrk, lrv, lrl, lrr) =>
                    mkNode (lrk, lrv, mkNode (lk, lv, ll, lrl), mkNode (k, v, lrr, r))
                | Empty => mkNode (k, v, l, r))
         | Empty => mkNode (k, v, l, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rk, rv, rl, rr) =>
             if height rr >= height rl then
               mkNode (rk, rv, mkNode (k, v, l, rl), rr)
             else
               (case rl of
                  Node (_, rlk, rlv, rll, rlr) =>
                    mkNode (rlk, rlv, mkNode (k, v, l, rll), mkNode (rk, rv, rlr, rr))
                | Empty => mkNode (k, v, l, r))
         | Empty => mkNode (k, v, l, r))
      else mkNode (k, v, l, r)
    end

  fun mapInsert (m : 'a smap, k : string, v : 'a) : 'a smap =
    case m of
      Empty => Node (1, k, v, Empty, Empty)
    | Node (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => balance (nk, nv, mapInsert (l, k, v), r)
         | GREATER => balance (nk, nv, l, mapInsert (r, k, v))
         | EQUAL => mkNode (k, v, l, r))

  fun mapFind (m : 'a smap, k : string) : 'a option =
    case m of
      Empty => NONE
    | Node (_, nk, nv, l, r) =>
        (case String.compare (k, nk) of
           LESS => mapFind (l, k)
         | GREATER => mapFind (r, k)
         | EQUAL => SOME nv)

  type defs_builder = {
    counters : int smap,
    usedIds : unit smap,
    nodesRev : Svg.node list
  }

  val emptyDefs : defs_builder = {
    counters = Empty,
    usedIds = Empty,
    nodesRev = []
  }

  fun isNcStart (c : char) : bool =
    (c >= #"A" andalso c <= #"Z") orelse (c >= #"a" andalso c <= #"z") orelse c = #"_"

  fun isNcChar (c : char) : bool =
    isNcStart c orelse (c >= #"0" andalso c <= #"9") orelse c = #"-" orelse c = #"."

  fun sanitizePrefix (raw : string) : string =
    let
      val n = String.size raw
      val cleaned =
        CharVector.tabulate (n, fn i =>
          let val c = String.sub (raw, i)
          in if isNcChar c then c else #"-" end)
    in
      if n = 0 then "def"
      else if isNcStart (String.sub (cleaned, 0)) then cleaned
      else "d-" ^ cleaned
    end

  fun addDef (prefix : string) (mk : string -> Svg.node) (b : defs_builder) : string * defs_builder =
    let
      val clean = sanitizePrefix prefix
      val startN = Option.getOpt (mapFind (#counters b, clean), 1)
      fun pick k =
        let val cand = clean ^ "-" ^ Int.toString k
        in
          case mapFind (#usedIds b, cand) of
            SOME () => pick (k + 1)
          | NONE => (cand, k + 1)
        end
      val (mintedId, nextN) = pick startN
      val node = mk mintedId
      val b' : defs_builder = {
        counters = mapInsert (#counters b, clean, nextN),
        usedIds = mapInsert (#usedIds b, mintedId, ()),
        nodesRev = node :: #nodesRev b
      }
    in
      (mintedId, b')
    end

  fun addClipRect
        ({x, y, width, height} : {x : real, y : real, width : real, height : real})
        (b : defs_builder) : string * defs_builder =
    addDef "clip" (fn cid => clipRect {id = cid, x = x, y = y, width = width, height = height}) b

  fun addLinearGradient
        ({x1, y1, x2, y2, stops} :
          {x1 : real, y1 : real, x2 : real, y2 : real, stops : (real * Color.t) list})
        (b : defs_builder) : SvgStyle.paint * defs_builder =
    let
      val (gid, b') =
        addDef "grad"
          (fn i => linearGradient {id = i, x1 = x1, y1 = y1, x2 = x2, y2 = y2, stops = stops})
          b
    in
      (SvgStyle.PaintServer {iri = "#" ^ gid, fallback = NONE}, b')
    end

  fun addArrowMarker
        ({size, paint, bidirectional} :
          {size : real, paint : SvgStyle.paint, bidirectional : bool})
        (b : defs_builder) : string * defs_builder =
    addDef "arrow"
      (fn mid => arrowMarker {id = mid, size = size, paint = paint, bidirectional = bidirectional})
      b

  fun defsNodes (b : defs_builder) : Svg.node list =
    List.rev (#nodesRev b)

  fun buildDoc
        (spec : {width : real option, height : real option, viewBox : Svg.view_box})
        (b : defs_builder)
        (bodyNodes : Svg.node list) : Svg.document =
    let
      val ds = defsNodes b
      val allNodes = if List.null ds then bodyNodes else defs ds :: bodyNodes
    in
      docViewBox spec allNodes
    end
end
