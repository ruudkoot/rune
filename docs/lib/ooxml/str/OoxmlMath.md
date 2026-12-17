# structure OoxmlMath

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlMath**

|  |  |
| --- | --- |
| Signature | [`OOXML_MATH`](../sig/OOXML_MATH.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_math.sml](../../../../lib/ooxml/ooxml_math.sml) |

## Synopsis

```sml
structure OoxmlMath :> OOXML_MATH
```

ISO/IEC 29500-1 section 22.1 Office Math Markup Language (OMML m:)
with bidirectional FontMath.math\_ast &amp; LaTeX bridge (docs/plans/lib/ooxml.md, M4).

## Members

What each means is on [`OOXML_MATH`](../sig/OOXML_MATH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`frac_type`](../sig/OOXML_MATH.md#type-frac_type) | `BarFrac` &#124; `SkewedFrac` &#124; `LinearFrac` &#124; `NoBarFrac` |
| type | [`math_expr`](../sig/OOXML_MATH.md#type-math_expr) | `{isParagraph : bool, nodes : omml list, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| datatype | [`omml`](../sig/OOXML_MATH.md#type-omml) | `MRun` &#124; `MFrac` &#124; `MRad` &#124; `MNary` &#124; `MSub` &#124; `MSup` &#124; `MSubSup` &#124; `MPre` &#124; `MDelim` &#124; `MMatrix` &#124; `MEqArr` &#124; `MFunc` &#124; `MAcc` &#124; `MBar` &#124; `MBox` &#124; `MBorderBox` &#124; `MGroupChr` &#124; `MLimLow` &#124; `MLimUpp` &#124; `MPhant` &#124; `MRaw` |
| val | [`fromFontMath`](../sig/OOXML_MATH.md#val-fromfontmath) | `{isParagraph : bool} -> FontMath.math_ast -> math_expr` |
| val | [`fromLatex`](../sig/OOXML_MATH.md#val-fromlatex) | `{isParagraph : bool} -> string -> math_expr` |
| val | [`fromMathml`](../sig/OOXML_MATH.md#val-frommathml) | `{altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} -> math_expr` |
| val | [`parseElement`](../sig/OOXML_MATH.md#val-parseelement) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> math_expr option` |
| val | [`toFontMath`](../sig/OOXML_MATH.md#val-tofontmath) | `math_expr -> FontMath.math_ast` |
| val | [`toMathml`](../sig/OOXML_MATH.md#val-tomathml) | `math_expr -> {altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option}` |
| val | [`toPlainText`](../sig/OOXML_MATH.md#val-toplaintext) | `math_expr -> string` |
| val | [`writeElement`](../sig/OOXML_MATH.md#val-writeelement) | `OoxmlNs.conformance -> math_expr -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_math.sml; do not edit.</sub>
