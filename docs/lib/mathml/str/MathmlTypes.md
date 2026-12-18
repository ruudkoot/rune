# structure MathmlTypes

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **MathmlTypes**

|  |  |
| --- | --- |
| Signature | [`MATHML_TYPES`](../sig/MATHML_TYPES.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/mathml/mathml\_types.sml](../../../../lib/mathml/mathml_types.sml) |

## Synopsis

```sml
structure MathmlTypes :> MATHML_TYPES
```

MathmlTypes: Full W3C MathML 3.0, MathML Core, and MathML 4.0 AST, length
units, \<mpadded\> pseudo-units, \<menclose\> notations, and \<mlongdiv\> styles
(docs/plans/lib/mathml.md, M2).

## Members

What each means is on [`MATHML_TYPES`](../sig/MATHML_TYPES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`annotation`](../sig/MATHML_TYPES.md#type-annotation) | `AnnotationText` &#124; `AnnotationXml` |
| datatype | [`bvar`](../sig/MATHML_TYPES.md#type-bvar) | `Bvar` |
| datatype | [`cn_type`](../sig/MATHML_TYPES.md#type-cn_type) | `CnInteger` &#124; `CnReal` &#124; `CnDouble` &#124; `CnHexDouble` &#124; `CnRational` &#124; `CnComplexCartesian` &#124; `CnComplexPolar` &#124; `CnENotation` &#124; `CnConstant` &#124; `CnCustom` |
| type | [`common_attrs`](../sig/MATHML_TYPES.md#type-common_attrs) | `{arg : string option, class : string option, dir : direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}` |
| datatype | [`content_qualifier`](../sig/MATHML_TYPES.md#type-content_qualifier) | `QualBvar` &#124; `QualLowlimit` &#124; `QualUplimit` &#124; `QualDegree` &#124; `QualLogbase` &#124; `QualCondition` &#124; `QualDomainOfApp` &#124; `QualMomentAbout` &#124; `QualInterval` |
| datatype | [`direction`](../sig/MATHML_TYPES.md#type-direction) | `Ltr` &#124; `Rtl` |
| datatype | [`display_mode`](../sig/MATHML_TYPES.md#type-display_mode) | `Inline` &#124; `Block` |
| type | [`document`](../sig/MATHML_TYPES.md#type-document) | `{altimg : string option, alttext : string option, attrs : common_attrs, body : node list, cdgroup : string option, dir : direction option, display : display_mode, maxwidth : length option, overflow : overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option}` |
| datatype | [`enclosure_notation`](../sig/MATHML_TYPES.md#type-enclosure_notation) | `EnclLongdiv` &#124; `EnclActuarial` &#124; `EnclPhasorangle` &#124; `EnclRadical` &#124; `EnclBox` &#124; `EnclRoundedbox` &#124; `EnclCircle` &#124; `EnclLeft` &#124; `EnclRight` &#124; `EnclTop` &#124; `EnclBottom` &#124; `EnclUpdiagonalstrike` &#124; `EnclDowndiagonalstrike` &#124; `EnclVerticalstrike` &#124; `EnclHorizontalstrike` &#124; `EnclNortheastarrow` &#124; `EnclMadruwb` &#124; `EnclUpdiagonalarrow` &#124; `EnclCustom` |
| datatype | [`halign`](../sig/MATHML_TYPES.md#type-halign) | `AlignLeft` &#124; `AlignCenter` &#124; `AlignRight` |
| datatype | [`length`](../sig/MATHML_TYPES.md#type-length) | `Em` &#124; `Ex` &#124; `Px` &#124; `In` &#124; `Cm` &#124; `Mm` &#124; `Pt` &#124; `Pc` &#124; `Percent` &#124; `NamedSpace` &#124; `Unitless` |
| datatype | [`line_style`](../sig/MATHML_TYPES.md#type-line_style) | `LineNone` &#124; `LineSolid` &#124; `LineDashed` |
| datatype | [`longdiv_style`](../sig/MATHML_TYPES.md#type-longdiv_style) | `LdLeftTop` &#124; `LdStackedRightRight` &#124; `LdMediumStackedRightRight` &#124; `LdShortStackedRightRight` &#124; `LdRightTop` &#124; `LdLeftSlashRight` &#124; `LdLeftParenRight` &#124; `LdColonRightEqRight` &#124; `LdStackedLeftLeft` &#124; `LdStackedLeftLineTop` |
| type | [`mo_attrs`](../sig/MATHML_TYPES.md#type-mo_attrs) | `{accent : bool option, fence : bool option, form : MathmlOpDict.form option, largeop : bool option, linebreak : string option, lspace : length option, maxsize : length option, minsize : length option, movablelimits : bool option, rspace : length option, separator : bool option, stretchy : bool option, symmetric : bool option}` |
| type | [`mpadded_dim`](../sig/MATHML_TYPES.md#type-mpadded_dim) | `{refDim : mpadded_ref option, relative : int, value : length}` |
| datatype | [`mpadded_ref`](../sig/MATHML_TYPES.md#type-mpadded_ref) | `RefWidth` &#124; `RefHeight` &#124; `RefDepth` |
| type | [`mtable_attrs`](../sig/MATHML_TYPES.md#type-mtable_attrs) | `{align : string option, columnalign : halign list, columnlines : line_style list, columnspacing : length list, displaystyle : bool option, equalcolumns : bool, equalrows : bool, frame : line_style, framespacing : (length * length) option, rowalign : valign list, rowlines : line_style list, rowspacing : length list, side : string option}` |
| datatype | [`mtable_cell`](../sig/MATHML_TYPES.md#type-mtable_cell) | `Mtd` |
| datatype | [`mtable_row`](../sig/MATHML_TYPES.md#type-mtable_row) | `Mtr` &#124; `Mlabeledtr` |
| datatype | [`node`](../sig/MATHML_TYPES.md#type-node) | `Mi` &#124; `Mn` &#124; `Mo` &#124; `Mtext` &#124; `Mspace` &#124; `Ms` &#124; `Mrow` &#124; `Mfrac` &#124; `Msqrt` &#124; `Mroot` &#124; `Mstyle` &#124; `Merror` &#124; `Mpadded` &#124; `Mphantom` &#124; `Mfenced` &#124; `Menclose` &#124; `Msub` &#124; `Msup` &#124; `Msubsup` &#124; `Munder` &#124; `Mover` &#124; `Munderover` &#124; `Mmultiscripts` &#124; `Mtable` &#124; `Maligngroup` &#124; `Malignmark` &#124; `Mstack` &#124; `Mlongdiv` &#124; `Msgroup` &#124; `Msrow` &#124; `Mscarries` &#124; `Mscarry` &#124; `Msline` &#124; `Maction` &#124; `Cn` &#124; `Ci` &#124; `Cs` &#124; `Csymbol` &#124; `Capply` &#124; `Cbind` &#124; `Cshare` &#124; `Cerror` &#124; `Cbytes` &#124; `Cbuiltin` &#124; `Ccontainer` &#124; `Semantics` &#124; `RawElem` |
| datatype | [`overflow_mode`](../sig/MATHML_TYPES.md#type-overflow_mode) | `Linebreak` &#124; `Scroll` &#124; `Elide` &#124; `Truncate` &#124; `Scale` |
| datatype | [`profile`](../sig/MATHML_TYPES.md#type-profile) | `MathmlCore` &#124; `Mathml3Presentation` &#124; `Mathml3StrictContent` &#124; `Mathml3Full` &#124; `Mathml4` |
| datatype | [`token_part`](../sig/MATHML_TYPES.md#type-token_part) | `TokText` &#124; `TokGlyph` &#124; `TokAlignMark` |
| datatype | [`valign`](../sig/MATHML_TYPES.md#type-valign) | `VAlignTop` &#124; `VAlignBottom` &#124; `VAlignCenter` &#124; `VAlignBaseline` &#124; `VAlignAxis` |
| val | [`attrsOf`](../sig/MATHML_TYPES.md#val-attrsof) | `node -> common_attrs` |
| val | [`emptyAttrs`](../sig/MATHML_TYPES.md#val-emptyattrs) | `common_attrs` |
| val | [`emptyMoAttrs`](../sig/MATHML_TYPES.md#val-emptymoattrs) | `mo_attrs` |
| val | [`emptyMtableAttrs`](../sig/MATHML_TYPES.md#val-emptymtableattrs) | `mtable_attrs` |
| val | [`enclosureToString`](../sig/MATHML_TYPES.md#val-enclosuretostring) | `enclosure_notation -> string` |
| val | [`formatLength`](../sig/MATHML_TYPES.md#val-formatlength) | `length -> string` |
| val | [`formatMpaddedDim`](../sig/MATHML_TYPES.md#val-formatmpaddeddim) | `mpadded_dim -> string` |
| val | [`lengthToPt`](../sig/MATHML_TYPES.md#val-lengthtopt) | `{emPt : real, exPt : real, refPt : real} -> length -> real` |
| val | [`longdivStyleToString`](../sig/MATHML_TYPES.md#val-longdivstyletostring) | `longdiv_style -> string` |
| val | [`nsMathml`](../sig/MATHML_TYPES.md#val-nsmathml) | `string` |
| val | [`parseEnclosure`](../sig/MATHML_TYPES.md#val-parseenclosure) | `string -> enclosure_notation` |
| val | [`parseLength`](../sig/MATHML_TYPES.md#val-parselength) | `string -> length option` |
| val | [`parseLongdivStyle`](../sig/MATHML_TYPES.md#val-parselongdivstyle) | `string -> longdiv_style` |
| val | [`parseMpaddedDim`](../sig/MATHML_TYPES.md#val-parsempaddeddim) | `string -> mpadded_dim option` |
| val | [`tokenText`](../sig/MATHML_TYPES.md#val-tokentext) | `token_part list -> string` |

---

<sub>Generated by runedoc from lib/mathml/mathml\_types.sml; do not edit.</sub>
