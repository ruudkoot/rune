(* Matrix groups over arbitrary rings (`H66`) following Rune's global Magma/GAP
   row-vector right-action convention (`v |-> v * g`, 0-based matrix indexing).

   Provides validated invertible generator storage over any `RingCtx.ring_ctx`,
   classical matrix group constructors (`GL`, `SL`, `Sp`, `GO`, `SO`, `Omega`,
   `GU`, `SU`) over finite fields, row-vector orbit actions, faithful
   permutation representations, composite products, subspace restriction, and
   homomorphisms. Zero mutable `ref` caches.

   Implements: MAT_GROUP where type perm_group = PermGroup.t *)
structure MatGroup :> MAT_GROUP where type perm_group = PermGroup.t =
struct
  type budget = GroupBudget.t
  type perm_group = PermGroup.t

  type 'a t = {
    ring : 'a RingCtx.ring_ctx,
    degree : int,
    gens : 'a MatCtx.mat list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Polymorphic persistent AVL map parameterized by runtime comparator ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun height Leaf = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        mkNode (lk, lv, ll, mkNode (k, v, lr, r))
    | rotRight t = t

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        mkNode (rk, rv, mkNode (k, v, l, rl), rr)
    | rotLeft t = t

  fun balance (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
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

  fun avlFind (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, key : 'k) : 'v option =
    case t of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsert (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case t of
      Leaf => Node (1, key, value, Leaf, Leaf)
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => mkNode (k, value, l, r)
        | LESS => balance (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => balance (k, v, l, avlInsert cmp (r, key, value))

  (* ---- Matrix and vector arithmetic over arbitrary RingCtx.ring_ctx ---- *)

  fun zeroVec (r : 'a RingCtx.ring_ctx) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun unitVec (r : 'a RingCtx.ring_ctx) (n : int, idx : int) : 'a vector =
    Vector.tabulate (n, fn i => if i = idx then #one r else #zero r)

  fun zeroMat (r : 'a RingCtx.ring_ctx) (m : int, n : int) : 'a MatCtx.mat =
    let val z = zeroVec r n in
      Vector.tabulate (m, fn _ => z)
    end

  fun idMat (r : 'a RingCtx.ring_ctx) (n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i => unitVec r (n, i))

  fun scaleMat (r : 'a RingCtx.ring_ctx) (c : 'a, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun matDims (m : 'a MatCtx.mat) : int * int =
    let val nr = Vector.length m in
      if nr = 0 then (0, 0)
      else (nr, Vector.length (Vector.sub (m, 0)))
    end

  fun checkSquareMat (oper : string, deg : int, m : 'a MatCtx.mat) : unit =
    let val nr = Vector.length m in
      if deg = 0 then
        if nr = 0 then ()
        else
          MathError.raiseError
            (MathError.DimensionMismatch, oper,
             "expected 0x0 matrix, got " ^ Int.toString nr ^ " rows")
      else if nr <> deg then
        MathError.raiseError
          (MathError.DimensionMismatch, oper,
           "expected " ^ Int.toString deg ^ "x" ^ Int.toString deg
           ^ " matrix, got " ^ Int.toString nr ^ " rows")
      else
        let
          fun checkRows i =
            if i >= nr then ()
            else if Vector.length (Vector.sub (m, i)) <> deg then
              MathError.raiseError
                (MathError.DimensionMismatch, oper,
                 "ragged matrix row " ^ Int.toString i)
            else checkRows (i + 1)
        in
          checkRows 0
        end
    end

  fun vecEqual (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : bool =
    let val n = Vector.length u in
      n = Vector.length v andalso
      let
        fun go i =
          if i >= n then true
          else #equal r (Vector.sub (u, i), Vector.sub (v, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun vecCompare (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : order =
    let val nu = Vector.length u val nv = Vector.length v in
      case Int.compare (nu, nv) of
        EQUAL =>
          let
            fun go i =
              if i >= nu then EQUAL
              else
                case #compare r (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun matEqual (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let val na = Vector.length a in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else vecEqual r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun matCompare (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : order =
    let val na = Vector.length a val nb = Vector.length b in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case vecCompare r (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun matToString (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : string =
    let
      fun rowStr row =
        "[" ^ String.concatWith ", " (List.tabulate (Vector.length row, fn j => #toString r (Vector.sub (row, j)))) ^ "]"
    in
      "[" ^ String.concatWith "; " (List.tabulate (Vector.length m, fn i => rowStr (Vector.sub (m, i)))) ^ "]"
    end

  fun matTrace (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : 'a =
    let
      val n = Vector.length m
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, #add r (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, #zero r)
    end

  (* Fast O(d^3) Gauss-Jordan matrix inversion using RingCtx.invOpt when unit pivots exist. *)
  fun gaussInvOpt (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : 'a MatCtx.mat option =
    let val n = Vector.length m in
      if n = 0 then SOME (Vector.fromList [])
      else
        let
          val a = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => Vector.sub (Vector.sub (m, i), j)))
          val inv = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => if i = j then #one r else #zero r))
          fun swapRows (r1, r2) =
            if r1 = r2 then ()
            else
              let
                val ta = Array.sub (a, r1)
                val ti = Array.sub (inv, r1)
              in
                Array.update (a, r1, Array.sub (a, r2));
                Array.update (a, r2, ta);
                Array.update (inv, r1, Array.sub (inv, r2));
                Array.update (inv, r2, ti)
              end
          fun findUnitPivot (col, row) =
            if row >= n then NONE
            else
              let val x = Array.sub (Array.sub (a, row), col) in
                if #isZero r x then findUnitPivot (col, row + 1)
                else
                  case #invOpt r x of
                    SOME ix => SOME (row, ix)
                  | NONE => findUnitPivot (col, row + 1)
              end
          fun elim col =
            if col >= n then true
            else
              case findUnitPivot (col, col) of
                NONE => false
              | SOME (pRow, invPiv) =>
                  let
                    val () = swapRows (col, pRow)
                    val aPiv = Array.sub (a, col)
                    val iPiv = Array.sub (inv, col)
                    fun scalePiv j =
                      if j >= n then ()
                      else
                        (Array.update (aPiv, j, #mul r (invPiv, Array.sub (aPiv, j)));
                         Array.update (iPiv, j, #mul r (invPiv, Array.sub (iPiv, j)));
                         scalePiv (j + 1))
                    val () = scalePiv 0
                    fun clearRow row =
                      if row >= n then ()
                      else if row = col then clearRow (row + 1)
                      else
                        let
                          val aRow = Array.sub (a, row)
                          val iRow = Array.sub (inv, row)
                          val factor = Array.sub (aRow, col)
                        in
                          if not (#isZero r factor) then
                            let
                              fun subCols j =
                                if j >= n then ()
                                else
                                  (Array.update (aRow, j,
                                     #sub r (Array.sub (aRow, j), #mul r (factor, Array.sub (aPiv, j))));
                                   Array.update (iRow, j,
                                     #sub r (Array.sub (iRow, j), #mul r (factor, Array.sub (iPiv, j))));
                                   subCols (j + 1))
                            in
                              subCols 0
                            end
                          else ();
                          clearRow (row + 1)
                        end
                    val () = clearRow 0
                  in
                    elim (col + 1)
                  end
        in
          if elim 0 then
            SOME (Vector.tabulate (n, fn i => Array.vector (Array.sub (inv, i))))
          else NONE
        end
    end

  (* Division-free Bird's algorithm over arbitrary commutative rings:
     computes charPoly coefficients c_{d-1}, ..., c_0 of det(t*I - A),
     determinant = (-1)^d * c_0, and inverse via Cayley-Hamilton when det is a unit. *)
  fun birdInvOpt (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat) : 'a MatCtx.mat option =
    let val d = Vector.length a in
      if d = 0 then SOME (Vector.fromList [])
      else if d = 1 then
        case #invOpt r (Vector.sub (Vector.sub (a, 0), 0)) of
          NONE => NONE
        | SOME iv => SOME (Vector.fromList [Vector.fromList [iv]])
      else if not (#isCommutative r) then NONE
      else
        let
          fun muMat (m : 'a MatCtx.mat) : 'a MatCtx.mat =
            let
              (* diag[i] = - sum_{j = i+1}^{d-1} m[j, j] *)
              val suffix = Array.array (d, #zero r)
              fun fillSuffix (i, acc) =
                if i < 0 then ()
                else
                  (Array.update (suffix, i, #neg r acc);
                   fillSuffix (i - 1, #add r (acc, Vector.sub (Vector.sub (m, i), i))))
              val () = fillSuffix (d - 1, #zero r)
            in
              Vector.tabulate (d, fn i =>
                let val row = Vector.sub (m, i) in
                  Vector.tabulate (d, fn j =>
                    if j < i then #zero r
                    else if j = i then Array.sub (suffix, i)
                    else Vector.sub (row, j))
                end)
            end
          (* X_1 = A, X_{k+1} = mu(X_k) * A, c_{d-k} = -tr(X_k) for k = 1..d *)
          fun step (k, xk, csRev) =
            let
              val ck = #neg r (matTrace r xk)
              val csRev' = ck :: csRev
            in
              if k >= d then csRev' (* [c_0, c_1, ..., c_{d-1}] *)
              else step (k + 1, MatCtx.mul r (muMat xk, a), csRev')
            end
          val csAsc = step (1, a, []) (* c_0 :: c_1 :: ... :: c_{d-1} *)
        in
          case csAsc of
            [] => NONE
          | c0 :: restCs =>
              let
                (* A * (A^{d-1} + c_{d-1} A^{d-2} + ... + c_1 I) = -c_0 I *)
                val negC0 = #neg r c0
              in
                case #invOpt r negC0 of
                  NONE => NONE
                | SOME invNegC0 =>
                    let
                      val idM = idMat r d
                      val highToLow = List.rev restCs (* [c_{d-1}, ..., c_1] *)
                      fun horner ([], acc) = acc
                        | horner (ci :: rest, acc) =
                            horner (rest, MatCtx.add r (MatCtx.mul r (acc, a), scaleMat r (ci, idM)))
                      val adjish = horner (highToLow, idM)
                      val invM = scaleMat r (invNegC0, adjish)
                    in
                      if matEqual r (MatCtx.mul r (a, invM), idM) then SOME invM
                      else NONE
                    end
              end
        end
    end

  fun matInvOpt (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : 'a MatCtx.mat option =
    case gaussInvOpt r m of
      SOME iv => SOME iv
    | NONE => birdInvOpt r m

  fun matInv (r : 'a RingCtx.ring_ctx) (oper : string, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    case matInvOpt r m of
      SOME iv => iv
    | NONE =>
        MathError.raiseError
          (MathError.Domain, oper, "matrix is not invertible over the coefficient ring")

  fun matPow (r : 'a RingCtx.ring_ctx) (deg : int, m : 'a MatCtx.mat, k : IntInf.int) : 'a MatCtx.mat =
    let
      fun powNonNeg (base, e, acc) =
        if e = zeroI then acc
        else
          let
            val (q, rem) = IntInf.quotRem (e, twoI)
            val acc' = if rem = oneI then MatCtx.mul r (acc, base) else acc
          in
            if q = zeroI then acc'
            else powNonNeg (MatCtx.mul r (base, base), q, acc')
          end
    in
      if IntInf.< (k, zeroI) then
        powNonNeg (matInv r ("MatGroup.pow", m), IntInf.~ k, idMat r deg)
      else
        powNonNeg (m, k, idMat r deg)
    end

  fun makeMat (r : 'a RingCtx.ring_ctx) (deg : int, entries : (int * int * 'a) list) : 'a MatCtx.mat =
    let
      val arr = Array.tabulate (deg, fn i =>
        Array.tabulate (deg, fn j => if i = j then #one r else #zero r))
      val () = List.app (fn (i, j, v) => Array.update (Array.sub (arr, i), j, v)) entries
    in
      Vector.tabulate (deg, fn i => Array.vector (Array.sub (arr, i)))
    end

  fun makeMatFromRows (r : 'a RingCtx.ring_ctx) (deg : int, entries : (int * int * 'a) list) : 'a MatCtx.mat =
    let
      val arr = Array.tabulate (deg, fn _ => Array.array (deg, #zero r))
      val () = List.app (fn (i, j, v) => Array.update (Array.sub (arr, i), j, v)) entries
    in
      Vector.tabulate (deg, fn i => Array.vector (Array.sub (arr, i)))
    end

  fun dedupNonId (r : 'a RingCtx.ring_ctx) (deg : int, mats : 'a MatCtx.mat list) : 'a MatCtx.mat list =
    let
      val idM = idMat r deg
      fun go ([], _, acc) = List.rev acc
        | go (m :: ms, seen, acc) =
            if matEqual r (m, idM) then go (ms, seen, acc)
            else
              case avlFind (matCompare r) (seen, m) of
                SOME _ => go (ms, seen, acc)
              | NONE => go (ms, avlInsert (matCompare r) (seen, m, ()), m :: acc)
    in
      go (mats, Leaf, [])
    end

  (* ---- Construction and inspection ---- *)

  fun fromGens (ctx : 'a RingCtx.ring_ctx, deg : int, gens : 'a MatCtx.mat list) : 'a t =
    let
      val () =
        if deg < 0 then
          MathError.raiseError
            (MathError.Domain, "MatGroup.fromGens",
             "matrix degree must be >= 0, got " ^ Int.toString deg)
        else ()
      val () =
        List.app
          (fn m =>
            (checkSquareMat ("MatGroup.fromGens", deg, m);
             case matInvOpt ctx m of
               SOME _ => ()
             | NONE =>
                 MathError.raiseError
                   (MathError.Domain, "MatGroup.fromGens",
                    "generator matrix is not invertible over " ^ #name ctx)))
          gens
    in
      {ring = ctx, degree = deg, gens = gens}
    end

  fun ringCtx (g : 'a t) : 'a RingCtx.ring_ctx = #ring g

  fun degree (g : 'a t) : int = #degree g

  fun generators (g : 'a t) : 'a MatCtx.mat list = #gens g

  fun identity (g : 'a t) : 'a MatCtx.mat = idMat (#ring g) (#degree g)

  fun groupCtx (g : 'a t) : 'a MatCtx.mat RingCtx.group_ctx =
    let
      val r = #ring g
      val d = #degree g
      val idM = idMat r d
    in
      {name = "GL(" ^ Int.toString d ^ ", " ^ #name r ^ ")",
       isAbelian = d <= 1 andalso #isCommutative r,
       identity = idM,
       isIdentity = fn m => matEqual r (m, idM),
       equal = matEqual r,
       compare = matCompare r,
       toString = matToString r,
       mul = MatCtx.mul r,
       inv = fn m => matInv r ("MatGroup.groupCtx.inv", m),
       pow = fn (m, k) => matPow r (d, m, k),
       orderOpt = NONE,
       randomOpt = NONE}
    end

  fun isTrivial (g : 'a t) : bool =
    let
      val r = #ring g
      val idM = idMat r (#degree g)
    in
      List.all (fn m => matEqual r (m, idM)) (#gens g)
    end

  fun isAbelian (g : 'a t) : bool =
    let
      val r = #ring g
      fun checkPairs [] = true
        | checkPairs (x :: xs) =
            List.all (fn y => matEqual r (MatCtx.mul r (x, y), MatCtx.mul r (y, x))) xs
            andalso checkPairs xs
    in
      checkPairs (#gens g)
    end

  (* ---- Row-vector actions and faithful permutation representation ---- *)

  fun actRow (ctx : 'a RingCtx.ring_ctx) (v : 'a vector, m : 'a MatCtx.mat) : 'a vector =
    let
      val nv = Vector.length v
      val (rm, cm) = matDims m
    in
      if nv <> rm then
        MathError.raiseError
          (MathError.DimensionMismatch, "MatGroup.actRow",
           "row vector length " ^ Int.toString nv
           ^ " does not match matrix row count " ^ Int.toString rm)
      else if rm = 0 then
        Vector.fromList []
      else
        let
          val acc = Array.array (cm, #zero ctx)
          fun addRow i =
            if i >= nv then ()
            else
              let val vi = Vector.sub (v, i) in
                if #isZero ctx vi then addRow (i + 1)
                else
                  let
                    val row = Vector.sub (m, i)
                    val () =
                      if Vector.length row <> cm then
                        MathError.raiseError
                          (MathError.DimensionMismatch, "MatGroup.actRow", "ragged matrix")
                      else ()
                    fun addCol j =
                      if j >= cm then ()
                      else
                        (Array.update (acc, j,
                           #add ctx (Array.sub (acc, j), #mul ctx (vi, Vector.sub (row, j))));
                         addCol (j + 1))
                  in
                    addCol 0;
                    addRow (i + 1)
                  end
              end
          val () = addRow 0
        in
          Array.vector acc
        end
    end

  fun orbitRow (bdg : budget) (g : 'a t, v : 'a vector)
      : ('a vector list, 'a vector list) MathError.decision =
    let
      val d = #degree g
      val r = #ring g
      val limit = #maxCosets bdg
    in
      if Vector.length v <> d then
        MathError.raiseError
          (MathError.DimensionMismatch, "MatGroup.orbitRow",
           "vector length " ^ Int.toString (Vector.length v)
           ^ " does not match group degree " ^ Int.toString d)
      else if limit < 1 then
        MathError.Undetermined {reason = "maxCosets budget < 1", partial = []}
      else
        let
          val gensAndInvs =
            List.foldr (fn (m, acc) => m :: matInv r ("MatGroup.orbitRow", m) :: acc) [] (#gens g)
          val cmp = vecCompare r
          fun bfs (front, back, seen, revAcc, count) =
            case (front, back) of
              ([], []) => MathError.Decided (List.rev revAcc)
            | ([], _) => bfs (List.rev back, [], seen, revAcc, count)
            | (u :: rest, _) =>
                let
                  fun applyGens ([], bk, s, ra, cnt) = bfs (rest, bk, s, ra, cnt)
                    | applyGens (m :: ms, bk, s, ra, cnt) =
                        let val w = actRow r (u, m) in
                          case avlFind cmp (s, w) of
                            SOME _ => applyGens (ms, bk, s, ra, cnt)
                          | NONE =>
                              if cnt >= limit then
                                MathError.Undetermined {
                                  reason = "row-vector orbit exceeded maxCosets budget (" ^ Int.toString limit ^ ")",
                                  partial = List.rev ra
                                }
                              else
                                applyGens (ms, w :: bk, avlInsert cmp (s, w, ()), w :: ra, cnt + 1)
                        end
                in
                  applyGens (gensAndInvs, back, seen, revAcc, count)
                end
        in
          bfs ([v], [], avlInsert cmp (Leaf, v, ()), [v], 1)
        end
    end

  fun permRep (bdg : budget) (g : 'a t)
      : ({permGroup : perm_group, hom : ('a MatCtx.mat, Perm.t) MathMap.hom}, int) MathError.decision =
    let
      val d = #degree g
      val r = #ring g
      val gens = #gens g
      val limit = #maxCosets bdg
      val cmp = vecCompare r
      val gCtx = groupCtx g
    in
      if d = 0 orelse isTrivial g then
        let
          val pg = PermGroup.trivial 1
          val idM = idMat r d
          val idP = Perm.identity 1
          val hom =
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = #name gCtx,
                codomainName = "PermGroup(deg=1)",
                applyOpt = fn m => if matEqual r (m, idM) then SOME idP else NONE,
                preimageOpt = SOME (fn p => if Perm.isIdentity p then SOME idM else NONE)
              },
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [],
              imageGensOpt = SOME []
            }
        in
          MathError.Decided {permGroup = pg, hom = hom}
        end
      else
        let
          (* Collect disjoint orbits starting from standard basis vectors e_0 .. e_{d-1},
             skipping any e_i already contained in previously collected orbits. *)
          val gensAndInvs =
            List.foldr (fn (m, acc) => m :: matInv r ("MatGroup.permRep", m) :: acc) [] gens
          fun addOrbit (seed : 'a vector, seen : ('a vector, int) avl, ptsRev : 'a vector list, count : int)
              : (('a vector, int) avl * 'a vector list * int) option =
            case avlFind cmp (seen, seed) of
              SOME _ => SOME (seen, ptsRev, count)
            | NONE =>
                if count >= limit then NONE
                else
                  let
                    val seen0 = avlInsert cmp (seen, seed, count)
                    fun bfs (front, back, s, pr, cnt) =
                      case (front, back) of
                        ([], []) => SOME (s, pr, cnt)
                      | ([], _) => bfs (List.rev back, [], s, pr, cnt)
                      | (u :: rest, _) =>
                          let
                            fun step ([], bk, s1, pr1, c1) = bfs (rest, bk, s1, pr1, c1)
                              | step (m :: ms, bk, s1, pr1, c1) =
                                  let val w = actRow r (u, m) in
                                    case avlFind cmp (s1, w) of
                                      SOME _ => step (ms, bk, s1, pr1, c1)
                                    | NONE =>
                                        if c1 >= limit then NONE
                                        else
                                          step (ms, w :: bk, avlInsert cmp (s1, w, c1), w :: pr1, c1 + 1)
                                  end
                          in
                            step (gensAndInvs, back, s, pr, cnt)
                          end
                  in
                    bfs ([seed], [], seen0, seed :: ptsRev, count + 1)
                  end
          fun collectAll (i, seen, ptsRev, cnt) =
            if i >= d then SOME (seen, Vector.fromList (List.rev ptsRev), cnt)
            else
              let val ei = unitVec r (d, i) in
                case addOrbit (ei, seen, ptsRev, cnt) of
                  NONE => NONE
                | SOME (s', pr', c') => collectAll (i + 1, s', pr', c')
              end
        in
          case collectAll (0, Leaf, [], 0) of
            NONE =>
              MathError.Undetermined {
                reason = "faithful row-vector orbits exceeded maxCosets budget (" ^ Int.toString limit ^ ")",
                partial = limit
              }
          | SOME (ptMap, ptsVec, numPts) =>
              let
                (* Record the 0-based index of every standard basis vector e_i in ptsVec *)
                val basisIdx =
                  Vector.tabulate (d, fn i =>
                    case avlFind cmp (ptMap, unitVec r (d, i)) of
                      SOME idx => idx
                    | NONE =>
                        MathError.raiseError
                          (MathError.Domain, "MatGroup.permRep", "internal basis index miss"))
                fun matToPermOpt (m : 'a MatCtx.mat) : Perm.t option =
                  if Vector.length m <> d then NONE
                  else
                    let
                      val imgs = Array.array (numPts, 0)
                      val used = Array.array (numPts, false)
                      fun fill i =
                        if i >= numPts then true
                        else
                          let val img = actRow r (Vector.sub (ptsVec, i), m) in
                            case avlFind cmp (ptMap, img) of
                              NONE => false
                            | SOME j =>
                                if Array.sub (used, j) then false
                                else
                                  (Array.update (used, j, true);
                                   Array.update (imgs, i, j + 1);
                                   fill (i + 1))
                          end
                    in
                      if fill 0 then SOME (Perm.fromImages (Array.vector imgs))
                      else NONE
                    end
                val genPerms =
                  List.map
                    (fn m =>
                      case matToPermOpt m of
                        SOME p => p
                      | NONE =>
                          MathError.raiseError
                            (MathError.Domain, "MatGroup.permRep", "internal generator action failure"))
                    gens
                val pg = PermGroup.fromGens bdg (numPts, genPerms)
                fun permToMatOpt (p : Perm.t) : 'a MatCtx.mat option =
                  if Perm.degree p <> numPts orelse not (PermGroup.member (pg, p)) then NONE
                  else
                    let
                      (* Row i of matrix M is e_i * M = pts[p(basisIdx[i])] *)
                      val m =
                        Vector.tabulate (d, fn i =>
                          let
                            val b0 = Vector.sub (basisIdx, i)
                            val img1 = Perm.apply (p, b0 + 1)
                          in
                            Vector.sub (ptsVec, img1 - 1)
                          end)
                    in
                      SOME m
                    end
                val hom =
                  MathMap.makeHom {
                    kind = MathMap.GroupHom,
                    map = MathMap.partialMap {
                      domainName = #name gCtx,
                      codomainName = "PermGroup(deg=" ^ Int.toString numPts ^ ")",
                      applyOpt = fn m =>
                        (case matToPermOpt m of
                           NONE => NONE
                         | SOME p => if PermGroup.member (pg, p) then SOME p else NONE),
                      preimageOpt = SOME permToMatOpt
                    },
                    isInjectiveOpt = SOME true,
                    isSurjectiveOpt = SOME true,
                    kernelGensOpt = SOME [],
                    imageGensOpt = SOME genPerms
                  }
              in
                MathError.Decided {permGroup = pg, hom = hom}
              end
        end
    end

  (* ---- Finite field algebraic helpers for classical group constructors ---- *)

  fun ffPow (ff : 'a RingCtx.finite_field_ctx) (x : 'a, e : IntInf.int) : 'a =
    RingCtx.pow (#ring (#field ff)) (x, e)

  fun ffSqrtChar2 (ff : 'a RingCtx.finite_field_ctx) (x : 'a) : 'a =
    (* Over F_{2^e}, sqrt(x) = x^(2^(e-1)) = frobenius(x, e - 1) *)
    #frobenius ff (x, #degree ff - 1)

  fun findTraceOneChar2 (ff : 'a RingCtx.finite_field_ctx) : 'a =
    let
      val r = #ring (#field ff)
      val e = #degree ff
      val w = #primRoot ff
      fun absTrace x =
        let
          fun go (k, cur, acc) =
            if k >= e then acc
            else go (k + 1, #frobenius ff (cur, 1), #add r (acc, cur))
        in
          go (0, x, #zero r)
        end
      fun search (k, cur) =
        if not (#isZero r (absTrace cur)) then cur
        else if k > e + 8 then #one r
        else search (k + 1, #mul r (cur, w))
    in
      if not (#isZero r (absTrace (#one r))) then #one r
      else search (1, w)
    end

  (* Generator of the norm-1 subgroup of F_{q^2}^* over odd F_q (with F_{q^2} = F_q[sqrt(nu)]),
     returning (alpha, beta) with alpha^2 - nu * beta^2 = 1 and multiplicative order q + 1. *)
  fun findEllipticRotOdd (ff : 'a RingCtx.finite_field_ctx, nu : 'a) : 'a * 'a =
    let
      val fctx = #field ff
      val r = #ring fctx
      val q = #order ff
      val qp1 = IntInf.+ (q, oneI)
      val primes = List.map #1 (#factors (FactorInt.factorInt qp1))
      fun qMul ((a1, b1), (a2, b2)) =
        (#add r (#mul r (a1, a2), #mul r (nu, #mul r (b1, b2))),
         #add r (#mul r (a1, b2), #mul r (b1, a2)))
      fun qPow (z, e) =
        let
          fun go (base, exp, acc) =
            if exp = zeroI then acc
            else
              let
                val (qq, rem) = IntInf.quotRem (exp, twoI)
                val acc' = if rem = oneI then qMul (acc, base) else acc
              in
                if qq = zeroI then acc'
                else go (qMul (base, base), qq, acc')
              end
        in
          go (z, e, (#one r, #zero r))
        end
      fun isOne (a, b) = #equal r (a, #one r) andalso #isZero r b
      fun hasFullOrder z =
        isOne (qPow (z, qp1)) andalso
        List.all (fn p => not (isOne (qPow (z, IntInf.quot (qp1, p))))) primes
      (* Map a in F_q to Hilbert-90 norm-1 element (a - sqrt(nu)) / (a + sqrt(nu))
         = (a^2 + nu, -2a) / (a^2 - nu). *)
      val twoF = #fromInt r twoI
      fun fromA a =
        let
          val a2 = #mul r (a, a)
          val denom = #sub r (a2, nu)
          val invD = #inv fctx denom
        in
          (#mul r (#add r (a2, nu), invD),
           #mul r (#neg r (#mul r (twoF, a)), invD))
        end
      val w = #primRoot ff
      fun tryLoop (k, a) =
        let val z = fromA a in
          if hasFullOrder z then z
          else if k > 10000 then z
          else
            let val nextA = if k = 0 then #one r else #mul r (a, w) in
              tryLoop (k + 1, nextA)
            end
        end
    in
      tryLoop (0, #zero r)
    end

  (* Generator of the norm-1 subgroup of F_{q^2}^* over char-2 F_q (with F_{q^2} = F_q[theta],
     theta^2 + theta + delta = 0, Tr(delta) = 1), returning (alpha, beta) with
     alpha^2 + alpha*beta + delta*beta^2 = 1 and multiplicative order q + 1. *)
  fun findEllipticRotChar2 (ff : 'a RingCtx.finite_field_ctx, delta : 'a) : 'a * 'a =
    let
      val fctx = #field ff
      val r = #ring fctx
      val q = #order ff
      val qp1 = IntInf.+ (q, oneI)
      val primes = List.map #1 (#factors (FactorInt.factorInt qp1))
      (* (a1 + b1*t)(a2 + b2*t) = (a1*a2 + delta*b1*b2) + (a1*b2 + b1*a2 + b1*b2)*t *)
      fun qMul ((a1, b1), (a2, b2)) =
        (#add r (#mul r (a1, a2), #mul r (delta, #mul r (b1, b2))),
         #add r (#add r (#mul r (a1, b2), #mul r (b1, a2)), #mul r (b1, b2)))
      fun qPow (z, e) =
        let
          fun go (base, exp, acc) =
            if exp = zeroI then acc
            else
              let
                val (qq, rem) = IntInf.quotRem (exp, twoI)
                val acc' = if rem = oneI then qMul (acc, base) else acc
              in
                if qq = zeroI then acc'
                else go (qMul (base, base), qq, acc')
              end
        in
          go (z, e, (#one r, #zero r))
        end
      fun isOne (a, b) = #equal r (a, #one r) andalso #isZero r b
      fun hasFullOrder z =
        isOne (qPow (z, qp1)) andalso
        List.all (fn p => not (isOne (qPow (z, IntInf.quot (qp1, p))))) primes
      (* For z = a + theta, conj(z) = (a + 1) + theta, N(z) = a^2 + a + delta <> 0;
         Hilbert-90 quotient w = conj(z) / z = conj(z)^2 / N(z) = ((a+1)^2 + delta, 1) / (a^2 + a + delta). *)
      fun fromA a =
        let
          val norm = #add r (#add r (#mul r (a, a), a), delta)
          val invN = #inv fctx norm
          val a1 = #add r (a, #one r)
          val numA = #add r (#mul r (a1, a1), delta)
        in
          (#mul r (numA, invN), invN)
        end
      val w = #primRoot ff
      fun tryLoop (k, a) =
        let val z = fromA a in
          if hasFullOrder z then z
          else if k > 10000 then z
          else
            let val nextA = if k = 0 then #one r else #mul r (a, w) in
              tryLoop (k + 1, nextA)
            end
        end
    in
      tryLoop (0, #zero r)
    end

  (* ---- Classical group constructors over finite fields ---- *)

  fun gl (ctx : 'a RingCtx.finite_field_ctx, d : int) : 'a t =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val w = #primRoot ctx
      val q = #order ctx
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "MatGroup.gl", "degree must be >= 1")
      else if d = 1 then
        let val gens = if q = twoI then [] else [makeMat r (1, [(0, 0, w)])] in
          fromGens (r, 1, gens)
        end
      else
        let
          val diagGen = makeMat r (d, [(0, 0, w)])
          val transv = makeMat r (d, [(0, 1, #one r)])
          val cycle =
            makeMatFromRows r (d, List.tabulate (d, fn i => (i, (i + 1) mod d, #one r)))
          val raw =
            if q = twoI then [transv, cycle]
            else [diagGen, transv, cycle]
        in
          fromGens (r, d, dedupNonId r (d, raw))
        end
    end

  fun sl (ctx : 'a RingCtx.finite_field_ctx, d : int) : 'a t =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val w = #primRoot ctx
      val q = #order ctx
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "MatGroup.sl", "degree must be >= 1")
      else if d = 1 then
        fromGens (r, 1, [])
      else
        let
          val wInv = #inv fctx w
          val diagGen = makeMat r (d, [(0, 0, w), (1, 1, wInv)])
          val t1 = makeMat r (d, [(0, 1, #one r)])
          val tw = makeMat r (d, [(0, 1, w)])
          val lastSign = if d mod 2 = 0 then #neg r (#one r) else #one r
          val signedCycle =
            makeMatFromRows r (d,
              List.tabulate (d, fn i =>
                if i = d - 1 then (d - 1, 0, lastSign)
                else (i, i + 1, #one r)))
          val raw =
            if q = twoI then [t1, signedCycle]
            else if #degree ctx = 1 then [diagGen, t1, signedCycle]
            else [diagGen, t1, tw, signedCycle]
        in
          fromGens (r, d, dedupNonId r (d, raw))
        end
    end

  (* Standard anti-diagonal symplectic group Sp(2m, q) preserving
     B(e_i, f_i) = 1, B(f_i, e_i) = -1 where f_i = basis index (d - 1 - i). *)
  fun sp (ctx : 'a RingCtx.finite_field_ctx, d : int) : 'a t =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val w = #primRoot ctx
      val q = #order ctx
    in
      if d < 2 orelse d mod 2 <> 0 then
        MathError.raiseError (MathError.Domain, "MatGroup.sp", "symplectic degree must be even and >= 2")
      else if d = 2 then
        sl (ctx, 2)
      else
        let
          val m = d div 2
          fun fIdx i = d - 1 - i
          val oneF = #one r
          val negOneF = #neg r oneF
          val wInv = #inv fctx w
          val diag0 = makeMat r (d, [(0, 0, w), (fIdx 0, fIdx 0, wInv)])
          val t1 = makeMat r (d, [(0, fIdx 0, oneF)])
          val tw = makeMat r (d, [(0, fIdx 0, w)])
          (* Cross-transvection: e_0 |-> e_0 + e_1, f_1 |-> f_1 - f_0 *)
          val cross = makeMat r (d, [(0, 1, oneF), (fIdx 1, fIdx 0, negOneF)])
          (* Hyperbolic swap on (e_0, f_0): e_0 |-> f_0, f_0 |-> -e_0 *)
          val swap0 = makeMat r (d, [(0, 0, #zero r), (0, fIdx 0, oneF),
                                     (fIdx 0, fIdx 0, #zero r), (fIdx 0, 0, negOneF)])
          (* Cyclic shift of m hyperbolic pairs *)
          val cyclePairs =
            let
              val es = List.tabulate (m, fn i => (i, (i + 1) mod m, oneF))
              val fs = List.tabulate (m, fn i => (fIdx i, fIdx ((i + 1) mod m), oneF))
            in
              makeMatFromRows r (d, es @ fs)
            end
          val raw =
            if q = twoI then [t1, cross, swap0, cyclePairs]
            else if #degree ctx = 1 then [diag0, t1, cross, swap0, cyclePairs]
            else [diag0, t1, tw, cross, swap0, cyclePairs]
        in
          fromGens (r, d, dedupNonId r (d, raw))
        end
    end

  (* Lift g in Sp(2m, 2^e) to isometry of Q(x_0..x_{m-1}, z, y_{m-1}..y_0) = sum x_i y_i + z^2. *)
  fun liftSpToChar2Orth (ctx : 'a RingCtx.finite_field_ctx, m : int, g : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring (#field ctx)
      val dSp = 2 * m
      val d = dSp + 1
      fun spToOrthIdx i = if i < m then i else i + 1
      fun evalSpQ (row : 'a vector) : 'a =
        let
          fun go (i, acc) =
            if i >= m then acc
            else go (i + 1, #add r (acc, #mul r (Vector.sub (row, i), Vector.sub (row, dSp - 1 - i))))
        in
          go (0, #zero r)
        end
      val arr = Array.tabulate (d, fn _ => Array.array (d, #zero r))
      val () = Array.update (Array.sub (arr, m), m, #one r)
      fun fillSpRow i =
        if i >= dSp then ()
        else
          let
            val row = Vector.sub (g, i)
            val qi = evalSpQ row
            val ci = ffSqrtChar2 ctx qi (* Q(e_i) = 0, so sqrt(0 + Q(g(e_i))) = sqrt(Q(g(e_i))) *)
            val dstRow = Array.sub (arr, spToOrthIdx i)
            fun fillCol j =
              if j >= dSp then ()
              else (Array.update (dstRow, spToOrthIdx j, Vector.sub (row, j));
                    fillCol (j + 1))
          in
            fillCol 0;
            Array.update (dstRow, m, ci);
            fillSpRow (i + 1)
          end
      val () = fillSpRow 0
    in
      Vector.tabulate (d, fn i => Array.vector (Array.sub (arr, i)))
    end

  (* Internal orthogonal constructor returning (omegaGens, soExtraGens, goExtraGens)
     preserving the exact same Magma/PolarSpace anti-diagonal quadratic form. *)
  fun orthogonalGenLayers (ctx : 'a RingCtx.finite_field_ctx, d : int, sign : int)
      : 'a MatCtx.mat list * 'a MatCtx.mat list * 'a MatCtx.mat list =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val oneF = #one r
      val zeroF = #zero r
      val negOneF = #neg r oneF
      val twoF = #fromInt r twoI
      val isChar2 = (#prime ctx = twoI)
      val w = #primRoot ctx
      val wInv = #inv fctx w
      val w2 = #mul r (w, w)
      val w2Inv = #inv fctx w2
      fun fIdx i = d - 1 - i

      (* Signed cyclic shift of k hyperbolic pairs (e_0..e_{k-1}, f_{k-1}..f_0),
         fixing middle anisotropic indices [k .. d-1-k]. Has det = 1, spinor = 1, Dickson = 0. *)
      fun signedPairCycle (k : int) : 'a MatCtx.mat =
        if k <= 1 then idMat r d
        else
          let
            val sgn = if k mod 2 = 0 then negOneF else oneF
            val es = List.tabulate (k, fn i =>
              if i = k - 1 then (k - 1, 0, sgn) else (i, i + 1, oneF))
            val fs = List.tabulate (k, fn i =>
              if i = k - 1 then (fIdx (k - 1), fIdx 0, sgn) else (fIdx i, fIdx (i + 1), oneF))
            val mid = List.tabulate (d - 2 * k, fn t => (k + t, k + t, oneF))
          in
            makeMatFromRows r (d, es @ mid @ fs)
          end

      (* Cross-root transvection X(lam): e_0 |-> e_0 + lam*e_1, f_1 |-> f_1 - lam*f_0 *)
      fun crossX lam = makeMat r (d, [(0, 1, lam), (fIdx 1, fIdx 0, #neg r lam)])

      (* Opposite cross-root transvection Y(lam): e_0 |-> e_0 + lam*f_1, e_1 |-> e_1 - lam*f_0 *)
      fun crossY lam = makeMat r (d, [(0, fIdx 1, lam), (1, fIdx 0, #neg r lam)])

      (* Hyperbolic scaling H_0(a): e_0 |-> a*e_0, f_0 |-> a^-1*f_0 *)
      fun hypScale0 (a, aInv) = makeMat r (d, [(0, 0, a), (fIdx 0, fIdx 0, aInv)])
    in
      if sign = 0 then
        (* Odd dimensional parabolic orthogonal group O(2m+1, q) *)
        if d < 1 orelse d mod 2 = 0 then
          MathError.raiseError (MathError.Domain, "MatGroup.orthogonal", "sign 0 requires odd degree >= 1")
        else if d = 1 then
          if isChar2 then ([], [], [])
          else ([], [], [makeMat r (1, [(0, 0, negOneF)])])
        else if isChar2 then
          let
            val m = d div 2
            val spGens = generators (sp (ctx, 2 * m))
            val lifted = List.map (fn g => liftSpToChar2Orth (ctx, m, g)) spGens
          in
            (lifted, [], [])
          end
        else
          let
            val m = d div 2
            val uIdx = m
            (* Eichler-Siegel E(lam): e_0 |-> e_0 + lam*u - lam^2*f_0, u |-> u - 2*lam*f_0 *)
            fun eichler lam =
              makeMat r (d, [(0, uIdx, lam),
                             (0, fIdx 0, #neg r (#mul r (lam, lam))),
                             (uIdx, fIdx 0, #neg r (#mul r (twoF, lam)))])
            (* W_0 = r_{e_0 + f_0} * r_u: e_0 |-> -f_0, f_0 |-> -e_0, u |-> -u (det=1, spinor=1) *)
            val w0 =
              makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, negOneF),
                             (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, negOneF),
                             (uIdx, uIdx, negOneF)])
            val om0 =
              (if #degree ctx = 1 then [eichler oneF, w0, hypScale0 (w2, w2Inv)]
               else [eichler oneF, eichler w, w0, hypScale0 (w2, w2Inv)])
            val omMore =
              if m >= 2 then
                (if #degree ctx = 1 then [crossX oneF, signedPairCycle m]
                 else [crossX oneF, crossX w, signedPairCycle m])
              else []
            val soExtra = [hypScale0 (w, wInv)]
            val goExtra = [makeMat r (d, [(uIdx, uIdx, negOneF)])]
          in
            (om0 @ omMore, soExtra, goExtra)
          end
      else if sign = 1 then
        (* Even dimensional hyperbolic orthogonal group O^+(2m, q) *)
        if d < 2 orelse d mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "MatGroup.orthogonal", "sign +1 requires even degree >= 2")
        else if d = 2 then
          let
            val swap0 = makeMat r (2, [(0, 0, zeroF), (0, 1, oneF), (1, 1, zeroF), (1, 0, oneF)])
          in
            if isChar2 then
              ([hypScale0 (w, wInv)], [swap0], [])
            else
              ([hypScale0 (w2, w2Inv)], [hypScale0 (w, wInv)], [swap0])
          end
        else
          let
            val m = d div 2
            (* Double-plane swap W_{01}: e_0 <-> f_0 and e_1 <-> f_1 (det=1, spinor=1, Dickson=0) *)
            val w01 =
              makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, oneF),
                             (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, oneF),
                             (1, 1, zeroF), (1, fIdx 1, oneF),
                             (fIdx 1, fIdx 1, zeroF), (fIdx 1, 1, oneF)])
            (* Diagonal D_{01}: e_0 |-> w*e_0, f_0 |-> w^-1*f_0, e_1 |-> w*e_1, f_1 |-> w^-1*f_1 *)
            val d01 = makeMat r (d, [(0, 0, w), (fIdx 0, fIdx 0, wInv),
                                     (1, 1, w), (fIdx 1, fIdx 1, wInv)])
            val omGens =
              (if #degree ctx = 1 then
                 [crossX oneF, crossY oneF, w01, hypScale0 (w2, w2Inv), d01, signedPairCycle m]
               else
                 [crossX oneF, crossX w, crossY oneF, crossY w, w01,
                  hypScale0 (w2, w2Inv), d01, signedPairCycle m])
            val swap0 = makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, oneF),
                                       (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, oneF)])
          in
            if isChar2 then
              (omGens, [swap0], [])
            else
              (omGens, [hypScale0 (w, wInv)], [swap0])
          end
      else if sign = ~1 then
        (* Even dimensional elliptic orthogonal group O^-(2m, q) *)
        if d < 2 orelse d mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "MatGroup.orthogonal", "sign ~1 requires even degree >= 2")
        else
          let
            val m = d div 2
            val uIdx = m - 1
            val vIdx = m
          in
            if isChar2 then
              let
                val delta = findTraceOneChar2 ctx
                val (alpha, beta) = findEllipticRotChar2 (ctx, delta)
                (* Rotation on (u, v): u |-> alpha*u + beta*v, v |-> delta*beta*u + (alpha+beta)*v *)
                val rotUV =
                  makeMat r (d, [(uIdx, uIdx, alpha), (uIdx, vIdx, beta),
                                 (vIdx, uIdx, #mul r (delta, beta)),
                                 (vIdx, vIdx, #add r (alpha, beta))])
                (* Conjugation reflection on (u, v): u |-> u, v |-> u + v (Dickson 1) *)
                val conjRefl = makeMat r (d, [(vIdx, uIdx, oneF)])
              in
                if m = 1 then
                  ([rotUV], [conjRefl], [])
                else
                  let
                    (* Eichler-Siegel E(c*u): Q(c*u) = c^2, B(u, c*u) = 0, B(v, c*u) = c *)
                    fun eichU c =
                      makeMat r (d, [(0, uIdx, c),
                                     (0, fIdx 0, #mul r (c, c)),
                                     (vIdx, fIdx 0, c)])
                    (* Eichler-Siegel E(c*v): Q(c*v) = delta*c^2, B(u, c*v) = c, B(v, c*v) = 0 *)
                    fun eichV c =
                      makeMat r (d, [(0, vIdx, c),
                                     (0, fIdx 0, #mul r (delta, #mul r (c, c))),
                                     (uIdx, fIdx 0, c)])
                    (* W_0 = r_{e_0 + f_0} * conjRefl (Dickson 1 + 1 = 0) *)
                    val w0 =
                      makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, oneF),
                                     (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, oneF),
                                     (vIdx, uIdx, oneF)])
                    val omBase =
                      if #degree ctx = 1 then [eichU oneF, eichV oneF, w0, rotUV, hypScale0 (w, wInv)]
                      else [eichU oneF, eichU w, eichV oneF, eichV w, w0, rotUV, hypScale0 (w, wInv)]
                    val omMore =
                      if m >= 3 then
                        (if #degree ctx = 1 then [crossX oneF, signedPairCycle (m - 1)]
                         else [crossX oneF, crossX w, signedPairCycle (m - 1)])
                      else []
                    val swap0 = makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, oneF),
                                               (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, oneF)])
                  in
                    (omBase @ omMore, [swap0], [])
                  end
              end
            else
              let
                val nu = w (* primitive root is always a non-square over odd F_q *)
                val (alpha, beta) = findEllipticRotOdd (ctx, nu)
                (* Rotation on (u, v): u |-> alpha*u + beta*v, v |-> nu*beta*u + alpha*v (det=1, non-square spinor) *)
                val rotUV =
                  makeMat r (d, [(uIdx, uIdx, alpha), (uIdx, vIdx, beta),
                                 (vIdx, uIdx, #mul r (nu, beta)), (vIdx, vIdx, alpha)])
                val rotUV2 = MatCtx.mul r (rotUV, rotUV)
                val reflV = makeMat r (d, [(vIdx, vIdx, negOneF)])
              in
                if m = 1 then
                  ([rotUV2], [rotUV], [reflV])
                else
                  let
                    (* Q(a*u + b*v) = a^2 - nu*b^2; B(u, u) = 2, B(v, v) = -2*nu, B(u, v) = 0 *)
                    fun eichU c =
                      makeMat r (d, [(0, uIdx, c),
                                     (0, fIdx 0, #neg r (#mul r (c, c))),
                                     (uIdx, fIdx 0, #neg r (#mul r (twoF, c)))])
                    fun eichV c =
                      makeMat r (d, [(0, vIdx, c),
                                     (0, fIdx 0, #mul r (nu, #mul r (c, c))),
                                     (vIdx, fIdx 0, #mul r (twoF, #mul r (nu, c)))])
                    (* W_0 = r_{e_0 + f_0} * r_u: e_0 |-> -f_0, f_0 |-> -e_0, u |-> -u (det=1, spinor=1) *)
                    val w0 =
                      makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, negOneF),
                                     (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, negOneF),
                                     (uIdx, uIdx, negOneF)])
                    (* H_0(w) * rotUV has det = 1 and spinor norm (non-sq)*(non-sq) = square! *)
                    val hRot = MatCtx.mul r (hypScale0 (w, wInv), rotUV)
                    val omBase =
                      if #degree ctx = 1 then
                        [eichU oneF, eichV oneF, w0, rotUV2, hypScale0 (w2, w2Inv), hRot]
                      else
                        [eichU oneF, eichU w, eichV oneF, eichV w, w0, rotUV2, hypScale0 (w2, w2Inv), hRot]
                    val omMore =
                      if m >= 3 then
                        (if #degree ctx = 1 then [crossX oneF, signedPairCycle (m - 1)]
                         else [crossX oneF, crossX w, signedPairCycle (m - 1)])
                      else []
                  in
                    (omBase @ omMore, [hypScale0 (w, wInv)], [reflV])
                  end
              end
          end
      else
        MathError.raiseError (MathError.Domain, "MatGroup.orthogonal", "sign must be 0, 1, or ~1")
    end

  fun omega (ctx : 'a RingCtx.finite_field_ctx, d : int, sign : int) : 'a t =
    let
      val r = #ring (#field ctx)
      val (om, _, _) = orthogonalGenLayers (ctx, d, sign)
    in
      fromGens (r, d, dedupNonId r (d, om))
    end

  fun so (ctx : 'a RingCtx.finite_field_ctx, d : int, sign : int) : 'a t =
    let
      val r = #ring (#field ctx)
      val (om, soE, _) = orthogonalGenLayers (ctx, d, sign)
    in
      fromGens (r, d, dedupNonId r (d, om @ soE))
    end

  fun go (ctx : 'a RingCtx.finite_field_ctx, d : int, sign : int) : 'a t =
    let
      val r = #ring (#field ctx)
      val (om, soE, goE) = orthogonalGenLayers (ctx, d, sign)
    in
      fromGens (r, d, dedupNonId r (d, om @ soE @ goE))
    end

  (* Standard anti-diagonal unitary groups GU(d, q) and SU(d, q) over F_{q^2}. *)
  fun unitaryGenLayers (ctx : 'a RingCtx.finite_field_ctx, d : int)
      : 'a MatCtx.mat list * 'a MatCtx.mat list =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val degExt = #degree ctx
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "MatGroup.unitary", "degree must be >= 1")
      else if degExt mod 2 <> 0 then
        MathError.raiseError (MathError.Domain, "MatGroup.unitary", "unitary group requires even field extension degree")
      else
        let
          val halfDeg = degExt div 2
          fun sigma x = #frobenius ctx (x, halfDeg)
          val p = #prime ctx
          val q =
            let
              fun powP (0, acc) = acc
                | powP (k, acc) = powP (k - 1, IntInf.* (acc, p))
            in
              powP (halfDeg, oneI)
            end
          val w = #primRoot ctx
          val wInv = #inv fctx w
          val oneF = #one r
          val zeroF = #zero r
          val negOneF = #neg r oneF
          val isChar2 = (p = twoI)
          (* eta = w^(q - 1) generates the norm-1 subgroup of order q + 1 *)
          val eta = ffPow ctx (w, IntInf.- (q, oneI))
          (* zeta = w^(q + 1) generates the subfield F_q^* of order q - 1 *)
          val zeta = ffPow ctx (w, IntInf.+ (q, oneI))
          val zetaInv = #inv fctx zeta
          (* alpha <> 0 with alpha + sigma(alpha) = 0 *)
          val alpha =
            if isChar2 then oneF
            else #sub r (w, sigma w)
          val alphaInv = #inv fctx alpha
          (* gamma with gamma + sigma(gamma) = -1 *)
          val gamma =
            if isChar2 then
              let val t = #add r (w, sigma w) in
                #divF fctx (w, t)
              end
            else
              #neg r (#inv fctx (#fromInt r twoI))
          fun fIdx i = d - 1 - i
        in
          if d = 1 then
            ([], [makeMat r (1, [(0, 0, eta)])])
          else if d = 2 then
            let
              val dSu = makeMat r (2, [(0, 0, zeta), (1, 1, zetaInv)])
              val t1 = makeMat r (2, [(0, 1, alpha)])
              val tz = makeMat r (2, [(0, 1, #mul r (zeta, alpha))])
              val swapW = makeMat r (2, [(0, 0, zeroF), (0, 1, alpha),
                                         (1, 1, zeroF), (1, 0, #neg r alphaInv)])
              val dGu = makeMat r (2, [(0, 0, w), (1, 1, #inv fctx (sigma w))])
              val suGens =
                if halfDeg = 1 then [dSu, t1, swapW]
                else [dSu, t1, tz, swapW]
            in
              (suGens, [dGu])
            end
          else
            let
              val m = d div 2
              val t1 = makeMat r (d, [(0, fIdx 0, alpha)])
              val tz = makeMat r (d, [(0, fIdx 0, #mul r (zeta, alpha))])
              val dSu0 = makeMat r (d, [(0, 0, zeta), (fIdx 0, fIdx 0, zetaInv)])
              val swap0 =
                makeMat r (d, [(0, 0, zeroF), (0, fIdx 0, alpha),
                               (fIdx 0, fIdx 0, zeroF), (fIdx 0, 0, #neg r alphaInv)])
              val oddBlockGens =
                if d mod 2 = 1 then
                  let
                    val uIdx = m
                    (* D1 = diag(w, ..., eta, ..., sigma(w)^-1) has det = w * w^(q-1) * w^(-q) = 1 *)
                    val dOdd = makeMat r (d, [(0, 0, w), (uIdx, uIdx, eta),
                                              (fIdx 0, fIdx 0, #inv fctx (sigma w))])
                    (* U(beta, tau): e_0 |-> e_0 + beta*u + tau*f_0, u |-> u - sigma(beta)*f_0 *)
                    fun uRoot beta =
                      let
                        val normB = #mul r (beta, sigma beta)
                        val tau = #mul r (gamma, normB)
                      in
                        makeMat r (d, [(0, uIdx, beta), (0, fIdx 0, tau),
                                       (uIdx, fIdx 0, #neg r (sigma beta))])
                      end
                  in
                    [dOdd, uRoot oneF, uRoot w]
                  end
                else []
              val multiPairGens =
                if m >= 2 then
                  let
                    (* X(lam): e_0 |-> e_0 + lam*e_1, f_1 |-> f_1 - sigma(lam)*f_0 *)
                    fun xRoot lam =
                      makeMat r (d, [(0, 1, lam), (fIdx 1, fIdx 0, #neg r (sigma lam))])
                    (* D_{01}: e_0 |-> w*e_0, e_1 |-> w^-1*e_1, f_1 |-> sigma(w)*f_1, f_0 |-> sigma(w)^-1*f_0 *)
                    val d01 = makeMat r (d, [(0, 0, w), (1, 1, wInv),
                                             (fIdx 1, fIdx 1, sigma w),
                                             (fIdx 0, fIdx 0, #inv fctx (sigma w))])
                    (* Even permutation cycling the m hyperbolic pairs (two m-cycles => det = +1) *)
                    val pairCycle =
                      let
                        val es = List.tabulate (m, fn i => (i, (i + 1) mod m, oneF))
                        val fs = List.tabulate (m, fn i => (fIdx i, fIdx ((i + 1) mod m), oneF))
                        val mid = if d mod 2 = 1 then [(m, m, oneF)] else []
                      in
                        makeMatFromRows r (d, es @ mid @ fs)
                      end
                  in
                    [xRoot oneF, xRoot w, d01, pairCycle]
                  end
                else []
              val suBase =
                if halfDeg = 1 then [dSu0, t1, swap0]
                else [dSu0, t1, tz, swap0]
              val dGu = makeMat r (d, [(0, 0, w), (fIdx 0, fIdx 0, #inv fctx (sigma w))])
            in
              (suBase @ oddBlockGens @ multiPairGens, [dGu])
            end
        end
    end

  fun su (ctx : 'a RingCtx.finite_field_ctx, d : int) : 'a t =
    let
      val r = #ring (#field ctx)
      val (suGens, _) = unitaryGenLayers (ctx, d)
    in
      fromGens (r, d, dedupNonId r (d, suGens))
    end

  fun gu (ctx : 'a RingCtx.finite_field_ctx, d : int) : 'a t =
    let
      val r = #ring (#field ctx)
      val (suGens, guExtra) = unitaryGenLayers (ctx, d)
    in
      fromGens (r, d, dedupNonId r (d, suGens @ guExtra))
    end

  (* ---- Composite constructions and homomorphisms ---- *)

  fun monomialGroup (ctx : 'a RingCtx.ring_ctx, d : int, scalars : 'a list, perms : Perm.t list) : 'a t =
    let
      val () =
        if d < 0 then
          MathError.raiseError (MathError.Domain, "MatGroup.monomialGroup", "degree must be >= 0")
        else ()
      val () =
        List.app
          (fn s =>
            case #invOpt ctx s of
              SOME _ => ()
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, "MatGroup.monomialGroup", "scalar must be a unit in coefficient ring"))
          scalars
      val () =
        List.app
          (fn p =>
            if Perm.degree p <> d then
              MathError.raiseError
                (MathError.DimensionMismatch, "MatGroup.monomialGroup",
                 "permutation degree " ^ Int.toString (Perm.degree p)
                 ^ " does not match matrix degree " ^ Int.toString d)
            else ())
          perms
      val diagGens =
        List.concat
          (List.map
            (fn s =>
              List.tabulate (d, fn i => makeMat ctx (d, [(i, i, s)])))
            scalars)
      val permGens =
        List.map
          (fn p =>
            makeMatFromRows ctx (d,
              List.tabulate (d, fn i => (i, Perm.apply (p, i + 1) - 1, #one ctx))))
          perms
    in
      fromGens (ctx, d, dedupNonId ctx (d, diagGens @ permGens))
    end

  fun directProduct (g1 : 'a t, g2 : 'a t) : 'a t =
    let
      val r = #ring g1
      val d1 = #degree g1
      val d2 = #degree g2
      val id1 = idMat r d1
      val id2 = idMat r d2
      val emb1 = List.map (fn m => MatCtx.directSum r [m, id2]) (#gens g1)
      val emb2 = List.map (fn m => MatCtx.directSum r [id1, m]) (#gens g2)
    in
      fromGens (r, d1 + d2, dedupNonId r (d1 + d2, emb1 @ emb2))
    end

  fun tensorProduct (g1 : 'a t, g2 : 'a t) : 'a t =
    let
      val r = #ring g1
      val d1 = #degree g1
      val d2 = #degree g2
      val id1 = idMat r d1
      val id2 = idMat r d2
      val emb1 = List.map (fn m => MatCtx.kronecker r (m, id2)) (#gens g1)
      val emb2 = List.map (fn m => MatCtx.kronecker r (id1, m)) (#gens g2)
    in
      fromGens (r, d1 * d2, dedupNonId r (d1 * d2, emb1 @ emb2))
    end

  fun inducedActionOnSubspace (fctx : 'a RingCtx.field_ctx) (g : 'a t, subBasis : 'a MatCtx.mat) : 'a t =
    let
      val r = #ring fctx
      val d = #degree g
      val (rb, cb) = matDims subBasis
    in
      if rb > 0 andalso cb <> d then
        MathError.raiseError
          (MathError.DimensionMismatch, "MatGroup.inducedActionOnSubspace",
           "subspace basis width " ^ Int.toString cb ^ " differs from group degree " ^ Int.toString d)
      else if rb = 0 then
        fromGens (r, 0, [])
      else
        let
          val {rank, ...} = MatCtx.echelonForm fctx subBasis
          val basis =
            if rank = rb then subBasis
            else MatCtx.image fctx subBasis
          val k = Vector.length basis
        in
          if k = 0 then fromGens (r, 0, [])
          else
            let
              fun restrictGen m =
                let val prod = MatCtx.mul r (basis, m) in
                  case MatCtx.inverseImage fctx (basis, prod) of
                    SOME res => res
                  | NONE =>
                      MathError.raiseError
                        (MathError.Domain, "MatGroup.inducedActionOnSubspace",
                         "subspace is not invariant under matrix group")
                end
            in
              fromGens (r, k, List.map restrictGen (#gens g))
            end
        end
    end

  fun homFromImages (g : 'a t, dst : 'b RingCtx.group_ctx, images : 'b list)
      : ('a MatCtx.mat, 'b) MathMap.hom =
    let
      val gens = #gens g
      val r = #ring g
      val d = #degree g
      val gCtx = groupCtx g
      val ng = List.length gens
    in
      if List.length images <> ng then
        MathError.raiseError
          (MathError.DimensionMismatch, "MatGroup.homFromImages",
           "expected " ^ Int.toString ng ^ " generator images, got " ^ Int.toString (List.length images))
      else
        let
          val smallBdg : budget = {
            math = MathBudget.strict16MiB,
            maxCosets = 1024,
            maxBacktrackNodes = 4096,
            maxRewriteRules = 256,
            maxFsaStates = 1024,
            maxSubgroups = 256,
            maxCompTreeDepth = 32
          }
          val permBridgeOpt =
            case permRep smallBdg g of
              MathError.Undetermined _ => NONE
            | MathError.Decided {permGroup, hom = pHom} =>
                let
                  val pgHom = PermGroup.homFromImages smallBdg (permGroup, dst, images)
                in
                  SOME (MathMap.composeHom (pHom, pgHom))
                end
          val genPairs = ListPair.zip (gens, images)
          val idM = idMat r d
          fun fallbackApply (m : 'a MatCtx.mat) : 'b option =
            if matEqual r (m, idM) then SOME (#identity dst)
            else
              let
                fun scan [] = NONE
                  | scan ((x, y) :: rest) =
                      if matEqual r (m, x) then SOME y
                      else if matEqual r (m, matInv r ("MatGroup.homFromImages", x)) then SOME (#inv dst y)
                      else scan rest
              in
                case scan genPairs of
                  SOME y => SOME y
                | NONE =>
                    (* Bounded BFS word lookup for finite/short products in <gens> *)
                    let
                      val steps =
                        List.foldr
                          (fn ((x, y), acc) =>
                            (x, y) :: (matInv r ("MatGroup.homFromImages", x), #inv dst y) :: acc)
                          []
                          genPairs
                      val cmp = matCompare r
                      fun bfs (front, back, seen, cnt) =
                        case (front, back) of
                          ([], []) => NONE
                        | ([], _) => bfs (List.rev back, [], seen, cnt)
                        | ((curM, curY) :: rest, _) =>
                            let
                              fun expand ([], bk, s, c) = bfs (rest, bk, s, c)
                                | expand ((gm, gy) :: gs, bk, s, c) =
                                    let
                                      val nxtM = MatCtx.mul r (curM, gm)
                                      val nxtY = #mul dst (curY, gy)
                                    in
                                      if matEqual r (nxtM, m) then SOME nxtY
                                      else
                                        case avlFind cmp (s, nxtM) of
                                          SOME _ => expand (gs, bk, s, c)
                                        | NONE =>
                                            if c >= 2048 then expand (gs, bk, s, c)
                                            else expand (gs, (nxtM, nxtY) :: bk, avlInsert cmp (s, nxtM, ()), c + 1)
                                    end
                            in
                              expand (steps, back, seen, cnt)
                            end
                    in
                      bfs ([(idM, #identity dst)], [], avlInsert cmp (Leaf, idM, ()), 1)
                    end
              end
        in
          case permBridgeOpt of
            SOME h => h
          | NONE =>
              MathMap.makeHom {
                kind = MathMap.GroupHom,
                map = MathMap.partialMap {
                  domainName = #name gCtx,
                  codomainName = #name dst,
                  applyOpt = fallbackApply,
                  preimageOpt = NONE
                },
                isInjectiveOpt = NONE,
                isSurjectiveOpt = NONE,
                kernelGensOpt = NONE,
                imageGensOpt = SOME images
              }
        end
    end
end
