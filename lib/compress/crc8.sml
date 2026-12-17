(* 8-bit CRC-8/SMBUS/FLAC (MSB-first polynomial 0x07, init 0x00, Check = 0xF4)
   (docs/plans/lib/flac.md, M1).

   Implements: CRC8 *)
structure Crc8 :> CRC8 =
struct
  val init : Word8.word = 0wx00

  val table : Word8Vector.vector =
    Word8Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then Word8.fromInt r
          else
            let
              val hi = r >= 128
              val r1 = (r * 2) mod 256
            in step (k + 1, if hi then Word.toInt (Word.xorb (Word.fromInt r1, 0wx07)) else r1) end
      in step (0, i) end)

  fun updateByte (crc : Word8.word, b : Word8.word) : Word8.word =
    Word8Vector.sub (table, Word8.toInt (Word8.xorb (crc, b)))

  fun updateSlice (crc0 : Word8.word, sl : Word8VectorSlice.slice) : Word8.word =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else lp (i + 1, Word8Vector.sub (table, Word8.toInt (Word8.xorb (c, Word8Vector.sub (v, i)))))
    in lp (start, crc0) end

  fun update (crc, v) = updateSlice (crc, Word8VectorSlice.full v)
  fun compute v = update (init, v)
  fun computeSlice sl = updateSlice (init, sl)
end
