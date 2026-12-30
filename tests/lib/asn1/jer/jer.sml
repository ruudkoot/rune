(* libraries: test/unit binary unicode json calendar asn1 asn1/jer *)
(* Conformance, edge-case, and security regression tests for lib/asn1/jer
   (ITU-T X.697 JSON Encoding Rules). *)
structure Asn1JerTest =
struct
  val check = Expect.that

  fun raisesAsn1 f =
    (ignore (f ()); false)
    handle Asn1Pos.Asn1Error _ => true

  fun raisesCat (cat : Asn1Pos.error_category, f : unit -> 'a) =
    (ignore (f ()); false)
    handle Asn1Pos.Asn1Error e => #category e = cat

  val fullSchema =
    Asn1Schema.compileString Asn1Config.der (
      "JerSuite DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
      "  Color ::= ENUMERATED { red(0), green(1), blue(2) }\n" ^
      "  ExtColor ::= ENUMERATED { red(0), green(1), ..., yellow(2) }\n" ^
      "  FixBits ::= BIT STRING (SIZE (5))\n" ^
      "  VarBits ::= BIT STRING\n" ^
      "  TaggedFixBits ::= [1] FixBits\n" ^
      "  NullT ::= NULL\n" ^
      "  IntT ::= INTEGER\n" ^
      "  RealT ::= REAL\n" ^
      "  TimeT ::= TIME\n" ^
      "  OidT ::= OBJECT IDENTIFIER\n" ^
      "  RelOidT ::= RELATIVE-OID\n" ^
      "  OctT ::= OCTET STRING\n" ^
      "  OpenT ::= ANY\n" ^
      "  ChoiceT ::= CHOICE { a INTEGER, b UTF8String }\n" ^
      "  SelT ::= a < ChoiceT\n" ^
      "  StrictRec ::= SEQUENCE {\n" ^
      "    id   INTEGER,\n" ^
      "    tag  IA5String DEFAULT \"def\",\n" ^
      "    col  Color DEFAULT green,\n" ^
      "    opt  BOOLEAN OPTIONAL\n" ^
      "  }\n" ^
      "  ExtGrpRec ::= SEQUENCE {\n" ^
      "    base INTEGER,\n" ^
      "    ...,\n" ^
      "    [[ g1 INTEGER, g2 BOOLEAN OPTIONAL ]]\n" ^
      "  }\n" ^
      "  SetRec ::= SET {\n" ^
      "    x INTEGER,\n" ^
      "    y BOOLEAN\n" ^
      "  }\n" ^
      "  Node ::= SEQUENCE {\n" ^
      "    v    INTEGER,\n" ^
      "    next Node OPTIONAL\n" ^
      "  }\n" ^
      "END\n"
    )

  fun tgt nm = {schema = fullSchema, typeName = nm}
  fun decStr nm s = Asn1Jer.decode (tgt nm) (Byte.stringToBytes s)
  fun encStr nm v = Byte.bytesToString (Asn1Jer.encode (tgt nm) v)

  fun testPrimitivesAndBitStrings () =
    let
      val fbOk = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wxA8], unusedBits = 3}
      val fbBadPad = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wxA9], unusedBits = 3}
      val fbWrongLen = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wx80], unusedBits = 2}
      val vbEmpty = Asn1Codec.VBitString {bytes = Word8Vector.fromList [], unusedBits = 0}
      val vbFive = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wxA8], unusedBits = 3}
    in
      check ("fixed BIT STRING encodes as hex string and roundtrips",
             encStr "FixBits" fbOk = "\"A8\""
             andalso Asn1Codec.equal (decStr "FixBits" "\"A8\"", fbOk)
             andalso Asn1Codec.equal (decStr "FixBits" "\"a8\"", fbOk));
      check ("tagged fixed BIT STRING uses fixed hex string encoding",
             encStr "TaggedFixBits" fbOk = "\"A8\""
             andalso Asn1Codec.equal (decStr "TaggedFixBits" "\"A8\"", fbOk));
      check ("fixed BIT STRING rejects non-zero trailing unused bits on encode and decode",
             raisesAsn1 (fn () => Asn1Jer.encode (tgt "FixBits") fbBadPad)
             andalso raisesAsn1 (fn () => decStr "FixBits" "\"A9\""));
      check ("fixed BIT STRING rejects wrong bit length on encode and object form on decode",
             raisesAsn1 (fn () => Asn1Jer.encode (tgt "FixBits") fbWrongLen)
             andalso raisesAsn1 (fn () => decStr "FixBits" "{\"value\":\"A8\",\"length\":5}"));
      check ("variable BIT STRING encodes as {value,length} and roundtrips empty & non-empty",
             encStr "VarBits" vbFive = "{\"value\":\"A8\",\"length\":5}"
             andalso Asn1Codec.equal (decStr "VarBits" "{\"value\":\"A8\",\"length\":5}", vbFive)
             andalso encStr "VarBits" vbEmpty = "{\"value\":\"\",\"length\":0}"
             andalso Asn1Codec.equal (decStr "VarBits" "{\"value\":\"\",\"length\":0}", vbEmpty));
      check ("variable BIT STRING rejects plain string, extra keys, non-zero pad, bad length",
             raisesAsn1 (fn () => decStr "VarBits" "\"A8\"")
             andalso raisesAsn1 (fn () => decStr "VarBits" "{\"value\":\"A8\",\"length\":5,\"extra\":1}")
             andalso raisesAsn1 (fn () => decStr "VarBits" "{\"value\":\"A9\",\"length\":5}")
             andalso raisesAsn1 (fn () => decStr "VarBits" "{\"value\":\"A8\",\"length\":-1}")
             andalso raisesAsn1 (fn () => Asn1Jer.fromJson (tgt "VarBits")
                                  (Json.Object [("value", Json.String "A8"), ("length", Json.Number "~5")]))
             andalso raisesAsn1 (fn () => decStr "VarBits" "{\"value\":\"A8\",\"length\":9}"));
      check ("NULL requires VNull on encode and rejects non-null JSON on decode",
             encStr "NullT" Asn1Codec.VNull = "null"
             andalso Asn1Codec.equal (decStr "NullT" "null", Asn1Codec.VNull)
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "NullT") (Asn1Codec.VInt (IntInf.fromInt 0)))
             andalso raisesAsn1 (fn () => decStr "NullT" "0"));
      check ("ENUMERATED validates identifiers, name/value consistency, and extensibility",
             encStr "Color" (Asn1Codec.VEnum {name = SOME "green", value = IntInf.fromInt 1}) = "\"green\""
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "Color")
                                  (Asn1Codec.VEnum {name = SOME "green", value = IntInf.fromInt 2}))
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "Color")
                                  (Asn1Codec.VEnum {name = NONE, value = IntInf.fromInt 99}))
             andalso raisesAsn1 (fn () => decStr "Color" "1")
             andalso raisesAsn1 (fn () => decStr "ExtColor" "1")
             andalso Asn1Codec.equal (decStr "ExtColor" "99",
                                      Asn1Codec.VEnum {name = NONE, value = IntInf.fromInt 99}));
      check ("TIME and selection type roundtrip cleanly",
             encStr "TimeT" (Asn1Codec.VString "2026-12-28") = "\"2026-12-28\""
             andalso Asn1Codec.equal (decStr "TimeT" "\"2026-12-28\"", Asn1Codec.VString "2026-12-28")
             andalso encStr "SelT" (Asn1Codec.VInt (IntInf.fromInt 77)) = "77"
             andalso Asn1Codec.equal (decStr "SelT" "77", Asn1Codec.VInt (IntInf.fromInt 77)));
      check ("OPEN TYPE rejects invalid hex on decode and non-VOpen on encode",
             Asn1Codec.equal (decStr "OpenT" "\"DEADBEEF\"",
                              Asn1Codec.VOpen {resolved = NONE, raw = valOf (Hex.decode "DEADBEEF")})
             andalso raisesAsn1 (fn () => decStr "OpenT" "\"not-hex!\"")
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "OpenT") Asn1Codec.VNull))
    end

  fun testRealEdgeCases () =
    let
      val big = decStr "RealT" "1e1000"
      val tiny = decStr "RealT" "1e-1000"
      val negZero = decStr "RealT" "-0.00"
      val posZero = decStr "RealT" "0.00e5"
    in
      check ("REAL zero variants map to RealZero / RealNegZero",
             Asn1Codec.equal (posZero, Asn1Codec.VReal Asn1.RealZero)
             andalso Asn1Codec.equal (negZero, Asn1Codec.VReal Asn1.RealNegZero)
             andalso Asn1Codec.equal (decStr "RealT" "\"-0\"", Asn1Codec.VReal Asn1.RealNegZero));
      check ("REAL huge/tiny numbers stay finite RealDecimal instead of becoming INF/0",
             (case big of Asn1Codec.VReal (Asn1.RealDecimal "1e1000") => true | _ => false)
             andalso (case tiny of Asn1Codec.VReal (Asn1.RealDecimal "1e-1000") => true | _ => false));
      check ("REAL rejects invalid numeric strings in fromJson and invalid RealDecimal on encode",
             raisesAsn1 (fn () => Asn1Jer.fromJson (tgt "RealT") (Json.Number "1.5abc"))
             andalso raisesAsn1 (fn () => Asn1Jer.fromJson (tgt "RealT") (Json.Number "01"))
             andalso raisesAsn1 (fn () => Asn1Jer.fromJson (tgt "RealT") (Json.Number "NaN"))
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "RealT") (Asn1Codec.VReal (Asn1.RealDecimal ".")))
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "RealT") (Asn1Codec.VReal (Asn1.RealDecimal "-."))))
    end

  fun testCompositeAndSecurity () =
    let
      val decodedDef = decStr "StrictRec" "{\"id\":42}"
      val expectedDef = Asn1Codec.VSequence {
        fields = [
          ("id", Asn1Codec.VInt (IntInf.fromInt 42)),
          ("tag", Asn1Codec.VString "def"),
          ("col", Asn1Codec.VEnum {name = SOME "green", value = IntInf.fromInt 1})
        ],
        unknownExtensions = []
      }
      val deepJson =
        let
          fun build 0 = Json.Object [("v", Json.int 0)]
            | build k = Json.Object [("v", Json.int k), ("next", build (k - 1))]
        in build 520 end
      val deepVal =
        let
          fun build 0 = Asn1Codec.VSequence {fields = [("v", Asn1Codec.VInt (IntInf.fromInt 0))], unknownExtensions = []}
            | build k = Asn1Codec.VSequence {
                fields = [("v", Asn1Codec.VInt (IntInf.fromInt k)), ("next", build (k - 1))],
                unknownExtensions = []
              }
        in build 520 end
    in
      check ("SEQUENCE fills string & enum DEFAULTs cleanly",
             Asn1Codec.equal (decodedDef, expectedDef));
      check ("non-extensible SEQUENCE rejects unknown member, duplicate key, and missing mandatory field",
             raisesAsn1 (fn () => decStr "StrictRec" "{\"id\":1,\"bogus\":2}")
             andalso raisesAsn1 (fn () => decStr "StrictRec" "{\"id\":1,\"id\":2}")
             andalso raisesAsn1 (fn () => Asn1Jer.fromJson (tgt "StrictRec")
                                  (Json.Object [("id", Json.int 1), ("id", Json.int 2)]))
             andalso raisesAsn1 (fn () => decStr "StrictRec" "{}")
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "StrictRec")
                                  (Asn1Codec.VSequence {fields = [], unknownExtensions = []}))
             andalso raisesAsn1 (fn () => Asn1Jer.encode (tgt "StrictRec")
                                  (Asn1Codec.VSequence {
                                    fields = [("id", Asn1Codec.VInt (IntInf.fromInt 1)),
                                              ("bogus", Asn1Codec.VBool true)],
                                    unknownExtensions = []
                                  })));
      check ("extensible SEQUENCE tolerates unknown extension member and enforces extension-group completeness",
             Asn1Codec.equal (decStr "ExtGrpRec" "{\"base\":1,\"future\":99}",
                              Asn1Codec.VSequence {fields = [("base", Asn1Codec.VInt (IntInf.fromInt 1))],
                                                   unknownExtensions = []})
             andalso Asn1Codec.equal (decStr "ExtGrpRec" "{\"base\":1,\"g1\":10}",
                                      Asn1Codec.VSequence {fields = [("base", Asn1Codec.VInt (IntInf.fromInt 1)),
                                                                     ("g1", Asn1Codec.VInt (IntInf.fromInt 10))],
                                                           unknownExtensions = []})
             andalso raisesAsn1 (fn () => decStr "ExtGrpRec" "{\"base\":1,\"g2\":true}"));
      check ("CHOICE rejects empty and multi-member objects",
             raisesAsn1 (fn () => decStr "ChoiceT" "{}")
             andalso raisesAsn1 (fn () => decStr "ChoiceT" "{\"a\":1,\"b\":\"hi\"}"));
      check ("depth > 512 raises Asn1Pos.Limit on both fromJson and toJson",
             raisesCat (Asn1Pos.Limit, fn () => Asn1Jer.fromJson (tgt "Node") deepJson)
             andalso raisesCat (Asn1Pos.Limit, fn () => Asn1Jer.toJson (tgt "Node") deepVal));
      check ("malformed JSON raises Asn1Pos.Jer",
             raisesCat (Asn1Pos.Jer, fn () => decStr "IntT" "{not json"))
    end

  val suite = Test.describe "asn1/jer" [
    Test.it "primitives-and-bit-strings" testPrimitivesAndBitStrings,
    Test.it "real-edge-cases" testRealEdgeCases,
    Test.it "composite-and-security" testCompositeAndSecurity
  ]
end

structure Asn1JerTestMain = Main (struct val name = "asn1/jer" val tests = Asn1JerTest.suite end)
val () = Asn1JerTestMain.main ()
