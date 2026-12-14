# structure Svg

[SVG](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Svg**

|  |  |
| --- | --- |
| Signature | [`SVG`](../sig/SVG.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/svg/svg.sml](../../../../lib/svg/svg.sml) |

## Synopsis

```sml
structure Svg : SVG
```

## Members

What each means is on [`SVG`](../sig/SVG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`animation`](../sig/SVG.md#type-animation) | `{attributeName : string option, beginSpec : string option, dur : string option, extraXml : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, fillMode : string option, fromVal : string option, kind : animation_kind, repeatCount : string option, toVal : string option, values : string option}` |
| datatype | [`animation_kind`](../sig/SVG.md#type-animation_kind) | `Animate` &#124; `SetAnim` &#124; `AnimateMotion` &#124; `AnimateTransform` &#124; `AnimateColor` |
| type | [`common`](../sig/SVG.md#type-common) | `{ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}` |
| datatype | [`coord_units`](../sig/SVG.md#type-coord_units) | `UserSpaceOnUse` &#124; `ObjectBoundingBox` |
| type | [`document`](../sig/SVG.md#type-document) | `{baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : profile, prolog : Xml.prolog_item list, root : {children : node list, common : common, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : preserve_aspect_ratio option, viewBox : view_box option, width : CssValue.length option}}` |
| datatype | [`filter_primitive`](../sig/SVG.md#type-filter_primitive) | `FeBlend` &#124; `FeColorMatrix` &#124; `FeComponentTransfer` &#124; `FeComposite` &#124; `FeConvolveMatrix` &#124; `FeDiffuseLighting` &#124; `FeDisplacementMap` &#124; `FeDropShadow` &#124; `FeFlood` &#124; `FeGaussianBlur` &#124; `FeImage` &#124; `FeMerge` &#124; `FeMorphology` &#124; `FeOffset` &#124; `FeSpecularLighting` &#124; `FeTile` &#124; `FeTurbulence` &#124; `FeRaw` |
| type | [`gradient_stop`](../sig/SVG.md#type-gradient_stop) | `{color : Color.t option, common : common, offset : real, opacity : real option}` |
| datatype | [`marker_orient`](../sig/SVG.md#type-marker_orient) | `OrientAuto` &#124; `OrientAutoStartReverse` &#124; `OrientAngleDeg` |
| datatype | [`mask_type`](../sig/SVG.md#type-mask_type) | `MaskLuminance` &#124; `MaskAlpha` |
| datatype | [`node`](../sig/SVG.md#type-node) | `SvgEl` &#124; `Group` &#124; `Defs` &#124; `Symbol` &#124; `Use` &#124; `Switch` &#124; `Anchor` &#124; `Shape` &#124; `Text` &#124; `Image` &#124; `ForeignObject` &#124; `LinearGradient` &#124; `RadialGradient` &#124; `Pattern` &#124; `ClipPath` &#124; `Mask` &#124; `Marker` &#124; `Filter` &#124; `StyleSheet` &#124; `Title` &#124; `Desc` &#124; `Metadata` &#124; `View` &#124; `Anim` &#124; `RawElement` &#124; `Comment` &#124; `PI` |
| type | [`parse_config`](../sig/SVG.md#type-parse_config) | `{allowSvgz : bool, maxDecompressedBytes : int option, profile : profile, xmlConfig : XmlConfig.config}` |
| type | [`preserve_aspect_ratio`](../sig/SVG.md#type-preserve_aspect_ratio) | `{align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice}` |
| datatype | [`profile`](../sig/SVG.md#type-profile) | `Svg1_1` &#124; `Svg2` &#124; `Auto` |
| datatype | [`ref_coord`](../sig/SVG.md#type-ref_coord) | `RefLen` &#124; `RefLeft` &#124; `RefCenter` &#124; `RefRight` &#124; `RefTop` &#124; `RefBottom` |
| datatype | [`shape`](../sig/SVG.md#type-shape) | `Rect` &#124; `Circle` &#124; `Ellipse` &#124; `Line` &#124; `Polyline` &#124; `Polygon` &#124; `Path` |
| datatype | [`spread_method`](../sig/SVG.md#type-spread_method) | `Pad` &#124; `Reflect` &#124; `Repeat` |
| datatype | [`text_child`](../sig/SVG.md#type-text_child) | `TextChars` &#124; `TSpan` &#124; `TextPath` &#124; `TextAnchor` &#124; `TextRaw` |
| type | [`view_box`](../sig/SVG.md#type-view_box) | `{height : real, minX : real, minY : real, width : real}` |
| type | [`write_config`](../sig/SVG.md#type-write_config) | `{compactPaths : bool, gzipLevel : Deflate.level, precision : int, pretty : bool, prettyWidth : int, profile : profile, writeXmlDecl : bool}` |
| exception | [`SvgError`](../sig/SVG.md#exn-svgerror) | `of {code : string, message : string}` |
| val | [`defaultParseConfig`](../sig/SVG.md#val-defaultparseconfig) | `parse_config` |
| val | [`defaultWriteConfig`](../sig/SVG.md#val-defaultwriteconfig) | `write_config` |
| val | [`emptyCommon`](../sig/SVG.md#val-emptycommon) | `common` |
| val | [`fromXml`](../sig/SVG.md#val-fromxml) | `parse_config -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> document` |
| val | [`parse`](../sig/SVG.md#val-parse) | `string -> document` |
| val | [`parseBytes`](../sig/SVG.md#val-parsebytes) | `parse_config -> Word8Vector.vector -> document` |
| val | [`parseFile`](../sig/SVG.md#val-parsefile) | `parse_config -> string -> document` |
| val | [`parseWith`](../sig/SVG.md#val-parsewith) | `parse_config -> string -> document` |
| val | [`pretty`](../sig/SVG.md#val-pretty) | `int -> document -> string` |
| val | [`svgNamespace`](../sig/SVG.md#val-svgnamespace) | `string` |
| val | [`toString`](../sig/SVG.md#val-tostring) | `document -> string` |
| val | [`toSvgz`](../sig/SVG.md#val-tosvgz) | `write_config -> document -> Word8Vector.vector` |
| val | [`toXml`](../sig/SVG.md#val-toxml) | `write_config -> document -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`write`](../sig/SVG.md#val-write) | `write_config -> document -> string` |
| val | [`writeFile`](../sig/SVG.md#val-writefile) | `write_config -> string * document -> unit` |
| val | [`writeSvgzFile`](../sig/SVG.md#val-writesvgzfile) | `write_config -> string * document -> unit` |

---

<sub>Generated by runedoc from lib/svg/svg.sml; do not edit.</sub>
