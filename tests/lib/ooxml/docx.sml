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

  fun testSecurityAndConformanceRegressions () =
    let
      (* 1. DOCTYPE / XXE in /word/document.xml rejected on open AND flagged by OoxmlValidate even under lenientReadOptions *)
      val baseEd = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph baseEd (OoxmlDocx.simpleParagraph "Base")
      val baseBytes = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions baseEd
      val () = OoxmlDocx.closeEditor baseEd

      val xxeEd = Opc.editBytes baseBytes
      val xxeXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<!DOCTYPE w:document [<!ENTITY xxe \"secret\">]>\
        \<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">\
        \<w:body><w:p><w:r><w:t>&xxe;</w:t></w:r></w:p></w:body></w:document>"
      val () = Opc.setPartBytes xxeEd {
        name = OpcUri.parse "/word/document.xml",
        contentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml",
        data = Byte.stringToBytes xxeXml
      }
      val xxeBytes = Opc.commitToBytes Opc.defaultWriteOptions xxeEd
      val () = Opc.closeEditor xxeEd

      val xxeRejectedOnOpen =
        (let val d = OoxmlDocx.openBytes xxeBytes in OoxmlDocx.close d; false end)
        handle Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...} => true
             | _ => false
      val xxePkgStrict = Opc.openBytes xxeBytes
      val xxeRepStrict = OoxmlValidate.validate xxePkgStrict
      val () = Opc.close xxePkgStrict
      val xxePkgLenient = Opc.openBytesWith Opc.lenientReadOptions xxeBytes
      val xxeRepLenient = OoxmlValidate.validate xxePkgLenient
      val () = Opc.close xxePkgLenient

      (* 2. Cyclic basedOn style chain + default style inheritance + Strict w:ind start/end + overflow gridSpan + numbering lvlOverride & Roman DoS guard *)
      val advEd = Opc.editBytes baseBytes
      val cycStylesXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<w:styles xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">\
        \<w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\">\
        \<w:pPr><w:jc w:val=\"both\"/></w:pPr><w:rPr><w:sz w:val=\"24\"/></w:rPr></w:style>\
        \<w:style w:type=\"paragraph\" w:styleId=\"CycA\"><w:basedOn w:val=\"CycB\"/></w:style>\
        \<w:style w:type=\"paragraph\" w:styleId=\"CycB\"><w:basedOn w:val=\"CycA\"/></w:style>\
        \</w:styles>"
      val numXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<w:numbering xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">\
        \<w:abstractNum w:abstractNumId=\"1\">\
        \<w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"upperRoman\"/><w:lvlText w:val=\"%1.\"/></w:lvl>\
        \</w:abstractNum>\
        \<w:num w:numId=\"1\"><w:abstractNumId w:val=\"1\"/>\
        \<w:lvlOverride w:ilvl=\"0\"><w:startOverride w:val=\"5\"/></w:lvlOverride></w:num>\
        \</w:numbering>"
      val advDocXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\
        \<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">\
        \<w:body>\
        \<w:p><w:pPr><w:ind w:start=\"720\" w:end=\"360\"/></w:pPr><w:r><w:t>Default styled</w:t></w:r></w:p>\
        \<w:p><w:pPr><w:pStyle w:val=\"CycA\"/></w:pPr><w:r><w:t>Cycle</w:t></w:r></w:p>\
        \<w:tbl><w:tr><w:tc><w:tcPr><w:gridSpan w:val=\"99999999999999999999999\"/></w:tcPr><w:p><w:r><w:t>A</w:t></w:r></w:p></w:tc>\
        \<w:tc><w:tcPr><w:gridSpan w:val=\"-5\"/></w:tcPr><w:p><w:r><w:t>B</w:t></w:r></w:p></w:tc></w:tr></w:tbl>\
        \<w:sectPr/></w:body></w:document>"
      val () = Opc.setPartBytes advEd {
        name = OpcUri.parse "/word/styles.xml",
        contentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml",
        data = Byte.stringToBytes cycStylesXml
      }
      val () = Opc.setPartBytes advEd {
        name = OpcUri.parse "/word/numbering.xml",
        contentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml",
        data = Byte.stringToBytes numXml
      }
      val () = ignore (Opc.addPartRel advEd (OpcUri.parse "/word/document.xml", {
        relType = OoxmlNs.relUri (OoxmlNs.Transitional, OoxmlNs.RelNumbering),
        target = "numbering.xml", targetMode = Opc.Internal
      }))
      val () = Opc.setPartBytes advEd {
        name = OpcUri.parse "/word/document.xml",
        contentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml",
        data = Byte.stringToBytes advDocXml
      }
      val advBytes = Opc.commitToBytes Opc.defaultWriteOptions advEd
      val () = Opc.closeEditor advEd

      val advDoc = OoxmlDocx.openBytes advBytes
      val advRep = OoxmlValidate.validate (OoxmlDocx.packageOf advDoc)
      val blks = OoxmlDocx.bodyBlocks advDoc
      val (pDef, pCyc, tblSpans) =
        case blks of
          [OoxmlDocx.BParagraph p0, OoxmlDocx.BParagraph p1, OoxmlDocx.BTable t] =>
            let val cs = case #rows t of r :: _ => List.map #gridSpan (#cells r) | [] => []
            in (p0, p1, cs) end
        | _ => (OoxmlDocx.simpleParagraph "", OoxmlDocx.simpleParagraph "", [])
      val defResolvedP = OoxmlDocx.resolveParaProps advDoc pDef
      val _ = OoxmlDocx.resolveParaProps advDoc pCyc
      val numStartOv = OoxmlDocx.resolveNumberLabel advDoc {numId = 1, ilvl = 0, counters = []}
      val numHugeRoman = OoxmlDocx.resolveNumberLabel advDoc {numId = 1, ilvl = 0, counters = [1000000000]}
      val numNegRoman = OoxmlDocx.resolveNumberLabel advDoc {numId = 1, ilvl = 0, counters = [~5]}
      val () = OoxmlDocx.close advDoc

      (* 3. Complex merge field, rejectAllRevisions, first-page header titlePg, negative footnote ID, non-colliding surgical edits *)
      val ed1 = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph ed1 {
        props = OoxmlDocx.emptyParaProps,
        inlines = [
          OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RFldChar {kind = "begin", dirty = false}], raw = NONE},
          OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RInstrText " MERGEFIELD \"Client Name\" \\* MERGEFORMAT "], raw = NONE},
          OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RFldChar {kind = "separate", dirty = false}], raw = NONE},
          OoxmlDocx.IRun (OoxmlDocx.simpleRun "PLACEHOLDER"),
          OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RFldChar {kind = "end", dirty = false}], raw = NONE},
          OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RFootnoteRef ~1], raw = NONE},
          OoxmlDocx.IIns {id = 5, author = "Bob", date = NONE, children = [OoxmlDocx.IRun (OoxmlDocx.simpleRun "INS_DROP")]},
          OoxmlDocx.IDel {id = 6, author = "Bob", date = NONE, children = [OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RDelText "DEL_KEEP"], raw = NONE}]}
        ],
        raw = NONE
      }
      val img = Image.fromBytes {width = 4, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (4 * 4 * 3, fn _ => 0wx55)}
      val pngBytes = Png.encode img
      val _ = OoxmlDocx.addImage ed1 {bytes = pngBytes, name = "I1", descr = "", cx = NONE, cy = NONE}
      val c1 = OoxmlDocx.addComment ed1 {author = "A", initials = NONE, date = NONE, text = "First"}
      val () = OoxmlDocx.setHeader ed1 {kind = "first", blocks = [OoxmlDocx.BParagraph (OoxmlDocx.simpleParagraph "First Header")]}
      val b1 = OoxmlDocx.commitToBytes Opc.defaultWriteOptions ed1
      val () = OoxmlDocx.closeEditor ed1

      val ed2 = OoxmlDocx.editBytes b1
      val filledComplex = OoxmlDocx.fillMergeFields ed2 [("Client Name", "Acme Corp")]
      val rejectedCnt = OoxmlDocx.rejectAllRevisions ed2
      val _ = OoxmlDocx.addImage ed2 {bytes = pngBytes, name = "I2", descr = "", cx = NONE, cy = NONE}
      val c2 = OoxmlDocx.addComment ed2 {author = "B", initials = NONE, date = NONE, text = "Second"}
      val b2 = OoxmlDocx.commitToBytes Opc.defaultWriteOptions ed2
      val () = OoxmlDocx.closeEditor ed2

      val d2 = OoxmlDocx.openBytes b2
      val d2Pkg = OoxmlDocx.packageOf d2
      val d2Txt = OoxmlDocx.extractText d2
      val d2DocRaw = Byte.bytesToString (Opc.readPartBytes (d2Pkg, OpcUri.parse "/word/document.xml"))
      val d2Sec = OoxmlDocx.finalSection d2
      val d2Comments = OoxmlDocx.comments d2
      val hasImg1And2 = Opc.hasPart (d2Pkg, OpcUri.parse "/word/media/image1.png")
                        andalso Opc.hasPart (d2Pkg, OpcUri.parse "/word/media/image2.png")
      val () = OoxmlDocx.close d2
    in
      check ("DOCTYPE/XXE in document.xml rejected on open & flagged by OoxmlValidate (strict & lenient)",
             xxeRejectedOnOpen
             andalso not (#valid xxeRepStrict)
             andalso List.exists (fn f => #code f = "SEC-DOCTYPE") (#findings xxeRepStrict)
             andalso not (#valid xxeRepLenient)
             andalso List.exists (fn f => #code f = "SEC-DOCTYPE") (#findings xxeRepLenient));
      check ("Default paragraph style Normal inherited when styleId=NONE & Strict w:ind start/end parsed",
             #align defResolvedP = SOME "both"
             andalso #indentLeftTwip (#props pDef) = SOME 720
             andalso #indentRightTwip (#props pDef) = SOME 360);
      check ("Cyclic basedOn style flagged by OoxmlValidate as WML-STYLE-CYCLE",
             not (#valid advRep) andalso List.exists (fn f => #code f = "WML-STYLE-CYCLE") (#findings advRep));
      check ("Overflow and negative gridSpan safely clamped to 1", tblSpans = [1, 1]);
      check ("Numbering lvlOverride startOverride=5 and huge/negative Roman safe without tilde",
             numStartOv = SOME "V."
             andalso numHugeRoman = SOME "1000000000."
             andalso numNegRoman = SOME "-5.");
      check ("Complex quoted MERGEFIELD filled and rejectAllRevisions restores delText",
             filledComplex = 1 andalso rejectedCnt = 2
             andalso String.isSubstring "Acme Corp" d2Txt
             andalso String.isSubstring "DEL_KEEP" d2Txt
             andalso not (String.isSubstring "INS_DROP" d2Txt));
      check ("Negative footnote id serialized as -1 (never ~1)",
             not (String.isSubstring "~1" d2DocRaw) andalso String.isSubstring "\"-1\"" d2DocRaw);
      check ("First-page header sets titlePg and surgical edits avoid media/comment ID collisions",
             #differentFirstPage d2Sec
             andalso hasImg1And2
             andalso length d2Comments = 2
             andalso c1 <> c2)
    end

  val tests =
    Test.describe "ooxml/docx" [
      Test.it "create-read-and-surgical-edit" testCreateReadAndSurgicalEdit,
      Test.it "security-and-conformance-regressions" testSecurityAndConformanceRegressions
    ]
end

structure OoxmlDocxMain = Main (struct val name = "ooxml/docx" val tests = OoxmlDocxTests.tests end)
val () = OoxmlDocxMain.main ()
