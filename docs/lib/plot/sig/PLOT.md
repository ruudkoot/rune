# signature PLOT

[Mathematical and statistical plotting](../README.md) &rsaquo; Graphics &rsaquo; **PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 106 of 106 entries documented |
| Tests | not listed |
| Source | [lib/plot/plot\_sig.sml](../../../../lib/plot/plot_sig.sml) |

## Synopsis

```sml
signature PLOT
structure Plot :> PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Plot`](../str/Plot.md) |  | [lib/plot/plot.sml](../../../../lib/plot/plot.sml) |

State-of-the-art functional mathematical and statistical 2D/3D plotting
library with delayed adaptive SML closure sampling, pole splitting,
Marching Squares contours, Jobard-Lefer streamlines, ODE phase portraits,
Oklch complex domain coloring, R statistical layers, multi-panel grids,
and pure native Draw.scene / Image.t output.

## Contents

[Types](#types) &middot;
[2D Mathematical Function Layers (delayed adaptive sampling)](#2d-mathematical-function-layers-delayed-adaptive-sampling) &middot;
[3D Mathematical Function Layers](#3d-mathematical-function-layers) &middot;
[R / ggplot2 Statistical Layers](#r--ggplot2-statistical-layers) &middot;
[Composable Layer Modifiers](#composable-layer-modifiers) &middot;
[Plot Builders &amp; Multi-Panel Composition](#plot-builders--multi-panel-composition) &middot;
[Compiled Interactive ViewModel &amp; Pure Native Output](#compiled-interactive-viewmodel--pure-native-output)

## Interface

<pre>
signature PLOT =
sig
  type <a href="#type-layer2d">layer2d</a>
  type <a href="#type-layer3d">layer3d</a>
  type <a href="#type-plot2d">plot2d</a>
  type <a href="#type-plot3d">plot3d</a>
  type <a href="#type-figure">figure</a>
  datatype <a href="#type-marker">marker</a> =
      <a href="#con-markercircle">MarkerCircle</a>
    | <a href="#con-markersquare">MarkerSquare</a>
    | <a href="#con-markertriangle">MarkerTriangle</a>
    | <a href="#con-markerdiamond">MarkerDiamond</a>
    | <a href="#con-markerplus">MarkerPlus</a>
    | <a href="#con-markercross">MarkerCross</a>
    | <a href="#con-markernone">MarkerNone</a>
  datatype <a href="#type-legend_pos">legend_pos</a> =
      <a href="#con-legendauto">LegendAuto</a>
    | <a href="#con-legendtopright">LegendTopRight</a>
    | <a href="#con-legendtopleft">LegendTopLeft</a>
    | <a href="#con-legendbottomright">LegendBottomRight</a>
    | <a href="#con-legendbottomleft">LegendBottomLeft</a>
    | <a href="#con-legendoutsideright">LegendOutsideRight</a>
    | <a href="#con-legendnone">LegendNone</a>
  val <a href="#val-fun2d">fun2d</a> : (real -&gt; real) -&gt; layer2d
  val <a href="#val-fun2drange">fun2dRange</a> : (real * real) * (real -&gt; real) -&gt; layer2d
  val <a href="#val-funband2d">funBand2d</a> : (real * real) * (real -&gt; real) * (real -&gt; real) -&gt; layer2d
  val <a href="#val-parametric2d">parametric2d</a> : (real * real) * (real -&gt; real * real) -&gt; layer2d
  val <a href="#val-polar2d">polar2d</a> : (real * real) * (real -&gt; real) -&gt; layer2d
  val <a href="#val-implicit2d">implicit2d</a> : {<a href="#fld-implicit2d.xrange">xRange</a> : real * real, <a href="#fld-implicit2d.yrange">yRange</a> : real * real, <a href="#fld-implicit2d.grid">grid</a> : int * int} * (real * real -&gt; real) -&gt; layer2d
  val <a href="#val-inequality2d">inequality2d</a> : {<a href="#fld-inequality2d.xrange">xRange</a> : real * real, <a href="#fld-inequality2d.yrange">yRange</a> : real * real, <a href="#fld-inequality2d.grid">grid</a> : int * int} * (real * real -&gt; bool) -&gt; layer2d
  val <a href="#val-contour2d">contour2d</a> : {
    <a href="#fld-contour2d.xrange">xRange</a> : real * real,
    <a href="#fld-contour2d.yrange">yRange</a> : real * real,
    <a href="#fld-contour2d.grid">grid</a> : int * int,
    <a href="#fld-contour2d.levels">levels</a> : int,
    <a href="#fld-contour2d.filled">filled</a> : bool,
    <a href="#fld-contour2d.showlabels">showLabels</a> : bool
  } * (real * real -&gt; real) -&gt; layer2d
  val <a href="#val-quiver2d">quiver2d</a> : {
    <a href="#fld-quiver2d.xrange">xRange</a> : real * real,
    <a href="#fld-quiver2d.yrange">yRange</a> : real * real,
    <a href="#fld-quiver2d.grid">grid</a> : int * int
  } * (real * real -&gt; real * real) -&gt; layer2d
  val <a href="#val-stream2d">stream2d</a> : {
    <a href="#fld-stream2d.xrange">xRange</a> : real * real,
    <a href="#fld-stream2d.yrange">yRange</a> : real * real,
    <a href="#fld-stream2d.density">density</a> : real
  } * (real * real -&gt; real * real) -&gt; layer2d
  val <a href="#val-odedirectionfield2d">odeDirectionField2d</a> : {
    <a href="#fld-odedirectionfield2d.xrange">xRange</a> : real * real,
    <a href="#fld-odedirectionfield2d.yrange">yRange</a> : real * real,
    <a href="#fld-odedirectionfield2d.grid">grid</a> : int * int
  } * (real * real -&gt; real) -&gt; layer2d
  val <a href="#val-odephase2d">odePhase2d</a> : {
    <a href="#fld-odephase2d.xrange">xRange</a> : real * real,
    <a href="#fld-odephase2d.yrange">yRange</a> : real * real,
    <a href="#fld-odephase2d.initials">initials</a> : (real * real) list,
    <a href="#fld-odephase2d.tspan">tSpan</a> : real * real,
    <a href="#fld-odephase2d.odeoptions">odeOptions</a> : Ode.options
  } * (real * real -&gt; real * real) -&gt; layer2d
  val <a href="#val-complexdomain">complexDomain</a> : {
    <a href="#fld-complexdomain.rerange">reRange</a> : real * real,
    <a href="#fld-complexdomain.imrange">imRange</a> : real * real,
    <a href="#fld-complexdomain.grid">grid</a> : int * int,
    <a href="#fld-complexdomain.phasecontours">phaseContours</a> : bool,
    <a href="#fld-complexdomain.modcontours">modContours</a> : bool
  } * (Complex.t -&gt; Complex.t) -&gt; layer2d
  val <a href="#val-curve3d">curve3d</a> : (real * real) * (real -&gt; Geom3d.point3) -&gt; layer3d
  val <a href="#val-surface3d">surface3d</a> : {
    <a href="#fld-surface3d.xrange">xRange</a> : real * real,
    <a href="#fld-surface3d.yrange">yRange</a> : real * real,
    <a href="#fld-surface3d.grid">grid</a> : int * int,
    <a href="#fld-surface3d.wireframe">wireframe</a> : bool,
    <a href="#fld-surface3d.floorcontours">floorContours</a> : bool
  } * (real * real -&gt; real) -&gt; layer3d
  val <a href="#val-parametricsurface3d">parametricSurface3d</a> : {
    <a href="#fld-parametricsurface3d.urange">uRange</a> : real * real,
    <a href="#fld-parametricsurface3d.vrange">vRange</a> : real * real,
    <a href="#fld-parametricsurface3d.grid">grid</a> : int * int,
    <a href="#fld-parametricsurface3d.wireframe">wireframe</a> : bool
  } * (real * real -&gt; Geom3d.point3) -&gt; layer3d
  val <a href="#val-complexsurface3d">complexSurface3d</a> : {
    <a href="#fld-complexsurface3d.rerange">reRange</a> : real * real,
    <a href="#fld-complexsurface3d.imrange">imRange</a> : real * real,
    <a href="#fld-complexsurface3d.grid">grid</a> : int * int,
    <a href="#fld-complexsurface3d.maxmodulus">maxModulus</a> : real
  } * (Complex.t -&gt; Complex.t) -&gt; layer3d
  val <a href="#val-scatter3d">scatter3d</a> : Geom3d.point3 vector -&gt; layer3d
  val <a href="#val-quiver3d">quiver3d</a> : {
    <a href="#fld-quiver3d.box">box</a> : Geom3d.box3,
    <a href="#fld-quiver3d.grid">grid</a> : int * int * int
  } * (Geom3d.point3 -&gt; Geom3d.vec3) -&gt; layer3d
  val <a href="#val-odetrajectory3d">odeTrajectory3d</a> : {
    <a href="#fld-odetrajectory3d.initials">initials</a> : Geom3d.point3 list,
    <a href="#fld-odetrajectory3d.tspan">tSpan</a> : real * real,
    <a href="#fld-odetrajectory3d.odeoptions">odeOptions</a> : Ode.options
  } * (real * Geom3d.point3 -&gt; Geom3d.vec3) -&gt; layer3d
  val <a href="#val-scatter">scatter</a> : (real * real) vector -&gt; layer2d
  val <a href="#val-bubble">bubble</a> : (real * real * real) vector -&gt; layer2d
  val <a href="#val-line">line</a> : (real * real) vector -&gt; layer2d
  val <a href="#val-step">step</a> : (real * real) vector -&gt; layer2d
  val <a href="#val-ribbon">ribbon</a> : {<a href="#fld-ribbon.x">x</a> : real, <a href="#fld-ribbon.ylo">yLo</a> : real, <a href="#fld-ribbon.yhi">yHi</a> : real} vector -&gt; layer2d
  val <a href="#val-errorbars">errorBars</a> : {<a href="#fld-errorbars.x">x</a> : real, <a href="#fld-errorbars.y">y</a> : real, <a href="#fld-errorbars.ylo">yLo</a> : real, <a href="#fld-errorbars.yhi">yHi</a> : real} vector -&gt; layer2d
  val <a href="#val-hline">hline</a> : real -&gt; layer2d
  val <a href="#val-vline">vline</a> : real -&gt; layer2d
  val <a href="#val-abline">abline</a> : {<a href="#fld-abline.intercept">intercept</a> : real, <a href="#fld-abline.slope">slope</a> : real} -&gt; layer2d
  val <a href="#val-textannot">textAnnot</a> : {<a href="#fld-textannot.x">x</a> : real, <a href="#fld-textannot.y">y</a> : real, <a href="#fld-textannot.text">text</a> : string} -&gt; layer2d
  val <a href="#val-histogram">histogram</a> : {<a href="#fld-histogram.bins">bins</a> : Stats.bin_rule, <a href="#fld-histogram.density">density</a> : bool} -&gt; real vector -&gt; layer2d
  val <a href="#val-freqpoly">freqPoly</a> : {<a href="#fld-freqpoly.bins">bins</a> : Stats.bin_rule, <a href="#fld-freqpoly.density">density</a> : bool} -&gt; real vector -&gt; layer2d
  val <a href="#val-kde">kde</a> : {<a href="#fld-kde.bandwidth">bandwidth</a> : Stats.bw_rule, <a href="#fld-kde.filled">filled</a> : bool} -&gt; real vector -&gt; layer2d
  val <a href="#val-kde2dcontour">kde2dContour</a> : {<a href="#fld-kde2dcontour.grid">grid</a> : int * int, <a href="#fld-kde2dcontour.levels">levels</a> : int, <a href="#fld-kde2dcontour.filled">filled</a> : bool} -&gt; real vector * real vector -&gt; layer2d
  val <a href="#val-hexbin">hexbin</a> : {<a href="#fld-hexbin.bins">bins</a> : int} -&gt; (real * real) vector -&gt; layer2d
  val <a href="#val-boxplot">boxplot</a> : {<a href="#fld-boxplot.notched">notched</a> : bool} -&gt; (string * real vector) list -&gt; layer2d
  val <a href="#val-violin">violin</a> : {<a href="#fld-violin.showboxplot">showBoxplot</a> : bool} -&gt; (string * real vector) list -&gt; layer2d
  val <a href="#val-ridgeline">ridgeline</a> : {<a href="#fld-ridgeline.overlap">overlap</a> : real} -&gt; (string * real vector) list -&gt; layer2d
  val <a href="#val-stripjitter">stripJitter</a> : {<a href="#fld-stripjitter.seed">seed</a> : int} -&gt; (string * real vector) list -&gt; layer2d
  val <a href="#val-bar">bar</a> : (string * real) list -&gt; layer2d
  val <a href="#val-groupedbar">groupedBar</a> : (string * (string * real) list) list -&gt; layer2d
  val <a href="#val-stackedbar">stackedBar</a> : (string * (string * real) list) list -&gt; layer2d
  val <a href="#val-ecdf">ecdf</a> : {<a href="#fld-ecdf.showconfidence95">showConfidence95</a> : bool} -&gt; real vector -&gt; layer2d
  val <a href="#val-qqnorm">qqNorm</a> : {<a href="#fld-qqnorm.showenvelope95">showEnvelope95</a> : bool} -&gt; real vector -&gt; layer2d
  val <a href="#val-qqdist">qqDist</a> : Dist.t -&gt; real vector -&gt; layer2d
  val <a href="#val-smoothols">smoothOls</a> : {<a href="#fld-smoothols.showci95">showCi95</a> : bool} -&gt; (real * real) vector -&gt; layer2d
  val <a href="#val-smoothpoly">smoothPoly</a> : {<a href="#fld-smoothpoly.degree">degree</a> : int, <a href="#fld-smoothpoly.showci95">showCi95</a> : bool} -&gt; (real * real) vector -&gt; layer2d
  val <a href="#val-smoothloess">smoothLoess</a> : {<a href="#fld-smoothloess.span">span</a> : real, <a href="#fld-smoothloess.degree">degree</a> : int, <a href="#fld-smoothloess.showci95">showCi95</a> : bool} -&gt; (real * real) vector -&gt; layer2d
  val <a href="#val-heatmap">heatmap</a> : {<a href="#fld-heatmap.xlabels">xLabels</a> : string vector, <a href="#fld-heatmap.ylabels">yLabels</a> : string vector, <a href="#fld-heatmap.annotate">annotate</a> : bool} -&gt; real vector vector -&gt; layer2d
  val <a href="#val-corrmatrix">corrMatrix</a> : {<a href="#fld-corrmatrix.names">names</a> : string vector, <a href="#fld-corrmatrix.annotate">annotate</a> : bool} -&gt; real vector vector -&gt; layer2d
  val <a href="#val-withlabel">withLabel</a> : string -&gt; layer2d -&gt; layer2d
  val <a href="#val-withcolor">withColor</a> : Color.t -&gt; layer2d -&gt; layer2d
  val <a href="#val-withfillcolor">withFillColor</a> : Color.t -&gt; layer2d -&gt; layer2d
  val <a href="#val-withlinewidth">withLineWidth</a> : real -&gt; layer2d -&gt; layer2d
  val <a href="#val-withdash">withDash</a> : real list -&gt; layer2d -&gt; layer2d
  val <a href="#val-withopacity">withOpacity</a> : real -&gt; layer2d -&gt; layer2d
  val <a href="#val-withmarker">withMarker</a> : marker * real -&gt; layer2d -&gt; layer2d
  val <a href="#val-withcolormap">withColormap</a> : (real * Color.t) list -&gt; layer2d -&gt; layer2d
  val <a href="#val-withlabel3d">withLabel3d</a> : string -&gt; layer3d -&gt; layer3d
  val <a href="#val-withcolor3d">withColor3d</a> : Color.t -&gt; layer3d -&gt; layer3d
  val <a href="#val-withcolormap3d">withColormap3d</a> : (real * Color.t) list -&gt; layer3d -&gt; layer3d
  val <a href="#val-withopacity3d">withOpacity3d</a> : real -&gt; layer3d -&gt; layer3d
  val <a href="#val-plot2d">plot2d</a> : layer2d list -&gt; plot2d
  val <a href="#val-plot3d">plot3d</a> : layer3d list -&gt; plot3d
  val <a href="#val-withtitle">withTitle</a> : string -&gt; plot2d -&gt; plot2d
  val <a href="#val-withsubtitle">withSubtitle</a> : string -&gt; plot2d -&gt; plot2d
  val <a href="#val-withxlabel">withXLabel</a> : string -&gt; plot2d -&gt; plot2d
  val <a href="#val-withylabel">withYLabel</a> : string -&gt; plot2d -&gt; plot2d
  val <a href="#val-withxlim">withXLim</a> : real * real -&gt; plot2d -&gt; plot2d
  val <a href="#val-withylim">withYLim</a> : real * real -&gt; plot2d -&gt; plot2d
  val <a href="#val-withxscale">withXScale</a> : PlotScale.continuous -&gt; plot2d -&gt; plot2d
  val <a href="#val-withyscale">withYScale</a> : PlotScale.continuous -&gt; plot2d -&gt; plot2d
  val <a href="#val-withxticks">withXTicks</a> : PlotScale.tick list option -&gt; plot2d -&gt; plot2d
  val <a href="#val-withyticks">withYTicks</a> : PlotScale.tick list option -&gt; plot2d -&gt; plot2d
  val <a href="#val-withaspectequal">withAspectEqual</a> : bool -&gt; plot2d -&gt; plot2d
  val <a href="#val-withlegend">withLegend</a> : legend_pos -&gt; plot2d -&gt; plot2d
  val <a href="#val-withtheme">withTheme</a> : PlotTheme.t -&gt; plot2d -&gt; plot2d
  val <a href="#val-withsizept">withSizePt</a> : real * real -&gt; plot2d -&gt; plot2d
  val <a href="#val-withtitle3d">withTitle3d</a> : string -&gt; plot3d -&gt; plot3d
  val <a href="#val-withaxislabels3d">withAxisLabels3d</a> : string * string * string -&gt; plot3d -&gt; plot3d
  val <a href="#val-withcamera3d">withCamera3d</a> : {<a href="#fld-withcamera3d.azimuthdeg">azimuthDeg</a> : real, <a href="#fld-withcamera3d.elevationdeg">elevationDeg</a> : real, <a href="#fld-withcamera3d.distance">distance</a> : real} -&gt; plot3d -&gt; plot3d
  val <a href="#val-withhsr3d">withHsr3d</a> : Draw3d.hsr_mode -&gt; plot3d -&gt; plot3d
  val <a href="#val-withtheme3d">withTheme3d</a> : PlotTheme.t -&gt; plot3d -&gt; plot3d
  val <a href="#val-withsizept3d">withSizePt3d</a> : real * real -&gt; plot3d -&gt; plot3d
  val <a href="#val-single">single</a> : plot2d -&gt; figure
  val <a href="#val-single3d">single3d</a> : plot3d -&gt; figure
  val <a href="#val-grid">grid</a> : {<a href="#fld-grid.rows">rows</a> : int, <a href="#fld-grid.cols">cols</a> : int, <a href="#fld-grid.gappt">gapPt</a> : real} -&gt; figure list -&gt; figure
  val <a href="#val-row">row</a> : real -&gt; figure list -&gt; figure
  val <a href="#val-col">col</a> : real -&gt; figure list -&gt; figure
  val <a href="#val-pairs">pairs</a> : {<a href="#fld-pairs.names">names</a> : string vector, <a href="#fld-pairs.theme">theme</a> : PlotTheme.t} -&gt; real vector vector -&gt; figure
  val <a href="#val-jointplot">jointPlot</a> : {<a href="#fld-jointplot.title">title</a> : string option, <a href="#fld-jointplot.xlabel">xLabel</a> : string, <a href="#fld-jointplot.ylabel">yLabel</a> : string, <a href="#fld-jointplot.theme">theme</a> : PlotTheme.t} -&gt; (real * real) vector -&gt; figure
  type <a href="#type-panel2d_view">panel2d_view</a> = {
    <a href="#fld-panel2d_view.panelid">panelId</a> : int,
    <a href="#fld-panel2d_view.screenrectpt">screenRectPt</a> : Geom2d.box,
    <a href="#fld-panel2d_view.xscale">xScale</a> : PlotScale.continuous,
    <a href="#fld-panel2d_view.yscale">yScale</a> : PlotScale.continuous,
    <a href="#fld-panel2d_view.xlim">xLim</a> : real * real,
    <a href="#fld-panel2d_view.ylim">yLim</a> : real * real,
    <a href="#fld-panel2d_view.datatoscreen">dataToScreen</a> : real * real -&gt; Geom2d.point,
    <a href="#fld-panel2d_view.screentodata">screenToData</a> : Geom2d.point -&gt; (real * real) option
  }
  type <a href="#type-panel3d_view">panel3d_view</a> = {
    <a href="#fld-panel3d_view.panelid">panelId</a> : int,
    <a href="#fld-panel3d_view.screenrectpt">screenRectPt</a> : Geom2d.box,
    <a href="#fld-panel3d_view.camera">camera</a> : Geom3d.camera,
    <a href="#fld-panel3d_view.databox">dataBox</a> : Geom3d.box3
  }
  datatype <a href="#type-hit_target">hit_target</a> =
      <a href="#con-hitpoint2d">HitPoint2d</a> of {<a href="#fld-hitpoint2d.panelid">panelId</a> : int, <a href="#fld-hitpoint2d.series">series</a> : string, <a href="#fld-hitpoint2d.index">index</a> : int, <a href="#fld-hitpoint2d.x">x</a> : real, <a href="#fld-hitpoint2d.y">y</a> : real}
    | <a href="#con-hitcurve2d">HitCurve2d</a> of {<a href="#fld-hitcurve2d.panelid">panelId</a> : int, <a href="#fld-hitcurve2d.series">series</a> : string}
    | <a href="#con-hitbar">HitBar</a> of {<a href="#fld-hitbar.panelid">panelId</a> : int, <a href="#fld-hitbar.series">series</a> : string, <a href="#fld-hitbar.category">category</a> : string, <a href="#fld-hitbar.value">value</a> : real}
    | <a href="#con-hitboxplot">HitBoxplot</a> of {<a href="#fld-hitboxplot.panelid">panelId</a> : int, <a href="#fld-hitboxplot.category">category</a> : string, <a href="#fld-hitboxplot.stats">stats</a> : Stats.boxplot_stats}
    | <a href="#con-hitlegenditem">HitLegendItem</a> of {<a href="#fld-hitlegenditem.panelid">panelId</a> : int, <a href="#fld-hitlegenditem.series">series</a> : string}
    | <a href="#con-hitpoint3d">HitPoint3d</a> of {<a href="#fld-hitpoint3d.panelid">panelId</a> : int, <a href="#fld-hitpoint3d.series">series</a> : string, <a href="#fld-hitpoint3d.index">index</a> : int, <a href="#fld-hitpoint3d.point">point</a> : Geom3d.point3}
    | <a href="#con-hitsurface3d">HitSurface3d</a> of {<a href="#fld-hitsurface3d.panelid">panelId</a> : int, <a href="#fld-hitsurface3d.series">series</a> : string}
  type <a href="#type-compiled_figure">compiled_figure</a> = {
    <a href="#fld-compiled_figure.scene">scene</a> : Draw.scene,
    <a href="#fld-compiled_figure.panels2d">panels2d</a> : panel2d_view vector,
    <a href="#fld-compiled_figure.panels3d">panels3d</a> : panel3d_view vector,
    <a href="#fld-compiled_figure.hits">hits</a> : (int * hit_target) vector
  }
  val <a href="#val-compile">compile</a> : FontBook.t -&gt; figure -&gt; compiled_figure
  val <a href="#val-hittestfigure">hitTestFigure</a> : compiled_figure * Geom2d.point * real -&gt; hit_target list
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; figure -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : FontBook.t * {<a href="#fld-toimage.dpi">dpi</a> : real} -&gt; figure -&gt; Image.t
end
</pre>

## Types

### <a name="type-layer2d"></a>`layer2d`

```sml
type layer2d
```

Immutable 2D mathematical or statistical plot layer with delayed adaptive sampling.

### <a name="type-layer3d"></a>`layer3d`

```sml
type layer3d
```

Immutable 3D mathematical plot layer lowered to [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d).

### <a name="type-plot2d"></a>`plot2d`

```sml
type plot2d
```

Configured single 2D coordinate panel containing one or more [`layer2d`](#type-layer2d) overlays.

### <a name="type-plot3d"></a>`plot3d`

```sml
type plot3d
```

Configured single 3D coordinate panel with orbit camera and hidden-surface mode.

### <a name="type-figure"></a>`figure`

```sml
type figure
```

Composable single-panel or multi-panel figure layout.

### <a name="type-marker"></a>`marker`

```sml
datatype marker =
    MarkerCircle
  | MarkerSquare
  | MarkerTriangle
  | MarkerDiamond
  | MarkerPlus
  | MarkerCross
  | MarkerNone
```

Point marker glyph rendered on scatter, bubble, line, error-bar, and Q-Q layers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-markercircle"></a>`MarkerCircle` |  | Filled circular point marker. |
| <a name="con-markersquare"></a>`MarkerSquare` |  | Filled axis-aligned square marker. |
| <a name="con-markertriangle"></a>`MarkerTriangle` |  | Filled upward equilateral triangle marker. |
| <a name="con-markerdiamond"></a>`MarkerDiamond` |  | Filled rotated diamond marker. |
| <a name="con-markerplus"></a>`MarkerPlus` |  | Stroked horizontal-and-vertical plus crosshair. |
| <a name="con-markercross"></a>`MarkerCross` |  | Stroked diagonal cross marker. |
| <a name="con-markernone"></a>`MarkerNone` |  | Suppresses point markers. |

### <a name="type-legend_pos"></a>`legend_pos`

```sml
datatype legend_pos =
    LegendAuto
  | LegendTopRight
  | LegendTopLeft
  | LegendBottomRight
  | LegendBottomLeft
  | LegendOutsideRight
  | LegendNone
```

Legend box placement relative to the 2D plot area.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-legendauto"></a>`LegendAuto` |  | Places legend automatically inside top-right or outside right when crowded. |
| <a name="con-legendtopright"></a>`LegendTopRight` |  | Inside upper-right corner of the plot panel. |
| <a name="con-legendtopleft"></a>`LegendTopLeft` |  | Inside upper-left corner of the plot panel. |
| <a name="con-legendbottomright"></a>`LegendBottomRight` |  | Inside lower-right corner of the plot panel. |
| <a name="con-legendbottomleft"></a>`LegendBottomLeft` |  | Inside lower-left corner of the plot panel. |
| <a name="con-legendoutsideright"></a>`LegendOutsideRight` |  | Outside to the right of the plot panel in reserved margin space. |
| <a name="con-legendnone"></a>`LegendNone` |  | Suppresses legend rendering even when series labels are present. |

## 2D Mathematical Function Layers (delayed adaptive sampling)

### <a name="val-fun2d"></a>`fun2d`

```sml
val fun2d : (real -> real) -> layer2d
```

`fun2d f` creates an adaptive 2D curve layer sampling `y = f x` over the resolved X domain.

**Example** `let val sc = toDraw (FontBook.default ()) (single (plot2d [fun2d Math.sin])) in #widthPt sc > 0.0 end`

### <a name="val-fun2drange"></a>`fun2dRange`

```sml
val fun2dRange : (real * real) * (real -> real) -> layer2d
```

`fun2dRange ((a, b), f)` creates an adaptive 2D curve layer for `y = f x` over `[a, b]` with pole splitting.

### <a name="val-funband2d"></a>`funBand2d`

```sml
val funBand2d : (real * real) * (real -> real) * (real -> real) -> layer2d
```

`funBand2d ((a, b), fLo, fHi)` creates a shaded band between `fLo x` and `fHi x` over `[a, b]`.

### <a name="val-parametric2d"></a>`parametric2d`

```sml
val parametric2d : (real * real) * (real -> real * real) -> layer2d
```

`parametric2d ((t0, t1), f)` creates an adaptive 2D parametric curve `(x, y) = f t` over `[t0, t1]`.

### <a name="val-polar2d"></a>`polar2d`

```sml
val polar2d : (real * real) * (real -> real) -> layer2d
```

`polar2d ((th0, th1), f)` creates an adaptive 2D polar curve `r = f theta` over `[th0, th1]`.

### <a name="val-implicit2d"></a>`implicit2d`

```sml
val implicit2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real) -> layer2d
```

`implicit2d (cfg, f)` extracts the zero contour `f (x, y) = 0` via asymptotic-decider Marching Squares.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-implicit2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-implicit2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-implicit2d.grid"></a>`grid` | `int * int` |  |

### <a name="val-inequality2d"></a>`inequality2d`

```sml
val inequality2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> bool) -> layer2d
```

`inequality2d (cfg, pred)` shades the 2D region where `pred (x, y)` holds over the specified grid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inequality2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-inequality2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-inequality2d.grid"></a>`grid` | `int * int` |  |

### <a name="val-contour2d"></a>`contour2d`

```sml
val contour2d : {
  xRange : real * real,
  yRange : real * real,
  grid : int * int,
  levels : int,
  filled : bool,
  showLabels : bool
} * (real * real -> real) -> layer2d
```

`contour2d (cfg, f)` draws Marching Squares contour lines, optional filled isobands, and inline labels for `f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contour2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-contour2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-contour2d.grid"></a>`grid` | `int * int` |  |
| <a name="fld-contour2d.levels"></a>`levels` | `int` |  |
| <a name="fld-contour2d.filled"></a>`filled` | `bool` |  |
| <a name="fld-contour2d.showlabels"></a>`showLabels` | `bool` |  |

### <a name="val-quiver2d"></a>`quiver2d`

```sml
val quiver2d : {
  xRange : real * real,
  yRange : real * real,
  grid : int * int
} * (real * real -> real * real) -> layer2d
```

`quiver2d (cfg, vf)` draws a 2D vector arrow field for `(u, v) = vf (x, y)` on a regular grid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quiver2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-quiver2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-quiver2d.grid"></a>`grid` | `int * int` |  |

### <a name="val-stream2d"></a>`stream2d`

```sml
val stream2d : {
  xRange : real * real,
  yRange : real * real,
  density : real
} * (real * real -> real * real) -> layer2d
```

`stream2d (cfg, vf)` traces evenly spaced Jobard-Lefer (1997) streamlines for 2D vector field `vf`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-stream2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-stream2d.density"></a>`density` | `real` |  |

### <a name="val-odedirectionfield2d"></a>`odeDirectionField2d`

```sml
val odeDirectionField2d : {
  xRange : real * real,
  yRange : real * real,
  grid : int * int
} * (real * real -> real) -> layer2d
```

`odeDirectionField2d (cfg, slope)` draws a 2D direction field for scalar ODE `y' = slope (x, y)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-odedirectionfield2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-odedirectionfield2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-odedirectionfield2d.grid"></a>`grid` | `int * int` |  |

### <a name="val-odephase2d"></a>`odePhase2d`

```sml
val odePhase2d : {
  xRange : real * real,
  yRange : real * real,
  initials : (real * real) list,
  tSpan : real * real,
  odeOptions : Ode.options
} * (real * real -> real * real) -> layer2d
```

`odePhase2d (cfg, rhs)` integrates autonomous 2D ODE trajectories from `#initials cfg` via [`Ode.solveIvp`](../../math/sig/ODE.md#val-solveivp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-odephase2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-odephase2d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-odephase2d.initials"></a>`initials` | `(real * real) list` |  |
| <a name="fld-odephase2d.tspan"></a>`tSpan` | `real * real` |  |
| <a name="fld-odephase2d.odeoptions"></a>`odeOptions` | `Ode.options` |  |

### <a name="val-complexdomain"></a>`complexDomain`

```sml
val complexDomain : {
  reRange : real * real,
  imRange : real * real,
  grid : int * int,
  phaseContours : bool,
  modContours : bool
} * (Complex.t -> Complex.t) -> layer2d
```

`complexDomain (cfg, f)` renders perceptual `Oklch` domain coloring of complex map `f` with optional contours.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexdomain.rerange"></a>`reRange` | `real * real` |  |
| <a name="fld-complexdomain.imrange"></a>`imRange` | `real * real` |  |
| <a name="fld-complexdomain.grid"></a>`grid` | `int * int` |  |
| <a name="fld-complexdomain.phasecontours"></a>`phaseContours` | `bool` |  |
| <a name="fld-complexdomain.modcontours"></a>`modContours` | `bool` |  |

## 3D Mathematical Function Layers

### <a name="val-curve3d"></a>`curve3d`

```sml
val curve3d : (real * real) * (real -> Geom3d.point3) -> layer3d
```

`curve3d ((t0, t1), f)` creates an adaptive 3D space curve `p = f t` over `[t0, t1]`.

### <a name="val-surface3d"></a>`surface3d`

```sml
val surface3d : {
  xRange : real * real,
  yRange : real * real,
  grid : int * int,
  wireframe : bool,
  floorContours : bool
} * (real * real -> real) -> layer3d
```

`surface3d (cfg, f)` creates a colormap-shaded 3D surface `z = f (x, y)` with optional wireframe and floor contours.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-surface3d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-surface3d.yrange"></a>`yRange` | `real * real` |  |
| <a name="fld-surface3d.grid"></a>`grid` | `int * int` |  |
| <a name="fld-surface3d.wireframe"></a>`wireframe` | `bool` |  |
| <a name="fld-surface3d.floorcontours"></a>`floorContours` | `bool` |  |

### <a name="val-parametricsurface3d"></a>`parametricSurface3d`

```sml
val parametricSurface3d : {
  uRange : real * real,
  vRange : real * real,
  grid : int * int,
  wireframe : bool
} * (real * real -> Geom3d.point3) -> layer3d
```

`parametricSurface3d (cfg, f)` creates a shaded 3D parametric surface `p = f (u, v)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parametricsurface3d.urange"></a>`uRange` | `real * real` |  |
| <a name="fld-parametricsurface3d.vrange"></a>`vRange` | `real * real` |  |
| <a name="fld-parametricsurface3d.grid"></a>`grid` | `int * int` |  |
| <a name="fld-parametricsurface3d.wireframe"></a>`wireframe` | `bool` |  |

### <a name="val-complexsurface3d"></a>`complexSurface3d`

```sml
val complexSurface3d : {
  reRange : real * real,
  imRange : real * real,
  grid : int * int,
  maxModulus : real
} * (Complex.t -> Complex.t) -> layer3d
```

`complexSurface3d (cfg, f)` plots height `min(|f(z)|, maxModulus)` colored by `Oklch` phase `arg(f(z))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexsurface3d.rerange"></a>`reRange` | `real * real` |  |
| <a name="fld-complexsurface3d.imrange"></a>`imRange` | `real * real` |  |
| <a name="fld-complexsurface3d.grid"></a>`grid` | `int * int` |  |
| <a name="fld-complexsurface3d.maxmodulus"></a>`maxModulus` | `real` |  |

### <a name="val-scatter3d"></a>`scatter3d`

```sml
val scatter3d : Geom3d.point3 vector -> layer3d
```

`scatter3d pts` plots 3D scatter markers at each point in `pts` with per-point picking tags.

### <a name="val-quiver3d"></a>`quiver3d`

```sml
val quiver3d : {
  box : Geom3d.box3,
  grid : int * int * int
} * (Geom3d.point3 -> Geom3d.vec3) -> layer3d
```

`quiver3d (cfg, vf)` plots a 3D vector arrow field for `vf` over `#box cfg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quiver3d.box"></a>`box` | `Geom3d.box3` |  |
| <a name="fld-quiver3d.grid"></a>`grid` | `int * int * int` |  |

### <a name="val-odetrajectory3d"></a>`odeTrajectory3d`

```sml
val odeTrajectory3d : {
  initials : Geom3d.point3 list,
  tSpan : real * real,
  odeOptions : Ode.options
} * (real * Geom3d.point3 -> Geom3d.vec3) -> layer3d
```

`odeTrajectory3d (cfg, rhs)` integrates 3D ODE trajectories from `#initials cfg` via [`Ode.solveIvp`](../../math/sig/ODE.md#val-solveivp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-odetrajectory3d.initials"></a>`initials` | `Geom3d.point3 list` |  |
| <a name="fld-odetrajectory3d.tspan"></a>`tSpan` | `real * real` |  |
| <a name="fld-odetrajectory3d.odeoptions"></a>`odeOptions` | `Ode.options` |  |

## R / ggplot2 Statistical Layers

### <a name="val-scatter"></a>`scatter`

```sml
val scatter : (real * real) vector -> layer2d
```

`scatter pts` plots 2D data points `(x, y)` with markers and per-point hit-testing tags.

### <a name="val-bubble"></a>`bubble`

```sml
val bubble : (real * real * real) vector -> layer2d
```

`bubble pts` plots 2D points `(x, y, size)` with area-scaled circular markers.

### <a name="val-line"></a>`line`

```sml
val line : (real * real) vector -> layer2d
```

`line pts` plots connected 2D polylines through `(x, y)`, breaking at non-finite points.

### <a name="val-step"></a>`step`

```sml
val step : (real * real) vector -> layer2d
```

`step pts` plots a post-step staircase polyline connecting `(x, y)` observations.

### <a name="val-ribbon"></a>`ribbon`

```sml
val ribbon : {x : real, yLo : real, yHi : real} vector -> layer2d
```

`ribbon rows` plots a shaded vertical band spanning `yLo` to `yHi` across `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ribbon.x"></a>`x` | `real` |  |
| <a name="fld-ribbon.ylo"></a>`yLo` | `real` |  |
| <a name="fld-ribbon.yhi"></a>`yHi` | `real` |  |

### <a name="val-errorbars"></a>`errorBars`

```sml
val errorBars : {x : real, y : real, yLo : real, yHi : real} vector -> layer2d
```

`errorBars rows` plots center markers with capped vertical intervals `[yLo, yHi]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-errorbars.x"></a>`x` | `real` |  |
| <a name="fld-errorbars.y"></a>`y` | `real` |  |
| <a name="fld-errorbars.ylo"></a>`yLo` | `real` |  |
| <a name="fld-errorbars.yhi"></a>`yHi` | `real` |  |

### <a name="val-hline"></a>`hline`

```sml
val hline : real -> layer2d
```

`hline y` draws a horizontal reference line across the full plot width at `y`.

### <a name="val-vline"></a>`vline`

```sml
val vline : real -> layer2d
```

`vline x` draws a vertical reference line across the full plot height at `x`.

### <a name="val-abline"></a>`abline`

```sml
val abline : {intercept : real, slope : real} -> layer2d
```

`abline cfg` draws a reference line `y = #intercept cfg + #slope cfg * x` across the plot width.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abline.intercept"></a>`intercept` | `real` |  |
| <a name="fld-abline.slope"></a>`slope` | `real` |  |

### <a name="val-textannot"></a>`textAnnot`

```sml
val textAnnot : {x : real, y : real, text : string} -> layer2d
```

`textAnnot cfg` places prose or inline `$...$` LaTeX math `#text cfg` at data coordinate `(#x cfg, #y cfg)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-textannot.x"></a>`x` | `real` |  |
| <a name="fld-textannot.y"></a>`y` | `real` |  |
| <a name="fld-textannot.text"></a>`text` | `string` |  |

### <a name="val-histogram"></a>`histogram`

```sml
val histogram : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d
```

`histogram cfg xs` bins `xs` with [`Stats.histogram`](../../math/sig/STATS.md#val-histogram) and plots count or density bars.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-histogram.bins"></a>`bins` | `Stats.bin_rule` |  |
| <a name="fld-histogram.density"></a>`density` | `bool` |  |

### <a name="val-freqpoly"></a>`freqPoly`

```sml
val freqPoly : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d
```

`freqPoly cfg xs` plots a frequency polygon connecting the midpoints of [`Stats.histogram`](../../math/sig/STATS.md#val-histogram) bins.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-freqpoly.bins"></a>`bins` | `Stats.bin_rule` |  |
| <a name="fld-freqpoly.density"></a>`density` | `bool` |  |

### <a name="val-kde"></a>`kde`

```sml
val kde : {bandwidth : Stats.bw_rule, filled : bool} -> real vector -> layer2d
```

`kde cfg xs` plots a 1D kernel density estimate computed via [`Stats.kde1d`](../../math/sig/STATS.md#val-kde1d), optionally filled.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kde.bandwidth"></a>`bandwidth` | `Stats.bw_rule` |  |
| <a name="fld-kde.filled"></a>`filled` | `bool` |  |

### <a name="val-kde2dcontour"></a>`kde2dContour`

```sml
val kde2dContour : {grid : int * int, levels : int, filled : bool} -> real vector * real vector -> layer2d
```

`kde2dContour cfg (xs, ys)` computes a 2D KDE via [`Stats.kde2d`](../../math/sig/STATS.md#val-kde2d) and plots contours or filled bands.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kde2dcontour.grid"></a>`grid` | `int * int` |  |
| <a name="fld-kde2dcontour.levels"></a>`levels` | `int` |  |
| <a name="fld-kde2dcontour.filled"></a>`filled` | `bool` |  |

### <a name="val-hexbin"></a>`hexbin`

```sml
val hexbin : {bins : int} -> (real * real) vector -> layer2d
```

`hexbin cfg pts` aggregates 2D points into hexagonal bins colored by bin count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hexbin.bins"></a>`bins` | `int` |  |

### <a name="val-boxplot"></a>`boxplot`

```sml
val boxplot : {notched : bool} -> (string * real vector) list -> layer2d
```

`boxplot cfg groups` draws Tukey boxplots (with optional 95% notches) for labeled groups.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxplot.notched"></a>`notched` | `bool` |  |

### <a name="val-violin"></a>`violin`

```sml
val violin : {showBoxplot : bool} -> (string * real vector) list -> layer2d
```

`violin cfg groups` draws mirrored 1D KDE violin distributions with optional inner boxplots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-violin.showboxplot"></a>`showBoxplot` | `bool` |  |

### <a name="val-ridgeline"></a>`ridgeline`

```sml
val ridgeline : {overlap : real} -> (string * real vector) list -> layer2d
```

`ridgeline cfg groups` draws vertically stacked overlapping density ridges for labeled groups.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgeline.overlap"></a>`overlap` | `real` |  |

### <a name="val-stripjitter"></a>`stripJitter`

```sml
val stripJitter : {seed : int} -> (string * real vector) list -> layer2d
```

`stripJitter cfg groups` draws deterministically jittered 1D strip points per labeled group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stripjitter.seed"></a>`seed` | `int` |  |

### <a name="val-bar"></a>`bar`

```sml
val bar : (string * real) list -> layer2d
```

`bar items` draws vertical categorical bars for `(category, value)` pairs with hit tags.

### <a name="val-groupedbar"></a>`groupedBar`

```sml
val groupedBar : (string * (string * real) list) list -> layer2d
```

`groupedBar groups` draws side-by-side multi-series bars per category with legend entries.

### <a name="val-stackedbar"></a>`stackedBar`

```sml
val stackedBar : (string * (string * real) list) list -> layer2d
```

`stackedBar groups` draws vertically stacked multi-series bars per category with legend entries.

### <a name="val-ecdf"></a>`ecdf`

```sml
val ecdf : {showConfidence95 : bool} -> real vector -> layer2d
```

`ecdf cfg xs` plots the empirical CDF step curve with optional 95% DKW simultaneous band.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdf.showconfidence95"></a>`showConfidence95` | `bool` |  |

### <a name="val-qqnorm"></a>`qqNorm`

```sml
val qqNorm : {showEnvelope95 : bool} -> real vector -> layer2d
```

`qqNorm cfg xs` plots a normal Q-Q diagram with quartile reference line and optional 95% envelope.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qqnorm.showenvelope95"></a>`showEnvelope95` | `bool` |  |

### <a name="val-qqdist"></a>`qqDist`

```sml
val qqDist : Dist.t -> real vector -> layer2d
```

`qqDist dist xs` plots a Q-Q diagram comparing sample `xs` against continuous distribution `dist`.

### <a name="val-smoothols"></a>`smoothOls`

```sml
val smoothOls : {showCi95 : bool} -> (real * real) vector -> layer2d
```

`smoothOls cfg pts` fits [`Stats.ols`](../../math/sig/STATS.md#val-ols) and draws the regression line with optional 95% confidence band.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothols.showci95"></a>`showCi95` | `bool` |  |

### <a name="val-smoothpoly"></a>`smoothPoly`

```sml
val smoothPoly : {degree : int, showCi95 : bool} -> (real * real) vector -> layer2d
```

`smoothPoly cfg pts` fits [`Stats.polyFit`](../../math/sig/STATS.md#val-polyfit) of `#degree cfg` with optional 95% confidence band.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothpoly.degree"></a>`degree` | `int` |  |
| <a name="fld-smoothpoly.showci95"></a>`showCi95` | `bool` |  |

### <a name="val-smoothloess"></a>`smoothLoess`

```sml
val smoothLoess : {span : real, degree : int, showCi95 : bool} -> (real * real) vector -> layer2d
```

`smoothLoess cfg pts` fits Cleveland [`Stats.loess`](../../math/sig/STATS.md#val-loess) with optional pointwise 95% confidence band.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothloess.span"></a>`span` | `real` |  |
| <a name="fld-smoothloess.degree"></a>`degree` | `int` |  |
| <a name="fld-smoothloess.showci95"></a>`showCi95` | `bool` |  |

### <a name="val-heatmap"></a>`heatmap`

```sml
val heatmap : {xLabels : string vector, yLabels : string vector, annotate : bool} -> real vector vector -> layer2d
```

`heatmap cfg mat` plots a labeled 2D matrix heatmap with colorbar and optional value annotations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heatmap.xlabels"></a>`xLabels` | `string vector` |  |
| <a name="fld-heatmap.ylabels"></a>`yLabels` | `string vector` |  |
| <a name="fld-heatmap.annotate"></a>`annotate` | `bool` |  |

### <a name="val-corrmatrix"></a>`corrMatrix`

```sml
val corrMatrix : {names : string vector, annotate : bool} -> real vector vector -> layer2d
```

`corrMatrix cfg series` computes pairwise Pearson correlations and plots a diverging `[-1, 1]` heatmap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-corrmatrix.names"></a>`names` | `string vector` |  |
| <a name="fld-corrmatrix.annotate"></a>`annotate` | `bool` |  |

## Composable Layer Modifiers

### <a name="val-withlabel"></a>`withLabel`

```sml
val withLabel : string -> layer2d -> layer2d
```

`withLabel lbl layer` assigns legend and picking series label `lbl` to 2D `layer`.

### <a name="val-withcolor"></a>`withColor`

```sml
val withColor : Color.t -> layer2d -> layer2d
```

`withColor col layer` sets the primary stroke or marker color of 2D `layer`.

### <a name="val-withfillcolor"></a>`withFillColor`

```sml
val withFillColor : Color.t -> layer2d -> layer2d
```

`withFillColor col layer` sets the interior fill color of 2D `layer`.

### <a name="val-withlinewidth"></a>`withLineWidth`

```sml
val withLineWidth : real -> layer2d -> layer2d
```

`withLineWidth w layer` sets the stroke width in points of 2D `layer`.

### <a name="val-withdash"></a>`withDash`

```sml
val withDash : real list -> layer2d -> layer2d
```

`withDash pat layer` sets the dash length pattern in points of 2D `layer`.

### <a name="val-withopacity"></a>`withOpacity`

```sml
val withOpacity : real -> layer2d -> layer2d
```

`withOpacity alpha layer` sets the opacity multiplier in `[0, 1]` of 2D `layer`.

### <a name="val-withmarker"></a>`withMarker`

```sml
val withMarker : marker * real -> layer2d -> layer2d
```

`withMarker (mk, radiusPt) layer` sets marker shape `mk` and radius `radiusPt` on 2D `layer`.

### <a name="val-withcolormap"></a>`withColormap`

```sml
val withColormap : (real * Color.t) list -> layer2d -> layer2d
```

`withColormap cmap layer` overrides the continuous colormap stops on 2D `layer`.

### <a name="val-withlabel3d"></a>`withLabel3d`

```sml
val withLabel3d : string -> layer3d -> layer3d
```

`withLabel3d lbl layer` assigns series label `lbl` to 3D `layer`.

### <a name="val-withcolor3d"></a>`withColor3d`

```sml
val withColor3d : Color.t -> layer3d -> layer3d
```

`withColor3d col layer` sets the primary color of 3D `layer`.

### <a name="val-withcolormap3d"></a>`withColormap3d`

```sml
val withColormap3d : (real * Color.t) list -> layer3d -> layer3d
```

`withColormap3d cmap layer` overrides the surface colormap stops on 3D `layer`.

### <a name="val-withopacity3d"></a>`withOpacity3d`

```sml
val withOpacity3d : real -> layer3d -> layer3d
```

`withOpacity3d alpha layer` sets the surface or curve opacity in `[0, 1]` of 3D `layer`.

## Plot Builders &amp; Multi-Panel Composition

### <a name="val-plot2d"></a>`plot2d`

```sml
val plot2d : layer2d list -> plot2d
```

`plot2d layers` creates a 2D plot configured with [`PlotTheme.publication`](../sig/PLOT_THEME.md#val-publication) and `layers`.

### <a name="val-plot3d"></a>`plot3d`

```sml
val plot3d : layer3d list -> plot3d
```

`plot3d layers` creates a 3D plot configured with [`PlotTheme.publication`](../sig/PLOT_THEME.md#val-publication), orbit camera, and `layers`.

### <a name="val-withtitle"></a>`withTitle`

```sml
val withTitle : string -> plot2d -> plot2d
```

`withTitle txt p` sets the main title (supporting inline `$...$` LaTeX math) of `p`.

### <a name="val-withsubtitle"></a>`withSubtitle`

```sml
val withSubtitle : string -> plot2d -> plot2d
```

`withSubtitle txt p` sets the subtitle below the main title of `p`.

### <a name="val-withxlabel"></a>`withXLabel`

```sml
val withXLabel : string -> plot2d -> plot2d
```

`withXLabel txt p` sets the horizontal axis label of `p`.

### <a name="val-withylabel"></a>`withYLabel`

```sml
val withYLabel : string -> plot2d -> plot2d
```

`withYLabel txt p` sets the vertical axis label of `p`.

### <a name="val-withxlim"></a>`withXLim`

```sml
val withXLim : real * real -> plot2d -> plot2d
```

`withXLim (lo, hi) p` locks the explicit X data limits of `p` to `[lo, hi]`.

### <a name="val-withylim"></a>`withYLim`

```sml
val withYLim : real * real -> plot2d -> plot2d
```

`withYLim (lo, hi) p` locks the explicit Y data limits of `p` to `[lo, hi]`.

### <a name="val-withxscale"></a>`withXScale`

```sml
val withXScale : PlotScale.continuous -> plot2d -> plot2d
```

`withXScale sc p` sets the continuous horizontal axis scale of `p`.

### <a name="val-withyscale"></a>`withYScale`

```sml
val withYScale : PlotScale.continuous -> plot2d -> plot2d
```

`withYScale sc p` sets the continuous vertical axis scale of `p`.

### <a name="val-withxticks"></a>`withXTicks`

```sml
val withXTicks : PlotScale.tick list option -> plot2d -> plot2d
```

`withXTicks ticksOpt p` overrides the horizontal axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`.

### <a name="val-withyticks"></a>`withYTicks`

```sml
val withYTicks : PlotScale.tick list option -> plot2d -> plot2d
```

`withYTicks ticksOpt p` overrides the vertical axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`.

### <a name="val-withaspectequal"></a>`withAspectEqual`

```sml
val withAspectEqual : bool -> plot2d -> plot2d
```

`withAspectEqual flag p` enforces equal data-unit aspect ratio along X and Y when `flag` is `true`.

### <a name="val-withlegend"></a>`withLegend`

```sml
val withLegend : legend_pos -> plot2d -> plot2d
```

`withLegend pos p` sets legend placement `pos` on `p`.

### <a name="val-withtheme"></a>`withTheme`

```sml
val withTheme : PlotTheme.t -> plot2d -> plot2d
```

`withTheme th p` applies visual theme `th` to `p`.

### <a name="val-withsizept"></a>`withSizePt`

```sml
val withSizePt : real * real -> plot2d -> plot2d
```

`withSizePt (w, h) p` sets the canvas size of `p` in typographic points.

### <a name="val-withtitle3d"></a>`withTitle3d`

```sml
val withTitle3d : string -> plot3d -> plot3d
```

`withTitle3d txt p` sets the main title of 3D plot `p`.

### <a name="val-withaxislabels3d"></a>`withAxisLabels3d`

```sml
val withAxisLabels3d : string * string * string -> plot3d -> plot3d
```

`withAxisLabels3d (xl, yl, zl) p` sets the X, Y, and Z axis labels of 3D plot `p`.

### <a name="val-withcamera3d"></a>`withCamera3d`

```sml
val withCamera3d : {azimuthDeg : real, elevationDeg : real, distance : real} -> plot3d -> plot3d
```

`withCamera3d cfg p` configures the spherical orbit camera of 3D plot `p`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withcamera3d.azimuthdeg"></a>`azimuthDeg` | `real` |  |
| <a name="fld-withcamera3d.elevationdeg"></a>`elevationDeg` | `real` |  |
| <a name="fld-withcamera3d.distance"></a>`distance` | `real` |  |

### <a name="val-withhsr3d"></a>`withHsr3d`

```sml
val withHsr3d : Draw3d.hsr_mode -> plot3d -> plot3d
```

`withHsr3d mode p` selects the hidden-surface removal mode (`BspExactVector` or `DepthSortPainter`) for `p`.

### <a name="val-withtheme3d"></a>`withTheme3d`

```sml
val withTheme3d : PlotTheme.t -> plot3d -> plot3d
```

`withTheme3d th p` applies visual theme `th` to 3D plot `p`.

### <a name="val-withsizept3d"></a>`withSizePt3d`

```sml
val withSizePt3d : real * real -> plot3d -> plot3d
```

`withSizePt3d (w, h) p` sets the canvas size of 3D plot `p` in typographic points.

### <a name="val-single"></a>`single`

```sml
val single : plot2d -> figure
```

`single p` lifts a single 2D plot into a [`figure`](#type-figure).

### <a name="val-single3d"></a>`single3d`

```sml
val single3d : plot3d -> figure
```

`single3d p` lifts a single 3D plot into a [`figure`](#type-figure).

### <a name="val-grid"></a>`grid`

```sml
val grid : {rows : int, cols : int, gapPt : real} -> figure list -> figure
```

`grid cfg figs` arranges `figs` row-major in a `#rows cfg` by `#cols cfg` grid separated by `#gapPt cfg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grid.rows"></a>`rows` | `int` |  |
| <a name="fld-grid.cols"></a>`cols` | `int` |  |
| <a name="fld-grid.gappt"></a>`gapPt` | `real` |  |

### <a name="val-row"></a>`row`

```sml
val row : real -> figure list -> figure
```

`row gapPt figs` arranges `figs` horizontally in a single row separated by `gapPt`.

### <a name="val-col"></a>`col`

```sml
val col : real -> figure list -> figure
```

`col gapPt figs` arranges `figs` vertically in a single column separated by `gapPt`.

### <a name="val-pairs"></a>`pairs`

```sml
val pairs : {names : string vector, theme : PlotTheme.t} -> real vector vector -> figure
```

`pairs cfg series` builds a `p`\-by-`p` scatter and marginal density matrix for variable vectors `series`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pairs.names"></a>`names` | `string vector` |  |
| <a name="fld-pairs.theme"></a>`theme` | `PlotTheme.t` |  |

### <a name="val-jointplot"></a>`jointPlot`

```sml
val jointPlot : {title : string option, xLabel : string, yLabel : string, theme : PlotTheme.t} -> (real * real) vector -> figure
```

`jointPlot cfg pts` builds a main 2D scatter-and-smooth panel aligned with top and right marginal distributions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jointplot.title"></a>`title` | `string option` |  |
| <a name="fld-jointplot.xlabel"></a>`xLabel` | `string` |  |
| <a name="fld-jointplot.ylabel"></a>`yLabel` | `string` |  |
| <a name="fld-jointplot.theme"></a>`theme` | `PlotTheme.t` |  |

## Compiled Interactive ViewModel &amp; Pure Native Output

### <a name="type-panel2d_view"></a>`panel2d_view`

```sml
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
```

Resolved 2D panel viewport and invertible data/screen coordinate mappings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-panel2d_view.panelid"></a>`panelId` | `int` |  |
| <a name="fld-panel2d_view.screenrectpt"></a>`screenRectPt` | `Geom2d.box` |  |
| <a name="fld-panel2d_view.xscale"></a>`xScale` | `PlotScale.continuous` |  |
| <a name="fld-panel2d_view.yscale"></a>`yScale` | `PlotScale.continuous` |  |
| <a name="fld-panel2d_view.xlim"></a>`xLim` | `real * real` |  |
| <a name="fld-panel2d_view.ylim"></a>`yLim` | `real * real` |  |
| <a name="fld-panel2d_view.datatoscreen"></a>`dataToScreen` | `real * real -> Geom2d.point` |  |
| <a name="fld-panel2d_view.screentodata"></a>`screenToData` | `Geom2d.point -> (real * real) option` |  |

### <a name="type-panel3d_view"></a>`panel3d_view`

```sml
type panel3d_view = {
  panelId : int,
  screenRectPt : Geom2d.box,
  camera : Geom3d.camera,
  dataBox : Geom3d.box3
}
```

Resolved 3D panel viewport, orbit camera, and world-space data bounding box.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-panel3d_view.panelid"></a>`panelId` | `int` |  |
| <a name="fld-panel3d_view.screenrectpt"></a>`screenRectPt` | `Geom2d.box` |  |
| <a name="fld-panel3d_view.camera"></a>`camera` | `Geom3d.camera` |  |
| <a name="fld-panel3d_view.databox"></a>`dataBox` | `Geom3d.box3` |  |

### <a name="type-hit_target"></a>`hit_target`

```sml
datatype hit_target =
    HitPoint2d of {panelId : int, series : string, index : int, x : real, y : real}
  | HitCurve2d of {panelId : int, series : string}
  | HitBar of {panelId : int, series : string, category : string, value : real}
  | HitBoxplot of {panelId : int, category : string, stats : Stats.boxplot_stats}
  | HitLegendItem of {panelId : int, series : string}
  | HitPoint3d of {panelId : int, series : string, index : int, point : Geom3d.point3}
  | HitSurface3d of {panelId : int, series : string}
```

Semantic target identified by geometric picking in [`hitTestFigure`](#val-hittestfigure).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hitpoint2d"></a>`HitPoint2d` | `{panelId : int, series : string, index : int, x : real, y : real}` | Individual 2D scatter, bubble, error-bar, strip, or Q-Q data point. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint2d.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint2d.series"></a>`series` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint2d.index"></a>`index` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint2d.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint2d.y"></a>`y` | `real` |  |
| <a name="con-hitcurve2d"></a>`HitCurve2d` | `{panelId : int, series : string}` | Continuous 2D function, line, step, KDE, ECDF, or regression curve. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitcurve2d.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitcurve2d.series"></a>`series` | `string` |  |
| <a name="con-hitbar"></a>`HitBar` | `{panelId : int, series : string, category : string, value : real}` | Individual bar or histogram bin with category and value. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitbar.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitbar.series"></a>`series` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitbar.category"></a>`category` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitbar.value"></a>`value` | `real` |  |
| <a name="con-hitboxplot"></a>`HitBoxplot` | `{panelId : int, category : string, stats : Stats.boxplot_stats}` | Tukey boxplot group carrying computed quartile and whisker statistics. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitboxplot.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitboxplot.category"></a>`category` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitboxplot.stats"></a>`stats` | `Stats.boxplot_stats` |  |
| <a name="con-hitlegenditem"></a>`HitLegendItem` | `{panelId : int, series : string}` | Interactive legend row corresponding to a labeled series. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitlegenditem.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitlegenditem.series"></a>`series` | `string` |  |
| <a name="con-hitpoint3d"></a>`HitPoint3d` | `{panelId : int, series : string, index : int, point : Geom3d.point3}` | Individual 3D scatter point with world coordinates. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint3d.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint3d.series"></a>`series` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint3d.index"></a>`index` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitpoint3d.point"></a>`point` | `Geom3d.point3` |  |
| <a name="con-hitsurface3d"></a>`HitSurface3d` | `{panelId : int, series : string}` | 3D explicit, parametric, or complex surface mesh. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitsurface3d.panelid"></a>`panelId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitsurface3d.series"></a>`series` | `string` |  |

### <a name="type-compiled_figure"></a>`compiled_figure`

```sml
type compiled_figure = {
  scene : Draw.scene,
  panels2d : panel2d_view vector,
  panels3d : panel3d_view vector,
  hits : (int * hit_target) vector
}
```

Compiled figure combining the rendered 2D [`Draw.scene`](../../draw/sig/DRAW.md#type-scene), panel coordinate views, and picking table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiled_figure.scene"></a>`scene` | `Draw.scene` |  |
| <a name="fld-compiled_figure.panels2d"></a>`panels2d` | `panel2d_view vector` |  |
| <a name="fld-compiled_figure.panels3d"></a>`panels3d` | `panel3d_view vector` |  |
| <a name="fld-compiled_figure.hits"></a>`hits` | `(int * hit_target) vector` |  |

### <a name="val-compile"></a>`compile`

```sml
val compile : FontBook.t -> figure -> compiled_figure
```

`compile book fig` resolves domains, samples functions, lays out all panels, and builds a [`compiled_figure`](#type-compiled_figure).

**Example** `let val cf = compile (FontBook.default ()) (single (plot2d [scatter (Vector.fromList [(0.0, 0.0), (1.0, 1.0)])])) in Vector.length (#panels2d cf) = 1 end`

### <a name="val-hittestfigure"></a>`hitTestFigure`

```sml
val hitTestFigure : compiled_figure * Geom2d.point * real -> hit_target list
```

`hitTestFigure (cf, pt, tolPt)` returns semantic [`hit_target`](#type-hit_target)s hit at screen point `pt` within `tolPt`, topmost first.

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> figure -> Draw.scene
```

`toDraw book fig` compiles `fig` and returns its pure native [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : FontBook.t * {dpi : real} -> figure -> Image.t
```

`toImage (book, cfg) fig` compiles `fig` and rasterizes it at `#dpi cfg` into a pure native [`Image.t`](../../image/sig/IMAGE.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimage.dpi"></a>`dpi` | `real` |  |

---

<sub>Generated by runedoc from lib/plot/plot\_sig.sml; do not edit.</sub>
