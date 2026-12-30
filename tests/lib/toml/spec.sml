(* libraries: test/unit toml *)
(* TOML 1.1.0 & 1.0.0 specification examples, five-origin Table Provenance Matrix,
   1.0-vs-1.1 deltas, UTF-8/control-char/bare-CR/multiline-quote edge cases, and
   source diagnostics (docs/plans/lib/toml.md, M9). *)
structure TomlSpecTest =
struct
  val check = Expect.that

  fun someEq (SOME v, expected) = Toml.equal (v, expected)
    | someEq (NONE, _) = false

  fun raisesToml (catOpt : TomlPos.error_category option) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle TomlPos.TomlError e =>
      (case catOpt of NONE => true | SOME c => #category e = c)

  val specExamples = [
    Test.it "TOML front-page example document" (fn () =>
      let
        val src =
          "# This is a TOML document\n"
          ^ "title = \"TOML Example\"\n\n"
          ^ "[owner]\n"
          ^ "name = \"Tom Preston-Werner\"\n"
          ^ "dob = 1979-05-27T07:32:00-08:00\n\n"
          ^ "[database]\n"
          ^ "enabled = true\n"
          ^ "ports = [ 8000, 8001, 8002 ]\n"
          ^ "data = [ [\"delta\", \"phi\"], [3.14] ]\n"
          ^ "temp_targets = { cpu = 79.5, case = 72.0 }\n\n"
          ^ "[servers]\n\n"
          ^ "[servers.alpha]\n"
          ^ "ip = \"10.0.0.1\"\n"
          ^ "role = \"frontend\"\n\n"
          ^ "[servers.beta]\n"
          ^ "ip = \"10.0.0.2\"\n"
          ^ "role = \"backend\"\n"
        val v = Toml.parse src
      in
        check ("title", someEq (Toml.getField ("title", v), Toml.String "TOML Example"));
        check ("owner.name", someEq (Toml.getIn (["owner", "name"], v), Toml.String "Tom Preston-Werner"));
        check ("database.enabled", someEq (Toml.getIn (["database", "enabled"], v), Toml.Bool true));
        check ("servers.beta.ip", someEq (Toml.getIn (["servers", "beta", "ip"], v), Toml.String "10.0.0.2"));
        check ("roundtrip", Toml.equalSemantic (Toml.parse (Toml.encode v), v))
      end),

    Test.it "keys: bare, quoted, empty, numeric-looking, dotted" (fn () =>
      let
        val src =
          "key = \"value\"\n"
          ^ "bare_key = \"value\"\n"
          ^ "bare-key = \"value\"\n"
          ^ "1234 = \"value\"\n"
          ^ "\"127.0.0.1\" = \"value\"\n"
          ^ "\"character encoding\" = \"value\"\n"
          ^ "\"\" = \"blank\"\n"
          ^ "'' = \"dup\"\n"
        val () = check ("duplicate empty key rejected", raisesToml (SOME TomlPos.DuplicateKey) (fn () => Toml.parse src))
        val okSrc =
          "1234 = 1\n"
          ^ "\"\" = \"empty\"\n"
          ^ "3.14159 = \"pi\"\n"
          ^ "site.\"google.com\" = true\n"
          ^ "fruit . flavor = \"banana\"\n"
        val v = Toml.parse okSrc
      in
        check ("bare numeric key", someEq (Toml.getField ("1234", v), Toml.Int (IntInf.fromInt 1)));
        check ("empty key", someEq (Toml.getField ("", v), Toml.String "empty"));
        check ("3.14159 dotted", someEq (Toml.getIn (["3", "14159"], v), Toml.String "pi"));
        check ("site.google.com", someEq (Toml.getIn (["site", "google.com"], v), Toml.Bool true));
        check ("fruit.flavor", someEq (Toml.getIn (["fruit", "flavor"], v), Toml.String "banana"))
      end),

    Test.it "strings: all 4 styles, escapes, line-ending backslash, 4/5/6 quotes" (fn () =>
      let
        val src =
          "basic = \"I'm a string. \\\"quoted\\\".\\b\\t\\n\\f\\r\\\\\\u00E9\\U0001F600\"\n"
          ^ "ml_basic = \"\"\"\nRoses are red\nViolets are blue\"\"\"\n"
          ^ "ml_trim = \"\"\"\nThe quick brown \\\n\n   fox jumps\"\"\"\n"
          ^ "ml_q4 = \"\"\"hello \"\"\"\"\n"
          ^ "ml_q5 = \"\"\"hello \"\"\"\"\"\n"
          ^ "lit = 'C:\\Users\\nodejs\\templates'\n"
          ^ "ml_lit = '''\nfirst newline trimmed\nsecond preserved'''\n"
          ^ "ml_lit_q5 = '''here are two quotes: '''''\n"
        val v = Toml.parse src
      in
        check ("ml_basic", someEq (Toml.getField ("ml_basic", v), Toml.String "Roses are red\nViolets are blue"));
        check ("ml_trim", someEq (Toml.getField ("ml_trim", v), Toml.String "The quick brown fox jumps"));
        check ("ml_q4", someEq (Toml.getField ("ml_q4", v), Toml.String "hello \""));
        check ("ml_q5", someEq (Toml.getField ("ml_q5", v), Toml.String "hello \"\""));
        check ("lit", someEq (Toml.getField ("lit", v), Toml.String "C:\\Users\\nodejs\\templates"));
        check ("ml_lit", someEq (Toml.getField ("ml_lit", v), Toml.String "first newline trimmed\nsecond preserved"));
        check ("ml_lit_q5", someEq (Toml.getField ("ml_lit_q5", v), Toml.String "here are two quotes: ''"));
        check ("ml_q6 rejected", raisesToml (SOME TomlPos.Syntax) (fn () => Toml.parse "x = \"\"\"\"\"\"\"\"\"\n"));
        check ("ml_lit_q6 rejected", raisesToml (SOME TomlPos.Syntax) (fn () => Toml.parse "x = '''''''''\n"));
        check ("multiline key rejected", raisesToml (SOME TomlPos.Syntax) (fn () => Toml.parse "\"\"\"a\"\"\" = 1\n"));
        check ("surrogate escape rejected", raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = \"\\uD800\"\n"))
      end),

    Test.it "integers & floats: radices, underscores, special floats, Int64 bounds" (fn () =>
      let
        val src =
          "i1 = +99\n"
          ^ "i2 = -0\n"
          ^ "i3 = 1_000_000\n"
          ^ "h = 0xdead_beef\n"
          ^ "o = 0o0755\n"
          ^ "b = 0b1101_0110\n"
          ^ "f1 = +1.0\n"
          ^ "f2 = -0.0\n"
          ^ "f3 = 5e+22\n"
          ^ "f4 = 1e06\n"
          ^ "f5 = 224_617.445_991\n"
          ^ "pinf = inf\n"
          ^ "ninf = -inf\n"
          ^ "qnan = nan\n"
        val v = Toml.parse src
        val cfg64 = TomlConfig.withIntRange TomlConfig.Int64 TomlConfig.v1_1
      in
        check ("i1=99", someEq (Toml.getField ("i1", v), Toml.Int (IntInf.fromInt 99)));
        check ("i2=0", someEq (Toml.getField ("i2", v), Toml.Int (IntInf.fromInt 0)));
        check ("i3=1000000", someEq (Toml.getField ("i3", v), Toml.Int (IntInf.fromInt 1000000)));
        check ("h=0xdeadbeef", someEq (Toml.getField ("h", v), Toml.Int (valOf (IntInf.fromString "3735928559"))));
        check ("o=493", someEq (Toml.getField ("o", v), Toml.Int (IntInf.fromInt 493)));
        check ("b=214", someEq (Toml.getField ("b", v), Toml.Int (IntInf.fromInt 214)));
        check ("-0.0 signBit", case Toml.getField ("f2", v) of SOME (Toml.Float r) => Real.== (r, 0.0) andalso Real.signBit r | _ => false);
        check ("inf", case Toml.getField ("pinf", v) of SOME (Toml.Float r) => not (Real.isFinite r) andalso not (Real.signBit r) | _ => false);
        check ("-inf", case Toml.getField ("ninf", v) of SOME (Toml.Float r) => not (Real.isFinite r) andalso Real.signBit r | _ => false);
        check ("nan", case Toml.getField ("qnan", v) of SOME (Toml.Float r) => Real.isNan r | _ => false);
        check ("leading zero rejected", raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 01\n"));
        check ("signed hex rejected", raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = +0x1\n"));
        check ("uppercase 0X rejected", raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 0X1\n"));
        check ("double underscore rejected", raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1__0\n"));
        check ("leading dot float rejected", raisesToml (SOME TomlPos.Syntax) (fn () => Toml.parse "a = .7\n"));
        check ("trailing dot float rejected", raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 7.\n"));
        check ("Inf capitalized rejected", raisesToml (SOME TomlPos.Syntax) (fn () => Toml.parse "a = Inf\n"));
        check ("arbitrary IntInf accepted by default", case Toml.getField ("big", Toml.parse "big = 999999999999999999999999999\n") of SOME (Toml.Int _) => true | _ => false);
        check ("Int64 overflow rejected under Int64", raisesToml (SOME TomlPos.IntegerOverflow) (fn () => Toml.parseWith cfg64 "big = 9223372036854775808\n"))
      end),

    Test.it "TOML 1.1.0 vs strict TOML 1.0.0 deltas" (fn () =>
      let
        val mlInline = "tbl = {\n  a = 1, # comment\n  b = 2,\n}\n"
        val trailComma = "tbl = { a = 1, }\n"
        val escE = "csi = \"\\e[31m\"\n"
        val escX = "latin = \"Jos\\xE9\\x00\"\n"
        val noSec = "t = 14:15\ndt = 2025-12-18 14:15\nodt = 2025-12-18T14:15Z\n"
      in
        check ("1.1 multiline inline", someEq (Toml.getIn (["tbl", "b"], Toml.parse mlInline), Toml.Int (IntInf.fromInt 2)));
        check ("1.1 trailing comma inline", someEq (Toml.getIn (["tbl", "a"], Toml.parse trailComma), Toml.Int (IntInf.fromInt 1)));
        check ("1.1 \\e escape", someEq (Toml.getField ("csi", Toml.parse escE), Toml.String "\027[31m"));
        check ("1.1 \\xE9 is UTF-8 U+00E9", someEq (Toml.getField ("latin", Toml.parse escX), Toml.String "Jos\195\169\000"));
        check ("1.1 optional seconds", Option.isSome (Toml.getField ("t", Toml.parse noSec)));
        check ("1.0 rejects multiline inline", raisesToml (SOME TomlPos.VersionError) (fn () => Toml.parseWith TomlConfig.v1_0 mlInline));
        check ("1.0 rejects trailing comma", raisesToml (SOME TomlPos.VersionError) (fn () => Toml.parseWith TomlConfig.v1_0 trailComma));
        check ("1.0 rejects \\e", raisesToml (SOME TomlPos.VersionError) (fn () => Toml.parseWith TomlConfig.v1_0 escE));
        check ("1.0 rejects \\xHH", raisesToml (SOME TomlPos.VersionError) (fn () => Toml.parseWith TomlConfig.v1_0 escX));
        check ("1.0 rejects optional seconds", raisesToml (SOME TomlPos.VersionError) (fn () => Toml.parseWith TomlConfig.v1_0 noSec));
        check ("1.0 allows multiline array in inline table",
          someEq (Toml.getIn (["a", "b"], Toml.parseWith TomlConfig.v1_0 "a = { b = [\n 1,\n 2\n] }\n"),
                  Toml.Array [Toml.Int (IntInf.fromInt 1), Toml.Int (IntInf.fromInt 2)]))
      end),

    Test.it "five-origin Table Provenance State Machine (#859 matrix)" (fn () =>
      let
        val ok1 = "[a.b.c]\nz = 9\n[a]\nb.y = 2\n"
        val ok2 = "[fruit]\napple.color = \"red\"\n[fruit.apple.texture]\nsmooth = true\n"
        val ok3 = "t = { a.b = 1, a.c = 2 }\n"
        val ok4 = "[[a.b]]\nx = 1\n[a]\ny = 2\n"
        val ok5 = "[a.b.c.d]\nz = 9\n[a]\nb.x = 1\n[a.b.c]\nw = 2\n"
        val bad1 = "[a.b.c]\nz = 9\n[a]\nb.c.t = 1\n"
        val bad2 = "[fruit]\napple.color = \"red\"\n[fruit.apple]\n"
        val bad3 = "[a.b.c]\nz = 9\n[a]\nb.y = 2\n[a.b]\nw = 3\n"
        val bad4 = "t = { a = { b = 1 }, a.c = 2 }\n"
        val bad5 = "a = { b = 1 }\n[a.c]\nx = 2\n"
        val bad6 = "a = []\n[[a]]\n"
        val bad7 = "[a]\nb = 1\n[a]\nc = 2\n"
      in
        check ("ok1 super+dotted into implicit", someEq (Toml.getIn (["a", "b", "y"], Toml.parse ok1), Toml.Int (IntInf.fromInt 2)));
        check ("ok2 dotted+child header", someEq (Toml.getIn (["fruit", "apple", "texture", "smooth"], Toml.parse ok2), Toml.Bool true));
        check ("ok3 inline dotted same scope", someEq (Toml.getIn (["t", "a", "c"], Toml.parse ok3), Toml.Int (IntInf.fromInt 2)));
        check ("ok4 aot super implicit", someEq (Toml.getIn (["a", "y"], Toml.parse ok4), Toml.Int (IntInf.fromInt 2)));
        check ("ok5 multi-level super+dotted+header", someEq (Toml.getIn (["a", "b", "c", "w"], Toml.parse ok5), Toml.Int (IntInf.fromInt 2)));
        check ("bad1 dotted into explicit header", raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse bad1));
        check ("bad2 header reopens dotted", raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse bad2));
        check ("bad3 header reopens promoted implicit", raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse bad3));
        check ("bad4 inline explicit then dotted", raisesToml (SOME TomlPos.ImmutableInlineTable) (fn () => Toml.parse bad4));
        check ("bad5 header inside inline table", raisesToml (SOME TomlPos.ImmutableInlineTable) (fn () => Toml.parse bad5));
        check ("bad6 aot extends static array", raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse bad6));
        check ("bad7 duplicate table header", raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse bad7))
      end),

    Test.it "strict UTF-8, bare CR, control characters, BOM & diagnostics" (fn () =>
      let
        val bomCfg = TomlConfig.withAllowBom true TomlConfig.v1_1
        val bomDoc = "\239\187\191a = 1\n"
      in
        check ("BOM rejected by default", raisesToml (SOME TomlPos.Syntax) (fn () => Toml.parse bomDoc));
        check ("BOM accepted with allowBom", someEq (Toml.getField ("a", Toml.parseWith bomCfg bomDoc), Toml.Int (IntInf.fromInt 1)));
        check ("bare CR after value rejected", raisesToml (SOME TomlPos.ControlChar) (fn () => Toml.parse "a = 1\rb = 2\n"));
        check ("bare CR in comment rejected", raisesToml (SOME TomlPos.ControlChar) (fn () => Toml.parse "# hi\rthere\n"));
        check ("bare CR in multiline literal rejected", raisesToml (SOME TomlPos.ControlChar) (fn () => Toml.parse "a = '''hi\rthere'''\n"));
        check ("DEL 0x7F in comment rejected", raisesToml (SOME TomlPos.ControlChar) (fn () => Toml.parse "# \127\n"));
        check ("NUL 0x00 in basic string rejected", raisesToml (SOME TomlPos.ControlChar) (fn () => Toml.parse "a = \"\000\"\n"));
        check ("invalid UTF-8 rejected", raisesToml (SOME TomlPos.Utf8) (fn () => Toml.parse "a = \"\255\"\n"));
        check ("overlong UTF-8 rejected", raisesToml (SOME TomlPos.Utf8) (fn () => Toml.parse "# \192\128\n"));
        check ("formatErrorWithSource renders caret",
          let
            val bad = "name = \"ok\"\nport = 0123\n"
          in
            (ignore (Toml.parseWith (TomlConfig.withSourceName (SOME "app.toml") TomlConfig.default) bad); false)
            handle TomlPos.TomlError e =>
              let val diag = TomlPos.formatErrorWithSource (bad, e) in
                String.isSubstring "app.toml:2:8:" diag
                andalso String.isSubstring "port = 0123" diag
                andalso String.isSubstring "^" diag
              end
          end)
      end),

    Test.it "regression: depth limit across header+dotted+inline, comment/multiline limits, float underscores, provenance" (fn () =>
      let
        val tightDepth = TomlConfig.withLimits {
          maxDepth = SOME 8, maxKeySegments = SOME 16, maxKeys = SOME 1000,
          maxTables = SOME 1000, maxArrayItems = SOME 1000, maxStringBytes = SOME 1024,
          maxNumberDigits = SOME 128, maxInputBytes = SOME 65536
        } TomlConfig.v1_1
        val combinedDepthDoc =
          "[a1.a2.a3.a4]\nb1.b2.b3.b4 = { c1.c2 = 1 }\n"
        val tightStr = TomlConfig.withLimits {
          maxDepth = SOME 32, maxKeySegments = SOME 32, maxKeys = SOME 1000,
          maxTables = SOME 1000, maxArrayItems = SOME 1000, maxStringBytes = SOME 5,
          maxNumberDigits = SOME 128, maxInputBytes = SOME 65536
        } TomlConfig.v1_1
        val tightStrReport = TomlConfig.withReportComments true tightStr
        val longComment = "# 0123456789abcdef\na = 1\n"
      in
        check ("combined header+dotted+inline depth rejected",
          raisesToml (SOME TomlPos.Limit) (fn () => Toml.parseWith tightDepth combinedDepthDoc));
        check ("reported comment obeys maxStringBytes",
          raisesToml (SOME TomlPos.Limit) (fn () => TomlStream.toList (TomlStream.fromString tightStrReport longComment)));
        check ("unreported long comment allowed in O(1) memory",
          someEq (Toml.getField ("a", Toml.parseWith tightStr longComment), Toml.Int (IntInf.fromInt 1)));
        check ("multiline basic 5-quote ending obeys maxStringBytes",
          raisesToml (SOME TomlPos.Limit) (fn () => Toml.parseWith tightStr "s = \"\"\"1234\"\"\"\"\"\n"));
        check ("multiline literal 5-quote ending obeys maxStringBytes",
          raisesToml (SOME TomlPos.Limit) (fn () => Toml.parseWith tightStr "s = '''1234'''''\n"));
        check ("CRLF normalized in multiline basic & literal",
          someEq (Toml.getField ("a", Toml.parse "a = \"\"\"\r\nfoo\r\nbar\"\"\"\r\n"), Toml.String "foo\nbar")
          andalso someEq (Toml.getField ("a", Toml.parse "a = '''\r\nfoo\r\nbar'''\r\n"), Toml.String "foo\nbar"));
        check ("float underscores valid & invalid",
          Option.isSome (Toml.getField ("a", Toml.parse "a = 1.0_0\nb = 1.0e+0_0\nc = -0e0\n"))
          andalso (case Toml.getField ("c", Toml.parse "c = -0e0\n") of
                     SOME (Toml.Float r) => Real.== (r, 0.0) andalso Real.signBit r
                   | _ => false)
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1_.0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1._0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1_e0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1e_0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1e+_0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 1.0_e0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 00.0\n")
          andalso raisesToml (SOME TomlPos.Lexical) (fn () => Toml.parse "a = 0_0.0\n"));
        check ("extra provenance edge cases",
          Option.isSome (Toml.getIn (["a", "b", "y"], Toml.parse "[[a.b.c]]\nx = 1\n[a]\nb.y = 2\n"))
          andalso Option.isSome (Toml.getIn (["a", "b"], Toml.parse "a.x = 1\n[[a.b]]\ny = 2\n"))
          andalso raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse "a.b.x = 1\n[[a.b]]\ny = 2\n")
          andalso raisesToml (SOME TomlPos.ImmutableInlineTable) (fn () => Toml.parse "[[a]]\nb = { c = 1 }\n[a.b.d]\ne = 2\n")
          andalso raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse "[a.b]\nx = 1\n[[a]]\ny = 2\n")
          andalso raisesToml (SOME TomlPos.TableRedefinition) (fn () => Toml.parse "[a.b.c.d]\nx = 1\n[a]\nb.c.y = 2\n[a.b]\nz = 3\n")
          andalso Option.isSome (Toml.getIn (["a", "b", "e", "z"], Toml.parse "[a.b.c.d]\nx = 1\n[a]\nb.c.y = 2\n[a.b.e]\nz = 3\n")));
        check ("empty quoted keys and headers",
          someEq (Toml.getIn (["", ""], Toml.parse "\"\".\"\" = 1\n"), Toml.Int (IntInf.fromInt 1))
          andalso someEq (Toml.getIn (["", "a"], Toml.parse "['']\na = 2\n"), Toml.Int (IntInf.fromInt 2)))
      end)
  ]

  val suite = Test.describe "toml/spec" specExamples
end

structure TomlSpecMain = Main (struct val name = "toml/spec" val tests = TomlSpecTest.suite end)
val () = TomlSpecMain.main ()
