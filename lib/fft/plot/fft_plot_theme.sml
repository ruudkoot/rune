(* Visual themes, series palettes, and colormap configurations for spectral,
   time-frequency, and wavelet diagnostic figures (`lib/fft/plot`).

   Implements: FFT_PLOT_THEME *)
structure FftPlotTheme :> FFT_PLOT_THEME =
struct
  type t = {
    plotTheme : PlotTheme.t,
    palette : Color.t vector,
    spectrogramCmap : (real * Color.t) list,
    scalogramCmap : (real * Color.t) list,
    spectrum2dCmap : (real * Color.t) list,
    coiColor : Color.t,
    thresholdColor : Color.t,
    peakColor : Color.t,
    bandAlpha : real
  }

  val publication : t = {
    plotTheme = PlotTheme.publication,
    palette = #palette (#base PlotTheme.publication),
    spectrogramCmap = ColorPalette.viridis,
    scalogramCmap = ColorPalette.viridis,
    spectrum2dCmap = ColorPalette.magma,
    coiColor = Color.fromRgb8 (235, 240, 248),
    thresholdColor = Color.fromRgb8 (112, 120, 134),
    peakColor = Color.fromRgb8 (213, 94, 0),
    bandAlpha = 0.22
  }

  val dark : t = {
    plotTheme = PlotTheme.dark,
    palette = #palette (#base PlotTheme.dark),
    spectrogramCmap = ColorPalette.plasma,
    scalogramCmap = ColorPalette.plasma,
    spectrum2dCmap = ColorPalette.magma,
    coiColor = Color.fromRgb8 (236, 242, 250),
    thresholdColor = Color.fromRgb8 (162, 174, 192),
    peakColor = Color.fromRgb8 (246, 200, 68),
    bandAlpha = 0.25
  }

  val scientific : t = {
    plotTheme = PlotTheme.classic,
    palette = #palette (#base PlotTheme.classic),
    spectrogramCmap = ColorPalette.cividis,
    scalogramCmap = ColorPalette.viridis,
    spectrum2dCmap = ColorPalette.viridis,
    coiColor = Color.fromRgb8 (245, 245, 245),
    thresholdColor = Color.fromRgb8 (96, 102, 114),
    peakColor = Color.fromRgb8 (204, 60, 42),
    bandAlpha = 0.20
  }

  val audio : t =
    let
      val studioPalette = Vector.fromList [
        Color.fromRgb8 ( 64, 214, 255),
        Color.fromRgb8 (255, 176,  59),
        Color.fromRgb8 ( 72, 224, 168),
        Color.fromRgb8 (255,  96, 132),
        Color.fromRgb8 (174, 148, 255),
        Color.fromRgb8 (248, 234, 108),
        Color.fromRgb8 (112, 182, 255),
        Color.fromRgb8 (232, 236, 244)
      ]
      val base0 = #base PlotTheme.dark
      val baseAudio : VizTheme.t = {
        name = "audio",
        background = Color.fromRgb8 (14, 16, 22),
        surface = Color.fromRgb8 (18, 21, 28),
        foreground = Color.fromRgb8 (236, 240, 248),
        mutedForeground = Color.fromRgb8 (158, 168, 186),
        borderColor = Color.fromRgb8 (56, 64, 82),
        typeface = #typeface base0,
        titleSizePt = #titleSizePt base0,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = studioPalette,
        colormap = ColorPalette.magma,
        divergingColormap = ColorPalette.coolwarm
      }
      val pt0 = PlotTheme.withBase baseAudio PlotTheme.dark
      val ptAudio : PlotTheme.t = {
        base = #base pt0,
        widthPt = #widthPt pt0,
        heightPt = #heightPt pt0,
        panelBackground = #surface baseAudio,
        gridColor = Color.fromRgb8 (40, 46, 60),
        minorGridColor = SOME (Color.fromRgb8 (28, 33, 44)),
        showMajorGrid = true,
        showMinorGrid = true,
        showTopRightSpines = true,
        axisLabelSizePt = #axisLabelSizePt pt0,
        tickLabelSizePt = #tickLabelSizePt pt0,
        legendSizePt = #legendSizePt pt0,
        lineWidthPt = 1.6
      }
    in
      {
        plotTheme = ptAudio,
        palette = studioPalette,
        spectrogramCmap = ColorPalette.magma,
        scalogramCmap = ColorPalette.plasma,
        spectrum2dCmap = ColorPalette.magma,
        coiColor = Color.fromRgb8 (112, 232, 255),
        thresholdColor = Color.fromRgb8 (255, 176, 59),
        peakColor = Color.fromRgb8 (255, 96, 132),
        bandAlpha = 0.24
      }
    end

  fun withPlotTheme (pt : PlotTheme.t) (th : t) : t = {
    plotTheme = pt,
    palette = #palette (#base pt),
    spectrogramCmap = #spectrogramCmap th,
    scalogramCmap = #scalogramCmap th,
    spectrum2dCmap = #spectrum2dCmap th,
    coiColor = #coiColor th,
    thresholdColor = #thresholdColor th,
    peakColor = #peakColor th,
    bandAlpha = #bandAlpha th
  }

  fun withSizePt ((w, h) : real * real) (th : t) : t =
    let
      val pt = #plotTheme th
      val pt' : PlotTheme.t = {
        base = #base pt,
        widthPt = w,
        heightPt = h,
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
        spectrogramCmap = #spectrogramCmap th,
        scalogramCmap = #scalogramCmap th,
        spectrum2dCmap = #spectrum2dCmap th,
        coiColor = #coiColor th,
        thresholdColor = #thresholdColor th,
        peakColor = #peakColor th,
        bandAlpha = #bandAlpha th
      }
    end

  fun withSpectrogramCmap (cmap : (real * Color.t) list) (th : t) : t = {
    plotTheme = #plotTheme th,
    palette = #palette th,
    spectrogramCmap = cmap,
    scalogramCmap = cmap,
    spectrum2dCmap = #spectrum2dCmap th,
    coiColor = #coiColor th,
    thresholdColor = #thresholdColor th,
    peakColor = #peakColor th,
    bandAlpha = #bandAlpha th
  }
end
