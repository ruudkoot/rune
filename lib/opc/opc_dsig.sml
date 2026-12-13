(* ISO/IEC 29500-2 section 13 OPC XML Digital Signatures: OPC Relationship
   Transform, Exclusive C14N, SHA-1/256/384/512, X.509 DER via lib/asn1,
   pure-SML RSA PKCS#1 v1.5 and ECDSA P-256/P-384 (docs/plans/lib/ooxml.md, M3).

   Implements: OPC_SIG *)
structure OpcSig :> OPC_SIG =
struct
  datatype digest_alg = DSha1 | DSha256 | DSha384 | DSha512

  datatype sig_alg =
      RsaSha1
    | RsaSha256
    | RsaSha384
    | RsaSha512
    | EcdsaSha256
    | EcdsaSha384

  datatype public_key =
      PubRsa of {n : IntInf.int, e : IntInf.int}
    | PubEcdsaP256 of {x : IntInf.int, y : IntInf.int}
    | PubEcdsaP384 of {x : IntInf.int, y : IntInf.int}
    | PubUnknown of string

  type cert_info = {
    subject : string,
    issuer : string,
    serialHex : string,
    notBefore : DateTime.instant option,
    notAfter : DateTime.instant option,
    publicKey : public_key,
    der : Word8Vector.vector
  }

  datatype private_key =
      RsaKey of {n : IntInf.int, e : IntInf.int, d : IntInf.int}
    | EcdsaP256Key of {d : IntInf.int}
    | EcdsaP384Key of {d : IntInf.int}
    | Pkcs8Der of Word8Vector.vector

  type signature_info = {
    partName : OpcUri.part_name,
    signatureId : string option,
    signingTime : DateTime.instant option,
    algorithm : sig_alg,
    signedParts : OpcUri.part_name list,
    certificates : cert_info list
  }

  datatype verify_status =
      Valid
    | DigestMismatch of {reference : string}
    | SignatureInvalid of string
    | UnsupportedAlgorithm of string
    | MalformedSignature of string

  type verify_report = {
    info : signature_info,
    status : verify_status
  }

  exception SigError of string

  val nsDs = "http://www.w3.org/2000/09/xmldsig#"
  val nsOpcSig = "http://schemas.openxmlformats.org/package/2006/digital-signature"
  val nsPkgRels = "http://schemas.openxmlformats.org/package/2006/relationships"
  val uriRelTransform = "http://schemas.openxmlformats.org/package/2006/RelationshipTransform"
  val uriC14n10 = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315"
  val uriC14n10Com = "http://www.w3.org/TR/2001/REC-xml-c14n-20010315#WithComments"
  val uriC14n11 = "http://www.w3.org/2006/12/xml-c14n11"
  val uriC14n11Com = "http://www.w3.org/2006/12/xml-c14n11#WithComments"
  val uriExcC14n = "http://www.w3.org/2001/10/xml-exc-c14n#"
  val uriExcC14nCom = "http://www.w3.org/2001/10/xml-exc-c14n#WithComments"

  (* ---- IntInf big-endian byte codecs & modular arithmetic ---- *)

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val i3 = IntInf.fromInt 3
  val i256 = IntInf.fromInt 256
  fun eqI (a : IntInf.int, b : IntInf.int) = a = b

  fun hexToIntInf (s : string) : IntInf.int =
    case StringCvt.scanString (IntInf.scan StringCvt.HEX) s of
      SOME n => n
    | NONE => raise SigError ("invalid hex integer '" ^ s ^ "'")

  fun bytesToIntInf (bv : Word8Vector.vector) : IntInf.int =
    let
      val n = Word8Vector.length bv
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, IntInf.+ (IntInf.* (acc, i256), IntInf.fromInt (Word8.toInt (Word8Vector.sub (bv, i)))))
    in lp (0, i0) end

  fun intInfToBytes (n : IntInf.int, len : int) : Word8Vector.vector =
    let
      val arr = Word8Array.array (len, 0w0)
      fun lp (i, v) =
        if i < 0 then ()
        else
          let
            val b = IntInf.toInt (IntInf.mod (v, i256))
          in
            Word8Array.update (arr, i, Word8.fromInt b);
            lp (i - 1, IntInf.div (v, i256))
          end
    in lp (len - 1, n); Word8Array.vector arr end

  fun byteLenOfIntInf (n : IntInf.int) : int =
    if IntInf.<= (n, i0) then 1
    else
      let
        fun lp (v, k) = if eqI (v, i0) then k else lp (IntInf.div (v, i256), k + 1)
      in lp (n, 0) end

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m)
    in if IntInf.< (r, i0) then IntInf.+ (r, m) else r end

  fun modPow (base : IntInf.int, exp : IntInf.int, modulus : IntInf.int) : IntInf.int =
    if eqI (modulus, i1) then i0
    else
      let
        fun lp (b, e, acc) =
          if IntInf.<= (e, i0) then acc
          else
            let
              val acc' = if eqI (IntInf.rem (e, i2), i1) then IntInf.rem (IntInf.* (acc, b), modulus) else acc
              val b' = IntInf.rem (IntInf.* (b, b), modulus)
            in lp (b', IntInf.div (e, i2), acc') end
      in lp (modPos (base, modulus), exp, i1) end

  fun modInv (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      fun egcd (oldR, r, oldS, s) =
        if eqI (r, i0) then (oldR, oldS)
        else
          let
            val q = IntInf.div (oldR, r)
          in
            egcd (r, IntInf.- (oldR, IntInf.* (q, r)), s, IntInf.- (oldS, IntInf.* (q, s)))
          end
      val (g, x) = egcd (modPos (a, m), m, i1, i0)
    in
      if eqI (g, i1) then SOME (modPos (x, m)) else NONE
    end

  (* ---- Digest & algorithm URIs ---- *)

  fun digestBytes (alg : digest_alg, bv : Word8Vector.vector) : Word8Vector.vector =
    case alg of
      DSha1 => Sha1.digestBytes bv
    | DSha256 => Sha256.digestBytes bv
    | DSha384 => Sha384.digestBytes bv
    | DSha512 => Sha512.digestBytes bv

  fun digestUri DSha1 = "http://www.w3.org/2000/09/xmldsig#sha1"
    | digestUri DSha256 = "http://www.w3.org/2001/04/xmlenc#sha256"
    | digestUri DSha384 = "http://www.w3.org/2001/04/xmldsig-more#sha384"
    | digestUri DSha512 = "http://www.w3.org/2001/04/xmlenc#sha512"

  fun parseDigestUri s =
    case s of
      "http://www.w3.org/2000/09/xmldsig#sha1" => SOME DSha1
    | "http://www.w3.org/2001/04/xmlenc#sha256" => SOME DSha256
    | "http://www.w3.org/2001/04/xmldsig-more#sha384" => SOME DSha384
    | "http://www.w3.org/2001/04/xmlenc#sha512" => SOME DSha512
    | _ => NONE

  fun sigUri RsaSha1 = "http://www.w3.org/2000/09/xmldsig#rsa-sha1"
    | sigUri RsaSha256 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256"
    | sigUri RsaSha384 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha384"
    | sigUri RsaSha512 = "http://www.w3.org/2001/04/xmldsig-more#rsa-sha512"
    | sigUri EcdsaSha256 = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha256"
    | sigUri EcdsaSha384 = "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha384"

  fun parseSigUri s =
    case s of
      "http://www.w3.org/2000/09/xmldsig#rsa-sha1" => SOME RsaSha1
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256" => SOME RsaSha256
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha384" => SOME RsaSha384
    | "http://www.w3.org/2001/04/xmldsig-more#rsa-sha512" => SOME RsaSha512
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha256" => SOME EcdsaSha256
    | "http://www.w3.org/2001/04/xmldsig-more#ecdsa-sha384" => SOME EcdsaSha384
    | _ => NONE

  fun sigDigestAlg RsaSha1 = DSha1
    | sigDigestAlg RsaSha256 = DSha256
    | sigDigestAlg RsaSha384 = DSha384
    | sigDigestAlg RsaSha512 = DSha512
    | sigDigestAlg EcdsaSha256 = DSha256
    | sigDigestAlg EcdsaSha384 = DSha384

  (* ---- RSA PKCS#1 v1.5 (RFC 8017 section 9.2) ---- *)

  fun pkcs1DigestInfoPrefix (alg : digest_alg) : Word8Vector.vector =
    let
      val hex =
        case alg of
          DSha1   => "3021300906052b0e03021a05000414"
        | DSha256 => "3031300d060960864801650304020105000420"
        | DSha384 => "3041300d060960864801650304020205000430"
        | DSha512 => "3051300d060960864801650304020305000440"
    in
      case Hex.decodeBytes hex of
        SOME bv => bv
      | NONE => raise SigError "internal hex error"
    end

  fun emsaPkcs1v15 (alg : digest_alg, msg : Word8Vector.vector, emLen : int) : Word8Vector.vector =
    let
      val h = digestBytes (alg, msg)
      val t = Word8Vector.concat [pkcs1DigestInfoPrefix alg, h]
      val tLen = Word8Vector.length t
    in
      if emLen < tLen + 11 then raise SigError "RSA modulus too short for PKCS#1 v1.5"
      else
        let
          val psLen = emLen - tLen - 3
        in
          Word8Vector.concat [
            Word8Vector.fromList [0wx00, 0wx01],
            Word8Vector.tabulate (psLen, fn _ => 0wxFF),
            Word8Vector.fromList [0wx00],
            t
          ]
        end
    end

  (* ---- NIST P-256 and P-384 Elliptic Curve Arithmetic (affine / projective) ---- *)

  type curve = {
    p : IntInf.int,
    a : IntInf.int,
    b : IntInf.int,
    n : IntInf.int,
    gx : IntInf.int,
    gy : IntInf.int,
    coordBytes : int
  }

  val curveP256 : curve = {
    p = hexToIntInf "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
    a = hexToIntInf "ffffffff00000001000000000000000000000000fffffffffffffffffffffffc",
    b = hexToIntInf "5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b",
    n = hexToIntInf "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551",
    gx = hexToIntInf "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
    gy = hexToIntInf "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
    coordBytes = 32
  }

  val curveP384 : curve = {
    p = hexToIntInf "fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff",
    a = hexToIntInf "fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000fffffffc",
    b = hexToIntInf "b3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef",
    n = hexToIntInf "ffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973",
    gx = hexToIntInf "aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7",
    gy = hexToIntInf "3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f",
    coordBytes = 48
  }

  datatype ec_point = EcInf | EcPt of IntInf.int * IntInf.int

  fun ecAdd (c : curve) (p1 : ec_point, p2 : ec_point) : ec_point =
    case (p1, p2) of
      (EcInf, q) => q
    | (q, EcInf) => q
    | (EcPt (x1, y1), EcPt (x2, y2)) =>
        let val p = #p c
        in
          if eqI (x1, x2) then
            if eqI (modPos (IntInf.+ (y1, y2), p), i0) then EcInf
            else
              (* Point doubling *)
              (case modInv (IntInf.* (i2, y1), p) of
                 NONE => EcInf
               | SOME inv2y =>
                   let
                     val num = modPos (IntInf.+ (IntInf.* (i3, IntInf.* (x1, x1)), #a c), p)
                     val lam = modPos (IntInf.* (num, inv2y), p)
                     val x3 = modPos (IntInf.- (IntInf.* (lam, lam), IntInf.* (i2, x1)), p)
                     val y3 = modPos (IntInf.- (IntInf.* (lam, IntInf.- (x1, x3)), y1), p)
                   in EcPt (x3, y3) end)
          else
            (case modInv (IntInf.- (x2, x1), p) of
               NONE => EcInf
             | SOME invDx =>
                 let
                   val lam = modPos (IntInf.* (IntInf.- (y2, y1), invDx), p)
                   val x3 = modPos (IntInf.- (IntInf.- (IntInf.* (lam, lam), x1), x2), p)
                   val y3 = modPos (IntInf.- (IntInf.* (lam, IntInf.- (x1, x3)), y1), p)
                 in EcPt (x3, y3) end)
        end

  fun ecMul (c : curve) (k : IntInf.int, pt : ec_point) : ec_point =
    let
      fun lp (n, addend, acc) =
        if IntInf.<= (n, i0) then acc
        else
          let
            val acc' = if eqI (IntInf.rem (n, i2), i1) then ecAdd c (acc, addend) else acc
            val addend' = ecAdd c (addend, addend)
          in lp (IntInf.div (n, i2), addend', acc') end
    in lp (modPos (k, #n c), pt, EcInf) end

  (* Deterministic ECDSA nonce k derived via HMAC-DRBG (RFC 6979 style) *)
  fun deterministicNonce (alg : digest_alg, n : IntInf.int, d : IntInf.int, hBytes : Word8Vector.vector, coordBytes : int) : IntInf.int =
    let
      val dBytes = intInfToBytes (d, coordBytes)
      fun hmac (key, msg) =
        let
          val ks = Byte.bytesToString key
          val ms = Byte.bytesToString msg
        in
          Byte.stringToBytes (case alg of
            DSha256 => HmacSha256.mac {key = ks, message = ms}
          | DSha384 => HmacSha384.mac {key = ks, message = ms}
          | DSha512 => HmacSha512.mac {key = ks, message = ms}
          | DSha1   => HmacSha1.mac {key = ks, message = ms})
        end
      val hLen = Word8Vector.length hBytes
      val v0 = Word8Vector.tabulate (hLen, fn _ => 0wx01)
      val k0 = Word8Vector.tabulate (hLen, fn _ => 0wx00)
      val k1 = hmac (k0, Word8Vector.concat [v0, Word8Vector.fromList [0w0], dBytes, hBytes])
      val v1 = hmac (k1, v0)
      val k2 = hmac (k1, Word8Vector.concat [v1, Word8Vector.fromList [0w1], dBytes, hBytes])
      val v2 = hmac (k2, v1)
      fun draw (kk, vv) =
        let
          val vv' = hmac (kk, vv)
          val cand = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (vv', 0, SOME (Int.min (coordBytes, Word8Vector.length vv')))))
        in
          if IntInf.>= (cand, i1) andalso IntInf.< (cand, n) then cand
          else
            let
              val kk' = hmac (kk, Word8Vector.concat [vv', Word8Vector.fromList [0w0]])
              val vv'' = hmac (kk', vv')
            in draw (kk', vv'') end
        end
    in draw (k2, v2) end

  (* ---- PKCS#8 & X.509 parsing via lib/asn1 ---- *)

  fun resolvePrivateKey (key : private_key) : private_key =
    case key of
      Pkcs8Der der =>
        (case Asn1.parseDer der of
           Asn1.Sequence (_ :: Asn1.Sequence (Asn1.Oid oid :: params) :: Asn1.OctetString inner :: _) =>
             let val oidStr = Asn1Oid.toString oid
             in
               if oidStr = "1.2.840.113549.1.1.1" then
                 (case Asn1.parseDer inner of
                    Asn1.Sequence (_ :: Asn1.Integer n :: Asn1.Integer e :: Asn1.Integer d :: _) =>
                      RsaKey {n = n, e = e, d = d}
                  | _ => raise SigError "invalid RSA PKCS#1 private key inside PKCS#8")
               else if oidStr = "1.2.840.10045.2.1" then
                 let
                   val curveOid =
                     case params of
                       Asn1.Oid cOid :: _ => Asn1Oid.toString cOid
                     | _ => ""
                   val dVal =
                     case Asn1.parseDer inner of
                       Asn1.Sequence (_ :: Asn1.OctetString dBytes :: _) => bytesToIntInf dBytes
                     | _ => raise SigError "invalid ECPrivateKey inside PKCS#8"
                 in
                   if curveOid = "1.2.840.10045.3.1.7" then EcdsaP256Key {d = dVal}
                   else if curveOid = "1.3.132.0.34" then EcdsaP384Key {d = dVal}
                   else raise SigError ("unsupported EC curve OID '" ^ curveOid ^ "'")
                 end
               else raise SigError ("unsupported PKCS#8 key algorithm OID '" ^ oidStr ^ "'")
             end
         | _ => raise SigError "malformed PKCS#8 PrivateKeyInfo DER")
    | other => other

  fun signBytes (alg : sig_alg, key0 : private_key, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val key = resolvePrivateKey key0
      val dAlg = sigDigestAlg alg
    in
      case (alg, key) of
        (RsaSha1,   RsaKey {n, d, ...}) =>
          let val kLen = byteLenOfIntInf n
              val em = emsaPkcs1v15 (dAlg, data, kLen)
          in intInfToBytes (modPow (bytesToIntInf em, d, n), kLen) end
      | (RsaSha256, RsaKey {n, d, ...}) =>
          let val kLen = byteLenOfIntInf n
              val em = emsaPkcs1v15 (dAlg, data, kLen)
          in intInfToBytes (modPow (bytesToIntInf em, d, n), kLen) end
      | (RsaSha384, RsaKey {n, d, ...}) =>
          let val kLen = byteLenOfIntInf n
              val em = emsaPkcs1v15 (dAlg, data, kLen)
          in intInfToBytes (modPow (bytesToIntInf em, d, n), kLen) end
      | (RsaSha512, RsaKey {n, d, ...}) =>
          let val kLen = byteLenOfIntInf n
              val em = emsaPkcs1v15 (dAlg, data, kLen)
          in intInfToBytes (modPow (bytesToIntInf em, d, n), kLen) end
      | (EcdsaSha256, EcdsaP256Key {d}) =>
          let
            val c = curveP256
            val hBytes = digestBytes (DSha256, data)
            val z = bytesToIntInf hBytes
            val k = deterministicNonce (DSha256, #n c, d, hBytes, 32)
            val (rx, _) =
              case ecMul c (k, EcPt (#gx c, #gy c)) of
                EcPt p => p
              | EcInf => raise SigError "ECDSA nonce produced point at infinity"
            val r = modPos (rx, #n c)
            val kInv = Option.valOf (modInv (k, #n c))
            val s = modPos (IntInf.* (kInv, IntInf.+ (z, IntInf.* (r, d))), #n c)
          in
            Word8Vector.concat [intInfToBytes (r, 32), intInfToBytes (s, 32)]
          end
      | (EcdsaSha384, EcdsaP384Key {d}) =>
          let
            val c = curveP384
            val hBytes = digestBytes (DSha384, data)
            val z = bytesToIntInf hBytes
            val k = deterministicNonce (DSha384, #n c, d, hBytes, 48)
            val (rx, _) =
              case ecMul c (k, EcPt (#gx c, #gy c)) of
                EcPt p => p
              | EcInf => raise SigError "ECDSA nonce produced point at infinity"
            val r = modPos (rx, #n c)
            val kInv = Option.valOf (modInv (k, #n c))
            val s = modPos (IntInf.* (kInv, IntInf.+ (z, IntInf.* (r, d))), #n c)
          in
            Word8Vector.concat [intInfToBytes (r, 48), intInfToBytes (s, 48)]
          end
      | _ => raise SigError "private key type does not match requested signature algorithm"
    end

  fun verifyBytes (alg : sig_alg, pub : public_key, data : Word8Vector.vector, sigBytes : Word8Vector.vector) : bool =
    let
      val dAlg = sigDigestAlg alg
    in
      case (alg, pub) of
        (RsaSha1,   PubRsa {n, e}) =>
          let
            val kLen = byteLenOfIntInf n
          in
            Word8Vector.length sigBytes = kLen
            andalso
            let
              val sInt = bytesToIntInf sigBytes
              val mInt = modPow (sInt, e, n)
              val actualEm = intInfToBytes (mInt, kLen)
              val expectedEm = emsaPkcs1v15 (dAlg, data, kLen)
            in ConstantTime.equalBytes (actualEm, expectedEm) end
          end
      | (RsaSha256, PubRsa {n, e}) =>
          let
            val kLen = byteLenOfIntInf n
          in
            Word8Vector.length sigBytes = kLen
            andalso
            let
              val mInt = modPow (bytesToIntInf sigBytes, e, n)
              val actualEm = intInfToBytes (mInt, kLen)
              val expectedEm = emsaPkcs1v15 (dAlg, data, kLen)
            in ConstantTime.equalBytes (actualEm, expectedEm) end
          end
      | (RsaSha384, PubRsa {n, e}) =>
          let
            val kLen = byteLenOfIntInf n
          in
            Word8Vector.length sigBytes = kLen
            andalso ConstantTime.equalBytes (intInfToBytes (modPow (bytesToIntInf sigBytes, e, n), kLen),
                                             emsaPkcs1v15 (dAlg, data, kLen))
          end
      | (RsaSha512, PubRsa {n, e}) =>
          let
            val kLen = byteLenOfIntInf n
          in
            Word8Vector.length sigBytes = kLen
            andalso ConstantTime.equalBytes (intInfToBytes (modPow (bytesToIntInf sigBytes, e, n), kLen),
                                             emsaPkcs1v15 (dAlg, data, kLen))
          end
      | (EcdsaSha256, PubEcdsaP256 {x, y}) =>
          if Word8Vector.length sigBytes <> 64 then false
          else
            let
              val c = curveP256
              val r = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (sigBytes, 0, SOME 32)))
              val s = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (sigBytes, 32, SOME 32)))
            in
              if IntInf.< (r, i1) orelse IntInf.>= (r, #n c) orelse IntInf.< (s, i1) orelse IntInf.>= (s, #n c) then false
              else
                let
                  val z = bytesToIntInf (digestBytes (DSha256, data))
                  val w = Option.valOf (modInv (s, #n c))
                  val u1 = modPos (IntInf.* (z, w), #n c)
                  val u2 = modPos (IntInf.* (r, w), #n c)
                  val pt = ecAdd c (ecMul c (u1, EcPt (#gx c, #gy c)), ecMul c (u2, EcPt (x, y)))
                in
                  case pt of
                    EcPt (px, _) => eqI (modPos (px, #n c), r)
                  | EcInf => false
                end
            end
      | (EcdsaSha384, PubEcdsaP384 {x, y}) =>
          if Word8Vector.length sigBytes <> 96 then false
          else
            let
              val c = curveP384
              val r = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (sigBytes, 0, SOME 48)))
              val s = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (sigBytes, 48, SOME 48)))
            in
              if IntInf.< (r, i1) orelse IntInf.>= (r, #n c) orelse IntInf.< (s, i1) orelse IntInf.>= (s, #n c) then false
              else
                let
                  val z = bytesToIntInf (digestBytes (DSha384, data))
                  val w = Option.valOf (modInv (s, #n c))
                  val u1 = modPos (IntInf.* (z, w), #n c)
                  val u2 = modPos (IntInf.* (r, w), #n c)
                  val pt = ecAdd c (ecMul c (u1, EcPt (#gx c, #gy c)), ecMul c (u2, EcPt (x, y)))
                in
                  case pt of
                    EcPt (px, _) => eqI (modPos (px, #n c), r)
                  | EcInf => false
                end
            end
      | _ => false
    end
    handle _ => false

  (* ---- X.509 Certificate Parsing & Minimal Self-Signed Builder via lib/asn1 ---- *)

  fun dnAttrName oidStr =
    case oidStr of
      "2.5.4.3" => "CN"
    | "2.5.4.6" => "C"
    | "2.5.4.7" => "L"
    | "2.5.4.8" => "ST"
    | "2.5.4.10" => "O"
    | "2.5.4.11" => "OU"
    | other => other

  fun asn1StringOf v =
    case v of
      Asn1.Utf8String s => s
    | Asn1.PrintableString s => s
    | Asn1.IA5String s => s
    | Asn1.BmpString s => s
    | Asn1.NumericString s => s
    | Asn1.VisibleString s => s
    | Asn1.TeletexString bv => Byte.bytesToString bv
    | _ => "?"

  fun formatDn (Asn1.Sequence rdns) : string =
    String.concatWith ", "
      (List.mapPartial
         (fn Asn1.Set (Asn1.Sequence [Asn1.Oid oid, v] :: _) =>
               SOME (dnAttrName (Asn1Oid.toString oid) ^ "=" ^ asn1StringOf v)
           | _ => NONE) rdns)
    | formatDn _ = ""

  fun asn1TimeToInstant v =
    case v of
      Asn1.UtcTime u => SOME (Asn1Time.utcTimeToInstant u)
    | Asn1.GeneralizedTime g => Asn1Time.generalizedTimeToInstant g
    | _ => NONE

  fun parseSpki (Asn1.Sequence (Asn1.Sequence (Asn1.Oid algOid :: params) :: Asn1.BitString {bytes, ...} :: _)) : public_key =
    let val oidStr = Asn1Oid.toString algOid
    in
      if oidStr = "1.2.840.113549.1.1.1" then
        (case Asn1.parseDer bytes of
           Asn1.Sequence [Asn1.Integer n, Asn1.Integer e] => PubRsa {n = n, e = e}
         | _ => PubUnknown oidStr)
      else if oidStr = "1.2.840.10045.2.1" then
        let val curveOid = case params of Asn1.Oid co :: _ => Asn1Oid.toString co | _ => ""
        in
          if curveOid = "1.2.840.10045.3.1.7" andalso Word8Vector.length bytes = 65 andalso Word8Vector.sub (bytes, 0) = 0wx04 then
            PubEcdsaP256 {
              x = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, SOME 32))),
              y = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 33, SOME 32)))
            }
          else if curveOid = "1.3.132.0.34" andalso Word8Vector.length bytes = 97 andalso Word8Vector.sub (bytes, 0) = 0wx04 then
            PubEcdsaP384 {
              x = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, SOME 48))),
              y = bytesToIntInf (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 49, SOME 48)))
            }
          else PubUnknown (oidStr ^ ":" ^ curveOid)
        end
      else PubUnknown oidStr
    end
    | parseSpki _ = PubUnknown "malformed-spki"

  fun parseCertDer (der : Word8Vector.vector) : cert_info =
    let
      val v = Asn1.parseBer der handle Asn1Pos.Asn1Error {message, ...} => raise SigError ("X.509 DER error: " ^ message)
      val tbsFields =
        case v of
          Asn1.Sequence (Asn1.Sequence fs :: _) => fs
        | _ => raise SigError "X.509 Certificate must be a SEQUENCE starting with TBSCertificate"
      (* Optional v3 [0] EXPLICIT version tag *)
      val rest0 =
        case tbsFields of
          Asn1.Tagged _ :: r => r
        | Asn1.RawTlv _ :: r => r
        | r => r
    in
      case rest0 of
        Asn1.Integer serial :: _ :: issuerVal :: Asn1.Sequence [nbVal, naVal] :: subjectVal :: spkiVal :: _ =>
          let
            val serBytes = intInfToBytes (if IntInf.< (serial, i0) then i0 else serial, byteLenOfIntInf serial)
          in
            {
              subject = formatDn subjectVal,
              issuer = formatDn issuerVal,
              serialHex = Hex.encodeBytes serBytes,
              notBefore = asn1TimeToInstant nbVal,
              notAfter = asn1TimeToInstant naVal,
              publicKey = parseSpki spkiVal,
              der = der
            }
          end
      | _ => raise SigError "X.509 TBSCertificate has unexpected field structure"
    end

  fun makeSelfSignedCertDer {subjectCn : string, privateKey : private_key} : Word8Vector.vector =
    let
      val key = resolvePrivateKey privateKey
      val (spki, sigOidStr, sigAlg) =
        case key of
          RsaKey {n, e, ...} =>
            let
              val pubDer = Asn1.encodeDer (Asn1.Sequence [Asn1.Integer n, Asn1.Integer e])
              val spkiVal = Asn1.Sequence [
                Asn1.Sequence [Asn1.Oid (Asn1Oid.parse "1.2.840.113549.1.1.1"), Asn1.Null],
                Asn1.BitString {bytes = pubDer, unusedBits = 0}
              ]
            in (spkiVal, "1.2.840.113549.1.1.11", RsaSha256) end
        | EcdsaP256Key {d} =>
            let
              val (qx, qy) =
                case ecMul curveP256 (d, EcPt (#gx curveP256, #gy curveP256)) of
                  EcPt p => p | EcInf => raise SigError "invalid P-256 private key"
              val pubBytes = Word8Vector.concat [Word8Vector.fromList [0wx04], intInfToBytes (qx, 32), intInfToBytes (qy, 32)]
              val spkiVal = Asn1.Sequence [
                Asn1.Sequence [Asn1.Oid (Asn1Oid.parse "1.2.840.10045.2.1"), Asn1.Oid (Asn1Oid.parse "1.2.840.10045.3.1.7")],
                Asn1.BitString {bytes = pubBytes, unusedBits = 0}
              ]
            in (spkiVal, "1.2.840.10045.4.3.2", EcdsaSha256) end
        | EcdsaP384Key {d} =>
            let
              val (qx, qy) =
                case ecMul curveP384 (d, EcPt (#gx curveP384, #gy curveP384)) of
                  EcPt p => p | EcInf => raise SigError "invalid P-384 private key"
              val pubBytes = Word8Vector.concat [Word8Vector.fromList [0wx04], intInfToBytes (qx, 48), intInfToBytes (qy, 48)]
              val spkiVal = Asn1.Sequence [
                Asn1.Sequence [Asn1.Oid (Asn1Oid.parse "1.2.840.10045.2.1"), Asn1.Oid (Asn1Oid.parse "1.3.132.0.34")],
                Asn1.BitString {bytes = pubBytes, unusedBits = 0}
              ]
            in (spkiVal, "1.2.840.10045.4.3.3", EcdsaSha384) end
        | Pkcs8Der _ => raise SigError "unreachable"
      val algId = Asn1.Sequence [Asn1.Oid (Asn1Oid.parse sigOidStr), Asn1.Null]
      val dn = Asn1.Sequence [Asn1.Set [Asn1.Sequence [Asn1.Oid (Asn1Oid.parse "2.5.4.3"), Asn1.Utf8String subjectCn]]]
      val validity = Asn1.Sequence [
        Asn1.UtcTime (Asn1Time.parseUtcTime Asn1Config.der "260101000000Z"),
        Asn1.UtcTime (Asn1Time.parseUtcTime Asn1Config.der "360101000000Z")
      ]
      val tbs = Asn1.Sequence [Asn1.Integer i1, algId, dn, validity, dn, spki]
      val tbsDer = Asn1.encodeDer tbs
      val sigBytes = signBytes (sigAlg, key, tbsDer)
    in
      Asn1.encodeDer (Asn1.Sequence [tbs, algId, Asn1.BitString {bytes = sigBytes, unusedBits = 0}])
    end

  (* ---- ISO/IEC 29500-2 section 13.2.4.24 OPC Relationship Transform ---- *)

  fun relationshipTransform {relsDoc : Xml.document, sourceIds : string list, sourceTypes : string list} : string =
    let
      val filterActive = not (null sourceIds) orelse not (null sourceTypes)
      val idSet = List.foldl (fn (s, m) => StringSet.add (m, s)) StringSet.empty sourceIds
      val typeSet = List.foldl (fn (s, m) => StringSet.add (m, s)) StringSet.empty sourceTypes
      val relElems =
        List.filter
          (fn ch =>
            #localName (#name ch) = "Relationship"
            andalso (not filterActive
                     orelse (case Xml.attrVal (ch, "Id") of SOME id => StringSet.member (idSet, id) | NONE => false)
                     orelse (case Xml.attrVal (ch, "Type") of SOME ty => StringSet.member (typeSet, ty) | NONE => false)))
          (Xml.childElements (#root relsDoc))
      val normalized =
        List.map
          (fn ch =>
            let
              val id = Option.getOpt (Xml.attrVal (ch, "Id"), "")
              val ty = Option.getOpt (Xml.attrVal (ch, "Type"), "")
              val tgt = Option.getOpt (Xml.attrVal (ch, "Target"), "")
              val mode = Option.getOpt (Xml.attrVal (ch, "TargetMode"), "Internal")
              val el = XmlBuild.elQ {uri = SOME nsPkgRels, prefix = NONE, localName = "Relationship"} [
                XmlBuild.attr ("Id", id),
                XmlBuild.attr ("Target", tgt),
                XmlBuild.attr ("TargetMode", mode),
                XmlBuild.attr ("Type", ty)
              ] []
            in (id, el) end)
          relElems
      val sorted = ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) normalized
      val relsNs = XmlBuild.ns {prefix = NONE, uri = nsPkgRels}
      val newRoot = #el relsNs "Relationships" [#decl relsNs] (List.map (fn (_, e) => Xml.Element e) sorted)
    in
      Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) (XmlBuild.doc newRoot)
    end

  (* ---- XMLDSig Verification & Creation ---- *)

  fun c14nFormOfUri (uri : string, incPrefs : string list) : Xml.canonical_form option =
    if uri = uriC14n10 then SOME (Xml.W3cC14n1_0 {withComments = false})
    else if uri = uriC14n10Com then SOME (Xml.W3cC14n1_0 {withComments = true})
    else if uri = uriC14n11 then SOME (Xml.W3cC14n1_1 {withComments = false})
    else if uri = uriC14n11Com then SOME (Xml.W3cC14n1_1 {withComments = true})
    else if uri = uriExcC14n then SOME (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = incPrefs})
    else if uri = uriExcC14nCom then SOME (Xml.W3cExcC14n1_0 {withComments = true, inclusivePrefixes = incPrefs})
    else NONE

  fun stripWhitespace s =
    String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode s))

  fun stripQuery (uri : string) : string =
    let
      val n = String.size uri
      fun lp i = if i >= n then uri else if String.sub (uri, i) = #"?" then String.substring (uri, 0, i) else lp (i + 1)
    in lp 0 end

  fun findElemById (root : Xml.element, targetId : string) : (Xml.element * (string option * string) list) option =
    let
      fun search (cur : XmlCursor.cursor) : (Xml.element * (string option * string) list) option =
        case XmlCursor.currentElement cur of
          NONE => NONE
        | SOME e =>
            let
              val hit =
                Xml.attrVal (e, "Id") = SOME targetId
                orelse Xml.attrVal (e, "ID") = SOME targetId
                orelse Xml.attrValQ (e, {uri = SOME XmlName.xmlNamespace, localName = "id"}) = SOME targetId
            in
              if hit then
                let val inh = case XmlCursor.parent cur of SOME p => XmlCursor.inScopeNamespaces p | NONE => []
                in SOME (e, inh) end
              else
                let
                  fun tryChildren [] = NONE
                    | tryChildren (c :: cs) =
                        (case search c of SOME r => SOME r | NONE => tryChildren cs)
                in tryChildren (XmlCursor.childElements cur) end
            end
    in search (XmlCursor.fromElement root) end

  fun verifyReference (sigRoot : Xml.element, readPart : OpcUri.part_name -> Word8Vector.vector option,
                       refElem : Xml.element) : verify_status * OpcUri.part_name option =
    let
      val uri = Option.getOpt (Xml.attrVal (refElem, "URI"), "")
      val dmOpt =
        case Xml.findChild (refElem, {uri = SOME nsDs, localName = "DigestMethod"}) of
          SOME dm => Option.mapPartial parseDigestUri (Xml.attrVal (dm, "Algorithm"))
        | NONE => NONE
      val dvOpt =
        case Xml.findChild (refElem, {uri = SOME nsDs, localName = "DigestValue"}) of
          SOME dv => Base64.decode (stripWhitespace (Xml.textContent dv))
        | NONE => NONE
    in
      case (dmOpt, dvOpt) of
        (NONE, _) => (UnsupportedAlgorithm ("unsupported DigestMethod on reference '" ^ uri ^ "'"), NONE)
      | (_, NONE) => (MalformedSignature ("invalid DigestValue base64 on reference '" ^ uri ^ "'"), NONE)
      | (SOME dAlg, SOME expectedDigest) =>
          if String.size uri > 0 andalso String.sub (uri, 0) = #"#" then
            let
              val id = String.extract (uri, 1, NONE)
            in
              case findElemById (sigRoot, id) of
                NONE => (DigestMismatch {reference = uri}, NONE)
              | SOME (targetEl, inhNs) =>
                  let
                    val form =
                      case Xml.findChild (refElem, {uri = SOME nsDs, localName = "Transforms"}) of
                        NONE => Xml.W3cC14n1_0 {withComments = false}
                      | SOME ts =>
                          let
                            val trs = Xml.findChildren (ts, {uri = SOME nsDs, localName = "Transform"})
                            fun pick [] = Xml.W3cC14n1_0 {withComments = false}
                              | pick (t :: rest) =
                                  (case Option.mapPartial (fn a => c14nFormOfUri (a, [])) (Xml.attrVal (t, "Algorithm")) of
                                     SOME f => f | NONE => pick rest)
                          in pick trs end
                    val bytes = Byte.stringToBytes (Xml.canonicalElement (form, inhNs) targetEl)
                    val actual = digestBytes (dAlg, bytes)
                  in
                    if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, NONE)
                    else (DigestMismatch {reference = uri}, NONE)
                  end
            end
          else
            let
              val partPath = stripQuery uri
              val partOpt = SOME (OpcUri.parse partPath) handle OpcUri.InvalidPartName _ => NONE
            in
              case partOpt of
                NONE => (MalformedSignature ("invalid part URI '" ^ uri ^ "'"), NONE)
              | SOME pn =>
                  (case readPart pn of
                     NONE => (DigestMismatch {reference = uri}, SOME pn)
                   | SOME rawBytes =>
                       let
                         (* Apply OPC RelationshipTransform if listed *)
                         val relTrOpt =
                           case Xml.findChild (refElem, {uri = SOME nsDs, localName = "Transforms"}) of
                             NONE => NONE
                           | SOME ts =>
                               List.find (fn t => Xml.attrVal (t, "Algorithm") = SOME uriRelTransform)
                                 (Xml.findChildren (ts, {uri = SOME nsDs, localName = "Transform"}))
                         val finalBytes =
                           case relTrOpt of
                             NONE => rawBytes
                           | SOME tr =>
                               let
                                 val relsDoc = Xml.parseBytes XmlConfig.default rawBytes
                                 val sIds =
                                   List.mapPartial (fn e =>
                                     if #localName (#name e) = "RelationshipReference" then Xml.attrVal (e, "SourceId") else NONE)
                                     (Xml.childElements tr)
                                 val sTypes =
                                   List.mapPartial (fn e =>
                                     if #localName (#name e) = "RelationshipsGroupReference" then Xml.attrVal (e, "SourceType") else NONE)
                                     (Xml.childElements tr)
                               in
                                 Byte.stringToBytes (relationshipTransform {relsDoc = relsDoc, sourceIds = sIds, sourceTypes = sTypes})
                               end
                         val actual = digestBytes (dAlg, finalBytes)
                       in
                         if ConstantTime.equalBytes (actual, expectedDigest) then (Valid, SOME pn)
                         else (DigestMismatch {reference = uri}, SOME pn)
                       end
                       handle _ => (MalformedSignature ("transform failed for '" ^ uri ^ "'"), SOME pn))
            end
    end

  fun verifySignatureDoc {partName, sigDoc, readPart} : verify_report =
    let
      val root = #root sigDoc
      val sigId = Xml.attrVal (root, "Id")
      val certs =
        case Xml.findChild (root, {uri = SOME nsDs, localName = "KeyInfo"}) of
          NONE => []
        | SOME ki =>
            List.concat (List.map (fn xd =>
              List.mapPartial (fn cEl =>
                case Base64.decode (stripWhitespace (Xml.textContent cEl)) of
                  SOME der => (SOME (parseCertDer der) handle SigError _ => NONE)
                | NONE => NONE)
                (Xml.findChildren (xd, {uri = SOME nsDs, localName = "X509Certificate"})))
              (Xml.findChildren (ki, {uri = SOME nsDs, localName = "X509Data"})))

      val signingTime =
        let
          fun findTimeIn objs =
            case objs of
              [] => NONE
            | ob :: rest =>
                (case Xml.findChild (ob, {uri = SOME nsOpcSig, localName = "SignatureProperties"}) of
                   SOME sps =>
                     (case Xml.findChild (sps, {uri = SOME nsOpcSig, localName = "SignatureProperty"}) of
                        SOME sp =>
                          (case Xml.findChild (sp, {uri = SOME nsOpcSig, localName = "SignatureTime"}) of
                             SOME st =>
                               (case Xml.findChild (st, {uri = SOME nsOpcSig, localName = "Value"}) of
                                  SOME v =>
                                    (SOME (CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
                                             (Ascii.trim (Xml.textContent v)))
                                     handle _ => NONE)
                                | NONE => findTimeIn rest)
                           | NONE => findTimeIn rest)
                      | NONE => findTimeIn rest)
                 | NONE => findTimeIn rest)
        in findTimeIn (Xml.findChildren (root, {uri = SOME nsDs, localName = "Object"})) end

      val signedInfoOpt = Xml.findChild (root, {uri = SOME nsDs, localName = "SignedInfo"})
      val sigValOpt = Xml.findChild (root, {uri = SOME nsDs, localName = "SignatureValue"})
    in
      case (signedInfoOpt, sigValOpt) of
        (SOME si, SOME svEl) =>
          let
            val sigMethodUri =
              case Xml.findChild (si, {uri = SOME nsDs, localName = "SignatureMethod"}) of
                SOME sm => Option.getOpt (Xml.attrVal (sm, "Algorithm"), "")
              | NONE => ""
            val c14nMethodEl = Xml.findChild (si, {uri = SOME nsDs, localName = "CanonicalizationMethod"})
            val c14nUri = case c14nMethodEl of SOME cm => Option.getOpt (Xml.attrVal (cm, "Algorithm"), uriC14n10) | NONE => uriC14n10
            val incPrefs =
              case c14nMethodEl of
                NONE => []
              | SOME cm =>
                  (case List.find (fn ch => #localName (#name ch) = "InclusiveNamespaces") (Xml.childElements cm) of
                     SOME incEl =>
                       (case Xml.attrVal (incEl, "PrefixList") of
                          SOME pl => String.tokens Char.isSpace pl
                        | NONE => [])
                   | NONE => [])
            val sigAlgOpt = parseSigUri sigMethodUri
            val algForInfo = Option.getOpt (sigAlgOpt, RsaSha256)

            (* Collect all references from SignedInfo AND from Object/Manifest *)
            val siRefs = Xml.findChildren (si, {uri = SOME nsDs, localName = "Reference"})
            val manifestRefs =
              List.concat (List.map (fn ob =>
                List.concat (List.map (fn mf => Xml.findChildren (mf, {uri = SOME nsDs, localName = "Reference"}))
                  (Xml.findChildren (ob, {uri = SOME nsDs, localName = "Manifest"}))))
                (Xml.findChildren (root, {uri = SOME nsDs, localName = "Object"})))
            val allRefs = siRefs @ manifestRefs
            val refResults = List.map (fn r => verifyReference (root, readPart, r)) allRefs
            val signedParts = List.mapPartial #2 refResults
            val firstBadRef = List.find (fn (st, _) => st <> Valid) refResults
            val info : signature_info = {
              partName = partName,
              signatureId = sigId,
              signingTime = signingTime,
              algorithm = algForInfo,
              signedParts = signedParts,
              certificates = certs
            }
          in
            case firstBadRef of
              SOME (badStatus, _) => {info = info, status = badStatus}
            | NONE =>
                (case (sigAlgOpt, c14nFormOfUri (c14nUri, incPrefs), Base64.decode (stripWhitespace (Xml.textContent svEl))) of
                   (NONE, _, _) => {info = info, status = UnsupportedAlgorithm sigMethodUri}
                 | (_, NONE, _) => {info = info, status = UnsupportedAlgorithm c14nUri}
                 | (_, _, NONE) => {info = info, status = MalformedSignature "invalid SignatureValue base64"}
                 | (SOME sAlg, SOME c14nForm, SOME sigBytes) =>
                     (case certs of
                        [] => {info = info, status = MalformedSignature "no X509Certificate found in KeyInfo"}
                      | cert :: _ =>
                          let
                            val inhNs = XmlCursor.inScopeNamespaces (XmlCursor.fromElement root)
                            val siBytes = Byte.stringToBytes (Xml.canonicalElement (c14nForm, inhNs) si)
                            val ok = verifyBytes (sAlg, #publicKey cert, siBytes, sigBytes)
                          in
                            {info = info, status = if ok then Valid else SignatureInvalid "cryptographic signature verification failed"}
                          end))
          end
      | _ =>
          {
            info = {partName = partName, signatureId = sigId, signingTime = signingTime,
                    algorithm = RsaSha256, signedParts = [], certificates = certs},
            status = MalformedSignature "missing SignedInfo or SignatureValue"
          }
    end

  fun createSignatureDoc {algorithm, privateKey, certificateDer, signingTime, parts, relsToSign} : Xml.document =
    let
      val dAlg = sigDigestAlg algorithm
      val dUri = digestUri dAlg
      val ds = XmlBuild.ns {prefix = NONE, uri = nsDs}
      val opcsig = XmlBuild.ns {prefix = NONE, uri = nsOpcSig}

      val partRefs =
        List.map
          (fn (pn, ct, bytes) =>
            let val dig = Base64.encode (digestBytes (dAlg, bytes))
            in
              #node ds "Reference" [XmlBuild.attr ("URI", OpcUri.toString pn ^ "?ContentType=" ^ ct)] [
                #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
                #node ds "DigestValue" [] [XmlBuild.txt dig]
              ]
            end)
          parts

      val relRefs =
        List.map
          (fn (pn, relsDoc, srcIds) =>
            let
              val canon = relationshipTransform {relsDoc = relsDoc, sourceIds = srcIds, sourceTypes = []}
              val dig = Base64.encode (digestBytes (dAlg, Byte.stringToBytes canon))
              val relFilterNodes =
                List.map (fn id => #node opcsig "RelationshipReference" [#decl opcsig, XmlBuild.attr ("SourceId", id)] []) srcIds
            in
              #node ds "Reference" [XmlBuild.attr ("URI", OpcUri.toString pn ^ "?ContentType=application/vnd.openxmlformats-package.relationships+xml")] [
                #node ds "Transforms" [] [
                  #node ds "Transform" [XmlBuild.attr ("Algorithm", uriRelTransform)] relFilterNodes,
                  #node ds "Transform" [XmlBuild.attr ("Algorithm", uriC14n10)] []
                ],
                #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
                #node ds "DigestValue" [] [XmlBuild.txt dig]
              ]
            end)
          relsToSign

      val timeStr =
        case signingTime of
          SOME inst => CalendarFormat.toRfc3339Utc inst
        | NONE => "2026-01-01T00:00:00Z"

      val pkgObjEl =
        #el ds "Object" [XmlBuild.attr ("Id", "idPackageObject")] [
          #node ds "Manifest" [] (partRefs @ relRefs),
          #node ds "SignatureProperties" [] [
            #node ds "SignatureProperty" [XmlBuild.attr ("Id", "idSignatureTime"), XmlBuild.attr ("Target", "#idPackageSignature")] [
              #node opcsig "SignatureTime" [#decl opcsig] [
                #node opcsig "Format" [] [XmlBuild.txt "YYYY-MM-DDThh:mm:ssTZD"],
                #node opcsig "Value" [] [XmlBuild.txt timeStr]
              ]
            ]
          ]
        ]

      val rootInh = [(NONE, nsDs)]
      val pkgObjBytes = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, rootInh) pkgObjEl)
      val pkgObjDig = Base64.encode (digestBytes (dAlg, pkgObjBytes))

      val signedInfoEl =
        #el ds "SignedInfo" [] [
          #node ds "CanonicalizationMethod" [XmlBuild.attr ("Algorithm", uriC14n10)] [],
          #node ds "SignatureMethod" [XmlBuild.attr ("Algorithm", sigUri algorithm)] [],
          #node ds "Reference" [XmlBuild.attr ("Type", "http://www.w3.org/2000/09/xmldsig#Object"), XmlBuild.attr ("URI", "#idPackageObject")] [
            #node ds "DigestMethod" [XmlBuild.attr ("Algorithm", dUri)] [],
            #node ds "DigestValue" [] [XmlBuild.txt pkgObjDig]
          ]
        ]

      val siCanon = Byte.stringToBytes (Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, rootInh) signedInfoEl)
      val sigBytes = signBytes (algorithm, privateKey, siCanon)
      val sigB64 = Base64.encode sigBytes
      val certB64 = Base64.encode certificateDer

      val root =
        #el ds "Signature" [#decl ds, XmlBuild.attr ("Id", "idPackageSignature")] [
          Xml.Element signedInfoEl,
          #node ds "SignatureValue" [] [XmlBuild.txt sigB64],
          #node ds "KeyInfo" [] [
            #node ds "X509Data" [] [
              #node ds "X509Certificate" [] [XmlBuild.txt certB64]
            ]
          ],
          Xml.Element pkgObjEl
        ]
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = SOME true,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = root,
        epilog = []
      }
    end
end
