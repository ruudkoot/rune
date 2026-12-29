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

  val fail = PkiAsn1.fail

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

  val oidTlv = PkiAsn1.oidTlv
  val nullTlv = PkiAsn1.nullTlv
  val bitStringTlv = PkiAsn1.bitStringTlv
  val octetStringTlv = PkiAsn1.octTlv
  val intTlv = PkiAsn1.intInfTlv

  fun isNullTlv (Asn1.TlvPrimitive {tag, bytes}) =
        #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 5 andalso Word8Vector.length bytes = 0
    | isNullTlv _ = false

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun isOctTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 4

  fun parseAlgSeq (code : string, tlv : Asn1.tlv) : Asn1Oid.oid * Asn1.tlv option =
    case tlv of
      Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}]} =>
        if isSeqTag tag andalso isOidTag ot then (PkiAsn1.decodeOid (code, ob), NONE)
        else fail (PkiConfig.MalformedDer, code, "malformed AlgorithmIdentifier")
    | Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, p]} =>
        if isSeqTag tag andalso isOidTag ot then (PkiAsn1.decodeOid (code, ob), SOME p)
        else fail (PkiConfig.MalformedDer, code, "malformed AlgorithmIdentifier")
    | _ => fail (PkiConfig.MalformedDer, code, "malformed AlgorithmIdentifier")

  fun parseIntInfFromTlv (code : string, msg : string, tlv : Asn1.tlv) : IntInf.int =
    case (Asn1.fromTlv Asn1Config.der tlv
          handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, code, message)) of
      Asn1.Integer n => n
    | _ => fail (PkiConfig.MalformedDer, code, msg)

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
      Asn1.TlvConstructed {tag, children = [algTlv, bsTlv]} =>
        if not (isSeqTag tag) then
          fail (PkiConfig.MalformedDer, "PKI-SPKI", "SubjectPublicKeyInfo must be SEQUENCE")
        else
          let
            val (algOid, paramOpt) = parseAlgSeq ("PKI-SPKI-ALG", algTlv)
            val keyBytes = parseBitStringBytes bsTlv
            fun requireNoParam name =
              case paramOpt of
                NONE => ()
              | SOME _ => fail (PkiConfig.MalformedDer, "PKI-SPKI-PARAM", name ^ " SPKI AlgorithmIdentifier must omit parameters")
          in
            if algOid = PkiOid.rsaEncryption then
              (case paramOpt of
                 NONE => ()
               | SOME p => if isNullTlv p then () else fail (PkiConfig.MalformedDer, "PKI-SPKI-PARAM", "rsaEncryption SPKI parameter must be NULL");
               PubRsa (parseRsaPubDer (lim, keyBytes)))
            else if algOid = PkiOid.rsassaPss then
              (case paramOpt of
                 NONE => ()
               | SOME _ => ignore (PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat algTlv);
               PubRsa (parseRsaPubDer (lim, keyBytes)))
            else if algOid = PkiOid.rsaesOaep then
              PubRsa (parseRsaPubDer (lim, keyBytes))
            else if algOid = PkiOid.idEcPublicKey then
              (case paramOpt of
                 SOME (Asn1.TlvPrimitive {tag = pt, bytes = pb}) =>
                   if isOidTag pt then
                     let val cOid = PkiAsn1.decodeOid ("PKI-EC-PARAM", pb)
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
              (requireNoParam "Ed25519";
               if Word8Vector.length keyBytes = 32 then PubEd25519 keyBytes
               else fail (PkiConfig.MalformedDer, "PKI-ED25519", "Ed25519 public key must be 32 bytes"))
            else if algOid = PkiOid.idEd448 then
              (requireNoParam "Ed448";
               if Word8Vector.length keyBytes = 57 then PubEd448 keyBytes
               else fail (PkiConfig.MalformedDer, "PKI-ED448", "Ed448 public key must be 57 bytes"))
            else if algOid = PkiOid.idX25519 then
              (requireNoParam "X25519";
               if Word8Vector.length keyBytes = 32 then PubX25519 keyBytes
               else fail (PkiConfig.MalformedDer, "PKI-X25519", "X25519 public key must be 32 bytes"))
            else if algOid = PkiOid.idX448 then
              (requireNoParam "X448";
               if Word8Vector.length keyBytes = 56 then PubX448 keyBytes
               else fail (PkiConfig.MalformedDer, "PKI-X448", "X448 public key must be 56 bytes"))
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
        | PubEc {curve, ...} => PkiAsn1.seqTlv [oidTlv PkiOid.idEcPublicKey, oidTlv (curveToOid curve)]
        | PubEd25519 _ => PkiAsn1.seqTlv [oidTlv PkiOid.idEd25519]
        | PubEd448 _ => PkiAsn1.seqTlv [oidTlv PkiOid.idEd448]
        | PubX25519 _ => PkiAsn1.seqTlv [oidTlv PkiOid.idX25519]
        | PubX448 _ => PkiAsn1.seqTlv [oidTlv PkiOid.idX448]
    in
      PkiAsn1.seqTlv [algTlv, bitStringTlv (spkiKeyBitBytes pub)]
    end

  fun encodeSpkiDer pub = Asn1.encodeTlvDer (encodeSpkiTlv pub)

  fun parsePublicPem lim pem =
    let
      val pemCfg = Asn1Config.withPemMode Asn1Config.PemLenient (PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, lim))
      val blk = Asn1.parsePemWith pemCfg pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-PUB-PEM", message)
    in
      if #label blk = "PUBLIC KEY" then parseSpkiDer lim (#bytes blk)
      else if #label blk = "RSA PUBLIC KEY" then PubRsa (parseRsaPubDer (lim, #bytes blk))
      else fail (PkiConfig.MalformedPem, "PKI-PUB-PEM", "unexpected PEM label '" ^ #label blk ^ "'")
    end

  fun encodePublicPem pub =
    Asn1.encodePem {label = "PUBLIC KEY", headers = [], bytes = encodeSpkiDer pub}

  fun spkiSha256 pub = Sha256.digest (encodeSpkiDer pub)
  fun subjectKeyIdSha1 pub = Sha1.digest (spkiKeyBitBytes pub)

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
      Asn1.Sequence (Asn1.Integer ver :: Asn1.Integer n :: Asn1.Integer e :: Asn1.Integer d
                     :: Asn1.Integer p :: Asn1.Integer q :: Asn1.Integer dP :: Asn1.Integer dQ :: Asn1.Integer qInv :: _) =>
        let
          val () =
            if ver <> IntInf.fromInt 0 andalso ver <> IntInf.fromInt 1 then
              fail (PkiConfig.MalformedDer, "PKI-RSA-PRIV", "invalid RSAPrivateKey version")
            else ()
          val () = if BigIntCrypto.bitLength n > #maxRsaBits lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-RSA-BITS", "RSA private key exceeds maxRsaBits") else ()
          val z = IntInf.fromInt 0
          val priv =
            if p = z andalso q = z andalso dP = z andalso dQ = z andalso qInv = z then
              {n = n, e = e, d = d, p = NONE, q = NONE, dP = NONE, dQ = NONE, qInv = NONE}
            else
              {n = n, e = e, d = d, p = SOME p, q = SOME q, dP = SOME dP, dQ = SOME dQ, qInv = SOME qInv}
          val () =
            if Rsa.validatePrivateKey priv then ()
            else fail (PkiConfig.MalformedDer, "PKI-RSA-PRIV", "RSA private key failed algebraic consistency validation")
        in priv end
    | _ => fail (PkiConfig.MalformedDer, "PKI-RSA-PRIV", "malformed PKCS#1 RSAPrivateKey")

  fun parseSec1EcPrivDer (curveHint : Ec.curve option, der : Word8Vector.vector) : private_key =
    case (Asn1.parseTlvDer der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EC-PRIV", message)) of
      Asn1.TlvConstructed {tag, children = verTlv :: Asn1.TlvPrimitive {tag = pt, bytes = privBytes} :: rest} =>
        if not (isSeqTag tag) orelse not (isOctTag pt) then
          fail (PkiConfig.MalformedDer, "PKI-EC-PRIV", "malformed SEC 1 ECPrivateKey")
        else
          let
            val ver = parseIntInfFromTlv ("PKI-EC-PRIV", "bad SEC 1 version", verTlv)
            val () = if ver <> IntInf.fromInt 1 then fail (PkiConfig.MalformedDer, "PKI-EC-PRIV", "SEC 1 ECPrivateKey version must be 1") else ()
            fun findCurve [] = curveHint
              | findCurve (Asn1.TlvConstructed {tag = ct, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}]} :: r) =
                  if #tagClass ct = Asn1Tag.Context andalso #number ct = IntInf.fromInt 0 andalso isOidTag ot then
                    (case curveFromOid (PkiAsn1.decodeOid ("PKI-EC-CURVE", ob)) of SOME c => SOME c | NONE => findCurve r)
                  else findCurve r
              | findCurve (_ :: r) = findCurve r
            fun findPubBytes [] = NONE
              | findPubBytes (Asn1.TlvConstructed {tag = ct, children = [bsTlv]} :: r) =
                  if #tagClass ct = Asn1Tag.Context andalso #number ct = IntInf.fromInt 1 then
                    SOME (parseBitStringBytes bsTlv)
                  else findPubBytes r
              | findPubBytes (_ :: r) = findPubBytes r
          in
            case findCurve rest of
              NONE => fail (PkiConfig.UnsupportedAlgorithm, "PKI-EC-CURVE", "unknown or missing EC curve in SEC 1 private key")
            | SOME c =>
                let
                  val d = BigIntCrypto.os2ip privBytes
                  val pub = Ec.publicFromScalar c d
                    handle CryptoError.CryptoError {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EC-SCALAR", message)
                  val () =
                    case findPubBytes rest of
                      NONE => ()
                    | SOME pb =>
                        (case Ec.decodePoint c pb of
                           SOME ptVal =>
                             if #x ptVal = #x pub andalso #y ptVal = #y pub then ()
                             else fail (PkiConfig.KeyMismatch, "PKI-EC-PUB", "SEC 1 embedded publicKey does not match private scalar")
                         | NONE => fail (PkiConfig.MalformedDer, "PKI-EC-PUB", "malformed SEC 1 embedded publicKey"))
                in PrivEc {curve = c, d = d, pub = pub} end
          end
    | _ => fail (PkiConfig.MalformedDer, "PKI-EC-PRIV", "malformed SEC 1 ECPrivateKey")

  fun parsePkcs8Tlv (lim : PkiConfig.limits, tlv : Asn1.tlv) : private_key =
    case tlv of
      Asn1.TlvConstructed {tag, children = verTlv :: algTlv :: Asn1.TlvPrimitive {tag = kt, bytes = innerBytes} :: _} =>
        if not (isSeqTag tag) orelse not (isOctTag kt) then
          fail (PkiConfig.MalformedDer, "PKI-PKCS8", "PrivateKeyInfo must be SEQUENCE with OCTET STRING privateKey")
        else
          let
            val ver = parseIntInfFromTlv ("PKI-PKCS8-VER", "bad PKCS#8 version", verTlv)
            val () =
              if ver <> IntInf.fromInt 0 andalso ver <> IntInf.fromInt 1 then
                fail (PkiConfig.MalformedDer, "PKI-PKCS8-VER", "PKCS#8 PrivateKeyInfo version must be 0 or 1")
              else ()
            val (algOid, paramOpt) = parseAlgSeq ("PKI-PKCS8-ALG", algTlv)
            fun requireNoParam name =
              case paramOpt of
                NONE => ()
              | SOME _ => fail (PkiConfig.MalformedDer, "PKI-PKCS8-PARAM", name ^ " PKCS#8 AlgorithmIdentifier must omit parameters")
            fun unwrapOctet bs =
              case (Asn1.parseTlvDer bs
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-PKCS8-OCT", message)) of
                Asn1.TlvPrimitive {tag = ot, bytes = raw} =>
                  if isOctTag ot then raw
                  else fail (PkiConfig.MalformedDer, "PKI-PKCS8-OCT", "expected OCTET STRING inner key")
              | _ => fail (PkiConfig.MalformedDer, "PKI-PKCS8-OCT", "expected primitive OCTET STRING inner key")
          in
            if algOid = PkiOid.rsaEncryption orelse algOid = PkiOid.rsassaPss then
              PrivRsa (parseRsaPrivDer (lim, innerBytes))
            else if algOid = PkiOid.idEcPublicKey then
              let
                val cHint =
                  case paramOpt of
                    SOME (Asn1.TlvPrimitive {tag = pt, bytes = pb}) =>
                      if isOidTag pt then curveFromOid (PkiAsn1.decodeOid ("PKI-EC-CURVE", pb)) else NONE
                  | _ => NONE
              in parseSec1EcPrivDer (cHint, innerBytes) end
            else if algOid = PkiOid.idEd25519 then
              let val () = requireNoParam "Ed25519" val seed = unwrapOctet innerBytes
              in
                if Word8Vector.length seed = 32 then PrivEd25519 {seed = seed, pub = Ec.ed25519PublicFromSeed seed}
                else fail (PkiConfig.MalformedDer, "PKI-ED25519", "Ed25519 seed must be 32 bytes")
              end
            else if algOid = PkiOid.idEd448 then
              let val () = requireNoParam "Ed448" val seed = unwrapOctet innerBytes
              in
                if Word8Vector.length seed = 57 then PrivEd448 {seed = seed, pub = Ec.ed448PublicFromSeed seed}
                else fail (PkiConfig.MalformedDer, "PKI-ED448", "Ed448 seed must be 57 bytes")
              end
            else if algOid = PkiOid.idX25519 then
              let val () = requireNoParam "X25519" val p = unwrapOctet innerBytes
              in
                if Word8Vector.length p = 32 then PrivX25519 {priv = p, pub = Ec.x25519Base p}
                else fail (PkiConfig.MalformedDer, "PKI-X25519", "X25519 key must be 32 bytes")
              end
            else if algOid = PkiOid.idX448 then
              let val () = requireNoParam "X448" val p = unwrapOctet innerBytes
              in
                if Word8Vector.length p = 56 then PrivX448 {priv = p, pub = Ec.x448Base p}
                else fail (PkiConfig.MalformedDer, "PKI-X448", "X448 key must be 56 bytes")
              end
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PKCS8-OID", "unsupported PKCS#8 OID " ^ Asn1Oid.toString algOid)
          end
    | _ => fail (PkiConfig.MalformedDer, "PKI-PKCS8", "malformed PKCS#8 PrivateKeyInfo")

  fun parsePrivateDer lim der =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes lim then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-PRIV-SIZE", "private key DER exceeds maxCertBytes")
        else ()
      val tlv = Asn1.parseTlvDer der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-PRIV-DER", message)
    in
      case tlv of
        Asn1.TlvConstructed {children = Asn1.TlvPrimitive _ :: Asn1.TlvConstructed _ :: Asn1.TlvPrimitive _ :: _, ...} =>
          parsePkcs8Tlv (lim, tlv)
      | Asn1.TlvConstructed {children = Asn1.TlvPrimitive _ :: Asn1.TlvPrimitive {tag = t2, ...} :: _, ...} =>
          if isOctTag t2 then parseSec1EcPrivDer (NONE, der)
          else PrivRsa (parseRsaPrivDer (lim, der))
      | _ => fail (PkiConfig.MalformedDer, "PKI-PRIV-DER", "unrecognized private key DER structure")
    end

  (* ---- PBES2 Decryption (RFC 8018: PBKDF2 / scrypt + AES-128/192/256-CBC/GCM or 3DES-CBC) ---- *)

  fun decryptPbes2 (lim : PkiConfig.limits, password : string, paramsTlv : Asn1.tlv, ciphertext : Word8Vector.vector) : Word8Vector.vector * bool =
    case paramsTlv of
      Asn1.TlvConstructed {tag, children = [kdfTlv, encTlv]} =>
        if not (isSeqTag tag) then fail (PkiConfig.MalformedDer, "PKI-PBES2", "PBES2-params must be SEQUENCE")
        else
        let
          val (encOid, encParamOpt) = parseAlgSeq ("PKI-PBES2-ENC", encTlv)
          val encParam =
            case encParamOpt of
              SOME p => p
            | NONE => fail (PkiConfig.MalformedDer, "PKI-PBES2-ENC", "missing PBES2 encryptionScheme parameter")
          val defaultKeyLen =
            if encOid = PkiOid.aes128Cbc orelse encOid = PkiOid.aes128Gcm then 16
            else if encOid = PkiOid.aes192Cbc then 24
            else if encOid = PkiOid.aes256Cbc orelse encOid = PkiOid.aes256Gcm then 32
            else if encOid = PkiOid.desEde3Cbc then 24
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-CIPHER", "unsupported PBES2 cipher OID " ^ Asn1Oid.toString encOid)
          val (kdfOid, kdfParamOpt) = parseAlgSeq ("PKI-PBES2-KDF", kdfTlv)
          val kdfParam =
            case kdfParamOpt of
              SOME p => p
            | NONE => fail (PkiConfig.MalformedDer, "PKI-PBES2-KDF", "missing PBES2 keyDerivationFunc parameter")
          val pwBytes = Byte.stringToBytes password
          val derivedKey =
            if kdfOid = PkiOid.idPbkdf2 then
              (case kdfParam of
                 Asn1.TlvConstructed {tag = pt, children = Asn1.TlvPrimitive {tag = st, bytes = salt} :: iterTlv :: rest} =>
                   if not (isSeqTag pt) orelse not (isOctTag st) then
                     fail (PkiConfig.MalformedDer, "PKI-PBKDF2", "malformed PBKDF2-params")
                   else
                   let
                     val iterInf = parseIntInfFromTlv ("PKI-PBKDF2", "bad iterationCount", iterTlv)
                     val iters = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-PBKDF2-LIMIT", "PBKDF2 iterations out of bounds", 1, #maxPbkdf2Iterations lim, iterInf)
                     val (dkLen, prfOid) =
                       case rest of
                         [] => (defaultKeyLen, PkiOid.hmacWithSha1)
                       | [r0] =>
                           (case r0 of
                              Asn1.TlvPrimitive {tag = kt, ...} =>
                                if #tagClass kt = Asn1Tag.Universal andalso #number kt = IntInf.fromInt 2 then
                                  let
                                    val kInf = parseIntInfFromTlv ("PKI-PBKDF2", "bad keyLength", r0)
                                    val k = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-PBKDF2-LEN", "invalid PBKDF2 keyLength", 1, 64, kInf)
                                  in (k, PkiOid.hmacWithSha1) end
                                else fail (PkiConfig.MalformedDer, "PKI-PBKDF2", "malformed PBKDF2-params")
                            | Asn1.TlvConstructed _ =>
                                let val (po, _) = parseAlgSeq ("PKI-PBKDF2-PRF", r0)
                                in (defaultKeyLen, po) end)
                       | [kTlv, prfTlv] =>
                           let
                             val kInf = parseIntInfFromTlv ("PKI-PBKDF2", "bad keyLength", kTlv)
                             val k = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-PBKDF2-LEN", "invalid PBKDF2 keyLength", 1, 64, kInf)
                             val (po, _) = parseAlgSeq ("PKI-PBKDF2-PRF", prfTlv)
                           in (k, po) end
                       | _ => fail (PkiConfig.MalformedDer, "PKI-PBKDF2", "too many fields in PBKDF2-params")
                     val () =
                       if dkLen <> defaultKeyLen then
                         fail (PkiConfig.MalformedDer, "PKI-PBKDF2-LEN", "PBKDF2 keyLength does not match cipher key size")
                       else ()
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
                 Asn1.TlvConstructed {tag = pt, children = Asn1.TlvPrimitive {tag = st, bytes = salt} :: nT :: rT :: pT :: rest} =>
                   if not (isSeqTag pt) orelse not (isOctTag st) then
                     fail (PkiConfig.MalformedDer, "PKI-SCRYPT", "malformed scrypt-params")
                   else
                   let
                     val nVal = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-SCRYPT-LIMIT", "scrypt N exceeds limit", 2, #maxScryptN lim, parseIntInfFromTlv ("PKI-SCRYPT", "bad scrypt N", nT))
                     val rVal = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-SCRYPT-LIMIT", "scrypt r exceeds limit", 1, 32, parseIntInfFromTlv ("PKI-SCRYPT", "bad scrypt r", rT))
                     val pVal = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-SCRYPT-LIMIT", "scrypt p exceeds limit", 1, 16, parseIntInfFromTlv ("PKI-SCRYPT", "bad scrypt p", pT))
                     val kLim : Kdf.kdf_limits = {
                       maxArgon2MemoryKiB = #maxArgon2MemoryKiB lim, maxArgon2Iterations = 16, maxArgon2Lanes = 16,
                       maxScryptN = #maxScryptN lim, maxScryptR = 32, maxScryptP = 16
                     }
                     val dkLen =
                       case rest of
                         [] => defaultKeyLen
                       | [kT] => PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-SCRYPT-LEN", "invalid scrypt keyLength", 1, 64, parseIntInfFromTlv ("PKI-SCRYPT", "bad scrypt keyLength", kT))
                       | _ => fail (PkiConfig.MalformedDer, "PKI-SCRYPT", "malformed scrypt-params")
                     val () =
                       if dkLen <> defaultKeyLen then
                         fail (PkiConfig.MalformedDer, "PKI-SCRYPT-LEN", "scrypt keyLength does not match cipher key size")
                       else ()
                   in
                     Kdf.scrypt kLim {password = pwBytes, salt = salt, n = nVal, r = rVal, p = pVal, dkLen = dkLen}
                     handle CryptoError.CryptoError {code = "KDF-LIMIT", message} => fail (PkiConfig.SecurityLimitExceeded, "PKI-SCRYPT-LIMIT", message)
                          | CryptoError.CryptoError {message, ...} => fail (PkiConfig.MalformedDer, "PKI-SCRYPT", message)
                   end
               | _ => fail (PkiConfig.MalformedDer, "PKI-SCRYPT", "malformed scrypt-params"))
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-KDF", "unsupported PBES2 KDF OID " ^ Asn1Oid.toString kdfOid)
        in
          if encOid = PkiOid.aes128Cbc orelse encOid = PkiOid.aes192Cbc orelse encOid = PkiOid.aes256Cbc then
            (case encParam of
               Asn1.TlvPrimitive {tag = ivt, bytes = iv} =>
                 if not (isOctTag ivt) orelse Word8Vector.length iv <> 16 then
                   fail (PkiConfig.MalformedDer, "PKI-PBES2-IV", "expected 16-byte OCTET STRING IV")
                 else if Word8Vector.length ciphertext = 0 orelse Word8Vector.length ciphertext mod 16 <> 0 then
                   fail (PkiConfig.MalformedDer, "PKI-PBES2-CT", "AES-CBC ciphertext must be non-empty 16-byte aligned")
                 else
                   ((Aes.cbcDecryptPkcs7 {key = Aes.expandKey derivedKey, iv = iv, data = ciphertext}, false)
                    handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-PBES2-DEC", "PBES2 decryption failed (wrong password)"))
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-IV", "expected OCTET STRING IV"))
          else if encOid = PkiOid.desEde3Cbc then
            (case encParam of
               Asn1.TlvPrimitive {tag = ivt, bytes = iv} =>
                 if not (isOctTag ivt) orelse Word8Vector.length iv <> 8 then
                   fail (PkiConfig.MalformedDer, "PKI-PBES2-IV", "expected 8-byte OCTET STRING IV")
                 else if Word8Vector.length ciphertext = 0 orelse Word8Vector.length ciphertext mod 8 <> 0 then
                   fail (PkiConfig.MalformedDer, "PKI-PBES2-CT", "3DES-CBC ciphertext must be non-empty 8-byte aligned")
                 else
                   ((LegacyCipher.tripleDesCbcDecrypt {key24 = derivedKey, iv8 = iv, data = ciphertext}, false)
                    handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-PBES2-DEC", "PBES2 decryption failed (wrong password)"))
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-IV", "expected OCTET STRING IV"))
          else if encOid = PkiOid.aes128Gcm orelse encOid = PkiOid.aes256Gcm then
            (case encParam of
               Asn1.TlvConstructed {tag = gt, children = Asn1.TlvPrimitive {tag = nt, bytes = iv} :: icvRest} =>
                 if not (isSeqTag gt) orelse not (isOctTag nt) then
                   fail (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "malformed GCMParameters")
                 else
                 let
                   val () =
                     case icvRest of
                       [] => ()
                     | [icvTlv] =>
                         let val icv = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "invalid GCM ICV length", 12, 16, parseIntInfFromTlv ("PKI-PBES2-GCM", "bad GCM ICVlen", icvTlv))
                         in if icv <> 16 then fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-GCM", "only 16-byte AES-GCM ICV is supported") else () end
                     | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "malformed GCMParameters")
                   val n = Word8Vector.length ciphertext
                 in
                   if n < 16 then fail (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "truncated AES-GCM ciphertext")
                   else
                     (Aes.gcmDecrypt {
                        key = Aes.expandKey derivedKey, iv = iv, aad = Word8Vector.fromList [],
                        ciphertext = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, 0, SOME (n - 16))),
                        tag = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, n - 16, SOME 16))
                      }, true)
                     handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-PBES2-GCM", "PBES2 AES-GCM authentication failed")
                 end
             | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2-GCM", "malformed GCMParameters"))
          else fail (PkiConfig.UnsupportedAlgorithm, "PKI-PBES2-CIPHER", "unsupported PBES2 cipher")
        end
    | _ => fail (PkiConfig.MalformedDer, "PKI-PBES2", "malformed PBES2-params")

  (* For unauthenticated CBC ciphers (AES-CBC / 3DES-CBC), a wrong password has
     a ~1/256 chance of producing valid PKCS#7 padding (e.g. final byte 0x01)
     and handing garbage bytes to `parsePrivateDer`. Map non-limit inner parse
     errors to the exact same `WrongPassword` error as padding failure to
     ensure deterministic `WrongPassword` reporting and avoid a CBC padding
     oracle. *)
  fun parseDecryptedPrivate (limits : PkiConfig.limits, isAuthenticated : bool, code : string, msg : string, ptBytes : Word8Vector.vector) : private_key =
    if isAuthenticated then parsePrivateDer limits ptBytes
    else
      parsePrivateDer limits ptBytes
      handle PkiConfig.PkiError {kind = PkiConfig.SecurityLimitExceeded, code = c, message = m} =>
               fail (PkiConfig.SecurityLimitExceeded, c, m)
           | PkiConfig.PkiError _ =>
               fail (PkiConfig.WrongPassword, code, msg)

  fun parseEncryptedPrivateDer {password, der, limits} =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes limits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-EPK8-SIZE", "encrypted private key exceeds maxCertBytes")
        else ()
    in
      case (Asn1.parseTlvDer der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-EPK8", message)) of
        Asn1.TlvConstructed {tag, children = [algTlv, Asn1.TlvPrimitive {tag = ctTag, bytes = ct}]} =>
          if not (isSeqTag tag) orelse not (isOctTag ctTag) then
            fail (PkiConfig.MalformedDer, "PKI-EPK8", "malformed EncryptedPrivateKeyInfo")
          else
          let
            val (algOid, pOpt) = parseAlgSeq ("PKI-EPK8-ALG", algTlv)
            val pTlv = case pOpt of SOME p => p | NONE => fail (PkiConfig.MalformedDer, "PKI-EPK8", "missing encryption parameters")
          in
            if algOid = PkiOid.idPbes2 then
              let val (ptBytes, isAuth) = decryptPbes2 (limits, password, pTlv, ct)
              in parseDecryptedPrivate (limits, isAuth, "PKI-PBES2-DEC", "PBES2 decryption failed (wrong password)", ptBytes) end
            else if algOid = PkiOid.pbeWithShaAnd3KeyTripleDesCbc then
              (case pTlv of
                 Asn1.TlvConstructed {tag = pt, children = [Asn1.TlvPrimitive {tag = st, bytes = salt}, iterTlv]} =>
                   if not (isSeqTag pt) orelse not (isOctTag st) then
                     fail (PkiConfig.MalformedDer, "PKI-PBE", "malformed PKCS#12 PBE parameters")
                   else if Word8Vector.length ct = 0 orelse Word8Vector.length ct mod 8 <> 0 then
                     fail (PkiConfig.MalformedDer, "PKI-PBE-CT", "PKCS#12 3DES ciphertext must be non-empty 8-byte aligned")
                   else
                   let
                     val iterInf = parseIntInfFromTlv ("PKI-PBE", "bad PKCS#12 PBE iterations", iterTlv)
                     val iters = PkiAsn1.intInfToIntBounded (PkiConfig.SecurityLimitExceeded, "PKI-PBE-LIMIT", "PKCS#12 PBE iterations out of bounds", 1, #maxPbkdf2Iterations limits, iterInf)
                     val k24 = PkiAsn1.pkcs12Derive {hash = CryptoHash.Sha1, password = password, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Key, dkLen = 24}
                     val iv8 = PkiAsn1.pkcs12Derive {hash = CryptoHash.Sha1, password = password, salt = salt, iterations = iters, id = PkiAsn1.Pkcs12Iv, dkLen = 8}
                     val ptBytes = LegacyCipher.tripleDesCbcDecrypt {key24 = k24, iv8 = iv8, data = ct}
                       handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-PBE-DEC", "PKCS#12 3DES decryption failed (wrong password)")
                   in parseDecryptedPrivate (limits, false, "PKI-PBE-DEC", "PKCS#12 3DES decryption failed (wrong password)", ptBytes) end
               | _ => fail (PkiConfig.MalformedDer, "PKI-PBE", "malformed PKCS#12 PBE parameters"))
            else fail (PkiConfig.UnsupportedAlgorithm, "PKI-EPK8-ALG", "unsupported EncryptedPrivateKeyInfo OID " ^ Asn1Oid.toString algOid)
          end
      | _ => fail (PkiConfig.MalformedDer, "PKI-EPK8", "malformed EncryptedPrivateKeyInfo")
    end

  (* Legacy OpenSSL PEM EVP_BytesToKey(MD5) decryption for Proc-Type: 4,ENCRYPTED *)
  fun evpBytesToKeyMd5 (password : string, salt8 : Word8Vector.vector, keyLen : int) : Word8Vector.vector =
    let
      val pw = Byte.stringToBytes password
      val buf = ByteBuf.new keyLen
      fun lp prev =
        if ByteBuf.length buf >= keyLen then
          Word8VectorSlice.vector (Word8VectorSlice.slice (ByteBuf.toVector buf, 0, SOME keyLen))
        else
          let val d = Md5.digest (Word8Vector.concat [prev, pw, salt8])
          in ByteBuf.pushBytes (buf, d); lp d end
    in lp (Word8Vector.fromList []) end

  fun parsePrivatePem {password, pem, limits} =
    let
      val pemCfg = Asn1Config.withPemMode Asn1Config.PemLenient (PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, limits))
      val blk = Asn1.parsePemWith pemCfg pem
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
                         val iv = case Hex.decode (Ascii.trim ivHex) of SOME v => v | NONE => fail (PkiConfig.MalformedPem, "PKI-DEK-IV", "invalid DEK-Info IV hex")
                         val () = if Word8Vector.length iv < 8 then fail (PkiConfig.MalformedPem, "PKI-DEK-IV", "DEK-Info IV too short") else ()
                         val salt8 = Word8VectorSlice.vector (Word8VectorSlice.slice (iv, 0, SOME 8))
                         val cn = Ascii.toUpper (Ascii.trim cipherName)
                         fun reqIvLen expected =
                           if Word8Vector.length iv <> expected then
                             fail (PkiConfig.MalformedPem, "PKI-DEK-IV", "invalid DEK-Info IV length")
                           else ()
                         val pt =
                           if cn = "AES-128-CBC" then (reqIvLen 16; Aes.cbcDecryptPkcs7 {key = Aes.expandKey (evpBytesToKeyMd5 (pw, salt8, 16)), iv = iv, data = #bytes blk})
                           else if cn = "AES-192-CBC" then (reqIvLen 16; Aes.cbcDecryptPkcs7 {key = Aes.expandKey (evpBytesToKeyMd5 (pw, salt8, 24)), iv = iv, data = #bytes blk})
                           else if cn = "AES-256-CBC" then (reqIvLen 16; Aes.cbcDecryptPkcs7 {key = Aes.expandKey (evpBytesToKeyMd5 (pw, salt8, 32)), iv = iv, data = #bytes blk})
                           else if cn = "DES-EDE3-CBC" then (reqIvLen 8; LegacyCipher.tripleDesCbcDecrypt {key24 = evpBytesToKeyMd5 (pw, salt8, 24), iv8 = iv, data = #bytes blk})
                           else fail (PkiConfig.UnsupportedAlgorithm, "PKI-DEK-ALG", "unsupported PEM DEK-Info cipher " ^ cipherName)
                       in parseDecryptedPrivate (limits, false, "PKI-DEK-DEC", "encrypted PEM decryption failed (wrong password)", pt) end
                       handle CryptoError.CryptoError _ => fail (PkiConfig.WrongPassword, "PKI-DEK-DEC", "encrypted PEM decryption failed (wrong password)"))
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
            in (PkiAsn1.seqTlv [oidTlv PkiOid.rsaEncryption, nullTlv], pkcs1) end
        | PrivEc {curve, d, pub} =>
            let
              val clen = Ec.coordByteLen curve
              val sec1 = Asn1.encodeTlvDer (PkiAsn1.seqTlv [
                intTlv (IntInf.fromInt 1),
                octetStringTlv (BigIntCrypto.i2osp (d, clen)),
                PkiAsn1.ctxTlv (1, [bitStringTlv (Ec.encodePoint curve {compressed = false} pub)])
              ])
            in (PkiAsn1.seqTlv [oidTlv PkiOid.idEcPublicKey, oidTlv (curveToOid curve)], sec1) end
        | PrivEd25519 {seed, ...} =>
            (PkiAsn1.seqTlv [oidTlv PkiOid.idEd25519], Asn1.encodeTlvDer (octetStringTlv seed))
        | PrivEd448 {seed, ...} =>
            (PkiAsn1.seqTlv [oidTlv PkiOid.idEd448], Asn1.encodeTlvDer (octetStringTlv seed))
        | PrivX25519 {priv = p, ...} =>
            (PkiAsn1.seqTlv [oidTlv PkiOid.idX25519], Asn1.encodeTlvDer (octetStringTlv p))
        | PrivX448 {priv = p, ...} =>
            (PkiAsn1.seqTlv [oidTlv PkiOid.idX448], Asn1.encodeTlvDer (octetStringTlv p))
    in
      Asn1.encodeTlvDer (PkiAsn1.seqTlv [intTlv (IntInf.fromInt 0), algTlv, octetStringTlv keyOctets])
    end

  fun encodeEncryptedPkcs8Der rng {password, iterations, priv} =
    let
      val () = if iterations < 1 then fail (PkiConfig.PolicyViolation, "PKI-PBKDF2", "PBKDF2 iterations must be >= 1") else ()
      val salt = CryptoRandom.bytes rng 16
      val iv = CryptoRandom.bytes rng 16
      val key = Pbkdf2Sha256.derive {password = Byte.stringToBytes password, salt = salt, iterations = iterations, dkLen = 32}
      val ct = Aes.cbcEncryptPkcs7 {key = Aes.expandKey key, iv = iv, data = encodePkcs8Der priv}
      val kdfTlv = PkiAsn1.seqTlv [
        oidTlv PkiOid.idPbkdf2,
        PkiAsn1.seqTlv [octetStringTlv salt, intTlv (IntInf.fromInt iterations), PkiAsn1.seqTlv [oidTlv PkiOid.hmacWithSha256, nullTlv]]
      ]
      val encTlv = PkiAsn1.seqTlv [oidTlv PkiOid.aes256Cbc, octetStringTlv iv]
      val pbes2Alg = PkiAsn1.seqTlv [oidTlv PkiOid.idPbes2, PkiAsn1.seqTlv [kdfTlv, encTlv]]
    in
      Asn1.encodeTlvDer (PkiAsn1.seqTlv [pbes2Alg, octetStringTlv ct])
    end

  fun encodePrivatePem priv = Asn1.encodePem {label = "PRIVATE KEY", headers = [], bytes = encodePkcs8Der priv}
  fun encodeEncryptedPrivatePem rng spec = Asn1.encodePem {label = "ENCRYPTED PRIVATE KEY", headers = [], bytes = encodeEncryptedPkcs8Der rng spec}

  (* ---- Unified Sign / Verify ---- *)

  fun toRsaHash h =
    case h of
      PkiAlg.Sha1 => CryptoHash.Sha1 | PkiAlg.Sha224 => CryptoHash.Sha224 | PkiAlg.Sha256 => CryptoHash.Sha256
    | PkiAlg.Sha384 => CryptoHash.Sha384 | PkiAlg.Sha512 => CryptoHash.Sha512
    | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-RSA-HASH", "unsupported hash for RSA")

  fun toEcHash h =
    case h of
      PkiAlg.Sha1 => CryptoHash.Sha1 | PkiAlg.Sha224 => CryptoHash.Sha224 | PkiAlg.Sha256 => CryptoHash.Sha256
    | PkiAlg.Sha384 => CryptoHash.Sha384 | PkiAlg.Sha512 => CryptoHash.Sha512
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
         if not (Rsa.validatePublicKey {minBits = 512, maxBits = 16384} r) then false
         else
         let
           val kLen = BigIntCrypto.byteLength (#n r)
         in
           if kLen < 64 orelse Word8Vector.length sigBytes <> kLen then false
           else
             let
               val s = BigIntCrypto.os2ip sigBytes
             in
               if IntInf.>= (s, #n r) then false
               else
                 let
                   val m = BigIntCrypto.modPow (s, #e r, #n r)
                   val emGot = BigIntCrypto.i2osp (m, kLen)
                   val prefix = Option.valOf (Hex.decode "3020300c06082a864886f70d020505000410")
                   val t = Word8Vector.concat [prefix, Md5.digest data]
                   val psLen = kLen - Word8Vector.length t - 3
                   val emExp = Word8Vector.concat [Word8Vector.fromList [0w0, 0w1], Word8Vector.tabulate (psLen, fn _ => 0wxFF), Word8Vector.fromList [0w0], t]
                 in psLen >= 8 andalso ConstantTime.equalBytes (emGot, emExp) end
             end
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
