(* libraries: test/unit markdown *)
(* MdBuild, MdPath, MdCursor Huet zipper, and MdStream streaming writer tests (M9). *)
structure MdCombinatorsTest =
struct
  val check = Expect.that

  val tests = [
    Test.it "MdBuild validation & full document construction" (fn () =>
      let
        val d = MdBuild.doc [
          MdBuild.headingWithId 1 "top" [MdBuild.text "Header"],
          MdBuild.alert MdAst.AlertTip [MdBuild.para [MdBuild.strong [MdBuild.text "Use Rune"]]],
          MdBuild.bulletList [[MdBuild.para [MdBuild.text "one"]], [MdBuild.para [MdBuild.text "two"]]]
        ]
        val badLvl =
          (ignore (MdBuild.heading 7 [MdBuild.text "bad"]); false)
          handle MdPos.MdError e => #category e = MdPos.Serialization
        val badTbl =
          (ignore (MdBuild.table {align = [MdAst.AlignLeft], header = [[MdBuild.text "a"], [MdBuild.text "b"]], rows = []}); false)
          handle MdPos.MdError e => #category e = MdPos.Serialization
      in
        check ("built doc encodes & parses", Md.toHtml (Md.parseWith MdConfig.full (Md.encode d)) = Md.toHtml d);
        check ("invalid heading level rejected", badLvl);
        check ("mismatched table align rejected", badTbl)
      end),

    Test.it "MdPath heading sections, nested subsections & block indices" (fn () =>
      let
        val src = "# Guide\n\nIntro.\n\n## Setup\n\nStep 1.\n\n### Linux\n\nRun make.\n\n## Usage\n\nRun rune.\n"
        val doc = Md.parse src
        val p1 = MdPath.parse "#Guide/Setup/Linux"
        val p2 = MdPath.parse "section[0].block[0]"
      in
        check ("nested section found",
          case MdPath.getSection (p1, doc) of
            SOME (MdAst.Heading {level = 3, ...}, [MdAst.Paragraph _]) => true
          | _ => false);
        check ("section[0].block[0] is Intro",
          case MdPath.getBlock (p2, doc) of
            SOME (MdAst.Paragraph {children, ...}) => MdAst.plainText children = "Intro."
          | _ => false);
        check ("path round-trip", MdPath.toString p1 = "#Guide/Setup/Linux")
      end),

    Test.it "MdCursor Huet zipper navigation, edits & Cursor-Doc equivalence" (fn () =>
      let
        val src = "# Top\n\nFirst para.\n\n## Sub\n\nSub para.\n"
        val d0 = MdDoc.parse src
        val c0 = MdCursor.fromDoc d0
        val cSub = valOf (MdCursor.downSection (c0, "Sub"))
        val cSubPara = valOf (MdCursor.firstChild cSub)
        val newPara = MdBuild.para [MdBuild.text "Updated sub para."]
        val dViaCur = MdCursor.toDoc (MdCursor.replaceBlock newPara cSubPara)
        val idx = valOf (MdCursor.currentIndex cSubPara)
        val dViaDoc = MdDoc.setBlock (d0, idx, newPara)
        val cIns = MdCursor.insertAfter (MdBuild.para [MdBuild.text "Extra."]) cSubPara
      in
        check ("Cursor-Doc byte equivalence", MdDoc.toString dViaCur = MdDoc.toString dViaDoc);
        check ("parent returns section", Option.isSome (MdCursor.parent cSubPara));
        check ("insertAfter preserves earlier blocks verbatim",
          String.isSubstring "# Top\n\nFirst para.\n\n## Sub\n\nSub para.\n\nExtra.\n" (MdDoc.toString (MdCursor.toDoc cIns)))
      end),

    Test.it "MdStream pull/push parity and streaming HTML writer" (fn () =>
      let
        val src = "# Hello\n\nSome *em* and `code` and ~~del~~.\n"
        val bytes = Byte.stringToBytes src
        val whole = MdStream.toList (MdStream.fromBytes MdConfig.gfm bytes)
        val n = Word8Vector.length bytes
        fun feed1 (i, dec, acc) =
          if i >= n then List.revAppend (acc, MdStream.finishPush dec)
          else
            let val (evs, dec') = MdStream.feed (dec, Word8VectorSlice.slice (bytes, i, SOME 1)) in
              feed1 (i + 1, dec', List.revAppend (evs, acc))
            end
        val pushed = feed1 (0, MdStream.pushDecoder MdConfig.gfm, [])
        val htmlBuf = ref ([] : string list)
        val w = MdStream.htmlWriterToSink MdConfig.gfmHtml (fn s => htmlBuf := s :: !htmlBuf)
        val () = List.app (fn (ev, _) => MdStream.writeEvent (w, ev)) whole
        val () = MdStream.finishWriter w
        val streamedHtml = String.concat (List.rev (!htmlBuf))
      in
        check ("1-byte push invariance", whole = pushed);
        check ("streaming HTML writer matches Md.toHtml", streamedHtml = Md.toHtml (Md.parse src))
      end)
  ]

  val suite = Test.describe "markdown/combinators" tests
end

structure MdCombinatorsMain = Main (struct val name = "markdown/combinators" val tests = MdCombinatorsTest.suite end)
val () = MdCombinatorsMain.main ()
