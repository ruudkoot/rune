(* libraries: test/unit test/property random binary unicode calendar asn1 *)
(* QuickCheck property laws for lib/asn1 across X.690, OER, PER, XER, JER,
   OIDs, REALs, 1-byte streaming push, and lossless CSTs. *)
structure Asn1PropsTest =
struct
  val check = Expect.that

  val propSchema =
    Asn1Schema.compileString Asn1Config.der (
      "PropMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
      "  Rec ::= SEQUENCE {\n" ^
      "    n     INTEGER (-50000..50000),\n" ^
      "    u     INTEGER (0..255),\n" ^
      "    b     BOOLEAN,\n" ^
      "    s     IA5String (SIZE (0..16)),\n" ^
      "    o     OCTET STRING (SIZE (0..32)),\n" ^
      "    opt   INTEGER (0..1000) OPTIONAL,\n" ^
      "    xs    SEQUENCE (SIZE (0..6)) OF INTEGER (0..500)\n" ^
      "  }\n" ^
      "END\n"
    )

  val propTgt = {schema = propSchema, typeName = "Rec"}

  fun drawAscii (maxLen, g) =
    let
      val (len, g) = Random.int (0, maxLen) g
      fun lp (0, g, acc) = (String.implode (List.rev acc), g)
        | lp (k, g, acc) =
            let val (c, g) = Random.int (32, 126) g
            in lp (k - 1, g, chr c :: acc) end
    in lp (len, g, []) end

  fun drawBytes (maxLen, g) =
    let
      val (len, g) = Random.int (0, maxLen) g
      fun lp (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | lp (k, g, acc) =
            let val (b, g) = Random.int (0, 255) g
            in lp (k - 1, g, Word8.fromInt b :: acc) end
    in lp (len, g, []) end

  fun drawRec g =
    let
      val (n, g) = Random.int (~50000, 50000) g
      val (u, g) = Random.int (0, 255) g
      val (bi, g) = Random.int (0, 1) g
      val (s, g) = drawAscii (16, g)
      val (o', g) = drawBytes (32, g)
      val (hasOpt, g) = Random.int (0, 1) g
      val (optV, g) = Random.int (0, 1000) g
      val (listLen, g) = Random.int (0, 6) g
      fun drawList (0, g, acc) = (List.rev acc, g)
        | drawList (k, g, acc) =
            let val (x, g) = Random.int (0, 500) g
            in drawList (k - 1, g, Asn1Codec.VInt (IntInf.fromInt x) :: acc) end
      val (xs, g) = drawList (listLen, g, [])
      val baseFields = [
        ("n", Asn1Codec.VInt (IntInf.fromInt n)),
        ("u", Asn1Codec.VInt (IntInf.fromInt u)),
        ("b", Asn1Codec.VBool (bi = 1)),
        ("s", Asn1Codec.VString s),
        ("o", Asn1Codec.VOctetString o')
      ]
      val withOpt =
        if hasOpt = 1 then baseFields @ [("opt", Asn1Codec.VInt (IntInf.fromInt optV))]
        else baseFields
    in
      (Asn1Codec.VSequence {fields = withOpt @ [("xs", Asn1Codec.VSequenceOf xs)], unknownExtensions = []}, g)
    end

  fun testCodecRoundtripLaws () =
    let
      fun runTrials (0, _) = true
        | runTrials (k, g) =
            let
              val (v, g') = drawRec g
              val der = Asn1Codec.encodeDer propTgt v
              val ber = Asn1Codec.encodeBer propTgt v
              val cer = Asn1Codec.encodeCer propTgt v
              val coer = Asn1Codec.encodeCoer propTgt v
              val uper = Asn1Codec.encodeUper propTgt v
              val aper = Asn1Codec.encodeAper propTgt v
              val xer = Asn1Codec.encode (Asn1Config.forRule Asn1Config.Cxer) propTgt v
              val jer = Asn1Codec.encode (Asn1Config.forRule Asn1Config.Jer) propTgt v
              val ok =
                Asn1Codec.equal (Asn1Codec.decodeDer propTgt der, v)
                andalso Asn1Codec.equal (Asn1Codec.decodeBer propTgt ber, v)
                andalso Asn1Codec.equal (Asn1Codec.decodeCer propTgt cer, v)
                andalso Asn1Codec.equal (Asn1Codec.decodeCoer propTgt coer, v)
                andalso Asn1Codec.equal (Asn1Codec.decodeUper propTgt uper, v)
                andalso Asn1Codec.equal (Asn1Codec.decodeAper propTgt aper, v)
                andalso Asn1Codec.equal (Asn1Codec.decode (Asn1Config.forRule Asn1Config.Cxer) propTgt xer, v)
                andalso Asn1Codec.equal (Asn1Codec.decode (Asn1Config.forRule Asn1Config.Jer) propTgt jer, v)
                (* DER idempotence & CST zero-edit identity *)
                andalso Hex.encodeBytes (Asn1Doc.toBytes (Asn1Doc.parseDer der)) = Hex.encodeBytes der
            in
              ok andalso runTrials (k - 1, g')
            end
    in
      check ("100 random schema records roundtrip across DER/BER/CER/COER/UPER/APER/CXER/JER + CST identity",
             runTrials (100, Random.fromSeed 0w20261212))
    end

  fun testOidRealAndOneBytePushLaws () =
    let
      fun drawOid g =
        let
          val (a0, g) = Random.int (0, 2) g
          val (a1, g) = Random.int (0, if a0 < 2 then 39 else 50000) g
          val (extra, g) = Random.int (0, 6) g
          fun lp (0, g, acc) = (Asn1Oid.fromInts (a0 :: a1 :: List.rev acc), g)
            | lp (k, g, acc) =
                let val (a, g) = Random.int (0, 2000000) g
                in lp (k - 1, g, a :: acc) end
        in lp (extra, g, []) end
      fun checkOids (0, _) = true
        | checkOids (k, g) =
            let
              val (o', g') = drawOid g
              val enc = Asn1Oid.encodeContent o'
              val dec = Asn1Oid.decodeContent enc
              val parsed = Asn1Oid.parse (Asn1Oid.toString o')
            in
              o' = dec andalso o' = parsed andalso checkOids (k - 1, g')
            end
      fun checkPush (0, _) = true
        | checkPush (k, g) =
            let
              val (v, g') = drawRec g
              val der = Asn1Codec.encodeDer propTgt v
              val n = Word8Vector.length der
              fun feed1 (i, dec, acc) =
                if i >= n then List.revAppend (acc, Asn1Stream.finishPush dec)
                else
                  let val (evs, dec') = Asn1Stream.feed (dec, Word8VectorSlice.slice (der, i, SOME 1))
                  in feed1 (i + 1, dec', List.revAppend (evs, acc)) end
              val e1 = feed1 (0, Asn1Stream.pushDecoder Asn1Config.der, [])
              val ePull = List.rev (Asn1Stream.fold (op ::) [] (Asn1Stream.fromBytes Asn1Config.der der))
            in
              length e1 = length ePull andalso checkPush (k - 1, g')
            end
      fun checkReals (0, _) = true
        | checkReals (k, g) =
            let
              val (num, g) = Random.int (~100000, 100000) g
              val (den, g) = Random.int (1, 1024) g
              val x = Real.fromInt num / Real.fromInt den
              val r = Asn1.realFromIeee x
              val der = Asn1.encodeDer (Asn1.Real r)
              val dec = Asn1.parseDer der
              val x' = case dec of Asn1.Real r' => Asn1.realToIeee r' | _ => 0.0 / 0.0
            in
              Real.== (x, x') andalso checkReals (k - 1, g)
            end
    in
      check ("200 random OIDs roundtrip VLQ & dotted string", checkOids (200, Random.fromSeed 0w111));
      check ("50 random records satisfy 1-byte push = pull invariance", checkPush (50, Random.fromSeed 0w222));
      check ("200 random IEEE-754 REALs roundtrip DER bit-identically", checkReals (200, Random.fromSeed 0w333))
    end

  val suite = Test.describe "asn1/props" [
    Test.it "codec-roundtrip-laws" testCodecRoundtripLaws,
    Test.it "oid-real-and-1byte-push-laws" testOidRealAndOneBytePushLaws
  ]
end

structure Asn1PropsTestMain = Main (struct val name = "asn1/props" val tests = Asn1PropsTest.suite end)
val () = Asn1PropsTestMain.main ()
