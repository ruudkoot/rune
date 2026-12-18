# signature XSD

[XML Schema](../README.md) &rsaquo; XML and Web &rsaquo; **XSD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/xsd/xsd\_sig.sml](../../../../lib/xsd/xsd_sig.sml) |

## Synopsis

```sml
signature XSD
structure Xsd :> XSD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Xsd`](../str/Xsd.md) |  | [lib/xsd/xsd.sml](../../../../lib/xsd/xsd.sml) |

XML Schema Definition Language (XSD) 1.1 Part 1 Structures and Part 2
user-defined simple types, Counting Automata, assertions, and PSVI.

Supports schema composition (`include`, chameleon namespaces, `import`,
`redefine`, XSD 1.1 `override`), all twelve XSD 1.1 simple-type facets plus
`<xs:assertion>`, Counting Automata for bounded `minOccurs`/`maxOccurs`
without state unfolding, extended `<xs:all>`, `<xs:openContent>`, negative
wildcards, weakened UPA, `<xs:alternative>`, `<xs:assert>`, identity
constraints (`unique`, `key`, `keyref`), and PSVI-annotated [`Xdm.node`](../../xdm/sig/XDM.md#type-node)
output over documents, streams and XDM trees.

## Contents

[Configuration](#configuration) &middot;
[Schema compilation](#schema-compilation) &middot;
[Instance validation and PSVI](#instance-validation-and-psvi) &middot;
[Schema component queries (for XQuery and XSLT integration)](#schema-component-queries-for-xquery-and-xslt-integration)

## Interface

<pre>
signature XSD =
sig
  datatype ('a, 'b) <a href="#type-result">result</a> =
      <a href="#con-ok">Ok</a> of 'a
    | <a href="#con-err">Err</a> of 'b
  type <a href="#type-schema">schema</a>
  type <a href="#type-config">config</a>
  datatype <a href="#type-validity">validity</a> =
      <a href="#con-valid">Valid</a>
    | <a href="#con-invalid">Invalid</a>
    | <a href="#con-notknown">NotKnown</a>
  datatype <a href="#type-validation_mode">validation_mode</a> =
      <a href="#con-strict">Strict</a>
    | <a href="#con-lax">Lax</a>
  type <a href="#type-validation_error">validation_error</a> = {
    <a href="#fld-validation_error.code">code</a> : string,
    <a href="#fld-validation_error.message">message</a> : string,
    <a href="#fld-validation_error.span">span</a> : XmlPos.span option,
    <a href="#fld-validation_error.path">path</a> : string
  }
  type <a href="#type-validation_result">validation_result</a> = {
    <a href="#fld-validation_result.valid">valid</a> : bool,
    <a href="#fld-validation_result.validity">validity</a> : validity,
    <a href="#fld-validation_result.psvi">psvi</a> : Xdm.node,
    <a href="#fld-validation_result.errors">errors</a> : validation_error list
  }
  exception <a href="#exn-schemaerror">SchemaError</a> of {
    <a href="#fld-schemaerror.code">code</a> : string,
    <a href="#fld-schemaerror.message">message</a> : string,
    <a href="#fld-schemaerror.span">span</a> : XmlPos.span option
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-withschemaresolver">withSchemaResolver</a> : (Uri.t -&gt; Xml.document option) -&gt; config -&gt; config
  val <a href="#val-withuristringresolver">withUriStringResolver</a> : (string -&gt; Xml.document option) -&gt; config -&gt; config
  val <a href="#val-withxsdversion1_0">withXsdVersion1_0</a> : bool -&gt; config -&gt; config
  val <a href="#val-withmaxcounterstates">withMaxCounterStates</a> : int option -&gt; config -&gt; config
  val <a href="#val-compiledocument">compileDocument</a> : config -&gt; Xml.document -&gt; schema
  val <a href="#val-compiledocuments">compileDocuments</a> : config -&gt; Xml.document list -&gt; schema
  val <a href="#val-validatedocument">validateDocument</a> : schema -&gt; Xml.document -&gt; validation_result
  val <a href="#val-validatestream">validateStream</a> : schema -&gt; XmlStream.reader -&gt; validation_result
  val <a href="#val-validatenode">validateNode</a> : schema -&gt; Xdm.node -&gt; validation_result
  val <a href="#val-validatenodewithmode">validateNodeWithMode</a> : schema * validation_mode * Xdm.node -&gt; validation_result
  val <a href="#val-validateelementastype">validateElementAsType</a> : schema * XmlName.qname * Xdm.node -&gt; validation_result
  val <a href="#val-validatesimpletype">validateSimpleType</a> : schema * XmlName.qname * string -&gt; (XdmAtomic.atomic list, validation_error list) result
  val <a href="#val-issubtype">isSubtype</a> : schema * XmlName.qname * XmlName.qname -&gt; bool
  val <a href="#val-hasglobalelement">hasGlobalElement</a> : schema * XmlName.qname -&gt; bool
  val <a href="#val-hasglobalattribute">hasGlobalAttribute</a> : schema * XmlName.qname -&gt; bool
  val <a href="#val-hastype">hasType</a> : schema * XmlName.qname -&gt; bool
  val <a href="#val-substitutiongroupmembers">substitutionGroupMembers</a> : schema * XmlName.qname -&gt; XmlName.qname list
end
</pre>

### <a name="type-result"></a>`result`

```sml
datatype ('a, 'b) result =
    Ok of 'a
  | Err of 'b
```

Result of validating a lexical value against a simple type: either the
typed atomic value list or one or more validation errors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ok"></a>`Ok` | `'a` |  |
| <a name="con-err"></a>`Err` | `'b` |  |

### <a name="type-schema"></a>`schema`

```sml
type schema
```

A compiled, immutable XML Schema 1.1 (or 1.0) schema component model.

### <a name="type-config"></a>`config`

```sml
type config
```

Immutable compiler configuration controlling XSD version, schema resolver,
and Counting Automaton state limits.

### <a name="type-validity"></a>`validity`

```sml
datatype validity =
    Valid
  | Invalid
  | NotKnown
```

Assessment outcome for a validated document or element node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valid"></a>`Valid` |  |  |
| <a name="con-invalid"></a>`Invalid` |  |  |
| <a name="con-notknown"></a>`NotKnown` |  |  |

### <a name="type-validation_mode"></a>`validation_mode`

```sml
datatype validation_mode =
    Strict
  | Lax
```

Validation strictness mode for tree validation ([`Strict`](#con-strict) or [`Lax`](#con-lax)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-lax"></a>`Lax` |  |  |

### <a name="type-validation_error"></a>`validation_error`

```sml
type validation_error = {
  code : string,
  message : string,
  span : XmlPos.span option,
  path : string
}
```

A single schema validation error with W3C `cvc-*` code, message, optional
source span, and element path.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_error.code"></a>`code` | `string` |  |
| <a name="fld-validation_error.message"></a>`message` | `string` |  |
| <a name="fld-validation_error.span"></a>`span` | `XmlPos.span option` |  |
| <a name="fld-validation_error.path"></a>`path` | `string` |  |

### <a name="type-validation_result"></a>`validation_result`

```sml
type validation_result = {
  valid : bool,
  validity : validity,
  psvi : Xdm.node,
  errors : validation_error list
}
```

Result of schema validation carrying overall validity, PSVI-annotated XDM
tree, and all collected validation errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_result.valid"></a>`valid` | `bool` |  |
| <a name="fld-validation_result.validity"></a>`validity` | `validity` |  |
| <a name="fld-validation_result.psvi"></a>`psvi` | `Xdm.node` |  |
| <a name="fld-validation_result.errors"></a>`errors` | `validation_error list` |  |

### <a name="exn-schemaerror"></a>`SchemaError`

```sml
exception SchemaError of {
  code : string,
  message : string,
  span : XmlPos.span option
}
```

Raised when a schema document is malformed, violates schema-for-schemas
rules, fails EDC/UPA checks, or has an invalid XPath expression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schemaerror.code"></a>`code` | `string` |  |
| <a name="fld-schemaerror.message"></a>`message` | `string` |  |
| <a name="fld-schemaerror.span"></a>`span` | `XmlPos.span option` |  |

## Configuration

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default XSD 1.1 configuration with schema resolver denied, assertions
enabled, and bounded counter state limit.

**Example** `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"n\" type=\"xs:int\"/></xs:schema>") in #valid (validateDocument s (Xml.parse "<n>42</n>")) end`

### <a name="val-withschemaresolver"></a>`withSchemaResolver`

```sml
val withSchemaResolver : (Uri.t -> Xml.document option) -> config -> config
```

`withSchemaResolver f cfg` sets external schema loader callback `f` on `cfg`.

### <a name="val-withuristringresolver"></a>`withUriStringResolver`

```sml
val withUriStringResolver : (string -> Xml.document option) -> config -> config
```

`withUriStringResolver f cfg` sets external schema loader `f` receiving
resolved URI strings on `cfg`.

### <a name="val-withxsdversion1_0"></a>`withXsdVersion1_0`

```sml
val withXsdVersion1_0 : bool -> config -> config
```

`withXsdVersion1_0 b cfg` selects strict XSD 1.0 mode when `b` is `true`,
or XSD 1.1 mode when `b` is `false`.

### <a name="val-withmaxcounterstates"></a>`withMaxCounterStates`

```sml
val withMaxCounterStates : int option -> config -> config
```

`withMaxCounterStates nOpt cfg` caps concurrent Counting Automaton states
per content model (`NONE` disables the cap).

## Schema compilation

### <a name="val-compiledocument"></a>`compileDocument`

```sml
val compileDocument : config -> Xml.document -> schema
```

`compileDocument cfg doc` compiles a single `<xs:schema>` XML document.

**Raises** [`SchemaError`](#exn-schemaerror) if `doc` is not a valid schema or violates EDC, UPA,
or XPath compilation rules.

### <a name="val-compiledocuments"></a>`compileDocuments`

```sml
val compileDocuments : config -> Xml.document list -> schema
```

`compileDocuments cfg docs` compiles and composes schema documents `docs`.

**Raises** [`SchemaError`](#exn-schemaerror) if any schema is invalid or declarations conflict.

## Instance validation and PSVI

### <a name="val-validatedocument"></a>`validateDocument`

```sml
val validateDocument : schema -> Xml.document -> validation_result
```

`validateDocument schema doc` validates `doc` against `schema` and returns
its PSVI-annotated [`Xdm.node`](../../xdm/sig/XDM.md#type-node) and error list.

**Example** `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\" type=\"xs:integer\"/></xs:schema>") in not (#valid (validateDocument s (Xml.parse "<r>abc</r>"))) end`

### <a name="val-validatestream"></a>`validateStream`

```sml
val validateStream : schema -> XmlStream.reader -> validation_result
```

`validateStream schema reader` validates `reader` in one pass with source
spans and returns its PSVI-annotated [`Xdm.node`](../../xdm/sig/XDM.md#type-node) and errors.

**Example** `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"x\" type=\"xs:boolean\"/></xs:schema>") val r = XmlStream.fromString XmlConfig.default "<x>true</x>" in #valid (validateStream s r) end`

### <a name="val-validatenode"></a>`validateNode`

```sml
val validateNode : schema -> Xdm.node -> validation_result
```

`validateNode schema node` validates XDM document or element `node` in
strict mode and returns its PSVI-annotated [`Xdm.node`](../../xdm/sig/XDM.md#type-node).

### <a name="val-validatenodewithmode"></a>`validateNodeWithMode`

```sml
val validateNodeWithMode : schema * validation_mode * Xdm.node -> validation_result
```

`validateNodeWithMode (schema, mode, node)` validates XDM `node` under
[`Strict`](#con-strict) or [`Lax`](#con-lax) validation mode.

### <a name="val-validateelementastype"></a>`validateElementAsType`

```sml
val validateElementAsType : schema * XmlName.qname * Xdm.node -> validation_result
```

`validateElementAsType (schema, typeName, node)` validates element or
document `node` directly against named type `typeName`.

### <a name="val-validatesimpletype"></a>`validateSimpleType`

```sml
val validateSimpleType : schema * XmlName.qname * string -> (XdmAtomic.atomic list, validation_error list) result
```

`validateSimpleType (schema, typeName, lexical)` validates lexical string
`lexical` against simple type `typeName`.

**Example** `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"even\"><xs:restriction base=\"xs:integer\"><xs:assertion test=\"$value mod 2 eq 0\"/></xs:restriction></xs:simpleType></xs:schema>") in case validateSimpleType (s, {uri = NONE, localName = "even", prefix = NONE}, "42") of Ok [_] => true | _ => false end`

## Schema component queries (for XQuery and XSLT integration)

### <a name="val-issubtype"></a>`isSubtype`

```sml
val isSubtype : schema * XmlName.qname * XmlName.qname -> bool
```

`isSubtype (schema, sub, sup)` reports whether type `sub` derives from
type `sup` in `schema` or the XSD 1.1 built-in type hierarchy.

**Example** `let val s = compileDocument defaultConfig (Xml.parse "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"/>") val xsInt = {uri = SOME XdmAtomic.xsNamespace, localName = "int", prefix = SOME "xs"} val xsDec = {uri = SOME XdmAtomic.xsNamespace, localName = "decimal", prefix = SOME "xs"} in isSubtype (s, xsInt, xsDec) end`

### <a name="val-hasglobalelement"></a>`hasGlobalElement`

```sml
val hasGlobalElement : schema * XmlName.qname -> bool
```

`hasGlobalElement (schema, qname)` reports whether `schema` declares a
global element with expanded name `qname`.

### <a name="val-hasglobalattribute"></a>`hasGlobalAttribute`

```sml
val hasGlobalAttribute : schema * XmlName.qname -> bool
```

`hasGlobalAttribute (schema, qname)` reports whether `schema` declares a
global attribute with expanded name `qname`.

### <a name="val-hastype"></a>`hasType`

```sml
val hasType : schema * XmlName.qname -> bool
```

`hasType (schema, qname)` reports whether `qname` is a declared user type
or XSD 1.1 built-in type in `schema`.

### <a name="val-substitutiongroupmembers"></a>`substitutionGroupMembers`

```sml
val substitutionGroupMembers : schema * XmlName.qname -> XmlName.qname list
```

`substitutionGroupMembers (schema, head)` returns all concrete global
element names in the substitution group of `head` (including `head`).

---

<sub>Generated by runedoc from lib/xsd/xsd\_sig.sml; do not edit.</sub>
