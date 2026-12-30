(* The scheduler: priorities by critical path, admission by CPUs, memory,
   pools and exclusion, and a simulation on a clock of its own. *)
structure Scheduler :> SCHEDULER =
struct
  type job = {cost : real, cpus : int, memory : int, pools : string list, exclusive : bool,
              failedLast : bool, deps : int list}
  (* the jobs, their priorities, who waits for each, each job's rank (place
     by priority, highest first, ties by number), the inverse permutation,
     deduplicated dependency counts, and whether all jobs take > 0 CPUs *)
  type plan = {jobs : job vector, prio : real vector, dependents : int list vector,
               depCount : int vector, rank : int vector, jobOfRank : int vector,
               allPosCpus : bool}

  (* a priority above every chain, for the jobs that failed last time *)
  val failedBonus = 1.0e12

  fun cleanCost (c : real) : real =
    if Real.isFinite c andalso c >= 0.0 then c else 0.0

  fun dedupInts (xs : int list) : int list =
    case xs of
      [] => []
    | [_] => xs
    | _ =>
        let
          fun go ([], _, revAcc) = rev revAcc
            | go (x :: rest, seen, revAcc) =
                if IntSet.member (seen, x) then go (rest, seen, revAcc)
                else go (rest, IntSet.add (seen, x), x :: revAcc)
        in go (xs, IntSet.empty, []) end

  fun plan (jobs : job vector) : plan =
    let
      val n = Vector.length jobs
      val uniqueDeps = Array.array (n, [] : int list)
      val depCount = Array.array (n, 0)
      val dependents = Array.array (n, [] : int list)
      val outDeg = Array.array (n, 0)
      val () = Vector.appi (fn (i, {deps, ...} : job) =>
                              let val ds = dedupInts deps
                              in
                                Array.update (uniqueDeps, i, ds);
                                Array.update (depCount, i, length ds);
                                List.app (fn d =>
                                            if d < 0 orelse d >= n then raise Fail "a job waits for no job"
                                            else if d = i then raise Fail "jobs wait for one another"
                                            else (Array.update (dependents, d, i :: Array.sub (dependents, d));
                                                  Array.update (outDeg, d, Array.sub (outDeg, d) + 1)))
                                         ds
                              end)
                           jobs
      (* iterative reverse topological order (sinks first) for critical path and cycle detection *)
      val initStack =
        let fun init (i, acc) =
              if i < 0 then acc
              else init (i - 1, if Array.sub (outDeg, i) = 0 then i :: acc else acc)
        in init (n - 1, []) end
      val levelArr = Array.array (n, 0.0)
      val visited = ref 0
      fun topoLoop [] = ()
        | topoLoop (i :: stack) =
            let
              val () = visited := !visited + 1
              val bestDep =
                List.foldl (fn (d, best) => Real.max (best, Array.sub (levelArr, d)))
                           0.0 (Array.sub (dependents, i))
              val li = cleanCost (#cost (Vector.sub (jobs, i))) + bestDep
              val () = Array.update (levelArr, i, li)
              val nextStack =
                List.foldl (fn (p, stk) =>
                              let val deg = Array.sub (outDeg, p) - 1
                              in
                                Array.update (outDeg, p, deg);
                                if deg = 0 then p :: stk else stk
                              end)
                           stack (Array.sub (uniqueDeps, i))
            in topoLoop nextStack end
      val () = topoLoop initStack
      val () = if !visited < n then raise Fail "jobs wait for one another" else ()
      val prio = Vector.tabulate (n, fn i =>
                                    Array.sub (levelArr, i)
                                    + (if #failedLast (Vector.sub (jobs, i)) then failedBonus else 0.0))
      fun cmpAhead (a, b) =
        let val pa = Vector.sub (prio, a) and pb = Vector.sub (prio, b)
        in if pa > pb then LESS else if pb > pa then GREATER else Int.compare (a, b) end
      val order = ListSort.sort cmpAhead (List.tabulate (n, fn i => i))
      val rank = Array.array (n, 0)
      val _ = List.foldl (fn (i, k) => (Array.update (rank, i, k); k + 1)) 0 order
      val allPosCpus = Vector.all (fn (j : job) => #cpus j > 0) jobs
    in
      {jobs = jobs, prio = prio, dependents = Array.vector dependents, depCount = Array.vector depCount,
       rank = Array.vector rank, jobOfRank = Vector.fromList order, allPosCpus = allPosCpus}
    end

  fun priority ({prio, ...} : plan, i) = Vector.sub (prio, i)

  (* the status of a job *)
  datatype status = Blocked | Ready | Running | Ended

  type state = {plan : plan, status : status array, missing : int array,
                ready : IntSet.set ref,          (* ranks of ready jobs *)
                cpus : int ref, memory : int ref, held : StringSet.set ref,
                running : int ref, exclusive : bool ref, unfinished : int ref}

  fun start (p as {jobs, depCount, rank, ...} : plan) : state =
    let
      val n = Vector.length jobs
      val missing = Array.tabulate (n, fn i => Vector.sub (depCount, i))
      val status = Array.tabulate (n, fn i => if Array.sub (missing, i) = 0 then Ready else Blocked)
      val ready =
        let
          fun go (i, acc) =
            if i >= n then acc
            else if Array.sub (status, i) = Ready then go (i + 1, IntSet.add (acc, Vector.sub (rank, i)))
            else go (i + 1, acc)
        in go (0, IntSet.empty) end
    in
      {plan = p, status = status, missing = missing, ready = ref ready, cpus = ref 0, memory = ref 0,
       held = ref StringSet.empty, running = ref 0, exclusive = ref false, unfinished = ref n}
    end

  fun admit ({plan = {jobs, jobOfRank, allPosCpus, ...}, status, ready, cpus = used, memory = usedMem,
              held, running, exclusive, ...} : state, {cpus, memory}) =
    if !exclusive then []
    else
      let
        fun take i =
          let val {cpus = c, memory = m, pools, exclusive = x, ...} = Vector.sub (jobs, i)
          in
            Array.update (status, i, Running);
            used := !used + c; usedMem := !usedMem + m;
            held := List.foldl (fn (q, h) => StringSet.add (h, q)) (!held) pools;
            running := !running + 1; if x then exclusive := true else ()
          end
        fun restore (t, kept) = List.foldl (fn (r, s) => IntSet.add (s, r)) t kept
        fun go (rem, started, kept) =
          case IntSet.minView rem of
            NONE => (rev started, restore (rem, kept))
          | SOME (rk, rest) =>
              let
                val i = Vector.sub (jobOfRank, rk)
                val {cpus = c, memory = m, pools, exclusive = x, ...} = Vector.sub (jobs, i)
                val nothingRuns = !running = 0
              in
                if x then
                  if nothingRuns then (take i; ([i], restore (rest, kept)))
                  else go (rest, started, rk :: kept)
                else if List.exists (fn q => StringSet.member (!held, q)) pools then
                  go (rest, started, rk :: kept)
                else if (!used + c <= cpus andalso !usedMem + m <= memory) orelse nothingRuns then
                  (take i;
                   if allPosCpus andalso !used >= cpus then
                     (rev (i :: started), restore (rest, kept))
                   else go (rest, i :: started, kept))
                else if allPosCpus andalso !used >= cpus then
                  (rev started, restore (rem, kept))
                else go (rest, started, rk :: kept)
              end
        val (started, keptSet) = go (!ready, [], [])
      in
        ready := keptSet; started
      end

  fun ended ({plan = {jobs, dependents, rank, ...}, status, missing, ready, cpus, memory, held, running, exclusive,
              unfinished} : state, i, ok) =
    let
      val {cpus = c, memory = m, pools, exclusive = x, ...} = Vector.sub (jobs, i)
      val st = Array.sub (status, i)
      (* iterative cancellation of transitive dependents *)
      fun cancelAll init =
        let
          fun go ([], acc) = rev acc
            | go (j :: stack, acc) =
                let
                  val (nextStack, nextAcc) =
                    List.foldl (fn (d, (stk, ac)) =>
                                  case Array.sub (status, d) of
                                    Ended => (stk, ac)
                                  | Running => (stk, ac)
                                  | Ready =>
                                      (Array.update (status, d, Ended);
                                       unfinished := !unfinished - 1;
                                       ready := IntSet.remove (!ready, Vector.sub (rank, d));
                                       (d :: stk, d :: ac))
                                  | Blocked =>
                                      (Array.update (status, d, Ended);
                                       unfinished := !unfinished - 1;
                                       (d :: stk, d :: ac)))
                               (stack, acc) (Vector.sub (dependents, j))
                in go (nextStack, nextAcc) end
        in go ([init], []) end
    in
      if st = Ended then []
      else
        (if st = Running then
           (cpus := !cpus - c; memory := !memory - m;
            held := List.foldl (fn (q, h) => StringSet.remove (h, q)) (!held) pools;
            running := !running - 1; if x then exclusive := false else ())
         else if st = Ready then
           ready := IntSet.remove (!ready, Vector.sub (rank, i))
         else ();
         Array.update (status, i, Ended);
         unfinished := !unfinished - 1;
         if ok then
           (List.app (fn d =>
                        let val rem = Array.sub (missing, d) - 1
                        in
                          Array.update (missing, d, rem);
                          if rem = 0 andalso Array.sub (status, d) = Blocked then
                            (Array.update (status, d, Ready);
                             ready := IntSet.add (!ready, Vector.sub (rank, d)))
                          else ()
                        end)
                     (Vector.sub (dependents, i));
            [])
         else cancelAll i)
    end

  fun retry ({plan = {jobs, rank, ...}, status, ready, cpus, memory, held, running, exclusive, ...} : state, i) =
    if Array.sub (status, i) <> Running then ()
    else
      let val {cpus = c, memory = m, pools, exclusive = x, ...} = Vector.sub (jobs, i)
      in
        cpus := !cpus - c; memory := !memory - m;
        held := List.foldl (fn (q, h) => StringSet.remove (h, q)) (!held) pools;
        running := !running - 1; if x then exclusive := false else ();
        Array.update (status, i, Ready);
        ready := IntSet.add (!ready, Vector.sub (rank, i))
      end

  fun finished ({unfinished, ...} : state) = !unfinished = 0

  fun simulate (p as {jobs, ...} : plan, machine) =
    let
      val n = Vector.length jobs
      val starts = Array.array (n, 0.0)
      val s = start p
      fun cmpEvent ((t1 : real, i1 : int), (t2 : real, i2 : int)) =
        if t1 < t2 then LESS else if t2 < t1 then GREATER else Int.compare (i1, i2)
      val pq : (real * int) PriorityQueue.t = PriorityQueue.new cmpEvent
      fun popAt soonest =
        case PriorityQueue.peek pq of
          SOME (e, _) =>
            if Real.<= (e, soonest) then
              (case PriorityQueue.pop pq of
                 SOME (_, i) => (ignore (ended (s, i, true)); popAt soonest)
               | NONE => ())
            else ()
        | NONE => ()
      fun step clock =
        let
          val starting = admit (s, machine)
          val () = List.app (fn i =>
                               (Array.update (starts, i, clock);
                                PriorityQueue.push (pq, (clock + cleanCost (#cost (Vector.sub (jobs, i))), i))))
                            starting
        in
          case PriorityQueue.peek pq of
            NONE => if finished s then clock else raise Fail "jobs that can never start"
          | SOME (soonest, _) => (popAt soonest; step soonest)
        end
      val makespan = step 0.0
    in
      (Array.vector starts, makespan)
    end
end
