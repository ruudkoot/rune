(* libraries: test/unit test/property encoding unicode ini *)
(* QuickCheck property-based laws for lib/ini over lib/test/property
   (docs/plans/lib/ini.md, M9):
     1. Multi-dialect parse/emit round-trip law
     2. 1-byte chunk push-decoder invariance law (UTF-8 & UTF-16LE BOM)
     3. Lossless IniDoc zero-edit byte-exact identity law (toString & toBytes)
     4. Minimal-diff single-key update preservation law
     5. Cursor-Doc byte equivalence law
     6. Interpolation escape & cycle-safety law *)
structure IniPropsSuite =
struct
  val check = Expect.that

  val secNames = Vector.fromList ["app", "database", "server", "cache", "logging", "network"]
  val keyNames = Vector.fromList ["host", "port", "name", "mode", "flag", "path", "label", "notes"]
  val trickyVals = Vector.fromList [
    "", "simple", "42", "true", "false", "hello world", " lead", "trail ",
    "#ff00aa", "a;b;c", "x=y:z", "quote\"inside", "back\\slash", "tab\there",
    "caf\195\169", "multi\nline", "a:b/c?d=1"
  ]

  fun listOfN (0, _) = Gen.return []
    | listOfN (n, g) = Gen.bind g (fn x => Gen.map (fn xs => x :: xs) (listOfN (n - 1, g)))

  val genSafeVal : string Gen.gen =
    Gen.elements (Vector.fromList [
      "alpha", "beta", "123", "true", "false", "hello world", "caf\195\169",
      "foo-bar_baz", "/usr/local/bin", "http://example.com/a"
    ])

  val genTrickyVal : string Gen.gen = Gen.elements trickyVals

  type raw_doc = (string * (string * string) list) list

  fun dedupBy fst xs =
    let
      fun go (_, [], acc) = List.rev acc
        | go (seen, x :: rest, acc) =
            let val k = fst x
            in
              if List.exists (fn s => s = k) seen then go (seen, rest, acc)
              else go (k :: seen, rest, x :: acc)
            end
    in
      go ([], xs, [])
    end

  fun genRawDoc (valGen : string Gen.gen) : raw_doc Gen.gen =
    Gen.bind (Gen.intRange (1, 4)) (fn nSec =>
      Gen.map (dedupBy #1) (listOfN (nSec,
        Gen.bind (Gen.elements secNames) (fn sName =>
          Gen.bind (Gen.intRange (1, 4)) (fn nKeys =>
            Gen.map (fn kvs => (sName, dedupBy #1 kvs))
              (listOfN (nKeys, Gen.bind (Gen.elements keyNames) (fn k =>
                Gen.map (fn v => (k, v)) valGen))))))))

  fun buildIni (cfg : IniConfig.config, raw : raw_doc) : Ini.document =
    List.foldl (fn ((s, kvs), doc) =>
      List.foldl (fn ((k, v), d) => Ini.set (d, Ini.sec s, k, v)) doc kvs)
      (Ini.empty cfg) raw

  fun renderCommented (pfx : string, raw : raw_doc, crlf : bool) : string =
    let
      val eol = if crlf then "\r\n" else "\n"
      fun renderSec (s, kvs) =
        pfx ^ " comment for " ^ s ^ eol
        ^ "[" ^ s ^ "]" ^ eol
        ^ String.concat (List.map (fn (k, v) => k ^ " = " ^ v ^ eol) kvs)
        ^ eol
    in
      pfx ^ " file banner" ^ eol ^ String.concat (List.map renderSec raw)
    end

  fun pushOneByte (cfg : IniConfig.config, bytes : Word8Vector.vector) =
    let
      val n = Word8Vector.length bytes
      fun loop (i, dec, acc) =
        if i >= n then acc @ IniStream.finishPush dec
        else
          let
            val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
            val (evs, dec1) = IniStream.feed (dec, sl)
          in
            loop (i + 1, dec1, acc @ evs)
          end
    in
      loop (0, IniStream.pushDecoder cfg, [])
    end

  fun propCfg count : Check.config = {
    seed = SOME 0w20261212,
    tests = count,
    maxSize = 20,
    maxDiscards = 500,
    maxShrinks = 20,
    exhaustiveBelow = 0,
    smallScope = 0
  }

  fun runProp (name : string, count : int, g : 'a Gen.gen, pred : 'a -> bool) : unit =
    let
      val res =
        Check.check (propCfg count) name
          (Prop.forAllGen (g, fn _ => "<ini>") (fn x => Prop.holds (pred x)))
    in
      check (name ^ ": " ^ Check.report name res, Check.passed res)
    end

  fun testRoundTripLaw () =
    (runProp ("roundtrip standard", 60, genRawDoc genSafeVal, fn raw =>
       let
         val d = buildIni (IniConfig.default, raw)
         val s = Ini.toString d
       in
         Ini.equal (Ini.parse s, d)
       end);
     runProp ("roundtrip git tricky values", 60, genRawDoc genTrickyVal, fn raw =>
       let
         val d = buildIni (IniConfig.git, raw)
         val s = Ini.toString d
       in
         Ini.equal (Ini.parseWith IniConfig.git s, d)
       end);
     runProp ("roundtrip freedesktop tricky values", 60, genRawDoc genTrickyVal, fn raw =>
       let
         val d = buildIni (IniConfig.freedesktop, raw)
         val s = Ini.toString d
       in
         Ini.equal (Ini.parseWith IniConfig.freedesktop s, d)
       end))

  fun testOneBytePushLaw () =
    (runProp ("1-byte push invariance UTF-8", 40,
       Gen.bind (genRawDoc genSafeVal) (fn r => Gen.map (fn b => (r, b)) (Gen.oneOf [Gen.return false, Gen.return true])),
       fn (raw, crlf) =>
         let
           val s = renderCommented ("#", raw, crlf)
           val cfg = IniConfig.withReportComments true IniConfig.default
           val bytes = Byte.stringToBytes s
         in
           pushOneByte (cfg, bytes) = IniStream.toList (IniStream.fromBytes cfg bytes)
         end);
     runProp ("1-byte push invariance UTF-16LE BOM", 25, genRawDoc genSafeVal, fn raw =>
       let
         val s = renderCommented (";", raw, true)
         val bytes = Word8Vector.concat [
           Word8Vector.fromList [0wxFF, 0wxFE],
           Encoding.encodeString (Encoding.Utf16LE, s)
         ]
         val cfg = IniConfig.withReportComments true IniConfig.windows
       in
         pushOneByte (cfg, bytes) = IniStream.toList (IniStream.fromBytes cfg bytes)
       end))

  fun testCstIdentityAndMinimalDiffLaw () =
    (runProp ("CST zero-edit identity toString & UTF-16LE toBytes", 50,
       Gen.bind (genRawDoc genSafeVal) (fn r => Gen.map (fn b => (r, b)) (Gen.oneOf [Gen.return false, Gen.return true])),
       fn (raw, crlf) =>
         let
           val s = renderCommented ("#", raw, crlf)
           val d = IniDoc.parse s
           val sw = renderCommented (";", raw, true)
           val u16 = Word8Vector.concat [
             Word8Vector.fromList [0wxFF, 0wxFE],
             Encoding.encodeString (Encoding.Utf16LE, sw)
           ]
           val du = IniDoc.parseBytes IniConfig.windows u16
         in
           IniDoc.toString d = s andalso IniDoc.toBytes du = u16
         end);
     runProp ("CST minimal-diff & Cursor equivalence", 50, genRawDoc genSafeVal, fn raw =>
       case raw of
         (sName, (kName, _) :: _) :: _ =>
           let
             val s = renderCommented ("#", raw, false)
             val d0 = IniDoc.parse s
             val d1 = IniDoc.set (d0, Ini.sec sName, kName, "UPDATED")
             val st = IniDoc.diffStats d1
             val cSec = valOf (IniCursor.downSection (IniCursor.fromDoc d0, Ini.sec sName))
             val cKey = valOf (IniCursor.downKey (cSec, kName))
             val dCur = IniCursor.toDoc (IniCursor.replaceValue "UPDATED" cKey)
           in
             #rewrittenItems st = 1
             andalso #preservedBytes st > 0
             andalso IniDoc.get (d1, IniPath.key (Ini.sec sName, kName)) = SOME "UPDATED"
             andalso IniDoc.toString dCur = IniDoc.toString d1
           end
       | _ => true))

  fun testInterpEscapeAndCycleLaw () =
    let
      val genAny =
        Gen.elements (Vector.fromList [
          "", "%", "%%", "%(a)s", "$", "$$", "${a:b}", "${x}", "100% $50 %(k)s ${s:k}"
        ])
    in
      runProp ("escapeBasic & escapeExtended exact identity", 50, genAny, fn s =>
        IniInterp.expand IniInterp.basicOptions (fn _ => NONE)
          {section = "s", key = "k", raw = IniInterp.escapeBasic s} = s
        andalso IniInterp.expand IniInterp.extendedOptions (fn _ => NONE)
          {section = "s", key = "k", raw = IniInterp.escapeExtended s} = s);
      runProp ("cycle always raises InterpolationCycle", 20, Gen.intRange (1, 8), fn n =>
        let
          val lines =
            "[s]\n"
            ^ String.concat (List.tabulate (n, fn i =>
                "k" ^ Int.toString i ^ " = %(k" ^ Int.toString ((i + 1) mod n) ^ ")s\n"))
          val d = Ini.parseWith IniConfig.python lines
        in
          (ignore (Ini.get (d, Ini.sec "s", "k0")); false)
          handle IniPos.IniError e => #category e = IniPos.InterpolationCycle
        end)
    end

  val suite =
    Test.describe "ini/props" [
      Test.it "roundtrip_law" testRoundTripLaw,
      Test.it "one_byte_push_law" testOneBytePushLaw,
      Test.it "cst_identity_and_minimal_diff_law" testCstIdentityAndMinimalDiffLaw,
      Test.it "interp_escape_and_cycle_law" testInterpEscapeAndCycleLaw
    ]
end

structure IniPropsMain = Main (struct val name = "ini/props" val tests = IniPropsSuite.suite end)
val () = IniPropsMain.main ()
