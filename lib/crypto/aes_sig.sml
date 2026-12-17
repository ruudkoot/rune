(* Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher with
   word-level T-tables, ECB, CBC (raw, zero-pad, constant-time PKCS#7, W3C XML
   Enc 1.1, streaming), big-endian and little-endian CTR, NIST SP 800-38D GCM
   (with 4-bit Shoup GHASH table), RFC 3610 CCM / CCM_8, and RFC 3394 / 5649
   AES Key Wrap.

   Area: Cryptography *)
signature AES =
sig
  (* Expanded FIPS 197 AES round-key schedule (10, 12, or 14 rounds). *)
  type key

  (* Pre-expanded AES-GCM key holding the AES round-key schedule and 4-bit Shoup GHASH table for fast per-record AEAD. *)
  type gcm_key

  (* Mutable streaming AES-CBC encryption or decryption state. *)
  type cbc_state

  (* Raised on invalid key/IV/nonce/tag length, non-block-aligned input, bad padding, or AEAD/KW authentication failure. *)
  exception AesError of {code : string, message : string}

  (* `expandKey rawKey` expands a 16-, 24-, or 32-byte key into an AES key schedule.

     Raises: `AesError` (`"AES-KEY-LEN"`) if length is not 16, 24, or 32. *)
  val expandKey : Word8Vector.vector -> key

  (* `encryptBlock (k, plain16)` encrypts one 16-byte block under `k` (FIPS 197 Cipher; also used for QUIC header protection). *)
  val encryptBlock : key * Word8Vector.vector -> Word8Vector.vector

  (* `decryptBlock (k, cipher16)` decrypts one 16-byte block under `k` (FIPS 197 InvCipher).

     Example: `let val k = Aes.expandKey (Word8Vector.tabulate (16, Word8.fromInt)) val p = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 17)) in Aes.decryptBlock (k, Aes.encryptBlock (k, p)) = p end` *)
  val decryptBlock : key * Word8Vector.vector -> Word8Vector.vector

  (* `encryptBlockInto (k, src, dst)` encrypts 16 bytes from `src` into `dst`. *)
  val encryptBlockInto : key * Word8Array.array * Word8Array.array -> unit

  (* `decryptBlockInto (k, src, dst)` decrypts 16 bytes from `src` into `dst`. *)
  val decryptBlockInto : key * Word8Array.array * Word8Array.array -> unit

  (* ---- ECB and CBC Modes ---- *)

  (* `ecbEncrypt {key, data}` encrypts 16-byte-aligned `data` under AES-ECB. *)
  val ecbEncrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* `ecbEncryptZeroPad {key, data}` encrypts `data` under AES-ECB, zero-padding any partial final block to 16 bytes. *)
  val ecbEncryptZeroPad : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* `ecbDecrypt {key, data}` decrypts 16-byte-aligned ciphertext `data` under AES-ECB. *)
  val ecbDecrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncrypt {key, iv, data}` encrypts 16-byte-aligned `data` under AES-CBC without adding padding. *)
  val cbcEncrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncryptZeroPad {key, iv, data}` encrypts `data` under AES-CBC, zero-padding any partial final block to 16 bytes (7z `7zAES`). *)
  val cbcEncryptZeroPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcDecrypt {key, iv, data}` decrypts 16-byte-aligned ciphertext `data` under AES-CBC. *)
  val cbcDecrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncryptPkcs7 {key, iv, data}` encrypts `data` under AES-CBC with RFC 5652 PKCS#7 padding (`1..16` bytes). *)
  val cbcEncryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcDecryptPkcs7 {key, iv, data}` decrypts PKCS#7-padded AES-CBC ciphertext using constant-time padding validation.

     Raises: `AesError` (`"AES-PAD"`) if padding is invalid. *)
  val cbcDecryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncryptW3cPad {key, iv, padBytes, data}` encrypts `data` under AES-CBC with W3C XML Encryption 1.1 section 5.2 padding (OASIS ODF 1.2/1.3). *)
  val cbcEncryptW3cPad : {
    key : key,
    iv : Word8Vector.vector,
    padBytes : Word8Vector.vector,
    data : Word8Vector.vector
  } -> Word8Vector.vector

  (* `cbcDecryptW3cPad {key, iv, data}` decrypts W3C XML Encryption 1.1 padded AES-CBC ciphertext.

     Raises: `AesError` (`"AES-PAD"`) if the final length byte is outside `1..16`. *)
  val cbcDecryptW3cPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `newCbcState {key, iv}` allocates streaming AES-CBC state initialized with 16-byte `iv`. *)
  val newCbcState : {key : key, iv : Word8Vector.vector} -> cbc_state

  (* `cbcEncryptBlocks (st, sl)` encrypts 16-byte-aligned slice `sl` in streaming CBC mode. *)
  val cbcEncryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `cbcDecryptBlocks (st, sl)` decrypts 16-byte-aligned slice `sl` in streaming CBC mode. *)
  val cbcDecryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector

  (* ---- Counter (CTR) Modes ---- *)

  (* `ctrCryptBE {key, iv16, data}` applies NIST SP 800-38A big-endian 128-bit counter mode AES keystream. *)
  val ctrCryptBE : {key : key, iv16 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `ctrCryptLE {key, initialCounter, data}` applies little-endian 128-bit counter mode AES keystream (WinZip AE-1/AE-2 starts at `1`). *)
  val ctrCryptLE : {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} -> Word8Vector.vector

  (* ---- Authenticated Encryption (GCM & CCM) ---- *)

  (* `expandGcmKey k` precomputes the 4-bit Shoup GHASH multiplication table from `k` for amortized multi-record AES-GCM. *)
  val expandGcmKey : key -> gcm_key

  (* `gcmEncryptWith {gcmKey, iv, aad, plaintext}` encrypts and authenticates `plaintext` using pre-expanded `gcmKey`. *)
  val gcmEncryptWith : {
    gcmKey : gcm_key,
    iv : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `gcmDecryptWith {gcmKey, iv, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts using pre-expanded `gcmKey`.

     Raises: `AesError` (`"AES-GCM-TAG"`) on authentication failure without releasing plaintext. *)
  val gcmDecryptWith : {
    gcmKey : gcm_key,
    iv : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector

  (* `gcmEncrypt {key, iv, aad, plaintext}` encrypts `plaintext` under NIST SP 800-38D AES-GCM returning `ciphertext` and 16-byte `tag`. *)
  val gcmEncrypt : {
    key : key,
    iv : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `gcmDecrypt {key, iv, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts AES-GCM ciphertext.

     Raises: `AesError` (`"AES-GCM-TAG"`) on authentication failure without releasing plaintext. *)
  val gcmDecrypt : {
    key : key,
    iv : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector

  (* `ccmEncrypt spec` encrypts under RFC 3610 AES-CCM (`nonce` 7..13 bytes, even `tagLen` in 4..16, e.g. 16 or 8 for TLS 1.3). *)
  val ccmEncrypt : {
    key : key,
    nonce : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector,
    tagLen : int
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `ccmDecrypt {key, nonce, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts RFC 3610 AES-CCM ciphertext.

     Raises: `AesError` (`"AES-CCM-TAG"`) on authentication failure without releasing plaintext. *)
  val ccmDecrypt : {
    key : key,
    nonce : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector

  (* ---- Key Wrap (RFC 3394 & RFC 5649) ---- *)

  (* `keyWrap {kek, plaintext}` wraps 8-byte-aligned `plaintext` (`>= 16` bytes) under RFC 3394 AES Key Wrap. *)
  val keyWrap : {kek : key, plaintext : Word8Vector.vector} -> Word8Vector.vector

  (* `keyUnwrap {kek, ciphertext}` unwraps and verifies RFC 3394 AES Key Wrap ciphertext.

     Raises: `AesError` (`"AES-KW-TAG"`) if integrity check value does not match `0xA6A6A6A6A6A6A6A6`. *)
  val keyUnwrap : {kek : key, ciphertext : Word8Vector.vector} -> Word8Vector.vector

  (* `keyWrapPad {kek, plaintext}` wraps arbitrary-length `plaintext` (`>= 1` byte) under RFC 5649 AES Key Wrap with Padding. *)
  val keyWrapPad : {kek : key, plaintext : Word8Vector.vector} -> Word8Vector.vector

  (* `keyUnwrapPad {kek, ciphertext}` unwraps and verifies RFC 5649 AES-KWP ciphertext.

     Raises: `AesError` (`"AES-KWP-TAG"`) if integrity check value or padding is invalid. *)
  val keyUnwrapPad : {kek : key, ciphertext : Word8Vector.vector} -> Word8Vector.vector
end
