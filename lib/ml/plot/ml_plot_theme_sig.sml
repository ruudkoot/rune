(* Visual themes, colorblind-safe series palettes, confusion-matrix ramps,
   and SHAP diverging attribution palettes for machine learning diagnostic
   figures (`lib/ml/plot`).

   Area: Machine learning, NLP, and vision *)
signature ML_PLOT_THEME =
sig
  (* Visual theme record extending `PlotTheme.t` with ML-specific palettes and colormaps. *)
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

  (* Clean light journal-ready theme built over `PlotTheme.publication` and Okabe-Ito. *)
  val publication : t

  (* High-contrast dark theme built over `PlotTheme.dark` and Plasma colormaps. *)
  val dark : t

  (* SHAP-inspired theme with crimson-to-cobalt diverging colors and clean gridlines. *)
  val shapTheme : t

  (* `withPlotTheme pt theme` returns `theme` with its underlying `PlotTheme.t` replaced by `pt`. *)
  val withPlotTheme : PlotTheme.t -> t -> t

  (* `withSizePt (w, h) theme` returns `theme` with canvas dimensions updated to `(w, h)` points. *)
  val withSizePt : real * real -> t -> t
end
