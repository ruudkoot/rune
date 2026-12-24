(* libraries: test/unit test/property units collections unicode rational pretty source calendar *)
(* QuickCheck property-based tests for lib/units (W6 / M16):
   1. Dimension: abelian group axioms over Rational.t exponents, powRat
      composition, StrictKinds vs IgnoreKinds.
   2. ExactQuantity: exact rational & pi-canceling loop-closure.
   3. Quantity & UnitConvert: affine-torsor laws, logarithmic dBm<->W &
      pH<->mol/L round-trips, and QuantityVec linearity.
   4. UncertainQuantity: exact self-cancellation, linear combination
      covariance J * Sigma * J^T, Cholesky fromCorrelated covariance recovery,
      and nonlinear finite-difference Jacobian agreement.
   5. StaticQty: lossless fromDyn tag (toDyn tag q) = q across all 39 tags.
   6. DimAnalysis: random Rational.t dimensional matrices satisfying
      nullspace prod_j dim(v_j)^e_ij = 1, rank/count n - r, and basis
      independence. *)
structure UnitsPropsTests =
struct
  fun runProp (name : string, cases : int, smallScope : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 80,
        maxDiscards = cases * 6,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = smallScope
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (relTol : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))

  val baseDimsVec : Dimension.base_dim vector = Vector.fromList [
    Dimension.Length,
    Dimension.Mass,
    Dimension.Time,
    Dimension.Current,
    Dimension.Temperature,
    Dimension.Amount,
    Dimension.LuminousIntensity,
    Dimension.Information,
    Dimension.Custom "Pixel"
  ]

  val genSmallRat : Rational.t Gen.gen =
    Gen.map2 (fn (n, d) => Rational.make (IntInf.fromInt n, IntInf.fromInt d))
      (Gen.intRange (~6, 6), Gen.intRange (1, 5))

  val genNonZeroRat : Rational.t Gen.gen =
    Gen.map2 (fn (s, (n, d)) =>
      let val mag = Rational.make (IntInf.fromInt n, IntInf.fromInt d)
      in if s then mag else Rational.~ mag end)
      (Gen.bool, Gen.pair (Gen.intRange (1, 12), Gen.intRange (1, 7)))

  val genPlainDim : Dimension.t Gen.gen =
    Gen.map (fn pairs =>
      Dimension.fromExponents
        (List.map (fn (idx, q) => (Vector.sub (baseDimsVec, idx), q)) pairs))
      (Gen.listOf (Gen.intRange (0, 5))
        (Gen.pair (Gen.intRange (0, Vector.length baseDimsVec - 1), genSmallRat)))

  val genScaledReal : real Gen.gen =
    Gen.map (fn k => Real.fromInt k * 0.125) (Gen.intRange (~200, 200))

  (* 1. Dimension: abelian group axioms, powRat composition, StrictKinds vs IgnoreKinds *)
  fun lawDimensionAbelianGroupAndKinds () =
    let
      val gen = Gen.triple (Gen.triple (genPlainDim, genPlainDim, genPlainDim),
                            genSmallRat, genSmallRat)
      fun show ((a, b, c), p, q) =
        Dimension.toString a ^ " | " ^ Dimension.toString b ^ " | "
        ^ Dimension.toString c ^ " | p=" ^ Rational.toString p
        ^ " | q=" ^ Rational.toString q
      val kindPairs = [
        (Dimension.energy, Dimension.torque),
        (Dimension.frequency, Dimension.activity),
        (Dimension.frequency, Dimension.angularVelocity),
        (Dimension.angularVelocity, Dimension.activity),
        (Dimension.absorbedDose, Dimension.equivalentDose),
        (Dimension.angle, Dimension.solidAngle)
      ]
    in
      runProp ("units-dimension-abelian-group-and-kinds", 60, 10,
        Prop.forAllGen (gen, show) (fn ((a, b, c), p, q) =>
          let
            val assoc = Dimension.equal (Dimension.mul (Dimension.mul (a, b), c),
                                         Dimension.mul (a, Dimension.mul (b, c)))
            val comm = Dimension.equal (Dimension.mul (a, b), Dimension.mul (b, a))
            val ident = Dimension.equal (Dimension.mul (a, Dimension.one), a)
                        andalso Dimension.equal (Dimension.mul (Dimension.one, a), a)
            val invLaw = Dimension.isPlainDimensionless (Dimension.mul (a, Dimension.inv a))
            val divLaw = Dimension.equal (Dimension.divOp (a, b), Dimension.mul (a, Dimension.inv b))
            val powComp = Dimension.equal (
              Dimension.powRat (Dimension.powRat (a, p), q),
              Dimension.powRat (a, Rational.* (p, q)))
            val powDist = Dimension.equal (
              Dimension.powRat (Dimension.mul (a, b), p),
              Dimension.mul (Dimension.powRat (a, p), Dimension.powRat (b, p)))
            val powZero = Dimension.isPlainDimensionless (Dimension.powRat (a, Rational.zero))
            val kindChecks = List.all (fn (k1, k2) =>
              not (Dimension.compatible (k1, k2))
              andalso not (Dimension.compatibleWith Dimension.StrictKinds (k1, k2))
              andalso Dimension.compatibleWith Dimension.IgnoreKinds (k1, k2)
              andalso Dimension.compatible (k1, Dimension.stripKind k1)
              andalso Dimension.compatible (Dimension.stripKind k2, k2)) kindPairs
          in
            Prop.holds (assoc andalso comm andalso ident andalso invLaw andalso divLaw
                        andalso powComp andalso powDist andalso powZero andalso kindChecks)
          end))
    end

  (* 2. ExactQuantity: exact rational & pi-canceling loop-closure *)
  fun lawExactQuantityLoopClosure () =
    let
      val linearPairs : (Unit.t * Unit.t) vector = Vector.fromList [
        (SiUnits.degree, SiUnits.turn),
        (SiUnits.degree, SiUnits.arcsec),
        (SiUnits.arcmin, SiUnits.gradian),
        (SiUnits.inch, SiUnits.foot),
        (SiUnits.foot, SiUnits.mile),
        (SiUnits.meter, SiUnits.kilometer),
        (SiUnits.byte, SiUnits.kibibyte),
        (SiUnits.calorieIt, SiUnits.joule),
        (SiUnits.bar, SiUnits.pascal),
        (SiUnits.atm, SiUnits.torr),
        (Unit.divOp (SiUnits.inch, SiUnits.minute), Unit.divOp (SiUnits.foot, SiUnits.hour)),
        (Unit.pow (SiUnits.foot, 2), Unit.pow (SiUnits.inch, 2))
      ]
      val affinePairs : (Unit.t * Unit.t) vector = Vector.fromList [
        (SiUnits.degC, SiUnits.degF),
        (SiUnits.degC, SiUnits.kelvin),
        (SiUnits.degF, SiUnits.degR),
        (SiUnits.kelvin, SiUnits.degF)
      ]
      val gen = Gen.triple (genNonZeroRat,
                            Gen.intRange (0, Vector.length linearPairs - 1),
                            Gen.intRange (0, Vector.length affinePairs - 1))
      fun show (q, iLin, iAff) =
        "q=" ^ Rational.toString q ^ " lin=" ^ Int.toString iLin ^ " aff=" ^ Int.toString iAff
    in
      runProp ("units-exact-quantity-loop-closure", 60, 10,
        Prop.forAllGen (gen, show) (fn (qVal, iLin, iAff) =>
          let
            val (u1, u2) = Vector.sub (linearPairs, iLin)
            val eq1 = ExactQuantity.make (qVal, u1)
            val roundLin = ExactQuantity.to (ExactQuantity.to (eq1, u2), u1)
            val linOk = ExactQuantity.value roundLin = qVal
                        andalso Unit.sameUnit (ExactQuantity.unit roundLin, u1)

            val (a1, a2) = Vector.sub (affinePairs, iAff)
            val pt1 = ExactQuantity.point (qVal, a1)
            val roundAff = ExactQuantity.pointTo (ExactQuantity.pointTo (pt1, a2), a1)
            val affOk = ExactQuantity.pointValue roundAff = qVal
                        andalso Unit.sameUnit (ExactQuantity.pointUnit roundAff, a1)
          in
            Prop.holds (linOk andalso affOk)
          end))
    end

  (* 3. Quantity & UnitConvert: affine-torsor laws, logarithmic round-trips, QuantityVec linearity *)
  fun lawQuantityTorsorLogAndVec () =
    let
      val psig = Option.valOf (UnitRegistry.lookup (UnitRegistry.default, "psig"))
      val affineUnits = Vector.fromList [SiUnits.degC, SiUnits.degF, SiUnits.kelvin, SiUnits.degR, psig]
      val gen = Gen.triple (
        Gen.triple (genScaledReal, genScaledReal, genScaledReal),
        Gen.pair (Gen.intRange (0, Vector.length affineUnits - 1),
                  Gen.intRange (0, Vector.length affineUnits - 1)),
        Gen.pair (Gen.intRange (~60, 60), Gen.listOf (Gen.intRange (1, 12)) genScaledReal)
      )
      fun show ((v1, v2, d), (i1, i2), (dbVal, xs)) =
        "v1=" ^ Real.toString v1 ^ " v2=" ^ Real.toString v2 ^ " d=" ^ Real.toString d
        ^ " u=(" ^ Int.toString i1 ^ "," ^ Int.toString i2 ^ ")"
        ^ " db=" ^ Int.toString dbVal ^ " len=" ^ Int.toString (List.length xs)
    in
      runProp ("units-quantity-torsor-log-vec-linearity", 60, 10,
        Prop.forAllGen (gen, show) (fn ((v1, v2, d), (i1, i2), (dbRaw, xs)) =>
          let
            val u1 = Vector.sub (affineUnits, i1)
            val u2 = Vector.sub (affineUnits, i2)
            (* Restrict to temperature family or pressure family *)
            val (ua, ub) =
              if Unit.isCompatible (u1, u2) then (u1, u2) else (SiUnits.degC, SiUnits.degF)
            val p1 = Quantity.point (v1, ua)
            val p2 = Quantity.point (v2, ub)
            val delta = Quantity.make (d, Unit.deltaOf ua)

            (* Torsor law 1: pointSub (pointAdd (p1, delta), p1) = delta *)
            val subBack = Quantity.pointSub (Quantity.pointAdd (p1, delta), p1)
            val torsor1 = relApprox (1.0e~11, 1.0e~11, Quantity.value subBack, d)
                          andalso Unit.sameUnit (Quantity.unit subBack, Unit.deltaOf ua)

            (* Torsor law 2: pointAdd (p1, pointSub (p2, p1)) = p2 *)
            val shiftedToP2 = Quantity.pointTo (Quantity.pointAdd (p1, Quantity.pointSub (p2, p1)), ub)
            val torsor2 = relApprox (1.0e~11, 1.0e~11, Quantity.pointValue shiftedToP2, v2)

            (* Torsor law 3: pointSub (p1, p2) = neg (pointSub (p2, p1)) *)
            val d12 = Quantity.pointSub (p1, p2)
            val d21 = Quantity.neg (Quantity.pointSub (p2, p1))
            val torsor3 = Quantity.close {relTol = 1.0e~11, absTol = 1.0e~11} (d12, d21)

            (* Logarithmic dBm <-> W round-trip (< 1e-13) *)
            val dbmVal = Real.fromInt dbRaw * 0.5
            val wFromDbm = UnitConvert.convertReal {src = SiUnits.dBm, dst = SiUnits.watt, value = dbmVal}
            val dbmRound = UnitConvert.convertReal {src = SiUnits.watt, dst = SiUnits.dBm, value = wFromDbm}
            val dbmOk = relApprox (1.0e~13, 1.0e~13, dbmRound, dbmVal)

            (* Logarithmic pH <-> mol/L round-trip (< 1e-13) *)
            val molPerL = Unit.divOp (SiUnits.mole, SiUnits.liter)
            val phVal = 7.0 + Real.fromInt (dbRaw mod 14) * 0.5
            val concFromPh = UnitConvert.convertReal {src = SiUnits.pH, dst = molPerL, value = phVal}
            val phRound = UnitConvert.convertReal {src = molPerL, dst = SiUnits.pH, value = concFromPh}
            val phOk = relApprox (1.0e~13, 1.0e~13, phRound, phVal)

            (* QuantityVec linearity *)
            val ys = List.map (fn x => 0.5 * x + 1.0) xs
            val va = QuantityVec.fromList (xs, SiUnits.meter)
            val vb = QuantityVec.fromList (ys, SiUnits.centimeter)
            val k = 2.75
            val lhsScale = QuantityVec.scale (k, QuantityVec.add (va, vb))
            val rhsScale = QuantityVec.add (QuantityVec.scale (k, va), QuantityVec.scale (k, vb))
            val vecScaleOk = ListPair.all (fn (a, b) => relApprox (1.0e~12, 1.0e~12, a, b))
              (QuantityVec.toList lhsScale, QuantityVec.toList rhsScale)

            val lhsSum = QuantityVec.sum (QuantityVec.scale (k, va))
            val rhsSum = Quantity.scale (k, QuantityVec.sum va)
            val vecSumOk = Quantity.close {relTol = 1.0e~12, absTol = 1.0e~12} (lhsSum, rhsSum)

            val lhsDot = QuantityVec.dot (QuantityVec.scale (k, va), vb)
            val rhsDot = Quantity.scale (k, QuantityVec.dot (va, vb))
            val vecDotOk = Quantity.close {relTol = 1.0e~12, absTol = 1.0e~12} (lhsDot, rhsDot)

            val lhsConv = QuantityVec.convert (QuantityVec.add (va, vb), SiUnits.kilometer)
            val rhsConv = QuantityVec.add (QuantityVec.convert (va, SiUnits.kilometer),
                                           QuantityVec.convert (vb, SiUnits.kilometer))
            val vecConvOk = ListPair.all (fn (a, b) => relApprox (1.0e~12, 1.0e~12, a, b))
              (QuantityVec.toList lhsConv, QuantityVec.toList rhsConv)
          in
            Prop.holds (torsor1 andalso torsor2 andalso torsor3 andalso dbmOk andalso phOk
                        andalso vecScaleOk andalso vecSumOk andalso vecDotOk andalso vecConvOk)
          end))
    end

  (* 4. UncertainQuantity: self-cancellation, linear J*Sigma*J^T, Cholesky recovery, nonlinear Jacobian *)
  fun lawUncertainGumAndCholesky () =
    let
      val genMat = Gen.listOf (Gen.return 9) (Gen.intRange (~4, 4))
      val genCoefs = Gen.pair (Gen.listOf (Gen.return 3) (Gen.intRange (~5, 5)),
                               Gen.listOf (Gen.return 3) (Gen.intRange (~5, 5)))
      val genNl = Gen.triple (Gen.intRange (5, 40), Gen.intRange (5, 40), Gen.intRange (1, 10))
      val gen = Gen.triple (genMat, genCoefs, genNl)
      fun show (_, _, (a, b, s)) =
        "a=" ^ Int.toString a ^ " b=" ^ Int.toString b ^ " s=" ^ Int.toString s
    in
      runProp ("units-uncertain-gum-cholesky-jacobian", 40, 8,
        Prop.forAllGen (gen, show) (fn (aInts, (cInts, dInts), (nx, ny, ns)) =>
          let
            val n = 3
            val aRows = Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j => Real.fromInt (List.nth (aInts, i * n + j)) * 0.25))
            (* Sigma = A^T A, guaranteed symmetric PSD *)
            val sigma = Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j =>
                let
                  fun sumK (k, acc) =
                    if k >= n then acc
                    else sumK (k + 1, acc + Vector.sub (Vector.sub (aRows, k), i)
                                           * Vector.sub (Vector.sub (aRows, k), j))
                in
                  sumK (0, 0.0)
                end))
            val means = Vector.fromList [10.0, 20.0, 30.0]
            val units = Vector.fromList [SiUnits.meter, SiUnits.meter, SiUnits.meter]
            val tags = Vector.fromList [SOME "x0", SOME "x1", SOME "x2"]
            val xs = UncertainQuantity.fromCorrelated {
              means = means, covMatrix = sigma, units = units, tags = tags
            }

            (* 4a. Covariance recovery *)
            val covRecOk =
              let
                fun checkPair (i, j) =
                  approx (1.0e~11,
                    UncertainQuantity.covariance (Vector.sub (xs, i), Vector.sub (xs, j)),
                    Vector.sub (Vector.sub (sigma, i), j))
              in
                List.all (fn i => List.all (fn j => checkPair (i, j)) [0, 1, 2]) [0, 1, 2]
              end

            (* 4b. Linear combination J * Sigma * J^T *)
            val cs = Vector.fromList (List.map (fn k => Real.fromInt k * 0.5) cInts)
            val ds = Vector.fromList (List.map (fn k => Real.fromInt k * 0.5) dInts)
            fun linComb coefs =
              let
                val t0 = UncertainQuantity.scale (Vector.sub (coefs, 0), Vector.sub (xs, 0))
                val t1 = UncertainQuantity.scale (Vector.sub (coefs, 1), Vector.sub (xs, 1))
                val t2 = UncertainQuantity.scale (Vector.sub (coefs, 2), Vector.sub (xs, 2))
              in
                UncertainQuantity.add (UncertainQuantity.add (t0, t1), t2)
              end
            val yComb = linComb cs
            val zComb = linComb ds
            fun quadForm (u, v) =
              let
                fun loopI (i, acc) =
                  if i >= n then acc
                  else
                    let
                      fun loopJ (j, accJ) =
                        if j >= n then accJ
                        else loopJ (j + 1, accJ + Vector.sub (u, i)
                                                 * Vector.sub (Vector.sub (sigma, i), j)
                                                 * Vector.sub (v, j))
                    in
                      loopI (i + 1, acc + loopJ (0, 0.0))
                    end
              in
                loopI (0, 0.0)
              end
            val linCovOk =
              approx (1.0e~11, UncertainQuantity.variance yComb, quadForm (cs, cs))
              andalso approx (1.0e~11, UncertainQuantity.covariance (yComb, zComb), quadForm (cs, ds))

            (* 4c. Exact self-cancellation *)
            val xVal = Real.fromInt nx * 0.25
            val yVal = Real.fromInt ny * 0.25
            val sx = Real.fromInt ns * 0.01
            val sy = Real.fromInt (11 - ns) * 0.01
            val ux = UncertainQuantity.fromValUnc {value = xVal, stdUnc = sx, unit = SiUnits.meter, tag = SOME "x"}
            val uy = UncertainQuantity.fromValUnc {value = yVal, stdUnc = sy, unit = SiUnits.second, tag = SOME "y"}
            val selfSub = UncertainQuantity.sub (ux, ux)
            val selfDiv = UncertainQuantity.divOp (ux, ux)
            val cancelOk =
              Real.== (UncertainQuantity.stdUnc selfSub, 0.0)
              andalso Real.== (UncertainQuantity.value selfSub, 0.0)
              andalso Real.== (UncertainQuantity.stdUnc selfDiv, 0.0)
              andalso approx (1.0e~15, UncertainQuantity.value selfDiv, 1.0)

            (* 4d. Nonlinear finite-difference Jacobian agreement *)
            val rX = UncertainQuantity.divOp (ux, UncertainQuantity.exact (xVal + 1.0, SiUnits.meter))
            val term1 = UncertainQuantity.divOp (UncertainQuantity.pow (ux, 2), uy)
            val term2 = UncertainQuantity.mul (
              UncertainQuantity.sqrt (UncertainQuantity.divOp (UncertainQuantity.pow (ux, 4), UncertainQuantity.pow (uy, 2))),
              UncertainQuantity.add (
                UncertainQuantity.sin rX,
                UncertainQuantity.add (UncertainQuantity.cos rX,
                  UncertainQuantity.exp (UncertainQuantity.ln rX))))
            val fUnc = UncertainQuantity.add (term1, term2)
            fun fReal (xv, yv) =
              let
                val rv = xv / (xVal + 1.0)
                val t1 = (xv * xv) / yv
                val t2 = Math.sqrt ((xv * xv * xv * xv) / (yv * yv)) * (Math.sin rv + Math.cos rv + Math.exp (Math.ln rv))
              in
                t1 + t2
              end
            val h = 1.0e~6
            val dfDx = (fReal (xVal + h, yVal) - fReal (xVal - h, yVal)) / (2.0 * h)
            val dfDy = (fReal (xVal, yVal + h) - fReal (xVal, yVal - h)) / (2.0 * h)
            val fdStdUnc = Math.sqrt (dfDx * dfDx * sx * sx + dfDy * dfDy * sy * sy)
            val jacOk =
              relApprox (1.0e~8, 1.0e~10, UncertainQuantity.value fUnc, fReal (xVal, yVal))
              andalso relApprox (1.0e~8, 1.0e~10, UncertainQuantity.stdUnc fUnc, fdStdUnc)
          in
            Prop.holds (covRecOk andalso linCovOk andalso cancelOk andalso jacOk)
          end))
    end

  (* 5. StaticQty: lossless fromDyn tag (toDyn tag q) = q across all 39 tags *)
  fun checkStaticTagRoundTrip (tag : 'd StaticQty.dim_tag, v : real) : bool =
    let
      val u = StaticQty.tagUnit tag
      val qIn = Quantity.make (v, u)
      val qOut = StaticQty.toDyn tag (StaticQty.fromDyn tag qIn)
      val ptIn = Quantity.point (v, u)
      val ptOut = StaticQty.pointToDyn tag (StaticQty.pointFromDyn tag ptIn)
    in
      relApprox (1.0e~14, 1.0e~14, Quantity.value qOut, v)
      andalso Unit.sameUnit (Quantity.unit qOut, u)
      andalso relApprox (1.0e~14, 1.0e~14, Quantity.pointValue ptOut, v)
      andalso Unit.sameUnit (Quantity.pointUnit ptOut, u)
    end

  fun lawStaticQtyBridgeRoundTrip () =
    let
      val gen = Gen.pair (genScaledReal, Gen.intRange (1, 100))
      fun show (v, k) = "v=" ^ Real.toString v ^ " k=" ^ Int.toString k
    in
      runProp ("units-static-qty-39-tags-roundtrip", 50, 10,
        Prop.forAllGen (gen, show) (fn (v, k) =>
          let
            val all39 =
              checkStaticTagRoundTrip (StaticQty.tagDimensionless, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagLength, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagMass, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagTime, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagCurrent, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagTemp, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagAmount, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagLuminosity, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagInfo, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagAngle, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagSolidAngle, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagArea, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagVolume, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagVelocity, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagAcceleration, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagForce, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagEnergy, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagTorque, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagPower, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagPressure, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagFrequency, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagAngularVel, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagActivity, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagCharge, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagVoltage, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagResistance, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagConductance, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagCapacitance, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagInductance, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagMagneticFlux, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagMagneticField, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagDensity, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagMomentum, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagDynamicViscosity, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagEntropy, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagMolarMass, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagConcentration, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagAbsorbedDose, v)
              andalso checkStaticTagRoundTrip (StaticQty.tagEquivalentDose, v)
            (* Also verify scaled unit round-trip via StaticQty.fromDyn / toDyn *)
            val sKm = Real.fromInt k
            val stLen = StaticQty.fromDyn StaticQty.tagLength (Quantity.make (sKm, SiUnits.kilometer))
            val lenOk = relApprox (1.0e~12, 1.0e~12, StaticQty.inMeters stLen, sKm * 1000.0)
          in
            Prop.holds (all39 andalso lenOk)
          end))
    end

  (* 6. DimAnalysis: random Rational.t matrices -> nullspace = 1, count = n - r, independent *)
  fun rationalMatrixRank (rows : Rational.t array array, m : int, n : int) : int =
    let
      fun swapRows (r1, r2) =
        if r1 = r2 then ()
        else
          let
            val a = Array.sub (rows, r1)
            val b = Array.sub (rows, r2)
          in
            Array.update (rows, r1, b);
            Array.update (rows, r2, a)
          end
      fun loop (row, col, rank) =
        if row >= m orelse col >= n then rank
        else
          let
            fun findPiv r =
              if r >= m then NONE
              else if not (Rational.isZero (Array.sub (Array.sub (rows, r), col))) then SOME r
              else findPiv (r + 1)
          in
            case findPiv row of
              NONE => loop (row, col + 1, rank)
            | SOME pRow =>
                let
                  val () = swapRows (row, pRow)
                  val pivRow = Array.sub (rows, row)
                  val pivVal = Array.sub (pivRow, col)
                  fun normCol c =
                    if c >= n then ()
                    else
                      (Array.update (pivRow, c, Rational./ (Array.sub (pivRow, c), pivVal));
                       normCol (c + 1))
                  val () = normCol col
                  fun elim r =
                    if r >= m then ()
                    else if r = row then elim (r + 1)
                    else
                      let
                        val cur = Array.sub (rows, r)
                        val fac = Array.sub (cur, col)
                      in
                        if not (Rational.isZero fac) then
                          let
                            fun subCol c =
                              if c >= n then ()
                              else
                                (Array.update (cur, c,
                                   Rational.- (Array.sub (cur, c), Rational.* (fac, Array.sub (pivRow, c))));
                                 subCol (c + 1))
                          in
                            subCol col
                          end
                        else ();
                        elim (r + 1)
                      end
                  val () = elim 0
                in
                  loop (row + 1, col + 1, rank + 1)
                end
          end
    in
      loop (0, 0, 0)
    end

  fun lawDimAnalysisNullspaceAndRank () =
    let
      val basisSubset = Vector.fromList [
        Dimension.Length, Dimension.Mass, Dimension.Time, Dimension.Current
      ]
      val genMatRat =
        Gen.map2 (fn (n, d) => Rational.make (IntInf.fromInt n, IntInf.fromInt d))
          (Gen.intRange (~3, 3), Gen.intRange (1, 3))
      val genVarDim =
        Gen.map (fn es =>
          Dimension.fromExponents
            (List.map (fn (i, q) => (Vector.sub (basisSubset, i), q))
              (ListPair.zip (List.tabulate (Vector.length basisSubset, fn k => k), es))))
          (Gen.listOf (Gen.return (Vector.length basisSubset)) genMatRat)
      val gen = Gen.bind (Gen.intRange (3, 6)) (fn n => Gen.listOf (Gen.return n) genVarDim)
      fun show ds =
        "n=" ^ Int.toString (List.length ds) ^ " dims="
        ^ String.concatWith "," (List.map Dimension.toString ds)
    in
      runProp ("units-dim-analysis-nullspace-rank", 50, 10,
        Prop.forAllGen (gen, show) (fn dims =>
          let
            val n = List.length dims
            val vars : DimAnalysis.var_spec list =
              ListPair.map (fn (i, d) => {name = "v" ^ Int.toString i, dim = d})
                (List.tabulate (n, fn i => i), dims)
            val pis = DimAnalysis.buckinghamPi vars
            val r = DimAnalysis.dimensionRank dims
            val varVec = Vector.fromList dims
            fun findExp nm =
              case Int.fromString (String.extract (nm, 1, NONE)) of
                SOME idx => idx
              | NONE => ~1
            val allDimless = List.all (fn g : DimAnalysis.pi_group =>
              let
                val prod = List.foldl (fn ((nm, q), acc) =>
                  let val idx = findExp nm
                  in Dimension.mul (acc, Dimension.powRat (Vector.sub (varVec, idx), q)) end)
                  Dimension.one (#factors g)
              in
                Dimension.isDimensionless prod andalso not (List.null (#factors g))
              end) pis
            val nPi = List.length pis
            val countOk = (nPi = n - r)
            val indepOk =
              if nPi = 0 then true
              else
                let
                  val mat = Array.tabulate (nPi, fn i =>
                    let
                      val row = Array.array (n, Rational.zero)
                      val g = List.nth (pis, i)
                    in
                      List.app (fn (nm, q) =>
                        Array.update (row, findExp nm, q)) (#factors g);
                      row
                    end)
                in
                  rationalMatrixRank (mat, nPi, n) = nPi
                end
          in
            Prop.holds (allDimless andalso countOk andalso indepOk)
          end))
    end

  val tests =
    Test.describe "units/props"
      [Test.it "dimension-abelian-group-and-kinds" lawDimensionAbelianGroupAndKinds,
       Test.it "exact-quantity-loop-closure" lawExactQuantityLoopClosure,
       Test.it "quantity-torsor-log-vec-linearity" lawQuantityTorsorLogAndVec,
       Test.it "uncertain-gum-cholesky-jacobian" lawUncertainGumAndCholesky,
       Test.it "static-qty-39-tags-roundtrip" lawStaticQtyBridgeRoundTrip,
       Test.it "dim-analysis-nullspace-rank" lawDimAnalysisNullspaceAndRank]
end

structure UnitsPropsTestsMain =
  Main (struct val name = "units/props" val tests = UnitsPropsTests.tests end)
val () = UnitsPropsTestsMain.main ()
