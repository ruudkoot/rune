# signature PLOT

[Mathematical and statistical plotting](../README.md) &rsaquo; Graphics &rsaquo; **PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 113 of 113 entries documented |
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
  type <a href="#type-figure">figure</a> = VizFigure.t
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
  val <a href="#val-withxscale">withXScale</a> : VizScale.continuous -&gt; plot2d -&gt; plot2d
  val <a href="#val-withyscale">withYScale</a> : VizScale.continuous -&gt; plot2d -&gt; plot2d
  val <a href="#val-withxticks">withXTicks</a> : VizScale.tick list option -&gt; plot2d -&gt; plot2d
  val <a href="#val-withyticks">withYTicks</a> : VizScale.tick list option -&gt; plot2d -&gt; plot2d
  val <a href="#val-withaspectequal">withAspectEqual</a> : bool -&gt; plot2d -&gt; plot2d
  val <a href="#val-withlegend">withLegend</a> : legend_pos -&gt; plot2d -&gt; plot2d
  val <a href="#val-withtheme">withTheme</a> : PlotTheme.t -&gt; plot2d -&gt; plot2d
  val <a href="#val-withsizept">withSizePt</a> : real * real -&gt; plot2d -&gt; plot2d
  val <a href="#val-withtitle3d">withTitle3d</a> : string -&gt; plot3d -&gt; plot3d
  val <a href="#val-withsubtitle3d">withSubtitle3d</a> : string -&gt; plot3d -&gt; plot3d
  val <a href="#val-withaxislabels3d">withAxisLabels3d</a> : string * string * string -&gt; plot3d -&gt; plot3d
  val <a href="#val-withxlim3d">withXLim3d</a> : real * real -&gt; plot3d -&gt; plot3d
  val <a href="#val-withylim3d">withYLim3d</a> : real * real -&gt; plot3d -&gt; plot3d
  val <a href="#val-withzlim3d">withZLim3d</a> : real * real -&gt; plot3d -&gt; plot3d
  val <a href="#val-withcamera3d">withCamera3d</a> : {<a href="#fld-withcamera3d.azimuthdeg">azimuthDeg</a> : real, <a href="#fld-withcamera3d.elevationdeg">elevationDeg</a> : real, <a href="#fld-withcamera3d.distance">distance</a> : real} -&gt; plot3d -&gt; plot3d
  val <a href="#val-withhsr3d">withHsr3d</a> : Draw3d.hsr_mode -&gt; plot3d -&gt; plot3d
  val <a href="#val-withlegend3d">withLegend3d</a> : legend_pos -&gt; plot3d -&gt; plot3d
  val <a href="#val-withtheme3d">withTheme3d</a> : PlotTheme.t -&gt; plot3d -&gt; plot3d
  val <a href="#val-withsizept3d">withSizePt3d</a> : real * real -&gt; plot3d -&gt; plot3d
  val <a href="#val-topanel">toPanel</a> : plot2d -&gt; VizFigure.panel
  val <a href="#val-topanel3d">toPanel3d</a> : plot3d -&gt; VizFigure.panel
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
    <a href="#fld-panel2d_view.xscale">xScale</a> : VizScale.continuous,
    <a href="#fld-panel2d_view.yscale">yScale</a> : VizScale.continuous,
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
type figure = VizFigure.t
```

Composable single-panel or multi-panel figure layout unified with [`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t).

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

![Sine curve y = sin x over the default domain.](../fig/PLOT-val-fun2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Sine curve $y = \\sin(x)$" (plot2d [fun2d Math.sin]))))
```

</details>

**Example** `let val sc = toDraw (FontBook.default ()) (single (plot2d [fun2d Math.sin])) in #widthPt sc > 0.0 end`

### <a name="val-fun2drange"></a>`fun2dRange`

```sml
val fun2dRange : (real * real) * (real -> real) -> layer2d
```

`fun2dRange ((a, b), f)` creates an adaptive 2D curve layer for `y = f x` over `[a, b]` with pole splitting.

![Tangent curve y = tan x on \[\~4, 4\] with pole splitting at asymptotes.](../fig/PLOT-val-fun2drange.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Pole splitting: $y = \\tan(x)$"
      (withYLim (~6.0, 6.0)
        (plot2d [fun2dRange ((~4.0, 4.0), Math.tan)])))))
```

</details>

### <a name="val-funband2d"></a>`funBand2d`

```sml
val funBand2d : (real * real) * (real -> real) * (real -> real) -> layer2d
```

`funBand2d ((a, b), fLo, fHi)` creates a shaded band between `fLo x` and `fHi x` over `[a, b]`.

![Shaded envelope sin x +/- 0.3 around sin x over \[0, 2pi\].](../fig/PLOT-val-funband2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Function band $\\sin(x) \\pm 0.3$"
      (plot2d [
        funBand2d ((0.0, 6.28318),
          fn x => Math.sin x - 0.3, fn x => Math.sin x + 0.3),
        fun2dRange ((0.0, 6.28318), Math.sin)
      ]))))
```

</details>

### <a name="val-parametric2d"></a>`parametric2d`

```sml
val parametric2d : (real * real) * (real -> real * real) -> layer2d
```

`parametric2d ((t0, t1), f)` creates an adaptive 2D parametric curve `(x, y) = f t` over `[t0, t1]`.

![Lissajous curve (sin (3 t), sin (2 t)) over \[0, 2pi\] with equal aspect ratio.](../fig/PLOT-val-parametric2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withAspectEqual true
      (withTitle "Lissajous $(\\sin 3t, \\sin 2t)$"
        (plot2d [
          parametric2d ((0.0, 6.283185),
            fn t => (Math.sin (3.0 * t), Math.sin (2.0 * t)))
        ])))))
```

</details>

### <a name="val-polar2d"></a>`polar2d`

```sml
val polar2d : (real * real) * (real -> real) -> layer2d
```

`polar2d ((th0, th1), f)` creates an adaptive 2D polar curve `r = f theta` over `[th0, th1]`.

![Four-petal polar rose r = cos (2 theta) over \[0, 2pi\].](../fig/PLOT-val-polar2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withAspectEqual true
      (withTitle "Polar rose $r = \\cos(2\\theta)$"
        (plot2d [
          polar2d ((0.0, 6.283185), fn th => Math.cos (2.0 * th))
        ])))))
```

</details>

### <a name="val-implicit2d"></a>`implicit2d`

```sml
val implicit2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real) -> layer2d
```

`implicit2d (cfg, f)` extracts the zero contour `f (x, y) = 0` via asymptotic-decider Marching Squares.

![Implicit Cassini oval zero contour (x^2 + y^2)^2 - 2(x^2 - y^2) = 0.1.](../fig/PLOT-val-implicit2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withAspectEqual true
      (withTitle "Implicit Cassini oval"
        (plot2d [
          implicit2d (
            {xRange = (~1.7, 1.7), yRange = (~1.1, 1.1), grid = (48, 48)},
            fn (x, y) =>
              let val r2 = x * x + y * y
              in r2 * r2 - 2.0 * (x * x - y * y) - 0.1 end)
        ])))))
```

</details>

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

![Shaded feasible region x^2 + y^2 \<= 4 above the parabola y = x^2 - 1.](../fig/PLOT-val-inequality2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withAspectEqual true
      (withTitle "Feasible region $x^2 + y^2 \\le 4,\\; y \\ge x^2 - 1$"
        (plot2d [
          inequality2d (
            {xRange = (~2.2, 2.2), yRange = (~1.5, 2.2), grid = (56, 56)},
            fn (x, y) => x * x + y * y <= 4.0 andalso y >= x * x - 1.0)
        ])))))
```

</details>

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

![Unfilled Marching Squares contour lines of sin x \* cos y with inline level labels.](../fig/PLOT-val-contour2d-lines.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Contour lines $z = \\sin(x)\\cos(y)$"
      (plot2d [
        contour2d ({
          xRange = (~3.14159, 3.14159), yRange = (~3.14159, 3.14159),
          grid = (40, 40), levels = 8, filled = false, showLabels = true
        }, fn (x, y) => Math.sin x * Math.cos y)
      ]))))
```

</details>

![Filled Marching Squares isobands of sin x \* cos y with inline labels and colorbar.](../fig/PLOT-val-contour2d-filled.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Filled contours $z = \\sin(x)\\cos(y)$"
      (plot2d [
        contour2d ({
          xRange = (~3.14159, 3.14159), yRange = (~3.14159, 3.14159),
          grid = (36, 36), levels = 8, filled = true, showLabels = true
        }, fn (x, y) => Math.sin x * Math.cos y)
      ]))))
```

</details>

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

![Rotational 2D vector field (\~y, x) sampled on a 14x14 grid.](../fig/PLOT-val-quiver2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withAspectEqual true
      (withTitle "Rotational vector field $(-y, x)$"
        (plot2d [
          quiver2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (14, 14)},
            fn (x, y) => (~y, x))
        ])))))
```

</details>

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

![Evenly spaced Jobard-Lefer streamlines for a damped vortex flow field.](../fig/PLOT-val-stream2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withAspectEqual true
      (withTitle "Jobard-Lefer streamlines"
        (plot2d [
          stream2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), density = 1.0},
            fn (x, y) => (~y - 0.15 * x, x - 0.15 * y))
        ])))))
```

</details>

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

![Direction field for the scalar ODE y' = y - x^2 + 1.](../fig/PLOT-val-odedirectionfield2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Direction field $y' = y - x^2 + 1$"
      (plot2d [
        odeDirectionField2d (
          {xRange = (~2.0, 2.0), yRange = (~2.0, 3.0), grid = (16, 14)},
          fn (x, y) => y - x * x + 1.0)
      ]))))
```

</details>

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

`odePhase2d (cfg, rhs)` integrates autonomous 2D ODE trajectories from `#initials cfg` via [`Ode.solveIvp`](../../math/float/sig/ODE.md#val-solveivp).

![Damped pendulum phase portrait integrated with Ode.solveIvp over a direction field.](../fig/PLOT-val-odephase2d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Damped pendulum phase portrait"
      (plot2d [
        withOpacity 0.35 (
          odeDirectionField2d (
            {xRange = (~3.0, 3.0), yRange = (~2.5, 2.5), grid = (15, 13)},
            fn (x, y) => ~0.3 * y - Math.sin x)),
        odePhase2d ({
          xRange = (~3.0, 3.0), yRange = (~2.5, 2.5),
          initials = [(~2.5, 1.5), (0.0, 2.0), (2.5, ~1.5), (~1.2, ~1.8)],
          tSpan = (0.0, 12.0), odeOptions = Ode.defaultOptions
        }, fn (x, y) => (y, ~0.3 * y - Math.sin x))
      ]))))
```

</details>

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

![Perceptual Oklch complex domain coloring of (z^2 - 1) / (z + 2i) with phase and modulus contours.](../fig/PLOT-val-complexdomain.svg)

<details><summary>Code</summary>

```sml
let
  fun f z =
    Complex.divide (
      Complex.sub (Complex.mul (z, z), Complex.one),
      Complex.add (z, Complex.rect (0.0, 2.0)))
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withAspectEqual true
        (withTitle "Complex domain $f(z) = \\frac{z^2 - 1}{z + 2i}$"
          (plot2d [
            complexDomain ({
              reRange = (~2.5, 2.5), imRange = (~3.0, 2.0),
              grid = (120, 120), phaseContours = true, modContours = true
            }, f)
          ])))))
end
```

</details>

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

![3D trefoil knot space curve (sin t + 2 sin 2t, cos t - 2 cos 2t, -sin 3t).](../fig/PLOT-val-curve3d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single3d (withSizePt3d (400.0, 260.0)
    (withTitle3d "3D trefoil knot"
      (plot3d [
        curve3d ((0.0, 6.283185), fn t =>
          Geom3d.pt3 (
            Math.sin t + 2.0 * Math.sin (2.0 * t),
            Math.cos t - 2.0 * Math.cos (2.0 * t),
            ~(Math.sin (3.0 * t))))
      ]))))
```

</details>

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

![Sombrero surface z = sin(r) / r with wireframe mesh and projected floor contours.](../fig/PLOT-val-surface3d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single3d (withSizePt3d (400.0, 260.0)
    (withTitle3d "Sombrero $z = \\sin(r)/r$"
      (plot3d [
        surface3d ({
          xRange = (~6.0, 6.0), yRange = (~6.0, 6.0),
          grid = (11, 11), wireframe = true, floorContours = true
        }, fn (x, y) =>
          let val r = Math.sqrt (x * x + y * y)
          in if r < 1.0e~6 then 1.0 else Math.sin r / r end)
      ]))))
```

</details>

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

![Shaded 3D parametric torus surface with wireframe overlay.](../fig/PLOT-val-parametricsurface3d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single3d (withSizePt3d (400.0, 260.0)
    (withTitle3d "Parametric 3D torus"
      (plot3d [
        parametricSurface3d ({
          uRange = (0.0, 6.283185), vRange = (0.0, 6.283185),
          grid = (14, 10), wireframe = true
        }, fn (u, v) =>
          let val c = 2.0 + 0.7 * Math.cos v
          in Geom3d.pt3 (c * Math.cos u, c * Math.sin u, 0.7 * Math.sin v) end)
      ]))))
```

</details>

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

![3D Riemann modulus surface of f(z) = z^2 - 1 colored by Oklch phase.](../fig/PLOT-val-complexsurface3d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single3d (withSizePt3d (400.0, 260.0)
    (withTitle3d "Complex surface $|z^2 - 1|$"
      (plot3d [
        complexSurface3d ({
          reRange = (~1.8, 1.8), imRange = (~1.8, 1.8),
          grid = (12, 12), maxModulus = 4.0
        }, fn z => Complex.sub (Complex.mul (z, z), Complex.one))
      ]))))
```

</details>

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

![3D helical spiral point cloud rendered with depth-projected markers.](../fig/PLOT-val-scatter3d.svg)

<details><summary>Code</summary>

```sml
let
  val pts = Vector.tabulate (60, fn i =>
    let val t = 0.25 * Real.fromInt i
    in Geom3d.pt3 (Math.cos t, Math.sin t, t * 0.2) end)
in
  toDraw (FontBook.default ())
    (single3d (withSizePt3d (400.0, 260.0)
      (withTitle3d "3D spiral scatter" (plot3d [scatter3d pts]))))
end
```

</details>

### <a name="val-quiver3d"></a>`quiver3d`

```sml
val quiver3d : {
  box : Geom3d.box3,
  grid : int * int * int
} * (Geom3d.point3 -> Geom3d.vec3) -> layer3d
```

`quiver3d (cfg, vf)` plots a 3D vector arrow field for `vf` over `#box cfg`.

![3D swirling vector field over a cubic bounding box.](../fig/PLOT-val-quiver3d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single3d (withSizePt3d (400.0, 260.0)
    (withTitle3d "3D vector field"
      (plot3d [
        quiver3d ({
          box = {minX = ~1.5, maxX = 1.5, minY = ~1.5, maxY = 1.5,
                 minZ = 0.0, maxZ = 2.0},
          grid = (4, 4, 3)
        }, fn p => Geom3d.vec3 (~(#y p), #x p, 0.35))
      ]))))
```

</details>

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

`odeTrajectory3d (cfg, rhs)` integrates 3D ODE trajectories from `#initials cfg` via [`Ode.solveIvp`](../../math/float/sig/ODE.md#val-solveivp).

![Lorenz strange attractor trajectory integrated via Ode.solveIvp.](../fig/PLOT-val-odetrajectory3d.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single3d (withSizePt3d (400.0, 260.0)
    (withTitle3d "Lorenz attractor"
      (plot3d [
        odeTrajectory3d ({
          initials = [Geom3d.pt3 (1.0, 1.0, 1.0)],
          tSpan = (0.0, 20.0), odeOptions = Ode.defaultOptions
        }, fn (_, p) =>
          let val x = #x p val y = #y p val z = #z p
          in Geom3d.vec3 (10.0 * (y - x), x * (28.0 - z) - y,
                          x * y - (8.0 / 3.0) * z)
          end)
      ]))))
```

</details>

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

![Two-series 2D scatter plot with distinct point markers and an automatic legend.](../fig/PLOT-val-scatter.svg)

<details><summary>Code</summary>

```sml
let
  fun gen (seed, cx, cy, n) =
    let
      fun loop (0, _, acc) = Vector.fromList (List.rev acc)
        | loop (k, g, acc) =
            let
              val (u1, g1) = Random.real g
              val (u2, g2) = Random.real g1
              val r = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
              val th = 6.283185 * u2
            in
              loop (k - 1, g2, (cx + 0.65 * r * Math.cos th, cy + 0.65 * r * Math.sin th) :: acc)
            end
    in loop (n, Random.fromSeed seed, []) end
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Multi-series scatter plot"
        (withXLabel "$x$" (withYLabel "$y$"
          (withLegend LegendTopLeft
            (plot2d [
              withLabel "Cluster A" (withMarker (MarkerCircle, 3.0) (scatter (gen (0w11, 1.5, 2.0, 35)))),
              withLabel "Cluster B" (withMarker (MarkerTriangle, 3.3) (scatter (gen (0w17, 3.8, 3.6, 35))))
            ])))))))
end
```

</details>

### <a name="val-bubble"></a>`bubble`

```sml
val bubble : (real * real * real) vector -> layer2d
```

`bubble pts` plots 2D points `(x, y, size)` with area-scaled circular markers.

![Area-scaled bubble chart encoding a third quantitative dimension in marker area.](../fig/PLOT-val-bubble.svg)

<details><summary>Code</summary>

```sml
let
  val pts = Vector.tabulate (24, fn i =>
    let
      val x = 0.4 + 0.35 * Real.fromInt i
      val y = 2.0 + 1.4 * Math.sin (0.65 * x) + 0.22 * x
      val sz = 1.0 + 4.0 * (0.5 + 0.5 * Math.cos (0.8 * x))
    in (x, y, sz) end)
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Area-scaled bubble chart"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [bubble pts]))))))
end
```

</details>

### <a name="val-line"></a>`line`

```sml
val line : (real * real) vector -> layer2d
```

`line pts` plots connected 2D polylines through `(x, y)`, breaking at non-finite points.

![Multi-series connected polylines with a non-finite gap break and dashed reference curve.](../fig/PLOT-val-line.svg)

<details><summary>Code</summary>

```sml
let
  val nan = 0.0 / 0.0
  val obs = Vector.tabulate (36, fn i =>
    let val x = 0.25 * Real.fromInt i
    in
      if i >= 16 andalso i <= 18 then (x, nan)
      else (x, Math.sin x + 0.12 * Math.cos (3.0 * x))
    end)
  val refCurve = Vector.tabulate (36, fn i =>
    let val x = 0.25 * Real.fromInt i
    in (x, 0.85 * Math.sin x) end)
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Polylines with finite-gap break"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            withLabel "Measured" (withMarker (MarkerCircle, 2.0) (line obs)),
            withLabel "Model" (withDash [4.0, 3.0] (line refCurve))
          ]))))))
end
```

</details>

### <a name="val-step"></a>`step`

```sml
val step : (real * real) vector -> layer2d
```

`step pts` plots a post-step staircase polyline connecting `(x, y)` observations.

![Post-step staircase curve for discrete-time state transitions.](../fig/PLOT-val-step.svg)

<details><summary>Code</summary>

```sml
let
  val pts = Vector.tabulate (18, fn i =>
    let val t = Real.fromInt i
    in (t, 1.5 + Math.sin (0.45 * t) + 0.08 * t) end)
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Post-step staircase curve"
        (withXLabel "Step $k$" (withYLabel "Level"
          (plot2d [withLineWidth 1.7 (step pts)]))))))
end
```

</details>

### <a name="val-ribbon"></a>`ribbon`

```sml
val ribbon : {x : real, yLo : real, yHi : real} vector -> layer2d
```

`ribbon rows` plots a shaded vertical band spanning `yLo` to `yHi` across `x`.

![Shaded vertical uncertainty band \[yLo, yHi\] enclosing a mean curve.](../fig/PLOT-val-ribbon.svg)

<details><summary>Code</summary>

```sml
let
  val xs = List.tabulate (41, fn i => 0.2 * Real.fromInt i)
  val band = Vector.fromList (List.map (fn x =>
    let
      val m = Math.sin x + 0.15 * x
      val w = 0.25 + 0.12 * Math.cos (0.5 * x)
    in {x = x, yLo = m - w, yHi = m + w} end) xs)
  val curve = Vector.fromList (List.map (fn x => (x, Math.sin x + 0.15 * x)) xs)
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Shaded uncertainty ribbon"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            withLabel "95\\% band" (ribbon band),
            withLabel "Mean" (line curve)
          ]))))))
end
```

</details>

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

![Experimental observations with capped vertical \[yLo, yHi\] error bars.](../fig/PLOT-val-errorbars.svg)

<details><summary>Code</summary>

```sml
let
  val rows = Vector.tabulate (12, fn i =>
    let
      val x = 0.5 + 0.6 * Real.fromInt i
      val y = 1.4 + 0.8 * Math.sin (0.65 * x)
      val e = 0.18 + 0.12 * Real.abs (Math.cos x)
    in {x = x, y = y, yLo = y - e, yHi = y + e} end)
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Capped vertical error bars"
        (withXLabel "$x$" (withYLabel "Response"
          (plot2d [errorBars rows]))))))
end
```

</details>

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

`hline y` draws a horizontal reference line across the full plot width at `y` (see [`abline`](#val-abline) for a composite reference-annotation figure).

### <a name="val-vline"></a>`vline`

```sml
val vline : real -> layer2d
```

`vline x` draws a vertical reference line across the full plot height at `x` (see [`abline`](#val-abline) for a composite reference-annotation figure).

### <a name="val-abline"></a>`abline`

```sml
val abline : {intercept : real, slope : real} -> layer2d
```

`abline cfg` draws a reference line `y = #intercept cfg + #slope cfg * x` across the plot width.

![Composite reference annotations combining hline, vline, abline, and textAnnot with inline LaTeX math.](../fig/PLOT-val-abline.svg)

<details><summary>Code</summary>

```sml
let
  val pts = Vector.tabulate (20, fn i =>
    let
      val x = 0.25 * Real.fromInt i
      val y = 0.5 + 0.85 * x + 0.35 * Math.sin (2.3 * x)
    in (x, y) end)
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Reference lines and text annotation"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            withLabel "Samples" (scatter pts),
            withLabel "$y = 0.85x + 0.5$" (abline {intercept = 0.5, slope = 0.85}),
            withColor (Color.fromRgb8 (140, 145, 155)) (hline 2.5),
            withColor (Color.fromRgb8 (140, 145, 155)) (vline 2.4),
            textAnnot {x = 0.3, y = 4.1, text = "$y = mx + b$"}
          ]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abline.intercept"></a>`intercept` | `real` |  |
| <a name="fld-abline.slope"></a>`slope` | `real` |  |

### <a name="val-textannot"></a>`textAnnot`

```sml
val textAnnot : {x : real, y : real, text : string} -> layer2d
```

`textAnnot cfg` places prose or inline `$...$` LaTeX math `#text cfg` at data coordinate `(#x cfg, #y cfg)` (see [`abline`](#val-abline) for a composite figure).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-textannot.x"></a>`x` | `real` |  |
| <a name="fld-textannot.y"></a>`y` | `real` |  |
| <a name="fld-textannot.text"></a>`text` | `string` |  |

### <a name="val-histogram"></a>`histogram`

```sml
val histogram : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d
```

`histogram cfg xs` bins `xs` with [`Stats.histogram`](../../stats-core/sig/STATS_DESC.md#val-histogram) and plots count or density bars.

![Density-normalized histogram using the FreedmanDiaconis bin-width rule.](../fig/PLOT-val-histogram.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, z :: acc) end
  val xs = sample (100, Random.fromSeed 0w8, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Freedman-Diaconis density histogram"
        (withXLabel "$x$" (withYLabel "Density"
          (plot2d [histogram {bins = Stats.FreedmanDiaconis, density = true} xs]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-histogram.bins"></a>`bins` | `Stats.bin_rule` |  |
| <a name="fld-histogram.density"></a>`density` | `bool` |  |

### <a name="val-freqpoly"></a>`freqPoly`

```sml
val freqPoly : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d
```

`freqPoly cfg xs` plots a frequency polygon connecting the midpoints of [`Stats.histogram`](../../stats-core/sig/STATS_DESC.md#val-histogram) bins.

![Frequency polygon tracing bin midpoints over a faint reference histogram.](../fig/PLOT-val-freqpoly.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, z :: acc) end
  val xs = sample (90, Random.fromSeed 0w9, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Frequency polygon"
        (withXLabel "$x$" (withYLabel "Density"
          (plot2d [
            withOpacity 0.28 (histogram {bins = Stats.Scott, density = true} xs),
            withLabel "Freq. polygon" (freqPoly {bins = Stats.Scott, density = true} xs)
          ]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-freqpoly.bins"></a>`bins` | `Stats.bin_rule` |  |
| <a name="fld-freqpoly.density"></a>`density` | `bool` |  |

### <a name="val-kde"></a>`kde`

```sml
val kde : {bandwidth : Stats.bw_rule, filled : bool} -> real vector -> layer2d
```

`kde cfg xs` plots a 1D kernel density estimate computed via [`Stats.kde1d`](../../stats-core/sig/STATS_DESC.md#val-kde1d), optionally filled.

![Filled 1D kernel density estimate of a bimodal sample using SheatherJones bandwidth.](../fig/PLOT-val-kde.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
          val mu = if k mod 2 = 0 then ~1.4 else 1.5
        in sample (k - 1, g2, (mu + 0.65 * z) :: acc) end
  val xs = sample (80, Random.fromSeed 0w10, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "1D KDE (Sheather-Jones)"
        (withXLabel "$x$" (withYLabel "Density"
          (plot2d [kde {bandwidth = Stats.SheatherJones, filled = true} xs]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kde.bandwidth"></a>`bandwidth` | `Stats.bw_rule` |  |
| <a name="fld-kde.filled"></a>`filled` | `bool` |  |

### <a name="val-kde2dcontour"></a>`kde2dContour`

```sml
val kde2dContour : {grid : int * int, levels : int, filled : bool} -> real vector * real vector -> layer2d
```

`kde2dContour cfg (xs, ys)` computes a 2D KDE via [`Stats.kde2d`](../../stats-core/sig/STATS_DESC.md#val-kde2d) and plots contours or filled bands.

![Filled 2D kernel density contours for a bimodal bivariate distribution.](../fig/PLOT-val-kde2dcontour.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, ax, ay) = (Vector.fromList ax, Vector.fromList ay)
    | sample (k, g, ax, ay) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val (u3, g3) = Random.real g2
          val r = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
          val th = 6.283185 * u2
          val cx = if u3 < 0.5 then ~1.1 else 1.2
          val cy = if u3 < 0.5 then ~0.8 else 1.0
        in
          sample (k - 1, g3, (cx + 0.65 * r * Math.cos th) :: ax,
                             (cy + 0.65 * r * Math.sin th) :: ay)
        end
  val xy = sample (80, Random.fromSeed 0w11, [], [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "2D bimodal KDE contours"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            kde2dContour {grid = (28, 28), levels = 7, filled = true} xy
          ]))))))
end
```

</details>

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

![Hexagonal-binned 2D density map of a correlated bivariate sample.](../fig/PLOT-val-hexbin.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val (u3, g3) = Random.real g2
          val z1 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
          val z2 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.sin (6.283185 * u2)
          val x = z1 + 0.25 * (u3 - 0.5)
          val y = 0.75 * z1 + 0.65 * z2
        in sample (k - 1, g3, (x, y) :: acc) end
  val pts = sample (120, Random.fromSeed 0w12, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Hexbin 2D point density"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [hexbin {bins = 12} pts]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hexbin.bins"></a>`bins` | `int` |  |

### <a name="val-boxplot"></a>`boxplot`

```sml
val boxplot : {notched : bool} -> (string * real vector) list -> layer2d
```

`boxplot cfg groups` draws Tukey boxplots (with optional 95% notches) for labeled groups.

![Grouped notched Tukey boxplots with 95% median confidence notches.](../fig/PLOT-val-boxplot.svg)

<details><summary>Code</summary>

```sml
let
  fun mk (seed, mu, sd) =
    let
      fun loop (0, _, acc) = Vector.fromList acc
        | loop (k, g, acc) =
            let
              val (u1, g1) = Random.real g
              val (u2, g2) = Random.real g1
              val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
            in loop (k - 1, g2, (mu + sd * z) :: acc) end
    in loop (40, Random.fromSeed seed, []) end
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Notched Tukey boxplots"
        (withYLabel "Score"
          (plot2d [
            boxplot {notched = true} [
              ("Control", mk (0w13, 4.2, 0.7)),
              ("Low",     mk (0w14, 5.4, 0.9)),
              ("High",    mk (0w15, 6.8, 0.8))
            ]
          ])))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxplot.notched"></a>`notched` | `bool` |  |

### <a name="val-violin"></a>`violin`

```sml
val violin : {showBoxplot : bool} -> (string * real vector) list -> layer2d
```

`violin cfg groups` draws mirrored 1D KDE violin distributions with optional inner boxplots.

![Mirrored KDE violin distributions with embedded inner boxplots.](../fig/PLOT-val-violin.svg)

<details><summary>Code</summary>

```sml
let
  fun mk (seed, mu, sd, split) =
    let
      fun loop (0, _, acc) = Vector.fromList acc
        | loop (k, g, acc) =
            let
              val (u1, g1) = Random.real g
              val (u2, g2) = Random.real g1
              val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
              val shift = if split andalso k mod 2 = 0 then 1.3 else 0.0
            in loop (k - 1, g2, (mu + shift + sd * z) :: acc) end
    in loop (45, Random.fromSeed seed, []) end
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Violin distributions with inner boxplots"
        (withYLabel "Measurement"
          (plot2d [
            violin {showBoxplot = true} [
              ("Group A", mk (0w16, 3.0, 0.55, false)),
              ("Group B", mk (0w17, 2.7, 0.45, true)),
              ("Group C", mk (0w18, 4.5, 0.70, false))
            ]
          ])))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-violin.showboxplot"></a>`showBoxplot` | `bool` |  |

### <a name="val-ridgeline"></a>`ridgeline`

```sml
val ridgeline : {overlap : real} -> (string * real vector) list -> layer2d
```

`ridgeline cfg groups` draws vertically stacked overlapping density ridges for labeled groups.

![Vertically stacked overlapping density ridges across four seasonal groups.](../fig/PLOT-val-ridgeline.svg)

<details><summary>Code</summary>

```sml
let
  fun mk (seed, mu, sd) =
    let
      fun loop (0, _, acc) = Vector.fromList acc
        | loop (k, g, acc) =
            let
              val (u1, g1) = Random.real g
              val (u2, g2) = Random.real g1
              val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
            in loop (k - 1, g2, (mu + sd * z) :: acc) end
    in loop (45, Random.fromSeed seed, []) end
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Overlapping density ridgeline"
        (withXLabel "Temperature ($^\\circ$C)"
          (plot2d [
            ridgeline {overlap = 0.55} [
              ("Jan", mk (0w19, 4.0, 2.1)),
              ("Apr", mk (0w20, 11.5, 2.4)),
              ("Jul", mk (0w21, 21.0, 2.0)),
              ("Oct", mk (0w22, 13.0, 2.3))
            ]
          ])))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgeline.overlap"></a>`overlap` | `real` |  |

### <a name="val-stripjitter"></a>`stripJitter`

```sml
val stripJitter : {seed : int} -> (string * real vector) list -> layer2d
```

`stripJitter cfg groups` draws deterministically jittered 1D strip points per labeled group.

![Deterministically jittered categorical strip plot (seed = 42).](../fig/PLOT-val-stripjitter.svg)

<details><summary>Code</summary>

```sml
let
  fun mk (seed, mu, sd) =
    let
      fun loop (0, _, acc) = Vector.fromList acc
        | loop (k, g, acc) =
            let
              val (u1, g1) = Random.real g
              val (u2, g2) = Random.real g1
              val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
            in loop (k - 1, g2, (mu + sd * z) :: acc) end
    in loop (24, Random.fromSeed seed, []) end
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Jittered strip plot"
        (withYLabel "Latency (ms)"
          (plot2d [
            stripJitter {seed = 42} [
              ("Baseline", mk (0w23, 12.0, 1.4)),
              ("Cached",   mk (0w24, 8.2,  1.1)),
              ("Batched",  mk (0w25, 5.4,  0.9))
            ]
          ])))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stripjitter.seed"></a>`seed` | `int` |  |

### <a name="val-bar"></a>`bar`

```sml
val bar : (string * real) list -> layer2d
```

`bar items` draws vertical categorical bars for `(category, value)` pairs with hit tags.

![Vertical categorical bar chart of quarterly throughput.](../fig/PLOT-val-bar.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Categorical bar chart"
      (withYLabel "Throughput"
        (plot2d [
          bar [("Q1", 42.0), ("Q2", 58.0), ("Q3", 51.0), ("Q4", 73.0)]
        ])))))
```

</details>

### <a name="val-groupedbar"></a>`groupedBar`

```sml
val groupedBar : (string * (string * real) list) list -> layer2d
```

`groupedBar groups` draws side-by-side multi-series bars per category with legend entries.

![Side-by-side multi-series grouped bar chart with legend.](../fig/PLOT-val-groupedbar.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Grouped bar chart"
      (withYLabel "Revenue"
        (withLegend LegendTopLeft
          (plot2d [
            groupedBar [
              ("Q1", [("North", 34.0), ("South", 28.0)]),
              ("Q2", [("North", 45.0), ("South", 39.0)]),
              ("Q3", [("North", 41.0), ("South", 48.0)])
            ]
          ]))))))
```

</details>

### <a name="val-stackedbar"></a>`stackedBar`

```sml
val stackedBar : (string * (string * real) list) list -> layer2d
```

`stackedBar groups` draws vertically stacked multi-series bars per category with legend entries.

![Vertically stacked multi-series bar chart with legend.](../fig/PLOT-val-stackedbar.svg)

<details><summary>Code</summary>

```sml
toDraw (FontBook.default ())
  (single (withSizePt (360.0, 240.0)
    (withTitle "Stacked bar chart"
      (withYLabel "Cost (k\\$)"
        (withLegend LegendTopLeft
          (plot2d [
            stackedBar [
              ("2023", [("Compute", 28.0), ("Storage", 16.0), ("Net", 10.0)]),
              ("2024", [("Compute", 38.0), ("Storage", 21.0), ("Net", 14.0)]),
              ("2025", [("Compute", 49.0), ("Storage", 27.0), ("Net", 17.0)])
            ]
          ]))))))
```

</details>

### <a name="val-ecdf"></a>`ecdf`

```sml
val ecdf : {showConfidence95 : bool} -> real vector -> layer2d
```

`ecdf cfg xs` plots the empirical CDF step curve with optional 95% DKW simultaneous band.

![Empirical cumulative distribution function with 95% DKW simultaneous confidence band.](../fig/PLOT-val-ecdf.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, z :: acc) end
  val xs = sample (45, Random.fromSeed 0w26, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "ECDF with 95\\% DKW band"
        (withXLabel "$x$" (withYLabel "$\\hat{F}_n(x)$"
          (plot2d [ecdf {showConfidence95 = true} xs]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdf.showconfidence95"></a>`showConfidence95` | `bool` |  |

### <a name="val-qqnorm"></a>`qqNorm`

```sml
val qqNorm : {showEnvelope95 : bool} -> real vector -> layer2d
```

`qqNorm cfg xs` plots a normal Q-Q diagram with quartile reference line and optional 95% envelope.

![Normal Q-Q plot with quartile reference line and 95% pointwise confidence envelope.](../fig/PLOT-val-qqnorm.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, (1.5 + 0.9 * z) :: acc) end
  val xs = sample (45, Random.fromSeed 0w27, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Normal Q-Q plot"
        (withXLabel "Theoretical quantiles" (withYLabel "Sample quantiles"
          (plot2d [qqNorm {showEnvelope95 = true} xs]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qqnorm.showenvelope95"></a>`showEnvelope95` | `bool` |  |

### <a name="val-qqdist"></a>`qqDist`

```sml
val qqDist : Dist.t -> real vector -> layer2d
```

`qqDist dist xs` plots a Q-Q diagram comparing sample `xs` against continuous distribution `dist`.

![Exponential(rate = 1.5) Q-Q plot comparing sample quantiles against Dist.Exponential.](../fig/PLOT-val-qqdist.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let val (u, g1) = Random.real g
        in sample (k - 1, g1, (~(Math.ln (Real.max (1.0e~12, u))) / 1.5) :: acc) end
  val xs = sample (45, Random.fromSeed 0w28, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Exponential Q-Q plot"
        (withXLabel "Exponential(1.5) quantiles" (withYLabel "Sample quantiles"
          (plot2d [qqDist (Dist.Exponential {rate = 1.5}) xs]))))))
end
```

</details>

### <a name="val-smoothols"></a>`smoothOls`

```sml
val smoothOls : {showCi95 : bool} -> (real * real) vector -> layer2d
```

`smoothOls cfg pts` fits [`Stats.ols`](../../stats-core/sig/STATS_DESC.md#val-ols) and draws the regression line with optional 95% confidence band.

![Ordinary least-squares regression line with 95% confidence interval band over scattered points.](../fig/PLOT-val-smoothols.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val x = 0.2 * Real.fromInt k
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, (x, 1.0 + 0.75 * x + 0.65 * z) :: acc) end
  val pts = sample (40, Random.fromSeed 0w29, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "OLS regression with 95\\% CI"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            withLabel "Data" (scatter pts),
            withLabel "OLS fit" (smoothOls {showCi95 = true} pts)
          ]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothols.showci95"></a>`showCi95` | `bool` |  |

### <a name="val-smoothpoly"></a>`smoothPoly`

```sml
val smoothPoly : {degree : int, showCi95 : bool} -> (real * real) vector -> layer2d
```

`smoothPoly cfg pts` fits [`Stats.polyFit`](../../stats-core/sig/STATS_DESC.md#val-polyfit) of `#degree cfg` with optional 95% confidence band.

![Cubic polynomial regression (degree = 3) with 95% confidence band.](../fig/PLOT-val-smoothpoly.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val x = ~2.0 + 0.09 * Real.fromInt k
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, (x, 0.4 * x * x * x - 1.1 * x + 0.45 * z) :: acc) end
  val pts = sample (45, Random.fromSeed 0w30, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Cubic polynomial regression ($d = 3$)"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            withLabel "Data" (scatter pts),
            withLabel "Cubic fit" (smoothPoly {degree = 3, showCi95 = true} pts)
          ]))))))
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothpoly.degree"></a>`degree` | `int` |  |
| <a name="fld-smoothpoly.showci95"></a>`showCi95` | `bool` |  |

### <a name="val-smoothloess"></a>`smoothLoess`

```sml
val smoothLoess : {span : real, degree : int, showCi95 : bool} -> (real * real) vector -> layer2d
```

`smoothLoess cfg pts` fits Cleveland [`Stats.loess`](../../stats-core/sig/STATS_DESC.md#val-loess) with optional pointwise 95% confidence band.

![Cleveland LOESS local regression curve with pointwise 95% confidence band.](../fig/PLOT-val-smoothloess.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val x = 0.14 * Real.fromInt k
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
        in sample (k - 1, g2, (x, Math.sin x + 0.22 * z) :: acc) end
  val pts = sample (50, Random.fromSeed 0w31, [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Cleveland LOESS smoothing"
        (withXLabel "$x$" (withYLabel "$y$"
          (plot2d [
            withLabel "Data" (scatter pts),
            withLabel "LOESS" (smoothLoess {span = 0.5, degree = 2, showCi95 = true} pts)
          ]))))))
end
```

</details>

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

![Labeled 4x4 matrix heatmap with colorbar and cell value annotations.](../fig/PLOT-val-heatmap.svg)

<details><summary>Code</summary>

```sml
let
  val labs = Vector.fromList ["A", "B", "C", "D"]
  val mat = Vector.fromList [
    Vector.fromList [0.12, 0.45, 0.78, 0.31],
    Vector.fromList [0.64, 0.91, 0.28, 0.53],
    Vector.fromList [0.35, 0.22, 0.84, 0.72],
    Vector.fromList [0.89, 0.41, 0.15, 0.62]
  ]
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Annotated matrix heatmap"
        (plot2d [
          heatmap {xLabels = labs, yLabels = labs, annotate = true} mat
        ]))))
end
```

</details>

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

![Pairwise Pearson correlation matrix on a diverging \[-1, 1\] cool-warm colormap.](../fig/PLOT-val-corrmatrix.svg)

<details><summary>Code</summary>

```sml
let
  fun gen (0, _, a1, a2, a3, a4) =
        Vector.fromList [Vector.fromList a1, Vector.fromList a2, Vector.fromList a3, Vector.fromList a4]
    | gen (k, g, a1, a2, a3, a4) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val (u3, g3) = Random.real g2
          val z1 = u1 - 0.5
          val z2 = 0.8 * z1 + 0.3 * (u2 - 0.5)
          val z3 = ~0.7 * z1 + 0.4 * (u3 - 0.5)
          val z4 = u2 - u3
        in gen (k - 1, g3, z1 :: a1, z2 :: a2, z3 :: a3, z4 :: a4) end
  val series = gen (40, Random.fromSeed 0w32, [], [], [], [])
in
  toDraw (FontBook.default ())
    (single (withSizePt (360.0, 240.0)
      (withTitle "Pearson correlation matrix"
        (plot2d [
          corrMatrix {names = Vector.fromList ["X1", "X2", "X3", "X4"], annotate = true} series
        ]))))
end
```

</details>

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
val withXScale : VizScale.continuous -> plot2d -> plot2d
```

`withXScale sc p` sets the continuous horizontal axis scale of `p`.

### <a name="val-withyscale"></a>`withYScale`

```sml
val withYScale : VizScale.continuous -> plot2d -> plot2d
```

`withYScale sc p` sets the continuous vertical axis scale of `p`.

### <a name="val-withxticks"></a>`withXTicks`

```sml
val withXTicks : VizScale.tick list option -> plot2d -> plot2d
```

`withXTicks ticksOpt p` overrides the horizontal axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`.

### <a name="val-withyticks"></a>`withYTicks`

```sml
val withYTicks : VizScale.tick list option -> plot2d -> plot2d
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

### <a name="val-withsubtitle3d"></a>`withSubtitle3d`

```sml
val withSubtitle3d : string -> plot3d -> plot3d
```

`withSubtitle3d txt p` sets the subtitle below the main title of 3D plot `p`.

### <a name="val-withaxislabels3d"></a>`withAxisLabels3d`

```sml
val withAxisLabels3d : string * string * string -> plot3d -> plot3d
```

`withAxisLabels3d (xl, yl, zl) p` sets the X, Y, and Z axis labels of 3D plot `p`.

### <a name="val-withxlim3d"></a>`withXLim3d`

```sml
val withXLim3d : real * real -> plot3d -> plot3d
```

`withXLim3d (lo, hi) p` locks the explicit X data limits of 3D plot `p` to `[lo, hi]`.

### <a name="val-withylim3d"></a>`withYLim3d`

```sml
val withYLim3d : real * real -> plot3d -> plot3d
```

`withYLim3d (lo, hi) p` locks the explicit Y data limits of 3D plot `p` to `[lo, hi]`.

### <a name="val-withzlim3d"></a>`withZLim3d`

```sml
val withZLim3d : real * real -> plot3d -> plot3d
```

`withZLim3d (lo, hi) p` locks the explicit Z data limits of 3D plot `p` to `[lo, hi]`.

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

### <a name="val-withlegend3d"></a>`withLegend3d`

```sml
val withLegend3d : legend_pos -> plot3d -> plot3d
```

`withLegend3d pos p` sets legend placement `pos` on 3D plot `p`.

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

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : plot2d -> VizFigure.panel
```

`toPanel p` wraps 2D plot `p` as a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) for heterogeneous multi-panel composition.

### <a name="val-topanel3d"></a>`toPanel3d`

```sml
val toPanel3d : plot3d -> VizFigure.panel
```

`toPanel3d p` wraps 3D plot `p` as a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) for heterogeneous multi-panel composition.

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

![2x2 multi-panel grid combining function curves, bar chart, and density panels.](../fig/PLOT-val-grid.svg)

<details><summary>Code</summary>

```sml
let
  val p1 = withSizePt (210.0, 150.0) (withTitle "Sine" (plot2d [fun2d Math.sin]))
  val p2 = withSizePt (210.0, 150.0) (withTitle "Cosine" (plot2d [fun2d Math.cos]))
  val p3 = withSizePt (210.0, 150.0) (withTitle "Growth" (plot2d [bar [("A", 2.0), ("B", 4.5), ("C", 3.2)]]))
  val p4 = withSizePt (210.0, 150.0) (withTitle "Rose" (withAspectEqual true
    (plot2d [polar2d ((0.0, 6.283185), fn t => Math.cos (2.0 * t))])))
in
  toDraw (FontBook.default ())
    (grid {rows = 2, cols = 2, gapPt = 8.0} [single p1, single p2, single p3, single p4])
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grid.rows"></a>`rows` | `int` |  |
| <a name="fld-grid.cols"></a>`cols` | `int` |  |
| <a name="fld-grid.gappt"></a>`gapPt` | `real` |  |

### <a name="val-row"></a>`row`

```sml
val row : real -> figure list -> figure
```

`row gapPt figs` arranges `figs` horizontally in a single row separated by `gapPt` (see [`grid`](#val-grid) for multi-panel layout).

### <a name="val-col"></a>`col`

```sml
val col : real -> figure list -> figure
```

`col gapPt figs` arranges `figs` vertically in a single column separated by `gapPt` (see [`grid`](#val-grid) for multi-panel layout).

### <a name="val-pairs"></a>`pairs`

```sml
val pairs : {names : string vector, theme : PlotTheme.t} -> real vector vector -> figure
```

`pairs cfg series` builds a `p`\-by-`p` scatter and marginal density matrix for variable vectors `series`.

![3x3 scatter and marginal density matrix across three correlated variables.](../fig/PLOT-val-pairs.svg)

<details><summary>Code</summary>

```sml
let
  fun gen (0, _, ax, ay, az) =
        Vector.fromList [Vector.fromList ax, Vector.fromList ay, Vector.fromList az]
    | gen (k, g, ax, ay, az) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val (u3, g3) = Random.real g2
          val x = u1 - 0.5
          val y = 0.7 * x + 0.35 * (u2 - 0.5)
          val z = ~0.5 * x + 0.5 * (u3 - 0.5)
        in gen (k - 1, g3, x :: ax, y :: ay, z :: az) end
  val series = gen (35, Random.fromSeed 0w33, [], [], [])
in
  toDraw (FontBook.default ())
    (pairs {names = Vector.fromList ["X", "Y", "Z"], theme = PlotTheme.publication} series)
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pairs.names"></a>`names` | `string vector` |  |
| <a name="fld-pairs.theme"></a>`theme` | `PlotTheme.t` |  |

### <a name="val-jointplot"></a>`jointPlot`

```sml
val jointPlot : {title : string option, xLabel : string, yLabel : string, theme : PlotTheme.t} -> (real * real) vector -> figure
```

`jointPlot cfg pts` builds a main 2D scatter-and-smooth panel aligned with top and right marginal distributions.

![Joint scatter-and-OLS panel aligned with top and right marginal histograms and KDEs.](../fig/PLOT-val-jointplot.svg)

<details><summary>Code</summary>

```sml
let
  fun sample (0, _, acc) = Vector.fromList acc
    | sample (k, g, acc) =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
          val (u3, g3) = Random.real g2
          val z1 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
          val z2 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.sin (6.283185 * u2)
          val z3 = u3 - 0.5
        in sample (k - 1, g3, (z1, 0.7 * z1 + 0.55 * z2 + 0.3 * z3) :: acc) end
  val pts = sample (60, Random.fromSeed 0w34, [])
in
  toDraw (FontBook.default ())
    (jointPlot {
      title = SOME "Joint scatter and marginal densities",
      xLabel = "$x$", yLabel = "$y$", theme = PlotTheme.publication
    } pts)
end
```

</details>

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
  xScale : VizScale.continuous,
  yScale : VizScale.continuous,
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
| <a name="fld-panel2d_view.xscale"></a>`xScale` | `VizScale.continuous` |  |
| <a name="fld-panel2d_view.yscale"></a>`yScale` | `VizScale.continuous` |  |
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
