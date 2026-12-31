(* Pure 0-1 linear integer optimization portfolio (`Bop`) over `LinearBooleanProblem`.

   Implements: BOP *)
structure Bop :> BOP =
struct
  structure E = CpSatError
  structure L = CpSatLimits
  structure M = CpModel
  structure S = CpSolver

  type lit = int

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val dualScale : IntInf.int = IntInf.fromInt 1000000
  val dualScaleReal : real = 1000000.0
  val maxLpCoeff : IntInf.int = IntInf.fromInt 1000000000

  fun posLit (v : int) : lit = v + 1
  fun negLit (v : int) : lit = ~(v + 1)
  fun notLit (l : lit) : lit = ~l

  fun litVar (l : lit) : int =
    if l = 0 then
      E.fail (E.InvalidVar, "Bop: literal 0 is invalid (1-based signed literals required)")
    else
      case Int.minInt of
        SOME m =>
          if l = m then E.fail (E.InvalidVar, "Bop: literal overflows host int")
          else if l < 0 then (~l) - 1
          else l - 1
      | NONE =>
          if l < 0 then (~l) - 1 else l - 1

  fun litIsPositive (l : lit) : bool = l > 0

  type constraint = {
    name : string,
    literals : lit vector,
    coefficients : IntInf.int vector,
    lowerBound : IntInf.int option,
    upperBound : IntInf.int option
  }

  type objective = {
    literals : lit vector,
    coefficients : IntInf.int vector,
    offset : real,
    scalingFactor : real
  }

  type problem = {
    name : string,
    numVars : int,
    varNames : string vector,
    constraints : constraint list,
    objective : objective option,
    assignment : lit vector option,
    originalNumVars : int option
  }

  datatype status =
      Optimal
    | Feasible
    | Infeasible
    | InvalidProblem
    | Unknown

  type options = {
    maxConflicts : int,
    maxIterations : int,
    useSat : bool,
    useLp : bool,
    useLocalSearch : bool,
    useLns : bool,
    useComplete : bool,
    randomSeed : Word64.word,
    limits : CpSatLimits.t
  }

  val defaultOptions : options = {
    maxConflicts = 50000,
    maxIterations = 2000,
    useSat = true,
    useLp = true,
    useLocalSearch = true,
    useLns = true,
    useComplete = true,
    randomSeed = 0w1,
    limits = L.default
  }

  type stats = {
    satCalls : int,
    lpSolves : int,
    lsSteps : int,
    lnsRounds : int,
    completeNodes : int,
    conflicts : int
  }

  type solution = {
    status : status,
    assignment : bool vector,
    innerObjective : IntInf.int option,
    objectiveValue : real,
    bestBound : real,
    innerLowerBound : IntInf.int option,
    info : string,
    stats : stats
  }

  val emptyStats : stats = {
    satCalls = 0,
    lpSolves = 0,
    lsSteps = 0,
    lnsRounds = 0,
    completeNodes = 0,
    conflicts = 0
  }

  fun statusToString (st : status) : string =
    case st of
      Optimal => "OPTIMAL"
    | Feasible => "FEASIBLE"
    | Infeasible => "INFEASIBLE"
    | InvalidProblem => "INVALID_PROBLEM"
    | Unknown => "UNKNOWN"

  fun empty (name : string) : problem = {
    name = name,
    numVars = 0,
    varNames = Vector.fromList [],
    constraints = [],
    objective = NONE,
    assignment = NONE,
    originalNumVars = NONE
  }

  fun intInfToReal (n : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf n)

  fun effectiveScale (sf : real) : real =
    if Real.== (sf, 0.0) then 1.0 else sf

  fun displayObjective (objOpt : objective option, inner : IntInf.int) : real =
    case objOpt of
      NONE => 0.0
    | SOME {offset, scalingFactor, ...} =>
        effectiveScale scalingFactor * (intInfToReal inner + offset)

  fun evalLit (l : lit, sol : bool vector) : bool =
    let val v = Vector.sub (sol, litVar l)
    in if l > 0 then v else not v end

  fun evalTerms (lits : lit vector, coeffs : IntInf.int vector, sol : bool vector) : IntInf.int =
    let
      val k = Vector.length lits
      fun go (i, acc) =
        if i >= k then acc
        else
          let
            val l = Vector.sub (lits, i)
            val c = Vector.sub (coeffs, i)
          in
            if evalLit (l, sol) then go (i + 1, IntInf.+ (acc, c))
            else go (i + 1, acc)
          end
    in
      go (0, zero)
    end

  fun validLitRange (nv : int, l : lit) : bool =
    l <> 0 andalso l >= ~nv andalso l <= nv

  fun checkTermList (ctx : string, nv : int, lits : lit vector, coeffs : IntInf.int vector) : string option =
    let val k = Vector.length lits
    in
      if k <> Vector.length coeffs then
        SOME (ctx ^ ": literals and coefficients length mismatch")
      else
        let
          fun go (i, seen) =
            if i >= k then NONE
            else
              let val l = Vector.sub (lits, i)
              in
                if not (validLitRange (nv, l)) then
                  SOME (ctx ^ ": literal " ^ Int.toString l ^ " out of range for " ^ Int.toString nv ^ " variables")
                else
                  let val v = litVar l
                  in
                    if IntSet.member (seen, v) then
                      SOME (ctx ^ ": duplicate variable index " ^ Int.toString v)
                    else go (i + 1, IntSet.add (seen, v))
                  end
              end
        in go (0, IntSet.empty) end
    end

  fun validate (prob : problem) : string option =
    let
      val nv = #numVars prob
      val headerErr =
        if nv < 0 then
          SOME ("numVars must be non-negative, got " ^ Int.toString nv)
        else if Vector.length (#varNames prob) <> 0 andalso Vector.length (#varNames prob) <> nv then
          SOME "varNames must be empty or match numVars"
        else
          case #originalNumVars prob of
            SOME orig =>
              if orig < 0 orelse orig > nv then
                SOME "originalNumVars must lie in [0, numVars]"
              else NONE
          | NONE => NONE
    in
      case headerErr of
        SOME e => SOME e
      | NONE =>
          let
            fun checkCons (_, []) = NONE
              | checkCons (idx, c :: rest) =
                  let
                    val ctx = "constraint #" ^ Int.toString idx
                  in
                    case checkTermList (ctx, nv, #literals c, #coefficients c) of
                      SOME e => SOME e
                    | NONE =>
                        (case (#lowerBound c, #upperBound c) of
                           (SOME lb, SOME ub) =>
                             if IntInf.> (lb, ub) then
                               SOME (ctx ^ ": lowerBound exceeds upperBound")
                             else checkCons (idx + 1, rest)
                         | _ => checkCons (idx + 1, rest))
                  end
            fun checkObj () =
              case #objective prob of
                NONE => NONE
              | SOME {literals, coefficients, offset, scalingFactor} =>
                  if not (Real.isFinite offset) orelse not (Real.isFinite scalingFactor) then
                    SOME "objective: offset and scalingFactor must be finite"
                  else checkTermList ("objective", nv, literals, coefficients)
            fun checkAssign () =
              case #assignment prob of
                NONE => NONE
              | SOME lits =>
                  let
                    val k = Vector.length lits
                    fun go (i, seen) =
                      if i >= k then NONE
                      else
                        let val l = Vector.sub (lits, i)
                        in
                          if not (validLitRange (nv, l)) then
                            SOME ("assignment: literal " ^ Int.toString l ^ " out of range")
                          else
                            let val v = litVar l
                            in
                              if IntSet.member (seen, v) then
                                SOME ("assignment: duplicate variable index " ^ Int.toString v)
                              else go (i + 1, IntSet.add (seen, v))
                            end
                        end
                  in go (0, IntSet.empty) end
          in
            case checkCons (0, #constraints prob) of
              SOME e => SOME e
            | NONE =>
                (case checkObj () of
                   SOME e => SOME e
                 | NONE => checkAssign ())
          end
    end

  fun innerObjectiveValue (prob : problem, sol : bool vector) : IntInf.int =
    if Vector.length sol <> #numVars prob then
      E.fail (E.InvalidModel,
        "Bop.innerObjectiveValue: assignment length " ^ Int.toString (Vector.length sol)
        ^ " does not match numVars " ^ Int.toString (#numVars prob))
    else
      case #objective prob of
        NONE => zero
      | SOME {literals, coefficients, ...} => evalTerms (literals, coefficients, sol)

  fun objectiveValue (prob : problem, sol : bool vector) : real =
    displayObjective (#objective prob, innerObjectiveValue (prob, sol))

  fun checkSolution (prob : problem, sol : bool vector) : string option =
    if Vector.length sol <> #numVars prob then
      SOME ("assignment length " ^ Int.toString (Vector.length sol)
            ^ " does not match numVars " ^ Int.toString (#numVars prob))
    else
      let
        fun loop (_, []) = NONE
          | loop (idx, c :: rest) =
              let
                val s = evalTerms (#literals c, #coefficients c, sol)
                val loOk =
                  case #lowerBound c of
                    NONE => true
                  | SOME lb => IntInf.>= (s, lb)
                val hiOk =
                  case #upperBound c of
                    NONE => true
                  | SOME ub => IntInf.<= (s, ub)
              in
                if loOk andalso hiOk then loop (idx + 1, rest)
                else SOME ("constraint #" ^ Int.toString idx ^ " violated (sum = " ^ IntInf.toString s ^ ")")
              end
      in
        loop (0, #constraints prob)
      end

  (* Canonicalize signed-literal linear form sum c_i * lit_i into constShift + sum a_v * x_v. *)
  fun canonicalizeLinear (lits : lit vector, coeffs : IntInf.int vector)
      : IntInf.int * (int * IntInf.int) list =
    let
      val k = Vector.length lits
      fun go (i, shift, acc) =
        if i >= k then (shift, acc)
        else
          let
            val l = Vector.sub (lits, i)
            val c = Vector.sub (coeffs, i)
          in
            if c = zero then go (i + 1, shift, acc)
            else
              let val v = litVar l
              in
                if l > 0 then
                  go (i + 1, shift, IntMap.insertWith IntInf.+ (acc, v, c))
                else
                  (* c * (1 - x_v) = c - c * x_v *)
                  go (i + 1, IntInf.+ (shift, c), IntMap.insertWith IntInf.+ (acc, v, IntInf.~ c))
              end
          end
      val (shift, m) = go (0, zero, IntMap.empty)
      val terms = List.filter (fn (_, c) => c <> zero) (IntMap.toList m)
    in
      (shift, terms)
    end

  fun toCpModel (lim : L.t) (prob : problem) : M.t =
    let
      val () = L.validate lim
      val () =
        case validate prob of
          SOME msg => E.fail (E.InvalidModel, "Bop.toCpModel: " ^ msg)
        | NONE => ()
      val nv = #numVars prob
      val nc = List.length (#constraints prob)
      val () =
        if nv > #maxVars lim then
          E.fail (E.LimitExceeded, "Bop problem numVars exceeds maxVars")
        else if nc > #maxConstraints lim then
          E.fail (E.LimitExceeded, "Bop problem constraint count exceeds maxConstraints")
        else ()

      val m0 = M.withLimits (lim, M.withName (#name prob, M.empty ()))
      val vNames = #varNames prob
      val hasNames = Vector.length vNames = nv
      fun addVars (i, m) =
        if i >= nv then m
        else
          let
            val vname = if hasNames then Vector.sub (vNames, i) else "x" ^ Int.toString i
            val (_, m') = M.addBoolVar vname m
          in addVars (i + 1, m') end
      val m1 = addVars (0, m0)

      fun addCons ([], m) = m
        | addCons (c :: rest, m) =
            let
              val (shift, terms) = canonicalizeLinear (#literals c, #coefficients c)
              val loB =
                case #lowerBound c of
                  NONE => FdDomain.NegInf
                | SOME lb => FdDomain.Finite (IntInf.- (lb, shift))
              val hiB =
                case #upperBound c of
                  NONE => FdDomain.PosInf
                | SOME ub => FdDomain.Finite (IntInf.- (ub, shift))
              val dom = FdDomain.interval (loB, hiB)
              val vs = Vector.fromList (List.map #1 terms)
              val cs = Vector.fromList (List.map #2 terms)
              val (_, m') =
                M.addConstraintWith {
                  name = #name c,
                  enforcementLiterals = [],
                  kind = M.Linear {vars = vs, coeffs = cs, domain = dom}
                } m
            in addCons (rest, m') end
      val m2 = addCons (#constraints prob, m1)

      val m3 =
        case #objective prob of
          NONE => m2
        | SOME {literals, coefficients, offset, scalingFactor} =>
            let
              val (shift, terms) = canonicalizeLinear (literals, coefficients)
              val vs = Vector.fromList (List.map #1 terms)
              val cs = Vector.fromList (List.map #2 terms)
              val sf = effectiveScale scalingFactor
              val off' = offset + intInfToReal shift
            in
              M.setIntObjective {
                vars = vs,
                coeffs = cs,
                offset = off',
                scalingFactor = sf,
                domain = NONE,
                integerBeforeOffset = zero,
                integerAfterOffset = zero,
                integerScalingFactor = zero
              } m2
            end

      val m4 =
        case #assignment prob of
          NONE => m3
        | SOME lits =>
            let
              val pairs =
                Vector.foldr (fn (l, acc) =>
                  (litVar l, if l > 0 then one else zero) :: acc) [] lits
            in M.setSolutionHint pairs m3 end
    in
      m4
    end

  (* ---- Internal Canonical 0-1 Form for Portfolio Solvers ---- *)

  type canon_row = {
    vars : int vector,
    coeffs : IntInf.int vector,
    lb : IntInf.int option,
    ub : IntInf.int option
  }

  fun ceilDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    IntInf.~ (IntInf.div (IntInf.~ a, b))

  fun roundToIntInf (x : real) : IntInf.int option =
    if not (Real.isFinite x) orelse Real.abs x > 1.0e15 then NONE
    else
      SOME (IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x))
      handle Overflow => NONE | Domain => NONE

  fun fitsLp (n : IntInf.int) : bool =
    IntInf.<= (IntInf.abs n, maxLpCoeff)

  fun rowFitsLp ({coeffs, lb, ub, ...} : canon_row) : bool =
    Vector.all fitsLp coeffs
    andalso (case lb of NONE => true | SOME v => fitsLp v)
    andalso (case ub of NONE => true | SOME v => fitsLp v)

  (* Exact IntInf dual verification for min c^T x s.t. lb <= A x <= ub, x in [0, 1]^n. *)
  fun verifyLpDual (nv : int,
                    objCoeffs : IntInf.int vector,
                    rows : canon_row vector,
                    yReal : RealVector.vector,
                    negateY : bool) : IntInf.int =
    let
      val m = Vector.length rows
      val rArr = Array.tabulate (nv, fn j => IntInf.* (dualScale, Vector.sub (objCoeffs, j)))
      val rowPart = ref zero
      fun procRow i =
        if i >= m then ()
        else
          let
            val row = Vector.sub (rows, i)
            val yiR0 = if i < RealVector.length yReal then RealVector.sub (yReal, i) else 0.0
            val yiR = if negateY then ~yiR0 else yiR0
            val yiRaw = Option.getOpt (roundToIntInf (yiR * dualScaleReal), zero)
            val yi =
              if IntInf.> (yiRaw, zero) then
                (case #lb row of NONE => zero | SOME _ => yiRaw)
              else if IntInf.< (yiRaw, zero) then
                (case #ub row of NONE => zero | SOME _ => yiRaw)
              else zero
          in
            if yi <> zero then
              let
                val () =
                  if IntInf.> (yi, zero) then
                    rowPart := IntInf.+ (!rowPart, IntInf.* (yi, valOf (#lb row)))
                  else
                    rowPart := IntInf.+ (!rowPart, IntInf.* (yi, valOf (#ub row)))
                val vs = #vars row
                val cs = #coeffs row
                val k = Vector.length vs
                fun subT t =
                  if t >= k then ()
                  else
                    let
                      val j = Vector.sub (vs, t)
                      val a = Vector.sub (cs, t)
                    in
                      Array.update (rArr, j, IntInf.- (Array.sub (rArr, j), IntInf.* (yi, a)));
                      subT (t + 1)
                    end
              in subT 0 end
            else ();
            procRow (i + 1)
          end
      val () = procRow 0
      fun sumCols (j, acc) =
        if j >= nv then acc
        else
          let val rj = Array.sub (rArr, j)
          in
            if IntInf.< (rj, zero) then sumCols (j + 1, IntInf.+ (acc, rj))
            else sumCols (j + 1, acc)
          end
      val numLB = sumCols (0, !rowPart)
    in
      ceilDiv (numLB, dualScale)
    end

  fun solveLpRelaxation (nv : int,
                         objCoeffs : IntInf.int vector,
                         rows : canon_row vector)
      : (RealVector.vector * IntInf.int) option =
    if nv <= 0 orelse nv > 1000 orelse Vector.length rows > 2000 then NONE
    else if not (Vector.all fitsLp objCoeffs) then NONE
    else
      let
        val lpRows =
          Vector.fromList
            (Vector.foldr (fn (r, acc) =>
              if rowFitsLp r andalso Vector.length (#vars r) > 0 then r :: acc else acc) [] rows)
      in
        if Vector.length lpRows = 0 then
          (* Unconstrained 0-1 LP: exact analytical optimum. *)
          let
            val xStar = RealVector.tabulate (nv, fn j =>
              if IntInf.< (Vector.sub (objCoeffs, j), zero) then 1.0 else 0.0)
            val lb = Vector.foldl (fn (c, acc) =>
              if IntInf.< (c, zero) then IntInf.+ (acc, c) else acc) zero objCoeffs
          in
            SOME (xStar, lb)
          end
        else
          let
            val objTerms =
              let
                fun go (j, acc) =
                  if j >= nv then acc
                  else
                    let val c = Vector.sub (objCoeffs, j)
                    in if c = zero then go (j + 1, acc) else go (j + 1, (j, intInfToReal c) :: acc) end
              in go (0, []) end
            val m0 = OptModel.setSense (OptLp.Minimize, OptModel.empty ())
            val m1 =
              OptModel.addVars {
                count = nv, names = NONE,
                lower = 0.0, upper = 1.0, kind = OptModel.Continuous
              } m0
            val m2 = OptModel.setLinObjSparse {coeffs = objTerms, offset = 0.0} m1
            val m3 =
              Vector.foldl (fn ({vars, coeffs, lb, ub}, acc) =>
                let
                  val k = Vector.length vars
                  val terms = List.tabulate (k, fn i =>
                    (Vector.sub (vars, i), intInfToReal (Vector.sub (coeffs, i))))
                  val rLo = case lb of NONE => Real.negInf | SOME v => intInfToReal v
                  val rHi = case ub of NONE => Real.posInf | SOME v => intInfToReal v
                in
                  OptModel.addLinCon {name = "", coeffs = terms, lower = rLo, upper = rHi} acc
                end) m2 lpRows
            val m4 = OptModel.setOption ("method", OptModel.OptString "simplex") m3
            val m5 = OptModel.setOption ("maxIter", OptModel.OptInt 500) m4
            val m6 = OptModel.setOption ("tolFeas", OptModel.OptReal 1.0e~7) m5
            val m7 = OptModel.setOption ("tolOpt", OptModel.OptReal 1.0e~7) m6
          in
            (case OptModel.solveConic m7 of
               sol =>
                 (case #status sol of
                    OptLp.Optimal =>
                      let
                        val lb1 = verifyLpDual (nv, objCoeffs, lpRows, #yLin sol, false)
                        val lb2 = verifyLpDual (nv, objCoeffs, lpRows, #yLin sol, true)
                      in
                        SOME (#x sol, IntInf.max (lb1, lb2))
                      end
                  | _ => NONE))
            handle OptError.Error _ => NONE
          end
      end

  fun rowViol (act : IntInf.int, lbOpt : IntInf.int option, ubOpt : IntInf.int option) : IntInf.int =
    let
      val loV =
        case lbOpt of
          NONE => zero
        | SOME lb => if IntInf.< (act, lb) then IntInf.- (lb, act) else zero
      val hiV =
        case ubOpt of
          NONE => zero
        | SOME ub => if IntInf.> (act, ub) then IntInf.- (act, ub) else zero
    in
      IntInf.+ (loV, hiV)
    end

  fun solve (opts : options) (prob : problem) : solution =
    let
      val lim = #limits opts
      val () = L.validate lim
      val () =
        if #maxConflicts opts <= 0 then
          E.fail (E.InvalidConfig, "Bop.solve: maxConflicts must be positive")
        else if #maxIterations opts <= 0 then
          E.fail (E.InvalidConfig, "Bop.solve: maxIterations must be positive")
        else ()
    in
      case validate prob of
        SOME msg =>
          {status = InvalidProblem,
           assignment = Vector.fromList [],
           innerObjective = NONE,
           objectiveValue = 0.0,
           bestBound = 0.0,
           innerLowerBound = NONE,
           info = msg,
           stats = emptyStats}
      | NONE =>
          let
            val nv = #numVars prob
            val nc = List.length (#constraints prob)
            val () =
              if nv > #maxVars lim then
                E.fail (E.LimitExceeded, "Bop.solve: numVars exceeds maxVars")
              else if nc > #maxConstraints lim then
                E.fail (E.LimitExceeded, "Bop.solve: constraint count exceeds maxConstraints")
              else ()
          in
            if nv = 0 then
              let val emptySol = Vector.fromList []
              in
                case checkSolution (prob, emptySol) of
                  NONE =>
                    let
                      val inner = innerObjectiveValue (prob, emptySol)
                      val disp = displayObjective (#objective prob, inner)
                    in
                      {status = Optimal,
                       assignment = emptySol,
                       innerObjective = if isSome (#objective prob) then SOME inner else NONE,
                       objectiveValue = disp,
                       bestBound = disp,
                       innerLowerBound = if isSome (#objective prob) then SOME inner else NONE,
                       info = "trivial 0-variable problem",
                       stats = emptyStats}
                    end
                | SOME msg =>
                    {status = Infeasible,
                     assignment = Vector.fromList [],
                     innerObjective = NONE,
                     objectiveValue = 0.0,
                     bestBound = 0.0,
                     innerLowerBound = NONE,
                     info = msg,
                     stats = emptyStats}
              end
            else
              let
                val hasObj = isSome (#objective prob)
                val rngR = ref (Random.fromSeed (#randomSeed opts))
                fun nextReal () : real =
                  let val (x, g') = Random.real (!rngR) in rngR := g'; x end
                fun nextInt (lo : int, hi : int) : int =
                  let val (k, g') = Random.int (lo, hi) (!rngR) in rngR := g'; k end

                (* Canonicalize constraints and objective onto x_j in {0, 1}. *)
                val (objConst, objCoeffs) =
                  case #objective prob of
                    NONE => (zero, Vector.tabulate (nv, fn _ => zero))
                  | SOME {literals, coefficients, ...} =>
                      let
                        val (sh, ts) = canonicalizeLinear (literals, coefficients)
                        val arr = Array.array (nv, zero)
                        val () = List.app (fn (v, c) => Array.update (arr, v, c)) ts
                      in
                        (sh, Array.vector arr)
                      end

                val rows : canon_row vector =
                  Vector.fromList (List.map (fn c =>
                    let
                      val (sh, ts) = canonicalizeLinear (#literals c, #coefficients c)
                    in
                      {vars = Vector.fromList (List.map #1 ts),
                       coeffs = Vector.fromList (List.map #2 ts),
                       lb = Option.map (fn lb => IntInf.- (lb, sh)) (#lowerBound c),
                       ub = Option.map (fn ub => IntInf.- (ub, sh)) (#upperBound c)}
                    end) (#constraints prob))
                val nRows = Vector.length rows

                (* Column adjacency for O(deg) local-search flips. *)
                val colAdj : (int * IntInf.int) list vector =
                  let
                    val adj = Array.array (nv, ([] : (int * IntInf.int) list))
                    fun addRow i =
                      if i >= nRows then ()
                      else
                        let
                          val r = Vector.sub (rows, i)
                          val vs = #vars r
                          val cs = #coeffs r
                          val k = Vector.length vs
                          fun addT t =
                            if t >= k then ()
                            else
                              let
                                val v = Vector.sub (vs, t)
                                val a = Vector.sub (cs, t)
                              in
                                Array.update (adj, v, (i, a) :: Array.sub (adj, v));
                                addT (t + 1)
                              end
                        in addT 0; addRow (i + 1) end
                    val () = addRow 0
                  in
                    Array.vector adj
                  end

                (* Trivial sound lower bound on inner objective. *)
                val trivLb =
                  Vector.foldl (fn (c, acc) =>
                    if IntInf.< (c, zero) then IntInf.+ (acc, c) else acc) objConst objCoeffs

                (* Shared deterministic portfolio state. *)
                val bestSolR = ref (NONE : bool vector option)
                val bestInnerR = ref (NONE : IntInf.int option)
                val bestLbR = ref (if hasObj then SOME trivLb else NONE)
                val provenInfR = ref false
                val provenOptR = ref false
                val satCallsR = ref 0
                val lpSolvesR = ref 0
                val lsStepsR = ref 0
                val lnsRoundsR = ref 0
                val compNodesR = ref 0
                val conflictsR = ref 0

                fun checkGapClosed () =
                  case (!bestInnerR, !bestLbR) of
                    (SOME bi, SOME bl) =>
                      if IntInf.<= (bi, bl) then provenOptR := true else ()
                  | _ => ()

                fun updateLb (lb : IntInf.int) =
                  if not hasObj then ()
                  else
                    (case !bestLbR of
                       NONE => bestLbR := SOME lb
                     | SOME prev => if IntInf.> (lb, prev) then bestLbR := SOME lb else ();
                     checkGapClosed ())

                fun recordCandidate (sol : bool vector) : bool =
                  case checkSolution (prob, sol) of
                    SOME _ => false
                  | NONE =>
                      let
                        val inner = innerObjectiveValue (prob, sol)
                        val improved =
                          case !bestInnerR of
                            NONE => true
                          | SOME prev => IntInf.< (inner, prev)
                      in
                        if improved then
                          (bestSolR := SOME sol;
                           bestInnerR := SOME inner;
                           if not hasObj then provenOptR := true else checkGapClosed ();
                           true)
                        else false
                      end

                (* Check initial assignment if complete. *)
                val () =
                  case #assignment prob of
                    NONE => ()
                  | SOME lits =>
                      if Vector.length lits = nv then
                        let
                          val arr = Array.array (nv, false)
                          val () = Vector.app (fn l => Array.update (arr, litVar l, l > 0)) lits
                        in ignore (recordCandidate (Array.vector arr)) end
                      else ()

                (* ---- Guided Local Search & Repair Helper ---- *)
                fun runLocalSearch (initSol : bool vector, stepBudget : int) : unit =
                  if !provenOptR orelse !provenInfR orelse stepBudget <= 0 then ()
                  else
                    let
                      val cur = Array.tabulate (nv, fn j => Vector.sub (initSol, j))
                      val acts = Array.tabulate (nRows, fn i =>
                        let
                          val r = Vector.sub (rows, i)
                          val vs = #vars r
                          val cs = #coeffs r
                          val k = Vector.length vs
                          fun s (t, acc) =
                            if t >= k then acc
                            else
                              let val v = Vector.sub (vs, t)
                              in
                                if Array.sub (cur, v) then s (t + 1, IntInf.+ (acc, Vector.sub (cs, t)))
                                else s (t + 1, acc)
                              end
                        in s (0, zero) end)
                      val curObjR = ref (
                        let
                          fun go (j, acc) =
                            if j >= nv then acc
                            else if Array.sub (cur, j) then go (j + 1, IntInf.+ (acc, Vector.sub (objCoeffs, j)))
                            else go (j + 1, acc)
                        in go (0, objConst) end)
                      val weights = Array.array (nRows, one)
                      val tabuUntil = Array.array (nv, 0)

                      fun totalUnweightedViol () : IntInf.int =
                        let
                          fun go (i, acc) =
                            if i >= nRows then acc
                            else
                              let val r = Vector.sub (rows, i)
                              in go (i + 1, IntInf.+ (acc, rowViol (Array.sub (acts, i), #lb r, #ub r))) end
                        in go (0, zero) end

                      fun evalFlip (j : int) : IntInf.int * IntInf.int =
                        let
                          val wasTrue = Array.sub (cur, j)
                          val sign = if wasTrue then IntInf.~ one else one
                          val dObj = IntInf.* (sign, Vector.sub (objCoeffs, j))
                          fun accDelta ([], dWViol) = dWViol
                            | accDelta ((ri, a) :: rest, dWViol) =
                                let
                                  val r = Vector.sub (rows, ri)
                                  val oldAct = Array.sub (acts, ri)
                                  val newAct = IntInf.+ (oldAct, IntInf.* (sign, a))
                                  val oldV = rowViol (oldAct, #lb r, #ub r)
                                  val newV = rowViol (newAct, #lb r, #ub r)
                                  val w = Array.sub (weights, ri)
                                in
                                  accDelta (rest, IntInf.+ (dWViol, IntInf.* (w, IntInf.- (newV, oldV))))
                                end
                        in
                          (accDelta (Vector.sub (colAdj, j), zero), dObj)
                        end

                      fun applyFlip (j : int, step : int) : unit =
                        let
                          val wasTrue = Array.sub (cur, j)
                          val sign = if wasTrue then IntInf.~ one else one
                          val () = Array.update (cur, j, not wasTrue)
                          val () = curObjR := IntInf.+ (!curObjR, IntInf.* (sign, Vector.sub (objCoeffs, j)))
                          val () = Array.update (tabuUntil, j, step + Int.min (5, Int.max (2, nv div 5)))
                        in
                          List.app (fn (ri, a) =>
                            Array.update (acts, ri, IntInf.+ (Array.sub (acts, ri), IntInf.* (sign, a))))
                            (Vector.sub (colAdj, j))
                        end

                      fun bumpWeights () : unit =
                        let
                          fun go i =
                            if i >= nRows then ()
                            else
                              let val r = Vector.sub (rows, i)
                              in
                                if IntInf.> (rowViol (Array.sub (acts, i), #lb r, #ub r), zero) then
                                  Array.update (weights, i, IntInf.+ (Array.sub (weights, i), one))
                                else ();
                                go (i + 1)
                              end
                        in go 0 end

                      fun stepLoop step =
                        if step >= stepBudget orelse !provenOptR then ()
                        else
                          let
                            val vNow = totalUnweightedViol ()
                            val () = lsStepsR := !lsStepsR + 1
                          in
                            if vNow = zero then
                              let
                                val _ = recordCandidate (Array.vector cur)
                              in
                                if !provenOptR orelse not hasObj then ()
                                else
                                  (* Look for feasible improving 1-flip move *)
                                  let
                                    fun findBestFeas (j, bestJ, bestDObj) =
                                      if j >= nv then (bestJ, bestDObj)
                                      else
                                        let val (dV, dO) = evalFlip j
                                        in
                                          if dV = zero andalso IntInf.< (dO, bestDObj) then
                                            findBestFeas (j + 1, j, dO)
                                          else findBestFeas (j + 1, bestJ, bestDObj)
                                        end
                                    val (bj, bdo) = findBestFeas (0, ~1, zero)
                                  in
                                    if bj >= 0 andalso IntInf.< (bdo, zero) then
                                      (applyFlip (bj, step); stepLoop (step + 1))
                                    else
                                      (* Perturb one improving variable to explore beyond local opt *)
                                      let
                                        fun findImprove (j, bestJ, bestDO, bestDV) =
                                          if j >= nv then bestJ
                                          else
                                            let val (dV, dO) = evalFlip j
                                            in
                                              if IntInf.< (dO, zero) andalso Array.sub (tabuUntil, j) <= step then
                                                if bestJ < 0 orelse IntInf.< (dV, bestDV)
                                                   orelse (dV = bestDV andalso IntInf.< (dO, bestDO)) then
                                                  findImprove (j + 1, j, dO, dV)
                                                else findImprove (j + 1, bestJ, bestDO, bestDV)
                                              else findImprove (j + 1, bestJ, bestDO, bestDV)
                                            end
                                        val pj = findImprove (0, ~1, zero, zero)
                                      in
                                        if pj >= 0 then (applyFlip (pj, step); stepLoop (step + 1))
                                        else ()
                                      end
                                  end
                              end
                            else
                              (* Infeasible: choose move minimizing weighted violation, tie-break by objective *)
                              let
                                fun scan (j, bestJ, bestDV, bestDO) =
                                  if j >= nv then (bestJ, bestDV)
                                  else
                                    let
                                      val (dV, dO) = evalFlip j
                                      val isTabu = Array.sub (tabuUntil, j) > step
                                      val aspiration = IntInf.< (dV, zero) andalso IntInf.<= (IntInf.+ (vNow, dV), zero)
                                    in
                                      if isTabu andalso not aspiration then
                                        scan (j + 1, bestJ, bestDV, bestDO)
                                      else if bestJ < 0 orelse IntInf.< (dV, bestDV)
                                              orelse (dV = bestDV andalso IntInf.< (dO, bestDO)) then
                                        scan (j + 1, j, dV, dO)
                                      else scan (j + 1, bestJ, bestDV, bestDO)
                                    end
                                val (bj, bdv) = scan (0, ~1, zero, zero)
                                val chosen =
                                  if bj >= 0 then bj
                                  else nextInt (0, nv - 1)
                              in
                                if IntInf.>= (bdv, zero) then bumpWeights () else ();
                                applyFlip (chosen, step);
                                stepLoop (step + 1)
                              end
                          end
                    in
                      stepLoop 0
                    end

                (* ---- Phase 1: LP Relaxation + Dual Bound + Randomized Rounding ---- *)
                val lpPrimalR = ref (NONE : RealVector.vector option)
                val () =
                  if #useLp opts andalso not (!provenOptR) then
                    (lpSolvesR := !lpSolvesR + 1;
                     case solveLpRelaxation (nv, objCoeffs, rows) of
                       NONE => ()
                     | SOME (xStar, dualLb) =>
                         let
                           val () = lpPrimalR := SOME xStar
                           val () = updateLb (IntInf.+ (objConst, dualLb))
                           (* Deterministic nearest rounding *)
                           val nearSol = Vector.tabulate (nv, fn j => RealVector.sub (xStar, j) >= 0.5)
                           val _ = recordCandidate nearSol
                           (* Threshold & randomized rounding trials *)
                           fun tryThresh t =
                             let val s = Vector.tabulate (nv, fn j => RealVector.sub (xStar, j) >= t)
                             in ignore (recordCandidate s) end
                           val () = if not (!provenOptR) then (tryThresh 0.25; tryThresh 0.75) else ()
                           fun randRounds k =
                             if k <= 0 orelse !provenOptR then ()
                             else
                               let
                                 val cand = Vector.tabulate (nv, fn j =>
                                   let val p = RealVector.sub (xStar, j)
                                   in
                                     if p <= 1.0e~6 then false
                                     else if p >= 1.0 - 1.0e~6 then true
                                     else nextReal () < p
                                   end)
                                 val _ = recordCandidate cand
                               in randRounds (k - 1) end
                         in
                           randRounds 12
                         end)
                  else ()

                (* ---- Phase 2: Initial Guided Local Search ---- *)
                val () =
                  if #useLocalSearch opts andalso not (!provenOptR) then
                    let
                      val lsBud = Int.max (1, #maxIterations opts div 2)
                      val start1 =
                        case (!bestSolR, !lpPrimalR) of
                          (SOME s, _) => s
                        | (NONE, SOME xStar) =>
                            Vector.tabulate (nv, fn j => RealVector.sub (xStar, j) >= 0.5)
                        | (NONE, NONE) =>
                            Vector.tabulate (nv, fn j => IntInf.< (Vector.sub (objCoeffs, j), zero))
                      val () = runLocalSearch (start1, lsBud)
                      val () =
                        if not (!provenOptR) andalso not (isSome (!bestSolR)) then
                          let
                            val randStart = Vector.tabulate (nv, fn _ => nextReal () < 0.5)
                          in runLocalSearch (randStart, Int.max (1, #maxIterations opts - lsBud)) end
                        else ()
                    in () end
                  else ()

                (* ---- Phase 3: SatCore + SatPb Feasibility / Exact PB Subsolver ---- *)
                val () =
                  if #useSat opts andalso not (!provenOptR) andalso not (!provenInfR)
                     andalso nv <= 200 andalso nRows <= 500 then
                    let
                      val satBudget = Int.max (100, Int.min (#maxConflicts opts div 3, 2000))
                      val satLim : SatCore.limits = {
                        maxVars = Int.min (20000, Int.max (2000, nv * 64)),
                        maxClauses = Int.min (100000, Int.max (10000, nRows * 128 + nv * 64)),
                        maxTotalLits = Int.min (400000, Int.max (40000, nRows * 512 + nv * 128)),
                        maxConflicts = satBudget,
                        maxDecisions = satBudget * 8,
                        maxBytes = #maxBytes lim
                      }
                      val satOpts : SatCore.options = {
                        restarts = SatCore.GlucoseLbd {window = 50, ratio = 1.25},
                        inprocessing = true,
                        phaseSaving = true,
                        proofMode = SatCore.LogNone,
                        limits = satLim
                      }
                      val pbCons =
                        List.concat (List.map (fn c =>
                          let
                            val ts = List.tabulate (Vector.length (#literals c), fn i =>
                              (Vector.sub (#coefficients c, i), Vector.sub (#literals c, i)))
                          in
                            case (#lowerBound c, #upperBound c) of
                              (SOME lb, SOME ub) =>
                                if lb = ub then [{terms = ts, rel = SatPb.Eq, rhs = lb}]
                                else [{terms = ts, rel = SatPb.Ge, rhs = lb},
                                      {terms = ts, rel = SatPb.Le, rhs = ub}]
                            | (SOME lb, NONE) => [{terms = ts, rel = SatPb.Ge, rhs = lb}]
                            | (NONE, SOME ub) => [{terms = ts, rel = SatPb.Le, rhs = ub}]
                            | (NONE, NONE) => []
                          end) (#constraints prob))
                      (* Normalize objective terms so every coefficient passed to SatPb is positive. *)
                      val (pbObjShift, pbObjTerms) =
                        case #objective prob of
                          NONE => (zero, [])
                        | SOME {literals, coefficients, ...} =>
                            let
                              val k = Vector.length literals
                              fun go (i, sh, acc) =
                                if i >= k then (sh, List.rev acc)
                                else
                                  let
                                    val c = Vector.sub (coefficients, i)
                                    val l = Vector.sub (literals, i)
                                  in
                                    if c = zero then go (i + 1, sh, acc)
                                    else if IntInf.> (c, zero) then go (i + 1, sh, (c, l) :: acc)
                                    else go (i + 1, IntInf.+ (sh, c), (IntInf.~ c, notLit l) :: acc)
                                  end
                            in go (0, zero, []) end
                      val pbProb : SatPb.pb_problem = {
                        numVars = nv,
                        objective = pbObjTerms,
                        constraints = pbCons
                      }
                      fun modelToBoolVec (m : SatCore.model) : bool vector =
                        let
                          val arr = Array.array (nv, false)
                          val () = List.app (fn (v, b) =>
                            if v >= 1 andalso v <= nv then Array.update (arr, v - 1, b) else ()) m
                        in Array.vector arr end
                      val () = satCallsR := !satCallsR + 1
                    in
                      (case SatPb.solve satOpts pbProb of
                         SatPb.PbOptimal {model, conflicts, ...} =>
                           (conflictsR := !conflictsR + conflicts;
                            if recordCandidate (modelToBoolVec model) orelse isSome (!bestSolR) then
                              (provenOptR := true;
                               case !bestInnerR of SOME bi => updateLb bi | NONE => ())
                            else ())
                       | SatPb.PbFeasible {model, bestBound, conflicts, ...} =>
                           (conflictsR := !conflictsR + conflicts;
                            ignore (recordCandidate (modelToBoolVec model));
                            updateLb (IntInf.+ (pbObjShift, bestBound)))
                       | SatPb.PbUnsat {conflicts} =>
                           (conflictsR := !conflictsR + conflicts;
                            if not (isSome (!bestSolR)) then provenInfR := true else ())
                       | SatPb.PbUnknown {conflicts, ...} =>
                           conflictsR := !conflictsR + conflicts)
                      handle SatError.Error _ => ()
                    end
                  else ()

                (* ---- Phase 4: LNS Incumbent Improvement ---- *)
                val () =
                  if #useLns opts andalso hasObj andalso not (!provenOptR) andalso not (!provenInfR)
                     andalso isSome (!bestSolR) andalso nv >= 4 then
                    let
                      val baseCp = toCpModel lim prob
                      val lnsConf = Int.max (50, Int.min (300, #maxConflicts opts div 10))
                      val lnsLim : L.t = {
                        maxVars = #maxVars lim,
                        maxConstraints = #maxConstraints lim + 2,
                        maxBoolLiterals = #maxBoolLiterals lim,
                        maxDomainIntervals = #maxDomainIntervals lim,
                        maxConflicts = lnsConf,
                        maxBranches = lnsConf * 4,
                        maxLpSolves = Int.min (8, #maxLpSolves lim),
                        maxPresolvePasses = Int.min (4, #maxPresolvePasses lim),
                        maxBytes = #maxBytes lim
                      }
                      val nRounds = Int.min (4, Int.max (1, nv div 4))
                      fun lnsLoop r =
                        if r >= nRounds orelse !provenOptR then ()
                        else
                          let
                            val curBest = valOf (!bestSolR)
                            val curInner = valOf (!bestInnerR)
                            val freeCnt = Int.min (nv, Int.max (4, (nv * 3) div 5))
                            val freeArr = Array.array (nv, false)
                            fun pickFree k =
                              if k <= 0 then ()
                              else
                                (Array.update (freeArr, nextInt (0, nv - 1), true);
                                 pickFree (k - 1))
                            val () = pickFree freeCnt
                            fun fixModel (j, m) =
                              if j >= nv then m
                              else if Array.sub (freeArr, j) then fixModel (j + 1, m)
                              else
                                let val v = if Vector.sub (curBest, j) then one else zero
                                in fixModel (j + 1, M.setVarDomain (j, FdDomain.singleton v) m) end
                            val mFixed = fixModel (0, M.withLimits (lnsLim, baseCp))
                            (* Require strict improvement: innerObj <= curInner - 1 *)
                            val objTerms =
                              let
                                fun go (j, vs, cs) =
                                  if j >= nv then (vs, cs)
                                  else
                                    let val c = Vector.sub (objCoeffs, j)
                                    in if c = zero then go (j + 1, vs, cs) else go (j + 1, j :: vs, c :: cs) end
                              in go (0, [], []) end
                            val rhsStrict = IntInf.- (IntInf.- (curInner, one), objConst)
                            val (_, mStrict) =
                              M.addLinear {
                                vars = #1 objTerms,
                                coeffs = #2 objTerms,
                                domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite rhsStrict)
                              } mFixed
                            val cpOpts : S.options = {
                              presolve = true,
                              symmetry = false,
                              probing = false,
                              useLp = false,
                              useCuts = false,
                              maxCutRounds = 0,
                              searchBranching = S.AutomaticSearch,
                              enumerateAllSolutions = false,
                              maxSolutions = NONE,
                              fillTightenedDomains = false,
                              randomSeed = Word64.+ (#randomSeed opts, Word64.fromInt (r + 17)),
                              limits = lnsLim
                            }
                            val () = lnsRoundsR := !lnsRoundsR + 1
                            val resp = S.solve cpOpts mStrict
                            val () = conflictsR := !conflictsR + (IntInf.toInt (#numConflicts (#stats resp)) handle Overflow => 0)
                            val () =
                              case #status resp of
                                S.Optimal =>
                                  let
                                    val solB = Vector.tabulate (nv, fn j => Vector.sub (#solution resp, j) <> zero)
                                    val _ = recordCandidate solB
                                  in () end
                              | S.Feasible =>
                                  let
                                    val solB = Vector.tabulate (nv, fn j => Vector.sub (#solution resp, j) <> zero)
                                    val _ = recordCandidate solB
                                  in () end
                              | _ => ()
                          in
                            lnsLoop (r + 1)
                          end
                    in
                      lnsLoop 0
                    end
                  else ()

                (* ---- Phase 5: Complete CpSolver Proof Fallback ---- *)
                val () =
                  if #useComplete opts andalso not (!provenOptR) andalso not (!provenInfR)
                     andalso !conflictsR < #maxConflicts opts then
                    let
                      val remConf = Int.max (1, #maxConflicts opts - !conflictsR)
                      val cpLim : L.t = {
                        maxVars = #maxVars lim,
                        maxConstraints = #maxConstraints lim,
                        maxBoolLiterals = #maxBoolLiterals lim,
                        maxDomainIntervals = #maxDomainIntervals lim,
                        maxConflicts = Int.min (remConf, #maxConflicts lim),
                        maxBranches = #maxBranches lim,
                        maxLpSolves = #maxLpSolves lim,
                        maxPresolvePasses = #maxPresolvePasses lim,
                        maxBytes = #maxBytes lim
                      }
                      val baseCp = toCpModel cpLim prob
                      val cpModel =
                        case !bestSolR of
                          NONE => baseCp
                        | SOME sol =>
                            let
                              val pairs = List.tabulate (nv, fn j =>
                                (j, if Vector.sub (sol, j) then one else zero))
                            in M.setSolutionHint pairs baseCp end
                      val cpOpts : S.options = {
                        presolve = true,
                        symmetry = true,
                        probing = true,
                        useLp = #useLp opts,
                        useCuts = #useLp opts,
                        maxCutRounds = if #useLp opts then 4 else 0,
                        searchBranching = S.AutomaticSearch,
                        enumerateAllSolutions = false,
                        maxSolutions = NONE,
                        fillTightenedDomains = false,
                        randomSeed = #randomSeed opts,
                        limits = cpLim
                      }
                      val resp = S.solve cpOpts cpModel
                      val st = #stats resp
                      val () = compNodesR := !compNodesR + (IntInf.toInt (#numBranches st) handle Overflow => 0)
                      val () = conflictsR := !conflictsR + (IntInf.toInt (#numConflicts st) handle Overflow => 0)
                      val () =
                        case #innerObjectiveLowerBound resp of
                          NONE => ()
                        | SOME lb =>
                            let
                              val (sh, _) =
                                case #objective prob of
                                  NONE => (zero, [])
                                | SOME {literals, coefficients, ...} =>
                                    canonicalizeLinear (literals, coefficients)
                            in updateLb (IntInf.+ (lb, sh)) end
                    in
                      case #status resp of
                        S.Optimal =>
                          let
                            val solB = Vector.tabulate (nv, fn j => Vector.sub (#solution resp, j) <> zero)
                            val _ = recordCandidate solB
                          in
                            provenOptR := true;
                            case !bestInnerR of SOME bi => updateLb bi | NONE => ()
                          end
                      | S.Feasible =>
                          let
                            val solB = Vector.tabulate (nv, fn j => Vector.sub (#solution resp, j) <> zero)
                          in ignore (recordCandidate solB) end
                      | S.Infeasible =>
                          if not (isSome (!bestSolR)) then provenInfR := true else ()
                      | _ => ()
                    end
                  else ()

                val finalStats : stats = {
                  satCalls = !satCallsR,
                  lpSolves = !lpSolvesR,
                  lsSteps = !lsStepsR,
                  lnsRounds = !lnsRoundsR,
                  completeNodes = !compNodesR,
                  conflicts = !conflictsR
                }
              in
                if !provenInfR then
                  {status = Infeasible,
                   assignment = Vector.fromList [],
                   innerObjective = NONE,
                   objectiveValue = 0.0,
                   bestBound = 0.0,
                   innerLowerBound = NONE,
                   info = "proven infeasible",
                   stats = finalStats}
                else
                  case (!bestSolR, !bestInnerR) of
                    (SOME sol, SOME inner) =>
                      let
                        val st = if !provenOptR then Optimal else Feasible
                        val dispObj = displayObjective (#objective prob, inner)
                        val lbOpt = if !provenOptR then SOME inner else !bestLbR
                        val dispBnd =
                          case lbOpt of
                            NONE => 0.0
                          | SOME lb => displayObjective (#objective prob, lb)
                      in
                        {status = st,
                         assignment = sol,
                         innerObjective = if hasObj then SOME inner else NONE,
                         objectiveValue = dispObj,
                         bestBound = dispBnd,
                         innerLowerBound = if hasObj then lbOpt else NONE,
                         info = if !provenOptR then "proven optimal" else "feasible incumbent found",
                         stats = finalStats}
                      end
                  | _ =>
                      let
                        val dispBnd =
                          case !bestLbR of
                            NONE => 0.0
                          | SOME lb => displayObjective (#objective prob, lb)
                      in
                        {status = Unknown,
                         assignment = Vector.fromList [],
                         innerObjective = NONE,
                         objectiveValue = 0.0,
                         bestBound = dispBnd,
                         innerLowerBound = !bestLbR,
                         info = "budget exhausted without solution",
                         stats = finalStats}
                      end
              end
          end
    end
end
