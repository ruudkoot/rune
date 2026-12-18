(* 32-bit CRC-32 checksums:
   - Crc32: IEEE 802.3 (RFC 1952, reflected 0xEDB88320, init/xorout 0xFFFFFFFF)
   - Crc32Ogg: RFC 3533 Ogg (MSB-first 0x04C11DB7, init 0, no final XOR)
   - Crc32Bzip2: BZip2 (MSB-first 0x04C11DB7, init/xorout 0xFFFFFFFF) *)

(* Implements: CRC32 *)
structure Crc32 :> CRC32 =
struct
  type value = Word32.word

  val poly : Word32.word = 0wxEDB88320
  val init : value = 0wxFFFFFFFF

  fun entryFor (i : int) : Word32.word =
    let
      fun step (0, c) = c
        | step (k, c) =
            if Word32.andb (c, 0w1) <> 0w0 then
              step (k - 1, Word32.xorb (Word32.>> (c, 0w1), poly))
            else
              step (k - 1, Word32.>> (c, 0w1))
    in
      step (8, Word32.fromInt i)
    end

  val table : Word32.word vector = Vector.tabulate (256, entryFor)

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (crc, bw), 0wxFF))
    in
      Word32.xorb (Word32.>> (crc, 0w8), Vector.sub (table, idx))
    end

  fun updateRange (crc : value, v : Word8Vector.vector, start : int, stop : int) : value =
    let
      fun go (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
            val c' = Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table, idx))
          in
            go (i + 1, c')
          end
    in
      go (start, crc)
    end

  fun updateSlice (crc : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
    in
      updateRange (crc, v, start, start + len)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateRange (crc, v, 0, Word8Vector.length v)

  fun updateArraySlice (crc : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun go (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
            val c' = Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table, idx))
          in
            go (i + 1, c')
          end
    in
      go (start, crc)
    end

  fun finish (crc : value) : value = Word32.xorb (crc, 0wxFFFFFFFF)

  fun compute (v : Word8Vector.vector) : value = finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value = finish (updateSlice (init, sl))

  fun computeString (s : string) : value = compute (Byte.stringToBytes s)

  fun gf2MatrixTimes (mat : Word32.word array, vec : Word32.word) : Word32.word =
    let
      fun go (i, v, sum) =
        if v = 0w0 then sum
        else
          let
            val sum' =
              if Word32.andb (v, 0w1) <> 0w0 then
                Word32.xorb (sum, Array.sub (mat, i))
              else sum
          in
            go (i + 1, Word32.>> (v, 0w1), sum')
          end
    in
      go (0, vec, 0w0)
    end

  fun gf2MatrixSquare (dst : Word32.word array, mat : Word32.word array) : unit =
    let
      fun go i =
        if i >= 32 then ()
        else
          (Array.update (dst, i, gf2MatrixTimes (mat, Array.sub (mat, i)));
           go (i + 1))
    in
      go 0
    end

  fun combine (crc1 : Word32.word, crc2 : Word32.word, len2 : IntInf.int) : Word32.word =
    if IntInf.< (len2, 0) then raise Domain
    else if len2 = 0 then crc1
    else
      let
        val odd = Array.array (32, 0w0 : Word32.word)
        val even = Array.array (32, 0w0 : Word32.word)
        val () = Array.update (odd, 0, poly)
        fun initRows (n, row) =
          if n >= 32 then ()
          else
            (Array.update (odd, n, row);
             initRows (n + 1, Word32.<< (row, 0w1)))
        val () = initRows (1, 0w1)
        val () = gf2MatrixSquare (even, odd)
        val () = gf2MatrixSquare (odd, even)
        fun loop (c1, rem) =
          let
            val () = gf2MatrixSquare (even, odd)
            val c1 =
              if IntInf.rem (rem, 2) <> 0 then gf2MatrixTimes (even, c1) else c1
            val rem = IntInf.quot (rem, 2)
          in
            if rem = 0 then c1
            else
              let
                val () = gf2MatrixSquare (odd, even)
                val c1 =
                  if IntInf.rem (rem, 2) <> 0 then gf2MatrixTimes (odd, c1) else c1
                val rem = IntInf.quot (rem, 2)
              in
                if rem = 0 then c1 else loop (c1, rem)
              end
          end
        val shifted = loop (crc1, len2)
      in
        Word32.xorb (shifted, crc2)
      end
end

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc32Ogg :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0w0

  val table : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word32.andb (r, 0wx80000000)
              val r1 = Word32.<< (r, 0w1)
            in
              step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx04C11DB7) else r1)
            end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w24))
      end)

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (Word32.>> (crc, 0w24), bw), 0wxFF))
    in
      Word32.xorb (Word32.<< (crc, 0w8), Vector.sub (table, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun go (i, c) =
        if i >= stop then c
        else go (i + 1, updateByte (c, Word8Vector.sub (v, i)))
    in
      go (start, crc0)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun go (i, c) =
        if i >= stop then c
        else go (i + 1, updateByte (c, Word8Array.sub (arr, i)))
    in
      go (start, crc0)
    end

  fun finish (crc : value) : value = crc

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc32Bzip2 :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0wxFFFFFFFF

  val table : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word32.andb (r, 0wx80000000)
              val r1 = Word32.<< (r, 0w1)
            in
              step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx04C11DB7) else r1)
            end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w24))
      end)

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (Word32.>> (crc, 0w24), bw), 0wxFF))
    in
      Word32.xorb (Word32.<< (crc, 0w8), Vector.sub (table, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun go (i, c) =
        if i >= stop then c
        else go (i + 1, updateByte (c, Word8Vector.sub (v, i)))
    in
      go (start, crc0)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun go (i, c) =
        if i >= stop then c
        else go (i + 1, updateByte (c, Word8Array.sub (arr, i)))
    in
      go (start, crc0)
    end

  fun finish (crc : value) : value = Word32.xorb (crc, 0wxFFFFFFFF)

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end
