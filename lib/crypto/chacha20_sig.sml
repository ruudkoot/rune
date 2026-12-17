(* RFC 8439 ChaCha20 stream cipher, XChaCha20 (192-bit nonce), Poly1305
   one-time authenticator, and ChaCha20-Poly1305 AEAD (`TLS_CHACHA20_POLY1305_SHA256`).

   Area: Cryptography *)
signature CHACHA20 =
sig
  (* Raised on invalid key/nonce/tag length or AEAD authentication failure. *)
  exception ChaChaError of {code : string, message : string}

  (* `block {key, counter, nonce12}` generates one raw 64-byte ChaCha20 keystream block (also used for QUIC RFC 9001 header protection). *)
  val block : {key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector} -> Word8Vector.vector

  (* `crypt {key, counter, nonce12, data}` XORs `data` with the RFC 8439 ChaCha20 keystream starting at `counter`. *)
  val crypt : {key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `hchacha20 {key, nonce16}` derives a 32-byte subkey per draft-irtf-cfrg-xchacha. *)
  val hchacha20 : {key : Word8Vector.vector, nonce16 : Word8Vector.vector} -> Word8Vector.vector

  (* `xchacha20Crypt {key, counter, nonce24, data}` XORs `data` with the XChaCha20 keystream (192-bit nonce). *)
  val xchacha20Crypt : {key : Word8Vector.vector, counter : Word32.word, nonce24 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `poly1305 {key32, data}` computes the 16-byte RFC 8439 section 2.5 Poly1305 authentication tag. *)
  val poly1305 : {key32 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `aeadEncrypt {key, nonce12, aad, plaintext}` encrypts and authenticates under RFC 8439 section 2.8 ChaCha20-Poly1305.

     Example: `let val k = Word8Vector.tabulate (32, Word8.fromInt) val n = Word8Vector.tabulate (12, Word8.fromInt) val p = Byte.stringToBytes "hello" val {ciphertext, tag} = ChaCha20.aeadEncrypt {key = k, nonce12 = n, aad = Word8Vector.fromList [], plaintext = p} in ChaCha20.aeadDecrypt {key = k, nonce12 = n, aad = Word8Vector.fromList [], ciphertext = ciphertext, tag = tag} = p end` *)
  val aeadEncrypt : {
    key : Word8Vector.vector,
    nonce12 : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `aeadDecrypt {key, nonce12, aad, ciphertext, tag}` authenticates `tag` in constant time and decrypts ChaCha20-Poly1305 ciphertext.

     Raises: `ChaChaError` (`"CHACHA-TAG"`) on authentication failure without releasing plaintext. *)
  val aeadDecrypt : {
    key : Word8Vector.vector,
    nonce12 : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector
end
