(* libraries: test/unit binary calendar yaml *)
(* YAML 1.2.2 Failsafe/JSON/Core schemas, opt-in YAML 1.1 compatibility
   (<< merge keys, !!binary, !!timestamp, !!set, !!omap, !!pairs, Norway problem),
   duplicate-key policies, and safe plain-scalar quoting (docs/plans/lib/yaml.md, M9). *)
structure YamlSchemasTest =
struct
  val check = Expect.that

  fun raisesCat (cat : YamlPos.error_category) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle YamlPos.YamlError e => #category e = cat

  val tests = Test.describe "yaml/schemas" [
    Test.it "YAML 1.2.2 Core Schema scalar resolution" (fn () =>
      let
        val v = Yaml.parse
          "n1: null\nn2: ~\nn3:\nb1: true\nb2: FALSE\ni1: -42\ni2: 0o10\ni3: 0x1F\ni4: 010\nf1: 1.5\nf2: .inf\nf3: -.Inf\nf4: .NaN\nno: NO\nyes: yes\non: on\n"
      in
        check ("n1 null", case Yaml.getField ("n1", v) of SOME Yaml.Null => true | _ => false);
        check ("n2 ~", case Yaml.getField ("n2", v) of SOME Yaml.Null => true | _ => false);
        check ("n3 empty", case Yaml.getField ("n3", v) of SOME Yaml.Null => true | _ => false);
        check ("b1 true", case Yaml.getField ("b1", v) of SOME (Yaml.Bool true) => true | _ => false);
        check ("b2 FALSE", case Yaml.getField ("b2", v) of SOME (Yaml.Bool false) => true | _ => false);
        check ("i1 -42", case Yaml.getField ("i1", v) of SOME (Yaml.Int i) => i = IntInf.fromInt ~42 | _ => false);
        check ("i2 0o10=8", case Yaml.getField ("i2", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 8 | _ => false);
        check ("i3 0x1F=31", case Yaml.getField ("i3", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 31 | _ => false);
        check ("i4 010=10 in 1.2", case Yaml.getField ("i4", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 10 | _ => false);
        check ("f2 +inf", case Yaml.getField ("f2", v) of SOME (Yaml.Float x) => not (Real.isFinite x) andalso not (Real.signBit x) | _ => false);
        check ("f3 -inf", case Yaml.getField ("f3", v) of SOME (Yaml.Float x) => not (Real.isFinite x) andalso Real.signBit x | _ => false);
        check ("f4 nan", case Yaml.getField ("f4", v) of SOME (Yaml.Float x) => Real.isNan x | _ => false);
        check ("NO stays string in 1.2", case Yaml.getField ("no", v) of SOME (Yaml.String "NO") => true | _ => false);
        check ("yes stays string in 1.2", case Yaml.getField ("yes", v) of SOME (Yaml.String "yes") => true | _ => false);
        check ("on stays string in 1.2", case Yaml.getField ("on", v) of SOME (Yaml.String "on") => true | _ => false)
      end),

    Test.it "YAML 1.2.2 Failsafe and JSON schemas" (fn () =>
      let
        val fsCfg = YamlConfig.withSchema YamlSchema.failsafe YamlConfig.default
        val vFs = Yaml.parseWith fsCfg "a: 123\nb: true\nc: null\n"
        val vJson = Yaml.parseWith YamlConfig.jsonCompat "{\"a\": 123, \"b\": true, \"c\": null}\n"
      in
        check ("failsafe keeps 123 as string",
          case Yaml.getField ("a", vFs) of SOME (Yaml.String "123") => true | _ => false);
        check ("failsafe keeps true as string",
          case Yaml.getField ("b", vFs) of SOME (Yaml.String "true") => true | _ => false);
        check ("json parses strict json",
          case Yaml.getField ("a", vJson) of SOME (Yaml.Int i) => i = IntInf.fromInt 123 | _ => false);
        check ("json rejects bare unquoted string",
          raisesCat YamlPos.Schema (fn () => Yaml.parseWith YamlConfig.jsonCompat "hello\n"));
        check ("json rejects 0x10",
          raisesCat YamlPos.Schema (fn () => Yaml.parseWith YamlConfig.jsonCompat "0x10\n"))
      end),

    Test.it "opt-in YAML 1.1 scalars (Norway, octals, underscores, sexagesimal)" (fn () =>
      let
        val v = Yaml.parseWith YamlConfig.compat11
          "k_no: NO\nk_yes: yes\nk_on: on\nk_off: Off\noct: 0755\nund: 1_000_000\nbin: 0b1010\nsex: 1:30\n"
      in
        check ("NO is false in 1.1", case Yaml.getField ("k_no", v) of SOME (Yaml.Bool false) => true | _ => false);
        check ("yes is true in 1.1", case Yaml.getField ("k_yes", v) of SOME (Yaml.Bool true) => true | _ => false);
        check ("on is true in 1.1", case Yaml.getField ("k_on", v) of SOME (Yaml.Bool true) => true | _ => false);
        check ("Off is false in 1.1", case Yaml.getField ("k_off", v) of SOME (Yaml.Bool false) => true | _ => false);
        check ("0755 = 493", case Yaml.getField ("oct", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 493 | _ => false);
        check ("1_000_000", case Yaml.getField ("und", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 1000000 | _ => false);
        check ("0b1010 = 10", case Yaml.getField ("bin", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 10 | _ => false);
        check ("1:30 = 90", case Yaml.getField ("sex", v) of SOME (Yaml.Int i) => i = IntInf.fromInt 90 | _ => false)
      end),

    Test.it "opt-in YAML 1.1 << merge keys and precedence" (fn () =>
      let
        val s =
          "base1: &b1\n  a: 1\n  b: 2\nbase2: &b2\n  b: 20\n  c: 30\nmerged:\n  <<: [*b1, *b2]\n  a: 100\nquoted_literal:\n  \"<<\": kept\n"
        val v11 = Yaml.parseWith YamlConfig.compat11 s
        val v12 = Yaml.parse s
      in
        check ("explicit a overrides merge",
          case Yaml.getIn (["merged", "a"], v11) of SOME (Yaml.Int i) => i = IntInf.fromInt 100 | _ => false);
        check ("earlier merge b1 beats b2 for b",
          case Yaml.getIn (["merged", "b"], v11) of SOME (Yaml.Int i) => i = IntInf.fromInt 2 | _ => false);
        check ("b2 provides c",
          case Yaml.getIn (["merged", "c"], v11) of SOME (Yaml.Int i) => i = IntInf.fromInt 30 | _ => false);
        check ("quoted << does not merge",
          case Yaml.getIn (["quoted_literal", "<<"], v11) of SOME (Yaml.String "kept") => true | _ => false);
        check ("1.2 default treats << as plain key",
          isSome (Yaml.getIn (["merged", "<<"], v12)))
      end),

    Test.it "YAML 1.1 !!binary over lib/binary and !!timestamp over lib/calendar" (fn () =>
      let
        val s =
          "bin: !!binary |\n  TWFu\ndate: 2026-12-11\nplain_ts: 2026-12-11T14:30:00\nutc_ts: 2026-12-11T14:30:00Z\noffset_ts: 2026-12-11 14:30:00 +02:00\n"
        val v = Yaml.parseWith YamlConfig.compat11 s
      in
        check ("!!binary decoded",
          case Yaml.getField ("bin", v) of SOME (Yaml.Bytes b) => Byte.bytesToString b = "Man" | _ => false);
        check ("date parsed via CivilDate",
          case Yaml.getField ("date", v) of
            SOME (Yaml.Timestamp (Yaml.Date d)) => d = CivilDate.fromYmd {year = 2026, month = 12, day = 11}
          | _ => false);
        check ("plain datetime",
          case Yaml.getField ("plain_ts", v) of SOME (Yaml.Timestamp (Yaml.PlainDateTime _)) => true | _ => false);
        check ("zoned UTC",
          case Yaml.getField ("utc_ts", v) of SOME (Yaml.Timestamp (Yaml.ZonedDateTime {offsetSec = 0, ...})) => true | _ => false);
        check ("zoned +02:00",
          case Yaml.getField ("offset_ts", v) of SOME (Yaml.Timestamp (Yaml.ZonedDateTime {offsetSec = 7200, ...})) => true | _ => false)
      end),

    Test.it "YAML 1.1 !!set, !!omap, and !!pairs validation" (fn () =>
      let
        val s = "s: !!set\n  ? a\n  ? b\no: !!omap\n  - a: 1\n  - b: 2\np: !!pairs\n  - a: 1\n  - a: 2\n"
        val v = Yaml.parseWith YamlConfig.compat11 s
      in
        check ("!!set valid", isSome (Yaml.getField ("s", v)));
        check ("!!omap valid", isSome (Yaml.getField ("o", v)));
        check ("!!pairs allows dup", isSome (Yaml.getField ("p", v)));
        check ("!!omap rejects duplicate key",
          raisesCat YamlPos.DuplicateKey (fn () => Yaml.parseWith YamlConfig.compat11 "!!omap\n- a: 1\n- a: 2\n"));
        check ("!!set rejects non-null value",
          raisesCat YamlPos.Schema (fn () => Yaml.parseWith YamlConfig.compat11 "!!set {a: 1}\n"))
      end),

    Test.it "duplicate key policies" (fn () =>
      let
        val s = "a: 1\na: 2\n"
        val vLast = Yaml.parseWith (YamlConfig.withDuplicateKeys YamlConfig.KeepLast YamlConfig.default) s
        val vFirst = Yaml.parseWith (YamlConfig.withDuplicateKeys YamlConfig.KeepFirst YamlConfig.default) s
        val vAll = Yaml.parseWith (YamlConfig.withDuplicateKeys YamlConfig.PreserveAll YamlConfig.default) s
      in
        check ("default rejects duplicate", raisesCat YamlPos.DuplicateKey (fn () => Yaml.parse s));
        check ("KeepLast", case Yaml.getField ("a", vLast) of SOME (Yaml.Int i) => i = IntInf.fromInt 2 | _ => false);
        check ("KeepFirst", case Yaml.getField ("a", vFirst) of SOME (Yaml.Int i) => i = IntInf.fromInt 1 | _ => false);
        check ("PreserveAll keeps 2 entries", case Yaml.toMap vAll of SOME kvs => List.length kvs = 2 | NONE => false)
      end),

    Test.it "long integers" (fn () =>
      let
        (* 50,000 digits: a reader that makes a product for each takes a minute *)
        val long = "1" ^ CharVector.tabulate (49998, fn _ => #"0") ^ "7"
        val longValue = IntInf.+ (IntInf.pow (IntInf.fromInt 10, 49999), IntInf.fromInt 7)
        fun reads (cfg, text, v) = Yaml.equal (Yaml.parseWith cfg (text ^ "\n"), Yaml.Int v)
        val yaml11 = YamlConfig.withSchema YamlSchema.yaml11 YamlConfig.default
      in
        check ("decimal", reads (YamlConfig.default, long, longValue));
        check ("negative", reads (YamlConfig.default, "-" ^ long, IntInf.~ longValue));
        check ("hexadecimal", reads (YamlConfig.default, "0x1" ^ CharVector.tabulate (40000, fn _ => #"0"), IntInf.pow (IntInf.fromInt 16, 40000)));
        check ("1.1, with underscores", reads (yaml11, "1_" ^ String.extract (long, 1, NONE) ^ "_", longValue))
      end),

    Test.it "custom schema and safeForYaml11 quoting" (fn () =>
      let
        val mySchema = YamlSchema.custom {
          name = "custom-test",
          base = YamlSchema.core,
          resolvePlain = fn s => if s = "MAGIC" then SOME (YamlSchema.IntTag, YamlSchema.ResolvedInt (IntInf.fromInt 777)) else NONE,
          resolveExplicit = fn (uri, s) =>
            if uri = "!double" then
              (case IntInf.fromString s of SOME i => SOME (YamlSchema.ResolvedInt (IntInf.* (i, IntInf.fromInt 2))) | NONE => NONE)
            else NONE
        }
        val cfg = YamlConfig.withSchema mySchema YamlConfig.default
      in
        check ("custom plain", Yaml.equal (Yaml.parseWith cfg "MAGIC\n", Yaml.Int (IntInf.fromInt 777)));
        check ("custom explicit tag", Yaml.equal (Yaml.parseWith cfg "!double 21\n", Yaml.Int (IntInf.fromInt 42)));
        check ("safeForYaml11 quotes NO",
          YamlSchema.needsQuoting YamlSchema.core {inFlow = false, safeForYaml11 = true, value = "NO"});
        check ("Core alone does not need quote for NO",
          not (YamlSchema.needsQuoting YamlSchema.core {inFlow = false, safeForYaml11 = false, value = "NO"}))
      end)
  ]
end

structure YamlSchemasMain = Main (struct val name = "yaml/schemas" val tests = YamlSchemasTest.tests end)
val () = YamlSchemasMain.main ()
