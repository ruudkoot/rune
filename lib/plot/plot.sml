(* Pure native 2D and 3D mathematical and statistical plotting engine:
   delayed adaptive SML closure sampling, pole splitting, Marching Squares
   contours, Jobard-Lefer streamlines, ODE phase portraits, Oklch complex
   domain coloring, 3D surfaces and attractors, R/ggplot2 statistical layers,
   multi-panel layouts, and interaction-ready Plot.compile / hitTestFigure
   (docs/plans/lib/plot.md, M12-M14, D2, D3, D6-D9, D11). *)

(* Implements: PLOT *)
structure Plot :> PLOT =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure P = DrawPath
  structure L = PlotLayout

  val nan : real = 0.0 / 0.0

  datatype marker =
      MarkerCircle
    | MarkerSquare
    | MarkerTriangle
    | MarkerDiamond
    | MarkerPlus
    | MarkerCross
    | MarkerNone

  datatype legend_pos = datatype VizText.legend_pos

  type style2d = {
    label : string option,
    color : Color.t option,
    fillColor : Color.t option,
    lineWidth : real option,
    dash : real list,
    opacity : real option,
    marker : (marker * real) option,
    colormap : (real * Color.t) list option
  }

  val defaultStyle2d : style2d = {
    label = NONE,
    color = NONE,
    fillColor = NONE,
    lineWidth = NONE,
    dash = [],
    opacity = NONE,
    marker = NONE,
    colormap = NONE
  }

  datatype kind2d =
      KFun2d of (real -> real)
    | KFun2dRange of (real * real) * (real -> real)
    | KFunBand2d of (real * real) * (real -> real) * (real -> real)
    | KParametric2d of (real * real) * (real -> real * real)
    | KPolar2d of (real * real) * (real -> real)
    | KImplicit2d of {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real)
    | KInequality2d of {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> bool)
    | KContour2d of {
        xRange : real * real, yRange : real * real, grid : int * int,
        levels : int, filled : bool, showLabels : bool
      } * (real * real -> real)
    | KQuiver2d of {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real * real)
    | KStream2d of {xRange : real * real, yRange : real * real, density : real} * (real * real -> real * real)
    | KOdeDir2d of {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real)
    | KOdePhase2d of {
        xRange : real * real, yRange : real * real,
        initials : (real * real) list, tSpan : real * real, odeOptions : Ode.options
      } * (real * real -> real * real)
    | KComplexDomain of {
        reRange : real * real, imRange : real * real, grid : int * int,
        phaseContours : bool, modContours : bool
      } * (Complex.t -> Complex.t)
    | KScatter of (real * real) vector
    | KBubble of (real * real * real) vector
    | KLine of (real * real) vector
    | KStep of (real * real) vector
    | KRibbon of {x : real, yLo : real, yHi : real} vector
    | KErrorBars of {x : real, y : real, yLo : real, yHi : real} vector
    | KHLine of real
    | KVLine of real
    | KAbLine of {intercept : real, slope : real}
    | KTextAnnot of {x : real, y : real, text : string}
    | KHistogram of {bins : Stats.bin_rule, density : bool} * real vector
    | KFreqPoly of {bins : Stats.bin_rule, density : bool} * real vector
    | KKde of {bandwidth : Stats.bw_rule, filled : bool} * real vector
    | KKde2dContour of {grid : int * int, levels : int, filled : bool} * (real vector * real vector)
    | KHexbin of {bins : int} * (real * real) vector
    | KBoxplot of {notched : bool} * (string * real vector) list
    | KViolin of {showBoxplot : bool} * (string * real vector) list
    | KRidgeline of {overlap : real} * (string * real vector) list
    | KStripJitter of {seed : int} * (string * real vector) list
    | KBar of (string * real) list
    | KGroupedBar of (string * (string * real) list) list
    | KStackedBar of (string * (string * real) list) list
    | KEcdf of {showConfidence95 : bool} * real vector
    | KQqNorm of {showEnvelope95 : bool} * real vector
    | KQqDist of Dist.t * real vector
    | KSmoothOls of {showCi95 : bool} * (real * real) vector
    | KSmoothPoly of {degree : int, showCi95 : bool} * (real * real) vector
    | KSmoothLoess of {span : real, degree : int, showCi95 : bool} * (real * real) vector
    | KHeatmap of {xLabels : string vector, yLabels : string vector, annotate : bool} * real vector vector
    | KCorrMatrix of {names : string vector, annotate : bool} * real vector vector
    | KHorizHistKde of real vector

  type layer2d = {kind : kind2d, style : style2d}

  type style3d = {
    label : string option,
    color : Color.t option,
    colormap : (real * Color.t) list option,
    opacity : real option
  }

  val defaultStyle3d : style3d = {
    label = NONE,
    color = NONE,
    colormap = NONE,
    opacity = NONE
  }

  datatype kind3d =
      KCurve3d of (real * real) * (real -> G3.point3)
    | KSurface3d of {
        xRange : real * real, yRange : real * real, grid : int * int,
        wireframe : bool, floorContours : bool
      } * (real * real -> real)
    | KParametricSurface3d of {
        uRange : real * real, vRange : real * real, grid : int * int,
        wireframe : bool
      } * (real * real -> G3.point3)
    | KComplexSurface3d of {
        reRange : real * real, imRange : real * real, grid : int * int,
        maxModulus : real
      } * (Complex.t -> Complex.t)
    | KScatter3d of G3.point3 vector
    | KQuiver3d of {box : G3.box3, grid : int * int * int} * (G3.point3 -> G3.vec3)
    | KOdeTraj3d of {
        initials : G3.point3 list, tSpan : real * real, odeOptions : Ode.options
      } * (real * G3.point3 -> G3.vec3)

  type layer3d = {kind : kind3d, style : style3d}

  type plot2d = {
    layers : layer2d list,
    title : string option,
    subtitle : string option,
    xLabel : string option,
    yLabel : string option,
    xLim : (real * real) option,
    yLim : (real * real) option,
    xScale : VizScale.continuous,
    yScale : VizScale.continuous,
    xTicks : VizScale.tick list option,
    yTicks : VizScale.tick list option,
    aspectEqual : bool,
    legend : legend_pos,
    theme : PlotTheme.t,
    sizePt : (real * real) option
  }

  type plot3d = {
    layers : layer3d list,
    title : string option,
    subtitle : string option,
    axisLabels : string * string * string,
    xLim : (real * real) option,
    yLim : (real * real) option,
    zLim : (real * real) option,
    cameraCfg : {azimuthDeg : real, elevationDeg : real, distance : real},
    hsr : Draw3d.hsr_mode,
    legend : legend_pos,
    theme : PlotTheme.t,
    sizePt : (real * real) option
  }

  type figure = VizFigure.t

  type panel2d_view = {
    panelId : int,
    screenRectPt : G2.box,
    xScale : VizScale.continuous,
    yScale : VizScale.continuous,
    xLim : real * real,
    yLim : real * real,
    dataToScreen : real * real -> G2.point,
    screenToData : G2.point -> (real * real) option
  }

  type panel3d_view = {
    panelId : int,
    screenRectPt : G2.box,
    camera : G3.camera,
    dataBox : G3.box3
  }

  datatype hit_target =
      HitPoint2d of {panelId : int, series : string, index : int, x : real, y : real}
    | HitCurve2d of {panelId : int, series : string}
    | HitBar of {panelId : int, series : string, category : string, value : real}
    | HitBoxplot of {panelId : int, category : string, stats : Stats.boxplot_stats}
    | HitLegendItem of {panelId : int, series : string}
    | HitPoint3d of {panelId : int, series : string, index : int, point : G3.point3}
    | HitSurface3d of {panelId : int, series : string}

  type compiled_figure = {
    scene : Draw.scene,
    panels2d : panel2d_view vector,
    panels3d : panel3d_view vector,
    hits : (int * hit_target) vector
  }

  (* ---- Layer Constructors ---- *)

  fun mk2 k : layer2d = {kind = k, style = defaultStyle2d}
  fun mk3 k : layer3d = {kind = k, style = defaultStyle3d}

  fun fun2d f = mk2 (KFun2d f)
  fun fun2dRange (r, f) = mk2 (KFun2dRange (r, f))
  fun funBand2d (r, fLo, fHi) = mk2 (KFunBand2d (r, fLo, fHi))
  fun parametric2d (r, f) = mk2 (KParametric2d (r, f))
  fun polar2d (r, f) = mk2 (KPolar2d (r, f))
  fun implicit2d (cfg, f) = mk2 (KImplicit2d (cfg, f))
  fun inequality2d (cfg, f) = mk2 (KInequality2d (cfg, f))
  fun contour2d (cfg, f) = mk2 (KContour2d (cfg, f))
  fun quiver2d (cfg, f) = mk2 (KQuiver2d (cfg, f))
  fun stream2d (cfg, f) = mk2 (KStream2d (cfg, f))
  fun odeDirectionField2d (cfg, f) = mk2 (KOdeDir2d (cfg, f))
  fun odePhase2d (cfg, f) = mk2 (KOdePhase2d (cfg, f))
  fun complexDomain (cfg, f) = mk2 (KComplexDomain (cfg, f))

  fun curve3d (r, f) = mk3 (KCurve3d (r, f))
  fun surface3d (cfg, f) = mk3 (KSurface3d (cfg, f))
  fun parametricSurface3d (cfg, f) = mk3 (KParametricSurface3d (cfg, f))
  fun complexSurface3d (cfg, f) = mk3 (KComplexSurface3d (cfg, f))
  fun scatter3d pts = mk3 (KScatter3d pts)
  fun quiver3d (cfg, f) = mk3 (KQuiver3d (cfg, f))
  fun odeTrajectory3d (cfg, f) = mk3 (KOdeTraj3d (cfg, f))

  fun scatter pts = mk2 (KScatter pts)
  fun bubble pts = mk2 (KBubble pts)
  fun line pts = mk2 (KLine pts)
  fun step pts = mk2 (KStep pts)
  fun ribbon rows = mk2 (KRibbon rows)
  fun errorBars rows = mk2 (KErrorBars rows)
  fun hline y = mk2 (KHLine y)
  fun vline x = mk2 (KVLine x)
  fun abline cfg = mk2 (KAbLine cfg)
  fun textAnnot cfg = mk2 (KTextAnnot cfg)
  fun histogram cfg xs = mk2 (KHistogram (cfg, xs))
  fun freqPoly cfg xs = mk2 (KFreqPoly (cfg, xs))
  fun kde cfg xs = mk2 (KKde (cfg, xs))
  fun kde2dContour cfg xy = mk2 (KKde2dContour (cfg, xy))
  fun hexbin cfg pts = mk2 (KHexbin (cfg, pts))
  fun boxplot cfg groups = mk2 (KBoxplot (cfg, groups))
  fun violin cfg groups = mk2 (KViolin (cfg, groups))
  fun ridgeline cfg groups = mk2 (KRidgeline (cfg, groups))
  fun stripJitter cfg groups = mk2 (KStripJitter (cfg, groups))
  fun bar items = mk2 (KBar items)
  fun groupedBar groups = mk2 (KGroupedBar groups)
  fun stackedBar groups = mk2 (KStackedBar groups)
  fun ecdf cfg xs = mk2 (KEcdf (cfg, xs))
  fun qqNorm cfg xs = mk2 (KQqNorm (cfg, xs))
  fun qqDist d xs = mk2 (KQqDist (d, xs))
  fun smoothOls cfg pts = mk2 (KSmoothOls (cfg, pts))
  fun smoothPoly cfg pts = mk2 (KSmoothPoly (cfg, pts))
  fun smoothLoess cfg pts = mk2 (KSmoothLoess (cfg, pts))
  fun heatmap cfg mat = mk2 (KHeatmap (cfg, mat))
  fun corrMatrix cfg mat = mk2 (KCorrMatrix (cfg, mat))

  (* ---- Composable Modifiers ---- *)

  fun mapStyle2d f ({kind, style} : layer2d) : layer2d = {kind = kind, style = f style}
  fun withLabel s = mapStyle2d (fn st => {label = SOME s, color = #color st, fillColor = #fillColor st, lineWidth = #lineWidth st, dash = #dash st, opacity = #opacity st, marker = #marker st, colormap = #colormap st})
  fun withColor c = mapStyle2d (fn st => {label = #label st, color = SOME c, fillColor = #fillColor st, lineWidth = #lineWidth st, dash = #dash st, opacity = #opacity st, marker = #marker st, colormap = #colormap st})
  fun withFillColor c = mapStyle2d (fn st => {label = #label st, color = #color st, fillColor = SOME c, lineWidth = #lineWidth st, dash = #dash st, opacity = #opacity st, marker = #marker st, colormap = #colormap st})
  fun withLineWidth w = mapStyle2d (fn st => {label = #label st, color = #color st, fillColor = #fillColor st, lineWidth = SOME w, dash = #dash st, opacity = #opacity st, marker = #marker st, colormap = #colormap st})
  fun withDash d = mapStyle2d (fn st => {label = #label st, color = #color st, fillColor = #fillColor st, lineWidth = #lineWidth st, dash = d, opacity = #opacity st, marker = #marker st, colormap = #colormap st})
  fun withOpacity a = mapStyle2d (fn st => {label = #label st, color = #color st, fillColor = #fillColor st, lineWidth = #lineWidth st, dash = #dash st, opacity = SOME a, marker = #marker st, colormap = #colormap st})
  fun withMarker m = mapStyle2d (fn st => {label = #label st, color = #color st, fillColor = #fillColor st, lineWidth = #lineWidth st, dash = #dash st, opacity = #opacity st, marker = SOME m, colormap = #colormap st})
  fun withColormap cm = mapStyle2d (fn st => {label = #label st, color = #color st, fillColor = #fillColor st, lineWidth = #lineWidth st, dash = #dash st, opacity = #opacity st, marker = #marker st, colormap = SOME cm})

  fun mapStyle3d f ({kind, style} : layer3d) : layer3d = {kind = kind, style = f style}
  fun withLabel3d s = mapStyle3d (fn st => {label = SOME s, color = #color st, colormap = #colormap st, opacity = #opacity st})
  fun withColor3d c = mapStyle3d (fn st => {label = #label st, color = SOME c, colormap = #colormap st, opacity = #opacity st})
  fun withColormap3d cm = mapStyle3d (fn st => {label = #label st, color = #color st, colormap = SOME cm, opacity = #opacity st})
  fun withOpacity3d a = mapStyle3d (fn st => {label = #label st, color = #color st, colormap = #colormap st, opacity = SOME a})

  (* ---- Plot Builders ---- *)

  fun plot2d layers : plot2d = {
    layers = layers,
    title = NONE,
    subtitle = NONE,
    xLabel = NONE,
    yLabel = NONE,
    xLim = NONE,
    yLim = NONE,
    xScale = VizScale.Linear,
    yScale = VizScale.Linear,
    xTicks = NONE,
    yTicks = NONE,
    aspectEqual = false,
    legend = LegendAuto,
    theme = PlotTheme.publication,
    sizePt = NONE
  }

  fun plot3d layers : plot3d = {
    layers = layers,
    title = NONE,
    subtitle = NONE,
    axisLabels = ("$x$", "$y$", "$z$"),
    xLim = NONE,
    yLim = NONE,
    zLim = NONE,
    cameraCfg = {azimuthDeg = 42.0, elevationDeg = 28.0, distance = 4.2},
    hsr = Draw3d.defaultHsr,
    legend = LegendAuto,
    theme = PlotTheme.publication,
    sizePt = NONE
  }

  fun withTitle s (p : plot2d) : plot2d = {layers = #layers p, title = SOME s, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withSubtitle s (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = SOME s, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withXLabel s (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = SOME s, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withYLabel s (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = SOME s, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withXLim lim (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = SOME lim, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withYLim lim (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = SOME lim, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withXScale sc (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = sc, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withYScale sc (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = sc, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withXTicks tks (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = tks, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withYTicks tks (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = tks, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withAspectEqual b (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = b, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withLegend pos (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = pos, theme = #theme p, sizePt = #sizePt p}
  fun withTheme th (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = th, sizePt = #sizePt p}
  fun withSizePt sz (p : plot2d) : plot2d = {layers = #layers p, title = #title p, subtitle = #subtitle p, xLabel = #xLabel p, yLabel = #yLabel p, xLim = #xLim p, yLim = #yLim p, xScale = #xScale p, yScale = #yScale p, xTicks = #xTicks p, yTicks = #yTicks p, aspectEqual = #aspectEqual p, legend = #legend p, theme = #theme p, sizePt = SOME sz}

  fun setPlot3d {layers, title, subtitle, axisLabels, xLim, yLim, zLim, cameraCfg, hsr, legend, theme, sizePt} : plot3d =
    {layers = layers, title = title, subtitle = subtitle, axisLabels = axisLabels,
     xLim = xLim, yLim = yLim, zLim = zLim, cameraCfg = cameraCfg, hsr = hsr,
     legend = legend, theme = theme, sizePt = sizePt}

  fun withTitle3d s (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = SOME s, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withSubtitle3d s (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = SOME s, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withAxisLabels3d ls (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = ls, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withXLim3d lim (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = SOME lim, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withYLim3d lim (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = SOME lim, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withZLim3d lim (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = SOME lim, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withCamera3d c (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = c, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withHsr3d h (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = h, legend = #legend p, theme = #theme p, sizePt = #sizePt p}
  fun withLegend3d pos (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = pos, theme = #theme p, sizePt = #sizePt p}
  fun withTheme3d th (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = th, sizePt = #sizePt p}
  fun withSizePt3d sz (p : plot3d) : plot3d = setPlot3d {layers = #layers p, title = #title p, subtitle = #subtitle p, axisLabels = #axisLabels p, xLim = #xLim p, yLim = #yLim p, zLim = #zLim p, cameraCfg = #cameraCfg p, hsr = #hsr p, legend = #legend p, theme = #theme p, sizePt = SOME sz}

  val grid : {rows : int, cols : int, gapPt : real} -> figure list -> figure = VizFigure.grid
  val row : real -> figure list -> figure = VizFigure.row
  val col : real -> figure list -> figure = VizFigure.col

  (* ---- General Data Cleaning & Helpers ---- *)

  val maxCategories : int = 512
  val maxSeriesPerGroup : int = 64
  val maxLegendEntries : int = 64
  val maxCustomTicks : int = 256
  val maxTagsPerLayer : int = 2000

  fun hasAtLeastTwo (_ :: _ :: _) = true
    | hasAtLeastTwo _ = false

  fun hasAtLeastThree (_ :: _ :: _ :: _) = true
    | hasAtLeastThree _ = false

  fun takeList (n : int, xs : 'a list) : 'a list =
    let
      fun go (0, _, acc) = List.rev acc
        | go (_, [], acc) = List.rev acc
        | go (k, y :: ys, acc) = go (k - 1, ys, y :: acc)
    in
      if n <= 0 then [] else go (n, xs, [])
    end

  fun mapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun go (_, [], acc) = List.rev acc
        | go (i, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
    in
      go (0, xs, [])
    end

  fun lerpSafe (a : real, b : real, t : real) : real =
    let val d = b - a
    in
      if Real.isFinite d then a + t * d
      else (1.0 - t) * a + t * b
    end

  fun midpointSafe (a : real, b : real) : real =
    let val s = a + b
    in if Real.isFinite s then 0.5 * s else 0.5 * a + 0.5 * b end

  fun hypot2 (dx : real, dy : real) : real =
    if not (Real.isFinite dx) orelse not (Real.isFinite dy) then nan
    else
      let
        val ax = Real.abs dx
        val ay = Real.abs dy
        val hi = Real.max (ax, ay)
        val lo = Real.min (ax, ay)
      in
        if Real.== (hi, 0.0) then 0.0
        else
          let val r = lo / hi
          in hi * Math.sqrt (1.0 + r * r) end
      end

  fun markerCode MarkerCircle = 0
    | markerCode MarkerSquare = 1
    | markerCode MarkerTriangle = 2
    | markerCode MarkerDiamond = 3
    | markerCode MarkerPlus = 4
    | markerCode MarkerCross = 5
    | markerCode MarkerNone = 6

  fun finiteReals (v : real vector) : real vector =
    let
      val n = Vector.length v
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val x = Vector.sub (v, i)
          in collect (i + 1, if Real.isFinite x then x :: acc else acc) end
    in collect (0, []) end

  fun finitePairs (v : (real * real) vector) : (real * real) vector =
    let
      val n = Vector.length v
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val (x, y) = Vector.sub (v, i)
          in
            collect (i + 1,
              if Real.isFinite x andalso Real.isFinite y then (x, y) :: acc else acc)
          end
    in collect (0, []) end

  fun finiteXYPair (xs : real vector, ys : real vector) : real vector * real vector =
    let
      val n = Int.min (Vector.length xs, Vector.length ys)
      fun collect (i, ax, ay) =
        if i >= n then (Vector.fromList (List.rev ax), Vector.fromList (List.rev ay))
        else
          let val x = Vector.sub (xs, i); val y = Vector.sub (ys, i)
          in
            if Real.isFinite x andalso Real.isFinite y then collect (i + 1, x :: ax, y :: ay)
            else collect (i + 1, ax, ay)
          end
    in collect (0, [], []) end

  fun subsamplePairsByX (maxN : int, pts : (real * real) vector) : (real * real) vector =
    let val n = Vector.length pts
    in
      if n <= maxN then pts
      else
        let
          val sorted = VectorSort.sort (fn ((x1, _), (x2, _)) => Real.compare (x1, x2)) pts
          val m = Int.max (2, maxN)
        in
          Vector.tabulate (m, fn i =>
            let val idx = Int.min (n - 1, (i * (n - 1)) div (m - 1))
            in Vector.sub (sorted, idx) end)
        end
    end

  fun subsampleXY (maxN : int, xs : real vector, ys : real vector) : real vector * real vector =
    let val n = Vector.length xs
    in
      if n <= maxN then (xs, ys)
      else
        let
          val m = Int.max (2, maxN)
          val xs' = Vector.tabulate (m, fn i => Vector.sub (xs, Int.min (n - 1, (i * (n - 1)) div (m - 1))))
          val ys' = Vector.tabulate (m, fn i => Vector.sub (ys, Int.min (n - 1, (i * (n - 1)) div (m - 1))))
        in (xs', ys') end
    end

  fun sanitizeBinRule (rule : Stats.bin_rule) : Stats.bin_rule =
    case rule of
      Stats.FixedBins k => Stats.FixedBins (Int.max (1, Int.min (512, k)))
    | Stats.ExplicitEdges v =>
        if Vector.length v > 1024 then
          Stats.ExplicitEdges (Vector.tabulate (1024, fn i => Vector.sub (v, i)))
        else rule
    | other => other

  fun safeHistogram (rule : Stats.bin_rule, xs : real vector)
                    : {edges : real vector, counts : int vector, densities : real vector} option =
    let val clean = finiteReals xs
    in
      if Vector.length clean = 0 then NONE
      else
        (let
           val r = sanitizeBinRule rule
           val h = Stats.histogram r clean
         in
           case r of
             Stats.ExplicitEdges _ => SOME h
           | _ =>
               if Vector.length (#counts h) > 512 then
                 SOME (Stats.histogram (Stats.FixedBins 512) clean)
               else SOME h
         end handle _ => NONE)
    end

  fun safeKde1d (bw : Stats.bw_rule, gridN : int, rangeOpt : (real * real) option, xs : real vector)
                : {xs : real vector, densities : real vector, bw : real} option =
    let val clean = finiteReals xs
    in
      if Vector.length clean < 2 then NONE
      else
        SOME (Stats.kde1d {
          kernel = Stats.GaussianKernel,
          bandwidth = bw,
          gridSize = Int.max (16, Int.min (512, gridN)),
          range = rangeOpt
        } clean)
        handle _ => NONE
    end

  fun safeBoxplot (xs : real vector) : Stats.boxplot_stats option =
    let val clean = finiteReals xs
    in
      if Vector.length clean = 0 then NONE
      else SOME (Stats.boxplot clean) handle _ => NONE
    end

  fun paletteColor (theme : PlotTheme.t, idx : int) : Color.t =
    let
      val pal = #palette (#base theme)
      val n = Vector.length pal
    in
      if n = 0 then #foreground (#base theme)
      else Vector.sub (pal, idx mod n)
    end

  fun fmtCompact (v : real) : string =
    if not (Real.isFinite v) then "NaN"
    else if Real.== (v, 0.0) then "0"
    else
      let
        val av = Real.abs v
        val raw =
          if av >= 1.0e6 orelse av < 1.0e~3 then
            Real.fmt (StringCvt.SCI (SOME 2)) v
          else
            Real.fmt (StringCvt.FIX (SOME 2)) v
        val s = String.translate (fn #"~" => "-" | c => String.str c) raw
      in
        if s = "-0.00" orelse s = "0.00" then "0"
        else s
      end

  fun isLinearScale (VizScale.Linear) = true
    | isLinearScale (VizScale.Reverse s) = isLinearScale s
    | isLinearScale _ = false

  fun isLogScale (VizScale.Log10) = true
    | isLogScale (VizScale.LogBase _) = true
    | isLogScale (VizScale.Reverse s) = isLogScale s
    | isLogScale _ = false

  fun isSymlogScale (VizScale.Symlog _) = true
    | isSymlogScale (VizScale.Reverse s) = isSymlogScale s
    | isSymlogScale _ = false

  fun isSqrtScale (VizScale.Sqrt) = true
    | isSqrtScale (VizScale.Reverse s) = isSqrtScale s
    | isSqrtScale _ = false

  fun validForScale (sc : VizScale.continuous, v : real) : bool =
    Real.isFinite v andalso Real.isFinite (VizScale.forward sc v)

  (* Accumulate finite ranges respecting scale validity. *)
  type range_acc = {lo : real ref, hi : real ref, any : bool ref}

  fun newRange () : range_acc = {lo = ref (1.0 / 0.0), hi = ref (~1.0 / 0.0), any = ref false}

  fun addVal (acc : range_acc, sc : VizScale.continuous, v : real) : unit =
    if validForScale (sc, v) then (
      if not (!(#any acc)) then (
        #any acc := true;
        #lo acc := v;
        #hi acc := v
      ) else (
        if v < !(#lo acc) then #lo acc := v else ();
        if v > !(#hi acc) then #hi acc := v else ()
      )
    ) else ()

  fun addPairRange (rx : range_acc, ry : range_acc,
                    xs : VizScale.continuous, ys : VizScale.continuous,
                    x : real, y : real) : unit =
    (addVal (rx, xs, x); addVal (ry, ys, y))

  fun padLimit (sc : VizScale.continuous, lo0 : real, hi0 : real, padFrac : real) : real * real =
    let
      val (lo, hi) = if lo0 <= hi0 then (lo0, hi0) else (hi0, lo0)
    in
      if isLogScale sc then
        let
          val lo' = if Real.isFinite lo andalso lo > 0.0 then lo else 1.0e~3
          val hi' =
            if Real.isFinite hi andalso hi > lo' then hi
            else if Real.isFinite (lo' * 10.0) then lo' * 10.0
            else lo'
          val (lo1, hi1) =
            if hi' > lo' then (lo', hi')
            else (lo' * 0.1, lo')
          val l0 = VizScale.forward VizScale.Log10 lo1
          val l1 = VizScale.forward VizScale.Log10 hi1
          val pad = (l1 - l0) * padFrac
          val pLo = Math.pow (10.0, Real.max (~306.0, l0 - pad))
          val pHi = Math.pow (10.0, Real.min (306.0, l1 + pad))
          val rLo = if Real.isFinite pLo andalso pLo > 0.0 then pLo else lo1
          val rHi = if Real.isFinite pHi andalso pHi > rLo then pHi else hi1
        in
          (rLo, rHi)
        end
      else if isSymlogScale sc then
        let
          val uA = VizScale.forward sc lo
          val uB = VizScale.forward sc hi
          val u0 = Real.min (uA, uB)
          val u1 = Real.max (uA, uB)
          val uSpan = u1 - u0
          val (uLo', uHi') =
            if not (Real.isFinite uSpan) orelse uSpan <= 1.0e~12 * Real.max (1.0, Real.max (Real.abs u0, Real.abs u1)) then
              (u0 - 0.5, u1 + 0.5)
            else
              let val pad = uSpan * padFrac
              in (u0 - pad, u1 + pad) end
          val vA = VizScale.inverse sc uLo'
          val vB = VizScale.inverse sc uHi'
        in
          if Real.isFinite vA andalso Real.isFinite vB andalso not (Real.== (vA, vB)) then
            (Real.min (vA, vB), Real.max (vA, vB))
          else (lo, hi)
        end
      else
        let
          val halfSpan = 0.5 * hi - 0.5 * lo
          val maxAbs = Real.max (Real.abs lo, Real.abs hi)
        in
          if halfSpan <= 0.5e~12 * maxAbs then
            let
              val d =
                if Real.== (maxAbs, 0.0) then 1.0
                else if maxAbs >= 1.0e~9 then Real.max (1.0, maxAbs * 0.1)
                else maxAbs * 0.1
              val loRaw = if isSqrtScale sc then Real.max (0.0, lo - d) else lo - d
              val lo' = if Real.isFinite loRaw then loRaw else lo
              val hi' = if Real.isFinite (hi + d) then hi + d else hi
            in
              if hi' > lo' then (lo', hi')
              else if lo > 0.0 then (lo * 0.9, lo)
              else (lo, lo * 0.9)
            end
          else
            let
              val pad = 2.0 * (halfSpan * padFrac)
              val loRaw = if isSqrtScale sc then Real.max (0.0, lo - pad) else lo - pad
              val lo' = if Real.isFinite loRaw then loRaw else lo
              val hi' = if Real.isFinite (hi + pad) then hi + pad else hi
            in
              (lo', hi')
            end
        end
    end

  fun resolveAxisLim (explicit : (real * real) option, acc : range_acc,
                      sc : VizScale.continuous, padFrac : real,
                      defLo : real, defHi : real) : real * real =
    case explicit of
      SOME (a, b) =>
        if validForScale (sc, a) andalso validForScale (sc, b) andalso not (Real.== (a, b)) then
          if a < b then (a, b) else (b, a)
        else if validForScale (sc, a) andalso not (validForScale (sc, b)) then
          if isSqrtScale sc andalso Real.isFinite b andalso b < 0.0 andalso a > 0.0 then (0.0, a)
          else padLimit (sc, a, a, padFrac)
        else if validForScale (sc, b) andalso not (validForScale (sc, a)) then
          if isSqrtScale sc andalso Real.isFinite a andalso a < 0.0 andalso b > 0.0 then (0.0, b)
          else if isLogScale sc andalso Real.isFinite a andalso a <= 0.0 andalso b > 0.0 then
            let
              val loFallback =
                if !(#any acc) andalso !(#lo acc) > 0.0 andalso !(#lo acc) < b then !(#lo acc)
                else Real.min (0.1, b * 1.0e~3)
              val loPos = if loFallback > 0.0 andalso loFallback < b then loFallback else b * 0.1
            in (loPos, b) end
          else padLimit (sc, b, b, padFrac)
        else if validForScale (sc, a) then padLimit (sc, a, a, padFrac)
        else if isLogScale sc then (0.1, 10.0)
        else if isSqrtScale sc then (0.0, 10.0)
        else (defLo, defHi)
    | NONE =>
        if !(#any acc) then padLimit (sc, !(#lo acc), !(#hi acc), padFrac)
        else if isLogScale sc then (0.1, 10.0)
        else if isSqrtScale sc then (0.0, 10.0)
        else (defLo, defHi)

  (* ---- Hexbin Aggregation ---- *)

  type hex_cell = {cx : real, cy : real, count : int}

  fun computeHexbins (bins0 : int, pts : (real * real) vector)
                     : {cells : hex_cell list, rx : real, ry : real, maxCount : int} =
    let
      val clean = finitePairs pts
      val n = Vector.length clean
      val bins = Int.max (3, Int.min (64, bins0))
    in
      if n = 0 then {cells = [], rx = 0.5, ry = 0.5, maxCount = 1}
      else
        let
          val (x0, y0) = Vector.sub (clean, 0)
          val (xMin, xMax, yMin, yMax) =
            Vector.foldl (fn ((x, y), (a, b, c, d)) =>
              (Real.min (a, x), Real.max (b, x), Real.min (c, y), Real.max (d, y)))
              (x0, x0, y0, y0) clean
          val fBins = Real.fromInt bins
          fun axisStep (lo, hi) =
            let val d = hi - lo
            in
              if Real.isFinite d andalso d > 0.0 then d / fBins
              else if hi > lo then hi / fBins - lo / fBins
              else Real.max (1.0, 0.1 * Real.abs lo) / fBins
            end
          val dx = axisStep (xMin, xMax)
          val dy = axisStep (yMin, yMax)
          val s3 = Math.sqrt 3.0
          val cols = bins + 2
          (* Row spacing is 0.75 * dy so yMax maps to row bins / 0.75 *)
          val rows = Real.ceil (fBins / 0.75) + 2
          val counts = Array.array (cols * rows, 0)
          fun normCoord (v, lo, step) =
            let val d = v - lo
            in if Real.isFinite d then d / step else v / step - lo / step end
          fun binPt (x, y) =
            let
              val u = normCoord (x, xMin, dx)
              val v = normCoord (y, yMin, dy * 0.75)
            in
              if not (Real.isFinite u) orelse not (Real.isFinite v) then ()
              else
                let
                  val rBase = Real.floor v
                  fun cand r =
                    let
                      val off = if r mod 2 <> 0 then 0.5 else 0.0
                      val c = Real.floor (u - off + 0.5)
                      val du = u - (Real.fromInt c + off)
                      val dv = v - Real.fromInt r
                    in
                      (r, c, 3.0 * du * du + 2.25 * dv * dv)
                    end
                  val (rA, cA, dA) = cand rBase
                  val (rB, cB, dB) = cand (rBase + 1)
                  val (rBest, cBest) = if dA <= dB then (rA, cA) else (rB, cB)
                  val ri = Int.max (0, Int.min (rows - 1, rBest))
                  val ci = Int.max (0, Int.min (cols - 1, cBest))
                  val idx = ri * cols + ci
                in
                  Array.update (counts, idx, Array.sub (counts, idx) + 1)
                end
            end
          val () = Vector.app binPt clean
          val maxC = ref 1
          fun collect (r, c, acc) =
            if r >= rows then List.rev acc
            else if c >= cols then collect (r + 1, 0, acc)
            else
              let val cnt = Array.sub (counts, r * cols + c)
              in
                if cnt > 0 then (
                  if cnt > !maxC then maxC := cnt else ();
                  let
                    val off = if r mod 2 <> 0 then 0.5 else 0.0
                    val cx = xMin + (Real.fromInt c + off) * dx
                    val cy = yMin + Real.fromInt r * (dy * 0.75)
                  in
                    collect (r, c + 1, {cx = cx, cy = cy, count = cnt} :: acc)
                  end
                ) else collect (r, c + 1, acc)
              end
          val rx = dx / s3
          val ry = dy * 0.5
        in
          {cells = collect (0, 0, []), rx = rx * 1.02, ry = ry * 1.02, maxCount = !maxC}
        end
    end

  (* ---- Unique Category / Series Ordering Helpers ---- *)

  fun uniqueStringsLimited (maxN : int, xs : string list) : string list * int StringMap.map =
    let
      fun go ([], _, acc, idxMap) = (List.rev acc, idxMap)
        | go (s :: rest, nextIdx, acc, idxMap) =
            if nextIdx >= maxN then (List.rev acc, idxMap)
            else
              case StringMap.find (idxMap, s) of
                SOME _ => go (rest, nextIdx, acc, idxMap)
              | NONE => go (rest, nextIdx + 1, s :: acc, StringMap.insert (idxMap, s, nextIdx))
    in
      go (xs, 0, [], StringMap.empty)
    end

  (* ---- Compile 2D Plot ---- *)

  fun sanitizeThemeMetric (v : real, lo : real, hi : real, fallback : real) : real =
    if Real.isFinite v andalso v > 0.0 then Real.max (lo, Real.min (hi, v))
    else fallback

  datatype prepared2d =
      PrepNone
    | PrepContour of PlotContour.grid2d
    | PrepHist of {edges : real vector, counts : int vector, densities : real vector} option
    | PrepKde1 of {xs : real vector, densities : real vector, bw : real} option
    | PrepKde2 of {xs : real vector, ys : real vector, z : real vector, bwX : real, bwY : real} option
    | PrepHex of {cells : hex_cell list, rx : real, ry : real, maxCount : int}
    | PrepQqNorm of {
        theoretical : real vector, sample : real vector,
        intercept : real, slope : real,
        ci95Lo : real vector, ci95Hi : real vector
      } option
    | PrepQqDist of {
        theoretical : real vector, sample : real vector,
        intercept : real, slope : real
      } option
    | PrepHeatmap of {nRows : int, nCols : int, zMin : real, zMax : real, hasFinite : bool}
    | PrepHorizHistKde of
        {edges : real vector, counts : int vector, densities : real vector} option *
        {xs : real vector, densities : real vector, bw : real} option

  fun compilePlot2d (book : FontBook.t, p : plot2d, panelId : int,
                     nextTagR : int ref,
                     hitsAccR : (int * hit_target) list ref,
                     overrideSizePt : (real * real) option)
                    : Draw.scene * panel2d_view * bool =
    let
      val theme = #theme p
      val (rawW, rawH) =
        case overrideSizePt of
          SOME sz => sz
        | NONE =>
            (case #sizePt p of
               SOME sz => sz
             | NONE => (#widthPt theme, #heightPt theme))
      val badSize =
        not (Real.isFinite rawW andalso rawW > 0.0 andalso Real.isFinite rawH andalso rawH > 0.0)
      val defW = sanitizeThemeMetric (#widthPt theme, 80.0, 16384.0, 432.0)
      val defH = sanitizeThemeMetric (#heightPt theme, 60.0, 16384.0, 288.0)
      (* Keep scene dimensions faithful so DrawRaster enforces RasterLimitError on giant/bad sizes,
         while clamping internal layout dimensions to finite positive values so compilation never crashes. *)
      val safeW =
        if Real.isFinite rawW andalso rawW > 0.0 then Real.max (80.0, Real.min (16384.0, rawW))
        else defW
      val safeH =
        if Real.isFinite rawH andalso rawH > 0.0 then Real.max (60.0, Real.min (16384.0, rawH))
        else defH

      val tickSizePt = sanitizeThemeMetric (#tickLabelSizePt theme, 4.0, 48.0, 8.5)
      val axisSizePt = sanitizeThemeMetric (#axisLabelSizePt theme, 4.0, 48.0, 10.0)
      val titleSizePt = sanitizeThemeMetric (#titleSizePt (#base theme), 6.0, 64.0, 12.0)
      val themeLineW = sanitizeThemeMetric (#lineWidthPt theme, 0.2, 20.0, 1.5)

      val xScale = #xScale p
      val yScale = #yScale p

      fun allocTag (target : hit_target) : int =
        let val id = !nextTagR
        in nextTagR := id + 1; hitsAccR := (id, target) :: !hitsAccR; id end

      (* ---- Pass 0: Domain, Categorical Axis & Heavy Layer Precomputation ---- *)
      val rx = newRange ()
      val ry = newRange ()
      val xCatR : string vector option ref = ref NONE
      val yCatR : string vector option ref = ref NONE
      val needColorbarR : L.colorbar_spec option ref = ref NONE
      val tightRangesR = ref false

      fun registerXCat (names : string list) =
        case !xCatR of
          SOME _ => ()
        | NONE =>
            let val capped = takeList (maxCategories, names)
            in
              if List.null capped then ()
              else (
                xCatR := SOME (Vector.fromList capped);
                addVal (rx, xScale, ~0.5);
                addVal (rx, xScale, Real.fromInt (List.length capped) - 0.5)
              )
            end

      fun registerYCat (names : string list) =
        case !yCatR of
          SOME _ => ()
        | NONE =>
            let val capped = takeList (maxCategories, names)
            in
              if List.null capped then ()
              else (
                yCatR := SOME (Vector.fromList capped);
                addVal (ry, yScale, ~0.5);
                addVal (ry, yScale, Real.fromInt (List.length capped) - 0.5)
              )
            end

      fun registerColorbar (spec : L.colorbar_spec) =
        case !needColorbarR of
          SOME _ => ()
        | NONE => needColorbarR := SOME spec

      (* Pre-scan non-fun2d layers once, caching expensive computations for Pass 2. *)
      fun scanAndPrepLayer (layer as {kind, style} : layer2d) : layer2d * prepared2d =
        let
          val prep =
            case kind of
              KFun2d _ => PrepNone
            | KFun2dRange ((a, b), _) => (addVal (rx, xScale, a); addVal (rx, xScale, b); PrepNone)
            | KFunBand2d ((a, b), _, _) => (addVal (rx, xScale, a); addVal (rx, xScale, b); PrepNone)
            | KParametric2d ((t0, t1), f) =>
                (if Real.isFinite t0 andalso Real.isFinite t1 then
                   let
                     fun loop i =
                       if i > 128 then ()
                       else
                         let
                           val t = lerpSafe (t0, t1, Real.fromInt i / 128.0)
                           val (x, y) = PlotSample.safeEval2 f t
                         in
                           addPairRange (rx, ry, xScale, yScale, x, y);
                           loop (i + 1)
                         end
                   in loop 0 end
                 else ();
                 PrepNone)
            | KPolar2d ((t0, t1), f) =>
                (if Real.isFinite t0 andalso Real.isFinite t1 then
                   let
                     fun loop i =
                       if i > 128 then ()
                       else
                         let
                           val th = lerpSafe (t0, t1, Real.fromInt i / 128.0)
                           val r = PlotSample.safeEval1 f th
                         in
                           if Real.isFinite r then
                             addPairRange (rx, ry, xScale, yScale, r * Math.cos th, r * Math.sin th)
                           else ();
                           loop (i + 1)
                         end
                   in loop 0 end
                 else ();
                 PrepNone)
            | KImplicit2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
                (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                 addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true; PrepNone)
            | KInequality2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
                (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                 addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true; PrepNone)
            | KContour2d ({xRange = (x0, x1), yRange = (y0, y1), grid = (gx, gy), levels, filled, ...}, f) =>
                let
                  val effGrid =
                    if filled then PlotContour.clampFilledContourGrid (gx, gy, levels)
                    else (PlotContour.clampGrid gx, PlotContour.clampGrid gy)
                  val g = PlotContour.evalGrid {xRange = (x0, x1), yRange = (y0, y1), grid = effGrid} f
                  val cm = Option.getOpt (#colormap style, #colormap (#base theme))
                in
                  addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                  addVal (ry, yScale, y0); addVal (ry, yScale, y1);
                  tightRangesR := true;
                  if filled andalso #hasFinite g then
                    registerColorbar {cmap = cm, zMin = #zMin g, zMax = #zMax g, divergingPivot = NONE}
                  else ();
                  PrepContour g
                end
            | KQuiver2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
                (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                 addVal (ry, yScale, y0); addVal (ry, yScale, y1); PrepNone)
            | KStream2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
                (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                 addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true; PrepNone)
            | KOdeDir2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
                (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                 addVal (ry, yScale, y0); addVal (ry, yScale, y1); PrepNone)
            | KOdePhase2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
                (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
                 addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true; PrepNone)
            | KComplexDomain ({reRange = (r0, r1), imRange = (i0, i1), ...}, _) =>
                (addVal (rx, xScale, r0); addVal (rx, xScale, r1);
                 addVal (ry, yScale, i0); addVal (ry, yScale, i1); tightRangesR := true; PrepNone)
            | KScatter pts =>
                (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KBubble pts =>
                (Vector.app (fn (x, y, _) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KLine pts =>
                (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KStep pts =>
                (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KRibbon rows =>
                (Vector.app (fn r => (addVal (rx, xScale, #x r); addVal (ry, yScale, #yLo r); addVal (ry, yScale, #yHi r))) rows; PrepNone)
            | KErrorBars rows =>
                (Vector.app (fn r => (addVal (rx, xScale, #x r); addVal (ry, yScale, #y r); addVal (ry, yScale, #yLo r); addVal (ry, yScale, #yHi r))) rows; PrepNone)
            | KHLine y => (addVal (ry, yScale, y); PrepNone)
            | KVLine x => (addVal (rx, xScale, x); PrepNone)
            | KAbLine _ => PrepNone
            | KTextAnnot {x, y, ...} => (addPairRange (rx, ry, xScale, yScale, x, y); PrepNone)
            | KHistogram ({bins, density}, xs) =>
                let val hOpt = safeHistogram (bins, xs)
                in
                  case hOpt of
                    NONE => ()
                  | SOME h =>
                      let
                        val es = #edges h
                        val n = Vector.length es
                      in
                        if n >= 2 then (
                          addVal (rx, xScale, Vector.sub (es, 0));
                          addVal (rx, xScale, Vector.sub (es, n - 1));
                          if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                          if density then Vector.app (fn d => addVal (ry, yScale, d)) (#densities h)
                          else Vector.app (fn c => addVal (ry, yScale, Real.fromInt c)) (#counts h)
                        ) else ()
                      end;
                  PrepHist hOpt
                end
            | KFreqPoly ({bins, density}, xs) =>
                let val hOpt = safeHistogram (bins, xs)
                in
                  case hOpt of
                    NONE => ()
                  | SOME h =>
                      let val es = #edges h; val n = Vector.length es
                      in
                        if n >= 2 then (
                          addVal (rx, xScale, Vector.sub (es, 0));
                          addVal (rx, xScale, Vector.sub (es, n - 1));
                          if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                          if density then Vector.app (fn d => addVal (ry, yScale, d)) (#densities h)
                          else Vector.app (fn c => addVal (ry, yScale, Real.fromInt c)) (#counts h)
                        ) else ()
                      end;
                  PrepHist hOpt
                end
            | KKde ({bandwidth, ...}, xs) =>
                let val kOpt = safeKde1d (bandwidth, 192, NONE, xs)
                in
                  case kOpt of
                    NONE => ()
                  | SOME k => (
                      Vector.app (fn x => addVal (rx, xScale, x)) (#xs k);
                      if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                      Vector.app (fn d => addVal (ry, yScale, d)) (#densities k)
                    );
                  PrepKde1 kOpt
                end
            | KKde2dContour ({grid = (gx0, gy0), levels, filled}, (xs, ys)) =>
                let
                  val (cx0, cy0) = finiteXYPair (xs, ys)
                  val (gx, gy) =
                    if filled then
                      let val (a, b) = PlotContour.clampFilledContourGrid (Int.max (8, gx0), Int.max (8, gy0), Int.min (24, levels))
                      in (Int.max (8, a), Int.max (8, b)) end
                    else (Int.max (8, Int.min (128, gx0)), Int.max (8, Int.min (128, gy0)))
                  val maxPts = Int.max (64, 2000000 div (gx * gy))
                  val (cx, cy) = subsampleXY (maxPts, cx0, cy0)
                  val k2Opt =
                    if Vector.length cx >= 2 then
                      (SOME (Stats.kde2d {
                        gridX = gx, gridY = gy,
                        xRange = NONE, yRange = NONE
                      } (cx, cy)) handle _ => NONE)
                    else NONE
                in
                  case k2Opt of
                    NONE => ()
                  | SOME k2 =>
                      let
                        val nX = Vector.length (#xs k2)
                        val nY = Vector.length (#ys k2)
                      in
                        addVal (rx, xScale, Vector.sub (#xs k2, 0));
                        addVal (rx, xScale, Vector.sub (#xs k2, nX - 1));
                        addVal (ry, yScale, Vector.sub (#ys k2, 0));
                        addVal (ry, yScale, Vector.sub (#ys k2, nY - 1));
                        tightRangesR := true;
                        if filled then
                          let
                            val zMax = Vector.foldl Real.max 0.0 (#z k2)
                            val cm = Option.getOpt (#colormap style, #colormap (#base theme))
                          in registerColorbar {cmap = cm, zMin = 0.0, zMax = Real.max (1.0e~12, zMax), divergingPivot = NONE} end
                        else ()
                      end;
                  PrepKde2 k2Opt
                end
            | KHexbin ({bins}, pts) =>
                let
                  val () = Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
                  val hb = computeHexbins (bins, pts)
                  val cm = Option.getOpt (#colormap style, #colormap (#base theme))
                in
                  registerColorbar {cmap = cm, zMin = 0.0, zMax = Real.fromInt (#maxCount hb), divergingPivot = NONE};
                  PrepHex hb
                end
            | KBoxplot (_, groups) =>
                let val gs = takeList (maxCategories, groups)
                in
                  registerXCat (List.map #1 gs);
                  List.app (fn (_, xs) =>
                    Vector.app (fn v => addVal (ry, yScale, v)) xs) gs;
                  PrepNone
                end
            | KViolin (_, groups) =>
                let val gs = takeList (maxCategories, groups)
                in
                  registerXCat (List.map #1 gs);
                  List.app (fn (_, xs) =>
                    Vector.app (fn v => addVal (ry, yScale, v)) xs) gs;
                  PrepNone
                end
            | KRidgeline ({overlap}, groups) =>
                let
                  val gs = takeList (maxCategories, groups)
                  val ov = Real.max (0.0, Real.min (2.5, if Real.isFinite overlap then overlap else 0.5))
                  val k = List.length gs
                in
                  registerYCat (List.map #1 gs);
                  if k > 0 then (
                    addVal (ry, yScale, ~0.2);
                    addVal (ry, yScale, Real.fromInt (k - 1) + 1.0 + ov)
                  ) else ();
                  List.app (fn (_, xs) =>
                    Vector.app (fn v => addVal (rx, xScale, v)) xs) gs;
                  PrepNone
                end
            | KStripJitter (_, groups) =>
                let val gs = takeList (maxCategories, groups)
                in
                  registerXCat (List.map #1 gs);
                  List.app (fn (_, xs) =>
                    Vector.app (fn v => addVal (ry, yScale, v)) xs) gs;
                  PrepNone
                end
            | KBar items =>
                let val its = takeList (maxCategories, items)
                in
                  registerXCat (List.map #1 its);
                  if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                  List.app (fn (_, v) => addVal (ry, yScale, v)) its;
                  PrepNone
                end
            | KGroupedBar groups =>
                let val gs = takeList (maxCategories, groups)
                in
                  registerXCat (List.map #1 gs);
                  if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                  List.app (fn (_, pairs) =>
                    List.app (fn (_, v) => addVal (ry, yScale, v)) (takeList (maxSeriesPerGroup, pairs))) gs;
                  PrepNone
                end
            | KStackedBar groups =>
                let val gs = takeList (maxCategories, groups)
                in
                  registerXCat (List.map #1 gs);
                  if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                  List.app (fn (_, pairs) =>
                    let
                      val (posS, negS) =
                        List.foldl (fn ((_, v), (ps, ns)) =>
                          if not (Real.isFinite v) then (ps, ns)
                          else if v >= 0.0 then (ps + v, ns)
                          else (ps, ns + v)) (0.0, 0.0) (takeList (maxSeriesPerGroup, pairs))
                    in
                      addVal (ry, yScale, posS);
                      addVal (ry, yScale, negS)
                    end) gs;
                  PrepNone
                end
            | KEcdf (_, xs) =>
                let val clean = finiteReals xs
                in
                  Vector.app (fn x => addVal (rx, xScale, x)) clean;
                  addVal (ry, yScale, 0.0);
                  addVal (ry, yScale, 1.0);
                  PrepNone
                end
            | KQqNorm (_, xs) =>
                let
                  val clean = finiteReals xs
                  val qqOpt =
                    if Vector.length clean < 2 then NONE
                    else (SOME (Stats.qqNormal clean) handle _ => NONE)
                in
                  case qqOpt of
                    NONE => ()
                  | SOME qq => (
                      Vector.app (fn t => addVal (rx, xScale, t)) (#theoretical qq);
                      Vector.app (fn s => addVal (ry, yScale, s)) (#sample qq)
                    );
                  PrepQqNorm qqOpt
                end
            | KQqDist (d, xs) =>
                let
                  val clean = finiteReals xs
                  val qqOpt =
                    if Vector.length clean < 2 then NONE
                    else (SOME (Stats.qqDist d clean) handle _ => NONE)
                in
                  case qqOpt of
                    NONE => ()
                  | SOME qq => (
                      Vector.app (fn t => addVal (rx, xScale, t)) (#theoretical qq);
                      Vector.app (fn s => addVal (ry, yScale, s)) (#sample qq)
                    );
                  PrepQqDist qqOpt
                end
            | KSmoothOls (_, pts) =>
                (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KSmoothPoly (_, pts) =>
                (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KSmoothLoess (_, pts) =>
                (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts; PrepNone)
            | KHeatmap ({xLabels, yLabels, ...}, mat) =>
                let
                  val nRows = Int.min (256, Vector.length mat)
                  fun maxCols (r, mx) =
                    if r >= nRows then mx
                    else maxCols (r + 1, Int.max (mx, Vector.length (Vector.sub (mat, r))))
                  val nCols = Int.min (256, maxCols (0, 0))
                  val xLabs = List.tabulate (nCols, fn i => if i < Vector.length xLabels then Vector.sub (xLabels, i) else Int.toString i)
                  val yLabs = List.tabulate (nRows, fn i => if i < Vector.length yLabels then Vector.sub (yLabels, i) else Int.toString i)
                  val zMinR = ref (1.0 / 0.0)
                  val zMaxR = ref (~1.0 / 0.0)
                  val anyZ = ref false
                  fun scanR r =
                    if r >= nRows then ()
                    else
                      let
                        val rowV = Vector.sub (mat, r)
                        val cLim = Int.min (nCols, Vector.length rowV)
                        fun scanC c =
                          if c >= cLim then ()
                          else
                            let val v = Vector.sub (rowV, c)
                            in
                              if Real.isFinite v then (
                                if not (!anyZ) then (anyZ := true; zMinR := v; zMaxR := v)
                                else (if v < !zMinR then zMinR := v else (); if v > !zMaxR then zMaxR := v else ())
                              ) else ();
                              scanC (c + 1)
                            end
                      in scanC 0; scanR (r + 1) end
                  val () = scanR 0
                  val cm = Option.getOpt (#colormap style, #colormap (#base theme))
                  val zLo = if !anyZ then !zMinR else 0.0
                  val zHi = if !anyZ then !zMaxR else 1.0
                in
                  registerXCat xLabs;
                  registerYCat yLabs;
                  tightRangesR := true;
                  if !anyZ then
                    registerColorbar {cmap = cm, zMin = zLo, zMax = zHi, divergingPivot = NONE}
                  else ();
                  PrepHeatmap {nRows = nRows, nCols = nCols, zMin = zLo, zMax = zHi, hasFinite = !anyZ}
                end
            | KCorrMatrix ({names, ...}, series) =>
                let
                  val nVar = Int.min (32, Vector.length series)
                  val labs = List.tabulate (nVar, fn i => if i < Vector.length names then Vector.sub (names, i) else "V" ^ Int.toString i)
                  val cm = Option.getOpt (#colormap style, ColorPalette.coolwarm)
                in
                  registerXCat labs;
                  registerYCat labs;
                  tightRangesR := true;
                  registerColorbar {cmap = cm, zMin = ~1.0, zMax = 1.0, divergingPivot = SOME 0.0};
                  PrepNone
                end
            | KHorizHistKde xs =>
                let
                  val hOpt = safeHistogram (Stats.FreedmanDiaconis, xs)
                  val kOpt = safeKde1d (Stats.Silverman, 128, NONE, xs)
                in
                  (case hOpt of
                     NONE => ()
                   | SOME h =>
                       let val es = #edges h; val n = Vector.length es
                       in
                         if n >= 2 then (
                           addVal (ry, yScale, Vector.sub (es, 0));
                           addVal (ry, yScale, Vector.sub (es, n - 1));
                           addVal (rx, xScale, 0.0);
                           Vector.app (fn d => addVal (rx, xScale, d)) (#densities h)
                         ) else ()
                       end);
                  (case kOpt of
                     NONE => ()
                   | SOME k => (
                       addVal (rx, xScale, 0.0);
                       Vector.app (fn d => addVal (rx, xScale, d)) (#densities k)
                     ));
                  PrepHorizHistKde (hOpt, kOpt)
                end
        in
          (layer, prep)
        end

      val preparedLayers = List.map scanAndPrepLayer (#layers p)

      (* Resolve X limits before sampling fun2d Y ranges *)
      val xPad = if !tightRangesR orelse Option.isSome (!xCatR) then 0.0 else 0.05
      val (xLo0, xHi0) = resolveAxisLim (#xLim p, rx, xScale, xPad, ~5.0, 5.0)

      fun visibleRange (a : real, b : real) : (real * real) option =
        if not (Real.isFinite a) orelse not (Real.isFinite b) then NONE
        else
          let
            val lo = Real.max (xLo0, Real.min (a, b))
            val hi = Real.min (xHi0, Real.max (a, b))
          in
            if hi > lo then SOME (lo, hi) else NONE
          end

      (* Now estimate Y ranges for delayed 1D function layers in yScale space *)
      val () = List.app (fn ({kind, ...}, _) =>
        case kind of
          KFun2d f =>
            (case PlotSample.estimateFunYRange (xScale, yScale, xLo0, xHi0, f) of
               SOME (a, b) => (addVal (ry, yScale, a); addVal (ry, yScale, b))
             | NONE => ())
        | KFun2dRange ((a, b), f) =>
            (case visibleRange (a, b) of
               SOME (lo, hi) =>
                 (case PlotSample.estimateFunYRange (xScale, yScale, lo, hi, f) of
                    SOME (y0, y1) => (addVal (ry, yScale, y0); addVal (ry, yScale, y1))
                  | NONE => ())
             | NONE => ())
        | KFunBand2d ((a, b), fLo, fHi) =>
            (case visibleRange (a, b) of
               SOME (lo, hi) => (
                 case PlotSample.estimateFunYRange (xScale, yScale, lo, hi, fLo) of
                   SOME (y0, y1) => (addVal (ry, yScale, y0); addVal (ry, yScale, y1))
                 | NONE => ();
                 case PlotSample.estimateFunYRange (xScale, yScale, lo, hi, fHi) of
                   SOME (y0, y1) => (addVal (ry, yScale, y0); addVal (ry, yScale, y1))
                 | NONE => ()
               )
             | NONE => ())
        | _ => ()) preparedLayers

      val yPad = if !tightRangesR orelse Option.isSome (!yCatR) then 0.0 else 0.06
      val (yLo0, yHi0) = resolveAxisLim (#yLim p, ry, yScale, yPad, ~1.0, 1.0)

      (* ---- Collect Legend Entries ---- *)
      fun collectLegendEntries () : L.legend_entry list =
        if #legend p = LegendNone then []
        else
          let
            fun walk (_, [], _, acc) = List.rev acc
              | walk (idx, ({kind, style} : layer2d) :: rest, count, acc) =
                  if count >= maxLegendEntries then List.rev acc
                  else
                    let
                      val baseCol = Option.getOpt (#color style, paletteColor (theme, idx))
                      val mkCode =
                        case #marker style of
                          SOME (mk, _) => markerCode mk
                        | NONE =>
                            (case kind of
                               KScatter _ => 0
                             | KBubble _ => 0
                             | KStripJitter _ => 0
                             | KQqNorm _ => 0
                             | KQqDist _ => 0
                             | _ => 6)
                      fun addBarSeries groups =
                        let
                          val gs = takeList (maxCategories, groups)
                          val rawNames = List.concat (List.map (fn (_, ps) => List.map #1 (takeList (maxSeriesPerGroup, ps))) gs)
                          val (sNames, _) = uniqueStringsLimited (Int.min (maxSeriesPerGroup, maxLegendEntries - count), rawNames)
                          val items = mapi (fn (si, sn) =>
                            let val tid = allocTag (HitLegendItem {panelId = panelId, series = sn})
                            in {label = sn, color = paletteColor (theme, si), dash = [], isPatch = true, markerCode = 6, tagId = tid} end) sNames
                        in
                          walk (idx + 1, rest, count + List.length items, List.revAppend (items, acc))
                        end
                    in
                      case kind of
                        KGroupedBar groups => addBarSeries groups
                      | KStackedBar groups => addBarSeries groups
                      | _ =>
                          (case #label style of
                             NONE => walk (idx + 1, rest, count, acc)
                           | SOME lbl =>
                               let
                                 val isPatch =
                                   case kind of
                                     KHistogram _ => true
                                   | KBar _ => true
                                   | KBoxplot _ => true
                                   | KViolin _ => true
                                   | KRibbon _ => true
                                   | KFunBand2d _ => true
                                   | KInequality2d _ => true
                                   | _ => false
                                 val tid = allocTag (HitLegendItem {panelId = panelId, series = lbl})
                                 val entry : L.legend_entry = {
                                   label = lbl,
                                   color = Option.getOpt (#fillColor style, baseCol),
                                   dash = #dash style,
                                   isPatch = isPatch,
                                   markerCode = mkCode,
                                   tagId = tid
                                 }
                               in walk (idx + 1, rest, count + 1, entry :: acc) end)
                    end
          in
            walk (0, #layers p, 0, [])
          end

      val legendEntries = collectLegendEntries ()
      val (legW, legH, legMeasured) = L.measureLegend (book, theme, legendEntries)
      val effectiveLegendPos =
        if List.null legendEntries then LegendNone
        else
          case #legend p of
            LegendAuto =>
              if List.length legendEntries > 5 orelse legW > safeW * 0.34 then LegendOutsideRight
              else LegendTopRight
          | other => other

      (* ---- Pass 1: Measure Titles, Axis Labels, Ticks, Colorbar & Margins ---- *)
      val titlePara =
        case #title p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, titleSizePt, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val subPara =
        case #subtitle p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, axisSizePt, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val xLabPara =
        case #xLabel p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, axisSizePt, NONE, FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val yLabPara =
        case #yLabel p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, axisSizePt, NONE, FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE

      val topM =
        10.0
        + (case titlePara of SOME tp => #heightPt tp + 4.0 | NONE => 0.0)
        + (case subPara of SOME sp => #heightPt sp + 4.0 | NONE => 0.0)

      val estAvailH = Real.max (40.0, safeH - topM - 44.0)

      fun catTicks (v : string vector) : VizScale.tick list =
        List.tabulate (Vector.length v, fn i => {value = Real.fromInt i, label = Vector.sub (v, i), major = true})

      val preYTicks =
        case #yTicks p of
          SOME tks => takeList (maxCustomTicks, tks)
        | NONE =>
            (case !yCatR of
               SOME v => catTicks v
             | NONE =>
                 VizScale.ticks {
                   scale = yScale, minVal = yLo0, maxVal = yHi0,
                   targetCount = Int.max (3, Int.min (8, Real.round (estAvailH / 34.0))),
                   availablePt = estAvailH, labelSizePt = tickSizePt
                 })

      val maxYTickW =
        List.foldl (fn (tk, mw) =>
          if not (#major tk) then mw
          else
            let val tp = L.layoutText (book, theme, tickSizePt, NONE, FontLayout.AlignRight, #label tk)
            in Real.max (mw, #widthPt tp) end) 18.0 preYTicks

      val leftM =
        10.0
        + (case yLabPara of SOME yp => #heightPt yp + 6.0 | NONE => 0.0)
        + Real.min (safeW * 0.35, maxYTickW) + 8.0

      val cbarReserve = if Option.isSome (!needColorbarR) then 58.0 else 0.0
      val legRightReserve =
        case effectiveLegendPos of
          LegendOutsideRight => legW + 14.0
        | _ => 0.0
      val legBottomReserve =
        case effectiveLegendPos of
          LegendOutsideBottom => legH + 12.0
        | _ => 0.0
      val bottomM =
        10.0
        + (case xLabPara of SOME xp => #heightPt xp + 5.0 | NONE => 0.0)
        + (tickSizePt * 1.45) + 8.0
        + legBottomReserve
      val rightM = Real.min (safeW * 0.42, 12.0 + cbarReserve + legRightReserve)

      val plotMinX = Real.min (safeW - 28.0, leftM)
      val plotMaxX = Real.max (plotMinX + 24.0, safeW - rightM)
      val plotMinY = Real.min (safeH - 28.0, topM)
      val plotMaxY = Real.max (plotMinY + 24.0, safeH - bottomM)
      val plotBox : G2.box = {minX = plotMinX, minY = plotMinY, maxX = plotMaxX, maxY = plotMaxY}
      val plotW = plotMaxX - plotMinX
      val plotH = plotMaxY - plotMinY

      (* Equal aspect ratio adjustment (linear scales only, overflow- and tiny-scale-safe) *)
      val ((xLo, xHi), (yLo, yHi)) =
        if #aspectEqual p andalso isLinearScale xScale andalso isLinearScale yScale then
          let
            val hx = 0.5 * xHi0 - 0.5 * xLo0
            val hy = 0.5 * yHi0 - 0.5 * yLo0
          in
            if Real.isFinite hx andalso Real.isFinite hy andalso hx > 0.0 andalso hy > 0.0 then
              let
                val dataAspect = hx / hy
                val boxAspect = plotW / plotH
              in
                if not (Real.isFinite dataAspect) then ((xLo0, xHi0), (yLo0, yHi0))
                else if boxAspect > dataAspect then
                  let
                    val midX = midpointSafe (xLo0, xHi0)
                    val halfX = hy * boxAspect
                    val a = midX - halfX
                    val b = midX + halfX
                  in
                    if Real.isFinite a andalso Real.isFinite b andalso b > a then
                      ((a, b), (yLo0, yHi0))
                    else ((xLo0, xHi0), (yLo0, yHi0))
                  end
                else
                  let
                    val midY = midpointSafe (yLo0, yHi0)
                    val halfY = hx / boxAspect
                    val a = midY - halfY
                    val b = midY + halfY
                  in
                    if Real.isFinite a andalso Real.isFinite b andalso b > a then
                      ((xLo0, xHi0), (a, b))
                    else ((xLo0, xHi0), (yLo0, yHi0))
                  end
              end
            else ((xLo0, xHi0), (yLo0, yHi0))
          end
        else ((xLo0, xHi0), (yLo0, yHi0))

      (* Final exact transformed domain bounds & invertible screen/data mappings.
         Ordering uX0 <= uX1 and uY0 <= uY1 preserves Reverse scale orientation! *)
      val sxA = VizScale.forward xScale xLo
      val sxB = VizScale.forward xScale xHi
      val syA = VizScale.forward yScale yLo
      val syB = VizScale.forward yScale yHi
      val xBoundsOk = Real.isFinite sxA andalso Real.isFinite sxB
      val yBoundsOk = Real.isFinite syA andalso Real.isFinite syB
      val uX0 = if xBoundsOk then Real.min (sxA, sxB) else nan
      val uX1 = if xBoundsOk then Real.max (sxA, sxB) else nan
      val uY0 = if yBoundsOk then Real.min (syA, syB) else nan
      val uY1 = if yBoundsOk then Real.max (syA, syB) else nan
      val sxDiff = uX1 - uX0
      val sxHalf = 0.5 * uX1 - 0.5 * uX0
      val syDiff = uY1 - uY0
      val syHalf = 0.5 * uY1 - 0.5 * uY0

      fun normX (u : real) : real =
        if not xBoundsOk orelse not (Real.isFinite u) then nan
        else if Real.isFinite sxDiff andalso sxDiff > 0.0 then
          let val d = u - uX0
          in if Real.isFinite d then d / sxDiff else (0.5 * u - 0.5 * uX0) / sxHalf end
        else if Real.isFinite sxHalf andalso sxHalf > 0.0 then
          (0.5 * u - 0.5 * uX0) / sxHalf
        else nan

      fun normY (u : real) : real =
        if not yBoundsOk orelse not (Real.isFinite u) then nan
        else if Real.isFinite syDiff andalso syDiff > 0.0 then
          let val d = u - uY0
          in if Real.isFinite d then d / syDiff else (0.5 * u - 0.5 * uY0) / syHalf end
        else if Real.isFinite syHalf andalso syHalf > 0.0 then
          (0.5 * u - 0.5 * uY0) / syHalf
        else nan

      fun denormX (t : real) : real =
        if not xBoundsOk then nan
        else lerpSafe (uX0, uX1, t)

      fun denormY (t : real) : real =
        if not yBoundsOk then nan
        else lerpSafe (uY0, uY1, t)

      fun dataToScreen (x : real, y : real) : G2.point =
        let
          val px = plotMinX + normX (VizScale.forward xScale x) * plotW
          val py = plotMaxY - normY (VizScale.forward yScale y) * plotH
        in
          G2.pt (px, py)
        end

      fun dataToScreenOpt (x : real, y : real) : G2.point option =
        let val pt = dataToScreen (x, y)
        in
          if Real.isFinite (#x pt) andalso Real.isFinite (#y pt) then SOME pt else NONE
        end

      fun screenToData (pt : G2.point) : (real * real) option =
        if not (Real.isFinite (#x pt)) orelse not (Real.isFinite (#y pt)) then NONE
        else if #x pt < plotMinX - 1.0e~9 orelse #x pt > plotMaxX + 1.0e~9
                orelse #y pt < plotMinY - 1.0e~9 orelse #y pt > plotMaxY + 1.0e~9 then NONE
        else
          let
            val tx = (#x pt - plotMinX) / plotW
            val ty = (plotMaxY - #y pt) / plotH
            val x = VizScale.inverse xScale (denormX tx)
            val y = VizScale.inverse yScale (denormY ty)
          in
            if Real.isFinite x andalso Real.isFinite y then SOME (x, y) else NONE
          end

      (* Local screen-space derivatives (dScreenX/dx, dScreenY/dy) for vector/slope fields *)
      fun screenDerivX (x : real, dxHint : real) : real option =
        if not xBoundsOk then NONE
        else if isLinearScale xScale then
          let
            val sign = if sxB >= sxA then 1.0 else ~1.0
            val d =
              if Real.isFinite sxDiff andalso sxDiff > 0.0 then sign * (plotW / sxDiff)
              else if Real.isFinite sxHalf andalso sxHalf > 0.0 then sign * ((0.5 * plotW) / sxHalf)
              else nan
          in if Real.isFinite d then SOME d else NONE end
        else
          let
            val ux0 = VizScale.forward xScale x
          in
            if not (Real.isFinite ux0) then NONE
            else
              let
                val h0 = Real.max (Real.abs dxHint * 1.0e~4, Real.abs x * 1.0e~6)
                val h = if h0 > 0.0 andalso Real.isFinite h0 then h0 else 1.0e~6
                val uxP = VizScale.forward xScale (x + h)
              in
                if Real.isFinite uxP then
                  let val d = ((normX uxP - normX ux0) * plotW) / h
                  in if Real.isFinite d then SOME d else NONE end
                else
                  let val uxM = VizScale.forward xScale (x - h)
                  in
                    if Real.isFinite uxM then
                      let val d = ((normX ux0 - normX uxM) * plotW) / h
                      in if Real.isFinite d then SOME d else NONE end
                    else NONE
                  end
              end
          end

      fun screenDerivY (y : real, dyHint : real) : real option =
        if not yBoundsOk then NONE
        else if isLinearScale yScale then
          let
            val sign = if syB >= syA then ~1.0 else 1.0
            val d =
              if Real.isFinite syDiff andalso syDiff > 0.0 then sign * (plotH / syDiff)
              else if Real.isFinite syHalf andalso syHalf > 0.0 then sign * ((0.5 * plotH) / syHalf)
              else nan
          in if Real.isFinite d then SOME d else NONE end
        else
          let
            val uy0 = VizScale.forward yScale y
          in
            if not (Real.isFinite uy0) then NONE
            else
              let
                val h0 = Real.max (Real.abs dyHint * 1.0e~4, Real.abs y * 1.0e~6)
                val h = if h0 > 0.0 andalso Real.isFinite h0 then h0 else 1.0e~6
                val uyP = VizScale.forward yScale (y + h)
              in
                if Real.isFinite uyP then
                  let val d = ~(((normY uyP - normY uy0) * plotH) / h)
                  in if Real.isFinite d then SOME d else NONE end
                else
                  let val uyM = VizScale.forward yScale (y - h)
                  in
                    if Real.isFinite uyM then
                      let val d = ~(((normY uy0 - normY uyM) * plotH) / h)
                      in if Real.isFinite d then SOME d else NONE end
                    else NONE
                  end
              end
          end

      (* Recompute ticks against final plotBox and resolved limits *)
      val xTicks =
        case #xTicks p of
          SOME tks => takeList (maxCustomTicks, tks)
        | NONE =>
            (case !xCatR of
               SOME v => catTicks v
             | NONE =>
                 VizScale.ticks {
                   scale = xScale, minVal = xLo, maxVal = xHi,
                   targetCount = Int.max (3, Int.min (9, Real.round (plotW / 55.0))),
                   availablePt = plotW, labelSizePt = tickSizePt
                 })

      val yTicks =
        case #yTicks p of
          SOME tks => takeList (maxCustomTicks, tks)
        | NONE =>
            (case !yCatR of
               SOME v => catTicks v
             | NONE =>
                 VizScale.ticks {
                   scale = yScale, minVal = yLo, maxVal = yHi,
                   targetCount = Int.max (3, Int.min (8, Real.round (plotH / 34.0))),
                   availablePt = plotH, labelSizePt = tickSizePt
                 })

      (* ---- Pass 2: Render Data Layers ---- *)
      fun polylineNodes (runs : (real * real) list list, col : Color.t,
                         widthPt : real, dash : real list) : Draw.node =
        let
          val contours =
            List.concat (List.map (fn pts =>
              let
                val sPts = List.mapPartial dataToScreenOpt pts
              in
                if hasAtLeastTwo sPts then P.polyline (Vector.fromList sPts) else []
              end) runs)
        in
          if List.null contours then Draw.Empty
          else Draw.Stroke {contours = contours, style = L.strokeStyle (widthPt, dash), paint = Draw.Solid col}
        end

      (* Build gap-splitting filled polygons from (x, yHi, yLo) rows *)
      fun ribbonPolygons (pairs : (G2.point * G2.point) option list, paint : Draw.paint) : Draw.node =
        let
          fun flush (hiRev, loAcc, acc) =
            let val poly = List.revAppend (hiRev, loAcc)
            in
              if hasAtLeastThree poly then
                Draw.Fill {contours = P.polygon (Vector.fromList poly), rule = Draw.NonZero, paint = paint} :: acc
              else acc
            end
          fun walk ([], hiRev, loAcc, acc) = List.rev (flush (hiRev, loAcc, acc))
            | walk (NONE :: rest, hiRev, loAcc, acc) = walk (rest, [], [], flush (hiRev, loAcc, acc))
            | walk (SOME (pH, pL) :: rest, hiRev, loAcc, acc) = walk (rest, pH :: hiRev, pL :: loAcc, acc)
          val nodes = walk (pairs, [], [], [])
        in
          case nodes of
            [] => Draw.Empty
          | [one] => one
          | many => Draw.Group many
        end

      fun wrapOpacity (opOpt : real option, n : Draw.node) : Draw.node =
        case opOpt of
          NONE => n
        | SOME a =>
            let val a' = L.clamp01 a
            in if a' >= 0.9999 then n else Draw.Opacity (a', n) end

      fun barBaselineY () : real =
        if isLogScale yScale then yLo
        else if yLo <= 0.0 andalso yHi >= 0.0 then 0.0
        else if yLo > 0.0 then yLo
        else yHi

      fun renderLayer (idx : int, ({kind, style} : layer2d, prep : prepared2d)) : Draw.node =
        let
          val col = Option.getOpt (#color style, paletteColor (theme, idx))
          val fillCol = Option.getOpt (#fillColor style, col)
          val lw = Option.getOpt (#lineWidth style, themeLineW)
          val dash = #dash style
          val cmap = Option.getOpt (#colormap style, #colormap (#base theme))
          val seriesName = Option.getOpt (#label style, "series-" ^ Int.toString idx)

          val rawNode =
            case kind of
              KFun2d f =>
                let
                  val runs = PlotSample.sampleFun2d {
                    xScale = xScale, yScale = yScale,
                    xMin = xLo, xMax = xHi, yMin = yLo, yMax = yHi,
                    widthPt = plotW, heightPt = plotH, f = f
                  }
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                end
            | KFun2dRange ((a, b), f) =>
                let
                  val runs =
                    if not (Real.isFinite a) orelse not (Real.isFinite b) then []
                    else
                      let
                        val lo = Real.max (xLo, Real.min (a, b))
                        val hi = Real.min (xHi, Real.max (a, b))
                      in
                        if hi > lo then
                          PlotSample.sampleFun2d {
                            xScale = xScale, yScale = yScale,
                            xMin = lo, xMax = hi, yMin = yLo, yMax = yHi,
                            widthPt = plotW, heightPt = plotH, f = f
                          }
                        else []
                      end
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                end
            | KFunBand2d ((a, b), fLo, fHi) =>
                if not (Real.isFinite a) orelse not (Real.isFinite b) then Draw.Empty
                else
                  let
                    val lo = Real.min (a, b)
                    val hi = Real.max (a, b)
                    val n = 160
                    val pairs = List.tabulate (n + 1, fn i =>
                      let
                        val x = lerpSafe (lo, hi, Real.fromInt i / Real.fromInt n)
                        val yA = PlotSample.safeEval1 fLo x
                        val yB = PlotSample.safeEval1 fHi x
                      in
                        case (dataToScreenOpt (x, yB), dataToScreenOpt (x, yA)) of
                          (SOME pTop, SOME pBot) => SOME (pTop, pBot)
                        | _ => NONE
                      end)
                    val fillN = ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.28 fillCol))
                    fun edgeContours (pick : G2.point * G2.point -> G2.point) : G2.segment list list =
                      let
                        fun flush (cur, acc) =
                          if hasAtLeastTwo cur then P.polyline (Vector.fromList (List.rev cur)) @ acc else acc
                        fun walk ([], cur, acc) = flush (cur, acc)
                          | walk (NONE :: rest, cur, acc) = walk (rest, [], flush (cur, acc))
                          | walk (SOME pr :: rest, cur, acc) = walk (rest, pick pr :: cur, acc)
                      in walk (pairs, [], []) end
                    val topCs = edgeContours #1
                    val botCs = edgeContours #2
                    val lineTop =
                      if List.null topCs then Draw.Empty
                      else Draw.Stroke {contours = topCs, style = L.strokeStyle (lw * 0.85, dash), paint = Draw.Solid col}
                    val lineBot =
                      if List.null botCs then Draw.Empty
                      else Draw.Stroke {contours = botCs, style = L.strokeStyle (lw * 0.85, dash), paint = Draw.Solid col}
                  in
                    Draw.Group [fillN, lineTop, lineBot]
                  end
            | KParametric2d ((t0, t1), f) =>
                let
                  val runs = PlotSample.sampleParametric2d {
                    tMin = t0, tMax = t1, toScreen = dataToScreenOpt, heightPt = plotH, f = f
                  }
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                end
            | KPolar2d ((th0, th1), f) =>
                let
                  val runs = PlotSample.samplePolar2d {
                    thetaMin = th0, thetaMax = th1, toScreen = dataToScreenOpt, heightPt = plotH, f = f
                  }
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                end
            | KImplicit2d ({xRange, yRange, grid}, f) =>
                let
                  val g = PlotContour.evalGrid {xRange = xRange, yRange = yRange, grid = grid} f
                  val lines = PlotContour.contourLines (g, 0.0)
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (lines, col, lw, dash)}
                end
            | KInequality2d ({xRange, yRange, grid = (gx, gy)}, pred) =>
                let
                  val effGrid = (PlotContour.clampFilledGrid gx, PlotContour.clampFilledGrid gy)
                  val g = PlotContour.evalGrid {xRange = xRange, yRange = yRange, grid = effGrid}
                    (fn pt => if (pred pt handle _ => false) then 1.0 else ~1.0)
                  val polys = PlotContour.filledBandPolygons (g, 0.0, 2.0)
                  val fillContours = List.concat (List.map (fn pts =>
                    let val sPts = List.mapPartial dataToScreenOpt pts
                    in if hasAtLeastThree sPts then P.polygon (Vector.fromList sPts) else [] end) polys)
                  val edgeLines = PlotContour.contourLines (g, 0.0)
                in
                  Draw.Group [
                    if List.null fillContours then Draw.Empty
                    else Draw.Fill {
                      contours = fillContours, rule = Draw.NonZero,
                      paint = Draw.Solid (Color.withAlpha 0.32 fillCol)
                    },
                    polylineNodes (edgeLines, col, lw * 0.85, dash)
                  ]
                end
            | KContour2d ({xRange, yRange, grid = (gx, gy), levels, filled, showLabels}, f) =>
                let
                  val g =
                    case prep of
                      PrepContour gCached => gCached
                    | _ =>
                        let
                          val effGrid =
                            if filled then PlotContour.clampFilledContourGrid (gx, gy, levels)
                            else (PlotContour.clampGrid gx, PlotContour.clampGrid gy)
                        in
                          PlotContour.evalGrid {xRange = xRange, yRange = yRange, grid = effGrid} f
                        end
                  val nLvls = Int.max (2, Int.min (40, levels))
                in
                  if not (#hasFinite g) orelse #zMax g <= #zMin g then Draw.Empty
                  else
                    let
                      val zMin = #zMin g
                      val zMax = #zMax g
                      val zScaleAbs = Real.max (Real.abs zMin, Real.abs zMax)
                      val cs = VizScale.Sequential cmap
                      val bandNodes =
                        if not filled then []
                        else
                          List.tabulate (nLvls, fn k =>
                            let
                              val lo = lerpSafe (zMin, zMax, Real.fromInt k / Real.fromInt nLvls)
                              val hi = lerpSafe (zMin, zMax, Real.fromInt (k + 1) / Real.fromInt nLvls)
                              val mid = midpointSafe (lo, hi)
                              val bandCol = VizScale.sampleColor (cs, (zMin, zMax)) mid
                              val polys = PlotContour.filledBandPolygons (g, lo, hi)
                              val contours = List.concat (List.map (fn pts =>
                                let val sPts = List.mapPartial dataToScreenOpt pts
                                in if hasAtLeastThree sPts then P.polygon (Vector.fromList sPts) else [] end) polys)
                            in
                              if List.null contours then Draw.Empty
                              else Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid bandCol}
                            end)

                      val placedLabelsR = ref ([] : G2.point list)
                      val lineAndLabelNodes =
                        List.tabulate (nLvls - 1, fn k =>
                          let
                            val rawLvl = lerpSafe (zMin, zMax, Real.fromInt (k + 1) / Real.fromInt nLvls)
                            val lvl = if Real.abs rawLvl <= 1.0e~12 * zScaleAbs then 0.0 else rawLvl
                            val lineCol =
                              if filled then Color.withAlpha 0.55 (Color.bestTextColor (VizScale.sampleColor (cs, (zMin, zMax)) lvl))
                              else VizScale.sampleColor (cs, (zMin, zMax)) lvl
                            val lines = PlotContour.contourLines (g, lvl)
                            val lblStr = fmtCompact lvl
                            val lblPara = L.layoutText (book, theme, tickSizePt * 0.9, NONE, FontLayout.AlignCenter, lblStr)
                            val lblW = #widthPt lblPara
                            val labelPlacedForLevelR = ref false
                            val parts = List.map (fn pts =>
                              let val sPts = List.mapPartial dataToScreenOpt pts
                              in
                                if not (hasAtLeastTwo sPts) then Draw.Empty
                                else if showLabels andalso not (!labelPlacedForLevelR) then
                                  let
                                    val (pieces, lblOpt) = PlotContour.placeInlineLabel {
                                      polylinePt = sPts,
                                      text = lblStr,
                                      labelWidthPt = lblW,
                                      existingLabels = !placedLabelsR
                                    }
                                    val strokeContours = List.concat (List.map (fn seg => P.polyline (Vector.fromList seg)) pieces)
                                    val strokeN =
                                      if List.null strokeContours then Draw.Empty
                                      else Draw.Stroke {contours = strokeContours, style = L.strokeStyle (Real.max (0.65, lw * 0.7), dash), paint = Draw.Solid lineCol}
                                    val lblN =
                                      case lblOpt of
                                        NONE => Draw.Empty
                                      | SOME il => (
                                          labelPlacedForLevelR := true;
                                          placedLabelsR := G2.pt (#xPt il, #yPt il) :: !placedLabelsR;
                                          L.rotatedCenteredText (book, theme, tickSizePt * 0.9,
                                            #xPt il, #yPt il, #angleDeg il,
                                            if filled then #foreground (#base theme) else lineCol, #text il)
                                        )
                                  in
                                    Draw.Group [strokeN, lblN]
                                  end
                                else
                                  Draw.Stroke {
                                    contours = P.polyline (Vector.fromList sPts),
                                    style = L.strokeStyle (Real.max (0.65, lw * 0.7), dash),
                                    paint = Draw.Solid lineCol
                                  }
                              end) lines
                          in
                            Draw.Group parts
                          end)
                    in
                      Draw.Group (bandNodes @ lineAndLabelNodes)
                    end
                end
            | KQuiver2d ({xRange = (xA, xB), yRange = (yA, yB), grid = (nx0, ny0)}, vf) =>
                if not (Real.isFinite xA) orelse not (Real.isFinite xB)
                   orelse not (Real.isFinite yA) orelse not (Real.isFinite yB) then Draw.Empty
                else
                  let
                    val (x0, x1) = if xA <= xB then (xA, xB) else (xB, xA)
                    val (y0, y1) = if yA <= yB then (yA, yB) else (yB, yA)
                    val nx = Int.max (2, Int.min (64, nx0))
                    val ny = Int.max (2, Int.min (64, ny0))
                    val dxHint =
                      let val d = x1 - x0
                      in if Real.isFinite d then d / Real.fromInt (nx - 1) else x1 / Real.fromInt (nx - 1) - x0 / Real.fromInt (nx - 1) end
                    val dyHint =
                      let val d = y1 - y0
                      in if Real.isFinite d then d / Real.fromInt (ny - 1) else y1 / Real.fromInt (ny - 1) - y0 / Real.fromInt (ny - 1) end
                    val cellPt = Real.min (plotW / Real.fromInt nx, plotH / Real.fromInt ny) * 0.80
                    val rawSamples = ref ([] : (G2.point * real * real * real * real) list)
                    val maxVR = ref 0.0
                    fun scanY j =
                      if j >= ny then ()
                      else
                        let val y = PlotContour.gridCoord (y0, y1, ny - 1, j)
                            fun scanX i =
                              if i >= nx then ()
                              else
                                let
                                  val x = PlotContour.gridCoord (x0, x1, nx - 1, i)
                                  val (vx, vy) = vf (x, y) handle _ => (nan, nan)
                                in
                                  if Real.isFinite vx andalso Real.isFinite vy then
                                    let val mv = Real.max (Real.abs vx, Real.abs vy)
                                    in
                                      if mv > 0.0 then
                                        case (dataToScreenOpt (x, y), screenDerivX (x, dxHint), screenDerivY (y, dyHint)) of
                                          (SOME p0, SOME jx, SOME jy) => (
                                            rawSamples := (p0, jx, jy, vx, vy) :: !rawSamples;
                                            if mv > !maxVR then maxVR := mv else ()
                                          )
                                        | _ => ()
                                      else ()
                                    end
                                  else ();
                                  scanX (i + 1)
                                end
                        in scanX 0; scanY (j + 1) end
                    val () = scanY 0
                    val maxV = !maxVR
                  in
                    if maxV <= 0.0 then Draw.Empty
                    else
                      let
                        val scaled = List.mapPartial (fn (p0, jx, jy, vx, vy) =>
                          let
                            val sdx = jx * (vx / maxV)
                            val sdy = jy * (vy / maxV)
                            val mag = hypot2 (sdx, sdy)
                          in
                            if Real.isFinite mag andalso mag > 0.0 then SOME (p0, sdx, sdy, mag)
                            else NONE
                          end) (!rawSamples)
                        val maxMag = List.foldl (fn ((_, _, _, m), mx) => Real.max (m, mx)) 0.0 scaled
                        val scale = if maxMag > 0.0 then cellPt / maxMag else 0.0
                        val arrows = List.map (fn (p0, sdx, sdy, _) =>
                          let val p1 = G2.pt (#x p0 + sdx * scale, #y p0 + sdy * scale)
                          in L.arrowNode (p0, p1, col, Real.max (0.8, lw * 0.7), Real.min (5.0, cellPt * 0.35)) end) scaled
                      in
                        Draw.Group arrows
                      end
                  end
            | KStream2d (cfg, vf) =>
                let
                  val streams = PlotContour.jobardLeferStreamlines cfg vf
                  val nodes = List.map (fn st =>
                    let
                      val lineN = polylineNodes ([#points st], col, Real.max (0.9, lw * 0.8), dash)
                      val arrNs = List.map (fn ((ax, ay), (adx, ady)) =>
                        case (dataToScreenOpt (ax - adx, ay - ady), dataToScreenOpt (ax, ay)) of
                          (SOME p0, SOME p1) =>
                            L.arrowheadAt (p1, #x p1 - #x p0, #y p1 - #y p0, col, 5.2)
                        | _ => Draw.Empty) (#arrows st)
                    in
                      Draw.Group (lineN :: arrNs)
                    end) streams
                in
                  Draw.Group nodes
                end
            | KOdeDir2d ({xRange = (xA, xB), yRange = (yA, yB), grid = (nx0, ny0)}, slopeFn) =>
                if not (Real.isFinite xA) orelse not (Real.isFinite xB)
                   orelse not (Real.isFinite yA) orelse not (Real.isFinite yB) then Draw.Empty
                else
                  let
                    val (x0, x1) = if xA <= xB then (xA, xB) else (xB, xA)
                    val (y0, y1) = if yA <= yB then (yA, yB) else (yB, yA)
                    val nx = Int.max (2, Int.min (48, nx0))
                    val ny = Int.max (2, Int.min (48, ny0))
                    val dxHint =
                      let val d = x1 - x0
                      in if Real.isFinite d then d / Real.fromInt (nx - 1) else x1 / Real.fromInt (nx - 1) - x0 / Real.fromInt (nx - 1) end
                    val dyHint =
                      let val d = y1 - y0
                      in if Real.isFinite d then d / Real.fromInt (ny - 1) else y1 / Real.fromInt (ny - 1) - y0 / Real.fromInt (ny - 1) end
                    val halfLen = Real.min (plotW / Real.fromInt nx, plotH / Real.fromInt ny) * 0.34
                    val segs = ref ([] : G2.segment list list)
                    fun scanY j =
                      if j >= ny then ()
                      else
                        let val y = PlotContour.gridCoord (y0, y1, ny - 1, j)
                            fun scanX i =
                              if i >= nx then ()
                              else
                                let
                                  val x = PlotContour.gridCoord (x0, x1, nx - 1, i)
                                  val sl = slopeFn (x, y) handle _ => nan
                                in
                                  if Real.isFinite sl then
                                    case (dataToScreenOpt (x, y), screenDerivX (x, dxHint), screenDerivY (y, dyHint)) of
                                      (SOME p0, SOME jx, SOME jy) =>
                                        let
                                          val asl = Real.abs sl
                                          val (vx, vy) =
                                            if asl > 1.0 then (1.0 / asl, Real.copySign (1.0, sl))
                                            else (1.0, sl)
                                          val sdx = jx * vx
                                          val sdy = jy * vy
                                          val len = hypot2 (sdx, sdy)
                                        in
                                          if Real.isFinite len andalso len > 0.0 then
                                            let
                                              val ux = (sdx / len) * halfLen
                                              val uy = (sdy / len) * halfLen
                                            in
                                              segs := [G2.SegLine (G2.pt (#x p0 - ux, #y p0 - uy), G2.pt (#x p0 + ux, #y p0 + uy))] :: !segs
                                            end
                                          else ()
                                        end
                                    | _ => ()
                                  else ();
                                  scanX (i + 1)
                                end
                        in scanX 0; scanY (j + 1) end
                    val () = scanY 0
                  in
                    Draw.Stroke {contours = !segs, style = L.strokeStyle (Real.max (0.75, lw * 0.65), []), paint = Draw.Solid col}
                  end
            | KOdePhase2d (cfg, rhs2) =>
                let
                  val trajs = PlotContour.odePhaseTrajectories cfg rhs2
                  val nodes = List.map (fn st =>
                    let
                      val lineN = polylineNodes ([#points st], col, lw, dash)
                      val arrNs = List.map (fn ((ax, ay), (adx, ady)) =>
                        case (dataToScreenOpt (ax - adx, ay - ady), dataToScreenOpt (ax, ay)) of
                          (SOME p0, SOME p1) => L.arrowheadAt (p1, #x p1 - #x p0, #y p1 - #y p0, col, 5.5)
                        | _ => Draw.Empty) (#arrows st)
                      val initDot =
                        case #points st of
                          (ix, iy) :: _ =>
                            (case dataToScreenOpt (ix, iy) of
                               SOME sp => L.markerNode (0, sp, 2.5, col, #panelBackground theme, 0.5)
                             | NONE => Draw.Empty)
                        | [] => Draw.Empty
                    in
                      Draw.Group (lineN :: initDot :: arrNs)
                    end) trajs
                in
                  Draw.Group nodes
                end
            | KComplexDomain (cfg, f) =>
                let
                  val (re0, re1) = #reRange cfg
                  val (im0, im1) = #imRange cfg
                in
                  case (dataToScreenOpt (re0, im1), dataToScreenOpt (re1, im0)) of
                    (SOME tl, SOME br) =>
                      let
                        (* Match raster left-to-right and top-to-bottom coordinates to screen orientation *)
                        val (reLeft, reRight) = if #x tl <= #x br then (re0, re1) else (re1, re0)
                        val (imTop, imBot) = if #y tl <= #y br then (im1, im0) else (im0, im1)
                        val img = PlotContour.renderComplexDomainImage {
                          reRange = (reLeft, reRight),
                          imRange = (imBot, imTop),
                          grid = #grid cfg,
                          phaseContours = #phaseContours cfg,
                          modContours = #modContours cfg
                        } f
                      in
                        Draw.Raster {
                          image = img,
                          dest = {
                            minX = Real.min (#x tl, #x br),
                            minY = Real.min (#y tl, #y br),
                            maxX = Real.max (#x tl, #x br),
                            maxY = Real.max (#y tl, #y br)
                          },
                          bilinear = true
                        }
                      end
                  | _ => Draw.Empty
                end
            | KScatter pts =>
                let
                  val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 3.2))
                  val mkC = markerCode mk
                  val n = Vector.length pts
                  val tagEach = n <= maxTagsPerLayer
                  fun build (i, acc) =
                    if i >= n then List.rev acc
                    else
                      let val (x, y) = Vector.sub (pts, i)
                      in
                        case dataToScreenOpt (x, y) of
                          NONE => build (i + 1, acc)
                        | SOME sp =>
                            let
                              val mNode = L.markerNode (mkC, sp, rad, fillCol, #panelBackground theme, 0.6)
                              val item =
                                if tagEach then
                                  let val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = x, y = y})
                                  in Draw.Tagged {id = tid, role = "point2d", child = mNode} end
                                else mNode
                            in
                              build (i + 1, item :: acc)
                            end
                      end
                in
                  Draw.Group (build (0, []))
                end
            | KBubble pts =>
                let
                  val n = Vector.length pts
                  val maxS = Vector.foldl (fn ((_, _, s), m) =>
                    if Real.isFinite s andalso s > m then s else m) 0.0 pts
                  val tagEach = n <= maxTagsPerLayer
                  fun build (i, acc) =
                    if i >= n then List.rev acc
                    else
                      let val (x, y, s) = Vector.sub (pts, i)
                      in
                        if maxS <= 0.0 orelse not (Real.isFinite s) orelse s <= 0.0 then build (i + 1, acc)
                        else
                          case dataToScreenOpt (x, y) of
                            NONE => build (i + 1, acc)
                          | SOME sp =>
                              let
                                val r = 2.5 + 11.5 * Math.sqrt (L.clamp01 (s / maxS))
                                val mNode = L.markerNode (0, sp, r, Color.withAlpha 0.65 fillCol, col, 0.8)
                                val item =
                                  if tagEach then
                                    let val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = x, y = y})
                                    in Draw.Tagged {id = tid, role = "point2d", child = mNode} end
                                  else mNode
                              in build (i + 1, item :: acc) end
                      end
                in
                  Draw.Group (build (0, []))
                end
            | KLine pts =>
                let
                  val n = Vector.length pts
                  fun splitFinite (i, cur, acc) =
                    if i >= n then
                      let val acc' = if hasAtLeastTwo cur then List.rev cur :: acc else acc
                      in List.rev acc' end
                    else
                      let val (x, y) = Vector.sub (pts, i)
                      in
                        if validForScale (xScale, x) andalso validForScale (yScale, y) then
                          splitFinite (i + 1, (x, y) :: cur, acc)
                        else
                          let val acc' = if hasAtLeastTwo cur then List.rev cur :: acc else acc
                          in splitFinite (i + 1, [], acc') end
                      end
                  val runs = splitFinite (0, [], [])
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                  val lineN = Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                  val mkN =
                    case #marker style of
                      NONE => Draw.Empty
                    | SOME (MarkerNone, _) => Draw.Empty
                    | SOME (mk, rad) =>
                        let
                          val mc = markerCode mk
                          val dots = List.tabulate (n, fn i =>
                            case dataToScreenOpt (Vector.sub (pts, i)) of
                              SOME sp => L.markerNode (mc, sp, rad, fillCol, #panelBackground theme, 0.5)
                            | NONE => Draw.Empty)
                        in Draw.Group dots end
                in
                  Draw.Group [lineN, mkN]
                end
            | KStep pts =>
                let
                  val n = Vector.length pts
                  fun flushRun (curRev, acc) =
                    let
                      val run = List.rev curRev
                    in
                      if not (hasAtLeastTwo run) then acc
                      else
                        let
                          fun stepify ([], out) = List.rev out
                            | stepify ([p], out) = List.rev (p :: out)
                            | stepify ((p as (_, py)) :: (rest as ((cx, _) :: _)), out) =
                                stepify (rest, (cx, py) :: p :: out)
                        in
                          stepify (run, []) :: acc
                        end
                    end
                  fun splitFinite (i, cur, acc) =
                    if i >= n then List.rev (flushRun (cur, acc))
                    else
                      let val (x, y) = Vector.sub (pts, i)
                      in
                        if validForScale (xScale, x) andalso validForScale (yScale, y) then
                          splitFinite (i + 1, (x, y) :: cur, acc)
                        else
                          splitFinite (i + 1, [], flushRun (cur, acc))
                      end
                  val runs = splitFinite (0, [], [])
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                end
            | KRibbon rows =>
                let
                  val n = Vector.length rows
                  val pairs = List.tabulate (n, fn i =>
                    let val r = Vector.sub (rows, i)
                    in
                      case (dataToScreenOpt (#x r, #yHi r), dataToScreenOpt (#x r, #yLo r)) of
                        (SOME pH, SOME pL) => SOME (pH, pL)
                      | _ => NONE
                    end)
                in
                  ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.30 fillCol))
                end
            | KErrorBars rows =>
                let
                  val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 3.0))
                  val mc = markerCode mk
                  val n = Vector.length rows
                  val tagEach = n <= maxTagsPerLayer
                  val capHalf = 3.5
                  fun build (i, acc) =
                    if i >= n then List.rev acc
                    else
                      let val r = Vector.sub (rows, i)
                      in
                        case (dataToScreenOpt (#x r, #y r), dataToScreenOpt (#x r, #yLo r), dataToScreenOpt (#x r, #yHi r)) of
                          (SOME pC, SOME pLo, SOME pHi) =>
                            let
                              val stem = L.lineSegNode (pLo, pHi, col, lw * 0.85, dash)
                              val capLo = L.lineSegNode (G2.pt (#x pLo - capHalf, #y pLo), G2.pt (#x pLo + capHalf, #y pLo), col, lw * 0.85, [])
                              val capHi = L.lineSegNode (G2.pt (#x pHi - capHalf, #y pHi), G2.pt (#x pHi + capHalf, #y pHi), col, lw * 0.85, [])
                              val dot = L.markerNode (mc, pC, rad, fillCol, #panelBackground theme, 0.5)
                              val grp = Draw.Group [stem, capLo, capHi, dot]
                              val item =
                                if tagEach then
                                  let val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = #x r, y = #y r})
                                  in Draw.Tagged {id = tid, role = "point2d", child = grp} end
                                else grp
                            in build (i + 1, item :: acc) end
                        | _ => build (i + 1, acc)
                      end
                in
                  Draw.Group (build (0, []))
                end
            | KHLine y =>
                (case (dataToScreenOpt (xLo, y), dataToScreenOpt (xHi, y)) of
                   (SOME p0, SOME p1) => L.lineSegNode (p0, p1, col, lw, if List.null dash then [4.0, 3.0] else dash)
                 | _ => Draw.Empty)
            | KVLine x =>
                (case (dataToScreenOpt (x, yLo), dataToScreenOpt (x, yHi)) of
                   (SOME p0, SOME p1) => L.lineSegNode (p0, p1, col, lw, if List.null dash then [4.0, 3.0] else dash)
                 | _ => Draw.Empty)
            | KAbLine {intercept, slope} =>
                if Real.isFinite intercept andalso Real.isFinite slope then
                  if isLinearScale xScale andalso isLinearScale yScale then
                    let
                      val y0 = intercept + slope * xLo
                      val y1 = intercept + slope * xHi
                    in
                      case (dataToScreenOpt (xLo, y0), dataToScreenOpt (xHi, y1)) of
                        (SOME p0, SOME p1) => L.lineSegNode (p0, p1, col, lw, dash)
                      | _ =>
                          let
                            val runs = PlotSample.sampleFun2d {
                              xScale = xScale, yScale = yScale,
                              xMin = xLo, xMax = xHi, yMin = yLo, yMax = yHi,
                              widthPt = plotW, heightPt = plotH,
                              f = fn x => intercept + slope * x
                            }
                          in polylineNodes (runs, col, lw, dash) end
                    end
                  else
                    let
                      val runs = PlotSample.sampleFun2d {
                        xScale = xScale, yScale = yScale,
                        xMin = xLo, xMax = xHi, yMin = yLo, yMax = yHi,
                        widthPt = plotW, heightPt = plotH,
                        f = fn x => intercept + slope * x
                      }
                    in polylineNodes (runs, col, lw, dash) end
                else Draw.Empty
            | KTextAnnot {x, y, text} =>
                (case dataToScreenOpt (x, y) of
                   SOME sp =>
                     let
                       val para = L.layoutText (book, theme, axisSizePt, NONE, FontLayout.AlignLeft, text)
                       val txtCol = Option.getOpt (#color style, #foreground (#base theme))
                     in
                       L.textNode (G2.pt (#x sp, #y sp - #heightPt para * 0.5), para, txtCol)
                     end
                 | NONE => Draw.Empty)
            | KHistogram ({bins, density}, xs) =>
                let
                  val hOpt =
                    case prep of
                      PrepHist h => h
                    | _ => safeHistogram (bins, xs)
                in
                  case hOpt of
                    NONE => Draw.Empty
                  | SOME h =>
                      let
                        val es = #edges h
                        val nBins = Vector.length (#counts h)
                        val tagEach = nBins <= maxTagsPerLayer
                        val base = barBaselineY ()
                        val barNodes = List.tabulate (nBins, fn i =>
                          let
                            val e0 = Vector.sub (es, i)
                            val e1 = Vector.sub (es, i + 1)
                            val v = if density then Vector.sub (#densities h, i) else Real.fromInt (Vector.sub (#counts h, i))
                          in
                            if isLogScale yScale andalso v <= base then Draw.Empty
                            else
                              case (dataToScreenOpt (e0, v), dataToScreenOpt (e1, base)) of
                                (SOME pTL, SOME pBR) =>
                                  let
                                    val bx : G2.box = {
                                      minX = Real.min (#x pTL, #x pBR),
                                      maxX = Real.max (#x pTL, #x pBR),
                                      minY = Real.min (#y pTL, #y pBR),
                                      maxY = Real.max (#y pTL, #y pBR)
                                    }
                                    val rectN = Draw.FillAndStroke {
                                      contours = P.rect bx,
                                      rule = Draw.NonZero,
                                      fill = Draw.Solid (Color.withAlpha 0.72 fillCol),
                                      style = L.strokeStyle (0.65, []),
                                      stroke = Draw.Solid (#panelBackground theme)
                                    }
                                  in
                                    if tagEach then
                                      let
                                        val cat = fmtCompact e0 ^ ".." ^ fmtCompact e1
                                        val tid = allocTag (HitBar {panelId = panelId, series = seriesName, category = cat, value = v})
                                      in Draw.Tagged {id = tid, role = "bar", child = rectN} end
                                    else rectN
                                  end
                              | _ => Draw.Empty
                          end)
                      in
                        Draw.Group barNodes
                      end
                end
            | KFreqPoly ({bins, density}, xs) =>
                let
                  val hOpt =
                    case prep of
                      PrepHist h => h
                    | _ => safeHistogram (bins, xs)
                in
                  case hOpt of
                    NONE => Draw.Empty
                  | SOME h =>
                      let
                        val es = #edges h
                        val nBins = Vector.length (#counts h)
                        val pts = List.tabulate (nBins, fn i =>
                          let
                            val mid = midpointSafe (Vector.sub (es, i), Vector.sub (es, i + 1))
                            val v = if density then Vector.sub (#densities h, i) else Real.fromInt (Vector.sub (#counts h, i))
                          in (mid, v) end)
                        val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                      in
                        Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([pts], col, lw, dash)}
                      end
                end
            | KKde ({bandwidth, filled}, xs) =>
                let
                  val kOpt =
                    case prep of
                      PrepKde1 k => k
                    | _ => safeKde1d (bandwidth, 192, NONE, xs)
                in
                  case kOpt of
                    NONE => Draw.Empty
                  | SOME k =>
                      let
                        val n = Vector.length (#xs k)
                        val pts = List.tabulate (n, fn i => (Vector.sub (#xs k, i), Vector.sub (#densities k, i)))
                        val lineN = polylineNodes ([pts], col, lw, dash)
                        val fillN =
                          if not filled orelse n < 2 then Draw.Empty
                          else
                            let
                              val base = barBaselineY ()
                              val xFirst = Vector.sub (#xs k, 0)
                              val xLast = Vector.sub (#xs k, n - 1)
                              val sPts = List.mapPartial dataToScreenOpt ((xFirst, base) :: pts @ [(xLast, base)])
                            in
                              if hasAtLeastThree sPts then
                                Draw.Fill {
                                  contours = P.polygon (Vector.fromList sPts),
                                  rule = Draw.NonZero,
                                  paint = Draw.Solid (Color.withAlpha 0.28 fillCol)
                                }
                              else Draw.Empty
                            end
                        val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                      in
                        Draw.Tagged {id = tid, role = "curve2d", child = Draw.Group [fillN, lineN]}
                      end
                end
            | KKde2dContour ({grid = (gx, gy), levels, filled}, (xs, ys)) =>
                let
                  val k2Opt =
                    case prep of
                      PrepKde2 k2 => k2
                    | _ =>
                        let val (cx, cy) = finiteXYPair (xs, ys)
                        in
                          if Vector.length cx < 2 then NONE
                          else
                            (SOME (Stats.kde2d {
                              gridX = Int.max (8, Int.min (128, gx)),
                              gridY = Int.max (8, Int.min (128, gy)),
                              xRange = NONE, yRange = NONE
                            } (cx, cy)) handle _ => NONE)
                        end
                in
                  case k2Opt of
                    NONE => Draw.Empty
                  | SOME k2 =>
                      let
                        val nX = Vector.length (#xs k2)
                        val nY = Vector.length (#ys k2)
                        val zMax = Vector.foldl Real.max 0.0 (#z k2)
                      in
                        if zMax <= 0.0 then Draw.Empty
                        else
                          let
                            val g : PlotContour.grid2d = {
                              nx = nX - 1, ny = nY - 1,
                              x0 = Vector.sub (#xs k2, 0), x1 = Vector.sub (#xs k2, nX - 1),
                              y0 = Vector.sub (#ys k2, 0), y1 = Vector.sub (#ys k2, nY - 1),
                              values = #z k2,
                              zMin = 0.0, zMax = zMax, hasFinite = true
                            }
                            val nLvls = Int.max (2, Int.min (24, levels))
                            val cs = VizScale.Sequential cmap
                            val bandNs =
                              if not filled then []
                              else List.tabulate (nLvls, fn k =>
                                let
                                  val lo = lerpSafe (0.0, zMax, Real.fromInt k / Real.fromInt nLvls)
                                  val hi = lerpSafe (0.0, zMax, Real.fromInt (k + 1) / Real.fromInt nLvls)
                                  val bCol = VizScale.sampleColor (cs, (0.0, zMax)) (midpointSafe (lo, hi))
                                  val polys = PlotContour.filledBandPolygons (g, lo, hi)
                                  val contours = List.concat (List.map (fn pts =>
                                    let val sPts = List.mapPartial dataToScreenOpt pts
                                    in if hasAtLeastThree sPts then P.polygon (Vector.fromList sPts) else [] end) polys)
                                in
                                  if List.null contours then Draw.Empty
                                  else Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid bCol}
                                end)
                            val lineNs = List.tabulate (nLvls - 1, fn k =>
                              let
                                val lvl = lerpSafe (0.0, zMax, Real.fromInt (k + 1) / Real.fromInt nLvls)
                                val lCol = VizScale.sampleColor (cs, (0.0, zMax)) lvl
                              in
                                polylineNodes (PlotContour.contourLines (g, lvl), lCol, Real.max (0.7, lw * 0.7), dash)
                              end)
                          in
                            Draw.Group (bandNs @ lineNs)
                          end
                      end
                end
            | KHexbin ({bins}, pts) =>
                let
                  val hb =
                    case prep of
                      PrepHex h => h
                    | _ => computeHexbins (bins, pts)
                  val cs = VizScale.Sequential cmap
                  val maxC = Real.fromInt (#maxCount hb)
                  val hexNodes = List.map (fn cell =>
                    let
                      val hCol = VizScale.sampleColor (cs, (0.0, maxC)) (Real.fromInt (#count cell))
                      val verts = List.mapPartial (fn k =>
                        let
                          val ang = Math.pi / 6.0 + Real.fromInt k * Math.pi / 3.0
                          val vx = #cx cell + #rx hb * Math.cos ang
                          val vy = #cy cell + #ry hb * Math.sin ang
                        in dataToScreenOpt (vx, vy) end) [0, 1, 2, 3, 4, 5]
                    in
                      if List.length verts = 6 then
                        Draw.FillAndStroke {
                          contours = P.polygon (Vector.fromList verts),
                          rule = Draw.NonZero,
                          fill = Draw.Solid hCol,
                          style = L.strokeStyle (0.35, []),
                          stroke = Draw.Solid (Color.withAlpha 0.35 (#panelBackground theme))
                        }
                      else Draw.Empty
                    end) (#cells hb)
                in
                  Draw.Group hexNodes
                end
            | KBoxplot ({notched}, groups) =>
                let
                  val gs = takeList (maxCategories, groups)
                  val halfW = 0.28
                  val capW = 0.14
                  val fg = #foreground (#base theme)
                  val nodes = mapi (fn (i, (catName, xs)) =>
                    let
                      val gCol = Option.getOpt (#fillColor style, paletteColor (theme, i))
                      val cx = Real.fromInt i
                    in
                      case safeBoxplot xs of
                        NONE => Draw.Empty
                      | SOME bp =>
                          let
                            val tid = allocTag (HitBoxplot {panelId = panelId, category = catName, stats = bp})
                            val useNotch = notched andalso #notchHi bp > #notchLo bp
                            val boxPts =
                              if useNotch then
                                let
                                  val nLo = Real.max (#q25 bp, Real.min (#median bp, #notchLo bp))
                                  val nHi = Real.min (#q75 bp, Real.max (#median bp, #notchHi bp))
                                  val pinch = halfW * 0.55
                                in
                                  [(cx - halfW, #q25 bp), (cx + halfW, #q25 bp),
                                   (cx + halfW, nLo), (cx + pinch, #median bp), (cx + halfW, nHi),
                                   (cx + halfW, #q75 bp), (cx - halfW, #q75 bp),
                                   (cx - halfW, nHi), (cx - pinch, #median bp), (cx - halfW, nLo)]
                                end
                              else
                                [(cx - halfW, #q25 bp), (cx + halfW, #q25 bp),
                                 (cx + halfW, #q75 bp), (cx - halfW, #q75 bp)]
                            val sBox = List.mapPartial dataToScreenOpt boxPts
                            val boxN =
                              if List.length sBox >= 4 then
                                Draw.FillAndStroke {
                                  contours = P.polygon (Vector.fromList sBox),
                                  rule = Draw.NonZero,
                                  fill = Draw.Solid (Color.withAlpha 0.72 gCol),
                                  style = L.strokeStyle (1.0, []),
                                  stroke = Draw.Solid fg
                                }
                              else Draw.Empty
                            fun segD (x0, y0, x1, y1, w) =
                              case (dataToScreenOpt (x0, y0), dataToScreenOpt (x1, y1)) of
                                (SOME a, SOME b) => L.lineSegNode (a, b, fg, w, [])
                              | _ => Draw.Empty
                            val medW = if useNotch then halfW * 0.55 else halfW
                            val medLine = segD (cx - medW, #median bp, cx + medW, #median bp, 2.0)
                            val wLo = segD (cx, #loWhisker bp, cx, #q25 bp, 1.0)
                            val wHi = segD (cx, #q75 bp, cx, #hiWhisker bp, 1.0)
                            val cLo = segD (cx - capW, #loWhisker bp, cx + capW, #loWhisker bp, 1.0)
                            val cHi = segD (cx - capW, #hiWhisker bp, cx + capW, #hiWhisker bp, 1.0)
                            val outNs = Vector.foldr (fn (ov, acc) =>
                              case dataToScreenOpt (cx, ov) of
                                SOME sp => L.markerNode (0, sp, 2.3, #panelBackground theme, fg, 0.9) :: acc
                              | NONE => acc) [] (#outliers bp)
                          in
                            Draw.Tagged {
                              id = tid, role = "boxplot",
                              child = Draw.Group ([wLo, wHi, cLo, cHi, boxN, medLine] @ outNs)
                            }
                          end
                    end) gs
                in
                  Draw.Group nodes
                end
            | KViolin ({showBoxplot}, groups) =>
                let
                  val gs = takeList (maxCategories, groups)
                  val fg = #foreground (#base theme)
                  val restrictNonNeg = isLogScale yScale orelse isSqrtScale yScale
                  val nodes = mapi (fn (i, (_, xs)) =>
                    let
                      val gCol = Option.getOpt (#fillColor style, paletteColor (theme, i))
                      val cx = Real.fromInt i
                      val innerBp =
                        if not showBoxplot then Draw.Empty
                        else
                          case safeBoxplot xs of
                            NONE => Draw.Empty
                          | SOME bp =>
                              let
                                val wLine =
                                  case (dataToScreenOpt (cx, #loWhisker bp), dataToScreenOpt (cx, #hiWhisker bp)) of
                                    (SOME a, SOME b) => L.lineSegNode (a, b, fg, 1.0, [])
                                  | _ => Draw.Empty
                                val qBox =
                                  case (dataToScreenOpt (cx - 0.06, #q75 bp), dataToScreenOpt (cx + 0.06, #q25 bp)) of
                                    (SOME a, SOME b) =>
                                      Draw.Fill {
                                        contours = P.rect {
                                          minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                          minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                                        },
                                        rule = Draw.NonZero, paint = Draw.Solid fg
                                      }
                                  | _ => Draw.Empty
                                val medDot =
                                  case dataToScreenOpt (cx, #median bp) of
                                    SOME sp => L.markerNode (0, sp, 2.2, #panelBackground theme, fg, 0.5)
                                  | NONE => Draw.Empty
                              in Draw.Group [wLine, qBox, medDot] end
                      val kdeRangeOpt =
                        if not restrictNonNeg then NONE
                        else
                          let val clean = finiteReals xs
                          in
                            if Vector.length clean < 2 then NONE
                            else
                              let
                                val x0 = Vector.sub (clean, 0)
                                val (loD, hiD) = Vector.foldl (fn (v, (a, b)) => (Real.min (a, v), Real.max (b, v))) (x0, x0) clean
                                val loClip =
                                  if isLogScale yScale then Real.max (Real.min (yLo, loD), Real.minNormalPos)
                                  else Real.max (0.0, loD)
                              in
                                if hiD > loClip then SOME (loClip, hiD) else NONE
                              end
                          end
                      val bodyN =
                        case safeKde1d (Stats.Silverman, 80, kdeRangeOpt, xs) of
                          NONE => Draw.Empty
                        | SOME k =>
                            let
                              val n = Vector.length (#xs k)
                              val maxD = Vector.foldl Real.max 1.0e~12 (#densities k)
                              val maxHalf = 0.38
                              val rightPts = List.tabulate (n, fn j =>
                                (cx + (Vector.sub (#densities k, j) / maxD) * maxHalf, Vector.sub (#xs k, j)))
                              val leftPts = List.rev (List.tabulate (n, fn j =>
                                (cx - (Vector.sub (#densities k, j) / maxD) * maxHalf, Vector.sub (#xs k, j))))
                              val sPoly = List.mapPartial dataToScreenOpt (rightPts @ leftPts)
                            in
                              if List.length sPoly >= 4 then
                                Draw.FillAndStroke {
                                  contours = P.polygon (Vector.fromList sPoly),
                                  rule = Draw.NonZero,
                                  fill = Draw.Solid (Color.withAlpha 0.65 gCol),
                                  style = L.strokeStyle (0.9, []),
                                  stroke = Draw.Solid fg
                                }
                              else Draw.Empty
                            end
                    in
                      Draw.Group [bodyN, innerBp]
                    end) gs
                in
                  Draw.Group nodes
                end
            | KRidgeline ({overlap}, groups) =>
                let
                  val gs = takeList (maxCategories, groups)
                  val ov = Real.max (0.0, Real.min (2.5, if Real.isFinite overlap then overlap else 0.5))
                  val fg = #foreground (#base theme)
                  (* Paint top-most ridge (highest index) first so lower ridges cleanly overlap *)
                  val indexedRev = List.rev (mapi (fn (i, g) => (i, g)) gs)
                  val nodes = List.map (fn (i, (_, xs)) =>
                    let
                      val gCol = Option.getOpt (#fillColor style, paletteColor (theme, i))
                      val baseY = Real.fromInt i
                    in
                      case safeKde1d (Stats.Silverman, 128, SOME (xLo, xHi), xs) of
                        NONE => Draw.Empty
                      | SOME kd =>
                          let
                            val n = Vector.length (#xs kd)
                            val maxD = Vector.foldl Real.max 1.0e~12 (#densities kd)
                            val scaleH = 0.85 + ov
                            val ridgePts = List.tabulate (n, fn j =>
                              (Vector.sub (#xs kd, j), baseY + (Vector.sub (#densities kd, j) / maxD) * scaleH))
                            val polyPts = (xLo, baseY) :: ridgePts @ [(xHi, baseY)]
                            val sPoly = List.mapPartial dataToScreenOpt polyPts
                            val sLine = List.mapPartial dataToScreenOpt ridgePts
                          in
                            Draw.Group [
                              if hasAtLeastThree sPoly then
                                Draw.Fill {
                                  contours = P.polygon (Vector.fromList sPoly),
                                  rule = Draw.NonZero,
                                  paint = Draw.Solid (Color.withAlpha 0.82 gCol)
                                }
                              else Draw.Empty,
                              if hasAtLeastTwo sLine then
                                Draw.Stroke {
                                  contours = P.polyline (Vector.fromList sLine),
                                  style = L.strokeStyle (1.0, []),
                                  paint = Draw.Solid fg
                                }
                              else Draw.Empty
                            ]
                          end
                    end) indexedRev
                in
                  Draw.Group nodes
                end
            | KStripJitter ({seed}, groups) =>
                let
                  val gs = takeList (maxCategories, groups)
                  val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 2.6))
                  val mc = markerCode mk
                  val stR = ref (Random.fromSeed (Word64.+ (Word64.fromInt (Int.abs seed + 1), 0wx9e3779b97f4a7c15)))
                  val tagsLeftR = ref maxTagsPerLayer
                  val nodes = mapi (fn (gi, (gName, xs)) =>
                    let
                      val gCol = Option.getOpt (#color style, paletteColor (theme, gi))
                      val cx = Real.fromInt gi
                      val n = Vector.length xs
                      fun build (j, acc) =
                        if j >= n then List.rev acc
                        else
                          let
                            val y = Vector.sub (xs, j)
                            val (u, st') = Random.real (!stR)
                            val () = stR := st'
                            val x = cx + (u - 0.5) * 0.44
                          in
                            case dataToScreenOpt (x, y) of
                              NONE => build (j + 1, acc)
                            | SOME sp =>
                                let
                                  val mN = L.markerNode (mc, sp, rad, Color.withAlpha 0.78 gCol, #panelBackground theme, 0.4)
                                  val item =
                                    if !tagsLeftR > 0 then (
                                      tagsLeftR := !tagsLeftR - 1;
                                      let val tid = allocTag (HitPoint2d {panelId = panelId, series = gName, index = j, x = x, y = y})
                                      in Draw.Tagged {id = tid, role = "point2d", child = mN} end
                                    ) else mN
                                in build (j + 1, item :: acc) end
                          end
                    in Draw.Group (build (0, [])) end) gs
                in
                  Draw.Group nodes
                end
            | KBar items =>
                let
                  val its = takeList (maxCategories, items)
                  val base = barBaselineY ()
                  val halfW = 0.36
                  val nodes = mapi (fn (i, (cat, v)) =>
                    let
                      val bCol = Option.getOpt (#fillColor style, paletteColor (theme, i))
                      val cx = Real.fromInt i
                    in
                      if not (Real.isFinite v) then Draw.Empty
                      else
                        case (dataToScreenOpt (cx - halfW, v), dataToScreenOpt (cx + halfW, base)) of
                          (SOME a, SOME b) =>
                            let
                              val bx : G2.box = {
                                minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                              }
                              val tid = allocTag (HitBar {panelId = panelId, series = seriesName, category = cat, value = v})
                              val rN = Draw.FillAndStroke {
                                contours = P.rect bx, rule = Draw.NonZero,
                                fill = Draw.Solid (Color.withAlpha 0.85 bCol),
                                style = L.strokeStyle (0.6, []),
                                stroke = Draw.Solid (#foreground (#base theme))
                              }
                            in Draw.Tagged {id = tid, role = "bar", child = rN} end
                        | _ => Draw.Empty
                    end) its
                in
                  Draw.Group nodes
                end
            | KGroupedBar groups =>
                let
                  val gs = takeList (maxCategories, groups)
                  val base = barBaselineY ()
                  val rawNames = List.concat (List.map (fn (_, ps) => List.map #1 (takeList (maxSeriesPerGroup, ps))) gs)
                  val (sNames, sIdxMap) = uniqueStringsLimited (maxSeriesPerGroup, rawNames)
                  val nSeries = Int.max (1, List.length sNames)
                  val groupW = 0.76
                  val barW = groupW / Real.fromInt nSeries
                  val tagsLeftR = ref maxTagsPerLayer
                  val nodes = List.concat (mapi (fn (ci, (cat, pairs)) =>
                    let
                      val leftStart = Real.fromInt ci - 0.5 * groupW
                    in
                      List.map (fn (sn, v) =>
                        if not (Real.isFinite v) then Draw.Empty
                        else
                          case StringMap.find (sIdxMap, sn) of
                            NONE => Draw.Empty
                          | SOME si =>
                              let
                                val x0 = leftStart + Real.fromInt si * barW
                                val x1 = x0 + barW * 0.92
                                val sCol = paletteColor (theme, si)
                              in
                                case (dataToScreenOpt (x0, v), dataToScreenOpt (x1, base)) of
                                  (SOME a, SOME b) =>
                                    let
                                      val bx : G2.box = {
                                        minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                        minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                                      }
                                      val barN = Draw.FillAndStroke {
                                        contours = P.rect bx, rule = Draw.NonZero,
                                        fill = Draw.Solid (Color.withAlpha 0.85 sCol),
                                        style = L.strokeStyle (0.5, []),
                                        stroke = Draw.Solid (#panelBackground theme)
                                      }
                                    in
                                      if !tagsLeftR > 0 then (
                                        tagsLeftR := !tagsLeftR - 1;
                                        let val tid = allocTag (HitBar {panelId = panelId, series = sn, category = cat, value = v})
                                        in Draw.Tagged {id = tid, role = "bar", child = barN} end
                                      ) else barN
                                    end
                                | _ => Draw.Empty
                              end) (takeList (maxSeriesPerGroup, pairs))
                    end) gs)
                in
                  Draw.Group nodes
                end
            | KStackedBar groups =>
                let
                  val gs = takeList (maxCategories, groups)
                  val base = barBaselineY ()
                  val rawNames = List.concat (List.map (fn (_, ps) => List.map #1 (takeList (maxSeriesPerGroup, ps))) gs)
                  val (_, sIdxMap) = uniqueStringsLimited (maxSeriesPerGroup, rawNames)
                  val halfW = 0.36
                  val tagsLeftR = ref maxTagsPerLayer
                  val nodes = List.concat (mapi (fn (ci, (cat, pairs)) =>
                    let
                      val cx = Real.fromInt ci
                      val posTop = ref 0.0
                      val negBot = ref 0.0
                    in
                      List.map (fn (sn, v) =>
                        if not (Real.isFinite v) then Draw.Empty
                        else
                          case StringMap.find (sIdxMap, sn) of
                            NONE => Draw.Empty
                          | SOME si =>
                              let
                                val (y0Raw, y1) =
                                  if v >= 0.0 then
                                    let val a = !posTop; val b = a + v in posTop := b; (a, b) end
                                  else
                                    let val a = !negBot; val b = a + v in negBot := b; (b, a) end
                                val y0 = if isLogScale yScale andalso y0Raw <= 0.0 then base else y0Raw
                                val sCol = paletteColor (theme, si)
                              in
                                case (dataToScreenOpt (cx - halfW, y1), dataToScreenOpt (cx + halfW, y0)) of
                                  (SOME a, SOME b) =>
                                    let
                                      val bx : G2.box = {
                                        minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                        minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                                      }
                                      val barN = Draw.FillAndStroke {
                                        contours = P.rect bx, rule = Draw.NonZero,
                                        fill = Draw.Solid (Color.withAlpha 0.85 sCol),
                                        style = L.strokeStyle (0.5, []),
                                        stroke = Draw.Solid (#panelBackground theme)
                                      }
                                    in
                                      if !tagsLeftR > 0 then (
                                        tagsLeftR := !tagsLeftR - 1;
                                        let val tid = allocTag (HitBar {panelId = panelId, series = sn, category = cat, value = v})
                                        in Draw.Tagged {id = tid, role = "bar", child = barN} end
                                      ) else barN
                                    end
                                | _ => Draw.Empty
                              end) (takeList (maxSeriesPerGroup, pairs))
                    end) gs)
                in
                  Draw.Group nodes
                end
            | KEcdf ({showConfidence95}, xs) =>
                let val clean = finiteReals xs
                in
                  if Vector.length clean = 0 then Draw.Empty
                  else
                    (let
                       val ec = Stats.ecdf clean
                       val n = Vector.length (#xs ec)
                       val band = #dkwBand95 ec
                       fun stepPts (i, acc) =
                         if i >= n then List.rev acc
                         else
                           let
                             val x = Vector.sub (#xs ec, i)
                             val p = Vector.sub (#ps ec, i)
                             val prevP = if i = 0 then 0.0 else Vector.sub (#ps ec, i - 1)
                           in
                             stepPts (i + 1, (x, p) :: (x, prevP) :: acc)
                           end
                       val firstX = Vector.sub (#xs ec, 0)
                       val lastX = Vector.sub (#xs ec, n - 1)
                       val corePts = stepPts (0, [])
                       val withLeft = if xLo < firstX then (xLo, 0.0) :: corePts else corePts
                       val sPts = if xHi > lastX then withLeft @ [(xHi, 1.0)] else withLeft
                       val ribbonN =
                         if not showConfidence95 then Draw.Empty
                         else
                           let
                             val pairs = List.map (fn (x, p) =>
                               case (dataToScreenOpt (x, Real.min (1.0, p + band)),
                                     dataToScreenOpt (x, Real.max (0.0, p - band))) of
                                 (SOME pH, SOME pL) => SOME (pH, pL)
                               | _ => NONE) sPts
                           in
                             ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.22 fillCol))
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ribbonN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([sPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KQqNorm ({showEnvelope95}, xs) =>
                let
                  val qqOpt =
                    case prep of
                      PrepQqNorm q => q
                    | _ =>
                        let val clean = finiteReals xs
                        in
                          if Vector.length clean < 2 then NONE
                          else (SOME (Stats.qqNormal clean) handle _ => NONE)
                        end
                in
                  case qqOpt of
                    NONE => Draw.Empty
                  | SOME qq =>
                      let
                        val n = Vector.length (#theoretical qq)
                        val tagEach = n <= maxTagsPerLayer
                        val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 2.8))
                        val mc = markerCode mk
                        val envN =
                          if not showEnvelope95 then Draw.Empty
                          else
                            let
                              val pairs = List.tabulate (n, fn i =>
                                let val tx = Vector.sub (#theoretical qq, i)
                                in
                                  case (dataToScreenOpt (tx, Vector.sub (#ci95Hi qq, i)),
                                        dataToScreenOpt (tx, Vector.sub (#ci95Lo qq, i))) of
                                    (SOME pH, SOME pL) => SOME (pH, pL)
                                  | _ => NONE
                                end)
                            in
                              ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.20 fillCol))
                            end
                        val refLine =
                          let
                            val t0 = Vector.sub (#theoretical qq, 0)
                            val t1 = Vector.sub (#theoretical qq, n - 1)
                            val y0 = #intercept qq + #slope qq * t0
                            val y1 = #intercept qq + #slope qq * t1
                          in
                            case (dataToScreenOpt (t0, y0), dataToScreenOpt (t1, y1)) of
                              (SOME a, SOME b) => L.lineSegNode (a, b, Color.withAlpha 0.75 (#foreground (#base theme)), 1.0, [4.0, 3.0])
                            | _ => Draw.Empty
                          end
                        val dotNs = List.tabulate (n, fn i =>
                          let
                            val tx = Vector.sub (#theoretical qq, i)
                            val sy = Vector.sub (#sample qq, i)
                          in
                            case dataToScreenOpt (tx, sy) of
                              SOME sp =>
                                let val mNode = L.markerNode (mc, sp, rad, col, #panelBackground theme, 0.5)
                                in
                                  if tagEach then
                                    let val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = tx, y = sy})
                                    in Draw.Tagged {id = tid, role = "point2d", child = mNode} end
                                  else mNode
                                end
                            | NONE => Draw.Empty
                          end)
                      in
                        Draw.Group (envN :: refLine :: dotNs)
                      end
                end
            | KQqDist (d, xs) =>
                let
                  val qqOpt =
                    case prep of
                      PrepQqDist q => q
                    | _ =>
                        let val clean = finiteReals xs
                        in
                          if Vector.length clean < 2 then NONE
                          else (SOME (Stats.qqDist d clean) handle _ => NONE)
                        end
                in
                  case qqOpt of
                    NONE => Draw.Empty
                  | SOME qq =>
                      let
                        val n = Vector.length (#theoretical qq)
                        val tagEach = n <= maxTagsPerLayer
                        val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 2.8))
                        val mc = markerCode mk
                        val refLine =
                          let
                            val t0 = Vector.sub (#theoretical qq, 0)
                            val t1 = Vector.sub (#theoretical qq, n - 1)
                            val y0 = #intercept qq + #slope qq * t0
                            val y1 = #intercept qq + #slope qq * t1
                          in
                            case (dataToScreenOpt (t0, y0), dataToScreenOpt (t1, y1)) of
                              (SOME a, SOME b) => L.lineSegNode (a, b, Color.withAlpha 0.75 (#foreground (#base theme)), 1.0, [4.0, 3.0])
                            | _ => Draw.Empty
                          end
                        val dotNs = List.tabulate (n, fn i =>
                          let
                            val tx = Vector.sub (#theoretical qq, i)
                            val sy = Vector.sub (#sample qq, i)
                          in
                            case dataToScreenOpt (tx, sy) of
                              SOME sp =>
                                let val mNode = L.markerNode (mc, sp, rad, col, #panelBackground theme, 0.5)
                                in
                                  if tagEach then
                                    let val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = tx, y = sy})
                                    in Draw.Tagged {id = tid, role = "point2d", child = mNode} end
                                  else mNode
                                end
                            | NONE => Draw.Empty
                          end)
                      in
                        Draw.Group (refLine :: dotNs)
                      end
                end
            | KSmoothOls ({showCi95}, pts) =>
                let
                  val clean = finitePairs pts
                  val n = Vector.length clean
                in
                  if n < 3 then Draw.Empty
                  else
                    (let
                       val xs = Vector.map #1 clean
                       val ys = Vector.map #2 clean
                       val fit = Stats.ols (xs, ys)
                       val xA = Vector.foldl Real.min (Vector.sub (xs, 0)) xs
                       val xB = Vector.foldl Real.max (Vector.sub (xs, 0)) xs
                       val m = 96
                       val gridXs = List.tabulate (m + 1, fn i => lerpSafe (xA, xB, Real.fromInt i / Real.fromInt m))
                       val preds = List.map (fn x => (x, #predict fit x)) gridXs
                       val meanPts = List.map (fn (x, pr) => (x, #mean pr)) preds
                       val ciN =
                         if not showCi95 then Draw.Empty
                         else
                           let
                             val pairs = List.map (fn (x, pr) =>
                               case (dataToScreenOpt (x, #ci95Hi pr), dataToScreenOpt (x, #ci95Lo pr)) of
                                 (SOME pH, SOME pL) => SOME (pH, pL)
                               | _ => NONE) preds
                           in
                             ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.22 fillCol))
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ciN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([meanPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KSmoothPoly ({degree, showCi95}, pts) =>
                let
                  val clean = finitePairs pts
                  val n = Vector.length clean
                  val deg = Int.max (0, Int.min (12, degree))
                in
                  if n < deg + 2 then Draw.Empty
                  else
                    (let
                       val xs = Vector.map #1 clean
                       val ys = Vector.map #2 clean
                       val fit = Stats.polyFit deg (xs, ys)
                       val xA = Vector.foldl Real.min (Vector.sub (xs, 0)) xs
                       val xB = Vector.foldl Real.max (Vector.sub (xs, 0)) xs
                       val m = 96
                       val gridXs = List.tabulate (m + 1, fn i => lerpSafe (xA, xB, Real.fromInt i / Real.fromInt m))
                       val preds = List.map (fn x => (x, #predict fit x)) gridXs
                       val meanPts = List.map (fn (x, pr) => (x, #mean pr)) preds
                       val ciN =
                         if not showCi95 then Draw.Empty
                         else
                           let
                             val pairs = List.map (fn (x, pr) =>
                               case (dataToScreenOpt (x, #ci95Hi pr), dataToScreenOpt (x, #ci95Lo pr)) of
                                 (SOME pH, SOME pL) => SOME (pH, pL)
                               | _ => NONE) preds
                           in
                             ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.22 fillCol))
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ciN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([meanPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KSmoothLoess ({span, degree, showCi95}, pts) =>
                let
                  val clean = subsamplePairsByX (2000, finitePairs pts)
                  val n = Vector.length clean
                  val deg = Int.max (0, Int.min (2, degree))
                  val sp = if Real.isFinite span then Real.max (0.15, Real.min (1.0, span)) else 0.75
                in
                  if n < deg + 3 then Draw.Empty
                  else
                    (let
                       val xs = Vector.map #1 clean
                       val ys = Vector.map #2 clean
                       val fit = Stats.loess {span = sp, degree = deg, robustIters = 2} (xs, ys)
                       val xA = Vector.foldl Real.min (Vector.sub (xs, 0)) xs
                       val xB = Vector.foldl Real.max (Vector.sub (xs, 0)) xs
                       val m = 80
                       val gridXs = List.tabulate (m + 1, fn i => lerpSafe (xA, xB, Real.fromInt i / Real.fromInt m))
                       val preds = List.map (fn x => (x, #eval fit x)) gridXs
                       val meanPts = List.map (fn (x, pr) => (x, #mean pr)) preds
                       val ciN =
                         if not showCi95 then Draw.Empty
                         else
                           let
                             val pairs = List.map (fn (x, pr) =>
                               case (dataToScreenOpt (x, #mean pr + 1.96 * #se pr),
                                     dataToScreenOpt (x, #mean pr - 1.96 * #se pr)) of
                                 (SOME pH, SOME pL) => SOME (pH, pL)
                               | _ => NONE) preds
                           in
                             ribbonPolygons (pairs, Draw.Solid (Color.withAlpha 0.22 fillCol))
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ciN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([meanPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KHeatmap ({annotate, ...}, mat) =>
                let
                  val {nRows, nCols, zMin = zLo, zMax = zHi, hasFinite} =
                    case prep of
                      PrepHeatmap hm => hm
                    | _ => {nRows = Int.min (256, Vector.length mat), nCols = 0, zMin = 0.0, zMax = 1.0, hasFinite = false}
                  val cs = VizScale.Sequential cmap
                in
                  if not hasFinite orelse nRows = 0 orelse nCols = 0 then Draw.Empty
                  else
                    let
                      val cellNs = List.concat (List.tabulate (nRows, fn r =>
                        let val rowV = Vector.sub (mat, r)
                        in
                          List.tabulate (Int.min (nCols, Vector.length rowV), fn c =>
                            let val v = Vector.sub (rowV, c)
                            in
                              if not (Real.isFinite v) then Draw.Empty
                              else
                                let
                                  val cCol = VizScale.sampleColor (cs, (zLo, zHi)) v
                                  val cx = Real.fromInt c
                                  val cy = Real.fromInt r
                                in
                                  case (dataToScreenOpt (cx - 0.5, cy + 0.5), dataToScreenOpt (cx + 0.5, cy - 0.5)) of
                                    (SOME a, SOME b) =>
                                      let
                                        val bx : G2.box = {
                                          minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                          minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                                        }
                                        val cellRect = Draw.Fill {contours = P.rect bx, rule = Draw.NonZero, paint = Draw.Solid cCol}
                                        val annN =
                                          if annotate andalso nRows <= 16 andalso nCols <= 16 then
                                            let
                                              val txtCol = Color.bestTextColor cCol
                                              val sz = Real.min (tickSizePt, Real.min ((#maxX bx - #minX bx) * 0.32, (#maxY bx - #minY bx) * 0.45))
                                            in
                                              if sz >= 5.0 then
                                                L.rotatedCenteredText (book, theme, sz,
                                                  0.5 * (#minX bx + #maxX bx), 0.5 * (#minY bx + #maxY bx),
                                                  0.0, txtCol, fmtCompact v)
                                              else Draw.Empty
                                            end
                                          else Draw.Empty
                                      in Draw.Group [cellRect, annN] end
                                  | _ => Draw.Empty
                                end
                            end)
                        end))
                    in
                      Draw.Group cellNs
                    end
                end
            | KCorrMatrix ({annotate, ...}, series) =>
                let
                  val nVar = Int.min (32, Vector.length series)
                  val cm = Option.getOpt (#colormap style, ColorPalette.coolwarm)
                  val cs = VizScale.Diverging {cmap = cm, pivot = 0.0}
                  val corrMat = Array.array (nVar * nVar, 0.0)
                  fun fillRow r =
                    if r >= nVar then ()
                    else (
                      Array.update (corrMat, r * nVar + r, 1.0);
                      let
                        fun fillCol c =
                          if c >= nVar then ()
                          else
                            let
                              val (xa, xb) = finiteXYPair (Vector.sub (series, r), Vector.sub (series, c))
                              val v =
                                if Vector.length xa < 2 then 0.0
                                else (Stats.corPearson (xa, xb) handle _ => 0.0)
                            in
                              Array.update (corrMat, r * nVar + c, v);
                              Array.update (corrMat, c * nVar + r, v);
                              fillCol (c + 1)
                            end
                      in fillCol (r + 1) end;
                      fillRow (r + 1)
                    )
                  val () = fillRow 0
                  val cellNs = List.concat (List.tabulate (nVar, fn r =>
                    List.tabulate (nVar, fn c =>
                      let
                        val corr = Array.sub (corrMat, r * nVar + c)
                        val cCol = VizScale.sampleColor (cs, (~1.0, 1.0)) corr
                        val cx = Real.fromInt c
                        val cy = Real.fromInt r
                      in
                        case (dataToScreenOpt (cx - 0.5, cy + 0.5), dataToScreenOpt (cx + 0.5, cy - 0.5)) of
                          (SOME a, SOME b) =>
                            let
                              val bx : G2.box = {
                                minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                              }
                              val cellRect = Draw.FillAndStroke {
                                contours = P.rect bx, rule = Draw.NonZero,
                                fill = Draw.Solid cCol,
                                style = L.strokeStyle (0.4, []),
                                stroke = Draw.Solid (#panelBackground theme)
                              }
                              val annN =
                                if annotate andalso nVar <= 16 then
                                  let
                                    val txtCol = Color.bestTextColor cCol
                                    val sz = Real.min (tickSizePt, Real.min ((#maxX bx - #minX bx) * 0.30, (#maxY bx - #minY bx) * 0.45))
                                  in
                                    if sz >= 5.0 then
                                      L.rotatedCenteredText (book, theme, sz,
                                        0.5 * (#minX bx + #maxX bx), 0.5 * (#minY bx + #maxY bx),
                                        0.0, txtCol, fmtCompact corr)
                                    else Draw.Empty
                                  end
                                else Draw.Empty
                            in Draw.Group [cellRect, annN] end
                        | _ => Draw.Empty
                      end)))
                in
                  Draw.Group cellNs
                end
            | KHorizHistKde xs =>
                (* Right marginal horizontal histogram + KDE for jointPlot *)
                let
                  val hOpt =
                    case prep of
                      PrepHorizHistKde (h, _) => h
                    | _ => safeHistogram (Stats.FreedmanDiaconis, xs)
                  val hNode =
                    case hOpt of
                      NONE => Draw.Empty
                    | SOME h =>
                        let
                          val es = #edges h
                          val nBins = Vector.length (#densities h)
                        in
                          Draw.Group (List.tabulate (nBins, fn i =>
                            let
                              val e0 = Vector.sub (es, i)
                              val e1 = Vector.sub (es, i + 1)
                              val d = Vector.sub (#densities h, i)
                            in
                              case (dataToScreenOpt (0.0, e1), dataToScreenOpt (d, e0)) of
                                (SOME a, SOME b) =>
                                  Draw.FillAndStroke {
                                    contours = P.rect {
                                      minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                      minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                                    },
                                    rule = Draw.NonZero,
                                    fill = Draw.Solid (Color.withAlpha 0.60 fillCol),
                                    style = L.strokeStyle (0.5, []),
                                    stroke = Draw.Solid (#panelBackground theme)
                                  }
                              | _ => Draw.Empty
                            end))
                        end
                  val kNode =
                    case safeKde1d (Stats.Silverman, 128, SOME (yLo, yHi), xs) of
                      NONE => Draw.Empty
                    | SOME k =>
                        let
                          val pts = List.tabulate (Vector.length (#xs k), fn i =>
                            (Vector.sub (#densities k, i), Vector.sub (#xs k, i)))
                        in polylineNodes ([pts], col, lw, dash) end
                in
                  Draw.Group [hNode, kNode]
                end
        in
          wrapOpacity (#opacity style, rawNode)
        end

      val dataNodes = mapi renderLayer preparedLayers

      (* ---- Panel Background, Gridlines, Spines, Ticks & Labels ---- *)
      val fg = #foreground (#base theme)
      val panelBgNode = Draw.Fill {
        contours = P.rect plotBox,
        rule = Draw.NonZero,
        paint = Draw.Solid (#panelBackground theme)
      }

      fun xGridAndTicks () : Draw.node list * Draw.node list =
        let
          fun one (tk : VizScale.tick, (grids, ticks)) =
            let val px = plotMinX + normX (VizScale.forward xScale (#value tk)) * plotW
            in
              if not (Real.isFinite px) orelse px < plotMinX - 0.5 orelse px > plotMaxX + 0.5 then (grids, ticks)
              else if #major tk then
                let
                  val gLine =
                    if #showMajorGrid theme then
                      L.lineSegNode (G2.pt (px, plotMinY), G2.pt (px, plotMaxY), #gridColor theme, 0.6, [])
                    else Draw.Empty
                  val tMark = L.lineSegNode (G2.pt (px, plotMaxY), G2.pt (px, plotMaxY + 4.0), fg, 0.75, [])
                  val tLbl = L.centeredTextAtTop (book, theme, tickSizePt, px, plotMaxY + 6.0, fg, #label tk)
                in (gLine :: grids, tMark :: tLbl :: ticks) end
              else
                let
                  val gLine =
                    case (#showMinorGrid theme, #minorGridColor theme) of
                      (true, SOME mc) =>
                        L.lineSegNode (G2.pt (px, plotMinY), G2.pt (px, plotMaxY), mc, 0.4, [])
                    | _ => Draw.Empty
                  val tMark = L.lineSegNode (G2.pt (px, plotMaxY), G2.pt (px, plotMaxY + 2.2), fg, 0.55, [])
                in (gLine :: grids, tMark :: ticks) end
            end
        in
          List.foldl one ([], []) xTicks
        end

      fun yGridAndTicks () : Draw.node list * Draw.node list =
        let
          fun one (tk : VizScale.tick, (grids, ticks)) =
            let val py = plotMaxY - normY (VizScale.forward yScale (#value tk)) * plotH
            in
              if not (Real.isFinite py) orelse py < plotMinY - 0.5 orelse py > plotMaxY + 0.5 then (grids, ticks)
              else if #major tk then
                let
                  val gLine =
                    if #showMajorGrid theme then
                      L.lineSegNode (G2.pt (plotMinX, py), G2.pt (plotMaxX, py), #gridColor theme, 0.6, [])
                    else Draw.Empty
                  val tMark = L.lineSegNode (G2.pt (plotMinX, py), G2.pt (plotMinX - 4.0, py), fg, 0.75, [])
                  val tLbl = L.rightAlignedTextMid (book, theme, tickSizePt, plotMinX - 6.0, py, fg, #label tk)
                in (gLine :: grids, tMark :: tLbl :: ticks) end
              else
                let
                  val gLine =
                    case (#showMinorGrid theme, #minorGridColor theme) of
                      (true, SOME mc) =>
                        L.lineSegNode (G2.pt (plotMinX, py), G2.pt (plotMaxX, py), mc, 0.4, [])
                    | _ => Draw.Empty
                  val tMark = L.lineSegNode (G2.pt (plotMinX, py), G2.pt (plotMinX - 2.2, py), fg, 0.55, [])
                in (gLine :: grids, tMark :: ticks) end
            end
        in
          List.foldl one ([], []) yTicks
        end

      val (xGrids, xTickNodes) = xGridAndTicks ()
      val (yGrids, yTickNodes) = yGridAndTicks ()

      val spineNodes =
        [
          L.lineSegNode (G2.pt (plotMinX, plotMaxY), G2.pt (plotMaxX, plotMaxY), fg, 0.9, []),
          L.lineSegNode (G2.pt (plotMinX, plotMinY), G2.pt (plotMinX, plotMaxY), fg, 0.9, [])
        ]
        @ (if #showTopRightSpines theme then
             [
               L.lineSegNode (G2.pt (plotMinX, plotMinY), G2.pt (plotMaxX, plotMinY), fg, 0.8, []),
               L.lineSegNode (G2.pt (plotMaxX, plotMinY), G2.pt (plotMaxX, plotMaxY), fg, 0.8, [])
             ]
           else [])

      (* Title, Subtitle, X & Y Axis Labels *)
      val titleY = 6.0
      val titleNode =
        case titlePara of
          NONE => Draw.Empty
        | SOME tp =>
            Draw.Tagged {
              id = ~1,
              role = "title",
              child = L.textNode (G2.pt (plotMinX + 0.5 * plotW - 0.5 * #widthPt tp, titleY), tp, fg)
            }
      val subY = titleY + (case titlePara of SOME tp => #heightPt tp + 3.0 | NONE => 0.0)
      val subNode =
        case subPara of
          NONE => Draw.Empty
        | SOME sp =>
            L.textNode (G2.pt (plotMinX + 0.5 * plotW - 0.5 * #widthPt sp, subY), sp, Color.withAlpha 0.78 fg)

      val xLabelNode =
        case xLabPara of
          NONE => Draw.Empty
        | SOME xp =>
            L.textNode (G2.pt (plotMinX + 0.5 * plotW - 0.5 * #widthPt xp,
                               safeH - legBottomReserve - #heightPt xp - 5.0), xp, fg)

      val yLabelNode =
        case yLabPara of
          NONE => Draw.Empty
        | SOME yp =>
            let
              val cy = plotMinY + 0.5 * plotH
              val cx = 6.0 + 0.5 * #heightPt yp
              val n = L.textNode (G2.pt (~0.5 * #widthPt yp, ~0.5 * #heightPt yp), yp, fg)
            in
              Draw.Transform (G2.mul (G2.translate (cx, cy), G2.rotateDeg ~90.0), n)
            end

      (* Colorbar *)
      val cbarNode =
        case !needColorbarR of
          NONE => Draw.Empty
        | SOME spec =>
            let
              val bx : G2.box = {
                minX = plotMaxX + 10.0,
                maxX = plotMaxX + 22.0,
                minY = plotMinY,
                maxY = plotMaxY
              }
            in
              L.buildColorbar (book, theme, bx, spec)
            end

      (* Legend *)
      val legOriginOpt =
        case effectiveLegendPos of
          LegendNone => NONE
        | LegendTopRight => SOME (G2.pt (plotMaxX - legW - 7.0, plotMinY + 7.0))
        | LegendTopLeft => SOME (G2.pt (plotMinX + 7.0, plotMinY + 7.0))
        | LegendBottomRight => SOME (G2.pt (plotMaxX - legW - 7.0, plotMaxY - legH - 7.0))
        | LegendBottomLeft => SOME (G2.pt (plotMinX + 7.0, plotMaxY - legH - 7.0))
        | LegendOutsideRight => SOME (G2.pt (plotMaxX + cbarReserve + 8.0, plotMinY))
        | LegendOutsideBottom =>
            SOME (G2.pt (Real.max (8.0, plotMinX + 0.5 * (plotW - legW)),
                         Real.max (plotMaxY + 6.0, safeH - legH - 6.0)))
        | LegendAuto => SOME (G2.pt (plotMaxX - legW - 7.0, plotMinY + 7.0))

      val legendNode =
        case legOriginOpt of
          NONE => Draw.Empty
        | SOME orig => L.buildLegend (theme, orig, legW, legH, legMeasured)

      val clippedData = Draw.Clip {
        contours = P.rect plotBox,
        rule = Draw.NonZero,
        child = Draw.Group dataNodes
      }

      val root = Draw.Group (
        [panelBgNode]
        @ xGrids @ yGrids
        @ [clippedData]
        @ spineNodes
        @ xTickNodes @ yTickNodes
        @ [titleNode, subNode, xLabelNode, yLabelNode, cbarNode, legendNode]
      )

      val scene : Draw.scene = {
        widthPt = rawW,
        heightPt = rawH,
        background = SOME (#background (#base theme)),
        root = root
      }

      val view : panel2d_view = {
        panelId = panelId,
        screenRectPt = plotBox,
        xScale = xScale,
        yScale = yScale,
        xLim = (xLo, xHi),
        yLim = (yLo, yHi),
        dataToScreen = dataToScreen,
        screenToData = screenToData
      }
    in
      (scene, view, badSize)
    end

  (* ---- Compile 3D Plot ---- *)

  fun compilePlot3d (book : FontBook.t, p : plot3d, panelId : int,
                     nextTagR : int ref,
                     hitsAccR : (int * hit_target) list ref,
                     overrideSizePt : (real * real) option)
                    : Draw.scene * panel3d_view * bool =
    let
      val theme = #theme p
      val (rawW, rawH) =
        case overrideSizePt of
          SOME sz => sz
        | NONE =>
            (case #sizePt p of
               SOME sz => sz
             | NONE => (#widthPt theme, #heightPt theme))
      val badSize =
        not (Real.isFinite rawW andalso rawW > 0.0 andalso Real.isFinite rawH andalso rawH > 0.0)
      val defW = sanitizeThemeMetric (#widthPt theme, 80.0, 16384.0, 432.0)
      val defH = sanitizeThemeMetric (#heightPt theme, 60.0, 16384.0, 288.0)
      val safeW =
        if Real.isFinite rawW andalso rawW > 0.0 then Real.max (80.0, Real.min (16384.0, rawW))
        else defW
      val safeH =
        if Real.isFinite rawH andalso rawH > 0.0 then Real.max (60.0, Real.min (16384.0, rawH))
        else defH
      val titleSizePt = sanitizeThemeMetric (#titleSizePt (#base theme), 6.0, 64.0, 12.0)
      val axisSizePt = sanitizeThemeMetric (#axisLabelSizePt theme, 4.0, 48.0, 10.0)
      val themeLineW = sanitizeThemeMetric (#lineWidthPt theme, 0.2, 20.0, 1.5)

      fun allocTag (target : hit_target) : int =
        let val id = !nextTagR
        in nextTagR := id + 1; hitsAccR := (id, target) :: !hitsAccR; id end

      (* Pre-sample curves/trajectories/surfaces ONCE and discover exact global 3D dataBox *)
      val bbR = ref G3.emptyBox3
      fun addPt3 pt = if Plot3dHelper.isFinitePt3 pt then bbR := G3.expandBox3 (!bbR, pt) else ()

      datatype prepared3d =
          P3Curve of G3.point3 vector list
        | P3Surface of {wireframe : bool, floorContours : bool} * PlotContour.grid2d
        | P3ParamSurf of {wireframe : bool} * Plot3dHelper.param_grid3d
        | P3ComplexSurf of {reRange : real * real, imRange : real * real, grid : int * int, maxModulus : real} * (Complex.t -> Complex.t)
        | P3Scatter of G3.point3 vector
        | P3Quiver of {box : G3.box3, grid : int * int * int} * (G3.point3 -> G3.vec3)
        | P3OdeTraj of G3.point3 vector list

      val prepared = List.map (fn ({kind, style} : layer3d) =>
        let
          val prep =
            case kind of
              KCurve3d (r, f) =>
                let val runs = PlotSample.sampleCurve3d (r, f)
                in List.app (Vector.app addPt3) runs; P3Curve runs end
            | KSurface3d (cfg, f) =>
                let
                  val (nx0, ny0) = #grid cfg
                  val nx = Plot3dHelper.clampGrid3d nx0
                  val ny = Plot3dHelper.clampGrid3d ny0
                  val g = PlotContour.evalGrid {xRange = #xRange cfg, yRange = #yRange cfg, grid = (nx, ny)} f
                in
                  if #hasFinite g then (
                    addPt3 (G3.pt3 (#x0 g, #y0 g, #zMin g));
                    addPt3 (G3.pt3 (#x1 g, #y1 g, #zMax g))
                  ) else ();
                  P3Surface ({wireframe = #wireframe cfg, floorContours = #floorContours cfg}, g)
                end
            | KParametricSurface3d (cfg, f) =>
                let
                  val pg = Plot3dHelper.evalParametricGrid3d {
                    uRange = #uRange cfg, vRange = #vRange cfg, grid = #grid cfg
                  } f
                  val () = Vector.app (fn
                      SOME pt => addPt3 pt
                    | NONE => ()) (#rawPts pg)
                in
                  P3ParamSurf ({wireframe = #wireframe cfg}, pg)
                end
            | KComplexSurface3d (cfg, f) =>
                let
                  val (r0, r1) = #reRange cfg
                  val (i0, i1) = #imRange cfg
                  val cap = if Real.isFinite (#maxModulus cfg) andalso #maxModulus cfg > 0.0 then #maxModulus cfg else 5.0
                in
                  if Real.isFinite r0 andalso Real.isFinite r1
                     andalso Real.isFinite i0 andalso Real.isFinite i1 then (
                    addPt3 (G3.pt3 (r0, i0, 0.0));
                    addPt3 (G3.pt3 (r1, i1, cap))
                  ) else ();
                  P3ComplexSurf (cfg, f)
                end
            | KScatter3d pts =>
                (Vector.app addPt3 pts; P3Scatter pts)
            | KQuiver3d (cfg, f) =>
                let val b = #box cfg
                in
                  addPt3 (G3.pt3 (#minX b, #minY b, #minZ b));
                  addPt3 (G3.pt3 (#maxX b, #maxY b, #maxZ b));
                  P3Quiver (cfg, f)
                end
            | KOdeTraj3d (cfg, rhs) =>
                let val trajs = Plot3dHelper.solveOdeTrajectories3d cfg rhs
                in List.app (Vector.app addPt3) trajs; P3OdeTraj trajs end
        in
          (prep, style)
        end) (#layers p)

      val rawDataBox =
        case !bbR of
          G3.Box3 b => Plot3dHelper.padBox3 b
        | G3.EmptyBox3 => {minX = ~1.0, maxX = 1.0, minY = ~1.0, maxY = 1.0, minZ = ~1.0, maxZ = 1.0}
      fun overrideLim (opt : (real * real) option, lo, hi) =
        case opt of
          SOME (a, b) =>
            if Real.isFinite a andalso Real.isFinite b then
              if a < b then (a, b)
              else if a > b then (b, a)
              else
                let
                  val pb = Plot3dHelper.padBox3 {
                    minX = a, maxX = a, minY = 0.0, maxY = 1.0, minZ = 0.0, maxZ = 1.0
                  }
                in (#minX pb, #maxX pb) end
            else (lo, hi)
        | NONE => (lo, hi)
      val (bx0, bx1) = overrideLim (#xLim p, #minX rawDataBox, #maxX rawDataBox)
      val (by0, by1) = overrideLim (#yLim p, #minY rawDataBox, #maxY rawDataBox)
      val (bz0, bz1) = overrideLim (#zLim p, #minZ rawDataBox, #maxZ rawDataBox)
      val dataBox = {minX = bx0, maxX = bx1, minY = by0, maxY = by1, minZ = bz0, maxZ = bz1}

      val titlePara =
        case #title p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, titleSizePt, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val subPara =
        case #subtitle p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, axisSizePt, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val titleH = case titlePara of SOME tp => #heightPt tp + 6.0 | NONE => 0.0
      val subH = case subPara of SOME sp => #heightPt sp + 6.0 | NONE => 0.0
      val topOffset = if titleH + subH > 0.0 then 6.0 + titleH + subH else 4.0

      (* Collect legend entries sequentially without List.nth, capped at maxLegendEntries *)
      val legEntriesRev : L.legend_entry list ref = ref []
      val legCountR = ref 0
      val wireCol = Color.withAlpha 0.35 (#foreground (#base theme))
      fun buildPrepared ([], _, acc) = List.rev acc
        | buildPrepared ((prep, style) :: rest, idx, acc) =
            let
              val col = Option.getOpt (#color style, paletteColor (theme, idx))
              val cmap = Option.getOpt (#colormap style, #colormap (#base theme))
              val opac = L.clamp01 (Option.getOpt (#opacity style, 0.94))
              val seriesName = Option.getOpt (#label style, "series3d-" ^ Int.toString idx)
              val () =
                case #label style of
                  NONE => ()
                | SOME lbl =>
                    if !legCountR < maxLegendEntries then
                      let
                        val isPatch =
                          case prep of
                            P3Surface _ => true
                          | P3ParamSurf _ => true
                          | P3ComplexSurf _ => true
                          | _ => false
                        val mkCode =
                          case prep of
                            P3Scatter _ => 0
                          | _ => 6
                        val ltid = allocTag (HitLegendItem {panelId = panelId, series = lbl})
                      in
                        legCountR := !legCountR + 1;
                        legEntriesRev := {
                          label = lbl,
                          color = col,
                          dash = [],
                          isPatch = isPatch,
                          markerCode = mkCode,
                          tagId = ltid
                        } :: !legEntriesRev
                      end
                    else ()
              val node =
                case prep of
                  P3Curve runs =>
                    Draw3d.Group3d (List.map (fn pts =>
                      Draw3d.Polyline3d {
                        points = Vector.map (Plot3dHelper.normPt dataBox) pts,
                        color = col, widthPt = themeLineW, dash = []
                      }) runs)
                | P3Surface (cfg, g) =>
                    let val tid = allocTag (HitSurface3d {panelId = panelId, series = seriesName})
                    in
                      Plot3dHelper.buildSurface3dFromGrid {
                        gridData = g,
                        wireframe = #wireframe cfg, floorContours = #floorContours cfg,
                        cmap = cmap, opacity = opac, dataBox = dataBox,
                        wireColor = wireCol, tagId = tid
                      }
                    end
                | P3ParamSurf (cfg, pg) =>
                    let val tid = allocTag (HitSurface3d {panelId = panelId, series = seriesName})
                    in
                      Plot3dHelper.buildParametricSurface3dFromGrid {
                        paramGrid = pg,
                        wireframe = #wireframe cfg, cmap = cmap, opacity = opac,
                        dataBox = dataBox, wireColor = wireCol, tagId = tid
                      }
                    end
                | P3ComplexSurf (cfg, f) =>
                    let val tid = allocTag (HitSurface3d {panelId = panelId, series = seriesName})
                    in
                      Plot3dHelper.buildComplexSurface3d {
                        reRange = #reRange cfg, imRange = #imRange cfg, grid = #grid cfg,
                        maxModulus = #maxModulus cfg, opacity = opac, dataBox = dataBox,
                        tagId = tid, f = f
                      }
                    end
                | P3Scatter pts =>
                    let
                      val n = Vector.length pts
                      val tagEach = n <= 500
                    in
                      if tagEach then
                        Draw3d.Group3d (List.tabulate (n, fn i =>
                          let val pt = Vector.sub (pts, i)
                          in
                            if Plot3dHelper.isFinitePt3 pt then
                              let val tid = allocTag (HitPoint3d {panelId = panelId, series = seriesName, index = i, point = pt})
                              in
                                Draw3d.Tagged3d {
                                  id = tid, role = "point3d",
                                  child = Draw3d.Points3d {points = Vector.fromList [(Plot3dHelper.normPt dataBox pt, col, 3.0)]}
                                }
                              end
                            else Draw3d.Empty3d
                          end))
                      else
                        let
                          fun collect (i, cleanAcc) =
                            if i >= n then Vector.fromList (List.rev cleanAcc)
                            else
                              let val pt = Vector.sub (pts, i)
                              in
                                if Plot3dHelper.isFinitePt3 pt then
                                  collect (i + 1, (Plot3dHelper.normPt dataBox pt, col, 2.5) :: cleanAcc)
                                else collect (i + 1, cleanAcc)
                              end
                        in Draw3d.Points3d {points = collect (0, [])} end
                    end
                | P3Quiver (cfg, f) =>
                    Plot3dHelper.buildQuiver3d {box = #box cfg, grid = #grid cfg, color = col, dataBox = dataBox, f = f}
                | P3OdeTraj trajs =>
                    Draw3d.Group3d (List.map (fn pts =>
                      Draw3d.Polyline3d {
                        points = Vector.map (Plot3dHelper.normPt dataBox) pts,
                        color = col, widthPt = themeLineW * 0.9, dash = []
                      }) trajs)
            in
              buildPrepared (rest, idx + 1, node :: acc)
            end
      val layerNodes3d = buildPrepared (prepared, 0, [])
      val legEntries = List.rev (!legEntriesRev)
      val (legBoxW, legBoxH, legMeasuredOpt) =
        if #legend p = LegendNone orelse List.null legEntries then (0.0, 0.0, NONE)
        else
          let val (w, h, m) = L.measureLegend (book, theme, legEntries)
          in (w, h, SOME m) end
      val outsideRight = (#legend p = LegendOutsideRight) andalso Option.isSome legMeasuredOpt
      val outsideBottom = (#legend p = LegendOutsideBottom) andalso Option.isSome legMeasuredOpt
      val vpW = if outsideRight then Real.max (60.0, safeW - legBoxW - 14.0) else safeW
      val vpH =
        if outsideBottom then Real.max (40.0, safeH - topOffset - legBoxH - 12.0)
        else Real.max (40.0, safeH - topOffset)
      val aspect = vpW / vpH
      val camCfg = #cameraCfg p
      val dist =
        if Real.isFinite (#distance camCfg) andalso #distance camCfg > 0.5 then
          Real.min (1.0e5, #distance camCfg)
        else 4.2
      val azDeg =
        if Real.isFinite (#azimuthDeg camCfg) then Real.rem (#azimuthDeg camCfg, 360.0)
        else 42.0
      val elDeg =
        if Real.isFinite (#elevationDeg camCfg) then Real.max (~89.9, Real.min (89.9, #elevationDeg camCfg))
        else 28.0
      val camera = G3.orbitCamera {
        target = G3.origin3,
        distance = dist,
        azimuthDeg = azDeg,
        elevationDeg = elDeg,
        projection = G3.Perspective {
          fovYRad = Math.pi / 4.2,
          aspect = aspect,
          near = 0.2,
          far = dist * 8.0 + 10.0
        }
      }

      val (xLab, yLab, zLab) = #axisLabels p
      val axesNode = Plot3dHelper.buildAxes3d {
        book = book, theme = theme, dataBox = dataBox, camera = camera,
        xLabel = xLab, yLabel = yLab, zLabel = zLab
      }

      val sc3d : Draw3d.scene3d = {
        widthPt = vpW,
        heightPt = vpH,
        background = NONE,
        camera = camera,
        lightDir = G3.normalize3 (G3.vec3 (0.45, 0.55, 0.72)),
        ambient = 0.34,
        root = Draw3d.Group3d (axesNode :: layerNodes3d)
      }

      val safeHsr =
        case #hsr p of
          Draw3d.BspExactVector {maxBspFragments} =>
            Draw3d.BspExactVector {maxBspFragments = Int.max (0, Int.min (200000, maxBspFragments))}
        | other => other
      val proj2d = Draw3d.projectTo2d safeHsr sc3d
      val shifted3d = Draw.translate (0.0, topOffset) (#root proj2d)
      val titleNode =
        case titlePara of
          NONE => Draw.Empty
        | SOME tp =>
            Draw.Tagged {
              id = ~1, role = "title",
              child = L.textNode (G2.pt (0.5 * (safeW - #widthPt tp), 6.0), tp, #foreground (#base theme))
            }
      val subNode =
        case subPara of
          NONE => Draw.Empty
        | SOME sp =>
            Draw.Tagged {
              id = ~1, role = "subtitle",
              child = L.textNode (G2.pt (0.5 * (safeW - #widthPt sp), 6.0 + titleH), sp, #foreground (#base theme))
            }
      val legNode =
        case legMeasuredOpt of
          NONE => Draw.Empty
        | SOME legMeasured =>
            let
              val margin = 8.0
              val orig =
                case #legend p of
                  LegendOutsideRight => G2.pt (vpW + 6.0, topOffset + margin)
                | LegendOutsideBottom => G2.pt (Real.max (margin, 0.5 * (vpW - legBoxW)), topOffset + vpH + 4.0)
                | LegendTopLeft => G2.pt (margin, topOffset + margin)
                | LegendBottomRight => G2.pt (Real.max (margin, vpW - legBoxW - margin), Real.max (topOffset, topOffset + vpH - legBoxH - margin))
                | LegendBottomLeft => G2.pt (margin, Real.max (topOffset, topOffset + vpH - legBoxH - margin))
                | _ => G2.pt (Real.max (margin, vpW - legBoxW - margin), topOffset + margin)
            in
              L.buildLegend (theme, orig, legBoxW, legBoxH, legMeasured)
            end

      val scene : Draw.scene = {
        widthPt = rawW,
        heightPt = rawH,
        background = SOME (#background (#base theme)),
        root = Draw.Group [shifted3d, titleNode, subNode, legNode]
      }

      val view3 : panel3d_view = {
        panelId = panelId,
        screenRectPt = {minX = 0.0, minY = topOffset, maxX = vpW, maxY = topOffset + vpH},
        camera = camera,
        dataBox = dataBox
      }
    in
      (scene, view3, badSize)
    end

  (* ---- Recursive Figure Compiler (Single, Grid, JointPlot) ---- *)

  fun shiftPanel2d (dx : real, dy : real, v : panel2d_view) : panel2d_view =
    let
      val r = #screenRectPt v
      val d2s = #dataToScreen v
      val s2d = #screenToData v
    in
      {
        panelId = #panelId v,
        screenRectPt = {minX = #minX r + dx, minY = #minY r + dy, maxX = #maxX r + dx, maxY = #maxY r + dy},
        xScale = #xScale v,
        yScale = #yScale v,
        xLim = #xLim v,
        yLim = #yLim v,
        dataToScreen = fn xy => let val p = d2s xy in G2.pt (#x p + dx, #y p + dy) end,
        screenToData = fn pt => s2d (G2.pt (#x pt - dx, #y pt - dy))
      }
    end

  fun shiftPanel3d (dx : real, dy : real, v : panel3d_view) : panel3d_view =
    let val r = #screenRectPt v
    in
      {
        panelId = #panelId v,
        screenRectPt = {minX = #minX r + dx, minY = #minY r + dy, maxX = #maxX r + dx, maxY = #maxY r + dy},
        camera = #camera v,
        dataBox = #dataBox v
      }
    end

  (* ---- VizFigure Panel Bridges & Composite Statistical Figures ---- *)

  exception PlotPanel2dPayload of panel2d_view * (int * hit_target) list * bool
  exception PlotPanel3dPayload of panel3d_view * (int * hit_target) list * bool
  exception PlotJointPayload of panel2d_view list * (int * hit_target) list * bool

  fun toPanel (p : plot2d) : VizFigure.panel =
    let
      val theme = #theme p
      val defSz =
        case #sizePt p of
          SOME sz => sz
        | NONE => (#widthPt theme, #heightPt theme)
    in
      VizFigure.makePanel {
        sizePt = defSz,
        render = fn book => fn {panelId, nextTag, overrideSizePt} =>
          let
            val nextTagR = ref nextTag
            val hitsAccR = ref ([] : (int * hit_target) list)
            val (sc, v2, badSize) = compilePlot2d (book, p, panelId, nextTagR, hitsAccR, overrideSizePt)
          in
            {
              scene = sc,
              nextTag = !nextTagR,
              payload = SOME (PlotPanel2dPayload (v2, List.rev (!hitsAccR), badSize))
            }
          end
      }
    end

  fun toPanel3d (p : plot3d) : VizFigure.panel =
    let
      val theme = #theme p
      val defSz =
        case #sizePt p of
          SOME sz => sz
        | NONE => (#widthPt theme, #heightPt theme)
    in
      VizFigure.makePanel {
        sizePt = defSz,
        render = fn book => fn {panelId, nextTag, overrideSizePt} =>
          let
            val nextTagR = ref nextTag
            val hitsAccR = ref ([] : (int * hit_target) list)
            val (sc, v3, badSize) = compilePlot3d (book, p, panelId, nextTagR, hitsAccR, overrideSizePt)
          in
            {
              scene = sc,
              nextTag = !nextTagR,
              payload = SOME (PlotPanel3dPayload (v3, List.rev (!hitsAccR), badSize))
            }
          end
      }
    end

  fun single (p : plot2d) : figure = VizFigure.single (toPanel p)
  fun single3d (p : plot3d) : figure = VizFigure.single (toPanel3d p)

  (* ---- High-Level Multi-Panel Statistical Figures: pairs & jointPlot ---- *)

  fun pairs {names : string vector, theme : PlotTheme.t} (series : real vector vector) : figure =
    let
      val p = Int.min (12, Vector.length series)
    in
      if p <= 0 then single (withTheme theme (plot2d []))
      else
        let
          val cellSz = Real.max (110.0, Real.min (200.0, 540.0 / Real.fromInt p))
          fun nameAt i = if i < Vector.length names then Vector.sub (names, i) else "V" ^ Int.toString i
          val cells = List.concat (List.tabulate (p, fn r =>
            List.tabulate (p, fn c =>
              let
                val baseP = withSizePt (cellSz, cellSz) (withLegend LegendNone (withTheme theme (
                  if r = c then
                    let val v = Vector.sub (series, r)
                    in
                      plot2d [
                        histogram {bins = Stats.FreedmanDiaconis, density = true} v,
                        kde {bandwidth = Stats.Silverman, filled = false} v
                      ]
                    end
                  else
                    let
                      val (xs, ys) = finiteXYPair (Vector.sub (series, c), Vector.sub (series, r))
                      val pts = Vector.tabulate (Vector.length xs, fn i => (Vector.sub (xs, i), Vector.sub (ys, i)))
                    in
                      if r > c then
                        plot2d [
                          withMarker (MarkerCircle, 2.2) (scatter pts),
                          smoothOls {showCi95 = false} pts
                        ]
                      else
                        let
                          val corr = if Vector.length xs >= 2 then (Stats.corPearson (xs, ys) handle _ => 0.0) else 0.0
                          val midX =
                            if Vector.length xs > 0 then
                              midpointSafe (Vector.foldl Real.min (Vector.sub (xs, 0)) xs,
                                            Vector.foldl Real.max (Vector.sub (xs, 0)) xs)
                            else 0.0
                          val midY =
                            if Vector.length ys > 0 then
                              midpointSafe (Vector.foldl Real.min (Vector.sub (ys, 0)) ys,
                                            Vector.foldl Real.max (Vector.sub (ys, 0)) ys)
                            else 0.0
                        in
                          plot2d [
                            withOpacity 0.45 (withMarker (MarkerCircle, 2.0) (scatter pts)),
                            textAnnot {x = midX, y = midY, text = "$r = " ^ fmtCompact corr ^ "$"}
                          ]
                        end
                    end)))
                val p1 = if r = p - 1 then withXLabel (nameAt c) baseP else baseP
                val p2 = if c = 0 then withYLabel (nameAt r) p1 else p1
                val p3 = if r = 0 andalso c = r then withTitle (nameAt r) p2 else p2
              in
                single p3
              end)))
        in
          grid {rows = p, cols = p, gapPt = 4.0} cells
        end
    end

  fun jointPlot {title, xLabel, yLabel, theme} (pts : (real * real) vector) : figure =
    let
      val clean = finitePairs pts
      val xs = Vector.map #1 clean
      val ys = Vector.map #2 clean
      val mainP =
        withTheme theme (
          withXLabel xLabel (
            withYLabel yLabel (
              withLegend LegendNone (
                plot2d [
                  withMarker (MarkerCircle, 2.8) (scatter clean),
                  smoothOls {showCi95 = true} clean
                ]))))
      val topP =
        withTheme theme (
          withLegend LegendNone (
            plot2d [
              histogram {bins = Stats.FreedmanDiaconis, density = true} xs,
              kde {bandwidth = Stats.Silverman, filled = false} xs
            ]))
      val rightP =
        withTheme theme (
          withLegend LegendNone (
            plot2d [mk2 (KHorizHistKde ys)]))
      val defW = sanitizeThemeMetric (#widthPt theme, 120.0, 16384.0, 432.0)
      val defH = sanitizeThemeMetric (#heightPt theme, 90.0, 16384.0, 288.0)
      val defSz = (#widthPt theme, #heightPt theme * 1.25)
      val titleSizePt = sanitizeThemeMetric (#titleSizePt (#base theme), 6.0, 64.0, 12.0)
      val panel = VizFigure.makePanel {
        sizePt = defSz,
        render = fn book => fn {panelId, nextTag, overrideSizePt} =>
          let
            val (rawTotW, rawTotH) =
              case overrideSizePt of
                SOME sz => sz
              | NONE => defSz
            val badJointSize =
              not (Real.isFinite rawTotW andalso rawTotW > 0.0
                   andalso Real.isFinite rawTotH andalso rawTotH > 0.0)
            val totW =
              if Real.isFinite rawTotW andalso rawTotW > 0.0 then Real.max (120.0, Real.min (16384.0, rawTotW))
              else defW
            val totH =
              if Real.isFinite rawTotH andalso rawTotH > 0.0 then Real.max (120.0, Real.min (16384.0, rawTotH))
              else defH * 1.25
            val nextTagR = ref nextTag
            val hitsAccR = ref ([] : (int * hit_target) list)
            val titlePara =
              case title of
                SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, titleSizePt, SOME (totW - 24.0), FontLayout.AlignCenter, t)) else NONE
              | NONE => NONE
            val topPad = case titlePara of SOME tp => #heightPt tp + 10.0 | NONE => 4.0
            val gap = 6.0
            val bodyH = Real.max (120.0, totH - topPad)
            val mainW = Real.max (100.0, (totW - gap) * 0.76)
            val rightW = Real.max (60.0, totW - gap - mainW)
            val topH = Real.max (56.0, (bodyH - gap) * 0.24)
            val mainH = Real.max (100.0, bodyH - gap - topH)

            val (scMain, vMain, badMain) = compilePlot2d (book, mainP, panelId, nextTagR, hitsAccR, SOME (mainW, mainH))
            val (scTop, vTop, badTop) = compilePlot2d (book, withXLim (#xLim vMain) topP, panelId, nextTagR, hitsAccR, SOME (mainW, topH))
            val (scRight, vRight, badRight) = compilePlot2d (book, withYLim (#yLim vMain) rightP, panelId, nextTagR, hitsAccR, SOME (rightW, mainH))
            val badAny = badJointSize orelse badMain orelse badTop orelse badRight

            val oxMain = 0.0
            val oyMain = topPad + topH + gap
            val oxTop = 0.0
            val oyTop = topPad
            val oxRight = mainW + gap
            val oyRight = oyMain

            val vMain' = shiftPanel2d (oxMain, oyMain, vMain)
            val vTop' = shiftPanel2d (oxTop, oyTop, vTop)
            val vRight' = shiftPanel2d (oxRight, oyRight, vRight)

            val titleNode =
              case titlePara of
                NONE => Draw.Empty
              | SOME tp =>
                  Draw.Tagged {
                    id = ~1, role = "title",
                    child = L.textNode (G2.pt (0.5 * (totW - #widthPt tp), 4.0), tp, #foreground (#base theme))
                  }
            val sc : Draw.scene = {
              widthPt = rawTotW,
              heightPt = rawTotH,
              background = SOME (#background (#base theme)),
              root = Draw.Group [
                titleNode,
                Draw.translate (oxTop, oyTop) (#root scTop),
                Draw.translate (oxMain, oyMain) (#root scMain),
                Draw.translate (oxRight, oyRight) (#root scRight)
              ]
            }
          in
            {
              scene = sc,
              nextTag = !nextTagR,
              payload = SOME (PlotJointPayload ([vMain', vTop', vRight'], List.rev (!hitsAccR), badAny))
            }
          end
      }
    in
      VizFigure.single panel
    end

  (* ---- Public Compile, Hit-Test, and Pure Native Output ---- *)

  fun compile (book : FontBook.t) (fig : figure) : compiled_figure =
    let
      val comp = VizFigure.compile book fig
      val p2AccR = ref ([] : panel2d_view list)
      val p3AccR = ref ([] : panel3d_view list)
      val hitsAccR = ref ([] : (int * hit_target) list)
      val () = Vector.app (fn cp : VizFigure.compiled_panel =>
        let
          val ox = #minX (#screenRectPt cp)
          val oy = #minY (#screenRectPt cp)
        in
          case #payload cp of
            SOME (PlotPanel2dPayload (v2, hs, _)) => (
              p2AccR := shiftPanel2d (ox, oy, v2) :: !p2AccR;
              List.app (fn h => hitsAccR := h :: !hitsAccR) hs
            )
          | SOME (PlotPanel3dPayload (v3, hs, _)) => (
              p3AccR := shiftPanel3d (ox, oy, v3) :: !p3AccR;
              List.app (fn h => hitsAccR := h :: !hitsAccR) hs
            )
          | SOME (PlotJointPayload (v2s, hs, _)) => (
              List.app (fn v2 => p2AccR := shiftPanel2d (ox, oy, v2) :: !p2AccR) v2s;
              List.app (fn h => hitsAccR := h :: !hitsAccR) hs
            )
          | _ => ()
        end) (#panels comp)
      val hitsSorted =
        VectorSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b))
          (Vector.fromList (List.rev (!hitsAccR)))
    in
      {
        scene = #scene comp,
        panels2d = Vector.fromList (List.rev (!p2AccR)),
        panels3d = Vector.fromList (List.rev (!p3AccR)),
        hits = hitsSorted
      }
    end

  fun hitTestFigure (cf : compiled_figure, pt : G2.point, tolPt : real) : hit_target list =
    let
      val ids = Draw.hitTest (#scene cf, pt, tolPt)
      val hitsVec = #hits cf
      val pad = if Real.isFinite tolPt andalso tolPt > 0.0 then tolPt else 0.0
      fun inBox (b : G2.box) : bool =
        #x pt >= #minX b - pad andalso #x pt <= #maxX b + pad
        andalso #y pt >= #minY b - pad andalso #y pt <= #maxY b + pad
      fun in2dPanel (pid : int) : bool =
        Vector.exists (fn pv : panel2d_view =>
          #panelId pv = pid andalso inBox (#screenRectPt pv)) (#panels2d cf)
      fun in3dPanel (pid : int) : bool =
        Vector.exists (fn pv : panel3d_view =>
          #panelId pv = pid andalso inBox (#screenRectPt pv)) (#panels3d cf)
      fun inLegendZone (pid : int) : bool =
        Vector.exists (fn pv : panel2d_view => #panelId pv = pid) (#panels2d cf)
        orelse Vector.exists (fn pv : panel3d_view => #panelId pv = pid) (#panels3d cf)
      fun hitInPanelBounds (t : hit_target) : bool =
        case t of
          HitPoint2d {panelId, ...} => in2dPanel panelId
        | HitCurve2d {panelId, ...} => in2dPanel panelId
        | HitBar {panelId, ...} => in2dPanel panelId
        | HitBoxplot {panelId, ...} => in2dPanel panelId
        | HitPoint3d {panelId, ...} => in3dPanel panelId
        | HitSurface3d {panelId, ...} => in3dPanel panelId
        | HitLegendItem {panelId, ...} => inLegendZone panelId
      (* hitsVec is sorted strictly ascending by positive integer tag id *)
      fun lookup id =
        if id <= 0 then NONE
        else
          case BinarySearch.find (fn ((k, _), target) => Int.compare (k, target)) (hitsVec, id) of
            SOME i =>
              let val tgt = #2 (Vector.sub (hitsVec, i))
              in if hitInPanelBounds tgt then SOME tgt else NONE end
          | NONE => NONE
    in
      if Vector.length hitsVec = 0
         orelse not (Real.isFinite (#x pt))
         orelse not (Real.isFinite (#y pt)) then []
      else List.mapPartial lookup ids
    end

  fun toDraw (book : FontBook.t) (fig : figure) : Draw.scene =
    VizFigure.toDraw book fig

  fun toImage (book : FontBook.t, opts as {dpi, supersample} : VizText.image_options) (fig : figure) : Image.t =
    if supersample < 1 then
      raise DrawRaster.RasterLimitError "Invalid supersample factor (must be >= 1)"
    else if not (Real.isFinite dpi) orelse dpi <= 0.0 then
      raise DrawRaster.RasterLimitError "Invalid DPI (must be positive and finite)"
    else
      let
        val comp = VizFigure.compile book fig
        val hasBadSize = Vector.exists (fn cp : VizFigure.compiled_panel =>
          case #payload cp of
            SOME (PlotPanel2dPayload (_, _, bad)) => bad
          | SOME (PlotPanel3dPayload (_, _, bad)) => bad
          | SOME (PlotJointPayload (_, _, bad)) => bad
          | _ => false) (#panels comp)
      in
        if hasBadSize then
          raise DrawRaster.RasterLimitError "Invalid plot dimensions (must be positive and finite)"
        else
          let
            val sc = #scene comp
            val precompiled = VizFigure.single (VizFigure.makePanel {
              sizePt = (#widthPt sc, #heightPt sc),
              render = fn _ => fn {nextTag, ...} => {
                scene = sc,
                nextTag = nextTag,
                payload = NONE
              }
            })
          in
            VizFigure.toImage (book, opts) precompiled
          end
      end
end
