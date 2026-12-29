(* Pure Standard ML ARJ entry encryption and decryption codecs.

   Supports Standard ARJ Garble (version 0/1), GOST-40 (version 4, `-hg!`), and
   GOST-256 / GOST-256-Long (version 2/3, `ARJCRYPT` `-hg`) over pure
   `Word32` GOST 28147-89 CFB with ARJ's exact S-boxes and 2048-round KDF.

   Area: Compression and archives *)
signature ARJ_CRYPTO =
sig
  (* Mutable streaming cipher state (chunk-invariant across 1-byte and multi-byte calls). *)
  type state

  (* Parameters initializing an ARJ entry cipher.

     `mode` selects Standard Garble, GOST-40, GOST-256, or GOST-256-Long.
     `password` is the raw password string.
     `passwordModifier` is the 1-byte local-header modifier (`header[11]`).
     `rawMtime` is the raw 32-bit local-header timestamp (`garble_ftime`, used
     by GOST-40 and GOST-256 key derivation). *)
  type init_params = {
    mode : ArjFormat.encryption,
    password : string,
    passwordModifier : Word8.word,
    rawMtime : Word32.word
  }

  (* Raised on unsupported encryption modes or empty passwords. *)
  exception CryptoError of {code : string, message : string}

  (* `initEncrypt params` creates a fresh streaming encryption state. *)
  val initEncrypt : init_params -> state

  (* `initDecrypt params` creates a fresh streaming decryption state. *)
  val initDecrypt : init_params -> state

  (* `transformSlice (st, sl)` encrypts or decrypts slice `sl`, advancing `st`. *)
  val transformSlice : state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `encryptBytes params data` encrypts `data` in one shot.

     Example: `let val p = {mode = ArjFormat.StandardGarble, password = "secret", passwordModifier = 0wx2A, rawMtime = 0wx58210000} val plain = Byte.stringToBytes "hello arj" in decryptBytes p (encryptBytes p plain) = plain end` *)
  val encryptBytes : init_params -> Word8Vector.vector -> Word8Vector.vector

  (* `decryptBytes params data` decrypts `data` in one shot. *)
  val decryptBytes : init_params -> Word8Vector.vector -> Word8Vector.vector
end
