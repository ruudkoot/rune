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

  datatype legend_pos =
      LegendAuto
    | LegendTopRight
    | LegendTopLeft
    | LegendBottomRight
    | LegendBottomLeft
    | LegendOutsideRight
    | LegendNone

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
    xScale : PlotScale.continuous,
    yScale : PlotScale.continuous,
    xTicks : PlotScale.tick list option,
    yTicks : PlotScale.tick list option,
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

  datatype figure =
      Fig2d of plot2d
    | Fig3d of plot3d
    | FigGrid of {rows : int, cols : int, gapPt : real, cells : figure list}
    | FigJoint of {
        title : string option,
        theme : PlotTheme.t,
        main : plot2d,
        top : plot2d,
        right : plot2d
      }

  type panel2d_view = {
    panelId : int,
    screenRectPt : G2.box,
    xScale : PlotScale.continuous,
    yScale : PlotScale.continuous,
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
    xScale = PlotScale.Linear,
    yScale = PlotScale.Linear,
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

  fun single p = Fig2d p
  fun single3d p = Fig3d p
  fun grid {rows, cols, gapPt} figs =
    let
      val r = Int.max (1, Int.min (16, rows))
      val c = Int.max (1, Int.min (16, cols))
      val g = if Real.isFinite gapPt andalso gapPt >= 0.0 then Real.min (200.0, gapPt) else 10.0
      fun take (0, _) = []
        | take (_, []) = []
        | take (k, x :: xs) = x :: take (k - 1, xs)
    in
      FigGrid {rows = r, cols = c, gapPt = g, cells = take (r * c, figs)}
    end
  fun row gapPt figs =
    grid {rows = 1, cols = Int.max (1, Int.min (16, List.length figs)), gapPt = gapPt} figs
  fun col gapPt figs =
    grid {rows = Int.max (1, Int.min (16, List.length figs)), cols = 1, gapPt = gapPt} figs

  (* ---- General Data Cleaning & Helpers ---- *)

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
      else SOME (Stats.histogram (sanitizeBinRule rule) clean) handle _ => NONE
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
      val pal = #palette theme
      val n = Vector.length pal
    in
      if n = 0 then #foreground theme
      else Vector.sub (pal, idx mod n)
    end

  fun fmtCompact (v : real) : string =
    if not (Real.isFinite v) then "NaN"
    else
      let
        val v0 = if Real.abs v < 1.0e~12 then 0.0 else v
        val s = String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.FIX (SOME 2)) v0)
      in
        if s = "-0.00" orelse s = "0.00" then "0"
        else s
      end

  fun isLogScale (PlotScale.Log10) = true
    | isLogScale (PlotScale.LogBase _) = true
    | isLogScale (PlotScale.Reverse s) = isLogScale s
    | isLogScale _ = false

  fun isSqrtScale (PlotScale.Sqrt) = true
    | isSqrtScale (PlotScale.Reverse s) = isSqrtScale s
    | isSqrtScale _ = false

  fun validForScale (sc : PlotScale.continuous, v : real) : bool =
    Real.isFinite v andalso Real.isFinite (PlotScale.forward sc v)

  (* Accumulate finite ranges respecting scale validity. *)
  type range_acc = {lo : real ref, hi : real ref, any : bool ref}

  fun newRange () : range_acc = {lo = ref (1.0 / 0.0), hi = ref (~1.0 / 0.0), any = ref false}

  fun addVal (acc : range_acc, sc : PlotScale.continuous, v : real) : unit =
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
                    xs : PlotScale.continuous, ys : PlotScale.continuous,
                    x : real, y : real) : unit =
    (addVal (rx, xs, x); addVal (ry, ys, y))

  fun padLimit (sc : PlotScale.continuous, lo0 : real, hi0 : real, padFrac : real) : real * real =
    let
      val (lo, hi) = if lo0 <= hi0 then (lo0, hi0) else (hi0, lo0)
    in
      if isLogScale sc then
        let
          val lo' = if lo > 0.0 then lo else 1.0e~3
          val hi' = if hi > lo' then hi else lo' * 10.0
          val l0 = PlotScale.forward PlotScale.Log10 lo'
          val l1 = PlotScale.forward PlotScale.Log10 hi'
          val pad = (l1 - l0) * padFrac
        in
          (Math.pow (10.0, l0 - pad), Math.pow (10.0, l1 + pad))
        end
      else if hi - lo <= 1.0e~12 * Real.max (1.0, Real.abs lo) then
        let
          val d = Real.max (1.0, Real.abs lo * 0.1)
          val lo' = if isSqrtScale sc then Real.max (0.0, lo - d) else lo - d
        in
          (lo', hi + d)
        end
      else
        let
          val pad = (hi - lo) * padFrac
          val lo' = if isSqrtScale sc then Real.max (0.0, lo - pad) else lo - pad
        in
          (lo', hi + pad)
        end
    end

  fun resolveAxisLim (explicit : (real * real) option, acc : range_acc,
                      sc : PlotScale.continuous, padFrac : real,
                      defLo : real, defHi : real) : real * real =
    case explicit of
      SOME (a, b) =>
        if validForScale (sc, a) andalso validForScale (sc, b) andalso Real.abs (b - a) > 1.0e~30 then
          if a < b then (a, b) else (b, a)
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
          val spanX = Real.max (1.0e~9, xMax - xMin)
          val spanY = Real.max (1.0e~9, yMax - yMin)
          val dx = spanX / Real.fromInt bins
          val dy = spanY / Real.fromInt bins
          val s3 = Math.sqrt 3.0
          val cols = bins + 2
          val rows = bins + 2
          val counts = Array.array (cols * rows, 0)
          fun binPt (x, y) =
            let
              val u = (x - xMin) / dx
              val v = (y - yMin) / (dy * 0.75)
              val r0 = Real.floor (v + 0.5)
              val off = if r0 mod 2 <> 0 then 0.5 else 0.0
              val c0 = Real.floor (u - off + 0.5)
              val ri = Int.max (0, Int.min (rows - 1, r0))
              val ci = Int.max (0, Int.min (cols - 1, c0))
              val idx = ri * cols + ci
            in
              Array.update (counts, idx, Array.sub (counts, idx) + 1)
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

  fun uniqueStrings (xs : string list) : string list =
    let
      fun mem (_, []) = false
        | mem (s, y :: ys) = (s = y) orelse mem (s, ys)
      fun go ([], acc) = List.rev acc
        | go (s :: rest, acc) = if mem (s, acc) then go (rest, acc) else go (rest, s :: acc)
    in go (xs, []) end

  (* ---- Compile 2D Plot ---- *)

  fun compilePlot2d (book : FontBook.t, p : plot2d, panelId : int,
                     nextTagR : int ref,
                     hitsAccR : (int * hit_target) list ref,
                     overrideSizePt : (real * real) option)
                    : Draw.scene * panel2d_view =
    let
      val theme = #theme p
      val (rawW, rawH) =
        case overrideSizePt of
          SOME sz => sz
        | NONE =>
            (case #sizePt p of
               SOME sz => sz
             | NONE => (#widthPt theme, #heightPt theme))
      (* Keep scene dimensions faithful so DrawRaster enforces RasterLimitError on giant/bad sizes,
         while clamping internal layout dimensions to finite positive values so compilation never crashes. *)
      val safeW =
        if Real.isFinite rawW andalso rawW > 0.0 then Real.max (80.0, Real.min (16384.0, rawW))
        else #widthPt theme
      val safeH =
        if Real.isFinite rawH andalso rawH > 0.0 then Real.max (60.0, Real.min (16384.0, rawH))
        else #heightPt theme

      val xScale = #xScale p
      val yScale = #yScale p

      fun allocTag (target : hit_target) : int =
        let val id = !nextTagR
        in nextTagR := id + 1; hitsAccR := (id, target) :: !hitsAccR; id end

      (* ---- Pass 0: Domain & Categorical Axis Discovery ---- *)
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
            if List.null names then ()
            else (
              xCatR := SOME (Vector.fromList names);
              addVal (rx, xScale, ~0.5);
              addVal (rx, xScale, Real.fromInt (List.length names) - 0.5)
            )

      fun registerYCat (names : string list) =
        case !yCatR of
          SOME _ => ()
        | NONE =>
            if List.null names then ()
            else (
              yCatR := SOME (Vector.fromList names);
              addVal (ry, yScale, ~0.5);
              addVal (ry, yScale, Real.fromInt (List.length names) - 0.5)
            )

      fun registerColorbar (spec : L.colorbar_spec) =
        case !needColorbarR of
          SOME _ => ()
        | NONE => needColorbarR := SOME spec

      (* Pre-scan non-fun2d layers first so fun2d can inherit their X domain! *)
      fun scanLayer ({kind, style} : layer2d) : unit =
        case kind of
          KFun2d _ => ()
        | KFun2dRange ((a, b), _) => (addVal (rx, xScale, a); addVal (rx, xScale, b))
        | KFunBand2d ((a, b), _, _) => (addVal (rx, xScale, a); addVal (rx, xScale, b))
        | KParametric2d ((t0, t1), f) =>
            if Real.isFinite t0 andalso Real.isFinite t1 then
              let
                fun loop i =
                  if i > 128 then ()
                  else
                    let
                      val t = t0 + Real.fromInt i * (t1 - t0) / 128.0
                      val (x, y) = PlotSample.safeEval2 f t
                    in
                      addPairRange (rx, ry, xScale, yScale, x, y);
                      loop (i + 1)
                    end
              in loop 0 end
            else ()
        | KPolar2d ((t0, t1), f) =>
            if Real.isFinite t0 andalso Real.isFinite t1 then
              let
                fun loop i =
                  if i > 128 then ()
                  else
                    let
                      val th = t0 + Real.fromInt i * (t1 - t0) / 128.0
                      val r = PlotSample.safeEval1 f th
                    in
                      if Real.isFinite r then
                        addPairRange (rx, ry, xScale, yScale, r * Math.cos th, r * Math.sin th)
                      else ();
                      loop (i + 1)
                    end
              in loop 0 end
            else ()
        | KImplicit2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true)
        | KInequality2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true)
        | KContour2d ({xRange = (x0, x1), yRange = (y0, y1), grid, filled, ...}, f) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true;
             if filled then
               let
                 val g = PlotContour.evalGrid {xRange = (x0, x1), yRange = (y0, y1), grid = grid} f
                 val cm = Option.getOpt (#colormap style, #colormap theme)
               in
                 if #hasFinite g then
                   registerColorbar {cmap = cm, zMin = #zMin g, zMax = #zMax g, divergingPivot = NONE}
                 else ()
               end
             else ())
        | KQuiver2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1))
        | KStream2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true)
        | KOdeDir2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1))
        | KOdePhase2d ({xRange = (x0, x1), yRange = (y0, y1), ...}, _) =>
            (addVal (rx, xScale, x0); addVal (rx, xScale, x1);
             addVal (ry, yScale, y0); addVal (ry, yScale, y1); tightRangesR := true)
        | KComplexDomain ({reRange = (r0, r1), imRange = (i0, i1), ...}, _) =>
            (addVal (rx, xScale, r0); addVal (rx, xScale, r1);
             addVal (ry, yScale, i0); addVal (ry, yScale, i1); tightRangesR := true)
        | KScatter pts =>
            Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KBubble pts =>
            Vector.app (fn (x, y, _) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KLine pts =>
            Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KStep pts =>
            Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KRibbon rows =>
            Vector.app (fn r => (addVal (rx, xScale, #x r); addVal (ry, yScale, #yLo r); addVal (ry, yScale, #yHi r))) rows
        | KErrorBars rows =>
            Vector.app (fn r => (addVal (rx, xScale, #x r); addVal (ry, yScale, #y r); addVal (ry, yScale, #yLo r); addVal (ry, yScale, #yHi r))) rows
        | KHLine y => addVal (ry, yScale, y)
        | KVLine x => addVal (rx, xScale, x)
        | KAbLine _ => ()
        | KTextAnnot {x, y, ...} => addPairRange (rx, ry, xScale, yScale, x, y)
        | KHistogram ({bins, density}, xs) =>
            (case safeHistogram (bins, xs) of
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
                 end)
        | KFreqPoly ({bins, density}, xs) =>
            (case safeHistogram (bins, xs) of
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
                 end)
        | KKde ({bandwidth, ...}, xs) =>
            (case safeKde1d (bandwidth, 128, NONE, xs) of
               NONE => ()
             | SOME k => (
                 Vector.app (fn x => addVal (rx, xScale, x)) (#xs k);
                 if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
                 Vector.app (fn d => addVal (ry, yScale, d)) (#densities k)
               ))
        | KKde2dContour ({grid = (gx, gy), filled, ...}, (xs, ys)) =>
            let val (cx, cy) = finiteXYPair (xs, ys)
            in
              if Vector.length cx >= 2 then
                (let
                   val k2 = Stats.kde2d {
                     gridX = Int.max (8, Int.min (128, gx)),
                     gridY = Int.max (8, Int.min (128, gy)),
                     xRange = NONE, yRange = NONE
                   } (cx, cy)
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
                       val cm = Option.getOpt (#colormap style, #colormap theme)
                     in registerColorbar {cmap = cm, zMin = 0.0, zMax = Real.max (1.0e~12, zMax), divergingPivot = NONE} end
                   else ()
                 end handle _ => ())
              else ()
            end
        | KHexbin ({bins}, pts) =>
            (Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts;
             let
               val hb = computeHexbins (bins, pts)
               val cm = Option.getOpt (#colormap style, #colormap theme)
             in
               registerColorbar {cmap = cm, zMin = 0.0, zMax = Real.fromInt (#maxCount hb), divergingPivot = NONE}
             end)
        | KBoxplot (_, groups) =>
            (registerXCat (List.map #1 groups);
             List.app (fn (_, xs) =>
               Vector.app (fn v => addVal (ry, yScale, v)) xs) groups)
        | KViolin (_, groups) =>
            (registerXCat (List.map #1 groups);
             List.app (fn (_, xs) =>
               Vector.app (fn v => addVal (ry, yScale, v)) xs) groups)
        | KRidgeline ({overlap}, groups) =>
            let
              val ov = Real.max (0.0, Real.min (2.5, if Real.isFinite overlap then overlap else 0.5))
              val k = List.length groups
            in
              registerYCat (List.map #1 groups);
              if k > 0 then (
                addVal (ry, yScale, ~0.2);
                addVal (ry, yScale, Real.fromInt (k - 1) + 1.0 + ov)
              ) else ();
              List.app (fn (_, xs) =>
                Vector.app (fn v => addVal (rx, xScale, v)) xs) groups
            end
        | KStripJitter (_, groups) =>
            (registerXCat (List.map #1 groups);
             List.app (fn (_, xs) =>
               Vector.app (fn v => addVal (ry, yScale, v)) xs) groups)
        | KBar items =>
            (registerXCat (List.map #1 items);
             if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
             List.app (fn (_, v) => addVal (ry, yScale, v)) items)
        | KGroupedBar groups =>
            (registerXCat (List.map #1 groups);
             if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
             List.app (fn (_, pairs) =>
               List.app (fn (_, v) => addVal (ry, yScale, v)) pairs) groups)
        | KStackedBar groups =>
            (registerXCat (List.map #1 groups);
             if not (isLogScale yScale) then addVal (ry, yScale, 0.0) else ();
             List.app (fn (_, pairs) =>
               let
                 val (posS, negS) =
                   List.foldl (fn ((_, v), (ps, ns)) =>
                     if not (Real.isFinite v) then (ps, ns)
                     else if v >= 0.0 then (ps + v, ns)
                     else (ps, ns + v)) (0.0, 0.0) pairs
               in
                 addVal (ry, yScale, posS);
                 addVal (ry, yScale, negS)
               end) groups)
        | KEcdf (_, xs) =>
            let val clean = finiteReals xs
            in
              Vector.app (fn x => addVal (rx, xScale, x)) clean;
              addVal (ry, yScale, 0.0);
              addVal (ry, yScale, 1.0)
            end
        | KQqNorm (_, xs) =>
            (let val qq = Stats.qqNormal (finiteReals xs)
             in
               Vector.app (fn t => addVal (rx, xScale, t)) (#theoretical qq);
               Vector.app (fn s => addVal (ry, yScale, s)) (#sample qq)
             end handle _ => ())
        | KQqDist (d, xs) =>
            (let val qq = Stats.qqDist d (finiteReals xs)
             in
               Vector.app (fn t => addVal (rx, xScale, t)) (#theoretical qq);
               Vector.app (fn s => addVal (ry, yScale, s)) (#sample qq)
             end handle _ => ())
        | KSmoothOls (_, pts) =>
            Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KSmoothPoly (_, pts) =>
            Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KSmoothLoess (_, pts) =>
            Vector.app (fn (x, y) => addPairRange (rx, ry, xScale, yScale, x, y)) pts
        | KHeatmap ({xLabels, yLabels, ...}, mat) =>
            let
              val nRows = Int.min (256, Vector.length mat)
              val nCols = if nRows = 0 then 0 else Int.min (256, Vector.length (Vector.sub (mat, 0)))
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
              val cm = Option.getOpt (#colormap style, #colormap theme)
            in
              registerXCat xLabs;
              registerYCat yLabs;
              tightRangesR := true;
              if !anyZ then
                registerColorbar {cmap = cm, zMin = !zMinR, zMax = !zMaxR, divergingPivot = NONE}
              else ()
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
              registerColorbar {cmap = cm, zMin = ~1.0, zMax = 1.0, divergingPivot = SOME 0.0}
            end
        | KHorizHistKde xs =>
            (case safeHistogram (Stats.FreedmanDiaconis, xs) of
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
                 end)

      val () = List.app scanLayer (#layers p)

      (* Resolve X limits before sampling fun2d Y ranges *)
      val xPad = if !tightRangesR orelse Option.isSome (!xCatR) then 0.0 else 0.05
      val (xLo0, xHi0) = resolveAxisLim (#xLim p, rx, xScale, xPad, ~5.0, 5.0)

      (* Now estimate Y ranges for delayed 1D function layers *)
      val () = List.app (fn {kind, ...} =>
        case kind of
          KFun2d f =>
            (case PlotSample.estimateFunYRange (xScale, xLo0, xHi0, f) of
               SOME (a, b) => (addVal (ry, yScale, a); addVal (ry, yScale, b))
             | NONE => ())
        | KFun2dRange ((a, b), f) =>
            (case PlotSample.estimateFunYRange (xScale, a, b, f) of
               SOME (y0, y1) => (addVal (ry, yScale, y0); addVal (ry, yScale, y1))
             | NONE => ())
        | KFunBand2d ((a, b), fLo, fHi) =>
            (case PlotSample.estimateFunYRange (xScale, a, b, fLo) of
               SOME (y0, y1) => (addVal (ry, yScale, y0); addVal (ry, yScale, y1))
             | NONE => ();
             case PlotSample.estimateFunYRange (xScale, a, b, fHi) of
               SOME (y0, y1) => (addVal (ry, yScale, y0); addVal (ry, yScale, y1))
             | NONE => ())
        | _ => ()) (#layers p)

      val yPad = if !tightRangesR orelse Option.isSome (!yCatR) then 0.0 else 0.06
      val (yLo0, yHi0) = resolveAxisLim (#yLim p, ry, yScale, yPad, ~1.0, 1.0)

      (* ---- Collect Legend Entries ---- *)
      fun collectLegendEntries () : L.legend_entry list =
        if #legend p = LegendNone then []
        else
          let
            fun walk (_, [], acc) = List.rev acc
              | walk (idx, ({kind, style} : layer2d) :: rest, acc) =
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
                  in
                    case kind of
                      KGroupedBar groups =>
                        let
                          val sNames = uniqueStrings (List.concat (List.map (fn (_, ps) => List.map #1 ps) groups))
                          val items = List.tabulate (List.length sNames, fn si =>
                            let
                              val sn = List.nth (sNames, si)
                              val tid = allocTag (HitLegendItem {panelId = panelId, series = sn})
                            in
                              {label = sn, color = paletteColor (theme, si), dash = [], isPatch = true, markerCode = 6, tagId = tid}
                            end)
                        in walk (idx + 1, rest, List.rev items @ acc) end
                    | KStackedBar groups =>
                        let
                          val sNames = uniqueStrings (List.concat (List.map (fn (_, ps) => List.map #1 ps) groups))
                          val items = List.tabulate (List.length sNames, fn si =>
                            let
                              val sn = List.nth (sNames, si)
                              val tid = allocTag (HitLegendItem {panelId = panelId, series = sn})
                            in
                              {label = sn, color = paletteColor (theme, si), dash = [], isPatch = true, markerCode = 6, tagId = tid}
                            end)
                        in walk (idx + 1, rest, List.rev items @ acc) end
                    | _ =>
                        (case #label style of
                           NONE => walk (idx + 1, rest, acc)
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
                             in walk (idx + 1, rest, entry :: acc) end)
                  end
          in
            walk (0, #layers p, [])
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
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #titleSizePt theme, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val subPara =
        case #subtitle p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #axisLabelSizePt theme, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val xLabPara =
        case #xLabel p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #axisLabelSizePt theme, NONE, FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val yLabPara =
        case #yLabel p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #axisLabelSizePt theme, NONE, FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE

      val topM =
        10.0
        + (case titlePara of SOME tp => #heightPt tp + 4.0 | NONE => 0.0)
        + (case subPara of SOME sp => #heightPt sp + 4.0 | NONE => 0.0)

      val estAvailH = Real.max (40.0, safeH - topM - 44.0)
      val estAvailW = Real.max (60.0, safeW - 60.0)

      fun catTicks (v : string vector) : PlotScale.tick list =
        List.tabulate (Vector.length v, fn i => {value = Real.fromInt i, label = Vector.sub (v, i), major = true})

      val preYTicks =
        case #yTicks p of
          SOME tks => tks
        | NONE =>
            (case !yCatR of
               SOME v => catTicks v
             | NONE =>
                 PlotScale.ticks {
                   scale = yScale, minVal = yLo0, maxVal = yHi0,
                   targetCount = Int.max (3, Int.min (8, Real.round (estAvailH / 34.0))),
                   availablePt = estAvailH, labelSizePt = #tickLabelSizePt theme
                 })

      val maxYTickW =
        List.foldl (fn (tk, mw) =>
          if not (#major tk) then mw
          else
            let val tp = L.layoutText (book, theme, #tickLabelSizePt theme, NONE, FontLayout.AlignRight, #label tk)
            in Real.max (mw, #widthPt tp) end) 18.0 preYTicks

      val leftM =
        10.0
        + (case yLabPara of SOME yp => #heightPt yp + 6.0 | NONE => 0.0)
        + Real.min (safeW * 0.35, maxYTickW) + 8.0

      val bottomM =
        10.0
        + (case xLabPara of SOME xp => #heightPt xp + 5.0 | NONE => 0.0)
        + (#tickLabelSizePt theme * 1.45) + 8.0

      val cbarReserve = if Option.isSome (!needColorbarR) then 58.0 else 0.0
      val legRightReserve =
        case effectiveLegendPos of
          LegendOutsideRight => legW + 14.0
        | _ => 0.0
      val rightM = Real.min (safeW * 0.42, 12.0 + cbarReserve + legRightReserve)

      val plotMinX = Real.min (safeW - 28.0, leftM)
      val plotMaxX = Real.max (plotMinX + 24.0, safeW - rightM)
      val plotMinY = Real.min (safeH - 28.0, topM)
      val plotMaxY = Real.max (plotMinY + 24.0, safeH - bottomM)
      val plotBox : G2.box = {minX = plotMinX, minY = plotMinY, maxX = plotMaxX, maxY = plotMaxY}
      val plotW = plotMaxX - plotMinX
      val plotH = plotMaxY - plotMinY

      (* Equal aspect ratio adjustment (for linear scales) *)
      val ((xLo, xHi), (yLo, yHi)) =
        if #aspectEqual p andalso not (isLogScale xScale) andalso not (isLogScale yScale) then
          let
            val dx = xHi0 - xLo0
            val dy = yHi0 - yLo0
          in
            if dx > 1.0e~12 andalso dy > 1.0e~12 then
              let
                val dataAspect = dx / dy
                val boxAspect = plotW / plotH
              in
                if boxAspect > dataAspect then
                  let val midX = 0.5 * (xLo0 + xHi0); val halfX = 0.5 * dy * boxAspect
                  in ((midX - halfX, midX + halfX), (yLo0, yHi0)) end
                else
                  let val midY = 0.5 * (yLo0 + yHi0); val halfY = 0.5 * dx / boxAspect
                  in ((xLo0, xHi0), (midY - halfY, midY + halfY)) end
              end
            else ((xLo0, xHi0), (yLo0, yHi0))
          end
        else ((xLo0, xHi0), (yLo0, yHi0))

      (* Final exact transformed domain bounds & invertible screen/data mappings *)
      val sx0 = PlotScale.forward xScale xLo
      val sx1 = PlotScale.forward xScale xHi
      val sy0 = PlotScale.forward yScale yLo
      val sy1 = PlotScale.forward yScale yHi
      val sxSpan = if Real.isFinite (sx1 - sx0) andalso Real.abs (sx1 - sx0) > 1.0e~30 then sx1 - sx0 else 1.0
      val sySpan = if Real.isFinite (sy1 - sy0) andalso Real.abs (sy1 - sy0) > 1.0e~30 then sy1 - sy0 else 1.0

      fun dataToScreen (x : real, y : real) : G2.point =
        let
          val ux = PlotScale.forward xScale x
          val uy = PlotScale.forward yScale y
          val px = plotMinX + ((ux - sx0) / sxSpan) * plotW
          val py = plotMaxY - ((uy - sy0) / sySpan) * plotH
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
            val x = PlotScale.inverse xScale (sx0 + tx * sxSpan)
            val y = PlotScale.inverse yScale (sy0 + ty * sySpan)
          in
            if Real.isFinite x andalso Real.isFinite y then SOME (x, y) else NONE
          end

      (* Recompute ticks against final plotBox and resolved limits *)
      val xTicks =
        case #xTicks p of
          SOME tks => tks
        | NONE =>
            (case !xCatR of
               SOME v => catTicks v
             | NONE =>
                 PlotScale.ticks {
                   scale = xScale, minVal = xLo, maxVal = xHi,
                   targetCount = Int.max (3, Int.min (9, Real.round (plotW / 55.0))),
                   availablePt = plotW, labelSizePt = #tickLabelSizePt theme
                 })

      val yTicks =
        case #yTicks p of
          SOME tks => tks
        | NONE =>
            (case !yCatR of
               SOME v => catTicks v
             | NONE =>
                 PlotScale.ticks {
                   scale = yScale, minVal = yLo, maxVal = yHi,
                   targetCount = Int.max (3, Int.min (8, Real.round (plotH / 34.0))),
                   availablePt = plotH, labelSizePt = #tickLabelSizePt theme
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
                if List.length sPts >= 2 then P.polyline (Vector.fromList sPts) else []
              end) runs)
        in
          if List.null contours then Draw.Empty
          else Draw.Stroke {contours = contours, style = L.strokeStyle (widthPt, dash), paint = Draw.Solid col}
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

      fun renderLayer (idx : int, {kind, style} : layer2d) : Draw.node =
        let
          val col = Option.getOpt (#color style, paletteColor (theme, idx))
          val fillCol = Option.getOpt (#fillColor style, col)
          val lw = Option.getOpt (#lineWidth style, #lineWidthPt theme)
          val dash = #dash style
          val cmap = Option.getOpt (#colormap style, #colormap theme)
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
                  val lo = Real.max (xLo, Real.min (a, b))
                  val hi = Real.min (xHi, Real.max (a, b))
                  val runs =
                    if hi > lo then
                      PlotSample.sampleFun2d {
                        xScale = xScale, yScale = yScale,
                        xMin = lo, xMax = hi, yMin = yLo, yMax = yHi,
                        widthPt = plotW, heightPt = plotH, f = f
                      }
                    else []
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes (runs, col, lw, dash)}
                end
            | KFunBand2d ((a, b), fLo, fHi) =>
                let
                  val lo = Real.min (a, b)
                  val hi = Real.max (a, b)
                  val n = 160
                  val (topPts, botPts) =
                    let
                      fun loop (i, tops, bots) =
                        if i > n then (List.rev tops, bots)
                        else
                          let
                            val x = lo + Real.fromInt i * (hi - lo) / Real.fromInt n
                            val yA = PlotSample.safeEval1 fLo x
                            val yB = PlotSample.safeEval1 fHi x
                          in
                            case (dataToScreenOpt (x, yB), dataToScreenOpt (x, yA)) of
                              (SOME pTop, SOME pBot) => loop (i + 1, pTop :: tops, pBot :: bots)
                            | _ => loop (i + 1, tops, bots)
                          end
                    in loop (0, [], []) end
                  val polyPts = topPts @ botPts
                  val fillN =
                    if List.length polyPts >= 3 then
                      Draw.Fill {
                        contours = P.polygon (Vector.fromList polyPts),
                        rule = Draw.NonZero,
                        paint = Draw.Solid (Color.withAlpha 0.28 fillCol)
                      }
                    else Draw.Empty
                  val lineTop =
                    if List.length topPts >= 2 then
                      Draw.Stroke {contours = P.polyline (Vector.fromList topPts), style = L.strokeStyle (lw * 0.85, dash), paint = Draw.Solid col}
                    else Draw.Empty
                  val lineBot =
                    if List.length botPts >= 2 then
                      Draw.Stroke {contours = P.polyline (Vector.fromList (List.rev botPts)), style = L.strokeStyle (lw * 0.85, dash), paint = Draw.Solid col}
                    else Draw.Empty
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
            | KInequality2d ({xRange, yRange, grid}, pred) =>
                let
                  val g = PlotContour.evalGrid {xRange = xRange, yRange = yRange, grid = grid}
                    (fn pt => if (pred pt handle _ => false) then 1.0 else ~1.0)
                  val polys = PlotContour.filledBandPolygons (g, 0.0, 2.0)
                  val fillContours = List.concat (List.map (fn pts =>
                    let val sPts = List.mapPartial dataToScreenOpt pts
                    in if List.length sPts >= 3 then P.polygon (Vector.fromList sPts) else [] end) polys)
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
            | KContour2d ({xRange, yRange, grid, levels, filled, showLabels}, f) =>
                let
                  val g = PlotContour.evalGrid {xRange = xRange, yRange = yRange, grid = grid} f
                  val nLvls = Int.max (2, Int.min (40, levels))
                in
                  if not (#hasFinite g) orelse #zMax g <= #zMin g then Draw.Empty
                  else
                    let
                      val zMin = #zMin g
                      val zMax = #zMax g
                      val cs = PlotScale.Sequential cmap
                      val bandNodes =
                        if not filled then []
                        else
                          List.tabulate (nLvls, fn k =>
                            let
                              val lo = zMin + (Real.fromInt k / Real.fromInt nLvls) * (zMax - zMin)
                              val hi = zMin + (Real.fromInt (k + 1) / Real.fromInt nLvls) * (zMax - zMin)
                              val mid = 0.5 * (lo + hi)
                              val bandCol = PlotScale.sampleColor (cs, (zMin, zMax)) mid
                              val polys = PlotContour.filledBandPolygons (g, lo, hi)
                              val contours = List.concat (List.map (fn pts =>
                                let val sPts = List.mapPartial dataToScreenOpt pts
                                in if List.length sPts >= 3 then P.polygon (Vector.fromList sPts) else [] end) polys)
                            in
                              if List.null contours then Draw.Empty
                              else Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid bandCol}
                            end)

                      val placedLabelsR = ref ([] : G2.point list)
                      val lineAndLabelNodes =
                        List.tabulate (nLvls - 1, fn k =>
                          let
                            val lvl = zMin + (Real.fromInt (k + 1) / Real.fromInt nLvls) * (zMax - zMin)
                            val lineCol =
                              if filled then Color.withAlpha 0.55 (Color.bestTextColor (PlotScale.sampleColor (cs, (zMin, zMax)) lvl))
                              else PlotScale.sampleColor (cs, (zMin, zMax)) lvl
                            val lines = PlotContour.contourLines (g, lvl)
                            val lblStr = fmtCompact lvl
                            val lblPara = L.layoutText (book, theme, #tickLabelSizePt theme * 0.9, NONE, FontLayout.AlignCenter, lblStr)
                            val lblW = #widthPt lblPara
                            val labelPlacedForLevelR = ref false
                            val parts = List.map (fn pts =>
                              let val sPts = List.mapPartial dataToScreenOpt pts
                              in
                                if List.length sPts < 2 then Draw.Empty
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
                                          L.rotatedCenteredText (book, theme, #tickLabelSizePt theme * 0.9,
                                            #xPt il, #yPt il, #angleDeg il,
                                            if filled then #foreground theme else lineCol, #text il)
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
            | KQuiver2d ({xRange = (x0, x1), yRange = (y0, y1), grid = (nx0, ny0)}, vf) =>
                let
                  val nx = Int.max (2, Int.min (64, nx0))
                  val ny = Int.max (2, Int.min (64, ny0))
                  val dx = (x1 - x0) / Real.fromInt (nx - 1)
                  val dy = (y1 - y0) / Real.fromInt (ny - 1)
                  val cellPt = Real.min (plotW / Real.fromInt nx, plotH / Real.fromInt ny) * 0.80
                  val samples = ref ([] : (G2.point * real * real * real) list)
                  val maxMagR = ref 0.0
                  fun scanY j =
                    if j >= ny then ()
                    else
                      let val y = y0 + Real.fromInt j * dy
                          fun scanX i =
                            if i >= nx then ()
                            else
                              let
                                val x = x0 + Real.fromInt i * dx
                                val (vx, vy) = vf (x, y) handle _ => (nan, nan)
                              in
                                case (dataToScreenOpt (x, y), dataToScreenOpt (x + vx * 1.0e~4, y + vy * 1.0e~4)) of
                                  (SOME p0, SOME p1) =>
                                    let
                                      val sdx = (#x p1 - #x p0) * 1.0e4
                                      val sdy = (#y p1 - #y p0) * 1.0e4
                                      val mag = Math.sqrt (sdx * sdx + sdy * sdy)
                                    in
                                      if Real.isFinite mag andalso mag > 1.0e~12 then (
                                        samples := (p0, sdx, sdy, mag) :: !samples;
                                        if mag > !maxMagR then maxMagR := mag else ()
                                      ) else ()
                                    end
                                | _ => ();
                                scanX (i + 1)
                              end
                      in scanX 0; scanY (j + 1) end
                  val () = scanY 0
                  val scale = if !maxMagR > 1.0e~12 then cellPt / !maxMagR else 1.0
                  val arrows = List.map (fn (p0, sdx, sdy, _) =>
                    let val p1 = G2.pt (#x p0 + sdx * scale, #y p0 + sdy * scale)
                    in L.arrowNode (p0, p1, col, Real.max (0.8, lw * 0.7), Real.min (5.0, cellPt * 0.35)) end) (!samples)
                in
                  Draw.Group arrows
                end
            | KStream2d (cfg, vf) =>
                let
                  val streams = PlotContour.jobardLeferStreamlines cfg vf
                  val nodes = List.map (fn st =>
                    let
                      val lineN = polylineNodes ([#points st], col, Real.max (0.9, lw * 0.8), dash)
                      val arrNs = List.map (fn ((ax, ay), (adx, ady)) =>
                        case (dataToScreenOpt (ax, ay), dataToScreenOpt (ax + adx, ay + ady)) of
                          (SOME p0, SOME p1) =>
                            L.arrowheadAt (p0, #x p1 - #x p0, #y p1 - #y p0, col, 5.2)
                        | _ => Draw.Empty) (#arrows st)
                    in
                      Draw.Group (lineN :: arrNs)
                    end) streams
                in
                  Draw.Group nodes
                end
            | KOdeDir2d ({xRange = (x0, x1), yRange = (y0, y1), grid = (nx0, ny0)}, slopeFn) =>
                let
                  val nx = Int.max (2, Int.min (48, nx0))
                  val ny = Int.max (2, Int.min (48, ny0))
                  val dx = (x1 - x0) / Real.fromInt (nx - 1)
                  val dy = (y1 - y0) / Real.fromInt (ny - 1)
                  val halfLen = Real.min (plotW / Real.fromInt nx, plotH / Real.fromInt ny) * 0.34
                  val segs = ref ([] : G2.segment list list)
                  fun scanY j =
                    if j >= ny then ()
                    else
                      let val y = y0 + Real.fromInt j * dy
                          fun scanX i =
                            if i >= nx then ()
                            else
                              let
                                val x = x0 + Real.fromInt i * dx
                                val sl = slopeFn (x, y) handle _ => nan
                              in
                                if Real.isFinite sl then
                                  case (dataToScreenOpt (x, y), dataToScreenOpt (x + dx * 0.01, y + sl * dx * 0.01)) of
                                    (SOME p0, SOME p1) =>
                                      let
                                        val sdx = #x p1 - #x p0
                                        val sdy = #y p1 - #y p0
                                        val len = Math.sqrt (sdx * sdx + sdy * sdy)
                                      in
                                        if len > 1.0e~12 then
                                          let
                                            val ux = sdx / len * halfLen
                                            val uy = sdy / len * halfLen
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
                        case (dataToScreenOpt (ax, ay), dataToScreenOpt (ax + adx, ay + ady)) of
                          (SOME p0, SOME p1) => L.arrowheadAt (p0, #x p1 - #x p0, #y p1 - #y p0, col, 5.5)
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
                  val img = PlotContour.renderComplexDomainImage cfg f
                  val (re0, re1) = #reRange cfg
                  val (im0, im1) = #imRange cfg
                in
                  case (dataToScreenOpt (re0, im1), dataToScreenOpt (re1, im0)) of
                    (SOME tl, SOME br) =>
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
                  | _ => Draw.Empty
                end
            | KScatter pts =>
                let
                  val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 3.2))
                  val mkC = markerCode mk
                  val n = Vector.length pts
                  val tagEach = n <= 2000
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
                    if Real.isFinite s andalso s > m then s else m) 1.0 pts
                  val tagEach = n <= 2000
                  fun build (i, acc) =
                    if i >= n then List.rev acc
                    else
                      let val (x, y, s) = Vector.sub (pts, i)
                      in
                        if not (Real.isFinite s) orelse s <= 0.0 then build (i + 1, acc)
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
                      let val acc' = if List.length cur >= 2 then List.rev cur :: acc else acc
                      in List.rev acc' end
                    else
                      let val (x, y) = Vector.sub (pts, i)
                      in
                        if validForScale (xScale, x) andalso validForScale (yScale, y) then
                          splitFinite (i + 1, (x, y) :: cur, acc)
                        else
                          let val acc' = if List.length cur >= 2 then List.rev cur :: acc else acc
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
                  val clean = finitePairs pts
                  val n = Vector.length clean
                  fun buildStep (i, acc) =
                    if i >= n then List.rev acc
                    else if i = 0 then buildStep (1, [Vector.sub (clean, 0)])
                    else
                      let
                        val (_, py) = Vector.sub (clean, i - 1)
                        val (cx, cy) = Vector.sub (clean, i)
                      in
                        buildStep (i + 1, (cx, cy) :: (cx, py) :: acc)
                      end
                  val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                in
                  Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([buildStep (0, [])], col, lw, dash)}
                end
            | KRibbon rows =>
                let
                  val n = Vector.length rows
                  fun collect (i, hiAcc, loAcc) =
                    if i >= n then (List.rev hiAcc, loAcc)
                    else
                      let val r = Vector.sub (rows, i)
                      in
                        case (dataToScreenOpt (#x r, #yHi r), dataToScreenOpt (#x r, #yLo r)) of
                          (SOME pH, SOME pL) => collect (i + 1, pH :: hiAcc, pL :: loAcc)
                        | _ => collect (i + 1, hiAcc, loAcc)
                      end
                  val (hiPts, loPts) = collect (0, [], [])
                  val polyPts = hiPts @ loPts
                in
                  if List.length polyPts >= 3 then
                    Draw.Fill {
                      contours = P.polygon (Vector.fromList polyPts),
                      rule = Draw.NonZero,
                      paint = Draw.Solid (Color.withAlpha 0.30 fillCol)
                    }
                  else Draw.Empty
                end
            | KErrorBars rows =>
                let
                  val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 3.0))
                  val mc = markerCode mk
                  val n = Vector.length rows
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
                              val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = #x r, y = #y r})
                              val item = Draw.Tagged {id = tid, role = "point2d", child = Draw.Group [stem, capLo, capHi, dot]}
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
                  let
                    val y0 = intercept + slope * xLo
                    val y1 = intercept + slope * xHi
                  in
                    case (dataToScreenOpt (xLo, y0), dataToScreenOpt (xHi, y1)) of
                      (SOME p0, SOME p1) => L.lineSegNode (p0, p1, col, lw, dash)
                    | _ => Draw.Empty
                  end
                else Draw.Empty
            | KTextAnnot {x, y, text} =>
                (case dataToScreenOpt (x, y) of
                   SOME sp =>
                     let
                       val para = L.layoutText (book, theme, #axisLabelSizePt theme, NONE, FontLayout.AlignLeft, text)
                       val txtCol = Option.getOpt (#color style, #foreground theme)
                     in
                       L.textNode (G2.pt (#x sp, #y sp - #heightPt para * 0.5), para, txtCol)
                     end
                 | NONE => Draw.Empty)
            | KHistogram ({bins, density}, xs) =>
                (case safeHistogram (bins, xs) of
                   NONE => Draw.Empty
                 | SOME h =>
                     let
                       val es = #edges h
                       val nBins = Vector.length (#counts h)
                       val base = barBaselineY ()
                       val barNodes = List.tabulate (nBins, fn i =>
                         let
                           val e0 = Vector.sub (es, i)
                           val e1 = Vector.sub (es, i + 1)
                           val v = if density then Vector.sub (#densities h, i) else Real.fromInt (Vector.sub (#counts h, i))
                         in
                           case (dataToScreenOpt (e0, v), dataToScreenOpt (e1, base)) of
                             (SOME pTL, SOME pBR) =>
                               let
                                 val bx : G2.box = {
                                   minX = Real.min (#x pTL, #x pBR),
                                   maxX = Real.max (#x pTL, #x pBR),
                                   minY = Real.min (#y pTL, #y pBR),
                                   maxY = Real.max (#y pTL, #y pBR)
                                 }
                                 val cat = fmtCompact e0 ^ ".." ^ fmtCompact e1
                                 val tid = allocTag (HitBar {panelId = panelId, series = seriesName, category = cat, value = v})
                                 val rectN = Draw.FillAndStroke {
                                   contours = P.rect bx,
                                   rule = Draw.NonZero,
                                   fill = Draw.Solid (Color.withAlpha 0.72 fillCol),
                                   style = L.strokeStyle (0.65, []),
                                   stroke = Draw.Solid (#panelBackground theme)
                                 }
                               in
                                 Draw.Tagged {id = tid, role = "bar", child = rectN}
                               end
                           | _ => Draw.Empty
                         end)
                     in
                       Draw.Group barNodes
                     end)
            | KFreqPoly ({bins, density}, xs) =>
                (case safeHistogram (bins, xs) of
                   NONE => Draw.Empty
                 | SOME h =>
                     let
                       val es = #edges h
                       val nBins = Vector.length (#counts h)
                       val pts = List.tabulate (nBins, fn i =>
                         let
                           val mid = 0.5 * (Vector.sub (es, i) + Vector.sub (es, i + 1))
                           val v = if density then Vector.sub (#densities h, i) else Real.fromInt (Vector.sub (#counts h, i))
                         in (mid, v) end)
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([pts], col, lw, dash)}
                     end)
            | KKde ({bandwidth, filled}, xs) =>
                (case safeKde1d (bandwidth, 192, NONE, xs) of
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
                             if List.length sPts >= 3 then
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
                     end)
            | KKde2dContour ({grid = (gx, gy), levels, filled}, (xs, ys)) =>
                let val (cx, cy) = finiteXYPair (xs, ys)
                in
                  if Vector.length cx < 2 then Draw.Empty
                  else
                    (let
                       val k2 = Stats.kde2d {
                         gridX = Int.max (8, Int.min (128, gx)),
                         gridY = Int.max (8, Int.min (128, gy)),
                         xRange = NONE, yRange = NONE
                       } (cx, cy)
                       val nX = Vector.length (#xs k2)
                       val nY = Vector.length (#ys k2)
                       val zMax = Vector.foldl Real.max 0.0 (#z k2)
                       val g : PlotContour.grid2d = {
                         nx = nX - 1, ny = nY - 1,
                         x0 = Vector.sub (#xs k2, 0), x1 = Vector.sub (#xs k2, nX - 1),
                         y0 = Vector.sub (#ys k2, 0), y1 = Vector.sub (#ys k2, nY - 1),
                         values = #z k2,
                         zMin = 0.0, zMax = zMax, hasFinite = zMax > 0.0
                       }
                       val nLvls = Int.max (2, Int.min (24, levels))
                       val cs = PlotScale.Sequential cmap
                       val bandNs =
                         if not filled then []
                         else List.tabulate (nLvls, fn k =>
                           let
                             val lo = (Real.fromInt k / Real.fromInt nLvls) * zMax
                             val hi = (Real.fromInt (k + 1) / Real.fromInt nLvls) * zMax
                             val bCol = PlotScale.sampleColor (cs, (0.0, zMax)) (0.5 * (lo + hi))
                             val polys = PlotContour.filledBandPolygons (g, lo, hi)
                             val contours = List.concat (List.map (fn pts =>
                               let val sPts = List.mapPartial dataToScreenOpt pts
                               in if List.length sPts >= 3 then P.polygon (Vector.fromList sPts) else [] end) polys)
                           in
                             if List.null contours then Draw.Empty
                             else Draw.Fill {contours = contours, rule = Draw.NonZero, paint = Draw.Solid bCol}
                           end)
                       val lineNs = List.tabulate (nLvls - 1, fn k =>
                         let
                           val lvl = (Real.fromInt (k + 1) / Real.fromInt nLvls) * zMax
                           val lCol = PlotScale.sampleColor (cs, (0.0, zMax)) lvl
                         in
                           polylineNodes (PlotContour.contourLines (g, lvl), lCol, Real.max (0.7, lw * 0.7), dash)
                         end)
                     in
                       Draw.Group (bandNs @ lineNs)
                     end handle _ => Draw.Empty)
                end
            | KHexbin ({bins}, pts) =>
                let
                  val hb = computeHexbins (bins, pts)
                  val cs = PlotScale.Sequential cmap
                  val maxC = Real.fromInt (#maxCount hb)
                  val hexNodes = List.map (fn cell =>
                    let
                      val hCol = PlotScale.sampleColor (cs, (0.0, maxC)) (Real.fromInt (#count cell))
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
                  val halfW = 0.28
                  val capW = 0.14
                  val fg = #foreground theme
                  val nodes = List.tabulate (List.length groups, fn i =>
                    let
                      val (catName, xs) = List.nth (groups, i)
                      val gCol = Option.getOpt (#fillColor style, paletteColor (theme, i))
                      val cx = Real.fromInt i
                    in
                      case safeBoxplot xs of
                        NONE => Draw.Empty
                      | SOME bp =>
                          let
                            val tid = allocTag (HitBoxplot {panelId = panelId, category = catName, stats = bp})
                            val boxPts =
                              if notched andalso #notchHi bp > #notchLo bp then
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
                            val medW = if notched then halfW * 0.55 else halfW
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
                    end)
                in
                  Draw.Group nodes
                end
            | KViolin ({showBoxplot}, groups) =>
                let
                  val fg = #foreground theme
                  val nodes = List.tabulate (List.length groups, fn i =>
                    let
                      val (_, xs) = List.nth (groups, i)
                      val gCol = Option.getOpt (#fillColor style, paletteColor (theme, i))
                      val cx = Real.fromInt i
                    in
                      case safeKde1d (Stats.Silverman, 80, NONE, xs) of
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
                            val bodyN =
                              if List.length sPoly >= 4 then
                                Draw.FillAndStroke {
                                  contours = P.polygon (Vector.fromList sPoly),
                                  rule = Draw.NonZero,
                                  fill = Draw.Solid (Color.withAlpha 0.65 gCol),
                                  style = L.strokeStyle (0.9, []),
                                  stroke = Draw.Solid fg
                                }
                              else Draw.Empty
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
                          in
                            Draw.Group [bodyN, innerBp]
                          end
                    end)
                in
                  Draw.Group nodes
                end
            | KRidgeline ({overlap}, groups) =>
                let
                  val ov = Real.max (0.0, Real.min (2.5, if Real.isFinite overlap then overlap else 0.5))
                  val k = List.length groups
                  val fg = #foreground theme
                  (* Paint top-most ridge (highest index) first so lower ridges cleanly overlap *)
                  val idxs = List.rev (List.tabulate (k, fn i => i))
                  val nodes = List.map (fn i =>
                    let
                      val (_, xs) = List.nth (groups, i)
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
                              if List.length sPoly >= 3 then
                                Draw.Fill {
                                  contours = P.polygon (Vector.fromList sPoly),
                                  rule = Draw.NonZero,
                                  paint = Draw.Solid (Color.withAlpha 0.82 gCol)
                                }
                              else Draw.Empty,
                              if List.length sLine >= 2 then
                                Draw.Stroke {
                                  contours = P.polyline (Vector.fromList sLine),
                                  style = L.strokeStyle (1.0, []),
                                  paint = Draw.Solid fg
                                }
                              else Draw.Empty
                            ]
                          end
                    end) idxs
                in
                  Draw.Group nodes
                end
            | KStripJitter ({seed}, groups) =>
                let
                  val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 2.6))
                  val mc = markerCode mk
                  val stR = ref (Random.fromSeed (Word64.+ (Word64.fromInt (Int.abs seed + 1), 0wx9e3779b97f4a7c15)))
                  val nodes = List.tabulate (List.length groups, fn gi =>
                    let
                      val (gName, xs) = List.nth (groups, gi)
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
                                  val tid = allocTag (HitPoint2d {panelId = panelId, series = gName, index = j, x = x, y = y})
                                in build (j + 1, Draw.Tagged {id = tid, role = "point2d", child = mN} :: acc) end
                          end
                    in Draw.Group (build (0, [])) end)
                in
                  Draw.Group nodes
                end
            | KBar items =>
                let
                  val base = barBaselineY ()
                  val halfW = 0.36
                  val nodes = List.tabulate (List.length items, fn i =>
                    let
                      val (cat, v) = List.nth (items, i)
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
                                stroke = Draw.Solid (#foreground theme)
                              }
                            in Draw.Tagged {id = tid, role = "bar", child = rN} end
                        | _ => Draw.Empty
                    end)
                in
                  Draw.Group nodes
                end
            | KGroupedBar groups =>
                let
                  val base = barBaselineY ()
                  val sNames = uniqueStrings (List.concat (List.map (fn (_, ps) => List.map #1 ps) groups))
                  val nSeries = Int.max (1, List.length sNames)
                  val groupW = 0.76
                  val barW = groupW / Real.fromInt nSeries
                  fun seriesIdx name =
                    let
                      fun find (_, []) = 0
                        | find (k, s :: ss) = if s = name then k else find (k + 1, ss)
                    in find (0, sNames) end
                  val nodes = List.concat (List.tabulate (List.length groups, fn ci =>
                    let
                      val (cat, pairs) = List.nth (groups, ci)
                      val leftStart = Real.fromInt ci - 0.5 * groupW
                    in
                      List.map (fn (sn, v) =>
                        if not (Real.isFinite v) then Draw.Empty
                        else
                          let
                            val si = seriesIdx sn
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
                                  val tid = allocTag (HitBar {panelId = panelId, series = sn, category = cat, value = v})
                                in
                                  Draw.Tagged {
                                    id = tid, role = "bar",
                                    child = Draw.FillAndStroke {
                                      contours = P.rect bx, rule = Draw.NonZero,
                                      fill = Draw.Solid (Color.withAlpha 0.85 sCol),
                                      style = L.strokeStyle (0.5, []),
                                      stroke = Draw.Solid (#panelBackground theme)
                                    }
                                  }
                                end
                            | _ => Draw.Empty
                          end) pairs
                    end))
                in
                  Draw.Group nodes
                end
            | KStackedBar groups =>
                let
                  val sNames = uniqueStrings (List.concat (List.map (fn (_, ps) => List.map #1 ps) groups))
                  fun seriesIdx name =
                    let
                      fun find (_, []) = 0
                        | find (k, s :: ss) = if s = name then k else find (k + 1, ss)
                    in find (0, sNames) end
                  val halfW = 0.36
                  val nodes = List.concat (List.tabulate (List.length groups, fn ci =>
                    let
                      val (cat, pairs) = List.nth (groups, ci)
                      val cx = Real.fromInt ci
                      val posTop = ref 0.0
                      val negBot = ref 0.0
                    in
                      List.map (fn (sn, v) =>
                        if not (Real.isFinite v) then Draw.Empty
                        else
                          let
                            val si = seriesIdx sn
                            val (y0, y1) =
                              if v >= 0.0 then
                                let val a = !posTop; val b = a + v in posTop := b; (a, b) end
                              else
                                let val a = !negBot; val b = a + v in negBot := b; (b, a) end
                            val sCol = paletteColor (theme, si)
                          in
                            case (dataToScreenOpt (cx - halfW, y1), dataToScreenOpt (cx + halfW, y0)) of
                              (SOME a, SOME b) =>
                                let
                                  val bx : G2.box = {
                                    minX = Real.min (#x a, #x b), maxX = Real.max (#x a, #x b),
                                    minY = Real.min (#y a, #y b), maxY = Real.max (#y a, #y b)
                                  }
                                  val tid = allocTag (HitBar {panelId = panelId, series = sn, category = cat, value = v})
                                in
                                  Draw.Tagged {
                                    id = tid, role = "bar",
                                    child = Draw.FillAndStroke {
                                      contours = P.rect bx, rule = Draw.NonZero,
                                      fill = Draw.Solid (Color.withAlpha 0.85 sCol),
                                      style = L.strokeStyle (0.5, []),
                                      stroke = Draw.Solid (#panelBackground theme)
                                    }
                                  }
                                end
                            | _ => Draw.Empty
                          end) pairs
                    end))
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
                       val sPts = (xLo, 0.0) :: stepPts (0, []) @ [(xHi, 1.0)]
                       val ribbonN =
                         if not showConfidence95 then Draw.Empty
                         else
                           let
                             val hiPts = List.mapPartial (fn (x, p) => dataToScreenOpt (x, Real.min (1.0, p + band))) sPts
                             val loPts = List.rev (List.mapPartial (fn (x, p) => dataToScreenOpt (x, Real.max (0.0, p - band))) sPts)
                             val poly = hiPts @ loPts
                           in
                             if List.length poly >= 3 then
                               Draw.Fill {
                                 contours = P.polygon (Vector.fromList poly),
                                 rule = Draw.NonZero,
                                 paint = Draw.Solid (Color.withAlpha 0.22 fillCol)
                               }
                             else Draw.Empty
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ribbonN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([sPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KQqNorm ({showEnvelope95}, xs) =>
                let val clean = finiteReals xs
                in
                  if Vector.length clean < 2 then Draw.Empty
                  else
                    (let
                       val qq = Stats.qqNormal clean
                       val n = Vector.length (#theoretical qq)
                       val (mk, rad) = Option.getOpt (#marker style, (MarkerCircle, 2.8))
                       val mc = markerCode mk
                       val envN =
                         if not showEnvelope95 then Draw.Empty
                         else
                           let
                             val hiPts = List.mapPartial (fn i =>
                               dataToScreenOpt (Vector.sub (#theoretical qq, i), Vector.sub (#ci95Hi qq, i))) (List.tabulate (n, fn i => i))
                             val loPts = List.rev (List.mapPartial (fn i =>
                               dataToScreenOpt (Vector.sub (#theoretical qq, i), Vector.sub (#ci95Lo qq, i))) (List.tabulate (n, fn i => i)))
                             val poly = hiPts @ loPts
                           in
                             if List.length poly >= 3 then
                               Draw.Fill {
                                 contours = P.polygon (Vector.fromList poly),
                                 rule = Draw.NonZero,
                                 paint = Draw.Solid (Color.withAlpha 0.20 fillCol)
                               }
                             else Draw.Empty
                           end
                       val refLine =
                         let
                           val t0 = Vector.sub (#theoretical qq, 0)
                           val t1 = Vector.sub (#theoretical qq, n - 1)
                           val y0 = #intercept qq + #slope qq * t0
                           val y1 = #intercept qq + #slope qq * t1
                         in
                           case (dataToScreenOpt (t0, y0), dataToScreenOpt (t1, y1)) of
                             (SOME a, SOME b) => L.lineSegNode (a, b, Color.withAlpha 0.75 (#foreground theme), 1.0, [4.0, 3.0])
                           | _ => Draw.Empty
                         end
                       val dotNs = List.tabulate (n, fn i =>
                         let
                           val tx = Vector.sub (#theoretical qq, i)
                           val sy = Vector.sub (#sample qq, i)
                         in
                           case dataToScreenOpt (tx, sy) of
                             SOME sp =>
                               let
                                 val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = tx, y = sy})
                               in Draw.Tagged {id = tid, role = "point2d", child = L.markerNode (mc, sp, rad, col, #panelBackground theme, 0.5)} end
                           | NONE => Draw.Empty
                         end)
                     in
                       Draw.Group (envN :: refLine :: dotNs)
                     end handle _ => Draw.Empty)
                end
            | KQqDist (d, xs) =>
                let val clean = finiteReals xs
                in
                  if Vector.length clean < 2 then Draw.Empty
                  else
                    (let
                       val qq = Stats.qqDist d clean
                       val n = Vector.length (#theoretical qq)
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
                             (SOME a, SOME b) => L.lineSegNode (a, b, Color.withAlpha 0.75 (#foreground theme), 1.0, [4.0, 3.0])
                           | _ => Draw.Empty
                         end
                       val dotNs = List.tabulate (n, fn i =>
                         let
                           val tx = Vector.sub (#theoretical qq, i)
                           val sy = Vector.sub (#sample qq, i)
                         in
                           case dataToScreenOpt (tx, sy) of
                             SOME sp =>
                               let
                                 val tid = allocTag (HitPoint2d {panelId = panelId, series = seriesName, index = i, x = tx, y = sy})
                               in Draw.Tagged {id = tid, role = "point2d", child = L.markerNode (mc, sp, rad, col, #panelBackground theme, 0.5)} end
                           | NONE => Draw.Empty
                         end)
                     in
                       Draw.Group (refLine :: dotNs)
                     end handle _ => Draw.Empty)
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
                       val gridXs = List.tabulate (m + 1, fn i => xA + Real.fromInt i * (xB - xA) / Real.fromInt m)
                       val preds = List.map (fn x => (x, #predict fit x)) gridXs
                       val meanPts = List.map (fn (x, pr) => (x, #mean pr)) preds
                       val ciN =
                         if not showCi95 then Draw.Empty
                         else
                           let
                             val hi = List.mapPartial (fn (x, pr) => dataToScreenOpt (x, #ci95Hi pr)) preds
                             val lo = List.rev (List.mapPartial (fn (x, pr) => dataToScreenOpt (x, #ci95Lo pr)) preds)
                             val poly = hi @ lo
                           in
                             if List.length poly >= 3 then
                               Draw.Fill {
                                 contours = P.polygon (Vector.fromList poly),
                                 rule = Draw.NonZero,
                                 paint = Draw.Solid (Color.withAlpha 0.22 fillCol)
                               }
                             else Draw.Empty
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
                       val gridXs = List.tabulate (m + 1, fn i => xA + Real.fromInt i * (xB - xA) / Real.fromInt m)
                       val preds = List.map (fn x => (x, #predict fit x)) gridXs
                       val meanPts = List.map (fn (x, pr) => (x, #mean pr)) preds
                       val ciN =
                         if not showCi95 then Draw.Empty
                         else
                           let
                             val hi = List.mapPartial (fn (x, pr) => dataToScreenOpt (x, #ci95Hi pr)) preds
                             val lo = List.rev (List.mapPartial (fn (x, pr) => dataToScreenOpt (x, #ci95Lo pr)) preds)
                             val poly = hi @ lo
                           in
                             if List.length poly >= 3 then
                               Draw.Fill {
                                 contours = P.polygon (Vector.fromList poly),
                                 rule = Draw.NonZero,
                                 paint = Draw.Solid (Color.withAlpha 0.22 fillCol)
                               }
                             else Draw.Empty
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ciN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([meanPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KSmoothLoess ({span, degree, showCi95}, pts) =>
                let
                  val clean = finitePairs pts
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
                       val gridXs = List.tabulate (m + 1, fn i => xA + Real.fromInt i * (xB - xA) / Real.fromInt m)
                       val preds = List.map (fn x => (x, #eval fit x)) gridXs
                       val meanPts = List.map (fn (x, pr) => (x, #mean pr)) preds
                       val ciN =
                         if not showCi95 then Draw.Empty
                         else
                           let
                             val hi = List.mapPartial (fn (x, pr) => dataToScreenOpt (x, #mean pr + 1.96 * #se pr)) preds
                             val lo = List.rev (List.mapPartial (fn (x, pr) => dataToScreenOpt (x, #mean pr - 1.96 * #se pr)) preds)
                             val poly = hi @ lo
                           in
                             if List.length poly >= 3 then
                               Draw.Fill {
                                 contours = P.polygon (Vector.fromList poly),
                                 rule = Draw.NonZero,
                                 paint = Draw.Solid (Color.withAlpha 0.22 fillCol)
                               }
                             else Draw.Empty
                           end
                       val tid = allocTag (HitCurve2d {panelId = panelId, series = seriesName})
                     in
                       Draw.Group [ciN, Draw.Tagged {id = tid, role = "curve2d", child = polylineNodes ([meanPts], col, lw, dash)}]
                     end handle _ => Draw.Empty)
                end
            | KHeatmap ({annotate, ...}, mat) =>
                let
                  val nRows = Int.min (256, Vector.length mat)
                  val nCols = if nRows = 0 then 0 else Int.min (256, Vector.length (Vector.sub (mat, 0)))
                  val (zLo, zHi) =
                    case !needColorbarR of
                      SOME cb => (#zMin cb, #zMax cb)
                    | NONE => (0.0, 1.0)
                  val cs = PlotScale.Sequential cmap
                  val cellNs = List.concat (List.tabulate (nRows, fn r =>
                    let val rowV = Vector.sub (mat, r)
                    in
                      List.tabulate (Int.min (nCols, Vector.length rowV), fn c =>
                        let
                          val v = Vector.sub (rowV, c)
                          val cCol = PlotScale.sampleColor (cs, (zLo, zHi)) v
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
                                      val sz = Real.min (#tickLabelSizePt theme, Real.min ((#maxX bx - #minX bx) * 0.32, (#maxY bx - #minY bx) * 0.45))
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
                        end)
                    end))
                in
                  Draw.Group cellNs
                end
            | KCorrMatrix ({annotate, ...}, series) =>
                let
                  val nVar = Int.min (32, Vector.length series)
                  val cm = Option.getOpt (#colormap style, ColorPalette.coolwarm)
                  val cs = PlotScale.Diverging {cmap = cm, pivot = 0.0}
                  val cellNs = List.concat (List.tabulate (nVar, fn r =>
                    List.tabulate (nVar, fn c =>
                      let
                        val corr =
                          if r = c then 1.0
                          else
                            let val (xa, xb) = finiteXYPair (Vector.sub (series, r), Vector.sub (series, c))
                            in
                              if Vector.length xa < 2 then 0.0
                              else (Stats.corPearson (xa, xb) handle _ => 0.0)
                            end
                        val cCol = PlotScale.sampleColor (cs, (~1.0, 1.0)) corr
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
                                    val sz = Real.min (#tickLabelSizePt theme, Real.min ((#maxX bx - #minX bx) * 0.30, (#maxY bx - #minY bx) * 0.45))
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
                  val hNode =
                    case safeHistogram (Stats.FreedmanDiaconis, xs) of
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

      val dataNodes =
        List.tabulate (List.length (#layers p), fn i => renderLayer (i, List.nth (#layers p, i)))

      (* ---- Panel Background, Gridlines, Spines, Ticks & Labels ---- *)
      val fg = #foreground theme
      val panelBgNode = Draw.Fill {
        contours = P.rect plotBox,
        rule = Draw.NonZero,
        paint = Draw.Solid (#panelBackground theme)
      }

      fun xGridAndTicks () : Draw.node list * Draw.node list =
        let
          fun one (tk : PlotScale.tick, (grids, ticks)) =
            case dataToScreenOpt (#value tk, yLo) of
              NONE => (grids, ticks)
            | SOME sp =>
                let val px = #x sp
                in
                  if px < plotMinX - 0.5 orelse px > plotMaxX + 0.5 then (grids, ticks)
                  else if #major tk then
                    let
                      val gLine =
                        if #showMajorGrid theme then
                          L.lineSegNode (G2.pt (px, plotMinY), G2.pt (px, plotMaxY), #gridColor theme, 0.6, [])
                        else Draw.Empty
                      val tMark = L.lineSegNode (G2.pt (px, plotMaxY), G2.pt (px, plotMaxY + 4.0), fg, 0.75, [])
                      val tLbl = L.centeredTextAtTop (book, theme, #tickLabelSizePt theme, px, plotMaxY + 6.0, fg, #label tk)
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
          fun one (tk : PlotScale.tick, (grids, ticks)) =
            case dataToScreenOpt (xLo, #value tk) of
              NONE => (grids, ticks)
            | SOME sp =>
                let val py = #y sp
                in
                  if py < plotMinY - 0.5 orelse py > plotMaxY + 0.5 then (grids, ticks)
                  else if #major tk then
                    let
                      val gLine =
                        if #showMajorGrid theme then
                          L.lineSegNode (G2.pt (plotMinX, py), G2.pt (plotMaxX, py), #gridColor theme, 0.6, [])
                        else Draw.Empty
                      val tMark = L.lineSegNode (G2.pt (plotMinX, py), G2.pt (plotMinX - 4.0, py), fg, 0.75, [])
                      val tLbl = L.rightAlignedTextMid (book, theme, #tickLabelSizePt theme, plotMinX - 6.0, py, fg, #label tk)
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
                               safeH - #heightPt xp - 5.0), xp, fg)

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
        background = SOME (#background theme),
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
      (scene, view)
    end

  (* ---- Compile 3D Plot ---- *)

  fun compilePlot3d (book : FontBook.t, p : plot3d, panelId : int,
                     nextTagR : int ref,
                     hitsAccR : (int * hit_target) list ref,
                     overrideSizePt : (real * real) option)
                    : Draw.scene * panel3d_view =
    let
      val theme = #theme p
      val (rawW, rawH) =
        case overrideSizePt of
          SOME sz => sz
        | NONE =>
            (case #sizePt p of
               SOME sz => sz
             | NONE => (#widthPt theme, #heightPt theme))
      val safeW =
        if Real.isFinite rawW andalso rawW > 0.0 then Real.max (80.0, Real.min (16384.0, rawW))
        else #widthPt theme
      val safeH =
        if Real.isFinite rawH andalso rawH > 0.0 then Real.max (60.0, Real.min (16384.0, rawH))
        else #heightPt theme

      fun allocTag (target : hit_target) : int =
        let val id = !nextTagR
        in nextTagR := id + 1; hitsAccR := (id, target) :: !hitsAccR; id end

      (* Pre-sample curves/trajectories and discover global 3D dataBox *)
      val bbR = ref G3.emptyBox3
      fun addPt3 pt = if Plot3dHelper.isFinitePt3 pt then bbR := G3.expandBox3 (!bbR, pt) else ()

      datatype prepared3d =
          P3Curve of G3.point3 vector list
        | P3Surface of {xRange : real * real, yRange : real * real, grid : int * int, wireframe : bool, floorContours : bool} * (real * real -> real)
        | P3ParamSurf of {uRange : real * real, vRange : real * real, grid : int * int, wireframe : bool} * (real * real -> G3.point3)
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
                  val g = PlotContour.evalGrid {xRange = #xRange cfg, yRange = #yRange cfg, grid = (24, 24)} f
                  val (x0, x1) = #xRange cfg
                  val (y0, y1) = #yRange cfg
                in
                  addPt3 (G3.pt3 (x0, y0, #zMin g));
                  addPt3 (G3.pt3 (x1, y1, #zMax g));
                  P3Surface (cfg, f)
                end
            | KParametricSurface3d (cfg, f) =>
                let
                  val (u0, u1) = #uRange cfg
                  val (v0, v1) = #vRange cfg
                  fun scan (i, j) =
                    if j > 16 then ()
                    else if i > 16 then scan (0, j + 1)
                    else (
                      addPt3 (f (u0 + Real.fromInt i * (u1 - u0) / 16.0,
                                 v0 + Real.fromInt j * (v1 - v0) / 16.0)
                              handle _ => G3.pt3 (nan, nan, nan));
                      scan (i + 1, j)
                    )
                in scan (0, 0); P3ParamSurf (cfg, f) end
            | KComplexSurface3d (cfg, f) =>
                let
                  val (r0, r1) = #reRange cfg
                  val (i0, i1) = #imRange cfg
                  val cap = if Real.isFinite (#maxModulus cfg) andalso #maxModulus cfg > 0.0 then #maxModulus cfg else 5.0
                in
                  addPt3 (G3.pt3 (r0, i0, 0.0));
                  addPt3 (G3.pt3 (r1, i1, cap));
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
            if Real.isFinite a andalso Real.isFinite b andalso a < b then (a, b)
            else (lo, hi)
        | NONE => (lo, hi)
      val (bx0, bx1) = overrideLim (#xLim p, #minX rawDataBox, #maxX rawDataBox)
      val (by0, by1) = overrideLim (#yLim p, #minY rawDataBox, #maxY rawDataBox)
      val (bz0, bz1) = overrideLim (#zLim p, #minZ rawDataBox, #maxZ rawDataBox)
      val dataBox = {minX = bx0, maxX = bx1, minY = by0, maxY = by1, minZ = bz0, maxZ = bz1}

      val titlePara =
        case #title p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #titleSizePt theme, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val subPara =
        case #subtitle p of
          SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #axisLabelSizePt theme, SOME (safeW - 24.0), FontLayout.AlignCenter, t)) else NONE
        | NONE => NONE
      val titleH = case titlePara of SOME tp => #heightPt tp + 6.0 | NONE => 0.0
      val subH = case subPara of SOME sp => #heightPt sp + 6.0 | NONE => 0.0
      val topOffset = if titleH + subH > 0.0 then 6.0 + titleH + subH else 4.0

      (* Collect legend entries sequentially without List.nth *)
      val legEntriesRev : L.legend_entry list ref = ref []
      val wireCol = Color.withAlpha 0.35 (#foreground theme)
      fun buildPrepared ([], _, acc) = List.rev acc
        | buildPrepared ((prep, style) :: rest, idx, acc) =
            let
              val col = Option.getOpt (#color style, paletteColor (theme, idx))
              val cmap = Option.getOpt (#colormap style, #colormap theme)
              val opac = L.clamp01 (Option.getOpt (#opacity style, 0.94))
              val seriesName = Option.getOpt (#label style, "series3d-" ^ Int.toString idx)
              val () =
                case #label style of
                  NONE => ()
                | SOME lbl =>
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
                      legEntriesRev := {
                        label = lbl,
                        color = col,
                        dash = [],
                        isPatch = isPatch,
                        markerCode = mkCode,
                        tagId = ltid
                      } :: !legEntriesRev
                    end
              val node =
                case prep of
                  P3Curve runs =>
                    Draw3d.Group3d (List.map (fn pts =>
                      Draw3d.Polyline3d {
                        points = Vector.map (Plot3dHelper.normPt dataBox) pts,
                        color = col, widthPt = #lineWidthPt theme, dash = []
                      }) runs)
                | P3Surface (cfg, f) =>
                    let val tid = allocTag (HitSurface3d {panelId = panelId, series = seriesName})
                    in
                      Plot3dHelper.buildSurface3d {
                        xRange = #xRange cfg, yRange = #yRange cfg, grid = #grid cfg,
                        wireframe = #wireframe cfg, floorContours = #floorContours cfg,
                        cmap = cmap, opacity = opac, dataBox = dataBox,
                        wireColor = wireCol, tagId = tid, f = f
                      }
                    end
                | P3ParamSurf (cfg, f) =>
                    let val tid = allocTag (HitSurface3d {panelId = panelId, series = seriesName})
                    in
                      Plot3dHelper.buildParametricSurface3d {
                        uRange = #uRange cfg, vRange = #vRange cfg, grid = #grid cfg,
                        wireframe = #wireframe cfg, cmap = cmap, opacity = opac,
                        dataBox = dataBox, wireColor = wireCol, tagId = tid, f = f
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
                          val clean = List.mapPartial (fn i =>
                            let val pt = Vector.sub (pts, i)
                            in if Plot3dHelper.isFinitePt3 pt then SOME (Plot3dHelper.normPt dataBox pt, col, 2.5) else NONE end)
                            (List.tabulate (n, fn i => i))
                        in Draw3d.Points3d {points = Vector.fromList clean} end
                    end
                | P3Quiver (cfg, f) =>
                    Plot3dHelper.buildQuiver3d {box = #box cfg, grid = #grid cfg, color = col, dataBox = dataBox, f = f}
                | P3OdeTraj trajs =>
                    Draw3d.Group3d (List.map (fn pts =>
                      Draw3d.Polyline3d {
                        points = Vector.map (Plot3dHelper.normPt dataBox) pts,
                        color = col, widthPt = #lineWidthPt theme * 0.9, dash = []
                      }) trajs)
            in
              buildPrepared (rest, idx + 1, node :: acc)
            end
      val layerNodes3d = buildPrepared (prepared, 0, [])
      val legEntries = List.rev (!legEntriesRev)
      val (legBoxW, legBoxH, legMeasured) =
        if #legend p = LegendNone orelse List.null legEntries then (0.0, 0.0, [])
        else L.measureLegend (book, theme, legEntries)
      val outsideRight = (#legend p = LegendOutsideRight) andalso not (List.null legMeasured)
      val vpW = if outsideRight then Real.max (60.0, safeW - legBoxW - 14.0) else safeW
      val vpH = Real.max (40.0, safeH - topOffset)
      val aspect = vpW / vpH
      val camCfg = #cameraCfg p
      val dist = if Real.isFinite (#distance camCfg) andalso #distance camCfg > 0.5 then #distance camCfg else 4.2
      val camera = G3.orbitCamera {
        target = G3.origin3,
        distance = dist,
        azimuthDeg = if Real.isFinite (#azimuthDeg camCfg) then #azimuthDeg camCfg else 42.0,
        elevationDeg = if Real.isFinite (#elevationDeg camCfg) then #elevationDeg camCfg else 28.0,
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

      val proj2d = Draw3d.projectTo2d (#hsr p) sc3d
      val shifted3d = Draw.translate (0.0, topOffset) (#root proj2d)
      val titleNode =
        case titlePara of
          NONE => Draw.Empty
        | SOME tp =>
            Draw.Tagged {
              id = ~1, role = "title",
              child = L.textNode (G2.pt (0.5 * (safeW - #widthPt tp), 6.0), tp, #foreground theme)
            }
      val subNode =
        case subPara of
          NONE => Draw.Empty
        | SOME sp =>
            Draw.Tagged {
              id = ~1, role = "subtitle",
              child = L.textNode (G2.pt (0.5 * (safeW - #widthPt sp), 6.0 + titleH), sp, #foreground theme)
            }
      val legNode =
        if List.null legMeasured then Draw.Empty
        else
          let
            val margin = 8.0
            val orig =
              case #legend p of
                LegendOutsideRight => G2.pt (vpW + 6.0, topOffset + margin)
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
        background = SOME (#background theme),
        root = Draw.Group [shifted3d, titleNode, subNode, legNode]
      }

      val view3 : panel3d_view = {
        panelId = panelId,
        screenRectPt = {minX = 0.0, minY = topOffset, maxX = vpW, maxY = topOffset + vpH},
        camera = camera,
        dataBox = dataBox
      }
    in
      (scene, view3)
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

  fun compileRec (book : FontBook.t, fig : figure,
                  nextPanelR : int ref, nextTagR : int ref,
                  p2AccR : panel2d_view list ref,
                  p3AccR : panel3d_view list ref,
                  hitsAccR : (int * hit_target) list ref,
                  overrideSizePt : (real * real) option) : Draw.scene =
    case fig of
      Fig2d p =>
        let
          val pid = !nextPanelR
          val () = nextPanelR := pid + 1
          val (sc, v2) = compilePlot2d (book, p, pid, nextTagR, hitsAccR, overrideSizePt)
          val () = p2AccR := v2 :: !p2AccR
        in sc end
    | Fig3d p =>
        let
          val pid = !nextPanelR
          val () = nextPanelR := pid + 1
          val (sc, v3) = compilePlot3d (book, p, pid, nextTagR, hitsAccR, overrideSizePt)
          val () = p3AccR := v3 :: !p3AccR
        in sc end
    | FigGrid {rows, cols, gapPt, cells} =>
        let
          val rN = Int.max (1, Int.min (16, rows))
          val cN = Int.max (1, Int.min (16, cols))
          val cellOverride =
            case overrideSizePt of
              SOME (w, h) =>
                SOME (Real.max (60.0, (w - gapPt * Real.fromInt (cN - 1)) / Real.fromInt cN),
                      Real.max (50.0, (h - gapPt * Real.fromInt (rN - 1)) / Real.fromInt rN))
            | NONE => NONE

          (* Compile each cell independently collecting its own panels so we can shift them *)
          val compiledCells = List.map (fn f =>
            let
              val subP2 = ref ([] : panel2d_view list)
              val subP3 = ref ([] : panel3d_view list)
              val sc = compileRec (book, f, nextPanelR, nextTagR, subP2, subP3, hitsAccR, cellOverride)
            in
              (sc, List.rev (!subP2), List.rev (!subP3))
            end) cells

          val cellArr = Array.fromList compiledCells
          val nCells = Array.length cellArr

          (* Compute max width per column and max height per row *)
          val colW = Array.array (cN, 120.0)
          val rowH = Array.array (rN, 90.0)
          fun measureIdx k =
            if k >= nCells then ()
            else
              let
                val r = k div cN
                val c = k mod cN
                val (sc, _, _) = Array.sub (cellArr, k)
                val cw = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 120.0
                val ch = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 90.0
              in
                if r < rN andalso c < cN then (
                  if cw > Array.sub (colW, c) then Array.update (colW, c, cw) else ();
                  if ch > Array.sub (rowH, r) then Array.update (rowH, r, ch) else ()
                ) else ();
                measureIdx (k + 1)
              end
          val () = measureIdx 0

          val colX = Array.array (cN, 0.0)
          val rowY = Array.array (rN, 0.0)
          fun fillX (c, acc) =
            if c >= cN then acc
            else (Array.update (colX, c, acc); fillX (c + 1, acc + Array.sub (colW, c) + (if c + 1 < cN then gapPt else 0.0)))
          fun fillY (r, acc) =
            if r >= rN then acc
            else (Array.update (rowY, r, acc); fillY (r + 1, acc + Array.sub (rowH, r) + (if r + 1 < rN then gapPt else 0.0)))

          val totalW = fillX (0, 0.0)
          val totalH = fillY (0, 0.0)
          val bg =
            if nCells > 0 then #background (#1 (Array.sub (cellArr, 0)))
            else SOME Color.white

          fun placeCell (k, acc) =
            if k >= nCells then List.rev acc
            else
              let
                val r = k div cN
                val c = k mod cN
              in
                if r >= rN orelse c >= cN then List.rev acc
                else
                  let
                    val (sc, sp2, sp3) = Array.sub (cellArr, k)
                    val ox = Array.sub (colX, c)
                    val oy = Array.sub (rowY, r)
                    val () = List.app (fn v => p2AccR := shiftPanel2d (ox, oy, v) :: !p2AccR) sp2
                    val () = List.app (fn v => p3AccR := shiftPanel3d (ox, oy, v) :: !p3AccR) sp3
                    val cellBg =
                      case #background sc of
                        SOME col =>
                          Draw.Fill {
                            contours = P.rect {minX = 0.0, minY = 0.0, maxX = #widthPt sc, maxY = #heightPt sc},
                            rule = Draw.NonZero, paint = Draw.Solid col
                          }
                      | NONE => Draw.Empty
                    val placed = Draw.translate (ox, oy) (Draw.Group [cellBg, #root sc])
                  in
                    placeCell (k + 1, placed :: acc)
                  end
              end
        in
          {
            widthPt = totalW,
            heightPt = totalH,
            background = bg,
            root = Draw.Group (placeCell (0, []))
          }
        end
    | FigJoint {title, theme, main, top, right} =>
        let
          val (totW, totH) =
            case overrideSizePt of
              SOME sz => sz
            | NONE => (#widthPt theme, #heightPt theme * 1.25)
          val titlePara =
            case title of
              SOME t => if String.size t > 0 then SOME (L.layoutText (book, theme, #titleSizePt theme, SOME (totW - 24.0), FontLayout.AlignCenter, t)) else NONE
            | NONE => NONE
          val topPad = case titlePara of SOME tp => #heightPt tp + 10.0 | NONE => 4.0
          val gap = 6.0
          val bodyH = Real.max (120.0, totH - topPad)
          val mainW = Real.max (100.0, (totW - gap) * 0.76)
          val rightW = Real.max (60.0, totW - gap - mainW)
          val topH = Real.max (56.0, (bodyH - gap) * 0.24)
          val mainH = Real.max (100.0, bodyH - gap - topH)

          val idMain = !nextPanelR
          val () = nextPanelR := idMain + 1
          val (scMain, vMain) = compilePlot2d (book, main, idMain, nextTagR, hitsAccR, SOME (mainW, mainH))

          val idTop = !nextPanelR
          val () = nextPanelR := idTop + 1
          val (scTop, vTop) = compilePlot2d (book, withXLim (#xLim vMain) top, idTop, nextTagR, hitsAccR, SOME (mainW, topH))

          val idRight = !nextPanelR
          val () = nextPanelR := idRight + 1
          val (scRight, vRight) = compilePlot2d (book, withYLim (#yLim vMain) right, idRight, nextTagR, hitsAccR, SOME (rightW, mainH))

          val oxMain = 0.0
          val oyMain = topPad + topH + gap
          val oxTop = 0.0
          val oyTop = topPad
          val oxRight = mainW + gap
          val oyRight = oyMain

          val () = p2AccR := shiftPanel2d (oxMain, oyMain, vMain) :: !p2AccR
          val () = p2AccR := shiftPanel2d (oxTop, oyTop, vTop) :: !p2AccR
          val () = p2AccR := shiftPanel2d (oxRight, oyRight, vRight) :: !p2AccR

          val titleNode =
            case titlePara of
              NONE => Draw.Empty
            | SOME tp =>
                Draw.Tagged {
                  id = ~1, role = "title",
                  child = L.textNode (G2.pt (0.5 * (totW - #widthPt tp), 4.0), tp, #foreground theme)
                }
        in
          {
            widthPt = totW,
            heightPt = totH,
            background = SOME (#background theme),
            root = Draw.Group [
              titleNode,
              Draw.translate (oxTop, oyTop) (#root scTop),
              Draw.translate (oxMain, oyMain) (#root scMain),
              Draw.translate (oxRight, oyRight) (#root scRight)
            ]
          }
        end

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
                          val midX = if Vector.length xs > 0 then 0.5 * (Vector.foldl Real.min (Vector.sub (xs, 0)) xs + Vector.foldl Real.max (Vector.sub (xs, 0)) xs) else 0.0
                          val midY = if Vector.length ys > 0 then 0.5 * (Vector.foldl Real.min (Vector.sub (ys, 0)) ys + Vector.foldl Real.max (Vector.sub (ys, 0)) ys) else 0.0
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
    in
      FigJoint {title = title, theme = theme, main = mainP, top = topP, right = rightP}
    end

  (* ---- Public Compile, Hit-Test, and Pure Native Output ---- *)

  fun compile (book : FontBook.t) (fig : figure) : compiled_figure =
    let
      val nextPanelR = ref 0
      val nextTagR = ref 1
      val p2AccR = ref ([] : panel2d_view list)
      val p3AccR = ref ([] : panel3d_view list)
      val hitsAccR = ref ([] : (int * hit_target) list)
      val scene = compileRec (book, fig, nextPanelR, nextTagR, p2AccR, p3AccR, hitsAccR, NONE)
    in
      {
        scene = scene,
        panels2d = Vector.fromList (List.rev (!p2AccR)),
        panels3d = Vector.fromList (List.rev (!p3AccR)),
        hits = Vector.fromList (List.rev (!hitsAccR))
      }
    end

  fun hitTestFigure (cf : compiled_figure, pt : G2.point, tolPt : real) : hit_target list =
    let
      val ids = Draw.hitTest (#scene cf, pt, tolPt)
      val hitsVec = #hits cf
      (* hitsVec is sorted strictly ascending by positive integer tag id *)
      fun lookup id =
        case BinarySearch.find (fn ((k, _), target) => Int.compare (k, target)) (hitsVec, id) of
          SOME i => SOME (#2 (Vector.sub (hitsVec, i)))
        | NONE => NONE
    in
      if Vector.length hitsVec = 0 then []
      else List.mapPartial lookup ids
    end

  fun toDraw (book : FontBook.t) (fig : figure) : Draw.scene =
    #scene (compile book fig)

  fun toImage (book : FontBook.t, {dpi : real}) (fig : figure) : Image.t =
    let
      val sc = toDraw book fig
      val opts : DrawRaster.options = {
        dpi = dpi,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
    in
      DrawRaster.rasterize opts sc
    end
end
