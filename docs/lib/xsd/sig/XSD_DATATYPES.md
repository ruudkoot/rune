# signature XSD_DATATYPES

[XML Schema](../README.md) &rsaquo; XML and Web &rsaquo; **XSD_DATATYPES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/xsd/xsd\_datatypes\_sig.sml](../../../../lib/xsd/xsd_datatypes_sig.sml) |

## Synopsis

```sml
signature XSD_DATATYPES
structure XsdDatatypes :> XSD_DATATYPES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XsdDatatypes`](../str/XsdDatatypes.md) | Standalone W3C XML Schema 1.0 / 1.1 Part 2 datatype library for RELAX NG and standalone lexical validation over XsdModel, XsdSimple, and XdmAtomic (docs/plans/lib/relaxng.md, M1). | [lib/xsd/xsd\_datatypes.sml](../../../../lib/xsd/xsd_datatypes.sml) |

Standalone W3C XML Schema 1.0 / 1.1 Part 2 built-in datatype validation,
constraining facet parameters, exact value-space equality, and ID-type
classification over `XsdSimple` and [`XdmAtomic`](../../xdm/str/XdmAtomic.md).

Implements the concrete built-in atomic XSD datatypes plus the three
built-in list types (`NMTOKENS`, `IDREFS`, `ENTITIES`), following the
OASIS Guidelines for Using W3C XML Schema Datatypes with RELAX NG
(conjunctive `pattern` parameters, per-type facet applicability, and
rejecting `whiteSpace`/`enumeration` parameters).

## Interface

<pre>
signature XSD_DATATYPES =
sig
  val <a href="#val-datatypesuri">datatypesUri</a> : string
  datatype <a href="#type-id_kind">id_kind</a> =
      <a href="#con-idnone">IdNone</a>
    | <a href="#con-idtype">IdType</a>
    | <a href="#con-idreftype">IdRefType</a>
    | <a href="#con-idrefstype">IdRefsType</a>
  type <a href="#type-datatype_context">datatype_context</a> = {
    <a href="#fld-datatype_context.namespaces">namespaces</a> : (string option * string) list,
    <a href="#fld-datatype_context.unparsedentities">unparsedEntities</a> : string list,
    <a href="#fld-datatype_context.notations">notations</a> : string list
  }
  val <a href="#val-emptycontext">emptyContext</a> : datatype_context
  val <a href="#val-isknowntype">isKnownType</a> : string -&gt; bool
  val <a href="#val-idkindof">idKindOf</a> : string -&gt; id_kind
  val <a href="#val-iscontextdependent">isContextDependent</a> : string -&gt; bool
  val <a href="#val-checkparams">checkParams</a> : {
    <a href="#fld-checkparams.xsd1_0">xsd1_0</a> : bool,
    <a href="#fld-checkparams.typename">typeName</a> : string,
    <a href="#fld-checkparams.params">params</a> : (string * string) list
  } -&gt; (unit, string) Xsd.result
  val <a href="#val-validate">validate</a> : {
    <a href="#fld-validate.xsd1_0">xsd1_0</a> : bool,
    <a href="#fld-validate.typename">typeName</a> : string,
    <a href="#fld-validate.params">params</a> : (string * string) list,
    <a href="#fld-validate.context">context</a> : datatype_context
  } -&gt; string -&gt; (unit, string) Xsd.result
  val <a href="#val-valueequal">valueEqual</a> : {
    <a href="#fld-valueequal.xsd1_0">xsd1_0</a> : bool,
    <a href="#fld-valueequal.typename">typeName</a> : string,
    <a href="#fld-valueequal.context1">context1</a> : datatype_context,
    <a href="#fld-valueequal.value1">value1</a> : string,
    <a href="#fld-valueequal.context2">context2</a> : datatype_context,
    <a href="#fld-valueequal.value2">value2</a> : string
  } -&gt; bool
end
</pre>

### <a name="val-datatypesuri"></a>`datatypesUri`

```sml
val datatypesUri : string
```

The W3C XML Schema Part 2 datatype library URI
(`"http://www.w3.org/2001/XMLSchema-datatypes"`).

**Example** `datatypesUri = "http://www.w3.org/2001/XMLSchema-datatypes"`

### <a name="type-id_kind"></a>`id_kind`

```sml
datatype id_kind =
    IdNone
  | IdType
  | IdRefType
  | IdRefsType
```

DTD-Compatibility ID classification for an XSD Part 2 datatype.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-idnone"></a>`IdNone` |  |  |
| <a name="con-idtype"></a>`IdType` |  |  |
| <a name="con-idreftype"></a>`IdRefType` |  |  |
| <a name="con-idrefstype"></a>`IdRefsType` |  |  |

### <a name="type-datatype_context"></a>`datatype_context`

```sml
type datatype_context = {
  namespaces : (string option * string) list,
  unparsedEntities : string list,
  notations : string list
}
```

Evaluation context for context-sensitive XSD types (`QName`, `NOTATION`,
`ENTITY`, `ENTITIES`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-datatype_context.namespaces"></a>`namespaces` | `(string option * string) list` |  |
| <a name="fld-datatype_context.unparsedentities"></a>`unparsedEntities` | `string list` |  |
| <a name="fld-datatype_context.notations"></a>`notations` | `string list` |  |

### <a name="val-emptycontext"></a>`emptyContext`

```sml
val emptyContext : datatype_context
```

Empty datatype context with no namespaces, entities, or notations.

**Example** `null (#namespaces emptyContext) andalso null (#unparsedEntities emptyContext)`

### <a name="val-isknowntype"></a>`isKnownType`

```sml
val isKnownType : string -> bool
```

`isKnownType name` is `true` iff `name` is a concrete built-in XSD
Part 2 datatype.

Accepts all built-in atomic types plus `NMTOKENS`, `IDREFS`, and
`ENTITIES`, excluding `anySimpleType`, `anyAtomicType`, and
`untypedAtomic`.

**Example** `isKnownType "integer" andalso isKnownType "NMTOKENS" andalso not (isKnownType "anySimpleType")`

### <a name="val-idkindof"></a>`idKindOf`

```sml
val idKindOf : string -> id_kind
```

`idKindOf name` returns [`IdType`](#con-idtype) for `"ID"`, [`IdRefType`](#con-idreftype) for `"IDREF"`,
[`IdRefsType`](#con-idrefstype) for `"IDREFS"`, and [`IdNone`](#con-idnone) otherwise.

**Example** `idKindOf "ID" = IdType andalso idKindOf "IDREFS" = IdRefsType andalso idKindOf "string" = IdNone`

### <a name="val-iscontextdependent"></a>`isContextDependent`

```sml
val isContextDependent : string -> bool
```

`isContextDependent name` is `true` for `"QName"`, `"NOTATION"`,
`"ENTITY"`, and `"ENTITIES"`.

**Example** `isContextDependent "QName" andalso isContextDependent "ENTITY" andalso not (isContextDependent "integer")`

### <a name="val-checkparams"></a>`checkParams`

```sml
val checkParams : {
  xsd1_0 : bool,
  typeName : string,
  params : (string * string) list
} -> (unit, string) Xsd.result
```

`checkParams {xsd1_0, typeName, params}` validates constraining facet
parameters for `typeName`.

Follows W3C XML Schema Part 2 and the OASIS RELAX NG XSD Guidelines.

**Example** `case checkParams {xsd1_0 = true, typeName = "integer", params = [("minInclusive", "0"), ("maxInclusive", "100")]} of Xsd.Ok () => true | Xsd.Err _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkparams.xsd1_0"></a>`xsd1_0` | `bool` |  |
| <a name="fld-checkparams.typename"></a>`typeName` | `string` |  |
| <a name="fld-checkparams.params"></a>`params` | `(string * string) list` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : {
  xsd1_0 : bool,
  typeName : string,
  params : (string * string) list,
  context : datatype_context
} -> string -> (unit, string) Xsd.result
```

`validate {xsd1_0, typeName, params, context} lexical` checks whether
`lexical` is valid for `typeName` restricted by `params` under `context`.

**Example** `case validate {xsd1_0 = true, typeName = "int", params = [("minInclusive", "1")], context = emptyContext} "42" of Xsd.Ok () => true | Xsd.Err _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validate.xsd1_0"></a>`xsd1_0` | `bool` |  |
| <a name="fld-validate.typename"></a>`typeName` | `string` |  |
| <a name="fld-validate.params"></a>`params` | `(string * string) list` |  |
| <a name="fld-validate.context"></a>`context` | `datatype_context` |  |

### <a name="val-valueequal"></a>`valueEqual`

```sml
val valueEqual : {
  xsd1_0 : bool,
  typeName : string,
  context1 : datatype_context,
  value1 : string,
  context2 : datatype_context,
  value2 : string
} -> bool
```

`valueEqual {xsd1_0, typeName, context1, value1, context2, value2}` tests
exact W3C XSD Part 2 value-space equality between `value1` and `value2`.

`decimal "1.0"` equals `"01.00"`, `QName` resolves prefixes via each
context, and `float`/`double` equate `NaN` with `NaN` and `-0.0` with `0.0`.

**Example** `valueEqual {xsd1_0 = true, typeName = "decimal", context1 = emptyContext, value1 = "1.0", context2 = emptyContext, value2 = "01.00"}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-valueequal.xsd1_0"></a>`xsd1_0` | `bool` |  |
| <a name="fld-valueequal.typename"></a>`typeName` | `string` |  |
| <a name="fld-valueequal.context1"></a>`context1` | `datatype_context` |  |
| <a name="fld-valueequal.value1"></a>`value1` | `string` |  |
| <a name="fld-valueequal.context2"></a>`context2` | `datatype_context` |  |
| <a name="fld-valueequal.value2"></a>`value2` | `string` |  |

---

<sub>Generated by runedoc from lib/xsd/xsd\_datatypes\_sig.sml; do not edit.</sub>
