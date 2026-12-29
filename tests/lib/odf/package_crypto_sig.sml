(* libraries: test/unit binary calendar xml zip crypto pki compress xmldsig odf/package *)
(* Unit tests for OdfPackage, OdfMeta, OdfCrypto (RFC 9106 Argon2id KAT,
   Blowfish-CFB-64, AES-256-CBC W3C-pad, ODF 1.4 AES-256-GCM + Argon2id),
   and OdfSig (XMLDSig + ETSI XAdES-BES) (docs/plans/lib/odf.md, M2-M3, M11). *)
structure OdfPackageCryptoSigTests =
struct
  fun check msg b = Expect.that (msg, b)
  fun hx s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))

  fun testRfc9106Argon2idKat () =
    let
      (* Official RFC 9106 section 5.3 Argon2id test vector:
         p=4, T=32, m=32 KiB, t=3, P=0x01*32, S=0x02*16, K=0x03*8, X=0x04*12 *)
      val dk = OdfCrypto.argon2idFull {
        password = Word8Vector.tabulate (32, fn _ => 0wx01),
        salt = Word8Vector.tabulate (16, fn _ => 0wx02),
        secret = Word8Vector.tabulate (8, fn _ => 0wx03),
        associatedData = Word8Vector.tabulate (12, fn _ => 0wx04),
        iterations = 3, memoryKiB = 32, lanes = 4, dkLen = 32
      }
      val expected = hx "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659"
    in
      check "RFC 9106 section 5.3 Argon2id KAT matches byte-for-byte" (dk = expected)
    end

  fun testAllThreeEncryptionEras () =
    let
      val pt = Byte.stringToBytes "<office:document-content>Secret OpenDocument payload 12345!</office:document-content>"
      val pw = "correct horse battery staple"

      (* Era 1: Blowfish-CFB-64 + PBKDF2-SHA1 + SHA1/1K *)
      val prof1 : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.BlowfishCfb, kdf = OdfCrypto.Pbkdf2Sha1 {iterations = 64}, rngSeed = SOME 0w11
      }
      val e1 = OdfCrypto.encryptEntry prof1 {password = pw, plaintext = pt}
      val d1 = OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = pw, ciphertext = #ciphertext e1, meta = #meta e1}
      val xml1 = OdfCrypto.writeEncryptionData (#meta e1)
      val m1Rt = OdfCrypto.parseEncryptionData {elem = xml1, uncompressedSize = #uncompressedSize (#meta e1)}
      val d1Rt = OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = pw, ciphertext = #ciphertext e1, meta = m1Rt}

      (* Era 2: AES-256-CBC (W3C pad) + PBKDF2-SHA256 + SHA256/1K *)
      val prof2 : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Cbc, kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 64}, rngSeed = SOME 0w22
      }
      val e2 = OdfCrypto.encryptEntry prof2 {password = pw, plaintext = pt}
      val d2 = OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = pw, ciphertext = #ciphertext e2, meta = #meta e2}
      val badPw2 =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = "wrong", ciphertext = #ciphertext e2, meta = #meta e2}); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.WrongPassword, ...} => true

      (* Era 3: ODF 1.4 AES-256-GCM + Argon2id *)
      val prof3 : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm, kdf = OdfCrypto.Argon2id {iterations = 2, memoryKiB = 64, lanes = 2}, rngSeed = SOME 0w33
      }
      val e3 = OdfCrypto.encryptEntry prof3 {password = pw, plaintext = pt}
      val xml3 = OdfCrypto.writeEncryptionData (#meta e3)
      val m3Rt = OdfCrypto.parseEncryptionData {elem = xml3, uncompressedSize = #uncompressedSize (#meta e3)}
      val d3 = OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = pw, ciphertext = #ciphertext e3, meta = m3Rt}
      val ct3Tampered =
        Word8Vector.tabulate (Word8Vector.length (#ciphertext e3), fn i =>
          if i = 0 then Word8.xorb (Word8Vector.sub (#ciphertext e3, 0), 0w1) else Word8Vector.sub (#ciphertext e3, i))
      val gcmTamperCaught =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = pw, ciphertext = ct3Tampered, meta = m3Rt}); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.IntegrityCheckFailed, ...} => true
    in
      check "Era 1 Blowfish-CFB roundtrip" (d1 = pt andalso d1Rt = pt);
      check "Era 2 AES-256-CBC W3C-pad roundtrip" (d2 = pt);
      check "Era 2 wrong password rejected" badPw2;
      check "Era 3 ODF 1.4 AES-256-GCM + Argon2id roundtrip + XML manifest codec" (d3 = pt);
      check "Era 3 tampered AES-GCM tag rejected" gcmTamperCaught
    end

  fun testPackageEncryptionSigningFlatAndMeta () =
    let
      val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.appendHeading ed {level = 1, text = "Signed & Encrypted ODF", styleName = NONE}
      val () = OdfOdt.appendParagraph ed {text = "Preserved   spaces\tand\nbreaks!", styleName = NONE}
      val meta0 = {
        generator = SOME "Rune ODF/1.0", title = SOME "Roadmap Report", description = SOME "Test doc",
        subject = SOME "ODF 1.3", keywords = ["sml", "odf"], initialCreator = SOME "Rune",
        creator = SOME "Rune", printedBy = NONE, creationDate = NONE, date = NONE, printDate = NONE,
        language = SOME "en-US", editingCycles = SOME 2,
        editingDuration = OdfUnit.parseIsoDuration "PT12M34S", templateHref = NONE, statistics = NONE,
        userDefined = [{name = "Project", value = OdfMeta.UserString "Rune"},
                       {name = "Score", value = OdfMeta.UserFloat 99.5}]
      }
      val () = OdfPackage.setMetadata (OdfOdt.packageEditor ed) meta0
      val scalar = IntInf.fromInt 987654321
      val key = PkiKey.PrivEc {
        curve = Ec.P256, d = scalar,
        pub = Ec.publicFromScalar Ec.P256 scalar
      }
      val certDer = XmlDsig.makeSelfSignedCertDer {subjectCn = "Rune ODF Signer", privateKey = key}
      val () = OdfPackage.signEditor (OdfOdt.packageEditor ed) {
        algorithm = PkiAlg.Ecdsa PkiAlg.Sha256, privateKey = key, certificateDer = certDer,
        signingTime = NONE, includeXades = true
      }
      val signedBytes = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed

      val pkg = OdfPackage.openBytes signedBytes
      val sigRes = OdfPackage.verifySignatures pkg
      val valRep = OdfValidate.validate pkg
      val metaBack = Option.valOf (OdfPackage.metadata pkg)
      val flatDoc = OdfPackage.toFlatXml pkg
      val flatPkg = OdfPackage.fromFlatXml flatDoc
      val () = OdfPackage.close pkg

      (* Encrypted ODF 1.4 package end-to-end *)
      val edEnc = OdfOdt.createEditor {version = OdfNs.V1_4}
      val () = OdfOdt.appendParagraph edEnc {text = "Top Secret ODF 1.4", styleName = NONE}
      val encProf : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm, kdf = OdfCrypto.Argon2id {iterations = 1, memoryKiB = 32, lanes = 1}, rngSeed = SOME 0w99
      }
      val encOpts : OdfPackage.write_options = {
        zipOptions = Zip.defaultWriteOptions,
        xmlWriteConfig = #xmlWriteConfig OdfPackage.defaultWriteOptions,
        stripSignaturesOnEdit = true,
        encrypt = SOME (encProf, "secret14")
      }
      val encBytes = OdfOdt.commitToBytes encOpts edEnc
      val () = OdfOdt.closeEditor edEnc

      val ro = OdfPackage.defaultReadOptions
      val roPw : OdfPackage.read_options = {
        zipLimits = #zipLimits ro, xmlConfig = #xmlConfig ro, forbidDoctype = true,
        password = SOME "secret14", decryptLimits = #decryptLimits ro
      }
      val encPkg = OdfPackage.openBytesWith roPw encBytes
      val encTxt = Odf.extractText encPkg
      val () = OdfPackage.close encPkg

      (* manifest.rdf roundtrip *)
      val rdfDoc = OdfMeta.writeManifestRdf [{path = "meta/custom.rdf", rdfType = "http://example.org/Meta", about = SOME "urn:x"}]
      val rdfParts = OdfMeta.parseManifestRdf rdfDoc
    in
      check "mimetype at byte offset 30" (OdfPackage.mimetypeOffset30Ok (OdfPackage.openBytes signedBytes));
      check "XMLDSig + XAdES-BES verified Valid" (length sigRes = 1 andalso #status (hd sigRes) = XmlDsig.Valid andalso isSome (#xades (hd sigRes)));
      check "OdfValidate valid" (#valid valRep);
      check "meta.xml roundtrip" (#title metaBack = SOME "Roadmap Report" andalso length (#userDefined metaBack) = 2);
      check "Flat XML roundtrip preserves text" (String.isSubstring "Preserved   spaces" (Odf.extractText flatPkg));
      check "ODF 1.4 encrypted package decrypts cleanly" (String.isSubstring "Top Secret ODF 1.4" encTxt);
      check "manifest.rdf roundtrip" (length rdfParts = 1 andalso #path (hd rdfParts) = "meta/custom.rdf")
    end

  fun testBug2AndBug10Regressions () =
    let
      (* Bug #2: AES-GCM multi-entry encryption with fixed rngSeed derives distinct per-entry salts & IVs *)
      val profDet : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm,
        kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 200},
        rngSeed = SOME 0w42
      }
      val ed = OdfPackage.emptyEditor {kind = OdfNs.Text, version = OdfNs.V1_4}
      val () = OdfPackage.setEntryBytes ed {path = "content.xml", mediaType = "text/xml", data = Byte.stringToBytes "<office:document-content/>"}
      val () = OdfPackage.setEntryBytes ed {path = "styles.xml", mediaType = "text/xml", data = Byte.stringToBytes "<office:document-styles/>"}
      val wOpts : OdfPackage.write_options = {
        zipOptions = Zip.defaultWriteOptions,
        xmlWriteConfig = Xml.defaultWriteConfig,
        stripSignaturesOnEdit = true,
        encrypt = SOME (profDet, "pw-secret")
      }
      val pkgBytes = OdfPackage.commitToBytes wOpts ed
      val () = OdfPackage.closeEditor ed

      val ro = OdfPackage.defaultReadOptions
      val roPw : OdfPackage.read_options = {
        zipLimits = #zipLimits ro, xmlConfig = #xmlConfig ro, forbidDoctype = true,
        password = SOME "pw-secret", decryptLimits = #decryptLimits ro
      }
      val pkg = OdfPackage.openBytesWith roPw pkgBytes
      val mfs = OdfPackage.manifestEntries pkg
      val mfOpt = fn p => List.find (fn e => #fullPath e = p) mfs
      val cEnc = Option.valOf (#encryption (Option.valOf (mfOpt "content.xml")))
      val sEnc = Option.valOf (#encryption (Option.valOf (mfOpt "styles.xml")))
      val () = OdfPackage.close pkg

      val profRand : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm,
        kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 200},
        rngSeed = NONE
      }
      val r1 = OdfCrypto.encryptEntry profRand {password = "pw", plaintext = Byte.stringToBytes "hello"}
      val r2 = OdfCrypto.encryptEntry profRand {password = "pw", plaintext = Byte.stringToBytes "hello"}

      (* Bug #10: malicious lied uncompressedSize bypassing pre-check caught by Deflate.decompressWithLimit *)
      val profBomb : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm,
        kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 100},
        rngSeed = SOME 0w99
      }
      val {ciphertext = bombCt, meta = realMeta} =
        OdfCrypto.encryptEntry profBomb {password = "pw", plaintext = Word8Vector.tabulate (4096, fn _ => 0wx41)}
      val liedMeta : OdfCrypto.entry_encryption = {
        cipher = #cipher realMeta, kdf = #kdf realMeta, startKey = #startKey realMeta,
        checksum = #checksum realMeta, checksumBytes = #checksumBytes realMeta,
        salt = #salt realMeta, iv = #iv realMeta, keySize = #keySize realMeta,
        uncompressedSize = IntInf.fromInt 16
      }
      val bombLim : OdfCrypto.decrypt_limits = {
        maxPbkdf2Iterations = 2000000, maxArgon2MemoryKiB = 262144,
        maxArgon2Iterations = 16, maxUncompressedBytes = SOME (IntInf.fromInt 512)
      }
      val bombBlocked =
        (ignore (OdfCrypto.decryptEntry bombLim {password = "pw", ciphertext = bombCt, meta = liedMeta}); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.LimitExceeded, ...} => true
             | _ => false
    in
      check "Bug #2 distinct per-entry salts in encrypted package" (#salt cEnc <> #salt sEnc);
      check "Bug #2 distinct per-entry AES-GCM IVs in encrypted package" (#iv cEnc <> #iv sEnc);
      check "Bug #2 CSPRNG fresh IVs across repeated encryptions" (#iv (#meta r1) <> #iv (#meta r2));
      check "Bug #10 DEFLATE bomb cap enforced despite lied manifest uncompressedSize" bombBlocked
    end

  fun testCryptoHardening () =
    let
      val salt16B64 = Base64.encode (Word8Vector.tabulate (16, fn i => Word8.fromInt (i + 1)))
      val iv16B64 = Base64.encode (Word8Vector.tabulate (16, fn i => Word8.fromInt (i + 17)))
      val iv12B64 = Base64.encode (Word8Vector.tabulate (12, fn i => Word8.fromInt (i + 33)))
      val csum32B64 = Base64.encode (Word8Vector.tabulate (32, fn i => Word8.fromInt (i + 49)))
      fun parseEnc xmlStr =
        OdfCrypto.parseEncryptionData {elem = #root (Xml.parse xmlStr), uncompressedSize = IntInf.fromInt 16}

      (* 1. Huge PBKDF2 iteration-count overflows Int -> LimitExceeded, not Overflow *)
      val hugePbkdfXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " manifest:checksum-type='SHA256/1K' manifest:checksum='" ^ csum32B64 ^ "'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:iteration-count='99999999999999999999999999' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val hugePbkdfLimit =
        (ignore (parseEnc hugePbkdfXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.LimitExceeded, ...} => true
             | _ => false

      (* 2. Huge Argon2id memory -> LimitExceeded, not Overflow *)
      val hugeArgonXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " xmlns:loext='urn:org:documentfoundation:names:experimental:office:xmlns:loext:1.0'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2009/xmlenc11#aes256-gcm' manifest:initialisation-vector='" ^ iv12B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='urn:org:documentfoundation:names:experimental:office:xmlns:loext:1.0#argon2id'" ^
        " loext:argon2-t='3' loext:argon2-m='99999999999999999999999999' loext:argon2-p='4' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val hugeArgonLimit =
        (ignore (parseEnc hugeArgonXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.LimitExceeded, ...} => true
             | _ => false

      (* 3. Zero/non-numeric iteration-count -> CorruptEncryptionData *)
      val zeroIterXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " manifest:checksum-type='SHA256/1K' manifest:checksum='" ^ csum32B64 ^ "'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:iteration-count='0' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val zeroIterRejected =
        (ignore (parseEnc zeroIterXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.CorruptEncryptionData, ...} => true
             | _ => false

      (* 4. Stripped checksum on non-AEAD AES-CBC -> CorruptEncryptionData in parse & decrypt *)
      val noCsumCbcXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:iteration-count='100' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val noCsumParseRejected =
        (ignore (parseEnc noCsumCbcXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.CorruptEncryptionData, ...} => true
             | _ => false
      val profCbc : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Cbc, kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 32}, rngSeed = SOME 0w55
      }
      val encCbc = OdfCrypto.encryptEntry profCbc {password = "pw", plaintext = Byte.stringToBytes "secret"}
      val strippedMeta : OdfCrypto.entry_encryption = {
        cipher = #cipher (#meta encCbc), kdf = #kdf (#meta encCbc), startKey = #startKey (#meta encCbc),
        checksum = OdfCrypto.ChecksumNone, checksumBytes = NONE,
        salt = #salt (#meta encCbc), iv = #iv (#meta encCbc),
        keySize = #keySize (#meta encCbc), uncompressedSize = #uncompressedSize (#meta encCbc)
      }
      val noCsumDecryptRejected =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = "pw", ciphertext = #ciphertext encCbc, meta = strippedMeta}); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.CorruptEncryptionData, ...} => true
             | _ => false

      (* 5. Malformed base64 checksum -> CorruptEncryptionData *)
      val badB64CsumXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " manifest:checksum-type='SHA256/1K' manifest:checksum='!!!not-base64!!!'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:iteration-count='100' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val badB64CsumRejected =
        (ignore (parseEnc badB64CsumXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.CorruptEncryptionData, ...} => true
             | _ => false

      (* 6. Wrong keySize / wrong IV length / unsupported PBKDF2 digest *)
      val badKeySizeXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " manifest:checksum-type='SHA256/1K' manifest:checksum='" ^ csum32B64 ^ "'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:key-size='16' manifest:iteration-count='100' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val badKeySizeRejected =
        (ignore (parseEnc badKeySizeXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.CorruptEncryptionData, ...} => true
             | _ => false

      val badDigestXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " manifest:checksum-type='SHA256/1K' manifest:checksum='" ^ csum32B64 ^ "'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:key-derivation-digest='http://example.org/md5' manifest:iteration-count='100' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val badDigestRejected =
        (ignore (parseEnc badDigestXml); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.UnsupportedAlgorithm, ...} => true
             | _ => false

      (* 7. Truncated CBC ciphertext -> CorruptEncryptionData *)
      val truncCbcRejected =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {
           password = "pw", ciphertext = Word8Vector.tabulate (15, fn _ => 0w0), meta = #meta encCbc
         }); false)
        handle OdfCrypto.CryptoError {kind = OdfCrypto.CorruptEncryptionData, ...} => true
             | _ => false

      (* 8. Omitted <manifest:start-key-generation> defaults to StartSha1 per ODF 1.3 Part 2 s.4.8.11 *)
      val noStartKeyXml =
        "<manifest:encryption-data xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0'" ^
        " manifest:checksum-type='SHA256/1K' manifest:checksum='" ^ csum32B64 ^ "'>" ^
        "<manifest:algorithm manifest:algorithm-name='http://www.w3.org/2001/04/xmlenc#aes256-cbc' manifest:initialisation-vector='" ^ iv16B64 ^ "'/>" ^
        "<manifest:key-derivation manifest:key-derivation-name='PBKDF2' manifest:iteration-count='100' manifest:salt='" ^ salt16B64 ^ "'/>" ^
        "</manifest:encryption-data>"
      val defaultStartKeySha1 = (#startKey (parseEnc noStartKeyXml) = OdfCrypto.StartSha1)
    in
      check "Huge PBKDF2 iteration-count raises LimitExceeded (no Overflow)" hugePbkdfLimit;
      check "Huge Argon2id memory raises LimitExceeded (no Overflow)" hugeArgonLimit;
      check "Zero PBKDF2 iteration-count raises CorruptEncryptionData" zeroIterRejected;
      check "Stripped non-AEAD checksum rejected on parse and decrypt" (noCsumParseRejected andalso noCsumDecryptRejected);
      check "Malformed base64 checksum rejected" badB64CsumRejected;
      check "Mismatched key-size rejected" badKeySizeRejected;
      check "Unsupported PBKDF2 digest rejected" badDigestRejected;
      check "Truncated AES-CBC ciphertext rejected" truncCbcRejected;
      check "Omitted start-key-generation defaults to StartSha1" defaultStartKeySha1
    end

  fun testPackageSecurityAndSigningHardening () =
    let
      val mime = OdfNs.mimeTypeOf OdfNs.Text
      fun makeRawZip (mfXml : string, extraEntries : (string * string) list) : Word8Vector.vector =
        let
          val (zw, done) = ZipStream.writeToBytes Zip.defaultWriteOptions
          val () = ZipStream.addStoredRaw zw {name = "mimetype", data = Byte.stringToBytes mime, dosTime = NONE}
          val () = ZipStream.addEntry zw (Zip.makeEntryHeader "META-INF/manifest.xml", Byte.stringToBytes mfXml)
          val () = List.app (fn (p, body) =>
            ZipStream.addEntry zw (Zip.makeEntryHeader p, Byte.stringToBytes body)) extraEntries
          val () = ZipStream.finishWriter zw
        in done () end

      val okContent = "<office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'><office:body/></office:document-content>"
      val okMf =
        "<manifest:manifest xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0' manifest:version='1.3'>" ^
        "<manifest:file-entry manifest:full-path='/' manifest:media-type='" ^ mime ^ "'/>" ^
        "<manifest:file-entry manifest:full-path='content.xml' manifest:media-type='text/xml'/>" ^
        "</manifest:manifest>"

      (* 1. Path traversal variants in manifest & ZIP entries *)
      fun badPathMf p =
        "<manifest:manifest xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0' manifest:version='1.3'>" ^
        "<manifest:file-entry manifest:full-path='/' manifest:media-type='" ^ mime ^ "'/>" ^
        "<manifest:file-entry manifest:full-path='" ^ p ^ "' manifest:media-type='text/xml'/>" ^
        "</manifest:manifest>"
      fun rejectsMfPath p =
        (let val pkg = OdfPackage.openBytes (makeRawZip (badPathMf p, [("content.xml", okContent)]))
         in OdfPackage.close pkg; false end)
        handle OdfPackage.OdfError {kind = OdfPackage.SecurityLimitExceeded, ...} => true
             | _ => false
      val badPathsBlocked =
        List.all rejectsMfPath [
          "../etc/passwd", "/abs/path.xml", "dir\\evil.xml",
          "%2e%2e/etc/passwd", "a/%2E./b.xml", "a%2f..%2fb.xml",
          "C:evil.xml", "./content.xml", "a//b.xml"
        ]

      (* 2. Unsafe ZIP entry not listed in manifest is also blocked on open *)
      val badZipEntryBlocked =
        (let val pkg = OdfPackage.openBytes (makeRawZip (okMf, [("content.xml", okContent), ("../escape.txt", "x")]))
         in OdfPackage.close pkg; false end)
        handle OdfPackage.OdfError {kind = OdfPackage.SecurityLimitExceeded, ...} => true
             | _ => false

      (* 3. Duplicate and case-colliding manifest entries rejected *)
      val dupMf =
        "<manifest:manifest xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0' manifest:version='1.3'>" ^
        "<manifest:file-entry manifest:full-path='/' manifest:media-type='" ^ mime ^ "'/>" ^
        "<manifest:file-entry manifest:full-path='content.xml' manifest:media-type='text/xml'/>" ^
        "<manifest:file-entry manifest:full-path='content.xml' manifest:media-type='text/xml'/>" ^
        "</manifest:manifest>"
      val dupMfBlocked =
        (let val pkg = OdfPackage.openBytes (makeRawZip (dupMf, [("content.xml", okContent)]))
         in OdfPackage.close pkg; false end)
        handle OdfPackage.OdfError {kind = OdfPackage.CorruptManifest, ...} => true
             | _ => false

      val caseMf =
        "<manifest:manifest xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0' manifest:version='1.3'>" ^
        "<manifest:file-entry manifest:full-path='/' manifest:media-type='" ^ mime ^ "'/>" ^
        "<manifest:file-entry manifest:full-path='content.xml' manifest:media-type='text/xml'/>" ^
        "<manifest:file-entry manifest:full-path='Content.xml' manifest:media-type='text/xml'/>" ^
        "</manifest:manifest>"
      val caseMfBlocked =
        (let val pkg = OdfPackage.openBytes (makeRawZip (caseMf, [("content.xml", okContent)]))
         in OdfPackage.close pkg; false end)
        handle OdfPackage.OdfError {kind = OdfPackage.SecurityLimitExceeded, ...} => true
             | _ => false

      (* 4. <!DOCTYPE> hidden past 5000-byte XML comment rejected; comment mentioning <!DOCTYPE allowed *)
      val padComment = "<!-- " ^ CharVector.tabulate (5000, fn _ => #"a") ^ " -->"
      val lateDoctypeContent = padComment ^ "<!DOCTYPE x [<!ENTITY a 'boom'>]>" ^ okContent
      val lateDoctypePkg = OdfPackage.openBytes (makeRawZip (okMf, [("content.xml", lateDoctypeContent)]))
      val lateDoctypeBlocked =
        ((ignore (OdfPackage.readEntryXml (lateDoctypePkg, "content.xml")); false)
         handle OdfPackage.OdfError {kind = OdfPackage.ForbiddenDoctype _, ...} => true
              | _ => false)
      val () = OdfPackage.close lateDoctypePkg

      val benignCommentContent = "<!-- <!DOCTYPE not-a-doctype> -->" ^ okContent
      val benignPkg = OdfPackage.openBytes (makeRawZip (okMf, [("content.xml", benignCommentContent)]))
      val benignOk =
        (ignore (OdfPackage.readEntryXml (benignPkg, "content.xml")); true)
        handle _ => false
      val () = OdfPackage.close benignPkg

      (* 5. XMLDSig root-spoofing rejected by OdfSig.parseAndVerify *)
      val spoofDoc = Xml.parse "<evil:wrapper xmlns:evil='http://evil/'><ds:Signature xmlns:ds='http://www.w3.org/2000/09/xmldsig#'/></evil:wrapper>"
      val spoofRes = OdfSig.parseAndVerify {sigDoc = spoofDoc, readEntry = fn _ => NONE}
      val spoofRejected =
        case spoofRes of
          [{status = XmlDsig.MalformedSignature _, ...}] => true
        | _ => false

      (* 6. Re-signing an edited package signs untouched content.xml; injected unsigned entry invalidates signature *)
      val ed0 = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.appendParagraph ed0 {text = "Original signed text", styleName = NONE}
      val baseBytes = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed0
      val () = OdfOdt.closeEditor ed0

      val scalar = IntInf.fromInt 246813579
      val key = PkiKey.PrivEc {curve = Ec.P256, d = scalar, pub = Ec.publicFromScalar Ec.P256 scalar}
      val cert = XmlDsig.makeSelfSignedCertDer {subjectCn = "Hardening Signer", privateKey = key}

      val ed1 = OdfPackage.editBytes baseBytes
      val () = OdfPackage.signEditor ed1 {
        algorithm = PkiAlg.Ecdsa PkiAlg.Sha256, privateKey = key, certificateDer = cert,
        signingTime = NONE, includeXades = true
      }
      val signedBytes = OdfPackage.commitToBytes OdfPackage.defaultWriteOptions ed1
      val () = OdfPackage.closeEditor ed1

      val pSigned = OdfPackage.openBytes signedBytes
      val sigOk =
        case OdfPackage.verifySignatures pSigned of
          [{status = XmlDsig.Valid, ...}] => true
        | _ => false
      val () = OdfPackage.close pSigned

      (* Tamper untouched content.xml -> must fail with DigestMismatch *)
      val zTamper = ZipEditor.openBytes signedBytes
      val () = ZipEditor.replaceBytes zTamper ("content.xml", Byte.stringToBytes okContent)
      val tamperedBytes = ZipEditor.commitToBytes Zip.defaultWriteOptions zTamper
      val () = ZipEditor.close zTamper
      val pTamper = OdfPackage.openBytes tamperedBytes
      val tamperCaught =
        case OdfPackage.verifySignatures pTamper of
          [{status = XmlDsig.DigestMismatch _, ...}] => true
        | _ => false
      val () = OdfPackage.close pTamper

      (* Inject unsigned file into signed ZIP -> must fail coverage check with SignatureInvalid *)
      val zInject = ZipEditor.openBytes signedBytes
      val () = ZipEditor.addBytes zInject (Zip.makeEntryHeader "Basic/Evil.xml", Byte.stringToBytes "<evil/>")
      val injectedBytes = ZipEditor.commitToBytes Zip.defaultWriteOptions zInject
      val () = ZipEditor.close zInject
      val pInject = OdfPackage.openBytes injectedBytes
      val injectCaught =
        case OdfPackage.verifySignatures pInject of
          [{status = XmlDsig.SignatureInvalid _, ...}] => true
        | _ => false
      val () = OdfPackage.close pInject

      (* 7. Encrypting via editBytes encrypts untouched content.xml too *)
      val edEnc = OdfPackage.editBytes baseBytes
      val encProf : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm, kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 64}, rngSeed = SOME 0w77
      }
      val encOpts : OdfPackage.write_options = {
        zipOptions = Zip.defaultWriteOptions,
        xmlWriteConfig = #xmlWriteConfig OdfPackage.defaultWriteOptions,
        stripSignaturesOnEdit = true,
        encrypt = SOME (encProf, "pw-edit")
      }
      val encEditedBytes = OdfPackage.commitToBytes encOpts edEnc
      val () = OdfPackage.closeEditor edEnc
      val pNoPw = OdfPackage.openBytes encEditedBytes
      val untouchedNowEncrypted =
        OdfPackage.isEncrypted pNoPw
        andalso ((ignore (OdfPackage.readEntryBytes (pNoPw, "content.xml")); false)
                 handle OdfPackage.OdfError {kind = OdfPackage.PasswordRequired, ...} => true
                      | _ => false)
      val () = OdfPackage.close pNoPw

      (* 8. OdfUnit & OdfMeta parsing edge cases *)
      val unitChecks =
        not (Option.isSome (OdfUnit.parseLength "12abcpt"))
        andalso not (Option.isSome (OdfUnit.parseLength "nanpt"))
        andalso not (Option.isSome (OdfUnit.parseIsoDuration "P1DT"))
        andalso not (Option.isSome (OdfUnit.parseIsoDuration "P1.5D"))
        andalso not (Option.isSome (OdfUnit.parseIsoDuration "PT1.S"))
        andalso not (Option.isSome (OdfUnit.parseIsoDuration "PT5S1H"))
        andalso OdfUnit.formatReal 5.0e~8 <> "0"
      val metaOverflowDoc =
        Xml.parse "<office:meta xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0' xmlns:meta='urn:oasis:names:tc:opendocument:xmlns:meta:1.0'><meta:editing-cycles>99999999999999999999999</meta:editing-cycles><meta:document-statistic meta:word-count='99999999999999999999999'/></office:meta>"
      val metaOv = OdfMeta.parseMeta metaOverflowDoc
      val metaOverflowSafe =
        not (Option.isSome (#editingCycles metaOv))
        andalso (case #statistics metaOv of SOME st => not (Option.isSome (#wordCount st)) | NONE => false)
    in
      check "All manifest path traversal/encoding variants rejected" badPathsBlocked;
      check "Unlisted unsafe ZIP entry path rejected on open" badZipEntryBlocked;
      check "Duplicate manifest full-path rejected" dupMfBlocked;
      check "Case-colliding manifest entries rejected" caseMfBlocked;
      check "<!DOCTYPE> after 5000-byte comment rejected" lateDoctypeBlocked;
      check "Comment mentioning <!DOCTYPE is not falsely rejected" benignOk;
      check "XMLDSig root-element wrapping rejected" spoofRejected;
      check "Re-signed edited package verifies and covers untouched content.xml" (sigOk andalso tamperCaught);
      check "Injected unsigned ZIP entry invalidates ODF document signature" injectCaught;
      check "Encrypting edited package encrypts untouched entries too" untouchedNowEncrypted;
      check "OdfUnit strict parsing and OdfMeta integer overflow protection" (unitChecks andalso metaOverflowSafe)
    end

  val tests =
    Test.describe "odf/package-crypto-sig"
      [Test.it "rfc9106-argon2id-kat" testRfc9106Argon2idKat,
       Test.it "all-three-encryption-eras" testAllThreeEncryptionEras,
       Test.it "package-encryption-signing-flat-and-meta" testPackageEncryptionSigningFlatAndMeta,
       Test.it "bug2-aes-gcm-distinct-iv-and-bug10-deflate-cap" testBug2AndBug10Regressions,
       Test.it "crypto-hardening" testCryptoHardening,
       Test.it "package-security-and-signing-hardening" testPackageSecurityAndSigningHardening]
end

structure OdfPackageCryptoSigTestsMain = Main (struct val name = "odf/package-crypto-sig" val tests = OdfPackageCryptoSigTests.tests end)
val () = OdfPackageCryptoSigTestsMain.main ()
