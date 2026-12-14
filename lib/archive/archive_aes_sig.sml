(* Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher,
   CBC mode (used by 7z `7zAES`), and little-endian 1-based CTR mode (used by
   ZIP WinZip AE-1 / AE-2).

   Area: Compression *)
signature ARCHIVE_AES =
sig
  (* Expanded FIPS 197 AES round-key schedule (10, 12, or 14 rounds). *)
  type key

  (* Mutable streaming AES-CBC encryption or decryption state. *)
  type cbc_state

  (* Raised on invalid AES key length (must be 16, 24, or 32 bytes), invalid IV length (must be 16 bytes), or non-block-aligned CBC input. *)
  exception AesError of {code : string, message : string}

  (* `expandKey rawKey` expands a 16-, 24-, or 32-byte key into an AES key schedule.

     Raises: `AesError` with `"AES-KEY-LEN"` if `Word8Vector.length rawKey` is not 16, 24, or 32. *)
  val expandKey : Word8Vector.vector -> key

  (* `encryptBlock (k, plain16)` encrypts one 16-byte block under `k` (FIPS 197 Cipher). *)
  val encryptBlock : key * Word8Vector.vector -> Word8Vector.vector

  (* `decryptBlock (k, cipher16)` decrypts one 16-byte block under `k` (FIPS 197 InvCipher).

     Example: `let val k = expandKey (Word8Vector.tabulate (16, Word8.fromInt)) val p = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 17)) in decryptBlock (k, encryptBlock (k, p)) = p end` *)
  val decryptBlock : key * Word8Vector.vector -> Word8Vector.vector

  (* `encryptBlockInto (k, src, dst)` encrypts 16 bytes from `src` into `dst` with zero allocation. *)
  val encryptBlockInto : key * Word8Array.array * Word8Array.array -> unit

  (* `decryptBlockInto (k, src, dst)` decrypts 16 bytes from `src` into `dst` with zero allocation. *)
  val decryptBlockInto : key * Word8Array.array * Word8Array.array -> unit

  (* `cbcEncrypt {key, iv, data}` encrypts 16-byte-aligned `data` under AES-CBC without adding extra padding.

     Raises: `AesError` with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`. *)
  val cbcEncrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncryptZeroPad {key, iv, data}` encrypts `data` under AES-CBC, zero-padding the final partial block to 16 bytes (7z `7zAES` framing). *)
  val cbcEncryptZeroPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcDecrypt {key, iv, data}` decrypts 16-byte-aligned ciphertext `data` under AES-CBC.

     Raises: `AesError` with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`. *)
  val cbcDecrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `ecbEncryptZeroPad {key, data}` encrypts `data` under AES-ECB, zero-padding the final partial block to 16 bytes (`[MS-OFFCRYPTO]` Standard Encryption). *)
  val ecbEncryptZeroPad : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* `ecbDecrypt {key, data}` decrypts 16-byte-aligned ciphertext `data` under AES-ECB.

     Raises: `AesError` with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`. *)
  val ecbDecrypt : {key : key, data : Word8Vector.vector} -> Word8Vector.vector

  (* `newCbcState {key, iv}` allocates streaming AES-CBC state initialized with 16-byte `iv`. *)
  val newCbcState : {key : key, iv : Word8Vector.vector} -> cbc_state

  (* `cbcEncryptBlocks (st, sl)` encrypts 16-byte-aligned slice `sl` in streaming CBC mode, advancing `st`. *)
  val cbcEncryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `cbcDecryptBlocks (st, sl)` decrypts 16-byte-aligned slice `sl` in streaming CBC mode, advancing `st`. *)
  val cbcDecryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `ctrCryptLE {key, initialCounter, data}` applies little-endian 128-bit counter-mode AES keystream (WinZip AE-1/AE-2 starts at `1`). *)
  val ctrCryptLE : {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncryptPkcs7 {key, iv, data}` encrypts `data` under AES-CBC with RFC 5652 PKCS#7 padding (1..16 bytes). *)
  val cbcEncryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcDecryptPkcs7 {key, iv, data}` decrypts PKCS#7-padded AES-CBC ciphertext.

     Raises: `AesError` with `"AES-PAD"` if padding is invalid. *)
  val cbcDecryptPkcs7 : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcEncryptW3cPad {key, iv, padBytes, data}` encrypts `data` under AES-CBC with W3C XML Encryption 1.1 section 5.2 padding.

     Pads with `p - 1` bytes from `padBytes` (zero-filled if shorter) followed by the final length byte `p` in `1..16` (OASIS ODF 1.2/1.3 default). *)
  val cbcEncryptW3cPad : {
    key : key,
    iv : Word8Vector.vector,
    padBytes : Word8Vector.vector,
    data : Word8Vector.vector
  } -> Word8Vector.vector

  (* `cbcDecryptW3cPad {key, iv, data}` decrypts W3C XML Encryption 1.1 padded AES-CBC ciphertext.

     Raises: `AesError` with `"AES-PAD"` if the final length byte is outside `1..16`. *)
  val cbcDecryptW3cPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `gcmEncrypt {key, iv, aad, plaintext}` performs NIST SP 800-38D AES-GCM authenticated encryption.

     Returns `{ciphertext, tag}` with a 16-byte authentication tag.

     Example: `let val k = expandKey (Word8Vector.tabulate (16, fn _ => 0w0)) val iv = Word8Vector.tabulate (12, fn _ => 0w0) val {ciphertext, tag} = gcmEncrypt {key = k, iv = iv, aad = Word8Vector.fromList [], plaintext = Byte.stringToBytes "odf"} in gcmDecrypt {key = k, iv = iv, aad = Word8Vector.fromList [], ciphertext = ciphertext, tag = tag} = Byte.stringToBytes "odf" end` *)
  val gcmEncrypt : {
    key : key,
    iv : Word8Vector.vector,
    aad : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}

  (* `gcmDecrypt {key, iv, aad, ciphertext, tag}` verifies `tag` in constant time and decrypts NIST SP 800-38D AES-GCM ciphertext.

     Raises: `AesError` with `"AES-GCM-AUTH"` on authentication failure. *)
  val gcmDecrypt : {
    key : key,
    iv : Word8Vector.vector,
    aad : Word8Vector.vector,
    ciphertext : Word8Vector.vector,
    tag : Word8Vector.vector
  } -> Word8Vector.vector
end
