(* libraries: test/unit json yaml *)
(* Strict RFC 8259 JSON superset conformance: runs every y_*.json file in
   tests/lib/json/parsing/ (JSONTestSuite) through Yaml.parse and verifies
   semantic agreement with Json.decode and Yaml.fromJson (docs/plans/lib/yaml.md, M4/M9). *)
structure YamlJsonSupersetTest =
struct
  val check = Expect.that
  val dir = "tests/lib/json/parsing"

  fun readBytes path =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in v end

  fun yFiles () =
    let
      val d = OS.FileSys.openDir dir
      fun insert (f, []) = [f]
        | insert (f, g :: gs) = if f <= g then f :: g :: gs else g :: insert (f, gs)
      fun go acc =
        case OS.FileSys.readDir d of
          NONE => (OS.FileSys.closeDir d; acc)
        | SOME f =>
            if String.isPrefix "y_" f andalso String.isSuffix ".json" f then
              go (insert (f, acc))
            else go acc
    in
      go []
    end

  (* Semantic JSON value comparison handling numeric float precision & object key lists *)
  fun jsonSemEqual (a : Json.value, b : Json.value) : bool =
    case (a, b) of
      (Json.Null, Json.Null) => true
    | (Json.Bool x, Json.Bool y) => x = y
    | (Json.String x, Json.String y) => x = y
    | (Json.Number sx, Json.Number sy) =>
        (sx = sy)
        orelse (case (Real.fromString sx, Real.fromString sy) of
                  (SOME rx, SOME ry) => Real.== (rx, ry)
                | _ => false)
    | (Json.Array xs, Json.Array ys) =>
        List.length xs = List.length ys
        andalso ListPair.all jsonSemEqual (xs, ys)
    | (Json.Object xs, Json.Object ys) =>
        List.length xs = List.length ys
        andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso jsonSemEqual (v1, v2)) (xs, ys)
    | _ => false

  fun testOne name () =
    let
      val path = dir ^ "/" ^ name
      val bytes = readBytes path
      val text = Byte.bytesToString bytes
      val jExpected = Json.decode text
      (* Allow duplicate keys in JSONTestSuite cases like y_object_duplicated_key.json *)
      val cfg = YamlConfig.withDuplicateKeys YamlConfig.PreserveAll YamlConfig.jsonCompat
      val yVal = Yaml.parseBytes cfg bytes
      val jGot = Yaml.toJson yVal
      val yFromJ = Yaml.fromJson jExpected
      val jRound = Yaml.toJson yFromJ
    in
      check (name ^ " parsed identically as YAML 1.2", jsonSemEqual (jGot, jExpected));
      check (name ^ " fromJson/toJson roundtrip", jsonSemEqual (jRound, jExpected))
    end

  val files = yFiles ()

  val tests = Test.describe "yaml/json_superset" (
    Test.it "found JSONTestSuite y_*.json corpus" (fn () =>
      check ("at least 90 y_*.json files", List.length files >= 90))
    :: Test.it "toJsonStrict rejects non-JSON YAML features" (fn () =>
      let
        fun raisesSer f =
          (ignore (f ()); false)
          handle YamlPos.YamlError e => #category e = YamlPos.Serialization
      in
        check ("non-string key rejected",
          raisesSer (fn () => Yaml.toJsonStrict (Yaml.Map [(Yaml.Int (IntInf.fromInt 1), Yaml.Null)])));
        check ("+inf rejected",
          raisesSer (fn () => Yaml.toJsonStrict (Yaml.Float Real.posInf)));
        check ("nan rejected",
          raisesSer (fn () => Yaml.toJsonStrict (Yaml.Float (0.0 / 0.0))));
        check ("bytes rejected",
          raisesSer (fn () => Yaml.toJsonStrict (Yaml.Bytes (Byte.stringToBytes "hi"))))
      end)
    :: List.map (fn name => Test.it (String.substring (name, 0, String.size name - 5)) (testOne name)) files
  )
end

structure YamlJsonSupersetMain = Main (struct val name = "yaml/json_superset" val tests = YamlJsonSupersetTest.tests end)
val () = YamlJsonSupersetMain.main ()
