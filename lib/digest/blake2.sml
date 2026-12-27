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

  fun rotr64 (x : Word64.word, n : Word.word, rn : Word.word) : Word64.word =
    Word64.orb (Word64.>> (x, n), Word64.<< (x, rn))

  fun addT (tLo : Word64.word, tHi : Word64.word, delta : int) : Word64.word * Word64.word =
    let
      val tLo' = Word64.+ (tLo, Word64.fromInt delta)
      val tHi' = if Word64.< (tLo', tLo) then Word64.+ (tHi, 0w1) else tHi
    in
      (tLo', tHi')
    end

  fun packLe64 (s : string, off : int) : Word64.word =
    let
      fun byte k = Word64.fromInt (Char.ord (String.sub (s, off + k)))
    in
      Word64.orb (
        Word64.orb (Word64.orb (byte 0, Word64.<< (byte 1, 0w8)),
                    Word64.orb (Word64.<< (byte 2, 0w16), Word64.<< (byte 3, 0w24))),
        Word64.orb (Word64.orb (Word64.<< (byte 4, 0w32), Word64.<< (byte 5, 0w40)),
                    Word64.orb (Word64.<< (byte 6, 0w48), Word64.<< (byte 7, 0w56))))
    end

  fun compressBlock (h : Word64.word array, m : Word64.word array, v : Word64.word array,
                     src : string, off : int, tLo : Word64.word, tHi : Word64.word, isLast : bool) : unit =
    let
      fun loadM i =
        if i = 16 then ()
        else (Array.update (m, i, packLe64 (src, off + 8 * i)); loadM (i + 1))
      val () = loadM 0
      fun initV i =
        if i = 8 then ()
        else
          (Array.update (v, i, Array.sub (h, i));
           Array.update (v, i + 8, Vector.sub (iv, i));
           initV (i + 1))
      val () = initV 0
      val () = Array.update (v, 12, Word64.xorb (Array.sub (v, 12), tLo))
      val () = Array.update (v, 13, Word64.xorb (Array.sub (v, 13), tHi))
      val () = if isLast then Array.update (v, 14, Word64.notb (Array.sub (v, 14))) else ()
      fun g (a, b, c, d, x, y) =
        let
          val va = Word64.+ (Word64.+ (Array.sub (v, a), Array.sub (v, b)), x)
          val vd = rotr64 (Word64.xorb (Array.sub (v, d), va), 0w32, 0w32)
          val vc = Word64.+ (Array.sub (v, c), vd)
          val vb = rotr64 (Word64.xorb (Array.sub (v, b), vc), 0w24, 0w40)
          val va2 = Word64.+ (Word64.+ (va, vb), y)
          val vd2 = rotr64 (Word64.xorb (vd, va2), 0w16, 0w48)
          val vc2 = Word64.+ (vc, vd2)
          val vb2 = rotr64 (Word64.xorb (vb, vc2), 0w63, 0w1)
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
    pending : string,
    tLo : Word64.word,
    tHi : Word64.word
  }

  fun init {outLen : int, key : Word8Vector.vector} : context =
    let
      val kLen = Word8Vector.length key
      val () = if outLen < 1 orelse outLen > 64 orelse kLen > 64 then raise Size else ()
      val p0 = Word64.orb (DigestUtil.fromHex64 "0000000001010000",
                           Word64.orb (Word64.<< (Word64.fromInt kLen, 0w8), Word64.fromInt outLen))
      val h0 = Vector.tabulate (8, fn i => if i = 0 then Word64.xorb (Vector.sub (iv, 0), p0) else Vector.sub (iv, i))
    in
      if kLen = 0 then
        {outLen = outLen, h = h0, pending = "", tLo = 0w0, tHi = 0w0}
      else
        let
          val keyStr = Byte.bytesToString key
          val keyBlock = CharVector.tabulate (128, fn i => if i < kLen then String.sub (keyStr, i) else #"\000")
        in
          {outLen = outLen, h = h0, pending = keyBlock, tLo = 0w0, tHi = 0w0}
        end
    end

  fun updateSubstr (c as {outLen, h, pending, tLo, tHi} : context, s : string, start : int, n : int) : context =
    if n = 0 then c
    else
      let
        val plen = String.size pending
      in
        (* BLAKE2 must always keep the final block buffered until finish so isLast=true is set on it. *)
        if n <= 128 - plen then
          let
            val chunk =
              if start = 0 andalso n = String.size s then s
              else String.substring (s, start, n)
          in
            {outLen = outLen, h = h, tLo = tLo, tHi = tHi,
             pending = if plen = 0 then chunk else pending ^ chunk}
          end
        else
          let
            val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
            val m = Array.array (16, 0w0 : Word64.word)
            val v = Array.array (16, 0w0 : Word64.word)
            val (tLo1, tHi1, pos, rem) =
              if plen = 0 then (tLo, tHi, start, n)
              else
                let
                  val take = 128 - plen
                  val blk =
                    if take = 0 then pending
                    else pending ^ String.substring (s, start, take)
                  val (tLo', tHi') = addT (tLo, tHi, 128)
                  val () = compressBlock (hArr, m, v, blk, 0, tLo', tHi', false)
                in
                  (tLo', tHi', start + take, n - take)
                end
            val fullBlocks = (rem - 1) div 128
            val limit = pos + fullBlocks * 128
            fun go (off, lo, hi) =
              if off = limit then (lo, hi)
              else
                let
                  val (lo', hi') = addT (lo, hi, 128)
                in
                  compressBlock (hArr, m, v, s, off, lo', hi', false);
                  go (off + 128, lo', hi')
                end
            val (tLo2, tHi2) = go (pos, tLo1, tHi1)
            val tailLen = rem - fullBlocks * 128
            val pending' = String.substring (s, limit, tailLen)
          in
            {outLen = outLen, h = Array.vector hArr, pending = pending', tLo = tLo2, tHi = tHi2}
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

  fun finish ({outLen, h, pending, tLo, tHi} : context) : Word8Vector.vector =
    let
      val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
      val m = Array.array (16, 0w0 : Word64.word)
      val v = Array.array (16, 0w0 : Word64.word)
      val plen = String.size pending
      val (finalLo, finalHi) = addT (tLo, tHi, plen)
      val lastBlk =
        if plen = 128 then pending
        else CharVector.tabulate (128, fn i => if i < plen then String.sub (pending, i) else #"\000")
      val () = compressBlock (hArr, m, v, lastBlk, 0, finalLo, finalHi, true)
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

  fun verify {outLen, key, data, tag} =
    ConstantTime.equalBytes (digest {outLen = outLen, key = key, data = data}, tag)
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

  fun rotr32 (x : Word32.word, n : Word.word, rn : Word.word) : Word32.word =
    Word32.orb (Word32.>> (x, n), Word32.<< (x, rn))

  fun addT (tLo : Word32.word, tHi : Word32.word, delta : int) : Word32.word * Word32.word =
    let
      val tLo' = Word32.+ (tLo, Word32.fromInt delta)
      val tHi' = if Word32.< (tLo', tLo) then Word32.+ (tHi, 0w1) else tHi
    in
      (tLo', tHi')
    end

  fun packLe32 (s : string, off : int) : Word32.word =
    let
      fun byte k = Word32.fromInt (Char.ord (String.sub (s, off + k)))
    in
      Word32.orb (Word32.orb (byte 0, Word32.<< (byte 1, 0w8)),
                  Word32.orb (Word32.<< (byte 2, 0w16), Word32.<< (byte 3, 0w24)))
    end

  fun compressBlock (h : Word32.word array, m : Word32.word array, v : Word32.word array,
                     src : string, off : int, tLo : Word32.word, tHi : Word32.word, isLast : bool) : unit =
    let
      fun loadM i =
        if i = 16 then ()
        else (Array.update (m, i, packLe32 (src, off + 4 * i)); loadM (i + 1))
      val () = loadM 0
      fun initV i =
        if i = 8 then ()
        else (Array.update (v, i, Array.sub (h, i)); Array.update (v, i + 8, Vector.sub (iv, i)); initV (i + 1))
      val () = initV 0
      val () = Array.update (v, 12, Word32.xorb (Array.sub (v, 12), tLo))
      val () = Array.update (v, 13, Word32.xorb (Array.sub (v, 13), tHi))
      val () = if isLast then Array.update (v, 14, Word32.notb (Array.sub (v, 14))) else ()
      fun g (a, b, c, d, x, y) =
        let
          val va = Word32.+ (Word32.+ (Array.sub (v, a), Array.sub (v, b)), x)
          val vd = rotr32 (Word32.xorb (Array.sub (v, d), va), 0w16, 0w16)
          val vc = Word32.+ (Array.sub (v, c), vd)
          val vb = rotr32 (Word32.xorb (Array.sub (v, b), vc), 0w12, 0w20)
          val va2 = Word32.+ (Word32.+ (va, vb), y)
          val vd2 = rotr32 (Word32.xorb (vd, va2), 0w8, 0w24)
          val vc2 = Word32.+ (vc, vd2)
          val vb2 = rotr32 (Word32.xorb (vb, vc2), 0w7, 0w25)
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
    pending : string,
    tLo : Word32.word,
    tHi : Word32.word
  }

  fun init {outLen : int, key : Word8Vector.vector} : context =
    let
      val kLen = Word8Vector.length key
      val () = if outLen < 1 orelse outLen > 32 orelse kLen > 32 then raise Size else ()
      val p0 = Word32.orb (0wx01010000, Word32.orb (Word32.<< (Word32.fromInt kLen, 0w8), Word32.fromInt outLen))
      val h0 = Vector.tabulate (8, fn i => if i = 0 then Word32.xorb (Vector.sub (iv, 0), p0) else Vector.sub (iv, i))
    in
      if kLen = 0 then
        {outLen = outLen, h = h0, pending = "", tLo = 0w0, tHi = 0w0}
      else
        let
          val keyStr = Byte.bytesToString key
          val keyBlock = CharVector.tabulate (64, fn i => if i < kLen then String.sub (keyStr, i) else #"\000")
        in
          {outLen = outLen, h = h0, pending = keyBlock, tLo = 0w0, tHi = 0w0}
        end
    end

  fun updateSubstr (c as {outLen, h, pending, tLo, tHi} : context, s : string, start : int, n : int) : context =
    if n = 0 then c
    else
      let
        val plen = String.size pending
      in
        if n <= 64 - plen then
          let
            val chunk =
              if start = 0 andalso n = String.size s then s
              else String.substring (s, start, n)
          in
            {outLen = outLen, h = h, tLo = tLo, tHi = tHi,
             pending = if plen = 0 then chunk else pending ^ chunk}
          end
        else
          let
            val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
            val m = Array.array (16, 0w0 : Word32.word)
            val v = Array.array (16, 0w0 : Word32.word)
            val (tLo1, tHi1, pos, rem) =
              if plen = 0 then (tLo, tHi, start, n)
              else
                let
                  val take = 64 - plen
                  val blk =
                    if take = 0 then pending
                    else pending ^ String.substring (s, start, take)
                  val (tLo', tHi') = addT (tLo, tHi, 64)
                  val () = compressBlock (hArr, m, v, blk, 0, tLo', tHi', false)
                in
                  (tLo', tHi', start + take, n - take)
                end
            val fullBlocks = (rem - 1) div 64
            val limit = pos + fullBlocks * 64
            fun go (off, lo, hi) =
              if off = limit then (lo, hi)
              else
                let
                  val (lo', hi') = addT (lo, hi, 64)
                in
                  compressBlock (hArr, m, v, s, off, lo', hi', false);
                  go (off + 64, lo', hi')
                end
            val (tLo2, tHi2) = go (pos, tLo1, tHi1)
            val tailLen = rem - fullBlocks * 64
            val pending' = String.substring (s, limit, tailLen)
          in
            {outLen = outLen, h = Array.vector hArr, pending = pending', tLo = tLo2, tHi = tHi2}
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

  fun finish ({outLen, h, pending, tLo, tHi} : context) : Word8Vector.vector =
    let
      val hArr = Array.tabulate (8, fn i => Vector.sub (h, i))
      val m = Array.array (16, 0w0 : Word32.word)
      val v = Array.array (16, 0w0 : Word32.word)
      val plen = String.size pending
      val (finalLo, finalHi) = addT (tLo, tHi, plen)
      val lastBlk =
        if plen = 64 then pending
        else CharVector.tabulate (64, fn i => if i < plen then String.sub (pending, i) else #"\000")
      val () = compressBlock (hArr, m, v, lastBlk, 0, finalLo, finalHi, true)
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

  fun verify {outLen, key, data, tag} =
    ConstantTime.equalBytes (digest {outLen = outLen, key = key, data = data}, tag)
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
