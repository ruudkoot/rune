(* RFC 2104 HMAC (`HMAC`) with `Word8Vector.vector` primary operations and
   incremental streaming state (`init`, `updateSlice`, `update`, `finish`).

   Area: Cryptography and digests *)
signature HMAC =
sig
  (* Streaming HMAC state. *)
  type state

  (* Output MAC length in bytes (equals the underlying digest size). *)
  val size : int

  (* `init key` initializes a streaming HMAC state keyed by `key`. *)
  val init : Word8Vector.vector -> state

  (* `updateSlice (st, sl)` absorbs slice `sl` into `st`. *)
  val updateSlice : state * Word8VectorSlice.slice -> state

  (* `update (st, v)` absorbs byte vector `v` into `st`. *)
  val update : state * Word8Vector.vector -> state

  (* `finish st` returns the finalized `size`-byte MAC. *)
  val finish : state -> Word8Vector.vector

  (* `mac {key, message}` computes the raw `size`-byte MAC of `message` under `key`. *)
  val mac : {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector

  (* `macParts {key, parts}` computes the MAC over the concatenation of `parts` without copying. *)
  val macParts : {key : Word8Vector.vector, parts : Word8Vector.vector list} -> Word8Vector.vector

  (* `macString {key, message}` computes the MAC over raw byte strings. *)
  val macString : {key : string, message : string} -> string
end
