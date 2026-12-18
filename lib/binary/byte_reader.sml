(* Bounds-checked sequential cursor over `Word8VectorSlice.slice` (`lib/binary`).

   Implements: BYTE_READER *)
structure ByteReader :> BYTE_READER =
struct
  type t = {
    vec : Word8Vector.vector,
    base : int,
    len : int,
    pos : int
  }

  exception Truncated of {offset : int, wanted : int, remaining : int}

  fun fromSlice (sl : Word8VectorSlice.slice) : t =
    let
      val (vec, base, len) = Word8VectorSlice.base sl
    in
      {vec = vec, base = base, len = len, pos = 0}
    end

  fun fromVector (v : Word8Vector.vector) : t =
    {vec = v, base = 0, len = Word8Vector.length v, pos = 0}

  fun offset (r : t) : int = #pos r

  fun remaining (r : t) : int = #len r - #pos r

  fun isEmpty (r : t) : bool = #pos r >= #len r

  fun need (r : t, n : int) : unit =
    let
      val rem = #len r - #pos r
    in
      if n > rem then
        raise Truncated {offset = #pos r, wanted = n, remaining = rem}
      else ()
    end

  fun advance (r : t, n : int) : t =
    {vec = #vec r, base = #base r, len = #len r, pos = #pos r + n}

  fun skip (r : t, n : int) : t =
    if n < 0 then raise Domain
    else (need (r, n); advance (r, n))

  fun readSlice (r : t, n : int) : Word8VectorSlice.slice * t =
    if n < 0 then raise Domain
    else
      (need (r, n);
       (Word8VectorSlice.slice (#vec r, #base r + #pos r, SOME n), advance (r, n)))

  fun readBytes (r : t, n : int) : Word8Vector.vector * t =
    let
      val (sl, r') = readSlice (r, n)
    in
      (Word8VectorSlice.vector sl, r')
    end

  fun readU8 (r : t) : int * t =
    (need (r, 1); (Binary.getU8 (#vec r, #base r + #pos r), advance (r, 1)))

  fun readU16BE (r : t) : int * t =
    (need (r, 2); (Binary.getU16BE (#vec r, #base r + #pos r), advance (r, 2)))

  fun readU16LE (r : t) : int * t =
    (need (r, 2); (Binary.getU16LE (#vec r, #base r + #pos r), advance (r, 2)))

  fun readU32BE (r : t) : Word32.word * t =
    (need (r, 4); (Binary.getU32BE (#vec r, #base r + #pos r), advance (r, 4)))

  fun readU32LE (r : t) : Word32.word * t =
    (need (r, 4); (Binary.getU32LE (#vec r, #base r + #pos r), advance (r, 4)))

  fun readU64BE (r : t) : Word64.word * t =
    (need (r, 8); (Binary.getU64BEW (#vec r, #base r + #pos r), advance (r, 8)))

  fun readU64LE (r : t) : Word64.word * t =
    (need (r, 8); (Binary.getU64LEW (#vec r, #base r + #pos r), advance (r, 8)))

  fun readF32BE (r : t) : real * t =
    (need (r, 4); (BinaryFloat.getF32BE (#vec r, #base r + #pos r), advance (r, 4)))

  fun readF32LE (r : t) : real * t =
    (need (r, 4); (BinaryFloat.getF32LE (#vec r, #base r + #pos r), advance (r, 4)))

  fun readF64BE (r : t) : real * t =
    (need (r, 8); (BinaryFloat.getF64BE (#vec r, #base r + #pos r), advance (r, 8)))

  fun readF64LE (r : t) : real * t =
    (need (r, 8); (BinaryFloat.getF64LE (#vec r, #base r + #pos r), advance (r, 8)))
end
