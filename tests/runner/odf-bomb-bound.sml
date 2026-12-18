(* M11 16 MiB fixed-heap ODF adversarial bomb & streaming proof:
   runs inside --heap-size 16777216 --heap-limit 16777216, proving all 9
   adversarial bomb defenses (incl. 17-billion-cell repetition bomb) plus
   O(1)-memory streaming write AND read of a 10,000-row x 6-column .ods
   spreadsheet (docs/plans/lib/odf.md, M11). *)
structure OdfBombBound =
struct
  fun fail msg = (print ("FAIL odf-bomb-bound: " ^ msg ^ "\n"); Posix.Process.exit 0w1)
  fun need (ok, msg) = if ok then () else fail msg

  fun makeSimpleOdf (mime : string, manifestXml : string, contentXml : string) : Word8Vector.vector =
    let
      val (zw, done) = ZipStream.writeToBytes Zip.defaultWriteOptions
      val () = ZipStream.addStoredRaw zw {name = "mimetype", data = Byte.stringToBytes mime, dosTime = NONE}
      val () = ZipStream.addEntry zw (Zip.makeEntryHeader "META-INF/manifest.xml", Byte.stringToBytes manifestXml)
      val () = ZipStream.addEntry zw (Zip.makeEntryHeader "content.xml", Byte.stringToBytes contentXml)
      val () = ZipStream.finishWriter zw
    in done () end

  val stdOdsMf =
    "<manifest:manifest xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0' manifest:version='1.3'>" ^
    "<manifest:file-entry manifest:full-path='/' manifest:version='1.3' manifest:media-type='application/vnd.oasis.opendocument.spreadsheet'/>" ^
    "<manifest:file-entry manifest:full-path='content.xml' manifest:media-type='text/xml'/>" ^
    "</manifest:manifest>"

  (* 1. 17-billion-cell non-empty repetition bomb rejected cleanly in O(1) memory! *)
  fun test17BillionCellBomb () =
    let
      val bombContent =
        "<office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'" ^
        " xmlns:table='urn:oasis:names:tc:opendocument:xmlns:table:1.0'" ^
        " xmlns:text='urn:oasis:names:tc:opendocument:xmlns:text:1.0' office:version='1.3'>" ^
        "<office:body><office:spreadsheet><table:table table:name='Bomb'>" ^
        "<table:table-row table:number-rows-repeated='1048576'>" ^
        "<table:table-cell table:number-columns-repeated='16384' office:value-type='float' office:value='1'><text:p>1</text:p></table:table-cell>" ^
        "</table:table-row></table:table></office:spreadsheet></office:body></office:document-content>"
      val bv = makeSimpleOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, stdOdsMf, bombContent)
      val pkg = OdfPackage.openBytes bv
      val caughtDom =
        (ignore (OdfOds.readSheetCells (OdfOds.fromPackage pkg, "Bomb")); false)
        handle OdfPackage.OdfError {kind = OdfPackage.SecurityLimitExceeded, ...} => true
      val caughtStream =
        (OdfOdsStream.appRows OdfOds.defaultReadLimits pkg (fn _ => ()); false)
        handle OdfPackage.OdfError {kind = OdfPackage.SecurityLimitExceeded, ...} => true
      val () = OdfPackage.close pkg
    in
      need (caughtDom, "17B-cell bomb not caught by OdfOds");
      need (caughtStream, "17B-cell bomb not caught by OdfOdsStream")
    end

  (* 2. ZIP decompression ratio bomb *)
  fun testZipRatioBomb () =
    let
      val zeros = Word8Vector.tabulate (512 * 1024, fn _ => 0w65)
      val z = makeSimpleOdf (OdfNs.mimeTypeOf OdfNs.Text, stdOdsMf, Byte.bytesToString zeros)
      val ro0 = OdfPackage.defaultReadOptions
      val dLim = #zipLimits ro0
      val tightZip : Zip.limits = {
        maxEntries = SOME 100,
        maxEntryUncompressed = SOME (IntInf.fromInt 16384),
        maxTotalUncompressed = SOME (IntInf.fromInt 32768),
        maxCompressionRatio = SOME 10,
        ratioMinBytes = IntInf.fromInt 1024,
        maxExtraBytes = #maxExtraBytes dLim,
        maxCommentBytes = #maxCommentBytes dLim,
        allowOverlappingEntries = #allowOverlappingEntries dLim,
        allowDuplicateNames = #allowDuplicateNames dLim,
        allowPrefixBytes = #allowPrefixBytes dLim,
        allowTrailingBytes = #allowTrailingBytes dLim,
        checkLocalCentralConsistency = #checkLocalCentralConsistency dLim,
        maxLzmaDictBytes = #maxLzmaDictBytes dLim,
        maxZstdWindowBytes = #maxZstdWindowBytes dLim,
        iso21320Only = #iso21320Only dLim
      }
      val ro : OdfPackage.read_options = {
        zipLimits = tightZip, xmlConfig = #xmlConfig ro0, forbidDoctype = true,
        password = NONE, decryptLimits = #decryptLimits ro0
      }
      val caught =
        (let
           val p = OdfPackage.openBytesWith ro z
           val _ = OdfPackage.readEntryBytes (p, "content.xml")
           val () = OdfPackage.close p
         in false end)
        handle OdfPackage.OdfError {kind = OdfPackage.ZipError _, ...} => true
    in
      need (caught, "ZIP ratio bomb was not caught")
    end

  (* 3. Invalid mimetype (compressed / wrong position) caught by OdfValidate *)
  fun testBadMimetypeCaught () =
    let
      val z = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "content.xml", data = Byte.stringToBytes "<office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'><office:body/></office:document-content>"},
        {header = Zip.makeEntryHeader "META-INF/manifest.xml", data = Byte.stringToBytes stdOdsMf},
        {header = Zip.makeEntryHeader "mimetype", data = Byte.stringToBytes (OdfNs.mimeTypeOf OdfNs.Spreadsheet)}
      ]
      val p = OdfPackage.openBytes z
      val rep = OdfValidate.validate p
      val () = OdfPackage.close p
    in
      need (not (#valid rep), "invalid compressed/non-zero-offset mimetype was not flagged")
    end

  (* 4. XML <!DOCTYPE> / XXE forbidden in content.xml and manifest.xml *)
  fun testXxeDoctypeBan () =
    let
      val xxeContent = "<!DOCTYPE x [<!ENTITY a 'boom'>]><office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'><office:body/></office:document-content>"
      val bv = makeSimpleOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, stdOdsMf, xxeContent)
      val p = OdfPackage.openBytes bv
      val caughtContent =
        (ignore (OdfPackage.readEntryXml (p, "content.xml")); false)
        handle OdfPackage.OdfError {kind = OdfPackage.ForbiddenDoctype _, ...} => true
      val () = OdfPackage.close p

      val xxeMf = "<!DOCTYPE m [<!ENTITY x 'y'>]>" ^ stdOdsMf
      val bv2 = makeSimpleOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, xxeMf, "<office:document-content/>")
      val caughtMf =
        (ignore (OdfPackage.openBytes bv2); false)
        handle OdfPackage.OdfError {kind = OdfPackage.ForbiddenDoctype _, ...} => true
    in
      need (caughtContent, "<!DOCTYPE> in content.xml was not rejected");
      need (caughtMf, "<!DOCTYPE> in manifest.xml was not rejected")
    end

  (* 5. Path traversal ../../../etc/passwd in manifest.xml rejected *)
  fun testManifestPathTraversal () =
    let
      val badMf =
        "<manifest:manifest xmlns:manifest='urn:oasis:names:tc:opendocument:xmlns:manifest:1.0' manifest:version='1.3'>" ^
        "<manifest:file-entry manifest:full-path='/' manifest:media-type='application/vnd.oasis.opendocument.text'/>" ^
        "<manifest:file-entry manifest:full-path='../../../etc/passwd' manifest:media-type='text/plain'/>" ^
        "</manifest:manifest>"
      val bv = makeSimpleOdf (OdfNs.mimeTypeOf OdfNs.Text, badMf, "<office:document-content/>")
      val caught =
        (ignore (OdfPackage.openBytes bv); false)
        handle OdfPackage.OdfError {kind = OdfPackage.SecurityLimitExceeded, ...} => true
    in
      need (caught, "manifest path traversal was not rejected")
    end

  (* 6 & 7. PBKDF2 999M iterations & Argon2id 4 GiB DoS caps *)
  fun testKdfDosCaps () =
    let
      val salt = Word8Vector.tabulate (16, fn _ => 0w1)
      val iv16 = Word8Vector.tabulate (16, fn _ => 0w2)
      val iv12 = Word8Vector.tabulate (12, fn _ => 0w2)
      val pbkdfMeta : OdfCrypto.entry_encryption = {
        cipher = OdfCrypto.Aes256Cbc, kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 999999999},
        startKey = OdfCrypto.StartSha256, checksum = OdfCrypto.ChecksumNone, checksumBytes = NONE,
        salt = salt, iv = iv16, keySize = 32, uncompressedSize = IntInf.fromInt 16
      }
      val caughtPbkdf =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = "x", ciphertext = iv16, meta = pbkdfMeta}); false)
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.LimitExceeded, ...} => true

      val argMeta : OdfCrypto.entry_encryption = {
        cipher = OdfCrypto.Aes256Gcm, kdf = OdfCrypto.Argon2id {iterations = 3, memoryKiB = 4194304, lanes = 4},
        startKey = OdfCrypto.StartSha256, checksum = OdfCrypto.ChecksumNone, checksumBytes = NONE,
        salt = salt, iv = iv12, keySize = 32, uncompressedSize = IntInf.fromInt 16
      }
      val caughtArgon =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = "x", ciphertext = iv16, meta = argMeta}); false)
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.LimitExceeded, ...} => true
    in
      need (caughtPbkdf, "PBKDF2 999M CPU DoS not rejected");
      need (caughtArgon, "Argon2id 4 GiB memory DoS not rejected")
    end

  (* 8 & 9. Tampered AES-256-GCM tag & tampered XMLDSig/XAdES package *)
  fun testTamperGuards () =
    let
      val prof : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm, kdf = OdfCrypto.Argon2id {iterations = 1, memoryKiB = 32, lanes = 1}, rngSeed = SOME 0w7
      }
      val enc = OdfCrypto.encryptEntry prof {password = "pw", plaintext = Byte.stringToBytes "auth"}
      val ctBad = Word8Vector.tabulate (Word8Vector.length (#ciphertext enc), fn i =>
        if i = Word8Vector.length (#ciphertext enc) - 1 then Word8.xorb (Word8Vector.sub (#ciphertext enc, i), 0wxFF)
        else Word8Vector.sub (#ciphertext enc, i))
      val gcmCaught =
        (ignore (OdfCrypto.decryptEntry OdfCrypto.defaultDecryptLimits {password = "pw", ciphertext = ctBad, meta = #meta enc}); false)
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.IntegrityCheckFailed, ...} => true

      val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.appendParagraph ed {text = "original", styleName = NONE}
      fun hexBytes s =
        Word8Vector.tabulate (String.size s div 2, fn i =>
          valOf (Word8.fromString (String.substring (s, i * 2, 2))))
      val key = XmlDsig.PrivEd25519 {
        seed = hexBytes "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
        pub = hexBytes "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"
      }
      val cert = XmlDsig.makeSelfSignedCertDer {subjectCn = "BombTest", privateKey = key}
      val alg = Option.valOf (XmlDsig.parseSigUri "http://www.w3.org/2021/04/xmldsig-more#eddsa-ed25519")
      val () = OdfPackage.signEditor (OdfOdt.packageEditor ed) {
        algorithm = alg, privateKey = key, certificateDer = cert,
        signingTime = NONE, includeXades = true
      }
      val signed = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed
      (* Tamper content.xml directly inside the ZIP without touching documentsignatures.xml *)
      val zed = ZipEditor.openBytes signed
      val () = ZipEditor.replaceBytes zed ("content.xml", Byte.stringToBytes "<office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'><office:body><office:text/></office:body></office:document-content>")
      val tampered = ZipEditor.commitToBytes Zip.defaultWriteOptions zed
      val () = ZipEditor.close zed
      val tp = OdfPackage.openBytes tampered
      val sigs = OdfPackage.verifySignatures tp
      val sigCaught =
        case sigs of
          sr :: _ => (case #status sr of XmlDsig.DigestMismatch _ => true | _ => false)
        | [] => false
      val () = OdfPackage.close tp
    in
      need (gcmCaught, "tampered AES-GCM tag not caught");
      need (sigCaught, "tampered XMLDSig/XAdES package not caught")
    end

  (* 10. O(1)-memory streaming write + read of 10,000 rows x 6 columns inside 16 MiB fixed heap! *)
  fun testStreaming10kRows () =
    let
      val tmpPath = OS.FileSys.tmpName ()
      val w = OdfOdsStream.writeToFile {version = OdfNs.V1_3, zipOptions = Zip.defaultWriteOptions} tmpPath
      val shw = OdfOdsStream.beginSheet w "Big10K"
      fun writeRows i =
        if i >= 10000 then ()
        else
          (OdfOdsStream.writeRow shw [
             OdfOds.CellFloat (Real.fromInt i),
             OdfOds.CellString ("Row-" ^ Int.toString i),
             OdfOds.CellFloat (Real.fromInt i * 1.25),
             OdfOds.CellBool (i mod 2 = 0),
             OdfOds.CellPercentage 0.15,
             OdfOds.CellString "ConstantHeap"
           ];
           writeRows (i + 1))
      val () = writeRows 0
      val () = OdfOdsStream.endSheet shw
      val () = OdfOdsStream.finishWriter w

      val pkg = OdfPackage.openFile tmpPath
      val ok30 = OdfPackage.mimetypeOffset30Ok pkg
      val (rowsSeen, cellsSeen) =
        OdfOdsStream.foldRows OdfOds.defaultReadLimits pkg (fn (r, (rs, cs)) => (rs + 1, cs + length (#cells r))) (0, 0)
      val () = OdfPackage.close pkg
      val () = (OS.FileSys.remove tmpPath) handle OS.SysErr _ => ()
    in
      need (ok30, "streamed 10k .ods missing offset-30 mimetype");
      need (rowsSeen = 10000 andalso cellsSeen = 60000,
        "streamed 10k .ods expected 10000 rows / 60000 cells, got " ^ Int.toString rowsSeen ^ "/" ^ Int.toString cellsSeen)
    end

  (* 11. Bug #10: Encrypted entry claiming small uncompressedSize (16) but compressing 256 KiB bomb *)
  fun testEncryptedDeflateBomb () =
    let
      val prof : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm,
        kdf = OdfCrypto.Pbkdf2Sha256 {iterations = 50},
        rngSeed = SOME 0w11
      }
      val payload = Word8Vector.tabulate (262144, fn _ => 0wx00)
      val {ciphertext, meta} = OdfCrypto.encryptEntry prof {password = "pw", plaintext = payload}
      val liedMeta : OdfCrypto.entry_encryption = {
        cipher = #cipher meta, kdf = #kdf meta, startKey = #startKey meta,
        checksum = #checksum meta, checksumBytes = #checksumBytes meta,
        salt = #salt meta, iv = #iv meta, keySize = #keySize meta,
        uncompressedSize = IntInf.fromInt 16
      }
      val lim : OdfCrypto.decrypt_limits = {
        maxPbkdf2Iterations = 2000000, maxArgon2MemoryKiB = 262144,
        maxArgon2Iterations = 16, maxUncompressedBytes = SOME (IntInf.fromInt 4096)
      }
      val caught =
        (ignore (OdfCrypto.decryptEntry lim {password = "pw", ciphertext = ciphertext, meta = liedMeta}); false)
        handle OdfCrypto.OdfCryptoError {kind = OdfCrypto.LimitExceeded, ...} => true
    in
      need (caught, "encrypted DEFLATE bomb bypassing manifest uncompressedSize not blocked")
    end

  fun main () =
    (test17BillionCellBomb ();
     testZipRatioBomb ();
     testBadMimetypeCaught ();
     testXxeDoctypeBan ();
     testManifestPathTraversal ();
     testKdfDosCaps ();
     testTamperGuards ();
     testStreaming10kRows ();
     testEncryptedDeflateBomb ();
     print "PASS odf-bomb-bound: 10/10 adversarial bomb guards + 10000x6 streaming .ods inside 16 MiB fixed heap\n")
end

val () = OdfBombBound.main ()
