(* Independent verifier for vehicle routing solutions against `RoutingModel.t`.

   Implements: ROUTING_CHECKER *)
structure RoutingChecker :> ROUTING_CHECKER =
struct
  structure I = RoutingIndex
  structure M = RoutingModel

  val z0 : IntInf.int = IntInf.fromInt 0

  type cost_breakdown = {
    arcCost : IntInf.int,
    fixedCost : IntInf.int,
    disjunctionPenalty : IntInf.int,
    spanCost : IntInf.int,
    globalSpanCost : IntInf.int,
    softBoundCost : IntInf.int,
    piecewiseCost : IntInf.int,
    totalCost : IntInf.int
  }

  type dim_schedule = {
    dimension : string,
    cumuls : IntInf.int vector vector,
    breakStarts : IntInf.int list vector
  }

  type report = {
    feasible : bool,
    violations : string list,
    costs : cost_breakdown option,
    schedules : dim_schedule list
  }

  fun minI (a : IntInf.int, b : IntInf.int) : IntInf.int = if IntInf.< (a, b) then a else b
  fun maxI (a : IntInf.int, b : IntInf.int) : IntInf.int = if IntInf.> (a, b) then a else b

  fun verifyStructural (mv : M.model_view, routes : int list vector)
      : string list * IntInf.int * IntInf.int * IntInf.int =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val violsRev = ref ([] : string list)
      fun addV msg = violsRev := msg :: !violsRev
      val () =
        if Vector.length routes <> nv then
          addV ("expected " ^ Int.toString nv ^ " routes, got " ^ Int.toString (Vector.length routes))
        else ()
      val visitVeh = Array.array (ni, ~1)
      val visitPos = Array.array (ni, ~1)
      val arcSum = ref z0
      val fixSum = ref z0

      fun checkVehicles v =
        if v >= Int.min (nv, Vector.length routes) then ()
        else
          let
            val vis = Vector.sub (routes, v)
            val sIdx = I.startOfVehicle (idx, v)
            val eIdx = I.endOfVehicle (idx, v)
            val evalArc = Vector.sub (#arcEvaluators mv, v)
            fun walk (pos, prev, []) =
                  if pos > 0 then
                    (arcSum := IntInf.+ (!arcSum, evalArc (prev, eIdx));
                     fixSum := IntInf.+ (!fixSum, Vector.sub (#vehicleFixedCosts mv, v)))
                  else ()
              | walk (pos, prev, u :: us) =
                  (if u < 0 orelse u >= ni then
                     addV ("vehicle " ^ Int.toString v ^ " contains out-of-range index " ^ Int.toString u)
                   else if not (I.isVisit (idx, u)) then
                     addV ("vehicle " ^ Int.toString v ^ " contains non-visit index " ^ Int.toString u)
                   else
                     (if Array.sub (visitVeh, u) >= 0 then
                        addV ("visit index " ^ Int.toString u ^ " visited more than once")
                      else
                        (Array.update (visitVeh, u, v);
                         Array.update (visitPos, u, pos));
                      case Vector.sub (#allowedVehicles mv, u) of
                        NONE => ()
                      | SOME allowed =>
                          if List.exists (fn a => a = v) allowed then ()
                          else addV ("visit index " ^ Int.toString u ^ " not allowed on vehicle " ^ Int.toString v);
                      arcSum := IntInf.+ (!arcSum, evalArc (prev, u)));
                   walk (pos + 1, u, us))
          in
            walk (0, sIdx, vis);
            checkVehicles (v + 1)
          end
      val () = checkVehicles 0

      (* Independently verify disjunctions and mandatory visits *)
      val inDisj = Array.array (ni, false)
      val disjPen = ref z0
      val disjs = #disjunctions mv
      fun checkDisjs d =
        if d >= Vector.length disjs then ()
        else
          let
            val dj = Vector.sub (disjs, d)
            val cnt =
              List.foldl (fn (u, c) =>
                (if u >= 0 andalso u < ni then Array.update (inDisj, u, true) else ();
                 if u >= 0 andalso u < ni andalso Array.sub (visitVeh, u) >= 0 then c + 1 else c))
                0 (#indices dj)
          in
            if cnt > #maxCardinality dj then
              addV ("disjunction " ^ Int.toString d ^ " exceeds maxCardinality " ^ Int.toString (#maxCardinality dj))
            else if cnt = 0 then
              (case #penalty dj of
                 NONE => addV ("mandatory disjunction " ^ Int.toString d ^ " has zero performed visits")
               | SOME p => disjPen := IntInf.+ (!disjPen, p))
            else ();
            checkDisjs (d + 1)
          end
      val () = checkDisjs 0

      val allVisits = I.visitIndices idx
      fun checkMand k =
        if k >= Vector.length allVisits then ()
        else
          let val u = Vector.sub (allVisits, k)
          in
            if Array.sub (visitVeh, u) < 0 andalso not (Array.sub (inDisj, u)) then
              addV ("mandatory visit index " ^ Int.toString u ^ " is unperformed")
            else ();
            checkMand (k + 1)
          end
      val () = checkMand 0

      (* Independently verify pickup-and-delivery pairing, precedence, LIFO, and FIFO *)
      val pds = #pickupDeliveries mv
      val npd = Vector.length pds
      fun checkPdPairs i =
        if i >= npd then ()
        else
          let
            val pd = Vector.sub (pds, i)
            val p = #pickup pd
            val d = #delivery pd
            val vp = Array.sub (visitVeh, p)
            val vd = Array.sub (visitVeh, d)
          in
            if vp < 0 andalso vd < 0 then ()
            else if vp <> vd then
              addV ("pickup " ^ Int.toString p ^ " and delivery " ^ Int.toString d ^ " are not on the same vehicle")
            else if Array.sub (visitPos, p) >= Array.sub (visitPos, d) then
              addV ("pickup " ^ Int.toString p ^ " must precede delivery " ^ Int.toString d)
            else ();
            checkPdPairs (i + 1)
          end
      val () = checkPdPairs 0

      fun checkVehiclePdPolicies v =
        if v >= Int.min (nv, Vector.length routes) then ()
        else
          let
            val vis = Vector.sub (routes, v)
            val vPol = Vector.sub (#vehiclePdPolicies mv, v)
            val isPick = Array.array (ni, ~1)
            val isDeliv = Array.array (ni, ~1)
            val effPol = Array.array (npd, M.PdNoOrder)
            fun reg i =
              if i >= npd then ()
              else
                let
                  val pd = Vector.sub (pds, i)
                  val pol = if #policy pd <> M.PdNoOrder then #policy pd else vPol
                in
                  Array.update (effPol, i, pol);
                  if Array.sub (visitVeh, #pickup pd) = v then
                    (Array.update (isPick, #pickup pd, i);
                     Array.update (isDeliv, #delivery pd, i))
                  else ();
                  reg (i + 1)
                end
            val () = reg 0
            fun simLifo ([], stk) =
                  if List.null stk then ()
                  else addV ("vehicle " ^ Int.toString v ^ " has unclosed LIFO pickup(s)")
              | simLifo (u :: us, stk) =
                  if u < 0 orelse u >= ni then simLifo (us, stk)
                  else
                    let
                      val pid = Array.sub (isPick, u)
                      val did = Array.sub (isDeliv, u)
                    in
                      if pid >= 0 andalso Array.sub (effPol, pid) = M.PdLifo then
                        simLifo (us, pid :: stk)
                      else if did >= 0 andalso Array.sub (effPol, did) = M.PdLifo then
                        (case stk of
                           top :: rest =>
                             if top = did then simLifo (us, rest)
                             else addV ("vehicle " ^ Int.toString v ^ " violates LIFO delivery order at index " ^ Int.toString u)
                         | [] => addV ("vehicle " ^ Int.toString v ^ " violates LIFO stack underflow at index " ^ Int.toString u))
                      else simLifo (us, stk)
                    end
            fun simFifo ([], q) =
                  if List.null q then ()
                  else addV ("vehicle " ^ Int.toString v ^ " has unclosed FIFO pickup(s)")
              | simFifo (u :: us, q) =
                  if u < 0 orelse u >= ni then simFifo (us, q)
                  else
                    let
                      val pid = Array.sub (isPick, u)
                      val did = Array.sub (isDeliv, u)
                    in
                      if pid >= 0 andalso Array.sub (effPol, pid) = M.PdFifo then
                        simFifo (us, q @ [pid])
                      else if did >= 0 andalso Array.sub (effPol, did) = M.PdFifo then
                        (case q of
                           front :: rest =>
                             if front = did then simFifo (us, rest)
                             else addV ("vehicle " ^ Int.toString v ^ " violates FIFO delivery order at index " ^ Int.toString u)
                         | [] => addV ("vehicle " ^ Int.toString v ^ " violates FIFO queue underflow at index " ^ Int.toString u))
                      else simFifo (us, q)
                    end
          in
            simLifo (vis, []);
            simFifo (vis, []);
            checkVehiclePdPolicies (v + 1)
          end
      val () = checkVehiclePdPolicies 0
    in
      (List.rev (!violsRev), !arcSum, !fixSum, !disjPen)
    end

  (* Independently check one dimension against an explicit dim_schedule. *)
  fun verifyOneDimension (mv : M.model_view, dim : M.dimension_view,
                          routes : int list vector, sched : dim_schedule)
      : string list * IntInf.int * IntInf.int * IntInf.int * IntInf.int =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val dname = #name dim
      val violsRev = ref ([] : string list)
      fun addV msg = violsRev := ("dim '" ^ dname ^ "': " ^ msg) :: !violsRev
      val spanSum = ref z0
      val softSum = ref z0
      val pwlSum = ref z0
      val gMin = ref (NONE : IntInf.int option)
      val gMax = ref (NONE : IntInf.int option)

      val () =
        if Vector.length (#cumuls sched) <> nv then
          addV "cumuls vector length does not match numVehicles"
        else if Vector.length (#breakStarts sched) <> nv then
          addV "breakStarts vector length does not match numVehicles"
        else ()

      fun checkVeh v =
        if v >= Int.min (nv, Int.min (Vector.length routes, Vector.length (#cumuls sched))) then ()
        else
          let
            val vis = Vector.sub (routes, v)
            val cv = Vector.sub (#cumuls sched, v)
            val bs = if v < Vector.length (#breakStarts sched) then Vector.sub (#breakStarts sched, v) else []
          in
            if List.null vis then
              (if Vector.length cv <> 0 then
                 addV ("unused vehicle " ^ Int.toString v ^ " should have empty cumul schedule")
               else ();
               checkVeh (v + 1))
            else
              let
                val sIdx = I.startOfVehicle (idx, v)
                val eIdx = I.endOfVehicle (idx, v)
                val seq = Vector.fromList (sIdx :: vis @ [eIdx])
                val m = Vector.length seq
                val cap = Vector.sub (#vehicleCapacities dim, v)
                val transitFn = Vector.sub (#transits dim, v)
              in
                if Vector.length cv <> m then
                  (addV ("vehicle " ^ Int.toString v ^ " cumul length " ^ Int.toString (Vector.length cv)
                         ^ " does not match route length " ^ Int.toString m);
                   checkVeh (v + 1))
                else
                  let
                    fun checkNodes r =
                      if r >= m then ()
                      else
                        let
                          val u = Vector.sub (seq, r)
                          val c = Vector.sub (cv, r)
                          val (wLo, wHi) = Vector.sub (#cumulWindows dim, u)
                        in
                          if r = 0 andalso #fixStartCumulToZero dim andalso c <> z0 then
                            addV ("vehicle " ^ Int.toString v ^ " start cumul must be 0")
                          else ();
                          if IntInf.< (c, wLo) orelse IntInf.> (c, wHi) orelse IntInf.> (c, cap) then
                            addV ("vehicle " ^ Int.toString v ^ " index " ^ Int.toString u
                                  ^ " cumul " ^ IntInf.toString c ^ " violates bounds")
                          else ();
                          (case Vector.sub (#softLowerBounds dim, u) of
                             NONE => ()
                           | SOME (b, coeff) =>
                               if IntInf.< (c, b) then
                                 softSum := IntInf.+ (!softSum, IntInf.* (coeff, IntInf.- (b, c)))
                               else ());
                          (case Vector.sub (#softUpperBounds dim, u) of
                             NONE => ()
                           | SOME (b, coeff) =>
                               if IntInf.> (c, b) then
                                 softSum := IntInf.+ (!softSum, IntInf.* (coeff, IntInf.- (c, b)))
                               else ());
                          (case Vector.sub (#piecewiseCosts dim, u) of
                             NONE => ()
                           | SOME pwl =>
                               (case PiecewiseLinear.eval (pwl, c) of
                                  SOME y => pwlSum := IntInf.+ (!pwlSum, y)
                                | NONE =>
                                    addV ("vehicle " ^ Int.toString v ^ " index " ^ Int.toString u
                                          ^ " cumul outside piecewise-linear domain")));
                          checkNodes (r + 1)
                        end
                    val () = checkNodes 0

                    (* Check edge transits and slack bounds *)
                    val activeIntervalsRev = ref ([] : (IntInf.int * IntInf.int) list)
                    fun checkEdges r =
                      if r >= m - 1 then ()
                      else
                        let
                          val u = Vector.sub (seq, r)
                          val w = Vector.sub (seq, r + 1)
                          val cu = Vector.sub (cv, r)
                          val cw = Vector.sub (cv, r + 1)
                          val t = transitFn (u, w)
                          val (sLo, sHi) = Vector.sub (#slackWindows dim, u)
                          val slack = IntInf.- (IntInf.- (cw, cu), t)
                        in
                          if IntInf.< (slack, sLo) orelse IntInf.> (slack, sHi) then
                            addV ("vehicle " ^ Int.toString v ^ " edge (" ^ Int.toString u ^ "->"
                                  ^ Int.toString w ^ ") slack " ^ IntInf.toString slack ^ " out of bounds")
                          else ();
                          if IntInf.> (t, z0) then
                            activeIntervalsRev := (cu, IntInf.+ (cu, t)) :: !activeIntervalsRev
                          else ();
                          checkEdges (r + 1)
                        end
                    val () = checkEdges 0

                    val cStart = Vector.sub (cv, 0)
                    val cEnd = Vector.sub (cv, m - 1)
                    val span = IntInf.- (cEnd, cStart)
                    val () =
                      case Vector.sub (#spanUpperBounds dim, v) of
                        NONE => ()
                      | SOME ub =>
                          if IntInf.> (span, ub) then
                            addV ("vehicle " ^ Int.toString v ^ " span " ^ IntInf.toString span
                                  ^ " exceeds upper bound " ^ IntInf.toString ub)
                          else ()
                    val () = spanSum := IntInf.+ (!spanSum, IntInf.* (Vector.sub (#spanCostCoeffs dim, v), span))
                    val () =
                      case !gMin of
                        NONE => (gMin := SOME cStart; gMax := SOME cEnd)
                      | SOME mn =>
                          (gMin := SOME (minI (mn, cStart));
                           gMax := SOME (maxI (valOf (!gMax), cEnd)))

                    (* Independently verify mandatory driver breaks:
                       1. Every mandatory break has a start time in [startMin, startMax]
                       2. Lies within [cStart, cEnd]
                       3. Strictly disjoint from all active transit intervals [cu, cu + t)
                       4. Pairwise disjoint from every other scheduled break *)
                    val mandBrks =
                      ListSort.sort (fn (a : M.break_interval, b : M.break_interval) =>
                        case IntInf.compare (#startMin a, #startMin b) of
                          EQUAL => IntInf.compare (#startMax a, #startMax b)
                        | ord => ord)
                        (List.filter (fn b => not (#isOptional b)) (Vector.sub (#breaks dim, v)))
                    val () =
                      if List.length bs <> List.length mandBrks then
                        addV ("vehicle " ^ Int.toString v ^ " break count mismatch")
                      else
                        let
                          val activeInts = !activeIntervalsRev
                          val brkPairs = ListPair.zip (mandBrks, bs)
                          fun overlaps (a1, b1, a2, b2) =
                            IntInf.< (a1, b2) andalso IntInf.< (a2, b1)
                          fun checkEach [] = ()
                            | checkEach ((brk : M.break_interval, bStart) :: rest) =
                                let
                                  val bEnd = IntInf.+ (bStart, #duration brk)
                                in
                                  if IntInf.< (bStart, #startMin brk) orelse IntInf.> (bStart, #startMax brk) then
                                    addV ("vehicle " ^ Int.toString v ^ " break '" ^ #name brk ^ "' start out of window")
                                  else ();
                                  if IntInf.< (bStart, cStart) orelse IntInf.> (bEnd, cEnd) then
                                    addV ("vehicle " ^ Int.toString v ^ " break '" ^ #name brk ^ "' outside route span")
                                  else ();
                                  if List.exists (fn (a1, b1) => overlaps (a1, b1, bStart, bEnd)) activeInts then
                                    addV ("vehicle " ^ Int.toString v ^ " break '" ^ #name brk ^ "' overlaps active transit")
                                  else ();
                                  if List.exists (fn (ob : M.break_interval, os) =>
                                       overlaps (bStart, bEnd, os, IntInf.+ (os, #duration ob))) rest then
                                    addV ("vehicle " ^ Int.toString v ^ " break '" ^ #name brk ^ "' overlaps another break")
                                  else ();
                                  checkEach rest
                                end
                        in
                          checkEach brkPairs
                        end
                  in
                    checkVeh (v + 1)
                  end
              end
          end
      val () = checkVeh 0
      val gSpanCost =
        case (!gMin, !gMax) of
          (SOME mn, SOME mx) => IntInf.* (#globalSpanCostCoeff dim, maxI (z0, IntInf.- (mx, mn)))
        | _ => z0
    in
      (List.rev (!violsRev), !spanSum, gSpanCost, !softSum, !pwlSum)
    end

  fun verifyWithSchedules (model : M.t, routes : int list vector, schedules : dim_schedule list) : report =
    let
      val mv = M.inspect model
      val (structViols, arcC, fixC, disjPen) = verifyStructural (mv, routes)
      val dims = #dimensions mv
      val nd = Vector.length dims
      val dimViolsRev = ref ([] : string list)
      val spanC = ref z0
      val gSpanC = ref z0
      val softC = ref z0
      val pwlC = ref z0
      fun findSched name = List.find (fn (s : dim_schedule) => #dimension s = name) schedules
      fun loopD d =
        if d >= nd then ()
        else
          let val dim = Vector.sub (dims, d)
          in
            case findSched (#name dim) of
              NONE =>
                (dimViolsRev := ("missing schedule for dimension '" ^ #name dim ^ "'") :: !dimViolsRev;
                 loopD (d + 1))
            | SOME sc =>
                let
                  val (vs, sp, gs, sf, pw) = verifyOneDimension (mv, dim, routes, sc)
                in
                  List.app (fn msg => dimViolsRev := msg :: !dimViolsRev) vs;
                  spanC := IntInf.+ (!spanC, sp);
                  gSpanC := IntInf.+ (!gSpanC, gs);
                  softC := IntInf.+ (!softC, sf);
                  pwlC := IntInf.+ (!pwlC, pw);
                  loopD (d + 1)
                end
          end
      val () = loopD 0
      val allViols = structViols @ List.rev (!dimViolsRev)
    in
      if List.null allViols then
        let
          val tot =
            IntInf.+ (IntInf.+ (IntInf.+ (arcC, fixC), disjPen),
                      IntInf.+ (IntInf.+ (!spanC, !gSpanC), IntInf.+ (!softC, !pwlC)))
        in
          {
            feasible = true,
            violations = [],
            costs = SOME {
              arcCost = arcC,
              fixedCost = fixC,
              disjunctionPenalty = disjPen,
              spanCost = !spanC,
              globalSpanCost = !gSpanC,
              softBoundCost = !softC,
              piecewiseCost = !pwlC,
              totalCost = tot
            },
            schedules = schedules
          }
        end
      else
        {feasible = false, violations = allViols, costs = NONE, schedules = []}
    end

  fun verify (model : M.t, routes : int list vector) : report =
    let
      val mv = M.inspect model
      val (structViols, _, _, _) = verifyStructural (mv, routes)
    in
      if not (List.null structViols) then
        {feasible = false, violations = structViols, costs = NONE, schedules = []}
      else
        case RoutingSched.scheduleAll (mv, routes) of
          NONE =>
            {feasible = false,
             violations = ["no feasible cumulative dimension schedule exists for routes"],
             costs = NONE,
             schedules = []}
        | SOME dimRes =>
            let
              val scheds =
                List.map (fn (dr : RoutingSched.dim_result) => {
                  dimension = #name dr,
                  cumuls = #cumuls dr,
                  breakStarts = #breakStarts dr
                }) dimRes
            in
              verifyWithSchedules (model, routes, scheds)
            end
    end
end
