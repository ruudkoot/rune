(* Explicitly quarantined legacy symmetric ciphers for decrypting historical
   PKCS#12 (`.p12`/`.pfx`), legacy PKCS#5/PKCS#8 encrypted keys, and legacy
   ODF 1.0–1.2 archives: DES, Triple-DES (3DES-EDE-CBC), RC2-CBC, RC4, and
   Blowfish-CFB-64 / Blowfish-CBC.

   NEVER use these algorithms for new encryption; prefer `Aes` or `ChaCha20`.

   Area: Cryptography *)
signature LEGACY_CIPHER =
sig
  (* Raised on invalid key/IV length or invalid PKCS#7 padding. *)
  exception LegacyCipherError of {code : string, message : string}

  (* ---- DES & Triple-DES (FIPS 46-3 / SP 800-67) ---- *)

  (* `desEncryptBlock (key8, block8)` encrypts one 8-byte DES block. *)
  val desEncryptBlock : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector

  (* `desDecryptBlock (key8, block8)` decrypts one 8-byte DES block. *)
  val desDecryptBlock : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector

  (* `tripleDesCbcEncrypt {key24, iv8, data}` encrypts `data` under 3-key EDE 3DES-CBC with PKCS#7 padding. *)
  val tripleDesCbcEncrypt : {key24 : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `tripleDesCbcDecrypt {key24, iv8, data}` decrypts PKCS#7-padded 3-key EDE 3DES-CBC ciphertext.

     Example: `let val k = Word8Vector.tabulate (24, Word8.fromInt) val iv = Word8Vector.tabulate (8, Word8.fromInt) val p = Byte.stringToBytes "legacy-p12" in LegacyCipher.tripleDesCbcDecrypt {key24 = k, iv8 = iv, data = LegacyCipher.tripleDesCbcEncrypt {key24 = k, iv8 = iv, data = p}} = p end` *)
  val tripleDesCbcDecrypt : {key24 : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* ---- RC2-CBC (RFC 2268, PKCS#12 pbeWithSHAAnd40BitRC2-CBC) ---- *)

  (* `rc2CbcEncrypt {key, effectiveBits, iv8, data}` encrypts `data` under RFC 2268 RC2-CBC with PKCS#7 padding. *)
  val rc2CbcEncrypt : {key : Word8Vector.vector, effectiveBits : int, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `rc2CbcDecrypt {key, effectiveBits, iv8, data}` decrypts PKCS#7-padded RC2-CBC ciphertext. *)
  val rc2CbcDecrypt : {key : Word8Vector.vector, effectiveBits : int, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* ---- RC4 (ARC4) ---- *)

  (* `rc4Crypt {key, data}` applies the RC4 keystream to `data`. *)
  val rc4Crypt : {key : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* ---- Blowfish (Legacy ODF 1.0-1.2) ---- *)

  (* `blowfishCfb64Encrypt {key, iv8, data}` encrypts `data` under 64-bit Blowfish-CFB (ODF 1.0–1.2 legacy profile). *)
  val blowfishCfb64Encrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `blowfishCfb64Decrypt {key, iv8, data}` decrypts 64-bit Blowfish-CFB ciphertext. *)
  val blowfishCfb64Decrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `blowfishCbcEncrypt {key, iv8, data}` encrypts `data` under PKCS#7-padded Blowfish-CBC. *)
  val blowfishCbcEncrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `blowfishCbcDecrypt {key, iv8, data}` decrypts PKCS#7-padded Blowfish-CBC ciphertext. *)
  val blowfishCbcDecrypt : {key : Word8Vector.vector, iv8 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector
end
