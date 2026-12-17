# signature OPC_PROPS

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC_PROPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_props\_sig.sml](../../../../lib/opc/opc_props_sig.sml) |

## Synopsis

```sml
signature OPC_PROPS
structure OpcProps :> OPC_PROPS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpcProps`](../str/OpcProps.md) | ISO/IEC 29500-2 section 11 Core, Extended/App, and Custom Properties (docs/plans/lib/ooxml.md, M2). | [lib/opc/opc\_props.sml](../../../../lib/opc/opc_props.sml) |

ISO/IEC 29500-2 section 11 Core Properties (`docProps/core.xml`),
Extended/App Properties (`docProps/app.xml`), and Custom Properties
(`docProps/custom.xml` with `vt:` Variant Types).

## Interface

<pre>
signature OPC_PROPS =
sig
  type <a href="#type-core_properties">core_properties</a> = {
    <a href="#fld-core_properties.category">category</a> : string option,
    <a href="#fld-core_properties.contentstatus">contentStatus</a> : string option,
    <a href="#fld-core_properties.created">created</a> : DateTime.instant option,
    <a href="#fld-core_properties.creator">creator</a> : string option,
    <a href="#fld-core_properties.description">description</a> : string option,
    <a href="#fld-core_properties.identifier">identifier</a> : string option,
    <a href="#fld-core_properties.keywords">keywords</a> : string option,
    <a href="#fld-core_properties.language">language</a> : string option,
    <a href="#fld-core_properties.lastmodifiedby">lastModifiedBy</a> : string option,
    <a href="#fld-core_properties.lastprinted">lastPrinted</a> : DateTime.instant option,
    <a href="#fld-core_properties.modified">modified</a> : DateTime.instant option,
    <a href="#fld-core_properties.revision">revision</a> : string option,
    <a href="#fld-core_properties.subject">subject</a> : string option,
    <a href="#fld-core_properties.title">title</a> : string option,
    <a href="#fld-core_properties.version">version</a> : string option
  }
  val <a href="#val-emptycore">emptyCore</a> : core_properties
  type <a href="#type-app_properties">app_properties</a> = {
    <a href="#fld-app_properties.application">application</a> : string option,
    <a href="#fld-app_properties.appversion">appVersion</a> : string option,
    <a href="#fld-app_properties.company">company</a> : string option,
    <a href="#fld-app_properties.manager">manager</a> : string option,
    <a href="#fld-app_properties.template">template</a> : string option,
    <a href="#fld-app_properties.totaltime">totalTime</a> : int option,
    <a href="#fld-app_properties.pages">pages</a> : int option,
    <a href="#fld-app_properties.words">words</a> : int option,
    <a href="#fld-app_properties.characters">characters</a> : int option,
    <a href="#fld-app_properties.characterswithspaces">charactersWithSpaces</a> : int option,
    <a href="#fld-app_properties.lines">lines</a> : int option,
    <a href="#fld-app_properties.paragraphs">paragraphs</a> : int option,
    <a href="#fld-app_properties.slides">slides</a> : int option,
    <a href="#fld-app_properties.notes">notes</a> : int option,
    <a href="#fld-app_properties.hiddenslides">hiddenSlides</a> : int option,
    <a href="#fld-app_properties.docsecurity">docSecurity</a> : int option,
    <a href="#fld-app_properties.extraelements">extraElements</a> : Xml.element list
  }
  val <a href="#val-emptyapp">emptyApp</a> : app_properties
  datatype <a href="#type-variant">variant</a> =
      <a href="#con-vtempty">VtEmpty</a>
    | <a href="#con-vtnull">VtNull</a>
    | <a href="#con-vtlpwstr">VtLpwstr</a> of string
    | <a href="#con-vtbstr">VtBstr</a> of string
    | <a href="#con-vtbool">VtBool</a> of bool
    | <a href="#con-vti1">VtI1</a> of int
    | <a href="#con-vti2">VtI2</a> of int
    | <a href="#con-vti4">VtI4</a> of IntInf.int
    | <a href="#con-vti8">VtI8</a> of IntInf.int
    | <a href="#con-vtui1">VtUi1</a> of int
    | <a href="#con-vtui2">VtUi2</a> of int
    | <a href="#con-vtui4">VtUi4</a> of IntInf.int
    | <a href="#con-vtui8">VtUi8</a> of IntInf.int
    | <a href="#con-vtr4">VtR4</a> of real
    | <a href="#con-vtr8">VtR8</a> of real
    | <a href="#con-vtdecimal">VtDecimal</a> of string
    | <a href="#con-vtfiletime">VtFiletime</a> of DateTime.instant
    | <a href="#con-vtblob">VtBlob</a> of Word8Vector.vector
    | <a href="#con-vtclsid">VtClsid</a> of string
    | <a href="#con-vtvector">VtVector</a> of variant list
    | <a href="#con-vtother">VtOther</a> of Xml.element
  type <a href="#type-custom_property">custom_property</a> = {
    <a href="#fld-custom_property.fmtid">fmtid</a> : string,
    <a href="#fld-custom_property.pid">pid</a> : int,
    <a href="#fld-custom_property.name">name</a> : string,
    <a href="#fld-custom_property.value">value</a> : variant
  }
  val <a href="#val-defaultcustomfmtid">defaultCustomFmtid</a> : string
  val <a href="#val-parsecore">parseCore</a> : Xml.document -&gt; core_properties
  val <a href="#val-writecore">writeCore</a> : core_properties -&gt; Xml.document
  val <a href="#val-parseapp">parseApp</a> : Xml.document -&gt; app_properties
  val <a href="#val-writeapp">writeApp</a> : app_properties -&gt; Xml.document
  val <a href="#val-parsecustom">parseCustom</a> : Xml.document -&gt; custom_property list
  val <a href="#val-writecustom">writeCustom</a> : custom_property list -&gt; Xml.document
end
</pre>

### <a name="type-core_properties"></a>`core_properties`

```sml
type core_properties = {
  category : string option,
  contentStatus : string option,
  created : DateTime.instant option,
  creator : string option,
  description : string option,
  identifier : string option,
  keywords : string option,
  language : string option,
  lastModifiedBy : string option,
  lastPrinted : DateTime.instant option,
  modified : DateTime.instant option,
  revision : string option,
  subject : string option,
  title : string option,
  version : string option
}
```

ISO/IEC 29500-2 section 11.1 Core Properties (`docProps/core.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-core_properties.category"></a>`category` | `string option` |  |
| <a name="fld-core_properties.contentstatus"></a>`contentStatus` | `string option` |  |
| <a name="fld-core_properties.created"></a>`created` | `DateTime.instant option` |  |
| <a name="fld-core_properties.creator"></a>`creator` | `string option` |  |
| <a name="fld-core_properties.description"></a>`description` | `string option` |  |
| <a name="fld-core_properties.identifier"></a>`identifier` | `string option` |  |
| <a name="fld-core_properties.keywords"></a>`keywords` | `string option` |  |
| <a name="fld-core_properties.language"></a>`language` | `string option` |  |
| <a name="fld-core_properties.lastmodifiedby"></a>`lastModifiedBy` | `string option` |  |
| <a name="fld-core_properties.lastprinted"></a>`lastPrinted` | `DateTime.instant option` |  |
| <a name="fld-core_properties.modified"></a>`modified` | `DateTime.instant option` |  |
| <a name="fld-core_properties.revision"></a>`revision` | `string option` |  |
| <a name="fld-core_properties.subject"></a>`subject` | `string option` |  |
| <a name="fld-core_properties.title"></a>`title` | `string option` |  |
| <a name="fld-core_properties.version"></a>`version` | `string option` |  |

### <a name="val-emptycore"></a>`emptyCore`

```sml
val emptyCore : core_properties
```

Empty [`core_properties`](#type-core_properties) record with all fields `NONE`.

### <a name="type-app_properties"></a>`app_properties`

```sml
type app_properties = {
  application : string option,
  appVersion : string option,
  company : string option,
  manager : string option,
  template : string option,
  totalTime : int option,
  pages : int option,
  words : int option,
  characters : int option,
  charactersWithSpaces : int option,
  lines : int option,
  paragraphs : int option,
  slides : int option,
  notes : int option,
  hiddenSlides : int option,
  docSecurity : int option,
  extraElements : Xml.element list
}
```

Extended / Application Properties (`docProps/app.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-app_properties.application"></a>`application` | `string option` |  |
| <a name="fld-app_properties.appversion"></a>`appVersion` | `string option` |  |
| <a name="fld-app_properties.company"></a>`company` | `string option` |  |
| <a name="fld-app_properties.manager"></a>`manager` | `string option` |  |
| <a name="fld-app_properties.template"></a>`template` | `string option` |  |
| <a name="fld-app_properties.totaltime"></a>`totalTime` | `int option` |  |
| <a name="fld-app_properties.pages"></a>`pages` | `int option` |  |
| <a name="fld-app_properties.words"></a>`words` | `int option` |  |
| <a name="fld-app_properties.characters"></a>`characters` | `int option` |  |
| <a name="fld-app_properties.characterswithspaces"></a>`charactersWithSpaces` | `int option` |  |
| <a name="fld-app_properties.lines"></a>`lines` | `int option` |  |
| <a name="fld-app_properties.paragraphs"></a>`paragraphs` | `int option` |  |
| <a name="fld-app_properties.slides"></a>`slides` | `int option` |  |
| <a name="fld-app_properties.notes"></a>`notes` | `int option` |  |
| <a name="fld-app_properties.hiddenslides"></a>`hiddenSlides` | `int option` |  |
| <a name="fld-app_properties.docsecurity"></a>`docSecurity` | `int option` |  |
| <a name="fld-app_properties.extraelements"></a>`extraElements` | `Xml.element list` |  |

### <a name="val-emptyapp"></a>`emptyApp`

```sml
val emptyApp : app_properties
```

Empty [`app_properties`](#type-app_properties) record.

### <a name="type-variant"></a>`variant`

```sml
datatype variant =
    VtEmpty
  | VtNull
  | VtLpwstr of string
  | VtBstr of string
  | VtBool of bool
  | VtI1 of int
  | VtI2 of int
  | VtI4 of IntInf.int
  | VtI8 of IntInf.int
  | VtUi1 of int
  | VtUi2 of int
  | VtUi4 of IntInf.int
  | VtUi8 of IntInf.int
  | VtR4 of real
  | VtR8 of real
  | VtDecimal of string
  | VtFiletime of DateTime.instant
  | VtBlob of Word8Vector.vector
  | VtClsid of string
  | VtVector of variant list
  | VtOther of Xml.element
```

ISO/IEC 29500-1 section 22.4 Variant Types (`vt:*`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vtempty"></a>`VtEmpty` |  |  |
| <a name="con-vtnull"></a>`VtNull` |  |  |
| <a name="con-vtlpwstr"></a>`VtLpwstr` | `string` |  |
| <a name="con-vtbstr"></a>`VtBstr` | `string` |  |
| <a name="con-vtbool"></a>`VtBool` | `bool` |  |
| <a name="con-vti1"></a>`VtI1` | `int` |  |
| <a name="con-vti2"></a>`VtI2` | `int` |  |
| <a name="con-vti4"></a>`VtI4` | `IntInf.int` |  |
| <a name="con-vti8"></a>`VtI8` | `IntInf.int` |  |
| <a name="con-vtui1"></a>`VtUi1` | `int` |  |
| <a name="con-vtui2"></a>`VtUi2` | `int` |  |
| <a name="con-vtui4"></a>`VtUi4` | `IntInf.int` |  |
| <a name="con-vtui8"></a>`VtUi8` | `IntInf.int` |  |
| <a name="con-vtr4"></a>`VtR4` | `real` |  |
| <a name="con-vtr8"></a>`VtR8` | `real` |  |
| <a name="con-vtdecimal"></a>`VtDecimal` | `string` |  |
| <a name="con-vtfiletime"></a>`VtFiletime` | `DateTime.instant` |  |
| <a name="con-vtblob"></a>`VtBlob` | `Word8Vector.vector` |  |
| <a name="con-vtclsid"></a>`VtClsid` | `string` |  |
| <a name="con-vtvector"></a>`VtVector` | `variant list` |  |
| <a name="con-vtother"></a>`VtOther` | `Xml.element` |  |

### <a name="type-custom_property"></a>`custom_property`

```sml
type custom_property = {
  fmtid : string,
  pid : int,
  name : string,
  value : variant
}
```

One property entry in `docProps/custom.xml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-custom_property.fmtid"></a>`fmtid` | `string` |  |
| <a name="fld-custom_property.pid"></a>`pid` | `int` |  |
| <a name="fld-custom_property.name"></a>`name` | `string` |  |
| <a name="fld-custom_property.value"></a>`value` | `variant` |  |

### <a name="val-defaultcustomfmtid"></a>`defaultCustomFmtid`

```sml
val defaultCustomFmtid : string
```

Standard FMTID for custom properties (`"{D5CDD505-2E9C-101B-9397-08002B2CF9AE}"`).

### <a name="val-parsecore"></a>`parseCore`

```sml
val parseCore : Xml.document -> core_properties
```

`parseCore doc` parses `docProps/core.xml` into [`core_properties`](#type-core_properties).

### <a name="val-writecore"></a>`writeCore`

```sml
val writeCore : core_properties -> Xml.document
```

`writeCore props` serializes `props` into a schema-valid `docProps/core.xml`.

**Example** `#title (parseCore (writeCore {category = NONE, contentStatus = NONE, created = NONE, creator = SOME "Rune", description = NONE, identifier = NONE, keywords = NONE, language = NONE, lastModifiedBy = NONE, lastPrinted = NONE, modified = NONE, revision = NONE, subject = NONE, title = SOME "Doc", version = NONE})) = SOME "Doc"`

### <a name="val-parseapp"></a>`parseApp`

```sml
val parseApp : Xml.document -> app_properties
```

`parseApp doc` parses `docProps/app.xml` into [`app_properties`](#type-app_properties).

### <a name="val-writeapp"></a>`writeApp`

```sml
val writeApp : app_properties -> Xml.document
```

`writeApp props` serializes `props` into `docProps/app.xml`.

### <a name="val-parsecustom"></a>`parseCustom`

```sml
val parseCustom : Xml.document -> custom_property list
```

`parseCustom doc` parses `docProps/custom.xml` into `custom_property list`.

### <a name="val-writecustom"></a>`writeCustom`

```sml
val writeCustom : custom_property list -> Xml.document
```

`writeCustom props` serializes `props` into `docProps/custom.xml`.

---

<sub>Generated by runedoc from lib/opc/opc\_props\_sig.sml; do not edit.</sub>
