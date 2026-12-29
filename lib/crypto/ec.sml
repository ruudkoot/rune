(* Ec: Jacobian-projective NIST P-256/P-384/P-521/secp256k1 (ECDSA RFC 6979 &
   ECDH), RFC 7748 X25519/X448 Montgomery ladder, RFC 8032 Ed25519/Ed448
   Twisted Edwards, and RFC 7919 FFDHE (docs/plans/lib/pki.md, M3).

   Implements: EC *)
structure Ec :> EC =
struct
  fun fail (c, m) = raise CryptoError.CryptoError {code = c, message = m}

  datatype curve = P256 | P384 | P521 | Secp256k1
  datatype ffdhe_group = Ffdhe2048 | Ffdhe3072 | Ffdhe4096
  type point = {x : IntInf.int, y : IntInf.int}

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val i3 = IntInf.fromInt 3
  val i4 = IntInf.fromInt 4
  val i8 = IntInf.fromInt 8

  fun hexInt (s : string) : IntInf.int =
    case StringCvt.scanString (IntInf.scan StringCvt.HEX) s of
      SOME v => v | NONE => fail ("EC-CONST", "bad hex constant")

  (* Constant-time conditional swap on non-negative field elements via two's-complement mask. *)
  fun cswapInt (swap : int, (a : IntInf.int, b : IntInf.int)) : IntInf.int * IntInf.int =
    let
      val mask = IntInf.~ (IntInf.fromInt swap)
      val d = IntInf.andb (mask, IntInf.xorb (a, b))
    in
      (IntInf.xorb (a, d), IntInf.xorb (b, d))
    end

  (* ---- Weierstrass Prime Curves (Jacobian Projective Coordinates!) ---- *)

  type curve_params = {
    p : IntInf.int,
    a : IntInf.int,
    aIsNeg3 : bool,
    b : IntInf.int,
    n : IntInf.int,
    gx : IntInf.int,
    gy : IntInf.int,
    coordBytes : int,
    bitSize : int
  }

  val paramsP256 : curve_params = {
    p  = hexInt "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
    a  = hexInt "ffffffff00000001000000000000000000000000fffffffffffffffffffffffc",
    aIsNeg3 = true,
    b  = hexInt "5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b",
    n  = hexInt "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551",
    gx = hexInt "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
    gy = hexInt "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
    coordBytes = 32, bitSize = 256
  }

  val paramsP384 : curve_params = {
    p  = hexInt "fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff",
    a  = hexInt "fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000fffffffc",
    aIsNeg3 = true,
    b  = hexInt "b3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef",
    n  = hexInt "ffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973",
    gx = hexInt "aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7",
    gy = hexInt "3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f",
    coordBytes = 48, bitSize = 384
  }

  val paramsP521 : curve_params = {
    p  = hexInt "01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    a  = hexInt "01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffc",
    aIsNeg3 = true,
    b  = hexInt "0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00",
    n  = hexInt "01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409",
    gx = hexInt "00c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66",
    gy = hexInt "011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16650",
    coordBytes = 66, bitSize = 521
  }

  val paramsSecp256k1 : curve_params = {
    p  = hexInt "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
    a  = i0,
    aIsNeg3 = false,
    b  = IntInf.fromInt 7,
    n  = hexInt "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
    gx = hexInt "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    gy = hexInt "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    coordBytes = 32, bitSize = 256
  }

  fun paramsOf P256 = paramsP256
    | paramsOf P384 = paramsP384
    | paramsOf P521 = paramsP521
    | paramsOf Secp256k1 = paramsSecp256k1

  fun coordByteLen c = #coordBytes (paramsOf c)
  fun curveOrder c = #n (paramsOf c)

  fun isOnCurve (c : curve) ({x, y} : point) : bool =
    let
      val cp = paramsOf c
      val p = #p cp
    in
      IntInf.>= (x, i0) andalso IntInf.< (x, p)
      andalso IntInf.>= (y, i0) andalso IntInf.< (y, p)
      andalso
        let
          val lhs = IntInf.mod (IntInf.* (y, y), p)
          val x2 = IntInf.mod (IntInf.* (x, x), p)
          val rhs = IntInf.mod (IntInf.+ (IntInf.+ (IntInf.* (x2, x), IntInf.* (#a cp, x)), #b cp), p)
        in lhs = rhs end
    end

  fun decodePoint (c : curve) (bv : Word8Vector.vector) : point option =
    let
      val cp = paramsOf c
      val p = #p cp
      val clen = #coordBytes cp
      val len = Word8Vector.length bv
    in
      if len = 0 then NONE
      else
        let val hdr = Word8Vector.sub (bv, 0)
        in
          if hdr = 0wx04 andalso len = 1 + 2 * clen then
            let
              val x = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 1, SOME clen)))
              val y = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 1 + clen, SOME clen)))
              val pt = {x = x, y = y}
            in if isOnCurve c pt then SOME pt else NONE end
          else if (hdr = 0wx02 orelse hdr = 0wx03) andalso len = 1 + clen then
            let
              val x = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 1, SOME clen)))
            in
              if IntInf.>= (x, p) then NONE
              else
                let
                  val x2 = IntInf.mod (IntInf.* (x, x), p)
                  val rhs = IntInf.mod (IntInf.+ (IntInf.+ (IntInf.* (x2, x), IntInf.* (#a cp, x)), #b cp), p)
                in
                  case BigIntCrypto.modSqrt (rhs, p) of
                    NONE => NONE
                  | SOME y0 =>
                      let
                        val wantOdd = (hdr = 0wx03)
                      in
                        if y0 = i0 andalso wantOdd then NONE
                        else
                          let
                            val isOdd = IntInf.andb (y0, i1) = i1
                            val y = if isOdd = wantOdd then y0 else IntInf.mod (IntInf.- (p, y0), p)
                            val pt = {x = x, y = y}
                          in if isOnCurve c pt then SOME pt else NONE end
                      end
                end
            end
          else NONE
        end
    end

  fun encodePoint (c : curve) {compressed : bool} ({x, y} : point) : Word8Vector.vector =
    let val clen = #coordBytes (paramsOf c)
    in
      if compressed then
        let val hdr = if IntInf.andb (y, i1) = i1 then 0wx03 else 0wx02
        in Word8Vector.concat [Word8Vector.fromList [hdr], BigIntCrypto.i2osp (x, clen)] end
      else
        Word8Vector.concat [Word8Vector.fromList [0wx04], BigIntCrypto.i2osp (x, clen), BigIntCrypto.i2osp (y, clen)]
    end

  (* Jacobian projective point (X, Y, Z) representing affine (X/Z^2, Y/Z^3), with Z = 0 as infinity *)
  type jac = IntInf.int * IntInf.int * IntInf.int
  val jacInf : jac = (i0, i1, i0)

  fun jacDouble (cp : curve_params) ((x1, y1, z1) : jac) : jac =
    if z1 = i0 orelse y1 = i0 then jacInf
    else
      let
        val p = #p cp
        fun m x = IntInf.mod (x, p)
        val y1sq = m (IntInf.* (y1, y1))
        val s = m (IntInf.* (i4, IntInf.* (x1, y1sq)))
        val M =
          if #aIsNeg3 cp then
            let val z1sq = m (IntInf.* (z1, z1))
            in m (IntInf.* (i3, m (IntInf.* (IntInf.- (x1, z1sq), IntInf.+ (x1, z1sq))))) end
          else if #a cp = i0 then
            m (IntInf.* (i3, m (IntInf.* (x1, x1))))
          else
            let val z1sq = m (IntInf.* (z1, z1))
                val z1p4 = m (IntInf.* (z1sq, z1sq))
            in m (IntInf.+ (IntInf.* (i3, m (IntInf.* (x1, x1))), IntInf.* (#a cp, z1p4))) end
        val x3 = m (IntInf.- (IntInf.* (M, M), IntInf.* (i2, s)))
        val y3 = m (IntInf.- (IntInf.* (M, IntInf.- (s, x3)), IntInf.* (i8, m (IntInf.* (y1sq, y1sq)))))
        val z3 = m (IntInf.* (i2, IntInf.* (y1, z1)))
      in (x3, y3, z3) end

  fun jacAdd (cp : curve_params) (p1 as (x1, y1, z1) : jac, p2 as (x2, y2, z2) : jac) : jac =
    if z1 = i0 then p2
    else if z2 = i0 then p1
    else
      let
        val p = #p cp
        fun m x = IntInf.mod (x, p)
        val z1sq = m (IntInf.* (z1, z1))
        val z2sq = m (IntInf.* (z2, z2))
        val u1 = m (IntInf.* (x1, z2sq))
        val u2 = m (IntInf.* (x2, z1sq))
        val s1 = m (IntInf.* (y1, m (IntInf.* (z2, z2sq))))
        val s2 = m (IntInf.* (y2, m (IntInf.* (z1, z1sq))))
      in
        if u1 = u2 then
          if s1 = s2 then jacDouble cp p1 else jacInf
        else
          let
            val h = m (IntInf.- (u2, u1))
            val r = m (IntInf.- (s2, s1))
            val h2 = m (IntInf.* (h, h))
            val h3 = m (IntInf.* (h, h2))
            val u1h2 = m (IntInf.* (u1, h2))
            val x3 = m (IntInf.- (IntInf.- (IntInf.* (r, r), h3), IntInf.* (i2, u1h2)))
            val y3 = m (IntInf.- (IntInf.* (r, IntInf.- (u1h2, x3)), IntInf.* (s1, h3)))
            val z3 = m (IntInf.* (h, IntInf.* (z1, z2)))
          in (x3, y3, z3) end
      end

  fun cswapJac (sw : int, (x0, y0, z0) : jac, (x1, y1, z1) : jac) : jac * jac =
    let
      val (x0', x1') = cswapInt (sw, (x0, x1))
      val (y0', y1') = cswapInt (sw, (y0, y1))
      val (z0', z1') = cswapInt (sw, (z0, z1))
    in ((x0', y0', z0'), (x1', y1', z1')) end

  (* Fixed-iteration regularized Montgomery ladder for secret scalars (ECDH, ECDSA signing, keygen). *)
  fun jacMulSecret (cp : curve_params) (k : IntInf.int, pt : jac) : jac =
    let
      val n = #n cp
      val k0 = IntInf.mod (k, n)
    in
      if k0 = i0 then jacInf
      else
        let
          val L = #bitSize cp
          val k1 = IntInf.+ (k0, n)
          val k2 = IntInf.+ (k1, n)
          val bitL = IntInf.toInt (IntInf.andb (IntInf.~>> (k1, Word.fromInt L), i1))
          val (kReg, _) = cswapInt (1 - bitL, (k1, k2))
          fun lp (t, r0, r1, swap) =
            if t < 0 then
              let val (r0f, _) = cswapJac (swap, r0, r1) in r0f end
            else
              let
                val kt = IntInf.toInt (IntInf.andb (IntInf.~>> (kReg, Word.fromInt t), i1))
                val sw = Word.toInt (Word.xorb (Word.fromInt swap, Word.fromInt kt))
                val (a0, a1) = cswapJac (sw, r0, r1)
                val a1' = jacAdd cp (a0, a1)
                val a0' = jacDouble cp a0
              in lp (t - 1, a0', a1', kt) end
        in lp (L - 1, pt, jacDouble cp pt, 0) end
    end

  (* Simultaneous double-scalar multiplication (Shamir's trick) for public ECDSA verification. *)
  fun jacMulShamir (cp : curve_params) (u1 : IntInf.int, p1 : jac, u2 : IntInf.int, p2 : jac) : jac =
    let
      val p12 = jacAdd cp (p1, p2)
      val top = Int.max (BigIntCrypto.bitLength u1, BigIntCrypto.bitLength u2)
      fun lp (t, acc) =
        if t < 0 then acc
        else
          let
            val accD = jacDouble cp acc
            val b1 = IntInf.andb (IntInf.~>> (u1, Word.fromInt t), i1) <> i0
            val b2 = IntInf.andb (IntInf.~>> (u2, Word.fromInt t), i1) <> i0
            val acc' =
              case (b1, b2) of
                (true, true)   => jacAdd cp (accD, p12)
              | (true, false)  => jacAdd cp (accD, p1)
              | (false, true)  => jacAdd cp (accD, p2)
              | (false, false) => accD
          in lp (t - 1, acc') end
    in lp (top - 1, jacInf) end

  fun jacToAffine (cp : curve_params) ((x, y, z) : jac) : point option =
    if z = i0 then NONE
    else
      case BigIntCrypto.modInv (z, #p cp) of
        NONE => NONE
      | SOME zInv =>
          let
            val p = #p cp
            val zInv2 = IntInf.mod (IntInf.* (zInv, zInv), p)
            val zInv3 = IntInf.mod (IntInf.* (zInv2, zInv), p)
          in SOME {x = IntInf.mod (IntInf.* (x, zInv2), p), y = IntInf.mod (IntInf.* (y, zInv3), p)} end

  fun publicFromScalar (c : curve) (d : IntInf.int) : point =
    let
      val cp = paramsOf c
      val () = if IntInf.< (d, i1) orelse IntInf.>= (d, #n cp) then fail ("EC-SCALAR", "EC private scalar out of range [1, n-1]") else ()
    in
      case jacToAffine cp (jacMulSecret cp (d, (#gx cp, #gy cp, i1))) of
        SOME pt => pt | NONE => fail ("EC-INF", "scalar multiplication produced infinity")
    end

  fun generateKey rng c =
    let
      val cp = paramsOf c
      val d = CryptoRandom.intInfRange rng (i1, IntInf.- (#n cp, i1))
    in {d = d, pub = publicFromScalar c d} end

  fun ecdh c {privateScalar, peerPublicBytes} =
    let val cp = paramsOf c
    in
      if IntInf.< (privateScalar, i1) orelse IntInf.>= (privateScalar, #n cp) then NONE
      else
        case decodePoint c peerPublicBytes of
          NONE => NONE
        | SOME {x, y} =>
            (case jacToAffine cp (jacMulSecret cp (privateScalar, (x, y, i1))) of
               NONE => NONE
             | SOME shared => SOME (BigIntCrypto.i2osp (#x shared, #coordBytes cp)))
    end

  (* ---- RFC 6979 Deterministic ECDSA ---- *)

  fun hashMsg (h : CryptoHash.alg, msg : Word8Vector.vector) : Word8Vector.vector =
    CryptoHash.digest (h, msg)

  fun hmacMsg (h : CryptoHash.alg, key : Word8Vector.vector, msg : Word8Vector.vector) : Word8Vector.vector =
    CryptoHash.hmac (h, {key = key, message = msg})

  fun bits2int (cp : curve_params, hBytes : Word8Vector.vector) : IntInf.int =
    let
      val hBits = Word8Vector.length hBytes * 8
      val v = BigIntCrypto.os2ip hBytes
    in
      if hBits > #bitSize cp then IntInf.~>> (v, Word.fromInt (hBits - #bitSize cp))
      else v
    end

  fun ecdsaSign {curve, hash, privateScalar, message} =
    let
      val cp = paramsOf curve
      val q = #n cp
      val () = if IntInf.< (privateScalar, i1) orelse IntInf.>= (privateScalar, q) then fail ("EC-SCALAR", "ECDSA private key out of range") else ()
      val hBytes = hashMsg (hash, message)
      val z = bits2int (cp, hBytes)
      val qLen = #coordBytes cp
      val hLen = Word8Vector.length hBytes
      val xOct = BigIntCrypto.i2osp (privateScalar, qLen)
      val h1 = IntInf.mod (z, q)
      val hOct = BigIntCrypto.i2osp (h1, qLen)
      val v0 = Word8Vector.tabulate (hLen, fn _ => 0wx01)
      val k0 = Word8Vector.tabulate (hLen, fn _ => 0wx00)
      val k1 = hmacMsg (hash, k0, Word8Vector.concat [v0, Word8Vector.fromList [0w0], xOct, hOct])
      val v1 = hmacMsg (hash, k1, v0)
      val k2 = hmacMsg (hash, k1, Word8Vector.concat [v1, Word8Vector.fromList [0w1], xOct, hOct])
      val v2 = hmacMsg (hash, k2, v1)
      val gPt = (#gx cp, #gy cp, i1)
      fun gen (kk, vv) =
        let
          fun fill (curV, accRev, got) =
            if got >= qLen then (curV, Word8VectorSlice.vector (Word8VectorSlice.slice (Word8Vector.concat (List.rev accRev), 0, SOME qLen)))
            else
              let val nextV = hmacMsg (hash, kk, curV)
              in fill (nextV, nextV :: accRev, got + Word8Vector.length nextV) end
          val (vv', tBytes) = fill (vv, [], 0)
          val cand = bits2int (cp, tBytes)
          fun retry () =
            let
              val kk' = hmacMsg (hash, kk, Word8Vector.concat [vv', Word8Vector.fromList [0w0]])
              val vv'' = hmacMsg (hash, kk', vv')
            in gen (kk', vv'') end
        in
          if IntInf.< (cand, i1) orelse IntInf.>= (cand, q) then retry ()
          else
            case jacToAffine cp (jacMulSecret cp (cand, gPt)) of
              NONE => retry ()
            | SOME rPt =>
                let val r = IntInf.mod (#x rPt, q)
                in
                  if r = i0 then retry ()
                  else
                    case BigIntCrypto.modInv (cand, q) of
                      NONE => retry ()
                    | SOME kInv =>
                        let val s = IntInf.mod (IntInf.* (kInv, IntInf.+ (z, IntInf.* (r, privateScalar))), q)
                        in if s = i0 then retry () else {r = r, s = s} end
                end
        end
    in gen (k2, v2) end

  fun ecdsaVerify {curve, hash, publicPoint, message, sigVal = {r, s}} =
    let
      val cp = paramsOf curve
      val q = #n cp
    in
      if not (isOnCurve curve publicPoint)
         orelse IntInf.< (r, i1) orelse IntInf.>= (r, q)
         orelse IntInf.< (s, i1) orelse IntInf.>= (s, q)
      then false
      else
        case BigIntCrypto.modInv (s, q) of
          NONE => false
        | SOME w =>
            let
              val z = bits2int (cp, hashMsg (hash, message))
              val u1 = IntInf.mod (IntInf.* (z, w), q)
              val u2 = IntInf.mod (IntInf.* (r, w), q)
              val sum = jacMulShamir cp (u1, (#gx cp, #gy cp, i1), u2, (#x publicPoint, #y publicPoint, i1))
            in
              case jacToAffine cp sum of
                NONE => false
              | SOME pt => IntInf.mod (#x pt, q) = r
            end
    end

  fun ecdsaSigToRaw c {r, s} =
    let val clen = coordByteLen c
    in
      if IntInf.< (r, i0) orelse IntInf.< (s, i0)
         orelse BigIntCrypto.bitLength r > clen * 8 orelse BigIntCrypto.bitLength s > clen * 8 then
        fail ("EC-SIG", "ECDSA signature component out of range for curve")
      else
        Word8Vector.concat [BigIntCrypto.i2osp (r, clen), BigIntCrypto.i2osp (s, clen)]
    end

  fun ecdsaSigFromRaw c raw =
    let val clen = coordByteLen c
    in
      if Word8Vector.length raw <> 2 * clen then NONE
      else
        let
          val r = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME clen)))
          val s = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (raw, clen, SOME clen)))
        in SOME {r = r, s = s} end
    end

  fun encodeDerPosInt (x : IntInf.int) : Word8Vector.vector =
    if IntInf.< (x, i0) then fail ("EC-DER", "DER ECDSA integer must be non-negative")
    else
      let
        val bl = BigIntCrypto.byteLength x
        val raw = if bl = 0 then Word8Vector.fromList [0w0] else BigIntCrypto.i2osp (x, bl)
        val body = if Word8.andb (Word8Vector.sub (raw, 0), 0wx80) <> 0w0 then Word8Vector.concat [Word8Vector.fromList [0w0], raw] else raw
        val len = Word8Vector.length body
        val lenBytes =
          if len < 128 then Word8Vector.fromList [Word8.fromInt len]
          else if len < 256 then Word8Vector.fromList [0wx81, Word8.fromInt len]
          else if len < 65536 then Word8Vector.fromList [0wx82, Word8.fromInt (len div 256), Word8.fromInt (len mod 256)]
          else fail ("EC-DER", "DER ECDSA integer too large")
      in Word8Vector.concat [Word8Vector.fromList [0wx02], lenBytes, body] end

  fun ecdsaSigToDer {r, s} =
    let
      val body = Word8Vector.concat [encodeDerPosInt r, encodeDerPosInt s]
      val len = Word8Vector.length body
      val lenBytes =
        if len < 128 then Word8Vector.fromList [Word8.fromInt len]
        else if len < 256 then Word8Vector.fromList [0wx81, Word8.fromInt len]
        else Word8Vector.fromList [0wx82, Word8.fromInt (len div 256), Word8.fromInt (len mod 256)]
    in Word8Vector.concat [Word8Vector.fromList [0wx30], lenBytes, body] end

  (* Strict canonical DER parser for Ecdsa-Sig-Value (Wycheproof hardened!) *)
  fun ecdsaSigFromDer (der : Word8Vector.vector) : {r : IntInf.int, s : IntInf.int} option =
    let
      val n = Word8Vector.length der
      fun readLen off =
        if off >= n then NONE
        else
          let val b = Word8.toInt (Word8Vector.sub (der, off))
          in
            if b < 128 then SOME (b, off + 1)
            else if b = 0x81 andalso off + 1 < n then
              let val l = Word8.toInt (Word8Vector.sub (der, off + 1))
              in if l >= 128 then SOME (l, off + 2) else NONE end
            else if b = 0x82 andalso off + 2 < n then
              let val l = Word8.toInt (Word8Vector.sub (der, off + 1)) * 256 + Word8.toInt (Word8Vector.sub (der, off + 2))
              in if l >= 256 then SOME (l, off + 3) else NONE end
            else NONE
          end
      fun readPosInt off =
        if off >= n orelse Word8Vector.sub (der, off) <> 0wx02 then NONE
        else
          case readLen (off + 1) of
            NONE => NONE
          | SOME (len, start) =>
              if len <= 0 orelse start + len > n then NONE
              else
                let val b0 = Word8Vector.sub (der, start)
                in
                  (* Reject negative (MSB=1) and non-minimal leading 0x00 *)
                  if Word8.andb (b0, 0wx80) <> 0w0 then NONE
                  else if len > 1 andalso b0 = 0w0 andalso Word8.andb (Word8Vector.sub (der, start + 1), 0wx80) = 0w0 then NONE
                  else
                    let val v = BigIntCrypto.os2ip (Word8VectorSlice.vector (Word8VectorSlice.slice (der, start, SOME len)))
                    in if IntInf.<= (v, i0) then NONE else SOME (v, start + len) end
                end
    in
      if n < 6 orelse Word8Vector.sub (der, 0) <> 0wx30 then NONE
      else
        case readLen 1 of
          NONE => NONE
        | SOME (seqLen, bodyStart) =>
            if bodyStart + seqLen <> n then NONE
            else
              case readPosInt bodyStart of
                NONE => NONE
              | SOME (r, off2) =>
                  (case readPosInt off2 of
                     NONE => NONE
                   | SOME (s, offEnd) => if offEnd = n then SOME {r = r, s = s} else NONE)
    end

  (* ---- RFC 7748 Montgomery X25519 and X448 ---- *)

  val p25519 : IntInf.int = IntInf.- (IntInf.<< (i1, 0w255), IntInf.fromInt 19)
  val a24_25519 : IntInf.int = IntInf.fromInt 121665
  val p448 : IntInf.int = IntInf.- (IntInf.- (IntInf.<< (i1, 0w448), IntInf.<< (i1, 0w224)), i1)
  val a24_448 : IntInf.int = IntInf.fromInt 39081

  fun montgomeryLadder (p : IntInf.int, a24 : IntInf.int, bits : int, k : IntInf.int, u : IntInf.int) : IntInf.int =
    let
      fun m x = IntInf.mod (x, p)
      fun lp (t, x2, z2, x3, z3, swap) =
        if t < 0 then
          let
            val (x2f, _) = cswapInt (swap, (x2, x3))
            val (z2f, _) = cswapInt (swap, (z2, z3))
            val zInv = BigIntCrypto.modPow (z2f, IntInf.- (p, i2), p)
          in m (IntInf.* (x2f, zInv)) end
        else
          let
            val kt = IntInf.toInt (IntInf.andb (IntInf.~>> (k, Word.fromInt t), i1))
            val sw = Word.toInt (Word.xorb (Word.fromInt swap, Word.fromInt kt))
            val (x2a, x3a) = cswapInt (sw, (x2, x3))
            val (z2a, z3a) = cswapInt (sw, (z2, z3))
            val A = m (IntInf.+ (x2a, z2a))
            val AA = m (IntInf.* (A, A))
            val B = m (IntInf.- (x2a, z2a))
            val BB = m (IntInf.* (B, B))
            val E = m (IntInf.- (AA, BB))
            val C = m (IntInf.+ (x3a, z3a))
            val D = m (IntInf.- (x3a, z3a))
            val DA = m (IntInf.* (D, A))
            val CB = m (IntInf.* (C, B))
            val x3' = m (IntInf.* (IntInf.+ (DA, CB), IntInf.+ (DA, CB)))
            val z3' = m (IntInf.* (u, m (IntInf.* (IntInf.- (DA, CB), IntInf.- (DA, CB)))))
            val x2' = m (IntInf.* (AA, BB))
            val z2' = m (IntInf.* (E, m (IntInf.+ (AA, IntInf.* (a24, E)))))
          in lp (t - 1, x2', z2', x3', z3', kt) end
    in lp (bits - 1, i1, i0, u, i1, 0) end

  fun clamp25519 (s32 : Word8Vector.vector) : IntInf.int =
    let
      val clamped = Word8Vector.tabulate (32, fn i =>
        let val b = Word8Vector.sub (s32, i)
        in
          if i = 0 then Word8.andb (b, 0wxF8)
          else if i = 31 then Word8.orb (Word8.andb (b, 0wx7F), 0wx40)
          else b
        end)
    in BigIntCrypto.os2ipLE clamped end

  fun x25519Raw (s32 : Word8Vector.vector, u32 : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length s32 <> 32 orelse Word8Vector.length u32 <> 32 then
      fail ("X25519-LEN", "X25519 inputs must be 32 bytes")
    else
      let
        val uMasked = Word8Vector.tabulate (32, fn i =>
          if i = 31 then Word8.andb (Word8Vector.sub (u32, 31), 0wx7F) else Word8Vector.sub (u32, i))
        val u = IntInf.mod (BigIntCrypto.os2ipLE uMasked, p25519)
        val res = montgomeryLadder (p25519, a24_25519, 255, clamp25519 s32, u)
      in BigIntCrypto.i2ospLE (res, 32) end

  val x25519BasePoint : Word8Vector.vector = Word8Vector.tabulate (32, fn i => if i = 0 then 0w9 else 0w0)
  fun x25519Base s32 = x25519Raw (s32, x25519BasePoint)

  fun isAllZero (v : Word8Vector.vector) : bool =
    Word8Vector.foldl (fn (b, acc) => Word8.orb (b, acc)) 0w0 v = 0w0

  fun x25519 {scalar32, peerPub32} =
    let val out = x25519Raw (scalar32, peerPub32)
    in if isAllZero out then NONE else SOME out end

  fun x25519GenerateKey rng =
    let val priv = CryptoRandom.bytes rng 32
    in {privateKey = priv, publicKey = x25519Base priv} end

  fun clamp448 (s56 : Word8Vector.vector) : IntInf.int =
    let
      val clamped = Word8Vector.tabulate (56, fn i =>
        let val b = Word8Vector.sub (s56, i)
        in
          if i = 0 then Word8.andb (b, 0wxFC)
          else if i = 55 then Word8.orb (b, 0wx80)
          else b
        end)
    in BigIntCrypto.os2ipLE clamped end

  fun x448Raw (s56 : Word8Vector.vector, u56 : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length s56 <> 56 orelse Word8Vector.length u56 <> 56 then
      fail ("X448-LEN", "X448 inputs must be 56 bytes")
    else
      let
        val u = IntInf.mod (BigIntCrypto.os2ipLE u56, p448)
        val res = montgomeryLadder (p448, a24_448, 448, clamp448 s56, u)
      in BigIntCrypto.i2ospLE (res, 56) end

  val x448BasePoint : Word8Vector.vector = Word8Vector.tabulate (56, fn i => if i = 0 then 0w5 else 0w0)
  fun x448Base s56 = x448Raw (s56, x448BasePoint)
  fun x448 {scalar56, peerPub56} =
    let val out = x448Raw (scalar56, peerPub56)
    in if isAllZero out then NONE else SOME out end
  fun x448GenerateKey rng =
    let val priv = CryptoRandom.bytes rng 56
    in {privateKey = priv, publicKey = x448Base priv} end

  (* ---- RFC 8032 Ed25519 (Extended Twisted Edwards Coordinates) ---- *)

  val ed25519L : IntInf.int = IntInf.+ (IntInf.<< (i1, 0w252), hexInt "14def9dea2f79cd65812631a5cf5d3ed")
  val ed25519D : IntInf.int =
    IntInf.mod (IntInf.* (IntInf.~ (IntInf.fromInt 121665), Option.valOf (BigIntCrypto.modInv (IntInf.fromInt 121666, p25519))), p25519)
  val ed25519By : IntInf.int = IntInf.mod (IntInf.* (i4, Option.valOf (BigIntCrypto.modInv (IntInf.fromInt 5, p25519))), p25519)
  val ed25519Bx : IntInf.int = hexInt "216936d3cd6e53fec0a4e231fdd6dc5c692cc7609525a7b2c9562d608f25d51a"

  type ed25519_pt = IntInf.int * IntInf.int * IntInf.int * IntInf.int (* X, Y, Z, T *)
  val ed25519Id : ed25519_pt = (i0, i1, i1, i0)
  val ed25519BasePt : ed25519_pt = (ed25519Bx, ed25519By, i1, IntInf.mod (IntInf.* (ed25519Bx, ed25519By), p25519))

  fun ed25519Add ((x1, y1, z1, t1) : ed25519_pt, (x2, y2, z2, t2) : ed25519_pt) : ed25519_pt =
    let
      fun m x = IntInf.mod (x, p25519)
      val A = m (IntInf.* (IntInf.- (y1, x1), IntInf.- (y2, x2)))
      val B = m (IntInf.* (IntInf.+ (y1, x1), IntInf.+ (y2, x2)))
      val C = m (IntInf.* (IntInf.* (i2, ed25519D), m (IntInf.* (t1, t2))))
      val D = m (IntInf.* (i2, IntInf.* (z1, z2)))
      val E = m (IntInf.- (B, A))
      val F = m (IntInf.- (D, C))
      val G = m (IntInf.+ (D, C))
      val H = m (IntInf.+ (B, A))
    in (m (IntInf.* (E, F)), m (IntInf.* (G, H)), m (IntInf.* (F, G)), m (IntInf.* (E, H))) end

  fun ed25519Double ((x1, y1, z1, _) : ed25519_pt) : ed25519_pt =
    let
      fun m x = IntInf.mod (x, p25519)
      val A = m (IntInf.* (x1, x1))
      val B = m (IntInf.* (y1, y1))
      val C = m (IntInf.* (i2, m (IntInf.* (z1, z1))))
      val H = m (IntInf.+ (A, B))
      val xy = m (IntInf.+ (x1, y1))
      val E = m (IntInf.- (H, m (IntInf.* (xy, xy))))
      val G = m (IntInf.- (A, B))
      val F = m (IntInf.+ (C, G))
    in (m (IntInf.* (E, F)), m (IntInf.* (G, H)), m (IntInf.* (F, G)), m (IntInf.* (E, H))) end

  fun ed25519Neg ((x, y, z, t) : ed25519_pt) : ed25519_pt =
    (IntInf.mod (IntInf.~ x, p25519), y, z, IntInf.mod (IntInf.~ t, p25519))

  fun ed25519IsId ((x, y, z, _) : ed25519_pt) : bool =
    z <> i0 andalso IntInf.mod (x, p25519) = i0 andalso IntInf.mod (IntInf.- (y, z), p25519) = i0

  fun ed25519IsSmallOrder (pt : ed25519_pt) : bool =
    ed25519IsId (ed25519Double (ed25519Double (ed25519Double pt)))

  fun ed25519Eq ((x1, y1, z1, _) : ed25519_pt, (x2, y2, z2, _) : ed25519_pt) : bool =
    z1 <> i0 andalso z2 <> i0
    andalso IntInf.mod (IntInf.- (IntInf.* (x1, z2), IntInf.* (x2, z1)), p25519) = i0
    andalso IntInf.mod (IntInf.- (IntInf.* (y1, z2), IntInf.* (y2, z1)), p25519) = i0

  fun cswapEd25519 (sw : int, (x0, y0, z0, t0) : ed25519_pt, (x1, y1, z1, t1) : ed25519_pt) : ed25519_pt * ed25519_pt =
    let
      val (x0', x1') = cswapInt (sw, (x0, x1))
      val (y0', y1') = cswapInt (sw, (y0, y1))
      val (z0', z1') = cswapInt (sw, (z0, z1))
      val (t0', t1') = cswapInt (sw, (t0, t1))
    in ((x0', y0', z0', t0'), (x1', y1', z1', t1')) end

  (* Constant-time 256-bit complete twisted Edwards Montgomery ladder for secret Ed25519 scalars. *)
  fun ed25519MulSecret (k : IntInf.int, pt : ed25519_pt) : ed25519_pt =
    let
      fun lp (t, r0, r1, swap) =
        if t < 0 then
          let val (r0f, _) = cswapEd25519 (swap, r0, r1) in r0f end
        else
          let
            val kt = IntInf.toInt (IntInf.andb (IntInf.~>> (k, Word.fromInt t), i1))
            val sw = Word.toInt (Word.xorb (Word.fromInt swap, Word.fromInt kt))
            val (a0, a1) = cswapEd25519 (sw, r0, r1)
          in lp (t - 1, ed25519Double a0, ed25519Add (a0, a1), kt) end
    in lp (255, ed25519Id, pt, 0) end

  (* Simultaneous double-scalar multiplication (Shamir's trick) for public Ed25519 verification. *)
  fun ed25519MulShamir (u1 : IntInf.int, p1 : ed25519_pt, u2 : IntInf.int, p2 : ed25519_pt) : ed25519_pt =
    let
      val p12 = ed25519Add (p1, p2)
      val top = Int.max (BigIntCrypto.bitLength u1, BigIntCrypto.bitLength u2)
      fun lp (t, acc) =
        if t < 0 then acc
        else
          let
            val accD = ed25519Double acc
            val b1 = IntInf.andb (IntInf.~>> (u1, Word.fromInt t), i1) <> i0
            val b2 = IntInf.andb (IntInf.~>> (u2, Word.fromInt t), i1) <> i0
            val acc' =
              case (b1, b2) of
                (true, true)   => ed25519Add (accD, p12)
              | (true, false)  => ed25519Add (accD, p1)
              | (false, true)  => ed25519Add (accD, p2)
              | (false, false) => accD
          in lp (t - 1, acc') end
    in lp (top - 1, ed25519Id) end

  fun ed25519Encode ((X, Y, Z, _) : ed25519_pt) : Word8Vector.vector =
    let
      val zInv = BigIntCrypto.modPow (Z, IntInf.- (p25519, i2), p25519)
      val x = IntInf.mod (IntInf.* (X, zInv), p25519)
      val y = IntInf.mod (IntInf.* (Y, zInv), p25519)
      val raw = BigIntCrypto.i2ospLE (y, 32)
      val signBit = if IntInf.andb (x, i1) <> i0 then 0wx80 else 0w0
    in Word8Vector.tabulate (32, fn i => if i = 31 then Word8.orb (Word8Vector.sub (raw, 31), signBit) else Word8Vector.sub (raw, i)) end

  val ed25519SqrtM1 : IntInf.int = BigIntCrypto.modPow (i2, IntInf.div (IntInf.- (p25519, i1), i4), p25519)

  (* Strict canonical RFC 8032 point decoder: rejects y >= p and non-canonical x = 0 with sign = 1! *)
  fun ed25519Decode (bv : Word8Vector.vector) : ed25519_pt option =
    if Word8Vector.length bv <> 32 then NONE
    else
      let
        fun m x = IntInf.mod (x, p25519)
        val signBit = if Word8.andb (Word8Vector.sub (bv, 31), 0wx80) <> 0w0 then 1 else 0
        val yBytes = Word8Vector.tabulate (32, fn i => if i = 31 then Word8.andb (Word8Vector.sub (bv, 31), 0wx7F) else Word8Vector.sub (bv, i))
        val y = BigIntCrypto.os2ipLE yBytes
      in
        if IntInf.>= (y, p25519) then NONE
        else
          let
            val y2 = m (IntInf.* (y, y))
            val u = m (IntInf.- (y2, i1))
            val v = m (IntInf.+ (IntInf.* (ed25519D, y2), i1))
            val v3 = m (IntInf.* (v, m (IntInf.* (v, v))))
            val v7 = m (IntInf.* (v, m (IntInf.* (v3, v3))))
            val x0 = m (IntInf.* (m (IntInf.* (u, v3)), BigIntCrypto.modPow (m (IntInf.* (u, v7)), IntInf.div (IntInf.- (p25519, IntInf.fromInt 5), i8), p25519)))
            val vx2 = m (IntInf.* (v, m (IntInf.* (x0, x0))))
            val xOpt =
              if vx2 = u then SOME x0
              else if vx2 = m (IntInf.~ u) then SOME (m (IntInf.* (x0, ed25519SqrtM1)))
              else NONE
          in
            case xOpt of
              NONE => NONE
            | SOME x1 =>
                if x1 = i0 andalso signBit = 1 then NONE
                else
                  let
                    val x = if (IntInf.toInt (IntInf.andb (x1, i1))) <> signBit then m (IntInf.- (p25519, x1)) else x1
                  in SOME (x, y, i1, m (IntInf.* (x, y))) end
          end
      end

  fun ed25519ExpandSeed (seed32 : Word8Vector.vector) : IntInf.int * Word8Vector.vector =
    if Word8Vector.length seed32 <> 32 then fail ("ED25519-SEED", "Ed25519 seed must be 32 bytes")
    else
      let
        val h = Sha512.digest seed32
        val aBytes = Word8Vector.tabulate (32, fn i =>
          let val b = Word8Vector.sub (h, i)
          in if i = 0 then Word8.andb (b, 0wxF8) else if i = 31 then Word8.orb (Word8.andb (b, 0wx3F), 0wx40) else b end)
        val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (h, 32, SOME 32))
      in (BigIntCrypto.os2ipLE aBytes, prefix) end

  fun ed25519PublicFromSeed seed32 =
    let val (a, _) = ed25519ExpandSeed seed32
    in ed25519Encode (ed25519MulSecret (a, ed25519BasePt)) end

  fun ed25519GenerateKey rng =
    let val seed = CryptoRandom.bytes rng 32
    in {seed = seed, publicKey = ed25519PublicFromSeed seed} end

  fun dom2 (phFlag : int, ctx : Word8Vector.vector) : Word8Vector.vector =
    let val cl = Word8Vector.length ctx
        val () = if cl > 255 then fail ("ED25519-CTX", "Ed25519 context exceeds 255 bytes") else ()
    in Word8Vector.concat [Byte.stringToBytes "SigEd25519 no Ed25519 collisions",
                           Word8Vector.fromList [Word8.fromInt phFlag, Word8.fromInt cl], ctx] end

  fun ed25519SignCore (domPrefix : Word8Vector.vector, seed32 : Word8Vector.vector, msg : Word8Vector.vector) : Word8Vector.vector =
    let
      val (a, prefix) = ed25519ExpandSeed seed32
      val pub = ed25519Encode (ed25519MulSecret (a, ed25519BasePt))
      val r = IntInf.mod (BigIntCrypto.os2ipLE (Sha512.digest (Word8Vector.concat [domPrefix, prefix, msg])), ed25519L)
      val rEnc = ed25519Encode (ed25519MulSecret (r, ed25519BasePt))
      val k = IntInf.mod (BigIntCrypto.os2ipLE (Sha512.digest (Word8Vector.concat [domPrefix, rEnc, pub, msg])), ed25519L)
      val s = IntInf.mod (IntInf.+ (r, IntInf.* (k, a)), ed25519L)
    in Word8Vector.concat [rEnc, BigIntCrypto.i2ospLE (s, 32)] end

  fun ed25519VerifyCore (domPrefix : Word8Vector.vector, pub32 : Word8Vector.vector, msg : Word8Vector.vector, sig64 : Word8Vector.vector) : bool =
    if Word8Vector.length pub32 <> 32 orelse Word8Vector.length sig64 <> 64 then false
    else
      let
        val rEnc = Word8VectorSlice.vector (Word8VectorSlice.slice (sig64, 0, SOME 32))
        val sBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (sig64, 32, SOME 32))
        val s = BigIntCrypto.os2ipLE sBytes
      in
        if IntInf.>= (s, ed25519L) then false
        else
          case (ed25519Decode pub32, ed25519Decode rEnc) of
            (SOME ptA, SOME ptR) =>
              if ed25519IsSmallOrder ptA orelse ed25519IsSmallOrder ptR then false
              else
                let
                  val k = IntInf.mod (BigIntCrypto.os2ipLE (Sha512.digest (Word8Vector.concat [domPrefix, rEnc, pub32, msg])), ed25519L)
                  val diff = ed25519MulShamir (s, ed25519BasePt, k, ed25519Neg ptA)
                in ed25519Eq (diff, ptR) end
          | _ => false
      end

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []
  fun ed25519Sign {seed32, message} = ed25519SignCore (emptyVec, seed32, message)
  fun ed25519Verify {publicKey32, message, signature64} = ed25519VerifyCore (emptyVec, publicKey32, message, signature64)

  fun ed25519CtxSign {seed32, context, prehash, message} =
    if not prehash andalso Word8Vector.length context = 0 then
      fail ("ED25519-CTX", "Ed25519ctx requires a non-empty context")
    else
      let val m = if prehash then Sha512.digest message else message
      in ed25519SignCore (dom2 (if prehash then 1 else 0, context), seed32, m) end

  fun ed25519CtxVerify {publicKey32, context, prehash, message, signature64} =
    let val cLen = Word8Vector.length context
    in
      if cLen > 255 orelse (not prehash andalso cLen = 0) then false
      else
        let val m = if prehash then Sha512.digest message else message
        in ed25519VerifyCore (dom2 (if prehash then 1 else 0, context), publicKey32, m, signature64) end
    end

  (* ---- RFC 8032 Ed448 (Edwards448 over Shake256) ---- *)

  val ed448L : IntInf.int = IntInf.- (IntInf.<< (i1, 0w446), hexInt "8335dc163bb124b65129c96fde933d8d723a70aadc873d6d54a7bb0d")
  val ed448D : IntInf.int = IntInf.mod (IntInf.~ (IntInf.fromInt 39081), p448)
  val ed448Bx : IntInf.int = hexInt "4f1970c66bed0ded221d15a622bf36da9e146570470f1767ea6de324a3d3a46412ae1af72ab66511433b80e18b00938e2626a82bc70cc05e"
  val ed448By : IntInf.int = hexInt "693f46716eb6bc248876203756c9c7624bea73736ca3984087789c1e05a0c2d73ad3ff1ce67c39c4fdbd132c4ed7c8ad9808795bf230fa14"

  type ed448_pt = IntInf.int * IntInf.int * IntInf.int (* projective X, Y, Z *)
  val ed448Id : ed448_pt = (i0, i1, i1)
  val ed448BasePt : ed448_pt = (ed448Bx, ed448By, i1)

  fun ed448Add ((x1, y1, z1) : ed448_pt, (x2, y2, z2) : ed448_pt) : ed448_pt =
    let
      fun m x = IntInf.mod (x, p448)
      val A = m (IntInf.* (z1, z2))
      val B = m (IntInf.* (A, A))
      val C = m (IntInf.* (x1, x2))
      val D = m (IntInf.* (y1, y2))
      val E = m (IntInf.* (ed448D, m (IntInf.* (C, D))))
      val F = m (IntInf.- (B, E))
      val G = m (IntInf.+ (B, E))
      val H = m (IntInf.* (IntInf.+ (x1, y1), IntInf.+ (x2, y2)))
      val x3 = m (IntInf.* (A, m (IntInf.* (F, IntInf.- (IntInf.- (H, C), D)))))
      val y3 = m (IntInf.* (A, m (IntInf.* (G, IntInf.- (D, C)))))
      val z3 = m (IntInf.* (F, G))
    in (x3, y3, z3) end

  fun ed448Double ((x1, y1, z1) : ed448_pt) : ed448_pt =
    let
      fun m x = IntInf.mod (x, p448)
      val xy = m (IntInf.+ (x1, y1))
      val B = m (IntInf.* (xy, xy))
      val C = m (IntInf.* (x1, x1))
      val D = m (IntInf.* (y1, y1))
      val E = m (IntInf.+ (C, D))
      val H = m (IntInf.* (z1, z1))
      val J = m (IntInf.- (E, IntInf.* (i2, H)))
    in (m (IntInf.* (IntInf.- (B, E), J)), m (IntInf.* (E, IntInf.- (C, D))), m (IntInf.* (E, J))) end

  fun ed448Neg ((x, y, z) : ed448_pt) : ed448_pt =
    (IntInf.mod (IntInf.~ x, p448), y, z)

  fun ed448IsId ((x, y, z) : ed448_pt) : bool =
    z <> i0 andalso IntInf.mod (x, p448) = i0 andalso IntInf.mod (IntInf.- (y, z), p448) = i0

  fun ed448IsSmallOrder (pt : ed448_pt) : bool =
    ed448IsId (ed448Double (ed448Double pt))

  fun ed448Eq ((x1, y1, z1) : ed448_pt, (x2, y2, z2) : ed448_pt) : bool =
    z1 <> i0 andalso z2 <> i0
    andalso IntInf.mod (IntInf.- (IntInf.* (x1, z2), IntInf.* (x2, z1)), p448) = i0
    andalso IntInf.mod (IntInf.- (IntInf.* (y1, z2), IntInf.* (y2, z1)), p448) = i0

  fun cswapEd448 (sw : int, (x0, y0, z0) : ed448_pt, (x1, y1, z1) : ed448_pt) : ed448_pt * ed448_pt =
    let
      val (x0', x1') = cswapInt (sw, (x0, x1))
      val (y0', y1') = cswapInt (sw, (y0, y1))
      val (z0', z1') = cswapInt (sw, (z0, z1))
    in ((x0', y0', z0'), (x1', y1', z1')) end

  (* Constant-time 448-bit complete Edwards Montgomery ladder for secret Ed448 scalars. *)
  fun ed448MulSecret (k : IntInf.int, pt : ed448_pt) : ed448_pt =
    let
      fun lp (t, r0, r1, swap) =
        if t < 0 then
          let val (r0f, _) = cswapEd448 (swap, r0, r1) in r0f end
        else
          let
            val kt = IntInf.toInt (IntInf.andb (IntInf.~>> (k, Word.fromInt t), i1))
            val sw = Word.toInt (Word.xorb (Word.fromInt swap, Word.fromInt kt))
            val (a0, a1) = cswapEd448 (sw, r0, r1)
          in lp (t - 1, ed448Double a0, ed448Add (a0, a1), kt) end
    in lp (447, ed448Id, pt, 0) end

  (* Simultaneous double-scalar multiplication (Shamir's trick) for public Ed448 verification. *)
  fun ed448MulShamir (u1 : IntInf.int, p1 : ed448_pt, u2 : IntInf.int, p2 : ed448_pt) : ed448_pt =
    let
      val p12 = ed448Add (p1, p2)
      val top = Int.max (BigIntCrypto.bitLength u1, BigIntCrypto.bitLength u2)
      fun lp (t, acc) =
        if t < 0 then acc
        else
          let
            val accD = ed448Double acc
            val b1 = IntInf.andb (IntInf.~>> (u1, Word.fromInt t), i1) <> i0
            val b2 = IntInf.andb (IntInf.~>> (u2, Word.fromInt t), i1) <> i0
            val acc' =
              case (b1, b2) of
                (true, true)   => ed448Add (accD, p12)
              | (true, false)  => ed448Add (accD, p1)
              | (false, true)  => ed448Add (accD, p2)
              | (false, false) => accD
          in lp (t - 1, acc') end
    in lp (top - 1, ed448Id) end

  fun ed448Encode ((X, Y, Z) : ed448_pt) : Word8Vector.vector =
    let
      val zInv = BigIntCrypto.modPow (Z, IntInf.- (p448, i2), p448)
      val x = IntInf.mod (IntInf.* (X, zInv), p448)
      val y = IntInf.mod (IntInf.* (Y, zInv), p448)
      val raw = BigIntCrypto.i2ospLE (y, 57)
      val signBit = if IntInf.andb (x, i1) <> i0 then 0wx80 else 0w0
    in Word8Vector.tabulate (57, fn i => if i = 56 then Word8.orb (Word8Vector.sub (raw, 56), signBit) else Word8Vector.sub (raw, i)) end

  fun ed448Decode (bv : Word8Vector.vector) : ed448_pt option =
    if Word8Vector.length bv <> 57 then NONE
    else
      let
        fun m x = IntInf.mod (x, p448)
        val b56 = Word8Vector.sub (bv, 56)
      in
        if Word8.andb (b56, 0wx7F) <> 0w0 then NONE
        else
          let
            val signBit = if Word8.andb (b56, 0wx80) <> 0w0 then 1 else 0
            val y = BigIntCrypto.os2ipLE (Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 0, SOME 56)))
          in
            if IntInf.>= (y, p448) then NONE
            else
              let
                val y2 = m (IntInf.* (y, y))
                val num = m (IntInf.- (y2, i1))
                val den = m (IntInf.- (IntInf.* (ed448D, y2), i1))
              in
                case BigIntCrypto.modInv (den, p448) of
                  NONE => NONE
                | SOME denInv =>
                    (case BigIntCrypto.modSqrt (m (IntInf.* (num, denInv)), p448) of
                       NONE => NONE
                     | SOME x0 =>
                         if x0 = i0 andalso signBit = 1 then NONE
                         else
                           let val x = if IntInf.toInt (IntInf.andb (x0, i1)) <> signBit then m (IntInf.- (p448, x0)) else x0
                           in SOME (x, y, i1) end)
              end
          end
      end

  fun ed448ExpandSeed (seed57 : Word8Vector.vector) : IntInf.int * Word8Vector.vector =
    if Word8Vector.length seed57 <> 57 then fail ("ED448-SEED", "Ed448 seed must be 57 bytes")
    else
      let
        val h = Shake256.hashBytes (seed57, 114)
        val aBytes = Word8Vector.tabulate (57, fn i =>
          let val b = Word8Vector.sub (h, i)
          in
            if i = 0 then Word8.andb (b, 0wxFC)
            else if i = 55 then Word8.orb (b, 0wx80)
            else if i = 56 then 0w0
            else b
          end)
        val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (h, 57, SOME 57))
      in (BigIntCrypto.os2ipLE aBytes, prefix) end

  fun dom4 (phFlag : int, ctx : Word8Vector.vector) : Word8Vector.vector =
    let val cl = Word8Vector.length ctx
        val () = if cl > 255 then fail ("ED448-CTX", "Ed448 context exceeds 255 bytes") else ()
    in Word8Vector.concat [Byte.stringToBytes "SigEd448", Word8Vector.fromList [Word8.fromInt phFlag, Word8.fromInt cl], ctx] end

  fun ed448PublicFromSeed seed57 =
    let val (a, _) = ed448ExpandSeed seed57
    in ed448Encode (ed448MulSecret (a, ed448BasePt)) end

  fun ed448GenerateKey rng =
    let val seed = CryptoRandom.bytes rng 57
    in {seed = seed, publicKey = ed448PublicFromSeed seed} end

  fun ed448Sign {seed57, context, message} =
    let
      val (a, prefix) = ed448ExpandSeed seed57
      val pub = ed448Encode (ed448MulSecret (a, ed448BasePt))
      val d4 = dom4 (0, context)
      val r = IntInf.mod (BigIntCrypto.os2ipLE (Shake256.hashBytes (Word8Vector.concat [d4, prefix, message], 114)), ed448L)
      val rEnc = ed448Encode (ed448MulSecret (r, ed448BasePt))
      val k = IntInf.mod (BigIntCrypto.os2ipLE (Shake256.hashBytes (Word8Vector.concat [d4, rEnc, pub, message], 114)), ed448L)
      val s = IntInf.mod (IntInf.+ (r, IntInf.* (k, a)), ed448L)
    in Word8Vector.concat [rEnc, BigIntCrypto.i2ospLE (s, 57)] end

  fun ed448Verify {publicKey57, context, message, signature114} =
    if Word8Vector.length publicKey57 <> 57 orelse Word8Vector.length signature114 <> 114 orelse Word8Vector.length context > 255 then false
    else
      let
        val rEnc = Word8VectorSlice.vector (Word8VectorSlice.slice (signature114, 0, SOME 57))
        val sBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (signature114, 57, SOME 57))
        val s = BigIntCrypto.os2ipLE sBytes
      in
        if IntInf.>= (s, ed448L) then false
        else
          case (ed448Decode publicKey57, ed448Decode rEnc) of
            (SOME ptA, SOME ptR) =>
              if ed448IsSmallOrder ptA orelse ed448IsSmallOrder ptR then false
              else
                let
                  val d4 = dom4 (0, context)
                  val k = IntInf.mod (BigIntCrypto.os2ipLE (Shake256.hashBytes (Word8Vector.concat [d4, rEnc, publicKey57, message], 114)), ed448L)
                  val diff = ed448MulShamir (s, ed448BasePt, k, ed448Neg ptA)
                in ed448Eq (diff, ptR) end
          | _ => false
      end

  (* ---- RFC 7919 FFDHE 2048 / 3072 / 4096 (exact Appendix A.1/A.2/A.3 safe primes) ---- *)

  val ffdheCache : (IntInf.int * IntInf.int * IntInf.int) option ref = ref NONE

  fun getFfdhePrimes () : IntInf.int * IntInf.int * IntInf.int =
    case !ffdheCache of
      SOME t => t
    | NONE =>
        let
          val r2048 = hexInt (
            "FFFFFFFFFFFFFFFFADF85458A2BB4A9AAFDC5620273D3CF1D8B9C583CE2D3695" ^
            "A9E13641146433FBCC939DCE249B3EF97D2FE363630C75D8F681B202AEC4617A" ^
            "D3DF1ED5D5FD65612433F51F5F066ED0856365553DED1AF3B557135E7F57C935" ^
            "984F0C70E0E68B77E2A689DAF3EFE8721DF158A136ADE73530ACCA4F483A797A" ^
            "BC0AB182B324FB61D108A94BB2C8E3FBB96ADAB760D7F4681D4F42A3DE394DF4" ^
            "AE56EDE76372BB190B07A7C8EE0A6D709E02FCE1CDF7E2ECC03404CD28342F61" ^
            "9172FE9CE98583FF8E4F1232EEF28183C3FE3B1B4C6FAD733BB5FCBC2EC22005" ^
            "C58EF1837D1683B2C6F34A26C1B2EFFA886B423861285C97FFFFFFFFFFFFFFFF")
          val r3072 = hexInt (
            "FFFFFFFFFFFFFFFFADF85458A2BB4A9AAFDC5620273D3CF1D8B9C583CE2D3695" ^
            "A9E13641146433FBCC939DCE249B3EF97D2FE363630C75D8F681B202AEC4617A" ^
            "D3DF1ED5D5FD65612433F51F5F066ED0856365553DED1AF3B557135E7F57C935" ^
            "984F0C70E0E68B77E2A689DAF3EFE8721DF158A136ADE73530ACCA4F483A797A" ^
            "BC0AB182B324FB61D108A94BB2C8E3FBB96ADAB760D7F4681D4F42A3DE394DF4" ^
            "AE56EDE76372BB190B07A7C8EE0A6D709E02FCE1CDF7E2ECC03404CD28342F61" ^
            "9172FE9CE98583FF8E4F1232EEF28183C3FE3B1B4C6FAD733BB5FCBC2EC22005" ^
            "C58EF1837D1683B2C6F34A26C1B2EFFA886B4238611FCFDCDE355B3B6519035B" ^
            "BC34F4DEF99C023861B46FC9D6E6C9077AD91D2691F7F7EE598CB0FAC186D91C" ^
            "AEFE130985139270B4130C93BC437944F4FD4452E2D74DD364F2E21E71F54BFF" ^
            "5CAE82AB9C9DF69EE86D2BC522363A0DABC521979B0DEADA1DBF9A42D5C4484E" ^
            "0ABCD06BFA53DDEF3C1B20EE3FD59D7C25E41D2B66C62E37FFFFFFFFFFFFFFFF")
          val r4096 = hexInt (
            "FFFFFFFFFFFFFFFFADF85458A2BB4A9AAFDC5620273D3CF1D8B9C583CE2D3695" ^
            "A9E13641146433FBCC939DCE249B3EF97D2FE363630C75D8F681B202AEC4617A" ^
            "D3DF1ED5D5FD65612433F51F5F066ED0856365553DED1AF3B557135E7F57C935" ^
            "984F0C70E0E68B77E2A689DAF3EFE8721DF158A136ADE73530ACCA4F483A797A" ^
            "BC0AB182B324FB61D108A94BB2C8E3FBB96ADAB760D7F4681D4F42A3DE394DF4" ^
            "AE56EDE76372BB190B07A7C8EE0A6D709E02FCE1CDF7E2ECC03404CD28342F61" ^
            "9172FE9CE98583FF8E4F1232EEF28183C3FE3B1B4C6FAD733BB5FCBC2EC22005" ^
            "C58EF1837D1683B2C6F34A26C1B2EFFA886B4238611FCFDCDE355B3B6519035B" ^
            "BC34F4DEF99C023861B46FC9D6E6C9077AD91D2691F7F7EE598CB0FAC186D91C" ^
            "AEFE130985139270B4130C93BC437944F4FD4452E2D74DD364F2E21E71F54BFF" ^
            "5CAE82AB9C9DF69EE86D2BC522363A0DABC521979B0DEADA1DBF9A42D5C4484E" ^
            "0ABCD06BFA53DDEF3C1B20EE3FD59D7C25E41D2B669E1EF16E6F52C3164DF4FB" ^
            "7930E9E4E58857B6AC7D5F42D69F6D187763CF1D5503400487F55BA57E31CC7A" ^
            "7135C886EFB4318AED6A1E012D9E6832A907600A918130C46DC778F971AD0038" ^
            "092999A333CB8B7A1A1DB93D7140003C2A4ECEA9F98D0ACC0A8291CDCEC97DCF" ^
            "8EC9B55A7F88A46B4DB5A851F44182E1C68A007E5E655F6AFFFFFFFFFFFFFFFF")
          val t = (r2048, r3072, r4096)
          val () = ffdheCache := SOME t
        in t end

  fun ffdhePrime g =
    let val (p2, p3, p4) = getFfdhePrimes ()
    in case g of Ffdhe2048 => p2 | Ffdhe3072 => p3 | Ffdhe4096 => p4 end

  fun ffdheByteLen Ffdhe2048 = 256 | ffdheByteLen Ffdhe3072 = 384 | ffdheByteLen Ffdhe4096 = 512

  fun ffdheGenerateKey rng g =
    let
      val p = ffdhePrime g
      val privBits = case g of Ffdhe2048 => 225 | Ffdhe3072 => 275 | Ffdhe4096 => 325
      val priv = CryptoRandom.intInfRange rng (i2, IntInf.- (IntInf.<< (i1, Word.fromInt privBits), i1))
      val pub = BigIntCrypto.modPow (i2, priv, p)
    in {privateKey = priv, publicKeyBytes = BigIntCrypto.i2osp (pub, ffdheByteLen g)} end

  fun ffdheAgree g {privateKey, peerPublicBytes} =
    let
      val p = ffdhePrime g
      val bl = ffdheByteLen g
    in
      if Word8Vector.length peerPublicBytes <> bl
         orelse IntInf.< (privateKey, i1) orelse IntInf.>= (privateKey, IntInf.- (p, i1))
      then NONE
      else
        let val y = BigIntCrypto.os2ip peerPublicBytes
        in
          if IntInf.< (y, i2) orelse IntInf.> (y, IntInf.- (p, i2)) then NONE
          else
            let val ss = BigIntCrypto.modPow (y, privateKey, p)
            in if IntInf.<= (ss, i1) then NONE else SOME (BigIntCrypto.i2osp (ss, bl)) end
        end
    end
end
