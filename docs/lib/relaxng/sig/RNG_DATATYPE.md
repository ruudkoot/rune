# signature RNG_DATATYPE

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; **RNG_DATATYPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/relaxng/rng\_datatype\_sig.sml](../../../../lib/relaxng/rng_datatype_sig.sml) |

## Synopsis

```sml
signature RNG_DATATYPE
structure RngDatatype :> RNG_DATATYPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RngDatatype`](../str/RngDatatype.md) | RELAX NG pluggable datatype library registry, built-in "" library (string, token), and W3C XML Schema Part 2 integration via XsdDatatypes (docs/plans/lib/relaxng.md, M2). | [lib/relaxng/rng\_datatype.sml](../../../../lib/relaxng/rng_datatype.sml) |

RELAX NG pluggable datatype library interface, built-in `""` library
(`string`, `token`), and W3C XML Schema Part 2 libraries over [`XsdDatatypes`](../../xsd/str/XsdDatatypes.md).

## Interface

<pre>
signature RNG_DATATYPE =
sig
  datatype <a href="#type-id_kind">id_kind</a> = datatype XsdDatatypes.id_kind
  type <a href="#type-context">context</a> = XsdDatatypes.datatype_context
  type <a href="#type-library">library</a> = {
    <a href="#fld-library.uri">uri</a> : string,
    <a href="#fld-library.isknowntype">isKnownType</a> : string -&gt; bool,
    <a href="#fld-library.idkindof">idKindOf</a> : string -&gt; id_kind,
    <a href="#fld-library.iscontextdependent">isContextDependent</a> : string -&gt; bool,
    <a href="#fld-library.checkparams">checkParams</a> : {typeName : string, params : (string * string) list} -&gt; (unit, string) Xsd.result,
    <a href="#fld-library.validate">validate</a> : {typeName : string, params : (string * string) list, context : context} -&gt; string -&gt; (unit, string) Xsd.result,
    <a href="#fld-library.valueequal">valueEqual</a> : {typeName : string, context1 : context, value1 : string, context2 : context, value2 : string} -&gt; bool
  }
  type <a href="#type-registry">registry</a>
  val <a href="#val-builtinlibrary">builtinLibrary</a> : library
  val <a href="#val-xsdlibrary">xsdLibrary</a> : library
  val <a href="#val-xsd11library">xsd11Library</a> : library
  val <a href="#val-defaultregistry">defaultRegistry</a> : registry
  val <a href="#val-register">register</a> : registry * library -&gt; registry
  val <a href="#val-find">find</a> : registry * string -&gt; library option
  val <a href="#val-normalizetoken">normalizeToken</a> : string -&gt; string
end
</pre>

### <a name="type-id_kind"></a>`id_kind`

```sml
datatype id_kind = datatype XsdDatatypes.id_kind
```

DTD-Compatibility ID classification for a datatype.

### <a name="type-context"></a>`context`

```sml
type context = XsdDatatypes.datatype_context
```

Evaluation context for context-sensitive datatypes (`QName`, `NOTATION`,
`ENTITY`, `ENTITIES`).

### <a name="type-library"></a>`library`

```sml
type library = {
  uri : string,
  isKnownType : string -> bool,
  idKindOf : string -> id_kind,
  isContextDependent : string -> bool,
  checkParams : {typeName : string, params : (string * string) list} -> (unit, string) Xsd.result,
  validate : {typeName : string, params : (string * string) list, context : context} -> string -> (unit, string) Xsd.result,
  valueEqual : {typeName : string, context1 : context, value1 : string, context2 : context, value2 : string} -> bool
}
```

A pluggable RELAX NG datatype library implementation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-library.uri"></a>`uri` | `string` |  |
| <a name="fld-library.isknowntype"></a>`isKnownType` | `string -> bool` |  |
| <a name="fld-library.idkindof"></a>`idKindOf` | `string -> id_kind` |  |
| <a name="fld-library.iscontextdependent"></a>`isContextDependent` | `string -> bool` |  |
| <a name="fld-library.checkparams"></a>`checkParams` | `{typeName : string, params : (string * string) list} -> (unit, string) Xsd.result` |  |
| <a name="fld-library.validate"></a>`validate` | `{typeName : string, params : (string * string) list, context : context} -> string -> (unit, string) Xsd.result` |  |
| <a name="fld-library.valueequal"></a>`valueEqual` | `{typeName : string, context1 : context, value1 : string, context2 : context, value2 : string} -> bool` |  |

### <a name="type-registry"></a>`registry`

```sml
type registry
```

Immutable map from datatype library URI to [`library`](#type-library).

### <a name="val-builtinlibrary"></a>`builtinLibrary`

```sml
val builtinLibrary : library
```

ISO/IEC 19757-2 built-in datatype library (`uri = ""`: `string` and `token`).

**Example** `#uri builtinLibrary = "" andalso #isKnownType builtinLibrary "token"`

### <a name="val-xsdlibrary"></a>`xsdLibrary`

```sml
val xsdLibrary : library
```

W3C XML Schema 1.0 Part 2 datatype library
(`"http://www.w3.org/2001/XMLSchema-datatypes"`) via [`XsdDatatypes`](../../xsd/str/XsdDatatypes.md).

**Example** `#uri xsdLibrary = XsdDatatypes.datatypesUri andalso #isKnownType xsdLibrary "integer"`

### <a name="val-xsd11library"></a>`xsd11Library`

```sml
val xsd11Library : library
```

W3C XML Schema 1.1 Part 2 datatype library (allows XSD 1.1 year `0000`
and `explicitTimezone` facet).

**Example** `#isKnownType xsd11Library "dateTimeStamp"`

### <a name="val-defaultregistry"></a>`defaultRegistry`

```sml
val defaultRegistry : registry
```

Default registry containing [`builtinLibrary`](#val-builtinlibrary) and [`xsdLibrary`](#val-xsdlibrary).

**Example** `isSome (find (defaultRegistry, "")) andalso isSome (find (defaultRegistry, XsdDatatypes.datatypesUri))`

### <a name="val-register"></a>`register`

```sml
val register : registry * library -> registry
```

`register (reg, lib)` adds or overrides `lib` in `reg` by `#uri lib`.

### <a name="val-find"></a>`find`

```sml
val find : registry * string -> library option
```

`find (reg, uri)` looks up the datatype library registered for `uri`.

### <a name="val-normalizetoken"></a>`normalizeToken`

```sml
val normalizeToken : string -> string
```

`normalizeToken s` collapses XML whitespace (`#x20`, `#x9`, `#xD`, `#xA`)
per ISO/IEC 19757-2 built-in `token` semantics.

**Example** `normalizeToken "  a\t\n b  " = "a b"`

---

<sub>Generated by runedoc from lib/relaxng/rng\_datatype\_sig.sml; do not edit.</sub>
