(* Password-Based Key Derivation Function 2 (PBKDF2, RFC 2898 / RFC 8018).

   Area: Cryptography and digests *)
signature PBKDF2 =
sig
  (* `derive {password, salt, iterations, dkLen}` derives a `dkLen`-byte key.

     Raises: `Domain` if `iterations <= 0`.

     Raises: `Size` if `dkLen < 0`, `dkLen > Word8Vector.maxLen`, or `dkLen > (2^32 - 1) * hLen` (RFC 8018).

     Example: `Word8Vector.length (Pbkdf2Sha256.derive {password = Byte.stringToBytes "password", salt = Byte.stringToBytes "salt", iterations = 1, dkLen = 20}) = 20` *)
  val derive : {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    iterations : int,
    dkLen : int
  } -> Word8Vector.vector
end
