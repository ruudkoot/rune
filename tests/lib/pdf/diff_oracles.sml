(* libraries: test/unit unicode xml color geom2d icc image jpeg tiff opentype *)
(* PDF M10 Live Differential Oracle Suite against MuPDF (mutool), Poppler
   (pdfinfo, pdffonts, pdftotext, pdfimages, pdftocairo), and Ghostscript 10.02:
   - Rune-authored PDF 1.7 (ClassicXref), PDF 2.0 (/XRef + /ObjStm), and PDF/A-4
   - Real system TrueType (.ttf) and OpenType CFF (.otf) subsetted Unicode fonts
     (ASCII, Latin accented, Greek, Cyrillic) plus astral Unicode surrogate pairs
   - RGBA /SMask, DisplayP3 /ICCBased, RGB JPEG /DCTDecode, Adobe CMYK JPEG
     (/Decode [1 0 1 0 1 0 1 0]), and bilevel TIFF CCITT G4 /CCITTFaxDecode
   - /Outlines, /Link, Tagged PDF /StructTreeRoot
   - PdfEdit.merge, stampFormXObject, gcUnreachable, and Pdf.writeIncremental
   - Reverse direction: external PDFs produced by Ghostscript, MuPDF (-z ObjStm),
     and Poppler (pdftocairo -pdf) parsed, extracted, stamped, and incrementally
     updated by Rune, then re-validated in MuPDF and Ghostscript. *)
structure PdfDiffOraclesTests =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun writeBytes (path : string, v : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, v); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun readBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun runCmdCapture (cmd : string, outFile : string) : bool * string =
    let
      val ok = OS.Process.isSuccess (OS.Process.system (cmd ^ " > " ^ outFile ^ " 2>&1"))
      val out = (readText outFile) handle IO.Io _ => ""
    in
      (ok, out)
    end

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ dir))

  fun hasAllTools () : bool =
    isExec "/usr/bin/mutool"
    andalso isExec "/usr/bin/pdfinfo"
    andalso isExec "/usr/bin/pdffonts"
    andalso isExec "/usr/bin/pdftotext"
    andalso isExec "/usr/bin/pdfimages"
    andalso isExec "/usr/bin/pdftocairo"
    andalso isExec "/usr/bin/gs"

  fun testRuneAuthoredAgainstLiveOracles () =
    let
      val ttfPath = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
      val otfPath = "/usr/share/fonts/opentype/urw-base35/NimbusSans-Regular.otf"
    in
      if not (hasAllTools () andalso isReadable ttfPath andalso isReadable otfPath) then
        check ("live PDF oracles / system fonts absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-pdf-diff"
          fun verifyPdfWithOracles (label : string, pdfPath : string, expectedPages : int) : unit =
            let
              val (muInfoOk, muInfoOut) = runCmdCapture ("/usr/bin/mutool info " ^ pdfPath, dir ^ "/mu_info.txt")
              val () = check (label ^ " mutool info exit 0 (" ^ muInfoOut ^ ")", muInfoOk)
              val (muCleanOk, muCleanOut) = runCmdCapture (
                "/usr/bin/mutool clean -gggg " ^ pdfPath ^ " " ^ dir ^ "/cleaned.pdf", dir ^ "/mu_clean.txt")
              val () = check (label ^ " mutool clean -gggg exit 0 (" ^ muCleanOut ^ ")", muCleanOk)
              val (piOk, piOut) = runCmdCapture ("/usr/bin/pdfinfo " ^ pdfPath, dir ^ "/pdfinfo.txt")
              val () = check (label ^ " pdfinfo exit 0", piOk)
              val () = check (label ^ " pdfinfo reports " ^ Int.toString expectedPages ^ " page(s)",
                              String.isSubstring ("Pages:") piOut
                              andalso String.isSubstring (Int.toString expectedPages) piOut)
              val (gsOk, gsOut) = runCmdCapture (
                "/usr/bin/gs -q -dNODISPLAY -dBATCH -dNOPAUSE " ^ pdfPath, dir ^ "/gs.txt")
              val () = check (label ^ " Ghostscript 0 errors (" ^ gsOut ^ ")",
                              gsOk andalso not (String.isSubstring "Error:" gsOut))
            in () end

          (* Load real system TrueType (.ttf) and OpenType CFF (.otf) fonts *)
          val ttFont = OpenType.parse (readBytes ttfPath)
          val cffFont = OpenType.parse (readBytes otfPath)
          val fhTt = PdfFont.fromOpenType ttFont
          val fhCff = PdfFont.fromOpenType cffFont

          (* Unicode text: ASCII + Latin accented + Greek + Cyrillic + Euro *)
          val ttLine = "Hello Rune " ^ Utf8.implode [
            0x00E9, 0x00FC, 0x0020,       (* e-acute, u-umlaut *)
            0x03B1, 0x03B2, 0x03A9, 0x0020, (* Greek alpha, beta, Omega *)
            0x041F, 0x0440, 0x0438, 0x0432, 0x0435, 0x0442, 0x0020, (* Cyrillic Privet *)
            0x20AC                         (* Euro *)
          ]
          val cffLine = "CFF Subset " ^ Utf8.implode [0x00E9, 0x00F6, 0x2014]

          (* Build images: RGBA /SMask, DisplayP3 /ICCBased, RGB JPEG, Adobe CMYK JPEG, TIFF G4 *)
          val rgbaImg = Image.fromBytes {
            width = 8, height = 8, layout = Image.Rgba8,
            colorSpace = Image.SRgb, alpha = Image.Unassociated,
            bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
              case i mod 4 of 0 => 0w220 | 1 => 0w80 | 2 => 0w40 | _ => 0w180)
          }
          val p3Img = Image.fromBytes {
            width = 8, height = 8, layout = Image.Rgb8,
            colorSpace = Image.DisplayP3, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (8 * 8 * 3, fn i => Word8.fromInt ((i * 11) mod 256))
          }
          val jpgRgb = Jpeg.encode (Image.fromBytes {
            width = 16, height = 16, layout = Image.Rgb8,
            colorSpace = Image.SRgb, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (16 * 16 * 3, fn i => Word8.fromInt ((i * 5) mod 256))
          })
          val jpgCmyk = Jpeg.encode (Image.fromBytes {
            width = 16, height = 16, layout = Image.Cmyk8,
            colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (16 * 16 * 4, fn i =>
              if i mod 4 = 0 then 0w180 else 0w20)
          })
          val g4Opts : Tiff.encode_options = {
            byteOrder = Tiff.LittleEndian, bigTiff = false,
            compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
            storage = Tiff.Strips 8, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val tiffG4 = Tiff.encodeWith g4Opts (Image.fromBytes {
            width = 16, height = 8, layout = Image.Gray8,
            colorSpace = Image.SGray, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (128, fn i => if (i div 16 + i mod 16) mod 2 = 0 then 0w255 else 0w0)
          })

          (* Also build a synthetic TrueType font with astral U+1F600 to verify surrogate-pair ToUnicode in pdftotext & mutool! *)
          val sq = [[
            Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (550.0, 0.0)),
            Geom2d.SegLine (Geom2d.pt (550.0, 0.0), Geom2d.pt (550.0, 700.0)),
            Geom2d.SegLine (Geom2d.pt (550.0, 700.0), Geom2d.pt (50.0, 700.0)),
            Geom2d.SegLine (Geom2d.pt (50.0, 700.0), Geom2d.pt (50.0, 0.0))
          ]]
          val astralFont = OpenTypeOutline.createTrueType {
            familyName = "AstralOracle",
            styleName = "Regular",
            postScriptName = "AstralOracle-Regular",
            unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 100,
            glyphs = [
              {name = "A", codepoints = [0x41], advanceWidth = 600, lsb = 50, contours = sq},
              {name = "u1F600", codepoints = [0x1F600], advanceWidth = 800, lsb = 50, contours = sq}
            ]
          }
          val fhAstral = PdfFont.fromOpenType astralFont
          val astralLine = "A" ^ Utf8.implode [0x1F600]

          (* Assemble a rich 2-page PDF/A-4 / PDF 2.0 report *)
          val d0 = Pdf.empty ()
          val (d1, fTt) = Pdf.addFont (d0, "FTT", fhTt)
          val (d2, fCff) = Pdf.addFont (d1, "FCFF", fhCff)
          val (d2a, fAst) = Pdf.addFont (d2, "FAST", fhAstral)
          val (d3, imRgba) = Pdf.addImage (d2a, "ImRgba", rgbaImg)
          val (d4, imP3) = Pdf.addImage (d3, "ImP3", p3Img)
          val (d5, imJpg) = Pdf.addJpeg (d4, "ImJpg", jpgRgb)
          val (d6, imG4) = Pdf.addTiffG4 (d5, "ImG4", tiffG4)
          val (d7, p0) = Pdf.addBlankPage (d6, PdfPage.a4)
          val (d8, p1) = Pdf.addBlankPage (d7, PdfPage.a4)

          val d9 = Pdf.updatePage (d8, p0, fn pg =>
            PdfPage.withAnnotations [
              PdfPage.LinkUri {rect = {llx = 50.0, lly = 740.0, urx = 250.0, ury = 760.0},
                               uri = "https://example.org/rune-pdf"},
              PdfPage.LinkPage {rect = {llx = 50.0, lly = 710.0, urx = 250.0, ury = 730.0},
                                targetPage = 1, targetY = SOME 750.0}
            ] (PdfPage.withContents [
              PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
              PdfContent.SetFillRgb (0.05, 0.1, 0.2),
              PdfContent.BeginText,
              PdfContent.SetFont (fTt, 14.0),
              PdfContent.MoveText (50.0, 750.0),
              PdfContent.ShowTextAdjusted (PdfFont.encodeKerningUtf8 (fhTt, ttLine)),
              PdfContent.EndText,
              PdfContent.EndMarked,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (50.0, 500.0), Geom2d.scale (80.0, 80.0))),
              PdfContent.PaintXObject imRgba,
              PdfContent.Restore,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (150.0, 500.0), Geom2d.scale (80.0, 80.0))),
              PdfContent.PaintXObject imP3,
              PdfContent.Restore,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (250.0, 500.0), Geom2d.scale (80.0, 80.0))),
              PdfContent.PaintXObject imJpg,
              PdfContent.Restore,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (350.0, 500.0), Geom2d.scale (80.0, 40.0))),
              PdfContent.PaintXObject imG4,
              PdfContent.Restore
            ] pg))

          val d10 = Pdf.updatePage (d9, p1, PdfPage.withContents [
            PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
            PdfContent.BeginText,
            PdfContent.SetFont (fCff, 14.0),
            PdfContent.MoveText (50.0, 750.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fhCff, cffLine)),
            PdfContent.MoveText (0.0, ~24.0),
            PdfContent.SetFont (fAst, 14.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fhAstral, astralLine)),
            PdfContent.EndText,
            PdfContent.EndMarked
          ])

          val d11 = Pdf.withXmpMetadata {
            title = SOME "Rune PDF/A-4 Oracle Report",
            authors = ["Rune Test Suite"],
            subject = SOME "Differential Oracle Verification",
            keywords = ["pdf", "pdfa4", "opentype"],
            creatorTool = SOME "Rune",
            producer = SOME "Rune PDF",
            createDate = SOME "2026-12-07T00:00:00Z",
            modifyDate = SOME "2026-12-07T00:00:00Z",
            pdfaPart = SOME (4, "")
          } d10
          val d12 = Pdf.withOutputIntents [{
            subtype = "GTS_PDFA1",
            outputConditionIdentifier = "sRGB",
            info = "sRGB IEC61966-2-1",
            registryName = SOME "http://www.color.org",
            destOutputProfile = Icc.srgbProfile ()
          }] d11
          val d13 = Pdf.withOutlines [
            Pdf.OutlineItem {title = "Page 1 (TrueType)", targetPage = 0, targetY = SOME 800.0,
                             openByDefault = true, children = []},
            Pdf.OutlineItem {title = "Page 2 (CFF)", targetPage = 1, targetY = SOME 800.0,
                             openByDefault = true, children = []}
          ] d12
          val pdfaDoc = Pdf.withStructTree (Pdf.StructElem {
            role = "Document", lang = SOME "en", altText = NONE, pageIndex = NONE, mcid = NONE,
            children = [
              Pdf.StructElem {role = "P", lang = NONE, altText = NONE, pageIndex = SOME 0, mcid = SOME 0, children = []},
              Pdf.StructElem {role = "P", lang = NONE, altText = NONE, pageIndex = SOME 1, mcid = SOME 0, children = []}
            ]
          }) d13

          val () = check ("authored PDF/A-4 report passes PdfValidate ProfilePdfA4",
                          PdfValidate.isValid PdfValidate.ProfilePdfA4 pdfaDoc)

          (* 1. Write PDF 2.0 with /XRef + /ObjStm and verify against all oracles *)
          val pdf20Path = dir ^ "/report_20_objstm.pdf"
          val pdf20Bytes = Pdf.writeWith {
            version = Pdf.Pdf2_0,
            xref = Pdf.XrefStream {useObjectStreams = true},
            compressStreams = true,
            deterministicId = true
          } pdfaDoc
          val () = writeBytes (pdf20Path, pdf20Bytes)
          val () = verifyPdfWithOracles ("PDF2.0+ObjStm", pdf20Path, 2)

          (* Check pdffonts confirms embedded subsetted fonts *)
          val (pfOk, pfOut) = runCmdCapture ("/usr/bin/pdffonts " ^ pdf20Path, dir ^ "/pdffonts.txt")
          val () = check ("pdffonts exit 0 & reports embedded CID fonts",
                          pfOk andalso String.isSubstring "CID" pfOut
                          andalso String.isSubstring "yes" pfOut)

          (* Check pdfimages confirms embedded images including smask, icc, jpeg, ccitt *)
          val (imgOk, imgOut) = runCmdCapture ("/usr/bin/pdfimages -list " ^ pdf20Path, dir ^ "/pdfimages.txt")
          val () = check ("pdfimages -list exit 0 & sees jpeg/ccitt/smask/icc",
                          imgOk andalso String.isSubstring "jpeg" imgOut
                          andalso String.isSubstring "ccitt" imgOut
                          andalso String.isSubstring "smask" imgOut
                          andalso String.isSubstring "icc" imgOut)

          (* Check pdftotext, mutool draw -F txt, & mutool draw -F stext (XML) match Pdf.extractPageText! *)
          val (ptOk, ptOut) = runCmdCapture ("/usr/bin/pdftotext " ^ pdf20Path ^ " -", dir ^ "/pdftotext.txt")
          val () = check ("pdftotext extracts exact TrueType Unicode line (Latin/Greek/Cyrillic/Euro)",
                          ptOk andalso String.isSubstring ttLine ptOut)
          val () = check ("pdftotext extracts exact CFF Unicode line & astral U+1F600",
                          String.isSubstring cffLine ptOut
                          andalso String.isSubstring astralLine ptOut)
          val (mtTxtOk, mtTxtOut) = runCmdCapture (
            "/usr/bin/mutool draw -q -F txt " ^ pdf20Path, dir ^ "/mutool_txt.txt")
          val () = check ("mutool draw -F txt extracts exact TrueType, CFF, and astral Unicode",
                          mtTxtOk andalso String.isSubstring ttLine mtTxtOut
                          andalso String.isSubstring cffLine mtTxtOut
                          andalso String.isSubstring astralLine mtTxtOut)
          val stextPath = dir ^ "/mutool_stext.xml"
          val (msOk, _) = runCmdCapture (
            "/usr/bin/mutool draw -q -F stext -o " ^ stextPath ^ " " ^ pdf20Path,
            dir ^ "/mutool_stext.log")
          val msOut = (readText stextPath) handle IO.Io _ => ""
          fun extractStextChars (xmlStr : string) : string =
            let
              val doc = Xml.parse xmlStr
              fun walk (Xml.Element e, acc) =
                    let
                      val acc1 =
                        if #localName (#name e) = "char" then
                          (case List.find (fn a => #localName (#name a) = "c") (#attributes e) of
                             SOME a => #value a :: acc
                           | NONE => acc)
                        else if #localName (#name e) = "line" then "\n" :: acc
                        else acc
                    in
                      List.foldl walk acc1 (#children e)
                    end
                | walk (_, acc) = acc
            in
              String.concat (List.rev (walk (Xml.Element (#root doc), [])))
            end
            handle _ => ""
          val stextChars = extractStextChars msOut
          val () = check ("mutool draw -F stext XML extracts exact TrueType, CFF, and astral Unicode",
                          msOk andalso String.isSubstring ttLine stextChars
                          andalso String.isSubstring cffLine stextChars
                          andalso String.isSubstring astralLine stextChars)
          val reparsed = Pdf.parse pdf20Bytes
          val () = check ("Rune Pdf.extractPageText matches pdftotext & mutool on both pages",
                          Pdf.extractPageText (reparsed, 0) = ttLine
                          andalso Pdf.extractPageText (reparsed, 1) = (cffLine ^ "\n" ^ astralLine))

          (* 2. Write PDF 1.7 ClassicXref with Adobe CMYK JPEG too and verify *)
          val (dCmyk1, imCmyk) = Pdf.addJpeg (pdfaDoc, "ImCmyk", jpgCmyk)
          val dCmyk2 = Pdf.updatePage (dCmyk1, 0, PdfPage.appendOps [
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (450.0, 500.0), Geom2d.scale (60.0, 60.0))),
            PdfContent.PaintXObject imCmyk,
            PdfContent.Restore
          ])
          val pdf17Path = dir ^ "/report_17_cmyk.pdf"
          val pdf17Bytes = Pdf.writeWith {
            version = Pdf.Pdf1_7,
            xref = Pdf.ClassicXref,
            compressStreams = true,
            deterministicId = true
          } dCmyk2
          val () = writeBytes (pdf17Path, pdf17Bytes)
          val () = verifyPdfWithOracles ("PDF1.7+AdobeCMYK", pdf17Path, 2)

          (* 3. PdfEdit.merge + stampFormXObject + gcUnreachable + writeIncremental *)
          val wmDoc0 = Pdf.empty ()
          val (wmDoc1, wmF) = Pdf.addFont (wmDoc0, "FW", PdfFont.standard14Font PdfFont.HelveticaBold)
          val (wmDoc2, wmP) = Pdf.addBlankPage (wmDoc1, PdfPage.a4)
          val wmDoc = Pdf.updatePage (wmDoc2, wmP, PdfPage.withContents [
            PdfContent.BeginText,
            PdfContent.SetFont (wmF, 24.0),
            PdfContent.MoveText (100.0, 400.0),
            PdfContent.ShowText (Byte.stringToBytes "CONFIDENTIAL"),
            PdfContent.EndText
          ])
          val merged = PdfEdit.merge [reparsed, wmDoc]
          val (withForm, formRef) = PdfEdit.pageToFormXObject (merged, wmDoc, 0)
          val stamped = PdfEdit.gcUnreachable (PdfEdit.stampFormXObject {
            doc = withForm,
            pageIndex = 0,
            layer = PdfEdit.Overlay,
            formRef = formRef,
            transform = Geom2d.identity
          })
          val mergedPath = dir ^ "/merged_stamped.pdf"
          val mergedBytes = Pdf.write stamped
          val () = writeBytes (mergedPath, mergedBytes)
          val () = verifyPdfWithOracles ("Merged+Stamped+GC", mergedPath, 3)
          val (mtOk, mtOut) = runCmdCapture ("/usr/bin/pdftotext " ^ mergedPath ^ " -", dir ^ "/merged_txt.txt")
          val () = check ("pdftotext sees stamped Form XObject CONFIDENTIAL",
                          mtOk andalso String.isSubstring "CONFIDENTIAL" mtOut)

          (* Incremental update on mergedBytes *)
          val incMod = PdfEdit.rotatePages (Pdf.parse mergedBytes, [1], 90)
          val incBytes = Pdf.writeIncremental {original = mergedBytes, modified = incMod}
          val incPath = dir ^ "/incremental.pdf"
          val () = writeBytes (incPath, incBytes)
          val () = verifyPdfWithOracles ("IncrementalUpdate", incPath, 3)

          val () = rmTree dir
        in () end
    end

  fun testExternalGeneratorsParsedByRune () =
    if not (hasAllTools ()) then
      check ("live PDF oracles absent (skipped)", true)
    else
      let
        val dir = mkTempDir "rune-pdf-ext"
        (* 1. Ghostscript-generated PDF via PostScript -> pdfwrite *)
        val psPath = dir ^ "/sample.ps"
        val outs = TextIO.openOut psPath
        val () = (
          TextIO.output (outs,
            "%!PS-Adobe-3.0\n"
            ^ "/Helvetica findfont 14 scalefont setfont\n"
            ^ "72 720 moveto (Ghostscript Page One) show\n"
            ^ "showpage\n"
            ^ "/Helvetica findfont 14 scalefont setfont\n"
            ^ "72 720 moveto (Ghostscript Page Two) show\n"
            ^ "showpage\n");
          TextIO.closeOut outs
        )
        val gsPdfPath = dir ^ "/from_gs.pdf"
        val (gsGenOk, _) = runCmdCapture (
          "/usr/bin/gs -q -dBATCH -dNOPAUSE -sDEVICE=pdfwrite -sOutputFile=" ^ gsPdfPath ^ " " ^ psPath,
          dir ^ "/gs_gen.txt")
        val () = check ("Ghostscript generated sample PDF", gsGenOk)

        val gsBytes = readBytes gsPdfPath
        val gsDoc = Pdf.parse gsBytes
        val () = check ("Rune parses Ghostscript PDF (2 pages)", Pdf.pageCount gsDoc = 2)
        val gsTxt0 = Pdf.extractPageText (gsDoc, 0)
        val gsTxt1 = Pdf.extractPageText (gsDoc, 1)
        val () = check ("Rune extracts Ghostscript page 1 & 2 text (" ^ gsTxt0 ^ " | " ^ gsTxt1 ^ ")",
                        String.isSubstring "Ghostscript" gsTxt0
                        andalso String.isSubstring "One" gsTxt0
                        andalso String.isSubstring "Two" gsTxt1)

        (* Stamp + incremental update on Ghostscript PDF, then verify in MuPDF & Ghostscript! *)
        val (gsWithF, fStamp) = Pdf.addFont (gsDoc, "FStamp", PdfFont.standard14Font PdfFont.CourierBold)
        val gsStamped = PdfEdit.stampPage {
          doc = gsWithF,
          pageIndex = 0,
          layer = PdfEdit.Overlay,
          ops = [
            PdfContent.BeginText,
            PdfContent.SetFont (fStamp, 12.0),
            PdfContent.MoveText (72.0, 680.0),
            PdfContent.ShowText (Byte.stringToBytes "RUNE-INCREMENTAL"),
            PdfContent.EndText
          ]
        }
        val gsIncBytes = Pdf.writeIncremental {original = gsBytes, modified = gsStamped}
        val gsIncPath = dir ^ "/from_gs_inc.pdf"
        val () = writeBytes (gsIncPath, gsIncBytes)
        val (incMuOk, _) = runCmdCapture ("/usr/bin/mutool info " ^ gsIncPath, dir ^ "/inc_mu.txt")
        val (incGsOk, _) = runCmdCapture ("/usr/bin/gs -q -dNODISPLAY -dBATCH -dNOPAUSE " ^ gsIncPath, dir ^ "/inc_gs.txt")
        val (incTxtOk, incTxt) = runCmdCapture ("/usr/bin/pdftotext " ^ gsIncPath ^ " -", dir ^ "/inc_txt.txt")
        val () = check ("Ghostscript PDF incrementally updated by Rune passes mutool + gs + pdftotext",
                        incMuOk andalso incGsOk andalso incTxtOk
                        andalso String.isSubstring "RUNE-INCREMENTAL" incTxt)

        (* 2. MuPDF-rewritten PDF with /XRef + /ObjStm (-gggg -z) parsed by Rune *)
        val muPdfPath = dir ^ "/from_mupdf.pdf"
        val (muGenOk, _) = runCmdCapture (
          "/usr/bin/mutool clean -gggg -z " ^ gsPdfPath ^ " " ^ muPdfPath, dir ^ "/mu_gen.txt")
        val () = check ("MuPDF generated compressed /XRef+/ObjStm PDF", muGenOk)
        val muDoc = Pdf.parse (readBytes muPdfPath)
        val () = check ("Rune parses MuPDF /XRef+/ObjStm PDF (2 pages)", Pdf.pageCount muDoc = 2)
        val () = check ("Rune extracts text from MuPDF PDF",
                        String.isSubstring "Ghostscript" (Pdf.extractPageText (muDoc, 0)))

        (* 3. Poppler pdftocairo-generated PDF parsed by Rune *)
        val popPdfPath = dir ^ "/from_poppler.pdf"
        val (popGenOk, _) = runCmdCapture (
          "/usr/bin/pdftocairo -pdf " ^ gsPdfPath ^ " " ^ popPdfPath, dir ^ "/pop_gen.txt")
        val () = check ("Poppler pdftocairo generated PDF", popGenOk)
        val popDoc = Pdf.parse (readBytes popPdfPath)
        val () = check ("Rune parses Poppler pdftocairo PDF (2 pages)", Pdf.pageCount popDoc = 2)
        val () = check ("Rune extracts text from Poppler pdftocairo PDF",
                        String.isSubstring "Ghostscript" (Pdf.extractPageText (popDoc, 0)))

        val () = rmTree dir
      in () end

  val tests =
    Test.describe "pdf/diff_oracles"
      [Test.it "rune-authored-against-live-oracles" testRuneAuthoredAgainstLiveOracles,
       Test.it "external-generators-parsed-by-rune" testExternalGeneratorsParsedByRune]
end

structure PdfDiffOraclesTestsMain =
  Main (struct val name = "pdf/diff_oracles" val tests = PdfDiffOraclesTests.tests end)
val () = PdfDiffOraclesTestsMain.main ()
