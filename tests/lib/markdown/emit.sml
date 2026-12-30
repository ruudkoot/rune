(* libraries: test/unit pretty markdown *)
(* Context-safe Markdown serialization, escaping, dynamic fences, Pretty layout
   and legacy Markdown bridges (docs/plans/lib/markdown.md, M9). *)
structure MdEmitTest =
struct
  val check = Expect.that

  val tests = [
    Test.it "dynamic code-fence length and code-span backtick padding" (fn () =>
      let
        val doc = MdBuild.doc [
          MdBuild.para [MdBuild.text "Use ", MdBuild.code "`nested`", MdBuild.text " safely."],
          MdBuild.codeBlock {info = "md", text = "```sml\nval x = 1\n```\n"}
        ]
        val md = Md.encode doc
        val reparsed = Md.parse md
      in
        check ("4-backtick fence chosen", String.isSubstring "````md\n" md);
        check ("code span double-backtick padded", String.isSubstring "`` `nested` ``" md);
        check ("HTML round-trip exact", Md.toHtml reparsed = Md.toHtml doc)
      end),

    Test.it "contextual escaping of block triggers & special URL characters" (fn () =>
      let
        val doc = MdBuild.doc [
          MdBuild.para [MdBuild.text "# not heading"],
          MdBuild.para [MdBuild.text "1. not list"],
          MdBuild.para [MdBuild.link {destination = "https://example.com/a (1).html", title = SOME "say \"hi\"", text = [MdBuild.text "go"]}]
        ]
        val md = Md.encode doc
        val reparsed = Md.parse md
      in
        check ("angle-wrapped URL with space/parens", String.isSubstring "<https://example.com/a (1).html>" md);
        check ("HTML round-trip preserves paragraphs & link", Md.toHtml reparsed = Md.toHtml doc)
      end),

    Test.it "aligned GFM table emission & Pretty toDoc/toText" (fn () =>
      let
        val doc = MdBuild.doc [
          MdBuild.heading 1 [MdBuild.text "Report"],
          MdBuild.table {
            align = [MdAst.AlignLeft, MdAst.AlignRight],
            header = [[MdBuild.text "Item"], [MdBuild.text "Count"]],
            rows = [[[MdBuild.text "a|b"], [MdBuild.code "42"]]]
          },
          MdBuild.taskList [(true, [MdBuild.para [MdBuild.text "Done"]]), (false, [MdBuild.para [MdBuild.text "Next"]])]
        ]
        val md = Md.encode doc
        val reparsed = Md.parse md
        val txt = Md.toText 80 doc
      in
        check ("table pipe escaped in cell", String.isSubstring "a\\|b" md);
        check ("table round-trip HTML identical", Md.toHtml reparsed = Md.toHtml doc);
        check ("Pretty toText has checkboxes", String.isSubstring "[x] Done" txt andalso String.isSubstring "[ ] Next" txt)
      end),

    Test.it "Audit regressions: 1) list trigger, indented block triggers & backslash URLs" (fn () =>
      let
        val indentedDoc = MdBuild.doc [
          MdBuild.para [MdBuild.text "  # not heading"],
          MdBuild.para [MdBuild.text "  - not bullet"]
        ]
        val indentedHtml = Md.toHtml (Md.parse (Md.encode indentedDoc))
        val rtDoc = MdBuild.doc [
          MdBuild.para [MdBuild.text "1) not ordered list"],
          MdBuild.para [MdBuild.link {destination = "https://example.com/a\\b", title = NONE, text = [MdBuild.text "bs"]}]
        ]
        val rtMd = Md.encode rtDoc
        val rtReparsed = Md.parse rtMd
      in
        check ("1) trigger escaped and round-trips as paragraph",
          not (String.isSubstring "<ol>" (Md.toHtml rtReparsed)));
        check ("indented # and - triggers do not become heading or list",
          not (String.isSubstring "<h1>" indentedHtml)
          andalso not (String.isSubstring "<ul>" indentedHtml)
          andalso String.isSubstring "<p># not heading</p>" indentedHtml
          andalso String.isSubstring "<p>- not bullet</p>" indentedHtml);
        check ("backslash URL round-trips identically",
          Md.toHtml rtReparsed = Md.toHtml rtDoc)
      end)
  ]

  val suite = Test.describe "markdown/emit" tests
end

structure MdEmitMain = Main (struct val name = "markdown/emit" val tests = MdEmitTest.suite end)
val () = MdEmitMain.main ()
