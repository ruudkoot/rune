(* libraries: test/unit tensor math/float autograd *)
(* Black-box acceptance tests for M1 autograd special-function primitives:
   Autograd.lgamma, digamma, lbeta (including broadcasting), erfc, logit, logNdtr
   (including deep negative tail x = -25.0):
   1. Primal parity with Special.*.
   2. First-order GradCheck.check (< 1e-7) against central finite differences.
   3. Second-order GradCheck.checkSecondOrder, gradWithGraph, hessian, and hvp
      parity against analytical second derivatives and mixed partials. *)
structure AutogradSpecialTests =
struct
  structure A = Autograd
  structure GC = GradCheck
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun tensorApprox (eps : real, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun sumAll (v : A.f64) : A.f64 =
    A.sum {axes = NONE, keepdims = false} v

  fun checkFirstOrder (name : string, f : A.f64 list -> A.f64, xs : T.f64 list) : unit =
    let
      val res = GC.check GC.defaultOpts f xs
    in
      check (name ^ " GradCheck < 1e-7",
        #ok res andalso #maxAbsErr res < 1.0e~7)
    end

  fun checkSecondOrderAll (name : string,
                           opFn : A.f64 -> A.f64,
                           d2ExactFn : real -> real,
                           x : T.f64) : unit =
    let
      fun scalarLoss (v : A.f64) : A.f64 = sumAll (opFn v)
      val n = T.size x
      val vDir = T.tabulate D.f64 (T.shape x, fn [i] => 0.4 * Real.fromInt (i + 1) - 0.3 | _ => 1.0)
      val g2Graph = A.grad (fn z => sumAll (A.gradWithGraph scalarLoss z)) x
      val hess = A.hessian scalarLoss x
      val hv = A.hvp scalarLoss (x, vDir)
      val secRes = GC.checkSecondOrder GC.defaultSecondOrderOpts scalarLoss x
      val xList = T.toList x
      val d2ExpectedDiag = List.map d2ExactFn xList
      val expectedHess =
        T.tabulate D.f64 ([n, n], fn [i, j] => if i = j then List.nth (d2ExpectedDiag, i) else 0.0 | _ => 0.0)
      val expectedG2 = T.fromList D.f64 ([n], d2ExpectedDiag)
      val expectedHv =
        T.fromList D.f64 ([n], ListPair.map (fn (d2, vi) => d2 * vi) (d2ExpectedDiag, T.toList vDir))
    in
      check (name ^ " gradWithGraph 2nd-order == analytical",
        tensorApprox (1.0e~10, g2Graph, expectedG2));
      check (name ^ " hessian == analytical diagonal",
        T.shape hess = [n, n] andalso tensorApprox (1.0e~10, hess, expectedHess));
      check (name ^ " hvp == analytical H*v",
        tensorApprox (1.0e~10, hv, expectedHv));
      check (name ^ " GradCheck.checkSecondOrder",
        #ok secRes andalso #maxAbsErr secRes < 1.0e~3)
    end

  fun testLgammaAndDigamma () =
    let
      val xPos = T.fromList D.f64 ([3], [0.6, 1.5, 4.2])
      val xNeg = T.fromList D.f64 ([2], [~0.4, ~1.3])
      val lgPrimal = A.primal (A.lgamma (A.const xPos))
      val dgPrimal = A.primal (A.digamma (A.const xPos))
      val lgRef = T.fromList D.f64 ([3], List.map Special.lgamma (T.toList xPos))
      val dgRef = T.fromList D.f64 ([3], List.map Special.digamma (T.toList xPos))
    in
      check ("lgamma primal matches Special.lgamma", tensorApprox (1.0e~13, lgPrimal, lgRef));
      check ("digamma primal matches Special.digamma", tensorApprox (1.0e~13, dgPrimal, dgRef));

      checkFirstOrder ("lgamma positive", fn [vx] => sumAll (A.lgamma vx) | _ => raise Fail "arity", [xPos]);
      checkFirstOrder ("lgamma negative non-int", fn [vx] => sumAll (A.lgamma vx) | _ => raise Fail "arity", [xNeg]);
      checkFirstOrder ("digamma positive", fn [vx] => sumAll (A.digamma vx) | _ => raise Fail "arity", [xPos]);
      checkFirstOrder ("digamma negative non-int", fn [vx] => sumAll (A.digamma vx) | _ => raise Fail "arity", [xNeg]);

      checkSecondOrderAll ("lgamma (d2 = trigamma)", A.lgamma, Special.trigamma, xPos);
      checkSecondOrderAll ("lgamma negative non-int", A.lgamma, Special.trigamma, xNeg);
      checkSecondOrderAll ("digamma (d2 = polygamma 2)", A.digamma, fn r => Special.polygamma (2, r), xPos);
      checkSecondOrderAll ("digamma negative non-int", A.digamma, fn r => Special.polygamma (2, r), xNeg)
    end

  fun testLbetaAndBroadcasting () =
    let
      (* 1. Same-shape [3] lbeta *)
      val a3 = T.fromList D.f64 ([3], [0.8, 2.3, 5.1])
      val b3 = T.fromList D.f64 ([3], [1.4, 3.2, 0.9])
      val lbPrimal = A.primal (A.lbeta (A.const a3, A.const b3))
      val lbRef = T.fromList D.f64 ([3], ListPair.map Special.lbeta (T.toList a3, T.toList b3))

      (* 2. Broadcasted [2, 3] with [1, 3] and scalar [] with [3] *)
      val a23 = T.fromList D.f64 ([2, 3], [0.7, 1.5, 3.2, 2.1, 0.9, 4.4])
      val b13 = T.fromList D.f64 ([1, 3], [1.2, 2.4, 0.8])
      val aSc = T.scalar D.f64 2.5
      val lbBroadPrimal = A.primal (A.lbeta (A.const a23, A.const b13))
      val lbBroadRef = T.tabulate D.f64 ([2, 3], fn [i, j] =>
        Special.lbeta (T.get (a23, [i, j]), T.get (b13, [0, j])) | _ => 0.0)

      (* 3. Analytical [2, 2] Hessian & mixed partials for scalar lbeta(a, b) *)
      val ab0 = T.fromList D.f64 ([2], [1.7, 2.9])
      fun fPair (vab : A.f64) : A.f64 =
        let
          val va = A.slice (vab, [T.Idx 0])
          val vb = A.slice (vab, [T.Idx 1])
        in
          A.lbeta (va, vb)
        end
      val aVal = 1.7
      val bVal = 2.9
      val triA = Special.trigamma aVal
      val triB = Special.trigamma bVal
      val triAB = Special.trigamma (aVal + bVal)
      val expectedH = T.fromList D.f64 ([2, 2], [
        triA - triAB, ~triAB,
        ~triAB, triB - triAB
      ])
      val hPair = A.hessian fPair ab0
      val vPair = T.fromList D.f64 ([2], [0.6, ~0.8])
      val hvPair = A.hvp fPair (ab0, vPair)
      val expectedHvPair = T.reshape (Blas.matmul (expectedH, T.reshape (vPair, [2, 1])), [2])
      val secPair = GC.checkSecondOrder GC.defaultSecondOrderOpts fPair ab0

      (* 4. Broadcasted 2nd-order AD: lbeta([2, 1], [1, 3]) *)
      val a21 = T.fromList D.f64 ([2, 1], [1.3, 2.7])
      fun fBroad2 (va : A.f64) : A.f64 =
        sumAll (A.lbeta (va, A.const b13))
      val secBroad = GC.checkSecondOrder GC.defaultSecondOrderOpts fBroad2 a21
      val hBroad = A.hessian fBroad2 a21
    in
      check ("lbeta primal matches Special.lbeta", tensorApprox (1.0e~13, lbPrimal, lbRef));
      check ("lbeta broadcasted primal shape [2, 3]",
        T.shape lbBroadPrimal = [2, 3] andalso tensorApprox (1.0e~13, lbBroadPrimal, lbBroadRef));
      checkFirstOrder ("lbeta same-shape",
        fn [va, vb] => sumAll (A.lbeta (va, vb)) | _ => raise Fail "arity", [a3, b3]);
      checkFirstOrder ("lbeta broadcasted [2,3] x [1,3]",
        fn [va, vb] => sumAll (A.lbeta (va, vb)) | _ => raise Fail "arity", [a23, b13]);
      checkFirstOrder ("lbeta broadcasted scalar x [3]",
        fn [va, vb] => sumAll (A.lbeta (va, vb)) | _ => raise Fail "arity", [aSc, b3]);
      check ("lbeta [2, 2] Hessian & mixed partials match trigamma formula",
        T.shape hPair = [2, 2] andalso tensorApprox (1.0e~11, hPair, expectedH));
      check ("lbeta hvp matches analytical H*v",
        tensorApprox (1.0e~11, hvPair, expectedHvPair));
      check ("lbeta GradCheck.checkSecondOrder",
        #ok secPair andalso #maxAbsErr secPair < 1.0e~4);
      check ("lbeta broadcasted 2nd-order GradCheck & Hessian shape",
        T.shape hBroad = [2, 1, 2, 1]
        andalso #ok secBroad andalso #maxAbsErr secBroad < 1.0e~4)
    end

  fun testErfcLogitAndLogNdtr () =
    let
      val pi = Math.pi
      val twoOverSqrtPi = 2.0 / Math.sqrt pi
      val xErfc = T.fromList D.f64 ([3], [~0.7, 0.2, 1.3])
      val xLogit = T.fromList D.f64 ([3], [0.15, 0.5, 0.85])
      val xNdtr = T.fromList D.f64 ([3], [~3.2, 0.0, 2.5])
      val xDeep = T.fromList D.f64 ([2], [~25.0, ~12.0])

      fun d2Erfc x = (4.0 * x / Math.sqrt pi) * Math.exp (~x * x)
      fun d2Logit p =
        let val pq = p * (1.0 - p)
        in (2.0 * p - 1.0) / (pq * pq) end
      fun mills x =
        if x >= 0.0 then
          Math.exp (~0.5 * x * x) / (Math.sqrt (2.0 * pi) * (0.5 * Special.erfc (~x / Math.sqrt 2.0)))
        else
          Math.sqrt (2.0 / pi) / Special.erfcx (~x / Math.sqrt 2.0)
      fun d2LogNdtr x =
        let val r = mills x
        in ~(r * (x + r)) end

      val d1Deep = A.grad (fn v => sumAll (A.logNdtr v)) xDeep
      val expectedD1Deep = T.fromList D.f64 ([2], List.map mills (T.toList xDeep))
      val g2Deep = A.grad (fn v => sumAll (A.gradWithGraph (fn z => sumAll (A.logNdtr z)) v)) xDeep
      val expectedD2Deep = T.fromList D.f64 ([2], List.map d2LogNdtr (T.toList xDeep))
      val deepFirstRes = GC.check GC.defaultOpts (fn [v] => sumAll (A.logNdtr v) | _ => raise Fail "arity") [xDeep]
      val deepSecRes = GC.checkSecondOrder GC.defaultSecondOrderOpts (fn v => sumAll (A.logNdtr v)) xDeep
    in
      check ("erfc primal matches Special.erfc",
        tensorApprox (1.0e~13, A.primal (A.erfc (A.const xErfc)),
          T.fromList D.f64 ([3], List.map Special.erfc (T.toList xErfc))));
      check ("logit primal matches Special.logit",
        tensorApprox (1.0e~13, A.primal (A.logit (A.const xLogit)),
          T.fromList D.f64 ([3], List.map Special.logit (T.toList xLogit))));
      check ("logNdtr primal matches Special.logNdtr (incl. x=-25)",
        tensorApprox (1.0e~13, A.primal (A.logNdtr (A.const xNdtr)),
          T.fromList D.f64 ([3], List.map Special.logNdtr (T.toList xNdtr)))
        andalso tensorApprox (1.0e~12, A.primal (A.logNdtr (A.const xDeep)),
          T.fromList D.f64 ([2], List.map Special.logNdtr (T.toList xDeep))));

      checkFirstOrder ("erfc", fn [v] => sumAll (A.erfc v) | _ => raise Fail "arity", [xErfc]);
      checkFirstOrder ("logit", fn [v] => sumAll (A.logit v) | _ => raise Fail "arity", [xLogit]);
      checkFirstOrder ("logNdtr moderate", fn [v] => sumAll (A.logNdtr v) | _ => raise Fail "arity", [xNdtr]);
      check ("logNdtr deep tail x=-25,-12 analytic 1st grad & GradCheck < 1e-7",
        tensorApprox (1.0e~10, d1Deep, expectedD1Deep)
        andalso #ok deepFirstRes andalso #maxAbsErr deepFirstRes < 1.0e~7);

      checkSecondOrderAll ("erfc", A.erfc, d2Erfc, xErfc);
      checkSecondOrderAll ("logit", A.logit, d2Logit, xLogit);
      checkSecondOrderAll ("logNdtr moderate", A.logNdtr, d2LogNdtr, xNdtr);
      check ("logNdtr deep tail x=-25,-12 2nd-order analytic & GradCheck",
        tensorApprox (1.0e~10, g2Deep, expectedD2Deep)
        andalso #ok deepSecRes andalso #maxAbsErr deepSecRes < 1.0e~4);
      ignore twoOverSqrtPi
    end

  val tests =
    Test.describe "autograd/special"
      [Test.it "lgamma-and-digamma" testLgammaAndDigamma,
       Test.it "lbeta-and-broadcasting" testLbetaAndBroadcasting,
       Test.it "erfc-logit-and-logNdtr" testErfcLogitAndLogNdtr]
end

structure AutogradSpecialTestsMain =
  Main (struct val name = "autograd/special" val tests = AutogradSpecialTests.tests end)
val () = AutogradSpecialTestsMain.main ()
