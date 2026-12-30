(* ECMA-182 CRC-64-XZ (reflected polynomial 0xC96C5795D7870F42, init/xorout
   0xFFFFFFFFFFFFFFFF) with slicing-by-4 lookup tables. *)

(* Implements: CHECKSUM where type value = Word64.word *)
structure Crc64Xz :> CHECKSUM where type value = Word64.word =
struct
  type value = Word64.word

  val poly : Word64.word = ChecksumUtil.fromHex64 "C96C5795D7870F42"
  val init : value = ChecksumUtil.fromHex64 "FFFFFFFFFFFFFFFF"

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

  val table0 : Word64.word vector = Vector.tabulate (256, entryFor)

  fun nextTable (prev : Word64.word vector) : Word64.word vector =
    Vector.tabulate (256, fn i =>
      let
        val c = Vector.sub (prev, i)
        val idx = Word8.toInt (Word8.fromLarge (Word64.toLarge c))
      in
        Word64.xorb (Word64.>> (c, 0w8), Vector.sub (table0, idx))
      end)

  val table1 : Word64.word vector = nextTable table0
  val table2 : Word64.word vector = nextTable table1
  val table3 : Word64.word vector = nextTable table2

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val lo = Word8.fromLarge (Word64.toLarge crc)
      val idx = Word8.toInt (Word8.xorb (lo, b))
    in
      Word64.xorb (Word64.>> (crc, 0w8), Vector.sub (table0, idx))
    end

  fun updateRange (crc : value, v : Word8Vector.vector, start : int, stop : int) : value =
    let
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val lo = Word8.fromLarge (Word64.toLarge c)
            val idx = Word8.toInt (Word8.xorb (lo, Word8Vector.sub (v, i)))
          in
            tail (i + 1, Word64.xorb (Word64.>> (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val lo = Word32.fromLarge (Word64.toLarge c)
            val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.andb (lo, 0wxFF), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (lo, 0w8), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (lo, 0w16), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.>> (lo, 0w24), b3))
            val t =
              Word64.xorb (Word64.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word64.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, Word64.xorb (Word64.>> (c, 0w32), t))
          end
        else tail (i, c)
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
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val lo = Word8.fromLarge (Word64.toLarge c)
            val idx = Word8.toInt (Word8.xorb (lo, Word8Array.sub (arr, i)))
          in
            tail (i + 1, Word64.xorb (Word64.>> (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val lo = Word32.fromLarge (Word64.toLarge c)
            val b0 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.andb (lo, 0wxFF), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (lo, 0w8), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (lo, 0w16), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.>> (lo, 0w24), b3))
            val t =
              Word64.xorb (Word64.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word64.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, Word64.xorb (Word64.>> (c, 0w32), t))
          end
        else tail (i, c)
    in
      go (start, crc)
    end

  fun finish (crc : value) : value =
    Word64.xorb (crc, init)

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end
