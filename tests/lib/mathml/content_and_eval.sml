(* libraries: test/unit binary collections unicode encoding uri entities pretty xml relaxng color geom2d css opentype image font draw svg rational math realinf logic mathml *)
(* Unit tests for MathmlContent (OpenMath CDs, section 4.6 Pragmatic <-> Strict,
   <share> DAG/cycle handling, W3C ctop) and MathmlEval (Rat, Complex, RealBall,
   matrices, sum/product, symbolic diff) (docs/plans/lib/mathml.md, M4-M5). *)
structure MathmlContentEvalTests =
struct
  val check = Expect.that

  fun testPragmaticStrictAndShare () =
    let
      val prag = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/><cn type=\"rational\">1<sep/>3</cn><cn type=\"rational\">1<sep/>6</cn></apply></math>"
      )
      val strictDoc = MathmlContent.documentToStrict MathmlLimits.defaults prag
      val evalRes = MathmlEval.eval MathmlEval.defaultConfig (hd (#body prag))

      (* <share> DAG reuse + cycle detection *)
      val dagDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/><apply id=\"s1\"><times/><cn type=\"integer\">3</cn><cn type=\"integer\">4</cn></apply><share src=\"#s1\"/></apply></math>"
      )
      val dagExp = MathmlContent.expandShares MathmlLimits.defaults dagDoc
      val dagVal = MathmlEval.eval MathmlEval.defaultConfig (hd (#body dagExp))

      val cycDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply id=\"loop\"><plus/><cn type=\"integer\">1</cn><share src=\"#loop\"/></apply></math>"
      )
      val cycBlocked =
        (ignore (MathmlContent.expandShares MathmlLimits.defaults cycDoc); false)
        handle MathmlError.Error {kind = MathmlError.ShareCycle, ...} => true | _ => false

      (* W3C ctop Content -> Presentation *)
      val presDoc = MathmlContent.documentToPresentation MathmlLimits.defaults prag
      val presOk =
        case #body presDoc of
          [MathmlTypes.Mrow {children = [MathmlTypes.Mfrac _, MathmlTypes.Mo _, MathmlTypes.Mfrac _], ...}] => true
        | _ => false
    in
      check ("section 4.6 Pragmatic -> Strict + exact Rational evaluation (1/3 + 1/6 = 1/2)",
             (case evalRes of MathmlEval.VRat r => r = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2) | _ => false)
             andalso MathmlValidate.isValid MathmlTypes.Mathml3StrictContent strictDoc);
      check ("<share> DAG expansion (3*4 + 3*4 = 24) and cycle rejection",
             (case dagVal of MathmlEval.VInt k => k = IntInf.fromInt 24 | _ => false) andalso cycBlocked);
      check ("W3C ctop Content -> Presentation renders rationals as <mfrac>", presOk)
    end

  fun testCertifiedBallMatrixSumAndDiff () =
    let
      (* Certified 128-bit RealBall evaluation of sin(pi/6) = 0.5 *)
      val sinPi6 = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><sin/><apply><divide/><pi/><cn type=\"integer\">6</cn></apply></apply></math>"
      )
      val ball = MathmlEval.evalBall {env = [], precisionBits = 128, limits = MathmlLimits.defaults} (hd (#body sinPi6))
      val mid = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid ball)

      (* Sum_{k=1}^{10} k^2 = 385 *)
      val sumDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><sum/><bvar><ci>k</ci></bvar><lowlimit><cn type=\"integer\">1</cn></lowlimit><uplimit><cn type=\"integer\">10</cn></uplimit>"
        ^ "<apply><power/><ci>k</ci><cn type=\"integer\">2</cn></apply></apply></math>"
      )
      val sumVal = MathmlEval.eval MathmlEval.defaultConfig (hd (#body sumDoc))

      (* 2x2 Matrix determinant det([[3, 8], [4, 6]]) = 18 - 32 = -14 *)
      val detDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><determinant/><matrix><matrixrow><cn type=\"integer\">3</cn><cn type=\"integer\">8</cn></matrixrow>"
        ^ "<matrixrow><cn type=\"integer\">4</cn><cn type=\"integer\">6</cn></matrixrow></matrix></apply></math>"
      )
      val detVal = MathmlEval.eval MathmlEval.defaultConfig (hd (#body detDoc))

      (* Symbolic differentiation: d/dx (x^3 + sin(x)) evaluated at x = 2 -> 3*4 + cos(2) *)
      val fDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<apply><plus/><apply><power/><ci>x</ci><cn type=\"integer\">3</cn></apply><apply><sin/><ci>x</ci></apply></apply></math>"
      )
      val df = MathmlEval.diff {var = "x"} (hd (#body fDoc))
      val dfAt2 = MathmlEval.eval {env = [("x", MathmlEval.VReal 2.0)], precisionBits = 0, limits = MathmlLimits.defaults} df
      val expDf = 12.0 + Math.cos 2.0
    in
      check ("Certified 128-bit RealBall evaluation of sin(pi/6) = 0.5",
             Real.abs (mid - 0.5) < 1e~12);
      check ("Bounded integer summation sum_{k=1..10} k^2 = 385",
             case sumVal of MathmlEval.VInt k => k = IntInf.fromInt 385 | _ => false);
      check ("Matrix determinant det([[3,8],[4,6]]) = -14",
             case detVal of MathmlEval.VInt k => k = IntInf.fromInt ~14 | _ => false);
      check ("Symbolic diff d/dx(x^3 + sin(x)) at x=2 matches 12 + cos(2)",
             case MathmlEval.toReal dfAt2 of SOME v => Real.abs (v - expDf) < 1e~10 | NONE => false)
    end

  val tests =
    Test.describe "mathml/content_and_eval"
      [Test.it "pragmatic-strict-share-and-ctop" testPragmaticStrictAndShare,
       Test.it "certified-ball-matrix-sum-and-diff" testCertifiedBallMatrixSumAndDiff]
end

structure MathmlContentEvalMain = Main (struct val name = "mathml/content_and_eval" val tests = MathmlContentEvalTests.tests end)
val () = MathmlContentEvalMain.main ()
