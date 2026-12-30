(* libraries: test/unit units/tensor units rational tensor autograd *)
(* Unit tests for W5a (`lib/units/tensor`): UnitTensor and UnitAutograd. *)
structure UnitsTensorTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxList (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (xs, ys)

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  val mPerS = Unit.divOp (SiUnits.meter, SiUnits.second)
  val m2 = Unit.pow (SiUnits.meter, 2)
  val nPerM = Unit.divOp (SiUnits.newton, SiUnits.meter)

  (* ---- UnitTensor Tests ---- *)

  fun testUnitTensorCoreAndViews () =
    let
      val raw = Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val ut = UnitTensor.make (raw, SiUnits.meter)
      val q0 = UnitTensor.fromScalar (Quantity.make (42.0, SiUnits.second))
      val qv = QuantityVec.fromList ([100.0, 250.0, 500.0], SiUnits.centimeter)
      val utVec = UnitTensor.fromQuantityVec qv
      val utVecM = UnitTensor.convert (utVec, SiUnits.meter)
      val qvBack = UnitTensor.toQuantityVec utVecM

      (* f32 conversion *)
      val f32Raw = Tensor.fromList TensorDtype.f32 ([2],
        [Real32.fromLarge IEEEReal.TO_NEAREST 1.0,
         Real32.fromLarge IEEEReal.TO_NEAREST 2.5])
      val f32Km = UnitTensor.make (f32Raw, SiUnits.kilometer)
      val f32M = UnitTensor.convertF32 (f32Km, SiUnits.meter)
      val f32List = Tensor.toList (UnitTensor.values f32M)

      (* Rational conversion *)
      val qRaw = Tensor.fromList TensorDtype.rational ([2],
        [Rational.fromInt 180, Rational.fromInt 360])
      val qDeg = UnitTensor.make (qRaw, SiUnits.degree)
      val qTurn = UnitTensor.convertExact (qDeg, SiUnits.turn)
      val qTurnList = Tensor.toList (UnitTensor.values qTurn)

      (* Views *)
      val utFlat = UnitTensor.reshape (ut, [6])
      val utTr = UnitTensor.transpose ut
      val utSlice = UnitTensor.slice (ut, [Tensor.Idx 1, Tensor.Range {start = SOME 1, stop = SOME 3, step = NONE}])

      (* Kind policy conversion: N*m (Plain) -> J (Energy) vs Torque -> Energy *)
      val nmPlain = Unit.mul (SiUnits.newton, SiUnits.meter)
      val utNm = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [10.0, 20.0]), nmPlain)
      val utJ = UnitTensor.convert (utNm, SiUnits.joule)
      val utTorque = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [10.0, 20.0]), SiUnits.newtonMeter)
      val utJIgnored = UnitTensor.convertWith UnitConvert.ignoreKindsPolicy (utTorque, SiUnits.joule)
      val utBase = UnitTensor.toBase (UnitRegistry.default, UnitTensor.make (Tensor.fromList TensorDtype.f64 ([1], [2.0]), SiUnits.kilometer))
    in
      check ("shape/rank/size",
        UnitTensor.shape ut = [2, 3]
        andalso UnitTensor.rank ut = 2
        andalso UnitTensor.size ut = 6
        andalso Dimension.equal (UnitTensor.dimension ut, Dimension.length));
      check ("fromScalar rank 0",
        UnitTensor.rank q0 = 0
        andalso approx (1e~12, Tensor.item (UnitTensor.values q0), 42.0));
      check ("QuantityVec roundtrip & cm -> m",
        approx (1e~12, Quantity.value (QuantityVec.sub (qvBack, 0)), 1.0)
        andalso approx (1e~12, Quantity.value (QuantityVec.sub (qvBack, 2)), 5.0));
      check ("convertF32 km -> m",
        approx (1e~4, Real32.toLarge (List.nth (f32List, 0)), 1000.0)
        andalso approx (1e~4, Real32.toLarge (List.nth (f32List, 1)), 2500.0));
      check ("convertExact deg -> turn",
        List.nth (qTurnList, 0) = Rational.make (1, 2)
        andalso List.nth (qTurnList, 1) = Rational.one);
      check ("reshape/transpose/slice preserve unit",
        UnitTensor.shape utFlat = [6]
        andalso UnitTensor.shape utTr = [3, 2]
        andalso UnitTensor.shape utSlice = [2]
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values utSlice), [5.0, 6.0])
        andalso Unit.sameUnit (UnitTensor.unit utSlice, SiUnits.meter));
      check ("N*m (Plain) -> J and Torque -> J with IgnoreKinds",
        approxList (1e~12, Tensor.toList (UnitTensor.values utJ), [10.0, 20.0])
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values utJIgnored), [10.0, 20.0]));
      check ("toBase km -> m",
        approx (1e~12, Tensor.item (UnitTensor.values utBase), 2000.0)
        andalso Unit.sameUnit (UnitTensor.unit utBase, SiUnits.meter));

      Expect.raises ("make rejects affine degC", isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitTensor.make (raw, SiUnits.degC)));
      Expect.raises ("make rejects log dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitTensor.make (raw, SiUnits.dBm)));
      Expect.raises ("toQuantityVec rejects 2D tensor", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitTensor.toQuantityVec ut));
      Expect.raises ("convertExact deg -> rad fails", isUnitErr UnitError.NonExactConversion,
        fn () => ignore (UnitTensor.convertExact (qDeg, SiUnits.radian)));
      Expect.raises ("convert Torque -> Energy fails under StrictKinds", isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitTensor.convert (utTorque, SiUnits.joule)));
      Expect.raises ("convert m -> s fails", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitTensor.convert (ut, SiUnits.second)))
    end

  fun testUnitTensorBroadcastAndElem () =
    let
      (* Broadcasting [2, 1] m + [1, 3] cm -> [2, 3] m *)
      val a = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, 2.0]), SiUnits.meter)
      val b = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([1, 3], [50.0, 100.0, 150.0]), SiUnits.centimeter)
      val sumAB = UnitTensor.add (a, b)
      val subAB = UnitTensor.sub (a, b)
      val tSec = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([1, 3], [2.0, 4.0, 5.0]), SiUnits.second)
      val prod = UnitTensor.mul (a, tSec)
      val vel = UnitTensor.divOp (a, tSec)
      val scaled = UnitTensor.scale (3.0, a)
      val negated = UnitTensor.neg a
      val absVal = UnitTensor.abs negated
      val sq = UnitTensor.pow (UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [~3.0, 4.0]), SiUnits.meter), 2)
      val root = UnitTensor.sqrt sq
      val halfPow = UnitTensor.powRat (UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [8.0, 27.0]), Unit.pow (SiUnits.meter, 3)), Rational.make (1, 3))

      val angDeg = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [30.0, 90.0]), SiUnits.degree)
      val sAng = UnitTensor.sin angDeg
      val cAng = UnitTensor.cos angDeg
      val pct = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [0.0, 100.0]), SiUnits.percent)
      val ePct = UnitTensor.exp pct
      val lExp = UnitTensor.ln ePct
    in
      check ("broadcast add m + cm",
        UnitTensor.shape sumAB = [2, 3]
        andalso Unit.sameUnit (UnitTensor.unit sumAB, SiUnits.meter)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values sumAB), 0), 1.5)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values sumAB), 5), 3.5));
      check ("broadcast sub m - cm",
        approx (1e~12, List.nth (Tensor.toList (UnitTensor.values subAB), 0), 0.5)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values subAB), 5), 0.5));
      check ("mul & divOp units and values",
        Dimension.equal (UnitTensor.dimension prod, Dimension.mul (Dimension.length, Dimension.time))
        andalso Dimension.equal (UnitTensor.dimension vel, Dimension.velocity)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values vel), 2), 0.2));
      check ("scale, neg, abs",
        approxList (1e~12, Tensor.toList (UnitTensor.values scaled), [3.0, 6.0])
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values negated), [~1.0, ~2.0])
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values absVal), [1.0, 2.0]));
      check ("pow (~3, 4)^2 and sqrt",
        approxList (1e~12, Tensor.toList (UnitTensor.values sq), [9.0, 16.0])
        andalso Dimension.equal (UnitTensor.dimension sq, Dimension.area)
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values root), [3.0, 4.0])
        andalso Dimension.equal (UnitTensor.dimension root, Dimension.length));
      check ("powRat (1/3)",
        approx (1e~12, List.nth (Tensor.toList (UnitTensor.values halfPow), 0), 2.0)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values halfPow), 1), 3.0)
        andalso Dimension.equal (UnitTensor.dimension halfPow, Dimension.length));
      check ("sin/cos of degrees",
        approx (1e~12, List.nth (Tensor.toList (UnitTensor.values sAng), 0), 0.5)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values sAng), 1), 1.0)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values cAng), 1), 0.0)
        andalso Dimension.isPlainDimensionless (UnitTensor.dimension sAng));
      check ("exp/ln of percent",
        approx (1e~12, List.nth (Tensor.toList (UnitTensor.values ePct), 0), 1.0)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values ePct), 1), Math.e)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values lExp), 1), 1.0));

      Expect.raises ("add m + s fails", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitTensor.add (a, tSec)));
      Expect.raises ("sin(m) fails", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitTensor.sin a));
      Expect.raises ("exp(deg) fails with KindMismatch", isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitTensor.exp angDeg));
      Expect.raises ("ln(m) fails with DimensionMismatch", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitTensor.ln a))
    end

  fun testUnitTensorLinalg () =
    let
      (* matmul: Force (N) [2, 3] * Displacement (m) [3, 2] -> [2, 2] N*m *)
      val fMat = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]), SiUnits.newton)
      val dMat = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([3, 2], [7.0, 8.0, 9.0, 10.0, 11.0, 12.0]), SiUnits.meter)
      val wMat = UnitTensor.matmul (fMat, dMat)

      (* dot: F . d *)
      val fVec = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([3], [2.0, ~1.0, 4.0]), SiUnits.newton)
      val dVec = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([3], [3.0, 5.0, 2.0]), SiUnits.meter)
      val workDot = UnitTensor.dot (fVec, dVec)

      (* einsum *)
      val einMat = UnitTensor.einsum ("ij,jk->ik", [fMat, dMat])
      val sqMat = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 2], [4.0, 1.0, 1.0, 3.0]), nPerM)
      val trEin = UnitTensor.einsum ("ii->", [sqMat])

      (* reductions *)
      val sumF = UnitTensor.sum fVec
      val meanF = UnitTensor.mean fVec
      val normF = UnitTensor.norm (fVec, Tensor.NormL2)

      (* solve: K * x = F where K in N/m, F in N => x in m *)
      val kMat = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 2], [4.0, 1.0, 1.0, 3.0]), nPerM)
      val rhsF = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 1], [9.0, 5.0]), SiUnits.newton)
      val solX = UnitTensor.solve (kMat, rhsF)
      val resid = UnitTensor.sub (UnitTensor.matmul (kMat, solX), rhsF)

      (* det: det(kMat) = 4*3 - 1*1 = 11 in (N/m)^2, plus 3x3 det *)
      val detK = UnitTensor.det kMat
      val mat3 = UnitTensor.make
        (Tensor.fromList TensorDtype.f64 ([3, 3], [2.0, 0.0, 1.0, 0.0, 3.0, 0.0, 0.0, 0.0, 5.0]),
         SiUnits.meter)
      val det3 = UnitTensor.det mat3

      (* symEigen: eigenvalues of [4, 1; 1, 3] are (7 +/- sqrt(5))/2 in N/m *)
      val {values = eigVals, vectors = eigVecs} = UnitTensor.symEigen kMat
      val evList = Tensor.toList (UnitTensor.values eigVals)
      val expectedMin = 0.5 * (7.0 - Math.sqrt 5.0)
      val expectedMax = 0.5 * (7.0 + Math.sqrt 5.0)
      (* Verify A * V = V * diag(lambda) *)
      val lhsEig = Blas.matmul (UnitTensor.values kMat, eigVecs)
      val rhsEig = Tensor.mul (eigVecs, Tensor.reshape (UnitTensor.values eigVals, [1, 2]))
    in
      check ("matmul [2,3]*[3,2] values and N*m unit",
        UnitTensor.shape wMat = [2, 2]
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values wMat), [58.0, 64.0, 139.0, 154.0])
        andalso Dimension.sameExponents (UnitTensor.dimension wMat, Dimension.energy)
        andalso Dimension.compatible (UnitTensor.dimension wMat, Dimension.energy));
      check ("dot F . d = 9 N*m",
        approx (1e~12, Quantity.value workDot, 9.0)
        andalso Dimension.sameExponents (Quantity.dimension workDot, Dimension.energy)
        andalso Dimension.compatible (Quantity.dimension workDot, Dimension.energy));
      check ("einsum ij,jk->ik matches matmul",
        approxList (1e~12, Tensor.toList (UnitTensor.values einMat), [58.0, 64.0, 139.0, 154.0]));
      check ("einsum trace ii-> preserves unit N/m",
        approx (1e~12, Tensor.item (UnitTensor.values trEin), 7.0)
        andalso Unit.sameUnit (UnitTensor.unit trEin, nPerM));
      check ("sum/mean/norm",
        approx (1e~12, Quantity.value sumF, 5.0)
        andalso approx (1e~12, Quantity.value meanF, 5.0 / 3.0)
        andalso approx (1e~12, Quantity.value normF, Math.sqrt 21.0)
        andalso Unit.sameUnit (Quantity.unit sumF, SiUnits.newton));
      check ("solve K * x = F gives x in m and K*x - F ~ 0",
        Dimension.equal (UnitTensor.dimension solX, Dimension.length)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values solX), 0), 2.0)
        andalso approx (1e~12, List.nth (Tensor.toList (UnitTensor.values solX), 1), 1.0)
        andalso Quantity.value (UnitTensor.norm (resid, Tensor.NormL2)) < 1e~12);
      check ("det(K) = 11 (N/m)^2",
        approx (1e~12, Quantity.value detK, 11.0)
        andalso Dimension.equal (Quantity.dimension detK, Dimension.pow (Dimension.divOp (Dimension.force, Dimension.length), 2)));
      check ("det(3x3) = 30 m^3",
        approx (1e~12, Quantity.value det3, 30.0)
        andalso Dimension.equal (Quantity.dimension det3, Dimension.volume));
      check ("symEigen eigenvalues and eigenvectors",
        Unit.sameUnit (UnitTensor.unit eigVals, nPerM)
        andalso approx (1e~12, List.nth (evList, 0), expectedMin)
        andalso approx (1e~12, List.nth (evList, 1), expectedMax)
        andalso Tensor.allClose {rtol = 1e~11, atol = 1e~11, equalNan = false} (lhsEig, rhsEig));

      Expect.raises ("det rejects non-square matrix", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitTensor.det fMat));
      Expect.raises ("einsum rejects empty inputs", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitTensor.einsum ("ii->", [])))
    end

  (* ---- UnitAutograd Tests ---- *)

  fun testUnitAutogradDual () =
    let
      (* E(v) = 0.5 * m * v^2; dE/dv = m * v *)
      val mass = Quantity.make (4.0, SiUnits.kilogram)
      fun kinetic v =
        UnitAutograd.dualScale (0.5,
          UnitAutograd.dualMul (UnitAutograd.dualConst mass, UnitAutograd.dualPow (v, 2)))
      val v0 = Quantity.make (3.0, mPerS)
      val {value = eVal, deriv = dEdv} = UnitAutograd.diffScalar kinetic v0

      (* Finite-difference check *)
      val h = 1e~6
      val ePlus = Quantity.value (#value (UnitAutograd.diffScalar kinetic (Quantity.make (3.0 + h, mPerS))))
      val eMinus = Quantity.value (#value (UnitAutograd.diffScalar kinetic (Quantity.make (3.0 - h, mPerS))))
      val fdDeriv = (ePlus - eMinus) / (2.0 * h)

      (* Constant function derivative *)
      val constRes = UnitAutograd.diffScalar
        (fn _ => UnitAutograd.dualConst (Quantity.make (5.0, SiUnits.joule)))
        (Quantity.make (2.0, SiUnits.meter))

      (* Trigonometric & transcendental duals *)
      val omega = Quantity.make (2.0, Unit.inv SiUnits.second)
      val amp = Quantity.make (5.0, SiUnits.meter)
      fun osc t =
        UnitAutograd.dualMul (UnitAutograd.dualConst amp,
          UnitAutograd.dualSin (UnitAutograd.dualMul (UnitAutograd.dualConst omega, t)))
      val t0 = Quantity.make (0.25, SiUnits.second)
      val {value = xPos, deriv = xVel} = UnitAutograd.diffScalar osc t0
      val expectedX = 5.0 * Math.sin 0.5
      val expectedV = 10.0 * Math.cos 0.5

      (* Angle in degrees *)
      val {value = s30, deriv = ds30} =
        UnitAutograd.diffScalar UnitAutograd.dualSin (Quantity.make (30.0, SiUnits.degree))
      val expectedDs30 = (Math.pi / 180.0) * Math.cos (Math.pi / 6.0)

      (* Exp & Ln *)
      val {value = expV, deriv = expD} =
        UnitAutograd.diffScalar (fn u => UnitAutograd.dualLn (UnitAutograd.dualExp (UnitAutograd.dualScale (2.0, u))))
          (Quantity.make (1.5, Unit.dimensionless))

      (* Sqrt & Div & Sub & compatible seed conversion *)
      val dA = UnitAutograd.dualVar (Quantity.make (2.0, SiUnits.meter))
      val dB = UnitAutograd.dualVar (Quantity.make (100.0, SiUnits.centimeter))
      val dSum = UnitAutograd.dualAdd (dA, dB)
      val dDiff = UnitAutograd.dualSub (dA, dB)
      val dInv = UnitAutograd.dualDiv (UnitAutograd.dualConst (Quantity.make (6.0, SiUnits.meter)), dA)
      val dSqrt = UnitAutograd.dualSqrt (UnitAutograd.dualPow (dA, 2))
    in
      check ("kinetic energy value = 18 kg*m^2/s^2",
        approx (1e~12, Quantity.value eVal, 18.0)
        andalso Dimension.sameExponents (Quantity.dimension eVal, Dimension.energy)
        andalso Dimension.compatible (Quantity.dimension eVal, Dimension.energy));
      check ("dE/dv = 12 kg*m/s matches analytic & FD",
        approx (1e~12, Quantity.value dEdv, 12.0)
        andalso approx (1e~6, Quantity.value dEdv, fdDeriv)
        andalso Dimension.equal (Quantity.dimension dEdv, Dimension.momentum));
      check ("constant derivative has unit J/m and value 0",
        approx (1e~12, Quantity.value (#deriv constRes), 0.0)
        andalso Dimension.sameExponents (Quantity.dimension (#deriv constRes), Dimension.force)
        andalso Dimension.compatible (Quantity.dimension (#deriv constRes), Dimension.force));
      check ("oscillator x(t) and dx/dt",
        approx (1e~12, Quantity.value xPos, expectedX)
        andalso approx (1e~12, Quantity.value xVel, expectedV)
        andalso Dimension.equal (Quantity.dimension xVel, Dimension.velocity));
      check ("sin(30 deg) derivative in 1/deg",
        approx (1e~12, Quantity.value s30, 0.5)
        andalso approx (1e~12, Quantity.value ds30, expectedDs30)
        andalso Unit.sameUnit (Quantity.unit ds30, Unit.inv SiUnits.degree));
      check ("ln(exp(2*u)) derivative = 2",
        approx (1e~12, Quantity.value expV, 3.0)
        andalso approx (1e~12, Quantity.value expD, 2.0));
      check ("dualAdd/Sub with m and cm seeds, dualDiv, dualSqrt",
        approx (1e~12, Quantity.value (UnitAutograd.dualPrimal dSum), 3.0)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualDeriv dSum), 2.0)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualPrimal dDiff), 1.0)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualDeriv dDiff), 0.0)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualPrimal dInv), 3.0)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualDeriv dInv), ~1.5)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualPrimal dSqrt), 2.0)
        andalso approx (1e~12, Quantity.value (UnitAutograd.dualDeriv dSqrt), 1.0)
        andalso approx (1e~12, Dual.tangent (UnitAutograd.dualRaw dSqrt), 1.0));

      Expect.raises ("dualAdd incompatible primal units", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitAutograd.dualAdd (dA, UnitAutograd.dualConst (Quantity.make (1.0, SiUnits.second)))));
      Expect.raises ("dualMul incompatible seed variables", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitAutograd.dualMul (dA, UnitAutograd.dualVar (Quantity.make (1.0, SiUnits.second)))));
      Expect.raises ("dualLn non-positive fails", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitAutograd.dualLn (UnitAutograd.dualVar (Quantity.make (0.0, Unit.dimensionless)))));
      Expect.raises ("dualDiv by zero fails", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.dualDiv (dA, UnitAutograd.dualConst (Quantity.make (0.0, SiUnits.second)))))
    end

  fun testUnitAutogradHyper () =
    let
      (* f(x, y) = x^2 * y + x^3 / y  (with x in m, y in s => f in m^2*s if y=m/s? No, to add terms:
         U(x, y) = x^2 * y + c * x / y where c has unit m * s^2 -> both terms have unit m^2 * s! *)
      val cConst = Quantity.make (6.0, Unit.mul (SiUnits.meter, Unit.pow (SiUnits.second, 2)))
      fun f (x, y) =
        let
          val t1 = UnitAutograd.hyperMul (UnitAutograd.hyperPow (x, 2), y)
          val cH = UnitAutograd.hyperSub (t1, t1) (* zero with unit m^2*s, wait let's construct c directly! *)
          (* Note: UNIT_AUTOGRAD has hyperDiff2 + hyperAdd/Sub/Mul/Div/Pow; we can form constants via x/x or direct arithmetic *)
          val one = UnitAutograd.hyperPow (x, 0)
          val term2 = UnitAutograd.hyperDiv (UnitAutograd.hyperMul (x, UnitAutograd.hyperPow (y, 2)), y)
          val _ = cH
        in
          (* f(x, y) = x^2 * y + x * y^2 / y  = x^2 * y + x * y (Wait: units m^2*s vs m*s^2/s = m*s!) *)
          (* Let's use g(x, y) = (x^2 * y - x^2 * y) + (x^2 * y^3) / y^2 = x^2 * y, plus (x^2 * y) *)
          UnitAutograd.hyperAdd (t1, UnitAutograd.hyperDiv (UnitAutograd.hyperMul (UnitAutograd.hyperPow (x, 2), UnitAutograd.hyperPow (y, 2)), y))
        end
      (* Wait: let's test a rich polynomial with mixed partial:
         h(x, y) = (x + x)^2 * (y + 1/y * y^2) ... even simpler:
         h(x, y) = x^2 * y + x^2 * y^2 / y - x * x * y = ...
         Or: h(x, y) = x^3 * y^2 + (x^3 * y^2) * (x^0) and h2(x, y) = (x^2 * y) * (x * y) *)
      val x0 = Quantity.make (2.0, SiUnits.meter)
      val y0 = Quantity.make (3.0, SiUnits.second)
      fun poly (x, y) =
        let
          val x2y = UnitAutograd.hyperMul (UnitAutograd.hyperPow (x, 2), y)
          val x3y2 = UnitAutograd.hyperMul (x2y, UnitAutograd.hyperMul (x, y))
          val ratio = UnitAutograd.hyperDiv (UnitAutograd.hyperPow (x, 3), UnitAutograd.hyperPow (y, ~2))
        in
          UnitAutograd.hyperAdd (x3y2, UnitAutograd.hyperSub (ratio, x3y2))
          (* equals x^3 * y^2! Wait: ratio is x^3 * y^2, so x3y2 + ratio - x3y2 = x^3 * y^2!
             Even better: x3y2 + ratio = 2 * x^3 * y^2! *)
        end
      fun poly2 (x, y) =
        let
          val x2y = UnitAutograd.hyperMul (UnitAutograd.hyperPow (x, 2), y)
          val xy = UnitAutograd.hyperMul (x, y)
          val termA = UnitAutograd.hyperMul (x2y, xy) (* x^3 * y^2 *)
          val termB = UnitAutograd.hyperDiv (UnitAutograd.hyperPow (x, 3), UnitAutograd.hyperPow (y, ~2)) (* x^3 * y^2 *)
        in
          UnitAutograd.hyperAdd (termA, termB) (* 2 * x^3 * y^2 *)
        end
      val res = UnitAutograd.hyperDiff2 poly2 (x0, y0)
      (* At x=2, y=3:
         f = 2 * 8 * 9 = 144 m^3*s^2
         df/dx = 6 * x^2 * y^2 = 6 * 4 * 9 = 216 m^2*s^2
         df/dy = 4 * x^3 * y = 4 * 8 * 3 = 96 m^3*s
         d2f/dxdy = 12 * x^2 * y = 12 * 4 * 3 = 144 m^2*s *)
      val targetUnit = Unit.mul (Unit.pow (SiUnits.meter, 3), Unit.pow (SiUnits.second, 2))
      (* Finite-difference check on mixed partial *)
      val hx = 1e~4
      val hy = 1e~4
      fun evalAt (xv, yv) =
        Quantity.value (#value (UnitAutograd.hyperDiff2 poly2
          (Quantity.make (xv, SiUnits.meter), Quantity.make (yv, SiUnits.second))))
      val fdMixed =
        (evalAt (2.0 + hx, 3.0 + hy) - evalAt (2.0 + hx, 3.0 - hy)
         - evalAt (2.0 - hx, 3.0 + hy) + evalAt (2.0 - hx, 3.0 - hy))
        / (4.0 * hx * hy)
      val _ = (cConst, f, poly)
      (* Also test hyperConst, hyperScale, hyperNeg, hyperSqrt, hyperSin, hyperCos, hyperExp, hyperLn *)
      val kSpring = Quantity.make (10.0, SiUnits.newton)
      (* g(x, theta) = kSpring * sqrt(x) * sin(theta) + exp(-0.5 * ln(1 + 0)) * kSpring * cos(theta) * sqrt(x)
         Wait: simpler exact analytic check:
         g(x, th) = 2 * kSpring * sqrt(x) * sin(th) - kSpring * sqrt(x) * cos(th) *)
      fun gTrig (x, th) =
        let
          val cK = UnitAutograd.hyperConst kSpring
          val sx = UnitAutograd.hyperSqrt x
          val t1 = UnitAutograd.hyperScale (2.0,
            UnitAutograd.hyperMul (cK, UnitAutograd.hyperMul (sx, UnitAutograd.hyperSin th)))
          val t2 = UnitAutograd.hyperNeg
            (UnitAutograd.hyperMul (cK, UnitAutograd.hyperMul (sx, UnitAutograd.hyperCos th)))
        in
          UnitAutograd.hyperAdd (t1, t2)
        end
      val gRes = UnitAutograd.hyperDiff2 gTrig
        (Quantity.make (4.0, SiUnits.meter), Quantity.make (30.0, SiUnits.degree))
      val degToRad = Math.pi / 180.0
      val rad30 = Math.pi / 6.0
      val s30 = Math.sin rad30
      val c30 = Math.cos rad30
      val expectedGVal = 10.0 * 2.0 * (2.0 * s30 - c30)
      val expectedGDx = 10.0 * 0.25 * (2.0 * s30 - c30)
      val expectedGDth = 10.0 * 2.0 * degToRad * (2.0 * c30 + s30)
      val expectedGD2 = 10.0 * 0.25 * degToRad * (2.0 * c30 + s30)

      (* h(u, v) = exp(u) * ln(v) on dimensionless quantities *)
      fun hExpLn (u, v) =
        UnitAutograd.hyperMul (UnitAutograd.hyperExp u, UnitAutograd.hyperLn v)
      val hRes = UnitAutograd.hyperDiff2 hExpLn
        (Quantity.make (1.0, Unit.dimensionless), Quantity.make (Math.e, Unit.dimensionless))
    in
      check ("hyperDiff2 value = 144 m^3*s^2",
        approx (1e~10, Quantity.value (#value res), 144.0)
        andalso Unit.sameMagnitude (Quantity.unit (#value res), targetUnit));
      check ("hyperDiff2 df/dx = 216 m^2*s^2",
        approx (1e~10, Quantity.value (#dfDx res), 216.0)
        andalso Dimension.equal (Quantity.dimension (#dfDx res), Dimension.divOp (Unit.dimension targetUnit, Dimension.length)));
      check ("hyperDiff2 df/dy = 96 m^3*s",
        approx (1e~10, Quantity.value (#dfDy res), 96.0)
        andalso Dimension.equal (Quantity.dimension (#dfDy res), Dimension.divOp (Unit.dimension targetUnit, Dimension.time)));
      check ("hyperDiff2 d2f/(dx dy) = 144 m^2*s matches analytic & FD",
        approx (1e~10, Quantity.value (#d2fDxDy res), 144.0)
        andalso approx (1e~4, Quantity.value (#d2fDxDy res), fdMixed)
        andalso Dimension.equal (Quantity.dimension (#d2fDxDy res),
          Dimension.divOp (Unit.dimension targetUnit, Dimension.mul (Dimension.length, Dimension.time))));
      check ("hyperConst/Scale/Neg/Sqrt/Sin/Cos mixed partial and units",
        approx (1e~10, Quantity.value (#value gRes), expectedGVal)
        andalso approx (1e~10, Quantity.value (#dfDx gRes), expectedGDx)
        andalso approx (1e~10, Quantity.value (#dfDy gRes), expectedGDth)
        andalso approx (1e~10, Quantity.value (#d2fDxDy gRes), expectedGD2)
        andalso Dimension.equal (Quantity.dimension (#value gRes),
          Dimension.mul (Dimension.force, Dimension.powRat (Dimension.length, Rational.make (1, 2))))
        andalso Unit.sameUnit (Quantity.unit (#d2fDxDy gRes),
          Unit.divOp (Unit.mul (SiUnits.newton, Unit.powRat (SiUnits.meter, Rational.make (1, 2))),
            Unit.mul (SiUnits.meter, SiUnits.degree))));
      check ("hyperExp/hyperLn mixed partial",
        approx (1e~10, Quantity.value (#value hRes), Math.e)
        andalso approx (1e~10, Quantity.value (#dfDx hRes), Math.e)
        andalso approx (1e~10, Quantity.value (#dfDy hRes), 1.0)
        andalso approx (1e~10, Quantity.value (#d2fDxDy hRes), 1.0));

      Expect.raises ("hyperSqrt negative fails", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitAutograd.hyperSqrt (UnitAutograd.hyperConst (Quantity.make (~1.0, SiUnits.meter)))));
      Expect.raises ("hyperSin non-angle fails", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitAutograd.hyperSin (UnitAutograd.hyperConst (Quantity.make (1.0, SiUnits.meter)))));
      Expect.raises ("hyperExp degree fails with KindMismatch", isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitAutograd.hyperExp (UnitAutograd.hyperConst (Quantity.make (1.0, SiUnits.degree)))));
      Expect.raises ("hyperLn non-positive fails", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitAutograd.hyperLn (UnitAutograd.hyperConst (Quantity.make (0.0, Unit.dimensionless)))))
    end

  fun testUnitAutogradReverse () =
    let
      (* U(x) = 0.5 * sum(x^T * K * x) - F^T * x + F_cm^T * x_in_m
         Specifically:
         K is [2, 2] in N/m, x is [2, 1] in m, F is [2, 1] in N.
         U(x) = 0.5 * x^T * K * x - F^T * x  (in N*m)
         grad U(x) = K * x - F  (in N*m / m = N) *)
      val kUT = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 2], [4.0, 1.0, 1.0, 3.0]), nPerM)
      val fUT = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, 2.0]), SiUnits.newton)
      val xUT = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 1], [2.0, 1.0]), SiUnits.meter)
      val halfUT = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([1, 1], [0.5]), Unit.dimensionless)
      (* Also test varAdd with compatible unit: add 100.0 N*cm (= 1.0 N*m) *)
      val offsetCm = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([], [100.0]),
        Unit.mul (SiUnits.newton, SiUnits.centimeter))

      fun energyLoss xVar =
        let
          val kVar = UnitAutograd.varConst kUT
          val fVar = UnitAutograd.varConst fUT
          val halfVar = UnitAutograd.varConst halfUT
          val kx = UnitAutograd.varMatmul (kVar, xVar)
          (* 0.5 * sum(x * (K * x)) - sum(F * x) + 100 N*cm *)
          val quad = UnitAutograd.varMul (halfVar, UnitAutograd.varSum (UnitAutograd.varMul (xVar, kx)))
          val lin = UnitAutograd.varSum (UnitAutograd.varMul (fVar, xVar))
        in
          UnitAutograd.varAdd (UnitAutograd.varSub (quad, lin), UnitAutograd.varConst offsetCm)
        end

      val {loss, grad} = UnitAutograd.gradTensor energyLoss xUT
      (* Analytic:
         K*x = [4*2 + 1*1, 1*2 + 3*1] = [9, 5]
         0.5 * x^T * K * x = 0.5 * (2*9 + 1*5) = 11.5 N*m
         F^T * x = 1*2 + 2*1 = 4.0 N*m
         loss = 11.5 - 4.0 + 1.0 = 8.5 N*m
         grad = K*x - F = [8.0, 3.0] N *)
      val gradList = Tensor.toList (UnitTensor.values grad)

      (* Finite-difference gradient check *)
      val h = 1e~6
      fun evalLossAt (x0, x1) =
        let
          val xt = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2, 1], [x0, x1]), SiUnits.meter)
        in
          Quantity.value (#loss (UnitAutograd.gradTensor energyLoss xt))
        end
      val fd0 = (evalLossAt (2.0 + h, 1.0) - evalLossAt (2.0 - h, 1.0)) / (2.0 * h)
      val fd1 = (evalLossAt (2.0, 1.0 + h) - evalLossAt (2.0, 1.0 - h)) / (2.0 * h)

      (* Also test varDiv, varPrimal, varUnit inside gradTensor without tape *)
      val divCaptured = ref ([], Unit.dimensionless)
      val divGradRes = UnitAutograd.gradTensor (fn a =>
        let
          val b = UnitAutograd.varConst (UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [2.0, 5.0]), SiUnits.second))
          val q = UnitAutograd.varDiv (a, b)
          val () = divCaptured := (Tensor.toList (UnitTensor.values (UnitAutograd.varPrimal q)), UnitAutograd.varUnit q)
        in
          UnitAutograd.varSum q
        end) (UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [6.0, 10.0]), SiUnits.meter))
    in
      check ("gradTensor loss = 8.5 N*m",
        approx (1e~12, Quantity.value loss, 8.5)
        andalso Dimension.sameExponents (Quantity.dimension loss, Dimension.energy)
        andalso Dimension.compatible (Quantity.dimension loss, Dimension.energy));
      check ("gradTensor grad = [8.0, 3.0] N matches analytic & FD",
        approx (1e~12, List.nth (gradList, 0), 8.0)
        andalso approx (1e~12, List.nth (gradList, 1), 3.0)
        andalso approx (1e~6, List.nth (gradList, 0), fd0)
        andalso approx (1e~6, List.nth (gradList, 1), fd1)
        andalso Dimension.equal (UnitTensor.dimension grad, Dimension.force));
      check ("varDiv primal, unit, and gradTensor grad",
        approxList (1e~12, #1 (!divCaptured), [3.0, 2.0])
        andalso Dimension.equal (Unit.dimension (#2 (!divCaptured)), Dimension.velocity)
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values (#grad divGradRes)), [0.5, 0.2])
        andalso Dimension.equal (UnitTensor.dimension (#grad divGradRes), Dimension.inv Dimension.time));

      Expect.raises ("varAdd incompatible units fails", isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitAutograd.gradTensor (fn v =>
          UnitAutograd.varAdd (v, UnitAutograd.varConst fUT)) xUT));
      Expect.raises ("gradTensor rejects non-scalar loss", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitAutograd.gradTensor (fn v => v) xUT))
    end

  fun testAuditRegressions () =
    let
      (* Regression 1: exact 1/N linear conversion (35.0 cm -> 0.35 m bit-exact!) *)
      val cm35 = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [35.0, 9.0]), SiUnits.centimeter)
      val mExact = UnitTensor.convert (cm35, SiUnits.meter)
      val mVals = Tensor.toList (UnitTensor.values mExact)
      val f32Cm = UnitTensor.make (
        Tensor.fromList TensorDtype.f32 ([1], [Real32.fromLarge IEEEReal.TO_NEAREST 35.0]),
        SiUnits.centimeter)
      val f32M = UnitTensor.convertF32 (f32Cm, SiUnits.meter)

      (* Regression 2: odd-denominator powRat on negative values ((~8 m^3)^(1/3) = ~2 m, ^(2/3) = 4 m^2) *)
      val negVol = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [~8.0, ~27.0]), Unit.pow (SiUnits.meter, 3))
      val cbrtNeg = UnitTensor.powRat (negVol, Rational.make (1, 3))
      val pow23Neg = UnitTensor.powRat (negVol, Rational.make (2, 3))

      (* Regression 3: logarithmic dBm quantity rejected by UnitAutograd entry points *)
      val dbmQty = Quantity.make (10.0, SiUnits.dBm)

      (* Regression 4: NaN/Inf rejected in dualScale/hyperScale/dualSqrt/dualLn/hyperSqrt/hyperLn *)
      val dOne = UnitAutograd.dualVar (Quantity.make (1.0, Unit.dimensionless))
      val hOne = UnitAutograd.hyperConst (Quantity.make (1.0, Unit.dimensionless))
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val dOverflow = UnitAutograd.dualPow (UnitAutograd.dualConst (Quantity.make (1.0e200, Unit.dimensionless)), 2)
      val hOverflow = UnitAutograd.hyperPow (UnitAutograd.hyperConst (Quantity.make (1.0e200, Unit.dimensionless)), 2)

      (* Regression 5: empty tensor mean/sum/norm & 0x0 det *)
      val emptyM = UnitTensor.make (Tensor.zeros TensorDtype.f64 [0], SiUnits.meter)
      val sumEmpty = UnitTensor.sum emptyM
      val normEmpty = UnitTensor.norm (emptyM, Tensor.NormL2)
      val det0 = UnitTensor.det (UnitTensor.make (Tensor.zeros TensorDtype.f64 [0, 0], SiUnits.meter))

      (* Regression 6: constant loss in gradTensor yields zero gradient with exact unit *)
      val xVec = UnitTensor.make (Tensor.fromList TensorDtype.f64 ([2], [3.0, 4.0]), SiUnits.meter)
      val constLoss = UnitTensor.fromScalar (Quantity.make (5.0, SiUnits.joule))
      val {loss = cLoss, grad = cGrad} =
        UnitAutograd.gradTensor (fn _ => UnitAutograd.varConst constLoss) xVec
    in
      check ("convert 35 cm -> 0.35 m is bit-exact via exact division",
        Real.== (List.nth (mVals, 0), 0.35)
        andalso Real.== (List.nth (mVals, 1), 0.09)
        andalso Real32.== (Tensor.item (UnitTensor.values f32M), Real32.fromLarge IEEEReal.TO_NEAREST 0.35));
      check ("powRat handles negative values for odd denominators (1/3 and 2/3)",
        approxList (1e~12, Tensor.toList (UnitTensor.values cbrtNeg), [~2.0, ~3.0])
        andalso Dimension.equal (UnitTensor.dimension cbrtNeg, Dimension.length)
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values pow23Neg), [4.0, 9.0])
        andalso Dimension.equal (UnitTensor.dimension pow23Neg, Dimension.area));
      check ("empty tensor sum/norm = 0 and 0x0 det = 1 dimensionless",
        Real.== (Quantity.value sumEmpty, 0.0)
        andalso Real.== (Quantity.value normEmpty, 0.0)
        andalso Real.== (Quantity.value det0, 1.0)
        andalso Dimension.isPlainDimensionless (Quantity.dimension det0));
      check ("gradTensor with constant loss gives zero gradient with J/m unit",
        approx (1e~12, Quantity.value cLoss, 5.0)
        andalso approxList (1e~12, Tensor.toList (UnitTensor.values cGrad), [0.0, 0.0])
        andalso Dimension.compatible (UnitTensor.dimension cGrad, Dimension.force));

      Expect.raises ("UnitTensor.mean rejects empty tensor", isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitTensor.mean emptyM));
      Expect.raises ("dualVar rejects logarithmic dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitAutograd.dualVar dbmQty));
      Expect.raises ("dualConst rejects logarithmic dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitAutograd.dualConst dbmQty));
      Expect.raises ("hyperConst rejects logarithmic dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitAutograd.hyperConst dbmQty));
      Expect.raises ("hyperDiff2 rejects logarithmic dBm", isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitAutograd.hyperDiff2 (fn (a, _) => a) (dbmQty, Quantity.make (1.0, SiUnits.meter))));
      Expect.raises ("dualScale rejects NaN", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.dualScale (nanVal, dOne)));
      Expect.raises ("hyperScale rejects Inf", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.hyperScale (infVal, hOne)));
      Expect.raises ("dualSqrt rejects non-finite primal", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.dualSqrt dOverflow));
      Expect.raises ("dualLn rejects non-finite primal", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.dualLn dOverflow));
      Expect.raises ("hyperSqrt rejects non-finite primal", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.hyperSqrt hOverflow));
      Expect.raises ("hyperLn rejects non-finite primal", isUnitErr UnitError.Overflow,
        fn () => ignore (UnitAutograd.hyperLn hOverflow))
    end

  val suite = Test.describe "units/tensor" [
    Test.it "UnitTensor core, conversions, views" testUnitTensorCoreAndViews,
    Test.it "UnitTensor broadcast & elementary" testUnitTensorBroadcastAndElem,
    Test.it "UnitTensor linear algebra & eigen" testUnitTensorLinalg,
    Test.it "UnitAutograd forward dual" testUnitAutogradDual,
    Test.it "UnitAutograd hyper-dual" testUnitAutogradHyper,
    Test.it "UnitAutograd reverse tape" testUnitAutogradReverse,
    Test.it "audit regressions (exact 1/N, odd-root powRat, log/NaN AD)" testAuditRegressions
  ]
end

structure UnitsTensorTestsMain =
  Main (struct val name = "units/tensor" val tests = UnitsTensorTests.suite end)
val () = UnitsTensorTestsMain.main ()
