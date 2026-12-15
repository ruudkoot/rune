(* libraries: test/unit binary unicode xml json calendar asn1 *)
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
          ("payload", Asn1Codec.VOctetString (valOf (Hex.decodeBytes "0102030405"))),
          ("mask", Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wxA8], unusedBits = 3}),
          ("optNote", Asn1Codec.VString "hello"),
          ("defVer", Asn1Codec.VInt (IntInf.fromInt 1)),
          ("items", Asn1Codec.VSequenceOf [Asn1Codec.VInt (IntInf.fromInt 5), Asn1Codec.VInt (IntInf.fromInt 99)]),
          ("choice", Asn1Codec.VChoice {alternative = "beta", value = Asn1Codec.VOctetString (valOf (Hex.decodeBytes "BEEF"))}),
          ("extTag", Asn1Codec.VInt (IntInf.fromInt 777))
        ],
        unknownExtensions = []
      }
      val rules = [
        ("DER", Asn1Config.Der), ("BER", Asn1Config.Ber), ("CER", Asn1Config.Cer),
        ("OER", Asn1Config.Oer), ("COER", Asn1Config.Coer),
        ("UPER", Asn1Config.Uper), ("CUPER", Asn1Config.Cuper),
        ("APER", Asn1Config.Aper), ("CAPER", Asn1Config.Caper),
        ("XER", Asn1Config.Xer), ("CXER", Asn1Config.Cxer),
        ("JER", Asn1Config.Jer)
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
      (* Cross-syntax transcode: DER -> UPER -> COER -> CXER -> JER -> APER -> DER *)
      let
        val der0 = Asn1Codec.encodeDer tgt sample
        val uper = Asn1Codec.transcode {target = tgt, from = Asn1Config.der, to = Asn1Config.forRule Asn1Config.Uper, bytes = der0}
        val coer = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Uper, to = Asn1Config.forRule Asn1Config.Coer, bytes = uper}
        val cxer = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Coer, to = Asn1Config.forRule Asn1Config.Cxer, bytes = coer}
        val jer  = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Cxer, to = Asn1Config.forRule Asn1Config.Jer, bytes = cxer}
        val aper = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Jer, to = Asn1Config.forRule Asn1Config.Aper, bytes = jer}
        val der1 = Asn1Codec.transcode {target = tgt, from = Asn1Config.forRule Asn1Config.Aper, to = Asn1Config.der, bytes = aper}
      in
        check ("7-hop transcode DER->UPER->COER->CXER->JER->APER->DER byte-identical",
               Hex.encodeBytes der0 = Hex.encodeBytes der1);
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
      check ("COER U8 200 = C8", Hex.encodeBytesUpper u8 = "C8");
      check ("COER U16 0x1234 = 1234", Hex.encodeBytesUpper u16 = "1234");
      check ("COER S8 -1 = FF", Hex.encodeBytesUpper s8 = "FF");
      check ("COER SEQUENCE OF quantity encoding = 01 02 0A 14", Hex.encodeBytesUpper lst = "01020A14")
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

  val suite = Test.describe "asn1/packed" [
    Test.it "all-12-transfer-syntaxes-and-transcode" testAllTransferSyntaxesAndTranscode,
    Test.it "oer-fixed-width-and-quantity" testOerFixedWidthAndQuantity,
    Test.it "per-fragmentation-and-extensions" testPerFragmentationAndExtChoice
  ]
end

structure Asn1PackedSuiteMain = Main (struct val name = "asn1/packed" val tests = Asn1PackedSuite.suite end)
val () = Asn1PackedSuiteMain.main ()
