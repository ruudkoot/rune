(* Portable IEEE-754 binary32 and binary64 big- and little-endian byte packing.

   Uses pure-SML round-to-nearest-even binary32/binary64 bit conversion so all
   native SML hosts (including hosts lacking `PackReal32*`) agree bit-for-bit.

   Area: Data structures, binary, and I/O *)
signature BINARY_FLOAT =
sig
  (* `getF32BE (v, i)` decodes 4-byte IEEE-754 big-endian float at offset `i` into `real`.

     Raises: `Subscript` if `i < 0` or `i > Word8Vector.length v - 4`. *)
  val getF32BE : Word8Vector.vector * int -> real

  (* `getF32LE (v, i)` decodes 4-byte IEEE-754 little-endian float at offset `i` into `real`.

     Raises: `Subscript` if `i < 0` or `i > Word8Vector.length v - 4`. *)
  val getF32LE : Word8Vector.vector * int -> real

  (* `getF64BE (v, i)` decodes 8-byte IEEE-754 big-endian double at offset `i` into `real`.

     Raises: `Subscript` if `i < 0` or `i > Word8Vector.length v - 8`. *)
  val getF64BE : Word8Vector.vector * int -> real

  (* `getF64LE (v, i)` decodes 8-byte IEEE-754 little-endian double at offset `i` into `real`.

     Raises: `Subscript` if `i < 0` or `i > Word8Vector.length v - 8`. *)
  val getF64LE : Word8Vector.vector * int -> real

  (* `getF32 ord (v, i)` decodes 4-byte IEEE-754 float in byte order `ord`.

     Raises: `Subscript` if `i < 0` or `i > Word8Vector.length v - 4`. *)
  val getF32 : Binary.order -> Word8Vector.vector * int -> real

  (* `getF64 ord (v, i)` decodes 8-byte IEEE-754 double in byte order `ord`.

     Raises: `Subscript` if `i < 0` or `i > Word8Vector.length v - 8`. *)
  val getF64 : Binary.order -> Word8Vector.vector * int -> real

  (* `getF32BEArr (a, i)` decodes 4-byte IEEE-754 big-endian float from array `a` at `i`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 4`. *)
  val getF32BEArr : Word8Array.array * int -> real

  (* `getF32LEArr (a, i)` decodes 4-byte IEEE-754 little-endian float from array `a` at `i`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 4`. *)
  val getF32LEArr : Word8Array.array * int -> real

  (* `getF64BEArr (a, i)` decodes 8-byte IEEE-754 big-endian double from array `a` at `i`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 8`. *)
  val getF64BEArr : Word8Array.array * int -> real

  (* `getF64LEArr (a, i)` decodes 8-byte IEEE-754 little-endian double from array `a` at `i`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 8`. *)
  val getF64LEArr : Word8Array.array * int -> real

  (* `getF32Arr ord (a, i)` decodes 4-byte IEEE-754 float from array `a` in byte order `ord`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 4`. *)
  val getF32Arr : Binary.order -> Word8Array.array * int -> real

  (* `getF64Arr ord (a, i)` decodes 8-byte IEEE-754 double from array `a` in byte order `ord`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 8`. *)
  val getF64Arr : Binary.order -> Word8Array.array * int -> real

  (* `setF32BE (a, i, x)` encodes `x` as 4-byte IEEE-754 big-endian float at `a[i..i+3]`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 4`. *)
  val setF32BE : Word8Array.array * int * real -> unit

  (* `setF32LE (a, i, x)` encodes `x` as 4-byte IEEE-754 little-endian float at `a[i..i+3]`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 4`. *)
  val setF32LE : Word8Array.array * int * real -> unit

  (* `setF64BE (a, i, x)` encodes `x` as 8-byte IEEE-754 big-endian double at `a[i..i+7]`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 8`. *)
  val setF64BE : Word8Array.array * int * real -> unit

  (* `setF64LE (a, i, x)` encodes `x` as 8-byte IEEE-754 little-endian double at `a[i..i+7]`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 8`. *)
  val setF64LE : Word8Array.array * int * real -> unit

  (* `setF32 ord (a, i, x)` encodes `x` as 4-byte IEEE-754 float at `a[i..i+3]` in byte order `ord`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 4`. *)
  val setF32 : Binary.order -> Word8Array.array * int * real -> unit

  (* `setF64 ord (a, i, x)` encodes `x` as 8-byte IEEE-754 double at `a[i..i+7]` in byte order `ord`.

     Raises: `Subscript` if `i < 0` or `i > Word8Array.length a - 8`. *)
  val setF64 : Binary.order -> Word8Array.array * int * real -> unit

  (* `encodeF32 (ord, x)` encodes `x` as a 4-byte IEEE-754 `Word8Vector.vector`.

     Example: `Real.== (BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, 1.5), 0), 1.5)` *)
  val encodeF32 : Binary.order * real -> Word8Vector.vector

  (* `encodeF64 (ord, x)` encodes `x` as an 8-byte IEEE-754 `Word8Vector.vector`.

     Example: `Real.== (BinaryFloat.getF64LE (BinaryFloat.encodeF64 (Binary.LittleEndian, ~2.25), 0), ~2.25)` *)
  val encodeF64 : Binary.order * real -> Word8Vector.vector
end
