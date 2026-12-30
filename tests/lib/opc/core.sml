(* libraries: test/unit binary xml calendar zip *)
(* Unit tests for OpcUri, OpcMce (tree & stream parity), OpcProps, Flat OPC,
   Annex C interleaved pieces, surgical raw-copy editor, and DOCTYPE rejection. *)
structure OpcCoreTests =
struct
  val check = Expect.that

  fun testUri () =
    let
      val p1 = OpcUri.parse "/word/document.xml"
      val p2 = OpcUri.parse "/Word/Document.XML"
      val p3 = OpcUri.parse "/word/caf%c3%a9.xml"
      val rel = OpcUri.resolveTarget {sourcePart = SOME p1, target = "../docProps/core.xml"}
      val relBack = OpcUri.relativeTarget {sourcePart = SOME p1, targetPart = rel}
      val piece0 = OpcUri.parsePiece "word/document.xml/[0].piece"
      val piece1 = OpcUri.parsePiece "word/document.xml/[1].last.piece"
      val shadows = OpcUri.checkPrefixShadowing [OpcUri.parse "/a", OpcUri.parse "/a/b.xml", OpcUri.parse "/c.xml"]
      val shadowsWithDot =
        OpcUri.checkPrefixShadowing [
          OpcUri.parse "/a", OpcUri.parse "/a-1", OpcUri.parse "/a.xml", OpcUri.parse "/a/b.xml"
        ]
      val badRoot = (ignore (OpcUri.resolveTarget {sourcePart = SOME p1, target = "../../escape.xml"}); false)
                    handle OpcUri.InvalidPartName _ => true
      val badPctDot = (ignore (OpcUri.resolveTarget {sourcePart = SOME p1, target = "%2e%2e/%2e%2e/escape.xml"}); false)
                      handle OpcUri.InvalidPartName _ => true
      val badPctPart = (ignore (OpcUri.parse "/word/%2e%2e/doc.xml"); false)
                       handle OpcUri.InvalidPartName _ => true
      val badNulPct = (ignore (OpcUri.parse "/word/a%00b.xml"); false)
                      handle OpcUri.InvalidPartName _ => true
      val badBackslash = (ignore (OpcUri.resolveTarget {sourcePart = SOME p1, target = "..\\docProps\\core.xml"}); false)
                         handle OpcUri.InvalidPartName _ => true
      val badDoubleSlash = (ignore (OpcUri.resolveTarget {sourcePart = SOME p1, target = "//evil.com/x.xml"}); false)
                           handle OpcUri.InvalidPartName _ => true
      val badScheme = (ignore (OpcUri.resolveTarget {sourcePart = SOME p1, target = "http:evil.xml"}); false)
                      handle OpcUri.InvalidPartName _ => true
      val badFragOnly = (ignore (OpcUri.resolveTarget {sourcePart = SOME p1, target = "#frag"}); false)
                        handle OpcUri.InvalidPartName _ => true
      val badDot = (ignore (OpcUri.parse "/word/foo./bar.xml"); false)
                   handle OpcUri.InvalidPartName _ => true
      val badPieceLeadingSlash = not (isSome (OpcUri.parsePiece "/word/document.xml/[0].piece"))
      val badPieceBackslash = not (isSome (OpcUri.parsePiece "word\\document.xml\\[0].piece"))
      val badPieceOverflow = not (isSome (OpcUri.parsePiece "word/document.xml/[999999999999999999999999999].piece"))
      val badPieceLeadingZero = not (isSome (OpcUri.parsePiece "word/document.xml/[00].piece"))
      val badNestedRels = not (OpcUri.isRelsPart (OpcUri.parse "/_rels/sub/foo.rels"))
                          andalso not (OpcUri.isRelsPart (OpcUri.parse "/word/_rels/.rels"))
    in
      check ("case-insensitive OPC equality", OpcUri.equal (p1, p2));
      check ("percent hex uppercase", OpcUri.toString p3 = "/word/caf%C3%A9.xml");
      check ("relsPartFor", OpcUri.toString (OpcUri.relsPartFor p1) = "/word/_rels/document.xml.rels");
      check ("resolveTarget", OpcUri.toString rel = "/docProps/core.xml");
      check ("relativeTarget", relBack = "../docProps/core.xml");
      check ("Annex C piece 0", case piece0 of SOME {index = 0, isLast = false, part} => OpcUri.equal (part, p1) | _ => false);
      check ("Annex C last piece", case piece1 of SOME {index = 1, isLast = true, part} => OpcUri.equal (part, p1) | _ => false);
      check ("prefix shadowing caught", length shadows = 1);
      check ("prefix shadowing caught despite intervening .xml and -1", length shadowsWithDot = 1);
      check ("escape above root rejected", badRoot);
      check ("percent-encoded traversal rejected in resolveTarget & parse", badPctDot andalso badPctPart);
      check ("percent-encoded NUL rejected", badNulPct);
      check ("backslash rejected in resolveTarget", badBackslash);
      check ("double slash rejected in resolveTarget", badDoubleSlash);
      check ("URI scheme & fragment-only rejected in resolveTarget", badScheme andalso badFragOnly);
      check ("trailing dot segment rejected", badDot);
      check ("parsePiece rejects leading slash, backslash, overflow, leading zero",
             badPieceLeadingSlash andalso badPieceBackslash andalso badPieceOverflow andalso badPieceLeadingZero);
      check ("isRelsPart rejects nested _rels/sub and non-root .rels", badNestedRels)
    end

  fun testMceTreeAndStream () =
    let
      val src =
        "<root xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" " ^
        "xmlns:v1=\"urn:v1\" xmlns:v2=\"urn:v2\" mc:Ignorable=\"v1 v2\" mc:ProcessContent=\"v1:wrap\">" ^
        "<v2:drop>gone</v2:drop>" ^
        "<v1:wrap><keep v2:ignAttr=\"no\" a=\"1\">ok</keep></v1:wrap>" ^
        "<mc:AlternateContent>" ^
        "  <mc:Choice Requires=\"v2\"><chosenV2/></mc:Choice>" ^
        "  <mc:Fallback><fallback/></mc:Fallback>" ^
        "</mc:AlternateContent>" ^
        "</root>"
      val doc = Xml.parse src
      val cfgEmpty = OpcMce.defaultConfig []
      val cfgV2 = OpcMce.defaultConfig ["urn:v2"]
      val outEmpty = OpcMce.preprocessDocument cfgEmpty doc
      val outV2 = OpcMce.preprocessDocument cfgV2 doc

      (* Streaming MCE parity check *)
      val sr = OpcMce.filterStream cfgEmpty (XmlStream.fromString XmlConfig.default src)
      val streamedNames =
        List.rev (OpcMce.foldStream (fn (XmlStream.StartElement {name, ...}, _, acc) => #localName name :: acc | (_, _, acc) => acc) [] sr)

      val mustFailDoc = Xml.parse
        "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:x=\"urn:req\" mc:MustUnderstand=\"x\"/>"
      val mustRejected =
        (ignore (OpcMce.preprocessDocument cfgEmpty mustFailDoc); false)
        handle OpcMce.MceError {kind = OpcMce.MustUnderstandUnsupported "urn:req", ...} => true

      val noChoiceSrc =
        "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\"><mc:AlternateContent><mc:Fallback><a/></mc:Fallback></mc:AlternateContent></r>"
      val noChoiceTreeRej =
        (ignore (OpcMce.preprocessDocument cfgEmpty (Xml.parse noChoiceSrc)); false)
        handle OpcMce.MceError {kind = OpcMce.InvalidAlternateContent, ...} => true
      val noChoiceStreamRej =
        (ignore (OpcMce.foldStream (fn (_, _, n) => n + 1) 0 (OpcMce.filterStream cfgEmpty (XmlStream.fromString XmlConfig.default noChoiceSrc))); false)
        handle OpcMce.MceError {kind = OpcMce.InvalidAlternateContent, ...} => true

      val choiceAfterFbSrc =
        "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:v2=\"urn:v2\">" ^
        "<mc:AlternateContent><mc:Fallback><f/></mc:Fallback><mc:Choice Requires=\"v2\"><c/></mc:Choice></mc:AlternateContent></r>"
      val afterFbTreeRej =
        (ignore (OpcMce.preprocessDocument cfgV2 (Xml.parse choiceAfterFbSrc)); false)
        handle OpcMce.MceError {kind = OpcMce.InvalidAlternateContent, ...} => true
      val afterFbStreamRej =
        (ignore (OpcMce.foldStream (fn (_, _, n) => n + 1) 0 (OpcMce.filterStream cfgV2 (XmlStream.fromString XmlConfig.default choiceAfterFbSrc))); false)
        handle OpcMce.MceError {kind = OpcMce.InvalidAlternateContent, ...} => true
    in
      check ("MCE drops v2:drop, unwraps v1:wrap, strips ignAttr, selects Fallback",
             List.map (fn e => #localName (#name e)) (Xml.childElements (#root outEmpty)) = ["keep", "fallback"]
             andalso Xml.attrVal (List.hd (Xml.childElements (#root outEmpty)), "a") = SOME "1"
             andalso Xml.attrValQ (List.hd (Xml.childElements (#root outEmpty)), {uri = SOME "urn:v2", localName = "ignAttr"}) = NONE);
      check ("MCE selects Choice when v2 understood",
             List.exists (fn e => #localName (#name e) = "chosenV2") (Xml.childElements (#root outV2)));
      check ("MCE streaming matches tree elements", streamedNames = ["root", "keep", "fallback"]);
      check ("mc:MustUnderstand rejects unknown namespace", mustRejected);
      check ("MCE rejects AlternateContent without Choice (tree & stream)", noChoiceTreeRej andalso noChoiceStreamRej);
      check ("MCE rejects Choice after Fallback (tree & stream)", afterFbTreeRej andalso afterFbStreamRej)
    end

  fun testOpcInterleaveFlatAndSurgical () =
    let
      val ed = Opc.emptyEditor ()
      val docPn = OpcUri.parse "/word/document.xml"
      val binPn = OpcUri.parse "/word/media/blob.bin"
      val origBin = Word8Vector.tabulate (1000, fn i => Word8.fromInt ((i * 37 + 11) mod 256))
      val () = Opc.setPartXml ed {
        name = docPn,
        contentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml",
        doc = Xml.parse "<doc><p>Hello OPC</p></doc>"
      }
      val () = Opc.setPartBytes ed {name = binPn, contentType = "application/octet-stream", data = origBin}
      val rId = Opc.addPackageRel ed {
        relType = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument",
        target = "word/document.xml",
        targetMode = Opc.Internal
      }
      val () = Opc.setCoreProperties ed {
        category = SOME "Spec", contentStatus = NONE, created = SOME DateTime.unixEpochInstant,
        creator = SOME "Rune", description = NONE, identifier = NONE, keywords = SOME "ooxml",
        language = SOME "en-US", lastModifiedBy = SOME "Rune", lastPrinted = NONE,
        modified = SOME DateTime.unixEpochInstant, revision = SOME "1", subject = NONE,
        title = SOME "Test OPC", version = NONE
      }
      val () = Opc.setCustomProperties ed [
        {fmtid = OpcProps.defaultCustomFmtid, pid = 2, name = "Build", value = OpcProps.VtI4 (IntInf.fromInt 42)},
        {fmtid = OpcProps.defaultCustomFmtid, pid = 3, name = "Verified", value = OpcProps.VtBool true}
      ]
      val pkgBytes = Opc.commitToBytes Opc.reproducibleWriteOptions ed
      val pkg = Opc.openBytes pkgBytes

      (* Annex C interleaved piece write & transparent reassembly *)
      val interOpts = {
        zipOptions = Zip.reproducibleWriteOptions,
        xmlWriteConfig = #xmlWriteConfig Opc.defaultWriteOptions,
        stripSignaturesOnEdit = true,
        interleaveChunkBytes = SOME 250
      }
      val interBytes = Opc.commitToBytes interOpts ed
      val interPkg = Opc.openBytes interBytes
      val interBinInfo = List.find (fn p => OpcUri.equal (#name p, binPn)) (Opc.parts interPkg)

      (* Flat OPC bidirectional roundtrip *)
      val flatXml = Opc.toFlatOpc pkg
      val fromFlat = Opc.fromFlatOpc flatXml

      (* Surgical update preserves untouched binary entry compressed stream raw *)
      val zBefore = Zip.openBytes pkgBytes
      val rawCompBefore = Zip.readRawCompressed (zBefore, Option.valOf (Zip.find (zBefore, "word/media/blob.bin")))
      val () = Zip.close zBefore

      val ed2 = Opc.editBytes pkgBytes
      val () = Opc.setPartXml ed2 {
        name = docPn,
        contentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml",
        doc = Xml.parse "<doc><p>Updated OPC</p></doc>"
      }
      val pkgBytes2 = Opc.commitToBytes Opc.defaultWriteOptions ed2
      val () = Opc.closeEditor ed2
      val zAfter = Zip.openBytes pkgBytes2
      val rawCompAfter = Zip.readRawCompressed (zAfter, Option.valOf (Zip.find (zAfter, "word/media/blob.bin")))
      val () = Zip.close zAfter
      val pkg2 = Opc.openBytes pkgBytes2

      (* DOCTYPE / XXE prohibition check *)
      val badEd = Opc.emptyEditor ()
      val () = Opc.setPartBytes badEd {
        name = OpcUri.parse "/x.xml",
        contentType = "application/xml",
        data = Byte.stringToBytes "<!DOCTYPE x [<!ENTITY a \"b\">]><x/>"
      }
      val badPkg = Opc.openBytes (Opc.commitToBytes Opc.defaultWriteOptions badEd)
      val doctypeBlocked =
        (ignore (Opc.readPartXml (badPkg, OpcUri.parse "/x.xml")); false)
        handle Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...} => true
      val streamDoctypeBlocked =
        (ignore (Opc.streamPartXml (badPkg, OpcUri.parse "/x.xml")); false)
        handle Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...} => true
    in
      check ("package rel allocated rId1", rId = "rId1");
      check ("validate zero issues", null (Opc.validate pkg));
      check ("core properties roundtrip",
             case Opc.coreProperties pkg of SOME c => #title c = SOME "Test OPC" andalso #creator c = SOME "Rune" | NONE => false);
      check ("custom properties roundtrip", length (Opc.customProperties pkg) = 2);
      check ("interleaved part reassembled byte-exact",
             Opc.readPartBytes (interPkg, binPn) = origBin
             andalso (case interBinInfo of SOME p => #isInterleaved p | NONE => false));
      check ("Flat OPC roundtrip preserves XML & binary parts",
             Opc.readPartBytes (fromFlat, binPn) = origBin
             andalso Xml.textContent (#root (Opc.readPartXml (fromFlat, docPn))) = "Hello OPC");
      check ("surgical edit copies untouched compressed media raw", rawCompBefore = rawCompAfter);
      check ("surgical edit updates document.xml",
             Xml.textContent (#root (Opc.readPartXml (pkg2, docPn))) = "Updated OPC");
      check ("ISO/IEC 29500-2 section 9.1.4 forbids DOCTYPE (tree & stream)", doctypeBlocked andalso streamDoctypeBlocked);
      Opc.close pkg; Opc.close interPkg; Opc.close pkg2; Opc.close badPkg
    end

  fun testOpcSecurityHardening () =
    let
      val ctValid = Byte.stringToBytes
        "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/><Default Extension=\"bin\" ContentType=\"application/octet-stream\"/></Types>"

      (* 1. Case-insensitive part collision must be rejected *)
      val dupCaseZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml", data = ctValid},
        {header = Zip.makeEntryHeader "word/document.xml", data = Byte.stringToBytes "<a/>"},
        {header = Zip.makeEntryHeader "Word/Document.XML", data = Byte.stringToBytes "<b/>"}
      ]
      val dupCaseRej =
        (ignore (Opc.openBytes dupCaseZip); false)
        handle Opc.OpcError {kind = Opc.ZipError Zip.DuplicateEntry, ...} => true

      (* 2. Duplicate [Content_Types].xml (case-variant) must be rejected *)
      val dupCtZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml", data = ctValid},
        {header = Zip.makeEntryHeader "[content_types].xml", data = ctValid}
      ]
      val dupCtRej =
        (ignore (Opc.openBytes dupCtZip); false)
        handle Opc.OpcError {kind = Opc.ZipError Zip.DuplicateEntry, ...} => true

      (* 3. Duplicate <Default> or <Override> in [Content_Types].xml rejected *)
      val dupDefaultZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml",
         data = Byte.stringToBytes
           "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/><Default Extension=\"XML\" ContentType=\"text/plain\"/></Types>"}
      ]
      val dupDefaultRej =
        (ignore (Opc.openBytes dupDefaultZip); false)
        handle Opc.OpcError {kind = Opc.CorruptContentTypes, ...} => true

      (* 4. Annex C piece gap / missing terminator rejected *)
      val badPieceZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml", data = ctValid},
        {header = Zip.makeEntryHeader "a.bin/[0].piece", data = Byte.stringToBytes "abc"},
        {header = Zip.makeEntryHeader "a.bin/[2].last.piece", data = Byte.stringToBytes "def"}
      ]
      val badPieceRej =
        (ignore (Opc.openBytes badPieceZip); false)
        handle Opc.OpcError {kind = Opc.NotAnOpcPackage, ...} => true

      (* 5. Interleaved piece combined size cap enforced *)
      val bigPieceZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "[Content_Types].xml", data = ctValid},
        {header = Zip.makeEntryHeader "a.bin/[0].piece", data = Word8Vector.tabulate (1000, fn _ => 0wx41)},
        {header = Zip.makeEntryHeader "a.bin/[1].last.piece", data = Word8Vector.tabulate (1000, fn _ => 0wx42)}
      ]
      val tinyLimits : Zip.limits = {
        maxEntries = SOME 100,
        maxEntryUncompressed = SOME (IntInf.fromInt 1500),
        maxTotalUncompressed = SOME (IntInf.fromInt 10000),
        maxCompressionRatio = SOME 1000,
        ratioMinBytes = IntInf.fromInt 1024,
        maxLzmaDictBytes = SOME 65536,
        maxZstdWindowBytes = SOME (IntInf.fromInt 65536),
        maxExtraBytes = 4096,
        maxCommentBytes = 4096,
        allowOverlappingEntries = false,
        allowDuplicateNames = false,
        allowPrefixBytes = false,
        allowTrailingBytes = false,
        checkLocalCentralConsistency = true,
        iso21320Only = true
      }
      val tinyOpts : Opc.read_options = {
        zipLimits = tinyLimits,
        xmlConfig = XmlConfig.default,
        forbidDoctype = true,
        decryptOptions = OpcCrypto.defaultDecryptOptions
      }
      val pieceCapRej =
        let val p = Opc.openBytesWith tinyOpts bigPieceZip
        in
          ((ignore (Opc.readPartBytes (p, OpcUri.parse "/a.bin")); Opc.close p; false)
           handle Opc.OpcError {kind = Opc.SecurityLimitExceeded, ...} => (Opc.close p; true))
        end

      (* 6. Flat OPC rejects invalid base64, duplicate parts, and prefix shadowing *)
      val flatBadB64 =
        (ignore (Opc.fromFlatOpc (Xml.parse
           "<pkg:package xmlns:pkg=\"http://schemas.microsoft.com/office/2006/xmlPackage\"><pkg:part pkg:name=\"/x.bin\" pkg:contentType=\"application/octet-stream\"><pkg:binaryData>!!!notbase64!!!</pkg:binaryData></pkg:part></pkg:package>"));
         false)
        handle Opc.OpcError {kind = Opc.NotAnOpcPackage, ...} => true
      val flatShadow =
        (ignore (Opc.fromFlatOpc (Xml.parse
           "<pkg:package xmlns:pkg=\"http://schemas.microsoft.com/office/2006/xmlPackage\"><pkg:part pkg:name=\"/a\" pkg:contentType=\"text/plain\"><pkg:binaryData>QQ==</pkg:binaryData></pkg:part><pkg:part pkg:name=\"/a/b\" pkg:contentType=\"text/plain\"><pkg:binaryData>Qg==</pkg:binaryData></pkg:part></pkg:package>"));
         false)
        handle Opc.OpcError {kind = Opc.PrefixShadowing _, ...} => true

      (* 7. OpcProps VtVector roundtrip & overflowing integer safety *)
      val vecProps = [{
        fmtid = OpcProps.defaultCustomFmtid, pid = 2, name = "Tags",
        value = OpcProps.VtVector [OpcProps.VtLpwstr "a", OpcProps.VtI4 (IntInf.fromInt 7)]
      }]
      val vecRt = OpcProps.parseCustom (OpcProps.writeCustom vecProps)
      val vecOk =
        case vecRt of
          [{value = OpcProps.VtVector [OpcProps.VtLpwstr "a", OpcProps.VtI4 n], ...}] => n = IntInf.fromInt 7
        | _ => false
      val ovApp = OpcProps.parseApp (Xml.parse
        "<Properties xmlns=\"http://schemas.openxmlformats.org/officeDocument/2006/extended-properties\"><Pages>99999999999999999999999999999</Pages></Properties>")
    in
      check ("case-insensitive part collision rejected", dupCaseRej);
      check ("duplicate [Content_Types].xml rejected", dupCtRej);
      check ("duplicate <Default> extension rejected", dupDefaultRej);
      check ("Annex C piece gap rejected", badPieceRej);
      check ("interleaved piece combined size limit enforced", pieceCapRej);
      check ("Flat OPC invalid base64 rejected", flatBadB64);
      check ("Flat OPC prefix shadowing rejected", flatShadow);
      check ("OpcProps VtVector roundtrip", vecOk);
      check ("OpcProps overflowing integer yields NONE instead of Overflow", #pages ovApp = NONE)
    end

  val tests =
    Test.describe "opc/core" [
      Test.it "uri-and-pieces" testUri,
      Test.it "mce-tree-and-stream" testMceTreeAndStream,
      Test.it "opc-interleave-flat-surgical" testOpcInterleaveFlatAndSurgical,
      Test.it "opc-security-hardening" testOpcSecurityHardening
    ]
end

structure OpcCoreMain = Main (struct val name = "opc/core" val tests = OpcCoreTests.tests end)
val () = OpcCoreMain.main ()
