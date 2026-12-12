(* ZIP entry encryption and decryption: Traditional PKWARE ZipCrypto
   (APPNOTE section 6.1) and WinZip AE-1 / AE-2 (FIPS 197 AES-128/192/256
   little-endian 1-based CTR + PBKDF2-HMAC-SHA1 via lib/digest's HmacFn +
   constant-time HMAC-SHA1-80 via ConstantTime.equal).

   Implements: ZIP_CRYPTO *)
structure ZipCrypto :> ZIP_CRYPTO =
struct
  exception CryptoError of {code : string, message : string}

  fun fail (code, msg) = raise CryptoError {code = code, message = msg}

  (* ---- Private Internal SHA-1 (FIPS 180-4) ---- *)

  structure Sha1 =
  struct
    val name = "SHA-1"
    val size = 20
    val blockSize = 64

    fun rotl32 (w : Word32.word, n : word) : Word32.word =
      Word32.orb (Word32.<< (w, n), Word32.>> (w, Word.- (0w32, n)))

    type state = Word32.word * Word32.word * Word32.word * Word32.word * Word32.word

    val initState : state = (0wx67452301, 0wxEFCDAB89, 0wx98BADCFE, 0wx10325476, 0wxC3D2E1F0)

    fun compressBlock ((h0, h1, h2, h3, h4) : state, blk : Word8Vector.vector, off : int) : state =
      let
        val w = Array.array (80, 0w0 : Word32.word)
        fun load i =
          if i >= 16 then ()
          else (Array.update (w, i, Binary.getU32BE (blk, off + i * 4)); load (i + 1))
        val () = load 0
        fun expand i =
          if i >= 80 then ()
          else
            let
              val x = Word32.xorb (Array.sub (w, i - 3),
                      Word32.xorb (Array.sub (w, i - 8),
                      Word32.xorb (Array.sub (w, i - 14), Array.sub (w, i - 16))))
            in
              Array.update (w, i, rotl32 (x, 0w1));
              expand (i + 1)
            end
        val () = expand 16

        fun rounds (i, a, b, c, d, e) =
          if i >= 80 then
            (Word32.+ (h0, a), Word32.+ (h1, b), Word32.+ (h2, c), Word32.+ (h3, d), Word32.+ (h4, e))
          else
            let
              val (f, k) =
                if i < 20 then
                  (Word32.orb (Word32.andb (b, c), Word32.andb (Word32.notb b, d)), 0wx5A827999)
                else if i < 40 then
                  (Word32.xorb (b, Word32.xorb (c, d)), 0wx6ED9EBA1)
                else if i < 60 then
                  (Word32.orb (Word32.andb (b, c),
                   Word32.orb (Word32.andb (b, d), Word32.andb (c, d))), 0wx8F1BBCDC)
                else
                  (Word32.xorb (b, Word32.xorb (c, d)), 0wxCA62C1D6)
              val temp =
                Word32.+ (Word32.+ (rotl32 (a, 0w5), f),
                Word32.+ (Word32.+ (e, k), Array.sub (w, i)))
            in
              rounds (i + 1, temp, a, rotl32 (b, 0w30), c, d)
            end
      in
        rounds (0, h0, h1, h2, h3, h4)
      end

    type context = {
      state : state,
      totalBytes : IntInf.int,
      buf : Word8Vector.vector
    }

    val empty : context = {
      state = initState,
      totalBytes = 0,
      buf = Word8Vector.fromList []
    }

    fun updateSlice ({state, totalBytes, buf} : context, sl : Word8VectorSlice.slice) : context =
      let
        val (src, baseOff, slLen) = Word8VectorSlice.base sl
        val newTotal = IntInf.+ (totalBytes, IntInf.fromInt slLen)
        val bLen = Word8Vector.length buf
      in
        if bLen + slLen < 64 then
          {state = state, totalBytes = newTotal,
           buf = Word8Vector.concat [buf, Word8VectorSlice.vector sl]}
        else
          let
            val (st1, startOff) =
              if bLen > 0 then
                let
                  val need = 64 - bLen
                  val first = Word8Vector.concat [buf, Word8VectorSlice.vector (Word8VectorSlice.slice (src, baseOff, SOME need))]
                in
                  (compressBlock (state, first, 0), baseOff + need)
                end
              else (state, baseOff)
            val stopOff = baseOff + slLen
            fun blocks (st, p) =
              if p + 64 > stopOff then (st, p)
              else blocks (compressBlock (st, src, p), p + 64)
            val (st2, remOff) = blocks (st1, startOff)
            val rem = Word8VectorSlice.vector (Word8VectorSlice.slice (src, remOff, SOME (stopOff - remOff)))
          in
            {state = st2, totalBytes = newTotal, buf = rem}
          end
      end

    fun updateBytes (c, v) = updateSlice (c, Word8VectorSlice.full v)
    fun update (c, s) = updateBytes (c, Byte.stringToBytes s)

    fun finishBytes ({state, totalBytes, buf} : context) : Word8Vector.vector =
      let
        val bLen = Word8Vector.length buf
        val bitLen = IntInf.* (totalBytes, IntInf.fromInt 8)
        val padZeros = (55 - bLen + 64) mod 64
        val tail = ByteBuf.new (bLen + 1 + padZeros + 8)
        val () = ByteBuf.pushBytes (tail, buf)
        val () = ByteBuf.pushByte (tail, 0wx80)
        val () = ByteBuf.pushZeros (tail, padZeros)
        val () = ByteBuf.pushU64BE (tail, bitLen)
        val padded = ByteBuf.toVector tail
        val pLen = Word8Vector.length padded
        fun run (st, off) =
          if off >= pLen then st
          else run (compressBlock (st, padded, off), off + 64)
        val (h0, h1, h2, h3, h4) = run (state, 0)
        val out = ByteBuf.new 20
      in
        ByteBuf.pushU32BE (out, h0);
        ByteBuf.pushU32BE (out, h1);
        ByteBuf.pushU32BE (out, h2);
        ByteBuf.pushU32BE (out, h3);
        ByteBuf.pushU32BE (out, h4);
        ByteBuf.toVector out
      end

    fun finish c = Byte.bytesToString (finishBytes c)
    fun digestBytes v = finishBytes (updateBytes (empty, v))
    fun digest s = Byte.bytesToString (digestBytes (Byte.stringToBytes s))
  end

  (* Reuse lib/digest's RFC 2104 HmacFn directly over private Sha1! *)
  structure HmacSha1 = HmacFn (structure Hash = Sha1)

  (* Streaming HMAC-SHA1 for chunked WinZip AE-1/AE-2 ciphertext authentication *)
  type hmac_stream = {
    inner : Sha1.context ref,
    opadKey : Word8Vector.vector
  }

  fun newHmacStream (key : Word8Vector.vector) : hmac_stream =
    let
      val kNorm =
        if Word8Vector.length key > 64 then Sha1.digestBytes key else key
      val kLen = Word8Vector.length kNorm
      fun keyByte i = if i < kLen then Word8Vector.sub (kNorm, i) else 0w0
      val ipad = Word8Vector.tabulate (64, fn i => Word8.xorb (keyByte i, 0wx36))
      val opad = Word8Vector.tabulate (64, fn i => Word8.xorb (keyByte i, 0wx5C))
    in
      {inner = ref (Sha1.updateBytes (Sha1.empty, ipad)),
       opadKey = opad}
    end

  fun updateHmacStream ({inner, ...} : hmac_stream, sl : Word8VectorSlice.slice) : unit =
    inner := Sha1.updateSlice (!inner, sl)

  fun finishHmacStream ({inner, opadKey} : hmac_stream) : Word8Vector.vector =
    let
      val innerDig = Sha1.finishBytes (!inner)
      val outerCtx = Sha1.updateBytes (Sha1.updateBytes (Sha1.empty, opadKey), innerDig)
    in
      Sha1.finishBytes outerCtx
    end

  (* ---- PBKDF2-HMAC-SHA1 (RFC 2898 / RFC 8018) ---- *)

  fun pbkdf2HmacSha1 {password, salt, iterations, dkLen} : Word8Vector.vector =
    let
      val () =
        if iterations < 1 orelse dkLen < 0 then
          fail ("CRYPTO-PARAM", "invalid PBKDF2 iterations or dkLen")
        else ()
      val saltStr = Byte.bytesToString salt
      val numBlocks = (dkLen + 19) div 20
      val out = ByteBuf.new (numBlocks * 20)

      fun int32BEStr (n : int) : string =
        let val b = ByteBuf.new 4
        in ByteBuf.pushU32BE (b, Word32.fromInt n); Byte.bytesToString (ByteBuf.toVector b) end

      fun xorBytes (acc : Word8Array.array, u : string) =
        let
          fun go i =
            if i >= 20 then ()
            else
              let val b = Word8.fromInt (Char.ord (String.sub (u, i)))
              in Word8Array.update (acc, i, Word8.xorb (Word8Array.sub (acc, i), b)); go (i + 1) end
        in go 0 end

      fun computeBlock blkIdx =
        let
          val u1 = HmacSha1.mac {key = password, message = saltStr ^ int32BEStr blkIdx}
          val acc = Word8Array.tabulate (20, fn i => Word8.fromInt (Char.ord (String.sub (u1, i))))
          fun iter (k, prevU) =
            if k >= iterations then ()
            else
              let val nextU = HmacSha1.mac {key = password, message = prevU}
              in xorBytes (acc, nextU); iter (k + 1, nextU) end
          val () = iter (1, u1)
        in
          ByteBuf.pushBytes (out, Word8Array.vector acc)
        end

      fun allBlocks i =
        if i > numBlocks then ()
        else (computeBlock i; allBlocks (i + 1))
      val () = allBlocks 1
      val full = ByteBuf.toVector out
    in
      Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME dkLen))
    end

  (* ---- Streaming Cipher Union (delegates FIPS 197 AES to ArchiveAes) ---- *)

  datatype cipher =
      TradCipher of {
        encrypting : bool,
        k0 : Word32.word ref,
        k1 : Word32.word ref,
        k2 : Word32.word ref
      }
    | AesCipher of {
        encrypting : bool,
        key : ArchiveAes.key,
        ctr : Word8Array.array,
        ks : Word8Array.array,
        ksPos : int ref,
        hmac : hmac_stream
      }

  fun tradUpdateKeys (k0 : Word32.word ref, k1 : Word32.word ref, k2 : Word32.word ref, b : Word8.word) =
    let
      val n0 = Crc32.updateByte (!k0, b)
      val n1 = Word32.+ (Word32.* (Word32.+ (!k1, Word32.andb (n0, 0wxFF)), 0w134775813), 0w1)
      val n2 = Crc32.updateByte (!k2, Word8.fromInt (Word32.toInt (Word32.>> (n1, 0w24))))
    in
      k0 := n0; k1 := n1; k2 := n2
    end

  fun tradKeyByte (k2 : Word32.word) : Word8.word =
    let
      val temp = Word32.orb (Word32.andb (k2, 0wxFFFF), 0w2)
      val prod = Word32.>> (Word32.* (temp, Word32.xorb (temp, 0w1)), 0w8)
    in
      Word8.fromInt (Word32.toInt (Word32.andb (prod, 0wxFF)))
    end

  fun initTradKeys (password : string) =
    let
      val k0 = ref (0wx12345678 : Word32.word)
      val k1 = ref (0wx23456789 : Word32.word)
      val k2 = ref (0wx34567890 : Word32.word)
      val n = String.size password
      fun feed i =
        if i >= n then ()
        else (tradUpdateKeys (k0, k1, k2, Word8.fromInt (Char.ord (String.sub (password, i)))); feed (i + 1))
    in
      feed 0;
      (k0, k1, k2)
    end

  fun newTraditionalDecryptor {password, header12, checkByte} : cipher =
    if Word8Vector.length header12 <> 12 then
      fail ("TRUNCATED", "truncated Traditional ZipCrypto 12-byte header")
    else
      let
        val (k0, k1, k2) = initTradKeys password
        val lastPlain = ref 0w0
        fun decHdr i =
          if i >= 12 then ()
          else
            let
              val c = Word8Vector.sub (header12, i)
              val p = Word8.xorb (c, tradKeyByte (!k2))
            in
              tradUpdateKeys (k0, k1, k2, p);
              lastPlain := p;
              decHdr (i + 1)
            end
        val () = decHdr 0
      in
        if !lastPlain <> checkByte then
          fail ("BAD-PASSWORD", "incorrect Traditional ZipCrypto password")
        else
          TradCipher {encrypting = false, k0 = k0, k1 = k1, k2 = k2}
      end

  fun newTraditionalEncryptor {password, checkByte, rng} =
    let
      val (k0, k1, k2) = initTradKeys password
      val hdr = Word8Array.array (12, 0w0)
      fun fill (i, g) =
        if i >= 11 then g
        else
          let
            val (r, g') = Random.int (0, 255) g
            val p = Word8.fromInt r
            val c = Word8.xorb (p, tradKeyByte (!k2))
          in
            tradUpdateKeys (k0, k1, k2, p);
            Word8Array.update (hdr, i, c);
            fill (i + 1, g')
          end
      val g' = fill (0, rng)
      val c11 = Word8.xorb (checkByte, tradKeyByte (!k2))
      val () = tradUpdateKeys (k0, k1, k2, checkByte)
      val () = Word8Array.update (hdr, 11, c11)
    in
      {cipher = TradCipher {encrypting = true, k0 = k0, k1 = k1, k2 = k2},
       header12 = Word8Array.vector hdr,
       rng = g'}
    end

  fun saltLength s =
    case s of
      ZipFormat.Aes128 => 8
    | ZipFormat.Aes192 => 12
    | ZipFormat.Aes256 => 16

  fun keyLength s =
    case s of
      ZipFormat.Aes128 => 16
    | ZipFormat.Aes192 => 24
    | ZipFormat.Aes256 => 32

  fun initCtr () =
    let val a = Word8Array.array (16, 0w0)
    in Word8Array.update (a, 0, 0w1); a end

  fun incrCtrLE (ctr : Word8Array.array) =
    let
      fun go i =
        if i >= 16 then ()
        else
          let val v = Word8.toInt (Word8Array.sub (ctr, i)) + 1
          in
            if v < 256 then Word8Array.update (ctr, i, Word8.fromInt v)
            else (Word8Array.update (ctr, i, 0w0); go (i + 1))
          end
    in
      go 0
    end

  fun newAesDecryptor {password, strength, salt, pwdVerify} : cipher =
    let
      val sLen = saltLength strength
      val kLen = keyLength strength
      val () =
        if Word8Vector.length salt <> sLen orelse Word8Vector.length pwdVerify <> 2 then
          fail ("TRUNCATED", "invalid WinZip AES salt or password verifier length")
        else ()
      val dk = pbkdf2HmacSha1 {password = password, salt = salt, iterations = 1000, dkLen = 2 * kLen + 2}
      val encKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 0, SOME kLen))
      val macKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, kLen, SOME kLen))
      val expectedPv = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 2 * kLen, SOME 2))
    in
      if not (ConstantTime.equal (Byte.bytesToString expectedPv, Byte.bytesToString pwdVerify)) then
        fail ("BAD-PASSWORD", "incorrect WinZip AES password")
      else
        AesCipher {
          encrypting = false,
          key = ArchiveAes.expandKey encKey,
          ctr = initCtr (),
          ks = Word8Array.array (16, 0w0),
          ksPos = ref 16,
          hmac = newHmacStream macKey
        }
    end

  fun newAesEncryptor {password, strength, rng} =
    let
      val sLen = saltLength strength
      val kLen = keyLength strength
      val saltArr = Word8Array.array (sLen, 0w0)
      fun drawSalt (i, g) =
        if i >= sLen then g
        else
          let val (r, g') = Random.int (0, 255) g
          in Word8Array.update (saltArr, i, Word8.fromInt r); drawSalt (i + 1, g') end
      val rng' = drawSalt (0, rng)
      val salt = Word8Array.vector saltArr
      val dk = pbkdf2HmacSha1 {password = password, salt = salt, iterations = 1000, dkLen = 2 * kLen + 2}
      val encKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 0, SOME kLen))
      val macKey = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, kLen, SOME kLen))
      val pwdVerify = Word8VectorSlice.vector (Word8VectorSlice.slice (dk, 2 * kLen, SOME 2))
    in
      {cipher = AesCipher {
         encrypting = true,
         key = ArchiveAes.expandKey encKey,
         ctr = initCtr (),
         ks = Word8Array.array (16, 0w0),
         ksPos = ref 16,
         hmac = newHmacStream macKey
       },
       salt = salt,
       pwdVerify = pwdVerify,
       rng = rng'}
    end

  fun processChunk (c : cipher, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val (vec, baseOff, len) = Word8VectorSlice.base sl
    in
      if len = 0 then Word8Vector.fromList []
      else
        case c of
          TradCipher {encrypting, k0, k1, k2} =>
            let
              val out = Word8Array.array (len, 0w0)
              fun loop i =
                if i >= len then ()
                else
                  let
                    val inp = Word8Vector.sub (vec, baseOff + i)
                    val outB = Word8.xorb (inp, tradKeyByte (!k2))
                    val plain = if encrypting then inp else outB
                  in
                    tradUpdateKeys (k0, k1, k2, plain);
                    Word8Array.update (out, i, outB);
                    loop (i + 1)
                  end
              val () = loop 0
            in
              Word8Array.vector out
            end
        | AesCipher {encrypting, key, ctr, ks, ksPos, hmac} =>
            let
              (* On decrypt, authenticate incoming ciphertext BEFORE decrypting *)
              val () = if not encrypting then updateHmacStream (hmac, sl) else ()
              val out = Word8Array.array (len, 0w0)
              fun loop i =
                if i >= len then ()
                else
                  let
                    val () =
                      if !ksPos >= 16 then
                        (ArchiveAes.encryptBlockInto (key, ctr, ks);
                         incrCtrLE ctr;
                         ksPos := 0)
                      else ()
                    val kp = !ksPos
                    val b = Word8.xorb (Word8Vector.sub (vec, baseOff + i), Word8Array.sub (ks, kp))
                  in
                    ksPos := kp + 1;
                    Word8Array.update (out, i, b);
                    loop (i + 1)
                  end
              val () = loop 0
              val outVec = Word8Array.vector out
              (* On encrypt, authenticate outgoing ciphertext *)
              val () = if encrypting then updateHmacStream (hmac, Word8VectorSlice.full outVec) else ()
            in
              outVec
            end
    end

  fun finishAuthTag (c : cipher) : Word8Vector.vector =
    case c of
      TradCipher _ => Word8Vector.fromList []
    | AesCipher {hmac, ...} =>
        let val full20 = finishHmacStream hmac
        in Word8VectorSlice.vector (Word8VectorSlice.slice (full20, 0, SOME 10)) end

  fun verifyAuthTag (c : cipher, expectedTag10 : Word8Vector.vector) : unit =
    case c of
      TradCipher _ => ()
    | AesCipher _ =>
        if Word8Vector.length expectedTag10 <> 10 then
          fail ("BAD-MAC", "truncated WinZip AES authentication tag")
        else
          let val actual = finishAuthTag c
          in
            if ConstantTime.equal (Byte.bytesToString actual, Byte.bytesToString expectedTag10) then ()
            else fail ("BAD-MAC", "WinZip AES HMAC-SHA1-80 authentication failed")
          end
end
