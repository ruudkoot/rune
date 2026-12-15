# signature SGML_CATALOG

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_CATALOG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_catalog\_sig.sml](../../../../lib/sgml/sgml_catalog_sig.sml) |

## Synopsis

```sml
signature SGML_CATALOG
structure SgmlCatalog :> SGML_CATALOG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlCatalog`](../str/SgmlCatalog.md) | OASIS TR 9401:1997 (SGML Open Catalog) parser &amp; resolver, ISO 8879 Clause 10.2.2 Formal Public Identifier validator, and offline ISO entity bridge over lib/entities and lib/uri. | [lib/sgml/sgml\_catalog.sml](../../../../lib/sgml/sgml_catalog.sml) |

OASIS TR 9401:1997 (SGML Open Catalog) parser and resolver, ISO 8879
Clause 10.2.2 Formal Public Identifier (FPI) parser/validator, and offline
ISO 8879 entity-set bridge over `lib/entities`.

## Interface

<pre>
signature SGML_CATALOG =
sig
  datatype <a href="#type-owner_kind">owner_kind</a> = <a href="#con-isoowner">IsoOwner</a> | <a href="#con-registeredowner">RegisteredOwner</a> | <a href="#con-unregisteredowner">UnregisteredOwner</a>
  type <a href="#type-fpi">fpi</a> = {
    <a href="#fld-fpi.ownerkind">ownerKind</a> : owner_kind,
    <a href="#fld-fpi.ownerid">ownerId</a> : string,
    <a href="#fld-fpi.textclass">textClass</a> : string,
    <a href="#fld-fpi.unavailable">unavailable</a> : bool,
    <a href="#fld-fpi.description">description</a> : string,
    <a href="#fld-fpi.language">language</a> : string,
    <a href="#fld-fpi.displayversion">displayVersion</a> : string option
  }
  val <a href="#val-parsefpi">parseFpi</a> : string -&gt; fpi option
  val <a href="#val-normalizepublicid">normalizePublicId</a> : string -&gt; string
  val <a href="#val-formatfpi">formatFpi</a> : fpi -&gt; string
  datatype <a href="#type-entry">entry</a> =
      <a href="#con-public">Public</a> of string * string
    | <a href="#con-system">System</a> of string * string
    | <a href="#con-entity">Entity</a> of string * string
    | <a href="#con-doctype">Doctype</a> of string * string
    | <a href="#con-linktype">Linktype</a> of string * string
    | <a href="#con-notation">Notation</a> of string * string
    | <a href="#con-sgmldecl">SgmlDecl</a> of string
    | <a href="#con-dtddecl">DtdDecl</a> of string * string
    | <a href="#con-document">Document</a> of string
    | <a href="#con-catalog">Catalog</a> of string
    | <a href="#con-delegate">Delegate</a> of string * string
    | <a href="#con-base">Base</a> of string
    | <a href="#con-override">Override</a> of bool
  type <a href="#type-catalog">catalog</a>
  val <a href="#val-empty">empty</a> : catalog
  val <a href="#val-parse">parse</a> : {<a href="#fld-parse.baseuri">baseUri</a> : string option} -&gt; string -&gt; catalog
  val <a href="#val-parsefile">parseFile</a> : string -&gt; catalog
  val <a href="#val-merge">merge</a> : catalog list -&gt; catalog
  val <a href="#val-entries">entries</a> : catalog -&gt; entry list
  datatype <a href="#type-lookup_kind">lookup_kind</a> =
      <a href="#con-lookuppublic">LookupPublic</a> of string
    | <a href="#con-lookupsystem">LookupSystem</a> of string
    | <a href="#con-lookupentity">LookupEntity</a> of string
    | <a href="#con-lookupdoctype">LookupDoctype</a> of string
    | <a href="#con-lookuplinktype">LookupLinktype</a> of string
    | <a href="#con-lookupnotation">LookupNotation</a> of string
    | <a href="#con-lookupsgmldecl">LookupSgmlDecl</a>
    | <a href="#con-lookupdtddecl">LookupDtdDecl</a> of string
    | <a href="#con-lookupdocument">LookupDocument</a>
  val <a href="#val-resolve">resolve</a> : catalog -&gt; {
    <a href="#fld-resolve.publicid">publicId</a> : string option,
    <a href="#fld-resolve.systemid">systemId</a> : string option,
    <a href="#fld-resolve.kind">kind</a> : lookup_kind
  } -&gt; string option
  val <a href="#val-resolveisoentities">resolveIsoEntities</a> : string -&gt; Entities.set option
end
</pre>

### <a name="type-owner_kind"></a>`owner_kind`

```sml
datatype owner_kind = IsoOwner | RegisteredOwner | UnregisteredOwner
```

Owner identifier class of a Formal Public Identifier (ISO 8879 10.2.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-isoowner"></a>`IsoOwner` |  |  |
| <a name="con-registeredowner"></a>`RegisteredOwner` |  |  |
| <a name="con-unregisteredowner"></a>`UnregisteredOwner` |  |  |

### <a name="type-fpi"></a>`fpi`

```sml
type fpi = {
  ownerKind : owner_kind,
  ownerId : string,
  textClass : string,
  unavailable : bool,
  description : string,
  language : string,
  displayVersion : string option
}
```

Parsed Formal Public Identifier components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fpi.ownerkind"></a>`ownerKind` | `owner_kind` |  |
| <a name="fld-fpi.ownerid"></a>`ownerId` | `string` |  |
| <a name="fld-fpi.textclass"></a>`textClass` | `string` |  |
| <a name="fld-fpi.unavailable"></a>`unavailable` | `bool` |  |
| <a name="fld-fpi.description"></a>`description` | `string` |  |
| <a name="fld-fpi.language"></a>`language` | `string` |  |
| <a name="fld-fpi.displayversion"></a>`displayVersion` | `string option` |  |

### <a name="val-parsefpi"></a>`parseFpi`

```sml
val parseFpi : string -> fpi option
```

`parseFpi s` validates and splits `s` per ISO 8879 Clause 10.2.2, or
returns `NONE` if `s` is not a valid Formal Public Identifier.

**Example** `isSome (SgmlCatalog.parseFpi "-//W3C//DTD HTML 4.01//EN")`

### <a name="val-normalizepublicid"></a>`normalizePublicId`

```sml
val normalizePublicId : string -> string
```

`normalizePublicId s` collapses ASCII whitespace runs and trims `s` per
OASIS TR 9401 Clause 5.1.

**Example** `SgmlCatalog.normalizePublicId "  -//W3C//DTD\n  HTML  4.01//EN " = "-//W3C//DTD HTML 4.01//EN"`

### <a name="val-formatfpi"></a>`formatFpi`

```sml
val formatFpi : fpi -> string
```

`formatFpi f` formats `f` back into canonical FPI string form.

### <a name="type-entry"></a>`entry`

```sml
datatype entry =
    Public of string * string
  | System of string * string
  | Entity of string * string
  | Doctype of string * string
  | Linktype of string * string
  | Notation of string * string
  | SgmlDecl of string
  | DtdDecl of string * string
  | Document of string
  | Catalog of string
  | Delegate of string * string
  | Base of string
  | Override of bool
```

A single OASIS TR 9401:1997 catalog entry.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-public"></a>`Public` | `string * string` |  |
| <a name="con-system"></a>`System` | `string * string` |  |
| <a name="con-entity"></a>`Entity` | `string * string` |  |
| <a name="con-doctype"></a>`Doctype` | `string * string` |  |
| <a name="con-linktype"></a>`Linktype` | `string * string` |  |
| <a name="con-notation"></a>`Notation` | `string * string` |  |
| <a name="con-sgmldecl"></a>`SgmlDecl` | `string` |  |
| <a name="con-dtddecl"></a>`DtdDecl` | `string * string` |  |
| <a name="con-document"></a>`Document` | `string` |  |
| <a name="con-catalog"></a>`Catalog` | `string` |  |
| <a name="con-delegate"></a>`Delegate` | `string * string` |  |
| <a name="con-base"></a>`Base` | `string` |  |
| <a name="con-override"></a>`Override` | `bool` |  |

### <a name="type-catalog"></a>`catalog`

```sml
type catalog
```

An immutable parsed SGML Open Catalog.

### <a name="val-empty"></a>`empty`

```sml
val empty : catalog
```

The empty catalog with no entries.

### <a name="val-parse"></a>`parse`

```sml
val parse : {baseUri : string option} -> string -> catalog
```

`parse {baseUri} text` parses an OASIS TR 9401 catalog from `text`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse.baseuri"></a>`baseUri` | `string option` |  |

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : string -> catalog
```

`parseFile path` reads and parses an OASIS TR 9401 catalog file (following
nested `CATALOG` entries safely up to cycle/depth bounds).

### <a name="val-merge"></a>`merge`

```sml
val merge : catalog list -> catalog
```

`merge cats` combines `cats` in search priority order.

### <a name="val-entries"></a>`entries`

```sml
val entries : catalog -> entry list
```

`entries cat` lists the parsed entries of `cat` in document order.

### <a name="type-lookup_kind"></a>`lookup_kind`

```sml
datatype lookup_kind =
    LookupPublic of string
  | LookupSystem of string
  | LookupEntity of string
  | LookupDoctype of string
  | LookupLinktype of string
  | LookupNotation of string
  | LookupSgmlDecl
  | LookupDtdDecl of string
  | LookupDocument
```

Kind of catalog query.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lookuppublic"></a>`LookupPublic` | `string` |  |
| <a name="con-lookupsystem"></a>`LookupSystem` | `string` |  |
| <a name="con-lookupentity"></a>`LookupEntity` | `string` |  |
| <a name="con-lookupdoctype"></a>`LookupDoctype` | `string` |  |
| <a name="con-lookuplinktype"></a>`LookupLinktype` | `string` |  |
| <a name="con-lookupnotation"></a>`LookupNotation` | `string` |  |
| <a name="con-lookupsgmldecl"></a>`LookupSgmlDecl` |  |  |
| <a name="con-lookupdtddecl"></a>`LookupDtdDecl` | `string` |  |
| <a name="con-lookupdocument"></a>`LookupDocument` |  |  |

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : catalog -> {
  publicId : string option,
  systemId : string option,
  kind : lookup_kind
} -> string option
```

`resolve cat q` resolves `q` according to OASIS TR 9401 precedence,
`OVERRIDE`, `BASE`, and `DELEGATE` rules.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolve.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-resolve.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-resolve.kind"></a>`kind` | `lookup_kind` |  |

### <a name="val-resolveisoentities"></a>`resolveIsoEntities`

```sml
val resolveIsoEntities : string -> Entities.set option
```

`resolveIsoEntities pubId` matches an ISO 8879 / W3C character entity
public identifier to an offline `lib/entities` set.

**Example** `SgmlCatalog.resolveIsoEntities "ISO 8879:1986//ENTITIES Added Latin 1//EN" = SOME Entities.IsoLat1`

---

<sub>Generated by runedoc from lib/sgml/sgml\_catalog\_sig.sml; do not edit.</sub>
