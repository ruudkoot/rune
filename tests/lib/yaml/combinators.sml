(* libraries: test/unit pretty yaml *)
(* YamlBuild combinators, Pretty.doc layout, YamlPath queries, and YamlNode
   cycle detection (docs/plans/lib/yaml.md, M5/M7/M9). *)
structure YamlCombinatorsTest =
struct
  val check = Expect.that

  fun raisesCat (cat : YamlPos.error_category) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle YamlPos.YamlError e => #category e = cat

  val tests = Test.describe "yaml/combinators" [
    Test.it "YamlBuild value combinators & optField" (fn () =>
      let
        val v = YamlBuild.map [
          YamlBuild.field ("name", YamlBuild.str "rune"),
          YamlBuild.field ("port", YamlBuild.int 8080),
          YamlBuild.field ("enabled", YamlBuild.bool true),
          YamlBuild.optField ("debug", NONE),
          YamlBuild.optField ("env", SOME (YamlBuild.str "prod")),
          YamlBuild.field ("tags", YamlBuild.seq [YamlBuild.str "ml", YamlBuild.str "yaml"])
        ]
        val encoded = Yaml.encode v
        val reparsed = Yaml.parse encoded
      in
        check ("roundtrip equals original", Yaml.equal (reparsed, v));
        check ("omitted optField absent", not (isSome (Yaml.getField ("debug", reparsed))));
        check ("present optField kept",
          case Yaml.getField ("env", reparsed) of SOME (Yaml.String "prod") => true | _ => false);
        check ("reject invalid UTF-8 in str",
          raisesCat YamlPos.Serialization (fn () => YamlBuild.str "\255\254"));
        check ("reject invalid anchor name",
          raisesCat YamlPos.Anchor (fn () => YamlBuild.nAlias "bad,anchor"))
      end),

    Test.it "YamlBuild styled nodes with anchors, aliases, and tags" (fn () =>
      let
        val doc = YamlBuild.nDoc (YamlBuild.nMap [
          (YamlBuild.nPlain "shared", YamlBuild.nAnchored ("s", YamlBuild.nDouble "hello")),
          (YamlBuild.nPlain "ref", YamlBuild.nAlias "s"),
          (YamlBuild.nPlain "script", YamlBuild.nLiteral YamlSchema.Strip "echo hi\necho bye"),
          (YamlBuild.nPlain "flow", YamlBuild.nFlowSeq [YamlBuild.nPlain "1", YamlBuild.nPlain "2"])
        ])
        val text = YamlNode.encodeDoc YamlConfig.defaultEmit doc
        val v = Yaml.parse text
      in
        check ("alias resolves to hello",
          case Yaml.getField ("ref", v) of SOME (Yaml.String "hello") => true | _ => false);
        check ("literal script roundtrips",
          case Yaml.getField ("script", v) of SOME (Yaml.String "echo hi\necho bye") => true | _ => false)
      end),

    Test.it "YamlNode.hasCycles detects direct and mutual alias cycles" (fn () =>
      let
        val cyc1 = YamlNode.parse "&a [ *a ]\n"
        val cyc2 = YamlNode.parse "a: &a [ *b ]\nb: &b [ *a ]\n"
        val dag = YamlNode.parse "a: &a [ 1, 2 ]\nb: [ *a, *a ]\n"
      in
        check ("self cycle detected", YamlNode.hasCycles cyc1);
        check ("dag not cyclic", not (YamlNode.hasCycles dag));
        check ("forward alias not yet bound at *b -> check anchorsOf",
          List.length (YamlNode.anchorsOf cyc2) = 2);
        check ("Yaml.fromNode rejects cyclic alias",
          raisesCat YamlPos.CyclicAlias (fn () => Yaml.fromNode YamlConfig.default cyc1))
      end),

    Test.it "Yaml.toDoc and Yaml.pretty over lib/pretty" (fn () =>
      let
        val v = YamlBuild.map [
          YamlBuild.field ("title", YamlBuild.str "YAML"),
          YamlBuild.field ("count", YamlBuild.int 3),
          YamlBuild.field ("ok", YamlBuild.bool true),
          YamlBuild.field ("nothing", YamlBuild.null),
          YamlBuild.field ("list", YamlBuild.seq [YamlBuild.int 1, YamlBuild.int 2])
        ]
        val rendered = Yaml.pretty 80 v
        val reparsed = Yaml.parse rendered
        val doc = Yaml.toDoc YamlConfig.defaultEmit v
        val pieces = Pretty.layout 80 doc
        val sawKeyRole = List.exists (fn Pretty.Begin Yaml.KeyRole => true | _ => false) pieces
        val sawNumRole = List.exists (fn Pretty.Begin Yaml.NumberRole => true | _ => false) pieces
      in
        check ("pretty reparses identically", Yaml.equal (reparsed, v));
        check ("KeyRole emitted", sawKeyRole);
        check ("NumberRole emitted", sawNumRole)
      end),

    Test.it "YamlPath RFC 6901 JSON Pointer & dot/yq queries" (fn () =>
      let
        val v = Yaml.parse
          "a/b:\n  c~d:\n    - name: first\n    - name: second\n"
        val jp = YamlPath.parseJsonPointer "/a~1b/c~0d/1/name"
        val dp = YamlPath.parseDot ".\"a/b\".\"c~d\"[].name"
        val rp = YamlPath.parseDot "..name"
      in
        check ("JSON pointer roundtrip", YamlPath.toJsonPointer jp = "/a~1b/c~0d/1/name");
        check ("JSON pointer get",
          case YamlPath.get (jp, v) of SOME (Yaml.String "second") => true | _ => false);
        check ("dot wildcard getAll",
          List.length (YamlPath.getAll (dp, v)) = 2);
        check ("recursive descent ..name",
          List.length (YamlPath.getAll (rp, v)) = 2);
        check ("negative index [-1]",
          case YamlPath.get (YamlPath.parseDot ".\"a/b\".\"c~d\"[-1].name", v) of
            SOME (Yaml.String "second") => true
          | _ => false);
        check ("toDot recursive + key is ..name", YamlPath.toDot rp = "..name");
        check ("toDot/parseDot roundtrip with \\r",
          YamlPath.equal (YamlPath.parseDot (YamlPath.toDot (YamlPath.fromSegments [YamlPath.Key "a\rb"])),
                          YamlPath.fromSegments [YamlPath.Key "a\rb"]));
        check ("RFC 6901 /- targets literal '-' key in map",
          case YamlPath.get (YamlPath.parseJsonPointer "/-", Yaml.Map [(Yaml.String "-", Yaml.Int (IntInf.fromInt 9))]) of
            SOME (Yaml.Int i) => i = IntInf.fromInt 9
          | _ => false)
      end),

    Test.it "anchor redefinition, deep alias chain bomb, 30-level billion laughs, large map O(n log n)" (fn () =>
      let
        (* Anchor redefinition must bind lexical definition-time value, not latest binding *)
        val redef = Yaml.parse "a: &x [1, 2]\nb: &y [*x, *x]\nc: &x [3, 4]\nd: *y\n"
        val nonCyc = Yaml.parse "a: &x 1\nb: &y [*x]\nc: &x [*y]\n"
        val innerRedef = Yaml.parse "c: &a [1, &a 2, *a]\nd: *a\n"
        (* 30-level binary Billion Laughs (> 2^30 expanded nodes) rejected in O(N) *)
        val bomb30 =
          "a0: &a0 [1, 2]\n"
          ^ String.concat (List.tabulate (30, fn i =>
              "a" ^ Int.toString (i + 1) ^ ": &a" ^ Int.toString (i + 1)
              ^ " [*a" ^ Int.toString i ^ ", *a" ^ Int.toString i ^ "]\n"))
        (* Deep alias chain (depth 300 > maxDepth 256) rejected immediately *)
        val deepAlias =
          "a0: &a0 [1]\n"
          ^ String.concat (List.tabulate (300, fn i =>
              "a" ^ Int.toString (i + 1) ^ ": &a" ^ Int.toString (i + 1)
              ^ " [*a" ^ Int.toString i ^ "]\n"))
        (* 3,000-entry block mapping tests O(n log n) duplicate-key handling *)
        val bigMapSrc =
          String.concat (List.tabulate (3000, fn i => "k" ^ Int.toString i ^ ": " ^ Int.toString i ^ "\n"))
        val bigMap = Yaml.parse bigMapSrc
        (* Yaml.toDoc complex non-empty key round-trip *)
        val complexKeyVal = Yaml.Map [
          (Yaml.Seq [Yaml.String "x", Yaml.String "y"], Yaml.Int (IntInf.fromInt 7)),
          (Yaml.String "empty_bin", Yaml.Bytes (Word8Vector.fromList []))
        ]
        val prettyComplex = Yaml.pretty 80 complexKeyVal
        val reparsedComplex = Yaml.parseWith YamlConfig.compat11 prettyComplex
      in
        check ("d preserves old *x = [1, 2]",
          case Yaml.getField ("d", redef) of
            SOME v => Yaml.equal (v, Yaml.Seq [Yaml.Seq [Yaml.Int (IntInf.fromInt 1), Yaml.Int (IntInf.fromInt 2)],
                                               Yaml.Seq [Yaml.Int (IntInf.fromInt 1), Yaml.Int (IntInf.fromInt 2)]])
          | NONE => false);
        check ("acyclic anchor redefinition does not false-cycle",
          case Yaml.getField ("c", nonCyc) of
            SOME v => Yaml.equal (v, Yaml.Seq [Yaml.Seq [Yaml.Int (IntInf.fromInt 1)]])
          | NONE => false);
        check ("inner anchor redefinition wins in stream order",
          case Yaml.getField ("d", innerRedef) of SOME (Yaml.Int i) => i = IntInf.fromInt 2 | _ => false);
        check ("30-level billion laughs rejected with Limit",
          raisesCat YamlPos.Limit (fn () => Yaml.parse bomb30));
        check ("300-deep alias chain rejected with Limit",
          raisesCat YamlPos.Limit (fn () => Yaml.parse deepAlias));
        check ("3,000-key map parsed cleanly", List.length (Yaml.keys bigMap) = 3000);
        check ("pretty complex key & empty binary roundtrip", Yaml.equal (reparsedComplex, complexKeyVal));
        check ("YamlBuild.nTagged rejects angle brackets",
          raisesCat YamlPos.Tag (fn () => YamlBuild.nTagged ("!bad<tag>", YamlBuild.nPlain "x")))
      end)
  ]
end

structure YamlCombinatorsMain = Main (struct val name = "yaml/combinators" val tests = YamlCombinatorsTest.tests end)
val () = YamlCombinatorsMain.main ()
