(* Representations of Lie groups and Lie algebras (`H114`): highest-weight
   modules `V(lambda)`, Weyl dimension formula, quadratic Casimir eigenvalues,
   Freudenthal weight multiplicities, Brauer-Klimyk tensor decompositions,
   Adams operations, symmetric/exterior powers, Schur-functor plethysm,
   Borel-de Siebenthal and special maximal subalgebra branching rules, and
   Littelmann / Kashiwara crystal graphs `B(lambda)` with tensor products.

   Pure SML '97 with zero primitives, zero mutable cells, zero non-ASCII bytes, zero
   top-level `open`, and zero hidden mutable state.

   Implements: LIE_REPS where type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t *)
structure LieReps :>
  LIE_REPS
    where type root_datum = RootDatum.t
    and type 'k lie_alg = 'k LieAlg.t =
struct
  structure E = MathError
  structure Q = Rational
  structure RC = RingCtx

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
  type 'k lie_alg = 'k LieAlg.t
  type weight = IntInf.int vector

  type weight_mult = {
    weight : weight,
    mult : IntInf.int
  }

  type rep_decomp = {
    rootDatum : root_datum,
    summands : (weight * IntInf.int) list
  }

  type 'k hw_module = {
    rootDatum : root_datum,
    field : 'k RingCtx.field_ctx,
    highestWeight : weight,
    dim : int,
    weights : weight vector,
    actionMatrices : 'k MatCtx.mat vector
  }

  type subalgebra_embedding = {
    parent : root_datum,
    sub : root_datum,
    projMatrix : IntMat.t,
    isRegular : bool,
    label : string
  }

  type crystal_vertex = {
    id : int,
    weight : weight,
    label : string,
    eArrows : (int * int) list,
    fArrows : (int * int) list,
    epsilon : int vector,
    phi : int vector
  }

  type crystal_graph = {
    rootDatum : root_datum,
    highestWeight : weight,
    vertices : crystal_vertex vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val zm1 : IntInf.int = IntInf.fromInt ~1
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  (* ---- Persistent polymorphic AVL map (zero mutable refs) ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlH Leaf = 0
    | avlH (Node (h, _, _, _, _)) = h

  fun avlMk (k, v, l, r) =
    let
      val hl = avlH l
      val hr = avlH r
    in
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

  fun avlMin (Node (_, k, v, Leaf, _)) = SOME (k, v)
    | avlMin (Node (_, _, _, l, _)) = avlMin l
    | avlMin Leaf = NONE

  fun avlDeleteMin (Node (_, _, _, Leaf, r)) = r
    | avlDeleteMin (Node (_, k, v, l, r)) = avlBal (k, v, avlDeleteMin l, r)
    | avlDeleteMin Leaf = Leaf

  fun avlDelete _ (Leaf, _) = Leaf
    | avlDelete cmp (Node (_, k, v, l, r), key) =
        case cmp (key, k) of
          LESS => avlBal (k, v, avlDelete cmp (l, key), r)
        | GREATER => avlBal (k, v, l, avlDelete cmp (r, key))
        | EQUAL =>
            (case (l, r) of
               (Leaf, _) => r
             | (_, Leaf) => l
             | _ =>
                 let val (rk, rv) = valOf (avlMin r) in
                   avlBal (rk, rv, l, avlDeleteMin r)
                 end)

  fun avlToList Leaf acc = acc
    | avlToList (Node (_, k, v, l, r)) acc = avlToList l ((k, v) :: avlToList r acc)

  fun avlSize Leaf = 0
    | avlSize (Node (_, _, _, l, r)) = 1 + avlSize l + avlSize r

  (* ---- Integer vector, matrix, and RootDatum equality helpers ---- *)

  fun cmpWeight (u : weight, v : weight) : order =
    let
      val n = Vector.length u
      fun lp i =
        if i >= n then EQUAL
        else
          case IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => lp (i + 1)
          | ord => ord
    in
      case Int.compare (n, Vector.length v) of
        EQUAL => lp 0
      | ord => ord
    end

  fun weightEq (u : weight, v : weight) : bool = cmpWeight (u, v) = EQUAL

  fun zeroWeight (rk : int) : weight = Vector.tabulate (rk, fn _ => z0)

  fun wtAdd (u : weight, v : weight) : weight =
    Vector.tabulate (Vector.length u, fn i => IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun wtSub (u : weight, v : weight) : weight =
    Vector.tabulate (Vector.length u, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))

  fun wtNeg (u : weight) : weight = Vector.map IntInf.~ u

  fun wtScale (c : IntInf.int, u : weight) : weight =
    Vector.map (fn x => IntInf.* (c, x)) u

  fun wtDot (u : weight, v : weight) : IntInf.int =
    let
      val n = Vector.length u
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      lp (0, z0)
    end

  fun intMatEq (a : IntMat.t, b : IntMat.t) : bool =
    let
      val ra = IntMat.rows a
      val ca = IntMat.cols a
    in
      ra = IntMat.rows b andalso ca = IntMat.cols b andalso
      let
        fun lp (i, j) =
          if i >= ra then true
          else if j >= ca then lp (i + 1, 0)
          else IntMat.sub (a, i, j) = IntMat.sub (b, i, j) andalso lp (i, j + 1)
      in
        lp (0, 0)
      end
    end

  fun sameRootDatum (a : root_datum, b : root_datum) : bool =
    RootDatum.rank a = RootDatum.rank b
    andalso RootDatum.dimension a = RootDatum.dimension b
    andalso RootDatum.isReduced a = RootDatum.isReduced b
    andalso RootDatum.twistSpec a = RootDatum.twistSpec b
    andalso intMatEq (RootDatum.simpleRoots a, RootDatum.simpleRoots b)
    andalso intMatEq (RootDatum.simpleCoroots a, RootDatum.simpleCoroots b)

  fun sameCartan (a : root_datum, b : root_datum) : bool =
    RootDatum.rank a = RootDatum.rank b
    andalso intMatEq (RootDatum.cartanMatrix a, RootDatum.cartanMatrix b)

  fun intRowMulMat (v : weight, m : IntMat.t) : weight =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun lp (i, acc) =
            if i >= r then acc
            else lp (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          lp (0, z0)
        end)
    end

  fun fmtWeight (w : weight) : string =
    "[" ^ String.concatWith "," (Vector.foldr (fn (x, acc) => IntInf.toString x :: acc) [] w) ^ "]"

  (* ---- Precomputed representation context for a RootDatum.t ---- *)

  type rep_ctx = {
    rd : root_datum,
    rk : int,
    cmat : IntMat.t,
    cRows : weight vector,          (* cRows[i] = row i of C = alpha_i in fundamental weight coords *)
    cInvOpt : RatMat.t option,      (* C^{-1} for weight -> simple-root coords *)
    nPos : int,
    posSimple : weight vector,      (* simple-root coords of reduced positive roots *)
    posWt : weight vector,          (* fundamental-weight coords of reduced positive roots *)
    posCoroot : weight vector,      (* simple-coroot coords of reduced positive coroots *)
    twoRhoV : weight,               (* 2*rho^v = sum_{alpha > 0} alpha^v in simple-coroot coords *)
    lenWeights : IntInf.int vector  (* integer root-length weights d_j = maxD / sym[j] *)
  }

  fun reflectIntWeight (cRows : weight vector, i : int, w : weight) : weight =
    let
      val wi = Vector.sub (w, i)
    in
      if wi = z0 then w
      else
        let val rowI = Vector.sub (cRows, i) in
          Vector.tabulate (Vector.length w, fn j =>
            IntInf.- (Vector.sub (w, j), IntInf.* (wi, Vector.sub (rowI, j))))
        end
    end

  fun dominantIntWeight (cRows : weight vector, w : weight) : weight =
    let
      val rk = Vector.length w
      fun firstNeg (cur, i) =
        if i >= rk then NONE
        else if IntInf.< (Vector.sub (cur, i), z0) then SOME i
        else firstNeg (cur, i + 1)
      fun loop cur =
        case firstNeg (cur, 0) of
          NONE => cur
        | SOME i => loop (reflectIntWeight (cRows, i, cur))
    in
      loop w
    end

  (* Reduce w to the strictly dominant chamber while tracking Weyl sign; returns NONE if w lies on a reflection hyperplane. *)
  fun dominantWithSign (cRows : weight vector, w : weight) : (weight * IntInf.int) option =
    let
      val rk = Vector.length w
      fun scan (cur, i, negIdx) =
        if i >= rk then (false, negIdx)
        else
          let val ci = Vector.sub (cur, i) in
            if ci = z0 then (true, NONE)
            else if IntInf.< (ci, z0) then
              (case negIdx of
                 NONE => scan (cur, i + 1, SOME i)
               | SOME _ => scan (cur, i + 1, negIdx))
            else scan (cur, i + 1, negIdx)
          end
      fun loop (cur, sgn) =
        case scan (cur, 0, NONE) of
          (true, _) => NONE
        | (false, NONE) => SOME (cur, sgn)
        | (false, SOME i) => loop (reflectIntWeight (cRows, i, cur), IntInf.~ sgn)
    in
      loop (w, z1)
    end

  fun mkRepCtx (rd : root_datum) : rep_ctx =
    let
      val rk = RootDatum.rank rd
      val cmat = RootDatum.cartanMatrix rd
      val cRows = IntMat.toRows cmat
    in
      if rk = 0 then
        {
          rd = rd,
          rk = 0,
          cmat = cmat,
          cRows = cRows,
          cInvOpt = NONE,
          nPos = 0,
          posSimple = Vector.fromList [],
          posWt = Vector.fromList [],
          posCoroot = Vector.fromList [],
          twoRhoV = Vector.fromList [],
          lenWeights = Vector.fromList []
        }
      else
        let
          val rs = RootDatum.rootSystem rd
          val nPosRaw = RootSys.numPosRoots rs
          val isRed = RootDatum.isReduced rd
          val cInvOpt = RatMat.invOpt (RatMat.fromIntMat cmat)
          val sym = valOf (Cartan.symmetrizerOpt (RootDatum.cartan rd))
          val maxD = Vector.foldl (fn (x, acc) => if IntInf.> (x, acc) then x else acc) z1 sym
          val lenWeights = Vector.map (fn s => IntInf.quot (maxD, s)) sym
          val simpleNorms = Vector.tabulate (rk, fn i => RootSys.rootNorm (rs, i))

          (* Filter out doubled roots if rd is non-reduced BC_n. *)
          val posIdxs =
            let
              fun collect (a, acc) =
                if a >= nPosRaw then List.rev acc
                else if isRed then collect (a + 1, a :: acc)
                else
                  let
                    val info = RootSys.rootInfo (rs, a)
                    val half = Vector.map (fn q => Q.* (Q.make (z1, z2), q)) (#rootCoords info)
                  in
                    case RootSys.rootPosition (rs, half) of
                      SOME _ => collect (a + 1, acc)
                    | NONE => collect (a + 1, a :: acc)
                  end
            in
              Vector.fromList (collect (0, []))
            end

          val nPos = Vector.length posIdxs
          val posSimple =
            Vector.map (fn a =>
              Vector.map (fn q => Q.num q) (#simpleCoords (RootSys.rootInfo (rs, a)))) posIdxs
          val posWt = Vector.map (fn sc => intRowMulMat (sc, cmat)) posSimple
          val posCoroot =
            Vector.tabulate (nPos, fn idx =>
              let
                val a = Vector.sub (posIdxs, idx)
                val sc = Vector.sub (posSimple, idx)
                val normA = RootSys.rootNorm (rs, a)
              in
                Vector.tabulate (rk, fn i =>
                  let
                    val ratio = Q./ (Vector.sub (simpleNorms, i), normA)
                    val prod = Q.* (Q.fromIntInf (Vector.sub (sc, i)), ratio)
                  in
                    Q.num prod
                  end)
              end)
          val twoRhoV =
            Vector.foldl (fn (cr, acc) => wtAdd (acc, cr)) (zeroWeight rk) posCoroot
        in
          {
            rd = rd,
            rk = rk,
            cmat = cmat,
            cRows = cRows,
            cInvOpt = cInvOpt,
            nPos = nPos,
            posSimple = posSimple,
            posWt = posWt,
            posCoroot = posCoroot,
            twoRhoV = twoRhoV,
            lenWeights = lenWeights
          }
        end
    end

  fun checkWeightLen (oper : string, rd : root_datum, w : weight) : unit =
    let val rk = RootDatum.rank rd in
      if Vector.length w <> rk then
        E.raiseError (E.DimensionMismatch, oper,
          "weight length " ^ Int.toString (Vector.length w) ^
          " does not match semisimple rank " ^ Int.toString rk)
      else ()
    end

  fun isDominant (rd : root_datum, w : weight) : bool =
    let val () = checkWeightLen ("LieReps.isDominant", rd, w) in
      Vector.all (fn x => IntInf.>= (x, z0)) w
    end

  fun requireDominant (oper : string, rd : root_datum, w : weight) : unit =
    let val () = checkWeightLen (oper, rd, w) in
      if Vector.all (fn x => IntInf.>= (x, z0)) w then ()
      else E.raiseError (E.Domain, oper, "weight " ^ fmtWeight w ^ " is not dominant integral")
    end

  (* Convert weight-lattice difference `diff = lambda - mu` to exact integer simple-root coords, if in Z*Phi. *)
  fun weightToRootIntOpt (ctx : rep_ctx, diff : weight) : weight option =
    if #rk ctx = 0 then SOME (Vector.fromList [])
    else
      let
        val cInv = valOf (#cInvOpt ctx)
        val rk = #rk ctx
        fun col j =
          let
            fun lp (i, acc) =
              if i >= rk then acc
              else
                let val di = Vector.sub (diff, i) in
                  if di = z0 then lp (i + 1, acc)
                  else lp (i + 1, Q.+ (acc, Q.* (Q.fromIntInf di, RatMat.sub (cInv, i, j))))
                end
          in
            lp (0, Q.zero)
          end
        fun build (j, acc) =
          if j >= rk then SOME (Vector.fromList (List.rev acc))
          else
            let val q = col j in
              if Q.isInt q then build (j + 1, Q.num q :: acc)
              else NONE
            end
      in
        build (0, [])
      end

  fun vecSum (w : weight) : IntInf.int = Vector.foldl IntInf.+ z0 w

  (* ---- 1. Weyl dimension, quadratic Casimir, duality, and Frobenius-Schur indicator ---- *)

  fun weylDimensionCtx (ctx : rep_ctx, lambda : weight) : IntInf.int =
    let
      val rk = #rk ctx
      val nPos = #nPos ctx
      val posCR = #posCoroot ctx
      val lamPlusRho = Vector.tabulate (rk, fn i => IntInf.+ (Vector.sub (lambda, i), z1))
      fun lp (a, num, den) =
        if a >= nPos then IntInf.quot (num, den)
        else
          let
            val cr = Vector.sub (posCR, a)
            val n = wtDot (lamPlusRho, cr)
            val d = vecSum cr
            val g1 = Q.gcd (n, d)
            val n1 = IntInf.quot (n, g1)
            val d1 = IntInf.quot (d, g1)
            val g2 = Q.gcd (num, d1)
            val g3 = Q.gcd (n1, den)
            val num' = IntInf.* (IntInf.quot (num, g2), IntInf.quot (n1, g3))
            val den' = IntInf.* (IntInf.quot (den, g3), IntInf.quot (d1, g2))
          in
            lp (a + 1, num', den')
          end
    in
      if rk = 0 then z1 else lp (0, z1, z1)
    end

  fun weylDimension (rd : root_datum, lambda : weight) : IntInf.int =
    let
      val () = requireDominant ("LieReps.weylDimension", rd, lambda)
      val ctx = mkRepCtx rd
    in
      weylDimensionCtx (ctx, lambda)
    end

  (* Quadratic Casimir eigenvalue `(lambda + 2*rho | lambda)` using the dual Killing form
     matching `Uea.casimirElement` (equals `1` on the adjoint representation of every simple algebra). *)
  fun casimirEigenvalue (rd : root_datum, lambda : weight) : Q.t =
    let
      val () = requireDominant ("LieReps.casimirEigenvalue", rd, lambda)
      val ctx = mkRepCtx rd
      val rk = #rk ctx
    in
      if rk = 0 then Q.zero
      else
        let
          val nPos = #nPos ctx
          val posWt = #posWt ctx
          (* Killing Gram matrix on simple coroots: K_{ij} = 2 * sum_{alpha > 0} <alpha, a_i^v> <alpha, a_j^v> *)
          val kMat =
            RatMat.fromRows (Vector.tabulate (rk, fn i =>
              Vector.tabulate (rk, fn j =>
                let
                  fun sumA (a, acc) =
                    if a >= nPos then IntInf.* (z2, acc)
                    else
                      let val w = Vector.sub (posWt, a) in
                        sumA (a + 1, IntInf.+ (acc, IntInf.* (Vector.sub (w, i), Vector.sub (w, j))))
                      end
                in
                  Q.fromIntInf (sumA (0, z0))
                end)))
          val kInv =
            case RatMat.invOpt kMat of
              SOME m => m
            | NONE => E.raiseError (E.Singular, "LieReps.casimirEigenvalue",
                "Killing form is degenerate on Cartan subalgebra")
          val lamPlus2Rho = Vector.tabulate (rk, fn i => IntInf.+ (Vector.sub (lambda, i), z2))
          fun outer (i, acc) =
            if i >= rk then acc
            else
              let val li = Vector.sub (lamPlus2Rho, i) in
                if li = z0 then outer (i + 1, acc)
                else
                  let
                    fun inner (j, a2) =
                      if j >= rk then a2
                      else
                        let val lj = Vector.sub (lambda, j) in
                          if lj = z0 then inner (j + 1, a2)
                          else
                            inner (j + 1,
                              Q.+ (a2, Q.* (Q.fromIntInf (IntInf.* (li, lj)), RatMat.sub (kInv, i, j))))
                        end
                  in
                    outer (i + 1, inner (0, acc))
                  end
              end
        in
          outer (0, Q.zero)
        end
    end

  (* Opposition involution -w_0(lambda) on dominant weights via unique dominant representative of -lambda. *)
  fun dualWeightCtx (ctx : rep_ctx, lambda : weight) : weight =
    if #rk ctx = 0 then lambda
    else dominantIntWeight (#cRows ctx, wtNeg lambda)

  fun isSelfDual (rd : root_datum, lambda : weight) : bool =
    let
      val () = requireDominant ("LieReps.isSelfDual", rd, lambda)
      val ctx = mkRepCtx rd
    in
      weightEq (lambda, dualWeightCtx (ctx, lambda))
    end

  fun frobeniusSchurIndicator (rd : root_datum, lambda : weight) : int =
    let
      val () = requireDominant ("LieReps.frobeniusSchurIndicator", rd, lambda)
      val ctx = mkRepCtx rd
    in
      if not (weightEq (lambda, dualWeightCtx (ctx, lambda))) then 0
      else
        let val parity = IntInf.mod (wtDot (lambda, #twoRhoV ctx), z2) in
          if parity = z0 then 1 else ~1
        end
    end

  (* ---- 2. Freudenthal weight multiplicities and full weight enumeration ---- *)

  (* Exact Freudenthal dominant-weight generation & multiplicity table, optionally capped at drop height `maxHtOpt`. *)
  fun dominantWeightsCtx (bdg : budget) (ctx : rep_ctx, lambda : weight, maxHtOpt : IntInf.int option)
      : ((weight * weight * IntInf.int) list * (weight, IntInf.int) avl, weight_mult list) E.decision =
    let
      val rk = #rk ctx
      val limit = #maxWeightDim bdg
    in
      if limit < 1 then
        E.Undetermined {reason = "maxWeightDim budget < 1", partial = []}
      else if rk = 0 then
        let
          val w0 = zeroWeight 0
          val mp = avlInsert cmpWeight (Leaf, w0, z1)
        in
          E.Decided ([(w0, w0, z0)], mp)
        end
      else
        let
          val cRows = #cRows ctx
          val nPos = #nPos ctx
          val posWt = #posWt ctx
          val posCR = #posCoroot ctx
          val posSimple = #posSimple ctx
          val lenW = #lenWeights ctx

          fun dropInfo (mu : weight) : (weight * IntInf.int) option =
            case weightToRootIntOpt (ctx, wtSub (lambda, mu)) of
              NONE => NONE
            | SOME b =>
                if Vector.all (fn x => IntInf.>= (x, z0)) b then SOME (b, vecSum b)
                else NONE

          (* Generate exact set of dominant weights of V(lambda):
             Starting from lambda, for every discovered dominant nu and every positive root beta
             with <nu, beta^v> >= 2, mu = dominant(nu - beta) is guaranteed a dominant weight of V(lambda)
             with strictly greater drop height, and EVERY dominant weight of V(lambda) is reached! *)
          fun bfs ([], seen, _, acc) = E.Decided (acc, seen)
            | bfs (nu :: qs, seen, cnt, acc) =
                let
                  fun scanRoots (a, qAcc, sAcc, cAcc, aAcc) =
                    if a >= nPos then (false, qAcc, sAcc, cAcc, aAcc)
                    else
                      let val pairVal = wtDot (nu, Vector.sub (posCR, a)) in
                        if IntInf.< (pairVal, z2) then
                          scanRoots (a + 1, qAcc, sAcc, cAcc, aAcc)
                        else
                          let val mu = dominantIntWeight (cRows, wtSub (nu, Vector.sub (posWt, a))) in
                            case avlFind cmpWeight (sAcc, mu) of
                              SOME _ => scanRoots (a + 1, qAcc, sAcc, cAcc, aAcc)
                            | NONE =>
                                (case dropInfo mu of
                                   NONE => scanRoots (a + 1, qAcc, sAcc, cAcc, aAcc)
                                 | SOME (b, ht) =>
                                     let
                                       val withinHt =
                                         case maxHtOpt of
                                           NONE => true
                                         | SOME mh => IntInf.<= (ht, mh)
                                     in
                                       if not withinHt then
                                         scanRoots (a + 1, qAcc, sAcc, cAcc, aAcc)
                                       else if cAcc + 1 > limit then
                                         (true, qAcc, sAcc, cAcc, aAcc)
                                       else
                                         scanRoots (a + 1, mu :: qAcc,
                                           avlInsert cmpWeight (sAcc, mu, ()),
                                           cAcc + 1, (mu, b, ht) :: aAcc)
                                     end)
                          end
                      end
                  val (exceeded, qs', seen', cnt', acc') = scanRoots (0, qs, seen, cnt, acc)
                in
                  if exceeded then
                    E.Undetermined {
                      reason = "dominant weight count exceeded maxWeightDim (" ^ Int.toString limit ^ ")",
                      partial = List.map (fn (w, _, _) => {weight = w, mult = z1}) (List.rev acc')
                    }
                  else bfs (qs', seen', cnt', acc')
                end

          val zDrop = zeroWeight rk
          val initSeen = avlInsert cmpWeight (Leaf, lambda, ())
        in
          case bfs ([lambda], initSeen, 1, [(lambda, zDrop, z0)]) of
            E.Undetermined u => E.Undetermined u
          | E.Decided (domList, _) =>
              let
                fun cmpDom ((w1, _, h1), (w2, _, h2)) =
                  case IntInf.compare (h1, h2) of
                    EQUAL => cmpWeight (w1, w2)
                  | ord => ord
                val sorted = ListSort.sort cmpDom domList

                fun freudDot (nu : weight, rootSimple : weight) : IntInf.int =
                  let
                    fun lp (j, acc) =
                      if j >= rk then acc
                      else
                        let val cj = Vector.sub (rootSimple, j) in
                          if cj = z0 then lp (j + 1, acc)
                          else
                            lp (j + 1,
                              IntInf.+ (acc,
                                IntInf.* (IntInf.* (Vector.sub (nu, j), cj), Vector.sub (lenW, j))))
                        end
                  in
                    lp (0, z0)
                  end

                fun computeAll ([], mp) = mp
                  | computeAll ((mu, b, ht) :: rest, mp) =
                      if ht = z0 then
                        computeAll (rest, avlInsert cmpWeight (mp, mu, z1))
                      else
                        let
                          val denom =
                            let
                              fun lp (j, acc) =
                                if j >= rk then acc
                                else
                                  let val bj = Vector.sub (b, j) in
                                    if bj = z0 then lp (j + 1, acc)
                                    else
                                      let
                                        val s = IntInf.+ (IntInf.+ (Vector.sub (lambda, j), Vector.sub (mu, j)), z2)
                                        val dj = Vector.sub (lenW, j)
                                      in
                                        lp (j + 1, IntInf.+ (acc, IntInf.* (IntInf.* (s, bj), dj)))
                                      end
                                  end
                            in
                              lp (0, z0)
                            end
                          fun sumRoots (a, acc) =
                            if a >= nPos then acc
                            else
                              let
                                val alphaWt = Vector.sub (posWt, a)
                                val alphaSimp = Vector.sub (posSimple, a)
                                fun walkK (curNu, accK) =
                                  let val domNu = dominantIntWeight (cRows, curNu) in
                                    case avlFind cmpWeight (mp, domNu) of
                                      NONE => accK
                                    | SOME mNu =>
                                        let val term = IntInf.* (mNu, freudDot (curNu, alphaSimp)) in
                                          walkK (wtAdd (curNu, alphaWt), IntInf.+ (accK, term))
                                        end
                                  end
                              in
                                sumRoots (a + 1, walkK (wtAdd (mu, alphaWt), acc))
                              end
                          val rhs = IntInf.* (z2, sumRoots (0, z0))
                          val mMu = IntInf.quot (rhs, denom)
                        in
                          computeAll (rest, avlInsert cmpWeight (mp, mu, mMu))
                        end

                val multMap = computeAll (sorted, Leaf)
              in
                E.Decided (sorted, multMap)
              end
        end
    end

  fun dominantWeights (bdg : budget) (rd : root_datum, lambda : weight)
      : (weight_mult list, weight_mult list) E.decision =
    let
      val () = requireDominant ("LieReps.dominantWeights", rd, lambda)
      val ctx = mkRepCtx rd
    in
      case dominantWeightsCtx bdg (ctx, lambda, NONE) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (sorted, multMap) =>
          E.Decided (List.map (fn (w, _, _) =>
            {weight = w, mult = valOf (avlFind cmpWeight (multMap, w))}) sorted)
    end

  fun weightMultiplicity (bdg : budget) (rd : root_datum, lambda : weight, mu : weight)
      : (IntInf.int, int) E.decision =
    let
      val () = requireDominant ("LieReps.weightMultiplicity", rd, lambda)
      val () = checkWeightLen ("LieReps.weightMultiplicity", rd, mu)
      val ctx = mkRepCtx rd
    in
      if #rk ctx = 0 then E.Decided z1
      else
        let val domMu = dominantIntWeight (#cRows ctx, mu) in
          case weightToRootIntOpt (ctx, wtSub (lambda, domMu)) of
            NONE => E.Decided z0
          | SOME b =>
              if not (Vector.all (fn x => IntInf.>= (x, z0)) b) then E.Decided z0
              else
                let val targetHt = vecSum b in
                  case dominantWeightsCtx bdg (ctx, lambda, SOME targetHt) of
                    E.Undetermined {reason, partial} =>
                      E.Undetermined {reason = reason, partial = List.length partial}
                  | E.Decided (_, multMap) =>
                      E.Decided (Option.getOpt (avlFind cmpWeight (multMap, domMu), z0))
                end
        end
    end

  (* Expand Weyl orbit of integer weight `w` using pure IntInf reflections within remaining budget `remLimit`. *)
  fun intWeightOrbit (cRows : weight vector, w : weight, remLimit : int)
      : (weight list, weight list) E.decision =
    let
      val rk = Vector.length w
    in
      if remLimit < 1 then
        E.Undetermined {reason = "weight count exceeded maxWeightDim", partial = []}
      else if rk = 0 then
        E.Decided [w]
      else
        let
          fun bfs ([], _, _, acc) = E.Decided (List.rev acc)
            | bfs (cur :: qs, seen, cnt, acc) =
                let
                  fun step (i, qA, sA, cA, oA) =
                    if i >= rk then (false, qA, sA, cA, oA)
                    else
                      let val nxt = reflectIntWeight (cRows, i, cur) in
                        case avlFind cmpWeight (sA, nxt) of
                          SOME _ => step (i + 1, qA, sA, cA, oA)
                        | NONE =>
                            if cA + 1 > remLimit then (true, qA, sA, cA, oA)
                            else step (i + 1, nxt :: qA, avlInsert cmpWeight (sA, nxt, ()), cA + 1, nxt :: oA)
                      end
                  val (exceeded, qs', seen', cnt', acc') = step (0, qs, seen, cnt, acc)
                in
                  if exceeded then
                    E.Undetermined {reason = "weight count exceeded maxWeightDim", partial = List.rev acc'}
                  else bfs (qs', seen', cnt', acc')
                end
        in
          bfs ([w], avlInsert cmpWeight (Leaf, w, ()), 1, [w])
        end
    end

  fun allWeightsCtx (bdg : budget) (ctx : rep_ctx, lambda : weight)
      : (weight_mult list, weight_mult list) E.decision =
    let
      val limit = #maxWeightDim bdg
      val cRows = #cRows ctx
      val twoRhoV = #twoRhoV ctx
    in
      case dominantWeightsCtx bdg (ctx, lambda, NONE) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (sorted, multMap) =>
          let
            fun expandAll ([], _, acc) =
                  let
                    fun cmpEntry (a : weight_mult, b : weight_mult) =
                      case IntInf.compare (wtDot (#weight b, twoRhoV), wtDot (#weight a, twoRhoV)) of
                        EQUAL => cmpWeight (#weight b, #weight a)
                      | ord => ord
                  in
                    E.Decided (ListSort.sort cmpEntry acc)
                  end
              | expandAll ((domW, _, _) :: rest, cnt, acc) =
                  let
                    val m = valOf (avlFind cmpWeight (multMap, domW))
                    val rem = limit - cnt
                  in
                    case intWeightOrbit (cRows, domW, rem) of
                      E.Undetermined {reason, partial} =>
                        let
                          val extra = List.map (fn w => {weight = w, mult = m}) partial
                        in
                          E.Undetermined {reason = reason, partial = List.revAppend (acc, extra)}
                        end
                    | E.Decided orb =>
                        let
                          val entries = List.map (fn w => {weight = w, mult = m}) orb
                        in
                          expandAll (rest, cnt + List.length orb, List.revAppend (entries, acc))
                        end
                  end
          in
            expandAll (sorted, 0, [])
          end
    end

  fun allWeights (bdg : budget) (rd : root_datum, lambda : weight)
      : (weight_mult list, weight_mult list) E.decision =
    let
      val () = requireDominant ("LieReps.allWeights", rd, lambda)
      val ctx = mkRepCtx rd
    in
      allWeightsCtx bdg (ctx, lambda)
    end

  (* ---- 3. Formal decompositions `rep_decomp` ---- *)

  fun addToMap (mp : (weight, IntInf.int) avl, w : weight, delta : IntInf.int) : (weight, IntInf.int) avl =
    if delta = z0 then mp
    else
      let
        val cur = Option.getOpt (avlFind cmpWeight (mp, w), z0)
        val nxt = IntInf.+ (cur, delta)
      in
        if nxt = z0 then avlDelete cmpWeight (mp, w)
        else avlInsert cmpWeight (mp, w, nxt)
      end

  fun mapToDecomp (rd : root_datum, mp : (weight, IntInf.int) avl) : rep_decomp =
    {rootDatum = rd, summands = List.rev (avlToList mp [])}

  fun decompToMap (oper : string, d : rep_decomp) : (weight, IntInf.int) avl =
    let val rd = #rootDatum d in
      List.foldl (fn ((w, m), mp) =>
        let val () = requireDominant (oper, rd, w) in
          addToMap (mp, w, m)
        end) Leaf (#summands d)
    end

  fun canonicalizeDecomp (oper : string, d : rep_decomp) : rep_decomp =
    mapToDecomp (#rootDatum d, decompToMap (oper, d))

  fun highestWeightDecomp (rd : root_datum, lambda : weight) : rep_decomp =
    let val () = requireDominant ("LieReps.highestWeightDecomp", rd, lambda) in
      {rootDatum = rd, summands = [(lambda, z1)]}
    end

  fun decompDim (d : rep_decomp) : IntInf.int =
    let
      val rd = #rootDatum d
      val ctx = mkRepCtx rd
    in
      List.foldl (fn ((w, m), acc) =>
        let val () = requireDominant ("LieReps.decompDim", rd, w) in
          if m = z0 then acc
          else IntInf.+ (acc, IntInf.* (m, weylDimensionCtx (ctx, w)))
        end) z0 (#summands d)
    end

  fun decompAdd (d1 : rep_decomp, d2 : rep_decomp) : rep_decomp =
    let
      val rd1 = #rootDatum d1
      val rd2 = #rootDatum d2
      val () =
        if not (sameRootDatum (rd1, rd2)) then
          E.raiseError (E.Domain, "LieReps.decompAdd", "decompositions belong to different root data")
        else ()
      val mp1 = decompToMap ("LieReps.decompAdd", d1)
      val mp2 =
        List.foldl (fn ((w, m), mp) =>
          let val () = requireDominant ("LieReps.decompAdd", rd1, w) in
            addToMap (mp, w, m)
          end) mp1 (#summands d2)
    in
      mapToDecomp (rd1, mp2)
    end

  fun decompScale (k : IntInf.int, d : rep_decomp) : rep_decomp =
    let
      val rd = #rootDatum d
      val mp = decompToMap ("LieReps.decompScale", d)
    in
      if k = z0 then {rootDatum = rd, summands = []}
      else
        let
          val scaled =
            List.foldl (fn ((w, m), acc) => addToMap (acc, w, IntInf.* (k, m)))
              Leaf (avlToList mp [])
        in
          mapToDecomp (rd, scaled)
        end
    end

  fun decompEqual (d1 : rep_decomp, d2 : rep_decomp) : bool =
    if not (sameRootDatum (#rootDatum d1, #rootDatum d2)) then false
    else
      let
        val s1 = #summands (canonicalizeDecomp ("LieReps.decompEqual", d1))
        val s2 = #summands (canonicalizeDecomp ("LieReps.decompEqual", d2))
        fun lp ([], []) = true
          | lp ((w1, m1) :: r1, (w2, m2) :: r2) =
              m1 = m2 andalso weightEq (w1, w2) andalso lp (r1, r2)
          | lp _ = false
      in
        lp (s1, s2)
      end

  fun dualDecomp (d : rep_decomp) : rep_decomp =
    let
      val rd = #rootDatum d
      val ctx = mkRepCtx rd
      val mp = decompToMap ("LieReps.dualDecomp", d)
      val dualMp =
        List.foldl (fn ((w, m), acc) => addToMap (acc, dualWeightCtx (ctx, w), m))
          Leaf (avlToList mp [])
    in
      mapToDecomp (rd, dualMp)
    end

  (* ---- 4. Brauer-Klimyk tensor product, Adams operations, Sym/Ext powers, and plethysm ---- *)

  fun tensorPairCtx (bdg : budget)
      (ctx : rep_ctx, lam : weight, mu : weight,
       wtCache : (weight, weight_mult list) avl)
      : ((weight, IntInf.int) avl * (weight, weight_mult list) avl, rep_decomp) E.decision =
    let
      val rk = #rk ctx
      val rd = #rd ctx
      val cRows = #cRows ctx
    in
      if rk = 0 then
        E.Decided (avlInsert cmpWeight (Leaf, zeroWeight 0, z1), wtCache)
      else
        let
          val dLam = weylDimensionCtx (ctx, lam)
          val dMu = weylDimensionCtx (ctx, mu)
          val (small, big) = if IntInf.<= (dLam, dMu) then (lam, mu) else (mu, lam)
          val wtsDec =
            case avlFind cmpWeight (wtCache, small) of
              SOME ws => E.Decided (ws, wtCache)
            | NONE =>
                (case allWeightsCtx bdg (ctx, small) of
                   E.Undetermined {reason, ...} =>
                     E.Undetermined {reason = reason, partial = {rootDatum = rd, summands = []}}
                 | E.Decided ws => E.Decided (ws, avlInsert cmpWeight (wtCache, small, ws)))
        in
          case wtsDec of
            E.Undetermined u => E.Undetermined u
          | E.Decided (ws, cache') =>
              let
                val rho = Vector.tabulate (rk, fn _ => z1)
                val bigPlusRho = wtAdd (big, rho)
                val resMp =
                  List.foldl (fn ({weight = nu, mult = mNu}, acc) =>
                    let val shifted = wtAdd (nu, bigPlusRho) in
                      case dominantWithSign (cRows, shifted) of
                        NONE => acc
                      | SOME (domV, sgn) =>
                          let val gamma = wtSub (domV, rho) in
                            addToMap (acc, gamma, IntInf.* (sgn, mNu))
                          end
                    end) Leaf ws
              in
                E.Decided (resMp, cache')
              end
        end
    end

  fun tensorProductWeights (bdg : budget) (rd : root_datum, lambda : weight, mu : weight)
      : (rep_decomp, rep_decomp) E.decision =
    let
      val () = requireDominant ("LieReps.tensorProductWeights", rd, lambda)
      val () = requireDominant ("LieReps.tensorProductWeights", rd, mu)
      val ctx = mkRepCtx rd
    in
      case tensorPairCtx bdg (ctx, lambda, mu, Leaf) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (mp, _) => E.Decided (mapToDecomp (rd, mp))
    end

  fun tensorProductCtx (bdg : budget)
      (ctx : rep_ctx, d1 : rep_decomp, d2 : rep_decomp,
       wtCache : (weight, weight_mult list) avl)
      : (rep_decomp * (weight, weight_mult list) avl, rep_decomp) E.decision =
    let
      val rd = #rd ctx
      val s1 = #summands (canonicalizeDecomp ("LieReps.tensorProduct", d1))
      val s2 = #summands (canonicalizeDecomp ("LieReps.tensorProduct", d2))
      fun outer ([], accMp, cache) = E.Decided (mapToDecomp (rd, accMp), cache)
        | outer ((w1, m1) :: r1, accMp, cache) =
            let
              fun inner ([], mpA, cA) = outer (r1, mpA, cA)
                | inner ((w2, m2) :: r2, mpA, cA) =
                    let val m12 = IntInf.* (m1, m2) in
                      if m12 = z0 then inner (r2, mpA, cA)
                      else
                        case tensorPairCtx bdg (ctx, w1, w2, cA) of
                          E.Undetermined {reason, ...} =>
                            E.Undetermined {reason = reason, partial = mapToDecomp (rd, mpA)}
                        | E.Decided (pairMp, cA') =>
                            let
                              val mpA' =
                                List.foldl (fn ((g, mg), a) => addToMap (a, g, IntInf.* (m12, mg)))
                                  mpA (avlToList pairMp [])
                            in
                              inner (r2, mpA', cA')
                            end
                    end
            in
              inner (s2, accMp, cache)
            end
    in
      outer (s1, Leaf, wtCache)
    end

  fun tensorProduct (bdg : budget) (d1 : rep_decomp, d2 : rep_decomp)
      : (rep_decomp, rep_decomp) E.decision =
    let
      val rd1 = #rootDatum d1
      val rd2 = #rootDatum d2
      val () =
        if not (sameRootDatum (rd1, rd2)) then
          E.raiseError (E.Domain, "LieReps.tensorProduct", "decompositions belong to different root data")
        else ()
      val ctx = mkRepCtx rd1
    in
      case tensorProductCtx bdg (ctx, d1, d2, Leaf) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (res, _) => E.Decided res
    end

  (* Peel highest weights from a Weyl-invariant dominant-weight map `remDom` into irreducible summands. *)
  fun peelDominantMap (bdg : budget)
      (ctx : rep_ctx, remDomInit : (weight, IntInf.int) avl, requireNonNeg : bool, oper : string)
      : (rep_decomp, rep_decomp) E.decision =
    let
      val rd = #rd ctx
      val twoRhoV = #twoRhoV ctx
      val limit = #maxWeightDim bdg

      fun pickMax (mp : (weight, IntInf.int) avl) : (weight * IntInf.int) option =
        let
          fun better ((w1, h1), (w2, h2)) =
            case IntInf.compare (h1, h2) of
              GREATER => true
            | LESS => false
            | EQUAL => cmpWeight (w1, w2) = GREATER
          fun scan (Leaf, best) = best
            | scan (Node (_, w, m, l, r), best) =
                let
                  val h = wtDot (w, twoRhoV)
                  val b1 = scan (l, best)
                  val b2 =
                    case b1 of
                      NONE => SOME (w, m, h)
                    | SOME (bw, _, bh) => if better ((w, h), (bw, bh)) then SOME (w, m, h) else b1
                in
                  scan (r, b2)
                end
        in
          Option.map (fn (w, m, _) => (w, m)) (scan (mp, NONE))
        end

      fun loop (remDom, resMp, steps) =
        case pickMax remDom of
          NONE => E.Decided (mapToDecomp (rd, resMp))
        | SOME (gamma, c) =>
            if requireNonNeg andalso IntInf.< (c, z0) then
              E.raiseError (E.Domain, oper,
                "projected weight multiplicity became negative; invalid branching projection matrix")
            else if steps >= limit then
              E.Undetermined {
                reason = oper ^ " peeling steps exceeded maxWeightDim (" ^ Int.toString limit ^ ")",
                partial = mapToDecomp (rd, resMp)
              }
            else
              case dominantWeightsCtx bdg (ctx, gamma, NONE) of
                E.Undetermined {reason, ...} =>
                  E.Undetermined {reason = reason, partial = mapToDecomp (rd, resMp)}
              | E.Decided (domList, multMap) =>
                  let
                    val remDom' =
                      List.foldl (fn ((nu, _, _), mp) =>
                        let val mNu = valOf (avlFind cmpWeight (multMap, nu)) in
                          addToMap (mp, nu, IntInf.~ (IntInf.* (c, mNu)))
                        end) remDom domList
                    val resMp' = addToMap (resMp, gamma, c)
                  in
                    if avlSize remDom' > limit then
                      E.Undetermined {
                        reason = oper ^ " active dominant weights exceeded maxWeightDim (" ^ Int.toString limit ^ ")",
                        partial = mapToDecomp (rd, resMp')
                      }
                    else
                      loop (remDom', resMp', steps + 1)
                  end
    in
      loop (remDomInit, Leaf, 0)
    end

  fun adamsOperation (bdg : budget) (d : rep_decomp, k : int)
      : (rep_decomp, rep_decomp) E.decision =
    if k < 1 then
      E.raiseError (E.Domain, "LieReps.adamsOperation", "Adams operator index k must be >= 1")
    else
      let
        val rd = #rootDatum d
        val canon = canonicalizeDecomp ("LieReps.adamsOperation", d)
      in
        if k = 1 orelse List.null (#summands canon) then E.Decided canon
        else
          let
            val ctx = mkRepCtx rd
            val kz = zi k
            fun buildRem ([], mp) = E.Decided mp
              | buildRem ((lam, mLam) :: rest, mp) =
                  case dominantWeightsCtx bdg (ctx, lam, NONE) of
                    E.Undetermined {reason, ...} =>
                      E.Undetermined {reason = reason, partial = {rootDatum = rd, summands = []}}
                  | E.Decided (domList, multMap) =>
                      let
                        val mp' =
                          List.foldl (fn ((mu, _, _), acc) =>
                            let
                              val mMu = valOf (avlFind cmpWeight (multMap, mu))
                              val scaledW = wtScale (kz, mu)
                            in
                              addToMap (acc, scaledW, IntInf.* (mLam, mMu))
                            end) mp domList
                      in
                        buildRem (rest, mp')
                      end
          in
            case buildRem (#summands canon, Leaf) of
              E.Undetermined u => E.Undetermined u
            | E.Decided remDom =>
                peelDominantMap bdg (ctx, remDom, false, "LieReps.adamsOperation")
          end
      end

  fun decompDivExact (d : rep_decomp, divisor : IntInf.int) : rep_decomp =
    {
      rootDatum = #rootDatum d,
      summands = List.mapPartial (fn (w, m) =>
        let val q = IntInf.quot (m, divisor) in
          if q = z0 then NONE else SOME (w, q)
        end) (#summands d)
    }

  (* Newton identity power builder: isExt = false for Sym^k, isExt = true for Lambda^k. *)
  fun newtonPower (bdg : budget) (d : rep_decomp, k : int, isExt : bool, oper : string)
      : (rep_decomp, rep_decomp) E.decision =
    if k < 0 then
      E.raiseError (E.Domain, oper, "power exponent k must be non-negative")
    else
      let
        val rd = #rootDatum d
        val rk = RootDatum.rank rd
        val canon = canonicalizeDecomp (oper, d)
      in
        if k = 0 then E.Decided (highestWeightDecomp (rd, zeroWeight rk))
        else if k = 1 then E.Decided canon
        else if List.null (#summands canon) then E.Decided {rootDatum = rd, summands = []}
        else
          let
            val ctx = mkRepCtx rd
            fun computePsi (j, acc) =
              if j > k then E.Decided (Vector.fromList (List.rev acc))
              else
                case adamsOperation bdg (canon, j) of
                  E.Undetermined u => E.Undetermined u
                | E.Decided pj => computePsi (j + 1, pj :: acc)
          in
            case computePsi (1, []) of
              E.Undetermined u => E.Undetermined u
            | E.Decided psis =>
                let
                  val p0 = highestWeightDecomp (rd, zeroWeight rk)
                  fun buildM (m, prevRev, wtCache) =
                    if m > k then E.Decided (List.hd prevRev)
                    else
                      let
                        val prevVec = Vector.fromList (List.rev prevRev) (* index 0..m-1 *)
                        fun sumJ (j, accDecomp, cA) =
                          if j > m then E.Decided (accDecomp, cA)
                          else
                            let
                              val psiJ = Vector.sub (psis, j - 1)
                              val prevMJ = Vector.sub (prevVec, m - j)
                            in
                              case tensorProductCtx bdg (ctx, psiJ, prevMJ, cA) of
                                E.Undetermined {reason, ...} =>
                                  E.Undetermined {reason = reason, partial = List.hd prevRev}
                              | E.Decided (prod, cA') =>
                                  let
                                    val signedProd =
                                      if isExt andalso (j mod 2 = 0) then decompScale (zm1, prod)
                                      else prod
                                  in
                                    sumJ (j + 1, decompAdd (accDecomp, signedProd), cA')
                                  end
                            end
                      in
                        case sumJ (1, {rootDatum = rd, summands = []}, wtCache) of
                          E.Undetermined u => E.Undetermined u
                        | E.Decided (total, wtCache') =>
                            buildM (m + 1, decompDivExact (total, zi m) :: prevRev, wtCache')
                      end
                in
                  buildM (2, [canon, p0], Leaf)
                end
          end
      end

  fun symmetricPower (bdg : budget) (d : rep_decomp, k : int)
      : (rep_decomp, rep_decomp) E.decision =
    newtonPower bdg (d, k, false, "LieReps.symmetricPower")

  fun exteriorPower (bdg : budget) (d : rep_decomp, k : int)
      : (rep_decomp, rep_decomp) E.decision =
    newtonPower bdg (d, k, true, "LieReps.exteriorPower")

  fun factIntInf (n : int) : IntInf.int =
    let
      fun lp (i, acc) = if i > n then acc else lp (i + 1, IntInf.* (acc, zi i))
    in
      lp (2, z1)
    end

  fun zMuValue (mu : int list) : IntInf.int =
    let
      fun group ([], acc) = acc
        | group (x :: xs, acc) =
            let
              fun count (c, rest) =
                case rest of
                  y :: ys => if y = x then count (c + 1, ys) else (c, rest)
                | [] => (c, [])
              val (m, rest) = count (1, xs)
              fun powI (base, e, a) = if e <= 0 then a else powI (base, e - 1, IntInf.* (a, base))
              val factor = IntInf.* (powI (zi x, m, z1), factIntInf m)
            in
              group (rest, IntInf.* (acc, factor))
            end
    in
      group (mu, z1)
    end

  fun plethysm (bdg : budget) (d : rep_decomp, partition : int list)
      : (rep_decomp, rep_decomp) E.decision =
    if not (SymRep.isPartition partition) then
      E.raiseError (E.Domain, "LieReps.plethysm",
        "partition must be weakly decreasing with strictly positive parts")
    else
      let
        val rd = #rootDatum d
        val rk = RootDatum.rank rd
        val canon = canonicalizeDecomp ("LieReps.plethysm", d)
        val n = SymRep.partitionWeight partition
      in
        if n = 0 then E.Decided (highestWeightDecomp (rd, zeroWeight rk))
        else if n = 1 then E.Decided canon
        else if List.null (#summands canon) then E.Decided {rootDatum = rd, summands = []}
        else if partition = [n] then symmetricPower bdg (canon, n)
        else if List.all (fn x => x = 1) partition then exteriorPower bdg (canon, n)
        else
          let
            val parts = SymRep.partitions n
          in
            if List.length parts > #maxWeightDim bdg then
              E.Undetermined {
                reason = "partition count for plethysm exceeded maxWeightDim",
                partial = {rootDatum = rd, summands = []}
              }
            else
              let
                val ctx = mkRepCtx rd
                val nFact = factIntInf n
                (* Precompute psi^1..psi^n *)
                fun computePsi (j, acc) =
                  if j > n then E.Decided (Vector.fromList (List.rev acc))
                  else
                    case adamsOperation bdg (canon, j) of
                      E.Undetermined u => E.Undetermined u
                    | E.Decided pj => computePsi (j + 1, pj :: acc)
              in
                case computePsi (1, []) of
                  E.Undetermined u => E.Undetermined u
                | E.Decided psis =>
                    let
                      val triv = highestWeightDecomp (rd, zeroWeight rk)
                      fun evalCycleType (mu : int list, wtCache) =
                        let
                          fun lp ([], cur, cA) = E.Decided (cur, cA)
                            | lp (p :: ps, cur, cA) =
                                case tensorProductCtx bdg (ctx, cur, Vector.sub (psis, p - 1), cA) of
                                  E.Undetermined u => E.Undetermined u
                                | E.Decided (nxt, cA') => lp (ps, nxt, cA')
                        in
                          case mu of
                            [] => E.Decided (triv, wtCache)
                          | p :: ps => lp (ps, Vector.sub (psis, p - 1), wtCache)
                        end

                      fun sumParts ([], accDecomp, _) =
                            E.Decided (decompDivExact (accDecomp, nFact))
                        | sumParts (mu :: rest, accDecomp, wtCache) =
                            let val chiVal = SymRep.murnaghanNakayama (partition, mu) in
                              if chiVal = z0 then sumParts (rest, accDecomp, wtCache)
                              else
                                let
                                  val classSz = IntInf.quot (nFact, zMuValue mu)
                                  val coeff = IntInf.* (classSz, chiVal)
                                in
                                  case evalCycleType (mu, wtCache) of
                                    E.Undetermined {reason, ...} =>
                                      E.Undetermined {reason = reason, partial = accDecomp}
                                  | E.Decided (psiMu, wtCache') =>
                                      let val term = decompScale (coeff, psiMu) in
                                        sumParts (rest, decompAdd (accDecomp, term), wtCache')
                                      end
                                end
                            end
                    in
                      sumParts (parts, {rootDatum = rd, summands = []}, Leaf)
                    end
              end
          end
      end

  (* ---- 5. Regular & maximal subalgebra embeddings and branching rules ---- *)

  (* Find first bijection pi : {0..n-1} -> {0..n-1} with C1[i, j] = C2[pi(i), pi(j)]. *)
  fun findCartanIso (c1 : IntMat.t, c2 : IntMat.t) : int vector option =
    let
      val r = IntMat.rows c1
    in
      if r <> IntMat.rows c2 then NONE
      else if r = 0 then SOME (Vector.fromList [])
      else
        let
          fun vSig (mat, i) =
            let
              val pairs =
                List.tabulate (r, fn j =>
                  (IntInf.toInt (IntMat.sub (mat, i, j)),
                   IntInf.toInt (IntMat.sub (mat, j, i))))
              fun cmpP ((a1, b1), (a2, b2)) =
                case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord
            in
              ListSort.sort cmpP pairs
            end
          val s1 = Vector.tabulate (r, fn i => vSig (c1, i))
          val s2 = Vector.tabulate (r, fn i => vSig (c2, i))
          fun search (pos, assignedRev, used) =
            if pos >= r then SOME (Vector.fromList (List.rev assignedRev))
            else
              let
                val aVec = Vector.fromList (List.rev assignedRev)
                val targetSig = Vector.sub (s1, pos)
                fun fits cand =
                  not (Vector.sub (used, cand))
                  andalso Vector.sub (s2, cand) = targetSig
                  andalso
                    let
                      fun chk k =
                        if k >= pos then true
                        else
                          let val prevImg = Vector.sub (aVec, k) in
                            IntMat.sub (c2, prevImg, cand) = IntMat.sub (c1, k, pos)
                            andalso IntMat.sub (c2, cand, prevImg) = IntMat.sub (c1, pos, k)
                            andalso chk (k + 1)
                          end
                    in
                      chk 0
                    end
                fun tryCand cand =
                  if cand >= r then NONE
                  else if fits cand then
                    let
                      val used' = Vector.tabulate (r, fn k => k = cand orelse Vector.sub (used, k))
                    in
                      case search (pos + 1, cand :: assignedRev, used') of
                        SOME sol => SOME sol
                      | NONE => tryCand (cand + 1)
                    end
                  else tryCand (cand + 1)
              in
                tryCand 0
              end
        in
          search (0, [], Vector.tabulate (r, fn _ => false))
        end
    end

  fun connectedComponents (cmat : IntMat.t) : int list list =
    let
      val r = IntMat.rows cmat
      fun bfs ([], vis, comp) = (vis, ListSort.sort Int.compare comp)
        | bfs (u :: qs, vis, comp) =
            let
              fun scan (v, qA, vA, cA) =
                if v >= r then (qA, vA, cA)
                else if v <> u andalso not (Vector.sub (vA, v))
                        andalso IntMat.sub (cmat, u, v) <> z0 then
                  let val vA' = Vector.tabulate (r, fn k => k = v orelse Vector.sub (vA, k)) in
                    scan (v + 1, v :: qA, vA', v :: cA)
                  end
                else scan (v + 1, qA, vA, cA)
              val (qs', vis', comp') = scan (0, qs, vis, comp)
            in
              bfs (qs', vis', comp')
            end
      fun lp (i, vis, acc) =
        if i >= r then List.rev acc
        else if Vector.sub (vis, i) then lp (i + 1, vis, acc)
        else
          let
            val vis0 = Vector.tabulate (r, fn k => k = i orelse Vector.sub (vis, k))
            val (vis1, comp) = bfs ([i], vis0, [i])
          in
            lp (i + 1, vis1, comp :: acc)
          end
    in
      lp (0, Vector.tabulate (r, fn _ => false), [])
    end

  fun isSmallPrime (n : IntInf.int) : bool =
    n = z2 orelse n = zi 3 orelse n = zi 5 orelse n = zi 7

  (* Build a canonicalized subalgebra_embedding from a list of (rootWt, corootSimp) pairs of `parent`. *)
  fun buildRegularEmbedding
      (parent : root_datum,
       rk : int,
       pairs : (weight * weight) list,
       tag : string) : subalgebra_embedding option =
    let
      val s = List.length pairs
    in
      if s = 0 then NONE
      else
        let
          val pVec = Vector.fromList pairs
          val cSubRaw =
            IntMat.tabulate (s, s, fn (u, v) =>
              wtDot (#1 (Vector.sub (pVec, u)), #2 (Vector.sub (pVec, v))))
          val cartRaw = Cartan.fromCartanMatrix cSubRaw
          val canonName = Cartan.canonicalizeName (Cartan.name cartRaw)
          val cartCanon = Cartan.fromName canonName
          val subDatum = RootDatum.fromCartan LieBudget.default (cartCanon, RootDatum.SC)
          val cCanon = RootDatum.cartanMatrix subDatum
          val piOpt = findCartanIso (cCanon, cSubRaw)
          val (finalSub, projMat, nameStr) =
            case piOpt of
              SOME pi =>
                let
                  val pMat =
                    IntMat.tabulate (rk, s, fn (i, u) =>
                      Vector.sub (#2 (Vector.sub (pVec, Vector.sub (pi, u))), i))
                in
                  (subDatum, pMat, Cartan.formatName canonName)
                end
            | NONE =>
                let
                  val subRaw = RootDatum.fromCartan LieBudget.default (cartRaw, RootDatum.SC)
                  val pMat =
                    IntMat.tabulate (rk, s, fn (i, u) =>
                      Vector.sub (#2 (Vector.sub (pVec, u)), i))
                in
                  (subRaw, pMat, Cartan.formatName (Cartan.name cartRaw))
                end
        in
          SOME {
            parent = parent,
            sub = finalSub,
            projMatrix = projMat,
            isRegular = true,
            label = nameStr ^ " (" ^ tag ^ ")"
          }
        end
    end

  fun regularSubalgebraEmbeddings (rd : root_datum) : subalgebra_embedding list =
    let
      val rk = RootDatum.rank rd
    in
      if rk < 2 then []
      else
        let
          val ctx = mkRepCtx rd
          val cmat = #cmat ctx
          val posSimple = #posSimple ctx
          val posWt = #posWt ctx
          val posCR = #posCoroot ctx
          val nPos = #nPos ctx
          val comps = connectedComponents cmat

          fun simplePair idx = (Vector.sub (posWt, idx), Vector.sub (posCR, idx))

          (* Find the highest root index supported inside vertex set `vs`. *)
          fun highestRootOfComp (vs : int list) : int =
            let
              val inComp = Vector.tabulate (rk, fn i => List.exists (fn v => v = i) vs)
              fun supported sc =
                let
                  fun lp i =
                    if i >= rk then true
                    else (Vector.sub (sc, i) = z0 orelse Vector.sub (inComp, i)) andalso lp (i + 1)
                in
                  lp 0
                end
              fun scan (a, bestIdx, bestHt) =
                if a >= nPos then bestIdx
                else
                  let val sc = Vector.sub (posSimple, a) in
                    if not (supported sc) then scan (a + 1, bestIdx, bestHt)
                    else
                      let val ht = vecSum sc in
                        if IntInf.> (ht, bestHt) then scan (a + 1, a, ht)
                        else scan (a + 1, bestIdx, bestHt)
                      end
                  end
            in
              scan (0, List.hd vs, z0)
            end

          fun forComponent (vs : int list, acc : (string * subalgebra_embedding) list) =
            let
              val otherIdxs =
                let
                  fun lp (i, a) =
                    if i >= rk then List.rev a
                    else if List.exists (fn v => v = i) vs then lp (i + 1, a)
                    else lp (i + 1, i :: a)
                in
                  lp (0, [])
                end
              val otherPairs = List.map simplePair otherIdxs
              val thIdx = highestRootOfComp vs
              val thSimple = Vector.sub (posSimple, thIdx)
              val negThPair = (wtNeg (Vector.sub (posWt, thIdx)), wtNeg (Vector.sub (posCR, thIdx)))

              fun addUnique (embOpt, kindKey, curAcc) =
                case embOpt of
                  NONE => curAcc
                | SOME emb =>
                    let
                      val key = kindKey ^ ":" ^ Cartan.formatName (RootDatum.cartanName (#sub emb))
                    in
                      if List.exists (fn (k, _) => k = key) curAcc then curAcc
                      else (key, emb) :: curAcc
                    end

              (* 1. Equal-rank Borel-de Siebenthal maximal subalgebras: delete node v with prime mark a_v *)
              val afterPrime =
                List.foldl (fn (vSkip, curAcc) =>
                  let val mark = Vector.sub (thSimple, vSkip) in
                    if not (isSmallPrime mark) then curAcc
                    else
                      let
                        val kept = List.map simplePair (List.filter (fn v => v <> vSkip) vs)
                        val allPairs = kept @ [negThPair] @ otherPairs
                        val embOpt = buildRegularEmbedding (rd, rk, allPairs, "regular")
                      in
                        addUnique (embOpt, "eq", curAcc)
                      end
                  end) acc vs

              (* 2. Maximal Levi regular subalgebras: delete node v with mark a_v = 1 from Delta *)
              val afterLevi =
                List.foldl (fn (vSkip, curAcc) =>
                  let val mark = Vector.sub (thSimple, vSkip) in
                    if mark <> z1 then curAcc
                    else
                      let
                        val kept = List.map simplePair (List.filter (fn v => v <> vSkip) vs)
                        val allPairs = kept @ otherPairs
                        val embOpt = buildRegularEmbedding (rd, rk, allPairs, "regular Levi")
                      in
                        addUnique (embOpt, "levi", curAcc)
                      end
                  end) afterPrime vs
            in
              afterLevi
            end

          val collected = List.foldl forComponent [] comps
        in
          List.rev (List.map #2 collected)
        end
    end

  (* Build special (non-regular / S-subalgebra) maximal embeddings for a single irreducible component. *)
  fun specialComponentEmbeddings
      (parent : root_datum,
       rk : int,
       ctx : rep_ctx,
       vs : int list,
       otherIdxs : int list) : subalgebra_embedding list =
    let
      val k = List.length vs
      val vVec = Vector.fromList vs
      val compCmat =
        IntMat.tabulate (k, k, fn (i, j) =>
          IntMat.sub (#cmat ctx, Vector.sub (vVec, i), Vector.sub (vVec, j)))
      val compCart = Cartan.fromCartanMatrix compCmat
      val compName = Cartan.canonicalizeName (Cartan.name compCart)

      (* Lift a local k x sLocal projection matrix (in canonical Bourbaki order of compCart)
         back to full parent rank rk x (sLocal + |otherIdxs|). *)
      fun liftSpecial (subNameStr : string, localProj : IntMat.t, labelTag : string)
          : subalgebra_embedding option =
        let
          val canonCompC = Cartan.cartanMatrix (Cartan.fromName compName)
        in
          case findCartanIso (canonCompC, compCmat) of
            NONE => NONE
          | SOME pi =>
              (* pi[canonIdx] = localIdx in 0..k-1, so parentIdx = vVec[pi[canonIdx]] *)
              let
                val sLocal = IntMat.cols localProj
                val nOther = List.length otherIdxs
                val otherCmat =
                  IntMat.tabulate (nOther, nOther, fn (i, j) =>
                    IntMat.sub (#cmat ctx, List.nth (otherIdxs, i), List.nth (otherIdxs, j)))
                val subLocalCart = Cartan.fromNameString subNameStr
                val subFullCart =
                  if nOther = 0 then subLocalCart
                  else Cartan.directSum (subLocalCart, Cartan.fromCartanMatrix otherCmat)
                val subDatum = RootDatum.fromCartan LieBudget.default (subFullCart, RootDatum.SC)
                val totalCols = sLocal + nOther
                (* Build inverse mapping from parentIdx -> SOME canonIdx *)
                fun findCanonForParent pIdx =
                  let
                    fun lp c =
                      if c >= k then NONE
                      else if Vector.sub (vVec, Vector.sub (pi, c)) = pIdx then SOME c
                      else lp (c + 1)
                  in
                    lp 0
                  end
                fun findOtherPos pIdx =
                  let
                    fun lp (pos, []) = NONE
                      | lp (pos, x :: xs) = if x = pIdx then SOME pos else lp (pos + 1, xs)
                  in
                    lp (0, otherIdxs)
                  end
                val fullProj =
                  IntMat.tabulate (rk, totalCols, fn (pRow, col) =>
                    if col < sLocal then
                      (case findCanonForParent pRow of
                         SOME cIdx => IntMat.sub (localProj, cIdx, col)
                       | NONE => z0)
                    else
                      (case findOtherPos pRow of
                         SOME oPos => if col = sLocal + oPos then z1 else z0
                       | NONE => z0))
              in
                SOME {
                  parent = parent,
                  sub = subDatum,
                  projMatrix = fullProj,
                  isRegular = false,
                  label = Cartan.formatName (RootDatum.cartanName subDatum) ^ " (" ^ labelTag ^ ")"
                }
              end
        end

      fun mkMat (rows : int list list) : IntMat.t =
        IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map zi r)) rows))

      (* Principal sl_2 embedding: projMatrix is the k x 1 column vector 2*rho_comp^v. *)
      fun principalSl2 () : subalgebra_embedding option =
        let
          val compRd = RootDatum.fromCartan LieBudget.default (Cartan.fromName compName, RootDatum.SC)
          val compCtx = mkRepCtx compRd
          val trv = #twoRhoV compCtx
          val pMat = IntMat.tabulate (k, 1, fn (i, _) => Vector.sub (trv, i))
        in
          liftSpecial ("A1", pMat, "special principal sl2")
        end

      val specs : subalgebra_embedding option list =
        case compName of
          [{family = Cartan.A, rank = 2, ...}] =>
            [principalSl2 ()]
        | [{family = Cartan.B, rank = 2, ...}] =>
            [principalSl2 ()]
        | [{family = Cartan.G, rank = 2, ...}] =>
            [principalSl2 ()]
        | [{family = Cartan.A, rank = 3, ...}] =>
            (* B2 (= C2 = sp4) < A3 (= sl4): rows (0,1), (1,0), (0,1) *)
            [liftSpecial ("B2", mkMat [[0, 1], [1, 0], [0, 1]], "special")]
        | [{family = Cartan.A, rank = n, ...}] =>
            if n >= 4 andalso n mod 2 = 0 then
              (* B_m < A_{2m} (so_{2m+1} < sl_{2m+1}), m = n div 2 >= 2 *)
              let
                val m = n div 2
                val pMat =
                  IntMat.tabulate (n, m, fn (i, j) =>
                    if i < m - 1 then (if j = i then z1 else z0)
                    else if i = m - 1 orelse i = m then (if j = m - 1 then z2 else z0)
                    else (if j = n - 1 - i then z1 else z0))
              in
                [liftSpecial ("B" ^ Int.toString m, pMat, "special")]
              end
            else if n >= 5 andalso n mod 2 = 1 then
              (* C_m < A_{2m-1} (sp_{2m} < sl_{2m}), m = (n + 1) div 2 >= 3 *)
              let
                val m = (n + 1) div 2
                val pMat =
                  IntMat.tabulate (n, m, fn (i, j) =>
                    let val idx = if i < m then i else n - 1 - i in
                      if j = idx then z1 else z0
                    end)
              in
                [liftSpecial ("C" ^ Int.toString m, pMat, "special")]
              end
            else []
        | [{family = Cartan.B, rank = 3, ...}] =>
            (* G2 < B3 (so7): rows (1,0), (0,1), (1,0) *)
            [liftSpecial ("G2", mkMat [[1, 0], [0, 1], [1, 0]], "special")]
        | [{family = Cartan.D, rank = n, ...}] =>
            if n >= 4 then
              (* B_{n-1} < D_n (so_{2n-1} < so_{2n}) via outer folding of spin nodes *)
              let
                val m = n - 1
                val pMat =
                  IntMat.tabulate (n, m, fn (i, j) =>
                    if i < m - 1 then (if j = i then z1 else z0)
                    else if j = m - 1 then z1
                    else z0)
              in
                [liftSpecial ("B" ^ Int.toString m, pMat, "special")]
              end
            else []
        | [{family = Cartan.E, rank = 6, ...}] =>
            (* F4 < E6 via outer involution of E6 *)
            [liftSpecial ("F4",
              mkMat [[0, 0, 0, 1],
                     [1, 0, 0, 0],
                     [0, 0, 1, 0],
                     [0, 1, 0, 0],
                     [0, 0, 1, 0],
                     [0, 0, 0, 1]], "special")]
        | _ => []
    in
      List.mapPartial (fn x => x) specs
    end

  fun maximalSubalgebraEmbeddings (rd : root_datum) : subalgebra_embedding list =
    let
      val regs = regularSubalgebraEmbeddings rd
      val rk = RootDatum.rank rd
    in
      if rk < 2 then regs
      else
        let
          val ctx = mkRepCtx rd
          val comps = connectedComponents (#cmat ctx)
          val specials =
            List.concat (List.map (fn vs =>
              let
                val otherIdxs =
                  let
                    fun lp (i, acc) =
                      if i >= rk then List.rev acc
                      else if List.exists (fn v => v = i) vs then lp (i + 1, acc)
                      else lp (i + 1, i :: acc)
                  in
                    lp (0, [])
                  end
              in
                specialComponentEmbeddings (rd, rk, ctx, vs, otherIdxs)
              end) comps)
        in
          regs @ specials
        end
    end

  fun branchWeightCtx (bdg : budget)
      (emb : subalgebra_embedding, parentCtx : rep_ctx, subCtx : rep_ctx, lambda : weight)
      : (rep_decomp, rep_decomp) E.decision =
    let
      val parent = #parent emb
      val sub = #sub emb
      val pMat = #projMatrix emb
      val rkP = #rk parentCtx
      val rkS = #rk subCtx
      val () =
        if IntMat.rows pMat <> rkP orelse IntMat.cols pMat <> rkS then
          E.raiseError (E.DimensionMismatch, "LieReps.branchWeight",
            "projection matrix dimensions do not match parent/subalgebra ranks")
        else ()
    in
      if rkS = 0 then
        let val dimP = weylDimensionCtx (parentCtx, lambda) in
          E.Decided {rootDatum = sub, summands = [(zeroWeight 0, dimP)]}
        end
      else
        case allWeightsCtx bdg (parentCtx, lambda) of
          E.Undetermined {reason, ...} =>
            E.Undetermined {reason = reason, partial = {rootDatum = sub, summands = []}}
        | E.Decided allWts =>
            let
              (* Project every weight w -> w * pMat and retain dominant weights of `sub`. *)
              val remDom =
                List.foldl (fn ({weight = w, mult = m}, mp) =>
                  let val wSub = intRowMulMat (w, pMat) in
                    if Vector.all (fn x => IntInf.>= (x, z0)) wSub then
                      addToMap (mp, wSub, m)
                    else mp
                  end) Leaf allWts
            in
              case peelDominantMap bdg (subCtx, remDom, true, "LieReps.branchWeight") of
                E.Undetermined u => E.Undetermined u
              | E.Decided res =>
                  let
                    val expDim = weylDimensionCtx (parentCtx, lambda)
                    val gotDim = decompDim res
                  in
                    if expDim = gotDim then E.Decided res
                    else E.raiseError (E.Domain, "LieReps.branchWeight",
                      "branched dimension " ^ IntInf.toString gotDim ^
                      " does not equal parent dimension " ^ IntInf.toString expDim ^
                      " (invalid projection matrix)")
                  end
            end
    end

  fun branchWeight (bdg : budget) (emb : subalgebra_embedding, lambda : weight)
      : (rep_decomp, rep_decomp) E.decision =
    let
      val parent = #parent emb
      val () = requireDominant ("LieReps.branchWeight", parent, lambda)
      val parentCtx = mkRepCtx parent
      val subCtx = mkRepCtx (#sub emb)
    in
      branchWeightCtx bdg (emb, parentCtx, subCtx, lambda)
    end

  fun branch (bdg : budget) (emb : subalgebra_embedding, d : rep_decomp)
      : (rep_decomp, rep_decomp) E.decision =
    let
      val parent = #parent emb
      val sub = #sub emb
      val () =
        if not (sameRootDatum (#rootDatum d, parent)) then
          E.raiseError (E.Domain, "LieReps.branch",
            "decomposition root datum does not match embedding parent")
        else ()
      val canon = canonicalizeDecomp ("LieReps.branch", d)
      val parentCtx = mkRepCtx parent
      val subCtx = mkRepCtx sub
      fun loop ([], acc) = E.Decided acc
        | loop ((lam, m) :: rest, acc) =
            case branchWeightCtx bdg (emb, parentCtx, subCtx, lam) of
              E.Undetermined {reason, ...} =>
                E.Undetermined {reason = reason, partial = acc}
            | E.Decided bLam =>
                loop (rest, decompAdd (acc, decompScale (m, bLam)))
    in
      loop (#summands canon, {rootDatum = sub, summands = []})
    end

  (* ---- 6. Explicit highest-weight, standard, and adjoint Lie algebra modules ---- *)

  fun ratToField (oper : string, ctx : 'k RC.field_ctx, q : Q.t) : 'k =
    let
      val r = #ring ctx
      val fromInt = #fromInt r
      val numK = fromInt (Q.num q)
      val denZ = Q.den q
    in
      if denZ = z1 then numK
      else
        let val denK = fromInt denZ in
          if #isZero r denK then
            E.raiseError (E.Domain, oper,
              "weight denominator " ^ IntInf.toString denZ ^ " is zero in base field characteristic")
          else #mul r (numK, #inv ctx denK)
        end
    end

  (* Convert fundamental-weight vector `lambda` (length rk) to Cartan functional vector `hwK` (length hDim)
     such that `simpleCoroots(rdL) * hwK^T = lambda^T`. *)
  fun weightToCartanFunctional
      (oper : string, ctx : 'k RC.field_ctx, rdL : root_datum, lambda : weight) : 'k vector =
    let
      val rk = RootDatum.rank rdL
      val hDim = RootDatum.dimension rdL
      val r = #ring ctx
      val z = #zero r
      val fromInt = #fromInt r
    in
      if rk = 0 then Vector.tabulate (hDim, fn _ => z)
      else if RootDatum.isSimplyConnected rdL andalso hDim = rk then
        Vector.map fromInt lambda
      else
        let
          val simpleCR = RootDatum.simpleCoroots rdL (* rk x hDim *)
          val scrRat = RatMat.fromIntMat simpleCR
          val rhs = RatMat.fromRows (Vector.fromList [Vector.map Q.fromIntInf lambda])
        in
          case RatMat.inverseImage (RatMat.transpose scrRat, rhs) of
            SOME sol =>
              let val row0 = Vector.sub (RatMat.toRows sol, 0) in
                Vector.map (fn q => ratToField (oper, ctx, q)) row0
              end
          | NONE =>
              E.raiseError (E.Domain, oper,
                "could not lift fundamental weight to Cartan basis of Lie algebra")
        end
    end

  fun highestWeightModule (bdg : budget) (l : 'k lie_alg, rd : root_datum, lambda : weight)
      : ('k hw_module, int) E.decision =
    let
      val () = requireDominant ("LieReps.highestWeightModule", rd, lambda)
      val fCtx = LieAlg.field l
      val rCtx = #ring fCtx
      val rk = RootDatum.rank rd
    in
      if rk = 0 then
        let
          val z = #zero rCtx
          val zMat = Vector.fromList [Vector.fromList [z]]
          val mats = Vector.tabulate (LieAlg.dim l, fn _ => zMat)
        in
          E.Decided {
            rootDatum = rd,
            field = fCtx,
            highestWeight = lambda,
            dim = 1,
            weights = Vector.fromList [lambda],
            actionMatrices = mats
          }
        end
      else
        let
          val rdL =
            case LieAlg.rootDatumOpt l of
              SOME d =>
                if sameCartan (d, rd) then d
                else E.raiseError (E.Domain, "LieReps.highestWeightModule",
                  "Lie algebra root datum does not match requested root datum")
            | NONE =>
                E.raiseError (E.Domain, "LieReps.highestWeightModule",
                  "explicit highest-weight module requires a Chevalley/split Lie algebra")
          val repCtx = mkRepCtx rd
          val maxDim = #maxWeightDim bdg
          val charZ = #characteristic rCtx
          val wDim = weylDimensionCtx (repCtx, lambda)
        in
          if charZ = z0 andalso IntInf.> (wDim, zi maxDim) then
            E.Undetermined {
              reason = "Weyl dimension " ^ IntInf.toString wDim ^
                       " exceeds maxWeightDim (" ^ Int.toString maxDim ^ ")",
              partial = if IntInf.> (wDim, zi 1000000000) then maxDim + 1 else IntInf.toInt wDim
            }
          else
            let
              val u = Uea.make bdg l
              val hwK = weightToCartanFunctional ("LieReps.highestWeightModule", fCtx, rdL, lambda)
            in
              case Uea.vermaQuotient bdg (u, hwK) of
                E.Undetermined uInfo => E.Undetermined uInfo
              | E.Decided vq =>
                  let
                    val posWt = #posWt repCtx
                    fun monoWeight (m : Uea.pbw_mono) : weight =
                      List.foldl (fn ((a, e), cur) =>
                        wtSub (cur, wtScale (zi e, Vector.sub (posWt, a)))) lambda m
                    val wts = Vector.map monoWeight (#basis vq)
                  in
                    E.Decided {
                      rootDatum = rd,
                      field = fCtx,
                      highestWeight = lambda,
                      dim = #dim vq,
                      weights = wts,
                      actionMatrices = #actionMatrices vq
                    }
                  end
            end
        end
    end

  fun standardHighestWeight (rd : root_datum) : weight =
    let
      val rk = RootDatum.rank rd
    in
      if rk = 0 then zeroWeight 0
      else
        case RootDatum.cartanName rd of
          [{family = Cartan.C, rank = 2, ...}] =>
            (* Preserve C_2 natural 4D symplectic omega_1 distinct from B_2 5D orthogonal omega_1. *)
            Vector.fromList [z1, z0]
        | _ =>
        let
          val ctx = mkRepCtx rd
          val cmat = #cmat ctx
          val comps = connectedComponents cmat
          val arr = Array.array (rk, z0)
          fun setComponent (vs : int list) =
            let
              val k = List.length vs
              val vVec = Vector.fromList vs
              val subC =
                IntMat.tabulate (k, k, fn (i, j) =>
                  IntMat.sub (cmat, Vector.sub (vVec, i), Vector.sub (vVec, j)))
              val subCart = Cartan.fromCartanMatrix subC
              val cname = Cartan.name subCart
              val chosenLocal =
                case cname of
                  [{family = Cartan.F, rank = 4, ...}] =>
                    (* Bourbaki F4: minimal 26D rep is omega_4 (0-based index 3) *)
                    (case findCartanIso (Cartan.cartanMatrix (Cartan.fromName cname), subC) of
                       SOME pi => Vector.sub (pi, 3)
                     | NONE => 0)
                | [{family = Cartan.E, rank = 7, ...}] =>
                    (* Bourbaki E7: minimal 56D rep is omega_7 (0-based index 6) *)
                    (case findCartanIso (Cartan.cartanMatrix (Cartan.fromName cname), subC) of
                       SOME pi => Vector.sub (pi, 6)
                     | NONE => 0)
                | [{family = Cartan.E, rank = 8, ...}] =>
                    (* Bourbaki E8: minimal 248D rep is omega_8 (0-based index 7) *)
                    (case findCartanIso (Cartan.cartanMatrix (Cartan.fromName cname), subC) of
                       SOME pi => Vector.sub (pi, 7)
                     | NONE => 0)
                | [_] =>
                    (* A_n, B_n, C_n, D_n, G_2, E_6: natural/minimal rep is Bourbaki omega_1 (index 0) *)
                    (case findCartanIso (Cartan.cartanMatrix (Cartan.fromName cname), subC) of
                       SOME pi => Vector.sub (pi, 0)
                     | NONE => 0)
                | _ =>
                    (* Fallback: fundamental weight with minimal Weyl dimension *)
                    let
                      fun scan (idx, bestIdx, bestDim) =
                        if idx >= k then bestIdx
                        else
                          let
                            val pIdx = Vector.sub (vVec, idx)
                            val ew = Vector.tabulate (rk, fn j => if j = pIdx then z1 else z0)
                            val d = weylDimensionCtx (ctx, ew)
                          in
                            if IntInf.< (d, bestDim) then scan (idx + 1, idx, d)
                            else scan (idx + 1, bestIdx, bestDim)
                          end
                      val w0 = Vector.tabulate (rk, fn j => if j = Vector.sub (vVec, 0) then z1 else z0)
                    in
                      scan (1, 0, weylDimensionCtx (ctx, w0))
                    end
            in
              Array.update (arr, Vector.sub (vVec, chosenLocal), z1)
            end
          val () = List.app setComponent comps
        in
          Array.vector arr
        end
    end

  fun standardModule (bdg : budget) (l : 'k lie_alg, rd : root_datum)
      : ('k hw_module, int) E.decision =
    highestWeightModule bdg (l, rd, standardHighestWeight rd)

  (* Adjoint module with left-action matrices A(e_i) where column j = [e_i, e_j],
     matching highestWeightModule: [A(x), A(y)] = A([x, y]) and A(h) e_alpha = +alpha(h) e_alpha. *)
  fun adjointModule (l : 'k lie_alg, rd : root_datum) : 'k hw_module =
    let
      val fCtx = LieAlg.field l
      val d = LieAlg.dim l
      val rk = RootDatum.rank rd
      val rdL =
        case LieAlg.rootDatumOpt l of
          SOME dl =>
            if sameCartan (dl, rd) then dl
            else E.raiseError (E.Domain, "LieReps.adjointModule",
              "Lie algebra root datum does not match requested root datum")
        | NONE =>
            E.raiseError (E.Domain, "LieReps.adjointModule",
              "adjointModule requires a Chevalley/split Lie algebra")
      val nPos = RootDatum.numPosRoots rdL
      val hDim = RootDatum.dimension rdL
      val () =
        if d <> 2 * nPos + hDim then
          E.raiseError (E.DimensionMismatch, "LieReps.adjointModule",
            "Lie algebra dimension does not match Chevalley basis size 2*N + dim")
        else ()
      val repCtx = mkRepCtx rd
      val posWt = #posWt repCtx
      val tbl = LieAlg.structureConstants l
      (* Left-action matrix A(e_i): entry (row, col) = row-th coordinate of [e_i, e_col]. *)
      val actionMats =
        Vector.tabulate (d, fn i =>
          let val rowI = Vector.sub (tbl, i) in
            Vector.tabulate (d, fn rIdx =>
              Vector.tabulate (d, fn cIdx =>
                Vector.sub (Vector.sub (rowI, cIdx), rIdx)))
          end)
      val zWt = zeroWeight rk
      val wts =
        Vector.tabulate (d, fn idx =>
          if idx < nPos then wtNeg (Vector.sub (posWt, idx))
          else if idx < nPos + hDim then zWt
          else Vector.sub (posWt, idx - nPos - hDim))
      val hw =
        if rk = 0 then zWt
        else
          case RootSys.highestRootIndex (RootDatum.rootSystem rd) of
            SOME thIdx => Vector.sub (posWt, thIdx)
          | NONE =>
              (* Reducible semisimple: pick maximum dominant root weight *)
              let
                val twoRhoV = #twoRhoV repCtx
                fun scan (a, bestW, bestH) =
                  if a >= #nPos repCtx then bestW
                  else
                    let val w = Vector.sub (posWt, a) in
                      if Vector.all (fn x => IntInf.>= (x, z0)) w then
                        let val h = wtDot (w, twoRhoV) in
                          if IntInf.> (h, bestH) then scan (a + 1, w, h)
                          else scan (a + 1, bestW, bestH)
                        end
                      else scan (a + 1, bestW, bestH)
                    end
              in
                scan (0, zWt, zm1)
              end
    in
      {
        rootDatum = rd,
        field = fCtx,
        highestWeight = hw,
        dim = d,
        weights = wts,
        actionMatrices = actionMats
      }
    end

  (* ---- 7. Littelmann LS-path / Kashiwara crystal graphs B(lambda) ---- *)

  (* Piecewise-linear path on [0, 1] represented canonically as segments `(duration, velocity)`
     with positive rational durations summing to 1 and strictly distinct consecutive integral velocities. *)
  type ls_path = (Q.t * weight) list

  fun cmpPath ([], []) : order = EQUAL
    | cmpPath ([], _ :: _) = LESS
    | cmpPath (_ :: _, []) = GREATER
    | cmpPath ((t1, v1) :: r1, (t2, v2) :: r2) =
        case Q.compare (t1, t2) of
          EQUAL =>
            (case cmpWeight (v1, v2) of
               EQUAL => cmpPath (r1, r2)
             | ord => ord)
        | ord => ord

  fun canonicalizePath (segs : ls_path) : ls_path =
    let
      fun lp ([], acc) = List.rev acc
        | lp ((t, v) :: rest, acc) =
            if Q.<= (t, Q.zero) then lp (rest, acc)
            else
              case acc of
                [] => lp (rest, [(t, v)])
              | (t0, v0) :: accRest =>
                  if weightEq (v, v0) then lp (rest, (Q.+ (t0, t), v0) :: accRest)
                  else lp (rest, (t, v) :: (t0, v0) :: accRest)
    in
      lp (segs, [])
    end

  fun pathEndpoint (rk : int, segs : ls_path) : weight =
    Vector.tabulate (rk, fn j =>
      let
        val sumQ =
          List.foldl (fn ((t, v), acc) =>
            Q.+ (acc, Q.* (t, Q.fromIntInf (Vector.sub (v, j))))) Q.zero segs
      in
        Q.num sumQ
      end)

  fun pathHeights (i0 : int, segs : ls_path) : Q.t vector =
    let
      fun lp ([], _, acc) = Vector.fromList (List.rev acc)
        | lp ((t, v) :: rest, cur, acc) =
            let val nxt = Q.+ (cur, Q.* (t, Q.fromIntInf (Vector.sub (v, i0)))) in
              lp (rest, nxt, nxt :: acc)
            end
    in
      lp (segs, Q.zero, [Q.zero])
    end

  fun pathMinHeight (ys : Q.t vector) : Q.t =
    let
      val n = Vector.length ys
      fun lp (k, curMin) =
        if k >= n then curMin
        else lp (k + 1, Q.min (curMin, Vector.sub (ys, k)))
    in
      lp (1, Vector.sub (ys, 0))
    end

  (* Exact Littelmann lowering operator f_i (0-based simple index i0 = i - 1) on an LS-path. *)
  fun applyLittelmannF (cRows : weight vector, i0 : int, segs : ls_path) : ls_path option =
    let
      val segVec = Vector.fromList segs
      val m = Vector.length segVec
      val ys = pathHeights (i0, segs)
      val minH = pathMinHeight ys
      val endH = Vector.sub (ys, m)
    in
      if Q.< (Q.- (endH, minH), Q.one) then NONE
      else
        let
          (* Last breakpoint index qIdx attaining minH (strictly < m since endH >= minH + 1). *)
          fun findLastMin k =
            if k < 0 then 0
            else if Q.compare (Vector.sub (ys, k), minH) = EQUAL then k
            else findLastMin (k - 1)
          val qIdx = findLastMin (m - 1)
          val mPlus1 = Q.+ (minH, Q.one)

          (* Walk backwards over segments m-1 .. qIdx tracking future minimum `futMin`. *)
          fun walkBack (k, futMin, outSuffix) =
            if k < qIdx then outSuffix
            else
              let
                val (tk, vk) = Vector.sub (segVec, k)
                val a = Vector.sub (ys, k)
                val b = Vector.sub (ys, k + 1)
                val slope = Vector.sub (vk, i0)
              in
                if IntInf.<= (slope, z0) then
                  walkBack (k - 1, Q.min (futMin, b), (tk, vk) :: outSuffix)
                else
                  let
                    val cap = Q.min (futMin, mPlus1)
                    val hi = Q.min (b, cap)
                    val futMin' = Q.min (futMin, a)
                  in
                    if Q.<= (hi, a) then
                      walkBack (k - 1, futMin', (tk, vk) :: outSuffix)
                    else
                      let val refV = reflectIntWeight (cRows, i0, vk) in
                        if Q.>= (hi, b) then
                          walkBack (k - 1, futMin', (tk, refV) :: outSuffix)
                        else
                          let
                            val tLo = Q./ (Q.- (hi, a), Q.fromIntInf slope)
                            val tHi = Q.- (tk, tLo)
                          in
                            walkBack (k - 1, futMin', (tLo, refV) :: (tHi, vk) :: outSuffix)
                          end
                      end
                  end
              end

          val suffix = walkBack (m - 1, endH, [])
          fun prependPrefix (k, acc) =
            if k < 0 then acc
            else prependPrefix (k - 1, Vector.sub (segVec, k) :: acc)
        in
          SOME (canonicalizePath (prependPrefix (qIdx - 1, suffix)))
        end
    end

  fun crystalGraph (bdg : budget) (rd : root_datum, lambda : weight)
      : (crystal_graph, int) E.decision =
    let
      val () = requireDominant ("LieReps.crystalGraph", rd, lambda)
      val limit = #maxWeightDim bdg
      val ctx = mkRepCtx rd
      val rk = #rk ctx
    in
      if limit < 1 then
        E.Undetermined {reason = "maxWeightDim budget < 1", partial = 0}
      else if rk = 0 then
        E.Decided {
          rootDatum = rd,
          highestWeight = lambda,
          vertices = Vector.fromList [{
            id = 0,
            weight = lambda,
            label = "hw",
            eArrows = [],
            fArrows = [],
            epsilon = Vector.fromList [],
            phi = Vector.fromList []
          }]
        }
      else
        let
          val wDim = weylDimensionCtx (ctx, lambda)
        in
          if IntInf.> (wDim, zi limit) then
            E.Undetermined {
              reason = "crystal graph size " ^ IntInf.toString wDim ^
                       " exceeds maxWeightDim (" ^ Int.toString limit ^ ")",
              partial = if IntInf.> (wDim, zi 1000000000) then limit + 1 else IntInf.toInt wDim
            }
          else
            let
              val cRows = #cRows ctx
              val initPath : ls_path = [(Q.one, lambda)]

              (* O(N) two-list BFS generating all vertices and directed f_i edges `(src, i, dst)`. *)
              fun bfs ([], [], _, cnt, vertsRev, edgesRev) =
                    E.Decided (cnt, List.rev vertsRev, edgesRev)
                | bfs ([], backRev, pMap, cnt, vertsRev, edgesRev) =
                    bfs (List.rev backRev, [], pMap, cnt, vertsRev, edgesRev)
                | bfs ((uId, uPath, uLabel) :: qs, backRev, pMap, cnt, vertsRev, edgesRev) =
                    let
                      fun tryGen (i0, bA, pmA, cA, vA, eA) =
                        if i0 >= rk then (false, bA, pmA, cA, vA, eA)
                        else
                          case applyLittelmannF (cRows, i0, uPath) of
                            NONE => tryGen (i0 + 1, bA, pmA, cA, vA, eA)
                          | SOME nxtPath =>
                              (case avlFind cmpPath (pmA, nxtPath) of
                                 SOME dstId =>
                                   tryGen (i0 + 1, bA, pmA, cA, vA, (uId, i0 + 1, dstId) :: eA)
                               | NONE =>
                                   if cA + 1 > limit then
                                     (true, bA, pmA, cA, vA, eA)
                                   else
                                     let
                                       val dstId = cA
                                       val nxtLabel =
                                         if uLabel = "hw" then "f" ^ Int.toString (i0 + 1)
                                         else "f" ^ Int.toString (i0 + 1) ^ " " ^ uLabel
                                       val pmA' = avlInsert cmpPath (pmA, nxtPath, dstId)
                                     in
                                       tryGen (i0 + 1,
                                         (dstId, nxtPath, nxtLabel) :: bA,
                                         pmA', cA + 1,
                                         (dstId, nxtPath, nxtLabel) :: vA,
                                         (uId, i0 + 1, dstId) :: eA)
                                     end)
                      val (exceeded, backRev', pMap', cnt', vertsRev', edgesRev') =
                        tryGen (0, backRev, pMap, cnt, vertsRev, edgesRev)
                    in
                      if exceeded then
                        E.Undetermined {
                          reason = "crystal graph vertices exceeded maxWeightDim (" ^ Int.toString limit ^ ")",
                          partial = cnt'
                        }
                      else bfs (qs, backRev', pMap', cnt', vertsRev', edgesRev')
                    end

              val initMap = avlInsert cmpPath (Leaf, initPath, 0)
            in
              case bfs ([(0, initPath, "hw")], [], initMap, 1, [(0, initPath, "hw")], []) of
                E.Undetermined u => E.Undetermined u
              | E.Decided (nVerts, vertsList, edgesList) =>
                  let
                    val fArr = Array.array (nVerts, [])
                    val eArr = Array.array (nVerts, [])
                    val () =
                      List.app (fn (src, gen, dst) => (
                        Array.update (fArr, src, (gen, dst) :: Array.sub (fArr, src));
                        Array.update (eArr, dst, (gen, src) :: Array.sub (eArr, dst))
                      )) edgesList
                    fun cmpArrow ((g1, _), (g2, _)) = Int.compare (g1, g2)
                    val vertsVec =
                      Vector.fromList (List.map (fn (id, p, lbl) =>
                        let
                          val wt = pathEndpoint (rk, p)
                          val epsVec =
                            Vector.tabulate (rk, fn i0 =>
                              let
                                val ys = pathHeights (i0, p)
                                val minH = pathMinHeight ys
                              in
                                IntInf.toInt (IntInf.~ (Q.num minH))
                              end)
                          val phiVec =
                            Vector.tabulate (rk, fn i0 =>
                              Vector.sub (epsVec, i0) + IntInf.toInt (Vector.sub (wt, i0)))
                        in
                          {
                            id = id,
                            weight = wt,
                            label = lbl,
                            eArrows = ListSort.sort cmpArrow (Array.sub (eArr, id)),
                            fArrows = ListSort.sort cmpArrow (Array.sub (fArr, id)),
                            epsilon = epsVec,
                            phi = phiVec
                          }
                        end) vertsList)
                  in
                    E.Decided {
                      rootDatum = rd,
                      highestWeight = lambda,
                      vertices = vertsVec
                    }
                  end
            end
        end
    end

  fun lookupArrow (arrows : (int * int) list, i : int) : int option =
    let
      fun lp [] = NONE
        | lp ((g, dst) :: rest) = if g = i then SOME dst else lp rest
    in
      lp arrows
    end

  fun checkCrystalArgs (oper : string, cg : crystal_graph, i : int, vId : int) : crystal_vertex =
    let
      val rk = RootDatum.rank (#rootDatum cg)
      val n = Vector.length (#vertices cg)
    in
      if i < 1 orelse i > rk then
        E.raiseError (E.Domain, oper,
          "crystal operator index " ^ Int.toString i ^ " out of bounds 1.." ^ Int.toString rk)
      else if vId < 0 orelse vId >= n then
        E.raiseError (E.Domain, oper,
          "crystal vertex id " ^ Int.toString vId ^ " out of bounds 0.." ^ Int.toString (n - 1))
      else
        Vector.sub (#vertices cg, vId)
    end

  fun crystalE (cg : crystal_graph, i : int, vId : int) : int option =
    lookupArrow (#eArrows (checkCrystalArgs ("LieReps.crystalE", cg, i, vId)), i)

  fun crystalF (cg : crystal_graph, i : int, vId : int) : int option =
    lookupArrow (#fArrows (checkCrystalArgs ("LieReps.crystalF", cg, i, vId)), i)

  fun crystalTensorProduct (bdg : budget) (cg1 : crystal_graph, cg2 : crystal_graph)
      : (crystal_graph, int) E.decision =
    let
      val rd1 = #rootDatum cg1
      val rd2 = #rootDatum cg2
      val () =
        if not (sameRootDatum (rd1, rd2)) then
          E.raiseError (E.Domain, "LieReps.crystalTensorProduct",
            "crystal graphs belong to different root data")
        else ()
      val vs1 = #vertices cg1
      val vs2 = #vertices cg2
      val n1 = Vector.length vs1
      val n2 = Vector.length vs2
      val totZ = IntInf.* (zi n1, zi n2)
      val limit = #maxWeightDim bdg
    in
      if IntInf.> (totZ, zi limit) then
        E.Undetermined {
          reason = "tensor crystal size " ^ IntInf.toString totZ ^
                   " exceeds maxWeightDim (" ^ Int.toString limit ^ ")",
          partial = if IntInf.> (totZ, zi 1000000000) then limit + 1 else IntInf.toInt totZ
        }
      else
        let
          val rk = RootDatum.rank rd1
          val nTot = n1 * n2
          val verts =
            Vector.tabulate (nTot, fn id =>
              let
                val uIdx = id div n2
                val vIdx = id mod n2
                val u = Vector.sub (vs1, uIdx)
                val v = Vector.sub (vs2, vIdx)
                val wt = wtAdd (#weight u, #weight v)
                val epsVec =
                  Vector.tabulate (rk, fn i0 =>
                    let
                      val eu = Vector.sub (#epsilon u, i0)
                      val pu = Vector.sub (#phi u, i0)
                      val ev = Vector.sub (#epsilon v, i0)
                    in
                      if ev > pu then eu + (ev - pu) else eu
                    end)
                val phiVec =
                  Vector.tabulate (rk, fn i0 =>
                    let
                      val pu = Vector.sub (#phi u, i0)
                      val ev = Vector.sub (#epsilon v, i0)
                      val pv = Vector.sub (#phi v, i0)
                    in
                      if pu > ev then pv + (pu - ev) else pv
                    end)
                fun buildE (i0, acc) =
                  if i0 >= rk then List.rev acc
                  else
                    let
                      val g = i0 + 1
                      val pu = Vector.sub (#phi u, i0)
                      val ev = Vector.sub (#epsilon v, i0)
                      val targetOpt =
                        if pu >= ev then
                          Option.map (fn u' => u' * n2 + vIdx) (lookupArrow (#eArrows u, g))
                        else
                          Option.map (fn v' => uIdx * n2 + v') (lookupArrow (#eArrows v, g))
                    in
                      case targetOpt of
                        NONE => buildE (i0 + 1, acc)
                      | SOME dst => buildE (i0 + 1, (g, dst) :: acc)
                    end
                fun buildF (i0, acc) =
                  if i0 >= rk then List.rev acc
                  else
                    let
                      val g = i0 + 1
                      val pu = Vector.sub (#phi u, i0)
                      val ev = Vector.sub (#epsilon v, i0)
                      val targetOpt =
                        if pu > ev then
                          Option.map (fn u' => u' * n2 + vIdx) (lookupArrow (#fArrows u, g))
                        else
                          Option.map (fn v' => uIdx * n2 + v') (lookupArrow (#fArrows v, g))
                    in
                      case targetOpt of
                        NONE => buildF (i0 + 1, acc)
                      | SOME dst => buildF (i0 + 1, (g, dst) :: acc)
                    end
              in
                {
                  id = id,
                  weight = wt,
                  label = "(" ^ #label u ^ ") (x) (" ^ #label v ^ ")",
                  eArrows = buildE (0, []),
                  fArrows = buildF (0, []),
                  epsilon = epsVec,
                  phi = phiVec
                }
              end)
        in
          E.Decided {
            rootDatum = rd1,
            highestWeight = wtAdd (#highestWeight cg1, #highestWeight cg2),
            vertices = verts
          }
        end
    end

  fun crystalHighestWeights (cg : crystal_graph) : weight list =
    Vector.foldr (fn (v, acc) =>
      if List.null (#eArrows v) then #weight v :: acc else acc) [] (#vertices cg)
end
