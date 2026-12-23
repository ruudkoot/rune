# structure NlpVizParse

[NLP and Speech Visualization](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **NlpVizParse**

|  |  |
| --- | --- |
| Signature | [`NLP_VIZ_PARSE`](../sig/NLP_VIZ_PARSE.md) |
| Status | required |
| Members | 10 |
| Tests | not listed |
| Source | [lib/nlp/viz/nlp\_viz\_parse.sml](../../../../lib/nlp/viz/nlp_viz_parse.sml) |

## Synopsis

```sml
structure NlpVizParse :> NLP_VIZ_PARSE
```

Dependency parse arc diagrams (displaCy-style), hierarchical constituency
tree layouts, and Draw/Svg/Image/VizFigure export bridges.

## Members

What each means is on [`NLP_VIZ_PARSE`](../sig/NLP_VIZ_PARSE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dep_config`](../sig/NLP_VIZ_PARSE.md#type-dep_config) | `{book : FontBook.t, compact : bool, sentenceIndex : int, showLemma : bool, showMorph : bool, showPos : bool, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option, widthPt : real option}` |
| type | [`tree_config`](../sig/NLP_VIZ_PARSE.md#type-tree_config) | `{book : FontBook.t, levelGapPt : real, showPosBadge : bool, siblingGapPt : real, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option, widthPt : real option}` |
| val | [`conlluDepToDraw`](../sig/NLP_VIZ_PARSE.md#val-conlludeptodraw) | `dep_config -> {comments : string list, sentId : string option, text : string option, tokens : {deprel : string option, deps : (string * string) list, feats : (string * string) list, form : string, head : int option, id : NlpCorpus.conllu_id, lemma : string option, misc : (string * string) list, upos : string option, xpos : string option} vector} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`constituencyToDraw`](../sig/NLP_VIZ_PARSE.md#val-constituencytodraw) | `tree_config -> NlpParse.tree -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`defaultDepConfig`](../sig/NLP_VIZ_PARSE.md#val-defaultdepconfig) | `FontBook.t -> dep_config` |
| val | [`defaultTreeConfig`](../sig/NLP_VIZ_PARSE.md#val-defaulttreeconfig) | `FontBook.t -> tree_config` |
| val | [`depArcsToDraw`](../sig/NLP_VIZ_PARSE.md#val-deparcstodraw) | `dep_config -> NlpDoc.t -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toImage`](../sig/NLP_VIZ_PARSE.md#val-toimage) | `{dpi : real} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real} -> Image.t` |
| val | [`toPanel`](../sig/NLP_VIZ_PARSE.md#val-topanel) | `{background : Color.t option, heightPt : real, root : Draw.node, widthPt : real} -> VizFigure.panel` |
| val | [`toSvg`](../sig/NLP_VIZ_PARSE.md#val-tosvg) | `{background : Color.t option, heightPt : real, root : Draw.node, widthPt : real} -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |

---

<sub>Generated by runedoc from lib/nlp/viz/nlp\_viz\_parse.sml; do not edit.</sub>
