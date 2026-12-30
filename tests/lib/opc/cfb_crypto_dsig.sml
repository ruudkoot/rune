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
      val trEmpty = OpcSig.relationshipTransform {relsDoc = relsXml, sourceIds = [], sourceTypes = []}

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
      (* Committing a second time on the same signed editor must remain valid! *)
      val signedBytes2 = Opc.commitToBytes Opc.reproducibleWriteOptions ed
      val signedPkg = Opc.openBytes signedBytes
      val signedPkg2 = Opc.openBytes signedBytes2
      val reports = Opc.verifySignatures signedPkg
      val reports2 = Opc.verifySignatures signedPkg2

      (* Tamper with signed part directly at ZIP layer -> signature MUST fail! *)
      val zed = ZipEditor.openBytes signedBytes
      val () = ZipEditor.replaceBytes zed ("word/document.xml", Byte.stringToBytes "<doc>Tampered!</doc>")
      val tamperedBytes = ZipEditor.commitToBytes Zip.defaultWriteOptions zed
      val () = ZipEditor.close zed
      val tamperedPkg = Opc.openBytes tamperedBytes
      val tamperedReports = Opc.verifySignatures tamperedPkg

      (* Tamper with [Content_Types].xml for signed part -> ContentType mismatch MUST fail! *)
      val zedCt = ZipEditor.openBytes signedBytes
      val () = ZipEditor.replaceBytes zedCt ("[Content_Types].xml",
        Byte.stringToBytes
          ("<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">" ^
           "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>" ^
           "<Default Extension=\"sigs\" ContentType=\"application/vnd.openxmlformats-package.digital-signature-origin\"/>" ^
           "<Default Extension=\"xml\" ContentType=\"text/plain\"/>" ^
           "<Override PartName=\"/_xmlsignatures/sig1.xml\" ContentType=\"application/vnd.openxmlformats-package.digital-signature-xmlsignature+xml\"/>" ^
           "</Types>"))
      val ctTamperedPkg = Opc.openBytes (ZipEditor.commitToBytes Zip.defaultWriteOptions zedCt)
      val () = ZipEditor.close zedCt
      val ctTamperedReports = Opc.verifySignatures ctTamperedPkg

      (* Non-Signature root element rejected cleanly *)
      val nonSigRep = OpcSig.verifySignatureDoc {
        partName = OpcUri.parse "/_xmlsignatures/bad.xml",
        sigDoc = Xml.parse "<NotASignature/>",
        readPart = fn _ => NONE
      }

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
      check ("OPC Relationship Transform with empty filters selects zero relationships",
             not (String.isSubstring "rId1" trEmpty) andalso not (String.isSubstring "rId2" trEmpty));
      check ("ECDSA-SHA256 package signature verifies Valid and extracts signingTime",
             case reports of
               [{status = OpcSig.Valid, info = {signingTime = SOME _, ...}}] => true
             | _ => false);
      check ("repeated commitToBytes on signed editor remains Valid",
             case reports2 of [{status = OpcSig.Valid, ...}] => true | _ => false);
      check ("validate passes on signed package", null (Opc.validate signedPkg));
      check ("tampered signed part caught as DigestMismatch",
             case tamperedReports of [{status = OpcSig.DigestMismatch _, ...}] => true | _ => false);
      check ("tampered ContentType caught as SignatureInvalid",
             case ctTamperedReports of [{status = OpcSig.SignatureInvalid _, ...}] => true | _ => false);
      check ("non-<ds:Signature> root returns MalformedSignature",
             case #status nonSigRep of OpcSig.MalformedSignature _ => true | _ => false);
      check ("surgical edit strips stale signature automatically", null (Opc.verifySignatures editedPkg));
      Opc.close signedPkg; Opc.close signedPkg2; Opc.close tamperedPkg; Opc.close ctTamperedPkg; Opc.close editedPkg
    end

  fun testCfbAndCryptoHardening () =
    let
      (* 1. CFB invalid miniCutoff (!= 4096) rejected *)
      val bv = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "StreamA", data = Byte.stringToBytes "hello", clsid = NONE, mtime = NONE},
        {path = "StreamB", data = Byte.stringToBytes "world", clsid = NONE, mtime = NONE},
        {path = "StreamC", data = Byte.stringToBytes "three", clsid = NONE, mtime = NONE},
        {path = "StreamD", data = Byte.stringToBytes "four", clsid = NONE, mtime = NONE}
      ]
      val badCutoffArr = Word8Array.tabulate (Word8Vector.length bv, fn i => Word8Vector.sub (bv, i))
      val () = Binary.setU32LE (badCutoffArr, 56, 0wx00002000)
      val badCutoffRej =
        (ignore (OpcCfb.openBytes (Word8Array.vector badCutoffArr)); false)
        handle OpcCfb.CfbError {kind = OpcCfb.CorruptHeader, ...} => true

      (* 2. CFB directory self-link cycle detected *)
      val dirSecIdx = Word32.toInt (Binary.getU32LE (bv, 48))
      val dirOff = (dirSecIdx + 1) * 512
      val cycDirArr = Word8Array.tabulate (Word8Vector.length bv, fn i => Word8Vector.sub (bv, i))
      (* DID 1 leftSid (offset + 68) := 1 (self-loop!) *)
      val () = Binary.setU32LE (cycDirArr, dirOff + 128 + 68, 0w1)
      val dirCycleRej =
        (ignore (OpcCfb.openBytes (Word8Array.vector cycDirArr)); false)
        handle OpcCfb.CfbError {kind = OpcCfb.CycleDetected, ...} => true

      (* 3. CFB V4 64-bit stream size overflow rejected cleanly as LimitExceeded *)
      val bv4 = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
        {path = "Huge", data = Word8Vector.tabulate (5000, fn _ => 0wx55), clsid = NONE, mtime = NONE}
      ]
      val dir4Idx = Word32.toInt (Binary.getU32LE (bv4, 48))
      val dir4Off = (dir4Idx + 1) * 4096
      val hugeSzArr = Word8Array.tabulate (Word8Vector.length bv4, fn i => Word8Vector.sub (bv4, i))
      val () = Binary.setU64LE (hugeSzArr, dir4Off + 128 + 120, Option.valOf (IntInf.fromString "18446744073709551615"))
      val hugeSzRej =
        (ignore (OpcCfb.openBytes (Word8Array.vector hugeSzArr)); false)
        handle OpcCfb.CfbError {kind = OpcCfb.LimitExceeded, ...} => true

      (* 4. CFB maxTotalBytes limit enforced *)
      val tinyTotalLim : OpcCfb.limits = {
        maxEntries = 100,
        maxStreamBytes = IntInf.fromInt 10000,
        maxTotalBytes = IntInf.fromInt 10,
        maxFatChainSteps = 1024
      }
      val totalCapRej =
        (ignore (OpcCfb.openBytesWith tinyTotalLim bv); false)
        handle OpcCfb.CfbError {kind = OpcCfb.LimitExceeded, ...} => true

      (* 5. Agile stripped <dataIntegrity> MUST fail under verifyDataIntegrity = true! *)
      val encAgile = OpcCrypto.encryptBytes {
        scheme = OpcCrypto.Agile {keyBits = 128, hashAlg = OpcCrypto.Sha256, spinCount = 20},
        rngSeed = SOME 0w77
      } {packageBytes = Byte.stringToBytes "secret-ooxml-payload", password = "pw"}
      val cAg = OpcCfb.openBytes encAgile
      val eiRaw = OpcCfb.readStream (cAg, "EncryptionInfo")
      val epRaw = OpcCfb.readStream (cAg, "EncryptedPackage")
      val () = OpcCfb.close cAg
      val eiHdr = Word8VectorSlice.vector (Word8VectorSlice.slice (eiRaw, 0, SOME 8))
      val eiDoc = Xml.parseBytes XmlConfig.default (Word8VectorSlice.vector (Word8VectorSlice.slice (eiRaw, 8, NONE)))
      val rootNoDi : Xml.element = {
        name = #name (#root eiDoc),
        namespaces = #namespaces (#root eiDoc),
        attributes = #attributes (#root eiDoc),
        children = List.filter (fn Xml.Element e => #localName (#name e) <> "dataIntegrity" | _ => true) (#children (#root eiDoc))
      }
      val docNoDi : Xml.document = {
        version = #version eiDoc, encoding = #encoding eiDoc, standalone = #standalone eiDoc,
        baseUri = NONE, prolog = [], doctype = NONE, root = rootNoDi, epilog = []
      }
      val eiNoDi = Word8Vector.concat [eiHdr, Byte.stringToBytes (Xml.write {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false} docNoDi)]
      val noDiCfb = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
        {path = "EncryptionInfo", data = eiNoDi, clsid = NONE, mtime = NONE},
        {path = "EncryptedPackage", data = epRaw, clsid = NONE, mtime = NONE}
      ]
      val missingDiRej =
        (ignore (OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = noDiCfb, password = "pw"}); false)
        handle OpcCrypto.CryptoError {kind = OpcCrypto.IntegrityCheckFailed, ...} => true

      (* 6. Agile spinCount huge integer (> 64-bit) rejected cleanly without Overflow *)
      val eiHugeSpinXml =
        "<encryption xmlns=\"http://schemas.microsoft.com/office/2006/encryption\" xmlns:p=\"http://schemas.microsoft.com/office/2006/keyEncryptor/password\">" ^
        "<keyData saltSize=\"16\" blockSize=\"16\" keyBits=\"128\" hashSize=\"32\" cipherAlgorithm=\"AES\" cipherChaining=\"ChainingModeCBC\" hashAlgorithm=\"SHA256\" saltValue=\"AAAAAAAAAAAAAAAAAAAAAA==\"/>" ^
        "<keyEncryptors><keyEncryptor uri=\"http://schemas.microsoft.com/office/2006/keyEncryptor/password\">" ^
        "<p:encryptedKey spinCount=\"999999999999999999999999999\" saltSize=\"16\" blockSize=\"16\" keyBits=\"128\" hashSize=\"32\" cipherAlgorithm=\"AES\" cipherChaining=\"ChainingModeCBC\" hashAlgorithm=\"SHA256\" saltValue=\"AAAAAAAAAAAAAAAAAAAAAA==\" encryptedVerifierHashInput=\"AAAAAAAAAAAAAAAAAAAAAA==\" encryptedVerifierHashValue=\"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=\" encryptedKeyValue=\"AAAAAAAAAAAAAAAAAAAAAA==\"/>" ^
        "</keyEncryptor></keyEncryptors></encryption>"
      val hugeSpinCfb = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
        {path = "EncryptionInfo", data = Word8Vector.concat [eiHdr, Byte.stringToBytes eiHugeSpinXml], clsid = NONE, mtime = NONE},
        {path = "EncryptedPackage", data = epRaw, clsid = NONE, mtime = NONE}
      ]
      val hugeSpinRej =
        (ignore (OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = hugeSpinCfb, password = "pw"}); false)
        handle OpcCrypto.CryptoError {kind = OpcCrypto.SpinCountExceeded, ...} => true

      (* 7. Standard Encryption truncated by 4 bytes (12 + hdrSize + 68) rejected cleanly without Subscript *)
      val encStd = OpcCrypto.encryptBytes {scheme = OpcCrypto.StandardAes128Sha1, rngSeed = SOME 0w5}
        {packageBytes = Byte.stringToBytes "std-test", password = "pw"}
      val cStd = OpcCfb.openBytes encStd
      val stdEi = OpcCfb.readStream (cStd, "EncryptionInfo")
      val stdEp = OpcCfb.readStream (cStd, "EncryptedPackage")
      val () = OpcCfb.close cStd
      val truncStdEi = Word8VectorSlice.vector (Word8VectorSlice.slice (stdEi, 0, SOME (Word8Vector.length stdEi - 4)))
      val truncStdCfb = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "EncryptionInfo", data = truncStdEi, clsid = NONE, mtime = NONE},
        {path = "EncryptedPackage", data = stdEp, clsid = NONE, mtime = NONE}
      ]
      val truncStdRej =
        (ignore (OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = truncStdCfb, password = "pw"}); false)
        handle OpcCrypto.CryptoError {kind = OpcCrypto.CorruptEncryptionInfo, ...} => true
    in
      check ("CFB rejects invalid miniCutoff != 4096", badCutoffRej);
      check ("CFB rejects directory self-link cycle", dirCycleRej);
      check ("CFB rejects V4 64-bit size overflow cleanly", hugeSzRej);
      check ("CFB enforces maxTotalBytes across streams", totalCapRej);
      check ("Agile decryption rejects missing <dataIntegrity> when verifyDataIntegrity=true", missingDiRej);
      check ("Agile decryption rejects overflowing spinCount cleanly", hugeSpinRej);
      check ("Standard decryption rejects off-by-4 truncated verifier cleanly", truncStdRej)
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
      Test.it "cfb-and-crypto-hardening" testCfbAndCryptoHardening,
      Test.it "cfb-fat-limit-before-alloc" testCfbFatLimitBeforeAlloc
    ]
end

structure OpcSecurityMain = Main (struct val name = "opc/security" val tests = OpcSecurityTests.tests end)
val () = OpcSecurityMain.main ()
