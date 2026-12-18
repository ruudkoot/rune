(* OASIS ODF Part 2 Package container (ZIP with byte-offset-30 mimetype,
   META-INF/manifest.xml, per-entry encryption, XMLDSig/XAdES, bidirectional
   Flat XML ODF, and lossless surgical ZipEditor) (docs/plans/lib/odf.md, M2-M3).

   Implements: ODF_PACKAGE *)
structure OdfPackage :> ODF_PACKAGE =
struct
  type manifest_entry = {
    fullPath : string,
    mediaType : string,
    version : OdfNs.odf_version option,
    size : IntInf.int option,
    preferredViewMode : string option,
    encryption : OdfCrypto.entry_encryption option
  }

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

  exception OdfError of {
    kind : error_kind,
    entry : string option,
    message : string
  }

  fun fail (k, entry, msg) = raise OdfError {kind = k, entry = entry, message = msg}

  type read_options = {
    zipLimits : Zip.limits,
    xmlConfig : XmlConfig.config,
    forbidDoctype : bool,
    password : string option,
    decryptLimits : OdfCrypto.decrypt_limits
  }

  val defaultReadOptions : read_options = {
    zipLimits = Zip.iso21320Limits,
    xmlConfig = XmlConfig.default,
    forbidDoctype = true,
    password = NONE,
    decryptLimits = OdfCrypto.defaultDecryptLimits
  }

  val lenientReadOptions : read_options = {
    zipLimits = Zip.defaultLimits,
    xmlConfig = XmlConfig.default,
    forbidDoctype = false,
    password = NONE,
    decryptLimits = OdfCrypto.defaultDecryptLimits
  }

  type write_options = {
    zipOptions : Zip.write_options,
    xmlWriteConfig : Xml.write_config,
    stripSignaturesOnEdit : bool,
    encrypt : (OdfCrypto.encrypt_profile * string) option
  }

  val defaultWriteOptions : write_options = {
    zipOptions = Zip.defaultWriteOptions,
    xmlWriteConfig = {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false},
    stripSignaturesOnEdit = true,
    encrypt = NONE
  }

  val reproducibleWriteOptions : write_options = {
    zipOptions = Zip.reproducibleWriteOptions,
    xmlWriteConfig = {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false},
    stripSignaturesOnEdit = true,
    encrypt = NONE
  }

  datatype backing =
      ZipBacking of {
        arch : Zip.archive,
        rawPrefixOpt : Word8Vector.vector option,
        mimetypeOk : bool
      }
    | MemBacking of Word8Vector.vector StringMap.map

  type package = {
    backing : backing,
    isFlat : bool,
    readOpts : read_options,
    mime : string,
    kind : OdfNs.doc_kind,
    version : OdfNs.odf_version,
    manifest : manifest_entry list,
    manifestByPath : manifest_entry StringMap.map,
    closed : bool ref
  }

  type sign_spec = {
    algorithm : XmlDsig.sig_alg,
    privateKey : XmlDsig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option,
    includeXades : bool
  }

  type editor = {
    zipEd : ZipEditor.editor option,
    origMem : Word8Vector.vector StringMap.map,
    kind : OdfNs.doc_kind,
    version : OdfNs.odf_version,
    mime : string,
    manifestMap : manifest_entry StringMap.map ref,
    pendingWrites : (string * Word8Vector.vector) StringMap.map ref,
    pendingRemoves : StringSet.set ref,
    pendingSign : sign_spec option ref,
    closed : bool ref
  }

  (* ---- Safe XML Parsing (with mandatory <!DOCTYPE> ban) ---- *)

  fun hasDoctypeDecl (bv : Word8Vector.vector) : bool =
    let
      val n = Int.min (Word8Vector.length bv, 4096)
      val head = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 0, SOME n)))
    in
      String.isSubstring "<!DOCTYPE" head orelse String.isSubstring "<!doctype" head
    end

  fun parseXmlSafe (opts : read_options, entryName : string, bv : Word8Vector.vector) : Xml.document =
    let
      val () =
        if #forbidDoctype opts andalso hasDoctypeDecl bv then
          fail (ForbiddenDoctype entryName, SOME entryName, "<!DOCTYPE> forbidden in ODF XML entry '" ^ entryName ^ "'")
        else ()
      val doc =
        Xml.parseBytes (#xmlConfig opts) bv
        handle XmlPos.XmlError e =>
          fail (XmlError e, SOME entryName, XmlPos.formatError e)
      val () =
        if #forbidDoctype opts andalso isSome (#doctype doc) then
          fail (ForbiddenDoctype entryName, SOME entryName, "<!DOCTYPE> forbidden in ODF XML entry '" ^ entryName ^ "'")
        else ()
    in
      doc
    end

  (* ---- Path Hygiene for Manifest Entries ---- *)

  fun isSafeOdfPath (p : string) : bool =
    if p = "/" then true
    else if size p = 0 orelse String.sub (p, 0) = #"/" orelse String.sub (p, 0) = #"\\" then false
    else
      let
        val segs = String.fields (fn c => c = #"/" orelse c = #"\\") p
      in
        not (List.exists (fn s => s = "..") segs)
      end

  (* ---- META-INF/manifest.xml Codec ---- *)

  fun parseManifestXml (doc : Xml.document) : manifest_entry list =
    let
      val root = #root doc
      val () =
        if #uri (#name root) = SOME OdfNs.nsManifest andalso #localName (#name root) = "manifest" then ()
        else fail (CorruptManifest, SOME "META-INF/manifest.xml", "Root element must be <manifest:manifest>")
      val rootVer = Option.mapPartial OdfNs.parseVersion (Xml.attrValQ (root, {uri = SOME OdfNs.nsManifest, localName = "version"}))
      val fileElems = Xml.findChildren (root, {uri = SOME OdfNs.nsManifest, localName = "file-entry"})
      fun parseOne (fe : Xml.element) : manifest_entry =
        let
          val fullPath =
            case Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "full-path"}) of
              SOME p =>
                if isSafeOdfPath p then p
                else fail (SecurityLimitExceeded, SOME p, "Unsafe path traversal in manifest full-path '" ^ p ^ "'")
            | NONE => fail (CorruptManifest, SOME "META-INF/manifest.xml", "Missing manifest:full-path")
          val mediaType = Option.getOpt (Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "media-type"}), "")
          val ver =
            case Option.mapPartial OdfNs.parseVersion (Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "version"})) of
              SOME v => SOME v
            | NONE => if fullPath = "/" then rootVer else NONE
          val sz = Option.mapPartial IntInf.fromString (Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "size"}))
          val pvm = Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "preferred-view-mode"})
          val enc =
            case Xml.findChild (fe, {uri = SOME OdfNs.nsManifest, localName = "encryption-data"}) of
              NONE => NONE
            | SOME ed =>
                SOME (OdfCrypto.parseEncryptionData {elem = ed, uncompressedSize = Option.getOpt (sz, IntInf.fromInt 0)}
                      handle OdfCrypto.OdfCryptoError {kind, message} =>
                        fail (CryptoError kind, SOME fullPath, message))
        in
          {fullPath = fullPath, mediaType = mediaType, version = ver,
           size = sz, preferredViewMode = pvm, encryption = enc}
        end
    in
      List.map parseOne fileElems
    end

  fun writeManifestXml (ver : OdfNs.odf_version, entries : manifest_entry list) : Xml.document =
    let
      val mf = XmlBuild.ns {prefix = SOME "manifest", uri = OdfNs.nsManifest}
      val sorted =
        ListSort.sort (fn (a : manifest_entry, b : manifest_entry) =>
          if #fullPath a = "/" then LESS
          else if #fullPath b = "/" then GREATER
          else String.compare (#fullPath a, #fullPath b)) entries
      val entryNodes =
        List.map (fn e =>
          let
            val verA = case #version e of SOME v => [#attr mf ("version", OdfNs.versionToString v)] | NONE => []
            val szA = case #size e of SOME sz => [#attr mf ("size", IntInf.toString sz)] | NONE => []
            val pvmA = case #preferredViewMode e of SOME m => [#attr mf ("preferred-view-mode", m)] | NONE => []
            val encCh = case #encryption e of SOME enc => [Xml.Element (OdfCrypto.writeEncryptionData enc)] | NONE => []
          in
            #node mf "file-entry"
              ([#attr mf ("full-path", #fullPath e), #attr mf ("media-type", #mediaType e)] @ verA @ szA @ pvmA)
              encCh
          end) sorted
      val root =
        #el mf "manifest"
          [#decl mf, #attr mf ("version", OdfNs.versionToString ver)]
          entryNodes
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end

  (* ---- Verify ZIP byte-offset-30 mimetype invariant ---- *)

  fun checkZipMimetypeRaw (rawOpt : Word8Vector.vector option, arch : Zip.archive) : bool =
    case Zip.entries arch of
      [] => false
    | e0 :: _ =>
        #name e0 = "mimetype"
        andalso #method e0 = ZipFormat.Store
        andalso #encryption e0 = ZipFormat.NoEncryption
        andalso null (#extra e0)
        andalso not (#dataDescriptor (#flags e0))
        andalso #localHeaderOffset e0 = IntInf.fromInt 0
        andalso (case rawOpt of
                   NONE => true
                 | SOME bv =>
                     Word8Vector.length bv >= 38
                     andalso Word8Vector.sub (bv, 28) = 0w0 andalso Word8Vector.sub (bv, 29) = 0w0
                     andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 30, SOME 8))) = "mimetype")

  fun indexManifest (es : manifest_entry list) : manifest_entry StringMap.map =
    List.foldl (fn (e, m) => StringMap.insert (m, #fullPath e, e)) StringMap.empty es

  fun openZipArchive (opts : read_options, arch : Zip.archive, rawOpt : Word8Vector.vector option) : package =
    let
      val mimeOk = checkZipMimetypeRaw (rawOpt, arch)
      val mfEntry =
        case Zip.find (arch, "META-INF/manifest.xml") of
          SOME e => e
        | NONE => (Zip.close arch; fail (MissingManifest, SOME "META-INF/manifest.xml", "Missing META-INF/manifest.xml"))
      val mfBytes =
        Zip.readEntry (arch, mfEntry)
        handle Zip.ZipError {kind, entry, message, ...} => (Zip.close arch; fail (ZipError kind, entry, message))
      val mfDoc = parseXmlSafe (opts, "META-INF/manifest.xml", mfBytes)
      val manifest = parseManifestXml mfDoc
      val mfMap = indexManifest manifest
      val mimeFromEntry =
        case Zip.find (arch, "mimetype") of
          SOME me => SOME (Ascii.trim (Byte.bytesToString (Zip.readEntry (arch, me))))
        | NONE => NONE
      val rootEntry = StringMap.find (mfMap, "/")
      val mime =
        case (mimeFromEntry, rootEntry) of
          (SOME s, _) => s
        | (NONE, SOME re) => #mediaType re
        | (NONE, NONE) => ""
      val version =
        case rootEntry of
          SOME {version = SOME v, ...} => v
        | _ => OdfNs.V1_3
    in
      {
        backing = ZipBacking {arch = arch, rawPrefixOpt = rawOpt, mimetypeOk = mimeOk},
        isFlat = false,
        readOpts = opts,
        mime = mime,
        kind = OdfNs.kindFromMimeType mime,
        version = version,
        manifest = manifest,
        manifestByPath = mfMap,
        closed = ref false
      }
    end

  (* ---- Bidirectional Flat XML ODF (.fodt / .fods / .fodp / .fodg) ---- *)

  fun fromFlatXml (doc : Xml.document) : package =
    let
      val root = #root doc
      val () =
        if #uri (#name root) = SOME OdfNs.nsOffice andalso #localName (#name root) = "document" then ()
        else fail (NotAnOdfPackage, NONE, "Flat XML ODF root must be <office:document>")
      val mime = Option.getOpt (Xml.attrValQ (root, {uri = SOME OdfNs.nsOffice, localName = "mimetype"}), OdfNs.mimeTypeOf OdfNs.Text)
      val ver = Option.getOpt (Option.mapPartial OdfNs.parseVersion (Xml.attrValQ (root, {uri = SOME OdfNs.nsOffice, localName = "version"})), OdfNs.V1_3)
      val kind = OdfNs.kindFromMimeType mime
      val rootNs = #namespaces root
      fun mkDoc (loc : string, children : Xml.node list) : Word8Vector.vector =
        let
          val el : Xml.element = {
            name = {uri = SOME OdfNs.nsOffice, localName = loc, prefix = SOME "office"},
            namespaces = rootNs,
            attributes = [{name = {uri = SOME OdfNs.nsOffice, localName = "version", prefix = SOME "office"},
                           value = OdfNs.versionToString ver, attrType = XmlDtd.CData, specified = true}],
            children = children
          }
          val d : Xml.document = {
            version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
            baseUri = NONE, prolog = [], doctype = NONE, root = el, epilog = []
          }
        in Xml.writeBytes (#xmlWriteConfig defaultWriteOptions, Encoding.Utf8) d end

      fun findOff loc = Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = loc})
      val metaCh = case findOff "meta" of SOME e => [Xml.Element e] | NONE => []
      val settingsCh = case findOff "settings" of SOME e => [Xml.Element e] | NONE => []
      val fontDeclsCh = case findOff "font-face-decls" of SOME e => [Xml.Element e] | NONE => []
      val stylesCh =
        fontDeclsCh @
        (case findOff "styles" of SOME e => [Xml.Element e] | NONE => []) @
        (case findOff "master-styles" of SOME e => [Xml.Element e] | NONE => [])
      val contentCh =
        (case findOff "scripts" of SOME e => [Xml.Element e] | NONE => []) @
        fontDeclsCh @
        (case findOff "automatic-styles" of SOME e => [Xml.Element e] | NONE => []) @
        (case findOff "body" of SOME e => [Xml.Element e] | NONE => [])

      val entries0 = StringMap.empty
      val entries1 = StringMap.insert (entries0, "mimetype", Byte.stringToBytes mime)
      val entries2 = StringMap.insert (entries1, "content.xml", mkDoc ("document-content", contentCh))
      val entries3 = if null stylesCh then entries2 else StringMap.insert (entries2, "styles.xml", mkDoc ("document-styles", stylesCh))
      val entries4 = if null metaCh then entries3 else StringMap.insert (entries3, "meta.xml", mkDoc ("document-meta", metaCh))
      val entries5 = if null settingsCh then entries4 else StringMap.insert (entries4, "settings.xml", mkDoc ("document-settings", settingsCh))

      fun mkMf (p, mt, vOpt) : manifest_entry =
        {fullPath = p, mediaType = mt, version = vOpt, size = NONE, preferredViewMode = NONE, encryption = NONE}
      val mfList =
        mkMf ("/", mime, SOME ver) ::
        mkMf ("content.xml", "text/xml", NONE) ::
        (if null stylesCh then [] else [mkMf ("styles.xml", "text/xml", NONE)]) @
        (if null metaCh then [] else [mkMf ("meta.xml", "text/xml", NONE)]) @
        (if null settingsCh then [] else [mkMf ("settings.xml", "text/xml", NONE)])
      val entries6 = StringMap.insert (entries5, "META-INF/manifest.xml",
        Xml.writeBytes (#xmlWriteConfig defaultWriteOptions, Encoding.Utf8) (writeManifestXml (ver, mfList)))
    in
      {
        backing = MemBacking entries6,
        isFlat = true,
        readOpts = defaultReadOptions,
        mime = mime,
        kind = kind,
        version = ver,
        manifest = mfList,
        manifestByPath = indexManifest mfList,
        closed = ref false
      }
    end

  fun looksLikeXml (bv : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length bv
      fun first i =
        if i >= n orelse i >= 64 then NONE
        else
          let val b = Word8.toInt (Word8Vector.sub (bv, i))
          in if b = 32 orelse b = 9 orelse b = 10 orelse b = 13 orelse b = 0xEF orelse b = 0xBB orelse b = 0xBF then first (i + 1)
             else SOME b end
    in first 0 = SOME (Char.ord #"<") end

  fun openBytesWith (opts : read_options) (bv : Word8Vector.vector) : package =
    if looksLikeXml bv then
      fromFlatXml (parseXmlSafe (opts, "<flat-odf>", bv))
    else
      let
        val dZip = Zip.defaultReadOptions
        val zipOpts : Zip.read_options = {
          limits = #zipLimits opts, legacyEncoding = #legacyEncoding dZip,
          utf8Mode = #utf8Mode dZip, codecs = #codecs dZip
        }
        val arch =
          Zip.openBytesWith zipOpts bv
          handle Zip.ZipError {kind, entry, message, ...} => fail (ZipError kind, entry, message)
      in
        openZipArchive (opts, arch, SOME bv)
      end

  fun openBytes bv = openBytesWith defaultReadOptions bv

  fun openFileWith (opts : read_options) (path : string) : package =
    let
      val ins = BinIO.openIn path
        handle IO.Io {name, ...} => fail (IoError, SOME name, "Cannot open ODF file '" ^ name ^ "'")
      val head = BinIO.inputN (ins, 64)
      val () = BinIO.closeIn ins
    in
      if looksLikeXml head then
        let
          val all =
            FileIo.readBytes path
            handle IO.Io {name, ...} => fail (IoError, SOME name, "Cannot open ODF file '" ^ name ^ "'")
        in openBytesWith opts all end
      else
        let
          val dZip = Zip.defaultReadOptions
          val zipOpts : Zip.read_options = {
            limits = #zipLimits opts, legacyEncoding = #legacyEncoding dZip,
            utf8Mode = #utf8Mode dZip, codecs = #codecs dZip
          }
          val arch =
            Zip.openFileWith zipOpts path
            handle Zip.ZipError {kind, entry, message, ...} => fail (ZipError kind, entry, message)
        in
          openZipArchive (opts, arch, SOME head)
        end
    end

  fun openFile path = openFileWith defaultReadOptions path

  fun close (pkg : package) : unit =
    if !(#closed pkg) then ()
    else
      (#closed pkg := true;
       case #backing pkg of
         ZipBacking {arch, ...} => Zip.close arch
       | MemBacking _ => ())

  fun withPackage path f =
    let val p = openFile path
    in (f p before close p) handle e => (close p; raise e) end

  fun kindOf (p : package) = #kind p
  fun versionOf (p : package) = #version p
  fun mimeType (p : package) = #mime p
  fun isFlatXml (p : package) = #isFlat p
  fun isEncrypted (p : package) = List.exists (fn e => isSome (#encryption e)) (#manifest p)
  fun mimetypeOffset30Ok (p : package) =
    case #backing p of
      ZipBacking {mimetypeOk, ...} => mimetypeOk
    | MemBacking _ => true
  fun manifestEntries (p : package) = #manifest p

  fun listEntries (p : package) : string list =
    case #backing p of
      ZipBacking {arch, ...} => List.map #name (Zip.entries arch)
    | MemBacking m => StringMap.keys m

  fun hasEntry (p : package, path : string) : bool =
    case #backing p of
      ZipBacking {arch, ...} => isSome (Zip.find (arch, path))
    | MemBacking m => StringMap.member (m, path)

  fun readEntryRaw (p : package, path : string) : Word8Vector.vector =
    case #backing p of
      ZipBacking {arch, ...} =>
        (case Zip.find (arch, path) of
           NONE => fail (EntryNotFound path, SOME path, "ODF entry not found: '" ^ path ^ "'")
         | SOME e =>
             Zip.readEntry (arch, e)
             handle Zip.ZipError {kind, entry, message, ...} => fail (ZipError kind, entry, message))
    | MemBacking m =>
        (case StringMap.find (m, path) of
           SOME bv => bv
         | NONE => fail (EntryNotFound path, SOME path, "ODF entry not found: '" ^ path ^ "'"))

  fun readEntryBytes (p : package, path : string) : Word8Vector.vector =
    let
      val raw = readEntryRaw (p, path)
    in
      case StringMap.find (#manifestByPath p, path) of
        SOME {encryption = SOME encMeta, ...} =>
          (case #password (#readOpts p) of
             NONE => fail (PasswordRequired, SOME path, "Password required to decrypt ODF entry '" ^ path ^ "'")
           | SOME pw =>
               OdfCrypto.decryptEntry (#decryptLimits (#readOpts p)) {password = pw, ciphertext = raw, meta = encMeta}
               handle OdfCrypto.OdfCryptoError {kind, message} => fail (CryptoError kind, SOME path, message))
      | _ => raw
    end

  fun readEntryXml (p : package, path : string) : Xml.document =
    parseXmlSafe (#readOpts p, path, readEntryBytes (p, path))

  fun streamEntry (p : package, path : string, cb : Word8VectorSlice.slice -> unit) : unit =
    case StringMap.find (#manifestByPath p, path) of
      SOME {encryption = SOME _, ...} =>
        cb (Word8VectorSlice.full (readEntryBytes (p, path)))
    | _ =>
        (case #backing p of
           ZipBacking {arch, ...} =>
             (case Zip.find (arch, path) of
                NONE => fail (EntryNotFound path, SOME path, "ODF entry not found: '" ^ path ^ "'")
              | SOME e =>
                  Zip.streamEntry (arch, e, cb)
                  handle Zip.ZipError {kind, entry, message, ...} => fail (ZipError kind, entry, message))
         | MemBacking m =>
             (case StringMap.find (m, path) of
                SOME bv => cb (Word8VectorSlice.full bv)
              | NONE => fail (EntryNotFound path, SOME path, "ODF entry not found: '" ^ path ^ "'")))

  fun metadata (p : package) : OdfMeta.metadata option =
    if hasEntry (p, "meta.xml") then SOME (OdfMeta.parseMeta (readEntryXml (p, "meta.xml")))
    else NONE

  fun subdocuments (p : package) : (string * string) list =
    List.mapPartial (fn e =>
      if #fullPath e <> "/" andalso String.isSuffix "/" (#fullPath e) andalso #mediaType e <> "" then
        SOME (#fullPath e, #mediaType e)
      else NONE) (#manifest p)

  fun verifySignatures (p : package) : XmlDsig.verify_result list =
    if not (hasEntry (p, OdfSig.documentSignaturesPath)) then []
    else
      let
        val sigDoc = readEntryXml (p, OdfSig.documentSignaturesPath)
        fun reader uri =
          if hasEntry (p, uri) then SOME (readEntryBytes (p, uri)) else NONE
      in
        OdfSig.parseAndVerify {sigDoc = sigDoc, readEntry = reader}
      end

  fun mergeNamespacesUnique (nsLists : XmlStream.ns_decl list list) : XmlStream.ns_decl list =
    let
      val seen = ref StringSet.empty
      val acc = ref ([] : XmlStream.ns_decl list)
      fun add (d as {prefix, uri} : XmlStream.ns_decl) =
        let val k = Option.getOpt (prefix, "")
        in
          if StringSet.member (!seen, k) then ()
          else (seen := StringSet.add (!seen, k); acc := d :: !acc)
        end
      val () = List.app (List.app add) nsLists
    in List.rev (!acc) end

  fun toFlatXml (p : package) : Xml.document =
    let
      val metaDocOpt = if hasEntry (p, "meta.xml") then SOME (readEntryXml (p, "meta.xml")) else NONE
      val settingsDocOpt = if hasEntry (p, "settings.xml") then SOME (readEntryXml (p, "settings.xml")) else NONE
      val stylesDocOpt = if hasEntry (p, "styles.xml") then SOME (readEntryXml (p, "styles.xml")) else NONE
      val contentDocOpt = if hasEntry (p, "content.xml") then SOME (readEntryXml (p, "content.xml")) else NONE

      fun nsOf NONE = []
        | nsOf (SOME d) = #namespaces (#root d)
      val allNs = mergeNamespacesUnique [
        [{prefix = SOME "office", uri = OdfNs.nsOffice}],
        nsOf contentDocOpt, nsOf stylesDocOpt, nsOf metaDocOpt, nsOf settingsDocOpt
      ]
      fun pick (NONE, _) = []
        | pick (SOME d, loc) =
            case Xml.findChild (#root d, {uri = SOME OdfNs.nsOffice, localName = loc}) of
              SOME e => [Xml.Element e]
            | NONE => []
      val children =
        pick (metaDocOpt, "meta") @
        pick (settingsDocOpt, "settings") @
        pick (contentDocOpt, "scripts") @
        (case pick (contentDocOpt, "font-face-decls") of [] => pick (stylesDocOpt, "font-face-decls") | xs => xs) @
        pick (stylesDocOpt, "styles") @
        pick (contentDocOpt, "automatic-styles") @
        pick (stylesDocOpt, "master-styles") @
        pick (contentDocOpt, "body")
      val root : Xml.element = {
        name = {uri = SOME OdfNs.nsOffice, localName = "document", prefix = SOME "office"},
        namespaces = allNs,
        attributes = [
          {name = {uri = SOME OdfNs.nsOffice, localName = "version", prefix = SOME "office"},
           value = OdfNs.versionToString (#version p), attrType = XmlDtd.CData, specified = true},
          {name = {uri = SOME OdfNs.nsOffice, localName = "mimetype", prefix = SOME "office"},
           value = #mime p, attrType = XmlDtd.CData, specified = true}
        ],
        children = children
      }
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end

  fun toPretty (p : package) : unit Pretty.doc =
    let
      val hdr =
        "ODF " ^ OdfNs.versionToString (#version p) ^ " (" ^ #mime p ^ ", " ^
        Int.toString (length (listEntries p)) ^ " entries" ^
        (if isEncrypted p then ", encrypted" else "") ^
        (if #isFlat p then ", flat-xml" else "") ^ ")"
    in
      Pretty.text hdr
    end

  (* ---- Creation & Lossless Surgical Editor ---- *)

  fun emptyEditor {kind : OdfNs.doc_kind, version : OdfNs.odf_version} : editor =
    let
      val mime = OdfNs.mimeTypeOf kind
      val rootMf : manifest_entry = {
        fullPath = "/", mediaType = mime, version = SOME version,
        size = NONE, preferredViewMode = NONE, encryption = NONE
      }
    in
      {
        zipEd = NONE,
        origMem = StringMap.empty,
        kind = kind,
        version = version,
        mime = mime,
        manifestMap = ref (StringMap.singleton ("/", rootMf)),
        pendingWrites = ref StringMap.empty,
        pendingRemoves = ref StringSet.empty,
        pendingSign = ref NONE,
        closed = ref false
      }
    end

  fun editPackage (p : package) : editor =
    let
      val (zipEdOpt, mem) =
        case #backing p of
          ZipBacking {arch, ...} => (SOME (ZipEditor.openArchive arch), StringMap.empty)
        | MemBacking m => (NONE, m)
    in
      {
        zipEd = zipEdOpt,
        origMem = mem,
        kind = #kind p,
        version = #version p,
        mime = #mime p,
        manifestMap = ref (#manifestByPath p),
        pendingWrites = ref StringMap.empty,
        pendingRemoves = ref StringSet.empty,
        pendingSign = ref NONE,
        closed = ref false
      }
    end

  fun editBytes (bv : Word8Vector.vector) : editor =
    let val p = openBytes bv
    in editPackage p end

  fun editFile (path : string) : editor =
    let val p = openFile path
    in editPackage p end

  fun closeEditor (ed : editor) : unit =
    if !(#closed ed) then ()
    else
      (#closed ed := true;
       case #zipEd ed of SOME ze => ZipEditor.close ze | NONE => ())

  fun setEntryBytes (ed : editor) {path : string, mediaType : string, data : Word8Vector.vector} : unit =
    let
      val () =
        if not (isSafeOdfPath path) orelse path = "/" then
          fail (SecurityLimitExceeded, SOME path, "Invalid ODF entry path '" ^ path ^ "'")
        else ()
      val entry : manifest_entry = {
        fullPath = path, mediaType = mediaType, version = NONE,
        size = NONE, preferredViewMode = NONE, encryption = NONE
      }
    in
      #pendingRemoves ed := StringSet.remove (!(#pendingRemoves ed), path);
      #pendingWrites ed := StringMap.insert (!(#pendingWrites ed), path, (mediaType, data));
      if path <> "mimetype" andalso not (String.isPrefix "META-INF/" path) then
        #manifestMap ed := StringMap.insert (!(#manifestMap ed), path, entry)
      else ()
    end

  fun setEntryXml (ed : editor) {path : string, mediaType : string, doc : Xml.document} : unit =
    setEntryBytes ed {path = path, mediaType = mediaType,
                      data = Xml.writeBytes (#xmlWriteConfig defaultWriteOptions, Encoding.Utf8) doc}

  fun removeEntry (ed : editor) (path : string) : bool =
    let
      val existed =
        StringMap.member (!(#manifestMap ed), path) orelse StringMap.member (!(#pendingWrites ed), path)
    in
      #pendingWrites ed := StringMap.remove (!(#pendingWrites ed), path);
      #pendingRemoves ed := StringSet.add (!(#pendingRemoves ed), path);
      #manifestMap ed := StringMap.remove (!(#manifestMap ed), path);
      existed
    end

  fun setMetadata (ed : editor) (meta : OdfMeta.metadata) : unit =
    setEntryXml ed {path = "meta.xml", mediaType = "text/xml", doc = OdfMeta.writeMeta (#version ed) meta}

  fun signEditor (ed : editor) (spec : sign_spec) : unit =
    #pendingSign ed := SOME spec

  (* Build final ZIP bytes using ZipEditor (raw-copying untouched parts!) or fresh ZipStream *)
  fun commitToBytes (opts : write_options) (ed : editor) : Word8Vector.vector =
    let
      val mimeBytes = Byte.stringToBytes (#mime ed)
      val zed =
        case #zipEd ed of
          SOME ze => ze
        | NONE =>
            let
              val emptyZip = Zip.createBytes (#zipOptions opts) []
              val ze = ZipEditor.openBytes emptyZip
              val () =
                StringMap.appi (fn (p, bv) =>
                  if p <> "mimetype" andalso p <> "META-INF/manifest.xml" then
                    ZipEditor.addBytes ze (Zip.makeEntryHeader p, bv)
                  else ()) (#origMem ed)
            in ze end

      (* Always enforce entry-0 uncompressed mimetype at exact offset 30! *)
      val () = ZipEditor.prependStoredRaw zed {name = "mimetype", data = mimeBytes, dosTime = NONE}

      (* Strip stale signatures on edit unless explicitly preserved or re-signing *)
      val () =
        if #stripSignaturesOnEdit opts orelse isSome (!(#pendingSign ed)) then
          (ignore (ZipEditor.remove zed OdfSig.documentSignaturesPath);
           #manifestMap ed := StringMap.remove (!(#manifestMap ed), OdfSig.documentSignaturesPath))
        else ()

      val () = StringSet.app (fn p => ignore (ZipEditor.remove zed p)) (!(#pendingRemoves ed))

      val mfMap = ref (!(#manifestMap ed))
      val writtenEntriesForSig = ref ([] : (string * Word8Vector.vector) list)
      val encIdx = ref 0

      val () =
        StringMap.appi (fn (path, (mt, rawData)) =>
          if path = "mimetype" orelse path = "META-INF/manifest.xml" then ()
          else
            let
              val () = ignore (ZipEditor.remove zed path)
              val () = writtenEntriesForSig := (path, rawData) :: !writtenEntriesForSig
            in
              case #encrypt opts of
                NONE =>
                  ZipEditor.addBytes zed (Zip.makeEntryHeader path, rawData)
              | SOME (prof, pw) =>
                  if String.isPrefix "META-INF/" path then
                    ZipEditor.addBytes zed (Zip.makeEntryHeader path, rawData)
                  else
                    let
                      val idx = !encIdx
                      val () = encIdx := idx + 1
                      val entryProf =
                        case #rngSeed prof of
                          NONE => prof
                        | SOME s =>
                            let
                              val sBytes = Word8Vector.tabulate (8, fn i =>
                                Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (s, Word.fromInt ((7 - i) * 8)), 0wxFF))))
                              val h = Sha256.digestBytes (Word8Vector.concat [sBytes, Byte.stringToBytes (Int.toString idx ^ ":" ^ path)])
                              fun b i = Word64.fromInt (Word8.toInt (Word8Vector.sub (h, i)))
                              val s' =
                                Word64.orb (Word64.<< (b 0, 0w56),
                                Word64.orb (Word64.<< (b 1, 0w48),
                                Word64.orb (Word64.<< (b 2, 0w40),
                                Word64.orb (Word64.<< (b 3, 0w32),
                                Word64.orb (Word64.<< (b 4, 0w24),
                                Word64.orb (Word64.<< (b 5, 0w16),
                                Word64.orb (Word64.<< (b 6, 0w8), b 7)))))))
                            in
                              {cipher = #cipher prof, kdf = #kdf prof, rngSeed = SOME s'}
                            end
                      val {ciphertext, meta} = OdfCrypto.encryptEntry entryProf {password = pw, plaintext = rawData}
                      val h0 = Zip.makeEntryHeader path
                      val hStore : Zip.entry_header = {
                        name = #name h0, kind = #kind h0, method = SOME ZipFormat.Store,
                        deflateLevel = NONE, mtime = #mtime h0, dosTime = #dosTime h0,
                        unixMode = #unixMode h0, externalAttrs = #externalAttrs h0,
                        comment = #comment h0, extra = [], encryption = NONE
                      }
                      val mfE : manifest_entry = {
                        fullPath = path, mediaType = mt, version = NONE,
                        size = SOME (#uncompressedSize meta), preferredViewMode = NONE,
                        encryption = SOME meta
                      }
                    in
                      ZipEditor.addBytes zed (hStore, ciphertext);
                      mfMap := StringMap.insert (!mfMap, path, mfE)
                    end
            end) (!(#pendingWrites ed))

      (* Write META-INF/manifest.xml *)
      val mfBytes = Xml.writeBytes (#xmlWriteConfig opts, Encoding.Utf8) (writeManifestXml (#version ed, StringMap.values (!mfMap)))
      val () = ignore (ZipEditor.remove zed "META-INF/manifest.xml")
      val () = ZipEditor.addBytes zed (Zip.makeEntryHeader "META-INF/manifest.xml", mfBytes)

      (* Optional XMLDSig + XAdES-BES signing over all entries *)
      val () =
        case !(#pendingSign ed) of
          NONE => ()
        | SOME {algorithm, privateKey, certificateDer, signingTime, includeXades} =>
            let
              val sigDoc = OdfSig.createDocumentSignatures {
                version = #version ed,
                algorithm = algorithm,
                privateKey = privateKey,
                certificateDer = certificateDer,
                signingTime = signingTime,
                includeXades = includeXades,
                entries = ("META-INF/manifest.xml", mfBytes) :: List.rev (!writtenEntriesForSig)
              }
              val sigBytes = Xml.writeBytes (#xmlWriteConfig opts, Encoding.Utf8) sigDoc
            in
              ZipEditor.addBytes zed (Zip.makeEntryHeader OdfSig.documentSignaturesPath, sigBytes)
            end

      val outBytes = ZipEditor.commitToBytes (#zipOptions opts) zed
      val () = case #zipEd ed of NONE => ZipEditor.close zed | SOME _ => ()
    in
      outBytes
    end

  fun commitToFile (opts : write_options) (ed : editor) (outPath : string) : unit =
    let
      val bv = commitToBytes opts ed
    in
      FileIo.writeBytes (outPath, bv)
      handle IO.Io {name, ...} => fail (IoError, SOME name, "Cannot write ODF file '" ^ name ^ "'")
    end

  fun commitAtomic (opts : write_options) (ed : editor) (targetPath : string) : unit =
    let
      val bv = commitToBytes opts ed
    in
      FileIo.writeBytesAtomic (targetPath, bv)
    end
    handle e as OdfError _ => raise e
         | e => fail (IoError, SOME targetPath, exnMessage e)

  fun commitToFlatXml (ed : editor) : Xml.document =
    let
      val bv = commitToBytes defaultWriteOptions ed
      val p = openBytes bv
    in
      (toFlatXml p before close p) handle e => (close p; raise e)
    end
end
