(* Sha1: SHA-1 of FIPS 180-4, on Word32.

   Implements: DIGEST *)
structure Sha1 :> DIGEST =
struct
  val name = "SHA-1"
  val size = 20
  val blockSize = 64

  type context = {h : Word32.word vector, pending : Word8Vector.vector, length : IntInf.int}

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val i8 : IntInf.int = IntInf.fromInt 8
  val i64 : IntInf.int = IntInf.fromInt 64
  val i256 : IntInf.int = IntInf.fromInt 256

  val empty : context =
    {h = Vector.fromList [0wx67452301, 0wxefcdab89, 0wx98badcfe, 0wx10325476, 0wxc3d2e1f0],
     pending = emptyBytes,
     length = IntInf.fromInt 0}

  infix 6 ++
  fun a ++ b = Word32.+ (a, b)
  val andb = Word32.andb
  val orb = Word32.orb
  val xorb = Word32.xorb
  val notb = Word32.notb
  fun rotl (x, n) = orb (Word32.<< (x, Word.fromInt n), Word32.>> (x, Word.fromInt (32 - n)))

  fun packBe32 (b0, b1, b2, b3) =
    orb (orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
         orb (Word32.<< (b2, 0w8), b3))

  fun compressWords (h : Word32.word vector, w : Word32.word array) =
    let
      fun expand t =
        if t = 80 then ()
        else
          let
            val x = xorb (xorb (Array.sub (w, t - 3), Array.sub (w, t - 8)),
                          xorb (Array.sub (w, t - 14), Array.sub (w, t - 16)))
          in
            Array.update (w, t, rotl (x, 1));
            expand (t + 1)
          end
      val () = expand 16
      fun round (t, a, b, c, d, e) =
        if t = 80 then (a, b, c, d, e)
        else
          let
            val (f, k) =
              if t < 20 then (xorb (andb (b, c), andb (notb b, d)), 0wx5a827999 : Word32.word)
              else if t < 40 then (xorb (xorb (b, c), d), 0wx6ed9eba1)
              else if t < 60 then (xorb (xorb (andb (b, c), andb (b, d)), andb (c, d)), 0wx8f1bbcdc)
              else (xorb (xorb (b, c), d), 0wxca62c1d6)
            val tmp = rotl (a, 5) ++ f ++ e ++ k ++ Array.sub (w, t)
          in
            round (t + 1, tmp, a, rotl (b, 30), c, d)
          end
      fun hv j = Vector.sub (h, j)
      val (a, b, c, d, e) = round (0, hv 0, hv 1, hv 2, hv 3, hv 4)
    in
      Vector.fromList [hv 0 ++ a, hv 1 ++ b, hv 2 ++ c, hv 3 ++ d, hv 4 ++ e]
    end

  fun compressVec (h : Word32.word vector, v : Word8Vector.vector, off : int) =
    let
      val w = Array.array (80, 0w0 : Word32.word)
      fun byte j = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + j)))
      fun load t =
        if t = 16 then ()
        else
          (Array.update (w, t, packBe32 (byte (4 * t), byte (4 * t + 1), byte (4 * t + 2), byte (4 * t + 3)));
           load (t + 1))
    in
      load 0;
      compressWords (h, w)
    end

  fun compressStr (h : Word32.word vector, s : string, off : int) =
    let
      val w = Array.array (80, 0w0 : Word32.word)
      fun byte j = Word32.fromInt (Char.ord (String.sub (s, off + j)))
      fun load t =
        if t = 16 then ()
        else
          (Array.update (w, t, packBe32 (byte (4 * t), byte (4 * t + 1), byte (4 * t + 2), byte (4 * t + 3)));
           load (t + 1))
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

  fun finishWords ({h, pending, length} : context) : Word32.word vector =
    let
      val bits = IntInf.* (length, i8)
      val zeros = IntInf.toInt (IntInf.mod (IntInf.- (IntInf.fromInt 55, IntInf.mod (length, i64)) + i64, i64))
      fun lenByte i =
        let
          fun shift (0, v) = v
            | shift (k, v) = shift (k - 1, IntInf.div (v, i256))
        in
          Word8.fromInt (IntInf.toInt (IntInf.mod (shift (7 - i, bits), i256)))
        end
      val pad = Word8Vector.tabulate (1 + zeros + 8, fn i =>
        if i = 0 then 0wx80
        else if i <= zeros then 0w0
        else lenByte (i - 1 - zeros))
      val final = Word8Vector.concat [pending, pad]
      val blocks = Word8Vector.length final div 64
      fun go (j, hh) =
        if j = blocks then hh
        else go (j + 1, compressVec (hh, final, 64 * j))
    in
      go (0, h)
    end

  fun finishBytes (c : context) : Word8Vector.vector =
    let
      val out = finishWords c
    in
      Word8Vector.tabulate (20, fn i =>
        let
          val w = Vector.sub (out, i div 4)
          val shift = Word.fromInt (24 - 8 * (i mod 4))
        in
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, shift), 0wxFF)))
        end)
    end

  fun finish (c : context) : string =
    let
      val out = finishWords c
    in
      CharVector.tabulate (20, fn i =>
        let
          val w = Vector.sub (out, i div 4)
          val shift = Word.fromInt (24 - 8 * (i mod 4))
        in
          Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, shift), 0wxFF)))
        end)
    end

  fun digest s = finish (update (empty, s))
  fun digestBytes v = finishBytes (updateBytes (empty, v))
end
