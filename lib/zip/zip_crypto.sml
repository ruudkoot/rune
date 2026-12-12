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

  (* ---- FIPS 197 AES-128 / AES-192 / AES-256 Block Cipher ---- *)

  val aesSbox : Word8.word vector = Vector.fromList (List.map Word8.fromInt [
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16
  ])

  val aesRcon : Word8.word vector = Vector.fromList (List.map Word8.fromInt [
    0x00, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36
  ])

  fun xtime (b : Word8.word) : Word8.word =
    let
      val sh = Word8.<< (b, 0w1)
    in
      if Word8.andb (b, 0wx80) <> 0w0 then Word8.xorb (sh, 0wx1B) else sh
    end

  fun sbox (b : Word8.word) : Word8.word = Vector.sub (aesSbox, Word8.toInt b)

  type aes_key = {
    nr : int,
    rk : Word8Vector.vector
  }

  fun aesExpandKey (key : Word8Vector.vector) : aes_key =
    let
      val kLen = Word8Vector.length key
      val (nk, nr) =
        case kLen of
          16 => (4, 10)
        | 24 => (6, 12)
        | 32 => (8, 14)
        | _ => fail ("CRYPTO-PARAM", "invalid AES key length")
      val totalWords = 4 * (nr + 1)
      val rk = Word8Array.array (totalWords * 4, 0w0)
      fun copyKey i =
        if i >= kLen then ()
        else (Word8Array.update (rk, i, Word8Vector.sub (key, i)); copyKey (i + 1))
      val () = copyKey 0

      fun expand w =
        if w >= totalWords then ()
        else
          let
            val p = (w - 1) * 4
            val t0 = Word8Array.sub (rk, p)
            val t1 = Word8Array.sub (rk, p + 1)
            val t2 = Word8Array.sub (rk, p + 2)
            val t3 = Word8Array.sub (rk, p + 3)
            val (t0, t1, t2, t3) =
              if w mod nk = 0 then
                (Word8.xorb (sbox t1, Vector.sub (aesRcon, w div nk)),
                 sbox t2, sbox t3, sbox t0)
              else if nk > 6 andalso w mod nk = 4 then
                (sbox t0, sbox t1, sbox t2, sbox t3)
              else (t0, t1, t2, t3)
            val prev = (w - nk) * 4
            val dst = w * 4
          in
            Word8Array.update (rk, dst, Word8.xorb (Word8Array.sub (rk, prev), t0));
            Word8Array.update (rk, dst + 1, Word8.xorb (Word8Array.sub (rk, prev + 1), t1));
            Word8Array.update (rk, dst + 2, Word8.xorb (Word8Array.sub (rk, prev + 2), t2));
            Word8Array.update (rk, dst + 3, Word8.xorb (Word8Array.sub (rk, prev + 3), t3));
            expand (w + 1)
          end
      val () = expand nk
    in
      {nr = nr, rk = Word8Array.vector rk}
    end

  fun aesEncryptBlock ({nr, rk} : aes_key, block : Word8Array.array, out : Word8Array.array) : unit =
    let
      val st = Word8Array.tabulate (16, fn i => Word8.xorb (Word8Array.sub (block, i), Word8Vector.sub (rk, i)))
      val tmp = Word8Array.array (16, 0w0)

      fun subShift () =
        let
          val s0  = sbox (Word8Array.sub (st, 0))
          val s1  = sbox (Word8Array.sub (st, 5))
          val s2  = sbox (Word8Array.sub (st, 10))
          val s3  = sbox (Word8Array.sub (st, 15))
          val s4  = sbox (Word8Array.sub (st, 4))
          val s5  = sbox (Word8Array.sub (st, 9))
          val s6  = sbox (Word8Array.sub (st, 14))
          val s7  = sbox (Word8Array.sub (st, 3))
          val s8  = sbox (Word8Array.sub (st, 8))
          val s9  = sbox (Word8Array.sub (st, 13))
          val s10 = sbox (Word8Array.sub (st, 2))
          val s11 = sbox (Word8Array.sub (st, 7))
          val s12 = sbox (Word8Array.sub (st, 12))
          val s13 = sbox (Word8Array.sub (st, 1))
          val s14 = sbox (Word8Array.sub (st, 6))
          val s15 = sbox (Word8Array.sub (st, 11))
        in
          Word8Array.update (tmp, 0, s0);   Word8Array.update (tmp, 1, s1);
          Word8Array.update (tmp, 2, s2);   Word8Array.update (tmp, 3, s3);
          Word8Array.update (tmp, 4, s4);   Word8Array.update (tmp, 5, s5);
          Word8Array.update (tmp, 6, s6);   Word8Array.update (tmp, 7, s7);
          Word8Array.update (tmp, 8, s8);   Word8Array.update (tmp, 9, s9);
          Word8Array.update (tmp, 10, s10); Word8Array.update (tmp, 11, s11);
          Word8Array.update (tmp, 12, s12); Word8Array.update (tmp, 13, s13);
          Word8Array.update (tmp, 14, s14); Word8Array.update (tmp, 15, s15)
        end

      fun mixAndAddKey (rOff : int) =
        let
          fun col c =
            let
              val i = c * 4
              val a0 = Word8Array.sub (tmp, i)
              val a1 = Word8Array.sub (tmp, i + 1)
              val a2 = Word8Array.sub (tmp, i + 2)
              val a3 = Word8Array.sub (tmp, i + 3)
              val t = Word8.xorb (Word8.xorb (a0, a1), Word8.xorb (a2, a3))
              val m0 = Word8.xorb (Word8.xorb (a0, t), xtime (Word8.xorb (a0, a1)))
              val m1 = Word8.xorb (Word8.xorb (a1, t), xtime (Word8.xorb (a1, a2)))
              val m2 = Word8.xorb (Word8.xorb (a2, t), xtime (Word8.xorb (a2, a3)))
              val m3 = Word8.xorb (Word8.xorb (a3, t), xtime (Word8.xorb (a3, a0)))
            in
              Word8Array.update (st, i, Word8.xorb (m0, Word8Vector.sub (rk, rOff + i)));
              Word8Array.update (st, i + 1, Word8.xorb (m1, Word8Vector.sub (rk, rOff + i + 1)));
              Word8Array.update (st, i + 2, Word8.xorb (m2, Word8Vector.sub (rk, rOff + i + 2)));
              Word8Array.update (st, i + 3, Word8.xorb (m3, Word8Vector.sub (rk, rOff + i + 3)))
            end
        in
          col 0; col 1; col 2; col 3
        end

      fun rounds r =
        if r >= nr then
          let
            val () = subShift ()
            val rOff = nr * 16
            fun finish i =
              if i >= 16 then ()
              else
                (Word8Array.update (out, i, Word8.xorb (Word8Array.sub (tmp, i), Word8Vector.sub (rk, rOff + i)));
                 finish (i + 1))
          in
            finish 0
          end
        else
          (subShift (); mixAndAddKey (r * 16); rounds (r + 1))
    in
      rounds 1
    end

  (* ---- Streaming Cipher Union ---- *)

  datatype cipher =
      TradCipher of {
        encrypting : bool,
        k0 : Word32.word ref,
        k1 : Word32.word ref,
        k2 : Word32.word ref
      }
    | AesCipher of {
        encrypting : bool,
        key : aes_key,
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
          key = aesExpandKey encKey,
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
         key = aesExpandKey encKey,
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
                        (aesEncryptBlock (key, ctr, ks);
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
