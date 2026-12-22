(* Shared base visual themes backed by FontBook.latinModernPair optical
   prose+math typography and colorblind-safe palettes
   (docs/plans/lib/graphviz.md, M10). *)

(* Implements: VIZ_THEME *)
structure VizTheme :> VIZ_THEME =
struct
  type t = {
    name : string,
    background : Color.t,
    surface : Color.t,
    foreground : Color.t,
    mutedForeground : Color.t,
    borderColor : Color.t,
    typeface : FontBook.typeface_pair,
    titleSizePt : real,
    subtitleSizePt : real,
    labelSizePt : real,
    smallSizePt : real,
    palette : Color.t vector,
    colormap : (real * Color.t) list,
    divergingColormap : (real * Color.t) list
  }

  val darkPalette : Color.t vector = Vector.fromList [
    Color.fromRgb8 (242, 175,  41),
    Color.fromRgb8 (106, 198, 248),
    Color.fromRgb8 ( 38, 198, 152),
    Color.fromRgb8 (246, 234,  92),
    Color.fromRgb8 ( 82, 162, 232),
    Color.fromRgb8 (238, 118,  52),
    Color.fromRgb8 (218, 146, 190),
    Color.fromRgb8 (228, 234, 242)
  ]

  val tikzPalette : Color.t vector = Vector.fromList [
    Color.fromRgb8 (  0,  90, 160),
    Color.fromRgb8 (185,  45,  30),
    Color.fromRgb8 ( 30, 130,  76),
    Color.fromRgb8 (190, 115,  15),
    Color.fromRgb8 (118,  60, 155),
    Color.fromRgb8 ( 35, 145, 165),
    Color.fromRgb8 (140,  75,  40),
    Color.fromRgb8 ( 60,  64,  72)
  ]

  val publication : t = {
    name = "publication",
    background = Color.white,
    surface = Color.white,
    foreground = Color.fromRgb8 (26, 28, 32),
    mutedForeground = Color.fromRgb8 (95, 102, 114),
    borderColor = Color.fromRgb8 (200, 206, 214),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.5,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.viridis,
    divergingColormap = ColorPalette.coolwarm
  }

  val classic : t = {
    name = "classic",
    background = Color.white,
    surface = Color.white,
    foreground = Color.black,
    mutedForeground = Color.fromRgb8 (80, 84, 92),
    borderColor = Color.fromRgb8 (160, 165, 175),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.5,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.viridis,
    divergingColormap = ColorPalette.coolwarm
  }

  val minimal : t = {
    name = "minimal",
    background = Color.white,
    surface = Color.white,
    foreground = Color.fromRgb8 (45, 50, 58),
    mutedForeground = Color.fromRgb8 (110, 116, 126),
    borderColor = Color.fromRgb8 (214, 218, 224),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.5,
    palette = ColorPalette.tableau10,
    colormap = ColorPalette.cividis,
    divergingColormap = ColorPalette.coolwarm
  }

  val ggplotGray : t = {
    name = "ggplotGray",
    background = Color.white,
    surface = Color.fromRgb8 (235, 235, 235),
    foreground = Color.fromRgb8 (36, 36, 36),
    mutedForeground = Color.fromRgb8 (90, 90, 90),
    borderColor = Color.fromRgb8 (200, 200, 200),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.5,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.viridis,
    divergingColormap = ColorPalette.coolwarm
  }

  val dark : t = {
    name = "dark",
    background = Color.fromRgb8 (18, 21, 28),
    surface = Color.fromRgb8 (25, 30, 40),
    foreground = Color.fromRgb8 (232, 236, 242),
    mutedForeground = Color.fromRgb8 (162, 172, 188),
    borderColor = Color.fromRgb8 (62, 72, 92),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.5,
    palette = darkPalette,
    colormap = ColorPalette.plasma,
    divergingColormap = ColorPalette.coolwarm
  }

  val tufte : t = {
    name = "tufte",
    background = Color.white,
    surface = Color.white,
    foreground = Color.fromRgb8 (30, 30, 30),
    mutedForeground = Color.fromRgb8 (95, 95, 95),
    borderColor = Color.fromRgb8 (190, 190, 190),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.0,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.magma,
    divergingColormap = ColorPalette.coolwarm
  }

  val tikz : t = {
    name = "tikz",
    background = Color.white,
    surface = Color.white,
    foreground = Color.black,
    mutedForeground = Color.fromRgb8 (90, 90, 90),
    borderColor = Color.fromRgb8 (60, 60, 60),
    typeface = FontBook.latinModernPair,
    titleSizePt = 11.5,
    subtitleSizePt = 9.5,
    labelSizePt = 9.5,
    smallSizePt = 8.0,
    palette = tikzPalette,
    colormap = ColorPalette.viridis,
    divergingColormap = ColorPalette.coolwarm
  }
end
