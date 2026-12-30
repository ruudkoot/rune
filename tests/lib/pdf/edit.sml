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

  fun testAuditHardening () =
    let
      (* 1. gcUnreachable with wrong-gen ref before valid ref must still mark child! *)
      val d0 = makeTextDoc (["GenCheck"], PdfPage.a4)
      val st0 = Pdf.store d0
      val (st1, childRef) = PdfCos.alloc (st0, PdfCos.Name "ChildAlive")
      val (st2, parentRef) = PdfCos.alloc (st1, PdfCos.Dict [("Child", PdfCos.Ref childRef)])
      val (st3, deadRef) = PdfCos.alloc (st2, PdfCos.Name "UnreachableGen0")
      val catR = Pdf.catalogRef d0
      val catD = case PdfCos.lookup (st3, catR) of SOME (PdfCos.Dict d) => d | _ => []
      val wrongParentRef = {objNum = #objNum parentRef, gen = 1}
      val wrongDeadRef = {objNum = #objNum deadRef, gen = 1}
      val catD' =
        PdfCos.dictSet (
          PdfCos.dictSet (
            PdfCos.dictSet (catD, "AA_BadParent", PdfCos.Ref wrongParentRef),
            "BB_GoodParent", PdfCos.Ref parentRef),
          "CC_BadDead", PdfCos.Ref wrongDeadRef)
      val dWired = Pdf.withStore (PdfCos.update (st3, catR, PdfCos.Dict catD')) d0
      val dGc = PdfEdit.gcUnreachable dWired
      val stGc = Pdf.store dGc
      val () = check ("gcUnreachable preserves parent & child despite earlier wrong-gen ref",
                      Option.isSome (PdfCos.lookup (stGc, parentRef))
                      andalso Option.isSome (PdfCos.lookup (stGc, childRef)))
      val () = check ("gcUnreachable collects object referenced only with wrong generation",
                      not (Option.isSome (PdfCos.lookup (stGc, deadRef))))

      (* 2. reorderPages on multi-level /Pages tree preserves inherited CropBox, Rotate & merged Resources *)
      val s0 = PdfCos.emptyStore
      val (s1, cRef) = PdfCos.alloc (s0, PdfCos.Null)
      val (s2, rootPRef) = PdfCos.alloc (s1, PdfCos.Null)
      val (s3, subPRef) = PdfCos.alloc (s2, PdfCos.Null)
      val (s4, fRef) = PdfFont.embedIntoStore (s3, PdfFont.standard14Font PdfFont.Helvetica)
      val p1Raw = Byte.stringToBytes "BT /F1 12 Tf (First) Tj ET"
      val p2Raw = Byte.stringToBytes "BT /F1 12 Tf (Second) Tj ET"
      val (s5, c1Ref) = PdfCos.alloc (s4, PdfCos.Stream {dict = [("Length", PdfCos.Int (Word8Vector.length p1Raw))], rawData = p1Raw})
      val (s6, c2Ref) = PdfCos.alloc (s5, PdfCos.Stream {dict = [("Length", PdfCos.Int (Word8Vector.length p2Raw))], rawData = p2Raw})
      (* Page 1 has its own /Resources << /XObject <<>> >> while /Font /F1 is inherited from subPRef *)
      val (s7, pg1Ref) = PdfCos.alloc (s6, PdfCos.Dict [
        ("Type", PdfCos.Name "Page"),
        ("Parent", PdfCos.Ref subPRef),
        ("Resources", PdfCos.Dict [("XObject", PdfCos.Dict [])]),
        ("Contents", PdfCos.Ref c1Ref)
      ])
      val (s8, pg2Ref) = PdfCos.alloc (s7, PdfCos.Dict [
        ("Type", PdfCos.Name "Page"),
        ("Parent", PdfCos.Ref subPRef),
        ("Contents", PdfCos.Ref c2Ref)
      ])
      val s9 = PdfCos.update (s8, subPRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Parent", PdfCos.Ref rootPRef),
        ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref pg1Ref, PdfCos.Ref pg2Ref])),
        ("Count", PdfCos.Int 2),
        ("MediaBox", PdfCos.Array (Vector.fromList [PdfCos.Int 0, PdfCos.Int 0, PdfCos.Int 500, PdfCos.Int 700])),
        ("CropBox", PdfCos.Array (Vector.fromList [PdfCos.Int 10, PdfCos.Int 20, PdfCos.Int 490, PdfCos.Int 680])),
        ("Rotate", PdfCos.Int 90),
        ("Resources", PdfCos.Dict [("Font", PdfCos.Dict [("F1", PdfCos.Ref fRef)])])
      ])
      val s10 = PdfCos.update (s9, rootPRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Pages"),
        ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref subPRef])),
        ("Count", PdfCos.Int 2)
      ])
      val s11 = PdfCos.update (s10, cRef, PdfCos.Dict [
        ("Type", PdfCos.Name "Catalog"),
        ("Pages", PdfCos.Ref rootPRef)
      ])
      val multiDoc = Pdf.parse (Pdf.write (Pdf.withStore s11 (Pdf.empty ())))
      val reord = Pdf.parse (Pdf.write (PdfEdit.reorderPages (multiDoc, [1, 0])))
      val rePg1 = Pdf.getPage (reord, 1)
      val () = check ("reorderPages preserves inherited CropBox, Rotate, and merged Resources",
                      PdfPage.rotation rePg1 = 90
                      andalso Option.isSome (PdfPage.cropBox rePg1)
                      andalso Pdf.extractPageText (reord, 1) = "First"
                      andalso Pdf.extractPageText (reord, 0) = "Second")
    in () end

  val tests =
    Test.describe "pdf/edit"
      [Test.it "merge-extract-reorder-rotate" testMergeExtractReorderRotate,
       Test.it "stamping-and-form-xobject" testStampingAndFormXObject,
       Test.it "gc-unreachable" testGcUnreachable,
       Test.it "audit-hardening" testAuditHardening]
end

structure PdfEditTestsMain =
  Main (struct val name = "pdf/edit" val tests = PdfEditTests.tests end)
val () = PdfEditTestsMain.main ()
