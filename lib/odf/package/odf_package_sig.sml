(* OASIS ODF Part 2 Package container: ZIP (`mimetype` at byte offset 30),
   `META-INF/manifest.xml`, per-entry encryption, embedded subdocuments
   (`Object N/`), XMLDSig/XAdES, bidirectional Flat XML ODF, and lossless
   surgical editor over `ZipEditor`.

   Area: Data formats *)
signature ODF_PACKAGE =
sig
  (* An opened ODF package (ZIP-backed or Flat XML in-memory). *)
  type package

  (* A mutable surgical lossless edit session over an ODF package. *)
  type editor

  (* One `<manifest:file-entry>` record from `META-INF/manifest.xml`. *)
  type manifest_entry = {
    fullPath : string,
    mediaType : string,
    version : OdfNs.odf_version option,
    size : IntInf.int option,
    preferredViewMode : string option,
    encryption : OdfCrypto.entry_encryption option
  }

  (* Structured error categories for `OdfPackage`. *)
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

  (* Raised on package, manifest, XML, ZIP, encryption, or security errors. *)
  exception OdfError of {
    kind : error_kind,
    entry : string option,
    message : string
  }

  (* Options controlling reading, XML/ZIP safety caps, and decryption. *)
  type read_options = {
    zipLimits : Zip.limits,
    xmlConfig : XmlConfig.config,
    forbidDoctype : bool,
    password : string option,
    decryptLimits : OdfCrypto.decrypt_limits
  }

  (* Default strict, XXE-safe read options (`forbidDoctype = true`, `Zip.iso21320Limits`). *)
  val defaultReadOptions : read_options

  (* Lenient read options allowing `<!DOCTYPE>` declarations when needed. *)
  val lenientReadOptions : read_options

  (* Options controlling committing edited or created ODF packages. *)
  type write_options = {
    zipOptions : Zip.write_options,
    xmlWriteConfig : Xml.write_config,
    stripSignaturesOnEdit : bool,
    encrypt : (OdfCrypto.encrypt_profile * string) option
  }

  (* Default write options for ODF 1.3 packages. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options (fixed timestamps, sorted manifest). *)
  val reproducibleWriteOptions : write_options

  (* ---- Opening, Flat XML & Inspection ---- *)

  (* `openBytes bv` opens an ODF ZIP package or Flat XML ODF document from `bv`. *)
  val openBytes : Word8Vector.vector -> package

  (* `openBytesWith opts bv` opens an ODF package from `bv` under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> package

  (* `openFile path` opens an ODF file at `path`. *)
  val openFile : string -> package

  (* `openFileWith opts path` opens an ODF file at `path` under `opts`. *)
  val openFileWith : read_options -> string -> package

  (* `fromFlatXml doc` converts a Flat XML ODF (`<office:document>`) into an in-memory `package`. *)
  val fromFlatXml : Xml.document -> package

  (* `toFlatXml pkg` converts `pkg` into a single Flat XML ODF (`<office:document>`) document. *)
  val toFlatXml : package -> Xml.document

  (* `close pkg` releases any underlying archive handle (idempotent). *)
  val close : package -> unit

  (* `withPackage path f` opens `path`, passes it to `f`, and closes it cleanly. *)
  val withPackage : string -> (package -> 'a) -> 'a

  (* `kindOf pkg` returns the ODF document kind derived from `mimetype`. *)
  val kindOf : package -> OdfNs.doc_kind

  (* `versionOf pkg` returns the ODF version from manifest or content.xml. *)
  val versionOf : package -> OdfNs.odf_version

  (* `mimeType pkg` returns the exact root MIME media-type string. *)
  val mimeType : package -> string

  (* `isFlatXml pkg` is `true` when `pkg` was opened from Flat XML ODF. *)
  val isFlatXml : package -> bool

  (* `isEncrypted pkg` is `true` if any manifest entry carries `<manifest:encryption-data>`. *)
  val isEncrypted : package -> bool

  (* `mimetypeOffset30Ok pkg` is `true` when entry 0 is uncompressed `mimetype` at exact offset 30 with zero extra fields. *)
  val mimetypeOffset30Ok : package -> bool

  (* `manifestEntries pkg` returns all entries declared in `META-INF/manifest.xml`. *)
  val manifestEntries : package -> manifest_entry list

  (* `listEntries pkg` returns all archive entry paths present in `pkg`. *)
  val listEntries : package -> string list

  (* `hasEntry (pkg, path)` is `true` iff `path` exists in `pkg`. *)
  val hasEntry : package * string -> bool

  (* `readEntryBytes (pkg, path)` reads (and decrypts if encrypted) the bytes of `path`. *)
  val readEntryBytes : package * string -> Word8Vector.vector

  (* `readEntryXml (pkg, path)` parses XML entry `path` under the package's `read_options`. *)
  val readEntryXml : package * string -> Xml.document

  (* `streamEntry (pkg, path, cb)` streams the uncompressed bytes of unencrypted entry `path` to `cb` in bounded memory. *)
  val streamEntry : package * string * (Word8VectorSlice.slice -> unit) -> unit

  (* `metadata pkg` parses meta.xml when present. *)
  val metadata : package -> OdfMeta.metadata option

  (* `subdocuments pkg` lists embedded ODF subdocuments `(prefixPath, mediaType)` such as `("Object 1/", ...)`. *)
  val subdocuments : package -> (string * string) list

  (* `verifySignatures pkg` verifies all signatures in `META-INF/documentsignatures.xml` (if present). *)
  val verifySignatures : package -> XmlDsig.verify_result list

  (* `toPretty pkg` renders a concise `lib/pretty` package summary. *)
  val toPretty : package -> unit Pretty.doc

  (* ---- Creation & Lossless Surgical Editor ---- *)

  (* `emptyEditor {kind, version}` creates a fresh ODF package editor for `kind` and `version`. *)
  val emptyEditor : {kind : OdfNs.doc_kind, version : OdfNs.odf_version} -> editor

  (* `editPackage pkg` opens a lossless surgical editor over `pkg` (raw-copying untouched entries). *)
  val editPackage : package -> editor

  (* `editBytes bv` opens a surgical editor over raw ODF bytes `bv`. *)
  val editBytes : Word8Vector.vector -> editor

  (* `editFile path` opens a surgical editor over the ODF file at `path`. *)
  val editFile : string -> editor

  (* `closeEditor ed` releases any underlying archive handle (idempotent). *)
  val closeEditor : editor -> unit

  (* `setEntryBytes ed {path, mediaType, data}` adds or replaces entry `path` and updates its manifest entry. *)
  val setEntryBytes : editor -> {path : string, mediaType : string, data : Word8Vector.vector} -> unit

  (* `setEntryXml ed {path, mediaType, doc}` serializes `doc` and adds or replaces `path`. *)
  val setEntryXml : editor -> {path : string, mediaType : string, doc : Xml.document} -> unit

  (* `removeEntry ed path` removes `path` and its manifest entry, returning `true` if present. *)
  val removeEntry : editor -> string -> bool

  (* `setMetadata ed meta` writes meta.xml on `ed`. *)
  val setMetadata : editor -> OdfMeta.metadata -> unit

  (* `signEditor ed spec` schedules XMLDSig (+ optional XAdES-BES) signing of all package entries on commit. *)
  val signEditor : editor -> {
    algorithm : XmlDsig.sig_alg,
    privateKey : XmlDsig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option,
    includeXades : bool
  } -> unit

  (* `commitToBytes opts ed` commits `ed` to a new ODF ZIP byte vector with `mimetype` at exact offset 30.

     Example: `let val ed = emptyEditor {kind = OdfNs.Text, version = OdfNs.V1_3} val bv = commitToBytes defaultWriteOptions ed val p = openBytes bv in mimetypeOffset30Ok p andalso kindOf p = OdfNs.Text end` *)
  val commitToBytes : write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the committed ODF package to `outPath`. *)
  val commitToFile : write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` atomically writes and replaces `targetPath`. *)
  val commitAtomic : write_options -> editor -> string -> unit

  (* `commitToFlatXml ed` commits `ed` directly as a Flat XML ODF (`<office:document>`) document. *)
  val commitToFlatXml : editor -> Xml.document
end
