# structure ChemDepict

[Molecular Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemDepict**

|  |  |
| --- | --- |
| Signature | [`CHEM_DEPICT`](../sig/CHEM_DEPICT.md) |
| Status | required |
| Members | 9 |
| Tests | not listed |
| Source | [lib/chem/draw/chem\_depict.sml](../../../../lib/chem/draw/chem_depict.sml) |

## Synopsis

```sml
structure ChemDepict :> CHEM_DEPICT
```

Publication-grade 2D skeletal chemical depiction over Draw, SvgDraw, and VizFigure.

## Members

What each means is on [`CHEM_DEPICT`](../sig/CHEM_DEPICT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`highlight`](../sig/CHEM_DEPICT.md#type-highlight) | `{atoms : (int * Color.t) list, bonds : (int * Color.t) list, haloRadiusPt : real}` |
| type | [`options`](../sig/CHEM_DEPICT.md#type-options) | `{atomLabels : (int * string) list, heightPt : real, highlight : highlight option, kekule : bool, showAtomIndices : bool, showExplicitH : bool, theme : {background : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, bondColor : Color.t, bondWidthPt : real, colorByElement : bool, doubleBondOffsetPt : real, fontSizePt : real, foreground : Color.t, name : string, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}, wedgeWidthPt : real}, widthPt : real}` |
| val | [`defaultOptions`](../sig/CHEM_DEPICT.md#val-defaultoptions) | `options` |
| val | [`gridToDraw`](../sig/CHEM_DEPICT.md#val-gridtodraw) | `FontBook.t * {cellHeightPt : real, cellWidthPt : real, cols : int, gapPt : real, theme : {background : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, bondColor : Color.t, bondWidthPt : real, colorByElement : bool, doubleBondOffsetPt : real, fontSizePt : real, foreground : Color.t, name : string, paddingPt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}, wedgeWidthPt : real}} -> (string * ChemMol.t) list -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`molToDraw`](../sig/CHEM_DEPICT.md#val-moltodraw) | `FontBook.t * options -> ChemMol.t -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`molToImage`](../sig/CHEM_DEPICT.md#val-moltoimage) | `FontBook.t * options * {dpi : real} -> ChemMol.t -> Image.t` |
| val | [`molToSvg`](../sig/CHEM_DEPICT.md#val-moltosvg) | `FontBook.t * options -> ChemMol.t -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |
| val | [`reactionToDraw`](../sig/CHEM_DEPICT.md#val-reactiontodraw) | `FontBook.t * options -> ChemReaction.reaction -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toPanel`](../sig/CHEM_DEPICT.md#val-topanel) | `options -> ChemMol.t -> VizFigure.panel` |

---

<sub>Generated by runedoc from lib/chem/draw/chem\_depict.sml; do not edit.</sub>
