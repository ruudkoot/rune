(* Incremental dual/primal Simplex solver (Dutertre & de Moura 2006 / Holzbaur
   1995) with symbolic infinitesimals for strict inequalities, Bland's
   anti-cycling rule, trail-based checkpoint/restore, branch-and-bound MIP, and
   Gaussian + Fourier-Motzkin projection with redundancy elimination. *)

(* SimplexFn: incremental linear constraint solver parameterized by a field.

   Implements: SIMPLEX *)
functor SimplexFn (F : SIMPLEX_FIELD) :> SIMPLEX where type F.num = F.num =
struct
  structure F = F

  type var = int
  type lin = (F.num * var) list * F.num
  datatype rel = Eq | Le | Lt | Ge | Gt
  datatype opt_result = Unbounded | Infeasible | Optimal of F.num * bool
  type budget = {maxPivots : int, maxNodes : int, maxIneqs : int}

  val defaultBudget : budget =
    {maxPivots = 100000, maxNodes = 100000, maxIneqs = 50000}

  exception BudgetExceeded of string

  fun validateBudget ({maxPivots, maxNodes, maxIneqs} : budget) : unit =
    if Int.< (maxPivots, 0) orelse Int.< (maxNodes, 0) orelse Int.< (maxIneqs, 0) then
      raise Domain
    else ()

  fun checkLinFinite ((terms, const) : lin) : unit =
    if not (F.isFinite const) orelse not (List.all (fn (c, _) => F.isFinite c) terms) then
      raise Domain
    else ()

  (* Symbolic extended numbers v + k * eps with infinitesimal eps > 0. *)
  type ext = F.num * F.num

  val eZero : ext = (F.zero, F.zero)
  fun eOf (v : F.num) : ext = (v, F.zero)
  fun eAdd ((v1, k1) : ext, (v2, k2) : ext) : ext = (F.add (v1, v2), F.add (k1, k2))
  fun eSub ((v1, k1) : ext, (v2, k2) : ext) : ext = (F.sub (v1, v2), F.sub (k1, k2))
  fun eScale (c : F.num, (v, k) : ext) : ext = (F.mul (c, v), F.mul (c, k))
  fun eCompare ((v1, k1) : ext, (v2, k2) : ext) : order =
    case F.compare (v1, v2) of
      EQUAL => F.compare (k1, k2)
    | ord => ord
  fun eLt (a, b) = eCompare (a, b) = LESS
  fun eLe (a, b) = eCompare (a, b) <> GREATER
  fun eGt (a, b) = eCompare (a, b) = GREATER
  fun eGe (a, b) = eCompare (a, b) <> LESS
  fun extFinite ((v, k) : ext) : bool = F.isFinite v andalso F.isFinite k

  val fNegOne : F.num = F.neg F.one

  fun fromIntInf (n : IntInf.int) : F.num =
    let
      val z0 = IntInf.fromInt 0
      val z1 = IntInf.fromInt 1
      fun go k =
        if IntInf.compare (k, z0) = EQUAL then F.zero
        else
          let
            val half = go (IntInf.~>> (k, 0w1))
            val dbl = F.add (half, half)
          in
            if IntInf.compare (IntInf.andb (k, z1), z0) = EQUAL then dbl
            else F.add (dbl, F.one)
          end
    in
      if Int.< (IntInf.sign n, 0) then F.neg (go (IntInf.~ n))
      else go n
    end

  fun flipRel Eq = Eq
    | flipRel Le = Ge
    | flipRel Lt = Gt
    | flipRel Ge = Le
    | flipRel Gt = Lt

  (* Sparse sorted linear rows: strictly ascending by var, all coeffs non-zero. *)
  type row = (var * F.num) list
  type raw_lin = row * F.num

  fun toPublicLin ((r, c) : raw_lin) : lin =
    (List.map (fn (v, a) => (a, v)) r, c)

  fun lookupRow ([] : row, _ : var) : F.num option = NONE
    | lookupRow ((v, c) :: rest, target) =
        if v = target then SOME c
        else if Int.< (v, target) then lookupRow (rest, target)
        else NONE

  fun removeRow ([] : row, _ : var) : row = []
    | removeRow ((v, c) :: rest, target) =
        if v = target then rest
        else if Int.< (v, target) then (v, c) :: removeRow (rest, target)
        else (v, c) :: rest

  fun scaleRow (s : F.num, r : row) : row =
    if F.isZero s then []
    else
      let
        fun go [] = []
          | go ((v, c) :: rest) =
              let val c' = F.mul (s, c)
              in if F.isZero c' then go rest else (v, c') :: go rest end
      in
        go r
      end

  fun divRow (d : F.num, r : row) : row =
    let
      fun go [] = []
        | go ((v, c) :: rest) =
            let val c' = F.div (c, d)
            in if F.isZero c' then go rest else (v, c') :: go rest end
    in
      go r
    end

  fun addScaledRow (r1 : row, s : F.num, r2 : row) : row =
    if F.isZero s then r1
    else
      let
        fun merge ([], []) = []
          | merge (xs, []) = xs
          | merge ([], ys) = scaleRow (s, ys)
          | merge ((v1, c1) :: xs, (v2, c2) :: ys) =
              if v1 = v2 then
                let val sum = F.add (c1, F.mul (s, c2))
                in if F.isZero sum then merge (xs, ys) else (v1, sum) :: merge (xs, ys) end
              else if Int.< (v1, v2) then
                (v1, c1) :: merge (xs, (v2, c2) :: ys)
              else
                let val c2' = F.mul (s, c2)
                in
                  if F.isZero c2' then merge ((v1, c1) :: xs, ys)
                  else (v2, c2') :: merge ((v1, c1) :: xs, ys)
                end
      in
        merge (r1, r2)
      end

  fun insertTerm (v : var, c : F.num, r : row) : row =
    if F.isZero c then r
    else
      let
        fun go [] = [(v, c)]
          | go ((u, d) :: rest) =
              if v = u then
                let val sum = F.add (c, d)
                in if F.isZero sum then rest else (u, sum) :: rest end
              else if Int.< (v, u) then (v, c) :: (u, d) :: rest
              else (u, d) :: go rest
      in
        go r
      end

  fun rowFinite (r : row) : bool =
    List.all (fn (_, c) => F.isFinite c) r

  fun normalizeTerms (terms : (F.num * var) list) : row =
    let
      val sorted = ListSort.sort (fn ((_, v1), (_, v2)) => Int.compare (v1, v2)) terms
      fun combine ([], acc) = List.rev acc
        | combine ((c, v) :: rest, []) =
            if F.isZero c then combine (rest, [])
            else combine (rest, [(v, c)])
        | combine ((c, v) :: rest, (v0, c0) :: acc) =
            if v = v0 then
              let val sum = F.add (c0, c)
              in if F.isZero sum then combine (rest, acc) else combine (rest, (v0, sum) :: acc) end
            else if F.isZero c then
              combine (rest, (v0, c0) :: acc)
            else
              combine (rest, (v, c) :: (v0, c0) :: acc)
    in
      combine (sorted, [])
    end

  datatype trail_entry =
      TrailLower of var * ext option
    | TrailUpper of var * ext option
    | TrailAllocVar
    | TrailSetInfeasible

  type state = {
    cap : int ref,
    nVars : int ref,
    isBasic : bool array ref,
    rows : row array ref,
    lower : ext option array ref,
    upper : ext option array ref,
    beta : ext array ref,
    feasible : bool ref,
    trail : trail_entry list ref,
    trailLen : int ref
  }

  fun create () : state =
    let
      val c = 16
    in
      {cap = ref c,
       nVars = ref 0,
       isBasic = ref (Array.array (c, false)),
       rows = ref (Array.array (c, [])),
       lower = ref (Array.array (c, NONE)),
       upper = ref (Array.array (c, NONE)),
       beta = ref (Array.array (c, eZero)),
       feasible = ref true,
       trail = ref [],
       trailLen = ref 0}
    end

  fun pushTrail (st : state, entry : trail_entry) : unit =
    (#trail st := entry :: !(#trail st);
     #trailLen st := Int.+ (!(#trailLen st), 1))

  fun ensureCap (st : state, needed : int) : unit =
    let
      val cur = !(#cap st)
    in
      if Int.<= (needed, cur) then ()
      else
        let
          fun nextCap c = if Int.>= (c, needed) then c else nextCap (Int.* (c, 2))
          val nc = nextCap (Int.* (cur, 2))
          fun grow (arr, init) =
            Array.tabulate (nc, fn i => if Int.< (i, cur) then Array.sub (arr, i) else init)
        in
          #isBasic st := grow (!(#isBasic st), false);
          #rows st := grow (!(#rows st), []);
          #lower st := grow (!(#lower st), NONE);
          #upper st := grow (!(#upper st), NONE);
          #beta st := grow (!(#beta st), eZero);
          #cap st := nc
        end
    end

  fun allocVar (st : state) : var =
    let
      val v = !(#nVars st)
      val () = ensureCap (st, Int.+ (v, 1))
    in
      Array.update (!(#isBasic st), v, false);
      Array.update (!(#rows st), v, []);
      Array.update (!(#lower st), v, NONE);
      Array.update (!(#upper st), v, NONE);
      Array.update (!(#beta st), v, eZero);
      #nVars st := Int.+ (v, 1);
      pushTrail (st, TrailAllocVar);
      v
    end

  fun freshVar (st : state) : var = allocVar st

  fun checkpoint (st : state) : int = !(#trailLen st)

  fun evalRow (st : state, r : row) : ext =
    let
      val betaArr = !(#beta st)
    in
      List.foldl (fn ((j, a), acc) => eAdd (acc, eScale (a, Array.sub (betaArr, j)))) eZero r
    end

  (* Update non-basic variable j to newVal and propagate delta to all basic rows. *)
  fun updateNonBasic (st : state, j : var, newVal : ext) : unit =
    if not (extFinite newVal) then raise Domain
    else
      let
        val betaArr = !(#beta st)
        val basicArr = !(#isBasic st)
        val rowsArr = !(#rows st)
        val n = !(#nVars st)
        val delta = eSub (newVal, Array.sub (betaArr, j))
        val () = if not (extFinite delta) then raise Domain else ()
        fun computeUpdates (r, acc) =
          if r = n then acc
          else if Array.sub (basicArr, r) then
            case lookupRow (Array.sub (rowsArr, r), j) of
              NONE => computeUpdates (Int.+ (r, 1), acc)
            | SOME a =>
                let val nextB = eAdd (Array.sub (betaArr, r), eScale (a, delta))
                in
                  if not (extFinite nextB) then raise Domain
                  else computeUpdates (Int.+ (r, 1), (r, nextB) :: acc)
                end
          else computeUpdates (Int.+ (r, 1), acc)
        val updates = computeUpdates (0, [])
      in
        Array.update (betaArr, j, newVal);
        List.app (fn (r, b) => Array.update (betaArr, r, b)) updates
      end

  (* Pivot basic variable i out of the basis and non-basic variable j into it.
     Preserves all tableau equations and the current assignment beta.
     Atomic with respect to non-finite / underflowed coefficients. *)
  fun pivot (st : state, i : var, j : var) : unit =
    let
      val basicArr = !(#isBasic st)
      val rowsArr = !(#rows st)
      val n = !(#nVars st)
      val rowI = Array.sub (rowsArr, i)
      val aij =
        case lookupRow (rowI, j) of
          SOME a => a
        | NONE => raise Fail "SimplexFn.pivot: zero pivot coefficient"
      val invAij = F.div (F.one, aij)
      val () =
        if not (F.isFinite invAij) orelse F.isZero invAij then raise Domain
        else ()
      val negInvAij = F.neg invAij
      val newRowJ = insertTerm (i, invAij, scaleRow (negInvAij, removeRow (rowI, j)))
      val () = if not (rowFinite newRowJ) then raise Domain else ()
      fun computeUpdates (r, acc) =
        if r = n then acc
        else if r <> i andalso r <> j andalso Array.sub (basicArr, r) then
          let val rowR = Array.sub (rowsArr, r)
          in
            case lookupRow (rowR, j) of
              NONE => computeUpdates (Int.+ (r, 1), acc)
            | SOME arj =>
                let val nr = addScaledRow (removeRow (rowR, j), arj, newRowJ)
                in
                  if not (rowFinite nr) then raise Domain
                  else computeUpdates (Int.+ (r, 1), (r, nr) :: acc)
                end
          end
        else computeUpdates (Int.+ (r, 1), acc)
      val updates = computeUpdates (0, [])
    in
      Array.update (basicArr, i, false);
      Array.update (rowsArr, i, []);
      Array.update (basicArr, j, true);
      Array.update (rowsArr, j, newRowJ);
      List.app (fn (r, nr) => Array.update (rowsArr, r, nr)) updates
    end

  (* Update non-basic j so basic i hits targetI, then pivot (i, j). *)
  fun pivotAndUpdate (st : state, i : var, j : var, targetI : ext) : unit =
    let
      val betaArr = !(#beta st)
      val rowsArr = !(#rows st)
      val aij =
        case lookupRow (Array.sub (rowsArr, i), j) of
          SOME a => a
        | NONE => raise Fail "SimplexFn.pivotAndUpdate: zero pivot coefficient"
      val invAij = F.div (F.one, aij)
      val () =
        if not (F.isFinite invAij) orelse F.isZero invAij then raise Domain
        else ()
      val theta = eScale (invAij, eSub (targetI, Array.sub (betaArr, i)))
      val newBetaJ = eAdd (Array.sub (betaArr, j), theta)
      val () = if not (extFinite newBetaJ) then raise Domain else ()
    in
      updateNonBasic (st, j, newBetaJ);
      pivot (st, i, j);
      Array.update (betaArr, i, targetI);
      let val bj = evalRow (st, Array.sub (rowsArr, j))
      in
        if not (extFinite bj) then raise Domain
        else Array.update (betaArr, j, bj)
      end
    end

  (* Dutertre-de Moura feasibility restoration with Bland's anti-cycling rule:
     always picks the smallest violating basic variable i and the smallest
     suitable non-basic variable j in row i. *)
  fun checkWithLimit (maxPivots : int, st : state) : bool =
    let
      val n = !(#nVars st)
      val basicArr = !(#isBasic st)
      val rowsArr = !(#rows st)
      val lowerArr = !(#lower st)
      val upperArr = !(#upper st)
      val betaArr = !(#beta st)

      fun findViolating i =
        if i = n then NONE
        else if not (Array.sub (basicArr, i)) then findViolating (Int.+ (i, 1))
        else
          let val bi = Array.sub (betaArr, i)
          in
            case Array.sub (lowerArr, i) of
              SOME l =>
                if eLt (bi, l) then SOME (i, true, l)
                else
                  (case Array.sub (upperArr, i) of
                     SOME u => if eGt (bi, u) then SOME (i, false, u) else findViolating (Int.+ (i, 1))
                   | NONE => findViolating (Int.+ (i, 1)))
            | NONE =>
                (case Array.sub (upperArr, i) of
                   SOME u => if eGt (bi, u) then SOME (i, false, u) else findViolating (Int.+ (i, 1))
                 | NONE => findViolating (Int.+ (i, 1)))
          end

      (* needIncrease = true => increase x_i; false => decrease x_i *)
      fun findSuitable (needIncrease : bool, [] : row) : var option = NONE
        | findSuitable (needIncrease, (j, aij) :: rest) =
            let
              val bj = Array.sub (betaArr, j)
              val pos = F.compare (aij, F.zero) = GREATER
              val wantIncJ = (needIncrease andalso pos) orelse (not needIncrease andalso not pos)
              val canMove =
                if wantIncJ then
                  (case Array.sub (upperArr, j) of NONE => true | SOME uj => eLt (bj, uj))
                else
                  (case Array.sub (lowerArr, j) of NONE => true | SOME lj => eGt (bj, lj))
            in
              if canMove then SOME j
              else findSuitable (needIncrease, rest)
            end

      fun loop (pivots : int) =
        case findViolating 0 of
          NONE => true
        | SOME (i, needInc, targetI) =>
            (case findSuitable (needInc, Array.sub (rowsArr, i)) of
               NONE => false
             | SOME j =>
                 if Int.>= (pivots, maxPivots) then
                   raise BudgetExceeded "Simplex: pivot budget exceeded"
                 else
                   (pivotAndUpdate (st, i, j, targetI); loop (Int.+ (pivots, 1))))
    in
      loop 0
    end

  fun recomputeBasicBetas (st : state) : unit =
    let
      val n = !(#nVars st)
      val basicArr = !(#isBasic st)
      val rowsArr = !(#rows st)
      val betaArr = !(#beta st)
      fun loop i =
        if i = n then ()
        else
          (if Array.sub (basicArr, i) then
             Array.update (betaArr, i, evalRow (st, Array.sub (rowsArr, i)))
           else ();
           loop (Int.+ (i, 1)))
    in
      loop 0
    end

  fun restore (st : state, mark : int) : unit =
    let
      val curLen = !(#trailLen st)
    in
      if Int.< (mark, 0) orelse Int.> (mark, curLen) then raise Domain
      else if mark = curLen then ()
      else
        let
          val oldNVars = !(#nVars st)
          val lowerArr = !(#lower st)
          val upperArr = !(#upper st)
          val basicArr = !(#isBasic st)
          val rowsArr = !(#rows st)
          val betaArr = !(#beta st)

          fun unwind (k, trail, allocs) =
            if k = mark then (trail, allocs)
            else
              case trail of
                [] => raise Domain
              | entry :: rest =>
                  let
                    val allocs' =
                      case entry of
                        TrailLower (v, old) => (Array.update (lowerArr, v, old); allocs)
                      | TrailUpper (v, old) => (Array.update (upperArr, v, old); allocs)
                      | TrailAllocVar => Int.+ (allocs, 1)
                      | TrailSetInfeasible => (#feasible st := true; allocs)
                  in
                    unwind (Int.- (k, 1), rest, allocs')
                  end

          val (newTrail, allocs) = unwind (curLen, !(#trail st), 0)
          val () = (#trail st := newTrail; #trailLen st := mark)
          val targetNVars = Int.- (oldNVars, allocs)

          (* Pivot any non-basic variable s >= targetNVars out of every basic row
             b < targetNVars, choosing the largest |a_{b, s}| for stability. *)
          fun findBestRowFor (s, b, best) =
            if b = targetNVars then best
            else if not (Array.sub (basicArr, b)) then findBestRowFor (s, Int.+ (b, 1), best)
            else
              case lookupRow (Array.sub (rowsArr, b), s) of
                NONE => findBestRowFor (s, Int.+ (b, 1), best)
              | SOME a =>
                  let
                    val mag = F.abs a
                    val best' =
                      case best of
                        NONE => SOME (b, mag)
                      | SOME (_, bestMag) =>
                          if F.compare (mag, bestMag) = GREATER then SOME (b, mag)
                          else best
                  in
                    findBestRowFor (s, Int.+ (b, 1), best')
                  end

          fun pivotOutNew () =
            let
              fun findNonBasic s =
                if Int.< (s, targetNVars) then NONE
                else if Array.sub (basicArr, s) then findNonBasic (Int.- (s, 1))
                else
                  case findBestRowFor (s, 0, NONE) of
                    NONE => findNonBasic (Int.- (s, 1))
                  | SOME (b, _) => SOME (b, s)
            in
              case findNonBasic (Int.- (oldNVars, 1)) of
                NONE => ()
              | SOME (b, s) => (pivot (st, b, s); pivotOutNew ())
            end

          val () = if Int.> (allocs, 0) then pivotOutNew () else ()

          fun clearRemoved s =
            if s = oldNVars then ()
            else
              (Array.update (basicArr, s, false);
               Array.update (rowsArr, s, []);
               Array.update (lowerArr, s, NONE);
               Array.update (upperArr, s, NONE);
               Array.update (betaArr, s, eZero);
               clearRemoved (Int.+ (s, 1)))

          val () = clearRemoved targetNVars
          val () = #nVars st := targetNVars
        in
          recomputeBasicBetas st
        end
    end

  fun assertLower (st : state, v : var, b : ext) : bool =
    let
      val lowerArr = !(#lower st)
      val upperArr = !(#upper st)
      val basicArr = !(#isBasic st)
      val betaArr = !(#beta st)
    in
      case Array.sub (lowerArr, v) of
        SOME l =>
          if eLe (b, l) then true
          else
            (case Array.sub (upperArr, v) of
               SOME u =>
                 if eGt (b, u) then false
                 else
                   (pushTrail (st, TrailLower (v, SOME l));
                    Array.update (lowerArr, v, SOME b);
                    if not (Array.sub (basicArr, v)) andalso eLt (Array.sub (betaArr, v), b) then
                      updateNonBasic (st, v, b)
                    else ();
                    true)
             | NONE =>
                 (pushTrail (st, TrailLower (v, SOME l));
                  Array.update (lowerArr, v, SOME b);
                  if not (Array.sub (basicArr, v)) andalso eLt (Array.sub (betaArr, v), b) then
                    updateNonBasic (st, v, b)
                  else ();
                  true))
      | NONE =>
          (case Array.sub (upperArr, v) of
             SOME u =>
               if eGt (b, u) then false
               else
                 (pushTrail (st, TrailLower (v, NONE));
                  Array.update (lowerArr, v, SOME b);
                  if not (Array.sub (basicArr, v)) andalso eLt (Array.sub (betaArr, v), b) then
                    updateNonBasic (st, v, b)
                  else ();
                  true)
           | NONE =>
               (pushTrail (st, TrailLower (v, NONE));
                Array.update (lowerArr, v, SOME b);
                if not (Array.sub (basicArr, v)) andalso eLt (Array.sub (betaArr, v), b) then
                  updateNonBasic (st, v, b)
                else ();
                true))
    end

  fun assertUpper (st : state, v : var, b : ext) : bool =
    let
      val lowerArr = !(#lower st)
      val upperArr = !(#upper st)
      val basicArr = !(#isBasic st)
      val betaArr = !(#beta st)
    in
      case Array.sub (upperArr, v) of
        SOME u =>
          if eGe (b, u) then true
          else
            (case Array.sub (lowerArr, v) of
               SOME l =>
                 if eLt (b, l) then false
                 else
                   (pushTrail (st, TrailUpper (v, SOME u));
                    Array.update (upperArr, v, SOME b);
                    if not (Array.sub (basicArr, v)) andalso eGt (Array.sub (betaArr, v), b) then
                      updateNonBasic (st, v, b)
                    else ();
                    true)
             | NONE =>
                 (pushTrail (st, TrailUpper (v, SOME u));
                  Array.update (upperArr, v, SOME b);
                  if not (Array.sub (basicArr, v)) andalso eGt (Array.sub (betaArr, v), b) then
                    updateNonBasic (st, v, b)
                  else ();
                  true))
      | NONE =>
          (case Array.sub (lowerArr, v) of
             SOME l =>
               if eLt (b, l) then false
               else
                 (pushTrail (st, TrailUpper (v, NONE));
                  Array.update (upperArr, v, SOME b);
                  if not (Array.sub (basicArr, v)) andalso eGt (Array.sub (betaArr, v), b) then
                    updateNonBasic (st, v, b)
                  else ();
                  true)
           | NONE =>
               (pushTrail (st, TrailUpper (v, NONE));
                Array.update (upperArr, v, SOME b);
                if not (Array.sub (basicArr, v)) andalso eGt (Array.sub (betaArr, v), b) then
                  updateNonBasic (st, v, b)
                else ();
                true))
    end

  fun assertBound (st : state, v : var, rel : rel, rhs : F.num) : bool =
    case rel of
      Le => assertUpper (st, v, (rhs, F.zero))
    | Lt => assertUpper (st, v, (rhs, fNegOne))
    | Ge => assertLower (st, v, (rhs, F.zero))
    | Gt => assertLower (st, v, (rhs, F.one))
    | Eq => assertLower (st, v, (rhs, F.zero)) andalso assertUpper (st, v, (rhs, F.zero))

  fun checkConstRel (c : F.num, rel : rel) : bool =
    case (F.compare (c, F.zero), rel) of
      (EQUAL, Eq) => true
    | (EQUAL, Le) => true
    | (EQUAL, Ge) => true
    | (LESS, Le) => true
    | (LESS, Lt) => true
    | (GREATER, Ge) => true
    | (GREATER, Gt) => true
    | _ => false

  (* Express normalized linear terms in terms of current non-basic variables. *)
  fun expressNonBasic (st : state, terms : row) : row =
    let
      val basicArr = !(#isBasic st)
      val rowsArr = !(#rows st)
    in
      List.foldl
        (fn ((v, c), acc) =>
          if Array.sub (basicArr, v) then addScaledRow (acc, c, Array.sub (rowsArr, v))
          else insertTerm (v, c, acc))
        []
        terms
    end

  fun addConstraintWithBudget (budget : budget) (st : state, (terms, const) : lin, rel : rel) : bool =
    let
      val () = validateBudget budget
      val n0 = !(#nVars st)
      val () =
        List.app
          (fn (_, v) => if Int.< (v, 0) orelse Int.>= (v, n0) then raise Subscript else ())
          terms
      val () = checkLinFinite (terms, const)
    in
      if not (!(#feasible st)) then false
      else
        let
          val norm = normalizeTerms terms
        in
          case norm of
            [] =>
              if checkConstRel (const, rel) then true
              else (pushTrail (st, TrailSetInfeasible); #feasible st := false; false)
          | _ =>
              let
                (* Snapshot current feasible assignment so rollback on failure
                   restores a valid feasible point in O(n) without extra pivots. *)
                val betaArr = !(#beta st)
                val savedBeta = Vector.tabulate (n0, fn i => Array.sub (betaArr, i))
                val innerMark = checkpoint st

                fun rollbackToMark () =
                  let
                    val () = restore (st, innerMark)
                    val curBeta = !(#beta st)
                    val basicArr = !(#isBasic st)
                    fun restoreNonBasic i =
                      if i = n0 then ()
                      else
                        (if not (Array.sub (basicArr, i)) then
                           Array.update (curBeta, i, Vector.sub (savedBeta, i))
                         else ();
                         restoreNonBasic (Int.+ (i, 1)))
                  in
                    restoreNonBasic 0;
                    recomputeBasicBetas st
                  end

                fun failConstraint () =
                  (rollbackToMark ();
                   pushTrail (st, TrailSetInfeasible);
                   #feasible st := false;
                   false)

                fun scaleRowAndConst (r : row, c : F.num) : row * F.num =
                  let
                    fun maxAbs ([], best) = best
                      | maxAbs ((_, a) :: rest, best) =
                          let val m = F.abs a
                          in
                            if F.compare (m, best) = GREATER then maxAbs (rest, m)
                            else maxAbs (rest, best)
                          end
                    val s = maxAbs (r, F.zero)
                  in
                    if F.isZero s then (r, c)
                    else
                      let
                        val c' = F.div (c, s)
                      in
                        if F.isFinite c'
                           andalso List.all (fn (_, a) =>
                             let val sa = F.div (a, s)
                             in F.isFinite sa andalso not (F.isZero sa) end) r
                        then (divRow (s, r), c')
                        else (r, c)
                      end
                  end

                val okBound =
                  (case norm of
                     [(v, c)] =>
                       let
                         val rhs = F.div (F.neg const, c)
                         val () = if not (F.isFinite rhs) then raise Domain else ()
                         val rel' = if F.compare (c, F.zero) = LESS then flipRel rel else rel
                       in
                         assertBound (st, v, rel', rhs)
                       end
                   | _ =>
                       let
                         val nbRow = expressNonBasic (st, norm)
                         val () = if not (rowFinite nbRow) then raise Domain else ()
                       in
                         case nbRow of
                           [] => checkConstRel (const, rel)
                         | [(j, c)] =>
                             let
                               val rhs = F.div (F.neg const, c)
                               val () = if not (F.isFinite rhs) then raise Domain else ()
                               val rel' = if F.compare (c, F.zero) = LESS then flipRel rel else rel
                             in
                               assertBound (st, j, rel', rhs)
                             end
                         | _ =>
                             let
                               val (scaledRow, scaledConst) = scaleRowAndConst (nbRow, const)
                               val initBeta = evalRow (st, scaledRow)
                               val () = if not (extFinite initBeta) then raise Domain else ()
                               val s = allocVar st
                               val basicArr = !(#isBasic st)
                               val rowsArr = !(#rows st)
                               val betaCur = !(#beta st)
                               val () = Array.update (basicArr, s, true)
                               val () = Array.update (rowsArr, s, scaledRow)
                               val () = Array.update (betaCur, s, initBeta)
                             in
                               assertBound (st, s, rel, F.neg scaledConst)
                             end
                       end)
                  handle e => (rollbackToMark (); raise e)
              in
                if okBound then
                  let
                    val sat = checkWithLimit (#maxPivots budget, st)
                      handle e => (rollbackToMark (); raise e)
                  in
                    if sat then true else failConstraint ()
                  end
                else failConstraint ()
              end
        end
    end

  fun addConstraint (st : state, lin : lin, rel : rel) : bool =
    addConstraintWithBudget defaultBudget (st, lin, rel)

  fun entailedWithBudget (budget : budget) (st : state, lin as (terms, const) : lin, rel : rel) : bool =
    let
      val () = validateBudget budget
      val n = !(#nVars st)
      val () =
        List.app
          (fn (_, v) => if Int.< (v, 0) orelse Int.>= (v, n) then raise Subscript else ())
          terms
      val () = checkLinFinite (terms, const)
    in
      if not (!(#feasible st)) then true
      else
        let
          fun negInfeasible negRel =
            let
              val m = checkpoint st
              val sat = addConstraintWithBudget budget (st, lin, negRel)
                handle e => (restore (st, m); raise e)
              val () = restore (st, m)
            in
              not sat
            end
        in
          case rel of
            Le => negInfeasible Gt
          | Lt => negInfeasible Ge
          | Ge => negInfeasible Lt
          | Gt => negInfeasible Le
          | Eq => negInfeasible Lt andalso negInfeasible Gt
        end
    end

  fun entailed (st : state, lin : lin, rel : rel) : bool =
    entailedWithBudget defaultBudget (st, lin, rel)

  (* Primal Simplex minimization over symbolic extended numbers with Bland's
     anti-cycling rule (smallest entering j and smallest leaving basic i). *)
  datatype leave_choice =
      FlipSelf of ext
    | PivotBasic of var * ext

  fun infWithBudget (budget : budget) (st : state, (terms, const) : lin) : opt_result =
    let
      val () = validateBudget budget
      val n = !(#nVars st)
      val () =
        List.app
          (fn (_, v) => if Int.< (v, 0) orelse Int.>= (v, n) then raise Subscript else ())
          terms
      val () = checkLinFinite (terms, const)
    in
      if not (!(#feasible st)) then Infeasible
      else
        let
          val norm = normalizeTerms terms
          val basicArr = !(#isBasic st)
        val rowsArr = !(#rows st)
        val lowerArr = !(#lower st)
        val upperArr = !(#upper st)
        val betaArr = !(#beta st)

        fun findEntering ([] : row) : (var * F.num * bool) option = NONE
          | findEntering ((j, dj) :: rest) =
              let
                val bj = Array.sub (betaArr, j)
              in
                case F.compare (dj, F.zero) of
                  LESS =>
                    let
                      val canInc =
                        case Array.sub (upperArr, j) of
                          NONE => true
                        | SOME uj => eLt (bj, uj)
                    in
                      if canInc then SOME (j, dj, true)
                      else findEntering rest
                    end
                | GREATER =>
                    let
                      val canDec =
                        case Array.sub (lowerArr, j) of
                          NONE => true
                        | SOME lj => eGt (bj, lj)
                    in
                      if canDec then SOME (j, dj, false)
                      else findEntering rest
                    end
                | EQUAL => findEntering rest
              end

        fun findLeaving (j : var, incJ : bool) : (ext * leave_choice) option =
          let
            val bj = Array.sub (betaArr, j)
            val initBest =
              if incJ then
                (case Array.sub (upperArr, j) of
                   NONE => NONE
                 | SOME uj => SOME (eSub (uj, bj), FlipSelf uj))
              else
                (case Array.sub (lowerArr, j) of
                   NONE => NONE
                 | SOME lj => SOME (eSub (bj, lj), FlipSelf lj))

            fun consider (candT, candChoice, best) =
              case best of
                NONE => SOME (candT, candChoice)
              | SOME (bestT, _) =>
                  if eLt (candT, bestT) then SOME (candT, candChoice)
                  else best

            fun scan (i, best) =
              if i = n then best
              else if not (Array.sub (basicArr, i)) then scan (Int.+ (i, 1), best)
              else
                case lookupRow (Array.sub (rowsArr, i), j) of
                  NONE => scan (Int.+ (i, 1), best)
                | SOME aij =>
                    let
                      val s = if incJ then aij else F.neg aij
                      val bi = Array.sub (betaArr, i)
                      val best' =
                        case F.compare (s, F.zero) of
                          GREATER =>
                            (case Array.sub (upperArr, i) of
                               NONE => best
                             | SOME ui =>
                                 let
                                   val diff = eSub (ui, bi)
                                   val t =
                                     if eLe (diff, eZero) then eZero
                                     else eScale (F.div (F.one, s), diff)
                                 in
                                   consider (t, PivotBasic (i, ui), best)
                                 end)
                        | LESS =>
                            (case Array.sub (lowerArr, i) of
                               NONE => best
                             | SOME li =>
                                 let
                                   val diff = eSub (bi, li)
                                   val t =
                                     if eLe (diff, eZero) then eZero
                                     else eScale (F.div (F.one, F.neg s), diff)
                                 in
                                   consider (t, PivotBasic (i, li), best)
                                 end)
                        | EQUAL => best
                    in
                      scan (Int.+ (i, 1), best')
                    end
          in
            scan (0, initBest)
          end

          val maxPivots = #maxPivots budget

          fun loop (obj : row, pivots : int) : opt_result =
            case findEntering obj of
              NONE =>
                let
                  val (v, k) = eAdd (evalRow (st, obj), eOf const)
                  val strict = F.compare (k, F.zero) = GREATER
                in
                  Optimal (v, strict)
                end
            | SOME (j, dj, incJ) =>
                (case findLeaving (j, incJ) of
                   NONE => Unbounded
                 | SOME (_, FlipSelf targetJ) =>
                     if Int.>= (pivots, maxPivots) then
                       raise BudgetExceeded "Simplex: pivot budget exceeded"
                     else
                       (updateNonBasic (st, j, targetJ); loop (obj, Int.+ (pivots, 1)))
                 | SOME (_, PivotBasic (i, targetI)) =>
                     if Int.>= (pivots, maxPivots) then
                       raise BudgetExceeded "Simplex: pivot budget exceeded"
                     else
                       let
                         val () = pivotAndUpdate (st, i, j, targetI)
                         val obj' = addScaledRow (removeRow (obj, j), dj, Array.sub (rowsArr, j))
                       in
                         loop (obj', Int.+ (pivots, 1))
                       end)
        in
          loop (expressNonBasic (st, norm), 0)
        end
    end

  fun inf (st : state, lin : lin) : opt_result =
    infWithBudget defaultBudget (st, lin)

  fun supWithBudget (budget : budget) (st : state, (terms, const) : lin) : opt_result =
    let
      val () = validateBudget budget
      val () = checkLinFinite (terms, const)
      val negLin = (List.map (fn (c, v) => (F.neg c, v)) terms, F.neg const)
    in
      case infWithBudget budget (st, negLin) of
        Unbounded => Unbounded
      | Infeasible => Infeasible
      | Optimal (v, strict) => Optimal (F.neg v, strict)
    end

  fun sup (st : state, lin : lin) : opt_result =
    supWithBudget defaultBudget (st, lin)

  fun fixedValue (st : state, v : var) : F.num option =
    if Int.< (v, 0) orelse Int.>= (v, !(#nVars st)) then raise Subscript
    else if not (!(#feasible st)) then NONE
    else
      let
        val lowerArr = !(#lower st)
        val upperArr = !(#upper st)
        val fastFixed =
          case (Array.sub (lowerArr, v), Array.sub (upperArr, v)) of
            (SOME (l, kl), SOME (u, ku)) =>
              if F.compare (l, u) = EQUAL andalso F.isZero kl andalso F.isZero ku then SOME l
              else NONE
          | _ => NONE
      in
        case fastFixed of
          SOME c => SOME c
        | NONE =>
            let val lin = ([(F.one, v)], F.zero)
            in
              case inf (st, lin) of
                Optimal (lo, false) =>
                  (case sup (st, lin) of
                     Optimal (hi, false) =>
                       if F.compare (lo, hi) = EQUAL then SOME lo else NONE
                   | _ => NONE)
              | _ => NONE
            end
      end

  fun minimize (st : state, (terms, const) : lin) : bool =
    case inf (st, (terms, const)) of
      Optimal (v, false) =>
        let
          val m = checkpoint st
          val ok = addConstraint (st, (terms, F.sub (const, v)), Eq)
            handle e => (restore (st, m); raise e)
        in
          if ok then true else (restore (st, m); false)
        end
    | _ => false

  fun maximize (st : state, (terms, const) : lin) : bool =
    case sup (st, (terms, const)) of
      Optimal (v, false) =>
        let
          val m = checkpoint st
          val ok = addConstraint (st, (terms, F.sub (const, v)), Eq)
            handle e => (restore (st, m); raise e)
        in
          if ok then true else (restore (st, m); false)
        end
    | _ => false

  (* Deduplicate a variable list preserving first-occurrence order. *)
  fun dedupVars (vs : var list) : var list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (v :: rest, seen, acc) =
            if IntSet.member (seen, v) then go (rest, seen, acc)
            else go (rest, IntSet.add (seen, v), v :: acc)
    in
      go (vs, IntSet.empty, [])
    end

  (* Branch-and-bound mixed-integer minimization. *)
  fun bbInfWithBudget (budget : budget) (st : state, intVars : var list, lin : lin, eps : F.num)
      : (F.num * (var * F.num) list) option =
    let
      val () = validateBudget budget
      val () = if not (F.isFinite eps) then raise Domain else ()
      val () = checkLinFinite lin
      val n0 = !(#nVars st)
      val () =
        List.app
          (fn v => if Int.< (v, 0) orelse Int.>= (v, n0) then raise Subscript else ())
          intVars
      val () =
        List.app
          (fn (_, v) => if Int.< (v, 0) orelse Int.>= (v, n0) then raise Subscript else ())
          (#1 lin)
    in
      if not (!(#feasible st)) then NONE
      else
        let
          val uniqInts = dedupVars intVars
          val epsPos = F.compare (eps, F.zero) = GREATER
          val half = F.div (F.one, F.add (F.one, F.one))
          val z1 = IntInf.fromInt 1
          val best : (F.num * bool * (var * F.num) list) option ref = ref NONE
          val maxNodes = #maxNodes budget
          val nodes = ref 0

        fun shouldPrune (lb : F.num, lbStrict : bool) : bool =
          case !best of
            NONE => false
          | SOME (bestVal, bestStrict, _) =>
              if epsPos then
                F.compare (lb, F.sub (bestVal, eps)) <> LESS
              else
                (case F.compare (lb, bestVal) of
                   GREATER => true
                 | LESS => false
                 | EQUAL => not bestStrict orelse lbStrict)

        (* Inspect an integer variable's extended value (v, k):
           exact integer iff F.isInt v andalso F.isZero k.
           Otherwise returns SOME (loInt, hiInt, distToHalf, preferLower). *)
        fun branchInfo (v : var) : (IntInf.int * IntInf.int * F.num * bool) option =
          let
            val (valV, epsV) = Array.sub (!(#beta st), v)
          in
            if F.isInt valV then
              case F.compare (epsV, F.zero) of
                EQUAL => NONE
              | GREATER =>
                  let val n = F.floor valV
                  in SOME (n, IntInf.+ (n, z1), half, false) end
              | LESS =>
                  let val n = F.floor valV
                  in SOME (IntInf.- (n, z1), n, half, true) end
            else
              let
                val fl = F.floor valV
                val cl = F.ceil valV
                val frac = F.sub (valV, fromIntInf fl)
                val dist = F.abs (F.sub (frac, half))
                val preferLower = F.compare (frac, half) <> GREATER
              in
                SOME (fl, cl, dist, preferLower)
              end
          end

        fun pickBranchVar () : (var * IntInf.int * IntInf.int * bool) option =
          let
            fun go ([], cur) =
                  Option.map (fn (v, fl, cl, _, pref) => (v, fl, cl, pref)) cur
              | go (v :: rest, cur) =
                  case branchInfo v of
                    NONE => go (rest, cur)
                  | SOME (fl, cl, dist, pref) =>
                      let
                        val cur' =
                          case cur of
                            NONE => SOME (v, fl, cl, dist, pref)
                          | SOME (_, _, _, bestDist, _) =>
                              if F.compare (dist, bestDist) = LESS then
                                SOME (v, fl, cl, dist, pref)
                              else cur
                      in
                        go (rest, cur')
                      end
          in
            go (uniqInts, NONE)
          end

        fun snapshotInts () : (var * F.num) list =
          let val betaArr = !(#beta st)
          in
            List.map
              (fn v =>
                let val (valV, _) = Array.sub (betaArr, v)
                in (v, fromIntInf (F.floor valV)) end)
              intVars
          end

        fun search () : unit =
          let
            val () = nodes := Int.+ (!nodes, 1)
            val () =
              if Int.> (!nodes, maxNodes) then
                raise BudgetExceeded "Simplex: branch-and-bound node budget exceeded"
              else ()
          in
            case infWithBudget budget (st, lin) of
              Infeasible => ()
            | Unbounded => ()
            | Optimal (lb, lbStrict) =>
                if shouldPrune (lb, lbStrict) then ()
                else
                  case pickBranchVar () of
                    NONE => best := SOME (lb, lbStrict, snapshotInts ())
                  | SOME (v, fl, cl, preferLower) =>
                      let
                        val cLo = ([(F.one, v)], F.neg (fromIntInf fl))
                        val cHi = ([(F.one, v)], F.neg (fromIntInf cl))
                        fun tryBranch (c, rel) =
                          let
                            val m = checkpoint st
                            val sat = addConstraintWithBudget budget (st, c, rel)
                              handle e => (restore (st, m); raise e)
                            val () =
                              (if sat then search () else ())
                              handle e => (restore (st, m); raise e)
                          in
                            restore (st, m)
                          end
                      in
                        if preferLower then
                          (tryBranch (cLo, Le); tryBranch (cHi, Ge))
                        else
                          (tryBranch (cHi, Ge); tryBranch (cLo, Le))
                      end
          end

        val rootMark = checkpoint st
        val () = search () handle e => (restore (st, rootMark); raise e)
        val () = restore (st, rootMark)
      in
        case !best of
          NONE => NONE
        | SOME (v, _, assign) => SOME (v, assign)
      end
    end

  fun bbInf (st : state, intVars : var list, lin : lin, eps : F.num)
      : (F.num * (var * F.num) list) option =
    bbInfWithBudget defaultBudget (st, intVars, lin, eps)

  (* ---- Projection (Gaussian elimination + Fourier-Motzkin + redundancy removal) ---- *)

  fun addLin ((t1, c1) : raw_lin, (t2, c2) : raw_lin) : raw_lin =
    (addScaledRow (t1, F.one, t2), F.add (c1, c2))

  fun scaleLin (s : F.num, (t, c) : raw_lin) : raw_lin =
    if F.isZero s then ([], F.zero)
    else (scaleRow (s, t), F.mul (s, c))

  fun divLin (d : F.num, (t, c) : raw_lin) : raw_lin =
    (divRow (d, t), F.div (c, d))

  (* Substitute x_v = expr (where expr does not mention v) into target. *)
  fun substVar (v : var, expr : raw_lin, (terms, c) : raw_lin) : raw_lin =
    case lookupRow (terms, v) of
      NONE => (terms, c)
    | SOME a =>
        let val rest = (removeRow (terms, v), c)
        in addLin (rest, scaleLin (a, expr)) end

  (* Solve eq = 0 for variable v (assuming v has nonzero coeff a in eq):
     x_v = -(1/a) * (eq - a * x_v). *)
  fun solveFor (v : var, (terms, c) : raw_lin) : raw_lin =
    case lookupRow (terms, v) of
      NONE => raise Fail "SimplexFn.solveFor: missing variable"
    | SOME a => divLin (F.neg a, (removeRow (terms, v), c))

  (* Normalize a linear expression so its leading coefficient has |c| = 1.
     For equalities (forcePos = true), make leading coefficient +1.
     For inequalities (forcePos = false), divide by |lead| > 0 to preserve <= / <. *)
  fun normLin (forcePos : bool, (terms, c) : raw_lin) : raw_lin =
    case terms of
      [] => ([], c)
    | (_, lead) :: _ =>
        divLin (if forcePos then lead else F.abs lead, (terms, c))

  fun rowEqual ([] : row, [] : row) : bool = true
    | rowEqual ((v1, c1) :: r1, (v2, c2) :: r2) =
        v1 = v2 andalso F.compare (c1, c2) = EQUAL andalso rowEqual (r1, r2)
    | rowEqual _ = false

  fun rowNegEqual ([] : row, [] : row) : bool = true
    | rowNegEqual ((v1, c1) :: r1, (v2, c2) :: r2) =
        v1 = v2 andalso F.compare (c1, F.neg c2) = EQUAL andalso rowNegEqual (r1, r2)
    | rowNegEqual _ = false

  fun compareVarSupport ([] : row, [] : row) : order = EQUAL
    | compareVarSupport ([], _ :: _) = LESS
    | compareVarSupport (_ :: _, []) = GREATER
    | compareVarSupport ((v1, _) :: r1, (v2, _) :: r2) =
        (case Int.compare (v1, v2) of
           EQUAL => compareVarSupport (r1, r2)
         | ord => ord)

  (* Deduplicate parallel inequalities (keeping the tightest bound for each
     normalized direction) and extract any opposite non-strict pairs that form
     an exact equality. Grouped by exact variable-index support. *)
  fun simplifyIneqs (ineqs : (raw_lin * bool) list) : raw_lin list * (raw_lin * bool) list =
    let
      val normed =
        List.mapPartial
          (fn ((terms, c), strict) =>
            case terms of
              [] => NONE
            | _ => SOME (normLin (false, (terms, c)), strict))
          ineqs
      val sorted =
        ListSort.sort
          (fn (((t1, _), _), ((t2, _), _)) => compareVarSupport (t1, t2))
          normed

      fun processGroup (group : (raw_lin * bool) list, eqAcc, ineqAcc) =
        let
          fun insert (((nt, nc), strict), acc) =
            let
              fun merge [] = [((nt, nc), strict)]
                | merge (((t', c'), s') :: rest) =
                    if rowEqual (nt, t') then
                      (* Larger constant is stronger for t + c <= 0. *)
                      case F.compare (nc, c') of
                        GREATER => ((nt, nc), strict) :: rest
                      | LESS => ((t', c'), s') :: rest
                      | EQUAL => ((t', c'), strict orelse s') :: rest
                    else ((t', c'), s') :: merge rest
            in
              merge acc
            end
          val deduped = List.foldl insert [] group

          fun findOpposite (_, _, []) = false
            | findOpposite (t, c, ((t', c'), s') :: rest) =
                if not s' andalso rowNegEqual (t, t') andalso F.isZero (F.add (c, c')) then true
                else findOpposite (t, c, rest)

          fun matchesEq (_, _, []) = false
            | matchesEq (t, c, (te, ce) :: rest) =
                if (rowEqual (t, te) andalso F.isZero (F.sub (c, ce)))
                   orelse (rowNegEqual (t, te) andalso F.isZero (F.add (c, ce)))
                then true
                else matchesEq (t, c, rest)

          fun splitEqs ([], gEqs, gIneqs) = (gEqs @ eqAcc, gIneqs @ ineqAcc)
            | splitEqs (((t, c), s) :: rest, gEqs, gIneqs) =
                if not s andalso matchesEq (t, c, gEqs) then
                  splitEqs (rest, gEqs, gIneqs)
                else if not s andalso findOpposite (t, c, rest) then
                  splitEqs (rest, normLin (true, (t, c)) :: gEqs, gIneqs)
                else
                  splitEqs (rest, gEqs, ((t, c), s) :: gIneqs)
        in
          splitEqs (deduped, [], [])
        end

      fun runGroups ([], eqAcc, ineqAcc) = (List.rev eqAcc, List.rev ineqAcc)
        | runGroups ((item as ((t0, _), _)) :: rest, eqAcc, ineqAcc) =
            let
              fun takeSame ([], grp) = (grp, [])
                | takeSame ((x as ((tx, _), _)) :: xs, grp) =
                    if compareVarSupport (t0, tx) = EQUAL then takeSame (xs, x :: grp)
                    else (grp, x :: xs)
              val (grp, rem) = takeSame (rest, [item])
              val (eqAcc', ineqAcc') = processGroup (grp, eqAcc, ineqAcc)
            in
              runGroups (rem, eqAcc', ineqAcc')
            end
    in
      runGroups (sorted, [], [])
    end

  (* Reduced Row Echelon Form over equalities (pivot variables strictly increasing). *)
  fun rrefEqs (eqs : raw_lin list) : raw_lin list =
    let
      fun elim (rawEqs : raw_lin list, pivots : (var * raw_lin) list) : (var * raw_lin) list =
        case rawEqs of
          [] => List.rev pivots
        | eq :: rest =>
            let
              (* Reduce eq by all existing pivots *)
              val eq' = List.foldl (fn ((pv, expr), cur) => substVar (pv, expr, cur)) eq pivots
            in
              case #1 eq' of
                [] => elim (rest, pivots)
              | (pv, _) :: _ =>
                  let
                    val normEq = normLin (true, eq')
                    val expr = solveFor (pv, normEq)
                    (* Back-substitute pv into earlier pivots to maintain RREF *)
                    val pivots' =
                      List.map
                        (fn (u, uExpr) => (u, substVar (pv, expr, uExpr)))
                        pivots
                  in
                    elim (rest, (pv, expr) :: pivots')
                  end
            end

      val pivots = ListSort.sort (fn ((v1, _), (v2, _)) => Int.compare (v1, v2)) (elim (eqs, []))
    in
      List.map
        (fn (pv, (rhsTerms, rhsC)) =>
          normLin (true, (insertTerm (pv, F.one, scaleRow (fNegOne, rhsTerms)), F.neg rhsC)))
        pivots
    end

  fun projectWithBudget (budget : budget) (st : state, keepVars : var list) : (lin * rel) list =
    let
      val () = validateBudget budget
      val n = !(#nVars st)
      val keep = dedupVars keepVars
      val () =
        List.app
          (fn v => if Int.< (v, 0) orelse Int.>= (v, n) then raise Subscript else ())
          keep
    in
      if not (!(#feasible st)) then [(([], F.zero), Lt)]
      else
        let
        val isKeep = Array.array (n, false)
        val () = List.app (fn v => Array.update (isKeep, v, true)) keep

        val basicArr = !(#isBasic st)
        val rowsArr = !(#rows st)
        val lowerArr = !(#lower st)
        val upperArr = !(#upper st)

        (* Step 1: Extract all tableau equations and variable bounds. *)
        fun extract (v, eqAcc, ineqAcc) =
          if v = n then (eqAcc, ineqAcc)
          else
            let
              val eqAcc1 =
                if Array.sub (basicArr, v) then
                  (insertTerm (v, F.one, scaleRow (fNegOne, Array.sub (rowsArr, v))), F.zero) :: eqAcc
                else eqAcc
              val (eqAcc2, ineqAcc2) =
                case (Array.sub (lowerArr, v), Array.sub (upperArr, v)) of
                  (SOME (l, kl), SOME (u, ku)) =>
                    if F.compare (l, u) = EQUAL andalso F.isZero kl andalso F.isZero ku then
                      (([(v, F.one)], F.neg l) :: eqAcc1, ineqAcc)
                    else
                      let
                        val i1 = (([(v, fNegOne)], l), not (F.isZero kl))
                        val i2 = (([(v, F.one)], F.neg u), not (F.isZero ku))
                      in
                        (eqAcc1, i1 :: i2 :: ineqAcc)
                      end
                | (SOME (l, kl), NONE) =>
                    (eqAcc1, (([(v, fNegOne)], l), not (F.isZero kl)) :: ineqAcc)
                | (NONE, SOME (u, ku)) =>
                    (eqAcc1, (([(v, F.one)], F.neg u), not (F.isZero ku)) :: ineqAcc)
                | (NONE, NONE) => (eqAcc1, ineqAcc)
            in
              extract (Int.+ (v, 1), eqAcc2, ineqAcc2)
            end

        val (initEqs, initIneqs) = extract (0, [], [])

        fun firstElimVar ([] : row) : var option = NONE
          | firstElimVar ((v, _) :: rest) =
              if not (Array.sub (isKeep, v)) then SOME v
              else firstElimVar rest

        (* Step 2: Gaussian elimination of all non-kept variables appearing in equalities. *)
        fun gaussElim (eqs : raw_lin list, ineqs : (raw_lin * bool) list) : raw_lin list * (raw_lin * bool) list =
          let
            fun findEqWithElim ([], skipped) = NONE
              | findEqWithElim (eq :: rest, skipped) =
                  case firstElimVar (#1 eq) of
                    SOME v => SOME (v, eq, List.revAppend (skipped, rest))
                  | NONE => findEqWithElim (rest, eq :: skipped)
          in
            case findEqWithElim (eqs, []) of
              NONE => (List.filter (fn (t, _) => not (List.null t)) eqs, ineqs)
            | SOME (v, eq, otherEqs) =>
                let
                  val expr = solveFor (v, eq)
                  val eqs' = List.map (fn e => substVar (v, expr, e)) otherEqs
                  val ineqs' = List.map (fn (l, s) => (substVar (v, expr, l), s)) ineqs
                in
                  gaussElim (eqs', ineqs')
                end
          end

        (* Step 3: Fourier-Motzkin elimination of remaining non-kept variables,
           choosing the variable with minimal |pos| * |neg| fill-in each round. *)
        fun collectElimVars (ineqs : (raw_lin * bool) list) : var list =
          let
            val seen = Array.array (n, false)
            fun mark [] = ()
              | mark (((t, _), _) :: rest) =
                  (List.app (fn (v, _) => if not (Array.sub (isKeep, v)) then Array.update (seen, v, true) else ()) t;
                   mark rest)
            val () = mark ineqs
            fun gather (v, acc) =
              if Int.< (v, 0) then acc
              else if Array.sub (seen, v) then gather (Int.- (v, 1), v :: acc)
              else gather (Int.- (v, 1), acc)
          in
            gather (Int.- (n, 1), [])
          end

        fun partitionVar (v : var, ineqs : (raw_lin * bool) list)
            : (raw_lin * bool) list * (raw_lin * bool) list * (raw_lin * bool) list =
          let
            fun go ([], pos, neg, zero) = (pos, neg, zero)
              | go (((t, c), s) :: rest, pos, neg, zero) =
                  case lookupRow (t, v) of
                    NONE => go (rest, pos, neg, ((t, c), s) :: zero)
                  | SOME a =>
                      if F.compare (a, F.zero) = GREATER then
                        go (rest, (divLin (a, (t, c)), s) :: pos, neg, zero)
                      else
                        go (rest, pos, (divLin (F.neg a, (t, c)), s) :: neg, zero)
          in
            go (ineqs, [], [], [])
          end

        val maxIneqs = #maxIneqs budget

        fun eliminateAll (eqs : raw_lin list, ineqs : (raw_lin * bool) list) : raw_lin list * (raw_lin * bool) list =
          let
            val (eqs1, ineqs1) = gaussElim (eqs, ineqs)
            val (newEqs, ineqs2) = simplifyIneqs ineqs1
            val () =
              if Int.> (List.length ineqs2, maxIneqs) then
                raise BudgetExceeded "Simplex: projection inequality budget exceeded"
              else ()
          in
            if not (List.null newEqs) then
              eliminateAll (newEqs @ eqs1, ineqs2)
            else
              case collectElimVars ineqs2 of
                [] => (eqs1, ineqs2)
              | evs =>
                  let
                    val posCnt = Array.array (n, 0)
                    val negCnt = Array.array (n, 0)
                    val () =
                      List.app
                        (fn ((t, _), _) =>
                          List.app
                            (fn (u, a) =>
                              if not (Array.sub (isKeep, u)) then
                                if F.compare (a, F.zero) = GREATER then
                                  Array.update (posCnt, u, Int.+ (Array.sub (posCnt, u), 1))
                                else
                                  Array.update (negCnt, u, Int.+ (Array.sub (negCnt, u), 1))
                              else ())
                            t)
                        ineqs2
                    fun score u =
                      IntInf.* (IntInf.fromInt (Array.sub (posCnt, u)),
                                IntInf.fromInt (Array.sub (negCnt, u)))
                    fun pickBest ([], cur) = #1 cur
                      | pickBest (u :: rest, (bv, bs)) =
                          let val s = score u
                          in if IntInf.< (s, bs) then pickBest (rest, (u, s)) else pickBest (rest, (bv, bs)) end
                    val v =
                      case evs of
                        v0 :: rest => pickBest (rest, (v0, score v0))
                      | [] => raise Fail "SimplexFn.project: impossible"
                    val (pos, neg, zero) = partitionVar (v, ineqs2)
                    val (combined, _) =
                      List.foldl
                        (fn ((lp, sp), accPair) =>
                          List.foldl
                            (fn ((ln, sn), (acc2, count)) =>
                              let val (rt, rc) = addLin (lp, ln)
                              in
                                if List.null rt then (acc2, count)
                                else
                                  let val count' = Int.+ (count, 1)
                                  in
                                    if Int.> (count', maxIneqs) then
                                      raise BudgetExceeded "Simplex: projection inequality budget exceeded"
                                    else
                                      (((rt, rc), sp orelse sn) :: acc2, count')
                                  end
                              end)
                            accPair
                            neg)
                        (zero, List.length zero)
                        pos
                  in
                    eliminateAll (eqs1, combined)
                  end
          end

        val (projEqs0, projIneqs0) = eliminateAll (initEqs, initIneqs)

        (* Step 4: Simplify over keepVars using a fresh local solver:
           RREF equalities -> detect implicit equalities -> substitute RREF
           into inequalities -> O(m log m) divide-and-conquer redundancy removal. *)
        val keepCount = List.length keep
        val varMap = Array.array (n, ~1)
        val () =
          let
            fun assign ([], _) = ()
              | assign (v :: rest, idx) = (Array.update (varMap, v, idx); assign (rest, Int.+ (idx, 1)))
          in
            assign (keep, 0)
          end

        fun remapLin ((t, c) : raw_lin) : lin =
          (List.map (fn (v, a) => (a, Array.sub (varMap, v))) t, c)

        val pSt = create ()
        val () =
          let fun mk 0 = () | mk k = (ignore (freshVar pSt); mk (Int.- (k, 1)))
          in mk keepCount end
        val () = List.app (fn e => ignore (addConstraintWithBudget budget (pSt, remapLin e, Eq))) projEqs0
        val () = List.app (fn (l, s) => ignore (addConstraintWithBudget budget (pSt, remapLin l, if s then Lt else Le))) projIneqs0

        (* Detect implicit equalities among non-strict inequalities *)
        val (extraEqs, remIneqs0) =
          List.foldr
            (fn ((l, s), (es, is)) =>
              if not s andalso entailedWithBudget budget (pSt, remapLin l, Eq) then (l :: es, is)
              else (es, (l, s) :: is))
            ([], [])
            projIneqs0

        fun reduceFinal (eqs0 : raw_lin list, ineqs0 : (raw_lin * bool) list)
            : raw_lin list * (raw_lin * bool) list =
          let
            val fEqs = rrefEqs eqs0
            val eqPivots =
              List.mapPartial
                (fn eq =>
                  case #1 eq of
                    [] => NONE
                  | (pv, _) :: _ => SOME (pv, solveFor (pv, eq)))
                fEqs
            val substIneqs =
              List.map
                (fn (l, s) =>
                  (List.foldl (fn ((pv, expr), cur) => substVar (pv, expr, cur)) l eqPivots, s))
                ineqs0
            val (extraEqs2, cleanIneqs) = simplifyIneqs substIneqs
          in
            if List.null extraEqs2 then (fEqs, cleanIneqs)
            else reduceFinal (extraEqs2 @ fEqs, cleanIneqs)
          end

        val (finalEqs, cleanIneqs) = reduceFinal (extraEqs @ projEqs0, remIneqs0)

        (* Divide-and-conquer redundancy elimination on cleanIneqs *)
        val rSt = create ()
        val () =
          let fun mk 0 = () | mk k = (ignore (freshVar rSt); mk (Int.- (k, 1)))
          in mk keepCount end
        val () = List.app (fn e => ignore (addConstraintWithBudget budget (rSt, remapLin e, Eq))) finalEqs

        fun filterRedundant (cs : (raw_lin * bool) list) : (raw_lin * bool) list =
          case cs of
            [] => []
          | [(l, s)] =>
              if entailedWithBudget budget (rSt, remapLin l, if s then Lt else Le) then []
              else [(l, s)]
          | _ =>
              let
                val mid = Int.div (List.length cs, 2)
                val left = List.take (cs, mid)
                val right = List.drop (cs, mid)
                val m1 = checkpoint rSt
                val () =
                  List.app
                    (fn (l, s) => ignore (addConstraintWithBudget budget (rSt, remapLin l, if s then Lt else Le)))
                    left
                val keptRight = filterRedundant right
                val () = restore (rSt, m1)
                val m2 = checkpoint rSt
                val () =
                  List.app
                    (fn (l, s) => ignore (addConstraintWithBudget budget (rSt, remapLin l, if s then Lt else Le)))
                    keptRight
                val keptLeft = filterRedundant left
                val () = restore (rSt, m2)
              in
                keptLeft @ keptRight
              end

        val finalIneqs = filterRedundant cleanIneqs

        (* Format each constraint canonically with positive leading coefficient. *)
        val eqOut = List.map (fn e => (toPublicLin (normLin (true, e)), Eq)) finalEqs
        val ineqOut =
          List.map
            (fn ((t, c), strict) =>
              case t of
                (_, lead) :: _ =>
                  if F.compare (lead, F.zero) = LESS then
                    (toPublicLin (normLin (true, (t, c))), if strict then Gt else Ge)
                  else
                    (toPublicLin (normLin (true, (t, c))), if strict then Lt else Le)
              | [] => (toPublicLin (t, c), if strict then Lt else Le))
            finalIneqs
      in
        eqOut @ ineqOut
      end
    end

  fun project (st : state, keepVars : var list) : (lin * rel) list =
    projectWithBudget defaultBudget (st, keepVars)
end
