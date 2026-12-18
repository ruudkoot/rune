(* OASIS ODF Part 2 sections 3.5 and 5 Digital Signatures with ETSI XAdES-BES
   over shared lib/xmldsig (docs/plans/lib/odf.md, M3).

   Implements: ODF_SIG *)
structure OdfSig :> ODF_SIG =
struct
  val documentSignaturesPath = "META-INF/documentsignatures.xml"
  val macroSignaturesPath = "META-INF/macrosignatures.xml"

  fun parseAndVerify {sigDoc : Xml.document, readEntry : string -> Word8Vector.vector option}
      : XmlDsig.verify_result list =
    let
      val root = #root sigDoc
      val rootInh = XmlCursor.inScopeNamespaces (XmlCursor.fromElement root)
      val sigElems = Xml.findChildren (root, {uri = SOME XmlDsig.nsDs, localName = "Signature"})
    in
      List.map (fn sigEl =>
        XmlDsig.verifySignatureElement {
          sigElem = sigEl,
          inheritedNs = rootInh,
          resolveUri = readEntry,
          customTransforms = []
        }) sigElems
    end

  fun createDocumentSignatures {version, algorithm, privateKey, certificateDer, signingTime, includeXades, entries}
      : Xml.document =
    let
      val dAlg = XmlDsig.sigDigestAlg algorithm
      val dUri = XmlDsig.digestUri dAlg
      val dsig = XmlBuild.ns {prefix = NONE, uri = OdfNs.nsDsig}
      val ds = XmlBuild.ns {prefix = SOME "ds", uri = XmlDsig.nsDs}
      val sigId = "ID_OdfSignature_1"

      val entryRefs =
        List.map (fn (path, bytes) =>
          let val dig = Base64.encode (XmlDsig.digestBytes (dAlg, bytes))
          in
            #node ds "Reference" [XmlBuild.attr ("URI", path)] [
              #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
              #node ds "DigestValue" [] [XmlBuild.txt dig]
            ]
          end) entries

      val rootInh = [(NONE, OdfNs.nsDsig), (SOME "ds", XmlDsig.nsDs)]
      val (xadesNodes, xadesRefNodes) =
        if not includeXades then ([], [])
        else
          let
            val st =
              case signingTime of
                SOME t => t
              | NONE =>
                  CalendarFormat.fromRfc3339
                    {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
                    "2026-01-01T00:00:00Z"
            val (objEl, spId) = XmlDsig.buildXadesObject {
              signatureId = sigId, signingTime = st, certificateDer = certificateDer, digestAlg = dAlg
            }
            val spElem =
              case Xml.findChild (objEl, {uri = SOME XmlDsig.nsXades, localName = "QualifyingProperties"}) of
                SOME qp => Option.valOf (Xml.findChild (qp, {uri = SOME XmlDsig.nsXades, localName = "SignedProperties"}))
              | NONE => raise XmlDsig.SigError "internal XAdES build error"
            val spInh = (SOME "xades", XmlDsig.nsXades) :: rootInh
            val spBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, spInh) spElem)
            val spDig = Base64.encode (XmlDsig.digestBytes (dAlg, spBytes))
            val refNode =
              #node ds "Reference" [
                XmlBuild.attr ("Type", "http://uri.etsi.org/01903#SignedProperties"),
                XmlBuild.attr ("URI", "#" ^ spId)
              ] [
                #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
                #node ds "DigestValue" [] [XmlBuild.txt spDig]
              ]
          in
            ([Xml.Element objEl], [refNode])
          end

      val siEl =
        #el ds "SignedInfo" []
          ([#node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", XmlDsig.uriC14n10)] [],
            #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", XmlDsig.sigUri algorithm)] []]
           @ entryRefs @ xadesRefNodes)
      val siCanon = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, rootInh) siEl)
      val sigB64 = Base64.encode (XmlDsig.signBytes (algorithm, privateKey, siCanon))
      val certB64 = Base64.encode certificateDer

      val sigEl =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", sigId)]
          ([Xml.Element siEl,
            #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
            #node ds "KeyInfo" [] [
              #node ds "X509Data" [] [
                #node ds "X509Certificate" [] [XmlBuild.txt certB64]
              ]
            ]] @ xadesNodes)

      val root =
        #el dsig "document-signatures"
          [#decl dsig, XmlBuild.attr ("version", OdfNs.versionToString version)]
          [Xml.Element sigEl]
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end
end
