# signature ASN1_SCHEMA_DOC

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_SCHEMA_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_schema\_doc\_sig.sml](../../../../lib/asn1/asn1_schema_doc_sig.sml) |

## Synopsis

```sml
signature ASN1_SCHEMA_DOC
structure Asn1SchemaDoc :> ASN1_SCHEMA_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1SchemaDoc`](../str/Asn1SchemaDoc.md) |  | [lib/asn1/asn1\_schema\_doc.sml](../../../../lib/asn1/asn1_schema_doc.sml) |

Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff
updating of `.asn` / `.asn1` ASN.1 module definition files.

Preserves every byte of `-- ... --` single-line comments, nested `/* ... */`
block comments, blank lines, alignment, and untouched assignments so
`toString (parse s) = s` verbatim with zero edits.

## Contents

[Surgical Minimal-Diff \`.asn\` Schema Updates](#surgical-minimal-diff-asn-schema-updates) &middot;
[Atomic File Persistence](#atomic-file-persistence)

## Interface

<pre>
signature ASN1_SCHEMA_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : Asn1Config.config -&gt; string -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : Asn1Config.config -&gt; string -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-modules">modules</a> : doc -&gt; Asn1Schema.module_ast list
  val <a href="#val-compile">compile</a> : Asn1Config.config -&gt; doc -&gt; Asn1Schema.schema
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-settype">setType</a> : doc * string * string * Asn1Schema.asn_type -&gt; doc
  val <a href="#val-addtype">addType</a> : doc * string * string * Asn1Schema.asn_type * string option -&gt; doc
  val <a href="#val-removeassignment">removeAssignment</a> : doc * string * string -&gt; doc
  val <a href="#val-setvalue">setValue</a> : doc * string * string * Asn1Schema.asn_type * Asn1.value -&gt; doc
  val <a href="#val-addfield">addField</a> : doc * string * string * Asn1Schema.component -&gt; doc
  val <a href="#val-addextensionfield">addExtensionField</a> : doc * string * string * Asn1Schema.component -&gt; doc
  val <a href="#val-removefield">removeField</a> : doc * string * string * string -&gt; doc
  val <a href="#val-addimport">addImport</a> : doc * string * string * string -&gt; doc
  val <a href="#val-setmoduletagging">setModuleTagging</a> : doc * string * Asn1Schema.default_tags -&gt; doc
  val <a href="#val-writefile">writeFile</a> : string * doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : Asn1Config.config * string * (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

Immutable lossless `.asn` source file Concrete Syntax Tree.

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

Summary of source preservation across surgical schema edits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittennodes"></a>`rewrittenNodes` | `int` |  |
| <a name="fld-diff_stats.insertednodes"></a>`insertedNodes` | `int` |  |
| <a name="fld-diff_stats.deletednodes"></a>`deletedNodes` | `int` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> doc
```

`parse s` parses `.asn` source `s` into a lossless CST (`toString (parse s) = s`).

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : Asn1Config.config -> string -> doc
```

`parseWith cfg s` parses `.asn` source `s` under `cfg`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : Asn1Config.config -> string -> doc
```

`parseFile cfg path` parses `.asn` file `path` into a lossless CST.

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` emits the `.asn` source text (byte-identical when unedited).

### <a name="val-modules"></a>`modules`

```sml
val modules : doc -> Asn1Schema.module_ast list
```

`modules d` projects the parsed `Asn1Schema.module_ast list` of `d`.

### <a name="val-compile"></a>`compile`

```sml
val compile : Asn1Config.config -> doc -> Asn1Schema.schema
```

`compile cfg d` compiles `d` into a validated [`Asn1Schema.schema`](../sig/ASN1_SCHEMA.md#type-schema).

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` computes byte-preservation metrics relative to the parsed source.

## Surgical Minimal-Diff \`.asn\` Schema Updates

### <a name="val-settype"></a>`setType`

```sml
val setType : doc * string * string * Asn1Schema.asn_type -> doc
```

`setType (d, modName, typeName, newType)` replaces the RHS of `typeName`
preserving its leading comments and surrounding assignments verbatim.

### <a name="val-addtype"></a>`addType`

```sml
val addType : doc * string * string * Asn1Schema.asn_type * string option -> doc
```

`addType (d, modName, typeName, typ, commentOpt)` appends a new type
assignment inside `modName` matching surrounding indentation and line endings.

### <a name="val-removeassignment"></a>`removeAssignment`

```sml
val removeAssignment : doc * string * string -> doc
```

`removeAssignment (d, modName, name)` removes type or value assignment `name`.

### <a name="val-setvalue"></a>`setValue`

```sml
val setValue : doc * string * string * Asn1Schema.asn_type * Asn1.value -> doc
```

`setValue (d, modName, valName, typ, v)` updates or adds a value assignment.

### <a name="val-addfield"></a>`addField`

```sml
val addField : doc * string * string * Asn1Schema.component -> doc
```

`addField (d, modName, typeName, comp)` appends a component to a `SEQUENCE`
or `SET` type while keeping existing fields and their inline comments untouched.

### <a name="val-addextensionfield"></a>`addExtensionField`

```sml
val addExtensionField : doc * string * string * Asn1Schema.component -> doc
```

`addExtensionField (d, modName, typeName, comp)` appends an extension field
after `...` (inserting `...` if absent) in an extensible `SEQUENCE`/`SET`.

### <a name="val-removefield"></a>`removeField`

```sml
val removeField : doc * string * string * string -> doc
```

`removeField (d, modName, typeName, fieldName)` removes a `SEQUENCE`/`SET` field.

### <a name="val-addimport"></a>`addImport`

```sml
val addImport : doc * string * string * string -> doc
```

`addImport (d, modName, fromModule, symbol)` adds `symbol` to `IMPORTS` in `modName`.

### <a name="val-setmoduletagging"></a>`setModuleTagging`

```sml
val setModuleTagging : doc * string * Asn1Schema.default_tags -> doc
```

`setModuleTagging (d, modName, mode)` updates the module header's default tagging mode.

## Atomic File Persistence

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * doc -> unit
```

`writeFile (path, d)` writes `d` atomically via sibling temp, `fsync`, and `rename`.

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : Asn1Config.config * string * (doc -> doc) -> diff_stats
```

`updateFile (cfg, path, f)` parses `.asn` `path`, applies `f`, and atomically commits.

---

<sub>Generated by runedoc from lib/asn1/asn1\_schema\_doc\_sig.sml; do not edit.</sub>
