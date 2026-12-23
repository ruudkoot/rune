# signature GEO_MAP

[Geospatial Visualization and Cartography](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_MAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 66 of 66 entries documented |
| Tests | not listed |
| Source | [lib/gis/viz/geo\_map\_sig.sml](../../../../lib/gis/viz/geo_map_sig.sml) |

## Synopsis

```sml
signature GEO_MAP
structure GeoMap :> GEO_MAP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoMap`](../str/GeoMap.md) | Declarative publication cartography builder with D3-geo adaptive spherical clipping, thematic layers, map furniture, spatial-indexed picking, coordinate inversion, and VizFigure panel composition (docs/plans/lib/gis.md, M18). | [lib/gis/viz/geo\_map.sml](../../../../lib/gis/viz/geo_map.sml) |

Declarative publication cartography builder with D3-geo adaptive spherical
clipping, thematic layers, map furniture, spatial-indexed picking,
coordinate inversion, and VizFigure panel composition.

## Contents

[Types](#types) &middot;
[Defaults and builder modifiers](#defaults-and-builder-modifiers) &middot;
[Thematic and vector/raster map layers](#thematic-and-vectorraster-map-layers) &middot;
[Cartographic furniture](#cartographic-furniture) &middot;
[Compilation, interaction, and export bridges](#compilation-interaction-and-export-bridges)

## Interface

<pre>
signature GEO_MAP =
sig
  type <a href="#type-map">map</a>
  type <a href="#type-t">t</a> = map
  type <a href="#type-padding">padding</a> = {
    <a href="#fld-padding.top">top</a> : real,
    <a href="#fld-padding.right">right</a> : real,
    <a href="#fld-padding.bottom">bottom</a> : real,
    <a href="#fld-padding.left">left</a> : real
  }
  datatype <a href="#type-legend_pos">legend_pos</a> =
      <a href="#con-legendauto">LegendAuto</a>
    | <a href="#con-legendtopright">LegendTopRight</a>
    | <a href="#con-legendtopleft">LegendTopLeft</a>
    | <a href="#con-legendbottomright">LegendBottomRight</a>
    | <a href="#con-legendbottomleft">LegendBottomLeft</a>
    | <a href="#con-legendoutsideright">LegendOutsideRight</a>
    | <a href="#con-legendnone">LegendNone</a>
  datatype <a href="#type-scale_units">scale_units</a> =
      <a href="#con-metric">Metric</a>
    | <a href="#con-imperial">Imperial</a>
  datatype <a href="#type-north_style">north_style</a> =
      <a href="#con-simplearrow">SimpleArrow</a>
    | <a href="#con-classicsplit">ClassicSplit</a>
    | <a href="#con-compassrose">CompassRose</a>
  type <a href="#type-polygon_style">polygon_style</a> = {
    <a href="#fld-polygon_style.fill">fill</a> : Color.t option,
    <a href="#fld-polygon_style.stroke">stroke</a> : Color.t option,
    <a href="#fld-polygon_style.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-polygon_style.dash">dash</a> : real list
  }
  type <a href="#type-line_style">line_style</a> = {
    <a href="#fld-line_style.color">color</a> : Color.t,
    <a href="#fld-line_style.widthpt">widthPt</a> : real,
    <a href="#fld-line_style.dash">dash</a> : real list,
    <a href="#fld-line_style.cap">cap</a> : DrawPath.line_cap,
    <a href="#fld-line_style.join">join</a> : DrawPath.line_join
  }
  type <a href="#type-point_style">point_style</a> = {
    <a href="#fld-point_style.marker">marker</a> : VizLegend.marker_shape,
    <a href="#fld-point_style.radiuspt">radiusPt</a> : real,
    <a href="#fld-point_style.fill">fill</a> : Color.t,
    <a href="#fld-point_style.stroke">stroke</a> : Color.t option,
    <a href="#fld-point_style.strokewidthpt">strokeWidthPt</a> : real
  }
  type <a href="#type-graticule_options">graticule_options</a> = {
    <a href="#fld-graticule_options.lonstepdeg">lonStepDeg</a> : real,
    <a href="#fld-graticule_options.latstepdeg">latStepDeg</a> : real,
    <a href="#fld-graticule_options.lonrangedeg">lonRangeDeg</a> : real * real,
    <a href="#fld-graticule_options.latrangedeg">latRangeDeg</a> : real * real,
    <a href="#fld-graticule_options.minordivisions">minorDivisions</a> : int,
    <a href="#fld-graticule_options.majorwidthpt">majorWidthPt</a> : real,
    <a href="#fld-graticule_options.majorcolor">majorColor</a> : Color.t,
    <a href="#fld-graticule_options.minorcolor">minorColor</a> : Color.t option,
    <a href="#fld-graticule_options.showlabels">showLabels</a> : bool,
    <a href="#fld-graticule_options.labelsizept">labelSizePt</a> : real,
    <a href="#fld-graticule_options.drawborder">drawBorder</a> : bool,
    <a href="#fld-graticule_options.bordercolor">borderColor</a> : Color.t option
  }
  type <a href="#type-tissot_options">tissot_options</a> = {
    <a href="#fld-tissot_options.lonstepdeg">lonStepDeg</a> : real,
    <a href="#fld-tissot_options.latstepdeg">latStepDeg</a> : real,
    <a href="#fld-tissot_options.lonrangedeg">lonRangeDeg</a> : real * real,
    <a href="#fld-tissot_options.latrangedeg">latRangeDeg</a> : real * real,
    <a href="#fld-tissot_options.radiusmeters">radiusMeters</a> : real,
    <a href="#fld-tissot_options.fillcolor">fillColor</a> : Color.t,
    <a href="#fld-tissot_options.strokecolor">strokeColor</a> : Color.t,
    <a href="#fld-tissot_options.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-tissot_options.useanalytical">useAnalytical</a> : bool
  }
  type <a href="#type-scale_bar_options">scale_bar_options</a> = {
    <a href="#fld-scale_bar_options.units">units</a> : scale_units,
    <a href="#fld-scale_bar_options.position">position</a> : legend_pos,
    <a href="#fld-scale_bar_options.maxwidthpt">maxWidthPt</a> : real,
    <a href="#fld-scale_bar_options.barheightpt">barHeightPt</a> : real,
    <a href="#fld-scale_bar_options.segments">segments</a> : int,
    <a href="#fld-scale_bar_options.fontsizept">fontSizePt</a> : real
  }
  type <a href="#type-north_arrow_options">north_arrow_options</a> = {
    <a href="#fld-north_arrow_options.style">style</a> : north_style,
    <a href="#fld-north_arrow_options.position">position</a> : legend_pos,
    <a href="#fld-north_arrow_options.sizept">sizePt</a> : real,
    <a href="#fld-north_arrow_options.anchorlonlat">anchorLonLat</a> : (real * real) option,
    <a href="#fld-north_arrow_options.fontsizept">fontSizePt</a> : real
  }
  type <a href="#type-hit_result">hit_result</a> = {
    <a href="#fld-hit_result.layerid">layerId</a> : string,
    <a href="#fld-hit_result.featureid">featureId</a> : string,
    <a href="#fld-hit_result.distancept">distancePt</a> : real
  }
  type <a href="#type-region_hit">region_hit</a> = {
    <a href="#fld-region_hit.layerid">layerId</a> : string,
    <a href="#fld-region_hit.featureid">featureId</a> : string
  }
  type <a href="#type-compiled_map">compiled_map</a>
  val <a href="#val-empty">empty</a> : map
  val <a href="#val-defaultgraticuleoptions">defaultGraticuleOptions</a> : graticule_options
  val <a href="#val-defaulttissotoptions">defaultTissotOptions</a> : tissot_options
  val <a href="#val-defaultscalebaroptions">defaultScaleBarOptions</a> : scale_bar_options
  val <a href="#val-defaultnortharrowoptions">defaultNorthArrowOptions</a> : north_arrow_options
  val <a href="#val-withcrs">withCrs</a> : Crs.t -&gt; map -&gt; map
  val <a href="#val-withextent">withExtent</a> : GeoGeom.bbox -&gt; map -&gt; map
  val <a href="#val-withsize">withSize</a> : real * real -&gt; map -&gt; map
  val <a href="#val-withtheme">withTheme</a> : VizTheme.t -&gt; map -&gt; map
  val <a href="#val-withbackground">withBackground</a> : Color.t option -&gt; map -&gt; map
  val <a href="#val-withpadding">withPadding</a> : padding -&gt; map -&gt; map
  val <a href="#val-withtitle">withTitle</a> : string -&gt; map -&gt; map
  val <a href="#val-withsubtitle">withSubtitle</a> : string -&gt; map -&gt; map
  val <a href="#val-withlegend">withLegend</a> : legend_pos -&gt; map -&gt; map
  val <a href="#val-withlegendentries">withLegendEntries</a> : VizLegend.entry list -&gt; map -&gt; map
  val <a href="#val-withgloberotation">withGlobeRotation</a> : {
    <a href="#fld-withgloberotation.lon0deg">lon0Deg</a> : real,
    <a href="#fld-withgloberotation.lat0deg">lat0Deg</a> : real,
    <a href="#fld-withgloberotation.rolldeg">rollDeg</a> : real
  } -&gt; map -&gt; map
  val <a href="#val-withfontbook">withFontBook</a> : FontBook.t -&gt; map -&gt; map
  val <a href="#val-addpolygons">addPolygons</a> : {
    <a href="#fld-addpolygons.id">id</a> : string,
    <a href="#fld-addpolygons.features">features</a> : {id : string, geometry : GeoGeom.t, style : polygon_style option} list,
    <a href="#fld-addpolygons.defaultstyle">defaultStyle</a> : polygon_style
  } -&gt; map -&gt; map
  val <a href="#val-addspherepolygons">addSpherePolygons</a> : {
    <a href="#fld-addspherepolygons.id">id</a> : string,
    <a href="#fld-addspherepolygons.features">features</a> : {id : string, polygon : GeoSphere.s2_polygon, style : polygon_style option} list,
    <a href="#fld-addspherepolygons.defaultstyle">defaultStyle</a> : polygon_style
  } -&gt; map -&gt; map
  val <a href="#val-addchoropleth">addChoropleth</a> : {
    <a href="#fld-addchoropleth.id">id</a> : string,
    <a href="#fld-addchoropleth.features">features</a> : {id : string, geometry : GeoGeom.t, value : real option} list,
    <a href="#fld-addchoropleth.colorscale">colorScale</a> : VizScale.color_scale,
    <a href="#fld-addchoropleth.domain">domain</a> : real * real,
    <a href="#fld-addchoropleth.nodatacolor">noDataColor</a> : Color.t,
    <a href="#fld-addchoropleth.nodatalabel">noDataLabel</a> : string option,
    <a href="#fld-addchoropleth.legendtitle">legendTitle</a> : string option,
    <a href="#fld-addchoropleth.precision">precision</a> : int option,
    <a href="#fld-addchoropleth.stroke">stroke</a> : Color.t option,
    <a href="#fld-addchoropleth.strokewidthpt">strokeWidthPt</a> : real
  } -&gt; map -&gt; map
  val <a href="#val-addlines">addLines</a> : {
    <a href="#fld-addlines.id">id</a> : string,
    <a href="#fld-addlines.features">features</a> : {id : string, geometry : GeoGeom.t, style : line_style option} list,
    <a href="#fld-addlines.defaultstyle">defaultStyle</a> : line_style
  } -&gt; map -&gt; map
  val <a href="#val-addpoints">addPoints</a> : {
    <a href="#fld-addpoints.id">id</a> : string,
    <a href="#fld-addpoints.features">features</a> : {id : string, lonLat : real * real, style : point_style option} list,
    <a href="#fld-addpoints.defaultstyle">defaultStyle</a> : point_style
  } -&gt; map -&gt; map
  val <a href="#val-addbubbles">addBubbles</a> : {
    <a href="#fld-addbubbles.id">id</a> : string,
    <a href="#fld-addbubbles.features">features</a> : {id : string, lonLat : real * real, value : real} list,
    <a href="#fld-addbubbles.sizescale">sizeScale</a> : VizScale.size_scale,
    <a href="#fld-addbubbles.domain">domain</a> : real * real,
    <a href="#fld-addbubbles.radiusrangept">radiusRangePt</a> : real * real,
    <a href="#fld-addbubbles.fill">fill</a> : Color.t,
    <a href="#fld-addbubbles.stroke">stroke</a> : Color.t,
    <a href="#fld-addbubbles.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-addbubbles.legendtitle">legendTitle</a> : string option,
    <a href="#fld-addbubbles.legendvalues">legendValues</a> : real list
  } -&gt; map -&gt; map
  val <a href="#val-adddotdensity">addDotDensity</a> : {
    <a href="#fld-adddotdensity.id">id</a> : string,
    <a href="#fld-adddotdensity.features">features</a> : {id : string, geometry : GeoGeom.t, count : int} list,
    <a href="#fld-adddotdensity.dotradiuspt">dotRadiusPt</a> : real,
    <a href="#fld-adddotdensity.color">color</a> : Color.t,
    <a href="#fld-adddotdensity.seed">seed</a> : Word64.word
  } -&gt; map -&gt; map
  val <a href="#val-addh3cells">addH3Cells</a> : {
    <a href="#fld-addh3cells.id">id</a> : string,
    <a href="#fld-addh3cells.cells">cells</a> : {cell : H3.t, value : real} list,
    <a href="#fld-addh3cells.colorscale">colorScale</a> : VizScale.color_scale,
    <a href="#fld-addh3cells.domain">domain</a> : real * real,
    <a href="#fld-addh3cells.stroke">stroke</a> : Color.t option,
    <a href="#fld-addh3cells.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-addh3cells.legendtitle">legendTitle</a> : string option
  } -&gt; map -&gt; map
  val <a href="#val-adds2cells">addS2Cells</a> : {
    <a href="#fld-adds2cells.id">id</a> : string,
    <a href="#fld-adds2cells.cells">cells</a> : {cell : S2Cell.t, value : real} list,
    <a href="#fld-adds2cells.colorscale">colorScale</a> : VizScale.color_scale,
    <a href="#fld-adds2cells.domain">domain</a> : real * real,
    <a href="#fld-adds2cells.stroke">stroke</a> : Color.t option,
    <a href="#fld-adds2cells.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-adds2cells.legendtitle">legendTitle</a> : string option
  } -&gt; map -&gt; map
  val <a href="#val-addisolines">addIsolines</a> : {
    <a href="#fld-addisolines.id">id</a> : string,
    <a href="#fld-addisolines.lines">lines</a> : {id : string, geometry : GeoGeom.t, value : real, label : string option} list,
    <a href="#fld-addisolines.colorscale">colorScale</a> : VizScale.color_scale,
    <a href="#fld-addisolines.domain">domain</a> : real * real,
    <a href="#fld-addisolines.widthpt">widthPt</a> : real,
    <a href="#fld-addisolines.showlabels">showLabels</a> : bool
  } -&gt; map -&gt; map
  val <a href="#val-addgeodesicarcs">addGeodesicArcs</a> : {
    <a href="#fld-addgeodesicarcs.id">id</a> : string,
    <a href="#fld-addgeodesicarcs.arcs">arcs</a> : {id : string, fromLonLat : real * real, toLonLat : real * real, value : real option} list,
    <a href="#fld-addgeodesicarcs.colorscale">colorScale</a> : VizScale.color_scale option,
    <a href="#fld-addgeodesicarcs.domain">domain</a> : real * real,
    <a href="#fld-addgeodesicarcs.defaultcolor">defaultColor</a> : Color.t,
    <a href="#fld-addgeodesicarcs.widthpt">widthPt</a> : real,
    <a href="#fld-addgeodesicarcs.arrow">arrow</a> : DrawArrow.spec option,
    <a href="#fld-addgeodesicarcs.arrowsizept">arrowSizePt</a> : real,
    <a href="#fld-addgeodesicarcs.segments">segments</a> : int
  } -&gt; map -&gt; map
  val <a href="#val-addrasteroverlay">addRasterOverlay</a> : {
    <a href="#fld-addrasteroverlay.id">id</a> : string,
    <a href="#fld-addrasteroverlay.image">image</a> : Image.t,
    <a href="#fld-addrasteroverlay.bounds">bounds</a> : GeoGeom.bbox,
    <a href="#fld-addrasteroverlay.crs">crs</a> : Crs.t option,
    <a href="#fld-addrasteroverlay.opacity">opacity</a> : real
  } -&gt; map -&gt; map
  val <a href="#val-addlabels">addLabels</a> : {
    <a href="#fld-addlabels.id">id</a> : string,
    <a href="#fld-addlabels.features">features</a> : {
      id : string,
      text : string,
      lonLat : real * real,
      priority : real,
      offsetPt : real,
      style : GeoLabel.label_style option
    } list,
    <a href="#fld-addlabels.defaultstyle">defaultStyle</a> : GeoLabel.label_style option,
    <a href="#fld-addlabels.annealiterations">annealIterations</a> : int,
    <a href="#fld-addlabels.seed">seed</a> : Word64.word
  } -&gt; map -&gt; map
  val <a href="#val-addpolygonlabels">addPolygonLabels</a> : {
    <a href="#fld-addpolygonlabels.id">id</a> : string,
    <a href="#fld-addpolygonlabels.features">features</a> : {
      id : string,
      text : string,
      geometry : GeoGeom.t,
      priority : real,
      style : GeoLabel.label_style option
    } list,
    <a href="#fld-addpolygonlabels.tolerancept">tolerancePt</a> : real,
    <a href="#fld-addpolygonlabels.defaultstyle">defaultStyle</a> : GeoLabel.label_style option,
    <a href="#fld-addpolygonlabels.annealiterations">annealIterations</a> : int,
    <a href="#fld-addpolygonlabels.seed">seed</a> : Word64.word
  } -&gt; map -&gt; map
  val <a href="#val-addpathlabels">addPathLabels</a> : {
    <a href="#fld-addpathlabels.id">id</a> : string,
    <a href="#fld-addpathlabels.features">features</a> : {
      id : string,
      text : string,
      geometry : GeoGeom.t,
      style : GeoLabel.label_style option
    } list,
    <a href="#fld-addpathlabels.defaultstyle">defaultStyle</a> : GeoLabel.label_style option,
    <a href="#fld-addpathlabels.align">align</a> : FontLayout.align,
    <a href="#fld-addpathlabels.normaloffsetpt">normalOffsetPt</a> : real,
    <a href="#fld-addpathlabels.upright">upright</a> : bool
  } -&gt; map -&gt; map
  val <a href="#val-withgraticule">withGraticule</a> : graticule_options -&gt; map -&gt; map
  val <a href="#val-withtissot">withTissot</a> : tissot_options -&gt; map -&gt; map
  val <a href="#val-withscalebar">withScaleBar</a> : scale_bar_options -&gt; map -&gt; map
  val <a href="#val-withnortharrow">withNorthArrow</a> : north_arrow_options -&gt; map -&gt; map
  val <a href="#val-withinsetlocator">withInsetLocator</a> : {
    <a href="#fld-withinsetlocator.overlay">overlay</a> : map,
    <a href="#fld-withinsetlocator.rectfrac">rectFrac</a> : Geom2d.box,
    <a href="#fld-withinsetlocator.bordercolor">borderColor</a> : Color.t option,
    <a href="#fld-withinsetlocator.borderwidthpt">borderWidthPt</a> : real
  } -&gt; map -&gt; map
  val <a href="#val-compile">compile</a> : map -&gt; compiled_map
  val <a href="#val-scene">scene</a> : compiled_map -&gt; Draw.scene
  val <a href="#val-viewport">viewport</a> : compiled_map -&gt; Geom2d.box
  val <a href="#val-screentolonlat">screenToLonLat</a> : compiled_map -&gt; Geom2d.point -&gt; (real * real) option
  val <a href="#val-lonlattoscreen">lonLatToScreen</a> : compiled_map -&gt; real * real -&gt; Geom2d.point option
  val <a href="#val-hittestmap">hitTestMap</a> : compiled_map -&gt; Geom2d.point -&gt; hit_result list
  val <a href="#val-regionquery">regionQuery</a> : compiled_map -&gt; Geom2d.box -&gt; region_hit list
  val <a href="#val-featuresnapshots">featureSnapshots</a> : compiled_map -&gt; {
    <a href="#fld-featuresnapshots.layerid">layerId</a> : string,
    <a href="#fld-featuresnapshots.featureid">featureId</a> : string,
    <a href="#fld-featuresnapshots.bbox">bbox</a> : Geom2d.box,
    <a href="#fld-featuresnapshots.hash">hash</a> : Word64.word
  } list
  val <a href="#val-mapviewmeta">mapViewMeta</a> : compiled_map -&gt; {
    <a href="#fld-mapviewmeta.widthpt">widthPt</a> : real,
    <a href="#fld-mapviewmeta.heightpt">heightPt</a> : real,
    <a href="#fld-mapviewmeta.viewhash">viewHash</a> : Word64.word
  }
  val <a href="#val-todraw">toDraw</a> : map -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : {<a href="#fld-toimage.widthpx">widthPx</a> : int, <a href="#fld-toimage.heightpx">heightPx</a> : int} -&gt; map -&gt; Image.t
  val <a href="#val-topanel">toPanel</a> : map -&gt; VizFigure.panel
  val <a href="#val-extractpanels">extractPanels</a> : VizFigure.compiled -&gt; compiled_map list
end
</pre>

## Types

### <a name="type-map"></a>`map`

```sml
type map
```

Immutable declarative map specification accumulating CRS, layers, and furniture.

### <a name="type-t"></a>`t`

```sml
type t = map
```

Alias for [`map`](#type-map).

### <a name="type-padding"></a>`padding`

```sml
type padding = {
  top : real,
  right : real,
  bottom : real,
  left : real
}
```

Outer canvas margin padding in typographic points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padding.top"></a>`top` | `real` |  |
| <a name="fld-padding.right"></a>`right` | `real` |  |
| <a name="fld-padding.bottom"></a>`bottom` | `real` |  |
| <a name="fld-padding.left"></a>`left` | `real` |  |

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

Placement of auto-generated and custom map legends relative to the map viewport.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-legendauto"></a>`LegendAuto` |  | Places legend outside right when space permits or bottom-right otherwise. |
| <a name="con-legendtopright"></a>`LegendTopRight` |  | Inside upper-right corner of the map viewport. |
| <a name="con-legendtopleft"></a>`LegendTopLeft` |  | Inside upper-left corner of the map viewport. |
| <a name="con-legendbottomright"></a>`LegendBottomRight` |  | Inside lower-right corner of the map viewport. |
| <a name="con-legendbottomleft"></a>`LegendBottomLeft` |  | Inside lower-left corner of the map viewport. |
| <a name="con-legendoutsideright"></a>`LegendOutsideRight` |  | Reserved margin column to the right of the map viewport. |
| <a name="con-legendnone"></a>`LegendNone` |  | Suppresses legend rendering. |

### <a name="type-scale_units"></a>`scale_units`

```sml
datatype scale_units =
    Metric
  | Imperial
```

Distance unit system for automatic geodesic scale bars.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-metric"></a>`Metric` |  | Kilometres and metres. |
| <a name="con-imperial"></a>`Imperial` |  | Miles and feet. |

### <a name="type-north_style"></a>`north_style`

```sml
datatype north_style =
    SimpleArrow
  | ClassicSplit
  | CompassRose
```

Visual glyph style for true-north orientation arrows.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplearrow"></a>`SimpleArrow` |  | Clean single-shaft filled arrowhead. |
| <a name="con-classicsplit"></a>`ClassicSplit` |  | Two-tone split triangle pointer. |
| <a name="con-compassrose"></a>`CompassRose` |  | Four-point compass rose inside a cardinal ring. |

### <a name="type-polygon_style"></a>`polygon_style`

```sml
type polygon_style = {
  fill : Color.t option,
  stroke : Color.t option,
  strokeWidthPt : real,
  dash : real list
}
```

Polygon fill and outline stroke styling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polygon_style.fill"></a>`fill` | `Color.t option` |  |
| <a name="fld-polygon_style.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-polygon_style.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-polygon_style.dash"></a>`dash` | `real list` |  |

### <a name="type-line_style"></a>`line_style`

```sml
type line_style = {
  color : Color.t,
  widthPt : real,
  dash : real list,
  cap : DrawPath.line_cap,
  join : DrawPath.line_join
}
```

Polyline stroke styling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line_style.color"></a>`color` | `Color.t` |  |
| <a name="fld-line_style.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-line_style.dash"></a>`dash` | `real list` |  |
| <a name="fld-line_style.cap"></a>`cap` | `DrawPath.line_cap` |  |
| <a name="fld-line_style.join"></a>`join` | `DrawPath.line_join` |  |

### <a name="type-point_style"></a>`point_style`

```sml
type point_style = {
  marker : VizLegend.marker_shape,
  radiusPt : real,
  fill : Color.t,
  stroke : Color.t option,
  strokeWidthPt : real
}
```

Point marker styling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point_style.marker"></a>`marker` | `VizLegend.marker_shape` |  |
| <a name="fld-point_style.radiuspt"></a>`radiusPt` | `real` |  |
| <a name="fld-point_style.fill"></a>`fill` | `Color.t` |  |
| <a name="fld-point_style.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-point_style.strokewidthpt"></a>`strokeWidthPt` | `real` |  |

### <a name="type-graticule_options"></a>`graticule_options`

```sml
type graticule_options = {
  lonStepDeg : real,
  latStepDeg : real,
  lonRangeDeg : real * real,
  latRangeDeg : real * real,
  minorDivisions : int,
  majorWidthPt : real,
  majorColor : Color.t,
  minorColor : Color.t option,
  showLabels : bool,
  labelSizePt : real,
  drawBorder : bool,
  borderColor : Color.t option
}
```

Projected graticule grid and degree-label configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graticule_options.lonstepdeg"></a>`lonStepDeg` | `real` |  |
| <a name="fld-graticule_options.latstepdeg"></a>`latStepDeg` | `real` |  |
| <a name="fld-graticule_options.lonrangedeg"></a>`lonRangeDeg` | `real * real` |  |
| <a name="fld-graticule_options.latrangedeg"></a>`latRangeDeg` | `real * real` |  |
| <a name="fld-graticule_options.minordivisions"></a>`minorDivisions` | `int` |  |
| <a name="fld-graticule_options.majorwidthpt"></a>`majorWidthPt` | `real` |  |
| <a name="fld-graticule_options.majorcolor"></a>`majorColor` | `Color.t` |  |
| <a name="fld-graticule_options.minorcolor"></a>`minorColor` | `Color.t option` |  |
| <a name="fld-graticule_options.showlabels"></a>`showLabels` | `bool` |  |
| <a name="fld-graticule_options.labelsizept"></a>`labelSizePt` | `real` |  |
| <a name="fld-graticule_options.drawborder"></a>`drawBorder` | `bool` |  |
| <a name="fld-graticule_options.bordercolor"></a>`borderColor` | `Color.t option` |  |

### <a name="type-tissot_options"></a>`tissot_options`

```sml
type tissot_options = {
  lonStepDeg : real,
  latStepDeg : real,
  lonRangeDeg : real * real,
  latRangeDeg : real * real,
  radiusMeters : real,
  fillColor : Color.t,
  strokeColor : Color.t,
  strokeWidthPt : real,
  useAnalytical : bool
}
```

Tissot's indicatrix distortion ellipse configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tissot_options.lonstepdeg"></a>`lonStepDeg` | `real` |  |
| <a name="fld-tissot_options.latstepdeg"></a>`latStepDeg` | `real` |  |
| <a name="fld-tissot_options.lonrangedeg"></a>`lonRangeDeg` | `real * real` |  |
| <a name="fld-tissot_options.latrangedeg"></a>`latRangeDeg` | `real * real` |  |
| <a name="fld-tissot_options.radiusmeters"></a>`radiusMeters` | `real` |  |
| <a name="fld-tissot_options.fillcolor"></a>`fillColor` | `Color.t` |  |
| <a name="fld-tissot_options.strokecolor"></a>`strokeColor` | `Color.t` |  |
| <a name="fld-tissot_options.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-tissot_options.useanalytical"></a>`useAnalytical` | `bool` |  |

### <a name="type-scale_bar_options"></a>`scale_bar_options`

```sml
type scale_bar_options = {
  units : scale_units,
  position : legend_pos,
  maxWidthPt : real,
  barHeightPt : real,
  segments : int,
  fontSizePt : real
}
```

Automatic Karney-geodesic scale bar configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scale_bar_options.units"></a>`units` | `scale_units` |  |
| <a name="fld-scale_bar_options.position"></a>`position` | `legend_pos` |  |
| <a name="fld-scale_bar_options.maxwidthpt"></a>`maxWidthPt` | `real` |  |
| <a name="fld-scale_bar_options.barheightpt"></a>`barHeightPt` | `real` |  |
| <a name="fld-scale_bar_options.segments"></a>`segments` | `int` |  |
| <a name="fld-scale_bar_options.fontsizept"></a>`fontSizePt` | `real` |  |

### <a name="type-north_arrow_options"></a>`north_arrow_options`

```sml
type north_arrow_options = {
  style : north_style,
  position : legend_pos,
  sizePt : real,
  anchorLonLat : (real * real) option,
  fontSizePt : real
}
```

Meridian-convergence-aware north arrow configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-north_arrow_options.style"></a>`style` | `north_style` |  |
| <a name="fld-north_arrow_options.position"></a>`position` | `legend_pos` |  |
| <a name="fld-north_arrow_options.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-north_arrow_options.anchorlonlat"></a>`anchorLonLat` | `(real * real) option` |  |
| <a name="fld-north_arrow_options.fontsizept"></a>`fontSizePt` | `real` |  |

### <a name="type-hit_result"></a>`hit_result`

```sml
type hit_result = {
  layerId : string,
  featureId : string,
  distancePt : real
}
```

Semantic picking record returned by [`hitTestMap`](#val-hittestmap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hit_result.layerid"></a>`layerId` | `string` |  |
| <a name="fld-hit_result.featureid"></a>`featureId` | `string` |  |
| <a name="fld-hit_result.distancept"></a>`distancePt` | `real` |  |

### <a name="type-region_hit"></a>`region_hit`

```sml
type region_hit = {
  layerId : string,
  featureId : string
}
```

Region query result record returned by [`regionQuery`](#val-regionquery).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-region_hit.layerid"></a>`layerId` | `string` |  |
| <a name="fld-region_hit.featureid"></a>`featureId` | `string` |  |

### <a name="type-compiled_map"></a>`compiled_map`

```sml
type compiled_map
```

Compiled map carrying rendered [`Draw.scene`](../../draw/sig/DRAW.md#type-scene), coordinate transforms, and R-tree index.

## Defaults and builder modifiers

### <a name="val-empty"></a>`empty`

```sml
val empty : map
```

Empty map using Equal Earth projection, `480 x 280` pt size, and [`VizTheme.publication`](../../viz/sig/VIZ_THEME.md#val-publication).

**Example** `let val cm = GeoMap.compile GeoMap.empty in #widthPt (GeoMap.scene cm) > 0.0 end`

### <a name="val-defaultgraticuleoptions"></a>`defaultGraticuleOptions`

```sml
val defaultGraticuleOptions : graticule_options
```

Default graticule options (`30` deg lon/lat steps, global extent, subtle stroke, degree labels on).

**Example** `Real.== (#lonStepDeg GeoMap.defaultGraticuleOptions, 30.0)`

### <a name="val-defaulttissotoptions"></a>`defaultTissotOptions`

```sml
val defaultTissotOptions : tissot_options
```

Default Tissot's indicatrix options (`60 x 30` deg grid, `500 km` analytical ellipses).

**Example** `Real.== (#radiusMeters GeoMap.defaultTissotOptions, 500000.0)`

### <a name="val-defaultscalebaroptions"></a>`defaultScaleBarOptions`

```sml
val defaultScaleBarOptions : scale_bar_options
```

Default metric scale bar options placed at bottom-left.

**Example** `#segments GeoMap.defaultScaleBarOptions = 4`

### <a name="val-defaultnortharrowoptions"></a>`defaultNorthArrowOptions`

```sml
val defaultNorthArrowOptions : north_arrow_options
```

Default classic split north arrow placed at top-right.

**Example** `#style GeoMap.defaultNorthArrowOptions = GeoMap.ClassicSplit`

### <a name="val-withcrs"></a>`withCrs`

```sml
val withCrs : Crs.t -> map -> map
```

`withCrs crs m` sets the target map projection or CRS on `m`.

![Gallery comparing Equal Earth, Winkel Tripel, Robinson, Mollweide, Natural Earth, and Eckert IV world projections.](../fig/GEO_MAP-val-withcrs-world-projections.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val specs = [
    ("Equal Earth", "+proj=eqearth +datum=WGS84 +units=m +no_defs"),
    ("Winkel Tripel", "+proj=wintri +datum=WGS84 +units=m +no_defs"),
    ("Robinson", "+proj=robin +datum=WGS84 +units=m +no_defs"),
    ("Mollweide", "+proj=moll +datum=WGS84 +units=m +no_defs"),
    ("Natural Earth", "+proj=natearth +datum=WGS84 +units=m +no_defs"),
    ("Eckert IV", "+proj=eck4 +datum=WGS84 +units=m +no_defs")
  ]
  val grat : graticule_options = {
    lonStepDeg = 60.0, latStepDeg = 30.0,
    lonRangeDeg = (~180.0, 180.0), latRangeDeg = (~60.0, 60.0),
    minorDivisions = 1, majorWidthPt = 0.4,
    majorColor = Color.fromRgb8 (200, 210, 220), minorColor = NONE,
    showLabels = false, labelSizePt = 6.0,
    drawBorder = true, borderColor = SOME (Color.fromRgb8 (120, 130, 145))
  }
  val panels = List.map (fn (title, ps) =>
    let
      val m = withFontBook book
        (withSize (168.0, 108.0)
          (withPadding {top = 18.0, right = 6.0, bottom = 6.0, left = 6.0}
            (withTitle title
              (withCrs (Crs.fromProjString ps)
                (withGraticule grat
                  (addSpherePolygons {
                    id = "w",
                    features = [{id = "land", polygon = GeoWorld.worldSphere, style = NONE}],
                    defaultStyle = {fill = SOME (Color.fromRgb8 (165, 195, 165)), stroke = SOME (Color.fromRgb8 (65, 85, 65)), strokeWidthPt = 0.4, dash = []}
                  } empty))))))
    in
      VizFigure.single (toPanel m)
    end) specs
in
  VizFigure.toDraw book (VizFigure.withTitle "World Map Projection Gallery" (VizFigure.grid {rows = 2, cols = 3, gapPt = 8.0} panels))
end
```

</details>

![Orthographic globe (+proj=ortho), North Polar Stereographic (EPSG:3413), and South Polar Stereographic (EPSG:3031).](../fig/GEO_MAP-val-withcrs-globe-and-polar.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val grat : graticule_options = {
    lonStepDeg = 45.0, latStepDeg = 30.0,
    lonRangeDeg = (~180.0, 180.0), latRangeDeg = (~75.0, 75.0),
    minorDivisions = 1, majorWidthPt = 0.4,
    majorColor = Color.fromRgb8 (190, 200, 212), minorColor = NONE,
    showLabels = false, labelSizePt = 6.0,
    drawBorder = true, borderColor = SOME (Color.fromRgb8 (90, 105, 120))
  }
  fun mkBase (title, crs, rotOpt, extOpt) =
    let
      val m0 = withFontBook book
        (withSize (146.0, 146.0)
          (withPadding {top = 20.0, right = 8.0, bottom = 8.0, left = 8.0}
            (withTitle title
              (withCrs crs
                (withGraticule grat
                  (addSpherePolygons {
                    id = "land",
                    features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}],
                    defaultStyle = {fill = SOME (Color.fromRgb8 (175, 200, 175)), stroke = SOME (Color.fromRgb8 (60, 80, 65)), strokeWidthPt = 0.45, dash = []}
                  } empty))))))
      val m1 = case rotOpt of SOME r => withGlobeRotation r m0 | NONE => m0
      val m2 = case extOpt of SOME b => withExtent b m1 | NONE => m1
    in
      VizFigure.single (toPanel m2)
    end
  val p1 = mkBase ("Orthographic Globe", Crs.fromProjString "+proj=ortho +datum=WGS84 +units=m +no_defs",
                   SOME {lon0Deg = 10.0, lat0Deg = 25.0, rollDeg = 0.0}, NONE)
  val p2 = mkBase ("North Polar (3413)", Crs.fromEpsg 3413,
                   NONE, SOME {minX = ~180.0, minY = 45.0, maxX = 180.0, maxY = 90.0})
  val p3 = mkBase ("South Polar (3031)", Crs.fromEpsg 3031,
                   NONE, SOME {minX = ~180.0, minY = ~90.0, maxX = 180.0, maxY = ~45.0})
in
  VizFigure.toDraw book (VizFigure.withTitle "Globe and Polar Stereographic Projections" (VizFigure.row 8.0 [p1, p2, p3]))
end
```

</details>

**Example** `let val m = GeoMap.withCrs Crs.webMercator GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

### <a name="val-withextent"></a>`withExtent`

```sml
val withExtent : GeoGeom.bbox -> map -> map
```

`withExtent bbox m` locks the geographic WGS 84 extent `(minX, minY, maxX, maxY)` of `m`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `bbox` is non-finite or inverted.

**Example** `let val m = GeoMap.withExtent {minX = ~10.0, minY = 35.0, maxX = 25.0, maxY = 60.0} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

### <a name="val-withsize"></a>`withSize`

```sml
val withSize : real * real -> map -> map
```

`withSize (widthPt, heightPt) m` sets the output canvas dimensions of `m` in points.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if dimensions are non-positive or non-finite.

**Example** `let val sc = GeoMap.toDraw (GeoMap.withSize (320.0, 180.0) GeoMap.empty) in Real.== (#widthPt sc, 320.0) andalso Real.== (#heightPt sc, 180.0) end`

### <a name="val-withtheme"></a>`withTheme`

```sml
val withTheme : VizTheme.t -> map -> map
```

`withTheme theme m` sets the [`VizTheme.t`](../../viz/sig/VIZ_THEME.md#type-t) color, palette, and typography theme of `m`.

**Example** `let val sc = GeoMap.toDraw (GeoMap.withTheme VizTheme.dark GeoMap.empty) in isSome (#background sc) end`

### <a name="val-withbackground"></a>`withBackground`

```sml
val withBackground : Color.t option -> map -> map
```

`withBackground bgOpt m` overrides the canvas background color (`NONE` for transparent).

**Example** `let val sc = GeoMap.toDraw (GeoMap.withBackground NONE GeoMap.empty) in not (isSome (#background sc)) end`

### <a name="val-withpadding"></a>`withPadding`

```sml
val withPadding : padding -> map -> map
```

`withPadding pad m` sets outer margin padding `{top, right, bottom, left}` in points.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if any padding value is negative or non-finite.

**Example** `let val sc = GeoMap.toDraw (GeoMap.withPadding {top = 12.0, right = 12.0, bottom = 12.0, left = 12.0} GeoMap.empty) in #widthPt sc > 0.0 end`

### <a name="val-withtitle"></a>`withTitle`

```sml
val withTitle : string -> map -> map
```

`withTitle title m` sets the main header title rendered above the map viewport.

**Example** `let val sc = GeoMap.toDraw (GeoMap.withTitle "World Map" GeoMap.empty) in #heightPt sc > 0.0 end`

### <a name="val-withsubtitle"></a>`withSubtitle`

```sml
val withSubtitle : string -> map -> map
```

`withSubtitle sub m` sets a secondary subtitle rendered below the main title.

**Example** `let val sc = GeoMap.toDraw (GeoMap.withSubtitle "Equal Earth" (GeoMap.withTitle "World" GeoMap.empty)) in #heightPt sc > 0.0 end`

### <a name="val-withlegend"></a>`withLegend`

```sml
val withLegend : legend_pos -> map -> map
```

`withLegend pos m` configures legend placement ([`LegendAuto`](#con-legendauto), [`LegendNone`](#con-legendnone), etc.) on `m`.

**Example** `let val sc = GeoMap.toDraw (GeoMap.withLegend GeoMap.LegendNone GeoMap.empty) in #widthPt sc > 0.0 end`

### <a name="val-withlegendentries"></a>`withLegendEntries`

```sml
val withLegendEntries : VizLegend.entry list -> map -> map
```

`withLegendEntries entries m` appends custom [`VizLegend.entry`](../../viz/sig/VIZ_LEGEND.md#type-entry) swatch/marker items to `m`.

### <a name="val-withgloberotation"></a>`withGlobeRotation`

```sml
val withGlobeRotation : {
  lon0Deg : real,
  lat0Deg : real,
  rollDeg : real
} -> map -> map
```

`withGlobeRotation cfg m` sets projection center `(lon0Deg, lat0Deg)` and screen `rollDeg` rotation.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if inputs are non-finite or `|lat0Deg| > 90.0`.

**Example** `let val m = GeoMap.withGlobeRotation {lon0Deg = 15.0, lat0Deg = 35.0, rollDeg = 0.0} (GeoMap.withCrs (Crs.fromProjString "+proj=ortho +datum=WGS84 +units=m +no_defs") GeoMap.empty) in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withgloberotation.lon0deg"></a>`lon0Deg` | `real` |  |
| <a name="fld-withgloberotation.lat0deg"></a>`lat0Deg` | `real` |  |
| <a name="fld-withgloberotation.rolldeg"></a>`rollDeg` | `real` |  |

### <a name="val-withfontbook"></a>`withFontBook`

```sml
val withFontBook : FontBook.t -> map -> map
```

`withFontBook book m` overrides the [`FontBook.t`](../../font/sig/FONT_BOOK.md#type-t) used when compiling `m` outside [`VizFigure`](../../viz/str/VizFigure.md).

## Thematic and vector/raster map layers

### <a name="val-addpolygons"></a>`addPolygons`

```sml
val addPolygons : {
  id : string,
  features : {id : string, geometry : GeoGeom.t, style : polygon_style option} list,
  defaultStyle : polygon_style
} -> map -> map
```

`addPolygons cfg m` adds a vector polygon layer clipped and adaptively resampled for the map CRS.

**Example** `let val m = GeoMap.addPolygons {id = "continents", features = List.map (fn c => {id = #name c, geometry = #geometry c, style = NONE}) GeoWorld.worldContinents, defaultStyle = {fill = SOME (Color.fromRgb8 (210, 220, 210)), stroke = SOME Color.black, strokeWidthPt = 0.6, dash = []}} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpolygons.id"></a>`id` | `string` |  |
| <a name="fld-addpolygons.features"></a>`features` | `{id : string, geometry : GeoGeom.t, style : polygon_style option} list` |  |
| <a name="fld-addpolygons.defaultstyle"></a>`defaultStyle` | `polygon_style` |  |

### <a name="val-addspherepolygons"></a>`addSpherePolygons`

```sml
val addSpherePolygons : {
  id : string,
  features : {id : string, polygon : GeoSphere.s2_polygon, style : polygon_style option} list,
  defaultStyle : polygon_style
} -> map -> map
```

`addSpherePolygons cfg m` adds spherical `S^2` polygons clipped cleanly against antimeridian or horizon caps.

![Spherical S^2 clipping across the Pacific antimeridian (lon\_0 = 180) and Orthographic horizon (lon\_0 = -30).](../fig/GEO_MAP-val-addspherepolygons.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val grat : graticule_options = {
    lonStepDeg = 60.0, latStepDeg = 30.0,
    lonRangeDeg = (~180.0, 180.0), latRangeDeg = (~60.0, 60.0),
    minorDivisions = 1, majorWidthPt = 0.4,
    majorColor = Color.fromRgb8 (190, 200, 210), minorColor = NONE,
    showLabels = false, labelSizePt = 6.0,
    drawBorder = true, borderColor = SOME Color.black
  }
  val land = {
    id = "land",
    features = [{id = "world", polygon = GeoWorld.worldSphere, style = NONE}],
    defaultStyle = {fill = SOME (Color.fromRgb8 (180, 205, 180)), stroke = SOME (Color.fromRgb8 (60, 80, 60)), strokeWidthPt = 0.45, dash = []}
  }
  val pacificBox = GeoSphere.fromLoops (Vector.fromList [
    GeoSphere.loopFromPoints (Vector.fromList [
      GeoSphere.fromLonLatDeg (155.0, ~25.0),
      GeoSphere.fromLonLatDeg (~160.0, ~25.0),
      GeoSphere.fromLonLatDeg (~160.0, 15.0),
      GeoSphere.fromLonLatDeg (155.0, 15.0)
    ])
  ])
  val p1 = VizFigure.single (toPanel (
    withFontBook book
      (withSize (210.0, 145.0)
        (withTitle "Antimeridian Clip (lon_0 = 180)"
          (withCrs (Crs.fromProjString "+proj=robin +lon_0=180 +datum=WGS84 +units=m +no_defs")
            (withGraticule grat
              (addSpherePolygons {
                id = "cap",
                features = [{id = "pac", polygon = pacificBox, style = NONE}],
                defaultStyle = {fill = SOME (Color.withAlpha 0.30 (Vector.sub (ColorPalette.okabeIto, 4))), stroke = SOME (Vector.sub (ColorPalette.okabeIto, 4)), strokeWidthPt = 1.0, dash = []}
              } (addSpherePolygons land empty))))))))
  val p2 = VizFigure.single (toPanel (
    withFontBook book
      (withSize (165.0, 145.0)
        (withTitle "Horizon Clip (Ortho)"
          (withGlobeRotation {lon0Deg = ~30.0, lat0Deg = 25.0, rollDeg = 0.0}
            (withCrs (Crs.fromProjString "+proj=ortho +datum=WGS84 +units=m +no_defs")
              (withGraticule grat (addSpherePolygons land empty))))))))
in
  VizFigure.toDraw book (VizFigure.withTitle "S^2 Antimeridian and Horizon Clipping" (VizFigure.row 8.0 [p1, p2]))
end
```

</details>

**Example** `let val m = GeoMap.addSpherePolygons {id = "land", features = [{id = "world", polygon = GeoWorld.worldSphere, style = NONE}], defaultStyle = {fill = SOME (Color.fromRgb8 (210, 220, 210)), stroke = SOME Color.black, strokeWidthPt = 0.6, dash = []}} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addspherepolygons.id"></a>`id` | `string` |  |
| <a name="fld-addspherepolygons.features"></a>`features` | `{id : string, polygon : GeoSphere.s2_polygon, style : polygon_style option} list` |  |
| <a name="fld-addspherepolygons.defaultstyle"></a>`defaultStyle` | `polygon_style` |  |

### <a name="val-addchoropleth"></a>`addChoropleth`

```sml
val addChoropleth : {
  id : string,
  features : {id : string, geometry : GeoGeom.t, value : real option} list,
  colorScale : VizScale.color_scale,
  domain : real * real,
  noDataColor : Color.t,
  noDataLabel : string option,
  legendTitle : string option,
  precision : int option,
  stroke : Color.t option,
  strokeWidthPt : real
} -> map -> map
```

`addChoropleth cfg m` adds a choropleth polygon layer shaded via `colorScale` with automatic legend generation.

Uses [`VizLegend.buildBinnedLegend`](../../viz/sig/VIZ_LEGEND.md#val-buildbinnedlegend) when `colorScale` is [`VizScale.Binned`](../../viz/sig/VIZ_SCALE.md#con-binned) and [`VizLegend.buildColorbar`](../../viz/sig/VIZ_LEGEND.md#val-buildcolorbar)
for continuous sequential or diverging scales.

![Global country GDP-per-capita binned choropleth shaded with VizScale.Binned and VizLegend.buildBinnedLegend.](../fig/GEO_MAP-val-addchoropleth.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val rows = Vector.fromList GeoWorld.worldCountries
  val vals = Vector.map #gdpPerCapitaK rows
  val bs = VizScale.classifyJenks (vals, 4)
  val cols = Vector.tabulate (4, fn i =>
    ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis (Real.fromInt i / 3.0))
  val feats = List.map (fn c => {id = #iso3 c, geometry = #geometry c, value = SOME (#gdpPerCapitaK c)}) GeoWorld.worldCountries
  val m = withFontBook book
    (withTitle "World GDP per Capita (Fisher-Jenks k = 4)"
      (withSize (460.0, 240.0)
        (withGraticule defaultGraticuleOptions
          (addChoropleth {
            id = "gdp",
            features = feats,
            colorScale = VizScale.Binned {breaks = bs, colors = cols},
            domain = (0.0, 90.0),
            noDataColor = Color.fromRgb8 (210, 215, 220),
            noDataLabel = SOME "No Data",
            legendTitle = SOME "GDP/cap ($k)",
            precision = SOME 0,
            stroke = SOME Color.white,
            strokeWidthPt = 0.45
          } empty))))
in
  toDraw m
end
```

</details>

**Example** `let val bs = Vector.fromList [0.0, 10.0, 50.0] val cs = Vector.fromList [Color.fromRgb8 (220, 235, 247), Color.fromRgb8 (49, 130, 189)] val feats = List.map (fn c => {id = #iso3 c, geometry = #geometry c, value = SOME (#gdpPerCapitaK c)}) GeoWorld.worldCountries val m = GeoMap.addChoropleth {id = "gdp", features = feats, colorScale = VizScale.Binned {breaks = bs, colors = cs}, domain = (0.0, 50.0), noDataColor = Color.fromRgb8 (200, 200, 200), noDataLabel = NONE, legendTitle = SOME "GDP", precision = SOME 0, stroke = SOME Color.white, strokeWidthPt = 0.5} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addchoropleth.id"></a>`id` | `string` |  |
| <a name="fld-addchoropleth.features"></a>`features` | `{id : string, geometry : GeoGeom.t, value : real option} list` |  |
| <a name="fld-addchoropleth.colorscale"></a>`colorScale` | `VizScale.color_scale` |  |
| <a name="fld-addchoropleth.domain"></a>`domain` | `real * real` |  |
| <a name="fld-addchoropleth.nodatacolor"></a>`noDataColor` | `Color.t` |  |
| <a name="fld-addchoropleth.nodatalabel"></a>`noDataLabel` | `string option` |  |
| <a name="fld-addchoropleth.legendtitle"></a>`legendTitle` | `string option` |  |
| <a name="fld-addchoropleth.precision"></a>`precision` | `int option` |  |
| <a name="fld-addchoropleth.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-addchoropleth.strokewidthpt"></a>`strokeWidthPt` | `real` |  |

### <a name="val-addlines"></a>`addLines`

```sml
val addLines : {
  id : string,
  features : {id : string, geometry : GeoGeom.t, style : line_style option} list,
  defaultStyle : line_style
} -> map -> map
```

`addLines cfg m` adds a clipped and resampled polyline layer to `m`.

**Example** `let val line = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (~10.0, 0.0), GeoGeom.xy (20.0, 10.0)]) val m = GeoMap.addLines {id = "routes", features = [{id = "r1", geometry = line, style = NONE}], defaultStyle = {color = Color.black, widthPt = 1.0, dash = [], cap = DrawPath.CapRound, join = DrawPath.JoinRound}} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlines.id"></a>`id` | `string` |  |
| <a name="fld-addlines.features"></a>`features` | `{id : string, geometry : GeoGeom.t, style : line_style option} list` |  |
| <a name="fld-addlines.defaultstyle"></a>`defaultStyle` | `line_style` |  |

### <a name="val-addpoints"></a>`addPoints`

```sml
val addPoints : {
  id : string,
  features : {id : string, lonLat : real * real, style : point_style option} list,
  defaultStyle : point_style
} -> map -> map
```

`addPoints cfg m` adds a point-marker symbol layer to `m`.

**Example** `let val feats = List.map (fn c => {id = #name c, lonLat = (#lonDeg c, #latDeg c), style = NONE}) GeoWorld.majorCities val m = GeoMap.addPoints {id = "cities", features = feats, defaultStyle = {marker = VizLegend.MarkerCircle, radiusPt = 2.5, fill = Color.black, stroke = SOME Color.white, strokeWidthPt = 0.6}} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpoints.id"></a>`id` | `string` |  |
| <a name="fld-addpoints.features"></a>`features` | `{id : string, lonLat : real * real, style : point_style option} list` |  |
| <a name="fld-addpoints.defaultstyle"></a>`defaultStyle` | `point_style` |  |

### <a name="val-addbubbles"></a>`addBubbles`

```sml
val addBubbles : {
  id : string,
  features : {id : string, lonLat : real * real, value : real} list,
  sizeScale : VizScale.size_scale,
  domain : real * real,
  radiusRangePt : real * real,
  fill : Color.t,
  stroke : Color.t,
  strokeWidthPt : real,
  legendTitle : string option,
  legendValues : real list
} -> map -> map
```

`addBubbles cfg m` adds a graduated-symbol proportional circle layer with optional size legend.

![Graduated proportional city population bubbles (AreaLinear) with nested size legend.](../fig/GEO_MAP-val-addbubbles.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val feats = List.map (fn c => {id = #name c, lonLat = (#lonDeg c, #latDeg c), value = #populationM c}) GeoWorld.majorCities
  val m = withFontBook book
    (withTitle "Graduated Metro Population Bubbles"
      (withSize (460.0, 240.0)
        (withGraticule defaultGraticuleOptions
          (addBubbles {
            id = "pop",
            features = feats,
            sizeScale = VizScale.AreaLinear,
            domain = (0.2, 38.0),
            radiusRangePt = (2.0, 10.5),
            fill = Color.withAlpha 0.55 (Vector.sub (ColorPalette.okabeIto, 4)),
            stroke = Color.fromRgb8 (20, 45, 80),
            strokeWidthPt = 0.7,
            legendTitle = SOME "Population (M)",
            legendValues = [5.0, 15.0, 35.0]
          } (addPolygons {
            id = "continents",
            features = List.map (fn c => {id = #name c, geometry = #geometry c, style = NONE}) GeoWorld.worldContinents,
            defaultStyle = {fill = SOME (Color.fromRgb8 (235, 238, 234)), stroke = SOME (Color.fromRgb8 (145, 155, 150)), strokeWidthPt = 0.5, dash = []}
          } empty)))))
in
  toDraw m
end
```

</details>

**Example** `let val feats = List.map (fn c => {id = #name c, lonLat = (#lonDeg c, #latDeg c), value = #populationM c}) GeoWorld.majorCities val m = GeoMap.addBubbles {id = "pop", features = feats, sizeScale = VizScale.AreaLinear, domain = (1.0, 40.0), radiusRangePt = (2.0, 10.0), fill = Color.withAlpha 0.6 Color.black, stroke = Color.black, strokeWidthPt = 0.8, legendTitle = SOME "Pop (M)", legendValues = [5.0, 20.0, 40.0]} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addbubbles.id"></a>`id` | `string` |  |
| <a name="fld-addbubbles.features"></a>`features` | `{id : string, lonLat : real * real, value : real} list` |  |
| <a name="fld-addbubbles.sizescale"></a>`sizeScale` | `VizScale.size_scale` |  |
| <a name="fld-addbubbles.domain"></a>`domain` | `real * real` |  |
| <a name="fld-addbubbles.radiusrangept"></a>`radiusRangePt` | `real * real` |  |
| <a name="fld-addbubbles.fill"></a>`fill` | `Color.t` |  |
| <a name="fld-addbubbles.stroke"></a>`stroke` | `Color.t` |  |
| <a name="fld-addbubbles.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-addbubbles.legendtitle"></a>`legendTitle` | `string option` |  |
| <a name="fld-addbubbles.legendvalues"></a>`legendValues` | `real list` |  |

### <a name="val-adddotdensity"></a>`addDotDensity`

```sml
val addDotDensity : {
  id : string,
  features : {id : string, geometry : GeoGeom.t, count : int} list,
  dotRadiusPt : real,
  color : Color.t,
  seed : Word64.word
} -> map -> map
```

`addDotDensity cfg m` deterministically samples `#count` interior points per polygon using [`Random.fromSeed`](../../random/sig/RANDOM.md#val-fromseed).

![Deterministic dot-density distribution sampled inside continental polygons via Random.fromSeed.](../fig/GEO_MAP-val-adddotdensity.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val counts = [
    ("North America", 28), ("South America", 22), ("Europe", 30),
    ("Africa", 36), ("Asia", 52), ("Oceania", 14), ("Antarctica", 6)
  ]
  fun countFor nm =
    case List.find (fn (k, _) => k = nm) counts of SOME (_, n) => n | NONE => 15
  val dotFeats = List.map (fn c => {id = #name c, geometry = #geometry c, count = countFor (#name c)}) GeoWorld.worldContinents
  val m = withFontBook book
    (withTitle "Deterministic Dot-Density Map (seed = 0w42)"
      (withSize (440.0, 230.0)
        (withGraticule defaultGraticuleOptions
          (addDotDensity {
            id = "dots",
            features = dotFeats,
            dotRadiusPt = 1.3,
            color = Vector.sub (ColorPalette.okabeIto, 5),
            seed = 0w42
          } (addPolygons {
            id = "base",
            features = List.map (fn c => {id = #name c, geometry = #geometry c, style = NONE}) GeoWorld.worldContinents,
            defaultStyle = {fill = SOME (Color.fromRgb8 (240, 242, 238)), stroke = SOME (Color.fromRgb8 (150, 155, 160)), strokeWidthPt = 0.5, dash = []}
          } empty)))))
in
  toDraw m
end
```

</details>

**Example** `let val sq = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))" val m = GeoMap.addDotDensity {id = "dots", features = [{id = "p1", geometry = sq, count = 15}], dotRadiusPt = 1.2, color = Color.black, seed = 0w42} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddotdensity.id"></a>`id` | `string` |  |
| <a name="fld-adddotdensity.features"></a>`features` | `{id : string, geometry : GeoGeom.t, count : int} list` |  |
| <a name="fld-adddotdensity.dotradiuspt"></a>`dotRadiusPt` | `real` |  |
| <a name="fld-adddotdensity.color"></a>`color` | `Color.t` |  |
| <a name="fld-adddotdensity.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-addh3cells"></a>`addH3Cells`

```sml
val addH3Cells : {
  id : string,
  cells : {cell : H3.t, value : real} list,
  colorScale : VizScale.color_scale,
  domain : real * real,
  stroke : Color.t option,
  strokeWidthPt : real,
  legendTitle : string option
} -> map -> map
```

`addH3Cells cfg m` renders colored Uber H3 v4 hexagonal cells over the map.

![Uber H3 v4 resolution-1 hexagonal coverings centered on major world hubs.](../fig/GEO_MAP-val-addh3cells.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val hubs = List.take (GeoWorld.majorCities, 8)
  val pairs = List.concat (List.map (fn c =>
    let
      val center = H3.latLngToCell ({latDeg = #latDeg c, lonDeg = #lonDeg c}, 1)
      val ds = H3.gridDiskDistances (center, 1)
    in
      Vector.foldr (fn ((cell, d), acc) => {cell = cell, value = Real.fromInt (3 - d)} :: acc) [] ds
    end) hubs)
  val m = withFontBook book
    (withTitle "Uber H3 v4 Resolution-1 Hexagonal Coverings"
      (withSize (460.0, 240.0)
        (withGraticule defaultGraticuleOptions
          (addH3Cells {
            id = "h3",
            cells = pairs,
            colorScale = VizScale.Sequential ColorPalette.plasma,
            domain = (1.0, 3.0),
            stroke = SOME Color.white,
            strokeWidthPt = 0.5,
            legendTitle = SOME "Ring Score"
          } (addPolygons {
            id = "land",
            features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
            defaultStyle = {fill = SOME (Color.fromRgb8 (235, 238, 234)), stroke = SOME (Color.fromRgb8 (145, 155, 150)), strokeWidthPt = 0.45, dash = []}
          } empty)))))
in
  toDraw m
end
```

</details>

**Example** `let val cell = H3.latLngToCell ({latDeg = 48.85, lonDeg = 2.35}, 2) val m = GeoMap.addH3Cells {id = "h3", cells = [{cell = cell, value = 1.0}], colorScale = VizScale.Sequential ColorPalette.viridis, domain = (0.0, 2.0), stroke = SOME Color.white, strokeWidthPt = 0.6, legendTitle = NONE} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addh3cells.id"></a>`id` | `string` |  |
| <a name="fld-addh3cells.cells"></a>`cells` | `{cell : H3.t, value : real} list` |  |
| <a name="fld-addh3cells.colorscale"></a>`colorScale` | `VizScale.color_scale` |  |
| <a name="fld-addh3cells.domain"></a>`domain` | `real * real` |  |
| <a name="fld-addh3cells.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-addh3cells.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-addh3cells.legendtitle"></a>`legendTitle` | `string option` |  |

### <a name="val-adds2cells"></a>`addS2Cells`

```sml
val addS2Cells : {
  id : string,
  cells : {cell : S2Cell.t, value : real} list,
  colorScale : VizScale.color_scale,
  domain : real * real,
  stroke : Color.t option,
  strokeWidthPt : real,
  legendTitle : string option
} -> map -> map
```

`addS2Cells cfg m` renders colored Google S2 hierarchical cells over the map via `S^2` clipping.

![Google S2 level-1 global face cells and level-3 regional covering rendered with S^2 clipping.](../fig/GEO_MAP-val-adds2cells.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val faces = ["1", "3", "5", "7", "9", "b"]
  val lvl1 = List.concat (List.map (fn tok =>
    Vector.foldr (fn (c, acc) => c :: acc) [] (S2Cell.children (S2Cell.fromToken tok))) faces)
  val cells = List.tabulate (List.length lvl1, fn i =>
    {cell = List.nth (lvl1, i), value = Real.fromInt (i mod 6)})
  val m = withFontBook book
    (withTitle "Google S2 Level-1 Spherical Cell Hierarchy"
      (withSize (460.0, 240.0)
        (withGraticule defaultGraticuleOptions
          (addPolygons {
            id = "land",
            features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
            defaultStyle = {fill = SOME (Color.withAlpha 0.35 (Color.fromRgb8 (60, 80, 70))), stroke = SOME (Color.fromRgb8 (40, 55, 50)), strokeWidthPt = 0.5, dash = []}
          } (addS2Cells {
            id = "s2",
            cells = cells,
            colorScale = VizScale.Sequential ColorPalette.viridis,
            domain = (0.0, 5.0),
            stroke = SOME Color.white,
            strokeWidthPt = 0.7,
            legendTitle = SOME "Face Index"
          } empty)))))
in
  toDraw m
end
```

</details>

**Example** `let val cell = S2Cell.parentAt (2, S2Cell.fromLonLatDeg (0.0, 20.0)) val m = GeoMap.addS2Cells {id = "s2", cells = [{cell = cell, value = 1.0}], colorScale = VizScale.Sequential ColorPalette.plasma, domain = (0.0, 2.0), stroke = SOME Color.white, strokeWidthPt = 0.6, legendTitle = NONE} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adds2cells.id"></a>`id` | `string` |  |
| <a name="fld-adds2cells.cells"></a>`cells` | `{cell : S2Cell.t, value : real} list` |  |
| <a name="fld-adds2cells.colorscale"></a>`colorScale` | `VizScale.color_scale` |  |
| <a name="fld-adds2cells.domain"></a>`domain` | `real * real` |  |
| <a name="fld-adds2cells.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-adds2cells.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-adds2cells.legendtitle"></a>`legendTitle` | `string option` |  |

### <a name="val-addisolines"></a>`addIsolines`

```sml
val addIsolines : {
  id : string,
  lines : {id : string, geometry : GeoGeom.t, value : real, label : string option} list,
  colorScale : VizScale.color_scale,
  domain : real * real,
  widthPt : real,
  showLabels : bool
} -> map -> map
```

`addIsolines cfg m` renders value-colored isoline or elevation contour lines with optional curved labels.

**Example** `let val ln = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 40.0), GeoGeom.xy (10.0, 42.0), GeoGeom.xy (20.0, 40.0)]) val m = GeoMap.addIsolines {id = "contours", lines = [{id = "c500", geometry = ln, value = 500.0, label = SOME "500 m"}], colorScale = VizScale.Sequential ColorPalette.viridis, domain = (0.0, 1000.0), widthPt = 1.0, showLabels = true} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addisolines.id"></a>`id` | `string` |  |
| <a name="fld-addisolines.lines"></a>`lines` | `{id : string, geometry : GeoGeom.t, value : real, label : string option} list` |  |
| <a name="fld-addisolines.colorscale"></a>`colorScale` | `VizScale.color_scale` |  |
| <a name="fld-addisolines.domain"></a>`domain` | `real * real` |  |
| <a name="fld-addisolines.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-addisolines.showlabels"></a>`showLabels` | `bool` |  |

### <a name="val-addgeodesicarcs"></a>`addGeodesicArcs`

```sml
val addGeodesicArcs : {
  id : string,
  arcs : {id : string, fromLonLat : real * real, toLonLat : real * real, value : real option} list,
  colorScale : VizScale.color_scale option,
  domain : real * real,
  defaultColor : Color.t,
  widthPt : real,
  arrow : DrawArrow.spec option,
  arrowSizePt : real,
  segments : int
} -> map -> map
```

`addGeodesicArcs cfg m` renders Karney-sampled great-circle flow arcs with optional [`DrawArrow`](../../draw/str/DrawArrow.md) arrowheads.

![Karney great-circle geodesic flight arcs with DrawArrow arrowheads across the globe.](../fig/GEO_MAP-val-addgeodesicarcs.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val arcs = [
    {id = "nyc-lon", fromLonLat = (~74.0, 40.7), toLonLat = (~0.1, 51.5), value = SOME 8.5},
    {id = "par-tok", fromLonLat = (2.35, 48.86), toLonLat = (139.69, 35.69), value = SOME 6.2},
    {id = "lax-syd", fromLonLat = (~118.24, 34.05), toLonLat = (151.21, ~33.87), value = SOME 4.8},
    {id = "sao-cai", fromLonLat = (~46.63, ~23.55), toLonLat = (31.24, 30.04), value = SOME 3.4},
    {id = "bom-nbo", fromLonLat = (72.88, 19.08), toLonLat = (36.82, ~1.29), value = SOME 2.9}
  ]
  val m = withFontBook book
    (withTitle "Karney Geodesic Flow Arcs"
      (withSize (440.0, 230.0)
        (withGraticule defaultGraticuleOptions
          (addGeodesicArcs {
            id = "flows",
            arcs = arcs,
            colorScale = SOME (VizScale.Sequential ColorPalette.plasma),
            domain = (2.0, 9.0),
            defaultColor = Color.black,
            widthPt = 1.4,
            arrow = SOME (DrawArrow.parseGraphvizSpec "normal"),
            arrowSizePt = 5.5,
            segments = 28
          } (addPolygons {
            id = "land",
            features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
            defaultStyle = {fill = SOME (Color.fromRgb8 (232, 236, 230)), stroke = SOME (Color.fromRgb8 (145, 155, 150)), strokeWidthPt = 0.5, dash = []}
          } empty)))))
in
  toDraw m
end
```

</details>

**Example** `let val m = GeoMap.addGeodesicArcs {id = "flights", arcs = [{id = "nyc-lon", fromLonLat = (~74.0, 40.7), toLonLat = (~0.1, 51.5), value = SOME 1.0}], colorScale = NONE, domain = (0.0, 1.0), defaultColor = Color.black, widthPt = 1.2, arrow = SOME (DrawArrow.parseGraphvizSpec "normal"), arrowSizePt = 6.0, segments = 24} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addgeodesicarcs.id"></a>`id` | `string` |  |
| <a name="fld-addgeodesicarcs.arcs"></a>`arcs` | `{id : string, fromLonLat : real * real, toLonLat : real * real, value : real option} list` |  |
| <a name="fld-addgeodesicarcs.colorscale"></a>`colorScale` | `VizScale.color_scale option` |  |
| <a name="fld-addgeodesicarcs.domain"></a>`domain` | `real * real` |  |
| <a name="fld-addgeodesicarcs.defaultcolor"></a>`defaultColor` | `Color.t` |  |
| <a name="fld-addgeodesicarcs.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-addgeodesicarcs.arrow"></a>`arrow` | `DrawArrow.spec option` |  |
| <a name="fld-addgeodesicarcs.arrowsizept"></a>`arrowSizePt` | `real` |  |
| <a name="fld-addgeodesicarcs.segments"></a>`segments` | `int` |  |

### <a name="val-addrasteroverlay"></a>`addRasterOverlay`

```sml
val addRasterOverlay : {
  id : string,
  image : Image.t,
  bounds : GeoGeom.bbox,
  crs : Crs.t option,
  opacity : real
} -> map -> map
```

`addRasterOverlay cfg m` composites an [`Image.t`](../../image/sig/IMAGE.md#type-t) raster over `bounds` (reprojected into map CRS when needed).

![Synthetic DEM hillshade raster composited with elevation isoline contours and watershed drainage channels.](../fig/GEO_MAP-val-addrasteroverlay.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val d = GeoWorld.syntheticDem
  val w = #width d
  val h = #height d
  val elevs = #elevationsMeters d
  fun zAt (c, r) =
    let
      val cc = Int.max (0, Int.min (w - 1, c))
      val rr = Int.max (0, Int.min (h - 1, r))
    in
      Vector.sub (elevs, rr * w + cc)
    end
  val img = Image.tabulate {
    width = w, height = h, layout = Image.Rgba8,
    colorSpace = Image.SRgb, alpha = Image.Unassociated
  } (fn (x, y) =>
    let
      val r = (h - 1) - y
      val dzdx = (zAt (x + 1, r) - zAt (x - 1, r)) / 600.0
      val dzdy = (zAt (x, r + 1) - zAt (x, r - 1)) / 600.0
      val nx = ~dzdx
      val ny = ~dzdy
      val nz = 1.0
      val len = Math.sqrt (nx * nx + ny * ny + nz * nz)
      val shade = Real.max (0.15, Real.min (1.0, (0.55 * (~nx + ny) + 0.7 * nz) / len))
      val hyps = Real.max (0.0, Real.min (1.0, zAt (x, r) / 2700.0))
      val {r = cr, g = cg, b = cb, ...} = Color.toSrgb (ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis hyps)
    in
      (shade * cr, shade * cg, shade * cb, 1.0)
    end)
  val bbox = {
    minX = #lonMinDeg d, minY = #latMinDeg d,
    maxX = #lonMinDeg d + Real.fromInt (w - 1) * #dLonDeg d,
    maxY = #latMinDeg d + Real.fromInt (h - 1) * #dLatDeg d
  }
  val c1 = GeoGeom.lineString (Vector.fromList [
    GeoGeom.xy (~2.5, 47.0), GeoGeom.xy (0.5, 49.5), GeoGeom.xy (4.0, 47.0), GeoGeom.xy (0.5, 44.5), GeoGeom.xy (~2.5, 47.0)
  ])
  val c2 = GeoGeom.lineString (Vector.fromList [
    GeoGeom.xy (9.0, 43.0), GeoGeom.xy (11.5, 45.2), GeoGeom.xy (14.2, 43.2), GeoGeom.xy (11.5, 41.0), GeoGeom.xy (9.0, 43.0)
  ])
  val stream = GeoGeom.lineString (Vector.fromList [
    GeoGeom.xy (0.5, 47.0), GeoGeom.xy (3.2, 44.2), GeoGeom.xy (6.5, 41.5), GeoGeom.xy (8.5, 38.0)
  ])
  val trib = GeoGeom.lineString (Vector.fromList [
    GeoGeom.xy (11.5, 43.2), GeoGeom.xy (8.2, 42.0), GeoGeom.xy (6.5, 41.5)
  ])
  val m = withFontBook book
    (withTitle "DEM Hillshade, Elevation Contours & Watershed Channels"
      (withSize (420.0, 240.0)
        (withExtent {minX = ~10.0, minY = 35.0, maxX = 20.0, maxY = 55.0}
          (withCrs Crs.crs84
            (withGraticule defaultGraticuleOptions
              (addLines {
                id = "watershed",
                features = [
                  {id = "main", geometry = stream, style = NONE},
                  {id = "trib", geometry = trib, style = NONE}
                ],
                defaultStyle = {color = Color.fromRgb8 (45, 165, 245), widthPt = 1.6, dash = [], cap = DrawPath.CapRound, join = DrawPath.JoinRound}
              } (addIsolines {
                id = "contours",
                lines = [
                  {id = "1800m", geometry = c1, value = 1800.0, label = SOME "1800 m"},
                  {id = "1400m", geometry = c2, value = 1400.0, label = SOME "1400 m"}
                ],
                colorScale = VizScale.Sequential ColorPalette.plasma,
                domain = (0.0, 2500.0),
                widthPt = 1.0,
                showLabels = true
              } (addRasterOverlay {
                id = "hillshade", image = img, bounds = bbox, crs = SOME Crs.crs84, opacity = 0.92
              } empty))))))))
in
  toDraw m
end
```

</details>

**Example** `let val img = Image.tabulate {width = 8, height = 6, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated} (fn (x, y) => (Real.fromInt x / 8.0, Real.fromInt y / 6.0, 0.5, 1.0)) val m = GeoMap.addRasterOverlay {id = "dem", image = img, bounds = {minX = ~10.0, minY = 35.0, maxX = 20.0, maxY = 55.0}, crs = SOME Crs.crs84, opacity = 0.85} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addrasteroverlay.id"></a>`id` | `string` |  |
| <a name="fld-addrasteroverlay.image"></a>`image` | `Image.t` |  |
| <a name="fld-addrasteroverlay.bounds"></a>`bounds` | `GeoGeom.bbox` |  |
| <a name="fld-addrasteroverlay.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-addrasteroverlay.opacity"></a>`opacity` | `real` |  |

### <a name="val-addlabels"></a>`addLabels`

```sml
val addLabels : {
  id : string,
  features : {
    id : string,
    text : string,
    lonLat : real * real,
    priority : real,
    offsetPt : real,
    style : GeoLabel.label_style option
  } list,
  defaultStyle : GeoLabel.label_style option,
  annealIterations : int,
  seed : Word64.word
} -> map -> map
```

`addLabels cfg m` places collision-free point labels via [`GeoLabel.placeLabels`](../sig/GEO_LABEL.md#val-placelabels).

**Example** `let val feats = List.map (fn c => {id = #name c, text = #name c, lonLat = (#lonDeg c, #latDeg c), priority = #populationM c, offsetPt = 3.0, style = NONE}) (List.take (GeoWorld.majorCities, 5)) val m = GeoMap.addLabels {id = "city_labels", features = feats, defaultStyle = NONE, annealIterations = 120, seed = 0w7} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlabels.id"></a>`id` | `string` |  |
| <a name="fld-addlabels.features"></a>`features` | `{ id : string, text : string, lonLat : real * real, priority : real, offsetPt : real, style : GeoLabel.label_style option } list` |  |
| <a name="fld-addlabels.defaultstyle"></a>`defaultStyle` | `GeoLabel.label_style option` |  |
| <a name="fld-addlabels.annealiterations"></a>`annealIterations` | `int` |  |
| <a name="fld-addlabels.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-addpolygonlabels"></a>`addPolygonLabels`

```sml
val addPolygonLabels : {
  id : string,
  features : {
    id : string,
    text : string,
    geometry : GeoGeom.t,
    priority : real,
    style : GeoLabel.label_style option
  } list,
  tolerancePt : real,
  defaultStyle : GeoLabel.label_style option,
  annealIterations : int,
  seed : Word64.word
} -> map -> map
```

`addPolygonLabels cfg m` places collision-free interior polygon labels anchored via [`GeoLabel.screenPolygonAnchor`](../sig/GEO_LABEL.md#val-screenpolygonanchor).

**Example** `let val feats = [{id = "BRA", text = "Brazil", geometry = #geometry (valOf (GeoWorld.countryByIso "BRA")), priority = 1.0, style = NONE}] val m = GeoMap.addPolygonLabels {id = "ctry_labels", features = feats, tolerancePt = 1.0, defaultStyle = NONE, annealIterations = 80, seed = 0w9} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpolygonlabels.id"></a>`id` | `string` |  |
| <a name="fld-addpolygonlabels.features"></a>`features` | `{ id : string, text : string, geometry : GeoGeom.t, priority : real, style : GeoLabel.label_style option } list` |  |
| <a name="fld-addpolygonlabels.tolerancept"></a>`tolerancePt` | `real` |  |
| <a name="fld-addpolygonlabels.defaultstyle"></a>`defaultStyle` | `GeoLabel.label_style option` |  |
| <a name="fld-addpolygonlabels.annealiterations"></a>`annealIterations` | `int` |  |
| <a name="fld-addpolygonlabels.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-addpathlabels"></a>`addPathLabels`

```sml
val addPathLabels : {
  id : string,
  features : {
    id : string,
    text : string,
    geometry : GeoGeom.t,
    style : GeoLabel.label_style option
  } list,
  defaultStyle : GeoLabel.label_style option,
  align : FontLayout.align,
  normalOffsetPt : real,
  upright : bool
} -> map -> map
```

`addPathLabels cfg m` places curved haloed labels along projected polylines via [`GeoLabel.placeAlongPoints`](../sig/GEO_LABEL.md#val-placealongpoints).

**Example** `let val river = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (8.0, 46.0), GeoGeom.xy (7.5, 49.0), GeoGeom.xy (5.0, 52.0)]) val m = GeoMap.addPathLabels {id = "rivers", features = [{id = "rhine", text = "Rhine", geometry = river, style = NONE}], defaultStyle = NONE, align = FontLayout.AlignCenter, normalOffsetPt = 2.0, upright = true} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpathlabels.id"></a>`id` | `string` |  |
| <a name="fld-addpathlabels.features"></a>`features` | `{ id : string, text : string, geometry : GeoGeom.t, style : GeoLabel.label_style option } list` |  |
| <a name="fld-addpathlabels.defaultstyle"></a>`defaultStyle` | `GeoLabel.label_style option` |  |
| <a name="fld-addpathlabels.align"></a>`align` | `FontLayout.align` |  |
| <a name="fld-addpathlabels.normaloffsetpt"></a>`normalOffsetPt` | `real` |  |
| <a name="fld-addpathlabels.upright"></a>`upright` | `bool` |  |

## Cartographic furniture

### <a name="val-withgraticule"></a>`withGraticule`

```sml
val withGraticule : graticule_options -> map -> map
```

`withGraticule opts m` enables projected meridians, parallels, degree labels, and optional sphere border.

![Projected 30-degree meridians, parallels, minor divisions, degree labels, and sphere border on Winkel Tripel.](../fig/GEO_MAP-val-withgraticule.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val m = withFontBook book
    (withTitle "Projected Graticules & Sphere Border (Winkel Tripel)"
      (withSize (440.0, 240.0)
        (withCrs (Crs.fromProjString "+proj=wintri +datum=WGS84 +units=m +no_defs")
          (withGraticule defaultGraticuleOptions
            (addSpherePolygons {
              id = "land",
              features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}],
              defaultStyle = {fill = SOME (Color.fromRgb8 (215, 225, 212)), stroke = SOME (Color.fromRgb8 (95, 110, 95)), strokeWidthPt = 0.45, dash = []}
            } empty)))))
in
  toDraw m
end
```

</details>

**Example** `let val m = GeoMap.withGraticule GeoMap.defaultGraticuleOptions GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

### <a name="val-withtissot"></a>`withTissot`

```sml
val withTissot : tissot_options -> map -> map
```

`withTissot opts m` enables Tissot's indicatrices visualizing local projection distortion.

![Tissot's indicatrices comparing conformal Web Mercator (left) vs equal-area Equal Earth (right).](../fig/GEO_MAP-val-withtissot.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val tissotCfg : tissot_options = {
    lonStepDeg = 60.0, latStepDeg = 30.0,
    lonRangeDeg = (~120.0, 120.0), latRangeDeg = (~60.0, 60.0),
    radiusMeters = 450000.0,
    fillColor = Color.withAlpha 0.25 (Vector.sub (ColorPalette.okabeIto, 5)),
    strokeColor = Vector.sub (ColorPalette.okabeIto, 5),
    strokeWidthPt = 0.7,
    useAnalytical = true
  }
  fun mk (title, crs) =
    VizFigure.single (toPanel (
      withFontBook book
        (withSize (210.0, 155.0)
          (withTitle title
            (withCrs crs
              (withExtent {minX = ~175.0, minY = ~75.0, maxX = 175.0, maxY = 75.0}
                (withTissot tissotCfg
                  (addPolygons {
                    id = "land",
                    features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
                    defaultStyle = {fill = SOME (Color.fromRgb8 (230, 234, 228)), stroke = SOME (Color.fromRgb8 (150, 155, 150)), strokeWidthPt = 0.4, dash = []}
                  } empty))))))))
in
  VizFigure.toDraw book (VizFigure.withTitle "Tissot's Indicatrices: Conformal vs. Equal-Area"
    (VizFigure.row 10.0 [mk ("Web Mercator (Conformal)", Crs.webMercator), mk ("Equal Earth (Equal-Area)", Crs.fromEpsg 8857)]))
end
```

</details>

**Example** `let val m = GeoMap.withTissot GeoMap.defaultTissotOptions GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

### <a name="val-withscalebar"></a>`withScaleBar`

```sml
val withScaleBar : scale_bar_options -> map -> map
```

`withScaleBar opts m` enables an automatic Karney-geodesic scale bar on `m`.

![European regional map featuring an automatic Karney-geodesic metric scale bar and graticule.](../fig/GEO_MAP-val-withscalebar.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val m = withFontBook book
    (withTitle "Automatic Karney-Geodesic Scale Bar (Europe)"
      (withSize (400.0, 230.0)
        (withCrs (Crs.fromEpsg 8857)
          (withExtent {minX = ~12.0, minY = 35.0, maxX = 32.0, maxY = 62.0}
            (withScaleBar defaultScaleBarOptions
              (withGraticule defaultGraticuleOptions
                (addPolygons {
                  id = "eu",
                  features = List.map (fn c => {id = #iso3 c, geometry = #geometry c, style = NONE})
                    (List.filter (fn c => #continent c = "Europe") GeoWorld.worldCountries),
                  defaultStyle = {fill = SOME (Color.fromRgb8 (205, 222, 208)), stroke = SOME (Color.fromRgb8 (70, 90, 75)), strokeWidthPt = 0.6, dash = []}
                } empty)))))))
in
  toDraw m
end
```

</details>

**Example** `let val m = GeoMap.withScaleBar GeoMap.defaultScaleBarOptions (GeoMap.withExtent {minX = ~5.0, minY = 42.0, maxX = 10.0, maxY = 52.0} (GeoMap.withCrs Crs.webMercator GeoMap.empty)) in #widthPt (GeoMap.toDraw m) > 0.0 end`

### <a name="val-withnortharrow"></a>`withNorthArrow`

```sml
val withNorthArrow : north_arrow_options -> map -> map
```

`withNorthArrow opts m` enables a convergence-aware north arrow or compass rose on `m`.

![Arctic Polar Stereographic (EPSG:3413) map showing meridian-convergence-rotated CompassRose.](../fig/GEO_MAP-val-withnortharrow.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val m = withFontBook book
    (withTitle "Meridian-Convergence Compass Rose (EPSG:3413)"
      (withSize (340.0, 240.0)
        (withCrs (Crs.fromEpsg 3413)
          (withExtent {minX = ~30.0, minY = 55.0, maxX = 60.0, maxY = 85.0}
            (withNorthArrow {
              style = CompassRose,
              position = LegendTopRight,
              sizePt = 18.0,
              anchorLonLat = SOME (30.0, 72.0),
              fontSizePt = 8.0
            } (withGraticule defaultGraticuleOptions
              (addSpherePolygons {
                id = "land",
                features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}],
                defaultStyle = {fill = SOME (Color.fromRgb8 (210, 224, 215)), stroke = SOME (Color.fromRgb8 (70, 90, 80)), strokeWidthPt = 0.5, dash = []}
              } empty)))))))
in
  toDraw m
end
```

</details>

**Example** `let val m = GeoMap.withNorthArrow GeoMap.defaultNorthArrowOptions (GeoMap.withCrs (Crs.fromEpsg 3413) GeoMap.empty) in #widthPt (GeoMap.toDraw m) > 0.0 end`

### <a name="val-withinsetlocator"></a>`withInsetLocator`

```sml
val withInsetLocator : {
  overlay : map,
  rectFrac : Geom2d.box,
  borderColor : Color.t option,
  borderWidthPt : real
} -> map -> map
```

`withInsetLocator cfg m` embeds a framed inset locator `overlay` map inside normalized `rectFrac` of the viewport.

![Western Mediterranean regional map with framed global Orthographic inset locator.](../fig/GEO_MAP-val-withinsetlocator.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val insetMap = withFontBook book
    (withGlobeRotation {lon0Deg = 5.0, lat0Deg = 40.0, rollDeg = 0.0}
      (withCrs (Crs.fromProjString "+proj=ortho +datum=WGS84 +units=m +no_defs")
        (withBackground (SOME (Color.fromRgb8 (235, 244, 252)))
          (addSpherePolygons {
            id = "w",
            features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}],
            defaultStyle = {fill = SOME (Color.fromRgb8 (145, 175, 150)), stroke = SOME (Color.fromRgb8 (60, 80, 65)), strokeWidthPt = 0.35, dash = []}
          } empty))))
  val m = withFontBook book
    (withTitle "Regional Map with Orthographic Inset Locator"
      (withSize (420.0, 240.0)
        (withCrs (Crs.fromEpsg 8857)
          (withExtent {minX = ~12.0, minY = 34.0, maxX = 20.0, maxY = 52.0}
            (withInsetLocator {
              overlay = insetMap,
              rectFrac = {minX = 0.72, minY = 0.62, maxX = 0.98, maxY = 0.96},
              borderColor = SOME (Color.fromRgb8 (60, 70, 80)),
              borderWidthPt = 0.9
            } (withGraticule defaultGraticuleOptions
              (addPolygons {
                id = "eu",
                features = List.map (fn c => {id = #iso3 c, geometry = #geometry c, style = NONE}) GeoWorld.worldCountries,
                defaultStyle = {fill = SOME (Color.fromRgb8 (220, 228, 218)), stroke = SOME (Color.fromRgb8 (90, 100, 95)), strokeWidthPt = 0.55, dash = []}
              } empty)))))))
in
  toDraw m
end
```

</details>

**Example** `let val insetM = GeoMap.addSpherePolygons {id = "w", features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}], defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.4, dash = []}} GeoMap.empty val m = GeoMap.withInsetLocator {overlay = insetM, rectFrac = {minX = 0.72, minY = 0.68, maxX = 0.98, maxY = 0.96}, borderColor = SOME Color.black, borderWidthPt = 0.8} GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withinsetlocator.overlay"></a>`overlay` | `map` |  |
| <a name="fld-withinsetlocator.rectfrac"></a>`rectFrac` | `Geom2d.box` |  |
| <a name="fld-withinsetlocator.bordercolor"></a>`borderColor` | `Color.t option` |  |
| <a name="fld-withinsetlocator.borderwidthpt"></a>`borderWidthPt` | `real` |  |

## Compilation, interaction, and export bridges

### <a name="val-compile"></a>`compile`

```sml
val compile : map -> compiled_map
```

`compile m` compiles `m` into a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene), coordinate transforms, and R-tree spatial picking index.

**Example** `let val cm = GeoMap.compile GeoMap.empty val p = valOf (GeoMap.lonLatToScreen cm (0.0, 0.0)) val (lo, la) = valOf (GeoMap.screenToLonLat cm p) in Real.abs lo < 1.0e~9 andalso Real.abs la < 1.0e~9 end`

### <a name="val-scene"></a>`scene`

```sml
val scene : compiled_map -> Draw.scene
```

`scene cm` returns the compiled [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) of `cm`.

### <a name="val-viewport"></a>`viewport`

```sml
val viewport : compiled_map -> Geom2d.box
```

`viewport cm` returns the screen-space map viewport rectangle in points.

### <a name="val-screentolonlat"></a>`screenToLonLat`

```sml
val screenToLonLat : compiled_map -> Geom2d.point -> (real * real) option
```

`screenToLonLat cm pt` inverts a 2D screen point `pt` to WGS 84 `(lonDeg, latDeg)`, or `NONE` outside domain.

**Example** `let val ortho = Crs.fromProjString "+proj=ortho +lat_0=0 +lon_0=0 +datum=WGS84 +units=m +no_defs" val cm = GeoMap.compile (GeoMap.withCrs ortho GeoMap.empty) in not (isSome (GeoMap.screenToLonLat cm (Geom2d.pt (~1000.0, ~1000.0)))) end`

### <a name="val-lonlattoscreen"></a>`lonLatToScreen`

```sml
val lonLatToScreen : compiled_map -> real * real -> Geom2d.point option
```

`lonLatToScreen cm (lonDeg, latDeg)` projects `(lonDeg, latDeg)` to screen coordinates, or `NONE` if clipped.

**Example** `let val cm = GeoMap.compile GeoMap.empty val p = valOf (GeoMap.lonLatToScreen cm (12.5, 41.9)) val (lo, la) = valOf (GeoMap.screenToLonLat cm p) in Real.abs (lo - 12.5) < 1.0e~9 andalso Real.abs (la - 41.9) < 1.0e~9 end`

### <a name="val-hittestmap"></a>`hitTestMap`

```sml
val hitTestMap : compiled_map -> Geom2d.point -> hit_result list
```

`hitTestMap cm pt` returns features hit at `pt` in topmost-first order with point distances.

**Example** `let val sq = Wkt.fromString "POLYGON ((-10 -10, 10 -10, 10 10, -10 10, -10 -10))" val cm = GeoMap.compile (GeoMap.addPolygons {id = "p", features = [{id = "center", geometry = sq, style = NONE}], defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}} GeoMap.empty) val pt = valOf (GeoMap.lonLatToScreen cm (0.0, 0.0)) in case GeoMap.hitTestMap cm pt of {layerId = "p", featureId = "center", ...} :: _ => true | _ => false end`

### <a name="val-regionquery"></a>`regionQuery`

```sml
val regionQuery : compiled_map -> Geom2d.box -> region_hit list
```

`regionQuery cm box` returns all features whose screen bounding boxes intersect `box` via [`Geom2dSpatial.rtree`](../../geom2d/sig/GEOM2D_SPATIAL.md#type-rtree).

**Example** `let val sq = Wkt.fromString "POLYGON ((-10 -10, 10 -10, 10 10, -10 10, -10 -10))" val cm = GeoMap.compile (GeoMap.addPolygons {id = "p", features = [{id = "center", geometry = sq, style = NONE}], defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}} GeoMap.empty) in List.length (GeoMap.regionQuery cm (GeoMap.viewport cm)) >= 1 end`

### <a name="val-featuresnapshots"></a>`featureSnapshots`

```sml
val featureSnapshots : compiled_map -> {
  layerId : string,
  featureId : string,
  bbox : Geom2d.box,
  hash : Word64.word
} list
```

`featureSnapshots cm` returns per-feature screen boxes and content hashes for dirty-rect diffing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-featuresnapshots.layerid"></a>`layerId` | `string` |  |
| <a name="fld-featuresnapshots.featureid"></a>`featureId` | `string` |  |
| <a name="fld-featuresnapshots.bbox"></a>`bbox` | `Geom2d.box` |  |
| <a name="fld-featuresnapshots.hash"></a>`hash` | `Word64.word` |  |

### <a name="val-mapviewmeta"></a>`mapViewMeta`

```sml
val mapViewMeta : compiled_map -> {
  widthPt : real,
  heightPt : real,
  viewHash : Word64.word
}
```

`mapViewMeta cm` returns the compiled projection/layout signature hash and scene dimensions for [`GeoAnim.mapDiff`](../sig/GEO_ANIM.md#val-mapdiff).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mapviewmeta.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-mapviewmeta.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-mapviewmeta.viewhash"></a>`viewHash` | `Word64.word` |  |

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : map -> Draw.scene
```

`toDraw m` compiles `m` and returns its [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

**Example** `let val sc = GeoMap.toDraw GeoMap.empty in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end`

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : {widthPx : int, heightPx : int} -> map -> Image.t
```

`toImage {widthPx, heightPx} m` compiles `m` and rasterizes it via [`DrawRaster`](../../draw/str/DrawRaster.md) into an exact-size [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `widthPx <= 0` or `heightPx <= 0`.

**Example** `let val img = GeoMap.toImage {widthPx = 64, heightPx = 48} GeoMap.empty in Image.width img = 64 andalso Image.height img = 48 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimage.widthpx"></a>`widthPx` | `int` |  |
| <a name="fld-toimage.heightpx"></a>`heightPx` | `int` |  |

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : map -> VizFigure.panel
```

`toPanel m` wraps `m` as a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) composable beside `Plot` and `GraphViz` panels.

**Example** `let val fig = VizFigure.single (GeoMap.toPanel GeoMap.empty) val comp = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels comp) = 1 end`

### <a name="val-extractpanels"></a>`extractPanels`

```sml
val extractPanels : VizFigure.compiled -> compiled_map list
```

`extractPanels comp` extracts all [`GeoMap`](../str/GeoMap.md) [`compiled_map`](#type-compiled_map) values from a compiled [`VizFigure`](../../viz/str/VizFigure.md).

## See also

[`GEO_WORLD`](../sig/GEO_WORLD.md), [`GEO_LABEL`](../sig/GEO_LABEL.md), [`GEO_MAP_STAT`](../sig/GEO_MAP_STAT.md), [`GEO_ANIM`](../sig/GEO_ANIM.md), `VIZ_FIGURE`

---

<sub>Generated by runedoc from lib/gis/viz/geo\_map\_sig.sml; do not edit.</sub>
