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

  (* ---- ISO/IEC 29500-2 section 13.2.4.24 OPC Relationship Transform ---- *)

  fun relationshipTransform {relsDoc : Xml.document, sourceIds : string list, sourceTypes : string list} : string =
    let
      val filterActive = not (null sourceIds) orelse not (null sourceTypes)
      val idSet = List.foldl (fn (s, m) => StringSet.add (m, s)) StringSet.empty sourceIds
      val typeSet = List.foldl (fn (s, m) => StringSet.add (m, s)) StringSet.empty sourceTypes
      val relElems =
        List.filter
          (fn ch =>
            #localName (#name ch) = "Relationship"
            andalso (not filterActive
                     orelse (case Xml.attrVal (ch, "Id") of SOME id => StringSet.member (idSet, id) | NONE => false)
                     orelse (case Xml.attrVal (ch, "Type") of SOME ty => StringSet.member (typeSet, ty) | NONE => false)))
          (Xml.childElements (#root relsDoc))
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
      fun lp i = if i >= n then uri else if String.sub (uri, i) = #"?" then String.substring (uri, 0, i) else lp (i + 1)
    in lp 0 end

  fun extractOpcSigningTime (root : Xml.element) : DateTime.instant option =
    let
      fun findTimeIn [] = NONE
        | findTimeIn (ob :: rest) =
            (case Xml.findChild (ob, {uri = SOME nsOpcSig, localName = "SignatureProperties"}) of
               SOME sps =>
                 (case Xml.findChild (sps, {uri = SOME nsOpcSig, localName = "SignatureProperty"}) of
                    SOME sp =>
                      (case Xml.findChild (sp, {uri = SOME nsOpcSig, localName = "SignatureTime"}) of
                         SOME st =>
                           (case Xml.findChild (st, {uri = SOME nsOpcSig, localName = "Value"}) of
                              SOME v =>
                                (SOME (CalendarFormat.fromRfc3339
                                         {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
                                         (Ascii.trim (Xml.textContent v)))
                                 handle _ => NONE)
                            | NONE => findTimeIn rest)
                       | NONE => findTimeIn rest)
                  | NONE => findTimeIn rest)
             | NONE => findTimeIn rest)
    in findTimeIn (Xml.findChildren (root, {uri = SOME nsDs, localName = "Object"})) end

  fun opcRelHook (algUri : string, tr : Xml.element, bs : Word8Vector.vector) : Word8Vector.vector option =
    if algUri <> uriRelTransform then NONE
    else
      let
        val relsDoc = Xml.parseBytes XmlConfig.default bs
        val sIds =
          List.mapPartial (fn e =>
            if #localName (#name e) = "RelationshipReference" then Xml.attrVal (e, "SourceId") else NONE)
            (Xml.childElements tr)
        val sTypes =
          List.mapPartial (fn e =>
            if #localName (#name e) = "RelationshipsGroupReference" then Xml.attrVal (e, "SourceType") else NONE)
            (Xml.childElements tr)
      in
        SOME (Byte.stringToBytes (relationshipTransform {relsDoc = relsDoc, sourceIds = sIds, sourceTypes = sTypes}))
      end

  fun verifySignatureDoc {partName, sigDoc, readPart} : verify_report =
    let
      val root = #root sigDoc
      fun resolveOpcUri (uri : string) : Word8Vector.vector option =
        let val pn = OpcUri.parse (stripQuery uri)
        in readPart pn end
        handle OpcUri.InvalidPartName _ => NONE
      val vr = XmlDsig.verifySignatureElement {
        sigElem = root,
        inheritedNs = [],
        resolveUri = resolveOpcUri,
        customTransforms = [opcRelHook]
      }
      val signedParts =
        List.mapPartial (fn u => (SOME (OpcUri.parse (stripQuery u))) handle OpcUri.InvalidPartName _ => NONE)
          (#signedUris vr)
      val stTime =
        case extractOpcSigningTime root of
          SOME t => SOME t
        | NONE => #signingTime vr
    in
      {
        info = {
          partName = partName,
          signatureId = #signatureId vr,
          signingTime = stTime,
          algorithm = #algorithm vr,
          signedParts = signedParts,
          certificates = #certificates vr
        },
        status = #status vr
      }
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
