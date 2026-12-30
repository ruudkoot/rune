(* Md5: MD5 of RFC 1321, on Word32.

   Implements: DIGEST *)
structure Md5 :> DIGEST =
struct
  val name = "MD5"
  val size = 16
  val blockSize = 64

  type state4 = Word32.word * Word32.word * Word32.word * Word32.word
  type context = {h : state4, pending : string, byteLen : Word64.word}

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
     pending = "",
     byteLen = 0w0}

  fun rotl (x : Word32.word, s : Word.word) : Word32.word =
    Word32.orb (Word32.<< (x, s), Word32.>> (x, Word.- (0w32, s)))

  fun packLe32 (b0, b1, b2, b3) : Word32.word =
    Word32.orb (
      Word32.orb (b0, Word32.<< (b1, 0w8)),
      Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24)))

  fun compressBlock ((a0, b0, c0, d0) : state4, m : Word32.word array, s : string, off : int) : state4 =
    let
      fun load j =
        if j = 16 then ()
        else
          let
            val p = off + 4 * j
            val w0 = Word32.fromInt (Char.ord (String.sub (s, p)))
            val w1 = Word32.fromInt (Char.ord (String.sub (s, p + 1)))
            val w2 = Word32.fromInt (Char.ord (String.sub (s, p + 2)))
            val w3 = Word32.fromInt (Char.ord (String.sub (s, p + 3)))
          in
            Array.update (m, j, packLe32 (w0, w1, w2, w3));
            load (j + 1)
          end
      val () = load 0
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
                                Word32.+ (Vector.sub (kTable, i), Array.sub (m, g)))
            val b' = Word32.+ (b, rotl (tmp, Vector.sub (sTable, i)))
          in
            step (i + 1, d, b', b, c)
          end
      val (a, b, c, d) = step (0, a0, b0, c0, d0)
    in
      (Word32.+ (a0, a), Word32.+ (b0, b), Word32.+ (c0, c), Word32.+ (d0, d))
    end

  fun updateSubstr (c as {h, pending, byteLen} : context, s : string, start : int, n : int) : context =
    if n = 0 then c
    else
      let
        val plen = String.size pending
        val newLen = Word64.+ (byteLen, Word64.fromInt n)
      in
        if n < 64 - plen then
          let
            val chunk =
              if start = 0 andalso n = String.size s then s
              else String.substring (s, start, n)
          in
            {h = h,
             pending = if plen = 0 then chunk else pending ^ chunk,
             byteLen = newLen}
          end
        else
          let
            val m = Array.array (16, 0w0 : Word32.word)
            val (h1, pos, rem) =
              if plen = 0 then (h, start, n)
              else
                let
                  val take = 64 - plen
                  val blk = pending ^ String.substring (s, start, take)
                in
                  (compressBlock (h, m, blk, 0), start + take, n - take)
                end
            val blocks = rem div 64
            val limit = pos + 64 * blocks
            fun go (off, hh) =
              if off = limit then hh
              else go (off + 64, compressBlock (hh, m, s, off))
            val h2 = go (pos, h1)
            val tailLen = rem - 64 * blocks
            val pending' =
              if tailLen = 0 then ""
              else String.substring (s, limit, tailLen)
          in
            {h = h2, pending = pending', byteLen = newLen}
          end
      end

  fun updateSlice (c : context, sl : Word8VectorSlice.slice) : context =
    let
      val (v, start, n) = Word8VectorSlice.base sl
    in
      updateSubstr (c, Byte.bytesToString v, start, n)
    end

  fun update (c : context, v : Word8Vector.vector) : context =
    let
      val s = Byte.bytesToString v
    in
      updateSubstr (c, s, 0, String.size s)
    end

  fun updateString (c : context, s : string) : context =
    updateSubstr (c, s, 0, String.size s)

  (* Padding: 0x80, zeros, and the length in bits as 64 little-endian bits. *)
  fun finishState ({h, pending, byteLen} : context) : state4 =
    let
      val plen = String.size pending
      val finalLen = if plen < 56 then 64 else 128
      val bits = Word64.<< (byteLen, 0w3)
      val lenOff = finalLen - 8
      val finalBlk = CharVector.tabulate (finalLen, fn i =>
        if i < plen then String.sub (pending, i)
        else if i = plen then Char.chr 0x80
        else if i < lenOff then #"\000"
        else
          let
            val k = i - lenOff
            val sh = Word.fromInt (8 * k)
          in
            Char.chr (Word64.toInt (Word64.andb (Word64.>> (bits, sh), 0wxFF)))
          end)
      val m = Array.array (16, 0w0 : Word32.word)
      val h1 = compressBlock (h, m, finalBlk, 0)
    in
      if finalLen = 64 then h1
      else compressBlock (h1, m, finalBlk, 64)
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
