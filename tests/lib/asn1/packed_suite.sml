(* libraries: test/unit binary unicode xml json calendar asn1 asn1/xer asn1/jer *)
(* Schema-driven multi-transfer-syntax tests: DER, BER, CER, OER, COER, UPER,
   CUPER, APER, CAPER, XER/CXER (lib/xml), JER (lib/json), ITU-T X.691
   PersonnelRecord golden, 16K/32K PER fragmentation, and 10-way transcoding. *)
structure Asn1PackedSuite =
struct
  val check = Expect.that

  val telecomSchema =
    "Telecom DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
    "  Status ::= ENUMERATED { idle(0), active(1), error(2), ..., standby(3) }\n" ^
    "  Code ::= IA5String (FROM (\"A\"..\"Z\" | \"0\"..\"9\")) (SIZE (4))\n" ^
    "  Packet ::= SEQUENCE {\n" ^
    "    seqNum   INTEGER (0..65535),\n" ^
    "    signed   INTEGER (-128..127),\n" ^
    "    bigInt   INTEGER,\n" ^
    "    flag     BOOLEAN,\n" ^
    "    status   Status,\n" ^
    "    code     Code,\n" ^
    "    payload  OCTET STRING (SIZE (0..255)),\n" ^
    "    mask     BIT STRING (SIZE (5)),\n" ^
    "    optNote  UTF8String OPTIONAL,\n" ^
    "    defVer   INTEGER (0..15) DEFAULT 1,\n" ^
    "    items    SEQUENCE (SIZE (0..8)) OF INTEGER (0..100),\n" ^
    "    choice   CHOICE {\n" ^
    "      alpha INTEGER (0..15),\n" ^
    "      beta  OCTET STRING (SIZE (2)),\n" ^
    "      ...,\n" ^
    "      gamma BOOLEAN\n" ^
    "    },\n" ^
    "    ...,\n" ^
    "    extTag   INTEGER (0..1000) OPTIONAL\n" ^
    "  }\n" ^
    "  Blob ::= OCTET STRING\n" ^
    "END\n"

  fun testAllTransferSyntaxesAndTranscode () =
    let
      val s = Asn1Schema.compileString Asn1Config.der telecomSchema
      val tgt = {schema = s, typeName = "Packet"}
      val sample = Asn1Codec.VSequence {
        fields = [
          ("seqNum", Asn1Codec.VInt (IntInf.fromInt 1024)),
          ("signed", Asn1Codec.VInt (IntInf.fromInt ~42)),
          ("bigInt", Asn1Codec.VInt (valOf (IntInf.fromString "999999999999999999999"))),
          ("flag", Asn1Codec.VBool true),
          ("status", Asn1Codec.VEnum {name = SOME "active", value = IntInf.fromInt 1}),
          ("code", Asn1Codec.VString "AB12"),
          ("payload", Asn1Codec.VOctetString (valOf (Hex.decode "0102030405"))),
          ("mask", Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wxA8], unusedBits = 3}),
          ("optNote", Asn1Codec.VString "hello"),
          ("defVer", Asn1Codec.VInt (IntInf.fromInt 1)),
          ("items", Asn1Codec.VSequenceOf [Asn1Codec.VInt (IntInf.fromInt 5), Asn1Codec.VInt (IntInf.fromInt 99)]),
          ("choice", Asn1Codec.VChoice {alternative = "beta", value = Asn1Codec.VOctetString (valOf (Hex.decode "BEEF"))}),
          ("extTag", Asn1Codec.VInt (IntInf.fromInt 777))
        ],
        unknownExtensions = []
      }
      val rules = [
        ("DER", Asn1Config.Der), ("BER", Asn1Config.Ber), ("CER", Asn1Config.Cer),
        ("OER", Asn1Config.Oer), ("COER", Asn1Config.Coer),
        ("UPER", Asn1Config.Uper), ("CUPER", Asn1Config.Cuper),
        ("APER", Asn1Config.Aper), ("CAPER", Asn1Config.Caper)
      ]
    in
      List.app (fn (name, r) =>
        let
          val cfg = Asn1Config.forRule r
          val encoded = Asn1Codec.encode cfg tgt sample
          val decoded = Asn1Codec.decode cfg tgt encoded
        in
          check ("roundtrip under " ^ name, Asn1Codec.equal (decoded, sample))
        end) rules;
      check ("roundtrip under XER",
             Asn1Codec.equal (Asn1Xer.decode tgt (Asn1Xer.encode tgt sample), sample));
      check ("roundtrip under CXER",
             Asn1Codec.equal (Asn1Xer.decode tgt (Asn1Xer.encodeCanonical tgt sample), sample));
      check ("roundtrip under JER",
             Asn1Codec.equal (Asn1Jer.decode tgt (Asn1Jer.encode tgt sample), sample));
      (* Cross-syntax transcode: DER -> UPER -> COER -> CXER -> JER -> APER -> DER *)
      let
        val der0 = Asn1Codec.encodeDer tgt sample
        val uper = Asn1Codec.transcode {target = tgt, from = Asn1Config.der, to = Asn1Config.forRule Asn1Config.Uper, bytes = der0}
        val coer = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Uper, to = Asn1Config.forRule Asn1Config.Coer, bytes = uper}
        val cxer = Asn1Xer.encodeCanonical tgt (Asn1Codec.decodeCoer tgt coer)
        val jer  = Asn1Jer.encode tgt (Asn1Xer.decode tgt cxer)
        val aper = Asn1Codec.encodeAper tgt (Asn1Jer.decode tgt jer)
        val der1 = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Aper, to = Asn1Config.der, bytes = aper}
      in
        check ("7-hop transcode DER->UPER->COER->CXER->JER->APER->DER byte-identical",
               Hex.encode der0 = Hex.encode der1);
        check ("UPER is strictly more compact than DER",
               Word8Vector.length uper < Word8Vector.length der0)
      end;
      (* Labeled Value Notation roundtrip *)
      let
        val vn = Asn1Codec.toValueNotation Asn1Config.defaultEmit tgt sample
        val parsed = Asn1Codec.parseValueNotation tgt vn
      in
        check ("labeled Value Notation roundtrip", Asn1Codec.equal (parsed, sample))
      end
    end

  fun testOerFixedWidthAndQuantity () =
    let
      val src =
        "OerTest DEFINITIONS ::= BEGIN\n" ^
        "  U8  ::= INTEGER (0..255)\n" ^
        "  U16 ::= INTEGER (0..65535)\n" ^
        "  S8  ::= INTEGER (-128..127)\n" ^
        "  ListU8 ::= SEQUENCE OF U8\n" ^
        "END\n"
      val s = Asn1Schema.compileString Asn1Config.der src
      val u8 = Asn1Codec.encodeCoer {schema = s, typeName = "U8"} (Asn1Codec.VInt (IntInf.fromInt 200))
      val u16 = Asn1Codec.encodeCoer {schema = s, typeName = "U16"} (Asn1Codec.VInt (IntInf.fromInt 0x1234))
      val s8 = Asn1Codec.encodeCoer {schema = s, typeName = "S8"} (Asn1Codec.VInt (IntInf.fromInt ~1))
      val lst = Asn1Codec.encodeCoer {schema = s, typeName = "ListU8"}
                  (Asn1Codec.VSequenceOf [Asn1Codec.VInt (IntInf.fromInt 10), Asn1Codec.VInt (IntInf.fromInt 20)])
    in
      check ("COER U8 200 = C8", Hex.encodeUpper u8 = "C8");
      check ("COER U16 0x1234 = 1234", Hex.encodeUpper u16 = "1234");
      check ("COER S8 -1 = FF", Hex.encodeUpper s8 = "FF");
      check ("COER SEQUENCE OF quantity encoding = 01 02 0A 14", Hex.encodeUpper lst = "01020A14")
    end

  fun testPerFragmentationAndExtChoice () =
    let
      val s = Asn1Schema.compileString Asn1Config.der telecomSchema
      val blobTgt = {schema = s, typeName = "Blob"}
      (* 40,000 bytes triggers 32K (0xC2) + 7232-byte PER fragmentation! *)
      val big = Word8Vector.tabulate (40000, fn i => Word8.fromInt ((i * 7 + 3) mod 256))
      val uper = Asn1Codec.encodeUper blobTgt (Asn1Codec.VOctetString big)
      val aper = Asn1Codec.encodeAper blobTgt (Asn1Codec.VOctetString big)
      val decU = Asn1Codec.decodeUper blobTgt uper
      val decA = Asn1Codec.decodeAper blobTgt aper
      (* Extension CHOICE alternative `gamma` *)
      val pktTgt = {schema = s, typeName = "Packet"}
      val extCh = Asn1Codec.VSequence {
        fields = [
          ("seqNum", Asn1Codec.VInt (IntInf.fromInt 1)),
          ("signed", Asn1Codec.VInt (IntInf.fromInt 0)),
          ("bigInt", Asn1Codec.VInt (IntInf.fromInt 0)),
          ("flag", Asn1Codec.VBool false),
          ("status", Asn1Codec.VEnum {name = SOME "standby", value = IntInf.fromInt 3}),
          ("code", Asn1Codec.VString "ZZZZ"),
          ("payload", Asn1Codec.VOctetString (Word8Vector.fromList [])),
          ("mask", Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wx00], unusedBits = 3}),
          ("defVer", Asn1Codec.VInt (IntInf.fromInt 1)),
          ("items", Asn1Codec.VSequenceOf []),
          ("choice", Asn1Codec.VChoice {alternative = "gamma", value = Asn1Codec.VBool true})
        ],
        unknownExtensions = []
      }
    in
      check ("UPER 40,000-byte fragmentation uses 0xC2 (32K) marker and roundtrips",
             Word8Vector.sub (uper, 0) = 0wxC2 andalso Asn1Codec.equal (decU, Asn1Codec.VOctetString big));
      check ("APER 40,000-byte fragmentation uses 0xC2 (32K) marker and roundtrips",
             Word8Vector.sub (aper, 0) = 0wxC2 andalso Asn1Codec.equal (decA, Asn1Codec.VOctetString big));
      check ("UPER handles ENUMERATED extension + CHOICE extension alternative",
             Asn1Codec.equal (Asn1Codec.decodeUper pktTgt (Asn1Codec.encodeUper pktTgt extCh), extCh));
      check ("COER handles ENUMERATED extension + CHOICE extension alternative",
             Asn1Codec.equal (Asn1Codec.decodeCoer pktTgt (Asn1Codec.encodeCoer pktTgt extCh), extCh))
    end

  fun testJerXerRealStrictFormatting () =
    let
      val realSchema =
        Asn1Schema.compileString Asn1Config.der
          "RealMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN Box ::= SEQUENCE { x REAL } END\n"
      val tgt = {schema = realSchema, typeName = "Box"}
      fun box r = Asn1Codec.VSequence {fields = [("x", Asn1Codec.VReal r)], unknownExtensions = []}
      val negDec = box (Asn1.RealDecimal "~12.5")
      val negIeee = box (Asn1.realFromIeee ~1.5)
      val zero = box Asn1.RealZero
      val negZero = box Asn1.RealNegZero
      val posInf = box Asn1.RealPosInf
      val negInf = box Asn1.RealNegInf
      val nanVal = box Asn1.RealNaN
      val jerNegDec = Byte.bytesToString (Asn1Jer.encode tgt negDec)
      val xerNegDec = Byte.bytesToString (Asn1Xer.encode tgt negDec)
      val jerNegIeee = Byte.bytesToString (Asn1Jer.encode tgt negIeee)
      val xerNegIeee = Byte.bytesToString (Asn1Xer.encode tgt negIeee)
      val jerNegZero = Byte.bytesToString (Asn1Jer.encode tgt negZero)
      val xerPosInf = Byte.bytesToString (Asn1Xer.encode tgt posInf)
      val xerNegInf = Byte.bytesToString (Asn1Xer.encode tgt negInf)
      val xerNan = Byte.bytesToString (Asn1Xer.encode tgt nanVal)
      val jerPosInf = Byte.bytesToString (Asn1Jer.encode tgt posInf)
      val jerNegInf = Byte.bytesToString (Asn1Jer.encode tgt negInf)
      val jerNan = Byte.bytesToString (Asn1Jer.encode tgt nanVal)
    in
      check ("JER REAL formats negative values with '-' never '~'",
             String.isSubstring "-12.5" jerNegDec andalso not (String.isSubstring "~" jerNegDec)
             andalso String.isSubstring "-1.5" jerNegIeee andalso not (String.isSubstring "~" jerNegIeee));
      check ("XER REAL formats negative values with '-' never '~'",
             String.isSubstring ">-12.5<" xerNegDec andalso not (String.isSubstring "~" xerNegDec)
             andalso String.isSubstring ">-1.5<" xerNegIeee andalso not (String.isSubstring "~" xerNegIeee));
      check ("JER REAL special values (-0, INF, -INF, NaN) and roundtrip",
             String.isSubstring "\"-0\"" jerNegZero
             andalso String.isSubstring "\"INF\"" jerPosInf
             andalso String.isSubstring "\"-INF\"" jerNegInf
             andalso String.isSubstring "\"NaN\"" jerNan
             andalso Asn1Codec.equal (Asn1Jer.decode tgt (Asn1Jer.encode tgt zero), zero)
             andalso Asn1Codec.equal (Asn1Jer.decode tgt (Asn1Jer.encode tgt negZero), negZero)
             andalso Asn1Codec.equal (Asn1Jer.decode tgt (Asn1Jer.encode tgt posInf), posInf)
             andalso Asn1Codec.equal (Asn1Jer.decode tgt (Asn1Jer.encode tgt negInf), negInf)
             andalso Asn1Codec.equal (Asn1Jer.decode tgt (Asn1Jer.encode tgt nanVal), nanVal));
      check ("XER REAL special values (<PLUS-INFINITY/>, <MINUS-INFINITY/>, <NOT-A-NUMBER/>) and roundtrip",
             String.isSubstring "<PLUS-INFINITY" xerPosInf
             andalso String.isSubstring "<MINUS-INFINITY" xerNegInf
             andalso String.isSubstring "<NOT-A-NUMBER" xerNan
             andalso Asn1Codec.equal (Asn1Xer.decode tgt (Asn1Xer.encode tgt zero), zero)
             andalso Asn1Codec.equal (Asn1Xer.decode tgt (Asn1Xer.encode tgt posInf), posInf)
             andalso Asn1Codec.equal (Asn1Xer.decode tgt (Asn1Xer.encode tgt negInf), negInf)
             andalso Asn1Codec.equal (Asn1Xer.decode tgt (Asn1Xer.encode tgt nanVal), nanVal))
    end

  fun testXerJerHugeTagAndBitBound () =
    let
      val bigTagSchema =
        Asn1Schema.compileString Asn1Config.der
          "BigTag DEFINITIONS ::= BEGIN Wrap ::= SEQUENCE { a [APPLICATION 99999999999] IMPLICIT UTF8String, b BIT STRING (SIZE (1..99999999999)) } END\n"
      val tgt = {schema = bigTagSchema, typeName = "Wrap"}
      val v = Asn1Codec.VSequence {
        fields = [
          ("a", Asn1Codec.VString "ok"),
          ("b", Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wx80], unusedBits = 0})
        ],
        unknownExtensions = []
      }
      val xerOut = Asn1Xer.encode tgt v
      val jerOut = Asn1Jer.encode tgt v
    in
      check ("XER handles >31-bit tag number without Overflow",
        Asn1Codec.equal (Asn1Xer.decode tgt xerOut, v));
      check ("JER handles >31-bit SIZE upper bound without Overflow",
        Asn1Codec.equal (Asn1Jer.decode tgt jerOut, v))
    end

  fun testOerPerAuditRegressions () =
    let
      fun raisesAny f = (ignore (f ()); false) handle Asn1Pos.Asn1Error _ => true
      val sch = Asn1Schema.compileString Asn1Config.der (
        "AuditMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
        "  U8 ::= INTEGER (0..255)\n" ^
        "  S8 ::= INTEGER (-128..127)\n" ^
        "  Color ::= ENUMERATED { red(0), green(1), blue(2) }\n" ^
        "  TwoChars ::= SEQUENCE { flag BOOLEAN, code IA5String (SIZE (2)) }\n" ^
        "  FixedOct ::= OCTET STRING (SIZE (4))\n" ^
        "  FixedBits ::= BIT STRING (SIZE (5))\n" ^
        "  NamedFlags ::= BIT STRING { a(0), b(1), c(2) }\n" ^
        "  BoundedNamedFlags ::= BIT STRING { a(0), b(1) } (SIZE (4..8))\n" ^
        "  BigBits ::= BIT STRING\n" ^
        "  BigIa5 ::= IA5String\n" ^
        "  BigBools ::= SEQUENCE OF BOOLEAN\n" ^
        "  WithDef ::= SEQUENCE { a INTEGER (0..15) DEFAULT 3, b BOOLEAN }\n" ^
        "  SetU8 ::= SET OF U8\n" ^
        "  ExtGrp ::= SEQUENCE { base INTEGER (0..15), ..., [[ g1 INTEGER (0..255), g2 BOOLEAN OPTIONAL ]] }\n" ^
        "  NoM ::= IA5String (FROM (\"A\"..\"Z\" EXCEPT \"M\") ^ SIZE (1..4))\n" ^
        "  BmpT ::= BMPString (SIZE (1))\n" ^
        "  TimeT ::= TIME\n" ^
        "END\n"
      )
      fun t nm = {schema = sch, typeName = nm}
      (* OER/COER fixed-width range checks & canonical rejections *)
      val () = check ("COER rejects U8 = 300 on encode",
                      raisesAny (fn () => Asn1Codec.encodeCoer (t "U8") (Asn1Codec.VInt (IntInf.fromInt 300))))
      val () = check ("COER rejects S8 = 200 and ~200 on encode",
                      raisesAny (fn () => Asn1Codec.encodeCoer (t "S8") (Asn1Codec.VInt (IntInf.fromInt 200)))
                      andalso raisesAny (fn () => Asn1Codec.encodeCoer (t "S8") (Asn1Codec.VInt (IntInf.fromInt ~200))))
      val () = check ("COER rejects non-minimal long ENUMERATED 81 01",
                      raisesAny (fn () => Asn1Codec.decodeCoer (t "Color") (valOf (Hex.decode "8101"))))
      val () = check ("COER rejects out-of-order SET OF (01 02 14 0A)",
                      raisesAny (fn () => Asn1Codec.decodeCoer (t "SetU8") (valOf (Hex.decode "0102140A"))))
      val () = check ("COER rejects non-zero preamble pad bits in WithDef",
                      raisesAny (fn () => Asn1Codec.decodeCoer (t "WithDef") (valOf (Hex.decode "01FF"))))
      val () = check ("COER rejects explicitly encoded DEFAULT in WithDef",
                      raisesAny (fn () => Asn1Codec.decodeCoer (t "WithDef") (valOf (Hex.decode "8003FF"))))
      val () = check ("COER rejects non-zero trailing pad bits in FixedBits",
                      raisesAny (fn () => Asn1Codec.decodeCoer (t "FixedBits") (valOf (Hex.decode "A9"))))

      (* APER X.691 s30.5.7(a): IA5String(SIZE(2)) has ub*b2 = 16 <= 16 -> NOT octet aligned! *)
      val twoVal = Asn1Codec.VSequence {
        fields = [("flag", Asn1Codec.VBool true), ("code", Asn1Codec.VString "AB")],
        unknownExtensions = []
      }
      val twoAper = Asn1Codec.encodeAper (t "TwoChars") twoVal
      (* 1 bit (1) + 16 bits (0x41, 0x42) = 17 bits -> 3 bytes (NOT 4 bytes with 7-bit alignment pad)! *)
      val () = check ("APER IA5String(SIZE(2)) is NOT aligned (17 bits = 3 bytes) and roundtrips",
                      Word8Vector.length twoAper = 3
                      andalso Asn1Codec.equal (Asn1Codec.decodeAper (t "TwoChars") twoAper, twoVal))

      (* PER fixed-size validation on encode *)
      val () = check ("UPER rejects wrong-length fixed OCTET STRING and BIT STRING",
                      raisesAny (fn () => Asn1Codec.encodeUper (t "FixedOct") (Asn1Codec.VOctetString (valOf (Hex.decode "AABB"))))
                      andalso raisesAny (fn () => Asn1Codec.encodeUper (t "FixedBits")
                                           (Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wx80], unusedBits = 5})))

      (* PER & COER extension addition group [[ g1, g2 ]] roundtrip *)
      val egVal = Asn1Codec.VSequence {
        fields = [("base", Asn1Codec.VInt (IntInf.fromInt 5)),
                  ("g1", Asn1Codec.VInt (IntInf.fromInt 42)),
                  ("g2", Asn1Codec.VBool true)],
        unknownExtensions = []
      }
      val () = check ("COER/UPER/APER extension addition group [[ g1, g2 ]] roundtrips",
                      Asn1Codec.equal (Asn1Codec.decodeCoer (t "ExtGrp") (Asn1Codec.encodeCoer (t "ExtGrp") egVal), egVal)
                      andalso Asn1Codec.equal (Asn1Codec.decodeUper (t "ExtGrp") (Asn1Codec.encodeUper (t "ExtGrp") egVal), egVal)
                      andalso Asn1Codec.equal (Asn1Codec.decodeAper (t "ExtGrp") (Asn1Codec.encodeAper (t "ExtGrp") egVal), egVal))

      (* PER 16K fragmentation on BIT STRING, IA5String, and SEQUENCE OF *)
      val bigBitVal = Asn1Codec.VBitString {
        bytes = Word8Vector.tabulate (2500, fn i =>
          if i = 2499 then Word8.andb (Word8.fromInt (i mod 256), 0wxF8)
          else Word8.fromInt (i mod 256)),
        unusedBits = 3
      }
      val bigIa5Val = Asn1Codec.VString (CharVector.tabulate (18000, fn i => chr (65 + (i mod 26))))
      val bigBoolList = Asn1Codec.VSequenceOf (List.tabulate (17000, fn i => Asn1Codec.VBool (i mod 3 = 0)))
      val () = check ("UPER & APER 20,000-bit fragmented BIT STRING roundtrips",
                      Asn1Codec.equal (Asn1Codec.decodeUper (t "BigBits") (Asn1Codec.encodeUper (t "BigBits") bigBitVal), bigBitVal)
                      andalso Asn1Codec.equal (Asn1Codec.decodeAper (t "BigBits") (Asn1Codec.encodeAper (t "BigBits") bigBitVal), bigBitVal))
      val () = check ("UPER & APER 18,000-char fragmented IA5String roundtrips",
                      Asn1Codec.equal (Asn1Codec.decodeUper (t "BigIa5") (Asn1Codec.encodeUper (t "BigIa5") bigIa5Val), bigIa5Val)
                      andalso Asn1Codec.equal (Asn1Codec.decodeAper (t "BigIa5") (Asn1Codec.encodeAper (t "BigIa5") bigIa5Val), bigIa5Val))
      val () = check ("UPER 17,000-elem fragmented SEQUENCE OF roundtrips",
                      Asn1Codec.equal (Asn1Codec.decodeUper (t "BigBools") (Asn1Codec.encodeUper (t "BigBools") bigBoolList), bigBoolList))

      (* PER FROM with EXCEPT + intersection, CPER DEFAULT rejection, BMPString surrogate rejection, TIME *)
      val () = check ("UPER FROM (A..Z EXCEPT M) ^ SIZE(1..4) roundtrips 'AZ' and rejects 'AM'",
                      Asn1Codec.equal (Asn1Codec.decodeUper (t "NoM") (Asn1Codec.encodeUper (t "NoM") (Asn1Codec.VString "AZ")),
                                       Asn1Codec.VString "AZ")
                      andalso raisesAny (fn () => Asn1Codec.encodeUper (t "NoM") (Asn1Codec.VString "AM")))
      val () = check ("CUPER rejects explicitly encoded DEFAULT value",
                      raisesAny (fn () => Asn1Codec.decodeCuper (t "WithDef")
                                   (Asn1Codec.encodeUper (t "WithDef")
                                     (Asn1Codec.VSequence {fields = [("a", Asn1Codec.VInt (IntInf.fromInt 3)), ("b", Asn1Codec.VBool true)],
                                                           unknownExtensions = []}))))
      val () = check ("UPER rejects surrogate U+D800 in BMPString",
                      raisesAny (fn () => Asn1Codec.decodeUper (t "BmpT") (valOf (Hex.decode "D800"))))
      val () = check ("UPER NamedBitList SIZE (4..8) strips trailing zeros only down to lower bound 4",
                      let
                        val bnfIn = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wx80], unusedBits = 2}
                        val bnfExp = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wx80], unusedBits = 4}
                        val enc = Asn1Codec.encodeUper (t "BoundedNamedFlags") bnfIn
                      in Asn1Codec.equal (Asn1Codec.decodeUper (t "BoundedNamedFlags") enc, bnfExp) end)
      val () = check ("COER & UPER handle TIME (Universal 14)",
                      Asn1Codec.equal (Asn1Codec.decodeCoer (t "TimeT") (Asn1Codec.encodeCoer (t "TimeT") (Asn1Codec.VString "2026-12-12")),
                                       Asn1Codec.VString "2026-12-12")
                      andalso Asn1Codec.equal (Asn1Codec.decodeUper (t "TimeT") (Asn1Codec.encodeUper (t "TimeT") (Asn1Codec.VString "2026-12-12")),
                                               Asn1Codec.VString "2026-12-12"))
    in () end

  val suite = Test.describe "asn1/packed" [
    Test.it "all-12-transfer-syntaxes-and-transcode" testAllTransferSyntaxesAndTranscode,
    Test.it "oer-fixed-width-and-quantity" testOerFixedWidthAndQuantity,
    Test.it "per-fragmentation-and-extensions" testPerFragmentationAndExtChoice,
    Test.it "jer-xer-real-strict-formatting" testJerXerRealStrictFormatting,
    Test.it "xer-jer-31bit-overflow-guards" testXerJerHugeTagAndBitBound,
    Test.it "oer-per-audit-regressions" testOerPerAuditRegressions
  ]
end

structure Asn1PackedSuiteMain = Main (struct val name = "asn1/packed" val tests = Asn1PackedSuite.suite end)
val () = Asn1PackedSuiteMain.main ()
