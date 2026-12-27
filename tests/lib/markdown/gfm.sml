(* libraries: test/unit markdown *)
(* Full GitHub Flavored Markdown 0.29.0-gfm.13 extension tests:
   Tables, Strikethrough, Task List Items, Extended Autolinks, and Disallowed
   Raw HTML Tagfilter (docs/plans/lib/markdown.md, M9). *)
structure MdGfmTest =
struct
  val check = Expect.that

  fun gfmHtml s = Md.toHtmlWith MdConfig.gfmHtml (Md.parseWith MdConfig.gfm s)
  fun cmHtml s = Md.toHtmlWith MdConfig.commonmarkHtml (Md.parseWith MdConfig.commonmark s)

  val tests = [
    Test.it "GFM 4.10 pipe tables: alignment, padding, truncation, \\| in code spans, interrupting paragraph" (fn () =>
      let
        val t1 = "| foo | bar |\n| :--- | ---: |\n| baz | bim |\n"
        val t2 = "| f\\|oo  |\n| ------ |\n| b `\\|` az |\n| b **\\|** im |\n"
        val t3 = "intro\n| a | b |\n| - | - |\n| 1 | 2 | 3 |\n| 4 |\n"
        val h1 = gfmHtml t1
        val h2 = gfmHtml t2
        val h3 = gfmHtml t3
      in
        check ("left/right align", String.isSubstring "<th align=\"left\">foo</th>" h1 andalso String.isSubstring "<td align=\"right\">bim</td>" h1);
        check ("escaped pipe in code span (Ex 200)", String.isSubstring "<td>b <code>|</code> az</td>" h2);
        check ("escaped pipe in strong", String.isSubstring "<td>b <strong>|</strong> im</td>" h2);
        check ("table interrupts para & pads/truncates cells",
          String.isSubstring "<p>intro</p>\n<table>" h3
          andalso String.isSubstring "<td>1</td>\n<td>2</td>" h3
          andalso not (String.isSubstring "<td>3</td>" h3)
          andalso String.isSubstring "<td>4</td>\n<td></td>" h3);
        check ("CommonMark disables tables", not (String.isSubstring "<table>" (cmHtml t1)))
      end),

    Test.it "GFM 6.5 strikethrough: single/double tilde only, 3+ tildes ignored, no cross-paragraph" (fn () =>
      (check ("double tilde", gfmHtml "~~Hi~~ Hello\n" = "<p><del>Hi</del> Hello</p>\n");
       check ("single tilde", gfmHtml "~one~ and ~~two~~\n" = "<p><del>one</del> and <del>two</del></p>\n");
       check ("mismatched lengths do not match", gfmHtml "~a~~\n" = "<p>~a~~</p>\n");
       check ("triple tilde ignored", gfmHtml "a ~~~nope~~~ b\n" = "<p>a ~~~nope~~~ b</p>\n");
       check ("no cross-paragraph", gfmHtml "a ~~b\n\nc~~\n" = "<p>a ~~b</p>\n<p>c~~</p>\n");
       check ("CommonMark disables strikethrough", cmHtml "~~Hi~~\n" = "<p>~~Hi~~</p>\n"))),

    Test.it "GFM 5.3 task list items: nested, tight/loose, case-insensitive X, non-list ignored" (fn () =>
      let
        val src = "- [ ] todo\n- [x] done\n  - [X] subdone\n  - [ ] subtodo\n\n[x] not a list\n"
        val doc = Md.parseWith MdConfig.gfm src
        val html = Md.toHtmlWith MdConfig.gfmHtml doc
        val tasks = MdAst.extractTasks doc
      in
        check ("4 tasks extracted", List.length tasks = 4);
        check ("task states", List.map #checked tasks = [false, true, true, false]);
        check ("unchecked checkbox html", String.isSubstring "<li><input disabled=\"\" type=\"checkbox\"> todo</li>" html);
        check ("checked checkbox html", String.isSubstring "<li><input checked=\"\" disabled=\"\" type=\"checkbox\"> done\n" html);
        check ("non-list paragraph unchanged", String.isSubstring "<p>[x] not a list</p>" html)
      end),

    Test.it "GFM 6.9 extended autolinks: www, http/https/ftp, email, mailto, xmpp, trailing punct" (fn () =>
      (check ("www autolink", gfmHtml "Visit www.commonmark.org.\n" = "<p>Visit <a href=\"http://www.commonmark.org\">www.commonmark.org</a>.</p>\n");
       check ("https with balanced parens", gfmHtml "(See https://example.com/a(b)!)\n" = "<p>(See <a href=\"https://example.com/a(b)\">https://example.com/a(b)</a>!)</p>\n");
       check ("ftp autolink", gfmHtml "At ftp://foo.bar.baz.\n" = "<p>At <a href=\"ftp://foo.bar.baz\">ftp://foo.bar.baz</a>.</p>\n");
       check ("email autolink", gfmHtml "Mail foo@bar.baz.\n" = "<p>Mail <a href=\"mailto:foo@bar.baz\">foo@bar.baz</a>.</p>\n");
       check ("mailto & xmpp", gfmHtml "mailto:a@b.c xmpp:a@b.c/res.\n" = "<p><a href=\"mailto:a@b.c\">mailto:a@b.c</a> <a href=\"xmpp:a@b.c/res\">xmpp:a@b.c/res</a>.</p>\n");
       check ("entity semicolon stripped", gfmHtml "www.example.com/a&hl;\n" = "<p><a href=\"http://www.example.com/a\">www.example.com/a</a>&amp;hl;</p>\n");
       check ("underscore in last 2 domain labels rejected", gfmHtml "www.a.b._c www.a._b.c\n" = "<p>www.a.b._c www.a._b.c</p>\n");
       check ("no autolink inside existing link", gfmHtml "[www.a.b](https://x.y)\n" = "<p><a href=\"https://x.y\">www.a.b</a></p>\n"))),

    Test.it "GFM 6.11 disallowed raw HTML tagfilter escapes all 9 dangerous tags" (fn () =>
      let
        val html = gfmHtml "<script>alert(1)</script>\n\n<IFRAME src=\"x\"> <style>b</style> <div>ok</div>\n"
      in
        check ("script escaped", String.isSubstring "&lt;script>" html andalso String.isSubstring "&lt;/script>" html);
        check ("IFRAME escaped case-insensitively", String.isSubstring "&lt;IFRAME src=\"x\">" html);
        check ("style escaped", String.isSubstring "&lt;style>b&lt;/style>" html);
        check ("safe div untouched", String.isSubstring "<div>ok</div>" html);
        check ("commonmarkHtml leaves script raw", String.isSubstring "<script>" (cmHtml "<script>x</script>\n"))
      end),

    Test.it "Audit regressions: nested task order, autolink domain/O(n), lazy continuation & bracket O(n)" (fn () =>
      let
        fun repeat (n, s) = String.concat (List.tabulate (n, fn _ => s))
        (* 1. Nested task extraction in document pre-order *)
        val nestedTasksSrc = "- [ ] parent1\n  - [ ] child1\n- [x] parent2\n"
        val nestedTasks = MdAst.extractTasks (Md.parseWith MdConfig.gfm nestedTasksSrc)

        (* 2. Extended autolink domain validation & pathological O(n) inputs *)
        val badTrailingDotHost = gfmHtml "See http://a../path and www.example.com./foo\n"
        val okThirdLabelUs = gfmHtml "See www._a.b.c\n"
        val okTrailUs = gfmHtml "See www.example.com_\n"
        val badEmailHyphen = cmHtml "<a@foo->\n"
        val pathoAuto1 = gfmHtml (repeat (2000, "www.a_b/"))
        val pathoAuto2 = gfmHtml (repeat (2000, "www.a_"))
        val pathoAuto3 = gfmHtml ("http://example.com/" ^ repeat (3000, ")"))

        (* 3. Pathological O(n) inline links, nested images & lazy continuation *)
        val pathoInlineLink = cmHtml (repeat (2000, "[a]("))
        val pathoNestedImg = cmHtml (repeat (300, "![a ") ^ "x" ^ repeat (300, "](u)"))
        val pathoLazyQuote = cmHtml (repeat (2000, "> a\nb\n"))
        val pathoLazyList = cmHtml ("- a\n" ^ repeat (2000, "b\n"))
        val deepSingleLineQuote =
          (ignore (Md.parseWith MdConfig.gfm (repeat (200, "> ") ^ "a\nb\n")); false)
          handle MdPos.MdError e => #category e = MdPos.Limit
      in
        check ("nested tasks extracted in true document order",
          List.map #text nestedTasks = ["parent1", "child1", "parent2"]
          andalso List.map #checked nestedTasks = [false, false, true]
          andalso List.map #index nestedTasks = [0, 1, 2]);
        check ("invalid dotted domain before /path rejected",
          not (String.isSubstring "<a href" badTrailingDotHost));
        check ("valid 3rd-segment underscore & trailing underscore trimmed",
          String.isSubstring "href=\"http://www._a.b.c\"" okThirdLabelUs
          andalso String.isSubstring "href=\"http://www.example.com\">www.example.com</a>_" okTrailUs);
        check ("email autolink label ending with hyphen rejected",
          badEmailHyphen = "<p>&lt;a@foo-&gt;</p>\n");
        check ("pathological autolinks complete in linear time",
          String.size pathoAuto1 > 0 andalso String.size pathoAuto2 > 0
          andalso String.isSubstring "href=\"http://example.com/\"" pathoAuto3);
        check ("pathological [a]( and nested images complete in linear time",
          String.size pathoInlineLink > 0 andalso String.isSubstring "<img " pathoNestedImg);
        check ("pathological lazy blockquote & list continuations complete in linear time",
          String.isSubstring "<blockquote>" pathoLazyQuote andalso String.isSubstring "<ul>" pathoLazyList);
        check ("deep single-line > > > with lazy line enforces maxDepth", deepSingleLineQuote)
      end)
  ]

  val suite = Test.describe "markdown/gfm" tests
end

structure MdGfmMain = Main (struct val name = "markdown/gfm" val tests = MdGfmTest.suite end)
val () = MdGfmMain.main ()
