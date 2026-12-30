(* OASIS ODF Part 2 per-entry encryption across all 3 ODF eras, delegating all
   cryptographic primitives to lib/crypto (Aes, Kdf, LegacyCipher, CryptoRandom)
   and lib/digest (docs/plans/lib/odf.md, M3; docs/plans/lib/pki.md, M4).

   Implements: ODF_CRYPTO *)
structure OdfCrypto :> ODF_CRYPTO =
struct
  datatype cipher_alg =
      BlowfishCfb
    | Aes128Cbc
    | Aes192Cbc
    | Aes256Cbc
    | Aes256Gcm

  datatype kdf_alg =
      Pbkdf2Sha1 of {iterations : int}
    | Pbkdf2Sha256 of {iterations : int}
    | Argon2id of {iterations : int, memoryKiB : int, lanes : int}

  datatype start_key_alg = StartSha1 | StartSha256 | StartNone
  datatype checksum_alg = ChecksumSha1_1K | ChecksumSha256_1K | ChecksumNone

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

  type decrypt_limits = {
    maxPbkdf2Iterations : int,
    maxArgon2MemoryKiB : int,
    maxArgon2Iterations : int,
    maxUncompressedBytes : IntInf.int option
  }

  val defaultDecryptLimits : decrypt_limits = {
    maxPbkdf2Iterations = 2000000,
    maxArgon2MemoryKiB = 262144,
    maxArgon2Iterations = 16,
    maxUncompressedBytes = SOME (IntInf.fromInt (256 * 1024 * 1024))
  }

  type encrypt_profile = {
    cipher : cipher_alg,
    kdf : kdf_alg,
    rngSeed : Word64.word option
  }

  val odf13DefaultProfile : encrypt_profile = {
    cipher = Aes256Cbc,
    kdf = Pbkdf2Sha256 {iterations = 100000},
    rngSeed = NONE
  }

  val odf14AeadProfile : encrypt_profile = {
    cipher = Aes256Gcm,
    kdf = Argon2id {iterations = 3, memoryKiB = 65536, lanes = 4},
    rngSeed = NONE
  }

  datatype error_kind =
      UnsupportedAlgorithm
    | CorruptEncryptionData
    | LimitExceeded
    | WrongPassword
    | IntegrityCheckFailed

  exception CryptoError of {kind : error_kind, message : string}

  fun fail (k, msg) = raise CryptoError {kind = k, message = msg}

  (* Delegate Argon2id directly to lib/crypto Kdf *)
  fun argon2idFull {password, salt, secret, associatedData, iterations, memoryKiB, lanes, dkLen} =
    Kdf.argon2 Kdf.defaultLimits {
      variant = Kdf.Argon2id, password = password, salt = salt,
      secret = secret, associatedData = associatedData,
      iterations = iterations, memoryKiB = memoryKiB, lanes = lanes, dkLen = dkLen
    }
    handle CryptoError.CryptoError {code = "KDF-LIMIT", message} => fail (LimitExceeded, message)
         | CryptoError.CryptoError {message, ...} => fail (CorruptEncryptionData, message)

  fun deriveArgon2id {password, salt, iterations, memoryKiB, lanes, dkLen} =
    Kdf.argon2id Kdf.defaultLimits {
      password = password, salt = salt, iterations = iterations,
      memoryKiB = memoryKiB, lanes = lanes, dkLen = dkLen
    }
    handle CryptoError.CryptoError {code = "KDF-LIMIT", message} => fail (LimitExceeded, message)
         | CryptoError.CryptoError {message, ...} => fail (CorruptEncryptionData, message)

  (* ---- XML <manifest:encryption-data> Codec ---- *)

  val uriBlowfish     = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#blowfish"
  val uriAes128Cbc    = "http://www.w3.org/2001/04/xmlenc#aes128-cbc"
  val uriAes192Cbc    = "http://www.w3.org/2001/04/xmlenc#aes192-cbc"
  val uriAes256Cbc    = "http://www.w3.org/2001/04/xmlenc#aes256-cbc"
  val uriAes256Gcm    = "http://www.w3.org/2009/xmlenc11#aes256-gcm"
  val uriAes256GcmOdf = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#aes256-gcm"
  val uriPbkdf2       = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#PBKDF2"
  val uriArgon2Lo     = "urn:org:documentfoundation:names:experimental:office:xmlns:loext:1.0#argon2id"
  val uriArgon2Odf    = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#argon2id"
  val uriStartSha1    = "http://www.w3.org/2000/09/xmldsig#sha1"
  val uriStartSha256  = "http://www.w3.org/2000/09/xmldsig#sha256"
  val uriSha1_1k      = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha1-1k"
  val uriSha256_1k    = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k"

  val maxSaltBytes = 1024
  val maxArgon2LanesCap = #maxArgon2Lanes Kdf.defaultLimits

  fun stripWs s = String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode s))

  fun mAttr (el : Xml.element, loc : string) : string option =
    Xml.attrValQ (el, {uri = SOME OdfNs.nsManifest, localName = loc})

  fun loOrMAttr (el : Xml.element, loc : string) : string option =
    case Xml.attrValQ (el, {uri = SOME OdfNs.nsLoext, localName = loc}) of
      SOME v => SOME v
    | NONE => mAttr (el, loc)

  fun parsePosIntAttr (attrName : string, raw : string) : int =
    let
      val t = Ascii.trim raw
      val n = String.size t
    in
      if n = 0 orelse not (CharVector.all Char.isDigit t) then
        fail (CorruptEncryptionData, "invalid positive integer for " ^ attrName ^ ": '" ^ raw ^ "'")
      else
        let
          fun skipZeros i =
            if i < n andalso String.sub (t, i) = #"0" then skipZeros (i + 1) else i
          val start = skipZeros 0
        in
          if start = n then
            fail (CorruptEncryptionData, attrName ^ " must be >= 1")
          else
            let val digits = String.extract (t, start, NONE)
            in
              if String.size digits > 20 then
                fail (LimitExceeded, attrName ^ " exceeds integer limit")
              else
                case IntInf.fromString digits of
                  NONE => fail (CorruptEncryptionData, "invalid integer for " ^ attrName)
                | SOME v =>
                    let
                      val () =
                        case Int.maxInt of
                          SOME m =>
                            if IntInf.> (v, IntInf.fromInt m) then
                              fail (LimitExceeded, attrName ^ " exceeds integer limit")
                            else ()
                        | NONE => ()
                      val iv =
                        IntInf.toInt v
                        handle Overflow => fail (LimitExceeded, attrName ^ " exceeds integer limit")
                    in
                      if iv <= 0 then fail (CorruptEncryptionData, attrName ^ " must be >= 1")
                      else iv
                    end
            end
        end
    end

  fun isValidKeySize (cipher : cipher_alg, ks : int) : bool =
    case cipher of
      Aes128Cbc => ks = 16
    | Aes192Cbc => ks = 24
    | Aes256Cbc => ks = 32
    | Aes256Gcm => ks = 32
    | BlowfishCfb => ks >= 4 andalso ks <= 56

  fun expectedIvLen (cipher : cipher_alg) : int =
    case cipher of
      BlowfishCfb => 8
    | Aes128Cbc => 16
    | Aes192Cbc => 16
    | Aes256Cbc => 16
    | Aes256Gcm => 12

  fun expectedChecksumLen (alg : checksum_alg) : int option =
    case alg of
      ChecksumSha1_1K => SOME 20
    | ChecksumSha256_1K => SOME 32
    | ChecksumNone => NONE

  fun validateChecksumMeta (cipher : cipher_alg, checksum : checksum_alg, checksumBytes : Word8Vector.vector option) : unit =
    case (checksum, checksumBytes) of
      (ChecksumNone, SOME _) =>
        fail (CorruptEncryptionData, "manifest:checksum present without checksum-type")
    | (ChecksumNone, NONE) =>
        (case cipher of
           Aes256Gcm => ()
         | _ => fail (CorruptEncryptionData, "missing required checksum for non-AEAD ODF cipher"))
    | (_, NONE) =>
        fail (CorruptEncryptionData, "checksum-type specified without manifest:checksum")
    | (alg, SOME bs) =>
        (case expectedChecksumLen alg of
           SOME expLen =>
             if Word8Vector.length bs = expLen then ()
             else fail (CorruptEncryptionData, "ODF checksum byte length mismatch")
         | NONE => ())

  fun validateSalt (kdf : kdf_alg, salt : Word8Vector.vector) : unit =
    let
      val sl = Word8Vector.length salt
      val minLen = case kdf of Argon2id _ => 8 | _ => 1
    in
      if sl < minLen orelse sl > maxSaltBytes then
        fail (CorruptEncryptionData, "invalid ODF KDF salt length")
      else ()
    end

  fun parseEncryptionData {elem : Xml.element, uncompressedSize : IntInf.int} : entry_encryption =
    let
      val () =
        if IntInf.< (uncompressedSize, IntInf.fromInt 0) then
          fail (CorruptEncryptionData, "negative uncompressedSize in encryption-data")
        else ()

      val csumTypeStr = Option.getOpt (mAttr (elem, "checksum-type"), "")
      val checksum =
        if csumTypeStr = "" then ChecksumNone
        else if csumTypeStr = uriSha256_1k orelse csumTypeStr = "SHA256/1K" then ChecksumSha256_1K
        else if csumTypeStr = uriSha1_1k orelse csumTypeStr = "SHA1/1K" then ChecksumSha1_1K
        else fail (UnsupportedAlgorithm, "unsupported ODF checksum-type '" ^ csumTypeStr ^ "'")
      val checksumBytes =
        case mAttr (elem, "checksum") of
          NONE => NONE
        | SOME b64 =>
            (case Base64.decode (stripWs b64) of
               SOME bs => SOME bs
             | NONE => fail (CorruptEncryptionData, "invalid base64 in manifest:checksum"))

      val algEl =
        case Xml.findChildren (elem, {uri = SOME OdfNs.nsManifest, localName = "algorithm"}) of
          [e] => e
        | [] => fail (CorruptEncryptionData, "missing <manifest:algorithm>")
        | _ => fail (CorruptEncryptionData, "duplicate <manifest:algorithm>")
      val algName = Option.getOpt (mAttr (algEl, "algorithm-name"), "")
      val (cipher, defaultKeySize) =
        if algName = uriAes256Cbc then (Aes256Cbc, 32)
        else if algName = uriAes192Cbc then (Aes192Cbc, 24)
        else if algName = uriAes128Cbc then (Aes128Cbc, 16)
        else if algName = uriAes256Gcm orelse algName = uriAes256GcmOdf then (Aes256Gcm, 32)
        else if algName = uriBlowfish orelse algName = "Blowfish CFB" then (BlowfishCfb, 16)
        else fail (UnsupportedAlgorithm, "unsupported ODF cipher '" ^ algName ^ "'")
      val iv =
        case mAttr (algEl, "initialisation-vector") of
          NONE => fail (CorruptEncryptionData, "missing initialisation-vector")
        | SOME b64 =>
            (case Base64.decode (stripWs b64) of
               SOME v =>
                 if Word8Vector.length v = expectedIvLen cipher then v
                 else fail (CorruptEncryptionData, "invalid initialisation-vector length for ODF cipher")
             | NONE => fail (CorruptEncryptionData, "invalid base64 in initialisation-vector"))

      val () = validateChecksumMeta (cipher, checksum, checksumBytes)

      val kdEl =
        case Xml.findChildren (elem, {uri = SOME OdfNs.nsManifest, localName = "key-derivation"}) of
          [e] => e
        | [] => fail (CorruptEncryptionData, "missing <manifest:key-derivation>")
        | _ => fail (CorruptEncryptionData, "duplicate <manifest:key-derivation>")
      val kdName = Option.getOpt (mAttr (kdEl, "key-derivation-name"), "")
      val salt =
        case mAttr (kdEl, "salt") of
          NONE => fail (CorruptEncryptionData, "missing KDF salt")
        | SOME b64 =>
            (case Base64.decode (stripWs b64) of
               SOME v => v
             | NONE => fail (CorruptEncryptionData, "invalid base64 in KDF salt"))
      val keySize =
        case mAttr (kdEl, "key-size") of
          NONE => defaultKeySize
        | SOME ksStr =>
            let val ks = parsePosIntAttr ("manifest:key-size", ksStr)
            in
              if isValidKeySize (cipher, ks) then ks
              else fail (CorruptEncryptionData, "manifest:key-size does not match cipher algorithm")
            end

      val startKey =
        case Xml.findChildren (elem, {uri = SOME OdfNs.nsManifest, localName = "start-key-generation"}) of
          [] => StartSha1
        | [skEl] =>
            let
              val skName = Option.getOpt (mAttr (skEl, "start-key-generation-name"), "")
              val (sk, expSkSize) =
                if skName = uriStartSha256 orelse skName = "SHA256" orelse skName = "SHA-256" then
                  (StartSha256, 32)
                else if skName = uriStartSha1 orelse skName = "SHA1" orelse skName = "SHA-1" then
                  (StartSha1, 20)
                else if skName = "" then
                  fail (CorruptEncryptionData, "missing start-key-generation-name attribute")
                else fail (UnsupportedAlgorithm, "unsupported start-key-generation '" ^ skName ^ "'")
              val () =
                case mAttr (skEl, "key-size") of
                  NONE => ()
                | SOME ksStr =>
                    if parsePosIntAttr ("start-key-generation key-size", ksStr) = expSkSize then ()
                    else fail (CorruptEncryptionData, "start-key-generation key-size mismatch")
            in sk end
        | _ => fail (CorruptEncryptionData, "duplicate <manifest:start-key-generation>")

      val kdf =
        if kdName = uriPbkdf2 orelse kdName = "PBKDF2" then
          let
            val iters =
              case mAttr (kdEl, "iteration-count") of
                NONE => fail (CorruptEncryptionData, "missing PBKDF2 iteration-count")
              | SOME s => parsePosIntAttr ("manifest:iteration-count", s)
            val pbkdfDigest = Option.getOpt (mAttr (kdEl, "key-derivation-digest"), "")
          in
            if pbkdfDigest = uriStartSha256 orelse pbkdfDigest = "SHA256" orelse pbkdfDigest = "SHA-256" then
              Pbkdf2Sha256 {iterations = iters}
            else if pbkdfDigest = "" orelse pbkdfDigest = uriStartSha1 orelse pbkdfDigest = "SHA1" orelse pbkdfDigest = "SHA-1" then
              Pbkdf2Sha1 {iterations = iters}
            else fail (UnsupportedAlgorithm, "unsupported PBKDF2 key-derivation-digest '" ^ pbkdfDigest ^ "'")
          end
        else if kdName = uriArgon2Lo orelse kdName = uriArgon2Odf orelse kdName = "argon2id" then
          let
            val t =
              case loOrMAttr (kdEl, "argon2-t") of
                NONE => fail (CorruptEncryptionData, "missing Argon2id argon2-t parameter")
              | SOME s => parsePosIntAttr ("argon2-t", s)
            val m =
              case loOrMAttr (kdEl, "argon2-m") of
                NONE => fail (CorruptEncryptionData, "missing Argon2id argon2-m parameter")
              | SOME s => parsePosIntAttr ("argon2-m", s)
            val p =
              case loOrMAttr (kdEl, "argon2-p") of
                NONE => fail (CorruptEncryptionData, "missing Argon2id argon2-p parameter")
              | SOME s => parsePosIntAttr ("argon2-p", s)
          in Argon2id {iterations = t, memoryKiB = m, lanes = p} end
        else fail (UnsupportedAlgorithm, "unsupported ODF key-derivation '" ^ kdName ^ "'")

      val () = validateSalt (kdf, salt)
    in
      {cipher = cipher, kdf = kdf, startKey = startKey, checksum = checksum,
       checksumBytes = checksumBytes, salt = salt, iv = iv,
       keySize = keySize, uncompressedSize = uncompressedSize}
    end

  fun writeEncryptionData (m : entry_encryption) : Xml.element =
    let
      val mf = XmlBuild.ns {prefix = SOME "manifest", uri = OdfNs.nsManifest}
      val lo = XmlBuild.ns {prefix = SOME "loext", uri = OdfNs.nsLoext}
      val csumAttrs =
        case (#checksum m, #checksumBytes m) of
          (ChecksumSha256_1K, SOME b) => [#attr mf ("checksum-type", uriSha256_1k), #attr mf ("checksum", Base64.encode b)]
        | (ChecksumSha1_1K, SOME b) => [#attr mf ("checksum-type", uriSha1_1k), #attr mf ("checksum", Base64.encode b)]
        | _ => []
      val algName =
        case #cipher m of
          BlowfishCfb => uriBlowfish
        | Aes128Cbc => uriAes128Cbc
        | Aes192Cbc => uriAes192Cbc
        | Aes256Cbc => uriAes256Cbc
        | Aes256Gcm => uriAes256Gcm
      val algNode =
        #node mf "algorithm" [
          #attr mf ("algorithm-name", algName),
          #attr mf ("initialisation-vector", Base64.encode (#iv m))
        ] []
      val kdNode =
        case #kdf m of
          Pbkdf2Sha1 {iterations} =>
            #node mf "key-derivation" [
              #attr mf ("key-derivation-name", "PBKDF2"),
              #attr mf ("key-size", Int.toString (#keySize m)),
              #attr mf ("iteration-count", Int.toString iterations),
              #attr mf ("salt", Base64.encode (#salt m))
            ] []
        | Pbkdf2Sha256 {iterations} =>
            #node mf "key-derivation" [
              #attr mf ("key-derivation-name", "PBKDF2"),
              #attr mf ("key-derivation-digest", uriStartSha256),
              #attr mf ("key-size", Int.toString (#keySize m)),
              #attr mf ("iteration-count", Int.toString iterations),
              #attr mf ("salt", Base64.encode (#salt m))
            ] []
        | Argon2id {iterations, memoryKiB, lanes} =>
            #node mf "key-derivation" [
              #decl lo,
              #attr mf ("key-derivation-name", uriArgon2Lo),
              #attr mf ("key-size", Int.toString (#keySize m)),
              #attr lo ("argon2-t", Int.toString iterations),
              #attr lo ("argon2-m", Int.toString memoryKiB),
              #attr lo ("argon2-p", Int.toString lanes),
              #attr mf ("salt", Base64.encode (#salt m))
            ] []
      val skNodes =
        case #startKey m of
          StartSha256 => [#node mf "start-key-generation" [#attr mf ("start-key-generation-name", uriStartSha256), #attr mf ("key-size", "32")] []]
        | StartSha1 => [#node mf "start-key-generation" [#attr mf ("start-key-generation-name", uriStartSha1), #attr mf ("key-size", "20")] []]
        | StartNone => []
    in
      #el mf "encryption-data" csumAttrs (algNode :: skNodes @ [kdNode])
    end

  (* ---- High-Level ODF Entry Encryption & Decryption ---- *)

  fun deriveStartKey (sk : start_key_alg, password : string) : Word8Vector.vector =
    let val pwBytes = Byte.stringToBytes password
    in
      case sk of
        StartSha256 => Sha256.digest pwBytes
      | StartSha1 => Sha1.digest pwBytes
      | StartNone => pwBytes
    end

  fun checkKdfParams (lim : decrypt_limits option, kdf : kdf_alg) : unit =
    case kdf of
      Pbkdf2Sha1 {iterations} =>
        ((case lim of
            SOME l => if iterations > #maxPbkdf2Iterations l then fail (LimitExceeded, "PBKDF2 iteration count exceeds limit") else ()
          | NONE => ());
         if iterations < 1 then fail (CorruptEncryptionData, "PBKDF2 iteration count must be >= 1") else ())
    | Pbkdf2Sha256 {iterations} =>
        ((case lim of
            SOME l => if iterations > #maxPbkdf2Iterations l then fail (LimitExceeded, "PBKDF2 iteration count exceeds limit") else ()
          | NONE => ());
         if iterations < 1 then fail (CorruptEncryptionData, "PBKDF2 iteration count must be >= 1") else ())
    | Argon2id {iterations, memoryKiB, lanes} =>
        ((case lim of
            SOME l =>
              if memoryKiB > #maxArgon2MemoryKiB l then fail (LimitExceeded, "Argon2id memory exceeds maxArgon2MemoryKiB")
              else if iterations > #maxArgon2Iterations l then fail (LimitExceeded, "Argon2id iterations exceed maxArgon2Iterations")
              else if lanes > maxArgon2LanesCap then fail (LimitExceeded, "Argon2id lanes exceed limit")
              else ()
          | NONE => ());
         if iterations < 1 orelse memoryKiB < 1 orelse lanes < 1
            orelse IntInf.< (IntInf.fromInt memoryKiB, IntInf.* (IntInf.fromInt 8, IntInf.fromInt lanes)) then
           fail (CorruptEncryptionData, "invalid Argon2id parameters")
         else ())

  fun deriveCipherKey (lim : decrypt_limits option, kdf : kdf_alg, startKeyBytes : Word8Vector.vector,
                       salt : Word8Vector.vector, keySize : int) : Word8Vector.vector =
    let
      val () = checkKdfParams (lim, kdf)
      val () = validateSalt (kdf, salt)
    in
      case kdf of
        Pbkdf2Sha1 {iterations} =>
          (Pbkdf2Sha1.derive {password = startKeyBytes, salt = salt, iterations = iterations, dkLen = keySize}
           handle Domain => fail (CorruptEncryptionData, "invalid PBKDF2-SHA1 parameters")
                | Size => fail (CorruptEncryptionData, "invalid PBKDF2-SHA1 key size"))
      | Pbkdf2Sha256 {iterations} =>
          (Pbkdf2Sha256.derive {password = startKeyBytes, salt = salt, iterations = iterations, dkLen = keySize}
           handle Domain => fail (CorruptEncryptionData, "invalid PBKDF2-SHA256 parameters")
                | Size => fail (CorruptEncryptionData, "invalid PBKDF2-SHA256 key size"))
      | Argon2id {iterations, memoryKiB, lanes} =>
          let
            val kdfLim : Kdf.kdf_limits =
              case lim of
                NONE => Kdf.defaultLimits
              | SOME l => {
                  maxArgon2MemoryKiB = #maxArgon2MemoryKiB l,
                  maxArgon2Iterations = #maxArgon2Iterations l,
                  maxArgon2Lanes = maxArgon2LanesCap,
                  maxScryptN = #maxScryptN Kdf.defaultLimits,
                  maxScryptR = #maxScryptR Kdf.defaultLimits,
                  maxScryptP = #maxScryptP Kdf.defaultLimits
                }
          in
            Kdf.argon2id kdfLim {
              password = startKeyBytes, salt = salt, iterations = iterations,
              memoryKiB = memoryKiB, lanes = lanes, dkLen = keySize
            }
            handle CryptoError.CryptoError {code = "KDF-LIMIT", message} => fail (LimitExceeded, message)
                 | CryptoError.CryptoError {message, ...} => fail (CorruptEncryptionData, message)
          end
    end

  fun computeChecksum (alg : checksum_alg, compBytes : Word8Vector.vector) : Word8Vector.vector option =
    let
      val prefixLen = Int.min (1024, Word8Vector.length compBytes)
      val prefix = Word8VectorSlice.vector (Word8VectorSlice.slice (compBytes, 0, SOME prefixLen))
    in
      case alg of
        ChecksumSha256_1K => SOME (Sha256.digest prefix)
      | ChecksumSha1_1K => SOME (Sha1.digest prefix)
      | ChecksumNone => NONE
    end

  fun word64ToBytesBE (w : Word64.word) : Word8Vector.vector =
    Word8Vector.tabulate (8, fn i =>
      Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((7 - i) * 8)), 0wxFF))))

  fun seededBytes (seedOpt : Word64.word option, tag : Word64.word, n : int) : Word8Vector.vector =
    case seedOpt of
      NONE => CryptoRandom.osBytes n
    | SOME s =>
        let
          val base = Word8Vector.concat [word64ToBytesBE s, word64ToBytesBE tag]
          fun loop (ctr : Word64.word, rem : int, acc : Word8Vector.vector list) =
            if rem <= 0 then Word8Vector.concat (List.rev acc)
            else
              let
                val digest = Sha256.digest (Word8Vector.concat [base, word64ToBytesBE ctr])
                val take = Int.min (rem, Word8Vector.length digest)
                val piece =
                  if take = Word8Vector.length digest then digest
                  else Word8VectorSlice.vector (Word8VectorSlice.slice (digest, 0, SOME take))
              in
                loop (Word64.+ (ctr, 0w1), rem - take, piece :: acc)
              end
        in
          loop (0w0, n, [])
        end

  fun encryptEntry (prof : encrypt_profile) {password : string, plaintext : Word8Vector.vector}
      : {ciphertext : Word8Vector.vector, meta : entry_encryption} =
    let
      val compBytes = Deflate.compress Deflate.Default plaintext
      val (keySize, ivLen, startKey, checksum) =
        case #cipher prof of
          BlowfishCfb => (16, 8, StartSha1, ChecksumSha1_1K)
        | Aes128Cbc => (16, 16, StartSha256, ChecksumSha256_1K)
        | Aes192Cbc => (24, 16, StartSha256, ChecksumSha256_1K)
        | Aes256Cbc => (32, 16, StartSha256, ChecksumSha256_1K)
        | Aes256Gcm => (32, 12, StartSha256, ChecksumNone)
      val salt = seededBytes (#rngSeed prof, 0w1, 16)
      val iv = seededBytes (#rngSeed prof, 0w2, ivLen)
      val padBytes = seededBytes (#rngSeed prof, 0w3, 16)
      val skBytes = deriveStartKey (startKey, password)
      val cKey = deriveCipherKey (NONE, #kdf prof, skBytes, salt, keySize)
      val csumBytes = computeChecksum (checksum, compBytes)
      val ct =
        case #cipher prof of
          BlowfishCfb => LegacyCipher.blowfishCfb64Encrypt {key = cKey, iv8 = iv, data = compBytes}
        | Aes128Cbc => Aes.cbcEncryptW3cPad {key = Aes.expandKey cKey, iv = iv, padBytes = padBytes, data = compBytes}
        | Aes192Cbc => Aes.cbcEncryptW3cPad {key = Aes.expandKey cKey, iv = iv, padBytes = padBytes, data = compBytes}
        | Aes256Cbc => Aes.cbcEncryptW3cPad {key = Aes.expandKey cKey, iv = iv, padBytes = padBytes, data = compBytes}
        | Aes256Gcm =>
            let
              val {ciphertext, tag} = Aes.gcmEncrypt {
                key = Aes.expandKey cKey, iv = iv,
                aad = Word8Vector.fromList [], plaintext = compBytes
              }
            in Word8Vector.concat [ciphertext, tag] end
    in
      {
        ciphertext = ct,
        meta = {
          cipher = #cipher prof, kdf = #kdf prof, startKey = startKey,
          checksum = checksum, checksumBytes = csumBytes,
          salt = salt, iv = iv, keySize = keySize,
          uncompressedSize = IntInf.fromInt (Word8Vector.length plaintext)
        }
      }
    end

  fun decryptEntry (lim : decrypt_limits) {password : string, ciphertext : Word8Vector.vector, meta : entry_encryption}
      : Word8Vector.vector =
    let
      val () =
        if IntInf.< (#uncompressedSize meta, IntInf.fromInt 0) then
          fail (CorruptEncryptionData, "negative uncompressedSize in encryption metadata")
        else ()
      val () =
        case #maxUncompressedBytes lim of
          SOME cap =>
            if IntInf.< (cap, IntInf.fromInt 0) orelse IntInf.> (#uncompressedSize meta, cap) then
              fail (LimitExceeded, "encrypted entry uncompressed size exceeds limit")
            else ()
        | NONE => ()
      (* Enforce KDF DoS limits first so adversarial KDF metadata fails fast with LimitExceeded. *)
      val () = checkKdfParams (SOME lim, #kdf meta)
      val () = validateSalt (#kdf meta, #salt meta)
      val () =
        if isValidKeySize (#cipher meta, #keySize meta) then ()
        else fail (CorruptEncryptionData, "keySize does not match ODF cipher algorithm")
      val () =
        if Word8Vector.length (#iv meta) = expectedIvLen (#cipher meta) then ()
        else fail (CorruptEncryptionData, "initialisation-vector length does not match ODF cipher algorithm")
      val ctLen = Word8Vector.length ciphertext
      val () =
        case #cipher meta of
          BlowfishCfb => ()
        | Aes256Gcm =>
            if ctLen < 16 then
              fail (CorruptEncryptionData, "AES-256-GCM ciphertext shorter than 16-byte tag")
            else ()
        | _ =>
            if ctLen = 0 orelse ctLen mod 16 <> 0 then
              fail (CorruptEncryptionData, "AES-CBC ciphertext must be non-empty and 16-byte aligned")
            else ()
      val () = validateChecksumMeta (#cipher meta, #checksum meta, #checksumBytes meta)

      val skBytes = deriveStartKey (#startKey meta, password)
      val cKey = deriveCipherKey (SOME lim, #kdf meta, skBytes, #salt meta, #keySize meta)
      val compBytes =
        case #cipher meta of
          BlowfishCfb =>
            (LegacyCipher.blowfishCfb64Decrypt {key = cKey, iv8 = #iv meta, data = ciphertext}
             handle CryptoError.CryptoError {message, ...} => fail (CorruptEncryptionData, message))
        | Aes128Cbc =>
            (Aes.cbcDecryptW3cPad {key = Aes.expandKey cKey, iv = #iv meta, data = ciphertext}
             handle CryptoError.CryptoError _ => fail (WrongPassword, "AES-128-CBC decryption/padding failed"))
        | Aes192Cbc =>
            (Aes.cbcDecryptW3cPad {key = Aes.expandKey cKey, iv = #iv meta, data = ciphertext}
             handle CryptoError.CryptoError _ => fail (WrongPassword, "AES-192-CBC decryption/padding failed"))
        | Aes256Cbc =>
            (Aes.cbcDecryptW3cPad {key = Aes.expandKey cKey, iv = #iv meta, data = ciphertext}
             handle CryptoError.CryptoError _ => fail (WrongPassword, "AES-256-CBC decryption/padding failed"))
        | Aes256Gcm =>
            let
              val ct = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, 0, SOME (ctLen - 16)))
              val tag = Word8VectorSlice.vector (Word8VectorSlice.slice (ciphertext, ctLen - 16, SOME 16))
            in
              Aes.gcmDecrypt {
                key = Aes.expandKey cKey, iv = #iv meta,
                aad = Word8Vector.fromList [], ciphertext = ct, tag = tag
              }
              handle CryptoError.CryptoError _ => fail (IntegrityCheckFailed, "AES-256-GCM authentication tag mismatch")
            end
      val () =
        case (#checksum meta, #checksumBytes meta) of
          (ChecksumNone, NONE) => ()
        | (alg, SOME expCsum) =>
            (case computeChecksum (alg, compBytes) of
               SOME actCsum =>
                 if ConstantTime.equalBytes (actCsum, expCsum) then ()
                 else
                   (case #cipher meta of
                      Aes256Gcm => fail (IntegrityCheckFailed, "ODF entry checksum mismatch")
                    | _ => fail (WrongPassword, "ODF entry checksum mismatch (wrong password or tampered ciphertext)"))
             | NONE => fail (CorruptEncryptionData, "internal checksum algorithm error"))
        | _ => fail (CorruptEncryptionData, "missing ODF entry checksum")
    in
      Deflate.decompressWith (#maxUncompressedBytes lim) compBytes
      handle Deflate.CompressError {code = "OUTPUT-LIMIT", message, ...} =>
          fail (LimitExceeded, "encrypted entry inflated size exceeds maxUncompressedBytes (" ^ message ^ ")")
        | Deflate.CompressError {code = "INVALID-LIMIT", message, ...} =>
          fail (LimitExceeded, "invalid maxUncompressedBytes limit (" ^ message ^ ")")
        | _ =>
          (case #cipher meta of
             Aes256Gcm => fail (CorruptEncryptionData, "failed to inflate authenticated AES-GCM ODF entry")
           | _ => fail (WrongPassword, "failed to inflate decrypted ODF entry (wrong password or corrupt stream)"))
    end
end
