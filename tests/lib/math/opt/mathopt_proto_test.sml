(* libraries: test/unit io tensor sparse math/opt math/opt/io *)
(* Comprehensive unit and wire-compatibility test suite for Pillar 4 Milestone
   P4.M2 MathOpt Protobuf v3 codecs (`OptProto` and `OptIo`):
   - `ModelProto` lossless round-trips for LP, MILP, QP, QCQP, SOCP (standard
     and rotated), indicator constraints (including indicator_id = 0 and
     activate_on_zero), SOS1, SOS2, and prioritized auxiliary objectives
   - `ModelUpdateProto` round-trips via `encodeMathOptUpdate`/`decodeMathOptUpdate`
     with `OptModel.applyEdits`, single-sided bound updates, explicit 0.0 term
     deletion, plus full `encodeMathOptUpdateRaw`/`decodeMathOptUpdateRaw`/
     `applyMathOptUpdate` covering objective, quadratic, SOC, SOS1/2, indicator,
     and auxiliary-objective updates
   - `SolveResultProto` round-trips for Optimal, Infeasible (with DualRay),
     Unbounded (with PrimalRay), all 9 `OptModel.status` values, all 5
     `OptLp.basis_status` values, `ObjectiveBoundsProto`, `SolveStatsProto`
     with `Duration`, and `OptModel.solution` interop
   - `ComputeInfeasibleSubsystemResultProto` round-trips with live `OptIis.compute`
     and `OptIis.verifyIis`, plus full `ModelSubsetProto` coverage
   - Hand-crafted OR-Tools v10.0 proto3 wire payloads (sparse IDs, out-of-order
     fields, unpacked repeated fields, unknown field skipping)
   - `OptIo` plain `.pb` and Gzip `.pb.gz` file round-trips for MathOpt models
     and results
   - `OptLimits.strict` pre-allocation length, byte, variable, constraint, and
     nonzero bombs plus malformed wire rejection *)
structure MathOptProtoTest =
struct
  infix 1 |>
  fun x |> f = f x

  val check = Expect.that
  val inf = Real.posInf
  val ninf = Real.negInf

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : OptError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ OptError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected OptError." ^ OptError.codeToString expected)
    end

  fun vec (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun vecApprox (tol : real, a : RealVector.vector, b : RealVector.vector) : bool =
    if RealVector.length a <> RealVector.length b then false
    else
      let
        val n = RealVector.length a
        fun go i =
          if i >= n then true
          else if approx (tol, RealVector.sub (a, i), RealVector.sub (b, i)) then go (i + 1)
          else false
      in go 0 end

  fun bytesOf (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  fun realBytesLE (x : real) : int list =
    let val v = PackRealLittle.toBytes x
    in List.tabulate (Word8Vector.length v, fn i => Word8.toInt (Word8Vector.sub (v, i))) end

  fun strBytes (s : string) : int list =
    List.tabulate (String.size s, fn i => Char.ord (String.sub (s, i)))

  fun varintBytes (n : int) : int list =
    let
      fun go (k, acc) =
        if k < 128 then List.rev (k :: acc)
        else go (k div 128, ((k mod 128) + 128) :: acc)
    in go (n, []) end

  fun ldField (fnum : int, payload : int list) : int list =
    varintBytes (fnum * 8 + 2) @ varintBytes (List.length payload) @ payload

  fun varintField (fnum : int, v : int) : int list =
    varintBytes (fnum * 8) @ varintBytes v

  fun f64Field (fnum : int, x : real) : int list =
    varintBytes (fnum * 8 + 1) @ realBytesLE x

  fun spMat (rows : int, cols : int, entries : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = rows, cols = cols, entries = entries}

  (* ================================================================
     1. MathOpt ModelProto Round-Trips (LP, MILP, QP, QCQP, SOCP,
        Indicator, SOS1, SOS2, Prioritized Auxiliary Objectives)
     ================================================================ *)

  fun mkProdLp () : OptModel.t =
    (* max 3 x0 + 2 x1 + 5 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0 => 185.0 *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("prod-lp", m))
    |> (fn m => OptModel.setSense (OptModel.Maximize, m))
    |> OptModel.addVars {count = 2, names = SOME ["x0", "x1"], lower = 0.0, upper = inf, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [3.0, 2.0], offset = 5.0}
    |> OptModel.addLinCon {name = "r0", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 100.0}
    |> OptModel.addLinCon {name = "r1", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 80.0}
    |> OptModel.addLinCon {name = "r2", coeffs = [(0, 1.0)], lower = ninf, upper = 40.0}

  fun mkSampleMilp () : OptModel.t =
    OptModel.empty ()
    |> (fn m => OptModel.withName ("sample-milp", m))
    |> (fn m => OptModel.setSense (OptModel.Maximize, m))
    |> OptModel.addVars {count = 1, names = SOME ["x1"], lower = 0.0, upper = 10.0, kind = OptModel.Integer}
    |> OptModel.addVars {count = 1, names = SOME ["x2"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
    |> OptModel.addVars {count = 1, names = SOME ["x3"], lower = ninf, upper = 5.0, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [5.0, 4.0, ~1.5], offset = 2.5}
    |> OptModel.addLinCon {name = "cap1", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 20.0}
    |> OptModel.addLinCon {name = "cap2", coeffs = [(0, 1.0), (1, 2.0), (2, ~1.0)], lower = ninf, upper = 18.0}
    |> OptModel.addLinCon {name = "bal", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)], lower = 4.0, upper = inf}

  fun mkSampleQp () : OptModel.t =
    (* Exact optimum: -6.25 at (0.75, 1.25) *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("sample-qp", m))
    |> (fn m => OptModel.setSense (OptModel.Minimize, m))
    |> OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = inf, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [~2.0, ~6.0], offset = 0.0}
    |> OptModel.setQuadObj (spMat (2, 2, [(0, 0, 2.0), (0, 1, ~1.0), (1, 0, ~1.0), (1, 1, 4.0)]))
    |> OptModel.addLinCon {name = "c1", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 2.0}
    |> OptModel.addLinCon {name = "c2", coeffs = [(0, ~1.0), (1, 2.0)], lower = ninf, upper = 2.0}
    |> OptModel.addLinCon {name = "c3", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 3.0}

  fun mkSampleQcqp () : OptModel.t =
    (* Minimize -x - y s.t. x^2 + y^2 <= 2, x, y >= 0 => x = y = 1, obj = -2.0 *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("sample-qcqp", m))
    |> (fn m => OptModel.setSense (OptModel.Minimize, m))
    |> OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [~1.0, ~1.0], offset = 0.0}
    |> OptModel.addQuadCon {
         name = "disk",
         q = spMat (2, 2, [(0, 0, 2.0), (1, 1, 2.0)]),
         lin = [],
         lower = ninf,
         upper = 2.0
       }

  fun mkSampleSocp () : OptModel.t =
    (* Minimize t s.t. ||(x - 1, y - 2)||_2 <= t, x + y >= 5 => closest point (2, 3), dist = sqrt(2) *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("sample-socp", m))
    |> (fn m => OptModel.setSense (OptModel.Minimize, m))
    |> OptModel.addVars {count = 3, names = SOME ["x", "y", "t"], lower = ninf, upper = inf, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [0.0, 0.0, 1.0], offset = 0.0}
    |> OptModel.addLinCon {name = "halfspace", coeffs = [(0, 1.0), (1, 1.0)], lower = 5.0, upper = inf}
    |> OptModel.addSocCon {
         name = "lorentz",
         kind = OptModel.StandardSoc,
         a = spMat (3, 3, [(0, 2, 1.0), (1, 0, 1.0), (2, 1, 1.0)]),
         b = vec [0.0, ~1.0, ~2.0]
       }

  fun mkRotatedSocp () : OptModel.t =
    (* Minimize t s.t. 2 * t * 1 >= x^2, x >= 2 => t >= 2.0 *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("rot-socp", m))
    |> (fn m => OptModel.setSense (OptModel.Minimize, m))
    |> OptModel.addVars {count = 2, names = SOME ["x", "t"], lower = 0.0, upper = inf, kind = OptModel.Continuous}
    |> OptModel.setBounds {idx = 0, lower = 2.0, upper = inf}
    |> OptModel.setLinObj {coeffs = vec [0.0, 1.0], offset = 0.0}
    |> OptModel.addSocCon {
         name = "rot",
         kind = OptModel.RotatedSoc,
         a = spMat (3, 2, [(0, 1, 1.0), (2, 0, 1.0)]),
         b = vec [0.0, 1.0, 0.0]
       }

  fun mkIndicatorModel () : OptModel.t =
    (* Put binary indicator at index 0 to test proto3 optional int64 indicator_id = 0!
       Maximize 10*x - 25*z s.t. 0 <= x <= 10, z in {0, 1},
         z = 1 => x >= 6, z = 0 => x <= 0  => z = 1, x = 10, obj = 75.0 *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("ind-model", m))
    |> (fn m => OptModel.setSense (OptModel.Maximize, m))
    |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
    |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [~25.0, 10.0], offset = 0.0}
    |> OptModel.addIndicatorCon {
         name = "min_lot", indicatorVar = 0, activateOnZero = false,
         coeffs = [(1, 1.0)], lower = 6.0, upper = inf
       }
    |> OptModel.addIndicatorCon {
         name = "off_zero", indicatorVar = 0, activateOnZero = true,
         coeffs = [(1, 1.0)], lower = ninf, upper = 0.0
       }

  fun mkSosModel () : OptModel.t =
    (* SOS1 over x0..x3 with weights [10,20,30,40] + SOS2 over l0..l2 with default weights *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("sos-model", m))
    |> (fn m => OptModel.setSense (OptModel.Maximize, m))
    |> OptModel.addVars {count = 1, names = SOME ["x0"], lower = 0.0, upper = 4.0, kind = OptModel.Continuous}
    |> OptModel.addVars {count = 1, names = SOME ["x1"], lower = 0.0, upper = 3.0, kind = OptModel.Continuous}
    |> OptModel.addVars {count = 1, names = SOME ["x2"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous}
    |> OptModel.addVars {count = 1, names = SOME ["x3"], lower = 0.0, upper = 2.0, kind = OptModel.Continuous}
    |> OptModel.addVars {count = 3, names = SOME ["l0", "l1", "l2"], lower = 0.0, upper = 1.0, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [3.0, 5.0, 4.0, 6.0, 0.0, 10.0, 4.0], offset = 0.0}
    |> OptModel.addLinCon {name = "cap", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0), (3, 1.0)], lower = ninf, upper = 6.0}
    |> OptModel.addLinCon {name = "conv", coeffs = [(4, 1.0), (5, 1.0), (6, 1.0)], lower = 1.0, upper = 1.0}
    |> OptModel.addSos1Con {name = "mode", vars = Vector.fromList [0, 1, 2, 3], weights = Vector.fromList [10.0, 20.0, 30.0, 40.0]}
    |> OptModel.addSos2Con {name = "pwl", vars = Vector.fromList [4, 5, 6], weights = Vector.fromList []}

  fun mkMultiObjModel () : OptModel.t =
    (* Primary (priority 0): Maximize x + y s.t. x + y <= 10, 0 <= x, y <= 10
       Aux 1 (priority 1): Maximize y + 1.0  => breaks tie to x = 0, y = 10
       Aux 2 (priority 2): Minimize x + 0.5 *)
    OptModel.empty ()
    |> (fn m => OptModel.withName ("multi-obj", m))
    |> (fn m => OptModel.setSense (OptModel.Maximize, m))
    |> OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
    |> OptModel.setLinObj {coeffs = vec [1.0, 1.0], offset = 0.0}
    |> OptModel.addLinCon {name = "sum", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 10.0}
    |> OptModel.addAuxObjective {
         name = "prefer_y", priority = 1, sense = OptModel.Maximize,
         coeffs = [(1, 1.0)], offset = 1.0, absTol = 0.0, relTol = 0.0
       }
    |> OptModel.addAuxObjective {
         name = "min_x", priority = 2, sense = OptModel.Minimize,
         coeffs = [(0, 1.0)], offset = 0.5, absTol = 0.0, relTol = 0.0
       }

  fun testModelProtoRoundTrips () : unit =
    let
      (* LP *)
      val mLp = mkProdLp ()
      val dLp = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mLp)
      val vLp = OptModel.inspect dLp
      val sLp = OptModel.solve dLp
      val () = check ("ModelProto LP preserves name, sense, offset & solves to 185.0",
        #name vLp = "prod-lp" andalso #sense vLp = OptLp.Maximize andalso
        approx (1.0e~12, #objOffset vLp, 5.0) andalso
        #status sLp = OptLp.Optimal andalso approx (1.0e~6, #objVal sLp, 185.0))

      (* MILP *)
      val mMilp = mkSampleMilp ()
      val sMilpRef = OptModel.solve mMilp
      val dMilp = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mMilp)
      val vMilp = OptModel.inspect dMilp
      val sMilp = OptModel.solve dMilp
      val () = check ("ModelProto MILP preserves kinds, -inf bound & optimal obj",
        OptModel.classify dMilp = OptModel.ClassMilp andalso
        Vector.sub (#varKinds vMilp, 0) = OptModel.Integer andalso
        Vector.sub (#varKinds vMilp, 1) = OptModel.Binary andalso
        Vector.sub (#varKinds vMilp, 2) = OptModel.Continuous andalso
        not (Real.isFinite (RealVector.sub (#varLower vMilp, 2))) andalso
        approx (1.0e~6, #objVal sMilp, #objVal sMilpRef))

      (* QP *)
      val mQp = mkSampleQp ()
      val dQp = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mQp)
      val sQp = OptModel.solve dQp
      val () = check ("ModelProto QP preserves Hessian (0.5 factor) & solves to -6.25",
        OptModel.classify dQp = OptModel.ClassQp andalso
        #status sQp = OptLp.Optimal andalso approx (1.0e~5, #objVal sQp, ~6.25))

      (* QCQP *)
      val mQcqp = mkSampleQcqp ()
      val dQcqp = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mQcqp)
      val vQcqp = OptModel.inspect dQcqp
      val sQcqp = OptModel.solve dQcqp
      val () = check ("ModelProto QCQP preserves quadCon (-inf lower, 2.0 upper) & solves to -2.0",
        Vector.length (#quadCons vQcqp) = 1 andalso
        not (Real.isFinite (#lower (Vector.sub (#quadCons vQcqp, 0)))) andalso
        approx (1.0e~12, #upper (Vector.sub (#quadCons vQcqp, 0)), 2.0) andalso
        #status sQcqp = OptLp.Optimal andalso approx (1.0e~4, #objVal sQcqp, ~2.0))

      (* Standard SOCP *)
      val mSocp = mkSampleSocp ()
      val dSocp = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mSocp)
      val sSocp = OptModel.solve dSocp
      val () = check ("ModelProto StandardSoc preserves cone & solves to sqrt(2)",
        OptModel.classify dSocp = OptModel.ClassSocp andalso
        Vector.length (#socCons (OptModel.inspect dSocp)) = 1 andalso
        #status sSocp = OptLp.Optimal andalso approx (1.0e~4, #objVal sSocp, Math.sqrt 2.0))

      (* Rotated SOCP -> equivalent StandardSoc *)
      val mRot = mkRotatedSocp ()
      val dRot = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mRot)
      val sRot = OptModel.solve dRot
      val () = check ("ModelProto RotatedSoc Lorentz conversion solves to 2.0",
        OptModel.classify dRot = OptModel.ClassSocp andalso
        #status sRot = OptLp.Optimal andalso approx (1.0e~4, #objVal sRot, 2.0))

      (* Indicator constraints (including indicator_id = 0!) *)
      val mInd = mkIndicatorModel ()
      val dInd = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mInd)
      val inds = OptModel.indicatorCons dInd
      val sInd = OptModel.solve dInd
      val () = check ("ModelProto indicator_id=0 & activateOnZero round-trip & solve to 75.0",
        Vector.length inds = 2 andalso
        #indicatorVar (Vector.sub (inds, 0)) = 0 andalso
        #activateOnZero (Vector.sub (inds, 0)) = false andalso
        #indicatorVar (Vector.sub (inds, 1)) = 0 andalso
        #activateOnZero (Vector.sub (inds, 1)) = true andalso
        #status sInd = OptLp.Optimal andalso approx (1.0e~5, #objVal sInd, 75.0))

      (* SOS1 & SOS2 *)
      val mSos = mkSosModel ()
      val dSos = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mSos)
      val s1s = OptModel.sos1Cons dSos
      val s2s = OptModel.sos2Cons dSos
      val sSosRef = OptModel.solve mSos
      val sSos = OptModel.solve dSos
      val () = check ("ModelProto SOS1 (weighted) & SOS2 (default weights) round-trip & solve identically",
        Vector.length s1s = 1 andalso Vector.length s2s = 1 andalso
        Vector.length (#weights (Vector.sub (s1s, 0))) = 4 andalso
        Vector.length (#weights (Vector.sub (s2s, 0))) = 0 andalso
        #status sSos = OptLp.Optimal andalso approx (1.0e~5, #objVal sSos, #objVal sSosRef))

      (* Prioritized auxiliary objectives *)
      val mAux = mkMultiObjModel ()
      val dAux = OptProto.decodeMathOptModel OptLimits.default (OptProto.encodeMathOptModel mAux)
      val aos = OptModel.auxObjectives dAux
      val sAux = OptModel.solve dAux
      val () = check ("ModelProto auxiliary_objectives preserve priorities, senses, offsets & tie-breaking",
        Vector.length aos = 2 andalso
        #name (Vector.sub (aos, 0)) = "prefer_y" andalso
        #priority (Vector.sub (aos, 0)) = 1 andalso
        #sense (Vector.sub (aos, 0)) = OptLp.Maximize andalso
        approx (1.0e~12, #offset (Vector.sub (aos, 0)), 1.0) andalso
        #name (Vector.sub (aos, 1)) = "min_x" andalso
        #priority (Vector.sub (aos, 1)) = 2 andalso
        #sense (Vector.sub (aos, 1)) = OptLp.Minimize andalso
        approx (1.0e~12, #offset (Vector.sub (aos, 1)), 0.5) andalso
        #status sAux = OptLp.Optimal andalso
        approx (1.0e~5, RealVector.sub (#x sAux, 0), 0.0) andalso
        approx (1.0e~5, RealVector.sub (#x sAux, 1), 10.0))

      (* Empty ModelProto *)
      val mEmpty = OptProto.decodeMathOptModel OptLimits.default (bytesOf [])
      val sumEmpty = OptModel.summary mEmpty
      val () = check ("Empty MathOpt ModelProto decodes cleanly to 0-var Minimize model",
        #numVars sumEmpty = 0 andalso #numLinCons sumEmpty = 0 andalso #sense sumEmpty = OptLp.Minimize)

      (* SDP model unsupported by MathOpt ModelProto *)
      val f0 = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 0.0, 1.0])
      val mSdp =
        OptModel.empty ()
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 1.0, kind = OptModel.Continuous}
        |> OptModel.addSdpCon {name = "lmi", dim = 2, f0 = f0, fi = [], bij = []}
      val () = expectsCode ("encodeMathOptModel rejects SDP model", OptError.UnsupportedProblemClass,
        fn () => OptProto.encodeMathOptModel mSdp)
    in
      ()
    end

  (* ================================================================
     2. ModelUpdateProto Round-Trips + OptModel.applyEdits
     ================================================================ *)

  fun testModelUpdateProto () : unit =
    let
      (* Base model: 3 vars x0, x1, x2; 3 lin cons c0, c1, c2 *)
      val m0 =
        OptModel.empty ()
        |> (fn m => OptModel.withName ("inc-base", m))
        |> (fn m => OptModel.setSense (OptModel.Maximize, m))
        |> OptModel.addVars {count = 3, names = SOME ["x0", "x1", "x2"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.setLinObj {coeffs = vec [2.0, 3.0, 100.0], offset = 1.0}
        |> OptModel.addLinCon {name = "c0", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 10.0}
        |> OptModel.addLinCon {name = "c1", coeffs = [(0, 2.0), (1, 1.0)], lower = ninf, upper = 14.0}
        |> OptModel.addLinCon {name = "c2", coeffs = [(0, 1.0)], lower = ninf, upper = 1.0}

      val edits : OptModel.model_edit list = [
        OptModel.DeleteVar 2,
        OptModel.DeleteLinCon 2,
        OptModel.UpdateVarBounds {idx = 0, lower = 1.0, upper = 8.0},
        OptModel.UpdateVarKind {idx = 1, kind = OptModel.Binary},
        OptModel.UpdateLinConBounds {conIdx = 0, lower = 0.0, upper = 7.0},
        OptModel.UpdateLinConCoeff {conIdx = 1, varIdx = 1, coeff = 0.0},
        OptModel.UpdateLinConCoeff {conIdx = 1, varIdx = 0, coeff = 1.0},
        OptModel.AddVarsEdit {count = 1, names = SOME ["x3"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous},
        OptModel.AddLinConEdit {name = "c3", coeffs = [(0, 1.0), (3, 1.0)], lower = ninf, upper = 9.0},
        OptModel.UpdateLinObjCoeff {idx = 0, coeff = 4.0},
        OptModel.UpdateLinObjCoeff {idx = 1, coeff = 0.0},
        OptModel.UpdateLinObjCoeff {idx = 3, coeff = 6.0}
      ]
      val directM = OptModel.applyEdits edits m0
      val updBytes = OptProto.encodeMathOptUpdate (m0, edits)
      val decodedEdits = OptProto.decodeMathOptUpdate OptLimits.default m0 updBytes
      val protoM = OptModel.applyEdits decodedEdits m0

      val sDirect = OptModel.solve directM
      val sProto = OptModel.solve protoM
      val () = check ("ModelUpdateProto round-trip + applyEdits matches direct applyEdits solve",
        #status sDirect = OptLp.Optimal andalso #status sProto = OptLp.Optimal andalso
        approx (1.0e~6, #objVal sDirect, #objVal sProto) andalso
        vecApprox (1.0e~6, #x sDirect, #x sProto))

      (* Single-sided lower bound update (external OR-Tools wire bytes touching ONLY lower_bounds of var 0) *)
      val spLoBytes = ldField (1, [0]) @ ldField (2, realBytesLE 2.5)
      val vuBytes = ldField (1, spLoBytes)
      val singleSideBytes = bytesOf (ldField (3, vuBytes))
      val ssEdits = OptProto.decodeMathOptUpdate OptLimits.default m0 singleSideBytes
      val mSs = OptModel.applyEdits ssEdits m0
      val vSs = OptModel.inspect mSs
      val () = check ("Single-sided ModelUpdateProto preserves existing upper bound 10.0",
        approx (1.0e~12, RealVector.sub (#varLower vSs, 0), 2.5) andalso
        approx (1.0e~12, RealVector.sub (#varUpper vSs, 0), 10.0))

      (* Full raw ModelUpdateProto round-trip covering ALL fields (indicator, SOS1/2, quad, SOC, aux obj) *)
      val fullUpd : OptProto.mathopt_update = {
        deletedVars = [2],
        deletedLinCons = [2],
        varLowerUpdates = [(0, 1.5)],
        varUpperUpdates = [(0, 9.5)],
        varIntUpdates = [(1, true)],
        linConLowerUpdates = [(0, 0.5)],
        linConUpperUpdates = [(0, 8.5)],
        newVars = [{id = 3, name = "z_new", lower = 0.0, upper = 1.0, kind = OptModel.Binary}],
        newLinCons = [{id = 3, name = "lc_new", lower = ninf, upper = 6.0}],
        objSenseUpdate = SOME OptModel.Minimize,
        objOffsetUpdate = SOME 0.0,
        objLinUpdates = [(0, 2.0), (3, ~5.0)],
        objQuadUpdates = [(0, 0, 1.5), (0, 3, ~0.5)],
        objPriorityUpdate = SOME 0,
        matrixUpdates = [(0, 0, 1.25), (3, 0, 1.0), (3, 3, 2.0)],
        deletedQuadCons = [0],
        newQuadCons = [(1, {name = "qc1", lower = ninf, upper = 4.0, lin = [(0, 1.0)], quad = [(0, 0, 1.0)]})],
        deletedSocCons = [0],
        newSocCons = [(1, {name = "soc1", upperBound = ([(0, 1.0)], 2.0), args = [([(1, 1.0)], 0.0)]})],
        deletedSos1Cons = [0],
        newSos1Cons = [(1, {name = "s1", vars = Vector.fromList [0, 1], weights = Vector.fromList [1.0, 2.0]})],
        deletedSos2Cons = [0],
        newSos2Cons = [(1, {name = "s2", vars = Vector.fromList [0, 1], weights = Vector.fromList []})],
        deletedIndicatorCons = [0],
        newIndicatorCons = [(1, {name = "ic1", indicatorVar = 3, activateOnZero = true,
                                 coeffs = [(0, 1.0)], lower = 2.0, upper = inf})],
        deletedAuxObjs = [0],
        newAuxObjs = [(1, {name = "ao1", priority = 2, sense = OptModel.Maximize,
                           coeffs = [(0, 1.0)], offset = 3.0, absTol = 0.0, relTol = 0.0})],
        auxObjUpdates = [(2, {senseUpdate = SOME OptModel.Minimize, offsetUpdate = SOME 1.5,
                              linUpdates = [(0, 0.0), (1, 2.5)], priorityUpdate = SOME 4})]
      }
      val rawBytes = OptProto.encodeMathOptUpdateRaw fullUpd
      val decFull = OptProto.decodeMathOptUpdateRaw OptLimits.default rawBytes
      val () = check ("Full ModelUpdateProto round-trips optional 0.0/0, quad, SOC, SOS1/2, indicator & aux-obj",
        #deletedVars decFull = [2] andalso
        #deletedLinCons decFull = [2] andalso
        #objSenseUpdate decFull = SOME OptModel.Minimize andalso
        (case #objOffsetUpdate decFull of SOME x => approx (1.0e~12, x, 0.0) | NONE => false) andalso
        #objPriorityUpdate decFull = SOME 0 andalso
        List.length (#objQuadUpdates decFull) = 2 andalso
        #deletedQuadCons decFull = [0] andalso List.length (#newQuadCons decFull) = 1 andalso
        #deletedSocCons decFull = [0] andalso List.length (#newSocCons decFull) = 1 andalso
        #deletedSos1Cons decFull = [0] andalso List.length (#newSos1Cons decFull) = 1 andalso
        #deletedSos2Cons decFull = [0] andalso List.length (#newSos2Cons decFull) = 1 andalso
        #deletedIndicatorCons decFull = [0] andalso List.length (#newIndicatorCons decFull) = 1 andalso
        #deletedAuxObjs decFull = [0] andalso List.length (#newAuxObjs decFull) = 1 andalso
        List.length (#auxObjUpdates decFull) = 1)

      (* applyMathOptUpdate with additive indicator + aux objective + sense/offset updates *)
      val addUpd : OptProto.mathopt_update = {
        deletedVars = [], deletedLinCons = [],
        varLowerUpdates = [], varUpperUpdates = [], varIntUpdates = [],
        linConLowerUpdates = [], linConUpperUpdates = [],
        newVars = [{id = 3, name = "z", lower = 0.0, upper = 1.0, kind = OptModel.Binary}],
        newLinCons = [],
        objSenseUpdate = SOME OptModel.Maximize,
        objOffsetUpdate = SOME 10.0,
        objLinUpdates = [(3, ~15.0)],
        objQuadUpdates = [], objPriorityUpdate = NONE, matrixUpdates = [],
        deletedQuadCons = [], newQuadCons = [],
        deletedSocCons = [], newSocCons = [],
        deletedSos1Cons = [], newSos1Cons = [],
        deletedSos2Cons = [], newSos2Cons = [],
        deletedIndicatorCons = [],
        newIndicatorCons = [(0, {name = "gate", indicatorVar = 3, activateOnZero = true,
                                 coeffs = [(0, 1.0)], lower = ninf, upper = 0.0})],
        deletedAuxObjs = [],
        newAuxObjs = [(0, {name = "tie", priority = 1, sense = OptModel.Minimize,
                           coeffs = [(1, 1.0)], offset = 0.0, absTol = 0.0, relTol = 0.0})],
        auxObjUpdates = []
      }
      val decAdd = OptProto.decodeMathOptUpdateRaw OptLimits.default (OptProto.encodeMathOptUpdateRaw addUpd)
      val mApplied = OptProto.applyMathOptUpdate decAdd m0
      val () = check ("applyMathOptUpdate adds indicator, aux objective & offset cleanly",
        Vector.length (OptModel.indicatorCons mApplied) = 1 andalso
        Vector.length (OptModel.auxObjectives mApplied) = 1 andalso
        approx (1.0e~12, #objOffset (OptModel.inspect mApplied), 10.0))
    in
      ()
    end

  (* ================================================================
     3. SolveResultProto Round-Trips & OptModel.solution Interop
     ================================================================ *)

  fun testSolveResultProto () : unit =
    let
      (* Optimal result with primal + aux obj values + dual + basis + stats *)
      val resOpt : OptProto.mathopt_result = {
        status = OptLp.Optimal,
        limit = OptProto.LimitUnspecified,
        detail = "solved by glop",
        primalStatus = OptProto.FeasFeasible,
        dualStatus = OptProto.FeasFeasible,
        primalOrDualInfeasible = false,
        primalBound = 185.0,
        dualBound = 185.0,
        solutions = [{
          primal = SOME {
            variableValues = [(0, 20.0), (1, 60.0)],
            objectiveValue = 185.0,
            auxObjectiveValues = [(0, 60.0), (1, ~20.0)],
            feasibilityStatus = OptProto.FeasFeasible
          },
          dual = SOME {
            dualValues = [(0, 1.0), (1, 1.0), (2, 0.0)],
            reducedCosts = [(0, 0.0), (1, 0.0)],
            quadDualValues = [(0, ~0.25)],
            objectiveValue = SOME 0.0,
            feasibilityStatus = OptProto.FeasFeasible
          },
          basis = SOME {
            constraintStatus = [(0, OptLp.AtUpper), (1, OptLp.Fixed), (2, OptLp.Basic)],
            variableStatus = [(0, OptLp.Basic), (1, OptLp.AtLower), (2, OptLp.FreeSuperbasic)],
            basicDualFeasibility = OptProto.FeasFeasible
          }
        }],
        primalRays = [],
        dualRays = [],
        solveTimeSec = 1.25,
        simplexIterations = 42,
        barrierIterations = 7,
        firstOrderIterations = 120,
        nodeCount = 9
      }
      val decOpt = OptProto.decodeMathOptResult OptLimits.default (OptProto.encodeMathOptResult resOpt)
      val () = check ("SolveResultProto Optimal round-trips termination, stats, Duration & bounds",
        #status decOpt = OptLp.Optimal andalso
        #limit decOpt = OptProto.LimitUnspecified andalso
        #detail decOpt = "solved by glop" andalso
        #primalStatus decOpt = OptProto.FeasFeasible andalso
        #dualStatus decOpt = OptProto.FeasFeasible andalso
        approx (1.0e~12, #primalBound decOpt, 185.0) andalso
        approx (1.0e~12, #dualBound decOpt, 185.0) andalso
        approx (1.0e~7, #solveTimeSec decOpt, 1.25) andalso
        #simplexIterations decOpt = 42 andalso
        #barrierIterations decOpt = 7 andalso
        #firstOrderIterations decOpt = 120 andalso
        #nodeCount decOpt = 9)
      val () =
        case #solutions decOpt of
          [{primal = SOME p, dual = SOME d, basis = SOME b}] =>
            check ("SolveResultProto Optimal round-trips primal, aux vals, dual (SOME 0.0) & all 5 basis statuses",
              approx (1.0e~12, #objectiveValue p, 185.0) andalso
              List.length (#variableValues p) = 2 andalso
              List.length (#auxObjectiveValues p) = 2 andalso
              (case #objectiveValue d of SOME v => approx (1.0e~12, v, 0.0) | NONE => false) andalso
              List.length (#dualValues d) = 3 andalso
              List.length (#quadDualValues d) = 1 andalso
              #constraintStatus b = [(0, OptLp.AtUpper), (1, OptLp.Fixed), (2, OptLp.Basic)] andalso
              #variableStatus b = [(0, OptLp.Basic), (1, OptLp.AtLower), (2, OptLp.FreeSuperbasic)] andalso
              #basicDualFeasibility b = OptProto.FeasFeasible)
        | _ => Expect.fail "SolveResultProto Optimal expected 1 complete SolutionProto"

      (* Infeasible with DualRayProto *)
      val resInf : OptProto.mathopt_result = {
        status = OptLp.Infeasible,
        limit = OptProto.LimitUnspecified,
        detail = "farkas certificate",
        primalStatus = OptProto.FeasInfeasible,
        dualStatus = OptProto.FeasUndetermined,
        primalOrDualInfeasible = false,
        primalBound = inf,
        dualBound = inf,
        solutions = [],
        primalRays = [],
        dualRays = [{dualValues = [(0, 1.0), (1, ~1.0)], reducedCosts = [(0, 0.0)]}],
        solveTimeSec = 0.005,
        simplexIterations = 3,
        barrierIterations = 0,
        firstOrderIterations = 0,
        nodeCount = 0
      }
      val decInf = OptProto.decodeMathOptResult OptLimits.default (OptProto.encodeMathOptResult resInf)
      val () = check ("SolveResultProto Infeasible round-trips DualRay & +inf bounds",
        #status decInf = OptLp.Infeasible andalso
        #primalStatus decInf = OptProto.FeasInfeasible andalso
        not (Real.isFinite (#primalBound decInf)) andalso #primalBound decInf > 0.0 andalso
        (case #dualRays decInf of
           [{dualValues = [(0, d0), (1, d1)], reducedCosts = [(0, r0)]}] =>
             approx (1.0e~12, d0, 1.0) andalso approx (1.0e~12, d1, ~1.0) andalso approx (1.0e~12, r0, 0.0)
         | _ => false))

      (* Unbounded with PrimalRayProto *)
      val resUnb : OptProto.mathopt_result = {
        status = OptLp.Unbounded,
        limit = OptProto.LimitUnspecified,
        detail = "",
        primalStatus = OptProto.FeasFeasible,
        dualStatus = OptProto.FeasInfeasible,
        primalOrDualInfeasible = false,
        primalBound = ninf,
        dualBound = ninf,
        solutions = [],
        primalRays = [[(0, 1.0), (1, 2.5)]],
        dualRays = [],
        solveTimeSec = 0.0,
        simplexIterations = 1,
        barrierIterations = 0,
        firstOrderIterations = 0,
        nodeCount = 0
      }
      val decUnb = OptProto.decodeMathOptResult OptLimits.default (OptProto.encodeMathOptResult resUnb)
      val () = check ("SolveResultProto Unbounded round-trips PrimalRay & -inf bounds",
        #status decUnb = OptLp.Unbounded andalso
        #dualStatus decUnb = OptProto.FeasInfeasible andalso
        not (Real.isFinite (#primalBound decUnb)) andalso #primalBound decUnb < 0.0 andalso
        (case #primalRays decUnb of
           [[(0, r0), (1, r1)]] => approx (1.0e~12, r0, 1.0) andalso approx (1.0e~12, r1, 2.5)
         | _ => false))

      (* All 9 OptModel.status values round-trip cleanly *)
      fun mkStatusRes (st, lim) : OptProto.mathopt_result = {
        status = st, limit = lim, detail = "",
        primalStatus = OptProto.FeasUndetermined, dualStatus = OptProto.FeasUndetermined,
        primalOrDualInfeasible = (st = OptLp.InfeasibleOrUnbounded),
        primalBound = 0.0, dualBound = 0.0,
        solutions = [], primalRays = [], dualRays = [],
        solveTimeSec = 0.0, simplexIterations = 0, barrierIterations = 0,
        firstOrderIterations = 0, nodeCount = 0
      }
      val statusCases = [
        (OptLp.Optimal, OptProto.LimitUnspecified),
        (OptLp.Infeasible, OptProto.LimitUnspecified),
        (OptLp.Unbounded, OptProto.LimitUnspecified),
        (OptLp.InfeasibleOrUnbounded, OptProto.LimitUnspecified),
        (OptLp.Suboptimal, OptProto.LimitUnspecified),
        (OptLp.Suboptimal, OptProto.LimitTime),
        (OptLp.MaxIter, OptProto.LimitIteration),
        (OptLp.MaxNodes, OptProto.LimitNode),
        (OptLp.MaxEvals, OptProto.LimitOther),
        (OptLp.Stalled, OptProto.LimitUnspecified)
      ]
      val () = check ("SolveResultProto round-trips all 9 OptModel.status values & limits",
        List.all (fn (st, lim) =>
          let val d = OptProto.decodeMathOptResult OptLimits.default (OptProto.encodeMathOptResult (mkStatusRes (st, lim)))
          in #status d = st andalso #limit d = lim end) statusCases)

      (* Live OptModel.solution <-> mathopt_result wire round-trip *)
      val mLp = mkProdLp ()
      val sOrig = OptModel.solve mLp
      val rWire = OptProto.decodeMathOptResult OptLimits.default
                    (OptProto.encodeMathOptResult (OptProto.mathOptResultFromSolution sOrig))
      val sBack = OptProto.mathOptResultToSolution {
        numVars = 2, numLinCons = 3, problemClass = OptModel.ClassLp
      } rWire
      val () = check ("OptModel.solution -> SolveResultProto -> OptModel.solution preserves x, yLin, zVars, objVal",
        #status sBack = #status sOrig andalso
        approx (1.0e~12, #objVal sBack, #objVal sOrig) andalso
        vecApprox (1.0e~12, #x sBack, #x sOrig) andalso
        vecApprox (1.0e~12, #yLin sBack, #yLin sOrig) andalso
        vecApprox (1.0e~12, #zVars sBack, #zVars sOrig))
    in
      ()
    end

  (* ================================================================
     4. ComputeInfeasibleSubsystemResultProto + OptIis.compute
     ================================================================ *)

  fun testIisProto () : unit =
    let
      (* Infeasible LP: x >= 5, y >= 5, x + y <= 6, plus redundant x + y <= 100 *)
      val mInfLp =
        OptModel.empty ()
        |> (fn m => OptModel.withName ("infeas-lp", m))
        |> OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 5.0, upper = 20.0, kind = OptModel.Continuous}
        |> OptModel.addLinCon {name = "tight", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 6.0}
        |> OptModel.addLinCon {name = "slack", coeffs = [(0, 1.0), (1, 1.0)], lower = ninf, upper = 100.0}
      val iisLp = OptIis.compute OptIis.defaultOptions mInfLp
      val iisLpDec = OptProto.decodeMathOptIis OptLimits.default (OptProto.encodeMathOptIis iisLp)
      val () = check ("ComputeInfeasibleSubsystemResultProto LP IIS round-trips & passes OptIis.verifyIis",
        #isInfeasible iisLpDec = true andalso
        #isMinimal iisLpDec = #isMinimal iisLp andalso
        #varBounds iisLpDec = #varBounds iisLp andalso
        #linCons iisLpDec = #linCons iisLp andalso
        #indicatorCons iisLpDec = #indicatorCons iisLp andalso
        OptIis.verifyIis (mInfLp, iisLpDec))

      (* Infeasible MILP with indicator constraints *)
      val mInfInd =
        OptModel.empty ()
        |> (fn m => OptModel.withName ("infeas-ind", m))
        |> OptModel.addVars {count = 1, names = SOME ["x"], lower = 0.0, upper = 10.0, kind = OptModel.Continuous}
        |> OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptModel.Binary}
        |> OptModel.addLinCon {name = "force_z", coeffs = [(1, 1.0)], lower = 1.0, upper = 1.0}
        |> OptModel.addIndicatorCon {
             name = "lo_ind", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = 8.0, upper = inf
           }
        |> OptModel.addIndicatorCon {
             name = "hi_ind", indicatorVar = 1, activateOnZero = false,
             coeffs = [(0, 1.0)], lower = ninf, upper = 3.0
           }
      val iisInd = OptIis.compute OptIis.defaultOptions mInfInd
      val iisIndDec = OptProto.decodeMathOptIis OptLimits.default (OptProto.encodeMathOptIis iisInd)
      val () = check ("ComputeInfeasibleSubsystemResultProto indicator MILP IIS round-trips & verifies",
        #isInfeasible iisIndDec = true andalso
        #indicatorCons iisIndDec = #indicatorCons iisInd andalso
        #linCons iisIndDec = #linCons iisInd andalso
        OptIis.verifyIis (mInfInd, iisIndDec))

      (* Feasible model IIS round-trip *)
      val iisFeas = OptIis.compute OptIis.defaultOptions (mkProdLp ())
      val iisFeasDec = OptProto.decodeMathOptIis OptLimits.default (OptProto.encodeMathOptIis iisFeas)
      val () = check ("ComputeInfeasibleSubsystemResultProto feasible model round-trips cleanly",
        not (#isInfeasible iisFeasDec) andalso
        List.null (#varBounds iisFeasDec) andalso
        List.null (#linCons iisFeasDec))

      (* Full ModelSubsetProto covering every subset field *)
      val fullIis : OptProto.mathopt_iis = {
        feasibility = OptProto.FeasInfeasible,
        subset = {
          varBounds = [(0, OptIis.LowerBound), (2, OptIis.UpperBound), (5, OptIis.BothBounds)],
          varIntegrality = [1, 3],
          linCons = [(0, OptIis.UpperBound), (4, OptIis.LowerBound)],
          quadCons = [(0, OptIis.BothBounds)],
          socCons = [1, 2],
          sos1Cons = [0],
          sos2Cons = [3],
          indicatorCons = [0, 4]
        },
        isMinimal = true
      }
      val decFullIis = OptProto.decodeMathOptIisFull OptLimits.default (OptProto.encodeMathOptIisFull fullIis)
      val sub = #subset decFullIis
      val () = check ("Full ModelSubsetProto round-trips all 8 constraint & variable subset fields",
        #feasibility decFullIis = OptProto.FeasInfeasible andalso
        #isMinimal decFullIis = true andalso
        #varBounds sub = [(0, OptIis.LowerBound), (2, OptIis.UpperBound), (5, OptIis.BothBounds)] andalso
        #varIntegrality sub = [1, 3] andalso
        #linCons sub = [(0, OptIis.UpperBound), (4, OptIis.LowerBound)] andalso
        #quadCons sub = [(0, OptIis.BothBounds)] andalso
        #socCons sub = [1, 2] andalso
        #sos1Cons sub = [0] andalso
        #sos2Cons sub = [3] andalso
        #indicatorCons sub = [0, 4])
    in
      ()
    end

  (* ================================================================
     5. Hand-Crafted OR-Tools v10.0 Proto3 Wire Payloads
     ================================================================ *)

  fun testHandCraftedWire () : unit =
    let
      (* 5a. Hand-crafted ModelProto:
         - Sparse variable IDs [10, 25], sparse linear constraint ID [100]
         - Out-of-order: linear_constraint_matrix (field 5) BEFORE variables (field 2)
         - Unpacked repeated scalars throughout + unknown field 99 skipped
         Problem: max 2*x_10 + 3*x_25 + 1.0 s.t. x_10 + x_25 <= 10, 0 <= x_10 <= 4, 0 <= x_25 <= 8
         Optimum: x_10 = 2, x_25 = 8 => 4 + 24 + 1 = 29.0! *)
      val matPayload =
        varintField (1, 100) @ varintField (1, 100) @
        varintField (2, 10) @ varintField (2, 25) @
        f64Field (3, 1.0) @ f64Field (3, 1.0)
      val varsPayload =
        varintField (1, 10) @ varintField (1, 25) @
        f64Field (2, 0.0) @ f64Field (2, 0.0) @
        f64Field (3, 4.0) @ f64Field (3, 8.0) @
        varintField (4, 0) @ varintField (4, 0) @
        ldField (5, strBytes "u") @ ldField (5, strBytes "v")
      val objLinPayload =
        varintField (1, 10) @ varintField (1, 25) @
        f64Field (2, 2.0) @ f64Field (2, 3.0)
      val objPayload =
        varintField (1, 1) @
        f64Field (2, 1.0) @
        ldField (3, objLinPayload)
      val lcPayload =
        varintField (1, 100) @
        f64Field (2, ninf) @
        f64Field (3, 10.0) @
        ldField (4, strBytes "sum_uv")
      val rawModel = bytesOf (
        ldField (1, strBytes "hand-mathopt") @
        ldField (5, matPayload) @
        ldField (3, objPayload) @
        ldField (4, lcPayload) @
        ldField (2, varsPayload) @
        varintField (99, 77)
      )
      val mHand = OptProto.decodeMathOptModel OptLimits.default rawModel
      val vHand = OptModel.inspect mHand
      val sHand = OptModel.solve mHand
      val () = check ("Hand-crafted OR-Tools ModelProto (sparse IDs, out-of-order, unpacked) solves to 29.0",
        #name vHand = "hand-mathopt" andalso
        Vector.sub (#varNames vHand, 0) = "u" andalso
        Vector.sub (#varNames vHand, 1) = "v" andalso
        #status sHand = OptLp.Optimal andalso
        approx (1.0e~6, #objVal sHand, 29.0))

      (* 5b. Hand-crafted SolveResultProto checking exact field numbers:
         TerminationProto (field 2): reason=1 (Optimal), ObjectiveBoundsProto (field 5): primal_bound=field 2, dual_bound=field 3
         SolveStatsProto (field 6): solve_time (field 1: seconds=2, nanos=500000000), simplex=field 5, barrier=field 6, nodes=field 7, fo=field 8 *)
      val obPayload = f64Field (2, 29.0) @ f64Field (3, 29.0)
      val psPayload = varintField (1, 2) @ varintField (2, 2)
      val termPayload = varintField (1, 1) @ ldField (4, psPayload) @ ldField (5, obPayload)
      val durPayload = varintField (1, 2) @ varintField (2, 500000000)
      val statsPayload =
        ldField (1, durPayload) @
        varintField (5, 11) @ varintField (6, 4) @ varintField (7, 3) @ varintField (8, 55)
      val rawRes = bytesOf (ldField (2, termPayload) @ ldField (6, statsPayload))
      val dRes = OptProto.decodeMathOptResult OptLimits.default rawRes
      val () = check ("Hand-crafted OR-Tools SolveResultProto decodes exact field numbers & Duration 2.5s",
        #status dRes = OptLp.Optimal andalso
        #primalStatus dRes = OptProto.FeasFeasible andalso
        #dualStatus dRes = OptProto.FeasFeasible andalso
        approx (1.0e~12, #primalBound dRes, 29.0) andalso
        approx (1.0e~12, #dualBound dRes, 29.0) andalso
        approx (1.0e~9, #solveTimeSec dRes, 2.5) andalso
        #simplexIterations dRes = 11 andalso
        #barrierIterations dRes = 4 andalso
        #nodeCount dRes = 3 andalso
        #firstOrderIterations dRes = 55)

      (* 5c. Hand-crafted ComputeInfeasibleSubsystemResultProto *)
      val bLo = varintField (1, 1)
      val bHi = varintField (2, 1)
      val vbEntry = varintField (1, 0) @ ldField (2, bLo)
      val lcEntry = varintField (1, 1) @ ldField (2, bHi)
      val subPayload = ldField (1, vbEntry) @ ldField (3, lcEntry) @ varintField (8, 2)
      val rawIis = bytesOf (varintField (1, 3) @ ldField (2, subPayload) @ varintField (3, 1))
      val dIis = OptProto.decodeMathOptIis OptLimits.default rawIis
      val () = check ("Hand-crafted OR-Tools ComputeInfeasibleSubsystemResultProto decodes accurately",
        #isInfeasible dIis = true andalso
        #isMinimal dIis = true andalso
        #varBounds dIis = [(0, OptIis.LowerBound)] andalso
        #linCons dIis = [1] andalso
        #indicatorCons dIis = [2])
    in
      ()
    end

  (* ================================================================
     6. OptIo MathOpt File Helpers (Plain .pb & Gzip .pb.gz)
     ================================================================ *)

  fun testOptIoMathOptFiles () : unit =
    let
      val tmpDir = "/tmp/rune-mathopt-proto-io-test"
      val () = FileIo.removeTree tmpDir
      val () = FileIo.mkdirs tmpDir
      fun run () =
        let
          val mInd = mkIndicatorModel ()
          val sRef = OptModel.solve mInd
          val pModelPlain = tmpDir ^ "/ind.pb"
          val pModelGz = tmpDir ^ "/ind.mathopt.pb.gz"
          val () = OptIo.writeMathOptModelProto {compress = false} (pModelPlain, mInd)
          val () = OptIo.writeMathOptModelProto {compress = true} (pModelGz, mInd)

          val mRd1 = OptIo.readMathOptModelProto OptLimits.default pModelPlain
          val mRd2 = OptIo.readMathOptModelProto OptLimits.default pModelGz
          val mRdAuto = OptIo.readAuto OptLimits.default pModelGz
          val () = check ("OptIo plain & .gz MathOpt ModelProto + readAuto match 75.0",
            approx (1.0e~5, #objVal (OptModel.solve mRd1), #objVal sRef) andalso
            approx (1.0e~5, #objVal (OptModel.solve mRd2), 75.0) andalso
            approx (1.0e~5, #objVal (OptModel.solve mRdAuto), 75.0))

          val res = OptProto.mathOptResultFromSolution sRef
          val pResPlain = tmpDir ^ "/res.pb"
          val pResGz = tmpDir ^ "/res.pb.gz"
          val () = OptIo.writeMathOptResultProto {compress = false} (pResPlain, res)
          val () = OptIo.writeMathOptResultProto {compress = true} (pResGz, res)
          val r1 = OptIo.readMathOptResultProto OptLimits.default pResPlain
          val r2 = OptIo.readMathOptResultProto OptLimits.default pResGz
          val () = check ("OptIo plain & .gz MathOpt SolveResultProto round-trip",
            #status r1 = OptLp.Optimal andalso #status r2 = OptLp.Optimal andalso
            approx (1.0e~9, #primalBound r1, 75.0) andalso
            approx (1.0e~9, #primalBound r2, 75.0))

          val tinyLim : OptLimits.t = {
            maxVars = 10, maxCons = 10, maxNnz = 50, maxSdpDim = 4,
            maxIter = 50, maxFuncEvals = 100, maxBbNodes = 10,
            maxBytes = IntInf.fromInt 12
          }
          val () = expectsCode ("OptIo.readMathOptModelProto maxBytes bomb", OptError.LimitExceeded,
            fn () => OptIo.readMathOptModelProto tinyLim pModelGz)
          val () = expectsCode ("OptIo.readMathOptResultProto maxBytes bomb", OptError.LimitExceeded,
            fn () => OptIo.readMathOptResultProto tinyLim pResGz)
        in
          ()
        end
    in
      (run (); FileIo.removeTree tmpDir)
      handle ex => (FileIo.removeTree tmpDir; raise ex)
    end

  (* ================================================================
     7. OptLimits.strict Bombs & Malformed Wire Payloads
     ================================================================ *)

  fun testBombsAndErrors () : unit =
    let
      (* Pre-allocation giant length-prefix bomb (~268 MiB length in 6 bytes) *)
      val giantLenBomb = bytesOf [0x12, 0x80, 0x80, 0x80, 0x80, 0x01]
      val () = expectsCode ("decodeMathOptModel strict pre-allocation bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptModel OptLimits.strict giantLenBomb)
      val () = expectsCode ("decodeMathOptUpdateRaw strict pre-allocation bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptUpdateRaw OptLimits.strict giantLenBomb)
      val () = expectsCode ("decodeMathOptResult strict pre-allocation bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptResult OptLimits.strict giantLenBomb)
      val () = expectsCode ("decodeMathOptIis strict pre-allocation bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptIis OptLimits.strict giantLenBomb)

      (* maxBytes bomb on all 4 decoders *)
      val tinyBytesLim : OptLimits.t = {
        maxVars = 100, maxCons = 100, maxNnz = 500, maxSdpDim = 8,
        maxIter = 100, maxFuncEvals = 100, maxBbNodes = 100,
        maxBytes = IntInf.fromInt 10
      }
      val mLp = mkProdLp ()
      val bModel = OptProto.encodeMathOptModel mLp
      val bUpd = OptProto.encodeMathOptUpdate (mLp, [OptModel.UpdateVarBounds {idx = 0, lower = 1.0, upper = 5.0}])
      val bRes = OptProto.encodeMathOptResult (OptProto.mathOptResultFromSolution (OptModel.solve mLp))
      val bIis = OptProto.encodeMathOptIis {
        isInfeasible = true, isMinimal = true,
        varBounds = [(0, OptIis.LowerBound), (1, OptIis.UpperBound)],
        linCons = [0, 1], indicatorCons = [], iterations = 1
      }
      val () = expectsCode ("decodeMathOptModel maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptModel tinyBytesLim bModel)
      val () = expectsCode ("decodeMathOptUpdateRaw maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptUpdateRaw tinyBytesLim bUpd)
      val () = expectsCode ("decodeMathOptResult maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptResult tinyBytesLim bRes)
      val () = expectsCode ("decodeMathOptIis maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptIis tinyBytesLim bIis)

      (* maxVars, maxCons, maxNnz bombs *)
      val tightLim : OptLimits.t = {
        maxVars = 1, maxCons = 2, maxNnz = 2, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 50, maxBbNodes = 50,
        maxBytes = IntInf.fromInt 8192
      }
      val () = expectsCode ("decodeMathOptModel maxVars bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptModel tightLim bModel)
      val () = expectsCode ("decodeMathOptResult maxVars bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptResult tightLim bRes)
      val () = expectsCode ("decodeMathOptIis maxVars bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptIis tightLim bIis)

      val nnzLim : OptLimits.t = {
        maxVars = 10, maxCons = 10, maxNnz = 2, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 50, maxBbNodes = 50,
        maxBytes = IntInf.fromInt 8192
      }
      val () = expectsCode ("decodeMathOptModel maxNnz bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptModel nnzLim bModel)

      val conLim : OptLimits.t = {
        maxVars = 10, maxCons = 2, maxNnz = 50, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 50, maxBbNodes = 50,
        maxBytes = IntInf.fromInt 8192
      }
      val () = expectsCode ("decodeMathOptModel maxCons bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMathOptModel conLim bModel)

      (* Non-increasing variable IDs [2, 1] -> CodecError *)
      val badIdsVars =
        varintField (1, 2) @ varintField (1, 1) @
        f64Field (2, 0.0) @ f64Field (2, 0.0) @
        f64Field (3, 1.0) @ f64Field (3, 1.0) @
        varintField (4, 0) @ varintField (4, 0)
      val () = expectsCode ("decodeMathOptModel rejects non-increasing variable IDs", OptError.CodecError,
        fn () => OptProto.decodeMathOptModel OptLimits.strict (bytesOf (ldField (2, badIdsVars))))

      (* Lower-triangular quadratic objective entry (row=1, col=0) -> CodecError *)
      val twoVars =
        varintField (1, 0) @ varintField (1, 1) @
        f64Field (2, 0.0) @ f64Field (2, 0.0) @
        f64Field (3, 1.0) @ f64Field (3, 1.0) @
        varintField (4, 0) @ varintField (4, 0)
      val badQuadMat = varintField (1, 1) @ varintField (2, 0) @ f64Field (3, 2.0)
      val badQuadObj = ldField (4, badQuadMat)
      val () = expectsCode ("decodeMathOptModel rejects lower-triangular quadratic_coefficients", OptError.CodecError,
        fn () => OptProto.decodeMathOptModel OptLimits.strict (bytesOf (ldField (2, twoVars) @ ldField (3, badQuadObj))))

      (* Unknown variable ID in objective -> CodecError *)
      val badObjLin = varintField (1, 99) @ f64Field (2, 1.0)
      val () = expectsCode ("decodeMathOptModel rejects unknown var id in objective", OptError.CodecError,
        fn () => OptProto.decodeMathOptModel OptLimits.strict (bytesOf (ldField (2, twoVars) @ ldField (3, ldField (3, badObjLin)))))

      (* Empty ModelSubsetProto.Bounds (lower=false, upper=false) -> CodecError *)
      val badVbEntry = varintField (1, 0) @ ldField (2, [])
      val badIis = bytesOf (varintField (1, 3) @ ldField (2, ldField (1, badVbEntry)))
      val () = expectsCode ("decodeMathOptIis rejects empty ModelSubsetProto.Bounds", OptError.CodecError,
        fn () => OptProto.decodeMathOptIis OptLimits.strict badIis)

      (* NaN objective offset -> NonFiniteInput *)
      val nanObj = f64Field (2, 0.0 / 0.0)
      val () = expectsCode ("decodeMathOptModel rejects NaN objective offset", OptError.NonFiniteInput,
        fn () => OptProto.decodeMathOptModel OptLimits.strict (bytesOf (ldField (3, nanObj))))

      (* +inf lower bound -> InvalidModel *)
      val posInfVar =
        varintField (1, 0) @ f64Field (2, inf) @ f64Field (3, inf) @ varintField (4, 0)
      val () = expectsCode ("decodeMathOptModel rejects +inf lower bound", OptError.InvalidModel,
        fn () => OptProto.decodeMathOptModel OptLimits.strict (bytesOf (ldField (2, posInfVar))))

      (* Disallowed StartGroup & truncated Fixed64 -> CodecError *)
      val () = expectsCode ("decodeMathOptModel rejects disallowed StartGroup", OptError.CodecError,
        fn () => OptProto.decodeMathOptModel OptLimits.strict (bytesOf [0x0B, 0x0C]))
      val () = expectsCode ("decodeMathOptResult rejects truncated Fixed64", OptError.CodecError,
        fn () => OptProto.decodeMathOptResult OptLimits.strict (bytesOf (ldField (2, ldField (5, [0x11, 0x00, 0x01])))))
    in
      ()
    end

  val tests =
    Test.describe "math/opt/io (MathOpt Proto3 Codecs & File I/O)"
      [Test.it "mathopt-model-proto-roundtrips" testModelProtoRoundTrips,
       Test.it "mathopt-model-update-proto" testModelUpdateProto,
       Test.it "mathopt-solve-result-proto" testSolveResultProto,
       Test.it "mathopt-iis-proto" testIisProto,
       Test.it "mathopt-handcrafted-ortools-wire" testHandCraftedWire,
       Test.it "mathopt-opt-io-files" testOptIoMathOptFiles,
       Test.it "mathopt-limits-bombs-and-errors" testBombsAndErrors]
end

structure MathOptProtoTestMain =
  Main (struct val name = "math/opt/mathopt-proto" val tests = MathOptProtoTest.tests end)
val () = MathOptProtoTestMain.main ()
