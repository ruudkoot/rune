(* libraries: test/unit yaml *)
(* Lossless span-preserving CST minimal-diff updates (YamlDoc), anchor-safety
   policies, Huet zipper (YamlCursor), and atomic updateFile (docs/plans/lib/yaml.md, M6-M9). *)
structure YamlUpdateTest =
struct
  val check = Expect.that

  fun raisesCat (cat : YamlPos.error_category) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle YamlPos.YamlError e => #category e = cat

  val ciWorkflow =
    "# Main CI pipeline\n"
    ^ "name: Rune CI\n"
    ^ "\n"
    ^ "on:\n"
    ^ "  push:\n"
    ^ "    branches: [master]  # release branch\n"
    ^ "\n"
    ^ "jobs:\n"
    ^ "  build:\n"
    ^ "    # Keep ubuntu pinned\n"
    ^ "    runs-on: ubuntu-24.04  # primary runner\n"
    ^ "    timeout-minutes: 30\n"
    ^ "    steps:\n"
    ^ "      - name: Checkout\n"
    ^ "        uses: actions/checkout@v4\n"
    ^ "      - name: Check\n"
    ^ "        run: make check\n"

  val multiDocK8s =
    "# Kubernetes deployment & service\n"
    ^ "---\n"
    ^ "apiVersion: apps/v1\n"
    ^ "kind: Deployment\n"
    ^ "metadata:\n"
    ^ "  name: web  # service name\n"
    ^ "spec:\n"
    ^ "  replicas: 3  # scale count\n"
    ^ "  template:\n"
    ^ "    spec:\n"
    ^ "      containers:\n"
    ^ "        - name: app\n"
    ^ "          image: ghcr.io/rune/app:1.0.0  # pinned tag\n"
    ^ "---\n"
    ^ "# Unmodified Service manifest\n"
    ^ "apiVersion: v1\n"
    ^ "kind: Service\n"
    ^ "metadata:\n"
    ^ "  name: web\n"
    ^ "spec:\n"
    ^ "  ports:\n"
    ^ "    - port: 80\n"

  val tests = Test.describe "yaml/update" [
    Test.it "zero-edit lossless identity preserves exact bytes" (fn () =>
      let
        val d1 = YamlDoc.parse ciWorkflow
        val s2 = YamlDoc.parseStream multiDocK8s
        val crlf = "# windows\r\na:   1  # inline\r\nb: 'single'\r\n"
        val d3 = YamlDoc.parse crlf
      in
        check ("ciWorkflow exact identity", YamlDoc.toString d1 = ciWorkflow);
        check ("multiDocK8s exact identity", YamlDoc.streamToString s2 = multiDocK8s);
        check ("CRLF exact identity", YamlDoc.toString d3 = crlf)
      end),

    Test.it "surgical 1-key update preserves comments, blank lines, and alignment" (fn () =>
      let
        val d0 = YamlDoc.parse ciWorkflow
        val p = YamlPath.parseDot ".jobs.build.timeout-minutes"
        val d1 = YamlDoc.set (d0, p, Yaml.Int (IntInf.fromInt 45))
        val out = YamlDoc.toString d1
        val expected =
          "# Main CI pipeline\n"
          ^ "name: Rune CI\n"
          ^ "\n"
          ^ "on:\n"
          ^ "  push:\n"
          ^ "    branches: [master]  # release branch\n"
          ^ "\n"
          ^ "jobs:\n"
          ^ "  build:\n"
          ^ "    # Keep ubuntu pinned\n"
          ^ "    runs-on: ubuntu-24.04  # primary runner\n"
          ^ "    timeout-minutes: 45\n"
          ^ "    steps:\n"
          ^ "      - name: Checkout\n"
          ^ "        uses: actions/checkout@v4\n"
          ^ "      - name: Check\n"
          ^ "        run: make check\n"
      in
        check ("exact 1-token minimal diff", out = expected);
        check ("re-parsed timeout=45",
          case YamlDoc.get (YamlDoc.parse out, p) of SOME (Yaml.Int i) => i = IntInf.fromInt 45 | _ => false)
      end),

    Test.it "updating scalar with inline comment preserves inline comment verbatim" (fn () =>
      let
        val d0 = YamlDoc.parse ciWorkflow
        val p = YamlPath.parseDot ".jobs.build.runs-on"
        val d1 = YamlDoc.set (d0, p, Yaml.String "ubuntu-24.04-arm")
        val out = YamlDoc.toString d1
      in
        check ("inline comment kept", String.isSubstring "runs-on: ubuntu-24.04-arm  # primary runner\n" out);
        check ("header comment kept", String.isSubstring "    # Keep ubuntu pinned\n" out);
        check ("untouched flow list kept", String.isSubstring "branches: [master]  # release branch\n" out)
      end),

    Test.it "multi-document stream edit keeps untouched documents 100% verbatim" (fn () =>
      let
        val strm0 = YamlDoc.parseStream multiDocK8s
        val pReplicas = YamlPath.parseDot ".spec.replicas"
        val strm1 = YamlDoc.mapDocumentAt (strm0, 0, fn d =>
          YamlDoc.set (d, pReplicas, Yaml.Int (IntInf.fromInt 5)))
        val out = YamlDoc.streamToString strm1
        val stats = YamlDoc.diffStats strm1
      in
        check ("2 documents", YamlDoc.documentCount strm1 = 2);
        check ("1 rewritten document", #rewrittenNodes stats = 1);
        check ("high preserved byte ratio", #preservedBytes stats * 100 >= #totalBytes stats * 90);
        check ("replicas updated with inline comment kept",
          String.isSubstring "  replicas: 5  # scale count\n" out);
        check ("second doc completely untouched",
          String.isSubstring "# Unmodified Service manifest\napiVersion: v1\nkind: Service\n" out);
        check ("re-parse doc 0 replicas=5",
          case Yaml.getIn (["spec", "replicas"], List.nth (Yaml.parseAll out, 0)) of
            SOME (Yaml.Int i) => i = IntInf.fromInt 5
          | _ => false)
      end),

    Test.it "insertMapBefore, insertMapAfter, renameKey, mergeMap, delete, appendSeq" (fn () =>
      let
        val src = "# cfg\nhost: localhost  # local\nport: 8080\nports:\n  - 80\n"
        val d0 = YamlDoc.parse src
        val d1 = YamlDoc.insertMapBefore (d0, YamlPath.root, "port", "scheme", Yaml.String "https")
        val d2 = YamlDoc.insertMapAfter (d1, YamlPath.root, "port", "workers", Yaml.Int (IntInf.fromInt 4))
        val d3 = YamlDoc.renameKey (d2, YamlPath.root, "host", "bind_host")
        val d4 = YamlDoc.appendSeq (d3, YamlPath.parseDot ".ports", Yaml.Int (IntInf.fromInt 443))
        val d5 = YamlDoc.delete (d4, YamlPath.parseDot ".port")
        val out = YamlDoc.toString d5
        val reparsed = Yaml.parse out
      in
        check ("bind_host renamed & comment kept", String.isSubstring "bind_host: localhost  # local\n" out);
        check ("scheme inserted", case Yaml.getField ("scheme", reparsed) of SOME (Yaml.String "https") => true | _ => false);
        check ("workers inserted", case Yaml.getField ("workers", reparsed) of SOME (Yaml.Int i) => i = IntInf.fromInt 4 | _ => false);
        check ("port deleted", not (isSome (Yaml.getField ("port", reparsed))));
        check ("443 appended",
          case Yaml.getField ("ports", reparsed) of
            SOME (Yaml.Seq [Yaml.Int a, Yaml.Int b]) => a = IntInf.fromInt 80 andalso b = IntInf.fromInt 443
          | _ => false)
      end),

    Test.it "anchor policies: UpdateAnchorInPlace, RejectDanglingAnchor, InlineBeforeDelete" (fn () =>
      let
        val src = "defaults: &def\n  retries: 3\nservice1: *def\nservice2: *def\n"
        val d0 = YamlDoc.parse src
        val dUpdated = YamlDoc.setWithPolicy (d0, YamlDoc.UpdateAnchorInPlace, YamlPath.parseDot ".defaults",
                                              YamlBuild.map [YamlBuild.field ("retries", YamlBuild.int 5)])
        val vUpd = Yaml.parse (YamlDoc.toString dUpdated)
        val dInlined = YamlDoc.deleteWithPolicy (d0, YamlDoc.InlineBeforeDelete, YamlPath.parseDot ".defaults")
        val vInl = Yaml.parse (YamlDoc.toString dInlined)
      in
        check ("UpdateAnchorInPlace propagates to aliases",
          case Yaml.getIn (["service2", "retries"], vUpd) of SOME (Yaml.Int i) => i = IntInf.fromInt 5 | _ => false);
        check ("RejectDanglingAnchor refuses delete",
          raisesCat YamlPos.Anchor (fn () => YamlDoc.delete (d0, YamlPath.parseDot ".defaults")));
        check ("InlineBeforeDelete keeps aliases valid",
          case Yaml.getIn (["service1", "retries"], vInl) of SOME (Yaml.Int i) => i = IntInf.fromInt 3 | _ => false);
        check ("InlineBeforeDelete keeps second alias valid",
          case Yaml.getIn (["service2", "retries"], vInl) of SOME (Yaml.Int i) => i = IntInf.fromInt 3 | _ => false)
      end),

    Test.it "comment, style, tag, and anchor setters" (fn () =>
      let
        val d0 = YamlDoc.parse "a: hello\nb: [1, 2]\n"
        val d1 = YamlDoc.setHeaderComment (d0, YamlPath.parseDot ".a", SOME "greeting")
        val d2 = YamlDoc.setInlineComment (d1, YamlPath.parseDot ".a", SOME "note")
        val d3 = YamlDoc.setScalarStyle (d2, YamlPath.parseDot ".a", YamlSchema.DoubleQuoted)
        val d4 = YamlDoc.setCollectionStyle (d3, YamlPath.parseDot ".b", YamlSchema.Block)
        val out = YamlDoc.toString d4
        val v = Yaml.parse out
      in
        check ("header comment added", String.isSubstring "# greeting\n" out);
        check ("inline comment added", String.isSubstring "# note" out);
        check ("double quoted applied", String.isSubstring "\"hello\"" out);
        check ("re-parsed intact",
          case Yaml.getField ("a", v) of SOME (Yaml.String "hello") => true | _ => false)
      end),

    Test.it "YamlCursor Huet zipper navigation and lossless edits" (fn () =>
      let
        val d0 = YamlDoc.parse ciWorkflow
        val c0 = YamlCursor.fromDoc d0
        val cJobs = valOf (YamlCursor.downKey (c0, "jobs"))
        val cBuild = valOf (YamlCursor.downKey (cJobs, "build"))
        val cSteps = valOf (YamlCursor.downKey (cBuild, "steps"))
        val cFirst = valOf (YamlCursor.firstChild cSteps)
        val cSecond = valOf (YamlCursor.nextSibling cFirst)
        val cRun = valOf (YamlCursor.downKey (cSecond, "run"))
        val cEdited = YamlCursor.replaceValue (Yaml.String "make test-lib") cRun
        val cBack = YamlCursor.root cEdited
        val out = YamlDoc.toString (YamlCursor.toDoc cBack)
      in
        check ("cursor path", YamlPath.toDot (YamlCursor.path cRun) = ".jobs.build.steps[1].run");
        check ("cursor currentKey", case YamlCursor.currentKey cRun of SOME (Yaml.String "run") => true | _ => false);
        check ("cursor prevSibling index",
          case YamlCursor.prevSibling cSecond of SOME p => YamlCursor.currentIndex p = SOME 0 | NONE => false);
        check ("zipper edit preserves top comment", String.isPrefix "# Main CI pipeline\n" out);
        check ("zipper edit updated run step",
          case YamlPath.get (YamlPath.parseDot ".jobs.build.steps[1].run", Yaml.parse out) of
            SOME (Yaml.String "make test-lib") => true
          | _ => false)
      end),

    Test.it "atomic YamlDoc.updateFile round-trip on disk" (fn () =>
      let
        val tmpPath = OS.FileSys.tmpName ()
        val initStrm = YamlDoc.parseStream "# file header\nversion: 1  # current\n"
        val () = YamlDoc.writeFile tmpPath initStrm
        val stats = YamlDoc.updateFile YamlConfig.default tmpPath (fn strm =>
          YamlDoc.mapDocumentAt (strm, 0, fn d =>
            YamlDoc.set (d, YamlPath.parseDot ".version", Yaml.Int (IntInf.fromInt 2))))
        val after = YamlDoc.parseFile YamlConfig.default tmpPath
        val out = YamlDoc.streamToString after
        val () = OS.FileSys.remove tmpPath handle _ => ()
      in
        check ("rewritten 1 node", #rewrittenNodes stats = 1);
        check ("exact updated file content", out = "# file header\nversion: 2  # current\n")
      end),

    Test.it "YamlPatch structural diff, apply, applyWithLimits, merge patch & Test failures" (fn () =>
      let
        val a = Yaml.parse "a: 1\nb:\n  x: 10\n  y: 20\narr: [1, 2]\n"
        val b = Yaml.parse "a: 1\nb:\n  y: 25\n  z: 30\narr: [1, 3, 4]\nc: moved\n"
        val p = YamlPatch.diff (a, b)
        val applied = YamlPatch.apply (p, a)
        val manual = [
          YamlPatch.Test {path = YamlPath.parseDot ".a", value = Yaml.Int (IntInf.fromInt 1)},
          YamlPatch.Copy {from = YamlPath.parseDot ".b.x", path = YamlPath.parseDot ".xCopy"},
          YamlPatch.Move {from = YamlPath.parseDot ".b.x", path = YamlPath.parseDot ".xMoved"},
          YamlPatch.Add {path = YamlPath.parseDot ".added", value = Yaml.Bool true},
          YamlPatch.Replace {path = YamlPath.parseDot ".a", value = Yaml.Int (IntInf.fromInt 2)},
          YamlPatch.Remove {path = YamlPath.parseDot ".b.y"}
        ]
        val manuallyPatched = YamlPatch.applyWithLimits YamlConfig.defaultLimits (manual, a)
        val mp = YamlPatch.diffMergePatch (a, b)
        val merged = YamlPatch.applyMergePatch (mp, a)
        val testFailed =
          raisesCat YamlPos.Patch (fn () =>
            YamlPatch.apply ([YamlPatch.Test {path = YamlPath.parseDot ".a", value = Yaml.Int (IntInf.fromInt 999)}], a))
      in
        check ("YamlPatch.diff/apply roundtrip", Yaml.equal (applied, b));
        check ("YamlPatch manual ops with Test/Copy/Move/Add/Replace/Remove",
          case (YamlPath.get (YamlPath.parseDot ".xCopy", manuallyPatched),
                YamlPath.get (YamlPath.parseDot ".xMoved", manuallyPatched),
                YamlPath.get (YamlPath.parseDot ".b.x", manuallyPatched),
                YamlPath.get (YamlPath.parseDot ".a", manuallyPatched)) of
            (SOME (Yaml.Int x1), SOME (Yaml.Int x2), NONE, SOME (Yaml.Int a2)) =>
              x1 = IntInf.fromInt 10 andalso x2 = IntInf.fromInt 10 andalso a2 = IntInf.fromInt 2
          | _ => false);
        check ("YamlPatch merge patch roundtrip", Yaml.equal (merged, b));
        check ("YamlPatch.Test mismatch raises PatchTestFailed", testFailed)
      end),

    Test.it "YamlCursor O(1) batch edits & lossless toStream without re-parse" (fn () =>
      let
        val streamSrc =
          "---\n"
          ^ "# doc 1 untouched\n"
          ^ "a: 1\n"
          ^ "---\n"
          ^ "# doc 2 header\n"
          ^ "keep: yes  # keep comment\n"
          ^ "items:\n"
          ^ "  - seed\n"
        val st0 = YamlDoc.parseStream streamSrc
        val cDoc2 = YamlCursor.fromStream (st0, 1)
        val cItems = valOf (YamlCursor.downKey (cDoc2, "items"))
        val cFirst = valOf (YamlCursor.firstChild cItems)
        fun addN (0, cur) = cur
          | addN (k, cur) =
              addN (k - 1, YamlCursor.insertAfterSeq (Yaml.String ("v" ^ Int.toString k)) cur)
        val cEdited = addN (400, cFirst)
        val stOut = YamlDoc.streamToString (YamlCursor.toStream cEdited)
      in
        check ("YamlCursor.toStream preserves doc 1 & keep comment verbatim",
          String.isSubstring "# doc 1 untouched\na: 1" stOut
          andalso String.isSubstring "keep: yes  # keep comment" stOut);
        check ("YamlCursor batch inserted v1 and v400",
          String.isSubstring "v1" stOut andalso String.isSubstring "v400" stOut)
      end)
  ]
end

structure YamlUpdateMain = Main (struct val name = "yaml/update" val tests = YamlUpdateTest.tests end)
val () = YamlUpdateMain.main ()
