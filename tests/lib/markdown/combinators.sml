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
      end),

    Test.it "MdStream 1-byte cross-chunk frontmatter, ref links & footnotes (Bug #24)" (fn () =>
      let
        val srcShort =
          "---\ntitle: Stream Test\n---\n\nSee [guide][g] and note[^1].\n\n[g]: https://example.org \"Guide\"\n\n[^1]: Footnote detail.\n"
        val bytesShort = Byte.stringToBytes srcShort
        val wholeShort = MdStream.toList (MdStream.fromBytes MdConfig.full bytesShort)
        val nShort = Word8Vector.length bytesShort
        fun feed1 (i, dec, revAcc) =
          if i >= nShort then List.rev (List.revAppend (MdStream.finishPush dec, revAcc))
          else
            let val (evs, dec') = MdStream.feed (dec, Word8VectorSlice.slice (bytesShort, i, SOME 1)) in
              feed1 (i + 1, dec', List.revAppend (evs, revAcc))
            end
        val pushedShort = feed1 (0, MdStream.pushDecoder MdConfig.full, [])

        val pad = String.concat (List.tabulate (350, fn i => "Filler paragraph " ^ Int.toString i ^ " forcing chunk flush.\n\n"))
        val srcLong =
          "---\ntitle: Stream Test\n---\n\n[g]: https://example.org \"Guide\"\n\n[^1]: Footnote detail.\n\n"
          ^ pad ^ "See [guide][g] and note[^1].\n"
        val bytesLong = Byte.stringToBytes srcLong
        val nLong = Word8Vector.length bytesLong
        fun feedChunks (i, dec, revAcc) =
          if i >= nLong then List.rev (List.revAppend (MdStream.finishPush dec, revAcc))
          else
            let val sz = Int.min (4096, nLong - i)
                val (evs, dec') = MdStream.feed (dec, Word8VectorSlice.slice (bytesLong, i, SOME sz))
            in feedChunks (i + sz, dec', List.revAppend (evs, revAcc)) end
        val pushedLong = feedChunks (0, MdStream.pushDecoder MdConfig.full, [])
        fun hasExpected evs =
          List.exists (fn (MdStream.Frontmatter {kind = MdAst.FmYaml, ...}, _) => true | _ => false) evs
          andalso List.exists (fn (MdStream.LinkStart {destination = "https://example.org", ...}, _) => true | _ => false) evs
          andalso List.exists (fn (MdStream.FootnoteRef "1", _) => true | _ => false) evs
          andalso List.exists (fn (MdStream.FootnoteStart "1", _) => true | _ => false) evs
      in
        check ("1-byte push matches pull with frontmatter + ref link + footnote", wholeShort = pushedShort);
        check ("short push emits frontmatter, link and footnote events", hasExpected pushedShort);
        check ("cross-chunk (>16KiB flush) preserves frontmatter, ref link & footnote defs", hasExpected pushedLong)
      end),

    Test.it "MdCursor nested section bounds & O(N) sibling traversal (Bug #24)" (fn () =>
      let
        val nestedSrc =
          "# Top\n\nIntro.\n\n## Sub\n\nSub1.\n\n### Leaf\n\nLeaf1.\n\n## Sibling\n\nSib1.\n"
        val d0 = MdDoc.parse nestedSrc
        val c0 = MdCursor.fromDoc d0
        val cTop = valOf (MdCursor.downSection (c0, "Top"))
        val cSub = valOf (MdCursor.downSection (cTop, "Sub"))
        val subCount = List.length (MdCursor.children cSub)
        val cLeaf = valOf (MdCursor.downSection (cSub, "Leaf"))
        val leafCount = List.length (MdCursor.children cLeaf)
        val cLeafPara = valOf (MdCursor.firstChild cLeaf)
        val cEdited = MdCursor.insertAfter (MdBuild.para [MdBuild.text "Leaf2"]) cLeafPara
        val outNested = MdDoc.toString (MdCursor.toDoc cEdited)

        val n = 500
        val manySrc = String.concat (List.tabulate (n, fn i => "Para " ^ Int.toString i ^ ".\n\n"))
        fun walkFwd (c, acc) =
          case MdCursor.nextSibling c of SOME c' => walkFwd (c', acc + 1) | NONE => (c, acc)
        fun walkBack (c, acc) =
          case MdCursor.prevSibling c of SOME c' => walkBack (c', acc + 1) | NONE => (c, acc)
        val cRootMany = MdCursor.fromDoc (MdDoc.parse manySrc)
        val (mdLast, mdFwd) = walkFwd (valOf (MdCursor.firstChild cRootMany), 1)
        val (mdFirst, mdBack) = walkBack (mdLast, 1)
      in
        check ("Sub section scope does not leak Sibling", subCount = 3 andalso leafCount = 1);
        check ("nested insertAfter keeps Sibling section intact",
          String.isSubstring "Leaf1.\n\nLeaf2\n\n## Sibling\n\nSib1.\n" outNested);
        check ("MdCursor O(N) sibling traversal",
          mdFwd = n andalso mdBack = n
          andalso MdCursor.currentIndex mdLast = SOME (n - 1)
          andalso MdCursor.currentIndex mdFirst = SOME 0)
      end),

    Test.it "MdStream >64 KiB single line inside fenced code and math blocks" (fn () =>
      let
        fun runChunks (cfg, chunks) =
          let
            fun lp ([], dec, revAcc) =
                  List.rev (List.revAppend (MdStream.finishPush dec, revAcc))
              | lp (c :: cs, dec, revAcc) =
                  let
                    val sl = Word8VectorSlice.full (Byte.stringToBytes c)
                    val (evs, dec') = MdStream.feed (dec, sl)
                  in
                    lp (cs, dec', List.revAppend (evs, revAcc))
                  end
          in
            lp (chunks, MdStream.pushDecoder cfg, [])
          end

        val seg16k = CharVector.tabulate (16384, fn _ => #"a")
        val fencedEvs =
          runChunks (MdConfig.full, ["```sml\n", seg16k, seg16k, seg16k, seg16k, seg16k, "\n```\n\nafter fence\n"])
        val fenceCodeBytes =
          List.foldl
            (fn ((MdStream.CodeBlock {info = "sml", fenced = true, text}, _), acc) => acc + String.size text
              | (_, acc) => acc)
            0 fencedEvs
        val fenceBigText =
          List.exists (fn (MdStream.Text s, _) => String.size s > 100 | _ => false) fencedEvs
        val fenceAfterPara =
          List.exists (fn (MdStream.Text "after fence", _) => true | _ => false) fencedEvs

        val mathEvs =
          runChunks (MdConfig.full, ["$$\n", seg16k, seg16k, seg16k, seg16k, seg16k, "\n$$\n\nafter math\n"])
        val mathBytes =
          List.foldl
            (fn ((MdStream.MathBlock text, _), acc) => acc + String.size text
              | (_, acc) => acc)
            0 mathEvs
        val mathBigText =
          List.exists (fn (MdStream.Text s, _) => String.size s > 100 | _ => false) mathEvs
        val mathAfterPara =
          List.exists (fn (MdStream.Text "after math", _) => true | _ => false) mathEvs
      in
        check ("80 KiB single line inside fenced code stays CodeBlock",
          fenceCodeBytes >= 5 * 16384 andalso not fenceBigText andalso fenceAfterPara);
        check ("80 KiB single line inside $$ math block stays MathBlock",
          mathBytes >= 5 * 16384 andalso not mathBigText andalso mathAfterPara)
      end),

    Test.it "Audit regressions: MdCursor section prevSibling & MdStream HTML/Markdown writers" (fn () =>
      let
        (* 1. MdCursor prevSibling symmetric with nextSibling on sections *)
        val secSrc =
          "# Top\n\nIntro.\n\n## Sub1\n\nP1.\n\n### Leaf1\n\nL1.\n\n## Sub2\n\nP2.\n"
        val c0 = MdCursor.fromDoc (MdDoc.parse secSrc)
        val cTop = valOf (MdCursor.downSection (c0, "Top"))
        val cSub1 = valOf (MdCursor.downSection (cTop, "Sub1"))
        val cSub2 = valOf (MdCursor.nextSibling cSub1)
        val cBack = valOf (MdCursor.prevSibling cSub2)

        (* 2. MdStream HTML writer: aligned table, header-only table, image alt/title, safeHtml URL *)
        val streamSrc =
          "| Left | Right |\n| :--- | ---: |\n| a | b |\n\n"
          ^ "![*alt* text](https://img.example/x.png \"My Title\")\n\n"
          ^ "[bad](javascript:alert(1))\n"
        val evs = MdStream.toList (MdStream.fromString MdConfig.gfm streamSrc)
        val hChunks = ref ([] : string list)
        val hw = MdStream.htmlWriterToSink MdConfig.safeHtml (fn s => hChunks := s :: !hChunks)
        val () = List.app (fn (ev, _) => MdStream.writeEvent (hw, ev)) evs
        val () = MdStream.finishWriter hw
        val streamedHtml = String.concat (List.rev (!hChunks))

        val hdrOnlyEvs = MdStream.toList (MdStream.fromString MdConfig.gfm "| H1 | H2 |\n| - | - |\n")
        val hoChunks = ref ([] : string list)
        val how = MdStream.htmlWriterToSink MdConfig.gfmHtml (fn s => hoChunks := s :: !hoChunks)
        val () = List.app (fn (ev, _) => MdStream.writeEvent (how, ev)) hdrOnlyEvs
        val () = MdStream.finishWriter how
        val hdrOnlyHtml = String.concat (List.rev (!hoChunks))

        (* 3. MdStream Markdown writer: links, images, alerts, multi-col tables, dynamic code fences *)
        val mdSrc =
          "> [!WARNING]\n> Watch out.\n\n"
          ^ "See [docs](https://example.org \"Ref\") and ![logo](logo.png \"Logo\").\n\n"
          ^ "| A | B |\n| :--- | ---: |\n| 1 | 2 |\n\n"
          ^ "````md\n```\ncode\n```\n````\n"
        val mdEvs = MdStream.toList (MdStream.fromString MdConfig.full mdSrc)
        val mChunks = ref ([] : string list)
        val mw = MdStream.mdWriterToSink MdConfig.defaultEmit (fn s => mChunks := s :: !mChunks)
        val () = List.app (fn (ev, _) => MdStream.writeEvent (mw, ev)) mdEvs
        val () = MdStream.finishWriter mw
        val streamedMd = String.concat (List.rev (!mChunks))
      in
        check ("MdCursor prevSibling on section returns Sub1 from Sub2",
          MdCursor.currentIndex cSub2 = SOME 6
          andalso MdCursor.currentIndex cBack = SOME 2
          andalso not (Option.isSome (MdCursor.prevSibling cBack)));
        check ("MdStream HTML writer emits table alignments, image title & plain alt, and sanitizes javascript:",
          String.isSubstring "<th align=\"left\">Left</th>" streamedHtml
          andalso String.isSubstring "<td align=\"right\">b</td>" streamedHtml
          andalso String.isSubstring "<img src=\"https://img.example/x.png\" alt=\"alt text\" title=\"My Title\" />" streamedHtml
          andalso not (String.isSubstring "javascript:" streamedHtml));
        check ("MdStream HTML writer omits empty tbody on header-only table",
          not (String.isSubstring "<tbody>" hdrOnlyHtml));
        check ("MdStream Markdown writer preserves links, images, alert kind, multi-col table & dynamic fences",
          String.isSubstring "[!WARNING]" streamedMd
          andalso String.isSubstring "[docs](https://example.org \"Ref\")" streamedMd
          andalso String.isSubstring "![logo](logo.png \"Logo\")" streamedMd
          andalso String.isSubstring "| :--- | ---: |" streamedMd
          andalso String.isSubstring "````md\n" streamedMd)
      end)
  ]

  val suite = Test.describe "markdown/combinators" tests
end

structure MdCombinatorsMain = Main (struct val name = "markdown/combinators" val tests = MdCombinatorsTest.suite end)
val () = MdCombinatorsMain.main ()
