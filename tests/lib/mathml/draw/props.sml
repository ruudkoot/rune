(* libraries: test/unit test/property font mathml mathml/draw *)
(* QuickCheck property tests for lib/mathml/draw layout invariants. *)
structure MathmlDrawPropsTests =
struct
  val cfg = {
    tests = 30, maxSize = 24, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261215 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbIdent : string Arb.arb = {
    gen = Gen.map (fn cs => String.implode (List.map (fn i => Char.chr (97 + i)) cs))
            (Gen.listOf (Gen.intRange (1, 8)) (Gen.intRange (0, 25))),
    co = Co.string,
    show = fn s => s,
    eq = SOME (op=)
  }

  val arbSmallInt = Arb.intRange (~100, 100)

  fun propLayoutFinite () =
    let val book = FontBook.default ()
    in
      Expect.that ("OpenType MATH layout always produces finite non-negative box dimensions",
        Check.passed (Check.check cfg "mathml-layout-finite" (Prop.forAll (Arb.pair (arbIdent, arbSmallInt)) (fn (v, n) =>
          let
            val doc = MathmlBuild.math MathmlTypes.Inline [
              MathmlBuild.mrow [MathmlBuild.mi v, MathmlBuild.mo "+", MathmlBuild.mn (Int.toString (Int.abs n))]
            ]
            val b = MathmlLayout.layout (book, MathmlLayout.defaultConfig) doc
            val sc = MathmlDraw.boxToDraw {paddingPt = 2.0, background = NONE} b
          in
            Prop.holds (
              Real.isFinite (#widthPt b) andalso #widthPt b >= 0.0
              andalso Real.isFinite (#ascentPt b) andalso #ascentPt b >= 0.0
              andalso Real.isFinite (#descentPt b) andalso #descentPt b >= 0.0
              andalso Real.isFinite (#widthPt sc) andalso #widthPt sc >= 1.0
              andalso Real.isFinite (#heightPt sc) andalso #heightPt sc >= 1.0)
          end))))
    end

  fun propScriptsNoDoubledBaseWidth () =
    let val book = FontBook.default ()
    in
      Expect.that ("msup width never doubles base width across arbitrary identifiers and exponents",
        Check.passed (Check.check cfg "mathml-scripts-width" (Prop.forAll (Arb.pair (arbIdent, arbSmallInt)) (fn (v, n) =>
          let
            val baseNode = MathmlBuild.mi v
            val supNode = MathmlBuild.mn (Int.toString (Int.abs n))
            val bBase = MathmlLayout.layoutNode (book, MathmlLayout.defaultConfig, MathmlTypes.Inline) baseNode
            val bSup = MathmlLayout.layoutNode (book, MathmlLayout.defaultConfig, MathmlTypes.Inline) supNode
            val bComb = MathmlLayout.layoutNode (book, MathmlLayout.defaultConfig, MathmlTypes.Inline) (MathmlBuild.msup (baseNode, supNode))
          in
            Prop.holds (
              #widthPt bComb >= #widthPt bBase
              andalso #widthPt bComb < #widthPt bBase + #widthPt bSup + 8.0)
          end))))
    end

  val tests =
    Test.describe "mathml/draw/props"
      [Test.it "layout-finite" propLayoutFinite,
       Test.it "scripts-no-doubled-base-width" propScriptsNoDoubledBaseWidth]
end

structure MathmlDrawPropsMain = Main (struct val name = "mathml/draw/props" val tests = MathmlDrawPropsTests.tests end)
val () = MathmlDrawPropsMain.main ()
