# signature RNG_COMPACT

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; **RNG_COMPACT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/relaxng/rng\_compact\_sig.sml](../../../../lib/relaxng/rng_compact_sig.sml) |

## Synopsis

```sml
signature RNG_COMPACT
structure RngCompact :> RNG_COMPACT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RngCompact`](../str/RngCompact.md) | ISO/IEC 19757-2 Annex C Compact Syntax (.rnc) parser, Wadler-Lindig pretty printer, and bidirectional .rng \<-\> .rnc converter (docs/plans/lib/relaxng.md, M5). | [lib/relaxng/rng\_compact.sml](../../../../lib/relaxng/rng_compact.sml) |

ISO/IEC 19757-2 Annex C Compact Syntax (`.rnc`) lexer, parser, `lib/pretty`
formatter, and lossless bidirectional `.rng <-> .rnc` converter.

Implements the normative Stage-0 `\x{H+}` Unicode escape pre-pass, all
declarations (`default namespace`, `namespace`, `datatypes`), all pattern
and name-class productions, quoted `\keyword` identifiers, single/double/
triple-quoted literals with `~` concatenation, `##` documentation comments,
`[...]` prefix annotations, and `>>` following annotations.

## Interface

<pre>
signature RNG_COMPACT =
sig
  datatype <a href="#type-role">role</a> = <a href="#con-keyword">Keyword</a> | <a href="#con-ident">Ident</a> | <a href="#con-literal">Literal</a> | <a href="#con-operator">Operator</a> | <a href="#con-annotation">Annotation</a> | <a href="#con-comment">Comment</a>
  val <a href="#val-parsestring">parseString</a> : {<a href="#fld-parsestring.baseuri">baseUri</a> : string option} -&gt; string -&gt; RngAst.schema_doc
  val <a href="#val-parsefile">parseFile</a> : string -&gt; RngAst.schema_doc
  val <a href="#val-todoc">toDoc</a> : RngAst.schema_doc -&gt; role Pretty.doc
  val <a href="#val-tostring">toString</a> : RngAst.schema_doc -&gt; string
  val <a href="#val-pretty">pretty</a> : int -&gt; RngAst.schema_doc -&gt; string
  val <a href="#val-xmltocompact">xmlToCompact</a> : Xml.document -&gt; string
  val <a href="#val-compacttoxml">compactToXml</a> : {<a href="#fld-compacttoxml.baseuri">baseUri</a> : string option} -&gt; string -&gt; Xml.document
end
</pre>

### <a name="type-role"></a>`role`

```sml
datatype role = Keyword | Ident | Literal | Operator | Annotation | Comment
```

Syntax highlighting roles attached to [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) output.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keyword"></a>`Keyword` |  |  |
| <a name="con-ident"></a>`Ident` |  |  |
| <a name="con-literal"></a>`Literal` |  |  |
| <a name="con-operator"></a>`Operator` |  |  |
| <a name="con-annotation"></a>`Annotation` |  |  |
| <a name="con-comment"></a>`Comment` |  |  |

### <a name="val-parsestring"></a>`parseString`

```sml
val parseString : {baseUri : string option} -> string -> RngAst.schema_doc
```

`parseString {baseUri} s` parses a RELAX NG Compact Syntax (`.rnc`)
schema string `s` into an unsimplified [`RngAst.schema_doc`](../sig/RNG_AST.md#type-schema_doc).

**Raises** [`RngAst.SchemaError`](../sig/RNG_AST.md#exn-schemaerror) on lexical, escape, or syntax errors.

**Example** `case #pattern (parseString {baseUri = NONE} "element a { empty }") of RngAst.PElement _ => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsestring.baseuri"></a>`baseUri` | `string option` |  |

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : string -> RngAst.schema_doc
```

`parseFile path` reads and parses a `.rnc` file at `path`.

**Raises** [`RngAst.SchemaError`](../sig/RNG_AST.md#exn-schemaerror) on I/O or syntax errors.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : RngAst.schema_doc -> role Pretty.doc
```

`toDoc doc` formats [`RngAst.schema_doc`](../sig/RNG_AST.md#type-schema_doc) as a Wadler-Lindig `role Pretty.doc`
in ISO/IEC 19757-2 Annex C Compact Syntax.

### <a name="val-tostring"></a>`toString`

```sml
val toString : RngAst.schema_doc -> string
```

`toString doc` renders `doc` in Compact Syntax at default 80-column width.

**Example** `String.isSubstring "element" (toString (parseString {baseUri = NONE} "element a { empty }"))`

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> RngAst.schema_doc -> string
```

`pretty width doc` renders `doc` in Compact Syntax laid out to `width` columns.

### <a name="val-xmltocompact"></a>`xmlToCompact`

```sml
val xmlToCompact : Xml.document -> string
```

`xmlToCompact doc` converts a RELAX NG XML `.rng` [`Xml.document`](../../xml/sig/XML.md#type-document) directly
into formatted Compact Syntax `.rnc` text.

**Example** `String.isSubstring "empty" (xmlToCompact (Xml.parse "<empty xmlns=\"http://relaxng.org/ns/structure/1.0\"/>"))`

### <a name="val-compacttoxml"></a>`compactToXml`

```sml
val compactToXml : {baseUri : string option} -> string -> Xml.document
```

`compactToXml {baseUri} s` converts Compact Syntax `.rnc` text `s` directly
into a RELAX NG XML `.rng` [`Xml.document`](../../xml/sig/XML.md#type-document).

**Example** `#localName (#name (#root (compactToXml {baseUri = NONE} "element a { text }"))) = "element"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compacttoxml.baseuri"></a>`baseUri` | `string option` |  |

---

<sub>Generated by runedoc from lib/relaxng/rng\_compact\_sig.sml; do not edit.</sub>
