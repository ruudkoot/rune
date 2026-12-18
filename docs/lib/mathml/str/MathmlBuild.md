# structure MathmlBuild

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **MathmlBuild**

|  |  |
| --- | --- |
| Signature | [`MATHML_BUILD`](../sig/MATHML_BUILD.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/mathml/mathml\_build.sml](../../../../lib/mathml/mathml_build.sml) |

## Synopsis

```sml
structure MathmlBuild :> MATHML_BUILD
```

MathmlBuild: Ergonomic combinator DSL for Presentation, Content, Parallel,
and MathML 4.0 intent authoring (docs/plans/lib/mathml.md, M3).

## Members

What each means is on [`MATHML_BUILD`](../sig/MATHML_BUILD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`capply`](../sig/MATHML_BUILD.md#val-capply) | `MathmlTypes.node * MathmlTypes.node list -> MathmlTypes.node` |
| val | [`cbuiltin`](../sig/MATHML_BUILD.md#val-cbuiltin) | `string -> MathmlTypes.node` |
| val | [`ci`](../sig/MATHML_BUILD.md#val-ci) | `string -> MathmlTypes.node` |
| val | [`cnInt`](../sig/MATHML_BUILD.md#val-cnint) | `IntInf.int -> MathmlTypes.node` |
| val | [`cnReal`](../sig/MATHML_BUILD.md#val-cnreal) | `real -> MathmlTypes.node` |
| val | [`csymbol`](../sig/MATHML_BUILD.md#val-csymbol) | `{cd : string, name : string} -> MathmlTypes.node` |
| val | [`math`](../sig/MATHML_BUILD.md#val-math) | `MathmlTypes.display_mode -> MathmlTypes.node list -> {altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option}` |
| val | [`menclose`](../sig/MATHML_BUILD.md#val-menclose) | `MathmlTypes.enclosure_notation list -> MathmlTypes.node list -> MathmlTypes.node` |
| val | [`mfenced`](../sig/MATHML_BUILD.md#val-mfenced) | `{closeDelim : string, openDelim : string, separators : string} -> MathmlTypes.node list -> MathmlTypes.node` |
| val | [`mfrac`](../sig/MATHML_BUILD.md#val-mfrac) | `MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`mi`](../sig/MATHML_BUILD.md#val-mi) | `string -> MathmlTypes.node` |
| val | [`mn`](../sig/MATHML_BUILD.md#val-mn) | `string -> MathmlTypes.node` |
| val | [`mo`](../sig/MATHML_BUILD.md#val-mo) | `string -> MathmlTypes.node` |
| val | [`mover`](../sig/MATHML_BUILD.md#val-mover) | `MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`mroot`](../sig/MATHML_BUILD.md#val-mroot) | `MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`mrow`](../sig/MATHML_BUILD.md#val-mrow) | `MathmlTypes.node list -> MathmlTypes.node` |
| val | [`mspace`](../sig/MATHML_BUILD.md#val-mspace) | `MathmlTypes.length -> MathmlTypes.node` |
| val | [`msqrt`](../sig/MATHML_BUILD.md#val-msqrt) | `MathmlTypes.node list -> MathmlTypes.node` |
| val | [`msub`](../sig/MATHML_BUILD.md#val-msub) | `MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`msubsup`](../sig/MATHML_BUILD.md#val-msubsup) | `MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`msup`](../sig/MATHML_BUILD.md#val-msup) | `MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`mtable`](../sig/MATHML_BUILD.md#val-mtable) | `MathmlTypes.node list list -> MathmlTypes.node` |
| val | [`mtext`](../sig/MATHML_BUILD.md#val-mtext) | `string -> MathmlTypes.node` |
| val | [`munder`](../sig/MATHML_BUILD.md#val-munder) | `MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`munderover`](../sig/MATHML_BUILD.md#val-munderover) | `MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node` |
| val | [`semantics`](../sig/MATHML_BUILD.md#val-semantics) | `MathmlTypes.node * MathmlTypes.annotation list -> MathmlTypes.node` |
| val | [`withArg`](../sig/MATHML_BUILD.md#val-witharg) | `string -> MathmlTypes.node -> MathmlTypes.node` |
| val | [`withColor`](../sig/MATHML_BUILD.md#val-withcolor) | `string -> MathmlTypes.node -> MathmlTypes.node` |
| val | [`withIntent`](../sig/MATHML_BUILD.md#val-withintent) | `string -> MathmlTypes.node -> MathmlTypes.node` |
| val | [`withVariant`](../sig/MATHML_BUILD.md#val-withvariant) | `MathmlOpDict.math_variant -> MathmlTypes.node -> MathmlTypes.node` |

---

<sub>Generated by runedoc from lib/mathml/mathml\_build.sml; do not edit.</sub>
