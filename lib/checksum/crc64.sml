(* ECMA-182 CRC-64-XZ (reflected polynomial 0xC96C5795D7870F42, init/xorout
   0xFFFFFFFFFFFFFFFF) with a 256-entry lookup table. *)

(* Implements: CHECKSUM where type value = Word64.word *)
structure Crc64Xz :> CHECKSUM where type value = Word64.word =
struct
  type value = Word64.word

  (* Parse 64-bit constants at runtime so SML/NJ 110.99.9 32-bit does not
     corrupt bits 30 and 31 of the low half via compile-time literal folding. *)
  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => 0w0

  val poly : Word64.word = fromHex64 "C96C5795D7870F42"
  val init : value = fromHex64 "FFFFFFFFFFFFFFFF"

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

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word64.fromInt (Word8.toInt b)
      val idx = Word64.toInt (Word64.andb (Word64.xorb (crc, bw), 0wxFF))
    in
      Word64.xorb (Word64.>> (crc, 0w8), Vector.sub (table, idx))
    end

  fun updateRange (crc : value, v : Word8Vector.vector, start : int, stop : int) : value =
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
            val bw = Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word64.toInt (Word64.andb (Word64.xorb (c, bw), 0wxFF))
            val c' = Word64.xorb (Word64.>> (c, 0w8), Vector.sub (table, idx))
          in
            go (i + 1, c')
          end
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
