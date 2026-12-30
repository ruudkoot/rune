(* Visual themes, colorblind-safe series palettes, sequential/diverging
   colormaps, and divergence/confidence styling for statistical diagnostic
   figures (`lib/stats/plot`).

   Implements: STATS_PLOT_THEME *)
structure StatsPlotTheme :> STATS_PLOT_THEME =
struct
  type t = {
    plotTheme : PlotTheme.t,
    palette : Color.t vector,
    sequentialCmap : (real * Color.t) list,
    divergingCmap : (real * Color.t) list,
    divergenceColor : Color.t,
    baselineColor : Color.t,
    ciFillAlpha : real,
    highlightColor : Color.t
  }

  val bayesBlues : Color.t vector = Vector.fromList [
    Color.fromRgb8 (3, 57, 108),
    Color.fromRgb8 (0, 91, 150),
    Color.fromRgb8 (100, 151, 177),
    Color.fromRgb8 (179, 205, 224),
    Color.fromRgb8 (213, 94, 0),
    Color.fromRgb8 (0, 158, 115),
    Color.fromRgb8 (204, 121, 167),
    Color.fromRgb8 (90, 98, 110)
  ]

  val bayesBluesRamp : (real * Color.t) list = [
    (0.0, Color.fromRgb8 (242, 246, 250)),
    (0.25, Color.fromRgb8 (179, 205, 224)),
    (0.5, Color.fromRgb8 (100, 151, 177)),
    (0.75, Color.fromRgb8 (0, 91, 150)),
    (1.0, Color.fromRgb8 (1, 31, 75))
  ]

  val publication : t = {
    plotTheme = PlotTheme.publication,
    palette = #palette (#base PlotTheme.publication),
    sequentialCmap = ColorPalette.viridis,
    divergingCmap = ColorPalette.coolwarm,
    divergenceColor = Color.fromRgb8 (213, 40, 20),
    baselineColor = Color.fromRgb8 (115, 122, 134),
    ciFillAlpha = 0.22,
    highlightColor = Color.fromRgb8 (213, 94, 0)
  }

  val dark : t = {
    plotTheme = PlotTheme.dark,
    palette = #palette (#base PlotTheme.dark),
    sequentialCmap = ColorPalette.plasma,
    divergingCmap = ColorPalette.coolwarm,
    divergenceColor = Color.fromRgb8 (255, 76, 98),
    baselineColor = Color.fromRgb8 (162, 172, 188),
    ciFillAlpha = 0.26,
    highlightColor = Color.fromRgb8 (246, 200, 68)
  }

  val bayesplotTheme : t =
    let
      val base0 = #base PlotTheme.publication
      val base1 : VizTheme.t = {
        name = "bayesplot",
        background = #background base0,
        surface = #surface base0,
        foreground = Color.fromRgb8 (28, 34, 44),
        mutedForeground = #mutedForeground base0,
        borderColor = Color.fromRgb8 (186, 196, 208),
        typeface = #typeface base0,
        titleSizePt = #titleSizePt base0,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = bayesBlues,
        colormap = bayesBluesRamp,
        divergingColormap = ColorPalette.coolwarm
      }
      val pt = PlotTheme.withBase base1 PlotTheme.minimal
    in
      {
        plotTheme = pt,
        palette = bayesBlues,
        sequentialCmap = bayesBluesRamp,
        divergingCmap = ColorPalette.coolwarm,
        divergenceColor = Color.fromRgb8 (200, 24, 44),
        baselineColor = Color.fromRgb8 (110, 120, 134),
        ciFillAlpha = 0.24,
        highlightColor = Color.fromRgb8 (0, 91, 150)
      }
    end

  fun withPlotTheme (pt : PlotTheme.t) (th : t) : t = {
    plotTheme = pt,
    palette = #palette (#base pt),
    sequentialCmap = #sequentialCmap th,
    divergingCmap = #divergingCmap th,
    divergenceColor = #divergenceColor th,
    baselineColor = #baselineColor th,
    ciFillAlpha = #ciFillAlpha th,
    highlightColor = #highlightColor th
  }

  fun withSizePt ((w, h) : real * real) (th : t) : t =
    let
      val pt = #plotTheme th
      val safeW = if Real.isFinite w then Real.max (40.0, w) else #widthPt pt
      val safeH = if Real.isFinite h then Real.max (40.0, h) else #heightPt pt
      val pt' : PlotTheme.t = {
        base = #base pt,
        widthPt = safeW,
        heightPt = safeH,
        panelBackground = #panelBackground pt,
        gridColor = #gridColor pt,
        minorGridColor = #minorGridColor pt,
        showMajorGrid = #showMajorGrid pt,
        showMinorGrid = #showMinorGrid pt,
        showTopRightSpines = #showTopRightSpines pt,
        axisLabelSizePt = #axisLabelSizePt pt,
        tickLabelSizePt = #tickLabelSizePt pt,
        legendSizePt = #legendSizePt pt,
        lineWidthPt = #lineWidthPt pt
      }
    in
      {
        plotTheme = pt',
        palette = #palette th,
        sequentialCmap = #sequentialCmap th,
        divergingCmap = #divergingCmap th,
        divergenceColor = #divergenceColor th,
        baselineColor = #baselineColor th,
        ciFillAlpha = #ciFillAlpha th,
        highlightColor = #highlightColor th
      }
    end
end
