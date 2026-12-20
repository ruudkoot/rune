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

  type digest_alg = PkiAlg.hash_alg
  type sig_alg = PkiAlg.sig_alg
  datatype public_key = datatype PkiKey.public_key
  type cert_info = X509.certificate
  datatype private_key = datatype PkiKey.private_key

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

  datatype error_kind =
      ErrMalformedXml
    | ErrMalformedDer
    | ErrMalformedBase64
    | ErrMalformedKey
    | ErrUnsupportedAlgorithm
    | ErrCryptographicFailure
    | ErrReference

  type error_info = {
    kind : error_kind,
    code : string,
    message : string
  }

  exception XmlDsigError of error_info

  fun classifyError (msg : string) : error_info =
    if String.isSubstring "PKCS#8" msg orelse String.isSubstring "PEM" msg orelse String.isSubstring "RSA" msg orelse String.isSubstring "EC" msg orelse String.isSubstring "key" msg then
      {kind = ErrMalformedKey, code = "XMLDSIG-KEY", message = msg}
    else if String.isSubstring "base64" msg then
      {kind = ErrMalformedBase64, code = "XMLDSIG-B64", message = msg}
    else if String.isSubstring "X509" msg orelse String.isSubstring "DER" msg orelse String.isSubstring "certificate" msg then
      {kind = ErrMalformedDer, code = "XMLDSIG-DER", message = msg}
    else if String.isSubstring "unsupported" msg orelse String.isSubstring "Transform" msg then
      {kind = ErrUnsupportedAlgorithm, code = "XMLDSIG-ALG", message = msg}
    else if String.isSubstring "reference" msg orelse String.isSubstring "URI" msg then
      {kind = ErrReference, code = "XMLDSIG-REF", message = msg}
    else if String.isSubstring "signature" msg orelse String.isSubstring "digest" msg then
      {kind = ErrCryptographicFailure, code = "XMLDSIG-CRYPTO", message = msg}
    else
      {kind = ErrMalformedXml, code = "XMLDSIG-ERR", message = msg}

  fun formatError ({kind, code, message} : error_info) : string =
    let
      val k =
        case kind of
          ErrMalformedXml => "MalformedXml"
        | ErrMalformedDer => "MalformedDer"
        | ErrMalformedBase64 => "MalformedBase64"
        | ErrMalformedKey => "MalformedKey"
        | ErrUnsupportedAlgorithm => "UnsupportedAlgorithm"
        | ErrCryptographicFailure => "CryptographicFailure"
        | ErrReference => "ReferenceError"
    in
      "[" ^ code ^ "/" ^ k ^ "] " ^ message
    end

  (* ---- Digest & Algorithm URIs ---- *)

  val uriEnveloped = "http://www.w3.org/2000/09/xmldsig#enveloped-signature"

  fun digestBytes (alg : digest_alg, bv : Word8Vector.vector) : Word8Vector.vector =
    PkiAlg.hashBytes (alg, bv)

  fun digestUri PkiAlg.Sha1 = "http://www.w3.org/2000/09/xmldsig#sha1"
    | digestUri PkiAlg.Sha224 = "http://www.w3.org/2001/04/xmldsig-more#sha224"
    | digestUri PkiAlg.Sha256 = "http://www.w3.org/2001/04/xmlenc#sha256"
    | digestUri PkiAlg.Sha384 = "http://www.w3.org/2001/04/xmldsig-more#sha384"
    | digestUri PkiAlg.Sha512 = "http://www.w3.org/2001/04/xmlenc#sha512"
    | digestUri PkiAlg.Sha3_256 = "http://www.w3.org/2007/05/xmldsig-more#sha3-256"
    | digestUri PkiAlg.Sha3_384 = "http://www.w3.org/2007/05/xmldsig-more#sha3-384"
    | digestUri PkiAlg.Sha3_512 = "http://www.w3.org/2007/05/xmldsig-more#sha3-512"
    | digestUri PkiAlg.Md5 = raise SigError "MD5 is not supported for XMLDSig DigestMethod"

  fun parseDigestUri s =
    case s of
      "http://www.w3.org/2000/09/xmldsig#sha1" => SOME PkiAlg.Sha1
    | "http://www.w3.org/2001/04/xmldsig-more#sha224" => SOME PkiAlg.Sha224
    | "http://www.w3.org/2001/04/xmlenc#sha256" => SOME PkiAlg.Sha256
    | "http://www.w3.org/2001/04/xmldsig-more#sha384" => SOME PkiAlg.Sha384
    | "http://www.w3.org/2001/04/xmlenc#sha512" => SOME PkiAlg.Sha512
    | "http://www.w3.org/2007/05/xmldsig-more#sha3-256" => SOME PkiAlg.Sha3_256
    | "http://www.w3.org/2007/05/xmldsig-more#sha3-384" => SOME PkiAlg.Sha3_384
    | "http://www.w3.org/2007/05/xmldsig-more#sha3-512" => SOME PkiAlg.Sha3_512
    | _ => NONE

  fun sigUri (PkiAlg.RsaPkcs1 PkiAlg.Sha1) = "http://www.w3.org/2000/09/xmldsig#rsa-sha1"
    | sigUri (PkiAlg.RsaPkcs1 PkiAlg.Sha256) = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256"
    | sigUri (PkiAlg.RsaPkcs1 PkiAlg.Sha384) = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha384"
    | sigUri (PkiAlg.RsaPkcs1 PkiAlg.Sha512) = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha512"
    | sigUri (PkiAlg.Ecdsa PkiAlg.Sha256) = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha256"
    | sigUri (PkiAlg.Ecdsa PkiAlg.Sha384) = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha384"
    | sigUri (PkiAlg.Ecdsa PkiAlg.Sha512) = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha512"
    | sigUri (PkiAlg.RsaPss {hash = PkiAlg.Sha256, ...}) = "http://www.w3.org/2007/05/xmldsig-more#sha256-rsa-MGF1"
    | sigUri (PkiAlg.RsaPss {hash = PkiAlg.Sha384, ...}) = "http://www.w3.org/2007/05/xmldsig-more#sha384-rsa-MGF1"
    | sigUri (PkiAlg.RsaPss {hash = PkiAlg.Sha512, ...}) = "http://www.w3.org/2007/05/xmldsig-more#sha512-rsa-MGF1"
    | sigUri PkiAlg.Ed25519 = "http://www.w3.org/2021/04/xmldsig-more#eddsa-ed25519"
    | sigUri PkiAlg.Ed448 = "http://www.w3.org/2021/04/xmldsig-more#eddsa-ed448"
    | sigUri _ = raise SigError "unsupported XMLDSig SignatureMethod algorithm"

  fun parseSigUri s =
    case s of
      "http://www.w3.org/2000/09/xmldsig#rsa-sha1" => SOME (PkiAlg.RsaPkcs1 PkiAlg.Sha1)
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256" => SOME (PkiAlg.RsaPkcs1 PkiAlg.Sha256)
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha384" => SOME (PkiAlg.RsaPkcs1 PkiAlg.Sha384)
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha512" => SOME (PkiAlg.RsaPkcs1 PkiAlg.Sha512)
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha256" => SOME (PkiAlg.Ecdsa PkiAlg.Sha256)
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha384" => SOME (PkiAlg.Ecdsa PkiAlg.Sha384)
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha512" => SOME (PkiAlg.Ecdsa PkiAlg.Sha512)
    | "http://www.w3.org/2007/05/xmldsig-more#sha256-rsa-MGF1" =>
        SOME (PkiAlg.RsaPss {hash = PkiAlg.Sha256, mgfHash = PkiAlg.Sha256, saltLen = 32})
    | "http://www.w3.org/2007/05/xmldsig-more#sha384-rsa-MGF1" =>
        SOME (PkiAlg.RsaPss {hash = PkiAlg.Sha384, mgfHash = PkiAlg.Sha384, saltLen = 48})
    | "http://www.w3.org/2007/05/xmldsig-more#sha512-rsa-MGF1" =>
        SOME (PkiAlg.RsaPss {hash = PkiAlg.Sha512, mgfHash = PkiAlg.Sha512, saltLen = 64})
    | "http://www.w3.org/2021/04/xmldsig-more#eddsa-ed25519" => SOME PkiAlg.Ed25519
    | "http://www.w3.org/2021/04/xmldsig-more#eddsa-ed448" => SOME PkiAlg.Ed448
    | _ => NONE

  fun sigDigestAlg (PkiAlg.RsaPkcs1 h) = h
    | sigDigestAlg (PkiAlg.RsaPss {hash, ...}) = hash
    | sigDigestAlg (PkiAlg.Ecdsa h) = h
    | sigDigestAlg PkiAlg.Ed25519 = PkiAlg.Sha512
    | sigDigestAlg PkiAlg.Ed448 = PkiAlg.Sha512

  fun c14nFormOfUri (uri : string, incPrefs : string list) : Xml.canonical_form option =
    if uri = uriC14n10 then SOME (Xml.W3cC14n1_0 {withComments = false})
    else if uri = uriC14n10Com then SOME (Xml.W3cC14n1_0 {withComments = true})
    else if uri = uriC14n11 then SOME (Xml.W3cC14n1_1 {withComments = false})
    else if uri = uriC14n11Com then SOME (Xml.W3cC14n1_1 {withComments = true})
    else if uri = uriExcC14n then SOME (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = incPrefs})
    else if uri = uriExcC14nCom then SOME (Xml.W3cExcC14n1_0 {withComments = true, inclusivePrefixes = incPrefs})
    else NONE

  (* ---- Bridge to lib/crypto & lib/pki ---- *)

  fun signBytes (alg : sig_alg, priv : private_key, data : Word8Vector.vector) : Word8Vector.vector =
    PkiKey.signRaw CryptoRandom.OsRandom {key = priv, alg = alg, data = data}
    handle PkiConfig.PkiError {message, ...} => raise SigError message
         | CryptoError.CryptoError {message, ...} => raise SigError message
         | CryptoRandom.EntropyUnavailable m => raise SigError m

  fun verifyBytes (alg : sig_alg, pub : public_key, data : Word8Vector.vector, sigBytes : Word8Vector.vector) : bool =
    PkiKey.verifyRaw {key = pub, alg = alg, data = data, sigBytes = sigBytes}

  fun parseCertDer (der : Word8Vector.vector) : cert_info =
    X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) der
    handle PkiConfig.PkiError {message, ...} => raise SigError ("X.509 DER error: " ^ message)

  fun makeSelfSignedCertDer {subjectCn : string, privateKey : private_key} : Word8Vector.vector =
    let
      val sigAlg =
        case privateKey of
          PkiKey.PrivRsa _ => PkiAlg.RsaPkcs1 PkiAlg.Sha256
        | PkiKey.PrivEc {curve = Ec.P521, ...} => PkiAlg.Ecdsa PkiAlg.Sha512
        | PkiKey.PrivEc {curve = Ec.P384, ...} => PkiAlg.Ecdsa PkiAlg.Sha384
        | PkiKey.PrivEc _ => PkiAlg.Ecdsa PkiAlg.Sha256
        | PkiKey.PrivEd25519 _ => PkiAlg.Ed25519
        | PkiKey.PrivEd448 _ => PkiAlg.Ed448
        | _ => raise SigError "unsupported signing key for self-signed certificate"
      val nb = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2026-01-01T00:00:00Z"
      val na = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} "2036-01-01T00:00:00Z"
      val cert = X509Builder.issue CryptoRandom.OsRandom {
        serialNumber = SOME (IntInf.fromInt 1),
        issuer = PkiName.fromCommonName subjectCn,
        issuerKey = privateKey, issuerCert = NONE,
        subject = PkiName.fromCommonName subjectCn,
        subjectPublicKey = PkiKey.publicOf privateKey,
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

  type xades_cert_check = {
    algUri : string option,
    digestBytes : Word8Vector.vector option,
    digestMalformed : bool,
    serialText : string option
  }

  fun inclusivePrefixesOf (el : Xml.element) : string list =
    case List.find (fn ch => #localName (#name ch) = "InclusiveNamespaces") (Xml.childElements el) of
      SOME incEl =>
        (case Xml.attrVal (incEl, "PrefixList") of SOME pl => String.tokens Char.isSpace pl | NONE => [])
    | NONE => []

  fun stripEnveloped (el : Xml.element) : Xml.element =
    let
      fun isSig (e : Xml.element) =
        #localName (#name e) = "Signature"
        andalso (case #uri (#name e) of SOME u => u = nsDs | NONE => false)
      fun stripNode (Xml.Element ch) =
            if isSig ch then NONE else SOME (Xml.Element (stripEl ch))
        | stripNode n = SOME n
      and stripEl (e : Xml.element) : Xml.element =
        {name = #name e, attributes = #attributes e, namespaces = #namespaces e,
         children = List.mapPartial stripNode (#children e)}
    in
      stripEl el
    end

  fun extractXadesFull (sigRoot : Xml.element) : (xades_info * xades_cert_check option) option =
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
                      val (certDigOpt, certCheckOpt) =
                        case Xml.findChild (ssp, {uri = SOME nsXades, localName = "SigningCertificate"}) of
                          NONE => (NONE, NONE)
                        | SOME sc =>
                            (case Xml.findChild (sc, {uri = SOME nsXades, localName = "Cert"}) of
                               NONE => (NONE, SOME {algUri = NONE, digestBytes = NONE, digestMalformed = true, serialText = NONE})
                             | SOME c =>
                                 let
                                   val (algU, digBytes, digBad) =
                                     case Xml.findChild (c, {uri = SOME nsXades, localName = "CertDigest"}) of
                                       NONE => (NONE, NONE, true)
                                     | SOME cd =>
                                         let
                                           val aU =
                                             case Xml.findChild (cd, {uri = SOME nsDs, localName = "DigestMethod"}) of
                                               SOME dm => Xml.attrVal (dm, "Algorithm")
                                             | NONE => NONE
                                           val (db, bad) =
                                             case Xml.findChild (cd, {uri = SOME nsDs, localName = "DigestValue"}) of
                                               NONE => (NONE, true)
                                             | SOME dv =>
                                                 (case Base64.decode (stripWhitespace (Xml.textContent dv)) of
                                                    SOME bs => (SOME bs, false)
                                                  | NONE => (NONE, true))
                                         in (aU, db, bad) end
                                   val serText =
                                     case Xml.findChild (c, {uri = SOME nsXades, localName = "IssuerSerial"}) of
                                       NONE => NONE
                                     | SOME isEl =>
                                         (case Xml.findChild (isEl, {uri = SOME nsDs, localName = "X509SerialNumber"}) of
                                            NONE => NONE
                                          | SOME snEl => SOME (Ascii.trim (Xml.textContent snEl)))
                                 in
                                   (Option.map Hex.encode digBytes,
                                    SOME {algUri = algU, digestBytes = digBytes, digestMalformed = digBad, serialText = serText})
                                 end)
                    in
                      SOME ({signingTime = stOpt, certDigestHex = certDigOpt}, certCheckOpt)
                    end))
    end

  exception UnsupportedTransform of string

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
      fun runHook [] _ = NONE
        | runHook (h :: hs) args =
            (case h args of SOME bs => SOME bs | NONE => runHook hs args)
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
                  (let
                     datatype ref_state = ElemState of Xml.element | OctetState of Word8Vector.vector
                     fun applyIdTransforms (st, []) =
                           (case st of
                              ElemState el => Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, inhNs) el)
                            | OctetState bs => bs)
                       | applyIdTransforms (st, tr :: rest) =
                           let val algUri = Option.getOpt (Xml.attrVal (tr, "Algorithm"), "")
                               val incPrefs = inclusivePrefixesOf tr
                           in
                             if algUri = uriEnveloped then
                               case st of
                                 ElemState el => applyIdTransforms (ElemState (stripEnveloped el), rest)
                               | OctetState bs =>
                                   let val doc = Xml.parseBytes XmlConfig.default bs
                                       val el' = stripEnveloped (#root doc)
                                       val bs' = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, []) el')
                                   in applyIdTransforms (OctetState bs', rest) end
                             else
                               case c14nFormOfUri (algUri, incPrefs) of
                                 SOME form =>
                                   let
                                     val bs' =
                                       case st of
                                         ElemState el => Byte.stringToBytes (Xml.canonicalElement (form, inhNs) el)
                                       | OctetState bs =>
                                           let val doc = Xml.parseBytes XmlConfig.default bs
                                           in Byte.stringToBytes (Xml.canonical form doc) end
                                   in applyIdTransforms (OctetState bs', rest) end
                               | NONE =>
                                   let
                                     val bsIn =
                                       case st of
                                         ElemState el => Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, inhNs) el)
                                       | OctetState bs => bs
                                   in
                                     case runHook customTransforms (algUri, tr, bsIn) of
                                       SOME bs' => applyIdTransforms (OctetState bs', rest)
                                     | NONE => raise UnsupportedTransform algUri
                                   end
                           end
                     val bytes = applyIdTransforms (ElemState targetEl, transforms)
                     val actual = digestBytes (dAlg, bytes)
                   in
                     if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, NONE)
                     else (DigestMismatch {reference = uri}, NONE)
                   end
                   handle UnsupportedTransform u => (UnsupportedAlgorithm ("unsupported Transform: " ^ u), NONE)
                        | _ => (MalformedSignature ("transform failed for '" ^ uri ^ "'"), NONE))
            end
          else
            (case resolveUri uri of
               NONE => (DigestMismatch {reference = uri}, SOME uri)
             | SOME rawBytes =>
                 (let
                    fun applyTransforms (bs : Word8Vector.vector, []) : Word8Vector.vector = bs
                      | applyTransforms (bs, tr :: rest) =
                          let val algUri = Option.getOpt (Xml.attrVal (tr, "Algorithm"), "")
                              val incPrefs = inclusivePrefixesOf tr
                          in
                            case runHook customTransforms (algUri, tr, bs) of
                              SOME bs' => applyTransforms (bs', rest)
                            | NONE =>
                                if algUri = uriEnveloped then
                                  let val doc = Xml.parseBytes XmlConfig.default bs
                                      val el' = stripEnveloped (#root doc)
                                      val bs' = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, []) el')
                                  in applyTransforms (bs', rest) end
                                else
                                  (case c14nFormOfUri (algUri, incPrefs) of
                                     SOME form =>
                                       let val doc = Xml.parseBytes XmlConfig.default bs
                                       in applyTransforms (Byte.stringToBytes (Xml.canonical form doc), rest) end
                                   | NONE => raise UnsupportedTransform algUri)
                          end
                    val finalBytes = applyTransforms (rawBytes, transforms)
                    val actual = digestBytes (dAlg, finalBytes)
                  in
                    if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, SOME uri)
                    else (DigestMismatch {reference = uri}, SOME uri)
                  end
                  handle UnsupportedTransform u => (UnsupportedAlgorithm ("unsupported Transform: " ^ u), SOME uri)
                       | _ => (MalformedSignature ("transform failed for '" ^ uri ^ "'"), SOME uri)))
    end

  fun verifySignatureElement {sigElem, inheritedNs, resolveUri, customTransforms} : verify_result =
    let
      val sigId = Xml.attrVal (sigElem, "Id")
      datatype cert_parse = CertsOk of cert_info list | CertsBad of string
      val certParse =
        case Xml.findChild (sigElem, {uri = SOME nsDs, localName = "KeyInfo"}) of
          NONE => CertsOk []
        | SOME ki =>
            let
              val xds = Xml.findChildren (ki, {uri = SOME nsDs, localName = "X509Data"})
              fun parseAll ([], acc) = CertsOk (List.rev acc)
                | parseAll (cEl :: rest, acc) =
                    (case Base64.decode (stripWhitespace (Xml.textContent cEl)) of
                       NONE => CertsBad "invalid X509Certificate base64"
                     | SOME der =>
                         (parseAll (rest, parseCertDer der :: acc)
                          handle SigError msg => CertsBad msg))
              val certEls = List.concat (List.map (fn xd =>
                Xml.findChildren (xd, {uri = SOME nsDs, localName = "X509Certificate"})) xds)
            in
              parseAll (certEls, [])
            end
      val certs = case certParse of CertsOk cs => cs | CertsBad _ => []

      val (xadesOpt, xadesCheckOpt) =
        case extractXadesFull sigElem of
          NONE => (NONE, NONE)
        | SOME (xi, chk) => (SOME xi, chk)
      val signingTime = case xadesOpt of SOME {signingTime = SOME t, ...} => SOME t | _ => NONE
      val signedInfoOpt = Xml.findChild (sigElem, {uri = SOME nsDs, localName = "SignedInfo"})
      val sigValOpt = Xml.findChild (sigElem, {uri = SOME nsDs, localName = "SignatureValue"})

      fun verifyEmbeddedCerts (cert :: rest) =
            let
              val selfOk =
                if X509.isSelfIssued cert then
                  if X509.verifySignature {cert = cert, issuerKey = #publicKey cert} then NONE
                  else SOME (SignatureInvalid "self-issued X509Certificate signature invalid")
                else NONE
              fun checkLinks ([], _) = NONE
                | checkLinks ([_], _) = NONE
                | checkLinks (c :: iss :: more, ()) =
                    if PkiName.equal (#issuer c, #subject iss) then
                      if X509.verifySignature {cert = c, issuerKey = #publicKey iss} then
                        checkLinks (iss :: more, ())
                      else SOME (SignatureInvalid "embedded X509Certificate chain signature invalid")
                    else checkLinks (iss :: more, ())
            in
              case selfOk of
                SOME e => SOME e
              | NONE => checkLinks (cert :: rest, ())
            end
        | verifyEmbeddedCerts [] = NONE

      fun checkXadesCert (cert : cert_info) : verify_status option =
        case xadesCheckOpt of
          NONE => NONE
        | SOME {digestMalformed = true, ...} =>
            SOME (MalformedSignature "malformed XAdES SigningCertificate CertDigest")
        | SOME {algUri = NONE, ...} =>
            SOME (MalformedSignature "missing XAdES SigningCertificate DigestMethod")
        | SOME {algUri = SOME aU, digestBytes = SOME expDig, serialText, ...} =>
            (case parseDigestUri aU of
               NONE => SOME (UnsupportedAlgorithm ("unsupported XAdES SigningCertificate DigestMethod: " ^ aU))
             | SOME dAlg =>
                 let
                   val actual = digestBytes (dAlg, #rawDer cert)
                 in
                   if not (ConstantTime.equalBytes (actual, expDig)) then
                     SOME (SignatureInvalid "XAdES SigningCertificate CertDigest mismatch")
                   else
                     case serialText of
                       NONE => NONE
                     | SOME st =>
                         if st = IntInf.toString (#serialNumber cert) then NONE
                         else SOME (SignatureInvalid "XAdES SigningCertificate X509SerialNumber mismatch")
                 end)
        | SOME {digestBytes = NONE, ...} =>
            SOME (MalformedSignature "missing XAdES SigningCertificate DigestValue")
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
              | SOME cm => inclusivePrefixesOf cm
            val sigAlgOpt = parseSigUri sigMethodUri
            val algForInfo = Option.getOpt (sigAlgOpt, PkiAlg.RsaPkcs1 PkiAlg.Sha256)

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
              case certParse of
                CertsBad msg => MalformedSignature msg
              | CertsOk _ =>
                  (case firstBadRef of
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
                                 (case verifyEmbeddedCerts certs of
                                    SOME errSt => errSt
                                  | NONE =>
                                      (case checkXadesCert cert of
                                         SOME errSt => errSt
                                       | NONE =>
                                           let
                                             val siInh = mergeInh (inheritedNs, sigElem)
                                             val siBytes = Byte.stringToBytes (Xml.canonicalElement (c14nForm, siInh) si)
                                             val ok = verifyBytes (sAlg, #publicKey cert, siBytes, sigBytes)
                                           in
                                             if ok then Valid else SignatureInvalid "cryptographic signature verification failed"
                                           end)))))
          in
            {signatureId = sigId, algorithm = algForInfo, signingTime = signingTime,
             xades = xadesOpt, signedUris = signedUris, certificates = certs, status = status}
          end
      | _ =>
          {signatureId = sigId, algorithm = PkiAlg.RsaPkcs1 PkiAlg.Sha256, signingTime = signingTime,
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
      val issuerStr = PkiName.toRfc4514 (#issuer certInfo)
      val serialStr = IntInf.toString (#serialNumber certInfo)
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
                      #node ds "X509IssuerName" [] [XmlBuild.txt issuerStr],
                      #node ds "X509SerialNumber" [] [XmlBuild.txt serialStr]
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
