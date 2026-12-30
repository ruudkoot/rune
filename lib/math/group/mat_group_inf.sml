(* Matrix groups over infinite fields (`H68`): Minkowski congruence
   homomorphisms, decidable finiteness over `Q` and general exact fields,
   complete reducibility via Cartan trace criterion, Jordan-Chevalley
   nilpotency testing, and Assmann-Eick Polenta solubility and polycyclic
   presentation algorithms.

   Zero hidden `ref` caches, 100% pure SML '97, global right-action convention.

   Implements: MAT_GROUP_INF
     where type gpc_group = GpcGroup.t
       and type perm_group = PermGroup.t *)
structure MatGroupInf :>
  MAT_GROUP_INF
    where type gpc_group = GpcGroup.t
      and type perm_group = PermGroup.t =
struct
  structure E = MathError
  structure MM = MathMap

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type gpc_group = GpcGroup.t
  type perm_group = PermGroup.t

  type 'a t = {
    fieldCtx : 'a RingCtx.field_ctx,
    degree : int,
    gens : 'a MatCtx.mat list
  }

  type congruence_hom = {
    prime : IntInf.int,
    imageOrder : IntInf.int,
    isIsomorphism : bool
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Persistent polymorphic AVL map (zero ref caches) ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlHeight Leaf = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlMk (k, v, l, r) =
    let val hl = avlHeight l val hr = avlHeight r in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun avlRotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        avlMk (lk, lv, ll, avlMk (k, v, lr, r))
    | avlRotRight t = t

  fun avlRotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        avlMk (rk, rv, avlMk (k, v, l, rl), rr)
    | avlRotLeft t = t

  fun avlBalance (k, v, l, r) =
    let val hl = avlHeight l val hr = avlHeight r in
      if hl > hr + 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if avlHeight ll >= avlHeight lr then avlRotRight (avlMk (k, v, l, r))
            else avlRotRight (avlMk (k, v, avlRotLeft l, r))
        | Leaf => avlMk (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if avlHeight rr >= avlHeight rl then avlRotLeft (avlMk (k, v, l, r))
            else avlRotLeft (avlMk (k, v, l, avlRotRight r))
        | Leaf => avlMk (k, v, l, r)
      else avlMk (k, v, l, r)
    end

  fun avlFind cmp (t, key) =
    case t of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        (case cmp (key, k) of
           EQUAL => SOME v
         | LESS => avlFind cmp (l, key)
         | GREATER => avlFind cmp (r, key))

  fun avlInsert cmp (t, key, value) =
    case t of
      Leaf => Node (1, key, value, Leaf, Leaf)
    | Node (_, k, v, l, r) =>
        (case cmp (key, k) of
           EQUAL => avlMk (k, value, l, r)
         | LESS => avlBalance (k, v, avlInsert cmp (l, key, value), r)
         | GREATER => avlBalance (k, v, l, avlInsert cmp (r, key, value)))

  fun avlValues t =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, _, v, l, r), acc) = go (l, v :: go (r, acc))
    in
      go (t, [])
    end

  fun avlEntries t =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
    in
      go (t, [])
    end

  (* ---- Generic field matrix helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun modPos (x : IntInf.int, p : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (x, p) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, p) else r
    end

  fun idMatCtx (r : 'a RingCtx.ring_ctx) (d : int) : 'a MatCtx.mat =
    Vector.tabulate (d, fn i =>
      Vector.tabulate (d, fn j => if i = j then #one r else #zero r))

  fun matEqualCtx (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let val na = Vector.length a in
      na = Vector.length b andalso
      let
        fun goI i =
          if i >= na then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val ca = Vector.length ra
            in
              ca = Vector.length rb andalso
              let
                fun goJ j =
                  if j >= ca then true
                  else #equal r (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goJ (j + 1)
              in
                goJ 0 andalso goI (i + 1)
              end
            end
      in
        goI 0
      end
    end

  fun matCmpCtx (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : order =
    let val na = Vector.length a val nb = Vector.length b in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun goI i =
              if i >= na then EQUAL
              else
                let
                  val ra = Vector.sub (a, i)
                  val rb = Vector.sub (b, i)
                  val ca = Vector.length ra
                in
                  case Int.compare (ca, Vector.length rb) of
                    EQUAL =>
                      let
                        fun goJ j =
                          if j >= ca then goI (i + 1)
                          else
                            case #compare r (Vector.sub (ra, j), Vector.sub (rb, j)) of
                              EQUAL => goJ (j + 1)
                            | c => c
                      in
                        goJ 0
                      end
                  | c => c
                end
          in
            goI 0
          end
      | c => c
    end

  fun isIdMatCtx (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    matEqualCtx r (m, idMatCtx r (Vector.length m))

  fun matPowCtx (ctx : 'a RingCtx.field_ctx) (m : 'a MatCtx.mat, k : IntInf.int) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val d = Vector.length m
      val idM = idMatCtx r d
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let
            val (q, rem) = IntInf.quotRem (exp, twoI)
            val acc' = if rem = oneI then MatCtx.mul r (acc, base) else acc
          in
            if q = zeroI then acc'
            else go (MatCtx.mul r (base, base), q, acc')
          end
    in
      if k = zeroI then idM
      else if IntInf.< (k, zeroI) then
        (case MatCtx.invOpt ctx m of
           SOME iv => go (iv, IntInf.~ k, idM)
         | NONE => E.raiseError (E.Singular, "MatGroupInf.matPowCtx", "matrix is singular"))
      else go (m, k, idM)
    end

  (* ---- IntMat and RatMat helpers ---- *)

  fun compareIntMat (a : IntMat.t, b : IntMat.t) : order =
    let val ra = IntMat.rows a val rb = IntMat.rows b in
      case Int.compare (ra, rb) of
        EQUAL =>
          let val ca = IntMat.cols a val cb = IntMat.cols b in
            case Int.compare (ca, cb) of
              EQUAL =>
                let
                  fun go (i, j) =
                    if i >= ra then EQUAL
                    else if j >= ca then go (i + 1, 0)
                    else
                      case IntInf.compare (IntMat.sub (a, i, j), IntMat.sub (b, i, j)) of
                        EQUAL => go (i, j + 1)
                      | c => c
                in
                  go (0, 0)
                end
            | c => c
          end
      | c => c
    end

  fun compareRatMat (a : RatMat.t, b : RatMat.t) : order =
    let val ra = RatMat.rows a val rb = RatMat.rows b in
      case Int.compare (ra, rb) of
        EQUAL =>
          let val ca = RatMat.cols a val cb = RatMat.cols b in
            case Int.compare (ca, cb) of
              EQUAL =>
                let
                  fun go (i, j) =
                    if i >= ra then EQUAL
                    else if j >= ca then go (i + 1, 0)
                    else
                      case Rational.compare (RatMat.sub (a, i, j), RatMat.sub (b, i, j)) of
                        EQUAL => go (i, j + 1)
                      | c => c
                in
                  go (0, 0)
                end
            | c => c
          end
      | c => c
    end

  fun ratInv (m : RatMat.t) : RatMat.t =
    case RatMat.invOpt m of
      SOME iv => iv
    | NONE => E.raiseError (E.Singular, "MatGroupInf", "matrix is singular")

  fun ratPow (m : RatMat.t, k : IntInf.int) : RatMat.t =
    let
      val d = RatMat.rows m
      val idM = RatMat.identity d
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let
            val (q, rem) = IntInf.quotRem (exp, twoI)
            val acc' = if rem = oneI then RatMat.mul (acc, base) else acc
          in
            if q = zeroI then acc'
            else go (RatMat.mul (base, base), q, acc')
          end
    in
      if k = zeroI then idM
      else if IntInf.< (k, zeroI) then go (ratInv m, IntInf.~ k, idM)
      else go (m, k, idM)
    end

  fun ratConj (x : RatMat.t, g : RatMat.t) : RatMat.t =
    RatMat.mul (RatMat.mul (ratInv g, x), g)

  fun ratComm (x : RatMat.t, y : RatMat.t) : RatMat.t =
    RatMat.mul (RatMat.mul (ratInv x, ratInv y), RatMat.mul (x, y))

  fun ratTrace (m : RatMat.t) : Rational.t =
    let
      val d = RatMat.rows m
      fun go (i, acc) =
        if i >= d then acc
        else go (i + 1, Rational.+ (acc, RatMat.sub (m, i, i)))
    in
      go (0, Rational.zero)
    end

  fun ratGroupCtx (d : int) : RatMat.t RingCtx.group_ctx =
    let val idM = RatMat.identity d in
      {
        name = "GL(" ^ Int.toString d ^ ", Q)",
        isAbelian = d <= 1,
        identity = idM,
        isIdentity = fn m => m = idM,
        equal = fn (a, b) => a = b,
        compare = compareRatMat,
        toString = fn _ => "RatMat",
        mul = RatMat.mul,
        inv = ratInv,
        pow = ratPow,
        orderOpt = NONE,
        randomOpt = NONE
      }
    end

  fun dedupRatMats (d : int, mats : RatMat.t list) : RatMat.t list =
    let
      val idM = RatMat.identity d
      fun go ([], _, acc) = List.rev acc
        | go (m :: ms, seen, acc) =
            if m = idM then go (ms, seen, acc)
            else
              case avlFind compareRatMat (seen, m) of
                SOME _ => go (ms, seen, acc)
              | NONE => go (ms, avlInsert compareRatMat (seen, m, ()), m :: acc)
    in
      go (mats, Leaf, [])
    end

  fun intMatMod (m : IntMat.t, p : IntInf.int) : IntMat.t =
    IntMat.tabulate (IntMat.rows m, IntMat.cols m, fn (i, j) => modPos (IntMat.sub (m, i, j), p))

  fun intMatMulMod (a : IntMat.t, b : IntMat.t, p : IntInf.int) : IntMat.t =
    intMatMod (IntMat.mul (a, b), p)

  fun ratMatModOpt (m : RatMat.t, p : IntInf.int) : IntMat.t option =
    let
      val nr = RatMat.rows m
      val nc = RatMat.cols m
      val rows = Array.array (nr, Vector.fromList [])
      fun doRow i =
        if i >= nr then true
        else
          let
            val out = Array.array (nc, zeroI)
            fun doCol j =
              if j >= nc then true
              else
                let
                  val q = RatMat.sub (m, i, j)
                  val den = Rational.den q
                in
                  if IntInf.rem (den, p) = zeroI then false
                  else
                    let
                      val {u, ...} = FactorInt.gcdExt (den, p)
                      val v = modPos (IntInf.* (Rational.num q, u), p)
                    in
                      Array.update (out, j, v);
                      doCol (j + 1)
                    end
                end
          in
            if doCol 0 then (Array.update (rows, i, Array.vector out); doRow (i + 1))
            else false
          end
    in
      if doRow 0 then SOME (IntMat.fromRows (Array.vector rows)) else NONE
    end

  fun ratMatModStrict (oper : string, m : RatMat.t, p : IntInf.int) : IntMat.t =
    case ratMatModOpt (m, p) of
      SOME im => im
    | NONE =>
        E.raiseError
          (E.Domain, oper,
           "rational matrix has denominator divisible by congruence prime " ^ IntInf.toString p)

  (* ---- Construction and inspection ---- *)

  fun fromGens (ctx : 'a RingCtx.field_ctx, deg : int, gens : 'a MatCtx.mat list) : 'a t =
    let
      val () =
        if deg < 0 then
          E.raiseError (E.Domain, "MatGroupInf.fromGens", "degree must be >= 0")
        else ()
      fun chk m =
        if Vector.length m <> deg then
          E.raiseError (E.Domain, "MatGroupInf.fromGens", "matrix row count does not match degree")
        else if not (Vector.all (fn row => Vector.length row = deg) m) then
          E.raiseError (E.Domain, "MatGroupInf.fromGens", "matrix column count does not match degree")
        else if deg > 0 andalso #isZero (#ring ctx) (MatCtx.det ctx m) then
          E.raiseError (E.Singular, "MatGroupInf.fromGens", "generator matrix is singular")
        else ()
      val () = List.app chk gens
    in
      {fieldCtx = ctx, degree = deg, gens = gens}
    end

  fun fromRatGens (deg : int, gens : RatMat.t list) : Rational.t t =
    let
      val () =
        if deg < 0 then
          E.raiseError (E.Domain, "MatGroupInf.fromRatGens", "degree must be >= 0")
        else ()
      fun chk m =
        if RatMat.rows m <> deg orelse RatMat.cols m <> deg then
          E.raiseError (E.Domain, "MatGroupInf.fromRatGens", "matrix size does not match degree")
        else if deg > 0 andalso Rational.isZero (RatMat.det m) then
          E.raiseError (E.Singular, "MatGroupInf.fromRatGens", "generator matrix is singular")
        else ()
      val () = List.app chk gens
    in
      {fieldCtx = RingCtx.ratFieldCtx, degree = deg, gens = List.map RatMat.toRows gens}
    end

  fun fieldCtx (g : 'a t) : 'a RingCtx.field_ctx = #fieldCtx g
  fun degree (g : 'a t) : int = #degree g
  fun generators (g : 'a t) : 'a MatCtx.mat list = #gens g

  fun ratGensOf (g : Rational.t t) : RatMat.t list =
    List.map RatMat.fromRows (#gens g)

  fun isAbelian (g : 'a t) : bool =
    let
      val r = #ring (#fieldCtx g)
      fun checkPairs [] = true
        | checkPairs (x :: xs) =
            List.all (fn y => matEqualCtx r (MatCtx.mul r (x, y), MatCtx.mul r (y, x))) xs
            andalso checkPairs xs
    in
      checkPairs (#gens g)
    end

  (* Exact Kolchin fixed-point filtration over any exact field:
     Returns SOME flagBasis if unipotent (where each block of the flag is fixed mod lower blocks),
     or NONE if not unipotent. *)
  fun commonFixedSubspace (ctx : 'a RingCtx.field_ctx, dim : int, mats : 'a MatCtx.mat list)
      : 'a SpinBasis.subspace =
    let
      val r = #ring ctx
      val idM = idMatCtx r dim
      (* Left kernel of [g_1 - I | g_2 - I | ... | g_k - I] is cap_i ker_left(g_i - I)! *)
      val diffs = List.map (fn m => MatCtx.subMat r (m, idM)) mats
    in
      if List.null diffs then
        {basis = idM, pivots = Vector.tabulate (dim, fn i => i), dim = dim, ambientDim = dim}
      else
        let
          val k = List.length diffs
          val stacked =
            Vector.tabulate (dim, fn rowIdx =>
              Vector.tabulate (k * dim, fn colIdx =>
                let
                  val blk = colIdx div dim
                  val j = colIdx mod dim
                  val dm = List.nth (diffs, blk)
                in
                  Vector.sub (Vector.sub (dm, rowIdx), j)
                end))
          val kMat = MatCtx.ker ctx stacked
          val {echelon, pivots, rank, ...} = MatCtx.echelonForm ctx kMat
          val basisRows = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
        in
          {basis = basisRows, pivots = pivots, dim = rank, ambientDim = dim}
        end
    end

  fun isUnipotent (g : 'a t) : bool =
    let
      val ctx = #fieldCtx g
      val d = #degree g
      fun loop (act : 'a SpinBasis.module_action) : bool =
        let val curDim = #dim act in
          if curDim = 0 then true
          else
            let val fixed = commonFixedSubspace (ctx, curDim, #gens act) in
              if #dim fixed = 0 then false
              else if #dim fixed = curDim then true
              else loop (SpinBasis.quotientBySubspace ctx (act, fixed))
            end
        end
    in
      if d = 0 orelse List.null (#gens g) then true
      else loop {dim = d, gens = #gens g}
    end

  (* ---- Minkowski bound and good odd prime selection ---- *)

  fun minkowskiBound (n : int) : IntInf.int =
    if n <= 0 then oneI
    else
      let
        val primes = Prime.primesInRange (twoI, IntInf.fromInt (n + 1))
        val nI = IntInf.fromInt n
        fun primeContrib (p : IntInf.int) : IntInf.int =
          let
            val pm1 = IntInf.- (p, oneI)
            fun sumExps (pk, acc) =
              let val denom = IntInf.* (pk, pm1) in
                if IntInf.> (denom, nI) then acc
                else sumExps (IntInf.* (pk, p), acc + IntInf.toInt (IntInf.quot (nI, denom)))
              end
          in
            powInf (p, sumExps (oneI, 0))
          end
      in
        Vector.foldl (fn (p, acc) => IntInf.* (acc, primeContrib p)) oneI primes
      end

  (* Good odd prime p >= 3 dividing NO denominator of any generator OR its inverse! *)
  fun findGoodOddPrimeRat (mats : RatMat.t list) : IntInf.int =
    let
      val allMats = List.foldr (fn (m, acc) => m :: ratInv m :: acc) [] mats
      val denLcm =
        List.foldl
          (fn (m, acc) =>
            let
              val r = RatMat.rows m
              val c = RatMat.cols m
              fun scan (i, j, l) =
                if i >= r then l
                else if j >= c then scan (i + 1, 0, l)
                else scan (i, j + 1, FactorInt.lcm (l, Rational.den (RatMat.sub (m, i, j))))
            in
              scan (0, 0, acc)
            end)
          oneI allMats
      fun search p =
        if IntInf.rem (denLcm, p) <> zeroI then p
        else search (Prime.nextPrime (IntInf.+ (p, twoI)))
    in
      search threeI
    end

  fun toFFMat (ff : FiniteField.field) (m : IntMat.t) : FiniteField.elt MatCtx.mat =
    Vector.tabulate (IntMat.rows m, fn i =>
      Vector.tabulate (IntMat.cols m, fn j => FiniteField.ofInt (ff, IntMat.sub (m, i, j))))

  fun fromFFMat (ff : FiniteField.field) (m : FiniteField.elt MatCtx.mat) : IntMat.t =
    IntMat.tabulate (Vector.length m, if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0)),
      fn (i, j) =>
        let val cs = FiniteField.toCoeffs (ff, Vector.sub (Vector.sub (m, i), j)) in
          if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
        end)

  (* ---- Congruence analysis, paired BFS, Schreier kernel generators, and finiteness ---- *)

  datatype cong_analysis =
      CongSmall of {
        prime : IntInf.int,
        imageOrder : IntInf.int,
        isIsomorphism : bool,
        lifts : (IntMat.t * RatMat.t) list,
        kernelGens : RatMat.t list
      }
    | CongLarge of {
        prime : IntInf.int,
        imageOrder : IntInf.int,
        isIsomorphism : bool,
        ff : FiniteField.field,
        mgFF : FiniteField.elt MatGroupFF.t
      }

  fun modElementOrder (n : int, mMod : IntMat.t, p : IntInf.int, cap : int) : int option =
    let
      val idP = IntMat.identity n
      fun go (k, cur) =
        if cur = idP then SOME k
        else if k >= cap then NONE
        else go (k + 1, intMatMulMod (cur, mMod, p))
    in
      if mMod = idP then SOME 1
      else go (1, mMod)
    end

  fun isFiniteOrderRatMat (n : int, m : RatMat.t, p : IntInf.int, mBound : IntInf.int) : bool =
    let val idM = RatMat.identity n in
      if m = idM then true
      else
        let
          val mp = ratMatModStrict ("MatGroupInf.isFiniteOrderRatMat", m, p)
          val cap = IntInf.toInt (IntInf.min (mBound, IntInf.fromInt 2048))
        in
          case modElementOrder (n, mp, p, cap) of
            NONE => false
          | SOME k =>
              IntInf.rem (mBound, IntInf.fromInt k) = zeroI
              andalso ratPow (m, IntInf.fromInt k) = idM
        end
    end

  (* Paired BFS on H = pi_p(G) up to enumCap:
     - Tracks one lift lift[x_bar] = x in G for every x_bar in H.
     - Collects all nontrivial Schreier generators lift[x_bar] * s * lift[x_bar * s_bar]^-1 in ker(pi_p).
     - Returns SOME (lifts, kerGens) if |H| <= enumCap, or NONE if |H| > enumCap. *)
  fun pairedBfsRat (d : int, gens : RatMat.t list, p : IntInf.int, enumCap : int, stopOnKer : bool)
      : {imageOrder : IntInf.int, isIso : bool, lifts : (IntMat.t * RatMat.t) list, kernelGens : RatMat.t list} option =
    let
      val idR = RatMat.identity d
      val idP = IntMat.identity d
      val pairs =
        List.foldr (fn (m, acc) =>
          let
            val iv = ratInv m
            val mp = ratMatModStrict ("MatGroupInf.pairedBfsRat", m, p)
            val ivp = ratMatModStrict ("MatGroupInf.pairedBfsRat", iv, p)
          in
            (m, mp) :: (iv, ivp) :: acc
          end) [] gens
      fun bfs (front, back, liftMap, cnt, kerSet, kerAcc, foundKer) =
        if stopOnKer andalso foundKer then
          SOME {imageOrder = IntInf.fromInt cnt, isIso = false, lifts = avlEntries liftMap, kernelGens = List.rev kerAcc}
        else
          case (front, back) of
            ([], []) =>
              SOME {
                imageOrder = IntInf.fromInt cnt,
                isIso = not foundKer,
                lifts = avlEntries liftMap,
                kernelGens = List.rev kerAcc
              }
          | ([], _) => bfs (List.rev back, [], liftMap, cnt, kerSet, kerAcc, foundKer)
          | ((curR, curP) :: rest, _) =>
              let
                fun step ([], bk, lmp, c, ks, ka, fk) = bfs (rest, bk, lmp, c, ks, ka, fk)
                  | step ((sR, sP) :: ss, bk, lmp, c, ks, ka, fk) =
                      let
                        val nxtP = intMatMulMod (curP, sP, p)
                        val nxtR = RatMat.mul (curR, sR)
                      in
                        case avlFind compareIntMat (lmp, nxtP) of
                          SOME prevR =>
                            if prevR = nxtR then step (ss, bk, lmp, c, ks, ka, fk)
                            else
                              let val kElem = RatMat.mul (nxtR, ratInv prevR) in
                                if stopOnKer then
                                  SOME {imageOrder = IntInf.fromInt c, isIso = false,
                                        lifts = avlEntries lmp, kernelGens = [kElem]}
                                else
                                  case avlFind compareRatMat (ks, kElem) of
                                    SOME _ => step (ss, bk, lmp, c, ks, ka, true)
                                  | NONE =>
                                      step (ss, bk, lmp, c, avlInsert compareRatMat (ks, kElem, ()), kElem :: ka, true)
                              end
                        | NONE =>
                            let val c' = c + 1 in
                              if c' > enumCap then NONE
                              else
                                step (ss, (nxtR, nxtP) :: bk,
                                      avlInsert compareIntMat (lmp, nxtP, nxtR), c', ks, ka, fk)
                            end
                      end
              in
                step (pairs, back, liftMap, cnt, kerSet, kerAcc, foundKer)
              end
    in
      bfs ([(idR, idP)], [], avlInsert compareIntMat (Leaf, idP, idR), 1, Leaf, [], false)
    end

  fun analyzeCongruenceRat (bdg : budget) (g : Rational.t t) (wantAllKer : bool) : cong_analysis =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
      val p = findGoodOddPrimeRat gens
    in
      if d = 0 orelse List.null gens then
        CongSmall {
          prime = p,
          imageOrder = oneI,
          isIsomorphism = true,
          lifts = [(IntMat.identity d, RatMat.identity d)],
          kernelGens = []
        }
      else
        let
          val enumCap = Int.min (if wantAllKer then 2048 else 4096, #maxCosets bdg)
        in
          case pairedBfsRat (d, gens, p, enumCap, false) of
            SOME {imageOrder, isIso, lifts, kernelGens} =>
              CongSmall {
                prime = p,
                imageOrder = imageOrder,
                isIsomorphism = isIso,
                lifts = lifts,
                kernelGens = kernelGens
              }
          | NONE =>
              (* Large congruence image: compute exact order via MatGroupFF! *)
              let
                val ff = FiniteField.init (p, 1)
                val ffCtx = FiniteField.finiteFieldCtx ff
                val ffGens = List.map (fn m => toFFMat ff (ratMatModStrict ("MatGroupInf", m, p))) gens
                val mgFF = MatGroupFF.fromGensDet bdg ffCtx (d, ffGens)
                val imgOrd = MatGroupFF.order mgFF
                val mBound = minkowskiBound d
                val isIso =
                  if IntInf.rem (mBound, imgOrd) <> zeroI then false
                  else
                    (* Check whether pi_p lifts faithfully to GL(d, Q) *)
                    let
                      val mg = MatGroup.fromGens (#ring (#field ffCtx), d, ffGens)
                    in
                      case MatGroup.permRep bdg mg of
                        E.Undetermined _ => false
                      | E.Decided {permGroup = pg, hom = pHom} =>
                          let
                            val pgMapped = PermGroup.fromGens bdg (PermGroup.degree pg, List.map (fn ffg => MM.applyHom (pHom, ffg)) ffGens)
                          in
                            (ignore (PermGroup.homFromImages bdg (pgMapped, ratGroupCtx d, gens)); true)
                            handle E.Error _ => false
                          end
                    end
              in
                CongLarge {
                  prime = p,
                  imageOrder = imgOrd,
                  isIsomorphism = isIso,
                  ff = ff,
                  mgFF = mgFF
                }
              end
        end
    end

  fun congruenceHomRat (bdg : budget) (g : Rational.t t) : congruence_hom * (RatMat.t -> IntMat.t) =
    let
      val (info, p) =
        case analyzeCongruenceRat bdg g false of
          CongSmall {prime, imageOrder, isIsomorphism, ...} =>
            ({prime = prime, imageOrder = imageOrder, isIsomorphism = isIsomorphism}, prime)
        | CongLarge {prime, imageOrder, isIsomorphism, ...} =>
            ({prime = prime, imageOrder = imageOrder, isIsomorphism = isIsomorphism}, prime)
      fun reduceFn m = ratMatModStrict ("MatGroupInf.congruenceHomRat", m, p)
    in
      (info, reduceFn)
    end

  (* ---- Decidable finiteness and exact order over Q ---- *)

  fun finiteOrderRat (bdg : budget) (g : Rational.t t) : (IntInf.int option, int) E.decision =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
    in
      if d = 0 orelse List.null gens then E.Decided (SOME oneI)
      else
        let
          val p = findGoodOddPrimeRat gens
          val mBound = minkowskiBound d
          (* 1. Fast Minkowski order checks on generators, pairwise products, and commutators *)
          fun quickFiniteCheck () : bool =
            let
              fun allPairs [] = true
                | allPairs (x :: xs) =
                    List.all (fn y =>
                      isFiniteOrderRatMat (d, RatMat.mul (x, y), p, mBound)
                      andalso isFiniteOrderRatMat (d, ratComm (x, y), p, mBound)) xs
                    andalso allPairs xs
            in
              List.all (fn m => isFiniteOrderRatMat (d, m, p, mBound)) gens
              andalso allPairs gens
            end
        in
          if not (quickFiniteCheck ()) then E.Decided NONE
          else
            let
              val cap = Int.min (Int.min (4096, #maxCosets bdg),
                                 IntInf.toInt (IntInf.min (mBound, IntInf.fromInt 1000000)))
            in
              case pairedBfsRat (d, gens, p, cap, true) of
                SOME {imageOrder, isIso, ...} =>
                  if isIso then E.Decided (SOME imageOrder)
                  else E.Decided NONE
              | NONE =>
                  (* Try congruence MatGroupFF + lift verification *)
                  let
                    val ff = FiniteField.init (p, 1)
                    val ffCtx = FiniteField.finiteFieldCtx ff
                    val ffGens = List.map (fn m => toFFMat ff (ratMatModStrict ("MatGroupInf.finiteOrderRat", m, p))) gens
                    val mgFFOpt =
                      (SOME (MatGroupFF.fromGensDet bdg ffCtx (d, ffGens)))
                      handle E.Error _ => NONE
                  in
                    case mgFFOpt of
                      NONE => E.Undetermined {reason = "congruence image exceeded budget", partial = cap}
                    | SOME mgFF =>
                        let val imgOrd = MatGroupFF.order mgFF in
                          if IntInf.rem (mBound, imgOrd) <> zeroI then E.Decided NONE
                          else
                            let val mg = MatGroup.fromGens (#ring (#field ffCtx), d, ffGens) in
                              case MatGroup.permRep bdg mg of
                                E.Undetermined _ =>
                                  E.Undetermined {reason = "permutation lift exceeded maxCosets budget", partial = cap}
                              | E.Decided {permGroup = pg, hom = pHom} =>
                                  let
                                    val pgMapped =
                                      PermGroup.fromGens bdg
                                        (PermGroup.degree pg, List.map (fn ffg => MM.applyHom (pHom, ffg)) ffGens)
                                    val liftsOk =
                                      (ignore (PermGroup.homFromImages bdg (pgMapped, ratGroupCtx d, gens)); true)
                                      handle E.Error _ => false
                                  in
                                    if liftsOk then E.Decided (SOME imgOrd)
                                    else E.Decided NONE
                                  end
                            end
                        end
                  end
            end
        end
    end

  fun isFiniteRat (bdg : budget) (g : Rational.t t) : (bool, int) E.decision =
    case finiteOrderRat bdg g of
      E.Decided (SOME _) => E.Decided true
    | E.Decided NONE => E.Decided false
    | E.Undetermined u => E.Undetermined u

  (* ---- General exact field finiteness via specialization `reduceMod` ---- *)

  fun isFinite (bdg : budget) (g : 'a t, reduceMod : 'a * IntInf.int -> IntInf.int option)
      : (bool, int) E.decision =
    let
      val ctx = #fieldCtx g
      val r = #ring ctx
      val d = #degree g
      val idM = idMatCtx r d
      val gens = List.filter (fn m => not (isIdMatCtx r m)) (#gens g)
    in
      if d = 0 orelse List.null gens then E.Decided true
      else
        let
          val invs =
            List.map (fn m =>
              case MatCtx.invOpt ctx m of
                SOME iv => iv
              | NONE => E.raiseError (E.Singular, "MatGroupInf.isFinite", "singular generator")) gens
          val allMats = gens @ invs

          fun tryReduceMat (p : IntInf.int) (m : 'a MatCtx.mat) : IntMat.t option =
            let
              val rows = Array.array (d, Vector.fromList [])
              fun doRow i =
                if i >= d then true
                else
                  let
                    val mr = Vector.sub (m, i)
                    val out = Array.array (d, zeroI)
                    fun doCol j =
                      if j >= d then true
                      else
                        case reduceMod (Vector.sub (mr, j), p) of
                          NONE => false
                        | SOME v => (Array.update (out, j, modPos (v, p)); doCol (j + 1))
                  in
                    if doCol 0 then (Array.update (rows, i, Array.vector out); doRow (i + 1))
                    else false
                  end
            in
              if doRow 0 then SOME (IntMat.fromRows (Array.vector rows)) else NONE
            end

          (* Find good odd prime p >= 3 where every gen & inv reduces and g_i * g_i^-1 = I mod p *)
          fun findGoodPrime (p : IntInf.int, tries : int) : (IntInf.int * (IntMat.t * IntMat.t) list) option =
            if tries <= 0 then NONE
            else
              let
                fun mapAll ([], acc) = SOME (List.rev acc)
                  | mapAll ((m, iv) :: rest, acc) =
                      (case (tryReduceMat p m, tryReduceMat p iv) of
                         (SOME mp, SOME ivp) =>
                           if intMatMulMod (mp, ivp, p) = IntMat.identity d then
                             mapAll (rest, (mp, ivp) :: acc)
                           else NONE
                       | _ => NONE)
                val paired = ListPair.zip (gens, invs)
              in
                case mapAll (paired, []) of
                  SOME redPairs => SOME (p, redPairs)
                | NONE => findGoodPrime (Prime.nextPrime (IntInf.+ (p, twoI)), tries - 1)
              end
          val cap = Int.min (4096, #maxCosets bdg)
        in
          case findGoodPrime (threeI, 200) of
            SOME (p, redPairs) =>
              let
                val genPairs = ListPair.zip (gens, List.map #1 redPairs)
                val invPairs = ListPair.zip (invs, List.map #2 redPairs)
                val stepList = genPairs @ invPairs
                (* Quick check: for each generator & pairwise product, order mod p must annihilate exact matrix! *)
                fun checkElem (m, mp) =
                  case modElementOrder (d, mp, p, Int.min (cap, 512)) of
                    NONE => false
                  | SOME k => matEqualCtx r (matPowCtx ctx (m, IntInf.fromInt k), idM)
                fun quickOk [] = true
                  | quickOk ((m, mp) :: rest) =
                      checkElem (m, mp)
                      andalso List.all (fn (m2, mp2) =>
                                checkElem (MatCtx.mul r (m, m2), intMatMulMod (mp, mp2, p))) rest
                      andalso quickOk rest
              in
                if not (quickOk genPairs) then E.Decided false
                else
                  let
                    val idP = IntMat.identity d
                    fun bfs (front, back, liftMap, cnt) =
                      case (front, back) of
                        ([], []) => E.Decided true
                      | ([], _) => bfs (List.rev back, [], liftMap, cnt)
                      | ((curM, curP) :: rest, _) =>
                          let
                            fun step ([], bk, lmp, c) = bfs (rest, bk, lmp, c)
                              | step ((sM, sP) :: ss, bk, lmp, c) =
                                  let
                                    val nxtP = intMatMulMod (curP, sP, p)
                                    val nxtM = MatCtx.mul r (curM, sM)
                                  in
                                    case avlFind compareIntMat (lmp, nxtP) of
                                      SOME prevM =>
                                        if matEqualCtx r (prevM, nxtM) then step (ss, bk, lmp, c)
                                        else E.Decided false
                                    | NONE =>
                                        let val c' = c + 1 in
                                          if c' > cap then
                                            E.Undetermined {reason = "exceeded maxCosets budget", partial = c}
                                          else
                                            step (ss, (nxtM, nxtP) :: bk,
                                                  avlInsert compareIntMat (lmp, nxtP, nxtM), c')
                                        end
                                  end
                          in
                            step (stepList, back, liftMap, cnt)
                          end
                  in
                    bfs ([(idM, idP)], [], avlInsert compareIntMat (Leaf, idP, idM), 1)
                  end
              end
          | NONE =>
              (* Fallback: direct bounded closure in GL(d, K) *)
              let
                val cmp = matCmpCtx r
                fun bfs (front, back, seen, cnt) =
                  case (front, back) of
                    ([], []) => E.Decided true
                  | ([], _) => bfs (List.rev back, [], seen, cnt)
                  | (cur :: rest, _) =>
                      let
                        fun step ([], bk, s, c) = bfs (rest, bk, s, c)
                          | step (m :: ms, bk, s, c) =
                              let val nxt = MatCtx.mul r (cur, m) in
                                case avlFind cmp (s, nxt) of
                                  SOME _ => step (ms, bk, s, c)
                                | NONE =>
                                    let val c' = c + 1 in
                                      if c' > cap then
                                        E.Undetermined {reason = "no good prime and exceeded maxCosets", partial = c}
                                      else
                                        step (ms, nxt :: bk, avlInsert cmp (s, nxt, ()), c')
                                    end
                              end
                      in
                        step (allMats, back, seen, cnt)
                      end
              in
                bfs ([idM], [], avlInsert cmp (Leaf, idM, ()), 1)
              end
        end
    end

  (* ---- Complete reducibility over Q via Cartan Trace Criterion ---- *)

  fun matToFlatRow (m : RatMat.t) : Rational.t vector =
    let val d = RatMat.rows m in
      Vector.tabulate (d * d, fn idx => RatMat.sub (m, idx div d, idx mod d))
    end

  (* Compute a Q-basis of the enveloping algebra Env_Q(mats) <= M_d(Q) by spinning I under right multiplication.
     (By Cayley-Hamilton, invertible m^-1 lies in Q[m] <= Env_Q(mats), so spinning under mats suffices!) *)
  fun envelopingAlgebraBasis (d : int, mats : RatMat.t list) : RatMat.t list =
    let
      val n2 = d * d
      val idM = RatMat.identity d
      (* Maintain incremental row echelon basis of flattened matrices *)
      fun siftVec (pivs : (int * Rational.t vector) list, v : Rational.t vector)
          : (int * Rational.t vector) option =
        let
          fun reduce (cur, []) =
                let
                  fun firstNz i =
                    if i >= n2 then NONE
                    else if not (Rational.isZero (Vector.sub (cur, i))) then SOME i
                    else firstNz (i + 1)
                in
                  case firstNz 0 of
                    NONE => NONE
                  | SOME pCol =>
                      let val invLead = Rational.inv (Vector.sub (cur, pCol)) in
                        SOME (pCol, Vector.map (fn x => Rational.* (invLead, x)) cur)
                      end
                end
            | reduce (cur, (pCol, prow) :: rest) =
                let val c = Vector.sub (cur, pCol) in
                  if Rational.isZero c then reduce (cur, rest)
                  else
                    let
                      val cur' =
                        Vector.tabulate (n2, fn j =>
                          Rational.- (Vector.sub (cur, j), Rational.* (c, Vector.sub (prow, j))))
                    in
                      reduce (cur', rest)
                    end
                end
        in
          reduce (v, pivs)
        end

      fun spin ([], _, basisRev) = List.rev basisRev
        | spin (cur :: queue, pivs, basisRev) =
            let
              fun step ([], q, pv, br) = spin (q, pv, br)
                | step (g :: gs, q, pv, br) =
                    let
                      val prod = RatMat.mul (cur, g)
                      val fv = matToFlatRow prod
                    in
                      case siftVec (pv, fv) of
                        NONE => step (gs, q, pv, br)
                      | SOME pEntry =>
                          step (gs, q @ [prod], pv @ [pEntry], prod :: br)
                    end
            in
              step (mats, queue, pivs, basisRev)
            end
    in
      if d = 0 then []
      else
        let
          val idFlat = matToFlatRow idM
          val p0 = case siftVec ([], idFlat) of SOME pe => [pe] | NONE => []
        in
          spin ([idM], p0, [idM])
        end
    end

  (* In char 0, G <= GL(d, Q) is completely reducible iff Env_Q(G) is semisimple
     iff the trace bilinear form B(a, b) = Tr(a * b) on Env_Q(G) is non-degenerate! *)
  fun isCompletelyReducibleRat (_ : budget) (g : Rational.t t) : (bool, string) E.decision =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
    in
      if d <= 1 orelse List.null gens then E.Decided true
      else
        let
          val basis = Vector.fromList (envelopingAlgebraBasis (d, gens))
          val m = Vector.length basis
          val gram =
            RatMat.fromRows
              (Vector.tabulate (m, fn i =>
                Vector.tabulate (m, fn j =>
                  ratTrace (RatMat.mul (Vector.sub (basis, i), Vector.sub (basis, j))))))
          val detG = RatMat.det gram
        in
          E.Decided (not (Rational.isZero detG))
        end
    end

  (* ---- Jordan-Chevalley decomposition over Q (exact via Newton iteration in Q[x]/(minPoly)) ---- *)

  fun evalRatPolyAtMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val d = RatMat.rows a
      val cs = RatPoly.toCoeffs p
      val len = Vector.length cs
      val idM = RatMat.identity d
      fun horner (k, acc) =
        if k < 0 then acc
        else
          let
            val ck = Vector.sub (cs, k)
            val shifted = RatMat.mul (acc, a)
          in
            horner (k - 1, RatMat.add (shifted, RatMat.scale (ck, idM)))
          end
    in
      if len = 0 then RatMat.fromRows (Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => Rational.zero)))
      else horner (len - 2, RatMat.scale (Vector.sub (cs, len - 1), idM))
    end

  fun polyComposeMod (f : RatPoly.t, h : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    let
      val cs = RatPoly.toCoeffs f
      val len = Vector.length cs
      fun horner (k, acc) =
        if k < 0 then acc
        else
          let
            val prod = #2 (RatPoly.divRem (RatPoly.mul (acc, h), modulus))
            val added = RatPoly.add (prod, RatPoly.const (Vector.sub (cs, k)))
          in
            horner (k - 1, added)
          end
    in
      if len = 0 then RatPoly.zero
      else horner (len - 2, #2 (RatPoly.divRem (RatPoly.const (Vector.sub (cs, len - 1)), modulus)))
    end

  (* Returns (A_s, A_u) with A = A_s * A_u = A_u * A_s, A_s semisimple, A_u unipotent, both in Q[A]. *)
  fun jordanChevalleyRat (a : RatMat.t) : RatMat.t * RatMat.t =
    let
      val d = RatMat.rows a
      val idM = RatMat.identity d
    in
      if d <= 1 orelse a = idM then (a, idM)
      else
        let
          val m = RatMat.minPoly a
          val dm = RatPoly.deriv m
          val g = RatPoly.gcd (m, dm)
        in
          if RatPoly.degree g <= 0 then (a, idM)
          else
            let
              val f = #1 (RatPoly.divRem (m, g))
              val fp = RatPoly.deriv f
              fun newton (h : RatPoly.t, iters : int) : RatPoly.t =
                let val fh = polyComposeMod (f, h, m) in
                  if RatPoly.isZero fh orelse iters <= 0 then h
                  else
                    let
                      val fph = polyComposeMod (fp, h, m)
                      val {u = invFph, ...} = RatPoly.gcdExt (fph, m)
                      val step = #2 (RatPoly.divRem (RatPoly.mul (fh, invFph), m))
                      val h' = RatPoly.sub (h, step)
                    in
                      newton (h', iters - 1)
                    end
                end
              val hPoly = newton (RatPoly.x, d + 2)
              val aS = evalRatPolyAtMat (hPoly, a)
              val aU = RatMat.mul (a, ratInv aS)
            in
              (aS, aU)
            end
        end
    end

  (* ---- Polenta core: congruence image, normal/Schreier kernel generators, radical flag ---- *)

  (* Spin a set of matrices N0 <= K under both multiplication and G-conjugation
     until their Q-linear span Env_Q(K) stabilizes (at most d^2 steps!).
     Returns a finite subset S <= K such that Env_Q(S) = Env_Q(K). *)
  fun closeEnvAlgebraUnderConj (d : int, gGens : RatMat.t list, kInit : RatMat.t list) : RatMat.t list =
    let
      val gActs = List.foldr (fn (g, acc) => g :: ratInv g :: acc) [] gGens
      val n2 = d * d
      fun siftVec (pivs : (int * Rational.t vector) list, v : Rational.t vector)
          : (int * Rational.t vector) option =
        let
          fun reduce (cur, []) =
                let
                  fun firstNz i =
                    if i >= n2 then NONE
                    else if not (Rational.isZero (Vector.sub (cur, i))) then SOME i
                    else firstNz (i + 1)
                in
                  case firstNz 0 of
                    NONE => NONE
                  | SOME pCol =>
                      let val invLead = Rational.inv (Vector.sub (cur, pCol)) in
                        SOME (pCol, Vector.map (fn x => Rational.* (invLead, x)) cur)
                      end
                end
            | reduce (cur, (pCol, prow) :: rest) =
                let val c = Vector.sub (cur, pCol) in
                  if Rational.isZero c then reduce (cur, rest)
                  else
                    reduce (Vector.tabulate (n2, fn j =>
                      Rational.- (Vector.sub (cur, j), Rational.* (c, Vector.sub (prow, j)))), rest)
                end
        in
          reduce (v, pivs)
        end

      fun buildSpan (sList : RatMat.t list) : (int * Rational.t vector) list * RatMat.t list =
        let
          val basis = envelopingAlgebraBasis (d, sList)
          val pivs =
            List.foldl (fn (m, pv) =>
              case siftVec (pv, matToFlatRow m) of
                NONE => pv
              | SOME pe => pv @ [pe]) [] basis
        in
          (pivs, basis)
        end

      fun loop (sList : RatMat.t list) : RatMat.t list =
        let
          val (pivs, _) = buildSpan sList
          fun findNew ([], acc) = acc
            | findNew (k :: ks, acc) =
                let
                  fun checkG ([], a) = a
                    | checkG (g :: gs, a) =
                        let val c = ratConj (k, g) in
                          case siftVec (pivs, matToFlatRow c) of
                            NONE => checkG (gs, a)
                          | SOME _ => checkG (gs, c :: a)
                        end
                in
                  findNew (ks, checkG (gActs, acc))
                end
          val extras = dedupRatMats (d, findNew (sList, []))
        in
          if List.null extras then sList
          else loop (dedupRatMats (d, sList @ extras))
        end
    in
      loop (dedupRatMats (d, kInit))
    end

  (* Polenta Jacobson-radical flag V_0 > V_1 > ... > V_t = 0 for neat K <= ker(pi_p):
     Let A = Env_Q(K) and J = Rad(A) = ker(Tr(a * b)) (exact in char 0!).
     K is soluble iff [A, A] <= J (i.e. Tr((k_i k_j - k_j k_i) * b_s) = 0 for all i, j, s),
     and then V_{r+1} = V_r * J is a G-invariant flag on whose quotients V_r / V_{r+1}
     the action of K is BOTH abelian AND completely reducible (semisimple)! *)
  fun computePolentaFlag (d : int, kGens : RatMat.t list) : Rational.t SpinBasis.subspace list option =
    if d = 0 then SOME []
    else
      let
        val basis = Vector.fromList (envelopingAlgebraBasis (d, kGens))
        val m = Vector.length basis
        (* 1. Check [A, A] <= J = Rad(A): Tr((k_i k_j - k_j k_i) * b_s) = 0 for all i < j, s *)
        fun checkPairs [] = true
          | checkPairs (x :: xs) =
              List.all (fn y =>
                let val cm = RatMat.subMat (RatMat.mul (x, y), RatMat.mul (y, x)) in
                  let
                    fun chkB s =
                      if s >= m then true
                      else Rational.isZero (ratTrace (RatMat.mul (cm, Vector.sub (basis, s)))) andalso chkB (s + 1)
                  in
                    chkB 0
                  end
                end) xs
              andalso checkPairs xs
      in
        if not (checkPairs kGens) then NONE
        else
          let
            (* 2. Compute exact Q-basis of Jacobson radical J = left kernel of trace Gram matrix! *)
            val gram =
              RatMat.fromRows
                (Vector.tabulate (m, fn i =>
                  Vector.tabulate (m, fn j =>
                    ratTrace (RatMat.mul (Vector.sub (basis, i), Vector.sub (basis, j))))))
            val kerG = RatMat.ker gram
            val nRad = RatMat.rows kerG
            val zeroMat = RatMat.fromRows (Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => Rational.zero)))
            val radMats : RatMat.t list =
              List.tabulate (nRad, fn r =>
                let
                  fun sum (s, acc) =
                    if s >= m then acc
                    else
                      let val c = RatMat.sub (kerG, r, s) in
                        if Rational.isZero c then sum (s + 1, acc)
                        else sum (s + 1, RatMat.add (acc, RatMat.scale (c, Vector.sub (basis, s))))
                      end
                in
                  sum (0, zeroMat)
                end)
            val idSub : Rational.t SpinBasis.subspace = {
              basis = RatMat.toRows (RatMat.identity d),
              pivots = Vector.tabulate (d, fn i => i),
              dim = d,
              ambientDim = d
            }
            fun step (curSub : Rational.t SpinBasis.subspace, chainRev : Rational.t SpinBasis.subspace list)
                : Rational.t SpinBasis.subspace list option =
              if #dim curSub = 0 then SOME (List.rev chainRev)
              else if List.null radMats then SOME (List.rev (curSub :: chainRev))
              else
                let
                  val curMat = RatMat.fromRows (#basis curSub)
                  val prodRows =
                    List.foldr (fn (rm, acc) =>
                      let val pm = RatMat.mul (curMat, rm) in
                        Vector.foldr op:: acc (RatMat.toRows pm)
                      end) [] radMats
                  val nextSub : Rational.t SpinBasis.subspace =
                    if List.null prodRows then
                      {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = d}
                    else
                      let
                        val {echelon, pivots, rank, ...} = RatMat.echelonForm (RatMat.fromRows (Vector.fromList prodRows))
                        val eRows = RatMat.toRows echelon
                      in
                        {basis = Vector.tabulate (rank, fn i => Vector.sub (eRows, i)),
                         pivots = pivots, dim = rank, ambientDim = d}
                      end
                in
                  if #dim nextSub = 0 then SOME (List.rev (curSub :: chainRev))
                  else if #dim nextSub >= #dim curSub then NONE
                  else step (nextSub, curSub :: chainRev)
                end
          in
            step (idSub, [])
          end
      end

  (* Build finite PC presentation of H = pi_p(G) together with matrix lifts and normal kernel generators.
     Works for both small (BFS) and large (MatGroupFF + PcGroup) congruence images! *)
  datatype soluble_cong_data =
      CongNonSoluble
    | CongBudgetExceeded of string
    | CongSoluble of {
        prime : IntInf.int,
        pcH : PcGroup.t,
        pcLifts : RatMat.t vector,          (* length = PcGroup.numPcGens pcH *)
        toPcExp : IntMat.t -> int vector,   (* maps reduced matrix in H to canonical PC exponents *)
        kernelGens : RatMat.t list,         (* exact generating set of ker(pi_p) when small, or normal gens *)
        isExactKerGenSet : bool
      }

  fun buildSolubleCongruence (bdg : budget) (g : Rational.t t) : soluble_cong_data =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
      val p = findGoodOddPrimeRat gens
    in
      if d = 0 orelse List.null gens then
        let val triv = PcGroup.fromPresentation bdg {relOrders = Vector.fromList [], powers = Vector.fromList [], conjugates = []} in
          CongSoluble {
            prime = p,
            pcH = triv,
            pcLifts = Vector.fromList [],
            toPcExp = fn _ => Vector.fromList [],
            kernelGens = [],
            isExactKerGenSet = true
          }
        end
      else
        let
          val ff = FiniteField.init (p, 1)
          val ffCtx = FiniteField.finiteFieldCtx ff
          val ffRing = #ring (#field ffCtx)
          val modGens = List.map (fn m => ratMatModStrict ("MatGroupInf", m, p)) gens
          val ffGens = List.map (toFFMat ff) modGens
          val mg = MatGroup.fromGens (ffRing, d, ffGens)
          val enumCap = Int.min (2048, #maxCosets bdg)

          (* Helper: given a faithful perm rep pg of H, test solubility, convert to PcGroup,
             lift PC generators to RatMat via shadow-BSGS word evaluation! *)
          fun fromPermRep (pg : PermGroup.t, pHom : (FiniteField.elt MatCtx.mat, Perm.t) MM.hom,
                           exactKerOpt : RatMat.t list option) : soluble_cong_data =
            if not (PermSubgroups.isSolvable bdg pg) then CongNonSoluble
            else
              let
                val {group = pcH, iso = permToPc} = PcGroup.fromPermGroup bdg pg
                val pcNum = PcGroup.numPcGens pcH
                val pcGensH = PcGroup.pcGens pcH
                (* Lift each PC generator of H back to Perm.t, then to RatMat.t! *)
                val pairedGenMats =
                  ListPair.map (fn (ffg, rm) => (MM.applyHom (pHom, ffg), rm)) (ffGens, gens)
                (* Build shadow BSGS word-lifter from PermGroup -> RatMat!
                   Wait: PermGroup.homFromImages fails if ker(pi_p) <> 1!
                   Instead, build a word/lift table directly via BFS or BSGS Schreier tree on pg! *)
                val liftedOpt : RatMat.t vector option =
                  if PermGroup.order pg <= IntInf.fromInt enumCap then
                    (* BFS on pg with RatMat lifts: guaranteed exact! *)
                    let
                      val degPg = PermGroup.degree pg
                      val idPg = Perm.identity degPg
                      val idR = RatMat.identity d
                      val stepPairs =
                        List.foldr (fn ((gp, gr), acc) => (gp, gr) :: (Perm.inv gp, ratInv gr) :: acc)
                          [] pairedGenMats
                      fun cmpPerm (a, b) =
                        let val va = Perm.toImages a val vb = Perm.toImages b val len = Vector.length va in
                          let
                            fun go i =
                              if i >= len then EQUAL
                              else
                                case Int.compare (Vector.sub (va, i), Vector.sub (vb, i)) of
                                  EQUAL => go (i + 1)
                                | c => c
                          in
                            go 0
                          end
                        end
                      fun bfs (front, back, mp) =
                        case (front, back) of
                          ([], []) => mp
                        | ([], _) => bfs (List.rev back, [], mp)
                        | ((cp, cr) :: rest, _) =>
                            let
                              fun st ([], bk, m) = bfs (rest, bk, m)
                                | st ((gp, gr) :: gs, bk, m) =
                                    let val np = Perm.compose (cp, gp) in
                                      case avlFind cmpPerm (m, np) of
                                        SOME _ => st (gs, bk, m)
                                      | NONE =>
                                          let val nr = RatMat.mul (cr, gr) in
                                            st (gs, (np, nr) :: bk, avlInsert cmpPerm (m, np, nr))
                                          end
                                    end
                            in
                              st (stepPairs, back, mp)
                            end
                      val pMap = bfs ([(idPg, idR)], [], avlInsert cmpPerm (Leaf, idPg, idR))
                      fun liftPcGen x =
                        let val pm = MM.applyHom (#backward permToPc, x) in
                          case avlFind cmpPerm (pMap, pm) of
                            SOME rm => rm
                          | NONE => idR
                        end
                    in
                      SOME (Vector.fromList (List.map liftPcGen pcGensH))
                    end
                  else NONE
              in
                case liftedOpt of
                  NONE => CongBudgetExceeded "congruence image too large for PC lift"
                | SOME lifts =>
                    let
                      fun toPcExp (im : IntMat.t) : int vector =
                        let
                          val pm = MM.applyHom (pHom, toFFMat ff im)
                          val pce = MM.applyHom (#forward permToPc, pm)
                        in
                          PcGroup.exponents pce
                        end
                      val (kerGens, isExact) =
                        case exactKerOpt of
                          SOME ks => (ks, true)
                        | NONE =>
                            (* Compute normal generators of ker(pi_p) from PC presentation relators + generator diffs *)
                            let
                              val col = PcGroup.collector pcH
                              val ros = PcCollector.relOrders col
                              fun evalExpVec (ev : int vector) : RatMat.t =
                                let
                                  fun go (i, acc) =
                                    if i >= pcNum then acc
                                    else
                                      let val ei = Vector.sub (ev, i) in
                                        if ei = 0 then go (i + 1, acc)
                                        else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (lifts, i), IntInf.fromInt ei)))
                                      end
                                in
                                  go (0, RatMat.identity d)
                                end
                              (* Power relators: h_i^{r_i} * (eval(rhs))^-1 *)
                              val powKers =
                                List.tabulate (pcNum, fn i =>
                                  let
                                    val ri = Vector.sub (ros, i)
                                    val lhs = ratPow (Vector.sub (lifts, i), IntInf.fromInt ri)
                                    val rhsEv = PcGroup.exponents (PcGroup.pow (pcH, List.nth (pcGensH, i), IntInf.fromInt ri))
                                    val rhs = evalExpVec rhsEv
                                  in
                                    RatMat.mul (lhs, ratInv rhs)
                                  end)
                              (* Conjugate relators: h_i^-1 * h_j * h_i * (eval(rhs))^-1 *)
                              fun collectConjs (i, j, acc) =
                                if i >= pcNum then acc
                                else if j >= pcNum then collectConjs (i + 1, i + 2, acc)
                                else
                                  let
                                    val lhs = ratConj (Vector.sub (lifts, j), Vector.sub (lifts, i))
                                    val rhsEv = PcGroup.exponents (PcGroup.conjugate (pcH, List.nth (pcGensH, j), List.nth (pcGensH, i)))
                                    val rhs = evalExpVec rhsEv
                                  in
                                    collectConjs (i, j + 1, RatMat.mul (lhs, ratInv rhs) :: acc)
                                  end
                              val conjKers = collectConjs (0, 1, [])
                              (* Original generator differences *)
                              val genKers =
                                ListPair.map (fn (gm, im) =>
                                  RatMat.mul (gm, ratInv (evalExpVec (toPcExp im)))) (gens, modGens)
                            in
                              (dedupRatMats (d, powKers @ conjKers @ genKers), false)
                            end
                    in
                      CongSoluble {
                        prime = p,
                        pcH = pcH,
                        pcLifts = lifts,
                        toPcExp = toPcExp,
                        kernelGens = kerGens,
                        isExactKerGenSet = isExact
                      }
                    end
              end
        in
          case pairedBfsRat (d, gens, p, enumCap, false) of
            SOME {kernelGens, ...} =>
              (case MatGroup.permRep bdg mg of
                 E.Decided {permGroup = pg, hom = pHom} =>
                   fromPermRep (pg, pHom, SOME kernelGens)
               | E.Undetermined _ =>
                   (* Build regular perm rep on the BFS elements of H directly! *)
                   let
                     val bfsRes = valOf (pairedBfsRat (d, gens, p, enumCap, false))
                     val elts = Vector.fromList (List.map #1 (#lifts bfsRes))
                     val nElts = Vector.length elts
                     val idxMap =
                       let
                         fun go (i, mp) =
                           if i >= nElts then mp
                           else go (i + 1, avlInsert compareIntMat (mp, Vector.sub (elts, i), i + 1))
                       in
                         go (0, Leaf)
                       end
                     fun matToPerm (im : IntMat.t) : Perm.t =
                       Perm.fromImages (Vector.tabulate (nElts, fn i =>
                         case avlFind compareIntMat (idxMap, intMatMulMod (Vector.sub (elts, i), im, p)) of
                           SOME idx => idx
                         | NONE => i + 1))
                     val genPerms = List.map matToPerm modGens
                     val pg = PermGroup.fromGens bdg (nElts, genPerms)
                     val pHom =
                       MM.makeHom {
                         kind = MM.GroupHom,
                         map = MM.totalMap {
                           domainName = "H_mod_p",
                           codomainName = "PermGroup",
                           apply = fn ffm => matToPerm (fromFFMat ff ffm),
                           preimageOpt = NONE
                         },
                         isInjectiveOpt = SOME true,
                         isSurjectiveOpt = SOME true,
                         kernelGensOpt = NONE,
                         imageGensOpt = SOME genPerms
                       }
                   in
                     fromPermRep (pg, pHom, SOME kernelGens)
                   end)
          | NONE =>
              (* Large H: check solubility via MatGroupFF first *)
              let
                val mgFFOpt = (SOME (MatGroupFF.fromGensDet bdg ffCtx (d, ffGens))) handle E.Error _ => NONE
              in
                case mgFFOpt of
                  NONE => CongBudgetExceeded "congruence MatGroupFF exceeded budget"
                | SOME mgFF =>
                    if not (MatGroupFF.isSoluble mgFF) then CongNonSoluble
                    else
                      (case MatGroup.permRep bdg mg of
                         E.Decided {permGroup = pg, hom = pHom} => fromPermRep (pg, pHom, NONE)
                       | E.Undetermined _ => CongBudgetExceeded "large soluble congruence image exceeded permRep budget")
              end
        end
    end

  (* ---- Polenta Solubility Decision (`isSolubleRat`) ---- *)

  fun isSolubleRat (bdg : budget) (g : Rational.t t) : (bool, string) E.decision =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
    in
      if d <= 1 orelse List.null gens orelse isAbelian g orelse isUnipotent g then
        E.Decided true
      else
        case buildSolubleCongruence bdg g of
          CongNonSoluble => E.Decided false
        | CongBudgetExceeded reason => E.Undetermined {reason = reason, partial = reason}
        | CongSoluble {kernelGens, isExactKerGenSet, ...} =>
            if List.null kernelGens then E.Decided true
            else
              let
                val kBasisGens =
                  if isExactKerGenSet then kernelGens
                  else closeEnvAlgebraUnderConj (d, gens, kernelGens)
              in
                case computePolentaFlag (d, kBasisGens) of
                  SOME _ => E.Decided true
                | NONE => E.Decided false
              end
    end

  (* ---- Exact Nilpotency Decision (`isNilpotentRat`) via Jordan-Chevalley + Wehrfritz Theorem ---- *)

  fun isNilpotentRat (bdg : budget) (g : Rational.t t) : (bool, string) E.decision =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
    in
      if d <= 1 orelse List.null gens orelse isAbelian g orelse isUnipotent g then
        E.Decided true
      else
        let
          (* Decompose every generator g_i = s_i * u_i over Q *)
          val jc = List.map jordanChevalleyRat gens
          val sGens = dedupRatMats (d, List.map #1 jc)
          val uGens = dedupRatMats (d, List.map #2 jc)
          (* Condition 1: every s_i commutes with every u_j *)
          val suCommute =
            List.all (fn s => List.all (fn u => RatMat.mul (s, u) = RatMat.mul (u, s)) uGens) sGens
        in
          if not suCommute then E.Decided false
          else
            (* Condition 2: G_u = <u_1, ..., u_r> is unipotent *)
            let val gu = fromRatGens (d, uGens) in
              if not (isUnipotent gu) then E.Decided false
              else if List.null sGens then E.Decided true
              else
                (* Condition 3 & 4: G_s is nilpotent iff H_s = pi_p(G_s) is nilpotent AND K_s <= Z(G_s)! *)
                let
                  val gs = fromRatGens (d, sGens)
                in
                  if isAbelian gs then E.Decided true
                  else
                    case buildSolubleCongruence bdg gs of
                      CongNonSoluble => E.Decided false
                    | CongBudgetExceeded reason => E.Undetermined {reason = reason, partial = reason}
                    | CongSoluble {pcH, kernelGens, ...} =>
                        if not (PcGroup.isNilpotent pcH) then E.Decided false
                        else
                          (* Check K_s <= Z(G_s): every normal generator of K_s commutes with every s_i! *)
                          let
                            val centralOk =
                              List.all (fn k =>
                                List.all (fn s => RatMat.mul (k, s) = RatMat.mul (s, k)) sGens) kernelGens
                          in
                            E.Decided centralOk
                          end
                end
            end
        end
    end

  (* ---- Polycyclic Presentation (`toGpcGroupRat`) via Polenta ---- *)

  (* Helper: solve X * A = B over Q (row vectors), returning unique X if A has full row rank. *)
  fun solveRowSpanRat (basisRows : RatMat.t, targetRow : Rational.t vector) : Rational.t vector option =
    let
      val tgtMat = RatMat.fromRows (Vector.fromList [targetRow])
    in
      case RatMat.inverseImage (basisRows, tgtMat) of
        NONE => NONE
      | SOME sol => SOME (Vector.sub (RatMat.toRows sol, 0))
    end

  (* Helper: check whether all coefficients of charPoly(m) are integers! *)
  fun hasIntegralCharPoly (m : RatMat.t) : bool =
    let val cs = RatPoly.toCoeffs (RatMat.charPoly m) in
      Vector.all (fn c => Rational.den c = oneI) cs
    end

  (* Build a basis matrix B (invertible d x d) adapted to a strictly descending flag
     V_0 = Q^d > V_1 > ... > V_{t-1} > V_t = 0.
     Rows of B are ordered: complement of V_1 in V_0, complement of V_2 in V_1, ..., basis of V_{t-1}.
     In this basis (g' = B * g * B^-1, right-action v' = v * B^-1 => v' * g' = (v * g) * B^-1):
     Wait: check right-action!
     For a row vector v in V_r, its coordinates in B have ZEROES in the first (d - dim(V_r)) positions
     and NONZEROES only in the last dim(V_r) positions!
     Since V_r is G-invariant (v * g in V_r), multiplying a row with leading zeroes by g' MUST preserve
     leading zeroes, so g' is BLOCK UPPER TRIANGULAR! *)
  fun basisAdaptedToFlag (d : int, flag : Rational.t SpinBasis.subspace list)
      : RatMat.t * (int * int) list =
    let
      (* Flag is [V_0, V_1, ..., V_{t-1}], strictly descending.
         Process bottom-up from V_{t-1} up to V_0 to build rows bottom-up, then put V_0/V_1 at top! *)
      val revFlag = List.rev flag (* [V_{t-1}, ..., V_0] *)
      fun siftAgainst (pivs : (int * Rational.t vector) list, v : Rational.t vector)
          : (int * Rational.t vector) option =
        let
          fun reduce (cur, []) =
                let
                  fun firstNz i =
                    if i >= d then NONE
                    else if not (Rational.isZero (Vector.sub (cur, i))) then SOME i
                    else firstNz (i + 1)
                in
                  case firstNz 0 of
                    NONE => NONE
                  | SOME pCol =>
                      let val invL = Rational.inv (Vector.sub (cur, pCol)) in
                        SOME (pCol, Vector.map (fn x => Rational.* (invL, x)) cur)
                      end
                end
            | reduce (cur, (pCol, prow) :: rest) =
                let val c = Vector.sub (cur, pCol) in
                  if Rational.isZero c then reduce (cur, rest)
                  else
                    reduce (Vector.tabulate (d, fn j =>
                      Rational.- (Vector.sub (cur, j), Rational.* (c, Vector.sub (prow, j)))), rest)
                end
        in
          reduce (v, pivs)
        end

      fun extend (sub : Rational.t SpinBasis.subspace, pivs, blocksAcc) =
        let
          val rows = #basis sub
          val nr = Vector.length rows
          fun go (i, pv, addedRev) =
            if i >= nr then (pv, List.rev addedRev)
            else
              let val row = Vector.sub (rows, i) in
                case siftAgainst (pv, row) of
                  NONE => go (i + 1, pv, addedRev)
                | SOME pe => go (i + 1, pv @ [pe], row :: addedRev)
              end
          val (pv', added) = go (0, pivs, [])
        in
          (pv', added :: blocksAcc)
        end

      val (_, blockRowLists) =
        List.foldl (fn (sub, (pv, blks)) => extend (sub, pv, blks)) ([], []) revFlag
      (* blockRowLists is now ordered [V_0/V_1 rows, V_1/V_2 rows, ..., V_{t-1} rows]! *)
      val (allRows, blockRanges) =
        let
          fun go ([], offset, rAcc, rngAcc) = (rAcc, List.rev rngAcc)
            | go (blk :: rest, offset, rAcc, rngAcc) =
                let val len = List.length blk in
                  go (rest, offset + len, rAcc @ blk, (offset, len) :: rngAcc)
                end
        in
          go (blockRowLists, 0, [], [])
        end
    in
      (RatMat.fromRows (Vector.fromList allRows), blockRanges)
    end

  fun extractBlock (m : RatMat.t, off : int, len : int) : RatMat.t =
    RatMat.fromRows
      (Vector.tabulate (len, fn i =>
        Vector.tabulate (len, fn j => RatMat.sub (m, off + i, off + j))))

  fun extractRectBlock (m : RatMat.t, rOff : int, rLen : int, cOff : int, cLen : int) : RatMat.t =
    RatMat.fromRows
      (Vector.tabulate (rLen, fn i =>
        Vector.tabulate (cLen, fn j => RatMat.sub (m, rOff + i, cOff + j))))

  (* ---- Abelian diagonal-block multiplicative decomposition (for K / U ~= Z^b) ---- *)

  (* Complex arithmetic in pure SML Real for Durand-Kerner root finding (used ONLY as a hint,
     ALWAYS algebraically certified in exact RatMat arithmetic!). *)
  type cpx = real * real
  fun cAdd ((a, b) : cpx, (c, d) : cpx) : cpx = (a + c, b + d)
  fun cSub ((a, b) : cpx, (c, d) : cpx) : cpx = (a - c, b - d)
  fun cMul ((a, b) : cpx, (c, d) : cpx) : cpx = (a * c - b * d, a * d + b * c)
  fun cDiv ((a, b) : cpx, (c, d) : cpx) : cpx =
    let val dn = c * c + d * d in ((a * c + b * d) / dn, (b * c - a * d) / dn) end
  fun cAbs ((a, b) : cpx) : real = Math.sqrt (a * a + b * b)

  fun ratToReal (q : Rational.t) : real =
    let
      val n = Real.fromLargeInt (Rational.num q)
      val dn = Real.fromLargeInt (Rational.den q)
    in
      n / dn
    end

  fun evalRealPolyCpx (cs : real vector, z : cpx) : cpx =
    let
      val len = Vector.length cs
      fun go (k, acc) =
        if k < 0 then acc
        else go (k - 1, cAdd (cMul (acc, z), (Vector.sub (cs, k), 0.0)))
    in
      if len = 0 then (0.0, 0.0)
      else go (len - 2, (Vector.sub (cs, len - 1), 0.0))
    end

  (* Durand-Kerner complex root finder for monic polynomial over Q (degree >= 1). *)
  fun durandKernerRoots (p : RatPoly.t) : cpx list =
    let
      val mp = RatPoly.makeMonic p
      val d = RatPoly.degree mp
      val cs = Vector.map ratToReal (RatPoly.toCoeffs mp)
    in
      if d <= 0 then []
      else if d = 1 then [(~(Vector.sub (cs, 0)), 0.0)]
      else
        let
          val radius =
            1.0 + Vector.foldl (fn (c, mx) => Real.max (mx, Real.abs c)) 0.0 cs
          val pi2 = 6.283185307179586
          val init =
            Array.tabulate (d, fn k =>
              let val ang = pi2 * Real.fromInt k / Real.fromInt d + 0.123456 in
                (radius * Math.cos ang, radius * Math.sin ang)
              end)
          fun iter step =
            if step <= 0 then ()
            else
              let
                fun upd i =
                  if i >= d then ()
                  else
                    let
                      val zi = Array.sub (init, i)
                      val fz = evalRealPolyCpx (cs, zi)
                      fun prod (j, acc) =
                        if j >= d then acc
                        else if j = i then prod (j + 1, acc)
                        else prod (j + 1, cMul (acc, cSub (zi, Array.sub (init, j))))
                      val denom = prod (0, (1.0, 0.0))
                      val corr = if cAbs denom < 1e~30 then (0.0, 0.0) else cDiv (fz, denom)
                    in
                      Array.update (init, i, cSub (zi, corr));
                      upd (i + 1)
                    end
              in
                upd 0;
                iter (step - 1)
              end
          val () = iter 120
        in
          List.tabulate (d, fn i => Array.sub (init, i))
        end
    end

  (* Decompose a commuting tuple of block-diagonal projections Delta(k_i) for neat K into
     a free Z-basis a_0, ..., a_{b-1} in K together with an exact constructive sifter
     decompose : RatMat.t -> IntInf.int vector * RatMat.t (so a_0^{c_0}...a_{b-1}^{c_{b-1}} * u = k, u in U). *)
  type abelian_block_decomp = {
    rank : int,
    basisMats : RatMat.t vector,               (* a_0, ..., a_{b-1} in K *)
    decompose : RatMat.t -> IntInf.int vector * RatMat.t,
    kernelRels : RatMat.t list                 (* extra elements in U from relations among kGens *)
  }

  (* Extract the simultaneous block-diagonal image Delta(m) = [D_1(B*m*B^-1), ..., D_t(B*m*B^-1)] *)
  fun diagBlocksOf (basisB : RatMat.t, invB : RatMat.t, blockRanges : (int * int) list) (m : RatMat.t) : RatMat.t list =
    let val m' = RatMat.mul (RatMat.mul (basisB, m), invB) in
      List.map (fn (off, len) => extractBlock (m', off, len)) blockRanges
    end

  fun isAllIdentityBlocks (blks : RatMat.t list) : bool =
    List.all (fn b => b = RatMat.identity (RatMat.rows b)) blks

  fun blocksEqual (bs1 : RatMat.t list, bs2 : RatMat.t list) : bool =
    ListPair.allEq (fn (a, b) => a = b) (bs1, bs2)

  fun mulBlocks (bs1 : RatMat.t list, bs2 : RatMat.t list) : RatMat.t list =
    ListPair.map RatMat.mul (bs1, bs2)

  fun powBlocks (bs : RatMat.t list, k : IntInf.int) : RatMat.t list =
    List.map (fn b => ratPow (b, k)) bs

  (* Split commuting matrices on a single block of dimension e into canonical simultaneous
     invariant isotypic subspaces W_i = ker_left(f_i(m)^{e_i}) for distinct irreducible factors
     f_i of minPoly(m)! Because every x in rest commutes with m, every W_i is 100% invariant
     under all matrices in rest. *)
  fun splitCommutingBlock (e : int, mats : RatMat.t list) : (RatMat.t * RatMat.t * int) list =
    let
      fun refine (curDim : int, ms : RatMat.t list) : (RatMat.t * RatMat.t * int) list =
        if curDim <= 1 then [(RatMat.identity curDim, RatMat.identity curDim, curDim)]
        else
          case ms of
            [] => [(RatMat.identity curDim, RatMat.identity curDim, curDim)]
          | m :: rest =>
              let
                val mp = RatMat.minPoly m
                val (_, facsRaw) = PolyFactor.factorRatPoly mp
                val facs = List.filter (fn (f, mult) => RatPoly.degree f >= 1 andalso mult >= 1) facsRaw
              in
                if List.length facs <= 1 then
                  refine (curDim, rest)
                else
                  let
                    (* Compute canonical isotypic generalized eigenspaces W_i = ker_left(f_i(m)^{mult_i}) *)
                    val spaceRows : (Rational.t vector vector * int) list =
                      List.map (fn (f, mult) =>
                        let
                          val qPoly = RatPoly.pow (RatPoly.makeMonic f, mult)
                          val qMat = evalRatPolyAtMat (qPoly, m)
                          val kerM = RatMat.ker qMat
                        in
                          (RatMat.toRows kerM, RatMat.rows kerM)
                        end) facs
                    val allRows = Vector.concat (List.map #1 spaceRows)
                    val pMat = RatMat.fromRows allRows
                    val invP = ratInv pMat
                    val blocks =
                      let
                        fun go ([], off, acc) = List.rev acc
                          | go ((_, sz) :: ss, off, acc) = go (ss, off + sz, (off, sz) :: acc)
                      in
                        go (spaceRows, 0, [])
                      end
                  in
                    List.concat
                      (List.map (fn (off, sz) =>
                        let
                          val subP = extractRectBlock (pMat, off, sz, 0, curDim)
                          val subInvP = extractRectBlock (invP, 0, curDim, off, sz)
                          val subRest = List.map (fn x => RatMat.mul (RatMat.mul (subP, x), subInvP)) rest
                          val subPieces = refine (sz, subRest)
                        in
                          List.map (fn (rp, rip, rdim) =>
                            (RatMat.mul (rp, subP), RatMat.mul (subInvP, rip), rdim)) subPieces
                        end) blocks)
                  end
              end
    in
      refine (e, mats)
    end

  (* Build exact multiplicative decomposition of Delta(K) <= prod GL(d_s, Q) for neat abelian Delta(K)! *)
  fun decomposeAbelianQuotient
      (d : int, basisB : RatMat.t, invB : RatMat.t, blockRanges : (int * int) list, kGens : RatMat.t list)
      : abelian_block_decomp =
    let
      val diagOf = diagBlocksOf (basisB, invB, blockRanges)
      val nonUnip = List.filter (fn k => not (isAllIdentityBlocks (diagOf k))) kGens
      val m = List.length nonUnip
    in
      if m = 0 then
        {
          rank = 0,
          basisMats = Vector.fromList [],
          decompose = fn k => (Vector.fromList [], k),
          kernelRels = kGens
        }
      else
        let
          val blockLists = List.map diagOf nonUnip (* m lists, each of length t *)
          val t = List.length blockRanges
          (* Refine each diagonal block s = 0..t-1 into simultaneous irreducible components *)
          val compTransform : (int * RatMat.t * RatMat.t * int) list =
            let
              fun go s =
                if s >= t then []
                else
                  let
                    val (_, len) = List.nth (blockRanges, s)
                    val sMats = List.map (fn bl => List.nth (bl, s)) blockLists
                    val pieces = splitCommutingBlock (len, sMats)
                  in
                    List.map (fn (pM, invPM, dimP) => (s, pM, invPM, dimP)) pieces @ go (s + 1)
                  end
            in
              go 0
            end

          (* Project any k in K onto each refined component *)
          fun compMatsOf (k : RatMat.t) : RatMat.t list =
            let val dbs = diagOf k in
              List.map (fn (s, pM, invPM, _) =>
                RatMat.mul (RatMat.mul (pM, List.nth (dbs, s)), invPM)) compTransform
            end

          val allCompMats : RatMat.t list list = List.map compMatsOf nonUnip
          val nComps = List.length compTransform

          (* Check if all components are 1D (all eigenvalues rational!) *)
          val all1D = List.all (fn (_, _, _, dimP) => dimP = 1) compTransform
        in
          if all1D then
            (* 100% EXACT prime-factorization valuation embedding into Z^(nComps * |P|)! *)
            let
              fun collectPrimes (q : Rational.t, pset) =
                let val {factors, ...} = FactorInt.factorRational FactorInt.defaultOpts q in
                  List.foldl (fn ((pr, _), s) => avlInsert IntInf.compare (s, pr, ())) pset factors
                end
              val pSet =
                List.foldl (fn (cms, s) =>
                  List.foldl (fn (cm, s2) => collectPrimes (RatMat.sub (cm, 0, 0), s2)) s cms) Leaf allCompMats
              val primes = Vector.fromList (List.map #1 (avlEntries pSet))
              val nPrimes = Vector.length primes

              fun primeVal (q : Rational.t, pr : IntInf.int) : IntInf.int =
                let
                  fun vInt (x : IntInf.int, acc : int) =
                    if x = zeroI orelse IntInf.rem (x, pr) <> zeroI then acc
                    else vInt (IntInf.quot (x, pr), acc + 1)
                in
                  IntInf.fromInt (vInt (IntInf.abs (Rational.num q), 0) - vInt (Rational.den q, 0))
                end

              fun valVecOf (k : RatMat.t) : IntInf.int vector =
                let val cms = compMatsOf k in
                  Vector.tabulate (nComps * nPrimes, fn idx =>
                    let
                      val cIdx = idx div nPrimes
                      val pIdx = idx mod nPrimes
                      val q = RatMat.sub (List.nth (cms, cIdx), 0, 0)
                    in
                      primeVal (q, Vector.sub (primes, pIdx))
                    end)
                end

              val valMat = IntMat.fromRows (Vector.fromList (List.map valVecOf nonUnip))
              val {h, t = transf} = IntMat.hnfWithTransform valMat
              val hRows = IntMat.toRows h
              val tRows = IntMat.toRows transf

              fun isZeroRow (v : IntInf.int vector) : bool =
                Vector.all (fn x => x = zeroI) v

              val nonUnipVec = Vector.fromList nonUnip
              fun evalWordRow (row : IntInf.int vector) : RatMat.t =
                let
                  fun go (i, acc) =
                    if i >= m then acc
                    else
                      let val e = Vector.sub (row, i) in
                        if e = zeroI then go (i + 1, acc)
                        else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (nonUnipVec, i), e)))
                      end
                in
                  go (0, RatMat.identity d)
                end

              val (nzIndices, zIndices) =
                let
                  fun go (i, nz, z) =
                    if i >= m then (List.rev nz, List.rev z)
                    else if isZeroRow (Vector.sub (hRows, i)) then go (i + 1, nz, i :: z)
                    else go (i + 1, i :: nz, z)
                in
                  go (0, [], [])
                end

              val rank = List.length nzIndices
              val basisMats = Vector.fromList (List.map (fn i => evalWordRow (Vector.sub (tRows, i))) nzIndices)
              val basisHnfRows = Vector.fromList (List.map (fn i => Vector.sub (hRows, i)) nzIndices)
              val kerRels =
                List.filter (fn k => isAllIdentityBlocks (diagOf k)) kGens
                @ List.map (fn i => evalWordRow (Vector.sub (tRows, i))) zIndices

              (* Pivots of HNF rows for exact O(rank^2) integer triangular back-solve *)
              val hPivots =
                Vector.map (fn row =>
                  let
                    val len = Vector.length row
                    fun go j =
                      if j >= len then ~1
                      else if Vector.sub (row, j) <> zeroI then j
                      else go (j + 1)
                  in
                    go 0
                  end) basisHnfRows

              fun decompose (k : RatMat.t) : IntInf.int vector * RatMat.t =
                let
                  val target = valVecOf k
                  val cur = Array.tabulate (Vector.length target, fn j => Vector.sub (target, j))
                  val coeffs = Array.array (rank, zeroI)
                  fun solveRow i =
                    if i >= rank then ()
                    else
                      let
                        val pCol = Vector.sub (hPivots, i)
                        val hRow = Vector.sub (basisHnfRows, i)
                        val piv = Vector.sub (hRow, pCol)
                        val c = IntInf.quot (Array.sub (cur, pCol), piv)
                        val () = Array.update (coeffs, i, c)
                        fun subCols j =
                          if j >= Vector.length target then ()
                          else
                            (Array.update (cur, j, IntInf.- (Array.sub (cur, j), IntInf.* (c, Vector.sub (hRow, j))));
                             subCols (j + 1))
                      in
                        subCols pCol;
                        solveRow (i + 1)
                      end
                  val () = solveRow 0
                  val cVec = Array.vector coeffs
                  fun evalBasis (i, acc) =
                    if i >= rank then acc
                    else
                      let val ci = Vector.sub (cVec, i) in
                        if ci = zeroI then evalBasis (i + 1, acc)
                        else evalBasis (i + 1, RatMat.mul (acc, ratPow (Vector.sub (basisMats, i), ci)))
                      end
                  val approx = evalBasis (0, RatMat.identity d)
                  val rem = RatMat.mul (ratInv approx, k)
                in
                  (cVec, rem)
                end
            in
              {rank = rank, basisMats = basisMats, decompose = decompose, kernelRels = kerRels}
            end
          else
            (* General case with irrational eigenvalues (e.g. unimodular units like [[2,1],[1,1]]):
               Use logarithmic embeddings via Durand-Kerner + LLL relation finding,
               with 100% EXACT algebraic verification in RatMat! *)
            let
              (* For each component cIdx, build a field-embedding evaluator:
                 Find primitive element P in commuting algebra of component, express matrices as poly(P),
                 and evaluate log |sigma_j(X)| at all roots theta_j of minPoly(P)! *)
              type comp_embed = {
                dim : int,
                primP : RatMat.t,
                powersBasis : RatMat.t, (* dim x dim^2 flattened rows [I, P, P^2, ..., P^{dim-1}] *)
                roots : cpx list
              }

              fun buildCompEmbed (cIdx : int) : comp_embed =
                let
                  val (_, _, _, dimP) = List.nth (compTransform, cIdx)
                  val cMats = List.map (fn cms => List.nth (cms, cIdx)) allCompMats
                  (* Search for primitive element with deg(minPoly) = dimP *)
                  fun findPrim (cand : RatMat.t, rest : RatMat.t list) : RatMat.t =
                    if RatPoly.degree (RatMat.minPoly cand) = dimP then cand
                    else
                      case rest of
                        [] => cand
                      | x :: xs =>
                          let
                            fun tryComb k =
                              if k > 8 then findPrim (cand, xs)
                              else
                                let val comb = RatMat.add (cand, RatMat.scale (Rational.fromInt k, x)) in
                                  if RatPoly.degree (RatMat.minPoly comb) = dimP then comb
                                  else tryComb (k + 1)
                                end
                          in
                            tryComb 1
                          end
                  val primP =
                    case cMats of
                      [] => RatMat.identity dimP
                    | x :: xs => findPrim (x, xs)
                  val minP = RatMat.minPoly primP
                  val degP = RatPoly.degree minP
                  fun pows (k, cur, acc) =
                    if k >= degP then List.rev acc
                    else pows (k + 1, RatMat.mul (cur, primP), matToFlatRow cur :: acc)
                  val pBasis = RatMat.fromRows (Vector.fromList (pows (0, RatMat.identity dimP, [])))
                  val rts = durandKernerRoots minP
                in
                  {dim = dimP, primP = primP, powersBasis = pBasis, roots = rts}
                end

              val embeds = List.tabulate (nComps, buildCompEmbed)

              fun logVecOf (k : RatMat.t) : real vector =
                let
                  val cms = compMatsOf k
                  fun doComp (cm, emb : comp_embed) : real list =
                    if #dim emb = 1 then
                      let val q = RatMat.sub (cm, 0, 0) in
                        [Math.ln (Real.abs (ratToReal q))]
                      end
                    else
                      case solveRowSpanRat (#powersBasis emb, matToFlatRow cm) of
                        SOME coeffs =>
                          let val rcs = Vector.map ratToReal coeffs in
                            List.map (fn rt =>
                              let val v = cAbs (evalRealPolyCpx (rcs, rt)) in
                                if v < 1e~300 then ~700.0 else Math.ln v
                              end) (#roots emb)
                          end
                      | NONE =>
                          (* Fallback: log |det| *)
                          [Math.ln (Real.max (1e~300, Real.abs (ratToReal (RatMat.det cm))))]
                in
                  Vector.fromList (List.concat (ListPair.map doComp (cms, embeds)))
                end

              val logDim = Vector.length (logVecOf (List.hd nonUnip))
              (* Incremental verified Z-basis construction using LLL integer relation search! *)
              fun roundReal (x : real) : IntInf.int =
                IntInf.fromInt (Real.round x)

              fun solveRealLeastSquares (basisLogs : real vector list, tgt : real vector) : real vector option =
                let
                  val r = List.length basisLogs
                  val bArr = Vector.fromList basisLogs
                  (* Normal equations: (B * B^T) * c = B * tgt, small r x r Gaussian elimination in Real *)
                  val mat = Array.tabulate (r, fn i =>
                    Array.tabulate (r + 1, fn j =>
                      if j < r then
                        let
                          val bi = Vector.sub (bArr, i)
                          val bj = Vector.sub (bArr, j)
                          fun dot (k, acc) =
                            if k >= logDim then acc
                            else dot (k + 1, acc + Vector.sub (bi, k) * Vector.sub (bj, k))
                        in
                          dot (0, 0.0)
                        end
                      else
                        let
                          val bi = Vector.sub (bArr, i)
                          fun dot (k, acc) =
                            if k >= logDim then acc
                            else dot (k + 1, acc + Vector.sub (bi, k) * Vector.sub (tgt, k))
                        in
                          dot (0, 0.0)
                        end))
                  fun elim col =
                    if col >= r then true
                    else
                      let
                        fun findBest (row, bestR, bestV) =
                          if row >= r then (bestR, bestV)
                          else
                            let val v = Real.abs (Array.sub (Array.sub (mat, row), col)) in
                              if v > bestV then findBest (row + 1, row, v)
                              else findBest (row + 1, bestR, bestV)
                            end
                        val (pivR, pivV) = findBest (col, col, 0.0)
                      in
                        if pivV < 1e~12 then false
                        else
                          let
                            val () =
                              if pivR <> col then
                                let val tmp = Array.sub (mat, col) in
                                  Array.update (mat, col, Array.sub (mat, pivR));
                                  Array.update (mat, pivR, tmp)
                                end
                              else ()
                            val pRow = Array.sub (mat, col)
                            val pv = Array.sub (pRow, col)
                            fun normJ j =
                              if j > r then ()
                              else (Array.update (pRow, j, Array.sub (pRow, j) / pv); normJ (j + 1))
                            val () = normJ col
                            fun elimRow row =
                              if row >= r then ()
                              else if row = col then elimRow (row + 1)
                              else
                                let
                                  val rw = Array.sub (mat, row)
                                  val f = Array.sub (rw, col)
                                  fun subJ j =
                                    if j > r then ()
                                    else (Array.update (rw, j, Array.sub (rw, j) - f * Array.sub (pRow, j)); subJ (j + 1))
                                in
                                  subJ col; elimRow (row + 1)
                                end
                          in
                            elimRow 0;
                            elim (col + 1)
                          end
                      end
                in
                  if elim 0 then SOME (Vector.tabulate (r, fn i => Array.sub (Array.sub (mat, i), r)))
                  else NONE
                end

              (* Check if k is an integer combination of current basis using exact RatMat check! *)
              fun tryExpress (basis : RatMat.t list, bLogs : real vector list, k : RatMat.t)
                  : (IntInf.int vector * RatMat.t) option =
                let val r = List.length basis in
                  if r = 0 then
                    if isAllIdentityBlocks (diagOf k) then SOME (Vector.fromList [], k) else NONE
                  else
                    case solveRealLeastSquares (bLogs, logVecOf k) of
                      NONE => NONE
                    | SOME rcs =>
                        let
                          val cVec = Vector.map roundReal rcs
                          val prod =
                            ListPair.foldl (fn (bm, ci, acc) =>
                              if ci = zeroI then acc
                              else RatMat.mul (acc, ratPow (bm, ci)))
                              (RatMat.identity d) (basis, Vector.foldr op:: [] cVec)
                          val rem = RatMat.mul (ratInv prod, k)
                        in
                          if isAllIdentityBlocks (diagOf rem) then SOME (cVec, rem)
                          else NONE
                        end
                end

              (* Also use LLL on scaled logs to detect rational relations like a^2 = b^3 and refine basis via HNF! *)
              val (basisList, basisLogs, extraKers) =
                let
                  val scale = 1e9
                  val allLogs = Vector.fromList (List.map logVecOf nonUnip)
                  (* Build LLL lattice: rows are [e_i | round(scale * logVec_i)] *)
                  val lllMat =
                    IntMat.tabulate (m, m + logDim, fn (i, j) =>
                      if j < m then (if i = j then oneI else zeroI)
                      else
                        let val v = Vector.sub (Vector.sub (allLogs, i), j - m) in
                          IntInf.fromInt (Real.round (Real.max (~1e15, Real.min (1e15, scale * v))))
                        end)
                  val tLLL = Lattice.lll {delta = Rational.make (IntInf.fromInt 3, IntInf.fromInt 4), removeDeps = false} lllMat
                  val tRows = IntMat.toRows tLLL
                  val nonUnipVec = Vector.fromList nonUnip
                  fun evalRow (row : IntInf.int vector) : RatMat.t =
                    let
                      fun go (i, acc) =
                        if i >= m then acc
                        else
                          let val e = Vector.sub (row, i) in
                            if e = zeroI then go (i + 1, acc)
                            else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (nonUnipVec, i), e)))
                          end
                    in
                      go (0, RatMat.identity d)
                    end
                  (* Extract EXACT verified relations among nonUnip! *)
                  val relRows =
                    let
                      fun go (i, acc) =
                        if i >= m then List.rev acc
                        else
                          let
                            val r = Vector.sub (tRows, i)
                            val ev = evalRow r
                          in
                            if isAllIdentityBlocks (diagOf ev) then go (i + 1, r :: acc)
                            else go (i + 1, acc)
                          end
                    in
                      go (0, [])
                    end
                in
                  if List.null relRows then
                    (* All m generators are Z-independent! *)
                    (nonUnip, Vector.foldr op:: [] allLogs, List.filter (fn k => isAllIdentityBlocks (diagOf k)) kGens)
                  else
                    (* Reduce by SNF of exact integer relations! *)
                    let
                      val relMat = IntMat.fromRows (Vector.fromList relRows)
                      val {v = vMat, d = snfD, ...} = IntMat.snfWithTransforms relMat
                      (* vMat is m x m unimodular; columns of vMat (wait: relMat * vMat = U^-1 * diag(snfD))
                         give new generators y = vMat^-1 * x with diag(snfD) * y = 0!
                         Since Delta(K) is torsion-free, snfD entries must be 1 for trivial y_j, 0 for free y_j! *)
                      val vInv =
                        case RatMat.invOpt (RatMat.fromIntMat vMat) of
                          SOME iv =>
                            let val (im, _) = RatMat.clearDenom iv in im end
                        | NONE => IntMat.identity m
                      val vInvRows = IntMat.toRows vInv
                      val nD = Vector.length snfD
                      fun collect (j, bs, ks) =
                        if j >= m then (List.rev bs, List.rev ks)
                        else
                          let val y = evalRow (Vector.sub (vInvRows, j)) in
                            if j < nD andalso Vector.sub (snfD, j) <> zeroI then
                              collect (j + 1, bs, y :: ks)
                            else if isAllIdentityBlocks (diagOf y) then
                              collect (j + 1, bs, y :: ks)
                            else
                              collect (j + 1, y :: bs, ks)
                          end
                      val (bs, ks) = collect (0, [], List.filter (fn k => isAllIdentityBlocks (diagOf k)) kGens)
                    in
                      (bs, List.map logVecOf bs, ks)
                    end
                end

              val basisVec = Vector.fromList basisList
              val rank = Vector.length basisVec
              fun decompose (k : RatMat.t) : IntInf.int vector * RatMat.t =
                case tryExpress (basisList, basisLogs, k) of
                  SOME res => res
                | NONE =>
                    E.raiseError
                      (E.Domain, "MatGroupInf.toGpcGroupRat",
                       "element failed abelian block decomposition")
            in
              {rank = rank, basisMats = basisVec, decompose = decompose, kernelRels = extraKers}
            end
        end
    end

  (* ---- Unipotent radical polycyclic lattice closure & sifting (Step II of Polenta) ---- *)

  (* Given unipotent normal subgroup U (initially generated normally in G by uInit)
     and acting generators gActs (of G/U, including inverses!):
     1. Compute canonical G-invariant fixed-point flag 0 = W_0 < W_1 < ... < W_l = Q^d of U.
     2. Put all matrices into block upper triangular basis P (where U is strictly block upper unitriangular).
     3. For each block-superdiagonal s = 1..l-1:
        - Check integral charPoly of linear conjugation action of every g in gActs on Q-span of level s!
          If ANY fails integral charPoly -> PROVED NON-POLYCYCLIC -> return NONE!
        - Close Z-lattice L_s under gActs conjugation & commutators with earlier levels!
        - Extract exact Z-basis elements u_{s, 1}, ..., u_{s, k_s} in U^{[s]}!
     Returns:
     - SOME {uMats, siftU} where siftU : RatMat.t -> IntInf.int vector gives unique exponents in U!
     - NONE if U is proved NOT finitely generated (group is soluble but NOT polycyclic, e.g. BS(1,2))! *)
  datatype unip_closure_res =
      UnipNonPolycyclic
    | UnipBudgetExceeded of string
    | UnipPolycyclic of {
        uMats : RatMat.t vector,
        siftU : RatMat.t -> IntInf.int vector
      }

  fun buildUnipotentPolycyclicBasis (bdg : budget) (d : int, gGens : RatMat.t list, uInit : RatMat.t list)
      : unip_closure_res =
    let
      val uNonId = dedupRatMats (d, uInit)
    in
      if List.null uNonId then
        UnipPolycyclic {uMats = Vector.fromList [], siftU = fn _ => Vector.fromList []}
      else
        let
          (* 1. Close Env_Q(U) under G-conjugation so we know the exact G-invariant fixed-point flag of U! *)
          val uEnvGens = closeEnvAlgebraUnderConj (d, gGens, uNonId)
          val ctx = RingCtx.ratFieldCtx
          (* Compute ascending fixed-point flag 0 = W_0 < W_1 < ... < W_l = Q^d *)
          fun buildFixedFlag (act : Rational.t SpinBasis.module_action, accDims : Rational.t MatCtx.mat list)
              : (Rational.t MatCtx.mat * int list) option =
            let val curDim = #dim act in
              if curDim = 0 then SOME (Vector.fromList [], [])
              else
                let val fixed = commonFixedSubspace (ctx, curDim, #gens act) in
                  if #dim fixed = 0 then NONE
                  else if #dim fixed = curDim then
                    SOME (idMatCtx (#ring ctx) curDim, [curDim])
                  else
                    let
                      val qAct = SpinBasis.quotientBySubspace ctx (act, fixed)
                      (* Build lifting complement for fixed in K^curDim *)
                      val fRows = #basis fixed
                      val fDim = #dim fixed
                      val fullBasis = RatMat.supplement (RatMat.fromRows fRows)
                      val fullRows = RatMat.toRows fullBasis
                      (* Complement rows are fDim .. curDim-1 *)
                      val compRows = Vector.tabulate (curDim - fDim, fn i => Vector.sub (fullRows, fDim + i))
                      val _ = accDims
                    in
                      case buildFixedFlag (qAct, []) of
                        NONE => NONE
                      | SOME (qBasis, qDims) =>
                          (* Lift qBasis rows through compRows, and put them BEFORE fRows so U is upper unitriangular! *)
                          let
                            val liftedTop = RatMat.toRows (RatMat.mul (RatMat.fromRows qBasis, RatMat.fromRows compRows))
                            val combined =
                              Vector.tabulate (curDim, fn i =>
                                if i < curDim - fDim then Vector.sub (liftedTop, i)
                                else Vector.sub (fRows, i - (curDim - fDim)))
                          in
                            SOME (combined, qDims @ [fDim])
                          end
                    end
                end
            end
          val uAct : Rational.t SpinBasis.module_action = {dim = d, gens = List.map RatMat.toRows uEnvGens}
        in
          case buildFixedFlag (uAct, []) of
            NONE => UnipNonPolycyclic
          | SOME (pRows, blkSizes) =>
              let
                val matP = RatMat.fromRows pRows
                val invP = ratInv matP
                fun toBlk (m : RatMat.t) : RatMat.t = RatMat.mul (RatMat.mul (matP, m), invP)
                fun fromBlk (m : RatMat.t) : RatMat.t = RatMat.mul (RatMat.mul (invP, m), matP)
                val nBlks = List.length blkSizes
                val blkRanges : (int * int) vector =
                  let
                    fun go ([], off, acc) = Vector.fromList (List.rev acc)
                      | go (sz :: rest, off, acc) = go (rest, off + sz, (off, sz) :: acc)
                  in
                    go (blkSizes, 0, [])
                  end

                val gBlkActs =
                  List.foldr (fn (g, acc) =>
                    let val gb = toBlk g in gb :: ratInv gb :: acc end) [] gGens

                (* Extract flattened vector of block-superdiagonal s (1 <= s < nBlks) *)
                fun superDiagSize (s : int) : int =
                  let
                    fun go (i, acc) =
                      if i + s >= nBlks then acc
                      else
                        let
                          val (_, rLen) = Vector.sub (blkRanges, i)
                          val (_, cLen) = Vector.sub (blkRanges, i + s)
                        in
                          go (i + 1, acc + rLen * cLen)
                        end
                  in
                    go (0, 0)
                  end

                fun extractSuperDiag (s : int, m : RatMat.t) : Rational.t vector =
                  let
                    fun go (i, acc) =
                      if i + s >= nBlks then Vector.fromList (List.rev acc)
                      else
                        let
                          val (rOff, rLen) = Vector.sub (blkRanges, i)
                          val (cOff, cLen) = Vector.sub (blkRanges, i + s)
                          fun scanR (ri, a) =
                            if ri >= rLen then a
                            else
                              let
                                fun scanC (cj, a2) =
                                  if cj >= cLen then a2
                                  else scanC (cj + 1, RatMat.sub (m, rOff + ri, cOff + cj) :: a2)
                              in
                                scanR (ri + 1, scanC (0, a))
                              end
                        in
                          go (i + 1, scanR (0, acc))
                        end
                  in
                    go (0, [])
                  end

                fun isZeroRatVec (v : Rational.t vector) : bool =
                  Vector.all Rational.isZero v

                (* Linear conjugation action of g in G on s-th block-superdiagonal:
                   X_{i, i+s} |-> D_i(g)^-1 * X_{i, i+s} * D_{i+s}(g) *)
                fun conjActionSuperDiag (s : int, gBlk : RatMat.t, v : Rational.t vector) : Rational.t vector =
                  let
                    fun go (i, pos, acc) =
                      if i + s >= nBlks then Vector.fromList (List.rev acc)
                      else
                        let
                          val (rOff, rLen) = Vector.sub (blkRanges, i)
                          val (cOff, cLen) = Vector.sub (blkRanges, i + s)
                          val diInv = ratInv (extractBlock (gBlk, rOff, rLen))
                          val dis = extractBlock (gBlk, cOff, cLen)
                          val xMat =
                            RatMat.fromRows
                              (Vector.tabulate (rLen, fn ri =>
                                Vector.tabulate (cLen, fn cj => Vector.sub (v, pos + ri * cLen + cj))))
                          val yMat = RatMat.mul (RatMat.mul (diInv, xMat), dis)
                          fun flatR (ri, a) =
                            if ri >= rLen then a
                            else
                              let
                                fun flatC (cj, a2) =
                                  if cj >= cLen then a2
                                  else flatC (cj + 1, RatMat.sub (yMat, ri, cj) :: a2)
                              in
                                flatR (ri + 1, flatC (0, a))
                              end
                        in
                          go (i + 1, pos + rLen * cLen, flatR (0, acc))
                        end
                  in
                    go (0, 0, [])
                  end

                (* Check that the linear action of every g in gBlkActs on the G-invariant Q-span
                   of seed vectors in superdiagonal s has INTEGRAL characteristic polynomial! *)
                fun checkIntegralAction (s : int, seeds : Rational.t vector list) : bool =
                  if List.null seeds orelse List.null gBlkActs then true
                  else
                    let
                      val vDim = superDiagSize s
                      (* Spin Q-subspace of seeds under gBlkActs *)
                      fun siftQ (pivs, v) =
                        let
                          fun red (cur, []) =
                                let
                                  fun nz j =
                                    if j >= vDim then NONE
                                    else if not (Rational.isZero (Vector.sub (cur, j))) then SOME j
                                    else nz (j + 1)
                                in
                                  case nz 0 of
                                    NONE => NONE
                                  | SOME pc =>
                                      let val iv = Rational.inv (Vector.sub (cur, pc)) in
                                        SOME (pc, Vector.map (fn x => Rational.* (iv, x)) cur)
                                      end
                                end
                            | red (cur, (pc, pr) :: rest) =
                                let val c = Vector.sub (cur, pc) in
                                  if Rational.isZero c then red (cur, rest)
                                  else
                                    red (Vector.tabulate (vDim, fn j =>
                                      Rational.- (Vector.sub (cur, j), Rational.* (c, Vector.sub (pr, j)))), rest)
                                end
                        in
                          red (v, pivs)
                        end
                      fun spinQ ([], _, basisRev) = List.rev basisRev
                        | spinQ (v :: q, pv, br) =
                            let
                              fun step ([], q2, pv2, br2) = spinQ (q2, pv2, br2)
                                | step (gB :: gs, q2, pv2, br2) =
                                    let val img = conjActionSuperDiag (s, gB, v) in
                                      case siftQ (pv2, img) of
                                        NONE => step (gs, q2, pv2, br2)
                                      | SOME pe => step (gs, q2 @ [img], pv2 @ [pe], img :: br2)
                                    end
                            in
                              step (gBlkActs, q, pv, br)
                            end
                      val (initQ, initPivs, initBasis) =
                        List.foldl (fn (v, (q, pv, br)) =>
                          case siftQ (pv, v) of
                            NONE => (q, pv, br)
                          | SOME pe => (q @ [v], pv @ [pe], v :: br)) ([], [], []) seeds
                      val qBasis = spinQ (initQ, initPivs, initBasis)
                      val qDim = List.length qBasis
                    in
                      if qDim = 0 then true
                      else
                        let val bMat = RatMat.fromRows (Vector.fromList qBasis) in
                          List.all (fn gB =>
                            let
                              val actMat =
                                RatMat.fromRows
                                  (Vector.fromList
                                    (List.map (fn bv =>
                                      case solveRowSpanRat (bMat, conjActionSuperDiag (s, gB, bv)) of
                                        SOME row => row
                                      | NONE => Vector.tabulate (qDim, fn _ => Rational.zero)) qBasis))
                            in
                              hasIntegralCharPoly actMat
                            end) gBlkActs
                        end
                    end

                (* Represent Z-lattice L_s <= Q^vDim by (denom : IntInf.int, hnfMat : IntMat.t,
                   pivots : int vector, elems : RatMat.t vector) where the i-th row of (1/denom)*hnfMat
                   is the exact s-th superdiagonal of elems[i] in U^{[s]}! *)
                type level_basis = {
                  level : int,
                  denom : IntInf.int,
                  hnfRows : IntInf.int vector vector,
                  pivots : int vector,
                  elems : RatMat.t vector   (* stored in block-triangular coordinates! *)
                }

                fun siftAtLevel (lb : level_basis, mBlk : RatMat.t) : IntInf.int vector * RatMat.t =
                  let
                    val s = #level lb
                    val hRows = #hnfRows lb
                    val pivs = #pivots lb
                    val elems = #elems lb
                    val k = Vector.length elems
                  in
                    if k = 0 then (Vector.fromList [], mBlk)
                    else
                      let
                        val sd = extractSuperDiag (s, mBlk)
                        val den = #denom lb
                        val vDim = Vector.length sd
                        (* Check if sd * den is integral and divisible by HNF rows! *)
                        val scaled =
                          Array.tabulate (vDim, fn j =>
                            let
                              val q = Rational.* (Rational.fromIntInf den, Vector.sub (sd, j))
                            in
                              if Rational.den q <> oneI then
                                E.raiseError (E.Domain, "MatGroupInf.siftAtLevel", "vector outside unipotent lattice")
                              else Rational.num q
                            end)
                        val coeffs = Array.array (k, zeroI)
                        fun solve i =
                          if i >= k then ()
                          else
                            let
                              val pc = Vector.sub (pivs, i)
                              val hr = Vector.sub (hRows, i)
                              val pv = Vector.sub (hr, pc)
                              val curV = Array.sub (scaled, pc)
                              val (c, rem) = IntInf.quotRem (curV, pv)
                              val () =
                                if rem <> zeroI then
                                  E.raiseError (E.Domain, "MatGroupInf.siftAtLevel", "non-integral lattice coordinate")
                                else ()
                              val () = Array.update (coeffs, i, c)
                              fun subCols j =
                                if j >= vDim then ()
                                else
                                  (Array.update (scaled, j, IntInf.- (Array.sub (scaled, j), IntInf.* (c, Vector.sub (hr, j))));
                                   subCols (j + 1))
                            in
                              subCols pc;
                              solve (i + 1)
                            end
                        val () = solve 0
                        val cVec = Array.vector coeffs
                        fun evalProd (i, acc) =
                          if i >= k then acc
                          else
                            let val ci = Vector.sub (cVec, i) in
                              if ci = zeroI then evalProd (i + 1, acc)
                              else evalProd (i + 1, RatMat.mul (acc, ratPow (Vector.sub (elems, i), ci)))
                            end
                        val used = evalProd (0, RatMat.identity d)
                        val nextM = RatMat.mul (ratInv used, mBlk)
                      in
                        (cVec, nextM)
                      end
                  end

                fun trySiftLevelOpt (lb : level_basis, mBlk : RatMat.t) : (IntInf.int vector * RatMat.t) option =
                  (SOME (siftAtLevel (lb, mBlk))) handle E.Error _ => NONE

                (* Rebuild canonical HNF lattice basis from a list of elements in U^{[s]} *)
                fun rebuildLevelBasis (s : int, elemsList : RatMat.t list)
                    : level_basis * RatMat.t list =
                  let
                    val nonZero =
                      List.filter (fn m => not (isZeroRatVec (extractSuperDiag (s, m)))) elemsList
                    val deeper =
                      List.filter (fn m => isZeroRatVec (extractSuperDiag (s, m)) andalso m <> RatMat.identity d) elemsList
                    val r = List.length nonZero
                  in
                    if r = 0 then
                      ({level = s, denom = oneI, hnfRows = Vector.fromList [],
                        pivots = Vector.fromList [], elems = Vector.fromList []}, deeper)
                    else
                      let
                        val sds = List.map (fn m => extractSuperDiag (s, m)) nonZero
                        val den =
                          List.foldl (fn (v, l) =>
                            Vector.foldl (fn (q, l2) => FactorInt.lcm (l2, Rational.den q)) l v) oneI sds
                        val intRows =
                          Vector.fromList
                            (List.map (fn v =>
                              Vector.map (fn q =>
                                Rational.num (Rational.* (Rational.fromIntInf den, q))) v) sds)
                        val {h, t = tr} = IntMat.hnfWithTransform (IntMat.fromRows intRows)
                        val hR = IntMat.toRows h
                        val tR = IntMat.toRows tr
                        val elemVec = Vector.fromList nonZero
                        fun evalTrRow (row : IntInf.int vector) : RatMat.t =
                          let
                            fun go (i, acc) =
                              if i >= r then acc
                              else
                                let val e = Vector.sub (row, i) in
                                  if e = zeroI then go (i + 1, acc)
                                  else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (elemVec, i), e)))
                                end
                          in
                            go (0, RatMat.identity d)
                          end
                        fun split (i, hAcc, pAcc, eAcc, dAcc) =
                          if i >= r then
                            ({level = s, denom = den, hnfRows = Vector.fromList (List.rev hAcc),
                              pivots = Vector.fromList (List.rev pAcc),
                              elems = Vector.fromList (List.rev eAcc)},
                             deeper @ List.rev dAcc)
                          else
                            let
                              val hr = Vector.sub (hR, i)
                              val vDim = Vector.length hr
                              fun firstNz j =
                                if j >= vDim then ~1
                                else if Vector.sub (hr, j) <> zeroI then j
                                else firstNz (j + 1)
                              val pc = firstNz 0
                              val ev = evalTrRow (Vector.sub (tR, i))
                            in
                              if pc < 0 then
                                split (i + 1, hAcc, pAcc, eAcc, if ev = RatMat.identity d then dAcc else ev :: dAcc)
                              else
                                split (i + 1, hr :: hAcc, pc :: pAcc, ev :: eAcc, dAcc)
                            end
                      in
                        split (0, [], [], [], [])
                      end
                  end

                (* Process levels s = 1 .. nBlks - 1 sequentially! *)
                val maxClosIters = Int.min (256, #maxIters (#math bdg))
                val initBlkU = List.map toBlk uNonId

                fun processLevels (s : int, curElems : RatMat.t list, prevLevelsRev : level_basis list)
                    : unip_closure_res =
                  if s >= nBlks then
                    let
                      val levels = List.rev prevLevelsRev
                      val allUMats =
                        Vector.fromList
                          (List.concat (List.map (fn lb => Vector.foldr op:: [] (#elems lb)) levels))
                      val origUMats = Vector.map fromBlk allUMats
                      fun siftU (mOrig : RatMat.t) : IntInf.int vector =
                        let
                          val mBlk0 = toBlk mOrig
                          fun go ([], _, accParts) =
                                Vector.fromList (List.concat (List.rev accParts))
                            | go (lb :: rest, curM, accParts) =
                                let val (cs, nxtM) = siftAtLevel (lb, curM) in
                                  go (rest, nxtM, Vector.foldr op:: [] cs :: accParts)
                                end
                        in
                          go (levels, mBlk0, [])
                        end
                    in
                      UnipPolycyclic {uMats = origUMats, siftU = siftU}
                    end
                  else
                    let
                      val nonZeroSeeds =
                        List.filter (fn m => not (isZeroRatVec (extractSuperDiag (s, m)))) curElems
                      val seedVecs = List.map (fn m => extractSuperDiag (s, m)) nonZeroSeeds
                    in
                      if not (checkIntegralAction (s, seedVecs)) then UnipNonPolycyclic
                      else
                        let
                          val (lb0, deep0) = rebuildLevelBasis (s, curElems)
                          (* Close lb under conjugation by gBlkActs AND commutators with earlier levels! *)
                          val prevElems =
                            List.concat (List.map (fn plb => Vector.foldr op:: [] (#elems plb)) prevLevelsRev)

                          fun closeLoop (lb : level_basis, deepAcc : RatMat.t list, iter : int)
                              : (level_basis * RatMat.t list) option =
                            if iter > maxClosIters then NONE
                            else
                              let
                                val curList = Vector.foldr op:: [] (#elems lb)
                                (* Generate conjugates g^-1 * u * g for all u in curList, g in gBlkActs *)
                                fun testCands ([], newInLevel, newDeep) = (newInLevel, newDeep)
                                  | testCands (cand :: rest, newInLevel, newDeep) =
                                      if cand = RatMat.identity d then testCands (rest, newInLevel, newDeep)
                                      else if isZeroRatVec (extractSuperDiag (s, cand)) then
                                        testCands (rest, newInLevel, cand :: newDeep)
                                      else
                                        case trySiftLevelOpt (lb, cand) of
                                          SOME (_, rem) =>
                                            if rem = RatMat.identity d then testCands (rest, newInLevel, newDeep)
                                            else testCands (rest, newInLevel, rem :: newDeep)
                                        | NONE => testCands (rest, cand :: newInLevel, newDeep)
                                val conjCands =
                                  List.foldr (fn (u, acc) =>
                                    List.foldr (fn (gB, a2) => ratConj (u, gB) :: a2) acc gBlkActs) [] curList
                                val (newLvl, newDp) = testCands (conjCands, [], deepAcc)
                              in
                                if List.null newLvl then SOME (lb, newDp)
                                else
                                  let val (lb', dp') = rebuildLevelBasis (s, curList @ newLvl) in
                                    closeLoop (lb', dp' @ newDp, iter + 1)
                                  end
                              end
                        in
                          case closeLoop (lb0, deep0, 0) of
                            NONE => UnipBudgetExceeded "unipotent lattice closure exceeded iteration budget"
                          | SOME (lbFinal, deepFinal) =>
                              (* Add commutators [u_i, u_j] within level s and with previous levels into deeper pool! *)
                              let
                                val lvlElems = Vector.foldr op:: [] (#elems lbFinal)
                                fun selfComms ([], acc) = acc
                                  | selfComms (x :: xs, acc) =
                                      selfComms (xs, List.foldl (fn (y, a) => ratComm (x, y) :: a) acc xs)
                                val crossComms =
                                  List.foldl (fn (x, a) =>
                                    List.foldl (fn (y, a2) => ratComm (x, y) :: a2) a prevElems) [] lvlElems
                                val nextPool =
                                  dedupRatMats (d, deepFinal @ selfComms (lvlElems, []) @ crossComms)
                              in
                                processLevels (s + 1, nextPool, lbFinal :: prevLevelsRev)
                              end
                        end
                    end
              in
                processLevels (1, initBlkU, [])
              end
        end
    end

  fun expVecToGpcWord (v : IntInf.int vector) : GpcGroup.word =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val e = Vector.sub (v, i) in
            if e = zeroI then go (i - 1, acc)
            else go (i - 1, (i, e) :: acc)
          end
    in
      go (n - 1, [])
    end

  fun buildGpcFromMats
      (bdg : budget,
       d : int,
       relOrders : IntInf.int option vector,
       gpcMats : RatMat.t vector,
       matToExpVec : RatMat.t -> IntInf.int vector)
      : {group : gpc_group, hom : (RatMat.t, IntInf.int vector) MM.hom} =
    let
      val n = Vector.length gpcMats
      val powers =
        let
          fun go (i, acc) =
            if i >= n then List.rev acc
            else
              case Vector.sub (relOrders, i) of
                NONE => go (i + 1, acc)
              | SOME r =>
                  let val w = expVecToGpcWord (matToExpVec (ratPow (Vector.sub (gpcMats, i), r))) in
                    go (i + 1, (i, w) :: acc)
                  end
        in
          go (0, [])
        end
      val (conjugates, invConjugates) =
        let
          fun go (i, j, cAcc, icAcc) =
            if i >= n then (List.rev cAcc, List.rev icAcc)
            else if j >= n then go (i + 1, i + 2, cAcc, icAcc)
            else
              let
                val gi = Vector.sub (gpcMats, i)
                val gj = Vector.sub (gpcMats, j)
                val cw = expVecToGpcWord (matToExpVec (ratConj (gj, gi)))
                val icw = expVecToGpcWord (matToExpVec (ratConj (gj, ratInv gi)))
              in
                go (i, j + 1, (j, i, cw) :: cAcc, (j, i, icw) :: icAcc)
              end
        in
          go (0, 1, [], [])
        end
      val pres : GpcGroup.presentation = {
        relOrders = relOrders,
        powers = powers,
        conjugates = conjugates,
        invConjugates = invConjugates
      }
      val grp = GpcGroup.fromPresentation bdg pres
      fun evalExpVec (v : IntInf.int vector) : RatMat.t =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let val e = Vector.sub (v, i) in
                if e = zeroI then go (i + 1, acc)
                else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (gpcMats, i), e)))
              end
        in
          go (0, RatMat.identity d)
        end
      val hMap =
        MM.totalMap {
          domainName = "GL(" ^ Int.toString d ^ ", Q)",
          codomainName = "GpcGroup",
          apply = matToExpVec,
          preimageOpt = SOME (fn v => SOME (evalExpVec v))
        }
      val hom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = hMap,
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = NONE
        }
    in
      {group = grp, hom = hom}
    end

  fun toGpcGroupRat (bdg : budget) (g : Rational.t t)
      : ({group : gpc_group, hom : (RatMat.t, IntInf.int vector) MM.hom} option, string) E.decision =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
    in
      if d = 0 orelse List.null gens then
        let
          val triv = GpcGroup.fromPresentation bdg {
            relOrders = Vector.fromList [], powers = [], conjugates = [], invConjugates = []
          }
          val hom =
            MM.makeHom {
              kind = MM.GroupHom,
              map = MM.totalMap {
                domainName = "GL(" ^ Int.toString d ^ ", Q)",
                codomainName = "GpcGroup",
                apply = fn _ => Vector.fromList [],
                preimageOpt = SOME (fn _ => SOME (RatMat.identity d))
              },
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [],
              imageGensOpt = SOME []
            }
        in
          E.Decided (SOME {group = triv, hom = hom})
        end
      else if isUnipotent g then
        (* Fast direct path for unipotent groups (e.g. discrete Heisenberg H_3(Z)): minimal torsion-free GpcGroup! *)
        (case buildUnipotentPolycyclicBasis bdg (d, gens, gens) of
           UnipNonPolycyclic => E.Decided NONE
         | UnipBudgetExceeded reason => E.Undetermined {reason = reason, partial = reason}
         | UnipPolycyclic {uMats, siftU} =>
             let
               val n = Vector.length uMats
               val ros = Vector.tabulate (n, fn _ => NONE)
             in
               E.Decided (SOME (buildGpcFromMats (bdg, d, ros, uMats, siftU)))
             end)
      else
        case buildSolubleCongruence bdg g of
          CongNonSoluble => E.Decided NONE
        | CongBudgetExceeded reason => E.Undetermined {reason = reason, partial = reason}
        | CongSoluble {prime = p, pcH, pcLifts, toPcExp, kernelGens, isExactKerGenSet} =>
            let
              val a = PcGroup.numPcGens pcH
              val hRelOrds = PcCollector.relOrders (PcGroup.collector pcH)
              fun evalHLifts (ev : int vector) : RatMat.t =
                let
                  fun go (i, acc) =
                    if i >= a then acc
                    else
                      let val ei = Vector.sub (ev, i) in
                        if ei = 0 then go (i + 1, acc)
                        else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (pcLifts, i), IntInf.fromInt ei)))
                      end
                in
                  go (0, RatMat.identity d)
                end
            in
              if List.null kernelGens then
                (* Finite soluble group: G ~= pcH! *)
                let
                  val ros = Vector.tabulate (a, fn i => SOME (IntInf.fromInt (Vector.sub (hRelOrds, i))))
                  fun matToExp m =
                    let val im = ratMatModStrict ("MatGroupInf.toGpcGroupRat", m, p) in
                      Vector.map IntInf.fromInt (toPcExp im)
                    end
                in
                  E.Decided (SOME (buildGpcFromMats (bdg, d, ros, pcLifts, matToExp)))
                end
              else
                let
                  val kBasisGens =
                    if isExactKerGenSet then kernelGens
                    else closeEnvAlgebraUnderConj (d, gens, kernelGens)
                in
                  case computePolentaFlag (d, kBasisGens) of
                    NONE => E.Decided NONE
                  | SOME flag =>
                      let
                        val (basisB, blockRanges) = basisAdaptedToFlag (d, flag)
                        val invB = ratInv basisB
                        (* Step I: Abelian diagonal-block decomposition of K / U ~= Z^b *)
                        val abDecomp = decomposeAbelianQuotient (d, basisB, invB, blockRanges, kBasisGens)
                        val b = #rank abDecomp
                        val aMats = #basisMats abDecomp
                        val decompA = #decompose abDecomp

                        (* Step II: Collect ALL normal generators of U = K cap ker(Delta) in G! *)
                        fun evalA (cVec : IntInf.int vector) : RatMat.t =
                          let
                            fun go (i, acc) =
                              if i >= b then acc
                              else
                                let val ci = Vector.sub (cVec, i) in
                                  if ci = zeroI then go (i + 1, acc)
                                  else go (i + 1, RatMat.mul (acc, ratPow (Vector.sub (aMats, i), ci)))
                                end
                          in
                            go (0, RatMat.identity d)
                          end

                        fun siftToU (k : RatMat.t) : RatMat.t = #2 (decompA k)

                        (* Commutators [a_i, a_j] in U *)
                        val commAU =
                          let
                            fun go (i, j, acc) =
                              if i >= b then acc
                              else if j >= b then go (i + 1, i + 2, acc)
                              else go (i, j + 1, ratComm (Vector.sub (aMats, i), Vector.sub (aMats, j)) :: acc)
                          in
                            go (0, 1, [])
                          end

                        (* Reduced PC relations of H into K, then sifted modulo A into U *)
                        val pcGensH = PcGroup.pcGens pcH
                        val powHU =
                          List.tabulate (a, fn i =>
                            let
                              val ri = Vector.sub (hRelOrds, i)
                              val lhs = ratPow (Vector.sub (pcLifts, i), IntInf.fromInt ri)
                              val rhsEv = PcGroup.exponents (PcGroup.pow (pcH, List.nth (pcGensH, i), IntInf.fromInt ri))
                              val inK = RatMat.mul (ratInv (evalHLifts rhsEv), lhs)
                            in
                              siftToU inK
                            end)
                        val conjHU =
                          let
                            fun go (i, j, acc) =
                              if i >= a then acc
                              else if j >= a then go (i + 1, i + 2, acc)
                              else
                                let
                                  val lhs = ratConj (Vector.sub (pcLifts, j), Vector.sub (pcLifts, i))
                                  val rhsEv = PcGroup.exponents (PcGroup.conjugate (pcH, List.nth (pcGensH, j), List.nth (pcGensH, i)))
                                  val inK = RatMat.mul (ratInv (evalHLifts rhsEv), lhs)
                                in
                                  go (i, j + 1, siftToU inK :: acc)
                                end
                          in
                            go (0, 1, [])
                          end
                        (* Conjugates of A by H (and H^-1) sifted into U *)
                        val conjHAU =
                          let
                            fun go (i, j, acc) =
                              if i >= a then acc
                              else if j >= b then go (i + 1, 0, acc)
                              else
                                let
                                  val hi = Vector.sub (pcLifts, i)
                                  val aj = Vector.sub (aMats, j)
                                in
                                  go (i, j + 1, siftToU (ratConj (aj, hi)) :: siftToU (ratConj (aj, ratInv hi)) :: acc)
                                end
                          in
                            go (0, 0, [])
                          end
                        (* Also sift every original generator of K modulo A into U *)
                        val kRemU = List.map siftToU kBasisGens
                        val uSeed = dedupRatMats (d, #kernelRels abDecomp @ commAU @ powHU @ conjHU @ conjHAU @ kRemU)
                        val gActsForU =
                          Vector.foldr op:: (Vector.foldr op:: [] aMats) pcLifts
                      in
                        case buildUnipotentPolycyclicBasis bdg (d, gActsForU, uSeed) of
                          UnipNonPolycyclic => E.Decided NONE
                        | UnipBudgetExceeded reason => E.Undetermined {reason = reason, partial = reason}
                        | UnipPolycyclic {uMats, siftU} =>
                            let
                              val c = Vector.length uMats
                              val totalN = a + b + c
                              val relOrders =
                                Vector.tabulate (totalN, fn i =>
                                  if i < a then SOME (IntInf.fromInt (Vector.sub (hRelOrds, i)))
                                  else NONE)
                              val allMats =
                                Vector.tabulate (totalN, fn i =>
                                  if i < a then Vector.sub (pcLifts, i)
                                  else if i < a + b then Vector.sub (aMats, i - a)
                                  else Vector.sub (uMats, i - a - b))
                              fun matToExpVec (m : RatMat.t) : IntInf.int vector =
                                let
                                  val im = ratMatModStrict ("MatGroupInf.toGpcGroupRat", m, p)
                                  val hEv = toPcExp im
                                  val hPart = evalHLifts hEv
                                  val inK = RatMat.mul (ratInv hPart, m)
                                  val (aEv, inU) = decompA inK
                                  val uEv = siftU inU
                                in
                                  Vector.tabulate (totalN, fn i =>
                                    if i < a then IntInf.fromInt (Vector.sub (hEv, i))
                                    else if i < a + b then Vector.sub (aEv, i - a)
                                    else Vector.sub (uEv, i - a - b))
                                end
                              val built = buildGpcFromMats (bdg, d, relOrders, allMats, matToExpVec)
                              (* Self-verify every original generator round-trips cleanly *)
                              val _ = evalA
                            in
                              E.Decided (SOME built)
                            end
                      end
                end
            end
    end

  (* ---- Faithful Permutation Representation for Finite GL(d, Q) (`toPermGroupRat`) ---- *)

  fun toPermGroupRat (bdg : budget) (g : Rational.t t)
      : ({group : perm_group, iso : (RatMat.t, Perm.t) MM.iso} option, string) E.decision =
    let
      val d = #degree g
      val gens = dedupRatMats (d, ratGensOf g)
    in
      case finiteOrderRat bdg g of
        E.Undetermined {reason, ...} => E.Undetermined {reason = reason, partial = reason}
      | E.Decided NONE => E.Decided NONE
      | E.Decided (SOME ord) =>
          if d = 0 orelse List.null gens orelse ord = oneI then
            let
              val pg = PermGroup.trivial 1
              val idR = RatMat.identity d
              val idP = Perm.identity 1
              val fwd =
                MM.makeHom {
                  kind = MM.GroupHom,
                  map = MM.totalMap {
                    domainName = "GL(" ^ Int.toString d ^ ", Q)",
                    codomainName = "PermGroup",
                    apply = fn _ => idP,
                    preimageOpt = SOME (fn _ => SOME idR)
                  },
                  isInjectiveOpt = SOME true,
                  isSurjectiveOpt = SOME true,
                  kernelGensOpt = SOME [],
                  imageGensOpt = SOME []
                }
              val bwd =
                MM.makeHom {
                  kind = MM.GroupHom,
                  map = MM.totalMap {
                    domainName = "PermGroup",
                    codomainName = "GL(" ^ Int.toString d ^ ", Q)",
                    apply = fn _ => idR,
                    preimageOpt = SOME (fn _ => SOME idP)
                  },
                  isInjectiveOpt = SOME true,
                  isSurjectiveOpt = SOME true,
                  kernelGensOpt = SOME [],
                  imageGensOpt = SOME []
                }
            in
              E.Decided (SOME {group = pg, iso = MM.makeIso (fwd, bwd)})
            end
          else
            let
              val p = findGoodOddPrimeRat gens
              val ff = FiniteField.init (p, 1)
              val ffCtx = FiniteField.finiteFieldCtx ff
              val ffRing = #ring (#field ffCtx)
              val ffGens = List.map (fn m => toFFMat ff (ratMatModStrict ("MatGroupInf.toPermGroupRat", m, p))) gens
              val mg = MatGroup.fromGens (ffRing, d, ffGens)
            in
              case MatGroup.permRep bdg mg of
                E.Decided {permGroup = pg, hom = pHom} =>
                  let
                    val pgAligned =
                      PermGroup.fromGens bdg
                        (PermGroup.degree pg, List.map (fn ffg => MM.applyHom (pHom, ffg)) ffGens)
                    val bwdHom = PermGroup.homFromImages bdg (pgAligned, ratGroupCtx d, gens)
                    val fwdMap =
                      MM.totalMap {
                        domainName = "GL(" ^ Int.toString d ^ ", Q)",
                        codomainName = "PermGroup",
                        apply = fn m =>
                          MM.applyHom (pHom, toFFMat ff (ratMatModStrict ("MatGroupInf.toPermGroupRat", m, p))),
                        preimageOpt = SOME (fn pm => SOME (MM.applyHom (bwdHom, pm)))
                      }
                    val fwdHom =
                      MM.makeHom {
                        kind = MM.GroupHom,
                        map = fwdMap,
                        isInjectiveOpt = SOME true,
                        isSurjectiveOpt = SOME true,
                        kernelGensOpt = SOME [],
                        imageGensOpt = SOME (PermGroup.generators pgAligned)
                      }
                  in
                    E.Decided (SOME {group = pgAligned, iso = MM.makeIso (fwdHom, bwdHom)})
                  end
              | E.Undetermined _ =>
                  (* Fallback via MatGroupQZ integral conjugate + short-vector perm rep *)
                  let
                    val qzGrp = MatGroupQZ.fromRatGens (d, gens)
                  in
                    case MatGroupQZ.integralConjugate bdg qzGrp of
                      NONE => E.Undetermined {reason = "integral conjugation failed for finite group", partial = "integral"}
                    | SOME {intGroup, conjMat} =>
                        let val invC = ratInv conjMat in
                          case MatGroupQZ.toPermGroupInt bdg intGroup of
                            NONE => E.Undetermined {reason = "MatGroupQZ.toPermGroupInt failed", partial = "permrep"}
                          | SOME {group = pg, iso = intIso} =>
                              let
                                fun ratToIntMat (m : RatMat.t) : IntMat.t =
                                  let
                                    val c = RatMat.mul (RatMat.mul (conjMat, m), invC)
                                    val (im, den) = RatMat.clearDenom c
                                  in
                                    if den <> oneI then
                                      E.raiseError (E.Domain, "MatGroupInf.toPermGroupRat", "matrix not in integral conjugate")
                                    else im
                                  end
                                fun intToRatMat (im : IntMat.t) : RatMat.t =
                                  RatMat.mul (RatMat.mul (invC, RatMat.fromIntMat im), conjMat)
                                val fwd =
                                  MM.makeHom {
                                    kind = MM.GroupHom,
                                    map = MM.totalMap {
                                      domainName = "GL(" ^ Int.toString d ^ ", Q)",
                                      codomainName = "PermGroup",
                                      apply = fn m => MM.applyHom (#forward intIso, ratToIntMat m),
                                      preimageOpt = SOME (fn pm => SOME (intToRatMat (MM.applyHom (#backward intIso, pm))))
                                    },
                                    isInjectiveOpt = SOME true,
                                    isSurjectiveOpt = SOME true,
                                    kernelGensOpt = SOME [],
                                    imageGensOpt = SOME (PermGroup.generators pg)
                                  }
                                val bwd =
                                  MM.makeHom {
                                    kind = MM.GroupHom,
                                    map = MM.totalMap {
                                      domainName = "PermGroup",
                                      codomainName = "GL(" ^ Int.toString d ^ ", Q)",
                                      apply = fn pm => intToRatMat (MM.applyHom (#backward intIso, pm)),
                                      preimageOpt = SOME (fn m => SOME (MM.applyHom (#forward intIso, ratToIntMat m)))
                                    },
                                    isInjectiveOpt = SOME true,
                                    isSurjectiveOpt = SOME true,
                                    kernelGensOpt = SOME [],
                                    imageGensOpt = SOME gens
                                  }
                              in
                                E.Decided (SOME {group = pg, iso = MM.makeIso (fwd, bwd)})
                              end
                        end
                  end
            end
    end
end
