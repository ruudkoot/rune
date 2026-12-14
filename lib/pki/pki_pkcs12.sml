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

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}
  fun oidTlv oid = Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}
  fun octTlv bs = Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}
  fun intTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt n))
  val nullTlv = Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}

  fun collectOctetBytes (tlv : Asn1.tlv) : Word8Vector.vector =
    case tlv of
      Asn1.TlvPrimitive {bytes, ...} => bytes
    | Asn1.TlvConstructed {children, ...} => Word8Vector.concat (List.map collectOctetBytes children)

  fun hmacVerify (h : Kdf.kdf_hash, key : Word8Vector.vector, data : Word8Vector.vector, expected : Word8Vector.vector) : bool =
    let
      val ks = Byte.bytesToString key
      val ds = Byte.bytesToString data
      val actual = Byte.stringToBytes (case h of
        Kdf.KdfSha1   => HmacSha1.mac {key = ks, message = ds}
      | Kdf.KdfSha256 => HmacSha256.mac {key = ks, message = ds}
      | Kdf.KdfSha384 => HmacSha384.mac {key = ks, message = ds}
      | Kdf.KdfSha512 => HmacSha512.mac {key = ks, message = ds})
    in ConstantTime.equalBytes (actual, expected) end

  fun decryptPbeContent (lim : PkiConfig.limits, password : string, algTlv : Asn1.tlv, ct : Word8Vector.vector) : Word8Vector.vector =
    case algTlv of
      Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, pTlv], ...} =>
        let val oid = Asn1Oid.decodeContent ob
        in
          if oid = PkiOid.idPbes2 then
            (* Reuse PBES2 decryption via synthetic EncryptedPrivateKeyInfo wrapper? Better: parse PBES2 directly *)
            (case pTlv of
               Asn1.TlvConstructed {children = [Asn1.TlvConstructed {children = kdfCh, ...}, Asn1.TlvConstructed {children = encCh, ...}], ...} =>
                 let
                   val (encOid, encParam) =
                     case encCh of [Asn1.TlvPrimitive {bytes = eo, ...}, ep] => (Asn1Oid.decodeContent eo, ep)
                     | _ => fail (PkiConfig.MalformedDer, "PKI-P12-ENC", "malformed PBES2 cipher")
                   val keyLen =
                     if encOid = PkiOid.aes128Cbc then 16 else if encOid = PkiOid.aes192Cbc then 24
                     else if encOid = PkiOid.aes256Cbc then 32 else if encOid = PkiOid.desEde3Cbc then 24
                     else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-CIPHER", "unsupported PBES2 cipher")
                   val derivedKey =
                     case kdfCh of
                       [Asn1.TlvPrimitive {bytes = ko, ...}, Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = salt, ...} :: iterT :: rest, ...}] =>
                         if Asn1Oid.decodeContent ko = PkiOid.idPbkdf2 then
                           let
                             val iters = case Asn1.fromTlv Asn1Config.ber iterT of Asn1.Integer x => IntInf.toInt x | _ => 2048
                             val () = if iters > #maxPbkdf2Iterations lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-P12-KDF", "PBKDF2 limit exceeded") else ()
                             val prfOid =
                               case List.find (fn Asn1.TlvConstructed _ => true | _ => false) rest of
                                 SOME (Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = po, ...} :: _, ...}) => Asn1Oid.decodeContent po
                               | _ => PkiOid.hmacWithSha1
                             val pw = Byte.stringToBytes password
                           in
                             if prfOid = PkiOid.hmacWithSha256 then Pbkdf2Sha256.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else if prfOid = PkiOid.hmacWithSha384 then Pbkdf2Sha384.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else if prfOid = PkiOid.hmacWithSha512 then Pbkdf2Sha512.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                             else Pbkdf2Sha1.derive {password = pw, salt = salt, iterations = iters, dkLen = keyLen}
                           end
                         else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-KDF", "unsupported PBES2 KDF")
                     | _ => fail (PkiConfig.MalformedDer, "PKI-P12-KDF", "malformed PBES2 KDF")
                   val iv = case encParam of Asn1.TlvPrimitive {bytes = b, ...} => b | _ => fail (PkiConfig.MalformedDer, "PKI-P12-IV", "bad IV")
                 in
                   if encOid = PkiOid.desEde3Cbc then
                     (LegacyCipher.tripleDesCbcDecrypt {key24 = derivedKey, iv8 = iv, data = ct}
                      handle LegacyCipher.LegacyCipherError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "PKCS#12 decryption failed"))
                   else
                     (Aes.cbcDecryptPkcs7 {key = Aes.expandKey derivedKey, iv = iv, data = ct}
                      handle Aes.AesError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "PKCS#12 decryption failed"))
                 end
             | _ => fail (PkiConfig.MalformedDer, "PKI-P12-PBES2", "malformed PBES2-params"))
          else
            let
              val (salt, iters) =
                case pTlv of
                  Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = s, ...}, iTlv], ...} =>
                    let val it = case Asn1.fromTlv Asn1Config.ber iTlv of Asn1.Integer x => IntInf.toInt x | _ => 2048
                    in (s, it) end
                | _ => fail (PkiConfig.MalformedDer, "PKI-P12-PBE", "malformed PKCS#12 PBE params")
              val () = if iters > #maxPbkdf2Iterations lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-P12-KDF", "PKCS#12 PBE iterations exceed limit") else ()
            in
              if oid = PkiOid.pbeWithShaAnd3KeyTripleDesCbc then
                let
                  val k = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Key, dkLen = 24}
                  val iv = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Iv, dkLen = 8}
                in LegacyCipher.tripleDesCbcDecrypt {key24 = k, iv8 = iv, data = ct}
                   handle LegacyCipher.LegacyCipherError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "3DES decrypt failed") end
              else if oid = PkiOid.pbeWithShaAnd40BitRc2Cbc then
                let
                  val k = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Key, dkLen = 5}
                  val iv = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Iv, dkLen = 8}
                in LegacyCipher.rc2CbcDecrypt {key = k, effectiveBits = 40, iv8 = iv, data = ct}
                   handle LegacyCipher.LegacyCipherError _ => fail (PkiConfig.WrongPassword, "PKI-P12-DEC", "RC2 decrypt failed") end
              else if oid = PkiOid.pbeWithShaAnd128BitRc4 then
                let val k = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Key, dkLen = 16}
                in LegacyCipher.rc4Crypt {key = k, data = ct} end
              else fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-ALG", "unsupported PKCS#12 PBE OID " ^ Asn1Oid.toString oid)
            end
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-P12-ALG", "malformed PKCS#12 encryption algorithm")

  fun parse {password, der, limits} : bundle =
    let
      val root = Asn1.parseTlvWith Asn1Config.ber der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-P12", message)
      val (authSafeTlv, macOpt) =
        case root of
          Asn1.TlvConstructed {children = _ :: aSafe :: macRest, ...} => (aSafe, case macRest of m :: _ => SOME m | [] => NONE)
        | _ => fail (PkiConfig.MalformedDer, "PKI-P12", "malformed PFX structure")
      val authSafeBytes =
        case authSafeTlv of
          Asn1.TlvConstructed {children = [_, Asn1.TlvConstructed {children = [oct], ...}], ...} => collectOctetBytes oct
        | _ => fail (PkiConfig.MalformedDer, "PKI-P12-SAFE", "malformed authSafe ContentInfo")

      (* 1. Verify PKCS#12 MacData if present *)
      val () =
        case macOpt of
          NONE => ()
        | SOME (Asn1.TlvConstructed {children = macDigInfo :: Asn1.TlvPrimitive {bytes = macSalt, ...} :: iterRest, ...}) =>
            let
              val iters =
                case iterRest of
                  iT :: _ => (case Asn1.fromTlv Asn1Config.ber iT of Asn1.Integer x => IntInf.toInt x | _ => 1)
                | [] => 1
              val () = if iters > #maxPbkdf2Iterations limits then fail (PkiConfig.SecurityLimitExceeded, "PKI-P12-MAC-LIMIT", "PKCS#12 MAC iterations exceed limit") else ()
              val (digAlgTlv, expDig) =
                case macDigInfo of
                  Asn1.TlvConstructed {children = [a, Asn1.TlvPrimitive {bytes = d, ...}], ...} => (a, d)
                | _ => fail (PkiConfig.MalformedDer, "PKI-P12-MAC", "malformed DigestInfo in MacData")
              val hAlg = PkiAlg.parseHashAlgId digAlgTlv
              val (kdfH, macKeyLen) =
                case hAlg of
                  PkiAlg.Sha1 => (Kdf.KdfSha1, 20)
                | PkiAlg.Sha256 => (Kdf.KdfSha256, 32)
                | PkiAlg.Sha384 => (Kdf.KdfSha384, 48)
                | PkiAlg.Sha512 => (Kdf.KdfSha512, 64)
                | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-P12-MAC", "unsupported PKCS#12 MAC hash")
              val macKey = Kdf.pkcs12Derive {hash = kdfH, password = password, salt = macSalt, iterations = iters, id = Kdf.Pkcs12Mac, dkLen = macKeyLen}
            in
              if not (hmacVerify (kdfH, macKey, authSafeBytes, expDig)) then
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
          Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = ob, ...} :: Asn1.TlvConstructed {children = [valTlv], ...} :: attrRest, ...} =>
            let
              val bagOid = Asn1Oid.decodeContent ob
              val () =
                case attrRest of
                  Asn1.TlvConstructed {children = attrs, ...} :: _ =>
                    List.app (fn a =>
                      case a of
                        Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ao, ...}, Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = av, ...} :: _, ...}], ...} =>
                          if Asn1Oid.decodeContent ao = PkiOid.attrFriendlyName andalso not (isSome (!friendlyRef)) then
                            friendlyRef := SOME (Encoding.decodeBytes (Encoding.Utf16BE, av))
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
                   Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = co, ...}, Asn1.TlvConstructed {children = [oct], ...}], ...} =>
                     if Asn1Oid.decodeContent co = PkiOid.pkcs9X509Cert then
                       let val c = X509.parseDerWith (PkiConfig.WebPkiCompat, limits) (collectOctetBytes oct)
                       in certsRev := c :: !certsRev end
                     else ()
                 | _ => ())
              else ()
            end
        | _ => ()

      fun processSafeContentsBytes (scBytes : Word8Vector.vector) =
        case Asn1.parseTlvWith Asn1Config.ber scBytes of
          Asn1.TlvConstructed {children, ...} => List.app processSafeBag children
        | _ => ()

      val () =
        case Asn1.parseTlvWith Asn1Config.ber authSafeBytes of
          Asn1.TlvConstructed {children = cis, ...} =>
            List.app (fn ci =>
              case ci of
                Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, Asn1.TlvConstructed {children = [content], ...}], ...} =>
                  let val cOid = Asn1Oid.decodeContent ob
                  in
                    if cOid = PkiOid.cmsData then processSafeContentsBytes (collectOctetBytes content)
                    else if cOid = PkiOid.cmsEncryptedData then
                      (case content of
                         Asn1.TlvConstructed {children = [_, Asn1.TlvConstructed {children = [_, encAlg, ctTlv], ...}], ...} =>
                           processSafeContentsBytes (decryptPbeContent (limits, password, encAlg, collectOctetBytes ctTlv))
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
            [Asn1.TlvConstructed {
              tag = Asn1Tag.sequenceTag,
              children = [
                oidTlv PkiOid.attrFriendlyName,
                Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = [
                  Asn1.TlvPrimitive {tag = Asn1Tag.make (Asn1Tag.Universal, false, 30), bytes = Encoding.encodeString (Encoding.Utf16BE, nm)}
                ]}
              ]
            }]
      val attrPart = if null fnAttr then [] else [Asn1.TlvConstructed {tag = Asn1Tag.setTag, children = fnAttr}]

      val keyBags =
        case privateKey of
          NONE => []
        | SOME pk =>
            let
              val encKeyDer = PkiKey.encodeEncryptedPkcs8Der rng {password = password, iterations = 2048, priv = pk}
            in
              [Asn1.TlvConstructed {
                tag = Asn1Tag.sequenceTag,
                children = [
                  oidTlv PkiOid.pkcs12ShroudedKeyBag,
                  Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [Asn1.parseTlvDer encKeyDer]}
                ] @ attrPart
              }]
            end

      val allCerts = (case leafCert of SOME c => [c] | NONE => []) @ caCerts
      val certBags = List.map (fn c =>
        Asn1.TlvConstructed {
          tag = Asn1Tag.sequenceTag,
          children = [
            oidTlv PkiOid.pkcs12CertBag,
            Asn1.TlvConstructed {
              tag = Asn1Tag.context (true, 0),
              children = [Asn1.TlvConstructed {
                tag = Asn1Tag.sequenceTag,
                children = [oidTlv PkiOid.pkcs9X509Cert, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [octTlv (#rawDer c)]}]
              }]
            }
          ]
        }) allCerts

      val keySafeCi =
        if null keyBags then []
        else
          let val scDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = keyBags})
          in [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.cmsData, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [octTlv scDer]}]}] end

      val certSafeCi =
        if null certBags then []
        else
          let
            val scDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = certBags})
            val salt = CryptoRandom.bytes rng 16
            val iters = 2048
            val (encAlgTlv, ct) =
              if modernPbes2 then
                let
                  val iv = CryptoRandom.bytes rng 16
                  val key = Pbkdf2Sha256.derive {password = Byte.stringToBytes password, salt = salt, iterations = iters, dkLen = 32}
                  val c = Aes.cbcEncryptPkcs7 {key = Aes.expandKey key, iv = iv, data = scDer}
                  val kdfTlv = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                    oidTlv PkiOid.idPbkdf2,
                    Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                      octTlv salt, intTlv iters,
                      Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.hmacWithSha256, nullTlv]}
                    ]}
                  ]}
                  val eTlv = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.aes256Cbc, octTlv iv]}
                in (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idPbes2, Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [kdfTlv, eTlv]}]}, c) end
              else
                let
                  val k = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Key, dkLen = 5}
                  val iv = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Iv, dkLen = 8}
                  val c = LegacyCipher.rc2CbcEncrypt {key = k, effectiveBits = 40, iv8 = iv, data = scDer}
                  val pbeAlg = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [
                    oidTlv PkiOid.pbeWithShaAnd40BitRc2Cbc,
                    Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [octTlv salt, intTlv iters]}
                  ]}
                in (pbeAlg, c) end
            val encData = Asn1.TlvConstructed {
              tag = Asn1Tag.sequenceTag,
              children = [
                intTlv 0,
                Asn1.TlvConstructed {
                  tag = Asn1Tag.sequenceTag,
                  children = [oidTlv PkiOid.cmsData, encAlgTlv, Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = ct}]
                }
              ]
            }
          in [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.cmsEncryptedData, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [encData]}]}] end

      val authSafeBytes = Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = certSafeCi @ keySafeCi})
      val authSafeCi = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.cmsData, Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [octTlv authSafeBytes]}]
      }
      val macSalt = CryptoRandom.bytes rng 16
      val macIters = 2048
      val (macH, macKdfH, macLen) = if modernPbes2 then (PkiAlg.Sha256, Kdf.KdfSha256, 32) else (PkiAlg.Sha1, Kdf.KdfSha1, 20)
      val macKey = Kdf.pkcs12Derive {hash = macKdfH, password = password, salt = macSalt, iterations = macIters, id = Kdf.Pkcs12Mac, dkLen = macLen}
      val macDigest = Byte.stringToBytes (
        if modernPbes2 then HmacSha256.mac {key = Byte.bytesToString macKey, message = Byte.bytesToString authSafeBytes}
        else HmacSha1.mac {key = Byte.bytesToString macKey, message = Byte.bytesToString authSafeBytes})
      val macDataTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [PkiAlg.encodeHashAlgId macH, octTlv macDigest]},
          octTlv macSalt,
          intTlv macIters
        ]
      }
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [intTlv 3, authSafeCi, macDataTlv]})
    end
end
