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
          | _ => false)
      end)
  ]
end

structure YamlCombinatorsMain = Main (struct val name = "yaml/combinators" val tests = YamlCombinatorsTest.tests end)
val () = YamlCombinatorsMain.main ()
