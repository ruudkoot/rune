(* libraries: test/unit test/property xml calendar formula odf/package *)
(* QuickCheck property tests for lib/odf invariants:
   - OdfOdt section 6.1.2 whitespace encode/decode inverse law
   - Formula OpenFormula/ExcelA1 parse, roundtrip, and shift inverse law
   - OdfUnit ISO 8601 duration roundtrip
   - OdfPackage Flat XML roundtrip and offset-30 mimetype invariant
   (docs/plans/lib/odf.md, M11). *)
structure OdfPropTests =
struct
  val cfg = {
    tests = 100, maxSize = 20, maxDiscards = 400, maxShrinks = 30,
    seed = SOME (0w20261214 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  fun propOk (label, prop) =
    Expect.that (label, Check.passed (Check.check cfg label prop))

  fun runProps () =
    let
      val alphabet = Vector.fromList [#"a", #"b", #" ", #" ", #" ", #"\t", #"\n", #"1"]
      val wsStrArb = {
        gen = Gen.map (fn idxs => String.implode (List.map (fn i => Vector.sub (alphabet, i)) idxs))
                (Gen.listOf (Gen.intRange (0, 24)) (Gen.intRange (0, 7))),
        co = Co.string,
        show = Show.string,
        eq = SOME (op=)
      }

      val () = propOk ("ODF sec 6.1.2 whitespace encode/decode inverse",
        Prop.forAll wsStrArb (fn s =>
          Prop.holds (OdfOdt.decodeWhitespaceNodes (OdfOdt.encodeWhitespaceNodes s) = s)))

      val coordArb = Arb.pair (Arb.intRange (1, 100), Arb.intRange (1, 50))
      val () = propOk ("Formula OpenFormula shift inverse & ExcelA1 roundtrip",
        Prop.forAll coordArb (fn (r, c) =>
          let
            val colL = Formula.colToLetters (c - 1)
            val src = "of:=SUM([." ^ colL ^ Int.toString r ^ ":." ^ Formula.colToLetters (c + 1) ^ Int.toString (r + 3) ^ "];10)"
            val e = Formula.parse Formula.OpenFormula src
            val rt = Formula.toString Formula.OpenFormula (Formula.parse Formula.OpenFormula (Formula.toString Formula.OpenFormula e))
            val exRt = Formula.toString Formula.OpenFormula (Formula.parse Formula.ExcelA1 (Formula.toString Formula.ExcelA1 e))
            val sh = Formula.shift {dRow = ~5, dCol = ~2} (Formula.shift {dRow = 5, dCol = 2} e)
          in
            Prop.holds (rt = src andalso exRt = src andalso Formula.toString Formula.OpenFormula sh = src)
          end))

      val secArb = Arb.intRange (0, 500000)
      val () = propOk ("OdfUnit ISO 8601 duration roundtrip",
        Prop.forAll secArb (fn secs =>
          let
            val d = DateTime.durationFromSeconds (IntInf.fromInt secs)
            val s = OdfUnit.formatIsoDuration d
          in
            Prop.holds (OdfUnit.parseIsoDuration s = SOME d)
          end))

      val () = propOk ("OdfPackage Flat XML & offset-30 invariant",
        Prop.forAll wsStrArb (fn txt =>
          let
            val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
            val () = OdfOdt.appendParagraph ed {text = txt, styleName = NONE}
            val bv = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
            val () = OdfOdt.closeEditor ed
            val p = OdfPackage.openBytes bv
            val ok30 = OdfPackage.mimetypeOffset30Ok p
            val flat = OdfPackage.toFlatXml p
            val fp = OdfPackage.fromFlatXml flat
            val got = Odf.extractText fp
            val () = OdfPackage.close p
          in
            Prop.holds (ok30 andalso got = txt)
          end))

      val () = propOk ("OdfOdsStream & OdfOds whitespace roundtrip inverse",
        Prop.forAll wsStrArb (fn txt =>
          let
            val (sw, done) = OdfOdsStream.writeToBytes {
              version = OdfNs.V1_3,
              zipOptions = #zipOptions OdfPackage.defaultWriteOptions
            }
            val shw = OdfOdsStream.beginSheet sw "S"
            val () = OdfOdsStream.writeRow shw [OdfOds.CellString txt]
            val () = OdfOdsStream.endSheet shw
            val () = OdfOdsStream.finishWriter sw
            val p = OdfPackage.openBytes (done ())
            val gotStream =
              OdfOdsStream.foldRows OdfOds.defaultReadLimits p
                (fn (r, _) => case #cells r of c :: _ => #displayText c | [] => "") ""
            val gotDom =
              case OdfOds.readCell (OdfOds.fromPackage p, "S", 1, 1) of
                SOME c => #displayText c
              | NONE => ""
            val () = OdfPackage.close p
          in
            Prop.holds (gotStream = txt andalso gotDom = txt)
          end))

      val () = propOk ("OdfOdp & OdfDraw slide whitespace roundtrip inverse",
        Prop.forAll wsStrArb (fn txt =>
          let
            val ed = OdfOdp.createPresentationEditor {version = OdfNs.V1_3}
            val _ = OdfOdp.addTitleAndBodySlide ed {name = "P1", title = txt, bullets = [], notes = NONE}
            val bv = OdfOdp.commitToBytes OdfPackage.defaultWriteOptions ed
            val () = OdfOdp.closeEditor ed
            val d = OdfOdp.openBytes bv
            val got = OdfOdp.extractText d
            val () = OdfOdp.close d
          in
            Prop.holds (got = txt)
          end))
    in () end

  val tests =
    Test.describe "odf/props" [Test.it "quickcheck-properties" runProps]
end

structure OdfPropTestsMain = Main (struct val name = "odf/props" val tests = OdfPropTests.tests end)
val () = OdfPropTestsMain.main ()
