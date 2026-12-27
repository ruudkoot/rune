# structure Plot

[Mathematical and statistical plotting](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Plot**

|  |  |
| --- | --- |
| Signature | [`PLOT`](../sig/PLOT.md) |
| Status | required |
| Members | 113 |
| Tests | not listed |
| Source | [lib/plot/plot.sml](../../../../lib/plot/plot.sml) |

## Synopsis

```sml
structure Plot :> PLOT
```

## Members

What each means is on [`PLOT`](../sig/PLOT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compiled_figure`](../sig/PLOT.md#type-compiled_figure) | `{hits : (int * hit_target) vector, panels2d : panel2d_view vector, panels3d : panel3d_view vector, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}}` |
| type | [`figure`](../sig/PLOT.md#type-figure) | `VizFigure.t` |
| datatype | [`hit_target`](../sig/PLOT.md#type-hit_target) | `HitPoint2d` &#124; `HitCurve2d` &#124; `HitBar` &#124; `HitBoxplot` &#124; `HitLegendItem` &#124; `HitPoint3d` &#124; `HitSurface3d` |
| type | [`layer2d`](../sig/PLOT.md#type-layer2d) | *a type of its own* |
| type | [`layer3d`](../sig/PLOT.md#type-layer3d) | *a type of its own* |
| datatype | [`legend_pos`](../sig/PLOT.md#type-legend_pos) | `LegendAuto` &#124; `LegendNone` &#124; `LegendTopRight` &#124; `LegendTopLeft` &#124; `LegendBottomRight` &#124; `LegendBottomLeft` &#124; `LegendOutsideRight` &#124; `LegendOutsideBottom` |
| datatype | [`marker`](../sig/PLOT.md#type-marker) | `MarkerCircle` &#124; `MarkerSquare` &#124; `MarkerTriangle` &#124; `MarkerDiamond` &#124; `MarkerPlus` &#124; `MarkerCross` &#124; `MarkerNone` |
| type | [`panel2d_view`](../sig/PLOT.md#type-panel2d_view) | `{dataToScreen : real * real -> {x : real, y : real}, panelId : int, screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}, screenToData : {x : real, y : real} -> (real * real) option, xLim : real * real, xScale : VizScale.continuous, yLim : real * real, yScale : VizScale.continuous}` |
| type | [`panel3d_view`](../sig/PLOT.md#type-panel3d_view) | `{camera : {eye : {x : real, y : real, z : real}, projection : Geom3d.projection, target : {x : real, y : real, z : real}, up : {dx : real, dy : real, dz : real}}, dataBox : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}, panelId : int, screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}}` |
| type | [`plot2d`](../sig/PLOT.md#type-plot2d) | *a type of its own* |
| type | [`plot3d`](../sig/PLOT.md#type-plot3d) | *a type of its own* |
| val | [`abline`](../sig/PLOT.md#val-abline) | `{intercept : real, slope : real} -> layer2d` |
| val | [`bar`](../sig/PLOT.md#val-bar) | `(string * real) list -> layer2d` |
| val | [`boxplot`](../sig/PLOT.md#val-boxplot) | `{notched : bool} -> (string * real vector) list -> layer2d` |
| val | [`bubble`](../sig/PLOT.md#val-bubble) | `(real * real * real) vector -> layer2d` |
| val | [`col`](../sig/PLOT.md#val-col) | `real -> VizFigure.t list -> VizFigure.t` |
| val | [`compile`](../sig/PLOT.md#val-compile) | `FontBook.t -> VizFigure.t -> compiled_figure` |
| val | [`complexDomain`](../sig/PLOT.md#val-complexdomain) | `{grid : int * int, imRange : real * real, modContours : bool, phaseContours : bool, reRange : real * real} * ({im : real, re : real} -> {im : real, re : real}) -> layer2d` |
| val | [`complexSurface3d`](../sig/PLOT.md#val-complexsurface3d) | `{grid : int * int, imRange : real * real, maxModulus : real, reRange : real * real} * ({im : real, re : real} -> {im : real, re : real}) -> layer3d` |
| val | [`contour2d`](../sig/PLOT.md#val-contour2d) | `{filled : bool, grid : int * int, levels : int, showLabels : bool, xRange : real * real, yRange : real * real} * (real * real -> real) -> layer2d` |
| val | [`corrMatrix`](../sig/PLOT.md#val-corrmatrix) | `{annotate : bool, names : string vector} -> real vector vector -> layer2d` |
| val | [`curve3d`](../sig/PLOT.md#val-curve3d) | `(real * real) * (real -> {x : real, y : real, z : real}) -> layer3d` |
| val | [`ecdf`](../sig/PLOT.md#val-ecdf) | `{showConfidence95 : bool} -> real vector -> layer2d` |
| val | [`errorBars`](../sig/PLOT.md#val-errorbars) | `{x : real, y : real, yHi : real, yLo : real} vector -> layer2d` |
| val | [`freqPoly`](../sig/PLOT.md#val-freqpoly) | `{bins : Stats.bin_rule, density : bool} -> real vector -> layer2d` |
| val | [`fun2d`](../sig/PLOT.md#val-fun2d) | `(real -> real) -> layer2d` |
| val | [`fun2dRange`](../sig/PLOT.md#val-fun2drange) | `(real * real) * (real -> real) -> layer2d` |
| val | [`funBand2d`](../sig/PLOT.md#val-funband2d) | `(real * real) * (real -> real) * (real -> real) -> layer2d` |
| val | [`grid`](../sig/PLOT.md#val-grid) | `{cols : int, gapPt : real, rows : int} -> VizFigure.t list -> VizFigure.t` |
| val | [`groupedBar`](../sig/PLOT.md#val-groupedbar) | `(string * (string * real) list) list -> layer2d` |
| val | [`heatmap`](../sig/PLOT.md#val-heatmap) | `{annotate : bool, xLabels : string vector, yLabels : string vector} -> real vector vector -> layer2d` |
| val | [`hexbin`](../sig/PLOT.md#val-hexbin) | `{bins : int} -> (real * real) vector -> layer2d` |
| val | [`histogram`](../sig/PLOT.md#val-histogram) | `{bins : Stats.bin_rule, density : bool} -> real vector -> layer2d` |
| val | [`hitTestFigure`](../sig/PLOT.md#val-hittestfigure) | `compiled_figure * {x : real, y : real} * real -> hit_target list` |
| val | [`hline`](../sig/PLOT.md#val-hline) | `real -> layer2d` |
| val | [`implicit2d`](../sig/PLOT.md#val-implicit2d) | `{grid : int * int, xRange : real * real, yRange : real * real} * (real * real -> real) -> layer2d` |
| val | [`inequality2d`](../sig/PLOT.md#val-inequality2d) | `{grid : int * int, xRange : real * real, yRange : real * real} * (real * real -> bool) -> layer2d` |
| val | [`jointPlot`](../sig/PLOT.md#val-jointplot) | `{theme : {axisLabelSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, gridColor : Color.t, heightPt : real, legendSizePt : real, lineWidthPt : real, minorGridColor : Color.t option, panelBackground : Color.t, showMajorGrid : bool, showMinorGrid : bool, showTopRightSpines : bool, tickLabelSizePt : real, widthPt : real}, title : string option, xLabel : string, yLabel : string} -> (real * real) vector -> VizFigure.t` |
| val | [`kde`](../sig/PLOT.md#val-kde) | `{bandwidth : Stats.bw_rule, filled : bool} -> real vector -> layer2d` |
| val | [`kde2dContour`](../sig/PLOT.md#val-kde2dcontour) | `{filled : bool, grid : int * int, levels : int} -> real vector * real vector -> layer2d` |
| val | [`line`](../sig/PLOT.md#val-line) | `(real * real) vector -> layer2d` |
| val | [`odeDirectionField2d`](../sig/PLOT.md#val-odedirectionfield2d) | `{grid : int * int, xRange : real * real, yRange : real * real} * (real * real -> real) -> layer2d` |
| val | [`odePhase2d`](../sig/PLOT.md#val-odephase2d) | `{initials : (real * real) list, odeOptions : {atol : real, initialStep : real option, maxStep : real option, maxSteps : int, method : Ode.method, minStep : real, rtol : real}, tSpan : real * real, xRange : real * real, yRange : real * real} * (real * real -> real * real) -> layer2d` |
| val | [`odeTrajectory3d`](../sig/PLOT.md#val-odetrajectory3d) | `{initials : {x : real, y : real, z : real} list, odeOptions : {atol : real, initialStep : real option, maxStep : real option, maxSteps : int, method : Ode.method, minStep : real, rtol : real}, tSpan : real * real} * (real * {x : real, y : real, z : real} -> {dx : real, dy : real, dz : real}) -> layer3d` |
| val | [`pairs`](../sig/PLOT.md#val-pairs) | `{names : string vector, theme : {axisLabelSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, gridColor : Color.t, heightPt : real, legendSizePt : real, lineWidthPt : real, minorGridColor : Color.t option, panelBackground : Color.t, showMajorGrid : bool, showMinorGrid : bool, showTopRightSpines : bool, tickLabelSizePt : real, widthPt : real}} -> real vector vector -> VizFigure.t` |
| val | [`parametric2d`](../sig/PLOT.md#val-parametric2d) | `(real * real) * (real -> real * real) -> layer2d` |
| val | [`parametricSurface3d`](../sig/PLOT.md#val-parametricsurface3d) | `{grid : int * int, uRange : real * real, vRange : real * real, wireframe : bool} * (real * real -> {x : real, y : real, z : real}) -> layer3d` |
| val | [`plot2d`](../sig/PLOT.md#val-plot2d) | `layer2d list -> plot2d` |
| val | [`plot3d`](../sig/PLOT.md#val-plot3d) | `layer3d list -> plot3d` |
| val | [`polar2d`](../sig/PLOT.md#val-polar2d) | `(real * real) * (real -> real) -> layer2d` |
| val | [`qqDist`](../sig/PLOT.md#val-qqdist) | `Dist.t -> real vector -> layer2d` |
| val | [`qqNorm`](../sig/PLOT.md#val-qqnorm) | `{showEnvelope95 : bool} -> real vector -> layer2d` |
| val | [`quiver2d`](../sig/PLOT.md#val-quiver2d) | `{grid : int * int, xRange : real * real, yRange : real * real} * (real * real -> real * real) -> layer2d` |
| val | [`quiver3d`](../sig/PLOT.md#val-quiver3d) | `{box : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}, grid : int * int * int} * ({x : real, y : real, z : real} -> {dx : real, dy : real, dz : real}) -> layer3d` |
| val | [`ribbon`](../sig/PLOT.md#val-ribbon) | `{x : real, yHi : real, yLo : real} vector -> layer2d` |
| val | [`ridgeline`](../sig/PLOT.md#val-ridgeline) | `{overlap : real} -> (string * real vector) list -> layer2d` |
| val | [`row`](../sig/PLOT.md#val-row) | `real -> VizFigure.t list -> VizFigure.t` |
| val | [`scatter`](../sig/PLOT.md#val-scatter) | `(real * real) vector -> layer2d` |
| val | [`scatter3d`](../sig/PLOT.md#val-scatter3d) | `{x : real, y : real, z : real} vector -> layer3d` |
| val | [`single`](../sig/PLOT.md#val-single) | `plot2d -> VizFigure.t` |
| val | [`single3d`](../sig/PLOT.md#val-single3d) | `plot3d -> VizFigure.t` |
| val | [`smoothLoess`](../sig/PLOT.md#val-smoothloess) | `{degree : int, showCi95 : bool, span : real} -> (real * real) vector -> layer2d` |
| val | [`smoothOls`](../sig/PLOT.md#val-smoothols) | `{showCi95 : bool} -> (real * real) vector -> layer2d` |
| val | [`smoothPoly`](../sig/PLOT.md#val-smoothpoly) | `{degree : int, showCi95 : bool} -> (real * real) vector -> layer2d` |
| val | [`stackedBar`](../sig/PLOT.md#val-stackedbar) | `(string * (string * real) list) list -> layer2d` |
| val | [`step`](../sig/PLOT.md#val-step) | `(real * real) vector -> layer2d` |
| val | [`stream2d`](../sig/PLOT.md#val-stream2d) | `{density : real, xRange : real * real, yRange : real * real} * (real * real -> real * real) -> layer2d` |
| val | [`stripJitter`](../sig/PLOT.md#val-stripjitter) | `{seed : int} -> (string * real vector) list -> layer2d` |
| val | [`surface3d`](../sig/PLOT.md#val-surface3d) | `{floorContours : bool, grid : int * int, wireframe : bool, xRange : real * real, yRange : real * real} * (real * real -> real) -> layer3d` |
| val | [`textAnnot`](../sig/PLOT.md#val-textannot) | `{text : string, x : real, y : real} -> layer2d` |
| val | [`toDraw`](../sig/PLOT.md#val-todraw) | `FontBook.t -> VizFigure.t -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toImage`](../sig/PLOT.md#val-toimage) | `FontBook.t * {dpi : real, supersample : int} -> VizFigure.t -> Image.t` |
| val | [`toPanel`](../sig/PLOT.md#val-topanel) | `plot2d -> VizFigure.panel` |
| val | [`toPanel3d`](../sig/PLOT.md#val-topanel3d) | `plot3d -> VizFigure.panel` |
| val | [`violin`](../sig/PLOT.md#val-violin) | `{showBoxplot : bool} -> (string * real vector) list -> layer2d` |
| val | [`vline`](../sig/PLOT.md#val-vline) | `real -> layer2d` |
| val | [`withAspectEqual`](../sig/PLOT.md#val-withaspectequal) | `bool -> plot2d -> plot2d` |
| val | [`withAxisLabels3d`](../sig/PLOT.md#val-withaxislabels3d) | `string * string * string -> plot3d -> plot3d` |
| val | [`withCamera3d`](../sig/PLOT.md#val-withcamera3d) | `{azimuthDeg : real, distance : real, elevationDeg : real} -> plot3d -> plot3d` |
| val | [`withColor`](../sig/PLOT.md#val-withcolor) | `Color.t -> layer2d -> layer2d` |
| val | [`withColor3d`](../sig/PLOT.md#val-withcolor3d) | `Color.t -> layer3d -> layer3d` |
| val | [`withColormap`](../sig/PLOT.md#val-withcolormap) | `(real * Color.t) list -> layer2d -> layer2d` |
| val | [`withColormap3d`](../sig/PLOT.md#val-withcolormap3d) | `(real * Color.t) list -> layer3d -> layer3d` |
| val | [`withDash`](../sig/PLOT.md#val-withdash) | `real list -> layer2d -> layer2d` |
| val | [`withFillColor`](../sig/PLOT.md#val-withfillcolor) | `Color.t -> layer2d -> layer2d` |
| val | [`withHsr3d`](../sig/PLOT.md#val-withhsr3d) | `Draw3d.hsr_mode -> plot3d -> plot3d` |
| val | [`withLabel`](../sig/PLOT.md#val-withlabel) | `string -> layer2d -> layer2d` |
| val | [`withLabel3d`](../sig/PLOT.md#val-withlabel3d) | `string -> layer3d -> layer3d` |
| val | [`withLegend`](../sig/PLOT.md#val-withlegend) | `legend_pos -> plot2d -> plot2d` |
| val | [`withLegend3d`](../sig/PLOT.md#val-withlegend3d) | `legend_pos -> plot3d -> plot3d` |
| val | [`withLineWidth`](../sig/PLOT.md#val-withlinewidth) | `real -> layer2d -> layer2d` |
| val | [`withMarker`](../sig/PLOT.md#val-withmarker) | `marker * real -> layer2d -> layer2d` |
| val | [`withOpacity`](../sig/PLOT.md#val-withopacity) | `real -> layer2d -> layer2d` |
| val | [`withOpacity3d`](../sig/PLOT.md#val-withopacity3d) | `real -> layer3d -> layer3d` |
| val | [`withSizePt`](../sig/PLOT.md#val-withsizept) | `real * real -> plot2d -> plot2d` |
| val | [`withSizePt3d`](../sig/PLOT.md#val-withsizept3d) | `real * real -> plot3d -> plot3d` |
| val | [`withSubtitle`](../sig/PLOT.md#val-withsubtitle) | `string -> plot2d -> plot2d` |
| val | [`withSubtitle3d`](../sig/PLOT.md#val-withsubtitle3d) | `string -> plot3d -> plot3d` |
| val | [`withTheme`](../sig/PLOT.md#val-withtheme) | `{axisLabelSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, gridColor : Color.t, heightPt : real, legendSizePt : real, lineWidthPt : real, minorGridColor : Color.t option, panelBackground : Color.t, showMajorGrid : bool, showMinorGrid : bool, showTopRightSpines : bool, tickLabelSizePt : real, widthPt : real} -> plot2d -> plot2d` |
| val | [`withTheme3d`](../sig/PLOT.md#val-withtheme3d) | `{axisLabelSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, gridColor : Color.t, heightPt : real, legendSizePt : real, lineWidthPt : real, minorGridColor : Color.t option, panelBackground : Color.t, showMajorGrid : bool, showMinorGrid : bool, showTopRightSpines : bool, tickLabelSizePt : real, widthPt : real} -> plot3d -> plot3d` |
| val | [`withTitle`](../sig/PLOT.md#val-withtitle) | `string -> plot2d -> plot2d` |
| val | [`withTitle3d`](../sig/PLOT.md#val-withtitle3d) | `string -> plot3d -> plot3d` |
| val | [`withXLabel`](../sig/PLOT.md#val-withxlabel) | `string -> plot2d -> plot2d` |
| val | [`withXLim`](../sig/PLOT.md#val-withxlim) | `real * real -> plot2d -> plot2d` |
| val | [`withXLim3d`](../sig/PLOT.md#val-withxlim3d) | `real * real -> plot3d -> plot3d` |
| val | [`withXScale`](../sig/PLOT.md#val-withxscale) | `VizScale.continuous -> plot2d -> plot2d` |
| val | [`withXTicks`](../sig/PLOT.md#val-withxticks) | `{label : string, major : bool, value : real} list option -> plot2d -> plot2d` |
| val | [`withYLabel`](../sig/PLOT.md#val-withylabel) | `string -> plot2d -> plot2d` |
| val | [`withYLim`](../sig/PLOT.md#val-withylim) | `real * real -> plot2d -> plot2d` |
| val | [`withYLim3d`](../sig/PLOT.md#val-withylim3d) | `real * real -> plot3d -> plot3d` |
| val | [`withYScale`](../sig/PLOT.md#val-withyscale) | `VizScale.continuous -> plot2d -> plot2d` |
| val | [`withYTicks`](../sig/PLOT.md#val-withyticks) | `{label : string, major : bool, value : real} list option -> plot2d -> plot2d` |
| val | [`withZLim3d`](../sig/PLOT.md#val-withzlim3d) | `real * real -> plot3d -> plot3d` |

---

<sub>Generated by runedoc from lib/plot/plot.sml; do not edit.</sub>
