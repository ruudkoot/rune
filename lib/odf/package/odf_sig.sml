(* OASIS ODF Part 2 sections 3.5 and 5 Digital Signatures with ETSI XAdES-BES
   over shared lib/xmldsig (docs/plans/lib/odf.md, M3).

   Implements: ODF_SIG *)
structure OdfSig :> ODF_SIG =
struct
  val documentSignaturesPath = "META-INF/documentsignatures.xml"
  val macroSignaturesPath = "META-INF/macrosignatures.xml"
  val maxOdfSignatures = 64

  val defaultSigAlg : XmlDsig.sig_alg =
    Option.valOf (XmlDsig.parseSigUri "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256")

  fun malformedResult (msg : string) : XmlDsig.verify_result = {
    signatureId = NONE,
    algorithm = defaultSigAlg,
    signingTime = NONE,
    xades = NONE,
    signedUris = [],
    certificates = [],
    status = XmlDsig.MalformedSignature msg
  }

  fun isUnreservedChar (c : char) : bool =
    Ascii.isAlphaNum c orelse c = #"-" orelse c = #"." orelse c = #"_" orelse c = #"~"

  fun hexDigitUpper (n : int) : char =
    if n < 10 then Char.chr (Char.ord #"0" + n)
    else Char.chr (Char.ord #"A" + (n - 10))

  fun encodeRefUri (path : string) : string =
    let
      val n = String.size path
      fun lp (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (path, i)
          in
            if c = #"/" orelse isUnreservedChar c then
              lp (i + 1, String.str c :: acc)
            else
              let val b = Char.ord c
              in
                lp (i + 1,
                    String.implode [#"%", hexDigitUpper (b div 16), hexDigitUpper (b mod 16)] :: acc)
              end
          end
    in lp (0, []) end

  fun percentDecodeStrict (s : string) : string option =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then SOME (String.concat (List.rev acc))
        else
          let val c = String.sub (s, i)
          in
            if c = #"%" then
              if i + 2 >= n then NONE
              else
                case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
                  (SOME hi, SOME lo) => lp (i + 3, String.str (Char.chr (hi * 16 + lo)) :: acc)
                | _ => NONE
            else lp (i + 1, String.str c :: acc)
          end
    in lp (0, []) end

  fun hasDrivePrefix (seg : string) : bool =
    String.size seg >= 2
    andalso String.sub (seg, 1) = #":"
    andalso Ascii.isAlpha (String.sub (seg, 0))

  fun isSafeSigEntryPath (p : string) : bool =
    let
      val n = String.size p
    in
      if n = 0 orelse String.sub (p, 0) = #"/" orelse String.sub (p, n - 1) = #"/" then false
      else if p = documentSignaturesPath orelse p = macroSignaturesPath then false
      else if CharVector.exists (fn c =>
                let val b = Char.ord c
                in b < 32 orelse b = 127 orelse c = #"\\" end) p then false
      else
        let val segs = String.fields (fn c => c = #"/") p
        in
          not (List.exists (fn s => s = "" orelse s = "." orelse s = ".." orelse hasDrivePrefix s) segs)
        end
    end

  fun decodeSafeSigUri (uri : string) : string option =
    if String.size uri = 0 orelse String.sub (uri, 0) = #"#" then NONE
    else if CharVector.exists (fn c =>
              let val b = Char.ord c
              in b < 32 orelse b = 127 orelse c = #":" orelse c = #"\\" orelse c = #"?" end) uri then NONE
    else
      case percentDecodeStrict uri of
        NONE => NONE
      | SOME decoded =>
          if isSafeSigEntryPath decoded then SOME decoded else NONE

  fun hasDuplicateSignedUris (uris : string list) : bool =
    let
      fun lp ([], _) = false
        | lp (u :: rest, seen) =
            let
              val key =
                case decodeSafeSigUri u of
                  SOME d => d
                | NONE => u
            in
              if StringSet.member (seen, key) then true
              else lp (rest, StringSet.add (seen, key))
            end
    in lp (uris, StringSet.empty) end

  fun parseAndVerify {sigDoc : Xml.document, readEntry : string -> Word8Vector.vector option}
      : XmlDsig.verify_result list =
    if Option.isSome (#doctype sigDoc) then
      [malformedResult "<!DOCTYPE> is forbidden in ODF signature documents"]
    else
      let
        val root = #root sigDoc
      in
        if not (#uri (#name root) = SOME OdfNs.nsDsig andalso #localName (#name root) = "document-signatures") then
          [malformedResult "Root element must be <dsig:document-signatures>"]
        else
          let
            val allChildEls = Xml.childElements root
            val hasUnexpectedChild =
              List.exists (fn el =>
                not (#uri (#name el) = SOME XmlDsig.nsDs andalso #localName (#name el) = "Signature")) allChildEls
          in
            if hasUnexpectedChild then
              [malformedResult "Unexpected non-<ds:Signature> child element in <dsig:document-signatures>"]
            else if length allChildEls > maxOdfSignatures then
              [malformedResult "Too many <ds:Signature> elements in <dsig:document-signatures>"]
            else
              let
                val rootInh = XmlCursor.inScopeNamespaces (XmlCursor.fromElement root)
                fun safeResolve (uri : string) : Word8Vector.vector option =
                  case decodeSafeSigUri uri of
                    NONE => NONE
                  | SOME path => readEntry path
              in
                List.map (fn sigEl =>
                  let
                    val res = XmlDsig.verifySignatureElementWith {
                      sigElem = sigEl,
                      inheritedNs = rootInh,
                      resolveUri = safeResolve,
                      customTransforms = [],
                      trustPolicy = XmlDsig.EmbeddedKeyInfo
                    }
                  in
                    case #status res of
                      XmlDsig.Valid =>
                        if hasDuplicateSignedUris (#signedUris res) then
                          {signatureId = #signatureId res,
                           algorithm = #algorithm res,
                           signingTime = #signingTime res,
                           xades = #xades res,
                           signedUris = [],
                           certificates = #certificates res,
                           status = XmlDsig.MalformedSignature "Duplicate Reference URI in ODF signature"}
                        else res
                    | _ => res
                  end) allChildEls
              end
          end
      end

  fun createDocumentSignatures {version, algorithm, privateKey, certificateDer, signingTime, includeXades, entries}
      : Xml.document =
    let
      val () =
        if null entries then
          raise XmlDsig.SigError "ODF document signature requires at least one entry"
        else ()
      val _ =
        List.foldl (fn ((path, _), seen) =>
          if not (isSafeSigEntryPath path) then
            raise XmlDsig.SigError ("unsafe entry path in ODF signature: '" ^ path ^ "'")
          else if StringSet.member (seen, path) then
            raise XmlDsig.SigError ("duplicate entry path in ODF signature: '" ^ path ^ "'")
          else StringSet.add (seen, path)) StringSet.empty entries

      val dAlg = XmlDsig.sigDigestAlg algorithm
      val dUri = XmlDsig.digestUri dAlg
      val dsig = XmlBuild.ns {prefix = NONE, uri = OdfNs.nsDsig}
      val ds = XmlBuild.ns {prefix = SOME "ds", uri = XmlDsig.nsDs}
      val sigId = "ID_OdfSignature_1"

      val entryRefs =
        List.map (fn (path, bytes) =>
          let val dig = Base64.encode (XmlDsig.digestBytes (dAlg, bytes))
          in
            #node ds "Reference" [XmlBuild.attr ("URI", encodeRefUri path)] [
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
