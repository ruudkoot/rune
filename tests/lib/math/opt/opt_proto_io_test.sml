(* libraries: test/unit io math/opt math/opt/io *)
(* Comprehensive unit and adversarial test suite for Pillar 1 Milestone P1.M3
   (`lib/math/opt/io`: `OptIo` `.lp`/`.sol`/`.pb` file I/O + `OptProto` binary
   Protobuf wire codecs for `MPModelProto`, `MPModelRequest`,
   `MPSolutionResponse`, `GlopParameters`, and `PrimalDualHybridGradientParams`):
   - Plain and Gzip-compressed `.lp`, `.sol`, and `.pb` file round-trips
   - Extension-based `OptIo.readAuto` dispatch for `.lp`/`.lp.gz`/`.pb`/`.pb.gz`
   - Exact OR-Tools v10.0 wire field numbers, proto2 defaults, out-of-order
     fields, packed & unpacked repeated fields, and unknown-field skipping
   - LP, MILP (Integer & Binary), and QP (diagonal + cross-term 0.5 factor)
     `MPModelProto` lossless round-trips
   - `MPSolutionResponse` round-trips across all `OptLp.status` values
   - `GlopParameters` and `PrimalDualHybridGradientParams` round-trips
   - `OptLimits.strict` byte, variable, constraint, and nonzero bomb guards *)
structure OptProtoIoTest =
struct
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

  fun lpSampleMilp () : OptModel.t =
    OptCodec.parseLp OptLimits.default (String.concatWith "\n" [
      "\\ Sample MILP for P1.M3",
      "Maximize",
      "  profit: 5 x1 + 4 x2 - 1.5 x3 + 2.5",
      "Subject To",
      "  cap1: 2 x1 + x2 <= 20",
      "  cap2: x1 + 2 x2 - x3 <= 18",
      "  bal: x1 + x2 + x3 >= 4",
      "Bounds",
      "  0 <= x1 <= 10",
      "  -inf <= x3 <= 5",
      "Generals",
      "  x1",
      "Binaries",
      "  x2",
      "End"
    ])

  fun lpSampleQp () : OptModel.t =
    (* Exact analytical optimum: -6.25 at (0.75, 1.25) *)
    OptCodec.parseLp OptLimits.default (String.concatWith "\n" [
      "Minimize",
      "  qp_obj: - 2 x - 6 y + [ 2 x ^ 2 - 2 x * y + 4 y ^ 2 ] / 2",
      "Subject To",
      "  c1: x + y <= 2",
      "  c2: - x + 2 y <= 2",
      "  c3: 2 x + y <= 3",
      "End"
    ])

  fun lpSampleProd () : OptModel.t =
    (* max 3 x0 + 2 x1 + 5 s.t. 2 x0 + x1 <= 100, x0 + x1 <= 80, x0 <= 40, x >= 0 => 185.0 *)
    OptCodec.parseLp OptLimits.default (String.concatWith "\n" [
      "Maximize",
      "  prod: 3 x0 + 2 x1 + 5",
      "Subject To",
      "  r0: 2 x0 + x1 <= 100",
      "  r1: x0 + x1 <= 80",
      "  r2: x0 <= 40",
      "End"
    ])

  (* ================================================================
     1. OptIo .lp, .sol, and .pb File I/O (Plain & .gz) + readAuto
     ================================================================ *)

  fun testOptIoFiles () : unit =
    let
      val tmpDir = "/tmp/rune-opt-proto-io-test"
      val () = FileIo.removeTree tmpDir
      val () = FileIo.mkdirs tmpDir
      fun run () =
        let
          val mLp = lpSampleProd ()
          val mMilp = lpSampleMilp ()
          val mQp = lpSampleQp ()

          val sLpRef = OptModel.solve mLp
          val sMilpRef = OptModel.solve mMilp
          val sQpRef = OptModel.solve mQp

          (* .lp plain and .lp.gz *)
          val pLpPlain = tmpDir ^ "/prod.lp"
          val pLpGz = tmpDir ^ "/milp.lp.gz"
          val pQpLpGz = tmpDir ^ "/qp.lp.gz"
          val () = OptIo.writeLp {compress = false} (pLpPlain, mLp)
          val () = OptIo.writeLp {compress = true} (pLpGz, mMilp)
          val () = OptIo.writeLp {compress = true} (pQpLpGz, mQp)

          val mLpRd = OptIo.readLp OptLimits.default pLpPlain
          val mLpAuto = OptIo.readAuto OptLimits.default pLpPlain
          val mMilpAuto = OptIo.readAuto OptLimits.default pLpGz
          val mQpAuto = OptIo.readAuto OptLimits.default pQpLpGz

          val () = check ("OptIo plain .lp readLp & readAuto match 185.0",
            approx (1.0e~6, #objVal (OptModel.solve mLpRd), #objVal sLpRef) andalso
            approx (1.0e~6, #objVal (OptModel.solve mLpAuto), 185.0))
          val () = check ("OptIo .lp.gz MILP readAuto preserves class & optimal value",
            OptModel.classify mMilpAuto = OptModel.ClassMilp andalso
            approx (1.0e~6, #objVal (OptModel.solve mMilpAuto), #objVal sMilpRef))
          val () = check ("OptIo .lp.gz QP readAuto preserves class & optimal -6.25",
            OptModel.classify mQpAuto = OptModel.ClassQp andalso
            approx (1.0e~6, #objVal (OptModel.solve mQpAuto), ~6.25))

          (* .sol plain and .sol.gz *)
          val sol1 = {objVal = SOME 185.0, values = [("x0", 20.0), ("x1", 60.0)]}
          val sol2 = {objVal = NONE, values = [("u", ~1.5), ("v", 3.25), ("w", 0.0)]}
          val pSolPlain = tmpDir ^ "/prod.sol"
          val pSolGz = tmpDir ^ "/other.sol.gz"
          val () = OptIo.writeSol {compress = false} (pSolPlain, sol1)
          val () = OptIo.writeSol {compress = true} (pSolGz, sol2)
          val rSol1 = OptIo.readSol OptLimits.default pSolPlain
          val rSol2 = OptIo.readSol OptLimits.default pSolGz
          val () = check ("OptIo plain .sol round-trip matches objVal & values",
            (case #objVal rSol1 of SOME v => approx (1.0e~9, v, 185.0) | NONE => false) andalso
            (case #values rSol1 of
               [("x0", v0), ("x1", v1)] => approx (1.0e~9, v0, 20.0) andalso approx (1.0e~9, v1, 60.0)
             | _ => false))
          val () = check ("OptIo .sol.gz round-trip matches NONE objVal & values",
            not (isSome (#objVal rSol2)) andalso
            (case #values rSol2 of
               [("u", vu), ("v", vv), ("w", vw)] =>
                 approx (1.0e~9, vu, ~1.5) andalso approx (1.0e~9, vv, 3.25) andalso approx (1.0e~9, vw, 0.0)
             | _ => false))

          (* .pb plain and .pb.gz via writeMpModelProto / readMpModelProto / readAuto *)
          val pPbPlain = tmpDir ^ "/milp.pb"
          val pPbGz = tmpDir ^ "/qp.pb.gz"
          val () = OptIo.writeMpModelProto {compress = false} (pPbPlain, mMilp)
          val () = OptIo.writeMpModelProto {compress = true} (pPbGz, mQp)
          val mPbMilp = OptIo.readMpModelProto OptLimits.default pPbPlain
          val mPbMilpAuto = OptIo.readAuto OptLimits.default pPbPlain
          val mPbQpAuto = OptIo.readAuto OptLimits.default pPbGz
          val () = check ("OptIo .pb MILP readMpModelProto & readAuto match",
            OptModel.classify mPbMilp = OptModel.ClassMilp andalso
            OptModel.classify mPbMilpAuto = OptModel.ClassMilp andalso
            approx (1.0e~6, #objVal (OptModel.solve mPbMilp), #objVal sMilpRef) andalso
            approx (1.0e~6, #objVal (OptModel.solve mPbMilpAuto), #objVal sMilpRef))
          val () = check ("OptIo .pb.gz QP readAuto solves identically to -6.25",
            OptModel.classify mPbQpAuto = OptModel.ClassQp andalso
            approx (1.0e~6, #objVal (OptModel.solve mPbQpAuto), #objVal sQpRef))

          (* File maxBytes bomb on .lp, .sol, .pb.gz *)
          val tinyLim : OptLimits.t = {
            maxVars = 10, maxCons = 10, maxNnz = 50, maxSdpDim = 4,
            maxIter = 50, maxFuncEvals = 100, maxBbNodes = 10,
            maxBytes = IntInf.fromInt 12
          }
          val () = expectsCode ("OptIo.readLp maxBytes bomb", OptError.LimitExceeded,
            fn () => OptIo.readLp tinyLim pLpPlain)
          val () = expectsCode ("OptIo.readSol maxBytes bomb", OptError.LimitExceeded,
            fn () => OptIo.readSol tinyLim pSolPlain)
          val () = expectsCode ("OptIo.readMpModelProto maxBytes bomb", OptError.LimitExceeded,
            fn () => OptIo.readMpModelProto tinyLim pPbGz)
        in
          ()
        end
    in
      (run (); FileIo.removeTree tmpDir)
      handle ex => (FileIo.removeTree tmpDir; raise ex)
    end

  (* ================================================================
     2. MPModelProto & MPModelRequest Wire Fidelity and Round-Trips
     ================================================================ *)

  fun testMpModelProtoWire () : unit =
    let
      (* LP, MILP, and QP round-trips *)
      val mLp = lpSampleProd ()
      val mMilp = lpSampleMilp ()
      val mQp = lpSampleQp ()

      val bLp = OptProto.encodeMpModel mLp
      val bMilp = OptProto.encodeMpModel mMilp
      val bQp = OptProto.encodeMpModel mQp

      val dLp = OptProto.decodeMpModel OptLimits.default bLp
      val dMilp = OptProto.decodeMpModel OptLimits.default bMilp
      val dQp = OptProto.decodeMpModel OptLimits.default bQp

      val vMilp = OptModel.inspect mMilp
      val vdMilp = OptModel.inspect dMilp
      val () = check ("MPModelProto MILP preserves name, sense, offset, var names & kinds",
        #name vdMilp = #name vMilp andalso
        #sense vdMilp = OptLp.Maximize andalso
        approx (1.0e~12, #objOffset vdMilp, 2.5) andalso
        Vector.length (#varNames vdMilp) = 3 andalso
        Vector.sub (#varNames vdMilp, 0) = "x1" andalso
        Vector.sub (#varKinds vdMilp, 0) = OptModel.Integer andalso
        Vector.sub (#varKinds vdMilp, 1) = OptModel.Binary andalso
        Vector.sub (#varKinds vdMilp, 2) = OptModel.Continuous andalso
        not (Real.isFinite (RealVector.sub (#varLower vdMilp, 2))) andalso
        approx (1.0e~12, RealVector.sub (#varUpper vdMilp, 2), 5.0))
      val () = check ("MPModelProto LP & MILP & QP solve identically",
        approx (1.0e~7, #objVal (OptModel.solve dLp), 185.0) andalso
        approx (1.0e~6, #objVal (OptModel.solve dMilp), #objVal (OptModel.solve mMilp)) andalso
        approx (1.0e~6, #objVal (OptModel.solve dQp), ~6.25))

      (* Exact wire compatibility check with hand-crafted OR-Tools MPModelProto bytes:
         - Out-of-order fields: constraint (tag 4) BEFORE variables (tag 3)!
         - Unpacked repeated var_index (tag 6, varint) & coefficient (tag 7, fixed64)
         - Proto2 defaults: var 0 omits lower_bound (-inf) and upper_bound (+inf)
         - Unknown field (tag 99, varint 42) safely skipped
         Model: max 2 x0 + 3 x1 s.t. x0 + x1 <= 10, 0 <= x0 <= 6, 0 <= x1 <= 8
                Wait: make x0 free with upper bound 4, x1 in [0, 8], constraint x0 + x1 <= 10
                => max at x0 = 4, x1 = 6? Wait: 2*4 + 3*6 = 26, or x0=2, x1=8 => 4 + 24 = 28! *)
      val conBytes =
        (* field 3 (upper_bound = 10.0): tag (3<<3)|1 = 0x19 *)
        [0x19] @ realBytesLE 10.0 @
        (* field 6 unpacked var_index = 0, 1: tag (6<<3)|0 = 0x30 *)
        [0x30, 0x00, 0x30, 0x01] @
        (* field 7 unpacked coefficient = 1.0, 1.0: tag (7<<3)|1 = 0x39 *)
        [0x39] @ realBytesLE 1.0 @ [0x39] @ realBytesLE 1.0 @
        (* field 4 name = "sum": tag (4<<3)|2 = 0x22 *)
        [0x22, 0x03] @ strBytes "sum"
      val var0Bytes =
        (* omits field 1 => default -inf! field 2 upper = 4.0 (0x11), field 3 obj = 2.0 (0x19) *)
        [0x11] @ realBytesLE 4.0 @ [0x19] @ realBytesLE 2.0
      val var1Bytes =
        (* field 1 lower = 0.0 (0x09), field 2 upper = 8.0 (0x11), field 3 obj = 3.0 (0x19) *)
        [0x09] @ realBytesLE 0.0 @ [0x11] @ realBytesLE 8.0 @ [0x19] @ realBytesLE 3.0
      val rawModel = bytesOf (
        (* field 1 maximize = true: tag 0x08, 0x01 *)
        [0x08, 0x01] @
        (* field 4 constraint BEFORE variables: tag (4<<3)|2 = 0x22 *)
        [0x22, List.length conBytes] @ conBytes @
        (* field 3 variable 0: tag (3<<3)|2 = 0x1A *)
        [0x1A, List.length var0Bytes] @ var0Bytes @
        (* field 3 variable 1: tag 0x1A *)
        [0x1A, List.length var1Bytes] @ var1Bytes @
        (* field 99 unknown varint = 42: tag (99<<3)|0 = 792 = 0x98 0x06 *)
        [0x98, 0x06, 42]
      )
      val mRaw = OptProto.decodeMpModel OptLimits.default rawModel
      val vRaw = OptModel.inspect mRaw
      val sRaw = OptModel.solve mRaw
      val () = check ("Hand-crafted OR-Tools wire MPModelProto decodes proto2 defaults & out-of-order fields",
        #sense vRaw = OptLp.Maximize andalso
        not (Real.isFinite (RealVector.sub (#varLower vRaw, 0))) andalso
        RealVector.sub (#varLower vRaw, 0) < 0.0 andalso
        approx (1.0e~12, RealVector.sub (#varUpper vRaw, 0), 4.0) andalso
        #status sRaw = OptLp.Optimal andalso
        approx (1.0e~7, #objVal sRaw, 28.0))

      (* MPModelRequest round-trip *)
      val reqBytes = OptProto.encodeMpModelRequest {
        model = mLp,
        solverType = OptProto.SolverPdlp,
        timeLimitSec = SOME 12.5,
        enableOutput = true,
        solverSpecificParams = "l_inf_ruiz_iterations: 10"
      }
      val reqDec = OptProto.decodeMpModelRequest OptLimits.default reqBytes
      val () = check ("MPModelRequest round-trip preserves model, solverType, timeLimit, output & params",
        #solverType reqDec = OptProto.SolverPdlp andalso
        (case #timeLimitSec reqDec of SOME t => approx (1.0e~12, t, 12.5) | NONE => false) andalso
        #enableOutput reqDec = true andalso
        #solverSpecificParams reqDec = "l_inf_ruiz_iterations: 10" andalso
        approx (1.0e~7, #objVal (OptModel.solve (#model reqDec)), 185.0))

      (* Empty MPModelProto decodes cleanly to 0-var 0-con model *)
      val mEmpty = OptProto.decodeMpModel OptLimits.default (bytesOf [])
      val sEmpty = OptModel.summary mEmpty
      val () = check ("Empty MPModelProto decodes to 0-var 0-con Minimize model",
        #numVars sEmpty = 0 andalso #numLinCons sEmpty = 0 andalso #sense sEmpty = OptLp.Minimize)
    in
      ()
    end

  (* ================================================================
     3. MPSolutionResponse Wire Round-Trips & Status Mapping
     ================================================================ *)

  fun testMpSolutionWire () : unit =
    let
      val mLp = lpSampleProd ()
      val sModel = OptModel.solve mLp
      val solOpt : OptLp.solution = {
        status = OptLp.Optimal,
        objVal = #objVal sModel,
        x = #x sModel,
        y = #yLin sModel,
        z = #zVars sModel,
        rowActivity = vec [100.0, 80.0, 20.0],
        colStatus = Vector.fromList [OptLp.Basic, OptLp.Basic],
        rowStatus = Vector.fromList [OptLp.AtUpper, OptLp.AtUpper, OptLp.Basic],
        primalRes = 0.0,
        dualRes = 0.0,
        dualityGap = 0.0,
        iterations = 2,
        presolveElimRows = 0,
        presolveElimCols = 0,
        infeasibleRay = NONE,
        unboundedRay = NONE
      }
      val encOpt = OptProto.encodeMpSolution solOpt
      val decOpt = OptProto.decodeMpSolution OptLimits.default encOpt
      val () = check ("MPSolutionResponse Optimal round-trips objVal, x, y, z",
        #status decOpt = OptLp.Optimal andalso
        approx (1.0e~12, #objVal decOpt, #objVal solOpt) andalso
        vecApprox (1.0e~12, #x decOpt, #x solOpt) andalso
        vecApprox (1.0e~12, #y decOpt, #y solOpt) andalso
        vecApprox (1.0e~12, #z decOpt, #z solOpt))

      fun mkDummySol (st : OptLp.status) : OptLp.solution = {
        status = st, objVal = 0.0, x = vec [], y = vec [], z = vec [],
        rowActivity = vec [], colStatus = Vector.fromList [], rowStatus = Vector.fromList [],
        primalRes = 0.0, dualRes = 0.0, dualityGap = 0.0, iterations = 0,
        presolveElimRows = 0, presolveElimCols = 0,
        infeasibleRay = NONE, unboundedRay = NONE
      }
      val allStatuses = [
        OptLp.Optimal, OptLp.Suboptimal, OptLp.Infeasible, OptLp.Unbounded,
        OptLp.InfeasibleOrUnbounded, OptLp.MaxIter, OptLp.MaxEvals, OptLp.MaxNodes, OptLp.Stalled
      ]
      val () = check ("MPSolutionResponse round-trips all 9 OptLp.status values",
        List.all (fn st =>
          let val d = OptProto.decodeMpSolution OptLimits.default (OptProto.encodeMpSolution (mkDummySol st))
          in #status d = st end) allStatuses)

      (* Proto2 default status when field 1 is absent is MPSOLVER_UNKNOWN_STATUS -> Stalled;
         explicit field 1 = 0 (0x08 0x00) -> Optimal, with unpacked variable_value/dual_value *)
      val decEmpty = OptProto.decodeMpSolution OptLimits.default (bytesOf [])
      val () = check ("Empty MPSolutionResponse decodes default UNKNOWN -> Stalled",
        #status decEmpty = OptLp.Stalled)
      val rawSol = bytesOf (
        [0x08, 0x00] @
        [0x11] @ realBytesLE 42.5 @
        (* unpacked field 3 variable_value: tag (3<<3)|1 = 0x19 *)
        [0x19] @ realBytesLE 1.25 @ [0x19] @ realBytesLE ~3.5 @
        (* unpacked field 4 dual_value: tag (4<<3)|1 = 0x21 *)
        [0x21] @ realBytesLE 0.75
      )
      val decRawSol = OptProto.decodeMpSolution OptLimits.default rawSol
      val () = check ("Hand-crafted unpacked MPSolutionResponse decodes accurately",
        #status decRawSol = OptLp.Optimal andalso
        approx (1.0e~12, #objVal decRawSol, 42.5) andalso
        vecApprox (1.0e~12, #x decRawSol, vec [1.25, ~3.5]) andalso
        vecApprox (1.0e~12, #y decRawSol, vec [0.75]))
    in
      ()
    end

  (* ================================================================
     4. GlopParameters & PrimalDualHybridGradientParams Round-Trips
     ================================================================ *)

  fun testParamsProtos () : unit =
    let
      (* GlopParameters round-trip for every OptLp.method *)
      val methods = [OptLp.DualSimplex, OptLp.PrimalSimplex, OptLp.Sifting, OptLp.Ipm, OptLp.Auto]
      val () = check ("GlopParameters round-trips all 5 OptLp.method variants & fields",
        List.all (fn m =>
          let
            val opts : OptLp.options = {
              method = m,
              presolve = (m <> OptLp.PrimalSimplex),
              scale = (m <> OptLp.Ipm),
              crossover = (m = OptLp.Ipm),
              tolFeas = 1.5e~7,
              tolOpt = 2.5e~8,
              tolGap = 3.5e~6,
              maxIter = 4321,
              refactorFreq = 72,
              limits = OptLimits.default
            }
            val dec = OptProto.decodeGlopParams OptLimits.strict (OptProto.encodeGlopParams opts)
          in
            #method dec = m andalso
            #presolve dec = #presolve opts andalso
            #scale dec = #scale opts andalso
            #crossover dec = #crossover opts andalso
            approx (1.0e~15, #tolFeas dec, #tolFeas opts) andalso
            approx (1.0e~15, #tolOpt dec, #tolOpt opts) andalso
            approx (1.0e~15, #tolGap dec, #tolGap opts) andalso
            #maxIter dec = 4321 andalso
            #refactorFreq dec = 72 andalso
            #maxVars (#limits dec) = #maxVars OptLimits.strict
          end) methods)

      (* Hand-crafted external OR-Tools GlopParameters bytes:
         - field 31 (use_dual_simplex = true): tag (31<<3)|0 = 248 = 0xF8 0x01, val 0x01
         - field 27 (max_number_of_iterations = -1): tag (27<<3)|0 = 216 = 0xD8 0x01, 10-byte -1 *)
      val rawGlopDual = bytesOf ([0xF8, 0x01, 0x01, 0xD8, 0x01,
                                  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01])
      val decRawGlop = OptProto.decodeGlopParams OptLimits.default rawGlopDual
      val () = check ("External GlopParameters(use_dual_simplex=true, max_iter=-1) decodes cleanly",
        #method decRawGlop = OptLp.DualSimplex andalso
        #maxIter decRawGlop = #maxIter OptLp.defaultOptions)

      (* PDLP PrimalDualHybridGradientParams: uniform (Simple) & distinct (Detailed) tolerances *)
      val pdlpSimple : OptPdlp.options = {
        norm = OptPdlp.LInf,
        epsPrimalAbs = 1.0e~5,
        epsPrimalRel = 2.0e~5,
        epsDualAbs = 1.0e~5,
        epsDualRel = 2.0e~5,
        epsGapAbs = 1.0e~5,
        epsGapRel = 2.0e~5,
        epsPrimalInfeas = 3.0e~7,
        epsDualInfeas = 4.0e~7,
        stepRule = OptPdlp.MalitskyPock,
        restartScheme = OptPdlp.FixedFrequency 48,
        ruizIters = 7,
        usePockChambolle = false,
        pockChambolleAlpha = 1.0,
        halpernWeight = 0.0,
        maxIter = 8888,
        maxKktPasses = 19999,
        checkInterval = 32,
        limits = OptLimits.default
      }
      val decPdlpS = OptProto.decodePdlpParams OptLimits.strict (OptProto.encodePdlpParams pdlpSimple)
      val () = check ("PdlpParams SimpleOptimalityCriteria + FixedFrequency + MalitskyPock round-trip",
        #norm decPdlpS = OptPdlp.LInf andalso
        approx (1.0e~15, #epsPrimalAbs decPdlpS, 1.0e~5) andalso
        approx (1.0e~15, #epsPrimalRel decPdlpS, 2.0e~5) andalso
        approx (1.0e~15, #epsDualAbs decPdlpS, 1.0e~5) andalso
        approx (1.0e~15, #epsGapRel decPdlpS, 2.0e~5) andalso
        approx (1.0e~15, #epsPrimalInfeas decPdlpS, 3.0e~7) andalso
        approx (1.0e~15, #epsDualInfeas decPdlpS, 4.0e~7) andalso
        #stepRule decPdlpS = OptPdlp.MalitskyPock andalso
        #restartScheme decPdlpS = OptPdlp.FixedFrequency 48 andalso
        #ruizIters decPdlpS = 7 andalso
        #usePockChambolle decPdlpS = false andalso
        #maxIter decPdlpS = 8888 andalso
        #maxKktPasses decPdlpS = 19999 andalso
        #checkInterval decPdlpS = 32 andalso
        #maxVars (#limits decPdlpS) = #maxVars OptLimits.strict)

      val pdlpDetailed : OptPdlp.options = {
        norm = OptPdlp.LInfComponentwise,
        epsPrimalAbs = 1.0e~6,
        epsPrimalRel = 2.0e~6,
        epsDualAbs = 3.0e~6,
        epsDualRel = 4.0e~6,
        epsGapAbs = 5.0e~6,
        epsGapRel = 6.0e~6,
        epsPrimalInfeas = 1.0e~9,
        epsDualInfeas = 2.0e~9,
        stepRule = OptPdlp.ConstantStep,
        restartScheme = OptPdlp.NoRestart,
        ruizIters = 0,
        usePockChambolle = true,
        pockChambolleAlpha = 1.0,
        halpernWeight = 0.0,
        maxIter = 3000,
        maxKktPasses = 9000,
        checkInterval = 16,
        limits = OptLimits.default
      }
      val decPdlpD = OptProto.decodePdlpParams OptLimits.default (OptProto.encodePdlpParams pdlpDetailed)
      val () = check ("PdlpParams DetailedOptimalityCriteria + NoRestart + ConstantStep round-trip",
        #norm decPdlpD = OptPdlp.LInfComponentwise andalso
        approx (1.0e~15, #epsPrimalAbs decPdlpD, 1.0e~6) andalso
        approx (1.0e~15, #epsPrimalRel decPdlpD, 2.0e~6) andalso
        approx (1.0e~15, #epsDualAbs decPdlpD, 3.0e~6) andalso
        approx (1.0e~15, #epsDualRel decPdlpD, 4.0e~6) andalso
        approx (1.0e~15, #epsGapAbs decPdlpD, 5.0e~6) andalso
        approx (1.0e~15, #epsGapRel decPdlpD, 6.0e~6) andalso
        #stepRule decPdlpD = OptPdlp.ConstantStep andalso
        #restartScheme decPdlpD = OptPdlp.NoRestart andalso
        #ruizIters decPdlpD = 0 andalso
        #usePockChambolle decPdlpD = true andalso
        #maxIter decPdlpD = 3000 andalso
        #maxKktPasses decPdlpD = 9000 andalso
        #checkInterval decPdlpD = 16)
    in
      ()
    end

  (* ================================================================
     5. OptLimits.strict Bombs & Adversarial Wire Payloads
     ================================================================ *)

  fun testBombsAndErrors () : unit =
    let
      val tinyBytesLim : OptLimits.t = {
        maxVars = 100, maxCons = 100, maxNnz = 500, maxSdpDim = 8,
        maxIter = 100, maxFuncEvals = 100, maxBbNodes = 100,
        maxBytes = IntInf.fromInt 10
      }
      val mLp = lpSampleProd ()
      val bLp = OptProto.encodeMpModel mLp
      val bGlop = OptProto.encodeGlopParams OptLp.defaultOptions
      val bPdlp = OptProto.encodePdlpParams OptPdlp.defaultOptions
      val () = expectsCode ("decodeMpModel maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMpModel tinyBytesLim bLp)
      val () = expectsCode ("decodeGlopParams maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeGlopParams tinyBytesLim bGlop)
      val () = expectsCode ("decodePdlpParams maxBytes bomb", OptError.LimitExceeded,
        fn () => OptProto.decodePdlpParams tinyBytesLim bPdlp)

      (* maxVars bomb: 3 empty MPVariableProto messages (0x1A 0x00) with maxVars = 2 *)
      val varLim : OptLimits.t = {
        maxVars = 2, maxCons = 10, maxNnz = 50, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 50, maxBbNodes = 50,
        maxBytes = IntInf.fromInt 4096
      }
      val threeVars = bytesOf [0x1A, 0x00, 0x1A, 0x00, 0x1A, 0x00]
      val () = expectsCode ("decodeMpModel maxVars bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMpModel varLim threeVars)

      (* maxCons bomb: 3 empty MPConstraintProto messages (0x22 0x00) with maxCons = 2 *)
      val conLim : OptLimits.t = {
        maxVars = 10, maxCons = 2, maxNnz = 50, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 50, maxBbNodes = 50,
        maxBytes = IntInf.fromInt 4096
      }
      val threeCons = bytesOf [0x22, 0x00, 0x22, 0x00, 0x22, 0x00]
      val () = expectsCode ("decodeMpModel maxCons bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMpModel conLim threeCons)

      (* maxNnz bomb: constraint with 3 packed entries when maxNnz = 2 *)
      val nnzLim : OptLimits.t = {
        maxVars = 10, maxCons = 10, maxNnz = 2, maxSdpDim = 4,
        maxIter = 50, maxFuncEvals = 50, maxBbNodes = 50,
        maxBytes = IntInf.fromInt 4096
      }
      val () = expectsCode ("decodeMpModel maxNnz bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMpModel nnzLim bLp)

      (* Pre-allocation giant length-prefix bomb: tag 0x1A + length = 2^28 (~268 MiB) in 6 bytes *)
      val giantLenBomb = bytesOf [0x1A, 0x80, 0x80, 0x80, 0x80, 0x01]
      val () = expectsCode ("decodeMpModel strict pre-allocation length bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMpModel OptLimits.strict giantLenBomb)

      (* MPSolutionResponse maxVars bomb *)
      val bigSolBytes = bytesOf (
        [0x08, 0x00, 0x1A, 24] @ realBytesLE 1.0 @ realBytesLE 2.0 @ realBytesLE 3.0
      )
      val () = expectsCode ("decodeMpSolution maxVars bomb", OptError.LimitExceeded,
        fn () => OptProto.decodeMpSolution varLim bigSolBytes)

      (* Malformed wire types, disallowed group, truncated input, NaN *)
      val () = expectsCode ("decodeMpModel rejects disallowed StartGroup wire type", OptError.CodecError,
        fn () => OptProto.decodeMpModel OptLimits.strict (bytesOf [0x0B, 0x0C]))
      val () = expectsCode ("decodeMpModel rejects truncated fixed64", OptError.CodecError,
        fn () => OptProto.decodeMpModel OptLimits.strict (bytesOf [0x11, 0x00, 0x01]))
      val () = expectsCode ("decodeMpModel rejects invalid wire type on field 1", OptError.CodecError,
        fn () => OptProto.decodeMpModel OptLimits.strict (bytesOf ([0x09] @ realBytesLE 1.0)))

      (* Mismatched var_index/coefficient lengths inside MPConstraintProto *)
      val badCon = [0x30, 0x00, 0x30, 0x01, 0x39] @ realBytesLE 1.0
      val badConModel = bytesOf ([0x1A, 0x00, 0x1A, 0x00, 0x22, List.length badCon] @ badCon)
      val () = expectsCode ("decodeMpModel rejects var_index/coefficient length mismatch", OptError.CodecError,
        fn () => OptProto.decodeMpModel OptLimits.strict badConModel)

      (* Out-of-bounds var_index inside MPConstraintProto *)
      val oobCon = [0x30, 0x05, 0x39] @ realBytesLE 1.0
      val oobModel = bytesOf ([0x1A, 0x00, 0x22, List.length oobCon] @ oobCon)
      val () = expectsCode ("decodeMpModel rejects out-of-bounds var_index", OptError.CodecError,
        fn () => OptProto.decodeMpModel OptLimits.strict oobModel)

      (* NaN objective_offset rejected with NonFiniteInput *)
      val nanModel = bytesOf ([0x11] @ realBytesLE (0.0 / 0.0))
      val () = expectsCode ("decodeMpModel rejects NaN objective_offset", OptError.NonFiniteInput,
        fn () => OptProto.decodeMpModel OptLimits.strict nanModel)
    in
      ()
    end

  val tests =
    Test.describe "math/opt/io (lp/sol/pb + OptProto)"
      [Test.it "opt-io-lp-sol-pb-files" testOptIoFiles,
       Test.it "opt-proto-mp-model-and-request" testMpModelProtoWire,
       Test.it "opt-proto-mp-solution" testMpSolutionWire,
       Test.it "opt-proto-glop-and-pdlp-params" testParamsProtos,
       Test.it "opt-proto-bombs-and-errors" testBombsAndErrors]
end

structure OptProtoIoTestMain =
  Main (struct val name = "math/opt/proto-io" val tests = OptProtoIoTest.tests end)
val () = OptProtoIoTestMain.main ()
