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
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.WrongPassword, ...} => true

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
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.IntegrityCheckFailed, ...} => true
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
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.LimitExceeded, ...} => true
             | _ => false
    in
      check "Bug #2 distinct per-entry salts in encrypted package" (#salt cEnc <> #salt sEnc);
      check "Bug #2 distinct per-entry AES-GCM IVs in encrypted package" (#iv cEnc <> #iv sEnc);
      check "Bug #2 CSPRNG fresh IVs across repeated encryptions" (#iv (#meta r1) <> #iv (#meta r2));
      check "Bug #10 DEFLATE bomb cap enforced despite lied manifest uncompressedSize" bombBlocked
    end

  val tests =
    Test.describe "odf/package-crypto-sig"
      [Test.it "rfc9106-argon2id-kat" testRfc9106Argon2idKat,
       Test.it "all-three-encryption-eras" testAllThreeEncryptionEras,
       Test.it "package-encryption-signing-flat-and-meta" testPackageEncryptionSigningFlatAndMeta,
       Test.it "bug2-aes-gcm-distinct-iv-and-bug10-deflate-cap" testBug2AndBug10Regressions]
end

structure OdfPackageCryptoSigTestsMain = Main (struct val name = "odf/package-crypto-sig" val tests = OdfPackageCryptoSigTests.tests end)
val () = OdfPackageCryptoSigTestsMain.main ()
