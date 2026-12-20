(* Harmonized `Word8Vector.vector`-primary streaming cryptographic digest
   interface (`DIGEST`), aligning `Sha256`, `Sha512`, `Sha3`, `Sha1`, and
   `Md5` with `HMAC` and `BLAKE2`.

   Area: Cryptography and digests *)
signature DIGEST =
sig
  (* Standard algorithm name (e.g. `"SHA-256"`). *)
  val name : string

  (* Digest output length in bytes. *)
  val size : int

  (* Compression block size in bytes. *)
  val blockSize : int

  (* Immutable running hash context. *)
  type context

  (* Fresh initial context before absorbing any bytes. *)
  val empty : context

  (* `update (c, v)` feeds byte vector `v` into `c`. *)
  val update : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` feeds immutable byte slice `sl` into `c` without copying. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `updateString (c, s)` feeds raw string bytes `s` into `c`. *)
  val updateString : context * string -> context

  (* `finish c` finalizes `c` and returns the raw `size`-byte digest vector. *)
  val finish : context -> Word8Vector.vector

  (* `finishHex c` finalizes `c` and returns the lowercase hexadecimal digest string. *)
  val finishHex : context -> string

  (* `digest v` hashes byte vector `v` in one shot.

     Example: `Word8Vector.length (Sha256.digest (Byte.stringToBytes "")) = Sha256.size` *)
  val digest : Word8Vector.vector -> Word8Vector.vector

  (* `digestSlice sl` hashes slice `sl` in one shot without copying. *)
  val digestSlice : Word8VectorSlice.slice -> Word8Vector.vector

  (* `digestString s` hashes raw string bytes `s` and returns raw digest bytes. *)
  val digestString : string -> Word8Vector.vector

  (* `digestHex v` hashes byte vector `v` and returns the lowercase hexadecimal digest string. *)
  val digestHex : Word8Vector.vector -> string
end
