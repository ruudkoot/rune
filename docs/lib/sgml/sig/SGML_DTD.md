# signature SGML_DTD

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_DTD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_dtd\_sig.sml](../../../../lib/sgml/sgml_dtd_sig.sml) |

## Synopsis

```sml
signature SGML_DTD
structure SgmlDtd : SGML_DTD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlDtd`](../str/SgmlDtd.md) | Full ISO 8879 DTD &amp; LPD representation and standalone compilation. | [lib/sgml/sgml\_dtd.sml](../../../../lib/sgml/sgml_dtd.sml) |

Full ISO 8879 DTD and Link Process Definition (LPD) representation and
standalone DTD compiler.

Covers element content models (including `&`, inclusions, exclusions, RANK,
and DATATAG), all 15 attribute types and 6 defaults, entities, notations,
SHORTREF/USEMAP, and LINKTYPEs.

## Interface

<pre>
signature SGML_DTD =
sig
  datatype <a href="#type-attr_type">attr_type</a> =
      <a href="#con-cdata">CData</a>
    | <a href="#con-entity">Entity</a>
    | <a href="#con-entities">Entities</a>
    | <a href="#con-id">Id</a>
    | <a href="#con-idref">IdRef</a>
    | <a href="#con-idrefs">IdRefs</a>
    | <a href="#con-name">Name</a>
    | <a href="#con-names">Names</a>
    | <a href="#con-nmtoken">Nmtoken</a>
    | <a href="#con-nmtokens">Nmtokens</a>
    | <a href="#con-number">Number</a>
    | <a href="#con-numbers">Numbers</a>
    | <a href="#con-nutoken">Nutoken</a>
    | <a href="#con-nutokens">Nutokens</a>
    | <a href="#con-notationattr">NotationAttr</a> of string list
    | <a href="#con-nametokengroup">NameTokenGroup</a> of string list
    | <a href="#con-datanotation">DataNotation</a> of string
  datatype <a href="#type-default_decl">default_decl</a> =
      <a href="#con-required">Required</a>
    | <a href="#con-implied">Implied</a>
    | <a href="#con-current">Current</a>
    | <a href="#con-conref">ConRef</a>
    | <a href="#con-default">Default</a> of string
    | <a href="#con-fixed">Fixed</a> of string
  type <a href="#type-attr_decl">attr_decl</a> = {
    <a href="#fld-attr_decl.name">name</a> : string,
    <a href="#fld-attr_decl.attrtype">attrType</a> : attr_type,
    <a href="#fld-attr_decl.default">default</a> : default_decl
  }
  datatype <a href="#type-tag_min">tag_min</a> = <a href="#con-requiredtag">RequiredTag</a> | <a href="#con-omissibletag">OmissibleTag</a>
  datatype <a href="#type-content_particle">content_particle</a> =
      <a href="#con-pcdatacp">PcDataCp</a>
    | <a href="#con-namecp">NameCp</a> of string
    | <a href="#con-datatagcp">DataTagCp</a> of {<a href="#fld-datatagcp.gi">gi</a> : string, <a href="#fld-datatagcp.templates">templates</a> : string list}
    | <a href="#con-seqcp">SeqCp</a> of content_particle list
    | <a href="#con-choicecp">ChoiceCp</a> of content_particle list
    | <a href="#con-andcp">AndCp</a> of content_particle list
    | <a href="#con-optcp">OptCp</a> of content_particle
    | <a href="#con-starcp">StarCp</a> of content_particle
    | <a href="#con-pluscp">PlusCp</a> of content_particle
  datatype <a href="#type-content_spec">content_spec</a> =
      <a href="#con-emptyspec">EmptySpec</a>
    | <a href="#con-anyspec">AnySpec</a>
    | <a href="#con-cdataspec">CDataSpec</a>
    | <a href="#con-rcdataspec">RCDataSpec</a>
    | <a href="#con-modelspec">ModelSpec</a> of {
        <a href="#fld-modelspec.model">model</a> : content_particle,
        <a href="#fld-modelspec.inclusions">inclusions</a> : string list,
        <a href="#fld-modelspec.exclusions">exclusions</a> : string list
      }
  type <a href="#type-element_decl">element_decl</a> = {
    <a href="#fld-element_decl.gi">gi</a> : string,
    <a href="#fld-element_decl.rankstem">rankStem</a> : string option,
    <a href="#fld-element_decl.ranksuffix">rankSuffix</a> : string option,
    <a href="#fld-element_decl.startmin">startMin</a> : tag_min,
    <a href="#fld-element_decl.endmin">endMin</a> : tag_min,
    <a href="#fld-element_decl.content">content</a> : content_spec
  }
  datatype <a href="#type-internal_entity_kind">internal_entity_kind</a> =
      <a href="#con-generaltext">GeneralText</a>
    | <a href="#con-cdataentity">CDataEntity</a>
    | <a href="#con-sdataentity">SDataEntity</a>
    | <a href="#con-pientity">PIEntity</a>
    | <a href="#con-starttagentity">StartTagEntity</a>
    | <a href="#con-endtagentity">EndTagEntity</a>
    | <a href="#con-msentity">MSEntity</a>
    | <a href="#con-mdentity">MDEntity</a>
  datatype <a href="#type-external_entity_kind">external_entity_kind</a> =
      <a href="#con-parsedexternal">ParsedExternal</a>
    | <a href="#con-ndataexternal">NDataExternal</a> of string
    | <a href="#con-cdataexternal">CDataExternal</a> of string
    | <a href="#con-sdataexternal">SDataExternal</a> of string
    | <a href="#con-subdocexternal">SubdocExternal</a>
  type <a href="#type-external_id">external_id</a> = {
    <a href="#fld-external_id.publicid">publicId</a> : string option,
    <a href="#fld-external_id.systemid">systemId</a> : string option
  }
  datatype <a href="#type-entity_value">entity_value</a> =
      <a href="#con-internalentity">InternalEntity</a> of {<a href="#fld-internalentity.kind">kind</a> : internal_entity_kind, <a href="#fld-internalentity.text">text</a> : string}
    | <a href="#con-externalentity">ExternalEntity</a> of {
        <a href="#fld-externalentity.extid">extId</a> : external_id,
        <a href="#fld-externalentity.kind">kind</a> : external_entity_kind,
        <a href="#fld-externalentity.dataattrs">dataAttrs</a> : (string * string) list
      }
  type <a href="#type-entity_decl">entity_decl</a> = {
    <a href="#fld-entity_decl.name">name</a> : string,
    <a href="#fld-entity_decl.isparameter">isParameter</a> : bool,
    <a href="#fld-entity_decl.isdefault">isDefault</a> : bool,
    <a href="#fld-entity_decl.value">value</a> : entity_value
  }
  type <a href="#type-notation_decl">notation_decl</a> = {
    <a href="#fld-notation_decl.name">name</a> : string,
    <a href="#fld-notation_decl.publicid">publicId</a> : string option,
    <a href="#fld-notation_decl.systemid">systemId</a> : string option,
    <a href="#fld-notation_decl.dataattrdecls">dataAttrDecls</a> : attr_decl list
  }
  type <a href="#type-shortref_map">shortref_map</a> = {
    <a href="#fld-shortref_map.name">name</a> : string,
    <a href="#fld-shortref_map.mappings">mappings</a> : (string * string) list
  }
  datatype <a href="#type-link_kind">link_kind</a> =
      <a href="#con-simplelink">SimpleLink</a>
    | <a href="#con-implicitlink">ImplicitLink</a> of {<a href="#fld-implicitlink.sourcedoctype">sourceDoctype</a> : string}
    | <a href="#con-explicitlink">ExplicitLink</a> of {<a href="#fld-explicitlink.sourcedoctype">sourceDoctype</a> : string, <a href="#fld-explicitlink.resultdoctype">resultDoctype</a> : string}
  type <a href="#type-link_rule">link_rule</a> = {
    <a href="#fld-link_rule.sourcegi">sourceGi</a> : string,
    <a href="#fld-link_rule.resultgi">resultGi</a> : string option,
    <a href="#fld-link_rule.linkattrs">linkAttrs</a> : (string * string) list,
    <a href="#fld-link_rule.postlinkset">postLinkSet</a> : string option
  }
  type <a href="#type-linktype_decl">linktype_decl</a> = {
    <a href="#fld-linktype_decl.name">name</a> : string,
    <a href="#fld-linktype_decl.kind">kind</a> : link_kind,
    <a href="#fld-linktype_decl.linksets">linkSets</a> : (string * link_rule list) list,
    <a href="#fld-linktype_decl.idlinks">idLinks</a> : (string * link_rule list) list,
    <a href="#fld-linktype_decl.attlists">attlists</a> : (string * attr_decl list) list
  }
  type <a href="#type-dtd">dtd</a>
  val <a href="#val-empty">empty</a> : dtd
  val <a href="#val-parsedtd">parseDtd</a> : SgmlConfig.config -&gt; string -&gt; dtd
  val <a href="#val-doctypename">doctypeName</a> : dtd -&gt; string option
  val <a href="#val-elements">elements</a> : dtd -&gt; element_decl list
  val <a href="#val-lookupelement">lookupElement</a> : dtd * string -&gt; element_decl option
  val <a href="#val-attlistof">attlistOf</a> : dtd * string -&gt; attr_decl list
  val <a href="#val-generalentities">generalEntities</a> : dtd -&gt; entity_decl list
  val <a href="#val-parameterentities">parameterEntities</a> : dtd -&gt; entity_decl list
  val <a href="#val-defaultentity">defaultEntity</a> : dtd -&gt; entity_decl option
  val <a href="#val-notations">notations</a> : dtd -&gt; notation_decl list
  val <a href="#val-shortrefmaps">shortrefMaps</a> : dtd -&gt; shortref_map list
  val <a href="#val-usemapof">useMapOf</a> : dtd * string -&gt; string option
  val <a href="#val-linktypes">linktypes</a> : dtd -&gt; linktype_decl list
  val <a href="#val-capacitytotals">capacityTotals</a> : dtd -&gt; (string * int) list
end
</pre>

### <a name="type-attr_type"></a>`attr_type`

```sml
datatype attr_type =
    CData
  | Entity
  | Entities
  | Id
  | IdRef
  | IdRefs
  | Name
  | Names
  | Nmtoken
  | Nmtokens
  | Number
  | Numbers
  | Nutoken
  | Nutokens
  | NotationAttr of string list
  | NameTokenGroup of string list
  | DataNotation of string
```

All 15 ISO 8879 attribute declared values plus TC2 `DATA notation`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cdata"></a>`CData` |  |  |
| <a name="con-entity"></a>`Entity` |  |  |
| <a name="con-entities"></a>`Entities` |  |  |
| <a name="con-id"></a>`Id` |  |  |
| <a name="con-idref"></a>`IdRef` |  |  |
| <a name="con-idrefs"></a>`IdRefs` |  |  |
| <a name="con-name"></a>`Name` |  |  |
| <a name="con-names"></a>`Names` |  |  |
| <a name="con-nmtoken"></a>`Nmtoken` |  |  |
| <a name="con-nmtokens"></a>`Nmtokens` |  |  |
| <a name="con-number"></a>`Number` |  |  |
| <a name="con-numbers"></a>`Numbers` |  |  |
| <a name="con-nutoken"></a>`Nutoken` |  |  |
| <a name="con-nutokens"></a>`Nutokens` |  |  |
| <a name="con-notationattr"></a>`NotationAttr` | `string list` |  |
| <a name="con-nametokengroup"></a>`NameTokenGroup` | `string list` |  |
| <a name="con-datanotation"></a>`DataNotation` | `string` |  |

### <a name="type-default_decl"></a>`default_decl`

```sml
datatype default_decl =
    Required
  | Implied
  | Current
  | ConRef
  | Default of string
  | Fixed of string
```

All 6 ISO 8879 attribute default-value specifications.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-required"></a>`Required` |  |  |
| <a name="con-implied"></a>`Implied` |  |  |
| <a name="con-current"></a>`Current` |  |  |
| <a name="con-conref"></a>`ConRef` |  |  |
| <a name="con-default"></a>`Default` | `string` |  |
| <a name="con-fixed"></a>`Fixed` | `string` |  |

### <a name="type-attr_decl"></a>`attr_decl`

```sml
type attr_decl = {
  name : string,
  attrType : attr_type,
  default : default_decl
}
```

A single attribute definition inside `<!ATTLIST ...>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attr_decl.name"></a>`name` | `string` |  |
| <a name="fld-attr_decl.attrtype"></a>`attrType` | `attr_type` |  |
| <a name="fld-attr_decl.default"></a>`default` | `default_decl` |  |

### <a name="type-tag_min"></a>`tag_min`

```sml
datatype tag_min = RequiredTag | OmissibleTag
```

Start-tag or end-tag omission minimization flag (`-` vs `O`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-requiredtag"></a>`RequiredTag` |  |  |
| <a name="con-omissibletag"></a>`OmissibleTag` |  |  |

### <a name="type-content_particle"></a>`content_particle`

```sml
datatype content_particle =
    PcDataCp
  | NameCp of string
  | DataTagCp of {gi : string, templates : string list}
  | SeqCp of content_particle list
  | ChoiceCp of content_particle list
  | AndCp of content_particle list
  | OptCp of content_particle
  | StarCp of content_particle
  | PlusCp of content_particle
```

A content-model particle, including SGML `&` ([`AndCp`](#con-andcp)) and `DATATAG`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pcdatacp"></a>`PcDataCp` |  |  |
| <a name="con-namecp"></a>`NameCp` | `string` |  |
| <a name="con-datatagcp"></a>`DataTagCp` | `{gi : string, templates : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datatagcp.gi"></a>`gi` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datatagcp.templates"></a>`templates` | `string list` |  |
| <a name="con-seqcp"></a>`SeqCp` | `content_particle list` |  |
| <a name="con-choicecp"></a>`ChoiceCp` | `content_particle list` |  |
| <a name="con-andcp"></a>`AndCp` | `content_particle list` |  |
| <a name="con-optcp"></a>`OptCp` | `content_particle` |  |
| <a name="con-starcp"></a>`StarCp` | `content_particle` |  |
| <a name="con-pluscp"></a>`PlusCp` | `content_particle` |  |

### <a name="type-content_spec"></a>`content_spec`

```sml
datatype content_spec =
    EmptySpec
  | AnySpec
  | CDataSpec
  | RCDataSpec
  | ModelSpec of {
      model : content_particle,
      inclusions : string list,
      exclusions : string list
    }
```

Declared content or content model with inclusions &amp; exclusions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptyspec"></a>`EmptySpec` |  |  |
| <a name="con-anyspec"></a>`AnySpec` |  |  |
| <a name="con-cdataspec"></a>`CDataSpec` |  |  |
| <a name="con-rcdataspec"></a>`RCDataSpec` |  |  |
| <a name="con-modelspec"></a>`ModelSpec` | `{ model : content_particle, inclusions : string list, exclusions : string list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelspec.model"></a>`model` | `content_particle` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelspec.inclusions"></a>`inclusions` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-modelspec.exclusions"></a>`exclusions` | `string list` |  |

### <a name="type-element_decl"></a>`element_decl`

```sml
type element_decl = {
  gi : string,
  rankStem : string option,
  rankSuffix : string option,
  startMin : tag_min,
  endMin : tag_min,
  content : content_spec
}
```

An `<!ELEMENT ...>` declaration (including optional [`RANK`](../../collections/sig/RANK.md) stem/suffix).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element_decl.gi"></a>`gi` | `string` |  |
| <a name="fld-element_decl.rankstem"></a>`rankStem` | `string option` |  |
| <a name="fld-element_decl.ranksuffix"></a>`rankSuffix` | `string option` |  |
| <a name="fld-element_decl.startmin"></a>`startMin` | `tag_min` |  |
| <a name="fld-element_decl.endmin"></a>`endMin` | `tag_min` |  |
| <a name="fld-element_decl.content"></a>`content` | `content_spec` |  |

### <a name="type-internal_entity_kind"></a>`internal_entity_kind`

```sml
datatype internal_entity_kind =
    GeneralText
  | CDataEntity
  | SDataEntity
  | PIEntity
  | StartTagEntity
  | EndTagEntity
  | MSEntity
  | MDEntity
```

Kind of an internal general or parameter entity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-generaltext"></a>`GeneralText` |  |  |
| <a name="con-cdataentity"></a>`CDataEntity` |  |  |
| <a name="con-sdataentity"></a>`SDataEntity` |  |  |
| <a name="con-pientity"></a>`PIEntity` |  |  |
| <a name="con-starttagentity"></a>`StartTagEntity` |  |  |
| <a name="con-endtagentity"></a>`EndTagEntity` |  |  |
| <a name="con-msentity"></a>`MSEntity` |  |  |
| <a name="con-mdentity"></a>`MDEntity` |  |  |

### <a name="type-external_entity_kind"></a>`external_entity_kind`

```sml
datatype external_entity_kind =
    ParsedExternal
  | NDataExternal of string
  | CDataExternal of string
  | SDataExternal of string
  | SubdocExternal
```

Kind of an external entity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-parsedexternal"></a>`ParsedExternal` |  |  |
| <a name="con-ndataexternal"></a>`NDataExternal` | `string` |  |
| <a name="con-cdataexternal"></a>`CDataExternal` | `string` |  |
| <a name="con-sdataexternal"></a>`SDataExternal` | `string` |  |
| <a name="con-subdocexternal"></a>`SubdocExternal` |  |  |

### <a name="type-external_id"></a>`external_id`

```sml
type external_id = {
  publicId : string option,
  systemId : string option
}
```

External identifier (`PUBLIC` and/or `SYSTEM`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-external_id.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-external_id.systemid"></a>`systemId` | `string option` |  |

### <a name="type-entity_value"></a>`entity_value`

```sml
datatype entity_value =
    InternalEntity of {kind : internal_entity_kind, text : string}
  | ExternalEntity of {
      extId : external_id,
      kind : external_entity_kind,
      dataAttrs : (string * string) list
    }
```

Replacement value or external reference of an entity declaration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-internalentity"></a>`InternalEntity` | `{kind : internal_entity_kind, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-internalentity.kind"></a>`kind` | `internal_entity_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-internalentity.text"></a>`text` | `string` |  |
| <a name="con-externalentity"></a>`ExternalEntity` | `{ extId : external_id, kind : external_entity_kind, dataAttrs : (string * string) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-externalentity.extid"></a>`extId` | `external_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-externalentity.kind"></a>`kind` | `external_entity_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-externalentity.dataattrs"></a>`dataAttrs` | `(string * string) list` |  |

### <a name="type-entity_decl"></a>`entity_decl`

```sml
type entity_decl = {
  name : string,
  isParameter : bool,
  isDefault : bool,
  value : entity_value
}
```

An `<!ENTITY ...>` declaration (including `#DEFAULT`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entity_decl.name"></a>`name` | `string` |  |
| <a name="fld-entity_decl.isparameter"></a>`isParameter` | `bool` |  |
| <a name="fld-entity_decl.isdefault"></a>`isDefault` | `bool` |  |
| <a name="fld-entity_decl.value"></a>`value` | `entity_value` |  |

### <a name="type-notation_decl"></a>`notation_decl`

```sml
type notation_decl = {
  name : string,
  publicId : string option,
  systemId : string option,
  dataAttrDecls : attr_decl list
}
```

A `<!NOTATION ...>` declaration together with any `#NOTATION` data attrs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-notation_decl.name"></a>`name` | `string` |  |
| <a name="fld-notation_decl.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-notation_decl.systemid"></a>`systemId` | `string option` |  |
| <a name="fld-notation_decl.dataattrdecls"></a>`dataAttrDecls` | `attr_decl list` |  |

### <a name="type-shortref_map"></a>`shortref_map`

```sml
type shortref_map = {
  name : string,
  mappings : (string * string) list
}
```

A `<!SHORTREF ...>` delimiter-to-entity mapping table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shortref_map.name"></a>`name` | `string` |  |
| <a name="fld-shortref_map.mappings"></a>`mappings` | `(string * string) list` |  |

### <a name="type-link_kind"></a>`link_kind`

```sml
datatype link_kind =
    SimpleLink
  | ImplicitLink of {sourceDoctype : string}
  | ExplicitLink of {sourceDoctype : string, resultDoctype : string}
```

Link process kind (`SIMPLE`, `IMPLICIT`, or `EXPLICIT`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplelink"></a>`SimpleLink` |  |  |
| <a name="con-implicitlink"></a>`ImplicitLink` | `{sourceDoctype : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-implicitlink.sourcedoctype"></a>`sourceDoctype` | `string` |  |
| <a name="con-explicitlink"></a>`ExplicitLink` | `{sourceDoctype : string, resultDoctype : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-explicitlink.sourcedoctype"></a>`sourceDoctype` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-explicitlink.resultdoctype"></a>`resultDoctype` | `string` |  |

### <a name="type-link_rule"></a>`link_rule`

```sml
type link_rule = {
  sourceGi : string,
  resultGi : string option,
  linkAttrs : (string * string) list,
  postLinkSet : string option
}
```

A `<!LINK ...>` or `<!IDLINK ...>` rule.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link_rule.sourcegi"></a>`sourceGi` | `string` |  |
| <a name="fld-link_rule.resultgi"></a>`resultGi` | `string option` |  |
| <a name="fld-link_rule.linkattrs"></a>`linkAttrs` | `(string * string) list` |  |
| <a name="fld-link_rule.postlinkset"></a>`postLinkSet` | `string option` |  |

### <a name="type-linktype_decl"></a>`linktype_decl`

```sml
type linktype_decl = {
  name : string,
  kind : link_kind,
  linkSets : (string * link_rule list) list,
  idLinks : (string * link_rule list) list,
  attlists : (string * attr_decl list) list
}
```

A `<!LINKTYPE ...>` Link Process Definition (LPD).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linktype_decl.name"></a>`name` | `string` |  |
| <a name="fld-linktype_decl.kind"></a>`kind` | `link_kind` |  |
| <a name="fld-linktype_decl.linksets"></a>`linkSets` | `(string * link_rule list) list` |  |
| <a name="fld-linktype_decl.idlinks"></a>`idLinks` | `(string * link_rule list) list` |  |
| <a name="fld-linktype_decl.attlists"></a>`attlists` | `(string * attr_decl list) list` |  |

### <a name="type-dtd"></a>`dtd`

```sml
type dtd
```

Opaque compiled DTD holding Glushkov+AND DFAs, OMITTAG tables, entities,
notations, shortref maps, and LPDs.

### <a name="val-empty"></a>`empty`

```sml
val empty : dtd
```

The empty DTD containing no declarations.

**Example** `null (SgmlDtd.elements SgmlDtd.empty)`

### <a name="val-parsedtd"></a>`parseDtd`

```sml
val parseDtd : SgmlConfig.config -> string -> dtd
```

`parseDtd cfg text` parses and compiles a standalone DTD subset from `text`.

**Example** `isSome (SgmlDtd.lookupElement (SgmlDtd.parseDtd SgmlConfig.default "<!ELEMENT p - O (#PCDATA)>", "P"))`

### <a name="val-doctypename"></a>`doctypeName`

```sml
val doctypeName : dtd -> string option
```

`doctypeName d` returns the declared document type name, if any.

### <a name="val-elements"></a>`elements`

```sml
val elements : dtd -> element_decl list
```

`elements d` lists every element declaration in `d`, ordered by GI.

### <a name="val-lookupelement"></a>`lookupElement`

```sml
val lookupElement : dtd * string -> element_decl option
```

`lookupElement (d, gi)` looks up element declaration `gi` in `d`.

### <a name="val-attlistof"></a>`attlistOf`

```sml
val attlistOf : dtd * string -> attr_decl list
```

`attlistOf (d, gi)` returns the merged attribute declarations for `gi`
(including `#ALL` and `#IMPLICIT` defaults where applicable).

### <a name="val-generalentities"></a>`generalEntities`

```sml
val generalEntities : dtd -> entity_decl list
```

`generalEntities d` lists all general entities declared in `d`.

### <a name="val-parameterentities"></a>`parameterEntities`

```sml
val parameterEntities : dtd -> entity_decl list
```

`parameterEntities d` lists all parameter entities declared in `d`.

### <a name="val-defaultentity"></a>`defaultEntity`

```sml
val defaultEntity : dtd -> entity_decl option
```

`defaultEntity d` returns the `#DEFAULT` entity declaration, if declared.

### <a name="val-notations"></a>`notations`

```sml
val notations : dtd -> notation_decl list
```

`notations d` lists all notations declared in `d`.

### <a name="val-shortrefmaps"></a>`shortrefMaps`

```sml
val shortrefMaps : dtd -> shortref_map list
```

`shortrefMaps d` lists all `SHORTREF` maps declared in `d`.

### <a name="val-usemapof"></a>`useMapOf`

```sml
val useMapOf : dtd * string -> string option
```

`useMapOf (d, gi)` returns the DTD-bound `USEMAP` name for element `gi`.

### <a name="val-linktypes"></a>`linktypes`

```sml
val linktypes : dtd -> linktype_decl list
```

`linktypes d` lists all `LINKTYPE` LPDs compiled with `d`.

### <a name="val-capacitytotals"></a>`capacityTotals`

```sml
val capacityTotals : dtd -> (string * int) list
```

`capacityTotals d` returns ISO 8879 Clause 13.2 capacity point totals.

---

<sub>Generated by runedoc from lib/sgml/sgml\_dtd\_sig.sml; do not edit.</sub>
