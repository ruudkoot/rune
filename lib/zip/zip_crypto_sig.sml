(* ZIP entry encryption and decryption: Traditional ZipCrypto and WinZip AES.

   Implements Traditional PKWARE ZipCrypto (APPNOTE section 6.1) and WinZip
   AE-1 / AE-2 (AES-128/192/256-CTR + PBKDF2-HMAC-SHA1 + constant-time
   HMAC-SHA1-80 authentication).

   Area: Compression and archives *)
signature ZIP_CRYPTO =
sig
  (* Raised on wrong password, failed HMAC authentication, or truncated cipher streams. *)
  exception CryptoError of {code : string, message : string}

  (* Mutable streaming cipher state for decrypting or encrypting a ZIP entry payload. *)
  type cipher

  (* ---- Traditional PKWARE ZipCrypto ---- *)

  (* `newTraditionalDecryptor {password, header12, checkByte}` validates the 12-byte ZipCrypto header and returns a streaming decryptor.

     `checkByte` is `(crc32 >> 24)` when bit 3 is clear or `(dosTime >> 8) & 0xFF`
     when bit 3 (Data Descriptor) is set.

     Raises: `CryptoError` with `"BAD-PASSWORD"` if the header check byte fails. *)
  val newTraditionalDecryptor :
    {password : string, header12 : Word8Vector.vector, checkByte : Word8.word} -> cipher

  (* `newTraditionalEncryptor {password, checkByte, rng}` creates a streaming ZipCrypto encryptor and its 12-byte header. *)
  val newTraditionalEncryptor :
    {password : string, checkByte : Word8.word, rng : Random.gen}
    -> {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen}

  (* `newTraditionalEncryptorWith {password, checkByte, rng}` creates a ZipCrypto encryptor using `CryptoRandom.osBytes` when `rng = NONE`, or `rng` when `SOME`. *)
  val newTraditionalEncryptorWith :
    {password : string, checkByte : Word8.word, rng : Random.gen option}
    -> {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen option}

  (* ---- WinZip AE-1 / AE-2 (AES-128 / 192 / 256 CTR + HMAC-SHA1-80) ---- *)

  (* `saltLength s` is `8` for `Aes128`, `12` for `Aes192`, and `16` for `Aes256`.

     Example: `saltLength ZipFormat.Aes256 = 16` *)
  val saltLength : ZipFormat.aes_strength -> int

  (* `newAesDecryptor {password, strength, salt, pwdVerify}` derives AES + HMAC keys via PBKDF2-HMAC-SHA1 (1000 rounds) and verifies `pwdVerify` in constant time.

     Raises: `CryptoError` with `"BAD-PASSWORD"` if `pwdVerify` mismatches. *)
  val newAesDecryptor :
    {password : string, strength : ZipFormat.aes_strength, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector}
    -> cipher

  (* `newAesEncryptor {password, strength, rng}` generates a salt, derives keys, and returns the streaming encryptor + salt + 2-byte password verifier. *)
  val newAesEncryptor :
    {password : string, strength : ZipFormat.aes_strength, rng : Random.gen}
    -> {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen}

  (* `newAesEncryptorWith {password, strength, rng}` generates the AES salt using `CryptoRandom.osBytes` when `rng = NONE`, or `rng` when `SOME`. *)
  val newAesEncryptorWith :
    {password : string, strength : ZipFormat.aes_strength, rng : Random.gen option}
    -> {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen option}

  (* `processChunk (c, sl)` encrypts or decrypts `sl`, updating running HMAC state on WinZip AES ciphers. *)
  val processChunk : cipher * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishAuthTag c` computes the 10-byte WinZip HMAC-SHA1-80 authentication code (empty vector for Traditional ZipCrypto). *)
  val finishAuthTag : cipher -> Word8Vector.vector

  (* `verifyAuthTag (c, expectedTag10)` verifies the 10-byte WinZip HMAC-SHA1-80 tag in constant time.

     Raises: `CryptoError` with `"BAD-MAC"` if authentication fails. *)
  val verifyAuthTag : cipher * Word8Vector.vector -> unit

  (* `preverifyAesAuthTag {cipher, feedCiphertext, expectedTag10}` authenticates WinZip AES ciphertext in constant time prior to decryption.

     Streams raw ciphertext slices via `feedCiphertext`, verifies the 10-byte
     HMAC-SHA1-80 tag, and skips redundant HMAC hashing during subsequent
     `processChunk` calls on `cipher`.

     Raises: `CryptoError` with `"BAD-MAC"` if authentication fails. *)
  val preverifyAesAuthTag : {
    cipher : cipher,
    feedCiphertext : (Word8VectorSlice.slice -> unit) -> unit,
    expectedTag10 : Word8Vector.vector
  } -> unit

  (* ---- Exposed Primitives for Known-Answer Tests ---- *)

  (* `pbkdf2HmacSha1 {password, salt, iterations, dkLen}` computes RFC 2898 / RFC 8018 PBKDF2-HMAC-SHA1. *)
  val pbkdf2HmacSha1 : {password : string, salt : Word8Vector.vector, iterations : int, dkLen : int} -> Word8Vector.vector
end
