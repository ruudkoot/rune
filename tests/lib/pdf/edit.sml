(* libraries: test/unit geom2d image *)
(* PDF M10 Editing tests: merge, extractPages, reorderPages, rotatePages,
   pageToFormXObject, stampPage (Underlay & Overlay), stampFormXObject, and
   gcUnreachable mark-and-sweep COS cleanup. *)
structure PdfEditTests =
struct
  val check = Expect.that

  fun makeTextDoc (lines : string list, box : PdfPage.box) : Pdf.document =
    let
      val d0 = Pdf.empty ()
      val (d1, fName) = Pdf.addFont (d0, "F1", PdfFont.standard14Font PdfFont.Helvetica)
      fun addPages ([], d) = d
        | addPages (txt :: rest, d) =
            let
              val (dA, idx) = Pdf.addBlankPage (d, box)
              val dB = Pdf.updatePage (dA, idx, PdfPage.withContents [
                PdfContent.BeginText,
                PdfContent.SetFont (fName, 12.0),
                PdfContent.MoveText (72.0, 720.0),
                PdfContent.ShowText (Byte.stringToBytes txt),
                PdfContent.EndText
              ])
            in addPages (rest, dB) end
    in
      addPages (lines, d1)
    end

  fun testMergeExtractReorderRotate () =
    let
      val a = makeTextDoc (["DocA-P1", "DocA-P2"], PdfPage.a4)
      val b = makeTextDoc (["DocB-P1"], PdfPage.letter)
      val c = makeTextDoc (["DocC-P1", "DocC-P2"], PdfPage.legal)
      val merged = Pdf.parse (Pdf.write (PdfEdit.merge [a, b, c]))
      val () = check ("merge empty list = 0 pages", Pdf.pageCount (PdfEdit.merge []) = 0)
      val () = check ("merge 2+1+2 = 5 pages", Pdf.pageCount merged = 5)
      val () = check ("merged page texts preserved in exact order",
                      Pdf.extractPageText (merged, 0) = "DocA-P1"
                      andalso Pdf.extractPageText (merged, 1) = "DocA-P2"
                      andalso Pdf.extractPageText (merged, 2) = "DocB-P1"
                      andalso Pdf.extractPageText (merged, 3) = "DocC-P1"
                      andalso Pdf.extractPageText (merged, 4) = "DocC-P2")

      (* Extract subset including duplicate page index *)
      val extracted = Pdf.parse (Pdf.write (PdfEdit.extractPages (merged, [4, 2, 4])))
      val () = check ("extractPages [4,2,4] yields 3 pages", Pdf.pageCount extracted = 3)
      val () = check ("extractPages preserves exact text & distinct refs",
                      Pdf.extractPageText (extracted, 0) = "DocC-P2"
                      andalso Pdf.extractPageText (extracted, 1) = "DocB-P1"
                      andalso Pdf.extractPageText (extracted, 2) = "DocC-P2"
                      andalso #objNum (PdfPage.pageRef (Pdf.getPage (extracted, 0)))
                              <> #objNum (PdfPage.pageRef (Pdf.getPage (extracted, 2))))

      (* Reorder pages *)
      val reordered = Pdf.parse (Pdf.write (PdfEdit.reorderPages (merged, [4, 3, 2, 1, 0])))
      val () = check ("reorderPages reversed order",
                      Pdf.extractPageText (reordered, 0) = "DocC-P2"
                      andalso Pdf.extractPageText (reordered, 4) = "DocA-P1")

      (* Invalid reorder rejected *)
      val badReorder =
        (ignore (PdfEdit.reorderPages (merged, [0, 0, 1, 2, 3])); false)
        handle PdfCos.PdfError {code = PdfCos.SyntaxError, ...} => true
      val () = check ("duplicate index in reorderPages raises SyntaxError", badReorder)

      (* Rotate pages *)
      val rot1 = PdfEdit.rotatePages (merged, [0, 2], 90)
      val rot2 = PdfEdit.rotatePages (rot1, [0], ~180)
      val rotParsed = Pdf.parse (Pdf.write rot2)
      val () = check ("rotatePages 90 - 180 = 270 on p0, 90 on p2, 0 on p1",
                      PdfPage.rotation (Pdf.getPage (rotParsed, 0)) = 270
                      andalso PdfPage.rotation (Pdf.getPage (rotParsed, 1)) = 0
                      andalso PdfPage.rotation (Pdf.getPage (rotParsed, 2)) = 90)
    in () end

  fun testStampingAndFormXObject () =
    let
      val baseDoc = makeTextDoc (["BaseContent"], PdfPage.a4)
      val stampSrc = makeTextDoc (["WATERMARK"], PdfPage.a4)

      (* Stamp raw vector Underlay & Overlay *)
      val stamped1 = PdfEdit.stampPage {
        doc = baseDoc,
        pageIndex = 0,
        layer = PdfEdit.Underlay,
        ops = [PdfContent.SetFillRgb (0.9, 0.9, 0.9), PdfContent.Rect (0.0, 0.0, 100.0, 100.0), PdfContent.Fill]
      }
      val ops1 = PdfPage.parseContents (Pdf.getPage (stamped1, 0))
      val () = check ("Underlay places stamp Save..Restore before existing content",
                      case ops1 of
                        PdfContent.Save :: PdfContent.SetFillRgb _ :: _ => true
                      | _ => false)

      (* Import stampSrc page 0 as Form XObject and stamp as Overlay with affine transform *)
      val (stamped2, formRef) = PdfEdit.pageToFormXObject (stamped1, stampSrc, 0)
      val stamped3 = PdfEdit.stampFormXObject {
        doc = stamped2,
        pageIndex = 0,
        layer = PdfEdit.Overlay,
        formRef = formRef,
        transform = Geom2d.mul (Geom2d.translate (100.0, 200.0), Geom2d.scale (0.5, 0.5))
      }
      val parsed = Pdf.parse (Pdf.write stamped3)
      val txt = Pdf.extractPageText (parsed, 0)
      val () = check ("extractPageText reads both BaseContent and Form XObject WATERMARK",
                      String.isSubstring "BaseContent" txt
                      andalso String.isSubstring "WATERMARK" txt)
    in () end

  fun testGcUnreachable () =
    let
      val d0 = makeTextDoc (["Reachable"], PdfPage.a4)
      val st0 = Pdf.store d0
      val countBefore = List.length (PdfCos.objectRefs st0)
      (* Allocate 10 unreachable orphan objects in the store *)
      fun addOrphans (0, s) = s
        | addOrphans (k, s) =
            let val (s', _) = PdfCos.alloc (s, PdfCos.Dict [("Orphan", PdfCos.Int k)])
            in addOrphans (k - 1, s') end
      val dDirty = Pdf.withStore (addOrphans (10, st0)) d0
      val () = check ("10 orphans added",
                      List.length (PdfCos.objectRefs (Pdf.store dDirty)) = countBefore + 10)
      val dClean = PdfEdit.gcUnreachable dDirty
      val () = check ("gcUnreachable removes all 10 orphans",
                      List.length (PdfCos.objectRefs (Pdf.store dClean)) = countBefore)
      val parsed = Pdf.parse (Pdf.write dClean)
      val () = check ("document intact after gcUnreachable",
                      Pdf.extractPageText (parsed, 0) = "Reachable")
    in () end

  val tests =
    Test.describe "pdf/edit"
      [Test.it "merge-extract-reorder-rotate" testMergeExtractReorderRotate,
       Test.it "stamping-and-form-xobject" testStampingAndFormXObject,
       Test.it "gc-unreachable" testGcUnreachable]
end

structure PdfEditTestsMain =
  Main (struct val name = "pdf/edit" val tests = PdfEditTests.tests end)
val () = PdfEditTestsMain.main ()
