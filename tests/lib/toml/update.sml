(* libraries: test/unit toml *)
(* Real-world lossless minimal-diff CST update golden tests (docs/plans/lib/toml.md, M9). *)
structure TomlUpdateTest =
struct
  val check = Expect.that

  fun someEq (SOME v, expected) = Toml.equal (v, expected)
    | someEq (NONE, _) = false

  val cargoSample =
    "# Top-level Cargo manifest\n"
    ^ "[package]\n"
    ^ "name    = \"rune-demo\"   # crate name\n"
    ^ "version = \"0.1.0\"       # bump me\n"
    ^ "edition = \"2024\"\n\n"
    ^ "# Runtime dependencies\n"
    ^ "[dependencies]\n"
    ^ "serde = { version = \"1.0\", features = [\"derive\"] }\n"
    ^ "unicode = \"0.9\"\n\n"
    ^ "[package.metadata]\n"
    ^ "msrv = \"1.85\"\n\n"
    ^ "[[bin]]\n"
    ^ "name = \"cli\"\n"
    ^ "path = \"src/main.rs\"\n"
    ^ "# EOF footer comment\n"

  val tests = [
    Test.it "zero-edit byte-exact identity on richly commented Cargo.toml" (fn () =>
      let
        val d = TomlDoc.parse cargoSample
        val stats = TomlDoc.diffStats d
      in
        check ("exact string identity", TomlDoc.toString d = cargoSample);
        check ("100% preserved bytes", #preservedBytes stats = #totalBytes stats);
        check ("0 rewritten items", #rewrittenNodes stats = 0)
      end),

    Test.it "minimal 1-line version bump preserves alignment, comments & split [package.metadata]" (fn () =>
      let
        val d0 = TomlDoc.parse cargoSample
        val d1 = TomlDoc.set (d0, TomlPath.parse "package.version", Toml.String "0.2.0")
        val out = TomlDoc.toString d1
        val stats = TomlDoc.diffStats d1
      in
        check ("updated version value", someEq (TomlDoc.get (d1, TomlPath.parse "package.version"), Toml.String "0.2.0"));
        check ("alignment and inline comment preserved", String.isSubstring "version = \"0.2.0\"       # bump me\n" out);
        check ("name line untouched", String.isSubstring "name    = \"rune-demo\"   # crate name\n" out);
        check ("split metadata untouched", String.isSubstring "[package.metadata]\nmsrv = \"1.85\"\n" out);
        check ("footer untouched", String.isSubstring "# EOF footer comment\n" out);
        check ("high preserved ratio", #preservedBytes stats * 100 >= #totalBytes stats * 80);
        check ("1 rewritten item", #rewrittenNodes stats = 1)
      end),

    Test.it "surgical edit inside inline table and nested array" (fn () =>
      let
        val d0 = TomlDoc.parse cargoSample
        val d1 = TomlDoc.set (d0, TomlPath.parse "dependencies.serde.version", Toml.String "1.0.219")
        val d2 = TomlDoc.appendArray (d1, TomlPath.parse "dependencies.serde.features", Toml.String "rc")
        val out = TomlDoc.toString d2
      in
        check ("serde version updated", someEq (TomlDoc.get (d2, TomlPath.parse "dependencies.serde.version"), Toml.String "1.0.219"));
        check ("serde features appended",
          someEq (TomlDoc.get (d2, TomlPath.parse "dependencies.serde.features"),
                  Toml.Array [Toml.String "derive", Toml.String "rc"]));
        check ("unicode dep untouched", String.isSubstring "unicode = \"0.9\"\n" out)
      end),

    Test.it "insert key into existing section lands before blank line separator" (fn () =>
      let
        val d0 = TomlDoc.parse cargoSample
        val d1 = TomlDoc.set (d0, TomlPath.parse "package.license", Toml.String "MIT")
        val out = TomlDoc.toString d1
      in
        check ("license inserted before blank line",
          String.isSubstring "edition = \"2024\"\nlicense = \"MIT\"\n\n# Runtime dependencies\n" out);
        check ("re-parses cleanly", someEq (TomlDoc.get (d1, TomlPath.parse "package.license"), Toml.String "MIT"))
      end),

    Test.it "appendTable and deleteTableAt on [[bin]] array of tables" (fn () =>
      let
        val d0 = TomlDoc.parse cargoSample
        val d1 = TomlDoc.appendTable (d0, TomlPath.parse "bin", [("name", Toml.String "worker"), ("path", Toml.String "src/worker.rs")])
        val d2 = TomlDoc.set (d1, TomlPath.parse "bin[1].path", Toml.String "src/bin/worker.rs")
        val d3 = TomlDoc.deleteTableAt (d2, TomlPath.parse "bin", 0)
      in
        check ("2 bins after append", case TomlDoc.get (d2, TomlPath.parse "bin") of SOME (Toml.Array xs) => List.length xs = 2 | _ => false);
        check ("bin[1].path patched", someEq (TomlDoc.get (d2, TomlPath.parse "bin[1].path"), Toml.String "src/bin/worker.rs"));
        check ("1 bin after deleteTableAt 0", someEq (TomlDoc.get (d3, TomlPath.parse "bin[0].name"), Toml.String "worker"))
      end),

    Test.it "insertBefore, insertAfter, renameKey, mergeTable, delete" (fn () =>
      let
        val s = "[app]\nalpha = 1  # first\ngamma = 3\n"
        val d1 = TomlDoc.insertAfter (TomlDoc.parse s, TomlPath.parse "app", "alpha", "beta", Toml.Int (IntInf.fromInt 2))
        val d2 = TomlDoc.insertBefore (d1, TomlPath.parse "app", "alpha", "zero", Toml.Int (IntInf.fromInt 0))
        val d3 = TomlDoc.renameKey (d2, TomlPath.parse "app", "alpha", "one")
        val d4 = TomlDoc.mergeTable (d3, TomlPath.parse "app", [("gamma", Toml.Int (IntInf.fromInt 30)), ("delta", Toml.Int (IntInf.fromInt 40))])
        val d5 = TomlDoc.delete (d4, TomlPath.parse "app.zero")
      in
        check ("key order preserved", TomlDoc.keys (d5, TomlPath.parse "app") = ["one", "beta", "gamma", "delta"]);
        check ("rename kept inline comment", TomlDoc.inlineComment (d5, TomlPath.parse "app.one") = SOME "first");
        check ("gamma updated", someEq (TomlDoc.get (d5, TomlPath.parse "app.gamma"), Toml.Int (IntInf.fromInt 30)));
        check ("zero deleted", not (TomlDoc.exists (d5, TomlPath.parse "app.zero")))
      end),

    Test.it "header/inline/footer comments & style/radix/layout/form setters" (fn () =>
      let
        val s = "# old hdr\n[cfg]\nmode = 493\npath = \"C:/tmp\"\nitems = [1, 2]\n"
        val d0 = TomlDoc.parse s
        val () = check ("read headerComment", TomlDoc.headerComment (d0, TomlPath.parse "cfg") = SOME "old hdr")
        val d1 = TomlDoc.setHeaderComment (d0, TomlPath.parse "cfg", SOME "new hdr")
        val d2 = TomlDoc.setInlineComment (d1, TomlPath.parse "cfg.mode", SOME "rwxr-xr-x")
        val d3 = TomlDoc.setIntRadix (d2, TomlPath.parse "cfg.mode", TomlStream.Octal)
        val d4 = TomlDoc.setStringStyle (d3, TomlPath.parse "cfg.path", TomlStream.Literal)
        val d5 = TomlDoc.setArrayLayout (d4, TomlPath.parse "cfg.items", TomlDoc.MultiLine)
        val d6 = TomlDoc.setFooterComment (d5, SOME "end of file")
        val out = TomlDoc.toString d6
      in
        check ("new header", TomlDoc.headerComment (d6, TomlPath.parse "cfg") = SOME "new hdr");
        check ("inline comment", TomlDoc.inlineComment (d6, TomlPath.parse "cfg.mode") = SOME "rwxr-xr-x");
        check ("octal format", String.isSubstring "mode = 0o755  # rwxr-xr-x" out);
        check ("literal string", String.isSubstring "path = 'C:/tmp'" out);
        check ("multiline array", String.isSubstring "items = [\n  1,\n  2,\n]" out);
        check ("footer comment", TomlDoc.footerComment d6 = SOME "end of file");
        check ("semantic values preserved", Toml.equal (TomlDoc.toValue d6, TomlDoc.toValue d0))
      end),

    Test.it "CRLF preservation & dotted-key in-place patch & atomic updateFile" (fn () =>
      let
        val crlfDoc = "# win\r\n[s]\r\na.b = 1  # keep\r\nc = 2\r\n"
        val d0 = TomlDoc.parse crlfDoc
        val d1 = TomlDoc.set (d0, TomlPath.parse "s.a.b", Toml.Int (IntInf.fromInt 99))
        val out = TomlDoc.toString d1
        val tmpPath = OS.FileSys.tmpName ()
        val () = TomlDoc.writeFile tmpPath d0
        val stats = TomlDoc.updateFile TomlConfig.default tmpPath (fn doc =>
          TomlDoc.set (doc, TomlPath.parse "s.c", Toml.Int (IntInf.fromInt 200)))
        val reloaded = TomlDoc.parseFile TomlConfig.default tmpPath
        val () = OS.FileSys.remove tmpPath handle _ => ()
      in
        check ("CRLF identity", TomlDoc.toString d0 = crlfDoc);
        check ("dotted key patched with CRLF", out = "# win\r\n[s]\r\na.b = 99  # keep\r\nc = 2\r\n");
        check ("atomic updateFile persisted", someEq (TomlDoc.get (reloaded, TomlPath.parse "s.c"), Toml.Int (IntInf.fromInt 200)));
        check ("updateFile preserved bytes", #preservedBytes stats > 0)
      end),

    Test.it "TomlPatch structural diff, apply, applyWithLimits, merge patch & Test failures" (fn () =>
      let
        val a = Toml.parse "a = 1\narr = [1, 2]\n[b]\nx = 10\ny = 20\n"
        val b = Toml.parse "a = 1\narr = [1, 3, 4]\nc = \"hi\"\n[b]\ny = 25\nz = 30\n"
        val p = TomlPatch.diff (a, b)
        val applied = TomlPatch.apply (p, a)
        val manual = [
          TomlPatch.Test {path = TomlPath.parse "a", value = Toml.Int (IntInf.fromInt 1)},
          TomlPatch.Copy {from = TomlPath.parse "b.x", path = TomlPath.parse "xCopy"},
          TomlPatch.Move {from = TomlPath.parse "b.x", path = TomlPath.parse "xMoved"},
          TomlPatch.Add {path = TomlPath.parse "added", value = Toml.Bool true},
          TomlPatch.Replace {path = TomlPath.parse "a", value = Toml.Int (IntInf.fromInt 2)},
          TomlPatch.Remove {path = TomlPath.parse "b.y"}
        ]
        val manuallyPatched = TomlPatch.applyWithLimits TomlConfig.defaultLimits (manual, a)
        val mpBase = Toml.parse "a = 1\narr = [1, 2]\n[b]\nx = 10\ny = 20\n"
        val mpAfter = Toml.parse "a = 1\narr = [1, 3, 4]\nc = \"hi\"\n[b]\nx = 10\ny = 25\nz = 30\n"
        val mp = TomlPatch.diffMergePatch (mpBase, mpAfter)
        val merged = TomlPatch.applyMergePatch (mp, mpBase)
        val testFailed =
          (ignore (TomlPatch.apply ([TomlPatch.Test {path = TomlPath.parse "a", value = Toml.Int (IntInf.fromInt 999)}], a)); false)
          handle TomlPos.TomlError _ => true
      in
        check ("TomlPatch.diff/apply roundtrip", Toml.equal (applied, b));
        check ("TomlPatch manual ops",
          someEq (TomlPath.get (TomlPath.parse "xCopy", manuallyPatched), Toml.Int (IntInf.fromInt 10))
          andalso someEq (TomlPath.get (TomlPath.parse "xMoved", manuallyPatched), Toml.Int (IntInf.fromInt 10))
          andalso (case TomlPath.get (TomlPath.parse "b.x", manuallyPatched) of NONE => true | SOME _ => false)
          andalso someEq (TomlPath.get (TomlPath.parse "a", manuallyPatched), Toml.Int (IntInf.fromInt 2)));
        check ("TomlPatch merge patch roundtrip", Toml.equal (merged, mpAfter));
        check ("TomlPatch.Test failure raises TomlError", testFailed)
      end),

    Test.it "TomlCursor O(1) batch edits preserve untouched tables and comments" (fn () =>
      let
        val src =
          "# global comment\n"
          ^ "[keep]\n"
          ^ "x = 42  # preserve inline\n\n"
          ^ "[items]\n"
          ^ "seed = 0\n"
        val c0 = valOf (TomlCursor.downKey (TomlCursor.fromDoc (TomlDoc.parse src), "items"))
        val cSeed = valOf (TomlCursor.downKey (c0, "seed"))
        fun addN (0, cur) = cur
          | addN (k, cur) =
              addN (k - 1, TomlCursor.insertAfterKey ("k" ^ Int.toString k, Toml.Int (IntInf.fromInt k)) cur)
        val cEdited = addN (400, cSeed)
        val out = TomlDoc.toString (TomlCursor.toDoc cEdited)
      in
        check ("TomlCursor batch preserves untouched [keep] and comment",
          String.isSubstring "x = 42  # preserve inline" out
          andalso String.isSubstring "# global comment" out);
        check ("TomlCursor batch inserted first and last keys",
          String.isSubstring "k1 = 1" out andalso String.isSubstring "k400 = 400" out)
      end)
  ]

  val suite = Test.describe "toml/update" tests
end

structure TomlUpdateMain = Main (struct val name = "toml/update" val tests = TomlUpdateTest.suite end)
val () = TomlUpdateMain.main ()
