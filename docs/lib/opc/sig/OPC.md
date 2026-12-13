# signature OPC

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 71 of 71 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_sig.sml](../../../../lib/opc/opc_sig.sml) |

## Synopsis

```sml
signature OPC
structure Opc :> OPC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Opc`](../str/Opc.md) | ISO/IEC 29500-2:2021 Open Packaging Conventions container, Flat OPC, Annex C interleaved pieces, and lossless surgical editor over lib/zip and lib/xml (docs/plans/lib/ooxml.md, M2-M3). | [lib/opc/opc.sml](../../../../lib/opc/opc.sml) |

ISO/IEC 29500-2:2021 Open Packaging Conventions (OPC) reader, validator,
Flat OPC transcoder, streaming accessor, and lossless surgical editor
over `lib/zip`, `lib/xml`, [`OpcUri`](../str/OpcUri.md), [`OpcMce`](../str/OpcMce.md), [`OpcCrypto`](../str/OpcCrypto.md), and [`OpcSig`](../str/OpcSig.md).

## Contents

[Opening, Inspection &amp; Flat OPC](#opening-inspection--flat-opc) &middot;
[Parts, Content Types, Relationships &amp; Properties](#parts-content-types-relationships--properties) &middot;
[Digital Signatures &amp; Structural Validation](#digital-signatures--structural-validation) &middot;
[Creation &amp; Lossless Surgical Editor](#creation--lossless-surgical-editor)

## Interface

<pre>
signature OPC =
sig
  type <a href="#type-package">package</a>
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-target_mode">target_mode</a> = <a href="#con-internal">Internal</a> | <a href="#con-external">External</a>
  type <a href="#type-relationship">relationship</a> = {
    <a href="#fld-relationship.id">id</a> : string,
    <a href="#fld-relationship.reltype">relType</a> : string,
    <a href="#fld-relationship.target">target</a> : string,
    <a href="#fld-relationship.targetmode">targetMode</a> : target_mode
  }
  datatype <a href="#type-content_type_rule">content_type_rule</a> =
      <a href="#con-ctdefault">CtDefault</a> of {<a href="#fld-ctdefault.extension">extension</a> : string, <a href="#fld-ctdefault.contenttype">contentType</a> : string}
    | <a href="#con-ctoverride">CtOverride</a> of {<a href="#fld-ctoverride.partname">partName</a> : OpcUri.part_name, <a href="#fld-ctoverride.contenttype">contentType</a> : string}
  type <a href="#type-part_info">part_info</a> = {
    <a href="#fld-part_info.name">name</a> : OpcUri.part_name,
    <a href="#fld-part_info.contenttype">contentType</a> : string,
    <a href="#fld-part_info.compressedsize">compressedSize</a> : IntInf.int option,
    <a href="#fld-part_info.uncompressedsize">uncompressedSize</a> : IntInf.int option,
    <a href="#fld-part_info.isinterleaved">isInterleaved</a> : bool
  }
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notanopcpackage">NotAnOpcPackage</a>
    | <a href="#con-encryptedpackagerequired">EncryptedPackageRequired</a>
    | <a href="#con-missingcontenttypes">MissingContentTypes</a>
    | <a href="#con-corruptcontenttypes">CorruptContentTypes</a>
    | <a href="#con-corruptrelationships">CorruptRelationships</a>
    | <a href="#con-duplicaterelationshipid">DuplicateRelationshipId</a> of string
    | <a href="#con-partnotfound">PartNotFound</a> of string
    | <a href="#con-prefixshadowing">PrefixShadowing</a> of string * string
    | <a href="#con-forbiddendoctype">ForbiddenDoctype</a> of string
    | <a href="#con-xmlerror">XmlError</a> of XmlPos.error
    | <a href="#con-mceerror">MceError</a> of OpcMce.mce_error_kind
    | <a href="#con-ziperror">ZipError</a> of Zip.error_kind
    | <a href="#con-cryptoerror">CryptoError</a> of OpcCrypto.error_kind
    | <a href="#con-securitylimitexceeded">SecurityLimitExceeded</a>
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-opcerror">OpcError</a> of {
    <a href="#fld-opcerror.kind">kind</a> : error_kind,
    <a href="#fld-opcerror.part">part</a> : string option,
    <a href="#fld-opcerror.message">message</a> : string
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.ziplimits">zipLimits</a> : Zip.limits,
    <a href="#fld-read_options.xmlconfig">xmlConfig</a> : XmlConfig.config,
    <a href="#fld-read_options.forbiddoctype">forbidDoctype</a> : bool,
    <a href="#fld-read_options.decryptoptions">decryptOptions</a> : OpcCrypto.decrypt_options
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-strictreadoptions">strictReadOptions</a> : read_options
  val <a href="#val-lenientreadoptions">lenientReadOptions</a> : read_options
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.zipoptions">zipOptions</a> : Zip.write_options,
    <a href="#fld-write_options.xmlwriteconfig">xmlWriteConfig</a> : Xml.write_config,
    <a href="#fld-write_options.stripsignaturesonedit">stripSignaturesOnEdit</a> : bool,
    <a href="#fld-write_options.interleavechunkbytes">interleaveChunkBytes</a> : int option
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; package
  val <a href="#val-openbyteswith">openBytesWith</a> : read_options -&gt; Word8Vector.vector -&gt; package
  val <a href="#val-openfile">openFile</a> : string -&gt; package
  val <a href="#val-openfilewith">openFileWith</a> : read_options -&gt; string -&gt; package
  val <a href="#val-openencryptedbytes">openEncryptedBytes</a> : read_options -&gt; {<a href="#fld-openencryptedbytes.data">data</a> : Word8Vector.vector, <a href="#fld-openencryptedbytes.password">password</a> : string} -&gt; package
  val <a href="#val-openencryptedfile">openEncryptedFile</a> : read_options -&gt; {<a href="#fld-openencryptedfile.path">path</a> : string, <a href="#fld-openencryptedfile.password">password</a> : string} -&gt; package
  val <a href="#val-fromflatopc">fromFlatOpc</a> : Xml.document -&gt; package
  val <a href="#val-toflatopc">toFlatOpc</a> : package -&gt; Xml.document
  val <a href="#val-close">close</a> : package -&gt; unit
  val <a href="#val-withpackage">withPackage</a> : string -&gt; (package -&gt; 'a) -&gt; 'a
  val <a href="#val-parts">parts</a> : package -&gt; part_info list
  val <a href="#val-haspart">hasPart</a> : package * OpcUri.part_name -&gt; bool
  val <a href="#val-contenttypeof">contentTypeOf</a> : package * OpcUri.part_name -&gt; string option
  val <a href="#val-contenttypes">contentTypes</a> : package -&gt; content_type_rule list
  val <a href="#val-readpartbytes">readPartBytes</a> : package * OpcUri.part_name -&gt; Word8Vector.vector
  val <a href="#val-readpartxml">readPartXml</a> : package * OpcUri.part_name -&gt; Xml.document
  val <a href="#val-readpartxmlmce">readPartXmlMce</a> : OpcMce.config -&gt; package * OpcUri.part_name -&gt; Xml.document
  val <a href="#val-streampart">streamPart</a> : package * OpcUri.part_name * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-streampartxml">streamPartXml</a> : package * OpcUri.part_name -&gt; XmlStream.reader
  val <a href="#val-packagerelationships">packageRelationships</a> : package -&gt; relationship list
  val <a href="#val-partrelationships">partRelationships</a> : package * OpcUri.part_name -&gt; relationship list
  val <a href="#val-findrelbyid">findRelById</a> : relationship list * string -&gt; relationship option
  val <a href="#val-findrelsbytype">findRelsByType</a> : relationship list * string -&gt; relationship list
  val <a href="#val-resolvereltarget">resolveRelTarget</a> : package * OpcUri.part_name option * relationship -&gt; OpcUri.part_name option
  val <a href="#val-coreproperties">coreProperties</a> : package -&gt; OpcProps.core_properties option
  val <a href="#val-appproperties">appProperties</a> : package -&gt; OpcProps.app_properties option
  val <a href="#val-customproperties">customProperties</a> : package -&gt; OpcProps.custom_property list
  val <a href="#val-verifysignatures">verifySignatures</a> : package -&gt; OpcSig.verify_report list
  val <a href="#val-topretty">toPretty</a> : package -&gt; unit Pretty.doc
  datatype <a href="#type-issue_severity">issue_severity</a> = <a href="#con-severityerror">SeverityError</a> | <a href="#con-severitywarning">SeverityWarning</a>
  type <a href="#type-validation_issue">validation_issue</a> = {
    <a href="#fld-validation_issue.severity">severity</a> : issue_severity,
    <a href="#fld-validation_issue.part">part</a> : OpcUri.part_name option,
    <a href="#fld-validation_issue.code">code</a> : string,
    <a href="#fld-validation_issue.message">message</a> : string
  }
  val <a href="#val-validate">validate</a> : package -&gt; validation_issue list
  val <a href="#val-emptyeditor">emptyEditor</a> : unit -&gt; editor
  val <a href="#val-editpackage">editPackage</a> : package -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-setdefaultcontenttype">setDefaultContentType</a> : editor -&gt; {<a href="#fld-setdefaultcontenttype.extension">extension</a> : string, <a href="#fld-setdefaultcontenttype.contenttype">contentType</a> : string} -&gt; unit
  val <a href="#val-setpartbytes">setPartBytes</a> : editor -&gt; {<a href="#fld-setpartbytes.name">name</a> : OpcUri.part_name, <a href="#fld-setpartbytes.contenttype">contentType</a> : string, <a href="#fld-setpartbytes.data">data</a> : Word8Vector.vector} -&gt; unit
  val <a href="#val-setpartxml">setPartXml</a> : editor -&gt; {<a href="#fld-setpartxml.name">name</a> : OpcUri.part_name, <a href="#fld-setpartxml.contenttype">contentType</a> : string, <a href="#fld-setpartxml.doc">doc</a> : Xml.document} -&gt; unit
  val <a href="#val-removepart">removePart</a> : editor -&gt; OpcUri.part_name -&gt; bool
  val <a href="#val-addpackagerel">addPackageRel</a> : editor -&gt; {<a href="#fld-addpackagerel.reltype">relType</a> : string, <a href="#fld-addpackagerel.target">target</a> : string, <a href="#fld-addpackagerel.targetmode">targetMode</a> : target_mode} -&gt; string
  val <a href="#val-addpartrel">addPartRel</a> : editor -&gt; OpcUri.part_name * {<a href="#fld-addpartrel.reltype">relType</a> : string, <a href="#fld-addpartrel.target">target</a> : string, <a href="#fld-addpartrel.targetmode">targetMode</a> : target_mode} -&gt; string
  val <a href="#val-setpackagerel">setPackageRel</a> : editor -&gt; relationship -&gt; unit
  val <a href="#val-setpartrel">setPartRel</a> : editor -&gt; OpcUri.part_name * relationship -&gt; unit
  val <a href="#val-removepackagerel">removePackageRel</a> : editor -&gt; string -&gt; bool
  val <a href="#val-removepartrel">removePartRel</a> : editor -&gt; OpcUri.part_name * string -&gt; bool
  val <a href="#val-setcoreproperties">setCoreProperties</a> : editor -&gt; OpcProps.core_properties -&gt; unit
  val <a href="#val-setappproperties">setAppProperties</a> : editor -&gt; OpcProps.app_properties -&gt; unit
  val <a href="#val-setcustomproperties">setCustomProperties</a> : editor -&gt; OpcProps.custom_property list -&gt; unit
  val <a href="#val-signeditor">signEditor</a> : editor -&gt; {
    <a href="#fld-signeditor.algorithm">algorithm</a> : OpcSig.sig_alg,
    <a href="#fld-signeditor.privatekey">privateKey</a> : OpcSig.private_key,
    <a href="#fld-signeditor.certificateder">certificateDer</a> : Word8Vector.vector,
    <a href="#fld-signeditor.signingtime">signingTime</a> : DateTime.instant option
  } -&gt; unit
  val <a href="#val-committobytes">commitToBytes</a> : write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitencryptedbytes">commitEncryptedBytes</a> : write_options * OpcCrypto.encrypt_options -&gt; {<a href="#fld-commitencryptedbytes.editor">editor</a> : editor, <a href="#fld-commitencryptedbytes.password">password</a> : string} -&gt; Word8Vector.vector
  val <a href="#val-commitencryptedfile">commitEncryptedFile</a> : write_options * OpcCrypto.encrypt_options -&gt; {<a href="#fld-commitencryptedfile.editor">editor</a> : editor, <a href="#fld-commitencryptedfile.password">password</a> : string, <a href="#fld-commitencryptedfile.outpath">outPath</a> : string} -&gt; unit
end
</pre>

### <a name="type-package"></a>`package`

```sml
type package
```

An open random-access OPC package.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable transactional surgical package editor preserving untouched parts raw.

### <a name="type-target_mode"></a>`target_mode`

```sml
datatype target_mode = Internal | External
```

Relationship target mode (ISO/IEC 29500-2 section 9.3).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-internal"></a>`Internal` |  |  |
| <a name="con-external"></a>`External` |  |  |

### <a name="type-relationship"></a>`relationship`

```sml
type relationship = {
  id : string,
  relType : string,
  target : string,
  targetMode : target_mode
}
```

One relationship entry from `/_rels/.rels` or `/dir/_rels/part.xml.rels`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relationship.id"></a>`id` | `string` |  |
| <a name="fld-relationship.reltype"></a>`relType` | `string` |  |
| <a name="fld-relationship.target"></a>`target` | `string` |  |
| <a name="fld-relationship.targetmode"></a>`targetMode` | `target_mode` |  |

### <a name="type-content_type_rule"></a>`content_type_rule`

```sml
datatype content_type_rule =
    CtDefault of {extension : string, contentType : string}
  | CtOverride of {partName : OpcUri.part_name, contentType : string}
```

One rule from `/[Content_Types].xml`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ctdefault"></a>`CtDefault` | `{extension : string, contentType : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ctdefault.extension"></a>`extension` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ctdefault.contenttype"></a>`contentType` | `string` |  |
| <a name="con-ctoverride"></a>`CtOverride` | `{partName : OpcUri.part_name, contentType : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ctoverride.partname"></a>`partName` | `OpcUri.part_name` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ctoverride.contenttype"></a>`contentType` | `string` |  |

### <a name="type-part_info"></a>`part_info`

```sml
type part_info = {
  name : OpcUri.part_name,
  contentType : string,
  compressedSize : IntInf.int option,
  uncompressedSize : IntInf.int option,
  isInterleaved : bool
}
```

Summary metadata for one OPC part.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-part_info.name"></a>`name` | `OpcUri.part_name` |  |
| <a name="fld-part_info.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-part_info.compressedsize"></a>`compressedSize` | `IntInf.int option` |  |
| <a name="fld-part_info.uncompressedsize"></a>`uncompressedSize` | `IntInf.int option` |  |
| <a name="fld-part_info.isinterleaved"></a>`isInterleaved` | `bool` |  |

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotAnOpcPackage
  | EncryptedPackageRequired
  | MissingContentTypes
  | CorruptContentTypes
  | CorruptRelationships
  | DuplicateRelationshipId of string
  | PartNotFound of string
  | PrefixShadowing of string * string
  | ForbiddenDoctype of string
  | XmlError of XmlPos.error
  | MceError of OpcMce.mce_error_kind
  | ZipError of Zip.error_kind
  | CryptoError of OpcCrypto.error_kind
  | SecurityLimitExceeded
  | IoError
```

Failure categories for OPC operations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notanopcpackage"></a>`NotAnOpcPackage` |  |  |
| <a name="con-encryptedpackagerequired"></a>`EncryptedPackageRequired` |  |  |
| <a name="con-missingcontenttypes"></a>`MissingContentTypes` |  |  |
| <a name="con-corruptcontenttypes"></a>`CorruptContentTypes` |  |  |
| <a name="con-corruptrelationships"></a>`CorruptRelationships` |  |  |
| <a name="con-duplicaterelationshipid"></a>`DuplicateRelationshipId` | `string` |  |
| <a name="con-partnotfound"></a>`PartNotFound` | `string` |  |
| <a name="con-prefixshadowing"></a>`PrefixShadowing` | `string * string` |  |
| <a name="con-forbiddendoctype"></a>`ForbiddenDoctype` | `string` |  |
| <a name="con-xmlerror"></a>`XmlError` | `XmlPos.error` |  |
| <a name="con-mceerror"></a>`MceError` | `OpcMce.mce_error_kind` |  |
| <a name="con-ziperror"></a>`ZipError` | `Zip.error_kind` |  |
| <a name="con-cryptoerror"></a>`CryptoError` | `OpcCrypto.error_kind` |  |
| <a name="con-securitylimitexceeded"></a>`SecurityLimitExceeded` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-opcerror"></a>`OpcError`

```sml
exception OpcError of {
  kind : error_kind,
  part : string option,
  message : string
}
```

Raised on malformed OPC packages, security violations, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opcerror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-opcerror.part"></a>`part` | `string option` |  |
| <a name="fld-opcerror.message"></a>`message` | `string` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  zipLimits : Zip.limits,
  xmlConfig : XmlConfig.config,
  forbidDoctype : bool,
  decryptOptions : OpcCrypto.decrypt_options
}
```

Options controlling OPC reading, XML parsing, XXE/DOCTYPE blocking, and decryption.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.ziplimits"></a>`zipLimits` | `Zip.limits` |  |
| <a name="fld-read_options.xmlconfig"></a>`xmlConfig` | `XmlConfig.config` |  |
| <a name="fld-read_options.forbiddoctype"></a>`forbidDoctype` | `bool` |  |
| <a name="fld-read_options.decryptoptions"></a>`decryptOptions` | `OpcCrypto.decrypt_options` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Safe default read options (ISO/IEC 29500-2 section 9.1.4 `<!DOCTYPE>` forbidden, [`Zip.iso21320Limits`](../../zip/sig/ZIP.md#val-iso21320limits)).

### <a name="val-strictreadoptions"></a>`strictReadOptions`

```sml
val strictReadOptions : read_options
```

Strict read options enforcing prefix-shadowing and duplicate-entry rejection at open.

### <a name="val-lenientreadoptions"></a>`lenientReadOptions`

```sml
val lenientReadOptions : read_options
```

Lenient recovery options allowing trailing bytes while retaining memory and XXE caps.

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  zipOptions : Zip.write_options,
  xmlWriteConfig : Xml.write_config,
  stripSignaturesOnEdit : bool,
  interleaveChunkBytes : int option
}
```

Options controlling OPC serialization and editing commits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.zipoptions"></a>`zipOptions` | `Zip.write_options` |  |
| <a name="fld-write_options.xmlwriteconfig"></a>`xmlWriteConfig` | `Xml.write_config` |  |
| <a name="fld-write_options.stripsignaturesonedit"></a>`stripSignaturesOnEdit` | `bool` |  |
| <a name="fld-write_options.interleavechunkbytes"></a>`interleaveChunkBytes` | `int option` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options ([`Zip.defaultWriteOptions`](../../zip/sig/ZIP.md#val-defaultwriteoptions), UTF-8 XMLDecl, strip stale signatures on edit).

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible build write options.

## Opening, Inspection &amp; Flat OPC

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> package
```

`openBytes data` opens an in-memory OPC ZIP package under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> package
```

`openBytesWith opts data` opens an in-memory OPC package under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> package
```

`openFile path` opens an on-disk OPC package under [`defaultReadOptions`](#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> package
```

`openFileWith opts path` opens an on-disk OPC package under `opts`.

### <a name="val-openencryptedbytes"></a>`openEncryptedBytes`

```sml
val openEncryptedBytes : read_options -> {data : Word8Vector.vector, password : string} -> package
```

`openEncryptedBytes opts {data, password}` decrypts an `[MS-OFFCRYPTO]` container and opens the inner OPC package.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openencryptedbytes.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-openencryptedbytes.password"></a>`password` | `string` |  |

### <a name="val-openencryptedfile"></a>`openEncryptedFile`

```sml
val openEncryptedFile : read_options -> {path : string, password : string} -> package
```

`openEncryptedFile opts {path, password}` decrypts an on-disk encrypted Office file and opens the inner OPC package.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openencryptedfile.path"></a>`path` | `string` |  |
| <a name="fld-openencryptedfile.password"></a>`password` | `string` |  |

### <a name="val-fromflatopc"></a>`fromFlatOpc`

```sml
val fromFlatOpc : Xml.document -> package
```

`fromFlatOpc doc` converts a WordprocessingML Flat OPC (`pkg:package`) XML document into an in-memory [`package`](#type-package).

### <a name="val-toflatopc"></a>`toFlatOpc`

```sml
val toFlatOpc : package -> Xml.document
```

`toFlatOpc pkg` serializes an entire OPC package into a single Flat OPC (`pkg:package`) XML document.

### <a name="val-close"></a>`close`

```sml
val close : package -> unit
```

`close pkg` closes any backing file descriptor (idempotent).

### <a name="val-withpackage"></a>`withPackage`

```sml
val withPackage : string -> (package -> 'a) -> 'a
```

`withPackage path f` opens `path`, applies `f`, and closes cleanly even on exception.

## Parts, Content Types, Relationships &amp; Properties

### <a name="val-parts"></a>`parts`

```sml
val parts : package -> part_info list
```

`parts pkg` lists all logical parts of `pkg` (excluding `[Content_Types].xml`).

### <a name="val-haspart"></a>`hasPart`

```sml
val hasPart : package * OpcUri.part_name -> bool
```

`hasPart (pkg, name)` is `true` iff `name` exists (case-insensitively) in `pkg`.

### <a name="val-contenttypeof"></a>`contentTypeOf`

```sml
val contentTypeOf : package * OpcUri.part_name -> string option
```

`contentTypeOf (pkg, name)` resolves the RFC 2616 media type of `name` (`Override` \> `Default`).

### <a name="val-contenttypes"></a>`contentTypes`

```sml
val contentTypes : package -> content_type_rule list
```

`contentTypes pkg` returns all rules parsed from `[Content_Types].xml`.

### <a name="val-readpartbytes"></a>`readPartBytes`

```sml
val readPartBytes : package * OpcUri.part_name -> Word8Vector.vector
```

`readPartBytes (pkg, name)` reads and reassembles (if interleaved) the raw bytes of `name`.

### <a name="val-readpartxml"></a>`readPartXml`

```sml
val readPartXml : package * OpcUri.part_name -> Xml.document
```

`readPartXml (pkg, name)` parses XML part `name` (enforcing `forbidDoctype`).

### <a name="val-readpartxmlmce"></a>`readPartXmlMce`

```sml
val readPartXmlMce : OpcMce.config -> package * OpcUri.part_name -> Xml.document
```

`readPartXmlMce cfg (pkg, name)` parses XML part `name` and applies non-destructive MCE preprocessing.

### <a name="val-streampart"></a>`streamPart`

```sml
val streamPart : package * OpcUri.part_name * (Word8VectorSlice.slice -> unit) -> unit
```

`streamPart (pkg, name, emit)` streams chunks of `name` to `emit` in constant memory.

### <a name="val-streampartxml"></a>`streamPartXml`

```sml
val streamPartXml : package * OpcUri.part_name -> XmlStream.reader
```

`streamPartXml (pkg, name)` opens a bounded-memory [`XmlStream.reader`](../../xml/sig/XML_STREAM.md#type-reader) over XML part `name`.

### <a name="val-packagerelationships"></a>`packageRelationships`

```sml
val packageRelationships : package -> relationship list
```

`packageRelationships pkg` returns all root relationships from `/_rels/.rels`.

### <a name="val-partrelationships"></a>`partRelationships`

```sml
val partRelationships : package * OpcUri.part_name -> relationship list
```

`partRelationships (pkg, name)` returns all relationships from `OpcUri.relsPartFor name`.

### <a name="val-findrelbyid"></a>`findRelById`

```sml
val findRelById : relationship list * string -> relationship option
```

`findRelById (rels, id)` finds the relationship with exact ID `id`.

### <a name="val-findrelsbytype"></a>`findRelsByType`

```sml
val findRelsByType : relationship list * string -> relationship list
```

`findRelsByType (rels, relType)` finds all relationships matching `relType`.

### <a name="val-resolvereltarget"></a>`resolveRelTarget`

```sml
val resolveRelTarget : package * OpcUri.part_name option * relationship -> OpcUri.part_name option
```

`resolveRelTarget (pkg, sourcePart, rel)` resolves an internal relationship's target `part_name`, or `NONE` if external.

### <a name="val-coreproperties"></a>`coreProperties`

```sml
val coreProperties : package -> OpcProps.core_properties option
```

`coreProperties pkg` reads `docProps/core.xml` if linked from `/_rels/.rels`.

### <a name="val-appproperties"></a>`appProperties`

```sml
val appProperties : package -> OpcProps.app_properties option
```

`appProperties pkg` reads `docProps/app.xml` if linked from `/_rels/.rels`.

### <a name="val-customproperties"></a>`customProperties`

```sml
val customProperties : package -> OpcProps.custom_property list
```

`customProperties pkg` reads `docProps/custom.xml` if linked from `/_rels/.rels`.

## Digital Signatures &amp; Structural Validation

### <a name="val-verifysignatures"></a>`verifySignatures`

```sml
val verifySignatures : package -> OpcSig.verify_report list
```

`verifySignatures pkg` verifies every OPC XMLDSig signature linked from `_xmlsignatures/origin.sigs`.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : package -> unit Pretty.doc
```

`toPretty pkg` renders a readable OPC package inspection tree as a `unit Pretty.doc`.

### <a name="type-issue_severity"></a>`issue_severity`

```sml
datatype issue_severity = SeverityError | SeverityWarning
```

Validation finding severity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-severityerror"></a>`SeverityError` |  |  |
| <a name="con-severitywarning"></a>`SeverityWarning` |  |  |

### <a name="type-validation_issue"></a>`validation_issue`

```sml
type validation_issue = {
  severity : issue_severity,
  part : OpcUri.part_name option,
  code : string,
  message : string
}
```

One structural or security validation finding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_issue.severity"></a>`severity` | `issue_severity` |  |
| <a name="fld-validation_issue.part"></a>`part` | `OpcUri.part_name option` |  |
| <a name="fld-validation_issue.code"></a>`code` | `string` |  |
| <a name="fld-validation_issue.message"></a>`message` | `string` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : package -> validation_issue list
```

`validate pkg` runs a non-throwing ISO/IEC 29500-2 structural and security audit of `pkg`.

## Creation &amp; Lossless Surgical Editor

### <a name="val-emptyeditor"></a>`emptyEditor`

```sml
val emptyEditor : unit -> editor
```

`emptyEditor ()` creates a fresh empty OPC package editor.

**Example** `let val ed = emptyEditor () val () = setPartBytes ed {name = OpcUri.parse "/hello.txt", contentType = "text/plain", data = Byte.stringToBytes "hi"} val pkg = openBytes (commitToBytes defaultWriteOptions ed) in Byte.bytesToString (readPartBytes (pkg, OpcUri.parse "/hello.txt")) end = "hi"`

### <a name="val-editpackage"></a>`editPackage`

```sml
val editPackage : package -> editor
```

`editPackage pkg` opens a surgical edit session over `pkg` (copying untouched entries raw via [`ZipEditor`](../../zip/str/ZipEditor.md)).

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes data` opens a surgical edit session over in-memory OPC bytes.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a surgical edit session over an on-disk OPC file.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` releases any owned underlying package handle (idempotent).

### <a name="val-setdefaultcontenttype"></a>`setDefaultContentType`

```sml
val setDefaultContentType : editor -> {extension : string, contentType : string} -> unit
```

`setDefaultContentType ed {extension, contentType}` registers a `<Default>` media-type mapping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setdefaultcontenttype.extension"></a>`extension` | `string` |  |
| <a name="fld-setdefaultcontenttype.contenttype"></a>`contentType` | `string` |  |

### <a name="val-setpartbytes"></a>`setPartBytes`

```sml
val setPartBytes : editor -> {name : OpcUri.part_name, contentType : string, data : Word8Vector.vector} -> unit
```

`setPartBytes ed {name, contentType, data}` adds or replaces binary part `name` and reconciles Content Types.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setpartbytes.name"></a>`name` | `OpcUri.part_name` |  |
| <a name="fld-setpartbytes.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-setpartbytes.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-setpartxml"></a>`setPartXml`

```sml
val setPartXml : editor -> {name : OpcUri.part_name, contentType : string, doc : Xml.document} -> unit
```

`setPartXml ed {name, contentType, doc}` adds or replaces XML part `name` and reconciles Content Types.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setpartxml.name"></a>`name` | `OpcUri.part_name` |  |
| <a name="fld-setpartxml.contenttype"></a>`contentType` | `string` |  |
| <a name="fld-setpartxml.doc"></a>`doc` | `Xml.document` |  |

### <a name="val-removepart"></a>`removePart`

```sml
val removePart : editor -> OpcUri.part_name -> bool
```

`removePart ed name` removes part `name` (and its `.rels` and `<Override>`), returning whether it existed.

### <a name="val-addpackagerel"></a>`addPackageRel`

```sml
val addPackageRel : editor -> {relType : string, target : string, targetMode : target_mode} -> string
```

`addPackageRel ed {relType, target, targetMode}` allocates a unique `rIdN` and appends a package relationship.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpackagerel.reltype"></a>`relType` | `string` |  |
| <a name="fld-addpackagerel.target"></a>`target` | `string` |  |
| <a name="fld-addpackagerel.targetmode"></a>`targetMode` | `target_mode` |  |

### <a name="val-addpartrel"></a>`addPartRel`

```sml
val addPartRel : editor -> OpcUri.part_name * {relType : string, target : string, targetMode : target_mode} -> string
```

`addPartRel ed (src, {relType, target, targetMode})` allocates a unique `rIdN` and appends a part relationship.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpartrel.reltype"></a>`relType` | `string` |  |
| <a name="fld-addpartrel.target"></a>`target` | `string` |  |
| <a name="fld-addpartrel.targetmode"></a>`targetMode` | `target_mode` |  |

### <a name="val-setpackagerel"></a>`setPackageRel`

```sml
val setPackageRel : editor -> relationship -> unit
```

`setPackageRel ed rel` inserts or replaces package relationship with exact ID `#id rel`.

### <a name="val-setpartrel"></a>`setPartRel`

```sml
val setPartRel : editor -> OpcUri.part_name * relationship -> unit
```

`setPartRel ed (src, rel)` inserts or replaces part relationship on `src` with exact ID `#id rel`.

### <a name="val-removepackagerel"></a>`removePackageRel`

```sml
val removePackageRel : editor -> string -> bool
```

`removePackageRel ed id` removes package relationship `id`, returning whether it existed.

### <a name="val-removepartrel"></a>`removePartRel`

```sml
val removePartRel : editor -> OpcUri.part_name * string -> bool
```

`removePartRel ed (src, id)` removes part relationship `id` from `src`, returning whether it existed.

### <a name="val-setcoreproperties"></a>`setCoreProperties`

```sml
val setCoreProperties : editor -> OpcProps.core_properties -> unit
```

`setCoreProperties ed props` writes `docProps/core.xml` and ensures its package relationship.

### <a name="val-setappproperties"></a>`setAppProperties`

```sml
val setAppProperties : editor -> OpcProps.app_properties -> unit
```

`setAppProperties ed props` writes `docProps/app.xml` and ensures its package relationship.

### <a name="val-setcustomproperties"></a>`setCustomProperties`

```sml
val setCustomProperties : editor -> OpcProps.custom_property list -> unit
```

`setCustomProperties ed props` writes `docProps/custom.xml` and ensures its package relationship.

### <a name="val-signeditor"></a>`signEditor`

```sml
val signEditor : editor -> {
  algorithm : OpcSig.sig_alg,
  privateKey : OpcSig.private_key,
  certificateDer : Word8Vector.vector,
  signingTime : DateTime.instant option
} -> unit
```

`signEditor ed spec` queues signing all current parts and relationships into the package signature origin.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signeditor.algorithm"></a>`algorithm` | `OpcSig.sig_alg` |  |
| <a name="fld-signeditor.privatekey"></a>`privateKey` | `OpcSig.private_key` |  |
| <a name="fld-signeditor.certificateder"></a>`certificateDer` | `Word8Vector.vector` |  |
| <a name="fld-signeditor.signingtime"></a>`signingTime` | `DateTime.instant option` |  |

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` commits all queued edits to a new OPC ZIP byte vector (raw-copying untouched parts).

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the updated OPC package to `outPath`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` atomically replaces `targetPath` via sibling temporary file rename.

### <a name="val-commitencryptedbytes"></a>`commitEncryptedBytes`

```sml
val commitEncryptedBytes : write_options * OpcCrypto.encrypt_options -> {editor : editor, password : string} -> Word8Vector.vector
```

`commitEncryptedBytes (wopts, copts) {editor, password}` commits and encrypts into an `[MS-OFFCRYPTO]` CFB container.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-commitencryptedbytes.editor"></a>`editor` | `editor` |  |
| <a name="fld-commitencryptedbytes.password"></a>`password` | `string` |  |

### <a name="val-commitencryptedfile"></a>`commitEncryptedFile`

```sml
val commitEncryptedFile : write_options * OpcCrypto.encrypt_options -> {editor : editor, password : string, outPath : string} -> unit
```

`commitEncryptedFile (wopts, copts) {editor, password, outPath}` commits and writes an encrypted Office file atomically.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-commitencryptedfile.editor"></a>`editor` | `editor` |  |
| <a name="fld-commitencryptedfile.password"></a>`password` | `string` |  |
| <a name="fld-commitencryptedfile.outpath"></a>`outPath` | `string` |  |

---

<sub>Generated by runedoc from lib/opc/opc\_sig.sml; do not edit.</sub>
