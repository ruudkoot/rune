(* Rsa: Full RFC 8017 (PKCS#1 v2.2) RSA keygen, CRT + blinding, PKCS#1 v1.5,
   RSASSA-PSS (MGF1), RSAES-OAEP, and RSAES-PKCS1-v1_5 (docs/plans/lib/pki.md, M3).

   Implements: RSA *)
structure Rsa :> RSA =
struct
  exception RsaError of {code : string, message : string}
  fun fail (c, m) = raise RsaError {code = c, message = m}

  datatype hash_alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512

  type public_key = {n : IntInf.int, e : IntInf.int}
  type private_key = {
    n : IntInf.int, e : IntInf.int, d : IntInf.int,
    p : IntInf.int option, q : IntInf.int option,
    dP : IntInf.int option, dQ : IntInf.int option, qInv : IntInf.int option
  }

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val i3 = IntInf.fromInt 3

  fun publicOf ({n, e, ...} : private_key) : public_key = {n = n, e = e}
  fun keyBits ({n, ...} : public_key) : int = BigIntCrypto.bitLength n

  fun validatePublicKey {minBits, maxBits} ({n, e} : public_key) : bool =
    let val bits = BigIntCrypto.bitLength n
    in
      bits >= minBits andalso bits <= maxBits
      andalso IntInf.andb (n, i1) = i1
      andalso IntInf.>= (e, i3) andalso IntInf.andb (e, i1) = i1
      andalso IntInf.< (e, n)
    end

  fun validatePrivateKey ({n, e, d, p, q, dP, dQ, qInv} : private_key) : bool =
    validatePublicKey {minBits = 512, maxBits = 16384} {n = n, e = e}
    andalso IntInf.> (d, i1) andalso IntInf.< (d, n)
    andalso (case (p, q, dP, dQ, qInv) of
               (SOME pv, SOME qv, SOME dpv, SOME dqv, SOME qiv) =>
                 IntInf.* (pv, qv) = n
                 andalso IntInf.mod (IntInf.* (e, dpv), IntInf.- (pv, i1)) = i1
                 andalso IntInf.mod (IntInf.* (e, dqv), IntInf.- (qv, i1)) = i1
                 andalso IntInf.mod (IntInf.* (qv, qiv), pv) = i1
             | (NONE, NONE, NONE, NONE, NONE) => true
             | _ => false)

  fun fromCrt {n, e, d, p, q} : private_key =
    let
      val dP = IntInf.mod (d, IntInf.- (p, i1))
      val dQ = IntInf.mod (d, IntInf.- (q, i1))
      val qInv = case BigIntCrypto.modInv (q, p) of SOME x => x | NONE => fail ("RSA-CRT", "q not invertible mod p")
    in
      {n = n, e = e, d = d, p = SOME p, q = SOME q, dP = SOME dP, dQ = SOME dQ, qInv = SOME qInv}
    end

  fun generateKey (rng : CryptoRandom.source) {bits : int, e : IntInf.int} : private_key =
    let
      val () = if bits < 512 orelse bits > 16384 then fail ("RSA-BITS", "RSA key bits must be 512..16384") else ()
      val () = if IntInf.< (e, i3) orelse IntInf.andb (e, i1) = i0 then fail ("RSA-E", "RSA exponent must be odd >= 3") else ()
      val pBits = (bits + 1) div 2
      val qBits = bits - pBits
      fun gen () =
        let
          val p = BigIntCrypto.generatePrime rng pBits
          val q = BigIntCrypto.generatePrime rng qBits
        in
          if p = q then gen ()
          else
            let
              val n = IntInf.* (p, q)
              val phi = IntInf.* (IntInf.- (p, i1), IntInf.- (q, i1))
            in
              if BigIntCrypto.bitLength n <> bits then gen ()
              else
                case BigIntCrypto.modInv (e, phi) of
                  NONE => gen ()
                | SOME d => fromCrt {n = n, e = e, d = d, p = p, q = q}
            end
        end
    in gen () end

  fun hashBytes (h : hash_alg, data : Word8Vector.vector) : Word8Vector.vector =
    case h of
      Sha1   => Sha1.digestBytes data
    | Sha224 => Sha224.digestBytes data
    | Sha256 => Sha256.digestBytes data
    | Sha384 => Sha384.digestBytes data
    | Sha512 => Sha512.digestBytes data

  fun hashLen Sha1 = 20 | hashLen Sha224 = 28 | hashLen Sha256 = 32 | hashLen Sha384 = 48 | hashLen Sha512 = 64

  (* CRT-accelerated private-key exponentiation with random blinding r^e * c mod n *)
  fun rsaPrivateOp (rng : CryptoRandom.source, priv : private_key, c : IntInf.int) : IntInf.int =
    let
      val n = #n priv
      val e = #e priv
      val () = if IntInf.< (c, i0) orelse IntInf.>= (c, n) then fail ("RSA-RANGE", "RSA representative out of range") else ()
      fun pickBlind () =
        let val r = CryptoRandom.intInfRange rng (i2, IntInf.- (n, i1))
        in case BigIntCrypto.modInv (r, n) of SOME rInv => (r, rInv) | NONE => pickBlind () end
      val (r, rInv) = pickBlind ()
      val re = BigIntCrypto.modPow (r, e, n)
      val cBlinded = IntInf.mod (IntInf.* (c, re), n)
      val mBlinded =
        case (#p priv, #q priv, #dP priv, #dQ priv, #qInv priv) of
          (SOME p, SOME q, SOME dP, SOME dQ, SOME qInv) =>
            let
              val m1 = BigIntCrypto.modPow (IntInf.mod (cBlinded, p), dP, p)
              val m2 = BigIntCrypto.modPow (IntInf.mod (cBlinded, q), dQ, q)
              val diff = IntInf.mod (IntInf.- (m1, m2), p)
              val h = IntInf.mod (IntInf.* (qInv, diff), p)
            in IntInf.+ (m2, IntInf.* (h, q)) end
        | _ => BigIntCrypto.modPow (cBlinded, #d priv, n)
    in IntInf.mod (IntInf.* (mBlinded, rInv), n) end

  (* ---- MGF1 (RFC 8017 Appendix B.2.1) ---- *)

  fun mgf1 (h : hash_alg, seed : Word8Vector.vector, maskLen : int) : Word8Vector.vector =
    let
      val hLen = hashLen h
      val count = (maskLen + hLen - 1) div hLen
      val buf = ByteBuf.new (count * hLen)
      fun lp c =
        if c >= count then
          let val full = ByteBuf.toVector buf
          in Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME maskLen)) end
        else
          let
            val w = Word32.fromInt c
            val ctr = Word8Vector.fromList [
              Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
              Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
              Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
              Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))
            ]
          in ByteBuf.pushBytes (buf, hashBytes (h, Word8Vector.concat [seed, ctr])); lp (c + 1) end
    in lp 0 end

  fun xorBytes (a : Word8Vector.vector, b : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.tabulate (Word8Vector.length a, fn i => Word8.xorb (Word8Vector.sub (a, i), Word8Vector.sub (b, i)))

  (* ---- RSASSA-PKCS1-v1_5 ---- *)

  fun digestInfoPrefix (h : hash_alg) : Word8Vector.vector =
    let
      val hexStr =
        case h of
          Sha1   => "3021300906052b0e03021a05000414"
        | Sha224 => "302d300d06096086480165030402040500041c"
        | Sha256 => "3031300d060960864801650304020105000420"
        | Sha384 => "3041300d060960864801650304020205000430"
        | Sha512 => "3051300d060960864801650304020305000440"
    in Byte.stringToBytes (Option.valOf (Hex.toBytes hexStr)) end

  fun emsaPkcs1v15 (h : hash_alg, msg : Word8Vector.vector, kLen : int) : Word8Vector.vector =
    let
      val t = Word8Vector.concat [digestInfoPrefix h, hashBytes (h, msg)]
      val tLen = Word8Vector.length t
      val psLen = kLen - tLen - 3
      val () = if psLen < 8 then fail ("RSA-KEY-SHORT", "RSA modulus too short for PKCS#1 v1.5 encoding") else ()
    in
      Word8Vector.concat [
        Word8Vector.fromList [0wx00, 0wx01],
        Word8Vector.tabulate (psLen, fn _ => 0wxFF),
        Word8Vector.fromList [0wx00],
        t
      ]
    end

  fun signPkcs1v15 rng {key, hash, message} =
    let
      val kLen = BigIntCrypto.byteLength (#n key)
      val em = emsaPkcs1v15 (hash, message, kLen)
      val s = rsaPrivateOp (rng, key, BigIntCrypto.os2ip em)
    in BigIntCrypto.i2osp (s, kLen) end

  fun verifyPkcs1v15 {key, hash, message, sigBytes} =
    let
      val kLen = BigIntCrypto.byteLength (#n key)
    in
      if kLen < 64 orelse Word8Vector.length sigBytes <> kLen then false
      else
        let
          val s = BigIntCrypto.os2ip sigBytes
        in
          if IntInf.>= (s, #n key) then false
          else
            let
              val m = BigIntCrypto.modPow (s, #e key, #n key)
              val emGot = BigIntCrypto.i2osp (m, kLen)
              val emExp = emsaPkcs1v15 (hash, message, kLen)
            in ConstantTime.equalBytes (emGot, emExp) end
            handle _ => false
        end
    end

  (* ---- RSASSA-PSS (RFC 8017 section 8.1 & 9.1) ---- *)

  fun emsaPssEncode (rng : CryptoRandom.source, h : hash_alg, mgfH : hash_alg, sLen : int,
                     msg : Word8Vector.vector, emBits : int) : Word8Vector.vector =
    let
      val hLen = hashLen h
      val emLen = (emBits + 7) div 8
      val () = if sLen < 0 orelse emLen < hLen + sLen + 2 then fail ("RSA-PSS-LEN", "encoding error: modulus too short for PSS salt") else ()
      val mHash = hashBytes (h, msg)
      val salt = CryptoRandom.bytes rng sLen
      val mPrime = Word8Vector.concat [Word8Vector.tabulate (8, fn _ => 0w0), mHash, salt]
      val H = hashBytes (mgfH_or_h (h, mgfH), mPrime)
      val psLen = emLen - sLen - hLen - 2
      val db = Word8Vector.concat [Word8Vector.tabulate (psLen, fn _ => 0w0), Word8Vector.fromList [0w1], salt]
      val dbMask = mgf1 (mgfH, H, emLen - hLen - 1)
      val maskedDbRaw = xorBytes (db, dbMask)
      val topZeroBits = 8 * emLen - emBits
      val topMask = Word8.>> (0wxFF, Word.fromInt topZeroBits)
      val maskedDb = Word8Vector.tabulate (Word8Vector.length maskedDbRaw, fn i =>
        if i = 0 then Word8.andb (Word8Vector.sub (maskedDbRaw, 0), topMask) else Word8Vector.sub (maskedDbRaw, i))
    in
      Word8Vector.concat [maskedDb, H, Word8Vector.fromList [0wxBC]]
    end
  and mgfH_or_h (h, _) = h

  fun emsaPssVerify (h : hash_alg, mgfH : hash_alg, sLenOpt : int option,
                     msg : Word8Vector.vector, em : Word8Vector.vector, emBits : int) : bool =
    let
      val hLen = hashLen h
      val emLen = (emBits + 7) div 8
      val minSLen = Option.getOpt (sLenOpt, 0)
    in
      if Word8Vector.length em <> emLen orelse emLen < hLen + minSLen + 2 then false
      else if Word8Vector.sub (em, emLen - 1) <> 0wxBC then false
      else
        let
          val topZeroBits = 8 * emLen - emBits
          val topMask = Word8.notb (Word8.>> (0wxFF, Word.fromInt topZeroBits))
        in
          if topZeroBits > 0 andalso Word8.andb (Word8Vector.sub (em, 0), topMask) <> 0w0 then false
          else
            let
              val dbLen = emLen - hLen - 1
              val maskedDb = Word8VectorSlice.vector (Word8VectorSlice.slice (em, 0, SOME dbLen))
              val H = Word8VectorSlice.vector (Word8VectorSlice.slice (em, dbLen, SOME hLen))
              val dbMask = mgf1 (mgfH, H, dbLen)
              val dbRaw = xorBytes (maskedDb, dbMask)
              val clearMask = Word8.>> (0wxFF, Word.fromInt topZeroBits)
              val db = Word8Vector.tabulate (dbLen, fn i =>
                if i = 0 then Word8.andb (Word8Vector.sub (dbRaw, 0), clearMask) else Word8Vector.sub (dbRaw, i))
              (* Scan leading 0x00 bytes until 0x01 *)
              fun findOne i =
                if i >= dbLen then NONE
                else
                  let val b = Word8Vector.sub (db, i)
                  in if b = 0w0 then findOne (i + 1) else if b = 0w1 then SOME i else NONE end
            in
              case findOne 0 of
                NONE => false
              | SOME sepIdx =>
                  let
                    val sLen = dbLen - sepIdx - 1
                    val saltOk = case sLenOpt of NONE => true | SOME req => sLen = req
                  in
                    if not saltOk then false
                    else
                      let
                        val salt = Word8VectorSlice.vector (Word8VectorSlice.slice (db, sepIdx + 1, SOME sLen))
                        val mHash = hashBytes (h, msg)
                        val mPrime = Word8Vector.concat [Word8Vector.tabulate (8, fn _ => 0w0), mHash, salt]
                        val hPrime = hashBytes (h, mPrime)
                      in ConstantTime.equalBytes (H, hPrime) end
                  end
            end
        end
    end

  fun signPss rng {key, hash, mgfHash, saltLen, message} =
    let
      val modBits = BigIntCrypto.bitLength (#n key)
      val kLen = (modBits + 7) div 8
      val em = emsaPssEncode (rng, hash, mgfHash, saltLen, message, modBits - 1)
      val s = rsaPrivateOp (rng, key, BigIntCrypto.os2ip em)
    in BigIntCrypto.i2osp (s, kLen) end

  fun verifyPss {key, hash, mgfHash, saltLen, message, sigBytes} =
    let
      val modBits = BigIntCrypto.bitLength (#n key)
      val kLen = (modBits + 7) div 8
    in
      if modBits < 512 orelse Word8Vector.length sigBytes <> kLen then false
      else
        let val s = BigIntCrypto.os2ip sigBytes
        in
          if IntInf.>= (s, #n key) then false
          else
            let
              val m = BigIntCrypto.modPow (s, #e key, #n key)
              val emLen = (modBits - 1 + 7) div 8
              val em = BigIntCrypto.i2osp (m, emLen)
            in emsaPssVerify (hash, mgfHash, saltLen, message, em, modBits - 1) end
            handle _ => false
        end
    end

  (* ---- RSAES-OAEP (RFC 8017 section 7.1) ---- *)

  fun encryptOaep rng {key, hash, mgfHash, label, plaintext} =
    let
      val kLen = BigIntCrypto.byteLength (#n key)
      val hLen = hashLen hash
      val mLen = Word8Vector.length plaintext
      val () = if mLen > kLen - 2 * hLen - 2 then fail ("RSA-OAEP-LEN", "plaintext too long for RSAES-OAEP") else ()
      val lHash = hashBytes (hash, label)
      val ps = Word8Vector.tabulate (kLen - mLen - 2 * hLen - 2, fn _ => 0w0)
      val db = Word8Vector.concat [lHash, ps, Word8Vector.fromList [0w1], plaintext]
      val seed = CryptoRandom.bytes rng hLen
      val dbMask = mgf1 (mgfHash, seed, kLen - hLen - 1)
      val maskedDb = xorBytes (db, dbMask)
      val seedMask = mgf1 (mgfHash, maskedDb, hLen)
      val maskedSeed = xorBytes (seed, seedMask)
      val em = Word8Vector.concat [Word8Vector.fromList [0w0], maskedSeed, maskedDb]
      val c = BigIntCrypto.modPow (BigIntCrypto.os2ip em, #e key, #n key)
    in BigIntCrypto.i2osp (c, kLen) end

  fun decryptOaep rng {key, hash, mgfHash, label, ciphertext} =
    let
      val kLen = BigIntCrypto.byteLength (#n key)
      val hLen = hashLen hash
    in
      if Word8Vector.length ciphertext <> kLen orelse kLen < 2 * hLen + 2 then NONE
      else
        let
          val c = BigIntCrypto.os2ip ciphertext
        in
          if IntInf.>= (c, #n key) then NONE
          else
            let
              val m = rsaPrivateOp (rng, key, c)
              val em = BigIntCrypto.i2osp (m, kLen)
              val y = Word8Vector.sub (em, 0)
              val maskedSeed = Word8VectorSlice.vector (Word8VectorSlice.slice (em, 1, SOME hLen))
              val maskedDb = Word8VectorSlice.vector (Word8VectorSlice.slice (em, 1 + hLen, SOME (kLen - hLen - 1)))
              val seedMask = mgf1 (mgfHash, maskedDb, hLen)
              val seed = xorBytes (maskedSeed, seedMask)
              val dbMask = mgf1 (mgfHash, seed, kLen - hLen - 1)
              val db = xorBytes (maskedDb, dbMask)
              val lHashExp = hashBytes (hash, label)
              val lHashGot = Word8VectorSlice.vector (Word8VectorSlice.slice (db, 0, SOME hLen))
              val hashOk = ConstantTime.equalBytes (lHashExp, lHashGot)
              val dbLen = Word8Vector.length db
              (* Constant-time scan over db[hLen..dbLen-1] for first non-zero byte (must be 0x01) *)
              fun scan (i, seenOne : Word32.word, badBefore : Word32.word, sepPos : Word32.word) =
                if i = dbLen then (seenOne, badBefore, sepPos)
                else
                  let
                    val b = Word8Vector.sub (db, i)
                    val isZ = Word32.fromInt (Word8.toInt (ConstantTime.isZeroByte b))
                    val is1 = Word32.fromInt (Word8.toInt (ConstantTime.isZeroByte (Word8.xorb (b, 0w1))))
                    val notSeen = Word32.xorb (seenOne, 0w1)
                    val hit1 = Word32.andb (notSeen, is1)
                    val badHere = Word32.andb (notSeen, Word32.andb (Word32.xorb (isZ, 0w1), Word32.xorb (is1, 0w1)))
                    val sepPos' = ConstantTime.selectWord32 (hit1, Word32.fromInt i, sepPos)
                  in scan (i + 1, Word32.orb (seenOne, hit1), Word32.orb (badBefore, badHere), sepPos') end
              val (seenOne, badBefore, sepPos) = scan (hLen, 0w0, 0w0, 0w0)
              val yOk = ConstantTime.isZeroByte y = 0w1
            in
              if yOk andalso hashOk andalso seenOne = 0w1 andalso badBefore = 0w0 then
                let val start = Word32.toInt sepPos + 1
                in SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (db, start, SOME (dbLen - start)))) end
              else NONE
            end
            handle _ => NONE
        end
    end

  (* ---- RSAES-PKCS1-v1_5 (RFC 8017 section 7.2) ---- *)

  fun encryptPkcs1v15 rng {key, plaintext} =
    let
      val kLen = BigIntCrypto.byteLength (#n key)
      val mLen = Word8Vector.length plaintext
      val psLen = kLen - mLen - 3
      val () = if psLen < 8 then fail ("RSA-PKCS1-LEN", "plaintext too long for RSAES-PKCS1-v1_5") else ()
      fun nonZeroByte () =
        let val b = Word8Vector.sub (CryptoRandom.bytes rng 1, 0)
        in if b = 0w0 then nonZeroByte () else b end
      val ps = Word8Vector.tabulate (psLen, fn _ => nonZeroByte ())
      val em = Word8Vector.concat [Word8Vector.fromList [0wx00, 0wx02], ps, Word8Vector.fromList [0wx00], plaintext]
      val c = BigIntCrypto.modPow (BigIntCrypto.os2ip em, #e key, #n key)
    in BigIntCrypto.i2osp (c, kLen) end

  fun decryptPkcs1v15 rng {key, ciphertext} =
    let val kLen = BigIntCrypto.byteLength (#n key)
    in
      if Word8Vector.length ciphertext <> kLen orelse kLen < 11 then NONE
      else
        let val c = BigIntCrypto.os2ip ciphertext
        in
          if IntInf.>= (c, #n key) then NONE
          else
            let
              val m = rsaPrivateOp (rng, key, c)
              val em = BigIntCrypto.i2osp (m, kLen)
              val ok0 = ConstantTime.isZeroByte (Word8Vector.sub (em, 0))
              val ok1 = ConstantTime.isZeroByte (Word8.xorb (Word8Vector.sub (em, 1), 0w2))
              fun scan (i, seenZero : Word32.word, sepPos : Word32.word) =
                if i = kLen then (seenZero, sepPos)
                else
                  let
                    val isZ = Word32.fromInt (Word8.toInt (ConstantTime.isZeroByte (Word8Vector.sub (em, i))))
                    val firstZ = Word32.andb (Word32.xorb (seenZero, 0w1), isZ)
                    val sepPos' = ConstantTime.selectWord32 (firstZ, Word32.fromInt i, sepPos)
                  in scan (i + 1, Word32.orb (seenZero, firstZ), sepPos') end
              val (seenZero, sepPos) = scan (2, 0w0, 0w0)
              val padGe8 = ConstantTime.lessThanU32 (0w9, sepPos) (* sepPos >= 10 => at least 8 PS bytes *)
            in
              if ok0 = 0w1 andalso ok1 = 0w1 andalso seenZero = 0w1 andalso padGe8 = 0w1 then
                let val start = Word32.toInt sepPos + 1
                in SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (em, start, SOME (kLen - start)))) end
              else NONE
            end
            handle _ => NONE
        end
    end
end
