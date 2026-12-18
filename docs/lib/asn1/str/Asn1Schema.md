# structure Asn1Schema

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Asn1Schema**

|  |  |
| --- | --- |
| Signature | [`ASN1_SCHEMA`](../sig/ASN1_SCHEMA.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/asn1/asn1\_schema.sml](../../../../lib/asn1/asn1_schema.sml) |

## Synopsis

```sml
structure Asn1Schema :> ASN1_SCHEMA
```

## Members

What each means is on [`ASN1_SCHEMA`](../sig/ASN1_SCHEMA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`asn_type`](../sig/ASN1_SCHEMA.md#type-asn_type) | `TBoolean` &#124; `TInteger` &#124; `TEnumerated` &#124; `TBitString` &#124; `TOctetString` &#124; `TNull` &#124; `TOid` &#124; `TRelOid` &#124; `TReal` &#124; `TString` &#124; `TUtcTime` &#124; `TGeneralizedTime` &#124; `TTime` &#124; `TDate` &#124; `TTimeOfDay` &#124; `TDateTime` &#124; `TDuration` &#124; `TAny` &#124; `TOpenType` &#124; `TSequence` &#124; `TSet` &#124; `TSequenceOf` &#124; `TSetOf` &#124; `TChoice` &#124; `TTagged` &#124; `TConstrained` &#124; `TRef` &#124; `TSelection` |
| datatype | [`assignment`](../sig/ASN1_SCHEMA.md#type-assignment) | `TypeAssign` &#124; `ValueAssign` &#124; `ClassAssign` &#124; `ObjectAssign` &#124; `ObjectSetAssign` |
| type | [`choice_alt`](../sig/ASN1_SCHEMA.md#type-choice_alt) | `{extensionGroup : int option, name : string, typ : asn_type}` |
| type | [`choice_alt_data`](../sig/ASN1_SCHEMA.md#type-choice_alt_data) | `{extensionGroup : int option, name : string, typ : 'a}` |
| datatype | [`class_field`](../sig/ASN1_SCHEMA.md#type-class_field) | `TypeField` &#124; `FixedTypeValueField` &#124; `VariableTypeValueField` &#124; `ObjectSetField` |
| type | [`component`](../sig/ASN1_SCHEMA.md#type-component) | `{defaultVal : Asn1.value option, extensionGroup : int option, name : string, optional : bool, typ : asn_type}` |
| type | [`component_data`](../sig/ASN1_SCHEMA.md#type-component_data) | `{defaultVal : Asn1.value option, extensionGroup : int option, name : string, optional : bool, typ : 'a}` |
| datatype | [`component_presence`](../sig/ASN1_SCHEMA.md#type-component_presence) | `Present` &#124; `Absent` &#124; `OptionalPresence` |
| datatype | [`constraint`](../sig/ASN1_SCHEMA.md#type-constraint) | `CSingleValue` &#124; `CValueRange` &#124; `CSize` &#124; `CFrom` &#124; `CContainedSubtype` &#124; `CPattern` &#124; `CInnerType` &#124; `CTable` &#124; `CUnion` &#124; `CIntersection` &#124; `CExcept` &#124; `CExtensible` |
| datatype | [`default_tags`](../sig/ASN1_SCHEMA.md#type-default_tags) | `ExplicitTags` &#124; `ImplicitTags` &#124; `AutomaticTags` |
| type | [`effective_bounds`](../sig/ASN1_SCHEMA.md#type-effective_bounds) | `{extensible : bool, lower : IntInf.int option, upper : IntInf.int option}` |
| datatype | [`endpoint`](../sig/ASN1_SCHEMA.md#type-endpoint) | `EpMin` &#124; `EpMax` &#124; `EpValue` |
| type | [`import_group`](../sig/ASN1_SCHEMA.md#type-import_group) | `{fromModule : string, fromOid : Asn1Oid.oid option, symbols : string list}` |
| type | [`module_ast`](../sig/ASN1_SCHEMA.md#type-module_ast) | `{assignments : assignment list, defaultTags : default_tags, exports : string list option, extensibilityImplied : bool, imports : import_group list, name : string, oid : Asn1Oid.oid option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| type | [`named_num`](../sig/ASN1_SCHEMA.md#type-named_num) | `{name : string, value : IntInf.int}` |
| datatype | [`object_entry`](../sig/ASN1_SCHEMA.md#type-object_entry) | `ObjType` &#124; `ObjValue` |
| type | [`schema`](../sig/ASN1_SCHEMA.md#type-schema) | *a type of its own* |
| val | [`compile`](../sig/ASN1_SCHEMA.md#val-compile) | `Asn1Config.config -> module_ast list -> schema` |
| val | [`compileFiles`](../sig/ASN1_SCHEMA.md#val-compilefiles) | `Asn1Config.config -> string list -> schema` |
| val | [`compileString`](../sig/ASN1_SCHEMA.md#val-compilestring) | `Asn1Config.config -> string -> schema` |
| val | [`effectiveBounds`](../sig/ASN1_SCHEMA.md#val-effectivebounds) | `schema * asn_type -> effective_bounds` |
| val | [`formatModule`](../sig/ASN1_SCHEMA.md#val-formatmodule) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> module_ast -> string` |
| val | [`lookupType`](../sig/ASN1_SCHEMA.md#val-lookuptype) | `schema * string -> asn_type option` |
| val | [`lookupValue`](../sig/ASN1_SCHEMA.md#val-lookupvalue) | `schema * string -> Asn1.value option` |
| val | [`moduleNames`](../sig/ASN1_SCHEMA.md#val-modulenames) | `schema -> string list` |
| val | [`moduleToDoc`](../sig/ASN1_SCHEMA.md#val-moduletodoc) | `{hexUppercase : bool, indent : int, lineEnding : string, pemLineWidth : int, resolveOidNames : bool, width : int} -> module_ast -> Asn1.role Pretty.doc` |
| val | [`parseFile`](../sig/ASN1_SCHEMA.md#val-parsefile) | `Asn1Config.config -> string -> module_ast list` |
| val | [`parseModules`](../sig/ASN1_SCHEMA.md#val-parsemodules) | `Asn1Config.config -> string -> module_ast list` |
| val | [`resolveOpenType`](../sig/ASN1_SCHEMA.md#val-resolveopentype) | `schema * string * Asn1.value -> asn_type option` |
| val | [`typeNames`](../sig/ASN1_SCHEMA.md#val-typenames) | `schema * string -> string list` |
| val | [`validate`](../sig/ASN1_SCHEMA.md#val-validate) | `{schema : schema, typeName : string, value : Asn1.value} -> {category : Asn1Pos.error_category, code : string, context : string option, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list` |

---

<sub>Generated by runedoc from lib/asn1/asn1\_schema.sml; do not edit.</sub>
