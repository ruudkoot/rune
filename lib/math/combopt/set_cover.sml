(* Immutable weighted and capacitated Set Cover modeling, heuristics, CFT, and exact solvers.

   Implements: SET_COVER *)
structure SetCover :> SET_COVER =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  type capacity_term = {
    subset : int,
    element : int,
    weight : IntInf.int
  }

  type capacity_constraint = {
    terms : capacity_term vector,
    minCapacity : IntInf.int option,
    maxCapacity : IntInf.int option
  }

  datatype status =
      Undefined
    | Optimal
    | Feasible
    | Infeasible
    | Invalid

  datatype solver_kind =
      Trivial
    | Random
    | Greedy
    | LazyElementDegree
    | ElementDegreeScaledGreedy
    | SteepestSearch
    | GuidedLocalSearch
    | GuidedTabuSearch
    | Cft
    | ExactMilp
    | ExactCpSat

  type cft_options = {
    maxSubgradientIters : int,
    initialStepSize : real,
    maxPricingRounds : int,
    maxCoreMultiplier : int
  }

  type options = {
    solver : solver_kind,
    maxIterations : int,
    glsLambda : real,
    tabuTenure : int,
    pruneAfter : bool,
    cft : cft_options,
    limits : CombOptLimits.t
  }

  type solution = {
    status : status,
    selected : bool vector,
    selectedSubsets : int list,
    cost : real,
    lowerBound : real,
    isOptimal : bool,
    isUnicost : bool,
    cardinality : int,
    algorithmName : string,
    iterations : int
  }

  type model_view = {
    name : string,
    numElements : int,
    numSubsets : int,
    subsetCosts : real vector,
    subsets : int vector vector,
    elementRows : int vector vector,
    capacities : capacity_constraint vector,
    isUnicost : bool,
    limits : CombOptLimits.t
  }

  type check_report = {
    feasible : bool,
    cost : real,
    uncoveredElements : int list,
    violatedCapacities : int list,
    violations : string list
  }

  type model = model_view

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  fun ii (n : int) : IntInf.int = IntInf.fromInt n
  fun infToReal (x : IntInf.int) : real = Rational.toReal (Rational.fromIntInf x)

  val defaultCftOptions : cft_options = {
    maxSubgradientIters = 200,
    initialStepSize = 1.0,
    maxPricingRounds = 3,
    maxCoreMultiplier = 5
  }

  val defaultOptions : options = {
    solver = Cft,
    maxIterations = 500,
    glsLambda = 0.25,
    tabuTenure = 7,
    pruneAfter = true,
    cft = defaultCftOptions,
    limits = L.default
  }

  fun statusToString st =
    case st of
      Undefined => "UNDEFINED"
    | Optimal => "OPTIMAL"
    | Feasible => "FEASIBLE"
    | Infeasible => "INFEASIBLE"
    | Invalid => "INVALID"

  fun solverToString k =
    case k of
      Trivial => "TRIVIAL"
    | Random => "RANDOM"
    | Greedy => "GREEDY"
    | LazyElementDegree => "LAZY_ELEMENT_DEGREE"
    | ElementDegreeScaledGreedy => "ELEMENT_DEGREE_SCALED_GREEDY"
    | SteepestSearch => "STEEPEST_SEARCH"
    | GuidedLocalSearch => "GUIDED_LOCAL_SEARCH"
    | GuidedTabuSearch => "GUIDED_TABU_SEARCH"
    | Cft => "CFT"
    | ExactMilp => "EXACT_MILP"
    | ExactCpSat => "EXACT_CP_SAT"

  fun buildElementRows (numElems : int, cols : int vector vector) : int vector vector =
    let
      val buckets = Array.array (numElems, [] : int list)
      val ns = Vector.length cols
      fun fillS s =
        if s < 0 then ()
        else
          let
            val col = Vector.sub (cols, s)
            val () = Vector.app (fn e =>
              Array.update (buckets, e, s :: Array.sub (buckets, e))) col
          in fillS (s - 1) end
      val () = fillS (ns - 1)
    in
      Vector.tabulate (numElems, fn e => Vector.fromList (Array.sub (buckets, e)))
    end

  fun computeUnicost (costs : real vector) : bool =
    let
      val n = Vector.length costs
      fun go i =
        if i >= n then true
        else Real.== (Vector.sub (costs, i), 1.0) andalso go (i + 1)
    in go 0 end

  fun validateCapacity (numSubsets : int, numElems : int, cap : capacity_constraint) : capacity_constraint =
    let
      val () =
        case (#minCapacity cap, #maxCapacity cap) of
          (NONE, NONE) => E.fail (E.InvalidModel, "capacity constraint must set minCapacity or maxCapacity")
        | (SOME lo, SOME hi) =>
            if IntInf.> (lo, hi) then
              E.fail (E.InvalidModel, "capacity constraint minCapacity exceeds maxCapacity")
            else ()
        | _ => ()
      fun cmpTerm (a : capacity_term, b : capacity_term) : order =
        case Int.compare (#subset a, #subset b) of
          EQUAL => Int.compare (#element a, #element b)
        | ord => ord
      val termList = Vector.foldr op:: [] (#terms cap)
      val () = List.app (fn t =>
        if #subset t < 0 orelse #subset t >= numSubsets then
          E.fail (E.InvalidIndex, "capacity term subset " ^ Int.toString (#subset t) ^ " out of range")
        else if #element t < 0 orelse #element t >= numElems then
          E.fail (E.InvalidIndex, "capacity term element " ^ Int.toString (#element t) ^ " out of range")
        else ()) termList
      val sorted = ListSort.sort cmpTerm termList
      fun checkDup [] = ()
        | checkDup [_] = ()
        | checkDup (a :: (rest as b :: _)) =
            if #subset a = #subset b andalso #element a = #element b then
              E.fail (E.InvalidModel, "duplicate capacity term for subset "
                      ^ Int.toString (#subset a) ^ " element " ^ Int.toString (#element a))
            else checkDup rest
      val () = checkDup sorted
    in
      {terms = Vector.fromList sorted,
       minCapacity = #minCapacity cap,
       maxCapacity = #maxCapacity cap}
    end

  fun empty () : model = {
    name = "SetCoverModel",
    numElements = 0,
    numSubsets = 0,
    subsetCosts = Vector.fromList [],
    subsets = Vector.fromList [],
    elementRows = Vector.fromList [],
    capacities = Vector.fromList [],
    isUnicost = true,
    limits = L.default
  }

  fun withName (nm : string, m : model) : model = {
    name = nm,
    numElements = #numElements m,
    numSubsets = #numSubsets m,
    subsetCosts = #subsetCosts m,
    subsets = #subsets m,
    elementRows = #elementRows m,
    capacities = #capacities m,
    isUnicost = #isUnicost m,
    limits = #limits m
  }

  fun withLimits (lim : L.t, m : model) : model =
    let
      val () = L.validate lim
      val () =
        if #numSubsets m > #maxSubsets lim then
          E.fail (E.LimitExceeded, "model subset count exceeds maxSubsets")
        else if #numElements m > #maxElements lim then
          E.fail (E.LimitExceeded, "model element count exceeds maxElements")
        else ()
    in
      {name = #name m,
       numElements = #numElements m,
       numSubsets = #numSubsets m,
       subsetCosts = #subsetCosts m,
       subsets = #subsets m,
       elementRows = #elementRows m,
       capacities = #capacities m,
       isUnicost = #isUnicost m,
       limits = lim}
    end

  fun fromSubsets (lim : L.t) {name, numElements = neOpt, subsets = rawSubs, capacities = rawCaps} : model =
    let
      val () = L.validate lim
      val ns = List.length rawSubs
      val () =
        if ns > #maxSubsets lim then
          E.fail (E.LimitExceeded, "subset count " ^ Int.toString ns
                  ^ " exceeds maxSubsets " ^ Int.toString (#maxSubsets lim))
        else ()
      val maxElemSeen = ref ~1
      fun checkSub (cost : real, elems : int list) : real * int vector =
        let
          val () =
            if not (Real.isFinite cost) orelse cost < 0.0 then
              E.fail (E.InvalidModel, "subset cost must be finite and non-negative")
            else ()
          val () = List.app (fn e =>
            if e < 0 then
              E.fail (E.InvalidIndex, "negative element index " ^ Int.toString e)
            else if e > !maxElemSeen then maxElemSeen := e
            else ()) elems
          val dedup = ListSort.sortUnique Int.compare elems
        in
          (cost, Vector.fromList dedup)
        end
      val checked = List.map checkSub rawSubs
      val ne =
        case neOpt of
          SOME k =>
            if k < 0 then E.fail (E.InvalidModel, "negative numElements")
            else if !maxElemSeen >= k then
              E.fail (E.InvalidIndex, "element index " ^ Int.toString (!maxElemSeen)
                      ^ " exceeds declared numElements " ^ Int.toString k)
            else k
        | NONE => !maxElemSeen + 1
      val () =
        if ne > #maxElements lim then
          E.fail (E.LimitExceeded, "element count " ^ Int.toString ne
                  ^ " exceeds maxElements " ^ Int.toString (#maxElements lim))
        else ()
      val costs = Vector.fromList (List.map #1 checked)
      val cols = Vector.fromList (List.map #2 checked)
      val rows = buildElementRows (ne, cols)
      val caps = Vector.fromList (List.map (fn c => validateCapacity (ns, ne, c)) rawCaps)
    in
      {name = name,
       numElements = ne,
       numSubsets = ns,
       subsetCosts = costs,
       subsets = cols,
       elementRows = rows,
       capacities = caps,
       isUnicost = computeUnicost costs,
       limits = lim}
    end

  fun addSubset {cost, elements} (m : model) : int * model =
    let
      val lim = #limits m
      val ns = #numSubsets m
      val () =
        if ns + 1 > #maxSubsets lim then
          E.fail (E.LimitExceeded, "adding subset exceeds maxSubsets")
        else if not (Real.isFinite cost) orelse cost < 0.0 then
          E.fail (E.InvalidModel, "subset cost must be finite and non-negative")
        else ()
      val maxE = List.foldl (fn (e, acc) =>
        if e < 0 then E.fail (E.InvalidIndex, "negative element index " ^ Int.toString e)
        else Int.max (e, acc)) (~1) elements
      val ne = Int.max (#numElements m, maxE + 1)
      val () =
        if ne > #maxElements lim then
          E.fail (E.LimitExceeded, "element count exceeds maxElements")
        else ()
      val newCol = Vector.fromList (ListSort.sortUnique Int.compare elements)
      val newCosts = Vector.concat [#subsetCosts m, Vector.fromList [cost]]
      val newCols = Vector.concat [#subsets m, Vector.fromList [newCol]]
      val newRows = buildElementRows (ne, newCols)
      val m' = {
        name = #name m,
        numElements = ne,
        numSubsets = ns + 1,
        subsetCosts = newCosts,
        subsets = newCols,
        elementRows = newRows,
        capacities = #capacities m,
        isUnicost = #isUnicost m andalso Real.== (cost, 1.0),
        limits = lim
      }
    in
      (ns, m')
    end

  fun addCapacityConstraint (cap : capacity_constraint) (m : model) : model =
    let
      val c = validateCapacity (#numSubsets m, #numElements m, cap)
    in
      {name = #name m,
       numElements = #numElements m,
       numSubsets = #numSubsets m,
       subsetCosts = #subsetCosts m,
       subsets = #subsets m,
       elementRows = #elementRows m,
       capacities = Vector.concat [#capacities m, Vector.fromList [c]],
       isUnicost = #isUnicost m,
       limits = #limits m}
    end

  fun numElements (m : model) = #numElements m
  fun numSubsets (m : model) = #numSubsets m
  fun numNonzeros (m : model) =
    Vector.foldl (fn (col, acc) => acc + Vector.length col) 0 (#subsets m)
  fun isUnicost (m : model) = #isUnicost m
  fun inspect (m : model) = m

  (* Aggregate per-subset weights for each capacity constraint: capWeights[c][s] = sum_{(s,e,w)} w *)
  fun capacitySubsetWeights (m : model) : (int * IntInf.int) list vector =
    Vector.map (fn cap =>
      let
        val mp =
          Vector.foldl (fn (t, acc) =>
            let
              val s = #subset t
              val prev = Option.getOpt (IntMap.find (acc, s), z0)
              val next = IntInf.+ (prev, #weight t)
            in
              if next = z0 then IntMap.remove (acc, s) else IntMap.insert (acc, s, next)
            end) IntMap.empty (#terms cap)
      in IntMap.toList mp end) (#capacities m)

  fun capacityWeightMatrix (m : model) : IntInf.int vector vector =
    let
      val ns = #numSubsets m
      val capLists = capacitySubsetWeights m
    in
      Vector.map (fn pairs =>
        let
          val arr = Array.array (ns, z0)
          val () = List.app (fn (s, w) => Array.update (arr, s, w)) pairs
        in Array.vector arr end) capLists
    end

  fun reducedCosts (m : model, duals : real vector) : real vector =
    if Vector.length duals <> #numElements m then
      E.fail (E.InvalidModel, "dual vector length does not match numElements")
    else
      Vector.tabulate (#numSubsets m, fn j =>
        let
          val c = Vector.sub (#subsetCosts m, j)
          val col = Vector.sub (#subsets m, j)
          val sumD = Vector.foldl (fn (i, acc) => acc + Vector.sub (duals, i)) 0.0 col
        in c - sumD end)

  fun checkSolution (m : model, sel : bool vector) : check_report =
    let
      val ns = #numSubsets m
      val ne = #numElements m
    in
      if Vector.length sel <> ns then
        {feasible = false,
         cost = 0.0,
         uncoveredElements = [],
         violatedCapacities = [],
         violations = ["selection length " ^ Int.toString (Vector.length sel)
                       ^ " does not match numSubsets " ^ Int.toString ns]}
      else
        let
          val cov = Array.array (ne, 0)
          val totCost = ref 0.0
          val () =
            Vector.appi (fn (s, taken) =>
              if taken then
                (totCost := !totCost + Vector.sub (#subsetCosts m, s);
                 Vector.app (fn e => Array.update (cov, e, Array.sub (cov, e) + 1))
                   (Vector.sub (#subsets m, s)))
              else ()) sel
          val uncovRev = ref ([] : int list)
          val () =
            let
              fun lp e =
                if e >= ne then ()
                else
                  (if Array.sub (cov, e) = 0 then uncovRev := e :: !uncovRev else ();
                   lp (e + 1))
            in lp 0 end
          val uncov = List.rev (!uncovRev)
          val violCapRev = ref ([] : int list)
          val violMsgRev = ref ([] : string list)
          val () =
            if not (List.null uncov) then
              violMsgRev := ("uncovered elements count: " ^ Int.toString (List.length uncov)) :: !violMsgRev
            else ()
          val () =
            Vector.appi (fn (ci, cap) =>
              let
                val used =
                  Vector.foldl (fn (t, acc) =>
                    if Vector.sub (sel, #subset t) then IntInf.+ (acc, #weight t) else acc)
                    z0 (#terms cap)
                val badLo =
                  case #minCapacity cap of
                    SOME lo => IntInf.< (used, lo)
                  | NONE => false
                val badHi =
                  case #maxCapacity cap of
                    SOME hi => IntInf.> (used, hi)
                  | NONE => false
              in
                if badLo orelse badHi then
                  (violCapRev := ci :: !violCapRev;
                   violMsgRev := ("capacity constraint #" ^ Int.toString ci
                                  ^ " weight " ^ IntInf.toString used ^ " out of bounds") :: !violMsgRev)
                else ()
              end) (#capacities m)
          val violCaps = List.rev (!violCapRev)
          val violMsgs = List.rev (!violMsgRev)
        in
          {feasible = List.null uncov andalso List.null violCaps,
           cost = !totCost,
           uncoveredElements = uncov,
           violatedCapacities = violCaps,
           violations = violMsgs}
        end
    end

  fun selectionCost (m : model, sel : bool array) : real =
    let
      val ns = #numSubsets m
      fun go (s, acc) =
        if s >= ns then acc
        else if Array.sub (sel, s) then go (s + 1, acc + Vector.sub (#subsetCosts m, s))
        else go (s + 1, acc)
    in go (0, 0.0) end

  fun selectedListFromVec (sel : bool vector) : int list =
    let
      val ns = Vector.length sel
      fun go (s, acc) =
        if s < 0 then acc
        else if Vector.sub (sel, s) then go (s - 1, s :: acc)
        else go (s - 1, acc)
    in go (ns - 1, []) end

  fun hasUncoverableElement (m : model) : bool =
    let
      val ne = #numElements m
      fun go e =
        if e >= ne then false
        else if Vector.length (Vector.sub (#elementRows m, e)) = 0 then true
        else go (e + 1)
    in go 0 end

  fun makeInfeasible (m : model, algName : string, iters : int) : solution = {
    status = Infeasible,
    selected = Vector.tabulate (#numSubsets m, fn _ => false),
    selectedSubsets = [],
    cost = 0.0,
    lowerBound = 0.0,
    isOptimal = false,
    isUnicost = #isUnicost m,
    cardinality = 0,
    algorithmName = algName,
    iterations = iters
  }

  fun makeSolution (m : model, st : status, sel : bool vector, lb : real,
                    algName : string, iters : int) : solution =
    let
      val subs = selectedListFromVec sel
      val c = List.foldl (fn (s, acc) => acc + Vector.sub (#subsetCosts m, s)) 0.0 subs
      val effLb =
        if (st = Optimal orelse st = Feasible) andalso lb > c andalso lb - c <= 1.0e~6 * Real.max (1.0, Real.abs c) then
          c
        else if st = Optimal andalso lb < c then c
        else lb
    in
      {status = st,
       selected = sel,
       selectedSubsets = subs,
       cost = c,
       lowerBound = Real.max (0.0, effLb),
       isOptimal = (st = Optimal),
       isUnicost = #isUnicost m,
       cardinality = List.length subs,
       algorithmName = algName,
       iterations = iters}
    end

  (* ---- Capacity-Aware Redundant Subset Pruning ---- *)

  fun pruneRedundantArr (m : model, capMat : IntInf.int vector vector, sel : bool array) : unit =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val cov = Array.array (ne, 0)
      val capUsage = Array.array (nc, z0)
      val () =
        let
          fun lp s =
            if s >= ns then ()
            else
              (if Array.sub (sel, s) then
                 (Vector.app (fn e => Array.update (cov, e, Array.sub (cov, e) + 1))
                    (Vector.sub (#subsets m, s));
                  let
                    fun cLp c =
                      if c >= nc then ()
                      else
                        (Array.update (capUsage, c,
                           IntInf.+ (Array.sub (capUsage, c), Vector.sub (Vector.sub (capMat, c), s)));
                         cLp (c + 1))
                  in cLp 0 end)
               else ();
               lp (s + 1))
        in lp 0 end
      val chosen =
        let
          fun collect (s, acc) =
            if s < 0 then acc
            else if Array.sub (sel, s) then collect (s - 1, s :: acc)
            else collect (s - 1, acc)
        in collect (ns - 1, []) end
      (* Sort descending by cost, tie-break by smaller cardinality *)
      val sorted =
        ListSort.sort (fn (a, b) =>
          let
            val ca = Vector.sub (#subsetCosts m, a)
            val cb = Vector.sub (#subsetCosts m, b)
          in
            if cb < ca then LESS
            else if cb > ca then GREATER
            else
              case Int.compare (Vector.length (Vector.sub (#subsets m, a)),
                                Vector.length (Vector.sub (#subsets m, b))) of
                EQUAL => Int.compare (b, a)
              | ord => ord
          end) chosen

      fun canRemove (s : int) : bool =
        let
          val col = Vector.sub (#subsets m, s)
          val k = Vector.length col
          fun covOk i =
            if i >= k then true
            else Array.sub (cov, Vector.sub (col, i)) > 1 andalso covOk (i + 1)
          fun capOk c =
            if c >= nc then true
            else
              let
                val cap = Vector.sub (#capacities m, c)
                val nextW = IntInf.- (Array.sub (capUsage, c), Vector.sub (Vector.sub (capMat, c), s))
                val loOk = case #minCapacity cap of SOME lo => IntInf.>= (nextW, lo) | NONE => true
                val hiOk = case #maxCapacity cap of SOME hi => IntInf.<= (nextW, hi) | NONE => true
              in loOk andalso hiOk andalso capOk (c + 1) end
        in covOk 0 andalso capOk 0 end

      val () = List.app (fn s =>
        if canRemove s then
          (Array.update (sel, s, false);
           Vector.app (fn e => Array.update (cov, e, Array.sub (cov, e) - 1))
             (Vector.sub (#subsets m, s));
           let
             fun cLp c =
               if c >= nc then ()
               else
                 (Array.update (capUsage, c,
                    IntInf.- (Array.sub (capUsage, c), Vector.sub (Vector.sub (capMat, c), s)));
                  cLp (c + 1))
           in cLp 0 end)
        else ()) sorted
    in
      ()
    end

  fun pruneRedundant (m : model, sel : bool vector) : bool vector =
    if Vector.length sel <> #numSubsets m then
      E.fail (E.InvalidModel, "selection length does not match numSubsets")
    else
      let
        val arr = Array.tabulate (#numSubsets m, fn i => Vector.sub (sel, i))
        val capMat = capacityWeightMatrix m
        val () = pruneRedundantArr (m, capMat, arr)
      in Array.vector arr end

  (* ---- Constructive Heuristics ---- *)

  fun canAddCap (m : model, capMat : IntInf.int vector vector, capUsage : IntInf.int array, s : int) : bool =
    let
      val nc = Vector.length (#capacities m)
      fun go c =
        if c >= nc then true
        else
          let
            val w = Vector.sub (Vector.sub (capMat, c), s)
            val cap = Vector.sub (#capacities m, c)
          in
            if IntInf.<= (w, z0) then go (c + 1)
            else
              case #maxCapacity cap of
                NONE => go (c + 1)
              | SOME hi => IntInf.<= (IntInf.+ (Array.sub (capUsage, c), w), hi) andalso go (c + 1)
          end
    in go 0 end

  fun applyAddCap (capMat : IntInf.int vector vector, capUsage : IntInf.int array, s : int) : unit =
    let
      val nc = Vector.length capMat
      fun go c =
        if c >= nc then ()
        else
          (Array.update (capUsage, c, IntInf.+ (Array.sub (capUsage, c), Vector.sub (Vector.sub (capMat, c), s)));
           go (c + 1))
    in go 0 end

  fun repairMinCaps (m : model, capMat : IntInf.int vector vector, sel : bool array, capUsage : IntInf.int array) : unit =
    let
      val nc = Vector.length (#capacities m)
      val ns = #numSubsets m
      fun fixC c =
        if c >= nc then ()
        else
          case #minCapacity (Vector.sub (#capacities m, c)) of
            NONE => fixC (c + 1)
          | SOME lo =>
              if IntInf.>= (Array.sub (capUsage, c), lo) then fixC (c + 1)
              else
                let
                  fun bestSub (s, bestOpt) =
                    if s >= ns then bestOpt
                    else if Array.sub (sel, s) then bestSub (s + 1, bestOpt)
                    else
                      let val w = Vector.sub (Vector.sub (capMat, c), s)
                      in
                        if IntInf.> (w, z0) andalso canAddCap (m, capMat, capUsage, s) then
                          let val ratio = Vector.sub (#subsetCosts m, s) / infToReal w
                          in
                            case bestOpt of
                              NONE => bestSub (s + 1, SOME (s, ratio))
                            | SOME (_, br) =>
                                if ratio < br then bestSub (s + 1, SOME (s, ratio))
                                else bestSub (s + 1, bestOpt)
                          end
                        else bestSub (s + 1, bestOpt)
                      end
                in
                  case bestSub (0, NONE) of
                    NONE => fixC (c + 1)
                  | SOME (s, _) =>
                      (Array.update (sel, s, true);
                       applyAddCap (capMat, capUsage, s);
                       fixC c)
                end
    in fixC 0 end

  fun runTrivial (m : model, capMat : IntInf.int vector vector, pruneAfter : bool) : bool vector * int =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val sel = Array.array (ns, false)
      val cov = Array.array (ne, 0)
      val capUsage = Array.array (nc, z0)
      val uncov = ref ne
      val steps = ref 0
      fun lp s =
        if s >= ns orelse !uncov <= 0 then ()
        else
          let
            val col = Vector.sub (#subsets m, s)
            val gain = Vector.foldl (fn (e, acc) => if Array.sub (cov, e) = 0 then acc + 1 else acc) 0 col
          in
            steps := !steps + 1;
            if gain > 0 andalso canAddCap (m, capMat, capUsage, s) then
              (Array.update (sel, s, true);
               applyAddCap (capMat, capUsage, s);
               Vector.app (fn e =>
                 let val prev = Array.sub (cov, e)
                 in
                   Array.update (cov, e, prev + 1);
                   if prev = 0 then uncov := !uncov - 1 else ()
                 end) col)
            else ();
            lp (s + 1)
          end
      val () = lp 0
      val () = repairMinCaps (m, capMat, sel, capUsage)
      val () = if pruneAfter then pruneRedundantArr (m, capMat, sel) else ()
    in
      (Array.vector sel, !steps)
    end

  fun runRandom (m : model, capMat : IntInf.int vector vector, rng0 : Random.gen, pruneAfter : bool)
      : bool vector * int * Random.gen =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val order = Array.tabulate (ns, fn i => i)
      fun shuffle (i, g) =
        if i <= 0 then g
        else
          let
            val (j, g1) = Random.int (0, i) g
            val tmp = Array.sub (order, i)
          in
            Array.update (order, i, Array.sub (order, j));
            Array.update (order, j, tmp);
            shuffle (i - 1, g1)
          end
      val rng1 = shuffle (ns - 1, rng0)
      val sel = Array.array (ns, false)
      val cov = Array.array (ne, 0)
      val capUsage = Array.array (nc, z0)
      val uncov = ref ne
      val steps = ref 0
      fun lp idx =
        if idx >= ns orelse !uncov <= 0 then ()
        else
          let
            val s = Array.sub (order, idx)
            val col = Vector.sub (#subsets m, s)
            val gain = Vector.foldl (fn (e, acc) => if Array.sub (cov, e) = 0 then acc + 1 else acc) 0 col
          in
            steps := !steps + 1;
            if gain > 0 andalso canAddCap (m, capMat, capUsage, s) then
              (Array.update (sel, s, true);
               applyAddCap (capMat, capUsage, s);
               Vector.app (fn e =>
                 let val prev = Array.sub (cov, e)
                 in
                   Array.update (cov, e, prev + 1);
                   if prev = 0 then uncov := !uncov - 1 else ()
                 end) col)
            else ();
            lp (idx + 1)
          end
      val () = lp 0
      val () = repairMinCaps (m, capMat, sel, capUsage)
      val () = if pruneAfter then pruneRedundantArr (m, capMat, sel) else ()
    in
      (Array.vector sel, !steps, rng1)
    end

  (* Greedy / Element-Degree-Scaled Greedy using optional element weights and custom subset costs *)
  fun runWeightedGreedy (m : model, capMat : IntInf.int vector vector,
                         costs : real vector, elemWeights : real vector,
                         initSelOpt : bool vector option, forbidden : bool vector option,
                         pruneAfter : bool) : bool vector * int =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val sel = Array.array (ns, false)
      val cov = Array.array (ne, 0)
      val capUsage = Array.array (nc, z0)
      val uncov = ref ne
      val () =
        case initSelOpt of
          NONE => ()
        | SOME iv =>
            Vector.appi (fn (s, taken) =>
              if taken then
                (Array.update (sel, s, true);
                 applyAddCap (capMat, capUsage, s);
                 Vector.app (fn e =>
                   let val prev = Array.sub (cov, e)
                   in
                     Array.update (cov, e, prev + 1);
                     if prev = 0 then uncov := !uncov - 1 else ()
                   end) (Vector.sub (#subsets m, s)))
              else ()) iv
      val gainW =
        Array.tabulate (ns, fn s =>
          if Array.sub (sel, s) then 0.0
          else
            Vector.foldl (fn (e, acc) =>
              if Array.sub (cov, e) = 0 then acc + Vector.sub (elemWeights, e) else acc)
              0.0 (Vector.sub (#subsets m, s)))
      val steps = ref 0
      fun isForb s =
        case forbidden of
          NONE => false
        | SOME f => Vector.sub (f, s)
      fun pickLoop () =
        if !uncov <= 0 then ()
        else
          let
            fun scan (s, bestOpt) =
              if s >= ns then bestOpt
              else if Array.sub (sel, s) orelse isForb s then scan (s + 1, bestOpt)
              else
                let val g = Array.sub (gainW, s)
                in
                  if g <= 0.0 orelse not (canAddCap (m, capMat, capUsage, s)) then scan (s + 1, bestOpt)
                  else
                    let
                      val c = Vector.sub (costs, s)
                      val score = if c <= 0.0 then Real.posInf else g / c
                    in
                      case bestOpt of
                        NONE => scan (s + 1, SOME (s, score, g))
                      | SOME (bs, bsc, bg) =>
                          if score > bsc orelse (Real.== (score, bsc) andalso g > bg) then
                            scan (s + 1, SOME (s, score, g))
                          else scan (s + 1, bestOpt)
                    end
                end
          in
            case scan (0, NONE) of
              NONE => ()
            | SOME (bestS, _, _) =>
                (steps := !steps + 1;
                 Array.update (sel, bestS, true);
                 Array.update (gainW, bestS, 0.0);
                 applyAddCap (capMat, capUsage, bestS);
                 Vector.app (fn e =>
                   let val prev = Array.sub (cov, e)
                   in
                     Array.update (cov, e, prev + 1);
                     if prev = 0 then
                       (uncov := !uncov - 1;
                        let val we = Vector.sub (elemWeights, e)
                        in
                          Vector.app (fn s2 =>
                            if not (Array.sub (sel, s2)) then
                              Array.update (gainW, s2, Real.max (0.0, Array.sub (gainW, s2) - we))
                            else ()) (Vector.sub (#elementRows m, e))
                        end)
                     else ()
                   end) (Vector.sub (#subsets m, bestS));
                 pickLoop ())
          end
      val () = pickLoop ()
      val () = repairMinCaps (m, capMat, sel, capUsage)
      val () = if pruneAfter then pruneRedundantArr (m, capMat, sel) else ()
    in
      (Array.vector sel, !steps)
    end

  (* Lazy Element Degree greedy using binary min-heap on ratio cost / gain *)
  fun runLazyElementDegree (m : model, capMat : IntInf.int vector vector, pruneAfter : bool) : bool vector * int =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val sel = Array.array (ns, false)
      val cov = Array.array (ne, 0)
      val capUsage = Array.array (nc, z0)
      val uncov = ref ne
      fun cmpItem ((r1 : real, s1 : int), (r2 : real, s2 : int)) : order =
        if r1 < r2 then LESS
        else if r1 > r2 then GREATER
        else Int.compare (s1, s2)
      val pq = PriorityQueue.new cmpItem
      val () =
        let
          fun pushAll s =
            if s >= ns then ()
            else
              let val g = Vector.length (Vector.sub (#subsets m, s))
              in
                if g > 0 then
                  PriorityQueue.push (pq, (Vector.sub (#subsetCosts m, s) / Real.fromInt g, s))
                else ();
                pushAll (s + 1)
              end
        in pushAll 0 end
      val steps = ref 0
      fun loop () =
        if !uncov <= 0 then ()
        else
          case PriorityQueue.pop pq of
            NONE => ()
          | SOME (staleRatio, s) =>
              if Array.sub (sel, s) then loop ()
              else
                let
                  val () = steps := !steps + 1
                  val col = Vector.sub (#subsets m, s)
                  val exactGain =
                    Vector.foldl (fn (e, acc) => if Array.sub (cov, e) = 0 then acc + 1 else acc) 0 col
                in
                  if exactGain = 0 orelse not (canAddCap (m, capMat, capUsage, s)) then loop ()
                  else
                    let
                      val exactRatio = Vector.sub (#subsetCosts m, s) / Real.fromInt exactGain
                      val accept =
                        case PriorityQueue.peek pq of
                          NONE => true
                        | SOME (nextR, _) => exactRatio <= nextR + 1.0e~12
                    in
                      if accept then
                        (Array.update (sel, s, true);
                         applyAddCap (capMat, capUsage, s);
                         Vector.app (fn e =>
                           let val prev = Array.sub (cov, e)
                           in
                             Array.update (cov, e, prev + 1);
                             if prev = 0 then uncov := !uncov - 1 else ()
                           end) col;
                         loop ())
                      else
                        (PriorityQueue.push (pq, (exactRatio, s));
                         ignore staleRatio;
                         loop ())
                    end
                end
      val () = loop ()
      val () = repairMinCaps (m, capMat, sel, capUsage)
      val () = if pruneAfter then pruneRedundantArr (m, capMat, sel) else ()
    in
      (Array.vector sel, !steps)
    end

  fun unitElemWeights (ne : int) : real vector = Vector.tabulate (ne, fn _ => 1.0)

  fun invDegElemWeights (m : model) : real vector =
    Vector.tabulate (#numElements m, fn e =>
      let val deg = Vector.length (Vector.sub (#elementRows m, e))
      in if deg <= 0 then 1.0 else 1.0 / Real.fromInt deg end)

  (* ---- Local Search: SteepestSearch, GuidedLocalSearch, GuidedTabuSearch ---- *)

  fun runSteepestSearch (m : model, capMat : IntInf.int vector vector,
                         initSel : bool vector, maxIters : int) : bool vector * int =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val cur = Array.tabulate (ns, fn s => Vector.sub (initSel, s))
      val () = pruneRedundantArr (m, capMat, cur)
      val curCost = ref (selectionCost (m, cur))
      val elemW = unitElemWeights ne
      val iters = ref 0

      fun improve () =
        if !iters >= maxIters then ()
        else
          let
            val () = iters := !iters + 1
            val chosen =
              let
                fun collect (s, acc) =
                  if s < 0 then acc
                  else if Array.sub (cur, s) then collect (s - 1, s :: acc)
                  else collect (s - 1, acc)
              in collect (ns - 1, []) end
            val bestCand = ref (NONE : (bool vector * real) option)
            val () = List.app (fn dropS =>
              let
                val baseVec = Vector.tabulate (ns, fn s => s <> dropS andalso Array.sub (cur, s))
                val forbVec = Vector.tabulate (ns, fn s => s = dropS)
                val (candVec, _) =
                  runWeightedGreedy (m, capMat, #subsetCosts m, elemW, SOME baseVec, SOME forbVec, true)
                val rep = checkSolution (m, candVec)
              in
                if #feasible rep andalso #cost rep < !curCost - 1.0e~9 then
                  case !bestCand of
                    NONE => bestCand := SOME (candVec, #cost rep)
                  | SOME (_, bc) => if #cost rep < bc then bestCand := SOME (candVec, #cost rep) else ()
                else ()
              end) chosen
          in
            case !bestCand of
              NONE => ()
            | SOME (v, c) =>
                (Vector.appi (fn (s, b) => Array.update (cur, s, b)) v;
                 curCost := c;
                 improve ())
          end
      val () = improve ()
    in
      (Array.vector cur, !iters)
    end

  fun runGuidedSearch (m : model, capMat : IntInf.int vector vector,
                       initSel : bool vector, maxIters : int, glsLambda : real,
                       useTabu : bool, tabuTenure : int) : bool vector * int =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val curArr = Array.tabulate (ns, fn s => Vector.sub (initSel, s))
      val () = pruneRedundantArr (m, capMat, curArr)
      val bestVec = ref (Array.vector curArr)
      val bestCost = ref (selectionCost (m, curArr))
      val penalties = Array.array (ns, 0)
      val tabuUntil = Array.array (ns, 0)
      val avgCost =
        if ns = 0 then 1.0
        else
          let val sumC = Vector.foldl op+ 0.0 (#subsetCosts m)
          in Real.max (1.0e~6, sumC / Real.fromInt ns) end
      val elemW = invDegElemWeights m
      val iters = ref 0

      fun step (it : int) : unit =
        if it > maxIters then ()
        else
          let
            val () = iters := it
            (* Find selected subset with highest GLS utility c_j / (1 + pen_j) *)
            fun pickWorst (s, bestOpt) =
              if s >= ns then bestOpt
              else if not (Array.sub (curArr, s)) then pickWorst (s + 1, bestOpt)
              else
                let
                  val u = Vector.sub (#subsetCosts m, s) / (1.0 + Real.fromInt (Array.sub (penalties, s)))
                in
                  case bestOpt of
                    NONE => pickWorst (s + 1, SOME (s, u))
                  | SOME (_, bu) => if u > bu then pickWorst (s + 1, SOME (s, u)) else pickWorst (s + 1, bestOpt)
                end
          in
            case pickWorst (0, NONE) of
              NONE => ()
            | SOME (dropS, _) =>
                let
                  val () = Array.update (penalties, dropS, Array.sub (penalties, dropS) + 1)
                  val () = if useTabu then Array.update (tabuUntil, dropS, it + tabuTenure) else ()
                  val augCosts =
                    Vector.tabulate (ns, fn s =>
                      Vector.sub (#subsetCosts m, s)
                      + glsLambda * avgCost * Real.fromInt (Array.sub (penalties, s)))
                  val baseVec = Vector.tabulate (ns, fn s => s <> dropS andalso Array.sub (curArr, s))
                  val forbVec =
                    Vector.tabulate (ns, fn s =>
                      s = dropS orelse (useTabu andalso Array.sub (tabuUntil, s) > it))
                  val (cand0, _) =
                    runWeightedGreedy (m, capMat, augCosts, elemW, SOME baseVec, SOME forbVec, true)
                  val rep0 = checkSolution (m, cand0)
                  (* Aspiration / fallback without tabu if tabu blocked feasibility *)
                  val (cand, rep) =
                    if #feasible rep0 then (cand0, rep0)
                    else
                      let
                        val (c2, _) =
                          runWeightedGreedy (m, capMat, augCosts, elemW, SOME baseVec, NONE, true)
                      in (c2, checkSolution (m, c2)) end
                in
                  if #feasible rep then
                    (Vector.appi (fn (s, b) => Array.update (curArr, s, b)) cand;
                     if #cost rep < !bestCost - 1.0e~9 then
                       (bestCost := #cost rep; bestVec := cand)
                     else ())
                  else ();
                  step (it + 1)
                end
          end
      val () = step 1
    in
      (!bestVec, !iters)
    end

  (* ---- Caprara-Fischetti-Toth (CFT) Lagrangian Dual, Pricing & Core Primal ---- *)

  fun runCft (m : model, capMat : IntInf.int vector vector,
              initSelOpt : bool vector option, cftOpts : cft_options,
              maxTotalIters : int, pruneAfter : bool) : solution =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val algName = solverToString Cft
      val () = ignore nc

      (* Step 1: Initial primal solution *)
      val (initVec, initSteps) =
        case initSelOpt of
          SOME iv =>
            let val r = checkSolution (m, iv)
            in if #feasible r then (iv, 0)
               else runWeightedGreedy (m, capMat, #subsetCosts m, invDegElemWeights m, NONE, NONE, true) end
        | NONE => runWeightedGreedy (m, capMat, #subsetCosts m, invDegElemWeights m, NONE, NONE, true)
      val initRep = checkSolution (m, initVec)
      val bestSel = ref initVec
      val bestFeas = ref (#feasible initRep)
      val bestCost = ref (if #feasible initRep then #cost initRep else Real.posInf)

      (* Step 2: Initial dual multipliers lambda_i = min_{j: i in S_j} c_j / |S_j| *)
      val lambda =
        Array.tabulate (ne, fn e =>
          let
            val row = Vector.sub (#elementRows m, e)
            val initM =
              Vector.foldl (fn (s, acc) =>
                let
                  val sz = Vector.length (Vector.sub (#subsets m, s))
                  val v = if sz <= 0 then Real.posInf else Vector.sub (#subsetCosts m, s) / Real.fromInt sz
                in Real.min (acc, v) end) Real.posInf row
          in if Real.isFinite initM then initM else 0.0 end)
      val bestLambda = Array.tabulate (ne, fn e => Array.sub (lambda, e))
      val bestLb = ref 0.0
      val rcArr = Array.array (ns, 0.0)
      val subg = Array.array (ne, 0.0)
      val totalIters = ref initSteps

      fun evalDual () : real =
        let
          val sumLam = Array.foldl op+ 0.0 lambda
          val sumNegRc = ref 0.0
          fun lp s =
            if s >= ns then ()
            else
              let
                val col = Vector.sub (#subsets m, s)
                val sumL = Vector.foldl (fn (e, a) => a + Array.sub (lambda, e)) 0.0 col
                val rc = Vector.sub (#subsetCosts m, s) - sumL
              in
                Array.update (rcArr, s, rc);
                if rc < 0.0 then sumNegRc := !sumNegRc + rc else ();
                lp (s + 1)
              end
          val () = lp 0
        in
          sumLam + !sumNegRc
        end

      (* CFT Lagrangian reduced-cost primal greedy on a core subset mask *)
      fun lagrangianPrimal (coreMask : bool vector option, dualVec : real array) : unit =
        let
          val sel = Array.array (ns, false)
          val cov = Array.array (ne, 0)
          val capUsage = Array.array (nc, z0)
          val uncov = ref ne
          val active =
            case coreMask of
              NONE => Vector.tabulate (ns, fn _ => true)
            | SOME v => v
          (* Compute reduced costs under dualVec for current uncovered elements *)
          fun pickLoop () =
            if !uncov <= 0 then ()
            else
              let
                fun scan (s, bestOpt) =
                  if s >= ns then bestOpt
                  else if Array.sub (sel, s) orelse not (Vector.sub (active, s)) then scan (s + 1, bestOpt)
                  else if not (canAddCap (m, capMat, capUsage, s)) then scan (s + 1, bestOpt)
                  else
                    let
                      val col = Vector.sub (#subsets m, s)
                      val (mu, sumU) =
                        Vector.foldl (fn (e, (cnt, su)) =>
                          if Array.sub (cov, e) = 0 then (cnt + 1, su + Array.sub (dualVec, e))
                          else (cnt, su)) (0, 0.0) col
                    in
                      if mu = 0 then scan (s + 1, bestOpt)
                      else
                        let
                          val gamma = Vector.sub (#subsetCosts m, s) - sumU
                          val score =
                            if gamma >= 0.0 then gamma / Real.fromInt mu
                            else gamma * Real.fromInt mu
                        in
                          case bestOpt of
                            NONE => scan (s + 1, SOME (s, score))
                          | SOME (_, bs) =>
                              if score < bs then scan (s + 1, SOME (s, score))
                              else scan (s + 1, bestOpt)
                        end
                    end
              in
                case scan (0, NONE) of
                  NONE => ()
                | SOME (bs, _) =>
                    (Array.update (sel, bs, true);
                     applyAddCap (capMat, capUsage, bs);
                     Vector.app (fn e =>
                       let val prev = Array.sub (cov, e)
                       in
                         Array.update (cov, e, prev + 1);
                         if prev = 0 then uncov := !uncov - 1 else ()
                       end) (Vector.sub (#subsets m, bs));
                     pickLoop ())
              end
          val () = pickLoop ()
          val () = repairMinCaps (m, capMat, sel, capUsage)
          val () = if pruneAfter then pruneRedundantArr (m, capMat, sel) else ()
          val candVec = Array.vector sel
          val rep = checkSolution (m, candVec)
        in
          if #feasible rep andalso (not (!bestFeas) orelse #cost rep < !bestCost - 1.0e~9) then
            (bestFeas := true; bestCost := #cost rep; bestSel := candVec)
          else ()
        end

      (* Extract a compact core submodel around lowest reduced-cost subsets *)
      fun buildCoreMask (dualVec : real array) : bool vector =
        let
          val mask = Array.array (ns, false)
          val () =
            Vector.appi (fn (s, b) => if b then Array.update (mask, s, true) else ()) (!bestSel)
          val rcs =
            List.tabulate (ns, fn s =>
              let
                val col = Vector.sub (#subsets m, s)
                val sumL = Vector.foldl (fn (e, a) => a + Array.sub (dualVec, e)) 0.0 col
              in (Vector.sub (#subsetCosts m, s) - sumL, s) end)
          val sorted =
            ListSort.sort (fn ((r1, s1), (r2, s2)) =>
              if r1 < r2 then LESS else if r1 > r2 then GREATER else Int.compare (s1, s2)) rcs
          val targetCore = Int.min (ns, Int.max (10, #maxCoreMultiplier cftOpts * ne))
          fun markTop (_, []) = ()
            | markTop (0, _) = ()
            | markTop (k, (_, s) :: rest) =
                (Array.update (mask, s, true); markTop (k - 1, rest))
          val () = markTop (targetCore, sorted)
          (* Ensure every element has at least 2 covering columns in the core *)
          val () =
            let
              fun rowLp e =
                if e >= ne then ()
                else
                  let
                    val row = Vector.sub (#elementRows m, e)
                    val rowSorted =
                      ListSort.sort (fn (s1, s2) =>
                        let
                          val r1 = Array.sub (rcArr, s1)
                          val r2 = Array.sub (rcArr, s2)
                        in if r1 < r2 then LESS else if r1 > r2 then GREATER else Int.compare (s1, s2) end)
                        (Vector.foldr op:: [] row)
                    fun take2 (_, []) = ()
                      | take2 (0, _) = ()
                      | take2 (k, s :: rest) = (Array.update (mask, s, true); take2 (k - 1, rest))
                  in take2 (3, rowSorted); rowLp (e + 1) end
            in rowLp 0 end
        in Array.vector mask end

      (* Step 3: Subgradient ascent + periodic core pricing *)
      val stepSize = ref (#initialStepSize cftOpts)
      val maxSubg = Int.min (#maxSubgradientIters cftOpts, maxTotalIters)
      val minSeen = ref Real.posInf
      val maxSeen = ref Real.negInf
      val updatePeriod = 20

      fun subgLoop (it : int) : unit =
        if it > maxSubg orelse !totalIters >= maxTotalIters then ()
        else if !bestFeas andalso !bestCost - !bestLb <= 1.0e~7 then ()
        else
          let
            val () = totalIters := !totalIters + 1
            val lb = evalDual ()
            val () =
              if lb > !bestLb then
                (bestLb := lb;
                 let
                   fun cp e =
                     if e >= ne then ()
                     else (Array.update (bestLambda, e, Array.sub (lambda, e)); cp (e + 1))
                 in cp 0 end)
              else ()
            val () = minSeen := Real.min (!minSeen, lb)
            val () = maxSeen := Real.max (!maxSeen, lb)
            (* Compute subgradient g_i = 1 - |{j : i in S_j, rc_j < 0}| *)
            val () =
              let fun z e = if e >= ne then () else (Array.update (subg, e, 1.0); z (e + 1))
              in z 0 end
            val negSubs = ref ([] : int list)
            val () =
              let
                fun lp s =
                  if s >= ns then ()
                  else
                    (if Array.sub (rcArr, s) < 0.0 then
                       (negSubs := s :: !negSubs;
                        Vector.app (fn e => Array.update (subg, e, Array.sub (subg, e) - 1.0))
                          (Vector.sub (#subsets m, s)))
                     else ();
                     lp (s + 1))
              in lp 0 end
            (* Minimal-coverage subgradient refinement (as in OR-Tools BoundCallback) *)
            val sortedNeg =
              ListSort.sort (fn (s1, s2) =>
                let val r1 = Array.sub (rcArr, s1) val r2 = Array.sub (rcArr, s2)
                in if r1 > r2 then LESS else if r1 < r2 then GREATER else Int.compare (s1, s2) end)
                (!negSubs)
            val () = List.app (fn s =>
              let
                val col = Vector.sub (#subsets m, s)
                val allNeg =
                  let
                    val k = Vector.length col
                    fun chk i = if i >= k then true else Array.sub (subg, Vector.sub (col, i)) < 0.0 andalso chk (i + 1)
                  in chk 0 end
              in
                if allNeg then
                  Vector.app (fn e => Array.update (subg, e, Array.sub (subg, e) + 1.0)) col
                else ()
              end) sortedNeg
            (* Project direction on lambda_i >= 0 and compute norm^2 *)
            val normSq = ref 0.0
            val () =
              let
                fun lp e =
                  if e >= ne then ()
                  else
                    let
                      val g0 = Array.sub (subg, e)
                      val l0 = Array.sub (lambda, e)
                      val g = if l0 <= 0.0 andalso g0 < 0.0 then 0.0 else g0
                    in
                      Array.update (subg, e, g);
                      normSq := !normSq + g * g;
                      lp (e + 1)
                    end
              in lp 0 end
          in
            if !normSq <= 1.0e~12 then ()
            else
              let
                val () =
                  if it mod updatePeriod = 0 then
                    let
                      val denom = Real.max (1.0, Real.abs (!maxSeen))
                      val relGap = (!maxSeen - !minSeen) / denom
                    in
                      if relGap <= 0.005 then stepSize := Real.min (10.0, !stepSize * 1.3)
                      else if relGap > 0.02 then stepSize := Real.max (1.0e~5, !stepSize * 0.5)
                      else ();
                      minSeen := Real.posInf;
                      maxSeen := Real.negInf
                    end
                  else ()
                val targetUb =
                  if !bestFeas then !bestCost
                  else Real.max (lb + 1.0, lb * 1.2 + 1.0)
                val delta = Real.max (0.0, targetUb - lb)
                val alpha = (!stepSize * delta) / !normSq
                fun upd e =
                  if e >= ne then ()
                  else
                    let val nextL = Real.max (0.0, Array.sub (lambda, e) + alpha * Array.sub (subg, e))
                    in Array.update (lambda, e, nextL); upd (e + 1) end
                val () = upd 0
                val () =
                  if it mod 25 = 0 then lagrangianPrimal (NONE, lambda) else ()
              in
                subgLoop (it + 1)
              end
          end

      val () = subgLoop 1

      (* Step 4: Core pricing & primal reconstruction rounds *)
      val rounds = Int.max (1, #maxPricingRounds cftOpts)
      fun pricingRound r =
        if r > rounds orelse (!bestFeas andalso !bestCost - !bestLb <= 1.0e~7) then ()
        else
          let
            val _ = evalDual ()
            val coreMask = buildCoreMask bestLambda
            val () = lagrangianPrimal (SOME coreMask, bestLambda)
            val () = lagrangianPrimal (NONE, bestLambda)
          in pricingRound (r + 1) end
      val () = pricingRound 1

      val () =
        if !bestFeas andalso !bestCost - !bestLb > 1.0e~7 then
          let
            val (pol, stp) = runSteepestSearch (m, capMat, !bestSel, Int.min (25, maxTotalIters))
            val rep = checkSolution (m, pol)
          in
            totalIters := !totalIters + stp;
            if #feasible rep andalso #cost rep < !bestCost - 1.0e~9 then
              (bestCost := #cost rep; bestSel := pol)
            else ()
          end
        else ()
    in
      if not (!bestFeas) then makeInfeasible (m, algName, !totalIters)
      else
        let
          val st =
            if !bestCost - !bestLb <= 1.0e~7 then Optimal
            else Feasible
        in
          makeSolution (m, st, !bestSel, !bestLb, algName, !totalIters)
        end
    end

  (* ---- Exact MILP & CP-SAT Solvers ---- *)

  fun solveExactMilp (m : model, maxIters : int) : solution =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val algName = solverToString ExactMilp
      val capPairs = capacitySubsetWeights m
      val totalRows = ne + nc
      val trips =
        let
          fun addElemRows (e, acc) =
            if e >= ne then acc
            else
              let
                val a2 = Vector.foldl (fn (s, a) => (e, s, 1.0) :: a) acc (Vector.sub (#elementRows m, e))
              in addElemRows (e + 1, a2) end
          fun addCapRows (c, acc) =
            if c >= nc then acc
            else
              let
                val r = ne + c
                val a2 = List.foldl (fn ((s, w), a) => (r, s, infToReal w) :: a) acc (Vector.sub (capPairs, c))
              in addCapRows (c + 1, a2) end
        in addCapRows (0, addElemRows (0, [])) end
      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = totalRows, cols = ns, entries = trips}
      val rowLower =
        RealVector.tabulate (totalRows, fn r =>
          if r < ne then 1.0
          else
            case #minCapacity (Vector.sub (#capacities m, r - ne)) of
              NONE => Real.negInf
            | SOME lo => infToReal lo)
      val rowUpper =
        RealVector.tabulate (totalRows, fn r =>
          if r < ne then Real.posInf
          else
            case #maxCapacity (Vector.sub (#capacities m, r - ne)) of
              NONE => Real.posInf
            | SOME hi => infToReal hi)
      val prob : OptMilp.problem = {
        sense = OptLp.Minimize,
        c = RealVector.tabulate (ns, fn s => Vector.sub (#subsetCosts m, s)),
        objOffset = 0.0,
        a = aMat,
        rowLower = rowLower,
        rowUpper = rowUpper,
        colLower = RealVector.tabulate (ns, fn _ => 0.0),
        colUpper = RealVector.tabulate (ns, fn _ => 1.0),
        varKinds = Vector.tabulate (ns, fn _ => OptMilp.Binary)
      }
      val optLim0 = OptLimits.default
      val optLim : OptLimits.t = {
        maxVars = Int.max (ns + 16, #maxVars optLim0),
        maxCons = Int.max (totalRows + 16, #maxCons optLim0),
        maxNnz = Int.max (List.length trips + 16, #maxNnz optLim0),
        maxSdpDim = #maxSdpDim optLim0,
        maxIter = #maxIter optLim0,
        maxFuncEvals = #maxFuncEvals optLim0,
        maxBbNodes = Int.max (1, maxIters),
        maxBytes = #maxBytes (#limits m)
      }
      val mOpts : OptMilp.options = {
        branchRule = #branchRule OptMilp.defaultOptions,
        enableCuts = true,
        maxCutRounds = 5,
        enableHeuristics = true,
        tolInt = 1.0e~6,
        tolFeas = 1.0e~7,
        tolGap = 1.0e~8,
        tolAbsGap = 1.0e~7,
        maxNodes = Int.max (1, maxIters),
        limits = optLim
      }
      val sol = OptMilp.solve mOpts prob
    in
      case #status sol of
        OptLp.Infeasible => makeInfeasible (m, algName, #nodesExplored sol)
      | OptLp.InfeasibleOrUnbounded => makeInfeasible (m, algName, #nodesExplored sol)
      | _ =>
          let
            val x = #x sol
            val sel =
              if RealVector.length x = ns then
                Vector.tabulate (ns, fn s => RealVector.sub (x, s) >= 0.5)
              else Vector.tabulate (ns, fn _ => false)
            val rep = checkSolution (m, sel)
          in
            if not (#feasible rep) then makeInfeasible (m, algName, #nodesExplored sol)
            else
              let
                val st = if #status sol = OptLp.Optimal then Optimal else Feasible
                val lb = if Real.isFinite (#bestBound sol) then #bestBound sol else 0.0
              in
                makeSolution (m, st, sel, lb, algName, #nodesExplored sol)
              end
          end
    end

  fun solveExactCpSat (m : model, maxIters : int) : solution =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val nc = Vector.length (#capacities m)
      val algName = solverToString ExactCpSat
      val capPairs = capacitySubsetWeights m
      val cp0 = CpModel.withName (#name m, CpModel.empty ())
      fun addVars (s, cp, acc) =
        if s >= ns then (Vector.fromList (List.rev acc), cp)
        else
          let val (v, cp') = CpModel.addBoolVar ("s" ^ Int.toString s) cp
          in addVars (s + 1, cp', v :: acc) end
      val (vars, cp1) = addVars (0, cp0, [])
      fun addCovers (e, cp) =
        if e >= ne then cp
        else
          let
            val row = Vector.sub (#elementRows m, e)
            val lits = Vector.foldr (fn (s, a) => Vector.sub (vars, s) :: a) [] row
            val (_, cp') = CpModel.addBoolOr lits cp
          in addCovers (e + 1, cp') end
      val cp2 = addCovers (0, cp1)
      fun addCaps (c, cp) =
        if c >= nc then cp
        else
          let
            val cap = Vector.sub (#capacities m, c)
            val pairs = Vector.sub (capPairs, c)
            val vs = List.map (fn (s, _) => Vector.sub (vars, s)) pairs
            val cs = List.map #2 pairs
            val lo = case #minCapacity cap of SOME v => FdDomain.Finite v | NONE => FdDomain.NegInf
            val hi = case #maxCapacity cap of SOME v => FdDomain.Finite v | NONE => FdDomain.PosInf
            val dom = FdDomain.interval (lo, hi)
            val (_, cp') = CpModel.addLinear {vars = vs, coeffs = cs, domain = dom} cp
          in addCaps (c + 1, cp') end
      val cp3 = addCaps (0, cp2)
      val cp4 =
        CpModel.setFloatObjective {
          vars = vars,
          coeffs = #subsetCosts m,
          offset = 0.0,
          maximize = false
        } cp3
      val cpLim0 = CpSatLimits.default
      val cpLim : CpSatLimits.t = {
        maxVars = Int.max (ns + 16, #maxVars cpLim0),
        maxConstraints = Int.max (ne + nc + 16, #maxConstraints cpLim0),
        maxBoolLiterals = #maxBoolLiterals cpLim0,
        maxDomainIntervals = #maxDomainIntervals cpLim0,
        maxConflicts = Int.max (1000, maxIters),
        maxBranches = Int.max (1000, maxIters),
        maxLpSolves = #maxLpSolves cpLim0,
        maxPresolvePasses = #maxPresolvePasses cpLim0,
        maxBytes = #maxBytes (#limits m)
      }
      val cpOpts : CpSolver.options = {
        presolve = true,
        symmetry = false,
        probing = true,
        useLp = true,
        useCuts = true,
        maxCutRounds = 4,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false,
        maxSolutions = NONE,
        fillTightenedDomains = false,
        randomSeed = 0w1,
        limits = cpLim
      }
      val resp = CpSolver.solve cpOpts cp4
      val iters = IntInf.toInt (#numBranches (#stats resp)) handle Overflow => maxIters
    in
      case #status resp of
        CpSolver.Infeasible => makeInfeasible (m, algName, iters)
      | CpSolver.ModelInvalid => makeInfeasible (m, algName, iters)
      | _ =>
          let
            val sv = #solution resp
            val sel =
              if Vector.length sv = ns then
                Vector.tabulate (ns, fn s => Vector.sub (sv, Vector.sub (vars, s)) = z1)
              else Vector.tabulate (ns, fn _ => false)
            val rep = checkSolution (m, sel)
          in
            if not (#feasible rep) then makeInfeasible (m, algName, iters)
            else
              let
                val st = if #status resp = CpSolver.Optimal then Optimal else Feasible
                val lb = if Real.isFinite (#bestObjectiveBound resp) then #bestObjectiveBound resp else 0.0
              in
                makeSolution (m, st, sel, lb, algName, iters)
              end
          end
    end

  (* ---- Public Solve Entrypoints ---- *)

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
      val cft = #cft opts
    in
      if #maxIterations opts <= 0 then
        E.fail (E.InvalidConfig, "SetCover.options.maxIterations must be strictly positive")
      else if not (Real.isFinite (#glsLambda opts)) orelse #glsLambda opts < 0.0 then
        E.fail (E.InvalidConfig, "SetCover.options.glsLambda must be finite and non-negative")
      else if #tabuTenure opts <= 0 then
        E.fail (E.InvalidConfig, "SetCover.options.tabuTenure must be strictly positive")
      else if #maxSubgradientIters cft <= 0 then
        E.fail (E.InvalidConfig, "SetCover.cft_options.maxSubgradientIters must be positive")
      else if not (Real.isFinite (#initialStepSize cft)) orelse #initialStepSize cft <= 0.0 then
        E.fail (E.InvalidConfig, "SetCover.cft_options.initialStepSize must be finite and positive")
      else if #maxPricingRounds cft <= 0 then
        E.fail (E.InvalidConfig, "SetCover.cft_options.maxPricingRounds must be positive")
      else if #maxCoreMultiplier cft <= 0 then
        E.fail (E.InvalidConfig, "SetCover.cft_options.maxCoreMultiplier must be positive")
      else ()
    end

  fun solveCore (opts : options) (rng : Random.gen) (m : model, initOpt : bool vector option)
      : solution * Random.gen =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val () =
        if #numSubsets m > #maxSubsets lim then
          E.fail (E.LimitExceeded, "model subset count exceeds options.limits.maxSubsets")
        else if #numElements m > #maxElements lim then
          E.fail (E.LimitExceeded, "model element count exceeds options.limits.maxElements")
        else ()
      val maxIters = Int.min (#maxIterations opts, #maxIterations lim)
      val algName = solverToString (#solver opts)
      val ne = #numElements m
      val ns = #numSubsets m
    in
      if ne = 0 andalso Vector.length (#capacities m) = 0 then
        (makeSolution (m, Optimal, Vector.tabulate (ns, fn _ => false), 0.0, algName, 0), rng)
      else if hasUncoverableElement m then
        (makeInfeasible (m, algName, 0), rng)
      else
        let
          val capMat = capacityWeightMatrix m
          fun finishHeur (sel : bool vector, iters : int, rngOut : Random.gen) : solution * Random.gen =
            let val rep = checkSolution (m, sel)
            in
              if #feasible rep then
                (makeSolution (m, Feasible, sel, 0.0, algName, iters), rngOut)
              else
                (makeInfeasible (m, algName, iters), rngOut)
            end
          fun ensureInitial () : bool vector =
            case initOpt of
              SOME iv =>
                let val rep = checkSolution (m, iv)
                in if #feasible rep then iv
                   else #1 (runWeightedGreedy (m, capMat, #subsetCosts m, unitElemWeights ne, NONE, NONE, true)) end
            | NONE => #1 (runWeightedGreedy (m, capMat, #subsetCosts m, unitElemWeights ne, NONE, NONE, true))
        in
          case #solver opts of
            Trivial =>
              let val (s, it) = runTrivial (m, capMat, #pruneAfter opts)
              in finishHeur (s, it, rng) end
          | Random =>
              let val (s, it, rng') = runRandom (m, capMat, rng, #pruneAfter opts)
              in finishHeur (s, it, rng') end
          | Greedy =>
              let val (s, it) =
                    runWeightedGreedy (m, capMat, #subsetCosts m, unitElemWeights ne, NONE, NONE, #pruneAfter opts)
              in finishHeur (s, it, rng) end
          | LazyElementDegree =>
              let val (s, it) = runLazyElementDegree (m, capMat, #pruneAfter opts)
              in finishHeur (s, it, rng) end
          | ElementDegreeScaledGreedy =>
              let val (s, it) =
                    runWeightedGreedy (m, capMat, #subsetCosts m, invDegElemWeights m, NONE, NONE, #pruneAfter opts)
              in finishHeur (s, it, rng) end
          | SteepestSearch =>
              let
                val init = ensureInitial ()
                val (s, it) = runSteepestSearch (m, capMat, init, maxIters)
              in finishHeur (s, it, rng) end
          | GuidedLocalSearch =>
              let
                val init = ensureInitial ()
                val (s, it) = runGuidedSearch (m, capMat, init, maxIters, #glsLambda opts, false, #tabuTenure opts)
              in finishHeur (s, it, rng) end
          | GuidedTabuSearch =>
              let
                val init = ensureInitial ()
                val (s, it) = runGuidedSearch (m, capMat, init, maxIters, #glsLambda opts, true, #tabuTenure opts)
              in finishHeur (s, it, rng) end
          | Cft =>
              (runCft (m, capMat, initOpt, #cft opts, maxIters, #pruneAfter opts), rng)
          | ExactMilp =>
              (solveExactMilp (m, maxIters), rng)
          | ExactCpSat =>
              (solveExactCpSat (m, maxIters), rng)
        end
    end

  fun solveWithRng opts rng m = solveCore opts rng (m, NONE)

  fun solve opts m = #1 (solveWithRng opts (Random.fromSeed 0w1) m)

  fun solveFromInitial opts rng (m, initSel) =
    if Vector.length initSel <> #numSubsets m then
      E.fail (E.InvalidModel, "initial selection length does not match numSubsets")
    else solveCore opts rng (m, SOME initSel)

  fun solveSubmodel opts rng (m, focusSubsets, fixedSel) =
    let
      val ns = #numSubsets m
      val ne = #numElements m
      val () =
        if Vector.length fixedSel <> ns then
          E.fail (E.InvalidModel, "fixed selection length does not match numSubsets")
        else ()
      val inFocus = Array.array (ns, false)
      val focusList =
        Vector.foldr (fn (s, acc) =>
          if s < 0 orelse s >= ns then
            E.fail (E.InvalidIndex, "focus subset index " ^ Int.toString s ^ " out of range")
          else if Array.sub (inFocus, s) then acc
          else (Array.update (inFocus, s, true); s :: acc)) [] focusSubsets
      val focusVec = Vector.fromList focusList
      val nFocus = Vector.length focusVec

      (* Determine elements already covered outside focus *)
      val coveredOut = Array.array (ne, false)
      val () =
        let
          fun lp s =
            if s >= ns then ()
            else
              (if not (Array.sub (inFocus, s)) andalso Vector.sub (fixedSel, s) then
                 Vector.app (fn e => Array.update (coveredOut, e, true)) (Vector.sub (#subsets m, s))
               else ();
               lp (s + 1))
        in lp 0 end

      val remElemOf = Array.array (ne, ~1)
      val nRemE = ref 0
      val () =
        let
          fun lp e =
            if e >= ne then ()
            else
              (if not (Array.sub (coveredOut, e)) then
                 (Array.update (remElemOf, e, !nRemE); nRemE := !nRemE + 1)
               else ();
               lp (e + 1))
        in lp 0 end

      val subCols =
        List.tabulate (nFocus, fn fi =>
          let
            val origS = Vector.sub (focusVec, fi)
            val c = Vector.sub (#subsetCosts m, origS)
            val es =
              Vector.foldr (fn (e, acc) =>
                let val re = Array.sub (remElemOf, e)
                in if re >= 0 then re :: acc else acc end) [] (Vector.sub (#subsets m, origS))
          in (c, es) end)

      val focusIdxOf = Array.array (ns, ~1)
      val () = Vector.appi (fn (fi, origS) => Array.update (focusIdxOf, origS, fi)) focusVec

      (* Project capacity constraints onto focus subsets subtracting fixed contribution *)
      val subCaps =
        Vector.foldr (fn (cap, acc) =>
          let
            val fixedW = ref z0
            val termsRev = ref ([] : capacity_term list)
            val () =
              Vector.app (fn t =>
                let val fi = Array.sub (focusIdxOf, #subset t)
                in
                  if fi >= 0 then
                    let val re = Array.sub (remElemOf, #element t)
                    in
                      (* Keep element 0 if element already covered outside focus so term weight stays attached to subset *)
                      if !nRemE > 0 then
                        termsRev := {subset = fi, element = if re >= 0 then re else 0, weight = #weight t} :: !termsRev
                      else ()
                    end
                  else if Vector.sub (fixedSel, #subset t) then
                    fixedW := IntInf.+ (!fixedW, #weight t)
                  else ()
                end) (#terms cap)
            val loOpt = Option.map (fn lo => IntInf.- (lo, !fixedW)) (#minCapacity cap)
            val hiOpt = Option.map (fn hi => IntInf.- (hi, !fixedW)) (#maxCapacity cap)
            (* Combine terms that mapped to the same (subset, element) *)
            val merged =
              List.foldl (fn (t, mp) =>
                let
                  val k = #subset t * Int.max (1, !nRemE) + #element t
                  val prev = Option.getOpt (IntMap.find (mp, k), (t, z0))
                in IntMap.insert (mp, k, (#1 prev, IntInf.+ (#2 prev, #weight t))) end)
                IntMap.empty (!termsRev)
            val mTerms =
              Vector.fromList (List.map (fn (t, w) =>
                {subset = #subset t, element = #element t, weight = w}) (IntMap.values merged))
          in
            if !nRemE = 0 andalso Vector.length mTerms = 0 then acc
            else {terms = mTerms, minCapacity = loOpt, maxCapacity = hiOpt} :: acc
          end) [] (#capacities m)

      val subModel =
        fromSubsets (#limits opts) {
          name = #name m ^ "_submodel",
          numElements = SOME (!nRemE),
          subsets = subCols,
          capacities = subCaps
        }
      val (subSol, rng') = solveWithRng opts rng subModel
    in
      if #status subSol = Infeasible orelse #status subSol = Invalid then
        (makeInfeasible (m, #algorithmName subSol, #iterations subSol), rng')
      else
        let
          val fullArr = Array.tabulate (ns, fn s => Vector.sub (fixedSel, s))
          val () =
            Vector.appi (fn (fi, origS) =>
              Array.update (fullArr, origS, Vector.sub (#selected subSol, fi))) focusVec
          val fullVec = Array.vector fullArr
          val rep = checkSolution (m, fullVec)
        in
          if not (#feasible rep) then
            (makeInfeasible (m, #algorithmName subSol, #iterations subSol), rng')
          else
            (makeSolution (m, #status subSol, fullVec, 0.0, #algorithmName subSol, #iterations subSol), rng')
        end
    end
end
