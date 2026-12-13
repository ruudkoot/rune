(* Microsoft [MS-OFFCRYPTO] Office Document Cryptography:
   Agile Encryption (v4.4: AES-128/192/256-CBC + SHA-1/256/384/512 + HMAC)
   and Standard Encryption (v2.2/3.2/4.2: AES-128/192/256-ECB + SHA-1)
   over `OpcCfb`.

   Area: Data formats *)
signature OPC_CRYPTO =
sig
  (* Hash algorithm used for Agile password KDF, segment IVs, and HMAC integrity. *)
  datatype hash_alg = Sha1 | Sha256 | Sha384 | Sha512

  (* Supported `[MS-OFFCRYPTO]` encryption schemes. *)
  datatype scheme =
      StandardAes128Sha1
    | StandardAes192Sha1
    | StandardAes256Sha1
    | Agile of {
        keyBits : int,      (* 128, 192, or 256 *)
        hashAlg : hash_alg,
        spinCount : int     (* Office 365 default: 100000 *)
      }

  (* Decryption security limits and integrity options. *)
  type decrypt_options = {
    maxSpinCount : int,
    maxOutputBytes : IntInf.int option,
    verifyDataIntegrity : bool
  }

  (* Safe defaults (`maxSpinCount = 1000000`, `maxOutputBytes = 256 MiB`, `verifyDataIntegrity = true`). *)
  val defaultDecryptOptions : decrypt_options

  (* Encryption parameters (`rngSeed = NONE` draws fresh entropy; `SOME s` yields reproducible output). *)
  type encrypt_options = {
    scheme : scheme,
    rngSeed : Word64.word option
  }

  (* Office 365 default: Agile AES-256-CBC, SHA-512, 100,000 spins. *)
  val defaultEncryptOptions : encrypt_options

  (* Failure categories for `[MS-OFFCRYPTO]`. *)
  datatype error_kind =
      NotEncryptedContainer
    | UnsupportedEncryption
    | CorruptEncryptionInfo
    | SpinCountExceeded
    | WrongPassword
    | IntegrityCheckFailed
    | OutputLimitExceeded

  (* Raised on invalid encrypted containers, wrong passwords, tampered HMACs, or DoS limits. *)
  exception CryptoError of {kind : error_kind, message : string}

  (* `isEncryptedPackage bytes` is `true` iff `bytes` is an OLE2 CFB container
     carrying `EncryptionInfo` and `EncryptedPackage` streams. *)
  val isEncryptedPackage : Word8Vector.vector -> bool

  (* `inspectBytes bytes` inspects the `[MS-OFFCRYPTO]` scheme without requiring a password. *)
  val inspectBytes : Word8Vector.vector -> scheme

  (* `decryptBytes opts {container, password}` verifies password and HMAC integrity
     and returns the decrypted OPC ZIP bytes. *)
  val decryptBytes : decrypt_options -> {container : Word8Vector.vector, password : string} -> Word8Vector.vector

  (* `decryptFile opts {path, password}` decrypts an on-disk encrypted Office file. *)
  val decryptFile : decrypt_options -> {path : string, password : string} -> Word8Vector.vector

  (* `encryptBytes opts {packageBytes, password}` encrypts OPC ZIP bytes into an
     OLE2 CFB `[MS-OFFCRYPTO]` container interoperable with Office 365.

     Example: `let val opts = {scheme = Agile {keyBits = 128, hashAlg = Sha256, spinCount = 100}, rngSeed = SOME 0w42} val pt = Byte.stringToBytes "PK-test-payload" val enc = encryptBytes opts {packageBytes = pt, password = "secret"} in decryptBytes defaultDecryptOptions {container = enc, password = "secret"} = pt end` *)
  val encryptBytes : encrypt_options -> {packageBytes : Word8Vector.vector, password : string} -> Word8Vector.vector

  (* `encryptFile opts {packageBytes, password, outPath}` writes an encrypted Office file atomically. *)
  val encryptFile : encrypt_options -> {packageBytes : Word8Vector.vector, password : string, outPath : string} -> unit
end
