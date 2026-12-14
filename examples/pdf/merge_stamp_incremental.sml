(* Standalone example: PDF 1.7 (classic xref) and PDF 2.0 (/ObjStm + /XRef)
   round-trip parsing, PdfPage.parseContents operator inspection, PdfEdit.merge,
   page rotation, Form XObject watermark creation & stamping (stampFormXObject +
   stampPage), unreachable COS garbage collection (gcUnreachable), clean /XRef
   serialization, and exact-prefix incremental updates (Pdf.writeIncremental). *)
structure PdfMergeStampIncrementalExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("merge_stamp_incremental failed: " ^ msg)

  fun hasPrefixStr (bytes : Word8Vector.vector, prefix : string) : bool =
    let
      val n = String.size prefix
      fun loop i =
        if i >= n then true
        else if Word8.toInt (Word8Vector.sub (bytes, i)) <> Char.ord (String.sub (prefix, i))
        then false
        else loop (i + 1)
    in
      Word8Vector.length bytes >= n andalso loop 0
    end

  fun hasExactBytePrefix (full : Word8Vector.vector, prefix : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length prefix
      fun loop i =
        if i >= n then true
        else if Word8Vector.sub (full, i) <> Word8Vector.sub (prefix, i) then false
        else loop (i + 1)
    in
      Word8Vector.length full >= n andalso loop 0
    end

  fun containsSubstr (haystack : string, needle : string) : bool =
    let
      val hn = String.size haystack
      val nn = String.size needle
      fun matchAt (i, j) =
        if j >= nn then true
        else if String.sub (haystack, i + j) <> String.sub (needle, j) then false
        else matchAt (i, j + 1)
      fun scan i =
        if i + nn > hn then false
        else if matchAt (i, 0) then true
        else scan (i + 1)
    in
      nn = 0 orelse scan 0
    end

  fun rectCw (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x0, y0))]

  fun rectCcw (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))]

  (* Author a compact geometric TrueType font covering printable ASCII (0x20..0x7E). *)
  fun buildAsciiFont () : OpenType.font =
    let
      fun mkGlyph (cp : int) : OpenTypeOutline.glyph_spec =
        if cp = 0x20 then
          {name = "space", codepoints = [0x20], advanceWidth = 280, lsb = 0, contours = []}
        else
          let
            val isTall = (cp >= 0x41 andalso cp <= 0x5A) orelse (cp >= 0x30 andalso cp <= 0x39)
            val h = if isTall then 700.0 else 500.0
            val w = if cp = Char.ord #"i" orelse cp = Char.ord #"l" orelse cp = Char.ord #"."
                    then 250.0 else 460.0
            val x1 = 60.0 + w
            val contours =
              if w > 300.0 then
                [rectCw (60.0, 0.0, x1, h), rectCcw (140.0, 90.0, x1 - 80.0, h - 90.0)]
              else
                [rectCw (60.0, 0.0, x1, h)]
          in
            {
              name = "u" ^ Int.toString cp,
              codepoints = [cp],
              advanceWidth = Real.round (x1 + 60.0),
              lsb = 60,
              contours = contours
            }
          end
    in
      OpenTypeOutline.createTrueType {
        familyName = "RuneDocSans",
        styleName = "Regular",
        postScriptName = "RuneDocSans-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 100,
        glyphs = List.tabulate (95, fn i => mkGlyph (0x20 + i))
      }
    end

  fun countTextOps (ops : PdfContent.op_code list) : int =
    List.foldl (fn (opC, acc) =>
      case opC of
        PdfContent.ShowText _ => acc + 1
      | PdfContent.ShowTextAdjusted _ => acc + 1
      | _ => acc) 0 ops

  fun main () =
    let
      val otFont = buildAsciiFont ()

      (* 1. Author a 1-page PDF 1.7 document using ClassicXref. *)
      val fh17 = PdfFont.fromOpenType otFont
      val (d17a, p17) = Pdf.addBlankPage (Pdf.empty (), PdfPage.letter)
      val (d17b, f17) = Pdf.addFont (d17a, "F1", fh17)
      val ops17 : PdfContent.op_code list = [
        PdfContent.Save,
        PdfContent.SetStrokeRgb (0.15, 0.25, 0.45),
        PdfContent.SetLineWidth 1.5,
        PdfContent.Rect (48.0, 48.0, 516.0, 696.0),
        PdfContent.Stroke,
        PdfContent.Restore,
        PdfContent.BeginText,
        PdfContent.SetFillRgb (0.10, 0.12, 0.18),
        PdfContent.SetFont (f17, 18.0),
        PdfContent.MoveText (72.0, 700.0),
        PdfContent.ShowText (PdfFont.encodeUtf8 (fh17, "PDF 1.7 Cover Sheet")),
        PdfContent.EndText
      ]
      val doc17 = Pdf.updatePage (d17b, p17, PdfPage.withContents ops17)
      val bytes17 = Pdf.writeWith {
        version = Pdf.Pdf1_7,
        xref = Pdf.ClassicXref,
        compressStreams = true,
        deterministicId = true
      } doc17
      val () = need (hasPrefixStr (bytes17, "%PDF-1.7"), "expected %PDF-1.7 header")

      (* 2. Author a 2-page PDF 2.0 document using XrefStream + ObjStm. *)
      val fh20 = PdfFont.fromOpenType otFont
      val (d20a, p20a) = Pdf.addBlankPage (Pdf.empty (), PdfPage.a4)
      val (d20b, p20b) = Pdf.addBlankPage (d20a, PdfPage.a4)
      val (d20c, f20) = Pdf.addFont (d20b, "F1", fh20)
      val curveSegs = [
        Geom2d.SegLine (Geom2d.pt (72.0, 620.0), Geom2d.pt (180.0, 620.0)),
        Geom2d.SegQuad (Geom2d.pt (180.0, 620.0), Geom2d.pt (260.0, 680.0), Geom2d.pt (340.0, 620.0)),
        Geom2d.SegArc {
          from = Geom2d.pt (340.0, 620.0),
          rx = 40.0, ry = 24.0,
          xAxisRotationDeg = 0.0,
          largeArc = false, sweep = true,
          to = Geom2d.pt (420.0, 620.0)
        }
      ]
      val ops20a : PdfContent.op_code list =
        [
          PdfContent.BeginText,
          PdfContent.SetFillRgb (0.10, 0.16, 0.24),
          PdfContent.SetFont (f20, 16.0),
          PdfContent.MoveText (72.0, 760.0),
          PdfContent.ShowText (PdfFont.encodeUtf8 (fh20, "PDF 2.0 Chapter One")),
          PdfContent.EndText,
          PdfContent.Save,
          PdfContent.SetStrokeRgb (0.10, 0.48, 0.55),
          PdfContent.SetLineWidth 2.0
        ] @ PdfContent.fromGeom2dSegments curveSegs @ [
          PdfContent.Stroke,
          PdfContent.Restore
        ]
      val ops20b : PdfContent.op_code list = [
        PdfContent.BeginText,
        PdfContent.SetFillRgb (0.10, 0.16, 0.24),
        PdfContent.SetFont (f20, 16.0),
        PdfContent.MoveText (72.0, 760.0),
        PdfContent.ShowText (PdfFont.encodeUtf8 (fh20, "PDF 2.0 Chapter Two")),
        PdfContent.EndText
      ]
      val d20d = Pdf.updatePage (d20c, p20a, PdfPage.withContents ops20a)
      val doc20 = Pdf.updatePage (d20d, p20b, PdfPage.withContents ops20b)
      val bytes20 = Pdf.writeWith {
        version = Pdf.Pdf2_0,
        xref = Pdf.XrefStream {useObjectStreams = true},
        compressStreams = true,
        deterministicId = true
      } doc20
      val () = need (hasPrefixStr (bytes20, "%PDF-2.0"), "expected %PDF-2.0 header")

      (* 3. Author a 1-page vector watermark badge document. *)
      val fhBadge = PdfFont.fromOpenType otFont
      val badgeBox : PdfPage.box = {llx = 0.0, lly = 0.0, urx = 200.0, ury = 56.0}
      val (bDoc0, bPage) = Pdf.addBlankPage (Pdf.empty (), badgeBox)
      val (bDoc1, fBadge) = Pdf.addFont (bDoc0, "FB", fhBadge)
      val badgeFrameSegs = [
        Geom2d.SegLine (Geom2d.pt (10.0, 4.0), Geom2d.pt (190.0, 4.0)),
        Geom2d.SegArc {
          from = Geom2d.pt (190.0, 4.0), rx = 6.0, ry = 6.0,
          xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
          to = Geom2d.pt (196.0, 10.0)
        },
        Geom2d.SegLine (Geom2d.pt (196.0, 10.0), Geom2d.pt (196.0, 46.0)),
        Geom2d.SegLine (Geom2d.pt (196.0, 46.0), Geom2d.pt (10.0, 52.0)),
        Geom2d.SegLine (Geom2d.pt (10.0, 52.0), Geom2d.pt (4.0, 46.0)),
        Geom2d.SegLine (Geom2d.pt (4.0, 46.0), Geom2d.pt (4.0, 10.0)),
        Geom2d.SegLine (Geom2d.pt (4.0, 10.0), Geom2d.pt (10.0, 4.0))
      ]
      val badgeOps : PdfContent.op_code list =
        [
          PdfContent.Save,
          PdfContent.SetStrokeRgb (0.76, 0.18, 0.16),
          PdfContent.SetLineWidth 1.75
        ] @ PdfContent.fromGeom2dSegments badgeFrameSegs @ [
          PdfContent.CloseStroke,
          PdfContent.Restore,
          PdfContent.BeginText,
          PdfContent.SetFillRgb (0.76, 0.18, 0.16),
          PdfContent.SetFont (fBadge, 12.0),
          PdfContent.MoveText (22.0, 22.0),
          PdfContent.ShowText (PdfFont.encodeUtf8 (fhBadge, "STAMPED ARCHIVE")),
          PdfContent.EndText
        ]
      val badgeDoc = Pdf.updatePage (bDoc1, bPage, PdfPage.withContents badgeOps)

      (* 4. Parse both serialized PDFs and inspect their content streams. *)
      val parsed17 = Pdf.parse bytes17
      val parsed20 = Pdf.parse bytes20
      val () = need (Pdf.version parsed17 = Pdf.Pdf1_7 andalso Pdf.pageCount parsed17 = 1,
                     "parsed PDF 1.7 metadata mismatch")
      val () = need (Pdf.version parsed20 = Pdf.Pdf2_0 andalso Pdf.pageCount parsed20 = 2,
                     "parsed PDF 2.0 metadata mismatch")

      val inspectedOps17 = PdfPage.parseContents (Pdf.getPage (parsed17, 0))
      val inspectedOps20 = PdfPage.parseContents (Pdf.getPage (parsed20, 0))
      val () = need (List.length inspectedOps17 >= 10 andalso countTextOps inspectedOps17 = 1,
                     "PDF 1.7 content stream inspection failed")
      val () = need (List.length inspectedOps20 >= 10 andalso countTextOps inspectedOps20 = 1,
                     "PDF 2.0 content stream inspection failed")

      (* 5. Merge documents (1 + 2 = 3 pages) and rotate page 1 by 90 degrees. *)
      val merged = PdfEdit.merge [parsed17, parsed20]
      val () = need (Pdf.pageCount merged = 3 andalso Pdf.version merged = Pdf.Pdf2_0,
                     "merged document should be 3-page PDF 2.0")
      val rotated = PdfEdit.rotatePages (merged, [1], 90)
      val () = need (PdfPage.rotation (Pdf.getPage (rotated, 0)) = 0
                     andalso PdfPage.rotation (Pdf.getPage (rotated, 1)) = 90
                     andalso PdfPage.rotation (Pdf.getPage (rotated, 2)) = 0,
                     "page rotation mismatch after rotatePages")

      (* 6. Import badge as Form XObject and stamp across pages via stampFormXObject & stampPage. *)
      val (withForm, formRef) = PdfEdit.pageToFormXObject (rotated, badgeDoc, 0)
      val xformTilt = Geom2d.mul (Geom2d.translate (340.0, 680.0), Geom2d.rotateDeg 12.0)
      val xformFlat = Geom2d.translate (340.0, 720.0)

      val stamped1 = PdfEdit.stampFormXObject {
        doc = withForm, pageIndex = 0, layer = PdfEdit.Overlay,
        formRef = formRef, transform = xformTilt
      }
      val stamped2 = PdfEdit.stampFormXObject {
        doc = stamped1, pageIndex = 1, layer = PdfEdit.Overlay,
        formRef = formRef, transform = xformTilt
      }
      val stamped3 = PdfEdit.stampFormXObject {
        doc = stamped2, pageIndex = 2, layer = PdfEdit.Underlay,
        formRef = formRef, transform = xformFlat
      }
      val headerBarOps : PdfContent.op_code list = [
        PdfContent.SetFillRgb (0.93, 0.95, 0.98),
        PdfContent.Rect (48.0, 740.0, 500.0, 6.0),
        PdfContent.Fill
      ]
      val stamped4 = PdfEdit.stampPage {
        doc = stamped3, pageIndex = 0, layer = PdfEdit.Underlay, ops = headerBarOps
      }
      val stamped5 = PdfEdit.stampPage {
        doc = stamped4, pageIndex = 2, layer = PdfEdit.Overlay, ops = headerBarOps
      }

      (* 7. Garbage-collect unreachable COS objects and write clean /XRef PDF 2.0. *)
      val objsBeforeGc = List.length (PdfCos.objectRefs (Pdf.store stamped5))
      val cleanDoc = PdfEdit.gcUnreachable stamped5
      val objsAfterGc = List.length (PdfCos.objectRefs (Pdf.store cleanDoc))
      val () = need (objsAfterGc < objsBeforeGc,
                     "gcUnreachable should reclaim superseded content streams")
      val () = need (PdfValidate.isValid PdfValidate.ProfilePdf2_0 cleanDoc,
                     "merged/stamped clean document failed PDF 2.0 validation")

      val cleanPdfBytes = Pdf.writeWith {
        version = Pdf.Pdf2_0,
        xref = Pdf.XrefStream {useObjectStreams = true},
        compressStreams = true,
        deterministicId = true
      } cleanDoc

      (* 8. Append an incremental revision preserving the exact byte prefix of cleanPdfBytes. *)
      val revBase = Pdf.parse cleanPdfBytes
      val fhInc = PdfFont.fromOpenType otFont
      val (rev1, p3Idx) = Pdf.addBlankPage (revBase, PdfPage.a4)
      val (rev2, fInc) = Pdf.addFont (rev1, "FInc", fhInc)
      val addendumOps : PdfContent.op_code list = [
        PdfContent.BeginText,
        PdfContent.SetFillRgb (0.10, 0.30, 0.15),
        PdfContent.SetFont (fInc, 15.0),
        PdfContent.MoveText (72.0, 740.0),
        PdfContent.ShowText (PdfFont.encodeUtf8 (fhInc, "Incremental Revision Addendum")),
        PdfContent.EndText
      ]
      val rev3 = Pdf.updatePage (rev2, p3Idx, PdfPage.withContents addendumOps)
      val rev4 = PdfEdit.stampPage {
        doc = rev3,
        pageIndex = 0,
        layer = PdfEdit.Overlay,
        ops = [
          PdfContent.SetStrokeRgb (0.10, 0.50, 0.25),
          PdfContent.SetLineWidth 1.0,
          PdfContent.MoveTo (48.0, 36.0),
          PdfContent.LineTo (564.0, 36.0),
          PdfContent.Stroke
        ]
      }
      val revXmp : Pdf.xmp_info = {
        title = SOME "Merged Archival Packet (Rev 2)",
        authors = ["Rune PDF Editor"],
        subject = SOME "Incremental revision appended over merged PDF",
        keywords = ["merge", "stamp", "incremental"],
        creatorTool = SOME "Rune merge_stamp_incremental",
        producer = SOME "Rune lib/pdf",
        createDate = SOME "2026-12-07T12:00:00Z",
        modifyDate = SOME "2026-12-07T12:05:00Z",
        pdfaPart = NONE
      }
      val revModified = Pdf.withXmpMetadata revXmp rev4

      val incPdfBytes = Pdf.writeIncremental {
        original = cleanPdfBytes,
        modified = revModified
      }

      val prefixPreserved = hasExactBytePrefix (incPdfBytes, cleanPdfBytes)
      val () = need (prefixPreserved andalso Word8Vector.length incPdfBytes > Word8Vector.length cleanPdfBytes,
                     "incremental update did not preserve exact original byte prefix")

      (* 9. Re-parse the incremental PDF and verify pages, rotations, XMP, and text. *)
      val reparsedInc = Pdf.parse incPdfBytes
      val () = need (Pdf.pageCount reparsedInc = 4, "incremental PDF page count <> 4")
      val () = need (PdfPage.rotation (Pdf.getPage (reparsedInc, 1)) = 90,
                     "incremental PDF lost page 1 rotation")
      val () = need (PdfValidate.isValid PdfValidate.ProfilePdf2_0 reparsedInc,
                     "re-parsed incremental PDF failed PDF 2.0 validation")

      val txt0 = Pdf.extractPageText (reparsedInc, 0)
      val txt1 = Pdf.extractPageText (reparsedInc, 1)
      val txt2 = Pdf.extractPageText (reparsedInc, 2)
      val txt3 = Pdf.extractPageText (reparsedInc, 3)

      val () = need (containsSubstr (txt0, "PDF 1.7 Cover Sheet")
                     andalso containsSubstr (txt0, "STAMPED ARCHIVE"),
                     "page 0 missing original text or stamped Form XObject text")
      val () = need (containsSubstr (txt1, "PDF 2.0 Chapter One")
                     andalso containsSubstr (txt1, "STAMPED ARCHIVE"),
                     "page 1 missing chapter text or stamped Form XObject text")
      val () = need (containsSubstr (txt2, "PDF 2.0 Chapter Two")
                     andalso containsSubstr (txt2, "STAMPED ARCHIVE"),
                     "page 2 missing chapter text or stamped Form XObject text")
      val () = need (containsSubstr (txt3, "Incremental Revision Addendum"),
                     "page 3 missing incremental addendum text")

      val incXmpTitle =
        case Pdf.xmpMetadata reparsedInc of
          SOME info => Option.getOpt (#title info, "")
        | NONE => raise Fail "incremental PDF missing XMP metadata"
      val () = need (incXmpTitle = "Merged Archival Packet (Rev 2)",
                     "incremental XMP title mismatch")

      val cleanLen = Word8Vector.length cleanPdfBytes
      val incLen = Word8Vector.length incPdfBytes
    in
      print "PDF Merge, Stamp & Incremental Update Example\n";
      print ("  inputs: pdf1.7(classic, pages=1, bytes=" ^ Int.toString (Word8Vector.length bytes17) ^
             ", ops=" ^ Int.toString (List.length inspectedOps17) ^
             ") + pdf2.0(objstm, pages=2, bytes=" ^ Int.toString (Word8Vector.length bytes20) ^
             ", ops=" ^ Int.toString (List.length inspectedOps20) ^ ")\n");
      print ("  merged-stamped: pages=" ^ Int.toString (Pdf.pageCount cleanDoc) ^
             " rotPage1=" ^ Int.toString (PdfPage.rotation (Pdf.getPage (cleanDoc, 1))) ^
             "deg formXObj=true\n");
      print ("  gc-clean-xref: objects " ^ Int.toString objsBeforeGc ^ "->" ^
             Int.toString objsAfterGc ^ " bytes=" ^ Int.toString cleanLen ^ " validPdf20=true\n");
      print ("  incremental: prefixExact=" ^ Bool.toString prefixPreserved ^
             " deltaBytes=+" ^ Int.toString (incLen - cleanLen) ^
             " totalBytes=" ^ Int.toString incLen ^
             " pages=" ^ Int.toString (Pdf.pageCount reparsedInc) ^ "\n");
      print ("  verified: xmp=\"" ^ incXmpTitle ^
             "\" textIntegrity=(p0+badge, p1+badge, p2+badge, p3-addendum)\n")
    end
end

val () = PdfMergeStampIncrementalExample.main ()
