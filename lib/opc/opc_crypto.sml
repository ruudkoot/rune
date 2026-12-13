(* Microsoft [MS-OFFCRYPTO] Agile (v4.4) and Standard (v2.2/3.2/4.2) Office
   Document Cryptography over OpcCfb, ArchiveAes, and lib/digest
   (docs/plans/lib/ooxml.md, M3).

   Implements: OPC_CRYPTO *)
structure OpcCrypto :> OPC_CRYPTO =
struct
  datatype hash_alg = Sha1 | Sha256 | Sha384 | Sha512

  datatype scheme =
      StandardAes128Sha1
    | StandardAes192Sha1
    | StandardAes256Sha1
    | Agile of {
        keyBits : int,
        hashAlg : hash_alg,
        spinCount : int
      }

  type decrypt_options = {
    maxSpinCount : int,
    maxOutputBytes : IntInf.int option,
    verifyDataIntegrity : bool
  }

  val defaultDecryptOptions : decrypt_options = {
    maxSpinCount = 1000000,
    maxOutputBytes = SOME (IntInf.fromInt (256 * 1024 * 1024)),
    verifyDataIntegrity = true
  }

  type encrypt_options = {
    scheme : scheme,
    rngSeed : Word64.word option
  }

  val defaultEncryptOptions : encrypt_options = {
    scheme = Agile {keyBits = 256, hashAlg = Sha512, spinCount = 100000},
    rngSeed = NONE
  }

  datatype error_kind =
      NotEncryptedContainer
    | UnsupportedEncryption
    | CorruptEncryptionInfo
    | SpinCountExceeded
    | WrongPassword
    | IntegrityCheckFailed
    | OutputLimitExceeded

  exception CryptoError of {kind : error_kind, message : string}

  fun fail (k, msg) = raise CryptoError {kind = k, message = msg}

  (* Standard Agile block keys ([MS-OFFCRYPTO] section 2.3.4.13) *)
  val blkVerifierInput = Word8Vector.fromList [0wxFE, 0wxA7, 0wxD2, 0wx76, 0wx3B, 0wx4B, 0wx9E, 0wx79]
  val blkVerifierValue = Word8Vector.fromList [0wxD7, 0wxAA, 0wx0F, 0wx6D, 0wx30, 0wx61, 0wx34, 0wx4E]
  val blkKeyValue      = Word8Vector.fromList [0wx14, 0wx6E, 0wx0B, 0wxE7, 0wxAB, 0wxAC, 0wxD0, 0wxD6]
  val blkHmacKey       = Word8Vector.fromList [0wx5F, 0wxB2, 0wxAD, 0wx01, 0wx0C, 0wxB9, 0wxE1, 0wxF6]
  val blkHmacValue     = Word8Vector.fromList [0wxA0, 0wx67, 0wx7F, 0wx02, 0wxB2, 0wx2C, 0wx84, 0wx33]

  val nsEnc = "http://schemas.microsoft.com/office/2006/encryption"
  val nsPwd = "http://schemas.microsoft.com/office/2006/keyEncryptor/password"

  fun hashSize Sha1 = 20
    | hashSize Sha256 = 32
    | hashSize Sha384 = 48
    | hashSize Sha512 = 64

  fun hashName Sha1 = "SHA1"
    | hashName Sha256 = "SHA256"
    | hashName Sha384 = "SHA384"
    | hashName Sha512 = "SHA512"

  fun parseHashAlg s =
    case Ascii.toUpper (Ascii.trim s) of
      "SHA1" => Sha1
    | "SHA-1" => Sha1
    | "SHA256" => Sha256
    | "SHA-256" => Sha256
    | "SHA384" => Sha384
    | "SHA-384" => Sha384
    | "SHA512" => Sha512
    | "SHA-512" => Sha512
    | other => fail (UnsupportedEncryption, "unsupported Agile hashAlgorithm '" ^ other ^ "'")

  fun hashBytes (alg : hash_alg, bv : Word8Vector.vector) : Word8Vector.vector =
    case alg of
      Sha1 => Sha1.digestBytes bv
    | Sha256 => Sha256.digestBytes bv
    | Sha384 => Sha384.digestBytes bv
    | Sha512 => Sha512.digestBytes bv

  fun hashPair (alg : hash_alg, a : Word8Vector.vector, b : Word8Vector.vector) : Word8Vector.vector =
    case alg of
      Sha1 => Sha1.finishBytes (Sha1.updateBytes (Sha1.updateBytes (Sha1.empty, a), b))
    | Sha256 => Sha256.finishBytes (Sha256.updateBytes (Sha256.updateBytes (Sha256.empty, a), b))
    | Sha384 => Sha384.finishBytes (Sha384.updateBytes (Sha384.updateBytes (Sha384.empty, a), b))
    | Sha512 => Sha512.finishBytes (Sha512.updateBytes (Sha512.updateBytes (Sha512.empty, a), b))

  fun hmacBytes (alg : hash_alg, key : Word8Vector.vector, msg : Word8Vector.vector) : Word8Vector.vector =
    let
      val ks = Byte.bytesToString key
      val ms = Byte.bytesToString msg
      val res =
        case alg of
          Sha1 => HmacSha1.mac {key = ks, message = ms}
        | Sha256 => HmacSha256.mac {key = ks, message = ms}
        | Sha384 => HmacSha384.mac {key = ks, message = ms}
        | Sha512 => HmacSha512.mac {key = ks, message = ms}
    in
      Byte.stringToBytes res
    end

  fun le32Bytes (n : int) : Word8Vector.vector =
    let
      val a = Word8Array.array (4, 0w0)
      val () = Binary.setU32LE (a, 0, Word32.fromInt n)
    in Word8Array.vector a end

  fun padOrTrunc (bv : Word8Vector.vector, targetLen : int, padByte : Word8.word) : Word8Vector.vector =
    let val n = Word8Vector.length bv
    in
      if n = targetLen then bv
      else Word8Vector.tabulate (targetLen, fn i => if i < n then Word8Vector.sub (bv, i) else padByte)
    end

  fun zeroPad16 (bv : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length bv
      val rem = n mod 16
    in
      if rem = 0 then bv
      else padOrTrunc (bv, n + (16 - rem), 0w0)
    end

  fun randomBytes (rngSeed : Word64.word option, n : int) : Word8Vector.vector * Word64.word option =
    let
      val g0 =
        case rngSeed of
          SOME s => Random.fromSeed s
        | NONE => Random.fromEntropy ()
      val arr = Word8Array.array (n, 0w0)
      fun fill (i, g) =
        if i >= n then g
        else
          let val (w, g') = Random.word64 g
              fun put (j, v) =
                if j >= 8 orelse i + j >= n then ()
                else (Word8Array.update (arr, i + j, Word8.fromInt (Word64.toInt (Word64.andb (v, 0wxFF))));
                      put (j + 1, Word64.>> (v, 0w8)))
          in put (0, w); fill (i + 8, g') end
      val g1 = fill (0, g0)
      val nextSeed = case rngSeed of NONE => NONE | SOME _ => SOME (#1 (Random.word64 g1))
    in
      (Word8Array.vector arr, nextSeed)
    end

  (* ---- Agile password key derivation ([MS-OFFCRYPTO] section 2.3.4.11) ---- *)

  fun agileSpinHash (alg : hash_alg, salt : Word8Vector.vector, password : string, spinCount : int) : Word8Vector.vector =
    let
      val pwUtf16 = Encoding.encodeString (Encoding.Utf16LE, password)
      val h0 = hashPair (alg, salt, pwUtf16)
      val iterArr = Word8Array.array (4, 0w0)
      fun loop (i, cur) =
        if i >= spinCount then cur
        else
          let
            val () = Binary.setU32LE (iterArr, 0, Word32.fromInt i)
            val nxt = hashPair (alg, Word8Array.vector iterArr, cur)
          in loop (i + 1, nxt) end
    in
      loop (0, h0)
    end

  fun agileDeriveKey (alg : hash_alg, hSpin : Word8Vector.vector, blockKey : Word8Vector.vector, keyBytes : int) : Word8Vector.vector =
    padOrTrunc (hashPair (alg, hSpin, blockKey), keyBytes, 0wx36)

  fun agileDeriveIv (alg : hash_alg, salt : Word8Vector.vector, blockKey : Word8Vector.vector, blockSize : int) : Word8Vector.vector =
    padOrTrunc (hashPair (alg, salt, blockKey), blockSize, 0wx36)

  (* ---- Standard Encryption SHA-1 CryptDeriveKey ([MS-OFFCRYPTO] section 2.3.4.7) ---- *)

  fun standardDeriveAesKey (salt : Word8Vector.vector, password : string, keyBytes : int) : Word8Vector.vector =
    let
      val pwUtf16 = Encoding.encodeString (Encoding.Utf16LE, password)
      val h0 = hashPair (Sha1, salt, pwUtf16)
      val iterArr = Word8Array.array (4, 0w0)
      fun spin (i, cur) =
        if i >= 50000 then cur
        else
          (Binary.setU32LE (iterArr, 0, Word32.fromInt i);
           spin (i + 1, hashPair (Sha1, Word8Array.vector iterArr, cur)))
      val hSpin = spin (0, h0)
      val hFinal = hashPair (Sha1, hSpin, le32Bytes 0)
      fun xpad padByte =
        Word8Vector.tabulate (64, fn i =>
          if i < 20 then Word8.xorb (Word8Vector.sub (hFinal, i), padByte) else padByte)
      val x1 = Sha1.digestBytes (xpad 0wx36)
      val x2 = Sha1.digestBytes (xpad 0wx5C)
      val x3 = Word8Vector.concat [x1, x2]
    in
      Word8VectorSlice.vector (Word8VectorSlice.slice (x3, 0, SOME keyBytes))
    end

  (* ---- Parsing EncryptionInfo ---- *)

  datatype parsed_enc =
      ParsedStandard of {
        keyBits : int,
        salt : Word8Vector.vector,
        encVerifier : Word8Vector.vector,
        encVerifierHash : Word8Vector.vector
      }
    | ParsedAgile of {
        kdSalt : Word8Vector.vector,
        kdBlockSize : int,
        kdKeyBits : int,
        kdHashAlg : hash_alg,
        kdHashSize : int,
        integrity : {encHmacKey : Word8Vector.vector, encHmacValue : Word8Vector.vector} option,
        pkSalt : Word8Vector.vector,
        pkBlockSize : int,
        pkKeyBits : int,
        pkHashAlg : hash_alg,
        pkHashSize : int,
        pkSpinCount : int,
        encVerifInput : Word8Vector.vector,
        encVerifHash : Word8Vector.vector,
        encKeyValue : Word8Vector.vector
      }

  fun reqAttr (el : Xml.element, name : string) : string =
    case Xml.attrVal (el, name) of
      SOME v => v
    | NONE => fail (CorruptEncryptionInfo, "missing attribute '" ^ name ^ "' in Agile EncryptionInfo XML")

  fun reqInt (el : Xml.element, name : string) : int =
    case Int.fromString (Ascii.trim (reqAttr (el, name))) of
      SOME n => n
    | NONE => fail (CorruptEncryptionInfo, "invalid integer attribute '" ^ name ^ "'")

  fun reqB64 (el : Xml.element, name : string) : Word8Vector.vector =
    case Base64.decode (reqAttr (el, name)) of
      SOME bv => bv
    | NONE => fail (CorruptEncryptionInfo, "invalid base64 attribute '" ^ name ^ "'")

  fun parseEncryptionInfo (bv : Word8Vector.vector) : parsed_enc =
    let
      val () = if Word8Vector.length bv < 8 then fail (CorruptEncryptionInfo, "EncryptionInfo shorter than 8 bytes") else ()
      val vMajor = Binary.getU16LE (bv, 0)
      val vMinor = Binary.getU16LE (bv, 2)
    in
      if vMajor = 4 andalso vMinor = 4 then
        let
          val xmlBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bv, 8, NONE))
          val doc =
            Xml.parseBytes XmlConfig.default xmlBytes
            handle XmlPos.XmlError {message, ...} => fail (CorruptEncryptionInfo, "Agile XML error: " ^ message)
          val root = #root doc
          val kd =
            case Xml.findChild (root, {uri = SOME nsEnc, localName = "keyData"}) of
              SOME e => e
            | NONE => fail (CorruptEncryptionInfo, "missing <keyData> in Agile EncryptionInfo")
          val () =
            if reqAttr (kd, "cipherAlgorithm") <> "AES" orelse reqAttr (kd, "cipherChaining") <> "ChainingModeCBC" then
              fail (UnsupportedEncryption, "only AES-CBC Agile encryption is supported")
            else ()
          val integrityOpt =
            case Xml.findChild (root, {uri = SOME nsEnc, localName = "dataIntegrity"}) of
              NONE => NONE
            | SOME di => SOME {encHmacKey = reqB64 (di, "encryptedHmacKey"), encHmacValue = reqB64 (di, "encryptedHmacValue")}
          val kes =
            case Xml.findChild (root, {uri = SOME nsEnc, localName = "keyEncryptors"}) of
              SOME e => Xml.findChildren (e, {uri = SOME nsEnc, localName = "keyEncryptor"})
            | NONE => fail (CorruptEncryptionInfo, "missing <keyEncryptors>")
          val pk =
            case List.mapPartial (fn ke => Xml.findChild (ke, {uri = SOME nsPwd, localName = "encryptedKey"})) kes of
              e :: _ => e
            | [] => fail (UnsupportedEncryption, "no password <p:encryptedKey> found in Agile EncryptionInfo")
          val () =
            if reqAttr (pk, "cipherAlgorithm") <> "AES" orelse reqAttr (pk, "cipherChaining") <> "ChainingModeCBC" then
              fail (UnsupportedEncryption, "only AES-CBC password keyEncryptor is supported")
            else ()
        in
          ParsedAgile {
            kdSalt = reqB64 (kd, "saltValue"),
            kdBlockSize = reqInt (kd, "blockSize"),
            kdKeyBits = reqInt (kd, "keyBits"),
            kdHashAlg = parseHashAlg (reqAttr (kd, "hashAlgorithm")),
            kdHashSize = reqInt (kd, "hashSize"),
            integrity = integrityOpt,
            pkSalt = reqB64 (pk, "saltValue"),
            pkBlockSize = reqInt (pk, "blockSize"),
            pkKeyBits = reqInt (pk, "keyBits"),
            pkHashAlg = parseHashAlg (reqAttr (pk, "hashAlgorithm")),
            pkHashSize = reqInt (pk, "hashSize"),
            pkSpinCount = reqInt (pk, "spinCount"),
            encVerifInput = reqB64 (pk, "encryptedVerifierHashInput"),
            encVerifHash = reqB64 (pk, "encryptedVerifierHashValue"),
            encKeyValue = reqB64 (pk, "encryptedKeyValue")
          }
        end
      else if (vMajor = 2 orelse vMajor = 3 orelse vMajor = 4) andalso vMinor = 2 then
        let
          val () = if Word8Vector.length bv < 12 then fail (CorruptEncryptionInfo, "truncated Standard EncryptionInfo") else ()
          val hdrSize = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (bv, 8)), ~1)
          val () = if hdrSize < 32 orelse 12 + hdrSize + 68 > Word8Vector.length bv then
                     fail (CorruptEncryptionInfo, "truncated Standard EncryptionHeader/Verifier")
                   else ()
          val algId = Binary.getU32LE (bv, 12 + 8)
          val algHash = Binary.getU32LE (bv, 12 + 12)
          val keyBits = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (bv, 12 + 16)), 0)
          val () =
            if (algId <> 0wx0000660E andalso algId <> 0wx0000660F andalso algId <> 0wx00006610 andalso algId <> 0w0)
               orelse (algHash <> 0wx00008004 andalso algHash <> 0w0)
            then fail (UnsupportedEncryption, "only AES + SHA-1 Standard Encryption is supported")
            else if keyBits <> 128 andalso keyBits <> 192 andalso keyBits <> 256 then
              fail (UnsupportedEncryption, "invalid Standard AES keyBits " ^ Int.toString keyBits)
            else ()
          val vOff = 12 + hdrSize
          val saltSize = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (bv, vOff)), 0)
          val () = if saltSize <> 16 then fail (CorruptEncryptionInfo, "Standard Encryption saltSize must be 16") else ()
          val salt = Word8VectorSlice.vector (Word8VectorSlice.slice (bv, vOff + 4, SOME 16))
          val encVerif = Word8VectorSlice.vector (Word8VectorSlice.slice (bv, vOff + 20, SOME 16))
          val encHash = Word8VectorSlice.vector (Word8VectorSlice.slice (bv, vOff + 40, SOME 32))
        in
          ParsedStandard {keyBits = keyBits, salt = salt, encVerifier = encVerif, encVerifierHash = encHash}
        end
      else
        fail (UnsupportedEncryption, "unsupported EncryptionInfo version " ^ Int.toString vMajor ^ "." ^ Int.toString vMinor)
    end

  fun isEncryptedPackage (bytes : Word8Vector.vector) : bool =
    if not (OpcCfb.isCfb bytes) then false
    else
      let
        val c = OpcCfb.openBytes bytes
        val ok = isSome (OpcCfb.find (c, "EncryptionInfo")) andalso isSome (OpcCfb.find (c, "EncryptedPackage"))
        val () = OpcCfb.close c
      in ok end
      handle OpcCfb.CfbError _ => false

  fun inspectBytes (bytes : Word8Vector.vector) : scheme =
    let
      val c = OpcCfb.openBytes bytes handle OpcCfb.CfbError {message, ...} => fail (NotEncryptedContainer, message)
      val infoBytes =
        OpcCfb.readStream (c, "EncryptionInfo")
        handle OpcCfb.CfbError {message, ...} => (OpcCfb.close c; fail (NotEncryptedContainer, message))
      val () = OpcCfb.close c
    in
      case parseEncryptionInfo infoBytes of
        ParsedStandard {keyBits = 128, ...} => StandardAes128Sha1
      | ParsedStandard {keyBits = 192, ...} => StandardAes192Sha1
      | ParsedStandard {keyBits = 256, ...} => StandardAes256Sha1
      | ParsedStandard _ => fail (UnsupportedEncryption, "unsupported Standard key size")
      | ParsedAgile {kdKeyBits, kdHashAlg, pkSpinCount, ...} =>
          Agile {keyBits = kdKeyBits, hashAlg = kdHashAlg, spinCount = pkSpinCount}
    end

  fun decryptBytes (opts : decrypt_options) {container : Word8Vector.vector, password : string} : Word8Vector.vector =
    let
      val c = OpcCfb.openBytes container handle OpcCfb.CfbError {message, ...} => fail (NotEncryptedContainer, message)
      val infoBytes =
        OpcCfb.readStream (c, "EncryptionInfo")
        handle OpcCfb.CfbError {message, ...} => (OpcCfb.close c; fail (NotEncryptedContainer, message))
      val pkgBytes =
        OpcCfb.readStream (c, "EncryptedPackage")
        handle OpcCfb.CfbError {message, ...} => (OpcCfb.close c; fail (NotEncryptedContainer, message))
      val () = OpcCfb.close c
      val () = if Word8Vector.length pkgBytes < 8 then fail (CorruptEncryptionInfo, "EncryptedPackage shorter than 8-byte length") else ()
      val origLenInf = Binary.getU64LE (pkgBytes, 0)
      val () =
        case #maxOutputBytes opts of
          SOME lim => if IntInf.> (origLenInf, lim) then fail (OutputLimitExceeded, "EncryptedPackage declared size exceeds maxOutputBytes") else ()
        | NONE => ()
      val origLen = IntInf.toInt origLenInf handle Overflow => fail (OutputLimitExceeded, "EncryptedPackage length overflows int")
      val encBody = Word8VectorSlice.vector (Word8VectorSlice.slice (pkgBytes, 8, NONE))
      val () = if Word8Vector.length encBody < origLen then fail (CorruptEncryptionInfo, "EncryptedPackage truncated") else ()
    in
      case parseEncryptionInfo infoBytes of
        ParsedStandard {keyBits, salt, encVerifier, encVerifierHash} =>
          let
            val keyBytes = keyBits div 8
            val rawKey = standardDeriveAesKey (salt, password, keyBytes)
            val aesKey = ArchiveAes.expandKey rawKey
            val verif = ArchiveAes.ecbDecrypt {key = aesKey, data = encVerifier}
            val verifHashDec = ArchiveAes.ecbDecrypt {key = aesKey, data = encVerifierHash}
            val expectedHash = Sha1.digestBytes verif
            val actualHash = Word8VectorSlice.vector (Word8VectorSlice.slice (verifHashDec, 0, SOME 20))
            val () =
              if not (ConstantTime.equalBytes (expectedHash, actualHash)) then
                fail (WrongPassword, "wrong password for Standard encrypted Office package")
              else ()
            val decPadded = ArchiveAes.ecbDecrypt {key = aesKey, data = encBody}
          in
            Word8VectorSlice.vector (Word8VectorSlice.slice (decPadded, 0, SOME origLen))
          end
      | ParsedAgile {kdSalt, kdBlockSize, kdKeyBits, kdHashAlg, kdHashSize, integrity,
                     pkSalt, pkBlockSize, pkKeyBits, pkHashAlg, pkHashSize, pkSpinCount,
                     encVerifInput, encVerifHash, encKeyValue} =>
          let
            val () =
              if pkSpinCount < 0 orelse pkSpinCount > #maxSpinCount opts then
                fail (SpinCountExceeded, "Agile spinCount " ^ Int.toString pkSpinCount ^ " exceeds maxSpinCount")
              else if kdBlockSize <> 16 orelse pkBlockSize <> 16 then
                fail (UnsupportedEncryption, "only 16-byte AES blockSize is supported")
              else ()
            val pkKeyBytes = pkKeyBits div 8
            val kdKeyBytes = kdKeyBits div 8
            val hSpin = agileSpinHash (pkHashAlg, pkSalt, password, pkSpinCount)
            val pkIv = padOrTrunc (pkSalt, 16, 0wx36)
            val kVerifIn = ArchiveAes.expandKey (agileDeriveKey (pkHashAlg, hSpin, blkVerifierInput, pkKeyBytes))
            val kVerifVal = ArchiveAes.expandKey (agileDeriveKey (pkHashAlg, hSpin, blkVerifierValue, pkKeyBytes))
            val decInput = ArchiveAes.cbcDecrypt {key = kVerifIn, iv = pkIv, data = encVerifInput}
            val decHash = ArchiveAes.cbcDecrypt {key = kVerifVal, iv = pkIv, data = encVerifHash}
            val computed = hashBytes (pkHashAlg, decInput)
            val actual = Word8VectorSlice.vector (Word8VectorSlice.slice (decHash, 0, SOME (Int.min (pkHashSize, Word8Vector.length decHash))))
            val () =
              if not (ConstantTime.equalBytes (computed, actual)) then
                fail (WrongPassword, "wrong password for Agile encrypted Office package")
              else ()
            val kSecretWrap = ArchiveAes.expandKey (agileDeriveKey (pkHashAlg, hSpin, blkKeyValue, pkKeyBytes))
            val secretRaw = Word8VectorSlice.vector (Word8VectorSlice.slice (
              ArchiveAes.cbcDecrypt {key = kSecretWrap, iv = pkIv, data = encKeyValue}, 0, SOME kdKeyBytes))
            val secretKey = ArchiveAes.expandKey secretRaw
            val () =
              case (integrity, #verifyDataIntegrity opts) of
                (SOME {encHmacKey, encHmacValue}, true) =>
                  let
                    val ivKey = agileDeriveIv (kdHashAlg, kdSalt, blkHmacKey, 16)
                    val ivVal = agileDeriveIv (kdHashAlg, kdSalt, blkHmacValue, 16)
                    val hmacKey = Word8VectorSlice.vector (Word8VectorSlice.slice (
                      ArchiveAes.cbcDecrypt {key = secretKey, iv = ivKey, data = encHmacKey}, 0, SOME kdHashSize))
                    val expectedHmac = Word8VectorSlice.vector (Word8VectorSlice.slice (
                      ArchiveAes.cbcDecrypt {key = secretKey, iv = ivVal, data = encHmacValue}, 0, SOME kdHashSize))
                    val actualHmac = hmacBytes (kdHashAlg, hmacKey, pkgBytes)
                  in
                    if not (ConstantTime.equalBytes (expectedHmac, actualHmac)) then
                      fail (IntegrityCheckFailed, "Agile dataIntegrity HMAC mismatch")
                    else ()
                  end
              | _ => ()
            (* Decrypt 4096-byte segments *)
            val bodyLen = Word8Vector.length encBody
            val outBuf = ByteBuf.new origLen
            fun decSeg (segIdx, off, rem) =
              if rem <= 0 then ()
              else
                let
                  val chunkLen = Int.min (4096, bodyLen - off)
                  val () = if chunkLen <= 0 orelse chunkLen mod 16 <> 0 then
                             fail (CorruptEncryptionInfo, "unaligned Agile EncryptedPackage segment")
                           else ()
                  val segCt = Word8VectorSlice.vector (Word8VectorSlice.slice (encBody, off, SOME chunkLen))
                  val segIv = agileDeriveIv (kdHashAlg, kdSalt, le32Bytes segIdx, 16)
                  val segPt = ArchiveAes.cbcDecrypt {key = secretKey, iv = segIv, data = segCt}
                  val take = Int.min (rem, Word8Vector.length segPt)
                in
                  ByteBuf.pushSlice (outBuf, Word8VectorSlice.slice (segPt, 0, SOME take));
                  decSeg (segIdx + 1, off + chunkLen, rem - take)
                end
            val () = decSeg (0, 0, origLen)
          in
            ByteBuf.toVector outBuf
          end
    end

  fun decryptFile opts {path, password} =
    let
      val ins = BinIO.openIn path
      val bv = BinIO.inputAll ins handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      decryptBytes opts {container = bv, password = password}
    end

  fun encryptBytes (opts : encrypt_options) {packageBytes : Word8Vector.vector, password : string} : Word8Vector.vector =
    let
      val origLen = Word8Vector.length packageBytes
      val lenHdr = Word8Array.array (8, 0w0)
      val () = Binary.setU64LE (lenHdr, 0, IntInf.fromInt origLen)
      val lenHdrVec = Word8Array.vector lenHdr
    in
      case #scheme opts of
        Agile {keyBits, hashAlg, spinCount} =>
          let
            val () =
              if keyBits <> 128 andalso keyBits <> 192 andalso keyBits <> 256 then
                fail (UnsupportedEncryption, "Agile keyBits must be 128, 192, or 256")
              else ()
            val keyBytes = keyBits div 8
            val hSize = hashSize hashAlg
            val (kdSalt, s1) = randomBytes (#rngSeed opts, 16)
            val (pkSalt, s2) = randomBytes (s1, 16)
            val (secretRaw, s3) = randomBytes (s2, keyBytes)
            val (verifInput, s4) = randomBytes (s3, 16)
            val (hmacKey, _) = randomBytes (s4, hSize)

            val secretKey = ArchiveAes.expandKey secretRaw
            (* Encrypt 4096-byte segments *)
            val pkgBuf = ByteBuf.new (8 + origLen + 16)
            val () = ByteBuf.pushBytes (pkgBuf, lenHdrVec)
            fun encSeg (segIdx, off) =
              if off >= origLen then ()
              else
                let
                  val take = Int.min (4096, origLen - off)
                  val segPt = Word8VectorSlice.vector (Word8VectorSlice.slice (packageBytes, off, SOME take))
                  val segIv = agileDeriveIv (hashAlg, kdSalt, le32Bytes segIdx, 16)
                  val segCt = ArchiveAes.cbcEncryptZeroPad {key = secretKey, iv = segIv, data = segPt}
                in
                  ByteBuf.pushBytes (pkgBuf, segCt);
                  encSeg (segIdx + 1, off + take)
                end
            val () = encSeg (0, 0)
            val encPkgBytes = ByteBuf.toVector pkgBuf

            (* Data integrity HMAC over entire EncryptedPackage (incl. 8-byte length prefix) *)
            val hmacVal = hmacBytes (hashAlg, hmacKey, encPkgBytes)
            val ivHmacKey = agileDeriveIv (hashAlg, kdSalt, blkHmacKey, 16)
            val ivHmacVal = agileDeriveIv (hashAlg, kdSalt, blkHmacValue, 16)
            val encHmacKey = ArchiveAes.cbcEncrypt {key = secretKey, iv = ivHmacKey, data = zeroPad16 hmacKey}
            val encHmacVal = ArchiveAes.cbcEncrypt {key = secretKey, iv = ivHmacVal, data = zeroPad16 hmacVal}

            (* Password keyEncryptor *)
            val hSpin = agileSpinHash (hashAlg, pkSalt, password, spinCount)
            val pkIv = padOrTrunc (pkSalt, 16, 0wx36)
            val kVerifIn = ArchiveAes.expandKey (agileDeriveKey (hashAlg, hSpin, blkVerifierInput, keyBytes))
            val kVerifVal = ArchiveAes.expandKey (agileDeriveKey (hashAlg, hSpin, blkVerifierValue, keyBytes))
            val kSecretWrap = ArchiveAes.expandKey (agileDeriveKey (hashAlg, hSpin, blkKeyValue, keyBytes))
            val encVerifInput = ArchiveAes.cbcEncrypt {key = kVerifIn, iv = pkIv, data = zeroPad16 verifInput}
            val encVerifHash = ArchiveAes.cbcEncrypt {key = kVerifVal, iv = pkIv, data = zeroPad16 (hashBytes (hashAlg, verifInput))}
            val encKeyValue = ArchiveAes.cbcEncrypt {key = kSecretWrap, iv = pkIv, data = zeroPad16 secretRaw}

            val enc = XmlBuild.ns {prefix = NONE, uri = nsEnc}
            val pwd = XmlBuild.ns {prefix = SOME "p", uri = nsPwd}
            val hName = hashName hashAlg
            val root =
              #el enc "encryption" [#decl enc, #decl pwd] [
                #node enc "keyData" [
                  XmlBuild.attr ("saltSize", "16"),
                  XmlBuild.attr ("blockSize", "16"),
                  XmlBuild.attr ("keyBits", Int.toString keyBits),
                  XmlBuild.attr ("hashSize", Int.toString hSize),
                  XmlBuild.attr ("cipherAlgorithm", "AES"),
                  XmlBuild.attr ("cipherChaining", "ChainingModeCBC"),
                  XmlBuild.attr ("hashAlgorithm", hName),
                  XmlBuild.attr ("saltValue", Base64.encode kdSalt)
                ] [],
                #node enc "dataIntegrity" [
                  XmlBuild.attr ("encryptedHmacKey", Base64.encode encHmacKey),
                  XmlBuild.attr ("encryptedHmacValue", Base64.encode encHmacVal)
                ] [],
                #node enc "keyEncryptors" [] [
                  #node enc "keyEncryptor" [XmlBuild.attr ("uri", nsPwd)] [
                    #node pwd "encryptedKey" [
                      XmlBuild.attr ("spinCount", Int.toString spinCount),
                      XmlBuild.attr ("saltSize", "16"),
                      XmlBuild.attr ("blockSize", "16"),
                      XmlBuild.attr ("keyBits", Int.toString keyBits),
                      XmlBuild.attr ("hashSize", Int.toString hSize),
                      XmlBuild.attr ("cipherAlgorithm", "AES"),
                      XmlBuild.attr ("cipherChaining", "ChainingModeCBC"),
                      XmlBuild.attr ("hashAlgorithm", hName),
                      XmlBuild.attr ("saltValue", Base64.encode pkSalt),
                      XmlBuild.attr ("encryptedVerifierHashInput", Base64.encode encVerifInput),
                      XmlBuild.attr ("encryptedVerifierHashValue", Base64.encode encVerifHash),
                      XmlBuild.attr ("encryptedKeyValue", Base64.encode encKeyValue)
                    ] []
                  ]
                ]
              ]
            val xmlDoc : Xml.document = {
              version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
              baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
            }
            val xmlBytes = Byte.stringToBytes (Xml.write {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false} xmlDoc)
            val infoHdr = Word8Vector.fromList [0wx04, 0wx00, 0wx04, 0wx00, 0wx40, 0wx00, 0wx00, 0wx00]
            val encInfoBytes = Word8Vector.concat [infoHdr, xmlBytes]
          in
            OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
              {path = "EncryptionInfo", data = encInfoBytes, clsid = NONE, mtime = NONE},
              {path = "EncryptedPackage", data = encPkgBytes, clsid = NONE, mtime = NONE}
            ]
          end
      | stdScheme =>
          let
            val (keyBits, algId) =
              case stdScheme of
                StandardAes128Sha1 => (128, 0wx0000660E : Word32.word)
              | StandardAes192Sha1 => (192, 0wx0000660F)
              | StandardAes256Sha1 => (256, 0wx00006610)
              | Agile _ => (128, 0wx0000660E)
            val keyBytes = keyBits div 8
            val (salt, s1) = randomBytes (#rngSeed opts, 16)
            val (verifier, _) = randomBytes (s1, 16)
            val rawKey = standardDeriveAesKey (salt, password, keyBytes)
            val aesKey = ArchiveAes.expandKey rawKey
            val encVerif = ArchiveAes.ecbEncryptZeroPad {key = aesKey, data = verifier}
            val encVerifHash = ArchiveAes.ecbEncryptZeroPad {key = aesKey, data = Sha1.digestBytes verifier}
            val encBody = ArchiveAes.ecbEncryptZeroPad {key = aesKey, data = packageBytes}
            val encPkgBytes = Word8Vector.concat [lenHdrVec, encBody]
            val cspName = Encoding.encodeString (Encoding.Utf16LE, "Microsoft Enhanced RSA and AES Cryptographic Provider\000")
            val hdrLen = 32 + Word8Vector.length cspName
            val infoBuf = ByteBuf.new (12 + hdrLen + 72)
            val () = (
              ByteBuf.pushU16LE (infoBuf, 3);     (* vMajor = 3 *)
              ByteBuf.pushU16LE (infoBuf, 2);     (* vMinor = 2 *)
              ByteBuf.pushU32LE (infoBuf, 0wx00000024); (* fCryptoAPI | fAES *)
              ByteBuf.pushU32LE (infoBuf, Word32.fromInt hdrLen);
              ByteBuf.pushU32LE (infoBuf, 0wx00000024); (* Flags *)
              ByteBuf.pushU32LE (infoBuf, 0w0);         (* SizeExtra *)
              ByteBuf.pushU32LE (infoBuf, algId);
              ByteBuf.pushU32LE (infoBuf, 0wx00008004); (* CALG_SHA1 *)
              ByteBuf.pushU32LE (infoBuf, Word32.fromInt keyBits);
              ByteBuf.pushU32LE (infoBuf, 0wx00000018); (* PROV_RSA_AES *)
              ByteBuf.pushU32LE (infoBuf, 0w0);
              ByteBuf.pushU32LE (infoBuf, 0w0);
              ByteBuf.pushBytes (infoBuf, cspName);
              (* EncryptionVerifier *)
              ByteBuf.pushU32LE (infoBuf, 0w16);        (* SaltSize *)
              ByteBuf.pushBytes (infoBuf, salt);
              ByteBuf.pushBytes (infoBuf, encVerif);
              ByteBuf.pushU32LE (infoBuf, 0w20);        (* VerifierHashSize = SHA-1 *)
              ByteBuf.pushBytes (infoBuf, encVerifHash)
            )
          in
            OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
              {path = "EncryptionInfo", data = ByteBuf.toVector infoBuf, clsid = NONE, mtime = NONE},
              {path = "EncryptedPackage", data = encPkgBytes, clsid = NONE, mtime = NONE}
            ]
          end
    end

  fun encryptFile opts {packageBytes, password, outPath} =
    let val bv = encryptBytes opts {packageBytes = packageBytes, password = password}
    in ArchiveIo.withAtomicFile outPath (fn sink => ArchiveIo.writeBytes (sink, bv)) end
end
