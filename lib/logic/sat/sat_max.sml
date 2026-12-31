(* Core-guided Weighted Partial MaxSAT solver with exact `IntInf.int` weights.

   Implements OLL (cardinality totalizer relaxation with lazy output activation
   and weight splitting), Fu-Malik / WPM1 (blocking variable AMO relaxation),
   and model-guided `LinearDown` descent over `SatCore` and `SatPb`, with weight
   stratification, deletion-based core minimization, and legacy/post-2022 WCNF
   codecs.

   Implements: SAT_MAX *)
structure SatMax :> SAT_MAX =
struct
  type lit = SatCore.lit
  type clause = SatCore.clause

  datatype method =
      Oll
    | FuMalik
    | LinearDown

  type soft_clause = {
    weight : IntInf.int,
    clause : clause
  }

  type wcnf = {
    numVars : int,
    hard : clause vector,
    soft : soft_clause vector
  }

  type options = {
    method : method,
    stratify : bool,
    minimizeCores : bool,
    satOptions : SatCore.options
  }

  datatype result =
      Optimal of {
        model : SatCore.model,
        cost : IntInf.int,
        coresFound : int,
        satCalls : int
      }
    | Feasible of {
        model : SatCore.model,
        cost : IntInf.int,
        lowerBound : IntInf.int,
        coresFound : int,
        satCalls : int
      }
    | Unsat of {
        satCalls : int
      }
    | Unknown of {
        reason : string,
        lowerBound : IntInf.int,
        coresFound : int,
        satCalls : int
      }

  val defaultOptions : options = {
    method = Oll,
    stratify = true,
    minimizeCores = true,
    satOptions = SatCore.defaultOptions
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  fun isValidLit (numVars : int, l : lit) : bool =
    l <> 0 andalso l >= ~numVars andalso l <= numVars

  fun fmtLit (l : lit) : string =
    if l < 0 then "-" ^ Int.toString (~l) else Int.toString l

  fun dedupClauseLits (cl : clause) : lit list option =
    let
      val lits = Vector.foldr op:: [] cl
      val sorted = ListSort.sort Int.compare lits
      fun scan ([], acc) = SOME (List.rev acc)
        | scan (l :: rest, acc) =
            if List.exists (fn x => x = ~l) acc then NONE
            else if List.exists (fn x => x = l) acc then scan (rest, acc)
            else scan (rest, l :: acc)
    in
      scan (sorted, [])
    end

  fun validateWcnf (lim : SatCore.limits, {numVars, hard, soft} : wcnf) : unit =
    let
      val () = SatCore.validateLimits lim
      val nHard = Vector.length hard
      val nSoft = Vector.length soft
      val () =
        if numVars < 0 then
          SatError.fail (SatError.InvalidFormula, "SatMax: numVars must be non-negative")
        else if numVars > #maxVars lim then
          SatError.fail (SatError.LimitExceeded, "SatMax: numVars exceeds maxVars")
        else if nHard + nSoft > #maxClauses lim then
          SatError.fail (SatError.LimitExceeded, "SatMax: total clause count exceeds maxClauses")
        else ()
      val maxLits = #maxTotalLits lim
      val totLits = ref 0
      fun checkClause (cl : clause) : unit =
        let
          val m = Vector.length cl
          val next = !totLits + m
        in
          if next > maxLits then
            SatError.fail (SatError.LimitExceeded, "SatMax: total literal count exceeds maxTotalLits")
          else
            let
              val () = totLits := next
              fun loop j =
                if j >= m then ()
                else if not (isValidLit (numVars, Vector.sub (cl, j))) then
                  SatError.fail (SatError.InvalidLiteral, "SatMax: clause contains invalid literal")
                else loop (j + 1)
            in
              loop 0
            end
        end
      val () = Vector.app checkClause hard
      val () =
        Vector.app
          (fn {weight, clause} =>
             if IntInf.<= (weight, z0) then
               SatError.fail (SatError.InvalidFormula, "SatMax: soft clause weight must be strictly positive")
             else
               checkClause clause)
          soft
    in
      ()
    end

  (* ---- Independent Cost Evaluator ---- *)

  fun evaluateCost ({numVars, hard, soft} : wcnf, m : SatCore.model) : IntInf.int option =
    if numVars < 0 then
      NONE
    else
      let
        fun validCl cl = Vector.all (fn l => isValidLit (numVars, l)) cl
        val validInst =
          Vector.all validCl hard
          andalso Vector.all (fn {weight, clause} => IntInf.> (weight, z0) andalso validCl clause) soft
      in
        if not validInst then NONE
        else
          let
            val assign = Array.array (numVars, 0)
            fun load [] = true
              | load ((v, b) :: rest) =
                  if v < 1 orelse v > numVars then false
                  else
                    let
                      val want = if b then 1 else ~1
                      val cur = Array.sub (assign, v - 1)
                    in
                      if cur <> 0 andalso cur <> want then false
                      else (Array.update (assign, v - 1, want); load rest)
                    end
            fun litTrue (l : lit) : bool =
              if l > 0 then Array.sub (assign, l - 1) = 1
              else Array.sub (assign, ~l - 1) = ~1
            fun clauseSat (cl : clause) : bool =
              Vector.exists litTrue cl
          in
            if not (load m) then NONE
            else if not (Vector.all clauseSat hard) then NONE
            else
              let
                val cost =
                  Vector.foldl
                    (fn ({weight, clause}, acc) =>
                       if clauseSat clause then acc else IntInf.+ (acc, weight))
                    z0
                    soft
              in
                SOME cost
              end
          end
      end

  fun projectModel (numVars : int, m : SatCore.model) : SatCore.model =
    List.filter (fn (v, _) => v >= 1 andalso v <= numVars) m

  (* ---- Core-Guided OLL, Fu-Malik, and LinearDown Solver ---- *)

  type tot_cont = {outputs : lit vector, nextIdx : int}

  fun solve (opts : options) (inst as {numVars, hard, soft} : wcnf) : result =
    let
      val satOpts = #satOptions opts
      val _ = SatCore.fromCnf satOpts {numVars = 0, clauses = Vector.fromList []}
      val lim = #limits satOpts
      val () = validateWcnf (lim, inst)

      val maxVars = #maxVars lim
      val maxClauses = #maxClauses lim
      val maxTotalLits = #maxTotalLits lim

      fun mkSubOpts (remConflicts : int) : SatCore.options =
        {
          restarts = #restarts satOpts,
          inprocessing = #inprocessing satOpts,
          phaseSaving = #phaseSaving satOpts,
          proofMode = SatCore.LogNone,
          limits = {
            maxVars = maxVars,
            maxClauses = maxClauses,
            maxTotalLits = maxTotalLits,
            maxConflicts = Int.max (1, remConflicts),
            maxDecisions = #maxDecisions lim,
            maxBytes = #maxBytes lim
          }
        }

      val nextVar : int ref = ref (numVars + 1)
      val clausesRev : clause list ref = ref (Vector.foldl op:: [] hard)
      val clCount : int ref = ref (Vector.length hard)
      val litCount : int ref =
        ref (Vector.foldl (fn (cl, acc) => acc + Vector.length cl) 0 hard)

      fun freshVar () : int =
        let
          val v = !nextVar
        in
          if v > maxVars then
            SatError.fail (SatError.LimitExceeded, "SatMax: auxiliary variables exceed maxVars")
          else
            (nextVar := v + 1; v)
        end

      fun emit (lits : lit list) : unit =
        let
          val m = List.length lits
          val nc = !clCount + 1
          val nl = !litCount + m
        in
          if nc > maxClauses then
            SatError.fail (SatError.LimitExceeded, "SatMax: clause count exceeds maxClauses")
          else if nl > maxTotalLits then
            SatError.fail (SatError.LimitExceeded, "SatMax: total literal count exceeds maxTotalLits")
          else
            (clCount := nc;
             litCount := nl;
             clausesRev := Vector.fromList lits :: !clausesRev)
        end

      fun emitAmo (xs : lit list) : unit =
        let
          val n = List.length xs
        in
          if n <= 1 then ()
          else if n <= 6 then
            let
              fun pairs [] = ()
                | pairs (x :: rest) = (List.app (fn y => emit [~x, ~y]) rest; pairs rest)
            in
              pairs xs
            end
          else
            let
              fun group3 ([], cmdsRev) = List.rev cmdsRev
                | group3 ([a], cmdsRev) = List.rev (a :: cmdsRev)
                | group3 ([a, b], cmdsRev) =
                    let
                      val g = freshVar ()
                    in
                      emit [~a, ~b];
                      emit [~a, g];
                      emit [~b, g];
                      List.rev (g :: cmdsRev)
                    end
                | group3 (a :: b :: c :: rest, cmdsRev) =
                    let
                      val g = freshVar ()
                    in
                      emit [~a, ~b];
                      emit [~a, ~c];
                      emit [~b, ~c];
                      emit [~a, g];
                      emit [~b, g];
                      emit [~c, g];
                      group3 (rest, g :: cmdsRev)
                    end
            in
              emitAmo (group3 (xs, []))
            end
        end

      (* Bailleux-Boufkhad cardinality totalizer for OLL relaxation. *)
      fun buildTotalizer (inputs : lit list) : lit vector =
        let
          val m = List.length inputs
        in
          if m <= 1 then
            Vector.fromList inputs
          else
            let
              val mid = m div 2
              val leftOuts = buildTotalizer (List.take (inputs, mid))
              val rightOuts = buildTotalizer (List.drop (inputs, mid))
              val p = Vector.length leftOuts
              val q = Vector.length rightOuts
              val outs = Vector.tabulate (p + q, fn _ => freshVar ())
              fun emitLeft i =
                if i >= p then ()
                else
                  (emit [~(Vector.sub (leftOuts, i)), Vector.sub (outs, i)];
                   emitLeft (i + 1))
              fun emitRight j =
                if j >= q then ()
                else
                  (emit [~(Vector.sub (rightOuts, j)), Vector.sub (outs, j)];
                   emitRight (j + 1))
              fun emitCross i =
                if i >= p then ()
                else
                  let
                    val li = ~(Vector.sub (leftOuts, i))
                    fun inner j =
                      if j >= q then ()
                      else
                        (emit [li, ~(Vector.sub (rightOuts, j)), Vector.sub (outs, i + j + 1)];
                         inner (j + 1))
                  in
                    inner 0;
                    emitCross (i + 1)
                  end
              val () = emitLeft 0
              val () = emitRight 0
              val () = emitCross 0
            in
              outs
            end
        end

      fun runLinearDown () : result =
        let
          val satCalls = ref 0
          val totalConflicts = ref 0
          val baseCnf : SatCore.cnf = {numVars = numVars, clauses = hard}
        in
          satCalls := 1;
          case SatCore.solve (mkSubOpts (#maxConflicts lim)) baseCnf of
            SatCore.Unsat _ => Unsat {satCalls = !satCalls}
          | SatCore.Unknown {reason, ...} =>
              Unknown {reason = reason, lowerBound = z0, coresFound = 0, satCalls = !satCalls}
          | SatCore.Sat {model, conflicts, ...} =>
              let
                val () = totalConflicts := conflicts
                val initProj = projectModel (numVars, model)
                val initCost =
                  case evaluateCost (inst, initProj) of
                    SOME c => c
                  | NONE => z0
                val baseCost = ref z0
                val violTermsRev : (IntInf.int * lit) list ref = ref ([] : (IntInf.int * lit) list)
                val () =
                  Vector.app
                    (fn {weight, clause} =>
                       case dedupClauseLits clause of
                         NONE => ()
                       | SOME [] => baseCost := IntInf.+ (!baseCost, weight)
                       | SOME [l] => violTermsRev := (weight, ~l) :: !violTermsRev
                       | SOME lits =>
                           let
                             val b = freshVar ()
                           in
                             emit (b :: lits);
                             violTermsRev := (weight, b) :: !violTermsRev
                           end)
                    soft
                val violTerms = List.rev (!violTermsRev)
                val baseHardClauses = List.rev (!clausesRev)
                val baseHardCount = List.length baseHardClauses
                val baseVars = !nextVar - 1

                fun descentLoop (bestM : SatCore.model, bestC : IntInf.int) : result =
                  if IntInf.<= (bestC, !baseCost) then
                    Optimal {model = bestM, cost = bestC, coresFound = 0, satCalls = !satCalls}
                  else
                    let
                      val rem = #maxConflicts lim - !totalConflicts
                    in
                      if rem <= 0 then
                        Feasible {
                          model = bestM,
                          cost = bestC,
                          lowerBound = !baseCost,
                          coresFound = 0,
                          satCalls = !satCalls
                        }
                      else
                        let
                          val target = IntInf.- (IntInf.- (bestC, !baseCost), z1)
                          val boundPb : SatPb.pb_constraint = {
                            terms = violTerms,
                            rel = SatPb.Le,
                            rhs = target
                          }
                          val pbCnfOpt =
                            (SOME (SatPb.encodeToCnf lim {
                               numVars = baseVars,
                               objective = [],
                               constraints = [boundPb]
                             }))
                            handle SatError.Error {code = SatError.LimitExceeded, ...} => NONE
                        in
                          case pbCnfOpt of
                            NONE =>
                              Feasible {
                                model = bestM,
                                cost = bestC,
                                lowerBound = !baseCost,
                                coresFound = 0,
                                satCalls = !satCalls
                              }
                          | SOME pbCnf =>
                              if baseHardCount + Vector.length (#clauses pbCnf) > maxClauses then
                                Feasible {
                                  model = bestM,
                                  cost = bestC,
                                  lowerBound = !baseCost,
                                  coresFound = 0,
                                  satCalls = !satCalls
                                }
                              else
                                let
                                  val combined : SatCore.cnf = {
                                    numVars = #numVars pbCnf,
                                    clauses = Vector.concat [Vector.fromList baseHardClauses, #clauses pbCnf]
                                  }
                                  val () = satCalls := !satCalls + 1
                                  val stepRes =
                                    (SOME (SatCore.solve (mkSubOpts rem) combined))
                                    handle SatError.Error {code = SatError.LimitExceeded, ...} => NONE
                                in
                                  case stepRes of
                                    NONE =>
                                      Feasible {
                                        model = bestM,
                                        cost = bestC,
                                        lowerBound = !baseCost,
                                        coresFound = 0,
                                        satCalls = !satCalls
                                      }
                                  | SOME (SatCore.Sat {model = m2, conflicts = c2, ...}) =>
                                      let
                                        val () = totalConflicts := !totalConflicts + c2
                                        val proj2 = projectModel (numVars, m2)
                                        val cNew =
                                          case evaluateCost (inst, proj2) of
                                            SOME c => c
                                          | NONE => bestC
                                      in
                                        if IntInf.< (cNew, bestC) then
                                          descentLoop (proj2, cNew)
                                        else
                                          Optimal {
                                            model = bestM,
                                            cost = bestC,
                                            coresFound = 0,
                                            satCalls = !satCalls
                                          }
                                      end
                                  | SOME (SatCore.Unsat {conflicts = c2, ...}) =>
                                      (totalConflicts := !totalConflicts + c2;
                                       Optimal {
                                         model = bestM,
                                         cost = bestC,
                                         coresFound = 0,
                                         satCalls = !satCalls
                                       })
                                  | SOME (SatCore.Unknown {conflicts = c2, ...}) =>
                                      (totalConflicts := !totalConflicts + c2;
                                       Feasible {
                                         model = bestM,
                                         cost = bestC,
                                         lowerBound = !baseCost,
                                         coresFound = 0,
                                         satCalls = !satCalls
                                       })
                                end
                        end
                    end
              in
                descentLoop (initProj, initCost)
              end
        end

      fun runCoreGuided (useOll : bool) : result =
        let
          val satCalls = ref 0
          val coresFound = ref 0
          val totalConflicts = ref 0
          val lowerBound = ref z0
          val bestModel : SatCore.model option ref = ref NONE
          val bestCost : IntInf.int option ref = ref NONE
          val weights : IntInf.int IntMap.map ref = ref (IntMap.empty : IntInf.int IntMap.map)
          val totMap : tot_cont IntMap.map ref = ref (IntMap.empty : tot_cont IntMap.map)

          fun addAssumptionWeight (l : lit, w : IntInf.int) : unit =
            weights := IntMap.insertWith IntInf.+ (!weights, l, w)

          (* Initialize soft assumptions. *)
          val () =
            Vector.app
              (fn {weight, clause} =>
                 case dedupClauseLits clause of
                   NONE => ()
                 | SOME [] => lowerBound := IntInf.+ (!lowerBound, weight)
                 | SOME [l] => addAssumptionWeight (l, weight)
                 | SOME lits =>
                     let
                       val a = freshVar ()
                     in
                       emit (~a :: lits);
                       addAssumptionWeight (a, weight)
                     end)
              soft

          fun maxWeightBelow (boundOpt : IntInf.int option) : IntInf.int option =
            IntMap.foldli
              (fn (_, w, best) =>
                 let
                   val eligible =
                     case boundOpt of
                       NONE => true
                     | SOME b => IntInf.< (w, b)
                 in
                   if not eligible then best
                   else
                     case best of
                       NONE => SOME w
                     | SOME cur => if IntInf.> (w, cur) then SOME w else best
                 end)
              NONE
              (!weights)

          val strataThreshold : IntInf.int ref =
            ref (if #stratify opts then
                   (case maxWeightBelow NONE of SOME w => w | NONE => z0)
                 else
                   z0)

          fun activeAssumptionsForStratum () : lit list =
            let
              val th = !strataThreshold
            in
              IntMap.foldli
                (fn (l, w, acc) => if IntInf.>= (w, th) then l :: acc else acc)
                []
                (!weights)
            end

          fun mkResultOnLimit (reason : string) : result =
            case (!bestModel, !bestCost) of
              (SOME m, SOME c) =>
                Feasible {
                  model = m,
                  cost = c,
                  lowerBound = !lowerBound,
                  coresFound = !coresFound,
                  satCalls = !satCalls
                }
            | _ =>
                Unknown {
                  reason = reason,
                  lowerBound = !lowerBound,
                  coresFound = !coresFound,
                  satCalls = !satCalls
                }

          (* Deletion-based core minimization with bounded per-probe conflicts. *)
          fun minimizeCore (curCnf : SatCore.cnf, core : lit list) : lit list =
            if not (#minimizeCores opts) orelse List.length core <= 1 then core
            else
              let
                fun tryDrop (curCore : lit list, idx : int) : lit list =
                  if idx >= List.length curCore orelse List.length curCore <= 1 then curCore
                  else
                    let
                      val rem = #maxConflicts lim - !totalConflicts
                    in
                      if rem <= 0 then curCore
                      else
                        let
                          val probeBudget = Int.min (500, rem)
                          val st = SatCore.fromCnf (mkSubOpts probeBudget) curCnf
                          val candidate =
                            List.take (curCore, idx) @ List.drop (curCore, idx + 1)
                          val () = satCalls := !satCalls + 1
                        in
                          case SatCore.solveWithAssumptions (candidate, st) of
                            SatCore.Unsat {core = subCore, conflicts = c2, ...} =>
                              (totalConflicts := !totalConflicts + c2;
                               if List.null subCore then []
                               else tryDrop (subCore, 0))
                          | SatCore.Sat {conflicts = c2, ...} =>
                              (totalConflicts := !totalConflicts + c2;
                               tryDrop (curCore, idx + 1))
                          | SatCore.Unknown {conflicts = c2, ...} =>
                              (totalConflicts := !totalConflicts + c2;
                               tryDrop (curCore, idx + 1))
                        end
                    end
              in
                tryDrop (core, 0)
              end

          fun advanceTotalizerIfAny (l : lit, w : IntInf.int) : unit =
            case IntMap.find (!totMap, l) of
              NONE => ()
            | SOME {outputs, nextIdx} =>
                if nextIdx < Vector.length outputs then
                  let
                    val nextLit = ~(Vector.sub (outputs, nextIdx))
                  in
                    addAssumptionWeight (nextLit, w);
                    if nextIdx + 1 < Vector.length outputs then
                      totMap := IntMap.insert (!totMap, nextLit, {outputs = outputs, nextIdx = nextIdx + 1})
                    else ()
                  end
                else ()

          fun relaxCore (core : lit list, minW : IntInf.int) : unit =
            let
              (* Weight splitting: subtract minW from every core literal. *)
              fun splitLit (l : lit) : unit =
                case IntMap.find (!weights, l) of
                  NONE => ()
                | SOME w =>
                    let
                      val remW = IntInf.- (w, minW)
                    in
                      if IntInf.> (remW, z0) then
                        weights := IntMap.insert (!weights, l, remW)
                      else
                        weights := IntMap.remove (!weights, l)
                    end
              val () = List.app splitLit core
              val k = List.length core
            in
              if k = 1 then
                let
                  val l = List.hd core
                in
                  emit [~l];
                  if useOll then advanceTotalizerIfAny (l, minW) else ()
                end
              else if useOll then
                let
                  val () = List.app (fn l => advanceTotalizerIfAny (l, minW)) core
                  val outs = buildTotalizer (List.map ~ core)
                  val secondLit = ~(Vector.sub (outs, 1))
                in
                  addAssumptionWeight (secondLit, minW);
                  if Vector.length outs > 2 then
                    totMap := IntMap.insert (!totMap, secondLit, {outputs = outs, nextIdx = 2})
                  else ()
                end
              else
                (* Fu-Malik / WPM1 core relaxation with AMO over blocking variables. *)
                let
                  fun mkRelax (l : lit) : lit =
                    let
                      val r = freshVar ()
                      val lNew = freshVar ()
                    in
                      emit [~lNew, l, r];
                      addAssumptionWeight (lNew, minW);
                      r
                    end
                  val rVars = List.map mkRelax core
                in
                  emitAmo rVars
                end
            end

          fun loop () : result =
            let
              val rem = #maxConflicts lim - !totalConflicts
            in
              if rem <= 0 then
                mkResultOnLimit "SatMax: conflict limit reached"
              else
                let
                  val curAssumps = activeAssumptionsForStratum ()
                  val curCnf : SatCore.cnf = {
                    numVars = !nextVar - 1,
                    clauses = Vector.fromList (List.rev (!clausesRev))
                  }
                  val st = SatCore.fromCnf (mkSubOpts rem) curCnf
                  val () = satCalls := !satCalls + 1
                in
                  case SatCore.solveWithAssumptions (curAssumps, st) of
                    SatCore.Sat {model, conflicts, ...} =>
                      let
                        val () = totalConflicts := !totalConflicts + conflicts
                        val proj = projectModel (numVars, model)
                        val curCost =
                          case evaluateCost (inst, proj) of
                            SOME c => c
                          | NONE => !lowerBound
                        val () =
                          case !bestCost of
                            NONE => (bestModel := SOME proj; bestCost := SOME curCost)
                          | SOME prev =>
                              if IntInf.< (curCost, prev) then
                                (bestModel := SOME proj; bestCost := SOME curCost)
                              else ()
                        val bestC = Option.valOf (!bestCost)
                        val bestM = Option.valOf (!bestModel)
                      in
                        if bestC = !lowerBound then
                          Optimal {
                            model = bestM,
                            cost = bestC,
                            coresFound = !coresFound,
                            satCalls = !satCalls
                          }
                        else
                          case maxWeightBelow (SOME (!strataThreshold)) of
                            NONE =>
                              Optimal {
                                model = bestM,
                                cost = bestC,
                                coresFound = !coresFound,
                                satCalls = !satCalls
                              }
                          | SOME nextTh =>
                              (strataThreshold := nextTh;
                               loop ())
                      end
                  | SatCore.Unsat {core = rawCore, conflicts, ...} =>
                      let
                        val () = totalConflicts := !totalConflicts + conflicts
                      in
                        if List.null rawCore then
                          Unsat {satCalls = !satCalls}
                        else
                          let
                            val () = coresFound := !coresFound + 1
                            val core = minimizeCore (curCnf, rawCore)
                          in
                            if List.null core then
                              Unsat {satCalls = !satCalls}
                            else
                              let
                                val minW =
                                  List.foldl
                                    (fn (l, accOpt) =>
                                       case IntMap.find (!weights, l) of
                                         NONE => accOpt
                                       | SOME w =>
                                           (case accOpt of
                                              NONE => SOME w
                                            | SOME cur => if IntInf.< (w, cur) then SOME w else accOpt))
                                    NONE
                                    core
                              in
                                case minW of
                                  NONE => Unsat {satCalls = !satCalls}
                                | SOME w =>
                                    let
                                      val () = lowerBound := IntInf.+ (!lowerBound, w)
                                    in
                                      case (!bestModel, !bestCost) of
                                        (SOME bm, SOME bc) =>
                                          if bc = !lowerBound then
                                            Optimal {
                                              model = bm,
                                              cost = bc,
                                              coresFound = !coresFound,
                                              satCalls = !satCalls
                                            }
                                          else
                                            let
                                              val relaxOk =
                                                (relaxCore (core, w); true)
                                                handle SatError.Error {code = SatError.LimitExceeded, ...} => false
                                            in
                                              if relaxOk then loop ()
                                              else mkResultOnLimit "SatMax: relaxation exceeded limits"
                                            end
                                      | _ =>
                                          let
                                            val relaxOk =
                                              (relaxCore (core, w); true)
                                              handle SatError.Error {code = SatError.LimitExceeded, ...} => false
                                          in
                                            if relaxOk then loop ()
                                            else mkResultOnLimit "SatMax: relaxation exceeded limits"
                                          end
                                    end
                              end
                          end
                      end
                  | SatCore.Unknown {reason, conflicts, ...} =>
                      (totalConflicts := !totalConflicts + conflicts;
                       mkResultOnLimit reason)
                end
            end
        in
          loop ()
        end
    in
      case #method opts of
        Oll => runCoreGuided true
      | FuMalik => runCoreGuided false
      | LinearDown => runLinearDown ()
    end

  (* ---- Legacy & Post-2022 WCNF Parser and Post-2022 Formatter ---- *)

  fun parseWcnf (lim : SatCore.limits) (text : string) : wcnf =
    let
      val () = SatCore.validateLimits lim
      val len = String.size text
      val () =
        if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
          SatError.fail (SatError.LimitExceeded, "SatMax.parseWcnf: input exceeds maxBytes")
        else ()

      val maxVars = #maxVars lim
      val maxClauses = #maxClauses lim
      val maxTotalLits = #maxTotalLits lim
      val maxWeightDigits = 1000

      fun isHorizWs c = (c = #" " orelse c = #"\t" orelse c = #"\r")
      fun isWs c = (isHorizWs c orelse c = #"\n")
      fun isDigit c = (c >= #"0" andalso c <= #"9")

      fun skipLine i =
        if i >= len then len
        else if String.sub (text, i) = #"\n" then i + 1
        else skipLine (i + 1)

      fun skipHorizWs i =
        if i < len andalso isHorizWs (String.sub (text, i)) then skipHorizWs (i + 1)
        else i

      fun skipBlanksAndComments i =
        if i >= len then len
        else
          let
            val j = skipHorizWs i
          in
            if j >= len then len
            else
              let
                val c = String.sub (text, j)
              in
                if c = #"\n" then skipBlanksAndComments (j + 1)
                else if c = #"c" then skipBlanksAndComments (skipLine (j + 1))
                else j
              end
          end

      fun parseNatBounded (i : int, cap : int, label : string) : int * int =
        if i >= len orelse not (isDigit (String.sub (text, i))) then
          SatError.fail (SatError.CodecError, "SatMax.parseWcnf: expected integer for " ^ label)
        else
          let
            fun loop (k, acc) =
              if k < len andalso isDigit (String.sub (text, k)) then
                let
                  val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
                in
                  if d > cap orelse acc > (cap - d) div 10 then
                    SatError.fail (SatError.LimitExceeded, "SatMax.parseWcnf: " ^ label ^ " exceeds limit")
                  else
                    loop (k + 1, acc * 10 + d)
                end
              else
                (acc, k)
          in
            loop (i, 0)
          end

      fun parsePosIntInf (i : int, label : string) : IntInf.int * int =
        if i >= len orelse not (isDigit (String.sub (text, i))) then
          SatError.fail (SatError.CodecError, "SatMax.parseWcnf: expected positive integer for " ^ label)
        else
          let
            val ten = IntInf.fromInt 10
            fun loop (k, acc, dCnt) =
              if k < len andalso isDigit (String.sub (text, k)) then
                if dCnt >= maxWeightDigits then
                  SatError.fail (SatError.LimitExceeded, "SatMax.parseWcnf: " ^ label ^ " exceeds digit limit")
                else
                  let
                    val d = IntInf.fromInt (Char.ord (String.sub (text, k)) - Char.ord #"0")
                  in
                    loop (k + 1, IntInf.+ (IntInf.* (acc, ten), d), dCnt + 1)
                  end
              else
                (acc, k)
            val (v, afterIdx) = loop (i, z0, 0)
          in
            if afterIdx < len andalso not (isWs (String.sub (text, afterIdx))) then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: malformed " ^ label ^ " token")
            else if IntInf.<= (v, z0) then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: " ^ label ^ " must be strictly positive")
            else
              (v, afterIdx)
          end

      fun parseLitToken (i : int, varBound : int) : int * int =
        let
          val c = String.sub (text, i)
          val (neg, startIdx) =
            if c = #"-" then (true, i + 1)
            else if isDigit c then (false, i)
            else SatError.fail (SatError.CodecError, "SatMax.parseWcnf: unexpected character in clause")
          val () =
            if startIdx >= len orelse not (isDigit (String.sub (text, startIdx))) then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: expected digits in literal")
            else ()
          fun digits (k, acc) =
            if k < len andalso isDigit (String.sub (text, k)) then
              let
                val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
              in
                if d > varBound orelse acc > (varBound - d) div 10 then
                  SatError.fail (SatError.InvalidLiteral, "SatMax.parseWcnf: literal variable out of range")
                else
                  digits (k + 1, acc * 10 + d)
              end
            else
              (acc, k)
          val (mag, afterIdx) = digits (startIdx, 0)
        in
          if afterIdx < len andalso not (isWs (String.sub (text, afterIdx))) then
            SatError.fail (SatError.CodecError, "SatMax.parseWcnf: malformed literal token")
          else if neg andalso mag = 0 then
            SatError.fail (SatError.InvalidLiteral, "SatMax.parseWcnf: '-0' is invalid")
          else
            (if neg then ~mag else mag, afterIdx)
        end

      fun readClauseLits (i : int, varBound : int, maxVarSeen : int ref, totLits : int ref)
          : clause * int =
        let
          fun skipWs k =
            if k < len andalso isWs (String.sub (text, k)) then skipWs (k + 1)
            else k
          fun go (k, accRev) =
            let
              val j = skipWs k
            in
              if j >= len then
                SatError.fail (SatError.CodecError, "SatMax.parseWcnf: unterminated clause before EOF")
              else
                let
                  val (l, nextI) = parseLitToken (j, varBound)
                in
                  if l = 0 then
                    (Vector.fromList (List.rev accRev), nextI)
                  else
                    let
                      val v = if l < 0 then ~l else l
                      val nt = !totLits + 1
                    in
                      if nt > maxTotalLits then
                        SatError.fail (SatError.LimitExceeded, "SatMax.parseWcnf: total literals exceed maxTotalLits")
                      else
                        (totLits := nt;
                         if v > !maxVarSeen then maxVarSeen := v else ();
                         go (nextI, l :: accRev))
                    end
                end
            end
        in
          go (i, [])
        end

      val p0 = skipBlanksAndComments 0
    in
      if p0 < len andalso String.sub (text, p0) = #"p" then
        (* Legacy WCNF format: p wcnf <numVars> <numClauses> [<top>] *)
        let
          val p1 = p0 + 1
          val () =
            if p1 >= len orelse not (isHorizWs (String.sub (text, p1))) then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: malformed 'p wcnf' header")
            else ()
          val p2 = skipHorizWs p1
          val () =
            if p2 + 4 > len orelse String.substring (text, p2, 4) <> "wcnf" then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: header format must be 'wcnf'")
            else ()
          val p3 = p2 + 4
          val () =
            if p3 >= len orelse not (isHorizWs (String.sub (text, p3))) then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: expected whitespace after 'wcnf'")
            else ()
          val (numVars, p4) = parseNatBounded (skipHorizWs p3, maxVars, "numVars")
          val () =
            if p4 >= len orelse not (isHorizWs (String.sub (text, p4))) then
              SatError.fail (SatError.CodecError, "SatMax.parseWcnf: expected whitespace after numVars")
            else ()
          val (numClauses, p5) = parseNatBounded (skipHorizWs p4, maxClauses, "numClauses")
          val p6 = skipHorizWs p5
          val (topOpt, bodyStart) =
            if p6 >= len then (NONE, len)
            else if String.sub (text, p6) = #"\n" then (NONE, p6 + 1)
            else
              let
                val (topVal, p7) = parsePosIntInf (p6, "top weight")
                val p8 = skipHorizWs p7
              in
                if p8 >= len then (SOME topVal, len)
                else if String.sub (text, p8) = #"\n" then (SOME topVal, p8 + 1)
                else SatError.fail (SatError.CodecError, "SatMax.parseWcnf: unexpected trailing header tokens")
              end

          val maxSeen = ref 0
          val totLits = ref 0

          fun parseLegacy (i, hardRev, softRev, cnt) =
            let
              val j = skipBlanksAndComments i
            in
              if j >= len then
                if cnt <> numClauses then
                  SatError.fail (SatError.CodecError, "SatMax.parseWcnf: clause count does not match header")
                else
                  {
                    numVars = numVars,
                    hard = Vector.fromList (List.rev hardRev),
                    soft = Vector.fromList (List.rev softRev)
                  }
              else if cnt >= numClauses then
                SatError.fail (SatError.CodecError, "SatMax.parseWcnf: more clauses than declared in header")
              else
                let
                  val (w, i1) = parsePosIntInf (j, "clause weight")
                  val (cl, i2) = readClauseLits (i1, numVars, maxSeen, totLits)
                  val isHard =
                    case topOpt of
                      NONE => false
                    | SOME top => IntInf.>= (w, top)
                in
                  if isHard then
                    parseLegacy (i2, cl :: hardRev, softRev, cnt + 1)
                  else
                    parseLegacy (i2, hardRev, {weight = w, clause = cl} :: softRev, cnt + 1)
                end
            end
        in
          parseLegacy (bodyStart, [], [], 0)
        end
      else
        (* Post-2022 WCNF format: 'h <lits> 0' or '<weight> <lits> 0' *)
        let
          val maxSeen = ref 0
          val totLits = ref 0

          fun parseModern (i, hardRev, softRev, cnt) =
            let
              val j = skipBlanksAndComments i
            in
              if j >= len then
                {
                  numVars = !maxSeen,
                  hard = Vector.fromList (List.rev hardRev),
                  soft = Vector.fromList (List.rev softRev)
                }
              else if cnt >= maxClauses then
                SatError.fail (SatError.LimitExceeded, "SatMax.parseWcnf: clause count exceeds maxClauses")
              else if String.sub (text, j) = #"h"
                      andalso (j + 1 < len andalso isWs (String.sub (text, j + 1))) then
                let
                  val (cl, i2) = readClauseLits (j + 1, maxVars, maxSeen, totLits)
                in
                  parseModern (i2, cl :: hardRev, softRev, cnt + 1)
                end
              else
                let
                  val (w, i1) = parsePosIntInf (j, "soft clause weight")
                  val (cl, i2) = readClauseLits (i1, maxVars, maxSeen, totLits)
                in
                  parseModern (i2, hardRev, {weight = w, clause = cl} :: softRev, cnt + 1)
                end
            end
        in
          parseModern (p0, [], [], 0)
        end
    end

  fun formatWcnf ({numVars, hard, soft} : wcnf) : string =
    let
      val () =
        if numVars < 0 then
          SatError.fail (SatError.InvalidFormula, "SatMax.formatWcnf: numVars must be non-negative")
        else ()
      val buf = CharBuf.new 128

      fun emitClause (cl : clause) : unit =
        let
          val m = Vector.length cl
          fun go j =
            if j >= m then CharBuf.pushString (buf, "0\n")
            else
              let
                val l = Vector.sub (cl, j)
              in
                if not (isValidLit (numVars, l)) then
                  SatError.fail (SatError.InvalidLiteral, "SatMax.formatWcnf: literal out of range")
                else
                  (CharBuf.pushString (buf, fmtLit l);
                   CharBuf.pushChar (buf, #" ");
                   go (j + 1))
              end
        in
          go 0
        end

      val () =
        Vector.app
          (fn cl =>
             (CharBuf.pushString (buf, "h ");
              emitClause cl))
          hard

      val () =
        Vector.app
          (fn {weight, clause} =>
             if IntInf.<= (weight, z0) then
               SatError.fail (SatError.InvalidFormula, "SatMax.formatWcnf: soft clause weight must be strictly positive")
             else
               (CharBuf.pushString (buf, IntInf.toString weight);
                CharBuf.pushChar (buf, #" ");
                emitClause clause))
          soft
    in
      CharBuf.toString buf
    end
end
