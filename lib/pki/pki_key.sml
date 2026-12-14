(* PkiKey: SPKI, PKCS#8 v1/v2, PKCS#1, SEC 1, RFC 8410, PBES2 + legacy OpenSSL
   encrypted PEM codecs, JWK export, and unified X.509/TLS signing & verification
   (docs/plans/lib/pki.md, M6).

   Implements: PKI_KEY *)
structure PkiKey :> PKI_KEY =
struct
  datatype public_key =
      PubRsa of Rsa.public_key
    | PubEc of {curve : Ec.curve, point : Ec.point}
    | PubEd25519 of Word8Vector.vector
    | PubEd448 of Word8Vector.vector
    | PubX25519 of Word8Vector.vector
    | PubX448 of Word8Vector.vector

  datatype private_key =
      PrivRsa of Rsa.private_key
    | PrivEc of {curve : Ec.curve, d : IntInf.int, pub : Ec.point}
    | PrivEd25519 of {seed : Word8Vector.vector, pub : Word8Vector.vector}
    | PrivEd448 of {seed : Word8Vector.vector, pub : Word8Vector.vector}
    | PrivX25519 of {priv : Word8Vector.vector, pub : Word8Vector.vector}
    | PrivX448 of {priv : Word8Vector.vector, pub : Word8Vector.vector}

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}

  fun publicOf priv =
    case priv of
      PrivRsa r => PubRsa (Rsa.publicOf r)
    | PrivEc {curve, pub, ...} => PubEc {curve = curve, point = pub}
    | PrivEd25519 {pub, ...} => PubEd25519 pub
    | PrivEd448 {pub, ...} => PubEd448 pub
    | PrivX25519 {pub, ...} => PubX25519 pub
    | PrivX448 {pub, ...} => PubX448 pub

  fun keyBits pub =
    case pub of
      PubRsa r => Rsa.keyBits r
    | PubEc {curve = Ec.P256, ...} => 256
    | PubEc {curve = Ec.P384, ...} => 384
    | PubEc {curve = Ec.P521, ...} => 521
    | PubEc {curve = Ec.Secp256k1, ...} => 256
    | PubEd25519 _ => 255
    | PubEd448 _ => 448
    | PubX25519 _ => 255
    | PubX448 _ => 448

  fun equalPublic (a, b) =
    case (a, b) of
      (PubRsa r1, PubRsa r2) => #n r1 = #n r2 andalso #e r1 = #e r2
    | (PubEc e1, PubEc e2) => #curve e1 = #curve e2 andalso #x (#point e1) = #x (#point e2) andalso #y (#point e1) = #y (#point e2)
    | (PubEd25519 x, PubEd25519 y) => x = y
    | (PubEd448 x, PubEd448 y) => x = y
    | (PubX25519 x, PubX25519 y) => x = y
    | (PubX448 x, PubX448 y) => x = y
    | _ => false

  fun oidTlv oid = Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}
  val nullTlv = Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}
  fun bitStringTlv (bs : Word8Vector.vector) =
    Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], bs]}
  fun octetStringTlv (bs : Word8Vector.vector) =
    Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}
  fun intTlv (n : IntInf.int) = Asn1.toTlv Asn1Config.der (Asn1.Integer n)

  fun curveFromOid oid =
    if oid = PkiOid.secp256r1 then SOME Ec.P256
    else if oid = PkiOid.secp384r1 then SOME Ec.P384
    else if oid = PkiOid.secp521r1 then SOME Ec.P521
    else if oid = PkiOid.secp256k1 then SOME Ec.Secp256k1
    else NONE

  fun curveToOid Ec.P256 = PkiOid.secp256r1
    | curveToOid Ec.P384 = PkiOid.secp384r1
    | curveToOid Ec.P521 = PkiOid.secp521r1
    | curveToOid Ec.Secp256k1 = PkiOid.secp256k1

  fun parseBitStringBytes (Asn1.TlvPrimitive {tag, bytes}) =
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 3 andalso Word8Vector.length bytes >= 1 then
          if Word8Vector.sub (bytes, 0) <> 0w0 then
            fail (PkiConfig.MalformedDer, "PKI-KEY-BITS", "public key BIT STRING must have 0 unused bits")
          else Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
        else fail (PkiConfig.MalformedDer, "PKI-KEY-BITS", "expected BIT STRING")
    | parseBitStringBytes _ = fail (PkiConfig.MalformedDer, "PKI-KEY-BITS", "expected primitive BIT STRING")

  fun parseRsaPubDer (lim : PkiConfig.limits, der : Word8Vector.vector) : Rsa.public_key =
    case (Asn1.parseDer der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-RSA-PUB", message)) of
      Asn1.Sequence [Asn1.Integer n, Asn1.Integer e] =>
        let
          val bits = BigIntCrypto.bitLength n
          val () = if bits > #maxRsaBits lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-RSA-BITS", "RSA modulus exceeds maxRsaBits") else ()
          val pk = {n = n, e = e}
        in
          if Rsa.validatePublicKey {minBits = 512, maxBits = #maxRsaBits lim} pk then pk
          else fail (PkiConfig.MalformedDer, "PKI-RSA-PUB", "invalid RSA public key parameters")
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-RSA-PUB", "RSAPublicKey must be SEQUENCE { n, e }")

  fun parseSpkiTlv (lim : PkiConfig.limits) (tlv : Asn1.tlv) : public_key =
    case tlv of
      Asn1.TlvConstructed {tag, children = [Asn1.TlvConstructed {children = algCh, ...}, bsTlv]} =>
        if #tagClass tag <> Asn1Tag.Universal orelse #number tag <> IntInf.fromInt 16 then
          fail (PkiConfig.MalformedDer, "PKI-SPKI", "SubjectPublicKeyInfo must be SEQUENCE")
        else
          let
            val (algOid, paramOpt) =
              case algCh of
                [Asn1.TlvPrimitive {bytes = ob, ...}] => (Asn1Oid.decodeContent ob, NONE)
              | [Asn1.TlvPrimitive {bytes = ob, ...}, p] => (Asn1Oid.decodeContent ob, SOME p)
              | _ => fail (PkiConfig.MalformedDer, "PKI-SPKI-ALG", "malformed SPKI AlgorithmIdentifier")
            val keyBytes = parseBitStringBytes bsTlv
          in
            if algOid = PkiOid.rsaEncryption orelse algOid = PkiOid.rsassaPss orelse algOid = PkiOid.rsaesOaep then
              PubRsa (parseRsaPubDer (lim, keyBytes))
            else if algOid = PkiOid.idEcPublicKey then
              (case paramOpt of
                 SOME (Asn1.TlvPrimitive {tag = pt, bytes = pb}) =>
                   if #tagClass pt = Asn1Tag.Universal andalso #number pt = IntInf.fromInt 6 then
                     let val cOid = Asn1Oid.decodeContent pb
                     in
                       case curveFromOid cOid of
                         NONE => fail (PkiConfig.UnsupportedAlgorithm, "PKI-EC-CURVE", "unsupported EC curve OID " ^ Asn1Oid.toString cOid)
                       | SOME c =>
                           (case Ec.decodePoint c keyBytes of
                              SOME ptVal => PubEc {curve = c, point = ptVal}
                            | NONE => fail (PkiConfig.MalformedDer, "PKI-EC-PT", "invalid EC public key point"))
                     end
                   else fail (PkiConfig.MalformedDer, "PKI-EC-PARAM", "EC key parameter must be namedCurve OID")
               | _ => fail (PkiConfig.MalformedDer, "PKI-EC-PARAM", "missing namedCurve OID on EC key"))
            else if algOid = PkiOid.idEd25519 then
              if Word8Vector.length keyBytes = 32 then PubEd25519 keyBytes
              else fail (PkiConfig.MalformedDer, "PKI-ED25519", "Ed25519 public key must be 32 bytes")
            else if algOid = PkiOid.idEd448 then
              if Word8Vector.length keyBytes = 57 then PubEd448 keyBytes
              else fail (PkiConfig.MalformedDer, "PKI-ED448", "Ed448 public key must be 57 bytes")
            else if algOid = PkiOid.idX25519 then
              if Word8Vector.length keyBytes = 32 then PubX25519 keyBytes
              else fail (PkiConfig.MalformedDer, "PKI-X25519", "X25519 public key must be 32 bytes")
            else if algOid = PkiOid.idX448 then
              if Word8Vector.length keyBytes = 56 then PubX448 keyBytes
              else fail (PkiConfig.MalformedDer, "PKI-X448", "X448 public key must be 56 bytes")
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-SPKI-OID", "unsupported public key OID " ^ Asn1Oid.toString algOid)
          end
    | _ => fail (PkiConfig.MalformedDer, "PKI-SPKI", "malformed SubjectPublicKeyInfo")

  fun parseSpkiDer lim der =
    parseSpkiTlv lim (Asn1.parseTlvDer der
      handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-SPKI-DER", message))

  fun spkiKeyBitBytes (pub : public_key) : Word8Vector.vector =
    case pub of
      PubRsa {n, e} => Asn1.encodeDer (Asn1.Sequence [Asn1.Integer n, Asn1.Integer e])
    | PubEc {curve, point} => Ec.encodePoint curve {compressed = false} point
    | PubEd25519 bs => bs
    | PubEd448 bs => bs
    | PubX25519 bs => bs
    | PubX448 bs => bs

  fun encodeSpkiTlv (pub : public_key) : Asn1.tlv =
    let
      val algTlv =
        case pub of
          PubRsa _ => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.rsaEncryption, nullTlv]}
        | PubEc {curve, ...} => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idEcPublicKey, oidTlv (curveToOid curve)]}
        | PubEd25519 _ => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idEd25519]}
        | PubEd448 _ => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idEd448]}
        | PubX25519 _ => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idX25519]}
        | PubX448 _ => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idX448]}
    in
      Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [algTlv, bitStringTlv (spkiKeyBitBytes pub)]}
    end

  fun encodeSpkiDer pub = Asn1.encodeTlvDer (encodeSpkiTlv pub)

  fun parsePublicPem lim pem =
    let
      val blk = Asn1.parsePem pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-PUB-PEM", message)
    in
      if #label blk = "PUBLIC KEY" then parseSpkiDer lim (#bytes blk)
      else if #label blk = "RSA PUBLIC KEY" then PubRsa (parseRsaPubDer (lim, #bytes blk))
      else fail (PkiConfig.MalformedPem, "PKI-PUB-PEM", "unexpected PEM label '" ^ #label blk ^ "'")
    end

  fun encodePublicPem pub =
    Asn1.encodePem {label = "PUBLIC KEY", headers = [], bytes = encodeSpkiDer pub}

  fun spkiSha256 pub = Sha256.digestBytes (encodeSpkiDer pub)
  fun subjectKeyIdSha1 pub = Sha1.digestBytes (spkiKeyBitBytes pub)

  fun toJwkParams pub =
    let
      fun b64u v = Base64.encodeWith {alphabet = Base64.UrlSafe, pad = false} v
    in
      case pub of
        PubRsa {n, e} =>
          [("kty", "RSA"),
           ("n", b64u (BigIntCrypto.i2osp (n, BigIntCrypto.byteLength n))),
           ("e", b64u (BigIntCrypto.i2osp (e, BigIntCrypto.byteLength e)))]
      | PubEc {curve, point = {x, y}} =>
          let
            val clen = Ec.coordByteLen curve
            val crv = case curve of Ec.P256 => "P-256" | Ec.P384 => "P-384" | Ec.P521 => "P-521" | Ec.Secp256k1 => "secp256k1"
          in [("kty", "EC"), ("crv", crv), ("x", b64u (BigIntCrypto.i2osp (x, clen))), ("y", b64u (BigIntCrypto.i2osp (y, clen)))] end
      | PubEd25519 bs => [("kty", "OKP"), ("crv", "Ed25519"), ("x", b64u bs)]
      | PubEd448 bs   => [("kty", "OKP"), ("crv", "Ed448"), ("x", b64u bs)]
      | PubX25519 bs  => [("kty", "OKP"), ("crv", "X25519"), ("x", b64u bs)]
      | PubX448 bs    => [("kty", "OKP"), ("crv", "X448"), ("x", b64u bs)]
    end

  (* ---- Private Key Codecs ---- *)

  fun parseRsaPrivDer (lim : PkiConfig.limits, der : Word8Vector.vector) : Rsa.private_key =
    case (Asn1.parseDer der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-RSA-PRIV", message)) of
      Asn1.Sequence (Asn1.Integer _ :: Asn1.Integer n :: Asn1.Integer e :: Asn1.Integer d
                     :: Asn1.Integer p :: Asn1.Integer q :: Asn1.Integer dP :: Asn1.Integer dQ :: Asn1.Integer qInv :: _) =>
        let
          val () = if BigIntCrypto.bitLength n > #maxRsaBits lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-RSA-BITS", "RSA private key exceeds maxRsaBits") else ()
        in {n = n, e = e, d = d, p = SOME p, q = SOME q, dP = SOME dP, dQ = SOME dQ, qInv = SOME qInv} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-RSA-PRIV", "malformed PKCS#1 RSAPrivateKey")

  fun parseSec1EcPrivDer (curveHint : Ec.curve option, der : Word8Vector.vector) : private_key =
    case (Asn1.parseTlvDer der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EC-PRIV", message)) of
      Asn1.TlvConstructed {children = _ :: Asn1.TlvPrimitive {bytes = privBytes, ...} :: rest, ...} =>
        let
          fun findCurve [] = curveHint
            | findCurve (Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {bytes = ob, ...}]} :: r) =
                if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
                  (case curveFromOid (Asn1Oid.decodeContent ob) of SOME c => SOME c | NONE => findCurve r)
                else findCurve r
            | findCurve (_ :: r) = findCurve r
        in
          case findCurve rest of
            NONE => fail (PkiConfig.UnsupportedAlgorithm, "PKI-EC-CURVE", "unknown or missing EC curve in SEC 1 private key")
          | SOME c =>
              let
                val d = BigIntCrypto.os2ip privBytes
                val pub = Ec.publicFromScalar c d
                  handle Ec.EcError {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EC-SCALAR", message)
              in PrivEc {curve = c, d = d, pub = pub} end
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EC-PRIV", "malformed SEC 1 ECPrivateKey")

  fun parsePkcs8Tlv (lim : PkiConfig.limits, tlv : Asn1.tlv) : private_key =
    case tlv of
      Asn1.TlvConstructed {tag, children = _ :: Asn1.TlvConstructed {children = algCh, ...} :: Asn1.TlvPrimitive {bytes = innerBytes, ...} :: _} =>
        if #tagClass tag <> Asn1Tag.Universal orelse #number tag <> IntInf.fromInt 16 then
          fail (PkiConfig.MalformedDer, "PKI-PKCS8", "PrivateKeyInfo must be SEQUENCE")
        else
          let
            val (algOid, paramOpt) =
              case algCh of
                [Asn1.TlvPrimitive {bytes = ob, ...}] => (Asn1Oid.decodeContent ob, NONE)
              | [Asn1.TlvPrimitive {bytes = ob, ...}, p] => (Asn1Oid.decodeContent ob, SOME p)
              | _ => fail (PkiConfig.MalformedDer, "PKI-PKCS8-ALG", "malformed PKCS#8 AlgorithmIdentifier")
            fun unwrapOctet bs =
              case Asn1.parseTlvDer bs of
                Asn1.TlvPrimitive {tag = ot, bytes = raw} =>
                  if #tagClass ot = Asn1Tag.Universal andalso #number ot = IntInf.fromInt 4 then raw
                  else fail (PkiConfig.MalformedDer, "PKI-PKCS8-OCT", "expected OCTET STRING inner key")
              | _ => fail (PkiConfig.MalformedDer, "PKI-PKCS8-OCT", "expected primitive OCTET STRING inner key")
          in
            if algOid = PkiOid.rsaEncryption orelse algOid = PkiOid.rsassaPss then
              PrivRsa (parseRsaPrivDer (lim, innerBytes))
            else if algOid = PkiOid.idEcPublicKey then
              let
                val cHint =
                  case paramOpt of
                    SOME (Asn1.TlvPrimitive {bytes = pb, ...}) => (curveFromOid (Asn1Oid.decodeContent pb) handle _ => NONE)
                  | _ => NONE
              in parseSec1EcPrivDer (cHint, innerBytes) end
            else if algOid = PkiOid.idEd25519 then
              let val seed = unwrapOctet innerBytes
              in
                if Word8Vector.length seed = 32 then PrivEd25519 {seed = seed, pub = Ec.ed25519PublicFromSeed seed}
                else fail (PkiConfig.MalformedDer, "PKI-ED25519", "Ed25519 seed must be 32 bytes")
              end
            else if algOid = PkiOid.idEd448 then
              let val seed = unwrapOctet innerBytes
              in
                if Word8Vector.length seed = 57 then PrivEd448 {seed = seed, pub = Ec.ed448PublicFromSeed seed}
                else fail (PkiConfig.MalformedDer, "PKI-ED448", "Ed448 seed must be 57 bytes")
              end
            else if algOid = PkiOid.idX25519 then
              let val p = unwrapOctet innerBytes
              in
                if Word8Vector.length p = 32 then PrivX25519 {priv = p, pub = Ec.x25519Base p}
                else fail (PkiConfig.MalformedDer, "PKI-X25519", "X25519 key must be 32 bytes")
              end
            else if algOid = PkiOid.idX448 then
              let val p = unwrapOctet innerBytes
              in
                if Word8Vector.length p = 56 then PrivX448 {priv = p, pub = Ec.x448Base p}
                else fail (PkiConfig.MalformedDer, "PKI-X448", "X448 key must be 56 bytes")
              end
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PKCS8-OID", "unsupported PKCS#8 OID " ^ Asn1Oid.toString algOid)
          end
    | _ => fail (PkiConfig.MalformedDer, "PKI-PKCS8", "malformed PKCS#8 PrivateKeyInfo")

  fun parsePrivateDer lim der =
    let
      val tlv = Asn1.parseTlvDer der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-PRIV-DER", message)
    in
      case tlv of
        Asn1.TlvConstructed {children = Asn1.TlvPrimitive _ :: Asn1.TlvConstructed _ :: Asn1.TlvPrimitive _ :: _, ...} =>
          parsePkcs8Tlv (lim, tlv)
      | Asn1.TlvConstructed {children = Asn1.TlvPrimitive _ :: Asn1.TlvPrimitive {tag = t2, ...} :: _, ...} =>
          if #number t2 = IntInf.fromInt 4 then parseSec1EcPrivDer (NONE, der)
          else PrivRsa (parseRsaPrivDer (lim, der))
      | _ => fail (PkiConfig.MalformedDer, "PKI-PRIV-DER", "unrecognized private key DER structure")
    end

  (* ---- PBES2 Decryption (RFC 8018: PBKDF2 / scrypt + AES-128/192/256-CBC/GCM or 3DES-CBC) ---- *)

  fun decryptPbes2 (lim : PkiConfig.limits, password : string, paramsTlv : Asn1.tlv, ciphertext : Word8Vector.vector) : Word8Vector.vector =
    case paramsTlv of
      Asn1.TlvConstructed {children = [Asn1.TlvConstructed {children = kdfCh, ...}, Asn1.TlvConstructed {children = encCh, ...}], ...} =>
        let
          val (encOid, encParam) =
            case encCh of
              [Asn1.TlvPrimitive {bytes = ob, ...}, p] => (Asn1Oid.decodeContent ob, p)
            | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-ENC", "malformed PBES2 encryptionScheme")
          val defaultKeyLen =
            if encOid = PkiOid.aes128Cbc orelse encOid = PkiOid.aes128Gcm then 16
            else if encOid = PkiOid.aes192Cbc then 24
            else if encOid = PkiOid.aes256Cbc orelse encOid = PkiOid.aes256Gcm then 32
            else if encOid = PkiOid.desEde3Cbc then 24
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-CIPHER", "unsupported PBES2 cipher OID " ^ Asn1Oid.toString encOid)
          val (kdfOid, kdfParam) =
            case kdfCh of
              [Asn1.TlvPrimitive {bytes = ob, ...}, p] => (Asn1Oid.decodeContent ob, p)
            | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-KDF", "malformed PBES2 keyDerivationFunc")
          val pwBytes = Byte.stringToBytes password
          val derivedKey =
            if kdfOid = PkiOid.idPbkdf2 then
              (case kdfParam of
                 Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = salt, ...} :: iterTlv :: rest, ...} =>
                   let
                     val iters = case Asn1.fromTlv Asn1Config.der iterTlv of Asn1.Integer n => IntInf.toInt n | _ => fail (PkiConfig.MalformedDer, "PKI-PBKDF2", "bad iterationCount")
                     val () = if iters < 1 orelse iters > #maxPbkdf2Iterations lim then
                                fail (PkiConfig.SecurityLimitExceeded, "PKI-PBKDF2-LIMIT", "PBKDF2 iterations exceed limit")
                              else ()
                     val (dkLen, prfOid) =
                       case rest of
                         [] => (defaultKeyLen, PkiOid.hmacWithSha1)
                       | [Asn1.TlvPrimitive {tag = kt, ...}] =>
                           if #number kt = IntInf.fromInt 2 then
                             (case Asn1.fromTlv Asn1Config.der (hd rest) of Asn1.Integer k => (IntInf.toInt k, PkiOid.hmacWithSha1) | _ => (defaultKeyLen, PkiOid.hmacWithSha1))
                           else (defaultKeyLen, PkiOid.hmacWithSha1)
                       | [Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = po, ...} :: _, ...}] =>
                           (defaultKeyLen, Asn1Oid.decodeContent po)
                       | [kTlv, Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = po, ...} :: _, ...}] =>
                           let val k = case Asn1.fromTlv Asn1Config.der kTlv of Asn1.Integer x => IntInf.toInt x | _ => defaultKeyLen
                           in (k, Asn1Oid.decodeContent po) end
                       | _ => (defaultKeyLen, PkiOid.hmacWithSha1)
                   in
                     if prfOid = PkiOid.hmacWithSha1 then Pbkdf2Sha1.derive {password = pwBytes, salt = salt, iterations = iters, dkLen = dkLen}
                     else if prfOid = PkiOid.hmacWithSha256 then Pbkdf2Sha256.derive {password = pwBytes, salt = salt, iterations = iters, dkLen = dkLen}
                     else if prfOid = PkiOid.hmacWithSha384 then Pbkdf2Sha384.derive {password = pwBytes, salt = salt, iterations = iters, dkLen = dkLen}
                     else if prfOid = PkiOid.hmacWithSha512 then Pbkdf2Sha512.derive {password = pwBytes, salt = salt, iterations = iters, dkLen = dkLen}
                     else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBKDF2-PRF", "unsupported PBKDF2 PRF")
                   end
               | _ => fail (PkiConfig.MalformedDer, "PKI-PBKDF2", "malformed PBKDF2-params"))
            else if kdfOid = PkiOid.idScrypt then
              (case kdfParam of
                 Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = salt, ...} :: nT :: rT :: pT :: rest, ...} =>
                   let
                     fun toI t = case Asn1.fromTlv Asn1Config.der t of Asn1.Integer x => IntInf.toInt x | _ => fail (PkiConfig.MalformedDer, "PKI-SCRYPT", "expected INTEGER")
                     val kLim : Kdf.kdf_limits = {
                       maxArgon2MemoryKiB = #maxArgon2MemoryKiB lim, maxArgon2Iterations = 16, maxArgon2Lanes = 16,
                       maxScryptN = #maxScryptN lim, maxScryptR = 32, maxScryptP = 16
                     }
                     val dkLen = case rest of kT :: _ => toI kT | [] => defaultKeyLen
                   in
                     Kdf.scrypt kLim {password = pwBytes, salt = salt, n = toI nT, r = toI rT, p = toI pT, dkLen = dkLen}
                     handle Kdf.KdfError {code = "KDF-LIMIT", message} => fail (PkiConfig.SecurityLimitExceeded, "PKI-SCRYPT-LIMIT", message)
                          | Kdf.KdfError {message, ...} => fail (PkiConfig.MalformedDer, "PKI-SCRYPT", message)
                   end
               | _ => fail (PkiConfig.MalformedDer, "PKI-SCRYPT", "malformed scrypt-params"))
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-KDF", "unsupported PBES2 KDF OID " ^ Asn1Oid.toString kdfOid)
        in
          if encOid = PkiOid.aes128Cbc orelse encOid = PkiOid.aes192Cbc orelse encOid = PkiOid.aes256Cbc then
            (case encParam of
               Asn1.TlvPrimitive {bytes = iv, ...} =>
                 (Aes.cbcDecryptPkcs7 {key = Aes.expandKey derivedKey, iv = iv, data = ciphertext}
                  handle Aes.AesError _ => fail (PkiConfig.WrongPassword, "PKI-PBES2-DEC", "PBES2 AES-CBC decryption failed (wrong password)"))
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-IV", "expected OCTET STRING IV"))
          else if encOid = PkiOid.desEde3Cbc then
            (case encParam of
               Asn1.TlvPrimitive {bytes = iv, ...} =>
                 (LegacyCipher.tripleDesCbcDecrypt {key24 = derivedKey, iv8 = iv, data = ciphertext}
                  handle LegacyCipher.LegacyCipherError _ => fail (PkiConfig.WrongPassword, "PKI-PBES2-DEC", "PBES2 3DES-CBC decryption failed"))
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-IV", "expected OCTET STRING IV"))
          else if encOid = PkiOid.aes128Gcm orelse encOid = PkiOid.aes256Gcm then
            (case encParam of
               Asn1.TlvConstructed {children = Asn1.TlvPrimitive {bytes = iv, ...} :: _, ...} =>
                 let val n = Word8Vector.length ciphertext
                 in
                   if n < 16 then fail (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "truncated AES-GCM ciphertext")
                   else
                     Aes.gcmDecrypt {
                       key = Aes.expandKey derivedKey, iv = iv, aad = Word8Vector.fromList [],
                       ciphertext = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, 0, SOME (n - 16))),
                       tag = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, n - 16, SOME 16))
                     }
                     handle Aes.AesError _ => fail (PkiConfig.WrongPassword, "PKI-PBES2-GCM", "PBES2 AES-GCM authentication failed")
                 end
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "malformed GCMParameters"))
          else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-CIPHER", "unsupported PBES2 cipher")
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2", "malformed PBES2-params")

  fun parseEncryptedPrivateDer {password, der, limits} =
    case (Asn1.parseTlvDer der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EPK8", message)) of
      Asn1.TlvConstructed {children = [Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, pTlv], ...}, Asn1.TlvPrimitive {bytes = ct, ...}], ...} =>
        let val algOid = Asn1Oid.decodeContent ob
        in
          if algOid = PkiOid.idPbes2 then
            parsePrivateDer limits (decryptPbes2 (limits, password, pTlv, ct))
          else if algOid = PkiOid.pbeWithShaAnd3KeyTripleDesCbc then
            (case pTlv of
               Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = salt, ...}, iterTlv], ...} =>
                 let
                   val iters = case Asn1.fromTlv Asn1Config.der iterTlv of Asn1.Integer x => IntInf.toInt x | _ => 2048
                   val () = if iters > #maxPbkdf2Iterations limits then fail (PkiConfig.SecurityLimitExceeded, "PKI-PBE-LIMIT", "PKCS#12 PBE iterations exceed limit") else ()
                   val k24 = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Key, dkLen = 24}
                   val iv8 = Kdf.pkcs12Derive {hash = Kdf.KdfSha1, password = password, salt = salt, iterations = iters, id = Kdf.Pkcs12Iv, dkLen = 8}
                   val pt = LegacyCipher.tripleDesCbcDecrypt {key24 = k24, iv8 = iv8, data = ct}
                     handle LegacyCipher.LegacyCipherError _ => fail (PkiConfig.WrongPassword, "PKI-PBE-DEC", "PKCS#12 3DES decryption failed")
                 in parsePrivateDer limits pt end
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBE", "malformed PKCS#12 PBE parameters"))
          else fail (PkiConfig.UnsupportedAlgorithm, "PKI-EPK8-ALG", "unsupported EncryptedPrivateKeyInfo OID " ^ Asn1Oid.toString algOid)
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EPK8", "malformed EncryptedPrivateKeyInfo")

  (* Legacy OpenSSL PEM EVP_BytesToKey(MD5) decryption for Proc-Type: 4,ENCRYPTED *)
  fun evpBytesToKeyMd5 (password : string, salt8 : Word8Vector.vector, keyLen : int) : Word8Vector.vector =
    let
      val pw = Byte.stringToBytes password
      val buf = ByteBuf.new keyLen
      fun lp prev =
        if ByteBuf.length buf >= keyLen then
          Word8VectorSlice.vector (Word8VectorSlice.slice (ByteBuf.toVector buf, 0, SOME keyLen))
        else
          let val d = Md5.digestBytes (Word8Vector.concat [prev, pw, salt8])
          in ByteBuf.pushBytes (buf, d); lp d end
    in lp (Word8Vector.fromList []) end

  fun parsePrivatePem {password, pem, limits} =
    let
      val blk = Asn1.parsePem pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-PRIV-PEM", message)
      val lbl = #label blk
      fun findHeader k = Option.map #2 (List.find (fn (hk, _) => Ascii.toLower hk = Ascii.toLower k) (#headers blk))
    in
      if lbl = "ENCRYPTED PRIVATE KEY" then
        (case password of
           SOME pw => parseEncryptedPrivateDer {password = pw, der = #bytes blk, limits = limits}
         | NONE => fail (PkiConfig.WrongPassword, "PKI-PRIV-PW", "password required for ENCRYPTED PRIVATE KEY"))
      else
        case findHeader "DEK-Info" of
          SOME dek =>
            (case password of
               NONE => fail (PkiConfig.WrongPassword, "PKI-PRIV-PW", "password required for legacy encrypted PEM")
             | SOME pw =>
                 (case String.fields (fn c => c = #",") (Ascii.trim dek) of
                    [cipherName, ivHex] =>
                      (let
                         val iv = case Hex.toBytes (Ascii.trim ivHex) of SOME s => Byte.stringToBytes s | NONE => fail (PkiConfig.MalformedPem, "PKI-DEK-IV", "invalid DEK-Info IV hex")
                         val salt8 = Word8VectorSlice.vector (Word8VectorSlice.slice (iv, 0, SOME (Int.min (8, Word8Vector.length iv))))
                         val cn = Ascii.toUpper (Ascii.trim cipherName)
                         val pt =
                           if cn = "AES-128-CBC" then Aes.cbcDecryptPkcs7 {key = Aes.expandKey (evpBytesToKeyMd5 (pw, salt8, 16)), iv = iv, data = #bytes blk}
                           else if cn = "AES-192-CBC" then Aes.cbcDecryptPkcs7 {key = Aes.expandKey (evpBytesToKeyMd5 (pw, salt8, 24)), iv = iv, data = #bytes blk}
                           else if cn = "AES-256-CBC" then Aes.cbcDecryptPkcs7 {key = Aes.expandKey (evpBytesToKeyMd5 (pw, salt8, 32)), iv = iv, data = #bytes blk}
                           else if cn = "DES-EDE3-CBC" then LegacyCipher.tripleDesCbcDecrypt {key24 = evpBytesToKeyMd5 (pw, salt8, 24), iv8 = iv, data = #bytes blk}
                           else fail (PkiConfig.UnsupportedAlgorithm, "PKI-DEK-ALG", "unsupported PEM DEK-Info cipher " ^ cipherName)
                       in parsePrivateDer limits pt end
                       handle Aes.AesError _ => fail (PkiConfig.WrongPassword, "PKI-DEK-DEC", "encrypted PEM decryption failed")
                            | LegacyCipher.LegacyCipherError _ => fail (PkiConfig.WrongPassword, "PKI-DEK-DEC", "encrypted PEM decryption failed"))
                  | _ => fail (PkiConfig.MalformedPem, "PKI-DEK", "malformed DEK-Info header")))
        | NONE =>
            if lbl = "PRIVATE KEY" orelse lbl = "RSA PRIVATE KEY" orelse lbl = "EC PRIVATE KEY" then
              parsePrivateDer limits (#bytes blk)
            else fail (PkiConfig.MalformedPem, "PKI-PRIV-PEM", "unexpected PEM label '" ^ lbl ^ "'")
    end

  fun encodePkcs8Der (priv : private_key) : Word8Vector.vector =
    let
      val (algTlv, keyOctets) =
        case priv of
          PrivRsa r =>
            let
              val i0 = IntInf.fromInt 0
              val pkcs1 = Asn1.encodeDer (Asn1.Sequence [
                Asn1.Integer i0, Asn1.Integer (#n r), Asn1.Integer (#e r), Asn1.Integer (#d r),
                Asn1.Integer (Option.getOpt (#p r, i0)), Asn1.Integer (Option.getOpt (#q r, i0)),
                Asn1.Integer (Option.getOpt (#dP r, i0)), Asn1.Integer (Option.getOpt (#dQ r, i0)),
                Asn1.Integer (Option.getOpt (#qInv r, i0))
              ])
            in (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.rsaEncryption, nullTlv]}, pkcs1) end
        | PrivEc {curve, d, pub} =>
            let
              val clen = Ec.coordByteLen curve
              val sec1 = Asn1.encodeTlvDer (Asn1.TlvConstructed {
                tag = Asn1Tag.sequenceTag,
                children = [
                  intTlv (IntInf.fromInt 1),
                  octetStringTlv (BigIntCrypto.i2osp (d, clen)),
                  Asn1.TlvConstructed {tag = Asn1Tag.context (true, 1), children = [bitStringTlv (Ec.encodePoint curve {compressed = false} pub)]}
                ]
              })
            in (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idEcPublicKey, oidTlv (curveToOid curve)]}, sec1) end
        | PrivEd25519 {seed, ...} =>
            (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idEd25519]}, Asn1.encodeTlvDer (octetStringTlv seed))
        | PrivEd448 {seed, ...} =>
            (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idEd448]}, Asn1.encodeTlvDer (octetStringTlv seed))
        | PrivX25519 {priv = p, ...} =>
            (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idX25519]}, Asn1.encodeTlvDer (octetStringTlv p))
        | PrivX448 {priv = p, ...} =>
            (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.idX448]}, Asn1.encodeTlvDer (octetStringTlv p))
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [intTlv (IntInf.fromInt 0), algTlv, octetStringTlv keyOctets]
      })
    end

  fun encodeEncryptedPkcs8Der rng {password, iterations, priv} =
    let
      val salt = CryptoRandom.bytes rng 16
      val iv = CryptoRandom.bytes rng 16
      val key = Pbkdf2Sha256.derive {password = Byte.stringToBytes password, salt = salt, iterations = iterations, dkLen = 32}
      val ct = Aes.cbcEncryptPkcs7 {key = Aes.expandKey key, iv = iv, data = encodePkcs8Der priv}
      val kdfTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          oidTlv PkiOid.idPbkdf2,
          Asn1.TlvConstructed {
            tag = Asn1Tag.sequenceTag,
            children = [
              octetStringTlv salt,
              intTlv (IntInf.fromInt iterations),
              Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.hmacWithSha256, nullTlv]}
            ]
          }
        ]
      }
      val encTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.aes256Cbc, octetStringTlv iv]
      }
      val pbes2Alg = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [oidTlv PkiOid.idPbes2, Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [kdfTlv, encTlv]}]
      }
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [pbes2Alg, octetStringTlv ct]
      })
    end

  fun encodePrivatePem priv = Asn1.encodePem {label = "PRIVATE KEY", headers = [], bytes = encodePkcs8Der priv}
  fun encodeEncryptedPrivatePem rng spec = Asn1.encodePem {label = "ENCRYPTED PRIVATE KEY", headers = [], bytes = encodeEncryptedPkcs8Der rng spec}

  (* ---- Unified Sign / Verify ---- *)

  fun toRsaHash h =
    case h of
      PkiAlg.Sha1 => Rsa.Sha1 | PkiAlg.Sha224 => Rsa.Sha224 | PkiAlg.Sha256 => Rsa.Sha256
    | PkiAlg.Sha384 => Rsa.Sha384 | PkiAlg.Sha512 => Rsa.Sha512
    | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-RSA-HASH", "unsupported hash for RSA")

  fun toEcHash h =
    case h of
      PkiAlg.Sha1 => Ec.Sha1 | PkiAlg.Sha224 => Ec.Sha224 | PkiAlg.Sha256 => Ec.Sha256
    | PkiAlg.Sha384 => Ec.Sha384 | PkiAlg.Sha512 => Ec.Sha512
    | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-EC-HASH", "unsupported hash for ECDSA")

  fun signCore (derEcdsa : bool) (rng : CryptoRandom.source) {key, alg, data} =
    case (key, alg) of
      (PrivRsa r, PkiAlg.RsaPkcs1 h) => Rsa.signPkcs1v15 rng {key = r, hash = toRsaHash h, message = data}
    | (PrivRsa r, PkiAlg.RsaPss {hash, mgfHash, saltLen}) =>
        Rsa.signPss rng {key = r, hash = toRsaHash hash, mgfHash = toRsaHash mgfHash, saltLen = saltLen, message = data}
    | (PrivEc {curve, d, ...}, PkiAlg.Ecdsa h) =>
        let val s = Ec.ecdsaSign {curve = curve, hash = toEcHash h, privateScalar = d, message = data}
        in if derEcdsa then Ec.ecdsaSigToDer s else Ec.ecdsaSigToRaw curve s end
    | (PrivEd25519 {seed, ...}, PkiAlg.Ed25519) => Ec.ed25519Sign {seed32 = seed, message = data}
    | (PrivEd448 {seed, ...}, PkiAlg.Ed448) => Ec.ed448Sign {seed57 = seed, context = Word8Vector.fromList [], message = data}
    | _ => fail (PkiConfig.KeyMismatch, "PKI-SIGN-MISMATCH", "private key type does not match signature algorithm " ^ PkiAlg.sigAlgToString alg)

  fun verifyCore (derEcdsa : bool) {key, alg, data, sigBytes} =
    (case (key, alg) of
       (PubRsa r, PkiAlg.RsaPkcs1 PkiAlg.Md5) =>
         (* Legacy MD5-RSA for historical root/PKITS verification only *)
         let
           val kLen = BigIntCrypto.byteLength (#n r)
         in
           if kLen < 64 orelse Word8Vector.length sigBytes <> kLen then false
           else
             let
               val s = BigIntCrypto.os2ip sigBytes
               val m = BigIntCrypto.modPow (s, #e r, #n r)
               val emGot = BigIntCrypto.i2osp (m, kLen)
               val prefix = Byte.stringToBytes (Option.valOf (Hex.toBytes "3020300c06082a864886f70d020505000410"))
               val t = Word8Vector.concat [prefix, Md5.digestBytes data]
               val psLen = kLen - Word8Vector.length t - 3
               val emExp = Word8Vector.concat [Word8Vector.fromList [0w0, 0w1], Word8Vector.tabulate (psLen, fn _ => 0wxFF), Word8Vector.fromList [0w0], t]
             in psLen >= 8 andalso ConstantTime.equalBytes (emGot, emExp) end
         end
     | (PubRsa r, PkiAlg.RsaPkcs1 h) => Rsa.verifyPkcs1v15 {key = r, hash = toRsaHash h, message = data, sigBytes = sigBytes}
     | (PubRsa r, PkiAlg.RsaPss {hash, mgfHash, saltLen}) =>
         Rsa.verifyPss {key = r, hash = toRsaHash hash, mgfHash = toRsaHash mgfHash, saltLen = SOME saltLen, message = data, sigBytes = sigBytes}
     | (PubEc {curve, point}, PkiAlg.Ecdsa h) =>
         let
           val sigOpt = if derEcdsa then Ec.ecdsaSigFromDer sigBytes else Ec.ecdsaSigFromRaw curve sigBytes
         in
           case sigOpt of
             NONE => false
           | SOME sv => Ec.ecdsaVerify {curve = curve, hash = toEcHash h, publicPoint = point, message = data, sigVal = sv}
         end
     | (PubEd25519 pub, PkiAlg.Ed25519) => Ec.ed25519Verify {publicKey32 = pub, message = data, signature64 = sigBytes}
     | (PubEd448 pub, PkiAlg.Ed448) => Ec.ed448Verify {publicKey57 = pub, context = Word8Vector.fromList [], message = data, signature114 = sigBytes}
     | _ => false)
    handle _ => false

  fun sign rng spec = signCore true rng spec
  fun verify spec = verifyCore true spec
  fun signRaw rng spec = signCore false rng spec
  fun verifyRaw spec = verifyCore false spec

  fun tlsSchemeMatchesPub (scheme : PkiAlg.tls_sig_scheme, pub : public_key) : bool =
    case (scheme, pub) of
      (PkiAlg.TlsRsaPkcs1Sha256, PubRsa _) => true
    | (PkiAlg.TlsRsaPkcs1Sha384, PubRsa _) => true
    | (PkiAlg.TlsRsaPkcs1Sha512, PubRsa _) => true
    | (PkiAlg.TlsRsaPssRsaeSha256, PubRsa _) => true
    | (PkiAlg.TlsRsaPssRsaeSha384, PubRsa _) => true
    | (PkiAlg.TlsRsaPssRsaeSha512, PubRsa _) => true
    | (PkiAlg.TlsRsaPssPssSha256, PubRsa _) => true
    | (PkiAlg.TlsRsaPssPssSha384, PubRsa _) => true
    | (PkiAlg.TlsRsaPssPssSha512, PubRsa _) => true
    | (PkiAlg.TlsEcdsaSecp256r1Sha256, PubEc {curve = Ec.P256, ...}) => true
    | (PkiAlg.TlsEcdsaSecp384r1Sha384, PubEc {curve = Ec.P384, ...}) => true
    | (PkiAlg.TlsEcdsaSecp521r1Sha512, PubEc {curve = Ec.P521, ...}) => true
    | (PkiAlg.TlsEd25519, PubEd25519 _) => true
    | (PkiAlg.TlsEd448, PubEd448 _) => true
    | _ => false

  fun signTlsScheme rng {key, scheme, data} =
    if not (tlsSchemeMatchesPub (scheme, publicOf key)) then
      fail (PkiConfig.KeyMismatch, "PKI-TLS-SCHEME", "private key incompatible with requested TLS 1.3 SignatureScheme")
    else sign rng {key = key, alg = PkiAlg.tlsSchemeToSigAlg scheme, data = data}

  fun verifyTlsScheme {key, scheme, data, sigBytes} =
    tlsSchemeMatchesPub (scheme, key)
    andalso verify {key = key, alg = PkiAlg.tlsSchemeToSigAlg scheme, data = data, sigBytes = sigBytes}
end
