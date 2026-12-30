(* Chevalley and twisted Steinberg, Suzuki, and Ree groups of Lie type `G(K)`
   (`H113`) over arbitrary exact fields `'k RingCtx.field_ctx`.

   Implements canonical Bruhat normal form `u1 * h * n_w * u2`, exact Chevalley
   commutator formulas directly from `RootSys.lieConstantN`, Cohen-Murray-Taylor
   collection multiplication and inversion, twisted Steinberg (`2A_n`, `2D_n`,
   `3D_4`, `2E_6`) and Suzuki/Ree (`2B_2`, `2G_2`, `2F_4`) fixed-point
   subgroups, exact Steinberg finite-field orders and prime factorizations,
   Kostant Z-admissible lattice standard, adjoint, and highest-weight matrix
   representations (`GrpRep.t`), and algebraic, Frobenius, and diagram
   automorphisms (`MathMap.hom`).

   Pure SML '97 with zero primitives, zero FFI, zero top-level open, and zero
   module-level mutable state.

   Implements: GROUP_OF_LIE_TYPE where type root_datum = RootDatum.t and type coxeter_grp = CoxeterGroup.t and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t *)
structure GroupOfLieType :>
  GROUP_OF_LIE_TYPE
    where type root_datum = RootDatum.t
    and type coxeter_grp = CoxeterGroup.t
    and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t =
struct
  structure E = MathError
  structure Q = Rational
  structure MM = MathMap
  structure RC = RingCtx
  structure AG = AbelianGroup

  (* ---- Public types ---- *)

  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  type root_datum = RootDatum.t
  type coxeter_grp = CoxeterGroup.t
  type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t

  type 'k root_factor = {
    rootIdx : int,
    param : 'k
  }

  type 'k torus_factor = 'k vector

  type 'k bruhat_form = {
    u1 : 'k root_factor list,
    h : 'k torus_factor,
    w : int vector,
    u2 : 'k root_factor list
  }

  type 'k elt = 'k bruhat_form

  (* ---- Internal constants and AVL map (zero mutable refs) ---- *)

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3
  val zm1 : IntInf.int = IntInf.fromInt ~1
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlH Leaf = 0
    | avlH (Node (h, _, _, _, _)) = h

  fun avlMk (k, v, l, r) =
    let val hl = avlH l val hr = avlH r in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun avlRotL (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        avlMk (rk, rv, avlMk (k, v, l, rl), rr)
    | avlRotL t = t

  fun avlRotR (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        avlMk (lk, lv, ll, avlMk (k, v, lr, r))
    | avlRotR t = t

  fun avlBal (k, v, l, r) =
    let val d = avlH l - avlH r in
      if d > 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if avlH ll >= avlH lr then avlRotR (avlMk (k, v, l, r))
            else avlRotR (avlMk (k, v, avlRotL l, r))
        | Leaf => avlMk (k, v, l, r)
      else if d < ~1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if avlH rr >= avlH rl then avlRotL (avlMk (k, v, l, r))
            else avlRotL (avlMk (k, v, l, avlRotR r))
        | Leaf => avlMk (k, v, l, r)
      else avlMk (k, v, l, r)
    end

  fun avlFind _ (Leaf, _) = NONE
    | avlFind cmp (Node (_, k, v, l, r), key) =
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsert _ (Leaf, key, value) = Node (1, key, value, Leaf, Leaf)
    | avlInsert cmp (Node (_, k, v, l, r), key, value) =
        case cmp (key, k) of
          EQUAL => avlMk (key, value, l, r)
        | LESS => avlBal (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => avlBal (k, v, l, avlInsert cmp (r, key, value))

  fun cmpIntInfVec (a : IntInf.int vector, b : IntInf.int vector) : order =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      case Int.compare (la, lb) of
        EQUAL =>
          let
            fun lp i =
              if i >= la then EQUAL
              else
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cmpIntVec (a : int vector, b : int vector) : order =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      case Int.compare (la, lb) of
        EQUAL =>
          let
            fun lp i =
              if i >= la then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  (* ---- Internal group descriptor ---- *)

  type 'k twist_data = {
    isVeryTwisted : bool,
    twistOrder : int,
    charPrime : int,               (* 2 for 2B2/2F4, 3 for 2G2, 0 for ordinary twists *)
    simplePerm : Perm.t,           (* 1-based twist permutation on 1..rank *)
    rootPerm : int vector,         (* 0-based length 2*N: alpha -> rho(alpha) *)
    rootSigns : int vector,        (* length 2*N: gamma_alpha in {~1, 1} *)
    torusMat : IntMat.t,           (* d x d matrix acting on torus coords *)
    orbits : int list list,        (* 1-based simple root orbits *)
    orbitWeylWords : int vector list, (* longest element w_O for each simple orbit *)
    fieldAuto : 'k -> 'k,
    traceOneOpt : 'k option
  }

  (* Precomputed Chevalley commutator term: (targetRootIdx, expI, expJ, C_{expI, expJ, i, j}). *)
  type comm_term = int * int * int * IntInf.int

  type 'k t = {
    rd : RootDatum.t,
    rs : RootSys.t,
    field : 'k RC.field_ctx,
    ffOpt : 'k RC.finite_field_ctx option,
    weyl : CoxeterGroup.t,
    rank : int,
    dim : int,
    numPos : int,
    roots : IntInf.int vector vector,
    coroots : IntInf.int vector vector,
    simpleReflRoots : int vector vector,
    etaSigns : int vector vector,
    posCommOpt : comm_term list vector vector option,
    negRootConj : (int vector * int * int) vector,
    twistOpt : 'k twist_data option
  }

  (* ---- Field and integer arithmetic helpers ---- *)

  fun intPowField (fCtx : 'k RC.field_ctx) (x : 'k, e : IntInf.int) : 'k =
    let
      val r = #ring fCtx
      val o1 = #one r
      val mulK = #mul r
      fun posPow (base, k, acc) =
        if k = z0 then acc
        else
          let
            val acc' = if IntInf.rem (k, z2) = z1 then mulK (acc, base) else acc
            val k' = IntInf.quot (k, z2)
          in
            if k' = z0 then acc'
            else posPow (mulK (base, base), k', acc')
          end
    in
      if e = z0 then o1
      else if IntInf.> (e, z0) then posPow (x, e, o1)
      else posPow (#inv fCtx x, IntInf.~ e, o1)
    end

  fun smallPowField (fCtx : 'k RC.field_ctx) (x : 'k, k : int) : 'k =
    let val r = #ring fCtx in
      if k = 0 then #one r
      else if k = 1 then x
      else if k = 2 then #mul r (x, x)
      else if k = 3 then #mul r (#mul r (x, x), x)
      else intPowField fCtx (x, zi k)
    end

  fun intPowInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z1
    else
      let
        fun lp (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc' else lp (IntInf.* (base, base), k', acc')
          end
      in
        lp (b, e, z1)
      end

  fun modSign3 (x : IntInf.int) : int =
    let val m = IntInf.toInt (IntInf.mod (x, z3)) in
      if m = 1 then 1 else if m = 2 then ~1 else 0
    end

  fun ratVecToIntOpt (v : Q.t vector) : IntInf.int vector option =
    let
      val n = Vector.length v
      fun lp i acc =
        if i >= n then SOME (Vector.fromList (List.rev acc))
        else
          let val q = Vector.sub (v, i) in
            if Q.isInt q then lp (i + 1) (Q.num q :: acc) else NONE
          end
    in
      lp 0 []
    end

  fun ratMatToIntOpt (m : RatMat.t) : IntMat.t option =
    let
      val rows = RatMat.toRows m
      val r = Vector.length rows
      fun lp i acc =
        if i >= r then SOME (IntMat.fromRows (Vector.fromList (List.rev acc)))
        else
          case ratVecToIntOpt (Vector.sub (rows, i)) of
            NONE => NONE
          | SOME iv => lp (i + 1) (iv :: acc)
    in
      lp 0 []
    end

  fun permMatrix (p : Perm.t) : IntMat.t =
    let val n = Perm.degree p in
      IntMat.tabulate (n, n, fn (i, j) =>
        if Perm.apply (p, i + 1) = j + 1 then z1 else z0)
    end

  (* ---- Exact Chevalley commutator constants C_{i,j,alpha,beta} from RootSys.lieConstantN ---- *)

  (* Computes M_{alpha, beta, k} = (1/k!) * N_{a,b} * N_{a,a+b} * ... * N_{a,(k-1)a+b}. *)
  fun computeM (rs : RootSys.t, a : int, b : int, k : int) : IntInf.int =
    let
      fun lp (step, cur, prod, fact) =
        if step > k then IntInf.quot (prod, fact)
        else
          case RootSys.sumRootIndex (rs, a, cur) of
            NONE => z0
          | SOME nxt =>
              let val nVal = RootSys.lieConstantN (rs, a, cur) in
                lp (step + 1, nxt, IntInf.* (prod, nVal), IntInf.* (fact, zi step))
              end
    in
      lp (1, b, z1, z1)
    end

  (* Exact expansion of [x_a(t), x_b(u)] = x_a(-t) * x_b(-u) * x_a(t) * x_b(u)
     for any non-opposite reduced roots a, b in 0..2*N-1.
     Returns terms (targetIdx, expI, expJ, C_{expI,expJ,a,b}) in increasing (expI + expJ, expI) order. *)
  fun computeCommTerms (rs : RootSys.t, a : int, b : int) : comm_term list =
    if a = b then []
    else
      case RootSys.sumRootIndex (rs, a, b) of
        NONE => []
      | SOME r11 =>
          let
            val m1 = computeM (rs, a, b, 1)
            val r21Opt = RootSys.sumRootIndex (rs, a, r11)
            val r12Opt = RootSys.sumRootIndex (rs, r11, b)
          in
            case (r21Opt, r12Opt) of
              (NONE, NONE) =>
                (* Shape 1 (A2): only a+b *)
                [(r11, 1, 1, m1)]
            | (SOME r21, NONE) =>
                let
                  val m2 = computeM (rs, a, b, 2)
                  val r31Opt = RootSys.sumRootIndex (rs, a, r21)
                in
                  case r31Opt of
                    NONE =>
                      (* Shape 2 (B2 short, long): a+b, 2a+b *)
                      [(r11, 1, 1, m1),
                       (r21, 2, 1, IntInf.~ m2)]
                  | SOME r31 =>
                      (* Shape 5a (G2 short, long): a+b, 2a+b, 3a+b, 3a+2b *)
                      let
                        val m3 = computeM (rs, a, b, 3)
                        val r32 = valOf (RootSys.sumRootIndex (rs, r31, b))
                        val nB31 = RootSys.lieConstantN (rs, b, r31)
                        val c32 = IntInf.* (zi ~2, IntInf.* (m3, nB31))
                      in
                        [(r11, 1, 1, m1),
                         (r21, 2, 1, IntInf.~ m2),
                         (r31, 3, 1, m3),
                         (r32, 3, 2, c32)]
                      end
                end
            | (NONE, SOME r12) =>
                let
                  val mba2 = computeM (rs, b, a, 2)
                  val r13Opt = RootSys.sumRootIndex (rs, r12, b)
                in
                  case r13Opt of
                    NONE =>
                      (* Shape 3 (B2 long, short): a+b, a+2b *)
                      [(r11, 1, 1, m1),
                       (r12, 1, 2, mba2)]
                  | SOME r13 =>
                      (* Shape 5b (G2 long, short): a+b, a+2b, a+3b, 2a+3b *)
                      let
                        val mba3 = computeM (rs, b, a, 3)
                        val r23 = valOf (RootSys.sumRootIndex (rs, a, r13))
                        val nA13 = RootSys.lieConstantN (rs, a, r13)
                        val c23 = IntInf.~ (IntInf.* (mba3, nA13))
                      in
                        [(r11, 1, 1, m1),
                         (r12, 1, 2, mba2),
                         (r13, 1, 3, IntInf.~ mba3),
                         (r23, 2, 3, c23)]
                      end
                end
            | (SOME r21, SOME r12) =>
                (* Shape 4 (G2 short, short at 120 deg): a+b, 2a+b, a+2b *)
                let
                  val m2 = computeM (rs, a, b, 2)
                  val mba2 = computeM (rs, b, a, 2)
                in
                  [(r11, 1, 1, m1),
                   (r21, 2, 1, IntInf.~ m2),
                   (r12, 1, 2, mba2)]
                end
          end

  (* ---- Exact Weyl conjugation signs eta_{r, beta}: n_r * x_beta(t) * n_r^-1 = x_{s_r(beta)}(eta_{r,beta} * t) ---- *)

  fun computeEtaSigns (rs : RootSys.t, simpleReflRoots : int vector vector) : int vector vector =
    let
      val rk = RootSys.rank rs
      val nTot = RootSys.numRoots rs
      fun expNilpotent (m : RatMat.t) : RatMat.t =
        let
          val sz = RatMat.rows m
          val idM = RatMat.identity sz
          fun lp (k, powM, fact, acc) =
            if k > sz then acc
            else
              let
                val nextPow = RatMat.mul (powM, m)
                val nextFact = IntInf.* (fact, zi k)
                val term = RatMat.scale (Q.make (z1, nextFact), nextPow)
              in
                lp (k + 1, nextPow, nextFact, RatMat.add (acc, term))
              end
        in
          lp (1, idM, z1, idM)
        end

      fun etaForPair (r : int, beta : int) : int =
        let
          val negR = RootSys.negateRootIndex (rs, r)
        in
          if beta = r orelse beta = negR then ~1
          else
            let
              val {p, q, indices} = RootSys.rootString (rs, r, beta)
              val len = p + q + 1
            in
              if len = 1 then 1
              else
                let
                  val idxVec = Vector.fromList indices
                  (* Basis of string: v_0 = e_{beta - p*a_r}, ..., v_p = e_beta, ..., v_{p+q} = e_{beta + q*a_r}.
                     Column-action matrices for ad(e_r) and ad(e_{-r}):
                     ad(e_r)(v_j) = N_{r, idx[j]} * v_{j+1}, so E_r[j+1, j] = N_{r, idx[j]}.
                     ad(e_{-r})(v_j) = N_{-r, idx[j]} * v_{j-1}, so E_{-r}[j-1, j] = N_{-r, idx[j]}. *)
                  val matE =
                    RatMat.fromRows (Vector.tabulate (len, fn row =>
                      Vector.tabulate (len, fn col =>
                        if row = col + 1 then
                          Q.fromIntInf (RootSys.lieConstantN (rs, r, Vector.sub (idxVec, col)))
                        else Q.zero)))
                  val matNegF =
                    RatMat.fromRows (Vector.tabulate (len, fn row =>
                      Vector.tabulate (len, fn col =>
                        if row + 1 = col then
                          Q.fromIntInf (IntInf.~ (RootSys.lieConstantN (rs, negR, Vector.sub (idxVec, col))))
                        else Q.zero)))
                  val expE = expNilpotent matE
                  val expNegF = expNilpotent matNegF
                  val adNr = RatMat.mul (RatMat.mul (expE, expNegF), expE)
                  (* beta is at column p; s_r(beta) is at row q (since s_r reverses the string!). *)
                  val entry = RatMat.sub (adNr, q, p)
                  val expectedRoot = Vector.sub (Vector.sub (simpleReflRoots, r), beta)
                  val actualRoot = Vector.sub (idxVec, q)
                  val () =
                    if expectedRoot <> actualRoot then
                      E.raiseError (E.Domain, "GroupOfLieType", "internal root-string reflection mismatch")
                    else ()
                in
                  if entry = Q.one then 1
                  else if entry = Q.fromInt ~1 then ~1
                  else E.raiseError (E.Domain, "GroupOfLieType", "non-unit Weyl conjugation sign")
                end
            end
        end
    in
      Vector.tabulate (rk, fn r =>
        Vector.tabulate (nTot, fn beta => etaForPair (r, beta)))
    end

  (* Precompute for each positive root k in 0..N-1 a tuple (w, simpleIdx, sign) such that
     n_w * x_{-simpleIdx}(sign * t) * n_w^-1 = x_{-k}(t). *)
  fun computeNegRootConj
        (rs : RootSys.t,
         simpleReflRoots : int vector vector,
         etaSigns : int vector vector) : (int vector * int * int) vector =
    let
      val rk = RootSys.rank rs
      val nPos = RootSys.numPosRoots rs
      fun findPath (curRoot : int, wordAcc : int list) : int vector * int =
        if curRoot < rk then (Vector.fromList wordAcc, curRoot)
        else
          let
            val curH = RootSys.rootHeight (rs, curRoot)
            fun tryRefl r =
              if r >= rk then
                E.raiseError (E.Domain, "GroupOfLieType", "failed to reduce positive root to simple root")
              else
                let val nxt = Vector.sub (Vector.sub (simpleReflRoots, r), curRoot) in
                  if nxt < nPos andalso IntInf.< (RootSys.rootHeight (rs, nxt), curH) then
                    findPath (nxt, (r + 1) :: wordAcc)
                  else tryRefl (r + 1)
                end
          in
            tryRefl 0
          end
      fun computeFor k =
        let
          (* wordAcc is built so w_left(simpleIdx) = k:
             If s_r(cur) = nxt and w'_left(simple) = nxt, then (s_r * w')_left(simple) = cur.
             Wait: findPath prepends r+1 as it descends, so wordAcc has deepest reflection FIRST!
             Reversing wordAcc gives w = s_{first_step} ... s_{last_step}, so applying right-to-left
             maps simpleIdx -> ... -> k! *)
          val (revWord, simpleIdx) = findPath (k, [])
          val len = Vector.length revWord
          val word = Vector.tabulate (len, fn i => Vector.sub (revWord, len - 1 - i))
          (* Track n_w * x_{-simpleIdx}(t) * n_w^-1 by applying reflections right-to-left *)
          fun trace (i, curNeg, sgn) =
            if i < 0 then (curNeg, sgn)
            else
              let
                val r = Vector.sub (word, i) - 1
                val sgn' = sgn * Vector.sub (Vector.sub (etaSigns, r), curNeg)
                val nxtNeg = Vector.sub (Vector.sub (simpleReflRoots, r), curNeg)
              in
                trace (i - 1, nxtNeg, sgn')
              end
          val (finalNeg, sgn) = trace (len - 1, RootSys.negateRootIndex (rs, simpleIdx), 1)
          val () =
            if finalNeg <> RootSys.negateRootIndex (rs, k) then
              E.raiseError (E.Domain, "GroupOfLieType", "internal negative root conjugation mismatch")
            else ()
        in
          (word, simpleIdx, sgn)
        end
    in
      Vector.tabulate (nPos, computeFor)
    end

  (* ---- Twist metadata construction (ordinary Steinberg and very twisted Suzuki/Ree) ---- *)

  fun isCartanPreserved (cmat : IntMat.t, perm : Perm.t) : bool =
    let
      val r = IntMat.rows cmat
      fun row i =
        if i >= r then true
        else
          let
            val pi = Perm.apply (perm, i + 1) - 1
            fun col j =
              if j >= r then true
              else
                let val pj = Perm.apply (perm, j + 1) - 1 in
                  IntMat.sub (cmat, pi, pj) = IntMat.sub (cmat, i, j)
                  andalso col (j + 1)
                end
          in
            col 0 andalso row (i + 1)
          end
    in
      Perm.degree perm = r andalso row 0
    end

  fun isCartanTransposed (cmat : IntMat.t, perm : Perm.t) : bool =
    let
      val r = IntMat.rows cmat
      fun row i =
        if i >= r then true
        else
          let
            val pi = Perm.apply (perm, i + 1) - 1
            fun col j =
              if j >= r then true
              else
                let val pj = Perm.apply (perm, j + 1) - 1 in
                  IntMat.sub (cmat, pi, pj) = IntMat.sub (cmat, j, i)
                  andalso col (j + 1)
                end
          in
            col 0 andalso row (i + 1)
          end
    in
      Perm.degree perm = r andalso row 0
    end

  fun veryTwistedCharPrime (rd : RootDatum.t) : int =
    let
      val cs = RootDatum.cartanName rd
      fun scan [] = 0
        | scan (cp :: rest) =
            if #twist cp = 2 then
              (case (#family cp, #rank cp) of
                 (Cartan.B, 2) => 2
               | (Cartan.F, 4) => 2
               | (Cartan.G, 2) => 3
               | _ => scan rest)
            else scan rest
    in
      scan cs
    end

  (* Compute induced root bijection rho : 0..2*N-1 -> 0..2*N-1 for both ordinary and very twisted perms. *)
  fun computeRootPerm (rs : RootSys.t, perm : Perm.t, isVeryTwisted : bool, pChar : int) : int vector =
    let
      val rk = RootSys.rank rs
      val nPos = RootSys.numPosRoots rs
      val nTot = 2 * nPos
      fun cmpRatVec (u : Q.t vector, v : Q.t vector) : order =
        let val n = Vector.length u
            fun lp i =
              if i >= n then EQUAL
              else case Q.compare (Vector.sub (u, i), Vector.sub (v, i)) of
                     EQUAL => lp (i + 1) | ord => ord
        in lp 0 end
      val simpleMap =
        let
          fun lp (i, acc) =
            if i >= nTot then acc
            else lp (i + 1, avlInsert cmpRatVec (acc, #simpleCoords (RootSys.rootInfo (rs, i)), i))
        in
          lp (0, Leaf)
        end
      val lenOfSimple =
        Vector.tabulate (rk, fn i =>
          if not isVeryTwisted then Q.one
          else if RootSys.isLongRoot (rs, i) then Q.fromInt pChar
          else Q.one)
      fun imgOf idx =
        let
          val info = RootSys.rootInfo (rs, idx)
          val sc = #simpleCoords info
          val lenAlpha =
            if not isVeryTwisted then Q.one
            else if #isLong info then Q.fromInt pChar
            else Q.one
          val arr = Array.array (rk, Q.zero)
          val () =
            Vector.appi (fn (i, ci) =>
              let
                val j = Perm.apply (perm, i + 1) - 1
                val scaled = Q.* (ci, Q./ (Vector.sub (lenOfSimple, i), lenAlpha))
              in
                Array.update (arr, j, scaled)
              end) sc
          val targetSc = Array.vector arr
        in
          case avlFind cmpRatVec (simpleMap, targetSc) of
            SOME j => j
          | NONE => E.raiseError (E.Domain, "GroupOfLieType", "twist permutation does not map root system onto itself")
        end
    in
      Vector.tabulate (nTot, imgOf)
    end

  (* Compute Chevalley diagram-automorphism signs gamma_alpha in {~1, 1} extending gamma_{simple} = +1. *)
  fun computeTwistSigns
        (rs : RootSys.t,
         rootPerm : int vector,
         isVeryTwisted : bool,
         pChar : int) : int vector =
    let
      val rk = RootSys.rank rs
      val nPos = RootSys.numPosRoots rs
      val nTot = 2 * nPos
      val signs = Array.array (nTot, 1)
    in
      if isVeryTwisted then
        if pChar = 2 then
          Array.vector signs (* char 2: -1 = +1 *)
        else
          (* 2G2 in char 3: solve exact signs from [x_0, x_1] vs [x_1, x_0] mod 3 *)
          let
            val m1 = computeM (rs, 0, 1, 1)
            val m2 = computeM (rs, 0, 1, 2)
            val m3 = computeM (rs, 0, 1, 3)
            val r11 = valOf (RootSys.sumRootIndex (rs, 0, 1))
            val r21 = valOf (RootSys.sumRootIndex (rs, 0, r11))
            val r31 = valOf (RootSys.sumRootIndex (rs, 0, r21))
            val r32 = valOf (RootSys.sumRootIndex (rs, r31, 1))
            val n14 = RootSys.lieConstantN (rs, 1, r31)
            val c11 = m1
            val c21 = IntInf.~ m2
            val c31 = m3
            val c32 = IntInf.* (m3, n14) (* -2*m3*n14 == +m3*n14 mod 3 *)
            (* gamma_2 = -c31/c11, gamma_4 = -c11/c31, gamma_3 = -c32/c21, gamma_5 = -c21/c32 mod 3 *)
            val g2 = modSign3 (IntInf.~ (IntInf.* (c31, c11))) (* since c11^2 == 1 mod 3 *)
            val g4 = g2
            val g3 = modSign3 (IntInf.~ (IntInf.* (c32, c21)))
            val g5 = g3
            val () = Array.update (signs, r11, g2)
            val () = Array.update (signs, r21, g3)
            val () = Array.update (signs, r31, g4)
            val () = Array.update (signs, r32, g5)
            val () = Array.update (signs, r11 + nPos, g2)
            val () = Array.update (signs, r21 + nPos, g3)
            val () = Array.update (signs, r31 + nPos, g4)
            val () = Array.update (signs, r32 + nPos, g5)
          in
            Array.vector signs
          end
      else
        let
          val extras = RootSys.extraspecialPairs rs
          fun fill k =
            if k >= nPos then ()
            else
              let
                val (i, j) = Vector.sub (extras, k - rk)
                val gi = Array.sub (signs, i)
                val gj = Array.sub (signs, j)
                val nIJ = RootSys.lieConstantN (rs, i, j)
                val ri = Vector.sub (rootPerm, i)
                val rj = Vector.sub (rootPerm, j)
                val nR = RootSys.lieConstantN (rs, ri, rj)
                val ratio = IntInf.toInt (IntInf.quot (nR, nIJ))
                val gk = gi * gj * ratio
              in
                Array.update (signs, k, gk);
                Array.update (signs, k + nPos, gk);
                fill (k + 1)
              end
          val () = fill rk
        in
          Array.vector signs
        end
    end

  (* Compute integer matrix M acting on torus coords (h')_j = prod_k h_k^{M_{j,k}}:
     For ordinary twist perm: M = A^-1 * P_{perm^-1} * A (with identity on toral block).
     For very twisted perm: M = A^-1 * P_{perm^-1} * D_len * A where D_len[i,i] = 1 (long) or p (short). *)
  fun computeTorusTwistMatrix
        (oper : string,
         rd : RootDatum.t,
         perm : Perm.t,
         isVeryTwisted : bool,
         pChar : int) : IntMat.t =
    let
      val r = RootDatum.rank rd
      val d = RootDatum.dimension rd
    in
      if r = 0 then IntMat.identity d
      else
        let
          val a = RootDatum.simpleRoots rd
          val b = RootDatum.simpleCoroots rd
          val pInv = permMatrix (Perm.inv perm)
          val rs = RootDatum.rootSystem rd
          val dLen =
            if not isVeryTwisted then IntMat.identity r
            else
              IntMat.tabulate (r, r, fn (i, j) =>
                if i <> j then z0
                else if RootSys.isLongRoot (rs, i) then z1
                else zi pChar)
          val lhsSemi = IntMat.mul (pInv, IntMat.mul (dLen, a))
          val mRat =
            if r = d then
              let
                val aRat = RatMat.fromIntMat a
                val aInv = valOf (RatMat.invOpt aRat)
              in
                RatMat.mul (aInv, RatMat.fromIntMat lhsSemi)
              end
            else
              let
                val kerMat = IntMat.kerInt (IntMat.transpose b)
                val fullA = IntMat.fromRows (Vector.concat [IntMat.toRows a, IntMat.toRows kerMat])
                val fullB = IntMat.fromRows (Vector.concat [IntMat.toRows lhsSemi, IntMat.toRows kerMat])
                val invA = valOf (RatMat.invOpt (RatMat.fromIntMat fullA))
              in
                RatMat.mul (invA, RatMat.fromIntMat fullB)
              end
        in
          case ratMatToIntOpt mRat of
            SOME m => m
          | NONE =>
              E.raiseError (E.Domain, oper, "diagram automorphism does not preserve the root datum character lattice")
        end
    end

  (* Longest Weyl word w_O of the parabolic subgroup generated by simple orbit O (1-based). *)
  fun computeOrbitLongestWord (wGrp : CoxeterGroup.t, orbit : int list) : int vector =
    let
      fun grow (cur : CoxeterGroup.elt) : CoxeterGroup.elt =
        let
          fun findAsc [] = NONE
            | findAsc (s :: rest) =
                if not (CoxeterGroup.isRightDescent (wGrp, cur, s)) then SOME s
                else findAsc rest
        in
          case findAsc orbit of
            NONE => cur
          | SOME s => grow (CoxeterGroup.mul (wGrp, cur, CoxeterGroup.generator (wGrp, s)))
        end
    in
      CoxeterGroup.reducedWord (wGrp, grow (CoxeterGroup.identity wGrp))
    end

  fun buildGroupCore
        (bdg : budget,
         rd : RootDatum.t,
         fCtx : 'k RC.field_ctx,
         ffOpt : 'k RC.finite_field_ctx option,
         twistArgsOpt : {fieldAuto : 'k -> 'k, autoOrder : int, traceOneOpt : 'k option} option) : 'k t =
    let
      val () =
        if not (RootDatum.isReduced rd) then
          E.raiseError (E.Domain, "GroupOfLieType", "root datum must be reduced")
        else ()
      val rs = RootDatum.rootSystem rd
      val rk = RootDatum.rank rd
      val d = RootDatum.dimension rd
      val nPos = RootDatum.numPosRoots rd
      val () = LieBudget.checkRoots (bdg, "GroupOfLieType", 2 * nPos)
      val weyl = CoxeterGroup.fromRootDatum bdg (rd, CoxeterGroup.PermCoxeter)
      val roots = RootDatum.roots rd
      val coroots = RootDatum.coroots rd
      val sPerms = RootSys.simpleReflectionPerms rs
      val nTot = 2 * nPos
      val simpleReflRoots =
        Vector.tabulate (rk, fn r =>
          let val p = Vector.sub (sPerms, r) in
            Vector.tabulate (nTot, fn beta => Perm.apply (p, beta + 1) - 1)
          end)
      val etaSigns = computeEtaSigns (rs, simpleReflRoots)
      val posCommOpt =
        if nPos <= 128 then
          SOME (Vector.tabulate (nPos, fn i =>
            Vector.tabulate (nPos, fn j => computeCommTerms (rs, i, j))))
        else NONE
      val negRootConj = computeNegRootConj (rs, simpleReflRoots, etaSigns)

      val twistOpt =
        case (RootDatum.twistSpec rd, twistArgsOpt) of
          (RootDatum.Split, NONE) => NONE
        | (RootDatum.Split, SOME _) =>
            E.raiseError (E.Domain, "GroupOfLieType.twisted", "root datum is split; expected a twisted root datum")
        | (RootDatum.Twisted _, NONE) =>
            E.raiseError (E.Domain, "GroupOfLieType.make", "root datum is twisted; use twisted or overFiniteField")
        | (RootDatum.Twisted {order, perm}, SOME {fieldAuto, autoOrder, traceOneOpt}) =>
            let
              val () =
                if autoOrder <> order then
                  E.raiseError (E.Domain, "GroupOfLieType.twisted",
                    "autoOrder " ^ Int.toString autoOrder ^ " does not match datum twist order " ^ Int.toString order)
                else ()
              val cmat = RootDatum.cartanMatrix rd
              val isOrd = isCartanPreserved (cmat, perm)
              val isVery = (not isOrd) andalso isCartanTransposed (cmat, perm)
              val pChar = if isVery then veryTwistedCharPrime rd else 0
              val fieldChar = #characteristic (#ring fCtx)
              val () =
                if isVery andalso fieldChar <> zi pChar then
                  E.raiseError (E.Domain, "GroupOfLieType.twisted",
                    "Suzuki/Ree group requires field of characteristic " ^ Int.toString pChar)
                else ()
              val rootPerm = computeRootPerm (rs, perm, isVery, pChar)
              val rootSigns = computeTwistSigns (rs, rootPerm, isVery, pChar)
              val torusMat = computeTorusTwistMatrix ("GroupOfLieType.twisted", rd, perm, isVery, pChar)
              val orbits = RootDatum.twistedOrbits rd
              val orbitWeylWords = List.map (fn orb => computeOrbitLongestWord (weyl, orb)) orbits
            in
              SOME {
                isVeryTwisted = isVery,
                twistOrder = order,
                charPrime = pChar,
                simplePerm = perm,
                rootPerm = rootPerm,
                rootSigns = rootSigns,
                torusMat = torusMat,
                orbits = orbits,
                orbitWeylWords = orbitWeylWords,
                fieldAuto = fieldAuto,
                traceOneOpt = traceOneOpt
              }
            end
    in
      {
        rd = rd,
        rs = rs,
        field = fCtx,
        ffOpt = ffOpt,
        weyl = weyl,
        rank = rk,
        dim = d,
        numPos = nPos,
        roots = roots,
        coroots = coroots,
        simpleReflRoots = simpleReflRoots,
        etaSigns = etaSigns,
        posCommOpt = posCommOpt,
        negRootConj = negRootConj,
        twistOpt = twistOpt
      }
    end

  (* ---- Public constructors and inspection ---- *)

  fun make (bdg : budget) (rd : root_datum, ctx : 'k RC.field_ctx) : 'k t =
    buildGroupCore (bdg, rd, ctx, NONE, NONE)

  fun fromName (bdg : budget) (name : string, ctx : 'k RC.field_ctx) : 'k t =
    let val rd = RootDatum.fromName bdg (name, RootDatum.Adjoint) in
      make bdg (rd, ctx)
    end

  fun twisted (bdg : budget)
        ({datum, field, fieldAuto, autoOrder} : {
          datum : root_datum,
          field : 'k RC.field_ctx,
          fieldAuto : 'k -> 'k,
          autoOrder : int
        }) : 'k t =
    buildGroupCore (bdg, datum, field, NONE,
      SOME {fieldAuto = fieldAuto, autoOrder = autoOrder, traceOneOpt = NONE})

  fun overFiniteField (bdg : budget) (rd : root_datum, ffCtx : 'k RC.finite_field_ctx) : 'k t =
    let
      val fCtx = #field ffCtx
    in
      case RootDatum.twistSpec rd of
        RootDatum.Split =>
          buildGroupCore (bdg, rd, fCtx, SOME ffCtx, NONE)
      | RootDatum.Twisted {order, perm} =>
          let
            val cmat = RootDatum.cartanMatrix rd
            val isOrd = isCartanPreserved (cmat, perm)
            val isVery = (not isOrd) andalso isCartanTransposed (cmat, perm)
            val deg = #degree ffCtx
            val prime = #prime ffCtx
            val frob = #frobenius ffCtx
            val r = #ring fCtx
          in
            if isVery then
              let
                val pNeed = veryTwistedCharPrime rd
                val () =
                  if prime <> zi pNeed then
                    E.raiseError (E.Domain, "GroupOfLieType.overFiniteField",
                      "Suzuki/Ree group requires finite field of characteristic " ^ Int.toString pNeed)
                  else if deg mod 2 <> 1 then
                    E.raiseError (E.Domain, "GroupOfLieType.overFiniteField",
                      "Suzuki/Ree group requires odd finite field extension degree 2m+1")
                  else ()
                val m = (deg - 1) div 2
                (* Tits endomorphism tau(x) = x^{p^{m+1}} satisfying tau(tau(x)) = x^p *)
                fun tauFn x = frob (x, m + 1)
              in
                buildGroupCore (bdg, rd, fCtx, SOME ffCtx,
                  SOME {fieldAuto = tauFn, autoOrder = order, traceOneOpt = NONE})
              end
            else
              let
                val () =
                  if deg mod order <> 0 then
                    E.raiseError (E.Domain, "GroupOfLieType.overFiniteField",
                      "finite field degree " ^ Int.toString deg ^ " is not divisible by twist order " ^ Int.toString order)
                  else ()
                val step = deg div order
                fun thetaFn x = frob (x, step)
                val traceOneOpt =
                  if prime = z2 andalso order = 2 then
                    let
                      val z = #primRoot ffCtx
                      fun findTraceOne cur tries =
                        if tries <= 0 then NONE
                        else
                          let val s = #add r (cur, thetaFn cur) in
                            if not (#isZero r s) then SOME (#divF fCtx (cur, s))
                            else findTraceOne (#mul r (cur, z)) (tries - 1)
                          end
                    in
                      findTraceOne z 64
                    end
                  else NONE
              in
                buildGroupCore (bdg, rd, fCtx, SOME ffCtx,
                  SOME {fieldAuto = thetaFn, autoOrder = order, traceOneOpt = traceOneOpt})
              end
          end
    end

  fun rootDatum (g : 'k t) : root_datum = #rd g
  fun field (g : 'k t) : 'k RC.field_ctx = #field g
  fun weylGroup (g : 'k t) : coxeter_grp = #weyl g
  fun rank (g : 'k t) : int = #rank g
  fun isTwisted (g : 'k t) : bool = Option.isSome (#twistOpt g)

  (* ---- Low-level torus, root, and Weyl helpers ---- *)

  fun torusOne (g : 'k t) : 'k torus_factor =
    let val o1 = #one (#ring (#field g)) in
      Vector.tabulate (#dim g, fn _ => o1)
    end

  fun torusIsOne (g : 'k t, h : 'k torus_factor) : bool =
    let
      val r = #ring (#field g)
      val o1 = #one r
    in
      Vector.all (fn x => #equal r (x, o1)) h
    end

  fun torusMul (g : 'k t, h1 : 'k torus_factor, h2 : 'k torus_factor) : 'k torus_factor =
    let val mulK = #mul (#ring (#field g)) in
      Vector.tabulate (#dim g, fn i => mulK (Vector.sub (h1, i), Vector.sub (h2, i)))
    end

  fun torusInv (g : 'k t, h : 'k torus_factor) : 'k torus_factor =
    Vector.map (#inv (#field g)) h

  (* Evaluate character/root mu in X = Z^d at torus element h in (K^x)^d. *)
  fun evalCharAtTorus (g : 'k t, mu : IntInf.int vector, h : 'k torus_factor) : 'k =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val mulK = #mul r
      val d = #dim g
      fun lp i acc =
        if i >= d then acc
        else
          let val e = Vector.sub (mu, i) in
            if e = z0 then lp (i + 1) acc
            else lp (i + 1) (mulK (acc, intPowField fCtx (Vector.sub (h, i), e)))
          end
    in
      lp 0 (#one r)
    end

  fun evalRootAtTorus (g : 'k t, rootIdx : int, h : 'k torus_factor) : 'k =
    evalCharAtTorus (g, Vector.sub (#roots g, rootIdx), h)

  (* Coroot torus element h_alpha(u) = (u^{alpha^v_0}, ..., u^{alpha^v_{d-1}}). *)
  fun corootTorus (g : 'k t, rootIdx : int, u : 'k) : 'k torus_factor =
    let
      val fCtx = #field g
      val cr = Vector.sub (#coroots g, rootIdx)
    in
      Vector.map (fn e => intPowField fCtx (u, e)) cr
    end

  (* Simple reflection action on torus: s_r(h) = n_r * h * n_r^-1 = h * h_{alpha_r}(alpha_r(h)^-1). *)
  fun reflectTorusSimple (g : 'k t, r0 : int, h : 'k torus_factor) : 'k torus_factor =
    let
      val fCtx = #field g
      val aVal = evalRootAtTorus (g, r0, h)
      val invA = #inv fCtx aVal
    in
      torusMul (g, h, corootTorus (g, r0, invA))
    end

  (* Left action of w = s_{i_1} ... s_{i_k} on torus (apply s_{i_k}, ..., s_{i_1}). *)
  fun weylLeftActTorus (g : 'k t, w : int vector, h : 'k torus_factor) : 'k torus_factor =
    let
      fun lp (i, cur) =
        if i < 0 then cur
        else lp (i - 1, reflectTorusSimple (g, Vector.sub (w, i) - 1, cur))
    in
      lp (Vector.length w - 1, h)
    end

  (* Left action of w = s_{i_1} ... s_{i_k} on root beta (returns (w_left(beta), eta_{w, beta})). *)
  fun weylLeftActRoot (g : 'k t, w : int vector, beta : int) : int * int =
    let
      val refls = #simpleReflRoots g
      val etas = #etaSigns g
      fun lp (i, cur, sgn) =
        if i < 0 then (cur, sgn)
        else
          let
            val r0 = Vector.sub (w, i) - 1
            val sgn' = sgn * Vector.sub (Vector.sub (etas, r0), cur)
            val nxt = Vector.sub (Vector.sub (refls, r0), cur)
          in
            lp (i - 1, nxt, sgn')
          end
    in
      lp (Vector.length w - 1, beta, 1)
    end

  fun scaleBySign (g : 'k t, sgn : int, x : 'k) : 'k =
    if sgn >= 0 then x else #neg (#ring (#field g)) x

  (* ---- Unipotent collection and Bruhat splitting (100% exact height-ordered pushLeft) ---- *)

  fun getPosComm (g : 'k t, i : int, j : int) : comm_term list =
    case #posCommOpt g of
      SOME tbl => Vector.sub (Vector.sub (tbl, i), j)
    | NONE => computeCommTerms (#rs g, i, j)

  fun evalCommTerms (g : 'k t, terms : comm_term list, t : 'k, u : 'k) : 'k root_factor list =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val isZ = #isZero r
      val mulK = #mul r
      val fromInt = #fromInt r
      fun go ([], acc) = List.rev acc
        | go ((idx, ei, ej, c) :: rest, acc) =
            let
              val cK = fromInt c
            in
              if isZ cK then go (rest, acc)
              else
                let
                  val p = mulK (cK, mulK (smallPowField fCtx (t, ei), smallPowField fCtx (u, ej)))
                in
                  if isZ p then go (rest, acc)
                  else go (rest, {rootIdx = idx, param = p} :: acc)
                end
            end
    in
      go (terms, [])
    end

  (* Push x_rootIdx(param) into a[startIdx .. N-1] from the LEFT:
     transforms x_rootIdx(param) * (x_{startIdx}(a[startIdx]) ... x_{N-1}(a[N-1]))
     into canonical array a[startIdx .. N-1], requiring startIdx <= rootIdx < N. *)
  fun pushLeft (g : 'k t, a : 'k Array.array, startIdx : int, rootIdx : int, param : 'k) : unit =
    let
      val r = #ring (#field g)
      val isZ = #isZero r
      val addK = #add r
      fun go (j : int) : unit =
        if j = rootIdx then
          Array.update (a, rootIdx, addK (Array.sub (a, rootIdx), param))
        else
          let val aj = Array.sub (a, j) in
            if isZ aj then go (j + 1)
            else
              let
                (* x_rootIdx(param) * x_j(aj) = x_j(aj) * x_rootIdx(param) * [x_rootIdx(param), x_j(aj)] *)
                val comm = evalCommTerms (g, getPosComm (g, rootIdx, j), param, aj)
                val () =
                  List.foldr
                    (fn ({rootIdx = m, param = v}, ()) => pushLeft (g, a, j + 1, m, v))
                    () comm
              in
                go (j + 1)
              end
          end
    in
      if isZ param then () else go startIdx
    end

  fun arrayToUnipList (g : 'k t, a : 'k Array.array) : 'k root_factor list =
    let
      val isZ = #isZero (#ring (#field g))
      val nPos = #numPos g
      fun lp (i, acc) =
        if i < 0 then acc
        else
          let val v = Array.sub (a, i) in
            if isZ v then lp (i - 1, acc)
            else lp (i - 1, {rootIdx = i, param = v} :: acc)
          end
    in
      lp (nPos - 1, [])
    end

  (* Collect any list of positive root factors into canonical strictly-increasing order. *)
  fun collectUnip (g : 'k t, factors : 'k root_factor list) : 'k root_factor list =
    if List.null factors then []
    else
      let
        val a = Array.array (#numPos g, #zero (#ring (#field g)))
        val () =
          List.foldr
            (fn ({rootIdx, param}, ()) => pushLeft (g, a, 0, rootIdx, param))
            () factors
      in
        arrayToUnipList (g, a)
      end

  (* Multiply canonical unipotent u1 by canonical unipotent u2 inside U. *)
  fun mulUnip (g : 'k t, u1 : 'k root_factor list, u2 : 'k root_factor list) : 'k root_factor list =
    if List.null u1 then u2
    else if List.null u2 then u1
    else
      let
        val a = Array.array (#numPos g, #zero (#ring (#field g)))
        val () = List.app (fn {rootIdx, param} => Array.update (a, rootIdx, param)) u2
        val () =
          List.foldr
            (fn ({rootIdx, param}, ()) => pushLeft (g, a, 0, rootIdx, param))
            () u1
      in
        arrayToUnipList (g, a)
      end

  (* Inverse of canonical unipotent u in U. *)
  fun invUnip (g : 'k t, u : 'k root_factor list) : 'k root_factor list =
    let
      val negK = #neg (#ring (#field g))
      val revNeg = List.rev (List.map (fn {rootIdx, param} => {rootIdx = rootIdx, param = negK param}) u)
    in
      collectUnip (g, revNeg)
    end

  (* Conjugate canonical unipotent u by torus element h: h * u * h^-1. *)
  fun conjUnipByTorus (g : 'k t, h : 'k torus_factor, u : 'k root_factor list) : 'k root_factor list =
    if List.null u orelse torusIsOne (g, h) then u
    else
      let val mulK = #mul (#ring (#field g)) in
        List.map (fn {rootIdx, param} =>
          {rootIdx = rootIdx, param = mulK (evalRootAtTorus (g, rootIdx, h), param)}) u
      end

  (* Split canonical unipotent u = uLeft * uRight where every root in uLeft satisfies isLeft
     and every root in uRight satisfies (not o isLeft), assuming both subsets are closed under root sums. *)
  fun splitUnip (g : 'k t, u : 'k root_factor list, isLeft : int -> bool)
      : 'k root_factor list * 'k root_factor list =
    if List.null u then ([], [])
    else
      let
        val r = #ring (#field g)
        val z = #zero r
        val isZ = #isZero r
        val nPos = #numPos g
        val a = Array.array (nPos, z)
        val () = List.app (fn {rootIdx, param} => Array.update (a, rootIdx, param)) u
        fun loopK (k, leftAcc) =
          if k >= nPos then (List.rev leftAcc, arrayToUnipList (g, a))
          else
            let val ak = Array.sub (a, k) in
              if isZ ak orelse not (isLeft k) then loopK (k + 1, leftAcc)
              else
                let
                  val () = Array.update (a, k, z)
                  (* Pull x_k(ak) left past x_{k-1}(a[k-1]), ..., x_0(a[0]) *)
                  fun pull j =
                    if j < 0 then ()
                    else
                      let val aj = Array.sub (a, j) in
                        if isZ aj then pull (j - 1)
                        else
                          let
                            (* x_j(aj) * x_k(ak) = x_k(ak) * x_j(aj) * [x_j(aj), x_k(ak)] *)
                            val comm = evalCommTerms (g, getPosComm (g, j, k), aj, ak)
                            val () =
                              List.foldr
                                (fn ({rootIdx = m, param = v}, ()) => pushLeft (g, a, j + 1, m, v))
                                () comm
                          in
                            pull (j - 1)
                          end
                      end
                  val () = pull (k - 1)
                in
                  loopK (k + 1, {rootIdx = k, param = ak} :: leftAcc)
                end
            end
      in
        loopK (0, [])
      end

  (* ---- Core Cohen-Murray-Taylor right-multiplication in canonical Bruhat normal form ---- *)

  fun mulRightUnip (g : 'k t, {u1, h, w, u2} : 'k elt, uAdd : 'k root_factor list) : 'k elt =
    if List.null uAdd then {u1 = u1, h = h, w = w, u2 = u2}
    else if Vector.length w = 0 then
      {u1 = mulUnip (g, u1, conjUnipByTorus (g, h, uAdd)), h = h, w = w, u2 = []}
    else
      let
        val nPos = #numPos g
        val combined = mulUnip (g, u2, uAdd)
        fun isWPos beta =
          let val (img, _) = weylLeftActRoot (g, w, beta) in img < nPos end
        val (uPos, uNeg) = splitUnip (g, combined, isWPos)
      in
        if List.null uPos then
          {u1 = u1, h = h, w = w, u2 = uNeg}
        else
          let
            (* Slide uPos left across n_w: n_w * x_beta(t) = x_{w_left(beta)}(eta * t) * n_w *)
            val acrossW =
              collectUnip (g,
                List.map (fn {rootIdx, param} =>
                  let val (img, sgn) = weylLeftActRoot (g, w, rootIdx) in
                    {rootIdx = img, param = scaleBySign (g, sgn, param)}
                  end) uPos)
            (* Slide across h: h * u = (h u h^-1) * h *)
            val acrossH = conjUnipByTorus (g, h, acrossW)
            val u1' = mulUnip (g, u1, acrossH)
          in
            {u1 = u1', h = h, w = w, u2 = uNeg}
          end
      end

  fun mulRightTorus (g : 'k t, {u1, h, w, u2} : 'k elt, hAdd : 'k torus_factor) : 'k elt =
    if torusIsOne (g, hAdd) then {u1 = u1, h = h, w = w, u2 = u2}
    else
      let
        val hAddInv = torusInv (g, hAdd)
        val u2' = conjUnipByTorus (g, hAddInv, u2)
        val hSlid = weylLeftActTorus (g, w, hAdd)
        val h' = torusMul (g, h, hSlid)
      in
        {u1 = u1, h = h', w = w, u2 = u2'}
      end

  (* Right-multiply canonical Bruhat element by simple Weyl lift n_r (1-based r in 1..rank). *)
  fun mulRightSimpleWeyl (g : 'k t, {u1, h, w, u2} : 'k elt, r1 : int) : 'k elt =
    let
      val r0 = r1 - 1
      val nPos = #numPos g
      val wGrp = #weyl g
      val wElt = CoxeterGroup.fromWord (wGrp, w)
      val sElt = CoxeterGroup.generator (wGrp, r1)
      val wsWord = CoxeterGroup.reducedWord (wGrp, CoxeterGroup.mul (wGrp, wElt, sElt))
      val reflR = Vector.sub (#simpleReflRoots g, r0)
      val etaR = Vector.sub (#etaSigns g, r0)
      val (imgAlphaR, _) = weylLeftActRoot (g, w, r0)
      val lengthIncreases = imgAlphaR < nPos
      (* Conjugate u (with no alpha_r factor) by n_r^-1 on the left: u * n_r = n_r * (n_r^-1 u n_r).
         Recall x_beta(t) * n_r = n_r * x_{s_r(beta)}(eta_{r, s_r(beta)} * t). *)
      fun conjByNrInv (u : 'k root_factor list) : 'k root_factor list =
        collectUnip (g,
          List.map (fn {rootIdx, param} =>
            let
              val img = Vector.sub (reflR, rootIdx)
              val sgn = Vector.sub (etaR, img)
            in
              {rootIdx = img, param = scaleBySign (g, sgn, param)}
            end) u)
    in
      if lengthIncreases then
        let val u2' = conjByNrInv u2 in
          {u1 = u1, h = h, w = wsWord, u2 = u2'}
        end
      else
        (* Length decreases: w = w' * s_r with l(w') = l(w) - 1, n_w = n_{w'} * n_r.
           Split u2 = x_{alpha_r}(t) * u2Bar with alpha_r not in u2Bar. *)
        let
          val (xAlphaList, u2Bar) = splitUnip (g, u2, fn idx => idx = r0)
          val u2Tilde = conjByNrInv u2Bar
          val fCtx = #field g
          val ring = #ring fCtx
          val negOne = #neg ring (#one ring)
        in
          case xAlphaList of
            [] =>
              (* t = 0: n_r * 1 * n_r = h_{alpha_r}(-1) *)
              let
                val hSign = corootTorus (g, r0, negOne)
                val h' = torusMul (g, h, weylLeftActTorus (g, wsWord, hSign))
              in
                {u1 = u1, h = h', w = wsWord, u2 = u2Tilde}
              end
          | [{param = tVal, ...}] =>
              (* t <> 0: n_r * x_r(t) * n_r = x_r(-t^-1) * h_r(-t^-1) * n_r * x_r(-t^-1) *)
              let
                val negTInv = #neg ring (#inv fCtx tVal)
                val (gamma, etaW') = weylLeftActRoot (g, wsWord, r0)
                val cAcrossW' = scaleBySign (g, etaW', negTInv)
                val cAcrossH = #mul ring (evalRootAtTorus (g, gamma, h), cAcrossW')
                val u1' = mulUnip (g, u1, [{rootIdx = gamma, param = cAcrossH}])
                val hPivot = corootTorus (g, r0, negTInv)
                val h' = torusMul (g, h, weylLeftActTorus (g, wsWord, hPivot))
                val rightTail = mulUnip (g, [{rootIdx = r0, param = negTInv}], u2Tilde)
              in
                mulRightUnip (g, {u1 = u1', h = h', w = w, u2 = []}, rightTail)
              end
          | _ => E.raiseError (E.Domain, "GroupOfLieType.mul", "internal split invariant violated")
        end
    end

  fun mulCore (g : 'k t, x : 'k elt, {u1 = v1, h = hv, w = wv, u2 = v2} : 'k elt) : 'k elt =
    let
      val s1 = mulRightUnip (g, x, v1)
      val s2 = mulRightTorus (g, s1, hv)
      val lenW = Vector.length wv
      fun stepW (i, cur) =
        if i >= lenW then cur
        else stepW (i + 1, mulRightSimpleWeyl (g, cur, Vector.sub (wv, i)))
      val s3 = stepW (0, s2)
    in
      mulRightUnip (g, s3, v2)
    end

  fun invCore (g : 'k t, {u1, h, w, u2} : 'k elt) : 'k elt =
    let
      val ring = #ring (#field g)
      val negOne = #neg ring (#one ring)
      val u2Inv = invUnip (g, u2)
      val u1Inv = invUnip (g, u1)
      val hInv = torusInv (g, h)
      val lenW = Vector.length w
      (* Compute n_w^-1 = n_{w^-1} * hSign by reversing w and sliding h_{i_j}(-1) right.
         w = s_{i_1} ... s_{i_k} => n_w^-1 = (n_{i_k} h_{i_k}(-1)) ... (n_{i_1} h_{i_1}(-1)). *)
      val wInvWord = Vector.tabulate (lenW, fn i => Vector.sub (w, lenW - 1 - i))
      val wInvCanon = CoxeterGroup.reducedWord (#weyl g, CoxeterGroup.fromWord (#weyl g, wInvWord))
      fun accumHSign (j, hAcc) =
        if j < 0 then hAcc
        else
          let
            val r0 = Vector.sub (w, j) - 1
            val hr = corootTorus (g, r0, negOne)
            (* Slide hr right across n_{i_{j-1}} ... n_{i_1}:
               Wait: h * n_s = n_s * s(h), so pushing right across s_{i_{j-1}} then ... s_{i_1}
               applies s_{i_1} o ... o s_{i_{j-1}}! *)
            fun pushRight (m, curH) =
              if m < 0 then curH
              else pushRight (m - 1, reflectTorusSimple (g, Vector.sub (w, m) - 1, curH))
          in
            accumHSign (j - 1, torusMul (g, hAcc, pushRight (j - 1, hr)))
          end
      val hSign = accumHSign (lenW - 1, torusOne g)
      val base : 'k elt = {u1 = u2Inv, h = torusOne g, w = wInvCanon, u2 = []}
      val afterH = mulRightTorus (g, base, torusMul (g, hSign, hInv))
    in
      mulRightUnip (g, afterH, u1Inv)
    end

  (* ---- Twist endomorphism action and fixed-point verification ---- *)

  fun applyTorusMatrix (g : 'k t, m : IntMat.t, h : 'k torus_factor) : 'k torus_factor =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val mulK = #mul r
      val d = #dim g
    in
      Vector.tabulate (d, fn j =>
        let
          fun lp k acc =
            if k >= d then acc
            else
              let val e = IntMat.sub (m, j, k) in
                if e = z0 then lp (k + 1) acc
                else lp (k + 1) (mulK (acc, intPowField fCtx (Vector.sub (h, k), e)))
              end
        in
          lp 0 (#one r)
        end)
    end

  fun applyFieldEndoToElt (g : 'k t, phi : 'k -> 'k, {u1, h, w, u2} : 'k elt) : 'k elt =
    let
      val isZ = #isZero (#ring (#field g))
      fun mapU xs =
        List.mapPartial (fn {rootIdx, param} =>
          let val p' = phi param in
            if isZ p' then NONE else SOME {rootIdx = rootIdx, param = p'}
          end) xs
    in
      {u1 = mapU u1, h = Vector.map phi h, w = w, u2 = mapU u2}
    end

  fun equalCore (g : 'k t, x : 'k elt, y : 'k elt) : bool =
    let
      val eqK = #equal (#ring (#field g))
      fun eqU ([], []) = true
        | eqU ({rootIdx = r1, param = p1} :: t1, {rootIdx = r2, param = p2} :: t2) =
            r1 = r2 andalso eqK (p1, p2) andalso eqU (t1, t2)
        | eqU _ = false
      fun eqH (h1, h2) =
        let
          val n = Vector.length h1
          fun lp i =
            if i >= n then true
            else eqK (Vector.sub (h1, i), Vector.sub (h2, i)) andalso lp (i + 1)
        in
          n = Vector.length h2 andalso lp 0
        end
    in
      #w x = #w y andalso eqH (#h x, #h y) andalso eqU (#u1 x, #u1 y) andalso eqU (#u2 x, #u2 y)
    end

  (* Apply sigma (ordinary) or compare psi(x) = F_tau(x) (very twisted). *)
  fun isFixedByTwist (g : 'k t, x : 'k elt) : bool =
    case #twistOpt g of
      NONE => true
    | SOME td =>
        let
          val fCtx = #field g
          val rs = #rs g
          val rootPerm = #rootPerm td
          val rootSigns = #rootSigns td
          val torusMat = #torusMat td
          val sPerm = #simplePerm td
          val wGrp = #weyl g
          val autoFn = #fieldAuto td
          fun mapWord w =
            CoxeterGroup.reducedWord (wGrp,
              CoxeterGroup.fromWord (wGrp, Vector.map (fn i => Perm.apply (sPerm, i)) w))
        in
          if #isVeryTwisted td then
            let
              val pChar = #charPrime td
              fun psiFactor {rootIdx, param} =
                let
                  val p' =
                    if RootSys.isLongRoot (rs, rootIdx) then param
                    else smallPowField fCtx (param, pChar)
                  val sgn = Vector.sub (rootSigns, rootIdx)
                in
                  {rootIdx = Vector.sub (rootPerm, rootIdx), param = scaleBySign (g, sgn, p')}
                end
              val psiX : 'k elt = {
                u1 = collectUnip (g, List.map psiFactor (#u1 x)),
                h = applyTorusMatrix (g, torusMat, #h x),
                w = mapWord (#w x),
                u2 = collectUnip (g, List.map psiFactor (#u2 x))
              }
              val fTauX = applyFieldEndoToElt (g, autoFn, x)
            in
              equalCore (g, psiX, fTauX)
            end
          else
            let
              fun sigmaFactor {rootIdx, param} =
                let val sgn = Vector.sub (rootSigns, rootIdx) in
                  {rootIdx = Vector.sub (rootPerm, rootIdx), param = scaleBySign (g, sgn, autoFn param)}
                end
              val sigmaX : 'k elt = {
                u1 = collectUnip (g, List.map sigmaFactor (#u1 x)),
                h = Vector.map autoFn (applyTorusMatrix (g, torusMat, #h x)),
                w = mapWord (#w x),
                u2 = collectUnip (g, List.map sigmaFactor (#u2 x))
              }
            in
              equalCore (g, sigmaX, x)
            end
        end

  (* ---- Split and twisted root subgroup element construction ---- *)

  fun identity (g : 'k t) : 'k elt =
    {u1 = [], h = torusOne g, w = Vector.fromList [], u2 = []}

  fun splitRootSubgroupElt (g : 'k t, rootIdx : int, tVal : 'k) : 'k elt =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val nPos = #numPos g
      val () =
        if rootIdx < 0 orelse rootIdx >= 2 * nPos then
          E.raiseError (E.Domain, "GroupOfLieType.rootSubgroupElt", "root index out of range")
        else ()
    in
      if #isZero r tVal then identity g
      else if rootIdx < nPos then
        {u1 = [{rootIdx = rootIdx, param = tVal}], h = torusOne g, w = Vector.fromList [], u2 = []}
      else
        let
          val posIdx = rootIdx - nPos
          val rk = #rank g
          fun simpleNegElt (s0 : int, c : 'k) : 'k elt =
            let
              val tInv = #inv fCtx c
              val negTInv = #neg r tInv
            in
              {
                u1 = [{rootIdx = s0, param = tInv}],
                h = corootTorus (g, s0, negTInv),
                w = Vector.fromList [s0 + 1],
                u2 = [{rootIdx = s0, param = tInv}]
              }
            end
        in
          if posIdx < rk then simpleNegElt (posIdx, tVal)
          else
            let
              val (wWord, s0, sgn) = Vector.sub (#negRootConj g, posIdx)
              val nw : 'k elt = {u1 = [], h = torusOne g, w = wWord, u2 = []}
              val xNegS = simpleNegElt (s0, scaleBySign (g, sgn, tVal))
              val nwInv = invCore (g, nw)
            in
              mulCore (g, mulCore (g, nw, xNegS), nwInv)
            end
        end
    end

  (* Build canonical twisted Steinberg/Suzuki/Ree root element in G^sigma for orbit of rootIdx. *)
  fun twistedRootSubgroupElt (g : 'k t, td : 'k twist_data, rootIdx : int, tVal : 'k) : 'k elt =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val isZ = #isZero r
      val addK = #add r
      val mulK = #mul r
      val negK = #neg r
      val rs = #rs g
      val nPos = #numPos g
      val () =
        if rootIdx < 0 orelse rootIdx >= 2 * nPos then
          E.raiseError (E.Domain, "GroupOfLieType.rootSubgroupElt", "root index out of range")
        else ()
    in
      if isZ tVal then identity g
      else
        let
          val isPos = rootIdx < nPos
          val rootPerm = #rootPerm td
          val rootSigns = #rootSigns td
          val autoFn = #fieldAuto td
          fun mulSplitFactors (factors : (int * 'k) list) : 'k elt =
            if isPos then
              {u1 = collectUnip (g, List.map (fn (i, c) => {rootIdx = i, param = c}) factors),
               h = torusOne g, w = Vector.fromList [], u2 = []}
            else
              List.foldl (fn ((i, c), acc) => mulCore (g, acc, splitRootSubgroupElt (g, i, c)))
                (identity g) factors
        in
          if not (#isVeryTwisted td) then
            let
              val r1 = Vector.sub (rootPerm, rootIdx)
            in
              if r1 = rootIdx then
                (* Type A1: fixed root; requires gamma_a * theta(t) = t *)
                let
                  val sgn = Vector.sub (rootSigns, rootIdx)
                  val img = scaleBySign (g, sgn, autoFn tVal)
                in
                  if #equal r (img, tVal) then
                    splitRootSubgroupElt (g, rootIdx, tVal)
                  else
                    E.raiseError (E.Domain, "GroupOfLieType.rootSubgroupElt",
                      "parameter is not fixed by twist on invariant root")
                end
              else
                let
                  val r2 = Vector.sub (rootPerm, r1)
                in
                  if r2 <> rootIdx then
                    (* Type A1 x A1 x A1 (3D4): 3-element orthogonal orbit *)
                    let
                      val s1 = Vector.sub (rootSigns, rootIdx)
                      val s2 = Vector.sub (rootSigns, r1)
                      val t1 = scaleBySign (g, s1, autoFn tVal)
                      val t2 = scaleBySign (g, s2, autoFn t1)
                    in
                      mulSplitFactors [(rootIdx, tVal), (r1, t1), (r2, t2)]
                    end
                  else
                    (* Order-2 orbit {a, rho(a)}: either A1 x A1 (orthogonal) or A2 (a + rho(a) in Phi) *)
                    case RootSys.sumRootIndex (rs, rootIdx, r1) of
                      NONE =>
                        let
                          val s1 = Vector.sub (rootSigns, rootIdx)
                          val t1 = scaleBySign (g, s1, autoFn tVal)
                        in
                          mulSplitFactors [(rootIdx, tVal), (r1, t1)]
                        end
                    | SOME delta =>
                        (* Type A2 (2A_{2m}): x_a(t) * x_{rho(a)}(g_a * theta(t)) * x_delta(u)
                           Fixed by sigma iff u + theta(u) = -N_{a, rho(a)} * g_a * t * theta(t) *)
                        let
                          val s1 = Vector.sub (rootSigns, rootIdx)
                          val t1 = scaleBySign (g, s1, autoFn tVal)
                          val nAR = RootSys.lieConstantN (rs, rootIdx, r1)
                          val rhs =
                            mulK (#fromInt r (IntInf.~ nAR), mulK (tVal, t1))
                          val uParam =
                            if #characteristic r <> z2 then
                              #divF fCtx (rhs, #fromInt r z2)
                            else
                              let
                                val e1 =
                                  case #traceOneOpt td of
                                    SOME v => v
                                  | NONE =>
                                      let val trT = addK (tVal, autoFn tVal) in
                                        if not (isZ trT) then #divF fCtx (tVal, trT)
                                        else E.raiseError (E.Domain, "GroupOfLieType.rootSubgroupElt",
                                          "char 2 A2-orbit requires trace-1 field element (use overFiniteField)")
                                      end
                              in
                                mulK (e1, rhs)
                              end
                        in
                          mulSplitFactors [(rootIdx, tVal), (r1, t1), (delta, uParam)]
                        end
                end
            end
          else
            (* Very twisted Suzuki 2B2, Ree 2G2, Ree 2F4 *)
            let
              val pChar = #charPrime td
              val partner = Vector.sub (rootPerm, rootIdx)
              val (shortR, longR) =
                if RootSys.isLongRoot (rs, rootIdx) then (partner, rootIdx)
                else (rootIdx, partner)
              val tauT = autoFn tVal
            in
              if pChar = 2 then
                (* 2B2 or 2F4: either orthogonal orbit {s, l} or B2 orbit with s + l in Phi *)
                (case RootSys.sumRootIndex (rs, shortR, longR) of
                   NONE =>
                     mulSplitFactors [(shortR, tVal), (longR, tauT)]
                 | SOME rSL =>
                     let
                       val r2SL = valOf (RootSys.sumRootIndex (rs, shortR, rSL))
                       val t2TauT = mulK (mulK (tVal, tVal), tauT)
                     in
                       mulSplitFactors [(longR, tauT), (shortR, tVal), (r2SL, t2TauT)]
                     end)
              else
                (* 2G2 in char 3: either simple orbit {0, 1} (or {-0, -1}) or abelian orbits {2,4}, {3,5} *)
                (case RootSys.sumRootIndex (rs, shortR, longR) of
                   NONE =>
                     let
                       val sShort = Vector.sub (rootSigns, shortR)
                     in
                       mulSplitFactors [(shortR, tVal), (longR, scaleBySign (g, sShort, tauT))]
                     end
                 | SOME r11 =>
                     let
                       val r21 = valOf (RootSys.sumRootIndex (rs, shortR, r11))
                       val r31 = valOf (RootSys.sumRootIndex (rs, shortR, r21))
                       val r32 = valOf (RootSys.sumRootIndex (rs, r31, longR))
                       (* Compute exact [x_long(T), x_short(U)] constants c'_{13} and c'_{23} *)
                       val mba3 = computeM (rs, shortR, longR, 3)
                       val nL31 = RootSys.lieConstantN (rs, longR, r31)
                       val c13' = #fromInt r (IntInf.~ mba3)
                       val c23' = #fromInt r (IntInf.~ (IntInf.* (mba3, nL31)))
                       val t3 = smallPowField fCtx (tVal, 3)
                       val a4 = mulK (c13', mulK (t3, tauT))
                       val a5 = mulK (c23', mulK (t3, mulK (tauT, tauT)))
                     in
                       mulSplitFactors [(shortR, tVal), (longR, tauT), (r31, a4), (r32, a5)]
                     end)
            end
        end
    end

  fun rootSubgroupElt (g : 'k t, rootIdx : int, tVal : 'k) : 'k elt =
    case #twistOpt g of
      NONE => splitRootSubgroupElt (g, rootIdx, tVal)
    | SOME td => twistedRootSubgroupElt (g, td, rootIdx, tVal)

  fun torusElt (g : 'k t, coords : 'k torus_factor) : 'k elt =
    let
      val r = #ring (#field g)
      val () =
        if Vector.length coords <> #dim g then
          E.raiseError (E.DimensionMismatch, "GroupOfLieType.torusElt",
            "torus coordinate length does not match root datum dimension")
        else if Vector.exists (#isZero r) coords then
          E.raiseError (E.DivByZero, "GroupOfLieType.torusElt",
            "torus coordinates must all be nonzero")
        else ()
      val res : 'k elt = {u1 = [], h = coords, w = Vector.fromList [], u2 = []}
      val () =
        if not (isFixedByTwist (g, res)) then
          E.raiseError (E.Domain, "GroupOfLieType.torusElt",
            "torus element is not fixed by twist automorphism")
        else ()
    in
      res
    end

  fun weylElt (g : 'k t, word : int vector) : 'k elt =
    let
      val wGrp = #weyl g
      val wElt = CoxeterGroup.fromWord (wGrp, word)
      val red = CoxeterGroup.reducedWord (wGrp, wElt)
      val res : 'k elt = {u1 = [], h = torusOne g, w = red, u2 = []}
      val () =
        if not (isFixedByTwist (g, res)) then
          E.raiseError (E.Domain, "GroupOfLieType.weylElt",
            "Weyl element is not fixed by twist automorphism")
        else ()
    in
      res
    end

  fun fromBruhat (g : 'k t, {u1, h, w, u2} : 'k bruhat_form) : 'k elt =
    let
      val r = #ring (#field g)
      val nPos = #numPos g
      val () =
        if Vector.length h <> #dim g then
          E.raiseError (E.DimensionMismatch, "GroupOfLieType.fromBruhat",
            "torus coordinate length does not match root datum dimension")
        else if Vector.exists (#isZero r) h then
          E.raiseError (E.DivByZero, "GroupOfLieType.fromBruhat",
            "torus coordinates must all be nonzero")
        else ()
      fun chkPos xs =
        List.app (fn {rootIdx, ...} =>
          if rootIdx < 0 orelse rootIdx >= nPos then
            E.raiseError (E.Domain, "GroupOfLieType.fromBruhat",
              "Bruhat unipotent root index must be a positive root in 0..N-1")
          else ()) xs
      val () = chkPos u1
      val () = chkPos u2
      val wRed = CoxeterGroup.reducedWord (#weyl g, CoxeterGroup.fromWord (#weyl g, w))
      val u1C = collectUnip (g, u1)
      val u2C = collectUnip (g, u2)
      val base : 'k elt = {u1 = u1C, h = h, w = wRed, u2 = []}
      val normalized = mulRightUnip (g, base, u2C)
      val () =
        if not (isFixedByTwist (g, normalized)) then
          E.raiseError (E.Domain, "GroupOfLieType.fromBruhat",
            "Bruhat element is not fixed by twist automorphism")
        else ()
    in
      normalized
    end

  fun bruhatForm (_ : 'k t, x : 'k elt) : 'k bruhat_form = x

  fun equal (g : 'k t, x : 'k elt, y : 'k elt) : bool = equalCore (g, x, y)

  fun isIdentity (g : 'k t, {u1, h, w, u2} : 'k elt) : bool =
    List.null u1 andalso List.null u2 andalso Vector.length w = 0 andalso torusIsOne (g, h)

  fun mul (_ : budget) (g : 'k t, x : 'k elt, y : 'k elt) : 'k elt = mulCore (g, x, y)

  fun inv (_ : budget) (g : 'k t, x : 'k elt) : 'k elt = invCore (g, x)

  fun pow (bdg : budget) (g : 'k t, x : 'k elt, k : IntInf.int) : 'k elt =
    let
      fun posPow (base, e, acc) =
        if e = z0 then acc
        else
          let
            val acc' = if IntInf.rem (e, z2) = z1 then mulCore (g, acc, base) else acc
            val e' = IntInf.quot (e, z2)
          in
            if e' = z0 then acc'
            else posPow (mulCore (g, base, base), e', acc')
          end
    in
      if k = z0 then identity g
      else if IntInf.> (k, z0) then posPow (x, k, identity g)
      else posPow (inv bdg (g, x), IntInf.~ k, identity g)
    end

  fun conjugate (_ : budget) (g : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    mulCore (g, mulCore (g, invCore (g, y), x), y)

  fun commutator (_ : budget) (g : 'k t, x : 'k elt, y : 'k elt) : 'k elt =
    mulCore (g, mulCore (g, mulCore (g, invCore (g, x), invCore (g, y)), x), y)

  fun chevalleyCommutator (g : 'k t, alphaIdx : int, tVal : 'k, betaIdx : int, uVal : 'k) : 'k root_factor list =
    let
      val rs = #rs g
      val nPos = #numPos g
      val nTot = 2 * nPos
      val r = #ring (#field g)
      val () =
        if alphaIdx < 0 orelse alphaIdx >= nTot orelse betaIdx < 0 orelse betaIdx >= nTot then
          E.raiseError (E.Domain, "GroupOfLieType.chevalleyCommutator", "root index out of range")
        else if betaIdx = RootSys.negateRootIndex (rs, alphaIdx) then
          E.raiseError (E.Domain, "GroupOfLieType.chevalleyCommutator", "opposite roots alpha + beta = 0")
        else ()
    in
      if #isZero r tVal orelse #isZero r uVal then []
      else
        case #twistOpt g of
          NONE =>
            if alphaIdx = betaIdx then []
            else
              let
                val terms =
                  if alphaIdx < nPos andalso betaIdx < nPos then getPosComm (g, alphaIdx, betaIdx)
                  else computeCommTerms (rs, alphaIdx, betaIdx)
              in
                evalCommTerms (g, terms, tVal, uVal)
              end
        | SOME td =>
            let
              (* Check whether betaIdx lies in the negative of the twist orbit of alphaIdx *)
              val negA = RootSys.negateRootIndex (rs, alphaIdx)
              fun inOrb (cur, steps) =
                if cur = betaIdx then true
                else if steps <= 0 then false
                else inOrb (Vector.sub (#rootPerm td, cur), steps - 1)
              val () =
                if inOrb (negA, #twistOrder td) then
                  E.raiseError (E.Domain, "GroupOfLieType.chevalleyCommutator",
                    "roots lie in opposite twist orbits")
                else ()
              val x1 = twistedRootSubgroupElt (g, td, alphaIdx, tVal)
              val x2 = twistedRootSubgroupElt (g, td, betaIdx, uVal)
              val comm = mulCore (g, mulCore (g, mulCore (g, invCore (g, x1), invCore (g, x2)), x1), x2)
            in
              if Vector.length (#w comm) = 0 andalso torusIsOne (g, #h comm) then
                #u1 comm
              else if alphaIdx >= nPos andalso betaIdx >= nPos then
                (* Both negative: conjugate by longest element w_0 to extract negative root factors *)
                let
                  val w0 = CoxeterGroup.reducedWord (#weyl g, valOf (CoxeterGroup.longestElementOpt (#weyl g)))
                  val nw0 : 'k elt = {u1 = [], h = torusOne g, w = w0, u2 = []}
                  val nw0Inv = invCore (g, nw0)
                  val conjPos = mulCore (g, mulCore (g, nw0, comm), nw0Inv)
                in
                  List.map (fn {rootIdx, param} =>
                    let
                      val (img, _) = weylLeftActRoot (g, w0, rootIdx)
                      val (_, sgnBack) = weylLeftActRoot (g, w0, img)
                    in
                      {rootIdx = img, param = scaleBySign (g, sgnBack, param)}
                    end) (#u1 conjPos)
                end
              else
                #u1 comm
            end
    end

  fun generators (g : 'k t) : 'k elt list =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val o1 = #one r
      val unitOpt : 'k option =
        case #ffOpt g of
          SOME ffCtx =>
            let val z = #primRoot ffCtx in
              if #equal r (z, o1) then NONE else SOME z
            end
        | NONE =>
            let val two = #fromInt r z2 in
              if not (#isZero r two) andalso not (#equal r (two, o1)) then SOME two
              else
                let val neg1 = #neg r o1 in
                  if not (#equal r (neg1, o1)) then SOME neg1 else NONE
                end
            end
      fun dedupNonId xs =
        let
          fun addIfNew (e, acc) =
            if isIdentity (g, e) orelse List.exists (fn y => equalCore (g, e, y)) acc then acc
            else e :: acc
        in
          List.rev (List.foldl addIfNew [] xs)
        end
    in
      case #twistOpt g of
        NONE =>
          let
            val rk = #rank g
            val d = #dim g
            val xGens = List.tabulate (rk, fn i => splitRootSubgroupElt (g, i, o1))
            val xExtra =
              case unitOpt of
                NONE => []
              | SOME z =>
                  if #equal r (z, o1) then []
                  else List.tabulate (rk, fn i => splitRootSubgroupElt (g, i, z))
            val nGens = List.tabulate (rk, fn i => {u1 = [], h = torusOne g, w = Vector.fromList [i + 1], u2 = []})
            val hGens =
              case unitOpt of
                NONE => []
              | SOME z =>
                  List.tabulate (d, fn j =>
                    {u1 = [], h = Vector.tabulate (d, fn k => if k = j then z else o1),
                     w = Vector.fromList [], u2 = []})
          in
            dedupNonId (xGens @ nGens @ hGens @ xExtra)
          end
      | SOME td =>
          let
            val rs = #rs g
            val autoFn = #fieldAuto td
            val orbits = #orbits td
            val orbWeyls = #orbitWeylWords td
            val nGens = List.map (fn w => {u1 = [], h = torusOne g, w = w, u2 = []}) orbWeyls
            fun orbitRootGens (orb : int list) : 'k elt list =
              let
                val s0 = List.hd orb - 1
                val baseScalars =
                  case unitOpt of
                    NONE => [o1]
                  | SOME z => [o1, z]
                val primary =
                  if List.length orb = 1 then
                    (* Fixed simple root: parameter must be fixed by fieldAuto *)
                    let
                      val fixedScalars =
                        case unitOpt of
                          NONE => [o1]
                        | SOME z =>
                            let
                              val norm =
                                if #twistOrder td = 2 then #mul r (z, autoFn z)
                                else #mul r (z, #mul r (autoFn z, autoFn (autoFn z)))
                            in
                              if #equal r (norm, o1) then [o1] else [o1, norm]
                            end
                    in
                      List.map (fn s => twistedRootSubgroupElt (g, td, s0, s)) fixedScalars
                    end
                  else
                    List.map (fn s => twistedRootSubgroupElt (g, td, s0, s)) baseScalars
                (* Include center root generators for non-abelian orbits (A2, B2, G2) *)
                val extra =
                  case orb of
                    [i1, i2] =>
                      let val a = i1 - 1 val b = i2 - 1 in
                        case RootSys.sumRootIndex (rs, a, b) of
                          NONE => []
                        | SOME ab =>
                            if #isVeryTwisted td then
                              if #charPrime td = 2 then
                                [twistedRootSubgroupElt (g, td, ab, o1)]
                              else
                                (* 2G2: include both {2,4} and {3,5} *)
                                let val sShort = if RootSys.isLongRoot (rs, a) then b else a
                                    val r21 = valOf (RootSys.sumRootIndex (rs, sShort, ab))
                                in
                                  [twistedRootSubgroupElt (g, td, ab, o1),
                                   twistedRootSubgroupElt (g, td, r21, o1)]
                                end
                            else
                              (* A2 orbit: central root delta = a + b has gamma_delta = -1,
                                 so need u with u + theta(u) = 0 *)
                              let
                                val uZeroTrOpt =
                                  if #characteristic r = z2 then SOME o1
                                  else
                                    case unitOpt of
                                      NONE => NONE
                                    | SOME z =>
                                        let val diff = #sub r (z, autoFn z) in
                                          if #isZero r diff then NONE else SOME diff
                                        end
                              in
                                case uZeroTrOpt of
                                  NONE => []
                                | SOME u0 => [twistedRootSubgroupElt (g, td, ab, u0)]
                              end
                      end
                  | _ => []
              in
                primary @ extra
              end
            val xGens = List.concat (List.map orbitRootGens orbits)
            val hGens =
              case unitOpt of
                NONE => []
              | SOME z =>
                  List.mapPartial (fn orb =>
                    let
                      val hCand =
                        if #isVeryTwisted td then
                          case orb of
                            [i1, i2] =>
                              let
                                val a = i1 - 1
                                val b = i2 - 1
                                val (sR, lR) = if RootSys.isLongRoot (rs, a) then (b, a) else (a, b)
                              in
                                torusMul (g, corootTorus (g, sR, z), corootTorus (g, lR, autoFn z))
                              end
                          | _ => torusOne g
                        else
                          case orb of
                            [i1] =>
                              let
                                val norm =
                                  if #twistOrder td = 2 then #mul r (z, autoFn z)
                                  else #mul r (z, #mul r (autoFn z, autoFn (autoFn z)))
                              in
                                corootTorus (g, i1 - 1, norm)
                              end
                          | [i1, i2] =>
                              torusMul (g, corootTorus (g, i1 - 1, z), corootTorus (g, i2 - 1, autoFn z))
                          | [i1, i2, i3] =>
                              let val z1 = autoFn z val z2 = autoFn z1 in
                                torusMul (g,
                                  torusMul (g, corootTorus (g, i1 - 1, z), corootTorus (g, i2 - 1, z1)),
                                  corootTorus (g, i3 - 1, z2))
                              end
                          | _ => torusOne g
                      val elt : 'k elt = {u1 = [], h = hCand, w = Vector.fromList [], u2 = []}
                    in
                      if torusIsOne (g, hCand) orelse not (isFixedByTwist (g, elt)) then NONE
                      else SOME elt
                    end) orbits
          in
            dedupNonId (xGens @ nGens @ hGens)
          end
    end

  (* ---- Exact Steinberg finite-field orders and prime factorizations ---- *)

  fun exactOddPrimePower (q : IntInf.int, p : IntInf.int) : bool =
    if IntInf.< (q, p) then false
    else
      let
        fun lp (cur, e) =
          if cur = z1 then (e mod 2 = 1)
          else if IntInf.rem (cur, p) <> z0 then false
          else lp (IntInf.quot (cur, p), e + 1)
      in
        lp (q, 0)
      end

  (* Returns (qPowerExp, multiplicativeFactors, centerDivisor) for a single Cartan component. *)
  fun componentOrderParts (rd : RootDatum.t, cp : Cartan.component, q : IntInf.int)
      : int * IntInf.int list * IntInf.int =
    let
      val fam = #family cp
      val r = #rank cp
      val tw = #twist cp
      val isSC = RootDatum.isSimplyConnected rd
      val isAdj = RootDatum.isAdjoint rd
      fun splitDegs () =
        Cartan.fundamentalDegrees (Cartan.fromName [{family = fam, rank = r, twist = 1, isAffine = false, dihedralOrder = NONE}])
      fun splitN () =
        valOf (Cartan.numPositiveRootsOpt (Cartan.fromName [{family = fam, rank = r, twist = 1, isAffine = false, dihedralOrder = NONE}]))
    in
      if fam = Cartan.T then
        (0, List.tabulate (r, fn _ => IntInf.- (q, z1)), z1)
      else if tw = 1 then
        let
          val nPos = splitN ()
          val degs = splitDegs ()
          val facs = List.map (fn d => IntInf.- (intPowInf (q, d), z1)) degs
          (* Center divisor for split component is handled at the full datum level via fundamentalGroup *)
        in
          (nPos, facs, z1)
        end
      else
        case (fam, r, tw) of
          (Cartan.A, n, 2) =>
            let
              val nPos = (n * (n + 1)) div 2
              val facs = List.tabulate (n, fn i =>
                let val d = i + 2 in
                  if d mod 2 = 0 then IntInf.- (intPowInf (q, d), z1)
                  else IntInf.+ (intPowInf (q, d), z1)
                end)
              val divD =
                if isSC then z1
                else if isAdj then FactorInt.gcd (zi (n + 1), IntInf.+ (q, z1))
                else
                  List.foldl (fn (m, acc) => IntInf.* (acc, FactorInt.gcd (m, IntInf.+ (q, z1))))
                    z1 (AG.invariants (RootDatum.fundamentalGroup rd))
            in
              (nPos, facs, divD)
            end
        | (Cartan.D, n, 2) =>
            let
              val nPos = n * (n - 1)
              val evenFacs = List.tabulate (n - 1, fn i => IntInf.- (intPowInf (q, 2 * (i + 1)), z1))
              val oddFac = IntInf.+ (intPowInf (q, n), z1)
              val divD =
                if isSC then z1
                else if isAdj then FactorInt.gcd (zi 4, IntInf.+ (intPowInf (q, n), z1))
                else
                  let val invs = AG.invariants (RootDatum.fundamentalGroup rd) in
                    if List.null invs then z1 else FactorInt.gcd (z2, IntInf.- (q, z1))
                  end
            in
              (nPos, evenFacs @ [oddFac], divD)
            end
        | (Cartan.D, 4, 3) =>
            let
              val q2 = intPowInf (q, 2)
              val q4 = intPowInf (q, 4)
              val q6 = intPowInf (q, 6)
              val q8 = intPowInf (q, 8)
            in
              (12, [IntInf.+ (IntInf.+ (q8, q4), z1), IntInf.- (q6, z1), IntInf.- (q2, z1)], z1)
            end
        | (Cartan.E, 6, 2) =>
            let
              val facs = [
                IntInf.- (intPowInf (q, 2), z1),
                IntInf.+ (intPowInf (q, 5), z1),
                IntInf.- (intPowInf (q, 6), z1),
                IntInf.- (intPowInf (q, 8), z1),
                IntInf.+ (intPowInf (q, 9), z1),
                IntInf.- (intPowInf (q, 12), z1)
              ]
              val divD = if isSC then z1 else FactorInt.gcd (z3, IntInf.+ (q, z1))
            in
              (36, facs, divD)
            end
        | (Cartan.B, 2, 2) =>
            let
              val () =
                if not (exactOddPrimePower (q, z2)) then
                  E.raiseError (E.Domain, "GroupOfLieType.orderFinite",
                    "Suzuki group 2B2(q) requires q = 2^(2m+1)")
                else ()
            in
              (2, [IntInf.+ (intPowInf (q, 2), z1), IntInf.- (q, z1)], z1)
            end
        | (Cartan.G, 2, 2) =>
            let
              val () =
                if not (exactOddPrimePower (q, z3)) then
                  E.raiseError (E.Domain, "GroupOfLieType.orderFinite",
                    "Ree group 2G2(q) requires q = 3^(2m+1)")
                else ()
            in
              (3, [IntInf.+ (intPowInf (q, 3), z1), IntInf.- (q, z1)], z1)
            end
        | (Cartan.F, 4, 2) =>
            let
              val () =
                if not (exactOddPrimePower (q, z2)) then
                  E.raiseError (E.Domain, "GroupOfLieType.orderFinite",
                    "Ree group 2F4(q) requires q = 2^(2m+1)")
                else ()
            in
              (12,
               [IntInf.+ (intPowInf (q, 6), z1),
                IntInf.- (intPowInf (q, 4), z1),
                IntInf.+ (intPowInf (q, 3), z1),
                IntInf.- (q, z1)],
               z1)
            end
        | _ =>
            E.raiseError (E.Domain, "GroupOfLieType.orderFinite", "unsupported twisted Cartan type")
    end

  fun orderDecomposition (g : 'k t, q : IntInf.int) : int * IntInf.int list * IntInf.int =
    let
      val () =
        if IntInf.< (q, z2) then
          E.raiseError (E.Domain, "GroupOfLieType.orderFinite", "finite field order q must be >= 2")
        else ()
      val rd = #rd g
      val cs = RootDatum.cartanName rd
      val (qExp, facs, twDiv) =
        List.foldl (fn (cp, (eAcc, fAcc, dAcc)) =>
          let val (e, fs, d) = componentOrderParts (rd, cp, q) in
            (eAcc + e, fAcc @ fs, IntInf.* (dAcc, d))
          end) (0, [], z1) cs
      val totalDiv =
        if RootDatum.isSplit rd then
          List.foldl (fn (m, acc) => IntInf.* (acc, FactorInt.gcd (m, IntInf.- (q, z1))))
            z1 (AG.invariants (RootDatum.fundamentalGroup rd))
        else twDiv
    in
      (qExp, facs, totalDiv)
    end

  fun orderFinite (g : 'k t, q : IntInf.int) : IntInf.int =
    let
      val (qExp, facs, divD) = orderDecomposition (g, q)
      val num = List.foldl IntInf.* (intPowInf (q, qExp)) facs
    in
      IntInf.quot (num, divD)
    end

  fun factoredOrderFinite (g : 'k t, q : IntInf.int) : (IntInf.int * int) list =
    let
      val (qExp, facs, divD) = orderDecomposition (g, q)
      fun addFactors (fs : (IntInf.int * int) list, sign : int, mp : (IntInf.int, int) avl) : (IntInf.int, int) avl =
        List.foldl (fn ((p, e), acc) =>
          let val cur = Option.getOpt (avlFind IntInf.compare (acc, p), 0) in
            avlInsert IntInf.compare (acc, p, cur + sign * e)
          end) mp fs
      val m0 =
        if qExp > 0 then
          let val qFacs = #factors (FactorInt.factorInt q) in
            addFactors (List.map (fn (p, e) => (p, e * qExp)) qFacs, 1, Leaf)
          end
        else Leaf
      val m1 =
        List.foldl (fn (v, acc) =>
          if v = z1 then acc else addFactors (#factors (FactorInt.factorInt v), 1, acc)) m0 facs
      val m2 =
        if divD = z1 then m1
        else addFactors (#factors (FactorInt.factorInt divD), ~1, m1)
      fun toList (Leaf, acc) = acc
        | toList (Node (_, k, v, l, r), acc) =
            let val accR = toList (r, acc) in
              toList (l, if v > 0 then (k, v) :: accR else accR)
            end
    in
      toList (m2, [])
    end

  (* ---- Random sampling, groupCtx, and formatting ---- *)

  fun drawNonZero (fCtx : 'k RC.field_ctx, drawScalar : Random.gen -> 'k * Random.gen, rng0 : Random.gen) : 'k * Random.gen =
    let
      val r = #ring fCtx
      val isZ = #isZero r
      fun lp (rng, tries) =
        if tries <= 0 then (#one r, rng)
        else
          let val (v, rng') = drawScalar rng in
            if isZ v then lp (rng', tries - 1) else (v, rng')
          end
    in
      lp (rng0, 64)
    end

  fun random (bdg : budget) (rng0 : Random.gen, drawScalar : Random.gen -> 'k * Random.gen, g : 'k t) : 'k elt * Random.gen =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val isZ = #isZero r
      val rk = #rank g
      val d = #dim g
      val nPos = #numPos g
    in
      case #twistOpt g of
        NONE =>
          let
            (* Random Weyl element via short random walk *)
            val wGrp = #weyl g
            val steps = if rk = 0 then 0 else Int.max (4, 2 * rk)
            fun walkW (k, curW, rng) =
              if k <= 0 then (curW, rng)
              else
                let val (idx, rng') = Random.int (0, rk) rng in
                  if idx = 0 then walkW (k - 1, curW, rng')
                  else walkW (k - 1, CoxeterGroup.mul (wGrp, curW, CoxeterGroup.generator (wGrp, idx)), rng')
                end
            val (wElt, rng1) = walkW (steps, CoxeterGroup.identity wGrp, rng0)
            val wWord = CoxeterGroup.reducedWord (wGrp, wElt)
            (* Random u1 in U *)
            fun sampleU (idx, pred, acc, rng) =
              if idx >= nPos then (List.rev acc, rng)
              else if not (pred idx) then sampleU (idx + 1, pred, acc, rng)
              else
                let val (v, rng') = drawScalar rng in
                  if isZ v then sampleU (idx + 1, pred, acc, rng')
                  else sampleU (idx + 1, pred, {rootIdx = idx, param = v} :: acc, rng')
                end
            val (u1, rng2) = sampleU (0, fn _ => true, [], rng1)
            (* Random torus h in (K^x)^d *)
            fun sampleH (j, acc, rng) =
              if j >= d then (Vector.fromList (List.rev acc), rng)
              else
                let val (v, rng') = drawNonZero (fCtx, drawScalar, rng) in
                  sampleH (j + 1, v :: acc, rng')
                end
            val (h, rng3) = sampleH (0, [], rng2)
            (* Random u2 in U_w^- *)
            fun isWNeg idx =
              let val (img, _) = weylLeftActRoot (g, wWord, idx) in img >= nPos end
            val (u2, rng4) = sampleU (0, isWNeg, [], rng3)
          in
            ({u1 = u1, h = h, w = wWord, u2 = u2}, rng4)
          end
      | SOME td =>
          (* Sample inside G^sigma by multiplying random orbit root elements, torus elements, and relative Weyl lifts *)
          let
            val rs = #rs g
            val autoFn = #fieldAuto td
            val orbits = #orbits td
            val orbWeyls = #orbitWeylWords td
            val numOrbs = List.length orbits
            val orbVec = Vector.fromList orbits
            val wVec = Vector.fromList orbWeyls
            fun sampleTwistedU (rng) : 'k elt * Random.gen =
              let
                fun lp (i, acc, curRng) =
                  if i >= numOrbs then (acc, curRng)
                  else
                    let
                      val orb = Vector.sub (orbVec, i)
                      val s0 = List.hd orb - 1
                      val (v, rng1) = drawScalar curRng
                      val factor =
                        if List.length orb = 1 then
                          let
                            val vFix =
                              if #twistOrder td = 2 then #add r (v, autoFn v)
                              else #add r (v, #add r (autoFn v, autoFn (autoFn v)))
                          in
                            if isZ vFix then identity g else twistedRootSubgroupElt (g, td, s0, vFix)
                          end
                        else
                          twistedRootSubgroupElt (g, td, s0, v)
                      val acc1 = mulCore (g, acc, factor)
                      (* Also occasionally mix in center root of A2/B2/G2 orbits *)
                      val (acc2, rng2) =
                        case orb of
                          [i1, i2] =>
                            (case RootSys.sumRootIndex (rs, i1 - 1, i2 - 1) of
                               NONE => (acc1, rng1)
                             | SOME ab =>
                                 let val (v2, rng') = drawScalar rng1 in
                                   if #isVeryTwisted td then
                                     (mulCore (g, acc1, twistedRootSubgroupElt (g, td, ab, v2)), rng')
                                   else if #characteristic r = z2 then
                                     let val vFix = #add r (v2, autoFn v2) in
                                       (mulCore (g, acc1, twistedRootSubgroupElt (g, td, ab, vFix)), rng')
                                     end
                                   else
                                     let val vSkew = #sub r (v2, autoFn v2) in
                                       (mulCore (g, acc1, twistedRootSubgroupElt (g, td, ab, vSkew)), rng')
                                     end
                                 end)
                        | _ => (acc1, rng1)
                    in
                      lp (i + 1, acc2, rng2)
                    end
              in
                lp (0, identity g, rng)
              end
            val (uA, rng1) = sampleTwistedU rng0
            val (uB, rng2) = sampleTwistedU rng1
            fun walkTW (k, cur, rng) =
              if k <= 0 orelse numOrbs = 0 then (cur, rng)
              else
                let val (idx, rng') = Random.int (0, numOrbs) rng in
                  if idx = 0 then walkTW (k - 1, cur, rng')
                  else
                    let val nw : 'k elt = {u1 = [], h = torusOne g, w = Vector.sub (wVec, idx - 1), u2 = []} in
                      walkTW (k - 1, mulCore (g, cur, nw), rng')
                    end
                end
            val (withW, rng3) = walkTW (Int.max (3, 2 * numOrbs), uA, rng2)
            (* Multiply by random twisted torus element *)
            fun sampleTwistedH (i, acc, rng) =
              if i >= numOrbs then (acc, rng)
              else
                let
                  val orb = Vector.sub (orbVec, i)
                  val (z, rng') = drawNonZero (fCtx, drawScalar, rng)
                  val hPart =
                    if #isVeryTwisted td then
                      case orb of
                        [i1, i2] =>
                          let val a = i1 - 1 val b = i2 - 1
                              val (sR, lR) = if RootSys.isLongRoot (rs, a) then (b, a) else (a, b)
                          in torusMul (g, corootTorus (g, sR, z), corootTorus (g, lR, autoFn z)) end
                      | _ => torusOne g
                    else
                      case orb of
                        [i1] =>
                          let val norm =
                                if #twistOrder td = 2 then #mul r (z, autoFn z)
                                else #mul r (z, #mul r (autoFn z, autoFn (autoFn z)))
                          in corootTorus (g, i1 - 1, norm) end
                      | [i1, i2] =>
                          torusMul (g, corootTorus (g, i1 - 1, z), corootTorus (g, i2 - 1, autoFn z))
                      | [i1, i2, i3] =>
                          let val z1 = autoFn z val z2 = autoFn z1 in
                            torusMul (g, torusMul (g, corootTorus (g, i1 - 1, z), corootTorus (g, i2 - 1, z1)),
                              corootTorus (g, i3 - 1, z2))
                          end
                      | _ => torusOne g
                in
                  sampleTwistedH (i + 1, torusMul (g, acc, hPart), rng')
                end
            val (hRand, rng4) = sampleTwistedH (0, torusOne g, rng3)
            val hElt : 'k elt = {u1 = [], h = hRand, w = Vector.fromList [], u2 = []}
            val res = mulCore (g, mulCore (g, withW, hElt), uB)
            val _ = bdg
          in
            (res, rng4)
          end
    end

  fun toString (g : 'k t, x : 'k elt) : string =
    if isIdentity (g, x) then "1"
    else
      let
        val fmtK = #toString (#ring (#field g))
        fun fmtU xs =
          List.map (fn {rootIdx, param} =>
            "x_" ^ Int.toString rootIdx ^ "(" ^ fmtK param ^ ")") xs
        val p1 = fmtU (#u1 x)
        val pH =
          if torusIsOne (g, #h x) then []
          else ["h(" ^ String.concatWith "," (Vector.foldr (fn (v, a) => fmtK v :: a) [] (#h x)) ^ ")"]
        val pW =
          if Vector.length (#w x) = 0 then []
          else ["n_(" ^ String.concatWith "," (Vector.foldr (fn (i, a) => Int.toString i :: a) [] (#w x)) ^ ")"]
        val p2 = fmtU (#u2 x)
      in
        String.concatWith " * " (p1 @ pH @ pW @ p2)
      end

  fun compareElt (g : 'k t, x : 'k elt, y : 'k elt) : order =
    let
      val cmpK = #compare (#ring (#field g))
      fun cmpU ([], []) = EQUAL
        | cmpU ([], _ :: _) = LESS
        | cmpU (_ :: _, []) = GREATER
        | cmpU ({rootIdx = r1, param = p1} :: t1, {rootIdx = r2, param = p2} :: t2) =
            (case Int.compare (r1, r2) of
               EQUAL => (case cmpK (p1, p2) of EQUAL => cmpU (t1, t2) | ord => ord)
             | ord => ord)
      fun cmpH (h1, h2) =
        let
          val n = Vector.length h1
          fun lp i =
            if i >= n then EQUAL
            else case cmpK (Vector.sub (h1, i), Vector.sub (h2, i)) of
                   EQUAL => lp (i + 1) | ord => ord
        in
          case Int.compare (n, Vector.length h2) of EQUAL => lp 0 | ord => ord
        end
    in
      case cmpIntVec (#w x, #w y) of
        EQUAL =>
          (case cmpH (#h x, #h y) of
             EQUAL => (case cmpU (#u1 x, #u1 y) of EQUAL => cmpU (#u2 x, #u2 y) | ord => ord)
           | ord => ord)
      | ord => ord
    end

  fun groupCtx (bdg : budget) (g : 'k t) : 'k elt RC.group_ctx =
    let
      val name =
        "G(" ^ Cartan.formatName (RootDatum.cartanName (#rd g)) ^ ", "
        ^ #name (#ring (#field g)) ^ ")"
      val ordOpt =
        case #ffOpt g of
          NONE => NONE
        | SOME ffCtx =>
            let
              val qEff =
                case #twistOpt g of
                  NONE => #order ffCtx
                | SOME td =>
                    if #isVeryTwisted td then #order ffCtx
                    else intPowInf (#prime ffCtx, #degree ffCtx div #twistOrder td)
            in
              SOME (orderFinite (g, qEff))
            end
      val randOpt =
        case #ffOpt g of
          NONE => NONE
        | SOME ffCtx =>
            (case #randomOpt (RC.finiteFieldCaps ffCtx) of
               NONE => NONE
             | SOME drawF => SOME (fn rng => random bdg (rng, drawF, g)))
    in
      {
        name = name,
        isAbelian = (#rank g = 0),
        identity = identity g,
        isIdentity = fn x => isIdentity (g, x),
        equal = fn (x, y) => equalCore (g, x, y),
        compare = fn (x, y) => compareElt (g, x, y),
        toString = fn x => toString (g, x),
        mul = fn (x, y) => mulCore (g, x, y),
        inv = fn x => invCore (g, x),
        pow = fn (x, k) => pow bdg (g, x, k),
        orderOpt = ordOpt,
        randomOpt = randOpt
      }
    end

  (* ---- Representations via Kostant Z-admissible lattices and Chevalley exponentials ---- *)

  fun idMatK (r : 'k RC.ring_ctx, n : int) : 'k MatCtx.mat =
    let val z = #zero r val o1 = #one r in
      Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then o1 else z))
    end

  fun zeroMatK (r : 'k RC.ring_ctx, n : int) : 'k MatCtx.mat =
    let val z = #zero r val row = Vector.tabulate (n, fn _ => z) in
      Vector.tabulate (n, fn _ => row)
    end

  fun scaleAddMatK (r : 'k RC.ring_ctx, acc : 'k MatCtx.mat, c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val addK = #add r val mulK = #mul r val n = Vector.length acc in
      Vector.tabulate (n, fn i =>
        let val ra = Vector.sub (acc, i) val rm = Vector.sub (m, i) in
          Vector.tabulate (n, fn j => addK (Vector.sub (ra, j), mulK (c, Vector.sub (rm, j))))
        end)
    end

  fun intMatToK (r : 'k RC.ring_ctx, m : IntMat.t) : 'k MatCtx.mat =
    let val fromInt = #fromInt r in
      Vector.map (Vector.map fromInt) (IntMat.toRows m)
    end

  fun isZeroIntMat (m : IntMat.t) : bool =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
      fun lpI i =
        if i >= r then true
        else
          let fun lpJ j = if j >= c then true else IntMat.sub (m, i, j) = z0 andalso lpJ (j + 1) in
            lpJ 0 andalso lpI (i + 1)
          end
    in
      lpI 0
    end

  (* Precomputed divided powers E_alpha^{(k)} (k >= 1) and simple Weyl matrices N_r over K,
     plus exact weight vector in X = Z^d for each basis vector. *)
  type 'k chevalley_rep_data = {
    dim : int,
    weightsX : IntInf.int vector vector,
    posDivPows : 'k MatCtx.mat list vector, (* length N: [E_a^(1), E_a^(2), ...] *)
    weylMats : 'k MatCtx.mat vector         (* length rank: rho(n_r) *)
  }

  fun evalChevalleyRep (g : 'k t, repData : 'k chevalley_rep_data, x : 'k elt) : 'k MatCtx.mat =
    let
      val fCtx = #field g
      val r = #ring fCtx
      val n = #dim repData
      val idM = idMatK (r, n)
      fun evalUnipFactor {rootIdx, param} =
        let
          val pows = Vector.sub (#posDivPows repData, rootIdx)
          fun lp ([], _, acc) = acc
            | lp (m :: rest, tPow, acc) =
                lp (rest, #mul r (tPow, param), scaleAddMatK (r, acc, tPow, m))
        in
          lp (pows, param, idM)
        end
      fun evalUnip xs =
        List.foldl (fn (f, acc) => MatCtx.mul r (acc, evalUnipFactor f)) idM xs
      fun evalTorus h =
        if torusIsOne (g, h) then idM
        else
          let val z = #zero r in
            Vector.tabulate (n, fn i =>
              let val diag = evalCharAtTorus (g, Vector.sub (#weightsX repData, i), h) in
                Vector.tabulate (n, fn j => if i = j then diag else z)
              end)
          end
      fun evalWeyl w =
        Vector.foldl (fn (s1, acc) => MatCtx.mul r (acc, Vector.sub (#weylMats repData, s1 - 1))) idM w
      val m1 = evalUnip (#u1 x)
      val mH = evalTorus (#h x)
      val mW = evalWeyl (#w x)
      val m2 = evalUnip (#u2 x)
    in
      MatCtx.mul r (MatCtx.mul r (MatCtx.mul r (m1, mH), mW), m2)
    end

  fun buildGrpRepFromData (bdg : budget, g : 'k t, repData : 'k chevalley_rep_data) : ('k elt, 'k) grp_rep =
    let
      val gCtx = groupCtx bdg g
      val fCtx = #field g
      val gens = generators g
      fun evalFn x = evalChevalleyRep (g, repData, x)
      val genMats = List.map evalFn gens
      val hom = MM.makeHom {
        kind = MM.GroupHom,
        map = MM.totalMap {
          domainName = #name gCtx,
          codomainName = "GL_" ^ Int.toString (#dim repData) ^ "(" ^ #name (#ring fCtx) ^ ")",
          apply = evalFn,
          preimageOpt = NONE
        },
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME genMats
      }
    in
      GrpRep.fromHom (gCtx, fCtx, #dim repData, gens, hom)
    end

  (* Build exact integer divided powers E_alpha^{(k)} = E_alpha^k / k! from an exact integer matrix E_alpha. *)
  fun computeDividedPowersInt (eMat : IntMat.t) : IntMat.t list =
    let
      val n = IntMat.rows eMat
      fun lp (k, curPow, acc) =
        if isZeroIntMat curPow then List.rev acc
        else
          let
            val kInf = zi k
            val nextRaw = IntMat.mul (curPow, eMat)
            (* curPow already equals E^(k-1)/(k-1)!, so dividing nextRaw by k gives E^k/k! *)
            val nextDiv =
              IntMat.tabulate (n, n, fn (i, j) =>
                let
                  val v = IntMat.sub (nextRaw, i, j)
                  val (q, rem) = IntInf.quotRem (v, kInf)
                  val () =
                    if rem <> z0 then
                      E.raiseError (E.Domain, "GroupOfLieType", "non-integral divided power on admissible lattice")
                    else ()
                in
                  q
                end)
          in
            lp (k + 1, nextDiv, curPow :: acc)
          end
    in
      if isZeroIntMat eMat then []
      else lp (2, eMat, [])
    end

  fun expIntDivPows (n : int, pows : IntMat.t list, signAlt : bool) : IntMat.t =
    let
      fun lp ([], _, acc) = acc
        | lp (m :: rest, k, acc) =
            let val m' = if signAlt andalso k mod 2 = 1 then IntMat.neg m else m in
              lp (rest, k + 1, IntMat.add (acc, m'))
            end
    in
      lp (pows, 1, IntMat.identity n)
    end

  (* ---- Adjoint representation on Chevalley Z-basis g_Z (dim = 2*N + d) ---- *)

  fun adjointRepresentation (bdg : budget) (g : 'k t) : ('k elt, 'k) grp_rep =
    let
      val nPos = #numPos g
      val d = #dim g
      val rk = #rank g
      val totalDim = 2 * nPos + d
      val () = LieBudget.checkLieDim (bdg, "GroupOfLieType.adjointRepresentation", totalDim)
      val () =
        if totalDim > #maxMatrixDim (#math bdg) then
          E.raiseError (E.Budget, "GroupOfLieType.adjointRepresentation",
            "adjoint dimension exceeds maxMatrixDim budget")
        else ()
      val fCtx = #field g
      val r = #ring fCtx
      val rs = #rs g
      val roots = #roots g
      val coroots = #coroots g
      val zeroWeight = Vector.tabulate (d, fn _ => z0)

      (* Basis layout (matching LieAlg.chevalley):
           0 .. N-1        : f_0, ..., f_{N-1} (negative roots N .. 2N-1)
           N .. N+d-1      : h_0, ..., h_{d-1} (weight 0)
           N+d .. 2N+d-1   : e_0, ..., e_{N-1} (positive roots 0 .. N-1) *)
      fun rootToBasis idx = if idx < nPos then nPos + d + idx else idx - nPos
      val weightsX =
        Vector.tabulate (totalDim, fn b =>
          if b < nPos then Vector.sub (roots, nPos + b)
          else if b < nPos + d then zeroWeight
          else Vector.sub (roots, b - nPos - d))

      (* Build column-action integer matrix ad(e_{alphaIdx}) on g_Z:
         col j gives coordinates of [e_{alphaIdx}, basis_j]. *)
      fun adMatrixInt (alphaIdx : int) : IntMat.t =
        let
          val aVec = Vector.sub (roots, alphaIdx)
          val avVec = Vector.sub (coroots, alphaIdx)
          val negA = RootSys.negateRootIndex (rs, alphaIdx)
          val aBasis = rootToBasis alphaIdx
          val arr = Array.tabulate (totalDim, fn _ => Array.array (totalDim, z0))
          fun setEntry (row, col, v) = Array.update (Array.sub (arr, row), col, v)
          (* Action on h_k (col = nPos + k): [e_a, h_k] = -a_k * e_a *)
          val () =
            let
              fun lpH k =
                if k >= d then ()
                else (setEntry (aBasis, nPos + k, IntInf.~ (Vector.sub (aVec, k))); lpH (k + 1))
            in
              lpH 0
            end
          (* Action on e_beta (beta in 0..2N-1) *)
          val () =
            let
              fun lpR beta =
                if beta >= 2 * nPos then ()
                else
                  let val col = rootToBasis beta in
                    if beta = negA then
                      (* [e_a, e_{-a}] = h_{a^v} *)
                      let
                        fun lpC k =
                          if k >= d then ()
                          else (setEntry (nPos + k, col, Vector.sub (avVec, k)); lpC (k + 1))
                      in
                        lpC 0
                      end
                    else
                      (case RootSys.sumRootIndex (rs, alphaIdx, beta) of
                         NONE => ()
                       | SOME gamma =>
                           setEntry (rootToBasis gamma, col, RootSys.lieConstantN (rs, alphaIdx, beta)));
                    lpR (beta + 1)
                  end
            in
              lpR 0
            end
        in
          IntMat.fromRows (Vector.tabulate (totalDim, fn i => Array.vector (Array.sub (arr, i))))
        end

      val posDivInt = Vector.tabulate (nPos, fn a => computeDividedPowersInt (adMatrixInt a))
      val weylInt =
        Vector.tabulate (rk, fn s =>
          let
            val expPos = expIntDivPows (totalDim, Vector.sub (posDivInt, s), false)
            val negDiv = computeDividedPowersInt (adMatrixInt (s + nPos))
            val expNeg = expIntDivPows (totalDim, negDiv, true)
          in
            IntMat.mul (IntMat.mul (expPos, expNeg), expPos)
          end)
      val repData : 'k chevalley_rep_data = {
        dim = totalDim,
        weightsX = weightsX,
        posDivPows = Vector.map (List.map (fn m => intMatToK (r, m))) posDivInt,
        weylMats = Vector.map (fn m => intMatToK (r, m)) weylInt
      }
    in
      if totalDim = 0 then GrpRep.trivial (groupCtx bdg g, fCtx, generators g)
      else buildGrpRepFromData (bdg, g, repData)
    end

  (* ---- General Highest-Weight Representation via de Graaf Level-by-Level Quotient + Kostant Z-Lattice ---- *)

  (* Lift fundamental-weight vector w (length r) to a character x in X = Z^d satisfying x * B^T = w. *)
  fun liftWeightToX (rd : RootDatum.t, w : IntInf.int vector) : IntInf.int vector option =
    let
      val r = RootDatum.rank rd
      val d = RootDatum.dimension rd
    in
      if r = 0 then
        if Vector.length w = 0 then SOME (Vector.tabulate (d, fn _ => z0))
        else if Vector.length w = d then SOME w
        else NONE
      else if Vector.length w = d andalso d > r then
        SOME w
      else if Vector.length w <> r then
        NONE
      else
        let
          val bT = IntMat.transpose (RootDatum.simpleCoroots rd)
          val {u, v, d = snfD} = IntMat.snfWithTransforms bT
          (* u * bT * v = diag(snfD), want x * bT = w => (x * u^-1) * diag(snfD) = w * v *)
          val wv =
            Vector.tabulate (r, fn j =>
              let
                fun lp i acc =
                  if i >= r then acc
                  else lp (i + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (w, i), IntMat.sub (v, i, j))))
              in
                lp 0 z0
              end)
          fun solveY (j, acc) =
            if j >= r then SOME (Vector.fromList (List.rev acc))
            else
              let
                val dj = Vector.sub (snfD, j)
                val rhs = Vector.sub (wv, j)
              in
                if dj = z0 then
                  if rhs = z0 then solveY (j + 1, z0 :: acc) else NONE
                else
                  let val (q, rem) = IntInf.quotRem (rhs, dj) in
                    if rem = z0 then solveY (j + 1, q :: acc) else NONE
                  end
              end
        in
          case solveY (0, []) of
            NONE => NONE
          | SOME yShort =>
              (* Pad y to length d with zeros and compute x = y * u *)
              let
                val x =
                  Vector.tabulate (d, fn col =>
                    let
                      fun lp i acc =
                        if i >= r then acc
                        else lp (i + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (yShort, i), IntMat.sub (u, i, col))))
                    in
                      lp 0 z0
                    end)
              in
                SOME x
              end
        end
    end

  (* Exact Weyl dimension formula for dominant weight lambda (fundamental-weight coords of length r). *)
  fun weylDimension (rd : RootDatum.t, lambda : IntInf.int vector) : IntInf.int =
    let
      val rs = RootDatum.rootSystem rd
      val rk = RootDatum.rank rd
      val nPos = RootDatum.numPosRoots rd
      val sym = valOf (Cartan.symmetrizerOpt (RootDatum.cartan rd))
      (* In root-system invariant form, <w, alpha^v> for alpha = sum c_i alpha_i:
         coroot alpha^v = sum c_i (d_i / d_alpha) alpha_i^v? Even simpler:
         use RootSys.coroots directly in ambient coordinates, OR compute <lambda, alpha^v>
         directly via (lambda * C^-1 * A) . coroot! Wait: for any root alpha,
         in SC coordinates, simple coroots are e_0..e_{r-1}, so alpha^v_j is directly the j-th entry
         of RootSys.coroots on the SC system! Or even simpler: for any alpha in Phi+,
         alpha^v = sum_{i=0}^{r-1} k_i alpha_i^v where k_i = (d_i / d_alpha) * c_i? Wait:
         check! In Cartan, D * C is symmetric where D_i = sym[i] is proportional to 1 / ||alpha_i||^2!
         Check Cartan.computeSymmetrizer: d[u]*C[u,v] = d[v]*C[v,u] => d[u] * (a_u, a_v)/(a_v, a_v) = d[v] * (a_v, a_u)/(a_u, a_u)
         => d[u] * (a_u, a_u) = d[v] * (a_v, a_v) => d[u] is proportional to 1 / ||a_u||^2!
         Even simpler: RootDatum.simpleCoroots is B (r x d), and RootDatum.coroots[idx] is alpha^v in Y = Z^d!
         Solve alpha^v = sum k_i * B[i] via RatMat.inverseImage? No, just compute x_lambda in Q^d
         with x_lambda * B^T = lambda and x_rho * B^T = (1,...,1), then <lambda, alpha^v> = x_lambda . alpha^v! *)
      val bMat = RatMat.fromIntMat (RootDatum.simpleCoroots rd)
      val lamRow = RatMat.fromRows (Vector.fromList [Vector.map Q.fromIntInf lambda])
      val rhoRow = RatMat.fromRows (Vector.fromList [Vector.tabulate (rk, fn _ => Q.one)])
      val bT = RatMat.transpose bMat
      val xLam = Vector.sub (RatMat.toRows (valOf (RatMat.inverseImage (bT, lamRow))), 0)
      val xRho = Vector.sub (RatMat.toRows (valOf (RatMat.inverseImage (bT, rhoRow))), 0)
      val coroots = RootDatum.coroots rd
      fun dotX (xv : Q.t vector, cv : IntInf.int vector) : Q.t =
        let
          val d = Vector.length xv
          fun lp i acc =
            if i >= d then acc
            else lp (i + 1) (Q.+ (acc, Q.* (Vector.sub (xv, i), Q.fromIntInf (Vector.sub (cv, i)))))
        in
          lp 0 Q.zero
        end
      val _ = (rs, sym)
      fun lp (idx, acc) =
        if idx >= nPos then Q.num acc
        else
          let
            val cv = Vector.sub (coroots, idx)
            val den = dotX (xRho, cv)
            val num = Q.+ (dotX (xLam, cv), den)
          in
            lp (idx + 1, Q.* (acc, Q./ (num, den)))
          end
    in
      lp (0, Q.one)
    end

  (* Build exact Kostant Z-admissible highest-weight module V(lambda)_Z for semisimple split rd and dominant lambda.
     Returns Decided {dim, weightsX, posDivInt, weylInt} or Undetermined if dim exceeds budget. *)
  fun buildHighestWeightIntData
        (bdg : budget,
         g : 'k t,
         lambdaW : IntInf.int vector,
         x0 : IntInf.int vector)
      : ({dim : int, weightsX : IntInf.int vector vector,
          posDivInt : IntMat.t list vector, weylInt : IntMat.t vector}, int) E.decision =
    let
      val rd = #rd g
      val rs = #rs g
      val rk = #rank g
      val d = #dim g
      val nPos = #numPos g
      val maxDim = Int.min (#maxWeightDim bdg, #maxMatrixDim (#math bdg))
      val wDimEst = weylDimension (rd, lambdaW)
    in
      if IntInf.> (wDimEst, zi maxDim) then
        E.Undetermined {
          reason = "Weyl dimension " ^ IntInf.toString wDimEst ^ " exceeds budget " ^ Int.toString maxDim,
          partial = IntInf.toInt (IntInf.min (wDimEst, zi maxDim))
        }
      else
        let
          val cmat = RootDatum.cartanMatrix rd
          (* Row i of cmat is simple root alpha_i in fundamental-weight coordinates *)
          val simpleRootW = Vector.tabulate (rk, fn i =>
            Vector.tabulate (rk, fn j => IntMat.sub (cmat, i, j)))
          val simpleRootX = Vector.tabulate (rk, fn i => Vector.sub (#roots g, i))

          fun vecSubI (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
            Vector.tabulate (Vector.length u, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))
          fun vecAddI (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
            Vector.tabulate (Vector.length u, fn i => IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)))

          (* Step 1: Level-by-level construction of V(lambda)_Q via de Graaf's quotient criterion!
             Each weight space wSpace stores:
               weightW : IntInf.int vector (fundamental weights)
               weightX : IntInf.int vector (character lattice X)
               dim : int
               offset : int (global basis index start)
               eOps : (int * RatMat.t) list  -- e_j : V_mu -> V_{mu + alpha_j} (row vector? Let's use COLUMN action: dim(dst) x dim(src)!)
               fOps : (int * RatMat.t) list  -- f_i : V_{mu + alpha_i} -> V_mu (dim(mu) x dim(mu + alpha_i)) *)
          type wsp = {
            weightW : IntInf.int vector,
            weightX : IntInf.int vector,
            wDim : int,
            offset : int,
            eOps : RatMat.t option vector, (* length rk: matrix (dim(mu+a_j) x dim(mu)) *)
            fIn : RatMat.t option vector   (* length rk: matrix (dim(mu) x dim(mu+a_i)) *)
          }

          fun ratColVecMul (m : RatMat.t, col : Q.t vector) : Q.t vector =
            let
              val mr = RatMat.rows m
              val mc = RatMat.cols m
            in
              Vector.tabulate (mr, fn i =>
                let
                  fun lp j acc =
                    if j >= mc then acc
                    else lp (j + 1) (Q.+ (acc, Q.* (RatMat.sub (m, i, j), Vector.sub (col, j))))
                in
                  lp 0 Q.zero
                end)
            end

          val rootWsp : wsp = {
            weightW = lambdaW,
            weightX = x0,
            wDim = 1,
            offset = 0,
            eOps = Vector.tabulate (rk, fn _ => NONE),
            fIn = Vector.tabulate (rk, fn _ => NONE)
          }

          val initMap = avlInsert cmpIntInfVec (Leaf, lambdaW, rootWsp)

          fun buildLevels
                (prevLayer : wsp list,
                 wMap : (IntInf.int vector, wsp) avl,
                 allRev : wsp list,
                 totalDim : int) : ((IntInf.int vector, wsp) avl * wsp list * int) option =
            if List.null prevLayer then SOME (wMap, List.rev allRev, totalDim)
            else
              let
                (* Collect distinct candidate weights mu = mu' - alpha_i for mu' in prevLayer *)
                val candMap =
                  List.foldl (fn (ws, acc) =>
                    let
                      fun addI (i, a) =
                        if i >= rk then a
                        else
                          let
                            val muW = vecSubI (#weightW ws, Vector.sub (simpleRootW, i))
                            val muX = vecSubI (#weightX ws, Vector.sub (simpleRootX, i))
                            val prevList =
                              case avlFind cmpIntInfVec (a, muW) of
                                NONE => []
                              | SOME (_, lst) => lst
                          in
                            addI (i + 1, avlInsert cmpIntInfVec (a, muW, (muX, (i, ws) :: prevList)))
                          end
                    in
                      addI (0, acc)
                    end) Leaf prevLayer

                fun flattenAvl (Leaf, acc) = acc
                  | flattenAvl (Node (_, k, v, l, r), acc) =
                      flattenAvl (l, (k, v) :: flattenAvl (r, acc))
                val cands = flattenAvl (candMap, [])

                (* Process each candidate weight mu *)
                fun procCands ([], curMap, curLayer, curAll, curDim) =
                      buildLevels (List.rev curLayer, curMap, curAll, curDim)
                  | procCands ((muW, (muX, parentsRev)) :: rest, curMap, curLayer, curAll, curDim) =
                      let
                        val parents = List.rev parentsRev
                        (* Target spaces V_{mu + alpha_j} for j = 0..rk-1 *)
                        val targets = Vector.tabulate (rk, fn j =>
                          avlFind cmpIntInfVec (curMap, vecAddI (muW, Vector.sub (simpleRootW, j))))
                        val targetOffsets = Array.array (rk, 0)
                        val totalCols =
                          let
                            fun lp (j, off) =
                              if j >= rk then off
                              else
                                (Array.update (targetOffsets, j, off);
                                 case Vector.sub (targets, j) of
                                   NONE => lp (j + 1, off)
                                 | SOME tw => lp (j + 1, off + #wDim tw))
                          in
                            lp (0, 0)
                          end
                      in
                        if totalCols = 0 then
                          procCands (rest, curMap, curLayer, curAll, curDim)
                        else
                          let
                            (* Generators S_mu = { (i, pWsp, bIdx) } representing f_i * v_{bIdx} *)
                            val gens =
                              List.concat (List.map (fn (i, pWsp) =>
                                List.tabulate (#wDim pWsp, fn b => (i, pWsp, b))) parents)
                            val numGens = List.length gens
                            (* For each generator (i, pWsp, b), compute row vector E_mu(f_i * v_b) of length totalCols:
                               for each j, component in V_{mu + alpha_j} is e_j(f_i v_b)
                               = f_i(e_j v_b) + delta_{ij} * <weight(pWsp), alpha_i^v> * v_b *)
                            fun genImageRow (i : int, pWsp : wsp, b : int) : Q.t vector =
                              let
                                val out = Array.array (totalCols, Q.zero)
                                val pDim = #wDim pWsp
                                val unitB = Vector.tabulate (pDim, fn k => if k = b then Q.one else Q.zero)
                                fun fillJ j =
                                  if j >= rk then ()
                                  else
                                    (case Vector.sub (targets, j) of
                                       NONE => ()
                                     | SOME tWsp =>
                                         let
                                           val colOff = Array.sub (targetOffsets, j)
                                           (* Term 1: delta_{ij} * <weight(pWsp), alpha_i^v> * unitB *)
                                           val () =
                                             if i = j then
                                               let val c = Q.fromIntInf (Vector.sub (#weightW pWsp, i)) in
                                                 Array.update (out, colOff + b, Q.+ (Array.sub (out, colOff + b), c))
                                               end
                                             else ()
                                           (* Term 2: f_i(e_j(unitB)) *)
                                           val () =
                                             case Vector.sub (#eOps pWsp, j) of
                                               NONE => ()
                                             | SOME ejMat =>
                                                 let
                                                   val ejB = ratColVecMul (ejMat, unitB)
                                                   (* ejB lives in V_{weight(pWsp) + alpha_j} = V_{mu + alpha_i + alpha_j};
                                                      apply f_i into tWsp = V_{mu + alpha_j}! *)
                                                 in
                                                   case Vector.sub (#fIn tWsp, i) of
                                                     NONE => ()
                                                   | SOME fiMat =>
                                                       let val fiEjB = ratColVecMul (fiMat, ejB) in
                                                         Vector.appi (fn (k, v) =>
                                                           Array.update (out, colOff + k, Q.+ (Array.sub (out, colOff + k), v))) fiEjB
                                                       end
                                                 end
                                         in
                                           ()
                                         end;
                                     fillJ (j + 1))
                                val () = fillJ 0
                              in
                                Array.vector out
                              end

                            val rowsVec = Vector.fromList (List.map genImageRow gens)
                            val mMat = RatMat.fromRows rowsVec
                            val {echelon, rank = muDim, pivots, ...} = RatMat.echelonForm mMat
                            val _ = pivots
                          in
                            if muDim = 0 then
                              procCands (rest, curMap, curLayer, curAll, curDim)
                            else if curDim + muDim > maxDim then
                              NONE
                            else
                              let
                                (* Basis of V_mu is the muDim nonzero rows of echelon!
                                   Since rows of mMat are images in im(E_mu), solving X * basisMat = mMat
                                   expresses every generator f_i * v_b in this basis!
                                   Even simpler: echelon has pivot columns piv[0..muDim-1] with 1 at (k, piv[k]) and 0 elsewhere
                                   in that column, so the coordinates of ANY row r of mMat in the echelon basis are
                                   LITERALLY [r[piv[0]], r[piv[1]], ..., r[piv[muDim-1]]]!! *)
                                val basisRows = Vector.tabulate (muDim, fn k => Vector.sub (RatMat.toRows echelon, k))
                                (* Extract e_j : V_mu -> V_{mu + alpha_j} (dim(tWsp) x muDim):
                                   column k is the slice of basisRows[k] for target j! *)
                                val eOpsVec =
                                  Vector.tabulate (rk, fn j =>
                                    case Vector.sub (targets, j) of
                                      NONE => NONE
                                    | SOME tWsp =>
                                        let
                                          val colOff = Array.sub (targetOffsets, j)
                                          val tDim = #wDim tWsp
                                        in
                                          SOME (RatMat.fromRows (Vector.tabulate (tDim, fn row =>
                                            Vector.tabulate (muDim, fn col =>
                                              Vector.sub (Vector.sub (basisRows, col), colOff + row)))))
                                        end)
                                (* Extract f_i : V_{mu + alpha_i} -> V_mu (muDim x pDim):
                                   for generator (i, pWsp, b) at index gIdx, its image in basisRows has
                                   coordinate k = rowsVec[gIdx][pivots[k]]! *)
                                val fArr = Array.array (rk, NONE : RatMat.t option)
                                fun fillF ([], _) = ()
                                  | fillF ((i, pWsp) :: ps, gOff) =
                                      let
                                        val pDim = #wDim pWsp
                                        val matF =
                                          RatMat.fromRows (Vector.tabulate (muDim, fn row =>
                                            let val pivCol = Vector.sub (pivots, row) in
                                              Vector.tabulate (pDim, fn col =>
                                                Vector.sub (Vector.sub (rowsVec, gOff + col), pivCol))
                                            end))
                                      in
                                        Array.update (fArr, i, SOME matF);
                                        fillF (ps, gOff + pDim)
                                      end
                                val () = fillF (parents, 0)
                                val _ = numGens
                                val newWsp : wsp = {
                                  weightW = muW,
                                  weightX = muX,
                                  wDim = muDim,
                                  offset = curDim,
                                  eOps = eOpsVec,
                                  fIn = Array.vector fArr
                                }
                              in
                                procCands (rest,
                                  avlInsert cmpIntInfVec (curMap, muW, newWsp),
                                  newWsp :: curLayer,
                                  newWsp :: curAll,
                                  curDim + muDim)
                              end
                          end
                      end
              in
                procCands (cands, wMap, [], allRev, totalDim)
              end
        in
          case buildLevels ([rootWsp], initMap, [rootWsp], 1) of
            NONE =>
              E.Undetermined {
                reason = "highest-weight module dimension exceeded budget " ^ Int.toString maxDim,
                partial = maxDim
              }
          | SOME (wMap, allWsps, totalDim) =>
              let
                (* Step 2: Assemble global rational simple generator matrices E_i, F_i (totalDim x totalDim, column action) *)
                fun buildGlobalSimple (isE : bool) : RatMat.t vector =
                  Vector.tabulate (rk, fn i =>
                    let
                      val arr = Array.tabulate (totalDim, fn _ => Array.array (totalDim, Q.zero))
                      val () =
                        List.app (fn ws =>
                          let
                            val myOff = #offset ws
                          in
                            if isE then
                              case Vector.sub (#eOps ws, i) of
                                NONE => ()
                              | SOME mat =>
                                  let
                                    val dstWsp = valOf (avlFind cmpIntInfVec (wMap, vecAddI (#weightW ws, Vector.sub (simpleRootW, i))))
                                    val dstOff = #offset dstWsp
                                    val mr = RatMat.rows mat
                                    val mc = RatMat.cols mat
                                    fun lpR r =
                                      if r >= mr then ()
                                      else
                                        let fun lpC c =
                                              if c >= mc then ()
                                              else (Array.update (Array.sub (arr, dstOff + r), myOff + c, RatMat.sub (mat, r, c)); lpC (c + 1))
                                        in lpC 0; lpR (r + 1) end
                                  in
                                    lpR 0
                                  end
                            else
                              case Vector.sub (#fIn ws, i) of
                                NONE => ()
                              | SOME mat =>
                                  let
                                    val srcWsp = valOf (avlFind cmpIntInfVec (wMap, vecAddI (#weightW ws, Vector.sub (simpleRootW, i))))
                                    val srcOff = #offset srcWsp
                                    val mr = RatMat.rows mat
                                    val mc = RatMat.cols mat
                                    fun lpR r =
                                      if r >= mr then ()
                                      else
                                        let fun lpC c =
                                              if c >= mc then ()
                                              else (Array.update (Array.sub (arr, myOff + r), srcOff + c, RatMat.sub (mat, r, c)); lpC (c + 1))
                                        in lpC 0; lpR (r + 1) end
                                  in
                                    lpR 0
                                  end
                          end) allWsps
                    in
                      RatMat.fromRows (Vector.tabulate (totalDim, fn r => Array.vector (Array.sub (arr, r))))
                    end)

                val eSimpleQ = buildGlobalSimple true
                val fSimpleQ = buildGlobalSimple false

                (* Step 3: Compute Kostant admissible Z-lattice basis L_mu inside each weight space V_mu!
                   Processed in order of increasing depth (allWsps is already in increasing depth order!).
                   L_{lambda} = Z * e_0.
                   L_mu = sum_{i, k>=1} (f_i^k / k!) (L_{mu + k*alpha_i}). *)
                val latticeBases : (IntInf.int vector, RatMat.t) avl =
                  let
                    (* For each ws, basis matrix has rows = Z-basis vectors in local coords of V_mu (wDim x wDim). *)
                    fun applyFChain (i : int, startW : IntInf.int vector, k : int, v : Q.t vector) : Q.t vector option =
                      let
                        fun step (s, curW, curV) =
                          if s > k then SOME curV
                          else
                            let val nxtW = vecSubI (curW, Vector.sub (simpleRootW, i)) in
                              case avlFind cmpIntInfVec (wMap, nxtW) of
                                NONE => NONE
                              | SOME nxtWsp =>
                                  (case Vector.sub (#fIn nxtWsp, i) of
                                     NONE => NONE
                                   | SOME fiMat =>
                                       let
                                         val scaled = Vector.map (fn x => Q./ (x, Q.fromInt s)) (ratColVecMul (fiMat, curV))
                                       in
                                         step (s + 1, nxtW, scaled)
                                       end)
                            end
                      in
                        step (1, startW, v)
                      end

                    fun buildLat ([], latMap) = latMap
                      | buildLat (ws :: rest, latMap) =
                          if #weightW ws = lambdaW then
                            buildLat (rest, avlInsert cmpIntInfVec (latMap, lambdaW, RatMat.identity 1))
                          else
                            let
                              val muW = #weightW ws
                              val m = #wDim ws
                              fun collectI (i, acc) =
                                if i >= rk then acc
                                else
                                  let
                                    fun collectK (k, curSrcW, accK) =
                                      case avlFind cmpIntInfVec (latMap, curSrcW) of
                                        NONE => accK
                                      | SOME srcLat =>
                                          let
                                            val srcRows = RatMat.toRows srcLat
                                            val acc' =
                                              Vector.foldl (fn (rv, a) =>
                                                case applyFChain (i, curSrcW, k, rv) of
                                                  NONE => a
                                                | SOME img =>
                                                    if Vector.all Q.isZero img then a
                                                    else img :: a) accK srcRows
                                          in
                                            collectK (k + 1, vecAddI (curSrcW, Vector.sub (simpleRootW, i)), acc')
                                          end
                                  in
                                    collectI (i + 1, collectK (1, vecAddI (muW, Vector.sub (simpleRootW, i)), acc))
                                  end
                              val genRows = collectI (0, [])
                              val genMatQ = RatMat.fromRows (Vector.fromList genRows)
                              val (genMatZ, denom) = RatMat.clearDenom genMatQ
                              val hnfZ = IntMat.hnf genMatZ
                              (* Take the first m nonzero rows of hnfZ divided by denom *)
                              val invDen = Q.make (z1, denom)
                              val zBasisQ =
                                RatMat.fromRows (Vector.tabulate (m, fn row =>
                                  Vector.tabulate (m, fn col =>
                                    Q.* (Q.fromIntInf (IntMat.sub (hnfZ, row, col)), invDen))))
                            in
                              buildLat (rest, avlInsert cmpIntInfVec (latMap, muW, zBasisQ))
                            end
                  in
                    buildLat (allWsps, Leaf)
                  end

                (* Global change-of-basis matrix P (block diagonal, columns = Z-basis vectors expressed in Q-basis):
                   If v_Q = P * v_Z, then A_Z = P^-1 * A_Q * P! *)
                val pBlocks =
                  List.map (fn ws =>
                    RatMat.transpose (valOf (avlFind cmpIntInfVec (latticeBases, #weightW ws)))) allWsps
                val pMat = RatMat.directSum pBlocks
                val pInv = valOf (RatMat.invOpt pMat)
                fun toZBasisInt (mQ : RatMat.t) : IntMat.t =
                  let val conj = RatMat.mul (RatMat.mul (pInv, mQ), pMat) in
                    case ratMatToIntOpt conj of
                      SOME mZ => mZ
                    | NONE => E.raiseError (E.Domain, "GroupOfLieType", "non-integral operator on Kostant Z-lattice")
                  end

                val eSimpleZ = Vector.map toZBasisInt eSimpleQ
                val fSimpleZ = Vector.map toZBasisInt fSimpleQ

                (* Step 4: Construct all positive root matrices E_alpha (0..N-1) on Z-basis via extraspecial pairs *)
                val extras = RootSys.extraspecialPairs rs
                val ePosArr = Array.array (nPos, IntMat.identity 0)
                val () =
                  let
                    fun initS i =
                      if i >= rk then ()
                      else (Array.update (ePosArr, i, Vector.sub (eSimpleZ, i)); initS (i + 1))
                    val () = initS 0
                    fun fillRest k =
                      if k >= nPos then ()
                      else
                        let
                          val (i, j) = Vector.sub (extras, k - rk)
                          val ei = Array.sub (ePosArr, i)
                          val ej = Array.sub (ePosArr, j)
                          val bracket = IntMat.subMat (IntMat.mul (ei, ej), IntMat.mul (ej, ei))
                          val nIJ = RootSys.lieConstantN (rs, i, j)
                          val ek =
                            IntMat.tabulate (totalDim, totalDim, fn (row, col) =>
                              let val (q, rem) = IntInf.quotRem (IntMat.sub (bracket, row, col), nIJ) in
                                if rem <> z0 then
                                  E.raiseError (E.Domain, "GroupOfLieType", "non-integral root operator on Kostant lattice")
                                else q
                              end)
                        in
                          Array.update (ePosArr, k, ek);
                          fillRest (k + 1)
                        end
                  in
                    fillRest rk
                  end

                val posDivInt = Vector.tabulate (nPos, fn k => computeDividedPowersInt (Array.sub (ePosArr, k)))
                val weylInt =
                  Vector.tabulate (rk, fn s =>
                    let
                      val expE = expIntDivPows (totalDim, Vector.sub (posDivInt, s), false)
                      val fDiv = computeDividedPowersInt (Vector.sub (fSimpleZ, s))
                      val expNegF = expIntDivPows (totalDim, fDiv, true)
                    in
                      IntMat.mul (IntMat.mul (expE, expNegF), expE)
                    end)
                val weightsX =
                  Vector.fromList (List.concat (List.map (fn ws =>
                    List.tabulate (#wDim ws, fn _ => #weightX ws)) allWsps))
              in
                E.Decided {
                  dim = totalDim,
                  weightsX = weightsX,
                  posDivInt = posDivInt,
                  weylInt = weylInt
                }
              end
        end
    end

  fun highestWeightRepresentation (bdg : budget) (g : 'k t, lambda : IntInf.int vector)
      : (('k elt, 'k) grp_rep, int) E.decision =
    let
      val rd = #rd g
      val rk = #rank g
      val d = #dim g
      val len = Vector.length lambda
      val () =
        if len <> rk andalso not (d > rk andalso len = d) then
          E.raiseError (E.DimensionMismatch, "GroupOfLieType.highestWeightRepresentation",
            "highest weight vector length does not match rank or dimension")
        else ()
      val (lambdaW, x0) =
        if len = d andalso d > rk then
          let
            val b = RootDatum.simpleCoroots rd
            val w =
              Vector.tabulate (rk, fn i =>
                let
                  fun lp j acc =
                    if j >= d then acc
                    else lp (j + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (lambda, j), IntMat.sub (b, i, j))))
                in
                  lp 0 z0
                end)
          in
            (w, lambda)
          end
        else
          case liftWeightToX (rd, lambda) of
            SOME x => (lambda, x)
          | NONE =>
              E.raiseError (E.Domain, "GroupOfLieType.highestWeightRepresentation",
                "weight does not lie in character lattice X of root datum")
      val () =
        if Vector.exists (fn v => IntInf.< (v, z0)) lambdaW then
          E.raiseError (E.Domain, "GroupOfLieType.highestWeightRepresentation",
            "weight must be dominant integral (all fundamental coordinates >= 0)")
        else ()
    in
      if rk = 0 then
        let
          val repData : 'k chevalley_rep_data = {
            dim = 1,
            weightsX = Vector.fromList [x0],
            posDivPows = Vector.fromList [],
            weylMats = Vector.fromList []
          }
        in
          E.Decided (buildGrpRepFromData (bdg, g, repData))
        end
      else
        case buildHighestWeightIntData (bdg, g, lambdaW, x0) of
          E.Undetermined u => E.Undetermined u
        | E.Decided {dim, weightsX, posDivInt, weylInt} =>
            let
              val r = #ring (#field g)
              val repData : 'k chevalley_rep_data = {
                dim = dim,
                weightsX = weightsX,
                posDivPows = Vector.map (List.map (fn m => intMatToK (r, m))) posDivInt,
                weylMats = Vector.map (fn m => intMatToK (r, m)) weylInt
              }
            in
              E.Decided (buildGrpRepFromData (bdg, g, repData))
            end
    end

  fun standardRepresentation (bdg : budget) (g : 'k t) : ('k elt, 'k) grp_rep =
    let
      val rd = #rd g
      val rk = #rank g
      val d = #dim g
    in
      if rk = 0 then
        if d = 0 then GrpRep.trivial (groupCtx bdg g, #field g, generators g)
        else
          let
            val weightsX = Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0))
            val repData : 'k chevalley_rep_data = {
              dim = d,
              weightsX = weightsX,
              posDivPows = Vector.fromList [],
              weylMats = Vector.fromList []
            }
          in
            buildGrpRepFromData (bdg, g, repData)
          end
      else
        let
          val adjDim = zi (2 * #numPos g + d)
          (* Search fundamental weights omega_i that lie in character lattice X for minimal dimension < adjDim *)
          fun findBestFund (i, bestOpt) =
            if i >= rk then bestOpt
            else
              let val wi = Vector.tabulate (rk, fn j => if j = i then z1 else z0) in
                case liftWeightToX (rd, wi) of
                  NONE => findBestFund (i + 1, bestOpt)
                | SOME x0 =>
                    let val wDim = weylDimension (rd, wi) in
                      if IntInf.>= (wDim, adjDim) then findBestFund (i + 1, bestOpt)
                      else
                        case bestOpt of
                          NONE => findBestFund (i + 1, SOME (wDim, wi, x0))
                        | SOME (bestD, _, _) =>
                            if IntInf.< (wDim, bestD) then findBestFund (i + 1, SOME (wDim, wi, x0))
                            else findBestFund (i + 1, bestOpt)
                    end
              end
          (* If reducible (multiple simple components), build direct sum of per-component minimal reps or adjoint *)
          val isIrred = RootDatum.isIrreducible rd
        in
          if not isIrred then
            adjointRepresentation bdg g
          else
            case findBestFund (0, NONE) of
              NONE => adjointRepresentation bdg g
            | SOME (_, bestW, bestX) =>
                (case buildHighestWeightIntData (bdg, g, bestW, bestX) of
                   E.Undetermined {reason, ...} =>
                     E.raiseError (E.Budget, "GroupOfLieType.standardRepresentation", reason)
                 | E.Decided {dim, weightsX, posDivInt, weylInt} =>
                     let
                       val r = #ring (#field g)
                       val repData : 'k chevalley_rep_data = {
                         dim = dim,
                         weightsX = weightsX,
                         posDivPows = Vector.map (List.map (fn m => intMatToK (r, m))) posDivInt,
                         weylMats = Vector.map (fn m => intMatToK (r, m)) weylInt
                       }
                     in
                       buildGrpRepFromData (bdg, g, repData)
                     end)
        end
    end

  (* ---- Morphisms: algebraicHom, frobeniusMap, graphAutomorphism ---- *)

  fun compatibleRootData (rd1 : RootDatum.t, rd2 : RootDatum.t) : bool =
    RootDatum.rank rd1 = RootDatum.rank rd2
    andalso RootDatum.dimension rd1 = RootDatum.dimension rd2
    andalso RootDatum.isReduced rd1 = RootDatum.isReduced rd2
    andalso RootDatum.simpleRoots rd1 = RootDatum.simpleRoots rd2
    andalso RootDatum.simpleCoroots rd1 = RootDatum.simpleCoroots rd2
    andalso RootDatum.twistSpec rd1 = RootDatum.twistSpec rd2

  fun algebraicHom (src : 'k t, dst : 'l t, fieldHom : 'k -> 'l) : ('k elt, 'l elt) MM.hom =
    let
      val () =
        if not (compatibleRootData (#rd src, #rd dst)) then
          E.raiseError (E.Domain, "GroupOfLieType.algebraicHom",
            "source and destination groups have incompatible root data")
        else ()
      val rDst = #ring (#field dst)
      val isZDst = #isZero rDst
      fun applyFn ({u1, h, w, u2} : 'k elt) : 'l elt =
        let
          fun mapU xs =
            List.mapPartial (fn {rootIdx, param} =>
              let val p' = fieldHom param in
                if isZDst p' then NONE else SOME {rootIdx = rootIdx, param = p'}
              end) xs
          val h' = Vector.map fieldHom h
          val () =
            if Vector.exists isZDst h' then
              E.raiseError (E.Domain, "GroupOfLieType.algebraicHom",
                "field homomorphism mapped nonzero torus coordinate to zero")
            else ()
          val img : 'l elt = {u1 = mapU u1, h = h', w = w, u2 = mapU u2}
          val () =
            if not (isFixedByTwist (dst, img)) then
              E.raiseError (E.Domain, "GroupOfLieType.algebraicHom",
                "field homomorphism does not commute with twist automorphism")
            else ()
        in
          img
        end
      val srcName = "G(" ^ Cartan.formatName (RootDatum.cartanName (#rd src)) ^ ", " ^ #name (#ring (#field src)) ^ ")"
      val dstName = "G(" ^ Cartan.formatName (RootDatum.cartanName (#rd dst)) ^ ", " ^ #name rDst ^ ")"
    in
      MM.makeHom {
        kind = MM.GroupHom,
        map = MM.totalMap {
          domainName = srcName,
          codomainName = dstName,
          apply = applyFn,
          preimageOpt = NONE
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
    end

  fun frobeniusMap (g : 'k t, fieldAuto : 'k -> 'k) : ('k elt, 'k elt) MM.hom =
    algebraicHom (g, g, fieldAuto)

  fun graphAutomorphism (g : 'k t, perm : Perm.t) : ('k elt, 'k elt) MM.hom =
    let
      val rd = #rd g
      val rs = #rs g
      val rk = #rank g
      val () =
        if Perm.degree perm <> rk then
          E.raiseError (E.Domain, "GroupOfLieType.graphAutomorphism",
            "permutation degree does not match rank")
        else ()
      val cmat = RootDatum.cartanMatrix rd
      val isOrd = (rk = 0) orelse isCartanPreserved (cmat, perm)
      val () =
        if not isOrd then
          E.raiseError (E.Domain, "GroupOfLieType.graphAutomorphism",
            "permutation is not a diagram automorphism of the Cartan matrix")
        else ()
      val () =
        case #twistOpt g of
          NONE => ()
        | SOME td =>
            if Perm.compose (perm, #simplePerm td) <> Perm.compose (#simplePerm td, perm) then
              E.raiseError (E.Domain, "GroupOfLieType.graphAutomorphism",
                "diagram automorphism does not commute with group twist")
            else ()
      val rootPerm = computeRootPerm (rs, perm, false, 0)
      val rootSigns = computeTwistSigns (rs, rootPerm, false, 0)
      val torusMat = computeTorusTwistMatrix ("GroupOfLieType.graphAutomorphism", rd, perm, false, 0)
      val invPerm = Perm.inv perm
      val invRootPerm = computeRootPerm (rs, invPerm, false, 0)
      val invRootSigns = computeTwistSigns (rs, invRootPerm, false, 0)
      val invTorusMat = computeTorusTwistMatrix ("GroupOfLieType.graphAutomorphism", rd, invPerm, false, 0)
      val wGrp = #weyl g

      fun applyPermData (p, rP, rS, tM) ({u1, h, w, u2} : 'k elt) : 'k elt =
        let
          fun mapU xs =
            collectUnip (g,
              List.map (fn {rootIdx, param} =>
                {rootIdx = Vector.sub (rP, rootIdx),
                 param = scaleBySign (g, Vector.sub (rS, rootIdx), param)}) xs)
          val w' = CoxeterGroup.reducedWord (wGrp,
            CoxeterGroup.fromWord (wGrp, Vector.map (fn i => Perm.apply (p, i)) w))
          val h' = applyTorusMatrix (g, tM, h)
        in
          {u1 = mapU u1, h = h', w = w', u2 = mapU u2}
        end

      val fwd = applyPermData (perm, rootPerm, rootSigns, torusMat)
      val bwd = applyPermData (invPerm, invRootPerm, invRootSigns, invTorusMat)
      val gName = "G(" ^ Cartan.formatName (RootDatum.cartanName rd) ^ ", " ^ #name (#ring (#field g)) ^ ")"
    in
      MM.makeHom {
        kind = MM.GroupHom,
        map = MM.totalMap {
          domainName = gName,
          codomainName = gName,
          apply = fwd,
          preimageOpt = SOME (fn y => SOME (bwd y))
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [identity g],
        imageGensOpt = NONE
      }
    end
end
