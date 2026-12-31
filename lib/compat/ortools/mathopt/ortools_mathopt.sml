(* Shallow vendor-isolated Google OR-Tools v10.0 MathOpt compatibility facade
   delegating 100% of algebraic modeling, multi-backend dispatch, incremental
   warm-start sessions, IIS extraction, and Protobuf serialization to
   `OptModel`, `OptDispatch`, `OptIis`, and `OptProto`.

   Implements: ORTOOLS_MATHOPT *)
structure OrToolsMathOpt :> ORTOOLS_MATHOPT =
struct
  structure M = OptModel
  structure D = OptDispatch
  structure P = OptProto

  type model = OptModel.t
  type incremental_solver = OptDispatch.session
  type var_id = int
  type con_id = int

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense
  datatype var_kind = datatype OptMilp.var_kind
  datatype soc_kind = datatype OptModel.soc_kind
  datatype model_edit = datatype OptModel.model_edit
  datatype bound_side = datatype OptIis.bound_side
  datatype callback_event = datatype OptMilp.callback_event
  datatype callback_action = datatype OptMilp.callback_action

  datatype solver_type =
      Auto
    | Glop
    | Pdlp
    | CpSat
    | Highs
    | Gscip
    | Milp
    | MinCostFlow
    | Ipm
    | Bop
    | Qp
    | Socp
    | Sdp
    | Nlp
    | Minlp

  type solve_params = {
    limits : OptLimits.t,
    cpLimits : CpSatLimits.t,
    maxTimeSteps : int,
    maxConflicts : int,
    scaleFactor : int,
    enableNetworkDetection : bool,
    callback : (callback_event -> callback_action) option
  }

  type solve_result = OptModel.solution
  type iis_result = OptIis.iis

  val defaultSolveParams : solve_params = {
    limits = #limits D.defaultOptions,
    cpLimits = #cpLimits D.defaultOptions,
    maxTimeSteps = #maxTimeSteps D.defaultOptions,
    maxConflicts = #maxConflicts D.defaultOptions,
    scaleFactor = #scaleFactor D.defaultOptions,
    enableNetworkDetection = #enableNetworkDetection D.defaultOptions,
    callback = NONE
  }

  fun solverTypeToString (st : solver_type) : string =
    case st of
      Auto => "SOLVER_TYPE_AUTO"
    | Glop => "SOLVER_TYPE_GLOP"
    | Pdlp => "SOLVER_TYPE_PDLP"
    | CpSat => "SOLVER_TYPE_CP_SAT"
    | Highs => "SOLVER_TYPE_HIGHS"
    | Gscip => "SOLVER_TYPE_GSCIP"
    | Milp => "SOLVER_TYPE_MILP"
    | MinCostFlow => "SOLVER_TYPE_MIN_COST_FLOW"
    | Ipm => "SOLVER_TYPE_IPM"
    | Bop => "SOLVER_TYPE_BOP"
    | Qp => "SOLVER_TYPE_QP"
    | Socp => "SOLVER_TYPE_SOCP"
    | Sdp => "SOLVER_TYPE_SDP"
    | Nlp => "SOLVER_TYPE_NLP"
    | Minlp => "SOLVER_TYPE_MINLP"

  fun toDispatchBackend (st : solver_type) : D.backend =
    case st of
      Auto => D.BackendAuto
    | Glop => D.BackendGlop
    | Pdlp => D.BackendPdlp
    | CpSat => D.BackendCpSat
    | Highs => D.BackendMilp
    | Gscip => D.BackendMilp
    | Milp => D.BackendMilp
    | MinCostFlow => D.BackendMinCostFlow
    | Ipm => D.BackendIpm
    | Bop => D.BackendBop
    | Qp => D.BackendQp
    | Socp => D.BackendSocp
    | Sdp => D.BackendSdp
    | Nlp => D.BackendNlp
    | Minlp => D.BackendMinlp

  fun toDispatchOpts (st : solver_type, params : solve_params) : D.options = {
    backend = toDispatchBackend st,
    limits = #limits params,
    cpLimits = #cpLimits params,
    maxTimeSteps = #maxTimeSteps params,
    maxConflicts = #maxConflicts params,
    scaleFactor = #scaleFactor params,
    enableNetworkDetection = #enableNetworkDetection params,
    callback = #callback params
  }

  fun empty () : model = M.withName ("mathopt_model", M.empty ())

  fun withName (name : string, m : model) : model = M.withName (name, m)

  fun numVariables (m : model) : int = #numVars (M.summary m)

  fun numLinearConstraints (m : model) : int = #numLinCons (M.summary m)

  fun addTypedVar (kind : var_kind, name : string, lower : real, upper : real, m : model) : var_id * model =
    let
      val idx = #numVars (M.summary m)
      val vname = if name = "" then "x" ^ Int.toString idx else name
      val m' = M.addVars {
        count = 1,
        names = SOME [vname],
        lower = lower,
        upper = upper,
        kind = kind
      } m
    in
      (idx, m')
    end

  fun addContinuousVariable ({name, lower, upper} : {name : string, lower : real, upper : real})
                            (m : model) : var_id * model =
    addTypedVar (OptMilp.Continuous, name, lower, upper, m)

  fun addIntegerVariable ({name, lower, upper} : {name : string, lower : real, upper : real})
                         (m : model) : var_id * model =
    addTypedVar (OptMilp.Integer, name, lower, upper, m)

  fun addBinaryVariable (name : string) (m : model) : var_id * model =
    addTypedVar (OptMilp.Binary, name, 0.0, 1.0, m)

  fun addLinearConstraint ({name, coeffs, lower, upper} : {
        name : string, coeffs : (var_id * real) list, lower : real, upper : real
      }) (m : model) : con_id * model =
    let
      val cid = #numLinCons (M.summary m)
      val cname = if name = "" then "c" ^ Int.toString cid else name
      val m' = M.addLinCon {name = cname, coeffs = coeffs, lower = lower, upper = upper} m
    in
      (cid, m')
    end

  fun addQuadraticConstraint ({name, q, lin, lower, upper} : {
        name : string, q : SparseMat.f64, lin : (var_id * real) list, lower : real, upper : real
      }) (m : model) : con_id * model =
    let
      val cid = #numQuadCons (M.summary m)
      val cname = if name = "" then "qc" ^ Int.toString cid else name
      val m' = M.addQuadCon {name = cname, q = q, lin = lin, lower = lower, upper = upper} m
    in
      (cid, m')
    end

  fun addSocConstraint ({name, kind, a, b} : {
        name : string, kind : soc_kind, a : SparseMat.f64, b : RealVector.vector
      }) (m : model) : con_id * model =
    let
      val cid = #numSocCons (M.summary m)
      val cname = if name = "" then "soc" ^ Int.toString cid else name
      val m' = M.addSocCon {name = cname, kind = kind, a = a, b = b} m
    in
      (cid, m')
    end

  fun addIndicatorConstraint ({name, indicatorVar, activateOnZero, coeffs, lower, upper} : {
        name : string, indicatorVar : var_id, activateOnZero : bool,
        coeffs : (var_id * real) list, lower : real, upper : real
      }) (m : model) : con_id * model =
    let
      val cid = Vector.length (M.indicatorCons m)
      val cname = if name = "" then "ind" ^ Int.toString cid else name
      val m' = M.addIndicatorCon {
        name = cname,
        indicatorVar = indicatorVar,
        activateOnZero = activateOnZero,
        coeffs = coeffs,
        lower = lower,
        upper = upper
      } m
    in
      (cid, m')
    end

  fun addSos1Constraint ({name, vars, weights} : {
        name : string, vars : var_id vector, weights : real vector
      }) (m : model) : con_id * model =
    let
      val cid = Vector.length (M.sos1Cons m)
      val cname = if name = "" then "sos1_" ^ Int.toString cid else name
      val m' = M.addSos1Con {name = cname, vars = vars, weights = weights} m
    in
      (cid, m')
    end

  fun addSos2Constraint ({name, vars, weights} : {
        name : string, vars : var_id vector, weights : real vector
      }) (m : model) : con_id * model =
    let
      val cid = Vector.length (M.sos2Cons m)
      val cname = if name = "" then "sos2_" ^ Int.toString cid else name
      val m' = M.addSos2Con {name = cname, vars = vars, weights = weights} m
    in
      (cid, m')
    end

  fun minimize ({coeffs, offset} : {coeffs : (var_id * real) list, offset : real}) (m : model) : model =
    M.setLinObjSparse {coeffs = coeffs, offset = offset} (M.setSense (OptLp.Minimize, m))

  fun maximize ({coeffs, offset} : {coeffs : (var_id * real) list, offset : real}) (m : model) : model =
    M.setLinObjSparse {coeffs = coeffs, offset = offset} (M.setSense (OptLp.Maximize, m))

  val setQuadraticObjective = M.setQuadObj
  val addAuxiliaryObjective = M.addAuxObjective
  val setWarmStart = M.setWarmHint
  val applyEdits = M.applyEdits

  fun solve (st : solver_type) (params : solve_params) (m : model) : solve_result =
    D.solve (toDispatchOpts (st, params)) m

  fun newIncrementalSolver (st : solver_type) (params : solve_params) (m : model) : incremental_solver =
    D.newSession (toDispatchOpts (st, params)) m

  val solveIncremental = D.solveSession
  val updateAndSolve = D.updateAndSolve
  val incrementalModel = D.sessionModel

  fun computeInfeasibleSubsystem (st : solver_type) (params : solve_params) (m : model) : iis_result =
    D.computeIis (toDispatchOpts (st, params)) m

  val exportModelProto = P.encodeMathOptModel
  val importModelProto = P.decodeMathOptModel
  val exportUpdateProto = P.encodeMathOptUpdate
  val importUpdateProto = P.decodeMathOptUpdate

  fun exportResultProto (res : solve_result) : Word8Vector.vector =
    P.encodeMathOptResult (P.mathOptResultFromSolution res)

  fun importResultProto (lim : OptLimits.t) (m : model) (bytes : Word8Vector.vector) : solve_result =
    let
      val raw = P.decodeMathOptResult lim bytes
      val s = M.summary m
    in
      P.mathOptResultToSolution {
        numVars = #numVars s,
        numLinCons = #numLinCons s,
        problemClass = #problemClass s
      } raw
    end

  val exportIisProto = P.encodeMathOptIis
  val importIisProto = P.decodeMathOptIis

  fun toOptModel (m : model) : OptModel.t = m
  fun fromOptModel (m : OptModel.t) : model = m
end
