(* Visual themes, colorblind-safe series palettes, sequential/diverging
   colormaps, and divergence/confidence styling for statistical diagnostic
   figures (`lib/stats/plot`).

   Area: Numerical computing and statistics *)
signature STATS_PLOT_THEME =
sig
  (* Visual theme record extending `PlotTheme.t` with statistical palettes and colormaps. *)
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

  (* Clean light journal-ready theme built over `PlotTheme.publication` and Okabe-Ito. *)
  val publication : t

  (* High-contrast dark theme built over `PlotTheme.dark` and Plasma colormaps. *)
  val dark : t

  (* `bayesplot`-inspired slate-blue theme with crimson NUTS divergence highlights. *)
  val bayesplotTheme : t

  (* `withPlotTheme pt theme` returns `theme` with its underlying `PlotTheme.t` replaced by `pt`.

     Example: `Real.== (#widthPt (#plotTheme (withPlotTheme (PlotTheme.withBase VizTheme.classic PlotTheme.classic) publication)), #widthPt PlotTheme.classic)` *)
  val withPlotTheme : PlotTheme.t -> t -> t

  (* `withSizePt (w, h) theme` returns `theme` with canvas dimensions updated to `(w, h)` points.

     Example: `Real.== (#widthPt (#plotTheme (withSizePt (500.0, 320.0) publication)), 500.0)` *)
  val withSizePt : real * real -> t -> t
end
