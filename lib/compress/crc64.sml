(* ECMA-182 CRC-64-XZ (reflected polynomial 0xC96C5795D7870F42, init/xorout
   0xFFFFFFFFFFFFFFFF) with a 256-entry lookup table.

   Implements: CRC64 *)
structure Crc64 :> CRC64 =
struct
  val poly : Word64.word = 0wxC96C5795D7870F42
  val xzInit : Word64.word = 0wxFFFFFFFFFFFFFFFF

  fun entryFor (i : int) : Word64.word =
    let
      fun step (0, c) = c
        | step (k, c) =
            if Word64.andb (c, 0w1) <> 0w0 then
              step (k - 1, Word64.xorb (Word64.>> (c, 0w1), poly))
            else
              step (k - 1, Word64.>> (c, 0w1))
    in
      step (8, Word64.fromInt i)
    end

  val table : Word64.word vector = Vector.tabulate (256, entryFor)

  fun xzUpdateByte (crc : Word64.word, b : Word8.word) : Word64.word =
    let
      val bw = Word64.fromInt (Word8.toInt b)
      val idx = Word64.toInt (Word64.andb (Word64.xorb (crc, bw), 0wxFF))
    in
      Word64.xorb (Word64.>> (crc, 0w8), Vector.sub (table, idx))
    end

  fun updateRange (crc : Word64.word, v : Word8Vector.vector, start : int, stop : int) : Word64.word =
    let
      fun go (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word64.toInt (Word64.andb (Word64.xorb (c, bw), 0wxFF))
            val c' = Word64.xorb (Word64.>> (c, 0w8), Vector.sub (table, idx))
          in
            go (i + 1, c')
          end
    in
      go (start, crc)
    end

  fun xzUpdateSlice (crc : Word64.word, sl : Word8VectorSlice.slice) : Word64.word =
    let
      val (v, start, len) = Word8VectorSlice.base sl
    in
      updateRange (crc, v, start, start + len)
    end

  fun xzUpdate (crc : Word64.word, v : Word8Vector.vector) : Word64.word =
    updateRange (crc, v, 0, Word8Vector.length v)

  fun xzUpdateArraySlice (crc : Word64.word, sl : Word8ArraySlice.slice) : Word64.word =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun go (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word64.toInt (Word64.andb (Word64.xorb (c, bw), 0wxFF))
            val c' = Word64.xorb (Word64.>> (c, 0w8), Vector.sub (table, idx))
          in
            go (i + 1, c')
          end
    in
      go (start, crc)
    end

  fun xzFinalize (crc : Word64.word) : Word64.word =
    Word64.xorb (crc, 0wxFFFFFFFFFFFFFFFF)

  fun xzCompute (v : Word8Vector.vector) : Word64.word =
    xzFinalize (xzUpdate (xzInit, v))

  fun xzComputeSlice (sl : Word8VectorSlice.slice) : Word64.word =
    xzFinalize (xzUpdateSlice (xzInit, sl))

  fun xzComputeString (s : string) : Word64.word =
    xzCompute (Byte.stringToBytes s)
end
