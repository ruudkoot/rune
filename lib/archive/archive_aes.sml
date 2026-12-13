(* Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher,
   CBC mode, and little-endian CTR mode shared by lib/zip and lib/7z
   (docs/plans/lib/7zip.md, M1).

   Implements: ARCHIVE_AES *)
structure ArchiveAes :> ARCHIVE_AES =
struct
  exception AesError of {code : string, message : string}

  fun fail (code, msg) = raise AesError {code = code, message = msg}

  val sboxVec : Word8.word vector = Vector.fromList (List.map Word8.fromInt [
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

  val invSboxVec : Word8.word vector =
    let
      val arr = Word8Array.array (256, 0w0)
      fun fill i =
        if i >= 256 then ()
        else (Word8Array.update (arr, Word8.toInt (Vector.sub (sboxVec, i)), Word8.fromInt i); fill (i + 1))
      val () = fill 0
    in Vector.tabulate (256, fn i => Word8Array.sub (arr, i)) end

  val rconVec : Word8.word vector = Vector.fromList (List.map Word8.fromInt [
    0x00, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36
  ])

  fun sbox (b : Word8.word) = Vector.sub (sboxVec, Word8.toInt b)
  fun invSbox (b : Word8.word) = Vector.sub (invSboxVec, Word8.toInt b)

  fun xtime (b : Word8.word) : Word8.word =
    let val sh = Word8.<< (b, 0w1)
    in if Word8.andb (b, 0wx80) <> 0w0 then Word8.xorb (sh, 0wx1B) else sh end

  (* GF(2^8) multiplication for InvMixColumns (9, 11, 13, 14) *)
  fun gmul (a : Word8.word, b : int) : Word8.word =
    let
      fun lp (0, _, acc) = acc
        | lp (k, cur, acc) =
            let val acc' = if k mod 2 = 1 then Word8.xorb (acc, cur) else acc
            in lp (k div 2, xtime cur, acc') end
    in lp (b, a, 0w0) end

  val mul9  : Word8.word vector = Vector.tabulate (256, fn i => gmul (Word8.fromInt i, 9))
  val mul11 : Word8.word vector = Vector.tabulate (256, fn i => gmul (Word8.fromInt i, 11))
  val mul13 : Word8.word vector = Vector.tabulate (256, fn i => gmul (Word8.fromInt i, 13))
  val mul14 : Word8.word vector = Vector.tabulate (256, fn i => gmul (Word8.fromInt i, 14))

  type key = {
    nr : int,
    rk : Word8Vector.vector
  }

  type cbc_state = {
    key : key,
    iv : Word8Array.array,
    scratchIn : Word8Array.array,
    scratchOut : Word8Array.array
  }

  fun expandKey (rawKey : Word8Vector.vector) : key =
    let
      val kLen = Word8Vector.length rawKey
      val (nk, nr) =
        case kLen of
          16 => (4, 10)
        | 24 => (6, 12)
        | 32 => (8, 14)
        | _ => fail ("AES-KEY-LEN", "AES key must be 16, 24, or 32 bytes")
      val totalWords = 4 * (nr + 1)
      val rk = Word8Array.array (totalWords * 4, 0w0)
      fun copyKey i =
        if i >= kLen then ()
        else (Word8Array.update (rk, i, Word8Vector.sub (rawKey, i)); copyKey (i + 1))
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
                (Word8.xorb (sbox t1, Vector.sub (rconVec, w div nk)),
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

  fun encryptBlockInto ({nr, rk} : key, src : Word8Array.array, dst : Word8Array.array) : unit =
    let
      val st = Word8Array.tabulate (16, fn i => Word8.xorb (Word8Array.sub (src, i), Word8Vector.sub (rk, i)))
      val tmp = Word8Array.array (16, 0w0)

      fun subShift () =
        (Word8Array.update (tmp, 0,  sbox (Word8Array.sub (st, 0)));
         Word8Array.update (tmp, 1,  sbox (Word8Array.sub (st, 5)));
         Word8Array.update (tmp, 2,  sbox (Word8Array.sub (st, 10)));
         Word8Array.update (tmp, 3,  sbox (Word8Array.sub (st, 15)));
         Word8Array.update (tmp, 4,  sbox (Word8Array.sub (st, 4)));
         Word8Array.update (tmp, 5,  sbox (Word8Array.sub (st, 9)));
         Word8Array.update (tmp, 6,  sbox (Word8Array.sub (st, 14)));
         Word8Array.update (tmp, 7,  sbox (Word8Array.sub (st, 3)));
         Word8Array.update (tmp, 8,  sbox (Word8Array.sub (st, 8)));
         Word8Array.update (tmp, 9,  sbox (Word8Array.sub (st, 13)));
         Word8Array.update (tmp, 10, sbox (Word8Array.sub (st, 2)));
         Word8Array.update (tmp, 11, sbox (Word8Array.sub (st, 7)));
         Word8Array.update (tmp, 12, sbox (Word8Array.sub (st, 12)));
         Word8Array.update (tmp, 13, sbox (Word8Array.sub (st, 1)));
         Word8Array.update (tmp, 14, sbox (Word8Array.sub (st, 6)));
         Word8Array.update (tmp, 15, sbox (Word8Array.sub (st, 11))))

      fun mixAndAddKey rOff =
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
              Word8Array.update (st, i,     Word8.xorb (m0, Word8Vector.sub (rk, rOff + i)));
              Word8Array.update (st, i + 1, Word8.xorb (m1, Word8Vector.sub (rk, rOff + i + 1)));
              Word8Array.update (st, i + 2, Word8.xorb (m2, Word8Vector.sub (rk, rOff + i + 2)));
              Word8Array.update (st, i + 3, Word8.xorb (m3, Word8Vector.sub (rk, rOff + i + 3)))
            end
        in col 0; col 1; col 2; col 3 end

      fun rounds r =
        if r >= nr then
          let
            val () = subShift ()
            val rOff = nr * 16
            fun finish i =
              if i >= 16 then ()
              else (Word8Array.update (dst, i, Word8.xorb (Word8Array.sub (tmp, i), Word8Vector.sub (rk, rOff + i))); finish (i + 1))
          in finish 0 end
        else (subShift (); mixAndAddKey (r * 16); rounds (r + 1))
    in rounds 1 end

  fun decryptBlockInto ({nr, rk} : key, src : Word8Array.array, dst : Word8Array.array) : unit =
    let
      val rOff0 = nr * 16
      val st = Word8Array.tabulate (16, fn i => Word8.xorb (Word8Array.sub (src, i), Word8Vector.sub (rk, rOff0 + i)))
      val tmp = Word8Array.array (16, 0w0)

      fun invShiftSub () =
        (Word8Array.update (tmp, 0,  invSbox (Word8Array.sub (st, 0)));
         Word8Array.update (tmp, 1,  invSbox (Word8Array.sub (st, 13)));
         Word8Array.update (tmp, 2,  invSbox (Word8Array.sub (st, 10)));
         Word8Array.update (tmp, 3,  invSbox (Word8Array.sub (st, 7)));
         Word8Array.update (tmp, 4,  invSbox (Word8Array.sub (st, 4)));
         Word8Array.update (tmp, 5,  invSbox (Word8Array.sub (st, 1)));
         Word8Array.update (tmp, 6,  invSbox (Word8Array.sub (st, 14)));
         Word8Array.update (tmp, 7,  invSbox (Word8Array.sub (st, 11)));
         Word8Array.update (tmp, 8,  invSbox (Word8Array.sub (st, 8)));
         Word8Array.update (tmp, 9,  invSbox (Word8Array.sub (st, 5)));
         Word8Array.update (tmp, 10, invSbox (Word8Array.sub (st, 2)));
         Word8Array.update (tmp, 11, invSbox (Word8Array.sub (st, 15)));
         Word8Array.update (tmp, 12, invSbox (Word8Array.sub (st, 12)));
         Word8Array.update (tmp, 13, invSbox (Word8Array.sub (st, 9)));
         Word8Array.update (tmp, 14, invSbox (Word8Array.sub (st, 6)));
         Word8Array.update (tmp, 15, invSbox (Word8Array.sub (st, 3))))

      fun addKeyAndInvMix rOff =
        let
          fun col c =
            let
              val i = c * 4
              val a0 = Word8.toInt (Word8.xorb (Word8Array.sub (tmp, i),     Word8Vector.sub (rk, rOff + i)))
              val a1 = Word8.toInt (Word8.xorb (Word8Array.sub (tmp, i + 1), Word8Vector.sub (rk, rOff + i + 1)))
              val a2 = Word8.toInt (Word8.xorb (Word8Array.sub (tmp, i + 2), Word8Vector.sub (rk, rOff + i + 2)))
              val a3 = Word8.toInt (Word8.xorb (Word8Array.sub (tmp, i + 3), Word8Vector.sub (rk, rOff + i + 3)))
              val m0 = Word8.xorb (Word8.xorb (Vector.sub (mul14, a0), Vector.sub (mul11, a1)),
                                   Word8.xorb (Vector.sub (mul13, a2), Vector.sub (mul9, a3)))
              val m1 = Word8.xorb (Word8.xorb (Vector.sub (mul9, a0),  Vector.sub (mul14, a1)),
                                   Word8.xorb (Vector.sub (mul11, a2), Vector.sub (mul13, a3)))
              val m2 = Word8.xorb (Word8.xorb (Vector.sub (mul13, a0), Vector.sub (mul9, a1)),
                                   Word8.xorb (Vector.sub (mul14, a2), Vector.sub (mul11, a3)))
              val m3 = Word8.xorb (Word8.xorb (Vector.sub (mul11, a0), Vector.sub (mul13, a1)),
                                   Word8.xorb (Vector.sub (mul9, a2),  Vector.sub (mul14, a3)))
            in
              Word8Array.update (st, i, m0);
              Word8Array.update (st, i + 1, m1);
              Word8Array.update (st, i + 2, m2);
              Word8Array.update (st, i + 3, m3)
            end
        in col 0; col 1; col 2; col 3 end

      fun rounds r =
        if r <= 0 then
          let
            val () = invShiftSub ()
            fun finish i =
              if i >= 16 then ()
              else (Word8Array.update (dst, i, Word8.xorb (Word8Array.sub (tmp, i), Word8Vector.sub (rk, i))); finish (i + 1))
          in finish 0 end
        else (invShiftSub (); addKeyAndInvMix (r * 16); rounds (r - 1))
    in rounds (nr - 1) end

  fun encryptBlock (k : key, plain16 : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length plain16 <> 16 then fail ("AES-BLOCK-LEN", "AES block must be 16 bytes")
    else
      let
        val src = Word8Array.tabulate (16, fn i => Word8Vector.sub (plain16, i))
        val dst = Word8Array.array (16, 0w0)
      in encryptBlockInto (k, src, dst); Word8Array.vector dst end

  fun decryptBlock (k : key, cipher16 : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length cipher16 <> 16 then fail ("AES-BLOCK-LEN", "AES block must be 16 bytes")
    else
      let
        val src = Word8Array.tabulate (16, fn i => Word8Vector.sub (cipher16, i))
        val dst = Word8Array.array (16, 0w0)
      in decryptBlockInto (k, src, dst); Word8Array.vector dst end

  fun newCbcState {key : key, iv : Word8Vector.vector} : cbc_state =
    if Word8Vector.length iv <> 16 then fail ("AES-IV-LEN", "AES-CBC IV must be 16 bytes")
    else
      {key = key,
       iv = Word8Array.tabulate (16, fn i => Word8Vector.sub (iv, i)),
       scratchIn = Word8Array.array (16, 0w0),
       scratchOut = Word8Array.array (16, 0w0)}

  fun cbcEncryptBlocks ({key, iv, scratchIn, scratchOut} : cbc_state, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val (vec, base, len) = Word8VectorSlice.base sl
      val () = if len mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-CBC input length must be a multiple of 16") else ()
      val out = Word8Array.array (len, 0w0)
      fun lp off =
        if off >= len then ()
        else
          let
            fun prep i =
              if i >= 16 then ()
              else (Word8Array.update (scratchIn, i, Word8.xorb (Word8Vector.sub (vec, base + off + i), Word8Array.sub (iv, i))); prep (i + 1))
            val () = prep 0
            val () = encryptBlockInto (key, scratchIn, scratchOut)
            fun store i =
              if i >= 16 then ()
              else
                let val b = Word8Array.sub (scratchOut, i)
                in Word8Array.update (iv, i, b); Word8Array.update (out, off + i, b); store (i + 1) end
            val () = store 0
          in lp (off + 16) end
      val () = lp 0
    in Word8Array.vector out end

  fun cbcDecryptBlocks ({key, iv, scratchIn, scratchOut} : cbc_state, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    let
      val (vec, base, len) = Word8VectorSlice.base sl
      val () = if len mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-CBC ciphertext length must be a multiple of 16") else ()
      val out = Word8Array.array (len, 0w0)
      fun lp off =
        if off >= len then ()
        else
          let
            fun load i =
              if i >= 16 then ()
              else (Word8Array.update (scratchIn, i, Word8Vector.sub (vec, base + off + i)); load (i + 1))
            val () = load 0
            val () = decryptBlockInto (key, scratchIn, scratchOut)
            fun store i =
              if i >= 16 then ()
              else
                let val c = Word8Array.sub (scratchIn, i)
                    val p = Word8.xorb (Word8Array.sub (scratchOut, i), Word8Array.sub (iv, i))
                in Word8Array.update (out, off + i, p); Word8Array.update (iv, i, c); store (i + 1) end
            val () = store 0
          in lp (off + 16) end
      val () = lp 0
    in Word8Array.vector out end

  fun cbcEncrypt {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    let val st = newCbcState {key = key, iv = iv}
    in cbcEncryptBlocks (st, Word8VectorSlice.full data) end

  fun cbcEncryptZeroPad {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      val paddedLen = if n = 0 then 0 else ((n + 15) div 16) * 16
      val padded =
        if paddedLen = n then data
        else Word8Vector.tabulate (paddedLen, fn i => if i < n then Word8Vector.sub (data, i) else 0w0)
      val st = newCbcState {key = key, iv = iv}
    in cbcEncryptBlocks (st, Word8VectorSlice.full padded) end

  fun cbcDecrypt {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} : Word8Vector.vector =
    let val st = newCbcState {key = key, iv = iv}
    in cbcDecryptBlocks (st, Word8VectorSlice.full data) end

  fun ecbEncryptZeroPad {key : key, data : Word8Vector.vector} : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      val paddedLen = if n = 0 then 0 else ((n + 15) div 16) * 16
      val out = Word8Array.array (paddedLen, 0w0)
      val src = Word8Array.array (16, 0w0)
      val dst = Word8Array.array (16, 0w0)
      fun lp off =
        if off >= paddedLen then ()
        else
          let
            fun load i =
              if i >= 16 then ()
              else
                let val b = if off + i < n then Word8Vector.sub (data, off + i) else 0w0
                in Word8Array.update (src, i, b); load (i + 1) end
            fun store i =
              if i >= 16 then ()
              else (Word8Array.update (out, off + i, Word8Array.sub (dst, i)); store (i + 1))
          in load 0; encryptBlockInto (key, src, dst); store 0; lp (off + 16) end
      val () = lp 0
    in Word8Array.vector out end

  fun ecbDecrypt {key : key, data : Word8Vector.vector} : Word8Vector.vector =
    let
      val n = Word8Vector.length data
      val () = if n mod 16 <> 0 then fail ("AES-BLOCK-LEN", "AES-ECB ciphertext length must be a multiple of 16") else ()
      val out = Word8Array.array (n, 0w0)
      val src = Word8Array.array (16, 0w0)
      val dst = Word8Array.array (16, 0w0)
      fun lp off =
        if off >= n then ()
        else
          let
            fun load i =
              if i >= 16 then ()
              else (Word8Array.update (src, i, Word8Vector.sub (data, off + i)); load (i + 1))
            fun store i =
              if i >= 16 then ()
              else (Word8Array.update (out, off + i, Word8Array.sub (dst, i)); store (i + 1))
          in load 0; decryptBlockInto (key, src, dst); store 0; lp (off + 16) end
      val () = lp 0
    in Word8Array.vector out end

  fun ctrCryptLE {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} : Word8Vector.vector =
    let
      val len = Word8Vector.length data
      val ctr = Word8Array.array (16, 0w0)
      val ks = Word8Array.array (16, 0w0)
      fun initC (i, v) =
        if i >= 16 then ()
        else
          let val byte = IntInf.toInt (IntInf.mod (v, IntInf.fromInt 256))
          in Word8Array.update (ctr, i, Word8.fromInt byte); initC (i + 1, IntInf.div (v, IntInf.fromInt 256)) end
      val () = initC (0, initialCounter)
      fun incr () =
        let fun go i =
          if i >= 16 then ()
          else
            let val v = Word8.toInt (Word8Array.sub (ctr, i)) + 1
            in if v < 256 then Word8Array.update (ctr, i, Word8.fromInt v) else (Word8Array.update (ctr, i, 0w0); go (i + 1)) end
        in go 0 end
      val out = Word8Array.array (len, 0w0)
      fun lp (i, kp) =
        if i >= len then ()
        else
          let
            val kp' = if kp >= 16 then (encryptBlockInto (key, ctr, ks); incr (); 0) else kp
            val b = Word8.xorb (Word8Vector.sub (data, i), Word8Array.sub (ks, kp'))
          in Word8Array.update (out, i, b); lp (i + 1, kp' + 1) end
      val () = lp (0, 16)
    in Word8Array.vector out end
end
