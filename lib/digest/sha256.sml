(* Sha256 and Sha224: SHA-256 and SHA-224 of FIPS 180-4, on Word32. *)

structure Sha256Core =
struct
  type state8 =
    Word32.word * Word32.word * Word32.word * Word32.word *
    Word32.word * Word32.word * Word32.word * Word32.word
  type context = {h : state8, pending : string, byteLen : Word64.word}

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
  fun rotr (x, s, rs) = orb (Word32.>> (x, s), Word32.<< (x, rs))

  fun packBe32 (b0, b1, b2, b3) =
    orb (orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
         orb (Word32.<< (b2, 0w8), b3))

  fun compressBlock ((h0, h1, h2, h3, h4, h5, h6, h7) : state8, w : Word32.word array, s : string, off : int) : state8 =
    let
      fun load t =
        if t = 16 then ()
        else
          let
            val p = off + 4 * t
            val b0 = Word32.fromInt (Char.ord (String.sub (s, p)))
            val b1 = Word32.fromInt (Char.ord (String.sub (s, p + 1)))
            val b2 = Word32.fromInt (Char.ord (String.sub (s, p + 2)))
            val b3 = Word32.fromInt (Char.ord (String.sub (s, p + 3)))
          in
            Array.update (w, t, packBe32 (b0, b1, b2, b3));
            load (t + 1)
          end
      val () = load 0
      fun expand t =
        if t = 64 then ()
        else
          let
            val x = Array.sub (w, t - 15)
            val y = Array.sub (w, t - 2)
            val s0 = xorb (xorb (rotr (x, 0w7, 0w25), rotr (x, 0w18, 0w14)), Word32.>> (x, 0w3))
            val s1 = xorb (xorb (rotr (y, 0w17, 0w15), rotr (y, 0w19, 0w13)), Word32.>> (y, 0w10))
          in
            Array.update (w, t, Array.sub (w, t - 16) ++ s0 ++ Array.sub (w, t - 7) ++ s1);
            expand (t + 1)
          end
      val () = expand 16
      fun round (t, a, b, c, d, e, f, g, hh) =
        if t = 64 then (a, b, c, d, e, f, g, hh)
        else
          let
            val s1 = xorb (xorb (rotr (e, 0w6, 0w26), rotr (e, 0w11, 0w21)), rotr (e, 0w25, 0w7))
            val ch = xorb (andb (e, f), andb (notb e, g))
            val t1 = hh ++ s1 ++ ch ++ Vector.sub (k, t) ++ Array.sub (w, t)
            val s0 = xorb (xorb (rotr (a, 0w2, 0w30), rotr (a, 0w13, 0w19)), rotr (a, 0w22, 0w10))
            val maj = xorb (xorb (andb (a, b), andb (a, c)), andb (b, c))
            val t2 = s0 ++ maj
          in
            round (t + 1, t1 ++ t2, a, b, c, d ++ t1, e, f, g)
          end
      val (a, b, c, d, e, f, g, hh) = round (0, h0, h1, h2, h3, h4, h5, h6, h7)
    in
      (h0 ++ a, h1 ++ b, h2 ++ c, h3 ++ d, h4 ++ e, h5 ++ f, h6 ++ g, h7 ++ hh)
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
            val w = Array.array (64, 0w0 : Word32.word)
            val (h1, pos, rem) =
              if plen = 0 then (h, start, n)
              else
                let
                  val take = 64 - plen
                  val blk = pending ^ String.substring (s, start, take)
                in
                  (compressBlock (h, w, blk, 0), start + take, n - take)
                end
            val blocks = rem div 64
            val limit = pos + 64 * blocks
            fun go (off, hh) =
              if off = limit then hh
              else go (off + 64, compressBlock (hh, w, s, off))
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

  fun finishState ({h, pending, byteLen} : context) : state8 =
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
            val kIdx = i - lenOff
            val sh = Word.fromInt (56 - 8 * kIdx)
          in
            Char.chr (Word64.toInt (Word64.andb (Word64.>> (bits, sh), 0wxFF)))
          end)
      val w = Array.array (64, 0w0 : Word32.word)
      val h1 = compressBlock (h, w, finalBlk, 0)
    in
      if finalLen = 64 then h1
      else compressBlock (h1, w, finalBlk, 64)
    end

  fun finishBytesN (outLen : int) (c : context) : Word8Vector.vector =
    let
      val (h0, h1, h2, h3, h4, h5, h6, h7) = finishState c
    in
      Word8Vector.tabulate (outLen, fn i =>
        let
          val w =
            case i div 4 of
              0 => h0
            | 1 => h1
            | 2 => h2
            | 3 => h3
            | 4 => h4
            | 5 => h5
            | 6 => h6
            | _ => h7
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
    {h = (0wx6a09e667, 0wxbb67ae85, 0wx3c6ef372, 0wxa54ff53a,
          0wx510e527f, 0wx9b05688c, 0wx1f83d9ab, 0wx5be0cd19),
     pending = "",
     byteLen = 0w0}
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
    {h = (0wxc1059ed8, 0wx367cd507, 0wx3070dd17, 0wxf70e5939,
          0wxffc00b31, 0wx68581511, 0wx64f98fa7, 0wxbefa4fa4),
     pending = "",
     byteLen = 0w0}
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
