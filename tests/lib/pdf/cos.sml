(* libraries: test/unit test/property random *)
(* PDF M6 COS tests: non-exponential real formatting, #XX names, literal/hex
   strings, UTF-8/UTF-16BE/PDFDocEncoding text strings, cycle-safe resolveMax,
   O(log n) AVL store, round-trip serialization, and QuickCheck laws. *)
structure PdfCosTests =
struct
  val check = Expect.that

  fun expectError (label : string, expected : PdfCos.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle PdfCos.PdfError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun hasBadRealChars (s : string) : bool =
    CharVector.exists (fn c => c = #"e" orelse c = #"E" orelse c = #"~") s

  fun realClose (a : real, b : real) : bool =
    let
      val diff = Real.abs (a - b)
      val scale = Real.max (1.0, Real.max (Real.abs a, Real.abs b))
    in
      diff <= 1.0e~5 * scale
    end

  fun objEqual (a : PdfCos.obj, b : PdfCos.obj) : bool =
    case (a, b) of
      (PdfCos.Null, PdfCos.Null) => true
    | (PdfCos.Bool x, PdfCos.Bool y) => x = y
    | (PdfCos.Int x, PdfCos.Int y) => x = y
    | (PdfCos.Real x, PdfCos.Real y) => realClose (x, y)
    | (PdfCos.Real x, PdfCos.Int y) => realClose (x, Real.fromInt y)
    | (PdfCos.Int x, PdfCos.Real y) => realClose (Real.fromInt x, y)
    | (PdfCos.Str x, PdfCos.Str y) => x = y
    | (PdfCos.Name x, PdfCos.Name y) => x = y
    | (PdfCos.Ref x, PdfCos.Ref y) => #objNum x = #objNum y andalso #gen x = #gen y
    | (PdfCos.Array x, PdfCos.Array y) =>
        Vector.length x = Vector.length y
        andalso List.all (fn i => objEqual (Vector.sub (x, i), Vector.sub (y, i)))
                  (List.tabulate (Vector.length x, fn i => i))
    | (PdfCos.Dict x, PdfCos.Dict y) =>
        List.length x = List.length y
        andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso objEqual (v1, v2)) (x, y)
    | (PdfCos.Stream {dict = d1, rawData = r1}, PdfCos.Stream {dict = d2, rawData = r2}) =>
        r1 = r2 andalso objEqual (PdfCos.Dict d1, PdfCos.Dict d2)
    | _ => false

  fun testFormatReal () =
    let
      val () = check ("0.0 -> 0", PdfCos.formatReal 0.0 = "0")
      val () = check ("~0.0 -> 0", PdfCos.formatReal ~0.0 = "0")
      val () = check ("1e~12 -> 0", PdfCos.formatReal 1.0e~12 = "0")
      val () = check ("~1e~12 -> 0", PdfCos.formatReal ~1.0e~12 = "0")
      val () = check ("~1e~7 -> 0 (not -0)", PdfCos.formatReal ~1.0e~7 = "0")
      val () = check ("1.0 -> 1", PdfCos.formatReal 1.0 = "1")
      val () = check ("~1.0 -> -1", PdfCos.formatReal ~1.0 = "-1")
      val () = check ("~0.125 -> -0.125", PdfCos.formatReal ~0.125 = "-0.125")
      val () = check ("0.00001 -> 0.00001", PdfCos.formatReal 0.00001 = "0.00001")
      val () = check ("0.000001 -> 0.000001", PdfCos.formatReal 0.000001 = "0.000001")
      val () = check ("0.9999999 -> 1", PdfCos.formatReal 0.9999999 = "1")
      val () = check ("~42.5 -> -42.5", PdfCos.formatReal ~42.5 = "-42.5")
      val bigPos = PdfCos.formatReal 1.0e20
      val bigNeg = PdfCos.formatReal ~1.0e25
      val hugePos = PdfCos.formatReal 1.0e100
      val () = check ("1e20 no sci/tilde", not (hasBadRealChars bigPos) andalso String.size bigPos >= 21)
      val () = check ("~1e25 starts with -", String.isPrefix "-" bigNeg andalso not (hasBadRealChars bigNeg))
      val () = check ("1e100 no sci/tilde", not (hasBadRealChars hugePos) andalso String.size hugePos >= 101)
      val () = expectError ("posInf -> SyntaxError", PdfCos.SyntaxError, fn () => PdfCos.formatReal Real.posInf)
      val () = expectError ("negInf -> SyntaxError", PdfCos.SyntaxError, fn () => PdfCos.formatReal Real.negInf)
      val () = expectError ("NaN -> SyntaxError", PdfCos.SyntaxError, fn () => PdfCos.formatReal (0.0 / 0.0))
    in () end

  fun testNumbersAndComments () =
    let
      val () = check ("neg int uses ASCII -",
                      Byte.bytesToString (PdfCos.serializeObject (PdfCos.Int ~42)) = "-42")
      val () = check ("parse +42",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "+42"), PdfCos.Int 42))
      val () = check ("parse -42",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "-42"), PdfCos.Int ~42))
      val () = check ("parse .5",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes ".5"), PdfCos.Real 0.5))
      val () = check ("parse -.25",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "-.25"), PdfCos.Real ~0.25))
      val () = check ("parse 5.",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "5."), PdfCos.Real 5.0))
      val () = check ("parse -5.",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "-5."), PdfCos.Real ~5.0))
      val withWs = Word8Vector.concat [
        Word8Vector.fromList [0w0, 0w9, 0w12],
        Byte.stringToBytes "% comment 1\r\n  [1 2 3 0 R % inline comment\r 4] % trailing"
      ]
      val parsed = PdfCos.parseSingleObject withWs
      val expected = PdfCos.Array (Vector.fromList [
        PdfCos.Int 1, PdfCos.Int 2, PdfCos.Ref {objNum = 3, gen = 0}, PdfCos.Int 4
      ])
      val () = check ("comments, NUL/FF ws, and indirect ref lookahead", objEqual (parsed, expected))
      val () = expectError ("bare + is syntax error", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "+"))
      val () = expectError ("trailing tokens rejected", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "1 2"))
      val () = expectError ("empty input -> TruncatedData", PdfCos.TruncatedData,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "   % only comment"))
    in () end

  fun testNames () =
    let
      val () = check ("empty name /",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "/"), PdfCos.Name ""))
      val () = check ("escaped #20 #23 #2F",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes "/A#20B#23C#2FD"),
                                PdfCos.Name "A B#C/D"))
      val utf8Name = "caf\195\169 (1)"
      val ser = Byte.bytesToString (PdfCos.serializeObject (PdfCos.Name utf8Name))
      val () = check ("UTF-8 + delimiter name encoded with #XX",
                      ser = "/caf#C3#A9#20#281#29")
      val () = check ("UTF-8 name round-trips",
                      objEqual (PdfCos.parseSingleObject (Byte.stringToBytes ser), PdfCos.Name utf8Name))
      val () = expectError ("truncated # escape", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "/Bad#2"))
      val () = expectError ("non-hex # escape", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "/Bad#ZZ"))
    in () end

  fun testLiteralAndHexStrings () =
    let
      val lit = PdfCos.parseSingleObject
        (Byte.stringToBytes "(a(b(c)d)e\\n\\r\\t\\b\\f\\(\\)\\\\\\\n\\\r\n\\53\\053\\0005\\400\\q)")
      val expectedLit = Word8Vector.concat [
        Byte.stringToBytes "a(b(c)d)e\n\r\t\008\012()\\++",
        Word8Vector.fromList [0w0, Word8.fromInt (Char.ord #"5"), 0w0],
        Byte.stringToBytes "q"
      ]
      val () = check ("literal string escapes, nested parens, octal, continuation",
                      objEqual (lit, PdfCos.Str expectedLit))

      (* Unescaped CR and CRLF normalize to LF per ISO 32000-2 section 7.3.4.2 *)
      val eolStr = PdfCos.parseSingleObject (Byte.stringToBytes "(x\ry\r\nz)")
      val () = check ("literal string normalizes CR and CRLF to LF",
                      objEqual (eolStr, PdfCos.Str (Byte.stringToBytes "x\ny\nz")))

      (* Hex strings with whitespace and odd trailing nibble *)
      val hex1 = PdfCos.parseSingleObject (Byte.stringToBytes "< 48 65\n6c\t6C 6f >")
      val () = check ("hex string with ws", objEqual (hex1, PdfCos.Str (Byte.stringToBytes "Hello")))
      val hexOdd = PdfCos.parseSingleObject (Byte.stringToBytes "<901FA>")
      val () = check ("hex string odd nibble padded with 0",
                      objEqual (hexOdd, PdfCos.Str (Word8Vector.fromList [0wx90, 0wx1F, 0wxA0])))
      val hexEmpty = PdfCos.parseSingleObject (Byte.stringToBytes "<>")
      val () = check ("empty hex string", objEqual (hexEmpty, PdfCos.Str (Word8Vector.fromList [])))

      val () = expectError ("unterminated literal string", PdfCos.TruncatedData,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "(unterminated"))
      val () = expectError ("unterminated hex string", PdfCos.TruncatedData,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "<4865"))
      val () = expectError ("invalid hex char", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "<48ZZ>"))
    in () end

  fun testTextStringCodecs () =
    let
      (* ASCII, BMP, and astral U+1F600 (UTF-8: F0 9F 98 80; UTF-16BE: D8 3D DE 00) *)
      val sample = "Caf\195\169 \226\130\172 \240\159\152\128"
      val u8 = PdfCos.encodeUtf8TextString sample
      val () = check ("UTF-8 text string starts with EF BB BF",
                      Word8Vector.sub (u8, 0) = 0wxEF
                      andalso Word8Vector.sub (u8, 1) = 0wxBB
                      andalso Word8Vector.sub (u8, 2) = 0wxBF)
      val () = check ("UTF-8 text string round-trip", PdfCos.decodeTextString u8 = sample)

      val u16 = PdfCos.encodeUtf16BeTextString sample
      val () = check ("UTF-16BE text string starts with FE FF",
                      Word8Vector.sub (u16, 0) = 0wxFE
                      andalso Word8Vector.sub (u16, 1) = 0wxFF)
      val () = check ("UTF-16BE surrogate pair round-trip", PdfCos.decodeTextString u16 = sample)

      (* UTF-16LE tolerance *)
      val u16le = Word8Vector.fromList [0wxFF, 0wxFE, 0wx48, 0wx00, 0wx69, 0wx00]
      val () = check ("UTF-16LE BOM decode", PdfCos.decodeTextString u16le = "Hi")

      (* PDFDocEncoding special bytes per ISO 32000-2 Table D.2 *)
      val docBytes = Word8Vector.fromList [
        0wx18, (* Breve U+02D8 = CB 98 *)
        0wx80, (* Bullet U+2022 = E2 80 A2 *)
        0wx84, (* Em dash U+2014 = E2 80 94 *)
        0wx8A, (* Minus U+2212 = E2 88 92 *)
        0wx93, (* fi ligature U+FB01 = EF AC 81 *)
        0wxA0, (* Euro U+20AC = E2 82 AC *)
        0wxE9, (* e-acute U+00E9 = C3 A9 *)
        0wx9F  (* undefined -> U+FFFD = EF BF BD *)
      ]
      val expectedDoc =
        "\203\152\226\128\162\226\128\148\226\136\146\239\172\129\226\130\172\195\169\239\191\189"
      val () = check ("PDFDocEncoding table mappings exact",
                      PdfCos.decodeTextString docBytes = expectedDoc)

      val () = expectError ("invalid UTF-8 rejected in encodeUtf8TextString", PdfCos.SyntaxError,
                            fn () => PdfCos.encodeUtf8TextString "\255\254")
      val () = expectError ("invalid UTF-8 rejected in encodeUtf16BeTextString", PdfCos.SyntaxError,
                            fn () => PdfCos.encodeUtf16BeTextString "\255\254")
    in () end

  fun testStoreAndResolution () =
    let
      (* Insert 150 objects in scrambled order to stress AVL rebalancing *)
      fun addMany (i, st) =
        if i >= 150 then st
        else
          let
            val num = ((i * 73 + 17) mod 150) + 1
            val st' = PdfCos.update (st, {objNum = num, gen = 0}, PdfCos.Int (num * 10))
          in
            addMany (i + 1, st')
          end
      val st0 = addMany (0, PdfCos.emptyStore)
      val refs = PdfCos.objectRefs st0
      val () = check ("store has 150 refs", List.length refs = 150)
      val () = check ("objectRefs strictly ascending 1..150",
                      refs = List.tabulate (150, fn i => {objNum = i + 1, gen = 0}))
      val () = check ("lookup exact gen match",
                      case PdfCos.lookup (st0, {objNum = 42, gen = 0}) of
                        SOME (PdfCos.Int 420) => true
                      | _ => false)
      val () = check ("lookup wrong gen returns NONE",
                      not (Option.isSome (PdfCos.lookup (st0, {objNum = 42, gen = 1}))))
      val st1 = PdfCos.remove (st0, {objNum = 42, gen = 0})
      val () = check ("remove deletes entry",
                      not (Option.isSome (PdfCos.lookup (st1, {objNum = 42, gen = 0})))
                      andalso List.length (PdfCos.objectRefs st1) = 149)
      val (st2, rNew) = PdfCos.alloc (st1, PdfCos.Name "Fresh")
      val () = check ("alloc uses fresh objNum 151", #objNum rNew = 151 andalso #gen rNew = 0)

      (* Missing ref resolves to Null per ISO 32000-2 section 7.3.10 *)
      val () = check ("missing ref resolves to Null",
                      objEqual (PdfCos.resolve (st2, PdfCos.Ref {objNum = 999, gen = 0}), PdfCos.Null))

      (* Chain of length 5 *)
      val cSt =
        let
          val s = PdfCos.update (PdfCos.emptyStore, {objNum = 5, gen = 0}, PdfCos.Int 777)
          val s = PdfCos.update (s, {objNum = 4, gen = 0}, PdfCos.Ref {objNum = 5, gen = 0})
          val s = PdfCos.update (s, {objNum = 3, gen = 0}, PdfCos.Ref {objNum = 4, gen = 0})
          val s = PdfCos.update (s, {objNum = 2, gen = 0}, PdfCos.Ref {objNum = 3, gen = 0})
          val s = PdfCos.update (s, {objNum = 1, gen = 0}, PdfCos.Ref {objNum = 2, gen = 0})
        in s end
      val () = check ("resolveMax 5 resolves 5-hop chain",
                      objEqual (PdfCos.resolveMax 5 (cSt, PdfCos.Ref {objNum = 1, gen = 0}), PdfCos.Int 777))
      val () = expectError ("resolveMax 4 rejects 5-hop chain", PdfCos.CyclicReference,
                            fn () => PdfCos.resolveMax 4 (cSt, PdfCos.Ref {objNum = 1, gen = 0}))
      val () = check ("resolveMax 0 allows direct object",
                      objEqual (PdfCos.resolveMax 0 (cSt, PdfCos.Int 9), PdfCos.Int 9))
      val () = expectError ("resolveMax 0 rejects single Ref", PdfCos.CyclicReference,
                            fn () => PdfCos.resolveMax 0 (cSt, PdfCos.Ref {objNum = 5, gen = 0}))

      (* Self-cycle and 3-cycle *)
      val selfCycle = PdfCos.update (PdfCos.emptyStore, {objNum = 1, gen = 0}, PdfCos.Ref {objNum = 1, gen = 0})
      val () = expectError ("self-cycle -> CyclicReference", PdfCos.CyclicReference,
                            fn () => PdfCos.resolve (selfCycle, PdfCos.Ref {objNum = 1, gen = 0}))
      val cyc3 =
        let
          val s = PdfCos.update (PdfCos.emptyStore, {objNum = 1, gen = 0}, PdfCos.Ref {objNum = 2, gen = 0})
          val s = PdfCos.update (s, {objNum = 2, gen = 0}, PdfCos.Ref {objNum = 3, gen = 0})
        in PdfCos.update (s, {objNum = 3, gen = 0}, PdfCos.Ref {objNum = 1, gen = 0}) end
      val () = expectError ("3-cycle -> CyclicReference", PdfCos.CyclicReference,
                            fn () => PdfCos.resolve (cyc3, PdfCos.Ref {objNum = 1, gen = 0}))

      (* Dict and accessors *)
      val d0 = [("A", PdfCos.Int 1), ("B", PdfCos.Real 2.5)]
      val d1 = PdfCos.dictSet (d0, "A", PdfCos.Int 10)
      val d2 = PdfCos.dictSet (d1, "C", PdfCos.Name "Ok")
      val d3 = PdfCos.dictRemove (d2, "B")
      val () = check ("dictSet replaces in place",
                      case PdfCos.dictGet (d3, "A") of SOME (PdfCos.Int 10) => true | _ => false)
      val () = check ("dictRemove removes key", not (Option.isSome (PdfCos.dictGet (d3, "B"))))
      val () = check ("asInt/asReal/asName/asStr/asArray/asDict",
                      PdfCos.asInt (PdfCos.Int 3) = SOME 3
                      andalso (case PdfCos.asReal (PdfCos.Int 3) of SOME r => Real.== (r, 3.0) | NONE => false)
                      andalso (case PdfCos.asReal (PdfCos.Real 1.5) of SOME r => Real.== (r, 1.5) | NONE => false)
                      andalso PdfCos.asName (PdfCos.Name "X") = SOME "X"
                      andalso PdfCos.asStr (PdfCos.Str (Byte.stringToBytes "ab")) = SOME (Byte.stringToBytes "ab")
                      andalso Option.isSome (PdfCos.asArray (PdfCos.Array (Vector.fromList [])))
                      andalso Option.isSome (PdfCos.asDict (PdfCos.Dict d3)))

      (* Deep nesting bomb guard *)
      val deep = CharVector.tabulate (200, fn _ => #"[") ^ CharVector.tabulate (200, fn _ => #"]")
      val () = expectError ("nesting depth > 128 -> LimitExceeded", PdfCos.LimitExceeded,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes deep))
    in () end

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun lawCosRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (~100000, 100000),
                            Gen.intRange (~500000, 500000),
                            Gen.intRange (0, 10000))
      fun show (i, rScaled, seed) =
        "i=" ^ Int.toString i ^ " rScaled=" ^ Int.toString rScaled ^ " seed=" ^ Int.toString seed
    in
      runProp ("cos-object-roundtrip", 150,
        Prop.forAllGen (gen, show) (fn (i, rScaled, seed) =>
          let
            val r = Real.fromInt rScaled / 1000.0
            val rTxt = PdfCos.formatReal r
            val strBytes = Word8Vector.tabulate ((seed mod 25) + 1, fn k =>
              Word8.fromInt ((seed * 31 + k * 73) mod 256))
            val nmBytes = Byte.bytesToString (Word8Vector.tabulate ((seed mod 12) + 1, fn k =>
              Word8.fromInt ((seed * 19 + k * 47 + 1) mod 255 + 1)))
            val rawStream = Word8Vector.tabulate ((seed mod 32) + 1, fn k =>
              Word8.fromInt ((seed * 13 + k * 97) mod 256))
            val complexObj = PdfCos.Dict [
              ("Null", PdfCos.Null),
              ("Flag", PdfCos.Bool (seed mod 2 = 0)),
              ("Num", PdfCos.Int i),
              ("Real", PdfCos.Real r),
              ("Str", PdfCos.Str strBytes),
              ("Nm", PdfCos.Name nmBytes),
              ("Ref", PdfCos.Ref {objNum = (seed mod 500) + 1, gen = seed mod 3}),
              ("Arr", PdfCos.Array (Vector.fromList [
                PdfCos.Int (i - 1), PdfCos.Real (~r), PdfCos.Str strBytes, PdfCos.Name nmBytes
              ]))
            ]
            val ser = PdfCos.serializeObject complexObj
            val parsed = PdfCos.parseSingleObject ser
            val stmObj = PdfCos.Stream {
              dict = [("Length", PdfCos.Int (Word8Vector.length rawStream)), ("Tag", PdfCos.Int i)],
              rawData = rawStream
            }
            val parsedStm = PdfCos.parseSingleObject (PdfCos.serializeObject stmObj)
          in
            Prop.holds (
              not (hasBadRealChars rTxt)
              andalso rTxt <> "-0"
              andalso objEqual (parsed, complexObj)
              andalso objEqual (parsedStm, stmObj))
          end))
    end

  fun testAuditHardening () =
    let
      (* 1. Huge stream /Length near Int.maxInt must not raise Overflow *)
      val hugeLen =
        case Int.maxInt of
          SOME m => Int.toString m
        | NONE => "1073741823"
      val hugeStream =
        Byte.stringToBytes ("<< /Length " ^ hugeLen ^ " >>\nstream\nabc\nendstream")
      val () = expectError ("stream /Length = Int.maxInt -> TruncatedData (no Overflow)",
                            PdfCos.TruncatedData,
                            fn () => PdfCos.parseSingleObject hugeStream)

      (* 2. Strict PDF number syntax rejects scientific notation & malformed decimals *)
      val () = expectError ("1.e5 rejected", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "1.e5"))
      val () = expectError ("1E5 rejected", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "1E5"))
      val () = expectError ("-. rejected", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "-."))
      val () = expectError ("1.2.3 rejected", PdfCos.SyntaxError,
                            fn () => PdfCos.parseSingleObject (Byte.stringToBytes "1.2.3"))

      (* 3. Large dictionary with duplicate keys parses in O(N log N) preserving last-wins *)
      val entriesStr =
        String.concat (List.tabulate (1500, fn i => "/K" ^ Int.toString i ^ " " ^ Int.toString i ^ " "))
        ^ "/K0 9999 /K1499 8888"
      val bigDictObj = PdfCos.parseSingleObject (Byte.stringToBytes ("<<" ^ entriesStr ^ ">>"))
      val () = check ("1500-key dict last-wins deduplication accurate",
                      case bigDictObj of
                        PdfCos.Dict d =>
                          List.length d = 1500
                          andalso PdfCos.asInt (valOf (PdfCos.dictGet (d, "K0"))) = SOME 9999
                          andalso PdfCos.asInt (valOf (PdfCos.dictGet (d, "K1499"))) = SOME 8888
                          andalso PdfCos.asInt (valOf (PdfCos.dictGet (d, "K500"))) = SOME 500
                      | _ => false)
    in () end

  val tests =
    Test.describe "pdf/cos"
      [Test.it "formatReal-edge-cases" testFormatReal,
       Test.it "numbers-comments-lookahead" testNumbersAndComments,
       Test.it "names-hex-escapes" testNames,
       Test.it "literal-and-hex-strings" testLiteralAndHexStrings,
       Test.it "text-string-codecs" testTextStringCodecs,
       Test.it "store-and-cycle-safe-resolution" testStoreAndResolution,
       Test.it "audit-hardening" testAuditHardening,
       Test.it "law-cos-roundtrip" lawCosRoundTrip]
end

structure PdfCosTestsMain =
  Main (struct val name = "pdf/cos" val tests = PdfCosTests.tests end)
val () = PdfCosTestsMain.main ()
