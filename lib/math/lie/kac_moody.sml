(* Kac-Moody Lie algebras (`H111`) over generalized Cartan matrices: finite,
   affine, and indefinite classification via exact symmetrizer and Sylvester
   signature, Kac marks and dual Kac marks, real vs imaginary roots via Weyl
   orbit descent to the fundamental chamber `K`, Peterson and Serre/Berman-Moody
   exact root multiplicities with pure functional memoization (zero `ref`),
   untwisted affine loop-central-derivation Lie algebras with invariant form,
   and Weyl-Kac character truncation.

   Uses Kac's generalized Cartan matrix convention `A_{ij} = <alpha_j, alpha_i^v>`
   where `D * A` is symmetric, `A * a = 0` gives Kac marks `[a_0, ..., a_l]`,
   and `a^v * A = 0` gives dual Kac marks `[a_0^v, ..., a_l^v]`.

   Implements: KAC_MOODY where type cartan_t = Cartan.t and type 'k lie_alg = 'k LieAlg.t *)
structure KacMoody :>
  KAC_MOODY
    where type cartan_t = Cartan.t
    and type 'k lie_alg = 'k LieAlg.t =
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

  type cartan_t = Cartan.t

  type 'k lie_alg = 'k LieAlg.t

  (* Internal Chevalley finite simple Lie algebra representation (with normalized kappa form) for untwisted affine `g_hat`. *)
  type 'k affine_chevalley = {
    rank : int,
    numPosRoots : int,
    dim : int,
    bracketTable : 'k vector vector vector,
    killingForm : 'k vector vector
  }

  datatype km_kind =
      FiniteType
    | AffineType
    | IndefiniteType

  type km_root = {
    coords : IntInf.int vector,
    height : IntInf.int,
    isReal : bool,
    normSquared : Q.t,
    multiplicity : IntInf.int
  }

  type weight_mult = {
    weight : IntInf.int vector,
    mult : IntInf.int
  }

  type affine_elt = {
    finitePart : (int * Q.t vector) list,
    centralCoeff : Q.t,
    derivationCoeff : Q.t
  }

  (* Descriptor for an untwisted affine algebra's finite simple subalgebra. *)
  type finite_sub_info = {
    finCartan : Cartan.t,
    finRank : int
  }

  type t = {
    rank : int,
    gcm : IntMat.t,
    kind : km_kind,
    symOpt : IntInf.int vector option,
    formMatOpt : IntMat.t option, (* B_{ij} = d_i * A_{ij} when symmetrizable *)
    kacLabelsOpt : IntInf.int vector option,
    dualKacLabelsOpt : IntInf.int vector option,
    finiteSubInfoOpt : finite_sub_info option
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val zm1 : IntInf.int = IntInf.fromInt ~1
  val zm2 : IntInf.int = IntInf.fromInt ~2
  val zm4 : IntInf.int = IntInf.fromInt ~4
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

  fun avlFoldl _ acc Leaf = acc
    | avlFoldl f acc (Node (_, k, v, l, r)) =
        avlFoldl f (f (k, v, avlFoldl f acc l)) r

  (* ---- Vector comparison and arithmetic helpers ---- *)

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

  fun vecHeight (v : IntInf.int vector) : IntInf.int =
    Vector.foldl IntInf.+ z0 v

  fun vecAdd (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecSub (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecNeg (u : IntInf.int vector) : IntInf.int vector =
    Vector.map IntInf.~ u

  fun vecScale (c : IntInf.int, u : IntInf.int vector) : IntInf.int vector =
    Vector.map (fn x => IntInf.* (c, x)) u

  fun vecAllNonNeg (u : IntInf.int vector) : bool =
    let
      val n = Vector.length u
      fun lp i = if i >= n then true else IntInf.>= (Vector.sub (u, i), z0) andalso lp (i + 1)
    in
      lp 0
    end

  fun vecAllNonPos (u : IntInf.int vector) : bool =
    let
      val n = Vector.length u
      fun lp i = if i >= n then true else IntInf.<= (Vector.sub (u, i), z0) andalso lp (i + 1)
    in
      lp 0
    end

  fun vecIsZero (u : IntInf.int vector) : bool =
    let
      val n = Vector.length u
      fun lp i = if i >= n then true else Vector.sub (u, i) = z0 andalso lp (i + 1)
    in
      lp 0
    end

  fun vecLeq (u : IntInf.int vector, v : IntInf.int vector) : bool =
    let
      val n = Vector.length u
      fun lp i = if i >= n then true else IntInf.<= (Vector.sub (u, i), Vector.sub (v, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun vecGcd (v : IntInf.int vector) : IntInf.int =
    Vector.foldl (fn (x, g) => Q.gcd (g, x)) z0 v

  fun cmpRootByHeight (u : IntInf.int vector, v : IntInf.int vector) : order =
    case IntInf.compare (vecHeight u, vecHeight v) of
      EQUAL => cmpIntVec (u, v)
    | ord => ord

  (* ---- GCM validation, connected components, symmetrizer, Sylvester inertia ---- *)

  fun validateGCM (oper : string, bdg : budget, mat : IntMat.t) : unit =
    let
      val r = IntMat.rows mat
      val c = IntMat.cols mat
      val () =
        if r <> c then
          E.raiseError (E.DimensionMismatch, oper, "generalized Cartan matrix must be square")
        else ()
      val () = LieBudget.checkLieDim (bdg, oper, r)
      fun checkRow i =
        if i >= r then ()
        else
          let
            fun checkCol j =
              if j >= r then ()
              else
                let
                  val aij = IntMat.sub (mat, i, j)
                  val aji = IntMat.sub (mat, j, i)
                in
                  if i = j then
                    if aij <> z2 then
                      E.raiseError (E.Domain, oper, "GCM diagonal entry must equal 2")
                    else checkCol (j + 1)
                  else if IntInf.> (aij, z0) then
                    E.raiseError (E.Domain, oper, "GCM off-diagonal entry must be <= 0")
                  else if (aij = z0) <> (aji = z0) then
                    E.raiseError (E.Domain, oper, "GCM zero pattern must be symmetric")
                  else checkCol (j + 1)
                end
          in
            checkCol 0;
            checkRow (i + 1)
          end
    in
      checkRow 0
    end

  fun connectedComponents (mat : IntMat.t) : int list list =
    let
      val n = IntMat.rows mat
      fun setBool (v, idx) =
        Vector.tabulate (n, fn k => k = idx orelse Vector.sub (v, k))
      fun bfs (start, vis) =
        let
          fun lp ([], acc, v) = (ListSort.sort Int.compare acc, v)
            | lp (u :: qs, acc, v) =
                let
                  fun scan (w, qAcc, vAcc) =
                    if w >= n then (qAcc, vAcc)
                    else if u <> w andalso not (Vector.sub (vAcc, w))
                            andalso IntMat.sub (mat, u, w) <> z0 then
                      scan (w + 1, w :: qAcc, setBool (vAcc, w))
                    else scan (w + 1, qAcc, vAcc)
                  val (qs', v') = scan (0, qs, v)
                in
                  lp (qs', u :: acc, v')
                end
        in
          lp ([start], [], setBool (vis, start))
        end
      fun go (i, vis, acc) =
        if i >= n then List.rev acc
        else if Vector.sub (vis, i) then go (i + 1, vis, acc)
        else
          let val (comp, vis') = bfs (i, vis)
          in go (i + 1, vis', comp :: acc)
          end
    in
      go (0, Vector.tabulate (n, fn _ => false), [])
    end

  fun isSupportConnected (mat : IntMat.t, v : IntInf.int vector) : bool =
    let
      val n = Vector.length v
      val active =
        let
          fun lp (i, acc) =
            if i >= n then List.rev acc
            else if Vector.sub (v, i) <> z0 then lp (i + 1, i :: acc)
            else lp (i + 1, acc)
        in
          lp (0, [])
        end
    in
      case active of
        [] => false
      | [_] => true
      | start :: _ =>
          let
            val count = List.length active
            fun setBool (vec, idx) =
              Vector.tabulate (n, fn k => k = idx orelse Vector.sub (vec, k))
            fun bfs ([], vis, seen) = seen = count
              | bfs (u :: qs, vis, seen) =
                  let
                    fun scan (w, qAcc, vAcc, sAcc) =
                      if w >= n then (qAcc, vAcc, sAcc)
                      else if u <> w andalso not (Vector.sub (vAcc, w))
                              andalso Vector.sub (v, w) <> z0
                              andalso IntMat.sub (mat, u, w) <> z0 then
                        scan (w + 1, w :: qAcc, setBool (vAcc, w), sAcc + 1)
                      else scan (w + 1, qAcc, vAcc, sAcc)
                    val (qs', vis', seen') = scan (0, qs, vis, seen)
                  in
                    bfs (qs', vis', seen')
                  end
            val initVis = setBool (Vector.tabulate (n, fn _ => false), start)
          in
            bfs ([start], initVis, 1)
          end
    end

  (* Minimal positive integer diagonal D with D * A symmetric (per connected component). *)
  fun computeSymmetrizer (mat : IntMat.t) : IntInf.int vector option =
    let
      val n = IntMat.rows mat
      val comps = connectedComponents mat
      fun solveComp (verts : int list) : (int * IntInf.int) list option =
        let
          fun setOpt (vec, idx, x) =
            Vector.tabulate (n, fn k => if k = idx then x else Vector.sub (vec, k))
          val start = List.hd verts
          val init = setOpt (Vector.tabulate (n, fn _ => NONE), start, SOME Q.one)
          fun bfs ([], arr) = SOME arr
            | bfs (u :: qs, arr) =
                let
                  val du = valOf (Vector.sub (arr, u))
                  fun scan (v, qAcc, aAcc) =
                    if v >= n then SOME (qAcc, aAcc)
                    else if u = v then scan (v + 1, qAcc, aAcc)
                    else
                      let
                        val auv = IntMat.sub (mat, u, v)
                        val avu = IntMat.sub (mat, v, u)
                      in
                        if auv = z0 then scan (v + 1, qAcc, aAcc)
                        else
                          let
                            (* d_u * A_{u,v} = d_v * A_{v,u} => d_v = d_u * A_{u,v} / A_{v,u} *)
                            val dv = Q.* (du, Q.make (auv, avu))
                          in
                            case Vector.sub (aAcc, v) of
                              NONE => scan (v + 1, v :: qAcc, setOpt (aAcc, v, SOME dv))
                            | SOME prev =>
                                if prev = dv then scan (v + 1, qAcc, aAcc)
                                else NONE
                          end
                      end
                in
                  case scan (0, qs, arr) of
                    NONE => NONE
                  | SOME (qs', arr') => bfs (qs', arr')
                end
        in
          case bfs ([start], init) of
            NONE => NONE
          | SOME arr =>
              let
                val rats = List.map (fn v => (v, valOf (Vector.sub (arr, v)))) verts
                val lcmDen = List.foldl (fn ((_, r), acc) => Q.lcm (acc, Q.den r)) z1 rats
                val scaled =
                  List.map (fn (v, r) =>
                    (v, IntInf.* (Q.num r, IntInf.quot (lcmDen, Q.den r)))) rats
                val g = List.foldl (fn ((_, x), acc) => Q.gcd (acc, x)) z0 scaled
                val reduced =
                  if g = z0 orelse g = z1 then scaled
                  else List.map (fn (v, x) => (v, IntInf.quot (x, g))) scaled
              in
                SOME reduced
              end
        end
      fun gather ([], acc) = SOME acc
        | gather (c :: cs, acc) =
            case solveComp c of
              NONE => NONE
            | SOME pairs => gather (cs, pairs @ acc)
    in
      case gather (comps, []) of
        NONE => NONE
      | SOME pairs =>
          let
            fun lookup i =
              let
                fun lp [] = z1
                  | lp ((k, d) :: rest) = if k = i then d else lp rest
              in
                lp pairs
              end
          in
            SOME (Vector.tabulate (n, lookup))
          end
    end

  (* Exact Sylvester signature (nPos, nZero, nNeg) of a symmetric rational matrix via congruence. *)
  fun symmetricSignature (bInt : IntMat.t) : int * int * int =
    let
      val n = IntMat.rows bInt
      val init =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j => Q.fromIntInf (IntMat.sub (bInt, i, j))))
      fun get (m, i, j) = Vector.sub (Vector.sub (m, i), j)
      fun swapSym (m, p, q) =
        if p = q then m
        else
          let
            fun idx k = if k = p then q else if k = q then p else k
          in
            Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j => get (m, idx i, idx j)))
          end
      fun loop (i, m, nPos, nZero, nNeg) =
        if i >= n then (nPos, nZero, nNeg)
        else
          let
            val piv = get (m, i, i)
          in
            if not (Q.isZero piv) then
              let
                val (p', z', ng') =
                  if Q.> (piv, Q.zero) then (nPos + 1, nZero, nNeg)
                  else (nPos, nZero, nNeg + 1)
                val invPiv = Q.inv piv
                val m' =
                  Vector.tabulate (n, fn r =>
                    if r <= i then Vector.sub (m, r)
                    else
                      let val factor = Q.* (get (m, r, i), invPiv)
                      in
                        Vector.tabulate (n, fn c =>
                          if c <= i then Q.zero
                          else Q.- (get (m, r, c), Q.* (factor, get (m, i, c))))
                      end)
              in
                loop (i + 1, m', p', z', ng')
              end
            else
              (* Look for a nonzero diagonal entry k > i *)
              let
                fun findDiag k =
                  if k >= n then NONE
                  else if not (Q.isZero (get (m, k, k))) then SOME k
                  else findDiag (k + 1)
              in
                case findDiag (i + 1) of
                  SOME k => loop (i, swapSym (m, i, k), nPos, nZero, nNeg)
                | NONE =>
                    (* Look for a nonzero off-diagonal entry in row i *)
                    let
                      fun findOff k =
                        if k >= n then NONE
                        else if not (Q.isZero (get (m, i, k))) then SOME k
                        else findOff (k + 1)
                    in
                      case findOff (i + 1) of
                        NONE => loop (i + 1, m, nPos, nZero + 1, nNeg)
                      | SOME k =>
                          let
                            val m1 = swapSym (m, i + 1, k)
                            val a = get (m1, i, i + 1)
                            val invA = Q.inv a
                            (* 2x2 hyperbolic block [[0, a], [a, 0]] has signature (1, 0, 1) *)
                            val m2 =
                              Vector.tabulate (n, fn r =>
                                if r <= i + 1 then Vector.sub (m1, r)
                                else
                                  let
                                    val r0 = get (m1, r, i)
                                    val r1 = get (m1, r, i + 1)
                                  in
                                    Vector.tabulate (n, fn c =>
                                      if c <= i + 1 then Q.zero
                                      else
                                        let
                                          val c0 = get (m1, i, c)
                                          val c1 = get (m1, i + 1, c)
                                          val delta = Q.* (invA, Q.+ (Q.* (r0, c1), Q.* (r1, c0)))
                                        in
                                          Q.- (get (m1, r, c), delta)
                                        end)
                                  end)
                          in
                            loop (i + 2, m2, nPos + 1, nZero, nNeg + 1)
                          end
                    end
              end
          end
    in
      loop (0, init, 0, 0, 0)
    end

  fun subMatrix (mat : IntMat.t, verts : int list) : IntMat.t =
    let
      val vs = Vector.fromList verts
      val k = Vector.length vs
    in
      IntMat.tabulate (k, k, fn (i, j) => IntMat.sub (mat, Vector.sub (vs, i), Vector.sub (vs, j)))
    end

  fun classifyIndecomposable (subA : IntMat.t) : km_kind =
    let
      val m = IntMat.rows subA
    in
      if m = 0 then FiniteType
      else
        case computeSymmetrizer subA of
          NONE => IndefiniteType
        | SOME d =>
            let
              val bMat = IntMat.tabulate (m, m, fn (i, j) =>
                IntInf.* (Vector.sub (d, i), IntMat.sub (subA, i, j)))
              val (nPos, nZero, nNeg) = symmetricSignature bMat
            in
              if nPos = m andalso nZero = 0 andalso nNeg = 0 then FiniteType
              else if nPos = m - 1 andalso nZero = 1 andalso nNeg = 0 then AffineType
              else IndefiniteType
            end
    end

  (* Extract minimal strictly positive integer vector from a 1-dimensional integer kernel. *)
  fun positivePrimitiveKernel (kerRows : IntMat.t) : IntInf.int vector option =
    if IntMat.rows kerRows <> 1 then NONE
    else
      let
        val row = Vector.sub (IntMat.toRows kerRows, 0)
        val n = Vector.length row
        val sgn =
          let
            fun firstNz i =
              if i >= n then 0
              else
                let val x = Vector.sub (row, i)
                in if IntInf.> (x, z0) then 1 else if IntInf.< (x, z0) then ~1 else firstNz (i + 1)
                end
          in
            firstNz 0
          end
      in
        if sgn = 0 then NONE
        else
          let
            val oriented = if sgn < 0 then vecNeg row else row
            val allPos =
              let
                fun lp i =
                  if i >= n then true
                  else IntInf.> (Vector.sub (oriented, i), z0) andalso lp (i + 1)
              in
                lp 0
              end
          in
            if not allPos then NONE
            else
              let
                val g = vecGcd oriented
              in
                if g = z1 then SOME oriented
                else SOME (Vector.map (fn x => IntInf.quot (x, g)) oriented)
              end
          end
      end

  fun detectUntwistedFiniteSub (mat : IntMat.t) : finite_sub_info option =
    let
      (* Cartan uses transpose convention C = A^T *)
      val cSys = Cartan.fromCartanMatrix (IntMat.transpose mat)
    in
      case Cartan.name cSys of
        [cp] =>
          if #isAffine cp andalso #twist cp = 1 then
            let
              val finComp : Cartan.component = {
                family = #family cp,
                rank = #rank cp,
                twist = 1,
                isAffine = false,
                dihedralOrder = NONE
              }
              val finC = Cartan.fromName [finComp]
            in
              SOME {finCartan = finC, finRank = #rank cp}
            end
          else NONE
      | _ => NONE
    end
    handle E.Error _ => NONE

  fun buildKM (bdg : budget, oper : string, mat : IntMat.t, finInfoOptOverride : finite_sub_info option) : t =
    let
      val () = validateGCM (oper, bdg, mat)
      val r = IntMat.rows mat
      val comps = connectedComponents mat
      val compKinds = List.map (fn vs => classifyIndecomposable (subMatrix (mat, vs))) comps
      val knd =
        if List.exists (fn k => k = IndefiniteType) compKinds then IndefiniteType
        else if List.exists (fn k => k = AffineType) compKinds then AffineType
        else FiniteType
      val symOpt = computeSymmetrizer mat
      val formMatOpt =
        case symOpt of
          NONE => NONE
        | SOME d =>
            SOME (IntMat.tabulate (r, r, fn (i, j) =>
              IntInf.* (Vector.sub (d, i), IntMat.sub (mat, i, j))))
      val (kacOpt, dualKacOpt) =
        if knd = AffineType andalso List.length comps = 1 then
          let
            (* Right kernel A * a = 0 is left kernel of A^T *)
            val aOpt = positivePrimitiveKernel (IntMat.kerInt (IntMat.transpose mat))
            (* Left kernel a^v * A = 0 *)
            val avOpt = positivePrimitiveKernel (IntMat.kerInt mat)
          in
            (aOpt, avOpt)
          end
        else (NONE, NONE)
      val finSubOpt =
        case finInfoOptOverride of
          SOME info => SOME info
        | NONE =>
            if knd = AffineType andalso List.length comps = 1 then
              detectUntwistedFiniteSub mat
            else NONE
    in
      {
        rank = r,
        gcm = mat,
        kind = knd,
        symOpt = symOpt,
        formMatOpt = formMatOpt,
        kacLabelsOpt = kacOpt,
        dualKacLabelsOpt = dualKacOpt,
        finiteSubInfoOpt = finSubOpt
      }
    end

  (* ---- Public constructors ---- *)

  fun fromGCM (bdg : budget) (mat : IntMat.t) : t =
    buildKM (bdg, "KacMoody.fromGCM", mat, NONE)

  fun fromCartan (bdg : budget) (c : cartan_t) : t =
    case Cartan.cartanMatrixOpt c of
      NONE => E.raiseError (E.Domain, "KacMoody.fromCartan", "Cartan system is non-crystallographic")
    | SOME cm =>
        (* Convert Cartan's C_{ij} = <alpha_i, alpha_j^v> to Kac's A_{ij} = <alpha_j, alpha_i^v> = C^T *)
        let
          val finOverride =
            case Cartan.name c of
              [cp] =>
                if #isAffine cp andalso #twist cp = 1 then
                  SOME {
                    finCartan = Cartan.fromName [{
                      family = #family cp,
                      rank = #rank cp,
                      twist = 1,
                      isAffine = false,
                      dihedralOrder = NONE
                    }],
                    finRank = #rank cp
                  }
                else NONE
            | _ => NONE
        in
          buildKM (bdg, "KacMoody.fromCartan", IntMat.transpose cm, finOverride)
        end

  (* Build Kac-convention untwisted affine GCM A with affine node alpha_0 at index 0
     and finite Bourbaki simple roots alpha_1..alpha_l at indices 1..l. *)
  fun buildUntwistedAffineGCM (finC : Cartan.t) : IntMat.t =
    let
      val l = Cartan.rank finC
      val aFin = IntMat.transpose (Cartan.cartanMatrix finC)
      val theta = valOf (Cartan.highestRootOpt finC)
      val dFin = valOf (computeSymmetrizer aFin)
      val d0 = Vector.foldl (fn (x, acc) => if IntInf.> (x, acc) then x else acc) (Vector.sub (dFin, 0)) dFin
      fun aFinDotTheta i =
        let
          fun lp k acc =
            if k >= l then acc
            else lp (k + 1) (IntInf.+ (acc, IntInf.* (IntMat.sub (aFin, i, k), Vector.sub (theta, k))))
        in
          lp 0 z0
        end
      val n = l + 1
      fun entry (i, j) =
        if i = 0 andalso j = 0 then z2
        else if i > 0 andalso j > 0 then IntMat.sub (aFin, i - 1, j - 1)
        else if j = 0 then
          (* A_{i, 0} = <-theta, alpha_i^v> = -sum_k A_{i, k} theta_k *)
          IntInf.~ (aFinDotTheta (i - 1))
        else
          (* d_0 * A_{0, j} = d_j * A_{j, 0} *)
          let
            val aj0 = IntInf.~ (aFinDotTheta (j - 1))
            val dj = Vector.sub (dFin, j - 1)
          in
            IntInf.quot (IntInf.* (dj, aj0), d0)
          end
    in
      IntMat.tabulate (n, n, entry)
    end

  fun affineFromFiniteName (bdg : budget) (name : string) : t =
    let
      val parsed = Cartan.parseName name
      val () =
        case parsed of
          [cp] =>
            if #isAffine cp orelse #twist cp <> 1 orelse #family cp = Cartan.BC
               orelse #family cp = Cartan.T orelse #family cp = Cartan.H
               orelse #family cp = Cartan.I then
              E.raiseError (E.Domain, "KacMoody.affineFromFiniteName",
                "requires irreducible finite crystallographic Cartan name: " ^ name)
            else ()
        | _ =>
            E.raiseError (E.Domain, "KacMoody.affineFromFiniteName",
              "requires a single irreducible finite Cartan name: " ^ name)
      val finC = Cartan.fromName parsed
      val () =
        if not (Cartan.isFinite finC andalso Cartan.isIrreducible finC andalso Cartan.isCrystallographic finC) then
          E.raiseError (E.Domain, "KacMoody.affineFromFiniteName",
            "not an irreducible finite crystallographic type: " ^ name)
        else ()
      val affGCM = buildUntwistedAffineGCM finC
    in
      buildKM (bdg, "KacMoody.affineFromFiniteName", affGCM,
               SOME {finCartan = finC, finRank = Cartan.rank finC})
    end

  fun fromEdges (n : int, edges : (int * int * IntInf.int * IntInf.int) list) : IntMat.t =
    let
      fun entry (i, j) =
        if i = j then z2
        else
          let
            fun find [] = z0
              | find ((u, v, a, b) :: es) =
                  if i = u andalso j = v then a
                  else if i = v andalso j = u then b
                  else find es
          in
            find edges
          end
    in
      IntMat.tabulate (n, n, entry)
    end

  fun twistedAffine (bdg : budget) (name : string, order : int) : t =
    let
      val parsed = Cartan.parseName name
      val cp =
        case parsed of
          [c] =>
            if #isAffine c orelse #twist c <> 1 then
              E.raiseError (E.Domain, "KacMoody.twistedAffine", "base name must be untwisted finite: " ^ name)
            else c
        | _ => E.raiseError (E.Domain, "KacMoody.twistedAffine", "requires single irreducible finite name: " ^ name)
      val fam = #family cp
      val r = #rank cp
      val gcmMat =
        case (fam, order) of
          (Cartan.A, 2) =>
            if r = 2 then
              (* A_2^(2): A = [[2, -4], [-1, 2]] with marks [2, 1], dual marks [1, 2] *)
              fromEdges (2, [(0, 1, zm4, zm1)])
            else if r >= 4 andalso r mod 2 = 0 then
              (* A_{2l}^(2), l = r div 2 >= 2: size l+1, marks [2, 2, ..., 2, 1], dual [1, 2, ..., 2, 2] *)
              let
                val l = r div 2
                val mid = List.tabulate (l - 2, fn i => (i + 1, i + 2, zm1, zm1))
              in
                fromEdges (l + 1, (0, 1, zm2, zm1) :: mid @ [(l - 1, l, zm2, zm1)])
              end
            else if r >= 3 andalso r mod 2 = 1 then
              (* A_{2l-1}^(2), l = (r + 1) div 2 >= 2: dual of B_l^(1) *)
              let
                val l = (r + 1) div 2
                val finB = Cartan.fromName [{family = Cartan.B, rank = l, twist = 1, isAffine = false, dihedralOrder = NONE}]
              in
                IntMat.transpose (buildUntwistedAffineGCM finB)
              end
            else
              E.raiseError (E.Domain, "KacMoody.twistedAffine", "unsupported rank for twisted A^(2)")
        | (Cartan.D, 2) =>
            if r >= 3 then
              (* D_{l+1}^(2), l = r - 1 >= 2: dual of C_l^(1) *)
              let
                val finC = Cartan.fromName [{family = Cartan.C, rank = r - 1, twist = 1, isAffine = false, dihedralOrder = NONE}]
              in
                IntMat.transpose (buildUntwistedAffineGCM finC)
              end
            else E.raiseError (E.Domain, "KacMoody.twistedAffine", "D^(2) requires rank >= 3")
        | (Cartan.D, 3) =>
            if r = 4 then
              (* D_4^(3): dual of G_2^(1) *)
              let
                val finG = Cartan.fromName [{family = Cartan.G, rank = 2, twist = 1, isAffine = false, dihedralOrder = NONE}]
              in
                IntMat.transpose (buildUntwistedAffineGCM finG)
              end
            else E.raiseError (E.Domain, "KacMoody.twistedAffine", "D^(3) requires rank 4")
        | (Cartan.E, 2) =>
            if r = 6 then
              (* E_6^(2): dual of F_4^(1) *)
              let
                val finF = Cartan.fromName [{family = Cartan.F, rank = 4, twist = 1, isAffine = false, dihedralOrder = NONE}]
              in
                IntMat.transpose (buildUntwistedAffineGCM finF)
              end
            else E.raiseError (E.Domain, "KacMoody.twistedAffine", "E^(2) requires rank 6")
        | _ =>
            E.raiseError (E.Domain, "KacMoody.twistedAffine",
              "unsupported twisted affine parameters: (" ^ name ^ ", " ^ Int.toString order ^ ")")
    in
      buildKM (bdg, "KacMoody.twistedAffine", gcmMat, NONE)
    end

  (* ---- Basic accessors ---- *)

  fun rank (km : t) : int = #rank km
  fun gcm (km : t) : IntMat.t = #gcm km
  fun kind (km : t) : km_kind = #kind km
  fun isSymmetrizable (km : t) : bool = Option.isSome (#symOpt km)
  fun symmetrizerOpt (km : t) : IntInf.int vector option = #symOpt km
  fun kacLabelsOpt (km : t) : IntInf.int vector option = #kacLabelsOpt km
  fun dualKacLabelsOpt (km : t) : IntInf.int vector option = #dualKacLabelsOpt km
  fun nullRootOpt (km : t) : IntInf.int vector option = #kacLabelsOpt km
  fun canonicalCentralOpt (km : t) : IntInf.int vector option = #dualKacLabelsOpt km

  (* ---- Bilinear form and simple reflections ---- *)

  fun checkVecLen (oper : string, r : int, v : IntInf.int vector) : unit =
    if Vector.length v <> r then
      E.raiseError (E.DimensionMismatch, oper,
        "vector length " ^ Int.toString (Vector.length v) ^ " does not match rank " ^ Int.toString r)
    else ()

  fun innerProductInt (bMat : IntMat.t, u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
    let
      val r = Vector.length u
      fun outer (i, acc) =
        if i >= r then acc
        else
          let
            val ui = Vector.sub (u, i)
          in
            if ui = z0 then outer (i + 1, acc)
            else
              let
                fun inner (j, a) =
                  if j >= r then a
                  else
                    let val vj = Vector.sub (v, j)
                    in
                      if vj = z0 then inner (j + 1, a)
                      else inner (j + 1, IntInf.+ (a, IntInf.* (ui, IntInf.* (vj, IntMat.sub (bMat, i, j)))))
                    end
              in
                outer (i + 1, inner (0, acc))
              end
          end
    in
      outer (0, z0)
    end

  fun innerProduct (km : t, u : IntInf.int vector, v : IntInf.int vector) : Q.t =
    let
      val r = #rank km
      val () = checkVecLen ("KacMoody.innerProduct", r, u)
      val () = checkVecLen ("KacMoody.innerProduct", r, v)
    in
      case #formMatOpt km of
        NONE => E.raiseError (E.Domain, "KacMoody.innerProduct", "GCM is not symmetrizable")
      | SOME bMat => Q.fromIntInf (innerProductInt (bMat, u, v))
    end

  fun rootPairing (mat : IntMat.t, idx0 : int, alpha : IntInf.int vector) : IntInf.int =
    let
      val r = Vector.length alpha
      fun lp (j, acc) =
        if j >= r then acc
        else lp (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (mat, idx0, j), Vector.sub (alpha, j))))
    in
      lp (0, z0)
    end

  fun reflect0 (mat : IntMat.t, idx0 : int, alpha : IntInf.int vector) : IntInf.int vector =
    let
      val p = rootPairing (mat, idx0, alpha)
    in
      Vector.tabulate (Vector.length alpha, fn j =>
        if j = idx0 then IntInf.- (Vector.sub (alpha, j), p)
        else Vector.sub (alpha, j))
    end

  fun simpleReflection (km : t, i : int, alpha : IntInf.int vector) : IntInf.int vector =
    let
      val r = #rank km
      val () = checkVecLen ("KacMoody.simpleReflection", r, alpha)
      val () =
        if i < 1 orelse i > r then
          E.raiseError (E.Domain, "KacMoody.simpleReflection", "simple root index out of range: " ^ Int.toString i)
        else ()
    in
      reflect0 (#gcm km, i - 1, alpha)
    end

  (* ---- Weyl orbit descent to classify real vs imaginary roots (Kac Thm. 5.4) ---- *)

  datatype root_class =
      NotARoot
    | RealRoot of int                (* Reduces to simple root index 0..r-1 *)
    | ImagRoot of IntInf.int vector  (* Reduces to minimal representative in fundamental chamber K *)

  fun isSimpleUnit (v : IntInf.int vector) : int option =
    let
      val r = Vector.length v
      fun scan (i, found) =
        if i >= r then found
        else
          let val x = Vector.sub (v, i)
          in
            if x = z0 then scan (i + 1, found)
            else if x = z1 then
              case found of
                NONE => scan (i + 1, SOME i)
              | SOME _ => NONE
            else NONE
          end
    in
      scan (0, NONE)
    end

  fun classifyPositiveRoot (maxSteps : int, mat : IntMat.t, beta0 : IntInf.int vector) : root_class =
    let
      val r = IntMat.rows mat
      fun descend (beta : IntInf.int vector, steps : int) : root_class =
        case isSimpleUnit beta of
          SOME i => RealRoot i
        | NONE =>
            if steps > maxSteps then
              E.raiseError (E.Budget, "KacMoody", "Weyl descent exceeded maxKmHeight step budget")
            else
              let
                fun findPosPairing i =
                  if i >= r then NONE
                  else
                    let val p = rootPairing (mat, i, beta)
                    in if IntInf.> (p, z0) then SOME (i, p) else findPosPairing (i + 1)
                    end
              in
                case findPosPairing 0 of
                  SOME (i, p) =>
                    let
                      val newCi = IntInf.- (Vector.sub (beta, i), p)
                    in
                      if IntInf.< (newCi, z0) then NotARoot
                      else
                        let
                          val beta' = Vector.tabulate (r, fn j =>
                            if j = i then newCi else Vector.sub (beta, j))
                        in
                          descend (beta', steps + 1)
                        end
                    end
                | NONE =>
                    (* All <beta, alpha_i^v> <= 0: lies in K iff support is connected *)
                    if isSupportConnected (mat, beta) then ImagRoot beta
                    else NotARoot
              end
    in
      if not (isSupportConnected (mat, beta0)) then NotARoot
      else descend (beta0, 0)
    end

  fun classifyRoot (bdg : budget, km : t, alpha : IntInf.int vector) : root_class =
    let
      val () = checkVecLen ("KacMoody.classifyRoot", #rank km, alpha)
      val stepLim = Int.max (64, #maxKmHeight bdg * 8)
    in
      if vecIsZero alpha then NotARoot
      else if vecAllNonNeg alpha then classifyPositiveRoot (stepLim, #gcm km, alpha)
      else if vecAllNonPos alpha then classifyPositiveRoot (stepLim, #gcm km, vecNeg alpha)
      else NotARoot
    end

  fun isRealRoot (bdg : budget) (km : t, alpha : IntInf.int vector) : bool =
    case classifyRoot (bdg, km, alpha) of
      RealRoot _ => true
    | _ => false

  fun isImaginaryRoot (bdg : budget) (km : t, alpha : IntInf.int vector) : bool =
    case classifyRoot (bdg, km, alpha) of
      ImagRoot _ => true
    | _ => false

  (* ---- Peterson's exact recursive multiplicity formula (pure functional AVL memo, zero ref) ---- *)

  fun twoRhoDot (bMat : IntMat.t, beta : IntInf.int vector) : IntInf.int =
    let
      val r = Vector.length beta
      fun lp (i, acc) =
        if i >= r then acc
        else lp (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (beta, i), IntMat.sub (bMat, i, i))))
    in
      lp (0, z0)
    end

  (* Enumerate all integer vectors v with 0 <= v <= bound and height(v) = targetH. *)
  fun vectorsInBoxAtHeight (bound : IntInf.int vector, targetH : int) : IntInf.int vector list =
    let
      val r = Vector.length bound
      val bInts = Vector.map IntInf.toInt bound
      val suffixMax =
        let
          fun build (i, acc, res) =
            if i < 0 then Vector.fromList res
            else
              let val acc' = acc + Vector.sub (bInts, i)
              in build (i - 1, acc', acc' :: res)
              end
        in
          build (r - 1, 0, [])
        end
      fun go (idx : int, rem : int, revCoords : IntInf.int list, acc : IntInf.int vector list)
          : IntInf.int vector list =
        if idx >= r then
          if rem = 0 then Vector.fromList (List.rev revCoords) :: acc else acc
        else if rem < 0 orelse rem > Vector.sub (suffixMax, idx) then acc
        else
          let
            val cap = Int.min (rem, Vector.sub (bInts, idx))
            fun lp (v, a) =
              if v > cap then a
              else lp (v + 1, go (idx + 1, rem - v, zi v :: revCoords, a))
          in
            lp (0, acc)
          end
    in
      go (0, targetH, [], [])
    end

  (* Divisors k >= 2 of all coordinates of beta (i.e. divisors of gcd(beta) > 1). *)
  fun properDivisorsGt1 (g : IntInf.int) : IntInf.int list =
    if IntInf.<= (g, z1) then []
    else
      let
        val gInt = IntInf.toInt g
        fun lp (d, acc) =
          if d > gInt then List.rev acc
          else if gInt mod d = 0 then lp (d + 1, zi d :: acc)
          else lp (d + 1, acc)
      in
        lp (2, [])
      end

  type peterson_state = {
    multMap : (IntInf.int vector, IntInf.int) avl,
    cMap : (IntInf.int vector, Q.t) avl,
    cList : (IntInf.int vector * Q.t) list
  }

  (* Compute mult(beta) and update pure functional Peterson tables for a single vector beta
     assuming all strictly smaller vectors in the box 0 <= v <= bound are already computed. *)
  fun petersonStep
        (stepLim : int,
         mat : IntMat.t,
         bMat : IntMat.t,
         beta : IntInf.int vector,
         st : peterson_state) : IntInf.int * peterson_state =
    let
      val cls = classifyPositiveRoot (stepLim, mat, beta)
      val g = vecGcd beta
      val divs = properDivisorsGt1 g
      fun sumDivTerms () : Q.t =
        List.foldl (fn (k, acc) =>
          let
            val subBeta = Vector.map (fn x => IntInf.quot (x, k)) beta
            val mSub = Option.getOpt (avlFind cmpIntVec (#multMap st, subBeta), z0)
          in
            if mSub = z0 then acc
            else Q.+ (acc, Q.make (mSub, k))
          end) Q.zero divs
    in
      case cls of
        NotARoot =>
          let
            val cVal = sumDivTerms ()
          in
            if Q.isZero cVal then (z0, st)
            else
              (z0, {
                multMap = #multMap st,
                cMap = avlInsert cmpIntVec (#cMap st, beta, cVal),
                cList = (beta, cVal) :: #cList st
              })
          end
      | RealRoot _ =>
          let
            (* Every real root has mult = 1 and no proper divisor is a root (Kac Prop 5.1b). *)
            val cVal = Q.+ (Q.one, sumDivTerms ())
          in
            (z1, {
              multMap = avlInsert cmpIntVec (#multMap st, beta, z1),
              cMap = avlInsert cmpIntVec (#cMap st, beta, cVal),
              cList = (beta, cVal) :: #cList st
            })
          end
      | ImagRoot betaDom =>
          (* Weyl invariance: mult(beta) = mult(betaDom). Reuse if betaDom is already in multMap! *)
          (case avlFind cmpIntVec (#multMap st, betaDom) of
             SOME mVal =>
               let
                 val cVal = Q.+ (Q.fromIntInf mVal, sumDivTerms ())
               in
                 (mVal, {
                   multMap = avlInsert cmpIntVec (#multMap st, beta, mVal),
                   cMap = avlInsert cmpIntVec (#cMap st, beta, cVal),
                   cList = (beta, cVal) :: #cList st
                 })
               end
           | NONE =>
               let
                 (* Guaranteed (beta | beta - 2 rho) < 0 because beta is imaginary! *)
                 val normB = innerProductInt (bMat, beta, beta)
                 val twoRhoB = twoRhoDot (bMat, beta)
                 val denom = Q.fromIntInf (IntInf.- (normB, twoRhoB))
                 val rhs =
                   List.foldl (fn ((b1, c1), acc) =>
                     if vecLeq (b1, beta) then
                       let val b2 = vecSub (beta, b1)
                       in
                         if vecIsZero b2 then acc
                         else
                           case avlFind cmpIntVec (#cMap st, b2) of
                             NONE => acc
                           | SOME c2 =>
                               let val ip = innerProductInt (bMat, b1, b2)
                               in
                                 if ip = z0 then acc
                                 else Q.+ (acc, Q.* (Q.fromIntInf ip, Q.* (c1, c2)))
                               end
                       end
                     else acc) Q.zero (#cList st)
                 val cVal = Q./ (rhs, denom)
                 val mQ = Q.- (cVal, sumDivTerms ())
                 val mVal = Q.num mQ
                 val mm1 = avlInsert cmpIntVec (#multMap st, beta, mVal)
                 val mm2 =
                   if cmpIntVec (beta, betaDom) = EQUAL then mm1
                   else avlInsert cmpIntVec (mm1, betaDom, mVal)
               in
                 (mVal, {
                   multMap = mm2,
                   cMap = avlInsert cmpIntVec (#cMap st, beta, cVal),
                   cList = (beta, cVal) :: #cList st
                 })
               end)
    end

  fun runPetersonBox
        (bdg : budget,
         km : t,
         bMat : IntMat.t,
         target : IntInf.int vector) : IntInf.int =
    let
      val hMax = IntInf.toInt (vecHeight target)
      val stepLim = Int.max (64, #maxKmHeight bdg * 8)
      val initSt : peterson_state = {multMap = Leaf, cMap = Leaf, cList = []}
      fun doHeight (h : int, st : peterson_state) : peterson_state =
        if h > hMax then st
        else
          let
            val vecs = vectorsInBoxAtHeight (target, h)
            val st' =
              List.foldl (fn (v, s) =>
                let val (_, s1) = petersonStep (stepLim, #gcm km, bMat, v, s)
                in s1
                end) st vecs
          in
            doHeight (h + 1, st')
          end
      val finalSt = doHeight (1, initSt)
    in
      Option.getOpt (avlFind cmpIntVec (#multMap finalSt, target), z0)
    end

  (* ---- Non-symmetrizable fallback: exact multidegree-graded Serre quotient dimension ---- *)

  (* Computes exact dimension of the multidegree-beta component of the Lie algebra generated
     by e_0..e_{r-1} subject to Serre relations (ad e_i)^{1 - A_{ij}}(e_j) = 0 using
     exact rational linear algebra on right-normed bracket words (zero ref). *)
  fun serreMultiplicity (bdg : budget, mat : IntMat.t, target : IntInf.int vector) : IntInf.int =
    let
      val r = IntMat.rows mat
      val hMax = IntInf.toInt (vecHeight target)
      (* Represent elements of the free associative algebra T(V) in multidegree v as
         vectors indexed by words of multidegree v; Lie subalgebra spanned by
         commutators [x, y] = x*y - y*x modulo the two-sided ideal of Serre relations. *)
      fun cmpWord (w1 : int list, w2 : int list) : order =
        case (w1, w2) of
          ([], []) => EQUAL
        | ([], _) => LESS
        | (_, []) => GREATER
        | (a :: xs, b :: ys) =>
            case Int.compare (a, b) of
              EQUAL => cmpWord (xs, ys)
            | ord => ord

      (* Sparse associative-algebra element: sorted (word, nonzero Q.t) list *)
      type assoc_elt = (int list * Q.t) list

      fun addAssoc (xs : assoc_elt, ys : assoc_elt) : assoc_elt =
        case (xs, ys) of
          ([], _) => ys
        | (_, []) => xs
        | ((w1, c1) :: t1, (w2, c2) :: t2) =>
            case cmpWord (w1, w2) of
              LESS => (w1, c1) :: addAssoc (t1, ys)
            | GREATER => (w2, c2) :: addAssoc (xs, t2)
            | EQUAL =>
                let val s = Q.+ (c1, c2)
                in if Q.isZero s then addAssoc (t1, t2) else (w1, s) :: addAssoc (t1, t2)
                end

      fun scaleAssoc (c : Q.t, xs : assoc_elt) : assoc_elt =
        if Q.isZero c then []
        else List.map (fn (w, a) => (w, Q.* (c, a))) xs

      fun mulAssoc (xs : assoc_elt, ys : assoc_elt) : assoc_elt =
        List.foldl (fn ((w1, c1), acc) =>
          let
            val shifted = List.map (fn (w2, c2) => (w1 @ w2, Q.* (c1, c2))) ys
          in
            addAssoc (acc, shifted)
          end) [] xs

      fun bracketAssoc (x : assoc_elt, y : assoc_elt) : assoc_elt =
        addAssoc (mulAssoc (x, y), scaleAssoc (Q.fromInt ~1, mulAssoc (y, x)))

      fun genAssoc (i : int) : assoc_elt = [([i], Q.one)]

      fun adPow (i : int, k : int, elem : assoc_elt) : assoc_elt =
        if k <= 0 then elem
        else adPow (i, k - 1, bracketAssoc (genAssoc i, elem))

      (* Enumerate all words of multidegree v *)
      fun wordsOfMultideg (v : IntInf.int vector) : int list list =
        let
          val rem0 = Vector.map IntInf.toInt v
          fun go (rem : int vector, total : int) : int list list =
            if total = 0 then [[]]
            else
              let
                fun tryGen (i, acc) =
                  if i >= r then acc
                  else
                    let val ci = Vector.sub (rem, i)
                    in
                      if ci <= 0 then tryGen (i + 1, acc)
                      else
                        let
                          val rem' = Vector.tabulate (r, fn j => if j = i then ci - 1 else Vector.sub (rem, j))
                          val tails = go (rem', total - 1)
                          val prefixed = List.map (fn w => i :: w) tails
                        in
                          tryGen (i + 1, acc @ prefixed)
                        end
                    end
              in
                tryGen (0, [])
              end
        in
          go (rem0, IntInf.toInt (vecHeight v))
        end

      val allWords = Vector.fromList (wordsOfMultideg target)
      val numWords = Vector.length allWords
      val () = LieBudget.checkWeightDim (bdg, "KacMoody.rootMultiplicity", numWords)

      val wordIdxMap =
        let
          fun lp (i, m) =
            if i >= numWords then m
            else lp (i + 1, avlInsert cmpWord (m, Vector.sub (allWords, i), i))
        in
          lp (0, Leaf)
        end

      fun toDenseRow (e : assoc_elt) : Q.t vector =
        let
          fun coeffOf w =
            let
              fun scan [] = Q.zero
                | scan ((w', c) :: rest) =
                    case cmpWord (w, w') of
                      EQUAL => c
                    | LESS => Q.zero
                    | GREATER => scan rest
            in
              scan e
            end
        in
          Vector.tabulate (numWords, fn i => coeffOf (Vector.sub (allWords, i)))
        end

      (* Generate spanning Lie elements in multidegree target via right-normed commutators
         [e_{w_0}, [e_{w_1}, ...]] *)
      fun rightNormed (w : int list) : assoc_elt =
        case w of
          [] => []
        | [i] => genAssoc i
        | i :: rest => bracketAssoc (genAssoc i, rightNormed rest)

      val lieRows =
        Vector.foldr (fn (w, acc) => toDenseRow (rightNormed w) :: acc) [] allWords

      (* Generate Serre ideal elements of multidegree target inside the Lie subalgebra:
         repeatedly bracket each Serre relator S_{i,j} = (ad e_i)^{1 - A_{ij}}(e_j)
         with remaining generators in all multidegree-preserving orders. *)
      fun serreRelators () : (IntInf.int vector * assoc_elt) list =
        let
          fun outer (i, acc) =
            if i >= r then acc
            else
              let
                fun inner (j, a) =
                  if j >= r then a
                  else if i = j then inner (j + 1, a)
                  else
                    let
                      val m = 1 - IntInf.toInt (IntMat.sub (mat, i, j))
                      val deg = Vector.tabulate (r, fn k =>
                        if k = i then zi m else if k = j then z1 else z0)
                    in
                      if vecLeq (deg, target) then
                        inner (j + 1, (deg, adPow (i, m, genAssoc j)) :: a)
                      else inner (j + 1, a)
                    end
              in
                outer (i + 1, inner (0, acc))
              end
        in
          outer (0, [])
        end

      fun extendByBrackets (curDeg : IntInf.int vector, curElt : assoc_elt, acc : Q.t vector list) : Q.t vector list =
        if cmpIntVec (curDeg, target) = EQUAL then
          toDenseRow curElt :: acc
        else
          let
            fun tryI (i, a) =
              if i >= r then a
              else if IntInf.< (Vector.sub (curDeg, i), Vector.sub (target, i)) then
                let
                  val deg' = Vector.tabulate (r, fn k =>
                    if k = i then IntInf.+ (Vector.sub (curDeg, k), z1) else Vector.sub (curDeg, k))
                  val elt' = bracketAssoc (genAssoc i, curElt)
                in
                  tryI (i + 1, extendByBrackets (deg', elt', a))
                end
              else tryI (i + 1, a)
          in
            tryI (0, acc)
          end

      val idealRows =
        List.foldl (fn ((deg, rel), acc) => extendByBrackets (deg, rel, acc)) [] (serreRelators ())

      val _ = hMax
      val _ = wordIdxMap
      val lieRank =
        if List.null lieRows then 0
        else RatMat.rank (RatMat.fromRows (Vector.fromList lieRows))
      val idealRank =
        if List.null idealRows then 0
        else RatMat.rank (RatMat.fromRows (Vector.fromList idealRows))
    in
      zi (if lieRank >= idealRank then lieRank - idealRank else 0)
    end

  fun rootMultiplicity (bdg : budget) (km : t, alpha : IntInf.int vector) : (IntInf.int, int) E.decision =
    let
      val r = #rank km
      val () = checkVecLen ("KacMoody.rootMultiplicity", r, alpha)
    in
      if vecIsZero alpha then E.Decided z0
      else if not (vecAllNonNeg alpha orelse vecAllNonPos alpha) then E.Decided z0
      else
        let
          val posAlpha = if vecAllNonNeg alpha then alpha else vecNeg alpha
          val htInf = vecHeight posAlpha
          val maxH = #maxKmHeight bdg
        in
          if IntInf.> (htInf, zi maxH) then
            E.Undetermined {
              reason = "root height exceeds maxKmHeight budget",
              partial = maxH
            }
          else
            let
              val cls = classifyRoot (bdg, km, posAlpha)
            in
              case cls of
                NotARoot => E.Decided z0
              | RealRoot _ => E.Decided z1
              | ImagRoot betaDom =>
                  case #formMatOpt km of
                    SOME bMat =>
                      (* Use Weyl invariance: mult(posAlpha) = mult(betaDom) with ht(betaDom) <= ht(posAlpha)! *)
                      E.Decided (runPetersonBox (bdg, km, bMat, betaDom))
                  | NONE =>
                      E.Decided (serreMultiplicity (bdg, #gcm km, betaDom))
            end
        end
    end

  (* ---- Root enumeration up to height ---- *)

  fun makeKmRoot (km : t, coords : IntInf.int vector, isRealFlag : bool, mult : IntInf.int) : km_root =
    let
      val norm =
        case #formMatOpt km of
          SOME bMat => Q.fromIntInf (innerProductInt (bMat, coords, coords))
        | NONE => Q.zero
    in
      {
        coords = coords,
        height = vecHeight coords,
        isReal = isRealFlag,
        normSquared = norm,
        multiplicity = mult
      }
    end

  (* Enumerate all positive real roots of height <= hLimit via height-increasing Weyl BFS. *)
  fun enumRealRootsBounded
        (maxRoots : int,
         mat : IntMat.t,
         hLimit : int) : IntInf.int vector list * bool =
    let
      val r = IntMat.rows mat
    in
      if hLimit <= 0 orelse r = 0 then ([], true)
      else
        let
          val simples = List.tabulate (r, fn i =>
            Vector.tabulate (r, fn j => if i = j then z1 else z0))
          val initSeen =
            List.foldl (fn (v, m) => avlInsert cmpIntVec (m, v, ())) Leaf simples
          val hLimInf = zi hLimit
          fun bfs (queue, seen, count, acc) =
            case queue of
              [] => (ListSort.sort cmpRootByHeight acc, true)
            | cur :: qs =>
                let
                  fun tryI (i, qAcc, sAcc, cnt, rAcc) =
                    if i >= r then SOME (qAcc, sAcc, cnt, rAcc)
                    else
                      let val p = rootPairing (mat, i, cur)
                      in
                        if IntInf.< (p, z0) then
                          let
                            val nxt = reflect0 (mat, i, cur)
                          in
                            if IntInf.> (vecHeight nxt, hLimInf) then
                              tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                            else
                              case avlFind cmpIntVec (sAcc, nxt) of
                                SOME () => tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                              | NONE =>
                                  if cnt + 1 > maxRoots then NONE
                                  else
                                    tryI (i + 1, nxt :: qAcc, avlInsert cmpIntVec (sAcc, nxt, ()),
                                          cnt + 1, nxt :: rAcc)
                          end
                        else tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                      end
                in
                  case tryI (0, qs, seen, count, acc) of
                    NONE => (ListSort.sort cmpRootByHeight acc, false)
                  | SOME (qs', seen', cnt', acc') => bfs (qs', seen', cnt', acc')
                end
        in
          if r > maxRoots then
            (List.take (simples, maxRoots), false)
          else
            bfs (simples, initSeen, r, simples)
        end
    end

  (* Enumerate all positive imaginary roots in fundamental chamber K up to height hLimit. *)
  fun enumFundamentalImaginary (km : t, hLimit : int, maxRoots : int) : IntInf.int vector list * bool =
    let
      val r = #rank km
      val mat = #gcm km
    in
      if hLimit <= 0 orelse r = 0 then ([], true)
      else
        case #kind km of
          FiniteType => ([], true)
        | AffineType =>
            (case #kacLabelsOpt km of
               SOME delta =>
                 let
                   val hd = IntInf.toInt (vecHeight delta)
                   fun lp (k, acc, cnt) =
                     if k * hd > hLimit then (List.rev acc, true)
                     else if cnt >= maxRoots then (List.rev acc, false)
                     else lp (k + 1, vecScale (zi k, delta) :: acc, cnt + 1)
                 in
                   lp (1, [], 0)
                 end
             | NONE =>
                 (* Decomposable affine: scan positive vectors up to hLimit *)
                 let
                   fun allNonPosPairings v =
                     let
                       fun chk i =
                         if i >= r then true
                         else IntInf.<= (rootPairing (mat, i, v), z0) andalso chk (i + 1)
                     in chk 0
                     end
                   fun scan (h, acc, cnt) =
                     if h > hLimit then (List.rev acc, true)
                     else
                       let
                         val bound = Vector.tabulate (r, fn _ => zi h)
                         val vecs = vectorsInBoxAtHeight (bound, h)
                         fun filterStep ([], a, c) = (a, c, true)
                           | filterStep (v :: vs, a, c) =
                               if isSupportConnected (mat, v) andalso allNonPosPairings v then
                                 if c + 1 > maxRoots then (a, c, false)
                                 else filterStep (vs, v :: a, c + 1)
                               else filterStep (vs, a, c)
                         val (acc', cnt', ok) = filterStep (vecs, acc, cnt)
                       in
                         if ok then scan (h + 1, acc', cnt')
                         else (List.rev acc', false)
                       end
                 in
                   scan (2, [], 0)
                 end)
        | IndefiniteType =>
            let
              fun allNonPosPairings v =
                let
                  fun chk i =
                    if i >= r then true
                    else IntInf.<= (rootPairing (mat, i, v), z0) andalso chk (i + 1)
                in chk 0
                end
              fun scan (h, acc, cnt) =
                if h > hLimit then (List.rev acc, true)
                else
                  let
                    val bound = Vector.tabulate (r, fn _ => zi h)
                    val vecs = vectorsInBoxAtHeight (bound, h)
                    fun filterStep ([], a, c) = (a, c, true)
                      | filterStep (v :: vs, a, c) =
                          if isSupportConnected (mat, v) andalso allNonPosPairings v then
                            if c + 1 > maxRoots then (a, c, false)
                            else filterStep (vs, v :: a, c + 1)
                          else filterStep (vs, a, c)
                    val (acc', cnt', ok) = filterStep (vecs, acc, cnt)
                  in
                    if ok then scan (h + 1, acc', cnt')
                    else (List.rev acc', false)
                  end
            in
              scan (2, [], 0)
            end
    end

  (* Expand K-roots under height-increasing Weyl reflections up to hLimit. *)
  fun expandWeylOrbitBounded
        (maxRoots : int,
         mat : IntMat.t,
         hLimit : int,
         seeds : IntInf.int vector list) : IntInf.int vector list * bool =
    if List.null seeds then ([], true)
    else
      let
        val r = IntMat.rows mat
        val hLimInf = zi hLimit
        val initSeen = List.foldl (fn (v, m) => avlInsert cmpIntVec (m, v, ())) Leaf seeds
        fun bfs (queue, seen, count, acc) =
          case queue of
            [] => (ListSort.sort cmpRootByHeight acc, true)
          | cur :: qs =>
              let
                fun tryI (i, qAcc, sAcc, cnt, rAcc) =
                  if i >= r then SOME (qAcc, sAcc, cnt, rAcc)
                  else
                    let val p = rootPairing (mat, i, cur)
                    in
                      if IntInf.< (p, z0) then
                        let val nxt = reflect0 (mat, i, cur)
                        in
                          if IntInf.> (vecHeight nxt, hLimInf) then
                            tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                          else
                            case avlFind cmpIntVec (sAcc, nxt) of
                              SOME () => tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                            | NONE =>
                                if cnt + 1 > maxRoots then NONE
                                else
                                  tryI (i + 1, nxt :: qAcc, avlInsert cmpIntVec (sAcc, nxt, ()),
                                        cnt + 1, nxt :: rAcc)
                        end
                      else tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                    end
              in
                case tryI (0, qs, seen, count, acc) of
                  NONE => (ListSort.sort cmpRootByHeight acc, false)
                | SOME (qs', seen', cnt', acc') => bfs (qs', seen', cnt', acc')
              end
      in
        bfs (seeds, initSeen, List.length seeds, seeds)
      end

  fun realRootsUpToHeight (bdg : budget) (km : t, maxHeight : int)
      : (IntInf.int vector list, IntInf.int vector list) E.decision =
    if maxHeight < 0 then
      E.raiseError (E.Domain, "KacMoody.realRootsUpToHeight", "maxHeight must be >= 0")
    else
      let
        val capped = maxHeight > #maxKmHeight bdg
        val hLim = if capped then #maxKmHeight bdg else maxHeight
        val (roots, withinRoots) = enumRealRootsBounded (#maxRoots bdg, #gcm km, hLim)
      in
        if capped then
          E.Undetermined {reason = "maxHeight exceeds maxKmHeight budget", partial = roots}
        else if not withinRoots then
          E.Undetermined {reason = "root count exceeds maxRoots budget", partial = roots}
        else
          E.Decided roots
      end

  fun attachImaginaryMultiplicities
        (bdg : budget,
         km : t,
         imagVecs : IntInf.int vector list) : km_root list =
    if List.null imagVecs then []
    else
      case #formMatOpt km of
        SOME bMat =>
          let
            val r = #rank km
            (* Compute componentwise upper bound of all K-representatives so one Peterson pass covers all! *)
            val stepLim = Int.max (64, #maxKmHeight bdg * 8)
            val domPairs =
              List.map (fn v =>
                case classifyPositiveRoot (stepLim, #gcm km, v) of
                  ImagRoot d => (v, d)
                | _ => (v, v)) imagVecs
            val boxMax =
              List.foldl (fn ((_, d), acc) =>
                Vector.tabulate (r, fn i =>
                  let val a = Vector.sub (acc, i) val b = Vector.sub (d, i)
                  in if IntInf.> (b, a) then b else a
                  end)) (Vector.tabulate (r, fn _ => z0)) domPairs
            val hMax =
              List.foldl (fn ((_, d), acc) => Int.max (acc, IntInf.toInt (vecHeight d))) 0 domPairs
            val initSt : peterson_state = {multMap = Leaf, cMap = Leaf, cList = []}
            fun doHeight (h, st) =
              if h > hMax then st
              else
                let
                  val vecs = vectorsInBoxAtHeight (boxMax, h)
                  val st' =
                    List.foldl (fn (v, s) =>
                      let val (_, s1) = petersonStep (stepLim, #gcm km, bMat, v, s)
                      in s1
                      end) st vecs
                in
                  doHeight (h + 1, st')
                end
            val finalSt = doHeight (1, initSt)
          in
            List.map (fn (v, d) =>
              let val m = Option.getOpt (avlFind cmpIntVec (#multMap finalSt, d), z1)
              in makeKmRoot (km, v, false, m)
              end) domPairs
          end
      | NONE =>
          List.map (fn v =>
            let val m = serreMultiplicity (bdg, #gcm km, v)
            in makeKmRoot (km, v, false, m)
            end) imagVecs

  fun imaginaryRootsUpToHeight (bdg : budget) (km : t, maxHeight : int)
      : (km_root list, km_root list) E.decision =
    if maxHeight < 0 then
      E.raiseError (E.Domain, "KacMoody.imaginaryRootsUpToHeight", "maxHeight must be >= 0")
    else
      let
        val capped = maxHeight > #maxKmHeight bdg
        val hLim = if capped then #maxKmHeight bdg else maxHeight
        val (kRoots, okK) = enumFundamentalImaginary (km, hLim, #maxRoots bdg)
        val (allImag, okOrb) =
          if #kind km = AffineType andalso Option.isSome (#kacLabelsOpt km) then
            (kRoots, okK)
          else
            expandWeylOrbitBounded (#maxRoots bdg, #gcm km, hLim, kRoots)
        val kmRoots = attachImaginaryMultiplicities (bdg, km, allImag)
      in
        if capped then
          E.Undetermined {reason = "maxHeight exceeds maxKmHeight budget", partial = kmRoots}
        else if not (okK andalso okOrb) then
          E.Undetermined {reason = "imaginary root count exceeds maxRoots budget", partial = kmRoots}
        else
          E.Decided kmRoots
      end

  fun positiveRootsUpToHeight (bdg : budget) (km : t, maxHeight : int)
      : (km_root list, km_root list) E.decision =
    if maxHeight < 0 then
      E.raiseError (E.Domain, "KacMoody.positiveRootsUpToHeight", "maxHeight must be >= 0")
    else
      let
        val capped = maxHeight > #maxKmHeight bdg
        val hLim = if capped then #maxKmHeight bdg else maxHeight
        val (reVecs, okRe) = enumRealRootsBounded (#maxRoots bdg, #gcm km, hLim)
        val remBudget = Int.max (0, #maxRoots bdg - List.length reVecs)
        val (kRoots, okK) = enumFundamentalImaginary (km, hLim, remBudget)
        val (imVecs, okIm) =
          if #kind km = AffineType andalso Option.isSome (#kacLabelsOpt km) then
            (kRoots, okK)
          else
            expandWeylOrbitBounded (remBudget, #gcm km, hLim, kRoots)
        val reRoots = List.map (fn v => makeKmRoot (km, v, true, z1)) reVecs
        val imRoots = attachImaginaryMultiplicities (bdg, km, imVecs)
        fun cmpKmRoot (a : km_root, b : km_root) = cmpRootByHeight (#coords a, #coords b)
        val combined = ListSort.sort cmpKmRoot (reRoots @ imRoots)
      in
        if capped then
          E.Undetermined {reason = "maxHeight exceeds maxKmHeight budget", partial = combined}
        else if not (okRe andalso okK andalso okIm) then
          E.Undetermined {reason = "positive root count exceeds maxRoots budget", partial = combined}
        else
          E.Decided combined
      end

  (* ---- Untwisted affine Lie algebra (g (x) Q[t, t^-1]) (+) Q*c (+) Q*d ---- *)

  (* Build the exact Chevalley basis Lie algebra g and normalized invariant form kappa
     (with kappa(h_theta, h_theta) = 2, i.e. (theta | theta) = 2) from finite irreducible Cartan.t.
     Basis ordering (dim = 2*N + l):
       0 .. N-1       : e_{alpha_k} (positive roots 0..N-1 of RootSys)
       N .. 2*N-1     : f_{alpha_k} = e_{-alpha_k} (negative roots N..2*N-1)
       2*N .. 2*N+l-1 : h_i = alpha_i^v (simple coroots 0..l-1) *)
  fun buildChevalleyAlg (bdg : budget, finC : Cartan.t) : Q.t affine_chevalley =
    let
      val rs = RootSys.fromCartan bdg finC
      val l = RootSys.rank rs
      val nPos = RootSys.numPosRoots rs
      val d = 2 * nPos + l
      val () = LieBudget.checkLieDim (bdg, "KacMoody.affineBracket", d)
      val cmat = RootSys.cartanMatrix rs (* C_{ij} = <alpha_i, alpha_j^v> *)
      val simpleCR = RootSys.simpleCoroots rs
      val allCoroots = RootSys.coroots rs
      val highIdx = valOf (RootSys.highestRootIndex rs)
      val thetaNorm = RootSys.rootNorm (rs, highIdx)

      (* Express coroot r^v in simple coroot basis: solve x * simpleCR = r^v *)
      val simpleCRInvOpt = RatMat.invOpt simpleCR
      fun corootInSimpleBasis (rIdx : int) : Q.t vector =
        let
          val rv = Vector.sub (allCoroots, rIdx)
        in
          case simpleCRInvOpt of
            SOME invM =>
              Vector.tabulate (l, fn j =>
                let
                  fun dot k acc =
                    if k >= l then acc
                    else dot (k + 1) (Q.+ (acc, Q.* (Vector.sub (rv, k), RatMat.sub (invM, k, j))))
                in
                  dot 0 Q.zero
                end)
          | NONE =>
              let
                val rhs = RatMat.fromRows (Vector.fromList [rv])
                val sol = valOf (RatMat.inverseImage (simpleCR, rhs))
              in
                Vector.sub (RatMat.toRows sol, 0)
              end
        end

      val corootCoeffs = Vector.tabulate (2 * nPos, corootInSimpleBasis)

      (* <alpha_r, alpha_i^v> = sum_k simpleCoords(r)[k] * C_{k, i} *)
      fun rootCorootPair (rIdx : int, i : int) : Q.t =
        let
          val sc = #simpleCoords (RootSys.rootInfo (rs, rIdx))
          fun lp k acc =
            if k >= l then acc
            else
              lp (k + 1)
                 (Q.+ (acc, Q.* (Vector.sub (sc, k), Q.fromIntInf (IntMat.sub (cmat, k, i)))))
        in
          lp 0 Q.zero
        end

      val zeroVec = Vector.tabulate (d, fn _ => Q.zero)
      fun unitScaled (idx : int, c : Q.t) : Q.t vector =
        if Q.isZero c then zeroVec
        else Vector.tabulate (d, fn k => if k = idx then c else Q.zero)

      (* Bracket [b_a, b_b] in basis 0..d-1 *)
      fun basisBracket (a : int, b : int) : Q.t vector =
        if a = b then zeroVec
        else if a >= 2 * nPos andalso b >= 2 * nPos then zeroVec
        else if a >= 2 * nPos andalso b < 2 * nPos then
          (* [h_i, e_r] = <r, alpha_i^v> e_r *)
          unitScaled (b, rootCorootPair (b, a - 2 * nPos))
        else if a < 2 * nPos andalso b >= 2 * nPos then
          (* [e_r, h_i] = -<r, alpha_i^v> e_r *)
          unitScaled (a, Q.~ (rootCorootPair (a, b - 2 * nPos)))
        else if RootSys.negateRootIndex (rs, a) = b then
          (* [e_r, e_{-r}] = h_r *)
          let
            val hCoeffs = Vector.sub (corootCoeffs, a)
          in
            Vector.tabulate (d, fn k =>
              if k >= 2 * nPos then Vector.sub (hCoeffs, k - 2 * nPos) else Q.zero)
          end
        else
          case RootSys.sumRootIndex (rs, a, b) of
            NONE => zeroVec
          | SOME w => unitScaled (w, Q.fromIntInf (RootSys.lieConstantN (rs, a, b)))

      val table = Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => basisBracket (i, j)))

      (* Normalized invariant symmetric bilinear form kappa with (theta | theta) = 2:
         kappa(e_r, e_{-r}) = 2 / (r | r)_norm = thetaNorm / rootNorm(r)
         kappa(h_i, h_j) = <alpha_j, alpha_i^v> * kappa(e_{alpha_j}, e_{-alpha_j}) *)
      fun rootScale rIdx = Q./ (thetaNorm, RootSys.rootNorm (rs, rIdx))
      fun kappaEntry (a : int, b : int) : Q.t =
        if a < 2 * nPos andalso b < 2 * nPos then
          if RootSys.negateRootIndex (rs, a) = b then rootScale a else Q.zero
        else if a >= 2 * nPos andalso b >= 2 * nPos then
          let
            val i = a - 2 * nPos
            val j = b - 2 * nPos
          in
            Q.* (Q.fromIntInf (IntMat.sub (cmat, j, i)), rootScale j)
          end
        else Q.zero

      val kForm = Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => kappaEntry (i, j)))
    in
      {
        rank = l,
        numPosRoots = nPos,
        dim = d,
        bracketTable = table,
        killingForm = kForm
      }
    end

  fun finiteSubalgebraOpt (bdg : budget) (km : t) : Q.t lie_alg option =
    case #finiteSubInfoOpt km of
      NONE => NONE
    | SOME info =>
        let
          val rd = RootDatum.fromCartan bdg (#finCartan info, RootDatum.SC)
        in
          SOME (LieAlg.chevalley bdg (RingCtx.ratFieldCtx, rd))
        end

  fun affineZero (_ : t) : affine_elt =
    {finitePart = [], centralCoeff = Q.zero, derivationCoeff = Q.zero}

  fun affineCentral (_ : t) : affine_elt =
    {finitePart = [], centralCoeff = Q.one, derivationCoeff = Q.zero}

  fun affineDerivation (_ : t) : affine_elt =
    {finitePart = [], centralCoeff = Q.zero, derivationCoeff = Q.one}

  fun ratVecIsZero (v : Q.t vector) : bool =
    let
      val n = Vector.length v
      fun lp i = if i >= n then true else Q.isZero (Vector.sub (v, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun ratVecAdd (u : Q.t vector, v : Q.t vector) : Q.t vector =
    Vector.tabulate (Vector.length u, fn i => Q.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun ratVecScale (c : Q.t, u : Q.t vector) : Q.t vector =
    Vector.map (fn x => Q.* (c, x)) u

  fun lieBracketVec (alg : Q.t affine_chevalley, x : Q.t vector, y : Q.t vector) : Q.t vector =
    let
      val d = #dim alg
      val tbl = #bracketTable alg
      fun accTerm (i, j, c, acc) =
        let val bij = Vector.sub (Vector.sub (tbl, i), j)
        in Vector.tabulate (d, fn k => Q.+ (Vector.sub (acc, k), Q.* (c, Vector.sub (bij, k))))
        end
      fun outer (i, acc) =
        if i >= d then acc
        else
          let val xi = Vector.sub (x, i)
          in
            if Q.isZero xi then outer (i + 1, acc)
            else
              let
                fun inner (j, a) =
                  if j >= d then a
                  else
                    let val yj = Vector.sub (y, j)
                    in
                      if Q.isZero yj then inner (j + 1, a)
                      else inner (j + 1, accTerm (i, j, Q.* (xi, yj), a))
                    end
              in
                outer (i + 1, inner (0, acc))
              end
          end
    in
      outer (0, Vector.tabulate (d, fn _ => Q.zero))
    end

  fun evalKappa (alg : Q.t affine_chevalley, x : Q.t vector, y : Q.t vector) : Q.t =
    let
      val d = #dim alg
      val kf = #killingForm alg
      fun outer (i, acc) =
        if i >= d then acc
        else
          let val xi = Vector.sub (x, i)
          in
            if Q.isZero xi then outer (i + 1, acc)
            else
              let
                val row = Vector.sub (kf, i)
                fun inner (j, a) =
                  if j >= d then a
                  else
                    let
                      val yj = Vector.sub (y, j)
                      val kij = Vector.sub (row, j)
                    in
                      if Q.isZero yj orelse Q.isZero kij then inner (j + 1, a)
                      else inner (j + 1, Q.+ (a, Q.* (Q.* (xi, yj), kij)))
                    end
              in
                outer (i + 1, inner (0, acc))
              end
          end
    in
      outer (0, Q.zero)
    end

  fun affineBracket (bdg : budget) (km : t, x : affine_elt, y : affine_elt) : affine_elt =
    case #finiteSubInfoOpt km of
      NONE =>
        E.raiseError (E.Domain, "KacMoody.affineBracket",
          "affineBracket requires an untwisted affine Lie algebra")
    | SOME info =>
        let
          val alg = buildChevalleyAlg (bdg, #finCartan info)
          val d = #dim alg
          fun checkPart xs =
            List.app (fn (_, v) =>
              if Vector.length v <> d then
                E.raiseError (E.DimensionMismatch, "KacMoody.affineBracket",
                  "loop vector length " ^ Int.toString (Vector.length v)
                  ^ " does not match dim g = " ^ Int.toString d)
              else ()) xs
          val () = checkPart (#finitePart x)
          val () = checkPart (#finitePart y)

          fun addLoopTerm (deg : int, vec : Q.t vector, m : (int, Q.t vector) avl) : (int, Q.t vector) avl =
            if ratVecIsZero vec then m
            else
              case avlFind Int.compare (m, deg) of
                NONE => avlInsert Int.compare (m, deg, vec)
              | SOME old => avlInsert Int.compare (m, deg, ratVecAdd (old, vec))

          (* 1. [x_m t^m, y_n t^n] = [x_m, y_n] t^{m+n} + m delta_{m+n,0} kappa(x_m, y_n) c *)
          val (m1, central) =
            List.foldl (fn ((degM, xm), (mp, cAcc)) =>
              List.foldl (fn ((degN, yn), (mp2, cAcc2)) =>
                let
                  val br = lieBracketVec (alg, xm, yn)
                  val mp3 = addLoopTerm (degM + degN, br, mp2)
                  val cAcc3 =
                    if degM + degN = 0 andalso degM <> 0 then
                      Q.+ (cAcc2, Q.* (Q.fromInt degM, evalKappa (alg, xm, yn)))
                    else cAcc2
                in
                  (mp3, cAcc3)
                end) (mp, cAcc) (#finitePart y)) (Leaf, Q.zero) (#finitePart x)

          (* 2. [d_x * d, y_n t^n] = (d_x * n) y_n t^n *)
          val dx = #derivationCoeff x
          val m2 =
            if Q.isZero dx then m1
            else
              List.foldl (fn ((degN, yn), mp) =>
                if degN = 0 then mp
                else addLoopTerm (degN, ratVecScale (Q.* (dx, Q.fromInt degN), yn), mp))
                m1 (#finitePart y)

          (* 3. [x_m t^m, d_y * d] = -(d_y * m) x_m t^m *)
          val dy = #derivationCoeff y
          val m3 =
            if Q.isZero dy then m2
            else
              List.foldl (fn ((degM, xm), mp) =>
                if degM = 0 then mp
                else addLoopTerm (degM, ratVecScale (Q.~ (Q.* (dy, Q.fromInt degM)), xm), mp))
                m2 (#finitePart x)

          val finListRev =
            avlFoldl (fn (deg, v, acc) =>
              if ratVecIsZero v then acc else (deg, v) :: acc) [] m3
        in
          {
            finitePart = List.rev finListRev,
            centralCoeff = central,
            derivationCoeff = Q.zero
          }
        end

  (* ---- Weyl-Kac character truncation via exact multivariate power-series division ---- *)

  (* Enumerate all w in W with ht((Lambda + rho) - w(Lambda + rho)) <= maxDepth
     using BFS from w = 1 where Lambda + rho has strictly positive Dynkin labels L0. *)
  fun weylAlternatingSeries
        (mat : IntMat.t,
         l0 : IntInf.int vector,
         maxDepth : int,
         maxTerms : int) : (IntInf.int vector * IntInf.int) list * bool =
    let
      val r = IntMat.rows mat
      val maxDInf = zi maxDepth
      val zeroShift = Vector.tabulate (r, fn _ => z0)
      val initSeen = avlInsert cmpIntVec (Leaf, zeroShift, z1)
      fun bfs (queue, seen, count, acc) =
        case queue of
          [] => (List.rev acc, true)
        | (gamma, labels, sgn) :: qs =>
            let
              fun tryI (i, qAcc, sAcc, cnt, rAcc) =
                if i >= r then SOME (qAcc, sAcc, cnt, rAcc)
                else
                  let val li = Vector.sub (labels, i)
                  in
                    if IntInf.<= (li, z0) then tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                    else
                      let
                        val newHt = IntInf.+ (vecHeight gamma, li)
                      in
                        if IntInf.> (newHt, maxDInf) then
                          tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                        else
                          let
                            val gamma' = Vector.tabulate (r, fn j =>
                              if j = i then IntInf.+ (Vector.sub (gamma, j), li)
                              else Vector.sub (gamma, j))
                          in
                            case avlFind cmpIntVec (sAcc, gamma') of
                              SOME _ => tryI (i + 1, qAcc, sAcc, cnt, rAcc)
                            | NONE =>
                                if cnt + 1 > maxTerms then NONE
                                else
                                  let
                                    (* <s_i(mu), alpha_j^v> = <mu, alpha_j^v> - <mu, alpha_i^v> * A_{j, i} *)
                                    val labels' = Vector.tabulate (r, fn j =>
                                      IntInf.- (Vector.sub (labels, j), IntInf.* (li, IntMat.sub (mat, j, i))))
                                    val sgn' = IntInf.~ sgn
                                  in
                                    tryI (i + 1, (gamma', labels', sgn') :: qAcc,
                                          avlInsert cmpIntVec (sAcc, gamma', sgn'),
                                          cnt + 1, (gamma', sgn') :: rAcc)
                                  end
                          end
                      end
                  end
            in
              case tryI (0, qs, seen, count, acc) of
                NONE => (List.rev acc, false)
              | SOME (qs', seen', cnt', acc') => bfs (qs', seen', cnt', acc')
            end
    in
      bfs ([(zeroShift, l0, z1)], initSeen, 1, [(zeroShift, z1)])
    end

  fun weylKacCharacter (bdg : budget) (km : t, highestWeight : IntInf.int vector, maxDepth : int)
      : (weight_mult list, weight_mult list) E.decision =
    let
      val r = #rank km
      val () = checkVecLen ("KacMoody.weylKacCharacter", r, highestWeight)
      val () =
        if not (vecAllNonNeg highestWeight) then
          E.raiseError (E.Domain, "KacMoody.weylKacCharacter", "highestWeight must be dominant integral")
        else if maxDepth < 0 then
          E.raiseError (E.Domain, "KacMoody.weylKacCharacter", "maxDepth must be >= 0")
        else if not (isSymmetrizable km) then
          E.raiseError (E.Unsupported, "KacMoody.weylKacCharacter",
            "Weyl-Kac character formula requires a symmetrizable GCM")
        else ()
      val capped = maxDepth > #maxKmHeight bdg
      val dLim = if capped then #maxKmHeight bdg else maxDepth
      val mat = #gcm km
      val maxW = #maxWeightDim bdg
      val lLambdaRho = Vector.map (fn x => IntInf.+ (x, z1)) highestWeight
      val lRho = Vector.tabulate (r, fn _ => z1)
      val (numTerms, okN) = weylAlternatingSeries (mat, lLambdaRho, dLim, Int.max (64, maxW * 4))
      val (denTerms, okD) = weylAlternatingSeries (mat, lRho, dLim, Int.max (64, maxW * 4))

      val zeroShift = Vector.tabulate (r, fn _ => z0)
      val denNonConst = List.filter (fn (g, _) => not (vecIsZero g)) denTerms
      val numMap =
        List.foldl (fn ((g, s), m) => avlInsert cmpIntVec (m, g, s)) Leaf numTerms

      (* Group candidate root shifts by height so M(x) = N(x) - sum_{d <> 0} c_d x^d M(x)
         runs strictly bottom-up with pure functional AVL maps (zero ref). *)
      fun insertCand (hMap : (int, (IntInf.int vector, unit) avl) avl,
                      v : IntInf.int vector) : (int, (IntInf.int vector, unit) avl) avl =
        let
          val h = IntInf.toInt (vecHeight v)
        in
          if h > dLim then hMap
          else
            let
              val curSet = Option.getOpt (avlFind Int.compare (hMap, h), Leaf)
            in
              avlInsert Int.compare (hMap, h, avlInsert cmpIntVec (curSet, v, ()))
            end
        end

      val initCands =
        List.foldl (fn ((g, _), hm) => insertCand (hm, g)) (insertCand (Leaf, zeroShift)) numTerms

      fun solveHeights
            (h : int,
             cands : (int, (IntInf.int vector, unit) avl) avl,
             multMap : (IntInf.int vector, IntInf.int) avl,
             count : int,
             outAcc : weight_mult list) : weight_mult list * bool =
        if h > dLim then (List.rev outAcc, true)
        else
          case avlFind Int.compare (cands, h) of
            NONE => solveHeights (h + 1, cands, multMap, count, outAcc)
          | SOME vecSet =>
              let
                val vecs = avlFoldl (fn (v, (), a) => v :: a) [] vecSet
                fun processVecs ([], cs, mm, cnt, out) = SOME (cs, mm, cnt, out)
                  | processVecs (beta :: bs, cs, mm, cnt, out) =
                      let
                        val nCoeff = Option.getOpt (avlFind cmpIntVec (numMap, beta), z0)
                        val sumSub =
                          List.foldl (fn ((deltaK, dk), acc) =>
                            if vecLeq (deltaK, beta) then
                              let val prev = vecSub (beta, deltaK)
                              in
                                case avlFind cmpIntVec (mm, prev) of
                                  NONE => acc
                                | SOME mPrev => IntInf.+ (acc, IntInf.* (dk, mPrev))
                              end
                            else acc) z0 denNonConst
                        val mBeta = IntInf.- (nCoeff, sumSub)
                      in
                        if mBeta = z0 then
                          processVecs (bs, cs, mm, cnt, out)
                        else if cnt + 1 > maxW then
                          NONE
                        else
                          let
                            val mm' = avlInsert cmpIntVec (mm, beta, mBeta)
                            val cs' =
                              List.foldl (fn ((deltaK, _), hm) =>
                                insertCand (hm, vecAdd (beta, deltaK))) cs denNonConst
                            val entry : weight_mult = {weight = beta, mult = mBeta}
                          in
                            processVecs (bs, cs', mm', cnt + 1, entry :: out)
                          end
                      end
              in
                case processVecs (List.rev vecs, cands, multMap, count, outAcc) of
                  NONE => (List.rev outAcc, false)
                | SOME (cs', mm', cnt', out') => solveHeights (h + 1, cs', mm', cnt', out')
              end

      val (results, okSolve) = solveHeights (0, initCands, Leaf, 0, [])
    in
      if capped then
        E.Undetermined {reason = "maxDepth exceeds maxKmHeight budget", partial = results}
      else if not (okN andalso okD andalso okSolve) then
        E.Undetermined {reason = "Weyl-Kac character exceeded maxWeightDim budget", partial = results}
      else
        E.Decided results
    end
end
