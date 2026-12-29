(* libraries: test/unit unicode compress color geom2d icc image opentype *)
(* PDF M10 Static Validation tests across ProfilePdf1_7, ProfilePdf2_0, and
   ProfilePdfA4: version checks, deprecated /Info & /ProcSet warnings, XMP
   /Metadata + pdfaid:part = 4 + uncompressed check, /OutputIntents ICC check,
   font embedding check, untagged device-color check, forbidden /LZWDecode
   filter check, MediaBox/Rotate/Count/dangling-ref structural checks. *)
structure PdfValidateTests =
struct
  val check = Expect.that

  fun hasCode (diags : PdfValidate.diagnostic list, target : string) : bool =
    List.exists (fn d => #code d = target) diags

  fun hasErrorCode (diags : PdfValidate.diagnostic list, target : string) : bool =
    List.exists (fn d => #code d = target andalso #severity d = PdfValidate.SeverityError) diags

  fun hasWarningCode (diags : PdfValidate.diagnostic list, target : string) : bool =
    List.exists (fn d => #code d = target andalso #severity d = PdfValidate.SeverityWarning) diags

  fun makeEmbeddedFont () : OpenType.font =
    let
      val sq = [[
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (500.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (500.0, 0.0), Geom2d.pt (500.0, 650.0)),
        Geom2d.SegLine (Geom2d.pt (500.0, 650.0), Geom2d.pt (50.0, 650.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 650.0), Geom2d.pt (50.0, 0.0))
      ]]
    in
      OpenTypeOutline.createTrueType {
        familyName = "PdfA4Test",
        styleName = "Regular",
        postScriptName = "PdfA4Test-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 100,
        glyphs = [
          {name = "A", codepoints = [0x41], advanceWidth = 600, lsb = 50, contours = sq},
          {name = "B", codepoints = [0x42], advanceWidth = 600, lsb = 50, contours = sq}
        ]
      }
    end

  fun makeCompliantPdfA4Doc () : Pdf.document =
    let
      val d0 = Pdf.empty ()
      val fh = PdfFont.fromOpenType (makeEmbeddedFont ())
      val (d1, fName) = Pdf.addFont (d0, "F1", fh)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
      val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
        PdfContent.SetFillRgb (0.1, 0.2, 0.3),
        PdfContent.BeginText,
        PdfContent.SetFont (fName, 12.0),
        PdfContent.MoveText (72.0, 720.0),
        PdfContent.ShowText (PdfFont.encodeUtf8 (fh, "AB")),
        PdfContent.EndText
      ])
      val d4 = Pdf.withXmpMetadata {
        title = SOME "Compliant PDF/A-4",
        authors = ["Rune"],
        subject = NONE,
        keywords = [],
        creatorTool = SOME "Rune",
        producer = SOME "Rune",
        createDate = NONE,
        modifyDate = NONE,
        pdfaPart = SOME (4, "")
      } d3
      val d5 = Pdf.withOutputIntents [{
        subtype = "GTS_PDFA1",
        outputConditionIdentifier = "sRGB",
        info = "sRGB IEC61966-2-1",
        registryName = SOME "http://www.color.org",
        destOutputProfile = Icc.srgbProfile ()
      }] d4
    in
      d5
    end

  fun testValidProfilesAndVersions () =
    let
      val d20 = makeCompliantPdfA4Doc ()
      val () = check ("PDF/A-4 doc passes ProfilePdfA4",
                      PdfValidate.isValid PdfValidate.ProfilePdfA4 d20
                      andalso List.null (PdfValidate.validate PdfValidate.ProfilePdfA4 d20))
      val () = check ("PDF/A-4 doc passes ProfilePdf2_0",
                      PdfValidate.isValid PdfValidate.ProfilePdf2_0 d20)
      val () = check ("PDF/A-4 round-tripped through Pdf.write/parse still passes ProfilePdfA4",
                      PdfValidate.isValid PdfValidate.ProfilePdfA4 (Pdf.parse (Pdf.write d20)))

      (* PDF 1.7 document *)
      val d17Bytes = Pdf.writeWith {
        version = Pdf.Pdf1_7,
        xref = Pdf.ClassicXref,
        compressStreams = true,
        deterministicId = true
      } d20
      val d17 = Pdf.parse d17Bytes
      val () = check ("PDF 1.7 doc passes ProfilePdf1_7",
                      PdfValidate.isValid PdfValidate.ProfilePdf1_7 d17)
      val () = check ("PDF 1.7 doc fails ProfilePdf2_0 with VERSION-MISMATCH",
                      not (PdfValidate.isValid PdfValidate.ProfilePdf2_0 d17)
                      andalso hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdf2_0 d17, "VERSION-MISMATCH"))
      val () = check ("PDF 1.7 doc fails ProfilePdfA4 with VERSION-MISMATCH",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 d17, "VERSION-MISMATCH"))
    in () end

  fun testPdfA4Violations () =
    let
      val base = makeCompliantPdfA4Doc ()

      (* 1. Unembedded Standard 14 font -> PDFA-FONT-NOT-EMBEDDED *)
      val (dUnemb, _) = Pdf.addFont (base, "StdHelv", PdfFont.standard14Font PdfFont.Helvetica)
      val diagsUnemb = PdfValidate.validate PdfValidate.ProfilePdfA4 dUnemb
      val () = check ("unembedded Standard 14 fails PDF/A-4",
                      not (PdfValidate.isValid PdfValidate.ProfilePdfA4 dUnemb)
                      andalso hasErrorCode (diagsUnemb, "PDFA-FONT-NOT-EMBEDDED"))

      (* 2. Missing /Metadata and /OutputIntents *)
      val (dBare, _) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4)
      val diagsBare = PdfValidate.validate PdfValidate.ProfilePdfA4 dBare
      val () = check ("bare PDF 2.0 flags missing /Metadata and /OutputIntents",
                      hasErrorCode (diagsBare, "PDFA-MISSING-METADATA")
                      andalso hasErrorCode (diagsBare, "PDFA-MISSING-OUTPUT-INTENT"))

      (* 3. Compressed /Metadata stream -> PDFA-COMPRESSED-METADATA *)
      val st0 = Pdf.store base
      val catDict = case PdfCos.lookup (st0, Pdf.catalogRef base) of SOME (PdfCos.Dict d) => d | _ => []
      val metaRef = case PdfCos.dictGet (catDict, "Metadata") of SOME (PdfCos.Ref r) => r | _ => {objNum = 1, gen = 0}
      val stCompMeta =
        case PdfCos.lookup (st0, metaRef) of
          SOME (PdfCos.Stream {dict, rawData}) =>
            let
              val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} rawData
              val d' = PdfCos.dictSet (PdfCos.dictSet (dict, "Filter", PdfCos.Name "FlateDecode"),
                                       "Length", PdfCos.Int (Word8Vector.length comp))
            in PdfCos.update (st0, metaRef, PdfCos.Stream {dict = d', rawData = comp}) end
        | _ => st0
      val dCompMeta = Pdf.withStore stCompMeta base
      val () = check ("compressed /Metadata fails PDF/A-4",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dCompMeta,
                                    "PDFA-COMPRESSED-METADATA"))

      (* 4. Wrong pdfaid part (part 2 instead of 4) -> PDFA-MISSING-PDFAID *)
      val dPart2 = Pdf.withXmpMetadata {
        title = SOME "Part 2", authors = [], subject = NONE, keywords = [],
        creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE,
        pdfaPart = SOME (2, "B")
      } base
      val () = check ("pdfaid:part = 2 fails PDF/A-4",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dPart2,
                                    "PDFA-MISSING-PDFAID"))

      (* 5. DeviceCMYK color op with RGB-only OutputIntent -> PDFA-UNTAGGED-DEVICE-COLOR *)
      val dCmyk = Pdf.updatePage (base, 0, PdfPage.appendOps [PdfContent.SetFillCmyk (1.0, 0.0, 0.0, 0.0)])
      val () = check ("DeviceCMYK without CMYK OutputIntent fails PDF/A-4",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dCmyk,
                                    "PDFA-UNTAGGED-DEVICE-COLOR"))

      (* 6. Forbidden /LZWDecode filter -> PDFA-FORBIDDEN-FILTER *)
      val (stLzw, lzwRef) = PdfCos.alloc (Pdf.store base, PdfCos.Stream {
        dict = [("Filter", PdfCos.Name "LZWDecode"), ("Length", PdfCos.Int 0)],
        rawData = Word8Vector.fromList []
      })
      val catDictL = case PdfCos.lookup (stLzw, Pdf.catalogRef base) of SOME (PdfCos.Dict d) => d | _ => []
      val stLzw2 = PdfCos.update (stLzw, Pdf.catalogRef base,
                                  PdfCos.Dict (PdfCos.dictSet (catDictL, "ExtraStream", PdfCos.Ref lzwRef)))
      val dLzw = Pdf.withStore stLzw2 base
      val () = check ("/LZWDecode stream fails PDF/A-4",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dLzw,
                                    "PDFA-FORBIDDEN-FILTER"))
    in () end

  fun testStructuralAndDeprecationDiagnostics () =
    let
      val (d0, p0) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4)
      val st0 = Pdf.store d0

      (* 1. Dangling indirect reference *)
      val catD = case PdfCos.lookup (st0, Pdf.catalogRef d0) of SOME (PdfCos.Dict d) => d | _ => []
      val stDangle = PdfCos.update (st0, Pdf.catalogRef d0,
                                    PdfCos.Dict (PdfCos.dictSet (catD, "BrokenRef", PdfCos.Ref {objNum = 9999, gen = 0})))
      val dDangle = Pdf.withStore stDangle d0
      val () = check ("dangling ref flagged with DANGLING-REF",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdf2_0 dDangle, "DANGLING-REF"))

      (* 2. /Pages /Count mismatch *)
      val pagesRef = case PdfCos.dictGet (catD, "Pages") of SOME (PdfCos.Ref r) => r | _ => {objNum = 2, gen = 0}
      val pagesD = case PdfCos.lookup (st0, pagesRef) of SOME (PdfCos.Dict d) => d | _ => []
      val stBadCount = PdfCos.update (st0, pagesRef,
                                      PdfCos.Dict (PdfCos.dictSet (pagesD, "Count", PdfCos.Int 99)))
      val dBadCount = Pdf.withStore stBadCount d0
      val () = check ("/Pages /Count mismatch flagged",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdf2_0 dBadCount, "PAGES-COUNT-MISMATCH"))

      (* 3. Invalid MediaBox (zero width) and invalid Rotate (45 deg) *)
      val dBadGeom = Pdf.updatePage (d0, p0, fn p =>
        PdfPage.withRotation 45 (PdfPage.withMediaBox {llx = 100.0, lly = 0.0, urx = 100.0, ury = 500.0} p))
      val gDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 dBadGeom
      val () = check ("zero-width MediaBox & Rotate 45 flagged",
                      hasErrorCode (gDiags, "INVALID-MEDIABOX")
                      andalso hasErrorCode (gDiags, "INVALID-ROTATE"))

      (* 4. Legacy trailer /Info warning in PDF 2.0 *)
      val p1 = "%PDF-2.0\n"
      val off1 = String.size p1
      val o1 = "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n"
      val off2 = off1 + String.size o1
      val o2 = "2 0 obj\n<< /Type /Pages /Kids [] /Count 0 >>\nendobj\n"
      val off3 = off2 + String.size o2
      val o3 = "3 0 obj\n<< /Title (Legacy) >>\nendobj\n"
      val xrefOff = off3 + String.size o3
      fun pad10 n =
        let val s = Int.toString n
        in CharVector.tabulate (10 - String.size s, fn _ => #"0") ^ s end
      val pdfWithInfo = Byte.stringToBytes (
        p1 ^ o1 ^ o2 ^ o3
        ^ "xref\n0 4\n0000000000 65535 f \n"
        ^ pad10 off1 ^ " 00000 n \n"
        ^ pad10 off2 ^ " 00000 n \n"
        ^ pad10 off3 ^ " 00000 n \n"
        ^ "trailer\n<< /Size 4 /Root 1 0 R /Info 3 0 R >>\n"
        ^ "startxref\n" ^ Int.toString xrefOff ^ "\n%%EOF\n"
      )
      val dWithInfo = Pdf.parse pdfWithInfo
      val infoDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 dWithInfo
      val () = check ("legacy /Info produces DEPRECATED-INFO warning (still valid PDF 2.0)",
                      PdfValidate.isValid PdfValidate.ProfilePdf2_0 dWithInfo
                      andalso hasWarningCode (infoDiags, "DEPRECATED-INFO"))
    in () end

  fun testAuditHardening () =
    let
      val base = makeCompliantPdfA4Doc ()

      (* 1. PDF/A-4 /Crypt in filter array with array /DecodeParms & indirect /Name *)
      val st0 = Pdf.store base
      val (st1, nmRef) = PdfCos.alloc (st0, PdfCos.Name "StdCF")
      val (st2, cryptStmRef) = PdfCos.alloc (st1, PdfCos.Stream {
        dict = [
          ("Filter", PdfCos.Array (Vector.fromList [PdfCos.Name "FlateDecode", PdfCos.Name "Crypt"])),
          ("DecodeParms", PdfCos.Array (Vector.fromList [
            PdfCos.Null,
            PdfCos.Dict [("Name", PdfCos.Ref nmRef)]
          ])),
          ("Length", PdfCos.Int 0)
        ],
        rawData = Word8Vector.fromList []
      })
      val catD0 = case PdfCos.lookup (st2, Pdf.catalogRef base) of SOME (PdfCos.Dict d) => d | _ => []
      val dCryptArr = Pdf.withStore (
        PdfCos.update (st2, Pdf.catalogRef base,
                       PdfCos.Dict (PdfCos.dictSet (catD0, "EncStream", PdfCos.Ref cryptStmRef)))) base
      val () = check ("/Crypt with array /DecodeParms and indirect /Name flagged in PDF/A-4",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dCryptArr,
                                    "PDFA-ENCRYPT-DISALLOWED"))

      (* 2. NaN /MediaBox must be rejected with INVALID-MEDIABOX *)
      val nanVal = 0.0 / 0.0
      val dNanBox = Pdf.updatePage (base, 0,
        PdfPage.withMediaBox {llx = nanVal, lly = 0.0, urx = 100.0, ury = 100.0})
      val () = check ("NaN /MediaBox flagged with INVALID-MEDIABOX",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdf2_0 dNanBox,
                                    "INVALID-MEDIABOX"))

      (* 3. Inline image /CS /CMYK with RGB-only OutputIntent flagged in PDF/A-4 *)
      val dInlineCmyk = Pdf.updatePage (base, 0, PdfPage.appendOps [
        PdfContent.InlineImage {
          dict = [("W", PdfCos.Int 1), ("H", PdfCos.Int 1),
                  ("BPC", PdfCos.Int 8), ("CS", PdfCos.Name "CMYK")],
          data = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]
        }
      ])
      val () = check ("inline image /CS /CMYK flagged with PDFA-UNTAGGED-DEVICE-COLOR",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dInlineCmyk,
                                    "PDFA-UNTAGGED-DEVICE-COLOR"))

      (* 4. Inherited unembedded font when child page defines its own /Resources << /XObject <<>> >> *)
      val stI0 = Pdf.store base
      val catDI = case PdfCos.lookup (stI0, Pdf.catalogRef base) of SOME (PdfCos.Dict d) => d | _ => []
      val pagesRef = case PdfCos.dictGet (catDI, "Pages") of SOME (PdfCos.Ref r) => r | _ => {objNum = 2, gen = 0}
      val pagesD = case PdfCos.lookup (stI0, pagesRef) of SOME (PdfCos.Dict d) => d | _ => []
      val (stI1, unembFRef) = PdfFont.embedIntoStore (stI0, PdfFont.standard14Font PdfFont.Helvetica)
      val pagesD' = PdfCos.dictSet (pagesD, "Resources",
        PdfCos.Dict [("Font", PdfCos.Dict [("FInh", PdfCos.Ref unembFRef)])])
      val stI2 = PdfCos.update (stI1, pagesRef, PdfCos.Dict pagesD')
      val pRef0 = PdfPage.pageRef (Pdf.getPage (base, 0))
      val pD0 = case PdfCos.lookup (stI2, pRef0) of SOME (PdfCos.Dict d) => d | _ => []
      val pD0' = PdfCos.dictSet (pD0, "Resources", PdfCos.Dict [("XObject", PdfCos.Dict [])])
      val stI3 = PdfCos.update (stI2, pRef0, PdfCos.Dict pD0')
      val dInhUnemb = Pdf.withStore stI3 base
      val () = check ("inherited unembedded font caught despite child page /Resources",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dInhUnemb,
                                    "PDFA-FONT-NOT-EMBEDDED"))

      (* 5. Cyclic indirect reference inside font resource emits CYCLIC-REF without crashing *)
      val (stC1, cycRef) = PdfCos.alloc (st0, PdfCos.Null)
      val stC2 = PdfCos.update (stC1, cycRef, PdfCos.Ref cycRef)
      val pRefC = PdfPage.pageRef (Pdf.getPage (base, 0))
      val pDC = case PdfCos.lookup (stC2, pRefC) of SOME (PdfCos.Dict d) => d | _ => []
      val pDC' = PdfCos.dictSet (pDC, "Resources",
        PdfCos.Dict [("Font", PdfCos.Dict [("FCyc", PdfCos.Ref cycRef)])])
      val dCyc = Pdf.withStore (PdfCos.update (stC2, pRefC, PdfCos.Dict pDC')) base
      val () = check ("cyclic font ref emits CYCLIC-REF cleanly without crashing",
                      hasErrorCode (PdfValidate.validate PdfValidate.ProfilePdfA4 dCyc,
                                    "CYCLIC-REF"))
    in () end

  val tests =
    Test.describe "pdf/validate"
      [Test.it "valid-profiles-and-versions" testValidProfilesAndVersions,
       Test.it "pdfa4-violations" testPdfA4Violations,
       Test.it "structural-and-deprecation-diagnostics" testStructuralAndDeprecationDiagnostics,
       Test.it "audit-hardening" testAuditHardening]
end

structure PdfValidateTestsMain =
  Main (struct val name = "pdf/validate" val tests = PdfValidateTests.tests end)
val () = PdfValidateTestsMain.main ()
