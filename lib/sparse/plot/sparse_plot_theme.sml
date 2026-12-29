(* Visual themes for sparse matrix spy plots, fill-in comparisons, Krylov
   convergence traces, eigenvalue spectra, and AMG hierarchy diagnostics.

   Implements: SPARSE_PLOT_THEME *)
structure SparsePlotTheme :> SPARSE_PLOT_THEME =
struct
  type t = {
    plotTheme : PlotTheme.t,
    palette : Color.t vector,
    densityCmap : (real * Color.t) list,
    spyColor : Color.t,
    fillColor : Color.t,
    spectrumColor : Color.t,
    highlightColor : Color.t
  }

  val publication : t = {
    plotTheme = PlotTheme.publication,
    palette = ColorPalette.okabeIto,
    densityCmap = ColorPalette.viridis,
    spyColor = Color.fromRgb8 (28, 78, 128),
    fillColor = Color.fromRgb8 (86, 180, 233),
    spectrumColor = Color.fromRgb8 (0, 114, 178),
    highlightColor = Color.fromRgb8 (213, 94, 0)
  }

  val dark : t = {
    plotTheme = PlotTheme.dark,
    palette = #palette VizTheme.dark,
    densityCmap = ColorPalette.plasma,
    spyColor = Color.fromRgb8 (102, 194, 255),
    fillColor = Color.fromRgb8 (72, 149, 239),
    spectrumColor = Color.fromRgb8 (255, 209, 102),
    highlightColor = Color.fromRgb8 (239, 71, 111)
  }

  fun withPlotTheme (pt : PlotTheme.t) (th : t) : t = {
    plotTheme = pt,
    palette = #palette th,
    densityCmap = #densityCmap th,
    spyColor = #spyColor th,
    fillColor = #fillColor th,
    spectrumColor = #spectrumColor th,
    highlightColor = #highlightColor th
  }

  fun withSizePt (w : real, h : real) (th : t) : t =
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
      withPlotTheme pt' th
    end
end
