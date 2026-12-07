(* Pure Standard ML RFC 1321 MD5 message-digest algorithm for ICC.1:2022-05
   section 7.2.18 Profile ID computation. *)
structure IccMd5 =
struct
  val w32 = Word32.fromInt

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

  fun rotl (x : Word32.word, s : Word.word) : Word32.word =
    Word32.orb (Word32.<< (x, s), Word32.>> (x, 0w32 - s))

  fun packLe32 (b0, b1, b2, b3) : Word32.word =
    Word32.orb (
      Word32.orb (w32 (Word8.toInt b0),
                  Word32.<< (w32 (Word8.toInt b1), 0w8)),
      Word32.orb (Word32.<< (w32 (Word8.toInt b2), 0w16),
                  Word32.<< (w32 (Word8.toInt b3), 0w24)))

  fun compressBlock (m : Word32.word vector, (a0, b0, c0, d0)) =
    let
      fun step (i, a, b, c, d) =
        if i = 64 then
          (Word32.+ (a0, a), Word32.+ (b0, b), Word32.+ (c0, c), Word32.+ (d0, d))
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
    in
      step (0, a0, b0, c0, d0)
    end

  fun computeIndexed (len : int, byteAt : int -> Word8.word) : Word8Vector.vector =
    let
      (* Padded length: len + 1 (0x80) + zeros + 8 (64-bit bit length), multiple of 64. *)
      val rem = (len + 9) mod 64
      val padZeros = if rem = 0 then 0 else 64 - rem
      val totalLen = len + 1 + padZeros + 8
      val lenW = w32 len
      val bitLo = Word32.<< (lenW, 0w3)
      val bitHi = Word32.>> (lenW, 0w29)
      val lenPos = totalLen - 8

      fun paddedByte i =
        if i < len then byteAt i
        else if i = len then 0wx80
        else if i < lenPos then 0w0
        else
          let
            val k = i - lenPos
            val w = if k < 4 then bitLo else bitHi
            val sh = Word.fromInt ((k mod 4) * 8)
          in
            Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
          end

      fun runBlocks (off, state) =
        if off >= totalLen then state
        else
          let
            val m = Vector.tabulate (16, fn j =>
              let val p = off + j * 4
              in packLe32 (paddedByte p, paddedByte (p + 1),
                           paddedByte (p + 2), paddedByte (p + 3))
              end)
          in
            runBlocks (off + 64, compressBlock (m, state))
          end

      val (a, b, c, d) =
        runBlocks (0, (0wx67452301, 0wxEFCDAB89, 0wx98BADCFE, 0wx10325476))

      fun outByte i =
        let
          val w = case i div 4 of 0 => a | 1 => b | 2 => c | _ => d
          val sh = Word.fromInt ((i mod 4) * 8)
        in
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
        end
    in
      Word8Vector.tabulate (16, outByte)
    end

  fun compute (v : Word8Vector.vector) : Word8Vector.vector =
    computeIndexed (Word8Vector.length v, fn i => Word8Vector.sub (v, i))

  (* ICC.1:2022-05 section 7.2.18: zero header bytes 44..47 (profile flags),
     64..67 (rendering intent), and 84..99 (profile ID) during MD5 computation. *)
  fun computeProfileId (v : Word8Vector.vector) : Word8Vector.vector =
    computeIndexed (Word8Vector.length v, fn i =>
      if (i >= 44 andalso i < 48)
         orelse (i >= 64 andalso i < 68)
         orelse (i >= 84 andalso i < 100)
      then 0w0
      else Word8Vector.sub (v, i))

  fun toHex (v : Word8Vector.vector) : string =
    let
      val digits = "0123456789abcdef"
      val n = Word8Vector.length v
      fun ch i =
        let
          val b = Word8.toInt (Word8Vector.sub (v, i div 2))
          val nib = if i mod 2 = 0 then b div 16 else b mod 16
        in
          String.sub (digits, nib)
        end
    in
      CharVector.tabulate (n * 2, ch)
    end
end
