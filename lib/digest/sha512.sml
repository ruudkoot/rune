(* Sha512 and Sha384: SHA-512 and SHA-384 of FIPS 180-4, on Word64.
   All 64-bit constants are parsed at runtime via `fromHex64` so 32-bit
   SML/NJ 110.99.9 does not corrupt bits 30-31 during literal folding. *)

structure Sha512Core =
struct
  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => 0w0

  type context = {h : Word64.word vector, pending : Word8Vector.vector, length : IntInf.int}

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val i8 : IntInf.int = IntInf.fromInt 8
  val i128 : IntInf.int = IntInf.fromInt 128
  val i256 : IntInf.int = IntInf.fromInt 256

  val k : Word64.word vector = Vector.fromList (List.map fromHex64 [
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
  fun rotr (x, n) = orb (Word64.>> (x, Word.fromInt n), Word64.<< (x, Word.fromInt (64 - n)))
  fun shr (x, n) = Word64.>> (x, Word.fromInt n)

  fun packBe64 (b0, b1, b2, b3, b4, b5, b6, b7) =
    orb (orb (orb (Word64.<< (b0, 0w56), Word64.<< (b1, 0w48)),
              orb (Word64.<< (b2, 0w40), Word64.<< (b3, 0w32))),
         orb (orb (Word64.<< (b4, 0w24), Word64.<< (b5, 0w16)),
              orb (Word64.<< (b6, 0w8), b7)))

  fun compressWords (h : Word64.word vector, w : Word64.word array) =
    let
      fun expand t =
        if t = 80 then ()
        else
          let
            val x = Array.sub (w, t - 15)
            val y = Array.sub (w, t - 2)
            val s0 = xorb (xorb (rotr (x, 1), rotr (x, 8)), shr (x, 7))
            val s1 = xorb (xorb (rotr (y, 19), rotr (y, 61)), shr (y, 6))
          in
            Array.update (w, t, Array.sub (w, t - 16) ++ s0 ++ Array.sub (w, t - 7) ++ s1);
            expand (t + 1)
          end
      val () = expand 16
      fun round (t, a, b, c, d, e, f, g, hh) =
        if t = 80 then (a, b, c, d, e, f, g, hh)
        else
          let
            val s1 = xorb (xorb (rotr (e, 14), rotr (e, 18)), rotr (e, 41))
            val ch = xorb (andb (e, f), andb (notb e, g))
            val t1 = hh ++ s1 ++ ch ++ Vector.sub (k, t) ++ Array.sub (w, t)
            val s0 = xorb (xorb (rotr (a, 28), rotr (a, 34)), rotr (a, 39))
            val maj = xorb (xorb (andb (a, b), andb (a, c)), andb (b, c))
            val t2 = s0 ++ maj
          in
            round (t + 1, t1 ++ t2, a, b, c, d ++ t1, e, f, g)
          end
      fun hv j = Vector.sub (h, j)
      val (a, b, c, d, e, f, g, hh) = round (0, hv 0, hv 1, hv 2, hv 3, hv 4, hv 5, hv 6, hv 7)
    in
      Vector.fromList [hv 0 ++ a, hv 1 ++ b, hv 2 ++ c, hv 3 ++ d, hv 4 ++ e, hv 5 ++ f, hv 6 ++ g, hv 7 ++ hh]
    end

  fun compressVec (h : Word64.word vector, v : Word8Vector.vector, off : int) =
    let
      val w = Array.array (80, 0w0 : Word64.word)
      fun byte j = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + j)))
      fun load t =
        if t = 16 then ()
        else
          let val p = 8 * t
          in
            Array.update (w, t, packBe64 (byte p, byte (p + 1), byte (p + 2), byte (p + 3),
                                          byte (p + 4), byte (p + 5), byte (p + 6), byte (p + 7)));
            load (t + 1)
          end
    in
      load 0;
      compressWords (h, w)
    end

  fun compressStr (h : Word64.word vector, s : string, off : int) =
    let
      val w = Array.array (80, 0w0 : Word64.word)
      fun byte j = Word64.fromInt (Char.ord (String.sub (s, off + j)))
      fun load t =
        if t = 16 then ()
        else
          let val p = 8 * t
          in
            Array.update (w, t, packBe64 (byte p, byte (p + 1), byte (p + 2), byte (p + 3),
                                          byte (p + 4), byte (p + 5), byte (p + 6), byte (p + 7)));
            load (t + 1)
          end
    in
      load 0;
      compressWords (h, w)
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
          if n < 128 - plen then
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
                    val take = 128 - plen
                    val blk = Word8Vector.tabulate (128, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8Vector.sub (v, start + i - plen))
                  in
                    (compressVec (h, blk, 0), start + take, n - take)
                  end
              val blocks = rem div 128
              fun go (j, hh) =
                if j = blocks then hh
                else go (j + 1, compressVec (hh, v, pos + 128 * j))
              val h2 = go (0, h1)
              val tailStart = pos + 128 * blocks
              val tailLen = rem - 128 * blocks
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
          if n < 128 - plen then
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
                    val take = 128 - plen
                    val blk = Word8Vector.tabulate (128, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8.fromInt (Char.ord (String.sub (s, i - plen))))
                  in
                    (compressVec (h, blk, 0), take, n - take)
                  end
              val blocks = rem div 128
              fun go (j, hh) =
                if j = blocks then hh
                else go (j + 1, compressStr (hh, s, pos + 128 * j))
              val h2 = go (0, h1)
              val tailStart = pos + 128 * blocks
              val tailLen = rem - 128 * blocks
              val pending' =
                if tailLen = 0 then emptyBytes
                else Word8Vector.tabulate (tailLen, fn i => Word8.fromInt (Char.ord (String.sub (s, tailStart + i))))
            in
              {h = h2, pending = pending', length = newLength}
            end
        end
    end

  fun finishWords ({h, pending, length} : context) : Word64.word vector =
    let
      val bits = IntInf.* (length, i8)
      val zeros = IntInf.toInt (IntInf.mod (IntInf.- (IntInf.fromInt 111, IntInf.mod (length, i128)) + i128, i128))
      fun lenByte i =
        let
          fun shift (0, v) = v
            | shift (k, v) = shift (k - 1, IntInf.div (v, i256))
        in
          Word8.fromInt (IntInf.toInt (IntInf.mod (shift (15 - i, bits), i256)))
        end
      val pad = Word8Vector.tabulate (1 + zeros + 16, fn i =>
        if i = 0 then 0wx80
        else if i <= zeros then 0w0
        else lenByte (i - 1 - zeros))
      val final = Word8Vector.concat [pending, pad]
      val blocks = Word8Vector.length final div 128
      fun go (j, hh) =
        if j = blocks then hh
        else go (j + 1, compressVec (hh, final, 128 * j))
    in
      go (0, h)
    end

  fun finishBytesLen (outLen : int) (c : context) : Word8Vector.vector =
    let
      val out = finishWords c
    in
      Word8Vector.tabulate (outLen, fn i =>
        let
          val w = Vector.sub (out, i div 8)
          val shift = Word.fromInt (56 - 8 * (i mod 8))
        in
          Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wxFF)))
        end)
    end

  fun finishStrLen (outLen : int) (c : context) : string =
    let
      val out = finishWords c
    in
      CharVector.tabulate (outLen, fn i =>
        let
          val w = Vector.sub (out, i div 8)
          val shift = Word.fromInt (56 - 8 * (i mod 8))
        in
          Char.chr (Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wxFF)))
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
    {h = Vector.fromList (List.map Sha512Core.fromHex64 [
       "6a09e667f3bcc908", "bb67ae8584caa73b", "3c6ef372fe94f82b", "a54ff53a5f1d36f1",
       "510e527fade682d1", "9b05688c2b3e6c1f", "1f83d9abfb41bd6b", "5be0cd19137e2179"]),
     pending = Sha512Core.emptyBytes,
     length = IntInf.fromInt 0}

  val update = Sha512Core.update
  val updateBytes = Sha512Core.updateBytes
  val updateSlice = Sha512Core.updateSlice
  val finish = Sha512Core.finishStrLen 64
  val finishBytes = Sha512Core.finishBytesLen 64
  fun digest s = finish (update (empty, s))
  fun digestBytes v = finishBytes (updateBytes (empty, v))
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
    {h = Vector.fromList (List.map Sha512Core.fromHex64 [
       "cbbb9d5dc1059ed8", "629a292a367cd507", "9159015a3070dd17", "152fecd8f70e5939",
       "67332667ffc00b31", "8eb44a8768581511", "db0c2e0d64f98fa7", "47b5481dbefa4fa4"]),
     pending = Sha512Core.emptyBytes,
     length = IntInf.fromInt 0}

  val update = Sha512Core.update
  val updateBytes = Sha512Core.updateBytes
  val updateSlice = Sha512Core.updateSlice
  val finish = Sha512Core.finishStrLen 48
  val finishBytes = Sha512Core.finishBytesLen 48
  fun digest s = finish (update (empty, s))
  fun digestBytes v = finishBytes (updateBytes (empty, v))
end
