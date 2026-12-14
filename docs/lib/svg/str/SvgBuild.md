# structure SvgBuild

[SVG](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **SvgBuild**

|  |  |
| --- | --- |
| Signature | [`SVG_BUILD`](../sig/SVG_BUILD.md) |
| Status | required |
| Members | 82 |
| Tests | not listed |
| Source | [lib/svg/svg\_build.sml](../../../../lib/svg/svg_build.sml) |

## Synopsis

```sml
structure SvgBuild :> SVG_BUILD
```

## Members

What each means is on [`SVG_BUILD`](../sig/SVG_BUILD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`defs_builder`](../sig/SVG_BUILD.md#type-defs_builder) | *a type of its own* |
| type | [`mod_fn`](../sig/SVG_BUILD.md#type-mod_fn) | `{ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list} -> {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}` |
| val | [`addArrowMarker`](../sig/SVG_BUILD.md#val-addarrowmarker) | `{bidirectional : bool, paint : SvgStyle.paint, size : real} -> defs_builder -> string * defs_builder` |
| val | [`addClipRect`](../sig/SVG_BUILD.md#val-addcliprect) | `{height : real, width : real, x : real, y : real} -> defs_builder -> string * defs_builder` |
| val | [`addDef`](../sig/SVG_BUILD.md#val-adddef) | `string -> (string -> Svg.node) -> defs_builder -> string * defs_builder` |
| val | [`addLinearGradient`](../sig/SVG_BUILD.md#val-addlineargradient) | `{stops : (real * Color.t) list, x1 : real, x2 : real, y1 : real, y2 : real} -> defs_builder -> SvgStyle.paint * defs_builder` |
| val | [`anchor`](../sig/SVG_BUILD.md#val-anchor) | `mod_fn list -> string -> Svg.node list -> Svg.node` |
| val | [`anchorEnd`](../sig/SVG_BUILD.md#val-anchorend) | `mod_fn` |
| val | [`anchorMiddle`](../sig/SVG_BUILD.md#val-anchormiddle) | `mod_fn` |
| val | [`anchorStart`](../sig/SVG_BUILD.md#val-anchorstart) | `mod_fn` |
| val | [`ariaLabel`](../sig/SVG_BUILD.md#val-arialabel) | `string -> mod_fn` |
| val | [`arrowMarker`](../sig/SVG_BUILD.md#val-arrowmarker) | `{bidirectional : bool, id : string, paint : SvgStyle.paint, size : real} -> Svg.node` |
| val | [`baselineCentral`](../sig/SVG_BUILD.md#val-baselinecentral) | `mod_fn` |
| val | [`baselineHanging`](../sig/SVG_BUILD.md#val-baselinehanging) | `mod_fn` |
| val | [`baselineMiddle`](../sig/SVG_BUILD.md#val-baselinemiddle) | `mod_fn` |
| val | [`buildDoc`](../sig/SVG_BUILD.md#val-builddoc) | `{height : real option, viewBox : {height : real, minX : real, minY : real, width : real}, width : real option} -> defs_builder -> Svg.node list -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |
| val | [`circle`](../sig/SVG_BUILD.md#val-circle) | `mod_fn list -> {cx : real, cy : real, r : real} -> Svg.node` |
| val | [`classes`](../sig/SVG_BUILD.md#val-classes) | `string list -> mod_fn` |
| val | [`clipPath`](../sig/SVG_BUILD.md#val-clippath) | `string -> mod_fn` |
| val | [`clipRect`](../sig/SVG_BUILD.md#val-cliprect) | `{height : real, id : string, width : real, x : real, y : real} -> Svg.node` |
| val | [`cls`](../sig/SVG_BUILD.md#val-cls) | `string -> mod_fn` |
| val | [`dash`](../sig/SVG_BUILD.md#val-dash) | `real list -> mod_fn` |
| val | [`dashOffset`](../sig/SVG_BUILD.md#val-dashoffset) | `real -> mod_fn` |
| val | [`data`](../sig/SVG_BUILD.md#val-data) | `string * string -> mod_fn` |
| val | [`defs`](../sig/SVG_BUILD.md#val-defs) | `Svg.node list -> Svg.node` |
| val | [`defsNodes`](../sig/SVG_BUILD.md#val-defsnodes) | `defs_builder -> Svg.node list` |
| val | [`desc`](../sig/SVG_BUILD.md#val-desc) | `string -> Svg.node` |
| val | [`doc`](../sig/SVG_BUILD.md#val-doc) | `{height : real, width : real} -> Svg.node list -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |
| val | [`docViewBox`](../sig/SVG_BUILD.md#val-docviewbox) | `{height : real option, viewBox : {height : real, minX : real, minY : real, width : real}, width : real option} -> Svg.node list -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |
| val | [`dropShadowFilter`](../sig/SVG_BUILD.md#val-dropshadowfilter) | `{color : Color.t, dx : real, dy : real, id : string, stdDeviation : real} -> Svg.node` |
| val | [`ellipse`](../sig/SVG_BUILD.md#val-ellipse) | `mod_fn list -> {cx : real, cy : real, rx : real, ry : real} -> Svg.node` |
| val | [`emptyDefs`](../sig/SVG_BUILD.md#val-emptydefs) | `defs_builder` |
| val | [`fill`](../sig/SVG_BUILD.md#val-fill) | `SvgStyle.paint -> mod_fn` |
| val | [`fillColor`](../sig/SVG_BUILD.md#val-fillcolor) | `Color.t -> mod_fn` |
| val | [`fillHex`](../sig/SVG_BUILD.md#val-fillhex) | `string -> mod_fn` |
| val | [`fillOpacity`](../sig/SVG_BUILD.md#val-fillopacity) | `real -> mod_fn` |
| val | [`fillRef`](../sig/SVG_BUILD.md#val-fillref) | `string -> mod_fn` |
| val | [`fillRule`](../sig/SVG_BUILD.md#val-fillrule) | `SvgStyle.fill_rule -> mod_fn` |
| val | [`filter`](../sig/SVG_BUILD.md#val-filter) | `string -> mod_fn` |
| val | [`fontFamily`](../sig/SVG_BUILD.md#val-fontfamily) | `string -> mod_fn` |
| val | [`fontSize`](../sig/SVG_BUILD.md#val-fontsize) | `real -> mod_fn` |
| val | [`fontWeight`](../sig/SVG_BUILD.md#val-fontweight) | `string -> mod_fn` |
| val | [`g`](../sig/SVG_BUILD.md#val-g) | `mod_fn list -> Svg.node list -> Svg.node` |
| val | [`id`](../sig/SVG_BUILD.md#val-id) | `string -> mod_fn` |
| val | [`line`](../sig/SVG_BUILD.md#val-line) | `mod_fn list -> {x1 : real, x2 : real, y1 : real, y2 : real} -> Svg.node` |
| val | [`linearGradient`](../sig/SVG_BUILD.md#val-lineargradient) | `{id : string, stops : (real * Color.t) list, x1 : real, x2 : real, y1 : real, y2 : real} -> Svg.node` |
| val | [`linecap`](../sig/SVG_BUILD.md#val-linecap) | `SvgStyle.linecap -> mod_fn` |
| val | [`linejoin`](../sig/SVG_BUILD.md#val-linejoin) | `SvgStyle.linejoin -> mod_fn` |
| val | [`markerEnd`](../sig/SVG_BUILD.md#val-markerend) | `string -> mod_fn` |
| val | [`markerMid`](../sig/SVG_BUILD.md#val-markermid) | `string -> mod_fn` |
| val | [`markerStart`](../sig/SVG_BUILD.md#val-markerstart) | `string -> mod_fn` |
| val | [`mask`](../sig/SVG_BUILD.md#val-mask) | `string -> mod_fn` |
| val | [`matrix`](../sig/SVG_BUILD.md#val-matrix) | `{a : real, b : real, c : real, d : real, e : real, f : real} -> mod_fn` |
| val | [`noFill`](../sig/SVG_BUILD.md#val-nofill) | `mod_fn` |
| val | [`nonScalingStroke`](../sig/SVG_BUILD.md#val-nonscalingstroke) | `mod_fn` |
| val | [`opacity`](../sig/SVG_BUILD.md#val-opacity) | `real -> mod_fn` |
| val | [`paintOrder`](../sig/SVG_BUILD.md#val-paintorder) | `SvgStyle.paint_step list -> mod_fn` |
| val | [`path`](../sig/SVG_BUILD.md#val-path) | `mod_fn list -> SvgPath.cmd list -> Svg.node` |
| val | [`polygon`](../sig/SVG_BUILD.md#val-polygon) | `mod_fn list -> {x : real, y : real} list -> Svg.node` |
| val | [`polyline`](../sig/SVG_BUILD.md#val-polyline) | `mod_fn list -> {x : real, y : real} list -> Svg.node` |
| val | [`radialGradient`](../sig/SVG_BUILD.md#val-radialgradient) | `{cx : real, cy : real, id : string, r : real, stops : (real * Color.t) list} -> Svg.node` |
| val | [`rawAttr`](../sig/SVG_BUILD.md#val-rawattr) | `string * string -> mod_fn` |
| val | [`rect`](../sig/SVG_BUILD.md#val-rect) | `mod_fn list -> {height : real, width : real, x : real, y : real} -> Svg.node` |
| val | [`role`](../sig/SVG_BUILD.md#val-role) | `string -> mod_fn` |
| val | [`rotate`](../sig/SVG_BUILD.md#val-rotate) | `real -> mod_fn` |
| val | [`rotateAround`](../sig/SVG_BUILD.md#val-rotatearound) | `real * real * real -> mod_fn` |
| val | [`roundedRect`](../sig/SVG_BUILD.md#val-roundedrect) | `mod_fn list -> {height : real, rx : real, ry : real, width : real, x : real, y : real} -> Svg.node` |
| val | [`scale`](../sig/SVG_BUILD.md#val-scale) | `real * real -> mod_fn` |
| val | [`stroke`](../sig/SVG_BUILD.md#val-stroke) | `SvgStyle.paint -> mod_fn` |
| val | [`strokeColor`](../sig/SVG_BUILD.md#val-strokecolor) | `Color.t -> mod_fn` |
| val | [`strokeHex`](../sig/SVG_BUILD.md#val-strokehex) | `string -> mod_fn` |
| val | [`strokeOpacity`](../sig/SVG_BUILD.md#val-strokeopacity) | `real -> mod_fn` |
| val | [`strokeWidth`](../sig/SVG_BUILD.md#val-strokewidth) | `real -> mod_fn` |
| val | [`styleSheet`](../sig/SVG_BUILD.md#val-stylesheet) | `string -> Svg.node` |
| val | [`symbol`](../sig/SVG_BUILD.md#val-symbol) | `mod_fn list -> {height : real, minX : real, minY : real, width : real} -> Svg.node list -> Svg.node` |
| val | [`text`](../sig/SVG_BUILD.md#val-text) | `mod_fn list -> {x : real, y : real} -> string -> Svg.node` |
| val | [`textSpans`](../sig/SVG_BUILD.md#val-textspans) | `mod_fn list -> {x : real, y : real} -> Svg.text_child list -> Svg.node` |
| val | [`title`](../sig/SVG_BUILD.md#val-title) | `string -> Svg.node` |
| val | [`transform`](../sig/SVG_BUILD.md#val-transform) | `SvgTransform.transform list -> mod_fn` |
| val | [`translate`](../sig/SVG_BUILD.md#val-translate) | `real * real -> mod_fn` |
| val | [`tspan`](../sig/SVG_BUILD.md#val-tspan) | `mod_fn list -> string -> Svg.text_child` |
| val | [`use`](../sig/SVG_BUILD.md#val-use) | `mod_fn list -> {href : string, x : real, y : real} -> Svg.node` |

---

<sub>Generated by runedoc from lib/svg/svg\_build.sml; do not edit.</sub>
