(* 16 MiB fixed-heap adversarial bomb & O(1)-memory streaming proof for
   lib/opc and lib/ooxml (docs/plans/lib/ooxml.md, M11).
   Run with: bin/runevm --heap 16M <compiled.rbc> *)
structure OoxmlBombBound =
struct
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
          BombHarness.expectReject {
            name = "1-zip-ratio-bomb",
            run = fn () =>
              let val pkg = Opc.openBytesWith tightZipOpts bombZip
              in (Opc.readPartBytes (pkg, OpcUri.parse "/bomb.bin"); Opc.close pkg)
                 handle ex => (Opc.close pkg; raise ex) end,
            isExpected = fn Opc.OpcError _ => true | _ => false
          }
        end

      val shadowZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml",
         data = Byte.stringToBytes "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/></Types>"},
        {header = Zip.makeEntryHeader "a", data = Byte.stringToBytes "x"},
        {header = Zip.makeEntryHeader "a/b.xml", data = Byte.stringToBytes "<b/>"}
      ]

      val xxeZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml",
         data = Byte.stringToBytes "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/></Types>"},
        {header = Zip.makeEntryHeader "word/document.xml",
         data = Byte.stringToBytes "<!DOCTYPE w [<!ENTITY a \"aaaaaaaaaa\"><!ENTITY b \"&a;&a;&a;&a;\">]><w>&b;</w>"}
      ]

      val validCfb = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "Big", data = Word8Vector.tabulate (5000, fn _ => 0wx41), clsid = NONE, mtime = NONE}
      ]
      val fatSecIdx = Binary.getU32LE (validCfb, 76)
      val fatByteOff = (Word32.toInt fatSecIdx + 1) * 512
      val cycArr = Word8Array.tabulate (Word8Vector.length validCfb, fn i => Word8Vector.sub (validCfb, i))
      val () = Binary.setU32LE (cycArr, fatByteOff, 0w0)

      val validSmallCfb = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "Mini", data = Word8Vector.tabulate (64, fn _ => 0wx42), clsid = NONE, mtime = NONE}
      ]
      val tightCfbLim : OpcCfb.limits = {
        maxEntries = 100,
        maxStreamBytes = IntInf.fromInt 65536,
        maxTotalBytes = IntInf.fromInt 65536,
        maxFatChainSteps = 2
      }
      val hugeFatArr = Word8Array.tabulate (Word8Vector.length validCfb, fn i => Word8Vector.sub (validCfb, i))
      val () =
        let fun lp i = if i >= 109 then () else (Binary.setU32LE (hugeFatArr, 76 + i * 4, fatSecIdx); lp (i + 1))
        in lp 0 end

      fun testFormulaDepthAndCycle () : bool =
        let
          val deep = BombHarness.repeatStr ("(", 300) ^ "1" ^ BombHarness.repeatStr (")", 300)
          val depthRej =
            BombHarness.expectReject {
              name = "formula-depth-bomb",
              run = fn () => Formula.parse Formula.ExcelA1 deep,
              isExpected = fn Formula.FormulaError _ => true | _ => false
            }
          val env : Formula.eval_env = {
            currentSheet = "Sheet1",
            currentCell = {row = 0, col = 0},
            dateEpoch = Formula.EpochExcel1900,
            resolveCell = fn _ => Formula.VEmpty,
            resolveName = fn (_, nm) =>
              if nm = "Foo" then
                SOME (Formula.EBinary ("+", Formula.EName {sheet = NONE, name = "Foo"}, Formula.ENum 1.0))
              else NONE,
            resolveStructRef = fn _ => NONE
          }
          val resOk =
            case Formula.eval env (Formula.EName {sheet = NONE, name = "Foo"}) of
              Formula.VErr Formula.ErrRef => true
            | _ => false
        in
          depthRej andalso resOk
        end

      val agile = OpcCrypto.encryptBytes {
        scheme = OpcCrypto.Agile {keyBits = 128, hashAlg = OpcCrypto.Sha256, spinCount = 500},
        rngSeed = SOME 0w1
      } {packageBytes = Byte.stringToBytes "x", password = "p"}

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

      fun testStream10k () =
        let
          val tmpPath = OS.FileSys.tmpName ()
          val (nRows, sumCol0) =
            let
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
              val res =
                OoxmlXlsxStream.foldRows (wb, sh)
                  (fn ({cells, ...}, (cnt, acc)) =>
                    let val v = case cells of c0 :: _ => (case #value c0 of OoxmlXlsx.CNumber x => x | _ => 0.0) | [] => 0.0
                    in (cnt + 1, acc + v) end) (0, 0.0)
              val () = OoxmlXlsx.close wb
            in res end
            handle ex => ((OS.FileSys.remove tmpPath handle _ => ()); raise ex)
          val () = OS.FileSys.remove tmpPath handle _ => ()
        in
          nRows = 10000 andalso Real.abs (sumCol0 - 49995000.0) < 1.0
        end
    in
      BombHarness.runSuite {
        suite = "ooxml-bomb-bound",
        checks = [
          ("1-zip-ratio-bomb", test1),
          ("2-opc-prefix-shadow", fn () => BombHarness.expectReject {
            name = "2-opc-prefix-shadow",
            run = fn () => Opc.openBytes shadowZip,
            isExpected = fn Opc.OpcError {kind = Opc.PrefixShadowing _, ...} => true | _ => false
          }),
          ("3-xml-doctype-xxe", fn () => BombHarness.expectReject {
            name = "3-xml-doctype-xxe",
            run = fn () =>
              let val pkg = Opc.openBytes xxeZip
              in (Opc.readPartXml (pkg, OpcUri.parse "/word/document.xml"); Opc.close pkg)
                 handle ex => (Opc.close pkg; raise ex) end,
            isExpected = fn Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...} => true | _ => false
          }),
          ("4-mce-must-understand", fn () => BombHarness.expectReject {
            name = "4-mce-must-understand",
            run = fn () => OpcMce.preprocessDocument (OpcMce.defaultConfig [])
              (Xml.parse "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:u=\"urn:unknown\" mc:MustUnderstand=\"u\"/>"),
            isExpected = fn OpcMce.MceError {kind = OpcMce.MustUnderstandUnsupported _, ...} => true | _ => false
          }),
          ("5-cfb-fat-cycle-bomb", fn () => BombHarness.expectReject {
            name = "5-cfb-fat-cycle-bomb",
            run = fn () =>
              let val c = OpcCfb.openBytes (Word8Array.vector cycArr)
              in (OpcCfb.readStream (c, "Big"); OpcCfb.close c)
                 handle ex => (OpcCfb.close c; raise ex) end,
            isExpected = fn OpcCfb.CfbError {kind = OpcCfb.CycleDetected, ...} => true | _ => false
          }),
          ("6-offcrypto-spincount-dos", fn () => BombHarness.expectReject {
            name = "6-offcrypto-spincount-dos",
            run = fn () => OpcCrypto.decryptBytes {maxSpinCount = 100, maxOutputBytes = SOME (IntInf.fromInt 10000), verifyDataIntegrity = true}
              {container = agile, password = "p"},
            isExpected = fn OpcCrypto.CryptoError {kind = OpcCrypto.SpinCountExceeded, ...} => true | _ => false
          }),
          ("7-offcrypto-tampered-hmac", fn () => BombHarness.expectReject {
            name = "7-offcrypto-tampered-hmac",
            run = fn () => OpcCrypto.decryptBytes OpcCrypto.defaultDecryptOptions {container = agileTampered, password = "p"},
            isExpected = fn OpcCrypto.CryptoError {kind = OpcCrypto.IntegrityCheckFailed, ...} => true | _ => false
          }),
          ("8-opc-path-traversal", fn () => BombHarness.expectReject {
            name = "8-opc-path-traversal",
            run = fn () => OpcUri.resolveTarget {sourcePart = SOME (OpcUri.parse "/word/document.xml"), target = "../../../etc/passwd"},
            isExpected = fn OpcUri.InvalidPartName _ => true | _ => false
          }),
          ("9-corrupt-x509-der", fn () => BombHarness.expectReject {
            name = "9-corrupt-x509-der",
            run = fn () => OpcSig.parseCertDer (Word8Vector.fromList [0wx30, 0wx84, 0wxFF, 0wxFF, 0wxFF, 0wxFF]),
            isExpected = fn OpcSig.SigError _ => true | _ => false
          }),
          ("10-stream-10k-rows-in-16MiB", testStream10k),
          ("11-cfb-minifat-overflow", fn () => BombHarness.expectReject {
            name = "11-cfb-minifat-overflow",
            run = fn () => OpcCfb.openBytesWith tightCfbLim validSmallCfb,
            isExpected = fn OpcCfb.CfbError {kind = OpcCfb.LimitExceeded, ...} => true | _ => false
          }),
          ("12-cfb-fat-overflow", fn () => BombHarness.expectReject {
            name = "12-cfb-fat-overflow",
            run = fn () => OpcCfb.openBytesWith tightCfbLim (Word8Array.vector hugeFatArr),
            isExpected = fn OpcCfb.CfbError {kind = OpcCfb.LimitExceeded, ...} => true | _ => false
          }),
          ("13-formula-depth-cycle", testFormulaDepthAndCycle)
        ]
      }
    end
end

val () = OoxmlBombBound.run ()
