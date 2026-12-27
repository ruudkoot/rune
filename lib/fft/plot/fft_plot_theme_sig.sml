(* Visual themes, series palettes, and colormap configurations for spectral,
   time-frequency, and wavelet diagnostic figures (`lib/fft/plot`).

   Equivalents: `matplotlib` style sheets (`seaborn-paper`, `dark_background`),
   `librosa.display` colormaps, and `scipy.signal` publication figures.

   Area: Numerical computing and statistics *)
signature FFT_PLOT_THEME =
sig
  (* ---- Types ---- *)

  (* Visual theme record extending `PlotTheme.t` with spectral colormaps and overlay colors. *)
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

  (* ---- Curated domain themes ---- *)

  (* Clean journal-ready theme built over `PlotTheme.publication`, Okabe-Ito palette, and Viridis/Magma colormaps.

     Example: `#name (#base (#plotTheme publication)) = "publication" andalso not (#showTopRightSpines (#plotTheme publication))` *)
  val publication : t

  (* High-contrast dark theme built over `PlotTheme.dark` and Plasma/Magma colormaps.

     Example: `Color.luminance (#background (#base (#plotTheme dark))) < 0.1` *)
  val dark : t

  (* Traditional four-spine engineering theme built over `PlotTheme.classic` with major/minor grids and Cividis/Viridis colormaps.

     Example: `#showTopRightSpines (#plotTheme scientific) andalso #showMinorGrid (#plotTheme scientific)` *)
  val scientific : t

  (* Studio dark-surface acoustic theme tuned for audio spectrograms with high-dynamic-range Magma ramps and electric cyan/amber accents.

     Example: `Color.luminance (#panelBackground (#plotTheme audio)) < 0.1 andalso Vector.length (#palette audio) >= 6` *)
  val audio : t

  (* ---- Theme modifiers ---- *)

  (* `withPlotTheme pt theme` returns `theme` with its underlying `PlotTheme.t` and `palette` replaced by `pt`.

     Example: `#name (#base (#plotTheme (withPlotTheme PlotTheme.minimal publication))) = "minimal"` *)
  val withPlotTheme : PlotTheme.t -> t -> t

  (* `withSizePt (w, h) theme` returns `theme` with canvas dimensions updated to `(w, h)` typographic points.

     Example: `let val th = withSizePt (520.0, 320.0) publication in Real.== (#widthPt (#plotTheme th), 520.0) andalso Real.== (#heightPt (#plotTheme th), 320.0) end` *)
  val withSizePt : real * real -> t -> t

  (* `withSpectrogramCmap cmap theme` returns `theme` with its spectrogram and scalogram colormaps updated to `cmap`.

     Example: `List.length (#spectrogramCmap (withSpectrogramCmap ColorPalette.cividis publication)) = List.length ColorPalette.cividis` *)
  val withSpectrogramCmap : (real * Color.t) list -> t -> t
end
