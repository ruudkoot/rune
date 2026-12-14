# structure SgmlDecl

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **SgmlDecl**

|  |  |
| --- | --- |
| Signature | [`SGML_DECL`](../sig/SGML_DECL.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/sgml/sgml\_decl.sml](../../../../lib/sgml/sgml_decl.sml) |

## Synopsis

```sml
structure SgmlDecl :> SGML_DECL
```

Full ISO 8879:1986 + Amd 1 + TC1 (Annex J) + TC2 (Annex K WebSGML)
SGML Declaration parser, serializer, and curated built-in declarations.

## Members

What each means is on [`SGML_DECL`](../sig/SGML_DECL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`baseset_block`](../sig/SGML_DECL.md#type-baseset_block) | `{publicId : string, ranges : desc_range list}` |
| datatype | [`capacity`](../sig/SGML_DECL.md#type-capacity) | `CapacityNone` &#124; `CapacityPublic` &#124; `CapacityTable` |
| type | [`charset`](../sig/SGML_DECL.md#type-charset) | `baseset_block list` |
| type | [`code_range`](../sig/SGML_DECL.md#type-code_range) | `int * int` |
| type | [`decl`](../sig/SGML_DECL.md#type-decl) | *a type of its own* |
| datatype | [`delim_role`](../sig/SGML_DECL.md#type-delim_role) | `AND` &#124; `COM` &#124; `CRO` &#124; `DSC` &#124; `DSO` &#124; `DTGC` &#124; `DTGO` &#124; `ERO` &#124; `ETAGO` &#124; `GRPC` &#124; `GRPO` &#124; `HCRO` &#124; `LIT` &#124; `LITA` &#124; `MDC` &#124; `MDO` &#124; `MINUS` &#124; `MSC` &#124; `NESTC` &#124; `NET` &#124; `OPT` &#124; `OR` &#124; `PERO` &#124; `PIC` &#124; `PIO` &#124; `PLUS` &#124; `REFC` &#124; `REP` &#124; `RNI` &#124; `SEQ` &#124; `STAGO` &#124; `TAGC` &#124; `VI` |
| type | [`delim_set`](../sig/SGML_DECL.md#type-delim_set) | `{general : (delim_role * string) list, shortrefAdd : string list, shortrefNone : bool}` |
| type | [`desc_range`](../sig/SGML_DECL.md#type-desc_range) | `{count : int, first : int, target : desc_target}` |
| datatype | [`desc_target`](../sig/SGML_DECL.md#type-desc_target) | `BaseChar` &#124; `Unused` &#124; `LiteralDesc` |
| datatype | [`ent_ref_mode`](../sig/SGML_DECL.md#type-ent_ref_mode) | `EntRefAny` &#124; `EntRefInternal` &#124; `EntRefNone` |
| type | [`features`](../sig/SGML_DECL.md#type-features) | `{concur : int option, datatag : bool, emptynrm : bool, entitiesIntegral : bool, entitiesRef : ent_ref_mode, formal : bool, implydef : implydef_spec, keepRsRe : bool, linkExplicit : int option, linkImplicit : bool, linkSimple : int option, omittag : bool, rank : bool, shorttag : shorttag_spec, subdoc : int option, urn : bool, validity : validity_mode}` |
| datatype | [`function_class`](../sig/SGML_DECL.md#type-function_class) | `FunChar` &#124; `MsiChar` &#124; `MsoChar` &#124; `MssChar` &#124; `SepChar` |
| type | [`function_set`](../sig/SGML_DECL.md#type-function_set) | `{extras : (string * function_class * int) list, re : int, rs : int, space : int}` |
| datatype | [`imply_element`](../sig/SGML_DECL.md#type-imply_element) | `ImplyElemNo` &#124; `ImplyElemYes` &#124; `ImplyElemAnyOther` |
| type | [`implydef_spec`](../sig/SGML_DECL.md#type-implydef_spec) | `{attlist : bool, doctype : bool, element : imply_element, entity : bool, notation : bool}` |
| type | [`naming`](../sig/SGML_DECL.md#type-naming) | `{entityCaseFold : bool, generalCaseFold : bool, lcnmchar : int list, lcnmstrt : int list, namecharRanges : code_range list, namestrtRanges : code_range list, ucnmchar : int list, ucnmstrt : int list}` |
| datatype | [`netenabl`](../sig/SGML_DECL.md#type-netenabl) | `NetNone` &#124; `NetImmed` &#124; `NetAll` |
| datatype | [`quantity`](../sig/SGML_DECL.md#type-quantity) | `QuantityNone` &#124; `QuantityTable` |
| datatype | [`scope`](../sig/SGML_DECL.md#type-scope) | `ScopeDocument` &#124; `ScopeInstance` |
| type | [`shorttag_spec`](../sig/SGML_DECL.md#type-shorttag_spec) | `{attrDefault : bool, attrOmitName : bool, attrValue : bool, endEmpty : bool, endUnclosed : bool, startEmpty : bool, startNetenabl : netenabl, startUnclosed : bool}` |
| datatype | [`shunchar`](../sig/SGML_DECL.md#type-shunchar) | `ShuncharNone` &#124; `ShuncharSpec` |
| type | [`syntax`](../sig/SGML_DECL.md#type-syntax) | `{charset : charset, delims : delim_set, functions : function_set, naming : naming, publicId : string option, quantity : quantity, reservedNames : (string * string) list, shunchar : shunchar, switches : code_range list, syntaxEntities : (string * int) list}` |
| datatype | [`validity_mode`](../sig/SGML_DECL.md#type-validity_mode) | `ValidityType` &#124; `ValidityNoAssert` |
| val | [`appinfoOf`](../sig/SGML_DECL.md#val-appinfoof) | `decl -> string option` |
| val | [`basic`](../sig/SGML_DECL.md#val-basic) | `decl` |
| val | [`capacityOf`](../sig/SGML_DECL.md#val-capacityof) | `decl -> capacity` |
| val | [`charsetOf`](../sig/SGML_DECL.md#val-charsetof) | `decl -> charset` |
| val | [`delimOf`](../sig/SGML_DECL.md#val-delimof) | `syntax * delim_role -> string option` |
| val | [`docbook4`](../sig/SGML_DECL.md#val-docbook4) | `decl` |
| val | [`featuresOf`](../sig/SGML_DECL.md#val-featuresof) | `decl -> features` |
| val | [`foldEntityName`](../sig/SGML_DECL.md#val-foldentityname) | `syntax -> string -> string` |
| val | [`foldGeneralName`](../sig/SGML_DECL.md#val-foldgeneralname) | `syntax -> string -> string` |
| val | [`html4`](../sig/SGML_DECL.md#val-html4) | `decl` |
| val | [`isNameChar`](../sig/SGML_DECL.md#val-isnamechar) | `syntax * int -> bool` |
| val | [`isNameStart`](../sig/SGML_DECL.md#val-isnamestart) | `syntax * int -> bool` |
| val | [`iso15445`](../sig/SGML_DECL.md#val-iso15445) | `decl` |
| val | [`isoVersionOf`](../sig/SGML_DECL.md#val-isoversionof) | `decl -> string` |
| val | [`openspImplied`](../sig/SGML_DECL.md#val-openspimplied) | `decl` |
| val | [`parse`](../sig/SGML_DECL.md#val-parse) | `string -> decl` |
| val | [`reference`](../sig/SGML_DECL.md#val-reference) | `decl` |
| val | [`scopeOf`](../sig/SGML_DECL.md#val-scopeof) | `decl -> scope` |
| val | [`seeAlsoOf`](../sig/SGML_DECL.md#val-seealsoof) | `decl -> string list` |
| val | [`syntaxOf`](../sig/SGML_DECL.md#val-syntaxof) | `decl -> syntax` |
| val | [`toString`](../sig/SGML_DECL.md#val-tostring) | `decl -> string` |
| val | [`webSgml`](../sig/SGML_DECL.md#val-websgml) | `decl` |
| val | [`withAppinfo`](../sig/SGML_DECL.md#val-withappinfo) | `string option -> decl -> decl` |
| val | [`withFeatures`](../sig/SGML_DECL.md#val-withfeatures) | `features -> decl -> decl` |
| val | [`withScope`](../sig/SGML_DECL.md#val-withscope) | `scope -> decl -> decl` |
| val | [`withSyntax`](../sig/SGML_DECL.md#val-withsyntax) | `syntax -> decl -> decl` |
| val | [`xml10`](../sig/SGML_DECL.md#val-xml10) | `decl` |

---

<sub>Generated by runedoc from lib/sgml/sgml\_decl.sml; do not edit.</sub>
