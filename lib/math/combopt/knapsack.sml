(* Exact single- and multi-dimensional 0-1 integer knapsack solver over `IntInf.int`.

   Implements: KNAPSACK *)
structure Knapsack :> KNAPSACK =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  datatype algorithm =
      BruteForce
    | BranchAndBound64
    | DynamicProgramming
    | DivideAndConquer
    | MultiDimBranchAndBound
    | CpSat
    | Milp
    | Auto

  datatype status =
      Optimal
    | Feasible
    | LimitReached

  type problem = {
    profits : IntInf.int vector,
    weights : IntInf.int vector vector,
    capacities : IntInf.int vector
  }

  type options = {
    algorithm : algorithm,
    useReduction : bool,
    maxNodes : int,
    limits : CombOptLimits.t
  }

  type solution = {
    status : status,
    profit : IntInf.int,
    upperBound : IntInf.int,
    selected : bool vector,
    selectedItems : int list,
    algorithmUsed : algorithm,
    nodesExplored : int
  }

  type check_report = {
    feasible : bool,
    profit : IntInf.int,
    usedCapacities : IntInf.int vector,
    violations : string list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  fun ii (n : int) : IntInf.int = IntInf.fromInt n

  fun infToReal (x : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf x)

  val defaultOptions : options = {
    algorithm = Auto,
    useReduction = true,
    maxNodes = 200000,
    limits = L.default
  }

  fun algorithmToString alg =
    case alg of
      BruteForce => "BRUTE_FORCE"
    | BranchAndBound64 => "BRANCH_AND_BOUND_64"
    | DynamicProgramming => "DYNAMIC_PROGRAMMING"
    | DivideAndConquer => "DIVIDE_AND_CONQUER"
    | MultiDimBranchAndBound => "MULTIDIM_BRANCH_AND_BOUND"
    | CpSat => "CP_SAT"
    | Milp => "MILP"
    | Auto => "AUTO"

  fun statusToString st =
    case st of
      Optimal => "OPTIMAL"
    | Feasible => "FEASIBLE"
    | LimitReached => "LIMIT_REACHED"

  fun validateProblem (lim : L.t) (prob : problem) : unit =
    let
      val () = L.validate lim
      val n = Vector.length (#profits prob)
      val d = Vector.length (#capacities prob)
      val () =
        if n > #maxItems lim then
          E.fail (E.LimitExceeded, "knapsack item count " ^ Int.toString n
                  ^ " exceeds maxItems " ^ Int.toString (#maxItems lim))
        else ()
      val () =
        if Vector.length (#weights prob) <> d then
          E.fail (E.InvalidModel, "weights row count does not match capacities length")
        else ()
      val () =
        Vector.appi (fn (i, p) =>
          if IntInf.< (p, z0) then
            E.fail (E.InvalidModel, "negative profit at item " ^ Int.toString i)
          else ()) (#profits prob)
      val () =
        Vector.appi (fn (r, cap) =>
          if IntInf.< (cap, z0) then
            E.fail (E.InvalidModel, "negative capacity at dimension " ^ Int.toString r)
          else ()) (#capacities prob)
      val () =
        Vector.appi (fn (r, row) =>
          if Vector.length row <> n then
            E.fail (E.InvalidModel, "weight row " ^ Int.toString r
                    ^ " length does not match item count " ^ Int.toString n)
          else
            Vector.appi (fn (i, w) =>
              if IntInf.< (w, z0) then
                E.fail (E.InvalidModel, "negative weight at ("
                        ^ Int.toString r ^ ", " ^ Int.toString i ^ ")")
              else ()) row) (#weights prob)
    in
      ()
    end

  fun checkSolution (prob : problem, sel : bool vector) : check_report =
    let
      val n = Vector.length (#profits prob)
      val d = Vector.length (#capacities prob)
    in
      if Vector.length sel <> n then
        {feasible = false,
         profit = z0,
         usedCapacities = Vector.tabulate (d, fn _ => z0),
         violations = ["selection length " ^ Int.toString (Vector.length sel)
                       ^ " does not match item count " ^ Int.toString n]}
      else
        let
          val prof =
            Vector.foldli (fn (i, taken, acc) =>
              if taken then IntInf.+ (acc, Vector.sub (#profits prob, i)) else acc) z0 sel
          val used =
            Vector.tabulate (d, fn r =>
              let val row = Vector.sub (#weights prob, r)
              in
                Vector.foldli (fn (i, taken, acc) =>
                  if taken then IntInf.+ (acc, Vector.sub (row, i)) else acc) z0 sel
              end)
          val violsRev = ref ([] : string list)
          val () =
            Vector.appi (fn (r, u) =>
              let val cap = Vector.sub (#capacities prob, r)
              in
                if IntInf.> (u, cap) then
                  violsRev := ("dimension " ^ Int.toString r ^ " used "
                               ^ IntInf.toString u ^ " exceeds capacity "
                               ^ IntInf.toString cap) :: !violsRev
                else ()
              end) used
          val viols = List.rev (!violsRev)
        in
          {feasible = List.null viols,
           profit = prof,
           usedCapacities = used,
           violations = viols}
        end
    end

  (* ---- Density Ordering & Exact Dantzig Bound ---- *)

  fun cmpDensity (p1 : IntInf.int, w1 : IntInf.int, i1 : int,
                  p2 : IntInf.int, w2 : IntInf.int, i2 : int) : order =
    if w1 = z0 andalso w2 = z0 then
      (case IntInf.compare (p2, p1) of
         EQUAL => Int.compare (i1, i2)
       | ord => ord)
    else if w1 = z0 then LESS
    else if w2 = z0 then GREATER
    else
      case IntInf.compare (IntInf.* (p2, w1), IntInf.* (p1, w2)) of
        EQUAL =>
          (case IntInf.compare (p2, p1) of
             EQUAL =>
               (case IntInf.compare (w1, w2) of
                  EQUAL => Int.compare (i1, i2)
                | ord => ord)
           | ord => ord)
      | ord => ord

  (* Exact Dantzig fractional LP upper bound on sorted 1D items starting at `idx`. *)
  fun dantzig1D (profits : IntInf.int vector, weights : IntInf.int vector,
                 n : int, startIdx : int, curP : IntInf.int, remW : IntInf.int) : IntInf.int =
    let
      fun go (i, pAcc, rW) =
        if i >= n orelse rW = z0 then pAcc
        else
          let
            val wi = Vector.sub (weights, i)
            val pi = Vector.sub (profits, i)
          in
            if IntInf.<= (wi, rW) then
              go (i + 1, IntInf.+ (pAcc, pi), IntInf.- (rW, wi))
            else
              (* Exact floor(rW * pi / wi) *)
              IntInf.+ (pAcc, IntInf.div (IntInf.* (rW, pi), wi))
          end
    in
      go (startIdx, curP, remW)
    end

  (* ---- Algorithm 1: 1D Brute Force (n <= 30) ---- *)

  fun solveBruteForce (profits : IntInf.int vector, weights : IntInf.int vector,
                       cap : IntInf.int, nodeBudget : int)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val () =
        if n > 30 then
          E.fail (E.UnsupportedAlgo, "BruteForce supports at most 30 items, got " ^ Int.toString n)
        else ()
      val totalProfit = Vector.foldl IntInf.+ z0 profits
      val bestP = ref z0
      val bestMask = ref (0w0 : Word64.word)
      val nodes = ref 0
      val stopped = ref false

      fun dfs (i : int, curW : IntInf.int, curP : IntInf.int, mask : Word64.word) : unit =
        if !stopped then ()
        else if !nodes >= nodeBudget then stopped := true
        else if i >= n then
          (nodes := !nodes + 1;
           if IntInf.> (curP, !bestP) then (bestP := curP; bestMask := mask) else ())
        else
          let
            val wi = Vector.sub (weights, i)
            val pi = Vector.sub (profits, i)
          in
            nodes := !nodes + 1;
            if IntInf.<= (IntInf.+ (curW, wi), cap) then
              dfs (i + 1, IntInf.+ (curW, wi), IntInf.+ (curP, pi),
                   Word64.orb (mask, Word64.<< (0w1, Word.fromInt i)))
            else ();
            if not (!stopped) then dfs (i + 1, curW, curP, mask) else ()
          end

      val () = dfs (0, z0, z0, 0w0)
      val sel = Vector.tabulate (n, fn i =>
        Word64.andb (!bestMask, Word64.<< (0w1, Word.fromInt i)) <> 0w0)
      val st = if !stopped then LimitReached else Optimal
      val ub = if !stopped then totalProfit else !bestP
    in
      (st, !bestP, ub, sel, !nodes)
    end

  (* ---- Algorithm 2: 1D Specialized Branch-and-Bound (n <= 64) ---- *)

  fun solveBnB64 (profits : IntInf.int vector, weights : IntInf.int vector,
                  cap : IntInf.int, nodeBudget : int)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val () =
        if n > 64 then
          E.fail (E.UnsupportedAlgo, "BranchAndBound64 supports at most 64 items, got " ^ Int.toString n)
        else ()
      val indexed = List.tabulate (n, fn i => (Vector.sub (profits, i), Vector.sub (weights, i), i))
      val sorted = ListSort.sort (fn ((p1, w1, i1), (p2, w2, i2)) =>
        cmpDensity (p1, w1, i1, p2, w2, i2)) indexed
      val sProf = Vector.fromList (List.map #1 sorted)
      val sWt = Vector.fromList (List.map #2 sorted)
      val origOf = Vector.fromList (List.map #3 sorted)

      val rootUb = dantzig1D (sProf, sWt, n, 0, z0, cap)
      val bestP = ref z0
      val bestMask = ref (0w0 : Word64.word)
      val nodes = ref 0
      val stopped = ref false

      (* Initial greedy incumbent in density order *)
      fun initGreedy (i, remW, curP, mask) =
        if i >= n then (bestP := curP; bestMask := mask)
        else
          let
            val wi = Vector.sub (sWt, i)
            val pi = Vector.sub (sProf, i)
          in
            if IntInf.<= (wi, remW) then
              initGreedy (i + 1, IntInf.- (remW, wi), IntInf.+ (curP, pi),
                          Word64.orb (mask, Word64.<< (0w1, Word.fromInt i)))
            else
              initGreedy (i + 1, remW, curP, mask)
          end
      val () = initGreedy (0, cap, z0, 0w0)

      fun dfs (i : int, curP : IntInf.int, remW : IntInf.int, mask : Word64.word) : unit =
        if !stopped then ()
        else if !nodes >= nodeBudget then stopped := true
        else if i >= n orelse remW = z0 then
          (if IntInf.> (curP, !bestP) then (bestP := curP; bestMask := mask) else ())
        else
          let
            val () = nodes := !nodes + 1
            val ub = dantzig1D (sProf, sWt, n, i, curP, remW)
          in
            if IntInf.<= (ub, !bestP) then ()
            else
              let
                val wi = Vector.sub (sWt, i)
                val pi = Vector.sub (sProf, i)
              in
                if IntInf.<= (wi, remW) then
                  let
                    val nextP = IntInf.+ (curP, pi)
                    val nextMask = Word64.orb (mask, Word64.<< (0w1, Word.fromInt i))
                  in
                    if IntInf.> (nextP, !bestP) then
                      (bestP := nextP; bestMask := nextMask)
                    else ();
                    dfs (i + 1, nextP, IntInf.- (remW, wi), nextMask)
                  end
                else ();
                if not (!stopped) then dfs (i + 1, curP, remW, mask) else ()
              end
          end

      val () =
        if IntInf.< (!bestP, rootUb) then dfs (0, z0, cap, 0w0) else ()

      val selArr = Array.array (n, false)
      val () =
        let
          fun mark i =
            if i >= n then ()
            else
              (if Word64.andb (!bestMask, Word64.<< (0w1, Word.fromInt i)) <> 0w0 then
                 Array.update (selArr, Vector.sub (origOf, i), true)
               else ();
               mark (i + 1))
        in mark 0 end
      val st = if !stopped then LimitReached else Optimal
      val ub = if !stopped then rootUb else !bestP
    in
      (st, !bestP, ub, Array.vector selArr, !nodes)
    end

  (* ---- Algorithm 3: 1D Dynamic Programming O(n C) with 1-bit packed table ---- *)

  fun solveDp (lim : L.t, profits : IntInf.int vector, weights : IntInf.int vector,
               capInf : IntInf.int)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val maxCapInf = ii (#maxCapacityDp lim)
      val () =
        if IntInf.> (capInf, maxCapInf) then
          E.fail (E.LimitExceeded, "knapsack DP capacity " ^ IntInf.toString capInf
                  ^ " exceeds maxCapacityDp " ^ Int.toString (#maxCapacityDp lim))
        else ()
      val cap = IntInf.toInt capInf
      val rowBytes = (cap + 8) div 8
      val totalBytes = IntInf.* (ii n, ii rowBytes)
      val () =
        if IntInf.> (totalBytes, #maxBytes lim) then
          E.fail (E.LimitExceeded, "knapsack DP bit table requires "
                  ^ IntInf.toString totalBytes ^ " bytes, exceeding maxBytes "
                  ^ IntInf.toString (#maxBytes lim))
        else ()
      val dp = Array.array (cap + 1, z0)
      val keepBits = Word8Array.array (n * rowBytes, 0w0)
      fun setBit (i : int, c : int) : unit =
        let
          val idx = i * rowBytes + (c div 8)
          val bit = Word8.<< (0w1, Word.fromInt (c mod 8))
        in
          Word8Array.update (keepBits, idx, Word8.orb (Word8Array.sub (keepBits, idx), bit))
        end
      fun getBit (i : int, c : int) : bool =
        let
          val idx = i * rowBytes + (c div 8)
          val bit = Word8.<< (0w1, Word.fromInt (c mod 8))
        in
          Word8.andb (Word8Array.sub (keepBits, idx), bit) <> 0w0
        end

      val transitions = ref 0
      fun itemLoop i =
        if i >= n then ()
        else
          let
            val wiInf = Vector.sub (weights, i)
            val pi = Vector.sub (profits, i)
          in
            if IntInf.<= (wiInf, capInf) then
              let
                val wi = IntInf.toInt wiInf
                fun capLoop c =
                  if c < wi then ()
                  else
                    let
                      val cand = IntInf.+ (Array.sub (dp, c - wi), pi)
                    in
                      transitions := !transitions + 1;
                      if IntInf.> (cand, Array.sub (dp, c)) then
                        (Array.update (dp, c, cand); setBit (i, c))
                      else ();
                      capLoop (c - 1)
                    end
              in
                capLoop cap
              end
            else ();
            itemLoop (i + 1)
          end
      val () = itemLoop 0

      val optP = Array.sub (dp, cap)
      val selArr = Array.array (n, false)
      fun backtrack (i : int, remC : int) : unit =
        if i < 0 orelse remC <= 0 then ()
        else if getBit (i, remC) then
          let val wi = IntInf.toInt (Vector.sub (weights, i))
          in
            Array.update (selArr, i, true);
            backtrack (i - 1, remC - wi)
          end
        else backtrack (i - 1, remC)
      val () = backtrack (n - 1, cap)
    in
      (Optimal, optP, optP, Array.vector selArr, !transitions)
    end

  (* ---- Algorithm 4: 1D Linear-Space Hirschberg Divide-and-Conquer DP O(C + n) ---- *)

  fun solveDivideAndConquer (lim : L.t, profits : IntInf.int vector, weights : IntInf.int vector,
                             capInf : IntInf.int)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val maxCapInf = ii (#maxCapacityDp lim)
      val () =
        if IntInf.> (capInf, maxCapInf) then
          E.fail (E.LimitExceeded, "knapsack DivideAndConquer capacity "
                  ^ IntInf.toString capInf ^ " exceeds maxCapacityDp "
                  ^ Int.toString (#maxCapacityDp lim))
        else ()
      val cap = IntInf.toInt capInf
      val transitions = ref 0

      fun dpRow (lo : int, hi : int, cMax : int) : IntInf.int array =
        let
          val dp = Array.array (cMax + 1, z0)
          val cMaxInf = ii cMax
          fun itemLoop i =
            if i >= hi then dp
            else
              let
                val wiInf = Vector.sub (weights, i)
                val pi = Vector.sub (profits, i)
              in
                if IntInf.<= (wiInf, cMaxInf) then
                  let
                    val wi = IntInf.toInt wiInf
                    fun capLoop c =
                      if c < wi then ()
                      else
                        let val cand = IntInf.+ (Array.sub (dp, c - wi), pi)
                        in
                          transitions := !transitions + 1;
                          if IntInf.> (cand, Array.sub (dp, c)) then
                            Array.update (dp, c, cand)
                          else ();
                          capLoop (c - 1)
                        end
                  in capLoop cMax end
                else ();
                itemLoop (i + 1)
              end
        in
          itemLoop lo
        end

      val selArr = Array.array (n, false)

      fun solveRange (lo : int, hi : int, cMax : int) : unit =
        if lo >= hi orelse cMax < 0 then ()
        else if hi - lo = 1 then
          let
            val wi = Vector.sub (weights, lo)
            val pi = Vector.sub (profits, lo)
          in
            if IntInf.<= (wi, ii cMax) andalso IntInf.> (pi, z0) then
              Array.update (selArr, lo, true)
            else ()
          end
        else
          let
            val mid = lo + ((hi - lo) div 2)
            (* Compute split in inner block so leftDp/rightDp can be reclaimed before recursing *)
            val bestSplit =
              let
                val leftDp = dpRow (lo, mid, cMax)
                val rightDp = dpRow (mid, hi, cMax)
                fun findBest (c, bestC, bestV) =
                  if c > cMax then bestC
                  else
                    let val v = IntInf.+ (Array.sub (leftDp, c), Array.sub (rightDp, cMax - c))
                    in
                      if IntInf.> (v, bestV) then findBest (c + 1, c, v)
                      else findBest (c + 1, bestC, bestV)
                    end
              in
                findBest (0, 0, IntInf.fromInt ~1)
              end
          in
            solveRange (lo, mid, bestSplit);
            solveRange (mid, hi, cMax - bestSplit)
          end

      val () = solveRange (0, n, cap)
      val selVec = Array.vector selArr
      val optP =
        Vector.foldli (fn (i, taken, acc) =>
          if taken then IntInf.+ (acc, Vector.sub (profits, i)) else acc) z0 selVec
    in
      (Optimal, optP, optP, selVec, !transitions)
    end

  (* ---- Algorithm 5: Multi-Dimensional Exact Branch-and-Bound ---- *)

  fun solveMultiDimBnB (profits : IntInf.int vector,
                        weights : IntInf.int vector vector,
                        capacities : IntInf.int vector,
                        nodeBudget : int)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val d = Vector.length capacities
      val scaleFactor = ii 1000000
      val maxCap = Vector.foldl IntInf.max z1 capacities

      (* Positive integer surrogate multipliers S_r >= 1 yielding a 100% sound exact surrogate bound *)
      val mults =
        Vector.tabulate (d, fn r =>
          let val capR = Vector.sub (capacities, r)
          in
            if capR = z0 then IntInf.* (scaleFactor, ii 100)
            else IntInf.max (z1, IntInf.div (IntInf.* (scaleFactor, maxCap), capR))
          end)
      val surrCap =
        Vector.foldli (fn (r, capR, acc) =>
          IntInf.+ (acc, IntInf.* (Vector.sub (mults, r), capR))) z0 capacities
      val surrWtsOrig =
        Vector.tabulate (n, fn i =>
          Vector.foldli (fn (r, mR, acc) =>
            IntInf.+ (acc, IntInf.* (mR, Vector.sub (Vector.sub (weights, r), i)))) z0 mults)

      (* Branching order: sort items by decreasing profit / surrogate weight *)
      val ordList =
        ListSort.sort (fn (i1, i2) =>
          cmpDensity (Vector.sub (profits, i1), Vector.sub (surrWtsOrig, i1), i1,
                      Vector.sub (profits, i2), Vector.sub (surrWtsOrig, i2), i2))
          (List.tabulate (n, fn i => i))
      val origOf = Vector.fromList ordList
      val sProf = Vector.tabulate (n, fn k => Vector.sub (profits, Vector.sub (origOf, k)))
      val sWts =
        Vector.tabulate (d, fn r =>
          let val row = Vector.sub (weights, r)
          in Vector.tabulate (n, fn k => Vector.sub (row, Vector.sub (origOf, k))) end)
      val sSurrWt = Vector.tabulate (n, fn k => Vector.sub (surrWtsOrig, Vector.sub (origOf, k)))

      (* Per-dimension density-sorted order of item positions 0..n-1 for single-dim Dantzig bounds *)
      val dimOrders =
        Vector.tabulate (d, fn r =>
          let val row = Vector.sub (sWts, r)
          in
            Vector.fromList (
              ListSort.sort (fn (k1, k2) =>
                cmpDensity (Vector.sub (sProf, k1), Vector.sub (row, k1), k1,
                            Vector.sub (sProf, k2), Vector.sub (row, k2), k2))
                (List.tabulate (n, fn k => k)))
          end)

      val remArr = Array.tabulate (d, fn r => Vector.sub (capacities, r))
      val curSel = Array.array (n, false)
      val bestSel = Array.array (n, false)
      val bestP = ref z0
      val nodes = ref 0
      val stopped = ref false

      fun fitsAll (k : int) : bool =
        let
          fun go r =
            if r >= d then true
            else if IntInf.<= (Vector.sub (Vector.sub (sWts, r), k), Array.sub (remArr, r)) then
              go (r + 1)
            else false
        in go 0 end

      (* Initial feasible greedy solution in surrogate order *)
      val () =
        let
          val remCopy = Array.tabulate (d, fn r => Vector.sub (capacities, r))
          fun canFit k =
            let
              fun go r =
                if r >= d then true
                else if IntInf.<= (Vector.sub (Vector.sub (sWts, r), k), Array.sub (remCopy, r)) then
                  go (r + 1)
                else false
            in go 0 end
          fun greedy (k, accP) =
            if k >= n then bestP := accP
            else if canFit k then
              let
                fun subR r =
                  if r >= d then ()
                  else
                    (Array.update (remCopy, r,
                       IntInf.- (Array.sub (remCopy, r), Vector.sub (Vector.sub (sWts, r), k)));
                     subR (r + 1))
              in
                subR 0;
                Array.update (bestSel, k, true);
                greedy (k + 1, IntInf.+ (accP, Vector.sub (sProf, k)))
              end
            else greedy (k + 1, accP)
        in greedy (0, z0) end

      (* Exact upper bound at depth `k`: min of surrogate Dantzig bound and each single-dim Dantzig bound *)
      fun computeUb (k : int, curP : IntInf.int, remSurr : IntInf.int) : IntInf.int =
        let
          val ubSurr = dantzig1D (sProf, sSurrWt, n, k, curP, remSurr)
          fun dimBound (r : int, bestUb : IntInf.int) : IntInf.int =
            if r >= d orelse IntInf.<= (bestUb, !bestP) then bestUb
            else
              let
                val orderR = Vector.sub (dimOrders, r)
                val rowR = Vector.sub (sWts, r)
                val remR = Array.sub (remArr, r)
                fun scan (pos, pAcc, rW) =
                  if pos >= n orelse rW = z0 then pAcc
                  else
                    let val idx = Vector.sub (orderR, pos)
                    in
                      if idx < k then scan (pos + 1, pAcc, rW)
                      else
                        let
                          val wi = Vector.sub (rowR, idx)
                          val pi = Vector.sub (sProf, idx)
                        in
                          if IntInf.<= (wi, rW) then
                            scan (pos + 1, IntInf.+ (pAcc, pi), IntInf.- (rW, wi))
                          else
                            IntInf.+ (pAcc, IntInf.div (IntInf.* (rW, pi), wi))
                        end
                    end
                val ubR = scan (0, curP, remR)
              in
                dimBound (r + 1, IntInf.min (bestUb, ubR))
              end
        in
          dimBound (0, ubSurr)
        end

      val rootUb = computeUb (0, z0, surrCap)

      fun copyBest () =
        let
          fun lp i =
            if i >= n then ()
            else (Array.update (bestSel, i, Array.sub (curSel, i)); lp (i + 1))
        in lp 0 end

      fun dfs (k : int, curP : IntInf.int, remSurr : IntInf.int) : unit =
        if !stopped then ()
        else if !nodes >= nodeBudget then stopped := true
        else if k >= n then
          (if IntInf.> (curP, !bestP) then (bestP := curP; copyBest ()) else ())
        else
          let
            val () = nodes := !nodes + 1
            val ub = computeUb (k, curP, remSurr)
          in
            if IntInf.<= (ub, !bestP) then ()
            else
              let
                val pk = Vector.sub (sProf, k)
                val sk = Vector.sub (sSurrWt, k)
              in
                if fitsAll k then
                  let
                    fun applyDelta sign =
                      let
                        fun lp r =
                          if r >= d then ()
                          else
                            let
                              val w = Vector.sub (Vector.sub (sWts, r), k)
                              val cur = Array.sub (remArr, r)
                            in
                              Array.update (remArr, r,
                                if sign < 0 then IntInf.- (cur, w) else IntInf.+ (cur, w));
                              lp (r + 1)
                            end
                      in lp 0 end
                    val nextP = IntInf.+ (curP, pk)
                  in
                    applyDelta ~1;
                    Array.update (curSel, k, true);
                    if IntInf.> (nextP, !bestP) then (bestP := nextP; copyBest ()) else ();
                    dfs (k + 1, nextP, IntInf.- (remSurr, sk));
                    Array.update (curSel, k, false);
                    applyDelta 1
                  end
                else ();
                if not (!stopped) then dfs (k + 1, curP, remSurr) else ()
              end
          end

      val () =
        if IntInf.< (!bestP, rootUb) then dfs (0, z0, surrCap) else ()

      val outArr = Array.array (n, false)
      val () =
        let
          fun lp k =
            if k >= n then ()
            else
              (if Array.sub (bestSel, k) then Array.update (outArr, Vector.sub (origOf, k), true) else ();
               lp (k + 1))
        in lp 0 end
      val st = if !stopped then LimitReached else Optimal
      val ub = if !stopped then rootUb else !bestP
    in
      (st, !bestP, ub, Array.vector outArr, !nodes)
    end

  (* ---- Algorithm 6a: CP-SAT Backend ---- *)

  fun solveCpSat (lim : L.t, profits : IntInf.int vector,
                  weights : IntInf.int vector vector,
                  capacities : IntInf.int vector)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val d = Vector.length capacities
      val m0 = CpModel.withName ("Knapsack", CpModel.empty ())
      fun addVars (i, m, acc) =
        if i >= n then (Vector.fromList (List.rev acc), m)
        else
          let val (v, m') = CpModel.addBoolVar ("x" ^ Int.toString i) m
          in addVars (i + 1, m', v :: acc) end
      val (vars, m1) = addVars (0, m0, [])
      fun addCons (r, m) =
        if r >= d then m
        else
          let
            val row = Vector.sub (weights, r)
            val capR = Vector.sub (capacities, r)
            fun buildTerms (i, vsAcc, csAcc) =
              if i >= n then (List.rev vsAcc, List.rev csAcc)
              else
                let val w = Vector.sub (row, i)
                in
                  if w = z0 then buildTerms (i + 1, vsAcc, csAcc)
                  else buildTerms (i + 1, Vector.sub (vars, i) :: vsAcc, w :: csAcc)
                end
            val (vs, cs) = buildTerms (0, [], [])
          in
            if List.null vs then addCons (r + 1, m)
            else
              let
                val dom = FdDomain.interval (FdDomain.Finite z0, FdDomain.Finite capR)
                val (_, m') = CpModel.addLinear {vars = vs, coeffs = cs, domain = dom} m
              in addCons (r + 1, m') end
          end
      val m2 = addCons (0, m1)
      val objTerms =
        List.tabulate (n, fn i => (Vector.sub (profits, i), Vector.sub (vars, i)))
      val m3 = CpModel.maximize (objTerms, 0.0) m2
      val cpLim0 = CpSatLimits.default
      val cpLim : CpSatLimits.t = {
        maxVars = Int.max (n + 16, #maxVars cpLim0),
        maxConstraints = Int.max (d + 16, #maxConstraints cpLim0),
        maxBoolLiterals = #maxBoolLiterals cpLim0,
        maxDomainIntervals = #maxDomainIntervals cpLim0,
        maxConflicts = Int.min (#maxConflicts cpLim0, #maxIterations lim),
        maxBranches = Int.min (#maxBranches cpLim0, #maxIterations lim),
        maxLpSolves = #maxLpSolves cpLim0,
        maxPresolvePasses = #maxPresolvePasses cpLim0,
        maxBytes = #maxBytes lim
      }
      val opts : CpSolver.options = {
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
      val resp = CpSolver.solve opts m3
      val solVec = #solution resp
      val sel =
        if Vector.length solVec = n then
          Vector.tabulate (n, fn i => Vector.sub (solVec, Vector.sub (vars, i)) = z1)
        else Vector.tabulate (n, fn _ => false)
      val exactProf =
        Vector.foldli (fn (i, taken, acc) =>
          if taken then IntInf.+ (acc, Vector.sub (profits, i)) else acc) z0 sel
      val st =
        case #status resp of
          CpSolver.Optimal => Optimal
        | CpSolver.Feasible => Feasible
        | _ => LimitReached
      val ub =
        case #status resp of
          CpSolver.Optimal => exactProf
        | _ => Vector.foldl IntInf.+ z0 profits
      val steps = IntInf.toInt (#numBranches (#stats resp)) handle Overflow => #maxIterations lim
    in
      (st, exactProf, ub, sel, steps)
    end

  (* ---- Algorithm 6b: MILP Backend ---- *)

  fun solveMilp (lim : L.t, profits : IntInf.int vector,
                 weights : IntInf.int vector vector,
                 capacities : IntInf.int vector,
                 maxNodes : int)
      : status * IntInf.int * IntInf.int * bool vector * int =
    let
      val n = Vector.length profits
      val d = Vector.length capacities
      val cVec = RealVector.tabulate (n, fn i => infToReal (Vector.sub (profits, i)))
      val trips =
        let
          fun loopR (r, acc) =
            if r >= d then acc
            else
              let
                val row = Vector.sub (weights, r)
                fun loopC (i, a2) =
                  if i >= n then a2
                  else
                    let val w = Vector.sub (row, i)
                    in
                      if w = z0 then loopC (i + 1, a2)
                      else loopC (i + 1, (r, i, infToReal w) :: a2)
                    end
              in loopR (r + 1, loopC (0, acc)) end
        in loopR (0, []) end
      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = d, cols = n, entries = trips}
      val rowLower = RealVector.tabulate (d, fn _ => 0.0)
      val rowUpper = RealVector.tabulate (d, fn r => infToReal (Vector.sub (capacities, r)))
      val colLower = RealVector.tabulate (n, fn _ => 0.0)
      val colUpper = RealVector.tabulate (n, fn _ => 1.0)
      val varKinds = Vector.tabulate (n, fn _ => OptMilp.Binary)
      val prob : OptMilp.problem = {
        sense = OptLp.Maximize,
        c = cVec,
        objOffset = 0.0,
        a = aMat,
        rowLower = rowLower,
        rowUpper = rowUpper,
        colLower = colLower,
        colUpper = colUpper,
        varKinds = varKinds
      }
      val optLim0 = OptLimits.default
      val optLim : OptLimits.t = {
        maxVars = Int.max (n + 16, #maxVars optLim0),
        maxCons = Int.max (d + 16, #maxCons optLim0),
        maxNnz = Int.max (List.length trips + 16, #maxNnz optLim0),
        maxSdpDim = #maxSdpDim optLim0,
        maxIter = #maxIter optLim0,
        maxFuncEvals = #maxFuncEvals optLim0,
        maxBbNodes = Int.max (1, Int.min (maxNodes, #maxIterations lim)),
        maxBytes = #maxBytes lim
      }
      val mOpts : OptMilp.options = {
        branchRule = #branchRule OptMilp.defaultOptions,
        enableCuts = true,
        maxCutRounds = 5,
        enableHeuristics = true,
        tolInt = 1.0e~6,
        tolFeas = 1.0e~7,
        tolGap = 1.0e~9,
        tolAbsGap = 1.0e~7,
        maxNodes = Int.max (1, Int.min (maxNodes, #maxIterations lim)),
        limits = optLim
      }
      val sol = OptMilp.solve mOpts prob
      val xVec = #x sol
      val sel =
        if RealVector.length xVec = n then
          Vector.tabulate (n, fn i => RealVector.sub (xVec, i) >= 0.5)
        else Vector.tabulate (n, fn _ => false)
      val exactProf =
        Vector.foldli (fn (i, taken, acc) =>
          if taken then IntInf.+ (acc, Vector.sub (profits, i)) else acc) z0 sel
      val totalP = Vector.foldl IntInf.+ z0 profits
      val st =
        case #status sol of
          OptLp.Optimal => Optimal
        | OptLp.MaxNodes => LimitReached
        | OptLp.MaxIter => LimitReached
        | _ => Feasible
      val ub =
        case st of
          Optimal => exactProf
        | _ => totalP
    in
      (st, exactProf, ub, sel, #nodesExplored sol)
    end

  (* ---- Reduction and Top-Level Dispatch ---- *)

  fun solve (opts : options) (prob : problem) : solution =
    let
      val lim = #limits opts
      val () = validateProblem lim prob
      val () =
        if #maxNodes opts <= 0 then
          E.fail (E.InvalidConfig, "Knapsack.options.maxNodes must be strictly positive")
        else ()
      val nodeBudget = Int.min (#maxNodes opts, #maxIterations lim)
      val n = Vector.length (#profits prob)
      val d = Vector.length (#capacities prob)
      val alg = #algorithm opts

      fun is1DAlg a =
        case a of
          BruteForce => true
        | BranchAndBound64 => true
        | DynamicProgramming => true
        | DivideAndConquer => true
        | _ => false

      (* Trivial item & capacity reduction *)
      val forcedSel = Array.array (n, false)
      val addProfit = ref z0

      val (activeItems, activeDims) =
        if not (#useReduction opts) then
          (Vector.tabulate (n, fn i => i), Vector.tabulate (d, fn r => r))
        else
          let
            fun classifyItem (i : int, keepAcc : int list) : int list =
              if i >= n then List.rev keepAcc
              else
                let
                  val pi = Vector.sub (#profits prob, i)
                  fun scanDims (r, fits, allZero) =
                    if r >= d then (fits, allZero)
                    else
                      let
                        val w = Vector.sub (Vector.sub (#weights prob, r), i)
                        val c = Vector.sub (#capacities prob, r)
                      in
                        if IntInf.> (w, c) then (false, false)
                        else scanDims (r + 1, fits, allZero andalso w = z0)
                      end
                  val (fits, allZero) = scanDims (0, true, true)
                in
                  if not fits orelse pi = z0 then
                    classifyItem (i + 1, keepAcc)
                  else if allZero then
                    (Array.update (forcedSel, i, true);
                     addProfit := IntInf.+ (!addProfit, pi);
                     classifyItem (i + 1, keepAcc))
                  else
                    classifyItem (i + 1, i :: keepAcc)
                end
            val remItems = classifyItem (0, [])
            fun filterDims (r : int, acc : int list) : int list =
              if r >= d then List.rev acc
              else
                let
                  val row = Vector.sub (#weights prob, r)
                  val capR = Vector.sub (#capacities prob, r)
                  val sumW = List.foldl (fn (i, a) => IntInf.+ (a, Vector.sub (row, i))) z0 remItems
                in
                  if IntInf.<= (sumW, capR) then filterDims (r + 1, acc)
                  else filterDims (r + 1, r :: acc)
                end
            val remDims = filterDims (0, [])
          in
            (Vector.fromList remItems, Vector.fromList remDims)
          end

      val nRed = Vector.length activeItems
      val dRed = Vector.length activeDims

      fun buildSolution (st : status, pRed : IntInf.int, ubRed : IntInf.int,
                         selRed : bool vector, algUsed : algorithm, nodes : int) : solution =
        let
          val () =
            Vector.appi (fn (k, taken) =>
              if taken then Array.update (forcedSel, Vector.sub (activeItems, k), true) else ())
              selRed
          val fullSel = Array.vector forcedSel
          val selItems =
            let
              fun collect (i, acc) =
                if i < 0 then acc
                else if Vector.sub (fullSel, i) then collect (i - 1, i :: acc)
                else collect (i - 1, acc)
            in collect (n - 1, []) end
          val totP = IntInf.+ (!addProfit, pRed)
          val totUb = IntInf.+ (!addProfit, ubRed)
        in
          {status = st,
           profit = totP,
           upperBound = totUb,
           selected = fullSel,
           selectedItems = selItems,
           algorithmUsed = algUsed,
           nodesExplored = nodes}
        end
    in
      (* Enforce 1D algorithm restriction on multi-dim problems *)
      if is1DAlg alg andalso d > 1 andalso dRed > 1 then
        E.fail (E.UnsupportedAlgo, algorithmToString alg
                ^ " supports only 1-dimensional knapsack problems, got "
                ^ Int.toString d ^ " dimensions")
      else if nRed = 0 then
        let val chosenAlg = if alg = Auto then BranchAndBound64 else alg
        in buildSolution (Optimal, z0, z0, Vector.fromList [], chosenAlg, 0) end
      else if dRed = 0 then
        (* All remaining items fit unconditionally! *)
        let
          val pAll = Vector.foldl (fn (i, a) => IntInf.+ (a, Vector.sub (#profits prob, i))) z0 activeItems
          val allTrue = Vector.tabulate (nRed, fn _ => true)
          val chosenAlg = if alg = Auto then BranchAndBound64 else alg
        in
          buildSolution (Optimal, pAll, pAll, allTrue, chosenAlg, 0)
        end
      else
        let
          val redProf = Vector.tabulate (nRed, fn k => Vector.sub (#profits prob, Vector.sub (activeItems, k)))
          val redWts =
            Vector.tabulate (dRed, fn dr =>
              let val origRow = Vector.sub (#weights prob, Vector.sub (activeDims, dr))
              in Vector.tabulate (nRed, fn k => Vector.sub (origRow, Vector.sub (activeItems, k))) end)
          val redCaps = Vector.tabulate (dRed, fn dr => Vector.sub (#capacities prob, Vector.sub (activeDims, dr)))

          val chosenAlg =
            case alg of
              Auto =>
                if dRed = 1 then
                  let val c0 = Vector.sub (redCaps, 0)
                  in
                    if nRed <= 15 then BruteForce
                    else if nRed <= 64 then BranchAndBound64
                    else if IntInf.<= (c0, ii (Int.min (#maxCapacityDp lim, 4096))) then DivideAndConquer
                    else MultiDimBranchAndBound
                  end
                else if nRed <= 40 then MultiDimBranchAndBound
                else CpSat
            | a => a

          val (st, pR, ubR, selR, nodes) =
            case chosenAlg of
              BruteForce => solveBruteForce (redProf, Vector.sub (redWts, 0), Vector.sub (redCaps, 0), nodeBudget)
            | BranchAndBound64 => solveBnB64 (redProf, Vector.sub (redWts, 0), Vector.sub (redCaps, 0), nodeBudget)
            | DynamicProgramming => solveDp (lim, redProf, Vector.sub (redWts, 0), Vector.sub (redCaps, 0))
            | DivideAndConquer => solveDivideAndConquer (lim, redProf, Vector.sub (redWts, 0), Vector.sub (redCaps, 0))
            | MultiDimBranchAndBound => solveMultiDimBnB (redProf, redWts, redCaps, nodeBudget)
            | CpSat => solveCpSat (lim, redProf, redWts, redCaps)
            | Milp => solveMilp (lim, redProf, redWts, redCaps, nodeBudget)
            | Auto => solveMultiDimBnB (redProf, redWts, redCaps, nodeBudget)
        in
          buildSolution (st, pR, ubR, selR, chosenAlg, nodes)
        end
    end
end
