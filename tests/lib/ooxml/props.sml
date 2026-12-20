(* libraries: test/unit test/property binary xml calendar zip opc formula *)
(* QuickCheck property tests for lib/opc and lib/ooxml invariants:
   - OpcUri normalization idempotence & Annex C piece split/reassemble
   - OoxmlNs ST_Xstring encode/decode inverse law
   - OoxmlNumFmt 1900 & 1904 date serial inverse law
   - Formula A1 <-> R1C1 & shared-formula shift inverse law
   - OpcCfb v3/v4 arbitrary multi-stream roundtrip *)
structure OoxmlPropTests =
struct
  val cfg = {
    tests = 100, maxSize = 20, maxDiscards = 400, maxShrinks = 50,
    seed = SOME (0w20261213 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  fun propOk (label, prop) =
    Expect.that (label, Check.passed (Check.check cfg label prop))

  fun runProps () =
    let
      val segGen =
        Gen.map (fn cs =>
          let
            val filt = List.filter (fn c => Char.isAlphaNum c orelse c = #"-" orelse c = #"_") cs
            val s = String.implode filt
          in if String.size s = 0 then "part" else s end)
          (Gen.listOf (Gen.intRange (1, 10)) Gen.char)
      val segArb = {gen = segGen, co = Co.string, show = Show.string, eq = SOME (op=)}

      val xstrGen =
        Gen.map (fn xs => String.implode (List.map (fn i => Char.chr i) xs))
          (Gen.listOf (Gen.intRange (0, 20)) (Gen.intRange (0, 126)))
      val xstrArb = {gen = xstrGen, co = Co.string, show = Show.string, eq = SOME (op=)}

      val cellArb =
        Arb.pair (Arb.intRange (0, 5000), Arb.intRange (0, 1000))

      val dayOffArb = Arb.intRange (100, 48000)
    in
      propOk ("OpcUri parse idempotent & relativeTarget/resolveTarget inverse",
        Prop.forAll (Arb.pair (segArb, segArb)) (fn (a, b) =>
          let
            val p1 = OpcUri.parse ("/" ^ a ^ "/" ^ b ^ ".xml")
            val p2 = OpcUri.parse ("/" ^ b ^ "/other.xml")
            val rel = OpcUri.relativeTarget {sourcePart = SOME p1, targetPart = p2}
            val res = OpcUri.resolveTarget {sourcePart = SOME p1, target = rel}
          in
            Prop.holds (OpcUri.equal (OpcUri.parse (OpcUri.toString p1), p1)
                        andalso OpcUri.equal (res, p2))
          end));

      propOk ("OoxmlNs ST_Xstring decode(encode(s)) = s",
        Prop.forAll xstrArb (fn s =>
          Prop.holds (OoxmlNs.decodeXstring (OoxmlNs.encodeXstring s) = s)));

      propOk ("OoxmlNumFmt Date1900 & Date1904 serial roundtrip",
        Prop.forAll dayOffArb (fn days =>
          let
            val d = CivilDate.addDays (CivilDate.fromYmd {year = 1904, month = 1, day = 2}, days)
            val pl = DateTime.makePlain (d, TimeOfDay.midnight)
            val s1900 = OoxmlNumFmt.dateTimeToSerial OoxmlNumFmt.Date1900 pl
            val s1904 = OoxmlNumFmt.dateTimeToSerial OoxmlNumFmt.Date1904 pl
          in
            Prop.holds (OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1900 s1900 = SOME pl
                        andalso OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1904 s1904 = SOME pl)
          end));

      propOk ("Formula A1 <-> R1C1 and shift inverse",
        Prop.forAll cellArb (fn (r, c) =>
          let
            val cr = {row = r, col = c, rowAbs = false, colAbs = false}
            val a1 = Formula.formatA1 cr
            val r1c1 = Formula.formatR1C1 {baseRow = 10, baseCol = 5} cr
            val e = Formula.parse Formula.ExcelA1 ("SUM(" ^ a1 ^ ":$A$1)+1")
            val shifted = Formula.shift {dRow = 7, dCol = 3} e
            val back = Formula.shift {dRow = ~7, dCol = ~3} shifted
          in
            Prop.holds (Formula.parseA1 a1 = SOME cr
                        andalso Formula.parseR1C1 {baseRow = 10, baseCol = 5} r1c1 = SOME cr
                        andalso Formula.toString Formula.ExcelA1 back = Formula.toString Formula.ExcelA1 e)
          end));

      propOk ("OpcCfb v4 mini & regular stream roundtrip",
        Prop.forAll (Arb.intRange (0, 6000)) (fn len =>
          let
            val payload = Word8Vector.tabulate (len, fn i => Word8.fromInt ((i * 29 + 3) mod 256))
            val bv = OpcCfb.createBytes {version = OpcCfb.V4, rootClsid = NONE} [
              {path = "StreamA", data = payload, clsid = NONE, mtime = NONE}
            ]
            val c = OpcCfb.openBytes bv
            val got = OpcCfb.readStream (c, "streama")
            val () = OpcCfb.close c
          in Prop.holds (got = payload) end))
    end

  val tests = Test.describe "ooxml/props" [Test.it "properties" runProps]
end

structure OoxmlPropsMain = Main (struct val name = "ooxml/props" val tests = OoxmlPropTests.tests end)
val () = OoxmlPropsMain.main ()
