(* libraries: test/unit test/property xml calendar odf/package *)
(* QuickCheck property tests for lib/odf invariants:
   - OdfOdt section 6.1.2 whitespace encode/decode inverse law
   - OdfFormula parse (toString e), Excel A1 roundtrip, and shift inverse law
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
      val () = propOk ("OdfFormula shift inverse & A1 roundtrip",
        Prop.forAll coordArb (fn (r, c) =>
          let
            val colL = OdfFormula.colToLetters c
            val src = "of:=SUM([." ^ colL ^ Int.toString r ^ ":." ^ OdfFormula.colToLetters (c + 2) ^ Int.toString (r + 3) ^ "];10)"
            val e = OdfFormula.parse src
            val rt = OdfFormula.toString (OdfFormula.parse (OdfFormula.toString e))
            val exRt = OdfFormula.toString (OdfFormula.fromExcelA1 (OdfFormula.toExcelA1 e))
            val sh = OdfFormula.shift {dRow = ~5, dCol = ~2} (OdfFormula.shift {dRow = 5, dCol = 2} e)
          in
            Prop.holds (rt = src andalso exRt = src andalso OdfFormula.toString sh = src)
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
    in () end

  val tests =
    Test.describe "odf/props" [Test.it "quickcheck-properties" runProps]
end

structure OdfPropTestsMain = Main (struct val name = "odf/props" val tests = OdfPropTests.tests end)
val () = OdfPropTestsMain.main ()
