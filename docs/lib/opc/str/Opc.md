# structure Opc

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Opc**

|  |  |
| --- | --- |
| Signature | [`OPC`](../sig/OPC.md) |
| Status | required |
| Members | 71 |
| Tests | not listed |
| Source | [lib/opc/opc.sml](../../../../lib/opc/opc.sml) |

## Synopsis

```sml
structure Opc :> OPC
```

ISO/IEC 29500-2:2021 Open Packaging Conventions container, Flat OPC,
Annex C interleaved pieces, and lossless surgical editor over lib/zip
and lib/xml (docs/plans/lib/ooxml.md, M2-M3).

## Members

What each means is on [`OPC`](../sig/OPC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`content_type_rule`](../sig/OPC.md#type-content_type_rule) | `CtDefault` &#124; `CtOverride` |
| type | [`editor`](../sig/OPC.md#type-editor) | *a type of its own* |
| datatype | [`error_kind`](../sig/OPC.md#type-error_kind) | `NotAnOpcPackage` &#124; `EncryptedPackageRequired` &#124; `MissingContentTypes` &#124; `CorruptContentTypes` &#124; `CorruptRelationships` &#124; `DuplicateRelationshipId` &#124; `PartNotFound` &#124; `PrefixShadowing` &#124; `ForbiddenDoctype` &#124; `XmlError` &#124; `MceError` &#124; `ZipError` &#124; `CryptoError` &#124; `SecurityLimitExceeded` &#124; `IoError` |
| datatype | [`issue_severity`](../sig/OPC.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| type | [`package`](../sig/OPC.md#type-package) | *a type of its own* |
| type | [`part_info`](../sig/OPC.md#type-part_info) | `{compressedSize : IntInf.int option, contentType : string, isInterleaved : bool, name : OpcUri.part_name, uncompressedSize : IntInf.int option}` |
| type | [`read_options`](../sig/OPC.md#type-read_options) | `{decryptOptions : {maxOutputBytes : IntInf.int option, maxSpinCount : int, verifyDataIntegrity : bool}, forbidDoctype : bool, xmlConfig : XmlConfig.config, zipLimits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}}` |
| type | [`relationship`](../sig/OPC.md#type-relationship) | `{id : string, relType : string, target : string, targetMode : target_mode}` |
| datatype | [`target_mode`](../sig/OPC.md#type-target_mode) | `Internal` &#124; `External` |
| type | [`validation_issue`](../sig/OPC.md#type-validation_issue) | `{code : string, message : string, part : OpcUri.part_name option, severity : issue_severity}` |
| type | [`write_options`](../sig/OPC.md#type-write_options) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}}` |
| exception | [`OpcError`](../sig/OPC.md#exn-opcerror) | `of {kind : error_kind, message : string, part : string option}` |
| val | [`addPackageRel`](../sig/OPC.md#val-addpackagerel) | `editor -> {relType : string, target : string, targetMode : target_mode} -> string` |
| val | [`addPartRel`](../sig/OPC.md#val-addpartrel) | `editor -> OpcUri.part_name * {relType : string, target : string, targetMode : target_mode} -> string` |
| val | [`appProperties`](../sig/OPC.md#val-appproperties) | `package -> {appVersion : string option, application : string option, characters : int option, charactersWithSpaces : int option, company : string option, docSecurity : int option, extraElements : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, hiddenSlides : int option, lines : int option, manager : string option, notes : int option, pages : int option, paragraphs : int option, slides : int option, template : string option, totalTime : int option, words : int option} option` |
| val | [`close`](../sig/OPC.md#val-close) | `package -> unit` |
| val | [`closeEditor`](../sig/OPC.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/OPC.md#val-commitatomic) | `write_options -> editor -> string -> unit` |
| val | [`commitEncryptedBytes`](../sig/OPC.md#val-commitencryptedbytes) | `write_options * {rngSeed : Word64.word option, scheme : OpcCrypto.scheme} -> {editor : editor, password : string} -> Word8Vector.vector` |
| val | [`commitEncryptedFile`](../sig/OPC.md#val-commitencryptedfile) | `write_options * {rngSeed : Word64.word option, scheme : OpcCrypto.scheme} -> {editor : editor, outPath : string, password : string} -> unit` |
| val | [`commitToBytes`](../sig/OPC.md#val-committobytes) | `write_options -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/OPC.md#val-committofile) | `write_options -> editor -> string -> unit` |
| val | [`contentTypeOf`](../sig/OPC.md#val-contenttypeof) | `package * OpcUri.part_name -> string option` |
| val | [`contentTypes`](../sig/OPC.md#val-contenttypes) | `package -> content_type_rule list` |
| val | [`coreProperties`](../sig/OPC.md#val-coreproperties) | `package -> {category : string option, contentStatus : string option, created : DateTime.instant option, creator : string option, description : string option, identifier : string option, keywords : string option, language : string option, lastModifiedBy : string option, lastPrinted : DateTime.instant option, modified : DateTime.instant option, revision : string option, subject : string option, title : string option, version : string option} option` |
| val | [`customProperties`](../sig/OPC.md#val-customproperties) | `package -> {fmtid : string, name : string, pid : int, value : OpcProps.variant} list` |
| val | [`defaultReadOptions`](../sig/OPC.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/OPC.md#val-defaultwriteoptions) | `write_options` |
| val | [`editBytes`](../sig/OPC.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editFile`](../sig/OPC.md#val-editfile) | `string -> editor` |
| val | [`editPackage`](../sig/OPC.md#val-editpackage) | `package -> editor` |
| val | [`emptyEditor`](../sig/OPC.md#val-emptyeditor) | `unit -> editor` |
| val | [`findRelById`](../sig/OPC.md#val-findrelbyid) | `relationship list * string -> relationship option` |
| val | [`findRelsByType`](../sig/OPC.md#val-findrelsbytype) | `relationship list * string -> relationship list` |
| val | [`fromFlatOpc`](../sig/OPC.md#val-fromflatopc) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> package` |
| val | [`hasPart`](../sig/OPC.md#val-haspart) | `package * OpcUri.part_name -> bool` |
| val | [`lenientReadOptions`](../sig/OPC.md#val-lenientreadoptions) | `read_options` |
| val | [`openBytes`](../sig/OPC.md#val-openbytes) | `Word8Vector.vector -> package` |
| val | [`openBytesWith`](../sig/OPC.md#val-openbyteswith) | `read_options -> Word8Vector.vector -> package` |
| val | [`openEncryptedBytes`](../sig/OPC.md#val-openencryptedbytes) | `read_options -> {data : Word8Vector.vector, password : string} -> package` |
| val | [`openEncryptedFile`](../sig/OPC.md#val-openencryptedfile) | `read_options -> {password : string, path : string} -> package` |
| val | [`openFile`](../sig/OPC.md#val-openfile) | `string -> package` |
| val | [`openFileWith`](../sig/OPC.md#val-openfilewith) | `read_options -> string -> package` |
| val | [`packageRelationships`](../sig/OPC.md#val-packagerelationships) | `package -> relationship list` |
| val | [`partRelationships`](../sig/OPC.md#val-partrelationships) | `package * OpcUri.part_name -> relationship list` |
| val | [`parts`](../sig/OPC.md#val-parts) | `package -> part_info list` |
| val | [`readPartBytes`](../sig/OPC.md#val-readpartbytes) | `package * OpcUri.part_name -> Word8Vector.vector` |
| val | [`readPartXml`](../sig/OPC.md#val-readpartxml) | `package * OpcUri.part_name -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`readPartXmlMce`](../sig/OPC.md#val-readpartxmlmce) | `{applicationDefinedExtElements : {localName : string, uri : string} list, preserveIgnorableWhenMarked : bool, strictStructuralChecks : bool, understoodNamespaces : string list} -> package * OpcUri.part_name -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`removePackageRel`](../sig/OPC.md#val-removepackagerel) | `editor -> string -> bool` |
| val | [`removePart`](../sig/OPC.md#val-removepart) | `editor -> OpcUri.part_name -> bool` |
| val | [`removePartRel`](../sig/OPC.md#val-removepartrel) | `editor -> OpcUri.part_name * string -> bool` |
| val | [`reproducibleWriteOptions`](../sig/OPC.md#val-reproduciblewriteoptions) | `write_options` |
| val | [`resolveRelTarget`](../sig/OPC.md#val-resolvereltarget) | `package * OpcUri.part_name option * relationship -> OpcUri.part_name option` |
| val | [`setAppProperties`](../sig/OPC.md#val-setappproperties) | `editor -> {appVersion : string option, application : string option, characters : int option, charactersWithSpaces : int option, company : string option, docSecurity : int option, extraElements : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, hiddenSlides : int option, lines : int option, manager : string option, notes : int option, pages : int option, paragraphs : int option, slides : int option, template : string option, totalTime : int option, words : int option} -> unit` |
| val | [`setCoreProperties`](../sig/OPC.md#val-setcoreproperties) | `editor -> {category : string option, contentStatus : string option, created : DateTime.instant option, creator : string option, description : string option, identifier : string option, keywords : string option, language : string option, lastModifiedBy : string option, lastPrinted : DateTime.instant option, modified : DateTime.instant option, revision : string option, subject : string option, title : string option, version : string option} -> unit` |
| val | [`setCustomProperties`](../sig/OPC.md#val-setcustomproperties) | `editor -> {fmtid : string, name : string, pid : int, value : OpcProps.variant} list -> unit` |
| val | [`setDefaultContentType`](../sig/OPC.md#val-setdefaultcontenttype) | `editor -> {contentType : string, extension : string} -> unit` |
| val | [`setPackageRel`](../sig/OPC.md#val-setpackagerel) | `editor -> relationship -> unit` |
| val | [`setPartBytes`](../sig/OPC.md#val-setpartbytes) | `editor -> {contentType : string, data : Word8Vector.vector, name : OpcUri.part_name} -> unit` |
| val | [`setPartRel`](../sig/OPC.md#val-setpartrel) | `editor -> OpcUri.part_name * relationship -> unit` |
| val | [`setPartXml`](../sig/OPC.md#val-setpartxml) | `editor -> {contentType : string, doc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}, name : OpcUri.part_name} -> unit` |
| val | [`signEditor`](../sig/OPC.md#val-signeditor) | `editor -> {algorithm : PkiAlg.sig_alg, certificateDer : Word8Vector.vector, privateKey : OpcSig.private_key, signingTime : DateTime.instant option} -> unit` |
| val | [`streamPart`](../sig/OPC.md#val-streampart) | `package * OpcUri.part_name * (Word8VectorSlice.slice -> unit) -> unit` |
| val | [`streamPartXml`](../sig/OPC.md#val-streampartxml) | `package * OpcUri.part_name -> XmlStream.reader` |
| val | [`strictReadOptions`](../sig/OPC.md#val-strictreadoptions) | `read_options` |
| val | [`toFlatOpc`](../sig/OPC.md#val-toflatopc) | `package -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toPretty`](../sig/OPC.md#val-topretty) | `package -> unit Pretty.doc` |
| val | [`validate`](../sig/OPC.md#val-validate) | `package -> validation_issue list` |
| val | [`verifySignatures`](../sig/OPC.md#val-verifysignatures) | `package -> {info : {algorithm : PkiAlg.sig_alg, certificates : {extensions : {critical : bool, oid : Asn1Oid.oid, parsed : X509Ext.ext_value, rawValue : Word8Vector.vector} list, issuer : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, notAfter : DateTime.instant, notBefore : DateTime.instant, publicKey : OpcSig.public_key, rawDer : Word8Vector.vector, rawSpkiDer : Word8Vector.vector, serialNumber : IntInf.int, signatureAlgorithm : PkiAlg.sig_alg, signatureBytes : Word8Vector.vector, subject : {rawDer : Word8Vector.vector option, rdns : {oid : Asn1Oid.oid, tag : PkiName.string_tag, value : string} list list}, tbsDer : Word8Vector.vector, version : int} list, partName : OpcUri.part_name, signatureId : string option, signedParts : OpcUri.part_name list, signingTime : DateTime.instant option}, status : OpcSig.verify_status} list` |
| val | [`withPackage`](../sig/OPC.md#val-withpackage) | `string -> (package -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/opc/opc.sml; do not edit.</sub>
