(* ISO/IEC 29500-2:2021 Open Packaging Conventions (OPC) reader, validator,
   Flat OPC transcoder, streaming accessor, and lossless surgical editor
   over `lib/zip`, `lib/xml`, `OpcUri`, `OpcMce`, `OpcCrypto`, and `OpcSig`.

   Area: Data formats *)
signature OPC =
sig
  (* An open random-access OPC package. *)
  type package

  (* Mutable transactional surgical package editor preserving untouched parts raw. *)
  type editor

  (* Relationship target mode (ISO/IEC 29500-2 section 9.3). *)
  datatype target_mode = Internal | External

  (* One relationship entry from `/_rels/.rels` or `/dir/_rels/part.xml.rels`. *)
  type relationship = {
    id : string,
    relType : string,
    target : string,
    targetMode : target_mode
  }

  (* One rule from `/[Content_Types].xml`. *)
  datatype content_type_rule =
      CtDefault of {extension : string, contentType : string}
    | CtOverride of {partName : OpcUri.part_name, contentType : string}

  (* Summary metadata for one OPC part. *)
  type part_info = {
    name : OpcUri.part_name,
    contentType : string,
    compressedSize : IntInf.int option,
    uncompressedSize : IntInf.int option,
    isInterleaved : bool
  }

  (* Failure categories for OPC operations. *)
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

  (* Raised on malformed OPC packages, security violations, or I/O errors. *)
  exception OpcError of {
    kind : error_kind,
    part : string option,
    message : string
  }

  (* Options controlling OPC reading, XML parsing, XXE/DOCTYPE blocking, and decryption. *)
  type read_options = {
    zipLimits : Zip.limits,
    xmlConfig : XmlConfig.config,
    forbidDoctype : bool,
    decryptOptions : OpcCrypto.decrypt_options
  }

  (* Safe default read options (ISO/IEC 29500-2 section 9.1.4 `<!DOCTYPE>` forbidden, `Zip.iso21320Limits`). *)
  val defaultReadOptions : read_options

  (* Strict read options enforcing prefix-shadowing and duplicate-entry rejection at open. *)
  val strictReadOptions : read_options

  (* Lenient recovery options allowing trailing bytes while retaining memory and XXE caps. *)
  val lenientReadOptions : read_options

  (* Options controlling OPC serialization and editing commits. *)
  type write_options = {
    zipOptions : Zip.write_options,
    xmlWriteConfig : Xml.write_config,
    stripSignaturesOnEdit : bool,
    interleaveChunkBytes : int option
  }

  (* Default write options (`Zip.defaultWriteOptions`, UTF-8 XMLDecl, strip stale signatures on edit). *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible build write options. *)
  val reproducibleWriteOptions : write_options

  (* ---- Opening, Inspection & Flat OPC ---- *)

  (* `openBytes data` opens an in-memory OPC ZIP package under `defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> package

  (* `openBytesWith opts data` opens an in-memory OPC package under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> package

  (* `openFile path` opens an on-disk OPC package under `defaultReadOptions`. *)
  val openFile : string -> package

  (* `openFileWith opts path` opens an on-disk OPC package under `opts`. *)
  val openFileWith : read_options -> string -> package

  (* `openEncryptedBytes opts {data, password}` decrypts an `[MS-OFFCRYPTO]` container and opens the inner OPC package. *)
  val openEncryptedBytes : read_options -> {data : Word8Vector.vector, password : string} -> package

  (* `openEncryptedFile opts {path, password}` decrypts an on-disk encrypted Office file and opens the inner OPC package. *)
  val openEncryptedFile : read_options -> {path : string, password : string} -> package

  (* `fromFlatOpc doc` converts a WordprocessingML Flat OPC (`pkg:package`) XML document into an in-memory `package`. *)
  val fromFlatOpc : Xml.document -> package

  (* `toFlatOpc pkg` serializes an entire OPC package into a single Flat OPC (`pkg:package`) XML document. *)
  val toFlatOpc : package -> Xml.document

  (* `close pkg` closes any backing file descriptor (idempotent). *)
  val close : package -> unit

  (* `withPackage path f` opens `path`, applies `f`, and closes cleanly even on exception. *)
  val withPackage : string -> (package -> 'a) -> 'a

  (* ---- Parts, Content Types, Relationships & Properties ---- *)

  (* `parts pkg` lists all logical parts of `pkg` (excluding `[Content_Types].xml`). *)
  val parts : package -> part_info list

  (* `hasPart (pkg, name)` is `true` iff `name` exists (case-insensitively) in `pkg`. *)
  val hasPart : package * OpcUri.part_name -> bool

  (* `contentTypeOf (pkg, name)` resolves the RFC 2616 media type of `name` (`Override` > `Default`). *)
  val contentTypeOf : package * OpcUri.part_name -> string option

  (* `contentTypes pkg` returns all rules parsed from `[Content_Types].xml`. *)
  val contentTypes : package -> content_type_rule list

  (* `readPartBytes (pkg, name)` reads and reassembles (if interleaved) the raw bytes of `name`. *)
  val readPartBytes : package * OpcUri.part_name -> Word8Vector.vector

  (* `readPartXml (pkg, name)` parses XML part `name` (enforcing `forbidDoctype`). *)
  val readPartXml : package * OpcUri.part_name -> Xml.document

  (* `readPartXmlMce cfg (pkg, name)` parses XML part `name` and applies non-destructive MCE preprocessing. *)
  val readPartXmlMce : OpcMce.config -> package * OpcUri.part_name -> Xml.document

  (* `streamPart (pkg, name, emit)` streams chunks of `name` to `emit` in constant memory. *)
  val streamPart : package * OpcUri.part_name * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamPartXml (pkg, name)` opens a bounded-memory `XmlStream.reader` over XML part `name`. *)
  val streamPartXml : package * OpcUri.part_name -> XmlStream.reader

  (* `packageRelationships pkg` returns all root relationships from `/_rels/.rels`. *)
  val packageRelationships : package -> relationship list

  (* `partRelationships (pkg, name)` returns all relationships from `OpcUri.relsPartFor name`. *)
  val partRelationships : package * OpcUri.part_name -> relationship list

  (* `findRelById (rels, id)` finds the relationship with exact ID `id`. *)
  val findRelById : relationship list * string -> relationship option

  (* `findRelsByType (rels, relType)` finds all relationships matching `relType`. *)
  val findRelsByType : relationship list * string -> relationship list

  (* `resolveRelTarget (pkg, sourcePart, rel)` resolves an internal relationship's target `part_name`, or `NONE` if external. *)
  val resolveRelTarget : package * OpcUri.part_name option * relationship -> OpcUri.part_name option

  (* `coreProperties pkg` reads `docProps/core.xml` if linked from `/_rels/.rels`. *)
  val coreProperties : package -> OpcProps.core_properties option

  (* `appProperties pkg` reads `docProps/app.xml` if linked from `/_rels/.rels`. *)
  val appProperties : package -> OpcProps.app_properties option

  (* `customProperties pkg` reads `docProps/custom.xml` if linked from `/_rels/.rels`. *)
  val customProperties : package -> OpcProps.custom_property list

  (* ---- Digital Signatures & Structural Validation ---- *)

  (* `verifySignatures pkg` verifies every OPC XMLDSig signature linked from `_xmlsignatures/origin.sigs`. *)
  val verifySignatures : package -> OpcSig.verify_report list

  (* `toPretty pkg` renders a readable OPC package inspection tree as a `unit Pretty.doc`. *)
  val toPretty : package -> unit Pretty.doc

  (* Validation finding severity. *)
  datatype issue_severity = SeverityError | SeverityWarning

  (* One structural or security validation finding. *)
  type validation_issue = {
    severity : issue_severity,
    part : OpcUri.part_name option,
    code : string,
    message : string
  }

  (* `validate pkg` runs a non-throwing ISO/IEC 29500-2 structural and security audit of `pkg`. *)
  val validate : package -> validation_issue list

  (* ---- Creation & Lossless Surgical Editor ---- *)

  (* `emptyEditor ()` creates a fresh empty OPC package editor.

     Example: `let val ed = emptyEditor () val () = setPartBytes ed {name = OpcUri.parse "/hello.txt", contentType = "text/plain", data = Byte.stringToBytes "hi"} val pkg = openBytes (commitToBytes defaultWriteOptions ed) in Byte.bytesToString (readPartBytes (pkg, OpcUri.parse "/hello.txt")) end = "hi"` *)
  val emptyEditor : unit -> editor

  (* `editPackage pkg` opens a surgical edit session over `pkg` (copying untouched entries raw via `ZipEditor`). *)
  val editPackage : package -> editor

  (* `editBytes data` opens a surgical edit session over in-memory OPC bytes. *)
  val editBytes : Word8Vector.vector -> editor

  (* `editFile path` opens a surgical edit session over an on-disk OPC file. *)
  val editFile : string -> editor

  (* `closeEditor ed` releases any owned underlying package handle (idempotent). *)
  val closeEditor : editor -> unit

  (* `setDefaultContentType ed {extension, contentType}` registers a `<Default>` media-type mapping. *)
  val setDefaultContentType : editor -> {extension : string, contentType : string} -> unit

  (* `setPartBytes ed {name, contentType, data}` adds or replaces binary part `name` and reconciles Content Types. *)
  val setPartBytes : editor -> {name : OpcUri.part_name, contentType : string, data : Word8Vector.vector} -> unit

  (* `setPartXml ed {name, contentType, doc}` adds or replaces XML part `name` and reconciles Content Types. *)
  val setPartXml : editor -> {name : OpcUri.part_name, contentType : string, doc : Xml.document} -> unit

  (* `removePart ed name` removes part `name` (and its `.rels` and `<Override>`), returning whether it existed. *)
  val removePart : editor -> OpcUri.part_name -> bool

  (* `addPackageRel ed {relType, target, targetMode}` allocates a unique `rIdN` and appends a package relationship. *)
  val addPackageRel : editor -> {relType : string, target : string, targetMode : target_mode} -> string

  (* `addPartRel ed (src, {relType, target, targetMode})` allocates a unique `rIdN` and appends a part relationship. *)
  val addPartRel : editor -> OpcUri.part_name * {relType : string, target : string, targetMode : target_mode} -> string

  (* `setPackageRel ed rel` inserts or replaces package relationship with exact ID `#id rel`. *)
  val setPackageRel : editor -> relationship -> unit

  (* `setPartRel ed (src, rel)` inserts or replaces part relationship on `src` with exact ID `#id rel`. *)
  val setPartRel : editor -> OpcUri.part_name * relationship -> unit

  (* `removePackageRel ed id` removes package relationship `id`, returning whether it existed. *)
  val removePackageRel : editor -> string -> bool

  (* `removePartRel ed (src, id)` removes part relationship `id` from `src`, returning whether it existed. *)
  val removePartRel : editor -> OpcUri.part_name * string -> bool

  (* `setCoreProperties ed props` writes `docProps/core.xml` and ensures its package relationship. *)
  val setCoreProperties : editor -> OpcProps.core_properties -> unit

  (* `setAppProperties ed props` writes `docProps/app.xml` and ensures its package relationship. *)
  val setAppProperties : editor -> OpcProps.app_properties -> unit

  (* `setCustomProperties ed props` writes `docProps/custom.xml` and ensures its package relationship. *)
  val setCustomProperties : editor -> OpcProps.custom_property list -> unit

  (* `signEditor ed spec` queues signing all current parts and relationships into the package signature origin. *)
  val signEditor : editor -> {
    algorithm : OpcSig.sig_alg,
    privateKey : OpcSig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option
  } -> unit

  (* `commitToBytes opts ed` commits all queued edits to a new OPC ZIP byte vector (raw-copying untouched parts). *)
  val commitToBytes : write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated OPC package to `outPath`. *)
  val commitToFile : write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` atomically replaces `targetPath` via sibling temporary file rename. *)
  val commitAtomic : write_options -> editor -> string -> unit

  (* `commitEncryptedBytes (wopts, copts) {editor, password}` commits and encrypts into an `[MS-OFFCRYPTO]` CFB container. *)
  val commitEncryptedBytes : write_options * OpcCrypto.encrypt_options -> {editor : editor, password : string} -> Word8Vector.vector

  (* `commitEncryptedFile (wopts, copts) {editor, password, outPath}` commits and writes an encrypted Office file atomically. *)
  val commitEncryptedFile : write_options * OpcCrypto.encrypt_options -> {editor : editor, password : string, outPath : string} -> unit
end
