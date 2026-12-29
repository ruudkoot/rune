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

  val maxTransformsPerRef = 16
  val maxReferences = 16384
  val maxCertificates = 32

  val xmlParseCfg : XmlConfig.config =
    XmlConfig.withLimits {
      maxInputBytes = SOME (16 * 1024 * 1024),
      maxElementDepth = SOME 256,
      maxEntityDepth = SOME 8,
      maxEntityExpansions = SOME 1024,
      maxExpandedBytes = SOME (16 * 1024 * 1024),
      maxAttributes = SOME 2048,
      maxTokenBytes = SOME (16 * 1024 * 1024),
      maxDtdStates = SOME 2048
    } XmlConfig.default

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

  datatype trust_policy =
      EmbeddedKeyInfo
    | ExplicitKey of public_key
    | TrustAnchors of {
        trustStore : PkiTrustStore.store,
        verifyTime : DateTime.instant
      }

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

  fun isMd5SigAlg (PkiAlg.RsaPkcs1 PkiAlg.Md5) = true
    | isMd5SigAlg (PkiAlg.RsaPss {hash = PkiAlg.Md5, ...}) = true
    | isMd5SigAlg (PkiAlg.RsaPss {mgfHash = PkiAlg.Md5, ...}) = true
    | isMd5SigAlg (PkiAlg.Ecdsa PkiAlg.Md5) = true
    | isMd5SigAlg _ = false

  fun signBytes (alg : sig_alg, priv : private_key, data : Word8Vector.vector) : Word8Vector.vector =
    if isMd5SigAlg alg then raise SigError "MD5 is not supported for XMLDSig SignatureMethod"
    else
      PkiKey.signRaw CryptoRandom.OsRandom {key = priv, alg = alg, data = data}
      handle PkiConfig.PkiError {message, ...} => raise SigError message
           | CryptoError.CryptoError {message, ...} => raise SigError message
           | CryptoRandom.EntropyUnavailable m => raise SigError m

  fun verifyBytes (alg : sig_alg, pub : public_key, data : Word8Vector.vector, sigBytes : Word8Vector.vector) : bool =
    if isMd5SigAlg alg then false
    else PkiKey.verifyRaw {key = pub, alg = alg, data = data, sigBytes = sigBytes}

  fun parseCertDer (der : Word8Vector.vector) : cert_info =
    X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) der
    handle PkiConfig.PkiError {message, ...} => raise SigError ("X.509 DER error: " ^ message)

  fun makeSelfSignedCertDer {subjectCn : string, privateKey : private_key} : Word8Vector.vector =
    (let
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
     in #rawDer cert end)
    handle PkiConfig.PkiError {message, ...} => raise SigError message
         | CryptoError.CryptoError {message, ...} => raise SigError message
         | CryptoRandom.EntropyUnavailable m => raise SigError m

  (* ---- XMLDSig + XAdES-BES Element Verification & Builder ---- *)

  fun stripWhitespace s =
    String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode s))

  fun mergeInh (parent : (string option * string) list, el : Xml.element) : (string option * string) list =
    List.foldl (fn ({prefix, uri}, acc) =>
      let val f = List.filter (fn (p', _) => p' <> prefix) acc
      in if uri = "" then f else (prefix, uri) :: f end) parent (#namespaces el)

  fun idAttrsOf (e : Xml.element) : string list =
    List.mapPartial (fn opt => opt) [
      Xml.attrVal (e, "Id"),
      Xml.attrVal (e, "ID"),
      Xml.attrValQ (e, {uri = SOME XmlName.xmlNamespace, localName = "id"})
    ]

  fun mergeSortStrings (xs : string list) : string list =
    let
      fun split ([], a, b) = (a, b)
        | split (x :: rest, a, b) = split (rest, b, x :: a)
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xr, y :: yr) =
            if x <= y then x :: merge (xr, y :: yr)
            else y :: merge (x :: xr, yr)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], [])
            in merge (sort l, sort r) end
    in sort xs end

  (* Reject duplicate or empty ID attributes anywhere inside <ds:Signature> (XSW defense). *)
  fun checkUniqueIds (root : Xml.element) : string option =
    let
      fun collect (e : Xml.element, acc : string list) : string list =
        let val acc1 = idAttrsOf e @ acc
        in
          List.foldl (fn (Xml.Element ch, a) => collect (ch, a) | (_, a) => a) acc1 (#children e)
        end
      val allIds = collect (root, [])
      fun findAdjDup [] = NONE
        | findAdjDup [_] = NONE
        | findAdjDup (a :: b :: rest) =
            if a = b then SOME ("duplicate ID attribute '" ^ a ^ "' in Signature")
            else findAdjDup (b :: rest)
    in
      if List.exists (fn s => s = "") allIds then
        SOME "empty ID attribute in Signature"
      else
        findAdjDup (mergeSortStrings allIds)
    end

  datatype id_lookup =
      IdNotFound
    | IdFound of Xml.element * (string option * string) list
    | IdDuplicate

  fun findElemById (root : Xml.element, rootInh : (string option * string) list, targetId : string) : id_lookup =
    let
      fun search (inh : (string option * string) list, e : Xml.element, acc) =
        let
          val ids = idAttrsOf e
          val acc1 =
            if List.exists (fn id => id = targetId) ids then (e, inh) :: acc
            else acc
          val childInh = mergeInh (inh, e)
        in
          List.foldl (fn (Xml.Element ch, a) => search (childInh, ch, a) | (_, a) => a) acc1 (#children e)
        end
    in
      case search (rootInh, root, []) of
        [] => IdNotFound
      | [hit] => IdFound hit
      | _ => IdDuplicate
    end

  fun isValidFragmentId (id : string) : bool =
    String.size id > 0
    andalso not (CharVector.exists (fn c => Char.isSpace c orelse c = #"(" orelse c = #")" orelse c = #"/" orelse c = #"#") id)

  type xades_cert_check = {
    algUri : string option,
    digestBytes : Word8Vector.vector option,
    digestMalformed : bool,
    serialText : string option
  }

  fun inclusivePrefixesOf (el : Xml.element) : string list =
    case List.find (fn ch =>
           #uri (#name ch) = SOME uriExcC14n
           andalso #localName (#name ch) = "InclusiveNamespaces")
         (Xml.childElements el) of
      SOME incEl =>
        (case Xml.attrVal (incEl, "PrefixList") of SOME pl => String.tokens Char.isSpace pl | NONE => [])
    | NONE => []

  exception AmbiguousEnveloped

  (* W3C XMLDSig 1.1 section 6.6.4: strip ONLY the specific enclosing <ds:Signature>
     being verified, never unrelated sibling or countersignature <ds:Signature> elements. *)
  fun stripEnvelopedFor (sigElem : Xml.element, sigCanon : string, initInh : (string option * string) list, el : Xml.element) : Xml.element =
    let
      val matched = ref 0
      fun isThisSig (inh : (string option * string) list, e : Xml.element) : bool =
        #localName (#name e) = "Signature"
        andalso #uri (#name e) = SOME nsDs
        andalso (e = sigElem
                 orelse Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, inh) e = sigCanon)
      fun stripNode (inh : (string option * string) list) (Xml.Element ch) =
            if isThisSig (inh, ch) then
              (matched := !matched + 1;
               if !matched > 1 then raise AmbiguousEnveloped else NONE)
            else SOME (Xml.Element (stripEl (inh, ch)))
        | stripNode _ n = SOME n
      and stripEl (inh : (string option * string) list, e : Xml.element) : Xml.element =
        let val childInh = mergeInh (inh, e)
        in
          {name = #name e, attributes = #attributes e, namespaces = #namespaces e,
           children = List.mapPartial (stripNode childInh) (#children e)}
        end
    in
      stripEl (initInh, el)
    end

  fun extractXadesFromSp (sp : Xml.element) : (xades_info * xades_cert_check option) option =
    case Xml.findChild (sp, {uri = SOME nsXades, localName = "SignedSignatureProperties"}) of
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
        end

  fun isPureC14nTransforms (transforms : Xml.element list) : bool =
    List.all (fn tr =>
      case Xml.attrVal (tr, "Algorithm") of
        SOME u => isSome (c14nFormOfUri (u, []))
      | NONE => false) transforms

  exception UnsupportedTransform of string

  fun verifyReference (sigRoot : Xml.element, sigCanon : string, rootInh : (string option * string) list,
                       resolveUri : string -> Word8Vector.vector option,
                       customTransforms : transform_hook list,
                       refElem : Xml.element) : verify_status * string option * (Xml.element * bool) option =
    let
      val uri = Option.getOpt (Xml.attrVal (refElem, "URI"), "")
      val dmEls = Xml.findChildren (refElem, {uri = SOME nsDs, localName = "DigestMethod"})
      val dvEls = Xml.findChildren (refElem, {uri = SOME nsDs, localName = "DigestValue"})
      val tsEls = Xml.findChildren (refElem, {uri = SOME nsDs, localName = "Transforms"})
      fun runHook [] _ = NONE
        | runHook (h :: hs) args =
            (case h args of SOME bs => SOME bs | NONE => runHook hs args)
      fun applyExternal (rawBytes : Word8Vector.vector, transforms : Xml.element list, dAlg : digest_alg, expectedDigest : Word8Vector.vector) =
        (let
           datatype ext_state = DocState of Xml.document | OctetState of Word8Vector.vector
           fun docWithRoot (doc : Xml.document, newRoot : Xml.element) : Xml.document = {
             version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
             baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
             root = newRoot, epilog = #epilog doc
           }
           fun toOctets (OctetState bs) = bs
             | toOctets (DocState doc) = Byte.stringToBytes (Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) doc)
           fun toDoc (DocState doc) = doc
             | toDoc (OctetState bs) = Xml.parseBytes xmlParseCfg bs
           fun applyTransforms (st : ext_state, []) : Word8Vector.vector = toOctets st
             | applyTransforms (st, tr :: rest) =
                 let
                   val algUri = Option.getOpt (Xml.attrVal (tr, "Algorithm"), "")
                   val incPrefs = inclusivePrefixesOf tr
                 in
                   if algUri = uriEnveloped then
                     let
                       val doc = toDoc st
                       val el' = stripEnvelopedFor (sigRoot, sigCanon, [], #root doc)
                     in applyTransforms (DocState (docWithRoot (doc, el')), rest) end
                   else
                     case c14nFormOfUri (algUri, incPrefs) of
                       SOME form =>
                         let val doc = toDoc st
                         in applyTransforms (OctetState (Byte.stringToBytes (Xml.canonical form doc)), rest) end
                     | NONE =>
                         (case runHook customTransforms (algUri, tr, toOctets st) of
                            SOME bs' => applyTransforms (OctetState bs', rest)
                          | NONE => raise UnsupportedTransform algUri)
                 end
           val finalBytes = applyTransforms (OctetState rawBytes, transforms)
           val actual = digestBytes (dAlg, finalBytes)
         in
           if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, SOME uri, NONE)
           else (DigestMismatch {reference = uri}, SOME uri, NONE)
         end
         handle UnsupportedTransform u => (UnsupportedAlgorithm ("unsupported Transform: " ^ u), SOME uri, NONE)
              | AmbiguousEnveloped => (MalformedSignature "ambiguous duplicate Signature element in enveloped-signature transform", SOME uri, NONE)
              | _ => (MalformedSignature ("transform failed for '" ^ uri ^ "'"), SOME uri, NONE))
    in
      case (dmEls, dvEls, tsEls) of
        ([dm], [dv], tsList) =>
          if length tsList > 1 then
            (MalformedSignature ("multiple Transforms elements on reference '" ^ uri ^ "'"), NONE, NONE)
          else
            let
              val transforms =
                case tsList of
                  [] => []
                | [ts] => Xml.findChildren (ts, {uri = SOME nsDs, localName = "Transform"})
                | _ => []
            in
              if length transforms > maxTransformsPerRef then
                (MalformedSignature ("too many transforms on reference '" ^ uri ^ "'"), NONE, NONE)
              else
                case (Option.mapPartial parseDigestUri (Xml.attrVal (dm, "Algorithm")),
                      Base64.decode (stripWhitespace (Xml.textContent dv))) of
                  (NONE, _) => (UnsupportedAlgorithm ("unsupported DigestMethod on reference '" ^ uri ^ "'"), NONE, NONE)
                | (_, NONE) => (MalformedSignature ("invalid DigestValue base64 on reference '" ^ uri ^ "'"), NONE, NONE)
                | (SOME dAlg, SOME expectedDigest) =>
                    if String.size uri > 0 andalso String.sub (uri, 0) = #"#" then
                      if String.isPrefix "#xpointer(" uri then
                        (UnsupportedAlgorithm ("unsupported XPointer reference '" ^ uri ^ "'"), NONE, NONE)
                      else
                        let val id = String.extract (uri, 1, NONE)
                        in
                          if not (isValidFragmentId id) then
                            (MalformedSignature ("invalid fragment reference '" ^ uri ^ "'"), NONE, NONE)
                          else
                            case findElemById (sigRoot, rootInh, id) of
                              IdDuplicate => (MalformedSignature ("duplicate ID '" ^ id ^ "' in Signature"), NONE, NONE)
                            | IdNotFound =>
                                (case resolveUri uri of
                                   NONE => (DigestMismatch {reference = uri}, NONE, NONE)
                                 | SOME rawBytes => applyExternal (rawBytes, transforms, dAlg, expectedDigest))
                            | IdFound (targetEl, inhNs) =>
                                (let
                                   datatype ref_state = ElemState of Xml.element | OctetState of Word8Vector.vector
                                   fun applyIdTransforms (st, []) =
                                         (case st of
                                            ElemState el => Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, inhNs) el)
                                          | OctetState bs => bs)
                                     | applyIdTransforms (st, tr :: rest) =
                                         let
                                           val algUri = Option.getOpt (Xml.attrVal (tr, "Algorithm"), "")
                                           val incPrefs = inclusivePrefixesOf tr
                                         in
                                           if algUri = uriEnveloped then
                                             case st of
                                               ElemState el => applyIdTransforms (ElemState (stripEnvelopedFor (sigRoot, sigCanon, inhNs, el)), rest)
                                             | OctetState bs =>
                                                 let
                                                   val doc = Xml.parseBytes xmlParseCfg bs
                                                   val el' = stripEnvelopedFor (sigRoot, sigCanon, [], #root doc)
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
                                                         let val doc = Xml.parseBytes xmlParseCfg bs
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
                                   if ConstantTime.equalBytes (actual, expectedDigest) then
                                     (Valid, NONE, SOME (targetEl, isPureC14nTransforms transforms))
                                   else (DigestMismatch {reference = uri}, NONE, NONE)
                                 end
                                 handle UnsupportedTransform u => (UnsupportedAlgorithm ("unsupported Transform: " ^ u), NONE, NONE)
                                      | AmbiguousEnveloped => (MalformedSignature "ambiguous duplicate Signature element in enveloped-signature transform", NONE, NONE)
                                      | _ => (MalformedSignature ("transform failed for '" ^ uri ^ "'"), NONE, NONE))
                        end
                    else
                      (case resolveUri uri of
                         NONE => (DigestMismatch {reference = uri}, SOME uri, NONE)
                       | SOME rawBytes => applyExternal (rawBytes, transforms, dAlg, expectedDigest))
            end
      | _ => (MalformedSignature ("missing or duplicate DigestMethod/DigestValue on reference '" ^ uri ^ "'"), NONE, NONE)
    end

  fun verifySignatureElementWith {sigElem, inheritedNs, resolveUri, customTransforms, trustPolicy} : verify_result =
    let
      val sigId =
        case Xml.attrVal (sigElem, "Id") of
          SOME s => SOME s
        | NONE =>
            (case Xml.attrVal (sigElem, "ID") of
               SOME s => SOME s
             | NONE => Xml.attrValQ (sigElem, {uri = SOME XmlName.xmlNamespace, localName = "id"}))
      val sigCanon = Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, inheritedNs) sigElem

      datatype cert_parse = CertsOk of cert_info list | CertsBad of string
      val kiEls = Xml.findChildren (sigElem, {uri = SOME nsDs, localName = "KeyInfo"})
      val certParse =
        case kiEls of
          [] => CertsOk []
        | [ki] =>
            let
              val xds = Xml.findChildren (ki, {uri = SOME nsDs, localName = "X509Data"})
              val certEls = List.concat (List.map (fn xd =>
                Xml.findChildren (xd, {uri = SOME nsDs, localName = "X509Certificate"})) xds)
              fun parseAll ([], acc) = CertsOk (List.rev acc)
                | parseAll (cEl :: rest, acc) =
                    (case Base64.decode (stripWhitespace (Xml.textContent cEl)) of
                       NONE => CertsBad "invalid X509Certificate base64"
                     | SOME der =>
                         (parseAll (rest, parseCertDer der :: acc)
                          handle SigError msg => CertsBad msg))
            in
              if length certEls > maxCertificates then CertsBad "too many X509Certificate elements in KeyInfo"
              else parseAll (certEls, [])
            end
        | _ => CertsBad "multiple KeyInfo elements in Signature"
      val certs = case certParse of CertsOk cs => cs | CertsBad _ => []

      val siEls = Xml.findChildren (sigElem, {uri = SOME nsDs, localName = "SignedInfo"})
      val svEls = Xml.findChildren (sigElem, {uri = SOME nsDs, localName = "SignatureValue"})

      fun verifyEmbeddedCerts (allCerts : cert_info list) : verify_status option =
        let
          fun checkOne [] = NONE
            | checkOne (c :: rest) =
                if X509.isSelfIssued c then
                  if X509.verifySignature {cert = c, issuerKey = #publicKey c} then checkOne rest
                  else SOME (SignatureInvalid "self-issued X509Certificate signature invalid")
                else
                  let
                    val issuers = List.filter (fn cand =>
                      #rawDer cand <> #rawDer c andalso PkiName.equal (#issuer c, #subject cand)) allCerts
                  in
                    if null issuers then checkOne rest
                    else if List.exists (fn iss => X509.verifySignature {cert = c, issuerKey = #publicKey iss}) issuers then
                      checkOne rest
                    else SOME (SignatureInvalid "embedded X509Certificate chain signature invalid")
                  end
        in checkOne allCerts end

      fun checkXadesCert (xadesCheckOpt : xades_cert_check option, cert : cert_info) : verify_status option =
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

      datatype key_check = KeyErr of verify_status | KeyOk of public_key

      fun checkTrustAndPickKey (xadesCheckOpt : xades_cert_check option) : key_check =
        case trustPolicy of
          EmbeddedKeyInfo =>
            (case certs of
               [] => KeyErr (MalformedSignature "no X509Certificate found in KeyInfo")
             | cert :: _ =>
                 (case verifyEmbeddedCerts certs of
                    SOME errSt => KeyErr errSt
                  | NONE =>
                      (case checkXadesCert (xadesCheckOpt, cert) of
                         SOME errSt => KeyErr errSt
                       | NONE => KeyOk (#publicKey cert))))
        | ExplicitKey pubKey =>
            (case certs of
               [] =>
                 if isSome xadesCheckOpt then
                   KeyErr (SignatureInvalid "XAdES SigningCertificate requires matching X509Certificate")
                 else KeyOk pubKey
             | cert :: _ =>
                 if not (PkiKey.equalPublic (#publicKey cert, pubKey)) then
                   KeyErr (SignatureInvalid "KeyInfo certificate public key does not match explicit verification key")
                 else
                   (case verifyEmbeddedCerts certs of
                      SOME errSt => KeyErr errSt
                    | NONE =>
                        (case checkXadesCert (xadesCheckOpt, cert) of
                           SOME errSt => KeyErr errSt
                         | NONE => KeyOk pubKey)))
        | TrustAnchors {trustStore, verifyTime} =>
            (case certs of
               [] => KeyErr (MalformedSignature "no X509Certificate found in KeyInfo for TrustAnchors verification")
             | cert :: inters =>
                 let
                   val baseOpts = PkiVerify.defaultPkixOptions {trustStore = trustStore, verifyTime = verifyTime}
                   val opts : PkiVerify.verify_options = {
                     profile = #profile baseOpts,
                     verifyTime = #verifyTime baseOpts,
                     trustStore = #trustStore baseOpts,
                     intermediates = inters,
                     requiredEku = #requiredEku baseOpts,
                     host = #host baseOpts,
                     allowCommonNameFallback = #allowCommonNameFallback baseOpts,
                     minRsaBits = #minRsaBits baseOpts,
                     allowSha1 = #allowSha1 baseOpts,
                     requireCtScts = #requireCtScts baseOpts,
                     ctLogs = #ctLogs baseOpts,
                     stapledOcsp = #stapledOcsp baseOpts,
                     tlsSctList = #tlsSctList baseOpts,
                     crls = #crls baseOpts,
                     revocationMode = #revocationMode baseOpts,
                     fetchCrl = #fetchCrl baseOpts,
                     fetchOcsp = #fetchOcsp baseOpts,
                     spkiPinsSha256 = #spkiPinsSha256 baseOpts,
                     initialPolicySet = #initialPolicySet baseOpts,
                     requireExplicitPolicy = #requireExplicitPolicy baseOpts,
                     inhibitPolicyMapping = #inhibitPolicyMapping baseOpts,
                     inhibitAnyPolicy = #inhibitAnyPolicy baseOpts,
                     limits = #limits baseOpts
                   }
                   val vRes = PkiVerify.verify opts cert
                 in
                   if not (#valid vRes) then
                     let val msg = case #errors vRes of e :: _ => #message e | [] => "certificate chain not trusted"
                     in KeyErr (SignatureInvalid ("certificate trust verification failed: " ^ msg)) end
                   else
                     (case checkXadesCert (xadesCheckOpt, cert) of
                        SOME errSt => KeyErr errSt
                      | NONE => KeyOk (#publicKey cert))
                 end)
    in
      case checkUniqueIds sigElem of
        SOME dupMsg =>
          {signatureId = sigId, algorithm = PkiAlg.RsaPkcs1 PkiAlg.Sha256, signingTime = NONE,
           xades = NONE, signedUris = [], certificates = certs,
           status = MalformedSignature dupMsg}
      | NONE =>
          (case (siEls, svEls) of
             ([si], [svEl]) =>
               let
                 val smEls = Xml.findChildren (si, {uri = SOME nsDs, localName = "SignatureMethod"})
                 val cmEls = Xml.findChildren (si, {uri = SOME nsDs, localName = "CanonicalizationMethod"})
                 val (sigMethodUri, sigMethodErrOpt) =
                   case smEls of
                     [sm] =>
                       (case Xml.attrVal (sm, "Algorithm") of
                          NONE => ("", SOME (MalformedSignature "SignatureMethod missing Algorithm attribute"))
                        | SOME u =>
                            if null (Xml.childElements sm) then (u, NONE)
                            else (u, SOME (UnsupportedAlgorithm ("unexpected parameters inside SignatureMethod: " ^ u))))
                   | [] => ("", SOME (MalformedSignature "SignedInfo missing SignatureMethod"))
                   | _ => ("", SOME (MalformedSignature "SignedInfo contains duplicate SignatureMethod"))
                 val (c14nUri, incPrefs, c14nErrOpt) =
                   case cmEls of
                     [cm] =>
                       (case Xml.attrVal (cm, "Algorithm") of
                          NONE => ("", [], SOME (MalformedSignature "CanonicalizationMethod missing Algorithm attribute"))
                        | SOME u => (u, inclusivePrefixesOf cm, NONE))
                   | [] => ("", [], SOME (MalformedSignature "SignedInfo missing CanonicalizationMethod"))
                   | _ => ("", [], SOME (MalformedSignature "SignedInfo contains duplicate CanonicalizationMethod"))
                 val sigAlgOpt = parseSigUri sigMethodUri
                 val algForInfo = Option.getOpt (sigAlgOpt, PkiAlg.RsaPkcs1 PkiAlg.Sha256)

                 val siRefs = Xml.findChildren (si, {uri = SOME nsDs, localName = "Reference"})
                 val siRefCountErr =
                   if null siRefs then SOME (MalformedSignature "SignedInfo must contain at least one Reference")
                   else if length siRefs > maxReferences then SOME (MalformedSignature "SignedInfo exceeds maximum Reference count")
                   else NONE

                 val siResults =
                   if isSome siRefCountErr then []
                   else List.map (fn r => verifyReference (sigElem, sigCanon, inheritedNs, resolveUri, customTransforms, r)) siRefs

                 (* Only follow <ds:Manifest> elements cryptographically covered by SignedInfo! *)
                 val signedTargets = List.mapPartial #3 siResults
                 val signedManifests =
                   List.concat (List.map (fn (el, isPure) =>
                     if not isPure then []
                     else if #uri (#name el) = SOME nsDs andalso #localName (#name el) = "Manifest" then [el]
                     else if #uri (#name el) = SOME nsDs andalso #localName (#name el) = "Object" then
                       Xml.findChildren (el, {uri = SOME nsDs, localName = "Manifest"})
                     else []) signedTargets)
                 val manifestRefs =
                   List.concat (List.map (fn mf => Xml.findChildren (mf, {uri = SOME nsDs, localName = "Reference"})) signedManifests)
                 val totalRefCountErr =
                   if isSome siRefCountErr then siRefCountErr
                   else if length siRefs + length manifestRefs > maxReferences then
                     SOME (MalformedSignature "Manifest exceeds maximum Reference count")
                   else NONE
                 val manifestResults =
                   if isSome totalRefCountErr then []
                   else List.map (fn r => verifyReference (sigElem, sigCanon, inheritedNs, resolveUri, customTransforms, r)) manifestRefs

                 val allRefResults = siResults @ manifestResults
                 val signedUris = List.mapPartial #2 allRefResults
                 val firstBadRef = List.find (fn (st, _, _) => st <> Valid) allRefResults

                 (* Collect XAdES SignedProperties and enforce that it is cryptographically covered by SignedInfo! *)
                 val allXadesSps =
                   List.concat (List.map (fn ob =>
                     List.concat (List.map (fn qp =>
                       List.map (fn sp => (ob, qp, sp))
                         (Xml.findChildren (qp, {uri = SOME nsXades, localName = "SignedProperties"})))
                       (Xml.findChildren (ob, {uri = SOME nsXades, localName = "QualifyingProperties"}))))
                     (Xml.findChildren (sigElem, {uri = SOME nsDs, localName = "Object"})))
                 fun isCoveredBySignedInfo (el : Xml.element) : bool =
                   List.exists (fn (tgt, isPure) => isPure andalso tgt = el) signedTargets
                 val (xadesOpt, xadesCheckOpt, xadesStructErrOpt) =
                   case allXadesSps of
                     [] => (NONE, NONE, NONE)
                   | [(ob, qp, sp)] =>
                       let
                         val targetErr =
                           case (Xml.attrVal (qp, "Target"), sigId) of
                             (SOME tgt, SOME sid) =>
                               if tgt = "#" ^ sid then NONE
                               else SOME (MalformedSignature "XAdES QualifyingProperties Target does not match Signature Id")
                           | _ => NONE
                         val covered =
                           isCoveredBySignedInfo sp
                           orelse isCoveredBySignedInfo qp
                           orelse isCoveredBySignedInfo ob
                         val covErr =
                           if covered then NONE
                           else SOME (MalformedSignature "XAdES SignedProperties is not covered by SignedInfo Reference")
                         val (xiOpt, chkOpt) =
                           case extractXadesFromSp sp of
                             NONE => (NONE, NONE)
                           | SOME (xi, chk) => (SOME xi, chk)
                         val errOpt = case targetErr of SOME e => SOME e | NONE => covErr
                       in
                         if isSome errOpt then (NONE, NONE, errOpt)
                         else (xiOpt, chkOpt, NONE)
                       end
                   | _ => (NONE, NONE, SOME (MalformedSignature "multiple XAdES SignedProperties elements in Signature"))
                 val signingTime = case xadesOpt of SOME {signingTime = SOME t, ...} => SOME t | _ => NONE

                 val status =
                   case certParse of
                     CertsBad msg => MalformedSignature msg
                   | CertsOk _ =>
                       (case c14nErrOpt of
                          SOME e => e
                        | NONE =>
                            (case sigMethodErrOpt of
                               SOME e => e
                             | NONE =>
                                 (case totalRefCountErr of
                                    SOME e => e
                                  | NONE =>
                                      (case firstBadRef of
                                         SOME (badStatus, _, _) => badStatus
                                       | NONE =>
                                           (case xadesStructErrOpt of
                                              SOME e => e
                                            | NONE =>
                                                (case (sigAlgOpt, c14nFormOfUri (c14nUri, incPrefs), Base64.decode (stripWhitespace (Xml.textContent svEl))) of
                                                   (NONE, _, _) => UnsupportedAlgorithm sigMethodUri
                                                 | (_, NONE, _) => UnsupportedAlgorithm c14nUri
                                                 | (_, _, NONE) => MalformedSignature "invalid SignatureValue base64"
                                                 | (SOME sAlg, SOME c14nForm, SOME sigBytes) =>
                                                     if Word8Vector.length sigBytes = 0 then
                                                       MalformedSignature "empty SignatureValue"
                                                     else
                                                       (case checkTrustAndPickKey xadesCheckOpt of
                                                          KeyErr errSt => errSt
                                                        | KeyOk verifyPubKey =>
                                                            let
                                                              val siInh = mergeInh (inheritedNs, sigElem)
                                                              val siBytes = Byte.stringToBytes (Xml.canonicalElement (c14nForm, siInh) si)
                                                              val ok = verifyBytes (sAlg, verifyPubKey, siBytes, sigBytes)
                                                            in
                                                              if ok then Valid else SignatureInvalid "cryptographic signature verification failed"
                                                            end)))))))
               in
                 {signatureId = sigId, algorithm = algForInfo, signingTime = signingTime,
                  xades = xadesOpt, signedUris = if status = Valid then signedUris else [], certificates = certs, status = status}
               end
           | _ =>
               {signatureId = sigId, algorithm = PkiAlg.RsaPkcs1 PkiAlg.Sha256, signingTime = NONE,
                xades = NONE, signedUris = [], certificates = certs,
                status = MalformedSignature "missing or duplicate SignedInfo or SignatureValue"})
    end

  fun verifySignatureElement {sigElem, inheritedNs, resolveUri, customTransforms} : verify_result =
    verifySignatureElementWith {
      sigElem = sigElem, inheritedNs = inheritedNs,
      resolveUri = resolveUri, customTransforms = customTransforms,
      trustPolicy = EmbeddedKeyInfo
    }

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
