# structure MathmlValidate

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **MathmlValidate**

|  |  |
| --- | --- |
| Signature | [`MATHML_VALIDATE`](../sig/MATHML_VALIDATE.md) |
| Status | required |
| Members | 5 |
| Tests | not listed |
| Source | [lib/mathml/mathml\_validate.sml](../../../../lib/mathml/mathml_validate.sml) |

## Synopsis

```sml
structure MathmlValidate :> MATHML_VALIDATE
```

MathmlValidate: Multi-profile W3C MathML validator combining embedded
RELAX NG schemas (lib/relaxng) with semantic arity, \<share\>, intent/\$arg,
and href checks (docs/plans/lib/mathml.md, M7).

## Members

What each means is on [`MATHML_VALIDATE`](../sig/MATHML_VALIDATE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`diagnostic`](../sig/MATHML_VALIDATE.md#type-diagnostic) | `{code : string, message : string, path : string, severity : severity}` |
| datatype | [`severity`](../sig/MATHML_VALIDATE.md#type-severity) | `Error` &#124; `Warning` |
| val | [`isValid`](../sig/MATHML_VALIDATE.md#val-isvalid) | `MathmlTypes.profile -> {altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} -> bool` |
| val | [`validate`](../sig/MATHML_VALIDATE.md#val-validate) | `MathmlTypes.profile -> {altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} -> diagnostic list` |
| val | [`validateXml`](../sig/MATHML_VALIDATE.md#val-validatexml) | `MathmlTypes.profile -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> diagnostic list` |

---

<sub>Generated by runedoc from lib/mathml/mathml\_validate.sml; do not edit.</sub>
