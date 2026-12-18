(* libraries: test/unit test/property yaml toml markdown markdown/frontmatter *)
(* QuickCheck property-based laws for lib/markdown over lib/test/property
   (docs/plans/lib/markdown.md, M9):
     1. HTML-equivalence encode/parse round-trip law
     2. 1-byte chunk push-decoder invariance law
     3. Lossless MdDoc zero-edit byte-exact identity law
     4. Minimal-diff single-edit preservation law (task + frontmatter)
     5. Cursor-Doc byte equivalence law
     6. GFM tagfilter safety law *)
structure MdPropsTest =
struct
  val check = Expect.that

  val trickyWords = Vector.fromList [
    "hello", "world", "#hash", ">quote", "-dash", "1.num", "*star*", "_under_",
    "`tick`", "a|b", "~tilde~", "[brack]", "foo&bar", "caf\195\169", "plain"
  ]

  fun listOfN (0, _) = Gen.return []
    | listOfN (n, g) = Gen.bind g (fn x => Gen.map (fn xs => x :: xs) (listOfN (n - 1, g)))

  val genText =
    Gen.bind (Gen.intRange (1, 4)) (fn n =>
      Gen.map (String.concatWith " ") (listOfN (n, Gen.elements trickyWords)))

  val genInlineLeaf : MdAst.inline Gen.gen =
    Gen.oneOf [
      Gen.map MdBuild.text genText,
      Gen.map MdBuild.code (Gen.elements (Vector.fromList ["x", "a`b", "``c``", "a|b", "  sp  "]))
    ]

  val genInline : MdAst.inline Gen.gen =
    Gen.frequency [
      (4, genInlineLeaf),
      (2, Gen.map (fn t => MdBuild.em [MdBuild.text t]) (Gen.elements (Vector.fromList ["alpha", "beta", "gamma"]))),
      (2, Gen.map (fn t => MdBuild.strong [MdBuild.text t]) (Gen.elements (Vector.fromList ["one", "two"]))),
      (1, Gen.map (fn t => MdBuild.strike [MdBuild.text t]) (Gen.elements (Vector.fromList ["old", "gone"]))),
      (1, Gen.map (fn u => MdBuild.link {destination = u, title = NONE, text = [MdBuild.text "link"]})
            (Gen.elements (Vector.fromList ["https://example.com", "https://example.com/a (1)", "docs/readme.md"])))
    ]

  val genBlock : MdAst.block Gen.gen =
    Gen.oneOf [
      Gen.bind (Gen.intRange (1, 4)) (fn lvl => Gen.map (fn t => MdBuild.heading lvl [MdBuild.text t]) genText),
      Gen.bind (Gen.intRange (1, 3)) (fn n => Gen.map MdBuild.para (listOfN (n, genInline))),
      Gen.map (fn code => MdBuild.codeBlock {info = "sml", text = code ^ "\n"})
        (Gen.elements (Vector.fromList ["val x = 1", "```nested```", "fun f a = a"])),
      Gen.map MdBuild.bulletList
        (Gen.bind (Gen.intRange (1, 3)) (fn n =>
          listOfN (n, Gen.map (fn t => [MdBuild.para [MdBuild.text t]]) genText))),
      Gen.map (fn (c1, c2) => MdBuild.taskList [(c1, [MdBuild.para [MdBuild.text "a"]]), (c2, [MdBuild.para [MdBuild.text "b"]])])
        (Gen.pair (Gen.oneOf [Gen.return true, Gen.return false], Gen.oneOf [Gen.return true, Gen.return false])),
      Gen.return MdBuild.rule
    ]

  val genDoc : MdAst.document Gen.gen =
    Gen.bind (Gen.intRange (1, 5)) (fn n => Gen.map MdBuild.doc (listOfN (n, genBlock)))

  fun propCfg count : Check.config = {
    seed = SOME 0w20261211,
    tests = count,
    maxSize = 20,
    maxDiscards = 500,
    maxShrinks = 20,
    exhaustiveBelow = 0,
    smallScope = 0
  }

  fun runProp (label : string, count : int, gen : 'a Gen.gen, pred : 'a -> bool) =
    Test.it label (fn () =>
      let
        val res = Check.check (propCfg count) label (Prop.forAllGen (gen, fn _ => "<md>") (fn x => Prop.holds (pred x)))
      in
        check (label ^ ": " ^ Check.report label res, Check.passed res)
      end)

  val badHtmlTags = Vector.fromList [
    "script", "SCRIPT", "style", "iframe", "textarea", "title", "xmp", "noembed", "noframes", "plaintext"
  ]

  val tests = [
    runProp ("law 1: HTML-equivalence encode/parse round-trip", 70, genDoc, fn d =>
      Md.toHtml (Md.parse (Md.encode d)) = Md.toHtml d),

    runProp ("law 2: 1-byte chunk push-decoder invariance", 35, genDoc, fn d =>
      let
        val bytes = Byte.stringToBytes (Md.encode d)
        val whole = MdStream.toList (MdStream.fromBytes MdConfig.gfm bytes)
        val n = Word8Vector.length bytes
        fun feedAll (i, dec, acc) =
          if i >= n then List.revAppend (acc, MdStream.finishPush dec)
          else
            let val (evs, dec') = MdStream.feed (dec, Word8VectorSlice.slice (bytes, i, SOME 1)) in
              feedAll (i + 1, dec', List.revAppend (evs, acc))
            end
      in
        whole = feedAll (0, MdStream.pushDecoder MdConfig.gfm, [])
      end),

    runProp ("law 3: lossless MdDoc zero-edit byte identity", 60, genDoc, fn d =>
      let
        val s = "---\ntitle: prop\n---\n\n" ^ Md.encode d ^ "\n<!-- footer -->\n"
      in
        MdDoc.toString (MdDoc.parse s) = s
      end),

    runProp ("law 4 & 5: minimal-diff task/frontmatter edit & Cursor-Doc equivalence", 50,
      Gen.pair (Gen.elements (Vector.fromList [true, false]), Gen.elements (Vector.fromList ["alpha", "beta", "gamma"])),
      fn (chk, title) =>
        let
          val s =
            "---\n# keep\ntitle: old\n---\n\n# Intro\n\nUntouched *prose*.\n\n- [ ] task0\n- [x] task1\n"
          val d0 = MdDoc.parse s
          val d1 = MdDoc.setTaskChecked (d0, 0, chk)
          val d2 = MdFrontmatter.updateYamlFrontmatter (d1, fn yd => YamlDoc.set (yd, YamlPath.parseDot ".title", Yaml.String title))
          val c0 = MdCursor.fromDoc d0
          val cB1 = valOf (MdCursor.downBlock (c0, 1))
          val newP = MdBuild.para [MdBuild.text title]
        in
          String.isSubstring "Untouched *prose*.\n" (MdDoc.toString d2)
          andalso String.isSubstring "# keep\n" (MdDoc.toString d2)
          andalso MdDoc.toString (MdCursor.toDoc (MdCursor.replaceBlock newP cB1))
                  = MdDoc.toString (MdDoc.setBlock (d0, 1, newP))
        end),

    runProp ("law 6: GFM tagfilter never emits unescaped disallowed tags", 60, Gen.elements badHtmlTags, fn tag =>
      let
        val md = "Before <" ^ tag ^ ">payload</" ^ tag ^ "> after\n"
        val html = Md.toHtmlWith MdConfig.gfmHtml (Md.parseWith MdConfig.gfm md)
      in
        not (String.isSubstring ("<" ^ tag ^ ">") html)
        andalso String.isSubstring ("&lt;" ^ tag ^ ">") html
      end)
  ]

  val suite = Test.describe "markdown/props" tests
end

structure MdPropsMain = Main (struct val name = "markdown/props" val tests = MdPropsTest.suite end)
val () = MdPropsMain.main ()
