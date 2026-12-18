(* Portable big-endian and little-endian binary integer codecs, byte swaps, and bit reversal.

   Area: Data structures, binary, and I/O *)
signature BINARY =
sig
  (* Byte order for multi-byte integer codecs. *)
  datatype order = BigEndian | LittleEndian

  (* `getU8 (v, i)` reads unsigned 8-bit integer at byte offset `i`.

     Raises: `Subscript` if `i` is out of bounds. *)
  val getU8 : Word8Vector.vector * int -> int

  (* `getI8 (v, i)` reads two's-complement signed 8-bit integer (`~128..127`) at offset `i`. *)
  val getI8 : Word8Vector.vector * int -> int

  (* `getU16BE (v, i)` reads unsigned 16-bit big-endian integer at offset `i`.

     Example: `Binary.getU16BE (Word8Vector.fromList [0wx12, 0wx34], 0) = 0x1234` *)
  val getU16BE : Word8Vector.vector * int -> int

  (* `getU16LE (v, i)` reads unsigned 16-bit little-endian integer at offset `i`. *)
  val getU16LE : Word8Vector.vector * int -> int

  (* `getI16BE (v, i)` reads signed 16-bit big-endian integer (`~32768..32767`) at offset `i`. *)
  val getI16BE : Word8Vector.vector * int -> int

  (* `getI16LE (v, i)` reads signed 16-bit little-endian integer (`~32768..32767`) at offset `i`. *)
  val getI16LE : Word8Vector.vector * int -> int

  (* `getU24BE (v, i)` reads unsigned 24-bit big-endian integer at offset `i`. *)
  val getU24BE : Word8Vector.vector * int -> int

  (* `getU24LE (v, i)` reads unsigned 24-bit little-endian integer at offset `i`.

     Example: `Binary.getU24LE (Word8Vector.fromList [0wx56, 0wx34, 0wx12], 0) = 0x123456` *)
  val getU24LE : Word8Vector.vector * int -> int

  (* `getI24BE (v, i)` reads signed 24-bit big-endian integer (`~8388608..8388607`) at offset `i`.

     Example: `Binary.getI24BE (Word8Vector.fromList [0wxFF, 0wxFF, 0wxFF], 0) = ~1` *)
  val getI24BE : Word8Vector.vector * int -> int

  (* `getI24LE (v, i)` reads signed 24-bit little-endian integer (`~8388608..8388607`) at offset `i`.

     Example: `Binary.getI24LE (Word8Vector.fromList [0wx00, 0wx00, 0wx80], 0) = ~8388608` *)
  val getI24LE : Word8Vector.vector * int -> int

  (* `getU32BE (v, i)` reads unsigned 32-bit big-endian word at offset `i`. *)
  val getU32BE : Word8Vector.vector * int -> Word32.word

  (* `getU32LE (v, i)` reads unsigned 32-bit little-endian word at offset `i`. *)
  val getU32LE : Word8Vector.vector * int -> Word32.word

  (* `getI32BE (v, i)` reads signed 32-bit big-endian `Int32.int` at offset `i`. *)
  val getI32BE : Word8Vector.vector * int -> Int32.int

  (* `getI32LE (v, i)` reads signed 32-bit little-endian `Int32.int` at offset `i`. *)
  val getI32LE : Word8Vector.vector * int -> Int32.int

  (* `getU64BE (v, i)` reads unsigned 64-bit big-endian `IntInf.int` at offset `i`. *)
  val getU64BE : Word8Vector.vector * int -> IntInf.int

  (* `getU64LE (v, i)` reads unsigned 64-bit little-endian `IntInf.int` at offset `i`. *)
  val getU64LE : Word8Vector.vector * int -> IntInf.int

  (* `getI64BE (v, i)` reads signed 64-bit big-endian `IntInf.int` at offset `i`. *)
  val getI64BE : Word8Vector.vector * int -> IntInf.int

  (* `getI64LE (v, i)` reads signed 64-bit little-endian `IntInf.int` at offset `i`. *)
  val getI64LE : Word8Vector.vector * int -> IntInf.int

  (* `getU64BEW (v, i)` reads unsigned 64-bit big-endian `Word64.word` at offset `i`. *)
  val getU64BEW : Word8Vector.vector * int -> Word64.word

  (* `getU64LEW (v, i)` reads unsigned 64-bit little-endian `Word64.word` at offset `i`. *)
  val getU64LEW : Word8Vector.vector * int -> Word64.word

  (* `getU16 ord (v, i)` reads unsigned 16-bit integer in byte order `ord`. *)
  val getU16 : order -> Word8Vector.vector * int -> int

  (* `getI16 ord (v, i)` reads signed 16-bit integer in byte order `ord`. *)
  val getI16 : order -> Word8Vector.vector * int -> int

  (* `getU24 ord (v, i)` reads unsigned 24-bit integer in byte order `ord`. *)
  val getU24 : order -> Word8Vector.vector * int -> int

  (* `getI24 ord (v, i)` reads signed 24-bit integer in byte order `ord`. *)
  val getI24 : order -> Word8Vector.vector * int -> int

  (* `getU32 ord (v, i)` reads unsigned 32-bit word in byte order `ord`. *)
  val getU32 : order -> Word8Vector.vector * int -> Word32.word

  (* `getI32 ord (v, i)` reads signed 32-bit integer in byte order `ord`. *)
  val getI32 : order -> Word8Vector.vector * int -> Int32.int

  (* `getU64 ord (v, i)` reads unsigned 64-bit `IntInf.int` in byte order `ord`. *)
  val getU64 : order -> Word8Vector.vector * int -> IntInf.int

  (* `getI64 ord (v, i)` reads signed 64-bit `IntInf.int` in byte order `ord`. *)
  val getI64 : order -> Word8Vector.vector * int -> IntInf.int

  (* `getU64W ord (v, i)` reads unsigned 64-bit `Word64.word` in byte order `ord`. *)
  val getU64W : order -> Word8Vector.vector * int -> Word64.word

  (* ---- Mutable array readers ---- *)

  (* `getU8Arr (a, i)` reads unsigned 8-bit integer at array offset `i`. *)
  val getU8Arr : Word8Array.array * int -> int

  (* `getI8Arr (a, i)` reads signed 8-bit integer at array offset `i`. *)
  val getI8Arr : Word8Array.array * int -> int

  (* `getU16BEArr (a, i)` reads unsigned 16-bit big-endian integer from array `a` at `i`. *)
  val getU16BEArr : Word8Array.array * int -> int

  (* `getU16LEArr (a, i)` reads unsigned 16-bit little-endian integer from array `a` at `i`. *)
  val getU16LEArr : Word8Array.array * int -> int

  (* `getI16BEArr (a, i)` reads signed 16-bit big-endian integer from array `a` at `i`. *)
  val getI16BEArr : Word8Array.array * int -> int

  (* `getI16LEArr (a, i)` reads signed 16-bit little-endian integer from array `a` at `i`. *)
  val getI16LEArr : Word8Array.array * int -> int

  (* `getU24BEArr (a, i)` reads unsigned 24-bit big-endian integer from array `a` at `i`. *)
  val getU24BEArr : Word8Array.array * int -> int

  (* `getU24LEArr (a, i)` reads unsigned 24-bit little-endian integer from array `a` at `i`. *)
  val getU24LEArr : Word8Array.array * int -> int

  (* `getI24BEArr (a, i)` reads signed 24-bit big-endian integer from array `a` at `i`. *)
  val getI24BEArr : Word8Array.array * int -> int

  (* `getI24LEArr (a, i)` reads signed 24-bit little-endian integer from array `a` at `i`. *)
  val getI24LEArr : Word8Array.array * int -> int

  (* `getU32BEArr (a, i)` reads unsigned 32-bit big-endian word from array `a` at `i`. *)
  val getU32BEArr : Word8Array.array * int -> Word32.word

  (* `getU32LEArr (a, i)` reads unsigned 32-bit little-endian word from array `a` at `i`. *)
  val getU32LEArr : Word8Array.array * int -> Word32.word

  (* `getI32BEArr (a, i)` reads signed 32-bit big-endian `Int32.int` from array `a` at `i`. *)
  val getI32BEArr : Word8Array.array * int -> Int32.int

  (* `getI32LEArr (a, i)` reads signed 32-bit little-endian `Int32.int` from array `a` at `i`. *)
  val getI32LEArr : Word8Array.array * int -> Int32.int

  (* `getU64BEArr (a, i)` reads unsigned 64-bit big-endian `IntInf.int` from array `a` at `i`. *)
  val getU64BEArr : Word8Array.array * int -> IntInf.int

  (* `getU64LEArr (a, i)` reads unsigned 64-bit little-endian `IntInf.int` from array `a` at `i`. *)
  val getU64LEArr : Word8Array.array * int -> IntInf.int

  (* `getI64BEArr (a, i)` reads signed 64-bit big-endian `IntInf.int` from array `a` at `i`. *)
  val getI64BEArr : Word8Array.array * int -> IntInf.int

  (* `getI64LEArr (a, i)` reads signed 64-bit little-endian `IntInf.int` from array `a` at `i`. *)
  val getI64LEArr : Word8Array.array * int -> IntInf.int

  (* `getU64BEWArr (a, i)` reads unsigned 64-bit big-endian `Word64.word` from array `a` at `i`. *)
  val getU64BEWArr : Word8Array.array * int -> Word64.word

  (* `getU64LEWArr (a, i)` reads unsigned 64-bit little-endian `Word64.word` from array `a` at `i`. *)
  val getU64LEWArr : Word8Array.array * int -> Word64.word

  (* `getU16Arr ord (a, i)` reads unsigned 16-bit integer from array `a` in byte order `ord`. *)
  val getU16Arr : order -> Word8Array.array * int -> int

  (* `getI16Arr ord (a, i)` reads signed 16-bit integer from array `a` in byte order `ord`. *)
  val getI16Arr : order -> Word8Array.array * int -> int

  (* `getU24Arr ord (a, i)` reads unsigned 24-bit integer from array `a` in byte order `ord`. *)
  val getU24Arr : order -> Word8Array.array * int -> int

  (* `getI24Arr ord (a, i)` reads signed 24-bit integer from array `a` in byte order `ord`. *)
  val getI24Arr : order -> Word8Array.array * int -> int

  (* `getU32Arr ord (a, i)` reads unsigned 32-bit word from array `a` in byte order `ord`. *)
  val getU32Arr : order -> Word8Array.array * int -> Word32.word

  (* `getI32Arr ord (a, i)` reads signed 32-bit `Int32.int` from array `a` in byte order `ord`. *)
  val getI32Arr : order -> Word8Array.array * int -> Int32.int

  (* `getU64Arr ord (a, i)` reads unsigned 64-bit `IntInf.int` from array `a` in byte order `ord`. *)
  val getU64Arr : order -> Word8Array.array * int -> IntInf.int

  (* `getI64Arr ord (a, i)` reads signed 64-bit `IntInf.int` from array `a` in byte order `ord`. *)
  val getI64Arr : order -> Word8Array.array * int -> IntInf.int

  (* `getU64WArr ord (a, i)` reads unsigned 64-bit `Word64.word` from array `a` in byte order `ord`. *)
  val getU64WArr : order -> Word8Array.array * int -> Word64.word

  (* ---- Writers ---- *)

  (* `setU8 (a, i, n)` writes low 8 bits of `n` at `a[i]`. *)
  val setU8 : Word8Array.array * int * int -> unit

  (* `setI8 (a, i, n)` writes low 8 bits of signed `n` at `a[i]`. *)
  val setI8 : Word8Array.array * int * int -> unit

  (* `setU16BE (a, i, n)` writes low 16 bits of `n` in big-endian order at `a[i..i+1]`. *)
  val setU16BE : Word8Array.array * int * int -> unit

  (* `setU16LE (a, i, n)` writes low 16 bits of `n` in little-endian order at `a[i..i+1]`. *)
  val setU16LE : Word8Array.array * int * int -> unit

  (* `setI16BE (a, i, n)` writes low 16 bits of signed `n` in big-endian order at `a[i..i+1]`. *)
  val setI16BE : Word8Array.array * int * int -> unit

  (* `setI16LE (a, i, n)` writes low 16 bits of signed `n` in little-endian order at `a[i..i+1]`. *)
  val setI16LE : Word8Array.array * int * int -> unit

  (* `setU24BE (a, i, n)` writes low 24 bits of `n` in big-endian order at `a[i..i+2]`. *)
  val setU24BE : Word8Array.array * int * int -> unit

  (* `setU24LE (a, i, n)` writes low 24 bits of `n` in little-endian order at `a[i..i+2]`. *)
  val setU24LE : Word8Array.array * int * int -> unit

  (* `setI24BE (a, i, n)` writes low 24 bits of signed `n` in big-endian order at `a[i..i+2]`. *)
  val setI24BE : Word8Array.array * int * int -> unit

  (* `setI24LE (a, i, n)` writes low 24 bits of signed `n` in little-endian order at `a[i..i+2]`. *)
  val setI24LE : Word8Array.array * int * int -> unit

  (* `setU32BE (a, i, w)` writes 32-bit word `w` in big-endian order at `a[i..i+3]`. *)
  val setU32BE : Word8Array.array * int * Word32.word -> unit

  (* `setU32LE (a, i, w)` writes 32-bit word `w` in little-endian order at `a[i..i+3]`. *)
  val setU32LE : Word8Array.array * int * Word32.word -> unit

  (* `setI32BE (a, i, n)` writes signed 32-bit `Int32.int` `n` in big-endian order at `a[i..i+3]`. *)
  val setI32BE : Word8Array.array * int * Int32.int -> unit

  (* `setI32LE (a, i, n)` writes signed 32-bit `Int32.int` `n` in little-endian order at `a[i..i+3]`. *)
  val setI32LE : Word8Array.array * int * Int32.int -> unit

  (* `setU64BE (a, i, n)` writes low 64 bits of `n` in big-endian order at `a[i..i+7]`. *)
  val setU64BE : Word8Array.array * int * IntInf.int -> unit

  (* `setU64LE (a, i, n)` writes low 64 bits of `n` in little-endian order at `a[i..i+7]`. *)
  val setU64LE : Word8Array.array * int * IntInf.int -> unit

  (* `setI64BE (a, i, n)` writes low 64 bits of signed `n` in big-endian order at `a[i..i+7]`. *)
  val setI64BE : Word8Array.array * int * IntInf.int -> unit

  (* `setI64LE (a, i, n)` writes low 64 bits of signed `n` in little-endian order at `a[i..i+7]`. *)
  val setI64LE : Word8Array.array * int * IntInf.int -> unit

  (* `setU64BEW (a, i, w)` writes 64-bit `Word64.word` `w` in big-endian order at `a[i..i+7]`. *)
  val setU64BEW : Word8Array.array * int * Word64.word -> unit

  (* `setU64LEW (a, i, w)` writes 64-bit `Word64.word` `w` in little-endian order at `a[i..i+7]`. *)
  val setU64LEW : Word8Array.array * int * Word64.word -> unit

  (* `setU16 ord (a, i, n)` writes low 16 bits of `n` in byte order `ord`. *)
  val setU16 : order -> Word8Array.array * int * int -> unit

  (* `setI16 ord (a, i, n)` writes low 16 bits of signed `n` in byte order `ord`. *)
  val setI16 : order -> Word8Array.array * int * int -> unit

  (* `setU24 ord (a, i, n)` writes low 24 bits of `n` in byte order `ord`. *)
  val setU24 : order -> Word8Array.array * int * int -> unit

  (* `setI24 ord (a, i, n)` writes low 24 bits of signed `n` in byte order `ord`. *)
  val setI24 : order -> Word8Array.array * int * int -> unit

  (* `setU32 ord (a, i, w)` writes 32-bit word `w` in byte order `ord`. *)
  val setU32 : order -> Word8Array.array * int * Word32.word -> unit

  (* `setI32 ord (a, i, n)` writes signed 32-bit `Int32.int` `n` in byte order `ord`. *)
  val setI32 : order -> Word8Array.array * int * Int32.int -> unit

  (* `setU64 ord (a, i, n)` writes low 64 bits of `n` in byte order `ord`. *)
  val setU64 : order -> Word8Array.array * int * IntInf.int -> unit

  (* `setI64 ord (a, i, n)` writes low 64 bits of signed `n` in byte order `ord`. *)
  val setI64 : order -> Word8Array.array * int * IntInf.int -> unit

  (* `setU64W ord (a, i, w)` writes 64-bit `Word64.word` `w` in byte order `ord`. *)
  val setU64W : order -> Word8Array.array * int * Word64.word -> unit

  (* `u32ToInt w` converts `w` to `SOME n` if `w` fits in non-negative `Int.int`, else `NONE`. *)
  val u32ToInt : Word32.word -> int option

  (* `word32ToInt32 w` reinterprets two's-complement 32-bit word `w` as `Int32.int`. *)
  val word32ToInt32 : Word32.word -> Int32.int

  (* `int32ToWord32 n` reinterprets `Int32.int` `n` as two's-complement `Word32.word`. *)
  val int32ToWord32 : Int32.int -> Word32.word

  (* `word32ToReal w` converts unsigned 32-bit `w` exactly to IEEE-754 `real`. *)
  val word32ToReal : Word32.word -> real

  (* `swap16 v` swaps adjacent byte pairs across `v`.

     Raises: `Size` if `Word8Vector.length v` is odd. *)
  val swap16 : Word8Vector.vector -> Word8Vector.vector

  (* `swap24 v` reverses byte order of every 3-byte group in `v`.

     Raises: `Size` if `Word8Vector.length v` is not a multiple of 3.

     Example: `Binary.swap24 (Word8Vector.fromList [0wx01, 0wx02, 0wx03]) = Word8Vector.fromList [0wx03, 0wx02, 0wx01]` *)
  val swap24 : Word8Vector.vector -> Word8Vector.vector

  (* `swap32 v` reverses byte order of every 4-byte group in `v`.

     Raises: `Size` if `Word8Vector.length v` is not a multiple of 4. *)
  val swap32 : Word8Vector.vector -> Word8Vector.vector

  (* `reverseBitsByte b` reverses the 8 bits of `b` via a 256-byte lookup table.

     Example: `Binary.reverseBitsByte 0wx80 = 0wx01` *)
  val reverseBitsByte : Word8.word -> Word8.word

  (* `reverseBitsVec v` reverses the 8 bits of every byte in `v`. *)
  val reverseBitsVec : Word8Vector.vector -> Word8Vector.vector

  (* ---- Big-Endian Base-128 VLQ & FourCC Helpers ---- *)

  (* `vlqBELength n` returns the canonical encoded byte count of non-negative `n` in big-endian base-128 VLQ (`0x80` continuation bit).

     Raises: `Domain` if `n < 0`.

     Example: `Binary.vlqBELength (IntInf.fromInt 0) = 1 andalso Binary.vlqBELength (IntInf.fromInt 128) = 2` *)
  val vlqBELength : IntInf.int -> int

  (* `getVlqBE {maxBytes, allowNonMinimal} (v, i)` decodes a big-endian base-128 VLQ at offset `i`.

     Returns `SOME (value, nextOffset)`, or `NONE` on truncation, exceeding
     `maxBytes`, or leading `0x80` when `allowNonMinimal` is `false`.

     Example: `Binary.getVlqBE {maxBytes = 4, allowNonMinimal = false} (Word8Vector.fromList [0wx81, 0wx00], 0) = SOME (IntInf.fromInt 128, 2)` *)
  val getVlqBE : {maxBytes : int, allowNonMinimal : bool} -> Word8Vector.vector * int -> (IntInf.int * int) option

  (* `fourcc (v, i)` reads a 4-byte ASCII FourCC tag (`MThd`, `MTrk`, `RIFF`, etc.) starting at offset `i`.

     Raises: `Subscript` if fewer than 4 bytes remain.

     Example: `Binary.fourcc (Byte.stringToBytes "MThd", 0) = "MThd"` *)
  val fourcc : Word8Vector.vector * int -> string
end
