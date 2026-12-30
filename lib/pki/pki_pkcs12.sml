(* PkiPkcs12: RFC 7292 PKCS#12 (.p12/.pfx) keystore reader & writer supporting
   modern OpenSSL 3 PBES2+AES-256-CBC+HMAC-SHA256 and legacy 3DES/RC2+HMAC-SHA1
   (docs/plans/lib/pki.md, M10).

   Implements: PKI_PKCS12 *)
structure PkiPkcs12 :> PKI_PKCS12 =
struct
  type bundle = {
    privateKey : PkiKey.private_key option,
    leafCert : X509.certificate option,
    caCerts : X509.certificate list,
    friendlyName : string option
  }

  val fail = PkiAsn1.fail
  val oidTlv = PkiAsn1.oidTlv
  val octTlv = PkiAsn1.octTlv
  val intTlv = PkiAsn1.intTlv
  val nullTlv = PkiAsn1.nullTlv

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun isOctTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 4

  fun parseIntInf (code, msg, tlv) =
    case (Asn1.fromTlv Asn1Config.ber tlv
          handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, code, message)) of
      Asn1.Integer x => x
    | _ => fail (PkiConfig.MalformedDer, code, msg)

  fun collectOctetBytes (tlv : Asn1.tlv) : Word8Vector.vector =
    case tlv of
      Asn1.TlvPrimitive {bytes, ...} => bytes
    | Asn1.TlvConstructed {children, ...} => Word8Vector.concat (List.map collectOctetBytes children)

  fun hmacVerify (h : CryptoHash.alg, key : Word8Vector.vector, data : Word8Vector.vector, expected : Word8Vector.vector) : bool =
    let
      val actual = case h of
        CryptoHash.Sha1   => HmacSha1.mac {key = key, message = data}
      | CryptoHash.Sha256 => HmacSha256.mac {key = key, message = data}
      | CryptoHash.Sha384 => HmacSha384.mac {key = key, message = data}
      | _                 => HmacSha512.mac {key = key, message = data}
    in ConstantTime.equalBytes (actual, expected) end

  fun decryptPbeContent (lim : PkiConfig.limits, password : string, bmpPw : Word8Vector.vector, algTlv : Asn1.tlv, ct : Word8Vector.vector) : Word8Vector.vector =
    case algTlv of
      Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, pTlv]} =>
        if not (isSeqTag tag) orelse not (isOidTag ot) then
          fail (PkiConfig.MalformedDer, "PKI-P12-ALG", "malformed PKCS#12 encryption algorithm")
        else
        let val oid = PkiAsn1.decodeOid ("PKI-P12-ALG", ob)
        in
          if oid = PkiOid.idPbes2 then
            (case pTlv of
               Asn1.TlvConstructed {tag = pt, children = [Asn1.TlvConstructed {children = kdfCh, ...}, Asn1.TlvConstructed {children = encCh, ...}]} =>
                 if not (isSeqTag pt) then fail (PkiConfig.MalformedDer, "PKI-P12-PBES2", "PBES2-params must be SEQUENCE")
                 else
                 let
                   val (encOid, encParam) =
                     case encCh of [Asn1.TlvPrimitive {tag = eot, bytes = eo}, ep] =>
                       if isOidTag eot then (PkiAsn1.decodeOid ("PKI-P12-ENC", eo), ep)
                       else fail (PkiConfig.MalformedDer, "PKI-P12-ENC", "malformed PBES2 cipher")
                     | _ => fail (PkiConfig.MalformedDer, "PKI-P12-ENC", "malformed PBES2 cipher")
                   val keyLen =
                     if encOid = PkiOid.aes128Cbc then 16 else if encOid = PkiOid.aes192Cbc then 24
                     else if encOid = PkiOid.aes256Cbc then 32 else if encOid = PkiOid.desEde3Cbc then 24
                     else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-CIPHER", "unsupported PBES2 cipher")
                   val derivedKey =
                     case kdfCh of
                       [Asn1.TlvPrimitive {tag = kot, bytes = ko}, Asn1.TlvConstructed {children = Asn1.TlvPrimitive {tag = st, bytes = salt} :: iterT :: rest, ...}] =>
                         if isOidTag kot andalso isOctTag st andalso PkiAsn1.decodeOid ("PKI-P12-KDF", ko) = PkiOid.idPbkdf2 then
                           let
                             val iterInf = parseIntInf ("PKI-P12-KDF", "bad PBKDF2 iterationCount", iterT)
                             val iters = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-P12-KDF", "PBKDF2 iterations out of bounds", 1, #maxPbkdf2Iterations lim, iterInf)
                             val (dkLen, prfOid) =
                               case rest of
                                 [] => (keyLen, PkiOid.hmacWithSha1)
                               | [r0] =>
                                   (case r0 of
                                      Asn1.TlvPrimitive {tag = kt, ...} =>
                                        if #tagClass kt = Asn1Tag.Universal andalso #number kt = IntInf.fromInt 2 then
                                          (PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-P12-KDF", "invalid PBKDF2 keyLength", 1, 64, parseIntInf ("PKI-P12-KDF", "bad keyLength", r0)),
                                           PkiOid.hmacWithSha1)
                                        else fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBKDF2-params")
                                    | Asn1.TlvConstructed {children = Asn1.TlvPrimitive {tag = pot, bytes = po} :: _, ...} =>
                                        if isOidTag pot then (keyLen, PkiAsn1.decodeOid ("PKI-P12-KDF", po))
                                        else fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBKDF2 PRF")
                                    | _ => fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBKDF2-params"))
                               | [kTlv, Asn1.TlvConstructed {children = Asn1.TlvPrimitive {tag = pot, bytes = po} :: _, ...}] =>
                                   if isOidTag pot then
                                     (PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-P12-KDF", "invalid PBKDF2 keyLength", 1, 64, parseIntInf ("PKI-P12-KDF", "bad keyLength", kTlv)),
                                      PkiAsn1.decodeOid ("PKI-P12-KDF", po))
                                   else fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBKDF2 PRF")
                               | _ => fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBKDF2-params")
                             val () =
                               if dkLen <> keyLen then
                                 fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "PBKDF2 keyLength does not match cipher key size")
                               else ()
                             val pw = Byte.stringToBytes password
                           in
                             if prfOid = PkiOid.hmacWithSha1 then Pbkdf2Sha1.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else if prfOid = PkiOid.hmacWithSha256 then Pbkdf2Sha256.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else if prfOid = PkiOid.hmacWithSha384 then Pbkdf2Sha384.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else if prfOid = PkiOid.hmacWithSha512 then Pbkdf2Sha512.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-PRF", "unsupported PBKDF2 PRF")
                           end
                         else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-KDF", "unsupported PBES2 KDF")
                     | _ => fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBES2 KDF")
                   val iv = case encParam of Asn1.TlvPrimitive {tag = ivt, bytes = b} => if isOctTag ivt then b else fail (PkiConfig.MalformedDer, "PKI-P12-IV", "bad IV") | _ => fail (PkiConfig.MalformedDer, "PKI-P12-IV", "bad IV")
                 in
                   if encOid = PkiOid.desEde3Cbc then
                     (LegacyCipher.tripleDesCbcDecrypt {key24 = derivedKey, iv8 = iv, data = ct}
                      handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "PKCS#12 decryption failed"))
                   else
                     (Aes.cbcDecryptPkcs7 {key = Aes.expandKey derivedKey, iv = iv, data = ct}
                      handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "PKCS#12 decryption failed"))
                 end
             | _ => fail (PkiConfig.MalformedDer, "PKI-P12-PBES2", "malformed PBES2-params"))
          else
            let
              val (salt, iters) =
                case pTlv of
                  Asn1.TlvConstructed {tag = pt, children = [Asn1.TlvPrimitive {tag = st, bytes = s}, iTlv]} =>
                    if not (isSeqTag pt) orelse not (isOctTag st) then
                      fail (PkiConfig.MalformedDer, "PKI-P12-PBE", "malformed PKCS#12 PBE params")
                    else
                    let
                      val iterInf = parseIntInf ("PKI-P12-PBE", "bad PKCS#12 PBE iterations", iTlv)
                      val it = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-P12-KDF", "PKCS#12 PBE iterations out of bounds", 1, #maxPbkdf2Iterations lim, iterInf)
                    in (s, it) end
                | _ => fail (PkiConfig.MalformedDer, "PKI-P12-PBE", "malformed PKCS#12 PBE params")
            in
              if oid = PkiOid.pbeWithShaAnd3KeyTripleDesCbc then
                let
                  val k = PkiAsn1.pkcs12DeriveRawPw {hash = CryptoHash.Sha1, passwordBytes = bmpPw, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Key, dkLen = 24}
                  val iv = PkiAsn1.pkcs12DeriveRawPw {hash = CryptoHash.Sha1, passwordBytes = bmpPw, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Iv, dkLen = 8}
                in LegacyCipher.tripleDesCbcDecrypt {key24 = k, iv8 = iv, data = ct}
                   handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "3DES decrypt failed") end
              else if oid = PkiOid.pbeWithShaAnd40BitRc2Cbc then
                let
                  val k = PkiAsn1.pkcs12DeriveRawPw {hash = CryptoHash.Sha1, passwordBytes = bmpPw, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Key, dkLen = 5}
                  val iv = PkiAsn1.pkcs12DeriveRawPw {hash = CryptoHash.Sha1, passwordBytes = bmpPw, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Iv, dkLen = 8}
                in LegacyCipher.rc2CbcDecrypt {key = k, effectiveBits = 40, iv8 = iv, data = ct}
                   handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "RC2 decrypt failed") end
              else if oid = PkiOid.pbeWithShaAnd128BitRc4 then
                let val k = PkiAsn1.pkcs12DeriveRawPw {hash = CryptoHash.Sha1, passwordBytes = bmpPw, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Key, dkLen = 16}
                in LegacyCipher.rc4Crypt {key = k, data = ct} end
              else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-ALG", "unsupported PKCS#12 PBE OID " ^ Asn1Oid.toString oid)
            end
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-P12-ALG", "malformed PKCS#12 encryption algorithm")

  fun parse {password, der, limits} : bundle =
    let
      val () =
        if Word8Vector.length der > #maxCrlBytes limits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-P12-SIZE", "PKCS#12 file exceeds size limit")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, limits)
      val root = Asn1.parseTlvWith cfg der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-P12", message)
      val (verTlv, authSafeTlv, macOpt) =
        case root of
          Asn1.TlvConstructed {tag, children = v :: aSafe :: macRest} =>
            if isSeqTag tag then (v, aSafe, case macRest of [m] => SOME m | [] => NONE | _ => fail (PkiConfig.MalformedDer, "PKI-P12", "extra fields in PFX"))
            else fail (PkiConfig.MalformedDer, "PKI-P12", "PFX must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-P12", "malformed PFX structure")
      val () =
        if parseIntInf ("PKI-P12-VER", "bad PFX version", verTlv) <> IntInf.fromInt 3 then
          fail (PkiConfig.MalformedDer, "PKI-P12-VER", "PFX version must be 3")
        else ()
      val authSafeBytes =
        case authSafeTlv of
          Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvConstructed {children = [oct], ...}]} =>
            if isSeqTag tag andalso isOidTag ot andalso PkiAsn1.decodeOid ("PKI-P12-SAFE", ob) = PkiOid.cmsData then
              collectOctetBytes oct
            else fail (PkiConfig.MalformedDer, "PKI-P12-SAFE", "authSafe must be pkcs7-data ContentInfo")
        | _ => fail (PkiConfig.MalformedDer, "PKI-P12-SAFE", "malformed authSafe ContentInfo")

      val bmpPwRef = ref (PkiAsn1.encodeBmpPassword password)

      (* 1. Verify PKCS#12 MacData if present (constant-time MAC comparison) *)
      val () =
        case macOpt of
          NONE => ()
        | SOME (Asn1.TlvConstructed {tag, children = macDigInfo :: Asn1.TlvPrimitive {tag = st, bytes = macSalt} :: iterRest}) =>
            if not (isSeqTag tag) orelse not (isOctTag st) then
              fail (PkiConfig.MalformedDer, "PKI-P12-MAC", "malformed MacData")
            else
            let
              val iters =
                case iterRest of
                  [] => 1
                | [iT] => PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-P12-MAC-LIMIT", "PKCS#12 MAC iterations out of bounds", 1, #maxPbkdf2Iterations limits, parseIntInf ("PKI-P12-MAC", "bad MAC iterations", iT))
                | _ => fail (PkiConfig.MalformedDer, "PKI-P12-MAC", "malformed MacData")
              val (digAlgTlv, expDig) =
                case macDigInfo of
                  Asn1.TlvConstructed {tag = dt, children = [a, Asn1.TlvPrimitive {tag = octTag, bytes = d}]} =>
                    if isSeqTag dt andalso isOctTag octTag then (a, d)
                    else fail (PkiConfig.MalformedDer, "PKI-P12-MAC", "malformed DigestInfo in MacData")
                | _ => fail (PkiConfig.MalformedDer, "PKI-P12-MAC", "malformed DigestInfo in MacData")
              val hAlg = PkiAlg.parseHashAlgId digAlgTlv
              val (kdfH, macKeyLen) =
                case hAlg of
                  PkiAlg.Sha1 => (CryptoHash.Sha1, 20)
                | PkiAlg.Sha256 => (CryptoHash.Sha256, 32)
                | PkiAlg.Sha384 => (CryptoHash.Sha384, 48)
                | PkiAlg.Sha512 => (CryptoHash.Sha512, 64)
                | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-MAC", "unsupported PKCS#12 MAC hash")
              fun tryMac pwBytes =
                let val macKey = PkiAsn1.pkcs12DeriveRawPw {hash = kdfH, passwordBytes = pwBytes, salt = macSalt, iterations = iters, id = PkiAsn1.Pkcs12Mac, dkLen = macKeyLen}
                in hmacVerify (kdfH, macKey, authSafeBytes, expDig) end
              val macOk =
                if tryMac (!bmpPwRef) then true
                else if password = "" andalso tryMac PkiAsn1.emptyBytes then (bmpPwRef := PkiAsn1.emptyBytes; true)
                else false
            in
              if not macOk then
                fail (PkiConfig.WrongPassword, "PKI-P12-MAC", "PKCS#12 MAC verification failed (wrong password or corrupt file)")
              else ()
            end
        | SOME _ => fail (PkiConfig.MalformedDer, "PKI-P12-MAC", "malformed MacData")

      (* 2. Decode AuthenticatedSafe (SEQUENCE OF ContentInfo) *)
      val keyRef = ref (NONE : PkiKey.private_key option)
      val certsRev = ref ([] : X509.certificate list)
      val friendlyRef = ref (NONE : string option)

      fun processSafeBag (bagTlv : Asn1.tlv) =
        case bagTlv of
          Asn1.TlvConstructed {children = Asn1.TlvPrimitive {tag = ot, bytes = ob} :: Asn1.TlvConstructed {children = [valTlv], ...} :: attrRest, ...} =>
            if not (isOidTag ot) then ()
            else
            let
              val bagOid = PkiAsn1.decodeOid ("PKI-P12-BAG", ob)
              val () =
                case attrRest of
                  Asn1.TlvConstructed {children = attrs, ...} :: _ =>
                    List.app (fn a =>
                      case a of
                        Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {tag = aot, bytes = ao}, Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = av, ...} :: _, ...}], ...} =>
                          if isOidTag aot andalso PkiAsn1.decodeOid ("PKI-P12-ATTR", ao) = PkiOid.attrFriendlyName andalso not (isSome (!friendlyRef)) then
                            (friendlyRef := SOME (Encoding.decodeBytes (Encoding.Utf16BE, av))
                             handle Encoding.EncodingError _ => ())
                          else ()
                      | _ => ()) attrs
                | _ => ()
            in
              if bagOid = PkiOid.pkcs12ShroudedKeyBag then
                keyRef := SOME (PkiKey.parseEncryptedPrivateDer {password = password, der = Asn1.encodeTlvDer valTlv, limits = limits})
              else if bagOid = PkiOid.pkcs12KeyBag then
                keyRef := SOME (PkiKey.parsePrivateDer limits (Asn1.encodeTlvDer valTlv))
              else if bagOid = PkiOid.pkcs12CertBag then
                (case valTlv of
                   Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {tag = cot, bytes = co}, Asn1.TlvConstructed {children = [oct], ...}], ...} =>
                     if isOidTag cot andalso PkiAsn1.decodeOid ("PKI-P12-CERT", co) = PkiOid.pkcs9X509Cert then
                       let val c = X509.parseDerWith (PkiConfig.WebPkiCompat, limits) (collectOctetBytes oct)
                       in certsRev := c :: !certsRev end
                     else ()
                 | _ => ())
              else ()
            end
        | _ => ()

      fun processSafeContentsBytes (scBytes : Word8Vector.vector) =
        let
          val t = Asn1.parseTlvWith cfg scBytes
            handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-P12-SC", message)
        in
          case t of
            Asn1.TlvConstructed {children, ...} => List.app processSafeBag children
          | _ => fail (PkiConfig.MalformedDer, "PKI-P12-SC", "SafeContents must be SEQUENCE")
        end

      val authSafeTlvParsed = Asn1.parseTlvWith cfg authSafeBytes
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-P12-SAFE", message)
      val () =
        case authSafeTlvParsed of
          Asn1.TlvConstructed {children = cis, ...} =>
            List.app (fn ci =>
              case ci of
                Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvConstructed {children = [content], ...}], ...} =>
                  if not (isOidTag ot) then ()
                  else
                  let val cOid = PkiAsn1.decodeOid ("PKI-P12-CI", ob)
                  in
                    if cOid = PkiOid.cmsData then processSafeContentsBytes (collectOctetBytes content)
                    else if cOid = PkiOid.cmsEncryptedData then
                      (case content of
                         Asn1.TlvConstructed {children = [_, Asn1.TlvConstructed {children = [_, encAlg, ctTlv], ...}], ...} =>
                           processSafeContentsBytes (decryptPbeContent (limits, password, !bmpPwRef, encAlg, collectOctetBytes ctTlv))
                       | _ => ())
                    else ()
                  end
              | _ => ()) cis
        | _ => fail (PkiConfig.MalformedDer, "PKI-P12-SAFE", "AuthenticatedSafe must be SEQUENCE")

      val allCerts = List.rev (!certsRev)
      val (leafOpt, caCerts) =
        case (!keyRef, allCerts) of
          (SOME pk, cs) =>
            let val pub = PkiKey.publicOf pk
                val (matches, rest) = List.partition (fn c => PkiKey.equalPublic (#publicKey c, pub)) cs
            in case matches of l :: ms => (SOME l, ms @ rest) | [] => (case cs of h :: t => (SOME h, t) | [] => (NONE, [])) end
        | (NONE, h :: t) => (SOME h, t)
        | (NONE, []) => (NONE, [])
    in
      {privateKey = !keyRef, leafCert = leafOpt, caCerts = caCerts, friendlyName = !friendlyRef}
    end

  fun encode rng {password, privateKey, leafCert, caCerts, friendlyName, modernPbes2} : Word8Vector.vector =
    let
      val fnAttr =
        case friendlyName of
          NONE => []
        | SOME nm =>
            [PkiAsn1.seqTlv [
              oidTlv PkiOid.attrFriendlyName,
              PkiAsn1.setTlv [Asn1.TlvPrimitive {tag = Asn1Tag.make (Asn1Tag.Universal, false, 30), bytes = Encoding.encodeString (Encoding.Utf16BE, nm)}]
            ]]
      val attrPart = if null fnAttr then [] else [PkiAsn1.setTlv fnAttr]

      val keyBags =
        case privateKey of
          NONE => []
        | SOME pk =>
            let val encKeyDer = PkiKey.encodeEncryptedPkcs8Der rng {password = password, iterations = 2048, priv = pk}
            in [PkiAsn1.seqTlv (oidTlv PkiOid.pkcs12ShroudedKeyBag :: PkiAsn1.ctxTlv (0, [Asn1.parseTlvDer encKeyDer]) :: attrPart)] end

      val allCerts = (case leafCert of SOME c => [c] | NONE => []) @ caCerts
      val certBags = List.map (fn c =>
        PkiAsn1.seqTlv [
          oidTlv PkiOid.pkcs12CertBag,
          PkiAsn1.ctxTlv (0, [PkiAsn1.seqTlv [oidTlv PkiOid.pkcs9X509Cert, PkiAsn1.ctxTlv (0, [octTlv (#rawDer c)])]])
        ]) allCerts

      val keySafeCi =
        if null keyBags then []
        else
          let val scDer = Asn1.encodeTlvDer (PkiAsn1.seqTlv keyBags)
          in [PkiAsn1.seqTlv [oidTlv PkiOid.cmsData, PkiAsn1.ctxTlv (0, [octTlv scDer])]] end

      val certSafeCi =
        if null certBags then []
        else
          let
            val scDer = Asn1.encodeTlvDer (PkiAsn1.seqTlv certBags)
            val salt = CryptoRandom.bytes rng 16
            val iters = 2048
            val (encAlgTlv, ct) =
              if modernPbes2 then
                let
                  val iv = CryptoRandom.bytes rng 16
                  val key = Pbkdf2Sha256.derive {password = Byte.stringToBytes password, salt = salt, iterations = iters, dkLen = 32}
                  val c = Aes.cbcEncryptPkcs7 {key = Aes.expandKey key, iv = iv, data = scDer}
                  val kdfTlv = PkiAsn1.seqTlv [
                    oidTlv PkiOid.idPbkdf2,
                    PkiAsn1.seqTlv [octTlv salt, intTlv iters, PkiAsn1.seqTlv [oidTlv PkiOid.hmacWithSha256, nullTlv]]
                  ]
                  val eTlv = PkiAsn1.seqTlv [oidTlv PkiOid.aes256Cbc, octTlv iv]
                in (PkiAsn1.seqTlv [oidTlv PkiOid.idPbes2, PkiAsn1.seqTlv [kdfTlv, eTlv]], c) end
              else
                let
                  val k = PkiAsn1.pkcs12Derive {hash = CryptoHash.Sha1, password = password, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Key, dkLen = 5}
                  val iv = PkiAsn1.pkcs12Derive {hash = CryptoHash.Sha1, password = password, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Iv, dkLen = 8}
                  val c = LegacyCipher.rc2CbcEncrypt {key = k, effectiveBits = 40, iv8 = iv, data = scDer}
                  val pbeAlg = PkiAsn1.seqTlv [oidTlv PkiOid.pbeWithShaAnd40BitRc2Cbc, PkiAsn1.seqTlv [octTlv salt, intTlv iters]]
                in (pbeAlg, c) end
            val encData = PkiAsn1.seqTlv [
              intTlv 0,
              PkiAsn1.seqTlv [oidTlv PkiOid.cmsData, encAlgTlv, Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = ct}]
            ]
          in [PkiAsn1.seqTlv [oidTlv PkiOid.cmsEncryptedData, PkiAsn1.ctxTlv (0, [encData])]] end

      val authSafeBytes = Asn1.encodeTlvDer (PkiAsn1.seqTlv (certSafeCi @ keySafeCi))
      val authSafeCi = PkiAsn1.seqTlv [oidTlv PkiOid.cmsData, PkiAsn1.ctxTlv (0, [octTlv authSafeBytes])]
      val macSalt = CryptoRandom.bytes rng 16
      val macIters = 2048
      val (macH, macKdfH, macLen) = if modernPbes2 then (PkiAlg.Sha256, CryptoHash.Sha256, 32) else (PkiAlg.Sha1, CryptoHash.Sha1, 20)
      val macKey = PkiAsn1.pkcs12Derive {hash = macKdfH, password = password, salt = macSalt, iterations = macIters, id = PkiAsn1.Pkcs12Mac, dkLen = macLen}
      val macDigest =
        if modernPbes2 then HmacSha256.mac {key = macKey, message = authSafeBytes}
        else HmacSha1.mac {key = macKey, message = authSafeBytes}
      val macDataTlv = PkiAsn1.seqTlv [
        PkiAsn1.seqTlv [PkiAlg.encodeHashAlgId macH, octTlv macDigest],
        octTlv macSalt,
        intTlv macIters
      ]
    in
      Asn1.encodeTlvDer (PkiAsn1.seqTlv [intTlv 3, authSafeCi, macDataTlv])
    end
end
