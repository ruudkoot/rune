(* Blake2b and Blake2s: RFC 7693 BLAKE2b and BLAKE2s cryptographic hashes and
   keyed MACs (docs/plans/lib/pki.md, M1).
   All 64-bit constants parsed via fromHex64 for 32-bit SML/NJ portability.

   Implements: BLAKE2 *)
structure Blake2b :> BLAKE2 =
struct
  val name = "BLAKE2b"
  val maxOutLen = 64
  val maxKeyLen = 64
  val blockSize = 128

  val iv : Word64.word vector = Vector.fromList (List.map DigestUtil.fromHex64 [
    "6a09e667f3bcc908", "bb67ae8584caa73b", "3c6ef372fe94f82b", "a54ff53a5f1d36f1",
    "510e527fade682d1", "9b05688c2b3e6c1f", "1f83d9abfb41bd6b", "5be0cd19137e2179"])

  val sigma : int vector vector = Vector.fromList (List.map Vector.fromList [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
    [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
    [11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
    [7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
    [9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
    [2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
    [12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
    [13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
    [6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
    [10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0]])

  val mask64 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w64)

  fun rotr64 (x : Word64.word, n : word) : Word64.word =
    Word64.orb (Word64.>> (x, n), Word64.<< (x, Word.- (0w64, n)))

  fun intInfToU64 (x : IntInf.int) : Word64.word =
    let
      val lo = IntInf.toInt (IntInf.andb (x, IntInf.fromInt 0xFFFF))
      val m1 = IntInf.toInt (IntInf.andb (IntInf.~>> (x, 0w16), IntInf.fromInt 0xFFFF))
      val m2 = IntInf.toInt (IntInf.andb (IntInf.~>> (x, 0w32), IntInf.fromInt 0xFFFF))
      val hi = IntInf.toInt (IntInf.andb (IntInf.~>> (x, 0w48), IntInf.fromInt 0xFFFF))
    in
      Word64.orb (Word64.orb (Word64.fromInt lo, Word64.<< (Word64.fromInt m1, 0w16)),
                  Word64.orb (Word64.<< (Word64.fromInt m2, 0w32), Word64.<< (Word64.fromInt hi, 0w48)))
    end

  fun compress (h : Word64.word array, getByte : int -> Word8.word, t : IntInf.int, isLast : bool) : unit =
    let
      val m = Array.tabulate (16, fn i =>
        let
          val base = 8 * i
          fun b k = Word64.<< (Word64.fromInt (Word8.toInt (getByte (base + k))), Word.fromInt (8 * k))
        in
          Word64.orb (Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)),
                      Word64.orb (Word64.orb (b 4, b 5), Word64.orb (b 6, b 7)))
        end)
      val v = Array.array (16, 0w0 : Word64.word)
      fun initV i =
        if i = 8 then ()
        else
          (Array.update (v, i, Array.sub (h, i));
           Array.update (v, i + 8, Vector.sub (iv, i));
           initV (i + 1))
      val () = initV 0
      val tLo = intInfToU64 (IntInf.mod (t, mask64))
      val tHi = intInfToU64 (IntInf.div (t, mask64))
      val () = Array.update (v, 12, Word64.xorb (Array.sub (v, 12), tLo))
      val () = Array.update (v, 13, Word64.xorb (Array.sub (v, 13), tHi))
      val () = if isLast then Array.update (v, 14, Word64.notb (Array.sub (v, 14))) else ()
      fun g (a, b, c, d, x, y) =
        let
          val va = Word64.+ (Word64.+ (Array.sub (v, a), Array.sub (v, b)), x)
          val vd = rotr64 (Word64.xorb (Array.sub (v, d), va), 0w32)
          val vc = Word64.+ (Array.sub (v, c), vd)
          val vb = rotr64 (Word64.xorb (Array.sub (v, b), vc), 0w24)
          val va2 = Word64.+ (Word64.+ (va, vb), y)
          val vd2 = rotr64 (Word64.xorb (vd, va2), 0w16)
          val vc2 = Word64.+ (vc, vd2)
          val vb2 = rotr64 (Word64.xorb (vb, vc2), 0w63)
        in
          Array.update (v, a, va2); Array.update (v, b, vb2);
          Array.update (v, c, vc2); Array.update (v, d, vd2)
        end
      fun rounds r =
        if r = 12 then ()
        else
          let
            val s = Vector.sub (sigma, r mod 10)
            fun ms k = Array.sub (m, Vector.sub (s, k))
          in
            g (0, 4,  8, 12, ms  0, ms  1);
            g (1, 5,  9, 13, ms  2, ms  3);
            g (2, 6, 10, 14, ms  4, ms  5);
            g (3, 7, 11, 15, ms  6, ms  7);
            g (0, 5, 10, 15, ms  8, ms  9);
            g (1, 6, 11, 12, ms 10, ms 11);
            g (2, 7,  8, 13, ms 12, ms 13);
            g (3, 4,  9, 14, ms 14, ms 15);
            rounds (r + 1)
          end
      val () = rounds 0
      fun fin i =
        if i = 8 then ()
        else
          (Array.update (h, i, Word64.xorb (Array.sub (h, i), Word64.xorb (Array.sub (v, i), Array.sub (v, i + 8))));
           fin (i + 1))
    in
      fin 0
    end

  type context = {
    outLen : int,
    h : Word64.word vector,
    pending : Word8Vector.vector,
    total : IntInf.int
  }

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []

  fun init {outLen : int, key : Word8Vector.vector} : context =
    let
      val kLen = Word8Vector.length key
      val () = if outLen < 1 orelse outLen > 64 orelse kLen > 64 then raise Size else ()
      val p0 = Word64.orb (DigestUtil.fromHex64 "0000000001010000",
                           Word64.orb (Word64.<< (Word64.fromInt kLen, 0w8), Word64.fromInt outLen))
      val h0 = Vector.tabulate (8, fn i => if i = 0 then Word64.xorb (Vector.sub (iv, 0), p0) else Vector.sub (iv, i))
    in
      if kLen = 0 then
        {outLen = outLen, h = h0, pending = emptyBytes, total = IntInf.fromInt 0}
      else
        let
          val keyBlock = Word8Vector.tabulate (128, fn i => if i < kLen then Word8Vector.sub (key, i) else 0w0)
        in
          {outLen = outLen, h = h0, pending = keyBlock, total = IntInf.fromInt 0}
        end
    end

  fun updateSlice (c as {outLen, h, pending, total} : context, sl : Word8VectorSlice.slice) : context =
    let
      val (v, start, n) = Word8VectorSlice.base sl
    in
      if n = 0 then c
      else
        let
          val plen = Word8Vector.length pending
        in
          (* BLAKE2 must always keep the final block buffered until finishBytes so isLast=true is set on it! *)
          if plen + n <= 128 then
            {outLen = outLen, h = h, total = total,
             pending = Word8Vector.tabulate (plen + n, fn i =>
               if i < plen then Word8Vector.sub (pending, i)
               else Word8Vector.sub (v, start + i - plen))}
          else
            let
              val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
              val tRef = ref total
              val (pos, rem) =
                if plen = 0 then (start, n)
                else
                  let
                    val take = 128 - plen
                    val () = tRef := IntInf.+ (!tRef, IntInf.fromInt 128)
                    val () = compress (hArr, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8Vector.sub (v, start + i - plen), !tRef, false)
                  in (start + take, n - take) end
              val fullBlocks = (rem - 1) div 128
              fun go j =
                if j = fullBlocks then ()
                else
                  let
                    val off = pos + j * 128
                    val () = tRef := IntInf.+ (!tRef, IntInf.fromInt 128)
                  in
                    compress (hArr, fn i => Word8Vector.sub (v, off + i), !tRef, false);
                    go (j + 1)
                  end
              val () = go 0
              val tailStart = pos + fullBlocks * 128
              val tailLen = rem - fullBlocks * 128
              val pending' = Word8Vector.tabulate (tailLen, fn i => Word8Vector.sub (v, tailStart + i))
            in
              {outLen = outLen, h = Array.vector hArr, pending = pending', total = !tRef}
            end
        end
    end

  fun update (c, v) = updateSlice (c, Word8VectorSlice.full v)

  fun updateString (c, s) = update (c, Byte.stringToBytes s)

  fun finish ({outLen, h, pending, total} : context) : Word8Vector.vector =
    let
      val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
      val plen = Word8Vector.length pending
      val finalT = IntInf.+ (total, IntInf.fromInt plen)
      val () = compress (hArr, fn i => if i < plen then Word8Vector.sub (pending, i) else 0w0, finalT, true)
    in
      Word8Vector.tabulate (outLen, fn i =>
        let
          val w = Array.sub (hArr, i div 8)
          val sh = Word.fromInt ((i mod 8) * 8)
        in
          Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, sh), 0wxFF)))
        end)
    end

  fun finishHex c = DigestUtil.toHex (finish c)

  fun digest {outLen, key, data} = finish (update (init {outLen = outLen, key = key}, data))

  fun digestHex args = DigestUtil.toHex (digest args)
end

(* Blake2s: RFC 7693 BLAKE2s cryptographic hash and keyed MAC on Word32.

   Implements: BLAKE2 *)
structure Blake2s :> BLAKE2 =
struct
  val name = "BLAKE2s"
  val maxOutLen = 32
  val maxKeyLen = 32
  val blockSize = 64

  val iv : Word32.word vector = Vector.fromList [
    0wx6a09e667, 0wxbb67ae85, 0wx3c6ef372, 0wxa54ff53a,
    0wx510e527f, 0wx9b05688c, 0wx1f83d9ab, 0wx5be0cd19]

  val sigma : int vector vector = Vector.fromList (List.map Vector.fromList [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
    [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
    [11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
    [7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
    [9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
    [2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
    [12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
    [13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
    [6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
    [10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0]])

  val mask32 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w32)

  fun rotr32 (x : Word32.word, n : word) : Word32.word =
    Word32.orb (Word32.>> (x, n), Word32.<< (x, Word.- (0w32, n)))

  fun intInfToU32 (x : IntInf.int) : Word32.word =
    let
      val lo = IntInf.toInt (IntInf.andb (x, IntInf.fromInt 0xFFFF))
      val hi = IntInf.toInt (IntInf.andb (IntInf.~>> (x, 0w16), IntInf.fromInt 0xFFFF))
    in
      Word32.orb (Word32.fromInt lo, Word32.<< (Word32.fromInt hi, 0w16))
    end

  fun compress (h : Word32.word array, getByte : int -> Word8.word, t : IntInf.int, isLast : bool) : unit =
    let
      val m = Array.tabulate (16, fn i =>
        let
          val base = 4 * i
          fun b k = Word32.<< (Word32.fromInt (Word8.toInt (getByte (base + k))), Word.fromInt (8 * k))
        in Word32.orb (Word32.orb (b 0, b 1), Word32.orb (b 2, b 3)) end)
      val v = Array.array (16, 0w0 : Word32.word)
      fun initV i =
        if i = 8 then ()
        else (Array.update (v, i, Array.sub (h, i)); Array.update (v, i + 8, Vector.sub (iv, i)); initV (i + 1))
      val () = initV 0
      val tLo = intInfToU32 (IntInf.mod (t, mask32))
      val tHi = intInfToU32 (IntInf.div (t, mask32))
      val () = Array.update (v, 12, Word32.xorb (Array.sub (v, 12), tLo))
      val () = Array.update (v, 13, Word32.xorb (Array.sub (v, 13), tHi))
      val () = if isLast then Array.update (v, 14, Word32.notb (Array.sub (v, 14))) else ()
      fun g (a, b, c, d, x, y) =
        let
          val va = Word32.+ (Word32.+ (Array.sub (v, a), Array.sub (v, b)), x)
          val vd = rotr32 (Word32.xorb (Array.sub (v, d), va), 0w16)
          val vc = Word32.+ (Array.sub (v, c), vd)
          val vb = rotr32 (Word32.xorb (Array.sub (v, b), vc), 0w12)
          val va2 = Word32.+ (Word32.+ (va, vb), y)
          val vd2 = rotr32 (Word32.xorb (vd, va2), 0w8)
          val vc2 = Word32.+ (vc, vd2)
          val vb2 = rotr32 (Word32.xorb (vb, vc2), 0w7)
        in
          Array.update (v, a, va2); Array.update (v, b, vb2);
          Array.update (v, c, vc2); Array.update (v, d, vd2)
        end
      fun rounds r =
        if r = 10 then ()
        else
          let
            val s = Vector.sub (sigma, r)
            fun ms k = Array.sub (m, Vector.sub (s, k))
          in
            g (0, 4,  8, 12, ms  0, ms  1);
            g (1, 5,  9, 13, ms  2, ms  3);
            g (2, 6, 10, 14, ms  4, ms  5);
            g (3, 7, 11, 15, ms  6, ms  7);
            g (0, 5, 10, 15, ms  8, ms  9);
            g (1, 6, 11, 12, ms 10, ms 11);
            g (2, 7,  8, 13, ms 12, ms 13);
            g (3, 4,  9, 14, ms 14, ms 15);
            rounds (r + 1)
          end
      val () = rounds 0
      fun fin i =
        if i = 8 then ()
        else
          (Array.update (h, i, Word32.xorb (Array.sub (h, i), Word32.xorb (Array.sub (v, i), Array.sub (v, i + 8))));
           fin (i + 1))
    in
      fin 0
    end

  type context = {
    outLen : int,
    h : Word32.word vector,
    pending : Word8Vector.vector,
    total : IntInf.int
  }

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []

  fun init {outLen : int, key : Word8Vector.vector} : context =
    let
      val kLen = Word8Vector.length key
      val () = if outLen < 1 orelse outLen > 32 orelse kLen > 32 then raise Size else ()
      val p0 = Word32.orb (0wx01010000, Word32.orb (Word32.<< (Word32.fromInt kLen, 0w8), Word32.fromInt outLen))
      val h0 = Vector.tabulate (8, fn i => if i = 0 then Word32.xorb (Vector.sub (iv, 0), p0) else Vector.sub (iv, i))
    in
      if kLen = 0 then
        {outLen = outLen, h = h0, pending = emptyBytes, total = IntInf.fromInt 0}
      else
        let val keyBlock = Word8Vector.tabulate (64, fn i => if i < kLen then Word8Vector.sub (key, i) else 0w0)
        in {outLen = outLen, h = h0, pending = keyBlock, total = IntInf.fromInt 0} end
    end

  fun updateSlice (c as {outLen, h, pending, total} : context, sl : Word8VectorSlice.slice) : context =
    let
      val (v, start, n) = Word8VectorSlice.base sl
    in
      if n = 0 then c
      else
        let val plen = Word8Vector.length pending
        in
          if plen + n <= 64 then
            {outLen = outLen, h = h, total = total,
             pending = Word8Vector.tabulate (plen + n, fn i =>
               if i < plen then Word8Vector.sub (pending, i)
               else Word8Vector.sub (v, start + i - plen))}
          else
            let
              val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
              val tRef = ref total
              val (pos, rem) =
                if plen = 0 then (start, n)
                else
                  let
                    val take = 64 - plen
                    val () = tRef := IntInf.+ (!tRef, IntInf.fromInt 64)
                    val () = compress (hArr, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8Vector.sub (v, start + i - plen), !tRef, false)
                  in (start + take, n - take) end
              val fullBlocks = (rem - 1) div 64
              fun go j =
                if j = fullBlocks then ()
                else
                  let
                    val off = pos + j * 64
                    val () = tRef := IntInf.+ (!tRef, IntInf.fromInt 64)
                  in
                    compress (hArr, fn i => Word8Vector.sub (v, off + i), !tRef, false);
                    go (j + 1)
                  end
              val () = go 0
              val tailStart = pos + fullBlocks * 64
              val tailLen = rem - fullBlocks * 64
              val pending' = Word8Vector.tabulate (tailLen, fn i => Word8Vector.sub (v, tailStart + i))
            in
              {outLen = outLen, h = Array.vector hArr, pending = pending', total = !tRef}
            end
        end
    end

  fun update (c, v) = updateSlice (c, Word8VectorSlice.full v)

  fun updateString (c, s) = update (c, Byte.stringToBytes s)

  fun finish ({outLen, h, pending, total} : context) : Word8Vector.vector =
    let
      val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
      val plen = Word8Vector.length pending
      val finalT = IntInf.+ (total, IntInf.fromInt plen)
      val () = compress (hArr, fn i => if i < plen then Word8Vector.sub (pending, i) else 0w0, finalT, true)
    in
      Word8Vector.tabulate (outLen, fn i =>
        let
          val w = Array.sub (hArr, i div 4)
          val sh = Word.fromInt ((i mod 4) * 8)
        in
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
        end)
    end

  fun finishHex c = DigestUtil.toHex (finish c)

  fun digest {outLen, key, data} = finish (update (init {outLen = outLen, key = key}, data))

  fun digestHex args = DigestUtil.toHex (digest args)
end

(* Blake2b512: unkeyed 512-bit BLAKE2b digest.

   Implements: DIGEST *)
structure Blake2b512 :> DIGEST =
struct
  val name = "BLAKE2b-512"
  val size = 64
  val blockSize = 128
  type context = Blake2b.context
  val empty = Blake2b.init {outLen = 64, key = Word8Vector.fromList []}
  val update = Blake2b.update
  val updateSlice = Blake2b.updateSlice
  val updateString = Blake2b.updateString
  val finish = Blake2b.finish
  val finishHex = Blake2b.finishHex
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Blake2b256: unkeyed 256-bit BLAKE2b digest.

   Implements: DIGEST *)
structure Blake2b256 :> DIGEST =
struct
  val name = "BLAKE2b-256"
  val size = 32
  val blockSize = 128
  type context = Blake2b.context
  val empty = Blake2b.init {outLen = 32, key = Word8Vector.fromList []}
  val update = Blake2b.update
  val updateSlice = Blake2b.updateSlice
  val updateString = Blake2b.updateString
  val finish = Blake2b.finish
  val finishHex = Blake2b.finishHex
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Blake2s256: unkeyed 256-bit BLAKE2s digest.

   Implements: DIGEST *)
structure Blake2s256 :> DIGEST =
struct
  val name = "BLAKE2s-256"
  val size = 32
  val blockSize = 64
  type context = Blake2s.context
  val empty = Blake2s.init {outLen = 32, key = Word8Vector.fromList []}
  val update = Blake2s.update
  val updateSlice = Blake2s.updateSlice
  val updateString = Blake2s.updateString
  val finish = Blake2s.finish
  val finishHex = Blake2s.finishHex
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end
