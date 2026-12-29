(* 7z `7zAES` (Method `06 F1 07 01`) encryption and decryption over `Aes`.

   Provides the variable-length salt/IV/cycles property codec, UTF-16LE
   password `2^N`-round SHA-256 KDF with DoS cap, and zero-padded AES-256-CBC.

   Area: Compression and archives *)
signature SEVEN_ZIP_CRYPTO =
sig
  (* Decoded `06 F1 07 01` `7zAES` coder properties. *)
  type aes_props = {
    numCyclesPower : int,
    salt : Word8Vector.vector,
    iv : Word8Vector.vector
  }

  (* Raised on malformed `7zAES` property bytes, KDF cycle limit exceeded, or block alignment errors. *)
  exception CryptoError of {code : string, message : string}

  (* Default `numCyclesPower` (`19` = `524,288` SHA-256 iterations, matching official 7-Zip). *)
  val defaultCyclesPower : int

  (* Default maximum `numCyclesPower` accepted on read (`24` = `16,777,216` iterations) against KDF DoS bombs. *)
  val defaultMaxCyclesPower : int

  (* `decodeProps v` parses the 1..34-byte `06 F1 07 01` property block. *)
  val decodeProps : Word8Vector.vector -> aes_props

  (* `encodeProps p` serializes `aes_props` into minimal canonical 7z wire bytes.

     Example: `decodeProps (encodeProps {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, Word8.fromInt)}) = {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, Word8.fromInt)}` *)
  val encodeProps : aes_props -> Word8Vector.vector

  (* `deriveKey {password, props, maxCyclesPower}` derives the 32-byte AES-256 key via UTF-16LE + `2^numCyclesPower` SHA-256 rounds.

     Raises: `CryptoError` with `"KDF-LIMIT"` if `numCyclesPower <> 63` and `numCyclesPower > maxCyclesPower`. *)
  val deriveKey : {password : string, props : aes_props, maxCyclesPower : int} -> Word8Vector.vector

  (* `encrypt {password, props, data}` encrypts `data` under 7zAES zero-padded AES-256-CBC. *)
  val encrypt : {password : string, props : aes_props, data : Word8Vector.vector} -> Word8Vector.vector

  (* `decrypt {password, props, maxCyclesPower, unpackSize, data}` decrypts 7zAES ciphertext and trims to `unpackSize`. *)
  val decrypt : {
    password : string,
    props : aes_props,
    maxCyclesPower : int,
    unpackSize : IntInf.int,
    data : Word8Vector.vector
  } -> Word8Vector.vector

  (* `makeRandomProps {cyclesPower, saltLen, ivLen, seed}` generates `aes_props` with fresh salt and IV (16-byte padded). *)
  val makeRandomProps : {cyclesPower : int, saltLen : int, ivLen : int, seed : Word64.word option} -> aes_props
end
