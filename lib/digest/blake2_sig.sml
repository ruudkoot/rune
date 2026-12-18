(* RFC 7693 BLAKE2 cryptographic hash and keyed MAC (`Blake2b` and `Blake2s`).

   Area: Cryptography and digests *)
signature BLAKE2 =
sig
  (* Maximum output digest size in bytes (`64` for BLAKE2b, `32` for BLAKE2s). *)
  val maxOutLen : int

  (* Maximum key length in bytes (`64` for BLAKE2b, `32` for BLAKE2s). *)
  val maxKeyLen : int

  (* Compression block size in bytes (`128` for BLAKE2b, `64` for BLAKE2s). *)
  val blockSize : int

  (* Immutable running BLAKE2 hash context. *)
  type context

  (* `init {outLen, key}` initializes a BLAKE2 context producing `outLen` bytes (`1..maxOutLen`) with optional `key` (`0..maxKeyLen`).

     Raises: `Size` if `outLen` or `key` length is out of range. *)
  val init : {outLen : int, key : Word8Vector.vector} -> context

  (* `updateBytes (c, v)` feeds `Word8Vector.vector` `v` into `c`. *)
  val updateBytes : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` feeds `Word8VectorSlice.slice` `sl` into `c`. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `finishBytes c` finalizes `c` and returns the digest vector of length `outLen`. *)
  val finishBytes : context -> Word8Vector.vector

  (* `hash {outLen, key, data}` computes the BLAKE2 digest or keyed MAC of `data` in one shot.

     Example: `Word8Vector.length (Blake2b.hash {outLen = 32, key = Word8Vector.fromList [], data = Word8Vector.fromList []}) = 32` *)
  val hash : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
end
