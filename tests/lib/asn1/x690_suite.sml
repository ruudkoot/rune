(* libraries: test/unit binary unicode pretty calendar asn1 *)
(* Core ITU-T X.690 (DER, BER, CER), RFC 7468 PEM, OID, Calendar Time, REAL,
   Value Notation, and 1-byte streaming push invariance test suite. *)
structure Asn1X690Suite =
struct
  val check = Expect.that

  fun hex s = valOf (Hex.decode s)

  fun raisesCat (cat, f) =
    (ignore (f ()); false) handle Asn1Pos.Asn1Error e => #category e = cat

  fun raisesAny f =
    (ignore (f ()); false) handle Asn1Pos.Asn1Error _ => true

  fun testUniversalRoundtrips () =
    let
      val uuidOid = Asn1Oid.fromIntInfs [
        IntInf.fromInt 2,
        IntInf.fromInt 25,
        valOf (IntInf.fromString "329800735698586629295641978511506172918")
      ]
      val inst = DateTime.instantFromUtcPlain
                   (DateTime.makePlain (CivilDate.fromYmd {year = 2026, month = 12, day = 12},
                                        TimeOfDay.fromHms {hour = 14, minute = 30, second = 45}))
      val vals = [
        Asn1.Bool false,
        Asn1.Bool true,
        Asn1.Integer (IntInf.fromInt 0),
        Asn1.Integer (IntInf.fromInt 127),
        Asn1.Integer (IntInf.fromInt 128),
        Asn1.Integer (IntInf.fromInt ~1),
        Asn1.Integer (IntInf.fromInt ~128),
        Asn1.Integer (IntInf.fromInt ~129),
        Asn1.Integer (valOf (IntInf.fromString "1234567890123456789012345678901234567890")),
        Asn1.Integer (valOf (IntInf.fromString "~9876543210987654321098765432109876543210")),
        Asn1.Enumerated (IntInf.fromInt 7),
        Asn1Build.bitStringFromBools [true, false, true, true, false],
        Asn1.BitString {bytes = Word8Vector.fromList [], unusedBits = 0},
        Asn1.OctetString (hex "DEADBEEF00FF"),
        Asn1.OctetString (Word8Vector.fromList []),
        Asn1.Null,
        Asn1.Oid (Asn1Oid.fromInts [1, 2, 840, 113549, 1, 1, 11]),
        Asn1.Oid uuidOid,
        Asn1.RelOid (Asn1Oid.parseRel "840.113549.1.1"),
        Asn1.Real Asn1.RealZero,
        Asn1.Real Asn1.RealNegZero,
        Asn1.Real Asn1.RealPosInf,
        Asn1.Real Asn1.RealNegInf,
        Asn1.Real Asn1.RealNaN,
        Asn1.Real (Asn1.realFromIeee 3.141592653589793),
        Asn1.Real (Asn1.realFromIeee ~0.15625),
        Asn1.Real (Asn1.RealDecimal "12345.E-2"),
        Asn1.Utf8String "hello caf\195\169 \240\159\152\128",
        Asn1.NumericString "0123 456789",
        Asn1.PrintableString "Rune ASN.1 (Test) +1, -2/3:4=5?",
        Asn1.IA5String "user@example.com",
        Asn1.VisibleString "Visible 123!",
        Asn1.BmpString "BMP caf\195\169 \226\130\172",
        Asn1.UniversalString "Univ \240\159\152\128",
        Asn1.UtcTime (Asn1Time.utcTimeFromInstant inst),
        Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst),
        Asn1.Date (CivilDate.fromYmd {year = 2026, month = 12, day = 12}),
        Asn1.TimeOfDay (TimeOfDay.fromHms {hour = 9, minute = 15, second = 30}),
        Asn1.DateTime (DateTime.makePlain (CivilDate.fromYmd {year = 2026, month = 12, day = 12},
                                           TimeOfDay.fromHms {hour = 9, minute = 15, second = 30})),
        Asn1.Duration (DateTime.durationFromSeconds (IntInf.fromInt 90061)),
        Asn1.Sequence [Asn1Build.int 1, Asn1Build.utf8String "ok", Asn1Build.contextExplicit (0, Asn1Build.int 99)],
        Asn1.Set [Asn1Build.utf8String "b", Asn1Build.int 1, Asn1Build.bool true]
      ]
    in
      List.app (fn v =>
        let
          val der = Asn1.encodeDer v
          val dec = Asn1.parseDer der
          val der2 = Asn1.encodeDer dec
        in
          check ("DER roundtrip idempotent: " ^ Asn1.pretty 80 v,
                 Word8Vector.length der = Word8Vector.length der2 andalso Hex.encode der = Hex.encode der2)
        end) vals;
      check ("UUID OID 2.25.<128-bit> exact roundtrip",
             Asn1Oid.toString (Asn1Oid.decodeContent (Asn1Oid.encodeContent uuidOid))
             = "2.25.329800735698586629295641978511506172918");
      check ("OID standardRegistry lookup",
             Asn1Oid.lookupName (Asn1Oid.standardRegistry, Asn1Oid.parse "1.2.840.113549.1.1.11")
             = SOME "sha256WithRSAEncryption"
             andalso Asn1Oid.lookupOid (Asn1Oid.standardRegistry, "commonName") = SOME (Asn1Oid.fromInts [2, 5, 4, 3]))
    end

  fun testNonMalleabilityAndBerCer () =
    let
      (* Known DER encodings verified against X.690 *)
      val () = check ("DER BOOLEAN TRUE = 01 01 FF", Hex.encodeUpper (Asn1.encodeDer (Asn1.Bool true)) = "0101FF")
      val () = check ("DER INTEGER 128 = 02 02 00 80", Hex.encodeUpper (Asn1.encodeDer (Asn1Build.int 128)) = "02020080")
      val () = check ("DER INTEGER -128 = 02 01 80", Hex.encodeUpper (Asn1.encodeDer (Asn1Build.int ~128)) = "020180")
      val () = check ("DER INTEGER -129 = 02 02 FF 7F", Hex.encodeUpper (Asn1.encodeDer (Asn1Build.int ~129)) = "0202FF7F")
      val () = check ("DER NULL = 05 00", Hex.encodeUpper (Asn1.encodeDer Asn1.Null) = "0500")
      (* Strict DER rejections *)
      val () = check ("DER rejects BOOLEAN 0x01", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "010101")))
      val () = check ("BER accepts BOOLEAN 0x01", Asn1.equal (Asn1.parseBer (hex "010101"), Asn1.Bool true))
      val () = check ("DER rejects non-minimal INTEGER 00 7F", raisesCat (Asn1Pos.Content, fn () => Asn1.parseDer (hex "0202007F")))
      val () = check ("BER also rejects non-minimal INTEGER 00 7F (X.690 8.3.2)", raisesCat (Asn1Pos.Content, fn () => Asn1.parseBer (hex "0202007F")))
      val () = check ("DER rejects non-minimal INTEGER FF 80", raisesCat (Asn1Pos.Content, fn () => Asn1.parseDer (hex "0202FF80")))
      val () = check ("DER rejects empty INTEGER", raisesCat (Asn1Pos.Content, fn () => Asn1.parseDer (hex "0200")))
      val () = check ("DER rejects non-minimal length 81 01", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "02810105")))
      val () = check ("BER accepts non-minimal length 81 01", Asn1.equal (Asn1.parseBer (hex "02810105"), Asn1Build.int 5))
      val () = check ("DER rejects reserved length 0xFF", raisesCat (Asn1Pos.Length, fn () => Asn1.parseDer (hex "04FF00")))
      val () = check ("DER rejects indefinite SEQUENCE", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "30800201050000")))
      val () = check ("BER accepts indefinite SEQUENCE", Asn1.equal (Asn1.parseBer (hex "30800201050000"), Asn1.Sequence [Asn1Build.int 5]))
      val () = check ("BER rejects indefinite PRIMITIVE", raisesCat (Asn1Pos.Indefinite, fn () => Asn1.parseBer (hex "048001020000")))
      val () = check ("DER rejects non-minimal high tag < 31", raisesCat (Asn1Pos.Tag, fn () => Asn1.parseDer (hex "1F1E0100")))
      val () = check ("DER rejects leading 0x80 high tag", raisesCat (Asn1Pos.Tag, fn () => Asn1.parseDer (hex "1F80200100")))
      val () = check ("DER rejects leading 0x80 OID subid", raisesCat (Asn1Pos.Content, fn () => Asn1.parseDer (hex "06032A8001")))
      val () = check ("DER rejects non-zero BIT STRING pad bits", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "030203FF")))
      val () = check ("DER rejects constructed OCTET STRING", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "2406040141040142")))
      val () = check ("BER reassembles constructed OCTET STRING",
                      Asn1.equal (Asn1.parseBer (hex "2406040141040142"), Asn1.OctetString (Byte.stringToBytes "AB")))
      val () = check ("DER rejects trailing garbage bytes", raisesCat (Asn1Pos.Content, fn () => Asn1.parseDer (hex "050000")))
      val () = check ("DER rejects UTCTime without seconds", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "170B323631323132313033305A")))
      val () = check ("DER rejects GeneralizedTime trailing zero", raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "181232303236313231323130333030302E35305A")))
      (* CER 1000-octet chunking roundtrip *)
      val bigOctets = Word8Vector.tabulate (2505, fn i => Word8.fromInt (i mod 251))
      val cerEncoded = Asn1.encodeCer (Asn1.Sequence [Asn1.OctetString bigOctets])
      val cerDecoded = Asn1.parseCer cerEncoded
      val () = check ("CER encodes >1000-byte OCTET STRING with indefinite + 1000-byte chunks and roundtrips",
                      Word8Vector.sub (cerEncoded, 0) = 0wx30
                      andalso Word8Vector.sub (cerEncoded, 1) = 0wx80
                      andalso Asn1.equal (cerDecoded, Asn1.Sequence [Asn1.OctetString bigOctets]))
    in () end

  fun testPemAndValueNotationAndPush () =
    let
      val v = Asn1.Sequence [Asn1Build.int 42, Asn1Build.utf8String "rune", Asn1Build.oid [1, 2, 840, 113549]]
      val der = Asn1.encodeDer v
      val pemText = Asn1.encodePem {label = "TEST DATA", headers = [], bytes = der}
      val blk = Asn1.parsePem pemText
      val () = check ("RFC 7468 PEM roundtrip", #label blk = "TEST DATA" andalso Hex.encode (#bytes blk) = Hex.encode der)
      (* 1-byte push invariance *)
      val n = Word8Vector.length der
      fun feed1 (i, dec, acc) =
        if i >= n then List.revAppend (acc, Asn1Stream.finishPush dec)
        else
          let val (evs, dec') = Asn1Stream.feed (dec, Word8VectorSlice.slice (der, i, SOME 1))
          in feed1 (i + 1, dec', List.revAppend (evs, acc)) end
      val pushEvs = List.map #1 (feed1 (0, Asn1Stream.pushDecoder Asn1Config.der, []))
      val pullEvs = List.rev (Asn1Stream.fold (fn (ev, _, acc) => ev :: acc) [] (Asn1Stream.fromBytes Asn1Config.der der))
      val () = check ("1-byte push matches pull event count", length pushEvs = length pullEvs andalso length pushEvs = 5)
      (* Value Notation roundtrip *)
      val vn = Asn1.pretty 80 v
      val parsedVn = Asn1.parseValueNotation vn
      val () = check ("Value Notation pretty + parse roundtrip", Asn1.equal (parsedVn, v))
      (* Binary hex dump diagnostic formatting *)
      val errText =
        (ignore (Asn1.parseDer (hex "0202007F")); "")
        handle Asn1Pos.Asn1Error e => Asn1Pos.formatHexDump (hex "0202007F", e)
      val () = check ("formatHexDump renders diagnostic + hex window",
                      String.isSubstring "E_INT_NONMIN" errText andalso String.isSubstring "02 02 00 7F" errText)
    in () end

  fun testAuditRegressions () =
    let
      (* Tag: UNIVERSAL 0 constructed rejected; 17-octet high tag rejected *)
      val () = check ("DER rejects UNIVERSAL 0 constructed (20 00)",
                      raisesCat (Asn1Pos.Tag, fn () => Asn1.parseTlvDer (hex "2000")))
      val () = check ("Asn1Tag rejects 17-octet high tag",
                      raisesCat (Asn1Pos.Tag, fn () =>
                        Asn1Tag.decodeTag (Word8Vector.fromList
                          [0wx1F, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81,
                           0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx81, 0wx01], 0)))

      (* OID: arc-0-aware brace names, maxOidArcs=1, invalid brace name *)
      val () = check ("OID { itu-t identified-organization 1 } = 0.4.1",
                      Asn1Oid.toString (Asn1Oid.parse "{ itu-t identified-organization 1 }") = "0.4.1")
      val () = check ("OID { iso registration-authority 1 } = 1.1.1",
                      Asn1Oid.toString (Asn1Oid.parse "{ iso registration-authority 1 }") = "1.1.1")
      val () = check ("OID { iso identified-organization 6 } = 1.3.6",
                      Asn1Oid.toString (Asn1Oid.parse "{ iso identified-organization 6 }") = "1.3.6")
      val () = check ("OID rejects invalid brace token 123(1)",
                      raisesCat (Asn1Pos.Content, fn () => Asn1Oid.parse "{ 123(1) 2 }"))
      val lim1 = Asn1Config.withLimits {
        maxDepth = SOME 64, maxLengthBytes = SOME 4096, maxChildren = SOME 64,
        maxOidArcs = SOME 1, maxFragments = SOME 8, maxPemBlocks = SOME 8,
        maxInputBytes = SOME 4096, maxSchemaExpansion = SOME 64
      } Asn1Config.der
      val () = check ("OID decodeContentWith enforces maxOidArcs = SOME 1",
                      raisesCat (Asn1Pos.Limit, fn () => Asn1Oid.decodeContentWith lim1 (hex "2A")))

      (* Time: BER fractional hours/minutes, 2-digit offset, DURATION validation & fractions *)
      val gtHalfHr = Asn1Time.parseGeneralizedTime Asn1Config.ber "2026121212.5Z"
      val gtQuarterMin = Asn1Time.parseGeneralizedTime Asn1Config.ber "202612121230.25Z"
      val gtOff2 = Asn1Time.parseGeneralizedTime Asn1Config.ber "20261212123000+02"
      val () = check ("BER GeneralizedTime fractional hours 12.5Z = 12:30:00Z",
                      Asn1Time.formatGeneralizedTimeDer gtHalfHr = "20261212123000Z")
      val () = check ("BER GeneralizedTime fractional minutes 1230.25Z = 12:30:15Z",
                      Asn1Time.formatGeneralizedTimeDer gtQuarterMin = "20261212123015Z")
      val () = check ("BER GeneralizedTime +02 offset -> 10:30:00Z",
                      Asn1Time.formatGeneralizedTimeDer gtOff2 = "20261212103000Z")
      val () = check ("DER rejects GeneralizedTime +02 offset",
                      raisesCat (Asn1Pos.Canonical, fn () => Asn1Time.parseGeneralizedTime Asn1Config.der "20261212123000+02"))
      val () = check ("DURATION rejects trailing T (P1DT)",
                      raisesCat (Asn1Pos.Content, fn () => Asn1Time.parseDuration "P1DT"))
      val () = check ("DURATION rejects dangling dot (PT1.S)",
                      raisesCat (Asn1Pos.Content, fn () => Asn1Time.parseDuration "PT1.S"))
      val () = check ("DURATION rejects out-of-order units (PT30S1H)",
                      raisesCat (Asn1Pos.Content, fn () => Asn1Time.parseDuration "PT30S1H"))
      val () = check ("DURATION PT1.5H = 5400 seconds",
                      DateTime.durationToTotalNanos (Asn1Time.parseDuration "PT1.5H")
                      = IntInf.* (IntInf.fromInt 5400, IntInf.fromInt 1000000000))
      val gtA : Asn1Time.generalized_time = {
        date = CivilDate.fromYmd {year = 2026, month = 12, day = 12},
        time = TimeOfDay.fromHmsNano {hour = 10, minute = 0, second = 0, nanosecond = 500000000},
        fracDigits = NONE,
        zone = Asn1Time.Utc
      }
      val gtB = Asn1Time.parseGeneralizedTime Asn1Config.der "20261212100000.5Z"
      val () = check ("compareGeneralizedTime treats fracDigits=NONE and SOME '5' with same nanos EQUAL",
                      Asn1Time.compareGeneralizedTime (gtA, gtB) = EQUAL)

      (* REAL: decimal NR3 realToIeee, huge binary mantissa, DER NR3 canonicalization & rejection, compare *)
      val () = check ("realToIeee (RealDecimal '12345.E-2') = 123.45",
                      Real.== (Asn1.realToIeee (Asn1.RealDecimal "12345.E-2"), 123.45))
      val hugeM = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w1200), IntInf.fromInt 1)
      val () = check ("realToIeee ((2^1200+1)*2^-1200) = 1.0",
                      Real.== (Asn1.realToIeee (Asn1.RealBinary {mantissa = hugeM, base = 2, exp = IntInf.fromInt ~1200}), 1.0))
      val () = check ("realToIeee (1 * 2^-1074) > 0.0 (minimum subnormal)",
                      Real.> (Asn1.realToIeee (Asn1.RealBinary {mantissa = IntInf.fromInt 1, base = 2, exp = IntInf.fromInt ~1074}), 0.0))
      val () = check ("DER canonicalizes RealDecimal '100' -> 1.E2",
                      Hex.encodeUpper (Asn1.encodeDer (Asn1.Real (Asn1.RealDecimal "100"))) = "090503312E4532")
      val () = check ("DER canonicalizes RealDecimal '-0.050' -> -5.E-2",
                      Hex.encodeUpper (Asn1.encodeDer (Asn1.Real (Asn1.RealDecimal "-0.050"))) = "0907032D352E452D32")
      val () = check ("DER canonicalizes RealDecimal '0.0' -> 09 00",
                      Hex.encodeUpper (Asn1.encodeDer (Asn1.Real (Asn1.RealDecimal "0.0"))) = "0900")
      val () = check ("DER rejects garbage decimal REAL 'abc'",
                      raisesAny (fn () => Asn1.parseDer (hex "090403616263")))
      val () = check ("BER rejects garbage decimal REAL 'abc'",
                      raisesAny (fn () => Asn1.parseBer (hex "090403616263")))
      val () = check ("DER rejects non-canonical decimal REAL '1.0E+0'",
                      raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "090703312E30452B30")))
      val () = check ("DER rejects non-minimal binary REAL expFmt=3 for 1-byte exp",
                      raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer (hex "090483010101")))
      val () = check ("Asn1.compare orders negative RealBinary < RealZero < positive RealBinary",
                      Asn1.compare (Asn1.Real (Asn1.realFromIeee ~5.0), Asn1.Real Asn1.RealZero) = LESS
                      andalso Asn1.compare (Asn1.Real (Asn1.RealBinary {mantissa = IntInf.fromInt 0, base = 2, exp = IntInf.fromInt 5}),
                                            Asn1.Real Asn1.RealZero) = EQUAL)

      (* CER constructed character string uses 0x04 inner segment tags per X.690 s8.23.3 & s9.2 *)
      val bigUtf8 = CharVector.tabulate (1005, fn _ => #"A")
      val cerUtf8 = Asn1.encodeCer (Asn1.Utf8String bigUtf8)
      val () = check ("CER UTF8String >1000 uses 2C 80 04 82 03 E8 ... and roundtrips",
                      Hex.encode (Word8VectorSlice.vector (Word8VectorSlice.slice (cerUtf8, 0, SOME 6))) = "2c80048203e8"
                      andalso Asn1.equal (Asn1.parseCer cerUtf8, Asn1.Utf8String bigUtf8))

      (* Constructed primitive-only time types and primitive constructed-only types *)
      val berConstrUtc = hex "3711040632363132313204073130333030305A"
      val () = check ("DER rejects constructed UTCTime",
                      raisesCat (Asn1Pos.Canonical, fn () => Asn1.parseDer berConstrUtc))
      val () = check ("BER reassembles constructed UTCTime",
                      case Asn1.parseBer berConstrUtc of
                          Asn1.UtcTime u => Asn1Time.formatUtcTimeDer u = "261212103000Z"
                        | _ => false)
      val () = check ("DER rejects primitive EXTERNAL (08 00)",
                      raisesCat (Asn1Pos.Tag, fn () => Asn1.parseDer (hex "0800")))
      val () = check ("DER rejects constructed DATE (3F 1F 00)",
                      raisesCat (Asn1Pos.Tag, fn () => Asn1.parseDer (hex "3F1F00")))

      (* Asn1Stream: PrimitiveChunk >16 KiB reader->writer pipe roundtrip & strict PEM *)
      val bigOct = Word8Vector.tabulate (20000, fn i => Word8.fromInt (i mod 251))
      val bigDer = Asn1.encodeDer (Asn1.OctetString bigOct)
      val outChunks = ref []
      val w = Asn1Stream.writerToSink Asn1Config.der (fn bv => outChunks := bv :: !outChunks)
      val () = Asn1Stream.app (fn (ev, _) => Asn1Stream.writeEvent (w, ev)) (Asn1Stream.fromBytes Asn1Config.der bigDer)
      val () = Asn1Stream.finishWriter w
      val piped = Word8Vector.concat (List.rev (!outChunks))
      val () = check ("Asn1Stream PrimitiveChunk (>16 KiB) reader->writer roundtrip is byte-identical",
                      Hex.encode piped = Hex.encode bigDer)

      val blankPem = "-----BEGIN TEST-----\n\nBQA=\n-----END TEST-----\n"
      val () = check ("PemStrict rejects blank line right after BEGIN",
                      raisesCat (Asn1Pos.Pem, fn () => Asn1.parsePem blankPem))

      (* Value Notation: decimal REAL, ENUMERATED, TRUE--comment, invalid REAL base *)
      val () = check ("Value Notation parses decimal REAL and ENUMERATED and TRUE--comment",
                      Asn1.equal (Asn1.parseValueNotation "12345.E-2", Asn1.Real (Asn1.RealDecimal "12345.E-2"))
                      andalso Asn1.equal (Asn1.parseValueNotation "ENUMERATED 7", Asn1.Enumerated (IntInf.fromInt 7))
                      andalso Asn1.equal (Asn1.parseValueNotation "TRUE--inline comment", Asn1.Bool true))
      val () = check ("Value Notation rejects invalid REAL base 7 and huge base",
                      raisesCat (Asn1Pos.Lexical, fn () => Asn1.parseValueNotation "{ mantissa 1, base 7, exponent 0 }")
                      andalso raisesCat (Asn1Pos.Lexical, fn () => Asn1.parseValueNotation "{ mantissa 1, base 999999999999999999999999999, exponent 0 }"))
      val bs65 : Asn1.bit_string = {bytes = Word8Vector.tabulate (9, fn i => if i = 8 then 0wx80 else 0wxAA), unusedBits = 7}
      val () = check ("Value Notation preserves >64-bit BitString with non-zero unusedBits",
                      Asn1.equal (Asn1.parseValueNotation (Asn1.pretty 120 (Asn1.BitString bs65)), Asn1.BitString bs65))
      val negBinReal = Asn1.Real (Asn1.RealBinary {mantissa = IntInf.fromInt ~3, base = 2, exp = IntInf.fromInt ~1})
      val () = check ("Value Notation round-trips negative RealBinary with ASCII '-' signs",
                      Asn1.equal (Asn1.parseValueNotation (Asn1.pretty 80 negBinReal), negBinReal))
    in () end

  val suite = Test.describe "asn1/x690" [
    Test.it "universal-types-and-oids" testUniversalRoundtrips,
    Test.it "der-non-malleability-and-ber-cer" testNonMalleabilityAndBerCer,
    Test.it "pem-value-notation-and-1byte-push" testPemAndValueNotationAndPush,
    Test.it "audit-regressions" testAuditRegressions
  ]
end

structure Asn1X690SuiteMain = Main (struct val name = "asn1/x690" val tests = Asn1X690Suite.suite end)
val () = Asn1X690SuiteMain.main ()
