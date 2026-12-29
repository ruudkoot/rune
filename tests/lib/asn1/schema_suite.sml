(* libraries: test/unit binary unicode calendar asn1 *)
(* ITU-T X.680-X.683 schema compiler, tag resolution (incl. section 31.2.7
   CHOICE always-explicit rule), X.681 IOC open-type dispatch, X.683
   parameterization, cycle detection, and validator tests. *)
structure Asn1SchemaSuite =
struct
  val check = Expect.that

  val pkixMini =
    "/* Nested /* block */ comment */\n" ^
    "PKIXMini { iso(1) identified-organization(3) dod(6) 1 } DEFINITIONS EXPLICIT TAGS ::= BEGIN\n" ^
    "-- Single-line comment -- Certificate ::= SEQUENCE {\n" ^
    "  tbsCertificate     TBSCertificate,\n" ^
    "  signatureAlgorithm AlgorithmIdentifier,\n" ^
    "  signatureValue     BIT STRING\n" ^
    "}\n\n" ^
    "TBSCertificate ::= SEQUENCE {\n" ^
    "  version      [0] EXPLICIT Version DEFAULT v1,\n" ^
    "  serialNumber INTEGER,\n" ^
    "  subject      PrintableString (SIZE (1..64)),\n" ^
    "  validity     Validity,\n" ^
    "  extensions   [3] EXPLICIT SEQUENCE OF Extension OPTIONAL\n" ^
    "}\n\n" ^
    "Version ::= INTEGER { v1(0), v2(1), v3(2) }\n\n" ^
    "Validity ::= SEQUENCE {\n" ^
    "  notBefore Time,\n" ^
    "  notAfter  Time\n" ^
    "}\n\n" ^
    "Time ::= CHOICE {\n" ^
    "  utcTime     UTCTime,\n" ^
    "  generalTime GeneralizedTime\n" ^
    "}\n\n" ^
    "AlgorithmIdentifier ::= SEQUENCE {\n" ^
    "  algorithm  OBJECT IDENTIFIER,\n" ^
    "  parameters ANY DEFINED BY algorithm OPTIONAL\n" ^
    "}\n\n" ^
    "Extension ::= SEQUENCE {\n" ^
    "  extnID    OBJECT IDENTIFIER,\n" ^
    "  critical  BOOLEAN DEFAULT FALSE,\n" ^
    "  extnValue OCTET STRING\n" ^
    "}\n" ^
    "END\n"

  fun testPkixAndComments () =
    let
      val s = Asn1Schema.compileString Asn1Config.der pkixMini
      val mods = Asn1Schema.parseModules Asn1Config.der pkixMini
      val pretty = Asn1Schema.formatModule Asn1Config.defaultEmit (hd mods)
      val s2 = Asn1Schema.compileString Asn1Config.der pretty
    in
      check ("compiled PKIXMini module", Asn1Schema.moduleNames s = ["PKIXMini"]);
      check ("parsed type after same-line -- comment --", isSome (Asn1Schema.lookupType (s, "Certificate")));
      check ("pretty-printed module re-compiles cleanly", isSome (Asn1Schema.lookupType (s2, "TBSCertificate")))
    end

  fun testChoiceAlwaysExplicitSection31 () =
    let
      val src =
        "ImplicitMod DEFINITIONS IMPLICIT TAGS ::= BEGIN\n" ^
        "  InnerChoice ::= CHOICE {\n" ^
        "    a [0] INTEGER,\n" ^
        "    b [1] UTF8String\n" ^
        "  }\n" ^
        "  Wrapper ::= SEQUENCE {\n" ^
        "    num [0] INTEGER,\n" ^
        "    ch  [1] InnerChoice\n" ^
        "  }\n" ^
        "END\n"
      val s = Asn1Schema.compileString Asn1Config.der src
      val tgt = {schema = s, typeName = "Wrapper"}
      val v = Asn1Codec.VSequence {
        fields = [
          ("num", Asn1Codec.VInt (IntInf.fromInt 7)),
          ("ch", Asn1Codec.VChoice {alternative = "b", value = Asn1Codec.VString "hi"})
        ],
        unknownExtensions = []
      }
      val der = Asn1Codec.encodeDer tgt v
      val tlv = Asn1.parseTlvDer der
      val dec = Asn1Codec.decodeDer tgt der
    in
      (* Under IMPLICIT TAGS: `num` is primitive [0] 80 01 07, while `ch` MUST be EXPLICIT constructed [1] A1 04 81 02 68 69! *)
      check ("X.680 s31.2.7 forces EXPLICIT on CHOICE even inside IMPLICIT TAGS",
             Hex.encodeUpper der = "3009800107A10481026869");
      check ("decodeDer roundtrips IMPLICIT+EXPLICIT CHOICE", Asn1Codec.equal (dec, v));
      ignore tlv
    end

  fun testAutomaticTagsComponentsOfAndParams () =
    let
      val src =
        "BaseMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
        "  EXPORTS Header, Envelope;\n" ^
        "  Header ::= SEQUENCE {\n" ^
        "    id INTEGER (0..255),\n" ^
        "    tag UTF8String\n" ^
        "  }\n" ^
        "  Envelope{Payload} ::= SEQUENCE {\n" ^
        "    COMPONENTS OF Header,\n" ^
        "    body Payload\n" ^
        "  }\n" ^
        "END\n" ^
        "AppMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
        "  IMPORTS Envelope FROM BaseMod;\n" ^
        "  Msg ::= Envelope{OCTET STRING}\n" ^
        "END\n"
      val s = Asn1Schema.compileString Asn1Config.der src
      val tgt = {schema = s, typeName = "AppMod.Msg"}
      val v = Asn1Codec.VSequence {
        fields = [
          ("id", Asn1Codec.VInt (IntInf.fromInt 12)),
          ("tag", Asn1Codec.VString "ok"),
          ("body", Asn1Codec.VOctetString (valOf (Hex.decode "CAFE")))
        ],
        unknownExtensions = []
      }
      val der = Asn1Codec.encodeDer tgt v
      val dec = Asn1Codec.decodeDer tgt der
    in
      check ("multi-module IMPORTS + COMPONENTS OF + X.683 Envelope{OCTET STRING} + AUTOMATIC TAGS",
             Asn1Codec.equal (dec, v) andalso Hex.encodeUpper der = "300B80010C81026F6B8202CAFE")
    end

  fun testX681OpenTypeDispatchAndCycles () =
    let
      val src =
        "IocMod DEFINITIONS EXPLICIT TAGS ::= BEGIN\n" ^
        "  MY-ATTR ::= CLASS {\n" ^
        "    &id   OBJECT IDENTIFIER UNIQUE,\n" ^
        "    &Type\n" ^
        "  }\n" ^
        "  attrName MY-ATTR ::= { &id { 1 2 3 4 }, &Type UTF8String }\n" ^
        "  KnownAttrs MY-ATTR ::= { attrName }\n" ^
        "  Attr ::= SEQUENCE {\n" ^
        "    id    MY-ATTR.&id({KnownAttrs}),\n" ^
        "    value MY-ATTR.&Type({KnownAttrs}{@id})\n" ^
        "  }\n" ^
        "END\n"
      val s = Asn1Schema.compileString Asn1Config.der src
      val tgt = {schema = s, typeName = "Attr"}
      val innerDer = Asn1.encodeDer (Asn1.Utf8String "Alice")
      val der = Asn1.encodeDer (Asn1.Sequence [Asn1Build.oid [1, 2, 3, 4], Asn1.Utf8String "Alice"])
      val dec = Asn1Codec.decodeDer tgt der
      val resolvedOk =
        case dec of
            Asn1Codec.VSequence {fields = [_, ("value", Asn1Codec.VOpen {resolved = SOME (Asn1Codec.VString "Alice"), ...})], ...} => true
          | _ => false
      val cycleRejected =
        (ignore (Asn1Schema.compileString Asn1Config.der "Cyc DEFINITIONS ::= BEGIN A ::= B B ::= A END"); false)
        handle Asn1Pos.Asn1Error e => #category e = Asn1Pos.Schema
      val valErrs = Asn1Schema.validate {
        schema = Asn1Schema.compileString Asn1Config.der "V DEFINITIONS ::= BEGIN Port ::= INTEGER (1..65535) END",
        typeName = "Port",
        value = Asn1Build.int 70000
      }
    in
      ignore innerDer;
      check ("X.681 table constraint {@id} resolves open type to UTF8String", resolvedOk);
      check ("cyclic type alias A ::= B; B ::= A rejected", cycleRejected);
      check ("Asn1Schema.validate rejects out-of-range Port 70000", not (null valErrs))
    end

  fun testAuditSchemaAndX690Regressions () =
    let
      (* Lexer: empty comment `----` does not swallow following type *)
      val sDash = Asn1Schema.compileString Asn1Config.der "DMod DEFINITIONS ::= BEGIN\n---- A ::= INTEGER\nEND\n"
      val () = check ("---- empty comment preserves following type assignment",
                      isSome (Asn1Schema.lookupType (sDash, "A")))

      (* Parser: unterminated ObjectAssign raises Schema error instead of looping forever *)
      val eofObjErr =
        (ignore (Asn1Schema.parseModules Asn1Config.der "M DEFINITIONS ::= BEGIN a C ::= { foo"); false)
        handle Asn1Pos.Asn1Error e => #category e = Asn1Pos.Schema
      val () = check ("unterminated ObjectAssign fails cleanly (no infinite loop)", eofObjErr)

      (* Parser: lowercase value assignment with user-defined uppercase type parses as ValueAssign *)
      val valMod = Asn1Schema.compileString Asn1Config.der
        "VMod DEFINITIONS ::= BEGIN\n\
        \  MySeq ::= SEQUENCE { a INTEGER, b BOOLEAN }\n\
        \  myVal MySeq ::= { a 7, b TRUE }\n\
        \END\n"
      val () = check ("myVal MySeq ::= { a 7, b TRUE } parses as ValueAssign",
                      isSome (Asn1Schema.lookupValue (valMod, "myVal")))

      (* Parser: negative tag rejected *)
      val negTagErr =
        (ignore (Asn1Schema.parseModules Asn1Config.der "M DEFINITIONS ::= BEGIN T ::= [-1] INTEGER END"); false)
        handle Asn1Pos.Asn1Error e => #category e = Asn1Pos.Schema
      val () = check ("negative tag [-1] rejected", negTagErr)

      (* Resolver: cyclic tagged alias rejected *)
      val tagCycErr =
        (ignore (Asn1Schema.compileString Asn1Config.der "M DEFINITIONS ::= BEGIN A ::= [0] B B ::= [1] A END"); false)
        handle Asn1Pos.Asn1Error e => #category e = Asn1Pos.Schema
      val () = check ("cyclic tagged alias A ::= [0] B; B ::= [1] A rejected", tagCycErr)

      (* Resolver: imported CLASS + object value-ref open type dispatch *)
      val crossMod = Asn1Schema.compileString Asn1Config.der
        "ClsMod DEFINITIONS ::= BEGIN\n\
        \  MY-ATTR ::= CLASS { &id OBJECT IDENTIFIER UNIQUE, &Type }\n\
        \  id-demo OBJECT IDENTIFIER ::= { 1 2 3 99 }\n\
        \  demoObj MY-ATTR ::= { &id id-demo, &Type UTF8String }\n\
        \END\n\
        \UseMod DEFINITIONS ::= BEGIN\n\
        \  IMPORTS MY-ATTR, demoObj FROM ClsMod;\n\
        \  Known MY-ATTR ::= { demoObj }\n\
        \  Attr ::= SEQUENCE { id MY-ATTR.&id({Known}), v MY-ATTR.&Type({Known}{@id}) }\n\
        \END\n"
      val crossDer = Asn1.encodeDer (Asn1.Sequence [Asn1Build.oid [1, 2, 3, 99], Asn1Build.utf8String "ok"])
      val crossDec = Asn1Codec.decodeDer {schema = crossMod, typeName = "UseMod.Attr"} crossDer
      val crossOk =
        case crossDec of
            Asn1Codec.VSequence {fields = [_, ("v", Asn1Codec.VOpen {resolved = SOME (Asn1Codec.VString "ok"), ...})], ...} => true
          | _ => false
      val () = check ("imported CLASS &id + value-ref object open-type dispatch works", crossOk)

      (* Validator: validates SEQUENCE/SET component types, string tags, disjoint unions, EXCEPT *)
      val valSch = Asn1Schema.compileString Asn1Config.der
        "ValMod DEFINITIONS ::= BEGIN\n\
        \  Rec ::= SEQUENCE { a INTEGER (1..3 | 10..12), b PrintableString, c INTEGER (0..10 EXCEPT 5) }\n\
        \  SetRec ::= SET { x [0] INTEGER, y [1] BOOLEAN DEFAULT FALSE }\n\
        \  Flags ::= BIT STRING { a(0), b(1), c(2) }\n\
        \  Color ::= ENUMERATED { red(0), green(1) }\n\
        \END\n"
      val () = check ("validate accepts valid Rec",
                      null (Asn1Schema.validate {schema = valSch, typeName = "Rec",
                        value = Asn1.Sequence [Asn1Build.int 2, Asn1Build.printableString "ok", Asn1Build.int 6]}))
      val () = check ("validate rejects gap in union 1..3 | 10..12",
                      not (null (Asn1Schema.validate {schema = valSch, typeName = "Rec",
                        value = Asn1.Sequence [Asn1Build.int 5, Asn1Build.printableString "ok", Asn1Build.int 6]})))
      val () = check ("validate rejects EXCEPT value 5",
                      not (null (Asn1Schema.validate {schema = valSch, typeName = "Rec",
                        value = Asn1.Sequence [Asn1Build.int 2, Asn1Build.printableString "ok", Asn1Build.int 5]})))
      val () = check ("validate rejects wrong string tag (Utf8String for PrintableString)",
                      not (null (Asn1Schema.validate {schema = valSch, typeName = "Rec",
                        value = Asn1.Sequence [Asn1Build.int 2, Asn1Build.utf8String "ok", Asn1Build.int 6]})))
      val () = check ("validate rejects wrong component types inside SET",
                      not (null (Asn1Schema.validate {schema = valSch, typeName = "SetRec",
                        value = Asn1.Set [Asn1.Null]})))

      (* Schema X.690: duplicate SET component tag, DEFAULT in SET, NamedBitList trailing zero, unknown ENUM *)
      val setTgt = {schema = valSch, typeName = "SetRec"}
      val dupSetBer = valOf (Hex.decode "310AA003020101A003020102")
      val defInSetDer = valOf (Hex.decode "310AA003020101A103010100")
      val () = check ("X.690 DER rejects duplicate SET tag",
                      (ignore (Asn1Codec.decodeDer setTgt dupSetBer); false)
                      handle Asn1Pos.Asn1Error e => #code e = "E_SET_DUP_TAG")
      val () = check ("X.690 BER rejects duplicate SET tag",
                      (ignore (Asn1Codec.decodeBer setTgt dupSetBer); false)
                      handle Asn1Pos.Asn1Error e => #code e = "E_SET_DUP_COMP")
      val () = check ("X.690 DER rejects explicitly encoded DEFAULT in SET",
                      (ignore (Asn1Codec.decodeDer setTgt defInSetDer); false)
                      handle Asn1Pos.Asn1Error e => #code e = "E_DER_DEFAULT_PRESENT")
      val flagsTgt = {schema = valSch, typeName = "Flags"}
      val () = check ("X.690 DER rejects NamedBitList BIT STRING with trailing zero bit",
                      (ignore (Asn1Codec.decodeDer flagsTgt (valOf (Hex.decode "03020580"))); false)
                      handle Asn1Pos.Asn1Error e => #category e = Asn1Pos.Canonical)
      val colorTgt = {schema = valSch, typeName = "Color"}
      val () = check ("X.690 DER rejects unknown ENUMERATED in non-extensible schema",
                      (ignore (Asn1Codec.decodeDer colorTgt (valOf (Hex.decode "0A0109"))); false)
                      handle Asn1Pos.Asn1Error e => #code e = "E_X690_ENUM_VAL")
    in () end

  val suite = Test.describe "asn1/schema" [
    Test.it "pkix-comments-and-pretty" testPkixAndComments,
    Test.it "choice-always-explicit-s31" testChoiceAlwaysExplicitSection31,
    Test.it "automatic-tags-components-of-and-params" testAutomaticTagsComponentsOfAndParams,
    Test.it "x681-ioc-validation-and-cycles" testX681OpenTypeDispatchAndCycles,
    Test.it "audit-schema-and-x690-regressions" testAuditSchemaAndX690Regressions
  ]
end

structure Asn1SchemaSuiteMain = Main (struct val name = "asn1/schema" val tests = Asn1SchemaSuite.suite end)
val () = Asn1SchemaSuiteMain.main ()
