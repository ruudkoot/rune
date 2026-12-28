(* ISO/IEC 29500-2 section 13 OPC XML Digital Signatures: OPC Relationship
   Transform and OPC signature packaging delegating W3C XMLDSig 1.1, X.509 DER,
   RSA PKCS#1 v1.5, and ECDSA P-256/P-384 to shared lib/xmldsig
   (docs/plans/lib/ooxml.md, M3; docs/plans/lib/odf.md, M1).

   Implements: OPC_SIG *)
structure OpcSig :> OPC_SIG =
struct
  datatype digest_alg = datatype XmlDsig.digest_alg
  datatype sig_alg = datatype XmlDsig.sig_alg
  datatype public_key = datatype XmlDsig.public_key
  type cert_info = XmlDsig.cert_info
  datatype private_key = datatype XmlDsig.private_key
  datatype verify_status = datatype XmlDsig.verify_status

  type signature_info = {
    partName : OpcUri.part_name,
    signatureId : string option,
    signingTime : DateTime.instant option,
    algorithm : sig_alg,
    signedParts : OpcUri.part_name list,
    certificates : cert_info list
  }

  type verify_report = {
    info : signature_info,
    status : verify_status
  }

  exception SigError = XmlDsig.SigError

  val nsDs = XmlDsig.nsDs
  val nsOpcSig = "http://schemas.openxmlformats.org/package/2006/digital-signature"
  val nsPkgRels = "http://schemas.openxmlformats.org/package/2006/relationships"
  val uriRelTransform = "http://schemas.openxmlformats.org/package/2006/RelationshipTransform"

  val parseCertDer = XmlDsig.parseCertDer
  val makeSelfSignedCertDer = XmlDsig.makeSelfSignedCertDer
  val signBytes = XmlDsig.signBytes
  val verifyBytes = XmlDsig.verifyBytes

  val relXmlCfg : XmlConfig.config =
    XmlConfig.withLimits {
      maxInputBytes = SOME (16 * 1024 * 1024),
      maxElementDepth = SOME 64,
      maxEntityDepth = SOME 4,
      maxEntityExpansions = SOME 64,
      maxExpandedBytes = SOME (16 * 1024 * 1024),
      maxAttributes = SOME 256,
      maxTokenBytes = SOME (4 * 1024 * 1024),
      maxDtdStates = SOME 64
    } XmlConfig.default

  (* ---- ISO/IEC 29500-2 section 13.2.4.24 OPC Relationship Transform ---- *)

  fun relationshipTransform {relsDoc : Xml.document, sourceIds : string list, sourceTypes : string list} : string =
    let
      val root = #root relsDoc
      val () =
        if #uri (#name root) <> SOME nsPkgRels orelse #localName (#name root) <> "Relationships" then
          raise SigError "relationshipTransform input must be an OPC <Relationships> document"
        else ()
      val idSet = List.foldl (fn (s, m) => StringSet.add (m, s)) StringSet.empty sourceIds
      val typeSet = List.foldl (fn (s, m) => StringSet.add (m, s)) StringSet.empty sourceTypes
      val relElems =
        List.filter
          (fn ch =>
            #uri (#name ch) = SOME nsPkgRels
            andalso #localName (#name ch) = "Relationship"
            andalso ((case Xml.attrVal (ch, "Id") of SOME id => StringSet.member (idSet, id) | NONE => false)
                     orelse (case Xml.attrVal (ch, "Type") of SOME ty => StringSet.member (typeSet, ty) | NONE => false)))
          (Xml.childElements root)
      val normalized =
        List.map
          (fn ch =>
            let
              val id = Option.getOpt (Xml.attrVal (ch, "Id"), "")
              val ty = Option.getOpt (Xml.attrVal (ch, "Type"), "")
              val tgt = Option.getOpt (Xml.attrVal (ch, "Target"), "")
              val mode = Option.getOpt (Xml.attrVal (ch, "TargetMode"), "Internal")
              val el = XmlBuild.elQ {uri = SOME nsPkgRels, prefix = NONE, localName = "Relationship"} [
                XmlBuild.attr ("Id", id),
                XmlBuild.attr ("Target", tgt),
                XmlBuild.attr ("TargetMode", mode),
                XmlBuild.attr ("Type", ty)
              ] []
            in (id, el) end)
          relElems
      val sorted = ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) normalized
      val relsNs = XmlBuild.ns {prefix = NONE, uri = nsPkgRels}
      val newRoot = #el relsNs "Relationships" [#decl relsNs] (List.map (fn (_, e) => Xml.Element e) sorted)
    in
      Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) (XmlBuild.doc newRoot)
    end

  fun stripQuery (uri : string) : string =
    let
      val n = String.size uri
      fun lp i =
        if i >= n then uri
        else
          let val c = String.sub (uri, i)
          in if c = #"?" orelse c = #"#" then String.substring (uri, 0, i) else lp (i + 1) end
    in lp 0 end

  fun elemIds (e : Xml.element) : string list =
    List.mapPartial (fn x => x) [
      Xml.attrVal (e, "Id"),
      Xml.attrVal (e, "ID"),
      Xml.attrValQ (e, {uri = SOME XmlName.xmlNamespace, localName = "id"})
    ]

  fun signedObjectIds (root : Xml.element) : StringSet.set =
    case Xml.findChild (root, {uri = SOME nsDs, localName = "SignedInfo"}) of
      NONE => StringSet.empty
    | SOME si =>
        List.foldl
          (fn (r, s) =>
            case Xml.attrVal (r, "URI") of
              SOME u =>
                if String.size u > 1 andalso String.sub (u, 0) = #"#" then
                  StringSet.add (s, String.extract (u, 1, NONE))
                else s
            | NONE => s)
          StringSet.empty (Xml.findChildren (si, {uri = SOME nsDs, localName = "Reference"}))

  fun extractOpcSigningTime (root : Xml.element) : DateTime.instant option =
    let
      val coveredIds = signedObjectIds root
      fun isCovered (e : Xml.element) : bool =
        List.exists (fn id => StringSet.member (coveredIds, id)) (elemIds e)
      val sigIdOpt = case elemIds root of id :: _ => SOME id | [] => NONE
      fun findTimeInProps [] = NONE
        | findTimeInProps (sp :: rest) =
            let
              val targetOk =
                case (Xml.attrVal (sp, "Target"), sigIdOpt) of
                  (SOME tgt, SOME sid) => tgt = "#" ^ sid
                | (NONE, _) => true
                | (SOME _, NONE) => true
            in
              if not targetOk then findTimeInProps rest
              else
                case Xml.findChild (sp, {uri = SOME nsOpcSig, localName = "SignatureTime"}) of
                  SOME st =>
                    (case Xml.findChild (st, {uri = SOME nsOpcSig, localName = "Value"}) of
                       SOME v =>
                         (SOME (CalendarFormat.fromRfc3339
                                  {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
                                  (Ascii.trim (Xml.textContent v)))
                          handle _ => findTimeInProps rest)
                     | NONE => findTimeInProps rest)
                | NONE => findTimeInProps rest
            end
      fun findTimeInObjs [] = NONE
        | findTimeInObjs (ob :: rest) =
            let
              val objCovered = isCovered ob
              val spsList = Xml.findChildren (ob, {uri = SOME nsDs, localName = "SignatureProperties"})
              fun scanSps [] = findTimeInObjs rest
                | scanSps (sps :: srest) =
                    let
                      val spsCovered = objCovered orelse isCovered sps
                      val spList =
                        List.filter (fn sp => spsCovered orelse isCovered sp)
                          (Xml.findChildren (sps, {uri = SOME nsDs, localName = "SignatureProperty"}))
                    in
                      case findTimeInProps spList of
                        SOME t => SOME t
                      | NONE => scanSps srest
                    end
            in
              scanSps spsList
            end
    in
      findTimeInObjs (Xml.findChildren (root, {uri = SOME nsDs, localName = "Object"}))
    end

  fun opcRelHook (algUri : string, tr : Xml.element, bs : Word8Vector.vector) : Word8Vector.vector option =
    if algUri <> uriRelTransform then NONE
    else
      let
        val relsDoc = Xml.parseBytes relXmlCfg bs
        val () =
          if isSome (#doctype relsDoc) then
            raise SigError "<!DOCTYPE> is forbidden in signed OPC relationships part"
          else ()
        val sIdsRev = ref ([] : string list)
        val sTypesRev = ref ([] : string list)
        val () =
          List.app
            (fn e =>
              if #uri (#name e) = SOME nsOpcSig andalso #localName (#name e) = "RelationshipReference" then
                (case Xml.attrVal (e, "SourceId") of
                   SOME id => if String.size id > 0 then sIdsRev := id :: !sIdsRev
                              else raise SigError "empty SourceId in RelationshipReference"
                 | NONE => raise SigError "RelationshipReference missing SourceId attribute")
              else if #uri (#name e) = SOME nsOpcSig andalso #localName (#name e) = "RelationshipsGroupReference" then
                (case Xml.attrVal (e, "SourceType") of
                   SOME ty => if String.size ty > 0 then sTypesRev := ty :: !sTypesRev
                              else raise SigError "empty SourceType in RelationshipsGroupReference"
                 | NONE => raise SigError "RelationshipsGroupReference missing SourceType attribute")
              else
                raise SigError ("unexpected element <" ^ #localName (#name e) ^ "> in OPC RelationshipTransform"))
            (Xml.childElements tr)
      in
        SOME (Byte.stringToBytes (relationshipTransform {
          relsDoc = relsDoc,
          sourceIds = List.rev (!sIdsRev),
          sourceTypes = List.rev (!sTypesRev)
        }))
      end

  val defaultSigAlg : sig_alg =
    Option.valOf (XmlDsig.parseSigUri "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256")

  fun verifySignatureDoc {partName, sigDoc, readPart} : verify_report =
    let
      val root = #root sigDoc
    in
      if #uri (#name root) <> SOME nsDs orelse #localName (#name root) <> "Signature" then
        {
          info = {
            partName = partName,
            signatureId = NONE,
            signingTime = NONE,
            algorithm = defaultSigAlg,
            signedParts = [],
            certificates = []
          },
          status = XmlDsig.MalformedSignature "OPC signature root element must be <ds:Signature>"
        }
      else
        let
          fun resolveOpcUri (uri : string) : Word8Vector.vector option =
            let
              val base = stripQuery uri
            in
              if String.size base = 0 orelse String.sub (base, 0) <> #"/" then NONE
              else
                let val pn = OpcUri.parse base
                in readPart pn end
                handle OpcUri.InvalidPartName _ => NONE
            end
          val vr = XmlDsig.verifySignatureElement {
            sigElem = root,
            inheritedNs = [],
            resolveUri = resolveOpcUri,
            customTransforms = [opcRelHook]
          }
          val signedParts =
            List.mapPartial (fn u =>
              let val base = stripQuery u
              in
                if String.size base > 0 andalso String.sub (base, 0) = #"/" then
                  (SOME (OpcUri.parse base)) handle OpcUri.InvalidPartName _ => NONE
                else NONE
              end)
              (#signedUris vr)
          val hasDupParts =
            let
              fun scan ([], _) = false
                | scan (p :: rest, seen) =
                    let val k = OpcUri.canonicalKey p
                    in if StringSet.member (seen, k) then true else scan (rest, StringSet.add (seen, k)) end
            in scan (signedParts, StringSet.empty) end
          val finalStatus =
            if #status vr = XmlDsig.Valid andalso hasDupParts then
              XmlDsig.MalformedSignature "duplicate canonical part reference in OPC signature"
            else #status vr
          val stTime =
            case extractOpcSigningTime root of
              SOME t => SOME t
            | NONE => #signingTime vr
        in
          {
            info = {
              partName = partName,
              signatureId = #signatureId vr,
              signingTime = if finalStatus = XmlDsig.Valid then stTime else NONE,
              algorithm = #algorithm vr,
              signedParts = if finalStatus = XmlDsig.Valid then signedParts else [],
              certificates = #certificates vr
            },
            status = finalStatus
          }
        end
    end

  fun createSignatureDoc {algorithm, privateKey, certificateDer, signingTime, parts, relsToSign} : Xml.document =
    let
      val dAlg = XmlDsig.sigDigestAlg algorithm
      val dUri = XmlDsig.digestUri dAlg
      val ds = XmlBuild.ns {prefix = NONE, uri = nsDs}
      val opcsig = XmlBuild.ns {prefix = NONE, uri = nsOpcSig}

      val partRefs =
        List.map
          (fn (pn, ct, bytes) =>
            let val dig = Base64.encode (XmlDsig.digestBytes (dAlg, bytes))
            in
              #node ds "Reference" [XmlBuild.attr ("URI", OpcUri.toString pn ^ "?ContentType=" ^ ct)] [
                #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
                #node ds "DigestValue" [] [XmlBuild.txt dig]
              ]
            end)
          parts

      val relRefs =
        List.map
          (fn (pn, relsDoc, srcIds) =>
            let
              val canon = relationshipTransform {relsDoc = relsDoc, sourceIds = srcIds, sourceTypes = []}
              val dig = Base64.encode (XmlDsig.digestBytes (dAlg, Byte.stringToBytes canon))
              val relFilterNodes =
                List.map (fn id => #node opcsig "RelationshipReference" [#decl opcsig, XmlBuild.attr ("SourceId", id)] []) srcIds
            in
              #node ds "Reference" [XmlBuild.attr ("URI", OpcUri.toString pn ^ "?ContentType=application/vnd.openxmlformats-package.relationships+xml")] [
                #node ds "Transforms" [] [
                  #node ds "Transform" [XmlBuild.attr ("Algorithm", uriRelTransform)] relFilterNodes,
                  #node ds "Transform" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] []
                ],
                #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
                #node ds "DigestValue" [] [XmlBuild.txt dig]
              ]
            end)
          relsToSign

      val timeStr =
        case signingTime of
          SOME inst => CalendarFormat.toRfc3339Utc inst
        | NONE => "2026-01-01T00:00:00Z"

      val pkgObjEl =
        #el ds "Object" [XmlBuild.attr ("Id", "idPackageObject")] [
          #node ds "Manifest" [] (partRefs @ relRefs),
          #node ds "SignatureProperties" [] [
            #node ds "SignatureProperty" [XmlBuild.attr ("Id", "idSignatureTime"), XmlBuild.attr ("Target", "#idPackageSignature")] [
              #node opcsig "SignatureTime" [#decl opcsig] [
                #node opcsig "Format" [] [XmlBuild.txt "YYYY-MM-DDThh:mm:ssTZD"],
                #node opcsig "Value" [] [XmlBuild.txt timeStr]
              ]
            ]
          ]
        ]

      val rootInh = [(NONE, nsDs)]
      val pkgObjBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, rootInh) pkgObjEl)
      val pkgObjDig = Base64.encode (XmlDsig.digestBytes (dAlg, pkgObjBytes))

      val signedInfoEl =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri algorithm)] [],
          #node ds "Reference" [XmlBuild.attr ("Type", "http://www.w3.org/2000/09/xmldsig#Object"), XmlBuild.attr ("URI", "#idPackageObject")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pkgObjDig]
          ]
        ]

      val siCanon = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, rootInh) signedInfoEl)
      val sigBytes = XmlDsig.signBytes (algorithm, privateKey, siCanon)
      val sigB64 = Base64.encode sigBytes
      val certB64 = Base64.encode certificateDer

      val root =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "idPackageSignature")] [
          Xml.Element signedInfoEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          #node ds "KeyInfo" [] [
            #node ds "X509Data" [] [
              #node ds "X509Certificate" [] [XmlBuild.txt certB64]
            ]
          ],
          Xml.Element pkgObjEl
        ]
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = SOME true,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = root,
        epilog = []
      }
    end
end
