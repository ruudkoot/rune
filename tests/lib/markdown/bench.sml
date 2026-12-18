(* libraries: test/unit yaml markdown markdown/frontmatter *)
(* -O2 --count benchmarks for lib/markdown (docs/plans/lib/markdown.md, M12):
   stream fold, GFM parse+HTML, Markdown encode, and MdDoc surgical update. *)
structure MdBenchTest =
struct
  val check = Expect.that

  fun makeDoc (nSections : int) : string =
    let
      fun one i =
        let val s = Int.toString i in
          "## Section " ^ s ^ "\n\n"
          ^ "Paragraph with *emphasis*, **strong**, ~~old~~, and `code_" ^ s ^ "`.\n\n"
          ^ "- [ ] task " ^ s ^ "\n"
          ^ "- [x] done " ^ s ^ "\n\n"
        end
    in
      "---\ntitle: Benchmark\ndraft: true\n---\n\n# Root\n\n"
      ^ String.concat (List.tabulate (nSections, one))
    end

  val tests = [
    Test.it "bench 1: MdStream.fold over 500-section GFM document" (fn () =>
      let
        val src = makeDoc 500
        val count = MdStream.fold (fn (_, _, acc) => acc + 1) 0 (MdStream.fromString MdConfig.full src)
      in
        check ("event count > 5000", count > 5000)
      end),

    Test.it "bench 2: Md.parse + Md.toHtml + Md.encode over 200-section document" (fn () =>
      let
        val src = makeDoc 200
        val d = Md.parseWith MdConfig.full src
        val html = Md.toHtml d
        val encoded = Md.encode d
      in
        check ("html non-empty", String.size html > 10000);
        check ("encoded non-empty", String.size encoded > 10000)
      end),

    Test.it "bench 3: MdDoc 1-byte checkbox flip + YAML frontmatter bump on 300-section doc" (fn () =>
      let
        val src = makeDoc 300
        val d0 = MdDoc.parse src
        val d1 = MdDoc.setTaskChecked (d0, 300, true)
        val d2 = MdFrontmatter.updateYamlFrontmatter (d1, fn yd => YamlDoc.set (yd, YamlPath.parseDot ".draft", Yaml.Bool false))
        val st = MdDoc.diffStats d2
      in
        check ("preserved > 98% of bytes", #preservedBytes st * 100 >= #totalBytes st * 98);
        check ("only 1 Markdown block rewritten", #rewrittenNodes st = 1 andalso #preservedBytes st < #totalBytes st)
      end)
  ]

  val suite = Test.describe "markdown/bench" tests
end

structure MdBenchMain = Main (struct val name = "markdown/bench" val tests = MdBenchTest.suite end)
val () = MdBenchMain.main ()
