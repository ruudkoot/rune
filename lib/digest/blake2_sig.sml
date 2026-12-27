(* Harmonized RFC 7693 BLAKE2 interface aligned with `DIGEST`.

   Area: Cryptography and digests *)
signature BLAKE2 =
sig
  (* Standard algorithm name (`"BLAKE2b"` or `"BLAKE2s"`). *)
  val name : string

  (* Maximum digest size in bytes (`64` for BLAKE2b, `32` for BLAKE2s). *)
  val maxOutLen : int

  (* Maximum key length in bytes (`64` for BLAKE2b, `32` for BLAKE2s). *)
  val maxKeyLen : int

  (* Compression block size in bytes (`128` for BLAKE2b, `64` for BLAKE2s). *)
  val blockSize : int

  (* Immutable running BLAKE2 context. *)
  type context

  (* `init {outLen, key}` initializes a BLAKE2 context producing `outLen` bytes with optional `key`.

     Raises: `Size` if `outLen` or `key` length is out of range. *)
  val init : {outLen : int, key : Word8Vector.vector} -> context

  (* `update (c, v)` absorbs byte vector `v` into `c`. *)
  val update : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` absorbs slice `sl` into `c`. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `updateString (c, s)` absorbs raw string bytes `s` into `c`. *)
  val updateString : context * string -> context

  (* `finish c` finalizes `c` and returns the `outLen`-byte digest vector. *)
  val finish : context -> Word8Vector.vector

  (* `finishHex c` finalizes `c` and returns the digest as lowercase hex. *)
  val finishHex : context -> string

  (* `digest {outLen, key, data}` computes the BLAKE2 digest or keyed MAC in one shot.

     Raises: `Size` if `outLen` or `key` length is out of range.

     Example: `Word8Vector.length (Blake2b.digest {outLen = 32, key = Word8Vector.fromList [], data = Word8Vector.fromList []}) = 32` *)
  val digest : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `digestHex {outLen, key, data}` computes the BLAKE2 digest as lowercase hex.

     Raises: `Size` if `outLen` or `key` length is out of range. *)
  val digestHex : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> string

  (* `verify {outLen, key, data, tag}` tests in constant time whether `tag` equals `digest {outLen = outLen, key = key, data = data}`.

     Raises: `Size` if `outLen` or `key` length is out of range.

     Example: `Blake2b.verify {outLen = 32, key = Byte.stringToBytes "k", data = Byte.stringToBytes "m", tag = Blake2b.digest {outLen = 32, key = Byte.stringToBytes "k", data = Byte.stringToBytes "m"}}` *)
  val verify : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector, tag : Word8Vector.vector} -> bool
end
