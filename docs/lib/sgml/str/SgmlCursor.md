# structure SgmlCursor

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **SgmlCursor**

|  |  |
| --- | --- |
| Signature | [`SGML_CURSOR`](../sig/SGML_CURSOR.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/sgml/sgml\_cursor.sml](../../../../lib/sgml/sgml_cursor.sml) |

## Synopsis

```sml
structure SgmlCursor :> SGML_CURSOR
```

Pure functional Huet zipper over [`SgmlDoc.doc`](../sig/SGML_DOC.md#type-doc) and [`Sgml.document`](../sig/SGML.md#type-document).

Structural edits ([`setAttr`](../sig/SGML_CURSOR.md#val-setattr), [`removeAttr`](../sig/SGML_CURSOR.md#val-removeattr), [`setText`](../sig/SGML_CURSOR.md#val-settext), [`replace`](../sig/SGML_CURSOR.md#val-replace),
[`insertBefore`](../sig/SGML_CURSOR.md#val-insertbefore), [`insertAfter`](../sig/SGML_CURSOR.md#val-insertafter), [`delete`](../sig/SGML_CURSOR.md#val-delete)) mutate only the local zipper focus
or top crumb in O(1) without re-parsing or re-walking the document; [`toDoc`](../sig/SGML_CURSOR.md#val-todoc)
reconstructs the lossless CST [`SgmlDoc.doc`](../sig/SGML_DOC.md#type-doc) in one pass while keeping
untouched subtrees and gaps byte-identical.

## Members

What each means is on [`SGML_CURSOR`](../sig/SGML_CURSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cursor`](../sig/SGML_CURSOR.md#type-cursor) | *a type of its own* |
| val | [`activeUseMap`](../sig/SGML_CURSOR.md#val-activeusemap) | `cursor -> string option` |
| val | [`ancestors`](../sig/SGML_CURSOR.md#val-ancestors) | `cursor -> cursor list` |
| val | [`ancestorsOrSelf`](../sig/SGML_CURSOR.md#val-ancestorsorself) | `cursor -> cursor list` |
| val | [`childElements`](../sig/SGML_CURSOR.md#val-childelements) | `cursor -> cursor list` |
| val | [`children`](../sig/SGML_CURSOR.md#val-children) | `cursor -> cursor list` |
| val | [`current`](../sig/SGML_CURSOR.md#val-current) | `cursor -> Sgml.node` |
| val | [`currentElement`](../sig/SGML_CURSOR.md#val-currentelement) | `cursor -> {attributes : {attrType : SgmlDtd.attr_type, name : string, specified : bool, value : string} list, children : Sgml.node list, gi : string, included : bool, linkAttributes : (string * {attrType : SgmlDtd.attr_type, name : string, specified : bool, value : string} list) list, omittedEnd : bool, omittedStart : bool} option` |
| val | [`delete`](../sig/SGML_CURSOR.md#val-delete) | `cursor -> cursor option` |
| val | [`descendants`](../sig/SGML_CURSOR.md#val-descendants) | `cursor -> cursor list` |
| val | [`descendantsOrSelf`](../sig/SGML_CURSOR.md#val-descendantsorself) | `cursor -> cursor list` |
| val | [`findById`](../sig/SGML_CURSOR.md#val-findbyid) | `Sgml.document_rec * string -> cursor option` |
| val | [`firstChild`](../sig/SGML_CURSOR.md#val-firstchild) | `cursor -> cursor option` |
| val | [`following`](../sig/SGML_CURSOR.md#val-following) | `cursor -> cursor list` |
| val | [`followingSiblings`](../sig/SGML_CURSOR.md#val-followingsiblings) | `cursor -> cursor list` |
| val | [`fromDoc`](../sig/SGML_CURSOR.md#val-fromdoc) | `{cfg : SgmlConfig.config, curSource : string, deleted : int, encoding : Encoding.scheme, hadBom : bool, index : {comments : {bodySpan : int * int, fullSpan : int * int} list, doctypeSpan : (int * int) option, internalEntities : {fullSpan : int * int, name : string, quote : string, valSpan : int * int} list, markedSections : {fullSpan : int * int, status : SgmlStream.marked_section_status, statusSpan : int * int} list, pis : {bodySpan : int * int, fullSpan : int * int} list, rootElem : cst_elem_rec option, subsetInsertOffset : int option, subsetSpan : (int * int) option}, inserted : int, logical : Sgml.document_rec, origSource : string, rewritten : int} -> cursor` |
| val | [`fromDocument`](../sig/SGML_CURSOR.md#val-fromdocument) | `Sgml.document_rec -> cursor` |
| val | [`inScopeExclusions`](../sig/SGML_CURSOR.md#val-inscopeexclusions) | `cursor -> string list` |
| val | [`inScopeInclusions`](../sig/SGML_CURSOR.md#val-inscopeinclusions) | `cursor -> string list` |
| val | [`insertAfter`](../sig/SGML_CURSOR.md#val-insertafter) | `Sgml.node -> cursor -> cursor` |
| val | [`insertBefore`](../sig/SGML_CURSOR.md#val-insertbefore) | `Sgml.node -> cursor -> cursor` |
| val | [`lastChild`](../sig/SGML_CURSOR.md#val-lastchild) | `cursor -> cursor option` |
| val | [`nextSibling`](../sig/SGML_CURSOR.md#val-nextsibling) | `cursor -> cursor option` |
| val | [`parent`](../sig/SGML_CURSOR.md#val-parent) | `cursor -> cursor option` |
| val | [`preceding`](../sig/SGML_CURSOR.md#val-preceding) | `cursor -> cursor list` |
| val | [`precedingSiblings`](../sig/SGML_CURSOR.md#val-precedingsiblings) | `cursor -> cursor list` |
| val | [`prevSibling`](../sig/SGML_CURSOR.md#val-prevsibling) | `cursor -> cursor option` |
| val | [`removeAttr`](../sig/SGML_CURSOR.md#val-removeattr) | `string -> cursor -> cursor` |
| val | [`replace`](../sig/SGML_CURSOR.md#val-replace) | `Sgml.node -> cursor -> cursor` |
| val | [`root`](../sig/SGML_CURSOR.md#val-root) | `cursor -> cursor` |
| val | [`setAttr`](../sig/SGML_CURSOR.md#val-setattr) | `string * string -> cursor -> cursor` |
| val | [`setText`](../sig/SGML_CURSOR.md#val-settext) | `string -> cursor -> cursor` |
| val | [`toDoc`](../sig/SGML_CURSOR.md#val-todoc) | `cursor -> {cfg : SgmlConfig.config, curSource : string, deleted : int, encoding : Encoding.scheme, hadBom : bool, index : {comments : {bodySpan : int * int, fullSpan : int * int} list, doctypeSpan : (int * int) option, internalEntities : {fullSpan : int * int, name : string, quote : string, valSpan : int * int} list, markedSections : {fullSpan : int * int, status : SgmlStream.marked_section_status, statusSpan : int * int} list, pis : {bodySpan : int * int, fullSpan : int * int} list, rootElem : cst_elem_rec option, subsetInsertOffset : int option, subsetSpan : (int * int) option}, inserted : int, logical : Sgml.document_rec, origSource : string, rewritten : int} option` |
| val | [`toDocument`](../sig/SGML_CURSOR.md#val-todocument) | `cursor -> Sgml.document_rec` |
| val | [`treeLocOf`](../sig/SGML_CURSOR.md#val-treelocof) | `cursor -> int list` |

---

<sub>Generated by runedoc from lib/sgml/sgml\_cursor.sml; do not edit.</sub>
