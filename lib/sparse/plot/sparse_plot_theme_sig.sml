(* Visual themes for sparse matrix spy plots, fill-in comparisons, Krylov
   convergence traces, eigenvalue spectra, and AMG hierarchy diagnostics.

   Area: Numerical computing and statistics

   Equivalents: Matplotlib `rcParams` / Seaborn themes; `PlotTheme`. *)
signature SPARSE_PLOT_THEME =
sig
  (* Visual theme pairing a `PlotTheme.t` with sparse-specific colors and density colormap. *)
  type t = {
    plotTheme : PlotTheme.t,                  (* Underlying 2D scientific plot theme. *)
    palette : Color.t vector,                 (* Categorical palette for multi-curve Krylov and hierarchy plots. *)
    densityCmap : (real * Color.t) list,      (* Normalized `[0, 1]` colormap for binned spy heatmaps. *)
    spyColor : Color.t,                       (* Primary marker color for exact scatter spy plots. *)
    fillColor : Color.t,                      (* Accent fill color for tree nodes and bars. *)
    spectrumColor : Color.t,                  (* Primary marker color for eigenvalue and singular-value plots. *)
    highlightColor : Color.t                  (* Accent color for reference lines and highlighted elements. *)
  }

  (* Clean light-background publication theme derived from `PlotTheme.publication`. *)
  val publication : t

  (* High-contrast dark-background theme derived from `PlotTheme.dark`. *)
  val dark : t

  (* `withPlotTheme pt th` replaces the underlying `PlotTheme.t` of `th` with `pt`. *)
  val withPlotTheme : PlotTheme.t -> t -> t

  (* `withSizePt (w, h) th` updates the default figure size of `th`'s `plotTheme` to `(w, h)` points. *)
  val withSizePt : real * real -> t -> t
end
