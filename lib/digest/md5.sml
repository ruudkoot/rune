(* Md5: MD5 of RFC 1321, on Word32.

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

  fun compressVec (h : state4, v : Word8Vector.vector, off : int) : state4 =
    let
      fun byte j = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + j)))
      val m = Vector.tabulate (16, fn j =>
        let val p = j * 4
        in packLe32 (byte p, byte (p + 1), byte (p + 2), byte (p + 3)) end)
    in
      compressWords (h, m)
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

  fun updateSlice (c as {h, pending, length} : context, sl : Word8VectorSlice.slice) : context =
    let
      val (v, start, n) = Word8VectorSlice.base sl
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
               else Word8Vector.sub (v, start + i - plen)),
             length = newLength}
          else
            let
              val (h1, pos, rem) =
                if plen = 0 then (h, start, n)
                else
                  let
                    val take = 64 - plen
                    val blk = Word8Vector.tabulate (64, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8Vector.sub (v, start + i - plen))
                  in
                    (compressVec (h, blk, 0), start + take, n - take)
                  end
              val blocks = rem div 64
              fun go (j, hh) =
                if j = blocks then hh
                else go (j + 1, compressVec (hh, v, pos + 64 * j))
              val h2 = go (0, h1)
              val tailStart = pos + 64 * blocks
              val tailLen = rem - 64 * blocks
              val pending' =
                if tailLen = 0 then emptyBytes
                else Word8Vector.tabulate (tailLen, fn i => Word8Vector.sub (v, tailStart + i))
            in
              {h = h2, pending = pending', length = newLength}
            end
        end
    end

  fun updateBytes (c : context, v : Word8Vector.vector) : context =
    updateSlice (c, Word8VectorSlice.full v)

  fun update (c as {h, pending, length} : context, s : string) : context =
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
                    val blk = Word8Vector.tabulate (64, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8.fromInt (Char.ord (String.sub (s, i - plen))))
                  in
                    (compressVec (h, blk, 0), take, n - take)
                  end
              val blocks = rem div 64
              fun go (j, hh) =
                if j = blocks then hh
                else go (j + 1, compressStr (hh, s, pos + 64 * j))
              val h2 = go (0, h1)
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
      val {h, ...} = updateBytes (c, pad)
    in
      h
    end

  fun finishBytes (c : context) : Word8Vector.vector =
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

  fun finish (c : context) : string =
    let
      val (a, b, cv, d) = finishState c
    in
      CharVector.tabulate (16, fn i =>
        let
          val w = case i div 4 of 0 => a | 1 => b | 2 => cv | _ => d
          val sh = Word.fromInt ((i mod 4) * 8)
        in
          Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
        end)
    end

  fun digest s = finish (update (empty, s))
  fun digestBytes v = finishBytes (updateBytes (empty, v))
end
