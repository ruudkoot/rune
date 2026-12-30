(* libraries: test/unit json yaml toml markdown markdown/frontmatter *)
(* Comprehensive unit & security regression tests for `lib/markdown/frontmatter`. *)
structure MdFrontmatterTest =
struct
  val check = Expect.that

  fun raisesFrontmatter (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle MdPos.MdError e => #category e = MdPos.Frontmatter

  val tests = [
    Test.it "empty, BOM, and CRLF frontmatter extraction" (fn () =>
      let
        val emptyYaml = MdDoc.parse "---\n---\n\n# Body\n"
        val bomYaml = MdDoc.parse "\239\187\191---\r\ntitle: BomCrlf\r\n---\r\n\r\n# Body\r\n"
        val bomToml = MdDoc.parse "\239\187\191+++\r\ntitle = \"TomlCrlf\"\r\n+++\r\n\r\n# Body\r\n"
        val emptyJson = MdDoc.parse "{\n}\n\n# Body\n"
        val noFm = MdDoc.parse "# Just Heading\n"
      in
        check ("empty YAML frontmatter yields empty Map",
          case MdFrontmatter.yamlFrontmatter emptyYaml of
            SOME v => Yaml.equal (v, Yaml.Map [])
          | NONE => false);
        check ("BOM + CRLF YAML frontmatter parses",
          case MdFrontmatter.yamlFrontmatter bomYaml of
            SOME v =>
              (case Yaml.getField ("title", v) of
                 SOME t => Yaml.equal (t, Yaml.String "BomCrlf")
               | NONE => false)
          | NONE => false);
        check ("BOM + CRLF TOML frontmatter parses",
          case MdFrontmatter.tomlFrontmatter bomToml of
            SOME v =>
              (case Toml.getField ("title", v) of
                 SOME t => Toml.equal (t, Toml.String "TomlCrlf")
               | NONE => false)
          | NONE => false);
        check ("empty JSON object frontmatter parses",
          MdFrontmatter.jsonFrontmatter emptyJson = SOME (Json.Object []));
        check ("no frontmatter yields NONE for all three",
          not (Option.isSome (MdFrontmatter.yamlFrontmatter noFm))
          andalso not (Option.isSome (MdFrontmatter.tomlFrontmatter noFm))
          andalso not (Option.isSome (MdFrontmatter.jsonFrontmatter noFm)))
      end),

    Test.it "updateYamlFrontmatter preserves byte stats and handles empty YAML frontmatter" (fn () =>
      let
        val src = "---\n# Keep header\ntitle: Original\ndraft: true\n---\n\n# Body\n"
        val d0 = MdDoc.parse src
        val dId = MdFrontmatter.updateYamlFrontmatter (d0, fn yd => yd)
        val stId = MdDoc.diffStats dId
        val dEdit = MdFrontmatter.updateYamlFrontmatter (d0, fn yd =>
          YamlDoc.set (yd, YamlPath.parseDot ".draft", Yaml.Bool false))
        val stEdit = MdDoc.diffStats dEdit
        val emptyDoc = MdDoc.parse "---\n---\n\n# Body\n"
        val dPop = MdFrontmatter.updateYamlFrontmatter (emptyDoc, fn yd =>
          YamlDoc.set (yd, YamlPath.parseDot ".title", Yaml.String "Filled"))
      in
        check ("identity YAML update preserves 100% of bytes",
          MdDoc.toString dId = src andalso #preservedBytes stId = #totalBytes stId);
        check ("single-field YAML edit preserves untouched frontmatter bytes (> body + fences)",
          #preservedBytes stEdit > String.size "---\n---\n\n# Body\n"
          andalso #preservedBytes stEdit < #totalBytes stEdit);
        check ("editing empty YAML frontmatter succeeds and round-trips",
          case MdFrontmatter.yamlFrontmatter (MdDoc.parse (MdDoc.toString dPop)) of
            SOME v =>
              (case Yaml.getField ("title", v) of
                 SOME t => Yaml.equal (t, Yaml.String "Filled")
               | NONE => false)
          | NONE => false)
      end),

    Test.it "TOML and YAML delimiter breakout prevention in constructors and updaters" (fn () =>
      let
        val hostileToml = Toml.Table [
          ("title", Toml.String "safe"),
          ("bio", Toml.String "before\n+++\n# Injected Heading\n")
        ]
        val tomlFm = MdFrontmatter.makeTomlFrontmatter hostileToml
        val tomlMd = MdDoc.toString (MdDoc.setFrontmatter (MdDoc.parse "# Real Body\n", tomlFm))
        val reparsedToml = MdDoc.parse tomlMd

        val hostileYaml = Yaml.Map [
          (Yaml.String "title", Yaml.String "---"),
          (Yaml.String "body", Yaml.String "line1\n---\nline2\n...\nline3")
        ]
        val yamlFm = MdFrontmatter.makeYamlFrontmatter hostileYaml
        val yamlMd = MdDoc.toString (MdDoc.setFrontmatter (MdDoc.parse "# Real Body\n", yamlFm))
        val reparsedYaml = MdDoc.parse yamlMd

        val baseTomlDoc = MdDoc.parse "+++\ntitle = \"ok\"\n+++\n\n# Body\n"
        val baseYamlDoc = MdDoc.parse "---\ntitle: ok\n---\n\n# Body\n"
      in
        check ("makeTomlFrontmatter escapes embedded +++ so body is not injected",
          (case MdFrontmatter.tomlFrontmatter reparsedToml of
             SOME v =>
               (case Toml.getField ("bio", v) of
                  SOME b => Toml.equal (b, Toml.String "before\n+++\n# Injected Heading\n")
                | NONE => false)
           | NONE => false)
          andalso not (String.isSubstring "\n+++\n# Injected" tomlMd));
        check ("makeYamlFrontmatter safely round-trips --- and ... strings",
          case MdFrontmatter.yamlFrontmatter reparsedYaml of
            SOME v =>
              (case (Yaml.getField ("title", v), Yaml.getField ("body", v)) of
                 (SOME t, SOME b) =>
                   Yaml.equal (t, Yaml.String "---")
                   andalso Yaml.equal (b, Yaml.String "line1\n---\nline2\n...\nline3")
               | _ => false)
          | NONE => false);
        check ("makeTomlFrontmatter wraps non-Table error as MdPos.Frontmatter",
          raisesFrontmatter (fn () => MdFrontmatter.makeTomlFrontmatter (Toml.Int (IntInf.fromInt 1))));
        check ("updateTomlFrontmatter rejects injected +++ delimiter line",
          raisesFrontmatter (fn () =>
            MdFrontmatter.updateTomlFrontmatter (baseTomlDoc, fn _ =>
              TomlDoc.parse "bio = \"\"\"\na\n+++\nb\n\"\"\"\n")));
        check ("updateYamlFrontmatter rejects injected --- delimiter line",
          raisesFrontmatter (fn () =>
            MdFrontmatter.updateYamlFrontmatter (baseYamlDoc, fn _ =>
              YamlDoc.fromValue {
                indent = 2, width = 80, canonical = false,
                explicitStart = true, explicitEnd = false,
                flowLevel = NONE, safeForYaml11 = true,
                sortKeys = false, lineEnding = "\n", encoding = #encoding YamlConfig.defaultEmit
              } (Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1))]))))
      end),

    Test.it "makeJsonFrontmatter and updateJsonFrontmatter enforce round-trippable JSON objects" (fn () =>
      let
        val emptyFm = MdFrontmatter.makeJsonFrontmatter (Json.Object [])
        val emptyMd = MdDoc.toString (MdDoc.setFrontmatter (MdDoc.parse "# Body\n", emptyFm))
        val nonEmptyFm = MdFrontmatter.makeJsonFrontmatter (Json.Object [("title", Json.String "Hi")])
        val nonEmptyMd = MdDoc.toString (MdDoc.setFrontmatter (MdDoc.parse "# Body\n", nonEmptyFm))

        val singleKeyDoc = MdDoc.parse "{\n  \"a\": 1\n}\n\n# Body\n"
        val emptiedDoc = MdFrontmatter.updateJsonFrontmatter (singleKeyDoc, fn jd =>
          JsonDoc.delete (jd, JsonPointer.parse "/a"))
        val compactDoc = MdFrontmatter.updateJsonFrontmatter (singleKeyDoc, fn _ =>
          JsonDoc.fromValue JsonConfig.compactEmit (Json.Object [("k", Json.Bool true)]))
      in
        check ("empty Json.Object frontmatter round-trips through MdDoc.parse",
          MdFrontmatter.jsonFrontmatter (MdDoc.parse emptyMd) = SOME (Json.Object []));
        check ("non-empty Json.Object frontmatter round-trips through MdDoc.parse",
          MdFrontmatter.jsonFrontmatter (MdDoc.parse nonEmptyMd)
          = SOME (Json.Object [("title", Json.String "Hi")]));
        check ("makeJsonFrontmatter rejects non-Object JSON",
          raisesFrontmatter (fn () => MdFrontmatter.makeJsonFrontmatter (Json.Array [Json.int 1]))
          andalso raisesFrontmatter (fn () => MdFrontmatter.makeJsonFrontmatter Json.Null));
        check ("makeJsonFrontmatter wraps invalid Json.Number as MdPos.Frontmatter",
          raisesFrontmatter (fn () =>
            MdFrontmatter.makeJsonFrontmatter (Json.Object [("n", Json.Number "NaN")])));
        check ("deleting last key in updateJsonFrontmatter keeps valid multi-line {} frontmatter",
          MdFrontmatter.jsonFrontmatter (MdDoc.parse (MdDoc.toString emptiedDoc)) = SOME (Json.Object []));
        check ("compact root replacement in updateJsonFrontmatter normalizes for round-trip",
          MdFrontmatter.jsonFrontmatter (MdDoc.parse (MdDoc.toString compactDoc))
          = SOME (Json.Object [("k", Json.Bool true)]));
        check ("updateJsonFrontmatter rejects replacing root with non-Object",
          raisesFrontmatter (fn () =>
            MdFrontmatter.updateJsonFrontmatter (singleKeyDoc, fn _ =>
              JsonDoc.fromValue JsonConfig.compactEmit (Json.Array []))))
      end),

    Test.it "toJson exports table alignments, link_defs, and JSON frontmatter raw + data" (fn () =>
      let
        val src =
          "{\n  \"author\": \"Rune\"\n}\n\n"
          ^ "| L | C | R |\n"
          ^ "| :--- | :---: | ---: |\n"
          ^ "| a | b | c |\n\n"
          ^ "[ref]: https://example.com \"Ex\"\n"
        val j = MdFrontmatter.toJson (Md.parseWith MdConfig.full src)
        val hasAlign =
          case Json.member ("blocks", j) of
            SOME (Json.Array (tbl :: _)) =>
              Json.member ("align", tbl) = SOME (Json.Array [
                Json.String "left", Json.String "center", Json.String "right"
              ])
          | _ => false
        val hasLinkDefs =
          case Json.member ("link_defs", j) of
            SOME (Json.Array [ld]) =>
              Json.member ("destination", ld) = SOME (Json.String "https://example.com")
          | _ => false
        val hasJsonFm =
          case Json.member ("frontmatter", j) of
            SOME fm =>
              Json.member ("format", fm) = SOME (Json.String "json")
              andalso Option.isSome (Json.member ("raw", fm))
              andalso (case Json.member ("data", fm) of
                         SOME d => Json.member ("author", d) = SOME (Json.String "Rune")
                       | NONE => false)
          | NONE => false
      in
        check ("table alignments exported", hasAlign);
        check ("link_defs exported", hasLinkDefs);
        check ("JSON frontmatter includes format, raw, and parsed data", hasJsonFm)
      end)
  ]

  val suite = Test.describe "markdown/frontmatter" tests
end

structure MdFrontmatterMain = Main (struct val name = "markdown/frontmatter" val tests = MdFrontmatterTest.suite end)
val () = MdFrontmatterMain.main ()
