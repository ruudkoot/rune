(* Invariant theory of finite matrix groups, finite permutation groups,
   abstract `RingCtx.group_ctx` representations, and linearly reductive
   algebraic groups (tori and `SL_n`), decoupled from `lib/math/group`.

   Covers non-modular (`p` not dividing `|G|`) Molien series, Reynolds
   operator, Kemper's optimal primary invariants (HSOP), Hironaka secondary
   invariants, fundamental invariants, modular (`p | |G|`) homogeneous linear
   algebra and Kemper/Symonds modular primary/secondary invariants (both
   Cohen-Macaulay and non-Cohen-Macaulay), Contejean-Devie toric Hilbert
   bases, and Derksen's algorithm with exact Weyl-complement Reynolds
   projection for reductive algebraic groups.

   Implements: INVAR_RING *)

structure InvarRing :> INVAR_RING =
struct
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  datatype 'a group_action =
      MatrixGroup of 'a MatCtx.mat list
    | PermGroup of Perm.t list
    | TorusAction of IntInf.int vector vector
    | SLAction of {dim : int, reps : 'a MatCtx.mat list}

  type 'a hironaka = {
    primary : 'a MPoly.mpoly list,
    secondary : 'a MPoly.mpoly list,
    irreducibleSecondary : 'a MPoly.mpoly list,
    isCohenMacaulay : bool
  }

  datatype 'a invar_ring = IR of {
    fctx : 'a RingCtx.field_ctx,
    spec : MPoly.ring_spec,
    numVars : int,
    action : 'a group_action
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1

  (* ---- General sorting and list utilities ---- *)

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l in merge (sort l1, sort l2) end
    in
      sort xs
    end

  fun dedupBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      val sorted = mergeSortBy cmp xs
      fun go ([], acc) = List.rev acc
        | go ([x], acc) = List.rev (x :: acc)
        | go (x :: (rest as y :: _), acc) =
            if cmp (x, y) = EQUAL then go (rest, acc)
            else go (rest, x :: acc)
    in
      go (sorted, [])
    end

  (* Pure functional AVL set parameterized by runtime comparator (immutable) *)
  datatype 'a avl =
      AvlE
    | AvlN of int * 'a avl * 'a * 'a avl

  fun avlHeight AvlE = 0
    | avlHeight (AvlN (h, _, _, _)) = h

  fun avlNode (l, v, r) =
    AvlN (1 + Int.max (avlHeight l, avlHeight r), l, v, r)

  fun avlBalance (l, v, r) =
    let val diff = avlHeight l - avlHeight r in
      if diff > 1 then
        case l of
          AvlN (_, ll, lv, lr) =>
            if avlHeight ll >= avlHeight lr then
              avlNode (ll, lv, avlNode (lr, v, r))
            else
              (case lr of
                 AvlN (_, lrl, lrv, lrr) =>
                   avlNode (avlNode (ll, lv, lrl), lrv, avlNode (lrr, v, r))
               | AvlE => avlNode (l, v, r))
        | AvlE => avlNode (l, v, r)
      else if diff < ~1 then
        case r of
          AvlN (_, rl, rv, rr) =>
            if avlHeight rr >= avlHeight rl then
              avlNode (avlNode (l, v, rl), rv, rr)
            else
              (case rl of
                 AvlN (_, rll, rlv, rlr) =>
                   avlNode (avlNode (l, v, rll), rlv, avlNode (rlr, rv, rr))
               | AvlE => avlNode (l, v, r))
        | AvlE => avlNode (l, v, r)
      else
        avlNode (l, v, r)
    end

  fun avlMember (cmp : 'a * 'a -> order) (t : 'a avl, x : 'a) : bool =
    case t of
      AvlE => false
    | AvlN (_, l, v, r) =>
        (case cmp (x, v) of
           EQUAL => true
         | LESS => avlMember cmp (l, x)
         | GREATER => avlMember cmp (r, x))

  fun avlInsert (cmp : 'a * 'a -> order) (t : 'a avl, x : 'a) : 'a avl * bool =
    case t of
      AvlE => (AvlN (1, AvlE, x, AvlE), true)
    | AvlN (_, l, v, r) =>
        (case cmp (x, v) of
           EQUAL => (t, false)
         | LESS =>
             let val (l', added) = avlInsert cmp (l, x) in
               if added then (avlBalance (l', v, r), true) else (t, false)
             end
         | GREATER =>
             let val (r', added) = avlInsert cmp (r, x) in
               if added then (avlBalance (l, v, r'), true) else (t, false)
             end)

  (* ---- Monomial and Spec Utilities ---- *)

  fun monoCompareLex (a : MPoly.mono, b : MPoly.mono) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun monoCompareGrevLex (a : MPoly.mono, b : MPoly.mono) : order =
    case Int.compare (monoDeg a, monoDeg b) of
      EQUAL =>
        let
          val n = Vector.length a
          fun go i =
            if i < 0 then EQUAL
            else
              case Int.compare (Vector.sub (b, i), Vector.sub (a, i)) of
                EQUAL => go (i - 1)
              | ord => ord
        in
          go (n - 1)
        end
    | ord => ord

  structure MonoMap = OrdMapFn (struct
    type ord_key = MPoly.mono
    val compare = monoCompareLex
  end)

  structure MonoSet = OrdSetFn (struct
    type ord_key = MPoly.mono
    val compare = monoCompareLex
  end)

  structure PermSet = OrdSetFn (struct
    type ord_key = Perm.t
    fun compare (a, b) =
      let
        val va = Perm.toImages a
        val vb = Perm.toImages b
        val na = Vector.length va
        val nb = Vector.length vb
      in
        case Int.compare (na, nb) of
          EQUAL =>
            let
              fun go i =
                if i >= na then EQUAL
                else
                  case Int.compare (Vector.sub (va, i), Vector.sub (vb, i)) of
                    EQUAL => go (i + 1)
                  | ord => ord
            in
              go 0
            end
        | ord => ord
      end
  end)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun unitMono (n : int, idx : int) : MPoly.mono =
    Vector.tabulate (n, fn i => if i = idx then 1 else 0)

  fun monoMul (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun monoMaxExp (m : MPoly.mono) : int =
    Vector.foldl Int.max 0 m

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    let
      val v1 = #vars s1
      val v2 = #vars s2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun go i = i >= n1 orelse (Vector.sub (v1, i) = Vector.sub (v2, i) andalso go (i + 1))
    in
      n1 = n2 andalso go 0
    end

  fun validateSpec (oper : string, sp : MPoly.ring_spec) : int =
    let
      val vs = #vars sp
      val n = Vector.length vs
      val () =
        if n < 1 then
          MathError.raiseError (MathError.Domain, oper, "polynomial ring must have at least 1 variable")
        else ()
      fun chk i =
        if i >= n then ()
        else
          let val vi = Vector.sub (vs, i) in
            if String.size vi = 0 then
              MathError.raiseError (MathError.Domain, oper, "variable name must be non-empty")
            else
              let
                fun dup j =
                  if j >= n then ()
                  else if Vector.sub (vs, j) = vi then
                    MathError.raiseError (MathError.Domain, oper, "duplicate variable name: " ^ vi)
                  else dup (j + 1)
              in
                dup (i + 1); chk (i + 1)
              end
          end
      val () = chk 0
    in
      n
    end

  fun makeFreshNames (existing : string vector, prefix : string, count : int) : string vector =
    let
      fun used (name : string, acc : string list) : bool =
        Vector.exists (fn v => v = name) existing orelse List.exists (fn v => v = name) acc
      fun gen (i, acc) =
        if i >= count then Vector.fromList (List.rev acc)
        else
          let
            fun tryK k =
              let
                val cand =
                  if k = 0 then prefix ^ Int.toString (i + 1)
                  else prefix ^ "_" ^ Int.toString k ^ "_" ^ Int.toString (i + 1)
              in
                if used (cand, acc) then tryK (k + 1) else cand
              end
          in
            gen (i + 1, tryK 0 :: acc)
          end
    in
      gen (0, [])
    end

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  (* ---- Matrix Utilities ---- *)

  fun validateSquareMat (oper : string, n : int, m : 'a MatCtx.mat) : unit =
    if Vector.length m <> n then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "expected " ^ Int.toString n ^ "x" ^ Int.toString n ^ " matrix, got "
        ^ Int.toString (Vector.length m) ^ " rows")
    else
      let
        fun chk i =
          if i >= n then ()
          else if Vector.length (Vector.sub (m, i)) <> n then
            MathError.raiseError (MathError.DimensionMismatch, oper,
              "ragged matrix row " ^ Int.toString i)
          else chk (i + 1)
      in
        chk 0
      end

  fun identityMat (rCtx : 'a RingCtx.ring_ctx, n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one rCtx else #zero rCtx))

  fun zeroMat (rCtx : 'a RingCtx.ring_ctx, n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn _ => Vector.tabulate (n, fn _ => #zero rCtx))

  fun matEqual (rCtx : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val n = Vector.length a
      fun rowEq i =
        if i >= n then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val m = Vector.length ra
            fun colEq j =
              j >= m orelse (#equal rCtx (Vector.sub (ra, j), Vector.sub (rb, j)) andalso colEq (j + 1))
          in
            m = Vector.length rb andalso colEq 0 andalso rowEq (i + 1)
          end
    in
      n = Vector.length b andalso rowEq 0
    end

  fun matCompare (rCtx : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : order =
    let
      val n = Vector.length a
      fun cmpRow i =
        if i >= n then EQUAL
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val m = Vector.length ra
            fun cmpCol j =
              if j >= m then cmpRow (i + 1)
              else
                case #compare rCtx (Vector.sub (ra, j), Vector.sub (rb, j)) of
                  EQUAL => cmpCol (j + 1)
                | ord => ord
          in
            cmpCol 0
          end
    in
      case Int.compare (n, Vector.length b) of
        EQUAL => cmpRow 0
      | ord => ord
    end

  fun isIdentityMat (rCtx : 'a RingCtx.ring_ctx, n : int, m : 'a MatCtx.mat) : bool =
    matEqual rCtx (m, identityMat (rCtx, n))

  fun isZeroMat (rCtx : 'a RingCtx.ring_ctx, m : 'a MatCtx.mat) : bool =
    Vector.all (fn row => Vector.all (fn c => #isZero rCtx c) row) m

  fun matScale (rCtx : 'a RingCtx.ring_ctx, s : 'a, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (fn row => Vector.map (fn c => #mul rCtx (s, c)) row) m

  fun matTrace (rCtx : 'a RingCtx.ring_ctx, m : 'a MatCtx.mat) : 'a =
    let
      val n = Vector.length m
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, #add rCtx (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, #zero rCtx)
    end

  fun matIsNilpotent (rCtx : 'a RingCtx.ring_ctx, n : int, m : 'a MatCtx.mat) : bool =
    let
      fun go (k, cur) =
        if isZeroMat (rCtx, cur) then true
        else if k >= n then false
        else go (k + 1, MatCtx.mul rCtx (cur, m))
    in
      go (1, m)
    end

  fun matLogUnipotent (fctx : 'a RingCtx.field_ctx, n : int, u : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val rCtx = #ring fctx
      val nilp = MatCtx.subMat rCtx (u, identityMat (rCtx, n))
      fun go (k, pwr, acc) =
        if k > n orelse isZeroMat (rCtx, pwr) then acc
        else
          let
            val coeff =
              let val invK = #inv fctx (#fromInt rCtx (IntInf.fromInt k)) in
                if k mod 2 = 1 then invK else #neg rCtx invK
              end
            val term = matScale (rCtx, coeff, pwr)
            val acc' = MatCtx.add rCtx (acc, term)
            val pwr' = MatCtx.mul rCtx (pwr, nilp)
          in
            go (k + 1, pwr', acc')
          end
    in
      go (1, nilp, zeroMat (rCtx, n))
    end

  (* Permutation matrix P(p) satisfying x * P(p) = (x_{1^p}, ..., x_{n^p}):
     entry (i, j) = 1 iff i = (j+1)^p - 1. *)
  fun permToMatrix (rCtx : 'a RingCtx.ring_ctx, n : int, p : Perm.t) : 'a MatCtx.mat =
    let
      val imgs = Vector.tabulate (n, fn j => Perm.apply (p, j + 1) - 1)
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if Vector.sub (imgs, j) = i then #one rCtx else #zero rCtx))
    end

  (* ---- Polynomial Helpers ---- *)

  fun polyIsHomogeneous (p : 'a MPoly.mpoly) : bool =
    case MPoly.toTerms p of
      [] => true
    | (_, m0) :: rest =>
        let val d0 = monoDeg m0 in
          List.all (fn (_, m) => monoDeg m = d0) rest
        end

  fun polyMonic (fctx : 'a RingCtx.field_ctx) (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val rCtx = #ring fctx
      val ts = MPoly.toTerms p
    in
      case ts of
        [] => p
      | _ =>
          let
            val sorted =
              mergeSortBy (fn ((_, m1), (_, m2)) =>
                case monoCompareGrevLex (m1, m2) of
                  GREATER => LESS
                | LESS => GREATER
                | EQUAL => EQUAL) ts
            val (lc, _) = List.hd sorted
          in
            if #equal rCtx (lc, #one rCtx) then p
            else MPoly.scale rCtx (#inv fctx lc, p)
          end
    end

  fun polySplitHomog (rCtx : 'a RingCtx.ring_ctx, p : 'a MPoly.mpoly) : 'a MPoly.mpoly list =
    let
      val sp = MPoly.spec p
      val grouped =
        List.foldl (fn ((c, m), mp) =>
          let
            val d = monoDeg m
            val cur = case IntMap.find (mp, d) of SOME xs => xs | NONE => []
          in
            IntMap.insert (mp, d, (c, m) :: cur)
          end) IntMap.empty (MPoly.toTerms p)
    in
      List.mapPartial (fn (_, ts) =>
        let val q = MPoly.fromTerms rCtx (sp, ts) in
          if MPoly.isZero q then NONE else SOME q
        end) (IntMap.toList grouped)
    end

  fun polyMaxExp (p : 'a MPoly.mpoly) : int =
    List.foldl (fn ((_, m), acc) => Int.max (acc, monoMaxExp m)) 0 (MPoly.toTerms p)

  fun polyNumTerms (p : 'a MPoly.mpoly) : int =
    List.length (MPoly.toTerms p)

  fun allMonosOfDegree (n : int, deg : int, limit : int) : MPoly.mono list option =
    if deg < 0 then SOME []
    else if deg = 0 then SOME [zeroMono n]
    else
      let
        exception CapHit
        fun gen (idx : int, rem : int, revPrefix : int list, cnt : int, acc : MPoly.mono list)
            : int * MPoly.mono list =
          if idx = n - 1 then
            let
              val cnt' = cnt + 1
              val () = if cnt' > limit then raise CapHit else ()
              val m = Vector.fromList (List.rev (rem :: revPrefix))
            in
              (cnt', m :: acc)
            end
          else
            let
              fun loop (e, cCur, aCur) =
                if e < 0 then (cCur, aCur)
                else
                  let val (cNext, aNext) = gen (idx + 1, rem - e, e :: revPrefix, cCur, aCur) in
                    loop (e - 1, cNext, aNext)
                  end
            in
              loop (rem, cnt, acc)
            end
      in
        let
          val (_, ms) = gen (0, deg, [], 0, [])
          val sorted =
            mergeSortBy (fn (a, b) =>
              case monoCompareGrevLex (a, b) of
                GREATER => LESS
              | LESS => GREATER
              | EQUAL => EQUAL) ms
        in
          SOME sorted
        end
        handle CapHit => NONE
      end

  (* ---- Incremental Sparse Linear Span Reducer (pure functional, immutable) ---- *)

  type 'a piv_row = ('a * MPoly.mono) list
  type 'a span_state = {
    pivots : 'a piv_row MonoMap.map,
    rank : int
  }

  val emptySpan : 'a span_state = {pivots = MonoMap.empty, rank = 0}

  fun sortTermsDesc (ts : ('a * MPoly.mono) list) : ('a * MPoly.mono) list =
    mergeSortBy (fn ((_, m1), (_, m2)) =>
      case monoCompareGrevLex (m1, m2) of
        GREATER => LESS
      | LESS => GREATER
      | EQUAL => EQUAL) ts

  fun subTermsDesc (rCtx : 'a RingCtx.ring_ctx)
        (a : ('a * MPoly.mono) list, scaleB : 'a, b : ('a * MPoly.mono) list)
        : ('a * MPoly.mono) list =
    let
      fun go ([], [], acc) = List.rev acc
        | go (xs, [], acc) = List.revAppend (acc, xs)
        | go ([], (cb, mb) :: bs, acc) =
            let val v = #neg rCtx (#mul rCtx (scaleB, cb)) in
              if #isZero rCtx v then go ([], bs, acc)
              else go ([], bs, (v, mb) :: acc)
            end
        | go ((ca, ma) :: as0, (cb, mb) :: bs0, acc) =
            (case monoCompareGrevLex (ma, mb) of
               GREATER => go (as0, (cb, mb) :: bs0, (ca, ma) :: acc)
             | LESS =>
                 let val v = #neg rCtx (#mul rCtx (scaleB, cb)) in
                   if #isZero rCtx v then go ((ca, ma) :: as0, bs0, acc)
                   else go ((ca, ma) :: as0, bs0, (v, mb) :: acc)
                 end
             | EQUAL =>
                 let val v = #sub rCtx (ca, #mul rCtx (scaleB, cb)) in
                   if #isZero rCtx v then go (as0, bs0, acc)
                   else go (as0, bs0, (v, ma) :: acc)
                 end)
    in
      go (a, b, [])
    end

  fun scaleTerms (rCtx : 'a RingCtx.ring_ctx, s : 'a, ts : ('a * MPoly.mono) list)
        : ('a * MPoly.mono) list =
    List.map (fn (c, m) => (#mul rCtx (s, c), m)) ts

  (* Reduce polynomial `p` against `st`; returns `(wasIndep, newState)`. *)
  fun spanInsertPoly (fctx : 'a RingCtx.field_ctx) (st : 'a span_state, p : 'a MPoly.mpoly)
        : bool * 'a span_state =
    let
      val rCtx = #ring fctx
      val pivs = #pivots st
      fun reduce [] = []
        | reduce (ts as (lc, lm) :: _) =
            (case MonoMap.find (pivs, lm) of
               NONE => ts
             | SOME pivRow => reduce (subTermsDesc rCtx (ts, lc, pivRow)))
      val rem = reduce (sortTermsDesc (MPoly.toTerms p))
    in
      case rem of
        [] => (false, st)
      | (lc, lm) :: _ =>
          let
            val normRow =
              if #equal rCtx (lc, #one rCtx) then rem
              else scaleTerms (rCtx, #inv fctx lc, rem)
          in
            (true, {pivots = MonoMap.insert (pivs, lm, normRow), rank = #rank st + 1})
          end
    end

  (* ---- Group Action Evaluation ---- *)

  fun applyMatrix (rCtx : 'a RingCtx.ring_ctx) (g : 'a MatCtx.mat, f : 'a MPoly.mpoly)
        : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec f
      val n = Vector.length (#vars sp)
      val () = validateSquareMat ("InvarRing.applyMatrix", n, g)
    in
      if MPoly.isZero f then f
      else
        let
          val idxs = Vector.tabulate (n, fn j => j)
          val repls =
            Vector.tabulate (n, fn j =>
              let
                fun collect (i, acc) =
                  if i >= n then acc
                  else
                    let val c = Vector.sub (Vector.sub (g, i), j) in
                      if #isZero rCtx c then collect (i + 1, acc)
                      else collect (i + 1, (c, unitMono (n, i)) :: acc)
                    end
              in
                MPoly.fromTerms rCtx (sp, collect (0, []))
              end)
        in
          MPoly.substVec rCtx (f, idxs, repls)
        end
    end

  fun applyPerm (rCtx : 'a RingCtx.ring_ctx) (p : Perm.t, f : 'a MPoly.mpoly)
        : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec f
      val n = Vector.length (#vars sp)
      val () =
        if Perm.degree p <> n then
          MathError.raiseError (MathError.DimensionMismatch, "InvarRing.applyPerm",
            "permutation degree " ^ Int.toString (Perm.degree p)
            ^ " does not match ring variables " ^ Int.toString n)
        else ()
    in
      if MPoly.isZero f then f
      else
        let
          val pInv = Perm.inv p
          val invIdx = Vector.tabulate (n, fn k => Perm.apply (pInv, k + 1) - 1)
          fun permMono (m : MPoly.mono) : MPoly.mono =
            Vector.tabulate (n, fn k => Vector.sub (m, Vector.sub (invIdx, k)))
          val newTerms = List.map (fn (c, m) => (c, permMono m)) (MPoly.toTerms f)
        in
          MPoly.fromTerms rCtx (sp, newTerms)
        end
    end

  (* Derivation D_M(f) = sum_{j=0}^{n-1} (sum_{i=0}^{n-1} M_{i,j} x_i) * df/dx_j *)
  fun applyDeriv (rCtx : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat, f : 'a MPoly.mpoly)
        : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec f
      val n = Vector.length (#vars sp)
      fun linCol j =
        let
          fun collect (i, acc) =
            if i >= n then acc
            else
              let val c = Vector.sub (Vector.sub (m, i), j) in
                if #isZero rCtx c then collect (i + 1, acc)
                else collect (i + 1, (c, unitMono (n, i)) :: acc)
              end
        in
          MPoly.fromTerms rCtx (sp, collect (0, []))
        end
      fun sumJ (j, acc) =
        if j >= n then acc
        else
          let
            val df = MPoly.deriv rCtx (f, j)
          in
            if MPoly.isZero df then sumJ (j + 1, acc)
            else
              let val lj = linCol j in
                if MPoly.isZero lj then sumJ (j + 1, acc)
                else sumJ (j + 1, MPoly.add rCtx (acc, MPoly.mul rCtx (lj, df)))
              end
          end
    in
      sumJ (0, MPoly.zero sp)
    end

  (* ---- SL_dim Lie Algebra Representation Descriptors ---- *)

  (* Canonical irreducible Sym^{n-1}(K^2) Lie algebra triple [M_E, M_F, M_H] *)
  fun symSl2LieGens (rCtx : 'a RingCtx.ring_ctx, n : int) : 'a MatCtx.mat list =
    let
      val m = n - 1
      val mE =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i = j + 1 then #fromInt rCtx (IntInf.fromInt (j + 1)) else #zero rCtx))
      val mF =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if j = i + 1 then #fromInt rCtx (IntInf.fromInt (m - j + 1)) else #zero rCtx))
      val mH =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i = j then #fromInt rCtx (IntInf.fromInt (m - 2 * i)) else #zero rCtx))
    in
      [mE, mF, mH]
    end

  (* k copies of standard defining representation of sl_d *)
  fun stdCopiesSlLieGens (rCtx : 'a RingCtx.ring_ctx, dim : int, copies : int) : 'a MatCtx.mat list =
    let
      val n = dim * copies
      fun blockMat (r : int, c : int, v : 'a) : 'a MatCtx.mat =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i div dim = j div dim andalso i mod dim = r andalso j mod dim = c
            then v else #zero rCtx))
      fun addOffDiag (i, j, acc) =
        if i >= dim then acc
        else if j >= dim then addOffDiag (i + 1, 0, acc)
        else if i = j then addOffDiag (i, j + 1, acc)
        else addOffDiag (i, j + 1, blockMat (i, j, #one rCtx) :: acc)
      fun addCartan (i, acc) =
        if i >= dim - 1 then acc
        else
          let
            val h =
              Vector.tabulate (n, fn r =>
                Vector.tabulate (n, fn c =>
                  if r <> c then #zero rCtx
                  else if r mod dim = i then #one rCtx
                  else if r mod dim = i + 1 then #neg rCtx (#one rCtx)
                  else #zero rCtx))
          in
            addCartan (i + 1, h :: acc)
          end
    in
      List.rev (addCartan (0, addOffDiag (0, 0, [])))
    end

  fun isLinearRepBlock (rCtx : 'a RingCtx.ring_ctx, dim : int, n : int, reps : 'a MatCtx.mat list) : bool =
    if List.length reps <> dim * dim then false
    else
      let
        val v = Vector.fromList reps
        fun get (i, j) = Vector.sub (v, i * dim + j)
        val diagSum =
          let
            fun go (i, acc) =
              if i >= dim then acc
              else go (i + 1, MatCtx.add rCtx (acc, get (i, i)))
          in
            go (0, zeroMat (rCtx, n))
          end
      in
        if not (isIdentityMat (rCtx, n, diagSum)) then false
        else
          let
            fun chk (i, j, k, l) =
              if i >= dim then true
              else if j >= dim then chk (i + 1, 0, 0, 0)
              else if k >= dim then chk (i, j + 1, 0, 0)
              else if l >= dim then chk (i, j, k + 1, 0)
              else
                let
                  val prod = MatCtx.mul rCtx (get (i, j), get (k, l))
                  val expect = if j = k then get (i, l) else zeroMat (rCtx, n)
                in
                  matEqual rCtx (prod, expect) andalso chk (i, j, k, l + 1)
                end
          in
            chk (0, 0, 0, 0)
          end
      end

  datatype 'a sl_rep_kind =
      SLSym2 of int                      (* Canonical Sym^{n-1}(K^2) *)
    | SLStdCopies of int * int           (* copies of standard SL_dim *)
    | SLLinearRep of 'a MatCtx.mat list  (* dim^2 matrices R_{ij} *)
    | SLLieReps of 'a MatCtx.mat list    (* Lie algebra matrices *)

  fun classifySLAction (fctx : 'a RingCtx.field_ctx, n : int, dim : int, reps : 'a MatCtx.mat list)
        : 'a sl_rep_kind * 'a MatCtx.mat list =
    let
      val rCtx = #ring fctx
    in
      case reps of
        [] =>
          if dim = 2 then
            (SLSym2 n, symSl2LieGens (rCtx, n))
          else
            let val copies = n div dim in
              (SLStdCopies (dim, copies), stdCopiesSlLieGens (rCtx, dim, copies))
            end
      | _ =>
          if isLinearRepBlock (rCtx, dim, n, reps) then
            let
              val v = Vector.fromList reps
              fun get (i, j) = Vector.sub (v, i * dim + j)
              fun off (i, j, acc) =
                if i >= dim then acc
                else if j >= dim then off (i + 1, 0, acc)
                else if i = j then off (i, j + 1, acc)
                else off (i, j + 1, get (i, j) :: acc)
              fun diag (i, acc) =
                if i >= dim - 1 then acc
                else diag (i + 1, MatCtx.subMat rCtx (get (i, i), get (i + 1, i + 1)) :: acc)
            in
              (SLLinearRep reps, List.rev (diag (0, off (0, 0, []))))
            end
          else
            (* Check if all reps are invertible unipotent matrices (U - I nilpotent) *)
            let
              val idM = identityMat (rCtx, n)
              val allUnip =
                List.all (fn m =>
                  not (#isZero rCtx (MatCtx.det fctx m))
                  andalso not (matEqual rCtx (m, idM))
                  andalso matIsNilpotent (rCtx, n, MatCtx.subMat rCtx (m, idM))) reps
            in
              if allUnip then
                let
                  val logs = List.map (fn u => matLogUnipotent (fctx, n, u)) reps
                in
                  (SLLieReps logs, logs)
                end
              else
                (SLLieReps reps, reps)
            end
    end

  (* ---- Construction and Inspection ---- *)

  fun init (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec, action : 'a group_action)
        : 'a invar_ring =
    let
      val n = validateSpec ("InvarRing.init", sp)
      val rCtx = #ring fctx
      val () =
        case action of
          MatrixGroup mats =>
            List.app (fn m =>
              let
                val () = validateSquareMat ("InvarRing.init", n, m)
                val d = MatCtx.det fctx m
              in
                if #isZero rCtx d then
                  MathError.raiseError (MathError.Domain, "InvarRing.init",
                    "matrix group generator must be invertible")
                else ()
              end) mats
        | PermGroup ps =>
            List.app (fn p =>
              if Perm.degree p <> n then
                MathError.raiseError (MathError.DimensionMismatch, "InvarRing.init",
                  "permutation degree " ^ Int.toString (Perm.degree p)
                  ^ " does not match ring variables " ^ Int.toString n)
              else ()) ps
        | TorusAction weights =>
            Vector.app (fn row =>
              if Vector.length row <> n then
                MathError.raiseError (MathError.DimensionMismatch, "InvarRing.init",
                  "torus weight row length " ^ Int.toString (Vector.length row)
                  ^ " does not match ring variables " ^ Int.toString n)
              else ()) weights
        | SLAction {dim, reps} =>
            let
              val () =
                if dim < 2 then
                  MathError.raiseError (MathError.Domain, "InvarRing.init",
                    "SLAction dim must be >= 2")
                else ()
            in
              case reps of
                [] =>
                  if dim = 2 orelse (n mod dim = 0) then ()
                  else
                    MathError.raiseError (MathError.DimensionMismatch, "InvarRing.init",
                      "SLAction with empty reps requires dim = 2 or dim dividing numVars")
              | _ =>
                  List.app (fn m => validateSquareMat ("InvarRing.init", n, m)) reps
            end
    in
      IR {fctx = fctx, spec = sp, numVars = n, action = action}
    end

  fun fromGroupCtx (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
                    gCtx : 'g RingCtx.group_ctx, gens : 'g list,
                    toMatrix : 'g -> 'a MatCtx.mat) : 'a invar_ring =
    let
      val n = validateSpec ("InvarRing.fromGroupCtx", sp)
      val rCtx = #ring fctx
      val idM = toMatrix (#identity gCtx)
      val () = validateSquareMat ("InvarRing.fromGroupCtx", n, idM)
      val () =
        if isIdentityMat (rCtx, n, idM) then ()
        else
          MathError.raiseError (MathError.Domain, "InvarRing.fromGroupCtx",
            "representation does not map group identity to identity matrix")
      val mats = List.map toMatrix gens
    in
      init (fctx, sp, MatrixGroup mats)
    end

  fun spec (IR {spec = sp, ...}) : MPoly.ring_spec = sp

  fun isFiniteGroup (IR {action, ...}) : bool =
    case action of
      MatrixGroup _ => true
    | PermGroup _ => true
    | TorusAction _ => false
    | SLAction _ => false

  (* ---- Bounded Finite Group Enumeration ---- *)

  fun groupOrderCap (bdg : budget) : int =
    Int.max (1, Int.min (#maxIters (#math bdg), Int.max (256, #maxSPolys bdg * 4)))

  fun enumeratePerms (bdg : budget, n : int, gens : Perm.t list) : Perm.t list option =
    let
      val cap = groupOrderCap bdg
      val idP = Perm.identity n
      val gensClean = List.filter (fn p => not (Perm.isIdentity p)) gens
      fun bfs ([], _, acc) = SOME (List.rev acc)
        | bfs (cur :: queue, seen, acc) =
            let
              fun step ([], q, s, a, cnt) = (q, s, a, cnt, true)
                | step (g :: gs, q, s, a, cnt) =
                    let val nxt = Perm.compose (cur, g) in
                      if PermSet.member (s, nxt) then step (gs, q, s, a, cnt)
                      else if cnt >= cap then (q, s, a, cnt, false)
                      else step (gs, q @ [nxt], PermSet.add (s, nxt), nxt :: a, cnt + 1)
                    end
              val (q', s', a', _, ok) = step (gensClean, queue, seen, acc, List.length acc)
            in
              if ok then bfs (q', s', a') else NONE
            end
    in
      bfs ([idP], PermSet.singleton idP, [idP])
    end

  fun enumerateMats (bdg : budget, fctx : 'a RingCtx.field_ctx, n : int, gens : 'a MatCtx.mat list)
        : 'a MatCtx.mat list option =
    let
      val rCtx = #ring fctx
      val cap = groupOrderCap bdg
      val cmp = matCompare rCtx
      val idM = identityMat (rCtx, n)
      val gensClean = List.filter (fn m => not (matEqual rCtx (m, idM))) gens
      val (seen0, _) = avlInsert cmp (AvlE, idM)
      fun bfs ([], _, acc, _) = SOME (List.rev acc)
        | bfs (cur :: queue, seen, acc, cnt) =
            let
              fun step ([], q, s, a, c) = (q, s, a, c, true)
                | step (g :: gs, q, s, a, c) =
                    let
                      val nxt = MatCtx.mul rCtx (cur, g)
                      val (s', added) = avlInsert cmp (s, nxt)
                    in
                      if not added then step (gs, q, s, a, c)
                      else if c >= cap then (q, s, a, c, false)
                      else step (gs, q @ [nxt], s', nxt :: a, c + 1)
                    end
              val (q', s', a', c', ok) = step (gensClean, queue, seen, acc, cnt)
            in
              if ok then bfs (q', s', a', c') else NONE
            end
    in
      bfs ([idM], seen0, [idM], 1)
    end

  fun groupOrderOpt (bdg : budget) (IR {fctx, numVars, action, ...}) : IntInf.int option =
    let
      val () = validateBudget ("InvarRing.groupOrderOpt", bdg)
    in
      case action of
        TorusAction _ => NONE
      | SLAction _ => NONE
      | PermGroup ps =>
          Option.map (IntInf.fromInt o List.length) (enumeratePerms (bdg, numVars, ps))
      | MatrixGroup mats =>
          Option.map (IntInf.fromInt o List.length) (enumerateMats (bdg, fctx, numVars, mats))
    end

  fun isModular (bdg : budget) (ir as IR {fctx, action, ...}) : bool =
    let
      val () = validateBudget ("InvarRing.isModular", bdg)
      val p = #characteristic (#ring fctx)
    in
      if p = zeroI then false
      else
        case action of
          TorusAction _ => false
        | SLAction _ => false
        | _ =>
            (case groupOrderOpt bdg ir of
               SOME ord => IntInf.rem (ord, p) = zeroI
             | NONE =>
                 MathError.raiseError (MathError.Budget, "InvarRing.isModular",
                   "group order exceeded enumeration budget"))
    end

  (* ---- Invariance Check ---- *)

  fun torusMonoInvariant (weights : IntInf.int vector vector, m : MPoly.mono) : bool =
    let
      val r = Vector.length weights
      val n = Vector.length m
      fun checkRow i =
        if i >= r then true
        else
          let
            val row = Vector.sub (weights, i)
            fun dot (j, acc) =
              if j >= n then acc = zeroI
              else
                let val ej = Vector.sub (m, j) in
                  if ej = 0 then dot (j + 1, acc)
                  else dot (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, j), IntInf.fromInt ej)))
                end
          in
            dot (0, zeroI) andalso checkRow (i + 1)
          end
    in
      checkRow 0
    end

  fun isInvariant (IR {fctx, spec = sp, numVars, action}, f : 'a MPoly.mpoly) : bool =
    let
      val rCtx = #ring fctx
      val () =
        if equalSpec (MPoly.spec f, sp) then ()
        else
          MathError.raiseError (MathError.RingMismatch, "InvarRing.isInvariant",
            "polynomial ring spec does not match invariant ring")
    in
      if MPoly.isZero f then true
      else
        case action of
          MatrixGroup mats =>
            List.all (fn g => MPoly.equal rCtx (applyMatrix rCtx (g, f), f)) mats
        | PermGroup ps =>
            List.all (fn p => MPoly.equal rCtx (applyPerm rCtx (p, f), f)) ps
        | TorusAction weights =>
            List.all (fn (_, m) => torusMonoInvariant (weights, m)) (MPoly.toTerms f)
        | SLAction {dim, reps} =>
            let
              val (_, lieGens) = classifySLAction (fctx, numVars, dim, reps)
            in
              List.all (fn m => MPoly.isZero (applyDeriv rCtx (m, f))) lieGens
            end
    end

  (* ---- Reynolds Operator ---- *)

  fun reynoldsOperator (bdg : budget) (IR {fctx, spec = sp, numVars, action}, f : 'a MPoly.mpoly)
        : ('a MPoly.mpoly, unit) MathError.decision =
    let
      val () = validateBudget ("InvarRing.reynoldsOperator", bdg)
      val rCtx = #ring fctx
      val () =
        if equalSpec (MPoly.spec f, sp) then ()
        else
          MathError.raiseError (MathError.RingMismatch, "InvarRing.reynoldsOperator",
            "polynomial ring spec does not match invariant ring")
      val pChar = #characteristic rCtx
    in
      case action of
        TorusAction _ =>
          MathError.raiseError (MathError.Unsupported, "InvarRing.reynoldsOperator",
            "Reynolds operator is defined for non-modular finite groups")
      | SLAction _ =>
          MathError.raiseError (MathError.Unsupported, "InvarRing.reynoldsOperator",
            "Reynolds operator is defined for non-modular finite groups")
      | PermGroup ps =>
          (case enumeratePerms (bdg, numVars, ps) of
             NONE => MathError.Undetermined {reason = "group order exceeded budget", partial = ()}
           | SOME grp =>
               let
                 val ord = IntInf.fromInt (List.length grp)
               in
                 if pChar > zeroI andalso IntInf.rem (ord, pChar) = zeroI then
                   MathError.raiseError (MathError.Domain, "InvarRing.reynoldsOperator",
                     "Reynolds operator is undefined in modular characteristic")
                 else
                   let
                     val sumPoly =
                       List.foldl (fn (g, acc) => MPoly.add rCtx (acc, applyPerm rCtx (g, f)))
                         (MPoly.zero sp) grp
                     val invOrd = #inv fctx (#fromInt rCtx ord)
                   in
                     MathError.Decided (MPoly.scale rCtx (invOrd, sumPoly))
                   end
               end)
      | MatrixGroup mats =>
          (case enumerateMats (bdg, fctx, numVars, mats) of
             NONE => MathError.Undetermined {reason = "group order exceeded budget", partial = ()}
           | SOME grp =>
               let
                 val ord = IntInf.fromInt (List.length grp)
               in
                 if pChar > zeroI andalso IntInf.rem (ord, pChar) = zeroI then
                   MathError.raiseError (MathError.Domain, "InvarRing.reynoldsOperator",
                     "Reynolds operator is undefined in modular characteristic")
                 else
                   let
                     val sumPoly =
                       List.foldl (fn (g, acc) => MPoly.add rCtx (acc, applyMatrix rCtx (g, f)))
                         (MPoly.zero sp) grp
                     val invOrd = #inv fctx (#fromInt rCtx ord)
                   in
                     MathError.Decided (MPoly.scale rCtx (invOrd, sumPoly))
                   end
               end)
    end

  (* ---- Exact Molien Series ---- *)

  fun matOrder (rCtx : 'a RingCtx.ring_ctx, n : int, g : 'a MatCtx.mat, cap : int) : int =
    let
      val idM = identityMat (rCtx, n)
      fun go (k, cur) =
        if matEqual rCtx (cur, idM) then k
        else if k >= cap then cap
        else go (k + 1, MatCtx.mul rCtx (cur, g))
    in
      go (1, g)
    end

  fun intGcd (a : int, b : int) : int =
    let
      val a0 = Int.abs a
      val b0 = Int.abs b
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (a0, b0)
    end

  fun intLcm (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0 else (Int.abs a div intGcd (a, b)) * Int.abs b

  fun divisorsOf (k : int) : int list =
    let
      fun go (d, acc) =
        if d > k then List.rev acc
        else if k mod d = 0 then go (d + 1, d :: acc)
        else go (d + 1, acc)
    in
      go (1, [])
    end

  (* Exact cyclotomic polynomial Phi_k(t) in Z[t] *)
  fun cyclotomicTable (maxK : int) : IntPoly.t IntMap.map =
    let
      fun build (k, tbl) =
        if k > maxK then tbl
        else
          let
            val xkMinus1 =
              IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
                if i = 0 then negOneI else if i = k then oneI else zeroI))
            val divs = List.filter (fn d => d < k andalso k mod d = 0) (divisorsOf k)
            val phiK =
              List.foldl (fn (d, cur) =>
                case IntPoly.exactDiv (cur, IntMap.lookup (tbl, d)) of
                  SOME q => q
                | NONE => cur) xkMinus1 divs
          in
            build (k + 1, IntMap.insert (tbl, k, phiK))
          end
    in
      build (1, IntMap.empty)
    end

  fun reversePoly (rCtx : 'a RingCtx.ring_ctx, n : int, p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val len = Vector.length p
      fun coeff k = if k < len then Vector.sub (p, k) else #zero rCtx
    in
      PolyCtx.normalize rCtx (Vector.tabulate (n + 1, fn k => coeff (n - k)))
    end

  fun embedIntPoly (rCtx : 'a RingCtx.ring_ctx, p : IntPoly.t) : 'a PolyCtx.poly =
    let val cs = IntPoly.toCoeffs p in
      PolyCtx.normalize rCtx (Vector.map (#fromInt rCtx) cs)
    end

  fun intPolyToRatPoly (p : IntPoly.t) : Rational.t PolyCtx.poly =
    let val cs = IntPoly.toCoeffs p in
      PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (Vector.map Rational.fromIntInf cs)
    end

  fun molienFromRatMats (mats : Rational.t MatCtx.mat list, n : int) : Rational.t RatFunc.rfrac =
    let
      val fctx = RingCtx.ratFieldCtx
      val rCtx = #ring fctx
      val oneP = Vector.fromList [Rational.one]
      val zeroRF = RatFunc.make fctx (Vector.fromList [], oneP)
      val sumRF =
        List.foldl (fn (g, acc) =>
          let
            val cp = MatCtx.charPoly fctx g
            val detItg = reversePoly (rCtx, n, cp)
            val term = RatFunc.make fctx (oneP, detItg)
          in
            RatFunc.add fctx (acc, term)
          end) zeroRF mats
      val ordRF = RatFunc.make fctx (Vector.fromList [Rational.fromInt (List.length mats)], oneP)
    in
      RatFunc.divF fctx (sumRF, ordRF)
    end

  fun tryLiftCoeffToRat (fctx : 'a RingCtx.field_ctx) (c : 'a) : Rational.t option =
    let val rCtx = #ring fctx in
      case Rational.fromString (#toString rCtx c) of
        SOME q =>
          if #equal rCtx (#fromRational fctx q, c) then SOME q else NONE
      | NONE => NONE
    end

  fun tryLiftPolyToRat (fctx : 'a RingCtx.field_ctx) (p : 'a PolyCtx.poly)
        : Rational.t PolyCtx.poly option =
    let
      val len = Vector.length p
      fun go (i, acc) =
        if i >= len then SOME (Vector.fromList (List.rev acc))
        else
          case tryLiftCoeffToRat fctx (Vector.sub (p, i)) of
            SOME q => go (i + 1, q :: acc)
          | NONE => NONE
    in
      go (0, [])
    end

  (* Expand P(t) / Q(t) in K[[t]] up to degree maxD where Q(0) <> 0 *)
  fun expandSeriesField (fctx : 'a RingCtx.field_ctx)
        (numP : 'a PolyCtx.poly, denP : 'a PolyCtx.poly, maxD : int) : 'a vector =
    let
      val rCtx = #ring fctx
      fun coeff (p, k) = if k < Vector.length p then Vector.sub (p, k) else #zero rCtx
      val q0Inv = #inv fctx (coeff (denP, 0))
      val degQ = PolyCtx.degree denP
      fun build (d, revAcc) =
        if d > maxD then Vector.fromList (List.rev revAcc)
        else
          let
            val accVec = Vector.fromList (List.rev revAcc)
            fun sumTerms (j, acc) =
              if j > d orelse j > degQ then acc
              else
                let
                  val qj = coeff (denP, j)
                  val cdj = Vector.sub (accVec, d - j)
                in
                  sumTerms (j + 1, #add rCtx (acc, #mul rCtx (qj, cdj)))
                end
            val rhs = #sub rCtx (coeff (numP, d), sumTerms (1, #zero rCtx))
            val cd = #mul rCtx (rhs, q0Inv)
          in
            build (d + 1, cd :: revAcc)
          end
    in
      build (0, [])
    end

  fun molienChar0Mats (fctx : 'a RingCtx.field_ctx, n : int, grp : 'a MatCtx.mat list)
        : Rational.t RatFunc.rfrac =
    let
      val rCtx = #ring fctx
      val oneP = Vector.fromList [#one rCtx]
      val zeroRF = RatFunc.make fctx (Vector.fromList [], oneP)
      val sumRF =
        List.foldl (fn (g, acc) =>
          let
            val cp = MatCtx.charPoly fctx g
            val detItg = reversePoly (rCtx, n, cp)
            val term = RatFunc.make fctx (oneP, detItg)
          in
            RatFunc.add fctx (acc, term)
          end) zeroRF grp
      val ordP = Vector.fromList [#fromInt rCtx (IntInf.fromInt (List.length grp))]
      val molK = RatFunc.divF fctx (sumRF, RatFunc.make fctx (ordP, oneP))
      val numK = RatFunc.numerator molK
      val denK = RatFunc.denominator molK
    in
      case (tryLiftPolyToRat fctx numK, tryLiftPolyToRat fctx denK) of
        (SOME numQ, SOME denQ) => RatFunc.make RingCtx.ratFieldCtx (numQ, denQ)
      | _ =>
          (* Exact algebraic lift via cyclotomic factorization of denK and series expansion *)
          let
            val ordG = List.length grp
            val expG = List.foldl (fn (g, acc) => intLcm (acc, matOrder (rCtx, n, g, ordG))) 1 grp
            val cycTbl = cyclotomicTable expG
            val divs = divisorsOf expG
            fun factorDen (remK, accZ, []) = (remK, accZ)
              | factorDen (remK, accZ, d :: ds) =
                  let
                    val phiZ = IntMap.lookup (cycTbl, d)
                    val phiK = embedIntPoly (rCtx, phiZ)
                    fun divLoop (rK, aZ) =
                      case PolyCtx.exactDiv fctx (rK, phiK) of
                        SOME qK => divLoop (qK, IntPoly.mul (aZ, phiZ))
                      | NONE => (rK, aZ)
                    val (rK', aZ') = divLoop (remK, accZ)
                  in
                    factorDen (rK', aZ', ds)
                  end
            val (_, denZ) = factorDen (denK, IntPoly.one, divs)
            val degNum = Int.max (0, PolyCtx.degree numK)
            val serK = expandSeriesField fctx (numK, denK, degNum)
            fun findNonNegInt (c : 'a, cap : int) : IntInf.int =
              let
                fun go k =
                  if k > cap then
                    MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
                      "unable to lift Molien coefficient over opaque characteristic-0 field")
                  else if #equal rCtx (#fromInt rCtx (IntInf.fromInt k), c) then IntInf.fromInt k
                  else go (k + 1)
              in
                go 0
              end
            val serZ =
              IntPoly.fromCoeffs (Vector.tabulate (degNum + 1, fn d =>
                findNonNegInt (Vector.sub (serK, d), 100000)))
            val prodZ = IntPoly.mul (denZ, serZ)
            val numZ =
              IntPoly.fromCoeffs (Vector.tabulate (degNum + 1, fn d => IntPoly.coeff (prodZ, d)))
          in
            RatFunc.make RingCtx.ratFieldCtx (intPolyToRatPoly numZ, intPolyToRatPoly denZ)
          end
    end

  fun molienSeries (bdg : budget) (IR {fctx, numVars, action, ...} : 'a invar_ring)
        : (Rational.t RatFunc.rfrac, unit) MathError.decision =
    let
      val () = validateBudget ("InvarRing.molienSeries", bdg)
      val rCtx = #ring fctx
      val pChar = #characteristic rCtx
    in
      case action of
        TorusAction _ =>
          MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
            "Molien series is defined only for non-modular finite groups")
      | SLAction _ =>
          MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
            "Molien series is defined only for non-modular finite groups")
      | PermGroup ps =>
          (case enumeratePerms (bdg, numVars, ps) of
             NONE => MathError.Undetermined {reason = "group order exceeded budget", partial = ()}
           | SOME grp =>
               let
                 val ord = IntInf.fromInt (List.length grp)
               in
                 if pChar > zeroI andalso IntInf.rem (ord, pChar) = zeroI then
                   MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
                     "Molien series is unsupported in modular characteristic")
                 else
                   let
                     val ratRing = #ring RingCtx.ratFieldCtx
                     val ratMats = List.map (fn p => permToMatrix (ratRing, numVars, p)) grp
                   in
                     MathError.Decided (molienFromRatMats (ratMats, numVars))
                   end
               end)
      | MatrixGroup mats =>
          (case enumerateMats (bdg, fctx, numVars, mats) of
             NONE => MathError.Undetermined {reason = "group order exceeded budget", partial = ()}
           | SOME grp =>
               let
                 val ord = IntInf.fromInt (List.length grp)
               in
                 if pChar > zeroI andalso IntInf.rem (ord, pChar) = zeroI then
                   MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
                     "Molien series is unsupported in modular characteristic")
                 else if pChar = zeroI then
                   MathError.Decided (molienChar0Mats (fctx, numVars, grp))
                 else
                   (* Non-modular positive characteristic: exact cyclotomic / Brauer lift *)
                   let
                     val ordG = List.length grp
                     val expG = List.foldl (fn (g, acc) => intLcm (acc, matOrder (rCtx, numVars, g, ordG))) 1 grp
                     val cycTbl = cyclotomicTable expG
                     val divs = divisorsOf expG
                     fun tryCyclotomicLiftPoly (cpK : 'a PolyCtx.poly) : IntPoly.t option =
                       let
                         fun go (remK, accZ, []) =
                               if PolyCtx.degree remK = 0 then SOME accZ else NONE
                           | go (remK, accZ, d :: ds) =
                               let
                                 val phiZ = IntMap.lookup (cycTbl, d)
                                 val phiK = embedIntPoly (rCtx, phiZ)
                                 fun divLoop (rK, aZ) =
                                   case PolyCtx.exactDiv fctx (rK, phiK) of
                                     SOME qK => divLoop (qK, IntPoly.mul (aZ, phiZ))
                                   | NONE => (rK, aZ)
                                 val (rK', aZ') = divLoop (remK, accZ)
                               in
                                 go (rK', aZ', ds)
                               end
                       in
                         go (cpK, IntPoly.one, divs)
                       end
                     val liftedAll =
                       let
                         fun go ([], acc) = SOME (List.rev acc)
                           | go (g :: gs, acc) =
                               (case tryCyclotomicLiftPoly (MatCtx.charPoly fctx g) of
                                  SOME cpZ => go (gs, cpZ :: acc)
                                | NONE => NONE)
                       in
                         go (grp, [])
                       end
                   in
                     case liftedAll of
                       SOME cpZs =>
                         let
                           val ratF = RingCtx.ratFieldCtx
                           val ratR = #ring ratF
                           val oneP = Vector.fromList [Rational.one]
                           val zeroRF = RatFunc.make ratF (Vector.fromList [], oneP)
                           val sumRF =
                             List.foldl (fn (cpZ, acc) =>
                               let
                                 val cpQ = intPolyToRatPoly cpZ
                                 val detItg = reversePoly (ratR, numVars, cpQ)
                               in
                                 RatFunc.add ratF (acc, RatFunc.make ratF (oneP, detItg))
                               end) zeroRF cpZs
                           val ordRF = RatFunc.make ratF (Vector.fromList [Rational.fromInt ordG], oneP)
                         in
                           MathError.Decided (RatFunc.divF ratF (sumRF, ordRF))
                         end
                     | NONE =>
                         (* Brauer lift via primitive e-th root of unity in F_p when e | p - 1 *)
                         let
                           val eInf = IntInf.fromInt expG
                         in
                           if IntInf.rem (IntInf.- (pChar, oneI), eInf) <> zeroI then
                             MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
                               "non-modular positive-char Brauer lift requires cyclotomic or split eigenvalues")
                           else
                             let
                               val xEminus1 =
                                 IntPoly.fromCoeffs (Vector.tabulate (expG + 1, fn i =>
                                   if i = 0 then negOneI else if i = expG then oneI else zeroI))
                               val rootsFp = PolyCtx.rootsModPrime (pChar, xEminus1)
                               fun isPrimRoot (w : IntInf.int) : bool =
                                 let
                                   val properDivs = List.filter (fn d => d < expG) divs
                                   fun powMod (b, e) =
                                     if e = 0 then oneI
                                     else
                                       let
                                         val h = powMod (b, e div 2)
                                         val sq = IntInf.mod (IntInf.* (h, h), pChar)
                                       in
                                         if e mod 2 = 0 then sq else IntInf.mod (IntInf.* (sq, b), pChar)
                                       end
                                 in
                                   List.all (fn d => powMod (w, d) <> oneI) properDivs
                                 end
                             in
                               case List.find isPrimRoot rootsFp of
                                 NONE =>
                                   MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
                                     "unable to locate primitive root of unity for Brauer lift")
                               | SOME omegaInt =>
                                   let
                                     val omegaK = #fromInt rCtx omegaInt
                                     val powsK =
                                       Vector.tabulate (expG, fn j =>
                                         RingCtx.pow rCtx (omegaK, IntInf.fromInt j))
                                     val phiE = intPolyToRatPoly (IntMap.lookup (cycTbl, expG))
                                     val algF =
                                       PolyCtx.algExtFieldCtx RingCtx.ratFieldCtx (phiE, "z")
                                     val algR = #ring algF
                                     val zetaAlg =
                                       if PolyCtx.degree phiE <= 1 then
                                         let
                                           val c0 = Vector.sub (phiE, 0)
                                         in
                                           Vector.fromList [Rational.~ c0]
                                         end
                                       else Vector.fromList [Rational.zero, Rational.one]
                                     fun factorSplitLift (cpK : 'a PolyCtx.poly)
                                           : Rational.t PolyCtx.poly PolyCtx.poly option =
                                       let
                                         fun peel (remK, j, accAlg) =
                                           if PolyCtx.degree remK = 0 then SOME accAlg
                                           else if j >= expG then NONE
                                           else
                                             let
                                               val rK = Vector.sub (powsK, j)
                                               val linK = Vector.fromList [#neg rCtx rK, #one rCtx]
                                               val zj = RingCtx.pow algR (zetaAlg, IntInf.fromInt j)
                                               val linAlg = Vector.fromList [#neg algR zj, #one algR]
                                               fun divLoop (rCur, aCur) =
                                                 case PolyCtx.exactDiv fctx (rCur, linK) of
                                                   SOME q => divLoop (q, PolyCtx.mul algR (aCur, linAlg))
                                                 | NONE => (rCur, aCur)
                                               val (rNext, aNext) = divLoop (remK, accAlg)
                                             in
                                               peel (rNext, j + 1, aNext)
                                             end
                                       in
                                         peel (cpK, 0, Vector.fromList [#one algR])
                                       end
                                     fun liftAll ([], acc) = SOME (List.rev acc)
                                       | liftAll (g :: gs, acc) =
                                           (case factorSplitLift (MatCtx.charPoly fctx g) of
                                              SOME cpA => liftAll (gs, cpA :: acc)
                                            | NONE => NONE)
                                   in
                                     case liftAll (grp, []) of
                                       NONE =>
                                         MathError.raiseError (MathError.Unsupported, "InvarRing.molienSeries",
                                           "matrix eigenvalues do not split over F_p for Brauer lift")
                                     | SOME cpAs =>
                                         let
                                           val oneP = Vector.fromList [#one algR]
                                           val zeroRF = RatFunc.make algF (Vector.fromList [], oneP)
                                           val sumRF =
                                             List.foldl (fn (cpA, acc) =>
                                               let
                                                 val detItg = reversePoly (algR, numVars, cpA)
                                               in
                                                 RatFunc.add algF (acc, RatFunc.make algF (oneP, detItg))
                                               end) zeroRF cpAs
                                           val ordP = Vector.fromList [#fromInt algR (IntInf.fromInt ordG)]
                                           val molA = RatFunc.divF algF (sumRF, RatFunc.make algF (ordP, oneP))
                                           fun polyAlgToRat (p : Rational.t PolyCtx.poly PolyCtx.poly)
                                                 : Rational.t PolyCtx.poly =
                                             PolyCtx.normalize (#ring RingCtx.ratFieldCtx)
                                               (Vector.map (fn c =>
                                                 if Vector.length c = 0 then Rational.zero
                                                 else Vector.sub (c, 0)) p)
                                         in
                                           MathError.Decided
                                             (RatFunc.make RingCtx.ratFieldCtx
                                               (polyAlgToRat (RatFunc.numerator molA),
                                                polyAlgToRat (RatFunc.denominator molA)))
                                         end
                                   end
                             end
                         end
                   end
               end)
    end

  (* ---- Homogeneous Invariants of Degree d ---- *)

  fun sortInvarBasis (rCtx : 'a RingCtx.ring_ctx) (ps : 'a MPoly.mpoly list) : 'a MPoly.mpoly list =
    mergeSortBy (fn (a, b) =>
      case Int.compare (polyMaxExp a, polyMaxExp b) of
        EQUAL =>
          (case Int.compare (polyNumTerms a, polyNumTerms b) of
             EQUAL => MPoly.compare rCtx (a, b)
           | ord => ord)
      | ord => ord) ps

  (* Compute images m^g for all monomials up to degree d inductively (pure functional DP) *)
  fun computeActionImages (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                           n : int, g : 'a MatCtx.mat, targetMonos : MPoly.mono list)
        : ('a MPoly.mpoly) MonoMap.map =
    let
      val linForms =
        Vector.tabulate (n, fn j =>
          let
            fun collect (i, acc) =
              if i >= n then acc
              else
                let val c = Vector.sub (Vector.sub (g, i), j) in
                  if #isZero rCtx c then collect (i + 1, acc)
                  else collect (i + 1, (c, unitMono (n, i)) :: acc)
                end
          in
            MPoly.fromTerms rCtx (sp, collect (0, []))
          end)
      val oneP = MPoly.const rCtx (sp, #one rCtx)
      val memo0 = MonoMap.insert (MonoMap.empty, zeroMono n, oneP)
      fun evalMono (m : MPoly.mono, memo : ('a MPoly.mpoly) MonoMap.map)
            : 'a MPoly.mpoly * ('a MPoly.mpoly) MonoMap.map =
        case MonoMap.find (memo, m) of
          SOME p => (p, memo)
        | NONE =>
            let
              fun firstNz i = if Vector.sub (m, i) > 0 then i else firstNz (i + 1)
              val idx = firstNz 0
              val mPrev =
                Vector.tabulate (n, fn i => if i = idx then Vector.sub (m, i) - 1 else Vector.sub (m, i))
              val (pPrev, memo1) = evalMono (mPrev, memo)
              val res = MPoly.mul rCtx (pPrev, Vector.sub (linForms, idx))
            in
              (res, MonoMap.insert (memo1, m, res))
            end
    in
      List.foldl (fn (m, mp) => #2 (evalMono (m, mp))) memo0 targetMonos
    end

  fun invariantsOfDegree (bdg : budget) (IR {fctx, spec = sp, numVars, action}, deg : int)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.invariantsOfDegree", bdg)
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "InvarRing.invariantsOfDegree",
            "degree must be >= 0")
        else ()
      val rCtx = #ring fctx
    in
      if deg > #maxDegree bdg then
        MathError.Undetermined {reason = "degree exceeds maxDegree budget", partial = []}
      else if deg = 0 then
        MathError.Decided [MPoly.const rCtx (sp, #one rCtx)]
      else
        case allMonosOfDegree (numVars, deg, #maxMatrixCols bdg) of
          NONE =>
            MathError.Undetermined {reason = "degree monomial count exceeds maxMatrixCols", partial = []}
        | SOME monos =>
            let
              val numMonos = List.length monos
            in
              case action of
                TorusAction weights =>
                  let
                    val invMonos = List.filter (fn m => torusMonoInvariant (weights, m)) monos
                    val polys = List.map (fn m => MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])) invMonos
                  in
                    MathError.Decided (sortInvarBasis rCtx polys)
                  end
              | PermGroup ps =>
                  (* Exact monomial orbit sums: valid in BOTH non-modular and modular characteristic! *)
                  let
                    val gensClean = List.filter (fn p => not (Perm.isIdentity p)) ps
                    val invIdxList =
                      List.map (fn p =>
                        let val pInv = Perm.inv p in
                          Vector.tabulate (numVars, fn k => Perm.apply (pInv, k + 1) - 1)
                        end) gensClean
                    fun actMono (invIdx : int vector, m : MPoly.mono) : MPoly.mono =
                      Vector.tabulate (numVars, fn k => Vector.sub (m, Vector.sub (invIdx, k)))
                    fun buildOrbits ([], _, acc) = List.rev acc
                      | buildOrbits (m :: ms, visited, acc) =
                          if MonoSet.member (visited, m) then buildOrbits (ms, visited, acc)
                          else
                            let
                              fun bfs ([], vis, orb) = (vis, orb)
                                | bfs (cur :: q, vis, orb) =
                                    let
                                      fun step ([], q1, v1, o1) = (q1, v1, o1)
                                        | step (idx :: idxs, q1, v1, o1) =
                                            let val nxt = actMono (idx, cur) in
                                              if MonoSet.member (v1, nxt) then step (idxs, q1, v1, o1)
                                              else step (idxs, nxt :: q1, MonoSet.add (v1, nxt), nxt :: o1)
                                            end
                                      val (q', v', o') = step (invIdxList, q, vis, orb)
                                    in
                                      bfs (q', v', o')
                                    end
                              val (vis', orb) = bfs ([m], MonoSet.add (visited, m), [m])
                              val poly =
                                MPoly.fromTerms rCtx (sp, List.map (fn om => (#one rCtx, om)) orb)
                            in
                              buildOrbits (ms, vis', poly :: acc)
                            end
                    val basis = buildOrbits (monos, MonoSet.empty, [])
                  in
                    MathError.Decided (sortInvarBasis rCtx basis)
                  end
              | MatrixGroup mats =>
                  let
                    val idM = identityMat (rCtx, numVars)
                    val activeMats = List.filter (fn g => not (matEqual rCtx (g, idM))) mats
                  in
                    if List.null activeMats then
                      MathError.Decided
                        (sortInvarBasis rCtx
                          (List.map (fn m => MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])) monos))
                    else
                      let
                        val monoVec = Vector.fromList monos
                        val monoIndex =
                          let
                            fun build ([], _, mp) = mp
                              | build (m :: ms, i, mp) = build (ms, i + 1, MonoMap.insert (mp, m, i))
                          in
                            build (monos, 0, MonoMap.empty)
                          end
                        val maxRows = #maxMatrixRows bdg
                        val maxNnz = #maxNnz bdg
                        exception BudgetHit of string
                        (* Build rows of stacked (A^(s) - I) dropping zero rows *)
                        fun buildAllMats ([], rowIdx, nnz, trips) = (rowIdx, trips)
                          | buildAllMats (g :: gs, rowIdx, nnz, trips) =
                              let
                                val imgMap = computeActionImages (rCtx, sp, numVars, g, monos)
                                (* Group nonzero entries by target row i *)
                                fun collectCols (j, rowBuckets) =
                                  if j >= numMonos then rowBuckets
                                  else
                                    let
                                      val mj = Vector.sub (monoVec, j)
                                      val img = MonoMap.lookup (imgMap, mj)
                                      val diff = MPoly.sub rCtx (img, MPoly.fromTerms rCtx (sp, [(#one rCtx, mj)]))
                                      val buckets' =
                                        List.foldl (fn ((c, mi), bm) =>
                                          if #isZero rCtx c then bm
                                          else
                                            let
                                              val i = MonoMap.lookup (monoIndex, mi)
                                              val cur = case IntMap.find (bm, i) of SOME xs => xs | NONE => []
                                            in
                                              IntMap.insert (bm, i, (j, c) :: cur)
                                            end) rowBuckets (MPoly.toTerms diff)
                                    in
                                      collectCols (j + 1, buckets')
                                    end
                                val buckets = collectCols (0, IntMap.empty)
                                fun emitRows ([], rI, nz, tr) = (rI, nz, tr)
                                  | emitRows ((_, cols) :: rest, rI, nz, tr) =
                                      if List.null cols then emitRows (rest, rI, nz, tr)
                                      else
                                        let
                                          val rI' = rI + 1
                                          val nz' = nz + List.length cols
                                          val () =
                                            if rI' > maxRows then raise BudgetHit "maxMatrixRows exceeded"
                                            else if nz' > maxNnz then raise BudgetHit "maxNnz exceeded"
                                            else ()
                                          val tr' =
                                            List.foldl (fn ((j, c), a) => (rI, j, c) :: a) tr cols
                                        in
                                          emitRows (rest, rI', nz', tr')
                                        end
                                val (rowIdx', nnz', trips') =
                                  emitRows (IntMap.toList buckets, rowIdx, nnz, trips)
                              in
                                buildAllMats (gs, rowIdx', nnz', trips')
                              end
                      in
                        let
                          val (totalRows, trips) = buildAllMats (activeMats, 0, 0, [])
                          val basisPolys =
                            if totalRows = 0 then
                              List.map (fn m => MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])) monos
                            else
                              let
                                val csr = SparseExactCore.fromTriplets rCtx
                                            {rows = totalRows, cols = numMonos, entries = trips}
                                val sBdg = CommAlgBudget.toSparseBudget bdg
                                val nullVecs = SparseExactCore.rightNullspace sBdg fctx csr
                              in
                                List.map (fn v =>
                                  let
                                    fun toTerms (j, acc) =
                                      if j >= numMonos then acc
                                      else
                                        let val c = Vector.sub (v, j) in
                                          if #isZero rCtx c then toTerms (j + 1, acc)
                                          else toTerms (j + 1, (c, Vector.sub (monoVec, j)) :: acc)
                                        end
                                  in
                                    polyMonic fctx (MPoly.fromTerms rCtx (sp, toTerms (0, [])))
                                  end) nullVecs
                              end
                        in
                          MathError.Decided (sortInvarBasis rCtx basisPolys)
                        end
                        handle BudgetHit msg =>
                          MathError.Undetermined {reason = msg, partial = []}
                             | MathError.Error {kind = MathError.Budget, msg, ...} =>
                          MathError.Undetermined {reason = msg, partial = []}
                      end
                  end
              | SLAction {dim, reps} =>
                  let
                    val pChar = #characteristic rCtx
                    val () =
                      if pChar <> zeroI then
                        MathError.raiseError (MathError.Unsupported, "InvarRing.invariantsOfDegree",
                          "SLAction homogeneous invariants require characteristic 0")
                      else ()
                    val (_, lieGens) = classifySLAction (fctx, numVars, dim, reps)
                    val monoVec = Vector.fromList monos
                    val monoIndex =
                      let
                        fun build ([], _, mp) = mp
                          | build (m :: ms, i, mp) = build (ms, i + 1, MonoMap.insert (mp, m, i))
                      in
                        build (monos, 0, MonoMap.empty)
                      end
                    val maxRows = #maxMatrixRows bdg
                    val maxNnz = #maxNnz bdg
                    exception BudgetHit of string
                    fun buildDerivMats ([], rowIdx, nnz, trips) = (rowIdx, trips)
                      | buildDerivMats (matM :: ms, rowIdx, nnz, trips) =
                          let
                            fun collectCols (j, rowBuckets) =
                              if j >= numMonos then rowBuckets
                              else
                                let
                                  val mj = Vector.sub (monoVec, j)
                                  val dm = applyDeriv rCtx (matM, MPoly.fromTerms rCtx (sp, [(#one rCtx, mj)]))
                                  val buckets' =
                                    List.foldl (fn ((c, mi), bm) =>
                                      if #isZero rCtx c then bm
                                      else
                                        let
                                          val i = MonoMap.lookup (monoIndex, mi)
                                          val cur = case IntMap.find (bm, i) of SOME xs => xs | NONE => []
                                        in
                                          IntMap.insert (bm, i, (j, c) :: cur)
                                        end) rowBuckets (MPoly.toTerms dm)
                                in
                                  collectCols (j + 1, buckets')
                                end
                            val buckets = collectCols (0, IntMap.empty)
                            fun emitRows ([], rI, nz, tr) = (rI, nz, tr)
                              | emitRows ((_, cols) :: rest, rI, nz, tr) =
                                  if List.null cols then emitRows (rest, rI, nz, tr)
                                  else
                                    let
                                      val rI' = rI + 1
                                      val nz' = nz + List.length cols
                                      val () =
                                        if rI' > maxRows then raise BudgetHit "maxMatrixRows exceeded"
                                        else if nz' > maxNnz then raise BudgetHit "maxNnz exceeded"
                                        else ()
                                      val tr' =
                                        List.foldl (fn ((j, c), a) => (rI, j, c) :: a) tr cols
                                    in
                                      emitRows (rest, rI', nz', tr')
                                    end
                            val (rowIdx', nnz', trips') =
                              emitRows (IntMap.toList buckets, rowIdx, nnz, trips)
                          in
                            buildDerivMats (ms, rowIdx', nnz', trips')
                          end
                  in
                    let
                      val (totalRows, trips) = buildDerivMats (lieGens, 0, 0, [])
                      val basisPolys =
                        if totalRows = 0 then
                          List.map (fn m => MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])) monos
                        else
                          let
                            val csr = SparseExactCore.fromTriplets rCtx
                                        {rows = totalRows, cols = numMonos, entries = trips}
                            val sBdg = CommAlgBudget.toSparseBudget bdg
                            val nullVecs = SparseExactCore.rightNullspace sBdg fctx csr
                          in
                            List.map (fn v =>
                              let
                                fun toTerms (j, acc) =
                                  if j >= numMonos then acc
                                  else
                                    let val c = Vector.sub (v, j) in
                                      if #isZero rCtx c then toTerms (j + 1, acc)
                                      else toTerms (j + 1, (c, Vector.sub (monoVec, j)) :: acc)
                                    end
                              in
                                polyMonic fctx (MPoly.fromTerms rCtx (sp, toTerms (0, [])))
                              end) nullVecs
                          end
                    in
                      MathError.Decided (sortInvarBasis rCtx basisPolys)
                    end
                    handle BudgetHit msg => MathError.Undetermined {reason = msg, partial = []}
                         | MathError.Error {kind = MathError.Budget, msg, ...} =>
                      MathError.Undetermined {reason = msg, partial = []}
                  end
            end
    end

  (* ---- F4 + HilbertGb Ideal Dimension Helper ---- *)

  val f4HomogOpts : F4.options = {
    strategy = F4.Homogeneous,
    useModularQ = false,
    verifyModular = false,
    interReduce = true
  }

  val f4SugarOpts : F4.options = {
    strategy = F4.Sugar,
    useModularQ = false,
    verifyModular = false,
    interReduce = true
  }

  fun idealDimAndGb (bdg : budget, fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
                     polys : 'a MPoly.mpoly list)
        : (int * 'a GroebnerCtx.poly list, string) MathError.decision =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars sp)
      val ring : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
      val gbInputs =
        List.mapPartial (fn p =>
          if MPoly.isZero p then NONE
          else SOME (GroebnerCtx.fromMPoly rCtx (ring, p))) polys
    in
      if List.null gbInputs then
        MathError.Decided (n, [])
      else
        case F4.groebner bdg f4HomogOpts fctx (ring, gbInputs) of
          MathError.Undetermined {reason, ...} =>
            MathError.Undetermined {reason = reason, partial = reason}
        | MathError.Decided {basis, ...} =>
            let
              val lms = List.mapPartial GroebnerCtx.leadMono basis
              val hs = HilbertGb.monomialHilbertSeries (n, lms)
              val dim =
                if IntPoly.isZero (#numerator hs) then ~1
                else #denominatorExp hs
            in
              MathError.Decided (dim, basis)
            end
    end

  (* ---- Molien Numerator Test for Candidate Degree Tuples ---- *)

  fun ratPolyOneMinusT (d : int) : Rational.t PolyCtx.poly =
    Vector.tabulate (d + 1, fn i =>
      if i = 0 then Rational.one
      else if i = d then Rational.~ Rational.one
      else Rational.zero)

  (* Computes Phi_G(t) * prod (1 - t^{d_i}) as an integer polynomial with non-negative coeffs,
     or NONE if it is not a polynomial or has any negative/non-integer coefficient. *)
  fun molienHironakaNumerator (phi : Rational.t RatFunc.rfrac, degs : int list) : int vector option =
    let
      val ratF = RingCtx.ratFieldCtx
      val ratR = #ring ratF
      val prodOneMinus =
        List.foldl (fn (d, acc) => PolyCtx.mul ratR (acc, ratPolyOneMinusT d))
          (Vector.fromList [Rational.one]) degs
      val num = PolyCtx.mul ratR (RatFunc.numerator phi, prodOneMinus)
      val den = RatFunc.denominator phi
    in
      case PolyCtx.exactDiv ratF (num, den) of
        NONE => NONE
      | SOME q =>
          let
            val len = Vector.length q
            fun toIntVec (i, acc) =
              if i >= len then SOME (Vector.fromList (List.rev acc))
              else
                let val c = Vector.sub (q, i) in
                  if not (Rational.isInt c) orelse Rational.sign c < 0 then NONE
                  else toIntVec (i + 1, IntInf.toInt (Rational.num c) :: acc)
                end
          in
            toIntVec (0, [])
          end
    end

  (* ---- Graded Subalgebra Minimization ---- *)

  (* Build all homogeneous products of total degree `d` from `gens` (each with deg >= 1).
     When `minFactors = 2`, excludes single generators (for reducible secondary invariants). *)
  fun powerProductsOfDegree (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                             gens : ('a MPoly.mpoly * int) list, targetDeg : int,
                             minFactors : int, cap : int) : 'a MPoly.mpoly list option =
    let
      val genVec = Vector.fromList gens
      val m = Vector.length genVec
      val oneP = MPoly.const rCtx (sp, #one rCtx)
      exception CapHit
      fun go (idx : int, remDeg : int, factors : int, curPoly : 'a MPoly.mpoly,
              cnt : int, acc : 'a MPoly.mpoly list) : int * 'a MPoly.mpoly list =
        if remDeg = 0 then
          if factors >= minFactors then
            let
              val cnt' = cnt + 1
              val () = if cnt' > cap then raise CapHit else ()
            in
              (cnt', curPoly :: acc)
            end
          else (cnt, acc)
        else if idx >= m then (cnt, acc)
        else
          let
            val (gPoly, gDeg) = Vector.sub (genVec, idx)
            fun loop (e : int, pwr : 'a MPoly.mpoly, c0 : int, a0 : 'a MPoly.mpoly list) =
              if e * gDeg > remDeg then (c0, a0)
              else
                let
                  val nextPoly = if e = 0 then curPoly else MPoly.mul rCtx (curPoly, pwr)
                  val (c1, a1) = go (idx + 1, remDeg - e * gDeg, factors + e, nextPoly, c0, a0)
                  val nextPwr =
                    if (e + 1) * gDeg > remDeg then pwr
                    else if e = 0 then gPoly
                    else MPoly.mul rCtx (pwr, gPoly)
                in
                  loop (e + 1, nextPwr, c1, a1)
                end
          in
            loop (0, oneP, cnt, acc)
          end
    in
      let val (_, res) = go (0, targetDeg, 0, oneP, 0, []) in
        SOME (List.rev res)
      end
      handle CapHit => NONE
    end

  fun minimizeHomogGenerators (bdg : budget, fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
                               cands : 'a MPoly.mpoly list) : 'a MPoly.mpoly list =
    let
      val rCtx = #ring fctx
      val nonzero =
        List.filter (fn p => not (MPoly.isZero p) andalso MPoly.totalDegree p >= 1) cands
      val sorted =
        mergeSortBy (fn (a, b) =>
          case Int.compare (MPoly.totalDegree a, MPoly.totalDegree b) of
            EQUAL =>
              (case Int.compare (polyNumTerms a, polyNumTerms b) of
                 EQUAL => MPoly.compare rCtx (a, b)
               | ord => ord)
          | ord => ord) nonzero
      val cap = Int.max (256, #maxMatrixRows bdg)
      fun process ([], _, kept) = List.rev (List.map #1 kept)
        | process (p :: ps, curDegOpt, kept) =
            let
              val d = MPoly.totalDegree p
              val pNorm = polyMonic fctx p
              val (curD, spanSt) =
                case curDegOpt of
                  SOME (d0, st0) =>
                    if d0 = d then (d0, st0)
                    else
                      let
                        val prods =
                          case powerProductsOfDegree (rCtx, sp, List.rev kept, d, 1, cap) of
                            SOME ps => ps
                          | NONE => []
                        val stNew = List.foldl (fn (q, s) => #2 (spanInsertPoly fctx (s, q))) emptySpan prods
                      in
                        (d, stNew)
                      end
                | NONE =>
                    let
                      val prods =
                        case powerProductsOfDegree (rCtx, sp, List.rev kept, d, 1, cap) of
                          SOME ps => ps
                        | NONE => []
                      val stNew = List.foldl (fn (q, s) => #2 (spanInsertPoly fctx (s, q))) emptySpan prods
                    in
                      (d, stNew)
                    end
              val (isNew, spanSt') = spanInsertPoly fctx (spanSt, pNorm)
            in
              if isNew then
                process (ps, SOME (curD, spanSt'), (pNorm, d) :: kept)
              else
                process (ps, SOME (curD, spanSt'), kept)
            end
    in
      process (sorted, NONE, [])
    end

  (* ---- Contejean-Devie Exact Torus Hilbert Basis ---- *)

  fun dotInfVec (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int =
    let
      val r = Vector.length a
      fun go (i, acc) =
        if i >= r then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (a, i), Vector.sub (b, i))))
    in
      go (0, zeroI)
    end

  fun addInfVec (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length a, fn i => IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)))

  fun isZeroInfVec (v : IntInf.int vector) : bool =
    Vector.all (fn c => c = zeroI) v

  fun torusHilbertBasis (bdg : budget, n : int, weights : IntInf.int vector vector)
        : (MPoly.mono list, MPoly.mono list) MathError.decision =
    let
      val r = Vector.length weights
      val maxDeg = #maxDegree bdg
      val maxIters = Int.min (#maxIters (#math bdg), Int.max (4096, #maxSPolys bdg * 16))
      val cols =
        Vector.tabulate (n, fn j =>
          Vector.tabulate (r, fn i => Vector.sub (Vector.sub (weights, i), j)))
      fun vecSet (u : MPoly.mono, j : int) : MPoly.mono =
        Vector.tabulate (n, fn i => if i = j then Vector.sub (u, i) + 1 else Vector.sub (u, i))
      (* Initial degree-1 nodes with symmetry-breaking frozen prefix {0, ..., j-1} *)
      fun initNodes (j, basisAcc, frontAcc) =
        if j >= n then (List.rev basisAcc, List.rev frontAcc)
        else
          let
            val ej = unitMono (n, j)
            val cj = Vector.sub (cols, j)
          in
            if isZeroInfVec cj then
              initNodes (j + 1, ej :: basisAcc, frontAcc)
            else
              let
                val frozen = Vector.tabulate (n, fn i => i < j)
              in
                initNodes (j + 1, basisAcc, (ej, cj, frozen) :: frontAcc)
              end
          end
      val (basis0, front0) = initNodes (0, [], [])
      fun dominatedByBasis (u : MPoly.mono, basis : MPoly.mono list) : bool =
        List.exists (fn b => monoDivides (b, u)) basis

      (* BFS level-by-level by total degree so every found solution is strictly minimal *)
      fun bfsLevel (deg : int, frontier, basis : MPoly.mono list, steps : int) =
        if List.null frontier then
          MathError.Decided (List.rev basis)
        else if deg >= maxDeg then
          MathError.Undetermined {reason = "torus Hilbert basis exceeded maxDegree", partial = List.rev basis}
        else
          let
            fun expandNode ([], curBasis, nextFront, st) =
                  MathError.Decided (curBasis, List.rev nextFront, st)
              | expandNode ((u, res, frozen) :: rest, curBasis, nextFront, st) =
                  if st > maxIters then
                    MathError.Undetermined {reason = "torus Hilbert basis exceeded iteration budget",
                                            partial = List.rev curBasis}
                  else if dominatedByBasis (u, curBasis) then
                    expandNode (rest, curBasis, nextFront, st + 1)
                  else
                    let
                      fun tryIdx (j, frz, bAcc, fAcc, sAcc) =
                        if j >= n then (bAcc, fAcc, sAcc)
                        else if Vector.sub (frz, j) then
                          tryIdx (j + 1, frz, bAcc, fAcc, sAcc)
                        else
                          let val cj = Vector.sub (cols, j) in
                            if IntInf.< (dotInfVec (res, cj), zeroI) then
                              let
                                val u' = vecSet (u, j)
                                val frzNext = Vector.tabulate (n, fn i => Vector.sub (frz, i) orelse i = j)
                              in
                                if dominatedByBasis (u', bAcc) then
                                  tryIdx (j + 1, frzNext, bAcc, fAcc, sAcc + 1)
                                else
                                  let val res' = addInfVec (res, cj) in
                                    if isZeroInfVec res' then
                                      tryIdx (j + 1, frzNext, u' :: bAcc, fAcc, sAcc + 1)
                                    else
                                      tryIdx (j + 1, frzNext, bAcc, (u', res', frz) :: fAcc, sAcc + 1)
                                  end
                              end
                            else
                              tryIdx (j + 1, frz, bAcc, fAcc, sAcc)
                          end
                      val (bAcc', fAcc', sAcc') = tryIdx (0, frozen, curBasis, nextFront, st + 1)
                    in
                      expandNode (rest, bAcc', fAcc', sAcc')
                    end
          in
            case expandNode (frontier, basis, [], steps) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided (basis', nextFront', steps') =>
                bfsLevel (deg + 1, nextFront', basis', steps')
          end
    in
      bfsLevel (1, front0, basis0, 0)
    end

  (* ---- Algebra Relations (Syzygy Ideal via F4 Elimination) ---- *)

  fun algebraRelations (bdg : budget) (IR {fctx, spec = sp, numVars, ...}, fundInvars : 'a MPoly.mpoly list)
        : ({spec : MPoly.ring_spec, relations : 'a MPoly.mpoly list}, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.algebraRelations", bdg)
      val rCtx = #ring fctx
      val () =
        List.app (fn f =>
          if equalSpec (MPoly.spec f, sp) then ()
          else
            MathError.raiseError (MathError.RingMismatch, "InvarRing.algebraRelations",
              "invariant does not belong to ambient polynomial ring")) fundInvars
      val m = List.length fundInvars
      val relVars = Vector.tabulate (m, fn i => "y" ^ Int.toString (i + 1))
      val relSpec : MPoly.ring_spec = {vars = relVars}
    in
      if m = 0 then
        MathError.Decided {spec = relSpec, relations = []}
      else
        let
          val xVars = #vars sp
          val tagVars = makeFreshNames (xVars, "y", m)
          val elimSpec : MPoly.ring_spec = {vars = Vector.concat [xVars, tagVars]}
          val elimOrder = GroebnerCtx.Block (numVars, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
          val elimRing : GroebnerCtx.ring = {spec = elimSpec, order = elimOrder}
          val totalVars = numVars + m
          fun liftX (p : 'a MPoly.mpoly) : ('a * MPoly.mono) list =
            List.map (fn (c, mo) =>
              (c, Vector.tabulate (totalVars, fn i => if i < numVars then Vector.sub (mo, i) else 0)))
              (MPoly.toTerms p)
          val tagGens =
            List.tabulate (m, fn j =>
              let
                val fj = List.nth (fundInvars, j)
                val yjTerm = (#neg rCtx (#one rCtx), unitMono (totalVars, numVars + j))
              in
                GroebnerCtx.fromTerms rCtx (elimRing, yjTerm :: liftX fj)
              end)
        in
          case F4.groebner bdg f4SugarOpts fctx (elimRing, tagGens) of
            MathError.Undetermined {reason, partial} =>
              MathError.Undetermined {reason = reason, partial = #partialBasis partial}
          | MathError.Decided {basis, ...} =>
              let
                fun pureInY (mo : MPoly.mono) : bool =
                  let
                    fun go i = i >= numVars orelse (Vector.sub (mo, i) = 0 andalso go (i + 1))
                  in
                    go 0
                  end
                fun projectY (g : 'a GroebnerCtx.poly) : 'a MPoly.mpoly option =
                  case GroebnerCtx.leadMono g of
                    NONE => NONE
                  | SOME lm =>
                      if not (pureInY lm) then NONE
                      else
                        let
                          val ts =
                            List.map (fn (c, mo) =>
                              (c, Vector.tabulate (m, fn j => Vector.sub (mo, numVars + j))))
                              (GroebnerCtx.toTerms g)
                        in
                          SOME (polyMonic fctx (MPoly.fromTerms rCtx (relSpec, ts)))
                        end
                val rels = List.mapPartial projectY basis
              in
                MathError.Decided {spec = relSpec, relations = rels}
              end
        end
    end

  (* ---- Derksen Ideal & Reductive Invariants ---- *)

  fun mkBinomial (n : int, k : int) : IntInf.int =
    if k < 0 orelse k > n then zeroI
    else
      let
        val k' = Int.min (k, n - k)
        fun go (i, acc) =
          if i > k' then acc
          else go (i + 1, IntInf.div (IntInf.* (acc, IntInf.fromInt (n - k' + i)), IntInf.fromInt i))
      in
        go (1, oneI)
      end

  (* Polynomial matrix operations over MPoly for building Bruhat exp(u*N) * D(t,s) * exp(v*E) *)
  fun mpolyMatMul (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec)
        (a : 'a MPoly.mpoly MatCtx.mat, b : 'a MPoly.mpoly MatCtx.mat)
        : 'a MPoly.mpoly MatCtx.mat =
    let
      val r = Vector.length a
      val mid = if r = 0 then 0 else Vector.length (Vector.sub (a, 0))
      val c = if mid = 0 then 0 else Vector.length (Vector.sub (b, 0))
      val z = MPoly.zero sp
    in
      Vector.tabulate (r, fn i =>
        let val ri = Vector.sub (a, i) in
          Vector.tabulate (c, fn j =>
            let
              fun dot (k, acc) =
                if k >= mid then acc
                else
                  let
                    val aik = Vector.sub (ri, k)
                    val bkj = Vector.sub (Vector.sub (b, k), j)
                  in
                    if MPoly.isZero aik orelse MPoly.isZero bkj then dot (k + 1, acc)
                    else dot (k + 1, MPoly.add rCtx (acc, MPoly.mul rCtx (aik, bkj)))
                  end
            in
              dot (0, z)
            end)
        end)
    end

  fun expNilpotentPolyMat (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
                           n : int, varIdx : int, matN : 'a MatCtx.mat)
        : 'a MPoly.mpoly MatCtx.mat =
    let
      val rCtx = #ring fctx
      val totalVars = Vector.length (#vars sp)
      val uVar = MPoly.fromTerms rCtx (sp, [(#one rCtx, unitMono (totalVars, varIdx))])
      val idP =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i = j then MPoly.const rCtx (sp, #one rCtx) else MPoly.zero sp))
      fun addScaled (k : int, fac : IntInf.int, pwrM : 'a MatCtx.mat, uPwr : 'a MPoly.mpoly,
                     acc : 'a MPoly.mpoly MatCtx.mat) =
        if k > n orelse isZeroMat (rCtx, pwrM) then acc
        else
          let
            val invFac = #inv fctx (#fromInt rCtx fac)
            val uScaled = MPoly.scale rCtx (invFac, uPwr)
            val acc' =
              Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j =>
                  let val c = Vector.sub (Vector.sub (pwrM, i), j) in
                    if #isZero rCtx c then Vector.sub (Vector.sub (acc, i), j)
                    else MPoly.add rCtx (Vector.sub (Vector.sub (acc, i), j),
                                         MPoly.scale rCtx (c, uScaled))
                  end))
            val nextFac = IntInf.* (fac, IntInf.fromInt (k + 1))
            val nextPwr = MatCtx.mul rCtx (pwrM, matN)
            val nextU = MPoly.mul rCtx (uPwr, uVar)
          in
            addScaled (k + 1, nextFac, nextPwr, nextU, acc')
          end
    in
      addScaled (1, oneI, matN, uVar, idP)
    end

  (* Diagonalize integer-weight Cartan matrix H: finds P and integer weights w_0..w_{n-1} with P * H * P^-1 = diag(w) *)
  fun diagonalizeCartan (fctx : 'a RingCtx.field_ctx, n : int, hMat : 'a MatCtx.mat)
        : ('a MatCtx.mat * 'a MatCtx.mat * int vector) option =
    let
      val rCtx = #ring fctx
      val idM = identityMat (rCtx, n)
      (* Fast path: H is already diagonal with small integer entries *)
      val isDiag =
        let
          fun chk (i, j) =
            if i >= n then true
            else if j >= n then chk (i + 1, 0)
            else if i = j then chk (i, j + 1)
            else #isZero rCtx (Vector.sub (Vector.sub (hMat, i), j)) andalso chk (i, j + 1)
        in
          chk (0, 0)
        end
      fun matchSmallInt (c : 'a) : int option =
        let
          val bound = 4 * n + 8
          fun go k =
            if k > bound then NONE
            else if #equal rCtx (#fromInt rCtx (IntInf.fromInt k), c) then SOME k
            else if k > 0 andalso #equal rCtx (#fromInt rCtx (IntInf.fromInt (~k)), c) then SOME (~k)
            else go (k + 1)
        in
          go 0
        end
    in
      if isDiag then
        let
          fun readW (i, acc) =
            if i >= n then SOME (idM, idM, Vector.fromList (List.rev acc))
            else
              case matchSmallInt (Vector.sub (Vector.sub (hMat, i), i)) of
                SOME w => readW (i + 1, w :: acc)
              | NONE => NONE
        in
          readW (0, [])
        end
      else
        let
          val bound = 4 * n + 8
          fun collectEigen (w, rowsAcc, wAcc) =
            if w > bound orelse List.length rowsAcc >= n then (rowsAcc, wAcc)
            else
              let
                val shifted =
                  MatCtx.subMat rCtx (hMat, matScale (rCtx, #fromInt rCtx (IntInf.fromInt w), idM))
                val kMat = MatCtx.ker fctx shifted
                val kr = Vector.length kMat
                fun addRows (i, ra, wa) =
                  if i >= kr then (ra, wa)
                  else addRows (i + 1, Vector.sub (kMat, i) :: ra, w :: wa)
                val (ra', wa') = addRows (0, rowsAcc, wAcc)
              in
                collectEigen (w + 1, ra', wa')
              end
          val (eigRows, eigWs) = collectEigen (~bound, [], [])
        in
          if List.length eigRows <> n then NONE
          else
            let
              val pMat = Vector.fromList (List.rev eigRows)
            in
              case MatCtx.invOpt fctx pMat of
                NONE => NONE
              | SOME pInv => SOME (pMat, pInv, Vector.fromList (List.rev eigWs))
            end
        end
    end

  fun buildCartanTorusPolyMat (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec, n : int,
                               tIdx : int, sIdx : int,
                               pMat : 'a MatCtx.mat, pInv : 'a MatCtx.mat,
                               weights : int vector) : 'a MPoly.mpoly MatCtx.mat =
    let
      val totalVars = Vector.length (#vars sp)
      fun liftMat (m : 'a MatCtx.mat) : 'a MPoly.mpoly MatCtx.mat =
        Vector.map (fn row => Vector.map (fn c => MPoly.const rCtx (sp, c)) row) m
      val diagP =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i <> j then MPoly.zero sp
            else
              let val w = Vector.sub (weights, i) in
                if w = 0 then MPoly.const rCtx (sp, #one rCtx)
                else if w > 0 then
                  MPoly.fromTerms rCtx (sp, [(#one rCtx,
                    Vector.tabulate (totalVars, fn k => if k = tIdx then w else 0))])
                else
                  MPoly.fromTerms rCtx (sp, [(#one rCtx,
                    Vector.tabulate (totalVars, fn k => if k = sIdx then ~w else 0))])
              end))
    in
      mpolyMatMul (rCtx, sp) (mpolyMatMul (rCtx, sp) (liftMat pInv, diagP), liftMat pMat)
    end

  fun derksenIdeal (bdg : budget) (IR {fctx, spec = sp, numVars, action})
        : ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.derksenIdeal", bdg)
      val rCtx = #ring fctx
      val xVars = #vars sp
      val yVars = makeFreshNames (xVars, "y", numVars)
      val xySpec : MPoly.ring_spec = {vars = Vector.concat [xVars, yVars]}

      fun runElim (gVars : string vector, buildGens : MPoly.ring_spec * GroebnerCtx.ring -> 'a GroebnerCtx.poly list) =
        let
          val gCount = Vector.length gVars
          val fullSpec : MPoly.ring_spec = {vars = Vector.concat [gVars, xVars, yVars]}
          val elimOrder = GroebnerCtx.Block (gCount, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
          val elimRing : GroebnerCtx.ring = {spec = fullSpec, order = elimOrder}
          val gens = buildGens (fullSpec, elimRing)
        in
          case F4.groebner bdg f4SugarOpts fctx (elimRing, gens) of
            MathError.Undetermined {reason, partial} =>
              MathError.Undetermined {reason = reason, partial = #partialBasis partial}
          | MathError.Decided {basis, ...} =>
              let
                fun noGroupVars (mo : MPoly.mono) : bool =
                  let
                    fun go i = i >= gCount orelse (Vector.sub (mo, i) = 0 andalso go (i + 1))
                  in
                    go 0
                  end
                fun projXY (p : 'a GroebnerCtx.poly) : 'a MPoly.mpoly option =
                  case GroebnerCtx.leadMono p of
                    NONE => NONE
                  | SOME lm =>
                      if not (noGroupVars lm) then NONE
                      else
                        let
                          val ts =
                            List.map (fn (c, mo) =>
                              (c, Vector.tabulate (2 * numVars, fn i => Vector.sub (mo, gCount + i))))
                              (GroebnerCtx.toTerms p)
                        in
                          SOME (polyMonic fctx (MPoly.fromTerms rCtx (xySpec, ts)))
                        end
              in
                MathError.Decided (List.mapPartial projXY basis)
              end
        end
    in
      case action of
        TorusAction weights =>
          let
            val r = Vector.length weights
          in
            if r = 0 then
              (* Trivial torus: D = <y_j - x_j> *)
              let
                val totalXY = 2 * numVars
                val gens =
                  List.tabulate (numVars, fn j =>
                    MPoly.fromTerms rCtx (xySpec,
                      [(#one rCtx, unitMono (totalXY, j)),
                       (#neg rCtx (#one rCtx), unitMono (totalXY, numVars + j))]))
              in
                MathError.Decided gens
              end
            else
              let
                val existingXY = Vector.concat [xVars, yVars]
                val tVars = makeFreshNames (existingXY, "t", r)
                val sVars = makeFreshNames (Vector.concat [existingXY, tVars], "s", r)
                val gVars = Vector.concat [tVars, sVars]
                val gCount = 2 * r
                val totalVars = gCount + 2 * numVars
              in
                runElim (gVars, fn (_, elimRing) =>
                  let
                    val invEqs =
                      List.tabulate (r, fn i =>
                        let
                          val mTS =
                            Vector.tabulate (totalVars, fn k =>
                              if k = i orelse k = r + i then 1 else 0)
                        in
                          GroebnerCtx.fromTerms rCtx (elimRing,
                            [(#one rCtx, mTS), (#neg rCtx (#one rCtx), zeroMono totalVars)])
                        end)
                    val actEqs =
                      List.tabulate (numVars, fn j =>
                        let
                          val mAct =
                            Vector.tabulate (totalVars, fn k =>
                              if k < r then
                                let val w = Vector.sub (Vector.sub (weights, k), j) in
                                  if IntInf.> (w, zeroI) then IntInf.toInt w else 0
                                end
                              else if k < 2 * r then
                                let val w = Vector.sub (Vector.sub (weights, k - r), j) in
                                  if IntInf.< (w, zeroI) then IntInf.toInt (IntInf.~ w) else 0
                                end
                              else if k = gCount + j then 1
                              else 0)
                          val mY = unitMono (totalVars, gCount + numVars + j)
                        in
                          GroebnerCtx.fromTerms rCtx (elimRing,
                            [(#one rCtx, mAct), (#neg rCtx (#one rCtx), mY)])
                        end)
                  in
                    invEqs @ actEqs
                  end)
              end
          end

      | SLAction {dim, reps} =>
          let
            val pChar = #characteristic rCtx
            val () =
              if pChar <> zeroI then
                MathError.raiseError (MathError.Unsupported, "InvarRing.derksenIdeal",
                  "Derksen ideal for SLAction requires characteristic 0")
              else ()
            val (kind, lieGens) = classifySLAction (fctx, numVars, dim, reps)
            val existingXY = Vector.concat [xVars, yVars]
          in
            case kind of
              SLSym2 n =>
                (* Direct SL_2 parameterization g = [[g1, g2], [g3, g4]], g1*g4 - g2*g3 = 1 *)
                let
                  val gVars = makeFreshNames (existingXY, "g", 4)
                  val gCount = 4
                  val totalVars = gCount + 2 * n
                  val m = n - 1
                in
                  runElim (gVars, fn (fullSpec, elimRing) =>
                    let
                      val detEq =
                        GroebnerCtx.fromTerms rCtx (elimRing,
                          [(#one rCtx, Vector.tabulate (totalVars, fn i => if i = 0 orelse i = 3 then 1 else 0)),
                           (#neg rCtx (#one rCtx), Vector.tabulate (totalVars, fn i => if i = 1 orelse i = 2 then 1 else 0)),
                           (#neg rCtx (#one rCtx), zeroMono totalVars)])
                      fun buildActEq j =
                        let
                          fun sumK (k, termsAcc) =
                            if k > m then termsAcc
                            else
                              let
                                val pMin = Int.max (0, j - k)
                                val pMax = Int.min (j, m - k)
                                fun sumP (p, tAcc) =
                                  if p > pMax then tAcc
                                  else
                                    let
                                      val q = j - p
                                      val coeffInf = IntInf.* (mkBinomial (m - k, p), mkBinomial (k, q))
                                      val coeff = #fromInt rCtx coeffInf
                                      val e0 = m - k - p
                                      val e1 = k - q
                                      val e2 = p
                                      val e3 = q
                                      val mo =
                                        Vector.tabulate (totalVars, fn idx =>
                                          if idx = 0 then e0
                                          else if idx = 1 then e1
                                          else if idx = 2 then e2
                                          else if idx = 3 then e3
                                          else if idx = gCount + k then 1
                                          else 0)
                                    in
                                      sumP (p + 1, (coeff, mo) :: tAcc)
                                    end
                              in
                                sumK (k + 1, sumP (pMin, termsAcc))
                              end
                          val yTerm = (#neg rCtx (#one rCtx), unitMono (totalVars, gCount + n + j))
                          val mp = MPoly.fromTerms rCtx (fullSpec, yTerm :: sumK (0, []))
                        in
                          GroebnerCtx.fromMPoly rCtx (elimRing, mp)
                        end
                    in
                      detEq :: List.tabulate (n, buildActEq)
                    end)
                end

            | SLStdCopies (d, _) =>
                let
                  val gCount = d * d
                  val gVars = makeFreshNames (existingXY, "g", gCount)
                  val totalVars = gCount + 2 * numVars
                in
                  runElim (gVars, fn (fullSpec, elimRing) =>
                    let
                      val gMat =
                        Vector.tabulate (d, fn i =>
                          Vector.tabulate (d, fn j =>
                            MPoly.fromTerms rCtx (fullSpec, [(#one rCtx, unitMono (totalVars, i * d + j))])))
                      (* Laplace determinant of d x d matrix gMat *)
                      fun detPoly (mat : 'a MPoly.mpoly MatCtx.mat) : 'a MPoly.mpoly =
                        let val sz = Vector.length mat in
                          if sz = 1 then Vector.sub (Vector.sub (mat, 0), 0)
                          else if sz = 2 then
                            MPoly.sub rCtx
                              (MPoly.mul rCtx (Vector.sub (Vector.sub (mat, 0), 0),
                                               Vector.sub (Vector.sub (mat, 1), 1)),
                               MPoly.mul rCtx (Vector.sub (Vector.sub (mat, 0), 1),
                                               Vector.sub (Vector.sub (mat, 1), 0)))
                          else
                            let
                              fun expand (j, acc) =
                                if j >= sz then acc
                                else
                                  let
                                    val entry = Vector.sub (Vector.sub (mat, 0), j)
                                    val subM =
                                      Vector.tabulate (sz - 1, fn r =>
                                        Vector.tabulate (sz - 1, fn c =>
                                          Vector.sub (Vector.sub (mat, r + 1), if c < j then c else c + 1)))
                                    val prod = MPoly.mul rCtx (entry, detPoly subM)
                                    val acc' =
                                      if j mod 2 = 0 then MPoly.add rCtx (acc, prod)
                                      else MPoly.sub rCtx (acc, prod)
                                  in
                                    expand (j + 1, acc')
                                  end
                            in
                              expand (0, MPoly.zero fullSpec)
                            end
                        end
                      val detEq =
                        GroebnerCtx.fromMPoly rCtx (elimRing,
                          MPoly.sub rCtx (detPoly gMat, MPoly.const rCtx (fullSpec, #one rCtx)))
                      val actEqs =
                        List.tabulate (numVars, fn j =>
                          let
                            val blk = j div d
                            val col = j mod d
                            val base = blk * d
                            val terms =
                              List.tabulate (d, fn i =>
                                let
                                  val mo =
                                    Vector.tabulate (totalVars, fn idx =>
                                      if idx = i * d + col then 1
                                      else if idx = gCount + base + i then 1
                                      else 0)
                                in
                                  (#one rCtx, mo)
                                end)
                            val yTerm = (#neg rCtx (#one rCtx), unitMono (totalVars, gCount + numVars + j))
                          in
                            GroebnerCtx.fromTerms rCtx (elimRing, yTerm :: terms)
                          end)
                    in
                      detEq :: actEqs
                    end)
                end

            | SLLinearRep repMats =>
                let
                  val d = dim
                  val gCount = d * d
                  val gVars = makeFreshNames (existingXY, "g", gCount)
                  val totalVars = gCount + 2 * numVars
                  val repVec = Vector.fromList repMats
                in
                  runElim (gVars, fn (fullSpec, elimRing) =>
                    let
                      val gMat =
                        Vector.tabulate (d, fn i =>
                          Vector.tabulate (d, fn j =>
                            MPoly.fromTerms rCtx (fullSpec, [(#one rCtx, unitMono (totalVars, i * d + j))])))
                      fun detPoly (mat : 'a MPoly.mpoly MatCtx.mat) : 'a MPoly.mpoly =
                        let val sz = Vector.length mat in
                          if sz = 1 then Vector.sub (Vector.sub (mat, 0), 0)
                          else if sz = 2 then
                            MPoly.sub rCtx
                              (MPoly.mul rCtx (Vector.sub (Vector.sub (mat, 0), 0),
                                               Vector.sub (Vector.sub (mat, 1), 1)),
                               MPoly.mul rCtx (Vector.sub (Vector.sub (mat, 0), 1),
                                               Vector.sub (Vector.sub (mat, 1), 0)))
                          else
                            let
                              fun expand (j, acc) =
                                if j >= sz then acc
                                else
                                  let
                                    val entry = Vector.sub (Vector.sub (mat, 0), j)
                                    val subM =
                                      Vector.tabulate (sz - 1, fn r =>
                                        Vector.tabulate (sz - 1, fn c =>
                                          Vector.sub (Vector.sub (mat, r + 1), if c < j then c else c + 1)))
                                    val prod = MPoly.mul rCtx (entry, detPoly subM)
                                    val acc' =
                                      if j mod 2 = 0 then MPoly.add rCtx (acc, prod)
                                      else MPoly.sub rCtx (acc, prod)
                                  in
                                    expand (j + 1, acc')
                                  end
                            in
                              expand (0, MPoly.zero fullSpec)
                            end
                        end
                      val detEq =
                        GroebnerCtx.fromMPoly rCtx (elimRing,
                          MPoly.sub rCtx (detPoly gMat, MPoly.const rCtx (fullSpec, #one rCtx)))
                      val actEqs =
                        List.tabulate (numVars, fn j =>
                          let
                            fun buildTerms (gIdx, acc) =
                              if gIdx >= gCount then acc
                              else
                                let
                                  val rm = Vector.sub (repVec, gIdx)
                                  fun sumI (i, a2) =
                                    if i >= numVars then a2
                                    else
                                      let val c = Vector.sub (Vector.sub (rm, i), j) in
                                        if #isZero rCtx c then sumI (i + 1, a2)
                                        else
                                          let
                                            val mo =
                                              Vector.tabulate (totalVars, fn idx =>
                                                if idx = gIdx then 1
                                                else if idx = gCount + i then 1
                                                else 0)
                                          in
                                            sumI (i + 1, (c, mo) :: a2)
                                          end
                                      end
                                in
                                  buildTerms (gIdx + 1, sumI (0, acc))
                                end
                            val yTerm = (#neg rCtx (#one rCtx), unitMono (totalVars, gCount + numVars + j))
                          in
                            GroebnerCtx.fromTerms rCtx (elimRing, yTerm :: buildTerms (0, []))
                          end)
                    in
                      detEq :: actEqs
                    end)
                end

            | SLLieReps _ =>
                (* Bruhat cell parameterization: product of exp(u_k N_k) and diagonalized Cartan tori D_j(t_j, s_j) *)
                let
                  val (nilps, nonNilps) =
                    List.partition (fn m => not (isZeroMat (rCtx, m)) andalso matIsNilpotent (rCtx, numVars, m)) lieGens
                  (* Ensure Cartan generators exist (for sl_2 when only E, F given, H = [F, E]) *)
                  val cartans0 =
                    if not (List.null nonNilps) then nonNilps
                    else
                      case nilps of
                        n1 :: n2 :: _ =>
                          let val comm = MatCtx.subMat rCtx (MatCtx.mul rCtx (n2, n1), MatCtx.mul rCtx (n1, n2)) in
                            if isZeroMat (rCtx, comm) then [] else [comm]
                          end
                      | _ => []
                  val diagCartans =
                    List.mapPartial (fn h => diagonalizeCartan (fctx, numVars, h)) cartans0
                  val numNilp = List.length nilps
                  val numTor = List.length diagCartans
                  val uVars = makeFreshNames (existingXY, "u", numNilp)
                  val tVars = makeFreshNames (Vector.concat [existingXY, uVars], "t", numTor)
                  val sVars = makeFreshNames (Vector.concat [existingXY, uVars, tVars], "s", numTor)
                  val gVars = Vector.concat [uVars, tVars, sVars]
                  val gCount = numNilp + 2 * numTor
                  val totalVars = gCount + 2 * numVars
                  (* Split nilpotents into first half and second half around the Cartan torus *)
                  val halfN = numNilp div 2
                  val nilpsLeft = List.take (nilps, halfN)
                  val nilpsRight = List.drop (nilps, halfN)
                in
                  runElim (gVars, fn (fullSpec, elimRing) =>
                    let
                      val idP =
                        Vector.tabulate (numVars, fn i =>
                          Vector.tabulate (numVars, fn j =>
                            if i = j then MPoly.const rCtx (fullSpec, #one rCtx) else MPoly.zero fullSpec))
                      val matLeft =
                        let
                          fun go ([], _, acc) = acc
                            | go (nm :: rest, idx, acc) =
                                go (rest, idx + 1,
                                  mpolyMatMul (rCtx, fullSpec)
                                    (acc, expNilpotentPolyMat (fctx, fullSpec, numVars, idx, nm)))
                        in
                          go (nilpsLeft, 0, idP)
                        end
                      val matMid =
                        let
                          fun go ([], _, acc) = acc
                            | go ((pM, pI, ws) :: rest, j, acc) =
                                let
                                  val dM =
                                    buildCartanTorusPolyMat
                                      (rCtx, fullSpec, numVars, numNilp + j, numNilp + numTor + j, pM, pI, ws)
                                in
                                  go (rest, j + 1, mpolyMatMul (rCtx, fullSpec) (acc, dM))
                                end
                        in
                          go (diagCartans, 0, matLeft)
                        end
                      val rhoMat =
                        let
                          fun go ([], _, acc) = acc
                            | go (nm :: rest, idx, acc) =
                                go (rest, idx + 1,
                                  mpolyMatMul (rCtx, fullSpec)
                                    (acc, expNilpotentPolyMat (fctx, fullSpec, numVars, halfN + idx, nm)))
                        in
                          go (nilpsRight, 0, matMid)
                        end
                      val torEqs =
                        List.tabulate (numTor, fn j =>
                          let
                            val moTS =
                              Vector.tabulate (totalVars, fn idx =>
                                if idx = numNilp + j orelse idx = numNilp + numTor + j then 1 else 0)
                          in
                            GroebnerCtx.fromTerms rCtx (elimRing,
                              [(#one rCtx, moTS), (#neg rCtx (#one rCtx), zeroMono totalVars)])
                          end)
                      val actEqs =
                        List.tabulate (numVars, fn j =>
                          let
                            fun sumI (i, acc) =
                              if i >= numVars then acc
                              else
                                let
                                  val mij = Vector.sub (Vector.sub (rhoMat, i), j)
                                in
                                  if MPoly.isZero mij then sumI (i + 1, acc)
                                  else
                                    let val xi = MPoly.fromTerms rCtx (fullSpec, [(#one rCtx, unitMono (totalVars, gCount + i))]) in
                                      sumI (i + 1, MPoly.add rCtx (acc, MPoly.mul rCtx (xi, mij)))
                                    end
                                end
                            val yj = MPoly.fromTerms rCtx (fullSpec, [(#one rCtx, unitMono (totalVars, gCount + numVars + j))])
                            val diff = MPoly.sub rCtx (sumI (0, MPoly.zero fullSpec), yj)
                          in
                            GroebnerCtx.fromMPoly rCtx (elimRing, diff)
                          end)
                    in
                      torEqs @ actEqs
                    end)
                end
          end

      | MatrixGroup mats =>
          (* Finite group Derksen ideal: intersection_{g in G} <y_j - (x * g)_j> in K[x, y] *)
          (case enumerateMats (bdg, fctx, numVars, mats) of
             NONE => MathError.Undetermined {reason = "group order exceeded budget", partial = []}
           | SOME grp =>
               let
                 val totalXY = 2 * numVars
                 val xyRing : GroebnerCtx.ring = {spec = xySpec, order = GroebnerCtx.GrevLex}
                 fun idealForMat (g : 'a MatCtx.mat) : 'a GroebnerCtx.poly list =
                   List.tabulate (numVars, fn j =>
                     let
                       fun collect (i, acc) =
                         if i >= numVars then acc
                         else
                           let val c = Vector.sub (Vector.sub (g, i), j) in
                             if #isZero rCtx c then collect (i + 1, acc)
                             else collect (i + 1, (c, unitMono (totalXY, i)) :: acc)
                           end
                       val yTerm = (#neg rCtx (#one rCtx), unitMono (totalXY, numVars + j))
                     in
                       GroebnerCtx.fromTerms rCtx (xyRing, yTerm :: collect (0, []))
                     end)
                 fun intersectIdeals (i1 : 'a GroebnerCtx.poly list, i2 : 'a GroebnerCtx.poly list)
                       : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
                   let
                     val tName = Vector.sub (makeFreshNames (#vars xySpec, "t", 1), 0)
                     val tSpec : MPoly.ring_spec = {vars = Vector.concat [Vector.fromList [tName], #vars xySpec]}
                     val tOrder = GroebnerCtx.Block (1, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
                     val tRing : GroebnerCtx.ring = {spec = tSpec, order = tOrder}
                     val nT = totalXY + 1
                     val tPoly = GroebnerCtx.fromTerms rCtx (tRing, [(#one rCtx, unitMono (nT, 0))])
                     val oneMinusT =
                       GroebnerCtx.fromTerms rCtx (tRing,
                         [(#one rCtx, zeroMono nT), (#neg rCtx (#one rCtx), unitMono (nT, 0))])
                     fun liftPoly p =
                       GroebnerCtx.fromTerms rCtx (tRing,
                         List.map (fn (c, m) =>
                           (c, Vector.tabulate (nT, fn k => if k = 0 then 0 else Vector.sub (m, k - 1))))
                           (GroebnerCtx.toTerms p))
                     val gens =
                       List.map (fn p => GroebnerCtx.mul rCtx (tPoly, liftPoly p)) i1
                       @ List.map (fn p => GroebnerCtx.mul rCtx (oneMinusT, liftPoly p)) i2
                   in
                     case F4.groebner bdg f4SugarOpts fctx (tRing, gens) of
                       MathError.Undetermined {reason, partial} =>
                         MathError.Undetermined {reason = reason, partial = #partialBasis partial}
                     | MathError.Decided {basis, ...} =>
                         let
                           val proj =
                             List.mapPartial (fn p =>
                               case GroebnerCtx.leadMono p of
                                 NONE => NONE
                               | SOME lm =>
                                   if Vector.sub (lm, 0) <> 0 then NONE
                                   else
                                     SOME (GroebnerCtx.fromTerms rCtx (xyRing,
                                       List.map (fn (c, m) =>
                                         (c, Vector.tabulate (totalXY, fn k => Vector.sub (m, k + 1))))
                                         (GroebnerCtx.toTerms p)))) basis
                         in
                           MathError.Decided proj
                         end
                   end
                 fun loop ([], acc) =
                       MathError.Decided (List.map (fn p => polyMonic fctx (GroebnerCtx.toMPoly rCtx p)) acc)
                   | loop (g :: gs, acc) =
                       case intersectIdeals (acc, idealForMat g) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided nextAcc => loop (gs, nextAcc)
               in
                 case grp of
                   [] => MathError.Decided []
                 | g0 :: rest => loop (rest, idealForMat g0)
               end)

      | PermGroup ps =>
          let
            val mats = List.map (fn p => permToMatrix (rCtx, numVars, p)) ps
          in
            derksenIdeal bdg (IR {fctx = fctx, spec = sp, numVars = numVars, action = MatrixGroup mats})
          end
    end

  (* Exact Weyl-complement Reynolds projection for semisimple SL_dim in char 0:
     W_d = W_d^g (+) (g . W_d), projecting homogeneous h onto W_d^g along g . W_d. *)
  fun slReynoldsProject (bdg : budget, ir as IR {fctx, spec = sp, numVars, action},
                         h : 'a MPoly.mpoly) : ('a MPoly.mpoly, string) MathError.decision =
    let
      val rCtx = #ring fctx
      val d = MPoly.totalDegree h
    in
      if MPoly.isZero h orelse d <= 0 then MathError.Decided h
      else if isInvariant (ir, h) then MathError.Decided h
      else
        case action of
          SLAction {dim, reps} =>
            (case allMonosOfDegree (numVars, d, #maxMatrixCols bdg) of
               NONE => MathError.Undetermined {reason = "degree space exceeded budget", partial = "budget"}
             | SOME monos =>
                 (case invariantsOfDegree bdg (ir, d) of
                    MathError.Undetermined {reason, ...} =>
                      MathError.Undetermined {reason = reason, partial = reason}
                  | MathError.Decided invBasis =>
                      if List.null invBasis then MathError.Decided (MPoly.zero sp)
                      else
                        let
                          val (_, lieGens) = classifySLAction (fctx, numVars, dim, reps)
                          val numMonos = List.length monos
                          val monoVec = Vector.fromList monos
                          val monoIndex =
                            let
                              fun build ([], _, mp) = mp
                                | build (m :: ms, i, mp) = build (ms, i + 1, MonoMap.insert (mp, m, i))
                            in
                              build (monos, 0, MonoMap.empty)
                            end
                          (* Build basis of g . W_d = sum_M im(D_M|_d) via spanInsertPoly *)
                          val (_, imPolys) =
                            List.foldl (fn (matM, (st0, acc0)) =>
                              List.foldl (fn (mo, (st, acc)) =>
                                let
                                  val dm = applyDeriv rCtx (matM, MPoly.fromTerms rCtx (sp, [(#one rCtx, mo)]))
                                in
                                  if MPoly.isZero dm then (st, acc)
                                  else
                                    let val (isNew, st') = spanInsertPoly fctx (st, dm) in
                                      if isNew then (st', dm :: acc) else (st, acc)
                                    end
                                end) (st0, acc0) monos) (emptySpan, []) lieGens
                          val allBasis = invBasis @ List.rev imPolys
                          val invCnt = List.length invBasis
                          val totalCols = List.length allBasis
                        in
                          if totalCols <> numMonos then
                            MathError.Undetermined {
                              reason = "representation is not completely reducible in degree " ^ Int.toString d,
                              partial = "not-reductive"
                            }
                          else
                            let
                              (* Solve x * A = hVec where row k of A is allBasis[k] *)
                              val trips =
                                let
                                  fun buildRows ([], _, acc) = acc
                                    | buildRows (p :: ps, rIdx, acc) =
                                        let
                                          val acc' =
                                            List.foldl (fn ((c, mo), a) =>
                                              (rIdx, MonoMap.lookup (monoIndex, mo), c) :: a)
                                              acc (MPoly.toTerms p)
                                        in
                                          buildRows (ps, rIdx + 1, acc')
                                        end
                                in
                                  buildRows (allBasis, 0, [])
                                end
                              val csr = SparseExactCore.fromTriplets rCtx
                                          {rows = numMonos, cols = numMonos, entries = trips}
                              val hMap =
                                List.foldl (fn ((c, mo), mp) => MonoMap.insert (mp, mo, c))
                                  MonoMap.empty (MPoly.toTerms h)
                              val hVec =
                                Vector.tabulate (numMonos, fn j =>
                                  case MonoMap.find (hMap, Vector.sub (monoVec, j)) of
                                    SOME c => c
                                  | NONE => #zero rCtx)
                              val sBdg = CommAlgBudget.toSparseBudget bdg
                            in
                              case SparseExactCore.solveLeft sBdg fctx (csr, hVec) of
                                NONE =>
                                  MathError.Undetermined {
                                    reason = "singular Weyl decomposition system",
                                    partial = "singular"
                                  }
                              | SOME sol =>
                                  let
                                    fun sumInv (i, [], acc) = acc
                                      | sumInv (i, b :: bs, acc) =
                                          if i >= invCnt then acc
                                          else
                                            let val ci = Vector.sub (sol, i) in
                                              if #isZero rCtx ci then sumInv (i + 1, bs, acc)
                                              else sumInv (i + 1, bs, MPoly.add rCtx (acc, MPoly.scale rCtx (ci, b)))
                                            end
                                  in
                                    MathError.Decided (sumInv (0, invBasis, MPoly.zero sp))
                                  end
                            end
                        end))
        | _ => MathError.Decided h
    end

  (* ---- Kemper's Optimal Primary Invariants ---- *)

  fun factorizationsInto (n : int, prod : int, minF : int, maxDeg : int) : int list list =
    if n = 1 then
      if prod >= minF andalso prod <= maxDeg then [[prod]] else []
    else
      let
        fun loop (f, acc) =
          if f > maxDeg orelse f * f > prod andalso n = 2 then List.rev acc
          else if f > prod then List.rev acc
          else if prod mod f = 0 then
            let
              val tails = factorizationsInto (n - 1, prod div f, f, maxDeg)
              val acc' = List.foldl (fn (tl, a) => (f :: tl) :: a) acc tails
            in
              loop (f + 1, acc')
            end
          else loop (f + 1, acc)
      in
        loop (minF, [])
      end

  fun sumInts (xs : int list) : int = List.foldl (op +) 0 xs

  (* Build candidate linear combinations of basis elements `bs` in degree d *)
  fun candidateCombinations (fctx : 'a RingCtx.field_ctx, bs : 'a MPoly.mpoly list) : 'a MPoly.mpoly list =
    let
      val rCtx = #ring fctx
      val pChar = #characteristic rCtx
      val k = List.length bs
      val bVec = Vector.fromList bs
      val singles = bs
      (* Pairs b_i + b_j and (if char <> 2) b_i - b_j *)
      fun pairs (i, j, acc) =
        if i >= k then List.rev acc
        else if j >= k then pairs (i + 1, i + 2, acc)
        else
          let
            val bi = Vector.sub (bVec, i)
            val bj = Vector.sub (bVec, j)
            val sumP = MPoly.add rCtx (bi, bj)
            val acc1 = sumP :: acc
            val acc2 =
              if pChar = IntInf.fromInt 2 then acc1
              else MPoly.sub rCtx (bi, bj) :: acc1
          in
            pairs (i, j + 1, acc2)
          end
      (* Triples b_i + b_j + b_l *)
      fun triples (i, j, l, acc) =
        if i >= k orelse k > 10 then List.rev acc
        else if j >= k then triples (i + 1, i + 2, i + 3, acc)
        else if l >= k then triples (i, j + 1, j + 2, acc)
        else
          let
            val s =
              MPoly.add rCtx
                (MPoly.add rCtx (Vector.sub (bVec, i), Vector.sub (bVec, j)),
                 Vector.sub (bVec, l))
          in
            triples (i, j, l + 1, s :: acc)
          end
      (* Over small fields like F_2 with small k <= 6, include all remaining subsets *)
      fun allSums () =
        if k <= 3 orelse k > 6 then []
        else
          let
            fun subsets (idx, curOpt, cnt, acc) =
              if idx >= k then
                case curOpt of
                  SOME p => if cnt >= 4 then p :: acc else acc
                | NONE => acc
              else
                let
                  val b = Vector.sub (bVec, idx)
                  val acc1 = subsets (idx + 1, curOpt, cnt, acc)
                  val nextOpt =
                    case curOpt of
                      NONE => SOME b
                    | SOME p => SOME (MPoly.add rCtx (p, b))
                in
                  subsets (idx + 1, nextOpt, cnt + 1, acc1)
                end
          in
            List.rev (subsets (0, NONE, 0, []))
          end
      (* Weighted deterministic combinations for char 0 or char > 2 *)
      fun weightedCombos () =
        if k < 2 orelse pChar = IntInf.fromInt 2 then []
        else
          let
            fun mkCombo seed =
              let
                fun go (i, st, acc) =
                  if i >= k then acc
                  else
                    let
                      val st' = (st * 1103515245 + 12345) mod 65536
                      val raw = (st' mod 7) - 3
                      val cVal = if raw = 0 then 1 else raw
                      val c = #fromInt rCtx (IntInf.fromInt cVal)
                      val term = MPoly.scale rCtx (c, Vector.sub (bVec, i))
                    in
                      go (i + 1, st', MPoly.add rCtx (acc, term))
                    end
              in
                go (1, seed, Vector.sub (bVec, 0))
              end
          in
            List.tabulate (4, fn t => mkCombo (t * 17 + 5))
          end
    in
      singles @ pairs (0, 1, []) @ triples (0, 1, 2, []) @ allSums () @ weightedCombos ()
    end

  fun primaryInvariantsFinite (bdg : budget, ir as IR {fctx, spec = sp, numVars, ...})
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val maxDeg = #maxDegree bdg
      val gbRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
    in
      case groupOrderOpt bdg ir of
        NONE =>
          MathError.Undetermined {reason = "group order exceeded budget", partial = []}
      | SOME ordInf =>
          let
            val ordG = IntInf.toInt ordInf
            val isMod = isModular bdg ir
            val molOpt =
              if isMod then NONE
              else
                (case molienSeries bdg ir of
                   MathError.Decided phi => SOME phi
                 | MathError.Undetermined _ => NONE)
                handle MathError.Error {kind = MathError.Unsupported, ...} => NONE

            (* Pure functional memo table of invariantsOfDegree (immutable) *)
            fun getDegBasis (d : int, cache : ('a MPoly.mpoly list) IntMap.map)
                  : ('a MPoly.mpoly list * ('a MPoly.mpoly list) IntMap.map, string) MathError.decision =
              case IntMap.find (cache, d) of
                SOME bs => MathError.Decided (bs, cache)
              | NONE =>
                  (case invariantsOfDegree bdg (ir, d) of
                     MathError.Undetermined {reason, ...} =>
                       MathError.Undetermined {reason = reason, partial = reason}
                   | MathError.Decided bs =>
                       MathError.Decided (bs, IntMap.insert (cache, d, bs)))

            (* Try to find HSOP for a fixed degree tuple `degs` *)
            fun tryTuple (degs : int list, cache0 : ('a MPoly.mpoly list) IntMap.map)
                  : ('a MPoly.mpoly list option * ('a MPoly.mpoly list) IntMap.map, string) MathError.decision =
              let
                val uniqDegs = dedupBy Int.compare degs
                fun loadAll ([], c) = MathError.Decided c
                  | loadAll (d :: ds, c) =
                      (case getDegBasis (d, c) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided (_, c') => loadAll (ds, c'))
              in
                case loadAll (uniqDegs, cache0) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided cache1 =>
                    if List.exists (fn d => List.null (IntMap.lookup (cache1, d))) uniqDegs then
                      MathError.Decided (NONE, cache1)
                    else
                      let
                        fun backtrack (k : int, partialPs : 'a MPoly.mpoly list,
                                       partialGb : 'a GroebnerCtx.poly list, remDegs : int list)
                              : ('a MPoly.mpoly list option, string) MathError.decision =
                          case remDegs of
                            [] => MathError.Decided (SOME (List.rev partialPs))
                          | dk :: restDegs =>
                              let
                                val targetDim = numVars - k
                                val rawBasis = IntMap.lookup (cache1, dk)
                                (* Filter basis elements nonzero mod partialGb *)
                                val usefulBasis =
                                  if List.null partialGb then rawBasis
                                  else
                                    List.filter (fn b =>
                                      let
                                        val gp = GroebnerCtx.fromMPoly rCtx (gbRing, b)
                                        val nf = GroebnerCtx.normalFormField fctx (gp, partialGb)
                                      in
                                        not (GroebnerCtx.isZero nf)
                                      end) rawBasis
                              in
                                if List.null usefulBasis then MathError.Decided NONE
                                else
                                  (* Kemper prime-avoidance check: dim(I_{k-1} + <B_{d_k}>) must be <= n - k *)
                                  case idealDimAndGb (bdg, fctx, sp, partialPs @ usefulBasis) of
                                    MathError.Undetermined u => MathError.Undetermined u
                                  | MathError.Decided (allDim, _) =>
                                      if allDim > targetDim then MathError.Decided NONE
                                      else
                                        let
                                          val cands = candidateCombinations (fctx, usefulBasis)
                                          fun tryCands [] = MathError.Decided NONE
                                            | tryCands (cand :: cs) =
                                                if MPoly.isZero cand then tryCands cs
                                                else
                                                  let val cNorm = polyMonic fctx cand in
                                                    case idealDimAndGb (bdg, fctx, sp, partialPs @ [cNorm]) of
                                                      MathError.Undetermined _ => tryCands cs
                                                    | MathError.Decided (dNew, gbNew) =>
                                                        if dNew = targetDim then
                                                          (case backtrack (k + 1, cNorm :: partialPs, gbNew, restDegs) of
                                                             MathError.Undetermined u => MathError.Undetermined u
                                                           | MathError.Decided (SOME res) => MathError.Decided (SOME res)
                                                           | MathError.Decided NONE => tryCands cs)
                                                        else tryCands cs
                                                  end
                                        in
                                          tryCands cands
                                        end
                              end
                      in
                        case backtrack (1, [], [], degs) of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided resOpt => MathError.Decided (resOpt, cache1)
                      end
              end

            (* Enumerate products P = mult * |G| for mult = 1, 2, ... *)
            val maxProd =
              let
                fun powCap (i, acc) =
                  if i >= numVars then acc
                  else if acc > 1000000 then 1000000
                  else powCap (i + 1, acc * Int.max (1, maxDeg))
              in
                Int.min (powCap (0, 1), Int.max (ordG * 64, #maxSPolys bdg * 8))
              end
            fun searchMult (mult : int, cache : ('a MPoly.mpoly list) IntMap.map) =
              let val prod = mult * ordG in
                if prod > maxProd then
                  MathError.Undetermined {reason = "primary invariant search exceeded degree/product budget",
                                          partial = []}
                else
                  let
                    val tuples0 = factorizationsInto (numVars, prod, 1, maxDeg)
                    val tuplesFiltered =
                      case molOpt of
                        NONE => tuples0
                      | SOME phi =>
                          List.filter (fn degs =>
                            Option.isSome (molienHironakaNumerator (phi, degs))) tuples0
                    val tuplesSorted =
                      mergeSortBy (fn (a, b) => Int.compare (sumInts a, sumInts b)) tuplesFiltered
                    fun tryList ([], c) = MathError.Decided (NONE, c)
                      | tryList (t :: ts, c) =
                          (case tryTuple (t, c) of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided (SOME ps, c') => MathError.Decided (SOME ps, c')
                           | MathError.Decided (NONE, c') => tryList (ts, c'))
                  in
                    case tryList (tuplesSorted, cache) of
                      MathError.Undetermined {reason, ...} =>
                        MathError.Undetermined {reason = reason, partial = []}
                    | MathError.Decided (SOME ps, _) => MathError.Decided ps
                    | MathError.Decided (NONE, cache') => searchMult (mult + 1, cache')
                  end
              end
          in
            searchMult (1, IntMap.empty)
          end
    end

  (* ---- Reductive Invariants (Torus Hilbert Basis / SL Derksen Algorithm) ---- *)

  fun reductiveInvariants (bdg : budget) (ir as IR {fctx, spec = sp, numVars, action})
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.reductiveInvariants", bdg)
      val rCtx = #ring fctx
    in
      case action of
        TorusAction weights =>
          (case torusHilbertBasis (bdg, numVars, weights) of
             MathError.Undetermined {reason, partial} =>
               MathError.Undetermined {
                 reason = reason,
                 partial = List.map (fn m => MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])) partial
               }
           | MathError.Decided monos =>
               let
                 val polys = List.map (fn m => MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])) monos
               in
                 MathError.Decided (sortInvarBasis rCtx polys)
               end)
      | SLAction _ =>
          let
            val pChar = #characteristic rCtx
            val () =
              if pChar <> zeroI then
                MathError.raiseError (MathError.Unsupported, "InvarRing.reductiveInvariants",
                  "Derksen algorithm for SLAction requires characteristic 0")
              else ()
          in
            case derksenIdeal bdg ir of
              MathError.Undetermined {reason, ...} =>
                MathError.Undetermined {reason = reason, partial = []}
            | MathError.Decided derkGens =>
                let
                  (* Substitute y_0 = ... = y_{n-1} = 0 into every generator of D *)
                  fun evalYZero (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
                    let
                      val termsX =
                        List.mapPartial (fn (c, mo) =>
                          let
                            fun yZero i =
                              i >= 2 * numVars orelse (Vector.sub (mo, i) = 0 andalso yZero (i + 1))
                          in
                            if yZero numVars then
                              SOME (c, Vector.tabulate (numVars, fn i => Vector.sub (mo, i)))
                            else NONE
                          end) (MPoly.toTerms p)
                    in
                      MPoly.fromTerms rCtx (sp, termsX)
                    end
                  val nullConeGens =
                    List.concat (List.map (fn g =>
                      let val g0 = evalYZero g in
                        if MPoly.isZero g0 then [] else polySplitHomog (rCtx, g0)
                      end) derkGens)
                  (* Project each homogeneous generator onto K[x]^G via exact Weyl Reynolds projection *)
                  fun projectAll ([], acc) = MathError.Decided (List.rev acc)
                    | projectAll (h :: hs, acc) =
                        (case slReynoldsProject (bdg, ir, h) of
                           MathError.Undetermined {reason, ...} =>
                             MathError.Undetermined {reason = reason, partial = List.rev acc}
                         | MathError.Decided rh =>
                             if MPoly.isZero rh orelse MPoly.totalDegree rh <= 0 then
                               projectAll (hs, acc)
                             else
                               projectAll (hs, polyMonic fctx rh :: acc))
                in
                  case projectAll (nullConeGens, []) of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided invs =>
                      MathError.Decided (minimizeHomogGenerators (bdg, fctx, sp, invs))
                end
          end
      | MatrixGroup _ =>
          if isModular bdg ir then
            MathError.raiseError (MathError.Unsupported, "InvarRing.reductiveInvariants",
              "modular finite group is not linearly reductive")
          else
            fundamentalInvariants bdg ir
      | PermGroup _ =>
          if isModular bdg ir then
            MathError.raiseError (MathError.Unsupported, "InvarRing.reductiveInvariants",
              "modular finite group is not linearly reductive")
          else
            fundamentalInvariants bdg ir
    end

  and primaryInvariants (bdg : budget) (ir as IR {fctx, spec = sp, action, ...})
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.primaryInvariants", bdg)
    in
      case action of
        MatrixGroup _ => primaryInvariantsFinite (bdg, ir)
      | PermGroup _ => primaryInvariantsFinite (bdg, ir)
      | _ =>
          (* Reductive group HSOP: compute fundamental invariants and find HSOP of K[fund] = K[y]/I_rel *)
          (case reductiveInvariants bdg ir of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided [] => MathError.Decided []
           | MathError.Decided fund =>
               (case algebraRelations bdg (ir, fund) of
                  MathError.Undetermined {reason, ...} =>
                    MathError.Undetermined {reason = reason, partial = []}
                | MathError.Decided {spec = relSpec, relations} =>
                    if List.null relations then
                      MathError.Decided fund
                    else
                      let
                        val rCtx = #ring fctx
                        val m = List.length fund
                        val fundVec = Vector.fromList fund
                      in
                        case idealDimAndGb (bdg, fctx, relSpec, relations) of
                          MathError.Undetermined {reason, ...} =>
                            MathError.Undetermined {reason = reason, partial = []}
                        | MathError.Decided (krullDim, _) =>
                            if krullDim <= 0 then MathError.Decided []
                            else
                              let
                                val yVars =
                                  List.tabulate (m, fn i =>
                                    (MPoly.fromTerms rCtx (relSpec, [(#one rCtx, unitMono (m, i))]),
                                     Vector.sub (fundVec, i)))
                                (* Group by degree for homogeneous combinations *)
                                val pairCands =
                                  let
                                    fun mkPairs (i, j, acc) =
                                      if i >= m then List.rev acc
                                      else if j >= m then mkPairs (i + 1, i + 2, acc)
                                      else
                                        let
                                          val fi = Vector.sub (fundVec, i)
                                          val fj = Vector.sub (fundVec, j)
                                        in
                                          if MPoly.totalDegree fi = MPoly.totalDegree fj then
                                            let
                                              val yi = MPoly.fromTerms rCtx (relSpec, [(#one rCtx, unitMono (m, i))])
                                              val yj = MPoly.fromTerms rCtx (relSpec, [(#one rCtx, unitMono (m, j))])
                                            in
                                              mkPairs (i, j + 1,
                                                (MPoly.add rCtx (yi, yj), MPoly.add rCtx (fi, fj)) :: acc)
                                            end
                                          else mkPairs (i, j + 1, acc)
                                        end
                                  in
                                    yVars @ mkPairs (0, 1, [])
                                  end
                                fun pick (k, curRelPolys, curPrimPolys) =
                                  if k = krullDim then
                                    MathError.Decided (SOME (List.rev curPrimPolys))
                                  else
                                    let
                                      val targetDim = krullDim - k - 1
                                      fun tryC [] = MathError.Decided NONE
                                        | tryC ((yp, fp) :: cs) =
                                            (case idealDimAndGb (bdg, fctx, relSpec, curRelPolys @ [yp]) of
                                               MathError.Undetermined _ => tryC cs
                                             | MathError.Decided (dNew, _) =>
                                                 if dNew = targetDim then
                                                   (case pick (k + 1, curRelPolys @ [yp], polyMonic fctx fp :: curPrimPolys) of
                                                      MathError.Decided (SOME res) => MathError.Decided (SOME res)
                                                    | MathError.Decided NONE => tryC cs
                                                    | MathError.Undetermined u => MathError.Undetermined u)
                                                 else tryC cs)
                                    in
                                      tryC pairCands
                                    end
                              in
                                case pick (0, relations, []) of
                                  MathError.Decided (SOME ps) => MathError.Decided ps
                                | MathError.Decided NONE =>
                                    MathError.Undetermined {reason = "no linear HSOP found for reductive algebra",
                                                            partial = []}
                                | MathError.Undetermined {reason, ...} =>
                                    MathError.Undetermined {reason = reason, partial = []}
                              end
                      end))
    end

  (* ---- Hironaka Secondary Invariants (Non-Modular & Kemper/Symonds Modular!) ---- *)

  and secondaryInvariants (bdg : budget) (ir as IR {fctx, spec = sp, numVars, action},
                                          primaries : 'a MPoly.mpoly list)
        : ('a hironaka, 'a MPoly.mpoly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.secondaryInvariants", bdg)
      val rCtx = #ring fctx
      val oneP = MPoly.const rCtx (sp, #one rCtx)
      val () =
        List.app (fn p =>
          if not (equalSpec (MPoly.spec p, sp)) then
            MathError.raiseError (MathError.RingMismatch, "InvarRing.secondaryInvariants",
              "primary invariant does not match ambient ring spec")
          else if MPoly.isZero p orelse MPoly.totalDegree p < 1 orelse not (polyIsHomogeneous p) then
            MathError.raiseError (MathError.Domain, "InvarRing.secondaryInvariants",
              "primary invariants must be homogeneous of positive degree")
          else if not (isInvariant (ir, p)) then
            MathError.raiseError (MathError.Domain, "InvarRing.secondaryInvariants",
              "supplied primary polynomial is not invariant under the group")
          else ()) primaries
    in
      case action of
        TorusAction _ =>
          (case reductiveInvariants bdg ir of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided fund =>
               let
                 val irred =
                   List.filter (fn f => not (List.exists (fn p => MPoly.equal rCtx (f, p)) primaries)) fund
               in
                 MathError.Decided {
                   primary = primaries,
                   secondary = oneP :: irred,
                   irreducibleSecondary = irred,
                   isCohenMacaulay = true
                 }
               end)
      | SLAction _ =>
          (case reductiveInvariants bdg ir of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided fund =>
               let
                 val irred =
                   List.filter (fn f => not (List.exists (fn p => MPoly.equal rCtx (f, p)) primaries)) fund
               in
                 MathError.Decided {
                   primary = primaries,
                   secondary = oneP :: irred,
                   irreducibleSecondary = irred,
                   isCohenMacaulay = true
                 }
               end)
      | _ =>
          (* Finite group (both non-modular and modular!) *)
          let
            val () =
              if List.length primaries <> numVars then
                MathError.raiseError (MathError.Domain, "InvarRing.secondaryInvariants",
                  "expected " ^ Int.toString numVars ^ " primary invariants, got "
                  ^ Int.toString (List.length primaries))
              else ()
          in
            case idealDimAndGb (bdg, fctx, sp, primaries) of
              MathError.Undetermined {reason, ...} =>
                MathError.Undetermined {reason = reason, partial = [oneP]}
            | MathError.Decided (dimP, gbP) =>
                let
                  val () =
                    if dimP <> 0 then
                      MathError.raiseError (MathError.Domain, "InvarRing.secondaryInvariants",
                        "supplied primary invariants do not form a homogeneous system of parameters (dim = "
                        ^ Int.toString dimP ^ ")")
                    else ()
                in
                  case groupOrderOpt bdg ir of
                    NONE =>
                      MathError.Undetermined {reason = "group order exceeded budget", partial = [oneP]}
                  | SOME ordInf =>
                      let
                        val degs = List.map MPoly.totalDegree primaries
                        val prodDegs = List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) oneI degs
                        val () =
                          if IntInf.rem (prodDegs, ordInf) <> zeroI then
                            MathError.raiseError (MathError.Domain, "InvarRing.secondaryInvariants",
                              "product of primary degrees is not divisible by group order")
                          else ()
                        val freeRank = IntInf.toInt (IntInf.div (prodDegs, ordInf))
                        val isMod = isModular bdg ir
                        val gbRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
                        val cap = Int.max (512, #maxMatrixRows bdg)

                        (* Try non-modular Molien-guided Hironaka algorithm first when available *)
                        val molNumOpt =
                          if isMod then NONE
                          else
                            (case molienSeries bdg ir of
                               MathError.Decided phi => molienHironakaNumerator (phi, degs)
                             | MathError.Undetermined _ => NONE)
                            handle MathError.Error {kind = MathError.Unsupported, ...} => NONE
                      in
                        case molNumOpt of
                          SOME secCounts =>
                            (* Exact Non-Modular Hironaka Algorithm *)
                            let
                              val maxD = Vector.length secCounts - 1
                              fun nfMPoly (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
                                GroebnerCtx.toMPoly rCtx
                                  (GroebnerCtx.normalFormField fctx
                                    (GroebnerCtx.fromMPoly rCtx (gbRing, p), gbP))
                              fun degLoop (d : int, secRev : 'a MPoly.mpoly list,
                                           irredRev : ('a MPoly.mpoly * int) list) =
                                if d > maxD then
                                  MathError.Decided {
                                    primary = primaries,
                                    secondary = List.rev secRev,
                                    irreducibleSecondary = List.rev (List.map #1 irredRev),
                                    isCohenMacaulay = true
                                  }
                                else
                                  let val need = Vector.sub (secCounts, d) in
                                    if need <= 0 then degLoop (d + 1, secRev, irredRev)
                                    else
                                      let
                                        (* 1. Try reducible products of already-found irreducible secondaries *)
                                        val redCands =
                                          case powerProductsOfDegree (rCtx, sp, List.rev irredRev, d, 2, cap) of
                                            SOME ps => ps
                                          | NONE => []
                                        fun tryRed ([], have, st, sAcc) = (have, st, sAcc)
                                          | tryRed (q :: qs, have, st, sAcc) =
                                              if have >= need then (have, st, sAcc)
                                              else
                                                let
                                                  val qNorm = polyMonic fctx q
                                                  val nf = nfMPoly qNorm
                                                in
                                                  if MPoly.isZero nf then tryRed (qs, have, st, sAcc)
                                                  else
                                                    let val (indep, st') = spanInsertPoly fctx (st, nf) in
                                                      if indep then tryRed (qs, have + 1, st', qNorm :: sAcc)
                                                      else tryRed (qs, have, st, sAcc)
                                                    end
                                                end
                                        val (have1, st1, secRev1) = tryRed (redCands, 0, emptySpan, secRev)
                                      in
                                        if have1 >= need then
                                          degLoop (d + 1, secRev1, irredRev)
                                        else
                                          (* 2. Fill remaining slots with irreducible secondaries from K[x]^G_d *)
                                          (case invariantsOfDegree bdg (ir, d) of
                                             MathError.Undetermined {reason, ...} =>
                                               MathError.Undetermined {reason = reason, partial = List.rev secRev1}
                                           | MathError.Decided basisD =>
                                               let
                                                 fun tryIrred ([], have, st, sAcc, iAcc) = (have, st, sAcc, iAcc)
                                                   | tryIrred (b :: bs, have, st, sAcc, iAcc) =
                                                       if have >= need then (have, st, sAcc, iAcc)
                                                       else
                                                         let
                                                           val bNorm = polyMonic fctx b
                                                           val nf = nfMPoly bNorm
                                                         in
                                                           if MPoly.isZero nf then tryIrred (bs, have, st, sAcc, iAcc)
                                                           else
                                                             let val (indep, st') = spanInsertPoly fctx (st, nf) in
                                                               if indep then
                                                                 tryIrred (bs, have + 1, st', bNorm :: sAcc, (bNorm, d) :: iAcc)
                                                               else
                                                                 tryIrred (bs, have, st, sAcc, iAcc)
                                                             end
                                                         end
                                                 val (_, _, secRev2, irredRev2) =
                                                   tryIrred (basisD, have1, st1, secRev1, irredRev)
                                               in
                                                 degLoop (d + 1, secRev2, irredRev2)
                                               end)
                                      end
                                  end
                            in
                              degLoop (1, [oneP], [])
                            end

                        | NONE =>
                            (* Exact Kemper/Symonds Modular Secondary Algorithm (both CM and non-CM!):
                               By Symonds (2011, Annals of Math., Cor. 0.4), every minimal secondary invariant
                               has degree <= sum_{i=1}^n (d_i - 1).
                               By Graded Nakayama + torsion-free rank theorem,
                               K[x]^G is Cohen-Macaulay iff |secondary| = prod(d_i) / |G|. *)
                            let
                              val maxD = List.foldl (fn (d, acc) => acc + (d - 1)) 0 degs
                              val primPairs = ListPair.zip (primaries, degs)
                              (* Precompute all degree-k monomial products of primaries for 0 <= k <= maxD *)
                              val pMonosOpt =
                                let
                                  fun build (k, acc) =
                                    if k > maxD then SOME (Vector.fromList (List.rev acc))
                                    else if k = 0 then build (k + 1, [oneP] :: acc)
                                    else
                                      case powerProductsOfDegree (rCtx, sp, primPairs, k, 1, cap) of
                                        SOME ps => build (k + 1, ps :: acc)
                                      | NONE => NONE
                                in
                                  build (0, [])
                                end
                            in
                              case pMonosOpt of
                                NONE =>
                                  MathError.Undetermined {
                                    reason = "primary monomial span exceeded matrix row budget",
                                    partial = [oneP]
                                  }
                              | SOME pMonosByDeg =>
                                  let
                                    fun degLoop (d : int, secRev : ('a MPoly.mpoly * int) list,
                                                 irredRev : ('a MPoly.mpoly * int) list) =
                                      if d > maxD then
                                        let
                                          val secList = List.rev (List.map #1 secRev)
                                          val irredList = List.rev (List.map #1 irredRev)
                                          val isCM = (List.length secList = freeRank)
                                        in
                                          MathError.Decided {
                                            primary = primaries,
                                            secondary = secList,
                                            irreducibleSecondary = irredList,
                                            isCohenMacaulay = isCM
                                          }
                                        end
                                      else
                                        case invariantsOfDegree bdg (ir, d) of
                                          MathError.Undetermined {reason, ...} =>
                                            MathError.Undetermined {reason = reason,
                                                                    partial = List.rev (List.map #1 secRev)}
                                        | MathError.Decided basisD =>
                                            let
                                              val dimRd = List.length basisD
                                              (* Span V_d of all p^a * s_j of total degree d *)
                                              val spanVd =
                                                List.foldl (fn ((sPoly, sDeg), st0) =>
                                                  let val remD = d - sDeg in
                                                    if remD < 0 then st0
                                                    else
                                                      let val pProds = Vector.sub (pMonosByDeg, remD) in
                                                        List.foldl (fn (pp, st) =>
                                                          #2 (spanInsertPoly fctx (st, MPoly.mul rCtx (pp, sPoly))))
                                                          st0 pProds
                                                      end
                                                  end) emptySpan secRev
                                            in
                                              if #rank spanVd >= dimRd then
                                                degLoop (d + 1, secRev, irredRev)
                                              else
                                                let
                                                  (* 1. Try reducible products of already-found irreducible secondaries *)
                                                  val redCands =
                                                    case powerProductsOfDegree (rCtx, sp, List.rev irredRev, d, 2, cap) of
                                                      SOME ps => ps
                                                    | NONE => []
                                                  fun tryRed ([], st, sAcc) = (st, sAcc)
                                                    | tryRed (q :: qs, st, sAcc) =
                                                        if #rank st >= dimRd then (st, sAcc)
                                                        else
                                                          let
                                                            val qNorm = polyMonic fctx q
                                                            val (indep, st') = spanInsertPoly fctx (st, qNorm)
                                                          in
                                                            if indep then tryRed (qs, st', (qNorm, d) :: sAcc)
                                                            else tryRed (qs, st, sAcc)
                                                          end
                                                  val (st1, secRev1) = tryRed (redCands, spanVd, secRev)
                                                  (* 2. Add irreducible secondaries from K[x]^G_d *)
                                                  fun tryIrred ([], st, sAcc, iAcc) = (st, sAcc, iAcc)
                                                    | tryIrred (b :: bs, st, sAcc, iAcc) =
                                                        if #rank st >= dimRd then (st, sAcc, iAcc)
                                                        else
                                                          let
                                                            val bNorm = polyMonic fctx b
                                                            val (indep, st') = spanInsertPoly fctx (st, bNorm)
                                                          in
                                                            if indep then
                                                              tryIrred (bs, st', (bNorm, d) :: sAcc, (bNorm, d) :: iAcc)
                                                            else
                                                              tryIrred (bs, st, sAcc, iAcc)
                                                          end
                                                  val (_, secRev2, irredRev2) =
                                                    tryIrred (basisD, st1, secRev1, irredRev)
                                                in
                                                  degLoop (d + 1, secRev2, irredRev2)
                                                end
                                            end
                                  in
                                    degLoop (1, [(oneP, 0)], [])
                                  end
                            end
                      end
                end
          end
    end

  and fundamentalInvariants (bdg : budget) (ir as IR {fctx, spec = sp, action, ...})
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val () = validateBudget ("InvarRing.fundamentalInvariants", bdg)
    in
      case action of
        TorusAction _ => reductiveInvariants bdg ir
      | SLAction _ => reductiveInvariants bdg ir
      | _ =>
          (case primaryInvariants bdg ir of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided prims =>
               (case secondaryInvariants bdg (ir, prims) of
                  MathError.Undetermined {reason, partial} =>
                    MathError.Undetermined {reason = reason, partial = prims @ partial}
                | MathError.Decided {irreducibleSecondary, ...} =>
                    MathError.Decided
                      (minimizeHomogGenerators (bdg, fctx, sp, prims @ irreducibleSecondary))))
    end
end
