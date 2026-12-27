(* libraries: test/unit json yaml toml markdown markdown/frontmatter *)
(* Opt-in modern Markdown extensions: YAML/TOML/JSON frontmatter, footnotes,
   heading IDs/slugs, math, GitHub alerts, smart punctuation, definition lists,
   CommonMark XML, JSON AST, and MdAst.lint (docs/plans/lib/markdown.md, M9). *)
structure MdExtensionsTest =
struct
  val check = Expect.that

  val tests = [
    Test.it "YAML (---), TOML (+++), and JSON frontmatter + thematic break fallback" (fn () =>
      let
        val yamlMd = "---\ntitle: Rune Guide\ndraft: false\ntags: [sml, docs]\n---\n\n# Body\n"
        val tomlMd = "+++\ntitle = \"Zola Post\"\nweight = 10\n+++\n\n# Body\n"
        val jsonMd = "{\n  \"title\": \"Json Post\",\n  \"count\": 3\n}\n\n# Body\n"
        val ruleOnly = "---\n\n# Not Frontmatter\n"
        val dY = MdDoc.parse yamlMd
        val dT = MdDoc.parse tomlMd
        val dJ = MdDoc.parse jsonMd
        val dR = Md.parseWith MdConfig.full ruleOnly
      in
        check ("YAML frontmatter parsed",
          case MdFrontmatter.yamlFrontmatter dY of
            SOME value =>
              (case Yaml.getField ("title", value) of SOME v => Yaml.equal (v, Yaml.String "Rune Guide") | NONE => false)
          | NONE => false);
        check ("TOML frontmatter parsed",
          case MdFrontmatter.tomlFrontmatter dT of
            SOME value =>
              (case Toml.getField ("weight", value) of SOME v => Toml.equal (v, Toml.Int (IntInf.fromInt 10)) | NONE => false)
          | NONE => false);
        check ("JSON frontmatter parsed",
          case MdFrontmatter.jsonFrontmatter dJ of
            SOME value => Json.member ("title", value) = SOME (Json.String "Json Post")
          | NONE => false);
        check ("unclosed --- falls back to Rule",
          not (Option.isSome (#frontmatter dR))
          andalso (case #blocks dR of MdAst.Rule _ :: MdAst.Heading _ :: _ => true | _ => false));
        check ("invalid YAML frontmatter raises MdPos.Frontmatter",
          (ignore (MdFrontmatter.yamlFrontmatter (MdDoc.parse "---\na: [unclosed\n---\n")); false)
          handle MdPos.MdError e => #category e = MdPos.Frontmatter)
      end),

    Test.it "footnotes, heading IDs & deduplicated TOC slugs" (fn () =>
      let
        val src =
          "# Intro {#custom-intro}\n\n"
          ^ "See note[^n1].\n\n"
          ^ "## Setup\n\n"
          ^ "## Setup\n\n"
          ^ "[^n1]: Footnote *body*.\n"
        val doc = Md.parseWith MdConfig.full src
        val toc = MdAst.extractToc doc
        val html = Md.toHtmlWith MdConfig.safeHtml doc
      in
        check ("3 TOC entries", List.length toc = 3);
        check ("deduplicated slugs", List.map #slug toc = ["custom-intro", "setup", "setup-1"]);
        check ("footnote ref in HTML", String.isSubstring "href=\"#fn-n1\"" html);
        check ("footnote section rendered", String.isSubstring "<section class=\"footnotes\">" html);
        check ("explicit heading id in HTML", String.isSubstring "<h1 id=\"custom-intro\">Intro</h1>" html)
      end),

    Test.it "math, GitHub alerts, smart punctuation & definition lists" (fn () =>
      let
        val src =
          "Formula $E = mc^2$ -- nice...\n\n"
          ^ "$$\n\\int_0^1 x^2 dx\n$$\n\n"
          ^ "> [!WARNING]\n"
          ^ "> Watch out for `null`.\n\n"
          ^ "Term\n: Definition text\n"
        val doc = Md.parseWith MdConfig.full src
        val html = Md.toHtmlWith MdConfig.gfmHtml doc
      in
        check ("inline math", String.isSubstring "<span class=\"math inline\">E = mc^2</span>" html);
        check ("en-dash & ellipsis smart punct", String.isSubstring "\226\128\147" html andalso String.isSubstring "\226\128\166" html);
        check ("display math block", String.isSubstring "<div class=\"math display\">\\int_0^1 x^2 dx</div>" html);
        check ("GitHub warning alert", String.isSubstring "markdown-alert-warning" html);
        check ("definition list", String.isSubstring "<dl>\n<dt>Term</dt>\n<dd>Definition text</dd>\n</dl>" html)
      end),

    Test.it "CommonMark XML, JSON AST & MdAst.lint warnings" (fn () =>
      let
        val src =
          "# Title\n\n"
          ^ "### Skipped H2\n\n"
          ^ "[empty]()\n\n"
          ^ "[dup]: https://a.example\n"
          ^ "[dup]: https://b.example\n"
        val doc = Md.parseWith MdConfig.full src
        val xml = Md.toCommonMarkXml doc
        val j = MdFrontmatter.toJson doc
        val warns = MdAst.lint doc
        val hasKind = fn k => List.exists (fn w => #kind w = k) warns
      in
        check ("CommonMark XML DTD header", String.isSubstring "http://commonmark.org/xml/1.0" xml);
        check ("XML sourcepos attr", String.isSubstring "sourcepos=\"" xml);
        check ("JSON AST root type=document", Json.member ("type", j) = SOME (Json.String "document"));
        check ("lint catches SkippedHeadingLevel", hasKind MdPos.SkippedHeadingLevel);
        check ("lint catches EmptyLinkTarget", hasKind MdPos.EmptyLinkTarget);
        check ("lint catches DuplicateLinkDef", hasKind MdPos.DuplicateLinkDef);
        check ("lint catches UnusedLinkDef", hasKind MdPos.UnusedLinkDef)
      end),

    Test.it "Audit regressions: safeHtml URL sanitization, explicit heading ID dedup & JSON frontmatter braces" (fn () =>
      let
        val xssMd =
          "[js](javascript:alert(1)) "
          ^ "[tab](java&#x09;script:alert(2)) "
          ^ "[vb](vbscript:x) "
          ^ "[fl](file:///etc/passwd) "
          ^ "[dhtml](data:text/html,<script>x</script>) "
          ^ "[dsvg](data:image/svg+xml,<svg/>) "
          ^ "![okpng](data:image/png;base64,AA==) "
          ^ "[ok](https://example.com)\n"
        val safeOut = Md.toHtmlWith MdConfig.safeHtml (Md.parseWith MdConfig.gfm xssMd)
        val unsafeOut = Md.toHtmlWith MdConfig.gfmHtml (Md.parseWith MdConfig.gfm "[js](javascript:alert(1))\n")

        val dupIdMd = "# Intro {#intro}\n\n# Intro\n"
        val dupIdHtml = Md.toHtmlWith MdConfig.safeHtml (Md.parseWith MdConfig.full dupIdMd)

        val braceJsonMd = "{\n  \"title\": \"Hello } and { world\"\n}\n\n# Body\n"
        val dBrace = MdDoc.parse braceJsonMd
        val (ev1, dec1) = MdStream.feed (MdStream.pushDecoder MdConfig.full, Word8VectorSlice.full (Byte.stringToBytes braceJsonMd))
        val streamEvs = ev1 @ MdStream.finishPush dec1
      in
        check ("safeHtml strips javascript/tab-obfuscated/vbscript/file/html-data/svg-data URLs",
          not (String.isSubstring "javascript:" safeOut)
          andalso not (String.isSubstring "vbscript:" safeOut)
          andalso not (String.isSubstring "file:" safeOut)
          andalso not (String.isSubstring "data:text/html" safeOut)
          andalso not (String.isSubstring "data:image/svg" safeOut));
        check ("safeHtml preserves data:image/png and https URLs",
          String.isSubstring "src=\"data:image/png;base64,AA==\"" safeOut
          andalso String.isSubstring "href=\"https://example.com\"" safeOut);
        check ("gfmHtml with unsafeHtml=true preserves href verbatim",
          String.isSubstring "href=\"javascript:alert(1)\"" unsafeOut);
        check ("explicit heading ID deduplicates subsequent auto-slug",
          String.isSubstring "<h1 id=\"intro\">Intro</h1>" dupIdHtml
          andalso String.isSubstring "<h1 id=\"intro-1\">Intro</h1>" dupIdHtml);
        check ("JSON frontmatter with braces inside strings parses in MdDoc and MdStream",
          (case MdFrontmatter.jsonFrontmatter dBrace of
             SOME v => Json.member ("title", v) = SOME (Json.String "Hello } and { world")
           | NONE => false)
          andalso List.exists (fn (MdStream.Frontmatter {kind = MdAst.FmJson, ...}, _) => true | _ => false) streamEvs)
      end)
  ]

  val suite = Test.describe "markdown/extensions" tests
end

structure MdExtensionsMain = Main (struct val name = "markdown/extensions" val tests = MdExtensionsTest.suite end)
val () = MdExtensionsMain.main ()
