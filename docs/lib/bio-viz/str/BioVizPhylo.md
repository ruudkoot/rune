# structure BioVizPhylo

[Bio Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioVizPhylo**

|  |  |
| --- | --- |
| Signature | [`BIO_VIZ_PHYLO`](../sig/BIO_VIZ_PHYLO.md) |
| Status | required |
| Members | 7 |
| Tests | not listed |
| Source | [lib/bio/viz/bio\_viz\_phylo.sml](../../../../lib/bio/viz/bio_viz_phylo.sml) |

## Synopsis

```sml
structure BioVizPhylo :> BIO_VIZ_PHYLO
```

## Members

What each means is on [`BIO_VIZ_PHYLO`](../sig/BIO_VIZ_PHYLO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`clade_highlight`](../sig/BIO_VIZ_PHYLO.md#type-clade_highlight) | `{fill : Color.t, label : string option, nodeId : int}` |
| type | [`config`](../sig/BIO_VIZ_PHYLO.md#type-config) | `{collapsedNodes : (int * string) list, heightPt : real, highlights : clade_highlight list, layout : layout, minSupportToShow : real, showScaleBar : bool, showSupport : bool, showTipLabels : bool, theme : {base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, branchStroke : Color.t, cdsFill : Color.t, cladePalette : Color.t vector, exonFill : Color.t, indelStroke : Color.t, intronStroke : Color.t, minusStrandFill : Color.t, mismatchFill : Color.t, nucleotideColor : char -> Color.t, plusStrandFill : Color.t, proteinColor : BioVizTheme.protein_palette -> char -> Color.t, qualColor : int -> Color.t, utrFill : Color.t}, tipColors : (string * Color.t) list, title : string option, useBranchLengths : bool, widthPt : real}` |
| datatype | [`layout`](../sig/BIO_VIZ_PHYLO.md#type-layout) | `Rectangular` &#124; `Slanted` &#124; `Circular` &#124; `Fan` |
| val | [`defaultConfig`](../sig/BIO_VIZ_PHYLO.md#val-defaultconfig) | `config` |
| val | [`toDraw`](../sig/BIO_VIZ_PHYLO.md#val-todraw) | `FontBook.t * config * {name : string option, root : BioPhylo.node, rooted : bool} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toPanel`](../sig/BIO_VIZ_PHYLO.md#val-topanel) | `config * {name : string option, root : BioPhylo.node, rooted : bool} -> VizFigure.panel` |
| val | [`toSvg`](../sig/BIO_VIZ_PHYLO.md#val-tosvg) | `FontBook.t * config * {name : string option, root : BioPhylo.node, rooted : bool} -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |

---

<sub>Generated by runedoc from lib/bio/viz/bio\_viz\_phylo.sml; do not edit.</sub>
