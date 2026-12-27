# structure OdfPackage

[OpenDocument Format Packaging](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfPackage**

|  |  |
| --- | --- |
| Signature | [`ODF_PACKAGE`](../sig/ODF_PACKAGE.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/odf/package/odf\_package.sml](../../../../lib/odf/package/odf_package.sml) |

## Synopsis

```sml
structure OdfPackage :> ODF_PACKAGE
```

OASIS ODF Part 2 Package container (ZIP with byte-offset-30 mimetype,
META-INF/manifest.xml, per-entry encryption, XMLDSig/XAdES, bidirectional
Flat XML ODF, and lossless surgical ZipEditor) (docs/plans/lib/odf.md, M2-M3).

## Members

What each means is on [`ODF_PACKAGE`](../sig/ODF_PACKAGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`editor`](../sig/ODF_PACKAGE.md#type-editor) | *a type of its own* |
| datatype | [`error_kind`](../sig/ODF_PACKAGE.md#type-error_kind) | `NotAnOdfPackage` &#124; `InvalidMimetypeEntry` &#124; `MissingManifest` &#124; `CorruptManifest` &#124; `EntryNotFound` &#124; `PasswordRequired` &#124; `ForbiddenDoctype` &#124; `XmlError` &#124; `ZipError` &#124; `CryptoError` &#124; `SecurityLimitExceeded` &#124; `IoError` |
| type | [`manifest_entry`](../sig/ODF_PACKAGE.md#type-manifest_entry) | `{encryption : {checksum : OdfCrypto.checksum_alg, checksumBytes : Word8Vector.vector option, cipher : OdfCrypto.cipher_alg, iv : Word8Vector.vector, kdf : OdfCrypto.kdf_alg, keySize : int, salt : Word8Vector.vector, startKey : OdfCrypto.start_key_alg, uncompressedSize : IntInf.int} option, fullPath : string, mediaType : string, preferredViewMode : string option, size : IntInf.int option, version : OdfNs.odf_version option}` |
| type | [`package`](../sig/ODF_PACKAGE.md#type-package) | *a type of its own* |
| type | [`read_options`](../sig/ODF_PACKAGE.md#type-read_options) | `{decryptLimits : {maxArgon2Iterations : int, maxArgon2MemoryKiB : int, maxPbkdf2Iterations : int, maxUncompressedBytes : IntInf.int option}, forbidDoctype : bool, password : string option, xmlConfig : XmlConfig.config, zipLimits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}}` |
| type | [`write_options`](../sig/ODF_PACKAGE.md#type-write_options) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}}` |
| exception | [`OdfError`](../sig/ODF_PACKAGE.md#exn-odferror) | `of {entry : string option, kind : error_kind, message : string}` |
| val | [`close`](../sig/ODF_PACKAGE.md#val-close) | `package -> unit` |
| val | [`closeEditor`](../sig/ODF_PACKAGE.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/ODF_PACKAGE.md#val-commitatomic) | `write_options -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/ODF_PACKAGE.md#val-committobytes) | `write_options -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/ODF_PACKAGE.md#val-committofile) | `write_options -> editor -> string -> unit` |
| val | [`commitToFlatXml`](../sig/ODF_PACKAGE.md#val-committoflatxml) | `editor -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`defaultReadOptions`](../sig/ODF_PACKAGE.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/ODF_PACKAGE.md#val-defaultwriteoptions) | `write_options` |
| val | [`editBytes`](../sig/ODF_PACKAGE.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editFile`](../sig/ODF_PACKAGE.md#val-editfile) | `string -> editor` |
| val | [`editPackage`](../sig/ODF_PACKAGE.md#val-editpackage) | `package -> editor` |
| val | [`emptyEditor`](../sig/ODF_PACKAGE.md#val-emptyeditor) | `{kind : OdfNs.doc_kind, version : OdfNs.odf_version} -> editor` |
| val | [`fromFlatXml`](../sig/ODF_PACKAGE.md#val-fromflatxml) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> package` |
| val | [`hasEntry`](../sig/ODF_PACKAGE.md#val-hasentry) | `package * string -> bool` |
| val | [`isEncrypted`](../sig/ODF_PACKAGE.md#val-isencrypted) | `package -> bool` |
| val | [`isFlatXml`](../sig/ODF_PACKAGE.md#val-isflatxml) | `package -> bool` |
| val | [`kindOf`](../sig/ODF_PACKAGE.md#val-kindof) | `package -> OdfNs.doc_kind` |
| val | [`lenientReadOptions`](../sig/ODF_PACKAGE.md#val-lenientreadoptions) | `read_options` |
| val | [`listEntries`](../sig/ODF_PACKAGE.md#val-listentries) | `package -> string list` |
| val | [`manifestEntries`](../sig/ODF_PACKAGE.md#val-manifestentries) | `package -> manifest_entry list` |
| val | [`metadata`](../sig/ODF_PACKAGE.md#val-metadata) | `package -> {creationDate : DateTime.instant option, creator : string option, date : DateTime.instant option, description : string option, editingCycles : int option, editingDuration : DateTime.duration option, generator : string option, initialCreator : string option, keywords : string list, language : string option, printDate : DateTime.instant option, printedBy : string option, statistics : {cellCount : int option, characterCount : int option, imageCount : int option, objectCount : int option, pageCount : int option, paragraphCount : int option, tableCount : int option, wordCount : int option} option, subject : string option, templateHref : string option, title : string option, userDefined : {name : string, value : OdfMeta.user_value} list} option` |
| val | [`mimeType`](../sig/ODF_PACKAGE.md#val-mimetype) | `package -> string` |
| val | [`mimetypeOffset30Ok`](../sig/ODF_PACKAGE.md#val-mimetypeoffset30ok) | `package -> bool` |
| val | [`openBytes`](../sig/ODF_PACKAGE.md#val-openbytes) | `Word8Vector.vector -> package` |
| val | [`openBytesWith`](../sig/ODF_PACKAGE.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> package` |
| val | [`openFile`](../sig/ODF_PACKAGE.md#val-openfile) | `string -> package` |
| val | [`openFileWith`](../sig/ODF_PACKAGE.md#val-openfilewith) | `read_options -> string -> package` |
| val | [`readEntryBytes`](../sig/ODF_PACKAGE.md#val-readentrybytes) | `package * string -> Word8Vector.vector` |
| val | [`readEntryXml`](../sig/ODF_PACKAGE.md#val-readentryxml) | `package * string -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`removeEntry`](../sig/ODF_PACKAGE.md#val-removeentry) | `editor -> string -> bool` |
| val | [`reproducibleWriteOptions`](../sig/ODF_PACKAGE.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`setEntryBytes`](../sig/ODF_PACKAGE.md#val-setentrybytes) | `editor -> {data : Word8Vector.vector, mediaType : string, path : string} -> unit` |
| val | [`setEntryXml`](../sig/ODF_PACKAGE.md#val-setentryxml) | `editor -> {doc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}, mediaType : string, path : string} -> unit` |
| val | [`setMetadata`](../sig/ODF_PACKAGE.md#val-setmetadata) | `editor -> {creationDate : DateTime.instant option, creator : string option, date : DateTime.instant option, description : string option, editingCycles : int option, editingDuration : DateTime.duration option, generator : string option, initialCreator : string option, keywords : string list, language : string option, printDate : DateTime.instant option, printedBy : string option, statistics : {cellCount : int option, characterCount : int option, imageCount : int option, objectCount : int option, pageCount : int option, paragraphCount : int option, tableCount : int option, wordCount : int option} option, subject : string option, templateHref : string option, title : string option, userDefined : {name : string, value : OdfMeta.user_value} list} -> unit` |
| val | [`signEditor`](../sig/ODF_PACKAGE.md#val-signeditor) | `editor -> {algorithm : PkiAlg.sig_alg, certificateDer : Word8Vector.vector, includeXades : bool, privateKey : PkiKey.private_key, signingTime : DateTime.instant option} -> unit` |
| val | [`streamEntry`](../sig/ODF_PACKAGE.md#val-streamentry) | `package * string * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`subdocuments`](../sig/ODF_PACKAGE.md#val-subdocuments) | `package -> (string * string) list` |
| val | [`toFlatXml`](../sig/ODF_PACKAGE.md#val-toflatxml) | `package -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toPretty`](../sig/ODF_PACKAGE.md#val-topretty) | `package -> unit Pretty.doc` |
| val | [`verifySignatures`](../sig/ODF_PACKAGE.md#val-verifysignatures) | `package -> {algorithm : PkiAlg.sig_alg, certificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : PkiKey.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, signatureId : string option, signedUris : string list, signingTime : DateTime.instant option, status : XmlDsig.verify_status, xades : {certDigestHex : string option, signingTime : DateTime.instant option} option} list` |
| val | [`versionOf`](../sig/ODF_PACKAGE.md#val-versionof) | `package -> OdfNs.odf_version` |
| val | [`withPackage`](../sig/ODF_PACKAGE.md#val-withpackage) | `string -> (package -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/odf/package/odf\_package.sml; do not edit.</sub>
