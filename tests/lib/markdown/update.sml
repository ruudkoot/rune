(* libraries: test/unit json yaml toml markdown markdown/frontmatter *)
(* Real-world lossless minimal-diff CST update tests: YAML & TOML frontmatter
   via YamlDoc/TomlDoc, 1-byte setTaskChecked, sections, tables, link rewriting,
   <!-- TOC --> updates, CRLF preservation, and atomic updateFile (M9). *)
structure MdUpdateTest =
struct
  val check = Expect.that

  val yamlBlogPost =
    "---\n"
    ^ "# Blog post metadata\n"
    ^ "title: Rune Markdown  # keep comment\n"
    ^ "draft: true\n"
    ^ "tags:\n"
    ^ "  - sml\n"
    ^ "---\n\n"
    ^ "# Overview\n\n"
    ^ "<!-- TOC -->\n"
    ^ "- old toc\n"
    ^ "<!-- /TOC -->\n\n"
    ^ "Hand-wrapped prose\n"
    ^ "with *custom* _style_ and [ref][home].\n\n"
    ^ "## Tasks\n\n"
    ^ "- [ ] Write parser\n"
    ^ "- [x] Ship YAML\n"
    ^ "- [ ] Ship Markdown\n\n"
    ^ "## Status\n\n"
    ^ "| Milestone | State |\n"
    ^ "| --- | --- |\n"
    ^ "| M1 | done |\n\n"
    ^ "[home]: https://old.example/docs\n"

  val tomlZolaPost =
    "+++\n"
    ^ "# Zola frontmatter\n"
    ^ "title = \"Release\"  # keep\n"
    ^ "draft = true\n"
    ^ "+++\n\n"
    ^ "# Release Notes\n\n"
    ^ "Unchanged body paragraph.\n"

  val tests = [
    Test.it "zero-edit byte-exact identity on YAML & TOML frontmatter Markdown" (fn () =>
      let
        val dy = MdDoc.parse yamlBlogPost
        val dt = MdDoc.parse tomlZolaPost
        val sty = MdDoc.diffStats dy
        val stt = MdDoc.diffStats dt
      in
        check ("YAML post exact identity", MdDoc.toString dy = yamlBlogPost);
        check ("TOML post exact identity", MdDoc.toString dt = tomlZolaPost);
        check ("YAML post 100% preserved", #preservedBytes sty = #totalBytes sty andalso #rewrittenNodes sty = 0);
        check ("TOML post 100% preserved", #preservedBytes stt = #totalBytes stt andalso #rewrittenNodes stt = 0)
      end),

    Test.it "lossless YAML frontmatter update via YamlDoc preserves comments & 100% of body" (fn () =>
      let
        val d0 = MdDoc.parse yamlBlogPost
        val d1 = MdFrontmatter.updateYamlFrontmatter (d0, fn yd =>
          YamlDoc.set (yd, YamlPath.parseDot ".draft", Yaml.Bool false))
        val out = MdDoc.toString d1
        val st = MdDoc.diffStats d1
      in
        check ("draft flipped to false", String.isSubstring "draft: false\n" out);
        check ("YAML header & inline comments preserved",
          String.isSubstring "# Blog post metadata\ntitle: Rune Markdown  # keep comment\n" out);
        check ("body wrapping untouched verbatim",
          String.isSubstring "Hand-wrapped prose\nwith *custom* _style_ and [ref][home].\n" out);
        check ("0 rewritten Markdown blocks", #rewrittenNodes st = 0 andalso #preservedBytes st < #totalBytes st)
      end),

    Test.it "lossless TOML frontmatter update via TomlDoc preserves comments & 100% of body" (fn () =>
      let
        val d0 = MdDoc.parse tomlZolaPost
        val d1 = MdFrontmatter.updateTomlFrontmatter (d0, fn td =>
          TomlDoc.set (td, TomlPath.parse "draft", Toml.Bool false))
        val out = MdDoc.toString d1
        val st = MdDoc.diffStats d1
      in
        check ("TOML draft updated", String.isSubstring "draft = false\n" out);
        check ("TOML comments preserved", String.isSubstring "# Zola frontmatter\ntitle = \"Release\"  # keep\n" out);
        check ("body untouched", String.isSubstring "# Release Notes\n\nUnchanged body paragraph.\n" out);
        check ("0 rewritten Markdown blocks", #rewrittenNodes st = 0 andalso #preservedBytes st < #totalBytes st)
      end),

    Test.it "lossless JSON frontmatter update via JsonDoc preserves formatting & body" (fn () =>
      let
        val jsonPost = "{\n  \"title\": \"Json Post\",\n  \"draft\": true\n}\n\n# Body\n\nKeep *prose* verbatim.\n"
        val d0 = MdDoc.parse jsonPost
        val d1 = MdFrontmatter.updateJsonFrontmatter (d0, fn jd =>
          JsonDoc.set (jd, JsonPointer.parse "/draft", Json.Bool false))
        val out = MdDoc.toString d1
        val st = MdDoc.diffStats d1
      in
        check ("JSON draft updated", String.isSubstring "\"draft\": false" out);
        check ("body untouched", String.isSubstring "# Body\n\nKeep *prose* verbatim.\n" out);
        check ("0 rewritten Markdown blocks", #rewrittenNodes st = 0 andalso #preservedBytes st < #totalBytes st)
      end),

    Test.it "1-byte surgical setTaskChecked flips only target checkbox" (fn () =>
      let
        val d0 = MdDoc.parse yamlBlogPost
        val d1 = MdDoc.setTaskChecked (d0, 2, true)
        val out = MdDoc.toString d1
        val st = MdDoc.diffStats d1
      in
        check ("same total byte length (1-byte diff!)", String.size out = String.size yamlBlogPost);
        check ("task 2 checked, tasks 0 & 1 unchanged",
          String.isSubstring "- [ ] Write parser\n- [x] Ship YAML\n- [x] Ship Markdown\n" out);
        check ("only 1 block rewritten", #rewrittenNodes st = 1)
      end),

    Test.it "section edits, renameHeading, table appendRow/setCell, updateToc & setLinkDef" (fn () =>
      let
        val d0 = MdDoc.parse yamlBlogPost
        val d1 = MdDoc.renameHeading (d0, MdPath.parse "#Tasks", [MdBuild.text "Checklist"])
        val d2 = MdDoc.appendToSection (d1, MdPath.parse "#Checklist", MdBuild.para [MdBuild.text "All tracked."])
        val d3 = MdDoc.updateToc (d2, 2)
        val d4 = MdDoc.setLinkDef (d3, "home", "https://new.example/docs", SOME "Docs")
        val out = MdDoc.toString d4
        (* Find Status table block index dynamically *)
        val tblIdx =
          let
            fun find i =
              case MdDoc.blockAt (d4, i) of
                SOME (MdAst.Table _) => i
              | SOME _ => find (i + 1)
              | NONE => ~1
          in find 0 end
        val d5 = MdDoc.appendTableRow (d4, tblIdx, [[MdBuild.text "M2"], [MdBuild.text "done"]])
        val d6 = MdDoc.setTableCell (d5, tblIdx, 0, 1, [MdBuild.text "verified"])
        val out6 = MdDoc.toString d6
      in
        check ("heading renamed", String.isSubstring "## Checklist\n" out);
        check ("appended paragraph in section", String.isSubstring "All tracked.\n" out);
        check ("TOC refreshed between markers",
          String.isSubstring "<!-- TOC -->\n- [Overview](#overview)\n  - [Checklist](#checklist)\n  - [Status](#status)\n<!-- /TOC -->" out);
        check ("link def updated", String.isSubstring "[home]: https://new.example/docs \"Docs\"\n" out);
        check ("table cell updated & row appended",
          String.isSubstring "verified" out6 andalso String.isSubstring "M2" out6)
      end),

    Test.it "rewriteLinks leaves unrelated blocks clean & atomic updateFile works" (fn () =>
      let
        val src = "# Title\n\nUntouched *para*.\n\nSee [docs](old/guide.md).\n"
        val d0 = MdDoc.parse src
        val d1 = MdDoc.rewriteLinks (d0, fn u => if u = "old/guide.md" then "new/guide.md" else u)
        val st = MdDoc.diffStats d1
        val tmpPath = OS.FileSys.tmpName ()
        val () = MdDoc.writeFile tmpPath d0
        val ustats = MdDoc.updateFile MdConfig.full tmpPath (fn d =>
          MdDoc.appendBlock (d, MdBuild.para [MdBuild.text "Appended."]))
        val reloaded = MdDoc.parseFile MdConfig.full tmpPath
        val () = OS.FileSys.remove tmpPath handle _ => ()
      in
        check ("link rewritten", String.isSubstring "See [docs](new/guide.md)." (MdDoc.toString d1));
        check ("only 1 block rewritten", #rewrittenNodes st = 1);
        check ("atomic updateFile persisted", String.isSubstring "Appended." (MdDoc.toString reloaded));
        check ("updateFile preserved original bytes", #preservedBytes ustats > 0)
      end)
  ]

  val suite = Test.describe "markdown/update" tests
end

structure MdUpdateMain = Main (struct val name = "markdown/update" val tests = MdUpdateTest.suite end)
val () = MdUpdateMain.main ()
