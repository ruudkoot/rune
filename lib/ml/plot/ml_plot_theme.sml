(* Visual themes, colorblind-safe series palettes, confusion-matrix ramps,
   and SHAP diverging attribution palettes for machine learning diagnostic
   figures (`lib/ml/plot`).

   Implements: ML_PLOT_THEME *)
structure MlPlotTheme :> ML_PLOT_THEME =
struct
  type t = {
    plotTheme : PlotTheme.t,
    palette : Color.t vector,
    confusionCmap : (real * Color.t) list,
    shapDivergingCmap : (real * Color.t) list,
    shapPosColor : Color.t,
    shapNegColor : Color.t,
    baselineColor : Color.t,
    bandAlpha : real,
    highlightColor : Color.t
  }

  val bluesCmap : (real * Color.t) list = [
    (0.0, Color.fromRgb8 (247, 251, 255)),
    (0.25, Color.fromRgb8 (198, 219, 239)),
    (0.5, Color.fromRgb8 (107, 174, 214)),
    (0.75, Color.fromRgb8 (33, 113, 181)),
    (1.0, Color.fromRgb8 (8, 48, 107))
  ]

  val shapBlue : Color.t = Color.fromRgb8 (0, 138, 251)
  val shapRed : Color.t = Color.fromRgb8 (255, 0, 81)

  val shapRamp : (real * Color.t) list = [
    (0.0, shapBlue),
    (0.5, Color.fromRgb8 (146, 56, 198)),
    (1.0, shapRed)
  ]

  val publication : t = {
    plotTheme = PlotTheme.publication,
    palette = #palette (#base PlotTheme.publication),
    confusionCmap = bluesCmap,
    shapDivergingCmap = ColorPalette.coolwarm,
    shapPosColor = Color.fromRgb8 (213, 94, 0),
    shapNegColor = Color.fromRgb8 (0, 114, 178),
    baselineColor = Color.fromRgb8 (120, 126, 136),
    bandAlpha = 0.20,
    highlightColor = Color.fromRgb8 (204, 121, 167)
  }

  val dark : t = {
    plotTheme = PlotTheme.dark,
    palette = #palette (#base PlotTheme.dark),
    confusionCmap = ColorPalette.plasma,
    shapDivergingCmap = shapRamp,
    shapPosColor = Color.fromRgb8 (255, 72, 118),
    shapNegColor = Color.fromRgb8 (58, 168, 255),
    baselineColor = Color.fromRgb8 (160, 170, 186),
    bandAlpha = 0.24,
    highlightColor = Color.fromRgb8 (246, 200, 68)
  }

  val shapTheme : t =
    let
      val base0 = #base PlotTheme.publication
      val base1 : VizTheme.t = {
        name = "shap",
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = #titleSizePt base0,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = Vector.fromList [
          shapBlue,
          shapRed,
          Color.fromRgb8 (0, 158, 115),
          Color.fromRgb8 (230, 159, 0),
          Color.fromRgb8 (146, 56, 198),
          Color.fromRgb8 (86, 180, 233),
          Color.fromRgb8 (213, 94, 0),
          Color.fromRgb8 (72, 78, 92)
        ],
        colormap = ColorPalette.viridis,
        divergingColormap = shapRamp
      }
      val pt = PlotTheme.withBase base1 PlotTheme.minimal
    in
      {
        plotTheme = pt,
        palette = #palette base1,
        confusionCmap = bluesCmap,
        shapDivergingCmap = shapRamp,
        shapPosColor = shapRed,
        shapNegColor = shapBlue,
        baselineColor = Color.fromRgb8 (128, 134, 144),
        bandAlpha = 0.22,
        highlightColor = Color.fromRgb8 (146, 56, 198)
      }
    end

  fun withPlotTheme (pt : PlotTheme.t) (th : t) : t = {
    plotTheme = pt,
    palette = #palette (#base pt),
    confusionCmap = #confusionCmap th,
    shapDivergingCmap = #shapDivergingCmap th,
    shapPosColor = #shapPosColor th,
    shapNegColor = #shapNegColor th,
    baselineColor = #baselineColor th,
    bandAlpha = #bandAlpha th,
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
        confusionCmap = #confusionCmap th,
        shapDivergingCmap = #shapDivergingCmap th,
        shapPosColor = #shapPosColor th,
        shapNegColor = #shapNegColor th,
        baselineColor = #baselineColor th,
        bandAlpha = #bandAlpha th,
        highlightColor = #highlightColor th
      }
    end
end
