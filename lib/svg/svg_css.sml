(* SVG CSS property registry and cascade defaults over `CssCascade`. *)
structure SvgCss :> SVG_CSS =
struct
  val svgSpecs : CssCascade.property_spec list = [
    (* Inherited SVG presentation & typography properties *)
    {name = "fill",                        inherited = true,  initial = "black"},
    {name = "fill-rule",                   inherited = true,  initial = "nonzero"},
    {name = "fill-opacity",                inherited = true,  initial = "1"},
    {name = "stroke",                      inherited = true,  initial = "none"},
    {name = "stroke-width",                inherited = true,  initial = "1"},
    {name = "stroke-opacity",              inherited = true,  initial = "1"},
    {name = "stroke-linecap",              inherited = true,  initial = "butt"},
    {name = "stroke-linejoin",             inherited = true,  initial = "miter"},
    {name = "stroke-miterlimit",           inherited = true,  initial = "4"},
    {name = "stroke-dasharray",            inherited = true,  initial = "none"},
    {name = "stroke-dashoffset",           inherited = true,  initial = "0"},
    {name = "paint-order",                 inherited = true,  initial = "normal"},
    {name = "marker",                      inherited = true,  initial = "none"},
    {name = "marker-start",                inherited = true,  initial = "none"},
    {name = "marker-mid",                  inherited = true,  initial = "none"},
    {name = "marker-end",                  inherited = true,  initial = "none"},
    {name = "color",                       inherited = true,  initial = "black"},
    {name = "color-interpolation",         inherited = true,  initial = "srgb"},
    {name = "color-interpolation-filters", inherited = true,  initial = "linearrgb"},
    {name = "font-family",                 inherited = true,  initial = "sans-serif"},
    {name = "font-size",                   inherited = true,  initial = "medium"},
    {name = "font-weight",                 inherited = true,  initial = "normal"},
    {name = "font-style",                  inherited = true,  initial = "normal"},
    {name = "font-variant",                inherited = true,  initial = "normal"},
    {name = "text-anchor",                 inherited = true,  initial = "start"},
    {name = "letter-spacing",              inherited = true,  initial = "normal"},
    {name = "word-spacing",                inherited = true,  initial = "normal"},
    {name = "writing-mode",                inherited = true,  initial = "horizontal-tb"},
    {name = "white-space",                 inherited = true,  initial = "normal"},
    {name = "visibility",                  inherited = true,  initial = "visible"},
    {name = "clip-rule",                   inherited = true,  initial = "nonzero"},
    {name = "direction",                   inherited = true,  initial = "ltr"},
    {name = "cursor",                      inherited = true,  initial = "auto"},
    {name = "image-rendering",             inherited = true,  initial = "auto"},
    {name = "shape-rendering",             inherited = true,  initial = "auto"},
    {name = "text-rendering",              inherited = true,  initial = "auto"},
    {name = "color-rendering",             inherited = true,  initial = "auto"},
    {name = "pointer-events",              inherited = true,  initial = "visiblePainted"},
    (* Non-inherited SVG properties *)
    {name = "opacity",                     inherited = false, initial = "1"},
    {name = "display",                     inherited = false, initial = "inline"},
    {name = "overflow",                    inherited = false, initial = "visible"},
    {name = "overflow-x",                  inherited = false, initial = "visible"},
    {name = "overflow-y",                  inherited = false, initial = "visible"},
    {name = "clip-path",                   inherited = false, initial = "none"},
    {name = "mask",                        inherited = false, initial = "none"},
    {name = "filter",                      inherited = false, initial = "none"},
    {name = "transform",                   inherited = false, initial = "none"},
    {name = "vector-effect",               inherited = false, initial = "none"},
    {name = "dominant-baseline",           inherited = false, initial = "auto"},
    {name = "alignment-baseline",          inherited = false, initial = "auto"},
    {name = "baseline-shift",              inherited = false, initial = "baseline"},
    {name = "mix-blend-mode",              inherited = false, initial = "normal"},
    {name = "isolation",                   inherited = false, initial = "auto"},
    {name = "stop-color",                  inherited = false, initial = "black"},
    {name = "stop-opacity",                inherited = false, initial = "1"},
    {name = "flood-color",                 inherited = false, initial = "black"},
    {name = "flood-opacity",               inherited = false, initial = "1"},
    {name = "lighting-color",              inherited = false, initial = "white"},
    {name = "text-decoration",             inherited = false, initial = "none"},
    {name = "unicode-bidi",                inherited = false, initial = "normal"}
  ]

  val svgRegistry : CssCascade.registry =
    CssCascade.registerAll svgSpecs CssCascade.coreRegistry

  val svgMatchEnv : CssSelect.match_env = {
    namespaces = [(SOME "svg", Svg.svgNamespace), (SOME "xlink", XLink.xlinkNamespace)],
    targetId = NONE,
    activeStates = []
  }

  fun asciiLower (s : string) : string =
    String.map (fn c =>
      if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  fun isSvgPresAttr (name : string) : bool =
    let val lc = asciiLower name
    in List.exists (fn (s : CssCascade.property_spec) => #name s = lc) svgSpecs end

  val defaultSvgConfig : CssCascade.config = {
    registry = svgRegistry,
    media = #media CssCascade.defaultConfig,
    matchEnv = svgMatchEnv,
    userAgentSheets = [],
    authorSheets = [],
    importResolver = NONE,
    presAttrNames = List.filter isSvgPresAttr
  }
end
