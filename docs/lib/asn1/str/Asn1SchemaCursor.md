# structure Asn1SchemaCursor

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Asn1SchemaCursor**

|  |  |
| --- | --- |
| Signature | [`ASN1_SCHEMA_CURSOR`](../sig/ASN1_SCHEMA_CURSOR.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/asn1/asn1\_schema\_cursor.sml](../../../../lib/asn1/asn1_schema_cursor.sml) |

## Synopsis

```sml
structure Asn1SchemaCursor :> ASN1_SCHEMA_CURSOR
```

Genuine O(1) Huet CST zipper over [`Asn1SchemaDoc.doc`](../sig/ASN1_SCHEMA_DOC.md#type-doc).

All structural edits ([`replaceType`](../sig/ASN1_SCHEMA_CURSOR.md#val-replacetype), [`insertComponentBefore`](../sig/ASN1_SCHEMA_CURSOR.md#val-insertcomponentbefore),
[`insertComponentAfter`](../sig/ASN1_SCHEMA_CURSOR.md#val-insertcomponentafter), [`delete`](../sig/ASN1_SCHEMA_CURSOR.md#val-delete)) mutate only the local zipper focus/crumb
in O(1) without re-parsing; [`toDoc`](../sig/ASN1_SCHEMA_CURSOR.md#val-todoc) splices modified spans back into the
original source once while keeping untouched modules, assignments,
components, and inline comments byte-identical.

## Members

What each means is on [`ASN1_SCHEMA_CURSOR`](../sig/ASN1_SCHEMA_CURSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cursor`](../sig/ASN1_SCHEMA_CURSOR.md#type-cursor) | *a type of its own* |
| datatype | [`focus`](../sig/ASN1_SCHEMA_CURSOR.md#type-focus) | `FocusModule` &#124; `FocusAssignment` &#124; `FocusComponent` &#124; `FocusChoiceAlt` |
| val | [`delete`](../sig/ASN1_SCHEMA_CURSOR.md#val-delete) | `cursor -> cursor option` |
| val | [`firstChild`](../sig/ASN1_SCHEMA_CURSOR.md#val-firstchild) | `cursor -> cursor option` |
| val | [`focus`](../sig/ASN1_SCHEMA_CURSOR.md#val-focus) | `cursor -> focus` |
| val | [`fromDoc`](../sig/ASN1_SCHEMA_CURSOR.md#val-fromdoc) | `{cfg : Asn1Config.config, deleted : int, inserted : int, modules : {assignments : Asn1Schema.assignment list, defaultTags : Asn1Schema.default_tags, exports : string list option, extensibilityImplied : bool, imports : {fromModule : string, fromOid : Asn1Oid.oid option, symbols : string list} list, name : string, oid : Asn1Oid.oid option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, originalLen : int, rewritten : int, text : string, untouchedBytes : int} -> cursor option` |
| val | [`gotoAssignment`](../sig/ASN1_SCHEMA_CURSOR.md#val-gotoassignment) | `{cfg : Asn1Config.config, deleted : int, inserted : int, modules : {assignments : Asn1Schema.assignment list, defaultTags : Asn1Schema.default_tags, exports : string list option, extensibilityImplied : bool, imports : {fromModule : string, fromOid : Asn1Oid.oid option, symbols : string list} list, name : string, oid : Asn1Oid.oid option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, originalLen : int, rewritten : int, text : string, untouchedBytes : int} * string * string -> cursor option` |
| val | [`gotoModule`](../sig/ASN1_SCHEMA_CURSOR.md#val-gotomodule) | `{cfg : Asn1Config.config, deleted : int, inserted : int, modules : {assignments : Asn1Schema.assignment list, defaultTags : Asn1Schema.default_tags, exports : string list option, extensibilityImplied : bool, imports : {fromModule : string, fromOid : Asn1Oid.oid option, symbols : string list} list, name : string, oid : Asn1Oid.oid option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, originalLen : int, rewritten : int, text : string, untouchedBytes : int} * string -> cursor option` |
| val | [`insertComponentAfter`](../sig/ASN1_SCHEMA_CURSOR.md#val-insertcomponentafter) | `cursor * {defaultVal : Asn1.value option, extensionGroup : int option, name : string, optional : bool, typ : Asn1Schema.asn_type} -> cursor` |
| val | [`insertComponentBefore`](../sig/ASN1_SCHEMA_CURSOR.md#val-insertcomponentbefore) | `cursor * {defaultVal : Asn1.value option, extensionGroup : int option, name : string, optional : bool, typ : Asn1Schema.asn_type} -> cursor` |
| val | [`nextSibling`](../sig/ASN1_SCHEMA_CURSOR.md#val-nextsibling) | `cursor -> cursor option` |
| val | [`prevSibling`](../sig/ASN1_SCHEMA_CURSOR.md#val-prevsibling) | `cursor -> cursor option` |
| val | [`rawText`](../sig/ASN1_SCHEMA_CURSOR.md#val-rawtext) | `cursor -> string` |
| val | [`replaceType`](../sig/ASN1_SCHEMA_CURSOR.md#val-replacetype) | `cursor * Asn1Schema.asn_type -> cursor` |
| val | [`toDoc`](../sig/ASN1_SCHEMA_CURSOR.md#val-todoc) | `cursor -> {cfg : Asn1Config.config, deleted : int, inserted : int, modules : {assignments : Asn1Schema.assignment list, defaultTags : Asn1Schema.default_tags, exports : string list option, extensibilityImplied : bool, imports : {fromModule : string, fromOid : Asn1Oid.oid option, symbols : string list} list, name : string, oid : Asn1Oid.oid option, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, originalLen : int, rewritten : int, text : string, untouchedBytes : int}` |
| val | [`up`](../sig/ASN1_SCHEMA_CURSOR.md#val-up) | `cursor -> cursor option` |

---

<sub>Generated by runedoc from lib/asn1/asn1\_schema\_cursor.sml; do not edit.</sub>
