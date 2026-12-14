# signature SVG

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_sig.sml](../../../../lib/svg/svg_sig.sml) |

## Synopsis

```sml
signature SVG
structure Svg : SVG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Svg`](../str/Svg.md) |  | [lib/svg/svg.sml](../../../../lib/svg/svg.sml) |

Typed W3C SVG 1.1 (Second Edition) and SVG 2 (Candidate Recommendation) DOM,
dual-profile XML and [`Pretty`](../../pretty/str/Pretty.md) codec, and native `.svgz` compression I/O.

Covers all SVG structural, basic shape, text, gradient, pattern, clipping,
masking, marker, Filter Effects Level 1 (`<fe*>`), SMIL animation,
`<foreignObject>`, `<style>`, and metadata elements, while preserving
unrecognized attributes (`extraAttrs`) and foreign or legacy elements
([`RawElement`](#con-rawelement)) losslessly across parse and write round-trips.

## Contents

[Profiles and shared enumerations](#profiles-and-shared-enumerations) &middot;
[Shared element attributes](#shared-element-attributes) &middot;
[Basic shapes, gradients, filters, animations, and text](#basic-shapes-gradients-filters-animations-and-text) &middot;
[Core SVG tree and document types](#core-svg-tree-and-document-types) &middot;
[Constants, exceptions, and configuration](#constants-exceptions-and-configuration) &middot;
[Reading (.svg and transparent .svgz)](#reading-svg-and-transparent-svgz) &middot;
[Writing (.svg XML, pretty XML, and deterministic .svgz)](#writing-svg-xml-pretty-xml-and-deterministic-svgz)

## Interface

<pre>
signature SVG =
sig
  datatype <a href="#type-profile">profile</a> = <a href="#con-svg1_1">Svg1_1</a> | <a href="#con-svg2">Svg2</a> | <a href="#con-auto">Auto</a>
  datatype <a href="#type-coord_units">coord_units</a> = <a href="#con-userspaceonuse">UserSpaceOnUse</a> | <a href="#con-objectboundingbox">ObjectBoundingBox</a>
  datatype <a href="#type-spread_method">spread_method</a> = <a href="#con-pad">Pad</a> | <a href="#con-reflect">Reflect</a> | <a href="#con-repeat">Repeat</a>
  datatype <a href="#type-mask_type">mask_type</a> = <a href="#con-maskluminance">MaskLuminance</a> | <a href="#con-maskalpha">MaskAlpha</a>
  datatype <a href="#type-marker_orient">marker_orient</a> =
      <a href="#con-orientauto">OrientAuto</a>
    | <a href="#con-orientautostartreverse">OrientAutoStartReverse</a>
    | <a href="#con-orientangledeg">OrientAngleDeg</a> of real
  datatype <a href="#type-ref_coord">ref_coord</a> =
      <a href="#con-reflen">RefLen</a> of CssValue.length
    | <a href="#con-refleft">RefLeft</a> | <a href="#con-refcenter">RefCenter</a> | <a href="#con-refright">RefRight</a> | <a href="#con-reftop">RefTop</a> | <a href="#con-refbottom">RefBottom</a>
  type <a href="#type-view_box">view_box</a> = {<a href="#fld-view_box.minx">minX</a> : real, <a href="#fld-view_box.miny">minY</a> : real, <a href="#fld-view_box.width">width</a> : real, <a href="#fld-view_box.height">height</a> : real}
  type <a href="#type-preserve_aspect_ratio">preserve_aspect_ratio</a> = {
    <a href="#fld-preserve_aspect_ratio.align">align</a> : Geom2d.align,
    <a href="#fld-preserve_aspect_ratio.meetorslice">meetOrSlice</a> : Geom2d.meet_or_slice
  }
  type <a href="#type-common">common</a> = {
    <a href="#fld-common.id">id</a> : string option,
    <a href="#fld-common.classes">classes</a> : string list,
    <a href="#fld-common.lang">lang</a> : string option,
    <a href="#fld-common.tabindex">tabindex</a> : int option,
    <a href="#fld-common.transform">transform</a> : SvgTransform.t,
    <a href="#fld-common.style">style</a> : SvgStyle.props,
    <a href="#fld-common.inlinestyle">inlineStyle</a> : CssSyntax.declaration list,
    <a href="#fld-common.arialabel">ariaLabel</a> : string option,
    <a href="#fld-common.role">role</a> : string option,
    <a href="#fld-common.dataattrs">dataAttrs</a> : (string * string) list,
    <a href="#fld-common.extraattrs">extraAttrs</a> : Xml.attribute list
  }
  val <a href="#val-emptycommon">emptyCommon</a> : common
  datatype <a href="#type-shape">shape</a> =
      <a href="#con-rect">Rect</a> of {
        <a href="#fld-rect.x">x</a> : CssValue.length option, <a href="#fld-rect.y">y</a> : CssValue.length option,
        <a href="#fld-rect.width">width</a> : CssValue.length, <a href="#fld-rect.height">height</a> : CssValue.length,
        <a href="#fld-rect.rx">rx</a> : CssValue.length option, <a href="#fld-rect.ry">ry</a> : CssValue.length option
      }
    | <a href="#con-circle">Circle</a> of {
        <a href="#fld-circle.cx">cx</a> : CssValue.length option, <a href="#fld-circle.cy">cy</a> : CssValue.length option,
        <a href="#fld-circle.r">r</a> : CssValue.length
      }
    | <a href="#con-ellipse">Ellipse</a> of {
        <a href="#fld-ellipse.cx">cx</a> : CssValue.length option, <a href="#fld-ellipse.cy">cy</a> : CssValue.length option,
        <a href="#fld-ellipse.rx">rx</a> : CssValue.length, <a href="#fld-ellipse.ry">ry</a> : CssValue.length
      }
    | <a href="#con-line">Line</a> of {
        <a href="#fld-line.x1">x1</a> : CssValue.length option, <a href="#fld-line.y1">y1</a> : CssValue.length option,
        <a href="#fld-line.x2">x2</a> : CssValue.length option, <a href="#fld-line.y2">y2</a> : CssValue.length option
      }
    | <a href="#con-polyline">Polyline</a> of Geom2d.point list
    | <a href="#con-polygon">Polygon</a> of Geom2d.point list
    | <a href="#con-path">Path</a> of {<a href="#fld-path.d">d</a> : SvgPath.t, <a href="#fld-path.pathlength">pathLength</a> : real option}
  type <a href="#type-gradient_stop">gradient_stop</a> = {
    <a href="#fld-gradient_stop.offset">offset</a> : real,
    <a href="#fld-gradient_stop.color">color</a> : Color.t option,
    <a href="#fld-gradient_stop.opacity">opacity</a> : real option,
    <a href="#fld-gradient_stop.common">common</a> : common
  }
  datatype <a href="#type-filter_primitive">filter_primitive</a> =
      <a href="#con-feblend">FeBlend</a> of {<a href="#fld-feblend.in1">in1</a> : string option, <a href="#fld-feblend.in2">in2</a> : string option, <a href="#fld-feblend.mode">mode</a> : string, <a href="#fld-feblend.result">result</a> : string option, <a href="#fld-feblend.common">common</a> : common}
    | <a href="#con-fecolormatrix">FeColorMatrix</a> of {<a href="#fld-fecolormatrix.in1">in1</a> : string option, <a href="#fld-fecolormatrix.matrixtype">matrixType</a> : string, <a href="#fld-fecolormatrix.values">values</a> : real list, <a href="#fld-fecolormatrix.result">result</a> : string option, <a href="#fld-fecolormatrix.common">common</a> : common}
    | <a href="#con-fecomponenttransfer">FeComponentTransfer</a> of {<a href="#fld-fecomponenttransfer.in1">in1</a> : string option, <a href="#fld-fecomponenttransfer.funcs">funcs</a> : Xml.element list, <a href="#fld-fecomponenttransfer.result">result</a> : string option, <a href="#fld-fecomponenttransfer.common">common</a> : common}
    | <a href="#con-fecomposite">FeComposite</a> of {<a href="#fld-fecomposite.in1">in1</a> : string option, <a href="#fld-fecomposite.in2">in2</a> : string option, <a href="#fld-fecomposite.operator">operator</a> : string, <a href="#fld-fecomposite.k">k</a> : (real * real * real * real) option, <a href="#fld-fecomposite.result">result</a> : string option, <a href="#fld-fecomposite.common">common</a> : common}
    | <a href="#con-feconvolvematrix">FeConvolveMatrix</a> of {<a href="#fld-feconvolvematrix.in1">in1</a> : string option, <a href="#fld-feconvolvematrix.order">order</a> : int * int, <a href="#fld-feconvolvematrix.kernel">kernel</a> : real list, <a href="#fld-feconvolvematrix.result">result</a> : string option, <a href="#fld-feconvolvematrix.common">common</a> : common}
    | <a href="#con-fediffuselighting">FeDiffuseLighting</a> of {<a href="#fld-fediffuselighting.in1">in1</a> : string option, <a href="#fld-fediffuselighting.surfacescale">surfaceScale</a> : real option, <a href="#fld-fediffuselighting.diffuseconstant">diffuseConstant</a> : real option, <a href="#fld-fediffuselighting.light">light</a> : Xml.element option, <a href="#fld-fediffuselighting.result">result</a> : string option, <a href="#fld-fediffuselighting.common">common</a> : common}
    | <a href="#con-fedisplacementmap">FeDisplacementMap</a> of {<a href="#fld-fedisplacementmap.in1">in1</a> : string option, <a href="#fld-fedisplacementmap.in2">in2</a> : string option, <a href="#fld-fedisplacementmap.scale">scale</a> : real option, <a href="#fld-fedisplacementmap.xchannel">xChannel</a> : string option, <a href="#fld-fedisplacementmap.ychannel">yChannel</a> : string option, <a href="#fld-fedisplacementmap.result">result</a> : string option, <a href="#fld-fedisplacementmap.common">common</a> : common}
    | <a href="#con-fedropshadow">FeDropShadow</a> of {<a href="#fld-fedropshadow.in1">in1</a> : string option, <a href="#fld-fedropshadow.dx">dx</a> : real option, <a href="#fld-fedropshadow.dy">dy</a> : real option, <a href="#fld-fedropshadow.stddeviation">stdDeviation</a> : real * real option, <a href="#fld-fedropshadow.floodcolor">floodColor</a> : Color.t option, <a href="#fld-fedropshadow.floodopacity">floodOpacity</a> : real option, <a href="#fld-fedropshadow.result">result</a> : string option, <a href="#fld-fedropshadow.common">common</a> : common}
    | <a href="#con-feflood">FeFlood</a> of {<a href="#fld-feflood.floodcolor">floodColor</a> : Color.t option, <a href="#fld-feflood.floodopacity">floodOpacity</a> : real option, <a href="#fld-feflood.result">result</a> : string option, <a href="#fld-feflood.common">common</a> : common}
    | <a href="#con-fegaussianblur">FeGaussianBlur</a> of {<a href="#fld-fegaussianblur.in1">in1</a> : string option, <a href="#fld-fegaussianblur.stddeviation">stdDeviation</a> : real * real option, <a href="#fld-fegaussianblur.edgemode">edgeMode</a> : string option, <a href="#fld-fegaussianblur.result">result</a> : string option, <a href="#fld-fegaussianblur.common">common</a> : common}
    | <a href="#con-feimage">FeImage</a> of {<a href="#fld-feimage.href">href</a> : string option, <a href="#fld-feimage.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option, <a href="#fld-feimage.result">result</a> : string option, <a href="#fld-feimage.common">common</a> : common}
    | <a href="#con-femerge">FeMerge</a> of {<a href="#fld-femerge.nodes">nodes</a> : string list, <a href="#fld-femerge.result">result</a> : string option, <a href="#fld-femerge.common">common</a> : common}
    | <a href="#con-femorphology">FeMorphology</a> of {<a href="#fld-femorphology.in1">in1</a> : string option, <a href="#fld-femorphology.operator">operator</a> : string, <a href="#fld-femorphology.radius">radius</a> : real * real option, <a href="#fld-femorphology.result">result</a> : string option, <a href="#fld-femorphology.common">common</a> : common}
    | <a href="#con-feoffset">FeOffset</a> of {<a href="#fld-feoffset.in1">in1</a> : string option, <a href="#fld-feoffset.dx">dx</a> : real option, <a href="#fld-feoffset.dy">dy</a> : real option, <a href="#fld-feoffset.result">result</a> : string option, <a href="#fld-feoffset.common">common</a> : common}
    | <a href="#con-fespecularlighting">FeSpecularLighting</a> of {<a href="#fld-fespecularlighting.in1">in1</a> : string option, <a href="#fld-fespecularlighting.surfacescale">surfaceScale</a> : real option, <a href="#fld-fespecularlighting.specularconstant">specularConstant</a> : real option, <a href="#fld-fespecularlighting.specularexponent">specularExponent</a> : real option, <a href="#fld-fespecularlighting.light">light</a> : Xml.element option, <a href="#fld-fespecularlighting.result">result</a> : string option, <a href="#fld-fespecularlighting.common">common</a> : common}
    | <a href="#con-fetile">FeTile</a> of {<a href="#fld-fetile.in1">in1</a> : string option, <a href="#fld-fetile.result">result</a> : string option, <a href="#fld-fetile.common">common</a> : common}
    | <a href="#con-feturbulence">FeTurbulence</a> of {<a href="#fld-feturbulence.basefrequency">baseFrequency</a> : real * real option, <a href="#fld-feturbulence.numoctaves">numOctaves</a> : int option, <a href="#fld-feturbulence.seed">seed</a> : real option, <a href="#fld-feturbulence.turbtype">turbType</a> : string option, <a href="#fld-feturbulence.result">result</a> : string option, <a href="#fld-feturbulence.common">common</a> : common}
    | <a href="#con-feraw">FeRaw</a> of Xml.element
  datatype <a href="#type-animation_kind">animation_kind</a> =
      <a href="#con-animate">Animate</a> | <a href="#con-setanim">SetAnim</a> | <a href="#con-animatemotion">AnimateMotion</a> | <a href="#con-animatetransform">AnimateTransform</a> | <a href="#con-animatecolor">AnimateColor</a>
  type <a href="#type-animation">animation</a> = {
    <a href="#fld-animation.kind">kind</a> : animation_kind,
    <a href="#fld-animation.attributename">attributeName</a> : string option,
    <a href="#fld-animation.fromval">fromVal</a> : string option,
    <a href="#fld-animation.toval">toVal</a> : string option,
    <a href="#fld-animation.values">values</a> : string option,
    <a href="#fld-animation.dur">dur</a> : string option,
    <a href="#fld-animation.beginspec">beginSpec</a> : string option,
    <a href="#fld-animation.repeatcount">repeatCount</a> : string option,
    <a href="#fld-animation.fillmode">fillMode</a> : string option,
    <a href="#fld-animation.extraxml">extraXml</a> : Xml.element
  }
  datatype <a href="#type-text_child">text_child</a> =
      <a href="#con-textchars">TextChars</a> of string
    | <a href="#con-tspan">TSpan</a> of {
        <a href="#fld-tspan.x">x</a> : CssValue.length list, <a href="#fld-tspan.y">y</a> : CssValue.length list,
        <a href="#fld-tspan.dx">dx</a> : CssValue.length list, <a href="#fld-tspan.dy">dy</a> : CssValue.length list,
        <a href="#fld-tspan.rotate">rotate</a> : real list,
        <a href="#fld-tspan.common">common</a> : common,
        <a href="#fld-tspan.children">children</a> : text_child list
      }
    | <a href="#con-textpath">TextPath</a> of {
        <a href="#fld-textpath.href">href</a> : string option,
        <a href="#fld-textpath.path">path</a> : SvgPath.t option,
        <a href="#fld-textpath.startoffset">startOffset</a> : CssValue.length option,
        <a href="#fld-textpath.side">side</a> : string option,
        <a href="#fld-textpath.common">common</a> : common,
        <a href="#fld-textpath.children">children</a> : text_child list
      }
    | <a href="#con-textanchor">TextAnchor</a> of {
        <a href="#fld-textanchor.href">href</a> : string option,
        <a href="#fld-textanchor.target">target</a> : string option,
        <a href="#fld-textanchor.common">common</a> : common,
        <a href="#fld-textanchor.children">children</a> : text_child list
      }
    | <a href="#con-textraw">TextRaw</a> of Xml.node
  datatype <a href="#type-node">node</a> =
      <a href="#con-svgel">SvgEl</a> of {
        <a href="#fld-svgel.x">x</a> : CssValue.length option, <a href="#fld-svgel.y">y</a> : CssValue.length option,
        <a href="#fld-svgel.width">width</a> : CssValue.length option, <a href="#fld-svgel.height">height</a> : CssValue.length option,
        <a href="#fld-svgel.viewbox">viewBox</a> : view_box option,
        <a href="#fld-svgel.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option,
        <a href="#fld-svgel.common">common</a> : common,
        <a href="#fld-svgel.children">children</a> : node list
      }
    | <a href="#con-group">Group</a> of {<a href="#fld-group.common">common</a> : common, <a href="#fld-group.children">children</a> : node list}
    | <a href="#con-defs">Defs</a> of {<a href="#fld-defs.common">common</a> : common, <a href="#fld-defs.children">children</a> : node list}
    | <a href="#con-symbol">Symbol</a> of {
        <a href="#fld-symbol.viewbox">viewBox</a> : view_box option,
        <a href="#fld-symbol.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option,
        <a href="#fld-symbol.refx">refX</a> : ref_coord option, <a href="#fld-symbol.refy">refY</a> : ref_coord option,
        <a href="#fld-symbol.width">width</a> : CssValue.length option, <a href="#fld-symbol.height">height</a> : CssValue.length option,
        <a href="#fld-symbol.common">common</a> : common,
        <a href="#fld-symbol.children">children</a> : node list
      }
    | <a href="#con-use">Use</a> of {
        <a href="#fld-use.href">href</a> : string,
        <a href="#fld-use.x">x</a> : CssValue.length option, <a href="#fld-use.y">y</a> : CssValue.length option,
        <a href="#fld-use.width">width</a> : CssValue.length option, <a href="#fld-use.height">height</a> : CssValue.length option,
        <a href="#fld-use.common">common</a> : common
      }
    | <a href="#con-switch">Switch</a> of {<a href="#fld-switch.common">common</a> : common, <a href="#fld-switch.children">children</a> : node list}
    | <a href="#con-anchor">Anchor</a> of {
        <a href="#fld-anchor.href">href</a> : string option,
        <a href="#fld-anchor.target">target</a> : string option,
        <a href="#fld-anchor.download">download</a> : string option,
        <a href="#fld-anchor.rel">rel</a> : string option,
        <a href="#fld-anchor.common">common</a> : common,
        <a href="#fld-anchor.children">children</a> : node list
      }
    | <a href="#con-shape">Shape</a> of {<a href="#fld-shape.shape">shape</a> : shape, <a href="#fld-shape.common">common</a> : common, <a href="#fld-shape.children">children</a> : node list}
    | <a href="#con-text">Text</a> of {
        <a href="#fld-text.x">x</a> : CssValue.length list, <a href="#fld-text.y">y</a> : CssValue.length list,
        <a href="#fld-text.dx">dx</a> : CssValue.length list, <a href="#fld-text.dy">dy</a> : CssValue.length list,
        <a href="#fld-text.rotate">rotate</a> : real list,
        <a href="#fld-text.textlength">textLength</a> : CssValue.length option,
        <a href="#fld-text.common">common</a> : common,
        <a href="#fld-text.children">children</a> : text_child list
      }
    | <a href="#con-image">Image</a> of {
        <a href="#fld-image.href">href</a> : string option,
        <a href="#fld-image.x">x</a> : CssValue.length option, <a href="#fld-image.y">y</a> : CssValue.length option,
        <a href="#fld-image.width">width</a> : CssValue.length option, <a href="#fld-image.height">height</a> : CssValue.length option,
        <a href="#fld-image.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option,
        <a href="#fld-image.common">common</a> : common
      }
    | <a href="#con-foreignobject">ForeignObject</a> of {
        <a href="#fld-foreignobject.x">x</a> : CssValue.length option, <a href="#fld-foreignobject.y">y</a> : CssValue.length option,
        <a href="#fld-foreignobject.width">width</a> : CssValue.length option, <a href="#fld-foreignobject.height">height</a> : CssValue.length option,
        <a href="#fld-foreignobject.common">common</a> : common,
        <a href="#fld-foreignobject.xmlchildren">xmlChildren</a> : Xml.node list
      }
    | <a href="#con-lineargradient">LinearGradient</a> of {
        <a href="#fld-lineargradient.x1">x1</a> : CssValue.length option, <a href="#fld-lineargradient.y1">y1</a> : CssValue.length option,
        <a href="#fld-lineargradient.x2">x2</a> : CssValue.length option, <a href="#fld-lineargradient.y2">y2</a> : CssValue.length option,
        <a href="#fld-lineargradient.gradientunits">gradientUnits</a> : coord_units option,
        <a href="#fld-lineargradient.gradienttransform">gradientTransform</a> : SvgTransform.t,
        <a href="#fld-lineargradient.spreadmethod">spreadMethod</a> : spread_method option,
        <a href="#fld-lineargradient.href">href</a> : string option,
        <a href="#fld-lineargradient.common">common</a> : common,
        <a href="#fld-lineargradient.stops">stops</a> : gradient_stop list
      }
    | <a href="#con-radialgradient">RadialGradient</a> of {
        <a href="#fld-radialgradient.cx">cx</a> : CssValue.length option, <a href="#fld-radialgradient.cy">cy</a> : CssValue.length option,
        <a href="#fld-radialgradient.r">r</a> : CssValue.length option,
        <a href="#fld-radialgradient.fx">fx</a> : CssValue.length option, <a href="#fld-radialgradient.fy">fy</a> : CssValue.length option,
        <a href="#fld-radialgradient.fr">fr</a> : CssValue.length option,
        <a href="#fld-radialgradient.gradientunits">gradientUnits</a> : coord_units option,
        <a href="#fld-radialgradient.gradienttransform">gradientTransform</a> : SvgTransform.t,
        <a href="#fld-radialgradient.spreadmethod">spreadMethod</a> : spread_method option,
        <a href="#fld-radialgradient.href">href</a> : string option,
        <a href="#fld-radialgradient.common">common</a> : common,
        <a href="#fld-radialgradient.stops">stops</a> : gradient_stop list
      }
    | <a href="#con-pattern">Pattern</a> of {
        <a href="#fld-pattern.x">x</a> : CssValue.length option, <a href="#fld-pattern.y">y</a> : CssValue.length option,
        <a href="#fld-pattern.width">width</a> : CssValue.length option, <a href="#fld-pattern.height">height</a> : CssValue.length option,
        <a href="#fld-pattern.viewbox">viewBox</a> : view_box option,
        <a href="#fld-pattern.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option,
        <a href="#fld-pattern.patternunits">patternUnits</a> : coord_units option,
        <a href="#fld-pattern.patterncontentunits">patternContentUnits</a> : coord_units option,
        <a href="#fld-pattern.patterntransform">patternTransform</a> : SvgTransform.t,
        <a href="#fld-pattern.href">href</a> : string option,
        <a href="#fld-pattern.common">common</a> : common,
        <a href="#fld-pattern.children">children</a> : node list
      }
    | <a href="#con-clippath">ClipPath</a> of {
        <a href="#fld-clippath.clippathunits">clipPathUnits</a> : coord_units option,
        <a href="#fld-clippath.common">common</a> : common,
        <a href="#fld-clippath.children">children</a> : node list
      }
    | <a href="#con-mask">Mask</a> of {
        <a href="#fld-mask.x">x</a> : CssValue.length option, <a href="#fld-mask.y">y</a> : CssValue.length option,
        <a href="#fld-mask.width">width</a> : CssValue.length option, <a href="#fld-mask.height">height</a> : CssValue.length option,
        <a href="#fld-mask.maskunits">maskUnits</a> : coord_units option,
        <a href="#fld-mask.maskcontentunits">maskContentUnits</a> : coord_units option,
        <a href="#fld-mask.masktype">maskType</a> : mask_type option,
        <a href="#fld-mask.common">common</a> : common,
        <a href="#fld-mask.children">children</a> : node list
      }
    | <a href="#con-marker">Marker</a> of {
        <a href="#fld-marker.viewbox">viewBox</a> : view_box option,
        <a href="#fld-marker.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option,
        <a href="#fld-marker.refx">refX</a> : ref_coord option, <a href="#fld-marker.refy">refY</a> : ref_coord option,
        <a href="#fld-marker.markerwidth">markerWidth</a> : CssValue.length option, <a href="#fld-marker.markerheight">markerHeight</a> : CssValue.length option,
        <a href="#fld-marker.markerunits">markerUnits</a> : string option,
        <a href="#fld-marker.orient">orient</a> : marker_orient option,
        <a href="#fld-marker.common">common</a> : common,
        <a href="#fld-marker.children">children</a> : node list
      }
    | <a href="#con-filter">Filter</a> of {
        <a href="#fld-filter.x">x</a> : CssValue.length option, <a href="#fld-filter.y">y</a> : CssValue.length option,
        <a href="#fld-filter.width">width</a> : CssValue.length option, <a href="#fld-filter.height">height</a> : CssValue.length option,
        <a href="#fld-filter.filterunits">filterUnits</a> : coord_units option,
        <a href="#fld-filter.primitiveunits">primitiveUnits</a> : coord_units option,
        <a href="#fld-filter.common">common</a> : common,
        <a href="#fld-filter.primitives">primitives</a> : filter_primitive list
      }
    | <a href="#con-stylesheet">StyleSheet</a> of {
        <a href="#fld-stylesheet.media">media</a> : string option,
        <a href="#fld-stylesheet.csstype">cssType</a> : string option,
        <a href="#fld-stylesheet.rawtext">rawText</a> : string,
        <a href="#fld-stylesheet.sheet">sheet</a> : CssSheet.t,
        <a href="#fld-stylesheet.common">common</a> : common
      }
    | <a href="#con-title">Title</a> of {<a href="#fld-title.text">text</a> : string, <a href="#fld-title.common">common</a> : common}
    | <a href="#con-desc">Desc</a> of {<a href="#fld-desc.text">text</a> : string, <a href="#fld-desc.common">common</a> : common}
    | <a href="#con-metadata">Metadata</a> of {<a href="#fld-metadata.xmlchildren">xmlChildren</a> : Xml.node list, <a href="#fld-metadata.common">common</a> : common}
    | <a href="#con-view">View</a> of {
        <a href="#fld-view.viewbox">viewBox</a> : view_box option,
        <a href="#fld-view.preserveaspectratio">preserveAspectRatio</a> : preserve_aspect_ratio option,
        <a href="#fld-view.common">common</a> : common
      }
    | <a href="#con-anim">Anim</a> of animation
    | <a href="#con-rawelement">RawElement</a> of Xml.element
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-pi">PI</a> of {<a href="#fld-pi.target">target</a> : string, <a href="#fld-pi.data">data</a> : string}
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.profile">profile</a> : profile,
    <a href="#fld-document.baseuri">baseUri</a> : Uri.t option,
    <a href="#fld-document.prolog">prolog</a> : Xml.prolog_item list,
    <a href="#fld-document.root">root</a> : {
      width : CssValue.length option,
      height : CssValue.length option,
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      namespaces : XmlStream.ns_decl list,
      common : common,
      children : node list
    },
    <a href="#fld-document.epilog">epilog</a> : Xml.prolog_item list
  }
  val <a href="#val-svgnamespace">svgNamespace</a> : string
  exception <a href="#exn-svgerror">SvgError</a> of {<a href="#fld-svgerror.code">code</a> : string, <a href="#fld-svgerror.message">message</a> : string}
  type <a href="#type-parse_config">parse_config</a> = {
    <a href="#fld-parse_config.profile">profile</a> : profile,
    <a href="#fld-parse_config.xmlconfig">xmlConfig</a> : XmlConfig.config,
    <a href="#fld-parse_config.allowsvgz">allowSvgz</a> : bool,
    <a href="#fld-parse_config.maxdecompressedbytes">maxDecompressedBytes</a> : int option
  }
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.profile">profile</a> : profile,
    <a href="#fld-write_config.precision">precision</a> : int,
    <a href="#fld-write_config.writexmldecl">writeXmlDecl</a> : bool,
    <a href="#fld-write_config.pretty">pretty</a> : bool,
    <a href="#fld-write_config.prettywidth">prettyWidth</a> : int,
    <a href="#fld-write_config.compactpaths">compactPaths</a> : bool,
    <a href="#fld-write_config.gziplevel">gzipLevel</a> : Deflate.level
  }
  val <a href="#val-defaultparseconfig">defaultParseConfig</a> : parse_config
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-fromxml">fromXml</a> : parse_config -&gt; Xml.document -&gt; document
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewith">parseWith</a> : parse_config -&gt; string -&gt; document
  val <a href="#val-parsebytes">parseBytes</a> : parse_config -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-parsefile">parseFile</a> : parse_config -&gt; string -&gt; document
  val <a href="#val-toxml">toXml</a> : write_config -&gt; document -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : document -&gt; string
  val <a href="#val-write">write</a> : write_config -&gt; document -&gt; string
  val <a href="#val-pretty">pretty</a> : int -&gt; document -&gt; string
  val <a href="#val-tosvgz">toSvgz</a> : write_config -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : write_config -&gt; string * document -&gt; unit
  val <a href="#val-writesvgzfile">writeSvgzFile</a> : write_config -&gt; string * document -&gt; unit
end
</pre>

## Profiles and shared enumerations

### <a name="type-profile"></a>`profile`

```sml
datatype profile = Svg1_1 | Svg2 | Auto
```

SVG serialization and parsing profile ([`Svg1_1`](#con-svg1_1), [`Svg2`](#con-svg2), or [`Auto`](#con-auto)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-svg1_1"></a>`Svg1_1` |  |  |
| <a name="con-svg2"></a>`Svg2` |  |  |
| <a name="con-auto"></a>`Auto` |  |  |

### <a name="type-coord_units"></a>`coord_units`

```sml
datatype coord_units = UserSpaceOnUse | ObjectBoundingBox
```

Coordinate system mode (`userSpaceOnUse` or `objectBoundingBox`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-userspaceonuse"></a>`UserSpaceOnUse` |  |  |
| <a name="con-objectboundingbox"></a>`ObjectBoundingBox` |  |  |

### <a name="type-spread_method"></a>`spread_method`

```sml
datatype spread_method = Pad | Reflect | Repeat
```

Gradient fill repetition mode beyond stop bounds (`pad`, `reflect`, or `repeat`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pad"></a>`Pad` |  |  |
| <a name="con-reflect"></a>`Reflect` |  |  |
| <a name="con-repeat"></a>`Repeat` |  |  |

### <a name="type-mask_type"></a>`mask_type`

```sml
datatype mask_type = MaskLuminance | MaskAlpha
```

CSS Masking Level 1 mask source interpretation (`luminance` or `alpha`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-maskluminance"></a>`MaskLuminance` |  |  |
| <a name="con-maskalpha"></a>`MaskAlpha` |  |  |

### <a name="type-marker_orient"></a>`marker_orient`

```sml
datatype marker_orient =
    OrientAuto
  | OrientAutoStartReverse
  | OrientAngleDeg of real
```

Orientation mode for `<marker>` elements (`auto`, `auto-start-reverse`, or angle in degrees).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orientauto"></a>`OrientAuto` |  | Align marker with the local path tangent direction (`auto`). |
| <a name="con-orientautostartreverse"></a>`OrientAutoStartReverse` |  | SVG 2 `auto-start-reverse`: reverse by 180 degrees at the start vertex. |
| <a name="con-orientangledeg"></a>`OrientAngleDeg` | `real` | Fixed rotation angle in degrees. |

### <a name="type-ref_coord"></a>`ref_coord`

```sml
datatype ref_coord =
    RefLen of CssValue.length
  | RefLeft | RefCenter | RefRight | RefTop | RefBottom
```

Reference coordinate for `<marker>` and `<symbol>` (`refX` / `refY`), supporting SVG 2 keywords.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reflen"></a>`RefLen` | `CssValue.length` |  |
| <a name="con-refleft"></a>`RefLeft` |  |  |
| <a name="con-refcenter"></a>`RefCenter` |  |  |
| <a name="con-refright"></a>`RefRight` |  |  |
| <a name="con-reftop"></a>`RefTop` |  |  |
| <a name="con-refbottom"></a>`RefBottom` |  |  |

### <a name="type-view_box"></a>`view_box`

```sml
type view_box = {minX : real, minY : real, width : real, height : real}
```

Viewport coordinate box (`viewBox="minX minY width height"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-view_box.minx"></a>`minX` | `real` |  |
| <a name="fld-view_box.miny"></a>`minY` | `real` |  |
| <a name="fld-view_box.width"></a>`width` | `real` |  |
| <a name="fld-view_box.height"></a>`height` | `real` |  |

### <a name="type-preserve_aspect_ratio"></a>`preserve_aspect_ratio`

```sml
type preserve_aspect_ratio = {
  align : Geom2d.align,
  meetOrSlice : Geom2d.meet_or_slice
}
```

Aspect-ratio alignment and fitting mode (`preserveAspectRatio`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-preserve_aspect_ratio.align"></a>`align` | `Geom2d.align` |  |
| <a name="fld-preserve_aspect_ratio.meetorslice"></a>`meetOrSlice` | `Geom2d.meet_or_slice` |  |

## Shared element attributes

### <a name="type-common"></a>`common`

```sml
type common = {
  id : string option,
  classes : string list,
  lang : string option,
  tabindex : int option,
  transform : SvgTransform.t,
  style : SvgStyle.props,
  inlineStyle : CssSyntax.declaration list,
  ariaLabel : string option,
  role : string option,
  dataAttrs : (string * string) list,
  extraAttrs : Xml.attribute list
}
```

Shared core, styling, transform, ARIA, `data-*`, and lossless extra XML attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-common.id"></a>`id` | `string option` |  |
| <a name="fld-common.classes"></a>`classes` | `string list` |  |
| <a name="fld-common.lang"></a>`lang` | `string option` |  |
| <a name="fld-common.tabindex"></a>`tabindex` | `int option` |  |
| <a name="fld-common.transform"></a>`transform` | `SvgTransform.t` |  |
| <a name="fld-common.style"></a>`style` | `SvgStyle.props` |  |
| <a name="fld-common.inlinestyle"></a>`inlineStyle` | `CssSyntax.declaration list` |  |
| <a name="fld-common.arialabel"></a>`ariaLabel` | `string option` |  |
| <a name="fld-common.role"></a>`role` | `string option` |  |
| <a name="fld-common.dataattrs"></a>`dataAttrs` | `(string * string) list` |  |
| <a name="fld-common.extraattrs"></a>`extraAttrs` | `Xml.attribute list` |  |

### <a name="val-emptycommon"></a>`emptyCommon`

```sml
val emptyCommon : common
```

Empty [`common`](#type-common) attribute record with all optional fields unset and empty lists.

**Example** `not (isSome (#id emptyCommon)) andalso List.null (#classes emptyCommon)`

## Basic shapes, gradients, filters, animations, and text

### <a name="type-shape"></a>`shape`

```sml
datatype shape =
    Rect of {
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length, height : CssValue.length,
      rx : CssValue.length option, ry : CssValue.length option
    }
  | Circle of {
      cx : CssValue.length option, cy : CssValue.length option,
      r : CssValue.length
    }
  | Ellipse of {
      cx : CssValue.length option, cy : CssValue.length option,
      rx : CssValue.length, ry : CssValue.length
    }
  | Line of {
      x1 : CssValue.length option, y1 : CssValue.length option,
      x2 : CssValue.length option, y2 : CssValue.length option
    }
  | Polyline of Geom2d.point list
  | Polygon of Geom2d.point list
  | Path of {d : SvgPath.t, pathLength : real option}
```

The seven standard SVG geometric basic shape and path primitives.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rect"></a>`Rect` | `{ x : CssValue.length option, y : CssValue.length option, width : CssValue.length, height : CssValue.length, rx : CssValue.length option, ry : CssValue.length option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.width"></a>`width` | `CssValue.length` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.height"></a>`height` | `CssValue.length` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.rx"></a>`rx` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rect.ry"></a>`ry` | `CssValue.length option` |  |
| <a name="con-circle"></a>`Circle` | `{ cx : CssValue.length option, cy : CssValue.length option, r : CssValue.length }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circle.cx"></a>`cx` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circle.cy"></a>`cy` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circle.r"></a>`r` | `CssValue.length` |  |
| <a name="con-ellipse"></a>`Ellipse` | `{ cx : CssValue.length option, cy : CssValue.length option, rx : CssValue.length, ry : CssValue.length }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.cx"></a>`cx` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.cy"></a>`cy` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.rx"></a>`rx` | `CssValue.length` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipse.ry"></a>`ry` | `CssValue.length` |  |
| <a name="con-line"></a>`Line` | `{ x1 : CssValue.length option, y1 : CssValue.length option, x2 : CssValue.length option, y2 : CssValue.length option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.x1"></a>`x1` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.y1"></a>`y1` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.x2"></a>`x2` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-line.y2"></a>`y2` | `CssValue.length option` |  |
| <a name="con-polyline"></a>`Polyline` | `Geom2d.point list` |  |
| <a name="con-polygon"></a>`Polygon` | `Geom2d.point list` |  |
| <a name="con-path"></a>`Path` | `{d : SvgPath.t, pathLength : real option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.d"></a>`d` | `SvgPath.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-path.pathlength"></a>`pathLength` | `real option` |  |

### <a name="type-gradient_stop"></a>`gradient_stop`

```sml
type gradient_stop = {
  offset : real,
  color : Color.t option,
  opacity : real option,
  common : common
}
```

A `<stop>` color transition entry inside `<linearGradient>` or `<radialGradient>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gradient_stop.offset"></a>`offset` | `real` |  |
| <a name="fld-gradient_stop.color"></a>`color` | `Color.t option` |  |
| <a name="fld-gradient_stop.opacity"></a>`opacity` | `real option` |  |
| <a name="fld-gradient_stop.common"></a>`common` | `common` |  |

### <a name="type-filter_primitive"></a>`filter_primitive`

```sml
datatype filter_primitive =
    FeBlend of {in1 : string option, in2 : string option, mode : string, result : string option, common : common}
  | FeColorMatrix of {in1 : string option, matrixType : string, values : real list, result : string option, common : common}
  | FeComponentTransfer of {in1 : string option, funcs : Xml.element list, result : string option, common : common}
  | FeComposite of {in1 : string option, in2 : string option, operator : string, k : (real * real * real * real) option, result : string option, common : common}
  | FeConvolveMatrix of {in1 : string option, order : int * int, kernel : real list, result : string option, common : common}
  | FeDiffuseLighting of {in1 : string option, surfaceScale : real option, diffuseConstant : real option, light : Xml.element option, result : string option, common : common}
  | FeDisplacementMap of {in1 : string option, in2 : string option, scale : real option, xChannel : string option, yChannel : string option, result : string option, common : common}
  | FeDropShadow of {in1 : string option, dx : real option, dy : real option, stdDeviation : real * real option, floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}
  | FeFlood of {floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}
  | FeGaussianBlur of {in1 : string option, stdDeviation : real * real option, edgeMode : string option, result : string option, common : common}
  | FeImage of {href : string option, preserveAspectRatio : preserve_aspect_ratio option, result : string option, common : common}
  | FeMerge of {nodes : string list, result : string option, common : common}
  | FeMorphology of {in1 : string option, operator : string, radius : real * real option, result : string option, common : common}
  | FeOffset of {in1 : string option, dx : real option, dy : real option, result : string option, common : common}
  | FeSpecularLighting of {in1 : string option, surfaceScale : real option, specularConstant : real option, specularExponent : real option, light : Xml.element option, result : string option, common : common}
  | FeTile of {in1 : string option, result : string option, common : common}
  | FeTurbulence of {baseFrequency : real * real option, numOctaves : int option, seed : real option, turbType : string option, result : string option, common : common}
  | FeRaw of Xml.element
```

Filter Effects Level 1 primitives (all 17 standard `<fe*>` elements plus [`FeRaw`](#con-feraw)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feblend"></a>`FeBlend` | `{in1 : string option, in2 : string option, mode : string, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feblend.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feblend.in2"></a>`in2` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feblend.mode"></a>`mode` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feblend.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feblend.common"></a>`common` | `common` |  |
| <a name="con-fecolormatrix"></a>`FeColorMatrix` | `{in1 : string option, matrixType : string, values : real list, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecolormatrix.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecolormatrix.matrixtype"></a>`matrixType` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecolormatrix.values"></a>`values` | `real list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecolormatrix.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecolormatrix.common"></a>`common` | `common` |  |
| <a name="con-fecomponenttransfer"></a>`FeComponentTransfer` | `{in1 : string option, funcs : Xml.element list, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomponenttransfer.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomponenttransfer.funcs"></a>`funcs` | `Xml.element list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomponenttransfer.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomponenttransfer.common"></a>`common` | `common` |  |
| <a name="con-fecomposite"></a>`FeComposite` | `{in1 : string option, in2 : string option, operator : string, k : (real * real * real * real) option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomposite.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomposite.in2"></a>`in2` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomposite.operator"></a>`operator` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomposite.k"></a>`k` | `(real * real * real * real) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomposite.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fecomposite.common"></a>`common` | `common` |  |
| <a name="con-feconvolvematrix"></a>`FeConvolveMatrix` | `{in1 : string option, order : int * int, kernel : real list, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feconvolvematrix.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feconvolvematrix.order"></a>`order` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feconvolvematrix.kernel"></a>`kernel` | `real list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feconvolvematrix.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feconvolvematrix.common"></a>`common` | `common` |  |
| <a name="con-fediffuselighting"></a>`FeDiffuseLighting` | `{in1 : string option, surfaceScale : real option, diffuseConstant : real option, light : Xml.element option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fediffuselighting.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fediffuselighting.surfacescale"></a>`surfaceScale` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fediffuselighting.diffuseconstant"></a>`diffuseConstant` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fediffuselighting.light"></a>`light` | `Xml.element option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fediffuselighting.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fediffuselighting.common"></a>`common` | `common` |  |
| <a name="con-fedisplacementmap"></a>`FeDisplacementMap` | `{in1 : string option, in2 : string option, scale : real option, xChannel : string option, yChannel : string option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.in2"></a>`in2` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.scale"></a>`scale` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.xchannel"></a>`xChannel` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.ychannel"></a>`yChannel` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedisplacementmap.common"></a>`common` | `common` |  |
| <a name="con-fedropshadow"></a>`FeDropShadow` | `{in1 : string option, dx : real option, dy : real option, stdDeviation : real * real option, floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.dx"></a>`dx` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.dy"></a>`dy` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.stddeviation"></a>`stdDeviation` | `real * real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.floodcolor"></a>`floodColor` | `Color.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.floodopacity"></a>`floodOpacity` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fedropshadow.common"></a>`common` | `common` |  |
| <a name="con-feflood"></a>`FeFlood` | `{floodColor : Color.t option, floodOpacity : real option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feflood.floodcolor"></a>`floodColor` | `Color.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feflood.floodopacity"></a>`floodOpacity` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feflood.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feflood.common"></a>`common` | `common` |  |
| <a name="con-fegaussianblur"></a>`FeGaussianBlur` | `{in1 : string option, stdDeviation : real * real option, edgeMode : string option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fegaussianblur.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fegaussianblur.stddeviation"></a>`stdDeviation` | `real * real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fegaussianblur.edgemode"></a>`edgeMode` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fegaussianblur.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fegaussianblur.common"></a>`common` | `common` |  |
| <a name="con-feimage"></a>`FeImage` | `{href : string option, preserveAspectRatio : preserve_aspect_ratio option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feimage.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feimage.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feimage.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feimage.common"></a>`common` | `common` |  |
| <a name="con-femerge"></a>`FeMerge` | `{nodes : string list, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femerge.nodes"></a>`nodes` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femerge.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femerge.common"></a>`common` | `common` |  |
| <a name="con-femorphology"></a>`FeMorphology` | `{in1 : string option, operator : string, radius : real * real option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femorphology.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femorphology.operator"></a>`operator` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femorphology.radius"></a>`radius` | `real * real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femorphology.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-femorphology.common"></a>`common` | `common` |  |
| <a name="con-feoffset"></a>`FeOffset` | `{in1 : string option, dx : real option, dy : real option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feoffset.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feoffset.dx"></a>`dx` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feoffset.dy"></a>`dy` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feoffset.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feoffset.common"></a>`common` | `common` |  |
| <a name="con-fespecularlighting"></a>`FeSpecularLighting` | `{in1 : string option, surfaceScale : real option, specularConstant : real option, specularExponent : real option, light : Xml.element option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.surfacescale"></a>`surfaceScale` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.specularconstant"></a>`specularConstant` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.specularexponent"></a>`specularExponent` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.light"></a>`light` | `Xml.element option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fespecularlighting.common"></a>`common` | `common` |  |
| <a name="con-fetile"></a>`FeTile` | `{in1 : string option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fetile.in1"></a>`in1` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fetile.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fetile.common"></a>`common` | `common` |  |
| <a name="con-feturbulence"></a>`FeTurbulence` | `{baseFrequency : real * real option, numOctaves : int option, seed : real option, turbType : string option, result : string option, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feturbulence.basefrequency"></a>`baseFrequency` | `real * real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feturbulence.numoctaves"></a>`numOctaves` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feturbulence.seed"></a>`seed` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feturbulence.turbtype"></a>`turbType` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feturbulence.result"></a>`result` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feturbulence.common"></a>`common` | `common` |  |
| <a name="con-feraw"></a>`FeRaw` | `Xml.element` |  |

### <a name="type-animation_kind"></a>`animation_kind`

```sml
datatype animation_kind =
    Animate | SetAnim | AnimateMotion | AnimateTransform | AnimateColor
```

Declarative SMIL / SVG Animations element tag kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-animate"></a>`Animate` |  |  |
| <a name="con-setanim"></a>`SetAnim` |  |  |
| <a name="con-animatemotion"></a>`AnimateMotion` |  |  |
| <a name="con-animatetransform"></a>`AnimateTransform` |  |  |
| <a name="con-animatecolor"></a>`AnimateColor` |  |  |

### <a name="type-animation"></a>`animation`

```sml
type animation = {
  kind : animation_kind,
  attributeName : string option,
  fromVal : string option,
  toVal : string option,
  values : string option,
  dur : string option,
  beginSpec : string option,
  repeatCount : string option,
  fillMode : string option,
  extraXml : Xml.element
}
```

Declarative SMIL animation element retaining extra XML attributes and child nodes in `extraXml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-animation.kind"></a>`kind` | `animation_kind` |  |
| <a name="fld-animation.attributename"></a>`attributeName` | `string option` |  |
| <a name="fld-animation.fromval"></a>`fromVal` | `string option` |  |
| <a name="fld-animation.toval"></a>`toVal` | `string option` |  |
| <a name="fld-animation.values"></a>`values` | `string option` |  |
| <a name="fld-animation.dur"></a>`dur` | `string option` |  |
| <a name="fld-animation.beginspec"></a>`beginSpec` | `string option` |  |
| <a name="fld-animation.repeatcount"></a>`repeatCount` | `string option` |  |
| <a name="fld-animation.fillmode"></a>`fillMode` | `string option` |  |
| <a name="fld-animation.extraxml"></a>`extraXml` | `Xml.element` |  |

### <a name="type-text_child"></a>`text_child`

```sml
datatype text_child =
    TextChars of string
  | TSpan of {
      x : CssValue.length list, y : CssValue.length list,
      dx : CssValue.length list, dy : CssValue.length list,
      rotate : real list,
      common : common,
      children : text_child list
    }
  | TextPath of {
      href : string option,
      path : SvgPath.t option,
      startOffset : CssValue.length option,
      side : string option,
      common : common,
      children : text_child list
    }
  | TextAnchor of {
      href : string option,
      target : string option,
      common : common,
      children : text_child list
    }
  | TextRaw of Xml.node
```

Mixed-content child node inside `<text>`, `<tspan>`, `<textPath>`, or text `<a>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textchars"></a>`TextChars` | `string` |  |
| <a name="con-tspan"></a>`TSpan` | `{ x : CssValue.length list, y : CssValue.length list, dx : CssValue.length list, dy : CssValue.length list, rotate : real list, common : common, children : text_child list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.x"></a>`x` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.y"></a>`y` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.dx"></a>`dx` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.dy"></a>`dy` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.rotate"></a>`rotate` | `real list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tspan.children"></a>`children` | `text_child list` |  |
| <a name="con-textpath"></a>`TextPath` | `{ href : string option, path : SvgPath.t option, startOffset : CssValue.length option, side : string option, common : common, children : text_child list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textpath.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textpath.path"></a>`path` | `SvgPath.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textpath.startoffset"></a>`startOffset` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textpath.side"></a>`side` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textpath.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textpath.children"></a>`children` | `text_child list` |  |
| <a name="con-textanchor"></a>`TextAnchor` | `{ href : string option, target : string option, common : common, children : text_child list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textanchor.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textanchor.target"></a>`target` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textanchor.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textanchor.children"></a>`children` | `text_child list` |  |
| <a name="con-textraw"></a>`TextRaw` | `Xml.node` |  |

## Core SVG tree and document types

### <a name="type-node"></a>`node`

```sml
datatype node =
    SvgEl of {
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      common : common,
      children : node list
    }
  | Group of {common : common, children : node list}
  | Defs of {common : common, children : node list}
  | Symbol of {
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      refX : ref_coord option, refY : ref_coord option,
      width : CssValue.length option, height : CssValue.length option,
      common : common,
      children : node list
    }
  | Use of {
      href : string,
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      common : common
    }
  | Switch of {common : common, children : node list}
  | Anchor of {
      href : string option,
      target : string option,
      download : string option,
      rel : string option,
      common : common,
      children : node list
    }
  | Shape of {shape : shape, common : common, children : node list}
  | Text of {
      x : CssValue.length list, y : CssValue.length list,
      dx : CssValue.length list, dy : CssValue.length list,
      rotate : real list,
      textLength : CssValue.length option,
      common : common,
      children : text_child list
    }
  | Image of {
      href : string option,
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      preserveAspectRatio : preserve_aspect_ratio option,
      common : common
    }
  | ForeignObject of {
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      common : common,
      xmlChildren : Xml.node list
    }
  | LinearGradient of {
      x1 : CssValue.length option, y1 : CssValue.length option,
      x2 : CssValue.length option, y2 : CssValue.length option,
      gradientUnits : coord_units option,
      gradientTransform : SvgTransform.t,
      spreadMethod : spread_method option,
      href : string option,
      common : common,
      stops : gradient_stop list
    }
  | RadialGradient of {
      cx : CssValue.length option, cy : CssValue.length option,
      r : CssValue.length option,
      fx : CssValue.length option, fy : CssValue.length option,
      fr : CssValue.length option,
      gradientUnits : coord_units option,
      gradientTransform : SvgTransform.t,
      spreadMethod : spread_method option,
      href : string option,
      common : common,
      stops : gradient_stop list
    }
  | Pattern of {
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      patternUnits : coord_units option,
      patternContentUnits : coord_units option,
      patternTransform : SvgTransform.t,
      href : string option,
      common : common,
      children : node list
    }
  | ClipPath of {
      clipPathUnits : coord_units option,
      common : common,
      children : node list
    }
  | Mask of {
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      maskUnits : coord_units option,
      maskContentUnits : coord_units option,
      maskType : mask_type option,
      common : common,
      children : node list
    }
  | Marker of {
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      refX : ref_coord option, refY : ref_coord option,
      markerWidth : CssValue.length option, markerHeight : CssValue.length option,
      markerUnits : string option,
      orient : marker_orient option,
      common : common,
      children : node list
    }
  | Filter of {
      x : CssValue.length option, y : CssValue.length option,
      width : CssValue.length option, height : CssValue.length option,
      filterUnits : coord_units option,
      primitiveUnits : coord_units option,
      common : common,
      primitives : filter_primitive list
    }
  | StyleSheet of {
      media : string option,
      cssType : string option,
      rawText : string,
      sheet : CssSheet.t,
      common : common
    }
  | Title of {text : string, common : common}
  | Desc of {text : string, common : common}
  | Metadata of {xmlChildren : Xml.node list, common : common}
  | View of {
      viewBox : view_box option,
      preserveAspectRatio : preserve_aspect_ratio option,
      common : common
    }
  | Anim of animation
  | RawElement of Xml.element
  | Comment of string
  | PI of {target : string, data : string}
```

A typed SVG DOM element, comment, processing instruction, or preserved [`RawElement`](#con-rawelement).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-svgel"></a>`SvgEl` | `{ x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, viewBox : view_box option, preserveAspectRatio : preserve_aspect_ratio option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.viewbox"></a>`viewBox` | `view_box option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-svgel.children"></a>`children` | `node list` |  |
| <a name="con-group"></a>`Group` | `{common : common, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-group.children"></a>`children` | `node list` |  |
| <a name="con-defs"></a>`Defs` | `{common : common, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-defs.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-defs.children"></a>`children` | `node list` |  |
| <a name="con-symbol"></a>`Symbol` | `{ viewBox : view_box option, preserveAspectRatio : preserve_aspect_ratio option, refX : ref_coord option, refY : ref_coord option, width : CssValue.length option, height : CssValue.length option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.viewbox"></a>`viewBox` | `view_box option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.refx"></a>`refX` | `ref_coord option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.refy"></a>`refY` | `ref_coord option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-symbol.children"></a>`children` | `node list` |  |
| <a name="con-use"></a>`Use` | `{ href : string, x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, common : common }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-use.href"></a>`href` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-use.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-use.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-use.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-use.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-use.common"></a>`common` | `common` |  |
| <a name="con-switch"></a>`Switch` | `{common : common, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switch.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switch.children"></a>`children` | `node list` |  |
| <a name="con-anchor"></a>`Anchor` | `{ href : string option, target : string option, download : string option, rel : string option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anchor.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anchor.target"></a>`target` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anchor.download"></a>`download` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anchor.rel"></a>`rel` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anchor.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anchor.children"></a>`children` | `node list` |  |
| <a name="con-shape"></a>`Shape` | `{shape : shape, common : common, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.shape"></a>`shape` | `shape` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shape.children"></a>`children` | `node list` |  |
| <a name="con-text"></a>`Text` | `{ x : CssValue.length list, y : CssValue.length list, dx : CssValue.length list, dy : CssValue.length list, rotate : real list, textLength : CssValue.length option, common : common, children : text_child list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.x"></a>`x` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.y"></a>`y` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.dx"></a>`dx` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.dy"></a>`dy` | `CssValue.length list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.rotate"></a>`rotate` | `real list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.textlength"></a>`textLength` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.children"></a>`children` | `text_child list` |  |
| <a name="con-image"></a>`Image` | `{ href : string option, x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, preserveAspectRatio : preserve_aspect_ratio option, common : common }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.common"></a>`common` | `common` |  |
| <a name="con-foreignobject"></a>`ForeignObject` | `{ x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, common : common, xmlChildren : Xml.node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-foreignobject.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-foreignobject.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-foreignobject.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-foreignobject.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-foreignobject.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-foreignobject.xmlchildren"></a>`xmlChildren` | `Xml.node list` |  |
| <a name="con-lineargradient"></a>`LinearGradient` | `{ x1 : CssValue.length option, y1 : CssValue.length option, x2 : CssValue.length option, y2 : CssValue.length option, gradientUnits : coord_units option, gradientTransform : SvgTransform.t, spreadMethod : spread_method option, href : string option, common : common, stops : gradient_stop list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.x1"></a>`x1` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.y1"></a>`y1` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.x2"></a>`x2` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.y2"></a>`y2` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.gradientunits"></a>`gradientUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.gradienttransform"></a>`gradientTransform` | `SvgTransform.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.spreadmethod"></a>`spreadMethod` | `spread_method option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.stops"></a>`stops` | `gradient_stop list` |  |
| <a name="con-radialgradient"></a>`RadialGradient` | `{ cx : CssValue.length option, cy : CssValue.length option, r : CssValue.length option, fx : CssValue.length option, fy : CssValue.length option, fr : CssValue.length option, gradientUnits : coord_units option, gradientTransform : SvgTransform.t, spreadMethod : spread_method option, href : string option, common : common, stops : gradient_stop list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.cx"></a>`cx` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.cy"></a>`cy` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.r"></a>`r` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.fx"></a>`fx` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.fy"></a>`fy` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.fr"></a>`fr` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.gradientunits"></a>`gradientUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.gradienttransform"></a>`gradientTransform` | `SvgTransform.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.spreadmethod"></a>`spreadMethod` | `spread_method option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.stops"></a>`stops` | `gradient_stop list` |  |
| <a name="con-pattern"></a>`Pattern` | `{ x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, viewBox : view_box option, preserveAspectRatio : preserve_aspect_ratio option, patternUnits : coord_units option, patternContentUnits : coord_units option, patternTransform : SvgTransform.t, href : string option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.viewbox"></a>`viewBox` | `view_box option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.patternunits"></a>`patternUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.patterncontentunits"></a>`patternContentUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.patterntransform"></a>`patternTransform` | `SvgTransform.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.href"></a>`href` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pattern.children"></a>`children` | `node list` |  |
| <a name="con-clippath"></a>`ClipPath` | `{ clipPathUnits : coord_units option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clippath.clippathunits"></a>`clipPathUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clippath.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clippath.children"></a>`children` | `node list` |  |
| <a name="con-mask"></a>`Mask` | `{ x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, maskUnits : coord_units option, maskContentUnits : coord_units option, maskType : mask_type option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.maskunits"></a>`maskUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.maskcontentunits"></a>`maskContentUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.masktype"></a>`maskType` | `mask_type option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.children"></a>`children` | `node list` |  |
| <a name="con-marker"></a>`Marker` | `{ viewBox : view_box option, preserveAspectRatio : preserve_aspect_ratio option, refX : ref_coord option, refY : ref_coord option, markerWidth : CssValue.length option, markerHeight : CssValue.length option, markerUnits : string option, orient : marker_orient option, common : common, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.viewbox"></a>`viewBox` | `view_box option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.refx"></a>`refX` | `ref_coord option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.refy"></a>`refY` | `ref_coord option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.markerwidth"></a>`markerWidth` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.markerheight"></a>`markerHeight` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.markerunits"></a>`markerUnits` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.orient"></a>`orient` | `marker_orient option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-marker.children"></a>`children` | `node list` |  |
| <a name="con-filter"></a>`Filter` | `{ x : CssValue.length option, y : CssValue.length option, width : CssValue.length option, height : CssValue.length option, filterUnits : coord_units option, primitiveUnits : coord_units option, common : common, primitives : filter_primitive list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.x"></a>`x` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.y"></a>`y` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.width"></a>`width` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.height"></a>`height` | `CssValue.length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.filterunits"></a>`filterUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.primitiveunits"></a>`primitiveUnits` | `coord_units option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.common"></a>`common` | `common` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filter.primitives"></a>`primitives` | `filter_primitive list` |  |
| <a name="con-stylesheet"></a>`StyleSheet` | `{ media : string option, cssType : string option, rawText : string, sheet : CssSheet.t, common : common }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stylesheet.media"></a>`media` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stylesheet.csstype"></a>`cssType` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stylesheet.rawtext"></a>`rawText` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stylesheet.sheet"></a>`sheet` | `CssSheet.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stylesheet.common"></a>`common` | `common` |  |
| <a name="con-title"></a>`Title` | `{text : string, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-title.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-title.common"></a>`common` | `common` |  |
| <a name="con-desc"></a>`Desc` | `{text : string, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-desc.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-desc.common"></a>`common` | `common` |  |
| <a name="con-metadata"></a>`Metadata` | `{xmlChildren : Xml.node list, common : common}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metadata.xmlchildren"></a>`xmlChildren` | `Xml.node list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metadata.common"></a>`common` | `common` |  |
| <a name="con-view"></a>`View` | `{ viewBox : view_box option, preserveAspectRatio : preserve_aspect_ratio option, common : common }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-view.viewbox"></a>`viewBox` | `view_box option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-view.preserveaspectratio"></a>`preserveAspectRatio` | `preserve_aspect_ratio option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-view.common"></a>`common` | `common` |  |
| <a name="con-anim"></a>`Anim` | `animation` |  |
| <a name="con-rawelement"></a>`RawElement` | `Xml.element` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-pi"></a>`PI` | `{target : string, data : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pi.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pi.data"></a>`data` | `string` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  profile : profile,
  baseUri : Uri.t option,
  prolog : Xml.prolog_item list,
  root : {
    width : CssValue.length option,
    height : CssValue.length option,
    viewBox : view_box option,
    preserveAspectRatio : preserve_aspect_ratio option,
    namespaces : XmlStream.ns_decl list,
    common : common,
    children : node list
  },
  epilog : Xml.prolog_item list
}
```

A complete in-memory SVG document including prolog, root `<svg>`, and epilog.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.profile"></a>`profile` | `profile` |  |
| <a name="fld-document.baseuri"></a>`baseUri` | `Uri.t option` |  |
| <a name="fld-document.prolog"></a>`prolog` | `Xml.prolog_item list` |  |
| <a name="fld-document.root"></a>`root` | `{ width : CssValue.length option, height : CssValue.length option, viewBox : view_box option, preserveAspectRatio : preserve_aspect_ratio option, namespaces : XmlStream.ns_decl list, common : common, children : node list }` |  |
| <a name="fld-document.epilog"></a>`epilog` | `Xml.prolog_item list` |  |

## Constants, exceptions, and configuration

### <a name="val-svgnamespace"></a>`svgNamespace`

```sml
val svgNamespace : string
```

The W3C SVG namespace URI (`"http://www.w3.org/2000/svg"`).

**Example** `svgNamespace = "http://www.w3.org/2000/svg"`

### <a name="exn-svgerror"></a>`SvgError`

```sml
exception SvgError of {code : string, message : string}
```

Raised on invalid SVG root elements, malformed SVG microsyntax, `.svgz` errors, or non-finite output numbers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svgerror.code"></a>`code` | `string` |  |
| <a name="fld-svgerror.message"></a>`message` | `string` |  |

### <a name="type-parse_config"></a>`parse_config`

```sml
type parse_config = {
  profile : profile,
  xmlConfig : XmlConfig.config,
  allowSvgz : bool,
  maxDecompressedBytes : int option
}
```

Configuration for reading `.svg` and `.svgz` inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_config.profile"></a>`profile` | `profile` |  |
| <a name="fld-parse_config.xmlconfig"></a>`xmlConfig` | `XmlConfig.config` |  |
| <a name="fld-parse_config.allowsvgz"></a>`allowSvgz` | `bool` |  |
| <a name="fld-parse_config.maxdecompressedbytes"></a>`maxDecompressedBytes` | `int option` |  |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  profile : profile,
  precision : int,
  writeXmlDecl : bool,
  pretty : bool,
  prettyWidth : int,
  compactPaths : bool,
  gzipLevel : Deflate.level
}
```

Configuration for serializing `.svg` XML, pretty XML, and `.svgz` streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.profile"></a>`profile` | `profile` |  |
| <a name="fld-write_config.precision"></a>`precision` | `int` |  |
| <a name="fld-write_config.writexmldecl"></a>`writeXmlDecl` | `bool` |  |
| <a name="fld-write_config.pretty"></a>`pretty` | `bool` |  |
| <a name="fld-write_config.prettywidth"></a>`prettyWidth` | `int` |  |
| <a name="fld-write_config.compactpaths"></a>`compactPaths` | `bool` |  |
| <a name="fld-write_config.gziplevel"></a>`gzipLevel` | `Deflate.level` |  |

### <a name="val-defaultparseconfig"></a>`defaultParseConfig`

```sml
val defaultParseConfig : parse_config
```

Default parse configuration: [`Auto`](#con-auto) profile, [`XmlConfig.default`](../../xml/sig/XML_CONFIG.md#val-default), `.svgz` enabled, 64 MiB cap.

**Example** `#allowSvgz defaultParseConfig andalso #maxDecompressedBytes defaultParseConfig = SOME (64 * 1024 * 1024)`

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

Default write configuration: [`Svg2`](#con-svg2) profile, 6-digit precision, compact XML, default DEFLATE level.

**Example** `#profile defaultWriteConfig = Svg2 andalso #precision defaultWriteConfig = 6`

## Reading (.svg and transparent .svgz)

### <a name="val-fromxml"></a>`fromXml`

```sml
val fromXml : parse_config -> Xml.document -> document
```

`fromXml cfg xmlDoc` lifts a parsed [`Xml.document`](../../xml/sig/XML.md#type-document) into a typed SVG [`document`](#type-document) under `cfg`.

Accepts both `href` and `xlink:href`, giving bare `href` precedence per
SVG 2 section 5.12.

**Raises** [`SvgError`](#exn-svgerror) with code `"SVG-NOT-ROOT"` if the root element is not
`<svg>`, or on malformed path or transform attributes.

**Example** `List.length (#children (#root (fromXml defaultParseConfig (Xml.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"10\" height=\"5\"/></svg>")))) = 1`

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse s` parses a UTF-8 SVG document string `s` using [`defaultParseConfig`](#val-defaultparseconfig).

**Raises** [`SvgError`](#exn-svgerror) on malformed XML, non-`<svg>` root, or invalid path/transform syntax.

**Example** `List.length (#children (#root (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><circle r=\"4\"/></svg>"))) = 1`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : parse_config -> string -> document
```

`parseWith cfg s` parses a UTF-8 SVG document string `s` using `cfg`.

**Raises** [`SvgError`](#exn-svgerror) on malformed XML, non-`<svg>` root, or invalid path/transform syntax.

**Example** `#profile (parseWith defaultParseConfig "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\"/>") = Svg1_1`

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : parse_config -> Word8Vector.vector -> document
```

`parseBytes cfg bytes` parses raw `.svg` or GZIP-compressed `.svgz` bytes under `cfg`.

Transparently detects RFC 1952 GZIP magic bytes via [`Gzip.isGzip`](../../compress/sig/GZIP.md#val-isgzip) and
inflates under `#maxDecompressedBytes cfg` when `#allowSvgz cfg` is `true`.

**Raises** [`SvgError`](#exn-svgerror) with `"SVGZ-DISALLOWED"` if GZIP input is disabled,
`"SVGZ-DECOMPRESS"` on decompression or output-limit failure, or on
invalid XML/SVG content.

**Example** `let val d = parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"8\" height=\"4\"/></svg>" in List.length (#children (#root (parseBytes defaultParseConfig (toSvgz defaultWriteConfig d)))) = 1 end`

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : parse_config -> string -> document
```

`parseFile cfg path` reads and parses an `.svg` or `.svgz` file at `path` under `cfg`.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be read, or [`SvgError`](#exn-svgerror) on `.svgz`,
XML, or SVG syntax errors.

## Writing (.svg XML, pretty XML, and deterministic .svgz)

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : write_config -> document -> Xml.document
```

`toXml cfg doc` converts `doc` into an [`Xml.document`](../../xml/sig/XML.md#type-document) honoring `#profile cfg` and `#precision cfg`.

In [`Svg1_1`](#con-svg1_1) mode, emits `version="1.1"`, writes `xlink:href`, automatically
declares `xmlns:xlink` whenever any `xlink:*` attribute appears, and
downgrades translucent colors into `#rrggbb` plus `*-opacity`.

**Raises** [`SvgError`](#exn-svgerror) with code `"NON-FINITE-NUMBER"` if any coordinate or
numeric attribute in `doc` is `NaN` or infinite.

**Example** `#localName (#name (#root (toXml defaultWriteConfig (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"/>")))) = "svg"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : document -> string
```

`toString doc` serializes `doc` as compact SVG 2 XML using [`defaultWriteConfig`](#val-defaultwriteconfig).

**Raises** [`SvgError`](#exn-svgerror) if any numeric value in `doc` is non-finite.

**Example** `List.length (#children (#root (parse (toString (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><line x1=\"0\" y1=\"0\" x2=\"10\" y2=\"10\"/></svg>"))))) = 1`

### <a name="val-write"></a>`write`

```sml
val write : write_config -> document -> string
```

`write cfg doc` serializes `doc` as compact or pretty-printed XML according to `cfg`.

**Raises** [`SvgError`](#exn-svgerror) if any numeric value in `doc` is non-finite.

**Example** `String.isPrefix "<?xml " (write {profile = Svg2, precision = 6, writeXmlDecl = true, pretty = false, prettyWidth = 80, compactPaths = false, gzipLevel = Deflate.Default} (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"/>"))`

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> document -> string
```

`pretty width doc` pretty-prints `doc` to target column `width`, preserving `<text>` and `xml:space="preserve"` whitespace.

**Raises** [`SvgError`](#exn-svgerror) if any numeric value in `doc` is non-finite.

**Example** `List.length (#children (#root (parse (pretty 80 (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><g><rect width=\"5\" height=\"5\"/></g></svg>"))))) = 1`

### <a name="val-tosvgz"></a>`toSvgz`

```sml
val toSvgz : write_config -> document -> Word8Vector.vector
```

`toSvgz cfg doc` encodes `doc` to UTF-8 XML and compresses it into a deterministic RFC 1952 `.svgz` stream.

Uses [`Gzip.defaultHeader`](../../compress/sig/GZIP.md#val-defaultheader) (`mtime = 0`, `os = 255`) so repeated calls on
equal documents yield byte-for-byte identical output.

**Raises** [`SvgError`](#exn-svgerror) if any numeric value in `doc` is non-finite.

**Example** `Gzip.isGzip (toSvgz defaultWriteConfig (parse "<svg xmlns=\"http://www.w3.org/2000/svg\"/>"))`

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_config -> string * document -> unit
```

`writeFile cfg (path, doc)` writes serialized XML of `doc` to `path` under `cfg`.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be written, or [`SvgError`](#exn-svgerror) if any
numeric value in `doc` is non-finite.

### <a name="val-writesvgzfile"></a>`writeSvgzFile`

```sml
val writeSvgzFile : write_config -> string * document -> unit
```

`writeSvgzFile cfg (path, doc)` writes deterministic `.svgz` bytes of `doc` to `path` under `cfg`.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be written, or [`SvgError`](#exn-svgerror) if any
numeric value in `doc` is non-finite.

---

<sub>Generated by runedoc from lib/svg/svg\_sig.sml; do not edit.</sub>
