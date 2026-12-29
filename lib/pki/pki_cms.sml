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

  val fail = PkiAsn1.fail
  val oidTlv = PkiAsn1.oidTlv
  val octTlv = PkiAsn1.octTlv
  val intTlv = PkiAsn1.intTlv
  val intInfTlv = PkiAsn1.intInfTlv
  val nullTlv = PkiAsn1.nullTlv

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

  fun isSetTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 17

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun isOctTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 4

  fun collectOctetBytes (Asn1.TlvPrimitive {bytes, ...}) = bytes
    | collectOctetBytes (Asn1.TlvConstructed {children, ...}) = Word8Vector.concat (List.map collectOctetBytes children)

  fun encodeTimeTlv (inst : DateTime.instant) : Asn1.tlv =
    let val {year, ...} = CivilDate.toYmd (#date (Asn1Time.generalizedTimeFromInstant inst))
    in
      if year >= 1950 andalso year <= 2049 then
        Asn1.toTlv Asn1Config.der (Asn1.UtcTime (Asn1Time.utcTimeFromInstant inst))
      else
        Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst))
    end

  fun hashOfSigAlg alg =
    case alg of
      PkiAlg.RsaPkcs1 h => h
    | PkiAlg.RsaPss {hash, ...} => hash
    | PkiAlg.Ecdsa h => h
    | PkiAlg.Ed25519 => PkiAlg.Sha512
    | PkiAlg.Ed448 => PkiAlg.Sha512

  fun sigAlgMatchesDigest (alg : PkiAlg.sig_alg, hAlg : PkiAlg.hash_alg) : bool =
    case alg of
      PkiAlg.RsaPkcs1 h => h = hAlg
    | PkiAlg.RsaPss {hash, ...} => hash = hAlg
    | PkiAlg.Ecdsa h => h = hAlg
    | PkiAlg.Ed25519 => true
    | PkiAlg.Ed448 => true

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
              children = [oidTlv PkiOid.attrSigningTime, Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [encodeTimeTlv t]}]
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
      val () =
        if Word8Vector.length cmsDer > #maxCrlBytes PkiConfig.defaultLimits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-CMS-SIZE", "CMS SignedData exceeds size limit")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits)
      val doc = Asn1Doc.parseBytes cfg cmsDer
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CMS", message)
      val root = Asn1Doc.toTlv doc
      val sdChildren =
        case root of
          Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvConstructed {children = [Asn1.TlvConstructed {tag = sdt, children}], ...}]} =>
            if isSeqTag tag andalso isOidTag ot andalso isSeqTag sdt andalso PkiAsn1.decodeOid ("PKI-CMS", ob) = PkiOid.cmsSignedData then
              children
            else fail (PkiConfig.MalformedDer, "PKI-CMS", "ContentInfo is not SignedData")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS", "malformed CMS ContentInfo")
      val (encapCi, rest0) =
        case sdChildren of _ :: _ :: eci :: r => (eci, r) | _ => fail (PkiConfig.MalformedDer, "PKI-CMS", "malformed SignedData")
      val (contentType, attachedContent) =
        case encapCi of
          Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}]} =>
            if isSeqTag tag andalso isOidTag ot then (PkiAsn1.decodeOid ("PKI-CMS-ECI", ob), NONE)
            else fail (PkiConfig.MalformedDer, "PKI-CMS-ECI", "malformed EncapsulatedContentInfo")
        | Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvConstructed {children = [oct], ...}]} =>
            if isSeqTag tag andalso isOidTag ot then (PkiAsn1.decodeOid ("PKI-CMS-ECI", ob), SOME (collectOctetBytes oct))
            else fail (PkiConfig.MalformedDer, "PKI-CMS-ECI", "malformed EncapsulatedContentInfo")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ECI", "malformed EncapsulatedContentInfo")
      val certsRef = ref ([] : X509.certificate list)
      val siListRef = ref ([] : Asn1.tlv list)
      val siSetIdxRef = ref ~1
      fun scanRest (_, []) = ()
        | scanRest (idx, ch :: cs) =
            (case ch of
               Asn1.TlvConstructed {tag, children} =>
                 if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
                   let
                     fun parseCerts (_, []) = []
                       | parseCerts (ci, ct :: restC) =
                           let
                             val raw = Option.getOpt (
                               Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 1, Asn1Path.Index 0, Asn1Path.Index idx, Asn1Path.Index ci]),
                               Asn1.encodeTlvDer ct)
                             val cOpt = SOME (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) raw) handle _ => NONE
                           in case cOpt of SOME c => c :: parseCerts (ci + 1, restC) | NONE => parseCerts (ci + 1, restC) end
                   in certsRef := parseCerts (0, children) end
                 else if isSetTag tag then (siSetIdxRef := idx; siListRef := children)
                 else ()
             | _ => ();
             scanRest (idx + 1, cs))
      val () = scanRest (3, rest0)
      val allCerts = !certsRef @ extraCerts
      val contentToHash = case detachedContent of SOME b => SOME b | NONE => attachedContent
    in
      case !siListRef of
        [] => {contentType = contentType, content = attachedContent, certificates = !certsRef, signerCert = NONE, signingTime = NONE, signatureValid = false}
      | (Asn1.TlvConstructed {tag = siTag, children = _ :: sidTlv :: digAlgTlv :: restSi}) :: _ =>
          if not (isSeqTag siTag) then fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "SignerInfo must be SEQUENCE")
          else
          let
            val hAlg = PkiAlg.parseHashAlgId digAlgTlv
            val (signedAttrsOpt, sigAlgTlv, sigBytes) =
              case restSi of
                (sa as Asn1.TlvConstructed {tag, ...}) :: saAlg :: Asn1.TlvPrimitive {tag = sbt, bytes = sb} :: _ =>
                  if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 andalso isOctTag sbt then (SOME sa, saAlg, sb)
                  else fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "malformed SignerInfo")
              | saAlg :: Asn1.TlvPrimitive {tag = sbt, bytes = sb} :: _ =>
                  if isOctTag sbt then (NONE, saAlg, sb)
                  else fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "malformed SignerInfo")
              | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-SI", "malformed SignerInfo fields")
            val signerCertOpt =
              case sidTlv of
                Asn1.TlvConstructed {tag, children = [issTlv, serTlv]} =>
                  if isSeqTag tag then
                    let
                      val iss = PkiName.parseTlv (issTlv, NONE)
                      val ser = case (Asn1.fromTlv Asn1Config.ber serTlv handle Asn1Pos.Asn1Error _ => Asn1.Null) of
                                  Asn1.Integer n => SOME n | _ => NONE
                    in
                      case ser of
                        SOME sn => List.find (fn c => PkiName.equal (#issuer c, iss) andalso #serialNumber c = sn) allCerts
                      | NONE => NONE
                    end
                  else NONE
              | Asn1.TlvPrimitive {tag, bytes = skid} =>
                  if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
                    List.find (fn c => X509.subjectKeyId c = SOME skid) allCerts
                  else NONE
              | _ => NONE
            (* Resolve signature algorithm (handles both rsaEncryption + digestAlg and full sigAlg OIDs!) *)
            val sigAlg =
              case sigAlgTlv of
                Asn1.TlvConstructed {tag, children = Asn1.TlvPrimitive {tag = ot, bytes = ob} :: _} =>
                  if isSeqTag tag andalso isOidTag ot then
                    let val oid = PkiAsn1.decodeOid ("PKI-CMS-SIGALG", ob)
                    in
                      if oid = PkiOid.rsaEncryption then PkiAlg.RsaPkcs1 hAlg
                      else PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat sigAlgTlv
                    end
                  else fail (PkiConfig.MalformedDer, "PKI-CMS-SIGALG", "malformed SignerInfo signatureAlgorithm")
              | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-SIGALG", "malformed SignerInfo signatureAlgorithm")

            val (sigOk, stOpt) =
              if not (sigAlgMatchesDigest (sigAlg, hAlg)) then (false, NONE)
              else
              case (signerCertOpt, contentToHash) of
                (SOME sc, SOME payload) =>
                  (case signedAttrsOpt of
                     NONE =>
                       (* RFC 5652 section 5.3: signedAttrs MUST be present if eContentType <> id-data *)
                       if contentType <> PkiOid.cmsData then (false, NONE)
                       else (PkiKey.verify {key = #publicKey sc, alg = sigAlg, data = payload, sigBytes = sigBytes}, NONE)
                   | SOME (Asn1.TlvConstructed {children = attrs, ...}) =>
                       let
                         val ctCount = ref 0
                         val ctOk = ref false
                         val mdCount = ref 0
                         val mdRef = ref (NONE : Word8Vector.vector option)
                         val stRef = ref (NONE : DateTime.instant option)
                         val () = List.app (fn a =>
                           case a of
                             Asn1.TlvConstructed {tag = at, children = [Asn1.TlvPrimitive {tag = aot, bytes = ao}, Asn1.TlvConstructed {tag = ast, children = aVals}]} =>
                               if isSeqTag at andalso isOidTag aot andalso isSetTag ast then
                                 let val oid = PkiAsn1.decodeOid ("PKI-CMS-ATTR", ao)
                                 in
                                   if oid = PkiOid.attrContentType then
                                     (ctCount := !ctCount + 1;
                                      case aVals of
                                        [Asn1.TlvPrimitive {tag = ctTag, bytes = ctBytes}] =>
                                          if isOidTag ctTag andalso PkiAsn1.decodeOid ("PKI-CMS-CT", ctBytes) = contentType then
                                            ctOk := true
                                          else ()
                                      | _ => ())
                                   else if oid = PkiOid.attrMessageDigest then
                                     (mdCount := !mdCount + 1;
                                      case aVals of
                                        [av] => mdRef := SOME (collectOctetBytes av)
                                      | _ => mdRef := NONE)
                                   else if oid = PkiOid.attrSigningTime then
                                     (case aVals of
                                        [av] =>
                                          (case (Asn1.fromTlv Asn1Config.ber av handle Asn1Pos.Asn1Error _ => Asn1.Null) of
                                             Asn1.UtcTime u => stRef := SOME (Asn1Time.utcTimeToInstant u)
                                           | Asn1.GeneralizedTime g => stRef := Asn1Time.generalizedTimeToInstant g
                                           | _ => ())
                                      | _ => ())
                                   else ()
                                 end
                               else ()
                           | _ => ()) attrs
                         val attrsValid =
                           !ctCount = 1 andalso !ctOk
                           andalso !mdCount = 1
                           andalso (case !mdRef of
                                      SOME expMd => ConstantTime.equalBytes (PkiAlg.hashBytes (hAlg, payload), expMd)
                                    | NONE => false)
                         (* RFC 5652 section 5.4: verify over exact signedAttrs DER bytes with outer tag 0xA0 -> 0x31 *)
                         val toVerify =
                           case (if !siSetIdxRef >= 0 then
                                   Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [
                                     Asn1Path.Index 1, Asn1Path.Index 0,
                                     Asn1Path.Index (!siSetIdxRef), Asn1Path.Index 0, Asn1Path.Index 3])
                                 else NONE) of
                             SOME rawSa =>
                               if Word8Vector.length rawSa >= 2
                                  andalso Word8Vector.sub (rawSa, 0) = 0wxA0
                                  andalso Word8Vector.sub (rawSa, 1) <> 0wx80 then
                                 Word8Vector.tabulate (Word8Vector.length rawSa, fn i =>
                                   if i = 0 then 0wx31 else Word8Vector.sub (rawSa, i))
                               else Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = attrs})
                           | NONE => Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = attrs})
                         val vOk = attrsValid andalso PkiKey.verify {key = #publicKey sc, alg = sigAlg, data = toVerify, sigBytes = sigBytes}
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
      val encapCi = PkiAsn1.seqTlv [oidTlv PkiOid.cmsData]
      val certsTlv = PkiAsn1.ctxTlv (0, List.map (fn c => Asn1.parseTlvDer (#rawDer c)) certs)
      val sdTlv = PkiAsn1.seqTlv [intTlv 1, PkiAsn1.setTlv [], encapCi, certsTlv, PkiAsn1.setTlv []]
    in
      Asn1.encodeTlvDer (PkiAsn1.seqTlv [oidTlv PkiOid.cmsSignedData, PkiAsn1.ctxTlv (0, [sdTlv])])
    end

  fun parseCertsOnly der = #certificates (verifySignedData {cmsDer = der, detachedContent = NONE, extraCerts = []})

  fun encryptEnvelopedData rng {recipientCert, plaintext} : Word8Vector.vector =
    let
      val rsaPub = case #publicKey recipientCert of PkiKey.PubRsa r => r | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-ENV", "EnvelopedData requires RSA recipient certificate")
      val cek = CryptoRandom.bytes rng 32
      val iv = CryptoRandom.bytes rng 16
      val ct = Aes.cbcEncryptPkcs7 {key = Aes.expandKey cek, iv = iv, data = plaintext}
      val encKey = Rsa.encryptPkcs1v15 rng {key = rsaPub, plaintext = cek}
      val rid = PkiAsn1.seqTlv [PkiName.toTlv (#issuer recipientCert), intInfTlv (#serialNumber recipientCert)]
      val ktri = PkiAsn1.seqTlv [intTlv 0, rid, PkiAsn1.seqTlv [oidTlv PkiOid.rsaEncryption, nullTlv], octTlv encKey]
      val eci = PkiAsn1.seqTlv [
        oidTlv PkiOid.cmsData,
        PkiAsn1.seqTlv [oidTlv PkiOid.aes256Cbc, octTlv iv],
        Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = ct}
      ]
      val env = PkiAsn1.seqTlv [intTlv 0, PkiAsn1.setTlv [ktri], eci]
    in
      Asn1.encodeTlvDer (PkiAsn1.seqTlv [oidTlv PkiOid.cmsEnvelopedData, PkiAsn1.ctxTlv (0, [env])])
    end

  fun toCryptoHash h =
    case h of
      PkiAlg.Sha1 => CryptoHash.Sha1 | PkiAlg.Sha224 => CryptoHash.Sha224
    | PkiAlg.Sha256 => CryptoHash.Sha256 | PkiAlg.Sha384 => CryptoHash.Sha384
    | PkiAlg.Sha512 => CryptoHash.Sha512
    | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-OAEP", "unsupported RSAES-OAEP hash")

  fun parseOaepParams (paramOpt : Asn1.tlv option) : CryptoHash.alg * CryptoHash.alg * Word8Vector.vector =
    let
      val hRef = ref CryptoHash.Sha1
      val mgfRef = ref CryptoHash.Sha1
      val lblRef = ref (Word8Vector.fromList [])
      fun step (Asn1.TlvConstructed {tag, children = [inner]}) =
            if #tagClass tag = Asn1Tag.Context then
              case PkiAsn1.tagNumber tag of
                SOME 0 => hRef := toCryptoHash (PkiAlg.parseHashAlgId inner)
              | SOME 1 =>
                  (case inner of
                     Asn1.TlvConstructed {tag = mt, children = [Asn1.TlvPrimitive {tag = mot, bytes = mob}, mHashTlv]} =>
                       if isSeqTag mt andalso isOidTag mot andalso PkiAsn1.decodeOid ("PKI-CMS-OAEP", mob) = PkiOid.idMgf1 then
                         mgfRef := toCryptoHash (PkiAlg.parseHashAlgId mHashTlv)
                       else fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-OAEP", "unsupported OAEP MGF")
                   | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "malformed OAEP maskGenAlgorithm"))
              | SOME 2 =>
                  (case inner of
                     Asn1.TlvConstructed {tag = pt, children = [Asn1.TlvPrimitive {tag = pot, bytes = pob}, Asn1.TlvPrimitive {tag = lt, bytes = lb}]} =>
                       if isSeqTag pt andalso isOidTag pot andalso isOctTag lt andalso PkiAsn1.decodeOid ("PKI-CMS-OAEP", pob) = PkiOid.idPSpecified then
                         lblRef := lb
                       else fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-OAEP", "unsupported OAEP pSourceAlgorithm")
                   | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "malformed OAEP pSourceAlgorithm"))
              | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "unexpected RSAES-OAEP-params field")
            else fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "malformed RSAES-OAEP-params field")
        | step _ = fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "malformed RSAES-OAEP-params field")
      val () =
        case paramOpt of
          NONE => ()
        | SOME (Asn1.TlvConstructed {tag, children}) =>
            if isSeqTag tag then List.app step children
            else fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "RSAES-OAEP-params must be SEQUENCE")
        | SOME _ => fail (PkiConfig.MalformedDer, "PKI-CMS-OAEP", "RSAES-OAEP-params must be SEQUENCE")
    in (!hRef, !mgfRef, !lblRef) end

  fun decryptEnvelopedData rng {recipientKey, cmsDer} : Word8Vector.vector =
    let
      val () =
        if Word8Vector.length cmsDer > #maxCrlBytes PkiConfig.defaultLimits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-CMS-SIZE", "CMS EnvelopedData exceeds size limit")
        else ()
      val rsaPriv = case recipientKey of PkiKey.PrivRsa r => r | _ => fail (PkiConfig.KeyMismatch, "PKI-CMS-ENV", "EnvelopedData decryption requires RSA private key")
      val cfg = PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits)
      val root = Asn1.parseTlvWith cfg cmsDer
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", message)
      val (recips, eci) =
        case root of
          Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvConstructed {children = [Asn1.TlvConstructed {tag = et, children = _ :: Asn1.TlvConstructed {children = rs, ...} :: ec :: _}], ...}]} =>
            if isSeqTag tag andalso isOidTag ot andalso isSeqTag et andalso PkiAsn1.decodeOid ("PKI-CMS-ENV", ob) = PkiOid.cmsEnvelopedData then
              (rs, ec)
            else fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "ContentInfo is not EnvelopedData")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed CMS EnvelopedData")
      fun tryRecips [] = fail (PkiConfig.KeyMismatch, "PKI-CMS-ENV", "no RecipientInfo could be decrypted with recipientKey")
        | tryRecips (Asn1.TlvConstructed {tag = kt, children = [_, _, Asn1.TlvConstructed {tag = at, children = algCh}, Asn1.TlvPrimitive {tag = ekt, bytes = ek}]} :: rest) =
            if not (isSeqTag kt) orelse not (isSeqTag at) orelse not (isOctTag ekt) then tryRecips rest
            else
              let
                val (kAlgOid, kParamOpt) =
                  case algCh of
                    [Asn1.TlvPrimitive {tag = aot, bytes = aob}] =>
                      if isOidTag aot then (SOME (PkiAsn1.decodeOid ("PKI-CMS-KTRI", aob)), NONE) else (NONE, NONE)
                  | [Asn1.TlvPrimitive {tag = aot, bytes = aob}, p] =>
                      if isOidTag aot then (SOME (PkiAsn1.decodeOid ("PKI-CMS-KTRI", aob)), SOME p) else (NONE, NONE)
                  | _ => (NONE, NONE)
                val decOpt =
                  case kAlgOid of
                    SOME oid =>
                      if oid = PkiOid.rsaEncryption then
                        Rsa.decryptPkcs1v15 rng {key = rsaPriv, ciphertext = ek}
                      else if oid = PkiOid.rsaesOaep then
                        let val (oh, omgf, olbl) = parseOaepParams kParamOpt
                        in Rsa.decryptOaep rng {key = rsaPriv, hash = oh, mgfHash = omgf, label = olbl, ciphertext = ek} end
                      else NONE
                  | NONE => NONE
              in
                case decOpt of
                  SOME cek => cek
                | NONE => tryRecips rest
              end
        | tryRecips (_ :: rest) = tryRecips rest
      val cek = tryRecips recips
      val (encAlgTlv, ct) =
        case eci of
          Asn1.TlvConstructed {tag, children = [_, algTlv, ctTlv]} =>
            if isSeqTag tag then (algTlv, collectOctetBytes ctTlv)
            else fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed EncryptedContentInfo")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed EncryptedContentInfo")
    in
      case encAlgTlv of
        Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvPrimitive {tag = ivt, bytes = iv}]} =>
          if not (isSeqTag tag) orelse not (isOidTag ot) orelse not (isOctTag ivt) then
            fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed EnvelopedData cipher parameters")
          else
          let val oid = PkiAsn1.decodeOid ("PKI-CMS-ENV", ob)
          in
            (if oid = PkiOid.aes128Cbc then
               if Word8Vector.length cek <> 16 then fail (PkiConfig.KeyMismatch, "PKI-CMS-CEK", "invalid AES-128 CEK length")
               else Aes.cbcDecryptPkcs7 {key = Aes.expandKey cek, iv = iv, data = ct}
             else if oid = PkiOid.aes192Cbc then
               if Word8Vector.length cek <> 24 then fail (PkiConfig.KeyMismatch, "PKI-CMS-CEK", "invalid AES-192 CEK length")
               else Aes.cbcDecryptPkcs7 {key = Aes.expandKey cek, iv = iv, data = ct}
             else if oid = PkiOid.aes256Cbc then
               if Word8Vector.length cek <> 32 then fail (PkiConfig.KeyMismatch, "PKI-CMS-CEK", "invalid AES-256 CEK length")
               else Aes.cbcDecryptPkcs7 {key = Aes.expandKey cek, iv = iv, data = ct}
             else if oid = PkiOid.desEde3Cbc then
               if Word8Vector.length cek <> 24 then fail (PkiConfig.KeyMismatch, "PKI-CMS-CEK", "invalid 3DES CEK length")
               else LegacyCipher.tripleDesCbcDecrypt {key24 = cek, iv8 = iv, data = ct}
             else fail (PkiConfig.UnsupportedAlgorithm, "PKI-CMS-ENV", "unsupported EnvelopedData cipher"))
            handle CryptoError.CryptoError {message, ...} =>
              fail (PkiConfig.MalformedDer, "PKI-CMS-DEC", "EnvelopedData decryption failed: " ^ message)
          end
      | _ => fail (PkiConfig.MalformedDer, "PKI-CMS-ENV", "malformed EnvelopedData cipher parameters")
    end
end
