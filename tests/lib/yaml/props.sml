(* libraries: test/unit test/property unicode json yaml *)
(* QuickCheck property-based laws for lib/yaml over lib/test/property
   (docs/plans/lib/yaml.md, M9):
     1. Adversarial Yaml.value encode/parse round-trip (Core & YAML 1.1 safe)
     2. Streaming push-decoder chunk-boundary invariance
     3. Lossless YamlDoc zero-edit identity
     4. Minimal-diff single-key update preservation law
     5. Strict JSON (RFC 8259) superset round-trip law *)
structure YamlPropsTest =
struct
  val check = Expect.that

  val trickyStrings = Vector.fromList [
    "", " ", "  lead", "trail  ", "true", "false", "True", "FALSE",
    "null", "Null", "~", "yes", "no", "NO", "on", "off", "y", "n",
    "0", "010", "0o10", "0x1F", "-42", "+42", "1_000", "1.5", ".inf", "-.inf", ".nan",
    "---", "...", "a: b", "a:b", "#comment", "x #y", "- item", "? key",
    "[1, 2]", "{a: 1}", "'single'", "\"double\"", "line1\nline2", "line1\nline2\n",
    "line1\nline2\n\n", "\n", "\n\n", "\n  indented\n", "  lead\nline2\n",
    "tab\there", "cr\rhere", "nul\000char",
    "caf\195\169", "2026-12-11", "<<"
  ]

  fun listOfN (0, _) = Gen.return []
    | listOfN (n, g) = Gen.bind g (fn x => Gen.map (fn xs => x :: xs) (listOfN (n - 1, g)))

  val genPrintableAscii : char Gen.gen =
    Gen.map Char.chr (Gen.intRange (32, 126))

  val genTrickyString : string Gen.gen =
    Gen.frequency [
      (3, Gen.elements trickyStrings),
      (2, Gen.bind (Gen.intRange (0, 12)) (fn n => Gen.map String.implode (listOfN (n, genPrintableAscii))))
    ]

  val genScalar : Yaml.value Gen.gen =
    Gen.oneOf [
      Gen.return Yaml.Null,
      Gen.map Yaml.Bool (Gen.oneOf [Gen.return true, Gen.return false]),
      Gen.map (fn n => Yaml.Int (IntInf.fromInt n)) (Gen.intRange (~10000, 10000)),
      Gen.map (fn n => Yaml.Float (Real.fromInt n / 4.0)) (Gen.intRange (~400, 400)),
      Gen.map Yaml.String genTrickyString
    ]

  fun genValue (depth : int) : Yaml.value Gen.gen =
    if depth <= 0 then genScalar
    else
      Gen.frequency [
        (4, genScalar),
        (2, Gen.bind (Gen.intRange (0, 4)) (fn n => Gen.map Yaml.Seq (listOfN (n, genValue (depth - 1))))),
        (2, Gen.bind (Gen.intRange (0, 4)) (fn n =>
              Gen.map (fn kvs =>
                let
                  fun dedup ([], acc) = List.rev acc
                    | dedup ((k, v) :: rest, acc) =
                        if List.exists (fn (ek, _) => Yaml.equal (ek, k)) acc then dedup (rest, acc)
                        else dedup (rest, (k, v) :: acc)
                in Yaml.Map (dedup (kvs, [])) end)
              (listOfN (n, Gen.pair (genScalar, genValue (depth - 1))))))
      ]

  val genKeyIdent : string Gen.gen =
    Gen.elements (Vector.fromList ["alpha", "beta", "gamma", "delta", "eps", "zeta", "eta", "theta"])

  fun genJson (depth : int) : Json.value Gen.gen =
    if depth <= 0 then
      Gen.oneOf [
        Gen.return Json.Null,
        Gen.map Json.Bool (Gen.oneOf [Gen.return true, Gen.return false]),
        Gen.map Json.int (Gen.intRange (~5000, 5000)),
        Gen.map Json.String genTrickyString
      ]
    else
      Gen.frequency [
        (4, genJson 0),
        (2, Gen.bind (Gen.intRange (0, 4)) (fn n => Gen.map Json.Array (listOfN (n, genJson (depth - 1))))),
        (2, Gen.bind (Gen.intRange (0, 4)) (fn n =>
              Gen.map (fn kvs =>
                let
                  fun dedup ([], acc) = List.rev acc
                    | dedup ((k, v) :: rest, acc) =
                        if List.exists (fn (ek, _) => ek = k) acc then dedup (rest, acc)
                        else dedup (rest, (k, v) :: acc)
                in Json.Object (dedup (kvs, [])) end)
              (listOfN (n, Gen.pair (genKeyIdent, genJson (depth - 1))))))
      ]

  val propCfg : Check.config = {
    seed = SOME 0w20261211,
    tests = 100,
    maxSize = 20,
    maxDiscards = 500,
    maxShrinks = 20,
    exhaustiveBelow = 0,
    smallScope = 0
  }

  fun runProp (label : string, gen : 'a Gen.gen, pred : 'a -> bool) =
    let
      val res = Check.check propCfg label (Prop.forAllGen (gen, fn _ => "<sample>") (fn x => Prop.holds (pred x)))
    in
      check (label ^ ": " ^ Check.report label res, Check.passed res)
    end

  fun pushWithSizes (bytes : Word8Vector.vector, sizes : int list) =
    let
      val n = Word8Vector.length bytes
      fun loop (i, szs, dec, acc) =
        if i >= n then List.concat (List.rev (YamlStream.finishPush dec :: acc))
        else
          let
            val (sz, restSz) = case szs of s :: ss => (Int.max (1, s), ss) | [] => (3, [])
            val take = Int.min (sz, n - i)
            val (evs, dec') = YamlStream.feed (dec, Word8VectorSlice.slice (bytes, i, SOME take))
          in
            loop (i + take, restSz, dec', evs :: acc)
          end
    in
      List.map #1 (loop (0, sizes, YamlStream.pushDecoder YamlConfig.default, []))
    end

  val tests = Test.describe "yaml/props" [
    Test.it "law 1: adversarial Yaml.value encode/parse round-trip" (fn () =>
      runProp ("encode -> parse = id", genValue 3, fn v =>
        let
          val encoded = Yaml.encode v
          val parsed = Yaml.parse encoded
        in
          Yaml.equal (parsed, v)
        end)),

    Test.it "law 2: streaming push chunk-boundary invariance" (fn () =>
      runProp ("random chunk splits match pull",
        Gen.pair (genValue 2, listOfN (8, Gen.intRange (1, 11))),
        fn (v, sizes) =>
          let
            val bytes = Byte.stringToBytes (Yaml.encode v)
            val pull = List.map #1 (YamlStream.toList (YamlStream.fromBytes YamlConfig.default bytes))
            val push = pushWithSizes (bytes, sizes)
          in
            pull = push
          end)),

    Test.it "law 3: lossless YamlDoc zero-edit identity" (fn () =>
      runProp ("YamlDoc.toString (YamlDoc.parse s) = s", genValue 2, fn v =>
        let
          val s = "# top comment\n" ^ Yaml.encode v ^ "# footer\n"
        in
          YamlDoc.toString (YamlDoc.parse s) = s
        end)),

    Test.it "law 4: minimal-diff single-key update preserves siblings and updates target" (fn () =>
      runProp ("edit target keeps untouched comments & updates value",
        Gen.pair (genScalar, genScalar),
        fn (v1, v2) =>
          let
            val src =
              "# header\nkeep_me: \"untouched\"  # sibling note\ntarget: " ^ Ascii.trim (Yaml.encode v1) ^ "\nother: 99\n"
            val d0 = YamlDoc.parse src
            val d1 = YamlDoc.set (d0, YamlPath.parseDot ".target", v2)
            val out = YamlDoc.toString d1
            val reparsed = Yaml.parse out
          in
            String.isSubstring "# header\nkeep_me: \"untouched\"  # sibling note\n" out
            andalso String.isSubstring "other: 99\n" out
            andalso (case Yaml.getField ("target", reparsed) of SOME got => Yaml.equal (got, v2) | NONE => false)
          end)),

    Test.it "law 5: strict JSON superset round-trip" (fn () =>
      runProp ("Yaml.toJsonStrict (Yaml.parse (Json.encode j)) = j", genJson 3, fn j =>
        let
          val text = Json.encode j
          val y = Yaml.parseWith YamlConfig.jsonCompat text
          val j2 = Yaml.toJsonStrict y
        in
          j2 = j
        end))
  ]
end

structure YamlPropsMain = Main (struct val name = "yaml/props" val tests = YamlPropsTest.tests end)
val () = YamlPropsMain.main ()
