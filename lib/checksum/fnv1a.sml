(* Portable 32-bit and 64-bit FNV-1a non-cryptographic hashes. *)

(* Implements: CHECKSUM where type value = Word32.word *)
structure Fnv1a32 :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0wx811C9DC5
  val prime : Word32.word = 0wx01000193

  fun updateByte (h : value, b : Word8.word) : value =
    Word32.* (Word32.xorb (h, Word32.fromInt (Word8.toInt b)), prime)

  fun updateSlice (h : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun tail (i, acc) =
        if i >= stop then acc
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
          in
            tail (i + 1, Word32.* (Word32.xorb (acc, b), prime))
          end
      fun go (i, acc) =
        if stop - i >= 4 then
          let
            val h1 = Word32.* (Word32.xorb (acc, Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))), prime)
            val h2 = Word32.* (Word32.xorb (h1, Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))), prime)
            val h3 = Word32.* (Word32.xorb (h2, Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))), prime)
            val h4 = Word32.* (Word32.xorb (h3, Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))), prime)
          in
            go (i + 4, h4)
          end
        else tail (i, acc)
    in
      go (start, h)
    end

  fun update (h : value, v : Word8Vector.vector) : value =
    updateSlice (h, Word8VectorSlice.full v)

  fun updateArraySlice (h : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun tail (i, acc) =
        if i >= stop then acc
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
          in
            tail (i + 1, Word32.* (Word32.xorb (acc, b), prime))
          end
      fun go (i, acc) =
        if stop - i >= 4 then
          let
            val h1 = Word32.* (Word32.xorb (acc, Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))), prime)
            val h2 = Word32.* (Word32.xorb (h1, Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 1)))), prime)
            val h3 = Word32.* (Word32.xorb (h2, Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 2)))), prime)
            val h4 = Word32.* (Word32.xorb (h3, Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 3)))), prime)
          in
            go (i + 4, h4)
          end
        else tail (i, acc)
    in
      go (start, h)
    end

  fun finish (h : value) : value = h

  fun compute (v : Word8Vector.vector) : value =
    update (init, v)

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    updateSlice (init, sl)

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end

(* Implements: CHECKSUM where type value = Word64.word *)
structure Fnv1a64 :> CHECKSUM where type value = Word64.word =
struct
  type value = Word64.word

  val init : value = ChecksumUtil.fromHex64 "CBF29CE484222325"
  val prime : Word64.word = ChecksumUtil.fromHex64 "00000100000001B3"

  fun updateByte (h : value, b : Word8.word) : value =
    Word64.* (Word64.xorb (h, Word64.fromInt (Word8.toInt b)), prime)

  fun updateSlice (h : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun tail (i, acc) =
        if i >= stop then acc
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
          in
            tail (i + 1, Word64.* (Word64.xorb (acc, b), prime))
          end
      fun go (i, acc) =
        if stop - i >= 4 then
          let
            val h1 = Word64.* (Word64.xorb (acc, Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))), prime)
            val h2 = Word64.* (Word64.xorb (h1, Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))), prime)
            val h3 = Word64.* (Word64.xorb (h2, Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))), prime)
            val h4 = Word64.* (Word64.xorb (h3, Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))), prime)
          in
            go (i + 4, h4)
          end
        else tail (i, acc)
    in
      go (start, h)
    end

  fun update (h : value, v : Word8Vector.vector) : value =
    updateSlice (h, Word8VectorSlice.full v)

  fun updateArraySlice (h : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun tail (i, acc) =
        if i >= stop then acc
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
          in
            tail (i + 1, Word64.* (Word64.xorb (acc, b), prime))
          end
      fun go (i, acc) =
        if stop - i >= 4 then
          let
            val h1 = Word64.* (Word64.xorb (acc, Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i)))), prime)
            val h2 = Word64.* (Word64.xorb (h1, Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i + 1)))), prime)
            val h3 = Word64.* (Word64.xorb (h2, Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i + 2)))), prime)
            val h4 = Word64.* (Word64.xorb (h3, Word64.fromInt (Word8.toInt (Word8Array.sub (arr, i + 3)))), prime)
          in
            go (i + 4, h4)
          end
        else tail (i, acc)
    in
      go (start, h)
    end

  fun finish (h : value) : value = h

  fun compute (v : Word8Vector.vector) : value =
    update (init, v)

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    updateSlice (init, sl)

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end
