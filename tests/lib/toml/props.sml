(* libraries: test/unit test/property unicode json calendar toml *)
(* QuickCheck property-based laws for lib/toml over lib/test/property
   (docs/plans/lib/toml.md, M9):
     1. Adversarial Toml.value encode/parse round-trip (V1_1 and strict V1_0)
     2. Tagged-JSON (toml-test) round-trip law
     3. Streaming 1-byte chunk push-decoder invariance law
     4. Lossless TomlDoc zero-edit byte-exact identity law
     5. Minimal-diff single-leaf update preservation law
     6. Cursor-Doc byte equivalence law *)
structure TomlPropsTest =
struct
  val check = Expect.that

  val trickyStrings = Vector.fromList [
    "", " ", "  lead", "trail  ", "true", "false", "inf", "-inf", "nan",
    "0", "010", "0x1F", "0o755", "0b101", "-42", "1_000", "3.14",
    "a.b", "a = b", "#comment", "'single'", "\"double\"", "\"\"\"triple\"\"\"",
    "'''lit3'''", "end\"\"", "end''", "line1\nline2", "line1\nline2\n",
    "tab\there", "bs\\slash", "esc\027seq", "nul\000char", "caf\195\169",
    "1979-05-27", "07:32:00", "type", "value"
  ]

  val safeKeyPool = Vector.fromList [
    "a", "b", "c", "key_1", "key-2", "123", "", "a.b", "with space",
    "quote\"k", "lit'k", "caf\195\169", "type", "value"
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

  val genDate : CivilDate.t Gen.gen =
    Gen.bind (Gen.intRange (1900, 2100)) (fn y =>
      Gen.bind (Gen.intRange (1, 12)) (fn m =>
        Gen.map (fn d => CivilDate.fromYmd {year = y, month = m, day = d})
          (Gen.intRange (1, CivilDate.daysInMonth (y, m)))))

  val genTime : TimeOfDay.t Gen.gen =
    Gen.bind (Gen.intRange (0, 23)) (fn h =>
      Gen.bind (Gen.intRange (0, 59)) (fn m =>
        Gen.bind (Gen.intRange (0, 59)) (fn s =>
          Gen.map (fn ms => TimeOfDay.fromHmsNano {hour = h, minute = m, second = s, nanosecond = ms * 1000000})
            (Gen.intRange (0, 999)))))

  val genScalar : Toml.value Gen.gen =
    Gen.oneOf [
      Gen.map Toml.Bool (Gen.oneOf [Gen.return true, Gen.return false]),
      Gen.map (fn n => Toml.Int (IntInf.fromInt n)) (Gen.intRange (~100000, 100000)),
      Gen.map (fn n => Toml.Float (Real.fromInt n / 4.0)) (Gen.intRange (~400, 400)),
      Gen.elements (Vector.fromList [Toml.Float (~0.0), Toml.Float Real.posInf, Toml.Float Real.negInf, Toml.Float (0.0 / 0.0)]),
      Gen.map Toml.String genTrickyString,
      Gen.map Toml.LocalDate genDate,
      Gen.map Toml.LocalTime genTime,
      Gen.bind genDate (fn d => Gen.map (fn t => Toml.LocalDateTime (DateTime.makePlain (d, t))) genTime),
      Gen.bind genDate (fn d =>
        Gen.bind genTime (fn t =>
          Gen.map (fn off => Toml.OffsetDateTime (TomlDateTime.makeOffsetDateTime {date = d, time = t, offset = off}))
            (Gen.elements (Vector.fromList [TomlDateTime.UtcZ, TomlDateTime.UnknownLocal, TomlDateTime.FixedOffset ~420, TomlDateTime.FixedOffset 330]))))
    ]

  fun dedupEntries kvs =
    let
      fun go (_, [], acc) = List.rev acc
        | go (seen, (k, v) :: rest, acc) =
            if List.exists (fn s => s = k) seen then go (seen, rest, acc)
            else go (k :: seen, rest, (k, v) :: acc)
    in
      go ([], kvs, [])
    end

  fun genValue (depth : int) : Toml.value Gen.gen =
    if depth <= 0 then genScalar
    else
      Gen.frequency [
        (5, genScalar),
        (2, Gen.bind (Gen.intRange (0, 4)) (fn n => Gen.map Toml.Array (listOfN (n, genValue (depth - 1))))),
        (2, Gen.bind (Gen.intRange (0, 4)) (fn n =>
              Gen.map (Toml.Table o dedupEntries)
                (listOfN (n, Gen.bind (Gen.elements safeKeyPool) (fn k => Gen.map (fn v => (k, v)) (genValue (depth - 1)))))))
      ]

  val genRootTable : Toml.value Gen.gen =
    Gen.bind (Gen.intRange (0, 5)) (fn n =>
      Gen.map (Toml.Table o dedupEntries)
        (listOfN (n, Gen.bind (Gen.elements safeKeyPool) (fn k => Gen.map (fn v => (k, v)) (genValue 2)))))

  fun propCfg count : Check.config = {
    seed = SOME 0w20261211,
    tests = count,
    maxSize = 20,
    maxDiscards = 500,
    maxShrinks = 20,
    exhaustiveBelow = 0,
    smallScope = 0
  }

  fun runProp (label : string, count : int, gen : 'a Gen.gen, pred : 'a -> bool) =
    Test.it label (fn () =>
      let
        val res = Check.check (propCfg count) label (Prop.forAllGen (gen, fn _ => "<toml>") (fn x => Prop.holds (pred x)))
      in
        check (label ^ ": " ^ Check.report label res, Check.passed res)
      end)

  val tests = [
    runProp ("law 1a: V1_1 encode/parse round-trip", 80, genRootTable, fn v =>
      Toml.equalSemantic (Toml.parse (Toml.encode v), v)),

    runProp ("law 1b: strict V1_0 encode/parse round-trip", 80, genRootTable, fn v =>
      Toml.equalSemantic (Toml.parseWith TomlConfig.v1_0 (Toml.encodeWith TomlConfig.emitV1_0 v), v)),

    runProp ("law 2: tagged-JSON (toml-test) round-trip", 80, genRootTable, fn v =>
      Toml.equalSemantic (Toml.fromTaggedJson (Json.decode (Json.encode (Toml.toTaggedJson v))), v)),

    runProp ("law 3: 1-byte chunk push-decoder invariance", 35, genRootTable, fn v =>
      let
        val s = Toml.encode v
        val bytes = Byte.stringToBytes s
        val cfg = TomlConfig.withReportComments true TomlConfig.v1_1
        val whole = TomlStream.toList (TomlStream.fromBytes cfg bytes)
        val n = Word8Vector.length bytes
        fun feedAll (i, dec, acc) =
          if i >= n then List.revAppend (acc, TomlStream.finishPush dec)
          else
            let
              val (evs, dec') = TomlStream.feed (dec, Word8VectorSlice.slice (bytes, i, SOME 1))
            in
              feedAll (i + 1, dec', List.revAppend (evs, acc))
            end
        val pushed = feedAll (0, TomlStream.pushDecoder cfg, [])
      in
        whole = pushed
      end),

    runProp ("law 4: lossless TomlDoc zero-edit byte identity", 60, genRootTable, fn v =>
      let
        val s = "# header\n" ^ Toml.encode v ^ "\n# footer\n"
        val d = TomlDoc.parse s
      in
        TomlDoc.toString d = s
      end),

    runProp ("law 5 & 6: minimal-diff single-leaf edit & Cursor-Doc equivalence", 50,
      Gen.bind genTrickyString (fn s1 =>
        Gen.map (fn n => (s1, n)) (Gen.intRange (~1000, 1000))),
      fn (s1, n) =>
        let
          val docSrc =
            "# top comment\n"
            ^ "[sec1]\n"
            ^ "keep = \"keep\"\n"
            ^ "target = " ^ Int.toString (Int.abs n) ^ "  # inline\n\n"
            ^ "# section 2 untouched\n"
            ^ "[sec2]\n"
            ^ "val_a = 123\n"
          val d0 = TomlDoc.parse docSrc
          val p = TomlPath.parse "sec1.target"
          val newV = Toml.String s1
          val d1 = TomlDoc.set (d0, p, newV)
          val c0 = TomlCursor.fromDoc d0
          val cTgt = valOf (TomlCursor.downKey (valOf (TomlCursor.downKey (c0, "sec1")), "target"))
          val dViaCur = TomlCursor.toDoc (TomlCursor.replaceValue newV cTgt)
          val out = TomlDoc.toString d1
          val stats = TomlDoc.diffStats d1
          val gotOk =
            case TomlDoc.get (d1, p) of
              SOME gv => Toml.equal (gv, newV)
            | NONE => false
        in
          TomlDoc.toString dViaCur = out
          andalso gotOk
          andalso String.isSubstring "# section 2 untouched\n[sec2]\nval_a = 123\n" out
          andalso String.isSubstring "# inline\n" out
          andalso #preservedBytes stats > 30
        end)
  ]

  val suite = Test.describe "toml/props" tests
end

structure TomlPropsMain = Main (struct val name = "toml/props" val tests = TomlPropsTest.suite end)
val () = TomlPropsMain.main ()
