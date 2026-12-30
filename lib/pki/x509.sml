(* X509: RFC 5280 X.509 v1/v2/v3 certificate parser, inspector, and verbatim-DER
   signature verifier (docs/plans/lib/pki.md, M7).

   Implements: X509 *)
structure X509 :> X509 =
struct
  type certificate = {
    version : int,
    serialNumber : IntInf.int,
    signatureAlgorithm : PkiAlg.sig_alg,
    issuer : PkiName.name,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    subject : PkiName.name,
    publicKey : PkiKey.public_key,
    extensions : X509Ext.extension list,
    signatureBytes : Word8Vector.vector,
    rawDer : Word8Vector.vector,
    tbsDer : Word8Vector.vector,
    rawSpkiDer : Word8Vector.vector
  }

  val fail = PkiAsn1.fail

  fun parseTimeTlv (cfg : Asn1Config.config, tlv : Asn1.tlv) : DateTime.instant =
    case (Asn1.fromTlv cfg tlv handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TIME", message)) of
      Asn1.UtcTime u => Asn1Time.utcTimeToInstant u
    | Asn1.GeneralizedTime g =>
        (case Asn1Time.generalizedTimeToInstant g of
           SOME inst => inst
         | NONE => fail (PkiConfig.MalformedDer, "PKI-TIME", "GeneralizedTime in X.509 must be UTC"))
    | _ => fail (PkiConfig.MalformedDer, "PKI-TIME", "X.509 Validity time must be UTCTime or GeneralizedTime")

  fun parseDerWith (policy : PkiConfig.parse_policy, lim : PkiConfig.limits) (der : Word8Vector.vector) : certificate =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes lim then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-CERT-SIZE", "certificate exceeds maxCertBytes")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (policy, lim)
      val doc = Asn1Doc.parseBytes cfg der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CERT-DER", message)
      val rootTlv = Asn1Doc.toTlv doc
      val (tbsTlv, outerAlgTlv, sigBsTlv) =
        case rootTlv of
          Asn1.TlvConstructed {tag, children = [t0, t1, t2]} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then (t0, t1, t2)
            else fail (PkiConfig.MalformedDer, "PKI-CERT", "Certificate must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CERT", "Certificate must be SEQUENCE { tbsCertificate, signatureAlgorithm, signatureValue }")

      val tbsDer =
        case Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0]) of
          SOME b => b
        | NONE => Asn1.encodeTlvDer tbsTlv

      val outerSigAlg = PkiAlg.parseSigAlgId policy outerAlgTlv

      val sigBytes =
        case sigBsTlv of
          Asn1.TlvPrimitive {tag, bytes} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 3 andalso Word8Vector.length bytes >= 1 then
              if Word8Vector.sub (bytes, 0) <> 0w0 then
                fail (PkiConfig.MalformedDer, "PKI-CERT-SIGBITS", "signature BIT STRING has non-zero unused bits")
              else Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
            else fail (PkiConfig.MalformedDer, "PKI-CERT-SIGBITS", "signatureValue must be BIT STRING")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CERT-SIGBITS", "signatureValue must be primitive BIT STRING")

      val tbsChildren =
        case tbsTlv of
          Asn1.TlvConstructed {tag, children} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then children
            else fail (PkiConfig.MalformedDer, "PKI-TBS", "TBSCertificate must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-TBS", "TBSCertificate must be constructed SEQUENCE")

      (* Check optional [0] EXPLICIT Version *)
      val (version, idx0, rest0) =
        case tbsChildren of
          Asn1.TlvConstructed {tag, children = [vTlv]} :: r =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
              (case (Asn1.fromTlv cfg vTlv
                     handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-VER", message)) of
                 Asn1.Integer v =>
                   let val vi = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-VER", "invalid X.509 version", 0, 2, v) + 1
                   in
                     if policy = PkiConfig.StrictDer andalso vi = 1 then
                       fail (PkiConfig.MalformedDer, "PKI-VER-DEFAULT", "v1 version must be omitted in DER")
                     else (vi, 1, r)
                   end
               | _ => fail (PkiConfig.MalformedDer, "PKI-VER", "version must be INTEGER"))
            else (1, 0, tbsChildren)
        | _ => (1, 0, tbsChildren)

      val (serTlv, tbsAlgTlv, issTlv, valTlv, subjTlv, spkiTlv, optTail) =
        case rest0 of
          t0 :: t1 :: t2 :: t3 :: t4 :: t5 :: tail => (t0, t1, t2, t3, t4, t5, tail)
        | _ => fail (PkiConfig.MalformedDer, "PKI-TBS-FIELDS", "TBSCertificate missing mandatory fields")

      val serial =
        case (Asn1.fromTlv cfg serTlv handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-SERIAL", message)) of
          Asn1.Integer n => n
        | _ => fail (PkiConfig.MalformedDer, "PKI-SERIAL", "serialNumber must be INTEGER")

      val tbsSigAlg = PkiAlg.parseSigAlgId policy tbsAlgTlv
      (* RFC 5280 section 4.1.1.2: outer signatureAlgorithm MUST match TBSCertificate.signature! *)
      val () =
        if outerSigAlg <> tbsSigAlg orelse not (Asn1.equalTlv (outerAlgTlv, tbsAlgTlv)) then
          fail (PkiConfig.MalformedDer, "PKI-ALG-MISMATCH", "outer signatureAlgorithm does not match TBSCertificate.signature")
        else ()

      val rawIssOpt = Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0, Asn1Path.Index (idx0 + 2)])
      val issuer = PkiName.parseTlv (issTlv, rawIssOpt)

      val (notBefore, notAfter) =
        case valTlv of
          Asn1.TlvConstructed {tag, children = [nbTlv, naTlv]} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then
              (parseTimeTlv (cfg, nbTlv), parseTimeTlv (cfg, naTlv))
            else fail (PkiConfig.MalformedDer, "PKI-VALIDITY", "Validity must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-VALIDITY", "Validity must be SEQUENCE { notBefore, notAfter }")

      val rawSubjOpt = Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0, Asn1Path.Index (idx0 + 4)])
      val subject = PkiName.parseTlv (subjTlv, rawSubjOpt)

      val rawSpkiDer =
        case Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0, Asn1Path.Index (idx0 + 5)]) of
          SOME b => b
        | NONE => Asn1.encodeTlvDer spkiTlv
      val pubKey = PkiKey.parseSpkiTlv lim spkiTlv

      (* Parse optional issuerUniqueID [1], subjectUniqueID [2], extensions [3] in strict order with no duplicates *)
      val extsRef = ref ([] : X509Ext.extension list)
      val lastOptTag = ref 0
      val () = List.app (fn t =>
        case t of
          Asn1.TlvConstructed {tag, children = [extsSeq]} =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 3 then
              if !lastOptTag >= 3 then
                fail (PkiConfig.MalformedDer, "PKI-TBS-EXT-DUP", "duplicate extensions block in TBSCertificate")
              else if version < 3 then
                fail (PkiConfig.MalformedDer, "PKI-V1-EXT", "extensions are only permitted in X.509 v3 certificates")
              else (lastOptTag := 3; extsRef := X509Ext.parseExtensions {maxExtensions = #maxExtensions lim} extsSeq)
            else fail (PkiConfig.MalformedDer, "PKI-TBS-OPT", "unexpected constructed optional field in TBSCertificate")
        | Asn1.TlvPrimitive {tag, ...} =>
            if #tagClass tag = Asn1Tag.Context then
              case PkiAsn1.tagNumber tag of
                SOME 1 =>
                  if !lastOptTag >= 1 then fail (PkiConfig.MalformedDer, "PKI-TBS-UID-ORDER", "duplicate or out-of-order issuerUniqueID")
                  else if version < 2 then fail (PkiConfig.MalformedDer, "PKI-V1-UID", "uniqueIDs require X.509 v2 or v3")
                  else lastOptTag := 1
              | SOME 2 =>
                  if !lastOptTag >= 2 then fail (PkiConfig.MalformedDer, "PKI-TBS-UID-ORDER", "duplicate or out-of-order subjectUniqueID")
                  else if version < 2 then fail (PkiConfig.MalformedDer, "PKI-V1-UID", "uniqueIDs require X.509 v2 or v3")
                  else lastOptTag := 2
              | _ => fail (PkiConfig.MalformedDer, "PKI-TBS-OPT", "unexpected optional field in TBSCertificate")
            else fail (PkiConfig.MalformedDer, "PKI-TBS-OPT", "unexpected trailing field in TBSCertificate")
        | _ => fail (PkiConfig.MalformedDer, "PKI-TBS-OPT", "malformed optional field in TBSCertificate")) optTail
    in
      {
        version = version, serialNumber = serial, signatureAlgorithm = outerSigAlg,
        issuer = issuer, notBefore = notBefore, notAfter = notAfter,
        subject = subject, publicKey = pubKey, extensions = !extsRef,
        signatureBytes = sigBytes, rawDer = der, tbsDer = tbsDer, rawSpkiDer = rawSpkiDer
      }
    end

  fun parseDer der = parseDerWith (PkiConfig.StrictDer, PkiConfig.defaultLimits) der

  fun pemCfgFor (policy, lim) =
    let val base = PkiConfig.asn1ConfigFor (policy, lim)
    in
      case policy of
        PkiConfig.StrictDer => Asn1Config.withPemMode Asn1Config.PemStrict base
      | PkiConfig.WebPkiCompat => Asn1Config.withPemMode Asn1Config.PemLenient base
    end

  fun parsePemWith (policy, lim) pem =
    let
      val blk = Asn1.parsePemWith (pemCfgFor (policy, lim)) pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-CERT-PEM", message)
    in
      if #label blk = "CERTIFICATE" orelse #label blk = "X509 CERTIFICATE" orelse #label blk = "TRUSTED CERTIFICATE" then
        parseDerWith (policy, lim) (#bytes blk)
      else fail (PkiConfig.MalformedPem, "PKI-CERT-PEM", "expected CERTIFICATE PEM block, got '" ^ #label blk ^ "'")
    end

  fun parsePem pem = parsePemWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) pem

  fun parsePemBundleWith (policy, lim) pem =
    let
      val blks = Asn1.parsePemAll (pemCfgFor (policy, lim)) pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-BUNDLE-PEM", message)
    in
      List.mapPartial (fn b =>
        if #label b = "CERTIFICATE" orelse #label b = "X509 CERTIFICATE" orelse #label b = "TRUSTED CERTIFICATE" then
          SOME (parseDerWith (policy, lim) (#bytes b))
        else NONE) blks
    end

  fun parsePemBundle pem = parsePemBundleWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) pem
  fun encodePem (c : certificate) = Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = #rawDer c}

  fun fingerprintSha256 (c : certificate) = Sha256.digest (#rawDer c)
  fun fingerprintSha1 (c : certificate) = Sha1.digest (#rawDer c)
  fun spkiSha256 (c : certificate) = Sha256.digest (#rawSpkiDer c)

  fun findExtension (c : certificate, oid : Asn1Oid.oid) =
    List.find (fn e => #oid e = oid) (#extensions c)

  fun basicConstraints c =
    case findExtension (c, PkiOid.extBasicConstraints) of
      SOME {parsed = X509Ext.ExtBasicConstraints bc, ...} => SOME bc
    | _ => NONE

  fun keyUsage c =
    case findExtension (c, PkiOid.extKeyUsage) of
      SOME {parsed = X509Ext.ExtKeyUsage ku, ...} => SOME ku
    | _ => NONE

  fun extKeyUsage c =
    case findExtension (c, PkiOid.extExtKeyUsage) of
      SOME {parsed = X509Ext.ExtExtKeyUsage oids, ...} => SOME oids
    | _ => NONE

  fun subjectAltNames c =
    case findExtension (c, PkiOid.extSubjectAltName) of
      SOME {parsed = X509Ext.ExtSubjectAltName gns, ...} => gns
    | _ => []

  fun subjectKeyId c =
    case findExtension (c, PkiOid.extSubjectKeyId) of
      SOME {parsed = X509Ext.ExtSubjectKeyId bs, ...} => SOME bs
    | _ => NONE

  fun authorityKeyId c =
    case findExtension (c, PkiOid.extAuthorityKeyId) of
      SOME {parsed = X509Ext.ExtAuthorityKeyId aki, ...} => SOME aki
    | _ => NONE

  fun nameConstraints c =
    case findExtension (c, PkiOid.extNameConstraints) of
      SOME {parsed = X509Ext.ExtNameConstraints nc, ...} => SOME nc
    | _ => NONE

  fun ocspUrls c =
    case findExtension (c, PkiOid.extAuthorityInfoAccess) of
      SOME {parsed = X509Ext.ExtAuthorityInfoAccess ads, ...} =>
        List.mapPartial (fn {accessMethod, accessLocation} =>
          if accessMethod = PkiOid.adOcsp then
            (case accessLocation of PkiName.GnUri u => SOME u | _ => NONE)
          else NONE) ads
    | _ => []

  fun crlUrls c =
    case findExtension (c, PkiOid.extCrlDistPoints) of
      SOME {parsed = X509Ext.ExtCrlDistPoints dps, ...} =>
        List.concat (List.map (fn {fullNames, ...} =>
          List.mapPartial (fn PkiName.GnUri u => SOME u | _ => NONE) fullNames) dps)
    | _ => []

  fun isCa c =
    case basicConstraints c of
      SOME {isCa = true, ...} => true
    | _ => false

  fun isSelfIssued c = PkiName.equal (#issuer c, #subject c)

  fun verifySignature {cert, issuerKey} =
    PkiKey.verify {
      key = issuerKey,
      alg = #signatureAlgorithm cert,
      data = #tbsDer cert,
      sigBytes = #signatureBytes cert
    }

  fun isSelfSigned c = isSelfIssued c andalso verifySignature {cert = c, issuerKey = #publicKey c}

  fun isValidAt (c : certificate, t : DateTime.instant) : bool =
    DateTime.compareInstant (#notBefore c, t) <> GREATER
    andalso DateTime.compareInstant (t, #notAfter c) <> GREATER

  fun isRsaPssPublicKey (c : certificate) : bool =
    (case Asn1.parseTlvDer (#rawSpkiDer c) of
       Asn1.TlvConstructed {children = Asn1.TlvConstructed {children = Asn1.TlvPrimitive {tag, bytes} :: _, ...} :: _, ...} =>
         #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6
         andalso Asn1Oid.decodeContent bytes = PkiOid.rsassaPss
     | _ => false)
    handle _ => false

  fun toPretty (c : certificate) : unit Pretty.doc =
    let
      val fp = Hex.encode (fingerprintSha256 c)
      val lines = [
        "X.509 v" ^ Int.toString (#version c) ^ " Certificate",
        "  Serial:    " ^ IntInf.toString (#serialNumber c),
        "  SigAlg:    " ^ PkiAlg.sigAlgToString (#signatureAlgorithm c),
        "  Issuer:    " ^ PkiName.toRfc4514 (#issuer c),
        "  Subject:   " ^ PkiName.toRfc4514 (#subject c),
        "  NotBefore: " ^ CalendarFormat.toRfc3339Utc (#notBefore c),
        "  NotAfter:  " ^ CalendarFormat.toRfc3339Utc (#notAfter c),
        "  KeyBits:   " ^ Int.toString (PkiKey.keyBits (#publicKey c)),
        "  IsCA:      " ^ Bool.toString (isCa c),
        "  SHA-256:   " ^ fp
      ]
    in Pretty.text (String.concatWith "\n" lines) end
end
