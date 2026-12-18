# signature RNG_CONFIG

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; **RNG_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/relaxng/rng\_config\_sig.sml](../../../../lib/relaxng/rng_config_sig.sml) |

## Synopsis

```sml
signature RNG_CONFIG
structure RngConfig :> RNG_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RngConfig`](../str/RngConfig.md) | Immutable configuration and sandboxed directory resolver for lib/relaxng (docs/plans/lib/relaxng.md, M2). | [lib/relaxng/rng\_config.sml](../../../../lib/relaxng/rng_config.sml) |

Immutable configuration for RELAX NG schema compilation and validation.

## Interface

<pre>
signature RNG_CONFIG =
sig
  datatype <a href="#type-schema_syntax">schema_syntax</a> = <a href="#con-syntaxauto">SyntaxAuto</a> | <a href="#con-syntaxxml">SyntaxXml</a> | <a href="#con-syntaxcompact">SyntaxCompact</a>
  datatype <a href="#type-resolved_schema">resolved_schema</a> =
      <a href="#con-resolvedxml">ResolvedXml</a> of Xml.document
    | <a href="#con-resolvedcompact">ResolvedCompact</a> of {<a href="#fld-resolvedcompact.source">source</a> : string, <a href="#fld-resolvedcompact.baseuri">baseUri</a> : string option}
    | <a href="#con-resolvedbytes">ResolvedBytes</a> of {<a href="#fld-resolvedbytes.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-resolvedbytes.syntax">syntax</a> : schema_syntax, <a href="#fld-resolvedbytes.baseuri">baseUri</a> : string option}
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxincludedepth">maxIncludeDepth</a> : int,
    <a href="#fld-limits.maxpatternnodes">maxPatternNodes</a> : int,
    <a href="#fld-limits.maxmemoentries">maxMemoEntries</a> : int,
    <a href="#fld-limits.maxlisttokens">maxListTokens</a> : int,
    <a href="#fld-limits.maxtextbytes">maxTextBytes</a> : int,
    <a href="#fld-limits.maxidentries">maxIdEntries</a> : int,
    <a href="#fld-limits.maxerrors">maxErrors</a> : int
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-withdatatyperegistry">withDatatypeRegistry</a> : RngDatatype.registry -&gt; config -&gt; config
  val <a href="#val-withdatatypelibrary">withDatatypeLibrary</a> : RngDatatype.library -&gt; config -&gt; config
  val <a href="#val-withschemaresolver">withSchemaResolver</a> : (string -&gt; resolved_schema option) -&gt; config -&gt; config
  val <a href="#val-withdirectoryresolver">withDirectoryResolver</a> : string -&gt; config -&gt; config
  val <a href="#val-withxmlconfig">withXmlConfig</a> : XmlConfig.config -&gt; config -&gt; config
  val <a href="#val-withdtdcompatibility">withDtdCompatibility</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcheckididref">withCheckIdIdref</a> : bool -&gt; config -&gt; config
  val <a href="#val-withapplydefaultvalues">withApplyDefaultValues</a> : bool -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-withbaseuri">withBaseUri</a> : string option -&gt; config -&gt; config
  val <a href="#val-datatyperegistryof">datatypeRegistryOf</a> : config -&gt; RngDatatype.registry
  val <a href="#val-schemaresolverof">schemaResolverOf</a> : config -&gt; (string -&gt; resolved_schema option) option
  val <a href="#val-xmlconfigof">xmlConfigOf</a> : config -&gt; XmlConfig.config
  val <a href="#val-dtdcompatibilityof">dtdCompatibilityOf</a> : config -&gt; bool
  val <a href="#val-checkididrefof">checkIdIdrefOf</a> : config -&gt; bool
  val <a href="#val-applydefaultvaluesof">applyDefaultValuesOf</a> : config -&gt; bool
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
  val <a href="#val-baseuriof">baseUriOf</a> : config -&gt; string option
end
</pre>

### <a name="type-schema_syntax"></a>`schema_syntax`

```sml
datatype schema_syntax = SyntaxAuto | SyntaxXml | SyntaxCompact
```

Schema syntax hint for resolved external schemas.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntaxauto"></a>`SyntaxAuto` |  |  |
| <a name="con-syntaxxml"></a>`SyntaxXml` |  |  |
| <a name="con-syntaxcompact"></a>`SyntaxCompact` |  |  |

### <a name="type-resolved_schema"></a>`resolved_schema`

```sml
datatype resolved_schema =
    ResolvedXml of Xml.document
  | ResolvedCompact of {source : string, baseUri : string option}
  | ResolvedBytes of {bytes : Word8Vector.vector, syntax : schema_syntax, baseUri : string option}
```

External schema returned by a resolver callback for `<include>` and `<externalRef>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-resolvedxml"></a>`ResolvedXml` | `Xml.document` |  |
| <a name="con-resolvedcompact"></a>`ResolvedCompact` | `{source : string, baseUri : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedcompact.source"></a>`source` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedcompact.baseuri"></a>`baseUri` | `string option` |  |
| <a name="con-resolvedbytes"></a>`ResolvedBytes` | `{bytes : Word8Vector.vector, syntax : schema_syntax, baseUri : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedbytes.syntax"></a>`syntax` | `schema_syntax` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-resolvedbytes.baseuri"></a>`baseUri` | `string option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxIncludeDepth : int,
  maxPatternNodes : int,
  maxMemoEntries : int,
  maxListTokens : int,
  maxTextBytes : int,
  maxIdEntries : int,
  maxErrors : int
}
```

Resource caps guarding compilation and streaming validation against
exponential blowup and memory bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxincludedepth"></a>`maxIncludeDepth` | `int` |  |
| <a name="fld-limits.maxpatternnodes"></a>`maxPatternNodes` | `int` |  |
| <a name="fld-limits.maxmemoentries"></a>`maxMemoEntries` | `int` |  |
| <a name="fld-limits.maxlisttokens"></a>`maxListTokens` | `int` |  |
| <a name="fld-limits.maxtextbytes"></a>`maxTextBytes` | `int` |  |
| <a name="fld-limits.maxidentries"></a>`maxIdEntries` | `int` |  |
| <a name="fld-limits.maxerrors"></a>`maxErrors` | `int` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Immutable compiler and validator configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default offline-safe RELAX NG configuration.

Denies external schema I/O, registers built-in and W3C XSD 1.0 datatypes,
disables DTD Compatibility until requested, and enforces [`defaultLimits`](#val-defaultlimits).

**Example** `not (isSome (schemaResolverOf default)) andalso not (dtdCompatibilityOf default)`

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds applied by [`default`](#val-default).

**Example** `#maxIncludeDepth defaultLimits > 0 andalso #maxMemoEntries defaultLimits > 0`

### <a name="val-withdatatyperegistry"></a>`withDatatypeRegistry`

```sml
val withDatatypeRegistry : RngDatatype.registry -> config -> config
```

`withDatatypeRegistry reg cfg` sets the datatype library registry on `cfg`.

### <a name="val-withdatatypelibrary"></a>`withDatatypeLibrary`

```sml
val withDatatypeLibrary : RngDatatype.library -> config -> config
```

`withDatatypeLibrary lib cfg` registers `lib` into the datatype registry of `cfg`.

### <a name="val-withschemaresolver"></a>`withSchemaResolver`

```sml
val withSchemaResolver : (string -> resolved_schema option) -> config -> config
```

`withSchemaResolver f cfg` installs external schema loader callback `f` on `cfg`.

### <a name="val-withdirectoryresolver"></a>`withDirectoryResolver`

```sml
val withDirectoryResolver : string -> config -> config
```

`withDirectoryResolver dir cfg` resolves relative `<include>` and
`<externalRef>` files strictly beneath `dir`.

Rejects path traversal (`..`) escaping `dir`.

### <a name="val-withxmlconfig"></a>`withXmlConfig`

```sml
val withXmlConfig : XmlConfig.config -> config -> config
```

`withXmlConfig xc cfg` sets the [`XmlConfig.config`](../../xml/sig/XML_CONFIG.md#type-config) used to parse XML
schemas and instances.

### <a name="val-withdtdcompatibility"></a>`withDtdCompatibility`

```sml
val withDtdCompatibility : bool -> config -> config
```

`withDtdCompatibility b cfg` enables or disables full OASIS DTD
Compatibility 1.0 (both ID/IDREF checks and `a:defaultValue` checks).

### <a name="val-withcheckididref"></a>`withCheckIdIdref`

```sml
val withCheckIdIdref : bool -> config -> config
```

`withCheckIdIdref b cfg` enables or disables DTD Compatibility
`ID`/`IDREF`/`IDREFS` static and runtime checking.

### <a name="val-withapplydefaultvalues"></a>`withApplyDefaultValues`

```sml
val withApplyDefaultValues : bool -> config -> config
```

`withApplyDefaultValues b cfg` enables or disables DTD Compatibility
`a:defaultValue` static checking and Infoset augmentation.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` sets resource caps `lim` on `cfg`.

### <a name="val-withbaseuri"></a>`withBaseUri`

```sml
val withBaseUri : string option -> config -> config
```

`withBaseUri baseOpt cfg` sets the base URI for relative `href` resolution.

### <a name="val-datatyperegistryof"></a>`datatypeRegistryOf`

```sml
val datatypeRegistryOf : config -> RngDatatype.registry
```

`datatypeRegistryOf cfg` returns the active datatype registry.

### <a name="val-schemaresolverof"></a>`schemaResolverOf`

```sml
val schemaResolverOf : config -> (string -> resolved_schema option) option
```

`schemaResolverOf cfg` returns the configured external schema resolver, or `NONE`.

### <a name="val-xmlconfigof"></a>`xmlConfigOf`

```sml
val xmlConfigOf : config -> XmlConfig.config
```

`xmlConfigOf cfg` returns the XML parser configuration.

### <a name="val-dtdcompatibilityof"></a>`dtdCompatibilityOf`

```sml
val dtdCompatibilityOf : config -> bool
```

`dtdCompatibilityOf cfg` is `true` when either ID/IDREF checking or
`a:defaultValue` checking is enabled.

### <a name="val-checkididrefof"></a>`checkIdIdrefOf`

```sml
val checkIdIdrefOf : config -> bool
```

`checkIdIdrefOf cfg` is whether `ID`/`IDREF`/`IDREFS` checking is enabled.

### <a name="val-applydefaultvaluesof"></a>`applyDefaultValuesOf`

```sml
val applyDefaultValuesOf : config -> bool
```

`applyDefaultValuesOf cfg` is whether `a:defaultValue` augmentation is enabled.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the active resource limits.

### <a name="val-baseuriof"></a>`baseUriOf`

```sml
val baseUriOf : config -> string option
```

`baseUriOf cfg` returns the configured base URI, if any.

---

<sub>Generated by runedoc from lib/relaxng/rng\_config\_sig.sml; do not edit.</sub>
