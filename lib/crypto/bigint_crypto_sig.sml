(* Arbitrary-precision modular arithmetic, RFC 8017 octet-string conversions,
   Tonelli-Shanks modular square roots, and strong Miller-Rabin prime
   generation over Rune's GMP-backed `IntInf.int`.

   Area: Cryptography and digests *)
signature BIGINT_CRYPTO =
sig
  (* `bitLength n` returns the minimum number of bits required to represent non-negative `n` (`0` for `0`).

     Example: `BigIntCrypto.bitLength (IntInf.fromInt 255) = 8` *)
  val bitLength : IntInf.int -> int

  (* `byteLength n` returns `(bitLength n + 7) div 8` (`0` for `0`). *)
  val byteLength : IntInf.int -> int

  (* `os2ip bv` decodes big-endian unsigned bytes `bv` into a non-negative `IntInf.int` (RFC 8017 section 4.2). *)
  val os2ip : Word8Vector.vector -> IntInf.int

  (* `i2osp (x, len)` encodes non-negative `x` as an exact `len`-byte big-endian octet string (RFC 8017 section 4.1).

     Raises: `Overflow` if `x < 0` or `x >= 256^len`. *)
  val i2osp : IntInf.int * int -> Word8Vector.vector

  (* `os2ipLE bv` decodes little-endian unsigned bytes `bv` into a non-negative `IntInf.int`. *)
  val os2ipLE : Word8Vector.vector -> IntInf.int

  (* `i2ospLE (x, len)` encodes non-negative `x` as an exact `len`-byte little-endian octet string. *)
  val i2ospLE : IntInf.int * int -> Word8Vector.vector

  (* `gcd (a, b)` computes the non-negative greatest common divisor of `a` and `b`. *)
  val gcd : IntInf.int * IntInf.int -> IntInf.int

  (* `modPow (base, exp, modulus)` computes `base^exp mod modulus` for `exp >= 0, modulus > 0`.

     Example: `BigIntCrypto.modPow (IntInf.fromInt 2, IntInf.fromInt 10, IntInf.fromInt 1000) = IntInf.fromInt 24` *)
  val modPow : IntInf.int * IntInf.int * IntInf.int -> IntInf.int

  (* `modInv (a, m)` computes the multiplicative inverse `x in [0, m)` with `a * x = 1 (mod m)`, or `NONE` if `gcd (a, m) <> 1`.

     Example: `BigIntCrypto.modInv (IntInf.fromInt 3, IntInf.fromInt 11) = SOME (IntInf.fromInt 4)` *)
  val modInv : IntInf.int * IntInf.int -> IntInf.int option

  (* `modSqrt (a, p)` computes a square root `r` satisfying `r^2 = a (mod p)` for odd prime `p` via Tonelli-Shanks, or `NONE` if `a` is a quadratic non-residue. *)
  val modSqrt : IntInf.int * IntInf.int -> IntInf.int option

  (* `isProbablePrime rng {n, rounds}` tests whether `n` is prime via small-prime trial division followed by `rounds` Miller-Rabin bases.

     Example: `BigIntCrypto.isProbablePrime (CryptoRandom.drbgFromSeed (Byte.stringToBytes "p")) {n = IntInf.fromInt 65537, rounds = 16}` *)
  val isProbablePrime : CryptoRandom.source -> {n : IntInf.int, rounds : int} -> bool

  (* `generatePrime rng bits` generates a random `bits`-bit probable prime with top two bits set (`bits >= 16`). *)
  val generatePrime : CryptoRandom.source -> int -> IntInf.int
end
