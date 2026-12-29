(* libraries: test/unit unicode color geom2d icc image jpeg tiff opentype pretty xml *)
(* PDF M9 Document & Page tests: page geometry, inherited /Pages tree, multi-stream
   /Contents concatenation, XMP /Metadata via lib/xml (uncompressed + PDF/A-4
   pdfaid + RDF attribute shorthand), /OutputIntents, doubly-linked /Outlines,
   /Link (URI & page) annotations, Tagged PDF /StructTreeRoot + /ParentTree,
   and multi-line / kerning / Form-XObject Unicode text extraction. *)
structure PdfDocumentTests =
struct
  val check = Expect.that

  fun testPageBoxesAndRotation () =
    let
      val d0 = Pdf.empty ()
      val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
      val (d2, p1) = Pdf.addBlankPage (d1, PdfPage.letter)
      val crop = {llx = 10.0, lly = 20.0, urx = 500.0, ury = 700.0}
      val d3 = Pdf.updatePage (d2, p0, fn p =>
        PdfPage.withRotation ~90 (PdfPage.withCropBox (SOME crop) p))
      val d4 = Pdf.updatePage (d3, p1, PdfPage.withMediaBox PdfPage.legal)
      val parsed = Pdf.parse (Pdf.write d4)
      val pg0 = Pdf.getPage (parsed, 0)
      val pg1 = Pdf.getPage (parsed, 1)
      val () = check ("page 0 mediaBox A4",
                      Real.abs (#urx (PdfPage.mediaBox pg0) - 595.28) < 1.0e~2)
      val () = check ("page 0 cropBox round-tripped",
                      case PdfPage.cropBox pg0 of
                        SOME b => Real.abs (#llx b - 10.0) < 1.0e~4 andalso Real.abs (#ury b - 700.0) < 1.0e~4
                      | NONE => false)
      val () = check ("page 0 rotation -90 normalized to 270", PdfPage.rotation pg0 = 270)
      val () = check ("page 1 mediaBox updated to Legal",
                      Real.abs (#ury (PdfPage.mediaBox pg1) - 1008.0) < 1.0e~2)
    in () end

  fun testInheritedPagesAndMultiContents () =
    let
      (* Build a COS tree where intermediate /Pages owns /MediaBox, /Rotate 90, /Resources,
         and leaf /Page has /Contents [c1Ref c2Ref] *)
      val st0 = PdfCos.emptyStore
      val (st1, catRef) = PdfCos.alloc (st0, PdfCos.Null)
      val (st2, rootPagesRef) = PdfCos.alloc (st1, PdfCos.Null)
      val (st3, midPagesRef) = PdfCos.alloc (st2, PdfCos.Null)
      val (st4, fRef) = PdfFont.embedIntoStore (st3, PdfFont.standard14Font PdfFont.Helvetica)
      val c1 = Byte.stringToBytes "BT /F1 12 Tf 72 720 Td (PartOne) Tj"
      val c2 = Byte.stringToBytes "0 -18 Td (PartTwo) Tj ET"
      val (st5, c1Ref) = PdfCos.alloc (st4, PdfCos.Stream {dict = [("Length", PdfCos.Int (Word8Vector.length c1))], rawData = c1})
      val (st6, c2Ref) = PdfCos.alloc (st5, PdfCos.Stream {dict = [("Length", PdfCos.Int (Word8Vector.length c2))], rawData = c2})
      val (st7, pageRef) = PdfCos.alloc (st6, PdfCos.Dict [
        ("Type", PdfCos.Name "Page"),
        ("Parent", PdfCos.Ref midPagesRef),
        ("Contents", PdfCos.Array (Vector.fromList [PdfCos.Ref c1Ref, PdfCos.Ref c2Ref]))
      ])
      val st8 = PdfCos.update (st7, midPagesRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Parent", PdfCos.Ref rootPagesRef),
        ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref pageRef])),
        ("Count", PdfCos.Int 1),
        ("MediaBox", PdfCos.Array (Vector.fromList [PdfCos.Int 0, PdfCos.Int 0, PdfCos.Int 400, PdfCos.Int 600])),
        ("Rotate", PdfCos.Int 90),
        ("Resources", PdfCos.Dict [("Font", PdfCos.Dict [("F1", PdfCos.Ref fRef)])])
      ])
      val st9 = PdfCos.update (st8, rootPagesRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref midPagesRef])),
        ("Count", PdfCos.Int 1)
      ])
      val st10 = PdfCos.update (st9, catRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref rootPagesRef)
      ])
      val doc0 = Pdf.withStore st10 (Pdf.empty ())
      val parsed = Pdf.parse (Pdf.write doc0)
      val pg = Pdf.getPage (parsed, 0)
      val () = check ("inherited MediaBox 400x600",
                      Real.abs (#urx (PdfPage.mediaBox pg) - 400.0) < 1.0e~4
                      andalso Real.abs (#ury (PdfPage.mediaBox pg) - 600.0) < 1.0e~4)
      val () = check ("inherited Rotate 90", PdfPage.rotation pg = 90)
      val () = check ("multi-stream /Contents concatenated & extracted",
                      Pdf.extractPageText (parsed, 0) = "PartOne\nPartTwo")
    in () end

  fun testXmpMetadataUncompressedAndAttrForm () =
    let
      val xmp : Pdf.xmp_info = {
        title = SOME ("Rune Report " ^ Utf8.implode [0x2014, 0x0020, 0x00E9]),
        authors = ["Alice", "Bob"],
        subject = SOME "PDF 2.0 Architecture",
        keywords = ["pdf", "sml", "pdfa4"],
        creatorTool = SOME "Rune PDF Engine",
        producer = SOME "Rune 1.0",
        createDate = SOME "2026-12-07T12:00:00Z",
        modifyDate = SOME "2026-12-07T13:00:00Z",
        pdfaPart = SOME (4, "")
      }
      val pkt = Pdf.buildXmpPacket xmp
      val pktStr = Byte.bytesToString pkt
      val () = check ("XMP starts with <?xpacket begin=", String.isPrefix "<?xpacket begin=" pktStr)
      val () = check ("XMP PDF/A-4 emits pdfaid:part 4 and pdfaid:rev 2020",
                      String.isSubstring "<pdfaid:part>4</pdfaid:part>" pktStr
                      andalso String.isSubstring "<pdfaid:rev>2020</pdfaid:rev>" pktStr)
      val () = check ("XMP round-trip exact equality", Pdf.parseXmpPacket pkt = xmp)

      (* Attach to document and ensure /Metadata stays UNCOMPRESSED even with compressStreams=true *)
      val (d1, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4)
      val d2 = Pdf.withXmpMetadata xmp d1
      val bytes = Pdf.write d2
      val () = check ("written PDF contains uncompressed <?xpacket",
                      String.isSubstring "<?xpacket" (Byte.bytesToString bytes))
      val parsed = Pdf.parse bytes
      val () = check ("parsed document xmpMetadata matches verbatim",
                      Pdf.xmpMetadata parsed = SOME xmp)

      (* Attribute shorthand RDF/XML parsing *)
      val attrXmp = Byte.stringToBytes (
        "<?xpacket begin=\"\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?>"
        ^ "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\">"
        ^ "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">"
        ^ "<rdf:Description rdf:about=\"\""
        ^ " xmlns:pdf=\"http://ns.adobe.com/pdf/1.3/\""
        ^ " xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\""
        ^ " xmlns:pdfaid=\"http://www.aiim.org/pdfa/ns/id/\""
        ^ " pdf:Producer=\"ExternalTool\" xmp:CreatorTool=\"Writer\" pdfaid:part=\"4\"/>"
        ^ "</rdf:RDF></x:xmpmeta><?xpacket end=\"r\"?>"
      )
      val attrParsed = Pdf.parseXmpPacket attrXmp
      val () = check ("attribute-form XMP parsed accurately",
                      #producer attrParsed = SOME "ExternalTool"
                      andalso #creatorTool attrParsed = SOME "Writer"
                      andalso #pdfaPart attrParsed = SOME (4, ""))
    in () end

  fun testOutputIntentsOutlinesLinksAndStructTree () =
    let
      val d0 = Pdf.empty ()
      val (d1, fName) = Pdf.addFont (d0, "F1", PdfFont.standard14Font PdfFont.Helvetica)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
      val (d3, p1) = Pdf.addBlankPage (d2, PdfPage.a4)

      val d4 = Pdf.updatePage (d3, p0, fn pg =>
        let
          val pWithOps = PdfPage.withContents [
            PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
            PdfContent.BeginText,
            PdfContent.SetFont (fName, 14.0),
            PdfContent.MoveText (72.0, 750.0),
            PdfContent.ShowText (Byte.stringToBytes "Chapter 1"),
            PdfContent.EndText,
            PdfContent.EndMarked
          ] pg
        in
          PdfPage.withAnnotations [
            PdfPage.LinkUri {
              rect = {llx = 72.0, lly = 730.0, urx = 200.0, ury = 760.0},
              uri = "https://example.org/rune"
            },
            PdfPage.LinkPage {
              rect = {llx = 72.0, lly = 700.0, urx = 200.0, ury = 720.0},
              targetPage = 1,
              targetY = SOME 750.0
            }
          ] pWithOps
        end)

      val d5 = Pdf.withOutputIntents [{
        subtype = "GTS_PDFA1",
        outputConditionIdentifier = "sRGB",
        info = "sRGB IEC61966-2-1",
        registryName = SOME "http://www.color.org",
        destOutputProfile = Icc.srgbProfile ()
      }] d4

      val d6 = Pdf.withOutlines [
        Pdf.OutlineItem {
          title = "Part 1",
          targetPage = 0,
          targetY = SOME 800.0,
          openByDefault = true,
          children = [
            Pdf.OutlineItem {
              title = "Section 1.1",
              targetPage = 0,
              targetY = SOME 750.0,
              openByDefault = true,
              children = []
            },
            Pdf.OutlineItem {
              title = "Section 1.2",
              targetPage = 1,
              targetY = NONE,
              openByDefault = false,
              children = []
            }
          ]
        },
        Pdf.OutlineItem {
          title = "Appendix",
          targetPage = 1,
          targetY = SOME 700.0,
          openByDefault = false,
          children = []
        }
      ] d5

      val d7 = Pdf.withStructTree (Pdf.StructElem {
        role = "Document",
        lang = SOME "en-US",
        altText = NONE,
        pageIndex = NONE,
        mcid = NONE,
        children = [
          Pdf.StructElem {
            role = "P",
            lang = NONE,
            altText = SOME "Chapter 1 heading",
            pageIndex = SOME 0,
            mcid = SOME 0,
            children = []
          }
        ]
      }) d6

      val parsed = Pdf.parse (Pdf.write d7)
      val anns = PdfPage.annotations (Pdf.getPage (parsed, 0))
      val () = check ("2 annotations round-tripped", List.length anns = 2)
      val () = check ("LinkUri round-tripped",
                      case anns of
                        PdfPage.LinkUri {uri, ...} :: _ => uri = "https://example.org/rune"
                      | _ => false)
      val () = check ("LinkPage round-tripped with targetPage=1 and targetY=750",
                      case anns of
                        _ :: PdfPage.LinkPage {targetPage, targetY = SOME y, ...} :: _ =>
                          targetPage = 1 andalso Real.abs (y - 750.0) < 1.0e~4
                      | _ => false)

      val st = Pdf.store parsed
      val catDict = case PdfCos.lookup (st, Pdf.catalogRef parsed) of SOME (PdfCos.Dict d) => d | _ => []
      val () = check ("Catalog has /OutputIntents", Option.isSome (PdfCos.dictGet (catDict, "OutputIntents")))
      val () = check ("Catalog has /Outlines with /First and /Last",
                      case PdfCos.dictGet (catDict, "Outlines") of
                        SOME oObj =>
                          (case PdfCos.resolve (st, oObj) of
                             PdfCos.Dict od =>
                               Option.isSome (PdfCos.dictGet (od, "First"))
                               andalso Option.isSome (PdfCos.dictGet (od, "Last"))
                               andalso PdfCos.asInt (getOpt (PdfCos.dictGet (od, "Count"), PdfCos.Null)) = SOME 4
                           | _ => false)
                      | NONE => false)
      val () = check ("Catalog has /StructTreeRoot and /MarkInfo << /Marked true >>",
                      Option.isSome (PdfCos.dictGet (catDict, "StructTreeRoot"))
                      andalso (case PdfCos.dictGet (catDict, "MarkInfo") of
                                 SOME (PdfCos.Dict md) =>
                                   (case PdfCos.dictGet (md, "Marked") of
                                      SOME (PdfCos.Bool true) => true
                                    | _ => false)
                               | _ => false))
    in () end

  fun testTextExtractionFeatures () =
    let
      val d0 = Pdf.empty ()
      val (d1, fName) = Pdf.addFont (d0, "F1", PdfFont.standard14Font PdfFont.Helvetica)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.letter)
      val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
        PdfContent.BeginText,
        PdfContent.SetFont (fName, 12.0),
        PdfContent.SetLeading 16.0,
        PdfContent.MoveText (72.0, 720.0),
        PdfContent.ShowTextAdjusted [
          PdfContent.TjText (Byte.stringToBytes "AV"),
          PdfContent.TjAdjust 40.0,
          PdfContent.TjText (Byte.stringToBytes "A"),
          PdfContent.TjAdjust ~250.0,
          PdfContent.TjText (Byte.stringToBytes "World")
        ],
        PdfContent.NextLineShowText (Byte.stringToBytes "Second Line"),
        PdfContent.EndText
      ])
      val () = check ("TJ kerning vs word-space + NextLineShowText extracted accurately",
                      Pdf.extractPageText (d3, p0) = "AVA World\nSecond Line")
    in () end

  fun testFileIoToPrettyAndWrapXmp () =
    let
      val tmpPath = OS.FileSys.tmpName ()
      val (d1, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4)
      val d2 = Pdf.withXmpMetadata {
        title = SOME "FileIO PDF", authors = ["Rune"], subject = NONE, keywords = ["pdf"],
        creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE, pdfaPart = NONE
      } d1
      val () = Pdf.writeAtomic (tmpPath, d2)
      val d3 = Pdf.openFile tmpPath
      val () = (OS.FileSys.remove tmpPath) handle OS.SysErr _ => ()
      val summary = Pretty.render 80 (Pdf.toPretty d3)
      val rdfNs = XmlBuild.ns {prefix = SOME "rdf", uri = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"}
      val pkt = Byte.bytesToString (Pdf.wrapXmpPacket (#el rdfNs "RDF" [#decl rdfNs] []))
    in
      check ("Pdf.writeAtomic + openFile roundtrip",
             Pdf.pageCount d3 = 1 andalso #title (Option.valOf (Pdf.xmpMetadata d3)) = SOME "FileIO PDF");
      check ("Pdf.toPretty includes version and page count",
             String.isSubstring "PDF 2.0" summary andalso String.isSubstring "1 page" summary);
      check ("Pdf.wrapXmpPacket emits xpacket wrapper",
             String.isSubstring "<?xpacket begin=" pkt andalso String.isSubstring "<?xpacket end=\"w\"?>" pkt)
    end

  fun testGStateTextMatrixAndInheritedResName () =
    let
      (* 1. q/Q font save/restore and scaled Tm + Td math in extractPageText *)
      val d0 = Pdf.empty ()
      val (d1, fHelv) = Pdf.addFont (d0, "FH", PdfFont.standard14Font PdfFont.Helvetica)
      val (d2, fSym) = Pdf.addFont (d1, "FS", PdfFont.standard14Font PdfFont.Symbol)
      val (d3, p0) = Pdf.addBlankPage (d2, PdfPage.a4)
      val d4 = Pdf.updatePage (d3, p0, PdfPage.withContents [
        PdfContent.BeginText,
        PdfContent.SetFont (fHelv, 10.0),
        PdfContent.SetTextMatrix {a = 2.0, b = 0.0, c = 0.0, d = 2.0, e = 72.0, f = 720.0},
        PdfContent.ShowText (Byte.stringToBytes "Outer"),
        PdfContent.Save,
        PdfContent.SetFont (fSym, 10.0),
        PdfContent.MoveText (0.0, ~14.0),
        PdfContent.ShowText (Byte.stringToBytes "A"), (* Symbol 'A' -> Greek Alpha U+0391 *)
        PdfContent.Restore,
        PdfContent.MoveText (0.0, ~14.0),
        PdfContent.ShowText (Byte.stringToBytes "A"), (* Restored Helvetica 'A' *)
        PdfContent.EndText
      ])
      val extracted = Pdf.extractPageText (d4, p0)
      val expected = "Outer\n" ^ Utf8.encode 0x0391 ^ "\nA"
      val () = check ("q/Q font state & scaled Tm+Td extracted accurately",
                      extracted = expected)

      (* 2. addFont avoids colliding with inherited /Resources /F1 *)
      val st0 = PdfCos.emptyStore
      val (st1, catRef) = PdfCos.alloc (st0, PdfCos.Null)
      val (st2, pagesRef) = PdfCos.alloc (st1, PdfCos.Null)
      val (st3, fRef) = PdfFont.embedIntoStore (st2, PdfFont.standard14Font PdfFont.Helvetica)
      val (st4, pgRef) = PdfCos.alloc (st3, PdfCos.Dict [
        ("Type", PdfCos.Name "Page"),
        ("Parent", PdfCos.Ref pagesRef)
      ])
      val st5 = PdfCos.update (st4, pagesRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref pgRef])),
        ("Count", PdfCos.Int 1),
        ("MediaBox", PdfCos.Array (Vector.fromList [PdfCos.Int 0, PdfCos.Int 0, PdfCos.Int 612, PdfCos.Int 792])),
        ("Resources", PdfCos.Dict [("Font", PdfCos.Dict [("F1", PdfCos.Ref fRef)])])
      ])
      val st6 = PdfCos.update (st5, catRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref pagesRef)
      ])
      val parsedInh = Pdf.parse (Pdf.write (Pdf.withStore st6 (Pdf.empty ())))
      val (_, pickedName) = Pdf.addFont (parsedInh, "F1", PdfFont.standard14Font PdfFont.Courier)
      val () = check ("addFont avoids colliding with inherited /F1 resource name",
                      pickedName <> "F1")
    in () end

  val tests =
    Test.describe "pdf/document"
      [Test.it "page-boxes-and-rotation" testPageBoxesAndRotation,
       Test.it "inherited-pages-and-multi-contents" testInheritedPagesAndMultiContents,
       Test.it "xmp-uncompressed-and-attr-form" testXmpMetadataUncompressedAndAttrForm,
       Test.it "output-intents-outlines-links-structtree" testOutputIntentsOutlinesLinksAndStructTree,
       Test.it "text-extraction-features" testTextExtractionFeatures,
       Test.it "file-io-pretty-and-xmp-wrapper" testFileIoToPrettyAndWrapXmp,
       Test.it "gstate-textmatrix-and-inherited-res-name" testGStateTextMatrixAndInheritedResName]
end

structure PdfDocumentTestsMain =
  Main (struct val name = "pdf/document" val tests = PdfDocumentTests.tests end)
val () = PdfDocumentTestsMain.main ()
