(* 16 MiB fixed-heap adversarial bomb & O(1)-memory streaming proof for
   lib/opc and lib/ooxml (docs/plans/lib/ooxml.md, M11).
   Run with: bin/runevm --heap 16M <compiled.rbc> *)
structure OoxmlBombBound =
struct
  val failures = ref ([] : string list)
  fun check (name, ok) = if ok then () else failures := name :: !failures

  fun run () =
    let
      fun test1 () =
        let
          val zeros = Word8Vector.tabulate (2 * 1024 * 1024, fn _ => 0w0)
          val bombZip = Zip.createBytes Zip.defaultWriteOptions [
            {header = Zip.makeEntryHeader "[Content_Types].xml",
             data = Byte.stringToBytes "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"bin\" ContentType=\"application/octet-stream\"/></Types>"},
            {header = Zip.makeEntryHeader "bomb.bin", data = zeros}
          ]
          val tightZipOpts = {
            zipLimits = {
              maxEntries = SOME 100, maxEntryUncompressed = SOME (IntInf.fromInt 65536),
              maxTotalUncompressed = SOME (IntInf.fromInt 131072), maxCompressionRatio = SOME 20,
              ratioMinBytes = IntInf.fromInt 1024, maxLzmaDictBytes = SOME 65536,
              maxZstdWindowBytes = SOME (IntInf.fromInt 65536), maxExtraBytes = 4096, maxCommentBytes = 4096,
              allowOverlappingEntries = false, allowDuplicateNames = false, allowPrefixBytes = false,
              allowTrailingBytes = false, checkLocalCentralConsistency = true, iso21320Only = true
            },
            xmlConfig = XmlConfig.default, forbidDoctype = true, decryptOptions = OpcCrypto.defaultDecryptOptions
          }
        in
          (let val pkg = Opc.openBytesWith tightZipOpts bombZip
           in ignore (Opc.readPartBytes (pkg, OpcUri.parse "/bomb.bin")); Opc.close pkg; false end)
          handle Opc.OpcError _ => true
        end
      val v1 = test1 ()

      (* 2. OPC prefix shadowing (/a and /a/b.xml) rejected *)
      val shadowZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml",
         data = Byte.stringToBytes "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/></Types>"},
        {header = Zip.makeEntryHeader "a", data = Byte.stringToBytes "x"},
        {header = Zip.makeEntryHeader "a/b.xml", data = Byte.stringToBytes "<b/>"}
      ]
      val v2 = (ignore (Opc.openBytes shadowZip); false)
               handle Opc.OpcError {kind = Opc.PrefixShadowing _, ...} => true

      (* 3. XML <!DOCTYPE> / Billion Laughs XXE blocked by ISO/IEC 29500-2 section 9.1.4 *)
      val xxeZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml",
         data = Byte.stringToBytes "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/></Types>"},
        {header = Zip.makeEntryHeader "word/document.xml",
         data = Byte.stringToBytes "<!DOCTYPE w [<!ENTITY a \"aaaaaaaaaa\"><!ENTITY b \"&a;&a;&a;&a;\">]><w>&b;</w>"}
      ]
      val v3 =
        (let val pkg = Opc.openBytes xxeZip
         in ignore (Opc.readPartXml (pkg, OpcUri.parse "/word/document.xml")); Opc.close pkg; false end)
        handle Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...} => true

      (* 4. MCE mc:MustUnderstand unknown namespace rejected *)
      val v4 =
        (ignore (OpcMce.preprocessDocument (OpcMce.defaultConfig [])
           (Xml.parse "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:u=\"urn:unknown\" mc:MustUnderstand=\"u\"/>")); false)
        handle OpcMce.MceError {kind = OpcMce.MustUnderstandUnsupported _, ...} => true

      (* 5. [MS-CFB] cyclic FAT chain bomb rejected *)
      val validCfb = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "Big", data = Word8Vector.tabulate (5000, fn _ => 0wx41), clsid = NONE, mtime = NONE}
      ]
      (* Corrupt sector 0 FAT link to point back to sector 0 (self-cycle!) *)
      val fatSecIdx = Binary.getU32LE (validCfb, 76)
      val fatByteOff = (Word32.toInt fatSecIdx + 1) * 512
      val cycArr = Word8Array.tabulate (Word8Vector.length validCfb, fn i => Word8Vector.sub (validCfb, i))
      val () = Binary.setU32LE (cycArr, fatByteOff, 0w0) (* FAT[0] = 0 -> infinite loop! *)
      val v5 =
        (let val c = OpcCfb.openBytes (Word8Array.vector cycArr)
         in ignore (OpcCfb.readStream (c, "Big")); OpcCfb.close c; false end)
        handle OpcCfb.CfbError {kind = OpcCfb.CycleDetected, ...} => true

      (* 6. [MS-OFFCRYPTO] high spinCount CPU DoS rejected before hashing *)
      val agile = OpcCrypto.encryptBytes {
        scheme = OpcCrypto.Agile {keyBits = 128, hashAlg = OpcCrypto.Sha256, spinCount = 500},
        rngSeed = SOME 0w1
      } {packageBytes = Byte.stringToBytes "x", password = "p"}
      val v6 =
        (ignore (OpcCrypto.decryptBytes {maxSpinCount = 100, maxOutputBytes = SOME (IntInf.fromInt 10000), verifyDataIntegrity = true}
                   {container = agile, password = "p"}); false)
        handle OpcCrypto.CryptoError {kind = OpcCrypto.SpinCountExceeded, ...} => true

      (* 7. Tampered Agile EncryptedPackage caught by dataIntegrity HMAC *)
      val cAg = OpcCfb.openBytes agile
      val eiStream = OpcCfb.readStream (cAg, "EncryptionInfo")
      val epStream = OpcCfb.readStream (cAg, "EncryptedPackage")
      val () = OpcCfb.close cAg
      val epTampered = Word8Vector.tabulate (Word8Vector.length epStream, fn i =>
        if i = Word8Vector.length epStream - 1 then Word8.xorb (Word8Vector.sub (epStream, i), 0wxFF)
        else Word8Vector.sub (epStream, i))
      val agileTampered = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
        {path = "EncryptionInfo", data = eiStream, clsid = NONE, mtime = NONE},
        {path = "EncryptedPackage", data = epTampered, clsid = NONE, mtime = NONE}
      ]
      val v7 =
        (ignore (OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = agileTampered, password = "p"}); false)
        handle OpcCrypto.CryptoError {kind = OpcCrypto.IntegrityCheckFailed, ...} => true

      (* 8. Relationship target path traversal escaping package root rejected *)
      val v8 =
        (ignore (OpcUri.resolveTarget {sourcePart = SOME (OpcUri.parse "/word/document.xml"), target = "../../../etc/passwd"}); false)
        handle OpcUri.InvalidPartName _ => true

      (* 9. Corrupted X.509 DER certificate rejected cleanly *)
      val v9 =
        (ignore (OpcSig.parseCertDer (Word8Vector.fromList [0wx30, 0wx84, 0wxFF, 0wxFF, 0wxFF, 0wxFF])); false)
        handle OpcSig.SigError _ => true

      (* 10. O(1)-memory streaming proof: write & read 10,000 rows x 6 cols inside 16 MiB fixed heap! *)
      val tmpPath = "/tmp/opencode/ooxml_bomb_stream_test.xlsx"
      val sw = OoxmlXlsxStream.writeToFile {
        conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900, zipOptions = Zip.defaultWriteOptions
      } tmpPath
      val shw = OoxmlXlsxStream.beginSheet sw "Stream10k"
      fun writeLoop r =
        if r >= 10000 then ()
        else
          (OoxmlXlsxStream.writeRow shw {rowIndex = r, cells = [
             (0, OoxmlXlsx.CNumber (Real.fromInt r)),
             (1, OoxmlXlsx.CString "bounded"),
             (2, OoxmlXlsx.CNumber (Real.fromInt (r * 2))),
             (3, OoxmlXlsx.CBool (r mod 2 = 0)),
             (4, OoxmlXlsx.CNumber 3.14),
             (5, OoxmlXlsx.CString "ok")
           ]};
           writeLoop (r + 1))
      val () = writeLoop 0
      val () = OoxmlXlsxStream.endSheet shw
      val () = OoxmlXlsxStream.finishWriter sw
      val wb = OoxmlXlsx.openFile tmpPath
      val sh = Option.valOf (OoxmlXlsx.findSheet (wb, "Stream10k"))
      val (nRows, sumCol0) =
        OoxmlXlsxStream.foldRows (wb, sh)
          (fn ({cells, ...}, (cnt, acc)) =>
            let val v = case cells of c0 :: _ => (case #value c0 of OoxmlXlsx.CNumber x => x | _ => 0.0) | [] => 0.0
            in (cnt + 1, acc + v) end) (0, 0.0)
      val () = OoxmlXlsx.close wb
      val () = (OS.FileSys.remove tmpPath handle _ => ())
      val v10 = nRows = 10000 andalso Real.abs (sumCol0 - 49995000.0) < 1.0
    in
      check ("1-zip-ratio-bomb", v1);
      check ("2-opc-prefix-shadow", v2);
      check ("3-xml-doctype-xxe", v3);
      check ("4-mce-must-understand", v4);
      check ("5-cfb-fat-cycle-bomb", v5);
      check ("6-offcrypto-spincount-dos", v6);
      check ("7-offcrypto-tampered-hmac", v7);
      check ("8-opc-path-traversal", v8);
      check ("9-corrupt-x509-der", v9);
      check ("10-stream-10k-rows-in-16MiB", v10);
      case List.rev (!failures) of
        [] => print "PASS ooxml-bomb-bound: 10/10 vectors & 10k-row streaming verified inside 16 MiB fixed heap\n"
      | fs => (print ("FAIL ooxml-bomb-bound: " ^ String.concatWith ", " fs ^ "\n"); TextIO.flushOut TextIO.stdOut; Posix.Process.exit 0w1)
    end
end

val () = OoxmlBombBound.run ()
