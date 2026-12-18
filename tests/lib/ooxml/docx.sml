(* libraries: test/unit binary xml calendar image png zip opc *)
(* Unit tests for OoxmlDocx: Transitional & Strict creation, style cascade,
   tables, headers/footers, footnotes, comments, OMML math, embedded PNG,
   merge fields, SDT content controls, tracked changes accept/reject, and
   zero-recompression lossless surgical editing. *)
structure OoxmlDocxTests =
struct
  val check = Expect.that

  fun testCreateReadAndSurgicalEdit () =
    let
      val ed = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph ed (OoxmlDocx.styledParagraph {
        styleId = SOME "Heading1",
        runs = [OoxmlDocx.simpleRun "Annual Report"]
      })
      val () = OoxmlDocx.appendParagraph ed {
        props = OoxmlDocx.emptyParaProps,
        inlines = [
          OoxmlDocx.IRun (OoxmlDocx.simpleRun "Prepared for "),
          OoxmlDocx.ISimpleField {instr = " MERGEFIELD ClientName ", children = [OoxmlDocx.IRun (OoxmlDocx.simpleRun "<<ClientName>>")], raw = NONE},
          OoxmlDocx.IRun (OoxmlDocx.simpleRun " with formula "),
          OoxmlDocx.IMath (OoxmlMath.fromLatex {isParagraph = false} "E = mc^2")
        ],
        raw = NONE
      }
      val () = OoxmlDocx.appendParagraph ed {
        props = OoxmlDocx.emptyParaProps,
        inlines = [
          OoxmlDocx.ISdtInline {tag = SOME "status", alias = SOME "Status", xpathBinding = NONE,
                                children = [OoxmlDocx.IRun (OoxmlDocx.simpleRun "DRAFT")], raw = NONE},
          OoxmlDocx.IRun (OoxmlDocx.simpleRun " "),
          OoxmlDocx.IIns {id = 10, author = "Alice", date = NONE, children = [OoxmlDocx.IRun (OoxmlDocx.simpleRun "approved")]},
          OoxmlDocx.IDel {id = 11, author = "Alice", date = NONE, children = [OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RDelText "pending"], raw = NONE}]}
        ],
        raw = NONE
      }
      val () = OoxmlDocx.appendTable ed (OoxmlDocx.simpleTable [["Metric", "Value"], ["Revenue", "$10M"]])
      val img = Image.fromBytes {width = 8, height = 8, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (8 * 8 * 3, fn _ => 0wx44)}
      val pngBytes = Png.encode img
      val wd = OoxmlDocx.addImage ed {bytes = pngBytes, name = "Logo", descr = "Company Logo", cx = NONE, cy = NONE}
      val () = OoxmlDocx.appendParagraph ed {
        props = OoxmlDocx.emptyParaProps,
        inlines = [OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RDrawing wd], raw = NONE}],
        raw = NONE
      }
      val cId = OoxmlDocx.addComment ed {author = "Reviewer", initials = SOME "RV", date = SOME DateTime.unixEpochInstant, text = "Looks great!"}
      val fId = OoxmlDocx.addFootnote ed "Audited under IFRS."
      val () = OoxmlDocx.setHeader ed {kind = "default", blocks = [OoxmlDocx.BParagraph (OoxmlDocx.simpleParagraph "ACME Corp Header")]}
      val () = OoxmlDocx.setFooter ed {kind = "default", blocks = [OoxmlDocx.BParagraph (OoxmlDocx.simpleParagraph "Confidential Footer")]}

      val bytes0 = Opc.commitToBytes Opc.reproducibleWriteOptions (OoxmlDocx.opcEditorOf ed)
      val _ = bytes0
      val docxBytes = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlDocx.closeEditor ed

      val doc = OoxmlDocx.openBytes docxBytes
      val rep = OoxmlValidate.validate (OoxmlDocx.packageOf doc)
      val p0 = case OoxmlDocx.bodyBlocks doc of OoxmlDocx.BParagraph p :: _ => p | _ => OoxmlDocx.simpleParagraph ""
      val r0 = case #inlines p0 of OoxmlDocx.IRun r :: _ => r | _ => OoxmlDocx.simpleRun ""
      val resolvedRPr = OoxmlDocx.resolveRunProps doc (p0, r0)

      (* Capture compressed PNG bytes before surgical edit *)
      val z0 = Zip.openBytes docxBytes
      val pngComp0 = Zip.readRawCompressed (z0, Option.valOf (Zip.find (z0, "word/media/image1.png")))
      val () = Zip.close z0

      (* Surgical update: fill merge field, update SDT, update table cell, accept revisions *)
      val ed2 = OoxmlDocx.editBytes docxBytes
      val nMerge = OoxmlDocx.fillMergeFields ed2 [("ClientName", "Contoso Ltd")]
      val nSdt = OoxmlDocx.setSdtTextByTag ed2 {tag = "status", text = "FINAL"}
      val () = OoxmlDocx.setTableCellText ed2 {tableIndex = 0, row = 1, col = 1, text = "$12M"}
      val nRev = OoxmlDocx.acceptAllRevisions ed2
      val docxBytes2 = OoxmlDocx.commitToBytes Opc.defaultWriteOptions ed2
      val () = OoxmlDocx.closeEditor ed2

      val z1 = Zip.openBytes docxBytes2
      val pngComp1 = Zip.readRawCompressed (z1, Option.valOf (Zip.find (z1, "word/media/image1.png")))
      val () = Zip.close z1

      val doc2 = OoxmlDocx.openBytes docxBytes2
      val txt2 = OoxmlDocx.extractText doc2
      val rep2 = OoxmlValidate.validate (OoxmlDocx.packageOf doc2)

      (* Strict ISO/IEC 29500-1 creation & Transitional -> Strict conversion *)
      val edStrict = OoxmlDocx.createEditor {conformance = OoxmlNs.Strict}
      val () = OoxmlDocx.appendParagraph edStrict (OoxmlDocx.simpleParagraph "ISO 29500 Strict")
      val strictBytes = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions edStrict
      val () = OoxmlDocx.closeEditor edStrict
      val strictDoc = OoxmlDocx.openBytes strictBytes
      val convertedStrict = Ooxml.convertConformance OoxmlNs.Strict (OoxmlDocx.packageOf doc2)
      val convDoc = OoxmlDocx.openBytes convertedStrict
    in
      check ("DOCX validates cleanly", #valid rep);
      check ("Heading1 style cascade resolves bold=true sz=32",
             #bold resolvedRPr = SOME true andalso #sizeHalfPt resolvedRPr = SOME 32);
      check ("headers, footers, comments, footnotes parsed",
             length (OoxmlDocx.headers doc) = 1 andalso length (OoxmlDocx.footers doc) = 1
             andalso length (OoxmlDocx.comments doc) = 1 andalso length (OoxmlDocx.footnotes doc) = 1
             andalso cId > 0 andalso fId > 0);
      check ("surgical edits hit merge field, SDT, and 2 tracked changes",
             nMerge = 1 andalso nSdt = 1 andalso nRev = 2);
      check ("surgical edit copied untouched PNG compressed bytes raw", pngComp0 = pngComp1);
      check ("updated text reflects all surgical edits",
             String.isSubstring "Contoso Ltd" txt2
             andalso String.isSubstring "FINAL" txt2
             andalso String.isSubstring "$12M" txt2
             andalso String.isSubstring "approved" txt2
             andalso not (String.isSubstring "pending" txt2));
      check ("updated DOCX validates cleanly", #valid rep2);
      check ("Strict DOCX created & detected as Strict",
             OoxmlDocx.conformanceOf strictDoc = OoxmlNs.Strict
             andalso OoxmlDocx.extractText strictDoc = "ISO 29500 Strict");
      check ("Transitional -> Strict conversion preserves text",
             OoxmlDocx.conformanceOf convDoc = OoxmlNs.Strict
             andalso String.isSubstring "Contoso Ltd" (OoxmlDocx.extractText convDoc));
      OoxmlDocx.close doc; OoxmlDocx.close doc2; OoxmlDocx.close strictDoc; OoxmlDocx.close convDoc
    end

  val tests =
    Test.describe "ooxml/docx" [
      Test.it "create-read-and-surgical-edit" testCreateReadAndSurgicalEdit
    ]
end

structure OoxmlDocxMain = Main (struct val name = "ooxml/docx" val tests = OoxmlDocxTests.tests end)
val () = OoxmlDocxMain.main ()
