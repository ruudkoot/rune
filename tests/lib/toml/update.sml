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
      end),

    Test.it "regression: TomlDoc dotted-table extension, section replace, AoT negative idx & inline comments" (fn () =>
      let
        fun raisesCat cat f =
          (ignore (f ()); false)
          handle TomlPos.TomlError e => #category e = cat

        (* 1. Tight maxInputBytes equal to exact file size *)
        val exactSrc = "a = \"hello\"\n"
        val tightCfg = TomlConfig.withLimits {
          maxDepth = SOME 32, maxKeySegments = SOME 32, maxKeys = SOME 100,
          maxTables = SOME 100, maxArrayItems = SOME 100, maxStringBytes = SOME 100,
          maxNumberDigits = SOME 64, maxInputBytes = SOME (String.size exactSrc)
        } TomlConfig.v1_1
        val dTight = TomlDoc.parseWith tightCfg exactSrc

        (* 2. Extending a dotted-key table extends with dotted key (never illegal [a.b]) *)
        val dDot = TomlDoc.set (TomlDoc.parse "[a]\nb.x = 1\n", TomlPath.parse "a.b.y", Toml.Int (IntInf.fromInt 2))

        (* 3. Replacing an existing [a] section with a new Table or scalar *)
        val dRepTbl = TomlDoc.set (TomlDoc.parse "[a]\nx = 1\n", TomlPath.parse "a", Toml.Table [("y", Toml.Int (IntInf.fromInt 2))])
        val dRepSc = TomlDoc.set (TomlDoc.parse "[a]\nx = 1\n[a.b]\ny = 2\n", TomlPath.parse "a.b", Toml.Int (IntInf.fromInt 5))

        (* 4. Setting a Table inside an AoT element & negative AoT index *)
        val aotSrc = "[[bin]]\nname = \"a\"\n\n[[bin]]\nname = \"b\"\n"
        val dAotTbl = TomlDoc.set (TomlDoc.parse aotSrc, TomlPath.parse "bin[0].env", Toml.Table [("K", Toml.String "V")])
        val dAotNeg = TomlDoc.set (dAotTbl, TomlPath.parse "bin[-1].name", Toml.String "last")
        val dAotDelNeg = TomlDoc.deleteTableAt (dAotNeg, TomlPath.parse "bin", ~1)

        (* 5. Dotted keys inside inline table: replace and delete *)
        val dInlDot = TomlDoc.parse "t = { a.b = 1, a.c = 2 }\n"
        val dInlRep = TomlDoc.set (dInlDot, TomlPath.parse "t.a", Toml.Int (IntInf.fromInt 99))
        val dInlDel = TomlDoc.delete (dInlDot, TomlPath.parse "t.a")

        (* 6. Multiline array & inline table with comment before comma + standalone comments *)
        val cmtArrSrc = "xs = [\n  # core\n  1 # before comma\n  ,\n  # extra\n  2,\n]\n"
        val dCmtArr = TomlDoc.appendArray (TomlDoc.parse cmtArrSrc, TomlPath.parse "xs", Toml.Int (IntInf.fromInt 3))
        val cmtArrOut = TomlDoc.toString dCmtArr
        val cmtTblSrc = "t = {\n  # first\n  a = 1 # before comma\n  ,\n  b = 2,\n}\n"
        val dCmtTbl = TomlDoc.set (TomlDoc.parse cmtTblSrc, TomlPath.parse "t.b", Toml.Int (IntInf.fromInt 20))
        val cmtTblOut = TomlDoc.toString dCmtTbl

        (* 7. ensureTable & setTableForm on subtable [a.b] under [a] *)
        val dEnsInl = TomlDoc.ensureTable (TomlDoc.parse "[a]\nx = 1\n", TomlPath.parse "a.sub", TomlDoc.InlineTable)
        val subTblSrc = "[a]\nx = 1\n\n[a.b]\ny = 2\n"
        val dFormInl = TomlDoc.setTableForm (TomlDoc.parse subTblSrc, TomlPath.parse "a.b", TomlDoc.InlineTable)
        val dFormMl = TomlDoc.setTableForm (TomlDoc.parse subTblSrc, TomlPath.parse "a.b", TomlDoc.MultilineInlineTable)
        val dFormDot = TomlDoc.setTableForm (TomlDoc.parse subTblSrc, TomlPath.parse "a.b", TomlDoc.DottedKeys)

        (* 8. Root headerComment + setArrayLayout preserves indent & comments *)
        val dRootHdr = TomlDoc.setHeaderComment (TomlDoc.parse "a = 1\n", TomlPath.root, SOME "top banner")
        val dArrLay = TomlDoc.setArrayLayout (TomlDoc.parse "[s]\n  items = [1, 2]\n", TomlPath.parse "s.items", TomlDoc.MultiLine)

        (* 9. Large 250-key TomlPatch.diff & merge patch (O(n log n)) + strict key array idx *)
        val bigA = Toml.Table (List.tabulate (250, fn i => ("k" ^ Int.toString i, Toml.Int (IntInf.fromInt i))))
        val bigB = Toml.Table (List.tabulate (250, fn i => ("k" ^ Int.toString i, Toml.Int (IntInf.fromInt (if i = 125 then 999 else i)))) @ [("extra", Toml.Bool true)])
        val bigDiff = TomlPatch.diff (bigA, bigB)
        val bigMerged = TomlPatch.applyMergePatch (TomlPatch.diffMergePatch (bigA, bigB), bigA)
      in
        check ("tight maxInputBytes parses cleanly", someEq (TomlDoc.get (dTight, TomlPath.parse "a"), Toml.String "hello"));
        check ("dotted table extended legally",
          someEq (TomlDoc.get (dDot, TomlPath.parse "a.b.x"), Toml.Int (IntInf.fromInt 1))
          andalso someEq (TomlDoc.get (dDot, TomlPath.parse "a.b.y"), Toml.Int (IntInf.fromInt 2)));
        check ("replace [a] section with Table",
          someEq (TomlDoc.get (dRepTbl, TomlPath.parse "a.y"), Toml.Int (IntInf.fromInt 2))
          andalso not (TomlDoc.exists (dRepTbl, TomlPath.parse "a.x")));
        check ("replace [a.b] section with scalar",
          someEq (TomlDoc.get (dRepSc, TomlPath.parse "a.b"), Toml.Int (IntInf.fromInt 5)));
        check ("AoT Table insert & negative index",
          someEq (TomlDoc.get (dAotNeg, TomlPath.parse "bin[0].env.K"), Toml.String "V")
          andalso someEq (TomlDoc.get (dAotNeg, TomlPath.parse "bin[1].name"), Toml.String "last")
          andalso not (TomlDoc.exists (dAotDelNeg, TomlPath.parse "bin[1]")));
        check ("inline table dotted replace & delete",
          someEq (TomlDoc.get (dInlRep, TomlPath.parse "t.a"), Toml.Int (IntInf.fromInt 99))
          andalso not (TomlDoc.exists (dInlDel, TomlPath.parse "t.a")));
        check ("multiline array comment-before-comma & standalone comments preserved",
          someEq (TomlDoc.get (dCmtArr, TomlPath.parse "xs[2]"), Toml.Int (IntInf.fromInt 3))
          andalso String.isSubstring "# core" cmtArrOut
          andalso String.isSubstring "# extra" cmtArrOut);
        check ("multiline inline table comment-before-comma & standalone comments preserved",
          someEq (TomlDoc.get (dCmtTbl, TomlPath.parse "t.b"), Toml.Int (IntInf.fromInt 20))
          andalso String.isSubstring "# first" cmtTblOut);
        check ("ensureTable InlineTable writes {}",
          String.isSubstring "sub = {}" (TomlDoc.toString dEnsInl)
          andalso TomlDoc.exists (dEnsInl, TomlPath.parse "a.sub"));
        check ("ensureTable MultilineInlineTable rejected on V1_0",
          raisesCat TomlPos.VersionError (fn () =>
            TomlDoc.ensureTable (TomlDoc.parseWith TomlConfig.v1_0 "x = 1\n", TomlPath.parse "sub", TomlDoc.MultilineInlineTable)));
        check ("setTableForm on subtable [a.b] stays valid TOML",
          someEq (TomlDoc.get (dFormInl, TomlPath.parse "a.b.y"), Toml.Int (IntInf.fromInt 2))
          andalso someEq (TomlDoc.get (dFormMl, TomlPath.parse "a.b.y"), Toml.Int (IntInf.fromInt 2))
          andalso someEq (TomlDoc.get (dFormDot, TomlPath.parse "a.b.y"), Toml.Int (IntInf.fromInt 2)));
        check ("setTableForm DottedKeys rejects empty table",
          raisesCat TomlPos.Patch (fn () =>
            TomlDoc.setTableForm (TomlDoc.parse "[empty]\n", TomlPath.parse "empty", TomlDoc.DottedKeys)));
        check ("root setHeaderComment works", TomlDoc.headerComment (dRootHdr, TomlPath.root) = SOME "top banner");
        check ("setArrayLayout preserves indentation", String.isSubstring "  items = [\n    1,\n    2,\n  ]" (TomlDoc.toString dArrLay));
        check ("comment validation rejects newline in inline & bare CR in header",
          raisesCat TomlPos.ControlChar (fn () => TomlDoc.setInlineComment (TomlDoc.parse "a = 1\n", TomlPath.parse "a", SOME "x\ny"))
          andalso raisesCat TomlPos.ControlChar (fn () => TomlDoc.setHeaderComment (TomlDoc.parse "a = 1\n", TomlPath.parse "a", SOME "x\ry")));
        check ("duplicate key rejected by insertAfter & renameKey",
          raisesCat TomlPos.DuplicateKey (fn () => TomlDoc.insertAfter (TomlDoc.parse "a = 1\nb = 2\n", TomlPath.root, "a", "b", Toml.Int (IntInf.fromInt 3)))
          andalso raisesCat TomlPos.DuplicateKey (fn () => TomlDoc.renameKey (TomlDoc.parse "a = 1\nb = 2\n", TomlPath.root, "a", "b")));
        check ("appendTable rejects existing static array",
          raisesCat TomlPos.TableRedefinition (fn () => TomlDoc.appendTable (TomlDoc.parse "bin = []\n", TomlPath.parse "bin", [("name", Toml.String "x")])));
        check ("TomlPatch O(n log n) diff & merge on 250 keys",
          List.length bigDiff = 2
          andalso Toml.equal (TomlPatch.apply (bigDiff, bigA), bigB)
          andalso Toml.equal (bigMerged, bigB));
        check ("TomlPatch rejects lax Key array index '0abc'",
          raisesCat TomlPos.Patch (fn () =>
            TomlPatch.apply ([TomlPatch.Replace {path = TomlPath.fromSegments [TomlPath.Key "arr", TomlPath.Key "0abc"], value = Toml.Int (IntInf.fromInt 9)}],
              Toml.Table [("arr", Toml.Array [Toml.Int (IntInf.fromInt 1)])])))
      end)
  ]

  val suite = Test.describe "toml/update" tests
end

structure TomlUpdateMain = Main (struct val name = "toml/update" val tests = TomlUpdateTest.suite end)
val () = TomlUpdateMain.main ()
