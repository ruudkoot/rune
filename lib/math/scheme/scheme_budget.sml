(* Explicit resource ceilings for algebraic geometry engines across schemes,
   sheaves, curves, surfaces, Riemann surfaces, polarised varieties, and toric
   varieties.

   Implements: SCHEME_BUDGET *)

structure SchemeBudget :> SCHEME_BUDGET =
struct
  type t = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  type comm_alg_budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  val default : t = {
    math = MathBudget.default,
    maxAmbientDim = 32,
    maxDegree = 128,
    maxBasisSize = 256,
    maxBlowupSteps = 64,
    maxTwistRange = 64,
    maxPoints = 50000,
    maxPrecisionBits = 512,
    maxQuadratureNodes = 256,
    maxFanCones = 4096
  }

  val strict16MiB : t = {
    math = MathBudget.strict16MiB,
    maxAmbientDim = 12,
    maxDegree = 32,
    maxBasisSize = 48,
    maxBlowupSteps = 16,
    maxTwistRange = 16,
    maxPoints = 4096,
    maxPrecisionBits = 128,
    maxQuadratureNodes = 64,
    maxFanCones = 512
  }

  fun clampNonNeg (x : int) : int =
    if x < 0 then 0 else x

  fun fromMathBudget (mb : MathBudget.t) : t = {
    math = mb,
    maxAmbientDim = clampNonNeg (Int.min (#maxMatrixDim mb, 32)),
    maxDegree = clampNonNeg (Int.min (#maxDegree mb, 128)),
    maxBasisSize = clampNonNeg (Int.min (#maxMatrixDim mb, 256)),
    maxBlowupSteps = clampNonNeg (Int.min (#maxIters mb, 64)),
    maxTwistRange = clampNonNeg (Int.min (#maxDegree mb, 64)),
    maxPoints = clampNonNeg (Int.min (#maxIters mb, 50000)),
    maxPrecisionBits = clampNonNeg (Int.min (#maxBits mb, 512)),
    maxQuadratureNodes = clampNonNeg (Int.min (#maxSeriesTerms mb, 256)),
    maxFanCones = clampNonNeg (Int.min (#maxIters mb, 4096))
  }

  fun toCommAlgBudget (b : t) : comm_alg_budget =
    let
      val mb = #math b
      val basis = clampNonNeg (#maxBasisSize b)
      val deg = clampNonNeg (#maxDegree b)
      val iters = clampNonNeg (#maxIters mb)
    in
      {
        math = mb,
        maxSPolys = Int.min (iters, Int.min (5000, Int.max (64, basis * 20))),
        maxMatrixRows = Int.min (4096, Int.max (64, basis * 16)),
        maxMatrixCols = Int.min (8192, Int.max (128, basis * 32)),
        maxNnz = Int.min (2000000, Int.max (16384, basis * 2048)),
        maxBasisSize = basis,
        maxDegree = deg,
        maxTerms = Int.min (20000, Int.max (512, basis * 80))
      }
    end

  fun toPolytopeBudget (b : t) : PolytopeBudget.t =
    let
      val mb = #math b
      val cones = clampNonNeg (#maxFanCones b)
      val pts = clampNonNeg (#maxPoints b)
      val iters = clampNonNeg (#maxIters mb)
    in
      {
        math = mb,
        maxVertices = Int.min (4096, cones),
        maxFacets = Int.min (4096, cones),
        maxLatticePoints = pts,
        maxHilbertBasis = Int.min (4096, cones),
        maxBranchNodes = Int.min (100000, iters)
      }
    end

  fun toFunFieldBudget (b : t) : FunFieldBudget.t =
    let
      val mb = #math b
      val deg = clampNonNeg (#maxDegree b)
      val steps = clampNonNeg (#maxBlowupSteps b)
      val pts = clampNonNeg (#maxPoints b)
      val quad = clampNonNeg (#maxQuadratureNodes b)
      val basis = clampNonNeg (#maxBasisSize b)
      val amb = clampNonNeg (#maxAmbientDim b)
      val iters = clampNonNeg (#maxIters mb)
    in
      {
        math = mb,
        maxExtensionDegree = Int.min (64, deg),
        maxPolyDegree = deg,
        maxOrderIters = Int.min (256, steps * 4),
        maxPlaces = Int.min (8192, pts),
        maxSeriesPrec = Int.min (512, quad * 2),
        maxRiemannRochDim = Int.min (256, basis),
        maxClassGroupIters = Int.min (50000, iters),
        maxWittLength = Int.min (32, amb)
      }
    end

  fun toGroebnerBudget (b : t) : GroebnerCtx.budget =
    let
      val ca = toCommAlgBudget b
    in
      {
        math = #math ca,
        maxSPolys = #maxSPolys ca,
        maxBasisSize = #maxBasisSize ca,
        maxDegree = #maxDegree ca,
        maxTerms = #maxTerms ca
      }
    end

  fun validate (b : t, oper : string) : unit =
    let
      val mb = #math b
      val badMath =
        #maxBits mb < 0 orelse #maxDegree mb < 0 orelse #maxMatrixDim mb < 0
        orelse #maxSeriesTerms mb < 0 orelse #maxIters mb < 0
        orelse #maxFactorWork mb < 0 orelse #maxDataBytes mb < 0
      val badScheme =
        #maxAmbientDim b < 0 orelse #maxDegree b < 0 orelse #maxBasisSize b < 0
        orelse #maxBlowupSteps b < 0 orelse #maxTwistRange b < 0
        orelse #maxPoints b < 0 orelse #maxPrecisionBits b < 0
        orelse #maxQuadratureNodes b < 0 orelse #maxFanCones b < 0
    in
      if badMath orelse badScheme then
        MathError.raiseError
          (MathError.Domain, oper, "scheme budget fields must be non-negative")
      else ()
    end

  fun checkAmbientDim (b : t, oper : string, d : int) : unit =
    let
      val () = validate (b, oper)
    in
      if d < 0 then
        MathError.raiseError
          (MathError.Domain, oper, "ambient dimension must be non-negative")
      else if d > #maxAmbientDim b then
        MathError.raiseError
          (MathError.Budget, oper,
           "ambient dimension " ^ Int.toString d
           ^ " exceeds maxAmbientDim " ^ Int.toString (#maxAmbientDim b))
      else ()
    end

  fun checkDegree (b : t, oper : string, deg : int) : unit =
    let
      val () = validate (b, oper)
    in
      if deg < 0 then
        MathError.raiseError
          (MathError.Domain, oper, "degree must be non-negative")
      else if deg > #maxDegree b then
        MathError.raiseError
          (MathError.Budget, oper,
           "degree " ^ Int.toString deg
           ^ " exceeds maxDegree " ^ Int.toString (#maxDegree b))
      else ()
    end

  fun checkBlowupSteps (b : t, oper : string, steps : int) : unit =
    let
      val () = validate (b, oper)
    in
      if steps < 0 then
        MathError.raiseError
          (MathError.Domain, oper, "blowup steps must be non-negative")
      else if steps > #maxBlowupSteps b then
        MathError.raiseError
          (MathError.Budget, oper,
           "blowup steps " ^ Int.toString steps
           ^ " exceed maxBlowupSteps " ^ Int.toString (#maxBlowupSteps b))
      else ()
    end

  fun checkTwistRange (b : t, oper : string, span : int) : unit =
    let
      val () = validate (b, oper)
    in
      if span < 0 then
        MathError.raiseError
          (MathError.Domain, oper, "twist range span must be non-negative")
      else if span > #maxTwistRange b then
        MathError.raiseError
          (MathError.Budget, oper,
           "twist range span " ^ Int.toString span
           ^ " exceeds maxTwistRange " ^ Int.toString (#maxTwistRange b))
      else ()
    end

  fun checkPoints (b : t, oper : string, count : int) : unit =
    let
      val () = validate (b, oper)
    in
      if count < 0 then
        MathError.raiseError
          (MathError.Domain, oper, "point count must be non-negative")
      else if count > #maxPoints b then
        MathError.raiseError
          (MathError.Budget, oper,
           "point count " ^ Int.toString count
           ^ " exceeds maxPoints " ^ Int.toString (#maxPoints b))
      else ()
    end

  fun checkPrecisionBits (b : t, oper : string, bits : int) : unit =
    let
      val () = validate (b, oper)
    in
      if bits < 1 then
        MathError.raiseError
          (MathError.Domain, oper, "precision bits must be at least 1")
      else if bits > #maxPrecisionBits b then
        MathError.raiseError
          (MathError.Budget, oper,
           "precision bits " ^ Int.toString bits
           ^ " exceed maxPrecisionBits " ^ Int.toString (#maxPrecisionBits b))
      else ()
    end

  fun checkFanCones (b : t, oper : string, count : int) : unit =
    let
      val () = validate (b, oper)
    in
      if count < 0 then
        MathError.raiseError
          (MathError.Domain, oper, "fan cone count must be non-negative")
      else if count > #maxFanCones b then
        MathError.raiseError
          (MathError.Budget, oper,
           "fan cone count " ^ Int.toString count
           ^ " exceeds maxFanCones " ^ Int.toString (#maxFanCones b))
      else ()
    end
end
