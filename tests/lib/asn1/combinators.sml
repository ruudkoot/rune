(* libraries: test/unit binary unicode calendar asn1 *)
(* Tests for Asn1Build eagerly validating combinators and Asn1Path addressing. *)
structure Asn1CombinatorsTest =
struct
  val check = Expect.that

  fun raisesAny f = (ignore (f ()); false) handle Asn1Pos.Asn1Error _ => true

  fun testBuildValidation () =
    let
      val nb = Asn1Build.namedBits [true, false, true, false, false, false]
      val sorted = Asn1Build.setOfDer [Asn1Build.int 300, Asn1Build.int 1, Asn1Build.int 2]
      val pemBlk = Asn1Build.pem {label = "PUBLIC KEY", der = Asn1.encodeDer Asn1.Null}
    in
      check ("namedBits strips trailing false bits (length 3)",
             case Asn1.toBitString nb of SOME bs => Asn1.bitLength bs = 3 | NONE => false);
      check ("setOfDer sorts by DER byte encoding",
             case Asn1.toSet sorted of
                 SOME [a, b, c] => Asn1.toInt a = SOME 1 andalso Asn1.toInt b = SOME 2 andalso Asn1.toInt c = SOME 300
               | _ => false);
      check ("PrintableString rejects '@'", raisesAny (fn () => Asn1Build.printableString "a@b.com"));
      check ("NumericString rejects letters", raisesAny (fn () => Asn1Build.numericString "12a4"));
      check ("IA5String rejects non-ASCII", raisesAny (fn () => Asn1Build.ia5String "caf\195\169"));
      check ("BMPString rejects supplementary emoji U+1F600", raisesAny (fn () => Asn1Build.bmpString "\240\159\152\128"));
      check ("UTF8String rejects invalid UTF-8 bytes", raisesAny (fn () => Asn1Build.utf8String "\255\254"));
      check ("bitString rejects non-zero pad bits", raisesAny (fn () => Asn1Build.bitString (Word8Vector.fromList [0wxFF], 3)));
      check ("pem rejects invalid label characters", raisesAny (fn () => Asn1Build.pem {label = "BAD--LABEL", der = Word8Vector.fromList []}));
      check ("valid pem builds cleanly", #label pemBlk = "PUBLIC KEY")
    end

  fun testPaths () =
    let
      val v = Asn1.Sequence [
        Asn1Build.contextExplicit (0, Asn1Build.int 2),
        Asn1Build.int 12345,
        Asn1.Sequence [Asn1Build.utf8String "a", Asn1Build.utf8String "b"]
      ]
      val tlv = Asn1.toTlv Asn1Config.der v
      val p1 = Asn1Path.parse "@ctx(0)/[0]"
      val p2 = Asn1Path.parse "[2]/[-1]"
      val pAll = Asn1Path.parse "../@univ(12)"
    in
      check ("@ctx(0)/[0] finds explicit version 2",
             case Asn1Path.getTlv (p1, tlv) of
                 SOME t => Asn1.equal (Asn1.fromTlv Asn1Config.der t, Asn1Build.int 2)
               | NONE => false);
      check ("[2]/[-1] finds last element 'b'",
             case Asn1Path.getTlv (p2, tlv) of
                 SOME t => Asn1.equal (Asn1.fromTlv Asn1Config.der t, Asn1Build.utf8String "b")
               | NONE => false);
      check ("../@univ(12) finds both UTF8String descendants",
             length (Asn1Path.getAllTlv (pAll, tlv)) = 2);
      check ("path roundtrip toString",
             Asn1Path.toString (Asn1Path.parse "#pem[1]/[0]/@ctx(3)") = "#pem[1]/[0]/@ctx(3)");
      check ("negative index formats with '-' not '~'",
             Asn1Path.toString (Asn1Path.fromSegments [Asn1Path.Index ~1]) = "[-1]");
      check ("existsTlv with wildcards",
             Asn1Path.existsTlv (Asn1Path.parse "[2]/*", tlv)
             andalso not (Asn1Path.existsTlv (Asn1Path.parse "[99]/*", tlv)));
      check ("overflow index raises Asn1Error Path instead of Overflow",
             (ignore (Asn1Path.parse "[99999999999999999999999999]"); false)
             handle Asn1Pos.Asn1Error e => #category e = Asn1Pos.Path);
      let
        val sch = Asn1Schema.compileString Asn1Config.der
          "PMod DEFINITIONS ::= BEGIN\n\
          \  Item ::= SEQUENCE { id INTEGER, label UTF8String }\n\
          \  Outer ::= SEQUENCE { count INTEGER, items SEQUENCE OF Item }\n\
          \END\n"
        val tgt = {schema = sch, typeName = "Outer"}
        val tv = Asn1Codec.VSequence {
          fields = [
            ("count", Asn1Codec.VInt (IntInf.fromInt 2)),
            ("items", Asn1Codec.VSequenceOf [
              Asn1Codec.VSequence {fields = [("id", Asn1Codec.VInt (IntInf.fromInt 10)), ("label", Asn1Codec.VString "first")], unknownExtensions = []},
              Asn1Codec.VSequence {fields = [("id", Asn1Codec.VInt (IntInf.fromInt 20)), ("label", Asn1Codec.VString "second")], unknownExtensions = []}
            ])
          ],
          unknownExtensions = []
        }
        val derTlv = Asn1.parseTlvDer (Asn1Codec.encodeDer tgt tv)
      in
        check ("Asn1Path.Field getTyped & existsTyped",
               (case Asn1Path.getTyped (Asn1Path.parse "/items/[1]/label", tv) of
                  SOME (Asn1Codec.VString "second") => true
                | _ => false)
               andalso Asn1Path.existsTyped (Asn1Path.parse "/items/*/id", tv)
               andalso length (Asn1Path.getAllTyped (Asn1Path.parse "/items/*/id", tv)) = 2);
        check ("Asn1Path.Field getTlvWithTarget & existsTlvWithTarget",
               (case Asn1Path.getTlvWithTarget (Asn1Path.parse "/items/[0]/id", tgt, derTlv) of
                  SOME t => Asn1.toInt (Asn1.fromTlv Asn1Config.der t) = SOME 10
                | NONE => false)
               andalso Asn1Path.existsTlvWithTarget (Asn1Path.parse "/items/*/label", tgt, derTlv)
               andalso length (Asn1Path.getAllTlvWithTarget (Asn1Path.parse "/items/*/label", tgt, derTlv)) = 2)
      end;
      (* Audit regressions: same-tag sibling SEQUENCE index->field resolution & >31-bit @app(...) tag *)
      let
        val twinSch = Asn1Schema.compileString Asn1Config.der
          "TwinMod DEFINITIONS ::= BEGIN\n\
          \  S1 ::= SEQUENCE { x INTEGER }\n\
          \  S2 ::= SEQUENCE { y UTF8String }\n\
          \  Pair ::= SEQUENCE { first S1, second S2 }\n\
          \END\n"
        val twinTgt = {schema = twinSch, typeName = "Pair"}
        val twinVal = Asn1Codec.VSequence {
          fields = [
            ("first", Asn1Codec.VSequence {fields = [("x", Asn1Codec.VInt (IntInf.fromInt 7))], unknownExtensions = []}),
            ("second", Asn1Codec.VSequence {fields = [("y", Asn1Codec.VString "hit")], unknownExtensions = []})
          ],
          unknownExtensions = []
        }
        val twinTlv = Asn1.parseTlvDer (Asn1Codec.encodeDer twinTgt twinVal)
        val bigTagPath = Asn1Path.parse "@app(99999999999)"
      in
        check ("Asn1Path [1]/y resolves second same-tag SEQUENCE sibling",
               case Asn1Path.getTlvWithTarget (Asn1Path.parse "[1]/y", twinTgt, twinTlv) of
                   SOME t => Asn1.equal (Asn1.fromTlv Asn1Config.der t, Asn1Build.utf8String "hit")
                 | NONE => false);
        check ("Asn1Path parses >31-bit tag number @app(99999999999)",
               Asn1Path.toString bigTagPath = "@app(99999999999)")
      end
    end

  val suite = Test.describe "asn1/combinators" [
    Test.it "asn1build-validation" testBuildValidation,
    Test.it "asn1path-addressing" testPaths
  ]
end

structure Asn1CombinatorsTestMain = Main (struct val name = "asn1/combinators" val tests = Asn1CombinatorsTest.suite end)
val () = Asn1CombinatorsTestMain.main ()
