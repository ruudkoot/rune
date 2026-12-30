(* Extendable-Output Function (XOF) signature for FIPS 202 `SHAKE128` and `SHAKE256`.

   Area: Cryptography and digests *)
signature XOF =
sig
  (* The algorithm's standard name (`"SHAKE128"` or `"SHAKE256"`). *)
  val name : string

  (* The sponge absorption rate in bytes (168 for SHAKE128, 136 for SHAKE256). *)
  val rate : int

  (* Immutable absorbing XOF state. *)
  type context

  (* Fresh initial context before absorbing input bytes. *)
  val empty : context

  (* `absorb (c, s)` absorbs raw byte string `s` into `c`. *)
  val absorb : context * string -> context

  (* `absorbBytes (c, v)` absorbs `Word8Vector.vector` `v` into `c`. *)
  val absorbBytes : context * Word8Vector.vector -> context

  (* `absorbSlice (c, sl)` absorbs `Word8VectorSlice.slice` `sl` into `c`. *)
  val absorbSlice : context * Word8VectorSlice.slice -> context

  (* `squeeze (c, outLen)` finalizes domain separation and squeezes `outLen` output bytes.

     Raises: `Size` if `outLen < 0`.

     Example: `Word8Vector.length (Shake256.squeeze (Shake256.empty, 64)) = 64` *)
  val squeeze : context * int -> Word8Vector.vector

  (* `hashBytes (v, outLen)` absorbs `v` and squeezes `outLen` bytes in one shot.

     Raises: `Size` if `outLen < 0`.

     Example: `Word8Vector.length (Shake128.hashBytes (Word8Vector.fromList [], 32)) = 32` *)
  val hashBytes : Word8Vector.vector * int -> Word8Vector.vector
end
