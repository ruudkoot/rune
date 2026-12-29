(* Sha512 and Sha384: SHA-512 and SHA-384 of FIPS 180-4, on Word64.
   All 64-bit constants are parsed at runtime via `fromHex64` so 32-bit
   SML/NJ 110.99.9 does not corrupt bits 30-31 during literal folding. *)

structure Sha512Core =
struct
  type state8 =
    Word64.word * Word64.word * Word64.word * Word64.word *
    Word64.word * Word64.word * Word64.word * Word64.word
  type context = {h : state8, pending : string, bytesLo : Word64.word, bytesHi : Word64.word}

  val k : Word64.word vector = Vector.fromList (List.map DigestUtil.fromHex64 [
    "428a2f98d728ae22", "7137449123ef65cd", "b5c0fbcfec4d3b2f", "e9b5dba58189dbbc",
    "3956c25bf348b538", "59f111f1b605d019", "923f82a4af194f9b", "ab1c5ed5da6d8118",
    "d807aa98a3030242", "12835b0145706fbe", "243185be4ee4b28c", "550c7dc3d5ffb4e2",
    "72be5d74f27b896f", "80deb1fe3b1696b1", "9bdc06a725c71235", "c19bf174cf692694",
    "e49b69c19ef14ad2", "efbe4786384f25e3", "0fc19dc68b8cd5b5", "240ca1cc77ac9c65",
    "2de92c6f592b0275", "4a7484aa6ea6e483", "5cb0a9dcbd41fbd4", "76f988da831153b5",
    "983e5152ee66dfab", "a831c66d2db43210", "b00327c898fb213f", "bf597fc7beef0ee4",
    "c6e00bf33da88fc2", "d5a79147930aa725", "06ca6351e003826f", "142929670a0e6e70",
    "27b70a8546d22ffc", "2e1b21385c26c926", "4d2c6dfc5ac42aed", "53380d139d95b3df",
    "650a73548baf63de", "766a0abb3c77b2a8", "81c2c92e47edaee6", "92722c851482353b",
    "a2bfe8a14cf10364", "a81a664bbc423001", "c24b8b70d0f89791", "c76c51a30654be30",
    "d192e819d6ef5218", "d69906245565a910", "f40e35855771202a", "106aa07032bbd1b8",
    "19a4c116b8d2d0c8", "1e376c085141ab53", "2748774cdf8eeb99", "34b0bcb5e19b48a8",
    "391c0cb3c5c95a63", "4ed8aa4ae3418acb", "5b9cca4f7763e373", "682e6ff3d6b2b8a3",
    "748f82ee5defb2fc", "78a5636f43172f60", "84c87814a1f0ab72", "8cc702081a6439ec",
    "90befffa23631e28", "a4506cebde82bde9", "bef9a3f7b2c67915", "c67178f2e372532b",
    "ca273eceea26619c", "d186b8c721c0c207", "eada7dd6cde0eb1e", "f57d4f7fee6ed178",
    "06f067aa72176fba", "0a637dc5a2c898a6", "113f9804bef90dae", "1b710b35131c471b",
    "28db77f523047d84", "32caab7b40c72493", "3c9ebe0a15c9bebc", "431d67c49c100d4c",
    "4cc5d4becb3e42b6", "597f299cfc657e2a", "5fcb6fab3ad6faec", "6c44198c4a475817"])

  infix 6 ++
  fun a ++ b = Word64.+ (a, b)
  val andb = Word64.andb
  val orb = Word64.orb
  val xorb = Word64.xorb
  val notb = Word64.notb
  fun rotr (x, s, rs) = orb (Word64.>> (x, s), Word64.<< (x, rs))

  fun packBe64 (b0, b1, b2, b3, b4, b5, b6, b7) =
    orb (orb (orb (Word64.<< (b0, 0w56), Word64.<< (b1, 0w48)),
              orb (Word64.<< (b2, 0w40), Word64.<< (b3, 0w32))),
         orb (orb (Word64.<< (b4, 0w24), Word64.<< (b5, 0w16)),
              orb (Word64.<< (b6, 0w8), b7)))

  fun compressBlock ((h0, h1, h2, h3, h4, h5, h6, h7) : state8, w : Word64.word array, s : string, off : int) : state8 =
    let
      fun load t =
        if t = 16 then ()
        else
          let
            val p = off + 8 * t
            fun byte j = Word64.fromInt (Char.ord (String.sub (s, p + j)))
          in
            Array.update (w, t, packBe64 (byte 0, byte 1, byte 2, byte 3,
                                          byte 4, byte 5, byte 6, byte 7));
            load (t + 1)
          end
      val () = load 0
      fun expand t =
        if t = 80 then ()
        else
          let
            val x = Array.sub (w, t - 15)
            val y = Array.sub (w, t - 2)
            val s0 = xorb (xorb (rotr (x, 0w1, 0w63), rotr (x, 0w8, 0w56)), Word64.>> (x, 0w7))
            val s1 = xorb (xorb (rotr (y, 0w19, 0w45), rotr (y, 0w61, 0w3)), Word64.>> (y, 0w6))
          in
            Array.update (w, t, Array.sub (w, t - 16) ++ s0 ++ Array.sub (w, t - 7) ++ s1);
            expand (t + 1)
          end
      val () = expand 16
      fun round (t, a, b, c, d, e, f, g, hh) =
        if t = 80 then (a, b, c, d, e, f, g, hh)
        else
          let
            val s1 = xorb (xorb (rotr (e, 0w14, 0w50), rotr (e, 0w18, 0w46)), rotr (e, 0w41, 0w23))
            val ch = xorb (andb (e, f), andb (notb e, g))
            val t1 = hh ++ s1 ++ ch ++ Vector.sub (k, t) ++ Array.sub (w, t)
            val s0 = xorb (xorb (rotr (a, 0w28, 0w36), rotr (a, 0w34, 0w30)), rotr (a, 0w39, 0w25))
            val maj = xorb (xorb (andb (a, b), andb (a, c)), andb (b, c))
            val t2 = s0 ++ maj
          in
            round (t + 1, t1 ++ t2, a, b, c, d ++ t1, e, f, g)
          end
      val (a, b, c, d, e, f, g, hh) = round (0, h0, h1, h2, h3, h4, h5, h6, h7)
    in
      (h0 ++ a, h1 ++ b, h2 ++ c, h3 ++ d, h4 ++ e, h5 ++ f, h6 ++ g, h7 ++ hh)
    end

  fun updateSubstr (c as {h, pending, bytesLo, bytesHi} : context, s : string, start : int, n : int) : context =
    if n = 0 then c
    else
      let
        val plen = String.size pending
        val newLo = Word64.+ (bytesLo, Word64.fromInt n)
        val newHi = if Word64.< (newLo, bytesLo) then Word64.+ (bytesHi, 0w1) else bytesHi
      in
        if n < 128 - plen then
          let
            val chunk =
              if start = 0 andalso n = String.size s then s
              else String.substring (s, start, n)
          in
            {h = h,
             pending = if plen = 0 then chunk else pending ^ chunk,
             bytesLo = newLo,
             bytesHi = newHi}
          end
        else
          let
            val w = Array.array (80, 0w0 : Word64.word)
            val (h1, pos, rem) =
              if plen = 0 then (h, start, n)
              else
                let
                  val take = 128 - plen
                  val blk = pending ^ String.substring (s, start, take)
                in
                  (compressBlock (h, w, blk, 0), start + take, n - take)
                end
            val blocks = rem div 128
            val limit = pos + 128 * blocks
            fun go (off, hh) =
              if off = limit then hh
              else go (off + 128, compressBlock (hh, w, s, off))
            val h2 = go (pos, h1)
            val tailLen = rem - 128 * blocks
            val pending' =
              if tailLen = 0 then ""
              else String.substring (s, limit, tailLen)
          in
            {h = h2, pending = pending', bytesLo = newLo, bytesHi = newHi}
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

  fun finishState ({h, pending, bytesLo, bytesHi} : context) : state8 =
    let
      val plen = String.size pending
      val finalLen = if plen < 112 then 128 else 256
      val bitsLo = Word64.<< (bytesLo, 0w3)
      val bitsHi = Word64.orb (Word64.<< (bytesHi, 0w3), Word64.>> (bytesLo, 0w61))
      val lenOff = finalLen - 16
      val finalBlk = CharVector.tabulate (finalLen, fn i =>
        if i < plen then String.sub (pending, i)
        else if i = plen then Char.chr 0x80
        else if i < lenOff then #"\000"
        else
          let
            val kIdx = i - lenOff
            val wordVal = if kIdx < 8 then bitsHi else bitsLo
            val byteIdx = if kIdx < 8 then kIdx else kIdx - 8
            val sh = Word.fromInt (56 - 8 * byteIdx)
          in
            Char.chr (Word64.toInt (Word64.andb (Word64.>> (wordVal, sh), 0wxFF)))
          end)
      val w = Array.array (80, 0w0 : Word64.word)
      val h1 = compressBlock (h, w, finalBlk, 0)
    in
      if finalLen = 128 then h1
      else compressBlock (h1, w, finalBlk, 128)
    end

  fun finishBytesLen (outLen : int) (c : context) : Word8Vector.vector =
    let
      val (h0, h1, h2, h3, h4, h5, h6, h7) = finishState c
    in
      Word8Vector.tabulate (outLen, fn i =>
        let
          val w =
            case i div 8 of
              0 => h0
            | 1 => h1
            | 2 => h2
            | 3 => h3
            | 4 => h4
            | 5 => h5
            | 6 => h6
            | _ => h7
          val shift = Word.fromInt (56 - 8 * (i mod 8))
        in
          Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wxFF)))
        end)
    end
end

(* Sha512: SHA-512 of FIPS 180-4, on Word64.

   Implements: DIGEST *)
structure Sha512 :> DIGEST =
struct
  val name = "SHA-512"
  val size = 64
  val blockSize = 128

  type context = Sha512Core.context

  val empty : context =
    {h = (DigestUtil.fromHex64 "6a09e667f3bcc908",
          DigestUtil.fromHex64 "bb67ae8584caa73b",
          DigestUtil.fromHex64 "3c6ef372fe94f82b",
          DigestUtil.fromHex64 "a54ff53a5f1d36f1",
          DigestUtil.fromHex64 "510e527fade682d1",
          DigestUtil.fromHex64 "9b05688c2b3e6c1f",
          DigestUtil.fromHex64 "1f83d9abfb41bd6b",
          DigestUtil.fromHex64 "5be0cd19137e2179"),
     pending = "",
     bytesLo = 0w0,
     bytesHi = 0w0}

  val update = Sha512Core.update
  val updateSlice = Sha512Core.updateSlice
  val updateString = Sha512Core.updateString
  val finish = Sha512Core.finishBytesLen 64
  fun finishHex c = DigestUtil.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Sha384: SHA-384 of FIPS 180-4, on Word64.

   Implements: DIGEST *)
structure Sha384 :> DIGEST =
struct
  val name = "SHA-384"
  val size = 48
  val blockSize = 128

  type context = Sha512Core.context

  val empty : context =
    {h = (DigestUtil.fromHex64 "cbbb9d5dc1059ed8",
          DigestUtil.fromHex64 "629a292a367cd507",
          DigestUtil.fromHex64 "9159015a3070dd17",
          DigestUtil.fromHex64 "152fecd8f70e5939",
          DigestUtil.fromHex64 "67332667ffc00b31",
          DigestUtil.fromHex64 "8eb44a8768581511",
          DigestUtil.fromHex64 "db0c2e0d64f98fa7",
          DigestUtil.fromHex64 "47b5481dbefa4fa4"),
     pending = "",
     bytesLo = 0w0,
     bytesHi = 0w0}

  val update = Sha512Core.update
  val updateSlice = Sha512Core.updateSlice
  val updateString = Sha512Core.updateString
  val finish = Sha512Core.finishBytesLen 48
  fun finishHex c = DigestUtil.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end
