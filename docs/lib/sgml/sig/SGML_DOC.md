# signature SGML_DOC

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_doc\_sig.sml](../../../../lib/sgml/sgml_doc_sig.sml) |

## Synopsis

```sml
signature SGML_DOC
structure SgmlDoc : SGML_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlDoc`](../str/SgmlDoc.md) | Lossless span-preserving Concrete Syntax Tree updater for SGML files. | [lib/sgml/sgml\_doc.sml](../../../../lib/sgml/sgml_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for surgical minimal-diff
updating of SGML files.

Preserves verbatim bytes for BOM, character encoding, CRLF/LF, `<!SGML>`
declaration, `<!DOCTYPE ... [ ... ]>` internal subset, comments, PIs, marked
sections, unexpanded entity references, SHORTREF shorthands, omitted tags,
SHORTTAG forms, attribute quote style, and original casing. Zero-edit
round-trips satisfy `toString (parseWith cfg s) = s` and
`toBytes (parseBytes cfg b) = b` byte-for-byte.

## Contents

[Lossless parsing &amp; verbatim serialization](#lossless-parsing--verbatim-serialization) &middot;
[Surgical minimal-diff updates](#surgical-minimal-diff-updates) &middot;
[Prolog, comment, marked-section, and internal DTD subset edits](#prolog-comment-marked-section-and-internal-dtd-subset-edits) &middot;
[Atomic file persistence](#atomic-file-persistence)

## Interface

<pre>
signature SGML_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-edit_options">edit_options</a> = {
    <a href="#fld-edit_options.expandentityonedit">expandEntityOnEdit</a> : bool,
    <a href="#fld-edit_options.materializeomittedtags">materializeOmittedTags</a> : bool,
    <a href="#fld-edit_options.preservequotestyle">preserveQuoteStyle</a> : bool
  }
  val <a href="#val-defaulteditoptions">defaultEditOptions</a> : edit_options
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : SgmlConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : SgmlConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : SgmlConfig.config -&gt; string -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-todocument">toDocument</a> : doc -&gt; Sgml.document
  val <a href="#val-tosgml">toSgml</a> : doc -&gt; Sgml.document
  val <a href="#val-fromdocument">fromDocument</a> : Sgml.document -&gt; doc
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-validate">validate</a> : doc -&gt; doc
  val <a href="#val-setattr">setAttr</a> : doc * SgmlPath.path * string * string -&gt; doc
  val <a href="#val-setattrwith">setAttrWith</a> : edit_options -&gt; doc * SgmlPath.path * string * string -&gt; doc
  val <a href="#val-setboolattr">setBoolAttr</a> : doc * SgmlPath.path * string * bool -&gt; doc
  val <a href="#val-removeattr">removeAttr</a> : doc * SgmlPath.path * string -&gt; doc
  val <a href="#val-settext">setText</a> : doc * SgmlPath.path * string -&gt; doc
  val <a href="#val-appendchild">appendChild</a> : doc * SgmlPath.path * Sgml.node -&gt; doc
  val <a href="#val-prependchild">prependChild</a> : doc * SgmlPath.path * Sgml.node -&gt; doc
  val <a href="#val-insertbefore">insertBefore</a> : doc * SgmlPath.path * Sgml.node -&gt; doc
  val <a href="#val-insertafter">insertAfter</a> : doc * SgmlPath.path * Sgml.node -&gt; doc
  val <a href="#val-replacenode">replaceNode</a> : doc * SgmlPath.path * Sgml.node -&gt; doc
  val <a href="#val-deletenode">deleteNode</a> : doc * SgmlPath.path -&gt; doc
  val <a href="#val-renameelement">renameElement</a> : doc * SgmlPath.path * string -&gt; doc
  val <a href="#val-setcomment">setComment</a> : doc * int * string -&gt; doc
  val <a href="#val-setpi">setPI</a> : doc * int * string -&gt; doc
  val <a href="#val-setmarkedsectionstatus">setMarkedSectionStatus</a> : doc * int * SgmlStream.marked_section_status -&gt; doc
  val <a href="#val-setinternalentity">setInternalEntity</a> : doc * string * string -&gt; doc
  val <a href="#val-addinternalentity">addInternalEntity</a> : doc * string * string -&gt; doc
  val <a href="#val-deleteinternalentity">deleteInternalEntity</a> : doc * string -&gt; doc
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : SgmlConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

An immutable lossless SGML Concrete Syntax Tree document.

### <a name="type-edit_options"></a>`edit_options`

```sml
type edit_options = {
  expandEntityOnEdit : bool,
  materializeOmittedTags : bool,
  preserveQuoteStyle : bool
}
```

Policy flags controlling surgical edits across entity and OMITTAG edges.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edit_options.expandentityonedit"></a>`expandEntityOnEdit` | `bool` |  |
| <a name="fld-edit_options.materializeomittedtags"></a>`materializeOmittedTags` | `bool` |  |
| <a name="fld-edit_options.preservequotestyle"></a>`preserveQuoteStyle` | `bool` |  |

### <a name="val-defaulteditoptions"></a>`defaultEditOptions`

```sml
val defaultEditOptions : edit_options
```

Default edit options: protect entity boundaries (`expandEntityOnEdit = false`), materialize omitted tags only when required, preserve quotes.

### <a name="type-diff_stats"></a>`diff_stats`

```sml
type diff_stats = {
  totalBytes : int,
  preservedBytes : int,
  rewrittenNodes : int,
  insertedNodes : int,
  deletedNodes : int
}
```

Uniform diff summary reporting preserved-vs-rewritten bytes and node counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittennodes"></a>`rewrittenNodes` | `int` |  |
| <a name="fld-diff_stats.insertednodes"></a>`insertedNodes` | `int` |  |
| <a name="fld-diff_stats.deletednodes"></a>`deletedNodes` | `int` |  |

## Lossless parsing &amp; verbatim serialization

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> doc
```

`parse s` parses UTF-8 SGML `s` into a lossless CST with [`SgmlConfig.default`](../sig/SGML_CONFIG.md#val-default).

**Example** `let val s = "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><!-- keep --><a>hi</a>" in SgmlDoc.toString (SgmlDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : SgmlConfig.config -> string -> doc
```

`parseWith cfg s` parses UTF-8 SGML `s` into a lossless CST under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : SgmlConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bv` parses raw bytes `bv`, recording BOM &amp; encoding.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : SgmlConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses `path` into a lossless CST via
[`FileIo`](../../io/str/FileIo.md).

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8, copying every untouched byte verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` in its preserved [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme) and BOM.

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : doc -> Sgml.document
```

`toDocument d` projects `d` to its current logical [`Sgml.document`](../sig/SGML.md#type-document).

### <a name="val-tosgml"></a>`toSgml`

```sml
val toSgml : doc -> Sgml.document
```

`toSgml d` is an alias for `toDocument d`.

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Sgml.document -> doc
```

`fromDocument doc` constructs a lossless CST document from a logical
[`Sgml.document`](../sig/SGML.md#type-document).

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` computes preserved-vs-rewritten byte and node metrics for `d`.

### <a name="val-validate"></a>`validate`

```sml
val validate : doc -> doc
```

`validate d` re-validates the rendered CST against its declaration &amp; DTD.

## Surgical minimal-diff updates

### <a name="val-setattr"></a>`setAttr`

```sml
val setAttr : doc * SgmlPath.path * string * string -> doc
```

`setAttr (d, p, name, value)` updates or inserts attribute `name` on the
element at `p`, preserving quote style, case, and sibling attributes.

### <a name="val-setattrwith"></a>`setAttrWith`

```sml
val setAttrWith : edit_options -> doc * SgmlPath.path * string * string -> doc
```

`setAttrWith opts (d, p, name, value)` updates attribute `name` under `opts`.

### <a name="val-setboolattr"></a>`setBoolAttr`

```sml
val setBoolAttr : doc * SgmlPath.path * string * bool -> doc
```

`setBoolAttr (d, p, token, present)` toggles a minimized boolean attribute.

### <a name="val-removeattr"></a>`removeAttr`

```sml
val removeAttr : doc * SgmlPath.path * string -> doc
```

`removeAttr (d, p, name)` removes attribute `name` from the element at `p`.

### <a name="val-settext"></a>`setText`

```sml
val setText : doc * SgmlPath.path * string -> doc
```

`setText (d, p, text)` replaces the direct text content of the element at `p`.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : doc * SgmlPath.path * Sgml.node -> doc
```

`appendChild (d, p, n)` appends child node `n` inside the element at `p`.

### <a name="val-prependchild"></a>`prependChild`

```sml
val prependChild : doc * SgmlPath.path * Sgml.node -> doc
```

`prependChild (d, p, n)` prepends child node `n` inside the element at `p`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : doc * SgmlPath.path * Sgml.node -> doc
```

`insertBefore (d, p, n)` inserts sibling `n` immediately before `p`.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : doc * SgmlPath.path * Sgml.node -> doc
```

`insertAfter (d, p, n)` inserts sibling `n` immediately after `p`.

### <a name="val-replacenode"></a>`replaceNode`

```sml
val replaceNode : doc * SgmlPath.path * Sgml.node -> doc
```

`replaceNode (d, p, n)` replaces the node at `p` with `n`.

### <a name="val-deletenode"></a>`deleteNode`

```sml
val deleteNode : doc * SgmlPath.path -> doc
```

`deleteNode (d, p)` deletes the node at `p` cleanly.

### <a name="val-renameelement"></a>`renameElement`

```sml
val renameElement : doc * SgmlPath.path * string -> doc
```

`renameElement (d, p, newGi)` renames the element at `p`, keeping tags valid.

## Prolog, comment, marked-section, and internal DTD subset edits

### <a name="val-setcomment"></a>`setComment`

```sml
val setComment : doc * int * string -> doc
```

`setComment (d, idx, text)` updates the `idx`\-th comment (0-based) in place.

### <a name="val-setpi"></a>`setPI`

```sml
val setPI : doc * int * string -> doc
```

`setPI (d, idx, data)` updates the `idx`\-th processing instruction (0-based) in place.

### <a name="val-setmarkedsectionstatus"></a>`setMarkedSectionStatus`

```sml
val setMarkedSectionStatus : doc * int * SgmlStream.marked_section_status -> doc
```

`setMarkedSectionStatus (d, idx, status)` flips the status keyword of the
`idx`\-th marked section (0-based, e.g. `MsIgnore` \<-\> `MsInclude`) in place.

### <a name="val-setinternalentity"></a>`setInternalEntity`

```sml
val setInternalEntity : doc * string * string -> doc
```

`setInternalEntity (d, name, value)` updates internal `<!ENTITY name "...">`
in the internal DTD subset in place while preserving quotes &amp; comments.

### <a name="val-addinternalentity"></a>`addInternalEntity`

```sml
val addInternalEntity : doc * string * string -> doc
```

`addInternalEntity (d, name, value)` inserts `<!ENTITY name "...">` into the
internal DTD subset (creating `[ ... ]` cleanly if absent).

### <a name="val-deleteinternalentity"></a>`deleteInternalEntity`

```sml
val deleteInternalEntity : doc * string -> doc
```

`deleteInternalEntity (d, name)` removes `<!ENTITY name ...>` from the
internal DTD subset.

## Atomic file persistence

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `toBytes d` to `path` via
[`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : SgmlConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path`, applies `f`, and atomically writes
back only when modified, returning [`diffStats`](#val-diffstats).

---

<sub>Generated by runedoc from lib/sgml/sgml\_doc\_sig.sml; do not edit.</sub>
