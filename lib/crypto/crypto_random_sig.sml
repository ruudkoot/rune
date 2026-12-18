(* Fail-closed operating-system CSPRNG (`Runtime.randomBytes`) and deterministic
   NIST SP 800-90A `HMAC_DRBG(SHA-256)` for reproducible tests and KATs.

   Area: Cryptography and digests *)
signature CRYPTO_RANDOM =
sig
  (* Mutable deterministic NIST SP 800-90A `HMAC_DRBG(SHA-256)` state. *)
  type drbg

  (* Cryptographic randomness source passed explicitly to randomized algorithms. *)
  datatype source =
      OsRandom     (* Operating-system CSPRNG (`/dev/urandom` or Windows `RtlGenRandom`); fails closed if unavailable. *)
    | Drbg of drbg (* Deterministic NIST SP 800-90A `HMAC_DRBG(SHA-256)` for reproducible tests/KATs. *)

  (* Raised when the operating system provides no cryptographic entropy or returns a short read. *)
  exception EntropyUnavailable of string

  (* `osBytes n` returns `n` cryptographic random bytes from the operating system.

     Raises: `Size` if `n < 0`; `EntropyUnavailable` if OS entropy is unavailable.

     Example: `Word8Vector.length (CryptoRandom.osBytes 32) = 32` *)
  val osBytes : int -> Word8Vector.vector

  (* `newHmacDrbg {entropy, nonce, personalization}` instantiates a NIST SP 800-90A `HMAC_DRBG(SHA-256)`.

     Raises: `Size` if `Word8Vector.length entropy < 16`. *)
  val newHmacDrbg : {
    entropy : Word8Vector.vector,
    nonce : Word8Vector.vector,
    personalization : Word8Vector.vector
  } -> drbg

  (* `drbgFromSeed seed` creates a deterministic `source` seeded from 32+ bytes (or hashes shorter seeds via SHA-256) for tests.

     Example: `let val s = CryptoRandom.drbgFromSeed (Byte.stringToBytes "test-seed") in Word8Vector.length (CryptoRandom.bytes s 16) = 16 end` *)
  val drbgFromSeed : Word8Vector.vector -> source

  (* `reseedDrbg (d, entropy, additional)` reseeds `d` with fresh entropy per SP 800-90A section 10.1.2.4. *)
  val reseedDrbg : drbg * Word8Vector.vector * Word8Vector.vector -> unit

  (* `bytes src n` generates `n` cryptographic random bytes from `src`.

     Raises: `Size` if `n < 0`; `EntropyUnavailable` if `src = OsRandom` and OS entropy fails. *)
  val bytes : source -> int -> Word8Vector.vector

  (* `intInfBelow src bound` samples a uniform unbiased integer in `[0, bound)` via rejection sampling.

     Raises: `Domain` if `bound <= 0`. *)
  val intInfBelow : source -> IntInf.int -> IntInf.int

  (* `intInfRange src (lo, hi)` samples a uniform unbiased integer in `[lo, hi]` inclusive.

     Raises: `Domain` if `lo > hi`. *)
  val intInfRange : source -> IntInf.int * IntInf.int -> IntInf.int

  (* `wipeArray arr` overwrites every byte of mutable buffer `arr` with zero. *)
  val wipeArray : Word8Array.array -> unit
end
