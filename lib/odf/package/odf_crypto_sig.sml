(* OASIS ODF Part 2 sections 3.4 and 4.8 per-entry package encryption across
   all three ODF cryptographic eras: Blowfish-CFB-64 + PBKDF2-SHA1,
   AES-256-CBC (W3C pad) + PBKDF2-SHA1/SHA256, and ODF 1.3/1.4 AES-256-GCM +
   RFC 9106 Argon2id.

   Area: Data formats *)
signature ODF_CRYPTO =
sig
  (* ODF per-entry cipher algorithm. *)
  datatype cipher_alg =
      BlowfishCfb
    | Aes128Cbc
    | Aes192Cbc
    | Aes256Cbc
    | Aes256Gcm

  (* ODF key derivation function. *)
  datatype kdf_alg =
      Pbkdf2Sha1 of {iterations : int}
    | Pbkdf2Sha256 of {iterations : int}
    | Argon2id of {iterations : int, memoryKiB : int, lanes : int}

  (* Password pre-hash start-key generation algorithm. *)
  datatype start_key_alg = StartSha1 | StartSha256 | StartNone

  (* Compressed-stream prefix checksum algorithm (omitted for AEAD AES-GCM). *)
  datatype checksum_alg = ChecksumSha1_1K | ChecksumSha256_1K | ChecksumNone

  (* Parsed `<manifest:encryption-data>` metadata for one encrypted ZIP entry. *)
  type entry_encryption = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    startKey : start_key_alg,
    checksum : checksum_alg,
    checksumBytes : Word8Vector.vector option,
    salt : Word8Vector.vector,
    iv : Word8Vector.vector,
    keySize : int,
    uncompressedSize : IntInf.int
  }

  (* Resource caps guarding KDF CPU/memory and decompression against DoS bombs. *)
  type decrypt_limits = {
    maxPbkdf2Iterations : int,
    maxArgon2MemoryKiB : int,
    maxArgon2Iterations : int,
    maxUncompressedBytes : IntInf.int option
  }

  (* Default safe decryption limits.

     Example: `#maxPbkdf2Iterations defaultDecryptLimits > 0 andalso #maxArgon2MemoryKiB defaultDecryptLimits > 0` *)
  val defaultDecryptLimits : decrypt_limits

  (* Parameters controlling encryption of newly created or updated ODF entries. *)
  type encrypt_profile = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    rngSeed : Word64.word option
  }

  (* Widely interoperable ODF 1.3 default: AES-256-CBC (W3C pad) + PBKDF2-SHA256 (100,000 iterations). *)
  val odf13DefaultProfile : encrypt_profile

  (* Modern ODF 1.4 / LibreOffice 24.2+ AEAD profile: AES-256-GCM + Argon2id (t=3, m=65536 KiB, p=4). *)
  val odf14AeadProfile : encrypt_profile

  (* Error categories raised by `OdfCrypto`. *)
  datatype error_kind =
      UnsupportedAlgorithm
    | CorruptEncryptionData
    | LimitExceeded
    | WrongPassword
    | IntegrityCheckFailed

  (* Raised on encryption, decryption, KDF limit, or authentication failures. *)
  exception OdfCryptoError of {kind : error_kind, message : string}

  (* `deriveArgon2id spec` computes RFC 9106 Argon2id with empty secret and associated data.

     Example: `Word8Vector.length (deriveArgon2id {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "12345678", iterations = 1, memoryKiB = 32, lanes = 1, dkLen = 32}) = 32` *)
  val deriveArgon2id : {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    iterations : int,
    memoryKiB : int,
    lanes : int,
    dkLen : int
  } -> Word8Vector.vector

  (* `argon2idFull spec` computes RFC 9106 Argon2id with optional `secret` and `associatedData` (for RFC 9106 section 5.3 KATs). *)
  val argon2idFull : {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    secret : Word8Vector.vector,
    associatedData : Word8Vector.vector,
    iterations : int,
    memoryKiB : int,
    lanes : int,
    dkLen : int
  } -> Word8Vector.vector

  (* `parseEncryptionData elem` parses a `<manifest:encryption-data>` element paired with `uncompressedSize`. *)
  val parseEncryptionData : {elem : Xml.element, uncompressedSize : IntInf.int} -> entry_encryption

  (* `writeEncryptionData meta` builds a `<manifest:encryption-data>` XML element. *)
  val writeEncryptionData : entry_encryption -> Xml.element

  (* `encryptEntry profile {password, plaintext}` compresses and encrypts `plaintext` per ODF Part 2 section 3.4. *)
  val encryptEntry : encrypt_profile -> {
    password : string,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, meta : entry_encryption}

  (* `decryptEntry limits {password, ciphertext, meta}` verifies integrity, decrypts, and inflates `ciphertext`. *)
  val decryptEntry : decrypt_limits -> {
    password : string,
    ciphertext : Word8Vector.vector,
    meta : entry_encryption
  } -> Word8Vector.vector
end
