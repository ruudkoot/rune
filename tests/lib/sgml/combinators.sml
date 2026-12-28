(* libraries: test/unit encoding pretty xml sgml *)
(* Validating builders (`SgmlBuild`), `SgmlPath`, `SgmlCursor` axes, `Sgml.toDoc`/
   `pretty`, and `SgmlStream` pull/push/writer parity suite
   (docs/plans/lib/sgml.md, M11). *)
structure SgmlCombinatorsSuite =
struct
  val check = Expect.that

  fun testBuildersAndValidation () =
    let
      val dtd = SgmlDtd.parseDtd SgmlConfig.default
        "<!ELEMENT book - - (title, chap+)><!ELEMENT title - - (#PCDATA)><!ELEMENT chap - - (#PCDATA)><!ATTLIST chap id ID #IMPLIED>"
      val root =
        SgmlBuild.el "BOOK" [] [
          SgmlBuild.node (SgmlBuild.el "TITLE" [] [SgmlBuild.txt "SGML Guide"]),
          SgmlBuild.node (SgmlBuild.el "CHAP" [SgmlBuild.idAttr ("ID", "C1")] [SgmlBuild.txt "Intro"]),
          SgmlBuild.node (SgmlBuild.el "CHAP" [SgmlBuild.idAttr ("ID", "C2")] [SgmlBuild.txt "Details"])
        ]
      val d = SgmlBuild.docWith {
        decl = SgmlDecl.basic,
        doctypeName = SOME "BOOK",
        publicId = NONE,
        systemId = NONE,
        dtd = dtd,
        prolog = [Sgml.PrologComment " generated "],
        epilog = []
      } root
      val _ = SgmlBuild.validate d
      val () = check ("Sgml.pretty renders roles",
        let
          val rendered = Pretty.renderWith {
            width = 60,
            start = fn Sgml.TagRole => "<T>" | _ => "",
            finish = fn Sgml.TagRole => "</T>" | _ => ""
          } (Sgml.toDoc Sgml.defaultPrettyConfig d)
        in String.isSubstring "<T><BOOK</T>" rendered
        end)
      val () = check ("SgmlPath treeLoc finds C2",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.treeLoc [1, 3]) d) = SOME "Details")

      (* Reject invalid constructed doc *)
      val badRoot = SgmlBuild.el "BOOK" [] [SgmlBuild.node (SgmlBuild.el "CHAP" [] [])]
      val badDoc = SgmlBuild.docWith {
        decl = SgmlDecl.basic, doctypeName = SOME "BOOK",
        publicId = NONE, systemId = NONE, dtd = dtd, prolog = [], epilog = []
      } badRoot
      val badRejected =
        (ignore (SgmlBuild.validate badDoc); false)
        handle SgmlPos.SgmlError _ => true
      val () = check ("SgmlBuild.validate rejects invalid content model", badRejected)
    in ()
    end

  fun testStreamPullPushWriterParity () =
    let
      val src =
        "<!DOCTYPE doc [<!ELEMENT doc - - (p+)><!ELEMENT p - O (#PCDATA)><!ENTITY amp CDATA \"&\">]>\n" ^
        "<doc><p>Alpha &amp; beta<p>Gamma</doc>"
      val cfg = SgmlConfig.withCoalesceText true SgmlConfig.default
      val pullEvs = List.map #1 (SgmlStream.toList (SgmlStream.fromString cfg src))
      val bytes = Byte.stringToBytes src
      val n = Word8Vector.length bytes
      fun feedAll (i, pd, acc) =
        if i >= n then acc @ (List.map #1 (SgmlStream.finishPush pd))
        else
          let
            val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
            val (evs, pd') = SgmlStream.feed (pd, sl)
          in feedAll (i + 1, pd', acc @ List.map #1 evs)
          end
      val pushEvs = feedAll (0, SgmlStream.pushDecoder cfg, [])
      val () = check ("1-byte push matches pull event count", length pullEvs = length pushEvs)

      (* Streaming writer round-trip *)
      val buf = ref ""
      val w = SgmlStream.writerToSink SgmlStream.defaultWriteOptions (fn s => buf := !buf ^ s)
      val () = SgmlStream.writeEvent (w, SgmlStream.StartElement {
        gi = "doc", concurDoctype = NONE,
        attributes = [{name = "x", value = "1 & \"2\"", attrType = SgmlDtd.CData, specified = true}],
        linkAttributes = [], omitted = false, included = false, empty = false
      })
      val () = SgmlStream.writeEvent (w, SgmlStream.Characters {text = "a < b & c", ignorable = false})
      val () = SgmlStream.writeEvent (w, SgmlStream.EndElement {gi = "doc", concurDoctype = NONE, omitted = false})
      val () = SgmlStream.finishWriter w
      val dReparsed = Sgml.parseWith SgmlConfig.webSgml (!buf)
      val () = check ("streaming writer escaped attr round-trips",
        Sgml.attrOf (Sgml.rootOf dReparsed, "x") = SOME "1 & \"2\"")
      val () = check ("streaming writer escaped text round-trips",
        Sgml.textContent (Sgml.rootOf dReparsed) = "a < b & c")
    in ()
    end

  fun testCursorAxes () =
    let
      val d = Sgml.parseWith SgmlConfig.webSgml "<r><a/><b id=\"b1\"><c/></b><d/></r>"
      val c = SgmlCursor.fromDocument d
      val () = check ("children count = 3", length (SgmlCursor.children c) = 3)
      val () = check ("descendants count = 4", length (SgmlCursor.descendants c) = 4)
      val b = valOf (SgmlCursor.findById (d, "b1"))
      val () = check ("precedingSiblings of b = 1", length (SgmlCursor.precedingSiblings b) = 1)
      val () = check ("followingSiblings of b = 1", length (SgmlCursor.followingSiblings b) = 1)
      val () = check ("ancestors of c = 2",
        length (SgmlCursor.ancestors (valOf (SgmlCursor.firstChild b))) = 2)
    in ()
    end

  fun testValidationPathAndPushRegressions () =
    let
      fun raisesErr f = (ignore (f ()); false) handle SgmlPos.SgmlError _ => true

      (* SgmlBuild name validation catches injection characters past index 0 *)
      val () = check ("SgmlBuild.el rejects injection name 'a><b>'",
        raisesErr (fn () => SgmlBuild.el "a><b>" [] []))
      val () = check ("SgmlBuild.attr rejects bad name 'x=1'",
        raisesErr (fn () => SgmlBuild.attr ("x=1", "v")))

      (* SgmlBuild.validate checks IDREFS, duplicate attrs, #REQUIRED, #FIXED, CDATA element children *)
      val dtd = SgmlDtd.parseDtd SgmlConfig.default
        "<!ELEMENT d - - (sc)><!ELEMENT sc - - CDATA><!ATTLIST d id ID #REQUIRED refs IDREFS #IMPLIED fx CDATA #FIXED \"ok\">"
      val badRefs = SgmlBuild.docWith {
        decl = SgmlDecl.basic, doctypeName = SOME "D", publicId = NONE, systemId = NONE,
        dtd = dtd, prolog = [], epilog = []
      } (SgmlBuild.el "D" [
          SgmlBuild.idAttr ("ID", "x1"),
          {name = "REFS", value = "x1 missing", attrType = SgmlDtd.IdRefs, specified = true}
        ] [SgmlBuild.node (SgmlBuild.el "SC" [] [])])
      val () = check ("SgmlBuild.validate catches unresolved IDREFS",
        raisesErr (fn () => SgmlBuild.validate badRefs))

      val badCdataChild = SgmlBuild.docWith {
        decl = SgmlDecl.basic, doctypeName = SOME "D", publicId = NONE, systemId = NONE,
        dtd = dtd, prolog = [], epilog = []
      } (SgmlBuild.el "D" [SgmlBuild.idAttr ("ID", "x1")] [
          SgmlBuild.node (SgmlBuild.el "SC" [] [SgmlBuild.node (SgmlBuild.el "BAD" [] [])])
        ])
      val () = check ("SgmlBuild.validate rejects child element inside CDATA element",
        raisesErr (fn () => SgmlBuild.validate badCdataChild))

      (* SgmlPath rejects trailing garbage in indices and empty concur qualifier *)
      val () = check ("SgmlPath rejects non-digit index '/a/b[1abc]'",
        raisesErr (fn () => SgmlPath.parse "/a/b[1abc]"))
      val () = check ("SgmlPath rejects empty concur '^()'",
        raisesErr (fn () => SgmlPath.parse "^()/a"))

      (* pushDecoder rejects feed after finishPush & handles 1-byte %ign; marked section *)
      val msSrc =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY % ign \"IGNORE\">]><d>a<![ %ign; [skip]]>b</d>"
      val bv = Byte.stringToBytes msSrc
      val n = Word8Vector.length bv
      fun feedAll (i, pd, acc) =
        if i >= n then (acc @ SgmlStream.finishPush pd, pd)
        else
          let val (evs, pd') = SgmlStream.feed (pd, Word8VectorSlice.slice (bv, i, SOME 1))
          in feedAll (i + 1, pd', acc @ evs)
          end
      val cfgC = SgmlConfig.withCoalesceText true SgmlConfig.default
      val (pushEvs, finishedPd) = feedAll (0, SgmlStream.pushDecoder cfgC, [])
      val pullEvs = SgmlStream.toList (SgmlStream.fromString cfgC msSrc)
      val () = check ("1-byte push handles %ign; marked section identically to pull",
        length pushEvs = length pullEvs)
      val () = check ("feed after finishPush raises SgmlError",
        raisesErr (fn () => SgmlStream.feed (finishedPd, Word8VectorSlice.full (Byte.stringToBytes "x"))))
    in ()
    end

  val suite =
    Test.describe "sgml/combinators" [
      Test.it "builders_and_validation" testBuildersAndValidation,
      Test.it "stream_pull_push_writer_parity" testStreamPullPushWriterParity,
      Test.it "cursor_axes" testCursorAxes,
      Test.it "validation_path_and_push_regressions" testValidationPathAndPushRegressions
    ]
end

structure SgmlCombinatorsMain = Main (struct val name = "sgml/combinators" val tests = SgmlCombinatorsSuite.suite end)
val () = SgmlCombinatorsMain.main ()
