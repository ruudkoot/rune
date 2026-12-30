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
    origPkg : (package * bool) option,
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

  (* ---- Safe XML Parsing (with mandatory <!DOCTYPE> ban before entity expansion) ---- *)

  fun isDtdLimitCode (code : string) : bool =
    String.isPrefix "LIMIT-ENTITY-" code
    orelse String.isPrefix "LIMIT-EXPANDED-" code
    orelse String.isPrefix "LIMIT-DTD-" code

  fun parseXmlSafe (opts : read_options, entryName : string, bv : Word8Vector.vector) : Xml.document =
    let
      val baseCfg = #xmlConfig opts
      val parseCfg =
        if #forbidDoctype opts then
          let
            val l = XmlConfig.limitsOf baseCfg
            val prologLim : XmlConfig.limits = {
              maxInputBytes = #maxInputBytes l,
              maxElementDepth = #maxElementDepth l,
              maxEntityDepth = SOME 0,
              maxEntityExpansions = SOME 0,
              maxExpandedBytes = SOME 0,
              maxAttributes = #maxAttributes l,
              maxTokenBytes = #maxTokenBytes l,
              maxDtdStates = SOME 0
            }
            val prologCfg =
              XmlConfig.withReportDtd true
                (XmlConfig.withResolver XmlConfig.Deny
                  (XmlConfig.withLimits prologLim baseCfg))
            val reader =
              XmlStream.fromBytes prologCfg bv
              handle XmlPos.XmlError e =>
                fail (XmlError e, SOME entryName, XmlPos.formatError e)
            fun scanProlog () =
              case XmlStream.next reader of
                NONE => ()
              | SOME (XmlStream.Doctype _, _) =>
                  fail (ForbiddenDoctype entryName, SOME entryName,
                        "<!DOCTYPE> forbidden in ODF XML entry '" ^ entryName ^ "'")
              | SOME (XmlStream.StartElement _, _) => ()
              | SOME _ => scanProlog ()
            val () =
              scanProlog ()
              handle e as OdfError _ => raise e
                   | XmlPos.XmlError e =>
                       if #category e = XmlPos.Limit andalso isDtdLimitCode (#code e) then
                         fail (ForbiddenDoctype entryName, SOME entryName,
                               "<!DOCTYPE> / DTD expansion forbidden in ODF XML entry '" ^ entryName ^ "'")
                       else fail (XmlError e, SOME entryName, XmlPos.formatError e)
          in
            XmlConfig.withReportDtd true (XmlConfig.withResolver XmlConfig.Deny baseCfg)
          end
        else baseCfg
      val doc =
        Xml.parseBytes parseCfg bv
        handle XmlPos.XmlError e =>
          fail (XmlError e, SOME entryName, XmlPos.formatError e)
      val () =
        if #forbidDoctype opts andalso Option.isSome (#doctype doc) then
          fail (ForbiddenDoctype entryName, SOME entryName, "<!DOCTYPE> forbidden in ODF XML entry '" ^ entryName ^ "'")
        else ()
    in
      doc
    end

  (* ---- Path Hygiene & Case-Collision Keys for ZIP / Manifest Entries ---- *)

  fun hasDrivePrefix (seg : string) : bool =
    String.size seg >= 2
    andalso String.sub (seg, 1) = #":"
    andalso Ascii.isAlpha (String.sub (seg, 0))

  fun hasEncodedSlashOrBackslash (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i + 2 >= n then false
        else if String.sub (s, i) = #"%" then
          let
            val c1 = Ascii.toLowerChar (String.sub (s, i + 1))
            val c2 = Ascii.toLowerChar (String.sub (s, i + 2))
          in
            if (c1 = #"2" andalso c2 = #"f")
               orelse (c1 = #"5" andalso c2 = #"c")
               orelse (c1 = #"0" andalso c2 = #"0") then true
            else lp (i + 1)
          end
        else lp (i + 1)
    in lp 0 end

  fun decodePercentSafe (s : string) : string =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if String.sub (s, i) = #"%" andalso i + 2 < n then
          case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
            (SOME hi, SOME lo) => lp (i + 3, String.str (Char.chr (hi * 16 + lo)) :: acc)
          | _ => lp (i + 1, "%" :: acc)
        else lp (i + 1, String.str (String.sub (s, i)) :: acc)
    in lp (0, []) end

  fun percentDecodeStrict (s : string) : string option =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then SOME (String.concat (List.rev acc))
        else if String.sub (s, i) = #"%" then
          if i + 2 >= n then NONE
          else
            case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
              (SOME hi, SOME lo) => lp (i + 3, String.str (Char.chr (hi * 16 + lo)) :: acc)
            | _ => NONE
        else lp (i + 1, String.str (String.sub (s, i)) :: acc)
    in lp (0, []) end

  fun checkPathClean (p : string) : bool =
    let
      val n = String.size p
    in
      if n = 0 orelse String.sub (p, 0) = #"/" orelse String.sub (p, 0) = #"\\" then false
      else if CharVector.exists (fn c =>
                let val b = Char.ord c
                in b < 32 orelse b = 127 orelse c = #"\\" end) p then false
      else
        let
          val trimmed = if String.sub (p, n - 1) = #"/" then String.substring (p, 0, n - 1) else p
        in
          if String.size trimmed = 0 then false
          else
            let val segs = String.fields (fn c => c = #"/") trimmed
            in
              not (List.exists (fn s => s = "" orelse s = "." orelse s = ".." orelse hasDrivePrefix s) segs)
            end
        end
    end

  fun isSafeOdfPath (p : string) : bool =
    if p = "/" then true
    else
      not (hasEncodedSlashOrBackslash p)
      andalso checkPathClean p
      andalso checkPathClean (decodePercentSafe p)

  fun collisionKey (p : string) : string =
    if p = "/" then "/"
    else
      let
        val n = String.size p
        val trimmed = if n > 0 andalso String.sub (p, n - 1) = #"/" then String.substring (p, 0, n - 1) else p
      in
        Ascii.toLower trimmed
      end

  fun parseStrictNonNegIntInf (attrName : string, raw : string) : IntInf.int =
    let
      val t = Ascii.trim raw
      val n = String.size t
    in
      if n = 0 orelse n > 30 orelse not (CharVector.all Char.isDigit t) then
        fail (CorruptManifest, SOME "META-INF/manifest.xml", "Invalid " ^ attrName ^ " value '" ^ raw ^ "'")
      else
        case IntInf.fromString t of
          SOME v => v
        | NONE => fail (CorruptManifest, SOME "META-INF/manifest.xml", "Invalid " ^ attrName ^ " value '" ^ raw ^ "'")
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
      val seenExact = ref StringSet.empty
      val seenKeys = ref StringSet.empty
      fun parseOne (fe : Xml.element) : manifest_entry =
        let
          val fullPath =
            case Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "full-path"}) of
              SOME p =>
                if isSafeOdfPath p then p
                else fail (SecurityLimitExceeded, SOME p, "Unsafe path traversal in manifest full-path '" ^ p ^ "'")
            | NONE => fail (CorruptManifest, SOME "META-INF/manifest.xml", "Missing manifest:full-path")
          val cKey = collisionKey fullPath
          val () =
            if StringSet.member (!seenExact, fullPath) then
              fail (CorruptManifest, SOME fullPath, "Duplicate manifest full-path '" ^ fullPath ^ "'")
            else if StringSet.member (!seenKeys, cKey) then
              fail (SecurityLimitExceeded, SOME fullPath, "Case-colliding manifest full-path '" ^ fullPath ^ "'")
            else
              (seenExact := StringSet.add (!seenExact, fullPath);
               seenKeys := StringSet.add (!seenKeys, cKey))
          val mediaType = Option.getOpt (Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "media-type"}), "")
          val ver =
            case Option.mapPartial OdfNs.parseVersion (Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "version"})) of
              SOME v => SOME v
            | NONE => if fullPath = "/" then rootVer else NONE
          val sz =
            case Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "size"}) of
              NONE => NONE
            | SOME s => SOME (parseStrictNonNegIntInf ("manifest:size", s))
          val pvm = Xml.attrValQ (fe, {uri = SOME OdfNs.nsManifest, localName = "preferred-view-mode"})
          val enc =
            case Xml.findChildren (fe, {uri = SOME OdfNs.nsManifest, localName = "encryption-data"}) of
              [] => NONE
            | [ed] =>
                SOME (OdfCrypto.parseEncryptionData {elem = ed, uncompressedSize = Option.getOpt (sz, IntInf.fromInt 0)}
                      handle OdfCrypto.CryptoError {kind, message} =>
                        fail (CryptoError kind, SOME fullPath, message))
            | _ => fail (CorruptManifest, SOME fullPath, "Duplicate <manifest:encryption-data> on '" ^ fullPath ^ "'")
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
        andalso IntInf.> (#uncompressedSize e0, IntInf.fromInt 0)
        andalso #compressedSize e0 = #uncompressedSize e0
        andalso (case rawOpt of
                   NONE => true
                 | SOME bv =>
                     Word8Vector.length bv >= 38
                     andalso Word8Vector.sub (bv, 0) = 0wx50 andalso Word8Vector.sub (bv, 1) = 0wx4B
                     andalso Word8Vector.sub (bv, 2) = 0wx03 andalso Word8Vector.sub (bv, 3) = 0wx04
                     andalso Word8.andb (Word8Vector.sub (bv, 6), 0wx08) = 0w0
                     andalso Word8Vector.sub (bv, 8) = 0w0 andalso Word8Vector.sub (bv, 9) = 0w0
                     andalso Word8Vector.sub (bv, 26) = 0w8 andalso Word8Vector.sub (bv, 27) = 0w0
                     andalso Word8Vector.sub (bv, 28) = 0w0 andalso Word8Vector.sub (bv, 29) = 0w0
                     andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 30, SOME 8))) = "mimetype")

  fun indexManifest (es : manifest_entry list) : manifest_entry StringMap.map =
    List.foldl (fn (e, m) => StringMap.insert (m, #fullPath e, e)) StringMap.empty es

  fun openZipArchive (opts : read_options, arch : Zip.archive, rawOpt : Word8Vector.vector option) : package =
    (let
       val zipEntries = Zip.entries arch
       (* Reject unsafe ZIP entry paths and case-insensitive collisions across all members *)
       val _ =
         List.foldl (fn (e : Zip.entry, seenKeys) =>
           let val nm = #name e
           in
             if nm = "/" orelse not (isSafeOdfPath nm) then
               fail (SecurityLimitExceeded, SOME nm, "Unsafe ZIP entry path '" ^ nm ^ "'")
             else
               let val ck = collisionKey nm
               in
                 if StringSet.member (seenKeys, ck) then
                   fail (SecurityLimitExceeded, SOME nm, "Case-colliding ZIP entry path '" ^ nm ^ "'")
                 else StringSet.add (seenKeys, ck)
               end
           end) StringSet.empty zipEntries

       val mimeOk = checkZipMimetypeRaw (rawOpt, arch)
       val mfEntry =
         case Zip.find (arch, "META-INF/manifest.xml") of
           SOME e => e
         | NONE => fail (MissingManifest, SOME "META-INF/manifest.xml", "Missing META-INF/manifest.xml")
       val mfBytes =
         Zip.readEntry (arch, mfEntry)
         handle Zip.ZipError {kind, entry, message, ...} => fail (ZipError kind, entry, message)
       val mfDoc = parseXmlSafe (opts, "META-INF/manifest.xml", mfBytes)
       val manifest = parseManifestXml mfDoc
       val mfMap = indexManifest manifest

       (* Guard total declared uncompressed size across encrypted manifest entries *)
       val () =
         case #maxTotalUncompressed (#zipLimits opts) of
           NONE => ()
         | SOME maxTot =>
             let
               val encTotal =
                 List.foldl (fn (e : manifest_entry, acc) =>
                   case (#encryption e, #size e) of
                     (SOME _, SOME sz) => IntInf.+ (acc, sz)
                   | _ => acc) (IntInf.fromInt 0) manifest
             in
               if IntInf.> (encTotal, maxTot) then
                 fail (SecurityLimitExceeded, SOME "META-INF/manifest.xml",
                       "Total declared encrypted entry size exceeds maxTotalUncompressed")
               else ()
             end

       val mimeFromEntry =
         case Zip.find (arch, "mimetype") of
           SOME me =>
             if IntInf.> (#uncompressedSize me, IntInf.fromInt 4096) then
               fail (InvalidMimetypeEntry, SOME "mimetype", "mimetype entry exceeds 4096 bytes")
             else
               let
                 val rawMime =
                   Zip.readEntry (arch, me)
                   handle Zip.ZipError {kind, entry, message, ...} => fail (ZipError kind, entry, message)
                 val trimmed = Ascii.trim (Byte.bytesToString rawMime)
               in
                 if CharVector.exists (fn c => let val b = Char.ord c in b < 32 orelse b = 127 end) trimmed then
                   fail (InvalidMimetypeEntry, SOME "mimetype", "mimetype entry contains control characters")
                 else SOME trimmed
               end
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
     end)
    handle ex => (Zip.close arch handle _ => (); raise ex)

  (* ---- Bidirectional Flat XML ODF (.fodt / .fods / .fodp / .fodg) ---- *)

  fun fromFlatXmlWith (opts : read_options) (doc : Xml.document) : package =
    let
      val () =
        if #forbidDoctype opts andalso Option.isSome (#doctype doc) then
          fail (ForbiddenDoctype "<flat-odf>", SOME "<flat-odf>", "<!DOCTYPE> forbidden in Flat XML ODF")
        else ()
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
        readOpts = opts,
        mime = mime,
        kind = kind,
        version = ver,
        manifest = mfList,
        manifestByPath = indexManifest mfList,
        closed = ref false
      }
    end

  fun fromFlatXml (doc : Xml.document) : package = fromFlatXmlWith defaultReadOptions doc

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
      fromFlatXmlWith opts (parseXmlSafe (opts, "<flat-odf>", bv))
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
      val head =
        FileIo.readPrefixBytes (64, path)
        handle IO.Io {name, ...} => fail (IoError, SOME name, "Cannot open ODF file '" ^ name ^ "'")
    in
      if looksLikeXml head then
        let
          val all =
            (case #maxInputBytes (XmlConfig.limitsOf (#xmlConfig opts)) of
               SOME maxB => FileIo.readBytesBounded (IntInf.fromInt maxB, path)
             | NONE => FileIo.readBytes path)
            handle FileIo.FileTooLarge {path = p, ...} =>
                     fail (SecurityLimitExceeded, SOME p, "Flat XML ODF file exceeds maxInputBytes")
                 | IO.Io {name, ...} => fail (IoError, SOME name, "Cannot open ODF file '" ^ name ^ "'")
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

  fun minOptInf (a : IntInf.int option, b : IntInf.int option) : IntInf.int option =
    case (a, b) of
      (NONE, y) => y
    | (x, NONE) => x
    | (SOME x, SOME y) => SOME (if IntInf.< (x, y) then x else y)

  fun readEntryBytes (p : package, path : string) : Word8Vector.vector =
    let
      val raw = readEntryRaw (p, path)
    in
      case StringMap.find (#manifestByPath p, path) of
        SOME {encryption = SOME encMeta, ...} =>
          (case #password (#readOpts p) of
             NONE => fail (PasswordRequired, SOME path, "Password required to decrypt ODF entry '" ^ path ^ "'")
           | SOME pw =>
               let
                 val dl = #decryptLimits (#readOpts p)
                 val effLim : OdfCrypto.decrypt_limits = {
                   maxPbkdf2Iterations = #maxPbkdf2Iterations dl,
                   maxArgon2MemoryKiB = #maxArgon2MemoryKiB dl,
                   maxArgon2Iterations = #maxArgon2Iterations dl,
                   maxUncompressedBytes = minOptInf (#maxUncompressedBytes dl, #maxEntryUncompressed (#zipLimits (#readOpts p)))
                 }
               in
                 OdfCrypto.decryptEntry effLim {password = pw, ciphertext = raw, meta = encMeta}
                 handle OdfCrypto.CryptoError {kind, message} => fail (CryptoError kind, SOME path, message)
               end)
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

  fun isExcludedFromDocSig (path : string) : bool =
    path = "mimetype"
    orelse path = "/"
    orelse path = OdfSig.documentSignaturesPath
    orelse path = OdfSig.macroSignaturesPath
    orelse String.isSuffix "/" path

  fun verifySignatures (p : package) : XmlDsig.verify_result list =
    if not (hasEntry (p, OdfSig.documentSignaturesPath)) then []
    else
      let
        val sigDoc = readEntryXml (p, OdfSig.documentSignaturesPath)
        fun reader (path : string) : Word8Vector.vector option =
          if path = "/" orelse not (isSafeOdfPath path)
             orelse path = OdfSig.documentSignaturesPath
             orelse path = OdfSig.macroSignaturesPath then NONE
          else if hasEntry (p, path) then SOME (readEntryBytes (p, path))
          else NONE
        val rawResults = OdfSig.parseAndVerify {sigDoc = sigDoc, readEntry = reader}
        val archiveFiles = List.filter (fn path => not (isExcludedFromDocSig path)) (listEntries p)
        val manifestFiles =
          List.mapPartial (fn e : manifest_entry =>
            let val fp = #fullPath e
            in if isExcludedFromDocSig fp then NONE else SOME fp end) (#manifest p)
        val requiredFiles =
          let
            val s0 = StringSet.singleton "META-INF/manifest.xml"
            val s1 = List.foldl (fn (fp, acc) => StringSet.add (acc, fp)) s0 archiveFiles
            val s2 = List.foldl (fn (fp, acc) => StringSet.add (acc, fp)) s1 manifestFiles
          in StringSet.toList s2 end
        fun decodeSignedUri (u : string) : string =
          Option.getOpt (percentDecodeStrict u, u)
        fun checkCoverage (res : XmlDsig.verify_result) : XmlDsig.verify_result =
          case #status res of
            XmlDsig.Valid =>
              let
                val signedSet =
                  List.foldl (fn (u, acc) => StringSet.add (acc, decodeSignedUri u))
                    StringSet.empty (#signedUris res)
                val uncoveredOpt =
                  List.find (fn fp => not (StringSet.member (signedSet, fp))) requiredFiles
                val missingFromPkgOpt =
                  List.find (fn fp => not (hasEntry (p, fp))) manifestFiles
              in
                case (uncoveredOpt, missingFromPkgOpt) of
                  (SOME missing, _) =>
                    {signatureId = #signatureId res, algorithm = #algorithm res,
                     signingTime = #signingTime res, xades = #xades res,
                     signedUris = [], certificates = #certificates res,
                     status = XmlDsig.SignatureInvalid ("ODF document signature does not cover package entry '" ^ missing ^ "'")}
                | (NONE, SOME missing) =>
                    {signatureId = #signatureId res, algorithm = #algorithm res,
                     signingTime = #signingTime res, xades = #xades res,
                     signedUris = [], certificates = #certificates res,
                     status = XmlDsig.SignatureInvalid ("Manifest entry '" ^ missing ^ "' is missing from signed package")}
                | (NONE, NONE) => res
              end
          | _ => res
      in
        List.map checkCoverage rawResults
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
        origPkg = NONE,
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

  fun editPackageInternal (p : package, ownsPkg : bool) : editor =
    let
      val (zipEdOpt, mem) =
        case #backing p of
          ZipBacking {arch, ...} => (SOME (ZipEditor.openArchive arch), StringMap.empty)
        | MemBacking m => (NONE, m)
    in
      {
        zipEd = zipEdOpt,
        origPkg = SOME (p, ownsPkg),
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

  fun editPackage (p : package) : editor = editPackageInternal (p, false)

  fun editBytes (bv : Word8Vector.vector) : editor =
    let val p = openBytes bv
    in editPackageInternal (p, true) end

  fun editFile (path : string) : editor =
    let val p = openFile path
    in editPackageInternal (p, true) end

  fun closeEditor (ed : editor) : unit =
    if !(#closed ed) then ()
    else
      (#closed ed := true;
       (case #zipEd ed of SOME ze => ZipEditor.close ze | NONE => ());
       (case #origPkg ed of SOME (p, true) => close p | _ => ()))

  fun setEntryBytes (ed : editor) {path : string, mediaType : string, data : Word8Vector.vector} : unit =
    let
      val () =
        if not (isSafeOdfPath path) orelse path = "/" then
          fail (SecurityLimitExceeded, SOME path, "Invalid ODF entry path '" ^ path ^ "'")
        else ()
      val cKey = collisionKey path
      val () =
        if List.exists (fn existing => existing <> path andalso collisionKey existing = cKey)
             (StringMap.keys (!(#manifestMap ed))) then
          fail (SecurityLimitExceeded, SOME path, "Case-colliding ODF entry path '" ^ path ^ "'")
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
    if path = "/" then false
    else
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

      val mfMap = ref (!(#manifestMap ed))

      (* Strip stale signatures on edit unless explicitly preserved or re-signing *)
      val () =
        if #stripSignaturesOnEdit opts orelse Option.isSome (!(#pendingSign ed)) then
          (ignore (ZipEditor.remove zed OdfSig.documentSignaturesPath);
           mfMap := StringMap.remove (!mfMap, OdfSig.documentSignaturesPath))
        else ()

      val () = StringSet.app (fn p => ignore (ZipEditor.remove zed p)) (!(#pendingRemoves ed))

      val entriesForSigMap = ref (StringMap.empty : Word8Vector.vector StringMap.map)
      val encIdx = ref 0

      fun deriveEntryProfile (prof : OdfCrypto.encrypt_profile, path : string) : OdfCrypto.encrypt_profile =
        let
          val idx = !encIdx
          val () = encIdx := idx + 1
        in
          case #rngSeed prof of
            NONE => prof
          | SOME s =>
              let
                val sBytes = Word8Vector.tabulate (8, fn i =>
                  Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (s, Word.fromInt ((7 - i) * 8)), 0wxFF))))
                val h = Sha256.digest (Word8Vector.concat [sBytes, Byte.stringToBytes (Int.toString idx ^ ":" ^ path)])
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
        end

      fun encryptAndAdd (prof : OdfCrypto.encrypt_profile, pw : string, path : string, mt : string, rawData : Word8Vector.vector) : unit =
        let
          val entryProf = deriveEntryProfile (prof, path)
          val {ciphertext, meta} =
            OdfCrypto.encryptEntry entryProf {password = pw, plaintext = rawData}
            handle OdfCrypto.CryptoError {kind, message} => fail (CryptoError kind, SOME path, message)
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
          ignore (ZipEditor.remove zed path);
          ZipEditor.addBytes zed (hStore, ciphertext);
          mfMap := StringMap.insert (!mfMap, path, mfE)
        end

      (* Collect untouched surviving entries when full-package encryption or signing is requested *)
      val () =
        if Option.isSome (#encrypt opts) orelse Option.isSome (!(#pendingSign ed)) then
          case #origPkg ed of
            NONE => ()
          | SOME (pkg, _) =>
              List.app (fn path =>
                if isExcludedFromDocSig path
                   orelse path = "META-INF/manifest.xml"
                   orelse StringSet.member (!(#pendingRemoves ed), path)
                   orelse StringMap.member (!(#pendingWrites ed), path) then ()
                else
                  let
                    val plainBytes = readEntryBytes (pkg, path)
                    val () =
                      if Option.isSome (!(#pendingSign ed)) then
                        entriesForSigMap := StringMap.insert (!entriesForSigMap, path, plainBytes)
                      else ()
                  in
                    case #encrypt opts of
                      NONE => ()
                    | SOME (prof, pw) =>
                        if String.isPrefix "META-INF/" path then ()
                        else
                          let
                            val mt =
                              case StringMap.find (!mfMap, path) of
                                SOME e => #mediaType e
                              | NONE => "application/octet-stream"
                          in
                            encryptAndAdd (prof, pw, path, mt, plainBytes)
                          end
                  end) (listEntries pkg)
        else ()

      val () =
        StringMap.appi (fn (path, (mt, rawData)) =>
          if path = "mimetype" orelse path = "META-INF/manifest.xml" then ()
          else
            let
              val () = ignore (ZipEditor.remove zed path)
              val () =
                if not (isExcludedFromDocSig path) then
                  entriesForSigMap := StringMap.insert (!entriesForSigMap, path, rawData)
                else ()
            in
              case #encrypt opts of
                NONE =>
                  ZipEditor.addBytes zed (Zip.makeEntryHeader path, rawData)
              | SOME (prof, pw) =>
                  if String.isPrefix "META-INF/" path orelse String.isSuffix "/" path then
                    ZipEditor.addBytes zed (Zip.makeEntryHeader path, rawData)
                  else
                    encryptAndAdd (prof, pw, path, mt, rawData)
            end) (!(#pendingWrites ed))

      (* Write META-INF/manifest.xml *)
      val mfBytes = Xml.writeBytes (#xmlWriteConfig opts, Encoding.Utf8) (writeManifestXml (#version ed, StringMap.values (!mfMap)))
      val () = ignore (ZipEditor.remove zed "META-INF/manifest.xml")
      val () = ZipEditor.addBytes zed (Zip.makeEntryHeader "META-INF/manifest.xml", mfBytes)

      (* Optional XMLDSig + XAdES-BES signing over all surviving package entries *)
      val () =
        case !(#pendingSign ed) of
          NONE => ()
        | SOME {algorithm, privateKey, certificateDer, signingTime, includeXades} =>
            let
              val allSignedEntries =
                ("META-INF/manifest.xml", mfBytes) :: StringMap.toList (!entriesForSigMap)
              val sigDoc = OdfSig.createDocumentSignatures {
                version = #version ed,
                algorithm = algorithm,
                privateKey = privateKey,
                certificateDer = certificateDer,
                signingTime = signingTime,
                includeXades = includeXades,
                entries = allSignedEntries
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
