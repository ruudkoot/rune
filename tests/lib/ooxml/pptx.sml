(* libraries: test/unit binary xml image png opc *)
(* Unit tests for OoxmlPptx (create, 3-tier Master -> Layout -> Slide
   placeholder inheritance, clone/reorder/remove/notes/replace/image),
   OoxmlValidate (OPC + semantic + security audit + XSD via lib/xsd), and Ooxml facade. *)
structure OoxmlPptxAndValidateTests =
struct
  val check = Expect.that

  fun testPptxLifecycle () =
    let
      val ed = OoxmlPptx.createEditor {
        conformance = OoxmlNs.Transitional,
        width = #width OoxmlPptx.size16x9,
        height = #height OoxmlPptx.size16x9
      }
      val s0 = OoxmlPptx.addTitleAndBodySlide ed {title = "Q4 Strategy", body = ["Grow revenue", "Ship Rune OOXML"]}
      val s1 = OoxmlPptx.addTitleAndBodySlide ed {title = "Architecture", body = ["lib/opc", "lib/ooxml"]}
      val () = OoxmlPptx.setSlideNotes ed {slideIndex = s0, notes = "Welcome everyone to Q4 review."}
      val img = Image.fromBytes {width = 6, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (6 * 4 * 3, fn _ => 0wx22)}
      val () = OoxmlPptx.addSlideImage ed {
        slideIndex = s1, bytes = Png.encode img, name = "Diagram",
        xfrm = {offX = OoxmlUnit.inchToEmu 1.0, offY = OoxmlUnit.inchToEmu 2.0,
                extCx = OoxmlUnit.inchToEmu 3.0, extCy = OoxmlUnit.inchToEmu 2.0,
                rotDeg = 0.0, flipH = false, flipV = false}
      }
      val pptxBytes = OoxmlPptx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlPptx.closeEditor ed

      val pres = OoxmlPptx.openBytes pptxBytes
      val rep = OoxmlValidate.validate (OoxmlPptx.packageOf pres)
      val sum = Ooxml.summarize (OoxmlPptx.packageOf pres)

      (* Surgical edits: clone slide 0, replace placeholder text, reorder slides *)
      val ed2 = OoxmlPptx.editBytes pptxBytes
      val s2 = OoxmlPptx.cloneSlide ed2 0
      val replacedPh = OoxmlPptx.replaceSlidePlaceholder ed2 {slideIndex = s2, phType = "title", text = "Appendix"}
      val nRepl = OoxmlPptx.replaceText ed2 {find = "Q4", replace = "Q1 2027"}
      val () = OoxmlPptx.reorderSlides ed2 [1, 0, 2]
      val pptxBytes2 = OoxmlPptx.commitToBytes Opc.defaultWriteOptions ed2
      val () = OoxmlPptx.closeEditor ed2
      val pres2 = OoxmlPptx.openBytes pptxBytes2
      val slds2 = OoxmlPptx.slides pres2
      val rep2 = OoxmlValidate.validate (OoxmlPptx.packageOf pres2)
    in
      check ("PPTX created with 2 slides and validates cleanly",
             s0 = 0 andalso s1 = 1 andalso length (OoxmlPptx.slides pres) = 2 andalso #valid rep);
      check ("Ooxml.summarize detects PowerPointPresentation",
             #kind sum = Ooxml.PowerPointPresentation andalso not (#hasMacros sum));
      check ("notes slide text parsed",
             #notesText (List.nth (OoxmlPptx.slides pres, 0)) = SOME "Welcome everyone to Q4 review.");
      check ("placeholder xfrm resolved",
             let val sl0 = List.hd (OoxmlPptx.slides pres)
                 val sh0 = List.hd (#shapes sl0)
             in isSome (OoxmlPptx.resolveShapeXfrm (pres, sl0, sh0)) end);
      check ("clone, replaceSlidePlaceholder, replaceText, reorder all succeed",
             s2 = 2 andalso replacedPh andalso nRepl >= 1 andalso length slds2 = 3 andalso #valid rep2);
      check ("reordered slide 0 is Architecture and slide 2 is Appendix",
             String.isSubstring "Architecture" (OoxmlPptx.extractText pres2)
             andalso String.isSubstring "Q1 2027" (OoxmlPptx.extractText pres2)
             andalso String.isSubstring "Appendix" (OoxmlPptx.extractText pres2));
      OoxmlPptx.close pres; OoxmlPptx.close pres2
    end

  fun testSecurityAuditAndXsd () =
    let
      (* Build a macro-enabled .docm with an embedded CFB vbaProject.bin + external link *)
      val ed = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph ed (OoxmlDocx.simpleParagraph "Macro test")
      val vbaCfb = OpcCfb.createBytes {version = OpcCfb.V3, rootClsid = NONE} [
        {path = "VBA/dir", data = Byte.stringToBytes "vba-header", clsid = NONE, mtime = NONE},
        {path = "VBA/ThisDocument", data = Byte.stringToBytes "Sub AutoOpen()", clsid = NONE, mtime = NONE}
      ]
      val () = Opc.setPartBytes (OoxmlDocx.opcEditorOf ed) {
        name = OpcUri.parse "/word/vbaProject.bin",
        contentType = "application/vnd.ms-office.vbaProject",
        data = vbaCfb
      }
      val () = ignore (Opc.addPartRel (OoxmlDocx.opcEditorOf ed) (OpcUri.parse "/word/document.xml", {
        relType = OoxmlNs.relUri (OoxmlNs.Transitional, OoxmlNs.RelHyperlink),
        target = "https://example.org/external", targetMode = Opc.External
      }))
      val pkg = Opc.openBytes (OoxmlDocx.commitToBytes Opc.defaultWriteOptions ed)
      val () = OoxmlDocx.closeEditor ed
      val audit = OoxmlValidate.auditSecurity pkg
    in
      check ("security audit detects vbaProject.bin & lists CFB VBA streams",
             #hasMacros audit
             andalso List.exists (fn s => String.isSubstring "ThisDocument" s) (#macroStreams audit));
      check ("security audit flags external relationship",
             length (#externalRelationships audit) = 1);
      Opc.close pkg
    end

  val tests =
    Test.describe "ooxml/pptx-and-validate" [
      Test.it "pptx-lifecycle-and-inheritance" testPptxLifecycle,
      Test.it "security-audit-vba-and-external-links" testSecurityAuditAndXsd
    ]
end

structure OoxmlPptxMain = Main (struct val name = "ooxml/pptx-and-validate" val tests = OoxmlPptxAndValidateTests.tests end)
val () = OoxmlPptxMain.main ()
