(* libraries: test/unit encoding yaml *)
(* YAML 1.2.2 specification examples, event-stream codec, and negative syntax
   cases (docs/plans/lib/yaml.md, M9). *)
structure YamlSpecTest =
struct
  val check = Expect.that

  fun raisesYaml (catOpt : YamlPos.error_category option) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle YamlPos.YamlError e =>
      (case catOpt of NONE => true | SOME c => #category e = c)

  fun eventsOf s =
    YamlStream.toTestEvents (List.map #1 (YamlStream.toList (YamlStream.fromString YamlConfig.default s)))

  (* ---- Ch. 2: Preview examples ---- *)

  val ch2Tests = [
    Test.it "ex2.1 sequence of scalars" (fn () =>
      let
        val v = Yaml.parse "- Mark McGwire\n- Sammy Sosa\n- Ken Griffey\n"
      in
        check ("seq 3", Yaml.equal (v, Yaml.Seq [Yaml.String "Mark McGwire", Yaml.String "Sammy Sosa", Yaml.String "Ken Griffey"]))
      end),

    Test.it "ex2.2 mapping scalars to scalars" (fn () =>
      let
        val v = Yaml.parse "hr:  65    # Home runs\navg: 0.278 # Batting average\nrbi: 147   # Runs Batted In\n"
      in
        check ("hr=65", case Yaml.getField ("hr", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 65 | _ => false);
        check ("rbi=147", case Yaml.getField ("rbi", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 147 | _ => false);
        check ("avg", case Yaml.getField ("avg", v) of SOME (Yaml.Float x) => Real.abs (x - 0.278) < 1e~9 | _ => false)
      end),

    Test.it "ex2.4 sequence of mappings" (fn () =>
      let
        val s = "-\n  name: Mark McGwire\n  hr:   65\n  avg:  0.278\n-\n  name: Sammy Sosa\n  hr:   63\n  avg:  0.288\n"
        val v = Yaml.parse s
      in
        check ("len 2", case Yaml.toSeq v of SOME xs => List.length xs = 2 | NONE => false);
        check ("second name",
          case Yaml.getIndex (1, v) of
            SOME m => (case Yaml.getField ("name", m) of SOME (Yaml.String "Sammy Sosa") => true | _ => false)
          | NONE => false)
      end),

    Test.it "ex2.5 sequence of sequences (flow)" (fn () =>
      let
        val s = "- [name        , hr, avg  ]\n- [Mark McGwire, 65, 0.278]\n- [Sammy Sosa  , 63, 0.288]\n"
        val v = Yaml.parse s
      in
        check ("3 rows", case Yaml.toSeq v of SOME xs => List.length xs = 3 | NONE => false);
        check ("row 1 col 1",
          case Yaml.getIndex (1, v) of
            SOME r => (case Yaml.getIndex (1, r) of SOME (Yaml.Int i) => i = IntInf.fromInt 65 | _ => false)
          | NONE => false)
      end),

    Test.it "ex2.7 two documents in a stream" (fn () =>
      let
        val s = "# Ranking of 1998 home runs\n---\n- Mark McGwire\n- Sammy Sosa\n- Ken Griffey\n\n# Team ranking\n---\n- Chicago Cubs\n- St Louis Cardinals\n"
        val docs = Yaml.parseAll s
      in
        check ("2 docs", List.length docs = 2);
        check ("doc 2 len 2", case Yaml.toSeq (List.nth (docs, 1)) of SOME xs => List.length xs = 2 | NONE => false)
      end),

    Test.it "ex2.10 anchors and aliases" (fn () =>
      let
        val s = "---\nhr:\n  - Mark McGwire\n  # Following node labeled SS\n  - &SS Sammy Sosa\nrbi:\n  - *SS # Subsequent occurrence\n  - Ken Griffey\n"
        val v = Yaml.parse s
      in
        check ("alias resolved",
          case Yaml.getField ("rbi", v) of
            SOME rbi => (case Yaml.getIndex (0, rbi) of SOME (Yaml.String "Sammy Sosa") => true | _ => false)
          | NONE => false)
      end),

    Test.it "ex2.11 mapping between sequences (complex keys)" (fn () =>
      let
        val s = "? - Detroit Tigers\n  - Chicago cubs\n:\n  - 2001-07-23\n\n? [ New York Yankees,\n    Atlanta Braves ]\n: [ 2001-07-02, 2001-08-12,\n    2001-08-14 ]\n"
        val v = Yaml.parse s
        val k1 = Yaml.Seq [Yaml.String "Detroit Tigers", Yaml.String "Chicago cubs"]
      in
        check ("complex key lookup",
          case Yaml.getKey (k1, v) of
            SOME (Yaml.Seq [Yaml.String "2001-07-23"]) => true
          | _ => false)
      end),

    Test.it "ex2.13-2.16 literal and folded block scalars" (fn () =>
      let
        val lit = Yaml.parse "| # literal\n  \\//||\\/||\n  // ||  ||__\n"
        val fld = Yaml.parse ">\n  Mark McGwire's\n  year was crippled\n  by a knee injury.\n"
        val strip = Yaml.parse "|-\n  no trailing\n"
        val keep = Yaml.parse "|+\n  keep two\n\n"
        val expl = Yaml.parse "|2\n    indented\n"
      in
        check ("literal", Yaml.equal (lit, Yaml.String "\\//||\\/||\n// ||  ||__\n"));
        check ("folded", Yaml.equal (fld, Yaml.String "Mark McGwire's year was crippled by a knee injury.\n"));
        check ("strip", Yaml.equal (strip, Yaml.String "no trailing"));
        check ("keep", Yaml.equal (keep, Yaml.String "keep two\n\n"));
        check ("explicit indent", Yaml.equal (expl, Yaml.String "  indented\n"))
      end),

    Test.it "ex2.17 quoted scalars & YAML 1.2 escapes" (fn () =>
      let
        val s = "unicode: \"Sosa did fine.\\u263A\"\ncontrol: \"\\b1998\\t1999\\t2000\\n\"\nhex esc: \"\\x0d\\x0a is \\r\\n\"\nsingle: '\"Howdy!\" he cried.'\nquoted: ' # Not a ''comment''.'\ntie-fighter: '|\\-*-/|'\n"
        val v = Yaml.parse s
      in
        check ("unicode \\u263A",
          case Yaml.getField ("unicode", v) of SOME (Yaml.String t) => t = "Sosa did fine.\226\152\186" | _ => false);
        check ("hex esc",
          case Yaml.getField ("hex esc", v) of SOME (Yaml.String "\r\n is \r\n") => true | _ => false);
        check ("single escaped quote",
          case Yaml.getField ("quoted", v) of SOME (Yaml.String " # Not a 'comment'.") => true | _ => false);
        check ("tie-fighter",
          case Yaml.getField ("tie-fighter", v) of SOME (Yaml.String "|\\-*-/|") => true | _ => false)
      end),

    Test.it "directives %YAML and %TAG and verbatim tags" (fn () =>
      let
        val s = "%YAML 1.2\n%TAG !e! tag:example.com,2000:app/\n---\n!e!foo \"bar\"\n"
        val ev = eventsOf s
      in
        check ("resolved tag in events",
          ev = "+STR\n+DOC ---\n=VAL <tag:example.com,2000:app/foo> \"bar\n-DOC\n-STR\n")
      end),

    Test.it "indentless block sequence in mapping value" (fn () =>
      let
        val s = "foo:\n- a\n- b\nbar: 1\n"
        val v = Yaml.parse s
      in
        check ("foo seq", case Yaml.getField ("foo", v) of SOME (Yaml.Seq [Yaml.String "a", Yaml.String "b"]) => true | _ => false);
        check ("bar int", case Yaml.getField ("bar", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 1 | _ => false)
      end),

    Test.it "JSON-adjacent colon in flow mapping & single-pair flow sequence" (fn () =>
      let
        val v1 = Yaml.parse "{\"a\":1,\"b\":[2,3]}"
        val v2 = Yaml.parse "[a: 1, : empty]"
        val v3 = Yaml.parse "{ \"foo\"\n  :bar }\n"
      in
        check ("json adjacent", case Yaml.getField ("a", v1) of SOME (Yaml.Int i) => i = IntInf.fromInt 1 | _ => false);
        check ("flow seq single-pair",
          case Yaml.getIndex (1, v2) of
            SOME m => (case Yaml.getKey (Yaml.Null, m) of SOME (Yaml.String "empty") => true | _ => false)
          | NONE => false);
        check ("multiline json key adjacent",
          case Yaml.getField ("foo", v3) of SOME (Yaml.String "bar") => true | _ => false)
      end),

    Test.it "test.event round-trip codec" (fn () =>
      let
        val sample = "+STR\n+DOC ---\n+MAP &m <tag:yaml.org,2002:map>\n=VAL :k\n=VAL \"a\\nb\\tc\\\\d\n-MAP\n-DOC ...\n-STR\n"
        val parsed = YamlStream.parseTestEvents sample
        val emitted = YamlStream.toTestEvents parsed
      in
        check ("exact test.event roundtrip", emitted = sample)
      end),

    Test.it "comment events reported when enabled (all positions)" (fn () =>
      let
        val cfg = YamlConfig.withReportComments true YamlConfig.default
        val evs = List.map #1 (YamlStream.toList (YamlStream.fromString cfg "# top\na: 1 # inline\n"))
        val comments = List.mapPartial (fn YamlStream.Comment c => SOME c | _ => NONE) evs
        val tricky =
          "%YAML 1.2\n# after-dir\n---\na: # after-colon\n  - # after-dash\n    &anc # after-anchor\n    1 # inline\n  - *anc\nflow: [1, # in-flow\n  2]\n"
        val evs2 = List.map #1 (YamlStream.toList (YamlStream.fromString cfg tricky))
        val comments2 = List.mapPartial (fn YamlStream.Comment c => SOME c | _ => NONE) evs2
        val v2 = Yaml.parseWith cfg tricky
      in
        check ("2 comments", List.length comments = 2);
        check ("first not inline", not (#inline (List.nth (comments, 0))));
        check ("second inline", #inline (List.nth (comments, 1)));
        check ("all 6 comments captured without parse error", List.length comments2 = 6);
        check ("tricky doc parsed correctly",
          case Yaml.getField ("a", v2) of
            SOME (Yaml.Seq [Yaml.Int x, Yaml.Int y]) => x = IntInf.fromInt 1 andalso y = IntInf.fromInt 1
          | _ => false)
      end),

    Test.it "escaped newline with empty lines, block scalar EOF/doc-marker, verbatim !<+>, YAML 1.1 LS" (fn () =>
      let
        val esc1 = Yaml.parse "\"a\\\n\n  b\"\n"
        val esc2 = Yaml.parse "\"a\\\n\n\n  b\"\n"
        val docAfterEmptyLit = Yaml.parseAll "|\n  \n---\nfoo\n"
        val keepSpacesEof = Yaml.parse "a: |+\n    "
        val f6mc = Yaml.parse "a: >2\n   more\n  reg\n"
        val verbatimPlus = YamlNode.parse "!<+> hello\n"
        val reservedOk = Yaml.parse "%FOO bar baz\n---\n42\n"
        val v11Ls1 = Yaml.parseWith YamlConfig.compat11 "a\226\128\168b\n"
        val v11Ls2 = Yaml.parseWith YamlConfig.compat11 "a\226\128\168\226\128\168b\n"
      in
        check ("escaped newline + 1 blank line -> a\\nb", Yaml.equal (esc1, Yaml.String "a\nb"));
        check ("escaped newline + 2 blank lines -> a\\n\\nb", Yaml.equal (esc2, Yaml.String "a\n\nb"));
        check ("empty block scalar before ---",
          List.length docAfterEmptyLit = 2
          andalso Yaml.equal (List.nth (docAfterEmptyLit, 0), Yaml.String "")
          andalso Yaml.equal (List.nth (docAfterEmptyLit, 1), Yaml.String "foo"));
        check ("keep block scalar spaces-only at EOF -> empty",
          case Yaml.getField ("a", keepSpacesEof) of SOME (Yaml.String "") => true | _ => false);
        check ("F6MC more-indented first line",
          case Yaml.getField ("a", f6mc) of SOME (Yaml.String " more\nreg\n") => true | _ => false);
        check ("verbatim !<+> tag allowed", YamlNode.tagOf (#root verbatimPlus) = SOME "+");
        check ("reserved directive before --- allowed", Yaml.equal (reservedOk, Yaml.Int (IntInf.fromInt 42)));
        check ("YAML 1.1 single U+2028 folds to space", Yaml.equal (v11Ls1, Yaml.String "a b"));
        check ("YAML 1.1 double U+2028 keeps valid UTF-8 U+2028",
          Yaml.equal (v11Ls2, Yaml.String "a\226\128\168b"))
      end),

    Test.it "negative YAML 1.2.2 syntax errors rejected" (fn () =>
      (check ("tab indent in block seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "a:\n\t- 1\n"));
       check ("tab indent before empty-key colon", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "a:\n\t: 1\n"));
       check ("comment without space", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "key: \"val\"#bad\n"));
       check ("bad multiline quote indent", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "a: \"x\ny\"\n"));
       check ("bad multiline flow indent", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "a: [1,\n2]\n"));
       check ("bad multiline plain scalar indent in flow", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "a: [foo\nbar]\n"));
       check ("dash in flow seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "[-]\n"));
       check ("pipe in flow seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "[|]\n"));
       check ("gt in flow seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "[>]\n"));
       check ("percent starting plain scalar", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "a: %foo\n"));
       check ("percent in flow seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "[%foo]\n"));
       check ("block scalar indent 0", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "|0\n  x\n"));
       check ("duplicate %YAML", raisesYaml (SOME YamlPos.Directive) (fn () => Yaml.parse "%YAML 1.2\n%YAML 1.2\n---\n1\n"));
       check ("overflow %YAML version", raisesYaml (SOME YamlPos.Directive) (fn () => Yaml.parse "%YAML 1.99999999999999999999999999999\n---\n1\n"));
       check ("invalid %TAG prefix URI", raisesYaml (SOME YamlPos.Directive) (fn () => Yaml.parse "%TAG !e! tag:bad{brace}\n---\n!e!x 1\n"));
       check ("invalid percent escape in verbatim tag", raisesYaml (SOME YamlPos.Tag) (fn () => Yaml.parse "!<foo%ZZ> 1\n"));
       check ("undefined tag handle", raisesYaml (SOME YamlPos.Tag) (fn () => Yaml.parse "!bad!x 1\n"));
       check ("directive without doc", raisesYaml (SOME YamlPos.Directive) (fn () => Yaml.parse "%YAML 1.2\n"));
       check ("reserved directive without doc", raisesYaml (SOME YamlPos.Directive) (fn () => Yaml.parse "%FOO bar\n"));
       check ("reserved directive without doc end", raisesYaml (SOME YamlPos.Directive) (fn () => Yaml.parseAll "a: 1\n%FOO bar\n---\n2\n"));
       check ("anchor on alias rejected", raisesYaml (SOME YamlPos.Alias) (fn () => Yaml.parse "a: &x 1\nb: &y *x\n"));
       check ("reserved indicator @", raisesYaml (SOME YamlPos.Lexical) (fn () => Yaml.parse "@foo\n"));
       check ("unterminated double quote", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "\"abc\n"));
       check ("implicit key newline in flow seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "[ key\n  : val ]\n"));
       check ("quoted key newline adjacent in flow seq", raisesYaml (SOME YamlPos.Syntax) (fn () => Yaml.parse "[ \"key\"\n  :val ]\n"))))
  ]

  val tests = Test.describe "yaml/spec" ch2Tests
end

structure YamlSpecMain = Main (struct val name = "yaml/spec" val tests = YamlSpecTest.tests end)
val () = YamlSpecMain.main ()
