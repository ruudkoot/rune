(* Sha3 and Shake: FIPS 202 Keccak-f[1600] sponge providing SHA3-224, SHA3-256,
   SHA3-384, SHA3-512, SHAKE128, and SHAKE256 (docs/plans/lib/pki.md, M1).
   All 64-bit constants are parsed via fromHex64 for 32-bit SML/NJ portability. *)

structure KeccakCore =
struct
  val rc : Word64.word vector = Vector.fromList (List.map DigestUtil.fromHex64 [
    "0000000000000001", "0000000000008082", "800000000000808a", "8000000080008000",
    "000000000000808b", "0000000080000001", "8000000080008081", "8000000000008009",
    "000000000000008a", "0000000000000088", "0000000080008009", "000000008000000a",
    "000000008000808b", "800000000000008b", "8000000000008089", "8000000000008003",
    "8000000000008002", "8000000000000080", "000000000000800a", "800000008000000a",
    "8000000080008081", "8000000000008080", "0000000080000001", "8000000080008008"])

  val rhoOffsets : int vector = Vector.fromList [
     0,  1, 62, 28, 27,
    36, 44,  6, 55, 20,
     3, 10, 43, 25, 39,
    41, 45, 15, 21,  8,
    18,  2, 61, 56, 14]

  fun rotl64 (x : Word64.word, n : int) : Word64.word =
    if n = 0 then x
    else Word64.orb (Word64.<< (x, Word.fromInt n), Word64.>> (x, Word.fromInt (64 - n)))

  fun permute (st : Word64.word array) : unit =
    let
      val c = Array.array (5, 0w0 : Word64.word)
      val b = Array.array (25, 0w0 : Word64.word)
      fun round r =
        if r = 24 then ()
        else
          let
            (* Theta *)
            fun theta1 x =
              if x = 5 then ()
              else
                (Array.update (c, x,
                   Word64.xorb (Array.sub (st, x),
                   Word64.xorb (Array.sub (st, x + 5),
                   Word64.xorb (Array.sub (st, x + 10),
                   Word64.xorb (Array.sub (st, x + 15), Array.sub (st, x + 20))))));
                 theta1 (x + 1))
            val () = theta1 0
            fun theta2 x =
              if x = 5 then ()
              else
                let
                  val d = Word64.xorb (Array.sub (c, (x + 4) mod 5), rotl64 (Array.sub (c, (x + 1) mod 5), 1))
                  fun col y =
                    if y = 25 then ()
                    else (Array.update (st, x + y, Word64.xorb (Array.sub (st, x + y), d)); col (y + 5))
                in col 0; theta2 (x + 1) end
            val () = theta2 0
            (* Rho and Pi *)
            fun rhopi (x, y) =
              if y = 5 then ()
              else if x = 5 then rhopi (0, y + 1)
              else
                let
                  val idx = x + 5 * y
                  val nx = y
                  val ny = (2 * x + 3 * y) mod 5
                  val off = Vector.sub (rhoOffsets, idx)
                in
                  Array.update (b, nx + 5 * ny, rotl64 (Array.sub (st, idx), off));
                  rhopi (x + 1, y)
                end
            val () = rhopi (0, 0)
            (* Chi *)
            fun chi (x, y) =
              if y = 25 then ()
              else if x = 5 then chi (0, y + 5)
              else
                let
                  val b0 = Array.sub (b, x + y)
                  val b1 = Array.sub (b, ((x + 1) mod 5) + y)
                  val b2 = Array.sub (b, ((x + 2) mod 5) + y)
                in
                  Array.update (st, x + y, Word64.xorb (b0, Word64.andb (Word64.notb b1, b2)));
                  chi (x + 1, y)
                end
            val () = chi (0, 0)
            (* Iota *)
            val () = Array.update (st, 0, Word64.xorb (Array.sub (st, 0), Vector.sub (rc, r)))
          in
            round (r + 1)
          end
    in
      round 0
    end

  type context = {
    rate : int,
    state : Word64.word vector,
    pending : Word8Vector.vector
  }

  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val zeroState : Word64.word vector = Vector.tabulate (25, fn _ => 0w0 : Word64.word)

  fun initContext (rate : int) : context =
    {rate = rate, state = zeroState, pending = emptyBytes}

  fun xorBlockInto (st : Word64.word array, rate : int, getByte : int -> Word8.word) : unit =
    let
      val lanes = rate div 8
      fun loadLane i =
        if i = lanes then ()
        else
          let
            val base = 8 * i
            fun b k = Word64.<< (Word64.fromInt (Word8.toInt (getByte (base + k))), Word.fromInt (8 * k))
            val w =
              Word64.orb (Word64.orb (Word64.orb (b 0, b 1), Word64.orb (b 2, b 3)),
                          Word64.orb (Word64.orb (b 4, b 5), Word64.orb (b 6, b 7)))
          in
            Array.update (st, i, Word64.xorb (Array.sub (st, i), w));
            loadLane (i + 1)
          end
    in
      loadLane 0;
      permute st
    end

  fun absorbSlice (c as {rate, state, pending} : context, sl : Word8VectorSlice.slice) : context =
    let
      val (v, start, n) = Word8VectorSlice.base sl
    in
      if n = 0 then c
      else
        let
          val plen = Word8Vector.length pending
        in
          if n < rate - plen then
            {rate = rate, state = state,
             pending = Word8Vector.tabulate (plen + n, fn i =>
               if i < plen then Word8Vector.sub (pending, i)
               else Word8Vector.sub (v, start + i - plen))}
          else
            let
              val st = Array.tabulate (25, fn i => Vector.sub (state, i))
              val (pos, rem) =
                if plen = 0 then (start, n)
                else
                  let
                    val take = rate - plen
                    val () = xorBlockInto (st, rate, fn i =>
                      if i < plen then Word8Vector.sub (pending, i)
                      else Word8Vector.sub (v, start + i - plen))
                  in (start + take, n - take) end
              val blocks = rem div rate
              fun go j =
                if j = blocks then ()
                else
                  let val off = pos + j * rate
                  in xorBlockInto (st, rate, fn i => Word8Vector.sub (v, off + i)); go (j + 1) end
              val () = go 0
              val tailStart = pos + blocks * rate
              val tailLen = rem - blocks * rate
              val pending' =
                if tailLen = 0 then emptyBytes
                else Word8Vector.tabulate (tailLen, fn i => Word8Vector.sub (v, tailStart + i))
            in
              {rate = rate, state = Array.vector st, pending = pending'}
            end
        end
    end

  fun absorbBytes (c : context, v : Word8Vector.vector) : context =
    absorbSlice (c, Word8VectorSlice.full v)

  fun absorbStr (c : context, s : string) : context =
    absorbBytes (c, Byte.stringToBytes s)

  fun squeezeBytes (domainSep : Word8.word) (c as {rate, state, pending} : context, outLen : int) : Word8Vector.vector =
    if outLen < 0 then raise Size
    else
      let
        val st = Array.tabulate (25, fn i => Vector.sub (state, i))
        val plen = Word8Vector.length pending
        val blk = Word8Array.array (rate, 0w0)
        fun copyP i =
          if i = plen then ()
          else (Word8Array.update (blk, i, Word8Vector.sub (pending, i)); copyP (i + 1))
        val () = copyP 0
        val () = Word8Array.update (blk, plen, Word8.xorb (Word8Array.sub (blk, plen), domainSep))
        val () = Word8Array.update (blk, rate - 1, Word8.xorb (Word8Array.sub (blk, rate - 1), 0wx80))
        val () = xorBlockInto (st, rate, fn i => Word8Array.sub (blk, i))
        val out = Word8Array.array (outLen, 0w0)
        fun extract pos =
          if pos >= outLen then ()
          else
            let
              val take = Int.min (rate, outLen - pos)
              fun cp i =
                if i = take then ()
                else
                  let
                    val w = Array.sub (st, i div 8)
                    val sh = Word.fromInt ((i mod 8) * 8)
                    val b = Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, sh), 0wxFF)))
                  in
                    Word8Array.update (out, pos + i, b);
                    cp (i + 1)
                  end
              val () = cp 0
            in
              if pos + take < outLen then (permute st; extract (pos + take))
              else ()
            end
        val () = extract 0
      in
        Word8Array.vector out
      end
end

(* Sha3_224: SHA3-224 of FIPS 202.

   Implements: DIGEST *)
structure Sha3_224 :> DIGEST =
struct
  val name = "SHA3-224"
  val size = 28
  val blockSize = 144
  type context = KeccakCore.context
  val empty = KeccakCore.initContext 144
  val update = KeccakCore.absorbBytes
  val updateSlice = KeccakCore.absorbSlice
  val updateString = KeccakCore.absorbStr
  fun finish c = KeccakCore.squeezeBytes 0wx06 (c, 28)
  fun finishHex c = DigestUtil.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Sha3_256: SHA3-256 of FIPS 202.

   Implements: DIGEST *)
structure Sha3_256 :> DIGEST =
struct
  val name = "SHA3-256"
  val size = 32
  val blockSize = 136
  type context = KeccakCore.context
  val empty = KeccakCore.initContext 136
  val update = KeccakCore.absorbBytes
  val updateSlice = KeccakCore.absorbSlice
  val updateString = KeccakCore.absorbStr
  fun finish c = KeccakCore.squeezeBytes 0wx06 (c, 32)
  fun finishHex c = DigestUtil.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Sha3_384: SHA3-384 of FIPS 202.

   Implements: DIGEST *)
structure Sha3_384 :> DIGEST =
struct
  val name = "SHA3-384"
  val size = 48
  val blockSize = 104
  type context = KeccakCore.context
  val empty = KeccakCore.initContext 104
  val update = KeccakCore.absorbBytes
  val updateSlice = KeccakCore.absorbSlice
  val updateString = KeccakCore.absorbStr
  fun finish c = KeccakCore.squeezeBytes 0wx06 (c, 48)
  fun finishHex c = DigestUtil.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Sha3_512: SHA3-512 of FIPS 202.

   Implements: DIGEST *)
structure Sha3_512 :> DIGEST =
struct
  val name = "SHA3-512"
  val size = 64
  val blockSize = 72
  type context = KeccakCore.context
  val empty = KeccakCore.initContext 72
  val update = KeccakCore.absorbBytes
  val updateSlice = KeccakCore.absorbSlice
  val updateString = KeccakCore.absorbStr
  fun finish c = KeccakCore.squeezeBytes 0wx06 (c, 64)
  fun finishHex c = DigestUtil.toHex (finish c)
  fun digest v = finish (update (empty, v))
  fun digestSlice sl = finish (updateSlice (empty, sl))
  fun digestString s = finish (updateString (empty, s))
  fun digestHex v = DigestUtil.toHex (digest v)
end

(* Shake128: SHAKE128 extendable-output function of FIPS 202.

   Implements: XOF *)
structure Shake128 :> XOF =
struct
  val name = "SHAKE128"
  val rate = 168
  type context = KeccakCore.context
  val empty = KeccakCore.initContext 168
  val absorb = KeccakCore.absorbStr
  val absorbBytes = KeccakCore.absorbBytes
  val absorbSlice = KeccakCore.absorbSlice
  val squeeze = KeccakCore.squeezeBytes 0wx1F
  fun hashBytes (v, outLen) = squeeze (absorbBytes (empty, v), outLen)
end

(* Shake256: SHAKE256 extendable-output function of FIPS 202 (also required by Ed448).

   Implements: XOF *)
structure Shake256 :> XOF =
struct
  val name = "SHAKE256"
  val rate = 136
  type context = KeccakCore.context
  val empty = KeccakCore.initContext 136
  val absorb = KeccakCore.absorbStr
  val absorbBytes = KeccakCore.absorbBytes
  val absorbSlice = KeccakCore.absorbSlice
  val squeeze = KeccakCore.squeezeBytes 0wx1F
  fun hashBytes (v, outLen) = squeeze (absorbBytes (empty, v), outLen)
end
