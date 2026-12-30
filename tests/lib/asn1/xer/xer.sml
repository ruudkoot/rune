(* libraries: test/unit binary unicode xml calendar asn1 asn1/xer *)
(* Conformance, CXER canonicality, edge-case, and security regression tests
   for lib/asn1/xer (ITU-T X.693 Basic & Canonical XML Encoding Rules). *)
structure Asn1XerTest =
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
      "XerSuite DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
      "  Color ::= ENUMERATED { red(0), green(1), blue(2) }\n" ^
      "  ExtColor ::= ENUMERATED { red(0), green(1), ..., yellow(2) }\n" ^
      "  BoolT ::= BOOLEAN\n" ^
      "  IntT ::= INTEGER\n" ^
      "  RealT ::= REAL\n" ^
      "  BitsT ::= BIT STRING\n" ^
      "  OctT ::= OCTET STRING\n" ^
      "  NullT ::= NULL\n" ^
      "  TimeT ::= TIME\n" ^
      "  OpenT ::= ANY\n" ^
      "  ChoiceT ::= CHOICE { a INTEGER, b UTF8String }\n" ^
      "  SelT ::= a < ChoiceT\n" ^
      "  SeqRec ::= SEQUENCE {\n" ^
      "    first  INTEGER,\n" ^
      "    second IA5String DEFAULT \"def\",\n" ^
      "    third  Color DEFAULT green,\n" ^
      "    opt    BOOLEAN OPTIONAL\n" ^
      "  }\n" ^
      "  ExtGrpRec ::= SEQUENCE {\n" ^
      "    base INTEGER,\n" ^
      "    ...,\n" ^
      "    [[ g1 INTEGER, g2 BOOLEAN OPTIONAL ]]\n" ^
      "  }\n" ^
      "  SetRec ::= SET {\n" ^
      "    b [2] BOOLEAN,\n" ^
      "    a [1] INTEGER\n" ^
      "  }\n" ^
      "  IntSet ::= SET OF INTEGER\n" ^
      "  Node ::= SEQUENCE {\n" ^
      "    v    INTEGER,\n" ^
      "    next Node OPTIONAL\n" ^
      "  }\n" ^
      "END\n"
    )

  fun tgt nm = {schema = fullSchema, typeName = nm}
  fun decStr nm s = Asn1Xer.decode (tgt nm) (Byte.stringToBytes s)
  fun encStr nm v = Byte.bytesToString (Asn1Xer.encode (tgt nm) v)
  fun encCan nm v = Byte.bytesToString (Asn1Xer.encodeCanonical (tgt nm) v)

  fun testPrimitivesAndValidation () =
    let
      val bigDigits = String.concat (List.tabulate (50, fn _ => "1234567890"))
      val bigInt = valOf (IntInf.fromString bigDigits)
      val fbBadPad = Asn1Codec.VBitString {bytes = Word8Vector.fromList [0wxA9], unusedBits = 3}
    in
      check ("BOOLEAN strict empty element and no stray text",
             encStr "BoolT" (Asn1Codec.VBool true) = "<BoolT><true/></BoolT>"
             andalso Asn1Codec.equal (decStr "BoolT" "<BoolT><false/></BoolT>", Asn1Codec.VBool false)
             andalso raisesAsn1 (fn () => decStr "BoolT" "<BoolT><true>junk</true></BoolT>")
             andalso raisesAsn1 (fn () => decStr "BoolT" "<BoolT>junk<true/></BoolT>"));
      check ("INTEGER rejects bare '-'/'+' and embedded child elements, parses 500-digit IntInf",
             Asn1Codec.equal (decStr "IntT" ("<IntT>" ^ bigDigits ^ "</IntT>"), Asn1Codec.VInt bigInt)
             andalso Asn1Codec.equal (decStr "IntT" "<IntT>-42</IntT>", Asn1Codec.VInt (IntInf.fromInt ~42))
             andalso raisesAsn1 (fn () => decStr "IntT" "<IntT>-</IntT>")
             andalso raisesAsn1 (fn () => decStr "IntT" "<IntT>+</IntT>")
             andalso raisesAsn1 (fn () => decStr "IntT" "<IntT></IntT>")
             andalso raisesAsn1 (fn () => decStr "IntT" "<IntT>1<x/>2</IntT>"));
      check ("NULL rejects non-empty content on decode and non-VNull on encode",
             encStr "NullT" Asn1Codec.VNull = "<NullT/>"
             andalso Asn1Codec.equal (decStr "NullT" "<NullT/>", Asn1Codec.VNull)
             andalso raisesAsn1 (fn () => decStr "NullT" "<NullT>junk</NullT>")
             andalso raisesAsn1 (fn () => decStr "NullT" "<NullT><x/></NullT>")
             andalso raisesAsn1 (fn () => Asn1Xer.encode (tgt "NullT") (Asn1Codec.VBool false)));
      check ("ENUMERATED enforces empty element, known identifiers, and extensibility",
             encStr "Color" (Asn1Codec.VEnum {name = SOME "red", value = IntInf.fromInt 0}) = "<Color><red/></Color>"
             andalso raisesAsn1 (fn () => decStr "Color" "<Color><red>bad</red></Color>")
             andalso raisesAsn1 (fn () => decStr "Color" "<Color>0</Color>")
             andalso raisesAsn1 (fn () => decStr "ExtColor" "<ExtColor>1</ExtColor>")
             andalso Asn1Codec.equal (decStr "ExtColor" "<ExtColor>99</ExtColor>",
                                      Asn1Codec.VEnum {name = NONE, value = IntInf.fromInt 99}));
      check ("BIT STRING rejects trailing non-zero unused bits on encode and child elements on decode",
             raisesAsn1 (fn () => Asn1Xer.encode (tgt "BitsT") fbBadPad)
             andalso raisesAsn1 (fn () => decStr "BitsT" "<BitsT>01<x/>10</BitsT>")
             andalso raisesAsn1 (fn () => decStr "BitsT" "<BitsT>012</BitsT>"));
      check ("OCTET STRING and OPEN TYPE reject child elements and bad hex",
             raisesAsn1 (fn () => decStr "OctT" "<OctT>AA<x/>BB</OctT>")
             andalso Asn1Codec.equal (decStr "OpenT" "<OpenT>DE AD</OpenT>",
                                      Asn1Codec.VOpen {resolved = NONE, raw = valOf (Hex.decode "DEAD")})
             andalso raisesAsn1 (fn () => decStr "OpenT" "<OpenT>not-hex!</OpenT>")
             andalso raisesAsn1 (fn () => Asn1Xer.encode (tgt "OpenT") Asn1Codec.VNull));
      check ("TIME and selection type roundtrip cleanly",
             encStr "TimeT" (Asn1Codec.VString "2026-12-28") = "<TimeT>2026-12-28</TimeT>"
             andalso Asn1Codec.equal (decStr "TimeT" "<TimeT>2026-12-28</TimeT>", Asn1Codec.VString "2026-12-28")
             andalso encStr "SelT" (Asn1Codec.VInt (IntInf.fromInt 55)) = "<SelT>55</SelT>"
             andalso Asn1Codec.equal (decStr "SelT" "<SelT>55</SelT>", Asn1Codec.VInt (IntInf.fromInt 55)))
    end

  fun testRealAndCxerCanonicality () =
    let
      val c1 = encCan "RealT" (Asn1Codec.VReal (Asn1.RealDecimal "150e-1"))
      val c2 = encCan "RealT" (Asn1Codec.VReal (Asn1.RealDecimal "15.0"))
      val cNeg = encCan "RealT" (Asn1Codec.VReal (Asn1.RealDecimal "~12.5"))
      val cSmall = encCan "RealT" (Asn1Codec.VReal (Asn1.RealDecimal "0.05"))
      val big = decStr "RealT" "<RealT>1e1000</RealT>"
      val setVal = Asn1Codec.VSet {
        fields = [("b", Asn1Codec.VBool true), ("a", Asn1Codec.VInt (IntInf.fromInt 7))],
        unknownExtensions = []
      }
      val setOfVal = Asn1Codec.VSetOf [
        Asn1Codec.VInt (IntInf.fromInt 20),
        Asn1Codec.VInt (IntInf.fromInt 10)
      ]
      val seqDefVal = Asn1Codec.VSequence {
        fields = [
          ("first", Asn1Codec.VInt (IntInf.fromInt 1)),
          ("second", Asn1Codec.VString "def"),
          ("third", Asn1Codec.VEnum {name = SOME "green", value = IntInf.fromInt 1})
        ],
        unknownExtensions = []
      }
    in
      check ("CXER REAL normalizes equivalent decimals to identical NR3 scientific form",
             c1 = "<RealT>1.5E1</RealT>"
             andalso c1 = c2
             andalso cNeg = "<RealT>-1.25E1</RealT>"
             andalso cSmall = "<RealT>5.0E-2</RealT>");
      check ("REAL rejects trailing garbage, non-empty special elements, and preserves overflow decimal",
             (case big of Asn1Codec.VReal (Asn1.RealDecimal "1e1000") => true | _ => false)
             andalso raisesAsn1 (fn () => decStr "RealT" "<RealT>1.5abc</RealT>")
             andalso raisesAsn1 (fn () => decStr "RealT" "<RealT>bogus</RealT>")
             andalso raisesAsn1 (fn () => decStr "RealT" "<RealT><PLUS-INFINITY>x</PLUS-INFINITY></RealT>")
             andalso raisesAsn1 (fn () => Asn1Xer.encode (tgt "RealT") (Asn1Codec.VReal (Asn1.RealDecimal "."))));
      check ("CXER sorts SET components by canonical tag and SET OF elements by UTF-8 bytes",
             encCan "SetRec" setVal = "<SetRec><a>7</a><b><true/></b></SetRec>"
             andalso encCan "IntSet" setOfVal = "<IntSet><INTEGER>10</INTEGER><INTEGER>20</INTEGER></IntSet>");
      check ("CXER omits DEFAULT components in SEQUENCE and decode restores them",
             encCan "SeqRec" seqDefVal = "<SeqRec><first>1</first></SeqRec>"
             andalso Asn1Codec.equal (decStr "SeqRec" "<SeqRec><first>1</first></SeqRec>", seqDefVal))
    end

  fun testCompositeOrderAndSecurity () =
    let
      val deepVal =
        let
          fun build 0 = Asn1Codec.VSequence {fields = [("v", Asn1Codec.VInt (IntInf.fromInt 0))], unknownExtensions = []}
            | build k = Asn1Codec.VSequence {
                fields = [("v", Asn1Codec.VInt (IntInf.fromInt k)), ("next", build (k - 1))],
                unknownExtensions = []
              }
        in build 520 end
      fun mkElem (nm, ch) : Xml.element = {
        name = {prefix = NONE, uri = NONE, localName = nm},
        namespaces = [], attributes = [], children = ch
      }
      val deepDoc : Xml.document =
        let
          fun build 0 = [Xml.Element (mkElem ("v", [Xml.Text "0"]))]
            | build k = [Xml.Element (mkElem ("v", [Xml.Text (Int.toString k)])),
                         Xml.Element (mkElem ("next", build (k - 1)))]
        in
          {version = XmlName.V1_0, encoding = NONE, standalone = NONE,
           baseUri = NONE, prolog = [], doctype = NONE,
           root = mkElem ("Node", build 520), epilog = []}
        end
    in
      check ("SEQUENCE enforces component order, rejects duplicates/unknown/stray text",
             raisesAsn1 (fn () => decStr "SeqRec" "<SeqRec><second>x</second><first>1</first></SeqRec>")
             andalso raisesAsn1 (fn () => decStr "SeqRec" "<SeqRec><first>1</first><first>2</first></SeqRec>")
             andalso raisesAsn1 (fn () => decStr "SeqRec" "<SeqRec><first>1</first><bogus>2</bogus></SeqRec>")
             andalso raisesAsn1 (fn () => decStr "SeqRec" "<SeqRec>junk<first>1</first></SeqRec>"));
      check ("SET accepts any component order and rejects duplicates/unknown",
             Asn1Codec.equal (decStr "SetRec" "<SetRec><b><false/></b><a>9</a></SetRec>",
                              Asn1Codec.VSet {fields = [("b", Asn1Codec.VBool false),
                                                        ("a", Asn1Codec.VInt (IntInf.fromInt 9))],
                                              unknownExtensions = []})
             andalso raisesAsn1 (fn () => decStr "SetRec" "<SetRec><a>1</a><a>2</a><b><true/></b></SetRec>"));
      check ("SEQUENCE OF/SET OF checks element names and rejects stray text",
             raisesAsn1 (fn () => decStr "IntSet" "<IntSet><WRONG>1</WRONG></IntSet>")
             andalso raisesAsn1 (fn () => decStr "IntSet" "<IntSet>junk<INTEGER>1</INTEGER></IntSet>"));
      check ("extensible SEQUENCE enforces extension addition group completeness",
             Asn1Codec.equal (decStr "ExtGrpRec" "<ExtGrpRec><base>1</base><future>9</future></ExtGrpRec>",
                              Asn1Codec.VSequence {fields = [("base", Asn1Codec.VInt (IntInf.fromInt 1))],
                                                   unknownExtensions = []})
             andalso raisesAsn1 (fn () => decStr "ExtGrpRec" "<ExtGrpRec><base>1</base><g2><true/></g2></ExtGrpRec>"));
      check ("rejects mismatched root element and DOCTYPE declarations",
             raisesAsn1 (fn () => decStr "IntT" "<WrongRoot>42</WrongRoot>")
             andalso raisesCat (Asn1Pos.Xer, fn () => decStr "IntT" "<!DOCTYPE IntT [<!ENTITY x \"1\">]><IntT>&x;</IntT>"));
      check ("depth > 512 raises Asn1Pos.Limit on both fromXml and toXml",
             raisesCat (Asn1Pos.Limit, fn () => Asn1Xer.fromXml (tgt "Node") deepDoc)
             andalso raisesCat (Asn1Pos.Limit, fn () => Asn1Xer.toXml (tgt "Node") deepVal))
    end

  val suite = Test.describe "asn1/xer" [
    Test.it "primitives-and-validation" testPrimitivesAndValidation,
    Test.it "real-and-cxer-canonicality" testRealAndCxerCanonicality,
    Test.it "composite-order-and-security" testCompositeOrderAndSecurity
  ]
end

structure Asn1XerTestMain = Main (struct val name = "asn1/xer" val tests = Asn1XerTest.suite end)
val () = Asn1XerTestMain.main ()
