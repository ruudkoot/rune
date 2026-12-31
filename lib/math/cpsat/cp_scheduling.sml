(* Explaining scheduling and 2D orthogonal packing propagators for `lib/math/cpsat`:
   - `NoOverlap` (1D disjunctive): Vilim Theta-Lambda Tree O(n log n) Overload
     Check (mandatory & optional intervals), Detectable Precedences (forward &
     backward), Not-First / Not-Last, Edge-Finding (forward & backward), plus
     exact zero-duration interval semantics matching cp_model.proto.
   - `Cumulative`: compulsory-part Time-Tabling sweep-line profile with
     pointwise explanations, optional interval filtering, capacity & demand
     tightening, Timetable Edge-Finding, and left/right-shift Energetic Reasoning.
   - `NoOverlap2D` (`diffn`): mandatory-overlap pair disjunctive propagation
     (with exact zero-size point/line-box semantics), try-edge Y/X-slice 1D
     disjunctive projection, and 2D orthogonal energetic checks.
   - `Reservoir`: exact min/max cumulative level envelopes across uncertain
     and optional event times, tightening event times and presence literals.

   Private module of `lib/math/cpsat` (not exported). *)
structure CpScheduling =
struct
  structure G = CpGlobals

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1

  type bound_cond = G.bound_cond
  type prop_ctx = G.prop_ctx

  type compiled_interval = {
    ivEnf : int list,
    start : int,
    size : int,
    endV : int
  }

  type compiled_box = {
    xEnf : int list,
    sx : int,
    sizeX : int,
    ex : int,
    yEnf : int list,
    sy : int,
    sizeY : int,
    ey : int
  }

  type compiled_cumul_task = {
    ivEnf : int list,
    start : int,
    size : int,
    endV : int,
    demand : int
  }

  fun ceilDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    IntInf.~ (IntInf.div (IntInf.~ a, b))

  fun optMax (NONE, b) = b
    | optMax (a, NONE) = a
    | optMax (SOME a, SOME b) = SOME (IntInf.max (a, b))

  fun optAdd (NONE, _) = NONE
    | optAdd (SOME a, b) = SOME (IntInf.+ (a, b))

  fun optGt (SOME a, b : IntInf.int) = IntInf.> (a, b)
    | optGt (NONE, _) = false

  fun optEq (NONE, NONE) = true
    | optEq (SOME a, SOME b) = a = b
    | optEq _ = false

  (* ---- Vilim Theta-Lambda Tree (Exact IntInf, O(log n) Updates & Explanation Extraction) ---- *)

  type theta_tree = {
    sz : int,
    n : int,
    est : IntInf.int vector,
    dur : IntInf.int vector,
    inTheta : bool array,
    inLambda : bool array,
    sumP : IntInf.int array,
    ect : IntInf.int option array,
    sumPBar : IntInf.int array,
    ectBar : IntInf.int option array
  }

  fun nextPow2 (n : int) : int =
    let fun go p = if p >= n then p else go (p * 2)
    in go (Int.max (1, 1)) end

  fun makeThetaTree (est : IntInf.int vector, dur : IntInf.int vector) : theta_tree =
    let
      val n = Vector.length est
      val sz = nextPow2 (Int.max (1, n))
      val total = 2 * sz
    in
      {sz = sz,
       n = n,
       est = est,
       dur = dur,
       inTheta = Array.array (n, false),
       inLambda = Array.array (n, false),
       sumP = Array.array (total, zero),
       ect = Array.array (total, NONE),
       sumPBar = Array.array (total, zero),
       ectBar = Array.array (total, NONE)}
    end

  fun pullUp (tr : theta_tree, startNode : int) : unit =
    let
      val sumP = #sumP tr
      val ect = #ect tr
      val sumPBar = #sumPBar tr
      val ectBar = #ectBar tr
      fun loop i =
        if i < 1 then ()
        else
          let
            val l = 2 * i
            val r = l + 1
            val spL = Array.sub (sumP, l)
            val spR = Array.sub (sumP, r)
            val eL = Array.sub (ect, l)
            val eR = Array.sub (ect, r)
            val spbL = Array.sub (sumPBar, l)
            val spbR = Array.sub (sumPBar, r)
            val ebL = Array.sub (ectBar, l)
            val ebR = Array.sub (ectBar, r)
          in
            Array.update (sumP, i, IntInf.+ (spL, spR));
            Array.update (ect, i, optMax (eR, optAdd (eL, spR)));
            Array.update (sumPBar, i, IntInf.max (IntInf.+ (spbL, spR), IntInf.+ (spL, spbR)));
            Array.update (ectBar, i,
              optMax (ebR, optMax (optAdd (ebL, spR), optAdd (eL, spbR))));
            loop (i div 2)
          end
    in
      loop (startNode div 2)
    end

  fun setLeafEmpty (tr : theta_tree, pos : int) : unit =
    let val i = #sz tr + pos
    in
      Array.update (#inTheta tr, pos, false);
      Array.update (#inLambda tr, pos, false);
      Array.update (#sumP tr, i, zero);
      Array.update (#ect tr, i, NONE);
      Array.update (#sumPBar tr, i, zero);
      Array.update (#ectBar tr, i, NONE);
      pullUp (tr, i)
    end

  fun setLeafTheta (tr : theta_tree, pos : int) : unit =
    let
      val i = #sz tr + pos
      val p = Vector.sub (#dur tr, pos)
      val e = SOME (IntInf.+ (Vector.sub (#est tr, pos), p))
    in
      Array.update (#inTheta tr, pos, true);
      Array.update (#inLambda tr, pos, false);
      Array.update (#sumP tr, i, p);
      Array.update (#ect tr, i, e);
      Array.update (#sumPBar tr, i, p);
      Array.update (#ectBar tr, i, e);
      pullUp (tr, i)
    end

  fun setLeafLambda (tr : theta_tree, pos : int) : unit =
    let
      val i = #sz tr + pos
      val p = Vector.sub (#dur tr, pos)
      val e = SOME (IntInf.+ (Vector.sub (#est tr, pos), p))
    in
      Array.update (#inTheta tr, pos, false);
      Array.update (#inLambda tr, pos, true);
      Array.update (#sumP tr, i, zero);
      Array.update (#ect tr, i, NONE);
      Array.update (#sumPBar tr, i, p);
      Array.update (#ectBar tr, i, e);
      pullUp (tr, i)
    end

  fun treeEct (tr : theta_tree) : IntInf.int option = Array.sub (#ect tr, 1)
  fun treeEctBar (tr : theta_tree) : IntInf.int option = Array.sub (#ectBar tr, 1)

  (* Walk down node `node` to find the leftmost Theta leaf achieving `ect[node]`. *)
  fun findCritThetaStart (tr : theta_tree, node : int) : int =
    let
      val sz = #sz tr
      val ect = #ect tr
      fun go i =
        if i >= sz then i - sz
        else
          let
            val l = 2 * i
            val r = l + 1
          in
            if optEq (Array.sub (ect, r), Array.sub (ect, i)) then go r
            else go l
          end
    in go node end

  (* Walk down node `node` where `sumPBar[node] > sumP[node]` to find the responsible Lambda leaf. *)
  fun findGraySumP (tr : theta_tree, node : int) : int =
    let
      val sz = #sz tr
      val sumP = #sumP tr
      val sumPBar = #sumPBar tr
      fun go i =
        if i >= sz then i - sz
        else
          let
            val l = 2 * i
            val r = l + 1
            val target = Array.sub (sumPBar, i)
          in
            if IntInf.+ (Array.sub (sumPBar, l), Array.sub (sumP, r)) = target
               andalso IntInf.> (Array.sub (sumPBar, l), Array.sub (sumP, l)) then
              go l
            else go r
          end
    in go node end

  (* Return (grayPos, critStartPos) achieving `ectBar[1]` when `ectBar[1] > ect[1]`. *)
  fun findGrayAndStart (tr : theta_tree) : int * int =
    let
      val sz = #sz tr
      val sumP = #sumP tr
      val ect = #ect tr
      val sumPBar = #sumPBar tr
      val ectBar = #ectBar tr
      fun go i =
        if i >= sz then (i - sz, i - sz)
        else
          let
            val l = 2 * i
            val r = l + 1
            val target = Array.sub (ectBar, i)
          in
            if optEq (Array.sub (ectBar, r), target) then go r
            else if optEq (optAdd (Array.sub (ectBar, l), Array.sub (sumP, r)), target) then go l
            else
              (* Case 3: ect[l] + sumPBar[r] = target -> start in l, gray in r! *)
              (findGraySumP (tr, r), findCritThetaStart (tr, l))
          end
    in go 1 end

  (* Collect all positions >= startPos currently in Theta. *)
  fun collectThetaFrom (tr : theta_tree, startPos : int) : int list =
    let
      val n = #n tr
      val inT = #inTheta tr
      fun go (p, acc) =
        if p >= n then List.rev acc
        else if Array.sub (inT, p) then go (p + 1, p :: acc)
        else go (p + 1, acc)
    in go (startPos, []) end

  (* ---- 1. NoOverlap (1D Disjunctive) Propagator ---- *)

  (* View of a task in either forward or time-reversed coordinates. *)
  type disj_task = {
    origIdx : int,
    ivEnfF : int list,
    optLit : int option, (* SOME uLit if optional with single undecided presence lit *)
    startVar : int,
    sizeVar : int,
    endVar : int,
    est : IntInf.int,
    lst : IntInf.int,
    ect : IntInf.int,
    lct : IntInf.int,
    dur : IntInf.int
  }

  fun propNoOverlap (ctx : prop_ctx, enfs : int list, ivs : compiled_interval vector)
      : int list option =
    let
      val k = Vector.length ivs

      fun extractTasks (enfF : int list) : disj_task list * disj_task list =
        let
          fun go (i, presAcc, optAcc) =
            if i >= k then (List.rev presAcc, List.rev optAcc)
            else
              let val iv = Vector.sub (ivs, i)
              in
                case #checkEnfs ctx (#ivEnf iv) of
                  G.EnfActive ivF =>
                    let
                      val s = #start iv val sz = #size iv val e = #endV iv
                      val est = #getLb ctx s
                      val lst = #getUb ctx s
                      val ect = #getLb ctx e
                      val lct = #getUb ctx e
                      val dur = IntInf.max (zero, #getLb ctx sz)
                      val tk : disj_task = {
                        origIdx = i, ivEnfF = ivF, optLit = NONE,
                        startVar = s, sizeVar = sz, endVar = e,
                        est = est, lst = lst, ect = ect, lct = lct, dur = dur
                      }
                    in go (i + 1, tk :: presAcc, optAcc) end
                | G.EnfUnit (uLit, ivF) =>
                    let
                      val s = #start iv val sz = #size iv val e = #endV iv
                      val est = #getLb ctx s
                      val lst = #getUb ctx s
                      val ect = #getLb ctx e
                      val lct = #getUb ctx e
                      val dur = IntInf.max (zero, #getLb ctx sz)
                      val tk : disj_task = {
                        origIdx = i, ivEnfF = ivF, optLit = SOME uLit,
                        startVar = s, sizeVar = sz, endVar = e,
                        est = est, lst = lst, ect = ect, lct = lct, dur = dur
                      }
                    in go (i + 1, presAcc, tk :: optAcc) end
                | _ => go (i + 1, presAcc, optAcc)
              end
        in go (0, [], []) end

      (* Pairwise propagation handling zero-duration tasks, optional intervals, and exact conflicts. *)
      fun pairwisePass (enfF : int list, uEnfOpt : int option,
                        pres : disj_task vector, opts : disj_task vector) : int list option =
        let
          val np = Vector.length pres
          val no = Vector.length opts

          (* Check present vs present (always run for zero-duration tasks, and full pairwise for small np) *)
          fun checkPair (a : disj_task, b : disj_task) : int list option =
            let
              val aBeforeB = IntInf.<= (#ect a, #lst b)
              val bBeforeA = IntInf.<= (#ect b, #lst a)
              val allE = enfF @ #ivEnfF a @ #ivEnfF b
            in
              if not aBeforeB andalso not bBeforeA then
                let
                  val bcs = [(#endVar a, true, #ect a), (#startVar b, false, #lst b),
                             (#endVar b, true, #ect b), (#startVar a, false, #lst a)]
                in
                  case uEnfOpt of
                    SOME uEnf => #enqueueFalseLit ctx (uEnf, allE, bcs)
                  | NONE => SOME (#conflictBounds ctx (allE, bcs))
                end
              else if isSome uEnfOpt then NONE
              else if not aBeforeB then
                (* b must precede a: end_b <= start_a *)
                let
                  val bcs1 = [(#endVar a, true, #ect a), (#startVar b, false, #lst b), (#endVar b, true, #ect b)]
                  val bcs2 = [(#endVar a, true, #ect a), (#startVar b, false, #lst b), (#startVar a, false, #lst a)]
                in
                  case #tightenLb ctx (#startVar a, #ect b, allE, bcs1) of
                    SOME cf => SOME cf
                  | NONE => #tightenUb ctx (#endVar b, #lst a, allE, bcs2)
                end
              else if not bBeforeA then
                (* a must precede b: end_a <= start_b *)
                let
                  val bcs1 = [(#endVar b, true, #ect b), (#startVar a, false, #lst a), (#endVar a, true, #ect a)]
                  val bcs2 = [(#endVar b, true, #ect b), (#startVar a, false, #lst a), (#startVar b, false, #lst b)]
                in
                  case #tightenLb ctx (#startVar b, #ect a, allE, bcs1) of
                    SOME cf => SOME cf
                  | NONE => #tightenUb ctx (#endVar a, #lst b, allE, bcs2)
                end
              else NONE
            end

          fun loopPres i =
            if i >= np then NONE
            else
              let
                val a = Vector.sub (pres, i)
                val fullRow = np <= 32 orelse #dur a = zero
                fun inner j =
                  if j >= np then loopPres (i + 1)
                  else
                    let val b = Vector.sub (pres, j)
                    in
                      if fullRow orelse #dur b = zero then
                        case checkPair (a, b) of
                          SOME cf => SOME cf
                        | NONE => inner (j + 1)
                      else inner (j + 1)
                    end
              in inner (i + 1) end

          (* Check optional vs present: falsify optional presence if forced to overlap any present task *)
          fun loopOpts i =
            if isSome uEnfOpt orelse i >= no then NONE
            else
              let
                val optT = Vector.sub (opts, i)
                val uLit = valOf (#optLit optT)
                fun scanP j =
                  if j >= np then loopOpts (i + 1)
                  else
                    let
                      val a = Vector.sub (pres, j)
                    in
                      if IntInf.> (#ect a, #lst optT) andalso IntInf.> (#ect optT, #lst a) then
                        let
                          val allE = enfF @ #ivEnfF a @ #ivEnfF optT
                          val bcs = [(#endVar a, true, #ect a), (#startVar optT, false, #lst optT),
                                     (#endVar optT, true, #ect optT), (#startVar a, false, #lst a)]
                        in
                          case #enqueueFalseLit ctx (uLit, allE, bcs) of
                            SOME cf => SOME cf
                          | NONE => loopOpts (i + 1)
                        end
                      else scanP (j + 1)
                    end
              in scanP 0 end
        in
          case loopPres 0 of
            SOME cf => SOME cf
          | NONE => loopOpts 0
        end

      (* Directional Theta-Lambda propagation:
         When `revDir = false`: forward (tightens `startVar` lower bounds).
         When `revDir = true`: time-reversed (tightens `endVar` upper bounds). *)
      fun directionalThetaPass (enfF : int list,
                                uEnfOpt : int option,
                                presRaw : disj_task list,
                                optsRaw : disj_task list,
                                revDir : bool) : int list option =
        let
          fun mapTask (tk : disj_task) : disj_task =
            if not revDir then tk
            else
              {origIdx = #origIdx tk,
               ivEnfF = #ivEnfF tk,
               optLit = #optLit tk,
               startVar = #startVar tk,
               sizeVar = #sizeVar tk,
               endVar = #endVar tk,
               est = IntInf.~ (#lct tk),
               lst = IntInf.~ (#ect tk),
               ect = IntInf.~ (#lst tk),
               lct = IntInf.~ (#est tk),
               dur = #dur tk}

          fun condStartGe (tk : disj_task, v : IntInf.int) : bound_cond =
            if not revDir then (#startVar tk, true, v) else (#endVar tk, false, IntInf.~ v)

          fun condStartLe (tk : disj_task, v : IntInf.int) : bound_cond =
            if not revDir then (#startVar tk, false, v) else (#endVar tk, true, IntInf.~ v)

          fun condEndGe (tk : disj_task, v : IntInf.int) : bound_cond =
            if not revDir then (#endVar tk, true, v) else (#startVar tk, false, IntInf.~ v)

          fun condEndLe (tk : disj_task, v : IntInf.int) : bound_cond =
            if not revDir then (#endVar tk, false, v) else (#startVar tk, true, IntInf.~ v)

          fun pushEst (tk : disj_task, newEst : IntInf.int, fLits : int list, bcs : bound_cond list)
              : int list option =
            if IntInf.<= (newEst, #est tk) then NONE
            else if not revDir then #tightenLb ctx (#startVar tk, newEst, fLits, bcs)
            else #tightenUb ctx (#endVar tk, IntInf.~ newEst, fLits, bcs)

          (* Only positive-duration tasks enter the Theta-Tree; zero-duration tasks handled in pairwisePass *)
          val presPos = List.filter (fn tk => IntInf.> (#dur tk, zero)) (List.map mapTask presRaw)
          val optsPos = List.filter (fn tk => IntInf.> (#dur tk, zero)) (List.map mapTask optsRaw)
          val np = List.length presPos
        in
          if np < 2 then NONE
          else
            let
              (* Combine present + optional tasks sorted by est ascending for Overload Check *)
              val allTasks =
                Vector.fromList
                  (ListSort.sort (fn (a, b) => IntInf.compare (#est a, #est b)) (presPos @ optsPos))
              val nAll = Vector.length allTasks
              val trAll =
                makeThetaTree (Vector.map #est allTasks, Vector.map #dur allTasks)

              (* ---- A. Overload Check (Mandatory & Optional) ---- *)
              fun overloadCheck () : int list option =
                let
                  val byLct =
                    ListSort.sort (fn (i, j) =>
                      IntInf.compare (#lct (Vector.sub (allTasks, i)), #lct (Vector.sub (allTasks, j))))
                      (List.tabulate (nAll, fn i => i))

                  fun processLct [] = NONE
                    | processLct (idx :: rest) =
                        let
                          val tk = Vector.sub (allTasks, idx)
                          val curL = #lct tk
                          val () =
                            case #optLit tk of
                              NONE => setLeafTheta (trAll, idx)
                            | SOME _ => if isSome uEnfOpt then () else setLeafLambda (trAll, idx)
                        in
                          if optGt (treeEct trAll, curL) then
                            let
                              val startPos = findCritThetaStart (trAll, 1)
                              val critEst = #est (Vector.sub (allTasks, startPos))
                              val critList = collectThetaFrom (trAll, startPos)
                              val (allE, bcs) =
                                List.foldl (fn (p, (ef, bc)) =>
                                  let val t = Vector.sub (allTasks, p)
                                  in
                                    (#ivEnfF t @ ef,
                                     condStartGe (t, critEst) :: condEndLe (t, curL)
                                     :: (#sizeVar t, true, #dur t) :: bc)
                                  end) (enfF, []) critList
                            in
                              case uEnfOpt of
                                SOME uEnf => #enqueueFalseLit ctx (uEnf, allE, bcs)
                              | NONE => SOME (#conflictBounds ctx (allE, bcs))
                            end
                          else if isSome uEnfOpt then processLct rest
                          else
                            let
                              fun pruneOpts () =
                                if not (optGt (treeEctBar trAll, curL)) then NONE
                                else
                                  let
                                    val (gPos, sPos) = findGrayAndStart trAll
                                    val gTk = Vector.sub (allTasks, gPos)
                                    val critEst = #est (Vector.sub (allTasks, sPos))
                                    val critList = collectThetaFrom (trAll, sPos)
                                    val (allE, bcs) =
                                      List.foldl (fn (p, (ef, bc)) =>
                                        let val t = Vector.sub (allTasks, p)
                                        in
                                          (#ivEnfF t @ ef,
                                           condStartGe (t, critEst) :: condEndLe (t, curL)
                                           :: (#sizeVar t, true, #dur t) :: bc)
                                        end)
                                        (#ivEnfF gTk @ enfF,
                                         [condStartGe (gTk, critEst), condEndLe (gTk, curL),
                                          (#sizeVar gTk, true, #dur gTk)])
                                        critList
                                    val () = setLeafEmpty (trAll, gPos)
                                  in
                                    case #optLit gTk of
                                      SOME uLit =>
                                        (case #enqueueFalseLit ctx (uLit, allE, bcs) of
                                           SOME cf => SOME cf
                                         | NONE => pruneOpts ())
                                    | NONE => pruneOpts ()
                                  end
                            in
                              case pruneOpts () of
                                SOME cf => SOME cf
                              | NONE => processLct rest
                            end
                        end
                in
                  processLct byLct
                end

              (* Present-only Theta-Lambda tree sorted by est ascending *)
              val presVec =
                Vector.fromList (ListSort.sort (fn (a, b) => IntInf.compare (#est a, #est b)) presPos)

              (* ---- B. Detectable Precedences (O(n log n)) ---- *)
              (* Task j is detectably before task i (j << i) iff i cannot precede j,
                 i.e., lst_j < ect_i (and j <> i). Sweep i in ascending ect order,
                 inserting all j with lst_j < ect_i into Theta. *)
              fun detectablePrecedences () : int list option =
                let
                  val tr = makeThetaTree (Vector.map #est presVec, Vector.map #dur presVec)
                  val byEctAsc =
                    ListSort.sort (fn (i, j) =>
                      IntInf.compare (#ect (Vector.sub (presVec, i)), #ect (Vector.sub (presVec, j))))
                      (List.tabulate (np, fn i => i))
                  val byLstAsc =
                    Vector.fromList
                      (ListSort.sort (fn (i, j) =>
                        IntInf.compare (#lst (Vector.sub (presVec, i)), #lst (Vector.sub (presVec, j))))
                        (List.tabulate (np, fn i => i)))
                  val lstPtr = ref 0

                  fun sweep [] = NONE
                    | sweep (i :: rest) =
                        let
                          val ti = Vector.sub (presVec, i)
                          val ectI = #ect ti
                          (* Insert all tasks j with lst_j < ect_i (so j << i when j <> i) *)
                          fun ins () =
                            if !lstPtr >= np then ()
                            else
                              let val j = Vector.sub (byLstAsc, !lstPtr)
                              in
                                if IntInf.< (#lst (Vector.sub (presVec, j)), ectI) then
                                  (setLeafTheta (tr, j); lstPtr := !lstPtr + 1; ins ())
                                else ()
                              end
                          val () = ins ()
                          val wasIn = Array.sub (#inTheta tr, i)
                          val () = if wasIn then setLeafEmpty (tr, i) else ()
                          val res =
                            case treeEct tr of
                              NONE => NONE
                            | SOME newEst =>
                                if IntInf.<= (newEst, #est ti) then NONE
                                else
                                  let
                                    val sPos = findCritThetaStart (tr, 1)
                                    val critEst = #est (Vector.sub (presVec, sPos))
                                    val critList = collectThetaFrom (tr, sPos)
                                    val maxLstNeed = IntInf.- (ectI, one)
                                    val (allE, bcs) =
                                      List.foldl (fn (p, (ef, bc)) =>
                                        let val t = Vector.sub (presVec, p)
                                        in
                                          (#ivEnfF t @ ef,
                                           condStartGe (t, critEst) :: (#sizeVar t, true, #dur t)
                                           :: condStartLe (t, maxLstNeed) :: bc)
                                        end)
                                        (#ivEnfF ti @ enfF, [condEndGe (ti, ectI)])
                                        critList
                                  in
                                    pushEst (ti, newEst, allE, bcs)
                                  end
                          val () = if wasIn then setLeafTheta (tr, i) else ()
                        in
                          case res of
                            SOME cf => SOME cf
                          | NONE => sweep rest
                        end
                in
                  sweep byEctAsc
                end

              (* ---- C. Not-First (and Not-Last via time-reversal) ---- *)
              fun notFirstPass () : int list option =
                let
                  (* Sort present tasks by ect ascending and by lct ascending *)
                  val byEct =
                    Vector.fromList
                      (ListSort.sort (fn (a, b) => IntInf.compare (#ect a, #ect b)) presPos)
                  val byLct =
                    ListSort.sort (fn (i, j) =>
                      IntInf.compare (#lct (Vector.sub (byEct, i)), #lct (Vector.sub (byEct, j))))
                      (List.tabulate (np, fn i => i))
                  val active = Array.array (np, false)

                  fun sweepLct [] = NONE
                    | sweepLct (idx :: rest) =
                        let
                          val curL = #lct (Vector.sub (byEct, idx))
                          val () = Array.update (active, idx, true)
                          (* Only run at end of equal-lct block *)
                          val sameNext =
                            case rest of
                              nxt :: _ => #lct (Vector.sub (byEct, nxt)) = curL
                            | [] => false
                        in
                          if sameNext then sweepLct rest
                          else
                            (* For each task i with ect_i <= curL (wait: any task i whose est_i < max ect in active!),
                               scan suffix sums of active tasks j <> i from largest ect_j down to smallest *)
                            let
                              fun checkTask i =
                                if i >= np then NONE
                                else
                                  let
                                    val ti = Vector.sub (byEct, i)
                                    val ectI = #ect ti
                                    val estI = #est ti
                                    (* Scan active tasks j <> i in descending ect order *)
                                    fun scanSuffix (j, sumP, omega) =
                                      if j < 0 then NONE
                                      else if j = i orelse not (Array.sub (active, j)) then
                                        scanSuffix (j - 1, sumP, omega)
                                      else
                                        let
                                          val tj = Vector.sub (byEct, j)
                                          val ectJ = #ect tj
                                        in
                                          if IntInf.<= (ectJ, estI) then NONE
                                          else
                                            let
                                              val sumP' = IntInf.+ (sumP, #dur tj)
                                              val omega' = tj :: omega
                                            in
                                              if IntInf.> (IntInf.+ (ectI, sumP'), curL) then
                                                (* Not-First fires: start_i >= ectJ! *)
                                                let
                                                  val needEctI = IntInf.+ (IntInf.- (curL, sumP'), one)
                                                  val (allE, bcs) =
                                                    List.foldl (fn (t, (ef, bc)) =>
                                                      (#ivEnfF t @ ef,
                                                       condEndLe (t, curL) :: condEndGe (t, ectJ)
                                                       :: (#sizeVar t, true, #dur t) :: bc))
                                                      (#ivEnfF ti @ enfF, [condEndGe (ti, needEctI)])
                                                      omega'
                                                in
                                                  pushEst (ti, ectJ, allE, bcs)
                                                end
                                              else scanSuffix (j - 1, sumP', omega')
                                            end
                                        end
                                  in
                                    case scanSuffix (np - 1, zero, []) of
                                      SOME cf => SOME cf
                                    | NONE => checkTask (i + 1)
                                  end
                            in
                              if np > 64 then NONE
                              else
                                case checkTask 0 of
                                  SOME cf => SOME cf
                                | NONE => sweepLct rest
                            end
                        end
                in
                  sweepLct byLct
                end

              (* ---- D. Vilim Edge-Finding (O(n log n) via Theta-Lambda Tree) ---- *)
              fun edgeFinding () : int list option =
                let
                  val tr = makeThetaTree (Vector.map #est presVec, Vector.map #dur presVec)
                  val () =
                    let fun fill i = if i >= np then () else (setLeafTheta (tr, i); fill (i + 1))
                    in fill 0 end
                  val byLctDesc =
                    ListSort.sort (fn (i, j) =>
                      IntInf.compare (#lct (Vector.sub (presVec, j)), #lct (Vector.sub (presVec, i))))
                      (List.tabulate (np, fn i => i))

                  fun sweep [] = NONE
                    | sweep (j :: rest) =
                        let
                          val tj = Vector.sub (presVec, j)
                          val curL = #lct tj
                        in
                          (* Move j from Theta to Lambda *)
                          setLeafLambda (tr, j);
                          case rest of
                            [] => NONE
                          | nxt :: _ =>
                              let val nextL = #lct (Vector.sub (presVec, nxt))
                              in
                                if nextL = curL then sweep rest
                                else if optGt (treeEct tr, nextL) then
                                  (* Overload already caught earlier, safe fallback *)
                                  let
                                    val sPos = findCritThetaStart (tr, 1)
                                    val critEst = #est (Vector.sub (presVec, sPos))
                                    val critList = collectThetaFrom (tr, sPos)
                                    val (allE, bcs) =
                                      List.foldl (fn (p, (ef, bc)) =>
                                        let val t = Vector.sub (presVec, p)
                                        in
                                          (#ivEnfF t @ ef,
                                           condStartGe (t, critEst) :: condEndLe (t, nextL)
                                           :: (#sizeVar t, true, #dur t) :: bc)
                                        end) (enfF, []) critList
                                  in SOME (#conflictBounds ctx (allE, bcs)) end
                                else
                                  let
                                    fun popGrays () =
                                      if not (optGt (treeEctBar tr, nextL)) then NONE
                                      else
                                        let
                                          val (gPos, sPosEf) = findGrayAndStart tr
                                          val gTk = Vector.sub (presVec, gPos)
                                          val () = setLeafEmpty (tr, gPos)
                                        in
                                          case treeEct tr of
                                            NONE => popGrays ()
                                          | SOME newEst =>
                                              if IntInf.<= (newEst, #est gTk) then popGrays ()
                                              else
                                                let
                                                  val sPosLb = findCritThetaStart (tr, 1)
                                                  val critEstEf = #est (Vector.sub (presVec, sPosEf))
                                                  val critEstLb = #est (Vector.sub (presVec, sPosLb))
                                                  val minStart = Int.min (sPosEf, sPosLb)
                                                  val critUnion = collectThetaFrom (tr, minStart)
                                                  val (allE, bcs) =
                                                    List.foldl (fn (p, (ef, bc)) =>
                                                      let
                                                        val t = Vector.sub (presVec, p)
                                                        val bc0 = condEndLe (t, nextL) :: (#sizeVar t, true, #dur t) :: bc
                                                        val bc1 =
                                                          if p >= sPosEf andalso p >= sPosLb then
                                                            condStartGe (t, IntInf.max (critEstEf, critEstLb)) :: bc0
                                                          else if p >= sPosEf then
                                                            condStartGe (t, critEstEf) :: bc0
                                                          else
                                                            condStartGe (t, critEstLb) :: bc0
                                                      in (#ivEnfF t @ ef, bc1) end)
                                                      (#ivEnfF gTk @ enfF,
                                                       [condStartGe (gTk, critEstEf),
                                                        (#sizeVar gTk, true, #dur gTk)])
                                                      critUnion
                                                in
                                                  case pushEst (gTk, newEst, allE, bcs) of
                                                    SOME cf => SOME cf
                                                  | NONE => popGrays ()
                                                end
                                        end
                                  in
                                    case popGrays () of
                                      SOME cf => SOME cf
                                    | NONE => sweep rest
                                  end
                              end
                        end
                in
                  sweep byLctDesc
                end
            in
              case overloadCheck () of
                SOME cf => SOME cf
              | NONE =>
                  if isSome uEnfOpt then NONE
                  else
                    (case detectablePrecedences () of
                       SOME cf => SOME cf
                     | NONE =>
                         (case notFirstPass () of
                            SOME cf => SOME cf
                          | NONE => edgeFinding ()))
            end
        end
    in
      if k <= 1 then NONE
      else
        case #checkEnfs ctx enfs of
          G.EnfInactive => NONE
        | G.EnfOpen => NONE
        | G.EnfUnit (uEnf, enfF) =>
            let
              val (presL, optsL) = extractTasks enfF
              val presV = Vector.fromList presL
              val optsV = Vector.fromList optsL
            in
              case pairwisePass (enfF, SOME uEnf, presV, optsV) of
                SOME cf => SOME cf
              | NONE => directionalThetaPass (enfF, SOME uEnf, presL, optsL, false)
            end
        | G.EnfActive enfF =>
            let
              val (presL, optsL) = extractTasks enfF
              val presV = Vector.fromList presL
              val optsV = Vector.fromList optsL
            in
              case pairwisePass (enfF, NONE, presV, optsV) of
                SOME cf => SOME cf
              | NONE =>
                  (case directionalThetaPass (enfF, NONE, presL, optsL, false) of
                     SOME cf => SOME cf
                   | NONE =>
                       (* Re-read updated bounds for symmetric backward pass *)
                       let val (presL2, optsL2) = extractTasks enfF
                       in directionalThetaPass (enfF, NONE, presL2, optsL2, true) end)
            end
    end

  (* ---- 2. Cumulative Propagator (Time-Tabling, Timetable Edge-Finding, Energetic Reasoning) ---- *)

  type cum_task_view = {
    idx : int,
    ivEnfF : int list,
    optLit : int option,
    startVar : int,
    sizeVar : int,
    endVar : int,
    demandVar : int,
    est : IntInf.int,
    lst : IntInf.int,
    ect : IntInf.int,
    lct : IntInf.int,
    pMin : IntInf.int,
    dMin : IntInf.int,
    dMax : IntInf.int
  }

  type profile_rect = {
    tStart : IntInf.int,
    tEnd : IntInf.int,
    load : IntInf.int,
    contribs : int list (* indices into presVec *)
  }

  fun propCumulative (ctx : prop_ctx,
                      enfs : int list,
                      cap : int,
                      tasks : compiled_cumul_task vector) : int list option =
    let
      val k = Vector.length tasks

      fun readTasks () : cum_task_view list * cum_task_view list =
        let
          fun go (i, presAcc, optAcc) =
            if i >= k then (List.rev presAcc, List.rev optAcc)
            else
              let val tk = Vector.sub (tasks, i)
              in
                case #checkEnfs ctx (#ivEnf tk) of
                  G.EnfActive ivF =>
                    let
                      val est = #getLb ctx (#start tk)
                      val lst = #getUb ctx (#start tk)
                      val ect = #getLb ctx (#endV tk)
                      val lct = #getUb ctx (#endV tk)
                      val pMin = IntInf.max (zero, #getLb ctx (#size tk))
                      val dMin = IntInf.max (zero, #getLb ctx (#demand tk))
                      val dMax = #getUb ctx (#demand tk)
                      val v : cum_task_view = {
                        idx = i, ivEnfF = ivF, optLit = NONE,
                        startVar = #start tk, sizeVar = #size tk,
                        endVar = #endV tk, demandVar = #demand tk,
                        est = est, lst = lst, ect = ect, lct = lct,
                        pMin = pMin, dMin = dMin, dMax = dMax
                      }
                    in go (i + 1, v :: presAcc, optAcc) end
                | G.EnfUnit (uLit, ivF) =>
                    let
                      val est = #getLb ctx (#start tk)
                      val lst = #getUb ctx (#start tk)
                      val ect = #getLb ctx (#endV tk)
                      val lct = #getUb ctx (#endV tk)
                      val pMin = IntInf.max (zero, #getLb ctx (#size tk))
                      val dMin = IntInf.max (zero, #getLb ctx (#demand tk))
                      val dMax = #getUb ctx (#demand tk)
                      val v : cum_task_view = {
                        idx = i, ivEnfF = ivF, optLit = SOME uLit,
                        startVar = #start tk, sizeVar = #size tk,
                        endVar = #endV tk, demandVar = #demand tk,
                        est = est, lst = lst, ect = ect, lct = lct,
                        pMin = pMin, dMin = dMin, dMax = dMax
                      }
                    in go (i + 1, presAcc, v :: optAcc) end
                | _ => go (i + 1, presAcc, optAcc)
              end
        in go (0, [], []) end

      (* Build compulsory-part sweep-line profile over present tasks *)
      fun buildProfile (pres : cum_task_view vector) : profile_rect vector =
        let
          val np = Vector.length pres
          fun collectEvs (i, acc) =
            if i >= np then acc
            else
              let val t = Vector.sub (pres, i)
              in
                if IntInf.< (#lst t, #ect t) andalso IntInf.> (#dMin t, zero) then
                  collectEvs (i + 1, (#lst t, true, i) :: (#ect t, false, i) :: acc)
                else collectEvs (i + 1, acc)
              end
          fun cmpEv ((t1, isStart1, _), (t2, isStart2, _)) =
            case IntInf.compare (t1, t2) of
              EQUAL =>
                if isStart1 = isStart2 then EQUAL
                else if not isStart1 then LESS (* end events before start events *)
                else GREATER
            | ord => ord
          val evs = ListSort.sort cmpEv (collectEvs (0, []))
          fun sweep ([], _, _, _, rectsRev) = Vector.fromList (List.rev rectsRev)
            | sweep (all as ((tCur, _, _) :: _), load, activeSet, lastTOpt, rectsRev) =
                let
                  val rectsRev' =
                    case lastTOpt of
                      SOME prevT =>
                        if IntInf.< (prevT, tCur) andalso IntInf.> (load, zero) then
                          {tStart = prevT, tEnd = tCur, load = load,
                           contribs = IntSet.toList activeSet} :: rectsRev
                        else rectsRev
                    | NONE => rectsRev
                  fun consume ([], lAcc, sAcc) = ([], lAcc, sAcc)
                    | consume (evsLeft as ((t, isStart, idx) :: rs), lAcc, sAcc) =
                        if t <> tCur then (evsLeft, lAcc, sAcc)
                        else
                          let val d = #dMin (Vector.sub (pres, idx))
                          in
                            if isStart then
                              consume (rs, IntInf.+ (lAcc, d), IntSet.add (sAcc, idx))
                            else
                              consume (rs, IntInf.- (lAcc, d), IntSet.remove (sAcc, idx))
                          end
                  val (rem, load', activeSet') = consume (all, load, activeSet)
                in
                  sweep (rem, load', activeSet', SOME tCur, rectsRev')
                end
        in
          sweep (evs, zero, IntSet.empty, NONE, [])
        end

      (* Minimal subset of contribs whose demand exceeds `threshold`, returning their pointwise
         explanation at `t0` (or over `[tA, tB)` when `fullInterval = true`). *)
      fun explainContribs (pres : cum_task_view vector, contribs : int list, threshold : IntInf.int,
                           tA : IntInf.int, tB : IntInf.int, fullInterval : bool,
                           enfF : int list, initBcs : bound_cond list) : int list * bound_cond list =
        let
          val endNeed = if fullInterval then tB else IntInf.+ (tA, one)
          fun go ([], _, ef, bc) = (ef, bc)
            | go (cIdx :: cs, sumD, ef, bc) =
                if IntInf.> (sumD, threshold) then (ef, bc)
                else
                  let val t = Vector.sub (pres, cIdx)
                  in
                    go (cs, IntInf.+ (sumD, #dMin t),
                        #ivEnfF t @ ef,
                        (#startVar t, false, tA) :: (#endVar t, true, endNeed)
                        :: (#demandVar t, true, #dMin t) :: bc)
                  end
        in
          go (contribs, zero, enfF, initBcs)
        end

      fun runCumulative (enfF : int list, uEnfOpt : int option) : int list option =
        let
          val maxCap = #getUb ctx cap
          val minCap = #getLb ctx cap
        in
          if IntInf.< (maxCap, zero) then
            (case uEnfOpt of
               SOME uEnf => #enqueueFalseLit ctx (uEnf, enfF, [(cap, false, maxCap)])
             | NONE => SOME (#conflictBounds ctx (enfF, [(cap, false, maxCap)])))
          else
            let
              val rCap =
                if isSome uEnfOpt then NONE
                else #tightenLb ctx (cap, zero, enfF, [])
            in
              case rCap of
                SOME cf => SOME cf
              | NONE =>
                  let
                    val (presL, optsL) = readTasks ()
                    val pres = Vector.fromList presL
                    val opts = Vector.fromList optsL
                    val np = Vector.length pres
                    val no = Vector.length opts

                    (* Quick single-task demand > maxCap check *)
                    fun checkSingle i =
                      if i >= np then NONE
                      else
                        let val t = Vector.sub (pres, i)
                        in
                          if IntInf.> (#pMin t, zero) andalso IntInf.> (#dMin t, maxCap) then
                            let
                              val allE = #ivEnfF t @ enfF
                              val bcs = [(cap, false, maxCap), (#sizeVar t, true, one),
                                         (#demandVar t, true, IntInf.+ (maxCap, one))]
                            in
                              case uEnfOpt of
                                SOME uEnf => #enqueueFalseLit ctx (uEnf, allE, bcs)
                              | NONE => SOME (#conflictBounds ctx (allE, bcs))
                            end
                          else if not (isSome uEnfOpt) andalso IntInf.> (#pMin t, zero)
                                  andalso IntInf.> (#dMax t, maxCap) then
                            let
                              val allE = #ivEnfF t @ enfF
                              val bcs = [(cap, false, maxCap), (#sizeVar t, true, one)]
                            in
                              case #tightenUb ctx (#demandVar t, maxCap, allE, bcs) of
                                SOME cf => SOME cf
                              | NONE => checkSingle (i + 1)
                            end
                          else checkSingle (i + 1)
                        end

                    (* ---- Pass 1: Compulsory-Part Time-Tabling ---- *)
                    fun timeTablePass () : int list option =
                      let
                        val profile = buildProfile pres
                        val nRect = Vector.length profile

                        (* 1a: Check peak overload and tighten capacity lower bound *)
                        fun checkRects r =
                          if r >= nRect then NONE
                          else
                            let val rect = Vector.sub (profile, r)
                            in
                              if IntInf.> (#load rect, maxCap) then
                                let
                                  val (allE, bcs) =
                                    explainContribs (pres, #contribs rect, maxCap,
                                                     #tStart rect, #tEnd rect, false,
                                                     enfF, [(cap, false, maxCap)])
                                in
                                  case uEnfOpt of
                                    SOME uEnf => #enqueueFalseLit ctx (uEnf, allE, bcs)
                                  | NONE => SOME (#conflictBounds ctx (allE, bcs))
                                end
                              else if not (isSome uEnfOpt) andalso IntInf.> (#load rect, minCap) then
                                let
                                  val (allE, bcs) =
                                    explainContribs (pres, #contribs rect, IntInf.- (#load rect, one),
                                                     #tStart rect, #tEnd rect, false, enfF, [])
                                in
                                  case #tightenLb ctx (cap, #load rect, allE, bcs) of
                                    SOME cf => SOME cf
                                  | NONE => checkRects (r + 1)
                                end
                              else checkRects (r + 1)
                            end

                        (* 1b: Push present tasks around overloaded profile rectangles *)
                        fun pushPresent i =
                          if i >= np then NONE
                          else
                            let
                              val t = Vector.sub (pres, i)
                              val pMin = #pMin t
                              val dMin = #dMin t
                            in
                              if pMin = zero orelse dMin = zero then pushPresent (i + 1)
                              else
                                let
                                  fun scanR r =
                                    if r >= nRect then pushPresent (i + 1)
                                    else
                                      let val rect = Vector.sub (profile, r)
                                      in
                                        if List.exists (fn c => c = i) (#contribs rect) then
                                          (* Task i is in contribs: tighten demand upper bound *)
                                          let
                                            val otherLoad = IntInf.- (#load rect, dMin)
                                            val availForI = IntInf.- (maxCap, otherLoad)
                                          in
                                            if IntInf.< (availForI, #dMax t) then
                                              let
                                                val others = List.filter (fn c => c <> i) (#contribs rect)
                                                val (allE, bcs) =
                                                  explainContribs (pres, others, IntInf.- (otherLoad, one),
                                                                   #tStart rect, #tEnd rect, false,
                                                                   #ivEnfF t @ enfF,
                                                                   [(cap, false, maxCap),
                                                                    (#startVar t, false, #tStart rect),
                                                                    (#endVar t, true, IntInf.+ (#tStart rect, one))])
                                              in
                                                case #tightenUb ctx (#demandVar t, availForI, allE, bcs) of
                                                  SOME cf => SOME cf
                                                | NONE => scanR (r + 1)
                                              end
                                            else scanR (r + 1)
                                          end
                                        else if IntInf.> (IntInf.+ (#load rect, dMin), maxCap) then
                                          let
                                            val tS = #tStart rect
                                            val tE = #tEnd rect
                                            val estNow = #getLb ctx (#startVar t)
                                            val lctNow = #getUb ctx (#endVar t)
                                            val thresh = IntInf.- (maxCap, dMin)
                                            (* Push est right if task would overlap [tS, tE) *)
                                            val r1 =
                                              if IntInf.< (estNow, tE)
                                                 andalso IntInf.> (IntInf.+ (estNow, pMin), tS) then
                                                let
                                                  val needEst = IntInf.+ (IntInf.- (tS, pMin), one)
                                                  val (allE, bcs) =
                                                    explainContribs (pres, #contribs rect, thresh,
                                                                     tS, tE, true,
                                                                     #ivEnfF t @ enfF,
                                                                     [(cap, false, maxCap),
                                                                      (#startVar t, true, needEst),
                                                                      (#sizeVar t, true, pMin),
                                                                      (#demandVar t, true, dMin)])
                                                in #tightenLb ctx (#startVar t, tE, allE, bcs) end
                                              else NONE
                                          in
                                            case r1 of
                                              SOME cf => SOME cf
                                            | NONE =>
                                                let
                                                  (* Push lct left if task would overlap [tS, tE) *)
                                                  val r2 =
                                                    if IntInf.> (lctNow, tS)
                                                       andalso IntInf.< (IntInf.- (lctNow, pMin), tE) then
                                                      let
                                                        val needLct = IntInf.- (IntInf.+ (tE, pMin), one)
                                                        val (allE, bcs) =
                                                          explainContribs (pres, #contribs rect, thresh,
                                                                           tS, tE, true,
                                                                           #ivEnfF t @ enfF,
                                                                           [(cap, false, maxCap),
                                                                            (#endVar t, false, needLct),
                                                                            (#sizeVar t, true, pMin),
                                                                            (#demandVar t, true, dMin)])
                                                      in #tightenUb ctx (#endVar t, tS, allE, bcs) end
                                                    else NONE
                                                in
                                                  case r2 of
                                                    SOME cf => SOME cf
                                                  | NONE => scanR (r + 1)
                                                end
                                          end
                                        else scanR (r + 1)
                                      end
                                in scanR 0 end
                            end

                        (* 1c: Filter optional tasks whose compulsory part or demand conflicts with profile *)
                        fun filterOptionals i =
                          if i >= no then NONE
                          else
                            let
                              val t = Vector.sub (opts, i)
                              val uLit = valOf (#optLit t)
                              val pMin = #pMin t
                              val dMin = #dMin t
                            in
                              if pMin = zero orelse dMin = zero then filterOptionals (i + 1)
                              else if IntInf.> (dMin, maxCap) then
                                let
                                  val allE = #ivEnfF t @ enfF
                                  val bcs = [(cap, false, maxCap), (#sizeVar t, true, one),
                                             (#demandVar t, true, IntInf.+ (maxCap, one))]
                                in
                                  case #enqueueFalseLit ctx (uLit, allE, bcs) of
                                    SOME cf => SOME cf
                                  | NONE => filterOptionals (i + 1)
                                end
                              else if IntInf.< (#lst t, #ect t) then
                                let
                                  fun scanR r =
                                    if r >= nRect then filterOptionals (i + 1)
                                    else
                                      let
                                        val rect = Vector.sub (profile, r)
                                        val ovLo = IntInf.max (#lst t, #tStart rect)
                                        val ovHi = IntInf.min (#ect t, #tEnd rect)
                                      in
                                        if IntInf.< (ovLo, ovHi)
                                           andalso IntInf.> (IntInf.+ (#load rect, dMin), maxCap) then
                                          let
                                            val (allE, bcs) =
                                              explainContribs (pres, #contribs rect, IntInf.- (maxCap, dMin),
                                                               ovLo, ovHi, false,
                                                               #ivEnfF t @ enfF,
                                                               [(cap, false, maxCap),
                                                                (#startVar t, false, ovLo),
                                                                (#endVar t, true, IntInf.+ (ovLo, one)),
                                                                (#demandVar t, true, dMin)])
                                          in
                                            case #enqueueFalseLit ctx (uLit, allE, bcs) of
                                              SOME cf => SOME cf
                                            | NONE => filterOptionals (i + 1)
                                          end
                                        else scanR (r + 1)
                                      end
                                in scanR 0 end
                              else filterOptionals (i + 1)
                            end
                      in
                        case checkRects 0 of
                          SOME cf => SOME cf
                        | NONE =>
                            if isSome uEnfOpt then NONE
                            else
                              (case pushPresent 0 of
                                 SOME cf => SOME cf
                               | NONE => filterOptionals 0)
                      end

                    (* ---- Pass 2: Timetable Edge-Finding & Energetic Reasoning ---- *)
                    fun energeticAndTtefPass () : int list option =
                      let
                        val (presL2, optsL2) = readTasks ()
                        val posPres =
                          Vector.fromList
                            (List.filter (fn t => IntInf.> (#pMin t, zero) andalso IntInf.> (#dMin t, zero)) presL2)
                        val np2 = Vector.length posPres
                      in
                        if np2 = 0 orelse np2 > 36 then NONE
                        else
                          let
                            val profile = buildProfile posPres
                            val maxCap2 = #getUb ctx cap
                            val starts =
                              ListSort.sortUnique IntInf.compare
                                (List.concat (List.tabulate (np2, fn i =>
                                  let val t = Vector.sub (posPres, i)
                                  in [#est t, #lst t] end)))
                            val ends =
                              ListSort.sortUnique IntInf.compare
                                (List.concat (List.tabulate (np2, fn i =>
                                  let val t = Vector.sub (posPres, i)
                                  in [#lct t, #ect t] end)))

                            (* Minimum mandatory overlap of task t with window [a, b) via left/right shift *)
                            fun taskShifts (t : cum_task_view, a : IntInf.int, b : IntInf.int)
                                : IntInf.int * IntInf.int * IntInf.int =
                              let
                                val est = #est t val lct = #lct t val p = #pMin t
                                val wLeft = IntInf.max (zero, IntInf.- (IntInf.min (b, IntInf.+ (est, p)), IntInf.max (a, est)))
                                val wRight = IntInf.max (zero, IntInf.- (IntInf.min (b, lct), IntInf.max (a, IntInf.- (lct, p))))
                              in (wLeft, wRight, IntInf.min (wLeft, wRight)) end

                            fun cpOverlap (t : cum_task_view, a : IntInf.int, b : IntInf.int) : IntInf.int =
                              if IntInf.< (#lst t, #ect t) then
                                IntInf.max (zero, IntInf.- (IntInf.min (b, #ect t), IntInf.max (a, #lst t)))
                              else zero

                            fun profileArea (a : IntInf.int, b : IntInf.int) : IntInf.int =
                              Vector.foldl (fn (rect, acc) =>
                                let
                                  val lo = IntInf.max (a, #tStart rect)
                                  val hi = IntInf.min (b, #tEnd rect)
                                in
                                  if IntInf.< (lo, hi) then
                                    IntInf.+ (acc, IntInf.* (IntInf.- (hi, lo), #load rect))
                                  else acc
                                end) zero profile

                            fun explainWindow (a : IntInf.int, b : IntInf.int, skipIdx : int)
                                : int list * bound_cond list =
                              let
                                fun go (j, ef, bc) =
                                  if j >= np2 then (ef, bc)
                                  else if j = skipIdx then go (j + 1, ef, bc)
                                  else
                                    let
                                      val t = Vector.sub (posPres, j)
                                      val (_, _, wMin) = taskShifts (t, a, b)
                                    in
                                      if IntInf.> (wMin, zero) then
                                        go (j + 1, #ivEnfF t @ ef,
                                            (#startVar t, true, #est t) :: (#endVar t, false, #lct t)
                                            :: (#sizeVar t, true, #pMin t) :: (#demandVar t, true, #dMin t) :: bc)
                                      else go (j + 1, ef, bc)
                                    end
                              in go (0, enfF, [(cap, false, maxCap2)]) end

                            fun checkWindow (a : IntInf.int, b : IntInf.int) : int list option =
                              if IntInf.>= (a, b) then NONE
                              else
                                let
                                  val capArea = IntInf.* (maxCap2, IntInf.- (b, a))
                                  (* 2a: Energetic Reasoning sum of min(wLeft, wRight) * dMin *)
                                  val wArr = Array.array (np2, (zero, zero, zero))
                                  fun sumMinE (j, acc) =
                                    if j >= np2 then acc
                                    else
                                      let
                                        val t = Vector.sub (posPres, j)
                                        val (wl, wr, wm) = taskShifts (t, a, b)
                                      in
                                        Array.update (wArr, j, (wl, wr, wm));
                                        sumMinE (j + 1, IntInf.+ (acc, IntInf.* (wm, #dMin t)))
                                      end
                                  val eMin = sumMinE (0, zero)
                                in
                                  if IntInf.> (eMin, capArea) then
                                    let val (allE, bcs) = explainWindow (a, b, ~1)
                                    in SOME (#conflictBounds ctx (allE, bcs)) end
                                  else
                                    (* 2b: Energetic left/right shift tightening + Timetable Edge-Finding *)
                                    let
                                      val profE = profileArea (a, b)
                                      fun sumTtef (j, acc) =
                                        if j >= np2 then acc
                                        else
                                          let val t = Vector.sub (posPres, j)
                                          in
                                            if IntInf.>= (#est t, a) andalso IntInf.<= (#lct t, b) then
                                              let
                                                val cp = cpOverlap (t, a, b)
                                                val freeW = IntInf.max (zero, IntInf.- (#pMin t, cp))
                                              in sumTtef (j + 1, IntInf.+ (acc, IntInf.* (freeW, #dMin t))) end
                                            else sumTtef (j + 1, acc)
                                          end
                                      val eTtef = sumTtef (0, profE)

                                      fun explainTtef (skipIdx : int) : int list * bound_cond list =
                                        let
                                          fun go (j, ef, bc) =
                                            if j >= np2 then (ef, bc)
                                            else if j = skipIdx then go (j + 1, ef, bc)
                                            else
                                              let
                                                val t = Vector.sub (posPres, j)
                                                val inBox = IntInf.>= (#est t, a) andalso IntInf.<= (#lct t, b)
                                                val cp = cpOverlap (t, a, b)
                                              in
                                                if inBox then
                                                  go (j + 1, #ivEnfF t @ ef,
                                                      (#startVar t, true, a) :: (#endVar t, false, b)
                                                      :: (#sizeVar t, true, #pMin t) :: (#demandVar t, true, #dMin t) :: bc)
                                                else if IntInf.> (cp, zero) then
                                                  go (j + 1, #ivEnfF t @ ef,
                                                      (#startVar t, false, #lst t) :: (#endVar t, true, #ect t)
                                                      :: (#demandVar t, true, #dMin t) :: bc)
                                                else go (j + 1, ef, bc)
                                              end
                                        in go (0, enfF, [(cap, false, maxCap2)]) end

                                      fun pushTasks i =
                                        if i >= np2 then NONE
                                        else
                                          let
                                            val t = Vector.sub (posPres, i)
                                            val d = #dMin t
                                            val p = #pMin t
                                            val (wl, wr, wm) = Array.sub (wArr, i)
                                            val otherE = IntInf.- (eMin, IntInf.* (wm, d))
                                            val avail = IntInf.- (capArea, otherE)

                                            (* Left-shift energetic push: est_i >= a, lct_i > b *)
                                            val r1 =
                                              if IntInf.>= (#est t, a) andalso IntInf.> (#lct t, b)
                                                 andalso IntInf.> (IntInf.* (wl, d), avail) then
                                                let
                                                  val maxOv = IntInf.div (avail, d)
                                                  val newEst = IntInf.- (b, maxOv)
                                                in
                                                  if IntInf.> (newEst, #est t) then
                                                    let
                                                      val (allE, bcs) = explainWindow (a, b, i)
                                                      val bcs' = (#startVar t, true, a) :: (#sizeVar t, true, p)
                                                                 :: (#demandVar t, true, d) :: bcs
                                                    in #tightenLb ctx (#startVar t, newEst, #ivEnfF t @ allE, bcs') end
                                                  else NONE
                                                end
                                              else NONE
                                          in
                                            case r1 of
                                              SOME cf => SOME cf
                                            | NONE =>
                                                let
                                                  (* Right-shift energetic push: lct_i <= b, est_i < a *)
                                                  val r2 =
                                                    if IntInf.<= (#lct t, b) andalso IntInf.< (#est t, a)
                                                       andalso IntInf.> (IntInf.* (wr, d), avail) then
                                                      let
                                                        val maxOv = IntInf.div (avail, d)
                                                        val newLct = IntInf.+ (a, maxOv)
                                                      in
                                                        if IntInf.< (newLct, #lct t) then
                                                          let
                                                            val (allE, bcs) = explainWindow (a, b, i)
                                                            val bcs' = (#endVar t, false, b) :: (#sizeVar t, true, p)
                                                                       :: (#demandVar t, true, d) :: bcs
                                                          in #tightenUb ctx (#endVar t, newLct, #ivEnfF t @ allE, bcs') end
                                                        else NONE
                                                      end
                                                    else NONE
                                                in
                                                  case r2 of
                                                    SOME cf => SOME cf
                                                  | NONE =>
                                                      let
                                                        (* Timetable Edge-Finding forward: est_i >= a, lct_i > b *)
                                                        val cpI = cpOverlap (t, a, b)
                                                        val eOtherTtef = IntInf.- (eTtef, IntInf.* (cpI, d))
                                                        val availTtef = IntInf.- (capArea, eOtherTtef)
                                                        val r3 =
                                                          if IntInf.>= (#est t, a) andalso IntInf.> (#lct t, b)
                                                             andalso IntInf.> (IntInf.* (p, d), availTtef) then
                                                            let
                                                              val maxIn = IntInf.div (availTtef, d)
                                                              val restE = IntInf.- (IntInf.* (p, d), availTtef)
                                                              val newEnd = IntInf.+ (b, ceilDiv (restE, d))
                                                              val newStart = IntInf.- (b, maxIn)
                                                              val (allE, bcs) = explainTtef i
                                                              val bcs' = (#startVar t, true, a) :: (#sizeVar t, true, p)
                                                                         :: (#demandVar t, true, d) :: bcs
                                                            in
                                                              case #tightenLb ctx (#endVar t, newEnd, #ivEnfF t @ allE, bcs') of
                                                                SOME cf => SOME cf
                                                              | NONE => #tightenLb ctx (#startVar t, newStart, #ivEnfF t @ allE, bcs')
                                                            end
                                                          else NONE
                                                      in
                                                        case r3 of
                                                          SOME cf => SOME cf
                                                        | NONE =>
                                                            let
                                                              (* Timetable Edge-Finding backward: lct_i <= b, est_i < a *)
                                                              val r4 =
                                                                if IntInf.<= (#lct t, b) andalso IntInf.< (#est t, a)
                                                                   andalso IntInf.> (IntInf.* (p, d), availTtef) then
                                                                  let
                                                                    val maxIn = IntInf.div (availTtef, d)
                                                                    val restE = IntInf.- (IntInf.* (p, d), availTtef)
                                                                    val newStartUb = IntInf.- (a, ceilDiv (restE, d))
                                                                    val newEndUb = IntInf.+ (a, maxIn)
                                                                    val (allE, bcs) = explainTtef i
                                                                    val bcs' = (#endVar t, false, b) :: (#sizeVar t, true, p)
                                                                               :: (#demandVar t, true, d) :: bcs
                                                                  in
                                                                    case #tightenUb ctx (#startVar t, newStartUb, #ivEnfF t @ allE, bcs') of
                                                                      SOME cf => SOME cf
                                                                    | NONE => #tightenUb ctx (#endVar t, newEndUb, #ivEnfF t @ allE, bcs')
                                                                  end
                                                                else NONE
                                                            in
                                                              case r4 of
                                                                SOME cf => SOME cf
                                                              | NONE => pushTasks (i + 1)
                                                            end
                                                      end
                                                end
                                          end

                                      (* 2c: Optional task energetic overload check *)
                                      fun checkOptE [] = NONE
                                        | checkOptE (ot :: restOpts) =
                                            if IntInf.> (#pMin ot, zero) andalso IntInf.> (#dMin ot, zero) then
                                              let val (_, _, wm) = taskShifts (ot, a, b)
                                              in
                                                if IntInf.> (IntInf.+ (eMin, IntInf.* (wm, #dMin ot)), capArea) then
                                                  let
                                                    val (allE, bcs) = explainWindow (a, b, ~1)
                                                    val bcs' = (#startVar ot, true, #est ot) :: (#endVar ot, false, #lct ot)
                                                               :: (#sizeVar ot, true, #pMin ot) :: (#demandVar ot, true, #dMin ot) :: bcs
                                                  in
                                                    case #enqueueFalseLit ctx (valOf (#optLit ot), #ivEnfF ot @ allE, bcs') of
                                                      SOME cf => SOME cf
                                                    | NONE => checkOptE restOpts
                                                  end
                                                else checkOptE restOpts
                                              end
                                            else checkOptE restOpts
                                    in
                                      if IntInf.> (eTtef, capArea) then
                                        let val (allE, bcs) = explainTtef ~1
                                        in SOME (#conflictBounds ctx (allE, bcs)) end
                                      else
                                        case pushTasks 0 of
                                          SOME cf => SOME cf
                                        | NONE => checkOptE optsL2
                                    end
                                end

                            fun loopA [] = NONE
                              | loopA (a :: ra) =
                                  let
                                    fun loopB [] = loopA ra
                                      | loopB (b :: rb) =
                                          (case checkWindow (a, b) of
                                             SOME cf => SOME cf
                                           | NONE => loopB rb)
                                  in loopB ends end
                          in loopA starts end
                      end
                  in
                    case checkSingle 0 of
                      SOME cf => SOME cf
                    | NONE =>
                        (case timeTablePass () of
                           SOME cf => SOME cf
                         | NONE => if isSome uEnfOpt then NONE else energeticAndTtefPass ())
                  end
            end
        end
    in
      case #checkEnfs ctx enfs of
        G.EnfInactive => NONE
      | G.EnfOpen => NONE
      | G.EnfUnit (uEnf, enfF) => runCumulative (enfF, SOME uEnf)
      | G.EnfActive enfF => runCumulative (enfF, NONE)
    end

  (* ---- 3. NoOverlap2D (diffn) Propagator ---- *)

  type box_view = {
    boxEnfF : int list,
    optLit : int option,
    sx : int, sizeX : int, ex : int,
    sy : int, sizeY : int, ey : int,
    sxLo : IntInf.int, sxHi : IntInf.int, exLo : IntInf.int, exHi : IntInf.int, wMin : IntInf.int,
    syLo : IntInf.int, syHi : IntInf.int, eyLo : IntInf.int, eyHi : IntInf.int, hMin : IntInf.int
  }

  fun propNoOverlap2D (ctx : prop_ctx, enfs : int list, boxes : compiled_box vector)
      : int list option =
    let
      val k = Vector.length boxes

      fun extractBoxes () : box_view vector * box_view vector =
        let
          fun go (i, presAcc, optAcc) =
            if i >= k then (Vector.fromList (List.rev presAcc), Vector.fromList (List.rev optAcc))
            else
              let
                val b = Vector.sub (boxes, i)
                val allEnfs = #xEnf b @ #yEnf b
              in
                case #checkEnfs ctx allEnfs of
                  G.EnfActive bF =>
                    let
                      val v : box_view = {
                        boxEnfF = bF, optLit = NONE,
                        sx = #sx b, sizeX = #sizeX b, ex = #ex b,
                        sy = #sy b, sizeY = #sizeY b, ey = #ey b,
                        sxLo = #getLb ctx (#sx b), sxHi = #getUb ctx (#sx b),
                        exLo = #getLb ctx (#ex b), exHi = #getUb ctx (#ex b),
                        wMin = IntInf.max (zero, #getLb ctx (#sizeX b)),
                        syLo = #getLb ctx (#sy b), syHi = #getUb ctx (#sy b),
                        eyLo = #getLb ctx (#ey b), eyHi = #getUb ctx (#ey b),
                        hMin = IntInf.max (zero, #getLb ctx (#sizeY b))
                      }
                    in go (i + 1, v :: presAcc, optAcc) end
                | G.EnfUnit (uLit, bF) =>
                    let
                      val v : box_view = {
                        boxEnfF = bF, optLit = SOME uLit,
                        sx = #sx b, sizeX = #sizeX b, ex = #ex b,
                        sy = #sy b, sizeY = #sizeY b, ey = #ey b,
                        sxLo = #getLb ctx (#sx b), sxHi = #getUb ctx (#sx b),
                        exLo = #getLb ctx (#ex b), exHi = #getUb ctx (#ex b),
                        wMin = IntInf.max (zero, #getLb ctx (#sizeX b)),
                        syLo = #getLb ctx (#sy b), syHi = #getUb ctx (#sy b),
                        eyLo = #getLb ctx (#ey b), eyHi = #getUb ctx (#ey b),
                        hMin = IntInf.max (zero, #getLb ctx (#sizeY b))
                      }
                    in go (i + 1, presAcc, v :: optAcc) end
                | _ => go (i + 1, presAcc, optAcc)
              end
        in go (0, [], []) end

      fun run2d (enfF : int list, uEnfOpt : int option) : int list option =
        let
          val (pres, opts) = extractBoxes ()
          val np = Vector.length pres
          val no = Vector.length opts

          (* Pass 1: Mandatory-overlap pair propagation (exact for all zero-size corner cases!) *)
          fun checkPair (a : box_view, b : box_view) : int list option =
            let
              (* Four separation disjuncts:
                 0: ex_a <= sx_b, 1: ex_b <= sx_a, 2: ey_a <= sy_b, 3: ey_b <= sy_a *)
              val c0 = IntInf.<= (#exLo a, #sxHi b)
              val c1 = IntInf.<= (#exLo b, #sxHi a)
              val c2 = IntInf.<= (#eyLo a, #syHi b)
              val c3 = IntInf.<= (#eyLo b, #syHi a)
              val nPossible =
                (if c0 then 1 else 0) + (if c1 then 1 else 0)
                + (if c2 then 1 else 0) + (if c3 then 1 else 0)
              val allE = enfF @ #boxEnfF a @ #boxEnfF b
              fun falseWitnesses () =
                let
                  val w0 = if not c0 then [(#ex a, true, #exLo a), (#sx b, false, #sxHi b)] else []
                  val w1 = if not c1 then [(#ex b, true, #exLo b), (#sx a, false, #sxHi a)] else []
                  val w2 = if not c2 then [(#ey a, true, #eyLo a), (#sy b, false, #syHi b)] else []
                  val w3 = if not c3 then [(#ey b, true, #eyLo b), (#sy a, false, #syHi a)] else []
                in w0 @ w1 @ w2 @ w3 end
            in
              if nPossible = 0 then
                let val bcs = falseWitnesses ()
                in
                  case uEnfOpt of
                    SOME uEnf => #enqueueFalseLit ctx (uEnf, allE, bcs)
                  | NONE => SOME (#conflictBounds ctx (allE, bcs))
                end
              else if isSome uEnfOpt orelse nPossible > 1 then NONE
              else
                (* Exactly 1 separation direction remains: propagate both bounds! *)
                let val baseBcs = falseWitnesses ()
                in
                  if c0 then
                    (case #tightenLb ctx (#sx b, #exLo a, allE, (#ex a, true, #exLo a) :: baseBcs) of
                       SOME cf => SOME cf
                     | NONE => #tightenUb ctx (#ex a, #sxHi b, allE, (#sx b, false, #sxHi b) :: baseBcs))
                  else if c1 then
                    (case #tightenLb ctx (#sx a, #exLo b, allE, (#ex b, true, #exLo b) :: baseBcs) of
                       SOME cf => SOME cf
                     | NONE => #tightenUb ctx (#ex b, #sxHi a, allE, (#sx a, false, #sxHi a) :: baseBcs))
                  else if c2 then
                    (case #tightenLb ctx (#sy b, #eyLo a, allE, (#ey a, true, #eyLo a) :: baseBcs) of
                       SOME cf => SOME cf
                     | NONE => #tightenUb ctx (#ey a, #syHi b, allE, (#sy b, false, #syHi b) :: baseBcs))
                  else
                    (case #tightenLb ctx (#sy a, #eyLo b, allE, (#ey b, true, #eyLo b) :: baseBcs) of
                       SOME cf => SOME cf
                     | NONE => #tightenUb ctx (#ey b, #syHi a, allE, (#sy a, false, #syHi a) :: baseBcs))
                end
            end

          fun pairLoop i =
            if i >= np then NONE
            else
              let
                val a = Vector.sub (pres, i)
                fun inner j =
                  if j >= np then pairLoop (i + 1)
                  else
                    case checkPair (a, Vector.sub (pres, j)) of
                      SOME cf => SOME cf
                    | NONE => inner (j + 1)
              in inner (i + 1) end

          (* Optional boxes vs present boxes *)
          fun optPairLoop i =
            if isSome uEnfOpt orelse i >= no then NONE
            else
              let
                val ob = Vector.sub (opts, i)
                val uLit = valOf (#optLit ob)
                fun scan j =
                  if j >= np then optPairLoop (i + 1)
                  else
                    let
                      val a = Vector.sub (pres, j)
                      val c0 = IntInf.<= (#exLo a, #sxHi ob)
                      val c1 = IntInf.<= (#exLo ob, #sxHi a)
                      val c2 = IntInf.<= (#eyLo a, #syHi ob)
                      val c3 = IntInf.<= (#eyLo ob, #syHi a)
                    in
                      if not c0 andalso not c1 andalso not c2 andalso not c3 then
                        let
                          val allE = enfF @ #boxEnfF a @ #boxEnfF ob
                          val bcs = [(#ex a, true, #exLo a), (#sx ob, false, #sxHi ob),
                                     (#ex ob, true, #exLo ob), (#sx a, false, #sxHi a),
                                     (#ey a, true, #eyLo a), (#sy ob, false, #syHi ob),
                                     (#ey ob, true, #eyLo ob), (#sy a, false, #syHi a)]
                        in
                          case #enqueueFalseLit ctx (uLit, allE, bcs) of
                            SOME cf => SOME cf
                          | NONE => optPairLoop (i + 1)
                        end
                      else scan (j + 1)
                    end
              in scan 0 end

          (* Pass 2: 2D Orthogonal Energetic Check (full bounding box + strip projections) *)
          fun energetic2dPass () : int list option =
            if np < 2 orelse np > 64 then NONE
            else
              let
                val posBoxes =
                  List.filter (fn b => IntInf.> (#wMin b, zero) andalso IntInf.> (#hMin b, zero))
                    (Vector.foldr (op ::) [] pres)
              in
                case posBoxes of
                  [] => NONE
                | [_] => NONE
                | firstB :: restB =>
                    let
                      (* Full bounding-box area check *)
                      val (xMin, xMax, yMin, yMax, totalArea) =
                        List.foldl (fn (b, (xl, xh, yl, yh, ar)) =>
                          (IntInf.min (xl, #sxLo b), IntInf.max (xh, #exHi b),
                           IntInf.min (yl, #syLo b), IntInf.max (yh, #eyHi b),
                           IntInf.+ (ar, IntInf.* (#wMin b, #hMin b))))
                          (#sxLo firstB, #exHi firstB, #syLo firstB, #eyHi firstB,
                           IntInf.* (#wMin firstB, #hMin firstB)) restB
                      val bboxArea = IntInf.* (IntInf.max (zero, IntInf.- (xMax, xMin)),
                                               IntInf.max (zero, IntInf.- (yMax, yMin)))
                    in
                      if IntInf.> (totalArea, bboxArea) then
                        let
                          val (allE, bcs) =
                            List.foldl (fn (b, (ef, bc)) =>
                              (#boxEnfF b @ ef,
                               (#sx b, true, xMin) :: (#ex b, false, xMax)
                               :: (#sy b, true, yMin) :: (#ey b, false, yMax)
                               :: (#sizeX b, true, #wMin b) :: (#sizeY b, true, #hMin b) :: bc))
                              (enfF, []) posBoxes
                        in
                          case uEnfOpt of
                            SOME uEnf => #enqueueFalseLit ctx (uEnf, allE, bcs)
                          | NONE => SOME (#conflictBounds ctx (allE, bcs))
                        end
                      else if isSome uEnfOpt then NONE
                      else
                        (* Try-edge Y-slice 1D disjunctive overload check at each mandatory Y-slice y0 *)
                        let
                          val ySlices =
                            ListSort.sortUnique IntInf.compare
                              (List.mapPartial (fn b =>
                                if IntInf.< (#syHi b, #eyLo b) then SOME (#syHi b) else NONE) posBoxes)
                          fun checkYSlices [] = NONE
                            | checkYSlices (y0 :: ys) =
                                let
                                  val inSlice =
                                    List.filter (fn b => IntInf.<= (#syHi b, y0) andalso IntInf.> (#eyLo b, y0)) posBoxes
                                in
                                  if List.length inSlice < 2 then checkYSlices ys
                                  else
                                    let
                                      val s0 = hd inSlice
                                      val (xl, xh, sumW) =
                                        List.foldl (fn (b, (a, c, sw)) =>
                                          (IntInf.min (a, #sxLo b), IntInf.max (c, #exHi b), IntInf.+ (sw, #wMin b)))
                                          (#sxLo s0, #exHi s0, #wMin s0) (tl inSlice)
                                    in
                                      if IntInf.> (sumW, IntInf.- (xh, xl)) then
                                        let
                                          val (allE, bcs) =
                                            List.foldl (fn (b, (ef, bc)) =>
                                              (#boxEnfF b @ ef,
                                               (#sy b, false, y0) :: (#ey b, true, IntInf.+ (y0, one))
                                               :: (#sx b, true, xl) :: (#ex b, false, xh)
                                               :: (#sizeX b, true, #wMin b) :: bc))
                                              (enfF, []) inSlice
                                        in SOME (#conflictBounds ctx (allE, bcs)) end
                                      else checkYSlices ys
                                    end
                                end

                          val xSlices =
                            ListSort.sortUnique IntInf.compare
                              (List.mapPartial (fn b =>
                                if IntInf.< (#sxHi b, #exLo b) then SOME (#sxHi b) else NONE) posBoxes)
                          fun checkXSlices [] = NONE
                            | checkXSlices (x0 :: xs) =
                                let
                                  val inSlice =
                                    List.filter (fn b => IntInf.<= (#sxHi b, x0) andalso IntInf.> (#exLo b, x0)) posBoxes
                                in
                                  if List.length inSlice < 2 then checkXSlices xs
                                  else
                                    let
                                      val s0 = hd inSlice
                                      val (yl, yh, sumH) =
                                        List.foldl (fn (b, (a, c, sh)) =>
                                          (IntInf.min (a, #syLo b), IntInf.max (c, #eyHi b), IntInf.+ (sh, #hMin b)))
                                          (#syLo s0, #eyHi s0, #hMin s0) (tl inSlice)
                                    in
                                      if IntInf.> (sumH, IntInf.- (yh, yl)) then
                                        let
                                          val (allE, bcs) =
                                            List.foldl (fn (b, (ef, bc)) =>
                                              (#boxEnfF b @ ef,
                                               (#sx b, false, x0) :: (#ex b, true, IntInf.+ (x0, one))
                                               :: (#sy b, true, yl) :: (#ey b, false, yh)
                                               :: (#sizeY b, true, #hMin b) :: bc))
                                              (enfF, []) inSlice
                                        in SOME (#conflictBounds ctx (allE, bcs)) end
                                      else checkXSlices xs
                                    end
                                end

                          (* Check optional boxes against full bounding box capacity *)
                          fun checkOptArea i =
                            if i >= no then NONE
                            else
                              let val ob = Vector.sub (opts, i)
                              in
                                if IntInf.> (#wMin ob, zero) andalso IntInf.> (#hMin ob, zero)
                                   andalso IntInf.>= (#sxLo ob, xMin) andalso IntInf.<= (#exHi ob, xMax)
                                   andalso IntInf.>= (#syLo ob, yMin) andalso IntInf.<= (#eyHi ob, yMax)
                                   andalso IntInf.> (IntInf.+ (totalArea, IntInf.* (#wMin ob, #hMin ob)), bboxArea) then
                                  let
                                    val (allE, bcs) =
                                      List.foldl (fn (b, (ef, bc)) =>
                                        (#boxEnfF b @ ef,
                                         (#sx b, true, xMin) :: (#ex b, false, xMax)
                                         :: (#sy b, true, yMin) :: (#ey b, false, yMax)
                                         :: (#sizeX b, true, #wMin b) :: (#sizeY b, true, #hMin b) :: bc))
                                        (#boxEnfF ob @ enfF,
                                         [(#sx ob, true, xMin), (#ex ob, false, xMax),
                                          (#sy ob, true, yMin), (#ey ob, false, yMax),
                                          (#sizeX ob, true, #wMin ob), (#sizeY ob, true, #hMin ob)])
                                        posBoxes
                                  in
                                    case #enqueueFalseLit ctx (valOf (#optLit ob), allE, bcs) of
                                      SOME cf => SOME cf
                                    | NONE => checkOptArea (i + 1)
                                  end
                                else checkOptArea (i + 1)
                              end
                        in
                          case checkYSlices ySlices of
                            SOME cf => SOME cf
                          | NONE =>
                              (case checkXSlices xSlices of
                                 SOME cf => SOME cf
                               | NONE => checkOptArea 0)
                        end
                    end
              end
        in
          case pairLoop 0 of
            SOME cf => SOME cf
          | NONE =>
              (case optPairLoop 0 of
                 SOME cf => SOME cf
               | NONE => energetic2dPass ())
        end
    in
      if k <= 1 then NONE
      else
        case #checkEnfs ctx enfs of
          G.EnfInactive => NONE
        | G.EnfOpen => NONE
        | G.EnfUnit (uEnf, enfF) => run2d (enfF, SOME uEnf)
        | G.EnfActive enfF => run2d (enfF, NONE)
    end

  (* ---- 4. Reservoir Propagator (Exact Min/Max Level Envelopes Across Uncertain/Optional Times) ---- *)

  fun propReservoir (ctx : prop_ctx,
                     enfs : int list,
                     minLevel : IntInf.int,
                     maxLevel : IntInf.int,
                     times : int vector,
                     changes : int vector,
                     actives : int option vector) : int list option =
    let
      val k = Vector.length times

      fun actStatus (i : int) : int =
        case Vector.sub (actives, i) of
          NONE => 1
        | SOME sl => #litValue ctx sl

      fun actTrueLitF (i : int, acc : int list) : int list =
        case Vector.sub (actives, i) of
          NONE => acc
        | SOME sl => (~sl) :: acc

      fun actFalseLitF (i : int, acc : int list) : int list =
        case Vector.sub (actives, i) of
          NONE => acc
        | SOME sl => sl :: acc

      fun runRes (enfF : int list, uEnfOpt : int option) : int list option =
        if k = 0 then NONE
        else
          let
            val tLo = Vector.tabulate (k, fn i => #getLb ctx (Vector.sub (times, i)))
            val tHi = Vector.tabulate (k, fn i => #getUb ctx (Vector.sub (times, i)))
            val dLo = Vector.tabulate (k, fn i => #getLb ctx (Vector.sub (changes, i)))
            val dHi = Vector.tabulate (k, fn i => #getUb ctx (Vector.sub (changes, i)))
            val act = Vector.tabulate (k, actStatus)

            (* Candidate critical times T where minLvl(T) peaks or maxLvl(T) troughs *)
            val candTimes =
              let
                fun collect (i, acc) =
                  if i >= k then acc
                  else if Vector.sub (act, i) = ~1 then collect (i + 1, acc)
                  else
                    let
                      val tl = Vector.sub (tLo, i)
                      val th = Vector.sub (tHi, i)
                      val acc1 = tl :: IntInf.- (tl, one) :: acc
                    in
                      if Vector.sub (act, i) = 1 then collect (i + 1, th :: acc1)
                      else collect (i + 1, acc1)
                    end
              in ListSort.sortUnique IntInf.compare (collect (0, [])) end

            (* Evaluate lower bound L_lb(T) <= L(T) and explain it (for overflow > maxLevel) *)
            fun evalLbAt (tVal : IntInf.int, skipIdx : int) : IntInf.int * int list * bound_cond list =
              let
                fun go (i, acc, fs, bs) =
                  if i >= k then (acc, fs, bs)
                  else if i = skipIdx then go (i + 1, acc, fs, bs)
                  else
                    let
                      val ai = Vector.sub (act, i)
                      val dl = Vector.sub (dLo, i)
                      val tv = Vector.sub (times, i)
                      val dv = Vector.sub (changes, i)
                    in
                      if ai = ~1 then
                        if IntInf.< (dl, zero) then
                          go (i + 1, acc, actFalseLitF (i, fs), bs)
                        else go (i + 1, acc, fs, (dv, true, zero) :: bs)
                      else if IntInf.>= (dl, zero) then
                        if ai = 1 andalso IntInf.<= (Vector.sub (tHi, i), tVal) andalso IntInf.> (dl, zero) then
                          go (i + 1, IntInf.+ (acc, dl),
                              actTrueLitF (i, fs),
                              (tv, false, tVal) :: (dv, true, dl) :: bs)
                        else
                          go (i + 1, acc, fs, (dv, true, zero) :: bs)
                      else
                        (* dl < 0: possible negative drain *)
                        if IntInf.> (Vector.sub (tLo, i), tVal) then
                          go (i + 1, acc, fs, (tv, true, IntInf.+ (tVal, one)) :: bs)
                        else
                          go (i + 1, IntInf.+ (acc, dl), fs, (dv, true, dl) :: bs)
                    end
              in go (0, zero, enfF, []) end

            (* Evaluate upper bound L_ub(T) >= L(T) and explain it (for underflow < minLevel) *)
            fun evalUbAt (tVal : IntInf.int, skipIdx : int) : IntInf.int * int list * bound_cond list =
              let
                fun go (i, acc, fs, bs) =
                  if i >= k then (acc, fs, bs)
                  else if i = skipIdx then go (i + 1, acc, fs, bs)
                  else
                    let
                      val ai = Vector.sub (act, i)
                      val dh = Vector.sub (dHi, i)
                      val tv = Vector.sub (times, i)
                      val dv = Vector.sub (changes, i)
                    in
                      if ai = ~1 then
                        if IntInf.> (dh, zero) then
                          go (i + 1, acc, actFalseLitF (i, fs), bs)
                        else go (i + 1, acc, fs, (dv, false, zero) :: bs)
                      else if IntInf.<= (dh, zero) then
                        if ai = 1 andalso IntInf.<= (Vector.sub (tHi, i), tVal) andalso IntInf.< (dh, zero) then
                          go (i + 1, IntInf.+ (acc, dh),
                              actTrueLitF (i, fs),
                              (tv, false, tVal) :: (dv, false, dh) :: bs)
                        else
                          go (i + 1, acc, fs, (dv, false, zero) :: bs)
                      else
                        (* dh > 0: possible positive fill *)
                        if IntInf.> (Vector.sub (tLo, i), tVal) then
                          go (i + 1, acc, fs, (tv, true, IntInf.+ (tVal, one)) :: bs)
                        else
                          go (i + 1, IntInf.+ (acc, dh), fs, (dv, false, dh) :: bs)
                    end
              in go (0, zero, enfF, []) end

            fun checkTimes [] = NONE
              | checkTimes (tVal :: restT) =
                  let
                    val (lbT, lbFs, lbBs) = evalLbAt (tVal, ~1)
                  in
                    if IntInf.> (lbT, maxLevel) then
                      case uEnfOpt of
                        SOME uEnf => #enqueueFalseLit ctx (uEnf, lbFs, lbBs)
                      | NONE => SOME (#conflictBounds ctx (lbFs, lbBs))
                    else
                      let val (ubT, ubFs, ubBs) = evalUbAt (tVal, ~1)
                      in
                        if IntInf.< (ubT, minLevel) then
                          case uEnfOpt of
                            SOME uEnf => #enqueueFalseLit ctx (uEnf, ubFs, ubBs)
                          | NONE => SOME (#conflictBounds ctx (ubFs, ubBs))
                        else if isSome uEnfOpt then checkTimes restT
                        else
                          (* Propagate time bounds and optional presence literals at tVal! *)
                          let
                            fun propEvents j =
                              if j >= k then NONE
                              else
                                let
                                  val aj = Vector.sub (act, j)
                                  val tlj = Vector.sub (tLo, j)
                                  val thj = Vector.sub (tHi, j)
                                  val dlj = Vector.sub (dLo, j)
                                  val dhj = Vector.sub (dHi, j)
                                  val tv = Vector.sub (times, j)
                                  val dv = Vector.sub (changes, j)

                                  (* Overflow side: L_lb(tVal) *)
                                  val rOver =
                                    if aj = ~1 then NONE
                                    else if IntInf.> (dlj, zero)
                                            andalso not (aj = 1 andalso IntInf.<= (thj, tVal))
                                            andalso IntInf.> (IntInf.+ (lbT, dlj), maxLevel) then
                                      (* Fill j cannot occur at <= tVal! *)
                                      if aj = 1 andalso IntInf.<= (tlj, tVal) then
                                        let
                                          val (_, fs, bs) = evalLbAt (tVal, j)
                                          val fs' = actTrueLitF (j, fs)
                                          val bs' = (dv, true, dlj) :: bs
                                        in #tightenLb ctx (tv, IntInf.+ (tVal, one), fs', bs') end
                                      else if aj = 0 andalso IntInf.<= (thj, tVal) then
                                        let
                                          val (_, fs, bs) = evalLbAt (tVal, j)
                                          val bs' = (tv, false, tVal) :: (dv, true, dlj) :: bs
                                        in #enqueueFalseLit ctx (valOf (Vector.sub (actives, j)), fs, bs') end
                                      else NONE
                                    else if IntInf.< (dlj, zero)
                                            andalso IntInf.<= (tlj, tVal)
                                            andalso IntInf.> (IntInf.- (lbT, dlj), maxLevel) then
                                      (* Drain j MUST be active and occur at <= tVal to prevent overflow! *)
                                      let
                                        val (_, fs, bs) = evalLbAt (tVal, j)
                                        val rAct =
                                          if aj = 0 then
                                            #enqueueTrueLit ctx (valOf (Vector.sub (actives, j)), fs, bs)
                                          else NONE
                                      in
                                        case rAct of
                                          SOME cf => SOME cf
                                        | NONE =>
                                            if IntInf.> (thj, tVal) then
                                              #tightenUb ctx (tv, tVal, fs, bs)
                                            else NONE
                                      end
                                    else NONE
                                in
                                  case rOver of
                                    SOME cf => SOME cf
                                  | NONE =>
                                      (* Underflow side: L_ub(tVal) *)
                                      let
                                        val rUnder =
                                          if aj = ~1 then NONE
                                          else if IntInf.< (dhj, zero)
                                                  andalso not (aj = 1 andalso IntInf.<= (thj, tVal))
                                                  andalso IntInf.< (IntInf.+ (ubT, dhj), minLevel) then
                                            (* Drain j cannot occur at <= tVal! *)
                                            if aj = 1 andalso IntInf.<= (tlj, tVal) then
                                              let
                                                val (_, fs, bs) = evalUbAt (tVal, j)
                                                val fs' = actTrueLitF (j, fs)
                                                val bs' = (dv, false, dhj) :: bs
                                              in #tightenLb ctx (tv, IntInf.+ (tVal, one), fs', bs') end
                                            else if aj = 0 andalso IntInf.<= (thj, tVal) then
                                              let
                                                val (_, fs, bs) = evalUbAt (tVal, j)
                                                val bs' = (tv, false, tVal) :: (dv, false, dhj) :: bs
                                              in #enqueueFalseLit ctx (valOf (Vector.sub (actives, j)), fs, bs') end
                                            else NONE
                                          else if IntInf.> (dhj, zero)
                                                  andalso IntInf.<= (tlj, tVal)
                                                  andalso IntInf.< (IntInf.- (ubT, dhj), minLevel) then
                                            (* Fill j MUST be active and occur at <= tVal to prevent underflow! *)
                                            let
                                              val (_, fs, bs) = evalUbAt (tVal, j)
                                              val rAct =
                                                if aj = 0 then
                                                  #enqueueTrueLit ctx (valOf (Vector.sub (actives, j)), fs, bs)
                                                else NONE
                                            in
                                              case rAct of
                                                SOME cf => SOME cf
                                              | NONE =>
                                                  if IntInf.> (thj, tVal) then
                                                    #tightenUb ctx (tv, tVal, fs, bs)
                                                  else NONE
                                            end
                                          else NONE
                                      in
                                        case rUnder of
                                          SOME cf => SOME cf
                                        | NONE => propEvents (j + 1)
                                      end
                                end
                          in
                            case propEvents 0 of
                              SOME cf => SOME cf
                            | NONE => checkTimes restT
                          end
                      end
                  end
          in
            checkTimes candTimes
          end
    in
      case #checkEnfs ctx enfs of
        G.EnfInactive => NONE
      | G.EnfOpen => NONE
      | G.EnfUnit (uEnf, enfF) => runRes (enfF, SOME uEnf)
      | G.EnfActive enfF => runRes (enfF, NONE)
    end
end
