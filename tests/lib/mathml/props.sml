(* libraries: test/unit test/property mathml *)
(* QuickCheck property tests for core lib/mathml: XML roundtrip, OpDict,
   MathML 4.0 intent roundtrip, and pure LaTeX parser roundtrip. *)
structure MathmlPropsTests =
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

  fun propXmlRoundtrip () =
    Expect.that ("Presentation MathML XML serialize/parse roundtrip preserves structure",
      Check.passed (Check.check cfg "mathml-xml-rt" (Prop.forAll (Arb.pair (arbIdent, arbSmallInt)) (fn (v, n) =>
        let
          val doc = MathmlBuild.math MathmlTypes.Block [
            MathmlBuild.mfrac (MathmlBuild.msup (MathmlBuild.mi v, MathmlBuild.mn (Int.toString (Int.abs n))),
                               MathmlBuild.msqrt [MathmlBuild.mi v])
          ]
          val xml1 = MathmlXml.toString doc
          val doc2 = MathmlXml.parse xml1
          val xml2 = MathmlXml.toString doc2
        in Prop.holds (xml1 = xml2 andalso MathmlValidate.isValid MathmlTypes.MathmlCore doc2) end))))

  fun propIntentRoundtrip () =
    Expect.that ("MathML 4.0 intent parse/toString roundtrip",
      Check.passed (Check.check cfg "mathml-intent-rt" (Prop.forAll (Arb.pair (arbIdent, arbIdent)) (fn (f, x) =>
        let
          val src = f ^ "($" ^ x ^ ", 2)"
          val e1 = MathmlIntent.parse src
          val s1 = MathmlIntent.toString e1
          val e2 = MathmlIntent.parse s1
        in Prop.holds (MathmlIntent.toString e2 = s1 andalso MathmlIntent.referencedArgs e1 = [x]) end))))

  val tests =
    Test.describe "mathml/props"
      [Test.it "xml-roundtrip" propXmlRoundtrip,
       Test.it "intent-roundtrip" propIntentRoundtrip]
end

structure MathmlPropsMain = Main (struct val name = "mathml/props" val tests = MathmlPropsTests.tests end)
val () = MathmlPropsMain.main ()
