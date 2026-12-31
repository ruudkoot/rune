(* CP-SAT presolve, probing, nauty symmetry breaking, and exact postsolve.

   Implements: CP_PRESOLVE *)
structure CpPresolve :> CP_PRESOLVE =
struct
  structure M = CpModel
  structure E = CpSatError
  structure L = CpSatLimits

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1
  val two : IntInf.int = IntInf.fromInt 2
  val boolDom : FdDomain.t = FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite one)

  type options = {
    enableAffine : bool,
    enableTwoSat : bool,
    enableDomination : bool,
    enableProbing : bool,
    enableSymmetry : bool,
    keepAllSolutions : bool,
    maxPasses : int,
    limits : CpSatLimits.t
  }

  val defaultOptions : options = {
    enableAffine = true,
    enableTwoSat = true,
    enableDomination = true,
    enableProbing = true,
    enableSymmetry = true,
    keepAllSolutions = false,
    maxPasses = 16,
    limits = L.default
  }

  datatype post_var =
      PostKeep of int
    | PostFix of IntInf.int
    | PostAffine of {repNew : int, coeff : IntInf.int, offset : IntInf.int}

  type postsolve_stack = {
    origVars : int,
    presolvedVars : int,
    mapping : post_var vector
  }

  type stats = {
    passes : int,
    fixedVars : int,
    substitutedVars : int,
    eliminatedVars : int,
    removedConstraints : int,
    probedTightenings : int,
    symmetryGenerators : int,
    symmetryOrbitopes : int,
    symmetryClausesAdded : int
  }

  datatype status =
      Reduced
    | TrivialInfeasible of string

  type result = {
    status : status,
    model : CpModel.t,
    postsolve : postsolve_stack,
    symmetry : CpModel.symmetry_info option,
    stats : stats
  }

  fun intInfToReal (n : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf n)

  fun boundFinite (b : FdDomain.bound) : IntInf.int =
    case b of
      FdDomain.Finite x => x
    | _ => zero

  fun boundSub (FdDomain.Finite a, b : IntInf.int) = FdDomain.Finite (IntInf.- (a, b))
    | boundSub (b, _) = b

  fun postsolve ({origVars = _, presolvedVars, mapping} : postsolve_stack,
                 sol : IntInf.int vector) : IntInf.int vector =
    if Vector.length sol <> presolvedVars then
      E.fail (E.InvalidModel,
        "postsolve solution length " ^ Int.toString (Vector.length sol)
        ^ " does not match presolved variable count " ^ Int.toString presolvedVars)
    else
      Vector.map (fn pv =>
        case pv of
          PostKeep j => Vector.sub (sol, j)
        | PostFix c => c
        | PostAffine {repNew, coeff, offset} =>
            IntInf.+ (IntInf.* (coeff, Vector.sub (sol, repNew)), offset)) mapping

  (* ---- Expression and Constraint Rewriting Helpers ---- *)

  fun resolveLit (rel : AffineRelation.t, doms : FdDomain.t array, l : M.lit)
      : (bool option * M.lit) =
    let
      val v = M.litVar l
      val pos = M.litIsPositive l
      val {representative = rep, coeff, offset} = AffineRelation.get (v, rel)
      val d = Array.sub (doms, rep)
    in
      case FdDomain.isSingleton d of
        SOME valRep =>
          let val vv = IntInf.+ (IntInf.* (coeff, valRep), offset)
          in (SOME (if pos then vv = one else vv = zero), l) end
      | NONE =>
          if coeff = one andalso offset = zero then
            (NONE, if pos then rep else M.notLit rep)
          else if coeff = negOne andalso offset = one then
            (NONE, if pos then M.notLit rep else rep)
          else
            (NONE, l)
    end

  fun rewriteLinearTerms (rel : AffineRelation.t, doms : FdDomain.t array,
                          vars : M.var_id vector, coeffs : IntInf.int vector,
                          initOffset : IntInf.int)
      : M.var_id vector * IntInf.int vector * IntInf.int =
    let
      val n = Vector.length vars
      fun go (i, accMap, off) =
        if i >= n then (accMap, off)
        else
          let
            val r = Vector.sub (vars, i)
            val c0 = Vector.sub (coeffs, i)
          in
            if c0 = zero then go (i + 1, accMap, off)
            else
              let
                val v = M.litVar r
                val c = if r >= 0 then c0 else IntInf.~ c0
                val {representative = rep, coeff = ca, offset = oa} = AffineRelation.get (v, rel)
                val cEff = IntInf.* (c, ca)
                val off1 = IntInf.+ (off, IntInf.* (c, oa))
              in
                case FdDomain.isSingleton (Array.sub (doms, rep)) of
                  SOME k => go (i + 1, accMap, IntInf.+ (off1, IntInf.* (cEff, k)))
                | NONE =>
                    let
                      val prev = Option.getOpt (IntMap.find (accMap, rep), zero)
                      val nxt = IntInf.+ (prev, cEff)
                      val accMap' =
                        if nxt = zero then IntMap.remove (accMap, rep)
                        else IntMap.insert (accMap, rep, nxt)
                    in
                      go (i + 1, accMap', off1)
                    end
              end
          end
      val (m, off) = go (0, IntMap.empty, initOffset)
      val pairs = IntMap.toList m
    in
      (Vector.fromList (List.map #1 pairs),
       Vector.fromList (List.map #2 pairs),
       off)
    end

  fun rewriteExpr (rel : AffineRelation.t, doms : FdDomain.t array, e : M.linear_expr)
      : M.linear_expr =
    let
      val (vs, cs, off) = rewriteLinearTerms (rel, doms, #vars e, #coeffs e, #offset e)
    in
      {vars = vs, coeffs = cs, offset = off}
    end

  fun exprDomain (doms : FdDomain.t array, e : M.linear_expr) : FdDomain.t =
    let
      val n = Vector.length (#vars e)
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val r = Vector.sub (#vars e, i)
            val c0 = Vector.sub (#coeffs e, i)
            val v = M.litVar r
            val c = if r >= 0 then c0 else IntInf.~ c0
            val termDom = FdDomain.scale (c, Array.sub (doms, v))
          in
            go (i + 1, FdDomain.add (acc, termDom))
          end
    in
      go (0, FdDomain.singleton (#offset e))
    end

  fun exprSingleVar (e : M.linear_expr) : (int * IntInf.int * IntInf.int) option =
    if Vector.length (#vars e) = 1 then
      let
        val r = Vector.sub (#vars e, 0)
        val c0 = Vector.sub (#coeffs e, 0)
        val c = if r >= 0 then c0 else IntInf.~ c0
      in
        if c = zero then NONE else SOME (M.litVar r, c, #offset e)
      end
    else NONE

  fun ceilDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    (* Exact ceil(a / b) for b > 0. *)
    IntInf.~ (IntInf.div (IntInf.~ a, b))

  (* ---- Symmetry Detection via GraphIso.canonicalNauty ---- *)

  fun domKey (d : FdDomain.t) : string = FdDomain.toString d

  fun exprKey (e : M.linear_expr) : string =
    let
      val n = Vector.length (#vars e)
      fun termStr i =
        IntInf.toString (Vector.sub (#coeffs e, i)) ^ "*" ^ Int.toString (Vector.sub (#vars e, i))
      val terms = List.tabulate (n, termStr)
    in
      String.concatWith "+" terms ^ "@" ^ IntInf.toString (#offset e)
    end

  fun litsKey (ls : M.lit vector) : string =
    String.concatWith "," (List.map Int.toString (Vector.foldr (op ::) [] ls))

  fun permApplyVar (perm : int vector, r : M.var_id) : M.var_id =
    let
      val v = M.litVar r
      val v' = Vector.sub (perm, v)
    in
      if r >= 0 then v' else M.notLit v'
    end

  fun canonExprUnderPerm (perm : int vector, e : M.linear_expr) : string =
    let
      val n = Vector.length (#vars e)
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val r = Vector.sub (#vars e, i)
            val c0 = Vector.sub (#coeffs e, i)
            val v' = Vector.sub (perm, M.litVar r)
            val c = if r >= 0 then c0 else IntInf.~ c0
            val prev = Option.getOpt (IntMap.find (acc, v'), zero)
            val nxt = IntInf.+ (prev, c)
          in
            go (i + 1, if nxt = zero then IntMap.remove (acc, v') else IntMap.insert (acc, v', nxt))
          end
      val m = go (0, IntMap.empty)
      val terms = List.map (fn (v, c) => Int.toString v ^ ":" ^ IntInf.toString c) (IntMap.toList m)
    in
      String.concatWith "," terms ^ "|" ^ IntInf.toString (#offset e)
    end

  fun canonSortedLits (perm : int vector, ls : M.lit vector) : string =
    let
      val mapped = Vector.foldr (fn (l, acc) => permApplyVar (perm, l) :: acc) [] ls
      val sorted = ListSort.sort Int.compare mapped
    in
      String.concatWith "," (List.map Int.toString sorted)
    end

  fun canonConstraintUnderPerm (perm : int vector, spec : M.constraint_spec) : string =
    let
      val enf = canonSortedLits (perm, #enforcementLiterals spec)
      val body =
        case #kind spec of
          M.BoolOr ls => "OR:" ^ canonSortedLits (perm, ls)
        | M.BoolAnd ls => "AND:" ^ canonSortedLits (perm, ls)
        | M.AtMostOne ls => "AMO:" ^ canonSortedLits (perm, ls)
        | M.ExactlyOne ls => "EO:" ^ canonSortedLits (perm, ls)
        | M.BoolXor ls => "XOR:" ^ canonSortedLits (perm, ls)
        | M.Linear {vars, coeffs, domain} =>
            "LIN:" ^ canonExprUnderPerm (perm, {vars = vars, coeffs = coeffs, offset = zero})
            ^ ":" ^ domKey domain
        | M.IntProd {target, exprs} =>
            let
              val es = ListSort.sort String.compare
                (Vector.foldr (fn (e, acc) => canonExprUnderPerm (perm, e) :: acc) [] exprs)
            in "PROD:" ^ canonExprUnderPerm (perm, target) ^ ":" ^ String.concatWith ";" es end
        | M.IntDiv {target, exprs} =>
            "DIV:" ^ canonExprUnderPerm (perm, target) ^ ":"
            ^ String.concatWith ";" (Vector.foldr (fn (e, acc) => canonExprUnderPerm (perm, e) :: acc) [] exprs)
        | M.IntMod {target, exprs} =>
            "MOD:" ^ canonExprUnderPerm (perm, target) ^ ":"
            ^ String.concatWith ";" (Vector.foldr (fn (e, acc) => canonExprUnderPerm (perm, e) :: acc) [] exprs)
        | M.LinMax {target, exprs} =>
            let
              val es = ListSort.sort String.compare
                (Vector.foldr (fn (e, acc) => canonExprUnderPerm (perm, e) :: acc) [] exprs)
            in "MAX:" ^ canonExprUnderPerm (perm, target) ^ ":" ^ String.concatWith ";" es end
        | M.AllDiff exprs =>
            let
              val es = ListSort.sort String.compare
                (Vector.foldr (fn (e, acc) => canonExprUnderPerm (perm, e) :: acc) [] exprs)
            in "AD:" ^ String.concatWith ";" es end
        | M.Element {index, target, exprs} =>
            "EL:" ^ canonExprUnderPerm (perm, index) ^ ":" ^ canonExprUnderPerm (perm, target) ^ ":"
            ^ String.concatWith ";" (Vector.foldr (fn (e, acc) => canonExprUnderPerm (perm, e) :: acc) [] exprs)
        | M.Interval {start, endExpr, size} =>
            "IV:" ^ canonExprUnderPerm (perm, start) ^ ":" ^ canonExprUnderPerm (perm, size) ^ ":" ^ canonExprUnderPerm (perm, endExpr)
        | M.NoOverlap ivs => "NO:" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] ivs)
        | M.NoOverlap2D {xIntervals, yIntervals} =>
            "NO2:" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] xIntervals)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] yIntervals)
        | M.Cumulative {capacity, intervals, demands} =>
            "CUM:" ^ canonExprUnderPerm (perm, capacity) ^ ":"
            ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] intervals)
            ^ "|" ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] demands)
        | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
            "RES:" ^ IntInf.toString minLevel ^ ":" ^ IntInf.toString maxLevel ^ ":"
            ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] timeExprs)
            ^ "|" ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] levelChanges)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (l, a) => Int.toString (permApplyVar (perm, l)) :: a) [] activeLiterals)
        | M.Circuit {tails, heads, literals} =>
            "CIR:" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] tails)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] heads)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (l, a) => Int.toString (permApplyVar (perm, l)) :: a) [] literals)
        | M.Routes {tails, heads, literals, ...} =>
            "RTE:" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] tails)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] heads)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (l, a) => Int.toString (permApplyVar (perm, l)) :: a) [] literals)
        | M.Table {exprs, values, negated} =>
            "TBL:" ^ (if negated then "1:" else "0:")
            ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] exprs)
            ^ "|" ^ String.concatWith "," (Vector.foldr (fn (v, a) => IntInf.toString v :: a) [] values)
        | M.Inverse {direct, inverse} =>
            "INV:" ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] direct)
            ^ "|" ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] inverse)
        | M.Automaton {startingState, finalStates, exprs, ...} =>
            "AUT:" ^ IntInf.toString startingState ^ ":"
            ^ String.concatWith "," (Vector.foldr (fn (v, a) => IntInf.toString v :: a) [] finalStates)
            ^ "|" ^ String.concatWith ";" (Vector.foldr (fn (e, a) => canonExprUnderPerm (perm, e) :: a) [] exprs)
        | M.Dummy vs => "DUM:" ^ canonSortedLits (perm, vs)
    in
      enf ^ "=>" ^ body
    end

  fun verifyVarPerm (view : M.model_view, origConKeys : string list,
                     origObjKey : string, origAssumpKey : string,
                     perm : int vector) : bool =
    let
      val vars = #variables view
      val nv = Vector.length vars
      (* Check perm is a bijection on 0..nv-1 preserving domains *)
      fun checkDoms i =
        if i >= nv then true
        else
          let val j = Vector.sub (perm, i)
          in
            j >= 0 andalso j < nv
            andalso FdDomain.equal (#domain (Vector.sub (vars, i)),
                                    #domain (Vector.sub (vars, j)))
            andalso checkDoms (i + 1)
          end
      fun objKey p =
        case #objective view of
          M.NoObjective => ""
        | M.IntObjective {vars = vs, coeffs = cs, ...} =>
            canonExprUnderPerm (p, {vars = vs, coeffs = cs, offset = zero})
        | M.FloatObjective {vars = vs, coeffs = cs, ...} =>
            let
              val k = Vector.length vs
              fun go (i, acc) =
                if i >= k then acc
                else
                  let
                    val r = Vector.sub (vs, i)
                    val c0 = Vector.sub (cs, i)
                    val v' = Vector.sub (p, M.litVar r)
                    val c = if r >= 0 then c0 else ~c0
                    val prev = Option.getOpt (IntMap.find (acc, v'), 0.0)
                  in go (i + 1, IntMap.insert (acc, v', prev + c)) end
              val m = go (0, IntMap.empty)
            in
              String.concatWith ","
                (List.map (fn (v, c) => Int.toString v ^ ":" ^ Real.toString c) (IntMap.toList m))
            end
    in
      if not (checkDoms 0) then false
      else if objKey perm <> origObjKey then false
      else if canonSortedLits (perm, #assumptions view) <> origAssumpKey then false
      else
        let
          val mappedCons =
            ListSort.sort String.compare
              (Vector.foldr (fn (c, acc) => canonConstraintUnderPerm (perm, c) :: acc)
                            [] (#constraints view))
        in
          mappedCons = origConKeys
        end
    end

  fun permToSparse (perm : int vector) : M.sparse_permutation =
    let
      val n = Vector.length perm
      val visited = Array.array (n, false)
      val supRev = ref ([] : int list)
      val szRev = ref ([] : int list)
      fun walkCycle (u, acc) =
        if Array.sub (visited, u) then List.rev acc
        else (Array.update (visited, u, true); walkCycle (Vector.sub (perm, u), u :: acc))
      fun loop i =
        if i >= n then ()
        else
          (if not (Array.sub (visited, i)) then
             let val cyc = walkCycle (i, [])
             in
               if List.length cyc >= 2 then
                 (szRev := List.length cyc :: !szRev;
                  List.app (fn x => supRev := x :: !supRev) cyc)
               else ()
             end
           else ();
           loop (i + 1))
      val () = loop 0
    in
      {support = Vector.fromList (List.rev (!supRev)),
       cycleSizes = Vector.fromList (List.rev (!szRev))}
    end

  fun isInvolution (perm : int vector) : bool =
    let
      val n = Vector.length perm
      fun go i =
        if i >= n then true
        else Vector.sub (perm, Vector.sub (perm, i)) = i andalso go (i + 1)
    in go 0 end

  fun involutionPairs (perm : int vector) : (int * int) list =
    let
      val n = Vector.length perm
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          let val j = Vector.sub (perm, i)
          in
            if j > i then go (i + 1, (i, j) :: acc)
            else go (i + 1, acc)
          end
    in go (0, []) end

  fun detectOrbitopes (vars : M.int_var vector, perms : int vector list) : M.dense_matrix vector =
    let
      fun isBoolVar v = FdDomain.subset (#domain (Vector.sub (vars, v)), boolDom)
      (* Extract column-swap involutions on equal-sized disjoint Boolean pairs *)
      val swaps =
        List.mapPartial (fn p =>
          if not (isInvolution p) then NONE
          else
            let val ps = involutionPairs p
            in
              if List.length ps >= 2
                 andalso List.all (fn (a, b) => isBoolVar a andalso isBoolVar b) ps
              then SOME ps
              else NONE
            end) perms
      (* Group swaps by row count and chain columns (colA <-> colB) *)
      fun firstCol ps = List.map #1 ps
      fun secondCol ps = List.map #2 ps
      fun colKey col = String.concatWith "," (List.map Int.toString col)
      val byRows =
        List.foldl (fn (ps, acc) =>
          let
            val r = List.length ps
            val prev = Option.getOpt (IntMap.find (acc, r), [])
          in IntMap.insert (acc, r, ps :: prev) end) IntMap.empty swaps
      val matsRev = ref ([] : M.dense_matrix list)
      fun processRowGroup (r, groupSwaps) =
        let
          (* Build adjacency of column vectors swapped by generators *)
          val colMap = ref (StringMap.empty : int list StringMap.map)
          val adj = ref (StringMap.empty : string list StringMap.map)
          fun addEdge (c1, c2) =
            let
              val k1 = colKey c1
              val k2 = colKey c2
              val () = colMap := StringMap.insert (!colMap, k1, c1)
              val () = colMap := StringMap.insert (!colMap, k2, c2)
              fun push (k, nb) =
                let val prev = Option.getOpt (StringMap.find (!adj, k), [])
                in
                  if List.exists (fn x => x = nb) prev then ()
                  else adj := StringMap.insert (!adj, k, nb :: prev)
                end
            in
              push (k1, k2); push (k2, k1)
            end
          val () = List.app (fn ps => addEdge (firstCol ps, secondCol ps)) groupSwaps
          val visited = ref StringSet.empty
          fun bfs (q, acc) =
            case q of
              [] => List.rev acc
            | k :: rest =>
                if StringSet.member (!visited, k) then bfs (rest, acc)
                else
                  let
                    val () = visited := StringSet.add (!visited, k)
                    val nbs = Option.getOpt (StringMap.find (!adj, k), [])
                  in
                    bfs (rest @ nbs, k :: acc)
                  end
          fun checkDisjoint (cols : int list list) : bool =
            let
              fun go ([], _) = true
                | go (c :: cs, seen) =
                    let
                      fun addAll ([], s) = SOME s
                        | addAll (v :: vs, s) =
                            if IntSet.member (s, v) then NONE
                            else addAll (vs, IntSet.add (s, v))
                    in
                      case addAll (c, seen) of
                        NONE => false
                      | SOME s' => go (cs, s')
                    end
            in go (cols, IntSet.empty) end
        in
          StringMap.appi (fn (k, _) =>
            if StringSet.member (!visited, k) then ()
            else
              let
                val compKeys = bfs ([k], [])
                val cols = List.map (fn ck => StringMap.lookup (!colMap, ck)) compKeys
                val sortedCols =
                  ListSort.sort (fn (c1, c2) => Int.compare (hd c1, hd c2)) cols
                val kCols = List.length sortedCols
              in
                if kCols >= 2 andalso checkDisjoint sortedCols then
                  let
                    val colVecs = Vector.fromList (List.map Vector.fromList sortedCols)
                    val entries =
                      Vector.tabulate (r * kCols, fn idx =>
                        let
                          val row = idx div kCols
                          val col = idx mod kCols
                        in
                          Vector.sub (Vector.sub (colVecs, col), row)
                        end)
                  in
                    matsRev := {numRows = r, numCols = kCols, entries = entries} :: !matsRev
                  end
                else ()
              end) (!colMap)
        end
      val () = IntMap.appi processRowGroup byRows
    in
      Vector.fromList (List.rev (!matsRev))
    end

  fun detectSymmetryWithPerms (lim : L.t, m : M.t) : M.symmetry_info * int vector list =
    let
      val () = L.validate lim
      val view = M.inspect m
      val vars = #variables view
      val cons = #constraints view
      val nv = Vector.length vars
      val nc = Vector.length cons
      val emptySym : M.symmetry_info =
        {permutations = Vector.fromList [], orbitopes = Vector.fromList []}
      val maxGraphNodes = Int.min (400, #maxNodes GraphLimits.strict)
    in
      if nv <= 1 orelse nc = 0 orelse nv + nc > maxGraphNodes then
        (emptySym, [])
      else
        let
          (* Pre-compute per-variable objective & assumption tags *)
          val objTagArr = Array.array (nv, "")
          val () =
            case #objective view of
              M.NoObjective => ()
            | M.IntObjective {vars = ovs, coeffs = ocs, ...} =>
                let
                  val acc = Array.array (nv, zero)
                  val k = Vector.length ovs
                  fun go i =
                    if i >= k then ()
                    else
                      let
                        val r = Vector.sub (ovs, i)
                        val c = Vector.sub (ocs, i)
                        val v = M.litVar r
                        val eff = if r >= 0 then c else IntInf.~ c
                      in
                        Array.update (acc, v, IntInf.+ (Array.sub (acc, v), eff));
                        go (i + 1)
                      end
                  val () = go 0
                  fun fill i =
                    if i >= nv then ()
                    else (Array.update (objTagArr, i, IntInf.toString (Array.sub (acc, i))); fill (i + 1))
                in fill 0 end
            | M.FloatObjective {vars = ovs, coeffs = ocs, ...} =>
                let
                  val acc = Array.array (nv, 0.0)
                  val k = Vector.length ovs
                  fun go i =
                    if i >= k then ()
                    else
                      let
                        val r = Vector.sub (ovs, i)
                        val c = Vector.sub (ocs, i)
                        val v = M.litVar r
                        val eff = if r >= 0 then c else ~c
                      in
                        Array.update (acc, v, Array.sub (acc, v) + eff);
                        go (i + 1)
                      end
                  val () = go 0
                  fun fill i =
                    if i >= nv then ()
                    else (Array.update (objTagArr, i, Real.toString (Array.sub (acc, i))); fill (i + 1))
                in fill 0 end

          val assumpTagArr = Array.array (nv, 0)
          val () = Vector.app (fn l =>
            let val v = M.litVar l
            in if v >= 0 andalso v < nv then
                 Array.update (assumpTagArr, v, if l >= 0 then 1 else ~1)
               else () end) (#assumptions view)

          (* Color interner *)
          val colorMap = ref (StringMap.empty : int StringMap.map)
          val nextColor = ref 0
          fun internColor (s : string) : int =
            case StringMap.find (!colorMap, s) of
              SOME c => c
            | NONE =>
                let val c = !nextColor
                in nextColor := c + 1; colorMap := StringMap.insert (!colorMap, s, c); c end

          val nodeColors = DynArray.new (nv + nc * 2, 0)
          val edgesRev = ref ([] : (int * int) list)
          val aborted = ref false

          fun addNode (colStr : string) : int =
            let val id = DynArray.length nodeColors
            in
              if id >= maxGraphNodes then (aborted := true; 0)
              else (DynArray.push (nodeColors, internColor colStr); id)
            end

          fun addEdge (u : int, v : int) : unit =
            if u = v orelse !aborted then ()
            else
              let val pair = if u < v then (u, v) else (v, u)
              in edgesRev := pair :: !edgesRev end

          (* 0..nv-1: variable nodes *)
          val () =
            let
              fun go i =
                if i >= nv then ()
                else
                  let
                    val d = #domain (Vector.sub (vars, i))
                    val cStr = "V:" ^ domKey d ^ ":" ^ Array.sub (objTagArr, i)
                               ^ ":" ^ Int.toString (Array.sub (assumpTagArr, i))
                    val _ = addNode cStr
                  in go (i + 1) end
            in go 0 end

          fun attachLit (cNode : int, prefix : string, l : M.lit) : unit =
            if !aborted then ()
            else
              let val v = M.litVar l
              in
                if v < 0 orelse v >= nv then ()
                else if prefix = "" andalso l >= 0 then
                  addEdge (v, cNode)
                else
                  let
                    val g = addNode ("G:" ^ prefix ^ (if l >= 0 then "+" else "-"))
                  in
                    addEdge (v, g); addEdge (g, cNode)
                  end
              end

          fun attachLinearExpr (cNode : int, prefix : string, e : M.linear_expr) : unit =
            if !aborted then ()
            else
              let
                val k = Vector.length (#vars e)
                val eNode =
                  if prefix = "" andalso #offset e = zero then cNode
                  else
                    let val en = addNode ("E:" ^ prefix ^ ":" ^ IntInf.toString (#offset e))
                    in addEdge (en, cNode); en end
                fun go i =
                  if i >= k orelse !aborted then ()
                  else
                    let
                      val r = Vector.sub (#vars e, i)
                      val c0 = Vector.sub (#coeffs e, i)
                      val v = M.litVar r
                      val c = if r >= 0 then c0 else IntInf.~ c0
                    in
                      if v < 0 orelse v >= nv orelse c = zero then go (i + 1)
                      else if c = one then (addEdge (v, eNode); go (i + 1))
                      else
                        let val g = addNode ("G:C:" ^ IntInf.toString c)
                        in addEdge (v, g); addEdge (g, eNode); go (i + 1) end
                    end
              in go 0 end

          (* Constraint nodes *)
          val () =
            Vector.appi (fn (_, spec) =>
              if !aborted then ()
              else
                let
                  val enfs = #enforcementLiterals spec
                  fun mkCNode tag =
                    let
                      val cn = addNode ("C:" ^ tag ^ ":E" ^ Int.toString (Vector.length enfs))
                      val () = Vector.app (fn l => attachLit (cn, "ENF", l)) enfs
                    in cn end
                in
                  case #kind spec of
                    M.BoolOr ls =>
                      let val cn = mkCNode "OR"
                      in Vector.app (fn l => attachLit (cn, "", l)) ls end
                  | M.BoolAnd ls =>
                      let val cn = mkCNode "AND"
                      in Vector.app (fn l => attachLit (cn, "", l)) ls end
                  | M.AtMostOne ls =>
                      let val cn = mkCNode "AMO"
                      in Vector.app (fn l => attachLit (cn, "", l)) ls end
                  | M.ExactlyOne ls =>
                      let val cn = mkCNode "EO"
                      in Vector.app (fn l => attachLit (cn, "", l)) ls end
                  | M.BoolXor ls =>
                      let val cn = mkCNode "XOR"
                      in Vector.app (fn l => attachLit (cn, "", l)) ls end
                  | M.Linear {vars = vs, coeffs = cs, domain} =>
                      let val cn = mkCNode ("LIN:" ^ domKey domain)
                      in attachLinearExpr (cn, "", {vars = vs, coeffs = cs, offset = zero}) end
                  | M.IntProd {target, exprs} =>
                      let val cn = mkCNode "PROD"
                      in
                        attachLinearExpr (cn, "T", target);
                        Vector.app (fn e => attachLinearExpr (cn, "A", e)) exprs
                      end
                  | M.IntDiv {target, exprs} =>
                      let val cn = mkCNode "DIV"
                      in
                        attachLinearExpr (cn, "T", target);
                        Vector.appi (fn (p, e) => attachLinearExpr (cn, "P" ^ Int.toString p, e)) exprs
                      end
                  | M.IntMod {target, exprs} =>
                      let val cn = mkCNode "MOD"
                      in
                        attachLinearExpr (cn, "T", target);
                        Vector.appi (fn (p, e) => attachLinearExpr (cn, "P" ^ Int.toString p, e)) exprs
                      end
                  | M.LinMax {target, exprs} =>
                      let val cn = mkCNode "MAX"
                      in
                        attachLinearExpr (cn, "T", target);
                        Vector.app (fn e => attachLinearExpr (cn, "A", e)) exprs
                      end
                  | M.AllDiff exprs =>
                      let val cn = mkCNode "AD"
                      in Vector.app (fn e => attachLinearExpr (cn, "A", e)) exprs end
                  | _ =>
                      (* Conservative: disable symmetry detection on complex scheduling/routing globals in P2 *)
                      aborted := true
                end) cons
        in
          if !aborted then (emptySym, [])
          else
            let
              val totalNodes = DynArray.length nodeColors
              fun cmpEdge ((a1, b1), (a2, b2)) =
                case Int.compare (a1, a2) of
                  EQUAL => Int.compare (b1, b2)
                | ord => ord
              val uniqEdges = ListSort.sortUnique cmpEdge (!edgesRev)
              val g =
                GraphCsr.fromEdgesUnweighted {
                  direction = GraphCsr.Undirected,
                  nodeCount = totalNodes,
                  edges = uniqEdges
                }
              val gLim : GraphLimits.limits = {
                maxNodes = #maxNodes GraphLimits.strict,
                maxEdges = #maxEdges GraphLimits.strict,
                maxCrossings = #maxCrossings GraphLimits.strict,
                maxIsoStates = Int.min (2000, #maxIsoStates GraphLimits.strict),
                exactBudget = #exactBudget GraphLimits.strict
              }
              val nautyResOpt =
                SOME (GraphIso.canonicalNauty
                        {limits = gLim, nodeColors = SOME (DynArray.toVector nodeColors)}
                        (GraphCsr.fullView g))
                handle GraphError.GraphError _ => NONE
            in
              case nautyResOpt of
                NONE => (emptySym, [])
              | SOME res =>
                  let
                    val idPerm = Vector.tabulate (nv, fn i => i)
                    val origConKeys =
                      ListSort.sort String.compare
                        (Vector.foldr (fn (c, acc) => canonConstraintUnderPerm (idPerm, c) :: acc)
                                      [] cons)
                    val origObjKey =
                      case #objective view of
                        M.NoObjective => ""
                      | M.IntObjective {vars = vs, coeffs = cs, ...} =>
                          canonExprUnderPerm (idPerm, {vars = vs, coeffs = cs, offset = zero})
                      | M.FloatObjective {vars = vs, coeffs = cs, ...} =>
                          let
                            val k = Vector.length vs
                            fun go (i, acc) =
                              if i >= k then acc
                              else
                                let
                                  val r = Vector.sub (vs, i)
                                  val c0 = Vector.sub (cs, i)
                                  val v = M.litVar r
                                  val c = if r >= 0 then c0 else ~c0
                                  val prev = Option.getOpt (IntMap.find (acc, v), 0.0)
                                in go (i + 1, IntMap.insert (acc, v, prev + c)) end
                            val mm = go (0, IntMap.empty)
                          in
                            String.concatWith ","
                              (List.map (fn (v, c) => Int.toString v ^ ":" ^ Real.toString c) (IntMap.toList mm))
                          end
                    val origAssumpKey = canonSortedLits (idPerm, #assumptions view)

                    fun isNonTrivial p =
                      let
                        fun go i =
                          if i >= nv then false
                          else Vector.sub (p, i) <> i orelse go (i + 1)
                      in go 0 end

                    val varPerms =
                      List.mapPartial (fn fullGen =>
                        let
                          val vp = Vector.tabulate (nv, fn i => Vector.sub (fullGen, i))
                        in
                          if isNonTrivial vp
                             andalso verifyVarPerm (view, origConKeys, origObjKey, origAssumpKey, vp)
                          then SOME vp
                          else NONE
                        end) (#generators res)

                    val sparsePerms = Vector.fromList (List.map permToSparse varPerms)
                    val orbitopes = detectOrbitopes (vars, varPerms)
                  in
                    ({permutations = sparsePerms, orbitopes = orbitopes}, varPerms)
                  end
            end
        end
    end

  fun detectSymmetry (lim : L.t) (m : M.t) : M.symmetry_info =
    #1 (detectSymmetryWithPerms (lim, m))

  (* ---- Root Probing & Shaving Helper ---- *)

  fun probePass (nv : int, doms : FdDomain.t array, cons : M.constraint_spec list,
                 protectedVars : IntSet.set, maxProbes : int)
      : (string option * int) =
    let
      (* Fast speculative propagation on Boolean clauses and simple Linear constraints *)
      fun collectSimple () =
        let
          val clauses = ref ([] : M.lit list list)
          val lins = ref ([] : (int vector * IntInf.int vector * FdDomain.t) list)
          val () = List.app (fn spec =>
            if Vector.length (#enforcementLiterals spec) > 0 then ()
            else
              case #kind spec of
                M.BoolOr ls => clauses := Vector.foldr (op ::) [] ls :: !clauses
              | M.AtMostOne ls =>
                  let val xs = Vector.foldr (op ::) [] ls
                      fun pairs [] = ()
                        | pairs (a :: rest) =
                            (List.app (fn b => clauses := [M.notLit a, M.notLit b] :: !clauses) rest;
                             pairs rest)
                  in if List.length xs <= 10 then pairs xs else () end
              | M.ExactlyOne ls =>
                  let val xs = Vector.foldr (op ::) [] ls
                      fun pairs [] = ()
                        | pairs (a :: rest) =
                            (List.app (fn b => clauses := [M.notLit a, M.notLit b] :: !clauses) rest;
                             pairs rest)
                  in
                    clauses := xs :: !clauses;
                    if List.length xs <= 10 then pairs xs else ()
                  end
              | M.Linear {vars, coeffs, domain} =>
                  if Vector.length vars >= 1 andalso Vector.length vars <= 12 then
                    lins := (vars, coeffs, domain) :: !lins
                  else ()
              | _ => ()) cons
        in
          (!clauses, !lins)
        end

      val (clauses, lins) = collectSimple ()

      fun propagateTrial (trialDoms : FdDomain.t array) : bool =
        let
          fun litVal l =
            let val d = Array.sub (trialDoms, M.litVar l)
            in
              case FdDomain.isSingleton d of
                NONE => NONE
              | SOME x => SOME (if l >= 0 then x = one else x = zero)
            end
          fun setLit l =
            let
              val v = M.litVar l
              val want = if l >= 0 then one else zero
              val d' = FdDomain.inter (Array.sub (trialDoms, v), FdDomain.singleton want)
            in
              if FdDomain.isEmpty d' then ~1
              else if FdDomain.equal (d', Array.sub (trialDoms, v)) then 0
              else (Array.update (trialDoms, v, d'); 1)
            end

          fun step pass =
            if pass >= 4 then true
            else
              let
                val changed = ref false
                val conflict = ref false
                val () = List.app (fn lits =>
                  if !conflict then ()
                  else
                    let
                      fun scan ([], unass) = unass
                        | scan (l :: rest, unass) =
                            (case litVal l of
                               SOME true => [~1, ~1] (* satisfied marker *)
                             | SOME false => scan (rest, unass)
                             | NONE => scan (rest, l :: unass))
                    in
                      case scan (lits, []) of
                        [~1, ~1] => ()
                      | [] => conflict := true
                      | [u] =>
                          let val r = setLit u
                          in if r < 0 then conflict := true else if r > 0 then changed := true else () end
                      | _ => ()
                    end) clauses
                val () = List.app (fn (vs, cs, dom) =>
                  if !conflict then ()
                  else
                    let
                      val k = Vector.length vs
                      fun bounds (i, loAcc, hiAcc) =
                        if i >= k then (loAcc, hiAcc)
                        else
                          let
                            val v = M.litVar (Vector.sub (vs, i))
                            val c0 = Vector.sub (cs, i)
                            val c = if Vector.sub (vs, i) >= 0 then c0 else IntInf.~ c0
                            val d = Array.sub (trialDoms, v)
                            val vl = boundFinite (FdDomain.min d)
                            val vh = boundFinite (FdDomain.max d)
                          in
                            if IntInf.> (c, zero) then
                              bounds (i + 1, IntInf.+ (loAcc, IntInf.* (c, vl)), IntInf.+ (hiAcc, IntInf.* (c, vh)))
                            else
                              bounds (i + 1, IntInf.+ (loAcc, IntInf.* (c, vh)), IntInf.+ (hiAcc, IntInf.* (c, vl)))
                          end
                      val (minA, maxA) = bounds (0, zero, zero)
                      val dMin = FdDomain.min dom
                      val dMax = FdDomain.max dom
                    in
                      if FdDomain.disjoint (FdDomain.interval (FdDomain.Finite minA, FdDomain.Finite maxA), dom) then
                        conflict := true
                      else
                        let
                          fun tighten i =
                            if i >= k orelse !conflict then ()
                            else
                              let
                                val r = Vector.sub (vs, i)
                                val v = M.litVar r
                                val c0 = Vector.sub (cs, i)
                                val c = if r >= 0 then c0 else IntInf.~ c0
                                val d = Array.sub (trialDoms, v)
                                val vl = boundFinite (FdDomain.min d)
                                val vh = boundFinite (FdDomain.max d)
                                val (tMin, tMax) =
                                  if IntInf.> (c, zero) then (IntInf.* (c, vl), IntInf.* (c, vh))
                                  else (IntInf.* (c, vh), IntInf.* (c, vl))
                                val restMin = IntInf.- (minA, tMin)
                                val restMax = IntInf.- (maxA, tMax)
                                val needLo = boundSub (dMin, restMax)
                                val needHi = boundSub (dMax, restMin)
                                val allowed = FdDomain.inverseMul (FdDomain.interval (needLo, needHi), c)
                                val d' = FdDomain.inter (d, allowed)
                              in
                                if FdDomain.isEmpty d' then conflict := true
                                else
                                  (if not (FdDomain.equal (d', d)) then
                                     (Array.update (trialDoms, v, d'); changed := true)
                                   else ();
                                   tighten (i + 1))
                              end
                        in tighten 0 end
                    end) lins
              in
                if !conflict then false
                else if !changed then step (pass + 1)
                else true
              end
        in
          step 0
        end

      val tightened = ref 0
      val infeas = ref (NONE : string option)
      val probes = ref 0

      fun cloneDoms () = Array.tabulate (nv, fn i => Array.sub (doms, i))

      fun tryShave (v : int) : unit =
        if !probes >= maxProbes orelse isSome (!infeas) then ()
        else if IntSet.member (protectedVars, v) then ()
        else
          let val d = Array.sub (doms, v)
          in
            case FdDomain.isSingleton d of
              SOME _ => ()
            | NONE =>
                let
                  val lo = boundFinite (FdDomain.min d)
                  val hi = boundFinite (FdDomain.max d)
                  val () = probes := !probes + 1
                  (* Probe x = lo *)
                  val tdLo = cloneDoms ()
                  val () = Array.update (tdLo, v, FdDomain.singleton lo)
                  val okLo = propagateTrial tdLo
                in
                  if not okLo then
                    let val d' = FdDomain.delElement (Array.sub (doms, v), lo)
                    in
                      if FdDomain.isEmpty d' then infeas := SOME "probing proved variable domain empty"
                      else (Array.update (doms, v, d'); tightened := !tightened + 1)
                    end
                  else
                    let
                      (* Probe x = hi *)
                      val tdHi = cloneDoms ()
                      val () = Array.update (tdHi, v, FdDomain.singleton hi)
                      val okHi = propagateTrial tdHi
                    in
                      if not okHi then
                        let val d' = FdDomain.delElement (Array.sub (doms, v), hi)
                        in
                          if FdDomain.isEmpty d' then infeas := SOME "probing proved variable domain empty"
                          else (Array.update (doms, v, d'); tightened := !tightened + 1)
                        end
                      else if FdDomain.subset (d, boolDom) then
                        (* Boolean failed-literal intersection: any variable fixed to the same value in BOTH branches! *)
                        let
                          fun intersectBoth j =
                            if j >= nv orelse isSome (!infeas) then ()
                            else
                              let
                                val u = FdDomain.union (Array.sub (tdLo, j), Array.sub (tdHi, j))
                                val cur = Array.sub (doms, j)
                                val nxt = FdDomain.inter (cur, u)
                              in
                                if FdDomain.isEmpty nxt then
                                  infeas := SOME "probing intersection proved domain empty"
                                else if not (FdDomain.equal (nxt, cur)) then
                                  (Array.update (doms, j, nxt); tightened := !tightened + 1; intersectBoth (j + 1))
                                else intersectBoth (j + 1)
                              end
                        in intersectBoth 0 end
                      else ()
                    end
                end
          end

      fun loop v =
        if v >= nv orelse !probes >= maxProbes orelse isSome (!infeas) then ()
        else (tryShave v; loop (v + 1))
      val () =
        if List.null clauses andalso List.null lins then ()
        else loop 0
    in
      (!infeas, !tightened)
    end

  (* ---- Main Presolve Pipeline ---- *)

  fun presolve (opts : options) (model : M.t) : result =
    let
      val () = L.validate (#limits opts)
      val () =
        if #maxPasses opts < 0 then
          E.fail (E.InvalidConfig, "maxPasses must be non-negative")
        else ()
      val () =
        case CpModelChecker.validateModel model of
          SOME err => E.fail (E.InvalidModel, err)
        | NONE => ()

      val view = M.inspect model
      val vars = #variables view
      val nv = Vector.length vars
      val origCons = #constraints view
      val nc = Vector.length origCons

      (* Variables referenced by assumptions must stay uneliminated *)
      val protectedVars =
        Vector.foldl (fn (l, s) => IntSet.add (s, M.litVar l)) IntSet.empty (#assumptions view)

      (* Constraints referenced by Interval ids must keep index integrity *)
      val hasIntervalRefs =
        Vector.exists (fn spec =>
          case #kind spec of
            M.Interval _ => true
          | M.NoOverlap _ => true
          | M.NoOverlap2D _ => true
          | M.Cumulative _ => true
          | _ => false) origCons

      val doms = Array.tabulate (nv, fn i => #domain (Vector.sub (vars, i)))
      val initFixed =
        let
          fun cnt (i, acc) =
            if i >= nv then acc
            else cnt (i + 1, if isSome (FdDomain.isSingleton (Array.sub (doms, i))) then acc + 1 else acc)
        in cnt (0, 0) end

      val affineRel = ref AffineRelation.empty
      val activeCons = ref (Vector.foldri (fn (i, c, acc) => (i, c) :: acc) [] origCons)

      val passesRun = ref 0
      val removedCons = ref 0
      val probedTight = ref 0
      val infeasReason = ref (NONE : string option)

      fun failInfeas (msg : string) : unit =
        if isSome (!infeasReason) then () else infeasReason := SOME msg

      fun tightenDom (v : int, dNew : FdDomain.t) : bool =
        let
          val cur = Array.sub (doms, v)
          val inter = FdDomain.inter (cur, dNew)
        in
          if FdDomain.isEmpty inter then
            (Array.update (doms, v, FdDomain.empty);
             failInfeas ("variable #" ^ Int.toString v ^ " domain became empty");
             true)
          else if FdDomain.equal (inter, cur) then false
          else (Array.update (doms, v, inter); true)
        end

      fun fixLit (l : M.lit) : bool =
        let
          val (vOpt, l') = resolveLit (!affineRel, doms, l)
        in
          case vOpt of
            SOME true => false
          | SOME false => (failInfeas "fixed boolean literal contradicts constraint"; true)
          | NONE =>
              let val want = if l' >= 0 then one else zero
              in tightenDom (M.litVar l', FdDomain.singleton want) end
        end

      fun tryAddAffineEquiv (x : int, y : int, coeff : IntInf.int, offset : IntInf.int) : bool =
        if IntSet.member (protectedVars, x) orelse IntSet.member (protectedVars, y) then false
        else if x = y then
          (* x = coeff * x + offset => (1 - coeff) * x = offset *)
          let val denom = IntInf.- (one, coeff)
          in
            if denom = zero then
              if offset = zero then false else (failInfeas "affine self-contradiction"; true)
            else
              let val (q, r) = IntInf.quotRem (offset, denom)
              in
                if r <> zero then (failInfeas "non-integral affine self-equality"; true)
                else tightenDom (x, FdDomain.singleton q)
              end
          end
        else
          let
            val dx = Array.sub (doms, x)
            val dy = Array.sub (doms, y)
            val xIsBool = FdDomain.subset (dx, boolDom)
            val yIsBool = FdDomain.subset (dy, boolDom)
          in
            if (xIsBool orelse yIsBool)
               andalso not ((coeff = one andalso offset = zero) orelse (coeff = negOne andalso offset = one))
            then false
            else
              case AffineRelation.tryAdd (x, y, coeff, offset) (!affineRel) of
                AffineRelation.AlreadyImplied => false
              | AffineRelation.Conflicting => false
              | AffineRelation.Added rel' =>
                  let
                    (* Intersect rep's domain with preimage of x's and y's domains so no holes/bounds are lost *)
                    val rx = AffineRelation.get (x, rel')
                    val ry = AffineRelation.get (y, rel')
                    val rep = #representative rx
                    val preX = FdDomain.inverseMul (FdDomain.shift (dx, IntInf.~ (#offset rx)), #coeff rx)
                    val preY = FdDomain.inverseMul (FdDomain.shift (dy, IntInf.~ (#offset ry)), #coeff ry)
                    val dRep = FdDomain.inter (Array.sub (doms, rep), FdDomain.inter (preX, preY))
                  in
                    if FdDomain.isEmpty dRep then
                      (failInfeas "affine equivalence produced empty domain"; true)
                    else
                      (Array.update (doms, rep, dRep);
                       affineRel := rel';
                       true)
                  end
          end

      (* Simplify one constraint; returns (keepOpt, changed) *)
      fun simplifyOne (origId : int, spec : M.constraint_spec)
          : (int * M.constraint_spec) option * bool =
        let
          val rel = !affineRel
          (* 1. Simplify enforcement literals *)
          val enfList = Vector.foldr (op ::) [] (#enforcementLiterals spec)
          fun simpEnfs ([], acc, ch) = (SOME (List.rev acc), ch)
            | simpEnfs (l :: rest, acc, ch) =
                let val (bOpt, l') = resolveLit (rel, doms, l)
                in
                  case bOpt of
                    SOME false => (NONE, true) (* constraint disabled *)
                  | SOME true => simpEnfs (rest, acc, true)
                  | NONE =>
                      if List.exists (fn x => x = l') acc then simpEnfs (rest, acc, true)
                      else if List.exists (fn x => x = M.notLit l') acc then (NONE, true)
                      else simpEnfs (rest, l' :: acc, ch orelse (l' <> l))
                end
          val (enfRes, enfCh) = simpEnfs (enfList, [], false)
        in
          case enfRes of
            NONE =>
              (* Keep Interval constraints if referenced *)
              (case #kind spec of
                 M.Interval _ => (SOME (origId, spec), false)
               | _ => (removedCons := !removedCons + 1; (NONE, true)))
          | SOME enfs =>
              let
                val enfVec = Vector.fromList enfs
                val isEnforced = List.null enfs
                fun keep k ch =
                  (SOME (origId, {name = #name spec, enforcementLiterals = enfVec, kind = k}),
                   ch orelse enfCh)
                fun drop () =
                  (removedCons := !removedCons + 1; (NONE, true))
              in
                case #kind spec of
                  M.BoolOr ls =>
                    let
                      val lList = Vector.foldr (op ::) [] ls
                      fun scan ([], acc, ch) = (SOME (List.rev acc), ch)
                        | scan (l :: rest, acc, ch) =
                            (case resolveLit (rel, doms, l) of
                               (SOME true, _) => (NONE, true)
                             | (SOME false, _) => scan (rest, acc, true)
                             | (NONE, l') =>
                                 if List.exists (fn x => x = l') acc then scan (rest, acc, true)
                                 else if List.exists (fn x => x = M.notLit l') acc then (NONE, true)
                                 else scan (rest, l' :: acc, ch orelse (l' <> l)))
                    in
                      case scan (lList, [], false) of
                        (NONE, _) => drop ()
                      | (SOME [], _) =>
                          if isEnforced then (failInfeas "empty bool_or"; drop ())
                          else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                          else keep (M.BoolOr (Vector.fromList [])) true
                      | (SOME [u], _) =>
                          if isEnforced then (ignore (fixLit u); drop ())
                          else keep (M.BoolOr (Vector.fromList [u])) true
                      | (SOME kept, ch) => keep (M.BoolOr (Vector.fromList kept)) ch
                    end
                | M.BoolAnd ls =>
                    let
                      val lList = Vector.foldr (op ::) [] ls
                      fun scan ([], acc, ch) = (SOME (List.rev acc), ch)
                        | scan (l :: rest, acc, ch) =
                            (case resolveLit (rel, doms, l) of
                               (SOME true, _) => scan (rest, acc, true)
                             | (SOME false, _) => (NONE, true)
                             | (NONE, l') =>
                                 if List.exists (fn x => x = l') acc then scan (rest, acc, true)
                                 else if List.exists (fn x => x = M.notLit l') acc then (NONE, true)
                                 else scan (rest, l' :: acc, ch orelse (l' <> l)))
                    in
                      case scan (lList, [], false) of
                        (NONE, _) =>
                          if isEnforced then (failInfeas "falsified bool_and"; drop ())
                          else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                          else keep (M.BoolOr (Vector.fromList [])) true
                      | (SOME [], _) => drop ()
                      | (SOME kept, ch) =>
                          if isEnforced then (List.app (fn l => ignore (fixLit l)) kept; drop ())
                          else keep (M.BoolAnd (Vector.fromList kept)) ch
                    end
                | M.AtMostOne ls =>
                    let
                      val lList = Vector.foldr (op ::) [] ls
                      fun scan ([], trues, acc, ch) = (trues, List.rev acc, ch)
                        | scan (l :: rest, trues, acc, ch) =
                            (case resolveLit (rel, doms, l) of
                               (SOME false, _) => scan (rest, trues, acc, true)
                             | (SOME true, _) => scan (rest, trues + 1, acc, true)
                             | (NONE, l') => scan (rest, trues, l' :: acc, ch orelse (l' <> l)))
                      val (trues, kept, ch) = scan (lList, 0, [], false)
                    in
                      if trues >= 2 then
                        if isEnforced then (failInfeas "at_most_one has >= 2 true literals"; drop ())
                        else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                        else keep (M.BoolOr (Vector.fromList [])) true
                      else if trues = 1 then
                        if isEnforced then
                          (List.app (fn l => ignore (fixLit (M.notLit l))) kept; drop ())
                        else keep (M.BoolAnd (Vector.fromList (List.map M.notLit kept))) true
                      else if List.length kept <= 1 then drop ()
                      else keep (M.AtMostOne (Vector.fromList kept)) ch
                    end
                | M.ExactlyOne ls =>
                    let
                      val lList = Vector.foldr (op ::) [] ls
                      fun scan ([], trues, acc, ch) = (trues, List.rev acc, ch)
                        | scan (l :: rest, trues, acc, ch) =
                            (case resolveLit (rel, doms, l) of
                               (SOME false, _) => scan (rest, trues, acc, true)
                             | (SOME true, _) => scan (rest, trues + 1, acc, true)
                             | (NONE, l') => scan (rest, trues, l' :: acc, ch orelse (l' <> l)))
                      val (trues, kept, ch) = scan (lList, 0, [], false)
                    in
                      if trues >= 2 then
                        if isEnforced then (failInfeas "exactly_one has >= 2 true literals"; drop ())
                        else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                        else keep (M.BoolOr (Vector.fromList [])) true
                      else if trues = 1 then
                        if isEnforced then
                          (List.app (fn l => ignore (fixLit (M.notLit l))) kept; drop ())
                        else keep (M.BoolAnd (Vector.fromList (List.map M.notLit kept))) true
                      else
                        case kept of
                          [] =>
                            if isEnforced then (failInfeas "empty exactly_one"; drop ())
                            else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                            else keep (M.BoolOr (Vector.fromList [])) true
                        | [u] =>
                            if isEnforced then (ignore (fixLit u); drop ())
                            else keep (M.BoolOr (Vector.fromList [u])) true
                        | _ => keep (M.ExactlyOne (Vector.fromList kept)) ch
                    end
                | M.BoolXor ls =>
                    let
                      val lList = Vector.foldr (op ::) [] ls
                      (* Normalize: cancel pairs, fold constants and negations *)
                      fun foldLits ([], needOdd, parMap, ch) = (needOdd, parMap, ch)
                        | foldLits (l :: rest, needOdd, parMap, ch) =
                            (case resolveLit (rel, doms, l) of
                               (SOME true, _) => foldLits (rest, not needOdd, parMap, true)
                             | (SOME false, _) => foldLits (rest, needOdd, parMap, true)
                             | (NONE, l') =>
                                 let
                                   val v = M.litVar l'
                                   val (needOdd', chNeg) =
                                     if l' >= 0 then (needOdd, ch orelse (l' <> l))
                                     else (not needOdd, true)
                                 in
                                   if IntSet.member (parMap, v) then
                                     foldLits (rest, needOdd', IntSet.remove (parMap, v), true)
                                   else
                                     foldLits (rest, needOdd', IntSet.add (parMap, v), chNeg)
                                 end)
                      val (needOdd, vSet, ch) = foldLits (lList, true, IntSet.empty, false)
                      val remVars = IntSet.toList vSet
                    in
                      case remVars of
                        [] =>
                          if needOdd then
                            if isEnforced then (failInfeas "contradictory bool_xor"; drop ())
                            else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                            else keep (M.BoolOr (Vector.fromList [])) true
                          else drop ()
                      | [v] =>
                          let val lit = if needOdd then v else M.notLit v
                          in
                            if isEnforced then (ignore (fixLit lit); drop ())
                            else keep (M.BoolOr (Vector.fromList [lit])) true
                          end
                      | v0 :: rest =>
                          let
                            val litsOut = (if needOdd then v0 else M.notLit v0) :: rest
                          in
                            keep (M.BoolXor (Vector.fromList litsOut)) ch
                          end
                    end
                | M.Linear {vars = vs, coeffs = cs, domain} =>
                    let
                      val (vs', cs', off) = rewriteLinearTerms (rel, doms, vs, cs, zero)
                      val dom' = FdDomain.shift (domain, IntInf.~ off)
                      val k = Vector.length vs'
                    in
                      if not isEnforced then
                        if k = 0 then
                          if FdDomain.member (dom', zero) then drop ()
                          else if List.length enfs = 1 then (ignore (fixLit (M.notLit (hd enfs))); drop ())
                          else keep (M.Linear {vars = vs', coeffs = cs', domain = dom'}) true
                        else keep (M.Linear {vars = vs', coeffs = cs', domain = dom'}) (off <> zero orelse k <> Vector.length vs)
                      else if k = 0 then
                        if FdDomain.member (dom', zero) then drop ()
                        else (failInfeas "empty linear constraint unsatisfied"; drop ())
                      else if k = 1 then
                        let
                          val v = Vector.sub (vs', 0)
                          val c = Vector.sub (cs', 0)
                          val allowed = FdDomain.inverseMul (dom', c)
                          val _ = tightenDom (v, allowed)
                        in
                          drop ()
                        end
                      else
                        let
                          (* Compute min/max activity and gcd *)
                          fun scanAct (i, loA, hiA, gAcc) =
                            if i >= k then (loA, hiA, gAcc)
                            else
                              let
                                val v = Vector.sub (vs', i)
                                val c = Vector.sub (cs', i)
                                val d = Array.sub (doms, v)
                                val vl = boundFinite (FdDomain.min d)
                                val vh = boundFinite (FdDomain.max d)
                                val g' = Rational.gcd (gAcc, IntInf.abs c)
                              in
                                if IntInf.> (c, zero) then
                                  scanAct (i + 1, IntInf.+ (loA, IntInf.* (c, vl)), IntInf.+ (hiA, IntInf.* (c, vh)), g')
                                else
                                  scanAct (i + 1, IntInf.+ (loA, IntInf.* (c, vh)), IntInf.+ (hiA, IntInf.* (c, vl)), g')
                              end
                          val (minA, maxA, g) = scanAct (0, zero, zero, zero)
                          val actIv = FdDomain.interval (FdDomain.Finite minA, FdDomain.Finite maxA)
                        in
                          if FdDomain.subset (actIv, dom') then drop ()
                          else if FdDomain.disjoint (actIv, dom') then
                            (failInfeas "linear constraint activity disjoint from domain"; drop ())
                          else
                            let
                              (* GCD normalization if single interval *)
                              val (csG, domG, gChanged) =
                                if IntInf.> (g, one) then
                                  case FdDomain.intervals dom' of
                                    [(dLo, dHi)] =>
                                      let
                                        val lo' =
                                          case dLo of
                                            FdDomain.Finite a => FdDomain.Finite (ceilDiv (a, g))
                                          | b => b
                                        val hi' =
                                          case dHi of
                                            FdDomain.Finite a => FdDomain.Finite (IntInf.div (a, g))
                                          | b => b
                                        val dScaled = FdDomain.interval (lo', hi')
                                      in
                                        if FdDomain.isEmpty dScaled then
                                          (failInfeas "linear GCD divisibility infeasibility";
                                           (cs', dom', true))
                                        else
                                          (Vector.map (fn c => IntInf.quot (c, g)) cs', dScaled, true)
                                      end
                                  | _ => (cs', dom', false)
                                else (cs', dom', false)
                            in
                              if isSome (!infeasReason) then drop ()
                              else
                                (* Check doubleton affine substitution: a*x + b*y = rhs *)
                                let
                                  val affSub =
                                    if k = 2 andalso #enableAffine opts then
                                      case FdDomain.isSingleton domG of
                                        NONE => false
                                      | SOME rhs =>
                                          let
                                            val x = Vector.sub (vs', 0)
                                            val y = Vector.sub (vs', 1)
                                            val a = Vector.sub (csG, 0)
                                            val b = Vector.sub (csG, 1)
                                          in
                                            if IntInf.rem (b, a) = zero andalso IntInf.rem (rhs, a) = zero then
                                              tryAddAffineEquiv (x, y, IntInf.~ (IntInf.quot (b, a)), IntInf.quot (rhs, a))
                                            else if IntInf.rem (a, b) = zero andalso IntInf.rem (rhs, b) = zero then
                                              tryAddAffineEquiv (y, x, IntInf.~ (IntInf.quot (a, b)), IntInf.quot (rhs, b))
                                            else false
                                          end
                                    else false
                                in
                                  if affSub then drop ()
                                  else
                                    (* Bounds propagation on each term *)
                                    let
                                      val dMin = FdDomain.min domG
                                      val dMax = FdDomain.max domG
                                      val (minG, maxG, _) =
                                        if gChanged then
                                          let
                                            fun s2 (i, loA, hiA) =
                                              if i >= k then (loA, hiA, zero)
                                              else
                                                let
                                                  val v = Vector.sub (vs', i)
                                                  val c = Vector.sub (csG, i)
                                                  val d = Array.sub (doms, v)
                                                  val vl = boundFinite (FdDomain.min d)
                                                  val vh = boundFinite (FdDomain.max d)
                                                in
                                                  if IntInf.> (c, zero) then
                                                    s2 (i + 1, IntInf.+ (loA, IntInf.* (c, vl)), IntInf.+ (hiA, IntInf.* (c, vh)))
                                                  else
                                                    s2 (i + 1, IntInf.+ (loA, IntInf.* (c, vh)), IntInf.+ (hiA, IntInf.* (c, vl)))
                                                end
                                          in s2 (0, zero, zero) end
                                        else (minA, maxA, g)
                                      fun prop i ch =
                                        if i >= k orelse isSome (!infeasReason) then ch
                                        else
                                          let
                                            val v = Vector.sub (vs', i)
                                            val c = Vector.sub (csG, i)
                                            val d = Array.sub (doms, v)
                                            val vl = boundFinite (FdDomain.min d)
                                            val vh = boundFinite (FdDomain.max d)
                                            val (tMin, tMax) =
                                              if IntInf.> (c, zero) then (IntInf.* (c, vl), IntInf.* (c, vh))
                                              else (IntInf.* (c, vh), IntInf.* (c, vl))
                                            val restMin = IntInf.- (minG, tMin)
                                            val restMax = IntInf.- (maxG, tMax)
                                            val needLo = boundSub (dMin, restMax)
                                            val needHi = boundSub (dMax, restMin)
                                            val allowed = FdDomain.inverseMul (FdDomain.interval (needLo, needHi), c)
                                            val didCh = tightenDom (v, allowed)
                                          in
                                            prop (i + 1) (ch orelse didCh)
                                          end
                                      val didProp = prop 0 false
                                    in
                                      keep (M.Linear {vars = vs', coeffs = csG, domain = domG})
                                           (didProp orelse gChanged orelse off <> zero orelse k <> Vector.length vs)
                                    end
                                end
                            end
                        end
                    end
                | M.IntProd {target, exprs} =>
                    let
                      val t' = rewriteExpr (rel, doms, target)
                      val es' = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs
                      val ch = ref false
                      val () =
                        if isEnforced then
                          let
                            val prodDom =
                              Vector.foldl (fn (e, acc) => FdDomain.mul (acc, exprDomain (doms, e)))
                                           (FdDomain.singleton one) es'
                          in
                            case exprSingleVar t' of
                              SOME (v, c, off) =>
                                if tightenDom (v, FdDomain.inverseMul (FdDomain.shift (prodDom, IntInf.~ off), c)) then
                                  ch := true
                                else ()
                            | NONE =>
                                if FdDomain.disjoint (exprDomain (doms, t'), prodDom) then
                                  failInfeas "int_prod domain disjoint"
                                else ()
                          end
                        else ()
                    in
                      if isEnforced andalso Vector.length (#vars t') = 0
                         andalso Vector.all (fn e => Vector.length (#vars e) = 0) es'
                      then
                        let val p = Vector.foldl (fn (e, acc) => IntInf.* (acc, #offset e)) one es'
                        in
                          if #offset t' = p then drop ()
                          else (failInfeas "constant int_prod violated"; drop ())
                        end
                      else keep (M.IntProd {target = t', exprs = es'}) (!ch)
                    end
                | M.IntDiv {target, exprs} =>
                    let
                      val t' = rewriteExpr (rel, doms, target)
                      val es' = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs
                      val ch = ref false
                      val () =
                        if isEnforced then
                          let
                            val d0 = exprDomain (doms, Vector.sub (es', 0))
                            val d1 = exprDomain (doms, Vector.sub (es', 1))
                            val qDom = FdDomain.quotTrunc (d0, d1)
                          in
                            case exprSingleVar t' of
                              SOME (v, c, off) =>
                                if tightenDom (v, FdDomain.inverseMul (FdDomain.shift (qDom, IntInf.~ off), c)) then
                                  ch := true
                                else ()
                            | NONE =>
                                if FdDomain.disjoint (exprDomain (doms, t'), qDom) then
                                  failInfeas "int_div domain disjoint"
                                else ()
                          end
                        else ()
                    in
                      keep (M.IntDiv {target = t', exprs = es'}) (!ch)
                    end
                | M.IntMod {target, exprs} =>
                    let
                      val t' = rewriteExpr (rel, doms, target)
                      val es' = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs
                      val ch = ref false
                      val () =
                        if isEnforced then
                          let
                            val d0 = exprDomain (doms, Vector.sub (es', 0))
                            val d1 = exprDomain (doms, Vector.sub (es', 1))
                            val rDom = FdDomain.remTrunc (d0, d1)
                          in
                            case exprSingleVar t' of
                              SOME (v, c, off) =>
                                if tightenDom (v, FdDomain.inverseMul (FdDomain.shift (rDom, IntInf.~ off), c)) then
                                  ch := true
                                else ()
                            | NONE =>
                                if FdDomain.disjoint (exprDomain (doms, t'), rDom) then
                                  failInfeas "int_mod domain disjoint"
                                else ()
                          end
                        else ()
                    in
                      keep (M.IntMod {target = t', exprs = es'}) (!ch)
                    end
                | M.LinMax {target, exprs} =>
                    let
                      val t' = rewriteExpr (rel, doms, target)
                      val es' = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs
                      val ch = ref false
                      val () =
                        if isEnforced then
                          let
                            val d0 = exprDomain (doms, Vector.sub (es', 0))
                            val (loM, hiM) =
                              Vector.foldl (fn (e, (loA, hiA)) =>
                                let val de = exprDomain (doms, e)
                                in (FdDomain.maxBound (loA, FdDomain.min de),
                                    FdDomain.maxBound (hiA, FdDomain.max de)) end)
                                (FdDomain.min d0, FdDomain.max d0) es'
                            val mDom = FdDomain.interval (loM, hiM)
                          in
                            case exprSingleVar t' of
                              SOME (v, c, off) =>
                                if tightenDom (v, FdDomain.inverseMul (FdDomain.shift (mDom, IntInf.~ off), c)) then
                                  ch := true
                                else ()
                            | NONE => ()
                          end
                        else ()
                    in
                      keep (M.LinMax {target = t', exprs = es'}) (!ch)
                    end
                | M.AllDiff exprs =>
                    keep (M.AllDiff (Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs)) false
                | M.Element {index, target, exprs} =>
                    keep (M.Element {
                      index = rewriteExpr (rel, doms, index),
                      target = rewriteExpr (rel, doms, target),
                      exprs = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs
                    }) false
                | M.Interval {start, endExpr, size} =>
                    keep (M.Interval {
                      start = rewriteExpr (rel, doms, start),
                      endExpr = rewriteExpr (rel, doms, endExpr),
                      size = rewriteExpr (rel, doms, size)
                    }) false
                | M.NoOverlap ivs => keep (M.NoOverlap ivs) false
                | M.NoOverlap2D r => keep (M.NoOverlap2D r) false
                | M.Cumulative {capacity, intervals, demands} =>
                    keep (M.Cumulative {
                      capacity = rewriteExpr (rel, doms, capacity),
                      intervals = intervals,
                      demands = Vector.map (fn e => rewriteExpr (rel, doms, e)) demands
                    }) false
                | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
                    keep (M.Reservoir {
                      minLevel = minLevel,
                      maxLevel = maxLevel,
                      timeExprs = Vector.map (fn e => rewriteExpr (rel, doms, e)) timeExprs,
                      levelChanges = Vector.map (fn e => rewriteExpr (rel, doms, e)) levelChanges,
                      activeLiterals = Vector.map (fn l => #2 (resolveLit (rel, doms, l))) activeLiterals
                    }) false
                | M.Circuit {tails, heads, literals} =>
                    keep (M.Circuit {
                      tails = tails, heads = heads,
                      literals = Vector.map (fn l => #2 (resolveLit (rel, doms, l))) literals
                    }) false
                | M.Routes {tails, heads, literals, dimensions} =>
                    keep (M.Routes {
                      tails = tails, heads = heads,
                      literals = Vector.map (fn l => #2 (resolveLit (rel, doms, l))) literals,
                      dimensions = Vector.map (fn ds => Vector.map (fn e => rewriteExpr (rel, doms, e)) ds) dimensions
                    }) false
                | M.Table {exprs, values, negated} =>
                    keep (M.Table {
                      exprs = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs,
                      values = values,
                      negated = negated
                    }) false
                | M.Inverse {direct, inverse} =>
                    keep (M.Inverse {
                      direct = Vector.map (fn e => rewriteExpr (rel, doms, e)) direct,
                      inverse = Vector.map (fn e => rewriteExpr (rel, doms, e)) inverse
                    }) false
                | M.Automaton {startingState, finalStates, transitionTail, transitionHead, transitionLabel, exprs} =>
                    keep (M.Automaton {
                      startingState = startingState,
                      finalStates = finalStates,
                      transitionTail = transitionTail,
                      transitionHead = transitionHead,
                      transitionLabel = transitionLabel,
                      exprs = Vector.map (fn e => rewriteExpr (rel, doms, e)) exprs
                    }) false
                | M.Dummy vs => keep (M.Dummy vs) false
              end
        end

      (* 2-SAT implication graph SCC collapsing *)
      fun runTwoSatPass () : bool =
        if not (#enableTwoSat opts) orelse isSome (!infeasReason) then false
        else
          let
            val nNodes = 2 * nv
            val adj = Array.array (nNodes, [] : int list)
            val hasEdges = ref false
            fun litNode (l : M.lit) : int =
              if l >= 0 then 2 * l else 2 * (M.litVar l) + 1
            fun addClause2 (a : M.lit, b : M.lit) =
              let
                val va = M.litVar a
                val vb = M.litVar b
              in
                if va = vb then
                  (if a = b then ignore (fixLit a) else ())
                else
                  let
                    val na = litNode (M.notLit a)
                    val pb = litNode b
                    val nb = litNode (M.notLit b)
                    val pa = litNode a
                  in
                    Array.update (adj, na, pb :: Array.sub (adj, na));
                    Array.update (adj, nb, pa :: Array.sub (adj, nb));
                    hasEdges := true
                  end
              end
            val () = List.app (fn (_, spec) =>
              if Vector.length (#enforcementLiterals spec) > 0 then ()
              else
                case #kind spec of
                  M.BoolOr ls =>
                    if Vector.length ls = 2 then
                      addClause2 (Vector.sub (ls, 0), Vector.sub (ls, 1))
                    else ()
                | M.AtMostOne ls =>
                    if Vector.length ls = 2 then
                      addClause2 (M.notLit (Vector.sub (ls, 0)), M.notLit (Vector.sub (ls, 1)))
                    else ()
                | _ => ()) (!activeCons)
          in
            if not (!hasEdges) orelse isSome (!infeasReason) then false
            else
              let
                val (numComp, compOf) = DigraphOrder.sccInt (nNodes, fn u => Array.sub (adj, u))
                val changed = ref false
                (* Check contradictions: var and ~var in same SCC *)
                fun checkContra v =
                  if v >= nv orelse isSome (!infeasReason) then ()
                  else if Array.sub (compOf, 2 * v) = Array.sub (compOf, 2 * v + 1) then
                    (failInfeas "2-SAT SCC contradiction"; changed := true)
                  else checkContra (v + 1)
                val () = checkContra 0
              in
                if isSome (!infeasReason) then true
                else
                  let
                    (* Group literals by SCC; collapse equivalences via AffineRelation *)
                    val compRep = Array.array (numComp, ~1)
                    fun collapse v =
                      if v >= nv orelse isSome (!infeasReason) then ()
                      else if IntSet.member (protectedVars, v)
                              orelse isSome (FdDomain.isSingleton (Array.sub (doms, v)))
                              orelse not (FdDomain.subset (Array.sub (doms, v), boolDom))
                      then collapse (v + 1)
                      else
                        let
                          val cPos = Array.sub (compOf, 2 * v)
                          val cNeg = Array.sub (compOf, 2 * v + 1)
                          val repPos = Array.sub (compRep, cPos)
                          val repNeg = Array.sub (compRep, cNeg)
                        in
                          if repPos >= 0 then
                            let
                              val rv = repPos div 2
                              val rPos = (repPos mod 2 = 0)
                            in
                              if rv <> v then
                                (if tryAddAffineEquiv (v, rv, if rPos then one else negOne, if rPos then zero else one)
                                 then changed := true else ())
                              else ();
                              collapse (v + 1)
                            end
                          else if repNeg >= 0 then
                            let
                              val rv = repNeg div 2
                              val rPos = (repNeg mod 2 = 0)
                            in
                              if rv <> v then
                                (if tryAddAffineEquiv (v, rv, if rPos then negOne else one, if rPos then one else zero)
                                 then changed := true else ())
                              else ();
                              collapse (v + 1)
                            end
                          else
                            (Array.update (compRep, cPos, 2 * v);
                             Array.update (compRep, cNeg, 2 * v + 1);
                             collapse (v + 1))
                        end
                    val () = collapse 0
                  in
                    !changed
                  end
              end
          end

      (* Fixpoint presolve loop *)
      val maxP = Int.min (#maxPasses opts, #maxPresolvePasses (#limits opts))
      fun runPasses p =
        if p >= maxP orelse isSome (!infeasReason) then ()
        else
          let
            val () = passesRun := !passesRun + 1
            fun stepAll ([], acc, ch) = (List.rev acc, ch)
              | stepAll ((cid, spec) :: rest, acc, ch) =
                  if isSome (!infeasReason) then (List.rev acc, true)
                  else
                    let val (opt, c1) = simplifyOne (cid, spec)
                    in
                      case opt of
                        NONE => stepAll (rest, acc, true)
                      | SOME kept => stepAll (rest, kept :: acc, ch orelse c1)
                    end
            val (nextCons, ch1) = stepAll (!activeCons, [], false)
            val () = activeCons := nextCons
            val ch2 = runTwoSatPass ()
          in
            if (ch1 orelse ch2) andalso not (isSome (!infeasReason)) then runPasses (p + 1)
            else ()
          end

      val () = runPasses 0

      (* Root probing & bound shaving pass *)
      val () =
        if #enableProbing opts andalso not (isSome (!infeasReason)) then
          let
            val (errOpt, nTight) =
              probePass (nv, doms, List.map #2 (!activeCons), protectedVars, Int.min (nv, 64))
            val () = probedTight := nTight
          in
            case errOpt of
              SOME msg => failInfeas msg
            | NONE => if nTight > 0 andalso !passesRun < maxP then runPasses (!passesRun) else ()
          end
        else ()

      (* Unused & monotone dominated variable elimination *)
      val elimCount = ref 0
      val () =
        if #enableDomination opts andalso not (#keepAllSolutions opts)
           andalso not (isSome (!infeasReason)) then
          let
            (* Track whether each var can safely increase / decrease across ALL constraints *)
            (* 0 = unused, 1 = only monotone-up-safe (decreasing preserves feas -> push to min),
               2 = only monotone-down-safe (increasing preserves feas -> push to max),
               3 = locked (used in non-monotone or non-linear constraint) *)
            val lockArr = Array.array (nv, 0)
            fun markLock (v, bits) =
              if v >= 0 andalso v < nv then
                let
                  val cur = Array.sub (lockArr, v)
                  val nxt =
                    if cur = 3 orelse bits = 3 then 3
                    else if cur = 0 then bits
                    else if cur = bits then cur
                    else 3
                in Array.update (lockArr, v, nxt) end
              else ()
            fun lockExpr e =
              Vector.app (fn r => markLock (M.litVar r, 3)) (#vars e)
            fun lockLits ls =
              Vector.app (fn l => markLock (M.litVar l, 3)) ls

            val () = IntSet.app (fn v => markLock (v, 3)) protectedVars
            val () = List.app (fn (_, spec) =>
              let
                val enfs = #enforcementLiterals spec
                val () = lockLits enfs
              in
                if Vector.length enfs > 0 then
                  case #kind spec of
                    M.BoolOr ls => lockLits ls
                  | M.BoolAnd ls => lockLits ls
                  | M.AtMostOne ls => lockLits ls
                  | M.ExactlyOne ls => lockLits ls
                  | M.BoolXor ls => lockLits ls
                  | M.Linear {vars = vs, ...} => Vector.app (fn r => markLock (M.litVar r, 3)) vs
                  | M.IntProd {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.IntDiv {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.IntMod {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.LinMax {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.AllDiff es => Vector.app lockExpr es
                  | M.Element {index, target, exprs} => (lockExpr index; lockExpr target; Vector.app lockExpr exprs)
                  | M.Interval {start, endExpr, size} => (lockExpr start; lockExpr endExpr; lockExpr size)
                  | M.NoOverlap _ => ()
                  | M.NoOverlap2D _ => ()
                  | M.Cumulative {capacity, demands, ...} => (lockExpr capacity; Vector.app lockExpr demands)
                  | M.Reservoir {timeExprs, levelChanges, activeLiterals, ...} =>
                      (Vector.app lockExpr timeExprs; Vector.app lockExpr levelChanges; lockLits activeLiterals)
                  | M.Circuit {literals, ...} => lockLits literals
                  | M.Routes {literals, dimensions, ...} =>
                      (lockLits literals; Vector.app (fn ds => Vector.app lockExpr ds) dimensions)
                  | M.Table {exprs, ...} => Vector.app lockExpr exprs
                  | M.Inverse {direct, inverse} => (Vector.app lockExpr direct; Vector.app lockExpr inverse)
                  | M.Automaton {exprs, ...} => Vector.app lockExpr exprs
                  | M.Dummy vs => Vector.app (fn r => markLock (M.litVar r, 3)) vs
                else
                  case #kind spec of
                    M.Linear {vars = vs, coeffs = cs, domain} =>
                      let
                        val ivs = FdDomain.intervals domain
                        val k = Vector.length vs
                      in
                        case ivs of
                          [(FdDomain.NegInf, FdDomain.Finite _)] =>
                            (* sum c_i x_i <= U: c_i > 0 -> decreasing x_i safe (1); c_i < 0 -> increasing x_i safe (2) *)
                            let fun go i =
                                  if i >= k then ()
                                  else
                                    let
                                      val r = Vector.sub (vs, i)
                                      val c0 = Vector.sub (cs, i)
                                      val c = if r >= 0 then c0 else IntInf.~ c0
                                    in
                                      markLock (M.litVar r, if IntInf.> (c, zero) then 1 else 2);
                                      go (i + 1)
                                    end
                            in go 0 end
                        | [(FdDomain.Finite _, FdDomain.PosInf)] =>
                            (* sum c_i x_i >= L: c_i > 0 -> increasing x_i safe (2); c_i < 0 -> decreasing x_i safe (1) *)
                            let fun go i =
                                  if i >= k then ()
                                  else
                                    let
                                      val r = Vector.sub (vs, i)
                                      val c0 = Vector.sub (cs, i)
                                      val c = if r >= 0 then c0 else IntInf.~ c0
                                    in
                                      markLock (M.litVar r, if IntInf.> (c, zero) then 2 else 1);
                                      go (i + 1)
                                    end
                            in go 0 end
                        | _ => Vector.app (fn r => markLock (M.litVar r, 3)) vs
                      end
                  | M.BoolOr ls => lockLits ls
                  | M.BoolAnd ls => lockLits ls
                  | M.AtMostOne ls => lockLits ls
                  | M.ExactlyOne ls => lockLits ls
                  | M.BoolXor ls => lockLits ls
                  | M.IntProd {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.IntDiv {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.IntMod {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.LinMax {target, exprs} => (lockExpr target; Vector.app lockExpr exprs)
                  | M.AllDiff es => Vector.app lockExpr es
                  | M.Element {index, target, exprs} => (lockExpr index; lockExpr target; Vector.app lockExpr exprs)
                  | M.Interval {start, endExpr, size} => (lockExpr start; lockExpr endExpr; lockExpr size)
                  | M.NoOverlap _ => ()
                  | M.NoOverlap2D _ => ()
                  | M.Cumulative {capacity, demands, ...} => (lockExpr capacity; Vector.app lockExpr demands)
                  | M.Reservoir {timeExprs, levelChanges, activeLiterals, ...} =>
                      (Vector.app lockExpr timeExprs; Vector.app lockExpr levelChanges; lockLits activeLiterals)
                  | M.Circuit {literals, ...} => lockLits literals
                  | M.Routes {literals, dimensions, ...} =>
                      (lockLits literals; Vector.app (fn ds => Vector.app lockExpr ds) dimensions)
                  | M.Table {exprs, ...} => Vector.app lockExpr exprs
                  | M.Inverse {direct, inverse} => (Vector.app lockExpr direct; Vector.app lockExpr inverse)
                  | M.Automaton {exprs, ...} => Vector.app lockExpr exprs
                  | M.Dummy vs => Vector.app (fn r => markLock (M.litVar r, 3)) vs
              end) (!activeCons)

            (* Objective sign for each active root var (in minimization direction!) *)
            (* Note: CpObjectiveProto ALWAYS minimizes inner sum regardless of display scalingFactor! *)
            (* If objective has a target domain, lock objective vars so we don't jump outside obj domain. *)
            val objSign = Array.array (nv, 0) (* ~1 = prefer max, 0 = neutral, 1 = prefer min *)
            val () =
              case #objective view of
                M.NoObjective => ()
              | M.IntObjective {vars = ovs, coeffs = ocs, domain, ...} =>
                  let
                    val (vs', cs', _) = rewriteLinearTerms (!affineRel, doms, ovs, ocs, zero)
                    val k = Vector.length vs'
                    fun go i =
                      if i >= k then ()
                      else
                        let
                          val v = Vector.sub (vs', i)
                          val c = Vector.sub (cs', i)
                        in
                          if isSome domain then markLock (v, 3) else ();
                          Array.update (objSign, v, if c = zero then 0 else if IntInf.< (c, zero) then ~1 else 1);
                          go (i + 1)
                        end
                  in go 0 end
              | M.FloatObjective {vars = ovs, coeffs = ocs, maximize, ...} =>
                  let
                    val k = Vector.length ovs
                    val acc = Array.array (nv, 0.0)
                    fun go i =
                      if i >= k then ()
                      else
                        let
                          val r = Vector.sub (ovs, i)
                          val c0 = Vector.sub (ocs, i)
                          val c = if r >= 0 then c0 else ~c0
                          val {representative = rep, coeff, ...} = AffineRelation.get (M.litVar r, !affineRel)
                          val eff = c * intInfToReal coeff
                        in
                          Array.update (acc, rep, Array.sub (acc, rep) + eff);
                          go (i + 1)
                        end
                    val () = go 0
                    fun fill v =
                      if v >= nv then ()
                      else
                        let
                          val cv = Array.sub (acc, v)
                          val s =
                            if Real.== (cv, 0.0) then 0
                            else if (cv < 0.0) <> maximize then ~1 else 1
                        in Array.update (objSign, v, s); fill (v + 1) end
                  in fill 0 end

            fun elimLoop v =
              if v >= nv then ()
              else
                let
                  val relV = AffineRelation.get (v, !affineRel)
                  val d = Array.sub (doms, v)
                in
                  if #representative relV <> v orelse isSome (FdDomain.isSingleton d) then
                    elimLoop (v + 1)
                  else
                    let
                      val lk = Array.sub (lockArr, v)
                      val os = Array.sub (objSign, v)
                    in
                      if lk = 0 then
                        (* Completely unused in constraints *)
                        let val targetVal = if os < 0 then boundFinite (FdDomain.max d) else boundFinite (FdDomain.min d)
                        in
                          Array.update (doms, v, FdDomain.singleton targetVal);
                          elimCount := !elimCount + 1;
                          elimLoop (v + 1)
                        end
                      else if lk = 1 andalso os >= 0 then
                        (* Decreasing always feasible and objective prefers smaller *)
                        (Array.update (doms, v, FdDomain.singleton (boundFinite (FdDomain.min d)));
                         elimCount := !elimCount + 1;
                         elimLoop (v + 1))
                      else if lk = 2 andalso os <= 0 then
                        (* Increasing always feasible and objective prefers larger *)
                        (Array.update (doms, v, FdDomain.singleton (boundFinite (FdDomain.max d)));
                         elimCount := !elimCount + 1;
                         elimLoop (v + 1))
                      else elimLoop (v + 1)
                    end
                end
            val () = elimLoop 0
          in
            if !elimCount > 0 andalso !passesRun < maxP then runPasses (!passesRun) else ()
          end
        else ()

      (* Check assumptions against current domains *)
      val () =
        if not (isSome (!infeasReason)) then
          Vector.app (fn l =>
            case resolveLit (!affineRel, doms, l) of
              (SOME false, _) => failInfeas "assumption falsified during presolve"
            | _ => ()) (#assumptions view)
        else ()
    in
      case !infeasReason of
        SOME msg =>
          let
            val emptyPost : postsolve_stack = {
              origVars = nv,
              presolvedVars = 0,
              mapping = Vector.tabulate (nv, fn _ => PostFix zero)
            }
          in
            {status = TrivialInfeasible msg,
             model = M.withLimits (#limits opts, M.empty ()),
             postsolve = emptyPost,
             symmetry = NONE,
             stats = {
               passes = !passesRun,
               fixedVars = 0,
               substitutedVars = AffineRelation.numRelations (!affineRel),
               eliminatedVars = !elimCount,
               removedConstraints = !removedCons,
               probedTightenings = !probedTight,
               symmetryGenerators = 0,
               symmetryOrbitopes = 0,
               symmetryClausesAdded = 0
             }}
          end
      | NONE =>
          let
            (* Mark any root variable still referenced as a literal in active constraints so mapLit never sees ~1 *)
            val mustKeepLit = Array.array (nv, false)
            fun markLitKeep l =
              let
                val (_, l') = resolveLit (!affineRel, doms, l)
                val rep = #representative (AffineRelation.get (M.litVar l', !affineRel))
              in
                if rep >= 0 andalso rep < nv then Array.update (mustKeepLit, rep, true) else ()
              end
            val () = List.app (fn (_, spec) =>
              (Vector.app markLitKeep (#enforcementLiterals spec);
               case #kind spec of
                 M.BoolOr ls => Vector.app markLitKeep ls
               | M.BoolAnd ls => Vector.app markLitKeep ls
               | M.AtMostOne ls => Vector.app markLitKeep ls
               | M.ExactlyOne ls => Vector.app markLitKeep ls
               | M.BoolXor ls => Vector.app markLitKeep ls
               | M.Reservoir {activeLiterals, ...} => Vector.app markLitKeep activeLiterals
               | M.Circuit {literals, ...} => Vector.app markLitKeep literals
               | M.Routes {literals, ...} => Vector.app markLitKeep literals
               | M.Dummy vs => Vector.app markLitKeep vs
               | _ => ())) (!activeCons)

            (* Compact active variables and build exact postsolve_stack *)
            val oldToNew = Array.array (nv, ~1)
            val newVarsRev = ref ([] : M.int_var list)
            val nextNew = ref 0
            val fixedNow = ref 0

            fun assignNew v =
              if v >= nv then ()
              else
                let
                  val relV = AffineRelation.get (v, !affineRel)
                  val rep = #representative relV
                in
                  if rep <> v then assignNew (v + 1)
                  else
                    let val d = Array.sub (doms, v)
                    in
                      case FdDomain.isSingleton d of
                        SOME _ =>
                          (fixedNow := !fixedNow + 1;
                           if IntSet.member (protectedVars, v) orelse Array.sub (mustKeepLit, v) then
                             (* Keep protected assumption or literal-referenced variables even if fixed *)
                             let val id = !nextNew
                             in
                               nextNew := id + 1;
                               Array.update (oldToNew, v, id);
                               newVarsRev := {name = #name (Vector.sub (vars, v)), domain = d} :: !newVarsRev
                             end
                           else ();
                           assignNew (v + 1))
                      | NONE =>
                          let val id = !nextNew
                          in
                            nextNew := id + 1;
                            Array.update (oldToNew, v, id);
                            newVarsRev := {name = #name (Vector.sub (vars, v)), domain = d} :: !newVarsRev;
                            assignNew (v + 1)
                          end
                    end
                end
            val () = assignNew 0
            val presolvedN = !nextNew

            val postMap =
              Vector.tabulate (nv, fn v =>
                let
                  val {representative = rep, coeff, offset} = AffineRelation.get (v, !affineRel)
                  val repNew = Array.sub (oldToNew, rep)
                in
                  if repNew < 0 then
                    let val repVal = valOf (FdDomain.isSingleton (Array.sub (doms, rep)))
                    in PostFix (IntInf.+ (IntInf.* (coeff, repVal), offset)) end
                  else if coeff = one andalso offset = zero then PostKeep repNew
                  else PostAffine {repNew = repNew, coeff = coeff, offset = offset}
                end)

            val postStack : postsolve_stack = {
              origVars = nv,
              presolvedVars = presolvedN,
              mapping = postMap
            }

            (* Remap helpers from original var space to presolved var space *)
            fun mapLit l =
              let
                val (_, l') = resolveLit (!affineRel, doms, l)
                val v = M.litVar l'
                val newV = Array.sub (oldToNew, v)
              in
                if l' >= 0 then newV else M.notLit newV
              end

            fun mapExpr (e : M.linear_expr) : M.linear_expr =
              let
                val e' = rewriteExpr (!affineRel, doms, e)
                val vs' = Vector.map (fn r =>
                  let val newV = Array.sub (oldToNew, M.litVar r)
                  in if r >= 0 then newV else M.notLit newV end) (#vars e')
              in
                {vars = vs', coeffs = #coeffs e', offset = #offset e'}
              end

            (* Deduplicate constraints (when no interval indices exist to disturb) *)
            val oldConToNew = Array.array (nc, ~1)
            val finalConsRev = ref ([] : M.constraint_spec list)
            val nextConId = ref 0
            val seenConKeys = ref StringSet.empty

            fun remapConstraint (origId : int, spec : M.constraint_spec) : unit =
              let
                val enfs = Vector.map mapLit (#enforcementLiterals spec)
                fun mapIv id =
                  let val nid = Array.sub (oldConToNew, id)
                  in if nid >= 0 then nid else id end
                val kind' =
                  case #kind spec of
                    M.BoolOr ls => M.BoolOr (Vector.map mapLit ls)
                  | M.BoolAnd ls => M.BoolAnd (Vector.map mapLit ls)
                  | M.AtMostOne ls => M.AtMostOne (Vector.map mapLit ls)
                  | M.ExactlyOne ls => M.ExactlyOne (Vector.map mapLit ls)
                  | M.BoolXor ls => M.BoolXor (Vector.map mapLit ls)
                  | M.Linear {vars = vs, coeffs = cs, domain} =>
                      let
                        val (vs1, cs1, off) = rewriteLinearTerms (!affineRel, doms, vs, cs, zero)
                        val vs2 = Vector.map (fn v => Array.sub (oldToNew, v)) vs1
                      in M.Linear {vars = vs2, coeffs = cs1, domain = FdDomain.shift (domain, IntInf.~ off)} end
                  | M.IntProd {target, exprs} => M.IntProd {target = mapExpr target, exprs = Vector.map mapExpr exprs}
                  | M.IntDiv {target, exprs} => M.IntDiv {target = mapExpr target, exprs = Vector.map mapExpr exprs}
                  | M.IntMod {target, exprs} => M.IntMod {target = mapExpr target, exprs = Vector.map mapExpr exprs}
                  | M.LinMax {target, exprs} => M.LinMax {target = mapExpr target, exprs = Vector.map mapExpr exprs}
                  | M.AllDiff es => M.AllDiff (Vector.map mapExpr es)
                  | M.Element {index, target, exprs} =>
                      M.Element {index = mapExpr index, target = mapExpr target, exprs = Vector.map mapExpr exprs}
                  | M.Interval {start, endExpr, size} =>
                      M.Interval {start = mapExpr start, endExpr = mapExpr endExpr, size = mapExpr size}
                  | M.NoOverlap ivs => M.NoOverlap (Vector.map mapIv ivs)
                  | M.NoOverlap2D {xIntervals, yIntervals} =>
                      M.NoOverlap2D {xIntervals = Vector.map mapIv xIntervals, yIntervals = Vector.map mapIv yIntervals}
                  | M.Cumulative {capacity, intervals, demands} =>
                      M.Cumulative {capacity = mapExpr capacity, intervals = Vector.map mapIv intervals,
                                    demands = Vector.map mapExpr demands}
                  | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
                      M.Reservoir {minLevel = minLevel, maxLevel = maxLevel,
                                   timeExprs = Vector.map mapExpr timeExprs,
                                   levelChanges = Vector.map mapExpr levelChanges,
                                   activeLiterals = Vector.map mapLit activeLiterals}
                  | M.Circuit {tails, heads, literals} =>
                      M.Circuit {tails = tails, heads = heads, literals = Vector.map mapLit literals}
                  | M.Routes {tails, heads, literals, dimensions} =>
                      M.Routes {tails = tails, heads = heads, literals = Vector.map mapLit literals,
                                dimensions = Vector.map (fn ds => Vector.map mapExpr ds) dimensions}
                  | M.Table {exprs, values, negated} =>
                      M.Table {exprs = Vector.map mapExpr exprs, values = values, negated = negated}
                  | M.Inverse {direct, inverse} =>
                      M.Inverse {direct = Vector.map mapExpr direct, inverse = Vector.map mapExpr inverse}
                  | M.Automaton {startingState, finalStates, transitionTail, transitionHead, transitionLabel, exprs} =>
                      M.Automaton {startingState = startingState, finalStates = finalStates,
                                   transitionTail = transitionTail, transitionHead = transitionHead,
                                   transitionLabel = transitionLabel, exprs = Vector.map mapExpr exprs}
                  | M.Dummy vs => M.Dummy (Vector.map (fn r => Array.sub (oldToNew, M.litVar r)) vs)
                val spec' : M.constraint_spec = {name = #name spec, enforcementLiterals = enfs, kind = kind'}
                val idPerm = Vector.tabulate (presolvedN, fn i => i)
                val isDup =
                  if hasIntervalRefs then false
                  else
                    let val key = canonConstraintUnderPerm (idPerm, spec')
                    in
                      if StringSet.member (!seenConKeys, key) then true
                      else (seenConKeys := StringSet.add (!seenConKeys, key); false)
                    end
              in
                if isDup then removedCons := !removedCons + 1
                else
                  let val cid = !nextConId
                  in
                    nextConId := cid + 1;
                    Array.update (oldConToNew, origId, cid);
                    finalConsRev := spec' :: !finalConsRev
                  end
              end

            (* First pass assigns new constraint IDs for Intervals if present *)
            val () =
              if hasIntervalRefs then
                let
                  val idx = ref 0
                in
                  List.app (fn (origId, _) =>
                    (Array.update (oldConToNew, origId, !idx); idx := !idx + 1)) (!activeCons)
                end
              else ()
            val () = List.app remapConstraint (!activeCons)

            (* Remap objective *)
            val obj' =
              case #objective view of
                M.NoObjective => M.NoObjective
              | M.IntObjective {vars = ovs, coeffs = ocs, offset, scalingFactor, domain,
                                integerBeforeOffset, integerAfterOffset, integerScalingFactor} =>
                  let
                    val (vs1, cs1, off) = rewriteLinearTerms (!affineRel, doms, ovs, ocs, zero)
                    val vs2 = Vector.map (fn v => Array.sub (oldToNew, v)) vs1
                    val dom2 = Option.map (fn d => FdDomain.shift (d, IntInf.~ off)) domain
                  in
                    M.IntObjective {
                      vars = vs2,
                      coeffs = cs1,
                      offset = offset + intInfToReal off,
                      scalingFactor = scalingFactor,
                      domain = dom2,
                      integerBeforeOffset = IntInf.+ (integerBeforeOffset, off),
                      integerAfterOffset = integerAfterOffset,
                      integerScalingFactor = integerScalingFactor
                    }
                  end
              | M.FloatObjective {vars = ovs, coeffs = ocs, offset, maximize} =>
                  let
                    val acc = Array.array (presolvedN, 0.0)
                    val offAcc = ref offset
                    val k = Vector.length ovs
                    fun go i =
                      if i >= k then ()
                      else
                        let
                          val r = Vector.sub (ovs, i)
                          val c0 = Vector.sub (ocs, i)
                          val c = if r >= 0 then c0 else ~c0
                          val {representative = rep, coeff = ca, offset = oa} =
                            AffineRelation.get (M.litVar r, !affineRel)
                          val () = offAcc := !offAcc + c * intInfToReal oa
                          val repNew = Array.sub (oldToNew, rep)
                        in
                          if repNew < 0 then
                            let val vVal = valOf (FdDomain.isSingleton (Array.sub (doms, rep)))
                            in offAcc := !offAcc + c * intInfToReal (IntInf.* (ca, vVal)) end
                          else
                            Array.update (acc, repNew, Array.sub (acc, repNew) + c * intInfToReal ca);
                          go (i + 1)
                        end
                    val () = go 0
                    val terms =
                      let
                        fun collect (i, accL) =
                          if i >= presolvedN then List.rev accL
                          else
                            let val cv = Array.sub (acc, i)
                            in
                              if Real.== (cv, 0.0) then collect (i + 1, accL)
                              else collect (i + 1, (i, cv) :: accL)
                            end
                      in collect (0, []) end
                  in
                    M.FloatObjective {
                      vars = Vector.fromList (List.map #1 terms),
                      coeffs = Vector.fromList (List.map #2 terms),
                      offset = !offAcc,
                      maximize = maximize
                    }
                  end

            (* Remap search strategies *)
            val strats' =
              Vector.map (fn ds =>
                let
                  val es1 =
                    if Vector.length (#exprs ds) > 0 then Vector.map mapExpr (#exprs ds)
                    else
                      Vector.map (fn r => mapExpr (M.varExpr r)) (#variables ds)
                in
                  {variables = Vector.fromList [],
                   exprs = es1,
                   varSelection = #varSelection ds,
                   domainReduction = #domainReduction ds}
                end) (#searchStrategy view)

            (* Remap solution hint *)
            val hint' =
              case #solutionHint view of
                NONE => NONE
              | SOME {vars = hs, values = hvs} =>
                  let
                    val hMap = ref (IntMap.empty : IntInf.int IntMap.map)
                    val k = Vector.length hs
                    fun go i =
                      if i >= k then ()
                      else
                        let
                          val v = Vector.sub (hs, i)
                          val hv = Vector.sub (hvs, i)
                          val {representative = rep, coeff, offset} = AffineRelation.get (v, !affineRel)
                          val repNew = Array.sub (oldToNew, rep)
                        in
                          if repNew >= 0 then
                            let val (q, r) = IntInf.quotRem (IntInf.- (hv, offset), coeff)
                            in
                              if r = zero andalso not (IntMap.member (!hMap, repNew)) then
                                hMap := IntMap.insert (!hMap, repNew, q)
                              else ()
                            end
                          else ();
                          go (i + 1)
                        end
                    val () = go 0
                    val pairs = IntMap.toList (!hMap)
                  in
                    if List.null pairs then NONE
                    else SOME {vars = Vector.fromList (List.map #1 pairs),
                               values = Vector.fromList (List.map #2 pairs)}
                  end

            (* Remap assumptions *)
            val assumps' = Vector.map mapLit (#assumptions view)

            val baseModel =
              M.fromView {
                name = #name view,
                variables = Vector.fromList (List.rev (!newVarsRev)),
                constraints = Vector.fromList (List.rev (!finalConsRev)),
                objective = obj',
                searchStrategy = strats',
                solutionHint = hint',
                assumptions = assumps',
                symmetry = NONE,
                limits = #limits opts
              }

            (* Symmetry detection and lex-leader symmetry breaking *)
            val (finalModel, symOpt, nSymGen, nSymOrb, nSymAdded) =
              if #enableSymmetry opts andalso not (#keepAllSolutions opts)
                 andalso Vector.length assumps' = 0 andalso presolvedN >= 2 then
                let
                  val (symInfo, varPerms) = detectSymmetryWithPerms (#limits opts, baseModel)
                  val nGen = Vector.length (#permutations symInfo)
                  val nOrb = Vector.length (#orbitopes symInfo)
                  val pVars = #variables (M.inspect baseModel)
                  fun isBoolP v = FdDomain.subset (#domain (Vector.sub (pVars, v)), boolDom)
                  val added = ref 0
                  val mRef = ref baseModel
                  val seenSymKey = ref StringSet.empty

                  fun addSymLin (vs : int list, cs : IntInf.int list) =
                    let
                      val key =
                        String.concatWith ","
                          (ListPair.map (fn (v, c) => Int.toString v ^ ":" ^ IntInf.toString c) (vs, cs))
                    in
                      if StringSet.member (!seenSymKey, key) then ()
                      else
                        (seenSymKey := StringSet.add (!seenSymKey, key);
                         let
                           val (_, m2) =
                             M.addLinear {
                               vars = vs,
                               coeffs = cs,
                               domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite zero)
                             } (!mRef)
                         in
                           mRef := m2;
                           added := !added + 1
                         end)
                    end

                  fun breakPerm (p : int vector) =
                    if isInvolution p then
                      let
                        val pairs = involutionPairs p
                        val boolPairs =
                          List.filter (fn (u, v) => isBoolP u andalso isBoolP v) pairs
                      in
                        case pairs of
                          [] => ()
                        | (u0, v0) :: _ =>
                            if List.length pairs = List.length boolPairs andalso List.length boolPairs >= 2 then
                              (* Exact B-bit lex-leader inequality for Boolean involution *)
                              let
                                val takeB = Int.min (8, List.length boolPairs)
                                val top = List.take (boolPairs, takeB)
                                fun build ([], _, vsAcc, csAcc) = (List.rev vsAcc, List.rev csAcc)
                                  | build ((u, v) :: rest, w, vsAcc, csAcc) =
                                      build (rest, IntInf.quot (w, two),
                                             v :: u :: vsAcc, IntInf.~ w :: w :: csAcc)
                                val initW = IntInf.pow (two, takeB - 1)
                                val (vsL, csL) = build (top, initW, [], [])
                              in
                                addSymLin (vsL, csL)
                              end
                            else
                              (* First moved coordinate lex-leader: x[u0] <= x[v0] *)
                              addSymLin ([u0, v0], [one, negOne])
                      end
                    else
                      (* Non-involution: find smallest moved index i0; x[i0] <= x[v] for all v in i0's cycle *)
                      let
                        fun findFirst i =
                          if i >= presolvedN then NONE
                          else if Vector.sub (p, i) <> i then SOME i
                          else findFirst (i + 1)
                      in
                        case findFirst 0 of
                          NONE => ()
                        | SOME i0 =>
                            let
                              fun walk cur =
                                if cur = i0 then ()
                                else (addSymLin ([i0, cur], [one, negOne]); walk (Vector.sub (p, cur)))
                            in walk (Vector.sub (p, i0)) end
                      end

                  val () = List.app breakPerm varPerms
                  val symOut = if nGen > 0 orelse nOrb > 0 then SOME symInfo else NONE
                  val mOut = M.setSymmetry symOut (!mRef)
                in
                  (mOut, symOut, nGen, nOrb, !added)
                end
              else
                (baseModel, NONE, 0, 0, 0)
          in
            {status = Reduced,
             model = finalModel,
             postsolve = postStack,
             symmetry = symOpt,
             stats = {
               passes = !passesRun,
               fixedVars = Int.max (0, !fixedNow - initFixed),
               substitutedVars = AffineRelation.numRelations (!affineRel),
               eliminatedVars = !elimCount,
               removedConstraints = !removedCons,
               probedTightenings = !probedTight,
               symmetryGenerators = nSymGen,
               symmetryOrbitopes = nSymOrb,
               symmetryClausesAdded = nSymAdded
             }}
          end
    end
end
