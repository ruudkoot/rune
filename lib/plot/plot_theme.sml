(* Publication and scientific plot themes extending VizTheme.t with
   Cartesian gridlines, spines, and panel layout settings
   (docs/plans/lib/plot.md, M12; unified onto lib/viz in graphviz.md M10). *)

(* Implements: PLOT_THEME *)
structure PlotTheme :> PLOT_THEME =
struct
  type t = {
    base : VizTheme.t,
    widthPt : real,
    heightPt : real,
    panelBackground : Color.t,
    gridColor : Color.t,
    minorGridColor : Color.t option,
    showMajorGrid : bool,
    showMinorGrid : bool,
    showTopRightSpines : bool,
    axisLabelSizePt : real,
    tickLabelSizePt : real,
    legendSizePt : real,
    lineWidthPt : real
  }

  val publication : t = {
    base = VizTheme.publication,
    widthPt = 432.0,
    heightPt = 288.0,
    panelBackground = #surface VizTheme.publication,
    gridColor = Color.fromRgb8 (226, 230, 236),
    minorGridColor = SOME (Color.fromRgb8 (240, 242, 246)),
    showMajorGrid = true,
    showMinorGrid = false,
    showTopRightSpines = false,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.5
  }

  val classic : t = {
    base = VizTheme.classic,
    widthPt = 432.0,
    heightPt = 288.0,
    panelBackground = #surface VizTheme.classic,
    gridColor = Color.fromRgb8 (208, 212, 218),
    minorGridColor = SOME (Color.fromRgb8 (234, 236, 240)),
    showMajorGrid = true,
    showMinorGrid = true,
    showTopRightSpines = true,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.4
  }

  val minimal : t = {
    base = VizTheme.minimal,
    widthPt = 432.0,
    heightPt = 288.0,
    panelBackground = #surface VizTheme.minimal,
    gridColor = Color.fromRgb8 (234, 237, 242),
    minorGridColor = NONE,
    showMajorGrid = true,
    showMinorGrid = false,
    showTopRightSpines = false,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.5
  }

  val ggplotGray : t = {
    base = VizTheme.ggplotGray,
    widthPt = 432.0,
    heightPt = 288.0,
    panelBackground = #surface VizTheme.ggplotGray,
    gridColor = Color.white,
    minorGridColor = SOME (Color.fromRgb8 (246, 246, 246)),
    showMajorGrid = true,
    showMinorGrid = true,
    showTopRightSpines = false,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.4
  }

  val dark : t = {
    base = VizTheme.dark,
    widthPt = 432.0,
    heightPt = 288.0,
    panelBackground = #surface VizTheme.dark,
    gridColor = Color.fromRgb8 (48, 56, 72),
    minorGridColor = SOME (Color.fromRgb8 (34, 40, 52)),
    showMajorGrid = true,
    showMinorGrid = false,
    showTopRightSpines = false,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.5,
    legendSizePt = 8.5,
    lineWidthPt = 1.6
  }

  val tufte : t = {
    base = VizTheme.tufte,
    widthPt = 432.0,
    heightPt = 288.0,
    panelBackground = #surface VizTheme.tufte,
    gridColor = Color.fromRgb8 (235, 235, 235),
    minorGridColor = NONE,
    showMajorGrid = false,
    showMinorGrid = false,
    showTopRightSpines = false,
    axisLabelSizePt = 10.0,
    tickLabelSizePt = 8.0,
    legendSizePt = 8.0,
    lineWidthPt = 1.2
  }

  fun withBase (b : VizTheme.t) (th : t) : t =
    let
      val surf = #surface b
      val darkSurf = Color.luminance surf < 0.2
      val gridDarkMismatch = darkSurf andalso Color.luminance (#gridColor th) > 0.5
      val lightMismatch = (not darkSurf) andalso Color.luminance (#gridColor th) < 0.3
      val gc =
        if gridDarkMismatch orelse lightMismatch then
          ColorPalette.mix ColorPalette.InterpSrgb 0.14 (surf, #foreground b)
        else #gridColor th
      val mgc =
        case #minorGridColor th of
          NONE => NONE
        | SOME mc =>
            if gridDarkMismatch orelse lightMismatch then
              SOME (ColorPalette.mix ColorPalette.InterpSrgb 0.07 (surf, #foreground b))
            else SOME mc
    in
      {
        base = b,
        widthPt = #widthPt th,
        heightPt = #heightPt th,
        panelBackground = surf,
        gridColor = gc,
        minorGridColor = mgc,
        showMajorGrid = #showMajorGrid th,
        showMinorGrid = #showMinorGrid th,
        showTopRightSpines = #showTopRightSpines th,
        axisLabelSizePt = #axisLabelSizePt th,
        tickLabelSizePt = #tickLabelSizePt th,
        legendSizePt = #legendSizePt th,
        lineWidthPt = #lineWidthPt th
      }
    end
end
