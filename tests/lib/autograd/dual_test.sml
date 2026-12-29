(* libraries: test/unit test/property random math/float tensor autograd *)
(* Black-box acceptance & QuickCheck property tests for Dual (1st-order dual
   numbers, 2nd-order hyper-dual numbers across all transcendentals) and
   TensorDual (jvp, jvpList, jacfwd, customJvp, customJvpList on F64 & F32). *)
structure AutogradDualTests =
struct
  structure E = AutogradError
  structure D = Dual
  structure TD = TensorDual
  structure T = Tensor
  structure TDt = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun tScale (s : real, t : T.f64) : T.f64 = T.mul (T.scalar TDt.f64 s, t)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x

  fun vecApprox (eps, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun vecApprox32 (eps, t1 : T.f32, t2 : T.f32) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, r32To64 a, r32To64 b)) (T.toList t1, T.toList t2)

  fun isErr (expected : E.error_code) (E.AutogradError {code, ...}) = code = expected
    | isErr _ _ = false

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun testScalarDualTranscendentals () =
    let
      val h = 1.0e~6
      fun fd1 (f : real -> real) x = (f (x + h) - f (x - h)) / (2.0 * h)
      fun checkUnary (name, fD : D.t -> D.t, fR : real -> real, x : real) =
        let
          val (y, dy) = D.valueAndDeriv fD x
          val d1 = D.deriv fD x
          val num = fd1 fR x
        in
          check ("Dual." ^ name ^ " primal & deriv",
            approx (1.0e~12, y, fR x)
            andalso approx (1.0e~12, dy, d1)
            andalso approx (1.0e~7, dy, num))
        end
      val pi = Math.pi
      val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * pi)
      fun phi x = 0.5 * (1.0 + Special.erf (x / Math.sqrt 2.0))
      val unaryCases = [
        ("neg", D.neg, fn x => ~x, 1.3),
        ("abs+", D.abs, Real.abs, 1.7),
        ("abs-", D.abs, Real.abs, ~1.7),
        ("scale", fn z => D.scale (2.5, z), fn x => 2.5 * x, ~0.8),
        ("powReal", fn z => D.powReal (z, 3.5), fn x => Math.pow (x, 3.5), 1.4),
        ("exp", D.exp, Math.exp, 0.7),
        ("expm1", D.expm1, fn x => Math.exp x - 1.0, 1.0e~4),
        ("ln", D.ln, Math.ln, 1.9),
        ("log1p", D.log1p, fn x => Math.ln (1.0 + x), 1.0e~4),
        ("sqrt", D.sqrt, Math.sqrt, 2.25),
        ("sin", D.sin, Math.sin, 0.9),
        ("cos", D.cos, Math.cos, 0.9),
        ("tan", D.tan, Math.tan, 0.6),
        ("asin", D.asin, Math.asin, 0.45),
        ("acos", D.acos, Math.acos, ~0.35),
        ("atan", D.atan, Math.atan, 1.2),
        ("sinh", D.sinh, Math.sinh, 0.8),
        ("cosh", D.cosh, Math.cosh, 0.8),
        ("tanh", D.tanh, Math.tanh, ~0.7),
        ("erf", D.erf, Special.erf, 0.65),
        ("lgamma", D.lgamma, Special.lgamma, 2.4),
        ("sigmoid", D.sigmoid, fn x => 1.0 / (1.0 + Math.exp (~x)), ~0.9),
        ("softplus", D.softplus, fn x => Math.ln (1.0 + Math.exp x), 1.1),
        ("gelu", D.gelu, fn x => x * phi x, 0.5)
      ]
      val () = List.app checkUnary unaryCases
      (* Binary ops & constructors *)
      val c = D.const 3.0
      val v = D.var 2.0
      val m = D.make (5.0, 4.0)
      val at2 = D.atan2 (D.make (1.5, 1.0), D.make (2.0, ~0.5))
      val numAt2 = (Math.atan2 (1.5 + h, 2.0 - 0.5 * h) - Math.atan2 (1.5 - h, 2.0 + 0.5 * h)) / (2.0 * h)
      val pw = D.pow (D.var 2.0, D.make (3.0, 0.5))
      val gs = D.gradScalar (fn [x, y, z] => D.add (D.mul (x, y), D.sin z) | _ => D.const 0.0) [2.0, 3.0, 0.7]
      val geluDeriv = D.deriv D.gelu 0.5
      val expGeluDeriv = phi 0.5 + 0.5 * invSqrt2Pi * Math.exp (~0.5 * 0.5 * 0.5)
    in
      check ("Dual constructors & arithmetic",
        approx (1.0e~12, D.primal c, 3.0) andalso approx (1.0e~12, D.tangent c, 0.0)
        andalso approx (1.0e~12, D.primal v, 2.0) andalso approx (1.0e~12, D.tangent v, 1.0)
        andalso approx (1.0e~12, D.primal (D.divOp (m, v)), 2.5)
        andalso approx (1.0e~12, D.tangent (D.divOp (m, v)), (4.0 * 2.0 - 5.0 * 1.0) / 4.0)
        andalso approx (1.0e~12, D.primal (D.sub (m, v)), 3.0)
        andalso approx (1.0e~12, D.tangent (D.sub (m, v)), 3.0));
      check ("Dual atan2 & pow & gelu exact",
        approx (1.0e~12, D.primal at2, Math.atan2 (1.5, 2.0))
        andalso approx (1.0e~7, D.tangent at2, numAt2)
        andalso approx (1.0e~12, D.primal pw, 8.0)
        andalso approx (1.0e~12, D.tangent pw, 8.0 * (3.0 / 2.0 + 0.5 * Math.ln 2.0))
        andalso approx (1.0e~12, geluDeriv, expGeluDeriv));
      check ("Dual.gradScalar",
        approx (1.0e~12, List.nth (gs, 0), 3.0)
        andalso approx (1.0e~12, List.nth (gs, 1), 2.0)
        andalso approx (1.0e~12, List.nth (gs, 2), Math.cos 0.7))
    end

  fun testHyperDuals () =
    let
      val h = 1.0e~4
      fun fd2 (f : real -> real) x = (f (x + h) - 2.0 * f x + f (x - h)) / (h * h)
      fun checkH (name, fH : D.hyper -> D.hyper, fR : real -> real, x : real) =
        let
          val (y, d1, d2) = D.deriv2 fH x
          val num2 = fd2 fR x
        in
          check ("Dual.hyper " ^ name,
            approx (1.0e~11, y, fR x)
            andalso approx (1.0e~6, d1, (fR (x + 1.0e~6) - fR (x - 1.0e~6)) / 2.0e~6)
            andalso approx (1.0e~5, d2, num2))
        end
      val hc = D.hyperConst 4.0
      val hm = D.hyperMake {primal = 1.5, d1 = 1.0, d2 = 0.0, d12 = 0.0}
      val hCases = [
        ("neg", D.hyperNeg, fn x => ~x, 1.1),
        ("abs", D.hyperAbs, Real.abs, ~1.4),
        ("scale", fn z => D.hyperScale (3.0, z), fn x => 3.0 * x, 0.7),
        ("powReal", fn z => D.hyperPowReal (z, 2.5), fn x => Math.pow (x, 2.5), 1.6),
        ("exp", D.hyperExp, Math.exp, 0.6),
        ("expm1", D.hyperExpm1, fn x => Math.exp x - 1.0, 0.3),
        ("ln", D.hyperLn, Math.ln, 1.7),
        ("log1p", D.hyperLog1p, fn x => Math.ln (1.0 + x), 0.4),
        ("sqrt", D.hyperSqrt, Math.sqrt, 2.0),
        ("sin", D.hyperSin, Math.sin, 0.8),
        ("cos", D.hyperCos, Math.cos, 0.8),
        ("tan", D.hyperTan, Math.tan, 0.5),
        ("asin", D.hyperAsin, Math.asin, 0.4),
        ("acos", D.hyperAcos, Math.acos, ~0.3),
        ("atan", D.hyperAtan, Math.atan, 0.9),
        ("sinh", D.hyperSinh, Math.sinh, 0.7),
        ("cosh", D.hyperCosh, Math.cosh, 0.7),
        ("tanh", D.hyperTanh, Math.tanh, 0.6),
        ("erf", D.hyperErf, Special.erf, 0.5),
        ("lgamma", D.hyperLgamma, Special.lgamma, 2.5),
        ("sigmoid", D.hyperSigmoid, fn x => 1.0 / (1.0 + Math.exp (~x)), 0.4),
        ("softplus", D.hyperSoftplus, fn x => Math.ln (1.0 + Math.exp x), 0.8),
        ("gelu", D.hyperGelu, fn x => 0.5 * x * (1.0 + Special.erf (x / Math.sqrt 2.0)), 0.5)
      ]
      val () = List.app checkH hCases
      val (mpF, mpDx, mpDy, mpDxy) =
        D.mixedPartial (fn (x, y) =>
          D.hyperAdd (D.hyperMul (D.hyperSin x, D.hyperExp y),
                      D.hyperDiv (D.hyperPow (x, y), D.hyperSub (D.hyperAdd (x, y), D.hyperConst 0.5))))
          (1.2, 0.7)
      val fdMixed =
        let
          fun g (x, y) = Math.sin x * Math.exp y + Math.pow (x, y) / (x + y - 0.5)
        in
          (g (1.2 + h, 0.7 + h) - g (1.2 + h, 0.7 - h)
           - g (1.2 - h, 0.7 + h) + g (1.2 - h, 0.7 - h)) / (4.0 * h * h)
        end
      val at2H = D.hyperAtan2 (D.hyperMake {primal = 1.2, d1 = 1.0, d2 = 0.0, d12 = 0.0},
                               D.hyperMake {primal = 0.9, d1 = 0.0, d2 = 1.0, d12 = 0.0})
      val (x0, y0) = (1.2, 0.9)
      val r2 = x0 * x0 + y0 * y0
    in
      check ("Dual.hyper accessors",
        approx (1.0e~12, D.hyperPrimal hc, 4.0)
        andalso approx (1.0e~12, D.hyperD1 hc, 0.0)
        andalso approx (1.0e~12, D.hyperD2 hc, 0.0)
        andalso approx (1.0e~12, D.hyperD12 hc, 0.0)
        andalso approx (1.0e~12, D.hyperPrimal hm, 1.5)
        andalso approx (1.0e~12, D.hyperD1 hm, 1.0));
      check ("Dual.mixedPartial & hyperAtan2",
        approx (1.0e~12, mpF, Math.sin 1.2 * Math.exp 0.7 + Math.pow (1.2, 0.7) / 1.4)
        andalso approx (1.0e~5, mpDxy, fdMixed)
        andalso approx (1.0e~11, D.hyperD12 at2H, (x0 * x0 - y0 * y0) / (r2 * r2))
        andalso Real.isFinite mpDx andalso Real.isFinite mpDy)
    end

  fun testTensorDualJvpAndJacfwd () =
    let
      (* F64 comprehensive forward-mode ops *)
      val x = T.fromList TDt.f64 ([2, 3], [0.4, ~0.7, 1.2, 0.3, ~0.2, 0.8])
      val v = T.fromList TDt.f64 ([2, 3], [0.5, 0.2, ~0.3, 0.1, ~0.4, 0.6])
      val w = T.fromList TDt.f64 ([3, 2], [0.6, ~0.5, 0.4, 0.7, ~0.2, 0.3])
      fun f64Net (z : TD.f64) : TD.f64 =
        let
          val bcast = TD.const (T.fromList TDt.f64 ([1, 3], [0.1, ~0.2, 0.3]))
          val a = TD.gelu (TD.add (z, bcast))
          val s1 = TD.softmax {axis = 1} (TD.add (TD.tanh z, TD.silu (TD.scale (0.5, z))))
          val lsm = TD.logSoftmax {axis = 1} z
          val m = TD.matmul (a, TD.const w)
          val p = TD.squeeze (TD.bmm (TD.unsqueeze (m, 0), TD.unsqueeze (TD.transpose2d m, 0)), SOME [0])
          val e = TD.einsum ("ij,jk->ik", [s1, TD.const w])
          val perm = TD.permute (TD.add (p, e), [1, 0])
          val fl = TD.flip (TD.reshape (perm, [4]), [0])
          val cat = TD.concat {axis = 0} [fl, TD.reshape (TD.mean {axes = SOME [1], keepdims = false} lsm, [2])]
          val stk = TD.stack {axis = 0} [TD.slice (cat, [T.Range {start = SOME 0, stop = SOME 3, step = NONE}]),
                                          TD.slice (cat, [T.Range {start = SOME 3, stop = SOME 6, step = NONE}])]
        in
          TD.add (TD.sum {axes = SOME [0], keepdims = false} stk,
                  TD.broadcastTo (TD.logsumexp {axes = NONE, keepdims = false} z, [3]))
        end
      val (y0, jv) = TD.jvp f64Net (x, v)
      val eps = 1.0e~6
      val yp = #1 (TD.jvp f64Net (T.add (x, tScale (eps, v)), v))
      val ym = #1 (TD.jvp f64Net (T.sub (x, tScale (eps, v)), v))
      val jvNum = tScale (1.0 / (2.0 * eps), T.sub (yp, ym))
      val jac = TD.jacfwd f64Net x
      (* J @ flat(v) must equal jv *)
      val jacJv = T.reshape (Blas.matmul (T.reshape (jac, [3, 6]), T.reshape (v, [6, 1])), [3])

      (* Transcendental & comparison TensorDual ops on F64 *)
      val posX = T.fromList TDt.f64 ([3], [0.3, 0.5, 0.7])
      val posV = T.fromList TDt.f64 ([3], [1.0, ~0.5, 0.25])
      val cond = T.fromList TDt.bool ([3], [true, false, true])
      fun elemSuite (z : TD.f64) : TD.f64 =
        let
          val t1 = TD.add (TD.exp z, TD.expm1 (TD.scale (0.5, z)))
          val t2 = TD.add (TD.ln (TD.add (z, TD.const (T.ones TDt.f64 [3]))), TD.log1p z)
          val t3 = TD.add (TD.sqrt (TD.add (z, TD.const (T.ones TDt.f64 [3]))), TD.erf z)
          val t4 = TD.add (TD.sin z, TD.add (TD.cos z, TD.tan z))
          val t5 = TD.add (TD.asin z, TD.add (TD.acos z, TD.atan z))
          val t6 = TD.add (TD.sinh z, TD.add (TD.cosh z, TD.softplus z))
          val t7 = TD.whereOp (cond, TD.relu z, TD.clip {min = SOME 0.1, max = SOME 0.6} z)
          val t8 = TD.maximum (TD.minimum (TD.pow (TD.add (z, TD.const (T.ones TDt.f64 [3])), TD.const (T.full TDt.f64 ([3], 1.5))),
                                           TD.const (T.full TDt.f64 ([3], 3.0))),
                               TD.divOp (TD.abs z, TD.const (T.full TDt.f64 ([3], 2.0))))
        in
          TD.add (TD.add (t1, t2), TD.add (TD.add (t3, t4), TD.add (TD.add (t5, t6), TD.add (t7, t8))))
        end
      val (_, eJv) = TD.jvp elemSuite (posX, posV)
      val eYp = #1 (TD.jvp elemSuite (T.add (posX, tScale (eps, posV)), posV))
      val eYm = #1 (TD.jvp elemSuite (T.sub (posX, tScale (eps, posV)), posV))
      val eNum = tScale (1.0 / (2.0 * eps), T.sub (eYp, eYm))

      (* customJvp & customJvpList & jvpList & cast *)
      val sqCustom = TD.customJvp {
        forward = fn (px, tx) => (T.mul (px, px), T.mul (tScale (2.0, px), tx))
      }
      val (cjY, cjT) = TD.jvp sqCustom (posX, posV)
      val cjListOut = TD.jvpList (fn [a, b] =>
        TD.customJvpList {
          forward = fn ([pa, pb], [ta, tb]) =>
            ([T.add (pa, pb), T.mul (pa, pb)],
             [T.add (ta, tb), T.add (T.mul (ta, pb), T.mul (pa, tb))])
          | _ => raise Fail "arity"
        } [a, b]
        | _ => raise Fail "arity") [(posX, posV), (posV, posX)]

      (* F32 TensorDual jvp + cast *)
      val x32 = T.fromList TDt.f32 ([2, 2], List.map r32 [0.5, ~0.4, 0.9, 1.1])
      val v32 = T.fromList TDt.f32 ([2, 2], List.map r32 [0.2, 0.3, ~0.1, 0.5])
      val (y32, t32) = TD.jvp (fn z =>
        TD.cast TDt.f32 (TD.sum {axes = NONE, keepdims = false} (TD.exp (TD.cast TDt.f64 z)))) (x32, v32)
      val exp32 = T.sum {axes = NONE, keepdims = false} (T.mul (T.exp x32, v32))

      (* Constructors & error checks *)
      val td = TD.make (posX, posV)
    in
      check ("TensorDual.make/primal/tangent/dtype/shape",
        TD.shape td = [3]
        andalso TDt.id (TD.dtype td) = TDt.F64
        andalso vecApprox (1.0e~14, TD.primal td, posX)
        andalso vecApprox (1.0e~14, TD.tangent td, posV));
      check ("TensorDual jvp == central-diff & jacfwd",
        vecApprox (1.0e~7, jv, jvNum)
        andalso T.shape jac = [3, 2, 3]
        andalso vecApprox (1.0e~12, jv, jacJv)
        andalso T.shape y0 = [3]);
      check ("TensorDual elementary/whereOp/clip/max/min jvp",
        vecApprox (1.0e~7, eJv, eNum));
      check ("TensorDual customJvp & jvpList",
        vecApprox (1.0e~13, cjY, T.mul (posX, posX))
        andalso vecApprox (1.0e~13, cjT, T.mul (tScale (2.0, posX), posV))
        andalso List.length cjListOut = 2
        andalso vecApprox (1.0e~13, #1 (List.nth (cjListOut, 0)), T.add (posX, posV))
        andalso vecApprox (1.0e~13, #2 (List.nth (cjListOut, 1)), T.add (T.mul (posV, posV), T.mul (posX, posX))));
      check ("TensorDual F32 jvp with cast",
        vecApprox32 (1.0e~5, t32, exp32) andalso T.shape y32 = []);
      Expect.raises ("TensorDual.const rejects int64", isErr E.UnsupportedDtype,
        fn () => TD.const (T.zeros TDt.i64 [2]));
      Expect.raises ("TensorDual.make rejects shape mismatch", isErr E.ShapeMismatch,
        fn () => TD.make (T.zeros TDt.f64 [2], T.zeros TDt.f64 [3]))
    end

  fun testQuickCheckLaws () =
    let
      val gen2 = Gen.pair (Gen.intRange (~20, 20), Gen.intRange (5, 25))
      fun show2 (a, b) = "a=" ^ Int.toString a ^ " b=" ^ Int.toString b
      val () = runProp ("dual-product-quotient-chain-rules", 80,
        Prop.forAllGen (gen2, show2) (fn (a, b) =>
          let
            val x = Real.fromInt a / 10.0
            val p = Real.fromInt b / 10.0
            fun f z = D.mul (D.sin z, D.exp (D.scale (0.3, z)))
            fun g z = D.add (D.powReal (z, 2.0), D.const (p + 1.0))
            val prod = D.deriv (fn z => D.mul (f z, g z)) x
            val prodExp = D.deriv f x * D.primal (g (D.const x)) + D.primal (f (D.const x)) * D.deriv g x
            val quot = D.deriv (fn z => D.divOp (f z, g z)) x
            val gx = D.primal (g (D.const x))
            val quotExp = (D.deriv f x * gx - D.primal (f (D.const x)) * D.deriv g x) / (gx * gx)
            val chain = D.deriv (fn z => f (g z)) x
            val chainExp = D.deriv f gx * D.deriv g x
          in
            Prop.holds (approx (1.0e~11, prod, prodExp)
                        andalso approx (1.0e~11, quot, quotExp)
                        andalso approx (1.0e~11, chain, chainExp))
          end))
      val () = runProp ("jvp-linearity", 50,
        Prop.forAllGen (Gen.intRange (1, 10000), Int.toString) (fn seed =>
          let
            val g0 = Random.fromSeed (Word64.fromInt seed)
            val (x, g1) = T.randUniform {low = ~1.0, high = 1.0} [2, 2] g0
            val (v1, g2) = T.randUniform {low = ~1.0, high = 1.0} [2, 2] g1
            val (v2, _) = T.randUniform {low = ~1.0, high = 1.0} [2, 2] g2
            val (a, b) = (0.7, ~1.3)
            fun f z = TD.sum {axes = SOME [1], keepdims = false} (TD.tanh (TD.add (TD.mul (z, z), TD.exp z)))
            val (_, j1) = TD.jvp f (x, v1)
            val (_, j2) = TD.jvp f (x, v2)
            val (_, jLin) = TD.jvp f (x, T.add (tScale (a, v1), tScale (b, v2)))
            val jExp = T.add (tScale (a, j1), tScale (b, j2))
          in
            Prop.holds (vecApprox (1.0e~12, jLin, jExp))
          end))
    in
      ()
    end

  fun testAuditRegressions () =
    let
      (* 0 * Inf / 0 / 0 boundary guards in Dual *)
      val sq0 = D.sqrt (D.const 0.0)
      val pr0 = D.powReal (D.const 0.0, 0.5)
      val pw0 = D.pow (D.const 0.0, D.make (0.5, 1.0))
      val pwNegY = D.pow (D.const (~2.0), D.make (2.0, 1.0))
      val at2Zero = D.atan2 (D.const 0.0, D.const 0.0)
      val at2Big = D.atan2 (D.make (1.0e200, 1.0), D.make (1.0e200, 0.0))
      val at2Tiny = D.atan2 (D.make (1.0e~200, 1.0), D.make (1.0e~200, 0.0))
      val hAt2Big = D.hyperAtan2 (D.hyperMake {primal = 1.0e100, d1 = 1.0, d2 = 0.0, d12 = 0.0},
                                  D.hyperMake {primal = 1.0e100, d1 = 0.0, d2 = 1.0, d12 = 0.0})
      val hDivTiny = D.hyperDiv (D.hyperMake {primal = 2.0e~120, d1 = 1.0, d2 = 1.0, d12 = 0.0},
                                 D.hyperMake {primal = 1.0e~120, d1 = 0.0, d2 = 0.0, d12 = 0.0})
      val (_, _, _, mpPowZero) = D.mixedPartial (fn (x, y) => D.hyperAdd (D.hyperPowReal (x, 1.5), y)) (0.0, 1.0)
      val hPowZeroBase = D.hyperPow (D.hyperConst 0.0, D.hyperMake {primal = 2.0, d1 = 1.0, d2 = 1.0, d12 = 0.0})
      (* Cancellation-free derivatives at large |x| *)
      val dTanh25 = D.deriv D.tanh 25.0
      val expTanh25 = 4.0 * Math.exp (~50.0)
      val dSig35 = D.deriv D.sigmoid 35.0
      val expSig35 = Math.exp (~35.0)
      val (gNeg12, dgNeg12) = D.valueAndDeriv D.gelu (~12.0)

      (* TensorDual NaN propagation & 0 * Inf boundary guards *)
      val nanVal = Real.posInf - Real.posInf
      val xNan = T.fromList TDt.f64 ([2], [nanVal, 1.5])
      val vOne = T.fromList TDt.f64 ([2], [1.0, 1.0])
      val (_, tReluNan) = TD.jvp TD.relu (xNan, vOne)
      val (_, tClipNan) = TD.jvp (TD.clip {min = SOME 0.0, max = SOME 2.0}) (xNan, vOne)
      val (_, tMaxNan) = TD.jvp (fn z => TD.maximum (z, TD.const (T.fromList TDt.f64 ([2], [1.0, 1.0])))) (xNan, vOne)
      val (_, tMinNan) = TD.jvp (fn z => TD.minimum (z, TD.const (T.fromList TDt.f64 ([2], [1.0, 1.0])))) (xNan, vOne)
      val xZero = T.fromList TDt.f64 ([2], [0.0, 4.0])
      val vMask = T.fromList TDt.f64 ([2], [0.0, 1.0])
      val (_, tSqrt0) = TD.jvp TD.sqrt (xZero, vMask)
      val (_, tPow0) = TD.jvp (fn z => TD.pow (z, TD.const (T.full TDt.f64 ([2], 0.5)))) (xZero, vMask)
      val (_, tPowNegBase) = TD.jvp (fn z => TD.pow (z, TD.const (T.full TDt.f64 ([2], 2.0))))
                               (T.fromList TDt.f64 ([2], [~2.0, 3.0]), vOne)
      val (_, tTanh25) = TD.jvp TD.tanh (T.scalar TDt.f64 25.0, T.scalar TDt.f64 1.0)
      val (_, tSig35) = TD.jvp TD.sigmoid (T.scalar TDt.f64 35.0, T.scalar TDt.f64 1.0)
    in
      check ("Dual boundary 0*Inf / 0/0 / negative pow",
        approx (1.0e~15, D.primal sq0, 0.0) andalso approx (1.0e~15, D.tangent sq0, 0.0)
        andalso approx (1.0e~15, D.primal pr0, 0.0) andalso approx (1.0e~15, D.tangent pr0, 0.0)
        andalso approx (1.0e~15, D.primal pw0, 0.0) andalso approx (1.0e~15, D.tangent pw0, 0.0)
        andalso Real.isNan (D.tangent pwNegY)
        andalso approx (1.0e~15, D.tangent at2Zero, 0.0));
      check ("Dual atan2 / hyperAtan2 / hyperDiv extreme scaling & hyperLift zero-tangent",
        approx (1.0e~210, D.tangent at2Big, 0.5e~200)
        andalso approx (1.0e190, D.tangent at2Tiny, 0.5e200)
        andalso Real.isFinite (D.hyperD1 hAt2Big) andalso Real.isFinite (D.hyperD12 hAt2Big)
        andalso approx (1.0e~12, D.hyperPrimal hDivTiny, 2.0)
        andalso Real.isFinite (D.hyperD1 hDivTiny) andalso approx (1.0e~15, D.hyperD12 hDivTiny, 0.0)
        andalso approx (1.0e~15, mpPowZero, 0.0)
        andalso approx (1.0e~15, D.hyperPrimal hPowZeroBase, 0.0)
        andalso approx (1.0e~15, D.hyperD12 hPowZeroBase, 0.0));
      check ("Dual cancellation-free tanh / sigmoid / gelu at large |x|",
        dTanh25 > 0.0 andalso Real.abs (dTanh25 - expTanh25) / expTanh25 < 1.0e~12
        andalso dSig35 > 0.0 andalso Real.abs (dSig35 - expSig35) / expSig35 < 1.0e~12
        andalso Real.isFinite gNeg12 andalso gNeg12 < 0.0 andalso Real.isFinite dgNeg12);
      check ("TensorDual NaN propagation in relu/clip/maximum/minimum",
        Real.isNan (T.get (tReluNan, [0])) andalso approx (1.0e~12, T.get (tReluNan, [1]), 1.0)
        andalso Real.isNan (T.get (tClipNan, [0])) andalso approx (1.0e~12, T.get (tClipNan, [1]), 1.0)
        andalso Real.isNan (T.get (tMaxNan, [0])) andalso approx (1.0e~12, T.get (tMaxNan, [1]), 1.0)
        andalso Real.isNan (T.get (tMinNan, [0])) andalso approx (1.0e~12, T.get (tMinNan, [1]), 0.0));
      check ("TensorDual 0*Inf guards & large-|x| stability",
        approx (1.0e~15, T.get (tSqrt0, [0]), 0.0) andalso approx (1.0e~12, T.get (tSqrt0, [1]), 0.25)
        andalso approx (1.0e~15, T.get (tPow0, [0]), 0.0) andalso approx (1.0e~12, T.get (tPow0, [1]), 0.25)
        andalso approx (1.0e~12, T.get (tPowNegBase, [0]), ~4.0)
        andalso approx (1.0e~12, T.get (tPowNegBase, [1]), 6.0)
        andalso T.item tTanh25 > 0.0 andalso Real.abs (T.item tTanh25 - expTanh25) / expTanh25 < 1.0e~12
        andalso T.item tSig35 > 0.0 andalso Real.abs (T.item tSig35 - expSig35) / expSig35 < 1.0e~12)
    end

  val tests =
    Test.describe "autograd/dual"
      [Test.it "scalar-dual-transcendentals" testScalarDualTranscendentals,
       Test.it "hyper-dual-second-order" testHyperDuals,
       Test.it "tensor-dual-jvp-and-jacfwd" testTensorDualJvpAndJacfwd,
       Test.it "quickcheck-dual-and-jvp-laws" testQuickCheckLaws,
       Test.it "audit-regressions" testAuditRegressions]
end

structure AutogradDualTestsMain =
  Main (struct val name = "autograd/dual" val tests = AutogradDualTests.tests end)
val () = AutogradDualTestsMain.main ()
