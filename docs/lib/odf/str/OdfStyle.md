# structure OdfStyle

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfStyle**

|  |  |
| --- | --- |
| Signature | [`ODF_STYLE`](../sig/ODF_STYLE.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/odf/odf\_style.sml](../../../../lib/odf/odf_style.sml) |

## Synopsis

```sml
structure OdfStyle :> ODF_STYLE
```

ODF Part 3 sections 16-20 Style Registry and Inheritance Cascade
(docs/plans/lib/odf.md, M4).

## Members

What each means is on [`ODF_STYLE`](../sig/ODF_STYLE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`master_page`](../sig/ODF_STYLE.md#type-master_page) | `{footerXml : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, headerXml : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, name : string, nextStyleName : string option, pageLayoutName : string option}` |
| type | [`page_layout`](../sig/ODF_STYLE.md#type-page_layout) | `{heightMm : real, landscape : bool, marginBottomMm : real, marginLeftMm : real, marginRightMm : real, marginTopMm : real, name : string, widthMm : real}` |
| type | [`para_props`](../sig/ODF_STYLE.md#type-para_props) | `{align : string option, backgroundColor : Color.t option, breakBefore : string option, keepWithNext : bool option, lineHeight : string option, marginBottomPt : real option, marginLeftPt : real option, marginRightPt : real option, marginTopPt : real option, textIndentPt : real option}` |
| type | [`style_def`](../sig/ODF_STYLE.md#type-style_def) | `{dataStyleName : string option, displayName : string option, family : style_family, isAutomatic : bool, isDefault : bool, masterPageName : string option, name : string, paraProps : para_props, parentStyleName : string option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, textProps : text_props}` |
| datatype | [`style_family`](../sig/ODF_STYLE.md#type-style_family) | `FamParagraph` &#124; `FamText` &#124; `FamSection` &#124; `FamTable` &#124; `FamTableColumn` &#124; `FamTableRow` &#124; `FamTableCell` &#124; `FamGraphic` &#124; `FamPresentation` &#124; `FamDrawingPage` &#124; `FamChart` &#124; `FamRuby` &#124; `FamOther` |
| type | [`style_sheet`](../sig/ODF_STYLE.md#type-style_sheet) | *a type of its own* |
| type | [`text_props`](../sig/ODF_STYLE.md#type-text_props) | `{backgroundColor : Color.t option, bold : bool option, color : Color.t option, country : string option, fontName : string option, fontSizePt : real option, italic : bool option, language : string option, strike : string option, underline : string option}` |
| val | [`emptyParaProps`](../sig/ODF_STYLE.md#val-emptyparaprops) | `para_props` |
| val | [`emptyStyleSheet`](../sig/ODF_STYLE.md#val-emptystylesheet) | `style_sheet` |
| val | [`emptyTextProps`](../sig/ODF_STYLE.md#val-emptytextprops) | `text_props` |
| val | [`familyToString`](../sig/ODF_STYLE.md#val-familytostring) | `style_family -> string` |
| val | [`findStyle`](../sig/ODF_STYLE.md#val-findstyle) | `style_sheet * style_family * string -> style_def option` |
| val | [`masterPages`](../sig/ODF_STYLE.md#val-masterpages) | `style_sheet -> master_page list` |
| val | [`pageLayouts`](../sig/ODF_STYLE.md#val-pagelayouts) | `style_sheet -> page_layout list` |
| val | [`parseStyleSheet`](../sig/ODF_STYLE.md#val-parsestylesheet) | `{contentXml : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option, stylesXml : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} -> style_sheet` |
| val | [`resolveParaProps`](../sig/ODF_STYLE.md#val-resolveparaprops) | `style_sheet * string option -> para_props` |
| val | [`resolveTextProps`](../sig/ODF_STYLE.md#val-resolvetextprops) | `style_sheet * style_family * string option -> text_props` |

---

<sub>Generated by runedoc from lib/odf/odf\_style.sml; do not edit.</sub>
