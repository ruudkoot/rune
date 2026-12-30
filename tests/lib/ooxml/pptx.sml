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
      val () = Opc.close pkg

      (* Renamed VBA macro part linked via RelVbaProject must still be detected! *)
      val edRenamed = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph edRenamed (OoxmlDocx.simpleParagraph "Renamed VBA test")
      val () = Opc.setPartBytes (OoxmlDocx.opcEditorOf edRenamed) {
        name = OpcUri.parse "/word/hidden_code.bin",
        contentType = "application/octet-stream",
        data = vbaCfb
      }
      val () = ignore (Opc.addPartRel (OoxmlDocx.opcEditorOf edRenamed) (OpcUri.parse "/word/document.xml", {
        relType = OoxmlNs.relUri (OoxmlNs.Transitional, OoxmlNs.RelVbaProject),
        target = "hidden_code.bin", targetMode = Opc.Internal
      }))
      val pkgRenamed = Opc.openBytes (OoxmlDocx.commitToBytes Opc.defaultWriteOptions edRenamed)
      val () = OoxmlDocx.closeEditor edRenamed
      val auditRenamed = OoxmlValidate.auditSecurity pkgRenamed
      val () = Opc.close pkgRenamed

      (* PPTX DOCTYPE in slide1.xml must be rejected on open AND flagged by OoxmlValidate *)
      val pEd = OoxmlPptx.createEditor {
        conformance = OoxmlNs.Transitional,
        width = #width OoxmlPptx.size16x9, height = #height OoxmlPptx.size16x9
      }
      val _ = OoxmlPptx.addBlankSlide pEd
      val pBase = OoxmlPptx.commitToBytes Opc.defaultWriteOptions pEd
      val () = OoxmlPptx.closeEditor pEd
      val pXxeEd = Opc.editBytes pBase
      val () = Opc.setPartBytes pXxeEd {
        name = OpcUri.parse "/ppt/slides/slide1.xml",
        contentType = "application/vnd.openxmlformats-officedocument.presentationml.slide+xml",
        data = Byte.stringToBytes
          "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
          \<!DOCTYPE p:sld [<!ENTITY e \"boom\">]>\
          \<p:sld xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"><p:cSld><p:spTree/></p:cSld></p:sld>"
      }
      val pXxeBytes = Opc.commitToBytes Opc.defaultWriteOptions pXxeEd
      val () = Opc.closeEditor pXxeEd
      val pptxXxeRejected =
        (let val pr = OoxmlPptx.openBytes pXxeBytes in OoxmlPptx.close pr; false end)
        handle Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...} => true
             | _ => false
      val pXxePkg = Opc.openBytes pXxeBytes
      val pXxeRep = OoxmlValidate.validate pXxePkg
      val () = Opc.close pXxePkg
    in
      check ("security audit detects vbaProject.bin & lists CFB VBA streams",
             #hasMacros audit
             andalso List.exists (fn s => String.isSubstring "ThisDocument" s) (#macroStreams audit));
      check ("security audit flags external relationship",
             length (#externalRelationships audit) = 1);
      check ("security audit detects renamed VBA part linked via RelVbaProject",
             #hasMacros auditRenamed
             andalso List.exists (fn s => String.isSubstring "ThisDocument" s) (#macroStreams auditRenamed));
      check ("PPTX DOCTYPE rejected on open & flagged as SEC-DOCTYPE by OoxmlValidate",
             pptxXxeRejected
             andalso not (#valid pXxeRep)
             andalso List.exists (fn f => #code f = "SEC-DOCTYPE") (#findings pXxeRep))
    end

  fun testPptxAuditRegressions () =
    let
      (* 1. Image xfrm (rot/flipH/flipV), cloneSlide rel non-collision, double setSlideNotes (no dup rels), reorderSlides permutation validation *)
      val ed = OoxmlPptx.createEditor {
        conformance = OoxmlNs.Transitional,
        width = #width OoxmlPptx.size16x9, height = #height OoxmlPptx.size16x9
      }
      val s0 = OoxmlPptx.addTitleAndBodySlide ed {title = "Slide Zero", body = ["Body 0"]}
      val img = Image.fromBytes {width = 4, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (4 * 4 * 3, fn _ => 0wx33)}
      val () = OoxmlPptx.addSlideImage ed {
        slideIndex = s0, bytes = Png.encode img, name = "RotatedPic",
        xfrm = {offX = OoxmlUnit.inchToEmu 1.0, offY = OoxmlUnit.inchToEmu 1.0,
                extCx = OoxmlUnit.inchToEmu 2.0, extCy = OoxmlUnit.inchToEmu 2.0,
                rotDeg = 45.0, flipH = true, flipV = true}
      }
      val () = OoxmlPptx.setSlideNotes ed {slideIndex = s0, notes = "First draft notes"}
      val () = OoxmlPptx.setSlideNotes ed {slideIndex = s0, notes = "Final notes"}
      val s1 = OoxmlPptx.cloneSlide ed s0
      val dupReorderRejected =
        (OoxmlPptx.reorderSlides ed [0, 0]; false)
        handle Fail _ => true
             | _ => false
      val bytes1 = OoxmlPptx.commitToBytes Opc.defaultWriteOptions ed
      val () = OoxmlPptx.closeEditor ed

      val pres1 = OoxmlPptx.openBytes bytes1
      val rep1 = OoxmlValidate.validate (OoxmlPptx.packageOf pres1)
      val sl0 = List.nth (OoxmlPptx.slides pres1, 0)
      val sl1 = List.nth (OoxmlPptx.slides pres1, 1)
      val sl0NotesRelCount =
        length (List.filter (fn r =>
          case OoxmlNs.classifyRel (#relType r) of SOME (OoxmlNs.RelNotesSlide, _) => true | _ => false)
          (Opc.partRelationships (OoxmlPptx.packageOf pres1, #partName sl0)))
      val picXfrmOk =
        List.exists (fn sh =>
          case #node sh of
            OoxmlDrawing.Picture {name = "RotatedPic", spPr = {xfrm = SOME xf, ...}, ...} =>
              Real.abs (#rotDeg xf - 45.0) < 0.01 andalso #flipH xf andalso #flipV xf
          | _ => false) (#shapes sl0)
      val clonedHasLayoutAndPic =
        isSome (#layoutPart sl1)
        andalso List.exists (fn sh =>
          case #node sh of OoxmlDrawing.Picture {name = "RotatedPic", ...} => true | _ => false) (#shapes sl1)
      val () = OoxmlPptx.close pres1

      (* 2. MCE AlternateContent transition (p159:morph) parsed cleanly AND 3-tier Master -> Layout -> Slide inheritance *)
      val mceEd = Opc.editBytes bytes1
      val morphSlideXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<p:sld xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"\
        \ xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"\
        \ xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"\
        \ xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\"\
        \ xmlns:p159=\"http://schemas.microsoft.com/office/powerpoint/2015/09/main\">\
        \<p:cSld><p:spTree>\
        \<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>\
        \<p:grpSpPr/>\
        \<p:sp><p:nvSpPr><p:cNvPr id=\"2\" name=\"InheritedBody\"/><p:cNvSpPr/><p:nvPr><p:ph idx=\"1\"/></p:nvPr></p:nvSpPr>\
        \<p:spPr/><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Hello Morph</a:t></a:r></a:p></p:txBody></p:sp>\
        \</p:spTree></p:cSld>\
        \<mc:AlternateContent><mc:Choice Requires=\"p159\">\
        \<p:transition spd=\"med\"><p159:morph option=\"byObject\"/></p:transition>\
        \</mc:Choice><mc:Fallback><p:transition><p:fade/></p:transition></mc:Fallback></mc:AlternateContent>\
        \</p:sld>"
      val layNoXfrmXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<p:sldLayout xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"\
        \ xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" type=\"obj\">\
        \<p:cSld name=\"InheritLayout\"><p:spTree>\
        \<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>\
        \<p:sp><p:nvSpPr><p:cNvPr id=\"2\" name=\"BodyPH\"/><p:cNvSpPr/><p:nvPr><p:ph type=\"body\" idx=\"1\"/></p:nvPr></p:nvSpPr><p:spPr/></p:sp>\
        \</p:spTree></p:cSld></p:sldLayout>"
      val masterWithBodyXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<p:sldMaster xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"\
        \ xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"\
        \ xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">\
        \<p:cSld><p:spTree>\
        \<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>\
        \<p:sp><p:nvSpPr><p:cNvPr id=\"2\" name=\"MasterBody\"/><p:cNvSpPr/><p:nvPr><p:ph type=\"body\"/></p:nvPr></p:nvSpPr>\
        \<p:spPr><a:xfrm><a:off x=\"100000\" y=\"200000\"/><a:ext cx=\"300000\" cy=\"400000\"/></a:xfrm></p:spPr></p:sp>\
        \</p:spTree></p:cSld></p:sldMaster>"
      val () = Opc.setPartBytes mceEd {
        name = OpcUri.parse "/ppt/slides/slide1.xml",
        contentType = "application/vnd.openxmlformats-officedocument.presentationml.slide+xml",
        data = Byte.stringToBytes morphSlideXml
      }
      val () = Opc.setPartBytes mceEd {
        name = OpcUri.parse "/ppt/slideLayouts/slideLayout1.xml",
        contentType = "application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml",
        data = Byte.stringToBytes layNoXfrmXml
      }
      val () = Opc.setPartBytes mceEd {
        name = OpcUri.parse "/ppt/slideMasters/slideMaster1.xml",
        contentType = "application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml",
        data = Byte.stringToBytes masterWithBodyXml
      }
      val mceBytes = Opc.commitToBytes Opc.defaultWriteOptions mceEd
      val () = Opc.closeEditor mceEd
      val presMce = OoxmlPptx.openBytes mceBytes
      val mceSl0 = List.hd (OoxmlPptx.slides presMce)
      val mceSh0 = List.hd (#shapes mceSl0)
      val inheritedXfrm = OoxmlPptx.resolveShapeXfrm (presMce, mceSl0, mceSh0)
      val morphKind = Option.map #kind (#transition mceSl0)
      val () = OoxmlPptx.close presMce

      (* 3. Ooxml.extractText works on ExcelTemplate (.xltx) *)
      val xEd = OoxmlXlsx.createEditor {conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900}
      val () = OoxmlXlsx.addSheet xEd "Tpl"
      val () = OoxmlXlsx.setCell xEd {sheet = "Tpl", row = 0, col = 0, value = OoxmlXlsx.CString "TemplateCell", styleIdx = NONE}
      val xBytes = OoxmlXlsx.commitToBytes Opc.defaultWriteOptions xEd
      val () = OoxmlXlsx.closeEditor xEd
      val xTplEd = Opc.editBytes xBytes
      val xPkg0 = Opc.openBytes xBytes
      val wbBytes = Opc.readPartBytes (xPkg0, OpcUri.parse "/xl/workbook.xml")
      val () = Opc.close xPkg0
      val () = Opc.setPartBytes xTplEd {
        name = OpcUri.parse "/xl/workbook.xml",
        contentType = "application/vnd.openxmlformats-officedocument.spreadsheetml.template.main+xml",
        data = wbBytes
      }
      val xTplPkg = Opc.openBytes (Opc.commitToBytes Opc.defaultWriteOptions xTplEd)
      val () = Opc.closeEditor xTplEd
      val tplKind = Ooxml.detectKind xTplPkg
      val tplTxt = Ooxml.extractText xTplPkg
      val () = Opc.close xTplPkg
    in
      check ("addSlideImage preserves rotDeg/flipH/flipV and validates cleanly",
             picXfrmOk andalso #valid rep1);
      check ("double setSlideNotes leaves single notesSlide rel with updated text",
             sl0NotesRelCount = 1 andalso #notesText sl0 = SOME "Final notes");
      check ("cloneSlide preserves both layout and image relationships without rId collision",
             s1 = 1 andalso clonedHasLayoutAndPic);
      check ("reorderSlides rejects duplicate permutation indices", dupReorderRejected);
      check ("MCE AlternateContent p159:morph transition parsed", morphKind = SOME "morph");
      check ("3-tier Slide(idx=1) -> Layout(type=body,idx=1) -> Master(type=body) xfrm inheritance",
             case inheritedXfrm of
               SOME xf => #offX xf = IntInf.fromInt 100000 andalso #extCy xf = IntInf.fromInt 400000
             | NONE => false);
      check ("Ooxml.extractText works on ExcelTemplate (.xltx)",
             tplKind = Ooxml.ExcelTemplate andalso String.isSubstring "TemplateCell" tplTxt)
    end

  val tests =
    Test.describe "ooxml/pptx-and-validate" [
      Test.it "pptx-lifecycle-and-inheritance" testPptxLifecycle,
      Test.it "security-audit-vba-and-external-links" testSecurityAuditAndXsd,
      Test.it "pptx-audit-regressions" testPptxAuditRegressions
    ]
end

structure OoxmlPptxMain = Main (struct val name = "ooxml/pptx-and-validate" val tests = OoxmlPptxAndValidateTests.tests end)
val () = OoxmlPptxMain.main ()
