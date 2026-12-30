(* Quantized universal enveloping algebras `U_q(g)` (`H112`) over `Q(q)` using
   de Graaf's and Lusztig's algorithms: exact `Q(q)` quantum integers/binomials,
   suffix-induced Levendorskii-Soibelman PBW multiplication via Kashiwara-Lusztig
   skew-derivations `r_q`/`r'_q`, Lusztig braid group automorphisms `T_i` and
   `T_i^-1`, bar involution, Lusztig canonical bases of `U_q^-(g)`, exact
   finite-dimensional irreducible type-1 highest-weight representations `V_q(lambda)`
   over `Q(q)`, Kashiwara crystal basis graphs `B(lambda)` at `q = 0`, and
   factorized universal quantum `R`-matrices with Yang-Baxter verification.

   100% pure SML '97 with zero `ref` caches.

   Implements: QUANTUM_GRP where type root_datum = RootDatum.t *)
structure QuantumGrp :> QUANTUM_GRP where type root_datum = RootDatum.t =
struct
  structure E = MathError
  structure Q = Rational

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
  type q_scalar = Q.t RatFunc.rfrac
  type laurent_poly = (int * IntInf.int) list

  type pbw_gen = {
    rootIdx : int,
    power : int,
    isPositive : bool
  }

  type toral_part = {
    kExps : IntInf.int vector,
    binomials : (int * int * int) list
  }

  type pbw_mono = {
    fPart : pbw_gen list,
    kPart : toral_part,
    ePart : pbw_gen list
  }

  type elt = (q_scalar * pbw_mono) list

  type canonical_elt = {
    monomial : pbw_gen list,
    element : elt,
    weight : IntInf.int vector
  }

  type q_rep = {
    highestWeight : IntInf.int vector,
    dim : int,
    weights : IntInf.int vector vector,
    eMatrices : q_scalar MatCtx.mat vector,
    fMatrices : q_scalar MatCtx.mat vector,
    kMatrices : q_scalar MatCtx.mat vector
  }

  type crystal_node = {
    id : int,
    weight : IntInf.int vector,
    pbwLabel : pbw_gen list,
    eEdges : (int * int) list,
    fEdges : (int * int) list
  }

  type crystal_graph = {
    highestWeight : IntInf.int vector,
    nodes : crystal_node vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  (* ---- Pure functional AVL ordered map (zero mutable refs) ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlH Leaf = 0
    | avlH (Node (h, _, _, _, _)) = h

  fun avlMk (k, v, l, r) =
    let val hl = avlH l val hr = avlH r
    in Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun avlRotL (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        avlMk (rk, rv, avlMk (k, v, l, rl), rr)
    | avlRotL tr = tr

  fun avlRotR (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        avlMk (lk, lv, ll, avlMk (k, v, lr, r))
    | avlRotR tr = tr

  fun avlBal (k, v, l, r) =
    let val d = avlH l - avlH r
    in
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

  (* ---- Exact Q(q) quantum scalar arithmetic ---- *)

  val qFieldCtx : q_scalar RingCtx.field_ctx = RatFunc.fieldCtx RingCtx.ratFieldCtx
  val qRing : q_scalar RingCtx.ring_ctx = #ring qFieldCtx
  val qZero : q_scalar = #zero qRing
  val qOne : q_scalar = #one qRing
  val qAdd : q_scalar * q_scalar -> q_scalar = #add qRing
  val qSub : q_scalar * q_scalar -> q_scalar = #sub qRing
  val qNeg : q_scalar -> q_scalar = #neg qRing
  val qMul : q_scalar * q_scalar -> q_scalar = #mul qRing
  val qInv : q_scalar -> q_scalar = #inv qFieldCtx
  val qDiv : q_scalar * q_scalar -> q_scalar = #divF qFieldCtx
  val qIsZero : q_scalar -> bool = #isZero qRing
  val qEqual : q_scalar * q_scalar -> bool = #equal qRing

  fun mkMonomialPoly (deg : int, c : Q.t) : Q.t PolyCtx.poly =
    if Q.isZero c then Vector.fromList []
    else Vector.tabulate (deg + 1, fn i => if i = deg then c else Q.zero)

  val onePoly : Q.t PolyCtx.poly = Vector.fromList [Q.one]
  val qVar : q_scalar = RatFunc.make RingCtx.ratFieldCtx (Vector.fromList [Q.zero, Q.one], onePoly)

  fun qPow (e : int) : q_scalar =
    if e = 0 then qOne
    else if e > 0 then RatFunc.make RingCtx.ratFieldCtx (mkMonomialPoly (e, Q.one), onePoly)
    else RatFunc.make RingCtx.ratFieldCtx (onePoly, mkMonomialPoly (~e, Q.one))

  fun qFromInt (n : int) : q_scalar = #fromInt qRing (zi n)
  fun qFromIntInf (n : IntInf.int) : q_scalar = #fromInt qRing n

  fun qDiff (d : int) : q_scalar = qSub (qPow d, qPow (~d))

  fun qInteger (n : int, d : int) : q_scalar =
    if d <= 0 then
      E.raiseError (E.Domain, "QuantumGrp.qInteger", "root length d must be > 0")
    else if n = 0 then qZero
    else if n < 0 then qNeg (qInteger (~n, d))
    else
      let
        (* [n]_{q^d} = (sum_{k=0}^{n-1} q^{2*d*k}) / q^{d*(n-1)} *)
        val topDeg = 2 * d * (n - 1)
        val num = Vector.tabulate (topDeg + 1, fn deg =>
          if deg mod (2 * d) = 0 then Q.one else Q.zero)
        val den = mkMonomialPoly (d * (n - 1), Q.one)
      in
        RatFunc.make RingCtx.ratFieldCtx (num, den)
      end

  fun qFactorial (n : int, d : int) : q_scalar =
    if d <= 0 orelse n < 0 then
      E.raiseError (E.Domain, "QuantumGrp.qFactorial", "requires n >= 0 and d > 0")
    else
      let
        fun lp (k, acc) =
          if k > n then acc
          else lp (k + 1, qMul (acc, qInteger (k, d)))
      in
        lp (1, qOne)
      end

  fun qBinomial (n : int, k : int, d : int) : q_scalar =
    if d <= 0 then
      E.raiseError (E.Domain, "QuantumGrp.qBinomial", "root length d must be > 0")
    else if k < 0 then qZero
    else if n >= 0 andalso k > n then qZero
    else if k = 0 orelse (n >= 0 andalso k = n) then qOne
    else
      let
        val m = if n >= 0 then Int.min (k, n - k) else k
        fun lp (j, numAcc, denAcc) =
          if j >= m then qDiv (numAcc, denAcc)
          else lp (j + 1, qMul (numAcc, qInteger (n - j, d)), qMul (denAcc, qInteger (j + 1, d)))
      in
        lp (0, qOne, qOne)
      end

  (* Bar involution on Q(q): f(q) |-> f(q^-1) *)
  fun barScalar (f : q_scalar) : q_scalar =
    if qIsZero f then qZero
    else
      let
        val num = RatFunc.numerator f
        val den = RatFunc.denominator f
        val pn = Vector.length num - 1
        val pd = Vector.length den - 1
        fun revPoly p =
          let val len = Vector.length p
          in Vector.tabulate (len, fn i => Vector.sub (p, len - 1 - i))
          end
        fun shiftPoly (p, sh) =
          if sh <= 0 then p
          else Vector.tabulate (Vector.length p + sh, fn i =>
            if i < sh then Q.zero else Vector.sub (p, i - sh))
        val nr = revPoly num
        val dr = revPoly den
      in
        if pd >= pn then
          RatFunc.make RingCtx.ratFieldCtx (shiftPoly (nr, pd - pn), dr)
        else
          RatFunc.make RingCtx.ratFieldCtx (nr, shiftPoly (dr, pn - pd))
      end

  (* Convert a Laurent polynomial in Z[q, q^-1] stored as q_scalar into ascending (exp, coeff) pairs. *)
  fun scalarToLaurentOpt (f : q_scalar) : laurent_poly option =
    if qIsZero f then SOME []
    else
      let
        val num = RatFunc.numerator f
        val den = RatFunc.denominator f
        val dLen = Vector.length den
        val dDeg = dLen - 1
        fun isMonomialDen i =
          if i >= dDeg then Vector.sub (den, dDeg) = Q.one
          else Q.isZero (Vector.sub (den, i)) andalso isMonomialDen (i + 1)
      in
        if not (isMonomialDen 0) then NONE
        else
          let
            val nLen = Vector.length num
            fun collect (i, acc) =
              if i >= nLen then SOME (List.rev acc)
              else
                let val c = Vector.sub (num, i)
                in
                  if Q.isZero c then collect (i + 1, acc)
                  else if Q.isInt c then collect (i + 1, (i - dDeg, Q.num c) :: acc)
                  else NONE
                end
          in
            collect (0, [])
          end
      end

  fun laurentToScalar (lp : laurent_poly) : q_scalar =
    List.foldl (fn ((e, c), acc) => qAdd (acc, qMul (qFromIntInf c, qPow e))) qZero lp

  fun positivePartLaurent (lp : laurent_poly) : laurent_poly =
    List.filter (fn (e, c) => e > 0 andalso c <> z0) lp

  (* Evaluate q_scalar at q = 0 (regular iff denominator(0) <> 0). *)
  fun evalAtZeroOpt (f : q_scalar) : Q.t option =
    if qIsZero f then SOME Q.zero
    else
      let
        val num = RatFunc.numerator f
        val den = RatFunc.denominator f
        val d0 = Vector.sub (den, 0)
      in
        if Q.isZero d0 then NONE
        else SOME (Q./ (Vector.sub (num, 0), d0))
      end

  (* ---- Internal pure unipotent monomial representation (for U_q^-(g) and U_q^+(g)) ---- *)

  (* Strictly ascending (rootIdx, power >= 1) list *)
  type u_mono = (int * int) list
  type u_elt = (q_scalar * u_mono) list

  fun cmpUMono (a : u_mono, b : u_mono) : order =
    case (a, b) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | ((i1, p1) :: t1, (i2, p2) :: t2) =>
        case Int.compare (i1, i2) of
          EQUAL =>
            (case Int.compare (p1, p2) of
               EQUAL => cmpUMono (t1, t2)
             | ord => ord)
        | ord => ord

  val uZero : u_elt = []
  val uOne : u_elt = [(qOne, [])]
  fun uGen (idx : int, p : int) : u_elt = if p <= 0 then uOne else [(qOne, [(idx, p)])]

  fun uAdd (xs : u_elt, ys : u_elt) : u_elt =
    case (xs, ys) of
      ([], _) => ys
    | (_, []) => xs
    | ((c1, m1) :: t1, (c2, m2) :: t2) =>
        case cmpUMono (m1, m2) of
          LESS => (c1, m1) :: uAdd (t1, ys)
        | GREATER => (c2, m2) :: uAdd (xs, t2)
        | EQUAL =>
            let val s = qAdd (c1, c2)
            in if qIsZero s then uAdd (t1, t2) else (s, m1) :: uAdd (t1, t2)
            end

  fun uSub (xs : u_elt, ys : u_elt) : u_elt =
    uAdd (xs, List.map (fn (c, m) => (qNeg c, m)) ys)

  fun uScale (c : q_scalar, xs : u_elt) : u_elt =
    if qIsZero c then []
    else if qEqual (c, qOne) then xs
    else List.map (fn (a, m) => (qMul (c, a), m)) xs

  fun uShift (delta : int, xs : u_elt) : u_elt =
    List.map (fn (c, m) => (c, List.map (fn (i, p) => (i + delta, p)) m)) xs

  fun uBarCoeffs (xs : u_elt) : u_elt =
    List.map (fn (c, m) => (barScalar c, m)) xs

  fun uReverseMap (nRoots : int, xs : u_elt) : u_elt =
    let
      fun mapMono m = List.rev (List.map (fn (i, p) => (nRoots - 1 - i, p)) m)
      val mapped = List.map (fn (c, m) => (c, mapMono m)) xs
    in
      List.foldl (fn (term, acc) => uAdd (acc, [term])) [] mapped
    end

  fun cmpIntVec (u : IntInf.int vector, v : IntInf.int vector) : order =
    let
      val n = Vector.length u
      val m = Vector.length v
    in
      case Int.compare (n, m) of
        EQUAL =>
          let
            fun lp i =
              if i >= n then EQUAL
              else
                case IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun vecAdd (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecSub (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecHeight (v : IntInf.int vector) : IntInf.int =
    Vector.foldl IntInf.+ z0 v

  fun vecIsZero (v : IntInf.int vector) : bool =
    let
      val n = Vector.length v
      fun lp i = if i >= n then true else Vector.sub (v, i) = z0 andalso lp (i + 1)
    in
      lp 0
    end

  (* ---- Unipotent subalgebra multiplication given commutation table comm[j][i] = X_j * X_i (j > i) ---- *)

  fun uMulGenRight
        (rootLens : int vector,
         commTbl : u_elt vector vector,
         x : u_elt,
         idx : int,
         pow : int) : u_elt =
    if pow <= 0 orelse List.null x then x
    else
      let
        (* Multiply sorted monomial m on the right by single generator X_idx (power 1) *)
        fun monoMulSingle (m : u_mono, jIdx : int) : u_elt =
          case m of
            [] => [(qOne, [(jIdx, 1)])]
          | [(i, p)] =>
              if i < jIdx then [(qOne, [(i, p), (jIdx, 1)])]
              else if i = jIdx then [(qInteger (p + 1, Vector.sub (rootLens, i)), [(i, p + 1)])]
              else genLeftMono (i, p, [(jIdx, 1)])
          | (i, p) :: rest =>
              let val sub = monoMulSingle (rest, jIdx)
              in mulHeadGen (i, p, sub)
              end

        (* Multiply X_i^{(p)} on the LEFT of a sorted u_elt! *)
        and mulHeadGen (i : int, p : int, rhs : u_elt) : u_elt =
          List.foldl (fn ((c, m), acc) => uAdd (acc, uScale (c, genLeftMono (i, p, m)))) [] rhs

        and genLeftMono (i : int, p : int, m : u_mono) : u_elt =
          if p <= 0 then [(qOne, m)]
          else
            case m of
              [] => [(qOne, [(i, p)])]
            | (j, q) :: rest =>
                if i < j then [(qOne, (i, p) :: m)]
                else if i = j then
                  let val binom = qBinomial (p + q, p, Vector.sub (rootLens, i))
                  in [(binom, (i, p + q) :: rest)]
                  end
                else
                  (* i > j: X_i^{(p)} * X_j^{(q)} * rest!
                     Peel one X_i from right of X_i^{(p)} and one X_j from left of X_j^{(q)}! *)
                  let
                    val dI = Vector.sub (rootLens, i)
                    val dJ = Vector.sub (rootLens, j)
                    val pairProd = Vector.sub (Vector.sub (commTbl, i), j)
                    (* X_i * X_j^{(q)} = (1 / [q]_{dJ}) * (X_i * X_j) * X_j^{(q-1)} *)
                    val singleOnQ =
                      if q = 1 then pairProd
                      else
                        let
                          val invQ = qInv (qInteger (q, dJ))
                          val step1 = uMulRightMono (pairProd, [(j, q - 1)])
                        in
                          uScale (invQ, step1)
                        end
                    (* Now multiply X_i^{(p-1)} on left and rest on right! *)
                    val withP =
                      if p = 1 then singleOnQ
                      else
                        let val invP = qInv (qInteger (p, dI))
                        in uScale (invP, mulHeadGen (i, p - 1, singleOnQ))
                        end
                  in
                    uMulRightMono (withP, rest)
                  end

        and uMulRightMono (lhs : u_elt, rhs : u_mono) : u_elt =
          List.foldl (fn ((j, q), cur) =>
            let
              fun applyPow (k, acc) =
                if k <= 0 then acc
                else
                  let
                    val next = List.foldl (fn ((c, m), a) => uAdd (a, uScale (c, monoMulSingle (m, j)))) [] acc
                  in
                    applyPow (k - 1, next)
                  end
              val raw = applyPow (q, cur)
            in
              if q <= 1 then raw
              else uScale (qInv (qFactorial (q, Vector.sub (rootLens, j))), raw)
            end) lhs rhs
      in
        uMulRightMono (x, [(idx, pow)])
      end

  fun uMul
        (rootLens : int vector,
         commTbl : u_elt vector vector,
         x : u_elt,
         y : u_elt) : u_elt =
    if List.null x orelse List.null y then []
    else
      List.foldl (fn ((c, m), acc) =>
        let
          val prod =
            List.foldl (fn ((idx, p), cur) => uMulGenRight (rootLens, commTbl, cur, idx, p)) x m
        in
          uAdd (acc, uScale (c, prod))
        end) [] y

  (* ---- Suffix induction computing EXACT U_q^-(g) commutation table and r_q skew-derivations ---- *)

  (* Given Kac-convention Cartan matrix aMat (a_{ij} = <alpha_j, alpha_i^v>),
     root lengths dVec (d_i = (alpha_i | alpha_i)/2 in {1,2,3}), and a reduced word
     word0 (0-based simple indices [i_0, ..., i_{N-1}]):
     Returns:
       - betaVec[k]  : simple-root coordinates of k-th positive root beta_k
       - lenVec[k]   : d_{beta_k} = (beta_k | beta_k)/2 in {1,2,3}
       - commTbl[j][i] : exact PBW expansion of F_j * F_i for 0 <= i < j < N
       - rTbl[q][k]  : exact PBW expansion of r_q(F_k) in U_q^-(g) for 0 <= q < r, 0 <= k < N *)
  fun computeUnipotentStructure
        (r : int,
         aMat : IntMat.t,
         dVec : int vector,
         word0 : int vector)
      : {
          betas : IntInf.int vector vector,
          rootLens : int vector,
          commTbl : u_elt vector vector,
          rTbl : u_elt vector vector
        } =
    let
      val n = Vector.length word0
      fun ipSimple (u : IntInf.int vector, v : IntInf.int vector) : int =
        let
          fun outer (i, acc) =
            if i >= r then acc
            else
              let val ui = IntInf.toInt (Vector.sub (u, i))
              in
                if ui = 0 then outer (i + 1, acc)
                else
                  let
                    val di = Vector.sub (dVec, i)
                    fun inner (j, a) =
                      if j >= r then a
                      else
                        let val vj = IntInf.toInt (Vector.sub (v, j))
                        in
                          if vj = 0 then inner (j + 1, a)
                          else inner (j + 1, a + ui * vj * di * IntInf.toInt (IntMat.sub (aMat, i, j)))
                        end
                  in
                    outer (i + 1, inner (0, acc))
                  end
              end
        in
          outer (0, 0)
        end

      fun ipAlpha (p : int, v : IntInf.int vector) : int =
        let
          val dp = Vector.sub (dVec, p)
          fun lp (j, acc) =
            if j >= r then acc
            else lp (j + 1, acc + dp * IntInf.toInt (IntMat.sub (aMat, p, j)) * IntInf.toInt (Vector.sub (v, j)))
        in
          lp (0, 0)
        end

      fun reflectSimple (p : int, v : IntInf.int vector) : IntInf.int vector =
        let
          fun dot j acc =
            if j >= r then acc
            else dot (j + 1) (IntInf.+ (acc, IntInf.* (IntMat.sub (aMat, p, j), Vector.sub (v, j))))
          val pairing = dot 0 z0
        in
          Vector.tabulate (r, fn j =>
            if j = p then IntInf.- (Vector.sub (v, j), pairing)
            else Vector.sub (v, j))
        end

      fun simpleVec p = Vector.tabulate (r, fn j => if j = p then z1 else z0)

      fun monoWeight (betas : IntInf.int vector vector, m : u_mono) : IntInf.int vector =
        List.foldl (fn ((idx, pow), acc) =>
          let val b = Vector.sub (betas, idx)
          in Vector.tabulate (r, fn j => IntInf.+ (Vector.sub (acc, j), IntInf.* (zi pow, Vector.sub (b, j))))
          end) (Vector.tabulate (r, fn _ => z0)) m

      (* Skew-derivation r_q on an arbitrary element x of U^-(u_m) *)
      fun applyRq
            (betas : IntInf.int vector vector,
             rootLens : int vector,
             commTbl : u_elt vector vector,
             rTbl : u_elt vector vector,
             qIdx : int,
             x : u_elt) : u_elt =
        let
          val rqGens = Vector.sub (rTbl, qIdx)
          fun rqGenPow (idx : int, pow : int) : u_elt =
            if pow <= 0 then []
            else if pow = 1 then Vector.sub (rqGens, idx)
            else
              let
                val base = Vector.sub (rqGens, idx)
              in
                if List.null base then []
                else
                  let
                    val dI = Vector.sub (rootLens, idx)
                    val ipG = ipAlpha (qIdx, Vector.sub (betas, idx))
                    val qFactor = qPow ipG
                    (* r_q(X^{(a)}) = (1/[a]) * (q^{(a_q|gamma)} r_q(X^{(a-1)}) X + X^{(a-1)} r_q(X)) *)
                    fun buildPow (a, prev) =
                      if a > pow then prev
                      else
                        let
                          val t1 = uScale (qFactor, uMulGenRight (rootLens, commTbl, prev, idx, 1))
                          val t2 = uMul (rootLens, commTbl, [(qOne, [(idx, a - 1)])], base)
                          val cur = uScale (qInv (qInteger (a, dI)), uAdd (t1, t2))
                        in
                          buildPow (a + 1, cur)
                        end
                  in
                    buildPow (2, base)
                  end
              end
          fun rqMono (m : u_mono) : u_elt =
            case m of
              [] => []
            | [(idx, pow)] => rqGenPow (idx, pow)
            | (idx, pow) :: rest =>
                let
                  val wRest = monoWeight (betas, rest)
                  val ipR = ipAlpha (qIdx, wRest)
                  val rHead = rqGenPow (idx, pow)
                  val t1 =
                    if List.null rHead then []
                    else uScale (qPow ipR, uMul (rootLens, commTbl, rHead, [(qOne, rest)]))
                  val rTail = rqMono rest
                  val t2 =
                    if List.null rTail then []
                    else uMul (rootLens, commTbl, [(qOne, [(idx, pow)])], rTail)
                in
                  uAdd (t1, t2)
                end
        in
          List.foldl (fn ((c, m), acc) => uAdd (acc, uScale (c, rqMono m))) [] x
        end

      (* Build U^-(u_m) for suffix starting at index pos = n - 1 down to 0 *)
      fun buildSuffix (pos : int)
          : IntInf.int vector vector * int vector * u_elt vector vector * u_elt vector vector =
        let
          val p = Vector.sub (word0, pos)
          val dp = Vector.sub (dVec, p)
          val alphaP = simpleVec p
        in
          if pos = n - 1 then
            let
              val betas = Vector.fromList [alphaP]
              val lens = Vector.fromList [dp]
              val comm = Vector.fromList [Vector.fromList [[]]]
              val rTbl = Vector.tabulate (r, fn q =>
                Vector.fromList [if q = p then uOne else uZero])
            in
              (betas, lens, comm, rTbl)
            end
          else
            let
              val (prevBetas, prevLens, prevComm, prevRTbl) = buildSuffix (pos + 1)
              val mPrev = Vector.length prevBetas
              val mCur = mPrev + 1
              val curBetas = Vector.tabulate (mCur, fn k =>
                if k = 0 then alphaP
                else reflectSimple (p, Vector.sub (prevBetas, k - 1)))
              val curLens = Vector.tabulate (mCur, fn k =>
                if k = 0 then dp else Vector.sub (prevLens, k - 1))

              val invDiffP = qInv (qDiff dp)
              val rpPrev = Vector.sub (prevRTbl, p)

              (* Build curComm[j][i] for 0 <= i < j < mCur *)
              val curComm = Vector.tabulate (mCur, fn j =>
                Vector.tabulate (mCur, fn i =>
                  if j <= i then []
                  else if i > 0 then
                    uShift (1, Vector.sub (Vector.sub (prevComm, j - 1), i - 1))
                  else
                    (* j >= 1, i = 0: W_j W_0 = q^{-(alpha_p | beta_j)} W_0 W_j - shift_{+1}(r_p(Y_{j-1})) / (q_p - q_p^-1) *)
                    let
                      val ip = ipAlpha (p, Vector.sub (curBetas, j))
                      val lead = [(qPow (~ip), [(0, 1), (j, 1)])]
                      val tail = uScale (qNeg invDiffP, uShift (1, Vector.sub (rpPrev, j - 1)))
                    in
                      uAdd (lead, tail)
                    end))

              (* Build curRTbl[q][k] = r_q(W_k) for 0 <= q < r, 0 <= k < mCur *)
              fun applyPrevD (qIdx : int, x : u_elt) : u_elt =
                let
                  val dq = Vector.sub (dVec, qIdx)
                  val rx = applyRq (prevBetas, prevLens, prevComm, prevRTbl, qIdx, x)
                in
                  uScale (qNeg (qInv (qDiff dq)), rx)
                end

              (* Compute r_q(W_k) for k >= 1 and q <> p using exact K_q^{-1} sector projection *)
              fun computeRqWk (qIdx : int, k : int) : u_elt =
                let
                  val bk = Vector.sub (curBetas, k)
                  val dq = Vector.sub (dVec, qIdx)
                  (* Quick zero check if beta_k - alpha_q has any negative entry *)
                  val canReach = IntInf.> (Vector.sub (bk, qIdx), z0)
                in
                  if not canReach then []
                  else if vecHeight bk = z1 then
                    (* W_k = F_q directly *)
                    uOne
                  else
                    let
                      val mVal = ~(IntInf.toInt (IntMat.sub (aMat, p, qIdx)))
                      val yElem = uGen (k - 1, 1)

                      (* Step 1: E_p^{mVal - s} * Y -> list of (c, b, U) meaning U * E_p^c * K_p^{-b} *)
                      fun step1ApplyEp (terms : (int * int * u_elt) list) : (int * int * u_elt) list =
                        let
                          fun addTerm ((c, b, u), acc) =
                            if List.null u then acc
                            else
                              let
                                fun ins [] = [(c, b, u)]
                                  | ins ((c', b', u') :: rest) =
                                      if c = c' andalso b = b' then (c, b, uAdd (u', u)) :: rest
                                      else (c', b', u') :: ins rest
                              in
                                ins acc
                              end
                        in
                          List.foldl (fn ((c, b, u), acc) =>
                            let
                              val acc1 = addTerm ((c + 1, b, u), acc)
                              val du = applyPrevD (p, u)
                            in
                              if List.null du then acc1
                              else addTerm ((c, b + 1, uScale (qPow (~2 * dp * c), du)), acc1)
                            end) [] terms
                        end

                      fun repeatStep1 (cnt, terms) =
                        if cnt <= 0 then terms
                        else repeatStep1 (cnt - 1, step1ApplyEp terms)

                      (* Step 3: Move c copies of E_p from right of U to left of U:
                         (a, U, c, b) -> sum of (a', U', 0, b') representing E_p^{a'} U' K_q^{-1} K_p^{-b'} *)
                      fun moveEpLeft (a : int, u : u_elt, c : int, b : int) : (int * int * u_elt) list =
                        if List.null u then []
                        else if c <= 0 then [(a, b, u)]
                        else
                          let
                            val t1 = moveEpLeft (a + 1, u, c - 1, b)
                            val du = applyPrevD (p, u)
                            val t2 =
                              if List.null du then []
                              else moveEpLeft (a, uScale (qNeg (qPow (~2 * dp * (c - 1))), du), c - 1, b + 1)
                          in
                            t1 @ t2
                          end

                      (* Accumulate over s = 0 .. mVal into (a, b) buckets *)
                      fun addBucket ((a, b, u), buckets) =
                        if List.null u then buckets
                        else
                          let
                            fun ins [] = [(a, b, u)]
                              | ins ((a', b', u') :: rest) =
                                  if a = a' andalso b = b' then (a, b, uAdd (u', u)) :: rest
                                  else (a', b', u') :: ins rest
                          in
                            ins buckets
                          end

                      fun loopS (s, buckets) =
                        if s > mVal then buckets
                        else
                          let
                            val sCoeff =
                              qDiv (qMul (if s mod 2 = 0 then qOne else qNeg qOne, qPow (~dp * s)),
                                    qMul (qFactorial (s, dp), qFactorial (mVal - s, dp)))
                            val after1 = repeatStep1 (mVal - s, [(0, 0, yElem)])
                            val buckets' =
                              List.foldl (fn ((c, b, u), bAcc) =>
                                let
                                  val dqu = applyPrevD (qIdx, u)
                                in
                                  if List.null dqu then bAcc
                                  else
                                    let
                                      val scaled = uScale (qMul (sCoeff, qPow (dp * c * mVal)), dqu)
                                      val moved = moveEpLeft (s, scaled, c, b)
                                    in
                                      List.foldl addBucket bAcc moved
                                    end
                                end) buckets after1
                          in
                            loopS (s + 1, buckets')
                          end

                      val buckets = loopS (0, [])
                      val diffQ = qDiff dq
                      val gammaPrev = Vector.sub (prevBetas, k - 1)
                      val alphaQ = simpleVec qIdx

                      (* Convert each (a, b = mVal - a, Z_a) into W_0^{(a)} * shift_{+1}(Z'_a) *)
                      val dqWk =
                        List.foldl (fn ((a, b, za), acc) =>
                          if b <> mVal - a orelse List.null za then acc
                          else
                            let
                              (* nu_a = gamma_{k-1} - alpha_q - (mVal - a) * alpha_p *)
                              val nuA = Vector.tabulate (r, fn j =>
                                IntInf.- (IntInf.- (Vector.sub (gammaPrev, j), Vector.sub (alphaQ, j)),
                                          IntInf.* (zi (mVal - a), Vector.sub (alphaP, j))))
                              val ipNu = ipAlpha (p, nuA)
                              val sgn = if a mod 2 = 0 then qOne else qNeg qOne
                              val factor =
                                qMul (sgn,
                                  qMul (qFactorial (a, dp),
                                    qPow (~dp * a * (a - 1) + a * ipNu)))
                              val zPrime = uScale (factor, za)
                              val shifted = uShift (1, zPrime)
                              val withW0 =
                                if a = 0 then shifted
                                else List.map (fn (c, m) => (c, (0, a) :: m)) shifted
                            in
                              uAdd (acc, withW0)
                            end) [] buckets
                    in
                      uScale (qNeg diffQ, dqWk)
                    end
                end

              val curRTbl = Vector.tabulate (r, fn q =>
                Vector.tabulate (mCur, fn k =>
                  if k = 0 then (if q = p then uOne else uZero)
                  else if q = p then uZero
                  else computeRqWk (q, k)))
            in
              (curBetas, curLens, curComm, curRTbl)
            end
        end
    in
      if n = 0 then
        {betas = Vector.fromList [], rootLens = Vector.fromList [],
         commTbl = Vector.fromList [], rTbl = Vector.tabulate (r, fn _ => Vector.fromList [])}
      else
        let
          val (betas, lens, comm, rTbl) = buildSuffix 0
        in
          {betas = betas, rootLens = lens, commTbl = comm, rTbl = rTbl}
        end
    end

  (* ---- Derive U_q^+(g) commutation table eeComm[j][i] from ffComm via anti-automorphism theta ---- *)

  fun buildPositiveCommTable
        (r : int,
         aMat : IntMat.t,
         dVec : int vector,
         betas : IntInf.int vector vector,
         rootLens : int vector,
         ffComm : u_elt vector vector) : u_elt vector vector =
    let
      val n = Vector.length betas
      fun ip (u, v) =
        let
          fun outer (i, acc) =
            if i >= r then acc
            else
              let val ui = IntInf.toInt (Vector.sub (u, i))
              in
                if ui = 0 then outer (i + 1, acc)
                else
                  let
                    val di = Vector.sub (dVec, i)
                    fun inner (j, a) =
                      if j >= r then a
                      else
                        let val vj = IntInf.toInt (Vector.sub (v, j))
                        in
                          if vj = 0 then inner (j + 1, a)
                          else inner (j + 1, a + ui * vj * di * IntInf.toInt (IntMat.sub (aMat, i, j)))
                        end
                  in
                    outer (i + 1, inner (0, acc))
                  end
              end
        in
          outer (0, 0)
        end

      (* Compute eeComm gap-by-gap: gap = j - i = 1 .. n - 1 *)
      val emptyTbl = Vector.tabulate (n, fn _ => Vector.tabulate (n, fn _ => []))
      fun setEntry (tbl, j, i, v) =
        Vector.tabulate (n, fn row =>
          if row <> j then Vector.sub (tbl, row)
          else Vector.tabulate (n, fn col => if col = i then v else Vector.sub (Vector.sub (tbl, row), col)))

      fun fillGap (gap : int, tbl : u_elt vector vector) : u_elt vector vector =
        if gap >= n then tbl
        else
          let
            fun loopI (i, curTbl) =
              if i + gap >= n then curTbl
              else
                let
                  val j = i + gap
                  val ipIJ = ip (Vector.sub (betas, i), Vector.sub (betas, j))
                  val qNegIP = qPow (~ipIJ)
                  val ff = Vector.sub (Vector.sub (ffComm, j), i)
                  (* Extract tail = F_j F_i - q^{-(b_i|b_j)} F_i F_j *)
                  val tail = List.filter (fn (_, m) => m <> [(i, 1), (j, 1)]) ff
                  (* Apply theta: reverse each monomial in tail and bar its scalar, then straighten in curTbl *)
                  val thetaTail =
                    List.foldl (fn ((c, m), acc) =>
                      let
                        val revM = List.rev m
                        val prod =
                          List.foldl (fn ((idx, pow), cur) =>
                            uMulGenRight (rootLens, curTbl, cur, idx, pow)) uOne revM
                      in
                        uAdd (acc, uScale (barScalar c, prod))
                      end) [] tail
                  (* E_j E_i = q^{-(b_i|b_j)} E_i E_j - q^{-(b_i|b_j)} * theta(tail) *)
                  val rhs = uAdd ([(qNegIP, [(i, 1), (j, 1)])], uScale (qNeg qNegIP, thetaTail))
                in
                  loopI (i + 1, setEntry (curTbl, j, i, rhs))
                end
          in
            fillGap (gap + 1, loopI (0, tbl))
          end
    in
      fillGap (1, emptyTbl)
    end

  (* ---- Height-recursive decomposition of non-simple root vectors F_k and E_k ---- *)

  (* Represents X_k = scale * (X_b * X_a - qLead * X_a * X_b - otherTerms) where
     ht(beta_a), ht(beta_b), and every root in otherTerms have strictly smaller height than ht(beta_k). *)
  datatype root_decomp =
      SimpleRoot of int (* 0-based simple index 0..r-1 *)
    | DerivedRoot of {
        aIdx : int,
        bIdx : int,
        qLead : q_scalar,
        invCoeff : q_scalar,
        otherTerms : u_elt
      }

  fun buildRootDecomps
        (r : int,
         aMat : IntMat.t,
         dVec : int vector,
         betas : IntInf.int vector vector,
         commTbl : u_elt vector vector) : root_decomp vector =
    let
      val n = Vector.length betas
      fun ip (u, v) =
        let
          fun outer (i, acc) =
            if i >= r then acc
            else
              let val ui = IntInf.toInt (Vector.sub (u, i))
              in
                if ui = 0 then outer (i + 1, acc)
                else
                  let
                    val di = Vector.sub (dVec, i)
                    fun inner (j, a) =
                      if j >= r then a
                      else
                        let val vj = IntInf.toInt (Vector.sub (v, j))
                        in
                          if vj = 0 then inner (j + 1, a)
                          else inner (j + 1, a + ui * vj * di * IntInf.toInt (IntMat.sub (aMat, i, j)))
                        end
                  in
                    outer (i + 1, inner (0, acc))
                  end
              end
        in
          outer (0, 0)
        end

      fun findSimpleIdx (v : IntInf.int vector) : int option =
        let
          fun lp (i, found) =
            if i >= r then found
            else
              let val x = Vector.sub (v, i)
              in
                if x = z0 then lp (i + 1, found)
                else if x = z1 then
                  case found of NONE => lp (i + 1, SOME i) | SOME _ => NONE
                else NONE
              end
        in
          lp (0, NONE)
        end

      fun findCoeffSingle (k : int, xs : u_elt) : q_scalar option =
        case xs of
          [] => NONE
        | (c, m) :: rest =>
            if m = [(k, 1)] then SOME c
            else findCoeffSingle (k, rest)

      fun decompOne (k : int) : root_decomp =
        let
          val bk = Vector.sub (betas, k)
        in
          case findSimpleIdx bk of
            SOME p => SimpleRoot p
          | NONE =>
              let
                fun searchA a =
                  if a >= k then
                    E.raiseError (E.Domain, "QuantumGrp.make", "failed to decompose non-simple root vector")
                  else
                    let
                      val ba = Vector.sub (betas, a)
                      fun searchB b =
                        if b >= n then searchA (a + 1)
                        else
                          let val bb = Vector.sub (betas, b)
                          in
                            if cmpIntVec (vecAdd (ba, bb), bk) = EQUAL then
                              let
                                val prod = Vector.sub (Vector.sub (commTbl, b), a)
                                val tail = List.filter (fn (_, m) => m <> [(a, 1), (b, 1)]) prod
                              in
                                case findCoeffSingle (k, tail) of
                                  SOME ck =>
                                    let
                                      val others = List.filter (fn (_, m) => m <> [(k, 1)]) tail
                                    in
                                      DerivedRoot {
                                        aIdx = a,
                                        bIdx = b,
                                        qLead = qPow (~(ip (ba, bb))),
                                        invCoeff = qInv ck,
                                        otherTerms = others
                                      }
                                    end
                                | NONE => searchB (b + 1)
                              end
                            else searchB (b + 1)
                          end
                    in
                      searchB (k + 1)
                    end
              in
                searchA 0
              end
        end
    in
      Vector.tabulate (n, decompOne)
    end

  (* ---- Main U_q(g) structure type ---- *)

  type t = {
    rootDatum : RootDatum.t,
    rootSys : RootSys.t,
    rank : int,
    numPos : int,
    w0Word : int vector,            (* 1-based reduced word *)
    aMat : IntMat.t,                (* Kac Cartan matrix a_{ij} = <alpha_j, alpha_i^v> = C^T *)
    aMatInv : RatMat.t,             (* Inverse of aMat for weight -> root shift conversion *)
    dVec : int vector,              (* d_i = (alpha_i | alpha_i)/2 in {1, 2, 3} *)
    betas : IntInf.int vector vector,
    rootLens : int vector,
    simplePos : int vector,         (* simplePos[i] = k in 0..N-1 with beta_k = alpha_i *)
    ffComm : u_elt vector vector,
    eeComm : u_elt vector vector,
    rTbl : u_elt vector vector,     (* r_q(F_k) *)
    rPrimeTbl : u_elt vector vector,(* r'_q(F_k) *)
    decompF : root_decomp vector,
    decompE : root_decomp vector,
    barF : u_elt vector,            (* bar(F_k) in U_q^-(g) *)
    barE : u_elt vector             (* bar(E_k) in U_q^+(g) *)
  }

  (* ---- PBW monomial comparison and basic elt arithmetic ---- *)

  fun cmpPbwGen (a : pbw_gen, b : pbw_gen) : order =
    case Int.compare (#rootIdx a, #rootIdx b) of
      EQUAL => Int.compare (#power a, #power b)
    | ord => ord

  fun cmpPbwGenList (xs : pbw_gen list, ys : pbw_gen list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (a :: t1, b :: t2) =>
        case cmpPbwGen (a, b) of
          EQUAL => cmpPbwGenList (t1, t2)
        | ord => ord

  fun cmpToral (a : toral_part, b : toral_part) : order =
    cmpIntVec (#kExps a, #kExps b)

  fun cmpPbwMono (a : pbw_mono, b : pbw_mono) : order =
    case cmpPbwGenList (#fPart a, #fPart b) of
      EQUAL =>
        (case cmpToral (#kPart a, #kPart b) of
           EQUAL => cmpPbwGenList (#ePart a, #ePart b)
         | ord => ord)
    | ord => ord

  fun zeroKPart (r : int) : toral_part =
    {kExps = Vector.tabulate (r, fn _ => z0), binomials = []}

  fun uMonoToPbwGens (isPos : bool, m : u_mono) : pbw_gen list =
    List.map (fn (idx, p) => {rootIdx = idx, power = p, isPositive = isPos}) m

  fun pbwGensToUMono (gs : pbw_gen list) : u_mono =
    List.map (fn g => (#rootIdx g, #power g)) gs

  fun uEltToF (r : int, u : u_elt) : elt =
    let val kp = zeroKPart r
    in List.map (fn (c, m) => (c, {fPart = uMonoToPbwGens (false, m), kPart = kp, ePart = []})) u
    end

  fun uEltToE (r : int, u : u_elt) : elt =
    let val kp = zeroKPart r
    in List.map (fn (c, m) => (c, {fPart = [], kPart = kp, ePart = uMonoToPbwGens (true, m)})) u
    end

  fun add (_ : t, xs : elt, ys : elt) : elt =
    let
      fun merge (a, b) =
        case (a, b) of
          ([], _) => b
        | (_, []) => a
        | ((c1, m1) :: t1, (c2, m2) :: t2) =>
            case cmpPbwMono (m1, m2) of
              LESS => (c1, m1) :: merge (t1, b)
            | GREATER => (c2, m2) :: merge (a, t2)
            | EQUAL =>
                let val s = qAdd (c1, c2)
                in if qIsZero s then merge (t1, t2) else (s, m1) :: merge (t1, t2)
                end
    in
      merge (xs, ys)
    end

  fun neg (_ : t, xs : elt) : elt =
    List.map (fn (c, m) => (qNeg c, m)) xs

  fun sub (uq : t, xs : elt, ys : elt) : elt =
    add (uq, xs, neg (uq, ys))

  fun scale (_ : t, c : q_scalar, xs : elt) : elt =
    if qIsZero c then []
    else if qEqual (c, qOne) then xs
    else List.map (fn (a, m) => (qMul (c, a), m)) xs

  fun equal (_ : t, xs : elt, ys : elt) : bool =
    let
      fun lp (a, b) =
        case (a, b) of
          ([], []) => true
        | ((c1, m1) :: t1, (c2, m2) :: t2) =>
            cmpPbwMono (m1, m2) = EQUAL andalso qEqual (c1, c2) andalso lp (t1, t2)
        | _ => false
    in
      lp (xs, ys)
    end

  fun zero (_ : t) : elt = []

  fun one (uq : t) : elt =
    [(qOne, {fPart = [], kPart = zeroKPart (#rank uq), ePart = []})]

  fun fromScalar (uq : t, c : q_scalar) : elt =
    if qIsZero c then []
    else [(c, {fPart = [], kPart = zeroKPart (#rank uq), ePart = []})]

  fun checkSimpleIdx (oper : string, uq : t, i : int) : unit =
    if i < 1 orelse i > #rank uq then
      E.raiseError (E.Domain, oper, "simple index out of range: " ^ Int.toString i)
    else ()

  fun checkRootIdx (oper : string, uq : t, idx : int) : unit =
    if idx < 0 orelse idx >= #numPos uq then
      E.raiseError (E.Domain, oper, "root index out of range: " ^ Int.toString idx)
    else ()

  fun dividedF (uq : t, rootIdx : int, k : int) : elt =
    let
      val () = checkRootIdx ("QuantumGrp.dividedF", uq, rootIdx)
      val () =
        if k < 0 then E.raiseError (E.Domain, "QuantumGrp.dividedF", "power must be >= 0")
        else ()
    in
      if k = 0 then one uq
      else [(qOne, {fPart = [{rootIdx = rootIdx, power = k, isPositive = false}],
                    kPart = zeroKPart (#rank uq),
                    ePart = []})]
    end

  fun dividedE (uq : t, rootIdx : int, k : int) : elt =
    let
      val () = checkRootIdx ("QuantumGrp.dividedE", uq, rootIdx)
      val () =
        if k < 0 then E.raiseError (E.Domain, "QuantumGrp.dividedE", "power must be >= 0")
        else ()
    in
      if k = 0 then one uq
      else [(qOne, {fPart = [],
                    kPart = zeroKPart (#rank uq),
                    ePart = [{rootIdx = rootIdx, power = k, isPositive = true}]})]
    end

  fun genF (uq : t, i : int) : elt =
    let val () = checkSimpleIdx ("QuantumGrp.genF", uq, i)
    in dividedF (uq, Vector.sub (#simplePos uq, i - 1), 1)
    end

  fun genE (uq : t, i : int) : elt =
    let val () = checkSimpleIdx ("QuantumGrp.genE", uq, i)
    in dividedE (uq, Vector.sub (#simplePos uq, i - 1), 1)
    end

  fun genKPow (uq : t, i : int, exp : IntInf.int) : elt =
    let
      val r = #rank uq
      val kv = Vector.tabulate (r, fn j => if j = i - 1 then exp else z0)
    in
      [(qOne, {fPart = [], kPart = {kExps = kv, binomials = []}, ePart = []})]
    end

  fun genK (uq : t, i : int) : elt =
    let val () = checkSimpleIdx ("QuantumGrp.genK", uq, i)
    in genKPow (uq, i, z1)
    end

  fun genKInv (uq : t, i : int) : elt =
    let val () = checkSimpleIdx ("QuantumGrp.genKInv", uq, i)
    in genKPow (uq, i, IntInf.~ z1)
    end

  fun toTerms (x : elt) : (q_scalar * pbw_mono) list = x

  (* ---- Inner product helper on U_q(g) ---- *)

  fun ipRootVec (uq : t, u : IntInf.int vector, v : IntInf.int vector) : int =
    let
      val r = #rank uq
      val aMat = #aMat uq
      val dVec = #dVec uq
      fun outer (i, acc) =
        if i >= r then acc
        else
          let val ui = IntInf.toInt (Vector.sub (u, i))
          in
            if ui = 0 then outer (i + 1, acc)
            else
              let
                val di = Vector.sub (dVec, i)
                fun inner (j, a) =
                  if j >= r then a
                  else
                    let val vj = IntInf.toInt (Vector.sub (v, j))
                    in
                      if vj = 0 then inner (j + 1, a)
                      else inner (j + 1, a + ui * vj * di * IntInf.toInt (IntMat.sub (aMat, i, j)))
                    end
              in
                outer (i + 1, inner (0, acc))
              end
          end
    in
      outer (0, 0)
    end

  fun ipSimpleRoot (uq : t, p : int, v : IntInf.int vector) : int =
    let
      val r = #rank uq
      val dp = Vector.sub (#dVec uq, p)
      val aMat = #aMat uq
      fun lp (j, acc) =
        if j >= r then acc
        else lp (j + 1, acc + dp * IntInf.toInt (IntMat.sub (aMat, p, j)) * IntInf.toInt (Vector.sub (v, j)))
    in
      lp (0, 0)
    end

  fun uMonoWeight (uq : t, m : u_mono) : IntInf.int vector =
    let val r = #rank uq
    in
      List.foldl (fn ((idx, pow), acc) =>
        let val b = Vector.sub (#betas uq, idx)
        in Vector.tabulate (r, fn j => IntInf.+ (Vector.sub (acc, j), IntInf.* (zi pow, Vector.sub (b, j))))
        end) (Vector.tabulate (r, fn _ => z0)) m
    end

  (* ---- Full PBW multiplication in U_q(g) ---- *)

  fun pbwGenDeg (gs : pbw_gen list) : int =
    List.foldl (fn (g, acc) => acc + #power g) 0 gs

  fun monoDeg (m : pbw_mono) : int =
    pbwGenDeg (#fPart m) + pbwGenDeg (#ePart m)

  fun eltMaxDeg (x : elt) : int =
    List.foldl (fn ((_, m), acc) => Int.max (acc, monoDeg m)) 0 x

  (* Multiply K^kExps * F_u (moving K to the right of F_u):
     K_i^{s_i} F_u = q^{-sum_i s_i (alpha_i | wt(F_u))} F_u K_i^{s_i} *)
  fun commuteKPastF (uq : t, kExps : IntInf.int vector, fMono : u_mono) : q_scalar =
    if List.null fMono then qOne
    else
      let
        val wt = uMonoWeight (uq, fMono)
        val r = #rank uq
        fun lp (i, acc) =
          if i >= r then acc
          else
            let val si = IntInf.toInt (Vector.sub (kExps, i))
            in
              if si = 0 then lp (i + 1, acc)
              else lp (i + 1, acc - si * ipSimpleRoot (uq, i, wt))
            end
      in
        qPow (lp (0, 0))
      end

  (* Multiply E_u * K^kExps (moving K to the left of E_u):
     E_u K_i^{s_i} = q^{-sum_i s_i (alpha_i | wt(E_u))} K_i^{s_i} E_u *)
  fun commuteEPastK (uq : t, eMono : u_mono, kExps : IntInf.int vector) : q_scalar =
    if List.null eMono then qOne
    else
      let
        val wt = uMonoWeight (uq, eMono)
        val r = #rank uq
        fun lp (i, acc) =
          if i >= r then acc
          else
            let val si = IntInf.toInt (Vector.sub (kExps, i))
            in
              if si = 0 then lp (i + 1, acc)
              else lp (i + 1, acc - si * ipSimpleRoot (uq, i, wt))
            end
      in
        qPow (lp (0, 0))
      end

  (* Multiply two canonical PBW elements without budget re-check on internal substeps *)
  fun mulRaw (uq : t, x : elt, y : elt) : elt =
    if List.null x orelse List.null y then []
    else
      let
        val r = #rank uq
        val rootLens = #rootLens uq
        val ffComm = #ffComm uq
        val eeComm = #eeComm uq
        val rTbl = #rTbl uq
        val rPrimeTbl = #rPrimeTbl uq
        val decompE = #decompE uq

        fun kAdd (k1 : toral_part, k2 : toral_part) : toral_part =
          {kExps = vecAdd (#kExps k1, #kExps k2), binomials = []}

        fun singleK (p : int, s : IntInf.int) : toral_part =
          {kExps = Vector.tabulate (r, fn j => if j = p then s else z0), binomials = []}

        (* Commute simple E_p (0-based p) past single F_k (0-based k):
           E_p F_k = F_k E_p + (q^{-(alpha_p | beta_k - alpha_p)} r'_p(F_k) K_p - r_p(F_k) K_p^{-1}) / (q_p - q_p^{-1}) *)
        fun commuteSimpleEF (p : int, k : int) : elt =
          let
            val pIdx = Vector.sub (#simplePos uq, p)
            val dp = Vector.sub (#dVec uq, p)
            val invDiff = qInv (qDiff dp)
            val mainTerm : elt =
              [(qOne, {
                 fPart = [{rootIdx = k, power = 1, isPositive = false}],
                 kPart = zeroKPart r,
                 ePart = [{rootIdx = pIdx, power = 1, isPositive = true}]
               })]
            val rp = Vector.sub (Vector.sub (rTbl, p), k)
            val rpp = Vector.sub (Vector.sub (rPrimeTbl, p), k)
            val kpPlus = singleK (p, z1)
            val kpMinus = singleK (p, IntInf.~ z1)
            val termPlus =
              if List.null rpp then []
              else
                let
                  val bk = Vector.sub (#betas uq, k)
                  val alphaP = Vector.tabulate (r, fn j => if j = p then z1 else z0)
                  val diffWt = vecSub (bk, alphaP)
                  val qShift = qPow (~(ipSimpleRoot (uq, p, diffWt)))
                  val coeff = qMul (invDiff, qShift)
                in
                  List.map (fn (c, fm) =>
                    (qMul (coeff, c), {fPart = uMonoToPbwGens (false, fm), kPart = kpPlus, ePart = []})) rpp
                end
            val termMinus =
              if List.null rp then []
              else
                let val coeff = qNeg invDiff
                in
                  List.map (fn (c, fm) =>
                    (qMul (coeff, c), {fPart = uMonoToPbwGens (false, fm), kPart = kpMinus, ePart = []})) rp
                end
          in
            add (uq, mainTerm, add (uq, termPlus, termMinus))
          end

        (* Multiply a single F_k^{(a)} (with F_1 K_1 E_1 on left) on the right *)
        fun mulMonoByFGen (m : pbw_mono, k : int, pow : int) : elt =
          if pow <= 0 then [(qOne, m)]
          else if List.null (#ePart m) then
            let
              val kShift = commuteKPastF (uq, #kExps (#kPart m), [(k, pow)])
              val fProd = uMulGenRight (rootLens, ffComm, [(qOne, pbwGensToUMono (#fPart m))], k, pow)
            in
              List.map (fn (c, fm) =>
                (qMul (kShift, c), {fPart = uMonoToPbwGens (false, fm), kPart = #kPart m, ePart = []})) fProd
            end
          else
            (* Multiply by single F_k pow times and divide by [pow]! *)
            let
              val dK = Vector.sub (rootLens, k)
              fun mulSingleF (cur : elt) : elt =
                List.foldl (fn ((c, mn), acc) =>
                  add (uq, acc, scale (uq, c, mulMonoBySingleF (mn, k)))) [] cur
              fun rep (cnt, cur) =
                if cnt <= 0 then cur else rep (cnt - 1, mulSingleF cur)
              val raw = rep (pow, [(qOne, m)])
            in
              if pow = 1 then raw
              else scale (uq, qInv (qFactorial (pow, dK)), raw)
            end

        and mulMonoBySingleF (m : pbw_mono, k : int) : elt =
          case #ePart m of
            [] =>
              let
                val kShift = commuteKPastF (uq, #kExps (#kPart m), [(k, 1)])
                val fProd = uMulGenRight (rootLens, ffComm, [(qOne, pbwGensToUMono (#fPart m))], k, 1)
              in
                List.map (fn (c, fm) =>
                  (qMul (kShift, c), {fPart = uMonoToPbwGens (false, fm), kPart = #kPart m, ePart = []})) fProd
              end
          | eGens =>
              (* Split last E generator E_j^{(b)} off the right of ePart *)
              let
                val revE = List.rev eGens
                val lastE = List.hd revE
                val j = #rootIdx lastE
                val b = #power lastE
                val prefixE =
                  if b = 1 then List.rev (List.tl revE)
                  else List.rev ({rootIdx = j, power = b - 1, isPositive = true} :: List.tl revE)
                val prefixMono : pbw_mono = {fPart = #fPart m, kPart = #kPart m, ePart = prefixE}
                val ejFk = commuteEjFk (j, k)
                val scaled =
                  if b = 1 then ejFk
                  else scale (uq, qInv (qInteger (b, Vector.sub (rootLens, j))), ejFk)
              in
                mulEltPair ([(qOne, prefixMono)], scaled)
              end

        and commuteEjFk (j : int, k : int) : elt =
          case Vector.sub (decompE, j) of
            SimpleRoot p => commuteSimpleEF (p, k)
          | DerivedRoot {aIdx, bIdx, qLead, invCoeff, otherTerms} =>
              (* E_j * F_k = invCoeff * (E_b * (E_a * F_k) - qLead * E_a * (E_b * F_k) - otherTerms * F_k) *)
              let
                val eaFk = commuteEjFk (aIdx, k)
                val ebFk = commuteEjFk (bIdx, k)
                val t1 = mulEltPair (dividedE (uq, bIdx, 1), eaFk)
                val t2 = scale (uq, qLead, mulEltPair (dividedE (uq, aIdx, 1), ebFk))
                val t3 =
                  if List.null otherTerms then []
                  else mulEltPair (uEltToE (r, otherTerms), dividedF (uq, k, 1))
              in
                scale (uq, invCoeff, sub (uq, sub (uq, t1, t2), t3))
              end

        and mulMonoPair (m1 : pbw_mono, m2 : pbw_mono) : elt =
          let
            (* Step 1: Multiply m1 by each F generator of m2 *)
            val afterF =
              List.foldl (fn (fg, cur) =>
                List.foldl (fn ((c, mn), acc) =>
                  add (uq, acc, scale (uq, c, mulMonoByFGen (mn, #rootIdx fg, #power fg)))) [] cur)
                [(qOne, m1)] (#fPart m2)
            (* Step 2: Multiply by K_2 *)
            val k2 = #kPart m2
            val afterK =
              if vecIsZero (#kExps k2) then afterF
              else
                List.map (fn (c, mn) =>
                  let val s = commuteEPastK (uq, pbwGensToUMono (#ePart mn), #kExps k2)
                  in (qMul (c, s), {fPart = #fPart mn, kPart = kAdd (#kPart mn, k2), ePart = #ePart mn})
                  end) afterF
            (* Step 3: Multiply by E_2 *)
            val e2 = pbwGensToUMono (#ePart m2)
          in
            if List.null e2 then afterK
            else
              List.foldl (fn ((c, mn), acc) =>
                let
                  val eProd = uMul (rootLens, eeComm, [(qOne, pbwGensToUMono (#ePart mn))], [(qOne, e2)])
                  val terms =
                    List.map (fn (ce, em) =>
                      (qMul (c, ce), {fPart = #fPart mn, kPart = #kPart mn, ePart = uMonoToPbwGens (true, em)})) eProd
                in
                  add (uq, acc, terms)
                end) [] afterK
          end

        and mulEltPair (a : elt, b : elt) : elt =
          if List.null a orelse List.null b then []
          else
            List.foldl (fn ((c1, m1), acc1) =>
              List.foldl (fn ((c2, m2), acc2) =>
                add (uq, acc2, scale (uq, qMul (c1, c2), mulMonoPair (m1, m2)))) acc1 b) [] a
      in
        mulEltPair (x, y)
      end

  fun mul (bdg : budget) (uq : t, x : elt, y : elt) : elt =
    let
      val () = LieBudget.checkPbwDegree (bdg, "QuantumGrp.mul", eltMaxDeg x + eltMaxDeg y)
      val res = mulRaw (uq, x, y)
      val () = LieBudget.checkPbwDegree (bdg, "QuantumGrp.mul", eltMaxDeg res)
    in
      res
    end

  (* ---- Precomputation of bar(F_k) and bar(E_k) using height-recursive decompositions ---- *)

  fun computeBarTable
        (rootLens : int vector,
         commTbl : u_elt vector vector,
         decomps : root_decomp vector,
         betas : IntInf.int vector vector) : u_elt vector =
    let
      val n = Vector.length betas
      val order =
        ListSort.sort (fn (i, j) => IntInf.compare (vecHeight (Vector.sub (betas, i)),
                                                    vecHeight (Vector.sub (betas, j))))
                      (List.tabulate (n, fn i => i))
      fun uBarMono (barTbl : u_elt option vector, m : u_mono) : u_elt =
        List.foldl (fn ((idx, pow), cur) =>
          let
            val bGen = valOf (Vector.sub (barTbl, idx))
            val dI = Vector.sub (rootLens, idx)
            fun powBar (k, acc) =
              if k <= 0 then acc
              else powBar (k - 1, uMul (rootLens, commTbl, acc, bGen))
            val raw = powBar (pow, uOne)
            val divPow = if pow <= 1 then raw else uScale (qInv (qFactorial (pow, dI)), raw)
          in
            uMul (rootLens, commTbl, cur, divPow)
          end) uOne m

      fun fill ([], tbl) = Vector.map valOf tbl
        | fill (k :: ks, tbl) =
            let
              val barK =
                case Vector.sub (decomps, k) of
                  SimpleRoot _ => uGen (k, 1)
                | DerivedRoot {aIdx, bIdx, qLead, invCoeff, otherTerms} =>
                    let
                      val ba = valOf (Vector.sub (tbl, aIdx))
                      val bb = valOf (Vector.sub (tbl, bIdx))
                      val t1 = uMul (rootLens, commTbl, bb, ba)
                      val t2 = uScale (barScalar qLead, uMul (rootLens, commTbl, ba, bb))
                      val t3 =
                        List.foldl (fn ((c, m), acc) =>
                          uAdd (acc, uScale (barScalar c, uBarMono (tbl, m)))) [] otherTerms
                    in
                      uScale (barScalar invCoeff, uSub (uSub (t1, t2), t3))
                    end
              val tbl' = Vector.tabulate (n, fn i => if i = k then SOME barK else Vector.sub (tbl, i))
            in
              fill (ks, tbl')
            end
    in
      fill (order, Vector.tabulate (n, fn _ => NONE))
    end

  (* ---- Construction: make and fromName ---- *)

  fun computeSymmetrizerD (c : Cartan.t) : int vector =
    let
      val r = Cartan.rank c
    in
      if r = 0 then Vector.fromList []
      else
        let
          (* Cartan.symmetrizerOpt returns sym with sym_i * C_{ij} = sym_j * C_{ji},
             so sym_i is inversely proportional to (alpha_i | alpha_i).
             For each connected component, d_i = max_comp(sym) / sym_i gives d_i in {1, 2, 3}. *)
          val sym = valOf (Cartan.symmetrizerOpt c)
          val cox = Cartan.coxeterMatrix c
          fun compOf (start : int) : int list =
            let
              fun setB (v, idx) = Vector.tabulate (r, fn k => k = idx orelse Vector.sub (v, k))
              fun bfs ([], vis, acc) = acc
                | bfs (u :: qs, vis, acc) =
                    let
                      fun scan (v, qA, vA) =
                        if v >= r then (qA, vA)
                        else if u <> v andalso not (Vector.sub (vA, v))
                                andalso IntMat.sub (cox, u, v) <> z2 then
                          scan (v + 1, v :: qA, setB (vA, v))
                        else scan (v + 1, qA, vA)
                      val (qs', vis') = scan (0, qs, vis)
                    in
                      bfs (qs', vis', u :: acc)
                    end
            in
              bfs ([start], setB (Vector.tabulate (r, fn _ => false), start), [])
            end
        in
          Vector.tabulate (r, fn i =>
            let
              val comp = compOf i
              val maxS = List.foldl (fn (k, acc) =>
                let val sk = Vector.sub (sym, k)
                in if IntInf.> (sk, acc) then sk else acc
                end) z1 comp
              val raw = IntInf.quot (maxS, Vector.sub (sym, i))
              val gComp = List.foldl (fn (k, acc) =>
                Q.gcd (acc, IntInf.quot (maxS, Vector.sub (sym, k)))) z0 comp
            in
              IntInf.toInt (IntInf.quot (raw, if gComp = z0 then z1 else gComp))
            end)
        end
    end

  fun make (bdg : budget) (rd : root_datum, w0Opt : int vector option) : t =
    let
      val () =
        if not (RootDatum.isSemisimple rd) then
          E.raiseError (E.Domain, "QuantumGrp.make", "root datum must be semisimple")
        else if not (RootDatum.isReduced rd) then
          E.raiseError (E.Domain, "QuantumGrp.make", "root datum must be reduced")
        else ()
      val r = RootDatum.rank rd
      val rs = RootDatum.rootSystem rd
      val nPos = RootSys.numPosRoots rs
      val () = LieBudget.checkRoots (bdg, "QuantumGrp.make", 2 * nPos)

      val c = RootDatum.cartan rd
      val wGrp = CoxeterGroup.fromRootDatum bdg (rd, CoxeterGroup.FpCoxeter)
      val w0Word1 : int vector =
        case w0Opt of
          NONE =>
            if r = 0 then Vector.fromList []
            else CoxeterGroup.reducedWord (wGrp, valOf (CoxeterGroup.longestElementOpt wGrp))
        | SOME w =>
            let
              val () =
                if Vector.length w <> nPos then
                  E.raiseError (E.Domain, "QuantumGrp.make",
                    "w0Word length " ^ Int.toString (Vector.length w) ^ " must equal numPosRoots " ^ Int.toString nPos)
                else ()
              val () =
                Vector.app (fn g =>
                  if g < 1 orelse g > r then
                    E.raiseError (E.Domain, "QuantumGrp.make", "w0Word entry out of range 1..rank")
                  else ()) w
              val wElt = CoxeterGroup.fromWord (wGrp, w)
              val w0Canon = valOf (CoxeterGroup.longestElementOpt wGrp)
              val () =
                if wElt <> w0Canon then
                  E.raiseError (E.Domain, "QuantumGrp.make", "supplied word is not a reduced expression for w_0")
                else ()
            in
              w
            end

      val cMat = RootDatum.cartanMatrix rd (* C_{ij} = <alpha_i, alpha_j^v> *)
      val aMat = IntMat.transpose cMat     (* Kac a_{ij} = <alpha_j, alpha_i^v> *)
      val aMatInv =
        if r = 0 then RatMat.identity 0
        else valOf (RatMat.invOpt (RatMat.fromIntMat aMat))
      val dVec = computeSymmetrizerD c
      val word0 = Vector.map (fn g => g - 1) w0Word1

      (* Compute opposition involution star[i] = j where -w_0(alpha_i) = alpha_j *)
      fun applyW0Simple (v : IntInf.int vector) : IntInf.int vector =
        let
          fun reflect (p, vec) =
            let
              fun dot j acc =
                if j >= r then acc
                else dot (j + 1) (IntInf.+ (acc, IntInf.* (IntMat.sub (aMat, p, j), Vector.sub (vec, j))))
              val pairing = dot 0 z0
            in
              Vector.tabulate (r, fn j =>
                if j = p then IntInf.- (Vector.sub (vec, j), pairing)
                else Vector.sub (vec, j))
            end
          fun foldRight (k, vec) =
            if k < 0 then vec
            else foldRight (k - 1, reflect (Vector.sub (word0, k), vec))
        in
          foldRight (nPos - 1, v)
        end

      val starMap = Vector.tabulate (r, fn i =>
        let
          val ei = Vector.tabulate (r, fn j => if j = i then z1 else z0)
          val negW0 = Vector.map IntInf.~ (applyW0Simple ei)
          fun findOne j =
            if j >= r then i
            else if Vector.sub (negW0, j) = z1 then j
            else findOne (j + 1)
        in
          findOne 0
        end)

      val word0Opp = Vector.tabulate (nPos, fn k =>
        Vector.sub (starMap, Vector.sub (word0, nPos - 1 - k)))

      (* Compute U_q^-(g) structure for w_0 and for w_0^opp (giving r'_q via sigma!) *)
      val {betas, rootLens, commTbl = ffComm, rTbl} =
        computeUnipotentStructure (r, aMat, dVec, word0)
      val {rTbl = rTblOpp, ...} =
        computeUnipotentStructure (r, aMat, dVec, word0Opp)

      (* r'_q(F_k(w_0)) = sigma(r_q(F_{N-1-k}(w_0^opp))) *)
      val rPrimeTbl = Vector.tabulate (r, fn q =>
        Vector.tabulate (nPos, fn k =>
          uReverseMap (nPos, Vector.sub (Vector.sub (rTblOpp, q), nPos - 1 - k))))

      val eeComm = buildPositiveCommTable (r, aMat, dVec, betas, rootLens, ffComm)
      val decompF = buildRootDecomps (r, aMat, dVec, betas, ffComm)
      val decompE = buildRootDecomps (r, aMat, dVec, betas, eeComm)

      val simplePos = Vector.tabulate (r, fn i =>
        let
          val ei = Vector.tabulate (r, fn j => if j = i then z1 else z0)
          fun find k =
            if k >= nPos then 0
            else if cmpIntVec (Vector.sub (betas, k), ei) = EQUAL then k
            else find (k + 1)
        in
          find 0
        end)

      val barF = computeBarTable (rootLens, ffComm, decompF, betas)
      val barE = computeBarTable (rootLens, eeComm, decompE, betas)
    in
      {
        rootDatum = rd,
        rootSys = rs,
        rank = r,
        numPos = nPos,
        w0Word = w0Word1,
        aMat = aMat,
        aMatInv = aMatInv,
        dVec = dVec,
        betas = betas,
        rootLens = rootLens,
        simplePos = simplePos,
        ffComm = ffComm,
        eeComm = eeComm,
        rTbl = rTbl,
        rPrimeTbl = rPrimeTbl,
        decompF = decompF,
        decompE = decompE,
        barF = barF,
        barE = barE
      }
    end

  fun fromName (bdg : budget) (name : string) : t =
    make bdg (RootDatum.fromName bdg (name, RootDatum.SC), NONE)

  fun rootDatum (uq : t) : root_datum = #rootDatum uq
  fun rank (uq : t) : int = #rank uq
  fun w0Word (uq : t) : int vector = #w0Word uq

  (* ---- Readable ASCII PBW formatting ---- *)

  fun toString (uq : t, x : elt) : string =
    if List.null x then "0"
    else
      let
        fun fmtGen (g : pbw_gen) : string =
          let
            val pref = if #isPositive g then "E_" else "F_"
            val base = pref ^ Int.toString (#rootIdx g)
          in
            if #power g = 1 then base
            else base ^ "^(" ^ Int.toString (#power g) ^ ")"
          end
        fun fmtK (kp : toral_part) : string list =
          let
            val ks = #kExps kp
            val r = Vector.length ks
            fun lp (i, acc) =
              if i >= r then List.rev acc
              else
                let val e = Vector.sub (ks, i)
                in
                  if e = z0 then lp (i + 1, acc)
                  else if e = z1 then lp (i + 1, ("K_" ^ Int.toString (i + 1)) :: acc)
                  else lp (i + 1, ("K_" ^ Int.toString (i + 1) ^ "^" ^ IntInf.toString e) :: acc)
                end
          in
            lp (0, [])
          end
        fun fmtMono (m : pbw_mono) : string =
          let
            val parts = List.map fmtGen (#fPart m) @ fmtK (#kPart m) @ List.map fmtGen (#ePart m)
          in
            if List.null parts then "1"
            else String.concatWith "*" parts
          end
        fun fmtTerm (c : q_scalar, m : pbw_mono) : string =
          let
            val ms = fmtMono m
            val cs = #toString qRing c
          in
            if ms = "1" then cs
            else if qEqual (c, qOne) then ms
            else if qEqual (c, qNeg qOne) then "-" ^ ms
            else "(" ^ cs ^ ")*" ^ ms
          end
        val _ = uq
      in
        String.concatWith " + " (List.map fmtTerm x)
      end

  (* ---- Bar involution on U_q(g) ---- *)

  fun barU (uq : t, isPos : bool, m : u_mono) : u_elt =
    let
      val rootLens = #rootLens uq
      val commTbl = if isPos then #eeComm uq else #ffComm uq
      val barTbl = if isPos then #barE uq else #barF uq
    in
      List.foldl (fn ((idx, pow), cur) =>
        let
          val bGen = Vector.sub (barTbl, idx)
          val dI = Vector.sub (rootLens, idx)
          fun powBar (k, acc) =
            if k <= 0 then acc
            else powBar (k - 1, uMul (rootLens, commTbl, acc, bGen))
          val raw = powBar (pow, uOne)
          val divPow = if pow <= 1 then raw else uScale (qInv (qFactorial (pow, dI)), raw)
        in
          uMul (rootLens, commTbl, cur, divPow)
        end) uOne m
    end

  fun barInvolution (bdg : budget) (uq : t, x : elt) : elt =
    let
      val () = LieBudget.checkPbwDegree (bdg, "QuantumGrp.barInvolution", eltMaxDeg x)
      val r = #rank uq
      fun barMono (m : pbw_mono) : elt =
        let
          val bf = barU (uq, false, pbwGensToUMono (#fPart m))
          val be = barU (uq, true, pbwGensToUMono (#ePart m))
          val bk : toral_part = {kExps = Vector.map IntInf.~ (#kExps (#kPart m)), binomials = []}
        in
          List.foldl (fn ((cf, fm), acc1) =>
            List.foldl (fn ((ce, em), acc2) =>
              add (uq, acc2, [(qMul (cf, ce),
                {fPart = uMonoToPbwGens (false, fm), kPart = bk, ePart = uMonoToPbwGens (true, em)})]))
              acc1 be) [] bf
        end
      val _ = r
    in
      List.foldl (fn ((c, m), acc) =>
        add (uq, acc, scale (uq, barScalar c, barMono m))) [] x
    end

  fun isBarInvariant (bdg : budget) (uq : t, x : elt) : bool =
    equal (uq, barInvolution bdg (uq, x), x)

  (* ---- Lusztig braid group automorphisms T_i and T_i^-1 ---- *)

  fun applyBraid (bdg : budget, uq : t, i1 : int, isInv : bool, x : elt) : elt =
    let
      val oper = if isInv then "QuantumGrp.braidAutoInv" else "QuantumGrp.braidAuto"
      val () = checkSimpleIdx (oper, uq, i1)
      val p = i1 - 1
      val r = #rank uq
      val nPos = #numPos uq
      val dp = Vector.sub (#dVec uq, p)
      val aMat = #aMat uq
      val rootLens = #rootLens uq

      (* T_p / T_p^-1 on simple Chevalley generator F_j or E_j (0-based j) *)
      fun onSimple (isPos : bool, j : int) : elt =
        if j = p then
          if isPos then
            if isInv then
              (* T_p^-1(E_p) = -K_p^-1 F_p *)
              mulRaw (uq, neg (uq, genKInv (uq, i1)), genF (uq, i1))
            else
              (* T_p(E_p) = -F_p K_p *)
              mulRaw (uq, neg (uq, genF (uq, i1)), genK (uq, i1))
          else
            if isInv then
              (* T_p^-1(F_p) = -E_p K_p *)
              mulRaw (uq, neg (uq, genE (uq, i1)), genK (uq, i1))
            else
              (* T_p(F_p) = -K_p^-1 E_p *)
              mulRaw (uq, neg (uq, genKInv (uq, i1)), genE (uq, i1))
        else
          let
            val m = ~(IntInf.toInt (IntMat.sub (aMat, p, j)))
            val pIdx = Vector.sub (#simplePos uq, p)
            val jIdx = Vector.sub (#simplePos uq, j)
            val mkDiv = if isPos then dividedE else dividedF
            fun loop (s, acc) =
              if s > m then acc
              else
                let
                  val sgn = if s mod 2 = 0 then qOne else qNeg qOne
                  val qFac = if isPos then qPow (~dp * s) else qPow (dp * s)
                  val (leftPow, rightPow) =
                    if isPos then
                      (if isInv then (s, m - s) else (m - s, s))
                    else
                      (if isInv then (m - s, s) else (s, m - s))
                  val prod =
                    mulRaw (uq, mulRaw (uq, mkDiv (uq, pIdx, leftPow), mkDiv (uq, jIdx, 1)),
                            mkDiv (uq, pIdx, rightPow))
                in
                  loop (s + 1, add (uq, acc, scale (uq, qMul (sgn, qFac), prod)))
                end
          in
            loop (0, zero uq)
          end

      (* Pure functional memo table of T_p(F_k) and T_p(E_k) computed in height order *)
      val order =
        ListSort.sort (fn (a, b) => IntInf.compare (vecHeight (Vector.sub (#betas uq, a)),
                                                    vecHeight (Vector.sub (#betas uq, b))))
                      (List.tabulate (nPos, fn k => k))

      fun buildSide (isPos : bool) : elt vector =
        let
          val decomps = if isPos then #decompE uq else #decompF uq
          fun evalMono (tbl : elt option vector, m : u_mono) : elt =
            List.foldl (fn ((idx, pow), cur) =>
              let
                val base = valOf (Vector.sub (tbl, idx))
                val dI = Vector.sub (rootLens, idx)
                fun rep (cnt, acc) =
                  if cnt <= 0 then acc else rep (cnt - 1, mulRaw (uq, acc, base))
                val raw = rep (pow, one uq)
                val divP = if pow <= 1 then raw else scale (uq, qInv (qFactorial (pow, dI)), raw)
              in
                mulRaw (uq, cur, divP)
              end) (one uq) m
          fun fill ([], tbl) = Vector.map valOf tbl
            | fill (k :: ks, tbl) =
                let
                  val img =
                    case Vector.sub (decomps, k) of
                      SimpleRoot j => onSimple (isPos, j)
                    | DerivedRoot {aIdx, bIdx, qLead, invCoeff, otherTerms} =>
                        let
                          val ta = valOf (Vector.sub (tbl, aIdx))
                          val tb = valOf (Vector.sub (tbl, bIdx))
                          val t1 = mulRaw (uq, tb, ta)
                          val t2 = scale (uq, qLead, mulRaw (uq, ta, tb))
                          val t3 =
                            List.foldl (fn ((c, m), acc) =>
                              add (uq, acc, scale (uq, c, evalMono (tbl, m)))) (zero uq) otherTerms
                        in
                          scale (uq, invCoeff, sub (uq, sub (uq, t1, t2), t3))
                        end
                  val tbl' = Vector.tabulate (nPos, fn idx =>
                    if idx = k then SOME img else Vector.sub (tbl, idx))
                in
                  fill (ks, tbl')
                end
        in
          fill (order, Vector.tabulate (nPos, fn _ => NONE))
        end

      val tF = buildSide false
      val tE = buildSide true

      fun applyGens (tbl : elt vector, gs : pbw_gen list) : elt =
        List.foldl (fn (g, cur) =>
          let
            val idx = #rootIdx g
            val pow = #power g
            val base = Vector.sub (tbl, idx)
            val dI = Vector.sub (rootLens, idx)
            fun rep (cnt, acc) = if cnt <= 0 then acc else rep (cnt - 1, mulRaw (uq, acc, base))
            val raw = rep (pow, one uq)
            val divP = if pow <= 1 then raw else scale (uq, qInv (qFactorial (pow, dI)), raw)
          in
            mulRaw (uq, cur, divP)
          end) (one uq) gs

      fun onToral (kp : toral_part) : elt =
        let
          val ks = #kExps kp
          (* T_p(K_j) = K_j K_p^{-a_{p,j}}: s'_j = s_j (j <> p), s'_p = s_p - sum_j s_j * a_{p,j} *)
          val dot =
            let
              fun lp (j, acc) =
                if j >= r then acc
                else lp (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (ks, j), IntMat.sub (aMat, p, j))))
            in
              lp (0, z0)
            end
          val ks' = Vector.tabulate (r, fn j =>
            if j = p then IntInf.- (Vector.sub (ks, p), dot) else Vector.sub (ks, j))
        in
          [(qOne, {fPart = [], kPart = {kExps = ks', binomials = []}, ePart = []})]
        end

      val res =
        List.foldl (fn ((c, m), acc) =>
          let
            val fImg = applyGens (tF, #fPart m)
            val kImg = onToral (#kPart m)
            val eImg = applyGens (tE, #ePart m)
            val term = mulRaw (uq, mulRaw (uq, fImg, kImg), eImg)
          in
            add (uq, acc, scale (uq, c, term))
          end) (zero uq) x
      val () = LieBudget.checkPbwDegree (bdg, oper, eltMaxDeg res)
    in
      res
    end

  fun braidAuto (bdg : budget) (uq : t, i : int, x : elt) : elt =
    applyBraid (bdg, uq, i, false, x)

  fun braidAutoInv (bdg : budget) (uq : t, i : int, x : elt) : elt =
    applyBraid (bdg, uq, i, true, x)

  (* ---- Lusztig Canonical Basis of U_q^-(g) at weight beta ---- *)

  fun enumPbwMonosOfWeight (bdg : budget, uq : t, beta : IntInf.int vector) : u_mono list * bool =
    let
      val r = #rank uq
      val nPos = #numPos uq
      val betas = #betas uq
      val maxDim = #maxWeightDim bdg
      fun maxCopies (rem : IntInf.int vector, b : IntInf.int vector) : int =
        let
          fun lp (j, capOpt) =
            if j >= r then Option.getOpt (capOpt, 0)
            else
              let val bj = Vector.sub (b, j)
              in
                if bj = z0 then lp (j + 1, capOpt)
                else
                  let val q = IntInf.toInt (IntInf.quot (Vector.sub (rem, j), bj))
                  in
                    case capOpt of
                      NONE => lp (j + 1, SOME q)
                    | SOME c => lp (j + 1, SOME (Int.min (c, q)))
                  end
              end
        in
          lp (0, NONE)
        end
      fun subScaled (rem : IntInf.int vector, k : int, b : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (r, fn j => IntInf.- (Vector.sub (rem, j), IntInf.* (zi k, Vector.sub (b, j))))
      fun search (idx : int, rem : IntInf.int vector, curRev : u_mono, acc : u_mono list, cnt : int)
          : u_mono list * int * bool =
        if vecIsZero rem then
          if cnt + 1 > maxDim then (acc, cnt, false)
          else (List.rev curRev :: acc, cnt + 1, true)
        else if idx >= nPos then (acc, cnt, true)
        else
          let
            val b = Vector.sub (betas, idx)
            val cap = maxCopies (rem, b)
            fun lp (k, a, c) =
              if k > cap then (a, c, true)
              else
                let
                  val rem' = if k = 0 then rem else subScaled (rem, k, b)
                  val cur' = if k = 0 then curRev else (idx, k) :: curRev
                  val (a', c', ok) = search (idx + 1, rem', cur', a, c)
                in
                  if not ok then (a', c', false)
                  else lp (k + 1, a', c')
                end
          in
            lp (0, acc, cnt)
          end
      val (monos, _, ok) = search (0, beta, [], [], 0)
    in
      (List.rev monos, ok)
    end

  fun canonicalElements (bdg : budget) (uq : t, beta : IntInf.int vector)
      : (canonical_elt list, canonical_elt list) E.decision =
    let
      val r = #rank uq
      val () =
        if Vector.length beta <> r then
          E.raiseError (E.DimensionMismatch, "QuantumGrp.canonicalElements", "weight length mismatch")
        else
          let
            fun chk i =
              if i >= r then ()
              else if IntInf.< (Vector.sub (beta, i), z0) then
                E.raiseError (E.Domain, "QuantumGrp.canonicalElements", "weight must be non-negative")
              else chk (i + 1)
          in
            chk 0
          end
    in
      if vecIsZero beta then
        E.Decided [{monomial = [], element = one uq, weight = beta}]
      else if IntInf.> (vecHeight beta, zi (#maxPbwDegree bdg)) then
        E.Undetermined {reason = "weight height exceeds maxPbwDegree budget", partial = []}
      else
        let
          val (monoList, okEnum) = enumPbwMonosOfWeight (bdg, uq, beta)
        in
          if not okEnum then
            E.Undetermined {reason = "weight space dimension exceeds maxWeightDim budget", partial = []}
          else
            let
              val monos = Vector.fromList monoList
              val d = Vector.length monos
              val idxMap =
                let
                  fun lp (i, m) =
                    if i >= d then m
                    else lp (i + 1, avlInsert cmpUMono (m, Vector.sub (monos, i), i))
                in
                  lp (0, Leaf)
                end

              (* Compute bar(M_j) = sum_i R_{i,j}(q) M_i *)
              val barCols : q_scalar vector vector =
                Vector.tabulate (d, fn j =>
                  let
                    val b = barU (uq, false, Vector.sub (monos, j))
                    val coeffMap =
                      List.foldl (fn ((c, m), mp) =>
                        case avlFind cmpUMono (idxMap, m) of
                          SOME i => avlInsert Int.compare (mp, i, c)
                        | NONE => mp) Leaf b
                  in
                    Vector.tabulate (d, fn i => Option.getOpt (avlFind Int.compare (coeffMap, i), qZero))
                  end)

              (* Topological sort: edge j -> i if i <> j and R_{i, j} <> 0, placing dependencies first! *)
              val topoOrder : int vector =
                let
                  fun depsOf j =
                    let
                      val col = Vector.sub (barCols, j)
                      fun lp (i, acc) =
                        if i >= d then acc
                        else if i <> j andalso not (qIsZero (Vector.sub (col, i))) then
                          lp (i + 1, i :: acc)
                        else lp (i + 1, acc)
                    in
                      lp (0, [])
                    end
                  fun dfs (u, vis, out) =
                    if Vector.sub (vis, u) then (vis, out)
                    else
                      let
                        val vis1 = Vector.tabulate (d, fn k => k = u orelse Vector.sub (vis, k))
                        val (vis2, out2) =
                          List.foldl (fn (v, (vs, oAcc)) => dfs (v, vs, oAcc)) (vis1, out) (depsOf u)
                      in
                        (vis2, u :: out2)
                      end
                  fun allNodes (u, vis, out) =
                    if u >= d then List.rev out
                    else
                      let val (vis', out') = dfs (u, vis, out)
                      in allNodes (u + 1, vis', out')
                      end
                in
                  Vector.fromList (allNodes (0, Vector.tabulate (d, fn _ => false), []))
                end

              (* Reindex R into topological order: rOrd[i][j] = R_{pi[i], pi[j]} (upper-triangular, diag 1) *)
              fun rOrd (i, j) =
                Vector.sub (Vector.sub (barCols, Vector.sub (topoOrder, j)), Vector.sub (topoOrder, i))

              (* Solve upper-triangular bar-invariance system for each j = 0 .. d - 1:
                 p_{j,j} = 1; for i = j - 1 down to 0:
                   A_i(q) = sum_{k=i+1}^j R_{i,k}(q) * bar(p_{k,j}(q))
                   p_{i,j}(q) = positive-q-degree part of A_i(q) in q Z[q] *)
              fun solveCol (j : int) : q_scalar vector =
                let
                  fun buildDown (i : int, pMap : (int, q_scalar) avl) : (int, q_scalar) avl =
                    if i < 0 then pMap
                    else
                      let
                        fun sumK (k, acc) =
                          if k > j then acc
                          else
                            let
                              val pkj = Option.getOpt (avlFind Int.compare (pMap, k), qZero)
                              val rik = rOrd (i, k)
                            in
                              if qIsZero pkj orelse qIsZero rik then sumK (k + 1, acc)
                              else sumK (k + 1, qAdd (acc, qMul (rik, barScalar pkj)))
                            end
                        val ai = sumK (i + 1, qZero)
                        val pij =
                          if qIsZero ai then qZero
                          else
                            case scalarToLaurentOpt ai of
                              SOME lp => laurentToScalar (positivePartLaurent lp)
                            | NONE =>
                                E.raiseError (E.Domain, "QuantumGrp.canonicalElements",
                                  "non-Laurent bar matrix entry encountered")
                      in
                        buildDown (i - 1, avlInsert Int.compare (pMap, i, pij))
                      end
                  val pMap = buildDown (j - 1, avlInsert Int.compare (Leaf, j, qOne))
                in
                  Vector.tabulate (d, fn i => Option.getOpt (avlFind Int.compare (pMap, i), qZero))
                end

              val results =
                List.tabulate (d, fn j =>
                  let
                    val col = solveCol j
                    val leadMono = Vector.sub (monos, Vector.sub (topoOrder, j))
                    val uTerms =
                      let
                        fun lp (i, acc) =
                          if i >= d then acc
                          else
                            let val c = Vector.sub (col, i)
                            in
                              if qIsZero c then lp (i + 1, acc)
                              else lp (i + 1, uAdd (acc, [(c, Vector.sub (monos, Vector.sub (topoOrder, i)))]))
                            end
                      in
                        lp (0, [])
                      end
                  in
                    {
                      monomial = uMonoToPbwGens (false, leadMono),
                      element = uEltToF (r, uTerms),
                      weight = beta
                    }
                  end)
            in
              E.Decided results
            end
        end
    end

  (* ---- Finite-dimensional irreducible type-1 highest-weight module V_q(lambda) ---- *)

  fun highestWeightRep (bdg : budget) (uq : t, lambda : IntInf.int vector) : (q_rep, int) E.decision =
    let
      val r = #rank uq
      val () =
        if Vector.length lambda <> r then
          E.raiseError (E.DimensionMismatch, "QuantumGrp.highestWeightRep", "highestWeight length mismatch")
        else
          let
            fun chk i =
              if i >= r then ()
              else if IntInf.< (Vector.sub (lambda, i), z0) then
                E.raiseError (E.Domain, "QuantumGrp.highestWeightRep", "highestWeight must be dominant integral")
              else chk (i + 1)
          in
            chk 0
          end
      val maxDim = #maxWeightDim bdg
      val aMat = #aMat uq
      val dVec = #dVec uq
    in
      if maxDim < 1 then
        E.Undetermined {reason = "maxWeightDim budget < 1", partial = 0}
      else if r = 0 then
        E.Decided {
          highestWeight = lambda,
          dim = 1,
          weights = Vector.fromList [lambda],
          eMatrices = Vector.fromList [],
          fMatrices = Vector.fromList [],
          kMatrices = Vector.fromList []
        }
      else
        let
          (* Compute Dynkin label vector of mu = lambda - beta:
             <lambda - beta, alpha_i^v> = lambda_i - sum_j a_{i,j} * beta_j *)
          fun dynkinOfShift (beta : IntInf.int vector) : IntInf.int vector =
            Vector.tabulate (r, fn i =>
              let
                fun dot j acc =
                  if j >= r then acc
                  else dot (j + 1) (IntInf.+ (acc, IntInf.* (IntMat.sub (aMat, i, j), Vector.sub (beta, j))))
              in
                IntInf.- (Vector.sub (lambda, i), dot 0 z0)
              end)

          fun addSimple (beta : IntInf.int vector, i : int) : IntInf.int vector =
            Vector.tabulate (r, fn j => if j = i then IntInf.+ (Vector.sub (beta, j), z1) else Vector.sub (beta, j))

          fun subSimple (beta : IntInf.int vector, i : int) : IntInf.int vector =
            Vector.tabulate (r, fn j => if j = i then IntInf.- (Vector.sub (beta, j), z1) else Vector.sub (beta, j))

          (* Exact sparse/dense incremental Gaussian elimination over Q(q) finding a maximal
             linearly independent subset of candidate rows AND expressing every candidate row
             as a linear combination of the chosen basis rows! *)
          fun selectBasisAndExpand (rows : q_scalar vector vector)
              : {basisIdxs : int list, coeffs : q_scalar vector vector} =
            let
              val s = Vector.length rows
              val nCols = if s = 0 then 0 else Vector.length (Vector.sub (rows, 0))
              (* Echelon basis entries: (pivCol, basisRowIndex, reducedRow, combInBasis)
                 where combInBasis expresses reducedRow as linear combination of selected basis rows. *)
              fun reduceRow (v : q_scalar vector, ech : (int * int * q_scalar vector * (int * q_scalar) list) list)
                  : q_scalar vector * (int * q_scalar) list =
                List.foldl (fn ((pCol, _, eRow, eComb), (curV, curC)) =>
                  let val fac = Vector.sub (curV, pCol)
                  in
                    if qIsZero fac then (curV, curC)
                    else
                      let
                        val v' = Vector.tabulate (nCols, fn j =>
                          qSub (Vector.sub (curV, j), qMul (fac, Vector.sub (eRow, j))))
                        val c' =
                          List.foldl (fn ((bIdx, bc), acc) =>
                            let
                              fun addC [] = [(bIdx, qMul (fac, bc))]
                                | addC ((k, old) :: rest) =
                                    if k = bIdx then (k, qAdd (old, qMul (fac, bc))) :: rest
                                    else (k, old) :: addC rest
                            in
                              addC acc
                            end) curC eComb
                      in
                        (v', c')
                      end
                  end) (v, []) ech

              fun firstNonZero (v : q_scalar vector) : int option =
                let
                  fun lp j =
                    if j >= nCols then NONE
                    else if not (qIsZero (Vector.sub (v, j))) then SOME j
                    else lp (j + 1)
                in
                  lp 0
                end

              (* Process rows 0 .. s - 1 *)
              fun process (k, ech, basisRev, expRev) =
                if k >= s then
                  let
                    val m = List.length basisRev
                    val basisList = List.rev basisRev
                    val expList = List.rev expRev
                    val coeffMat = Vector.fromList (List.map (fn pairs =>
                      Vector.tabulate (m, fn bIdx =>
                        let
                          fun find [] = qZero
                            | find ((idx, c) :: rest) = if idx = bIdx then c else find rest
                        in
                          find pairs
                        end)) expList)
                  in
                    {basisIdxs = basisList, coeffs = coeffMat}
                  end
                else
                  let
                    val row = Vector.sub (rows, k)
                    val (rem, usedComb) = reduceRow (row, ech)
                  in
                    case firstNonZero rem of
                      NONE =>
                        (* Dependent! row = sum (usedComb) of basis rows *)
                        process (k + 1, ech, basisRev, usedComb :: expRev)
                    | SOME pCol =>
                        let
                          val bPos = List.length basisRev
                          val piv = Vector.sub (rem, pCol)
                          val invPiv = qInv piv
                          val normRow = Vector.map (fn x => qMul (invPiv, x)) rem
                          (* normRow = invPiv * (row - sum usedComb) => eComb = invPiv*(e_{bPos} - usedComb) *)
                          val eComb =
                            (bPos, invPiv) :: List.map (fn (bi, c) => (bi, qNeg (qMul (invPiv, c)))) usedComb
                        in
                          process (k + 1, ech @ [(pCol, bPos, normRow, eComb)],
                                   k :: basisRev, [(bPos, qOne)] :: expRev)
                        end
                  end
            in
              process (0, [], [], [])
            end

          (* Weight-space state stored by shift beta:
             globalBasis : int list (global 0-based basis IDs in V_q(lambda))
             eActs : (int * int * q_scalar) list  (fromGlobal, toGlobal, coeff) per simple i
             fActs : (int * int * q_scalar) list  (fromGlobal, toGlobal, coeff) per simple i *)
          type ws_info = {
            ids : int vector,
            dynkin : IntInf.int vector
          }

          val zeroBeta = Vector.tabulate (r, fn _ => z0)
          val initWsMap : (IntInf.int vector, ws_info) avl =
            avlInsert cmpIntVec (Leaf, zeroBeta, {ids = Vector.fromList [0], dynkin = lambda})

          (* Sparse column-action maps: eMap[p][srcId] = (dstId * q_scalar) list, similarly fMap *)
          type action_map = (int, (int * q_scalar) list) avl vector

          val emptyActMap : action_map = Vector.tabulate (r, fn _ => Leaf)

          fun addActEntry (am : action_map, p : int, src : int, dst : int, c : q_scalar) : action_map =
            if qIsZero c then am
            else
              let
                val mp = Vector.sub (am, p)
                val old = Option.getOpt (avlFind Int.compare (mp, src), [])
                fun ins [] = [(dst, c)]
                  | ins ((k, v) :: rest) =
                      if k = dst then
                        let val s = qAdd (v, c)
                        in if qIsZero s then rest else (k, s) :: rest
                        end
                      else (k, v) :: ins rest
                val mp' = avlInsert Int.compare (mp, src, ins old)
              in
                Vector.tabulate (r, fn idx => if idx = p then mp' else Vector.sub (am, idx))
              end

          fun getAct (am : action_map, p : int, src : int) : (int * q_scalar) list =
            Option.getOpt (avlFind Int.compare (Vector.sub (am, p), src), [])

          (* Build height by height starting from h = 1 *)
          fun buildHeights
                (prevLayer : IntInf.int vector list,
                 wsMap : (IntInf.int vector, ws_info) avl,
                 eAct : action_map,
                 fAct : action_map,
                 curDim : int,
                 wtRev : IntInf.int vector list)
              : (q_rep, int) E.decision =
            if List.null prevLayer then
              let
                val totalDim = curDim
                val weightsVec = Vector.fromList (List.rev wtRev)
                fun buildMat (am : action_map, p : int) : q_scalar MatCtx.mat =
                  let
                    val cols = Vector.tabulate (totalDim, fn src =>
                      let val entries = getAct (am, p, src)
                      in
                        Vector.tabulate (totalDim, fn dst =>
                          let
                            fun find [] = qZero
                              | find ((k, c) :: rest) = if k = dst then c else find rest
                          in
                            find entries
                          end)
                      end)
                  in
                    (* Entry (row = dst, col = src) = coeff of v_dst in X(v_src) *)
                    Vector.tabulate (totalDim, fn dst =>
                      Vector.tabulate (totalDim, fn src => Vector.sub (Vector.sub (cols, src), dst)))
                  end
                val eMats = Vector.tabulate (r, fn p => buildMat (eAct, p))
                val fMats = Vector.tabulate (r, fn p => buildMat (fAct, p))
                val kMats = Vector.tabulate (r, fn p =>
                  let val dp = Vector.sub (dVec, p)
                  in
                    Vector.tabulate (totalDim, fn row =>
                      Vector.tabulate (totalDim, fn col =>
                        if row <> col then qZero
                        else
                          let val m = IntInf.toInt (Vector.sub (Vector.sub (weightsVec, row), p))
                          in qPow (dp * m)
                          end))
                  end)
              in
                E.Decided {
                  highestWeight = lambda,
                  dim = totalDim,
                  weights = weightsVec,
                  eMatrices = eMats,
                  fMatrices = fMats,
                  kMatrices = kMats
                }
              end
            else
              (* Collect all unique candidate shifts beta = prev + alpha_i *)
              let
                val candSet =
                  List.foldl (fn (prevBeta, s) =>
                    let
                      fun addI (i, acc) =
                        if i >= r then acc
                        else addI (i + 1, avlInsert cmpIntVec (acc, addSimple (prevBeta, i), ()))
                    in
                      addI (0, s)
                    end) Leaf prevLayer
                fun avlKeys Leaf acc = acc
                  | avlKeys (Node (_, k, (), l, rTree)) acc = avlKeys l (k :: avlKeys rTree acc)
                val candBetas = avlKeys candSet []

                fun processBetas ([], nextLayer, wm, ea, fa, dimAcc, wts) =
                      SOME (nextLayer, wm, ea, fa, dimAcc, wts)
                  | processBetas (beta :: bs, nextLayer, wm, ea, fa, dimAcc, wts) =
                      let
                        (* Gather all parent spaces beta - alpha_i that exist at height h - 1 *)
                        val parentSlots =
                          let
                            fun gather (i, offset, slotsRev, candsRev) =
                              if i >= r then (offset, List.rev slotsRev, List.rev candsRev)
                              else if IntInf.<= (Vector.sub (beta, i), z0) then
                                gather (i + 1, offset, slotsRev, candsRev)
                              else
                                let val prevB = subSimple (beta, i)
                                in
                                  case avlFind cmpIntVec (wm, prevB) of
                                    NONE => gather (i + 1, offset, slotsRev, candsRev)
                                  | SOME info =>
                                      let
                                        val ids = #ids info
                                        val len = Vector.length ids
                                        val newCands =
                                          List.tabulate (len, fn idx =>
                                            (i, Vector.sub (ids, idx), #dynkin info))
                                      in
                                        gather (i + 1, offset + len, (i, offset, info) :: slotsRev,
                                                List.rev newCands @ candsRev)
                                      end
                                end
                          in
                            gather (0, 0, [], [])
                          end
                        val (totalTargetCols, targetSlots, cands) = parentSlots
                      in
                        if List.null cands orelse totalTargetCols = 0 then
                          processBetas (bs, nextLayer, wm, ea, fa, dimAcc, wts)
                        else
                          let
                            (* Map globalId at height h-1 (in parent space beta - alpha_p) to target column *)
                            fun findCol (p : int, gid : int) : int option =
                              let
                                fun lp [] = NONE
                                  | lp ((i, off, info) :: rest) =
                                      if i <> p then lp rest
                                      else
                                        let
                                          val ids = #ids info
                                          val len = Vector.length ids
                                          fun scan k =
                                            if k >= len then NONE
                                            else if Vector.sub (ids, k) = gid then SOME (off + k)
                                            else scan (k + 1)
                                        in
                                          scan 0
                                        end
                              in
                                lp targetSlots
                              end

                            (* For each candidate (i, srcId, srcDynkin) representing F_i * v_{srcId},
                               compute concatenated vector (E_0(F_i v), ..., E_{r-1}(F_i v)):
                               E_p(F_i v) = F_i(E_p v) + delta_{p,i} * [<wt(v), alpha_i^v>]_{q_i} * v *)
                            fun evalCandRow (i : int, srcId : int, srcDynkin : IntInf.int vector) : q_scalar vector =
                              let
                                fun addToMap (col, c, mp) =
                                  if qIsZero c then mp
                                  else
                                    let val old = Option.getOpt (avlFind Int.compare (mp, col), qZero)
                                    in avlInsert Int.compare (mp, col, qAdd (old, c))
                                    end
                                fun forP (p, mp) =
                                  if p >= r then mp
                                  else
                                    let
                                      (* F_i (E_p v_{srcId}) *)
                                      val epTerms = getAct (ea, p, srcId)
                                      val mp1 =
                                        List.foldl (fn ((midId, c1), mAcc) =>
                                          let val fiTerms = getAct (fa, i, midId)
                                          in
                                            List.foldl (fn ((dstId, c2), mAcc2) =>
                                              case findCol (p, dstId) of
                                                SOME col => addToMap (col, qMul (c1, c2), mAcc2)
                                              | NONE => mAcc2) mAcc fiTerms
                                          end) mp epTerms
                                      (* delta_{p, i} * [<wt(v), alpha_i^v>]_{q_i} * v_{srcId} *)
                                      val mp2 =
                                        if p <> i then mp1
                                        else
                                          let
                                            val pairing = IntInf.toInt (Vector.sub (srcDynkin, i))
                                            val qiVal = qInteger (pairing, Vector.sub (dVec, i))
                                          in
                                            case findCol (i, srcId) of
                                              SOME col => addToMap (col, qiVal, mp1)
                                            | NONE => mp1
                                          end
                                    in
                                      forP (p + 1, mp2)
                                    end
                                val sparseRow = forP (0, Leaf)
                              in
                                Vector.tabulate (totalTargetCols, fn col =>
                                  Option.getOpt (avlFind Int.compare (sparseRow, col), qZero))
                              end

                            val candVec = Vector.fromList cands
                            val rowMat = Vector.map evalCandRow candVec
                            val {basisIdxs, coeffs} = selectBasisAndExpand rowMat
                            val mDim = List.length basisIdxs
                          in
                            if mDim = 0 then
                              processBetas (bs, nextLayer, wm, ea, fa, dimAcc, wts)
                            else if dimAcc + mDim > maxDim then
                              NONE
                            else
                              let
                                val newIds = Vector.tabulate (mDim, fn k => dimAcc + k)
                                val dynk = dynkinOfShift beta
                                val wm' = avlInsert cmpIntVec (wm, beta, {ids = newIds, dynkin = dynk})
                                val wts' =
                                  let
                                    fun addW (k, acc) = if k >= mDim then acc else addW (k + 1, dynk :: acc)
                                  in
                                    addW (0, wts)
                                  end
                                (* Record F_i(v_{srcId}) = sum_t coeffs[candIdx][t] * v_{newIds[t]} *)
                                val fa' =
                                  let
                                    val s = Vector.length candVec
                                    fun lp (cIdx, curF) =
                                      if cIdx >= s then curF
                                      else
                                        let
                                          val (i, srcId, _) = Vector.sub (candVec, cIdx)
                                          val cRow = Vector.sub (coeffs, cIdx)
                                          fun addT (t, fA) =
                                            if t >= mDim then fA
                                            else addT (t + 1, addActEntry (fA, i, srcId, Vector.sub (newIds, t), Vector.sub (cRow, t)))
                                        in
                                          lp (cIdx + 1, addT (0, curF))
                                        end
                                  in
                                    lp (0, fa)
                                  end
                                (* Record E_p(v_{newIds[t]}) directly from rowMat[basisIdx] *)
                                val ea' =
                                  let
                                    fun lp ([], _, curE) = curE
                                      | lp (bCandIdx :: rest, t, curE) =
                                          let
                                            val newId = Vector.sub (newIds, t)
                                            val rVec = Vector.sub (rowMat, bCandIdx)
                                            val curE' =
                                              List.foldl (fn ((p, off, info), eA) =>
                                                let
                                                  val pIds = #ids info
                                                  val len = Vector.length pIds
                                                  fun addK (k, eAcc) =
                                                    if k >= len then eAcc
                                                    else
                                                      addK (k + 1,
                                                        addActEntry (eAcc, p, newId, Vector.sub (pIds, k), Vector.sub (rVec, off + k)))
                                                in
                                                  addK (0, eA)
                                                end) curE targetSlots
                                          in
                                            lp (rest, t + 1, curE')
                                          end
                                  in
                                    lp (basisIdxs, 0, ea)
                                  end
                              in
                                processBetas (bs, beta :: nextLayer, wm', ea', fa', dimAcc + mDim, wts')
                              end
                          end
                      end
              in
                case processBetas (candBetas, [], wsMap, eAct, fAct, curDim, wtRev) of
                  NONE => E.Undetermined {reason = "representation dimension exceeds maxWeightDim budget", partial = curDim}
                | SOME (nextLayer, wm', ea', fa', dim', wts') =>
                    buildHeights (List.rev nextLayer, wm', ea', fa', dim', wts')
              end
        in
          buildHeights ([zeroBeta], initWsMap, emptyActMap, emptyActMap, 1, [lambda])
        end
    end

  (* ---- Evaluate PBW root generators E_k and F_k as matrices on a q_rep ---- *)

  fun matId (n : int) : q_scalar MatCtx.mat =
    Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then qOne else qZero))

  fun matZero (n : int) : q_scalar MatCtx.mat =
    Vector.tabulate (n, fn _ => Vector.tabulate (n, fn _ => qZero))

  fun matScale (c : q_scalar, m : q_scalar MatCtx.mat) : q_scalar MatCtx.mat =
    if qIsZero c then matZero (Vector.length m)
    else if qEqual (c, qOne) then m
    else Vector.map (Vector.map (fn x => qMul (c, x))) m

  fun matIsZero (m : q_scalar MatCtx.mat) : bool =
    let
      val n = Vector.length m
      fun row i =
        if i >= n then true
        else
          let
            val r = Vector.sub (m, i)
            val cols = Vector.length r
            fun col j = if j >= cols then true else qIsZero (Vector.sub (r, j)) andalso col (j + 1)
          in
            col 0 andalso row (i + 1)
          end
    in
      row 0
    end

  fun matEqual (a : q_scalar MatCtx.mat, b : q_scalar MatCtx.mat) : bool =
    let
      val n = Vector.length a
    in
      n = Vector.length b andalso
      let
        fun row i =
          if i >= n then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val c = Vector.length ra
              fun col j =
                if j >= c then true
                else qEqual (Vector.sub (ra, j), Vector.sub (rb, j)) andalso col (j + 1)
            in
              c = Vector.length rb andalso col 0 andalso row (i + 1)
            end
      in
        row 0
      end
    end

  fun matVecMul (m : q_scalar MatCtx.mat, v : q_scalar vector) : q_scalar vector =
    let
      val rows = Vector.length m
      val cols = Vector.length v
    in
      Vector.tabulate (rows, fn i =>
        let
          val row = Vector.sub (m, i)
          fun lp (j, acc) =
            if j >= cols then acc
            else
              let
                val a = Vector.sub (row, j)
                val b = Vector.sub (v, j)
              in
                if qIsZero a orelse qIsZero b then lp (j + 1, acc)
                else lp (j + 1, qAdd (acc, qMul (a, b)))
              end
        in
          lp (0, qZero)
        end)
    end

  fun evalRootMatrices (uq : t, isPos : bool, rep : q_rep) : q_scalar MatCtx.mat vector =
    let
      val nPos = #numPos uq
      val d = #dim rep
      val rootLens = #rootLens uq
      val decomps = if isPos then #decompE uq else #decompF uq
      val simpleMats = if isPos then #eMatrices rep else #fMatrices rep
      val order =
        ListSort.sort (fn (a, b) => IntInf.compare (vecHeight (Vector.sub (#betas uq, a)),
                                                    vecHeight (Vector.sub (#betas uq, b))))
                      (List.tabulate (nPos, fn k => k))

      fun evalUMonoMat (tbl : q_scalar MatCtx.mat option vector, m : u_mono) : q_scalar MatCtx.mat =
        List.foldl (fn ((idx, pow), cur) =>
          let
            val base = valOf (Vector.sub (tbl, idx))
            val dI = Vector.sub (rootLens, idx)
            fun repPow (k, acc) = if k <= 0 then acc else repPow (k - 1, MatCtx.mul qRing (acc, base))
            val raw = repPow (pow, matId d)
            val divP = if pow <= 1 then raw else matScale (qInv (qFactorial (pow, dI)), raw)
          in
            MatCtx.mul qRing (cur, divP)
          end) (matId d) m

      fun fill ([], tbl) = Vector.map valOf tbl
        | fill (k :: ks, tbl) =
            let
              val mk =
                case Vector.sub (decomps, k) of
                  SimpleRoot p => Vector.sub (simpleMats, p)
                | DerivedRoot {aIdx, bIdx, qLead, invCoeff, otherTerms} =>
                    let
                      val ma = valOf (Vector.sub (tbl, aIdx))
                      val mb = valOf (Vector.sub (tbl, bIdx))
                      val t1 = MatCtx.mul qRing (mb, ma)
                      val t2 = matScale (qLead, MatCtx.mul qRing (ma, mb))
                      val t3 =
                        List.foldl (fn ((c, m), acc) =>
                          MatCtx.add qRing (acc, matScale (c, evalUMonoMat (tbl, m)))) (matZero d) otherTerms
                    in
                      matScale (invCoeff, MatCtx.subMat qRing (MatCtx.subMat qRing (t1, t2), t3))
                    end
              val tbl' = Vector.tabulate (nPos, fn idx => if idx = k then SOME mk else Vector.sub (tbl, idx))
            in
              fill (ks, tbl')
            end
    in
      fill (order, Vector.tabulate (nPos, fn _ => NONE))
    end

  (* Apply a U_q^-(g) element x to the highest-weight vector v_0 in rep *)
  fun applyUMinusToHighest (uq : t, fRootMats : q_scalar MatCtx.mat vector, rep : q_rep, x : elt) : q_scalar vector =
    let
      val d = #dim rep
      val rootLens = #rootLens uq
      val v0 = Vector.tabulate (d, fn i => if i = 0 then qOne else qZero)
      fun applyFMono (gs : pbw_gen list) : q_scalar vector =
        (* Apply rightmost generator first! *)
        List.foldr (fn (g, vec) =>
          let
            val m = Vector.sub (fRootMats, #rootIdx g)
            val pow = #power g
            val dI = Vector.sub (rootLens, #rootIdx g)
            fun rep (k, v) = if k <= 0 then v else rep (k - 1, matVecMul (m, v))
            val raw = rep (pow, vec)
          in
            if pow <= 1 then raw
            else
              let val sc = qInv (qFactorial (pow, dI))
              in Vector.map (fn a => qMul (sc, a)) raw
              end
          end) v0 gs
      val zeroV = Vector.tabulate (d, fn _ => qZero)
    in
      List.foldl (fn ((c, m), acc) =>
        let val v = applyFMono (#fPart m)
        in Vector.tabulate (d, fn i => qAdd (Vector.sub (acc, i), qMul (c, Vector.sub (v, i))))
        end) zeroV x
    end

  (* Convert Dynkin-label difference (lambda - mu) to exact root-shift vector beta = aMat^-1 * (lambda - mu). *)
  fun dynkinDiffToRootShift (uq : t, lambda : IntInf.int vector, mu : IntInf.int vector) : IntInf.int vector =
    let
      val r = #rank uq
      val inv = #aMatInv uq
      val diff = vecSub (lambda, mu)
    in
      Vector.tabulate (r, fn i =>
        let
          fun lp (j, acc) =
            if j >= r then Q.num acc
            else lp (j + 1, Q.+ (acc, Q.* (RatMat.sub (inv, i, j), Q.fromIntInf (Vector.sub (diff, j)))))
        in
          lp (0, Q.zero)
        end)
    end

  (* ---- Kashiwara Crystal Basis B(lambda) extracted from Lusztig canonical basis at q = 0 ---- *)

  fun crystalBasis (bdg : budget) (uq : t, lambda : IntInf.int vector)
      : (crystal_graph, int) E.decision =
    case highestWeightRep bdg (uq, lambda) of
      E.Undetermined u => E.Undetermined u
    | E.Decided rep =>
        let
          val r = #rank uq
          val d = #dim rep
          val dVec = #dVec uq
          val weights = #weights rep
          val fRootMats = evalRootMatrices (uq, false, rep)

          (* Collect distinct weight shifts beta = lambda - mu of rep *)
          val shiftSet =
            let
              fun lp (i, m) =
                if i >= d then m
                else
                  let
                    val mu = Vector.sub (weights, i)
                    val beta = dynkinDiffToRootShift (uq, lambda, mu)
                  in
                    lp (i + 1, avlInsert cmpIntVec (m, beta, mu))
                  end
            in
              lp (0, Leaf)
            end
          fun avlToList Leaf acc = acc
            | avlToList (Node (_, k, v, l, rTree)) acc = avlToList l ((k, v) :: avlToList rTree acc)
          val distinctShifts =
            ListSort.sort (fn ((b1, _), (b2, _)) =>
              case IntInf.compare (vecHeight b1, vecHeight b2) of
                EQUAL => cmpIntVec (b1, b2)
              | ord => ord) (avlToList shiftSet [])

          fun qVecIsZero (v : q_scalar vector) : bool =
            let
              val n = Vector.length v
              fun lp i = if i >= n then true else qIsZero (Vector.sub (v, i)) andalso lp (i + 1)
            in
              lp 0
            end

          (* Project canonical basis B_beta onto V_q(lambda) for every weight beta of V_q(lambda) *)
          fun gatherCanBasis ([], acc) = E.Decided (List.rev acc)
            | gatherCanBasis ((beta, mu) :: rest, acc) =
                case canonicalElements bdg (uq, beta) of
                  E.Undetermined {reason, ...} =>
                    E.Undetermined {reason = reason, partial = List.length acc}
                | E.Decided cands =>
                    let
                      val surviving =
                        List.foldl (fn (ce, sAcc) =>
                          let val vec = applyUMinusToHighest (uq, fRootMats, rep, #element ce)
                          in if qVecIsZero vec then sAcc else (mu, #monomial ce, vec) :: sAcc
                          end) [] cands
                    in
                      gatherCanBasis (rest, List.rev surviving @ acc)
                    end
        in
          case gatherCanBasis (distinctShifts, []) of
            E.Undetermined u => E.Undetermined u
          | E.Decided canList =>
              let
                val canVec = Vector.fromList canList
                val nNodes = Vector.length canVec
                (* Build change-of-basis matrix P whose columns are the canonical basis vectors u_0..u_{d-1} *)
                val pMat : q_scalar MatCtx.mat =
                  Vector.tabulate (d, fn row =>
                    Vector.tabulate (nNodes, fn col =>
                      Vector.sub (#3 (Vector.sub (canVec, col)), row)))
                val pInv = valOf (MatCtx.invOpt qFieldCtx pMat)

                (* Compute Kashiwara crystal arrows (eEdges, fEdges) for each simple i = 0 .. r - 1
                   via exact U_{q_i}(sl_2) string decomposition and evaluation at q = 0! *)
                fun crystalArrowsForI (p : int) : (int * int) list =
                  let
                    val dp = Vector.sub (dVec, p)
                    val eCan = MatCtx.mul qRing (pInv, MatCtx.mul qRing (Vector.sub (#eMatrices rep, p), pMat))
                    val fCan = MatCtx.mul qRing (pInv, MatCtx.mul qRing (Vector.sub (#fMatrices rep, p), pMat))

                    (* Kernel of E_p^can (column vectors v with eCan * v = 0, i.e., v^T * eCan^T = 0) *)
                    val kerRows = MatCtx.ker qFieldCtx (MatCtx.transpose eCan)
                    val nKer = Vector.length kerRows

                    (* Group kernel vectors by weight (project each kernel vector onto weight spaces) *)
                    fun splitByWeight (v : q_scalar vector) : (IntInf.int vector * q_scalar vector) list =
                      let
                        val byWt =
                          let
                            fun lp (idx, mp) =
                              if idx >= d then mp
                              else
                                let val c = Vector.sub (v, idx)
                                in
                                  if qIsZero c then lp (idx + 1, mp)
                                  else
                                    let
                                      val wt = #1 (Vector.sub (canVec, idx))
                                      val old = Option.getOpt (avlFind cmpIntVec (mp, wt), [])
                                    in
                                      lp (idx + 1, avlInsert cmpIntVec (mp, wt, (idx, c) :: old))
                                    end
                                end
                          in
                            lp (0, Leaf)
                          end
                      in
                        List.map (fn (wt, pairs) =>
                          (wt, Vector.tabulate (d, fn idx =>
                            let
                              fun find [] = qZero
                                | find ((k, c) :: rest) = if k = idx then c else find rest
                            in
                              find pairs
                            end))) (avlToList byWt [])
                      end

                    (* Collect homogeneous highest-weight basis vectors of U_{q_p}(sl_2) *)
                    val hwByWt : (IntInf.int vector, q_scalar vector list) avl =
                      let
                        fun lp (k, mp) =
                          if k >= nKer then mp
                          else
                            let
                              val parts = splitByWeight (Vector.sub (kerRows, k))
                              val mp' =
                                List.foldl (fn ((wt, vec), m) =>
                                  let val old = Option.getOpt (avlFind cmpIntVec (m, wt), [])
                                  in avlInsert cmpIntVec (m, wt, vec :: old)
                                  end) mp parts
                            in
                              lp (k + 1, mp')
                            end
                      in
                        lp (0, Leaf)
                      end

                    (* Extract linearly independent basis per weight, then generate F_p^{(k)} strings! *)
                    val (strColsRev, strFEdgesRev) =
                      List.foldl (fn ((wt, vecs), (colsAcc, edgesAcc)) =>
                        let
                          val rref = MatCtx.echelonForm qFieldCtx (Vector.fromList vecs)
                          val rk = #rank rref
                          val ech = #echelon rref
                          val strLen = IntInf.toInt (Vector.sub (wt, p))
                          fun addStrings (j, cA, eA) =
                            if j >= rk then (cA, eA)
                            else
                              let
                                val h0 = Vector.sub (ech, j)
                                fun genStr (step, curV, curIdx, ca, ea) =
                                  let
                                    val ca' = curV :: ca
                                  in
                                    if step >= strLen then (ca', ea)
                                    else
                                      let
                                        val nxtV =
                                          let
                                            val raw = matVecMul (fCan, curV)
                                            val sc = qInv (qInteger (step + 1, dp))
                                          in
                                            Vector.map (fn x => qMul (sc, x)) raw
                                          end
                                      in
                                        genStr (step + 1, nxtV, curIdx + 1, ca', (curIdx, curIdx + 1) :: ea)
                                      end
                                  end
                                val startIdx = List.length cA
                                val (cA', eA') = genStr (0, h0, startIdx, cA, eA)
                              in
                                addStrings (j + 1, cA', eA')
                              end
                        in
                          addStrings (0, colsAcc, edgesAcc)
                        end) ([], []) (avlToList hwByWt [])

                    val strCols = Vector.fromList (List.rev strColsRev)
                    (* S has columns = string basis vectors in canonical coordinates *)
                    val sMat = Vector.tabulate (d, fn row =>
                      Vector.tabulate (d, fn col => Vector.sub (Vector.sub (strCols, col), row)))
                    val sInv = valOf (MatCtx.invOpt qFieldCtx sMat)

                    (* fTilde in string basis: entry (dst, src) = 1 for each (src, dst) in strFEdges *)
                    val fTildeStr =
                      Vector.tabulate (d, fn dst =>
                        Vector.tabulate (d, fn src =>
                          if List.exists (fn (a, b) => a = src andalso b = dst) strFEdgesRev then qOne
                          else qZero))

                    (* Transform back to canonical basis: fTildeCan = S * fTildeStr * S^-1 *)
                    val fTildeCan = MatCtx.mul qRing (sMat, MatCtx.mul qRing (fTildeStr, sInv))

                    (* Evaluate fTildeCan at q = 0: each column a has at most one 1 at row b => edge (a -> b) *)
                    fun extractEdges (src, acc) =
                      if src >= d then List.rev acc
                      else
                        let
                          fun findDst dst =
                            if dst >= d then NONE
                            else
                              let val entry = Vector.sub (Vector.sub (fTildeCan, dst), src)
                              in
                                case evalAtZeroOpt entry of
                                  SOME q0 => if q0 = Q.one then SOME dst else findDst (dst + 1)
                                | NONE => findDst (dst + 1)
                              end
                        in
                          case findDst 0 of
                            NONE => extractEdges (src + 1, acc)
                          | SOME dst => extractEdges (src + 1, (src, dst) :: acc)
                        end
                  in
                    extractEdges (0, [])
                  end

                val arrowsByGen = Vector.tabulate (r, crystalArrowsForI)
                val nodes = Vector.tabulate (d, fn id =>
                  let
                    val (wt, pbwLbl, _) = Vector.sub (canVec, id)
                    fun gatherF (p, acc) =
                      if p >= r then List.rev acc
                      else
                        let
                          val edges = Vector.sub (arrowsByGen, p)
                          val found = List.filter (fn (src, _) => src = id) edges
                        in
                          gatherF (p + 1, List.map (fn (_, dst) => (p + 1, dst)) found @ acc)
                        end
                    fun gatherE (p, acc) =
                      if p >= r then List.rev acc
                      else
                        let
                          val edges = Vector.sub (arrowsByGen, p)
                          val found = List.filter (fn (_, dst) => dst = id) edges
                        in
                          gatherE (p + 1, List.map (fn (src, _) => (p + 1, src)) found @ acc)
                        end
                  in
                    {
                      id = id,
                      weight = wt,
                      pbwLabel = pbwLbl,
                      eEdges = gatherE (0, []),
                      fEdges = gatherF (0, [])
                    }
                  end)
              in
                E.Decided {highestWeight = lambda, nodes = nodes}
              end
        end

  (* ---- Factorized Universal Quantum R-Matrix and Quantum Yang-Baxter Verification ---- *)

  fun rMatrix (bdg : budget) (uq : t, rep1 : q_rep, rep2 : q_rep)
      : (q_scalar MatCtx.mat, int) E.decision =
    let
      val d1 = #dim rep1
      val d2 = #dim rep2
      val d12 = d1 * d2
    in
      if d12 > #maxWeightDim bdg then
        E.Undetermined {reason = "tensor dimension exceeds maxWeightDim budget", partial = d12}
      else
        let
          val r = #rank uq
          val nPos = #numPos uq
          val dVec = #dVec uq
          val aMat = #aMat uq
          val rootLens = #rootLens uq
          val lam1 = #highestWeight rep1
          val lam2 = #highestWeight rep2

          (* Compute root shifts beta_a = lam1 - mu_a and gamma_b = lam2 - nu_b *)
          val shifts1 = Vector.map (fn mu => dynkinDiffToRootShift (uq, lam1, mu)) (#weights rep1)
          val shifts2 = Vector.map (fn nu => dynkinDiffToRootShift (uq, lam2, nu)) (#weights rep2)

          (* Normalized diagonal factor f~(v_a (x) w_b) = q^{(lam1|lam2) - (mu_a|nu_b)}
             where (lam1|lam2) - (mu_a|nu_b) = (lam1|gamma) + (beta|lam2) - (beta|gamma) in Z! *)
          fun diagExp (a : int, b : int) : int =
            let
              val beta = Vector.sub (shifts1, a)
              val gamma = Vector.sub (shifts2, b)
              fun dotLam (lam, sh) =
                let
                  fun lp (i, acc) =
                    if i >= r then acc
                    else
                      lp (i + 1, acc + IntInf.toInt (Vector.sub (sh, i)) * Vector.sub (dVec, i)
                                       * IntInf.toInt (Vector.sub (lam, i)))
                in
                  lp (0, 0)
                end
              fun dotBG () =
                let
                  fun outer (i, acc) =
                    if i >= r then acc
                    else
                      let val bi = IntInf.toInt (Vector.sub (beta, i))
                      in
                        if bi = 0 then outer (i + 1, acc)
                        else
                          let
                            val di = Vector.sub (dVec, i)
                            fun inner (j, aAcc) =
                              if j >= r then aAcc
                              else
                                let val gj = IntInf.toInt (Vector.sub (gamma, j))
                                in
                                  if gj = 0 then inner (j + 1, aAcc)
                                  else inner (j + 1, aAcc + bi * gj * di * IntInf.toInt (IntMat.sub (aMat, i, j)))
                                end
                          in
                            outer (i + 1, inner (0, acc))
                          end
                      end
                in
                  outer (0, 0)
                end
            in
              dotLam (lam1, gamma) + dotLam (lam2, beta) - dotBG ()
            end

          val fDiag : q_scalar MatCtx.mat =
            Vector.tabulate (d12, fn row =>
              Vector.tabulate (d12, fn col =>
                if row <> col then qZero
                else qPow (diagExp (row div d2, row mod d2))))

          (* Evaluate PBW root matrices rho1(E_k) and rho2(F_k) *)
          val eMats1 = evalRootMatrices (uq, true, rep1)
          val fMats2 = evalRootMatrices (uq, false, rep2)

          (* Apply Theta_k for k = 0 .. N - 1 on the left: R = Theta_{N-1} * ... * Theta_0 * fDiag *)
          fun buildThetaK (k : int) : q_scalar MatCtx.mat =
            let
              val ek = Vector.sub (eMats1, k)
              val fk = Vector.sub (fMats2, k)
              val dk = Vector.sub (rootLens, k)
              val diffK = qDiff dk
              fun loop (n : int, ekPow : q_scalar MatCtx.mat, fkPow : q_scalar MatCtx.mat,
                        diffPow : q_scalar, acc : q_scalar MatCtx.mat) : q_scalar MatCtx.mat =
                if matIsZero ekPow orelse matIsZero fkPow then acc
                else
                  let
                    val sgn = if n mod 2 = 0 then qOne else qNeg qOne
                    val coeff =
                      qDiv (qMul (sgn, qMul (qPow (~dk * (n * (n - 1) div 2)), diffPow)),
                            qFactorial (n, dk))
                    val kron = MatCtx.kronecker qRing (ekPow, fkPow)
                    val acc' = MatCtx.add qRing (acc, matScale (coeff, kron))
                    val ekNext = MatCtx.mul qRing (ekPow, ek)
                    val fkNext = MatCtx.mul qRing (fkPow, fk)
                  in
                    loop (n + 1, ekNext, fkNext, qMul (diffPow, diffK), acc')
                  end
            in
              loop (1, ek, fk, diffK, matId d12)
            end

          fun applyAllTheta (k : int, curR : q_scalar MatCtx.mat) : q_scalar MatCtx.mat =
            if k >= nPos then curR
            else applyAllTheta (k + 1, MatCtx.mul qRing (buildThetaK k, curR))
        in
          E.Decided (applyAllTheta (0, fDiag))
        end
    end

  fun checkYangBaxter (bdg : budget) (uq : t, r1 : q_rep, r2 : q_rep, r3 : q_rep) : bool =
    let
      val d1 = #dim r1
      val d2 = #dim r2
      val d3 = #dim r3
      val d123 = d1 * d2 * d3
      val () = LieBudget.checkWeightDim (bdg, "QuantumGrp.checkYangBaxter", d123)
    in
      case (rMatrix bdg (uq, r1, r2), rMatrix bdg (uq, r1, r3), rMatrix bdg (uq, r2, r3)) of
        (E.Decided r12, E.Decided r13, E.Decided r23) =>
          let
            (* Embed R12, R13, R23 onto V1 (x) V2 (x) V3 with basis index (i*d2 + j)*d3 + k *)
            fun embedR12 () : q_scalar MatCtx.mat =
              MatCtx.kronecker qRing (r12, matId d3)

            fun embedR23 () : q_scalar MatCtx.mat =
              MatCtx.kronecker qRing (matId d1, r23)

            fun embedR13 () : q_scalar MatCtx.mat =
              Vector.tabulate (d123, fn row =>
                let
                  val i = row div (d2 * d3)
                  val remR = row mod (d2 * d3)
                  val j = remR div d3
                  val k = remR mod d3
                in
                  Vector.tabulate (d123, fn col =>
                    let
                      val i' = col div (d2 * d3)
                      val remC = col mod (d2 * d3)
                      val j' = remC div d3
                      val k' = remC mod d3
                    in
                      if j <> j' then qZero
                      else Vector.sub (Vector.sub (r13, i * d3 + k), i' * d3 + k')
                    end)
                end)

            val m12 = embedR12 ()
            val m13 = embedR13 ()
            val m23 = embedR23 ()

            (* Sparse-aware matrix multiply for fast 27x27 / 64x64 Q(q) verification *)
            fun sparseMul (a : q_scalar MatCtx.mat, b : q_scalar MatCtx.mat) : q_scalar MatCtx.mat =
              let
                val n = Vector.length a
                val bSparse = Vector.tabulate (n, fn row =>
                  let
                    val rVec = Vector.sub (b, row)
                    fun lp (c, acc) =
                      if c >= n then acc
                      else
                        let val v = Vector.sub (rVec, c)
                        in if qIsZero v then lp (c + 1, acc) else lp (c + 1, (c, v) :: acc)
                        end
                  in
                    lp (0, [])
                  end)
                fun mulRow (i : int) : q_scalar vector =
                  let
                    val aRow = Vector.sub (a, i)
                    fun lpK (k, mp) =
                      if k >= n then mp
                      else
                        let val aik = Vector.sub (aRow, k)
                        in
                          if qIsZero aik then lpK (k + 1, mp)
                          else
                            let
                              val mp' =
                                List.foldl (fn ((j, bkj), m) =>
                                  let
                                    val old = Option.getOpt (avlFind Int.compare (m, j), qZero)
                                  in
                                    avlInsert Int.compare (m, j, qAdd (old, qMul (aik, bkj)))
                                  end) mp (Vector.sub (bSparse, k))
                            in
                              lpK (k + 1, mp')
                            end
                        end
                    val rowMap = lpK (0, Leaf)
                  in
                    Vector.tabulate (n, fn j => Option.getOpt (avlFind Int.compare (rowMap, j), qZero))
                  end
              in
                Vector.tabulate (n, mulRow)
              end

            val lhs = sparseMul (sparseMul (m12, m13), m23)
            val rhs = sparseMul (sparseMul (m23, m13), m12)
          in
            matEqual (lhs, rhs)
          end
      | _ => false
    end
end
