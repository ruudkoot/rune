(* Shallow vendor-isolated Google OR-Tools v10.0 legacy `MPSolver` and
   `model_builder` compatibility facade delegating 100% to `OptModel`,
   `OptCodec`, `OptProto`, `OptDispatch`, and `OptIis`.

   Implements: ORTOOLS_LINEAR_SOLVER *)
structure OrToolsLinearSolver :> ORTOOLS_LINEAR_SOLVER =
struct
  structure E = OptError
  structure L = OptLimits
  structure M = OptModel
  structure D = OptDispatch
  structure P = OptProto

  type var_id = int
  type con_id = int

  datatype status = datatype OptLp.status

  datatype solver_id =
      Glop
    | Pdlp
    | Scip
    | Highs
    | Sat
    | Bop
    | Cbc
    | Clp
    | Auto

  type solver = {
    solverId : solver_id,
    model : OptModel.t
  }

  type solution = OptModel.solution
  type iis_result = OptIis.iis

  fun solverIdToString (sid : solver_id) : string =
    case sid of
      Glop => "GLOP"
    | Pdlp => "PDLP"
    | Scip => "SCIP"
    | Highs => "HIGHS"
    | Sat => "SAT"
    | Bop => "BOP"
    | Cbc => "CBC"
    | Clp => "CLP"
    | Auto => "AUTO"

  fun upperAscii (s : string) : string =
    String.map Char.toUpper s

  fun solverIdFromString (name : string) : solver_id option =
    case upperAscii name of
      "GLOP" => SOME Glop
    | "GLOP_LINEAR_PROGRAMMING" => SOME Glop
    | "PDLP" => SOME Pdlp
    | "PDLP_LINEAR_PROGRAMMING" => SOME Pdlp
    | "SCIP" => SOME Scip
    | "SCIP_MIXED_INTEGER_PROGRAMMING" => SOME Scip
    | "HIGHS" => SOME Highs
    | "HIGHS_LINEAR_PROGRAMMING" => SOME Highs
    | "HIGHS_MIXED_INTEGER_PROGRAMMING" => SOME Highs
    | "SAT" => SOME Sat
    | "CP_SAT" => SOME Sat
    | "SAT_INTEGER_PROGRAMMING" => SOME Sat
    | "BOP" => SOME Bop
    | "BOP_INTEGER_PROGRAMMING" => SOME Bop
    | "CBC" => SOME Cbc
    | "CBC_MIXED_INTEGER_PROGRAMMING" => SOME Cbc
    | "CLP" => SOME Clp
    | "CLP_LINEAR_PROGRAMMING" => SOME Clp
    | "AUTO" => SOME Auto
    | _ => NONE

  fun toDispatchBackend (sid : solver_id) : D.backend =
    case sid of
      Glop => D.BackendGlop
    | Pdlp => D.BackendPdlp
    | Scip => D.BackendMilp
    | Highs => D.BackendMilp
    | Sat => D.BackendCpSat
    | Bop => D.BackendBop
    | Cbc => D.BackendMilp
    | Clp => D.BackendGlop
    | Auto => D.BackendAuto

  fun mkDispatchOpts (sid : solver_id, lim : L.t) : D.options = {
    backend = toDispatchBackend sid,
    limits = lim,
    cpLimits = #cpLimits D.defaultOptions,
    maxTimeSteps = Int.min (#maxTimeSteps D.defaultOptions, #maxIter lim),
    maxConflicts = #maxConflicts D.defaultOptions,
    scaleFactor = #scaleFactor D.defaultOptions,
    enableNetworkDetection = #enableNetworkDetection D.defaultOptions,
    callback = NONE
  }

  fun createSolver (sid : solver_id) : solver =
    {solverId = sid,
     model = M.withName ("mpsolver_" ^ solverIdToString sid, M.empty ())}

  fun createSolverFromName (name : string) : solver =
    case solverIdFromString name of
      SOME sid => createSolver sid
    | NONE => E.fail (E.InvalidConfig, "OrToolsLinearSolver: unknown solver id '" ^ name ^ "'")

  fun withName (name : string, s : solver) : solver =
    {solverId = #solverId s, model = M.withName (name, #model s)}

  fun solverId (s : solver) : solver_id = #solverId s

  fun numVariables (s : solver) : int = #numVars (M.summary (#model s))

  fun numConstraints (s : solver) : int = #numLinCons (M.summary (#model s))

  fun makeTypedVar (kind : M.var_kind, name : string, lower : real, upper : real, s : solver) : var_id * solver =
    let
      val idx = #numVars (M.summary (#model s))
      val vname = if name = "" then "x" ^ Int.toString idx else name
      val m' = M.addVars {
        count = 1,
        names = SOME [vname],
        lower = lower,
        upper = upper,
        kind = kind
      } (#model s)
    in
      (idx, {solverId = #solverId s, model = m'})
    end

  fun makeNumVar ({name, lower, upper} : {name : string, lower : real, upper : real})
                 (s : solver) : var_id * solver =
    makeTypedVar (OptMilp.Continuous, name, lower, upper, s)

  fun makeIntVar ({name, lower, upper} : {name : string, lower : real, upper : real})
                 (s : solver) : var_id * solver =
    makeTypedVar (OptMilp.Integer, name, lower, upper, s)

  fun makeBoolVar (name : string) (s : solver) : var_id * solver =
    makeTypedVar (OptMilp.Binary, name, 0.0, 1.0, s)

  fun setVariableBounds ({var, lower, upper} : {var : var_id, lower : real, upper : real})
                        (s : solver) : solver =
    {solverId = #solverId s,
     model = M.applyEdits [M.UpdateVarBounds {idx = var, lower = lower, upper = upper}] (#model s)}

  fun addConstraint ({name, lower, upper} : {name : string, lower : real, upper : real})
                    (s : solver) : con_id * solver =
    let
      val cid = #numLinCons (M.summary (#model s))
      val cname = if name = "" then "c" ^ Int.toString cid else name
      val m' = M.addLinCon {name = cname, coeffs = [], lower = lower, upper = upper} (#model s)
    in
      (cid, {solverId = #solverId s, model = m'})
    end

  fun setConstraintBounds ({con, lower, upper} : {con : con_id, lower : real, upper : real})
                          (s : solver) : solver =
    {solverId = #solverId s,
     model = M.applyEdits [M.UpdateLinConBounds {conIdx = con, lower = lower, upper = upper}] (#model s)}

  fun setCoefficient ({con, var, coeff} : {con : con_id, var : var_id, coeff : real})
                     (s : solver) : solver =
    {solverId = #solverId s,
     model = M.applyEdits [M.UpdateLinConCoeff {conIdx = con, varIdx = var, coeff = coeff}] (#model s)}

  fun setObjectiveCoefficient ({var, coeff} : {var : var_id, coeff : real})
                              (s : solver) : solver =
    {solverId = #solverId s,
     model = M.applyEdits [M.UpdateLinObjCoeff {idx = var, coeff = coeff}] (#model s)}

  fun setObjectiveOffset (offset : real) (s : solver) : solver =
    let
      val v = M.inspect (#model s)
      val m' = M.setLinObj {coeffs = #linObj v, offset = offset} (#model s)
    in
      {solverId = #solverId s, model = m'}
    end

  fun setMinimization (s : solver) : solver =
    {solverId = #solverId s, model = M.setSense (OptLp.Minimize, #model s)}

  fun setMaximization (s : solver) : solver =
    {solverId = #solverId s, model = M.setSense (OptLp.Maximize, #model s)}

  fun solveWithLimits (lim : L.t) (s : solver) : solution =
    let
      val () = L.validate lim
    in
      D.solve (mkDispatchOpts (#solverId s, lim)) (#model s)
    end

  fun solve (s : solver) : solution =
    solveWithLimits L.default s

  fun objectiveValue (sol : solution) : real = #objVal sol

  fun variableValue (sol : solution, var : var_id) : real =
    let val xs = #x sol
    in
      if var < 0 orelse var >= RealVector.length xs then
        E.fail (E.ShapeMismatch, "OrToolsLinearSolver.variableValue: variable index out of range")
      else RealVector.sub (xs, var)
    end

  fun dualValue (sol : solution, con : con_id) : real =
    let val ys = #yLin sol
    in
      if con < 0 then
        E.fail (E.ShapeMismatch, "OrToolsLinearSolver.dualValue: negative constraint index")
      else if RealVector.length ys = 0 then 0.0
      else if con >= RealVector.length ys then
        E.fail (E.ShapeMismatch, "OrToolsLinearSolver.dualValue: constraint index out of range")
      else RealVector.sub (ys, con)
    end

  fun reducedCost (sol : solution, var : var_id) : real =
    let val zs = #zVars sol
    in
      if var < 0 then
        E.fail (E.ShapeMismatch, "OrToolsLinearSolver.reducedCost: negative variable index")
      else if RealVector.length zs = 0 then 0.0
      else if var >= RealVector.length zs then
        E.fail (E.ShapeMismatch, "OrToolsLinearSolver.reducedCost: variable index out of range")
      else RealVector.sub (zs, var)
    end

  fun exportModelAsLpFormat (s : solver) : string =
    OptCodec.formatLp (#model s)

  fun exportModelAsMpsFormat (s : solver) : string =
    OptCodec.formatMps (#model s)

  fun exportModelToProto (s : solver) : Word8Vector.vector =
    P.encodeMpModel (#model s)

  fun loadModelFromProto (lim : L.t) (bytes : Word8Vector.vector) (s : solver) : solver =
    {solverId = #solverId s, model = P.decodeMpModel lim bytes}

  fun computeInfeasibleSubsystem (s : solver) : iis_result =
    D.computeIis (mkDispatchOpts (#solverId s, L.default)) (#model s)

  fun toOptModel (s : solver) : OptModel.t = #model s

  fun fromOptModel (sid : solver_id, m : OptModel.t) : solver =
    {solverId = sid, model = m}
end
