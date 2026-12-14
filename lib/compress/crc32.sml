(* IEEE 802.3 CRC-32 (RFC 1952): reflected polynomial 0xEDB88320 with a
   256-entry lookup table.

   Implements: CRC32 *)
structure Crc32 : CRC32 =
struct
  val poly : Word32.word = 0wxEDB88320
  val init : Word32.word = 0wxFFFFFFFF

  fun entryFor i =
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

  fun updateByte (crc, b) =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (crc, bw), 0wxFF))
    in
      Word32.xorb (Word32.>> (crc, 0w8), Vector.sub (table, idx))
    end

  fun updateRange (crc, v, start, stop) =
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

  fun updateSlice (crc, sl) =
    let
      val (v, start, len) = Word8VectorSlice.base sl
    in
      updateRange (crc, v, start, start + len)
    end

  fun update (crc, v) =
    updateRange (crc, v, 0, Word8Vector.length v)

  fun finish crc = Word32.xorb (crc, 0wxFFFFFFFF)

  fun compute v = finish (update (init, v))

  fun computeString s = compute (Byte.stringToBytes s)
end
