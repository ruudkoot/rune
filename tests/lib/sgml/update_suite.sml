(* libraries: test/unit encoding unicode sgml *)
(* Lossless minimal-diff CST updating (`SgmlDoc`), `EntityBoundary` safety,
   encoding/BOM/CRLF preservation, internal DTD entity edits, marked-section
   flipping, atomic `updateFile`, and `SgmlCursor` zipper edits
   (docs/plans/lib/sgml.md, M11). *)
structure SgmlUpdateSuite =
struct
  val check = Expect.that

  fun testZeroEditAndMinimalDiff () =
    let
      val docbookLike =
        "<!DOCTYPE chapter [\n" ^
        "  <!-- Release metadata -->\n" ^
        "  <!ENTITY product \"Rune\">\n" ^
        "  <!ENTITY version \"4.5\">\n" ^
        "  <!ELEMENT chapter - - (title, para+)>\n" ^
        "  <!ELEMENT title - - (#PCDATA)>\n" ^
        "  <!ELEMENT para - O (#PCDATA | emphasis)*>\n" ^
        "  <!ELEMENT emphasis - - (#PCDATA)>\n" ^
        "  <!ATTLIST chapter id ID #IMPLIED lang CDATA \"en\">\n" ^
        "  <!ATTLIST para id ID #IMPLIED role CDATA #IMPLIED>\n" ^
        "]>\n" ^
        "<!-- Top-level chapter comment -->\n" ^
        "<chapter id=\"ch1\" lang='en'>\n" ^
        "  <title>Using &product; &version;</title>\n" ^
        "  <para id=\"p1\">First <emphasis/important/ paragraph.\n" ^
        "  <para id=\"p2\" role='draft'>Draft note.<![ IGNORE [ Secret draft section ]]>\n" ^
        "</chapter>\n"

      val d0 = SgmlDoc.parse docbookLike
      val () = check ("zero-edit toString verbatim", SgmlDoc.toString d0 = docbookLike)
      val st0 = SgmlDoc.diffStats d0
      val () = check ("zero-edit 100% preserved",
        #preservedBytes st0 = #totalBytes st0
        andalso #rewrittenNodes st0 = 0
        andalso #insertedNodes st0 = 0
        andalso #deletedNodes st0 = 0)

      (* Single surgical internal entity bump *)
      val d1 = SgmlDoc.setInternalEntity (d0, "version", "4.6")
      val st1 = SgmlDoc.diffStats d1
      val () = check ("entity bump preserves > 99% bytes",
        #preservedBytes st1 * 100 >= #totalBytes st1 * 99)
      val () = check ("entity bump updated text",
        String.isSubstring "<!ENTITY version \"4.6\">" (SgmlDoc.toString d1))
      val () = check ("logical text reflects new entity",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "/chapter/title") (SgmlDoc.toSgml d1))
        = SOME "Using Rune 4.6")

      (* Surgical attribute update preserves single-quote style on role='draft' *)
      val d2 = SgmlDoc.setAttr (d0, SgmlPath.parse "#p2", "role", "final")
      val () = check ("single-quote style preserved",
        String.isSubstring "role='final'" (SgmlDoc.toString d2))
      val () = check ("NET <emphasis/important/ preserved verbatim",
        String.isSubstring "<emphasis/important/" (SgmlDoc.toString d2))

      (* Flip marked section IGNORE -> INCLUDE in place *)
      val d3 = SgmlDoc.setMarkedSectionStatus (d0, 0, SgmlStream.MsInclude)
      val () = check ("marked section flipped to INCLUDE",
        String.isSubstring "<![ INCLUDE [ Secret draft section ]]>" (SgmlDoc.toString d3))
      val () = check ("logical doc now sees included text",
        String.isSubstring "Secret draft section"
          (Sgml.textContent (valOf (SgmlPath.findFirst (SgmlPath.parse "#p2") (SgmlDoc.toSgml d3)))))

      (* Comment edit, add/delete internal entity, appendChild, renameElement *)
      val d4 = SgmlDoc.setComment (d0, 1, " Updated chapter comment ")
      val () = check ("comment updated in place",
        String.isSubstring "<!-- Updated chapter comment -->" (SgmlDoc.toString d4))

      val d5 = SgmlDoc.addInternalEntity (d0, "author", "Ruud")
      val () = check ("internal entity added",
        String.isSubstring "<!ENTITY author \"Ruud\">" (SgmlDoc.toString d5))
      val d6 = SgmlDoc.deleteInternalEntity (d5, "author")
      val () = check ("internal entity deleted cleanly",
        not (String.isSubstring "<!ENTITY author" (SgmlDoc.toString d6)))

      val d7 = SgmlDoc.appendChild (d0, SgmlPath.parse "#ch1",
                 SgmlBuild.node (SgmlBuild.el "para" [SgmlBuild.idAttr ("id", "p3")] [SgmlBuild.txt "Appended"]))
      val () = check ("appendChild valid",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "#p3") (SgmlDoc.toSgml d7)) = SOME "Appended")

      (* EntityBoundary guard: title contains &product; &version; so direct setText raises EntityBoundary *)
      val boundaryRaised =
        (ignore (SgmlDoc.setText (d0, SgmlPath.parse "/chapter/title", "Replaced")); false)
        handle SgmlPos.SgmlError e => #category e = SgmlPos.EntityBoundary
      val () = check ("EntityBoundary protects unexpanded entity references", boundaryRaised)
    in ()
    end

  fun testEncodingBomCrlfAndAtomicFile () =
    let
      val src =
        "<!DOCTYPE note [<!ELEMENT note - - (p)><!ELEMENT p - - (#PCDATA)>]>\r\n" ^
        "<note><p>Caf\195\169</p></note>\r\n"
      (* UTF-16LE with BOM *)
      val utf16Bytes =
        Word8Vector.concat [
          Word8Vector.fromList [0wxFF, 0wxFE],
          Encoding.encodeString (Encoding.Utf16LE, src)
        ]
      val d16 = SgmlDoc.parseBytes SgmlConfig.default utf16Bytes
      val () = check ("UTF-16LE BOM zero-edit toBytes verbatim",
        SgmlDoc.toBytes d16 = utf16Bytes)
      val d16u = SgmlDoc.setText (d16, SgmlPath.parse "/note/p", "Th\195\169")
      val reparsed16 = SgmlDoc.parseBytes SgmlConfig.default (SgmlDoc.toBytes d16u)
      val () = check ("UTF-16LE edited toBytes round-trips",
        Sgml.textContent (valOf (SgmlPath.findFirst (SgmlPath.parse "/note/p") (SgmlDoc.toSgml reparsed16)))
        = "Th\195\169")

      (* ISO-8859-1 round-trip *)
      val lat1Bytes = Encoding.encodeString (Encoding.Iso8859_1, src)
      val latCfg = SgmlConfig.withEncoding (SOME Encoding.Iso8859_1) SgmlConfig.default
      val dLat = SgmlDoc.parseBytes latCfg lat1Bytes
      val () = check ("ISO-8859-1 zero-edit toBytes verbatim",
        SgmlDoc.toBytes dLat = lat1Bytes)

      (* Atomic updateFile on a file of its own *)
      val tmpPath = OS.FileSys.tmpName ()
      val () = SgmlDoc.writeFile tmpPath d16
      val stats = SgmlDoc.updateFile SgmlConfig.default tmpPath
                    (fn d => SgmlDoc.setText (d, SgmlPath.parse "/note/p", "Updated"))
      val () = check ("atomic updateFile recorded 1 node rewrite", #rewrittenNodes stats = 1)
      val reloaded = SgmlDoc.parseFile SgmlConfig.default tmpPath
      val () = check ("atomic updateFile persisted text",
        Sgml.textContent (valOf (SgmlPath.findFirst (SgmlPath.parse "/note/p") (SgmlDoc.toSgml reloaded)))
        = "Updated")
      val () = OS.FileSys.remove tmpPath handle _ => ()
    in ()
    end

  fun testCursorLosslessEdits () =
    let
      val src =
        "<!DOCTYPE book [\n" ^
        "<!ELEMENT book - - (sec+) +(note)>\n" ^
        "<!ELEMENT sec - - (p+) -(bad)>\n" ^
        "<!ELEMENT (p|note|bad) - - (#PCDATA)>\n" ^
        "<!ATTLIST sec id ID #IMPLIED>\n" ^
        "]>\n" ^
        "<!-- keep -->\n" ^
        "<book><sec id=\"s1\"><p>One</p></sec><sec id=\"s2\"><p>Two</p></sec></book>"
      val d0 = SgmlDoc.parse src
      val c0 = SgmlCursor.fromDoc d0
      val s2ById = valOf (SgmlCursor.findById (SgmlDoc.toSgml d0, "s2"))
      val () = check ("findById treeLocOf s2", SgmlCursor.treeLocOf s2ById = [1, 2])
      val s2 = List.nth (SgmlCursor.childElements c0, 1)
      val () = check ("treeLocOf s2", SgmlCursor.treeLocOf s2 = [1, 2])
      val () = check ("inScopeInclusions inherited NOTE",
        SgmlCursor.inScopeInclusions s2 = ["NOTE"])
      val () = check ("inScopeExclusions inherited BAD",
        SgmlCursor.inScopeExclusions s2 = ["BAD"])
      val p2 = valOf (SgmlCursor.firstChild s2)
      val cEdited = SgmlCursor.setText "Two-Edited" p2
      val d1 = valOf (SgmlCursor.toDoc cEdited)
      val () = check ("cursor lossless edit preserves banner comment",
        String.isSubstring "<!-- keep -->" (SgmlDoc.toString d1))
      val () = check ("cursor lossless edit updated s2/p",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "#s2/p") (SgmlDoc.toSgml d1))
        = SOME "Two-Edited")
    in ()
    end

  fun testB30B54AndCursorBatch () =
    let
      (* B30: treeLocOf must count Text/Comment/PI siblings, not only Elements *)
      val mixedSrc =
        "<!DOCTYPE doc [\n"
        ^ "  <!ELEMENT doc - - (#PCDATA | p)*>\n"
        ^ "  <!ELEMENT p - - (#PCDATA)>\n"
        ^ "]>\n"
        ^ "<doc><!-- c1 -->hi<?pi ok?><p>alpha</p><p>beta</p></doc>"
      val dm = SgmlDoc.parse mixedSrc
      val cm0 = SgmlCursor.fromDoc dm
      val n1 = valOf (SgmlCursor.firstChild cm0) (* Comment *)
      val n2 = valOf (SgmlCursor.nextSibling n1) (* Text "hi" *)
      val n3 = valOf (SgmlCursor.nextSibling n2) (* PI *)
      val n4 = valOf (SgmlCursor.nextSibling n3) (* <p>alpha</p> *)
      val n5 = valOf (SgmlCursor.nextSibling n4) (* <p>beta</p> *)

      (* SgmlDoc.toDocument / fromDocument roundtrip *)
      val logicalM = SgmlDoc.toDocument dm
      val dmRound = SgmlDoc.fromDocument logicalM

      (* B54: SgmlTypes.coalesceNodes via SgmlBuild.frag on 5000 Text nodes *)
      val coalesced = SgmlBuild.frag (List.tabulate (5000, fn _ => Sgml.Text "a"))
      val b54Ok =
        case coalesced of
          [Sgml.Text s] => String.size s = 5000
        | _ => false

      (* O(1) batch edits on SgmlCursor preserve untouched sibling and prolog *)
      val batchSrc =
        "<!DOCTYPE root [\n"
        ^ "  <!ELEMENT root - - (keep, item+)>\n"
        ^ "  <!ELEMENT keep - - (#PCDATA)>\n"
        ^ "  <!ELEMENT item - - (#PCDATA)>\n"
        ^ "]>\n"
        ^ "<!-- prolog comment -->\n"
        ^ "<root><keep>untouched</keep><item>seed</item></root>"
      val db0 = SgmlDoc.parse batchSrc
      val cbRoot = SgmlCursor.fromDoc db0
      val cbItem = List.nth (SgmlCursor.childElements cbRoot, 1)
      fun addN (0, cur) = cur
        | addN (k, cur) =
            addN (k - 1, SgmlCursor.insertAfter (Sgml.Element {
              gi = "ITEM", attributes = [], linkAttributes = [],
              children = [Sgml.Text (Int.toString k)],
              omittedStart = false, omittedEnd = false, included = false
            }) cur)
      val cbEdited = addN (200, cbItem)
      val db1 = valOf (SgmlCursor.toDoc cbEdited)
      val batchOut = SgmlDoc.toString db1
    in
      check ("B30 treeLocOf counts Comment, Text, PI, Element distinctly",
        SgmlCursor.treeLocOf n1 = [1, 1]
        andalso SgmlCursor.treeLocOf n2 = [1, 2]
        andalso SgmlCursor.treeLocOf n3 = [1, 3]
        andalso SgmlCursor.treeLocOf n4 = [1, 4]
        andalso SgmlCursor.treeLocOf n5 = [1, 5]);
      check ("SgmlDoc.toDocument / fromDocument parity",
        Sgml.equal (logicalM, SgmlDoc.toDocument dmRound));
      check ("B54 coalesceNodes linear on 5000 adjacent Text nodes", b54Ok);
      check ("SgmlCursor O(1) batch preserves prolog and untouched <keep>",
        String.isSubstring "<!-- prolog comment -->" batchOut
        andalso String.isSubstring "<keep>untouched</keep>" batchOut
        andalso List.length (#children (Sgml.rootOf (SgmlDoc.toDocument db1))) = 202)
    end

  fun testCstAndCursorRegressions () =
    let
      (* CST preserves CDATA declared content & CDATA marked sections without misparsing inner <tags> *)
      val scriptSrc =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (script, note, p)>\n" ^
        "<!ELEMENT script - - CDATA>\n" ^
        "<!ELEMENT note - - (#PCDATA)>\n" ^
        "<!ELEMENT p - - (#PCDATA)>\n" ^
        "]><doc><script>if (a < b) { var s = \"<p>fake\"; }</script><note><![CDATA[<p>fake2</p>]]></note><p>real</p></doc>"
      val ds0 = SgmlDoc.parse scriptSrc
      val ds1 = SgmlDoc.setText (ds0, SgmlPath.parse "/doc/p", "updated")
      val () = check ("CST ignores fake <p> inside CDATA <script> and <![CDATA[...]]>",
        String.isSubstring "<p>fake" (SgmlDoc.toString ds1)
        andalso String.isSubstring "<![CDATA[<p>fake2</p>]]>" (SgmlDoc.toString ds1)
        andalso Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "/doc/p") (SgmlDoc.toSgml ds1))
                = SOME "updated")

      (* SgmlDoc.setText on NET <em/text/ escapes '/' so NET delimiter is not broken *)
      val netSrc = "<!DOCTYPE d [<!ELEMENT d - - (em)><!ELEMENT em - - (#PCDATA)>]><d><em/old/</d>"
      val dn0 = SgmlDoc.parse netSrc
      val dn1 = SgmlDoc.setText (dn0, SgmlPath.parse "/d/em", "a/b")
      val () = check ("SgmlDoc.setText escapes NET '/' inside <em/.../",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "/d/em") (SgmlDoc.toSgml dn1)) = SOME "a/b")

      (* SgmlDoc.setText & appendChild expand self-closing WebSGML <empty/> cleanly *)
      val scDoc0 = SgmlDoc.parseWith SgmlConfig.webSgml "<doc><empty id=\"e1\"/></doc>"
      val scDoc1 = SgmlDoc.setText (scDoc0, SgmlPath.parse "/doc/empty", "filled")
      val () = check ("SgmlDoc.setText expands <empty/> to <empty>filled</empty>",
        SgmlDoc.toString scDoc1 = "<doc><empty id=\"e1\">filled</empty></doc>")

      (* SgmlCursor.setAttr does NOT materialize untouched DTD-defaulted attributes *)
      val defSrc =
        "<!DOCTYPE d [<!ELEMENT d - O EMPTY><!ATTLIST d id ID #REQUIRED role CDATA \"body\">]><d id=\"x1\">"
      val dd0 = SgmlDoc.parse defSrc
      val cd1 = SgmlCursor.setAttr ("id", "x2") (SgmlCursor.fromDoc dd0)
      val dd1 = valOf (SgmlCursor.toDoc cd1)
      val () = check ("SgmlCursor.setAttr does not pollute source with DTD defaults",
        SgmlDoc.toString dd1 =
          "<!DOCTYPE d [<!ELEMENT d - O EMPTY><!ATTLIST d id ID #REQUIRED role CDATA \"body\">]><d id=\"x2\">")

      (* SgmlCursor.replace at root with non-element raises Serialization *)
      val badRootRep =
        (ignore (SgmlCursor.replace (Sgml.Text "bad") (SgmlCursor.fromDoc dd0)); false)
        handle SgmlPos.SgmlError e => #category e = SgmlPos.Serialization
      val () = check ("SgmlCursor.replace root with non-element rejected", badRootRep)

      (* SgmlDoc.parseBytes enforces maxInputBytes before decoding *)
      val smallCfg = SgmlConfig.withLimits {
        maxInputBytes = SOME 16, maxElementDepth = SOME 32, maxEntityDepth = SOME 16,
        maxEntityExpansions = SOME 100, maxExpandedBytes = SOME 1024, maxAttributes = SOME 32,
        maxTokenBytes = SOME 512, maxDtdStates = SOME 128, maxSubdocDepth = SOME 4,
        maxConcurInstances = SOME 2, maxCatalogDepth = SOME 8
      } SgmlConfig.webSgml
      val bytesCapped =
        (ignore (SgmlDoc.parseBytes smallCfg (Byte.stringToBytes "<doc>01234567890123456789</doc>")); false)
        handle SgmlPos.SgmlError e => #category e = SgmlPos.Limit
      val () = check ("SgmlDoc.parseBytes enforces maxInputBytes", bytesCapped)
    in ()
    end

  val suite =
    Test.describe "sgml/update" [
      Test.it "zero_edit_and_minimal_diff" testZeroEditAndMinimalDiff,
      Test.it "encoding_bom_crlf_and_atomic_file" testEncodingBomCrlfAndAtomicFile,
      Test.it "cursor_lossless_edits" testCursorLosslessEdits,
      Test.it "b30_b54_and_cursor_batch" testB30B54AndCursorBatch,
      Test.it "cst_and_cursor_regressions" testCstAndCursorRegressions
    ]
end

structure SgmlUpdateMain = Main (struct val name = "sgml/update" val tests = SgmlUpdateSuite.suite end)
val () = SgmlUpdateMain.main ()
