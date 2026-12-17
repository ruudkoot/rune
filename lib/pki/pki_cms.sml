(* PkiCms: RFC 5652 Cryptographic Message Syntax (CMS / PKCS#7) SignedData,
   .p7b cert bundles, and EnvelopedData (docs/plans/lib/pki.md, M10).

   Implements: PKI_CMS *)
structure PkiCms :> PKI_CMS =
struct
  type signed_data_info = {
    contentType : Asn1Oid.oid,
    content : Word8Vector.vector option,
    certificates : X509.certificate list,
    signerCert : X509.certificate option,
    signingTime : DateTime.instant option,
    signatureValid : bool
  }

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}
  fun oidTlv oid = Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}
  fun octTlv bs = Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}
  fun intTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt n))
  fun intInfTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer n)
  val nullTlv = Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}

  fun collectOctetBytes (Asn1.TlvPrimitive {bytes, ...}) = bytes
    | collectOctetBytes (Asn1.TlvConstructed {children, ...}) = Word8Vector.concat (List.map collectOctetBytes children)

  fun hashOfSigAlg alg =
    case alg of
      PkiAlg.RsaPkcs1 h => h
    | PkiAlg.RsaPss {hash, ...} => hash
    | PkiAlg.Ecdsa h => h
    | PkiAlg.Ed25519 => PkiAlg.Sha512
    | PkiAlg.Ed448 => PkiAlg.Sha512

  fun sortDerSet (tlvs : Asn1.tlv list) : Asn1.tlv list =
    let
      val pairs = List.map (fn t => (Asn1.encodeTlvDer t, t)) tlvs
      val sorted = ListSort.sort (fn ((a, _), (b, _)) => Word8Vector.collate Word8.compare (a, b)) pairs
    in List.map #2 sorted end

  fun signData rng {contentType, content, detached, signerCert, signerKey, sigAlg, extraCerts, signingTime} : Word8Vector.vector =
    let
      val hAlg = hashOfSigAlg sigAlg
      val msgDigest = PkiAlg.hashBytes (hAlg, content)
      val attrCt = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.attrContentType, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [oidTlv contentType]}]}
      val attrMd = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.attrMessageDigest, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [octTlv msgDigest]}]}
      val attrSt =
        case signingTime of
          NONE => []
        | SOME t =>
            [Asn1.TlvConstructed {
              tag = Asn1Tag.sequenceTag,
              children = [oidTlv PkiOid.attrSigningTime, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [Asn1.toTlv Asn1Config.der (Asn1.UtcTime (Asn1Time.utcTimeFromInstant t))]}]
            }]
      val sortedAttrs = sortDerSet (attrCt :: attrMd :: attrSt)
      (* RFC 5652 section 5.4: sign EXPLICIT SET OF Attribute DER (tag 0x31), encode in SignerInfo with IMPLICIT [0] (tag 0xA0)! *)
      val signedAttrsForSig = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = sortedAttrs})
      val sigBytes = PkiKey.sign rng {key = signerKey, alg = sigAlg, data = signedAttrsForSig}

      val sid = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [PkiName.toTlv (#issuer signerCert), intInfTlv (#serialNumber signerCert)]
      }
      val sigAlgTlv =
        case sigAlg of
          PkiAlg.RsaPkcs1 _ => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.rsaEncryption, nullTlv]}
        | _ => PkiAlg.encodeSigAlgId sigAlg
      val signerInfo = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          intTlv 1, sid, PkiAlg.encodeHashAlgId hAlg,
          Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = sortedAttrs},
          sigAlgTlv, octTlv sigBytes
        ]
      }
      val eciContent = if detached then [] else [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [octTlv content]}]
      val encapCi = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = oidTlv contentType :: eciContent}
      val allCerts = signerCert :: extraCerts
      val certsTlv = Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = List.map (fn c => Asn1.parseTlvDer (#rawDer c)) allCerts}
      val sdTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          intTlv (if contentType = PkiOid.cmsData then 1 else 3),
          Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [PkiAlg.encodeHashAlgId hAlg]},
          encapCi, certsTlv,
          Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [signerInfo]}
        ]
      }
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.cmsSignedData, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [sdTlv]}]
      })
    end

  fun verifySignedData {cmsDer, detachedContent, extraCerts} : signed_data_info =
    let
      val root = Asn1.parseTlvWith Asn1Config.ber cmsDer
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CMS", message)
      val sdChildren =
        case root of
          Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, Asn1.TlvConstructed {children = [Asn1.TlvConstructed {children, ...}], ...}], ...} =>
            if Asn1Oid.decodeContent ob = PkiOid.cmsSignedData then children
            else fail (PkiConfig.MalformedDer, "PKI-CMS", "ContentInfo is not SignedData")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS", "malformed CMS ContentInfo")
      val (encapCi, rest0) =
        case sdChildren of _ :: _ :: eci :: r => (eci, r) | _ => fail (PkiConfig.MalformedDer, "PKI-CMS", "malformed SignedData")
      val (contentType, attachedContent) =
        case encapCi of
          Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}], ...} => (Asn1Oid.decodeContent ob, NONE)
        | Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, Asn1.TlvConstructed {children = [oct], ...}], ...} =>
            (Asn1Oid.decodeContent ob, SOME (collectOctetBytes oct))
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ECI", "malformed EncapsulatedContentInfo")
      val certsRef = ref ([] : X509.certificate list)
      val siListRef = ref ([] : Asn1.tlv list)
      val () = List.app (fn ch =>
        case ch of
          Asn1.TlvConstructed {tag, children} =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
              certsRef := List.mapPartial (fn ct => SOME (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (Asn1.encodeTlvDer ct)) handle _ => NONE) children
            else if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 17 then
              siListRef := children
            else ()
        | _ => ()) rest0
      val allCerts = !certsRef @ extraCerts
      val contentToHash = case detachedContent of SOME b => SOME b | NONE => attachedContent
    in
      case !siListRef of
        [] => {contentType = contentType, content = attachedContent, certificates = !certsRef, signerCert = NONE, signingTime = NONE, signatureValid = false}
      | (Asn1.TlvConstructed {children = _ :: sidTlv :: digAlgTlv :: restSi, ...}) :: _ =>
          let
            val hAlg = PkiAlg.parseHashAlgId digAlgTlv
            val (signedAttrsOpt, sigAlgTlv, sigBytes) =
              case restSi of
                (sa as Asn1.TlvConstructed {tag, ...}) :: saAlg :: Asn1.TlvPrimitive {bytes = sb, ...} :: _ =>
                  if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then (SOME sa, saAlg, sb)
                  else fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "malformed SignerInfo")
              | saAlg :: Asn1.TlvPrimitive {bytes = sb, ...} :: _ => (NONE, saAlg, sb)
              | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "malformed SignerInfo fields")
            val signerCertOpt =
              case sidTlv of
                Asn1.TlvConstructed {children = [issTlv, serTlv], ...} =>
                  let
                    val iss = PkiName.parseTlv (issTlv, NONE)
                    val ser = case Asn1.fromTlv Asn1Config.ber serTlv of Asn1.Integer n => n | _ => IntInf.fromInt ~1
                  in List.find (fn c => PkiName.equal (#issuer c, iss) andalso #serialNumber c = ser) allCerts end
              | Asn1.TlvPrimitive {tag, bytes = skid} =>
                  if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
                    List.find (fn c => X509.subjectKeyId c = SOME skid) allCerts
                  else NONE
              | _ => NONE
            (* Resolve signature algorithm (handles both rsaEncryption + digestAlg and full sigAlg OIDs!) *)
            val sigAlg =
              case sigAlgTlv of
                Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = ob, ...} :: _, ...} =>
                  let val oid = Asn1Oid.decodeContent ob
                  in
                    if oid = PkiOid.rsaEncryption then PkiAlg.RsaPkcs1 hAlg
                    else PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat sigAlgTlv
                  end
              | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-SIGALG", "malformed SignerInfo signatureAlgorithm")

            val (sigOk, stOpt) =
              case (signerCertOpt, contentToHash) of
                (SOME sc, SOME payload) =>
                  (case signedAttrsOpt of
                     NONE =>
                       (PkiKey.verify {key = #publicKey sc, alg = sigAlg, data = payload, sigBytes = sigBytes}, NONE)
                   | SOME (Asn1.TlvConstructed {children = attrs, ...}) =>
                       let
                         val mdRef = ref (NONE : Word8Vector.vector option)
                         val stRef = ref (NONE : DateTime.instant option)
                         val () = List.app (fn a =>
                           case a of
                             Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ao, ...}, Asn1.TlvConstructed {children = av :: _, ...}], ...} =>
                               let val oid = Asn1Oid.decodeContent ao
                               in
                                 if oid = PkiOid.attrMessageDigest then mdRef := SOME (collectOctetBytes av)
                                 else if oid = PkiOid.attrSigningTime then
                                   (case Asn1.fromTlv Asn1Config.ber av of
                                      Asn1.UtcTime u => stRef := SOME (Asn1Time.utcTimeToInstant u)
                                    | Asn1.GeneralizedTime g => stRef := Asn1Time.generalizedTimeToInstant g
                                    | _ => ())
                                 else ()
                               end
                           | _ => ()) attrs
                         val mdOk =
                           case !mdRef of
                             SOME expMd => ConstantTime.equalBytes (PkiAlg.hashBytes (hAlg, payload), expMd)
                           | NONE => false
                         val toVerify = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = attrs})
                         val vOk = mdOk andalso PkiKey.verify {key = #publicKey sc, alg = sigAlg, data = toVerify, sigBytes = sigBytes}
                       in (vOk, !stRef) end
                   | SOME _ => (false, NONE))
              | _ => (false, NONE)
          in
            {contentType = contentType, content = attachedContent, certificates = !certsRef,
             signerCert = signerCertOpt, signingTime = stOpt, signatureValid = sigOk}
          end
      | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "malformed SignerInfo")
    end

  fun encodeCertsOnly (certs : X509.certificate list) : Word8Vector.vector =
    let
      val encapCi = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.cmsData]}
      val certsTlv = Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = List.map (fn c => Asn1.parseTlvDer (#rawDer c)) certs}
      val sdTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [intTlv 1, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = []}, encapCi, certsTlv, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = []}]
      }
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.cmsSignedData, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [sdTlv]}]
      })
    end

  fun parseCertsOnly der = #certificates (verifySignedData {cmsDer = der, detachedContent = NONE, extraCerts = []})

  fun encryptEnvelopedData rng {recipientCert, plaintext} : Word8Vector.vector =
    let
      val rsaPub = case #publicKey recipientCert of PkiKey.PubRsa r => r | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-ENV", "EnvelopedData requires RSA recipient certificate")
      val cek = CryptoRandom.bytes rng 32
      val iv = CryptoRandom.bytes rng 16
      val ct = Aes.cbcEncryptPkcs7 {key = Aes.expandKey cek, iv = iv, data = plaintext}
      val encKey = Rsa.encryptPkcs1v15 rng {key = rsaPub, plaintext = cek}
      val rid = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [PkiName.toTlv (#issuer recipientCert), intInfTlv (#serialNumber recipientCert)]}
      val ktri = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [intTlv 0, rid, Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.rsaEncryption, nullTlv]}, octTlv encKey]
      }
      val eci = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.cmsData, Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.aes256Cbc, octTlv iv]}, Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = ct}]
      }
      val env = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [intTlv 0, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [ktri]}, eci]}
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.cmsEnvelopedData, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [env]}]
      })
    end

  fun decryptEnvelopedData rng {recipientKey, cmsDer} : Word8Vector.vector =
    let
      val rsaPriv = case recipientKey of PkiKey.PrivRsa r => r | _ => fail (PkiConfig.KeyMismatch, "PKI-CMS-ENV", "EnvelopedData decryption requires RSA private key")
      val root = Asn1.parseTlvWith Asn1Config.ber cmsDer
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", message)
      val (recips, eci) =
        case root of
          Asn1.TlvConstructed {children = [_, Asn1.TlvConstructed {children = [Asn1.TlvConstructed {children = _ :: Asn1.TlvConstructed {children = rs, ...} :: ec :: _, ...}], ...}], ...} => (rs, ec)
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed CMS EnvelopedData")
      fun tryRecips [] = fail (PkiConfig.KeyMismatch, "PKI-CMS-ENV", "no RecipientInfo could be decrypted with recipientKey")
        | tryRecips (Asn1.TlvConstructed {children = [_, _, _, Asn1.TlvPrimitive {bytes = ek, ...}], ...} :: rest) =
            (case Rsa.decryptPkcs1v15 rng {key = rsaPriv, ciphertext = ek} of
               SOME cek => cek
             | NONE =>
                 (case Rsa.decryptOaep rng {key = rsaPriv, hash = Rsa.Sha256, mgfHash = Rsa.Sha256, label = Word8Vector.fromList [], ciphertext = ek} of
                    SOME cek => cek
                  | NONE => tryRecips rest))
        | tryRecips (_ :: rest) = tryRecips rest
      val cek = tryRecips recips
      val (encAlgTlv, ct) =
        case eci of
          Asn1.TlvConstructed {children = [_, algTlv, ctTlv], ...} => (algTlv, collectOctetBytes ctTlv)
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed EncryptedContentInfo")
    in
      case encAlgTlv of
        Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, Asn1.TlvPrimitive {bytes = iv, ...}], ...} =>
          let val oid = Asn1Oid.decodeContent ob
          in
            if oid = PkiOid.aes128Cbc orelse oid = PkiOid.aes192Cbc orelse oid = PkiOid.aes256Cbc then
              Aes.cbcDecryptPkcs7 {key = Aes.expandKey cek, iv = iv, data = ct}
            else if oid = PkiOid.desEde3Cbc then
              LegacyCipher.tripleDesCbcDecrypt {key24 = cek, iv8 = iv, data = ct}
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-ENV", "unsupported EnvelopedData cipher")
          end
      | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed EnvelopedData cipher parameters")
    end
end
