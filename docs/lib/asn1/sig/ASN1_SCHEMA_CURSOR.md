# signature ASN1_SCHEMA_CURSOR

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_SCHEMA_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_schema\_cursor\_sig.sml](../../../../lib/asn1/asn1_schema_cursor_sig.sml) |

## Synopsis

```sml
signature ASN1_SCHEMA_CURSOR
structure Asn1SchemaCursor :> ASN1_SCHEMA_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1SchemaCursor`](../str/Asn1SchemaCursor.md) | Genuine O(1) Huet CST zipper over [`Asn1SchemaDoc.doc`](../sig/ASN1_SCHEMA_DOC.md#type-doc). | [lib/asn1/asn1\_schema\_cursor.sml](../../../../lib/asn1/asn1_schema_cursor.sml) |

Pure functional Huet zipper over [`Asn1SchemaDoc.doc`](../sig/ASN1_SCHEMA_DOC.md#type-doc) providing O(1) module,
assignment, and component navigation with local lossless `.asn` source edits.

## Interface

<pre>
signature ASN1_SCHEMA_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  datatype <a href="#type-focus">focus</a> =
      <a href="#con-focusmodule">FocusModule</a> of Asn1Schema.module_ast
    | <a href="#con-focusassignment">FocusAssignment</a> of Asn1Schema.assignment
    | <a href="#con-focuscomponent">FocusComponent</a> of Asn1Schema.component
    | <a href="#con-focuschoicealt">FocusChoiceAlt</a> of Asn1Schema.choice_alt
  val <a href="#val-fromdoc">fromDoc</a> : Asn1SchemaDoc.doc -&gt; cursor option
  val <a href="#val-gotomodule">gotoModule</a> : Asn1SchemaDoc.doc * string -&gt; cursor option
  val <a href="#val-gotoassignment">gotoAssignment</a> : Asn1SchemaDoc.doc * string * string -&gt; cursor option
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; Asn1SchemaDoc.doc
  val <a href="#val-focus">focus</a> : cursor -&gt; focus
  val <a href="#val-rawtext">rawText</a> : cursor -&gt; string
  val <a href="#val-up">up</a> : cursor -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-replacetype">replaceType</a> : cursor * Asn1Schema.asn_type -&gt; cursor
  val <a href="#val-insertcomponentafter">insertComponentAfter</a> : cursor * Asn1Schema.component -&gt; cursor
  val <a href="#val-insertcomponentbefore">insertComponentBefore</a> : cursor * Asn1Schema.component -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

Immutable zipper focused on a module, assignment, or component inside [`Asn1SchemaDoc.doc`](../sig/ASN1_SCHEMA_DOC.md#type-doc).

### <a name="type-focus"></a>`focus`

```sml
datatype focus =
    FocusModule of Asn1Schema.module_ast
  | FocusAssignment of Asn1Schema.assignment
  | FocusComponent of Asn1Schema.component
  | FocusChoiceAlt of Asn1Schema.choice_alt
```

Focused node kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-focusmodule"></a>`FocusModule` | `Asn1Schema.module_ast` |  |
| <a name="con-focusassignment"></a>`FocusAssignment` | `Asn1Schema.assignment` |  |
| <a name="con-focuscomponent"></a>`FocusComponent` | `Asn1Schema.component` |  |
| <a name="con-focuschoicealt"></a>`FocusChoiceAlt` | `Asn1Schema.choice_alt` |  |

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : Asn1SchemaDoc.doc -> cursor option
```

`fromDoc d` focuses on the first module of `d`, or `NONE` if empty.

### <a name="val-gotomodule"></a>`gotoModule`

```sml
val gotoModule : Asn1SchemaDoc.doc * string -> cursor option
```

`gotoModule (d, modName)` focuses on module `modName`, or `NONE`.

### <a name="val-gotoassignment"></a>`gotoAssignment`

```sml
val gotoAssignment : Asn1SchemaDoc.doc * string * string -> cursor option
```

`gotoAssignment (d, modName, name)` focuses on assignment `name` in `modName`, or `NONE`.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> Asn1SchemaDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated [`Asn1SchemaDoc.doc`](../sig/ASN1_SCHEMA_DOC.md#type-doc).

### <a name="val-focus"></a>`focus`

```sml
val focus : cursor -> focus
```

`focus c` returns the AST view of the node currently under focus.

### <a name="val-rawtext"></a>`rawText`

```sml
val rawText : cursor -> string
```

`rawText c` returns the exact current source slice of the focused node.

### <a name="val-up"></a>`up`

```sml
val up : cursor -> cursor option
```

`up c` moves focus to the enclosing assignment or module, or `NONE` at module level.

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` descends into the first assignment or component, or `NONE`.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the next sibling module, assignment, or component, or `NONE`.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the previous sibling module, assignment, or component, or `NONE`.

### <a name="val-replacetype"></a>`replaceType`

```sml
val replaceType : cursor * Asn1Schema.asn_type -> cursor
```

`replaceType (c, newTy)` replaces the type of a focused `TypeAssign` losslessly.

### <a name="val-insertcomponentafter"></a>`insertComponentAfter`

```sml
val insertComponentAfter : cursor * Asn1Schema.component -> cursor
```

`insertComponentAfter (c, comp)` appends `comp` to the enclosing or focused `SEQUENCE`/`SET`.

### <a name="val-insertcomponentbefore"></a>`insertComponentBefore`

```sml
val insertComponentBefore : cursor * Asn1Schema.component -> cursor
```

`insertComponentBefore (c, comp)` inserts `comp` into the enclosing `SEQUENCE`/`SET`.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` deletes the focused assignment or component, returning focus on its parent.

---

<sub>Generated by runedoc from lib/asn1/asn1\_schema\_cursor\_sig.sml; do not edit.</sub>
