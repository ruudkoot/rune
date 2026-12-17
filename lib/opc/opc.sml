(* ISO/IEC 29500-2:2021 Open Packaging Conventions container, Flat OPC,
   Annex C interleaved pieces, and lossless surgical editor over lib/zip
   and lib/xml (docs/plans/lib/ooxml.md, M2-M3).

   Implements: OPC *)
structure Opc :> OPC =
struct
  datatype target_mode = Internal | External

  type relationship = {
    id : string,
    relType : string,
    target : string,
    targetMode : target_mode
  }

  datatype content_type_rule =
      CtDefault of {extension : string, contentType : string}
    | CtOverride of {partName : OpcUri.part_name, contentType : string}

  type part_info = {
    name : OpcUri.part_name,
    contentType : string,
    compressedSize : IntInf.int option,
    uncompressedSize : IntInf.int option,
    isInterleaved : bool
  }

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

  exception OpcError of {
    kind : error_kind,
    part : string option,
    message : string
  }

  fun fail (k, pOpt, msg) = raise OpcError {kind = k, part = pOpt, message = msg}

  val nsCt = "http://schemas.openxmlformats.org/package/2006/content-types"
  val nsRels = "http://schemas.openxmlformats.org/package/2006/relationships"
  val nsFlatPkg = "http://schemas.microsoft.com/office/2006/xmlPackage"

  val ctRels = "application/vnd.openxmlformats-package.relationships+xml"
  val ctCore = "application/vnd.openxmlformats-package.core-properties+xml"
  val ctApp = "application/vnd.openxmlformats-officedocument.extended-properties+xml"
  val ctCustom = "application/vnd.openxmlformats-officedocument.custom-properties+xml"
  val ctSigOrigin = "application/vnd.openxmlformats-package.digital-signature-origin"
  val ctSigXml = "application/vnd.openxmlformats-package.digital-signature-xmlsignature+xml"

  val relCore = "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties"
  val relAppTrans = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties"
  val relAppStrict = "http://purl.oclc.org/ooxml/officeDocument/relationships/extendedProperties"
  val relCustomTrans = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/custom-properties"
  val relCustomStrict = "http://purl.oclc.org/ooxml/officeDocument/relationships/customProperties"
  val relSigOrigin = "http://schemas.openxmlformats.org/package/2006/relationships/digital-signature/origin"
  val relSigXml = "http://schemas.openxmlformats.org/package/2006/relationships/digital-signature/signature"

  type read_options = {
    zipLimits : Zip.limits,
    xmlConfig : XmlConfig.config,
    forbidDoctype : bool,
    decryptOptions : OpcCrypto.decrypt_options
  }

  val defaultReadOptions : read_options = {
    zipLimits = Zip.iso21320Limits,
    xmlConfig = XmlConfig.default,
    forbidDoctype = true,
    decryptOptions = OpcCrypto.defaultDecryptOptions
  }

  val strictReadOptions : read_options = {
    zipLimits = Zip.iso21320Limits,
    xmlConfig = XmlConfig.default,
    forbidDoctype = true,
    decryptOptions = OpcCrypto.defaultDecryptOptions
  }

  val lenientReadOptions : read_options = {
    zipLimits = Zip.lenientLimits,
    xmlConfig = XmlConfig.default,
    forbidDoctype = false,
    decryptOptions = OpcCrypto.defaultDecryptOptions
  }

  type write_options = {
    zipOptions : Zip.write_options,
    xmlWriteConfig : Xml.write_config,
    stripSignaturesOnEdit : bool,
    interleaveChunkBytes : int option
  }

  val defaultXmlWriteCfg : Xml.write_config = {
    writeXmlDecl = true,
    emptyElementSyntax = true,
    escapeNonAscii = false
  }

  val defaultWriteOptions : write_options = {
    zipOptions = Zip.defaultWriteOptions,
    xmlWriteConfig = defaultXmlWriteCfg,
    stripSignaturesOnEdit = true,
    interleaveChunkBytes = NONE
  }

  val reproducibleWriteOptions : write_options = {
    zipOptions = Zip.reproducibleWriteOptions,
    xmlWriteConfig = defaultXmlWriteCfg,
    stripSignaturesOnEdit = true,
    interleaveChunkBytes = NONE
  }

  (* ---- Backing storage for a part ---- *)

  datatype part_backing =
      ZipSingle of Zip.entry
    | ZipPieces of Zip.entry list        (* sorted by Annex C piece index *)
    | MemBytes of Word8Vector.vector

  type part_entry = {
    name : OpcUri.part_name,
    backing : part_backing,
    isInterleaved : bool
  }

  type package = {
    zipArch : Zip.archive option,
    closed : bool ref,
    opts : read_options,
    partMap : part_entry StringMap.map,
    partOrder : OpcUri.part_name list,
    ctRules : content_type_rule list,
    ctDefaults : string StringMap.map,
    ctOverrides : string StringMap.map,
    ctBacking : part_backing option
  }

  fun parseXmlStrict (opts : read_options, partLabel : string, bytes : Word8Vector.vector) : Xml.document =
    let
      val doc =
        Xml.parseBytes (#xmlConfig opts) bytes
        handle XmlPos.XmlError err => fail (XmlError err, SOME partLabel, XmlPos.formatError err)
      val () =
        if #forbidDoctype opts andalso isSome (#doctype doc) then
          fail (ForbiddenDoctype partLabel, SOME partLabel,
                "ISO/IEC 29500-2 section 9.1.4 forbids <!DOCTYPE> in OPC XML part '" ^ partLabel ^ "'")
        else ()
    in doc end

  fun parseContentTypes (opts : read_options, bytes : Word8Vector.vector)
      : content_type_rule list * string StringMap.map * string StringMap.map =
    let
      val doc = parseXmlStrict (opts, "/[Content_Types].xml", bytes)
      val root = #root doc
      val () =
        if #localName (#name root) <> "Types" then
          fail (CorruptContentTypes, SOME "/[Content_Types].xml", "root element must be <Types>")
        else ()
      val rulesRev = ref ([] : content_type_rule list)
      val defsRef = ref (StringMap.empty : string StringMap.map)
      val ovsRef = ref (StringMap.empty : string StringMap.map)
      val () =
        List.app
          (fn ch =>
            case #localName (#name ch) of
              "Default" =>
                (case (Xml.attrVal (ch, "Extension"), Xml.attrVal (ch, "ContentType")) of
                   (SOME ext, SOME ct) =>
                     let val lowExt = Ascii.toLower ext
                     in
                       rulesRev := CtDefault {extension = lowExt, contentType = ct} :: !rulesRev;
                       defsRef := StringMap.insert (!defsRef, lowExt, ct)
                     end
                 | _ => fail (CorruptContentTypes, SOME "/[Content_Types].xml", "<Default> missing Extension or ContentType"))
            | "Override" =>
                (case (Xml.attrVal (ch, "PartName"), Xml.attrVal (ch, "ContentType")) of
                   (SOME pnStr, SOME ct) =>
                     let
                       val pn = OpcUri.parse pnStr
                         handle OpcUri.InvalidPartName m => fail (CorruptContentTypes, SOME "/[Content_Types].xml", m)
                     in
                       rulesRev := CtOverride {partName = pn, contentType = ct} :: !rulesRev;
                       ovsRef := StringMap.insert (!ovsRef, OpcUri.canonicalKey pn, ct)
                     end
                 | _ => fail (CorruptContentTypes, SOME "/[Content_Types].xml", "<Override> missing PartName or ContentType"))
            | other =>
                fail (CorruptContentTypes, SOME "/[Content_Types].xml", "unexpected element <" ^ other ^ "> in [Content_Types].xml"))
          (Xml.childElements root)
    in
      (List.rev (!rulesRev), !defsRef, !ovsRef)
    end

  fun serializeContentTypes (rules : content_type_rule list) : Xml.document =
    let
      val ct = XmlBuild.ns {prefix = NONE, uri = nsCt}
      val nodes =
        List.map
          (fn CtDefault {extension, contentType} =>
                #node ct "Default" [XmlBuild.attr ("Extension", extension), XmlBuild.attr ("ContentType", contentType)] []
            | CtOverride {partName, contentType} =>
                #node ct "Override" [XmlBuild.attr ("PartName", OpcUri.toString partName), XmlBuild.attr ("ContentType", contentType)] [])
          rules
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
        baseUri = NONE, prolog = [], doctype = NONE,
        root = #el ct "Types" [#decl ct] nodes, epilog = []
      }
    end

  fun parseRelationships (opts : read_options, relsPartName : string, bytes : Word8Vector.vector) : relationship list =
    let
      val doc = parseXmlStrict (opts, relsPartName, bytes)
      val root = #root doc
      val () =
        if #localName (#name root) <> "Relationships" then
          fail (CorruptRelationships, SOME relsPartName, "root element must be <Relationships>")
        else ()
      val seenIds = ref StringSet.empty
      val relsRev = ref ([] : relationship list)
      val () =
        List.app
          (fn ch =>
            if #localName (#name ch) <> "Relationship" then ()
            else
              case (Xml.attrVal (ch, "Id"), Xml.attrVal (ch, "Type"), Xml.attrVal (ch, "Target")) of
                (SOME id, SOME ty, SOME tgt) =>
                  let
                    val () =
                      if StringSet.member (!seenIds, id) then
                        fail (DuplicateRelationshipId id, SOME relsPartName,
                              "duplicate Relationship Id '" ^ id ^ "' in " ^ relsPartName)
                      else seenIds := StringSet.add (!seenIds, id)
                    val mode =
                      case Xml.attrVal (ch, "TargetMode") of
                        NONE => Internal
                      | SOME "Internal" => Internal
                      | SOME "External" => External
                      | SOME m => fail (CorruptRelationships, SOME relsPartName, "invalid TargetMode '" ^ m ^ "'")
                  in
                    relsRev := {id = id, relType = ty, target = tgt, targetMode = mode} :: !relsRev
                  end
              | _ => fail (CorruptRelationships, SOME relsPartName, "<Relationship> missing Id, Type, or Target"))
          (Xml.childElements root)
    in
      List.rev (!relsRev)
    end

  fun serializeRelationships (rels : relationship list) : Xml.document =
    let
      val r = XmlBuild.ns {prefix = NONE, uri = nsRels}
      val nodes =
        List.map
          (fn {id, relType, target, targetMode} =>
            let
              val baseAttrs = [
                XmlBuild.attr ("Id", id),
                XmlBuild.attr ("Type", relType),
                XmlBuild.attr ("Target", target)
              ]
              val attrs =
                case targetMode of
                  Internal => baseAttrs
                | External => baseAttrs @ [XmlBuild.attr ("TargetMode", "External")]
            in #node r "Relationship" attrs [] end)
          rels
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
        baseUri = NONE, prolog = [], doctype = NONE,
        root = #el r "Relationships" [#decl r] nodes, epilog = []
      }
    end

  fun openZipArchive (opts : read_options, arch : Zip.archive) : package =
    let
      val allEntries = Zip.entries arch
      (* Group Annex C pieces vs regular entries *)
      val singlesRev = ref ([] : (OpcUri.part_name * Zip.entry) list)
      val piecesMap = ref (StringMap.empty : (OpcUri.part_name * (int * bool * Zip.entry) list) StringMap.map)
      val ctEntryRef = ref (NONE : part_backing option)
      val ctPiecesRev = ref ([] : (int * bool * Zip.entry) list)

      val () =
        List.app
          (fn e =>
            if #kind e = ZipFormat.Directory orelse String.isSuffix "/" (#name e) then ()
            else
              case OpcUri.parsePiece (#name e) of
                SOME {part, index, isLast} =>
                  let val k = OpcUri.canonicalKey part
                  in
                    if k = OpcUri.canonicalKey OpcUri.contentTypesPart then
                      ctPiecesRev := (index, isLast, e) :: !ctPiecesRev
                    else
                      let
                        val cur = case StringMap.find (!piecesMap, k) of SOME (_, xs) => xs | NONE => []
                      in
                        piecesMap := StringMap.insert (!piecesMap, k, (part, (index, isLast, e) :: cur))
                      end
                  end
              | NONE =>
                  let
                    val pn =
                      OpcUri.fromZipEntry (#name e)
                      handle OpcUri.InvalidPartName msg => fail (NotAnOpcPackage, SOME (#name e), msg)
                  in
                    if OpcUri.equal (pn, OpcUri.contentTypesPart) then
                      ctEntryRef := SOME (ZipSingle e)
                    else
                      singlesRev := (pn, e) :: !singlesRev
                  end)
          allEntries

      val ctBacking =
        case !ctEntryRef of
          SOME b => b
        | NONE =>
            if null (!ctPiecesRev) then
              fail (MissingContentTypes, NONE, "OPC package is missing /[Content_Types].xml")
            else
              let val sorted = ListSort.sort (fn ((a, _, _), (b, _, _)) => Int.compare (a, b)) (!ctPiecesRev)
              in ZipPieces (List.map #3 sorted) end

      fun readBacking b =
        case b of
          ZipSingle e => (Zip.readEntry (arch, e) handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME (#name e), message))
        | ZipPieces es =>
            Word8Vector.concat (List.map (fn e =>
              Zip.readEntry (arch, e) handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME (#name e), message)) es)
        | MemBytes bv => bv

      val ctBytes = readBacking ctBacking
      val (ctRules, ctDefaults, ctOverrides) = parseContentTypes (opts, ctBytes)

      val pMapRef = ref (StringMap.empty : part_entry StringMap.map)
      val pOrderRev = ref ([] : OpcUri.part_name list)
      fun addPartEntry (pn : OpcUri.part_name, backing : part_backing, isInterleaved : bool) =
        let val k = OpcUri.canonicalKey pn
        in
          if isSome (StringMap.find (!pMapRef, k)) then ()
          else
            (pMapRef := StringMap.insert (!pMapRef, k, {name = pn, backing = backing, isInterleaved = isInterleaved});
             pOrderRev := pn :: !pOrderRev)
        end

      val () = List.app (fn (pn, e) => addPartEntry (pn, ZipSingle e, false)) (List.rev (!singlesRev))
      val () =
        List.app
          (fn (_, (pn, pcs)) =>
            let val sorted = ListSort.sort (fn ((a, _, _), (b, _, _)) => Int.compare (a, b)) pcs
            in addPartEntry (pn, ZipPieces (List.map #3 sorted), true) end)
          (StringMap.listItemsi (!piecesMap))

      val order = List.rev (!pOrderRev)
      val shadows = OpcUri.checkPrefixShadowing order
      val () =
        case shadows of
          (p1, p2) :: _ =>
            fail (PrefixShadowing (OpcUri.toString p1, OpcUri.toString p2), SOME (OpcUri.toString p2),
                  "OPC part '" ^ OpcUri.toString p1 ^ "' shadows '" ^ OpcUri.toString p2 ^ "'")
        | [] => ()
    in
      {
        zipArch = SOME arch,
        closed = ref false,
        opts = opts,
        partMap = !pMapRef,
        partOrder = order,
        ctRules = ctRules,
        ctDefaults = ctDefaults,
        ctOverrides = ctOverrides,
        ctBacking = SOME ctBacking
      }
    end

  fun zipReadOpts (opts : read_options) : Zip.read_options = {
    limits = #zipLimits opts,
    legacyEncoding = Encoding.Cp437,
    utf8Mode = Encoding.Strict,
    codecs = []
  }

  fun openBytesWith (opts : read_options) (data : Word8Vector.vector) : package =
    if OpcCrypto.isEncryptedPackage data then
      fail (EncryptedPackageRequired, NONE, "file is an encrypted [MS-OFFCRYPTO] Office container; use openEncryptedBytes")
    else
      let
        val arch =
          Zip.openBytesWith (zipReadOpts opts) data
          handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, NONE, message)
      in
        openZipArchive (opts, arch)
        handle ex => (Zip.close arch; raise ex)
      end

  fun openBytes data = openBytesWith defaultReadOptions data

  fun openFileWith (opts : read_options) (path : string) : package =
    let
      val ins = BinIO.openIn path handle IO.Io {name, ...} => fail (IoError, SOME path, "cannot open " ^ name)
      val hdr8 = BinIO.inputN (ins, 8) handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      if OpcCfb.isCfb hdr8 then
        fail (EncryptedPackageRequired, SOME path, "file is an OLE2 CFB container (likely encrypted); use openEncryptedFile")
      else
        let
          val arch =
            Zip.openFileWith (zipReadOpts opts) path
            handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME path, message)
        in
          openZipArchive (opts, arch)
          handle ex => (Zip.close arch; raise ex)
        end
    end

  fun openFile path = openFileWith defaultReadOptions path

  fun openEncryptedBytes (opts : read_options) {data, password} : package =
    let
      val plainZip =
        OpcCrypto.decryptBytes (#decryptOptions opts) {container = data, password = password}
        handle OpcCrypto.CryptoError {kind, message} => fail (CryptoError kind, NONE, message)
    in
      openBytesWith opts plainZip
    end

  fun openEncryptedFile (opts : read_options) {path, password} : package =
    let
      val plainZip =
        OpcCrypto.decryptFile (#decryptOptions opts) {path = path, password = password}
        handle OpcCrypto.CryptoError {kind, message} => fail (CryptoError kind, SOME path, message)
    in
      openBytesWith opts plainZip
    end

  fun close (pkg : package) =
    if !(#closed pkg) then ()
    else
      (#closed pkg := true;
       case #zipArch pkg of SOME a => Zip.close a | NONE => ())

  fun withPackage path f =
    let
      val pkg = openFile path
      val res = f pkg handle ex => (close pkg; raise ex)
      val () = close pkg
    in res end

  fun resolveCt (defs : string StringMap.map, ovs : string StringMap.map, pn : OpcUri.part_name) : string option =
    case StringMap.find (ovs, OpcUri.canonicalKey pn) of
      SOME ct => SOME ct
    | NONE =>
        (case OpcUri.extension pn of
           SOME ext => StringMap.find (defs, ext)
         | NONE => NONE)

  fun contentTypeOf (pkg : package, pn : OpcUri.part_name) : string option =
    resolveCt (#ctDefaults pkg, #ctOverrides pkg, pn)

  fun contentTypes (pkg : package) = #ctRules pkg

  fun hasPart (pkg : package, pn : OpcUri.part_name) =
    isSome (StringMap.find (#partMap pkg, OpcUri.canonicalKey pn))

  fun parts (pkg : package) : part_info list =
    List.mapPartial
      (fn pn =>
        case StringMap.find (#partMap pkg, OpcUri.canonicalKey pn) of
          NONE => NONE
        | SOME pe =>
            let
              val ct = Option.getOpt (contentTypeOf (pkg, pn), "application/octet-stream")
              val (cSz, uSz) =
                case #backing pe of
                  ZipSingle e => (SOME (#compressedSize e), SOME (#uncompressedSize e))
                | ZipPieces es =>
                    (SOME (List.foldl (fn (e, a) => IntInf.+ (a, #compressedSize e)) (IntInf.fromInt 0) es),
                     SOME (List.foldl (fn (e, a) => IntInf.+ (a, #uncompressedSize e)) (IntInf.fromInt 0) es))
                | MemBytes bv => (NONE, SOME (IntInf.fromInt (Word8Vector.length bv)))
            in
              SOME {name = #name pe, contentType = ct, compressedSize = cSz, uncompressedSize = uSz, isInterleaved = #isInterleaved pe}
            end)
      (#partOrder pkg)

  fun readPartBytes (pkg : package, pn : OpcUri.part_name) : Word8Vector.vector =
    case StringMap.find (#partMap pkg, OpcUri.canonicalKey pn) of
      NONE => fail (PartNotFound (OpcUri.toString pn), SOME (OpcUri.toString pn), "OPC part not found: " ^ OpcUri.toString pn)
    | SOME pe =>
        (case (#backing pe, #zipArch pkg) of
           (MemBytes bv, _) => bv
         | (ZipSingle e, SOME arch) =>
             (Zip.readEntry (arch, e) handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME (OpcUri.toString pn), message))
         | (ZipPieces es, SOME arch) =>
             Word8Vector.concat (List.map (fn e =>
               Zip.readEntry (arch, e) handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME (OpcUri.toString pn), message)) es)
         | _ => fail (IoError, SOME (OpcUri.toString pn), "missing backing archive"))

  fun streamPart (pkg : package, pn : OpcUri.part_name, emit : Word8VectorSlice.slice -> unit) : unit =
    case StringMap.find (#partMap pkg, OpcUri.canonicalKey pn) of
      NONE => fail (PartNotFound (OpcUri.toString pn), SOME (OpcUri.toString pn), "OPC part not found: " ^ OpcUri.toString pn)
    | SOME pe =>
        (case (#backing pe, #zipArch pkg) of
           (MemBytes bv, _) => if Word8Vector.length bv > 0 then emit (Word8VectorSlice.full bv) else ()
         | (ZipSingle e, SOME arch) =>
             (Zip.streamEntry (arch, e, emit) handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME (OpcUri.toString pn), message))
         | (ZipPieces es, SOME arch) =>
             List.app (fn e =>
               Zip.streamEntry (arch, e, emit) handle Zip.ZipError {kind, message, ...} => fail (ZipError kind, SOME (OpcUri.toString pn), message)) es
         | _ => fail (IoError, SOME (OpcUri.toString pn), "missing backing archive"))

  fun readPartXml (pkg : package, pn : OpcUri.part_name) : Xml.document =
    parseXmlStrict (#opts pkg, OpcUri.toString pn, readPartBytes (pkg, pn))

  fun readPartXmlMce (cfg : OpcMce.config) (pkg : package, pn : OpcUri.part_name) : Xml.document =
    OpcMce.preprocessDocument cfg (readPartXml (pkg, pn))
    handle OpcMce.MceError {kind, message} => fail (MceError kind, SOME (OpcUri.toString pn), message)

  fun streamPartXml (pkg : package, pn : OpcUri.part_name) : XmlStream.reader =
    let
      val bytes = readPartBytes (pkg, pn)
    in
      XmlStream.fromBytes (#xmlConfig (#opts pkg)) bytes
    end

  fun packageRelationships (pkg : package) : relationship list =
    if hasPart (pkg, OpcUri.packageRelsPart) then
      parseRelationships (#opts pkg, OpcUri.toString OpcUri.packageRelsPart, readPartBytes (pkg, OpcUri.packageRelsPart))
    else []

  fun partRelationships (pkg : package, pn : OpcUri.part_name) : relationship list =
    let val rp = OpcUri.relsPartFor pn
    in
      if hasPart (pkg, rp) then
        parseRelationships (#opts pkg, OpcUri.toString rp, readPartBytes (pkg, rp))
      else []
    end

  fun findRelById (rels : relationship list, id : string) : relationship option =
    List.find (fn r => #id r = id) rels

  fun findRelsByType (rels : relationship list, relType : string) : relationship list =
    List.filter (fn r => #relType r = relType) rels

  fun resolveRelTarget (_ : package, src : OpcUri.part_name option, rel : relationship) : OpcUri.part_name option =
    case #targetMode rel of
      External => NONE
    | Internal =>
        SOME (OpcUri.resolveTarget {sourcePart = src, target = #target rel})
        handle OpcUri.InvalidPartName _ => NONE

  fun coreProperties (pkg : package) : OpcProps.core_properties option =
    case findRelsByType (packageRelationships pkg, relCore) of
      r :: _ =>
        (case resolveRelTarget (pkg, NONE, r) of
           SOME pn => if hasPart (pkg, pn) then SOME (OpcProps.parseCore (readPartXml (pkg, pn))) else NONE
         | NONE => NONE)
    | [] => NONE

  fun appProperties (pkg : package) : OpcProps.app_properties option =
    let
      val rels = packageRelationships pkg
      val hit =
        case findRelsByType (rels, relAppTrans) of
          r :: _ => SOME r
        | [] => (case findRelsByType (rels, relAppStrict) of r :: _ => SOME r | [] => NONE)
    in
      case hit of
        SOME r =>
          (case resolveRelTarget (pkg, NONE, r) of
             SOME pn => if hasPart (pkg, pn) then SOME (OpcProps.parseApp (readPartXml (pkg, pn))) else NONE
           | NONE => NONE)
      | NONE => NONE
    end

  fun customProperties (pkg : package) : OpcProps.custom_property list =
    let
      val rels = packageRelationships pkg
      val hit =
        case findRelsByType (rels, relCustomTrans) of
          r :: _ => SOME r
        | [] => (case findRelsByType (rels, relCustomStrict) of r :: _ => SOME r | [] => NONE)
    in
      case hit of
        SOME r =>
          (case resolveRelTarget (pkg, NONE, r) of
             SOME pn => if hasPart (pkg, pn) then OpcProps.parseCustom (readPartXml (pkg, pn)) else []
           | NONE => [])
      | NONE => []
    end

  (* ---- Flat OPC (pkg:package) bidirectional conversion ---- *)

  fun fromFlatOpc (doc : Xml.document) : package =
    let
      val root = #root doc
      val () =
        if #localName (#name root) <> "package" then
          fail (NotAnOpcPackage, NONE, "Flat OPC root element must be <pkg:package>")
        else ()
      val pMapRef = ref (StringMap.empty : part_entry StringMap.map)
      val pOrderRev = ref ([] : OpcUri.part_name list)
      val rulesRev = ref ([] : content_type_rule list)
      val ovsRef = ref (StringMap.empty : string StringMap.map)
      val () =
        List.app
          (fn ch =>
            if #localName (#name ch) <> "part" then ()
            else
              let
                val nameStr =
                  case Xml.attrValQ (ch, {uri = SOME nsFlatPkg, localName = "name"}) of
                    SOME s => s
                  | NONE => Option.getOpt (Xml.attrVal (ch, "name"), "")
                val ctStr =
                  case Xml.attrValQ (ch, {uri = SOME nsFlatPkg, localName = "contentType"}) of
                    SOME s => s
                  | NONE => Option.getOpt (Xml.attrVal (ch, "contentType"), "application/octet-stream")
                val pn = OpcUri.parse nameStr handle OpcUri.InvalidPartName m => fail (NotAnOpcPackage, SOME nameStr, m)
                val dataBytes =
                  case Xml.findChild (ch, {uri = SOME nsFlatPkg, localName = "xmlData"}) of
                    SOME xd =>
                      (case Xml.childElements xd of
                         el :: _ =>
                           let val xdoc : Xml.document = {
                             version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
                             baseUri = NONE, prolog = [], doctype = NONE, root = el, epilog = []
                           }
                           in Byte.stringToBytes (Xml.write defaultXmlWriteCfg xdoc) end
                       | [] => Word8Vector.fromList [])
                  | NONE =>
                      (case Xml.findChild (ch, {uri = SOME nsFlatPkg, localName = "binaryData"}) of
                         SOME bd =>
                           let val cleaned = String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode (Xml.textContent bd)))
                           in Option.getOpt (Base64.decode cleaned, Word8Vector.fromList []) end
                       | NONE => Word8Vector.fromList [])
                val k = OpcUri.canonicalKey pn
              in
                pMapRef := StringMap.insert (!pMapRef, k, {name = pn, backing = MemBytes dataBytes, isInterleaved = false});
                pOrderRev := pn :: !pOrderRev;
                ovsRef := StringMap.insert (!ovsRef, k, ctStr);
                rulesRev := CtOverride {partName = pn, contentType = ctStr} :: !rulesRev
              end)
          (Xml.childElements root)
    in
      {
        zipArch = NONE,
        closed = ref false,
        opts = defaultReadOptions,
        partMap = !pMapRef,
        partOrder = List.rev (!pOrderRev),
        ctRules = List.rev (!rulesRev),
        ctDefaults = StringMap.empty,
        ctOverrides = !ovsRef,
        ctBacking = NONE
      }
    end

  fun isXmlContentType (ct : string) : bool =
    let val low = Ascii.toLower ct
    in String.isSuffix "+xml" low orelse low = "application/xml" orelse low = "text/xml" end

  fun toFlatOpc (pkg : package) : Xml.document =
    let
      val flat = XmlBuild.ns {prefix = SOME "pkg", uri = nsFlatPkg}
      val partNodes =
        List.map
          (fn pinfo =>
            let
              val pn = #name pinfo
              val ct = #contentType pinfo
              val raw = readPartBytes (pkg, pn)
              val bodyNode =
                if isXmlContentType ct then
                  (let val doc = Xml.parseBytes XmlConfig.default raw
                   in #node flat "xmlData" [] [Xml.Element (#root doc)] end
                   handle XmlPos.XmlError _ => #node flat "binaryData" [] [XmlBuild.txt (Base64.encode raw)])
                else #node flat "binaryData" [] [XmlBuild.txt (Base64.encode raw)]
            in
              #node flat "part" [
                #attr flat ("name", OpcUri.toString pn),
                #attr flat ("contentType", ct)
              ] [bodyNode]
            end)
          (parts pkg)
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
        baseUri = NONE, prolog = [], doctype = NONE,
        root = #el flat "package" [#decl flat] partNodes, epilog = []
      }
    end

  (* ---- Signatures & Validation ---- *)

  fun verifySignatures (pkg : package) : OpcSig.verify_report list =
    let
      val originRels = findRelsByType (packageRelationships pkg, relSigOrigin)
      fun readOpt pn = if hasPart (pkg, pn) then SOME (readPartBytes (pkg, pn)) else NONE
      fun checkOrigin r =
        case resolveRelTarget (pkg, NONE, r) of
          NONE => []
        | SOME origPn =>
            let val sigRels = findRelsByType (partRelationships (pkg, origPn), relSigXml)
            in
              List.mapPartial
                (fn sr =>
                  case resolveRelTarget (pkg, SOME origPn, sr) of
                    NONE => NONE
                  | SOME sigPn =>
                      if hasPart (pkg, sigPn) then
                        let val sigDoc = readPartXml (pkg, sigPn)
                        in SOME (OpcSig.verifySignatureDoc {partName = sigPn, sigDoc = sigDoc, readPart = readOpt}) end
                      else NONE)
                sigRels
            end
    in
      List.concat (List.map checkOrigin originRels)
    end

  fun toPretty (pkg : package) : unit Pretty.doc =
    let
      val ps = parts pkg
      val hdr = Pretty.text ("OPC Package (" ^ Int.toString (length ps) ^ " parts)")
      val rows =
        List.map
          (fn p =>
            let
              val szStr = case #uncompressedSize p of SOME s => IntInf.toString s ^ " B" | NONE => "?"
              val pieceTag = if #isInterleaved p then " [interleaved]" else ""
            in
              Pretty.text ("  " ^ OpcUri.toString (#name p) ^ "  [" ^ #contentType p ^ "]  " ^ szStr ^ pieceTag)
            end)
          ps
    in
      let
        fun vcat [] = Pretty.empty
          | vcat [d] = d
          | vcat (d :: ds) = Pretty.concat [d, Pretty.hardline, vcat ds]
      in vcat (hdr :: rows) end
    end

  datatype issue_severity = SeverityError | SeverityWarning

  type validation_issue = {
    severity : issue_severity,
    part : OpcUri.part_name option,
    code : string,
    message : string
  }

  fun validate (pkg : package) : validation_issue list =
    let
      val issuesRev = ref ([] : validation_issue list)
      fun addErr (pOpt, code, msg) =
        issuesRev := {severity = SeverityError, part = pOpt, code = code, message = msg} :: !issuesRev
      fun addWarn (pOpt, code, msg) =
        issuesRev := {severity = SeverityWarning, part = pOpt, code = code, message = msg} :: !issuesRev

      (* 1. Underlying ZIP ISO/IEC 21320-1 checks *)
      val () =
        case #zipArch pkg of
          NONE => ()
        | SOME arch =>
            let val rep = Zip.validate arch
            in
              List.app (fn iss =>
                if #severity iss = Zip.SeverityError then
                  addErr (NONE, "OPC-ZIP", #message iss)
                else addWarn (NONE, "OPC-ZIP-WARN", #message iss)) (#issues rep)
            end

      (* 2. Every part must have a Content Type *)
      val allParts = parts pkg
      val () =
        List.app
          (fn p =>
            case contentTypeOf (pkg, #name p) of
              NONE => addErr (SOME (#name p), "OPC-NO-CT", "no ContentType rule matches part " ^ OpcUri.toString (#name p))
            | SOME ct =>
                if not (CharVector.exists (fn c => c = #"/") ct) then
                  addErr (SOME (#name p), "OPC-BAD-CT", "invalid RFC 2616 media type '" ^ ct ^ "'")
                else ())
          allParts

      (* 3. Prefix shadowing check *)
      val () =
        List.app
          (fn (p1, p2) =>
            addErr (SOME p2, "OPC-SHADOW", "part " ^ OpcUri.toString p1 ^ " prefix-shadows " ^ OpcUri.toString p2))
          (OpcUri.checkPrefixShadowing (List.map #name allParts))

      (* 4. Validate package & part relationships + dangling internal targets *)
      fun checkRels (srcOpt : OpcUri.part_name option, relsPn : OpcUri.part_name) =
        let
          val rels = parseRelationships (#opts pkg, OpcUri.toString relsPn, readPartBytes (pkg, relsPn))
        in
          List.app
            (fn rel =>
              case #targetMode rel of
                External => ()
              | Internal =>
                  let
                    val tgtPn =
                      OpcUri.resolveTarget {sourcePart = srcOpt, target = #target rel}
                  in
                    if not (hasPart (pkg, tgtPn)) then
                      addErr (SOME relsPn, "OPC-DANGLING-REL",
                              "relationship '" ^ #id rel ^ "' points to missing part " ^ OpcUri.toString tgtPn)
                    else ()
                  end
                  handle OpcUri.InvalidPartName msg =>
                    addErr (SOME relsPn, "OPC-BAD-REL-TARGET", "invalid relationship target '" ^ #target rel ^ "': " ^ msg))
            rels
        end
        handle OpcError {message, ...} => addErr (SOME relsPn, "OPC-BAD-RELS", message)

      val () =
        if hasPart (pkg, OpcUri.packageRelsPart) then checkRels (NONE, OpcUri.packageRelsPart) else ()
      val () =
        List.app
          (fn p =>
            if OpcUri.isRelsPart (#name p) then ()
            else
              let val rp = OpcUri.relsPartFor (#name p)
              in if hasPart (pkg, rp) then checkRels (SOME (#name p), rp) else () end)
          allParts

      (* 5. Verify any digital signatures *)
      val () =
        List.app
          (fn {info, status} =>
            case status of
              OpcSig.Valid => ()
            | OpcSig.DigestMismatch {reference} =>
                addErr (SOME (#partName info), "OPC-SIG-DIGEST", "signature digest mismatch on " ^ reference)
            | OpcSig.SignatureInvalid m =>
                addErr (SOME (#partName info), "OPC-SIG-INVALID", m)
            | OpcSig.UnsupportedAlgorithm a =>
                addWarn (SOME (#partName info), "OPC-SIG-ALG", "unsupported signature algorithm: " ^ a)
            | OpcSig.MalformedSignature m =>
                addErr (SOME (#partName info), "OPC-SIG-MALFORMED", m))
          (verifySignatures pkg)
    in
      List.rev (!issuesRev)
    end

  (* ---- Transactional Lossless Surgical Editor ---- *)

  datatype part_edit =
      EditBytes of {name : OpcUri.part_name, contentType : string, data : Word8Vector.vector}
    | EditXml of {name : OpcUri.part_name, contentType : string, doc : Xml.document}
    | EditRemove

  type pending_sig = {
    algorithm : OpcSig.sig_alg,
    privateKey : OpcSig.private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option
  }

  type editor = {
    basePkg : package option,
    ownsPkg : bool,
    closed : bool ref,
    defaults : string StringMap.map ref,
    overrides : (OpcUri.part_name * string) StringMap.map ref,
    partEdits : part_edit StringMap.map ref,
    newOrder : OpcUri.part_name list ref,
    relsEdits : relationship list StringMap.map ref,   (* keyed by canonicalKey of relsPart *)
    pendingSig : pending_sig option ref,
    dirty : bool ref
  }

  fun initEditor (pkgOpt : package option, owns : bool) : editor =
    let
      val defsRef = ref (StringMap.fromList [("rels", ctRels), ("xml", "application/xml")])
      val ovsRef = ref (StringMap.empty : (OpcUri.part_name * string) StringMap.map)
      val () =
        case pkgOpt of
          NONE => ()
        | SOME pkg =>
            (defsRef := #ctDefaults pkg;
             List.app
               (fn CtOverride {partName, contentType} =>
                     ovsRef := StringMap.insert (!ovsRef, OpcUri.canonicalKey partName, (partName, contentType))
                 | CtDefault _ => ())
               (#ctRules pkg))
    in
      {
        basePkg = pkgOpt,
        ownsPkg = owns,
        closed = ref false,
        defaults = defsRef,
        overrides = ovsRef,
        partEdits = ref StringMap.empty,
        newOrder = ref [],
        relsEdits = ref StringMap.empty,
        pendingSig = ref NONE,
        dirty = ref false
      }
    end

  fun emptyEditor () = initEditor (NONE, false)
  fun editPackage pkg = initEditor (SOME pkg, false)
  fun editBytes data = initEditor (SOME (openBytes data), true)
  fun editFile path = initEditor (SOME (openFile path), true)

  fun closeEditor (ed : editor) =
    if !(#closed ed) then ()
    else
      (#closed ed := true;
       if #ownsPkg ed then (case #basePkg ed of SOME p => close p | NONE => ()) else ())

  fun setDefaultContentType (ed : editor) {extension, contentType} =
    (#defaults ed := StringMap.insert (!(#defaults ed), Ascii.toLower extension, contentType);
     #dirty ed := true)

  fun reconcileContentType (ed : editor, pn : OpcUri.part_name, ct : string) =
    let
      val k = OpcUri.canonicalKey pn
      val matchesDefault =
        case OpcUri.extension pn of
          SOME ext => StringMap.find (!(#defaults ed), ext) = SOME ct
        | NONE => false
    in
      if matchesDefault then
        #overrides ed := StringMap.remove (!(#overrides ed), k)
      else
        #overrides ed := StringMap.insert (!(#overrides ed), k, (pn, ct))
    end

  fun setPartBytes (ed : editor) {name, contentType, data} =
    let
      val k = OpcUri.canonicalKey name
      val existed =
        isSome (StringMap.find (!(#partEdits ed), k))
        orelse (case #basePkg ed of SOME p => hasPart (p, name) | NONE => false)
    in
      if not existed then #newOrder ed := name :: !(#newOrder ed) else ();
      #partEdits ed := StringMap.insert (!(#partEdits ed), k, EditBytes {name = name, contentType = contentType, data = data});
      reconcileContentType (ed, name, contentType);
      #dirty ed := true
    end

  fun setPartXml (ed : editor) {name, contentType, doc} =
    let
      val k = OpcUri.canonicalKey name
      val existed =
        isSome (StringMap.find (!(#partEdits ed), k))
        orelse (case #basePkg ed of SOME p => hasPart (p, name) | NONE => false)
    in
      if not existed then #newOrder ed := name :: !(#newOrder ed) else ();
      #partEdits ed := StringMap.insert (!(#partEdits ed), k, EditXml {name = name, contentType = contentType, doc = doc});
      reconcileContentType (ed, name, contentType);
      #dirty ed := true
    end

  fun removePart (ed : editor) (pn : OpcUri.part_name) : bool =
    let
      val k = OpcUri.canonicalKey pn
      val existed =
        (case StringMap.find (!(#partEdits ed), k) of
           SOME EditRemove => false
         | SOME _ => true
         | NONE => (case #basePkg ed of SOME p => hasPart (p, pn) | NONE => false))
    in
      if existed then
        (#partEdits ed := StringMap.insert (!(#partEdits ed), k, EditRemove);
         #overrides ed := StringMap.remove (!(#overrides ed), k);
         (* Also remove associated .rels part if not already a .rels part *)
         (if not (OpcUri.isRelsPart pn) then
            let val rp = OpcUri.relsPartFor pn
                val rk = OpcUri.canonicalKey rp
            in
              #partEdits ed := StringMap.insert (!(#partEdits ed), rk, EditRemove);
              #relsEdits ed := StringMap.remove (!(#relsEdits ed), rk)
            end
          else ());
         #dirty ed := true;
         true)
      else false
    end

  fun currentRels (ed : editor, relsPn : OpcUri.part_name) : relationship list =
    let val rk = OpcUri.canonicalKey relsPn
    in
      case StringMap.find (!(#relsEdits ed), rk) of
        SOME rs => rs
      | NONE =>
          (case #basePkg ed of
             NONE => []
           | SOME pkg =>
               if hasPart (pkg, relsPn) then
                 parseRelationships (#opts pkg, OpcUri.toString relsPn, readPartBytes (pkg, relsPn))
               else [])
    end

  fun nextRelId (rels : relationship list) : string =
    let
      val used = List.foldl (fn (r, s) => StringSet.add (s, #id r)) StringSet.empty rels
      fun find n =
        let val cand = "rId" ^ Int.toString n
        in if StringSet.member (used, cand) then find (n + 1) else cand end
    in find 1 end

  fun putRels (ed : editor, relsPn : OpcUri.part_name, rels : relationship list) =
    let val rk = OpcUri.canonicalKey relsPn
    in
      #relsEdits ed := StringMap.insert (!(#relsEdits ed), rk, rels);
      #dirty ed := true
    end

  fun addPackageRel (ed : editor) {relType, target, targetMode} : string =
    let
      val cur = currentRels (ed, OpcUri.packageRelsPart)
      val id = nextRelId cur
      val () = putRels (ed, OpcUri.packageRelsPart, cur @ [{id = id, relType = relType, target = target, targetMode = targetMode}])
    in id end

  fun addPartRel (ed : editor) (src : OpcUri.part_name, {relType, target, targetMode}) : string =
    let
      val rp = OpcUri.relsPartFor src
      val cur = currentRels (ed, rp)
      val id = nextRelId cur
      val () = putRels (ed, rp, cur @ [{id = id, relType = relType, target = target, targetMode = targetMode}])
    in id end

  fun upsertRel (rels : relationship list, rel : relationship) : relationship list =
    let
      fun go ([], replaced) = if replaced then [] else [rel]
        | go (r :: rest, replaced) =
            if #id r = #id rel then
              if replaced then go (rest, true) else rel :: go (rest, true)
            else r :: go (rest, replaced)
    in go (rels, false) end

  fun setPackageRel (ed : editor) (rel : relationship) =
    putRels (ed, OpcUri.packageRelsPart, upsertRel (currentRels (ed, OpcUri.packageRelsPart), rel))

  fun setPartRel (ed : editor) (src : OpcUri.part_name, rel : relationship) =
    let val rp = OpcUri.relsPartFor src
    in putRels (ed, rp, upsertRel (currentRels (ed, rp), rel)) end

  fun removePackageRel (ed : editor) (id : string) : bool =
    let
      val cur = currentRels (ed, OpcUri.packageRelsPart)
      val next = List.filter (fn r => #id r <> id) cur
    in
      if length next <> length cur then (putRels (ed, OpcUri.packageRelsPart, next); true)
      else false
    end

  fun removePartRel (ed : editor) (src : OpcUri.part_name, id : string) : bool =
    let
      val rp = OpcUri.relsPartFor src
      val cur = currentRels (ed, rp)
      val next = List.filter (fn r => #id r <> id) cur
    in
      if length next <> length cur then (putRels (ed, rp, next); true)
      else false
    end

  fun ensurePackageRel (ed : editor, relType : string, target : string) =
    let val cur = currentRels (ed, OpcUri.packageRelsPart)
    in
      if List.exists (fn r => #relType r = relType) cur then ()
      else ignore (addPackageRel ed {relType = relType, target = target, targetMode = Internal})
    end

  fun setCoreProperties (ed : editor) (props : OpcProps.core_properties) =
    (setPartXml ed {name = OpcUri.parse "/docProps/core.xml", contentType = ctCore, doc = OpcProps.writeCore props};
     ensurePackageRel (ed, relCore, "docProps/core.xml"))

  fun setAppProperties (ed : editor) (props : OpcProps.app_properties) =
    (setPartXml ed {name = OpcUri.parse "/docProps/app.xml", contentType = ctApp, doc = OpcProps.writeApp props};
     ensurePackageRel (ed, relAppTrans, "docProps/app.xml"))

  fun setCustomProperties (ed : editor) (props : OpcProps.custom_property list) =
    (setPartXml ed {name = OpcUri.parse "/docProps/custom.xml", contentType = ctCustom, doc = OpcProps.writeCustom props};
     ensurePackageRel (ed, relCustomTrans, "docProps/custom.xml"))

  fun signEditor (ed : editor) spec =
    (#pendingSig ed := SOME spec; #dirty ed := true)

  (* ---- Commit via ZipEditor (untouched entries copied raw!) or ZipStream (interleaved) ---- *)

  fun buildFinalContentTypes (ed : editor) : content_type_rule list =
    let
      val defs =
        List.map (fn (ext, ct) => CtDefault {extension = ext, contentType = ct})
          (StringMap.listItemsi (!(#defaults ed)))
      val ovs =
        List.map (fn (_, (pn, ct)) => CtOverride {partName = pn, contentType = ct})
          (StringMap.listItemsi (!(#overrides ed)))
    in
      defs @ ovs
    end

  fun writeZipFromEditor (wopts : write_options, ed : editor, commitFn : ZipEditor.editor -> 'a) : 'a =
    let
      val xmlCfg = #xmlWriteConfig wopts
      fun encodeXml doc = Byte.stringToBytes (Xml.write xmlCfg doc)

      (* Materialize any edited .rels parts into partEdits snapshot (without mutating ed permanently if committed twice) *)
      val extraPartsRev = ref ([] : (OpcUri.part_name * string * Word8Vector.vector) list)
      val removedKeys = ref StringSet.empty

      (* Strip stale digital signatures if package was edited and caller didn't supply a new signature *)
      val () =
        case (#basePkg ed, !(#dirty ed), !(#pendingSig ed), #stripSignaturesOnEdit wopts) of
          (SOME pkg, true, NONE, true) =>
            let
              val origRels = findRelsByType (packageRelationships pkg, relSigOrigin)
            in
              List.app (fn r =>
                (ignore (removePackageRel ed (#id r));
                 case resolveRelTarget (pkg, NONE, r) of
                   NONE => ()
                 | SOME origPn =>
                     (removedKeys := StringSet.add (!removedKeys, OpcUri.canonicalKey origPn);
                      removedKeys := StringSet.add (!removedKeys, OpcUri.canonicalKey (OpcUri.relsPartFor origPn));
                      List.app (fn sr =>
                        case resolveRelTarget (pkg, SOME origPn, sr) of
                          SOME spn => removedKeys := StringSet.add (!removedKeys, OpcUri.canonicalKey spn)
                        | NONE => ()) (partRelationships (pkg, origPn))))) origRels
            end
        | _ => ()

      (* Apply relsEdits *)
      val relsEditsList = StringMap.listItemsi (!(#relsEdits ed))
      val () =
        List.app
          (fn (rk, rels) =>
            if null rels then
              removedKeys := StringSet.add (!removedKeys, rk)
            else
              let
                val rp = OpcUri.parse rk
                val () = setDefaultContentType ed {extension = "rels", contentType = ctRels}
              in
                extraPartsRev := (rp, ctRels, encodeXml (serializeRelationships rels)) :: !extraPartsRev
              end)
          relsEditsList

      (* If pendingSig is set, compute complete part & rels inventory and generate _xmlsignatures/origin.sigs + sig1.xml *)
      val () =
        case !(#pendingSig ed) of
          NONE => ()
        | SOME {algorithm, privateKey, certificateDer, signingTime} =>
            let
              val partsToSignRev = ref ([] : (OpcUri.part_name * string * Word8Vector.vector) list)
              val relsToSignRev = ref ([] : (OpcUri.part_name * Xml.document * string list) list)
              val seenK = ref StringSet.empty
              val defsNow = !(#defaults ed)
              val ovsNow = StringMap.map #2 (!(#overrides ed))

              fun collectPart (pn : OpcUri.part_name, bytes : Word8Vector.vector) =
                let val k = OpcUri.canonicalKey pn
                in
                  if StringSet.member (!seenK, k) orelse StringSet.member (!removedKeys, k) then ()
                  else
                    (seenK := StringSet.add (!seenK, k);
                     if OpcUri.isRelsPart pn then
                       let
                         val rdoc = Xml.parseBytes XmlConfig.default bytes
                         val ids = List.mapPartial (fn ch => Xml.attrVal (ch, "Id")) (Xml.childElements (#root rdoc))
                       in relsToSignRev := (pn, rdoc, ids) :: !relsToSignRev end
                     else
                       let val ct = Option.getOpt (resolveCt (defsNow, ovsNow, pn), "application/octet-stream")
                       in partsToSignRev := (pn, ct, bytes) :: !partsToSignRev end)
                end

              val () = List.app (fn (pn, _, bv) => collectPart (pn, bv)) (!extraPartsRev)
              val () =
                List.app (fn (k, pe) =>
                  case pe of
                    EditRemove => removedKeys := StringSet.add (!removedKeys, k)
                  | EditBytes {name, data, ...} => collectPart (name, data)
                  | EditXml {name, doc, ...} => collectPart (name, encodeXml doc))
                  (StringMap.listItemsi (!(#partEdits ed)))
              val () =
                case #basePkg ed of
                  NONE => ()
                | SOME pkg =>
                    List.app (fn pinfo =>
                      let val k = OpcUri.canonicalKey (#name pinfo)
                      in
                        if StringSet.member (!seenK, k) orelse StringSet.member (!removedKeys, k) then ()
                        else collectPart (#name pinfo, readPartBytes (pkg, #name pinfo))
                      end) (parts pkg)

              val sigDoc = OpcSig.createSignatureDoc {
                algorithm = algorithm, privateKey = privateKey,
                certificateDer = certificateDer, signingTime = signingTime,
                parts = List.rev (!partsToSignRev),
                relsToSign = List.rev (!relsToSignRev)
              }
              val originPn = OpcUri.parse "/_xmlsignatures/origin.sigs"
              val sigPn = OpcUri.parse "/_xmlsignatures/sig1.xml"
              val originRelsPn = OpcUri.relsPartFor originPn
              val originRels = [{id = "rId1", relType = relSigXml, target = "sig1.xml", targetMode = Internal}]
              val () = setDefaultContentType ed {extension = "sigs", contentType = ctSigOrigin}
              val () = setPartBytes ed {name = originPn, contentType = ctSigOrigin, data = Word8Vector.fromList []}
              val () = setPartXml ed {name = sigPn, contentType = ctSigXml, doc = sigDoc}
              val () = extraPartsRev := (originRelsPn, ctRels, encodeXml (serializeRelationships originRels)) :: !extraPartsRev
              val () = ensurePackageRel (ed, relSigOrigin, "_xmlsignatures/origin.sigs")
              (* Re-encode package rels so it includes the new origin relationship *)
              val pkgRels = currentRels (ed, OpcUri.packageRelsPart)
              val () = extraPartsRev := (OpcUri.packageRelsPart, ctRels, encodeXml (serializeRelationships pkgRels)) :: !extraPartsRev
            in () end

      (* Build ZipEditor over existing archive (zero-recompression raw copy of untouched entries!) *)
      val zed =
        case #basePkg ed of
          SOME pkg =>
            (case #zipArch pkg of
               SOME arch => ZipEditor.openArchive arch
             | NONE =>
                 (* Flat OPC / in-memory package: seed fresh ZipEditor with untouched parts *)
                 let
                   val z0 = ZipEditor.openBytes (Zip.createBytes (#zipOptions wopts) [])
                   val () =
                     List.app
                       (fn pinfo =>
                         let val k = OpcUri.canonicalKey (#name pinfo)
                         in
                           if isSome (StringMap.find (!(#partEdits ed), k)) orelse StringSet.member (!removedKeys, k) then ()
                           else ZipEditor.addBytes z0 (Zip.makeEntryHeader (OpcUri.toZipEntry (#name pinfo)), readPartBytes (pkg, #name pinfo))
                         end)
                       (parts pkg)
                 in z0 end)
        | NONE => ZipEditor.openBytes (Zip.createBytes (#zipOptions wopts) [])

      (* Map of existing exact ZIP entry names by canonicalKey so case-preserving replacement works cleanly *)
      val existingNames : string list StringMap.map =
        case #basePkg ed of
          SOME pkg =>
            (case #zipArch pkg of
               SOME arch =>
                 List.foldl
                   (fn (e, m) =>
                     let
                       val keyOpt =
                         case OpcUri.parsePiece (#name e) of
                           SOME {part, ...} => SOME (OpcUri.canonicalKey part)
                         | NONE => (SOME (OpcUri.canonicalKey (OpcUri.fromZipEntry (#name e))) handle _ => NONE)
                     in
                       case keyOpt of
                         NONE => m
                       | SOME k =>
                           let val prev = case StringMap.find (m, k) of SOME xs => xs | NONE => []
                           in StringMap.insert (m, k, #name e :: prev) end
                     end)
                   StringMap.empty (Zip.entries arch)
             | NONE => StringMap.empty)
        | NONE => StringMap.empty

      fun removeExistingForKey (k : string) =
        case StringMap.find (existingNames, k) of
          NONE => ()
        | SOME names => List.app (fn nm => ignore (ZipEditor.remove zed nm)) names

      fun putEntry (pn : OpcUri.part_name, bytes : Word8Vector.vector) =
        let
          val k = OpcUri.canonicalKey pn
          val () = removeExistingForKey k
        in
          case #interleaveChunkBytes wopts of
            NONE => ZipEditor.addBytes zed (Zip.makeEntryHeader (OpcUri.toZipEntry pn), bytes)
          | SOME chunkSz =>
              let
                val sz = Int.max (1, chunkSz)
                val n = Word8Vector.length bytes
              in
                if n <= sz then
                  ZipEditor.addBytes zed (Zip.makeEntryHeader (OpcUri.toZipEntry pn), bytes)
                else
                  let
                    fun emitPiece (idx, off) =
                      let
                        val take = Int.min (sz, n - off)
                        val isLast = off + take >= n
                        val pieceName = OpcUri.formatPiece {part = pn, index = idx, isLast = isLast}
                        val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, off, SOME take))
                      in
                        ZipEditor.addBytes zed (Zip.makeEntryHeader pieceName, chunk);
                        if isLast then () else emitPiece (idx + 1, off + take)
                      end
                  in emitPiece (0, 0) end
              end
        end

      (* Apply removals *)
      val () = List.app removeExistingForKey (StringSet.toList (!removedKeys))

      (* Apply partEdits *)
      val () =
        List.app
          (fn (k, pe) =>
            case pe of
              EditRemove => removeExistingForKey k
            | EditBytes {name, data, ...} => putEntry (name, data)
            | EditXml {name, doc, ...} => putEntry (name, encodeXml doc))
          (StringMap.listItemsi (!(#partEdits ed)))

      (* Apply materialized .rels & signature parts (later entries win on duplicate keys like /_rels/.rels) *)
      val extraMap =
        List.foldl (fn ((pn, _, bv), m) => StringMap.insert (m, OpcUri.canonicalKey pn, (pn, bv)))
          StringMap.empty (List.rev (!extraPartsRev))
      val () =
        List.app (fn (_, (pn, bv)) => putEntry (pn, bv)) (StringMap.listItemsi extraMap)

      (* Always write reconciled /[Content_Types].xml *)
      val ctXml = serializeContentTypes (buildFinalContentTypes ed)
      val () = putEntry (OpcUri.contentTypesPart, encodeXml ctXml)

      val result = commitFn zed handle ex => (ZipEditor.close zed; raise ex)
      val () = ZipEditor.close zed
    in
      result
    end

  fun commitToBytes wopts ed =
    writeZipFromEditor (wopts, ed, fn zed => ZipEditor.commitToBytes (#zipOptions wopts) zed)

  fun commitToFile wopts ed outPath =
    writeZipFromEditor (wopts, ed, fn zed => ZipEditor.commitToFile (#zipOptions wopts) zed outPath)

  fun commitAtomic wopts ed targetPath =
    writeZipFromEditor (wopts, ed, fn zed => ZipEditor.commitAtomic (#zipOptions wopts) zed targetPath)

  fun commitEncryptedBytes (wopts, copts) {editor, password} =
    let val zipBytes = commitToBytes wopts editor
    in OpcCrypto.encryptBytes copts {packageBytes = zipBytes, password = password} end

  fun commitEncryptedFile (wopts, copts) {editor, password, outPath} =
    let val zipBytes = commitToBytes wopts editor
    in OpcCrypto.encryptFile copts {packageBytes = zipBytes, password = password, outPath = outPath} end
end
