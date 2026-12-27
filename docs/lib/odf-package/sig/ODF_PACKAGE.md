# signature ODF_PACKAGE

[OpenDocument Format Packaging](../README.md) &rsaquo; Data formats &rsaquo; **ODF_PACKAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/odf/package/odf\_package\_sig.sml](../../../../lib/odf/package/odf_package_sig.sml) |

## Synopsis

```sml
signature ODF_PACKAGE
structure OdfPackage :> ODF_PACKAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfPackage`](../str/OdfPackage.md) | OASIS ODF Part 2 Package container (ZIP with byte-offset-30 mimetype, META-INF/manifest.xml, per-entry encryption, XMLDSig/XAdES, bidirectional Flat XML ODF, and lossless surgical ZipEditor) (docs/plans/lib/odf.md, M2-M3). | [lib/odf/package/odf\_package.sml](../../../../lib/odf/package/odf_package.sml) |

OASIS ODF Part 2 Package container: ZIP (`mimetype` at byte offset 30),
`META-INF/manifest.xml`, per-entry encryption, embedded subdocuments
(`Object N/`), XMLDSig/XAdES, bidirectional Flat XML ODF, and lossless
surgical editor over [`ZipEditor`](../../zip/str/ZipEditor.md).

## Contents

[Opening, Flat XML &amp; Inspection](#opening-flat-xml--inspection) &middot;
[Creation &amp; Lossless Surgical Editor](#creation--lossless-surgical-editor)

## Interface

<pre>
signature ODF_PACKAGE =
sig
  type <a href="#type-package">package</a>
  type <a href="#type-editor">editor</a>
  type <a href="#type-manifest_entry">manifest_entry</a> = {
    <a href="#fld-manifest_entry.fullpath">fullPath</a> : string,
    <a href="#fld-manifest_entry.mediatype">mediaType</a> : string,
    <a href="#fld-manifest_entry.version">version</a> : OdfNs.odf_version option,
    <a href="#fld-manifest_entry.size">size</a> : IntInf.int option,
    <a href="#fld-manifest_entry.preferredviewmode">preferredViewMode</a> : string option,
    <a href="#fld-manifest_entry.encryption">encryption</a> : OdfCrypto.entry_encryption option
  }
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notanodfpackage">NotAnOdfPackage</a>
    | <a href="#con-invalidmimetypeentry">InvalidMimetypeEntry</a>
    | <a href="#con-missingmanifest">MissingManifest</a>
    | <a href="#con-corruptmanifest">CorruptManifest</a>
    | <a href="#con-entrynotfound">EntryNotFound</a> of string
    | <a href="#con-passwordrequired">PasswordRequired</a>
    | <a href="#con-forbiddendoctype">ForbiddenDoctype</a> of string
    | <a href="#con-xmlerror">XmlError</a> of XmlPos.error
    | <a href="#con-ziperror">ZipError</a> of Zip.error_kind
    | <a href="#con-cryptoerror">CryptoError</a> of OdfCrypto.error_kind
    | <a href="#con-securitylimitexceeded">SecurityLimitExceeded</a>
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-odferror">OdfError</a> of {
    <a href="#fld-odferror.kind">kind</a> : error_kind,
    <a href="#fld-odferror.entry">entry</a> : string option,
    <a href="#fld-odferror.message">message</a> : string
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.ziplimits">zipLimits</a> : Zip.limits,
    <a href="#fld-read_options.xmlconfig">xmlConfig</a> : XmlConfig.config,
    <a href="#fld-read_options.forbiddoctype">forbidDoctype</a> : bool,
    <a href="#fld-read_options.password">password</a> : string option,
    <a href="#fld-read_options.decryptlimits">decryptLimits</a> : OdfCrypto.decrypt_limits
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-lenientreadoptions">lenientReadOptions</a> : read_options
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.zipoptions">zipOptions</a> : Zip.write_options,
    <a href="#fld-write_options.xmlwriteconfig">xmlWriteConfig</a> : Xml.write_config,
    <a href="#fld-write_options.stripsignaturesonedit">stripSignaturesOnEdit</a> : bool,
    <a href="#fld-write_options.encrypt">encrypt</a> : (OdfCrypto.encrypt_profile * string) option
  }
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-reproduciblewriteoptions">reproducibleWriteOptions</a> : write_options
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; package
  val <a href="#val-openbyteswith">openBytesWith</a> : read_options -&gt; Word8Vector.vector -&gt; package
  val <a href="#val-openfile">openFile</a> : string -&gt; package
  val <a href="#val-openfilewith">openFileWith</a> : read_options -&gt; string -&gt; package
  val <a href="#val-fromflatxml">fromFlatXml</a> : Xml.document -&gt; package
  val <a href="#val-toflatxml">toFlatXml</a> : package -&gt; Xml.document
  val <a href="#val-close">close</a> : package -&gt; unit
  val <a href="#val-withpackage">withPackage</a> : string -&gt; (package -&gt; 'a) -&gt; 'a
  val <a href="#val-kindof">kindOf</a> : package -&gt; OdfNs.doc_kind
  val <a href="#val-versionof">versionOf</a> : package -&gt; OdfNs.odf_version
  val <a href="#val-mimetype">mimeType</a> : package -&gt; string
  val <a href="#val-isflatxml">isFlatXml</a> : package -&gt; bool
  val <a href="#val-isencrypted">isEncrypted</a> : package -&gt; bool
  val <a href="#val-mimetypeoffset30ok">mimetypeOffset30Ok</a> : package -&gt; bool
  val <a href="#val-manifestentries">manifestEntries</a> : package -&gt; manifest_entry list
  val <a href="#val-listentries">listEntries</a> : package -&gt; string list
  val <a href="#val-hasentry">hasEntry</a> : package * string -&gt; bool
  val <a href="#val-readentrybytes">readEntryBytes</a> : package * string -&gt; Word8Vector.vector
  val <a href="#val-readentryxml">readEntryXml</a> : package * string -&gt; Xml.document
  val <a href="#val-streamentry">streamEntry</a> : package * string * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-metadata">metadata</a> : package -&gt; OdfMeta.metadata option
  val <a href="#val-subdocuments">subdocuments</a> : package -&gt; (string * string) list
  val <a href="#val-verifysignatures">verifySignatures</a> : package -&gt; XmlDsig.verify_result list
  val <a href="#val-topretty">toPretty</a> : package -&gt; unit Pretty.doc
  val <a href="#val-emptyeditor">emptyEditor</a> : {<a href="#fld-emptyeditor.kind">kind</a> : OdfNs.doc_kind, <a href="#fld-emptyeditor.version">version</a> : OdfNs.odf_version} -&gt; editor
  val <a href="#val-editpackage">editPackage</a> : package -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-setentrybytes">setEntryBytes</a> : editor -&gt; {<a href="#fld-setentrybytes.path">path</a> : string, <a href="#fld-setentrybytes.mediatype">mediaType</a> : string, <a href="#fld-setentrybytes.data">data</a> : Word8Vector.vector} -&gt; unit
  val <a href="#val-setentryxml">setEntryXml</a> : editor -&gt; {<a href="#fld-setentryxml.path">path</a> : string, <a href="#fld-setentryxml.mediatype">mediaType</a> : string, <a href="#fld-setentryxml.doc">doc</a> : Xml.document} -&gt; unit
  val <a href="#val-removeentry">removeEntry</a> : editor -&gt; string -&gt; bool
  val <a href="#val-setmetadata">setMetadata</a> : editor -&gt; OdfMeta.metadata -&gt; unit
  val <a href="#val-signeditor">signEditor</a> : editor -&gt; {
    <a href="#fld-signeditor.algorithm">algorithm</a> : XmlDsig.sig_alg,
    <a href="#fld-signeditor.privatekey">privateKey</a> : XmlDsig.private_key,
    <a href="#fld-signeditor.certificateder">certificateDer</a> : Word8Vector.vector,
    <a href="#fld-signeditor.signingtime">signingTime</a> : DateTime.instant option,
    <a href="#fld-signeditor.includexades">includeXades</a> : bool
  } -&gt; unit
  val <a href="#val-committobytes">commitToBytes</a> : write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-committoflatxml">commitToFlatXml</a> : editor -&gt; Xml.document
end
</pre>

### <a name="type-package"></a>`package`

```sml
type package
```

An opened ODF package (ZIP-backed or Flat XML in-memory).

### <a name="type-editor"></a>`editor`

```sml
type editor
```

A mutable surgical lossless edit session over an ODF package.

### <a name="type-manifest_entry"></a>`manifest_entry`

```sml
type manifest_entry = {
  fullPath : string,
  mediaType : string,
  version : OdfNs.odf_version option,
  size : IntInf.int option,
  preferredViewMode : string option,
  encryption : OdfCrypto.entry_encryption option
}
```

One `<manifest:file-entry>` record from `META-INF/manifest.xml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-manifest_entry.fullpath"></a>`fullPath` | `string` |  |
| <a name="fld-manifest_entry.mediatype"></a>`mediaType` | `string` |  |
| <a name="fld-manifest_entry.version"></a>`version` | `OdfNs.odf_version option` |  |
| <a name="fld-manifest_entry.size"></a>`size` | `IntInf.int option` |  |
| <a name="fld-manifest_entry.preferredviewmode"></a>`preferredViewMode` | `string option` |  |
| <a name="fld-manifest_entry.encryption"></a>`encryption` | `OdfCrypto.entry_encryption option` |  |

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotAnOdfPackage
  | InvalidMimetypeEntry
  | MissingManifest
  | CorruptManifest
  | EntryNotFound of string
  | PasswordRequired
  | ForbiddenDoctype of string
  | XmlError of XmlPos.error
  | ZipError of Zip.error_kind
  | CryptoError of OdfCrypto.error_kind
  | SecurityLimitExceeded
  | IoError
```

Structured error categories for [`OdfPackage`](../str/OdfPackage.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notanodfpackage"></a>`NotAnOdfPackage` |  |  |
| <a name="con-invalidmimetypeentry"></a>`InvalidMimetypeEntry` |  |  |
| <a name="con-missingmanifest"></a>`MissingManifest` |  |  |
| <a name="con-corruptmanifest"></a>`CorruptManifest` |  |  |
| <a name="con-entrynotfound"></a>`EntryNotFound` | `string` |  |
| <a name="con-passwordrequired"></a>`PasswordRequired` |  |  |
| <a name="con-forbiddendoctype"></a>`ForbiddenDoctype` | `string` |  |
| <a name="con-xmlerror"></a>`XmlError` | `XmlPos.error` |  |
| <a name="con-ziperror"></a>`ZipError` | `Zip.error_kind` |  |
| <a name="con-cryptoerror"></a>`CryptoError` | `OdfCrypto.error_kind` |  |
| <a name="con-securitylimitexceeded"></a>`SecurityLimitExceeded` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-odferror"></a>`OdfError`

```sml
exception OdfError of {
  kind : error_kind,
  entry : string option,
  message : string
}
```

Raised on package, manifest, XML, ZIP, encryption, or security errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-odferror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-odferror.entry"></a>`entry` | `string option` |  |
| <a name="fld-odferror.message"></a>`message` | `string` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  zipLimits : Zip.limits,
  xmlConfig : XmlConfig.config,
  forbidDoctype : bool,
  password : string option,
  decryptLimits : OdfCrypto.decrypt_limits
}
```

Options controlling reading, XML/ZIP safety caps, and decryption.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.ziplimits"></a>`zipLimits` | `Zip.limits` |  |
| <a name="fld-read_options.xmlconfig"></a>`xmlConfig` | `XmlConfig.config` |  |
| <a name="fld-read_options.forbiddoctype"></a>`forbidDoctype` | `bool` |  |
| <a name="fld-read_options.password"></a>`password` | `string option` |  |
| <a name="fld-read_options.decryptlimits"></a>`decryptLimits` | `OdfCrypto.decrypt_limits` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default strict, XXE-safe read options (`forbidDoctype = true`, [`Zip.iso21320Limits`](../../zip/sig/ZIP.md#val-iso21320limits)).

### <a name="val-lenientreadoptions"></a>`lenientReadOptions`

```sml
val lenientReadOptions : read_options
```

Lenient read options allowing `<!DOCTYPE>` declarations when needed.

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  zipOptions : Zip.write_options,
  xmlWriteConfig : Xml.write_config,
  stripSignaturesOnEdit : bool,
  encrypt : (OdfCrypto.encrypt_profile * string) option
}
```

Options controlling committing edited or created ODF packages.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.zipoptions"></a>`zipOptions` | `Zip.write_options` |  |
| <a name="fld-write_options.xmlwriteconfig"></a>`xmlWriteConfig` | `Xml.write_config` |  |
| <a name="fld-write_options.stripsignaturesonedit"></a>`stripSignaturesOnEdit` | `bool` |  |
| <a name="fld-write_options.encrypt"></a>`encrypt` | `(OdfCrypto.encrypt_profile * string) option` |  |

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options for ODF 1.3 packages.

### <a name="val-reproduciblewriteoptions"></a>`reproducibleWriteOptions`

```sml
val reproducibleWriteOptions : write_options
```

Deterministic reproducible write options (fixed timestamps, sorted manifest).

## Opening, Flat XML &amp; Inspection

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> package
```

`openBytes bv` opens an ODF ZIP package or Flat XML ODF document from `bv`.

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : read_options -> Word8Vector.vector -> package
```

`openBytesWith opts bv` opens an ODF package from `bv` under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> package
```

`openFile path` opens an ODF file at `path`.

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : read_options -> string -> package
```

`openFileWith opts path` opens an ODF file at `path` under `opts`.

### <a name="val-fromflatxml"></a>`fromFlatXml`

```sml
val fromFlatXml : Xml.document -> package
```

`fromFlatXml doc` converts a Flat XML ODF (`<office:document>`) into an in-memory [`package`](#type-package).

### <a name="val-toflatxml"></a>`toFlatXml`

```sml
val toFlatXml : package -> Xml.document
```

`toFlatXml pkg` converts `pkg` into a single Flat XML ODF (`<office:document>`) document.

### <a name="val-close"></a>`close`

```sml
val close : package -> unit
```

`close pkg` releases any underlying archive handle (idempotent).

### <a name="val-withpackage"></a>`withPackage`

```sml
val withPackage : string -> (package -> 'a) -> 'a
```

`withPackage path f` opens `path`, passes it to `f`, and closes it cleanly.

### <a name="val-kindof"></a>`kindOf`

```sml
val kindOf : package -> OdfNs.doc_kind
```

`kindOf pkg` returns the ODF document kind derived from `mimetype`.

### <a name="val-versionof"></a>`versionOf`

```sml
val versionOf : package -> OdfNs.odf_version
```

`versionOf pkg` returns the ODF version from manifest or content.xml.

### <a name="val-mimetype"></a>`mimeType`

```sml
val mimeType : package -> string
```

`mimeType pkg` returns the exact root MIME media-type string.

### <a name="val-isflatxml"></a>`isFlatXml`

```sml
val isFlatXml : package -> bool
```

`isFlatXml pkg` is `true` when `pkg` was opened from Flat XML ODF.

### <a name="val-isencrypted"></a>`isEncrypted`

```sml
val isEncrypted : package -> bool
```

`isEncrypted pkg` is `true` if any manifest entry carries `<manifest:encryption-data>`.

### <a name="val-mimetypeoffset30ok"></a>`mimetypeOffset30Ok`

```sml
val mimetypeOffset30Ok : package -> bool
```

`mimetypeOffset30Ok pkg` is `true` when entry 0 is uncompressed `mimetype` at exact offset 30 with zero extra fields.

### <a name="val-manifestentries"></a>`manifestEntries`

```sml
val manifestEntries : package -> manifest_entry list
```

`manifestEntries pkg` returns all entries declared in `META-INF/manifest.xml`.

### <a name="val-listentries"></a>`listEntries`

```sml
val listEntries : package -> string list
```

`listEntries pkg` returns all archive entry paths present in `pkg`.

### <a name="val-hasentry"></a>`hasEntry`

```sml
val hasEntry : package * string -> bool
```

`hasEntry (pkg, path)` is `true` iff `path` exists in `pkg`.

### <a name="val-readentrybytes"></a>`readEntryBytes`

```sml
val readEntryBytes : package * string -> Word8Vector.vector
```

`readEntryBytes (pkg, path)` reads (and decrypts if encrypted) the bytes of `path`.

### <a name="val-readentryxml"></a>`readEntryXml`

```sml
val readEntryXml : package * string -> Xml.document
```

`readEntryXml (pkg, path)` parses XML entry `path` under the package's [`read_options`](#type-read_options).

### <a name="val-streamentry"></a>`streamEntry`

```sml
val streamEntry : package * string * (Word8VectorSlice.slice -> unit) -> unit
```

`streamEntry (pkg, path, cb)` streams the uncompressed bytes of unencrypted entry `path` to `cb` in bounded memory.

### <a name="val-metadata"></a>`metadata`

```sml
val metadata : package -> OdfMeta.metadata option
```

`metadata pkg` parses meta.xml when present.

### <a name="val-subdocuments"></a>`subdocuments`

```sml
val subdocuments : package -> (string * string) list
```

`subdocuments pkg` lists embedded ODF subdocuments `(prefixPath, mediaType)` such as `("Object 1/", ...)`.

### <a name="val-verifysignatures"></a>`verifySignatures`

```sml
val verifySignatures : package -> XmlDsig.verify_result list
```

`verifySignatures pkg` verifies all signatures in `META-INF/documentsignatures.xml` (if present).

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : package -> unit Pretty.doc
```

`toPretty pkg` renders a concise `lib/pretty` package summary.

## Creation &amp; Lossless Surgical Editor

### <a name="val-emptyeditor"></a>`emptyEditor`

```sml
val emptyEditor : {kind : OdfNs.doc_kind, version : OdfNs.odf_version} -> editor
```

`emptyEditor {kind, version}` creates a fresh ODF package editor for `kind` and `version`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emptyeditor.kind"></a>`kind` | `OdfNs.doc_kind` |  |
| <a name="fld-emptyeditor.version"></a>`version` | `OdfNs.odf_version` |  |

### <a name="val-editpackage"></a>`editPackage`

```sml
val editPackage : package -> editor
```

`editPackage pkg` opens a lossless surgical editor over `pkg` (raw-copying untouched entries).

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes bv` opens a surgical editor over raw ODF bytes `bv`.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a surgical editor over the ODF file at `path`.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` releases any underlying archive handle (idempotent).

### <a name="val-setentrybytes"></a>`setEntryBytes`

```sml
val setEntryBytes : editor -> {path : string, mediaType : string, data : Word8Vector.vector} -> unit
```

`setEntryBytes ed {path, mediaType, data}` adds or replaces entry `path` and updates its manifest entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setentrybytes.path"></a>`path` | `string` |  |
| <a name="fld-setentrybytes.mediatype"></a>`mediaType` | `string` |  |
| <a name="fld-setentrybytes.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-setentryxml"></a>`setEntryXml`

```sml
val setEntryXml : editor -> {path : string, mediaType : string, doc : Xml.document} -> unit
```

`setEntryXml ed {path, mediaType, doc}` serializes `doc` and adds or replaces `path`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setentryxml.path"></a>`path` | `string` |  |
| <a name="fld-setentryxml.mediatype"></a>`mediaType` | `string` |  |
| <a name="fld-setentryxml.doc"></a>`doc` | `Xml.document` |  |

### <a name="val-removeentry"></a>`removeEntry`

```sml
val removeEntry : editor -> string -> bool
```

`removeEntry ed path` removes `path` and its manifest entry, returning `true` if present.

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : editor -> OdfMeta.metadata -> unit
```

`setMetadata ed meta` writes meta.xml on `ed`.

### <a name="val-signeditor"></a>`signEditor`

```sml
val signEditor : editor -> {
  algorithm : XmlDsig.sig_alg,
  privateKey : XmlDsig.private_key,
  certificateDer : Word8Vector.vector,
  signingTime : DateTime.instant option,
  includeXades : bool
} -> unit
```

`signEditor ed spec` schedules XMLDSig (+ optional XAdES-BES) signing of all package entries on commit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signeditor.algorithm"></a>`algorithm` | `XmlDsig.sig_alg` |  |
| <a name="fld-signeditor.privatekey"></a>`privateKey` | `XmlDsig.private_key` |  |
| <a name="fld-signeditor.certificateder"></a>`certificateDer` | `Word8Vector.vector` |  |
| <a name="fld-signeditor.signingtime"></a>`signingTime` | `DateTime.instant option` |  |
| <a name="fld-signeditor.includexades"></a>`includeXades` | `bool` |  |

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` commits `ed` to a new ODF ZIP byte vector with `mimetype` at exact offset 30.

**Example** `let val ed = emptyEditor {kind = OdfNs.Text, version = OdfNs.V1_3} val bv = commitToBytes defaultWriteOptions ed val p = openBytes bv in mimetypeOffset30Ok p andalso kindOf p = OdfNs.Text end`

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the committed ODF package to `outPath`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` atomically writes and replaces `targetPath`.

### <a name="val-committoflatxml"></a>`commitToFlatXml`

```sml
val commitToFlatXml : editor -> Xml.document
```

`commitToFlatXml ed` commits `ed` directly as a Flat XML ODF (`<office:document>`) document.

---

<sub>Generated by runedoc from lib/odf/package/odf\_package\_sig.sml; do not edit.</sub>
