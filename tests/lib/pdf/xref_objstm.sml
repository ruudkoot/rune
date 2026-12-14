(* libraries: test/unit compress digest *)
(* PDF XRef & ObjStm tests via public Pdf API: classic ASCII xref, /Type /XRef
   streams with /Predictor 12, /Type /ObjStm compressed object streams, /Prev
   multi-revision chains, indirect stream /Length, exact byte-prefix
   Pdf.writeIncremental, /Encrypt -> EncryptedDocument, and cyclic /Prev -> InvalidXref. *)
structure PdfXrefTests =
struct
  val check = Expect.that

  fun expectError (label : string, expected : PdfCos.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle PdfCos.PdfError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun buildSampleDoc () : Pdf.document =
    let
      val d0 = Pdf.empty ()
      val (d1, fName) = Pdf.addFont (d0, "F1", PdfFont.standard14Font PdfFont.Helvetica)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.letter)
      val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
        PdfContent.BeginText,
        PdfContent.SetFont (fName, 12.0),
        PdfContent.MoveText (72.0, 720.0),
        PdfContent.ShowText (Byte.stringToBytes "Hello Rune PDF!"),
        PdfContent.EndText
      ])
    in
      d3
    end

  fun testClassicXrefRoundTrip () =
    let
      val doc = buildSampleDoc ()
      val opts : Pdf.write_options = {
        version = Pdf.Pdf1_7,
        xref = Pdf.ClassicXref,
        compressStreams = true,
        deterministicId = true
      }
      val bytes = Pdf.writeWith opts doc
      val txt = Byte.bytesToString bytes
      val () = check ("starts with %PDF-1.7", String.isPrefix "%PDF-1.7\n%" txt)
      val () = check ("contains classic xref & trailer",
                      String.isSubstring "\nxref\n" txt andalso String.isSubstring "\ntrailer\n" txt)
      val () = check ("contains deterministic /ID", String.isSubstring "/ID [<" txt)
      val parsed = Pdf.parse bytes
      val () = check ("version 1.7", Pdf.version parsed = Pdf.Pdf1_7)
      val () = check ("1 page recovered", Pdf.pageCount parsed = 1)
      val () = check ("text extracted cleanly",
                      Pdf.extractPageText (parsed, 0) = "Hello Rune PDF!")
      val bytes2 = Pdf.writeWith opts doc
      val () = check ("writeWith ClassicXref deterministic byte-for-byte", bytes = bytes2)
    in () end

  fun testXrefStreamWithPredictor12 () =
    let
      val doc = Pdf.withXmpMetadata {
        title = SOME "Sample PDF",
        authors = ["Rune"],
        subject = NONE,
        keywords = [],
        creatorTool = SOME "Rune PDF",
        producer = SOME "Rune",
        createDate = NONE,
        modifyDate = NONE,
        pdfaPart = NONE
      } (buildSampleDoc ())
      val bytes = Pdf.write doc
      val txt = Byte.bytesToString bytes
      val () = check ("starts with %PDF-2.0", String.isPrefix "%PDF-2.0\n%" txt)
      val () = check ("has /Type /XRef", String.isSubstring "/Type /XRef" txt)
      val () = check ("has /Predictor 12", String.isSubstring "/Predictor 12" txt)
      val parsed = Pdf.parse bytes
      val () = check ("version 2.0", Pdf.version parsed = Pdf.Pdf2_0)
      val () = check ("1 page recovered", Pdf.pageCount parsed = 1)
      val () = check ("XMP title decoded cleanly",
                      case Pdf.xmpMetadata parsed of
                        SOME x => #title x = SOME "Sample PDF"
                      | NONE => false)
    in () end

  fun testObjStmCompressedObjects () =
    let
      val d0 = buildSampleDoc ()
      val st0 = Pdf.store d0
      (* Add 125 extra non-stream objects so writeWith emits >= 2 /ObjStm chunks (> 100) *)
      fun addExtra (i, s, refs) =
        if i >= 125 then (s, List.rev refs)
        else
          let val (s', r') = PdfCos.alloc (s, PdfCos.Dict [
                ("Idx", PdfCos.Int i),
                ("Tag", PdfCos.Name ("Item" ^ Int.toString i))
              ])
          in addExtra (i + 1, s', r' :: refs) end
      val (stBig, extraRefs) = addExtra (0, st0, [])
      val dBig = Pdf.withStore stBig d0
      val opts : Pdf.write_options = {
        version = Pdf.Pdf2_0,
        xref = Pdf.XrefStream {useObjectStreams = true},
        compressStreams = true,
        deterministicId = true
      }
      val bytes = Pdf.writeWith opts dBig
      val txt = Byte.bytesToString bytes
      val () = check ("contains /Type /ObjStm", String.isSubstring "/Type /ObjStm" txt)
      val () = check ("contains /Type /XRef", String.isSubstring "/Type /XRef" txt)
      val parsed = Pdf.parse bytes
      val pSt = Pdf.store parsed
      val () = check ("all logical objects unpacked cleanly",
                      List.length (PdfCos.objectRefs pSt) >= 130)
      val firstExtra = List.hd extraRefs
      val lastExtra = List.last extraRefs
      val () = check ("spot check compressed first extra object",
                      case PdfCos.lookup (pSt, firstExtra) of
                        SOME (PdfCos.Dict d) =>
                          (case PdfCos.dictGet (d, "Tag") of
                             SOME (PdfCos.Name "Item0") => true
                           | _ => false)
                      | _ => false)
      val () = check ("spot check compressed last extra object",
                      case PdfCos.lookup (pSt, lastExtra) of
                        SOME (PdfCos.Dict d) =>
                          (case PdfCos.dictGet (d, "Tag") of
                             SOME (PdfCos.Name "Item124") => true
                           | _ => false)
                      | _ => false)
      val (_, rFresh) = PdfCos.alloc (pSt, PdfCos.Int 999)
      val () = check ("fresh alloc avoids ObjStm/XRef numbers",
                      #objNum rFresh > #objNum lastExtra + 2)
    in () end

  fun testIndirectStreamLengthForwardRef () =
    let
      (* Hand-craft a PDF where content stream 4 0 obj references /Length 5 0 R defined AFTER it *)
      val p1 = "%PDF-1.7\n"
      val off1 = String.size p1
      val obj1 = "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n"
      val off2 = off1 + String.size obj1
      val obj2 = "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n"
      val off3 = off2 + String.size obj2
      val obj3 = "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>\nendobj\n"
      val off4 = off3 + String.size obj3
      val payload = "BT /F1 12 Tf (IndirectLen) Tj ET"
      val obj4 = "4 0 obj\n<< /Length 5 0 R >>\nstream\n" ^ payload ^ "\nendstream\nendobj\n"
      val off5 = off4 + String.size obj4
      val obj5 = "5 0 obj\n" ^ Int.toString (String.size payload) ^ "\nendobj\n"
      val xrefOff = off5 + String.size obj5
      fun pad10 n =
        let val s = Int.toString n
        in CharVector.tabulate (10 - String.size s, fn _ => #"0") ^ s end
      val xref =
        "xref\n0 6\n"
        ^ "0000000000 65535 f \n"
        ^ pad10 off1 ^ " 00000 n \n"
        ^ pad10 off2 ^ " 00000 n \n"
        ^ pad10 off3 ^ " 00000 n \n"
        ^ pad10 off4 ^ " 00000 n \n"
        ^ pad10 off5 ^ " 00000 n \n"
        ^ "trailer\n<< /Size 6 /Root 1 0 R >>\n"
        ^ "startxref\n" ^ Int.toString xrefOff ^ "\n%%EOF\n"
      val pdfBytes = Byte.stringToBytes (p1 ^ obj1 ^ obj2 ^ obj3 ^ obj4 ^ obj5 ^ xref)
      val doc = Pdf.parse pdfBytes
      val () = check ("indirect forward /Length content stream read accurately",
                      Byte.bytesToString (PdfPage.contentBytes (Pdf.getPage (doc, 0))) = payload)
    in () end

  fun testXrefStreamWidthZeroTypeDefault () =
    let
      (* ISO 32000-2 Table 18: /W [0 2 0] -> field 1 defaults to type 1 (in-use), field 3 defaults to gen 0 *)
      val p1 = "%PDF-1.7\n"
      val off1 = String.size p1
      val obj1 = "1 0 obj\n<< /Type /Catalog /Pages 2 0 R /Note (W0) >>\nendobj\n"
      val off2 = off1 + String.size obj1
      val obj2 = "2 0 obj\n<< /Type /Pages /Kids [] /Count 0 >>\nendobj\n"
      val off3 = off2 + String.size obj2
      val rawXref = Word8Vector.fromList [
        Word8.fromInt (off1 div 256), Word8.fromInt (off1 mod 256),
        Word8.fromInt (off2 div 256), Word8.fromInt (off2 mod 256),
        Word8.fromInt (off3 div 256), Word8.fromInt (off3 mod 256)
      ]
      val hdr3 =
        "3 0 obj\n<< /Type /XRef /Size 4 /W [0 2 0] /Index [1 3] /Root 1 0 R /Length 6 >>\nstream\n"
      val tail3 = "\nendstream\nendobj\nstartxref\n" ^ Int.toString off3 ^ "\n%%EOF\n"
      val pdfBytes = Word8Vector.concat [
        Byte.stringToBytes (p1 ^ obj1 ^ obj2 ^ hdr3),
        rawXref,
        Byte.stringToBytes tail3
      ]
      val doc = Pdf.parse pdfBytes
      val () = check ("/W [0 2 0] defaults to type 1 in-use",
                      case PdfCos.lookup (Pdf.store doc, Pdf.catalogRef doc) of
                        SOME (PdfCos.Dict d) =>
                          (case PdfCos.dictGet (d, "Note") of
                             SOME (PdfCos.Str v) => Byte.bytesToString v = "W0"
                           | _ => false)
                      | _ => false)
    in () end

  fun testIncrementalAndPrevChain () =
    let
      val doc0 = buildSampleDoc ()
      val origBytes = Pdf.writeWith {
        version = Pdf.Pdf1_7,
        xref = Pdf.ClassicXref,
        compressStreams = false,
        deterministicId = true
      } doc0
      val parsed0 = Pdf.parse origBytes

      (* Revision 2: rotate page 0 and attach XMP metadata *)
      val mod1 =
        Pdf.withXmpMetadata {
          title = SOME "Updated Rev 2",
          authors = [],
          subject = NONE,
          keywords = [],
          creatorTool = NONE,
          producer = SOME "Rune",
          createDate = NONE,
          modifyDate = NONE,
          pdfaPart = NONE
        } (Pdf.updatePage (parsed0, 0, PdfPage.withRotation 90))
      val inc1Bytes = Pdf.writeIncremental {original = origBytes, modified = mod1}
      val prefix1 = Word8VectorSlice.vector
        (Word8VectorSlice.slice (inc1Bytes, 0, SOME (Word8Vector.length origBytes)))
      val () = check ("inc1 preserves original bytes 100% verbatim", prefix1 = origBytes)

      val parsed1 = Pdf.parse inc1Bytes
      val () = check ("inc1 sees rotated page 0",
                      PdfPage.rotation (Pdf.getPage (parsed1, 0)) = 90)
      val () = check ("inc1 sees Updated Rev 2 XMP title",
                      case Pdf.xmpMetadata parsed1 of
                        SOME x => #title x = SOME "Updated Rev 2"
                      | NONE => false)
      val () = check ("inc1 retains original page text",
                      Pdf.extractPageText (parsed1, 0) = "Hello Rune PDF!")

      (* Revision 3: append a second page incrementally *)
      val (mod2a, p1) = Pdf.addBlankPage (parsed1, PdfPage.a4)
      val mod2 = Pdf.updatePage (mod2a, p1, PdfPage.withRotation 180)
      val inc2Bytes = Pdf.writeIncremental {original = inc1Bytes, modified = mod2}
      val prefix2 = Word8VectorSlice.vector
        (Word8VectorSlice.slice (inc2Bytes, 0, SOME (Word8Vector.length inc1Bytes)))
      val () = check ("inc2 preserves inc1 bytes 100% verbatim", prefix2 = inc1Bytes)

      val parsed2 = Pdf.parse inc2Bytes
      val () = check ("inc2 has 2 pages", Pdf.pageCount parsed2 = 2)
      val () = check ("inc2 retains page 0 rotation 90",
                      PdfPage.rotation (Pdf.getPage (parsed2, 0)) = 90)
      val () = check ("inc2 has page 1 rotation 180",
                      PdfPage.rotation (Pdf.getPage (parsed2, 1)) = 180)

      (* Also verify incremental update on PDF 2.0 /XRef stream *)
      val orig20 = Pdf.write doc0
      val p20 = Pdf.parse orig20
      val mod20 = Pdf.updatePage (p20, 0, PdfPage.withRotation 270)
      val inc20 = Pdf.writeIncremental {original = orig20, modified = mod20}
      val pref20 = Word8VectorSlice.vector
        (Word8VectorSlice.slice (inc20, 0, SOME (Word8Vector.length orig20)))
      val () = check ("PDF 2.0 /XRef incremental preserves exact prefix", pref20 = orig20)
      val p20After = Pdf.parse inc20
      val () = check ("PDF 2.0 /XRef incremental applies rotation 270",
                      PdfPage.rotation (Pdf.getPage (p20After, 0)) = 270)
    in () end

  fun testSecurityAndErrorCases () =
    let
      (* 1. Missing %PDF- header *)
      val () = expectError ("missing header -> InvalidHeader", PdfCos.InvalidHeader,
                            fn () => Pdf.parse (Byte.stringToBytes "not a pdf"))

      (* 2. /Encrypt in classic trailer -> EncryptedDocument *)
      val encBody = "%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\n"
      val encXrefOff = String.size encBody
      val encClassic = Byte.stringToBytes
        (encBody
         ^ "xref\n0 2\n0000000000 65535 f \n0000000009 00000 n \n"
         ^ "trailer\n<< /Size 2 /Root 1 0 R /Encrypt << /Filter /Standard >> >>\n"
         ^ "startxref\n" ^ Int.toString encXrefOff ^ "\n%%EOF\n")
      val () = expectError ("/Encrypt in classic trailer -> EncryptedDocument",
                            PdfCos.EncryptedDocument,
                            fn () => Pdf.parse encClassic)

      (* 3. /Encrypt in /Type /XRef stream -> EncryptedDocument *)
      val p1 = "%PDF-2.0\n1 0 obj\n<< /Type /Catalog >>\nendobj\n"
      val offX = String.size p1
      val encXrefStm = Word8Vector.concat [
        Byte.stringToBytes (p1 ^ "2 0 obj\n<< /Type /XRef /Size 3 /W [1 1 1] /Index [0 1] "
                            ^ "/Root 1 0 R /Encrypt 9 0 R /Length 3 >>\nstream\n"),
        Word8Vector.fromList [0w0, 0w0, 0w0],
        Byte.stringToBytes ("\nendstream\nendobj\nstartxref\n" ^ Int.toString offX ^ "\n%%EOF\n")
      ]
      val () = expectError ("/Encrypt in /XRef stream -> EncryptedDocument",
                            PdfCos.EncryptedDocument,
                            fn () => Pdf.parse encXrefStm)

      (* 4. Cyclic /Prev -> InvalidXref with cyclic message *)
      val cycPrev = Byte.stringToBytes
        (encBody
         ^ "xref\n0 2\n0000000000 65535 f \n0000000009 00000 n \n"
         ^ "trailer\n<< /Size 2 /Root 1 0 R /Prev " ^ Int.toString encXrefOff ^ " >>\n"
         ^ "startxref\n" ^ Int.toString encXrefOff ^ "\n%%EOF\n")
      val cycRes =
        (ignore (Pdf.parse cycPrev); NONE)
        handle PdfCos.PdfError {code, message, ...} => SOME (code, message)
      val () = check ("cyclic /Prev self-loop -> InvalidXref (cyclic)",
                      case cycRes of
                        SOME (PdfCos.InvalidXref, msg) => String.isSubstring "cyclic" msg
                      | _ => false)

      (* 5. maxObjects exceeded -> LimitExceeded *)
      val fullBytes = Pdf.write (buildSampleDoc ())
      val tightLim : Pdf.limits = {
        maxObjects = 3, maxPages = 100,
        maxStreamBytes = 1024 * 1024, maxFilterDepth = 8, maxRefDepth = 64
      }
      val () = expectError ("maxObjects exceeded -> LimitExceeded", PdfCos.LimitExceeded,
                            fn () => Pdf.parseWithLimits tightLim fullBytes)

      (* 6. Huge xref subsection count rejected without allocation *)
      val hugeSub = Byte.stringToBytes
        ("%PDF-1.7\nxref\n0 99999999\ntrailer\n<< /Size 99999999 >>\nstartxref\n9\n%%EOF\n")
      val () = expectError ("huge xref count -> TruncatedData", PdfCos.TruncatedData,
                            fn () => Pdf.parse hugeSub)

      (* 7. Self-cyclic indirect stream /Length -> CyclicReference *)
      val pA = "%PDF-1.7\n"
      val offA = String.size pA
      val objA = "1 0 obj\n<< /Length 1 0 R >>\nstream\nabc\nendstream\nendobj\n"
      val offX2 = offA + String.size objA
      val cycLen = Byte.stringToBytes
        (pA ^ objA ^ "xref\n0 2\n0000000000 65535 f \n0000000009 00000 n \n"
         ^ "trailer\n<< /Size 2 /Root 1 0 R >>\nstartxref\n" ^ Int.toString offX2 ^ "\n%%EOF\n")
      val () = expectError ("cyclic stream /Length -> CyclicReference", PdfCos.CyclicReference,
                            fn () => Pdf.parse cycLen)
    in () end

  val tests =
    Test.describe "pdf/xref_objstm"
      [Test.it "classic-xref-roundtrip" testClassicXrefRoundTrip,
       Test.it "xref-stream-predictor12" testXrefStreamWithPredictor12,
       Test.it "objstm-compressed-objects" testObjStmCompressedObjects,
       Test.it "indirect-stream-length-forward-ref" testIndirectStreamLengthForwardRef,
       Test.it "xref-stream-w0-default-type1" testXrefStreamWidthZeroTypeDefault,
       Test.it "incremental-and-prev-chain" testIncrementalAndPrevChain,
       Test.it "security-and-error-cases" testSecurityAndErrorCases]
end

structure PdfXrefTestsMain =
  Main (struct val name = "pdf/xref_objstm" val tests = PdfXrefTests.tests end)
val () = PdfXrefTestsMain.main ()
