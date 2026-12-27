(* 8-bit CRC-8/SMBUS/FLAC (MSB-first polynomial 0x07, init 0x00, Check = 0xF4). *)

(* Implements: CHECKSUM where type value = Word8.word *)
structure Crc8 :> CHECKSUM where type value = Word8.word =
struct
  type value = Word8.word

  val init : value = 0wx00

  val table : Word8Vector.vector =
    Word8Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word8.andb (r, 0wx80) <> 0wx00
              val r1 = Word8.<< (r, 0w1)
            in
              step (k + 1, if hi then Word8.xorb (r1, 0wx07) else r1)
            end
      in
        step (0, Word8.fromInt i)
      end)

  fun updateByte (crc : value, b : Word8.word) : value =
    Word8Vector.sub (table, Word8.toInt (Word8.xorb (crc, b)))

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else tail (i + 1, Word8Vector.sub (table, Word8.toInt (Word8.xorb (c, Word8Vector.sub (v, i)))))
      fun lp (i, c) =
        if stop - i >= 4 then
          let
            val c1 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c, Word8Vector.sub (v, i))))
            val c2 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c1, Word8Vector.sub (v, i + 1))))
            val c3 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c2, Word8Vector.sub (v, i + 2))))
            val c4 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c3, Word8Vector.sub (v, i + 3))))
          in
            lp (i + 4, c4)
          end
        else tail (i, c)
    in
      lp (start, crc0)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else tail (i + 1, Word8Vector.sub (table, Word8.toInt (Word8.xorb (c, Word8Array.sub (arr, i)))))
      fun lp (i, c) =
        if stop - i >= 4 then
          let
            val c1 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c, Word8Array.sub (arr, i))))
            val c2 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c1, Word8Array.sub (arr, i + 1))))
            val c3 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c2, Word8Array.sub (arr, i + 2))))
            val c4 = Word8Vector.sub (table, Word8.toInt (Word8.xorb (c3, Word8Array.sub (arr, i + 3))))
          in
            lp (i + 4, c4)
          end
        else tail (i, c)
    in
      lp (start, crc0)
    end

  fun finish (crc : value) : value = crc

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end
