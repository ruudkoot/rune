# structure OdfMath

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfMath**

|  |  |
| --- | --- |
| Signature | [`ODF_MATH`](../sig/ODF_MATH.md) |
| Status | required |
| Members | 9 |
| Tests | not listed |
| Source | [lib/odf/odf\_math.sml](../../../../lib/odf/odf_math.sml) |

## Synopsis

```sml
structure OdfMath :> ODF_MATH
```

W3C MathML 2.0/3.0 Presentation Markup codec for ODF delegated onto
lib/mathml (docs/plans/lib/odf.md, M4; docs/plans/lib/mathml.md, M10).

## Members

What each means is on [`ODF_MATH`](../sig/ODF_MATH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`mathml`](../sig/ODF_MATH.md#type-mathml) | `Mi` &#124; `Mn` &#124; `Mo` &#124; `Mtext` &#124; `Mspace` &#124; `Mrow` &#124; `Mfrac` &#124; `Msqrt` &#124; `Mroot` &#124; `Msub` &#124; `Msup` &#124; `Msubsup` &#124; `Munder` &#124; `Mover` &#124; `Munderover` &#124; `Mfenced` &#124; `Mtable` &#124; `Mstyle` &#124; `MRaw` |
| val | [`fromFontMath`](../sig/ODF_MATH.md#val-fromfontmath) | `FontMath.math_ast -> mathml` |
| val | [`fromLatex`](../sig/ODF_MATH.md#val-fromlatex) | `string -> mathml` |
| val | [`fromMathml`](../sig/ODF_MATH.md#val-frommathml) | `{altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} -> mathml` |
| val | [`parseDocument`](../sig/ODF_MATH.md#val-parsedocument) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> mathml` |
| val | [`toFontMath`](../sig/ODF_MATH.md#val-tofontmath) | `mathml -> FontMath.math_ast` |
| val | [`toMathml`](../sig/ODF_MATH.md#val-tomathml) | `mathml -> {altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option}` |
| val | [`toPlainText`](../sig/ODF_MATH.md#val-toplaintext) | `mathml -> string` |
| val | [`writeDocument`](../sig/ODF_MATH.md#val-writedocument) | `mathml -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |

---

<sub>Generated by runedoc from lib/odf/odf\_math.sml; do not edit.</sub>
