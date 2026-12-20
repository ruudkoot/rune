(* Sha256 and Sha224: SHA-256 and SHA-224 of FIPS 180-4, on Word32. *)

structure Sha256Core =
struct
  type context = {h : Word32.word vector, pending : Word8Vector.vector, length : IntInf.int}

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val i8 : IntInf.int = IntInf.fromInt 8
  val i64 : IntInf.int = IntInf.fromInt 64
  val i256 : IntInf.int = IntInf.fromInt 256

  val k : Word32.word vector = Vector.fromList [
    0wx428a2f98, 0wx71374491, 0wxb5c0fbcf, 0wxe9b5dba5, 0wx3956c25b, 0wx59f111f1, 0wx923f82a4, 0wxab1c5ed5,
    0wxd807aa98, 0wx12835b01, 0wx243185be, 0wx550c7dc3, 0wx72be5d74, 0wx80deb1fe, 0wx9bdc06a7, 0wxc19bf174,
    0wxe49b69c1, 0wxefbe4786, 0wx0fc19dc6, 0wx240ca1cc, 0wx2de92c6f, 0wx4a7484aa, 0wx5cb0a9dc, 0wx76f988da,
    0wx983e5152, 0wxa831c66d, 0wxb00327c8, 0wxbf597fc7, 0wxc6e00bf3, 0wxd5a79147, 0wx06ca6351, 0wx14292967,
    0wx27b70a85, 0wx2e1b2138, 0wx4d2c6dfc, 0wx53380d13, 0wx650a7354, 0wx766a0abb, 0wx81c2c92e, 0wx92722c85,
    0wxa2bfe8a1, 0wxa81a664b, 0wxc24b8b70, 0wxc76c51a3, 0wxd192e819, 0wxd6990624, 0wxf40e3585, 0wx106aa070,
    0wx19a4c116, 0wx1e376c08, 0wx2748774c, 0wx34b0bcb5, 0wx391c0cb3, 0wx4ed8aa4a, 0wx5b9cca4f, 0wx682e6ff3,
    0wx748f82ee, 0wx78a5636f, 0wx84c87814, 0wx8cc70208, 0wx90befffa, 0wxa4506ceb, 0wxbef9a3f7, 0wxc67178f2]

  infix 6 ++
  fun a ++ b = Word32.+ (a, b)
  val andb = Word32.andb
  val orb = Word32.orb
  val xorb = Word32.xorb
  val notb = Word32.notb
  fun rotr (x, n) = orb (Word32.>> (x, Word.fromInt n), Word32.<< (x, Word.fromInt (32 - n)))
  fun shr (x, n) = Word32.>> (x, Word.fromInt n)

  fun packBe32 (b0, b1, b2, b3) =
    orb (orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
         orb (Word32.<< (b2, 0w8), b3))

  fun compressWords (h : Word32.word vector, w : Word32.word array) =
    let
      fun expand t =
        if t = 64 then ()
        else
          let
            val x = Array.sub (w, t - 15)
            val y = Array.sub (w, t - 2)
            val s0 = xorb (xorb (rotr (x, 7), rotr (x, 18)), shr (x, 3))
            val s1 = xorb (xorb (rotr (y, 17), rotr (y, 19)), shr (y, 10))
          in
            Array.update (w, t, Array.sub (w, t - 16) ++ s0 ++ Array.sub (w, t - 7) ++ s1);
            expand (t + 1)
          end
      val () = expand 16
      fun round (t, a, b, c, d, e, f, g, hh) =
        if t = 64 then (a, b, c, d, e, f, g, hh)
        else
          let
            val s1 = xorb (xorb (rotr (e, 6), rotr (e, 11)), rotr (e, 25))
            val ch = xorb (andb (e, f), andb (notb e, g))
            val t1 = hh ++ s1 ++ ch ++ Vector.sub (k, t) ++ Array.sub (w, t)
            val s0 = xorb (xorb (rotr (a, 2), rotr (a, 13)), rotr (a, 22))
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

  fun compressVec (h : Word32.word vector, v : Word8Vector.vector, off : int) =
    let
      val w = Array.array (64, 0w0 : Word32.word)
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
      val w = Array.array (64, 0w0 : Word32.word)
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

  fun update (c : context, v : Word8Vector.vector) : context =
    updateSlice (c, Word8VectorSlice.full v)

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

  fun lengthBytesBE (len : IntInf.int) : Word8Vector.vector =
    let
      val bits = IntInf.* (len, i8)
      fun collect (0, _, acc) = Word8Vector.fromList acc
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

  fun finishWords (c as {length, ...} : context) : Word32.word vector =
    let
      val rem = IntInf.toInt (IntInf.mod (length, i64))
      val zeros = (55 - rem) mod 64
      val lenBytes = lengthBytesBE length
      val padLen = 1 + zeros + 8
      val pad = Word8Vector.tabulate (padLen, fn i =>
        if i = 0 then 0wx80
        else if i <= zeros then 0w0
        else Word8Vector.sub (lenBytes, i - 1 - zeros))
      val {h, ...} = update (c, pad)
    in
      h
    end

  fun finishBytesN (outLen : int) (c : context) : Word8Vector.vector =
    let
      val h = finishWords c
    in
      Word8Vector.tabulate (outLen, fn i =>
        let
          val w = Vector.sub (h, i div 4)
          val sh = Word.fromInt ((3 - (i mod 4)) * 8)
        in
          Word8.fromInt (Word32.toInt (andb (Word32.>> (w, sh), 0wxFF)))
        end)
    end

  val hexDigits = "0123456789abcdef"

  fun toHex (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
    in
      CharVector.tabulate (2 * n, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (v, i div 2))
          val nibble = if i mod 2 = 0 then b div 16 else b mod 16
        in
          String.sub (hexDigits, nibble)
        end)
    end
end

(* Sha256: SHA-256 of FIPS 180-4, on Word32.

   Implements: DIGEST *)
structure Sha256 :> DIGEST =
struct
  val name = "SHA-256"
  val size = 32
  val blockSize = 64
  type context = Sha256Core.context
  val empty : context =
    {h = Vector.fromList [0wx6a09e667, 0wxbb67ae85, 0wx3c6ef372, 0wxa54ff53a,
                          0wx510e527f, 0wx9b05688c, 0wx1f83d9ab, 0wx5be0cd19],
     pending = Sha256Core.emptyBytes,
     length = IntInf.fromInt 0}
  val update = Sha256Core.update
  val updateSlice = Sha256Core.updateSlice
  val updateString = Sha256Core.updateString
  val finish = Sha256Core.finishBytesN 32
  fun finishHex c = Sha256Core.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = Sha256Core.toHex (digest v)
end

(* Sha224: SHA-224 of FIPS 180-4, on Word32.

   Implements: DIGEST *)
structure Sha224 :> DIGEST =
struct
  val name = "SHA-224"
  val size = 28
  val blockSize = 64
  type context = Sha256Core.context
  val empty : context =
    {h = Vector.fromList [0wxc1059ed8, 0wx367cd507, 0wx3070dd17, 0wxf70e5939,
                          0wxffc00b31, 0wx68581511, 0wx64f98fa7, 0wxbefa4fa4],
     pending = Sha256Core.emptyBytes,
     length = IntInf.fromInt 0}
  val update = Sha256Core.update
  val updateSlice = Sha256Core.updateSlice
  val updateString = Sha256Core.updateString
  val finish = Sha256Core.finishBytesN 28
  fun finishHex c = Sha256Core.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = Sha256Core.toHex (digest v)
end
