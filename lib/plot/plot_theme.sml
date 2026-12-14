(* Publication and scientific plot themes backed by FontBook.latinModernPair
   optical prose+math typography and colorblind-safe palettes
   (docs/plans/lib/plot.md, M12). *)

(* Implements: PLOT_THEME *)
structure PlotTheme :> PLOT_THEME =
struct
  type t = {
    name : string,
    widthPt : real,
    heightPt : real,
    background : Color.t,
    panelBackground : Color.t,
    foreground : Color.t,
    gridColor : Color.t,
    minorGridColor : Color.t option,
    showMajorGrid : bool,
    showMinorGrid : bool,
    showTopRightSpines : bool,
    typeface : FontBook.typeface_pair,
    titleSizePt : real,
    axisLabelSizePt : real,
    tickLabelSizePt : real,
    legendSizePt : real,
    lineWidthPt : real,
    palette : Color.t vector,
    colormap : (real * Color.t) list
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

  val publication : t = {
    name = "publication",
    widthPt = 432.0,
    heightPt = 288.0,
    background = Color.white,
    panelBackground = Color.white,
    foreground = Color.fromRgb8 (26, 28, 32),
    gridColor = Color.fromRgb8 (226, 230, 236),
    minorGridColor = SOME (Color.fromRgb8 (240, 242, 246)),
    showMajorGrid = true,
    showMinorGrid = false,
    showTopRightSpines = false,
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.5,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.viridis
  }

  val classic : t = {
    name = "classic",
    widthPt = 432.0,
    heightPt = 288.0,
    background = Color.white,
    panelBackground = Color.white,
    foreground = Color.black,
    gridColor = Color.fromRgb8 (208, 212, 218),
    minorGridColor = SOME (Color.fromRgb8 (234, 236, 240)),
    showMajorGrid = true,
    showMinorGrid = true,
    showTopRightSpines = true,
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.4,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.viridis
  }

  val minimal : t = {
    name = "minimal",
    widthPt = 432.0,
    heightPt = 288.0,
    background = Color.white,
    panelBackground = Color.white,
    foreground = Color.fromRgb8 (45, 50, 58),
    gridColor = Color.fromRgb8 (234, 237, 242),
    minorGridColor = NONE,
    showMajorGrid = true,
    showMinorGrid = false,
    showTopRightSpines = false,
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.5,
    palette = ColorPalette.tableau10,
    colormap = ColorPalette.cividis
  }

  val ggplotGray : t = {
    name = "ggplotGray",
    widthPt = 432.0,
    heightPt = 288.0,
    background = Color.white,
    panelBackground = Color.fromRgb8 (235, 235, 235),
    foreground = Color.fromRgb8 (36, 36, 36),
    gridColor = Color.white,
    minorGridColor = SOME (Color.fromRgb8 (246, 246, 246)),
    showMajorGrid = true,
    showMinorGrid = true,
    showTopRightSpines = false,
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.4,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.viridis
  }

  val dark : t = {
    name = "dark",
    widthPt = 432.0,
    heightPt = 288.0,
    background = Color.fromRgb8 (18, 21, 28),
    panelBackground = Color.fromRgb8 (25, 30, 40),
    foreground = Color.fromRgb8 (232, 236, 242),
    gridColor = Color.fromRgb8 (48, 56, 72),
    minorGridColor = SOME (Color.fromRgb8 (34, 40, 52)),
    showMajorGrid = true,
    showMinorGrid = false,
    showTopRightSpines = false,
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.6,
    palette = darkPalette,
    colormap = ColorPalette.plasma
  }

  val tufte : t = {
    name = "tufte",
    widthPt = 432.0,
    heightPt = 288.0,
    background = Color.white,
    panelBackground = Color.white,
    foreground = Color.fromRgb8 (30, 30, 30),
    gridColor = Color.fromRgb8 (235, 235, 235),
    minorGridColor = NONE,
    showMajorGrid = false,
    showMinorGrid = false,
    showTopRightSpines = false,
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.0,
    legendSizePt = 8.0,
    lineWidthPt = 1.2,
    palette = ColorPalette.okabeIto,
    colormap = ColorPalette.magma
  }
end
