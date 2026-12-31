(* Immutable composable optimization modelling suite (`OptModel.t`).

   Implements: OPT_MODEL *)
structure OptModel :> OPT_MODEL =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense
  datatype var_kind = datatype OptMilp.var_kind

  datatype problem_class =
      ClassLp
    | ClassQp
    | ClassQcqp
    | ClassSocp
    | ClassSdp
    | ClassBmiSdp
    | ClassNlp
    | ClassMilp
    | ClassMiqp
    | ClassMinlp

  datatype option_val =
      OptInt of int
    | OptReal of real
    | OptBool of bool
    | OptString of string

  datatype soc_kind =
      StandardSoc
    | RotatedSoc

  type lin_con = {
    name : string,
    coeffs : (int * real) list,
    lower : real,
    upper : real
  }

  type quad_con = {
    name : string,
    q : SparseMat.f64,
    lin : (int * real) list,
    lower : real,
    upper : real
  }

  type soc_con = {
    name : string,
    kind : soc_kind,
    a : SparseMat.f64,
    b : RealVector.vector
  }

  type sdp_con = {
    name : string,
    dim : int,
    f0 : Tensor.f64,
    fi : (int * Tensor.f64) list,
    bij : (int * int * Tensor.f64) list
  }

  type nonlin_obj = {
    eval : RealVector.vector -> real,
    grad : (RealVector.vector -> RealVector.vector) option,
    hess : (RealVector.vector -> SparseMat.f64) option
  }

  type nonlin_con = {
    name : string,
    dim : int,
    lower : RealVector.vector,
    upper : RealVector.vector,
    eval : RealVector.vector -> RealVector.vector,
    jac : (RealVector.vector -> SparseMat.f64) option,
    jacPattern : (int * int) list option
  }

  type summary = {
    name : string,
    sense : sense,
    numVars : int,
    numIntVars : int,
    numBinVars : int,
    numLinCons : int,
    numQuadCons : int,
    numSocCons : int,
    numSdpCons : int,
    hasQuadObj : bool,
    hasNonlinObj : bool,
    numNonlinCons : int,
    problemClass : problem_class
  }

  type model_view = {
    name : string,
    sense : sense,
    objOffset : real,
    varNames : string vector,
    varLower : RealVector.vector,
    varUpper : RealVector.vector,
    varKinds : var_kind vector,
    linObj : RealVector.vector,
    quadObj : SparseMat.f64 option,
    linCons : lin_con vector,
    quadCons : quad_con vector,
    socCons : soc_con vector,
    sdpCons : sdp_con vector,
    nonlinObj : nonlin_obj option,
    nonlinCons : nonlin_con vector,
    options : (string * option_val) list,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    problemClass : problem_class,
    objVal : real,
    x : RealVector.vector,
    yLin : RealVector.vector,
    zVars : RealVector.vector,
    sdpPrimals : Tensor.f64 list,
    sdpDuals : Tensor.f64 list,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    iterations : int
  }

  type indicator_con = {
    name : string,
    indicatorVar : int,
    activateOnZero : bool,
    coeffs : (int * real) list,
    lower : real,
    upper : real
  }

  type sos_con = {
    name : string,
    vars : int vector,
    weights : real vector
  }

  type aux_objective = {
    name : string,
    priority : int,
    sense : sense,
    coeffs : (int * real) list,
    offset : real,
    absTol : real,
    relTol : real
  }

  datatype model_edit =
      UpdateVarBounds of {idx : int, lower : real, upper : real}
    | UpdateVarKind of {idx : int, kind : var_kind}
    | UpdateLinObjCoeff of {idx : int, coeff : real}
    | UpdateLinConBounds of {conIdx : int, lower : real, upper : real}
    | UpdateLinConCoeff of {conIdx : int, varIdx : int, coeff : real}
    | AddVarsEdit of {
        count : int,
        names : string list option,
        lower : real,
        upper : real,
        kind : var_kind
      }
    | AddLinConEdit of lin_con
    | DeleteVar of int
    | DeleteLinCon of int

  type warm_hint = {
    primal : RealVector.vector option,
    basis : OptLp.warm_basis option
  }

  datatype callback_event = datatype OptMilp.callback_event
  datatype callback_action = datatype OptMilp.callback_action

  type backend_args = {
    x0 : RealVector.vector option,
    callback : (callback_event -> callback_action) option
  }

  (* Pure immutable internal representation (lists stored in reverse insertion order for O(1) append) *)
  type t = {
    name : string,
    sense : sense,
    objOffset : real,
    numVars : int,
    varNamesRev : string list,
    varLowerRev : real list,
    varUpperRev : real list,
    varKindsRev : var_kind list,
    linObjRev : real list,
    quadObj : SparseMat.f64 option,
    linConsRev : lin_con list,
    numLinCons : int,
    quadConsRev : quad_con list,
    numQuadCons : int,
    socConsRev : soc_con list,
    numSocCons : int,
    sdpConsRev : sdp_con list,
    numSdpCons : int,
    nonlinObj : nonlin_obj option,
    nonlinConsRev : nonlin_con list,
    numNonlinCons : int,
    indicatorConsRev : indicator_con list,
    numIndicatorCons : int,
    sos1ConsRev : sos_con list,
    numSos1Cons : int,
    sos2ConsRev : sos_con list,
    numSos2Cons : int,
    auxObjsRev : aux_objective list,
    deletedVars : IntSet.set,
    deletedLinCons : IntSet.set,
    warmHintOpt : warm_hint option,
    options : option_val StringMap.map,
    limits : OptLimits.t
  }

  type backend = {
    name : string,
    solve : t * backend_args -> solution
  }

  fun totalCons (m : t) : int =
    #numLinCons m + #numQuadCons m + #numSocCons m + #numSdpCons m + #numNonlinCons m
    + #numIndicatorCons m + #numSos1Cons m + #numSos2Cons m

  fun empty () : t = {
    name = "unnamed",
    sense = Minimize,
    objOffset = 0.0,
    numVars = 0,
    varNamesRev = [],
    varLowerRev = [],
    varUpperRev = [],
    varKindsRev = [],
    linObjRev = [],
    quadObj = NONE,
    linConsRev = [],
    numLinCons = 0,
    quadConsRev = [],
    numQuadCons = 0,
    socConsRev = [],
    numSocCons = 0,
    sdpConsRev = [],
    numSdpCons = 0,
    nonlinObj = NONE,
    nonlinConsRev = [],
    numNonlinCons = 0,
    indicatorConsRev = [],
    numIndicatorCons = 0,
    sos1ConsRev = [],
    numSos1Cons = 0,
    sos2ConsRev = [],
    numSos2Cons = 0,
    auxObjsRev = [],
    deletedVars = IntSet.empty,
    deletedLinCons = IntSet.empty,
    warmHintOpt = NONE,
    options = StringMap.empty,
    limits = L.default
  }

  fun withName (name : string, m : t) : t = {
    name = name, sense = #sense m, objOffset = #objOffset m,
    numVars = #numVars m, varNamesRev = #varNamesRev m,
    varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
    varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
    quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
    quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
    socConsRev = #socConsRev m, numSocCons = #numSocCons m,
    sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
    nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
    numNonlinCons = #numNonlinCons m,
    indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
    sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
    sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
    auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
    deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
    options = #options m, limits = #limits m
  }

  fun withLimits (lim : L.t, m : t) : t =
    let
      val () = L.validate lim
      val () =
        if #numVars m > #maxVars lim then E.fail (E.LimitExceeded, "model variables exceed maxVars")
        else if totalCons m > #maxCons lim then E.fail (E.LimitExceeded, "model constraints exceed maxCons")
        else ()
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = #numVars m, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = lim}
    end

  fun setSense (s : sense, m : t) : t = {
    name = #name m, sense = s, objOffset = #objOffset m,
    numVars = #numVars m, varNamesRev = #varNamesRev m,
    varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
    varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
    quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
    quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
    socConsRev = #socConsRev m, numSocCons = #numSocCons m,
    sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
    nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
    numNonlinCons = #numNonlinCons m,
    indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
    sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
    sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
    auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
    deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
    options = #options m, limits = #limits m
  }

  fun addVars ({count, names, lower, upper, kind} : {
        count : int, names : string list option, lower : real, upper : real, kind : var_kind
      }) (m : t) : t =
    let
      val () =
        if count < 0 then E.fail (E.InvalidModel, "addVars count must be non-negative")
        else if #numVars m + count > #maxVars (#limits m) then
          E.fail (E.LimitExceeded, "adding variables exceeds maxVars")
        else ()
      val () = C.checkBoundPair ("addVars", lower, upper)
      val (loEff, hiEff) =
        case kind of
          Binary => (Real.max (0.0, lower), Real.min (1.0, upper))
        | _ => (lower, upper)
      val baseIdx = #numVars m
      val newNames =
        case names of
          NONE => List.tabulate (count, fn k => "x" ^ Int.toString (baseIdx + k))
        | SOME ns =>
            if List.length ns <> count then
              E.fail (E.ShapeMismatch, "addVars names length must equal count")
            else ns
      fun prependN (n, v, acc) = if n <= 0 then acc else prependN (n - 1, v, v :: acc)
      val namesRev = List.foldl (op ::) (#varNamesRev m) newNames
      val loRev = prependN (count, loEff, #varLowerRev m)
      val hiRev = prependN (count, hiEff, #varUpperRev m)
      val kindRev = prependN (count, kind, #varKindsRev m)
      val objRev = prependN (count, 0.0, #linObjRev m)
      val defVal = C.clamp (loEff, hiEff, 0.0)
      val defStatus =
        if Real.isFinite loEff andalso Real.isFinite hiEff andalso Real.abs (hiEff - loEff) <= 1.0e~12 then OptLp.Fixed
        else if Real.isFinite loEff then OptLp.AtLower
        else if Real.isFinite hiEff then OptLp.AtUpper
        else OptLp.FreeSuperbasic
      val warmOpt' =
        case #warmHintOpt m of
          NONE => NONE
        | SOME {primal, basis} =>
            let
              val p' = Option.map (fn v =>
                RealVector.tabulate (baseIdx + count, fn j =>
                  if j < baseIdx then RealVector.sub (v, j) else defVal)) primal
              val b' = Option.map (fn {colStatus, rowStatus} =>
                {colStatus = Vector.tabulate (baseIdx + count, fn j =>
                   if j < baseIdx then Vector.sub (colStatus, j) else defStatus),
                 rowStatus = rowStatus}) basis
            in SOME {primal = p', basis = b'} end
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = baseIdx + count, varNamesRev = namesRev,
       varLowerRev = loRev, varUpperRev = hiRev,
       varKindsRev = kindRev, linObjRev = objRev,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = warmOpt',
       options = #options m, limits = #limits m}
    end

  fun updateRevIdx (n : int, idx : int, newVal : 'a, revList : 'a list) : 'a list =
    let
      val revPos = n - 1 - idx
      fun go ([], _) = []
        | go (x :: xs, k) = if k = 0 then newVal :: xs else x :: go (xs, k - 1)
    in
      go (revList, revPos)
    end

  fun nthRevIdx (n : int, idx : int, revList : 'a list) : 'a =
    List.nth (revList, n - 1 - idx)

  fun setBounds ({idx, lower, upper} : {idx : int, lower : real, upper : real}) (m : t) : t =
    let
      val n = #numVars m
      val () =
        if idx < 0 orelse idx >= n then E.fail (E.ShapeMismatch, "setBounds variable index out of range")
        else C.checkBoundPair ("var[" ^ Int.toString idx ^ "]", lower, upper)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = updateRevIdx (n, idx, lower, #varLowerRev m),
       varUpperRev = updateRevIdx (n, idx, upper, #varUpperRev m),
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun setAllBounds ({lower, upper} : {lower : RealVector.vector, upper : RealVector.vector}) (m : t) : t =
    let
      val n = #numVars m
      val () = C.checkBoundVecs ("var", lower, upper, n)
      fun toRev v =
        let fun go (i, acc) = if i >= n then acc else go (i + 1, RealVector.sub (v, i) :: acc)
        in go (0, []) end
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = toRev lower, varUpperRev = toRev upper,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun setVarKind ({idx, kind} : {idx : int, kind : var_kind}) (m : t) : t =
    let
      val n = #numVars m
      val () =
        if idx < 0 orelse idx >= n then E.fail (E.ShapeMismatch, "setVarKind variable index out of range")
        else ()
      val loVec = RealVector.fromList (List.rev (#varLowerRev m))
      val hiVec = RealVector.fromList (List.rev (#varUpperRev m))
      val (loRev', hiRev') =
        case kind of
          Binary =>
            (updateRevIdx (n, idx, Real.max (0.0, RealVector.sub (loVec, idx)), #varLowerRev m),
             updateRevIdx (n, idx, Real.min (1.0, RealVector.sub (hiVec, idx)), #varUpperRev m))
        | _ => (#varLowerRev m, #varUpperRev m)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = loRev', varUpperRev = hiRev',
       varKindsRev = updateRevIdx (n, idx, kind, #varKindsRev m),
       linObjRev = #linObjRev m, quadObj = #quadObj m,
       linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun setLinObj ({coeffs, offset} : {coeffs : RealVector.vector, offset : real}) (m : t) : t =
    let
      val n = #numVars m
      val () =
        if RealVector.length coeffs <> n then
          E.fail (E.ShapeMismatch, "setLinObj coeffs length must equal numVars")
        else (C.checkFiniteVec ("linObj", coeffs); C.checkFinite ("objOffset", offset))
      fun toRev (i, acc) =
        if i >= n then acc
        else
          let val cv = if IntSet.member (#deletedVars m, i) then 0.0 else RealVector.sub (coeffs, i)
          in toRev (i + 1, cv :: acc) end
    in
      {name = #name m, sense = #sense m, objOffset = offset,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = toRev (0, []),
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun setLinObjSparse ({coeffs, offset} : {coeffs : (int * real) list, offset : real}) (m : t) : t =
    let
      val n = #numVars m
      val () = C.checkFinite ("objOffset", offset)
      val arr = RealArray.array (n, 0.0)
      val () = List.app (fn (j, v) =>
        if j < 0 orelse j >= n then E.fail (E.ShapeMismatch, "setLinObjSparse index out of bounds")
        else (C.checkFinite ("linObj coeff", v); RealArray.update (arr, j, RealArray.sub (arr, j) + v))) coeffs
    in
      setLinObj {coeffs = RealArray.vector arr, offset = offset} m
    end

  fun setQuadObj (q : SparseMat.f64) (m : t) : t =
    let
      val n = #numVars m
      val (r, c) = SparseMat.shape q
      val () =
        if r <> n orelse c <> n then E.fail (E.ShapeMismatch, "quadObj must have shape [n, n]")
        else if SparseMat.nnz q > #maxNnz (#limits m) then E.fail (E.LimitExceeded, "quadObj nnz exceeds maxNnz")
        else C.checkFiniteSparse ("quadObj", q)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = SOME (C.symmetrizeSparse q), linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun checkSparseTerms (label : string, n : int, terms : (int * real) list) : unit =
    List.app (fn (j, v) =>
      if j < 0 orelse j >= n then E.fail (E.ShapeMismatch, label ^ " variable index out of range")
      else C.checkFinite (label ^ " coeff", v)) terms

  fun addLinCon (con : lin_con) (m : t) : t =
    let
      val n = #numVars m
      val oldM = #numLinCons m
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else (C.checkBoundPair ("linCon " ^ #name con, #lower con, #upper con);
              checkSparseTerms ("linCon " ^ #name con, n, #coeffs con))
      val warmOpt' =
        case #warmHintOpt m of
          NONE => NONE
        | SOME {primal, basis} =>
            let
              val b' = Option.map (fn {colStatus, rowStatus} =>
                {colStatus = colStatus,
                 rowStatus = Vector.tabulate (oldM + 1, fn i =>
                   if i < oldM then Vector.sub (rowStatus, i) else OptLp.Basic)}) basis
            in SOME {primal = primal, basis = b'} end
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = con :: #linConsRev m, numLinCons = oldM + 1,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = warmOpt',
       options = #options m, limits = #limits m}
    end

  fun addQuadCon (con : quad_con) (m : t) : t =
    let
      val n = #numVars m
      val (r, c) = SparseMat.shape (#q con)
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else if r <> n orelse c <> n then E.fail (E.ShapeMismatch, "quadCon Q must have shape [n, n]")
        else (C.checkFiniteSparse ("quadCon Q", #q con);
              C.checkBoundPair ("quadCon " ^ #name con, #lower con, #upper con);
              checkSparseTerms ("quadCon " ^ #name con, n, #lin con))
      val conSym = {name = #name con, q = C.symmetrizeSparse (#q con),
                    lin = #lin con, lower = #lower con, upper = #upper con}
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = conSym :: #quadConsRev m, numQuadCons = #numQuadCons m + 1,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun addSocCon (con : soc_con) (m : t) : t =
    let
      val n = #numVars m
      val (k, cols) = SparseMat.shape (#a con)
      val minK = case #kind con of StandardSoc => 2 | RotatedSoc => 3
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else if cols <> n then E.fail (E.ShapeMismatch, "socCon A cols must equal numVars")
        else if k < minK then E.fail (E.InvalidModel, "socCon cone dimension too small")
        else if RealVector.length (#b con) <> k then E.fail (E.ShapeMismatch, "socCon b length must equal rows(A)")
        else (C.checkFiniteSparse ("socCon A", #a con); C.checkFiniteVec ("socCon b", #b con))
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = con :: #socConsRev m, numSocCons = #numSocCons m + 1,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun addSdpCon (con : sdp_con) (m : t) : t =
    let
      val n = #numVars m
      val d = #dim con
      val lim = #limits m
      fun chkMat (label, t) =
        case Tensor.shape t of
          [r, c] =>
            if r <> d orelse c <> d then E.fail (E.ShapeMismatch, label ^ " must have shape [dim, dim]")
            else C.checkFiniteTensor (label, t)
        | _ => E.fail (E.ShapeMismatch, label ^ " must be 2-D tensor")
      val () =
        if totalCons m + 1 > #maxCons lim then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else if d <= 0 then E.fail (E.InvalidModel, "sdpCon dim must be positive")
        else if d > #maxSdpDim lim then E.fail (E.LimitExceeded, "sdpCon dim exceeds maxSdpDim")
        else ()
      val () = chkMat ("sdpCon F0", #f0 con)
      val () = List.app (fn (i, t) =>
        if i < 0 orelse i >= n then E.fail (E.ShapeMismatch, "sdpCon Fi var index out of range")
        else chkMat ("sdpCon Fi", t)) (#fi con)
      val () = List.app (fn (i, j, t) =>
        if i < 0 orelse i >= n orelse j < 0 orelse j >= n then
          E.fail (E.ShapeMismatch, "sdpCon Bij var index out of range")
        else chkMat ("sdpCon Bij", t)) (#bij con)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = con :: #sdpConsRev m, numSdpCons = #numSdpCons m + 1,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = lim}
    end

  fun setNonlinObj (obj : nonlin_obj) (m : t) : t = {
    name = #name m, sense = #sense m, objOffset = #objOffset m,
    numVars = #numVars m, varNamesRev = #varNamesRev m,
    varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
    varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
    quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
    quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
    socConsRev = #socConsRev m, numSocCons = #numSocCons m,
    sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
    nonlinObj = SOME obj, nonlinConsRev = #nonlinConsRev m,
    numNonlinCons = #numNonlinCons m,
    indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
    sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
    sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
    auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
    deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
    options = #options m, limits = #limits m
  }

  fun addNonlinCon (con : nonlin_con) (m : t) : t =
    let
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else if #dim con <= 0 then E.fail (E.InvalidModel, "nonlinCon dim must be positive")
        else C.checkBoundVecs ("nonlinCon " ^ #name con, #lower con, #upper con, #dim con)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = #numVars m, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = con :: #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m + 1,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  val setNonlinCon = addNonlinCon

  fun addIndicatorCon (con : indicator_con) (m : t) : t =
    let
      val n = #numVars m
      val z = #indicatorVar con
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else if z < 0 orelse z >= n then
          E.fail (E.ShapeMismatch, "indicatorCon " ^ #name con ^ " indicatorVar out of range")
        else (C.checkBoundPair ("indicatorCon " ^ #name con, #lower con, #upper con);
              checkSparseTerms ("indicatorCon " ^ #name con, n, #coeffs con))
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = con :: #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m + 1,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun indicatorCons (m : t) : indicator_con vector =
    Vector.fromList (List.rev (#indicatorConsRev m))

  fun validateSosCon (label : string, n : int, con : sos_con) : unit =
    let
      val k = Vector.length (#vars con)
      val kw = Vector.length (#weights con)
      val () =
        if kw <> 0 andalso kw <> k then
          E.fail (E.ShapeMismatch, label ^ " " ^ #name con ^ " weights length must be 0 or match vars length")
        else ()
      val () = Vector.app (fn j =>
        if j < 0 orelse j >= n then E.fail (E.ShapeMismatch, label ^ " " ^ #name con ^ " variable index out of range")
        else ()) (#vars con)
      val () =
        if kw > 0 then
          let
            val wList = Vector.foldr (op ::) [] (#weights con)
            val () = List.app (fn w => C.checkFinite (label ^ " weight", w)) wList
            val sorted = ListSort.sort Real.compare wList
            fun chk [] = ()
              | chk [_] = ()
              | chk (a :: (rest as b :: _)) =
                  if Real.<= (b, a) then E.fail (E.InvalidModel, label ^ " " ^ #name con ^ " weights must be distinct")
                  else chk rest
          in chk sorted end
        else ()
    in () end

  fun addSos1Con (con : sos_con) (m : t) : t =
    let
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else validateSosCon ("sos1Con", #numVars m, con)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = #numVars m, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = con :: #sos1ConsRev m, numSos1Cons = #numSos1Cons m + 1,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun addSos2Con (con : sos_con) (m : t) : t =
    let
      val () =
        if totalCons m + 1 > #maxCons (#limits m) then E.fail (E.LimitExceeded, "constraints exceed maxCons")
        else validateSosCon ("sos2Con", #numVars m, con)
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = #numVars m, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = con :: #sos2ConsRev m, numSos2Cons = #numSos2Cons m + 1,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun sos1Cons (m : t) : sos_con vector =
    Vector.fromList (List.rev (#sos1ConsRev m))

  fun sos2Cons (m : t) : sos_con vector =
    Vector.fromList (List.rev (#sos2ConsRev m))

  fun addAuxObjective (obj : aux_objective) (m : t) : t =
    let
      val () =
        if #priority obj < 0 then E.fail (E.InvalidModel, "auxObjective priority must be non-negative")
        else (C.checkFinite ("auxObjective offset", #offset obj);
              C.checkFinite ("auxObjective absTol", #absTol obj);
              C.checkFinite ("auxObjective relTol", #relTol obj);
              if #absTol obj < 0.0 orelse #relTol obj < 0.0 then
                E.fail (E.InvalidModel, "auxObjective tolerances must be non-negative")
              else checkSparseTerms ("auxObjective " ^ #name obj, #numVars m, #coeffs obj))
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = #numVars m, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = obj :: #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
       options = #options m, limits = #limits m}
    end

  fun auxObjectives (m : t) : aux_objective vector =
    Vector.fromList (List.rev (#auxObjsRev m))

  fun setWarmHint (hint : warm_hint) (m : t) : t =
    let
      val n = #numVars m
      val mLin = #numLinCons m
      val () =
        case #primal hint of
          NONE => ()
        | SOME v =>
            if RealVector.length v <> n then
              E.fail (E.ShapeMismatch, "warmHint primal length must equal numVars")
            else C.checkFiniteVec ("warmHint primal", v)
      val () =
        case #basis hint of
          NONE => ()
        | SOME {colStatus, rowStatus} =>
            if Vector.length colStatus <> n then
              E.fail (E.ShapeMismatch, "warmHint basis colStatus length must equal numVars")
            else if Vector.length rowStatus <> mLin then
              E.fail (E.ShapeMismatch, "warmHint basis rowStatus length must equal numLinCons")
            else ()
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = n, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = mLin,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = SOME hint,
       options = #options m, limits = #limits m}
    end

  fun warmHint (m : t) : warm_hint option = #warmHintOpt m

  fun applyOneEdit (edit : model_edit, m : t) : t =
    case edit of
      UpdateVarBounds {idx, lower, upper} =>
        if idx < 0 orelse idx >= #numVars m then
          E.fail (E.ShapeMismatch, "UpdateVarBounds variable index out of range")
        else if IntSet.member (#deletedVars m, idx) then
          E.fail (E.InvalidModel, "UpdateVarBounds cannot modify deleted variable")
        else setBounds {idx = idx, lower = lower, upper = upper} m
    | UpdateVarKind {idx, kind} =>
        if idx < 0 orelse idx >= #numVars m then
          E.fail (E.ShapeMismatch, "UpdateVarKind variable index out of range")
        else if IntSet.member (#deletedVars m, idx) then
          E.fail (E.InvalidModel, "UpdateVarKind cannot modify deleted variable")
        else setVarKind {idx = idx, kind = kind} m
    | UpdateLinObjCoeff {idx, coeff} =>
        let
          val n = #numVars m
          val () =
            if idx < 0 orelse idx >= n then
              E.fail (E.ShapeMismatch, "UpdateLinObjCoeff variable index out of range")
            else if IntSet.member (#deletedVars m, idx) then
              E.fail (E.InvalidModel, "UpdateLinObjCoeff cannot modify deleted variable")
            else C.checkFinite ("UpdateLinObjCoeff", coeff)
        in
          {name = #name m, sense = #sense m, objOffset = #objOffset m,
           numVars = n, varNamesRev = #varNamesRev m,
           varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
           varKindsRev = #varKindsRev m,
           linObjRev = updateRevIdx (n, idx, coeff, #linObjRev m),
           quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
           quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
           socConsRev = #socConsRev m, numSocCons = #numSocCons m,
           sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
           nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
           numNonlinCons = #numNonlinCons m,
           indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
           sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
           sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
           auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
           deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
           options = #options m, limits = #limits m}
        end
    | UpdateLinConBounds {conIdx, lower, upper} =>
        let
          val mc = #numLinCons m
          val () =
            if conIdx < 0 orelse conIdx >= mc then
              E.fail (E.ShapeMismatch, "UpdateLinConBounds constraint index out of range")
            else if IntSet.member (#deletedLinCons m, conIdx) then
              E.fail (E.InvalidModel, "UpdateLinConBounds cannot modify deleted linear constraint")
            else C.checkBoundPair ("UpdateLinConBounds", lower, upper)
          val oldCon = nthRevIdx (mc, conIdx, #linConsRev m)
          val newCon = {name = #name oldCon, coeffs = #coeffs oldCon, lower = lower, upper = upper}
        in
          {name = #name m, sense = #sense m, objOffset = #objOffset m,
           numVars = #numVars m, varNamesRev = #varNamesRev m,
           varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
           varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
           quadObj = #quadObj m,
           linConsRev = updateRevIdx (mc, conIdx, newCon, #linConsRev m),
           numLinCons = mc,
           quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
           socConsRev = #socConsRev m, numSocCons = #numSocCons m,
           sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
           nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
           numNonlinCons = #numNonlinCons m,
           indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
           sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
           sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
           auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
           deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
           options = #options m, limits = #limits m}
        end
    | UpdateLinConCoeff {conIdx, varIdx, coeff} =>
        let
          val mc = #numLinCons m
          val n = #numVars m
          val () =
            if conIdx < 0 orelse conIdx >= mc then
              E.fail (E.ShapeMismatch, "UpdateLinConCoeff constraint index out of range")
            else if IntSet.member (#deletedLinCons m, conIdx) then
              E.fail (E.InvalidModel, "UpdateLinConCoeff cannot modify deleted linear constraint")
            else if varIdx < 0 orelse varIdx >= n then
              E.fail (E.ShapeMismatch, "UpdateLinConCoeff variable index out of range")
            else if IntSet.member (#deletedVars m, varIdx) then
              E.fail (E.InvalidModel, "UpdateLinConCoeff cannot reference deleted variable")
            else C.checkFinite ("UpdateLinConCoeff", coeff)
          val oldCon = nthRevIdx (mc, conIdx, #linConsRev m)
          val stripped = List.filter (fn (j, _) => j <> varIdx) (#coeffs oldCon)
          val newCoeffs = if Real.!= (coeff, 0.0) then (varIdx, coeff) :: stripped else stripped
          val newCon = {name = #name oldCon, coeffs = newCoeffs, lower = #lower oldCon, upper = #upper oldCon}
        in
          {name = #name m, sense = #sense m, objOffset = #objOffset m,
           numVars = n, varNamesRev = #varNamesRev m,
           varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
           varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
           quadObj = #quadObj m,
           linConsRev = updateRevIdx (mc, conIdx, newCon, #linConsRev m),
           numLinCons = mc,
           quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
           socConsRev = #socConsRev m, numSocCons = #numSocCons m,
           sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
           nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
           numNonlinCons = #numNonlinCons m,
           indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
           sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
           sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
           auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
           deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
           options = #options m, limits = #limits m}
        end
    | AddVarsEdit spec => addVars spec m
    | AddLinConEdit con => addLinCon con m
    | DeleteVar idx =>
        let
          val n = #numVars m
          val () =
            if idx < 0 orelse idx >= n then
              E.fail (E.ShapeMismatch, "DeleteVar variable index out of range")
            else ()
          val warmOpt' =
            case #warmHintOpt m of
              NONE => NONE
            | SOME {primal, basis} =>
                let
                  val p' = Option.map (fn v =>
                    RealVector.tabulate (n, fn j => if j = idx then 0.0 else RealVector.sub (v, j))) primal
                in SOME {primal = p', basis = basis} end
        in
          {name = #name m, sense = #sense m, objOffset = #objOffset m,
           numVars = n, varNamesRev = #varNamesRev m,
           varLowerRev = updateRevIdx (n, idx, 0.0, #varLowerRev m),
           varUpperRev = updateRevIdx (n, idx, 0.0, #varUpperRev m),
           varKindsRev = updateRevIdx (n, idx, Continuous, #varKindsRev m),
           linObjRev = updateRevIdx (n, idx, 0.0, #linObjRev m),
           quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
           quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
           socConsRev = #socConsRev m, numSocCons = #numSocCons m,
           sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
           nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
           numNonlinCons = #numNonlinCons m,
           indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
           sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
           sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
           auxObjsRev = #auxObjsRev m,
           deletedVars = IntSet.add (#deletedVars m, idx),
           deletedLinCons = #deletedLinCons m, warmHintOpt = warmOpt',
           options = #options m, limits = #limits m}
        end
    | DeleteLinCon conIdx =>
        let
          val mc = #numLinCons m
          val () =
            if conIdx < 0 orelse conIdx >= mc then
              E.fail (E.ShapeMismatch, "DeleteLinCon constraint index out of range")
            else ()
          val oldCon = nthRevIdx (mc, conIdx, #linConsRev m)
          val vacuous = {name = #name oldCon, coeffs = [], lower = Real.negInf, upper = Real.posInf}
          val warmOpt' =
            case #warmHintOpt m of
              NONE => NONE
            | SOME {primal, basis} =>
                let
                  val b' =
                    case basis of
                      NONE => NONE
                    | SOME b =>
                        if Vector.sub (#rowStatus b, conIdx) = OptLp.Basic then SOME b
                        else NONE
                in SOME {primal = primal, basis = b'} end
        in
          {name = #name m, sense = #sense m, objOffset = #objOffset m,
           numVars = #numVars m, varNamesRev = #varNamesRev m,
           varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
           varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
           quadObj = #quadObj m,
           linConsRev = updateRevIdx (mc, conIdx, vacuous, #linConsRev m),
           numLinCons = mc,
           quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
           socConsRev = #socConsRev m, numSocCons = #numSocCons m,
           sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
           nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
           numNonlinCons = #numNonlinCons m,
           indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
           sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
           sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
           auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
           deletedLinCons = IntSet.add (#deletedLinCons m, conIdx),
           warmHintOpt = warmOpt',
           options = #options m, limits = #limits m}
        end

  fun applyEdits (edits : model_edit list) (m : t) : t =
    List.foldl applyOneEdit m edits

  fun setOption (k : string, v : option_val) (m : t) : t = {
    name = #name m, sense = #sense m, objOffset = #objOffset m,
    numVars = #numVars m, varNamesRev = #varNamesRev m,
    varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
    varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
    quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
    quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
    socConsRev = #socConsRev m, numSocCons = #numSocCons m,
    sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
    nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
    numNonlinCons = #numNonlinCons m,
    indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
    sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
    sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
    auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
    deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
    options = StringMap.insert (#options m, k, v),
    limits = #limits m
  }

  fun getOption (k : string, m : t) : option_val option =
    StringMap.find (#options m, k)

  fun classToString cls =
    case cls of
      ClassLp => "LP"
    | ClassQp => "QP"
    | ClassQcqp => "QCQP"
    | ClassSocp => "SOCP"
    | ClassSdp => "SDP"
    | ClassBmiSdp => "BMI-SDP"
    | ClassNlp => "NLP"
    | ClassMilp => "MILP"
    | ClassMiqp => "MIQP"
    | ClassMinlp => "MINLP"

  (* Separate active indicator constraints from deleted-indicator constraints:
     if an indicator variable was deleted, it is fixed to 0, so activateOnZero=true
     becomes an unconditional linear constraint and activateOnZero=false is vacuous. *)
  fun splitIndicators (m : t) : lin_con list * indicator_con list =
    let
      val del = #deletedVars m
      fun go ([], linAcc, indAcc) = (List.rev linAcc, List.rev indAcc)
        | go (ic :: rest, linAcc, indAcc) =
            if IntSet.member (del, #indicatorVar ic) then
              if #activateOnZero ic then
                let val lc : lin_con = {
                      name = #name ic, coeffs = #coeffs ic,
                      lower = #lower ic, upper = #upper ic
                    }
                in go (rest, lc :: linAcc, indAcc) end
              else go (rest, linAcc, indAcc)
            else go (rest, linAcc, ic :: indAcc)
    in
      go (List.rev (#indicatorConsRev m), [], [])
    end

  fun classify (m : t) : problem_class =
    let
      val (_, activeInds) = splitIndicators m
      val hasDiscrete =
        List.exists (fn k => k <> Continuous) (#varKindsRev m) orelse
        not (List.null activeInds) orelse
        #numSos1Cons m > 0 orelse
        #numSos2Cons m > 0
      val hasNonlin = isSome (#nonlinObj m) orelse #numNonlinCons m > 0
      val hasSdp = #numSdpCons m > 0
      val hasBmi = List.exists (fn sc => not (List.null (#bij sc))) (#sdpConsRev m)
      val hasSoc = #numSocCons m > 0
      val hasQuadC = #numQuadCons m > 0
      val hasQuadO = isSome (#quadObj m)
    in
      if hasDiscrete then
        if hasNonlin orelse hasSdp then ClassMinlp
        else if hasQuadO orelse hasQuadC orelse hasSoc then ClassMiqp
        else ClassMilp
      else if hasNonlin then ClassNlp
      else if hasBmi then ClassBmiSdp
      else if hasSdp then ClassSdp
      else if hasSoc then ClassSocp
      else if hasQuadC then ClassQcqp
      else if hasQuadO then ClassQp
      else ClassLp
    end

  fun summary (m : t) : summary =
    let
      val (nInt, nBin) = List.foldl (fn (k, (ni, nb)) =>
        case k of Integer => (ni + 1, nb) | Binary => (ni, nb + 1) | Continuous => (ni, nb))
        (0, 0) (#varKindsRev m)
    in
      {name = #name m,
       sense = #sense m,
       numVars = #numVars m,
       numIntVars = nInt,
       numBinVars = nBin,
       numLinCons = #numLinCons m,
       numQuadCons = #numQuadCons m,
       numSocCons = #numSocCons m,
       numSdpCons = #numSdpCons m,
       hasQuadObj = isSome (#quadObj m),
       hasNonlinObj = isSome (#nonlinObj m),
       numNonlinCons = #numNonlinCons m,
       problemClass = classify m}
    end

  fun inspect (m : t) : model_view = {
    name = #name m,
    sense = #sense m,
    objOffset = #objOffset m,
    varNames = Vector.fromList (List.rev (#varNamesRev m)),
    varLower = RealVector.fromList (List.rev (#varLowerRev m)),
    varUpper = RealVector.fromList (List.rev (#varUpperRev m)),
    varKinds = Vector.fromList (List.rev (#varKindsRev m)),
    linObj = RealVector.fromList (List.rev (#linObjRev m)),
    quadObj = #quadObj m,
    linCons = Vector.fromList (List.rev (#linConsRev m)),
    quadCons = Vector.fromList (List.rev (#quadConsRev m)),
    socCons = Vector.fromList (List.rev (#socConsRev m)),
    sdpCons = Vector.fromList (List.rev (#sdpConsRev m)),
    nonlinObj = #nonlinObj m,
    nonlinCons = Vector.fromList (List.rev (#nonlinConsRev m)),
    options = StringMap.toList (#options m),
    limits = #limits m
  }

  (* Helpers to read model options *)
  fun getRealOpt (m : t, key : string, def : real) : real =
    case getOption (key, m) of SOME (OptReal r) => r | _ => def

  fun getIntOpt (m : t, key : string, def : int) : int =
    case getOption (key, m) of SOME (OptInt k) => k | _ => def

  fun getBoolOpt (m : t, key : string, def : bool) : bool =
    case getOption (key, m) of SOME (OptBool b) => b | _ => def

  fun getStringOpt (m : t, key : string, def : string) : string =
    case getOption (key, m) of SOME (OptString s) => s | _ => def

  fun buildLinMatrix (n : int, linCons : lin_con vector)
      : SparseMat.f64 * RealVector.vector * RealVector.vector =
    let
      val m = Vector.length linCons
      val trips = ref ([] : (int * int * real) list)
      val rLo = RealVector.tabulate (m, fn i => #lower (Vector.sub (linCons, i)))
      val rHi = RealVector.tabulate (m, fn i => #upper (Vector.sub (linCons, i)))
      val () = Vector.appi (fn (i, con) =>
        List.app (fn (j, v) =>
          if Real.abs v > 0.0 then trips := (i, j, v) :: !trips else ()) (#coeffs con)) linCons
      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = !trips}
    in
      (aMat, rLo, rHi)
    end

  fun solveConic (m : t) : solution =
    let
      val cls = classify m
      val v = inspect m
      val n = #numVars m
      val lim = #limits m
      val tolFeas = getRealOpt (m, "tolFeas", getRealOpt (m, "tol", 1.0e~8))
      val tolOpt = getRealOpt (m, "tolOpt", tolFeas)
      val tolGap = getRealOpt (m, "tolGap", tolFeas)
      val maxIter = getIntOpt (m, "maxIter", 2000)
      val (promotedLinCons, _) = splitIndicators m
      val effLinCons =
        if List.null promotedLinCons then #linCons v
        else Vector.concat [#linCons v, Vector.fromList promotedLinCons]
      val (aLin, rLo, rHi) = buildLinMatrix (n, effLinCons)
      val mLin = Vector.length (#linCons v)
      val nExtraLin = List.length promotedLinCons
    in
      case cls of
        ClassLp =>
          let
            val rawBasisOpt =
              case #warmHintOpt m of
                SOME {basis = b, ...} => b
              | NONE => NONE
            val basisOpt =
              case rawBasisOpt of
                NONE => NONE
              | SOME {colStatus, rowStatus} =>
                  if nExtraLin = 0 then SOME {colStatus = colStatus, rowStatus = rowStatus}
                  else
                    SOME {
                      colStatus = colStatus,
                      rowStatus = Vector.tabulate (mLin + nExtraLin, fn i =>
                        if i < mLin then Vector.sub (rowStatus, i) else OptLp.Basic)
                    }
            val mth =
              case getStringOpt (m, "method", "auto") of
                "simplex" => OptLp.DualSimplex
              | "primal_simplex" => OptLp.PrimalSimplex
              | "sifting" => OptLp.Sifting
              | "ipm" => OptLp.Ipm
              | _ => if isSome basisOpt then OptLp.DualSimplex else OptLp.Auto
            val lpOpts : OptLp.options = {
              method = mth,
              presolve = getBoolOpt (m, "presolve", true),
              scale = getBoolOpt (m, "scale", true),
              crossover = getBoolOpt (m, "crossover", true),
              tolFeas = tolFeas,
              tolOpt = tolOpt,
              tolGap = tolGap,
              maxIter = maxIter,
              refactorFreq = 40,
              limits = lim
            }
            val lpProb : OptLp.problem = {
              sense = #sense v,
              c = #linObj v,
              objOffset = #objOffset v,
              a = aLin,
              rowLower = rLo,
              rowUpper = rHi,
              colLower = #varLower v,
              colUpper = #varUpper v
            }
            val sol =
              case basisOpt of
                SOME _ => OptLp.solveWarmStart lpOpts basisOpt lpProb
              | NONE => OptLp.solve lpOpts lpProb
            val yOut =
              if nExtraLin = 0 then #y sol
              else RealVector.tabulate (mLin, fn i => RealVector.sub (#y sol, i))
          in
            {status = #status sol, problemClass = cls, objVal = #objVal sol,
             x = #x sol, yLin = yOut, zVars = #z sol,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #dualityGap sol, iterations = #iterations sol}
          end
      | ClassQp =>
          let
            val mth =
              case getStringOpt (m, "method", "auto") of
                "active_set" => OptQp.ActiveSet
              | "ipm" => OptQp.Ipm
              | "admm" => OptQp.Admm
              | _ => OptQp.Auto
            val qpOpts : OptQp.options = {
              method = mth,
              tolFeas = tolFeas,
              tolOpt = tolOpt,
              tolGap = tolGap,
              maxIter = maxIter,
              rho = getRealOpt (m, "rho", 0.1),
              alpha = getRealOpt (m, "alpha", 1.6),
              limits = lim
            }
            val hMat = Option.getOpt (#quadObj v, SparseMat.empty TensorDtype.f64 (n, n))
            val sol = OptQp.solve qpOpts {
              sense = #sense v,
              h = hMat,
              c = #linObj v,
              objOffset = #objOffset v,
              a = aLin,
              rowLower = rLo,
              rowUpper = rHi,
              colLower = #varLower v,
              colUpper = #varUpper v
            }
          in
            {status = #status sol, problemClass = cls, objVal = #objVal sol,
             x = #x sol, yLin = #y sol, zVars = #z sol,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #dualityGap sol, iterations = #iterations sol}
          end
      | ClassQcqp =>
          let
            val socOpts : OptSocp.options = {
              tolFeas = tolFeas,
              tolGap = tolGap,
              tolInfeas = tolFeas,
              maxIter = Int.min (maxIter, 200),
              limits = lim
            }
            (* Expand each two-sided quadCon into upper (<= upper) and lower (-q <= -lower) inequalities *)
            val qIneqs = Vector.foldr (fn (qc, acc) =>
              let
                val qLin = RealArray.array (n, 0.0)
                val () = List.app (fn (j, c) => RealArray.update (qLin, j, RealArray.sub (qLin, j) + c)) (#lin qc)
                val qVec = RealArray.vector qLin
                val a1 =
                  if Real.isFinite (#upper qc) then
                    {p = #q qc, q = qVec, r = ~(#upper qc)} :: acc
                  else acc
                val a2 =
                  if Real.isFinite (#lower qc) then
                    {p = SparseMat.neg (#q qc), q = RealVector.map (fn x => ~x) qVec, r = #lower qc} :: a1
                  else a1
              in a2 end) [] (#quadCons v)
            val sol = OptSocp.solveQcqp socOpts {
              sense = #sense v,
              p0 = #quadObj v,
              c = #linObj v,
              objOffset = #objOffset v,
              quadCons = qIneqs,
              a = if mLin = 0 then NONE else SOME aLin,
              rowLower = if mLin = 0 then NONE else SOME rLo,
              rowUpper = if mLin = 0 then NONE else SOME rHi,
              colLower = #varLower v,
              colUpper = #varUpper v
            }
          in
            {status = #status sol, problemClass = cls, objVal = #objVal sol,
             x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #dualityGap sol, iterations = #iterations sol}
          end
      | ClassSocp =>
          let
            val socOpts : OptSocp.options = {
              tolFeas = tolFeas,
              tolGap = tolGap,
              tolInfeas = tolFeas,
              maxIter = Int.min (maxIter, 200),
              limits = lim
            }
            (* Build combined SOCP: linear equalities -> A, linear ineqs & bounds -> NonNeg, socCons -> Soc/RotatedSoc.
               If quadObj present, add epigraph variable t = x[n] and rotated SOC! *)
            val hasQuadObj = isSome (#quadObj v)
            val nLift = if hasQuadObj then n + 1 else n
            val isMax = (#sense v = Maximize)
            val sign = if isMax then ~1.0 else 1.0
            val cMin = if isMax then RealVector.map (fn x => ~x) (#linObj v) else #linObj v
            val cLift =
              if hasQuadObj then RealVector.tabulate (nLift, fn j => if j = n then 1.0 else 0.0)
              else cMin

            val eqTrips = ref ([] : (int * int * real) list)
            val eqBList = ref ([] : real list)
            val eqCnt = ref 0
            val gTrips = ref ([] : (int * int * real) list)
            val hList = ref ([] : real list)
            val gCnt = ref 0
            val conesRev = ref ([] : OptSocp.cone list)

            fun addEq (ents, rhs) =
              let val r = !eqCnt
              in List.app (fn (j, cv) => eqTrips := (r, j, cv) :: !eqTrips) ents;
                 eqBList := rhs :: !eqBList; eqCnt := r + 1 end
            fun addNn (ents, rhs) =
              let val r = !gCnt
              in List.app (fn (j, cv) => gTrips := (r, j, cv) :: !gTrips) ents;
                 hList := rhs :: !hList; gCnt := r + 1 end

            val nnStart = !gCnt
            val () = Vector.app (fn con =>
              let val lo = #lower con
                  val hi = #upper con
              in
                if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                  addEq (#coeffs con, 0.5 * (lo + hi))
                else
                  (if Real.isFinite hi then addNn (#coeffs con, hi) else ();
                   if Real.isFinite lo then addNn (List.map (fn (j, cv) => (j, ~cv)) (#coeffs con), ~lo) else ())
              end) (#linCons v)
            val () =
              let
                fun loop j =
                  if j >= n then ()
                  else
                    let val lo = RealVector.sub (#varLower v, j)
                        val hi = RealVector.sub (#varUpper v, j)
                    in
                      if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                        addEq ([(j, 1.0)], 0.5 * (lo + hi))
                      else
                        (if Real.isFinite hi then addNn ([(j, 1.0)], hi) else ();
                         if Real.isFinite lo then addNn ([(j, ~1.0)], ~lo) else ());
                      loop (j + 1)
                    end
              in loop 0 end
            val nnCount = !gCnt - nnStart
            val () = if nnCount > 0 then conesRev := OptSocp.NonNeg nnCount :: !conesRev else ()

            (* Add explicit SOC constraints: a * x + b in K  <=>  (-a) * x + s = b, s in K *)
            val () = Vector.app (fn sc =>
              let
                val (k, _) = SparseMat.shape (#a sc)
                val baseR = !gCnt
                val trips = C.sparseToTriplets (#a sc)
                val () = List.app (fn (r, col, valA) =>
                  gTrips := (baseR + r, col, ~valA) :: !gTrips) trips
                fun pushH i = if i >= k then () else (hList := RealVector.sub (#b sc, i) :: !hList; pushH (i + 1))
                val () = pushH 0
                val coneTag = case #kind sc of StandardSoc => OptSocp.Soc k | RotatedSoc => OptSocp.RotatedSoc k
              in
                gCnt := baseR + k;
                conesRev := coneTag :: !conesRev
              end) (#socCons v)

            (* Optional quadratic objective via rotated SOC epigraph *)
            val () =
              case #quadObj v of
                NONE => ()
              | SOME qRaw =>
                  let
                    val qUse = if isMax then SparseMat.neg qRaw else qRaw
                    val qSym = C.symmetrizeTensor (C.matToTensor2 qUse)
                    val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} qSym
                    val ev = Tensor.toRealVector values
                    val qv = Tensor.toRealVector vectors
                    val minE = if n = 0 then 0.0 else RealVector.sub (ev, 0)
                    val maxE = if n = 0 then 0.0 else RealVector.sub (ev, n - 1)
                    val () =
                      if minE < ~1.0e~7 * Real.max (1.0, Real.abs maxE) then
                        E.fail (E.NonConvexProblem, "SOCP quadratic objective is not convex")
                      else ()
                    val posTol = 1.0e~12 * Real.max (1.0, Real.abs maxE)
                    val kept = List.filter (fn k => RealVector.sub (ev, k) > posTol) (List.tabulate (n, fn i => i))
                    val rk = List.length kept
                  in
                    if rk = 0 then
                      (let val ents = (n, ~1.0) :: List.tabulate (n, fn j => (j, RealVector.sub (cMin, j)))
                       in addNn (ents, 0.0); conesRev := OptSocp.NonNeg 1 :: !conesRev end)
                    else
                      let
                        val r0 = !gCnt
                        val () =
                          let fun go j = if j >= n then () else (gTrips := (r0, j, RealVector.sub (cMin, j)) :: !gTrips; go (j + 1))
                          in go 0 end
                        val () = gTrips := (r0, n, ~1.0) :: !gTrips
                        val () = hList := 0.0 :: !hList
                        val () = hList := 1.0 :: !hList
                        val () = C.listAppi (fn (ri, k) =>
                          let val s = Math.sqrt (RealVector.sub (ev, k))
                              fun goJ j =
                                if j >= n then ()
                                else (gTrips := (r0 + 2 + ri, j, ~(s * RealVector.sub (qv, j * n + k))) :: !gTrips; goJ (j + 1))
                          in goJ 0; hList := 0.0 :: !hList end) kept
                      in
                        gCnt := r0 + 2 + rk;
                        conesRev := OptSocp.RotatedSoc (2 + rk) :: !conesRev
                      end
                  end

            val gMat = SparseMat.fromTriplets TensorDtype.f64 {rows = !gCnt, cols = nLift, entries = !gTrips}
            val hVec = RealVector.fromList (List.rev (!hList))
            val aEqOpt = if !eqCnt = 0 then NONE else SOME (SparseMat.fromTriplets TensorDtype.f64 {rows = !eqCnt, cols = nLift, entries = !eqTrips})
            val bEqOpt = if !eqCnt = 0 then NONE else SOME (RealVector.fromList (List.rev (!eqBList)))
            val sol = OptSocp.solve socOpts {
              sense = Minimize,
              c = cLift,
              objOffset = sign * (#objOffset v),
              a = aEqOpt,
              b = bEqOpt,
              g = gMat,
              h = hVec,
              cones = List.rev (!conesRev)
            }
            val xOut = RealVector.tabulate (n, fn j => RealVector.sub (#x sol, j))
          in
            {status = #status sol, problemClass = cls, objVal = sign * (#objVal sol),
             x = xOut, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #dualityGap sol, iterations = #iterations sol}
          end
      | ClassSdp =>
          let
            val dir =
              case getStringOpt (m, "method", "nt") of
                "hkm" => OptSdp.Hkm
              | _ => OptSdp.NesterovTodd
            val sdpOpts : OptSdp.options = {
              direction = dir,
              tolFeas = getRealOpt (m, "tolFeas", getRealOpt (m, "tol", 1.0e~7)),
              tolGap = getRealOpt (m, "tolGap", getRealOpt (m, "tol", 1.0e~7)),
              maxIter = Int.min (maxIter, 150),
              initPenalty = getRealOpt (m, "initPenalty", 1.0),
              limits = lim
            }
            val usePennon = (getStringOpt (m, "method", "nt") = "pennon") orelse isSome (#quadObj v)
            val sol =
              if usePennon then
                OptSdp.solveBmi sdpOpts {
                  sense = #sense v,
                  h = #quadObj v,
                  c = #linObj v,
                  objOffset = #objOffset v,
                  bmis = List.map (fn sc => {dim = #dim sc, f0 = #f0 sc, fi = #fi sc, bij = #bij sc})
                           (Vector.foldr (op ::) [] (#sdpCons v)),
                  a = if mLin = 0 then NONE else SOME aLin,
                  rowLower = if mLin = 0 then NONE else SOME rLo,
                  rowUpper = if mLin = 0 then NONE else SOME rHi,
                  colLower = #varLower v,
                  colUpper = #varUpper v,
                  x0 = NONE
                }
              else
                OptSdp.solveLmi sdpOpts {
                  sense = #sense v,
                  c = #linObj v,
                  objOffset = #objOffset v,
                  lmis = List.map (fn sc => {dim = #dim sc, f0 = #f0 sc, fi = #fi sc})
                           (Vector.foldr (op ::) [] (#sdpCons v)),
                  a = if mLin = 0 then NONE else SOME aLin,
                  rowLower = if mLin = 0 then NONE else SOME rLo,
                  rowUpper = if mLin = 0 then NONE else SOME rHi,
                  colLower = #varLower v,
                  colUpper = #varUpper v
                }
          in
            {status = #status sol, problemClass = cls, objVal = #objVal sol,
             x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = #matrixSlacks sol, sdpDuals = #matrixDuals sol,
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #dualityGap sol, iterations = #iterations sol}
          end
      | ClassBmiSdp =>
          let
            val sdpOpts : OptSdp.options = {
              direction = OptSdp.NesterovTodd,
              tolFeas = getRealOpt (m, "tolFeas", getRealOpt (m, "tol", 1.0e~6)),
              tolGap = getRealOpt (m, "tolGap", getRealOpt (m, "tol", 1.0e~6)),
              maxIter = Int.min (maxIter, 150),
              initPenalty = getRealOpt (m, "initPenalty", 1.0),
              limits = lim
            }
            val sol = OptSdp.solveBmi sdpOpts {
              sense = #sense v,
              h = #quadObj v,
              c = #linObj v,
              objOffset = #objOffset v,
              bmis = List.map (fn sc => {dim = #dim sc, f0 = #f0 sc, fi = #fi sc, bij = #bij sc})
                       (Vector.foldr (op ::) [] (#sdpCons v)),
              a = if mLin = 0 then NONE else SOME aLin,
              rowLower = if mLin = 0 then NONE else SOME rLo,
              rowUpper = if mLin = 0 then NONE else SOME rHi,
              colLower = #varLower v,
              colUpper = #varUpper v,
              x0 = NONE
            }
          in
            {status = #status sol, problemClass = cls, objVal = #objVal sol,
             x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = #matrixSlacks sol, sdpDuals = #matrixDuals sol,
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #dualityGap sol, iterations = #iterations sol}
          end
      | other =>
          E.fail (E.UnsupportedProblemClass,
            "solveConic supports LP/QP/QCQP/SOCP/SDP/BMI-SDP, not " ^ classToString other)
    end

  fun defaultStartVec (v : model_view) : RealVector.vector =
    let
      val n = RealVector.length (#varLower v)
    in
      RealVector.tabulate (n, fn j =>
        let
          val lo = RealVector.sub (#varLower v, j)
          val hi = RealVector.sub (#varUpper v, j)
        in
          if Real.isFinite lo andalso Real.isFinite hi then 0.5 * (lo + hi)
          else if Real.isFinite lo then Real.max (lo, 0.0)
          else if Real.isFinite hi then Real.min (hi, 0.0)
          else 0.0
        end)
    end

  fun buildCombinedNlpParts (v : model_view) =
    let
      val n = RealVector.length (#varLower v)
      val cLin = #linObj v
      val offset = #objOffset v
      val qObjOpt = #quadObj v
      val nlObjOpt = #nonlinObj v
      val quadCons = #quadCons v
      val nlCons = #nonlinCons v
      val nQuadC = Vector.length quadCons

      fun evalObj (x : RealVector.vector) : real =
        let
          val linPart = C.dot (cLin, x) + offset
          val qPart =
            case qObjOpt of
              NONE => 0.0
            | SOME q => 0.5 * C.dot (x, C.spmvSafe (q, x))
          val nlPart =
            case nlObjOpt of
              NONE => 0.0
            | SOME no => #eval no x
        in linPart + qPart + nlPart end

      val hasGrad =
        case nlObjOpt of
          NONE => true
        | SOME no => isSome (#grad no)

      val evalGradOpt =
        if not hasGrad then NONE
        else
          SOME (fn (x : RealVector.vector) =>
            let
              val qg = case qObjOpt of NONE => C.zerosVec n | SOME q => C.spmvSafe (q, x)
              val ng = case nlObjOpt of NONE => C.zerosVec n | SOME no => (valOf (#grad no)) x
            in
              RealVector.tabulate (n, fn j =>
                RealVector.sub (cLin, j) + RealVector.sub (qg, j) + RealVector.sub (ng, j))
            end)

      (* Combine quadCons (1 row each) + nonlinCons (dim rows each) *)
      val nlDims = Vector.map (fn nc => #dim nc) nlCons
      val totalNlRows = nQuadC + Vector.foldl (op +) 0 nlDims
      val conLoArr = RealArray.array (totalNlRows, Real.negInf)
      val conHiArr = RealArray.array (totalNlRows, Real.posInf)
      val () =
        let
          val () = Vector.appi (fn (i, qc) =>
            (RealArray.update (conLoArr, i, #lower qc);
             RealArray.update (conHiArr, i, #upper qc))) quadCons
          val pos = ref nQuadC
          val () = Vector.app (fn nc =>
            let val d = #dim nc
                fun cp k = if k >= d then () else
                  (RealArray.update (conLoArr, !pos + k, RealVector.sub (#lower nc, k));
                   RealArray.update (conHiArr, !pos + k, RealVector.sub (#upper nc, k));
                   cp (k + 1))
            in cp 0; pos := !pos + d end) nlCons
        in () end

      val evalConOpt =
        if totalNlRows = 0 then NONE
        else
          SOME (fn (x : RealVector.vector) =>
            let
              val out = RealArray.array (totalNlRows, 0.0)
              val () = Vector.appi (fn (i, qc) =>
                let
                  val qx = C.spmvSafe (#q qc, x)
                  val qv = 0.5 * C.dot (x, qx)
                  val lv = List.foldl (fn ((j, c), a) => a + c * RealVector.sub (x, j)) 0.0 (#lin qc)
                in RealArray.update (out, i, qv + lv) end) quadCons
              val pos = ref nQuadC
              val () = Vector.app (fn nc =>
                let val cv = #eval nc x
                    val d = #dim nc
                    fun cp k = if k >= d then () else (RealArray.update (out, !pos + k, RealVector.sub (cv, k)); cp (k + 1))
                in cp 0; pos := !pos + d end) nlCons
            in RealArray.vector out end)

      val allNlHaveJac = Vector.all (fn nc => isSome (#jac nc)) nlCons
      val evalJacOpt =
        if totalNlRows = 0 orelse not allNlHaveJac then NONE
        else
          SOME (fn (x : RealVector.vector) =>
            let
              val trips = ref ([] : (int * int * real) list)
              val () = Vector.appi (fn (i, qc) =>
                let
                  val qx = C.spmvSafe (#q qc, x)
                  val gArr = C.vecToArr qx
                  val () = List.app (fn (j, c) => RealArray.update (gArr, j, RealArray.sub (gArr, j) + c)) (#lin qc)
                  fun emit j = if j >= n then () else
                    let val gv = RealArray.sub (gArr, j)
                    in if Real.abs gv > 0.0 then trips := (i, j, gv) :: !trips else (); emit (j + 1) end
                in emit 0 end) quadCons
              val pos = ref nQuadC
              val () = Vector.app (fn nc =>
                let val jm = (valOf (#jac nc)) x
                    val () = List.app (fn (r, c, valJ) => trips := (!pos + r, c, valJ) :: !trips) (C.sparseToTriplets jm)
                in pos := !pos + #dim nc end) nlCons
            in SparseMat.fromTriplets TensorDtype.f64 {rows = totalNlRows, cols = n, entries = !trips} end)

      val canExactHess =
        (Vector.length nlCons = 0) andalso
        (case nlObjOpt of NONE => true | SOME no => isSome (#hess no))

      val evalHessLagOpt =
        if not canExactHess then NONE
        else
          SOME (fn (x : RealVector.vector, sigma : real, lam : RealVector.vector) =>
            let
              val trips = ref ([] : (int * int * real) list)
              val () =
                case qObjOpt of
                  NONE => ()
                | SOME q => List.app (fn (r, c, valQ) => trips := (r, c, sigma * valQ) :: !trips) (C.sparseToTriplets q)
              val () =
                case nlObjOpt of
                  NONE => ()
                | SOME no =>
                    (case #hess no of
                       NONE => ()
                     | SOME hf => List.app (fn (r, c, valH) => trips := (r, c, sigma * valH) :: !trips) (C.sparseToTriplets (hf x)))
              val () = Vector.appi (fn (i, qc) =>
                let val li = RealVector.sub (lam, i)
                in if Real.abs li > 0.0 then
                     List.app (fn (r, c, valQ) => trips := (r, c, li * valQ) :: !trips) (C.sparseToTriplets (#q qc))
                   else () end) quadCons
            in SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = !trips} end)
    in
      {mNl = totalNlRows, conLo = RealArray.vector conLoArr, conHi = RealArray.vector conHiArr,
       evalObj = evalObj, evalGrad = evalGradOpt, evalCon = evalConOpt,
       evalJac = evalJacOpt, evalHessLag = evalHessLagOpt}
    end

  fun solveSingleObjective (x0Opt : RealVector.vector option,
                            cbOpt : (callback_event -> callback_action) option,
                            m : t) : solution =
    let
      val cls = classify m
      val v = inspect m
      val n = #numVars m
      val lim = #limits m
      val () =
        case x0Opt of
          NONE => ()
        | SOME x0 =>
            if RealVector.length x0 <> n then E.fail (E.ShapeMismatch, "x0 length must equal numVars")
            else C.checkFiniteVec ("x0", x0)
      val effX0 =
        case x0Opt of
          SOME _ => x0Opt
        | NONE => (case #warmHintOpt m of SOME {primal, ...} => primal | NONE => NONE)
      val tolFeas = getRealOpt (m, "tolFeas", getRealOpt (m, "tol", 1.0e~7))
      val tolOpt = getRealOpt (m, "tolOpt", tolFeas)
      val tolGap = getRealOpt (m, "tolGap", tolFeas)
      val maxIter = getIntOpt (m, "maxIter", 500)
      val (promotedLinCons, activeInds) = splitIndicators m
      val effLinCons =
        if List.null promotedLinCons then #linCons v
        else Vector.concat [#linCons v, Vector.fromList promotedLinCons]
      val (aLin, rLo, rHi) = buildLinMatrix (n, effLinCons)
      val mLin = Vector.length (#linCons v)
    in
      case cls of
        ClassLp =>
          (case cbOpt of
             NONE => solveConic m
           | SOME cb =>
               let
                 fun lpCbLoop (curM : t, round : int, accIters : int) : solution =
                   let
                     val sol = solveConic curM
                     val totIters = accIters + #iterations sol
                   in
                     if #status sol <> Optimal orelse round >= 64 then
                       let
                         val yTrim =
                           if RealVector.length (#yLin sol) > mLin then
                             RealVector.tabulate (mLin, fn i => RealVector.sub (#yLin sol, i))
                           else #yLin sol
                       in
                         {status = #status sol, problemClass = cls, objVal = #objVal sol,
                          x = #x sol, yLin = yTrim, zVars = #zVars sol,
                          sdpPrimals = [], sdpDuals = [],
                          primalRes = #primalRes sol, dualRes = #dualRes sol,
                          dualityGap = #dualityGap sol, iterations = totIters}
                       end
                     else
                       let
                         fun linViol (con : lin_con, x : RealVector.vector) : bool =
                           let
                             val lhs = List.foldl (fn ((j, cv), a) => a + cv * RealVector.sub (x, j)) 0.0 (#coeffs con)
                             val d1 = if Real.isFinite (#lower con) then Real.max (0.0, #lower con - lhs) else 0.0
                             val d2 = if Real.isFinite (#upper con) then Real.max (0.0, lhs - #upper con) else 0.0
                           in Real.max (d1, d2) > tolFeas end
                         fun finish () =
                           let
                             val yTrim =
                               if RealVector.length (#yLin sol) > mLin then
                                 RealVector.tabulate (mLin, fn i => RealVector.sub (#yLin sol, i))
                               else #yLin sol
                           in
                             {status = #status sol, problemClass = cls, objVal = #objVal sol,
                              x = #x sol, yLin = yTrim, zVars = #zVars sol,
                              sdpPrimals = [], sdpDuals = [],
                              primalRes = #primalRes sol, dualRes = #dualRes sol,
                              dualityGap = #dualityGap sol, iterations = totIters}
                           end
                       in
                         case cb (MipSolution {x = #x sol, objVal = #objVal sol}) of
                           AddLazyConstraints cons =>
                             if List.exists (fn c => linViol (c, #x sol)) cons then
                               let val nextM = List.foldl (fn (c, acc) => addLinCon c acc) curM cons
                               in lpCbLoop (nextM, round + 1, totIters) end
                             else finish ()
                         | AddUserCuts cons =>
                             if List.exists (fn c => linViol (c, #x sol)) cons then
                               let val nextM = List.foldl (fn (c, acc) => addLinCon c acc) curM cons
                               in lpCbLoop (nextM, round + 1, totIters) end
                             else finish ()
                         | _ => finish ()
                       end
                   end
               in lpCbLoop (m, 0, 0) end)
      | ClassQp => solveConic m
      | ClassQcqp => solveConic m
      | ClassSocp => solveConic m
      | ClassSdp => solveConic m
      | ClassBmiSdp =>
          (case effX0 of
             NONE => solveConic m
           | SOME x0 =>
               let
                 val sdpOpts : OptSdp.options = {
                   direction = OptSdp.NesterovTodd,
                   tolFeas = getRealOpt (m, "tolFeas", getRealOpt (m, "tol", 1.0e~6)),
                   tolGap = getRealOpt (m, "tolGap", getRealOpt (m, "tol", 1.0e~6)),
                   maxIter = Int.min (maxIter, 150),
                   initPenalty = getRealOpt (m, "initPenalty", 1.0),
                   limits = lim
                 }
                 val sol = OptSdp.solveBmi sdpOpts {
                   sense = #sense v, h = #quadObj v, c = #linObj v, objOffset = #objOffset v,
                   bmis = List.map (fn sc => {dim = #dim sc, f0 = #f0 sc, fi = #fi sc, bij = #bij sc})
                            (Vector.foldr (op ::) [] (#sdpCons v)),
                   a = if SparseMat.rows aLin = 0 then NONE else SOME aLin,
                   rowLower = if SparseMat.rows aLin = 0 then NONE else SOME rLo,
                   rowUpper = if SparseMat.rows aLin = 0 then NONE else SOME rHi,
                   colLower = #varLower v, colUpper = #varUpper v, x0 = SOME x0
                 }
               in
                 {status = #status sol, problemClass = cls, objVal = #objVal sol,
                  x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
                  sdpPrimals = #matrixSlacks sol, sdpDuals = #matrixDuals sol,
                  primalRes = #primalRes sol, dualRes = #dualRes sol,
                  dualityGap = #dualityGap sol, iterations = #iterations sol}
               end)
      | ClassNlp =>
          let
            val parts = buildCombinedNlpParts v
            val xStart = Option.getOpt (effX0, defaultStartVec v)
            val mth =
              case getStringOpt (m, "method", "auto") of
                "ipm" => OptNlp.Ipm
              | "sqp" => OptNlp.Sqp
              | "alm" => OptNlp.Alm
              | "trust_region" => OptNlp.TrustRegion
              | "foas" => OptNlp.Foas
              | _ => OptNlp.Auto
            val nlpOpts : OptNlp.options = {
              method = mth,
              hessianMode = OptNlp.ExactHessian,
              tolFeas = tolFeas,
              tolOpt = tolOpt,
              tolComp = tolGap,
              maxIter = maxIter,
              maxFuncEvals = getIntOpt (m, "maxFuncEvals", #maxFuncEvals lim),
              initMu = getRealOpt (m, "initMu", 0.1),
              initTrustRadius = getRealOpt (m, "initTrustRadius", 1.0),
              limits = lim
            }
            val sol = OptNlp.solve nlpOpts {
              sense = #sense v, n = n, m = #mNl parts, x0 = xStart,
              colLower = #varLower v, colUpper = #varUpper v,
              conLower = #conLo parts, conUpper = #conHi parts,
              evalObj = #evalObj parts, evalGrad = #evalGrad parts,
              evalCon = #evalCon parts, evalJac = #evalJac parts,
              evalHessLag = #evalHessLag parts,
              linA = if SparseMat.rows aLin = 0 then NONE else SOME aLin,
              linLower = if SparseMat.rows aLin = 0 then NONE else SOME rLo,
              linUpper = if SparseMat.rows aLin = 0 then NONE else SOME rHi
            }
            val zVars = RealVector.tabulate (n, fn j =>
              RealVector.sub (#zLower sol, j) - RealVector.sub (#zUpper sol, j))
            val yOut =
              if RealVector.length (#yLin sol) > mLin then
                RealVector.tabulate (mLin, fn i => RealVector.sub (#yLin sol, i))
              else #yLin sol
          in
            {status = #status sol, problemClass = cls, objVal = #objVal sol,
             x = #x sol, yLin = yOut, zVars = zVars,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = #dualRes sol,
             dualityGap = #compRes sol, iterations = #iterations sol}
          end
      | ClassMilp =>
          let
            val milpOpts : OptMilp.options = {
              branchRule = OptMilp.PseudocostStrong,
              enableCuts = getBoolOpt (m, "enableCuts", true),
              maxCutRounds = getIntOpt (m, "maxCutRounds", 5),
              enableHeuristics = getBoolOpt (m, "enableHeuristics", true),
              tolInt = getRealOpt (m, "tolInt", 1.0e~6),
              tolFeas = tolFeas,
              tolGap = tolGap,
              tolAbsGap = getRealOpt (m, "tolAbsGap", 1.0e~7),
              maxNodes = getIntOpt (m, "maxNodes", #maxBbNodes lim),
              limits = lim
            }
            val sol = OptMilp.solveExtended milpOpts {
              base = {
                sense = #sense v, c = #linObj v, objOffset = #objOffset v,
                a = aLin, rowLower = rLo, rowUpper = rHi,
                colLower = #varLower v, colUpper = #varUpper v,
                varKinds = #varKinds v
              },
              indicators = activeInds,
              sos1 = List.rev (#sos1ConsRev m),
              sos2 = List.rev (#sos2ConsRev m),
              hint = effX0,
              callback = cbOpt
            }
          in
            {status = #status sol, problemClass = cls, objVal = #bestObj sol,
             x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = 0.0,
             dualityGap = #gap sol, iterations = #nodesExplored sol}
          end
      | ClassMiqp =>
          let
            val parts = buildCombinedNlpParts v
            val xStart = Option.getOpt (effX0, defaultStartVec v)
            val mth =
              case getStringOpt (m, "method", "auto") of
                "oa" => OptMinlp.OuterApprox
              | "bb" => OptMinlp.BranchAndBound
              | _ => OptMinlp.Auto
            val minlpOpts : OptMinlp.options = {
              method = mth,
              tolInt = getRealOpt (m, "tolInt", 1.0e~5),
              tolFeas = tolFeas,
              tolGap = tolGap,
              maxNodes = getIntOpt (m, "maxNodes", Int.min (500, #maxBbNodes lim)),
              nlpOptions = OptNlp.defaultOptions,
              milpOptions = OptMilp.defaultOptions,
              limits = lim
            }
            val sol = OptMinlp.solve minlpOpts {
              sense = #sense v, n = n, m = #mNl parts, x0 = xStart,
              colLower = #varLower v, colUpper = #varUpper v,
              varKinds = #varKinds v,
              conLower = #conLo parts, conUpper = #conHi parts,
              evalObj = #evalObj parts, evalGrad = #evalGrad parts,
              evalCon = #evalCon parts, evalJac = #evalJac parts,
              evalHessLag = #evalHessLag parts,
              linA = if SparseMat.rows aLin = 0 then NONE else SOME aLin,
              linLower = if SparseMat.rows aLin = 0 then NONE else SOME rLo,
              linUpper = if SparseMat.rows aLin = 0 then NONE else SOME rHi
            }
          in
            {status = #status sol, problemClass = cls, objVal = #bestObj sol,
             x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = 0.0,
             dualityGap = #gap sol, iterations = #nodesExplored sol}
          end
      | ClassMinlp =>
          let
            val parts = buildCombinedNlpParts v
            val xStart = Option.getOpt (effX0, defaultStartVec v)
            val mth =
              case getStringOpt (m, "method", "auto") of
                "oa" => OptMinlp.OuterApprox
              | "bb" => OptMinlp.BranchAndBound
              | _ => OptMinlp.Auto
            val minlpOpts : OptMinlp.options = {
              method = mth,
              tolInt = getRealOpt (m, "tolInt", 1.0e~5),
              tolFeas = tolFeas,
              tolGap = tolGap,
              maxNodes = getIntOpt (m, "maxNodes", Int.min (500, #maxBbNodes lim)),
              nlpOptions = OptNlp.defaultOptions,
              milpOptions = OptMilp.defaultOptions,
              limits = lim
            }
            val sol = OptMinlp.solve minlpOpts {
              sense = #sense v, n = n, m = #mNl parts, x0 = xStart,
              colLower = #varLower v, colUpper = #varUpper v,
              varKinds = #varKinds v,
              conLower = #conLo parts, conUpper = #conHi parts,
              evalObj = #evalObj parts, evalGrad = #evalGrad parts,
              evalCon = #evalCon parts, evalJac = #evalJac parts,
              evalHessLag = #evalHessLag parts,
              linA = if SparseMat.rows aLin = 0 then NONE else SOME aLin,
              linLower = if SparseMat.rows aLin = 0 then NONE else SOME rLo,
              linUpper = if SparseMat.rows aLin = 0 then NONE else SOME rHi
            }
          in
            {status = #status sol, problemClass = cls, objVal = #bestObj sol,
             x = #x sol, yLin = C.zerosVec mLin, zVars = C.zerosVec n,
             sdpPrimals = [], sdpDuals = [],
             primalRes = #primalRes sol, dualRes = 0.0,
             dualityGap = #gap sol, iterations = #nodesExplored sol}
          end
    end

  fun clearAuxAndQuad (m : t, qOpt : SparseMat.f64 option, nlOpt : nonlin_obj option) : t = {
    name = #name m, sense = #sense m, objOffset = #objOffset m,
    numVars = #numVars m, varNamesRev = #varNamesRev m,
    varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
    varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
    quadObj = qOpt, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
    quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
    socConsRev = #socConsRev m, numSocCons = #numSocCons m,
    sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
    nonlinObj = nlOpt, nonlinConsRev = #nonlinConsRev m,
    numNonlinCons = #numNonlinCons m,
    indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
    sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
    sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
    auxObjsRev = [], deletedVars = #deletedVars m,
    deletedLinCons = #deletedLinCons m, warmHintOpt = #warmHintOpt m,
    options = #options m, limits = #limits m
  }

  fun clearWarmBasis (m : t) : t =
    let
      val wh' =
        case #warmHintOpt m of
          NONE => NONE
        | SOME {primal, ...} => SOME {primal = primal, basis = NONE}
    in
      {name = #name m, sense = #sense m, objOffset = #objOffset m,
       numVars = #numVars m, varNamesRev = #varNamesRev m,
       varLowerRev = #varLowerRev m, varUpperRev = #varUpperRev m,
       varKindsRev = #varKindsRev m, linObjRev = #linObjRev m,
       quadObj = #quadObj m, linConsRev = #linConsRev m, numLinCons = #numLinCons m,
       quadConsRev = #quadConsRev m, numQuadCons = #numQuadCons m,
       socConsRev = #socConsRev m, numSocCons = #numSocCons m,
       sdpConsRev = #sdpConsRev m, numSdpCons = #numSdpCons m,
       nonlinObj = #nonlinObj m, nonlinConsRev = #nonlinConsRev m,
       numNonlinCons = #numNonlinCons m,
       indicatorConsRev = #indicatorConsRev m, numIndicatorCons = #numIndicatorCons m,
       sos1ConsRev = #sos1ConsRev m, numSos1Cons = #numSos1Cons m,
       sos2ConsRev = #sos2ConsRev m, numSos2Cons = #numSos2Cons m,
       auxObjsRev = #auxObjsRev m, deletedVars = #deletedVars m,
       deletedLinCons = #deletedLinCons m, warmHintOpt = wh',
       options = #options m, limits = #limits m}
    end

  fun evalPrimaryObj (origV : model_view, x : RealVector.vector) : real =
    let
      val linPart = C.dot (#linObj origV, x) + #objOffset origV
      val qPart =
        case #quadObj origV of
          NONE => 0.0
        | SOME q => 0.5 * C.dot (x, C.spmvSafe (q, x))
      val nlPart =
        case #nonlinObj origV of
          NONE => 0.0
        | SOME no => #eval no x
    in linPart + qPart + nlPart end

  (* Lexicographic prioritized multi-objective solve *)
  fun solveMultiObjective (x0Opt : RealVector.vector option,
                           cbOpt : (callback_event -> callback_action) option,
                           m : t) : solution =
    let
      val origV = inspect m
      val origCls = classify m
      val n = #numVars m
      val mOrigLin = #numLinCons m
      val delVars = #deletedVars m
      val primLinTerms =
        let
          fun go (j, acc) =
            if j >= n then List.rev acc
            else
              let val cv = RealVector.sub (#linObj origV, j)
              in
                if not (IntSet.member (delVars, j)) andalso Real.abs cv > 0.0 then
                  go (j + 1, (j, cv) :: acc)
                else go (j + 1, acc)
              end
        in go (0, []) end

      type obj_stage = {
        priority : int,
        ordIdx : int,
        sense : sense,
        terms : (int * real) list,
        offset : real,
        quad : SparseMat.f64 option,
        nonlin : nonlin_obj option,
        absTol : real,
        relTol : real
      }

      val primStage : obj_stage = {
        priority = getIntOpt (m, "primaryPriority", 0),
        ordIdx = 0,
        sense = #sense m,
        terms = primLinTerms,
        offset = #objOffset m,
        quad = #quadObj m,
        nonlin = #nonlinObj m,
        absTol = Real.max (0.0, getRealOpt (m, "primaryAbsTol", 0.0)),
        relTol = Real.max (0.0, getRealOpt (m, "primaryRelTol", 0.0))
      }

      val auxList = List.rev (#auxObjsRev m)
      val auxStages : obj_stage list =
        let
          fun mk (_, []) = []
            | mk (k, a :: rest) =
                let
                  val cleanTerms = List.filter (fn (j, cv) =>
                    not (IntSet.member (delVars, j)) andalso Real.abs cv > 0.0) (#coeffs a)
                in
                  {priority = #priority a,
                   ordIdx = k,
                   sense = #sense a,
                   terms = cleanTerms,
                   offset = #offset a,
                   quad = NONE,
                   nonlin = NONE,
                   absTol = #absTol a,
                   relTol = #relTol a} :: mk (k + 1, rest)
                end
        in mk (1, auxList) end

      val sortedStages = ListSort.sort (fn (s1, s2) =>
        case Int.compare (#priority s1, #priority s2) of
          EQUAL => Int.compare (#ordIdx s1, #ordIdx s2)
        | ord => ord) (primStage :: auxStages)

      fun trimSol (sol : solution, totIters : int, evalPrim : bool) : solution =
        let
          val yOut =
            if RealVector.length (#yLin sol) > mOrigLin then
              RealVector.tabulate (mOrigLin, fn i => RealVector.sub (#yLin sol, i))
            else #yLin sol
          val objOut =
            if evalPrim andalso RealVector.length (#x sol) = n then evalPrimaryObj (origV, #x sol)
            else #objVal sol
        in
          {status = #status sol, problemClass = origCls, objVal = objOut,
           x = #x sol, yLin = yOut, zVars = #zVars sol,
           sdpPrimals = #sdpPrimals sol, sdpDuals = #sdpDuals sol,
           primalRes = #primalRes sol, dualRes = #dualRes sol,
           dualityGap = #dualityGap sol, iterations = totIters}
        end

      fun runStages (stages : obj_stage list, curM : t, curX0 : RealVector.vector option,
                     stageIdx : int, accIters : int) : solution =
        case stages of
          [] => trimSol (solveSingleObjective (curX0, cbOpt, clearAuxAndQuad (curM, #quadObj m, #nonlinObj m)), accIters, true)
        | st :: rest =>
            let
              val m0 = clearAuxAndQuad (curM, #quad st, #nonlin st)
              val m1 = setSense (#sense st, m0)
              val m2 = setLinObjSparse {coeffs = #terms st, offset = #offset st} m1
              val mUse = if stageIdx = 0 then m2 else clearWarmBasis m2
              val sol = solveSingleObjective (curX0, cbOpt, mUse)
              val totIters = accIters + #iterations sol
            in
              if #status sol <> Optimal then
                trimSol (sol, totIters, #status sol = Suboptimal)
              else if List.null rest then
                trimSol (sol, totIters, true)
              else
                let
                  val zStar = #objVal sol
                  val linStar = zStar - #offset st
                  val deg = Real.max (#absTol st, #relTol st * Real.abs zStar)
                  val allow = deg + 1.0e~7 * Real.max (1.0, Real.abs zStar)
                  val (loBnd, hiBnd) =
                    case #sense st of
                      Minimize => (Real.negInf, linStar + allow)
                    | Maximize => (linStar - allow, Real.posInf)
                  val nextM =
                    case (#quad st, #nonlin st) of
                      (NONE, NONE) =>
                        if List.null (#terms st) then curM
                        else
                          addLinCon {
                            name = "_mo_stage_" ^ Int.toString stageIdx,
                            coeffs = #terms st,
                            lower = loBnd,
                            upper = hiBnd
                          } curM
                    | (SOME q, NONE) =>
                        addQuadCon {
                          name = "_mo_stage_" ^ Int.toString stageIdx,
                          q = q,
                          lin = #terms st,
                          lower = loBnd,
                          upper = hiBnd
                        } curM
                    | _ => curM
                in
                  runStages (rest, nextM, SOME (#x sol), stageIdx + 1, totIters)
                end
            end
    in
      runStages (sortedStages, m, x0Opt, 0, 0)
    end

  fun solveFull (x0Opt : RealVector.vector option,
                 cbOpt : (callback_event -> callback_action) option,
                 m : t) : solution =
    if List.null (#auxObjsRev m) then solveSingleObjective (x0Opt, cbOpt, m)
    else solveMultiObjective (x0Opt, cbOpt, m)

  fun solve (m : t) : solution = solveFull (NONE, NONE, m)
  fun solveWithStart (x0 : RealVector.vector) (m : t) : solution = solveFull (SOME x0, NONE, m)
  fun solveWithCallback (cb : callback_event -> callback_action) (m : t) : solution = solveFull (NONE, SOME cb, m)

  fun solveWithBackend (backend : backend) (args : backend_args) (m : t) : solution =
    let
      val n = #numVars m
      val () =
        case #x0 args of
          NONE => ()
        | SOME x0 =>
            if RealVector.length x0 <> n then
              E.fail (E.ShapeMismatch, "solveWithBackend x0 length must equal numVars")
            else C.checkFiniteVec ("solveWithBackend x0", x0)
    in
      (#solve backend) (m, args)
    end
end
