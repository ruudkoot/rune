(* State-of-the-art functional mathematical and statistical 2D/3D plotting
   library with delayed adaptive SML closure sampling, pole splitting,
   Marching Squares contours, Jobard-Lefer streamlines, ODE phase portraits,
   Oklch complex domain coloring, R statistical layers, multi-panel grids,
   and pure native Draw.scene / Image.t output.

   Area: Graphics *)
signature PLOT =
sig
  (* ---- Types ---- *)

  (* Immutable 2D mathematical or statistical plot layer with delayed adaptive sampling. *)
  type layer2d

  (* Immutable 3D mathematical plot layer lowered to `Draw3d.scene3d`. *)
  type layer3d

  (* Configured single 2D coordinate panel containing one or more `layer2d` overlays. *)
  type plot2d

  (* Configured single 3D coordinate panel with orbit camera and hidden-surface mode. *)
  type plot3d

  (* Composable single-panel or multi-panel figure layout. *)
  type figure

  (* Point marker glyph rendered on scatter, bubble, line, error-bar, and Q-Q layers. *)
  datatype marker =
      MarkerCircle   (* Filled circular point marker. *)
    | MarkerSquare   (* Filled axis-aligned square marker. *)
    | MarkerTriangle (* Filled upward equilateral triangle marker. *)
    | MarkerDiamond  (* Filled rotated diamond marker. *)
    | MarkerPlus     (* Stroked horizontal-and-vertical plus crosshair. *)
    | MarkerCross    (* Stroked diagonal cross marker. *)
    | MarkerNone     (* Suppresses point markers. *)

  (* Legend box placement relative to the 2D plot area. *)
  datatype legend_pos =
      LegendAuto         (* Places legend automatically inside top-right or outside right when crowded. *)
    | LegendTopRight     (* Inside upper-right corner of the plot panel. *)
    | LegendTopLeft      (* Inside upper-left corner of the plot panel. *)
    | LegendBottomRight  (* Inside lower-right corner of the plot panel. *)
    | LegendBottomLeft   (* Inside lower-left corner of the plot panel. *)
    | LegendOutsideRight (* Outside to the right of the plot panel in reserved margin space. *)
    | LegendNone         (* Suppresses legend rendering even when series labels are present. *)

  (* ---- 2D Mathematical Function Layers (delayed adaptive sampling) ---- *)

  (* `fun2d f` creates an adaptive 2D curve layer sampling `y = f x` over the resolved X domain.

     Example: `let val sc = toDraw (FontBook.default ()) (single (plot2d [fun2d Math.sin])) in #widthPt sc > 0.0 end` *)
  val fun2d : (real -> real) -> layer2d

  (* `fun2dRange ((a, b), f)` creates an adaptive 2D curve layer for `y = f x` over `[a, b]` with pole splitting. *)
  val fun2dRange : (real * real) * (real -> real) -> layer2d

  (* `funBand2d ((a, b), fLo, fHi)` creates a shaded band between `fLo x` and `fHi x` over `[a, b]`. *)
  val funBand2d : (real * real) * (real -> real) * (real -> real) -> layer2d

  (* `parametric2d ((t0, t1), f)` creates an adaptive 2D parametric curve `(x, y) = f t` over `[t0, t1]`. *)
  val parametric2d : (real * real) * (real -> real * real) -> layer2d

  (* `polar2d ((th0, th1), f)` creates an adaptive 2D polar curve `r = f theta` over `[th0, th1]`. *)
  val polar2d : (real * real) * (real -> real) -> layer2d

  (* `implicit2d (cfg, f)` extracts the zero contour `f (x, y) = 0` via asymptotic-decider Marching Squares. *)
  val implicit2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real) -> layer2d

  (* `inequality2d (cfg, pred)` shades the 2D region where `pred (x, y)` holds over the specified grid. *)
  val inequality2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> bool) -> layer2d

  (* `contour2d (cfg, f)` draws Marching Squares contour lines, optional filled isobands, and inline labels for `f`. *)
  val contour2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int,
    levels : int,
    filled : bool,
    showLabels : bool
  } * (real * real -> real) -> layer2d

  (* `quiver2d (cfg, vf)` draws a 2D vector arrow field for `(u, v) = vf (x, y)` on a regular grid. *)
  val quiver2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int
  } * (real * real -> real * real) -> layer2d

  (* `stream2d (cfg, vf)` traces evenly spaced Jobard-Lefer (1997) streamlines for 2D vector field `vf`. *)
  val stream2d : {
    xRange : real * real,
    yRange : real * real,
    density : real
  } * (real * real -> real * real) -> layer2d

  (* `odeDirectionField2d (cfg, slope)` draws a 2D direction field for scalar ODE `y' = slope (x, y)`. *)
  val odeDirectionField2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int
  } * (real * real -> real) -> layer2d

  (* `odePhase2d (cfg, rhs)` integrates autonomous 2D ODE trajectories from `#initials cfg` via `Ode.solveIvp`. *)
  val odePhase2d : {
    xRange : real * real,
    yRange : real * real,
    initials : (real * real) list,
    tSpan : real * real,
    odeOptions : Ode.options
  } * (real * real -> real * real) -> layer2d

  (* `complexDomain (cfg, f)` renders perceptual `Oklch` domain coloring of complex map `f` with optional contours. *)
  val complexDomain : {
    reRange : real * real,
    imRange : real * real,
    grid : int * int,
    phaseContours : bool,
    modContours : bool
  } * (Complex.t -> Complex.t) -> layer2d

  (* ---- 3D Mathematical Function Layers ---- *)

  (* `curve3d ((t0, t1), f)` creates an adaptive 3D space curve `p = f t` over `[t0, t1]`. *)
  val curve3d : (real * real) * (real -> Geom3d.point3) -> layer3d

  (* `surface3d (cfg, f)` creates a colormap-shaded 3D surface `z = f (x, y)` with optional wireframe and floor contours. *)
  val surface3d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int,
    wireframe : bool,
    floorContours : bool
  } * (real * real -> real) -> layer3d

  (* `parametricSurface3d (cfg, f)` creates a shaded 3D parametric surface `p = f (u, v)`. *)
  val parametricSurface3d : {
    uRange : real * real,
    vRange : real * real,
    grid : int * int,
    wireframe : bool
  } * (real * real -> Geom3d.point3) -> layer3d

  (* `complexSurface3d (cfg, f)` plots height `min(|f(z)|, maxModulus)` colored by `Oklch` phase `arg(f(z))`. *)
  val complexSurface3d : {
    reRange : real * real,
    imRange : real * real,
    grid : int * int,
    maxModulus : real
  } * (Complex.t -> Complex.t) -> layer3d

  (* `scatter3d pts` plots 3D scatter markers at each point in `pts` with per-point picking tags. *)
  val scatter3d : Geom3d.point3 vector -> layer3d

  (* `quiver3d (cfg, vf)` plots a 3D vector arrow field for `vf` over `#box cfg`. *)
  val quiver3d : {
    box : Geom3d.box3,
    grid : int * int * int
  } * (Geom3d.point3 -> Geom3d.vec3) -> layer3d

  (* `odeTrajectory3d (cfg, rhs)` integrates 3D ODE trajectories from `#initials cfg` via `Ode.solveIvp`. *)
  val odeTrajectory3d : {
    initials : Geom3d.point3 list,
    tSpan : real * real,
    odeOptions : Ode.options
  } * (real * Geom3d.point3 -> Geom3d.vec3) -> layer3d

  (* ---- R / ggplot2 Statistical Layers ---- *)

  (* `scatter pts` plots 2D data points `(x, y)` with markers and per-point hit-testing tags. *)
  val scatter : (real * real) vector -> layer2d

  (* `bubble pts` plots 2D points `(x, y, size)` with area-scaled circular markers. *)
  val bubble : (real * real * real) vector -> layer2d

  (* `line pts` plots connected 2D polylines through `(x, y)`, breaking at non-finite points. *)
  val line : (real * real) vector -> layer2d

  (* `step pts` plots a post-step staircase polyline connecting `(x, y)` observations. *)
  val step : (real * real) vector -> layer2d

  (* `ribbon rows` plots a shaded vertical band spanning `yLo` to `yHi` across `x`. *)
  val ribbon : {x : real, yLo : real, yHi : real} vector -> layer2d

  (* `errorBars rows` plots center markers with capped vertical intervals `[yLo, yHi]`. *)
  val errorBars : {x : real, y : real, yLo : real, yHi : real} vector -> layer2d

  (* `hline y` draws a horizontal reference line across the full plot width at `y`. *)
  val hline : real -> layer2d

  (* `vline x` draws a vertical reference line across the full plot height at `x`. *)
  val vline : real -> layer2d

  (* `abline cfg` draws a reference line `y = #intercept cfg + #slope cfg * x` across the plot width. *)
  val abline : {intercept : real, slope : real} -> layer2d

  (* `textAnnot cfg` places prose or inline `$...$` LaTeX math `#text cfg` at data coordinate `(#x cfg, #y cfg)`. *)
  val textAnnot : {x : real, y : real, text : string} -> layer2d

  (* `histogram cfg xs` bins `xs` with `Stats.histogram` and plots count or density bars. *)
  val histogram : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d

  (* `freqPoly cfg xs` plots a frequency polygon connecting the midpoints of `Stats.histogram` bins. *)
  val freqPoly : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d

  (* `kde cfg xs` plots a 1D kernel density estimate computed via `Stats.kde1d`, optionally filled. *)
  val kde : {bandwidth : Stats.bw_rule, filled : bool} -> real vector -> layer2d

  (* `kde2dContour cfg (xs, ys)` computes a 2D KDE via `Stats.kde2d` and plots contours or filled bands. *)
  val kde2dContour : {grid : int * int, levels : int, filled : bool} -> real vector * real vector -> layer2d

  (* `hexbin cfg pts` aggregates 2D points into hexagonal bins colored by bin count. *)
  val hexbin : {bins : int} -> (real * real) vector -> layer2d

  (* `boxplot cfg groups` draws Tukey boxplots (with optional 95% notches) for labeled groups. *)
  val boxplot : {notched : bool} -> (string * real vector) list -> layer2d

  (* `violin cfg groups` draws mirrored 1D KDE violin distributions with optional inner boxplots. *)
  val violin : {showBoxplot : bool} -> (string * real vector) list -> layer2d

  (* `ridgeline cfg groups` draws vertically stacked overlapping density ridges for labeled groups. *)
  val ridgeline : {overlap : real} -> (string * real vector) list -> layer2d

  (* `stripJitter cfg groups` draws deterministically jittered 1D strip points per labeled group. *)
  val stripJitter : {seed : int} -> (string * real vector) list -> layer2d

  (* `bar items` draws vertical categorical bars for `(category, value)` pairs with hit tags. *)
  val bar : (string * real) list -> layer2d

  (* `groupedBar groups` draws side-by-side multi-series bars per category with legend entries. *)
  val groupedBar : (string * (string * real) list) list -> layer2d

  (* `stackedBar groups` draws vertically stacked multi-series bars per category with legend entries. *)
  val stackedBar : (string * (string * real) list) list -> layer2d

  (* `ecdf cfg xs` plots the empirical CDF step curve with optional 95% DKW simultaneous band. *)
  val ecdf : {showConfidence95 : bool} -> real vector -> layer2d

  (* `qqNorm cfg xs` plots a normal Q-Q diagram with quartile reference line and optional 95% envelope. *)
  val qqNorm : {showEnvelope95 : bool} -> real vector -> layer2d

  (* `qqDist dist xs` plots a Q-Q diagram comparing sample `xs` against continuous distribution `dist`. *)
  val qqDist : Dist.t -> real vector -> layer2d

  (* `smoothOls cfg pts` fits `Stats.ols` and draws the regression line with optional 95% confidence band. *)
  val smoothOls : {showCi95 : bool} -> (real * real) vector -> layer2d

  (* `smoothPoly cfg pts` fits `Stats.polyFit` of `#degree cfg` with optional 95% confidence band. *)
  val smoothPoly : {degree : int, showCi95 : bool} -> (real * real) vector -> layer2d

  (* `smoothLoess cfg pts` fits Cleveland `Stats.loess` with optional pointwise 95% confidence band. *)
  val smoothLoess : {span : real, degree : int, showCi95 : bool} -> (real * real) vector -> layer2d

  (* `heatmap cfg mat` plots a labeled 2D matrix heatmap with colorbar and optional value annotations. *)
  val heatmap : {xLabels : string vector, yLabels : string vector, annotate : bool} -> real vector vector -> layer2d

  (* `corrMatrix cfg series` computes pairwise Pearson correlations and plots a diverging `[-1, 1]` heatmap. *)
  val corrMatrix : {names : string vector, annotate : bool} -> real vector vector -> layer2d

  (* ---- Composable Layer Modifiers ---- *)

  (* `withLabel lbl layer` assigns legend and picking series label `lbl` to 2D `layer`. *)
  val withLabel : string -> layer2d -> layer2d

  (* `withColor col layer` sets the primary stroke or marker color of 2D `layer`. *)
  val withColor : Color.t -> layer2d -> layer2d

  (* `withFillColor col layer` sets the interior fill color of 2D `layer`. *)
  val withFillColor : Color.t -> layer2d -> layer2d

  (* `withLineWidth w layer` sets the stroke width in points of 2D `layer`. *)
  val withLineWidth : real -> layer2d -> layer2d

  (* `withDash pat layer` sets the dash length pattern in points of 2D `layer`. *)
  val withDash : real list -> layer2d -> layer2d

  (* `withOpacity alpha layer` sets the opacity multiplier in `[0, 1]` of 2D `layer`. *)
  val withOpacity : real -> layer2d -> layer2d

  (* `withMarker (mk, radiusPt) layer` sets marker shape `mk` and radius `radiusPt` on 2D `layer`. *)
  val withMarker : marker * real -> layer2d -> layer2d

  (* `withColormap cmap layer` overrides the continuous colormap stops on 2D `layer`. *)
  val withColormap : (real * Color.t) list -> layer2d -> layer2d

  (* `withLabel3d lbl layer` assigns series label `lbl` to 3D `layer`. *)
  val withLabel3d : string -> layer3d -> layer3d

  (* `withColor3d col layer` sets the primary color of 3D `layer`. *)
  val withColor3d : Color.t -> layer3d -> layer3d

  (* `withColormap3d cmap layer` overrides the surface colormap stops on 3D `layer`. *)
  val withColormap3d : (real * Color.t) list -> layer3d -> layer3d

  (* `withOpacity3d alpha layer` sets the surface or curve opacity in `[0, 1]` of 3D `layer`. *)
  val withOpacity3d : real -> layer3d -> layer3d

  (* ---- Plot Builders & Multi-Panel Composition ---- *)

  (* `plot2d layers` creates a 2D plot configured with `PlotTheme.publication` and `layers`. *)
  val plot2d : layer2d list -> plot2d

  (* `plot3d layers` creates a 3D plot configured with `PlotTheme.publication`, orbit camera, and `layers`. *)
  val plot3d : layer3d list -> plot3d

  (* `withTitle txt p` sets the main title (supporting inline `$...$` LaTeX math) of `p`. *)
  val withTitle : string -> plot2d -> plot2d

  (* `withSubtitle txt p` sets the subtitle below the main title of `p`. *)
  val withSubtitle : string -> plot2d -> plot2d

  (* `withXLabel txt p` sets the horizontal axis label of `p`. *)
  val withXLabel : string -> plot2d -> plot2d

  (* `withYLabel txt p` sets the vertical axis label of `p`. *)
  val withYLabel : string -> plot2d -> plot2d

  (* `withXLim (lo, hi) p` locks the explicit X data limits of `p` to `[lo, hi]`. *)
  val withXLim : real * real -> plot2d -> plot2d

  (* `withYLim (lo, hi) p` locks the explicit Y data limits of `p` to `[lo, hi]`. *)
  val withYLim : real * real -> plot2d -> plot2d

  (* `withXScale sc p` sets the continuous horizontal axis scale of `p`. *)
  val withXScale : PlotScale.continuous -> plot2d -> plot2d

  (* `withYScale sc p` sets the continuous vertical axis scale of `p`. *)
  val withYScale : PlotScale.continuous -> plot2d -> plot2d

  (* `withXTicks ticksOpt p` overrides the horizontal axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`. *)
  val withXTicks : PlotScale.tick list option -> plot2d -> plot2d

  (* `withYTicks ticksOpt p` overrides the vertical axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`. *)
  val withYTicks : PlotScale.tick list option -> plot2d -> plot2d

  (* `withAspectEqual flag p` enforces equal data-unit aspect ratio along X and Y when `flag` is `true`. *)
  val withAspectEqual : bool -> plot2d -> plot2d

  (* `withLegend pos p` sets legend placement `pos` on `p`. *)
  val withLegend : legend_pos -> plot2d -> plot2d

  (* `withTheme th p` applies visual theme `th` to `p`. *)
  val withTheme : PlotTheme.t -> plot2d -> plot2d

  (* `withSizePt (w, h) p` sets the canvas size of `p` in typographic points. *)
  val withSizePt : real * real -> plot2d -> plot2d

  (* `withTitle3d txt p` sets the main title of 3D plot `p`. *)
  val withTitle3d : string -> plot3d -> plot3d

  (* `withAxisLabels3d (xl, yl, zl) p` sets the X, Y, and Z axis labels of 3D plot `p`. *)
  val withAxisLabels3d : string * string * string -> plot3d -> plot3d

  (* `withCamera3d cfg p` configures the spherical orbit camera of 3D plot `p`. *)
  val withCamera3d : {azimuthDeg : real, elevationDeg : real, distance : real} -> plot3d -> plot3d

  (* `withHsr3d mode p` selects the hidden-surface removal mode (`BspExactVector` or `DepthSortPainter`) for `p`. *)
  val withHsr3d : Draw3d.hsr_mode -> plot3d -> plot3d

  (* `withTheme3d th p` applies visual theme `th` to 3D plot `p`. *)
  val withTheme3d : PlotTheme.t -> plot3d -> plot3d

  (* `withSizePt3d (w, h) p` sets the canvas size of 3D plot `p` in typographic points. *)
  val withSizePt3d : real * real -> plot3d -> plot3d

  (* `single p` lifts a single 2D plot into a `figure`. *)
  val single : plot2d -> figure

  (* `single3d p` lifts a single 3D plot into a `figure`. *)
  val single3d : plot3d -> figure

  (* `grid cfg figs` arranges `figs` row-major in a `#rows cfg` by `#cols cfg` grid separated by `#gapPt cfg`. *)
  val grid : {rows : int, cols : int, gapPt : real} -> figure list -> figure

  (* `row gapPt figs` arranges `figs` horizontally in a single row separated by `gapPt`. *)
  val row : real -> figure list -> figure

  (* `col gapPt figs` arranges `figs` vertically in a single column separated by `gapPt`. *)
  val col : real -> figure list -> figure

  (* `pairs cfg series` builds a `p`-by-`p` scatter and marginal density matrix for variable vectors `series`. *)
  val pairs : {names : string vector, theme : PlotTheme.t} -> real vector vector -> figure

  (* `jointPlot cfg pts` builds a main 2D scatter-and-smooth panel aligned with top and right marginal distributions. *)
  val jointPlot : {title : string option, xLabel : string, yLabel : string, theme : PlotTheme.t} -> (real * real) vector -> figure

  (* ---- Compiled Interactive ViewModel & Pure Native Output ---- *)

  (* Resolved 2D panel viewport and invertible data/screen coordinate mappings. *)
  type panel2d_view = {
    panelId : int,
    screenRectPt : Geom2d.box,
    xScale : PlotScale.continuous,
    yScale : PlotScale.continuous,
    xLim : real * real,
    yLim : real * real,
    dataToScreen : real * real -> Geom2d.point,
    screenToData : Geom2d.point -> (real * real) option
  }

  (* Resolved 3D panel viewport, orbit camera, and world-space data bounding box. *)
  type panel3d_view = {
    panelId : int,
    screenRectPt : Geom2d.box,
    camera : Geom3d.camera,
    dataBox : Geom3d.box3
  }

  (* Semantic target identified by geometric picking in `hitTestFigure`. *)
  datatype hit_target =
      HitPoint2d of {panelId : int, series : string, index : int, x : real, y : real} (* Individual 2D scatter, bubble, error-bar, strip, or Q-Q data point. *)
    | HitCurve2d of {panelId : int, series : string} (* Continuous 2D function, line, step, KDE, ECDF, or regression curve. *)
    | HitBar of {panelId : int, series : string, category : string, value : real} (* Individual bar or histogram bin with category and value. *)
    | HitBoxplot of {panelId : int, category : string, stats : Stats.boxplot_stats} (* Tukey boxplot group carrying computed quartile and whisker statistics. *)
    | HitLegendItem of {panelId : int, series : string} (* Interactive legend row corresponding to a labeled series. *)
    | HitPoint3d of {panelId : int, series : string, index : int, point : Geom3d.point3} (* Individual 3D scatter point with world coordinates. *)
    | HitSurface3d of {panelId : int, series : string} (* 3D explicit, parametric, or complex surface mesh. *)

  (* Compiled figure combining the rendered 2D `Draw.scene`, panel coordinate views, and picking table. *)
  type compiled_figure = {
    scene : Draw.scene,
    panels2d : panel2d_view vector,
    panels3d : panel3d_view vector,
    hits : (int * hit_target) vector
  }

  (* `compile book fig` resolves domains, samples functions, lays out all panels, and builds a `compiled_figure`.

     Example: `let val cf = compile (FontBook.default ()) (single (plot2d [scatter (Vector.fromList [(0.0, 0.0), (1.0, 1.0)])])) in Vector.length (#panels2d cf) = 1 end` *)
  val compile : FontBook.t -> figure -> compiled_figure

  (* `hitTestFigure (cf, pt, tolPt)` returns semantic `hit_target`s hit at screen point `pt` within `tolPt`, topmost first. *)
  val hitTestFigure : compiled_figure * Geom2d.point * real -> hit_target list

  (* `toDraw book fig` compiles `fig` and returns its pure native `Draw.scene`. *)
  val toDraw : FontBook.t -> figure -> Draw.scene

  (* `toImage (book, cfg) fig` compiles `fig` and rasterizes it at `#dpi cfg` into a pure native `Image.t`. *)
  val toImage : FontBook.t * {dpi : real} -> figure -> Image.t
end
