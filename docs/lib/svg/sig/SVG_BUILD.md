# signature SVG_BUILD

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 82 of 82 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_build\_sig.sml](../../../../lib/svg/svg_build_sig.sml) |

## Synopsis

```sml
signature SVG_BUILD
structure SvgBuild :> SVG_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgBuild`](../str/SvgBuild.md) |  | [lib/svg/svg\_build.sml](../../../../lib/svg/svg_build.sml) |

Ergonomic plotting and diagram builder DSL for constructing typed [`Svg`](../str/Svg.md)
documents with composable attribute modifiers and a collision-free `<defs>`
ID registry.

Modifiers have type `mod_fn = Svg.common -> Svg.common` and are applied
left-to-right so later modifiers override earlier ones predictably, while
transform modifiers ([`translate`](#val-translate), [`scale`](#val-scale), [`rotate`](#val-rotate), [`rotateAround`](#val-rotatearound),
[`matrix`](#val-matrix), [`transform`](#val-transform)) compose in order and [`cls`](#val-cls) appends distinct class
names. Paint-server, clipping, masking, filter, and marker reference helpers
accept either bare IDs (`"grad-1"`) or `url(...)` references.

## Contents

[Composable element modifiers](#composable-element-modifiers) &middot;
[Document, container, shape, text, and paint-server constructors](#document-container-shape-text-and-paint-server-constructors) &middot;
[Pure collision-free \<defs\> ID registry](#pure-collision-free-defs-id-registry)

## Interface

<pre>
signature SVG_BUILD =
sig
  type <a href="#type-mod_fn">mod_fn</a> = Svg.common -&gt; Svg.common
  val <a href="#val-id">id</a> : string -&gt; mod_fn
  val <a href="#val-cls">cls</a> : string -&gt; mod_fn
  val <a href="#val-classes">classes</a> : string list -&gt; mod_fn
  val <a href="#val-fill">fill</a> : SvgStyle.paint -&gt; mod_fn
  val <a href="#val-fillcolor">fillColor</a> : Color.t -&gt; mod_fn
  val <a href="#val-fillhex">fillHex</a> : string -&gt; mod_fn
  val <a href="#val-fillref">fillRef</a> : string -&gt; mod_fn
  val <a href="#val-nofill">noFill</a> : mod_fn
  val <a href="#val-fillopacity">fillOpacity</a> : real -&gt; mod_fn
  val <a href="#val-fillrule">fillRule</a> : SvgStyle.fill_rule -&gt; mod_fn
  val <a href="#val-stroke">stroke</a> : SvgStyle.paint -&gt; mod_fn
  val <a href="#val-strokecolor">strokeColor</a> : Color.t -&gt; mod_fn
  val <a href="#val-strokehex">strokeHex</a> : string -&gt; mod_fn
  val <a href="#val-strokewidth">strokeWidth</a> : real -&gt; mod_fn
  val <a href="#val-strokeopacity">strokeOpacity</a> : real -&gt; mod_fn
  val <a href="#val-linecap">linecap</a> : SvgStyle.linecap -&gt; mod_fn
  val <a href="#val-linejoin">linejoin</a> : SvgStyle.linejoin -&gt; mod_fn
  val <a href="#val-dash">dash</a> : real list -&gt; mod_fn
  val <a href="#val-dashoffset">dashOffset</a> : real -&gt; mod_fn
  val <a href="#val-opacity">opacity</a> : real -&gt; mod_fn
  val <a href="#val-paintorder">paintOrder</a> : SvgStyle.paint_step list -&gt; mod_fn
  val <a href="#val-nonscalingstroke">nonScalingStroke</a> : mod_fn
  val <a href="#val-translate">translate</a> : real * real -&gt; mod_fn
  val <a href="#val-scale">scale</a> : real * real -&gt; mod_fn
  val <a href="#val-rotate">rotate</a> : real -&gt; mod_fn
  val <a href="#val-rotatearound">rotateAround</a> : real * real * real -&gt; mod_fn
  val <a href="#val-matrix">matrix</a> : Geom2d.matrix -&gt; mod_fn
  val <a href="#val-transform">transform</a> : SvgTransform.t -&gt; mod_fn
  val <a href="#val-markerstart">markerStart</a> : string -&gt; mod_fn
  val <a href="#val-markermid">markerMid</a> : string -&gt; mod_fn
  val <a href="#val-markerend">markerEnd</a> : string -&gt; mod_fn
  val <a href="#val-clippath">clipPath</a> : string -&gt; mod_fn
  val <a href="#val-mask">mask</a> : string -&gt; mod_fn
  val <a href="#val-filter">filter</a> : string -&gt; mod_fn
  val <a href="#val-fontfamily">fontFamily</a> : string -&gt; mod_fn
  val <a href="#val-fontsize">fontSize</a> : real -&gt; mod_fn
  val <a href="#val-fontweight">fontWeight</a> : string -&gt; mod_fn
  val <a href="#val-anchorstart">anchorStart</a> : mod_fn
  val <a href="#val-anchormiddle">anchorMiddle</a> : mod_fn
  val <a href="#val-anchorend">anchorEnd</a> : mod_fn
  val <a href="#val-baselinemiddle">baselineMiddle</a> : mod_fn
  val <a href="#val-baselinecentral">baselineCentral</a> : mod_fn
  val <a href="#val-baselinehanging">baselineHanging</a> : mod_fn
  val <a href="#val-arialabel">ariaLabel</a> : string -&gt; mod_fn
  val <a href="#val-role">role</a> : string -&gt; mod_fn
  val <a href="#val-data">data</a> : string * string -&gt; mod_fn
  val <a href="#val-rawattr">rawAttr</a> : string * string -&gt; mod_fn
  val <a href="#val-doc">doc</a> : {<a href="#fld-doc.width">width</a> : real, <a href="#fld-doc.height">height</a> : real} -&gt; Svg.node list -&gt; Svg.document
  val <a href="#val-docviewbox">docViewBox</a> :
    {<a href="#fld-docviewbox.width">width</a> : real option, <a href="#fld-docviewbox.height">height</a> : real option, <a href="#fld-docviewbox.viewbox">viewBox</a> : Svg.view_box} -&gt;
    Svg.node list -&gt; Svg.document
  val <a href="#val-g">g</a> : mod_fn list -&gt; Svg.node list -&gt; Svg.node
  val <a href="#val-defs">defs</a> : Svg.node list -&gt; Svg.node
  val <a href="#val-symbol">symbol</a> : mod_fn list -&gt; Svg.view_box -&gt; Svg.node list -&gt; Svg.node
  val <a href="#val-use">use</a> : mod_fn list -&gt; {<a href="#fld-use.href">href</a> : string, <a href="#fld-use.x">x</a> : real, <a href="#fld-use.y">y</a> : real} -&gt; Svg.node
  val <a href="#val-anchor">anchor</a> : mod_fn list -&gt; string -&gt; Svg.node list -&gt; Svg.node
  val <a href="#val-rect">rect</a> : mod_fn list -&gt; {<a href="#fld-rect.x">x</a> : real, <a href="#fld-rect.y">y</a> : real, <a href="#fld-rect.width">width</a> : real, <a href="#fld-rect.height">height</a> : real} -&gt; Svg.node
  val <a href="#val-roundedrect">roundedRect</a> : mod_fn list -&gt; {<a href="#fld-roundedrect.x">x</a> : real, <a href="#fld-roundedrect.y">y</a> : real, <a href="#fld-roundedrect.width">width</a> : real, <a href="#fld-roundedrect.height">height</a> : real, <a href="#fld-roundedrect.rx">rx</a> : real, <a href="#fld-roundedrect.ry">ry</a> : real} -&gt; Svg.node
  val <a href="#val-circle">circle</a> : mod_fn list -&gt; {<a href="#fld-circle.cx">cx</a> : real, <a href="#fld-circle.cy">cy</a> : real, <a href="#fld-circle.r">r</a> : real} -&gt; Svg.node
  val <a href="#val-ellipse">ellipse</a> : mod_fn list -&gt; {<a href="#fld-ellipse.cx">cx</a> : real, <a href="#fld-ellipse.cy">cy</a> : real, <a href="#fld-ellipse.rx">rx</a> : real, <a href="#fld-ellipse.ry">ry</a> : real} -&gt; Svg.node
  val <a href="#val-line">line</a> : mod_fn list -&gt; {<a href="#fld-line.x1">x1</a> : real, <a href="#fld-line.y1">y1</a> : real, <a href="#fld-line.x2">x2</a> : real, <a href="#fld-line.y2">y2</a> : real} -&gt; Svg.node
  val <a href="#val-polyline">polyline</a> : mod_fn list -&gt; Geom2d.point list -&gt; Svg.node
  val <a href="#val-polygon">polygon</a> : mod_fn list -&gt; Geom2d.point list -&gt; Svg.node
  val <a href="#val-path">path</a> : mod_fn list -&gt; SvgPath.t -&gt; Svg.node
  val <a href="#val-text">text</a> : mod_fn list -&gt; {<a href="#fld-text.x">x</a> : real, <a href="#fld-text.y">y</a> : real} -&gt; string -&gt; Svg.node
  val <a href="#val-textspans">textSpans</a> : mod_fn list -&gt; {<a href="#fld-textspans.x">x</a> : real, <a href="#fld-textspans.y">y</a> : real} -&gt; Svg.text_child list -&gt; Svg.node
  val <a href="#val-tspan">tspan</a> : mod_fn list -&gt; string -&gt; Svg.text_child
  val <a href="#val-title">title</a> : string -&gt; Svg.node
  val <a href="#val-desc">desc</a> : string -&gt; Svg.node
  val <a href="#val-stylesheet">styleSheet</a> : string -&gt; Svg.node
  val <a href="#val-lineargradient">linearGradient</a> :
    {<a href="#fld-lineargradient.id">id</a> : string, <a href="#fld-lineargradient.x1">x1</a> : real, <a href="#fld-lineargradient.y1">y1</a> : real, <a href="#fld-lineargradient.x2">x2</a> : real, <a href="#fld-lineargradient.y2">y2</a> : real,
     <a href="#fld-lineargradient.stops">stops</a> : (real * Color.t) list} -&gt; Svg.node
  val <a href="#val-radialgradient">radialGradient</a> :
    {<a href="#fld-radialgradient.id">id</a> : string, <a href="#fld-radialgradient.cx">cx</a> : real, <a href="#fld-radialgradient.cy">cy</a> : real, <a href="#fld-radialgradient.r">r</a> : real,
     <a href="#fld-radialgradient.stops">stops</a> : (real * Color.t) list} -&gt; Svg.node
  val <a href="#val-arrowmarker">arrowMarker</a> :
    {<a href="#fld-arrowmarker.id">id</a> : string, <a href="#fld-arrowmarker.size">size</a> : real, <a href="#fld-arrowmarker.paint">paint</a> : SvgStyle.paint, <a href="#fld-arrowmarker.bidirectional">bidirectional</a> : bool} -&gt; Svg.node
  val <a href="#val-cliprect">clipRect</a> : {<a href="#fld-cliprect.id">id</a> : string, <a href="#fld-cliprect.x">x</a> : real, <a href="#fld-cliprect.y">y</a> : real, <a href="#fld-cliprect.width">width</a> : real, <a href="#fld-cliprect.height">height</a> : real} -&gt; Svg.node
  val <a href="#val-dropshadowfilter">dropShadowFilter</a> :
    {<a href="#fld-dropshadowfilter.id">id</a> : string, <a href="#fld-dropshadowfilter.dx">dx</a> : real, <a href="#fld-dropshadowfilter.dy">dy</a> : real, <a href="#fld-dropshadowfilter.stddeviation">stdDeviation</a> : real,
     <a href="#fld-dropshadowfilter.color">color</a> : Color.t} -&gt; Svg.node
  type <a href="#type-defs_builder">defs_builder</a>
  val <a href="#val-emptydefs">emptyDefs</a> : defs_builder
  val <a href="#val-adddef">addDef</a> : string -&gt; (string -&gt; Svg.node) -&gt; defs_builder -&gt; string * defs_builder
  val <a href="#val-addcliprect">addClipRect</a> :
    {<a href="#fld-addcliprect.x">x</a> : real, <a href="#fld-addcliprect.y">y</a> : real, <a href="#fld-addcliprect.width">width</a> : real, <a href="#fld-addcliprect.height">height</a> : real} -&gt;
    defs_builder -&gt; string * defs_builder
  val <a href="#val-addlineargradient">addLinearGradient</a> :
    {<a href="#fld-addlineargradient.x1">x1</a> : real, <a href="#fld-addlineargradient.y1">y1</a> : real, <a href="#fld-addlineargradient.x2">x2</a> : real, <a href="#fld-addlineargradient.y2">y2</a> : real, <a href="#fld-addlineargradient.stops">stops</a> : (real * Color.t) list} -&gt;
    defs_builder -&gt; SvgStyle.paint * defs_builder
  val <a href="#val-addarrowmarker">addArrowMarker</a> :
    {<a href="#fld-addarrowmarker.size">size</a> : real, <a href="#fld-addarrowmarker.paint">paint</a> : SvgStyle.paint, <a href="#fld-addarrowmarker.bidirectional">bidirectional</a> : bool} -&gt;
    defs_builder -&gt; string * defs_builder
  val <a href="#val-defsnodes">defsNodes</a> : defs_builder -&gt; Svg.node list
  val <a href="#val-builddoc">buildDoc</a> :
    {<a href="#fld-builddoc.width">width</a> : real option, <a href="#fld-builddoc.height">height</a> : real option, <a href="#fld-builddoc.viewbox">viewBox</a> : Svg.view_box} -&gt;
    defs_builder -&gt; Svg.node list -&gt; Svg.document
end
</pre>

## Composable element modifiers

### <a name="type-mod_fn"></a>`mod_fn`

```sml
type mod_fn = Svg.common -> Svg.common
```

A pure modifier transforming an element's [`Svg.common`](../sig/SVG.md#type-common) attributes.

### <a name="val-id"></a>`id`

```sml
val id : string -> mod_fn
```

`id s c` sets the [`id`](#val-id) attribute of `c` to `s`.

**Example** `#id (id "box1" Svg.emptyCommon) = SOME "box1"`

### <a name="val-cls"></a>`cls`

```sml
val cls : string -> mod_fn
```

`cls name c` appends CSS class `name` to `c` if non-empty and not already present.

**Example** `#classes (cls "dot" (cls "dot" Svg.emptyCommon)) = ["dot"]`

### <a name="val-classes"></a>`classes`

```sml
val classes : string list -> mod_fn
```

`classes names c` appends each class name in `names` to `c` left-to-right without duplicates.

**Example** `#classes (classes ["a", "b", "a"] Svg.emptyCommon) = ["a", "b"]`

### <a name="val-fill"></a>`fill`

```sml
val fill : SvgStyle.paint -> mod_fn
```

`fill p c` sets the [`fill`](#val-fill) paint of `c` to `p`.

**Example** `case #fill (#style (fill SvgStyle.PaintCurrentColor Svg.emptyCommon)) of SOME SvgStyle.PaintCurrentColor => true | _ => false`

### <a name="val-fillcolor"></a>`fillColor`

```sml
val fillColor : Color.t -> mod_fn
```

`fillColor col c` sets the [`fill`](#val-fill) paint of `c` to solid color `col`.

**Example** `case #fill (#style (fillColor Color.black Svg.emptyCommon)) of SOME (SvgStyle.PaintColor _) => true | _ => false`

### <a name="val-fillhex"></a>`fillHex`

```sml
val fillHex : string -> mod_fn
```

`fillHex s c` parses CSS color string `s` via [`Color.parse`](../../color/sig/COLOR.md#val-parse) and sets it as the [`fill`](#val-fill) of `c`.

**Raises** [`Svg.SvgError`](../sig/SVG.md#exn-svgerror) with code `"SVG-INVALID-COLOR"` if `s` is not a valid color.

**Example** `case #fill (#style (fillHex "#336699" Svg.emptyCommon)) of SOME (SvgStyle.PaintColor col) => Color.toHex col = "#336699" | _ => false`

### <a name="val-fillref"></a>`fillRef`

```sml
val fillRef : string -> mod_fn
```

`fillRef idStr c` sets the [`fill`](#val-fill) paint of `c` to `url(#idStr)` paint server reference.

**Example** `case #fill (#style (fillRef "grad1" Svg.emptyCommon)) of SOME (SvgStyle.PaintServer {iri = "#grad1", fallback = NONE}) => true | _ => false`

### <a name="val-nofill"></a>`noFill`

```sml
val noFill : mod_fn
```

`noFill c` sets the [`fill`](#val-fill) paint of `c` to `none`.

**Example** `case #fill (#style (noFill Svg.emptyCommon)) of SOME SvgStyle.PaintNone => true | _ => false`

### <a name="val-fillopacity"></a>`fillOpacity`

```sml
val fillOpacity : real -> mod_fn
```

`fillOpacity a c` sets `fill-opacity` of `c` to `a`.

**Example** `case #fillOpacity (#style (fillOpacity 0.5 Svg.emptyCommon)) of SOME v => Real.== (v, 0.5) | NONE => false`

### <a name="val-fillrule"></a>`fillRule`

```sml
val fillRule : SvgStyle.fill_rule -> mod_fn
```

`fillRule r c` sets `fill-rule` of `c` to `r`.

**Example** `#fillRule (#style (fillRule SvgStyle.EvenOdd Svg.emptyCommon)) = SOME SvgStyle.EvenOdd`

### <a name="val-stroke"></a>`stroke`

```sml
val stroke : SvgStyle.paint -> mod_fn
```

`stroke p c` sets the [`stroke`](#val-stroke) paint of `c` to `p`.

**Example** `case #stroke (#style (stroke SvgStyle.PaintNone Svg.emptyCommon)) of SOME SvgStyle.PaintNone => true | _ => false`

### <a name="val-strokecolor"></a>`strokeColor`

```sml
val strokeColor : Color.t -> mod_fn
```

`strokeColor col c` sets the [`stroke`](#val-stroke) paint of `c` to solid color `col`.

**Example** `case #stroke (#style (strokeColor Color.white Svg.emptyCommon)) of SOME (SvgStyle.PaintColor _) => true | _ => false`

### <a name="val-strokehex"></a>`strokeHex`

```sml
val strokeHex : string -> mod_fn
```

`strokeHex s c` parses CSS color string `s` via [`Color.parse`](../../color/sig/COLOR.md#val-parse) and sets it as the [`stroke`](#val-stroke) of `c`.

**Raises** [`Svg.SvgError`](../sig/SVG.md#exn-svgerror) with code `"SVG-INVALID-COLOR"` if `s` is not a valid color.

**Example** `case #stroke (#style (strokeHex "#ff0000" Svg.emptyCommon)) of SOME (SvgStyle.PaintColor col) => Color.toHex col = "#ff0000" | _ => false`

### <a name="val-strokewidth"></a>`strokeWidth`

```sml
val strokeWidth : real -> mod_fn
```

`strokeWidth w c` sets `stroke-width` of `c` to `w` user units.

**Example** `Option.isSome (#strokeWidth (#style (strokeWidth 2.5 Svg.emptyCommon)))`

### <a name="val-strokeopacity"></a>`strokeOpacity`

```sml
val strokeOpacity : real -> mod_fn
```

`strokeOpacity a c` sets `stroke-opacity` of `c` to `a`.

**Example** `case #strokeOpacity (#style (strokeOpacity 0.75 Svg.emptyCommon)) of SOME v => Real.== (v, 0.75) | NONE => false`

### <a name="val-linecap"></a>`linecap`

```sml
val linecap : SvgStyle.linecap -> mod_fn
```

`linecap lc c` sets `stroke-linecap` of `c` to `lc`.

**Example** `#strokeLinecap (#style (linecap SvgStyle.RoundCap Svg.emptyCommon)) = SOME SvgStyle.RoundCap`

### <a name="val-linejoin"></a>`linejoin`

```sml
val linejoin : SvgStyle.linejoin -> mod_fn
```

`linejoin lj c` sets `stroke-linejoin` of `c` to `lj`.

**Example** `#strokeLinejoin (#style (linejoin SvgStyle.RoundJoin Svg.emptyCommon)) = SOME SvgStyle.RoundJoin`

### <a name="val-dash"></a>`dash`

```sml
val dash : real list -> mod_fn
```

`dash lengths c` sets `stroke-dasharray` of `c` to `lengths` in user units.

**Example** `Option.map List.length (#strokeDasharray (#style (dash [4.0, 2.0] Svg.emptyCommon))) = SOME 2`

### <a name="val-dashoffset"></a>`dashOffset`

```sml
val dashOffset : real -> mod_fn
```

`dashOffset off c` sets `stroke-dashoffset` of `c` to `off` user units.

**Example** `Option.isSome (#strokeDashoffset (#style (dashOffset 1.5 Svg.emptyCommon)))`

### <a name="val-opacity"></a>`opacity`

```sml
val opacity : real -> mod_fn
```

`opacity a c` sets [`opacity`](#val-opacity) of `c` to `a`.

**Example** `case #opacity (#style (opacity 0.4 Svg.emptyCommon)) of SOME v => Real.== (v, 0.4) | NONE => false`

### <a name="val-paintorder"></a>`paintOrder`

```sml
val paintOrder : SvgStyle.paint_step list -> mod_fn
```

`paintOrder steps c` sets SVG 2 `paint-order` of `c` to `steps`.

**Example** `#paintOrder (#style (paintOrder [SvgStyle.StepStroke, SvgStyle.StepFill] Svg.emptyCommon)) = SOME [SvgStyle.StepStroke, SvgStyle.StepFill]`

### <a name="val-nonscalingstroke"></a>`nonScalingStroke`

```sml
val nonScalingStroke : mod_fn
```

`nonScalingStroke c` sets `vector-effect` of `c` to `non-scaling-stroke`.

**Example** `#vectorEffect (#style (nonScalingStroke Svg.emptyCommon)) = SOME SvgStyle.NonScalingStroke`

### <a name="val-translate"></a>`translate`

```sml
val translate : real * real -> mod_fn
```

`translate (dx, dy) c` appends `translate(dx dy)` to `#transform c`.

**Example** `List.length (#transform (translate (5.0, 10.0) Svg.emptyCommon)) = 1`

### <a name="val-scale"></a>`scale`

```sml
val scale : real * real -> mod_fn
```

`scale (sx, sy) c` appends `scale(sx sy)` to `#transform c`.

**Example** `List.length (#transform (scale (2.0, 3.0) Svg.emptyCommon)) = 1`

### <a name="val-rotate"></a>`rotate`

```sml
val rotate : real -> mod_fn
```

`rotate deg c` appends `rotate(deg)` around the origin to `#transform c`.

**Example** `List.length (#transform (rotate 45.0 Svg.emptyCommon)) = 1`

### <a name="val-rotatearound"></a>`rotateAround`

```sml
val rotateAround : real * real * real -> mod_fn
```

`rotateAround (deg, cx, cy) c` appends `rotate(deg cx cy)` around `(cx, cy)` to `#transform c`.

**Example** `List.length (#transform (rotateAround (90.0, 10.0, 20.0) Svg.emptyCommon)) = 1`

### <a name="val-matrix"></a>`matrix`

```sml
val matrix : Geom2d.matrix -> mod_fn
```

`matrix m c` appends explicit 2D affine matrix `m` to `#transform c`.

**Example** `List.length (#transform (matrix Geom2d.identity Svg.emptyCommon)) = 1`

### <a name="val-transform"></a>`transform`

```sml
val transform : SvgTransform.t -> mod_fn
```

`transform ts c` appends transform list `ts` to `#transform c`.

**Example** `List.length (#transform (transform (SvgTransform.parse "translate(1 2) scale(3)") Svg.emptyCommon)) = 2`

### <a name="val-markerstart"></a>`markerStart`

```sml
val markerStart : string -> mod_fn
```

`markerStart idStr c` sets `marker-start` of `c`, normalizing bare IDs to `"url(#id)"`.

**Example** `#markerStart (#style (markerStart "arrow" Svg.emptyCommon)) = SOME "url(#arrow)"`

### <a name="val-markermid"></a>`markerMid`

```sml
val markerMid : string -> mod_fn
```

`markerMid idStr c` sets `marker-mid` of `c`, normalizing bare IDs to `"url(#id)"`.

**Example** `#markerMid (#style (markerMid "dot" Svg.emptyCommon)) = SOME "url(#dot)"`

### <a name="val-markerend"></a>`markerEnd`

```sml
val markerEnd : string -> mod_fn
```

`markerEnd idStr c` sets `marker-end` of `c`, normalizing bare IDs to `"url(#id)"`.

**Example** `#markerEnd (#style (markerEnd "url(#arrow)" Svg.emptyCommon)) = SOME "url(#arrow)"`

### <a name="val-clippath"></a>`clipPath`

```sml
val clipPath : string -> mod_fn
```

`clipPath idStr c` sets `clip-path` of `c`, normalizing bare IDs to `"url(#id)"`.

**Example** `#clipPath (#style (clipPath "clip-1" Svg.emptyCommon)) = SOME "url(#clip-1)"`

### <a name="val-mask"></a>`mask`

```sml
val mask : string -> mod_fn
```

`mask idStr c` sets [`mask`](#val-mask) of `c`, normalizing bare IDs to `"url(#id)"`.

**Example** `#mask (#style (mask "m1" Svg.emptyCommon)) = SOME "url(#m1)"`

### <a name="val-filter"></a>`filter`

```sml
val filter : string -> mod_fn
```

`filter idStr c` sets [`filter`](#val-filter) of `c`, normalizing bare IDs to `"url(#id)"`.

**Example** `#filter (#style (filter "shadow" Svg.emptyCommon)) = SOME "url(#shadow)"`

### <a name="val-fontfamily"></a>`fontFamily`

```sml
val fontFamily : string -> mod_fn
```

`fontFamily fam c` sets `font-family` of `c` to `fam`.

**Example** `#fontFamily (#style (fontFamily "sans-serif" Svg.emptyCommon)) = SOME "sans-serif"`

### <a name="val-fontsize"></a>`fontSize`

```sml
val fontSize : real -> mod_fn
```

`fontSize px c` sets `font-size` of `c` to `px` pixels.

**Example** `Option.isSome (#fontSize (#style (fontSize 14.0 Svg.emptyCommon)))`

### <a name="val-fontweight"></a>`fontWeight`

```sml
val fontWeight : string -> mod_fn
```

`fontWeight w c` sets `font-weight` of `c` to `w`.

**Example** `#fontWeight (#style (fontWeight "bold" Svg.emptyCommon)) = SOME "bold"`

### <a name="val-anchorstart"></a>`anchorStart`

```sml
val anchorStart : mod_fn
```

`anchorStart c` sets `text-anchor` of `c` to `start`.

**Example** `#textAnchor (#style (anchorStart Svg.emptyCommon)) = SOME SvgStyle.AnchorStart`

### <a name="val-anchormiddle"></a>`anchorMiddle`

```sml
val anchorMiddle : mod_fn
```

`anchorMiddle c` sets `text-anchor` of `c` to `middle`.

**Example** `#textAnchor (#style (anchorMiddle Svg.emptyCommon)) = SOME SvgStyle.AnchorMiddle`

### <a name="val-anchorend"></a>`anchorEnd`

```sml
val anchorEnd : mod_fn
```

`anchorEnd c` sets `text-anchor` of `c` to `end`.

**Example** `#textAnchor (#style (anchorEnd Svg.emptyCommon)) = SOME SvgStyle.AnchorEnd`

### <a name="val-baselinemiddle"></a>`baselineMiddle`

```sml
val baselineMiddle : mod_fn
```

`baselineMiddle c` sets `dominant-baseline` of `c` to `middle`.

**Example** `#dominantBaseline (#style (baselineMiddle Svg.emptyCommon)) = SOME SvgStyle.BaselineMiddle`

### <a name="val-baselinecentral"></a>`baselineCentral`

```sml
val baselineCentral : mod_fn
```

`baselineCentral c` sets `dominant-baseline` of `c` to `central`.

**Example** `#dominantBaseline (#style (baselineCentral Svg.emptyCommon)) = SOME SvgStyle.BaselineCentral`

### <a name="val-baselinehanging"></a>`baselineHanging`

```sml
val baselineHanging : mod_fn
```

`baselineHanging c` sets `dominant-baseline` of `c` to `hanging`.

**Example** `#dominantBaseline (#style (baselineHanging Svg.emptyCommon)) = SOME SvgStyle.BaselineHanging`

### <a name="val-arialabel"></a>`ariaLabel`

```sml
val ariaLabel : string -> mod_fn
```

`ariaLabel label c` sets `aria-label` of `c` to `label`.

**Example** `#ariaLabel (ariaLabel "Sales chart" Svg.emptyCommon) = SOME "Sales chart"`

### <a name="val-role"></a>`role`

```sml
val role : string -> mod_fn
```

`role r c` sets the ARIA [`role`](#val-role) attribute of `c` to `r`.

**Example** `#role (role "img" Svg.emptyCommon) = SOME "img"`

### <a name="val-data"></a>`data`

```sml
val data : string * string -> mod_fn
```

`data (k, v) c` sets a `data-*` attribute `(k, v)` on `c`, replacing any prior value for `k`.

**Example** `#dataAttrs (data ("series", "A") Svg.emptyCommon) = [("series", "A")]`

### <a name="val-rawattr"></a>`rawAttr`

```sml
val rawAttr : string * string -> mod_fn
```

`rawAttr (k, v) c` attaches an unnamespaced XML attribute `(k, v)` to `#extraAttrs c`.

**Example** `List.length (#extraAttrs (rawAttr ("shape-rendering", "crispEdges") Svg.emptyCommon)) = 1`

## Document, container, shape, text, and paint-server constructors

### <a name="val-doc"></a>`doc`

```sml
val doc : {width : real, height : real} -> Svg.node list -> Svg.document
```

`doc {width, height} nodes` constructs an SVG 2 document sized `width` by `height` with matching `viewBox` starting at `(0, 0)`.

**Example** `List.length (#children (#root (doc {width = 100.0, height = 50.0} [rect [fillHex "#000"] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}]))) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doc.width"></a>`width` | `real` |  |
| <a name="fld-doc.height"></a>`height` | `real` |  |

### <a name="val-docviewbox"></a>`docViewBox`

```sml
val docViewBox :
  {width : real option, height : real option, viewBox : Svg.view_box} ->
  Svg.node list -> Svg.document
```

`docViewBox {width, height, viewBox} nodes` constructs an SVG 2 document with explicit `viewBox` and optional `width` and `height`.

**Example** `Option.isSome (#viewBox (#root (docViewBox {width = NONE, height = NONE, viewBox = {minX = 0.0, minY = 0.0, width = 200.0, height = 100.0}} [])))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docviewbox.width"></a>`width` | `real option` |  |
| <a name="fld-docviewbox.height"></a>`height` | `real option` |  |
| <a name="fld-docviewbox.viewbox"></a>`viewBox` | `Svg.view_box` |  |

### <a name="val-g"></a>`g`

```sml
val g : mod_fn list -> Svg.node list -> Svg.node
```

`g mods nodes` constructs a `<g>` group element with modifiers `mods` and child elements `nodes`.

**Example** `case g [id "layer1"] [] of Svg.Group {common, ...} => #id common = SOME "layer1" | _ => false`

### <a name="val-defs"></a>`defs`

```sml
val defs : Svg.node list -> Svg.node
```

`defs nodes` constructs a `<defs>` container holding reusable definitions `nodes`.

**Example** `case defs [] of Svg.Defs _ => true | _ => false`

### <a name="val-symbol"></a>`symbol`

```sml
val symbol : mod_fn list -> Svg.view_box -> Svg.node list -> Svg.node
```

`symbol mods vb nodes` constructs a `<symbol>` with modifiers `mods`, `viewBox` `vb`, and children `nodes`.

**Example** `case symbol [id "icon"] {minX = 0.0, minY = 0.0, width = 16.0, height = 16.0} [] of Svg.Symbol {common, ...} => #id common = SOME "icon" | _ => false`

### <a name="val-use"></a>`use`

```sml
val use : mod_fn list -> {href : string, x : real, y : real} -> Svg.node
```

`use mods {href, x, y}` constructs a `<use>` instance at `(x, y)` referencing `href`.

**Example** `case use [] {href = "#icon", x = 10.0, y = 20.0} of Svg.Use {href = "#icon", ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-use.href"></a>`href` | `string` |  |
| <a name="fld-use.x"></a>`x` | `real` |  |
| <a name="fld-use.y"></a>`y` | `real` |  |

### <a name="val-anchor"></a>`anchor`

```sml
val anchor : mod_fn list -> string -> Svg.node list -> Svg.node
```

`anchor mods href nodes` constructs an `<a>` hyperlink element targeting `href` around `nodes`.

**Example** `case anchor [] "https://example.org" [] of Svg.Anchor {href = SOME "https://example.org", ...} => true | _ => false`

### <a name="val-rect"></a>`rect`

```sml
val rect : mod_fn list -> {x : real, y : real, width : real, height : real} -> Svg.node
```

`rect mods {x, y, width, height}` constructs a sharp `<rect>` shape with modifiers `mods`.

**Example** `case rect [fillColor Color.black] {x = 1.0, y = 2.0, width = 10.0, height = 5.0} of Svg.Shape {shape = Svg.Rect _, ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rect.x"></a>`x` | `real` |  |
| <a name="fld-rect.y"></a>`y` | `real` |  |
| <a name="fld-rect.width"></a>`width` | `real` |  |
| <a name="fld-rect.height"></a>`height` | `real` |  |

### <a name="val-roundedrect"></a>`roundedRect`

```sml
val roundedRect : mod_fn list -> {x : real, y : real, width : real, height : real, rx : real, ry : real} -> Svg.node
```

`roundedRect mods {x, y, width, height, rx, ry}` constructs a rounded `<rect>` shape with corner radii `(rx, ry)`.

**Example** `case roundedRect [] {x = 0.0, y = 0.0, width = 20.0, height = 10.0, rx = 3.0, ry = 3.0} of Svg.Shape {shape = Svg.Rect {rx = SOME _, ry = SOME _, ...}, ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roundedrect.x"></a>`x` | `real` |  |
| <a name="fld-roundedrect.y"></a>`y` | `real` |  |
| <a name="fld-roundedrect.width"></a>`width` | `real` |  |
| <a name="fld-roundedrect.height"></a>`height` | `real` |  |
| <a name="fld-roundedrect.rx"></a>`rx` | `real` |  |
| <a name="fld-roundedrect.ry"></a>`ry` | `real` |  |

### <a name="val-circle"></a>`circle`

```sml
val circle : mod_fn list -> {cx : real, cy : real, r : real} -> Svg.node
```

`circle mods {cx, cy, r}` constructs a `<circle>` centered at `(cx, cy)` with radius `r`.

**Example** `case circle [] {cx = 5.0, cy = 6.0, r = 3.0} of Svg.Shape {shape = Svg.Circle _, ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-circle.cx"></a>`cx` | `real` |  |
| <a name="fld-circle.cy"></a>`cy` | `real` |  |
| <a name="fld-circle.r"></a>`r` | `real` |  |

### <a name="val-ellipse"></a>`ellipse`

```sml
val ellipse : mod_fn list -> {cx : real, cy : real, rx : real, ry : real} -> Svg.node
```

`ellipse mods {cx, cy, rx, ry}` constructs an `<ellipse>` centered at `(cx, cy)` with radii `(rx, ry)`.

**Example** `case ellipse [] {cx = 5.0, cy = 6.0, rx = 4.0, ry = 2.0} of Svg.Shape {shape = Svg.Ellipse _, ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipse.cx"></a>`cx` | `real` |  |
| <a name="fld-ellipse.cy"></a>`cy` | `real` |  |
| <a name="fld-ellipse.rx"></a>`rx` | `real` |  |
| <a name="fld-ellipse.ry"></a>`ry` | `real` |  |

### <a name="val-line"></a>`line`

```sml
val line : mod_fn list -> {x1 : real, y1 : real, x2 : real, y2 : real} -> Svg.node
```

`line mods {x1, y1, x2, y2}` constructs a `<line>` segment from `(x1, y1)` to `(x2, y2)`.

**Example** `case line [strokeColor Color.black] {x1 = 0.0, y1 = 0.0, x2 = 10.0, y2 = 10.0} of Svg.Shape {shape = Svg.Line _, ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line.x1"></a>`x1` | `real` |  |
| <a name="fld-line.y1"></a>`y1` | `real` |  |
| <a name="fld-line.x2"></a>`x2` | `real` |  |
| <a name="fld-line.y2"></a>`y2` | `real` |  |

### <a name="val-polyline"></a>`polyline`

```sml
val polyline : mod_fn list -> Geom2d.point list -> Svg.node
```

`polyline mods pts` constructs an open `<polyline>` through vertices `pts`.

**Example** `case polyline [noFill] [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 5.0)] of Svg.Shape {shape = Svg.Polyline _, ...} => true | _ => false`

### <a name="val-polygon"></a>`polygon`

```sml
val polygon : mod_fn list -> Geom2d.point list -> Svg.node
```

`polygon mods pts` constructs a closed `<polygon>` through vertices `pts`.

**Example** `case polygon [] [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0), Geom2d.pt (5.0, 8.0)] of Svg.Shape {shape = Svg.Polygon _, ...} => true | _ => false`

### <a name="val-path"></a>`path`

```sml
val path : mod_fn list -> SvgPath.t -> Svg.node
```

`path mods d` constructs a `<path>` element from command list `d`.

**Example** `case path [] (SvgPath.parse "M 0 0 L 10 10") of Svg.Shape {shape = Svg.Path _, ...} => true | _ => false`

### <a name="val-text"></a>`text`

```sml
val text : mod_fn list -> {x : real, y : real} -> string -> Svg.node
```

`text mods {x, y} s` constructs a `<text>` element at `(x, y)` containing plain text `s`.

**Example** `case text [anchorMiddle] {x = 50.0, y = 20.0} "Title" of Svg.Text {children = [Svg.TextChars "Title"], ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text.x"></a>`x` | `real` |  |
| <a name="fld-text.y"></a>`y` | `real` |  |

### <a name="val-textspans"></a>`textSpans`

```sml
val textSpans : mod_fn list -> {x : real, y : real} -> Svg.text_child list -> Svg.node
```

`textSpans mods {x, y} spans` constructs a `<text>` element at `(x, y)` with structured `text_child` spans.

**Example** `case textSpans [] {x = 0.0, y = 10.0} [tspan [fontWeight "bold"] "A", tspan [] "B"] of Svg.Text {children, ...} => List.length children = 2 | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-textspans.x"></a>`x` | `real` |  |
| <a name="fld-textspans.y"></a>`y` | `real` |  |

### <a name="val-tspan"></a>`tspan`

```sml
val tspan : mod_fn list -> string -> Svg.text_child
```

`tspan mods s` constructs a `<tspan>` text child with modifiers `mods` and text `s`.

**Example** `case tspan [fillHex "#333"] "hi" of Svg.TSpan {children = [Svg.TextChars "hi"], ...} => true | _ => false`

### <a name="val-title"></a>`title`

```sml
val title : string -> Svg.node
```

`title s` constructs an accessible `<title>` element with text `s`.

**Example** `case title "Chart" of Svg.Title {text = "Chart", ...} => true | _ => false`

### <a name="val-desc"></a>`desc`

```sml
val desc : string -> Svg.node
```

`desc s` constructs an accessible `<desc>` element with text `s`.

**Example** `case desc "Monthly totals" of Svg.Desc {text = "Monthly totals", ...} => true | _ => false`

### <a name="val-stylesheet"></a>`styleSheet`

```sml
val styleSheet : string -> Svg.node
```

`styleSheet css` constructs a `<style>` element with parsed CSS rules from `css`.

**Example** `case styleSheet "rect { fill: red; }" of Svg.StyleSheet {sheet, ...} => List.length sheet = 1 | _ => false`

### <a name="val-lineargradient"></a>`linearGradient`

```sml
val linearGradient :
  {id : string, x1 : real, y1 : real, x2 : real, y2 : real,
   stops : (real * Color.t) list} -> Svg.node
```

`linearGradient {id, x1, y1, x2, y2, stops}` constructs a `<linearGradient>` with color stops `(offset, color)`.

**Example** `case linearGradient {id = "g1", x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0, stops = [(0.0, Color.black), (1.0, Color.white)]} of Svg.LinearGradient {stops, ...} => List.length stops = 2 | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lineargradient.id"></a>`id` | `string` |  |
| <a name="fld-lineargradient.x1"></a>`x1` | `real` |  |
| <a name="fld-lineargradient.y1"></a>`y1` | `real` |  |
| <a name="fld-lineargradient.x2"></a>`x2` | `real` |  |
| <a name="fld-lineargradient.y2"></a>`y2` | `real` |  |
| <a name="fld-lineargradient.stops"></a>`stops` | `(real * Color.t) list` |  |

### <a name="val-radialgradient"></a>`radialGradient`

```sml
val radialGradient :
  {id : string, cx : real, cy : real, r : real,
   stops : (real * Color.t) list} -> Svg.node
```

`radialGradient {id, cx, cy, r, stops}` constructs a `<radialGradient>` with color stops `(offset, color)`.

**Example** `case radialGradient {id = "rg1", cx = 0.5, cy = 0.5, r = 0.5, stops = [(0.0, Color.white), (1.0, Color.black)]} of Svg.RadialGradient {stops, ...} => List.length stops = 2 | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radialgradient.id"></a>`id` | `string` |  |
| <a name="fld-radialgradient.cx"></a>`cx` | `real` |  |
| <a name="fld-radialgradient.cy"></a>`cy` | `real` |  |
| <a name="fld-radialgradient.r"></a>`r` | `real` |  |
| <a name="fld-radialgradient.stops"></a>`stops` | `(real * Color.t) list` |  |

### <a name="val-arrowmarker"></a>`arrowMarker`

```sml
val arrowMarker :
  {id : string, size : real, paint : SvgStyle.paint, bidirectional : bool} -> Svg.node
```

`arrowMarker {id, size, paint, bidirectional}` constructs a triangular right-pointing arrowhead `<marker>`.

Uses `OrientAutoStartReverse` when `bidirectional` is `true` and
`OrientAuto` otherwise, with `refX` and `refY` centered on the `size` by
`size` marker box.

**Example** `case arrowMarker {id = "arr", size = 10.0, paint = SvgStyle.PaintColor Color.black, bidirectional = true} of Svg.Marker {orient = SOME Svg.OrientAutoStartReverse, ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arrowmarker.id"></a>`id` | `string` |  |
| <a name="fld-arrowmarker.size"></a>`size` | `real` |  |
| <a name="fld-arrowmarker.paint"></a>`paint` | `SvgStyle.paint` |  |
| <a name="fld-arrowmarker.bidirectional"></a>`bidirectional` | `bool` |  |

### <a name="val-cliprect"></a>`clipRect`

```sml
val clipRect : {id : string, x : real, y : real, width : real, height : real} -> Svg.node
```

`clipRect {id, x, y, width, height}` constructs a `<clipPath>` containing a single clipping `<rect>`.

**Example** `case clipRect {id = "c1", x = 0.0, y = 0.0, width = 100.0, height = 50.0} of Svg.ClipPath {children = [_], ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cliprect.id"></a>`id` | `string` |  |
| <a name="fld-cliprect.x"></a>`x` | `real` |  |
| <a name="fld-cliprect.y"></a>`y` | `real` |  |
| <a name="fld-cliprect.width"></a>`width` | `real` |  |
| <a name="fld-cliprect.height"></a>`height` | `real` |  |

### <a name="val-dropshadowfilter"></a>`dropShadowFilter`

```sml
val dropShadowFilter :
  {id : string, dx : real, dy : real, stdDeviation : real,
   color : Color.t} -> Svg.node
```

`dropShadowFilter {id, dx, dy, stdDeviation, color}` constructs a `<filter>` with an SVG 2 `<feDropShadow>` primitive.

**Example** `case dropShadowFilter {id = "sh", dx = 2.0, dy = 2.0, stdDeviation = 3.0, color = Color.black} of Svg.Filter {primitives = [Svg.FeDropShadow _], ...} => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dropshadowfilter.id"></a>`id` | `string` |  |
| <a name="fld-dropshadowfilter.dx"></a>`dx` | `real` |  |
| <a name="fld-dropshadowfilter.dy"></a>`dy` | `real` |  |
| <a name="fld-dropshadowfilter.stddeviation"></a>`stdDeviation` | `real` |  |
| <a name="fld-dropshadowfilter.color"></a>`color` | `Color.t` |  |

## Pure collision-free \<defs\> ID registry

### <a name="type-defs_builder"></a>`defs_builder`

```sml
type defs_builder
```

Immutable builder accumulating reusable `<defs>` entries with deterministic collision-free XML `NCName` IDs.

### <a name="val-emptydefs"></a>`emptyDefs`

```sml
val emptyDefs : defs_builder
```

An empty [`defs_builder`](#type-defs_builder) containing no definitions.

**Example** `List.null (defsNodes emptyDefs)`

### <a name="val-adddef"></a>`addDef`

```sml
val addDef : string -> (string -> Svg.node) -> defs_builder -> string * defs_builder
```

`addDef prefix mk b` mints a fresh collision-free `NCName` ID starting with `prefix`, builds `mk id`, and appends it to `b`.

**Example** `let val (id1, b1) = addDef "clip" (fn i => clipRect {id = i, x = 0.0, y = 0.0, width = 10.0, height = 10.0}) emptyDefs val (id2, _) = addDef "clip" (fn i => clipRect {id = i, x = 0.0, y = 0.0, width = 5.0, height = 5.0}) b1 in id1 = "clip-1" andalso id2 = "clip-2" end`

### <a name="val-addcliprect"></a>`addClipRect`

```sml
val addClipRect :
  {x : real, y : real, width : real, height : real} ->
  defs_builder -> string * defs_builder
```

`addClipRect {x, y, width, height} b` registers a rectangular `<clipPath>` in `b` and returns its minted ID.

**Example** `let val (cid, b1) = addClipRect {x = 0.0, y = 0.0, width = 50.0, height = 50.0} emptyDefs in cid = "clip-1" andalso List.length (defsNodes b1) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcliprect.x"></a>`x` | `real` |  |
| <a name="fld-addcliprect.y"></a>`y` | `real` |  |
| <a name="fld-addcliprect.width"></a>`width` | `real` |  |
| <a name="fld-addcliprect.height"></a>`height` | `real` |  |

### <a name="val-addlineargradient"></a>`addLinearGradient`

```sml
val addLinearGradient :
  {x1 : real, y1 : real, x2 : real, y2 : real, stops : (real * Color.t) list} ->
  defs_builder -> SvgStyle.paint * defs_builder
```

`addLinearGradient {x1, y1, x2, y2, stops} b` registers a `<linearGradient>` in `b` and returns its `PaintServer` paint reference.

**Example** `let val (p, b1) = addLinearGradient {x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0, stops = [(0.0, Color.black), (1.0, Color.white)]} emptyDefs in (case p of SvgStyle.PaintServer {iri = "#grad-1", fallback = NONE} => true | _ => false) andalso List.length (defsNodes b1) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlineargradient.x1"></a>`x1` | `real` |  |
| <a name="fld-addlineargradient.y1"></a>`y1` | `real` |  |
| <a name="fld-addlineargradient.x2"></a>`x2` | `real` |  |
| <a name="fld-addlineargradient.y2"></a>`y2` | `real` |  |
| <a name="fld-addlineargradient.stops"></a>`stops` | `(real * Color.t) list` |  |

### <a name="val-addarrowmarker"></a>`addArrowMarker`

```sml
val addArrowMarker :
  {size : real, paint : SvgStyle.paint, bidirectional : bool} ->
  defs_builder -> string * defs_builder
```

`addArrowMarker {size, paint, bidirectional} b` registers an arrowhead `<marker>` in `b` and returns its minted ID.

**Example** `let val (mid, b1) = addArrowMarker {size = 8.0, paint = SvgStyle.PaintColor Color.black, bidirectional = false} emptyDefs in mid = "arrow-1" andalso List.length (defsNodes b1) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addarrowmarker.size"></a>`size` | `real` |  |
| <a name="fld-addarrowmarker.paint"></a>`paint` | `SvgStyle.paint` |  |
| <a name="fld-addarrowmarker.bidirectional"></a>`bidirectional` | `bool` |  |

### <a name="val-defsnodes"></a>`defsNodes`

```sml
val defsNodes : defs_builder -> Svg.node list
```

`defsNodes b` returns all registered `<defs>` child nodes in registration order.

**Example** `List.length (defsNodes (#2 (addClipRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0} emptyDefs))) = 1`

### <a name="val-builddoc"></a>`buildDoc`

```sml
val buildDoc :
  {width : real option, height : real option, viewBox : Svg.view_box} ->
  defs_builder -> Svg.node list -> Svg.document
```

`buildDoc spec b nodes` builds an SVG 2 document with `spec`, prepending `<defs>` before `nodes` whenever `b` is non-empty.

**Example** `let val (_, b1) = addClipRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0} emptyDefs val d = buildDoc {width = SOME 100.0, height = SOME 100.0, viewBox = {minX = 0.0, minY = 0.0, width = 100.0, height = 100.0}} b1 [circle [] {cx = 50.0, cy = 50.0, r = 10.0}] in List.length (#children (#root d)) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-builddoc.width"></a>`width` | `real option` |  |
| <a name="fld-builddoc.height"></a>`height` | `real option` |  |
| <a name="fld-builddoc.viewbox"></a>`viewBox` | `Svg.view_box` |  |

---

<sub>Generated by runedoc from lib/svg/svg\_build\_sig.sml; do not edit.</sub>
