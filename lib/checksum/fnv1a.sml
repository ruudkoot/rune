(* Portable 32-bit and 64-bit FNV-1a non-cryptographic hashes. *)

(* Implements: FNV1A *)
structure Fnv1a :> FNV1A =
struct
  val init32 : Word32.word = 0wx811C9DC5
  val prime32 : Word32.word = 0wx01000193

  (* Parse 64-bit constants at runtime so SML/NJ 110.99.9 32-bit does not
     corrupt bits 30 and 31 of the low half via compile-time literal folding. *)
  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => 0w0

  val init64 : Word64.word = fromHex64 "CBF29CE484222325"
  val prime64 : Word64.word = fromHex64 "00000100000001B3"

  fun updateByte32 (h : Word32.word, b : Word8.word) : Word32.word =
    Word32.* (Word32.xorb (h, Word32.fromInt (Word8.toInt b)), prime32)

  fun updateSlice32 (h : Word32.word, sl : Word8VectorSlice.slice) : Word32.word =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun go (i, acc) =
        if i >= stop then acc
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
          in
            go (i + 1, Word32.* (Word32.xorb (acc, b), prime32))
          end
    in
      go (start, h)
    end

  fun hash32 (s : string) : Word32.word =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val b = Word32.fromInt (Char.ord (String.sub (s, i)))
          in
            go (i + 1, Word32.* (Word32.xorb (acc, b), prime32))
          end
    in
      go (0, init32)
    end

  fun hashBytes32 (v : Word8Vector.vector) : Word32.word =
    updateSlice32 (init32, Word8VectorSlice.full v)

  fun updateByte64 (h : Word64.word, b : Word8.word) : Word64.word =
    Word64.* (Word64.xorb (h, Word64.fromInt (Word8.toInt b)), prime64)

  fun updateSlice64 (h : Word64.word, sl : Word8VectorSlice.slice) : Word64.word =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun go (i, acc) =
        if i >= stop then acc
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
          in
            go (i + 1, Word64.* (Word64.xorb (acc, b), prime64))
          end
    in
      go (start, h)
    end

  fun hash64 (s : string) : Word64.word =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val b = Word64.fromInt (Char.ord (String.sub (s, i)))
          in
            go (i + 1, Word64.* (Word64.xorb (acc, b), prime64))
          end
    in
      go (0, init64)
    end

  fun hashBytes64 (v : Word8Vector.vector) : Word64.word =
    updateSlice64 (init64, Word8VectorSlice.full v)
end
