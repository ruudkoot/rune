(* Unified Authenticated Encryption with Associated Data (AEAD) facade covering
   all five TLS 1.3 RFC 8446 section B.4 cipher suites.

   Area: Cryptography and digests *)
signature CRYPTO_AEAD =
sig
  (* All five TLS 1.3 RFC 8446 AEAD algorithms. *)
  datatype alg =
      Aes128Gcm
    | Aes256Gcm
    | ChaCha20Poly1305
    | Aes128Ccm
    | Aes128Ccm8

  (* `keyLen a` returns the required key length in bytes (`16` or `32`).

     Example: `CryptoAead.keyLen CryptoAead.Aes256Gcm = 32` *)
  val keyLen : alg -> int

  (* `nonceLen a` returns the standard TLS 1.3 nonce length in bytes (`12`). *)
  val nonceLen : alg -> int

  (* `tagLen a` returns the authentication tag length in bytes (`16`, or `8` for `Aes128Ccm8`). *)
  val tagLen : alg -> int

  (* Pre-expanded per-key AEAD context amortizing AES key expansion and GHASH tables across records. *)
  type ctx

  (* `prepare (alg, key)` validates `key` length and pre-expands per-key state for `alg`.

     Raises: `CryptoError.CryptoError` (`"AEAD-KEY-LEN"`) if key length is invalid. *)
  val prepare : alg * Word8Vector.vector -> ctx

  (* `algOf c` returns the AEAD algorithm bound to `c`. *)
  val algOf : ctx -> alg

  (* `sealCtx (c, {nonce, aad, plaintext})` encrypts and authenticates `plaintext` using pre-expanded `c`.

     Raises: `CryptoError.CryptoError` (`"AEAD-NONCE-LEN"`) if `nonce` is not 12 bytes. *)
  val sealCtx : ctx * {
    nonce : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `openCtx (c, {nonce, aad, ciphertext, tag})` verifies `tag` in constant time and decrypts using `c`.

     Returns `NONE` on verification failure or invalid `nonce`/`tag` length. *)
  val openCtx : ctx * {
    nonce : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector option

  (* `seal {alg, key, nonce, aad, plaintext}` encrypts and authenticates `plaintext` under `alg`.

     Raises: `CryptoError.CryptoError` (`"AEAD-KEY-LEN"` or `"AEAD-NONCE-LEN"`) if key or nonce length is invalid. *)
  val seal : {
    alg : alg,
    key : Word8Vector.vector,
    nonce : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `openBox {alg, key, nonce, aad, ciphertext, tag}` verifies `tag` in constant time and returns `SOME plaintext`, or `NONE` on authentication failure.

     Example: `let val k = Word8Vector.tabulate (16, Word8.fromInt) val n = Word8Vector.tabulate (12, Word8.fromInt) val p = Byte.stringToBytes "tls13" val {ciphertext, tag} = CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = k, nonce = n, aad = Word8Vector.fromList [], plaintext = p} in CryptoAead.openBox {alg = CryptoAead.Aes128Gcm, key = k, nonce = n, aad = Word8Vector.fromList [], ciphertext = ciphertext, tag = tag} = SOME p end` *)
  val openBox : {
    alg : alg,
    key : Word8Vector.vector,
    nonce : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector option
end
