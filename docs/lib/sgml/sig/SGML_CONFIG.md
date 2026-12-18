# signature SGML_CONFIG

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_config\_sig.sml](../../../../lib/sgml/sgml_config_sig.sml) |

## Synopsis

```sml
signature SGML_CONFIG
structure SgmlConfig :> SGML_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlConfig`](../str/SgmlConfig.md) | Abstract parser, validator, and entity-resolution configuration for lib/sgml. | [lib/sgml/sgml\_config.sml](../../../../lib/sgml/sgml_config.sml) |

Abstract parser, validator, and entity-resolution configuration for `lib/sgml`.

By default, external entity fetching is disabled ([`Deny`](#con-deny)) for XXE safety and
configurable DoS limits guard entity expansion, nesting, and DFA compilation.

## Interface

<pre>
signature SGML_CONFIG =
sig
  datatype <a href="#type-entity_kind">entity_kind</a> =
      <a href="#con-documententity">DocumentEntity</a>
    | <a href="#con-dtdentity">DtdEntity</a>
    | <a href="#con-lpdentity">LpdEntity</a>
    | <a href="#con-generalentity">GeneralEntity</a>
    | <a href="#con-parameterentity">ParameterEntity</a>
    | <a href="#con-subdocentity">SubdocEntity</a>
    | <a href="#con-dataentity">DataEntity</a>
  type <a href="#type-external_request">external_request</a> = {
    <a href="#fld-external_request.kind">kind</a> : entity_kind,
    <a href="#fld-external_request.name">name</a> : string option,
    <a href="#fld-external_request.publicid">publicId</a> : string option,
    <a href="#fld-external_request.systemid">systemId</a> : string option,
    <a href="#fld-external_request.baseuri">baseUri</a> : string option
  }
  datatype <a href="#type-external_input">external_input</a> =
      <a href="#con-bytes">Bytes</a> of {
        <a href="#fld-bytes.bytes">bytes</a> : Word8Vector.vector,
        <a href="#fld-bytes.encoding">encoding</a> : Encoding.scheme option,
        <a href="#fld-bytes.systemid">systemId</a> : string option
      }
    | <a href="#con-text">Text</a> of {
        <a href="#fld-text.text">text</a> : string,
        <a href="#fld-text.systemid">systemId</a> : string option
      }
    | <a href="#con-stream">Stream</a> of {
        <a href="#fld-stream.stream">stream</a> : BinIO.instream,
        <a href="#fld-stream.close">close</a> : bool,
        <a href="#fld-stream.encoding">encoding</a> : Encoding.scheme option,
        <a href="#fld-stream.systemid">systemId</a> : string option
      }
  datatype <a href="#type-resolver">resolver</a> =
      <a href="#con-deny">Deny</a>
    | <a href="#con-catalog">Catalog</a> of {
        <a href="#fld-catalog.catalog">catalog</a> : SgmlCatalog.catalog,
        <a href="#fld-catalog.allowfilesystem">allowFilesystem</a> : bool,
        <a href="#fld-catalog.offlineisoentities">offlineIsoEntities</a> : bool
      }
    | <a href="#con-inmemory">InMemory</a> of {
        <a href="#fld-inmemory.bypublic">byPublic</a> : (string * string) list,
        <a href="#fld-inmemory.bysystem">bySystem</a> : (string * string) list,
        <a href="#fld-inmemory.byentity">byEntity</a> : (string * string) list
      }
    | <a href="#con-custom">Custom</a> of external_request -&gt; external_input option
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxelementdepth">maxElementDepth</a> : int option,
    <a href="#fld-limits.maxentitydepth">maxEntityDepth</a> : int option,
    <a href="#fld-limits.maxentityexpansions">maxEntityExpansions</a> : int option,
    <a href="#fld-limits.maxexpandedbytes">maxExpandedBytes</a> : int option,
    <a href="#fld-limits.maxattributes">maxAttributes</a> : int option,
    <a href="#fld-limits.maxtokenbytes">maxTokenBytes</a> : int option,
    <a href="#fld-limits.maxdtdstates">maxDtdStates</a> : int option,
    <a href="#fld-limits.maxsubdocdepth">maxSubdocDepth</a> : int option,
    <a href="#fld-limits.maxconcurinstances">maxConcurInstances</a> : int option,
    <a href="#fld-limits.maxcatalogdepth">maxCatalogDepth</a> : int option
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-strictiso8879">strictIso8879</a> : config
  val <a href="#val-websgml">webSgml</a> : config
  val <a href="#val-html4">html4</a> : config
  val <a href="#val-docbook4">docbook4</a> : config
  val <a href="#val-iso15445">iso15445</a> : config
  val <a href="#val-xml10">xml10</a> : config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-withdecl">withDecl</a> : SgmlDecl.decl -&gt; config -&gt; config
  val <a href="#val-withallowinlinedecl">withAllowInlineDecl</a> : bool -&gt; config -&gt; config
  val <a href="#val-withresolver">withResolver</a> : resolver -&gt; config -&gt; config
  val <a href="#val-withcatalog">withCatalog</a> : SgmlCatalog.catalog -&gt; config -&gt; config
  val <a href="#val-withbaseuri">withBaseUri</a> : string option -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-withencoding">withEncoding</a> : Encoding.scheme option -&gt; config -&gt; config
  val <a href="#val-withactivedoctypes">withActiveDoctypes</a> : string list -&gt; config -&gt; config
  val <a href="#val-withactivelinktypes">withActiveLinktypes</a> : string list -&gt; config -&gt; config
  val <a href="#val-withincludeentities">withIncludeEntities</a> : string list -&gt; config -&gt; config
  val <a href="#val-withcheckcapacity">withCheckCapacity</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcheckquantity">withCheckQuantity</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportcomments">withReportComments</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportpis">withReportPIs</a> : bool -&gt; config -&gt; config
  val <a href="#val-withreportlexical">withReportLexical</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcoalescetext">withCoalesceText</a> : bool -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-declof">declOf</a> : config -&gt; SgmlDecl.decl
  val <a href="#val-allowinlinedeclof">allowInlineDeclOf</a> : config -&gt; bool
  val <a href="#val-resolverof">resolverOf</a> : config -&gt; resolver
  val <a href="#val-baseuriof">baseUriOf</a> : config -&gt; string option
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
  val <a href="#val-encodingof">encodingOf</a> : config -&gt; Encoding.scheme option
  val <a href="#val-activedoctypesof">activeDoctypesOf</a> : config -&gt; string list
  val <a href="#val-activelinktypesof">activeLinktypesOf</a> : config -&gt; string list
  val <a href="#val-includeentitiesof">includeEntitiesOf</a> : config -&gt; string list
  val <a href="#val-checkcapacityof">checkCapacityOf</a> : config -&gt; bool
  val <a href="#val-checkquantityof">checkQuantityOf</a> : config -&gt; bool
  val <a href="#val-reportcommentsof">reportCommentsOf</a> : config -&gt; bool
  val <a href="#val-reportpisof">reportPIsOf</a> : config -&gt; bool
  val <a href="#val-reportlexicalof">reportLexicalOf</a> : config -&gt; bool
  val <a href="#val-coalescetextof">coalesceTextOf</a> : config -&gt; bool
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
end
</pre>

### <a name="type-entity_kind"></a>`entity_kind`

```sml
datatype entity_kind =
    DocumentEntity
  | DtdEntity
  | LpdEntity
  | GeneralEntity
  | ParameterEntity
  | SubdocEntity
  | DataEntity
```

Role of an entity being requested or recorded in an entity inventory.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-documententity"></a>`DocumentEntity` |  |  |
| <a name="con-dtdentity"></a>`DtdEntity` |  |  |
| <a name="con-lpdentity"></a>`LpdEntity` |  |  |
| <a name="con-generalentity"></a>`GeneralEntity` |  |  |
| <a name="con-parameterentity"></a>`ParameterEntity` |  |  |
| <a name="con-subdocentity"></a>`SubdocEntity` |  |  |
| <a name="con-dataentity"></a>`DataEntity` |  |  |

### <a name="type-external_request"></a>`external_request`

```sml
type external_request = {
  kind : entity_kind,
  name : string option,
  publicId : string option,
  systemId : string option,
  baseUri : string option
}
```

FSI-ready external entity request (ISO 8879 + future ISO/IEC 10744 A.6).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-external_request.kind"></a>`kind` | `entity_kind` |  |
| <a name="fld-external_request.name"></a>`name` | `string option` |  |
| <a name="fld-external_request.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-external_request.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-external_request.baseuri"></a>`baseUri` | `string option` |  |

### <a name="type-external_input"></a>`external_input`

```sml
datatype external_input =
    Bytes of {
      bytes : Word8Vector.vector,
      encoding : Encoding.scheme option,
      systemId : string option
    }
  | Text of {
      text : string,
      systemId : string option
    }
  | Stream of {
      stream : BinIO.instream,
      close : bool,
      encoding : Encoding.scheme option,
      systemId : string option
    }
```

Input payload returned by an external entity resolver.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bytes"></a>`Bytes` | `{ bytes : Word8Vector.vector, encoding : Encoding.scheme option, systemId : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bytes.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bytes.systemid"></a>`systemId` | `string option` |  |
| <a name="con-text"></a>`Text` | `{ text : string, systemId : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.systemid"></a>`systemId` | `string option` |  |
| <a name="con-stream"></a>`Stream` | `{ stream : BinIO.instream, close : bool, encoding : Encoding.scheme option, systemId : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.stream"></a>`stream` | `BinIO.instream` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.close"></a>`close` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.systemid"></a>`systemId` | `string option` |  |

### <a name="type-resolver"></a>`resolver`

```sml
datatype resolver =
    Deny
  | Catalog of {
      catalog : SgmlCatalog.catalog,
      allowFilesystem : bool,
      offlineIsoEntities : bool
    }
  | InMemory of {
      byPublic : (string * string) list,
      bySystem : (string * string) list,
      byEntity : (string * string) list
    }
  | Custom of external_request -> external_input option
```

External entity resolution policy. [`Deny`](#con-deny) is the XXE-safe default;
[`InMemory`](#con-inmemory) directly supports isolated tests and future SDIF unpacking.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deny"></a>`Deny` |  |  |
| <a name="con-catalog"></a>`Catalog` | `{ catalog : SgmlCatalog.catalog, allowFilesystem : bool, offlineIsoEntities : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-catalog.catalog"></a>`catalog` | `SgmlCatalog.catalog` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-catalog.allowfilesystem"></a>`allowFilesystem` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-catalog.offlineisoentities"></a>`offlineIsoEntities` | `bool` |  |
| <a name="con-inmemory"></a>`InMemory` | `{ byPublic : (string * string) list, bySystem : (string * string) list, byEntity : (string * string) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inmemory.bypublic"></a>`byPublic` | `(string * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inmemory.bysystem"></a>`bySystem` | `(string * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inmemory.byentity"></a>`byEntity` | `(string * string) list` |  |
| <a name="con-custom"></a>`Custom` | `external_request -> external_input option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxInputBytes : int option,
  maxElementDepth : int option,
  maxEntityDepth : int option,
  maxEntityExpansions : int option,
  maxExpandedBytes : int option,
  maxAttributes : int option,
  maxTokenBytes : int option,
  maxDtdStates : int option,
  maxSubdocDepth : int option,
  maxConcurInstances : int option,
  maxCatalogDepth : int option
}
```

Resource caps preventing entity/AND-model/recursion DoS attacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxelementdepth"></a>`maxElementDepth` | `int option` |  |
| <a name="fld-limits.maxentitydepth"></a>`maxEntityDepth` | `int option` |  |
| <a name="fld-limits.maxentityexpansions"></a>`maxEntityExpansions` | `int option` |  |
| <a name="fld-limits.maxexpandedbytes"></a>`maxExpandedBytes` | `int option` |  |
| <a name="fld-limits.maxattributes"></a>`maxAttributes` | `int option` |  |
| <a name="fld-limits.maxtokenbytes"></a>`maxTokenBytes` | `int option` |  |
| <a name="fld-limits.maxdtdstates"></a>`maxDtdStates` | `int option` |  |
| <a name="fld-limits.maxsubdocdepth"></a>`maxSubdocDepth` | `int option` |  |
| <a name="fld-limits.maxconcurinstances"></a>`maxConcurInstances` | `int option` |  |
| <a name="fld-limits.maxcatalogdepth"></a>`maxCatalogDepth` | `int option` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Immutable parser and validator configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default configuration (`openspImplied` declaration, [`Deny`](#con-deny) resolver,
[`defaultLimits`](#val-defaultlimits)).

**Example** `SgmlDecl.isoVersionOf (SgmlConfig.declOf SgmlConfig.default) = "ISO 8879:1986"`

### <a name="val-strictiso8879"></a>`strictIso8879`

```sml
val strictIso8879 : config
```

Strict ISO 8879:1986 Reference Concrete Syntax preset with `CAPACITY`/
`QUANTITY` checking enabled.

### <a name="val-websgml"></a>`webSgml`

```sml
val webSgml : config
```

ISO 8879 TC2 Annex K WebSGML preset (`IMPLYDEF` enabled).

### <a name="val-html4"></a>`html4`

```sml
val html4 : config
```

W3C HTML 4.01 SGML preset ([`SgmlDecl.html4`](../sig/SGML_DECL.md#val-html4)).

### <a name="val-docbook4"></a>`docbook4`

```sml
val docbook4 : config
```

OASIS DocBook 4.5 SGML preset ([`SgmlDecl.docbook4`](../sig/SGML_DECL.md#val-docbook4)).

### <a name="val-iso15445"></a>`iso15445`

```sml
val iso15445 : config
```

ISO/IEC 15445:2000 (ISO-HTML) SGML preset ([`SgmlDecl.iso15445`](../sig/SGML_DECL.md#val-iso15445)).

### <a name="val-xml10"></a>`xml10`

```sml
val xml10 : config
```

XML 1.0 as a WebSGML profile ([`SgmlDecl.xml10`](../sig/SGML_DECL.md#val-xml10)).

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default bounded resource caps.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

All resource caps disabled (`NONE`), for trusted inputs only.

### <a name="val-withdecl"></a>`withDecl`

```sml
val withDecl : SgmlDecl.decl -> config -> config
```

`withDecl d cfg` sets the implied SGML declaration to `d`.

### <a name="val-withallowinlinedecl"></a>`withAllowInlineDecl`

```sml
val withAllowInlineDecl : bool -> config -> config
```

`withAllowInlineDecl b cfg` allows or forbids an inline `<!SGML ...>`
declaration at the start of the document entity (default `true`).

### <a name="val-withresolver"></a>`withResolver`

```sml
val withResolver : resolver -> config -> config
```

`withResolver r cfg` sets the external entity resolver to `r`.

### <a name="val-withcatalog"></a>`withCatalog`

```sml
val withCatalog : SgmlCatalog.catalog -> config -> config
```

`withCatalog cat cfg` enables filesystem + offline ISO entity resolution
through OASIS TR 9401 catalog `cat`.

### <a name="val-withbaseuri"></a>`withBaseUri`

```sml
val withBaseUri : string option -> config -> config
```

`withBaseUri u cfg` sets the initial base URI for relative `SYSTEM` IDs.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName s cfg` sets the diagnostic label for the document entity.

### <a name="val-withencoding"></a>`withEncoding`

```sml
val withEncoding : Encoding.scheme option -> config -> config
```

`withEncoding e cfg` overrides input byte-stream encoding detection.

### <a name="val-withactivedoctypes"></a>`withActiveDoctypes`

```sml
val withActiveDoctypes : string list -> config -> config
```

`withActiveDoctypes names cfg` activates concurrent DTDs (`CONCUR`,
mirroring `onsgmls -a`).

### <a name="val-withactivelinktypes"></a>`withActiveLinktypes`

```sml
val withActiveLinktypes : string list -> config -> config
```

`withActiveLinktypes names cfg` activates Link Process Definitions
(`LINK`, mirroring `onsgmls -a`).

### <a name="val-withincludeentities"></a>`withIncludeEntities`

```sml
val withIncludeEntities : string list -> config -> config
```

`withIncludeEntities names cfg` predeclares parameter entities as
`"INCLUDE"` (mirroring `onsgmls -i`).

### <a name="val-withcheckcapacity"></a>`withCheckCapacity`

```sml
val withCheckCapacity : bool -> config -> config
```

`withCheckCapacity b cfg` enables strict Clause 13.2 `CAPACITY` checking.

### <a name="val-withcheckquantity"></a>`withCheckQuantity`

```sml
val withCheckQuantity : bool -> config -> config
```

`withCheckQuantity b cfg` enables strict `QUANTITY` enforcement.

### <a name="val-withreportcomments"></a>`withReportComments`

```sml
val withReportComments : bool -> config -> config
```

`withReportComments b cfg` controls comment event emission (default `true`).

### <a name="val-withreportpis"></a>`withReportPIs`

```sml
val withReportPIs : bool -> config -> config
```

`withReportPIs b cfg` controls PI event emission (default `true`).

### <a name="val-withreportlexical"></a>`withReportLexical`

```sml
val withReportLexical : bool -> config -> config
```

`withReportLexical b cfg` emits `EntityRefStart`/`End` and
`MarkedSectionStart`/`End` events (default `false`).

### <a name="val-withcoalescetext"></a>`withCoalesceText`

```sml
val withCoalesceText : bool -> config -> config
```

`withCoalesceText b cfg` coalesces adjacent character runs in [`SgmlStream`](../str/SgmlStream.md).

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits l cfg` sets DoS resource limits `l`.

### <a name="val-declof"></a>`declOf`

```sml
val declOf : config -> SgmlDecl.decl
```

`declOf cfg` returns the implied SGML declaration of `cfg`.

### <a name="val-allowinlinedeclof"></a>`allowInlineDeclOf`

```sml
val allowInlineDeclOf : config -> bool
```

`allowInlineDeclOf cfg` returns whether inline `<!SGML>` is permitted.

### <a name="val-resolverof"></a>`resolverOf`

```sml
val resolverOf : config -> resolver
```

`resolverOf cfg` returns the external entity resolver of `cfg`.

### <a name="val-baseuriof"></a>`baseUriOf`

```sml
val baseUriOf : config -> string option
```

`baseUriOf cfg` returns the configured initial base URI, if any.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` returns the configured diagnostic source label.

### <a name="val-encodingof"></a>`encodingOf`

```sml
val encodingOf : config -> Encoding.scheme option
```

`encodingOf cfg` returns any forced transport encoding.

### <a name="val-activedoctypesof"></a>`activeDoctypesOf`

```sml
val activeDoctypesOf : config -> string list
```

`activeDoctypesOf cfg` returns active `CONCUR` doctype names.

### <a name="val-activelinktypesof"></a>`activeLinktypesOf`

```sml
val activeLinktypesOf : config -> string list
```

`activeLinktypesOf cfg` returns active `LINK` linktype names.

### <a name="val-includeentitiesof"></a>`includeEntitiesOf`

```sml
val includeEntitiesOf : config -> string list
```

`includeEntitiesOf cfg` returns predeclared `"INCLUDE"` parameter entities.

### <a name="val-checkcapacityof"></a>`checkCapacityOf`

```sml
val checkCapacityOf : config -> bool
```

`checkCapacityOf cfg` returns whether strict `CAPACITY` checking is active.

### <a name="val-checkquantityof"></a>`checkQuantityOf`

```sml
val checkQuantityOf : config -> bool
```

`checkQuantityOf cfg` returns whether strict `QUANTITY` checking is active.

### <a name="val-reportcommentsof"></a>`reportCommentsOf`

```sml
val reportCommentsOf : config -> bool
```

`reportCommentsOf cfg` returns whether comments are emitted in streams.

### <a name="val-reportpisof"></a>`reportPIsOf`

```sml
val reportPIsOf : config -> bool
```

`reportPIsOf cfg` returns whether PIs are emitted in streams.

### <a name="val-reportlexicalof"></a>`reportLexicalOf`

```sml
val reportLexicalOf : config -> bool
```

`reportLexicalOf cfg` returns whether entity/marked-section boundaries are emitted.

### <a name="val-coalescetextof"></a>`coalesceTextOf`

```sml
val coalesceTextOf : config -> bool
```

`coalesceTextOf cfg` returns whether [`SgmlStream`](../str/SgmlStream.md) coalesces adjacent text.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the active resource limits of `cfg`.

---

<sub>Generated by runedoc from lib/sgml/sgml\_config\_sig.sml; do not edit.</sub>
