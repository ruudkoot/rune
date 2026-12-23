# structure VizLegend

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **VizLegend**

|  |  |
| --- | --- |
| Signature | [`VIZ_LEGEND`](../sig/VIZ_LEGEND.md) |
| Status | required |
| Members | 13 |
| Tests | not listed |
| Source | [lib/viz/viz\_legend.sml](../../../../lib/viz/viz_legend.sml) |

## Synopsis

```sml
structure VizLegend :> VIZ_LEGEND
```

## Members

What each means is on [`VIZ_LEGEND`](../sig/VIZ_LEGEND.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`binned_legend_spec`](../sig/VIZ_LEGEND.md#type-binned_legend_spec) | `{breaks : real vector, colors : Color.t vector, noDataColor : Color.t option, noDataLabel : string option, precision : int option, title : string option}` |
| type | [`colorbar_spec`](../sig/VIZ_LEGEND.md#type-colorbar_spec) | `{colorScale : VizScale.color_scale, label : string option, maxVal : real, minVal : real, orientation : orientation}` |
| type | [`entry`](../sig/VIZ_LEGEND.md#type-entry) | `{color : Color.t, dash : real list, isPatch : bool, label : string, marker : marker_shape, tagId : int}` |
| datatype | [`marker_shape`](../sig/VIZ_LEGEND.md#type-marker_shape) | `MarkerCircle` &#124; `MarkerSquare` &#124; `MarkerTriangle` &#124; `MarkerDiamond` &#124; `MarkerPlus` &#124; `MarkerCross` &#124; `MarkerNone` |
| type | [`measured`](../sig/VIZ_LEGEND.md#type-measured) | `{heightPt : real, items : (entry * {firstBaselineYPt : real, heightPt : real, lines : {ascentPt : real, baselineYPt : real, descentPt : real, glyphs : {cluster : int, codepoint : int option, font : OpenType.font, glyphId : int, sizePt : real, xPt : real, yPt : real} list, rules : {heightPt : real, widthPt : real, xPt : real, yPt : real} list, widthPt : real} list, widthPt : real}) list, widthPt : real}` |
| datatype | [`orientation`](../sig/VIZ_LEGEND.md#type-orientation) | `Vertical` &#124; `Horizontal` |
| type | [`size_legend_spec`](../sig/VIZ_LEGEND.md#type-size_legend_spec) | `{domain : real * real, fillColor : Color.t, radiusRangePt : real * real, sizeScale : VizScale.size_scale, strokeColor : Color.t, title : string option, values : real list}` |
| val | [`build`](../sig/VIZ_LEGEND.md#val-build) | `{fontSizePt : real, measured : measured, origin : {x : real, y : real}, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}} -> Draw.node` |
| val | [`buildBinnedLegend`](../sig/VIZ_LEGEND.md#val-buildbinnedlegend) | `{book : FontBook.t, fontSizePt : real, origin : {x : real, y : real}, spec : binned_legend_spec, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}} -> {heightPt : real, node : Draw.node, widthPt : real}` |
| val | [`buildColorbar`](../sig/VIZ_LEGEND.md#val-buildcolorbar) | `{book : FontBook.t, fontSizePt : real, rect : {maxX : real, maxY : real, minX : real, minY : real}, spec : colorbar_spec, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}} -> Draw.node` |
| val | [`buildSizeLegend`](../sig/VIZ_LEGEND.md#val-buildsizelegend) | `{book : FontBook.t, fontSizePt : real, origin : {x : real, y : real}, spec : size_legend_spec, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}} -> {heightPt : real, node : Draw.node, widthPt : real}` |
| val | [`markerNode`](../sig/VIZ_LEGEND.md#val-markernode) | `marker_shape * {x : real, y : real} * real * Color.t * Color.t * real -> Draw.node` |
| val | [`measure`](../sig/VIZ_LEGEND.md#val-measure) | `{book : FontBook.t, entries : entry list, fontSizePt : real, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}} -> measured` |

---

<sub>Generated by runedoc from lib/viz/viz\_legend.sml; do not edit.</sub>
