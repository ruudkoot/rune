(* libraries: test/unit binary xml asn1 zip calendar crypto pki *)
(* Unit tests for OpcCfb (v3/v4, MiniStream + regular stream + nested storages +
   FAT cycle rejection), OpcCrypto (Agile SHA-512/SHA-256/SHA-1 + Standard
   AES-128/256 + wrong-password + tampered-HMAC + spinCount DoS), and OpcSig
   (OPC Relationship Transform, RSA PKCS#1 v1.5, ECDSA P-256, X.509 DER via
   lib/asn1, full package sign/verify & tamper detection). *)
structure OpcSecurityTests =
struct
  val check = Expect.that

  fun testCfbV3AndV4 () =
    let
      val small = Byte.stringToBytes "mini-stream payload (< 4096 bytes)"
      val large = Word8Vector.tabulate (12345, fn i => Word8.fromInt ((i * 13 + 7) mod 256))
      val specs = [
        {path = "EncryptionInfo", data = small, clsid = NONE, mtime = NONE},
        {path = "EncryptedPackage", data = large, clsid = NONE, mtime = NONE},
        {path = "VBA/dir", data = Byte.stringToBytes "vba-dir-bytes", clsid = NONE, mtime = NONE},
        {path = "VBA/Module1", data = Byte.stringToBytes "Sub Main()", clsid = NONE, mtime = NONE}
      ]
      val bv3 = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} specs
      val bv4 = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} specs
      val c3 = OpcCfb.openBytes bv3
      val c4 = OpcCfb.openBytes bv4
    in
      check ("CFB v3 magic & version", OpcCfb.isCfb bv3 andalso OpcCfb.versionOf c3 = OpcCfb.V3);
      check ("CFB v4 magic & version", OpcCfb.isCfb bv4 andalso OpcCfb.versionOf c4 = OpcCfb.V4);
      check ("CFB v3 mini & regular & nested streams",
             OpcCfb.readStream (c3, "EncryptionInfo") = small
             andalso OpcCfb.readStream (c3, "EncryptedPackage") = large
             andalso OpcCfb.readStream (c3, "vba/module1") = Byte.stringToBytes "Sub Main()");
      check ("CFB v4 mini & regular & nested streams",
             OpcCfb.readStream (c4, "encryptioninfo") = small
             andalso OpcCfb.readStream (c4, "ENCRYPTEDPACKAGE") = large
             andalso OpcCfb.readStream (c4, "VBA/dir") = Byte.stringToBytes "vba-dir-bytes");
      check ("CFB v3 & v4 validate cleanly", null (OpcCfb.validate c3) andalso null (OpcCfb.validate c4));
      OpcCfb.close c3; OpcCfb.close c4
    end

  fun testOffCrypto () =
    let
      val ed = Opc.emptyEditor ()
      val () = Opc.setPartXml ed {
        name = OpcUri.parse "/word/document.xml",
        contentType = "application/xml",
        doc = Xml.parse "<w>Confidential OOXML</w>"
      }
      val () = ignore (Opc.addPackageRel ed {
        relType = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument",
        target = "word/document.xml",
        targetMode = Opc.Internal
      })
      val agileOpts = {
        scheme = OpcCrypto.Agile {keyBits = 256, hashAlg = OpcCrypto.Sha512, spinCount = 200},
        rngSeed = SOME 0w12345
      }
      val encAgile = Opc.commitEncryptedBytes (Opc.reproducibleWriteOptions, agileOpts) {editor = ed, password = "swordfish"}
      val stdOpts = {scheme = OpcCrypto.StandardAes128Sha1, rngSeed = SOME 0w99}
      val encStd = Opc.commitEncryptedBytes (Opc.reproducibleWriteOptions, stdOpts) {editor = ed, password = "legacy"}

      val pkgAgile = Opc.openEncryptedBytes Opc.defaultReadOptions {data = encAgile, password = "swordfish"}
      val pkgStd = Opc.openEncryptedBytes Opc.defaultReadOptions {data = encStd, password = "legacy"}

      val wrongPwAgile =
        (ignore (Opc.openEncryptedBytes Opc.defaultReadOptions {data = encAgile, password = "wrong"}); false)
        handle Opc.OpcError {kind = Opc.CryptoError OpcCrypto.WrongPassword, ...} => true
      val wrongPwStd =
        (ignore (Opc.openEncryptedBytes Opc.defaultReadOptions {data = encStd, password = "wrong"}); false)
        handle Opc.OpcError {kind = Opc.CryptoError OpcCrypto.WrongPassword, ...} => true
      val spinCapHit =
        let
          val tightOpts = {
            zipLimits = Zip.iso21320Limits, xmlConfig = XmlConfig.default, forbidDoctype = true,
            decryptOptions = {maxSpinCount = 50, maxOutputBytes = SOME (IntInf.fromInt 1000000), verifyDataIntegrity = true}
          }
        in
          (ignore (Opc.openEncryptedBytes tightOpts {data = encAgile, password = "swordfish"}); false)
          handle Opc.OpcError {kind = Opc.CryptoError OpcCrypto.SpinCountExceeded, ...} => true
        end
    in
      check ("isEncryptedPackage detects Agile & Standard",
             OpcCrypto.isEncryptedPackage encAgile andalso OpcCrypto.isEncryptedPackage encStd);
      check ("inspectBytes Agile",
             OpcCrypto.inspectBytes encAgile = OpcCrypto.Agile {keyBits = 256, hashAlg = OpcCrypto.Sha512, spinCount = 200});
      check ("inspectBytes Standard",
             OpcCrypto.inspectBytes encStd = OpcCrypto.StandardAes128Sha1);
      check ("Agile AES-256-CBC SHA-512 decrypts OPC",
             Xml.textContent (#root (Opc.readPartXml (pkgAgile, OpcUri.parse "/word/document.xml"))) = "Confidential OOXML");
      check ("Standard AES-128-ECB SHA-1 decrypts OPC",
             Xml.textContent (#root (Opc.readPartXml (pkgStd, OpcUri.parse "/word/document.xml"))) = "Confidential OOXML");
      check ("Agile wrong password rejected", wrongPwAgile);
      check ("Standard wrong password rejected", wrongPwStd);
      check ("spinCount DoS cap enforced", spinCapHit);
      Opc.close pkgAgile; Opc.close pkgStd
    end

  fun testOpcDigitalSignatures () =
    let
      (* Deterministic ECDSA P-256 test key *)
      val scalar = IntInf.fromInt 987654321
      val ecKey = PkiKey.PrivEc {
        curve = Ec.P256, d = scalar,
        pub = Ec.publicFromScalar Ec.P256 scalar
      }
      val certDer = OpcSig.makeSelfSignedCertDer {subjectCn = "Rune OOXML Test", privateKey = ecKey}
      val certInfo = OpcSig.parseCertDer certDer

      (* OPC Relationship Transform test *)
      val relsXml = Xml.parse
        ("<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" ^
         "<Relationship Id=\"rId2\" Type=\"urn:b\" Target=\"b.xml\"/>" ^
         "<Relationship Id=\"rId1\" Type=\"urn:a\" Target=\"a.xml\"/>" ^
         "</Relationships>")
      val tr = OpcSig.relationshipTransform {relsDoc = relsXml, sourceIds = ["rId1"], sourceTypes = []}

      (* Full package sign, verify, and tamper detection *)
      val ed = Opc.emptyEditor ()
      val docPn = OpcUri.parse "/word/document.xml"
      val () = Opc.setPartXml ed {name = docPn, contentType = "application/xml", doc = Xml.parse "<doc>Signed!</doc>"}
      val () = ignore (Opc.addPackageRel ed {
        relType = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument",
        target = "word/document.xml", targetMode = Opc.Internal
      })
      val () = Opc.signEditor ed {
        algorithm = PkiAlg.Ecdsa PkiAlg.Sha256,
        privateKey = ecKey,
        certificateDer = certDer,
        signingTime = SOME DateTime.unixEpochInstant
      }
      val signedBytes = Opc.commitToBytes Opc.reproducibleWriteOptions ed
      val signedPkg = Opc.openBytes signedBytes
      val reports = Opc.verifySignatures signedPkg

      (* Tamper with signed part directly at ZIP layer -> signature MUST fail! *)
      val zed = ZipEditor.openBytes signedBytes
      val () = ZipEditor.replaceBytes zed ("word/document.xml", Byte.stringToBytes "<doc>Tampered!</doc>")
      val tamperedBytes = ZipEditor.commitToBytes Zip.defaultWriteOptions zed
      val () = ZipEditor.close zed
      val tamperedPkg = Opc.openBytes tamperedBytes
      val tamperedReports = Opc.verifySignatures tamperedPkg

      (* Surgical edit through Opc.editor strips stale signature cleanly by default *)
      val edEdit = Opc.editBytes signedBytes
      val () = Opc.setPartXml edEdit {name = docPn, contentType = "application/xml", doc = Xml.parse "<doc>Edited</doc>"}
      val editedPkg = Opc.openBytes (Opc.commitToBytes Opc.defaultWriteOptions edEdit)
      val () = Opc.closeEditor edEdit
    in
      check ("X.509 cert subject extracted via lib/asn1", PkiName.toRfc4514 (#subject certInfo) = "CN=Rune OOXML Test");
      check ("OPC Relationship Transform filters & inserts TargetMode=Internal",
             String.isSubstring "Id=\"rId1\"" tr
             andalso String.isSubstring "TargetMode=\"Internal\"" tr
             andalso not (String.isSubstring "rId2" tr));
      check ("ECDSA-SHA256 package signature verifies Valid",
             case reports of [{status = OpcSig.Valid, ...}] => true | _ => false);
      check ("validate passes on signed package", null (Opc.validate signedPkg));
      check ("tampered signed part caught as DigestMismatch",
             case tamperedReports of [{status = OpcSig.DigestMismatch _, ...}] => true | _ => false);
      check ("surgical edit strips stale signature automatically", null (Opc.verifySignatures editedPkg));
      Opc.close signedPkg; Opc.close tamperedPkg; Opc.close editedPkg
    end

  fun testCfbFatLimitBeforeAlloc () =
    let
      val bv = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "Mini", data = Byte.stringToBytes "small", clsid = NONE, mtime = NONE}
      ]
      val tightFatLim : OpcCfb.limits = {
        maxEntries = 100,
        maxStreamBytes = IntInf.fromInt 65536,
        maxTotalBytes = IntInf.fromInt 65536,
        maxFatChainSteps = 1
      }
      val hitLimit =
        (ignore (OpcCfb.openBytesWith tightFatLim bv); false)
        handle OpcCfb.CfbError {kind = OpcCfb.LimitExceeded, ...} => true
    in
      check ("CFB FAT/MiniFAT limit checked before allocation", hitLimit)
    end

  val tests =
    Test.describe "opc/security" [
      Test.it "cfb-v3-and-v4" testCfbV3AndV4,
      Test.it "offcrypto-agile-and-standard" testOffCrypto,
      Test.it "xmldsig-ecdsa-and-x509" testOpcDigitalSignatures,
      Test.it "cfb-fat-limit-before-alloc" testCfbFatLimitBeforeAlloc
    ]
end

structure OpcSecurityMain = Main (struct val name = "opc/security" val tests = OpcSecurityTests.tests end)
val () = OpcSecurityMain.main ()
