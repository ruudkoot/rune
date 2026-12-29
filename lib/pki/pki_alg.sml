(* PkiAlg: PKIX AlgorithmIdentifier codecs and RFC 8446 TLS 1.3 SignatureScheme
   mappings (docs/plans/lib/pki.md, M5).

   Implements: PKI_ALG *)
structure PkiAlg :> PKI_ALG =
struct
  datatype hash_alg = Md5 | Sha1 | Sha224 | Sha256 | Sha384 | Sha512 | Sha3_256 | Sha3_384 | Sha3_512

  datatype sig_alg =
      RsaPkcs1 of hash_alg
    | RsaPss of {hash : hash_alg, mgfHash : hash_alg, saltLen : int}
    | Ecdsa of hash_alg
    | Ed25519
    | Ed448

  datatype tls_sig_scheme =
      TlsRsaPkcs1Sha256
    | TlsRsaPkcs1Sha384
    | TlsRsaPkcs1Sha512
    | TlsEcdsaSecp256r1Sha256
    | TlsEcdsaSecp384r1Sha384
    | TlsEcdsaSecp521r1Sha512
    | TlsRsaPssRsaeSha256
    | TlsRsaPssRsaeSha384
    | TlsRsaPssRsaeSha512
    | TlsEd25519
    | TlsEd448
    | TlsRsaPssPssSha256
    | TlsRsaPssPssSha384
    | TlsRsaPssPssSha512

  val fail = PkiAsn1.fail

  fun hashBytes (h, bv) =
    case h of
      Md5      => Md5.digest bv
    | Sha1     => Sha1.digest bv
    | Sha224   => Sha224.digest bv
    | Sha256   => Sha256.digest bv
    | Sha384   => Sha384.digest bv
    | Sha512   => Sha512.digest bv
    | Sha3_256 => Sha3_256.digest bv
    | Sha3_384 => Sha3_384.digest bv
    | Sha3_512 => Sha3_512.digest bv

  fun hashSize Md5 = 16 | hashSize Sha1 = 20 | hashSize Sha224 = 28 | hashSize Sha256 = 32
    | hashSize Sha384 = 48 | hashSize Sha512 = 64 | hashSize Sha3_256 = 32 | hashSize Sha3_384 = 48 | hashSize Sha3_512 = 64

  fun hashOid Md5 = PkiOid.idMd5
    | hashOid Sha1 = PkiOid.idSha1
    | hashOid Sha224 = PkiOid.idSha224
    | hashOid Sha256 = PkiOid.idSha256
    | hashOid Sha384 = PkiOid.idSha384
    | hashOid Sha512 = PkiOid.idSha512
    | hashOid Sha3_256 = PkiOid.idSha3_256
    | hashOid Sha3_384 = PkiOid.idSha3_384
    | hashOid Sha3_512 = PkiOid.idSha3_512

  fun hashFromOid oid =
    if oid = PkiOid.idMd5 then SOME Md5
    else if oid = PkiOid.idSha1 then SOME Sha1
    else if oid = PkiOid.idSha224 then SOME Sha224
    else if oid = PkiOid.idSha256 then SOME Sha256
    else if oid = PkiOid.idSha384 then SOME Sha384
    else if oid = PkiOid.idSha512 then SOME Sha512
    else if oid = PkiOid.idSha3_256 then SOME Sha3_256
    else if oid = PkiOid.idSha3_384 then SOME Sha3_384
    else if oid = PkiOid.idSha3_512 then SOME Sha3_512
    else NONE

  val oidTlv = PkiAsn1.oidTlv
  val nullTlv = PkiAsn1.nullTlv
  fun isNullTlv (Asn1.TlvPrimitive {tag, bytes}) =
        #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 5 andalso Word8Vector.length bytes = 0
    | isNullTlv _ = false

  fun encodeHashAlgId h =
    Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv (hashOid h), nullTlv]}

  fun unwrapAlgId (tlv : Asn1.tlv) : Asn1Oid.oid * Asn1.tlv option =
    case tlv of
      Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}]} =>
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16
           andalso #tagClass ot = Asn1Tag.Universal andalso #number ot = IntInf.fromInt 6 then
          (PkiAsn1.decodeOid ("PKI-ALGID", ob), NONE)
        else fail (PkiConfig.MalformedDer, "PKI-ALGID", "malformed AlgorithmIdentifier")
    | Asn1.TlvConstructed {tag, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, param]} =>
        if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16
           andalso #tagClass ot = Asn1Tag.Universal andalso #number ot = IntInf.fromInt 6 then
          (PkiAsn1.decodeOid ("PKI-ALGID", ob), SOME param)
        else fail (PkiConfig.MalformedDer, "PKI-ALGID", "malformed AlgorithmIdentifier")
    | _ => fail (PkiConfig.MalformedDer, "PKI-ALGID", "AlgorithmIdentifier must be SEQUENCE of 1 or 2 items")

  fun parseHashAlgId tlv =
    let
      val (oid, paramOpt) = unwrapAlgId tlv
      val () =
        case paramOpt of
          NONE => ()
        | SOME p =>
            if isNullTlv p then ()
            else fail (PkiConfig.MalformedDer, "PKI-HASH-PARAM", "digest AlgorithmIdentifier parameter must be NULL or absent")
    in
      case hashFromOid oid of
        SOME h => h
      | NONE => fail (PkiConfig.UnsupportedAlgorithm, "PKI-HASH-OID", "unsupported digest OID " ^ Asn1Oid.toString oid)
    end

  fun parsePssParams (paramOpt : Asn1.tlv option) : sig_alg =
    let
      val hashRef = ref Sha1
      val mgfRef = ref Sha1
      val saltRef = ref 20
      val lastField = ref ~1
      fun parseIntTlv (code, msg, inner) =
        case (Asn1.fromTlv Asn1Config.der inner
              handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, code, message)) of
          Asn1.Integer n => n
        | _ => fail (PkiConfig.MalformedDer, code, msg)
      fun parseField (Asn1.TlvConstructed {tag, children = [inner]}) =
            if #tagClass tag = Asn1Tag.Context then
              case PkiAsn1.tagNumber tag of
                SOME fIdx =>
                  if fIdx < 0 orelse fIdx > 3 then
                    fail (PkiConfig.MalformedDer, "PKI-PSS-FIELD", "unexpected RSASSA-PSS-params field")
                  else if fIdx <= !lastField then
                    fail (PkiConfig.MalformedDer, "PKI-PSS-ORDER", "duplicate or out-of-order RSASSA-PSS-params field")
                  else
                    (lastField := fIdx;
                     case fIdx of
                       0 => hashRef := parseHashAlgId inner
                     | 1 =>
                         let val (mOid, mParam) = unwrapAlgId inner
                         in
                           if mOid <> PkiOid.idMgf1 then
                             fail (PkiConfig.UnsupportedAlgorithm, "PKI-PSS-MGF", "only MGF1 is supported in RSASSA-PSS")
                           else
                             case mParam of
                               SOME hTlv => mgfRef := parseHashAlgId hTlv
                             | NONE => fail (PkiConfig.MalformedDer, "PKI-PSS-MGF", "missing MGF1 hash parameter")
                         end
                     | 2 =>
                         let
                           val n = parseIntTlv ("PKI-PSS-SALT", "expected INTEGER saltLength", inner)
                           val k = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-PSS-SALT", "invalid PSS saltLength", 0, 16384, n)
                         in saltRef := k end
                     | 3 =>
                         let val n = parseIntTlv ("PKI-PSS-TRAILER", "expected INTEGER trailerField", inner)
                         in
                           if n <> IntInf.fromInt 1 then
                             fail (PkiConfig.UnsupportedAlgorithm, "PKI-PSS-TRAILER", "unsupported PSS trailerField")
                           else ()
                         end
                     | _ => fail (PkiConfig.MalformedDer, "PKI-PSS-FIELD", "unexpected RSASSA-PSS-params field"))
              | NONE => fail (PkiConfig.MalformedDer, "PKI-PSS-FIELD", "unexpected RSASSA-PSS-params field")
            else fail (PkiConfig.MalformedDer, "PKI-PSS-FIELD", "expected context-tagged RSASSA-PSS-params field")
        | parseField _ = fail (PkiConfig.MalformedDer, "PKI-PSS-FIELD", "malformed RSASSA-PSS-params field")
    in
      case paramOpt of
        NONE => fail (PkiConfig.MalformedDer, "PKI-PSS-PARAMS", "missing RSASSA-PSS-params SEQUENCE")
      | SOME (Asn1.TlvConstructed {tag, children}) =>
          if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then
            (List.app parseField children;
             RsaPss {hash = !hashRef, mgfHash = !mgfRef, saltLen = !saltRef})
          else fail (PkiConfig.MalformedDer, "PKI-PSS-PARAMS", "expected SEQUENCE for RSASSA-PSS-params")
      | SOME _ => fail (PkiConfig.MalformedDer, "PKI-PSS-PARAMS", "expected constructed SEQUENCE for RSASSA-PSS-params")
    end

  fun parseSigAlgId (policy : PkiConfig.parse_policy) (tlv : Asn1.tlv) : sig_alg =
    let
      val (oid, paramOpt) = unwrapAlgId tlv
      fun checkNullForRsa () =
        case (policy, paramOpt) of
          (_, SOME p) => if isNullTlv p then () else fail (PkiConfig.MalformedDer, "PKI-RSA-PARAM", "RSA signature AlgorithmIdentifier parameter must be NULL")
        | (PkiConfig.StrictDer, NONE) => fail (PkiConfig.MalformedDer, "PKI-RSA-PARAM", "RSA signature AlgorithmIdentifier missing NULL parameter")
        | (PkiConfig.WebPkiCompat, NONE) => ()
      fun checkAbsentParam name =
        case (policy, paramOpt) of
          (_, NONE) => ()
        | (PkiConfig.StrictDer, SOME _) => fail (PkiConfig.MalformedDer, "PKI-ALG-PARAM", name ^ " AlgorithmIdentifier must omit parameters")
        | (PkiConfig.WebPkiCompat, SOME p) =>
            if name = "ECDSA" andalso isNullTlv p then ()
            else fail (PkiConfig.MalformedDer, "PKI-ALG-PARAM", name ^ " AlgorithmIdentifier must omit parameters")
    in
      if oid = PkiOid.md5WithRSAEncryption then (checkNullForRsa (); RsaPkcs1 Md5)
      else if oid = PkiOid.sha1WithRSAEncryption then (checkNullForRsa (); RsaPkcs1 Sha1)
      else if oid = PkiOid.sha224WithRSAEncryption then (checkNullForRsa (); RsaPkcs1 Sha224)
      else if oid = PkiOid.sha256WithRSAEncryption then (checkNullForRsa (); RsaPkcs1 Sha256)
      else if oid = PkiOid.sha384WithRSAEncryption then (checkNullForRsa (); RsaPkcs1 Sha384)
      else if oid = PkiOid.sha512WithRSAEncryption then (checkNullForRsa (); RsaPkcs1 Sha512)
      else if oid = PkiOid.rsassaPss then parsePssParams paramOpt
      else if oid = PkiOid.ecdsaWithSha1 then (checkAbsentParam "ECDSA"; Ecdsa Sha1)
      else if oid = PkiOid.ecdsaWithSha224 then (checkAbsentParam "ECDSA"; Ecdsa Sha224)
      else if oid = PkiOid.ecdsaWithSha256 then (checkAbsentParam "ECDSA"; Ecdsa Sha256)
      else if oid = PkiOid.ecdsaWithSha384 then (checkAbsentParam "ECDSA"; Ecdsa Sha384)
      else if oid = PkiOid.ecdsaWithSha512 then (checkAbsentParam "ECDSA"; Ecdsa Sha512)
      else if oid = PkiOid.idEd25519 then (checkAbsentParam "Ed25519"; Ed25519)
      else if oid = PkiOid.idEd448 then (checkAbsentParam "Ed448"; Ed448)
      else fail (PkiConfig.UnsupportedAlgorithm, "PKI-SIG-OID", "unsupported signature OID " ^ Asn1Oid.toString oid)
    end

  fun encodeSigAlgId (alg : sig_alg) : Asn1.tlv =
    case alg of
      RsaPkcs1 h =>
        let
          val oid =
            case h of
              Md5 => PkiOid.md5WithRSAEncryption | Sha1 => PkiOid.sha1WithRSAEncryption
            | Sha224 => PkiOid.sha224WithRSAEncryption | Sha256 => PkiOid.sha256WithRSAEncryption
            | Sha384 => PkiOid.sha384WithRSAEncryption | Sha512 => PkiOid.sha512WithRSAEncryption
            | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-SIG-ENC", "unsupported RSA PKCS#1 hash")
        in PkiAsn1.seqTlv [oidTlv oid, nullTlv] end
    | RsaPss {hash, mgfHash, saltLen} =>
        let
          val () = if saltLen < 0 then fail (PkiConfig.MalformedDer, "PKI-PSS-SALT", "negative PSS saltLen") else ()
          val f0 = if hash = Sha1 then [] else [PkiAsn1.ctxTlv (0, [encodeHashAlgId hash])]
          val f1 = if mgfHash = Sha1 then [] else [PkiAsn1.ctxTlv (1, [PkiAsn1.seqTlv [oidTlv PkiOid.idMgf1, encodeHashAlgId mgfHash]])]
          val f2 = if saltLen = 20 then [] else [PkiAsn1.ctxTlv (2, [PkiAsn1.intTlv saltLen])]
        in PkiAsn1.seqTlv [oidTlv PkiOid.rsassaPss, PkiAsn1.seqTlv (f0 @ f1 @ f2)] end
    | Ecdsa h =>
        let
          val oid =
            case h of
              Sha1 => PkiOid.ecdsaWithSha1 | Sha224 => PkiOid.ecdsaWithSha224
            | Sha256 => PkiOid.ecdsaWithSha256 | Sha384 => PkiOid.ecdsaWithSha384
            | Sha512 => PkiOid.ecdsaWithSha512
            | _ => fail (PkiConfig.UnsupportedAlgorithm, "PKI-SIG-ENC", "unsupported ECDSA hash")
        in PkiAsn1.seqTlv [oidTlv oid] end
    | Ed25519 => PkiAsn1.seqTlv [oidTlv PkiOid.idEd25519]
    | Ed448 => PkiAsn1.seqTlv [oidTlv PkiOid.idEd448]

  fun isWeakHash Md5 = true
    | isWeakHash Sha1 = true
    | isWeakHash _ = false

  fun isWeakSigAlg alg =
    case alg of
      RsaPkcs1 h => isWeakHash h
    | RsaPss {hash, mgfHash, ...} => isWeakHash hash orelse isWeakHash mgfHash
    | Ecdsa h => isWeakHash h
    | Ed25519 => false
    | Ed448 => false

  fun hashName Md5 = "MD5" | hashName Sha1 = "SHA1" | hashName Sha224 = "SHA224"
    | hashName Sha256 = "SHA256" | hashName Sha384 = "SHA384" | hashName Sha512 = "SHA512"
    | hashName Sha3_256 = "SHA3-256" | hashName Sha3_384 = "SHA3-384" | hashName Sha3_512 = "SHA3-512"

  fun sigAlgToString alg =
    case alg of
      RsaPkcs1 h => "RSA-PKCS1-" ^ hashName h
    | RsaPss {hash, saltLen, ...} => "RSA-PSS-" ^ hashName hash ^ "(salt=" ^ Int.toString saltLen ^ ")"
    | Ecdsa h => "ECDSA-" ^ hashName h
    | Ed25519 => "Ed25519"
    | Ed448 => "Ed448"

  fun tlsSchemeCode s : Word16.word =
    case s of
      TlsRsaPkcs1Sha256       => 0wx0401
    | TlsRsaPkcs1Sha384       => 0wx0501
    | TlsRsaPkcs1Sha512       => 0wx0601
    | TlsEcdsaSecp256r1Sha256 => 0wx0403
    | TlsEcdsaSecp384r1Sha384 => 0wx0503
    | TlsEcdsaSecp521r1Sha512 => 0wx0603
    | TlsRsaPssRsaeSha256     => 0wx0804
    | TlsRsaPssRsaeSha384     => 0wx0805
    | TlsRsaPssRsaeSha512     => 0wx0806
    | TlsEd25519              => 0wx0807
    | TlsEd448                => 0wx0808
    | TlsRsaPssPssSha256      => 0wx0809
    | TlsRsaPssPssSha384      => 0wx080A
    | TlsRsaPssPssSha512      => 0wx080B

  fun tlsSchemeFromCode (w : Word16.word) : tls_sig_scheme option =
    case Word16.toInt w of
      0x0401 => SOME TlsRsaPkcs1Sha256
    | 0x0501 => SOME TlsRsaPkcs1Sha384
    | 0x0601 => SOME TlsRsaPkcs1Sha512
    | 0x0403 => SOME TlsEcdsaSecp256r1Sha256
    | 0x0503 => SOME TlsEcdsaSecp384r1Sha384
    | 0x0603 => SOME TlsEcdsaSecp521r1Sha512
    | 0x0804 => SOME TlsRsaPssRsaeSha256
    | 0x0805 => SOME TlsRsaPssRsaeSha384
    | 0x0806 => SOME TlsRsaPssRsaeSha512
    | 0x0807 => SOME TlsEd25519
    | 0x0808 => SOME TlsEd448
    | 0x0809 => SOME TlsRsaPssPssSha256
    | 0x080A => SOME TlsRsaPssPssSha384
    | 0x080B => SOME TlsRsaPssPssSha512
    | _ => NONE

  fun tlsSchemeToSigAlg s =
    case s of
      TlsRsaPkcs1Sha256       => RsaPkcs1 Sha256
    | TlsRsaPkcs1Sha384       => RsaPkcs1 Sha384
    | TlsRsaPkcs1Sha512       => RsaPkcs1 Sha512
    | TlsEcdsaSecp256r1Sha256 => Ecdsa Sha256
    | TlsEcdsaSecp384r1Sha384 => Ecdsa Sha384
    | TlsEcdsaSecp521r1Sha512 => Ecdsa Sha512
    | TlsRsaPssRsaeSha256     => RsaPss {hash = Sha256, mgfHash = Sha256, saltLen = 32}
    | TlsRsaPssRsaeSha384     => RsaPss {hash = Sha384, mgfHash = Sha384, saltLen = 48}
    | TlsRsaPssRsaeSha512     => RsaPss {hash = Sha512, mgfHash = Sha512, saltLen = 64}
    | TlsEd25519              => Ed25519
    | TlsEd448                => Ed448
    | TlsRsaPssPssSha256      => RsaPss {hash = Sha256, mgfHash = Sha256, saltLen = 32}
    | TlsRsaPssPssSha384      => RsaPss {hash = Sha384, mgfHash = Sha384, saltLen = 48}
    | TlsRsaPssPssSha512      => RsaPss {hash = Sha512, mgfHash = Sha512, saltLen = 64}
end
