(* Md5: MD5 of RFC 1321. A block's 64 steps are written out over `Word`, where
   that has the 63 bits they need, and are a loop over `Word32` elsewhere.

   Implements: DIGEST *)
structure Md5 :> DIGEST =
struct
  val name = "MD5"
  val size = 16
  val blockSize = 64

  type state4 = Word32.word * Word32.word * Word32.word * Word32.word
  type context = {h : state4, pending : Word8Vector.vector, length : IntInf.int}

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val i8 : IntInf.int = IntInf.fromInt 8
  val i64 : IntInf.int = IntInf.fromInt 64
  val i256 : IntInf.int = IntInf.fromInt 256

  val kTable : Word32.word vector = Vector.fromList [
    0wxD76AA478, 0wxE8C7B756, 0wx242070DB, 0wxC1BDCEEE,
    0wxF57C0FAF, 0wx4787C62A, 0wxA8304613, 0wxFD469501,
    0wx698098D8, 0wx8B44F7AF, 0wxFFFF5BB1, 0wx895CD7BE,
    0wx6B901122, 0wxFD987193, 0wxA679438E, 0wx49B40821,
    0wxF61E2562, 0wxC040B340, 0wx265E5A51, 0wxE9B6C7AA,
    0wxD62F105D, 0wx02441453, 0wxD8A1E681, 0wxE7D3FBC8,
    0wx21E1CDE6, 0wxC33707D6, 0wxF4D50D87, 0wx455A14ED,
    0wxA9E3E905, 0wxFCEFA3F8, 0wx676F02D9, 0wx8D2A4C8A,
    0wxFFFA3942, 0wx8771F681, 0wx6D9D6122, 0wxFDE5380C,
    0wxA4BEEA44, 0wx4BDECFA9, 0wxF6BB4B60, 0wxBEBFBC70,
    0wx289B7EC6, 0wxEAA127FA, 0wxD4EF3085, 0wx04881D05,
    0wxD9D4D039, 0wxE6DB99E5, 0wx1FA27CF8, 0wxC4AC5665,
    0wxF4292244, 0wx432AFF97, 0wxAB9423A7, 0wxFC93A039,
    0wx655B59C3, 0wx8F0CCC92, 0wxFFEFF47D, 0wx85845DD1,
    0wx6FA87E4F, 0wxFE2CE6E0, 0wxA3014314, 0wx4E0811A1,
    0wxF7537E82, 0wxBD3AF235, 0wx2AD7D2BB, 0wxEB86D391
  ]

  val sTable : Word.word vector = Vector.fromList [
    0w7, 0w12, 0w17, 0w22, 0w7, 0w12, 0w17, 0w22,
    0w7, 0w12, 0w17, 0w22, 0w7, 0w12, 0w17, 0w22,
    0w5,  0w9, 0w14, 0w20, 0w5,  0w9, 0w14, 0w20,
    0w5,  0w9, 0w14, 0w20, 0w5,  0w9, 0w14, 0w20,
    0w4, 0w11, 0w16, 0w23, 0w4, 0w11, 0w16, 0w23,
    0w4, 0w11, 0w16, 0w23, 0w4, 0w11, 0w16, 0w23,
    0w6, 0w10, 0w15, 0w21, 0w6, 0w10, 0w15, 0w21,
    0w6, 0w10, 0w15, 0w21, 0w6, 0w10, 0w15, 0w21
  ]

  val empty : context =
    {h = (0wx67452301, 0wxEFCDAB89, 0wx98BADCFE, 0wx10325476),
     pending = emptyBytes,
     length = IntInf.fromInt 0}

  fun rotl (x : Word32.word, s : Word.word) : Word32.word =
    Word32.orb (Word32.<< (x, s), Word32.>> (x, 0w32 - s))

  fun packLe32 (b0, b1, b2, b3) : Word32.word =
    Word32.orb (
      Word32.orb (b0, Word32.<< (b1, 0w8)),
      Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24)))

  fun compressWords ((a0, b0, c0, d0) : state4, m : Word32.word vector) : state4 =
    let
      fun step (i, a, b, c, d) =
        if i = 64 then (a, b, c, d)
        else
          let
            val (f, g) =
              if i < 16 then
                (Word32.orb (Word32.andb (b, c), Word32.andb (Word32.notb b, d)), i)
              else if i < 32 then
                (Word32.orb (Word32.andb (d, b), Word32.andb (Word32.notb d, c)),
                 (5 * i + 1) mod 16)
              else if i < 48 then
                (Word32.xorb (Word32.xorb (b, c), d), (3 * i + 5) mod 16)
              else
                (Word32.xorb (c, Word32.orb (b, Word32.notb d)), (7 * i) mod 16)
            val tmp = Word32.+ (Word32.+ (a, f),
                                Word32.+ (Vector.sub (kTable, i), Vector.sub (m, g)))
            val b' = Word32.+ (b, rotl (tmp, Vector.sub (sTable, i)))
          in
            step (i + 1, d, b', b, c)
          end
      val (a, b, c, d) = step (0, a0, b0, c0, d0)
    in
      (Word32.+ (a0, a), Word32.+ (b0, b), Word32.+ (c0, c), Word32.+ (d0, d))
    end

  fun compressStr (h : state4, s : string, off : int) : state4 =
    let
      fun byte j = Word32.fromInt (Char.ord (String.sub (s, off + j)))
      val m = Vector.tabulate (16, fn j =>
        let val p = j * 4
        in packLe32 (byte p, byte (p + 1), byte (p + 2), byte (p + 3)) end)
    in
      compressWords (h, m)
    end

  (* The same where a word has 63 bits. What is above the 32 of a number is not
     cleared until it would come down, at a turn. To turn 32 bits to the left by
     `s` is to put them twice side by side and shift that to the right by
     `32 - s`, which is a division by `down`, 2 to that power: the compilers make
     a shift of it. The highest bit of the upper copy may be lost, since `s` is
     at least 4. *)
  fun turn (t, down) =
    Word.div (Word.* (Word.andb (t, Word.fromLarge 0wxFFFFFFFF), Word.fromLarge 0wx100000001), down)

  fun f (a, b, c, d, x, down, k) =
    b + turn (a + Word.xorb (d, Word.andb (b, Word.xorb (c, d))) + x + k, down)
  fun g (a, b, c, d, x, down, k) =
    b + turn (a + Word.xorb (c, Word.andb (d, Word.xorb (b, c))) + x + k, down)
  fun h (a, b, c, d, x, down, k) =
    b + turn (a + Word.xorb (b, Word.xorb (c, d)) + x + k, down)
  fun i (a, b, c, d, x, down, k) =
    b + turn (a + Word.xorb (c, Word.orb (b, Word.xorb (d, Word.fromLarge 0wxFFFFFFFF))) + x + k, down)

  (* The four bytes from `at` on, the lowest first. *)
  fun wordAt (s, at) =
    let fun byte j = Word.fromInt (Char.ord (String.sub (s, at + j)))
    in Word.orb (Word.orb (byte 0, Word.<< (byte 1, 0w8)),
                 Word.orb (Word.<< (byte 2, 0w16), Word.<< (byte 3, 0w24)))
    end

  fun compressWide (s, p, a0, b0, c0, d0) =
    let
      val x0 = wordAt (s, p + 0)
      val x1 = wordAt (s, p + 4)
      val x2 = wordAt (s, p + 8)
      val x3 = wordAt (s, p + 12)
      val x4 = wordAt (s, p + 16)
      val x5 = wordAt (s, p + 20)
      val x6 = wordAt (s, p + 24)
      val x7 = wordAt (s, p + 28)
      val x8 = wordAt (s, p + 32)
      val x9 = wordAt (s, p + 36)
      val x10 = wordAt (s, p + 40)
      val x11 = wordAt (s, p + 44)
      val x12 = wordAt (s, p + 48)
      val x13 = wordAt (s, p + 52)
      val x14 = wordAt (s, p + 56)
      val x15 = wordAt (s, p + 60)
      val a = a0
      val b = b0
      val c = c0
      val d = d0
      val a = f (a, b, c, d, x0, 0w33554432, Word.fromLarge 0wxD76AA478)
      val d = f (d, a, b, c, x1, 0w1048576, Word.fromLarge 0wxE8C7B756)
      val c = f (c, d, a, b, x2, 0w32768, Word.fromLarge 0wx242070DB)
      val b = f (b, c, d, a, x3, 0w1024, Word.fromLarge 0wxC1BDCEEE)
      val a = f (a, b, c, d, x4, 0w33554432, Word.fromLarge 0wxF57C0FAF)
      val d = f (d, a, b, c, x5, 0w1048576, Word.fromLarge 0wx4787C62A)
      val c = f (c, d, a, b, x6, 0w32768, Word.fromLarge 0wxA8304613)
      val b = f (b, c, d, a, x7, 0w1024, Word.fromLarge 0wxFD469501)
      val a = f (a, b, c, d, x8, 0w33554432, Word.fromLarge 0wx698098D8)
      val d = f (d, a, b, c, x9, 0w1048576, Word.fromLarge 0wx8B44F7AF)
      val c = f (c, d, a, b, x10, 0w32768, Word.fromLarge 0wxFFFF5BB1)
      val b = f (b, c, d, a, x11, 0w1024, Word.fromLarge 0wx895CD7BE)
      val a = f (a, b, c, d, x12, 0w33554432, Word.fromLarge 0wx6B901122)
      val d = f (d, a, b, c, x13, 0w1048576, Word.fromLarge 0wxFD987193)
      val c = f (c, d, a, b, x14, 0w32768, Word.fromLarge 0wxA679438E)
      val b = f (b, c, d, a, x15, 0w1024, Word.fromLarge 0wx49B40821)
      val a = g (a, b, c, d, x1, 0w134217728, Word.fromLarge 0wxF61E2562)
      val d = g (d, a, b, c, x6, 0w8388608, Word.fromLarge 0wxC040B340)
      val c = g (c, d, a, b, x11, 0w262144, Word.fromLarge 0wx265E5A51)
      val b = g (b, c, d, a, x0, 0w4096, Word.fromLarge 0wxE9B6C7AA)
      val a = g (a, b, c, d, x5, 0w134217728, Word.fromLarge 0wxD62F105D)
      val d = g (d, a, b, c, x10, 0w8388608, Word.fromLarge 0wx02441453)
      val c = g (c, d, a, b, x15, 0w262144, Word.fromLarge 0wxD8A1E681)
      val b = g (b, c, d, a, x4, 0w4096, Word.fromLarge 0wxE7D3FBC8)
      val a = g (a, b, c, d, x9, 0w134217728, Word.fromLarge 0wx21E1CDE6)
      val d = g (d, a, b, c, x14, 0w8388608, Word.fromLarge 0wxC33707D6)
      val c = g (c, d, a, b, x3, 0w262144, Word.fromLarge 0wxF4D50D87)
      val b = g (b, c, d, a, x8, 0w4096, Word.fromLarge 0wx455A14ED)
      val a = g (a, b, c, d, x13, 0w134217728, Word.fromLarge 0wxA9E3E905)
      val d = g (d, a, b, c, x2, 0w8388608, Word.fromLarge 0wxFCEFA3F8)
      val c = g (c, d, a, b, x7, 0w262144, Word.fromLarge 0wx676F02D9)
      val b = g (b, c, d, a, x12, 0w4096, Word.fromLarge 0wx8D2A4C8A)
      val a = h (a, b, c, d, x5, 0w268435456, Word.fromLarge 0wxFFFA3942)
      val d = h (d, a, b, c, x8, 0w2097152, Word.fromLarge 0wx8771F681)
      val c = h (c, d, a, b, x11, 0w65536, Word.fromLarge 0wx6D9D6122)
      val b = h (b, c, d, a, x14, 0w512, Word.fromLarge 0wxFDE5380C)
      val a = h (a, b, c, d, x1, 0w268435456, Word.fromLarge 0wxA4BEEA44)
      val d = h (d, a, b, c, x4, 0w2097152, Word.fromLarge 0wx4BDECFA9)
      val c = h (c, d, a, b, x7, 0w65536, Word.fromLarge 0wxF6BB4B60)
      val b = h (b, c, d, a, x10, 0w512, Word.fromLarge 0wxBEBFBC70)
      val a = h (a, b, c, d, x13, 0w268435456, Word.fromLarge 0wx289B7EC6)
      val d = h (d, a, b, c, x0, 0w2097152, Word.fromLarge 0wxEAA127FA)
      val c = h (c, d, a, b, x3, 0w65536, Word.fromLarge 0wxD4EF3085)
      val b = h (b, c, d, a, x6, 0w512, Word.fromLarge 0wx04881D05)
      val a = h (a, b, c, d, x9, 0w268435456, Word.fromLarge 0wxD9D4D039)
      val d = h (d, a, b, c, x12, 0w2097152, Word.fromLarge 0wxE6DB99E5)
      val c = h (c, d, a, b, x15, 0w65536, Word.fromLarge 0wx1FA27CF8)
      val b = h (b, c, d, a, x2, 0w512, Word.fromLarge 0wxC4AC5665)
      val a = i (a, b, c, d, x0, 0w67108864, Word.fromLarge 0wxF4292244)
      val d = i (d, a, b, c, x7, 0w4194304, Word.fromLarge 0wx432AFF97)
      val c = i (c, d, a, b, x14, 0w131072, Word.fromLarge 0wxAB9423A7)
      val b = i (b, c, d, a, x5, 0w2048, Word.fromLarge 0wxFC93A039)
      val a = i (a, b, c, d, x12, 0w67108864, Word.fromLarge 0wx655B59C3)
      val d = i (d, a, b, c, x3, 0w4194304, Word.fromLarge 0wx8F0CCC92)
      val c = i (c, d, a, b, x10, 0w131072, Word.fromLarge 0wxFFEFF47D)
      val b = i (b, c, d, a, x1, 0w2048, Word.fromLarge 0wx85845DD1)
      val a = i (a, b, c, d, x8, 0w67108864, Word.fromLarge 0wx6FA87E4F)
      val d = i (d, a, b, c, x15, 0w4194304, Word.fromLarge 0wxFE2CE6E0)
      val c = i (c, d, a, b, x6, 0w131072, Word.fromLarge 0wxA3014314)
      val b = i (b, c, d, a, x13, 0w2048, Word.fromLarge 0wx4E0811A1)
      val a = i (a, b, c, d, x4, 0w67108864, Word.fromLarge 0wxF7537E82)
      val d = i (d, a, b, c, x11, 0w4194304, Word.fromLarge 0wxBD3AF235)
      val c = i (c, d, a, b, x2, 0w131072, Word.fromLarge 0wx2AD7D2BB)
      val b = i (b, c, d, a, x9, 0w2048, Word.fromLarge 0wxEB86D391)
    in
      (a0 + a, b0 + b, c0 + c, d0 + d)
    end

  (* `count` blocks of `s`, from `at` on. *)
  fun compressMany (h as (a, b, c, d) : state4, s, at, count) : state4 =
    if Word.wordSize < 63 then
      if count = 0 then h else compressMany (compressStr (h, s, at), s, at + 64, count - 1)
    else
      let
        fun wide x = Word.fromLarge (Word32.toLarge x)
        fun narrow x = Word32.fromLarge (Word.toLarge x)
        fun low x = Word.andb (x, Word.fromLarge 0wxFFFFFFFF)
        fun go (at, count, a, b, c, d) =
          if count = 0 then (narrow a, narrow b, narrow c, narrow d)
          else
            let val (a, b, c, d) = compressWide (s, at, a, b, c, d)
            in go (at + 64, count - 1, low a, low b, low c, low d)
            end
      in
        go (at, count, wide a, wide b, wide c, wide d)
      end

  fun updateString (c as {h, pending, length} : context, s : string) : context =
    let
      val n = String.size s
    in
      if n = 0 then c
      else
        let
          val plen = Word8Vector.length pending
          val newLength = IntInf.+ (length, IntInf.fromInt n)
        in
          if n < 64 - plen then
            {h = h,
             pending = Word8Vector.tabulate (plen + n, fn i =>
               if i < plen then Word8Vector.sub (pending, i)
               else Word8.fromInt (Char.ord (String.sub (s, i - plen)))),
             length = newLength}
          else
            let
              val (h1, pos, rem) =
                if plen = 0 then (h, 0, n)
                else
                  let
                    val take = 64 - plen
                    val block = Byte.bytesToString pending ^ String.substring (s, 0, take)
                  in
                    (compressMany (h, block, 0, 1), take, n - take)
                  end
              val blocks = rem div 64
              val h2 = compressMany (h1, s, pos, blocks)
              val tailStart = pos + 64 * blocks
              val tailLen = rem - 64 * blocks
              val pending' =
                if tailLen = 0 then emptyBytes
                else Word8Vector.tabulate (tailLen, fn i => Word8.fromInt (Char.ord (String.sub (s, tailStart + i))))
            in
              {h = h2, pending = pending', length = newLength}
            end
        end
    end

  fun updateSlice (c : context, sl : Word8VectorSlice.slice) : context =
    updateString (c, Byte.unpackStringVec sl)

  fun update (c : context, v : Word8Vector.vector) : context = updateString (c, Byte.bytesToString v)

  fun lengthBytesLE (len : IntInf.int) : Word8Vector.vector =
    let
      val bits = IntInf.* (len, i8)
      fun collect (0, _, acc) = Word8Vector.fromList (List.rev acc)
        | collect (m, x, acc) =
            let
              val q = IntInf.div (x, i256)
              val r = IntInf.toInt (IntInf.mod (x, i256))
            in
              collect (m - 1, q, Word8.fromInt r :: acc)
            end
    in
      collect (8, bits, [])
    end

  (* the padding: 0x80, zeros, and the length in bits as 64 little-endian bits *)
  fun finishState (c as {length, ...} : context) : state4 =
    let
      val rem = IntInf.toInt (IntInf.mod (length, i64))
      val zeros = (55 - rem) mod 64
      val lenBytes = lengthBytesLE length
      val padLen = 1 + zeros + 8
      val pad = Word8Vector.tabulate (padLen, fn i =>
        if i = 0 then 0wx80
        else if i <= zeros then 0w0
        else Word8Vector.sub (lenBytes, i - 1 - zeros))
      val {h, ...} = update (c, pad)
    in
      h
    end

  fun finish (c : context) : Word8Vector.vector =
    let
      val (a, b, cv, d) = finishState c
    in
      Word8Vector.tabulate (16, fn i =>
        let
          val w = case i div 4 of 0 => a | 1 => b | 2 => cv | _ => d
          val sh = Word.fromInt ((i mod 4) * 8)
        in
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
        end)
    end

  fun finishHex (c : context) : string = DigestUtil.toHex (finish c)

  fun digest (v : Word8Vector.vector) : Word8Vector.vector = finish (update (empty, v))
  fun digestSlice (sl : Word8VectorSlice.slice) : Word8Vector.vector = finish (updateSlice (empty, sl))
  fun digestString (s : string) : Word8Vector.vector = finish (updateString (empty, s))
  fun digestHex (v : Word8Vector.vector) : string = DigestUtil.toHex (digest v)
end
