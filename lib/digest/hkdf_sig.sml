(* RFC 5869 HMAC-based Extract-and-Expand Key Derivation Function (HKDF).

   Area: Cryptography and digests *)
signature HKDF =
sig
  (* Underlying HMAC output length in bytes (`HashLen`). *)
  val hashLen : int

  (* `extract {salt, ikm}` computes `PRK = HMAC-Hash(salt, ikm)` (using `hashLen` zero bytes when `salt` is empty). *)
  val extract : {salt : Word8Vector.vector, ikm : Word8Vector.vector} -> Word8Vector.vector

  (* `expand {prk, info, length}` derives `length` bytes (`0 <= length <= 255 * hashLen`) from pseudorandom key `prk` and context `info`.

     Raises: `Size` if `length < 0` or `length > 255 * hashLen`. *)
  val expand : {prk : Word8Vector.vector, info : Word8Vector.vector, length : int} -> Word8Vector.vector

  (* `derive {salt, ikm, info, length}` performs `extract` followed by `expand`.

     Example: `Word8Vector.length (HkdfSha256.derive {salt = Word8Vector.fromList [], ikm = Byte.stringToBytes "ikm", info = Word8Vector.fromList [], length = 42}) = 42` *)
  val derive : {salt : Word8Vector.vector, ikm : Word8Vector.vector, info : Word8Vector.vector, length : int} -> Word8Vector.vector
end
