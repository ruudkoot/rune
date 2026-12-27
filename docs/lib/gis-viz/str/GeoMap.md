# structure GeoMap

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoMap**

|  |  |
| --- | --- |
| Signature | [`GEO_MAP`](../sig/GEO_MAP.md) |
| Status | required |
| Members | 66 |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_map.sml](../../../../lib/gis/viz/geo_map.sml) |

## Synopsis

```sml
structure GeoMap :> GEO_MAP
```

Declarative publication cartography builder with D3-geo adaptive spherical
clipping, thematic layers, map furniture, spatial-indexed picking,
coordinate inversion, and VizFigure panel composition
(docs/plans/lib/gis.md, M18).

## Members

What each means is on [`GEO_MAP`](../sig/GEO_MAP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compiled_map`](../sig/GEO_MAP.md#type-compiled_map) | *a type of its own* |
| type | [`graticule_options`](../sig/GEO_MAP.md#type-graticule_options) | `{borderColor : Color.t option, drawBorder : bool, labelSizePt : real, latRangeDeg : real * real, latStepDeg : real, lonRangeDeg : real * real, lonStepDeg : real, majorColor : Color.t, majorWidthPt : real, minorColor : Color.t option, minorDivisions : int, showLabels : bool}` |
| type | [`hit_result`](../sig/GEO_MAP.md#type-hit_result) | `{distancePt : real, featureId : string, layerId : string}` |
| datatype | [`legend_pos`](../sig/GEO_MAP.md#type-legend_pos) | `LegendAuto` &#124; `LegendNone` &#124; `LegendTopRight` &#124; `LegendTopLeft` &#124; `LegendBottomRight` &#124; `LegendBottomLeft` &#124; `LegendOutsideRight` &#124; `LegendOutsideBottom` |
| type | [`line_style`](../sig/GEO_MAP.md#type-line_style) | `{cap : DrawPath.line_cap, color : Color.t, dash : real list, join : DrawPath.line_join, widthPt : real}` |
| type | [`map`](../sig/GEO_MAP.md#type-map) | *a type of its own* |
| type | [`north_arrow_options`](../sig/GEO_MAP.md#type-north_arrow_options) | `{anchorLonLat : (real * real) option, fontSizePt : real, position : legend_pos, sizePt : real, style : north_style}` |
| datatype | [`north_style`](../sig/GEO_MAP.md#type-north_style) | `SimpleArrow` &#124; `ClassicSplit` &#124; `CompassRose` |
| type | [`padding`](../sig/GEO_MAP.md#type-padding) | `{bottom : real, left : real, right : real, top : real}` |
| type | [`point_style`](../sig/GEO_MAP.md#type-point_style) | `{fill : Color.t, marker : VizLegend.marker_shape, radiusPt : real, stroke : Color.t option, strokeWidthPt : real}` |
| type | [`polygon_style`](../sig/GEO_MAP.md#type-polygon_style) | `{dash : real list, fill : Color.t option, stroke : Color.t option, strokeWidthPt : real}` |
| type | [`region_hit`](../sig/GEO_MAP.md#type-region_hit) | `{featureId : string, layerId : string}` |
| type | [`scale_bar_options`](../sig/GEO_MAP.md#type-scale_bar_options) | `{barHeightPt : real, fontSizePt : real, maxWidthPt : real, position : legend_pos, segments : int, units : scale_units}` |
| datatype | [`scale_units`](../sig/GEO_MAP.md#type-scale_units) | `Metric` &#124; `Imperial` |
| type | [`t`](../sig/GEO_MAP.md#type-t) | `map` |
| type | [`tissot_options`](../sig/GEO_MAP.md#type-tissot_options) | `{fillColor : Color.t, latRangeDeg : real * real, latStepDeg : real, lonRangeDeg : real * real, lonStepDeg : real, radiusMeters : real, strokeColor : Color.t, strokeWidthPt : real, useAnalytical : bool}` |
| val | [`addBubbles`](../sig/GEO_MAP.md#val-addbubbles) | `{domain : real * real, features : {id : string, lonLat : real * real, value : real} list, fill : Color.t, id : string, legendTitle : string option, legendValues : real list, radiusRangePt : real * real, sizeScale : VizScale.size_scale, stroke : Color.t, strokeWidthPt : real} -> map -> map` |
| val | [`addChoropleth`](../sig/GEO_MAP.md#val-addchoropleth) | `{colorScale : VizScale.color_scale, domain : real * real, features : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string, value : real option} list, id : string, legendTitle : string option, noDataColor : Color.t, noDataLabel : string option, precision : int option, stroke : Color.t option, strokeWidthPt : real} -> map -> map` |
| val | [`addDotDensity`](../sig/GEO_MAP.md#val-adddotdensity) | `{color : Color.t, dotRadiusPt : real, features : {count : int, geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string} list, id : string, seed : Word64.word} -> map -> map` |
| val | [`addGeodesicArcs`](../sig/GEO_MAP.md#val-addgeodesicarcs) | `{arcs : {fromLonLat : real * real, id : string, toLonLat : real * real, value : real option} list, arrow : {fill : DrawArrow.fill_mode, prim : DrawArrow.primitive, side : DrawArrow.side} list option, arrowSizePt : real, colorScale : VizScale.color_scale option, defaultColor : Color.t, domain : real * real, id : string, segments : int, widthPt : real} -> map -> map` |
| val | [`addH3Cells`](../sig/GEO_MAP.md#val-addh3cells) | `{cells : {cell : H3.t, value : real} list, colorScale : VizScale.color_scale, domain : real * real, id : string, legendTitle : string option, stroke : Color.t option, strokeWidthPt : real} -> map -> map` |
| val | [`addIsolines`](../sig/GEO_MAP.md#val-addisolines) | `{colorScale : VizScale.color_scale, domain : real * real, id : string, lines : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string, label : string option, value : real} list, showLabels : bool, widthPt : real} -> map -> map` |
| val | [`addLabels`](../sig/GEO_MAP.md#val-addlabels) | `{annealIterations : int, defaultStyle : {color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option} option, features : {id : string, lonLat : real * real, offsetPt : real, priority : real, style : {color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option} option, text : string} list, id : string, seed : Word64.word} -> map -> map` |
| val | [`addLines`](../sig/GEO_MAP.md#val-addlines) | `{defaultStyle : line_style, features : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string, style : line_style option} list, id : string} -> map -> map` |
| val | [`addPathLabels`](../sig/GEO_MAP.md#val-addpathlabels) | `{align : FontLayout.align, defaultStyle : {color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option} option, features : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string, style : {color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option} option, text : string} list, id : string, normalOffsetPt : real, upright : bool} -> map -> map` |
| val | [`addPoints`](../sig/GEO_MAP.md#val-addpoints) | `{defaultStyle : point_style, features : {id : string, lonLat : real * real, style : point_style option} list, id : string} -> map -> map` |
| val | [`addPolygonLabels`](../sig/GEO_MAP.md#val-addpolygonlabels) | `{annealIterations : int, defaultStyle : {color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option} option, features : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string, priority : real, style : {color : Color.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool} option} option, text : string} list, id : string, seed : Word64.word, tolerancePt : real} -> map -> map` |
| val | [`addPolygons`](../sig/GEO_MAP.md#val-addpolygons) | `{defaultStyle : polygon_style, features : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : string, style : polygon_style option} list, id : string} -> map -> map` |
| val | [`addRasterOverlay`](../sig/GEO_MAP.md#val-addrasteroverlay) | `{bounds : {maxX : real, maxY : real, minX : real, minY : real}, crs : Crs.t option, id : string, image : Image.t, opacity : real} -> map -> map` |
| val | [`addS2Cells`](../sig/GEO_MAP.md#val-adds2cells) | `{cells : {cell : S2Cell.t, value : real} list, colorScale : VizScale.color_scale, domain : real * real, id : string, legendTitle : string option, stroke : Color.t option, strokeWidthPt : real} -> map -> map` |
| val | [`addSpherePolygons`](../sig/GEO_MAP.md#val-addspherepolygons) | `{defaultStyle : polygon_style, features : {id : string, polygon : GeoSphere.s2_polygon, style : polygon_style option} list, id : string} -> map -> map` |
| val | [`compile`](../sig/GEO_MAP.md#val-compile) | `map -> compiled_map` |
| val | [`defaultGraticuleOptions`](../sig/GEO_MAP.md#val-defaultgraticuleoptions) | `graticule_options` |
| val | [`defaultNorthArrowOptions`](../sig/GEO_MAP.md#val-defaultnortharrowoptions) | `north_arrow_options` |
| val | [`defaultScaleBarOptions`](../sig/GEO_MAP.md#val-defaultscalebaroptions) | `scale_bar_options` |
| val | [`defaultTissotOptions`](../sig/GEO_MAP.md#val-defaulttissotoptions) | `tissot_options` |
| val | [`empty`](../sig/GEO_MAP.md#val-empty) | `map` |
| val | [`extractPanels`](../sig/GEO_MAP.md#val-extractpanels) | `{panels : {panelId : int, payload : exn option, screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}} vector, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}} -> compiled_map list` |
| val | [`featureSnapshots`](../sig/GEO_MAP.md#val-featuresnapshots) | `compiled_map -> {bbox : {maxX : real, maxY : real, minX : real, minY : real}, featureId : string, hash : Word64.word, layerId : string} list` |
| val | [`hitTestMap`](../sig/GEO_MAP.md#val-hittestmap) | `compiled_map -> {x : real, y : real} -> hit_result list` |
| val | [`lonLatToScreen`](../sig/GEO_MAP.md#val-lonlattoscreen) | `compiled_map -> real * real -> {x : real, y : real} option` |
| val | [`mapViewMeta`](../sig/GEO_MAP.md#val-mapviewmeta) | `compiled_map -> {heightPt : real, viewHash : Word64.word, widthPt : real}` |
| val | [`regionQuery`](../sig/GEO_MAP.md#val-regionquery) | `compiled_map -> {maxX : real, maxY : real, minX : real, minY : real} -> region_hit list` |
| val | [`scene`](../sig/GEO_MAP.md#val-scene) | `compiled_map -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`screenToLonLat`](../sig/GEO_MAP.md#val-screentolonlat) | `compiled_map -> {x : real, y : real} -> (real * real) option` |
| val | [`toDraw`](../sig/GEO_MAP.md#val-todraw) | `map -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toImage`](../sig/GEO_MAP.md#val-toimage) | `{heightPx : int, widthPx : int} -> map -> Image.t` |
| val | [`toPanel`](../sig/GEO_MAP.md#val-topanel) | `map -> VizFigure.panel` |
| val | [`viewport`](../sig/GEO_MAP.md#val-viewport) | `compiled_map -> {maxX : real, maxY : real, minX : real, minY : real}` |
| val | [`withBackground`](../sig/GEO_MAP.md#val-withbackground) | `Color.t option -> map -> map` |
| val | [`withCrs`](../sig/GEO_MAP.md#val-withcrs) | `Crs.t -> map -> map` |
| val | [`withExtent`](../sig/GEO_MAP.md#val-withextent) | `{maxX : real, maxY : real, minX : real, minY : real} -> map -> map` |
| val | [`withFontBook`](../sig/GEO_MAP.md#val-withfontbook) | `FontBook.t -> map -> map` |
| val | [`withGlobeRotation`](../sig/GEO_MAP.md#val-withgloberotation) | `{lat0Deg : real, lon0Deg : real, rollDeg : real} -> map -> map` |
| val | [`withGraticule`](../sig/GEO_MAP.md#val-withgraticule) | `graticule_options -> map -> map` |
| val | [`withInsetLocator`](../sig/GEO_MAP.md#val-withinsetlocator) | `{borderColor : Color.t option, borderWidthPt : real, overlay : map, rectFrac : {maxX : real, maxY : real, minX : real, minY : real}} -> map -> map` |
| val | [`withLegend`](../sig/GEO_MAP.md#val-withlegend) | `legend_pos -> map -> map` |
| val | [`withLegendEntries`](../sig/GEO_MAP.md#val-withlegendentries) | `{color : Color.t, dash : real list, isPatch : bool, label : string, marker : VizLegend.marker_shape, tagId : int} list -> map -> map` |
| val | [`withNorthArrow`](../sig/GEO_MAP.md#val-withnortharrow) | `north_arrow_options -> map -> map` |
| val | [`withPadding`](../sig/GEO_MAP.md#val-withpadding) | `padding -> map -> map` |
| val | [`withScaleBar`](../sig/GEO_MAP.md#val-withscalebar) | `scale_bar_options -> map -> map` |
| val | [`withSize`](../sig/GEO_MAP.md#val-withsize) | `real * real -> map -> map` |
| val | [`withSubtitle`](../sig/GEO_MAP.md#val-withsubtitle) | `string -> map -> map` |
| val | [`withTheme`](../sig/GEO_MAP.md#val-withtheme) | `{background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}} -> map -> map` |
| val | [`withTissot`](../sig/GEO_MAP.md#val-withtissot) | `tissot_options -> map -> map` |
| val | [`withTitle`](../sig/GEO_MAP.md#val-withtitle) | `string -> map -> map` |

---

<sub>Generated by runedoc from lib/gis/viz/geo\_map.sml; do not edit.</sub>
