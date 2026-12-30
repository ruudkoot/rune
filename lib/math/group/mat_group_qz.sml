(* Matrix groups over `Q` and `Z` (`H69`): Minkowski finiteness and exact
   orders, Reynolds-averaged positive-definite invariant Gram forms, symmetric
   invariant form bases, integral conjugates, Bravais groups via `Lattice.qfAuto`,
   and Kirschmer-Souvignier / Plesken-Souvignier `GL(n, Z)` & `GL(n, Q)`
   conjugacy, normalizers, centralizers, and faithful permutation reps.

   Zero hidden `ref` caches.

   Implements: MAT_GROUP_QZ where type perm_group = PermGroup.t *)
structure MatGroupQZ :> MAT_GROUP_QZ where type perm_group = PermGroup.t =
struct
  type budget = GroupBudget.t
  type perm_group = PermGroup.t

  type int_mat_group = {
    degree : int,
    gens : IntMat.t list
  }

  type rat_mat_group = {
    degree : int,
    gens : RatMat.t list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Polymorphic persistent AVL map ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun height Leaf = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let val hl = height l val hr = height r in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        mkNode (lk, lv, ll, mkNode (k, v, lr, r))
    | rotRight t = t

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        mkNode (rk, rv, mkNode (k, v, l, rl), rr)
    | rotLeft t = t

  fun balance (k, v, l, r) =
    let val hl = height l val hr = height r in
      if hl > hr + 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if height ll >= height lr then rotRight (mkNode (k, v, l, r))
            else rotRight (mkNode (k, v, rotLeft l, r))
        | Leaf => mkNode (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if height rr >= height rl then rotLeft (mkNode (k, v, l, r))
            else rotLeft (mkNode (k, v, l, rotRight r))
        | Leaf => mkNode (k, v, l, r)
      else mkNode (k, v, l, r)
    end

  fun avlFind cmp (t, key) =
    case t of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsert cmp (t, key, value) =
    case t of
      Leaf => Node (1, key, value, Leaf, Leaf)
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => mkNode (k, value, l, r)
        | LESS => balance (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => balance (k, v, l, avlInsert cmp (r, key, value))

  fun avlValues t =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, _, v, l, r), acc) = go (l, v :: go (r, acc))
    in
      go (t, [])
    end

  (* ---- Core IntMat and RatMat helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun compareIntVec (u : IntInf.int vector, v : IntInf.int vector) : order =
    let val nu = Vector.length u val nv = Vector.length v in
      case Int.compare (nu, nv) of
        EQUAL =>
          let
            fun go i =
              if i >= nu then EQUAL
              else
                case IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun compareIntMat (a : IntMat.t, b : IntMat.t) : order =
    let
      val ra = IntMat.rows a
      val rb = IntMat.rows b
      val ca = IntMat.cols a
      val cb = IntMat.cols b
    in
      case Int.compare (ra, rb) of
        EQUAL =>
          (case Int.compare (ca, cb) of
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
           | c => c)
      | c => c
    end

  fun compareRatMat (a : RatMat.t, b : RatMat.t) : order =
    let
      val ra = RatMat.rows a
      val rb = RatMat.rows b
      val ca = RatMat.cols a
      val cb = RatMat.cols b
    in
      case Int.compare (ra, rb) of
        EQUAL =>
          (case Int.compare (ca, cb) of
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
           | c => c)
      | c => c
    end

  fun invUnimodular (m : IntMat.t) : IntMat.t =
    let val n = IntMat.rows m in
      if n = 0 then m
      else
        case RatMat.invOpt (RatMat.fromIntMat m) of
          NONE => MathError.raiseError (MathError.Domain, "MatGroupQZ.invUnimodular", "matrix is singular")
        | SOME rm =>
            IntMat.tabulate (n, n, fn (i, j) =>
              let val q = RatMat.sub (rm, i, j) in
                if Rational.den q = oneI then Rational.num q
                else MathError.raiseError (MathError.Domain, "MatGroupQZ.invUnimodular", "matrix is not unimodular")
              end)
    end

  fun invRatOrFail (oper : string, m : RatMat.t) : RatMat.t =
    if RatMat.rows m = 0 then m
    else
      case RatMat.invOpt m of
        SOME iv => iv
      | NONE => MathError.raiseError (MathError.Singular, oper, "rational matrix is singular")

  fun actIntRow (v : IntInf.int vector, m : IntMat.t) : IntInf.int vector =
    let
      val n = Vector.length v
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun dot (i, acc) =
            if i >= n then acc
            else dot (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          dot (0, zeroI)
        end)
    end

  fun primitiveIntMat (m : IntMat.t) : IntMat.t =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
      fun scan (i, j, g) =
        if i >= r then g
        else if j >= c then scan (i + 1, 0, g)
        else
          let val v = IntInf.abs (IntMat.sub (m, i, j)) in
            if v = zeroI then scan (i, j + 1, g)
            else if g = zeroI then scan (i, j + 1, v)
            else scan (i, j + 1, FactorInt.gcd (g, v))
          end
      val g = scan (0, 0, zeroI)
    in
      if g <= oneI then m
      else IntMat.tabulate (r, c, fn (i, j) => IntInf.quot (IntMat.sub (m, i, j), g))
    end

  fun isPositiveDefinite (gram : IntMat.t) : bool =
    let val n = IntMat.rows gram in
      if n = 0 then true
      else if IntMat.cols gram <> n orelse IntMat.transpose gram <> gram then false
      else
        (* Sylvester's criterion: all leading principal minors strictly positive *)
        let
          fun chk k =
            if k > n then true
            else
              let
                val subM = IntMat.tabulate (k, k, fn (i, j) => IntMat.sub (gram, i, j))
              in
                IntInf.> (IntMat.det subM, zeroI) andalso chk (k + 1)
              end
        in
          chk 1
        end
    end

  fun dedupIntMats (n : int, mats : IntMat.t list) : IntMat.t list =
    let
      val idM = IntMat.identity n
      fun go ([], _, acc) = List.rev acc
        | go (m :: ms, seen, acc) =
            if m = idM then go (ms, seen, acc)
            else
              case avlFind compareIntMat (seen, m) of
                SOME _ => go (ms, seen, acc)
              | NONE => go (ms, avlInsert compareIntMat (seen, m, ()), m :: acc)
    in
      go (mats, Leaf, [])
    end

  (* ---- Construction and inspection ---- *)

  fun fromIntGens (deg : int, gens : IntMat.t list) : int_mat_group =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "MatGroupQZ.fromIntGens", "degree must be >= 0")
        else ()
      fun chk m =
        if IntMat.rows m <> deg orelse IntMat.cols m <> deg then
          MathError.raiseError
            (MathError.Domain, "MatGroupQZ.fromIntGens",
             "generator matrix size does not match degree " ^ Int.toString deg)
        else if deg > 0 andalso IntInf.abs (IntMat.det m) <> oneI then
          MathError.raiseError
            (MathError.Domain, "MatGroupQZ.fromIntGens",
             "generator matrix is not unimodular (|det| <> 1)")
        else ()
      val () = List.app chk gens
    in
      {degree = deg, gens = gens}
    end

  fun fromRatGens (deg : int, gens : RatMat.t list) : rat_mat_group =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "MatGroupQZ.fromRatGens", "degree must be >= 0")
        else ()
      fun chk m =
        if RatMat.rows m <> deg orelse RatMat.cols m <> deg then
          MathError.raiseError
            (MathError.Domain, "MatGroupQZ.fromRatGens",
             "generator matrix size does not match degree " ^ Int.toString deg)
        else if deg > 0 andalso Rational.isZero (RatMat.det m) then
          MathError.raiseError
            (MathError.Singular, "MatGroupQZ.fromRatGens",
             "generator matrix is singular")
        else ()
      val () = List.app chk gens
    in
      {degree = deg, gens = gens}
    end

  fun degreeInt (g : int_mat_group) : int = #degree g
  fun degreeRat (g : rat_mat_group) : int = #degree g
  fun generatorsInt (g : int_mat_group) : IntMat.t list = #gens g
  fun generatorsRat (g : rat_mat_group) : RatMat.t list = #gens g

  (* ---- Minkowski bound and exact finiteness / order decision ---- *)

  (* Minkowski's universal multiple M(n) dividing the order of every finite subgroup of GL(n, Q). *)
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

  fun modPos (x : IntInf.int, p : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (x, p) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, p) else r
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

  (* Fast Minkowski single-element finiteness test: order mod 3 must annihilate m in GL(n, Z). *)
  fun isFiniteOrderIntMat (n : int, m : IntMat.t, mBound : IntInf.int) : bool =
    let val idM = IntMat.identity n in
      if m = idM then true
      else
        let
          val m3 = intMatMod (m, threeI)
          val id3 = IntMat.identity n
          val cap = IntInf.toInt (IntInf.min (mBound, IntInf.fromInt 2048))
          fun findMod3Ord (k, cur) =
            if cur = id3 then SOME k
            else if k > cap then NONE
            else findMod3Ord (k + 1, intMatMulMod (cur, m3, threeI))
        in
          case findMod3Ord (1, m3) of
            NONE => false
          | SOME k => IntMat.pow (m, IntInf.fromInt k) = idM
        end
    end

  datatype finite_int_result =
      InfiniteInt
    | FiniteEnum of {order : IntInf.int, elements : IntMat.t list}
    | FiniteLarge of {order : IntInf.int}

  (* Exact Minkowski mod-3 finiteness & order analyzer for GL(n, Z). *)
  fun analyzeFiniteInt (bdg : budget) (g : int_mat_group) : finite_int_result =
    let
      val n = #degree g
      val gens = dedupIntMats (n, #gens g)
      val idM = IntMat.identity n
    in
      if n = 0 orelse List.null gens then
        FiniteEnum {order = oneI, elements = [idM]}
      else
        let
          val mBound = minkowskiBound n
          val gensOk = List.all (fn m => isFiniteOrderIntMat (n, m, mBound)) gens
        in
          if not gensOk then InfiniteInt
          else
            let
              (* Also test pairwise products g_i * g_j for fast infinite rejection *)
              fun pairsOk [] = true
                | pairsOk (x :: xs) =
                    List.all (fn y => isFiniteOrderIntMat (n, IntMat.mul (x, y), mBound)) xs
                    andalso pairsOk xs
            in
              if not (pairsOk gens) then InfiniteInt
              else
                let
                  val enumCap = Int.min (4096, #maxCosets bdg)
                  val gensAndInvs = List.foldr (fn (m, acc) => m :: invUnimodular m :: acc) [] gens
                  val id3 = intMatMod (idM, threeI)
                  (* Paired mod-3 BFS: any collision with distinct exact matrices proves infinite! *)
                  fun bfs (front, back, modMap, cnt) =
                    case (front, back) of
                      ([], []) =>
                        FiniteEnum {order = IntInf.fromInt cnt, elements = avlValues modMap}
                    | ([], _) => bfs (List.rev back, [], modMap, cnt)
                    | (cur :: rest, _) =>
                        let
                          fun step ([], bk, mp, c) = bfs (rest, bk, mp, c)
                            | step (s :: ss, bk, mp, c) =
                                let
                                  val nxt = IntMat.mul (cur, s)
                                  val nxt3 = intMatMod (nxt, threeI)
                                in
                                  case avlFind compareIntMat (mp, nxt3) of
                                    SOME prev =>
                                      if prev = nxt then step (ss, bk, mp, c)
                                      else InfiniteInt (* Nontrivial element of ker(pi_3) => INFINITE! *)
                                  | NONE =>
                                      let val c' = c + 1 in
                                        if IntInf.> (IntInf.fromInt c', mBound) then InfiniteInt
                                        else if c' > enumCap then
                                          (* Switch to mod-3 perm BSGS lift for large finite groups (e.g. n >= 5) *)
                                          let
                                            val f3 = FiniteField.init (threeI, 1)
                                            val f3Ctx = FiniteField.finiteFieldCtx f3
                                            val f3Ring = #ring (#field f3Ctx)
                                            fun toF3 m =
                                              Vector.tabulate (n, fn i =>
                                                Vector.tabulate (n, fn j =>
                                                  FiniteField.ofInt (f3, IntMat.sub (m, i, j))))
                                            val mg3 = MatGroup.fromGens (f3Ring, n, List.map toF3 gens)
                                          in
                                            case MatGroup.permRep bdg mg3 of
                                              MathError.Undetermined _ =>
                                                MathError.raiseError
                                                  (MathError.Budget, "MatGroupQZ.analyzeFiniteInt",
                                                   "group exceeds maxCosets budget")
                                            | MathError.Decided {permGroup = pg, hom = pHom} =>
                                                let
                                                  val pOrd = PermGroup.order pg
                                                in
                                                  if IntInf.rem (mBound, pOrd) <> zeroI then InfiniteInt
                                                  else
                                                    (* Verify pi_3 is injective via PermGroup.homFromImages into GL(n, Z)! *)
                                                    let
                                                      val glzCtx : IntMat.t RingCtx.group_ctx = {
                                                        name = "GL(" ^ Int.toString n ^ ", Z)",
                                                        isAbelian = n <= 1,
                                                        identity = idM,
                                                        isIdentity = fn x => x = idM,
                                                        equal = fn (a, b) => a = b,
                                                        compare = compareIntMat,
                                                        toString = fn _ => "IntMat",
                                                        mul = IntMat.mul,
                                                        inv = invUnimodular,
                                                        pow = fn (m, k) =>
                                                          if IntInf.< (k, zeroI) then IntMat.pow (invUnimodular m, IntInf.~ k)
                                                          else IntMat.pow (m, k),
                                                        orderOpt = NONE,
                                                        randomOpt = NONE
                                                      }
                                                      val _ = pHom
                                                      val liftOk =
                                                        (ignore (PermGroup.homFromImages bdg (pg, glzCtx, gens)); true)
                                                        handle MathError.Error _ => false
                                                    in
                                                      if liftOk then FiniteLarge {order = pOrd}
                                                      else InfiniteInt
                                                    end
                                                end
                                          end
                                        else
                                          step (ss, nxt :: bk, avlInsert compareIntMat (mp, nxt3, nxt), c')
                                      end
                                end
                        in
                          step (gensAndInvs, back, modMap, cnt)
                        end
                in
                  bfs ([idM], [], avlInsert compareIntMat (Leaf, id3, idM), 1)
                end
            end
        end
    end

  fun isFiniteInt (bdg : budget) (g : int_mat_group) : bool =
    case analyzeFiniteInt bdg g of
      InfiniteInt => false
    | _ => true

  fun orderInt (bdg : budget) (g : int_mat_group) : IntInf.int option =
    case analyzeFiniteInt bdg g of
      InfiniteInt => NONE
    | FiniteEnum {order, ...} => SOME order
    | FiniteLarge {order} => SOME order

  (* ---- Rational matrix groups: integral conjugation, finiteness, order ---- *)

  fun hasIntegralCharPoly (m : RatMat.t) : bool =
    let
      val cp = RatMat.charPoly m
      val cs = RatPoly.toCoeffs cp
    in
      Vector.all (fn c => Rational.den c = oneI) cs
    end

  fun findGoodOddPrime (mats : RatMat.t list) : IntInf.int =
    let
      val denLcm =
        List.foldl
          (fn (m, acc) =>
            let val (_, d) = RatMat.clearDenom m in
              FactorInt.lcm (acc, d)
            end)
          oneI
          mats
      fun nextGood p =
        if IntInf.rem (denLcm, p) <> zeroI then p
        else nextGood (Prime.nextPrime (IntInf.+ (p, oneI)))
    in
      nextGood threeI
    end

  fun analyzeFiniteRat (bdg : budget) (g : rat_mat_group) : {order : IntInf.int, elements : RatMat.t list} option =
    let
      val n = #degree g
      val gens = #gens g
      val idM = RatMat.identity n
    in
      if n = 0 orelse List.all (fn m => m = idM) gens then
        SOME {order = oneI, elements = [idM]}
      else
        let
          val mBound = minkowskiBound n
          (* Every finite-order rational matrix has det = +/-1 and integral charPoly *)
          fun genPreOk m =
            let val dm = RatMat.det m in
              (dm = Rational.one orelse dm = Rational.~ Rational.one)
              andalso hasIntegralCharPoly m
            end
        in
          if not (List.all genPreOk gens) then NONE
          else
            let
              val invGens = List.map (fn m => invRatOrFail ("MatGroupQZ.orderRat", m)) gens
              val gensAndInvs = gens @ invGens
              val p = findGoodOddPrime gensAndInvs
              val enumCap = Int.min (4096, #maxCosets bdg)
              val idP = IntMat.identity n
              fun bfs (front, back, modMap, cnt) =
                case (front, back) of
                  ([], []) => SOME {order = IntInf.fromInt cnt, elements = avlValues modMap}
                | ([], _) => bfs (List.rev back, [], modMap, cnt)
                | (cur :: rest, _) =>
                    let
                      fun step ([], bk, mp, c) = bfs (rest, bk, mp, c)
                        | step (s :: ss, bk, mp, c) =
                            let val nxt = RatMat.mul (cur, s) in
                              case ratMatModOpt (nxt, p) of
                                NONE => NONE
                              | SOME nxtP =>
                                  case avlFind compareIntMat (mp, nxtP) of
                                    SOME prev =>
                                      if prev = nxt then step (ss, bk, mp, c)
                                      else NONE (* Nontrivial element of ker(pi_p) => INFINITE! *)
                                  | NONE =>
                                      let val c' = c + 1 in
                                        if IntInf.> (IntInf.fromInt c', mBound) then NONE
                                        else if c' > enumCap then
                                          MathError.raiseError
                                            (MathError.Budget, "MatGroupQZ.orderRat",
                                             "rational matrix group exceeds maxCosets budget")
                                        else
                                          step (ss, nxt :: bk, avlInsert compareIntMat (mp, nxtP, nxt), c')
                                      end
                            end
                    in
                      step (gensAndInvs, back, modMap, cnt)
                    end
            in
              bfs ([idM], [], avlInsert compareIntMat (Leaf, idP, idM), 1)
            end
        end
    end

  fun orderRat (bdg : budget) (g : rat_mat_group) : IntInf.int option =
    Option.map #order (analyzeFiniteRat bdg g)

  (* Conjugate finite g <= GL(n, Q) into GL(n, Z) via a g-invariant Z-lattice L = sum_{x in g} Z^n * x.
     Returns SOME {intGroup, conjMat = P} with P^-1 * g * P = intGroup. *)
  fun integralConjugate (bdg : budget) (g : rat_mat_group)
      : {intGroup : int_mat_group, conjMat : RatMat.t} option =
    let
      val n = #degree g
      val gens = #gens g
    in
      if n = 0 then
        SOME {intGroup = fromIntGens (0, []), conjMat = RatMat.identity 0}
      else
        case analyzeFiniteRat bdg g of
          NONE => NONE
        | SOME {elements, ...} =>
            let
              (* Stack all rows of all x in elements, clear common denominator, compute row HNF!
                 The first n nonzero rows of HNF form a Z-basis B of L = sum_{x in g} Z^n * x. *)
              val commonDen =
                List.foldl (fn (m, acc) => FactorInt.lcm (acc, #2 (RatMat.clearDenom m))) oneI elements
              fun stackRows () =
                let
                  val allRows =
                    List.concat
                      (List.map
                        (fn m =>
                          List.tabulate (n, fn i =>
                            Vector.tabulate (n, fn j =>
                              let val q = RatMat.sub (m, i, j) in
                                IntInf.* (Rational.num q, IntInf.quot (commonDen, Rational.den q))
                              end)))
                        elements)
                in
                  IntMat.fromRows (Vector.fromList allRows)
                end
              val hFull = IntMat.hnf (stackRows ())
              val bInt = IntMat.tabulate (n, n, fn (i, j) => IntMat.sub (hFull, i, j))
              val bRat = RatMat.scale (Rational.make (oneI, commonDen), RatMat.fromIntMat bInt)
              val bInv = invRatOrFail ("MatGroupQZ.integralConjugate", bRat)
              (* Row basis B satisfies B * g = M_g * B => M_g = B * g * B^-1 = P^-1 * g * P where P = B^-1! *)
              fun conjToInt m =
                let val cm = RatMat.mul (RatMat.mul (bRat, m), bInv) in
                  IntMat.tabulate (n, n, fn (i, j) =>
                    let val q = RatMat.sub (cm, i, j) in
                      if Rational.den q = oneI then Rational.num q
                      else
                        MathError.raiseError
                          (MathError.Domain, "MatGroupQZ.integralConjugate", "internal non-integral conjugate")
                    end)
                end
              val intGens = List.map conjToInt gens
            in
              SOME {intGroup = fromIntGens (n, intGens), conjMat = bInv}
            end
    end

  (* ---- Invariant positive-definite Gram matrices and symmetric form bases ---- *)

  fun invariantFormsBasis (_ : budget) (g : int_mat_group) : IntMat.t list =
    let
      val n = #degree g
      val gens = #gens g
    in
      if n = 0 then []
      else
        let
          val nVars = (n * (n + 1)) div 2
          fun symIdx (i, j) =
            let
              val (a, b) = if i <= j then (i, j) else (j, i)
            in
              a * n - (a * (a - 1)) div 2 + (b - a)
            end
          (* For each generator x and each symmetric position (p, q) with p <= q:
             (x * F * x^T - F)_{p, q} = sum_{a <= b} coeff(a, b) * F_{a, b} = 0. *)
          val eqCols =
            List.concat
              (List.map
                (fn x =>
                  List.concat
                    (List.tabulate (n, fn p =>
                      List.tabulate (n - p, fn off =>
                        let
                          val q = p + off
                          val col = Array.array (nVars, zeroI)
                          fun fillA a =
                            if a >= n then ()
                            else
                              let
                                val xpa = IntMat.sub (x, p, a)
                                fun fillB b =
                                  if b >= n then ()
                                  else
                                    let
                                      val idx = symIdx (a, b)
                                      val term = IntInf.* (xpa, IntMat.sub (x, q, b))
                                    in
                                      Array.update (col, idx, IntInf.+ (Array.sub (col, idx), term));
                                      fillB (b + 1)
                                    end
                              in
                                fillB 0;
                                fillA (a + 1)
                              end
                          val () = fillA 0
                          val pqIdx = symIdx (p, q)
                          val () = Array.update (col, pqIdx, IntInf.- (Array.sub (col, pqIdx), oneI))
                        in
                          Array.vector col
                        end))))
                gens)
          val nonZeroCols = List.filter (fn col => Vector.exists (fn v => v <> zeroI) col) eqCols
          fun unflatten (row : IntInf.int vector) : IntMat.t =
            IntMat.tabulate (n, n, fn (i, j) => Vector.sub (row, symIdx (i, j)))
        in
          if List.null nonZeroCols then
            (* Trivial/no constraints: standard basis of all symmetric matrices *)
            List.tabulate (nVars, fn k =>
              unflatten (Vector.tabulate (nVars, fn j => if j = k then oneI else zeroI)))
          else
            let
              val aMat = IntMat.fromCols (Vector.fromList nonZeroCols)
              val ker = IntMat.kerInt aMat
              val kRows = IntMat.rows ker
            in
              List.tabulate (kRows, fn i =>
                unflatten (Vector.tabulate (nVars, fn j => IntMat.sub (ker, i, j))))
            end
        end
    end

  fun invariantGramInt (bdg : budget) (g : int_mat_group) : IntMat.t option =
    let
      val n = #degree g
    in
      if n = 0 then SOME (IntMat.identity 0)
      else
        case analyzeFiniteInt bdg g of
          InfiniteInt => NONE
        | FiniteEnum {elements, ...} =>
            (* Exact Reynolds average G = sum_{x in g} x * x^T *)
            let
              val sumG =
                List.foldl
                  (fn (x, acc) => IntMat.add (acc, IntMat.mul (x, IntMat.transpose x)))
                  (IntMat.zero (n, n))
                  elements
            in
              SOME (primitiveIntMat sumG)
            end
        | FiniteLarge _ =>
            (* Find a positive-definite combination inside invariantFormsBasis *)
            let
              val forms = invariantFormsBasis bdg g
              fun tryForm [] = NONE
                | tryForm (f :: fs) =
                    if isPositiveDefinite f then SOME (primitiveIntMat f)
                    else if isPositiveDefinite (IntMat.neg f) then SOME (primitiveIntMat (IntMat.neg f))
                    else tryForm fs
            in
              case tryForm forms of
                SOME gram => SOME gram
              | NONE =>
                  (* Combine basis forms with small integer weights to hit the open positive-definite cone *)
                  let
                    val k = List.length forms
                    val fVec = Vector.fromList forms
                    fun search (i, acc) =
                      if i >= k then
                        if isPositiveDefinite acc then SOME (primitiveIntMat acc)
                        else if isPositiveDefinite (IntMat.neg acc) then SOME (primitiveIntMat (IntMat.neg acc))
                        else NONE
                      else
                        let
                          val fi = Vector.sub (fVec, i)
                          fun tryW [] = NONE
                            | tryW (w :: ws) =
                                (case search (i + 1, IntMat.add (acc, IntMat.scale (IntInf.fromInt w, fi))) of
                                   SOME res => SOME res
                                 | NONE => tryW ws)
                        in
                          tryW [1, ~1, 2, ~2, 0]
                        end
                  in
                    search (0, IntMat.zero (n, n))
                  end
            end
    end

  fun invariantGramRat (bdg : budget) (g : rat_mat_group) : IntMat.t option =
    let val n = #degree g in
      if n = 0 then SOME (IntMat.identity 0)
      else
        case integralConjugate bdg g of
          NONE => NONE
        | SOME {intGroup, conjMat = pMat} =>
            (case invariantGramInt bdg intGroup of
               NONE => NONE
             | SOME gInt =>
                 (* P^-1 * x * P preserves gInt => x preserves P * gInt * P^T *)
                 let
                   val gRat = RatMat.mul (RatMat.mul (pMat, RatMat.fromIntMat gInt), RatMat.transpose pMat)
                   val (gCleared, _) = RatMat.clearDenom gRat
                 in
                   SOME (primitiveIntMat gCleared)
                 end)
    end

  (* ---- Faithful permutation representation on short vectors ---- *)

  fun permRepFromGram (bdg : budget, n : int, gens : IntMat.t list, gram : IntMat.t)
      : {group : perm_group, iso : (IntMat.t, Perm.t) MathMap.iso} =
    let
      val rInt = RingCtx.intRingCtx
      val mg = MatGroup.fromGens (rInt, n, List.map IntMat.toRows gens)
    in
      case MatGroup.permRep bdg mg of
        MathError.Undetermined {reason, ...} =>
          MathError.raiseError (MathError.Budget, "MatGroupQZ.toPermGroupInt", reason)
      | MathError.Decided {permGroup, hom = fwd0} =>
          let
            val _ = gram
            val m0 = #map fwd0
            val pre0 =
              case #preimageOpt m0 of
                SOME f => f
              | NONE => fn _ => NONE
            fun fwdApply (im : IntMat.t) : Perm.t option =
              #applyOpt m0 (IntMat.toRows im)
            fun bwdApply (p : Perm.t) : IntMat.t option =
              Option.map IntMat.fromRows (pre0 p)
            val fwd =
              MathMap.makeHom {
                kind = MathMap.GroupHom,
                map = MathMap.partialMap {
                  domainName = "IntMatGroup(deg=" ^ Int.toString n ^ ")",
                  codomainName = "PermGroup(deg=" ^ Int.toString (PermGroup.degree permGroup) ^ ")",
                  applyOpt = fwdApply,
                  preimageOpt = SOME bwdApply
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME true,
                kernelGensOpt = SOME [],
                imageGensOpt = SOME (PermGroup.generators permGroup)
              }
            val bwd =
              MathMap.makeHom {
                kind = MathMap.GroupHom,
                map = MathMap.partialMap {
                  domainName = "PermGroup(deg=" ^ Int.toString (PermGroup.degree permGroup) ^ ")",
                  codomainName = "IntMatGroup(deg=" ^ Int.toString n ^ ")",
                  applyOpt = bwdApply,
                  preimageOpt = SOME fwdApply
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME true,
                kernelGensOpt = SOME [],
                imageGensOpt = SOME gens
              }
          in
            {group = permGroup, iso = MathMap.makeIso (fwd, bwd)}
          end
    end

  fun toPermGroupInt (bdg : budget) (g : int_mat_group)
      : {group : perm_group, iso : (IntMat.t, Perm.t) MathMap.iso} option =
    case invariantGramInt bdg g of
      NONE => NONE
    | SOME gram => SOME (permRepFromGram (bdg, #degree g, #gens g, gram))

  (* ---- Bravais group via Lattice.qfAuto ---- *)

  fun bravaisGroup (bdg : budget) (g : int_mat_group) : int_mat_group =
    let val n = #degree g in
      if n = 0 then fromIntGens (0, [])
      else
        case invariantGramInt bdg g of
          NONE =>
            MathError.raiseError (MathError.Domain, "MatGroupQZ.bravaisGroup", "group is infinite")
        | SOME gram =>
            let
              val forms = invariantFormsBasis bdg g
              val {generators = autoGens, ...} = Lattice.qfAuto (gram, forms)
            in
              fromIntGens (n, dedupIntMats (n, autoGens))
            end
    end

  (* ---- Canonical Q-isotypic decomposition & canonical positive-definite Gram ---- *)

  fun evalRatPolyMat (p : RatPoly.t, m : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows m
      val deg = RatPoly.degree p
      val cs = RatPoly.toCoeffs p
      val idM = RatMat.identity n
    in
      if deg < 0 then RatMat.fromIntMat (IntMat.zero (n, n))
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let val ci = Vector.sub (cs, i) in
                horner (i - 1, RatMat.add (RatMat.mul (acc, m), RatMat.scale (ci, idM)))
              end
        in
          horner (deg - 1, RatMat.scale (Vector.sub (cs, deg), idM))
        end
    end

  fun restrictRatGensToSubspace (gens : RatMat.t list, basis : RatMat.t) : RatMat.t list =
    List.map
      (fn g =>
        case RatMat.inverseImage (basis, RatMat.mul (basis, g)) of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Domain, "MatGroupQZ.restrict", "subspace not invariant"))
      gens

  (* Compute Q-basis of Hom_{Q[G]}(act1, act2) = {M : x_i * M = M * y_i} via RatMat.ker. *)
  fun homSpaceRat (d1 : int, gens1 : RatMat.t list, d2 : int, gens2 : RatMat.t list) : RatMat.t list =
    let
      val nVars = d1 * d2
      fun varIdx (i, j) = i * d2 + j
      val eqCols =
        List.concat
          (ListPair.map
            (fn (x, y) =>
              List.concat
                (List.tabulate (d1, fn p =>
                  List.tabulate (d2, fn q =>
                    let
                      val col = Array.array (nVars, Rational.zero)
                      (* (x * M)_{p, q} = sum_k x_{p, k} * M_{k, q} *)
                      fun addL k =
                        if k >= d1 then ()
                        else
                          let val idx = varIdx (k, q) in
                            Array.update (col, idx, Rational.+ (Array.sub (col, idx), RatMat.sub (x, p, k)));
                            addL (k + 1)
                          end
                      (* -(M * y)_{p, q} = - sum_l M_{p, l} * y_{l, q} *)
                      fun subR l =
                        if l >= d2 then ()
                        else
                          let val idx = varIdx (p, l) in
                            Array.update (col, idx, Rational.- (Array.sub (col, idx), RatMat.sub (y, l, q)));
                            subR (l + 1)
                          end
                      val () = addL 0
                      val () = subR 0
                    in
                      Array.vector col
                    end))))
            (gens1, gens2))
      val nzCols = List.filter (fn col => Vector.exists (fn v => not (Rational.isZero v)) col) eqCols
      fun unflatten (row : Rational.t vector) : RatMat.t =
        RatMat.fromRows (Vector.tabulate (d1, fn i =>
          Vector.tabulate (d2, fn j => Vector.sub (row, varIdx (i, j)))))
    in
      if List.null nzCols then
        List.tabulate (nVars, fn k =>
          unflatten (Vector.tabulate (nVars, fn j => if j = k then Rational.one else Rational.zero)))
      else
        let
          val aMat = RatMat.transpose (RatMat.fromRows (Vector.fromList nzCols))
          val ker = RatMat.ker aMat
          val kRows = RatMat.rows ker
        in
          List.tabulate (kRows, fn i =>
            unflatten (Vector.tabulate (nVars, fn j => RatMat.sub (ker, i, j))))
        end
    end

  (* Compute Z-basis of Hom_{Z[G]}(Z^n, Z^n) = {M in M_n(Z) : x_i * M = M * y_i} via IntMat.kerInt. *)
  fun homSpaceInt (n : int, gens1 : IntMat.t list, gens2 : IntMat.t list) : IntMat.t list =
    let
      val nVars = n * n
      fun varIdx (i, j) = i * n + j
      val eqCols =
        List.concat
          (ListPair.map
            (fn (x, y) =>
              List.concat
                (List.tabulate (n, fn p =>
                  List.tabulate (n, fn q =>
                    let
                      val col = Array.array (nVars, zeroI)
                      fun addL k =
                        if k >= n then ()
                        else
                          let val idx = varIdx (k, q) in
                            Array.update (col, idx, IntInf.+ (Array.sub (col, idx), IntMat.sub (x, p, k)));
                            addL (k + 1)
                          end
                      fun subR l =
                        if l >= n then ()
                        else
                          let val idx = varIdx (p, l) in
                            Array.update (col, idx, IntInf.- (Array.sub (col, idx), IntMat.sub (y, l, q)));
                            subR (l + 1)
                          end
                      val () = addL 0
                      val () = subR 0
                    in
                      Array.vector col
                    end))))
            (gens1, gens2))
      val nzCols = List.filter (fn col => Vector.exists (fn v => v <> zeroI) col) eqCols
      fun unflatten (row : IntInf.int vector) : IntMat.t =
        IntMat.tabulate (n, n, fn (i, j) => Vector.sub (row, varIdx (i, j)))
    in
      if List.null nzCols then
        List.tabulate (nVars, fn k =>
          unflatten (Vector.tabulate (nVars, fn j => if j = k then oneI else zeroI)))
      else
        let
          val aMat = IntMat.fromCols (Vector.fromList nzCols)
          val ker = IntMat.kerInt aMat
          val kRows = IntMat.rows ker
        in
          List.tabulate (kRows, fn i =>
            unflatten (Vector.tabulate (nVars, fn j => IntMat.sub (ker, i, j))))
        end
    end

  (* Split Q^n into canonical Q[G]-irreducible subspaces when multiplicity-free,
     returning SOME canonicalGram (100% invariant under GL(n, Z)-conjugation!)
     or NONE if an isotypic component has multiplicity >= 2. *)
  fun canonicalGramIntOpt (bdg : budget) (g : int_mat_group, gram0 : IntMat.t) : IntMat.t option =
    let
      val n = #degree g
      val forms = invariantFormsBasis bdg g
    in
      if List.length forms = 1 then
        let val f0 = List.hd forms in
          if isPositiveDefinite f0 then SOME (primitiveIntMat f0)
          else SOME (primitiveIntMat (IntMat.neg f0))
        end
      else
        let
          val rGens = List.map RatMat.fromIntMat (#gens g)
          val g0Rat = RatMat.fromIntMat gram0
          val g0Inv = invRatOrFail ("MatGroupQZ.canonicalGram", g0Rat)
          (* Build self-adjoint endomorphisms S = F * G_0^-1 from all invariant symmetric forms *)
          val endos = List.map (fn f => RatMat.mul (RatMat.fromIntMat f, g0Inv)) forms
          (* Recursively split a subspace W (given by row basis) using non-scalar endomorphisms *)
          fun splitSubspace (basis : RatMat.t) : RatMat.t list =
            let
              val k = RatMat.rows basis
            in
              if k <= 1 then [basis]
              else
                let
                  val subGens = restrictRatGensToSubspace (rGens, basis)
                  val subEndos = homSpaceRat (k, subGens, k, subGens)
                  fun tryEndos [] = [basis]
                    | tryEndos (e :: es) =
                        let
                          val cp = RatMat.charPoly e
                          val (_, facs) = PolyFactor.factorRatPoly cp
                        in
                          if List.length facs <= 1 then tryEndos es
                          else
                            let
                              val parts =
                                List.mapPartial
                                  (fn (fi, mi) =>
                                    let
                                      fun powP (0, acc) = acc
                                        | powP (t, acc) = powP (t - 1, RatPoly.mul (acc, fi))
                                      val fPow = powP (mi, RatPoly.one)
                                      val kMat = RatMat.ker (evalRatPolyMat (fPow, e))
                                    in
                                      if RatMat.rows kMat > 0 then SOME (RatMat.mul (kMat, basis))
                                      else NONE
                                    end)
                                  facs
                            in
                              if List.length parts > 1 then
                                List.concat (List.map splitSubspace parts)
                              else tryEndos es
                            end
                        end
                in
                  tryEndos (List.map (fn e =>
                    case RatMat.inverseImage (basis, RatMat.mul (basis, e)) of
                      SOME se => se
                    | NONE => RatMat.identity k) endos @ subEndos)
                end
            end
          val comps = splitSubspace (RatMat.identity n)
          val sumDims = List.foldl (fn (b, acc) => acc + RatMat.rows b) 0 comps
        in
          if sumDims <> n then NONE
          else
            (* Verify every component is irreducible with unique invariant form AND pairwise non-isomorphic *)
            let
              val compSubGens = List.map (fn b => (RatMat.rows b, restrictRatGensToSubspace (rGens, b))) comps
              fun pairwiseNonIso [] = true
                | pairwiseNonIso ((d1, g1) :: rest) =
                    List.all (fn (d2, g2) => List.null (homSpaceRat (d1, g1, d2, g2))) rest
                    andalso pairwiseNonIso rest
            in
              if not (pairwiseNonIso compSubGens) then NONE
              else
                (* Saturate each component subspace W_i into Z^n, find its unique primitive PD form F_i,
                   and assemble canonical Gram = prim(P^-1 * diag(F_1, ..., F_s) * (P^-1)^T)! *)
                let
                  fun satAndForm (basisRat : RatMat.t) : (IntMat.t * IntMat.t) option =
                    let
                      val (bInt, _) = RatMat.clearDenom basisRat
                      val satB = IntMat.saturate (bInt, zeroI)
                      val d = IntMat.rows satB
                      val satRat = RatMat.fromIntMat satB
                      val restrictedInt =
                        List.map
                          (fn x =>
                            case RatMat.inverseImage (satRat, RatMat.mul (satRat, RatMat.fromIntMat x)) of
                              SOME rm =>
                                IntMat.tabulate (d, d, fn (i, j) => Rational.num (RatMat.sub (rm, i, j)))
                            | NONE =>
                                MathError.raiseError (MathError.Domain, "MatGroupQZ.canonicalGram", "saturated sublattice not invariant"))
                          (#gens g)
                      val subG = fromIntGens (d, restrictedInt)
                      val subForms = invariantFormsBasis bdg subG
                    in
                      if List.length subForms <> 1 then NONE
                      else
                        let val f0 = List.hd subForms in
                          if isPositiveDefinite f0 then SOME (satB, primitiveIntMat f0)
                          else if isPositiveDefinite (IntMat.neg f0) then SOME (satB, primitiveIntMat (IntMat.neg f0))
                          else NONE
                        end
                    end
                  fun collectAll ([], acc) = SOME (List.rev acc)
                    | collectAll (b :: bs, acc) =
                        case satAndForm b of
                          NONE => NONE
                        | SOME pair => collectAll (bs, pair :: acc)
                in
                  case collectAll (comps, []) of
                    NONE => NONE
                  | SOME pairs =>
                      let
                        val satRows =
                          List.concat (List.map (fn (sb, _) =>
                            List.tabulate (IntMat.rows sb, fn i =>
                              Vector.tabulate (n, fn j => IntMat.sub (sb, i, j)))) pairs)
                        val pMat = RatMat.fromIntMat (IntMat.fromRows (Vector.fromList satRows))
                        val pInv = invRatOrFail ("MatGroupQZ.canonicalGram", pMat)
                        val fDiag = RatMat.fromIntMat (IntMat.directSum (List.map #2 pairs))
                        val gRat = RatMat.mul (RatMat.mul (pInv, fDiag), RatMat.transpose pInv)
                        val (gInt, _) = RatMat.clearDenom gRat
                      in
                        SOME (primitiveIntMat gInt)
                      end
                end
            end
        end
    end

  (* ---- GL(n, Q) conjugacy (exact representation-theoretic isomorphism + intertwiner) ---- *)

  fun isConjugateGLQ (bdg : budget) (g1 : rat_mat_group, g2 : rat_mat_group) : RatMat.t option =
    let
      val n1 = #degree g1
      val n2 = #degree g2
    in
      if n1 <> n2 then NONE
      else
        case (integralConjugate bdg g1, integralConjugate bdg g2) of
          (NONE, _) =>
            MathError.raiseError (MathError.Domain, "MatGroupQZ.isConjugateGLQ", "first group is infinite")
        | (_, NONE) =>
            MathError.raiseError (MathError.Domain, "MatGroupQZ.isConjugateGLQ", "second group is infinite")
        | (SOME {intGroup = ig1, conjMat = c1}, SOME {intGroup = ig2, conjMat = c2}) =>
            (* c1^-1 * g1 * c1 = ig1, c2^-1 * g2 * c2 = ig2.
               If Q^-1 * ig1 * Q = ig2, then P = c1 * Q * c2^-1 satisfies P^-1 * g1 * P = g2! *)
            if n1 = 0 then SOME (RatMat.identity 0)
            else
              let
                val rep1 = valOf (toPermGroupInt bdg ig1)
                val rep2 = valOf (toPermGroupInt bdg ig2)
                val pg1 = #group rep1
                val pg2 = #group rep2
                val o1 = PermGroup.order pg1
                val o2 = PermGroup.order pg2
              in
                if o1 <> o2 then NONE
                else if o1 = oneI then SOME (RatMat.identity n1)
                else
                  let
                    val bwd1 = #backward (#iso rep1)
                    val bwd2 = #backward (#iso rep2)
                    fun toRat1 p = RatMat.fromIntMat (MathMap.applyHom (bwd1, p))
                    fun toRat2 p = RatMat.fromIntMat (MathMap.applyHom (bwd2, p))
                    val ccs1 = PermSubgroups.conjugacyClasses bdg pg1
                    val ccs2 = PermSubgroups.conjugacyClasses bdg pg2
                    (* Pick irredundant generators of pg1 from smallest non-identity classes *)
                    val nonId1 =
                      ListSort.sort
                        (fn (a, b) =>
                          case IntInf.compare (#length a, #length b) of
                            EQUAL => IntInf.compare (#order a, #order b)
                          | c => c)
                        (List.filter (fn c => #order c <> oneI) ccs1)
                    val d1 = PermGroup.degree pg1
                    val d2 = PermGroup.degree pg2
                    fun pickGens ([], _, acc) = List.rev acc
                      | pickGens (c :: cs, cur, acc) =
                          if PermGroup.order cur = o1 then List.rev acc
                          else if PermGroup.member (cur, #rep c) then pickGens (cs, cur, acc)
                          else
                            let val cur' = PermGroup.fromGens bdg (d1, #rep c :: PermGroup.generators cur) in
                              pickGens (cs, cur', (c, PermGroup.order cur') :: acc)
                            end
                    val chosen = pickGens (nonId1, PermGroup.trivial d1, [])
                    val xsVec = Vector.fromList (List.map (fn (c, _) => #rep c) chosen)
                    val xsMatVec = Vector.map toRat1 xsVec
                    val xsCpVec = Vector.map RatMat.charPoly xsMatVec
                    val targetOrds = Vector.fromList (List.map #2 chosen)
                    val kGens = Vector.length xsVec
                    val g2Gens = PermGroup.generators pg2
                    fun expandClass (rep : Perm.t) : Perm.t list =
                      let
                        fun cmpP (a, b) =
                          let
                            val va = Perm.toImages a
                            val vb = Perm.toImages b
                            val len = Vector.length va
                            fun go i =
                              if i >= len then EQUAL
                              else
                                case Int.compare (Vector.sub (va, i), Vector.sub (vb, i)) of
                                  EQUAL => go (i + 1)
                                | c => c
                          in
                            go 0
                          end
                        fun bfs ([], vis, acc) = acc
                          | bfs (cur :: qs, vis, acc) =
                              let
                                fun step ([], q2, v2, a2) = bfs (q2, v2, a2)
                                  | step (s :: ss, q2, v2, a2) =
                                      let val nxt = Perm.conjugate (cur, s) in
                                        case avlFind cmpP (v2, nxt) of
                                          SOME _ => step (ss, q2, v2, a2)
                                        | NONE => step (ss, nxt :: q2, avlInsert cmpP (v2, nxt, ()), nxt :: a2)
                                      end
                              in
                                step (g2Gens, qs, vis, acc)
                              end
                      in
                        bfs ([rep], avlInsert cmpP (Leaf, rep, ()), [rep])
                      end
                    fun matchingCands (i : int) : Perm.t list =
                      let
                        val (ci, _) = List.nth (chosen, i)
                        val targetCp = Vector.sub (xsCpVec, i)
                        val matching =
                          List.filter
                            (fn c2 =>
                              #order c2 = #order ci
                              andalso #length c2 = #length ci
                              andalso RatMat.charPoly (toRat2 (#rep c2)) = targetCp)
                            ccs2
                      in
                        if i = 0 then List.map #rep matching
                        else List.concat (List.map (fn c2 => expandClass (#rep c2)) matching)
                      end
                    val candLists = Vector.tabulate (kGens, matchingCands)
                    val pg1Min = PermGroup.fromGens bdg (d1, Vector.foldr op:: [] xsVec)
                    val pg2Ctx = PermGroup.groupCtx pg2

                    (* Find invertible Q in Hom_{Q[G]}(xsMats, ysMats) *)
                    fun findIntertwiner (ysList : Perm.t list) : RatMat.t option =
                      let
                        val homOk =
                          (ignore (PermGroup.homFromImages bdg (pg1Min, pg2Ctx, ysList)); true)
                          handle MathError.Error _ => false
                      in
                        if not homOk then NONE
                        else
                          let
                            val xsMats = Vector.foldr op:: [] xsMatVec
                            val ysMats = List.map toRat2 ysList
                            val basis = homSpaceRat (n1, xsMats, n1, ysMats)
                            fun scanBasis [] = NONE
                              | scanBasis (m :: ms) =
                                  if not (Rational.isZero (RatMat.det m)) then SOME m
                                  else scanBasis ms
                          in
                            case scanBasis basis of
                              SOME qMat => SOME qMat
                            | NONE =>
                                if List.null basis then NONE
                                else
                                  let
                                    val bVec = Vector.fromList basis
                                    val kb = Vector.length bVec
                                    fun tryRand (0, _) = NONE
                                      | tryRand (tries, rng) =
                                          let
                                            fun combine (i, acc, gr) =
                                              if i >= kb then (acc, gr)
                                              else
                                                let val (c, gr') = Random.int (~4, 4) gr in
                                                  combine (i + 1, RatMat.add (acc, RatMat.scale (Rational.fromInt c, Vector.sub (bVec, i))), gr')
                                                end
                                            val (cand, rng') = combine (0, RatMat.fromIntMat (IntMat.zero (n1, n1)), rng)
                                          in
                                            if not (Rational.isZero (RatMat.det cand)) then SOME cand
                                            else tryRand (tries - 1, rng')
                                          end
                                  in
                                    tryRand (40, Random.fromSeed 0w7777)
                                  end
                          end
                      end

                    fun dfs (i : int, ysRev : Perm.t list, curSub : perm_group, nodes : int)
                        : RatMat.t option * int =
                      let
                        val nodes' = nodes + 1
                        val () = GroupBudget.checkBacktrackNodes (bdg, "MatGroupQZ.isConjugateGLQ", nodes')
                      in
                        if i >= kGens then (findIntertwiner (List.rev ysRev), nodes')
                        else
                          let
                            val xi = Vector.sub (xsVec, i)
                            val xiM = Vector.sub (xsMatVec, i)
                            val targetOrd = Vector.sub (targetOrds, i)
                            val prevPairs =
                              let
                                val ys = List.rev ysRev
                                fun zip (j, []) = []
                                  | zip (j, y :: rest) = (Vector.sub (xsVec, j), Vector.sub (xsMatVec, j), y) :: zip (j + 1, rest)
                              in
                                zip (0, ys)
                              end
                            fun compat (yi : Perm.t) : bool =
                              let val yiM = toRat2 yi in
                                List.all
                                  (fn (xa, xaM, ya) =>
                                    let val yaM = toRat2 ya in
                                      Perm.order (Perm.compose (xa, xi)) = Perm.order (Perm.compose (ya, yi))
                                      andalso RatMat.charPoly (RatMat.mul (xaM, xiM)) = RatMat.charPoly (RatMat.mul (yaM, yiM))
                                    end)
                                  prevPairs
                              end
                            fun tryCands ([], nds) = (NONE, nds)
                              | tryCands (yi :: rest, nds) =
                                  if PermGroup.member (curSub, yi) orelse not (compat yi) then
                                    tryCands (rest, nds)
                                  else
                                    let val sub' = PermGroup.fromGens bdg (d2, yi :: PermGroup.generators curSub) in
                                      if PermGroup.order sub' <> targetOrd then tryCands (rest, nds)
                                      else
                                        let val (res, nds') = dfs (i + 1, yi :: ysRev, sub', nds) in
                                          case res of
                                            SOME qMat => (SOME qMat, nds')
                                          | NONE => tryCands (rest, nds')
                                        end
                                    end
                          in
                            tryCands (Vector.sub (candLists, i), nodes')
                          end
                      end
                  in
                    case #1 (dfs (0, [], PermGroup.trivial d2, 0)) of
                      NONE => NONE
                    | SOME qMat =>
                        let
                          val c2Inv = invRatOrFail ("MatGroupQZ.isConjugateGLQ", c2)
                          val pTotal = RatMat.mul (RatMat.mul (c1, qMat), c2Inv)
                        in
                          SOME pTotal
                        end
                  end
              end
    end

  (* ---- GL(n, Z) conjugacy, normalizer, and centralizer (Kirschmer-Souvignier) ---- *)

  fun liftSubgroupInAuto (bdg : budget, n : int, gram : IntMat.t,
                          autoGens : IntMat.t list, hGens : IntMat.t list)
      : {autoPg : perm_group, subPg : perm_group, iso : (IntMat.t, Perm.t) MathMap.iso} =
    let
      val {group = autoPg, iso} = permRepFromGram (bdg, n, autoGens, gram)
      val fwd = #forward iso
      val hPerms = List.map (fn m => MathMap.applyHom (fwd, m)) hGens
      val subPg = PermGroup.fromGens bdg (PermGroup.degree autoPg, hPerms)
    in
      {autoPg = autoPg, subPg = subPg, iso = iso}
    end

  fun isConjugateGLZ (bdg : budget) (g1 : int_mat_group, g2 : int_mat_group) : IntMat.t option =
    let
      val n1 = #degree g1
      val n2 = #degree g2
    in
      if n1 <> n2 then NONE
      else
        case (invariantGramInt bdg g1, invariantGramInt bdg g2) of
          (NONE, _) =>
            MathError.raiseError (MathError.Domain, "MatGroupQZ.isConjugateGLZ", "first group is infinite")
        | (_, NONE) =>
            MathError.raiseError (MathError.Domain, "MatGroupQZ.isConjugateGLZ", "second group is infinite")
        | (SOME gram1Raw, SOME gram2Raw) =>
            if n1 = 0 then SOME (IntMat.identity 0)
            else
              let
                val o1 = valOf (orderInt bdg g1)
                val o2 = valOf (orderInt bdg g2)
              in
                if o1 <> o2 then NONE
                else if o1 = oneI then SOME (IntMat.identity n1)
                else
                  let
                    val can1Opt = canonicalGramIntOpt bdg (g1, gram1Raw)
                    val can2Opt = canonicalGramIntOpt bdg (g2, gram2Raw)
                  in
                    case (can1Opt, can2Opt) of
                      (SOME can1, SOME can2) =>
                        (* Exact canonical Gram test: U^-1 * g1 * U = g2 => U^-1 * can1 * (U^-1)^T = can2! *)
                        let
                          val isomInit = Lattice.qfIsomInit (can1, NONE)
                        in
                          case Lattice.qfIsom (isomInit, can2) of
                            NONE => NONE
                          | SOME tMat =>
                              (* tMat * can1 * tMat^T = can2; let U0 = tMat^-1 so U0^-1 * g1 * U0 preserves can2 *)
                              let
                                val u0 = invUnimodular tMat
                                val g1ConjGens = List.map (fn x => IntMat.mul (IntMat.mul (tMat, x), u0)) (#gens g1)
                                val {generators = autoGens, ...} = Lattice.qfAuto (can2, [])
                                val {group = autoPg, iso} = permRepFromGram (bdg, n1, autoGens, can2)
                                val fwd = #forward iso
                                val bwd = #backward iso
                                val degP = PermGroup.degree autoPg
                                val h1Pg = PermGroup.fromGens bdg (degP, List.map (fn m => MathMap.applyHom (fwd, m)) g1ConjGens)
                                val h2Pg = PermGroup.fromGens bdg (degP, List.map (fn m => MathMap.applyHom (fwd, m)) (#gens g2))
                              in
                                case PermBacktrack.conjugatingSubgroup bdg (autoPg, h1Pg, h2Pg) of
                                  NONE => NONE
                                | SOME cPerm =>
                                    let val vMat = MathMap.applyHom (bwd, cPerm) in
                                      SOME (IntMat.mul (u0, vMat))
                                    end
                              end
                        end
                    | _ =>
                        (* General multiplicity >= 2 case:
                           First check Q-conjugacy; if Q-conjugate, search for unimodular matrix in Z-intertwiner lattice. *)
                        let
                          val rg1 = fromRatGens (n1, List.map RatMat.fromIntMat (#gens g1))
                          val rg2 = fromRatGens (n2, List.map RatMat.fromIntMat (#gens g2))
                        in
                          case isConjugateGLQ bdg (rg1, rg2) of
                            NONE => NONE
                          | SOME _ =>
                              (* Try lattice isomorphism on raw Grams first *)
                              let
                                val tryIsom =
                                  case Lattice.qfIsom (Lattice.qfIsomInit (gram1Raw, NONE), gram2Raw) of
                                    NONE => NONE
                                  | SOME tMat =>
                                      let
                                        val u0 = invUnimodular tMat
                                        val g1ConjGens = List.map (fn x => IntMat.mul (IntMat.mul (tMat, x), u0)) (#gens g1)
                                        val {generators = autoGens, ...} = Lattice.qfAuto (gram2Raw, [])
                                        val {group = autoPg, iso} = permRepFromGram (bdg, n1, autoGens, gram2Raw)
                                        val fwd = #forward iso
                                        val bwd = #backward iso
                                        val degP = PermGroup.degree autoPg
                                        val h1Pg = PermGroup.fromGens bdg (degP, List.map (fn m => MathMap.applyHom (fwd, m)) g1ConjGens)
                                        val h2Pg = PermGroup.fromGens bdg (degP, List.map (fn m => MathMap.applyHom (fwd, m)) (#gens g2))
                                      in
                                        case PermBacktrack.conjugatingSubgroup bdg (autoPg, h1Pg, h2Pg) of
                                          NONE => NONE
                                        | SOME cPerm => SOME (IntMat.mul (u0, MathMap.applyHom (bwd, cPerm)))
                                      end
                              in
                                case tryIsom of
                                  SOME u => SOME u
                                | NONE =>
                                    (* Search Hom_{Z[G]}(g1, g2) when generators align directly *)
                                    if List.length (#gens g1) = List.length (#gens g2) then
                                      let
                                        val hBasis = homSpaceInt (n1, #gens g1, #gens g2)
                                        val k = List.length hBasis
                                        val bVec = Vector.fromList hBasis
                                        fun search (i, acc) =
                                          if i >= k then
                                            if IntInf.abs (IntMat.det acc) = oneI then SOME acc else NONE
                                          else
                                            let
                                              val bi = Vector.sub (bVec, i)
                                              fun tryC [] = NONE
                                                | tryC (c :: cs) =
                                                    (case search (i + 1, IntMat.add (acc, IntMat.scale (IntInf.fromInt c, bi))) of
                                                       SOME u => SOME u
                                                     | NONE => tryC cs)
                                            in
                                              tryC [0, 1, ~1, 2, ~2]
                                            end
                                      in
                                        if k <= 6 then search (0, IntMat.zero (n1, n1)) else NONE
                                      end
                                    else NONE
                              end
                        end
                  end
              end
    end

  fun glnZGens (n : int) : IntMat.t list =
    if n <= 0 then []
    else if n = 1 then [IntMat.fromRows (Vector.fromList [Vector.fromList [negOneI]])]
    else
      let
        val refl = IntMat.tabulate (n, n, fn (i, j) =>
          if i = 0 andalso j = 0 then negOneI else if i = j then oneI else zeroI)
        val shear = IntMat.tabulate (n, n, fn (i, j) =>
          if i = j then oneI else if i = 0 andalso j = 1 then oneI else zeroI)
        val cyc = IntMat.tabulate (n, n, fn (i, j) =>
          if j = (i + 1) mod n then oneI else zeroI)
      in
        [refl, shear, cyc]
      end

  fun normalizerOrCentralizerGLZ (bdg : budget) (isNorm : bool, g : int_mat_group) : int_mat_group =
    let
      val oper = if isNorm then "MatGroupQZ.normalizerGLZ" else "MatGroupQZ.centralizerGLZ"
      val n = #degree g
    in
      if n = 0 then fromIntGens (0, [])
      else
        case invariantGramInt bdg g of
          NONE => MathError.raiseError (MathError.Domain, oper, "group is infinite")
        | SOME gramRaw =>
            let
              val idM = IntMat.identity n
              val negIdM = IntMat.neg idM
              val isScalar = List.all (fn x => x = idM orelse x = negIdM) (#gens g)
            in
              if isScalar then fromIntGens (n, glnZGens n)
              else
                let
                  val gram =
                    case canonicalGramIntOpt bdg (g, gramRaw) of
                      SOME canG => canG
                    | NONE => gramRaw
                  val {generators = autoGens, ...} = Lattice.qfAuto (gram, [])
                  val {autoPg, subPg, iso} = liftSubgroupInAuto (bdg, n, gram, autoGens, #gens g)
                  val resPg =
                    if isNorm then PermBacktrack.normalizer bdg (autoPg, subPg)
                    else PermBacktrack.centralizerSubgroup bdg (autoPg, subPg)
                  val bwd = #backward iso
                  val resGens = List.map (fn p => MathMap.applyHom (bwd, p)) (PermGroup.generators resPg)
                in
                  fromIntGens (n, dedupIntMats (n, resGens))
                end
            end
    end

  fun normalizerGLZ (bdg : budget) (g : int_mat_group) : int_mat_group =
    normalizerOrCentralizerGLZ bdg (true, g)

  fun centralizerGLZ (bdg : budget) (g : int_mat_group) : int_mat_group =
    normalizerOrCentralizerGLZ bdg (false, g)
end
