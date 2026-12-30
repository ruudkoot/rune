(* libraries: test/unit json toml *)
(* JSON (RFC 8259) bridge and toml-test v2 tagged-JSON codec tests (M9). *)
structure TomlJsonBridgeTest =
struct
  val check = Expect.that

  fun someEq (SOME v, expected) = Toml.equal (v, expected)
    | someEq (NONE, _) = false

  fun raisesCat cat f =
    (ignore (f ()); false)
    handle TomlPos.TomlError e => #category e = cat

  val tests = [
    Test.it "toJson and toJsonStrict" (fn () =>
      let
        val v = Toml.parse "name = \"rune\"\ncount = 42\npi = 3.14\ninf_v = inf\nd = 2026-12-11\n"
        val j = Toml.toJson v
      in
        check ("name", Json.member ("name", j) = SOME (Json.String "rune"));
        check ("count", Json.member ("count", j) = SOME (Json.Number "42"));
        check ("inf -> null in lenient toJson", Json.member ("inf_v", j) = SOME Json.Null);
        check ("date -> iso string", Json.member ("d", j) = SOME (Json.String "2026-12-11"));
        check ("toJsonStrict rejects temporal", raisesCat TomlPos.Serialization (fn () => Toml.toJsonStrict v));
        check ("toJsonStrict rejects inf", raisesCat TomlPos.Serialization (fn () => Toml.toJsonStrict (Toml.parse "x = inf\n")));
        check ("toJsonStrict accepts clean values",
          Toml.toJsonStrict (Toml.parse "a = 1\nb = [true, \"hi\"]\n")
          = Json.Object [("a", Json.Number "1"), ("b", Json.Array [Json.Bool true, Json.String "hi"])])
      end),

    Test.it "fromJson null policies and fromJsonStrict" (fn () =>
      let
        val jWithNull = Json.decode "{\"a\": 1, \"b\": null, \"c\": 2.5}"
        val jClean = Json.decode "{\"a\": 1, \"b\": \"hi\", \"c\": 2.5}"
      in
        check ("RejectNull rejects null", raisesCat TomlPos.Serialization (fn () => Toml.fromJson Toml.RejectNull jWithNull));
        check ("fromJsonStrict rejects null", raisesCat TomlPos.Serialization (fn () => Toml.fromJsonStrict jWithNull));
        check ("fromJsonStrict rejects non-object root", raisesCat TomlPos.Serialization (fn () => Toml.fromJsonStrict (Json.Array [])));
        check ("OmitNullFields omits b",
          Toml.equal (Toml.fromJson Toml.OmitNullFields jWithNull,
            Toml.Table [("a", Toml.Int (IntInf.fromInt 1)), ("c", Toml.Float 2.5)]));
        check ("NullAsEmptyString maps null to empty string",
          someEq (Toml.getField ("b", Toml.fromJson Toml.NullAsEmptyString jWithNull), Toml.String ""));
        check ("fromJsonStrict preserves int vs float",
          Toml.equal (Toml.fromJsonStrict jClean,
            Toml.Table [("a", Toml.Int (IntInf.fromInt 1)), ("b", Toml.String "hi"), ("c", Toml.Float 2.5)]))
      end),

    Test.it "toml-test tagged JSON round-trip across all 8 scalar tags + table named type/value" (fn () =>
      let
        val src =
          "s = \"hello\"\n"
          ^ "i = -9223372036854775808\n"
          ^ "f = -0.0\n"
          ^ "pinf = inf\n"
          ^ "qnan = nan\n"
          ^ "b = true\n"
          ^ "odt = 1979-05-27T07:32:00Z\n"
          ^ "ldt = 1979-05-27T07:32:00.5\n"
          ^ "ld = 1979-05-27\n"
          ^ "lt = 07:32:00.123\n"
          ^ "arr = [1, \"two\", { x = 3 }]\n"
          ^ "[tricky]\n"
          ^ "type = \"not-a-leaf\"\n"
          ^ "value = \"also-a-field\"\n"
        val orig = Toml.parse src
        val tagged = Toml.toTaggedJson orig
        val back = Toml.fromTaggedJson tagged
      in
        check ("tagged round-trip", Toml.equalSemantic (orig, back));
        check ("tricky table preserved as table",
          someEq (Toml.getIn (["tricky", "type"], back), Toml.String "not-a-leaf")
          andalso someEq (Toml.getIn (["tricky", "value"], back), Toml.String "also-a-field"))
      end),

    Test.it "regression: strict fromTaggedJson and fromJson number validation" (fn () =>
      let
        fun tagObj (ty, v) = Json.Object [("type", Json.String ty), ("value", Json.String v)]
        val intLikeFlt = Toml.fromTaggedJson (tagObj ("float", "0"))
        val negZeroFlt = Toml.fromTaggedJson (tagObj ("float", "-0"))
      in
        check ("tagged float '0' accepted", Toml.equal (intLikeFlt, Toml.Float 0.0));
        check ("tagged float '-0' preserves signBit",
          case negZeroFlt of Toml.Float r => Real.== (r, 0.0) andalso Real.signBit r | _ => false);
        check ("tagged int trailing junk rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("integer", "123abc"))));
        check ("tagged int tilde rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("integer", "~5"))));
        check ("tagged int -~5 rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("integer", "-~5"))));
        check ("tagged int leading space rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("integer", " 42"))));
        check ("tagged int empty rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("integer", ""))));
        check ("tagged float bogus rejected (not NaN)", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("float", "bogus"))));
        check ("tagged float trailing junk rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("float", "1.5abc"))));
        check ("tagged float tilde rejected", raisesCat TomlPos.Syntax (fn () => Toml.fromTaggedJson (tagObj ("float", "~1.5"))));
        check ("fromJson bogus Json.Number rejected", raisesCat TomlPos.Serialization (fn () => Toml.fromJson Toml.RejectNull (Json.Number "bogus")));
        check ("fromJson trailing junk Json.Number rejected", raisesCat TomlPos.Serialization (fn () => Toml.fromJson Toml.RejectNull (Json.Number "1.5abc")))
      end)
  ]

  val suite = Test.describe "toml/json-bridge" tests
end

structure TomlJsonBridgeMain = Main (struct val name = "toml/json-bridge" val tests = TomlJsonBridgeTest.suite end)
val () = TomlJsonBridgeMain.main ()
