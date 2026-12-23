# structure GeoLabel

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoLabel**

|  |  |
| --- | --- |
| Signature | [`GEO_LABEL`](../sig/GEO_LABEL.md) |
| Status | required |
| Members | 12 |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_label.sml](../../../../lib/gis/viz/geo_label.sml) |

## Synopsis

```sml
structure GeoLabel :> GEO_LABEL
```

Cartographic label placement: `polylabel` polygon anchors, curved path
text via [`DrawTextPath`](../../draw/str/DrawTextPath.md), and greedy + simulated-annealing collision-free
2D label layout with soft text halos (docs/plans/lib/gis.md, M17).

## Members

What each means is on [`GEO_LABEL`](../sig/GEO_LABEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`label_style`](../sig/GEO_LABEL.md#type-label_style) | `{color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option}` |
| type | [`layout_options`](../sig/GEO_LABEL.md#type-layout_options) | `{annealIterations : int, book : FontBook.t, bounds : {maxX : real, maxY : real, minX : real, minY : real} option, defaultStyle : label_style, seed : Word64.word, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}}` |
| type | [`placed_label`](../sig/GEO_LABEL.md#type-placed_label) | `{anchor : {x : real, y : real}, bbox : {maxX : real, maxY : real, minX : real, minY : real}, node : Draw.node, origin : {x : real, y : real}, text : string}` |
| type | [`point_label_req`](../sig/GEO_LABEL.md#type-point_label_req) | `{anchor : {x : real, y : real}, offsetPt : real, priority : real, style : label_style option, text : string}` |
| val | [`defaultLayoutOptions`](../sig/GEO_LABEL.md#val-defaultlayoutoptions) | `{book : FontBook.t, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}} -> layout_options` |
| val | [`defaultStyle`](../sig/GEO_LABEL.md#val-defaultstyle) | `{background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}} -> label_style` |
| val | [`haloNode`](../sig/GEO_LABEL.md#val-halonode) | `{haloColor : Color.t, haloWidthPt : real, node : Draw.node} -> Draw.node` |
| val | [`placeAlongPath`](../sig/GEO_LABEL.md#val-placealongpath) | `{align : FontLayout.align, book : FontBook.t, normalOffsetPt : real, path : Geom2d.segment list, style : label_style, text : string, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, upright : bool} -> Draw.node` |
| val | [`placeAlongPoints`](../sig/GEO_LABEL.md#val-placealongpoints) | `{align : FontLayout.align, book : FontBook.t, normalOffsetPt : real, points : {x : real, y : real} vector, style : label_style, text : string, theme : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, upright : bool} -> Draw.node` |
| val | [`placeLabels`](../sig/GEO_LABEL.md#val-placelabels) | `layout_options -> point_label_req list -> {dropped : point_label_req list, node : Draw.node, placed : placed_label list}` |
| val | [`polygonAnchor`](../sig/GEO_LABEL.md#val-polygonanchor) | `{geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, tolerance : real} -> {m : real option, x : real, y : real, z : real option} option` |
| val | [`screenPolygonAnchor`](../sig/GEO_LABEL.md#val-screenpolygonanchor) | `{exterior : {x : real, y : real} vector, holes : {x : real, y : real} vector vector, tolerancePt : real} -> {x : real, y : real} option` |

---

<sub>Generated by runedoc from lib/gis/viz/geo\_label.sml; do not edit.</sub>
