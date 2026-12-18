# structure OoxmlColor

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlColor**

|  |  |
| --- | --- |
| Signature | [`OOXML_COLOR`](../sig/OOXML_COLOR.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_color.sml](../../../../lib/ooxml/ooxml_color.sml) |

## Synopsis

```sml
structure OoxmlColor :> OOXML_COLOR
```

DrawingML, WordprocessingML, and SpreadsheetML color model, 28 transforms,
Themes, and lib/color bridge (docs/plans/lib/ooxml.md, M4).

## Members

What each means is on [`OOXML_COLOR`](../sig/OOXML_COLOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`color_map`](../sig/OOXML_COLOR.md#type-color_map) | `(scheme_slot * scheme_slot) list` |
| datatype | [`color_spec`](../sig/OOXML_COLOR.md#type-color_spec) | `Srgb` &#124; `Scrgb` &#124; `Hsl` &#124; `Preset` &#124; `System` &#124; `Scheme` &#124; `ExcelIndexed` |
| datatype | [`color_transform`](../sig/OOXML_COLOR.md#type-color_transform) | `Tint` &#124; `Shade` &#124; `Alpha` &#124; `AlphaMod` &#124; `AlphaOff` &#124; `Hue` &#124; `HueMod` &#124; `HueOff` &#124; `Sat` &#124; `SatMod` &#124; `SatOff` &#124; `Lum` &#124; `LumMod` &#124; `LumOff` &#124; `Red` &#124; `RedMod` &#124; `RedOff` &#124; `Green` &#124; `GreenMod` &#124; `GreenOff` &#124; `Blue` &#124; `BlueMod` &#124; `BlueOff` &#124; `Comp` &#124; `Inv` &#124; `Gray` &#124; `Gamma` &#124; `InvGamma` |
| type | [`font_collection`](../sig/OOXML_COLOR.md#type-font_collection) | `{complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}` |
| datatype | [`scheme_slot`](../sig/OOXML_COLOR.md#type-scheme_slot) | `Dk1` &#124; `Lt1` &#124; `Dk2` &#124; `Lt2` &#124; `Accent1` &#124; `Accent2` &#124; `Accent3` &#124; `Accent4` &#124; `Accent5` &#124; `Accent6` &#124; `Hlink` &#124; `FolHlink` &#124; `Bg1` &#124; `Tx1` &#124; `Bg2` &#124; `Tx2` &#124; `PhClr` |
| type | [`theme`](../sig/OOXML_COLOR.md#type-theme) | `{clrSchemeName : string, colors : (scheme_slot * color_spec) list, fontSchemeName : string, majorFont : font_collection, minorFont : font_collection, name : string, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option}` |
| val | [`defaultOfficeTheme`](../sig/OOXML_COLOR.md#val-defaultofficetheme) | `theme` |
| val | [`excelIndexedColor`](../sig/OOXML_COLOR.md#val-excelindexedcolor) | `int -> Color.t option` |
| val | [`parseColorElement`](../sig/OOXML_COLOR.md#val-parsecolorelement) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> color_spec option` |
| val | [`parseTheme`](../sig/OOXML_COLOR.md#val-parsetheme) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> theme` |
| val | [`presetColor`](../sig/OOXML_COLOR.md#val-presetcolor) | `string -> Color.t option` |
| val | [`resolve`](../sig/OOXML_COLOR.md#val-resolve) | `{colorMap : color_map, phClr : Color.t option, theme : theme option} -> color_spec -> Color.t` |
| val | [`writeColorElement`](../sig/OOXML_COLOR.md#val-writecolorelement) | `OoxmlNs.conformance -> color_spec -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| val | [`writeTheme`](../sig/OOXML_COLOR.md#val-writetheme) | `OoxmlNs.conformance -> theme -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_color.sml; do not edit.</sub>
