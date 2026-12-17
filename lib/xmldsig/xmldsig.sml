(* W3C XML Digital Signatures 1.1 and ETSI XAdES-BES over lib/crypto and lib/pki
   (docs/plans/lib/odf.md, M1; docs/plans/lib/pki.md, M11).

   Implements: XML_DSIG *)
structure XmlDsig :> XML_DSIG =
struct
  val nsDs = "http://www.w3.org/2000/09/xmldsig#"
  val nsXades = "http://uri.etsi.org/01903/v1.3.2#"
  val uriC14n10 = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315"
  val uriC14n10Com = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315#WithComments"
  val uriC14n11 = "http://www.w3.org/2006/12/xml-c14n11"
  val uriC14n11Com = "http://www.w3.org/2006/12/xml-c14n11#WithComments"
  val uriExcC14n = "http://www.w3.org/2001/10/xml-exc-c14n#"
  val uriExcC14nCom = "http://www.w3.org/2001/10/xml-exc-c14n#WithComments"

  datatype digest_alg = DSha1 | DSha256 | DSha384 | DSha512

  datatype sig_alg =
      RsaSha1
    | RsaSha256
    | RsaSha384
    | RsaSha512
    | EcdsaSha256
    | EcdsaSha384

  datatype public_key =
      PubRsa of {n : IntInf.int, e : IntInf.int}
    | PubEcdsaP256 of {x : IntInf.int, y : IntInf.int}
    | PubEcdsaP384 of {x : IntInf.int, y : IntInf.int}
    | PubUnknown of string

  type cert_info = {
    subject : string,
    issuer : string,
    serialHex : string,
    notBefore : DateTime.instant option,
    notAfter : DateTime.instant option,
    publicKey : public_key,
    der : Word8Vector.vector
  }

  datatype private_key =
      RsaKey of {n : IntInf.int, e : IntInf.int, d : IntInf.int}
    | EcdsaP256Key of {d : IntInf.int}
    | EcdsaP384Key of {d : IntInf.int}
    | Pkcs8Der of Word8Vector.vector

  type xades_info = {
    signingTime : DateTime.instant option,
    certDigestHex : string option
  }

  datatype verify_status =
      Valid
    | DigestMismatch of {reference : string}
    | SignatureInvalid of string
    | UnsupportedAlgorithm of string
    | MalformedSignature of string

  type transform_hook = string * Xml.element * Word8Vector.vector -> Word8Vector.vector option

  type verify_result = {
    signatureId : string option,
    algorithm : sig_alg,
    signingTime : DateTime.instant option,
    xades : xades_info option,
    signedUris : string list,
    certificates : cert_info list,
    status : verify_status
  }

  exception SigError of string

  (* ---- Digest & Algorithm URIs ---- *)

  fun digestBytes (alg : digest_alg, bv : Word8Vector.vector) : Word8Vector.vector =
    case alg of
      DSha1 => Sha1.digestBytes bv
    | DSha256 => Sha256.digestBytes bv
    | DSha384 => Sha384.digestBytes bv
    | DSha512 => Sha512.digestBytes bv

  fun digestUri DSha1 = "http://www.w3.org/2000/09/xmldsig#sha1"
    | digestUri DSha256 = "http://www.w3.org/2001/04/xmlenc#sha256"
    | digestUri DSha384 = "http://www.w3.org/2001/04/xmldsig-more#sha384"
    | digestUri DSha512 = "http://www.w3.org/2001/04/xmlenc#sha512"

  fun parseDigestUri s =
    case s of
      "http://www.w3.org/2000/09/xmldsig#sha1" => SOME DSha1
    | "http://www.w3.org/2001/04/xmlenc#sha256" => SOME DSha256
    | "http://www.w3.org/2001/04/xmldsig-more#sha384" => SOME DSha384
    | "http://www.w3.org/2001/04/xmlenc#sha512" => SOME DSha512
    | _ => NONE

  fun sigUri RsaSha1 = "http://www.w3.org/2000/09/xmldsig#rsa-sha1"
    | sigUri RsaSha256 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256"
    | sigUri RsaSha384 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha384"
    | sigUri RsaSha512 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha512"
    | sigUri EcdsaSha256 = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha256"
    | sigUri EcdsaSha384 = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha384"

  fun parseSigUri s =
    case s of
      "http://www.w3.org/2000/09/xmldsig#rsa-sha1" => SOME RsaSha1
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256" => SOME RsaSha256
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha384" => SOME RsaSha384
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha512" => SOME RsaSha512
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha256" => SOME EcdsaSha256
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha384" => SOME EcdsaSha384
    | _ => NONE

  fun sigDigestAlg RsaSha1 = DSha1
    | sigDigestAlg RsaSha256 = DSha256
    | sigDigestAlg RsaSha384 = DSha384
    | sigDigestAlg RsaSha512 = DSha512
    | sigDigestAlg EcdsaSha256 = DSha256
    | sigDigestAlg EcdsaSha384 = DSha384

  fun c14nFormOfUri (uri : string, incPrefs : string list) : Xml.canonical_form option =
    if uri = uriC14n10 then SOME (Xml.W3cC14n1_0 {withComments = false})
    else if uri = uriC14n10Com then SOME (Xml.W3cC14n1_0 {withComments = true})
    else if uri = uriC14n11 then SOME (Xml.W3cC14n1_1 {withComments = false})
    else if uri = uriC14n11Com then SOME (Xml.W3cC14n1_1 {withComments = true})
    else if uri = uriExcC14n then SOME (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = incPrefs})
    else if uri = uriExcC14nCom then SOME (Xml.W3cExcC14n1_0 {withComments = true, inclusivePrefixes = incPrefs})
    else NONE

  (* ---- Bridge to lib/crypto & lib/pki ---- *)

  fun toPkiSigAlg alg =
    case alg of
      RsaSha1 => PkiAlg.RsaPkcs1 PkiAlg.Sha1
    | RsaSha256 => PkiAlg.RsaPkcs1 PkiAlg.Sha256
    | RsaSha384 => PkiAlg.RsaPkcs1 PkiAlg.Sha384
    | RsaSha512 => PkiAlg.RsaPkcs1 PkiAlg.Sha512
    | EcdsaSha256 => PkiAlg.Ecdsa PkiAlg.Sha256
    | EcdsaSha384 => PkiAlg.Ecdsa PkiAlg.Sha384

  fun toPkiPriv (k : private_key) : PkiKey.private_key =
    (case k of
       RsaKey {n, e, d} =>
         PkiKey.PrivRsa {n = n, e = e, d = d, p = NONE, q = NONE, dP = NONE, dQ = NONE, qInv = NONE}
     | EcdsaP256Key {d} => PkiKey.PrivEc {curve = Ec.P256, d = d, pub = Ec.publicFromScalar Ec.P256 d}
     | EcdsaP384Key {d} => PkiKey.PrivEc {curve = Ec.P384, d = d, pub = Ec.publicFromScalar Ec.P384 d}
     | Pkcs8Der der => PkiKey.parsePrivateDer PkiConfig.defaultLimits der)
    handle PkiConfig.PkiError {message, ...} => raise SigError message
         | Ec.EcError {message, ...} => raise SigError message

  fun fromPkiPub (pk : PkiKey.public_key) : public_key =
    case pk of
      PkiKey.PubRsa {n, e} => PubRsa {n = n, e = e}
    | PkiKey.PubEc {curve = Ec.P256, point = {x, y}} => PubEcdsaP256 {x = x, y = y}
    | PkiKey.PubEc {curve = Ec.P384, point = {x, y}} => PubEcdsaP384 {x = x, y = y}
    | _ => PubUnknown "other-pki-key"

  fun toPkiPub (pk : public_key) : PkiKey.public_key option =
    case pk of
      PubRsa {n, e} => SOME (PkiKey.PubRsa {n = n, e = e})
    | PubEcdsaP256 {x, y} => SOME (PkiKey.PubEc {curve = Ec.P256, point = {x = x, y = y}})
    | PubEcdsaP384 {x, y} => SOME (PkiKey.PubEc {curve = Ec.P384, point = {x = x, y = y}})
    | PubUnknown _ => NONE

  fun signBytes (alg : sig_alg, priv : private_key, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val pk = toPkiPriv priv
      val rng = CryptoRandom.drbgFromSeed (Sha256.digestBytes data)
    in
      PkiKey.signRaw rng {key = pk, alg = toPkiSigAlg alg, data = data}
      handle PkiConfig.PkiError {message, ...} => raise SigError message
           | Rsa.RsaError {message, ...} => raise SigError message
           | Ec.EcError {message, ...} => raise SigError message
    end

  fun verifyBytes (alg : sig_alg, pub : public_key, data : Word8Vector.vector, sigBytes : Word8Vector.vector) : bool =
    case toPkiPub pub of
      NONE => false
    | SOME pk => PkiKey.verifyRaw {key = pk, alg = toPkiSigAlg alg, data = data, sigBytes = sigBytes}

  fun parseCertDer (der : Word8Vector.vector) : cert_info =
    let
      val c = X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) der
        handle PkiConfig.PkiError {message, ...} => raise SigError ("X.509 DER error: " ^ message)
      val serBytes =
        let val s = #serialNumber c
            val sPos = if IntInf.< (s, IntInf.fromInt 0) then IntInf.fromInt 0 else s
            val bl = Int.max (1, BigIntCrypto.byteLength sPos)
        in BigIntCrypto.i2osp (sPos, bl) end
    in
      {
        subject = PkiName.toRfc4514 (#subject c),
        issuer = PkiName.toRfc4514 (#issuer c),
        serialHex = Hex.fromBytes (Byte.bytesToString serBytes),
        notBefore = SOME (#notBefore c),
        notAfter = SOME (#notAfter c),
        publicKey = fromPkiPub (#publicKey c),
        der = der
      }
    end

  fun makeSelfSignedCertDer {subjectCn : string, privateKey : private_key} : Word8Vector.vector =
    let
      val pk = toPkiPriv privateKey
      val sigAlg =
        case pk of
          PkiKey.PrivRsa _ => PkiAlg.RsaPkcs1 PkiAlg.Sha256
        | PkiKey.PrivEc {curve = Ec.P384, ...} => PkiAlg.Ecdsa PkiAlg.Sha384
        | PkiKey.PrivEc _ => PkiAlg.Ecdsa PkiAlg.Sha256
        | PkiKey.PrivEd25519 _ => PkiAlg.Ed25519
        | PkiKey.PrivEd448 _ => PkiAlg.Ed448
        | _ => raise SigError "unsupported signing key for self-signed certificate"
      val nb = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2026-01-01T00:00:00Z"
      val na = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2036-01-01T00:00:00Z"
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes ("xmldsig-cert:" ^ subjectCn))
      val cert = X509Builder.issue rng {
        serialNumber = SOME (IntInf.fromInt 1),
        issuer = PkiName.fromCommonName subjectCn,
        issuerKey = pk, issuerCert = NONE,
        subject = PkiName.fromCommonName subjectCn,
        subjectPublicKey = PkiKey.publicOf pk,
        sigAlg = sigAlg, notBefore = nb, notAfter = na, extensions = []
      }
    in #rawDer cert end

  (* ---- XMLDSig + XAdES-BES Element Verification & Builder ---- *)

  fun stripWhitespace s =
    String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode s))

  fun mergeInh (parent : (string option * string) list, el : Xml.element) : (string option * string) list =
    List.foldl (fn ({prefix, uri}, acc) =>
      let val f = List.filter (fn (p', _) => p' <> prefix) acc
      in if uri = "" then f else (prefix, uri) :: f end) parent (#namespaces el)

  fun findElemById (root : Xml.element, rootInh : (string option * string) list, targetId : string)
      : (Xml.element * (string option * string) list) option =
    let
      fun search (inh : (string option * string) list, e : Xml.element) =
        let
          val hit =
            Xml.attrVal (e, "Id") = SOME targetId
            orelse Xml.attrVal (e, "ID") = SOME targetId
            orelse Xml.attrValQ (e, {uri = SOME XmlName.xmlNamespace, localName = "id"}) = SOME targetId
        in
          if hit then SOME (e, inh)
          else
            let
              val childInh = mergeInh (inh, e)
              fun tryList [] = NONE
                | tryList (Xml.Element ch :: rest) =
                    (case search (childInh, ch) of SOME r => SOME r | NONE => tryList rest)
                | tryList (_ :: rest) = tryList rest
            in tryList (#children e) end
        end
    in search (rootInh, root) end

  fun extractXades (sigRoot : Xml.element) : xades_info option =
    let
      fun findQp [] = NONE
        | findQp (ob :: rest) =
            (case Xml.findChild (ob, {uri = SOME nsXades, localName = "QualifyingProperties"}) of
               SOME qp => SOME qp
             | NONE => findQp rest)
    in
      case findQp (Xml.findChildren (sigRoot, {uri = SOME nsDs, localName = "Object"})) of
        NONE => NONE
      | SOME qp =>
          (case Xml.findChild (qp, {uri = SOME nsXades, localName = "SignedProperties"}) of
             NONE => NONE
           | SOME sp =>
               (case Xml.findChild (sp, {uri = SOME nsXades, localName = "SignedSignatureProperties"}) of
                  NONE => NONE
                | SOME ssp =>
                    let
                      val stOpt =
                        case Xml.findChild (ssp, {uri = SOME nsXades, localName = "SigningTime"}) of
                          NONE => NONE
                        | SOME stEl =>
                            (SOME (CalendarFormat.fromRfc3339
                                     {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
                                     (Ascii.trim (Xml.textContent stEl)))
                             handle _ => NONE)
                      val certDigOpt =
                        case Xml.findChild (ssp, {uri = SOME nsXades, localName = "SigningCertificate"}) of
                          NONE => NONE
                        | SOME sc =>
                            (case Xml.findChild (sc, {uri = SOME nsXades, localName = "Cert"}) of
                               NONE => NONE
                             | SOME c =>
                                 (case Xml.findChild (c, {uri = SOME nsXades, localName = "CertDigest"}) of
                                    NONE => NONE
                                  | SOME cd =>
                                      (case Xml.findChild (cd, {uri = SOME nsDs, localName = "DigestValue"}) of
                                         NONE => NONE
                                       | SOME dv =>
                                           Option.map (Hex.fromBytes o Byte.bytesToString) (Base64.decode (stripWhitespace (Xml.textContent dv))))))
                    in
                      SOME {signingTime = stOpt, certDigestHex = certDigOpt}
                    end))
    end

  fun verifyReference (sigRoot : Xml.element, rootInh : (string option * string) list,
                       resolveUri : string -> Word8Vector.vector option,
                       customTransforms : transform_hook list,
                       refElem : Xml.element) : verify_status * string option =
    let
      val uri = Option.getOpt (Xml.attrVal (refElem, "URI"), "")
      val dmOpt =
        case Xml.findChild (refElem, {uri = SOME nsDs, localName = "DigestMethod"}) of
          SOME dm => Option.mapPartial parseDigestUri (Xml.attrVal (dm, "Algorithm"))
        | NONE => NONE
      val dvOpt =
        case Xml.findChild (refElem, {uri = SOME nsDs, localName = "DigestValue"}) of
          SOME dv => Base64.decode (stripWhitespace (Xml.textContent dv))
        | NONE => NONE
      val transforms =
        case Xml.findChild (refElem, {uri = SOME nsDs, localName = "Transforms"}) of
          NONE => []
        | SOME ts => Xml.findChildren (ts, {uri = SOME nsDs, localName = "Transform"})
    in
      case (dmOpt, dvOpt) of
        (NONE, _) => (UnsupportedAlgorithm ("unsupported DigestMethod on reference '" ^ uri ^ "'"), NONE)
      | (_, NONE) => (MalformedSignature ("invalid DigestValue base64 on reference '" ^ uri ^ "'"), NONE)
      | (SOME dAlg, SOME expectedDigest) =>
          if String.size uri > 0 andalso String.sub (uri, 0) = #"#" then
            let val id = String.extract (uri, 1, NONE)
            in
              case findElemById (sigRoot, rootInh, id) of
                NONE => (DigestMismatch {reference = uri}, NONE)
              | SOME (targetEl, inhNs) =>
                  let
                    fun pickForm [] = Xml.W3cC14n1_0 {withComments = false}
                      | pickForm (t :: rest) =
                          (case Option.mapPartial (fn a => c14nFormOfUri (a, [])) (Xml.attrVal (t, "Algorithm")) of
                             SOME f => f | NONE => pickForm rest)
                    val bytes = Byte.stringToBytes (Xml.canonicalElement (pickForm transforms, inhNs) targetEl)
                    val actual = digestBytes (dAlg, bytes)
                  in
                    if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, NONE)
                    else (DigestMismatch {reference = uri}, NONE)
                  end
            end
          else
            (case resolveUri uri of
               NONE => (DigestMismatch {reference = uri}, SOME uri)
             | SOME rawBytes =>
                 (let
                    fun applyTransforms (bs : Word8Vector.vector, []) : Word8Vector.vector = bs
                      | applyTransforms (bs, tr :: rest) =
                          let val algUri = Option.getOpt (Xml.attrVal (tr, "Algorithm"), "")
                              fun tryHooks [] =
                                    (case c14nFormOfUri (algUri, []) of
                                       SOME form =>
                                         let val doc = Xml.parseBytes XmlConfig.default bs
                                         in Byte.stringToBytes (Xml.canonical form doc) end
                                     | NONE => bs)
                                | tryHooks (h :: hs) =
                                    (case h (algUri, tr, bs) of
                                       SOME bs' => bs'
                                     | NONE => tryHooks hs)
                          in applyTransforms (tryHooks customTransforms, rest) end
                    val finalBytes = applyTransforms (rawBytes, transforms)
                    val actual = digestBytes (dAlg, finalBytes)
                  in
                    if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, SOME uri)
                    else (DigestMismatch {reference = uri}, SOME uri)
                  end
                  handle _ => (MalformedSignature ("transform failed for '" ^ uri ^ "'"), SOME uri)))
    end

  fun verifySignatureElement {sigElem, inheritedNs, resolveUri, customTransforms} : verify_result =
    let
      val sigId = Xml.attrVal (sigElem, "Id")
      val certs =
        case Xml.findChild (sigElem, {uri = SOME nsDs, localName = "KeyInfo"}) of
          NONE => []
        | SOME ki =>
            List.concat (List.map (fn xd =>
              List.mapPartial (fn cEl =>
                case Base64.decode (stripWhitespace (Xml.textContent cEl)) of
                  SOME der => (SOME (parseCertDer der) handle SigError _ => NONE)
                | NONE => NONE)
                (Xml.findChildren (xd, {uri = SOME nsDs, localName = "X509Certificate"})))
              (Xml.findChildren (ki, {uri = SOME nsDs, localName = "X509Data"})))

      val xadesOpt = extractXades sigElem
      val signingTime = case xadesOpt of SOME {signingTime = SOME t, ...} => SOME t | _ => NONE
      val signedInfoOpt = Xml.findChild (sigElem, {uri = SOME nsDs, localName = "SignedInfo"})
      val sigValOpt = Xml.findChild (sigElem, {uri = SOME nsDs, localName = "SignatureValue"})
    in
      case (signedInfoOpt, sigValOpt) of
        (SOME si, SOME svEl) =>
          let
            val sigMethodUri =
              case Xml.findChild (si, {uri = SOME nsDs, localName = "SignatureMethod"}) of
                SOME sm => Option.getOpt (Xml.attrVal (sm, "Algorithm"), "")
              | NONE => ""
            val c14nMethodEl = Xml.findChild (si, {uri = SOME nsDs, localName = "CanonicalizationMethod"})
            val c14nUri = case c14nMethodEl of SOME cm => Option.getOpt (Xml.attrVal (cm, "Algorithm"), uriC14n10) | NONE => uriC14n10
            val incPrefs =
              case c14nMethodEl of
                NONE => []
              | SOME cm =>
                  (case List.find (fn ch => #localName (#name ch) = "InclusiveNamespaces") (Xml.childElements cm) of
                     SOME incEl =>
                       (case Xml.attrVal (incEl, "PrefixList") of SOME pl => String.tokens Char.isSpace pl | NONE => [])
                   | NONE => [])
            val sigAlgOpt = parseSigUri sigMethodUri
            val algForInfo = Option.getOpt (sigAlgOpt, RsaSha256)

            val siRefs = Xml.findChildren (si, {uri = SOME nsDs, localName = "Reference"})
            val manifestRefs =
              List.concat (List.map (fn ob =>
                List.concat (List.map (fn mf => Xml.findChildren (mf, {uri = SOME nsDs, localName = "Reference"}))
                  (Xml.findChildren (ob, {uri = SOME nsDs, localName = "Manifest"}))))
                (Xml.findChildren (sigElem, {uri = SOME nsDs, localName = "Object"})))
            val allRefs = siRefs @ manifestRefs
            val refResults = List.map (fn r => verifyReference (sigElem, inheritedNs, resolveUri, customTransforms, r)) allRefs
            val signedUris = List.mapPartial #2 refResults
            val firstBadRef = List.find (fn (st, _) => st <> Valid) refResults

            val status =
              case firstBadRef of
                SOME (badStatus, _) => badStatus
              | NONE =>
                  (case (sigAlgOpt, c14nFormOfUri (c14nUri, incPrefs), Base64.decode (stripWhitespace (Xml.textContent svEl))) of
                     (NONE, _, _) => UnsupportedAlgorithm sigMethodUri
                   | (_, NONE, _) => UnsupportedAlgorithm c14nUri
                   | (_, _, NONE) => MalformedSignature "invalid SignatureValue base64"
                   | (SOME sAlg, SOME c14nForm, SOME sigBytes) =>
                       (case certs of
                          [] => MalformedSignature "no X509Certificate found in KeyInfo"
                        | cert :: _ =>
                            let
                              val siInh = mergeInh (inheritedNs, sigElem)
                              val siBytes = Byte.stringToBytes (Xml.canonicalElement (c14nForm, siInh) si)
                              val ok = verifyBytes (sAlg, #publicKey cert, siBytes, sigBytes)
                            in
                              if ok then Valid else SignatureInvalid "cryptographic signature verification failed"
                            end))
          in
            {signatureId = sigId, algorithm = algForInfo, signingTime = signingTime,
             xades = xadesOpt, signedUris = signedUris, certificates = certs, status = status}
          end
      | _ =>
          {signatureId = sigId, algorithm = RsaSha256, signingTime = signingTime,
           xades = xadesOpt, signedUris = [], certificates = certs,
           status = MalformedSignature "missing SignedInfo or SignatureValue"}
    end

  fun buildXadesObject {signatureId, signingTime, certificateDer, digestAlg} : Xml.element * string =
    let
      val ds = XmlBuild.ns {prefix = SOME "ds", uri = nsDs}
      val xd = XmlBuild.ns {prefix = SOME "xades", uri = nsXades}
      val spId = signatureId ^ "_SignedProperties"
      val certDigB64 = Base64.encode (digestBytes (digestAlg, certificateDer))
      val certInfo = parseCertDer certificateDer
      val objEl =
        #el ds "Object" [#decl ds] [
          #node xd "QualifyingProperties" [#decl xd, XmlBuild.attr ("Target", "#" ^ signatureId)] [
            #node xd "SignedProperties" [XmlBuild.attr ("Id", spId)] [
              #node xd "SignedSignatureProperties" [] [
                #node xd "SigningTime" [] [XmlBuild.txt (CalendarFormat.toRfc3339Utc signingTime)],
                #node xd "SigningCertificate" [] [
                  #node xd "Cert" [] [
                    #node xd "CertDigest" [] [
                      #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", digestUri digestAlg)] [],
                      #node ds "DigestValue" [] [XmlBuild.txt certDigB64]
                    ],
                    #node xd "IssuerSerial" [] [
                      #node ds "X509IssuerName" [] [XmlBuild.txt (#issuer certInfo)],
                      #node ds "X509SerialNumber" [] [XmlBuild.txt "1"]
                    ]
                  ]
                ]
              ]
            ]
          ]
        ]
    in
      (objEl, spId)
    end
end
