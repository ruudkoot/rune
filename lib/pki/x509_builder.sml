(* X509Builder: Declarative RFC 5280 / WebPKI X.509 v3 certificate builder and
   mini-CA (docs/plans/lib/pki.md, M9).

   Implements: X509_BUILDER *)
structure X509Builder :> X509_BUILDER =
struct
  type cert_spec = {
    serialNumber : IntInf.int option,
    issuer : PkiName.name,
    issuerKey : PkiKey.private_key,
    issuerCert : X509.certificate option,
    subject : PkiName.name,
    subjectPublicKey : PkiKey.public_key,
    sigAlg : PkiAlg.sig_alg,
    notBefore : DateTime.instant,
    notAfter : DateTime.instant,
    extensions : X509Ext.extension list
  }

  fun encodeTimeTlv (inst : DateTime.instant) : Asn1.tlv =
    let val {year, ...} = CivilDate.toYmd (#date (Asn1Time.generalizedTimeFromInstant inst))
    in
      if year >= 1950 andalso year <= 2049 then
        Asn1.toTlv Asn1Config.der (Asn1.UtcTime (Asn1Time.utcTimeFromInstant inst))
      else
        Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst))
    end

  fun randomSerial (rng : CryptoRandom.source) : IntInf.int =
    let
      val raw = CryptoRandom.bytes rng 16
      val pos = Word8Vector.tabulate (16, fn i =>
        if i = 0 then Word8.orb (Word8.andb (Word8Vector.sub (raw, 0), 0wx7F), 0w1) else Word8Vector.sub (raw, i))
    in BigIntCrypto.os2ip pos end

  fun hasExt (oid : Asn1Oid.oid, exts : X509Ext.extension list) : bool =
    List.exists (fn e => #oid e = oid) exts

  fun issue (rng : CryptoRandom.source) (spec : cert_spec) : X509.certificate =
    let
      val serial = case #serialNumber spec of SOME s => s | NONE => randomSerial rng
      val exts0 = #extensions spec
      val skiExt =
        if hasExt (PkiOid.extSubjectKeyId, exts0) then []
        else [X509Ext.make {critical = false, value = X509Ext.ExtSubjectKeyId (PkiKey.subjectKeyIdSha1 (#subjectPublicKey spec))}]
      val akiExt =
        if hasExt (PkiOid.extAuthorityKeyId, exts0) then []
        else
          let
            val kid =
              case #issuerCert spec of
                SOME ic => Option.getOpt (X509.subjectKeyId ic, PkiKey.subjectKeyIdSha1 (#publicKey ic))
              | NONE => PkiKey.subjectKeyIdSha1 (PkiKey.publicOf (#issuerKey spec))
          in [X509Ext.make {critical = false, value = X509Ext.ExtAuthorityKeyId {keyIdentifier = SOME kid, authorityCertIssuer = [], authorityCertSerialNumber = NONE}}] end
      val allExts = exts0 @ skiExt @ akiExt
      val tbsTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt 2))]},
          Asn1.toTlv Asn1Config.der (Asn1.Integer serial),
          PkiAlg.encodeSigAlgId (#sigAlg spec),
          PkiName.toTlv (#issuer spec),
          Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [encodeTimeTlv (#notBefore spec), encodeTimeTlv (#notAfter spec)]},
          PkiName.toTlv (#subject spec),
          PkiKey.encodeSpkiTlv (#subjectPublicKey spec),
          Asn1.TlvConstructed {tag = Asn1Tag.context (true, 3), children = [X509Ext.encodeExtensions allExts]}
        ]
      }
      val tbsDer = Asn1.encodeTlvDer tbsTlv
      val sigBytes = PkiKey.sign rng {key = #issuerKey spec, alg = #sigAlg spec, data = tbsDer}
      val rawDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          tbsTlv,
          PkiAlg.encodeSigAlgId (#sigAlg spec),
          Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], sigBytes]}
        ]
      })
    in X509.parseDerWith (PkiConfig.StrictDer, PkiConfig.defaultLimits) rawDer end

  val caKu : X509Ext.key_usage = {
    digitalSignature = true, contentCommitment = false, keyEncipherment = false,
    dataEncipherment = false, keyAgreement = false, keyCertSign = true,
    cRLSign = true, encipherOnly = false, decipherOnly = false
  }

  val tlsLeafKu : X509Ext.key_usage = {
    digitalSignature = true, contentCommitment = false, keyEncipherment = true,
    dataEncipherment = false, keyAgreement = false, keyCertSign = false,
    cRLSign = false, encipherOnly = false, decipherOnly = false
  }

  fun issueRootCa rng {subject, key, sigAlg, notBefore, notAfter, pathLenConstraint, extraExtensions} =
    issue rng {
      serialNumber = NONE, issuer = subject, issuerKey = key, issuerCert = NONE,
      subject = subject, subjectPublicKey = PkiKey.publicOf key, sigAlg = sigAlg,
      notBefore = notBefore, notAfter = notAfter,
      extensions = [
        X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = true, pathLenConstraint = pathLenConstraint}},
        X509Ext.make {critical = true, value = X509Ext.ExtKeyUsage caKu}
      ] @ extraExtensions
    }

  fun issueIntermediateCa rng {issuerCert, issuerKey, subject, subjectPublicKey, sigAlg, notBefore, notAfter, pathLenConstraint, nameConstraints, extraExtensions} =
    let
      val ncPart = case nameConstraints of SOME nc => [X509Ext.make {critical = true, value = X509Ext.ExtNameConstraints nc}] | NONE => []
    in
      issue rng {
        serialNumber = NONE, issuer = #subject issuerCert, issuerKey = issuerKey, issuerCert = SOME issuerCert,
        subject = subject, subjectPublicKey = subjectPublicKey, sigAlg = sigAlg,
        notBefore = notBefore, notAfter = notAfter,
        extensions = [
          X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = true, pathLenConstraint = pathLenConstraint}},
          X509Ext.make {critical = true, value = X509Ext.ExtKeyUsage caKu}
        ] @ ncPart @ extraExtensions
      }
    end

  fun issueTlsServer rng {issuerCert, issuerKey, subject, subjectPublicKey, sigAlg, notBefore, notAfter, dnsNames, ipAddresses, extraExtensions} =
    let
      val sans = List.map PkiName.GnDnsName dnsNames @ List.map PkiName.GnIpAddress ipAddresses
      val sanExt = if null sans then [] else [X509Ext.make {critical = false, value = X509Ext.ExtSubjectAltName sans}]
    in
      issue rng {
        serialNumber = NONE, issuer = #subject issuerCert, issuerKey = issuerKey, issuerCert = SOME issuerCert,
        subject = subject, subjectPublicKey = subjectPublicKey, sigAlg = sigAlg,
        notBefore = notBefore, notAfter = notAfter,
        extensions = [
          X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = false, pathLenConstraint = NONE}},
          X509Ext.make {critical = true, value = X509Ext.ExtKeyUsage tlsLeafKu},
          X509Ext.make {critical = false, value = X509Ext.ExtExtKeyUsage [PkiOid.ekuServerAuth]}
        ] @ sanExt @ extraExtensions
      }
    end

  fun issueTlsClient rng {issuerCert, issuerKey, subject, subjectPublicKey, sigAlg, notBefore, notAfter, sans, extraExtensions} =
    let
      val sanExt = if null sans then [] else [X509Ext.make {critical = false, value = X509Ext.ExtSubjectAltName sans}]
    in
      issue rng {
        serialNumber = NONE, issuer = #subject issuerCert, issuerKey = issuerKey, issuerCert = SOME issuerCert,
        subject = subject, subjectPublicKey = subjectPublicKey, sigAlg = sigAlg,
        notBefore = notBefore, notAfter = notAfter,
        extensions = [
          X509Ext.make {critical = true, value = X509Ext.ExtBasicConstraints {isCa = false, pathLenConstraint = NONE}},
          X509Ext.make {critical = true, value = X509Ext.ExtKeyUsage tlsLeafKu},
          X509Ext.make {critical = false, value = X509Ext.ExtExtKeyUsage [PkiOid.ekuClientAuth]}
        ] @ sanExt @ extraExtensions
      }
    end

  fun issueFromCsr rng {csr, issuerCert, issuerKey, sigAlg, notBefore, notAfter, extraExtensions} =
    if not (X509Csr.verifyPop csr) then
      raise PkiConfig.PkiError {kind = PkiConfig.BadSignature, code = "PKI-CSR-POP", message = "CSR Proof-of-Possession signature is invalid"}
    else
      let
        val reqOids = List.map #oid (#requestedExtensions csr)
        val extraFiltered = List.filter (fn e => not (List.exists (fn o' => o' = #oid e) reqOids)) extraExtensions
      in
        issue rng {
          serialNumber = NONE, issuer = #subject issuerCert, issuerKey = issuerKey, issuerCert = SOME issuerCert,
          subject = #subject csr, subjectPublicKey = #publicKey csr, sigAlg = sigAlg,
          notBefore = notBefore, notAfter = notAfter,
          extensions = #requestedExtensions csr @ extraFiltered
        }
      end
end
