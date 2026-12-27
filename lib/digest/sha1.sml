(* Sha1: SHA-1 of FIPS 180-4, on Word32.

   Implements: DIGEST *)
structure Sha1 :> DIGEST =
struct
  val name = "SHA-1"
  val size = 20
  val blockSize = 64

  type state5 = Word32.word * Word32.word * Word32.word * Word32.word * Word32.word
  type context = {h : state5, pending : string, byteLen : Word64.word}

  val empty : context =
    {h = (0wx67452301, 0wxefcdab89, 0wx98badcfe, 0wx10325476, 0wxc3d2e1f0),
     pending = "",
     byteLen = 0w0}

  infix 6 ++
  fun a ++ b = Word32.+ (a, b)
  val andb = Word32.andb
  val orb = Word32.orb
  val xorb = Word32.xorb
  val notb = Word32.notb
  fun rotl1 x = orb (Word32.<< (x, 0w1), Word32.>> (x, 0w31))
  fun rotl5 x = orb (Word32.<< (x, 0w5), Word32.>> (x, 0w27))
  fun rotl30 x = orb (Word32.<< (x, 0w30), Word32.>> (x, 0w2))

  fun packBe32 (b0, b1, b2, b3) =
    orb (orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
         orb (Word32.<< (b2, 0w8), b3))

  fun compressBlock ((h0, h1, h2, h3, h4) : state5, w : Word32.word array, s : string, off : int) : state5 =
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
        if t = 80 then ()
        else
          let
            val x = xorb (xorb (Array.sub (w, t - 3), Array.sub (w, t - 8)),
                          xorb (Array.sub (w, t - 14), Array.sub (w, t - 16)))
          in
            Array.update (w, t, rotl1 x);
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
            val tmp = rotl5 a ++ f ++ e ++ k ++ Array.sub (w, t)
          in
            round (t + 1, tmp, a, rotl30 b, c, d)
          end
      val (a, b, c, d, e) = round (0, h0, h1, h2, h3, h4)
    in
      (h0 ++ a, h1 ++ b, h2 ++ c, h3 ++ d, h4 ++ e)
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
            val w = Array.array (80, 0w0 : Word32.word)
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

  fun finishState ({h, pending, byteLen} : context) : state5 =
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
            val sh = Word.fromInt (56 - 8 * k)
          in
            Char.chr (Word64.toInt (Word64.andb (Word64.>> (bits, sh), 0wxFF)))
          end)
      val w = Array.array (80, 0w0 : Word32.word)
      val h1 = compressBlock (h, w, finalBlk, 0)
    in
      if finalLen = 64 then h1
      else compressBlock (h1, w, finalBlk, 64)
    end

  fun finish (c : context) : Word8Vector.vector =
    let
      val (h0, h1, h2, h3, h4) = finishState c
    in
      Word8Vector.tabulate (20, fn i =>
        let
          val w =
            case i div 4 of
              0 => h0
            | 1 => h1
            | 2 => h2
            | 3 => h3
            | _ => h4
          val shift = Word.fromInt (24 - 8 * (i mod 4))
        in
          Word8.fromInt (Word32.toInt (andb (Word32.>> (w, shift), 0wxFF)))
        end)
    end

  fun finishHex (c : context) : string = DigestUtil.toHex (finish c)

  fun digest (v : Word8Vector.vector) : Word8Vector.vector = finish (update (empty, v))
  fun digestSlice (sl : Word8VectorSlice.slice) : Word8Vector.vector = finish (updateSlice (empty, sl))
  fun digestString (s : string) : Word8Vector.vector = finish (updateString (empty, s))
  fun digestHex (v : Word8Vector.vector) : string = DigestUtil.toHex (digest v)
end
