(* Harmonized `Word8Vector.vector`-primary streaming HMAC interface.

   Area: Cryptography and digests *)
signature HMAC =
sig
  (* Immutable running HMAC context. *)
  type context

  (* Output MAC length in bytes. *)
  val size : int

  (* `init key` initializes a streaming HMAC context keyed by `key`. *)
  val init : Word8Vector.vector -> context

  (* `update (c, v)` absorbs byte vector `v` into `c`. *)
  val update : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` absorbs slice `sl` into `c`. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `updateString (c, s)` absorbs raw string bytes `s` into `c`. *)
  val updateString : context * string -> context

  (* `finish c` returns the finalized `size`-byte MAC vector. *)
  val finish : context -> Word8Vector.vector

  (* `finishHex c` returns the finalized MAC as lowercase hex. *)
  val finishHex : context -> string

  (* `mac {key, message}` computes the raw `size`-byte MAC of `message` under `key`. *)
  val mac : {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector

  (* `macParts {key, parts}` computes the MAC over the concatenation of `parts` without copying. *)
  val macParts : {key : Word8Vector.vector, parts : Word8Vector.vector list} -> Word8Vector.vector

  (* `macHex {key, message}` computes the MAC and encodes it as lowercase hex. *)
  val macHex : {key : Word8Vector.vector, message : Word8Vector.vector} -> string

  (* `macString {key, message}` computes the raw MAC over string inputs and returns raw bytes. *)
  val macString : {key : string, message : string} -> Word8Vector.vector

  (* `verify {key, message, tag}` tests in constant time whether `tag` equals `mac {key = key, message = message}`.

     Example: `HmacSha256.verify {key = Byte.stringToBytes "k", message = Byte.stringToBytes "m", tag = HmacSha256.mac {key = Byte.stringToBytes "k", message = Byte.stringToBytes "m"}}` *)
  val verify : {key : Word8Vector.vector, message : Word8Vector.vector, tag : Word8Vector.vector} -> bool
end
