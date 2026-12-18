(* Extended streaming cryptographic digest signature supporting both `string` and `Word8Vector.vector`.

   Area: Cryptography and digests *)
signature DIGEST =
sig
  (* The algorithm's standard name (e.g. `"SHA-256"`, `"MD5"`). *)
  val name : string

  (* The digest output size in bytes (32 for SHA-256, 16 for MD5). *)
  val size : int

  (* The compression block size in bytes (64 for SHA-256 and MD5). *)
  val blockSize : int

  (* Immutable running hash state. *)
  type context

  (* Fresh initial context before reading any message bytes. *)
  val empty : context

  (* `update (c, s)` feeds raw string bytes `s` into `c`. *)
  val update : context * string -> context

  (* `updateBytes (c, v)` feeds `Word8Vector.vector` `v` into `c`. *)
  val updateBytes : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` feeds `Word8VectorSlice.slice` `sl` into `c` without copying. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `finish c` finalizes `c` and returns the raw digest byte string. *)
  val finish : context -> string

  (* `finishBytes c` finalizes `c` and returns the raw digest as a `Word8Vector.vector`. *)
  val finishBytes : context -> Word8Vector.vector

  (* `digest s` hashes raw byte string `s` in one shot.

     Example: `String.size (Md5.digest "") = 16 andalso Char.ord (String.sub (Md5.digest "", 0)) = 0xd4` *)
  val digest : string -> string

  (* `digestBytes v` hashes `Word8Vector.vector` `v` in one shot. *)
  val digestBytes : Word8Vector.vector -> Word8Vector.vector
end
